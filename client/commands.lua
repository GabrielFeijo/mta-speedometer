local WINDOW_INDICES = { 2, 3, 4, 5 }
local hasWindowSound = fileExists("assets/sounds/window.mp3")

local function notifyChat(msg)
    local general = MtaSpeedoConfig.General or {}
    outputChatBox((general.chatTag or "#D9482F[VEHICLE]#ECE8DC ") .. msg, 255, 255, 255, true)
end

local function applyVehicleWindows(vehicle, isOpen)
    if not isElement(vehicle) or type(setVehicleWindowOpen) ~= "function" then
        return
    end
    for i = 1, #WINDOW_INDICES do
        setVehicleWindowOpen(vehicle, WINDOW_INDICES[i], isOpen == true)
    end
end

local function playWindowSoundAtVehicle(vehicle)
    if not hasWindowSound or not isElement(vehicle) then
        return
    end
    local x, y, z = getElementPosition(vehicle)
    local sound = playSound3D("assets/sounds/window.mp3", x, y, z, false)
    if not isElement(sound) then
        return
    end
    local hudCfg = MtaSpeedoConfig.HUD or {}
    setSoundMaxDistance(sound, hudCfg.windowSoundMaxDistance or 24)
    attachElements(sound, vehicle)
end

local function toggleVehicleWindows()
    local vehicle = getPedOccupiedVehicle(localPlayer)
    if not isElement(vehicle) then
        notifyChat("Você não está dentro de um veículo.")
        return
    end
    if getPedOccupiedVehicleSeat(localPlayer) ~= 0 then
        notifyChat("Apenas o motorista pode controlar os vidros.")
        return
    end
    local vType = getVehicleType(vehicle) or "Automobile"
    local model = getElementModel(vehicle)
    if not MtaSpeedoProfile.hasWindows(model, vType) then
        notifyChat("Este veículo não possui janelas.")
        return
    end
    triggerServerEvent("mta_speedometer:toggleWindows", localPlayer)
end

addEvent("mta_speedometer:syncWindows", true)
addEventHandler("mta_speedometer:syncWindows", root, function(isOpen)
    if not isElement(source) or getElementType(source) ~= "vehicle" or not isElementStreamedIn(source) then
        return
    end
    applyVehicleWindows(source, isOpen)
    playWindowSoundAtVehicle(source)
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
        notifyChat(visible and "Velocímetro exibido." or "Velocímetro ocultado.")
    end)
end
