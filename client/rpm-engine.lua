MtaSpeedoRpm = {}

local max = math.max
local min = math.min
local sin = math.sin
local exp = math.exp

local HANDLING_REFRESH_MS = 2000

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

local stateByVehicle = setmetatable({}, { __mode = "k" })

local function readHandlingMetrics(vehicle)
    local maxVel = 220
    local numGears = 5
    if type(getVehicleHandling) == "function" and isElement(vehicle) then
        local h = getVehicleHandling(vehicle)
        if type(h) == "table" then
            maxVel = tonumber(h.maxVelocity) or maxVel
            numGears = MtaSpeedoUi.clamp(tonumber(h.numberOfGears) or 5, 1, 6)
        end
    end
    return max(190, maxVel * 1.22), numGears
end

local function buildDefaultShiftIn(topKmh)
    return {
        [1] = 0,
        [2] = topKmh * 0.22,
        [3] = topKmh * 0.42,
        [4] = topKmh * 0.63,
        [5] = topKmh * 0.82,
        [6] = topKmh * 0.96,
    }
end

local function refreshHandlingState(vehicle, st, now)
    if st.handlingTick and (now - st.handlingTick) < HANDLING_REFRESH_MS then
        return st.topKmh, st.numGears
    end
    local topKmh, numGears = readHandlingMetrics(vehicle)
    st.topKmh = topKmh
    st.numGears = numGears
    st.handlingTick = now
    return topKmh, numGears
end

local function getOrCreateState(vehicle, now)
    local st = stateByVehicle[vehicle]
    if st then
        refreshHandlingState(vehicle, st, now)
        return st
    end
    local topKmh, numGears = readHandlingMetrics(vehicle)
    st = {
        topKmh = topKmh,
        numGears = numGears,
        handlingTick = now,
        lastGear = 0,
        smoothedRpm = 0,
        shiftIn = buildDefaultShiftIn(topKmh),
        shiftOut = {},
    }
    stateByVehicle[vehicle] = st
    return st
end

local function readDriverControls(vehicle)
    local driver = isElement(vehicle) and getVehicleController(vehicle) or nil
    if not isElement(driver) then
        return false, false, false
    end
    local accel = getPedControlState(driver, "accelerate") == true
    local brakeReverse = getPedControlState(driver, "brake_reverse") == true
    local handbrake = getPedControlState(driver, "handbrake") == true
    return accel, brakeReverse, handbrake
end

function MtaSpeedoRpm.isDriverHandbrakePressed(vehicle)
    local driver = isElement(vehicle) and getVehicleController(vehicle) or nil
    return isElement(driver) and getPedControlState(driver, "handbrake") == true or false
end

local function computeIdleOrRevRpm(idleRpm, maxRpm, accel, braking, now)
    if accel and braking then
        return maxRpm * 0.74 + sin(now / 45) * 90
    end
    if accel then
        return maxRpm * 0.46
    end
    return idleRpm + sin(now / 150) * 28
end

local function computeAircraftRpm(vehicle, speedKmh, vz, maxRpm, accel, brakeReverse, now)
    local onGround = isVehicleOnGround(vehicle)
    if onGround and speedKmh < 3.0 and not accel then
        return maxRpm * 0.34 + sin(now / 120) * 35
    end
    local speedFrac = MtaSpeedoUi.clamp(speedKmh / 240.0, 0, 1)
    local climbBoost = MtaSpeedoUi.clamp((vz or 0) * 1.4, -0.08, 0.16)
    local throttleBoost = accel and 0.14 or (brakeReverse and -0.08 or 0.0)
    local loadFrac = MtaSpeedoUi.clamp(0.62 + speedFrac * 0.22 + climbBoost + throttleBoost, 0.36, 0.94)
    return maxRpm * loadFrac + sin(now / 70) * 30
end

local function computeMarineRpm(speedKmh, idleRpm, maxRpm, accel, brakeReverse, now)
    if speedKmh < 1.2 and not accel and not brakeReverse then
        return idleRpm + sin(now / 140) * 25
    end
    local speedFrac = MtaSpeedoUi.clamp(speedKmh / 145.0, 0, 1)
    local throttleBoost = (accel or brakeReverse) and 0.16 or -0.06
    local loadFrac = MtaSpeedoUi.clamp(0.24 + (speedFrac ^ 0.82) * 0.62 + throttleBoost, 0.14, 0.93)
    return idleRpm + (maxRpm - idleRpm) * loadFrac + sin(now / 65) * 24
end

local function updateShiftLearning(st, effectiveGear, speedKmh, idleRpm, maxRpm)
    if effectiveGear == st.lastGear then
        return
    end
    if effectiveGear > st.lastGear and st.lastGear >= 1 and speedKmh > 10 then
        st.shiftOut[st.lastGear] = max(st.shiftOut[st.lastGear] or 0, speedKmh)
        st.shiftIn[effectiveGear] = speedKmh
        st.smoothedRpm = min(st.smoothedRpm, idleRpm + (maxRpm - idleRpm) * 0.42)
        st.lastGear = effectiveGear
        return
    end
    if effectiveGear < st.lastGear and effectiveGear >= 1 then
        if st.shiftIn[effectiveGear] and speedKmh < st.shiftIn[effectiveGear] then
            st.shiftIn[effectiveGear] = max(0, speedKmh * 0.75)
        end
    end
    st.lastGear = effectiveGear
end

local function computeTargetRpm(vehicle, st, category, speedKmh, fwdDot, vz, gearNum, engineOn, now, allowLearning)
    if not engineOn or category == "bicycle" then
        return 0
    end

    local hudCfg = MtaSpeedoConfig.HUD or {}
    local idleRpm = hudCfg.idleRpm or 720
    local maxRpm = hudCfg.maxRpm or 9000
    local accel, brakeReverse, handbrake = readDriverControls(vehicle)

    if category == "air" then
        return computeAircraftRpm(vehicle, speedKmh, vz, maxRpm, accel, brakeReverse, now)
    end
    if category == "boat" then
        return computeMarineRpm(speedKmh, idleRpm, maxRpm, accel, brakeReverse, now)
    end

    if speedKmh < 1.5 then
        if allowLearning then
            st.lastGear = 1
        end
        return computeIdleOrRevRpm(idleRpm, maxRpm, accel, brakeReverse or handbrake, now)
    end

    local isReversing = (gearNum == 0 and fwdDot < -0.015)
    local throttleActive = isReversing and brakeReverse or accel
    local effectiveGear = MtaSpeedoUi.clamp(tonumber(gearNum) or 1, 1, 6)

    if allowLearning then
        updateShiftLearning(st, effectiveGear, speedKmh, idleRpm, maxRpm)
    end

    local topKmh = st.topKmh
    local numGears = st.numGears
    local gearFloor = (effectiveGear == 1) and 0 or (st.shiftIn[effectiveGear] or (topKmh * (DEFAULT_GEAR_RATIOS[effectiveGear - 1] or 0.4)))
    if effectiveGear > 1 and speedKmh < gearFloor then
        gearFloor = max(0, min(gearFloor, speedKmh - 8))
    end

    local minSpan = MIN_GEAR_SPAN_KMH[effectiveGear] or 60
    local defaultCap = topKmh * (DEFAULT_GEAR_RATIOS[effectiveGear] or 1.0)
    local estCap = max(gearFloor + minSpan, st.shiftOut[effectiveGear] or 0, defaultCap)

    if allowLearning and speedKmh > (estCap - 8) then
        estCap = speedKmh + max(12, minSpan * 0.28)
        st.shiftOut[effectiveGear] = estCap
    elseif speedKmh > (estCap - 8) then
        estCap = speedKmh + max(12, minSpan * 0.28)
    end

    local span = max(minSpan * 0.75, estCap - gearFloor)
    local norm = MtaSpeedoUi.clamp((speedKmh - gearFloor) / span, -0.25, 1.0)
    local postShiftRpmFrac = (effectiveGear > 1) and 0.40 or 0.12
    local peakRpmFrac = (effectiveGear < numGears) and 0.88 or 0.92

    local curved = (norm >= 0)
        and (postShiftRpmFrac + (peakRpmFrac - postShiftRpmFrac) * (norm ^ 0.86))
        or (postShiftRpmFrac + (norm * 0.45))

    if not throttleActive then
        curved = max(0.15, curved - 0.10)
    elseif effectiveGear >= numGears and norm > 0.86 then
        curved = curved + sin(now / 55) * 0.012
    end

    return idleRpm + (maxRpm - idleRpm) * MtaSpeedoUi.clamp(curved, 0.12, 0.94)
end

function MtaSpeedoRpm.sample(vehicle, category, speedKmh, fwdDot, vz, gearNum, engineOn, dt, now)
    local st = getOrCreateState(vehicle, now)
    local targetRpm = computeTargetRpm(vehicle, st, category, speedKmh, fwdDot, vz, gearNum, engineOn, now, true)
    local alpha = 1.0 - exp(-dt * 14.0)
    local nextRpm = MtaSpeedoUi.lerp(st.smoothedRpm, targetRpm, alpha)
    if nextRpm < 15 then
        nextRpm = 0
    end
    st.smoothedRpm = nextRpm
    local maxRpm = (MtaSpeedoConfig.HUD and MtaSpeedoConfig.HUD.maxRpm) or 9000
    return nextRpm, MtaSpeedoUi.clamp(nextRpm / maxRpm, 0, 1)
end

function MtaSpeedoRpm.estimate(vehicle, category, speedKmh, fwdDot, vz, gearNum, engineOn, now)
    local st = stateByVehicle[vehicle]
    if st then
        refreshHandlingState(vehicle, st, now)
        return computeTargetRpm(vehicle, st, category, speedKmh, fwdDot, vz, gearNum, engineOn, now, false)
    end
    local topKmh, numGears = readHandlingMetrics(vehicle)
    local tempState = {
        topKmh = topKmh,
        numGears = numGears,
        shiftIn = buildDefaultShiftIn(topKmh),
        shiftOut = {},
        lastGear = 0,
        smoothedRpm = 0,
    }
    return computeTargetRpm(vehicle, tempState, category, speedKmh, fwdDot, vz, gearNum, engineOn, now, false)
end

function MtaSpeedoRpm.getSmoothed(vehicle)
    local st = stateByVehicle[vehicle]
    return st and st.smoothedRpm or nil
end

function MtaSpeedoRpm.resetSmoothing(vehicle)
    local st = stateByVehicle[vehicle]
    if not st then
        return
    end
    st.smoothedRpm = 0
    st.lastGear = isElement(vehicle) and (getVehicleCurrentGear(vehicle) or 0) or 0
end

function MtaSpeedoRpm.clearVehicle(vehicle)
    stateByVehicle[vehicle] = nil
end
