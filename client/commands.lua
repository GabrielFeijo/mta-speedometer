local function notifyChat(msg)
    outputChatBox((Config.General.chatTag or "#D9482F[VEHICLE]#ECE8DC ") .. msg, 255, 255, 255, true)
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

    local anyOpen = isVehicleWindowOpen(vehicle, 4) or isVehicleWindowOpen(vehicle, 2) or isVehicleWindowOpen(vehicle, 5) or isVehicleWindowOpen(vehicle, 3)
    local nextState = not anyOpen
    for _, win in ipairs({ 2, 3, 4, 5 }) do
        setVehicleWindowOpen(vehicle, win, nextState)
    end

    if fileExists("assets/sounds/window.mp3") then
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
    if isElement(vehicle) and getVehicleController(vehicle) == localPlayer and fileExists("assets/sounds/starter.mp3") then
        playSound("assets/sounds/starter.mp3")
    end
end)
