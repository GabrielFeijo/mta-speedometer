MtaSpeedoTelemetry = {}

local smoothedRpm = 0
local lastSampleTick = 0
local lastPosX, lastPosY, lastPosZ = nil, nil, nil
local lastVehicle = nil
local lastGear = 0
local sessionKmByVehicle = {}
local gearStateByVehicle = {}

local DEFAULT_GEAR_RATIOS = {
    [1] = 0.24,
    [2] = 0.45,
    [3] = 0.67,
    [4] = 0.86,
    [5] = 1.04,
    [6] = 1.18,
}

local MIN_GEAR_SPAN_KMH = {
    [1] = 52,
    [2] = 50,
    [3] = 56,
    [4] = 62,
    [5] = 78,
    [6] = 85,
}

local function computeRawSpeedKmh(vehicle, isCompact)
    if not isElement(vehicle) then
        return 0
    end
    local vx, vy, vz = getElementVelocity(vehicle)
    if not vx then
        return 0
    end
    if isCompact == nil then
        local model = getElementModel(vehicle)
        local vType = getVehicleType(vehicle)
        isCompact = (Config.CompactBicycleModels and Config.CompactBicycleModels[model] == true) or vType == "BMX"
    end
    local hudCfg = Config.HUD or {}
    local factor = isCompact and (hudCfg.bicycleSpeedFactor or 88.0) or (hudCfg.speedUnitFactor or 187.5)
    return math.sqrt(vx * vx + vy * vy + vz * vz) * factor
end

local function getVehicleHandlingProfile(vehicle)
    local maxVel = 220
    local numGears = 5
    if type(getVehicleHandling) == "function" and isElement(vehicle) then
        local h = getVehicleHandling(vehicle)
        if type(h) == "table" then
            maxVel = tonumber(h.maxVelocity) or maxVel
            numGears = MtaSpeedoUi.clamp(tonumber(h.numberOfGears) or 5, 1, 6)
        end
    end
    local topKmh = math.max(190, maxVel * 1.22)
    return topKmh, numGears
end

local function getVehicleGearTable(vehicle, topKmh)
    local st = gearStateByVehicle[vehicle]
    if not st then
        st = {
            shiftIn = {
                [1] = 0,
                [2] = topKmh * 0.22,
                [3] = topKmh * 0.42,
                [4] = topKmh * 0.63,
                [5] = topKmh * 0.82,
                [6] = topKmh * 0.96,
            },
            shiftOut = {},
        }
        gearStateByVehicle[vehicle] = st
    end
    return st
end

local function computeTargetRpm(vehicle, speedKmh, gearNum, engineOn, isCompact, now)
    if not engineOn or isCompact then
        return 0
    end
    local hudCfg = Config.HUD
    local idleRpm = hudCfg.idleRpm or 720
    local maxRpm = hudCfg.maxRpm or 9000
    local accel = getPedControlState(localPlayer, "accelerate")
    local brake = getPedControlState(localPlayer, "brake_reverse") or getPedControlState(localPlayer, "handbrake")

    if speedKmh < 1.5 then
        lastGear = 1
        if accel and brake then
            return maxRpm * 0.74 + math.sin(now / 45) * 90
        elseif accel then
            return maxRpm * 0.46
        end
        return idleRpm + math.sin(now / 150) * 28
    end

    local topKmh, numGears = getVehicleHandlingProfile(vehicle)
    local effectiveGear = MtaSpeedoUi.clamp(tonumber(gearNum) or 1, 1, 6)
    local st = getVehicleGearTable(vehicle, topKmh)

    if effectiveGear ~= lastGear then
        if effectiveGear > lastGear and lastGear >= 1 and speedKmh > 10 then
            st.shiftOut[lastGear] = math.max(st.shiftOut[lastGear] or 0, speedKmh)
            st.shiftIn[effectiveGear] = speedKmh
            smoothedRpm = math.min(smoothedRpm, idleRpm + (maxRpm - idleRpm) * 0.42)
        elseif effectiveGear < lastGear and effectiveGear >= 1 then
            if st.shiftIn[effectiveGear] and speedKmh < st.shiftIn[effectiveGear] then
                st.shiftIn[effectiveGear] = math.max(0, speedKmh * 0.75)
            end
        end
        lastGear = effectiveGear
    end

    local gearFloor = (effectiveGear == 1) and 0 or (st.shiftIn[effectiveGear] or (topKmh * (DEFAULT_GEAR_RATIOS[effectiveGear - 1] or 0.4)))
    if effectiveGear > 1 and speedKmh < gearFloor then
        gearFloor = math.max(0, math.min(gearFloor, speedKmh - 8))
    end

    local minSpan = MIN_GEAR_SPAN_KMH[effectiveGear] or 60
    local defaultCap = topKmh * (DEFAULT_GEAR_RATIOS[effectiveGear] or 1.0)
    local estCap = math.max(gearFloor + minSpan, st.shiftOut[effectiveGear] or 0, defaultCap)

    if speedKmh > (estCap - 8) then
        estCap = speedKmh + math.max(12, minSpan * 0.28)
        st.shiftOut[effectiveGear] = estCap
    end

    local span = math.max(minSpan * 0.75, estCap - gearFloor)
    local norm = MtaSpeedoUi.clamp((speedKmh - gearFloor) / span, -0.25, 1.0)

    local postShiftRpmFrac = (effectiveGear > 1) and 0.40 or 0.12
    local peakRpmFrac = (effectiveGear < numGears) and 0.88 or 0.92
    local curved
    if norm >= 0 then
        curved = postShiftRpmFrac + (peakRpmFrac - postShiftRpmFrac) * (norm ^ 0.86)
    else
        curved = postShiftRpmFrac + (norm * 0.45)
    end

    if not accel then
        curved = math.max(0.15, curved - 0.10)
    elseif effectiveGear >= numGears and norm > 0.86 then
        curved = curved + math.sin(now / 55) * 0.012
    end

    return idleRpm + (maxRpm - idleRpm) * MtaSpeedoUi.clamp(curved, 0.12, 0.94)
end

local function readBaseOdometerKm(vehicle)
    local keys = Config.ElementData and Config.ElementData.odometerKeys or { "veh:km", "kilometerek", "odometer" }
    for _, key in ipairs(keys) do
        local raw = tonumber(getElementData(vehicle, key))
        if raw and raw > 0 then
            if key == "kilometerek" and raw > 10000 then
                return raw / 1000.0
            end
            return raw
        end
    end
    return 0
end

local function updateSessionDistance(vehicle)
    local vx, vy, vz = getElementPosition(vehicle)
    if not vx then
        return 0
    end
    if vehicle ~= lastVehicle or not lastPosX then
        lastVehicle = vehicle
        lastGear = getVehicleCurrentGear(vehicle) or 0
        lastPosX, lastPosY, lastPosZ = vx, vy, vz
    else
        local distM = getDistanceBetweenPoints3D(lastPosX, lastPosY, lastPosZ, vx, vy, vz)
        if distM > 0.05 and distM < 85 then
            sessionKmByVehicle[vehicle] = (sessionKmByVehicle[vehicle] or 0) + (distM / 1000.0)
        end
        lastPosX, lastPosY, lastPosZ = vx, vy, vz
    end
    return readBaseOdometerKm(vehicle) + (sessionKmByVehicle[vehicle] or 0)
end

function MtaSpeedoTelemetry.sample(vehicle, now)
    now = now or getTickCount()
    local dt = (lastSampleTick > 0) and math.min(0.15, (now - lastSampleTick) / 1000.0) or 0.016
    lastSampleTick = now

    local model = getElementModel(vehicle)
    local vType = getVehicleType(vehicle) or "Automobile"
    local isCompact = (Config.CompactBicycleModels and Config.CompactBicycleModels[model] == true) or vType == "BMX"
    local isHidden = Config.HiddenVehicleTypes and Config.HiddenVehicleTypes[vType] == true

    local speedKmh = computeRawSpeedKmh(vehicle, isCompact)
    local rawGear = getVehicleCurrentGear(vehicle) or 0
    local engineOn = isCompact and true or (getVehicleEngineState(vehicle) == true)

    local targetRpm = computeTargetRpm(vehicle, speedKmh, rawGear, engineOn, isCompact, now)
    local alpha = 1.0 - math.exp(-dt * 14.0)
    smoothedRpm = MtaSpeedoUi.lerp(smoothedRpm, targetRpm, alpha)
    if smoothedRpm < 15 then
        smoothedRpm = 0
    end

    local maxRpm = (Config.HUD and Config.HUD.maxRpm) or 9000
    local rpmRatio = MtaSpeedoUi.clamp(smoothedRpm / maxRpm, 0, 1)
    local redlineRatio = (Config.HUD and Config.HUD.redlineRatio) or 0.88

    local gearText = "N"
    local gearTone = "inkDim"
    if isCompact then
        gearText = "B"
        gearTone = "brass"
    elseif speedKmh < 1.0 then
        gearText = "N"
        gearTone = "inkDim"
    elseif rawGear == 0 then
        gearText = "R"
        gearTone = "signal"
    else
        gearText = tostring(rawGear)
        gearTone = (rpmRatio >= redlineRatio) and "signal" or "brass"
    end

    local ed = Config.ElementData
    local hudCfg = Config.HUD
    local rawFuel = tonumber(getElementData(vehicle, ed.fuel))
    local fuelPct = rawFuel and math.floor(MtaSpeedoUi.clamp(rawFuel, 0, 100) + 0.5) or 100
    local fuelTone = "ok"
    if fuelPct <= (hudCfg.lowFuelCriticalPct or 12) then
        fuelTone = "signal"
    elseif fuelPct <= (hudCfg.lowFuelWarnPct or 25) then
        fuelTone = "warn"
    end

    local rawHealth = MtaSpeedoUi.clamp(tonumber(getElementHealth(vehicle)) or 1000, 250, 1000)
    local enginePct = math.floor(MtaSpeedoUi.clamp((rawHealth - 250) / 7.5, 0, 100) + 0.5)
    local engineTone = "ok"
    if enginePct <= (hudCfg.engineCriticalPct or 25) then
        engineTone = "signal"
    elseif enginePct <= (hudCfg.engineWarnPct or 55) then
        engineTone = "warn"
    end

    local nosUpgrade = getVehicleUpgradeOnSlot(vehicle, 8)
    local nosInstalled = (nosUpgrade == 1008 or nosUpgrade == 1009 or nosUpgrade == 1010)
    local nosPct = 0
    local nosActive = false
    if nosInstalled then
        local lvl = type(getVehicleNitroLevel) == "function" and tonumber(getVehicleNitroLevel(vehicle)) or 0
        nosPct = math.floor(MtaSpeedoUi.clamp((lvl or 0) * 100, 0, 100) + 0.5)
        nosActive = type(isVehicleNitroActivated) == "function" and isVehicleNitroActivated(vehicle) == true or false
    end

    local fl, rl, fr, rr = getVehicleWheelStates(vehicle)
    local wheels = { fl or 0, rl or 0, fr or 0, rr or 0 }

    local seatbeltSupported = Config.SeatbeltVehicleTypes and Config.SeatbeltVehicleTypes[vType] == true or false
    local seatbeltFastened = seatbeltSupported and (getElementData(localPlayer, ed.seatbelt) == true) or false
    local lightsOn = (getVehicleOverrideLights(vehicle) == 2)
    local locked = isVehicleLocked(vehicle) or (getElementData(vehicle, ed.customLocked) == true)
    local handbrake = isElementFrozen(vehicle) or (getElementData(vehicle, ed.handbrake) == true) or getPedControlState(localPlayer, "handbrake")

    local hasWindows = not (Config.WindowlessVehicleTypes[vType] or Config.WindowlessModels[model])
    local windowOpen = false
    if hasWindows and type(isVehicleWindowOpen) == "function" then
        windowOpen = isVehicleWindowOpen(vehicle, 4) or isVehicleWindowOpen(vehicle, 2)
    end

    local turnLeft = getElementData(vehicle, ed.indicatorLeft) == true
    local turnRight = getElementData(vehicle, ed.indicatorRight) == true
    local odometerKm = updateSessionDistance(vehicle)

    return {
        isCompact = isCompact,
        isHidden = isHidden,
        speedKmh = math.floor(speedKmh + 0.5),
        rpm = math.floor(smoothedRpm + 0.5),
        rpmRatio = rpmRatio,
        gearText = gearText,
        gearTone = gearTone,
        engineOn = engineOn,
        fuelPct = fuelPct,
        fuelTone = fuelTone,
        enginePct = enginePct,
        engineTone = engineTone,
        nosInstalled = nosInstalled,
        nosPct = nosPct,
        nosActive = nosActive,
        wheels = wheels,
        seatbeltSupported = seatbeltSupported,
        seatbeltFastened = seatbeltFastened,
        lightsOn = lightsOn,
        locked = locked,
        handbrake = handbrake,
        hasWindows = hasWindows,
        windowOpen = windowOpen,
        turnLeft = turnLeft,
        turnRight = turnRight,
        odometerKm = odometerKm,
    }
end

function getVehicleSpeed(veh)
    local target = isElement(veh) and veh or getPedOccupiedVehicle(localPlayer)
    return math.floor(computeRawSpeedKmh(target) + 0.5)
end

function getVehicleRPM(veh)
    local target = isElement(veh) and veh or getPedOccupiedVehicle(localPlayer)
    if not isElement(target) then
        return 0
    end
    return math.floor(smoothedRpm + 0.5)
end
