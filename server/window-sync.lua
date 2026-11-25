local lastToggleByPlayer = {}
local serverSyncing = false

local function getWindowsOpenKey()
    local ed = MtaSpeedoConfig.ElementData or {}
    return ed.windowsOpen or "veh:windowsOpen"
end

local function collectWindowRecipients(vehicle, audioDist, visualDist)
    local vx, vy, vz = getElementPosition(vehicle)
    local dim = getElementDimension(vehicle)
    local interior = getElementInterior(vehicle)
    local audioDistSq = audioDist * audioDist
    local visualDistSq = visualDist * visualDist
    local players = getElementsByType("player")
    local audioRecipients = {}
    local visualOnlyRecipients = {}
    for i = 1, #players do
        local player = players[i]
        if isElement(player) and getElementDimension(player) == dim and getElementInterior(player) == interior then
            local px, py, pz = getElementPosition(player)
            local dx, dy, dz = px - vx, py - vy, pz - vz
            local distSq = dx * dx + dy * dy + dz * dz
            if distSq <= audioDistSq then
                audioRecipients[#audioRecipients + 1] = player
            elseif distSq <= visualDistSq then
                visualOnlyRecipients[#visualOnlyRecipients + 1] = player
            end
        end
    end
    return audioRecipients, visualOnlyRecipients
end

addEvent("mta_speedometer:toggleWindows", true)
addEventHandler("mta_speedometer:toggleWindows", resourceRoot, function()
    if not isElement(client) or getElementType(client) ~= "player" or isPedDead(client) then
        return
    end
    local hudCfg = MtaSpeedoConfig.HUD or {}
    local cooldownMs = hudCfg.windowToggleCooldownMs or 450
    local now = getTickCount()
    local lastTick = lastToggleByPlayer[client] or 0
    if lastTick > 0 and now >= lastTick and (now - lastTick) < cooldownMs then
        return
    end

    local vehicle = getPedOccupiedVehicle(client)
    if not isElement(vehicle) or getPedOccupiedVehicleSeat(client) ~= 0 or isVehicleBlown(vehicle) then
        return
    end
    if not MtaSpeedoConfig.hasVehicleWindows(getElementModel(vehicle), getVehicleType(vehicle)) then
        return
    end

    lastToggleByPlayer[client] = now
    local key = getWindowsOpenKey()
    local nextState = not (getElementData(vehicle, key) == true)
    serverSyncing = true
    setElementData(vehicle, key, nextState)
    serverSyncing = false

    local audioDist = math.max((hudCfg.windowSoundMaxDistance or 24) + 16, 40)
    local visualDist = math.max(audioDist, hudCfg.windowVisualSyncDistance or 260)
    local audioRecipients, visualOnlyRecipients = collectWindowRecipients(vehicle, audioDist, visualDist)
    if #audioRecipients > 0 then
        triggerClientEvent(audioRecipients, "mta_speedometer:syncWindows", resourceRoot, vehicle, nextState, true)
    end
    if #visualOnlyRecipients > 0 then
        triggerClientEvent(visualOnlyRecipients, "mta_speedometer:syncWindows", resourceRoot, vehicle, nextState, false)
    end
end)

addEventHandler("onElementDataChange", root, function(key, oldVal)
    if serverSyncing or not client then
        return
    end
    if key == getWindowsOpenKey() and isElement(source) and getElementType(source) == "vehicle" then
        serverSyncing = true
        setElementData(source, key, oldVal)
        serverSyncing = false
    end
end)

addEventHandler("onPlayerQuit", root, function()
    lastToggleByPlayer[source] = nil
end)
