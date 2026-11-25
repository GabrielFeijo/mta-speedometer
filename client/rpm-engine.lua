MtaSpeedoRpm = {}

local abs = math.abs
local max = math.max
local min = math.min
local sin = math.sin
local exp = math.exp

local HANDLING_REFRESH_MS = 2000
local MIN_TOP_KMH = 35
local HANDLING_TOP_FACTOR = 0.96
local REVERSE_DOT_THRESHOLD = -0.015
local AIRBORNE_FREE_REV_SEC = 0.18

local GEAR_CURVES = {
    [1] = { 1.00 },
    [2] = { 0.54, 1.00 },
    [3] = { 0.38, 0.70, 1.00 },
    [4] = { 0.30, 0.55, 0.79, 1.00 },
    [5] = { 0.27, 0.48, 0.68, 0.85, 1.00 },
    [6] = { 0.23, 0.41, 0.58, 0.73, 0.87, 1.00 },
}

local stateByVehicle = setmetatable({}, { __mode = "k" })
local scratchBaseTops = {}
local scratchGearTops = {}
local scratchLearned = {}
local scratchFilled = false
local estimateMetrics = {}
local estimateMetricsCount = 0
local ESTIMATE_CACHE_MAX = 48
local scratchState = {
    topKmh = 200,
    numGears = 5,
    lastGear = 0,
    smoothedRpm = 0,
    shiftTimer = 0,
    airTime = 0,
    startupTimer = 0,
    wasEngineOn = nil,
    baseTops = scratchBaseTops,
    gearTops = scratchGearTops,
    learned = scratchLearned,
}

local function readHandlingMetrics(vehicle)
    local maxVel = 200
    local numGears = 5
    if type(getVehicleHandling) == "function" and isElement(vehicle) then
        local h = getVehicleHandling(vehicle)
        if type(h) == "table" then
            maxVel = tonumber(h.maxVelocity) or maxVel
            numGears = MtaSpeedoUi.clamp(tonumber(h.numberOfGears) or 5, 1, 6)
        end
    end
    return max(MIN_TOP_KMH, maxVel * HANDLING_TOP_FACTOR), numGears
end

local function readEstimateMetrics(vehicle, now)
    local entry = estimateMetrics[vehicle]
    if entry and now >= entry.tick and (now - entry.tick) < HANDLING_REFRESH_MS then
        return entry.topKmh, entry.numGears
    end
    local topKmh, numGears = readHandlingMetrics(vehicle)
    if not entry then
        if estimateMetricsCount >= ESTIMATE_CACHE_MAX then
            estimateMetrics = {}
            estimateMetricsCount = 0
        end
        entry = {}
        estimateMetrics[vehicle] = entry
        estimateMetricsCount = estimateMetricsCount + 1
    end
    entry.topKmh = topKmh
    entry.numGears = numGears
    entry.tick = now
    return topKmh, numGears
end

local function fillGearTops(baseTarget, topsTarget, learnedTarget, topKmh, numGears)
    local gears = MtaSpeedoUi.clamp(numGears or 5, 1, 6)
    local curve = GEAR_CURVES[gears] or GEAR_CURVES[5]
    for g = 1, 6 do
        local frac = curve[g] or (1.0 + (g - gears) * 0.14)
        local val = max(12, topKmh * frac)
        baseTarget[g] = val
        topsTarget[g] = val
        if learnedTarget then
            learnedTarget[g] = nil
        end
    end
end

local function refreshHandlingState(vehicle, st, now)
    if st.handlingTick and now >= st.handlingTick and (now - st.handlingTick) < HANDLING_REFRESH_MS then
        return st.topKmh, st.numGears
    end
    local topKmh, numGears = readHandlingMetrics(vehicle)
    if abs(topKmh - st.topKmh) > 1.0 or numGears ~= st.numGears then
        st.topKmh = topKmh
        st.numGears = numGears
        fillGearTops(st.baseTops, st.gearTops, st.learned, topKmh, numGears)
    end
    st.handlingTick = now
    return st.topKmh, st.numGears
end

local function getOrCreateState(vehicle, now)
    local st = stateByVehicle[vehicle]
    if st then
        refreshHandlingState(vehicle, st, now)
        return st
    end
    local topKmh, numGears = readHandlingMetrics(vehicle)
    local baseTops = {}
    local gearTops = {}
    local learned = {}
    fillGearTops(baseTops, gearTops, learned, topKmh, numGears)
    st = {
        topKmh = topKmh,
        numGears = numGears,
        handlingTick = now,
        lastGear = 0,
        smoothedRpm = 0,
        shiftTimer = 0,
        airTime = 0,
        startupTimer = 0,
        wasEngineOn = nil,
        baseTops = baseTops,
        gearTops = gearTops,
        learned = learned,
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

local function computeAircraftRpm(vehicle, speedKmh, vz, maxRpm, accel, brakeReverse, now)
    local onGround = isVehicleOnGround(vehicle)
    if onGround and speedKmh < 3.0 and not accel then
        return maxRpm * 0.34 + sin(now / 120) * 35
    end
    local speedFrac = MtaSpeedoUi.clamp(speedKmh / 240.0, 0, 1)
    local climbBoost = MtaSpeedoUi.clamp((vz or 0) * 1.4, -0.08, 0.16)
    local throttleBoost = accel and 0.14 or (brakeReverse and -0.08 or 0.0)
    local loadFrac = MtaSpeedoUi.clamp(0.62 + speedFrac * 0.26 + climbBoost + throttleBoost, 0.36, 0.98)
    return maxRpm * loadFrac + sin(now / 70) * 30
end

local function computeMarineRpm(speedKmh, idleRpm, maxRpm, accel, brakeReverse, now)
    if speedKmh < 1.2 and not accel and not brakeReverse then
        return idleRpm + sin(now / 140) * 25
    end
    local speedFrac = MtaSpeedoUi.clamp(speedKmh / 145.0, 0, 1)
    local throttleBoost = (accel or brakeReverse) and 0.18 or -0.06
    local loadFrac = MtaSpeedoUi.clamp(0.24 + (speedFrac ^ 0.82) * 0.64 + throttleBoost, 0.14, 0.97)
    return idleRpm + (maxRpm - idleRpm) * loadFrac + sin(now / 65) * 24
end

local function calibrateUpshift(st, prevGear, nextGear, speedKmh)
    if nextGear ~= (prevGear + 1) or prevGear < 1 or prevGear >= st.numGears or speedKmh < 8 then
        return
    end
    local minBound = max(10, st.topKmh * 0.10)
    local maxBound = st.topKmh * 1.25
    local clampedSpd = MtaSpeedoUi.clamp(speedKmh, minBound, maxBound)
    if st.learned[prevGear] then
        st.gearTops[prevGear] = st.gearTops[prevGear] * 0.35 + clampedSpd * 0.65
    else
        st.gearTops[prevGear] = clampedSpd
        st.learned[prevGear] = true
    end
    local ratioScale = st.gearTops[prevGear] / max(10, st.baseTops[prevGear])
    for g = prevGear + 1, 6 do
        if not st.learned[g] then
            st.gearTops[g] = max(st.gearTops[g - 1] * 1.14, st.baseTops[g] * ratioScale)
        elseif st.gearTops[g] < st.gearTops[g - 1] * 1.12 then
            st.gearTops[g] = st.gearTops[g - 1] * 1.12
        end
    end
end

local function computeGroundRpm(st, category, speedKmh, fwdDot, gearNum, onGround, accel, brakeReverse, handbrake, hudCfg, now, allowLearning)
    local rawIdle = hudCfg.idleRpm or 720
    local idleBase = (category == "moto") and (rawIdle * 1.35) or rawIdle
    local maxRpm = max(1, hudCfg.maxRpm or 9000)
    local redlineRatio = MtaSpeedoUi.clamp(hudCfg.redlineRatio or 0.88, 0.70, 0.94)
    local shiftRpm = maxRpm * min(0.94, redlineRatio + 0.02)
    local limiterLow = maxRpm * min(0.96, redlineRatio + 0.065)
    local limiterHigh = maxRpm * 0.985

    local organicIdle = idleBase + sin(now / 165) * 14 + sin(now / 73) * 8
    local flare = (st.startupTimer > 0) and ((st.startupTimer / 0.45) * 850) or 0

    local rawGear = tonumber(gearNum) or 0
    local isReversing = (rawGear == 0 and fwdDot < REVERSE_DOT_THRESHOLD)

    if speedKmh < 1.5 or (rawGear == 0 and not isReversing) then
        if allowLearning then
            st.lastGear = (rawGear >= 1 and speedKmh >= 1.5) and MtaSpeedoUi.clamp(rawGear, 1, 6) or 0
        end
        if accel and (brakeReverse or handbrake) then
            local pulse = ((now % 76) < 38) and 180 or -180
            return maxRpm * 0.82 + pulse, false
        end
        if accel then
            return idleBase + (maxRpm - idleBase) * 0.46, false
        end
        if brakeReverse then
            return idleBase + (maxRpm - idleBase) * 0.14, false
        end
        return organicIdle + flare, false
    end

    if isReversing then
        if allowLearning then
            st.lastGear = 0
        end
        local reverseTop = max(24, min(55, st.topKmh * 0.25))
        local revWheelRpm = (speedKmh / reverseTop) * (maxRpm * 0.82)
        if brakeReverse then
            return MtaSpeedoUi.clamp(max(idleBase + 750, revWheelRpm + 140), idleBase, maxRpm * 0.90), false
        end
        return max(idleBase + 40, revWheelRpm - 140), false
    end

    local effectiveGear = MtaSpeedoUi.clamp(rawGear, 1, 6)
    local isUpshift = false
    if allowLearning then
        local prevGear = st.lastGear
        if effectiveGear > prevGear and prevGear >= 1 then
            isUpshift = true
            if accel and onGround then
                calibrateUpshift(st, prevGear, effectiveGear, speedKmh)
            end
        end
        st.lastGear = effectiveGear
    end

    if st.airTime >= AIRBORNE_FREE_REV_SEC then
        if accel then
            return ((now % 76) < 38) and limiterHigh or limiterLow, isUpshift
        end
        return organicIdle, isUpshift
    end

    local gearTop = st.gearTops[effectiveGear] or st.topKmh
    local wheelRpm = (speedKmh / max(10, gearTop)) * shiftRpm

    if accel then
        if speedKmh < 10 and (brakeReverse or handbrake) then
            local pulse = ((now % 76) < 38) and 180 or -180
            return maxRpm * 0.82 + pulse, isUpshift
        end
        local rpm
        if effectiveGear == 1 and speedKmh < (gearTop * 0.38) then
            local zone = max(1, gearTop * 0.38)
            local slip = 1 - (speedKmh / zone)
            local clutchFloor = idleBase + 850 + (1 - slip) * 1200
            rpm = max(clutchFloor, wheelRpm + slip * 680)
        else
            rpm = max(idleBase + 160, wheelRpm + 110)
        end
        if rpm >= limiterLow then
            if effectiveGear >= st.numGears or rpm > limiterHigh then
                return ((now % 76) < 38) and limiterHigh or limiterLow, isUpshift
            end
            return limiterHigh, isUpshift
        end
        return min(maxRpm, rpm), isUpshift
    end

    return max(idleBase + 40, wheelRpm - 160), isUpshift
end

local function computeTargetRpm(vehicle, st, category, speedKmh, fwdDot, vz, gearNum, engineOn, onGround, now, allowLearning)
    if category == "bicycle" then
        return 0, false, false
    end

    local accel, brakeReverse, handbrake = readDriverControls(vehicle)
    if not engineOn then
        return 0, false, handbrake
    end

    local hudCfg = MtaSpeedoConfig.HUD or {}
    local idleRpm = hudCfg.idleRpm or 720
    local maxRpm = max(1, hudCfg.maxRpm or 9000)

    if category == "air" then
        return computeAircraftRpm(vehicle, speedKmh, vz, maxRpm, accel, brakeReverse, now), false, handbrake
    end
    if category == "boat" then
        return computeMarineRpm(speedKmh, idleRpm, maxRpm, accel, brakeReverse, now), false, handbrake
    end

    local rpm, isUpshift = computeGroundRpm(st, category, speedKmh, fwdDot, gearNum, onGround, accel, brakeReverse, handbrake, hudCfg, now, allowLearning)
    return rpm, isUpshift, handbrake
end

function MtaSpeedoRpm.sample(vehicle, category, speedKmh, fwdDot, vz, gearNum, engineOn, dt, now)
    local st = getOrCreateState(vehicle, now)

    if st.wasEngineOn == nil then
        st.wasEngineOn = engineOn
    elseif not st.wasEngineOn and engineOn then
        st.wasEngineOn = true
        st.startupTimer = 0.45
    elseif not engineOn then
        st.wasEngineOn = false
        st.startupTimer = 0
    end

    st.startupTimer = max(0, st.startupTimer - dt)
    st.shiftTimer = max(0, st.shiftTimer - dt)

    local isGroundCat = (category == "auto" or category == "moto" or category == "quad")
    local onGround = (not isGroundCat) or (isVehicleOnGround(vehicle) == true)
    if isGroundCat and not onGround and speedKmh > 5 then
        st.airTime = st.airTime + dt
    else
        st.airTime = 0
    end

    local targetRpm, isUpshift, handbrakePressed = computeTargetRpm(vehicle, st, category, speedKmh, fwdDot, vz, gearNum, engineOn, onGround, now, true)
    if isUpshift then
        st.shiftTimer = 0.22
    end

    local isMoto = (category == "moto")
    local rate
    if st.shiftTimer > 0 then
        rate = isMoto and 21.0 or 17.0
    elseif targetRpm > st.smoothedRpm then
        rate = isMoto and 17.0 or 13.0
    else
        rate = isMoto and 12.0 or 8.5
    end

    local alpha = 1.0 - exp(-dt * rate)
    local nextRpm = MtaSpeedoUi.lerp(st.smoothedRpm, targetRpm, alpha)
    if nextRpm < 15 then
        nextRpm = 0
    end
    st.smoothedRpm = nextRpm
    local maxRpm = max(1, (MtaSpeedoConfig.HUD and MtaSpeedoConfig.HUD.maxRpm) or 9000)
    return nextRpm, MtaSpeedoUi.clamp(nextRpm / maxRpm, 0, 1), handbrakePressed
end

function MtaSpeedoRpm.estimate(vehicle, category, speedKmh, fwdDot, vz, gearNum, engineOn, now)
    local onGround = (category ~= "auto" and category ~= "moto" and category ~= "quad") or (isVehicleOnGround(vehicle) ~= false)
    local st = stateByVehicle[vehicle]
    if st then
        refreshHandlingState(vehicle, st, now)
        local targetRpm = computeTargetRpm(vehicle, st, category, speedKmh, fwdDot, vz, gearNum, engineOn, onGround, now, false)
        return targetRpm
    end
    local topKmh, numGears = readEstimateMetrics(vehicle, now)
    if not scratchFilled or scratchState.topKmh ~= topKmh or scratchState.numGears ~= numGears then
        scratchState.topKmh = topKmh
        scratchState.numGears = numGears
        fillGearTops(scratchBaseTops, scratchGearTops, scratchLearned, topKmh, numGears)
        scratchFilled = true
    end
    scratchState.lastGear = 0
    scratchState.smoothedRpm = 0
    scratchState.shiftTimer = 0
    scratchState.airTime = 0
    scratchState.startupTimer = 0
    scratchState.wasEngineOn = engineOn
    local targetRpm = computeTargetRpm(vehicle, scratchState, category, speedKmh, fwdDot, vz, gearNum, engineOn, onGround, now, false)
    return targetRpm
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
    st.shiftTimer = 0
    st.airTime = 0
    st.startupTimer = 0
    st.wasEngineOn = nil
    st.lastGear = isElement(vehicle) and (getVehicleCurrentGear(vehicle) or 0) or 0
end

function MtaSpeedoRpm.clearVehicle(vehicle)
    stateByVehicle[vehicle] = nil
end
