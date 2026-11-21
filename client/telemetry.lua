MtaSpeedoTelemetry = {}

local floor = math.floor
local max = math.max
local min = math.min
local sqrt = math.sqrt
local sin = math.sin
local exp = math.exp

local smoothedRpm = 0
local lastSampleTick = 0
local lastMechTick = 0
local MECH_SAMPLE_INTERVAL_MS = 80
local HANDLING_REFRESH_MS = 2000

local lastPosX, lastPosY, lastPosZ = nil, nil, nil
local activeVehicle = nil
local lastGear = 0

local sessionKmByVehicle = setmetatable({}, { __mode = "k" })
local gearStateByVehicle = setmetatable({}, { __mode = "k" })

local playerFlags = {
    loggedin = true,
    screen = false,
    hud = false,
    victim = false,
    seatbelt = false
}

local vehicleDataCache = {
    vehicle = nil,
    fuel = 100,
    turnLeft = false,
    turnRight = false,
    customLocked = false,
    handbrake = false,
    baseOdometerKm = 0
}

local wheelsData = { 0, 0, 0, 0 }

local telemetryData = {
    isCompact = false,
    isHidden = false,
    speedKmh = 0,
    rpm = 0,
    rpmRatio = 0,
    gearText = "N",
    gearTone = "inkDim",
    engineOn = false,
    fuelPct = 100,
    fuelTone = "ok",
    enginePct = 100,
    engineTone = "ok",
    nosInstalled = false,
    nosPct = 0,
    nosActive = false,
    wheels = wheelsData,
    seatbeltSupported = false,
    seatbeltFastened = false,
    lightsOn = false,
    locked = false,
    handbrake = false,
    hasWindows = true,
    windowOpen = false,
    turnLeft = false,
    turnRight = false,
    odometerKm = 0
}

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

local GEAR_STRINGS = {
    [1] = "1",
    [2] = "2",
    [3] = "3",
    [4] = "4",
    [5] = "5",
    [6] = "6"
}

local function resolveThresholdTone(pct, criticalLimit, warnLimit)
    if pct <= criticalLimit then
        return "signal"
    end
    if pct <= warnLimit then
        return "warn"
    end
    return "ok"
end

local function readBaseOdometerFromVehicle(vehicle)
    if not isElement(vehicle) then
        return 0
    end
    local keys = (Config.ElementData and Config.ElementData.odometerKeys) or { "veh:km", "kilometerek", "odometer" }
    for i = 1, #keys do
        local key = keys[i]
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

local function syncPlayerFlagsFromData()
    local ed = Config.ElementData or {}
    playerFlags.loggedin = getElementData(localPlayer, "loggedin") ~= false
    playerFlags.screen = getElementData(localPlayer, "screen") == true
    playerFlags.hud = getElementData(localPlayer, "hud") == true
    playerFlags.victim = getElementData(localPlayer, "SEQUESTRANDO:Vitima") == true
    playerFlags.seatbelt = getElementData(localPlayer, ed.seatbelt or "veh:ov") == true
end

local function syncVehicleElementData(vehicle)
    if not isElement(vehicle) then
        vehicleDataCache.vehicle = nil
        return
    end
    local ed = Config.ElementData or {}
    local rawFuel = tonumber(getElementData(vehicle, ed.fuel or "veh:fuel"))
    vehicleDataCache.vehicle = vehicle
    vehicleDataCache.fuel = rawFuel and floor(MtaSpeedoUi.clamp(rawFuel, 0, 100) + 0.5) or 100
    vehicleDataCache.turnLeft = getElementData(vehicle, ed.indicatorLeft or "i:left") == true
    vehicleDataCache.turnRight = getElementData(vehicle, ed.indicatorRight or "i:right") == true
    vehicleDataCache.customLocked = getElementData(vehicle, ed.customLocked or "cl_vehiclelocked") == true
    vehicleDataCache.handbrake = getElementData(vehicle, ed.handbrake or "kezifek") == true
    vehicleDataCache.baseOdometerKm = readBaseOdometerFromVehicle(vehicle)
end

function MtaSpeedoTelemetry.getPlayerFlags()
    return playerFlags
end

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
    return sqrt(vx * vx + vy * vy + vz * vz) * factor
end

local function refreshVehicleHandlingState(vehicle, st, now)
    if st.handlingTick and (now - st.handlingTick) < HANDLING_REFRESH_MS then
        return st.topKmh, st.numGears
    end
    local maxVel = 220
    local numGears = 5
    if type(getVehicleHandling) == "function" and isElement(vehicle) then
        local h = getVehicleHandling(vehicle)
        if type(h) == "table" then
            maxVel = tonumber(h.maxVelocity) or maxVel
            numGears = MtaSpeedoUi.clamp(tonumber(h.numberOfGears) or 5, 1, 6)
        end
    end
    st.topKmh = max(190, maxVel * 1.22)
    st.numGears = numGears
    st.handlingTick = now
    return st.topKmh, st.numGears
end

local function getOrCreateVehicleGearState(vehicle, now)
    local st = gearStateByVehicle[vehicle]
    if st then
        refreshVehicleHandlingState(vehicle, st, now)
        return st
    end
    st = { topKmh = 268, numGears = 5, handlingTick = 0, shiftIn = {}, shiftOut = {} }
    local topKmh = refreshVehicleHandlingState(vehicle, st, now)
    st.shiftIn[1] = 0
    st.shiftIn[2] = topKmh * 0.22
    st.shiftIn[3] = topKmh * 0.42
    st.shiftIn[4] = topKmh * 0.63
    st.shiftIn[5] = topKmh * 0.82
    st.shiftIn[6] = topKmh * 0.96
    gearStateByVehicle[vehicle] = st
    return st
end

local function computeIdleOrRevRpm(idleRpm, maxRpm, accel, brake, now)
    lastGear = 1
    if accel and brake then
        return maxRpm * 0.74 + sin(now / 45) * 90
    end
    if accel then
        return maxRpm * 0.46
    end
    return idleRpm + sin(now / 150) * 28
end

local function recordGearTransition(st, effectiveGear, speedKmh, idleRpm, maxRpm)
    if effectiveGear == lastGear then
        return
    end
    if effectiveGear > lastGear and lastGear >= 1 and speedKmh > 10 then
        st.shiftOut[lastGear] = max(st.shiftOut[lastGear] or 0, speedKmh)
        st.shiftIn[effectiveGear] = speedKmh
        smoothedRpm = min(smoothedRpm, idleRpm + (maxRpm - idleRpm) * 0.42)
        lastGear = effectiveGear
        return
    end
    if effectiveGear < lastGear and effectiveGear >= 1 then
        if st.shiftIn[effectiveGear] and speedKmh < st.shiftIn[effectiveGear] then
            st.shiftIn[effectiveGear] = max(0, speedKmh * 0.75)
        end
    end
    lastGear = effectiveGear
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
        return computeIdleOrRevRpm(idleRpm, maxRpm, accel, brake, now)
    end

    local st = getOrCreateVehicleGearState(vehicle, now)
    local topKmh = st.topKmh
    local numGears = st.numGears
    local effectiveGear = MtaSpeedoUi.clamp(tonumber(gearNum) or 1, 1, 6)

    recordGearTransition(st, effectiveGear, speedKmh, idleRpm, maxRpm)

    local gearFloor = (effectiveGear == 1) and 0 or (st.shiftIn[effectiveGear] or (topKmh * (DEFAULT_GEAR_RATIOS[effectiveGear - 1] or 0.4)))
    if effectiveGear > 1 and speedKmh < gearFloor then
        gearFloor = max(0, min(gearFloor, speedKmh - 8))
    end

    local minSpan = MIN_GEAR_SPAN_KMH[effectiveGear] or 60
    local defaultCap = topKmh * (DEFAULT_GEAR_RATIOS[effectiveGear] or 1.0)
    local estCap = max(gearFloor + minSpan, st.shiftOut[effectiveGear] or 0, defaultCap)

    if speedKmh > (estCap - 8) then
        estCap = speedKmh + max(12, minSpan * 0.28)
        st.shiftOut[effectiveGear] = estCap
    end

    local span = max(minSpan * 0.75, estCap - gearFloor)
    local norm = MtaSpeedoUi.clamp((speedKmh - gearFloor) / span, -0.25, 1.0)
    local postShiftRpmFrac = (effectiveGear > 1) and 0.40 or 0.12
    local peakRpmFrac = (effectiveGear < numGears) and 0.88 or 0.92

    local curved = (norm >= 0)
        and (postShiftRpmFrac + (peakRpmFrac - postShiftRpmFrac) * (norm ^ 0.86))
        or (postShiftRpmFrac + (norm * 0.45))

    if not accel then
        curved = max(0.15, curved - 0.10)
    elseif effectiveGear >= numGears and norm > 0.86 then
        curved = curved + sin(now / 55) * 0.012
    end

    return idleRpm + (maxRpm - idleRpm) * MtaSpeedoUi.clamp(curved, 0.12, 0.94)
end

local function updateSessionDistance(vehicle)
    local vx, vy, vz = getElementPosition(vehicle)
    if not vx then
        return 0
    end
    if not lastPosX then
        lastPosX, lastPosY, lastPosZ = vx, vy, vz
        return vehicleDataCache.baseOdometerKm + (sessionKmByVehicle[vehicle] or 0)
    end
    local dx = vx - lastPosX
    local dy = vy - lastPosY
    local dz = vz - lastPosZ
    local distSq = dx * dx + dy * dy + dz * dz
    if distSq > 0.0025 and distSq < 7225 then
        sessionKmByVehicle[vehicle] = (sessionKmByVehicle[vehicle] or 0) + (sqrt(distSq) / 1000.0)
    end
    lastPosX, lastPosY, lastPosZ = vx, vy, vz
    return vehicleDataCache.baseOdometerKm + (sessionKmByVehicle[vehicle] or 0)
end

local function resolveGearBadge(isCompact, speedKmh, rawGear, rpmRatio, redlineRatio)
    if isCompact then
        return "B", "brass"
    end
    if speedKmh < 1.0 then
        return "N", "inkDim"
    end
    if rawGear == 0 then
        return "R", "signal"
    end
    local text = GEAR_STRINGS[rawGear] or tostring(rawGear)
    local tone = (rpmRatio >= redlineRatio) and "signal" or "brass"
    return text, tone
end

local function onVehicleChanged(vehicle)
    activeVehicle = vehicle
    lastGear = getVehicleCurrentGear(vehicle) or 0
    lastPosX, lastPosY, lastPosZ = getElementPosition(vehicle)
    lastMechTick = 0
    syncVehicleElementData(vehicle)
    local model = getElementModel(vehicle)
    local vType = getVehicleType(vehicle) or "Automobile"
    telemetryData.isCompact = (Config.CompactBicycleModels and Config.CompactBicycleModels[model] == true) or vType == "BMX"
    telemetryData.isHidden = Config.HiddenVehicleTypes and Config.HiddenVehicleTypes[vType] == true or false
    telemetryData.seatbeltSupported = Config.SeatbeltVehicleTypes and Config.SeatbeltVehicleTypes[vType] == true or false
    telemetryData.hasWindows = not (Config.WindowlessVehicleTypes[vType] or Config.WindowlessModels[model])
end

local function refreshMechanicalTelemetry(vehicle, now)
    if (now - lastMechTick) < MECH_SAMPLE_INTERVAL_MS then
        return
    end
    lastMechTick = now

    local hudCfg = Config.HUD
    local rawHealth = MtaSpeedoUi.clamp(tonumber(getElementHealth(vehicle)) or 1000, 250, 1000)
    local enginePct = floor(MtaSpeedoUi.clamp((rawHealth - 250) / 7.5, 0, 100) + 0.5)
    telemetryData.enginePct = enginePct
    telemetryData.engineTone = resolveThresholdTone(enginePct, hudCfg.engineCriticalPct or 25, hudCfg.engineWarnPct or 55)

    local nosUpgrade = getVehicleUpgradeOnSlot(vehicle, 8)
    local nosInstalled = (nosUpgrade == 1008 or nosUpgrade == 1009 or nosUpgrade == 1010)
    telemetryData.nosInstalled = nosInstalled
    if nosInstalled then
        local lvl = type(getVehicleNitroLevel) == "function" and tonumber(getVehicleNitroLevel(vehicle)) or 0
        telemetryData.nosPct = floor(MtaSpeedoUi.clamp((lvl or 0) * 100, 0, 100) + 0.5)
        telemetryData.nosActive = type(isVehicleNitroActivated) == "function" and isVehicleNitroActivated(vehicle) == true or false
    else
        telemetryData.nosPct = 0
        telemetryData.nosActive = false
    end

    local fl, rl, fr, rr = getVehicleWheelStates(vehicle)
    wheelsData[1] = fl or 0
    wheelsData[2] = rl or 0
    wheelsData[3] = fr or 0
    wheelsData[4] = rr or 0

    telemetryData.lightsOn = (getVehicleOverrideLights(vehicle) == 2)
    telemetryData.locked = isVehicleLocked(vehicle) or vehicleDataCache.customLocked
    if telemetryData.hasWindows and type(isVehicleWindowOpen) == "function" then
        telemetryData.windowOpen = isVehicleWindowOpen(vehicle, 4) or isVehicleWindowOpen(vehicle, 2)
    else
        telemetryData.windowOpen = false
    end
end

function MtaSpeedoTelemetry.sample(vehicle, now)
    now = now or getTickCount()
    local dt = (lastSampleTick > 0) and min(0.15, (now - lastSampleTick) / 1000.0) or 0.016
    lastSampleTick = now

    if vehicle ~= activeVehicle then
        onVehicleChanged(vehicle)
    end

    local isCompact = telemetryData.isCompact
    local speedKmh = computeRawSpeedKmh(vehicle, isCompact)
    local rawGear = getVehicleCurrentGear(vehicle) or 0
    local engineOn = isCompact or (getVehicleEngineState(vehicle) == true)

    local targetRpm = computeTargetRpm(vehicle, speedKmh, rawGear, engineOn, isCompact, now)
    local alpha = 1.0 - exp(-dt * 14.0)
    smoothedRpm = MtaSpeedoUi.lerp(smoothedRpm, targetRpm, alpha)
    if smoothedRpm < 15 then
        smoothedRpm = 0
    end

    local hudCfg = Config.HUD
    local maxRpm = hudCfg.maxRpm or 9000
    local rpmRatio = MtaSpeedoUi.clamp(smoothedRpm / maxRpm, 0, 1)
    local gearText, gearTone = resolveGearBadge(isCompact, speedKmh, rawGear, rpmRatio, hudCfg.redlineRatio or 0.88)

    refreshMechanicalTelemetry(vehicle, now)

    local fuelPct = vehicleDataCache.fuel
    telemetryData.speedKmh = floor(speedKmh + 0.5)
    telemetryData.rpm = floor(smoothedRpm + 0.5)
    telemetryData.rpmRatio = rpmRatio
    telemetryData.gearText = gearText
    telemetryData.gearTone = gearTone
    telemetryData.engineOn = engineOn
    telemetryData.fuelPct = fuelPct
    telemetryData.fuelTone = resolveThresholdTone(fuelPct, hudCfg.lowFuelCriticalPct or 12, hudCfg.lowFuelWarnPct or 25)
    telemetryData.seatbeltFastened = telemetryData.seatbeltSupported and playerFlags.seatbelt or false
    telemetryData.handbrake = vehicleDataCache.handbrake or isElementFrozen(vehicle) or getPedControlState(localPlayer, "handbrake")
    telemetryData.turnLeft = vehicleDataCache.turnLeft
    telemetryData.turnRight = vehicleDataCache.turnRight
    telemetryData.odometerKm = updateSessionDistance(vehicle)

    return telemetryData
end

function getVehicleSpeed(veh)
    local target = isElement(veh) and veh or getPedOccupiedVehicle(localPlayer)
    return floor(computeRawSpeedKmh(target) + 0.5)
end

function getVehicleRPM(veh)
    local currentVeh = getPedOccupiedVehicle(localPlayer)
    local target = isElement(veh) and veh or currentVeh
    if not isElement(target) then
        return 0
    end
    if target == currentVeh and (getTickCount() - lastSampleTick) < 120 then
        return floor(smoothedRpm + 0.5)
    end
    local speedKmh = computeRawSpeedKmh(target)
    local rawGear = getVehicleCurrentGear(target) or 0
    local engineOn = getVehicleEngineState(target) == true
    return floor(computeTargetRpm(target, speedKmh, rawGear, engineOn, false, getTickCount()) + 0.5)
end

addEventHandler("onClientResourceStart", resourceRoot, function()
    syncPlayerFlagsFromData()
    local veh = getPedOccupiedVehicle(localPlayer)
    if isElement(veh) then
        onVehicleChanged(veh)
    end
end)

addEventHandler("onClientElementDestroy", root, function()
    if not source then
        return
    end
    sessionKmByVehicle[source] = nil
    gearStateByVehicle[source] = nil
    if source == activeVehicle then
        activeVehicle = nil
        vehicleDataCache.vehicle = nil
        lastPosX, lastPosY, lastPosZ = nil, nil, nil
    end
end)

addEventHandler("onClientElementDataChange", root, function(key, _, newVal)
    local ed = Config.ElementData or {}
    if source == localPlayer then
        if key == "loggedin" then playerFlags.loggedin = (newVal ~= false)
        elseif key == "screen" then playerFlags.screen = (newVal == true)
        elseif key == "hud" then playerFlags.hud = (newVal == true)
        elseif key == "SEQUESTRANDO:Vitima" then playerFlags.victim = (newVal == true)
        elseif key == (ed.seatbelt or "veh:ov") then playerFlags.seatbelt = (newVal == true)
        end
        return
    end
    if source ~= activeVehicle or not isElement(activeVehicle) then
        return
    end
    if key == (ed.fuel or "veh:fuel") then
        local raw = tonumber(newVal)
        vehicleDataCache.fuel = raw and floor(MtaSpeedoUi.clamp(raw, 0, 100) + 0.5) or 100
    elseif key == (ed.indicatorLeft or "i:left") then
        vehicleDataCache.turnLeft = (newVal == true)
    elseif key == (ed.indicatorRight or "i:right") then
        vehicleDataCache.turnRight = (newVal == true)
    elseif key == (ed.customLocked or "cl_vehiclelocked") then
        vehicleDataCache.customLocked = (newVal == true)
    elseif key == (ed.handbrake or "kezifek") then
        vehicleDataCache.handbrake = (newVal == true)
    else
        vehicleDataCache.baseOdometerKm = readBaseOdometerFromVehicle(activeVehicle)
    end
end)
