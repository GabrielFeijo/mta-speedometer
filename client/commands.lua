local WINDOW_INDICES = { 2, 3, 4, 5 }
local hasWindowSound = fileExists("assets/sounds/window.mp3")
local hasStarterSound = fileExists("assets/sounds/starter.mp3")

local function notifyChat(msg)
    outputChatBox((Config.General.chatTag or "#D9482F[VEHICLE]#ECE8DC ") .. msg, 255, 255, 255, true)
end

local function isAnyVehicleWindowOpen(vehicle)
    for i = 1, #WINDOW_INDICES do
        if isVehicleWindowOpen(vehicle, WINDOW_INDICES[i]) then
            return true
        end
    end
    return false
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
    if Config.WindowlessVehicleTypes[vType] or Config.WindowlessModels[model] then
        notifyChat("Este veículo não possui janelas.")
        return
    end

    local nextState = not isAnyVehicleWindowOpen(vehicle)
    for i = 1, #WINDOW_INDICES do
        setVehicleWindowOpen(vehicle, WINDOW_INDICES[i], nextState)
    end

    if hasWindowSound then
        local x, y, z = getElementPosition(vehicle)
        playSound3D("assets/sounds/window.mp3", x, y, z, false)
    end
end

if Config.Commands and Config.Commands.toggleWindow then
    addCommandHandler(Config.Commands.toggleWindow, toggleVehicleWindows)
end

if Config.Commands and Config.Commands.toggleHud then
    addCommandHandler(Config.Commands.toggleHud, function()
        local visible = MtaSpeedoHud.toggle()
        notifyChat(visible and "Velocímetro exibido." or "Velocímetro ocultado.")
    end)
end

addEvent("playSoundPlayerVehicle", true)
addEventHandler("playSoundPlayerVehicle", localPlayer, function()
    local vehicle = getPedOccupiedVehicle(localPlayer)
    if not isElement(vehicle) or getVehicleController(vehicle) ~= localPlayer or not hasStarterSound then
        return
    end
    playSound("assets/sounds/starter.mp3")
end)
