MtaSpeedoTelemetry = {}

local floor = math.floor
local max = math.max
local min = math.min
local sqrt = math.sqrt
local sin = math.sin
local cos = math.cos
local rad = math.rad

local MECH_SAMPLE_INTERVAL_MS = 80

local lastSampleTick = 0
local lastMechTick = 0
local lastPosX, lastPosY, lastPosZ = nil, nil, nil
local activeVehicle = nil
local boundVehicle = nil

local sessionKmByVehicle = setmetatable({}, { __mode = "k" })

local odometerKeySet = {}
local hideFlagKeySet = {}

local function initLookupSets()
    local ed = MtaSpeedoConfig.ElementData or {}
    local odoKeys = ed.odometerKeys or { "veh:odometer", "veh:km", "odometer" }
    for i = 1, #odoKeys do
        odometerKeySet[odoKeys[i]] = true
    end
    local pf = MtaSpeedoConfig.PlayerFlags or {}
    local hideKeys = pf.hideWhenTrue or { "screen", "hud", "SEQUESTRANDO:Vitima" }
    for i = 1, #hideKeys do
        hideFlagKeySet[hideKeys[i]] = true
    end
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
    category = "auto",
    vType = "Automobile",
    isCompact = false,
    isHidden = false,
    hasTurnSignals = true,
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
    local meterKeys = ed.odometerMeterKeys or { ["veh:odometer"] = true }
    local threshold = ed.odometerMeterThreshold or 10000
    for i = 1, #keys do
        local key = keys[i]
        local raw = tonumber(getElementData(vehicle, key))
        if raw and raw >= 0 then
            if meterKeys[key] and raw > threshold then
                return raw / 1000.0, true
            end
            return raw, true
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
    if not isElement(vehicle) then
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
    if hasOdo then
        sessionKmByVehicle[vehicle] = 0
    end
end

function MtaSpeedoTelemetry.isPlayerHudSuppressed()
    return not playerFlags.loggedin or playerFlags.hiddenCount > 0
end

local function onActiveVehicleDataChange(key, _, newVal)
    if source ~= activeVehicle or not isElement(activeVehicle) then
        return
    end
    local ed = MtaSpeedoConfig.ElementData or {}
    if key == (ed.fuel or "veh:fuel") then
        local raw = tonumber(newVal)
        vehicleDataCache.fuel = raw and floor(MtaSpeedoUi.clamp(raw, 0, 100) + 0.5) or 100
        return
    end
    if key == (ed.indicatorLeft or "i:left") then
        vehicleDataCache.turnLeft = (newVal == true)
        return
    end
    if key == (ed.indicatorRight or "i:right") then
        vehicleDataCache.turnRight = (newVal == true)
        return
    end
    if key == (ed.customLocked or "cl_vehiclelocked") then
        vehicleDataCache.customLocked = (newVal == true)
        return
    end
    if key == (ed.handbrake or "veh:handbrake") then
        vehicleDataCache.handbrake = isFlagEnabled(newVal)
        return
    end
    if odometerKeySet[key] then
        local baseKm, hasOdo = readBaseOdometerFromVehicle(activeVehicle)
        vehicleDataCache.baseOdometerKm = baseKm
        if hasOdo then
            sessionKmByVehicle[activeVehicle] = 0
        end
    end
end

local function unbindActiveVehicle()
    if boundVehicle and isElement(boundVehicle) then
        removeEventHandler("onClientElementDataChange", boundVehicle, onActiveVehicleDataChange)
    end
    boundVehicle = nil
end

local function bindActiveVehicle(vehicle)
    if boundVehicle == vehicle then
        return
    end
    unbindActiveVehicle()
    if isElement(vehicle) then
        addEventHandler("onClientElementDataChange", vehicle, onActiveVehicleDataChange, false)
        boundVehicle = vehicle
    end
end

local function onLocalPlayerDataChange(key, _, newVal)
    if source ~= localPlayer then
        return
    end
    local ed = MtaSpeedoConfig.ElementData or {}
    local pf = MtaSpeedoConfig.PlayerFlags or {}
    local loginKey = pf.requireLoggedIn or "loggedin"
    if key == loginKey then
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
    if key == (ed.seatbelt or "veh:seatbelt") then
        playerFlags.seatbelt = (newVal == true)
    end
end

local function computeRawSpeedAndKinematics(vehicle, isCompact)
    if not isElement(vehicle) then
        return 0, 0, 0, 0
    end
    local vx, vy, vz = getElementVelocity(vehicle)
    if not vx then
        return 0, 0, 0, 0
    end
    if isCompact == nil then
        local model = getElementModel(vehicle)
        local vType = getVehicleType(vehicle)
        local category = MtaSpeedoProfile.classify(model, vType)
        isCompact = (category == "bicycle")
    end
    local hudCfg = MtaSpeedoConfig.HUD or {}
    local factor = isCompact and (hudCfg.bicycleSpeedFactor or 88.0) or (hudCfg.speedUnitFactor or 187.5)
    local speedKmh = sqrt(vx * vx + vy * vy + vz * vz) * factor
    return speedKmh, vx, vy, vz
end

local function computeForwardDot(vehicle, vx, vy)
    local _, _, rz = getElementRotation(vehicle)
    local r = rad(rz or 0)
    local fwdX = -sin(r)
    local fwdY = cos(r)
    local degHeading = (360 - (rz or 0)) % 360
    if degHeading < 0 then
        degHeading = degHeading + 360
    end
    return (vx * fwdX + vy * fwdY), floor(degHeading + 0.5) % 360
end

local function updateSessionDistanceAndAltitude(vehicle)
    local vx, vy, vz = getElementPosition(vehicle)
    if not vx then
        return 0, 0
    end
    if not lastPosX then
        lastPosX, lastPosY, lastPosZ = vx, vy, vz
        return vehicleDataCache.baseOdometerKm + (sessionKmByVehicle[vehicle] or 0), max(0, floor(vz + 0.5))
    end
    local dx = vx - lastPosX
    local dy = vy - lastPosY
    local dz = vz - lastPosZ
    local distSq = dx * dx + dy * dy + dz * dz
    if distSq > 0.0025 and distSq < 7225 then
        sessionKmByVehicle[vehicle] = (sessionKmByVehicle[vehicle] or 0) + (sqrt(distSq) / 1000.0)
    end
    lastPosX, lastPosY, lastPosZ = vx, vy, vz
    return vehicleDataCache.baseOdometerKm + (sessionKmByVehicle[vehicle] or 0), max(0, floor(vz + 0.5))
end

local function refreshEngineHealth(vehicle, hudCfg)
    local rawHealth = MtaSpeedoUi.clamp(tonumber(getElementHealth(vehicle)) or 1000, 250, 1000)
    local enginePct = floor(MtaSpeedoUi.clamp((rawHealth - 250) / 7.5, 0, 100) + 0.5)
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
    local hour = getTime()
    return hour >= 20 or hour < 6
end

local function refreshVehicleSwitches(vehicle, engineOn)
    telemetryData.lightsOn = resolveLightsState(vehicle, engineOn)
    telemetryData.locked = isVehicleLocked(vehicle) or vehicleDataCache.customLocked
    if telemetryData.hasWindows and type(isVehicleWindowOpen) == "function" then
        telemetryData.windowOpen = isVehicleWindowOpen(vehicle, 4) or isVehicleWindowOpen(vehicle, 2)
        return
    end
    telemetryData.windowOpen = false
end

local function refreshMechanicalTelemetry(vehicle, engineOn, now)
    if (now - lastMechTick) < MECH_SAMPLE_INTERVAL_MS then
        return
    end
    lastMechTick = now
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
    local dt = (lastSampleTick > 0) and min(0.15, (now - lastSampleTick) / 1000.0) or 0.016
    lastSampleTick = now

    if vehicle ~= activeVehicle then
        onVehicleChanged(vehicle)
    end

    local category = telemetryData.category
    local isCompact = telemetryData.isCompact
    local speedKmh, vx, vy, vz = computeRawSpeedAndKinematics(vehicle, isCompact)
    local fwdDot, headingDeg = computeForwardDot(vehicle, vx, vy)
    local rawGear = getVehicleCurrentGear(vehicle) or 0
    local engineOn = isCompact or (getVehicleEngineState(vehicle) == true)

    local rpm, rpmRatio = MtaSpeedoRpm.sample(vehicle, category, speedKmh, fwdDot, vz, rawGear, engineOn, dt, now)

    refreshMechanicalTelemetry(vehicle, engineOn, now)

    local hudCfg = MtaSpeedoConfig.HUD or {}
    local gearText, gearTone = MtaSpeedoProfile.resolveGearBadge(vehicle, telemetryData, engineOn, speedKmh, fwdDot, rawGear, rpmRatio, hudCfg.redlineRatio or 0.88)
    local odoKm, altM = updateSessionDistanceAndAltitude(vehicle)
    local fuelPct = vehicleDataCache.fuel
    local knotsFactor = hudCfg.knotsFactor or 0.539957

    telemetryData.speedKmh = floor(speedKmh + 0.5)
    telemetryData.knots = floor(speedKmh * knotsFactor + 0.5)
    telemetryData.altitudeM = altM
    telemetryData.verticalSpeedMps = (vz or 0) * 50.0
    telemetryData.headingDeg = headingDeg
    telemetryData.rpm = floor(rpm + 0.5)
    telemetryData.rpmRatio = rpmRatio
    telemetryData.gearText = gearText
    telemetryData.gearTone = gearTone
    telemetryData.engineOn = engineOn
    telemetryData.fuelPct = fuelPct
    telemetryData.fuelTone = MtaSpeedoProfile.resolveThresholdTone(fuelPct, hudCfg.lowFuelCriticalPct or 12, hudCfg.lowFuelWarnPct or 25)
    telemetryData.seatbeltFastened = telemetryData.seatbeltSupported and playerFlags.seatbelt or false
    telemetryData.handbrake = vehicleDataCache.handbrake or isElementFrozen(vehicle) or MtaSpeedoRpm.isDriverHandbrakePressed(vehicle)
    telemetryData.turnLeft = telemetryData.hasTurnSignals and vehicleDataCache.turnLeft or false
    telemetryData.turnRight = telemetryData.hasTurnSignals and vehicleDataCache.turnRight or false
    telemetryData.odometerKm = odoKm

    return telemetryData
end

function getVehicleSpeed(veh)
    local target = isElement(veh) and veh or getPedOccupiedVehicle(localPlayer)
    local speedKmh = computeRawSpeedAndKinematics(target)
    return floor(speedKmh + 0.5)
end

function getVehicleRPM(veh)
    local currentVeh = getPedOccupiedVehicle(localPlayer)
    local target = isElement(veh) and veh or currentVeh
    if not isElement(target) then
        return 0
    end
    if target == activeVehicle and (getTickCount() - lastSampleTick) < 120 then
        local cachedRpm = MtaSpeedoRpm.getSmoothed(target)
        if cachedRpm then
            return floor(cachedRpm + 0.5)
        end
    end
    local model = getElementModel(target)
    local vType = getVehicleType(target) or "Automobile"
    local category = MtaSpeedoProfile.classify(model, vType)
    local speedKmh, vx, vy, vz = computeRawSpeedAndKinematics(target, category == "bicycle")
    local fwdDot = computeForwardDot(target, vx, vy)
    local rawGear = getVehicleCurrentGear(target) or 0
    local engineOn = getVehicleEngineState(target) == true
    return floor(MtaSpeedoRpm.estimate(target, category, speedKmh, fwdDot, vz, rawGear, engineOn, getTickCount()) + 0.5)
end

addEventHandler("onClientElementDataChange", localPlayer, onLocalPlayerDataChange, false)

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
    MtaSpeedoRpm.clearVehicle(source)
    if source == activeVehicle then
        MtaSpeedoTelemetry.onVehicleExit()
    end
end)
