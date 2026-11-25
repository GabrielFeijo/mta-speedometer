MtaSpeedoTelemetry = {}

local floor = math.floor
local max = math.max
local min = math.min
local sqrt = math.sqrt
local atan2 = math.atan2
local deg = math.deg

local MECH_SAMPLE_INTERVAL_MS = 80
local MIN_VEHICLE_HEALTH = 250
local VEHICLE_HEALTH_SPAN = 7.5
local MIN_ODO_STEP_SQ = 0.25
local TELEPORT_STEP_SQ = 7225
local MTA_VEL_TO_MPS = 50.0

local lastSampleTick = 0
local lastMechTick = 0
local lastPosX, lastPosY, lastPosZ = nil, nil, nil
local activeVehicle = nil
local boundVehicle = nil
local initialSynced = false

local sessionKmByVehicle = setmetatable({}, { __mode = "k" })
local lastSyncedOdoByVehicle = setmetatable({}, { __mode = "k" })

local odometerKeySet = {}
local hideFlagKeySet = {}
local playerWatchedKeys = {}
local vehicleWatchedKeys = {}

local keyLogin = "loggedin"
local keySeatbelt = "veh:seatbelt"
local keyFuel = "veh:fuel"
local keyTurnLeft = "i:left"
local keyTurnRight = "i:right"
local keyLocked = "cl_vehiclelocked"
local keyHandbrake = "veh:handbrake"
local keyWindows = "veh:windowsOpen"

local function initLookupSets()
    local ed = MtaSpeedoConfig.ElementData or {}
    local pf = MtaSpeedoConfig.PlayerFlags or {}
    keyLogin = pf.requireLoggedIn or keyLogin
    keySeatbelt = ed.seatbelt or keySeatbelt
    keyFuel = ed.fuel or keyFuel
    keyTurnLeft = ed.indicatorLeft or keyTurnLeft
    keyTurnRight = ed.indicatorRight or keyTurnRight
    keyLocked = ed.customLocked or keyLocked
    keyHandbrake = ed.handbrake or keyHandbrake
    keyWindows = ed.windowsOpen or keyWindows

    local odoKeys = ed.odometerKeys or { "veh:odometer", "veh:km", "odometer" }
    for i = 1, #odoKeys do
        odometerKeySet[odoKeys[i]] = true
        vehicleWatchedKeys[odoKeys[i]] = true
    end
    local hideKeys = pf.hideWhenTrue or { "screen", "hud", "SEQUESTRANDO:Vitima" }
    for i = 1, #hideKeys do
        hideFlagKeySet[hideKeys[i]] = true
        playerWatchedKeys[hideKeys[i]] = true
    end

    playerWatchedKeys[keyLogin] = true
    playerWatchedKeys[keySeatbelt] = true
    vehicleWatchedKeys[keyFuel] = true
    vehicleWatchedKeys[keyTurnLeft] = true
    vehicleWatchedKeys[keyTurnRight] = true
    vehicleWatchedKeys[keyLocked] = true
    vehicleWatchedKeys[keyHandbrake] = true
    vehicleWatchedKeys[keyWindows] = true
end

initLookupSets()

local playerFlags = {
    loggedin = true,
    hiddenCount = 0,
    hiddenMap = {},
    seatbelt = false,
}

local vehicleDataCache = {
    vehicle = nil,
    fuel = 100,
    turnLeft = false,
    turnRight = false,
    customLocked = false,
    handbrake = false,
    baseOdometerKm = 0,
}

local wheelsData = { 0, 0, 0, 0 }

local telemetryData = {
    model = 0,
    category = "auto",
    vType = "Automobile",
    isCompact = false,
    isHidden = false,
    hasTurnSignals = true,
    hasHandbrakeControl = true,
    wheelCount = 4,
    hasRetractableGear = false,
    landingGearDown = nil,
    seatbeltSupported = false,
    hasWindows = true,
    speedKmh = 0,
    knots = 0,
    altitudeM = 0,
    verticalSpeedMps = 0,
    headingDeg = 0,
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
    seatbeltFastened = false,
    lightsOn = false,
    locked = false,
    handbrake = false,
    windowOpen = false,
    turnLeft = false,
    turnRight = false,
    odometerKm = 0,
}

local function isVehicleElement(el)
    return isElement(el) and getElementType(el) == "vehicle"
end

local function setHiddenFlag(key, active)
    local prev = playerFlags.hiddenMap[key] == true
    local nextVal = (active == true)
    if prev == nextVal then
        return false
    end
    playerFlags.hiddenMap[key] = nextVal
    playerFlags.hiddenCount = max(0, playerFlags.hiddenCount + (nextVal and 1 or -1))
    return true
end

local function isFlagEnabled(val)
    return val == true or val == 1
end

local function readBaseOdometerFromVehicle(vehicle)
    if not isElement(vehicle) then
        return 0, false
    end
    local ed = MtaSpeedoConfig.ElementData or {}
    local keys = ed.odometerKeys or { "veh:odometer", "veh:km", "odometer" }
    local scales = ed.odometerKeyScales or {}
    local legacyMeterKeys = ed.odometerMeterKeys or {}
    for i = 1, #keys do
        local key = keys[i]
        local raw = tonumber(getElementData(vehicle, key))
        if raw and raw >= 0 then
            local scale = tonumber(scales[key])
            if not scale then
                scale = legacyMeterKeys[key] and 0.001 or 1.0
            end
            return raw * scale, true
        end
    end
    return 0, false
end

local function syncPlayerFlagsFromData()
    local ed = MtaSpeedoConfig.ElementData or {}
    local pf = MtaSpeedoConfig.PlayerFlags or {}
    local loginKey = pf.requireLoggedIn or "loggedin"
    playerFlags.loggedin = getElementData(localPlayer, loginKey) ~= false
    playerFlags.hiddenCount = 0
    for key in pairs(hideFlagKeySet) do
        local isSet = getElementData(localPlayer, key) == true
        playerFlags.hiddenMap[key] = isSet
        if isSet then
            playerFlags.hiddenCount = playerFlags.hiddenCount + 1
        end
    end
    playerFlags.seatbelt = getElementData(localPlayer, ed.seatbelt or "veh:seatbelt") == true
end

local function syncVehicleElementData(vehicle)
    if not isVehicleElement(vehicle) then
        vehicleDataCache.vehicle = nil
        return
    end
    local ed = MtaSpeedoConfig.ElementData or {}
    local rawFuel = tonumber(getElementData(vehicle, ed.fuel or "veh:fuel"))
    local baseKm, hasOdo = readBaseOdometerFromVehicle(vehicle)
    vehicleDataCache.vehicle = vehicle
    vehicleDataCache.fuel = rawFuel and floor(MtaSpeedoUi.clamp(rawFuel, 0, 100) + 0.5) or 100
    vehicleDataCache.turnLeft = getElementData(vehicle, ed.indicatorLeft or "i:left") == true
    vehicleDataCache.turnRight = getElementData(vehicle, ed.indicatorRight or "i:right") == true
    vehicleDataCache.customLocked = getElementData(vehicle, ed.customLocked or "cl_vehiclelocked") == true
    vehicleDataCache.handbrake = isFlagEnabled(getElementData(vehicle, ed.handbrake or "veh:handbrake"))
    vehicleDataCache.baseOdometerKm = baseKm
    if hasOdo and lastSyncedOdoByVehicle[vehicle] ~= baseKm then
        lastSyncedOdoByVehicle[vehicle] = baseKm
        sessionKmByVehicle[vehicle] = 0
    end
end

function MtaSpeedoTelemetry.isPlayerHudSuppressed()
    return not playerFlags.loggedin or playerFlags.hiddenCount > 0
end

function MtaSpeedoTelemetry.isVehicleHidden(vehicle)
    if vehicle ~= nil and vehicle == activeVehicle then
        return telemetryData.isHidden == true
    end
    if not isVehicleElement(vehicle) then
        return false
    end
    return MtaSpeedoProfile.isHiddenType(getVehicleType(vehicle))
end

function MtaSpeedoTelemetry.hasActiveVehicle()
    return activeVehicle ~= nil or boundVehicle ~= nil
end

function MtaSpeedoTelemetry.isActiveVehicle(vehicle)
    return vehicle ~= nil and vehicle == activeVehicle
end

local function onActiveVehicleDataChange(key, _, newVal)
    if not vehicleWatchedKeys[key] or source ~= activeVehicle then
        return
    end
    if key == keyFuel then
        local raw = tonumber(newVal)
        vehicleDataCache.fuel = raw and floor(MtaSpeedoUi.clamp(raw, 0, 100) + 0.5) or 100
        return
    end
    if key == keyTurnLeft then
        vehicleDataCache.turnLeft = (newVal == true)
        return
    end
    if key == keyTurnRight then
        vehicleDataCache.turnRight = (newVal == true)
        return
    end
    if key == keyLocked then
        vehicleDataCache.customLocked = (newVal == true)
        return
    end
    if key == keyHandbrake then
        vehicleDataCache.handbrake = isFlagEnabled(newVal)
        return
    end
    if key == keyWindows then
        if telemetryData.hasWindows then
            telemetryData.windowOpen = (newVal == true)
        end
        return
    end
    if odometerKeySet[key] then
        local baseKm, hasOdo = readBaseOdometerFromVehicle(activeVehicle)
        vehicleDataCache.baseOdometerKm = baseKm
        if hasOdo and lastSyncedOdoByVehicle[activeVehicle] ~= baseKm then
            lastSyncedOdoByVehicle[activeVehicle] = baseKm
            sessionKmByVehicle[activeVehicle] = 0
        end
    end
end

local function onActiveVehicleDestroy()
    if source then
        sessionKmByVehicle[source] = nil
        lastSyncedOdoByVehicle[source] = nil
        MtaSpeedoRpm.clearVehicle(source)
    end
    if source == activeVehicle then
        MtaSpeedoTelemetry.onVehicleExit()
    end
end

local function unbindActiveVehicle()
    if boundVehicle and isElement(boundVehicle) then
        removeEventHandler("onClientElementDataChange", boundVehicle, onActiveVehicleDataChange)
        removeEventHandler("onClientElementDestroy", boundVehicle, onActiveVehicleDestroy)
    end
    boundVehicle = nil
end

local function bindActiveVehicle(vehicle)
    if boundVehicle == vehicle then
        return
    end
    unbindActiveVehicle()
    if isVehicleElement(vehicle) then
        addEventHandler("onClientElementDataChange", vehicle, onActiveVehicleDataChange, false)
        addEventHandler("onClientElementDestroy", vehicle, onActiveVehicleDestroy, false)
        boundVehicle = vehicle
    end
end

local function onLocalPlayerDataChange(key, _, newVal)
    if not playerWatchedKeys[key] or source ~= localPlayer then
        return
    end
    if key == keyLogin then
        playerFlags.loggedin = (newVal ~= false)
        if playerFlags.loggedin and MtaSpeedoHud and MtaSpeedoHud.wake then
            MtaSpeedoHud.wake()
        end
        return
    end
    if hideFlagKeySet[key] then
        local changed = setHiddenFlag(key, newVal == true)
        if changed and playerFlags.hiddenCount == 0 and MtaSpeedoHud and MtaSpeedoHud.wake then
            MtaSpeedoHud.wake()
        end
        return
    end
    if key == keySeatbelt then
        playerFlags.seatbelt = (newVal == true)
    end
end

local function computeRawSpeedAndKinematics(vehicle, category)
    local vx, vy, vz = getElementVelocity(vehicle)
    if not vx then
        return 0, 0, 0, 0
    end
    if category == nil then
        local model = getElementModel(vehicle)
        local vType = getVehicleType(vehicle)
        category = MtaSpeedoProfile.classify(model, vType)
    end
    local hudCfg = MtaSpeedoConfig.HUD or {}
    local factor = (category == "bicycle") and (hudCfg.bicycleSpeedFactor or 88.0) or (hudCfg.speedUnitFactor or 187.5)
    local speedSq = (category == "air") and (vx * vx + vy * vy + vz * vz) or (vx * vx + vy * vy)
    return sqrt(speedSq) * factor, vx, vy, vz
end

local function computeForwardDot(vehicle, vx, vy, vz)
    local m = getElementMatrix(vehicle)
    if not m then
        return 0, 0
    end
    local fwdX = m[2][1]
    local fwdY = m[2][2]
    local fwdZ = m[2][3]
    local fwdDot = vx * fwdX + vy * fwdY + vz * fwdZ
    local headingDeg = floor((deg(atan2(fwdX, fwdY)) % 360) + 0.5) % 360
    return fwdDot, headingDeg
end

local function updateSessionDistanceAndAltitude(vehicle)
    local px, py, pz = getElementPosition(vehicle)
    if not px then
        return vehicleDataCache.baseOdometerKm + (sessionKmByVehicle[vehicle] or 0), 0
    end
    if not lastPosX then
        lastPosX, lastPosY, lastPosZ = px, py, pz
        return vehicleDataCache.baseOdometerKm + (sessionKmByVehicle[vehicle] or 0), max(0, floor(pz + 0.5))
    end
    local dx = px - lastPosX
    local dy = py - lastPosY
    local dz = pz - lastPosZ
    local distSq = dx * dx + dy * dy + dz * dz
    if distSq >= TELEPORT_STEP_SQ then
        lastPosX, lastPosY, lastPosZ = px, py, pz
    elseif distSq >= MIN_ODO_STEP_SQ then
        sessionKmByVehicle[vehicle] = (sessionKmByVehicle[vehicle] or 0) + (sqrt(distSq) / 1000.0)
        lastPosX, lastPosY, lastPosZ = px, py, pz
    end
    return vehicleDataCache.baseOdometerKm + (sessionKmByVehicle[vehicle] or 0), max(0, floor(pz + 0.5))
end

local function refreshEngineHealth(vehicle, hudCfg)
    local rawHealth = MtaSpeedoUi.clamp(tonumber(getElementHealth(vehicle)) or 1000, MIN_VEHICLE_HEALTH, 1000)
    local enginePct = floor(MtaSpeedoUi.clamp((rawHealth - MIN_VEHICLE_HEALTH) / VEHICLE_HEALTH_SPAN, 0, 100) + 0.5)
    telemetryData.enginePct = enginePct
    telemetryData.engineTone = MtaSpeedoProfile.resolveThresholdTone(enginePct, hudCfg.engineCriticalPct or 25, hudCfg.engineWarnPct or 55)
end

local function refreshNitroState(vehicle)
    local cat = telemetryData.category
    if cat ~= "auto" and cat ~= "moto" and cat ~= "quad" then
        telemetryData.nosInstalled = false
        telemetryData.nosPct = 0
        telemetryData.nosActive = false
        return
    end
    local nosUpgrade = getVehicleUpgradeOnSlot(vehicle, 8)
    local nosInstalled = (nosUpgrade == 1008 or nosUpgrade == 1009 or nosUpgrade == 1010)
    telemetryData.nosInstalled = nosInstalled
    if not nosInstalled then
        telemetryData.nosPct = 0
        telemetryData.nosActive = false
        return
    end
    local lvl = type(getVehicleNitroLevel) == "function" and tonumber(getVehicleNitroLevel(vehicle)) or 0
    telemetryData.nosPct = floor(MtaSpeedoUi.clamp((lvl or 0) * 100, 0, 100) + 0.5)
    telemetryData.nosActive = type(isVehicleNitroActivated) == "function" and isVehicleNitroActivated(vehicle) == true or false
end

local function refreshWheelAndGearState(vehicle)
    if telemetryData.wheelCount > 0 then
        local fl, rl, fr, rr = getVehicleWheelStates(vehicle)
        wheelsData[1] = fl or 0
        wheelsData[2] = rl or 0
        wheelsData[3] = fr or 0
        wheelsData[4] = rr or 0
    end
    if telemetryData.hasRetractableGear and type(isVehicleLandingGearDown) == "function" then
        telemetryData.landingGearDown = isVehicleLandingGearDown(vehicle)
        return
    end
    telemetryData.landingGearDown = nil
end

local function resolveLightsState(vehicle, engineOn)
    local override = getVehicleOverrideLights(vehicle)
    if override == 2 then
        return true
    end
    if override == 1 then
        return false
    end
    local hudCfg = MtaSpeedoConfig.HUD or {}
    if hudCfg.inferAutoLights == false or not engineOn then
        return false
    end
    local startH = hudCfg.autoLightsStartHour or 20
    local endH = hudCfg.autoLightsEndHour or 6
    local hour = getTime()
    if startH > endH then
        return hour >= startH or hour < endH
    end
    return hour >= startH and hour < endH
end

local function refreshVehicleSwitches(vehicle, engineOn)
    telemetryData.lightsOn = resolveLightsState(vehicle, engineOn)
    telemetryData.locked = isVehicleLocked(vehicle) or vehicleDataCache.customLocked
    if telemetryData.hasWindows and type(isVehicleWindowOpen) == "function" then
        telemetryData.windowOpen = isVehicleWindowOpen(vehicle, 4)
            or isVehicleWindowOpen(vehicle, 2)
            or isVehicleWindowOpen(vehicle, 5)
            or isVehicleWindowOpen(vehicle, 3)
        return
    end
    telemetryData.windowOpen = false
end

local function refreshMechanicalTelemetry(vehicle, engineOn, now)
    if lastMechTick > 0 and now >= lastMechTick and (now - lastMechTick) < MECH_SAMPLE_INTERVAL_MS then
        return
    end
    lastMechTick = now
    local model = getElementModel(vehicle)
    if model ~= telemetryData.model then
        local vType = getVehicleType(vehicle) or "Automobile"
        MtaSpeedoProfile.populateCapabilities(model, vType, telemetryData)
    end
    local hudCfg = MtaSpeedoConfig.HUD or {}
    refreshEngineHealth(vehicle, hudCfg)
    refreshNitroState(vehicle)
    refreshWheelAndGearState(vehicle)
    refreshVehicleSwitches(vehicle, engineOn)
end

local function onVehicleChanged(vehicle)
    activeVehicle = vehicle
    bindActiveVehicle(vehicle)
    lastPosX, lastPosY, lastPosZ = getElementPosition(vehicle)
    lastMechTick = 0
    MtaSpeedoRpm.resetSmoothing(vehicle)
    syncVehicleElementData(vehicle)
    local model = getElementModel(vehicle)
    local vType = getVehicleType(vehicle) or "Automobile"
    MtaSpeedoProfile.populateCapabilities(model, vType, telemetryData)
end

function MtaSpeedoTelemetry.onVehicleExit()
    unbindActiveVehicle()
    activeVehicle = nil
    vehicleDataCache.vehicle = nil
    lastPosX, lastPosY, lastPosZ = nil, nil, nil
    lastSampleTick = 0
end

function MtaSpeedoTelemetry.sample(vehicle, now)
    now = now or getTickCount()
    local dt = (lastSampleTick > 0 and now >= lastSampleTick) and min(0.15, (now - lastSampleTick) / 1000.0) or 0.016
    lastSampleTick = now

    if vehicle ~= activeVehicle then
        onVehicleChanged(vehicle)
    end

    local category = telemetryData.category
    local isCompact = telemetryData.isCompact
    local speedKmh, vx, vy, vz = computeRawSpeedAndKinematics(vehicle, category)
    local fwdDot, headingDeg = computeForwardDot(vehicle, vx, vy, vz)
    local rawGear = getVehicleCurrentGear(vehicle) or 0
    local engineOn = isCompact or (getVehicleEngineState(vehicle) == true)

    local rpm, rpmRatio, driverHandbrake = MtaSpeedoRpm.sample(vehicle, category, speedKmh, fwdDot, vz, rawGear, engineOn, dt, now)

    refreshMechanicalTelemetry(vehicle, engineOn, now)

    local hudCfg = MtaSpeedoConfig.HUD or {}
    local gearText, gearTone = MtaSpeedoProfile.resolveGearBadge(vehicle, telemetryData, engineOn, speedKmh, fwdDot, rawGear, rpmRatio, hudCfg.redlineRatio or 0.88)
    local odoKm, altM = updateSessionDistanceAndAltitude(vehicle)
    local fuelPct = vehicleDataCache.fuel
    local knotsFactor = hudCfg.knotsFactor or 0.539957

    telemetryData.speedKmh = floor(speedKmh + 0.5)
    telemetryData.knots = floor(speedKmh * knotsFactor + 0.5)
    telemetryData.altitudeM = altM
    telemetryData.verticalSpeedMps = (vz or 0) * MTA_VEL_TO_MPS
    telemetryData.headingDeg = headingDeg
    telemetryData.rpm = floor(rpm + 0.5)
    telemetryData.rpmRatio = rpmRatio
    telemetryData.gearText = gearText
    telemetryData.gearTone = gearTone
    telemetryData.engineOn = engineOn
    telemetryData.fuelPct = fuelPct
    telemetryData.fuelTone = MtaSpeedoProfile.resolveThresholdTone(fuelPct, hudCfg.lowFuelCriticalPct or 12, hudCfg.lowFuelWarnPct or 25)
    telemetryData.seatbeltFastened = telemetryData.seatbeltSupported and playerFlags.seatbelt or false
    telemetryData.handbrake = vehicleDataCache.handbrake or isElementFrozen(vehicle) or (telemetryData.hasHandbrakeControl and driverHandbrake or false)
    telemetryData.turnLeft = telemetryData.hasTurnSignals and vehicleDataCache.turnLeft or false
    telemetryData.turnRight = telemetryData.hasTurnSignals and vehicleDataCache.turnRight or false
    telemetryData.odometerKm = odoKm

    return telemetryData
end

function MtaSpeedoTelemetry.syncInitialState()
    if initialSynced then
        return
    end
    initialSynced = true
    syncPlayerFlagsFromData()
    local veh = getPedOccupiedVehicle(localPlayer)
    if isVehicleElement(veh) and not MtaSpeedoTelemetry.isVehicleHidden(veh) then
        onVehicleChanged(veh)
    end
end

function getVehicleSpeed(veh)
    local target = (veh == nil or veh == false) and getPedOccupiedVehicle(localPlayer) or veh
    if not isVehicleElement(target) then
        return 0
    end
    local cat = (target == activeVehicle) and telemetryData.category or nil
    local speedKmh = computeRawSpeedAndKinematics(target, cat)
    return floor(speedKmh + 0.5)
end

function getVehicleRPM(veh)
    local target = (veh == nil or veh == false) and getPedOccupiedVehicle(localPlayer) or veh
    if not isVehicleElement(target) then
        return 0
    end
    local now = getTickCount()
    if target == activeVehicle and lastSampleTick > 0 and now >= lastSampleTick and (now - lastSampleTick) < 120 then
        local cachedRpm = MtaSpeedoRpm.getSmoothed(target)
        if cachedRpm then
            return floor(cachedRpm + 0.5)
        end
    end
    local model = getElementModel(target)
    local vType = getVehicleType(target) or "Automobile"
    local category = MtaSpeedoProfile.classify(model, vType)
    local speedKmh, vx, vy, vz = computeRawSpeedAndKinematics(target, category)
    local fwdDot = computeForwardDot(target, vx, vy, vz)
    local rawGear = getVehicleCurrentGear(target) or 0
    local engineOn = (category == "bicycle") or (getVehicleEngineState(target) == true)
    return floor(MtaSpeedoRpm.estimate(target, category, speedKmh, fwdDot, vz, rawGear, engineOn, now) + 0.5)
end

addEventHandler("onClientElementDataChange", localPlayer, onLocalPlayerDataChange, false)
addEventHandler("onClientResourceStart", resourceRoot, MtaSpeedoTelemetry.syncInitialState)
