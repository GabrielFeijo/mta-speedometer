MtaSpeedoConfig = {
    General = {
        chatTag = "#D9482F[VEHICLE]#ECE8DC ", -- Prefixo padrão das mensagens do resource no chat
    },

    Commands = {
        toggleWindow = "janela",    -- Abre ou fecha os vidros do veículo (apenas motorista)
        toggleHud = "speedo",       -- Exibe ou oculta manualmente o velocímetro
    },

    Messages = {
        notInVehicle = "Você não está dentro de um veículo.", -- Aviso ao usar /janela a pé
        driverOnlyWindows = "Apenas o motorista pode controlar os vidros.", -- Aviso para passageiros
        noWindows = "Este veículo não possui janelas.", -- Aviso para motos, barcos, aviões e modelos abertos
        cannotUseWindowsNow = "Não é possível acionar os vidros neste momento.", -- Aviso com jogador morto ou veículo destruído
        hudShown = "Velocímetro exibido.", -- Confirmação ao reexibir o HUD via /speedo
        hudHidden = "Velocímetro ocultado.", -- Confirmação ao ocultar o HUD via /speedo
    },

    HUD = {
        rightOffset = 24,           -- Distância da borda direita em 1080p (px)
        bottomOffset = 24,          -- Distância da borda inferior em 1080p (px)
        panelWidth = 252,           -- Largura base do cluster completo (px)
        compactWidth = 188,         -- Largura do modo compacto para bicicletas (px)
        rpmCells = 18,              -- Quantidade de células no tacômetro linear
        sampleIntervalMs = 33,      -- Intervalo entre leituras de telemetria em ms (33 = ~30 Hz; 0 = a cada frame; valores maiores poupam CPU em PCs fracos)
        speedUnitFactor = 187.5,    -- Conversão velocidade MTA -> km/h para veículos motorizados
        bicycleSpeedFactor = 88.0,  -- Conversão realista para bicicletas (~22 km/h cruzeiro, ~38 km/h sprint)
        bicycleMaxBarKmh = 45.0,    -- Escala máxima da barra superior no modo compacto (km/h)
        knotsFactor = 0.539957,     -- Conversão km/h -> nós náuticos (KTS) para embarcações
        idleRpm = 720,              -- RPM de marcha lenta com motor ligado
        maxRpm = 9000,              -- Teto da escala de RPM
        powerBandRatio = 0.74,      -- Início da faixa brass no tacômetro (0..1)
        redlineRatio = 0.88,        -- Início da faixa signal/redline no tacômetro (0..1)
        lowFuelWarnPct = 25,        -- Combustível (%) em que o medidor fica warn
        lowFuelCriticalPct = 12,    -- Combustível (%) em que o medidor fica signal
        engineWarnPct = 55,         -- Saúde do motor (%) em que o medidor fica warn
        engineCriticalPct = 25,     -- Saúde do motor (%) em que o medidor fica signal
        variometerMaxMps = 18.0,    -- Escala máxima do variômetro vertical (m/s)
        variometerDeadzoneMps = 1.2,-- Banda neutra do variômetro antes de indicar subida/descida (m/s)
        indicatorBlinkMs = 420,     -- Período do pisca das setas no cluster (ms)
        engineOffLabel = "MOTOR DESLIGADO  ·  [J] LIGAR", -- Aviso exibido quando o motor está desligado
        inferAutoLights = true,     -- Infere faróis acesos no período noturno quando overrideLights == 0
        autoLightsStartHour = 20,   -- Hora inicial da inferência noturna de faróis (0..23)
        autoLightsEndHour = 6,      -- Hora final da inferência noturna de faróis (0..23)
        windowToggleCooldownMs = 450, -- Cooldown anti-spam por jogador ao usar /janela (ms)
        windowSoundMaxDistance = 24,  -- Raio máximo do áudio 3D de acionamento dos vidros (metros)
        windowVisualSyncDistance = 260, -- Raio máximo de sincronização visual imediata dos vidros (metros)
        labels = {
            fuel = "Comb.",         -- Rótulo da linha de combustível
            engine = "Motor",       -- Rótulo da linha de saúde do motor
            nitro = "Nitro",        -- Rótulo da linha de óxido nitroso
        },
    },

    ElementData = {
        fuel = "veh:fuel",          -- Combustível (0..100) em script_fuel2 / script_gasolina2
        seatbelt = "veh:seatbelt",  -- Cinto de segurança (boolean no localPlayer)
        indicatorLeft = "i:left",   -- Seta esquerda (boolean no veículo)
        indicatorRight = "i:right", -- Seta direita (boolean no veículo)
        customLocked = "cl_vehiclelocked", -- Trava secundária usada pelo servidor
        handbrake = "veh:handbrake", -- Freio de mão sincronizado (boolean/number no veículo)
        windowsOpen = "veh:windowsOpen", -- Estado sincronizado dos vidros do veículo
        odometerKeys = { "veh:odometer", "veh:km", "odometer" }, -- Chaves consultadas para o hodômetro
        odometerKeyScales = {
            ["veh:odometer"] = 0.001, -- Fator para km (spc_km armazena veh:odometer em metros)
            ["veh:km"] = 1.0,       -- Fator para km
            ["odometer"] = 1.0,     -- Fator para km
        },
    },

    PlayerFlags = {
        requireLoggedIn = "loggedin", -- Chave que precisa não ser false para exibir o HUD
        hideWhenTrue = { "screen", "hud", "SEQUESTRANDO:Vitima" }, -- Chaves booleanas no localPlayer que ocultam o HUD
    },

    CompactBicycleModels = {
        [481] = true,               -- BMX
        [509] = true,               -- Bike
        [510] = true,               -- Mountain Bike
    },

    BoatOverrideModels = {
        [539] = true,               -- Vortex (tratado como embarcação mesmo quando reportado como Automobile)
    },

    HiddenVehicleTypes = {
        Train = true,
        Trailer = true,
    },

    WindowlessVehicleTypes = {
        Bike = true,
        BMX = true,
        Quad = true,
        Boat = true,
        Plane = true,
        Helicopter = true,
        Train = true,
        Trailer = true,
    },

    WindowlessModels = {
        [424] = true,               -- BF Injection
        [432] = true,               -- Rhino
        [441] = true,               -- RC Bandit
        [457] = true,               -- Caddy
        [485] = true,               -- Baggage
        [486] = true,               -- Dozer
        [530] = true,               -- Forklift
        [531] = true,               -- Tractor
        [539] = true,               -- Vortex
        [564] = true,               -- RC Tiger
        [568] = true,               -- Bandito
        [571] = true,               -- Kart
        [572] = true,               -- Mower
        [574] = true,               -- Sweeper
        [583] = true,               -- Tug
        [594] = true,               -- RC Cam
    },

    SeatbeltVehicleTypes = {
        Automobile = true,
        Plane = true,
        Helicopter = true,
        Boat = true,
        ["Monster Truck"] = true,
    },

    RetractableGearModels = {
        [476] = true,               -- Rustler
        [519] = true,               -- Shamal
        [520] = true,               -- Hydra
        [553] = true,               -- Nevada
        [577] = true,               -- AT-400
        [592] = true,               -- Andromada
    },
}

function MtaSpeedoConfig.hasVehicleWindows(model, vType)
    local resolvedType = vType or "Automobile"
    local noTypes = MtaSpeedoConfig.WindowlessVehicleTypes
    local noModels = MtaSpeedoConfig.WindowlessModels
    local byType = noTypes and noTypes[resolvedType] == true or false
    local byModel = noModels and noModels[model] == true or false
    return not (byType or byModel)
end
