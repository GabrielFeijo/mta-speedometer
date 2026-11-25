MtaSpeedoProfile = {}

local GROUND_REVERSE_DOT = -0.015
local AIR_REVERSE_DOT = -0.01

local GEAR_STRINGS = {
    [1] = "1",
    [2] = "2",
    [3] = "3",
    [4] = "4",
    [5] = "5",
    [6] = "6",
}

function MtaSpeedoProfile.classify(model, vType)
    local cfg = MtaSpeedoConfig
    if (cfg.CompactBicycleModels and cfg.CompactBicycleModels[model] == true) or vType == "BMX" then
        return "bicycle", 0, false
    end
    if vType == "Bike" then
        return "moto", 2, true
    end
    if vType == "Quad" then
        return "quad", 4, true
    end
    if vType == "Helicopter" or vType == "Plane" then
        return "air", 0, false
    end
    if vType == "Boat" or (cfg.BoatOverrideModels and cfg.BoatOverrideModels[model] == true) then
        return "boat", 0, false
    end
    return "auto", 4, true
end

function MtaSpeedoProfile.hasWindows(model, vType)
    return MtaSpeedoConfig.hasVehicleWindows(model, vType)
end

function MtaSpeedoProfile.isHiddenType(vType)
    local hidden = MtaSpeedoConfig.HiddenVehicleTypes
    return hidden and hidden[vType] == true or false
end

function MtaSpeedoProfile.populateCapabilities(model, vType, target)
    local cfg = MtaSpeedoConfig
    local category, wheelCount, hasTurnSignals = MtaSpeedoProfile.classify(model, vType)
    target.model = model
    target.category = category
    target.vType = vType
    target.isCompact = (category == "bicycle")
    target.isHidden = MtaSpeedoProfile.isHiddenType(vType)
    target.wheelCount = wheelCount
    target.hasTurnSignals = hasTurnSignals
    target.hasHandbrakeControl = (category == "auto" or category == "moto" or category == "quad")
    target.hasRetractableGear = (vType == "Plane") and (cfg.RetractableGearModels and cfg.RetractableGearModels[model] == true) or false
    target.landingGearDown = nil
    target.seatbeltSupported = cfg.SeatbeltVehicleTypes and cfg.SeatbeltVehicleTypes[vType] == true or false
    target.hasWindows = MtaSpeedoProfile.hasWindows(model, vType)
end

function MtaSpeedoProfile.resolveThresholdTone(pct, criticalLimit, warnLimit)
    if pct <= criticalLimit then
        return "signal"
    end
    if pct <= warnLimit then
        return "warn"
    end
    return "ok"
end

local function resolveAirBadge(vehicle, vType, engineOn, speedKmh, fwdDot, hasRetractableGear, landingGearDown)
    if not engineOn then
        return "OFF", "inkDim"
    end
    local onGround = isVehicleOnGround(vehicle)
    if vType == "Helicopter" then
        if onGround and speedKmh < 6.0 then
            return "GND", "inkDim"
        end
        if speedKmh < 28.0 then
            return "HOV", "brass"
        end
        return "FLT", "ok"
    end
    if onGround then
        if speedKmh >= 2.0 and fwdDot < AIR_REVERSE_DOT then
            return "REV", "signal"
        end
        return "GND", "inkDim"
    end
    if hasRetractableGear and landingGearDown ~= nil then
        return landingGearDown and "DN" or "UP", landingGearDown and "brass" or "ok"
    end
    return "FLT", "ok"
end

local function resolveBoatBadge(engineOn, speedKmh, fwdDot, rawGear)
    if not engineOn or speedKmh < 1.2 then
        return "N", "inkDim"
    end
    if rawGear == 0 or fwdDot < GROUND_REVERSE_DOT then
        return "REV", "signal"
    end
    return "FWD", "brass"
end

function MtaSpeedoProfile.resolveGearBadge(vehicle, profile, engineOn, speedKmh, fwdDot, rawGear, rpmRatio, redlineRatio)
    local category = profile.category
    if category == "bicycle" then
        return "B", "brass"
    end
    if category == "air" then
        return resolveAirBadge(vehicle, profile.vType, engineOn, speedKmh, fwdDot, profile.hasRetractableGear, profile.landingGearDown)
    end
    if category == "boat" then
        return resolveBoatBadge(engineOn, speedKmh, fwdDot, rawGear)
    end
    if not engineOn or speedKmh < 1.0 then
        return "N", "inkDim"
    end
    if rawGear == 0 then
        if fwdDot < GROUND_REVERSE_DOT then
            return "R", "signal"
        end
        return "N", "inkDim"
    end
    local text = GEAR_STRINGS[rawGear] or tostring(rawGear)
    local tone = (rpmRatio >= redlineRatio) and "signal" or "brass"
    return text, tone
end
