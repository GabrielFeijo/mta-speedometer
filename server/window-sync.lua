local lastToggleByPlayer = {}

local function getWindowsOpenKey()
    local ed = MtaSpeedoConfig.ElementData or {}
    return ed.windowsOpen or "veh:windowsOpen"
end

local function hasVehicleWindows(vehicle)
    local vType = getVehicleType(vehicle) or "Automobile"
    local model = getElementModel(vehicle)
    local noTypes = MtaSpeedoConfig.WindowlessVehicleTypes or {}
    local noModels = MtaSpeedoConfig.WindowlessModels or {}
    return not (noTypes[vType] or noModels[model])
end

local function collectNearbyPlayers(vehicle)
    local vx, vy, vz = getElementPosition(vehicle)
    local dim = getElementDimension(vehicle)
    local interior = getElementInterior(vehicle)
    local maxDistSq = 140 * 140
    local players = getElementsByType("player")
    local recipients = {}
    for i = 1, #players do
        local player = players[i]
        if isElement(player) and getElementDimension(player) == dim and getElementInterior(player) == interior then
            local px, py, pz = getElementPosition(player)
            local dx, dy, dz = px - vx, py - vy, pz - vz
            if (dx * dx + dy * dy + dz * dz) <= maxDistSq then
                recipients[#recipients + 1] = player
            end
        end
    end
    return recipients
end

addEvent("mta_speedometer:toggleWindows", true)
addEventHandler("mta_speedometer:toggleWindows", root, function()
    if not isElement(client) then
        return
    end
    local hudCfg = MtaSpeedoConfig.HUD or {}
    local cooldownMs = hudCfg.windowToggleCooldownMs or 450
    local now = getTickCount()
    local lastTick = lastToggleByPlayer[client] or 0
    if (now - lastTick) < cooldownMs then
        return
    end

    local vehicle = getPedOccupiedVehicle(client)
    if not isElement(vehicle) or getPedOccupiedVehicleSeat(client) ~= 0 then
        return
    end
    if not hasVehicleWindows(vehicle) then
        return
    end

    lastToggleByPlayer[client] = now
    local key = getWindowsOpenKey()
    local nextState = not (getElementData(vehicle, key) == true)
    setElementData(vehicle, key, nextState)

    local recipients = collectNearbyPlayers(vehicle)
    if #recipients > 0 then
        triggerClientEvent(recipients, "mta_speedometer:syncWindows", vehicle, nextState)
    end
end)

addEventHandler("onPlayerQuit", root, function()
    lastToggleByPlayer[source] = nil
end)
