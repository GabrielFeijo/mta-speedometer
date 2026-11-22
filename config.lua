MtaSpeedoConfig = {
    General = {
        chatTag = "#D9482F[VEHICLE]#ECE8DC ", -- Prefixo padrão das mensagens do resource no chat
    },

    Commands = {
        toggleWindow = "janela",    -- Abre ou fecha os vidros do veículo (apenas motorista)
        toggleHud = "speedo",       -- Exibe ou oculta manualmente o velocímetro
    },

    HUD = {
        rightOffset = 24,           -- Distância da borda direita em 1080p (px)
        bottomOffset = 24,          -- Distância da borda inferior em 1080p (px)
        panelWidth = 252,           -- Largura base do cluster completo (px)
        compactWidth = 176,         -- Largura do modo compacto para bicicletas (px)
        rpmCells = 18,              -- Quantidade de células no tacômetro linear
        speedUnitFactor = 187.5,    -- Conversão velocidade MTA -> km/h para veículos motorizados
        bicycleSpeedFactor = 88.0,  -- Conversão realista para bicicletas (~22 km/h cruzeiro, ~38 km/h sprint)
        knotsFactor = 0.539957,     -- Conversão km/h -> nós náuticos (KTS) para embarcações
        idleRpm = 720,              -- RPM de marcha lenta com motor ligado
        maxRpm = 9000,              -- Teto da escala de RPM
        powerBandRatio = 0.74,      -- Início da faixa brass no tacômetro (0..1)
        redlineRatio = 0.88,        -- Início da faixa signal/redline no tacômetro (0..1)
        lowFuelWarnPct = 25,        -- Combustível (%) em que o medidor fica warn
        lowFuelCriticalPct = 12,    -- Combustível (%) em que o medidor fica signal
        engineWarnPct = 55,         -- Saúde do motor (%) em que o medidor fica warn
        engineCriticalPct = 25,     -- Saúde do motor (%) em que o medidor fica signal
        indicatorBlinkMs = 420,     -- Período do pisca das setas no cluster (ms)
        engineOffLabel = "MOTOR DESLIGADO  ·  [J] LIGAR", -- Aviso exibido quando o motor está desligado
        inferAutoLights = true,     -- Infere faróis acesos à noite (20:00–06:00) quando overrideLights == 0
        windowToggleCooldownMs = 450, -- Cooldown anti-spam por jogador ao usar /janela (ms)
        windowSoundMaxDistance = 24,  -- Raio máximo do áudio 3D de acionamento dos vidros (metros)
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
        odometerMeterKeys = { ["veh:odometer"] = true }, -- Chaves que armazenam distância em metros acima do limiar
        odometerMeterThreshold = 10000, -- Limiar para conversão metros -> km nas chaves em metros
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
        [457] = true,               -- Caddy
        [485] = true,               -- Baggage
        [486] = true,               -- Dozer
        [530] = true,               -- Forklift
        [531] = true,               -- Tractor
        [539] = true,               -- Vortex
        [568] = true,               -- Bandito
        [571] = true,               -- Kart
        [572] = true,               -- Mower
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
