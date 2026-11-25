local WINDOW_INDICES = { 2, 3, 4, 5 }
local hasWindowSound = fileExists("assets/sounds/window.mp3")
local lastWindowToggleTick = 0
local activeSoundByVehicle = setmetatable({}, { __mode = "k" })

local function getMsg(key, fallback)
    local msgs = MtaSpeedoConfig.Messages or {}
    return msgs[key] or fallback
end

local function notifyChat(msg)
    local general = MtaSpeedoConfig.General or {}
    outputChatBox((general.chatTag or "#D9482F[VEHICLE]#ECE8DC ") .. msg, 255, 255, 255, true)
end

local function applyVehicleWindows(vehicle, isOpen)
    if not isElement(vehicle) or getElementType(vehicle) ~= "vehicle" or type(setVehicleWindowOpen) ~= "function" then
        return
    end
    if not MtaSpeedoConfig.hasVehicleWindows(getElementModel(vehicle), getVehicleType(vehicle)) then
        return
    end
    for i = 1, #WINDOW_INDICES do
        setVehicleWindowOpen(vehicle, WINDOW_INDICES[i], isOpen == true)
    end
end

local function stopVehicleWindowSound(vehicle)
    local prevSound = activeSoundByVehicle[vehicle]
    if isElement(prevSound) then
        stopSound(prevSound)
    end
    activeSoundByVehicle[vehicle] = nil
end

local function playWindowSoundAtVehicle(vehicle)
    if not hasWindowSound or not isElement(vehicle) or not isElementStreamedIn(vehicle) then
        return
    end
    local vx, vy, vz = getElementPosition(vehicle)
    local px, py, pz = getElementPosition(localPlayer)
    local hudCfg = MtaSpeedoConfig.HUD or {}
    local maxDist = hudCfg.windowSoundMaxDistance or 24
    local maxCheck = maxDist + 8
    local dx, dy, dz = vx - px, vy - py, vz - pz
    if (dx * dx + dy * dy + dz * dz) > (maxCheck * maxCheck) then
        return
    end

    stopVehicleWindowSound(vehicle)
    local sound = playSound3D("assets/sounds/window.mp3", vx, vy, vz, false)
    if not isElement(sound) then
        return
    end
    setElementDimension(sound, getElementDimension(vehicle))
    setElementInterior(sound, getElementInterior(vehicle))
    setSoundMaxDistance(sound, maxDist)
    attachElements(sound, vehicle)
    activeSoundByVehicle[vehicle] = sound
    addEventHandler("onClientSoundStopped", sound, function()
        if activeSoundByVehicle[vehicle] == source then
            activeSoundByVehicle[vehicle] = nil
        end
    end, false)
end

local function toggleVehicleWindows()
    if isPedDead(localPlayer) then
        notifyChat(getMsg("cannotUseWindowsNow", "Não é possível acionar os vidros neste momento."))
        return
    end
    local vehicle = getPedOccupiedVehicle(localPlayer)
    if not isElement(vehicle) then
        notifyChat(getMsg("notInVehicle", "Você não está dentro de um veículo."))
        return
    end
    if getPedOccupiedVehicleSeat(localPlayer) ~= 0 then
        notifyChat(getMsg("driverOnlyWindows", "Apenas o motorista pode controlar os vidros."))
        return
    end
    if isVehicleBlown(vehicle) then
        notifyChat(getMsg("cannotUseWindowsNow", "Não é possível acionar os vidros neste momento."))
        return
    end
    local vType = getVehicleType(vehicle) or "Automobile"
    local model = getElementModel(vehicle)
    if not MtaSpeedoProfile.hasWindows(model, vType) then
        notifyChat(getMsg("noWindows", "Este veículo não possui janelas."))
        return
    end
    local hudCfg = MtaSpeedoConfig.HUD or {}
    local cooldownMs = hudCfg.windowToggleCooldownMs or 450
    local now = getTickCount()
    if lastWindowToggleTick > 0 and now >= lastWindowToggleTick and (now - lastWindowToggleTick) < cooldownMs then
        return
    end
    lastWindowToggleTick = now
    triggerServerEvent("mta_speedometer:toggleWindows", resourceRoot)
end

addEvent("mta_speedometer:syncWindows", true)
addEventHandler("mta_speedometer:syncWindows", resourceRoot, function(vehicle, isOpen, playAudio)
    if not isElement(vehicle) or getElementType(vehicle) ~= "vehicle" or not isElementStreamedIn(vehicle) then
        return
    end
    applyVehicleWindows(vehicle, isOpen)
    if playAudio ~= false then
        playWindowSoundAtVehicle(vehicle)
    end
end)

addEventHandler("onClientElementStreamIn", root, function()
    if not isElement(source) or getElementType(source) ~= "vehicle" then
        return
    end
    local key = (MtaSpeedoConfig.ElementData and MtaSpeedoConfig.ElementData.windowsOpen) or "veh:windowsOpen"
    local state = getElementData(source, key)
    if type(state) == "boolean" then
        applyVehicleWindows(source, state)
    end
end)

addEventHandler("onClientResourceStart", resourceRoot, function()
    local key = (MtaSpeedoConfig.ElementData and MtaSpeedoConfig.ElementData.windowsOpen) or "veh:windowsOpen"
    local vehicles = getElementsByType("vehicle", root, true)
    for i = 1, #vehicles do
        local veh = vehicles[i]
        local state = getElementData(veh, key)
        if type(state) == "boolean" then
            applyVehicleWindows(veh, state)
        end
    end
end)

if MtaSpeedoConfig.Commands and MtaSpeedoConfig.Commands.toggleWindow then
    addCommandHandler(MtaSpeedoConfig.Commands.toggleWindow, toggleVehicleWindows)
end

if MtaSpeedoConfig.Commands and MtaSpeedoConfig.Commands.toggleHud then
    addCommandHandler(MtaSpeedoConfig.Commands.toggleHud, function()
        local visible = MtaSpeedoHud.toggle()
        notifyChat(visible and getMsg("hudShown", "Velocímetro exibido.") or getMsg("hudHidden", "Velocímetro ocultado."))
    end)
end
