MtaSpeedoHud = {}

local floor = math.floor
local max = math.max
local min = math.min

local manualVisible = true
local transitionState = 0
local lastRenderTick = 0
local cachedSample = nil
local renderActive = false

local function P(n)
    return MtaSpeedoUi.px(n)
end

local function renderCompactCluster(px, py, pw, ph, data, fonts, mult)
    MtaSpeedoUi.panel(px, py, pw, ph, "bg0", 218, "line", mult, 230)

    local pad = P(10)
    local innerW = pw - pad * 2
    local x0 = px + pad
    local y0 = py + P(8)

    MtaSpeedoUi.meter(x0, y0, innerW, MtaSpeedoUi.clamp(data.speedKmh / 45.0, 0, 1), "brass", mult, max(2, P(2)))

    local rowY = y0 + P(7)
    local boxS = P(36)
    MtaSpeedoUi.panel(x0, rowY, boxS, boxS, "bg2", 240, "lineStrong", mult, 230)
    MtaSpeedoUi.label("B", x0, rowY, boxS, boxS, "brass", 255 * mult, fonts.gearLg, "center", "center")

    local speedX = x0 + boxS + P(10)
    local speedW = MtaSpeedoWidgets.drawSplitSpeed(speedX, rowY - P(2), boxS, data.speedKmh, fonts.speedHuge, mult)

    local metaX = speedX + speedW + P(6)
    local metaW = (px + pw - pad) - metaX
    MtaSpeedoUi.label("KM/H", metaX, rowY + P(2), metaW, P(14), "inkDim", 230 * mult, fonts.uiBold, "left", "center")
    MtaSpeedoUi.label(MtaSpeedoFormatters.formatCompactOdometer(data.odometerKm), metaX, rowY + P(18), metaW, P(14), "brass", 230 * mult, fonts.monoSm, "left", "center")
end

local function renderFullCluster(px, py, pw, ph, data, fonts, mult, now)
    MtaSpeedoUi.panel(px, py, pw, ph, "bg0", 222, "line", mult, 235)

    local pad = P(12)
    local innerW = pw - pad * 2
    local x0 = px + pad
    local y = py + P(10)
    local hudCfg = MtaSpeedoConfig.HUD or {}

    local rpmH = P(10)
    MtaSpeedoWidgets.drawTachometerSection(x0, y, innerW, rpmH, data, hudCfg, fonts, mult)
    y = y + rpmH + P(8)

    local gearW, gearH = P(40), P(44)
    MtaSpeedoWidgets.drawPrimaryReadoutSection(x0, y, innerW, gearW, gearH, data, fonts, mult)
    y = y + gearH + P(8)

    local rowStep = P(16)
    MtaSpeedoWidgets.drawMeterRow(x0, y, innerW, "fuel", "Comb.", data.fuelPct, data.fuelTone, fonts, mult)
    y = y + rowStep
    MtaSpeedoWidgets.drawMeterRow(x0, y, innerW, "engine", "Motor", data.enginePct, data.engineTone, fonts, mult)
    y = y + rowStep

    if data.nosInstalled then
        local nosTone = data.nosActive and "signal" or "brass"
        MtaSpeedoWidgets.drawMeterRow(x0, y, innerW, nil, "Nitro", data.nosPct, nosTone, fonts, mult)
        y = y + rowStep
    end

    y = y + P(3)
    dxDrawRectangle(px + 1, y, pw - 2, 1, MtaSpeedoUi.color("line", 220, mult))
    y = y + P(6)

    MtaSpeedoWidgets.drawStatusRailSection(x0, y, innerW, data, hudCfg, mult, now)
end

local function deactivateRender()
    if not renderActive then
        return
    end
    renderActive = false
    cachedSample = nil
    removeEventHandler("onClientRender", root, MtaSpeedoHud.onRender)
end

local function activateRender()
    if renderActive then
        return
    end
    renderActive = true
    lastRenderTick = getTickCount()
    addEventHandler("onClientRender", root, MtaSpeedoHud.onRender)
end

function MtaSpeedoHud.onRender()
    if MtaSpeedoUi.syncResolution() then
        MtaSpeedoFonts.rebuild()
        MtaSpeedoFormatters.resetMetricsCache()
    end

    local now = getTickCount()
    local dt = (lastRenderTick > 0) and min(0.1, (now - lastRenderTick) / 1000.0) or 0.016
    lastRenderTick = now

    local vehicle = getPedOccupiedVehicle(localPlayer)
    local suppressed = MtaSpeedoTelemetry.isPlayerHudSuppressed()
    local mapVisible = isPlayerMapVisible()
    local shouldShow = manualVisible and isElement(vehicle) and not suppressed and not mapVisible

    if shouldShow then
        cachedSample = MtaSpeedoTelemetry.sample(vehicle, now)
        if cachedSample.isHidden then
            shouldShow = false
        end
    end

    local fadeSec = ((MtaSpeedoTheme.hud and MtaSpeedoTheme.hud.fadeMs) or 180) / 1000.0
    local step = dt / max(0.05, fadeSec)
    if shouldShow then
        transitionState = min(1, transitionState + step)
    else
        transitionState = max(0, transitionState - step)
    end

    if transitionState <= 0.005 then
        local hiddenVeh = (cachedSample and cachedSample.isHidden) == true
        local canSleep = (not shouldShow) and (not isElement(vehicle) or not manualVisible or suppressed or hiddenVeh)
        if canSleep then
            if not isElement(vehicle) then
                MtaSpeedoTelemetry.onVehicleExit()
            end
            deactivateRender()
        end
        return
    end

    if not cachedSample then
        return
    end

    local e = MtaSpeedoUi.easeOutCubic(transitionState)
    local hudCfg = MtaSpeedoConfig.HUD or {}
    local slideOffset = floor((1.0 - e) * P(28))
    local fonts = MtaSpeedoFonts.getAll()
    local screenW, screenH = MtaSpeedoUi.getScreenSize()

    if cachedSample.isCompact then
        local pw = P(hudCfg.compactWidth or 176)
        local ph = P(62)
        local px = screenW - P(hudCfg.rightOffset or 24) - pw + slideOffset
        local py = screenH - P(hudCfg.bottomOffset or 24) - ph
        renderCompactCluster(px, py, pw, ph, cachedSample, fonts, e)
        return
    end

    local pw = P(hudCfg.panelWidth or 252)
    local ph = P(cachedSample.nosInstalled and 164 or 148)
    local px = screenW - P(hudCfg.rightOffset or 24) - pw + slideOffset
    local py = screenH - P(hudCfg.bottomOffset or 24) - ph
    renderFullCluster(px, py, pw, ph, cachedSample, fonts, e, now)
end

function MtaSpeedoHud.wake()
    if manualVisible and isElement(getPedOccupiedVehicle(localPlayer)) and not MtaSpeedoTelemetry.isPlayerHudSuppressed() then
        activateRender()
    end
end

addEventHandler("onClientPlayerVehicleEnter", localPlayer, function()
    cachedSample = nil
    MtaSpeedoHud.wake()
end, false)

addEventHandler("onClientPlayerVehicleExit", localPlayer, function()
    MtaSpeedoTelemetry.onVehicleExit()
end, false)

addEventHandler("onClientResourceStart", resourceRoot, function()
    MtaSpeedoHud.wake()
end)

function setSpeedoVisible(state)
    if state == nil then
        manualVisible = not manualVisible
    else
        manualVisible = (state ~= false)
    end
    if manualVisible then
        MtaSpeedoHud.wake()
    end
    return manualVisible
end

function MtaSpeedoHud.toggle()
    return setSpeedoVisible(nil)
end

function showSpeedo()
    return setSpeedoVisible(true)
end

function hideSpeedo()
    return setSpeedoVisible(false)
end
