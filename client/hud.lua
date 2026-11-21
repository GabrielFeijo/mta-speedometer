MtaSpeedoHud = {}

local screenW, screenH = guiGetScreenSize()
local manualVisible = true
local transitionState = 0
local lastRenderTick = 0
local cachedSample = nil

local function P(n)
    return MtaSpeedoUi.px(n)
end

local function splitSpeedDigits(speed)
    local clamped = MtaSpeedoUi.clamp(math.floor(tonumber(speed) or 0), 0, 999)
    local formatted = string.format("%03d", clamped)
    if clamped == 0 then
        return "00", "0"
    elseif clamped < 10 then
        return "00", formatted:sub(3, 3)
    elseif clamped < 100 then
        return "0", formatted:sub(2, 3)
    end
    return "", formatted
end

local function drawSplitSpeed(x, y, h, speed, font, mult)
    local lead, active = splitSpeedDigits(speed)
    local leadW = lead ~= "" and dxGetTextWidth(lead, 1.0, font) or 0
    local activeW = dxGetTextWidth(active, 1.0, font)
    if leadW > 0 then
        MtaSpeedoUi.label(lead, x, y, leadW + 2, h, "inkFaint", 215 * mult, font, "left", "center")
    end
    MtaSpeedoUi.label(active, x + leadW, y, activeW + 4, h, "ink", 255 * mult, font, "left", "center")
    return leadW + activeW
end

local function drawWheelDiagram(x, y, wheels, mult)
    local w, h = math.max(3, P(4)), math.max(5, P(7))
    local gapX, gapY = math.max(5, P(6)), math.max(3, P(4))
    local bridgeC = MtaSpeedoUi.color("lineStrong", 190, mult)

    dxDrawRectangle(x + w, y + math.floor(h * 0.4), gapX, 1, bridgeC)
    dxDrawRectangle(x + w, y + h + gapY + math.floor(h * 0.4), gapX, 1, bridgeC)
    dxDrawRectangle(x + w + math.floor(gapX * 0.5), y + math.floor(h * 0.4), 1, h + gapY, bridgeC)

    local coords = {
        { x, y, wheels[1] or 0 },
        { x, y + h + gapY, wheels[2] or 0 },
        { x + w + gapX, y, wheels[3] or 0 },
        { x + w + gapX, y + h + gapY, wheels[4] or 0 },
    }
    for _, cell in ipairs(coords) do
        local st = cell[3]
        local tone = st == 0 and "inkDim" or (st == 1 and "warn" or "signal")
        local alpha = st == 0 and 160 or 255
        dxDrawRectangle(cell[1], cell[2], w, h, MtaSpeedoUi.color(tone, alpha, mult))
    end
end

local function drawMeterRow(x, y, w, iconKey, label, pct, tone, fonts, mult)
    local iconS = P(12)
    local labelW = P(42)
    local valW = P(32)
    local rowH = P(15)

    if iconKey then
        MtaSpeedoIcons.draw(iconKey, x, y + math.floor((rowH - iconS) / 2), iconS, MtaSpeedoUi.color(tone == "signal" and "signal" or "inkDim", 230, mult), 0)
    end
    local lx = x + (iconKey and (iconS + P(5)) or 0)
    MtaSpeedoUi.label(label, lx, y, labelW, rowH, "inkDim", 235 * mult, fonts.uiSm, "left", "center")

    local barX = lx + labelW
    local barW = w - (barX - x) - valW - P(4)
    local barY = y + math.floor((rowH - P(3)) / 2)
    MtaSpeedoUi.meter(barX, barY, barW, pct / 100.0, tone, mult, math.max(2, P(3)))

    MtaSpeedoUi.label(string.format("%d%%", pct), x + w - valW, y, valW, rowH, tone == "ok" and "ink" or tone, 245 * mult, fonts.monoSm, "right", "center")
end

local function drawStatusSlot(x, y, w, h, iconKey, active, activeTone, mult, rotation)
    local bgName = active and "bg2" or "bg1"
    local lineName = active and (activeTone == "signal" and "signalDeep" or "lineStrong") or "line"
    MtaSpeedoUi.panel(x, y, w, h, bgName, 235, lineName, mult, active and 245 or 150)

    local iconS = math.min(w, h) - P(6)
    local ix = x + math.floor((w - iconS) / 2)
    local iy = y + math.floor((h - iconS) / 2)
    local col = active and MtaSpeedoUi.color(activeTone or "ok", 250, mult) or MtaSpeedoUi.color("inkFaint", 130, mult)
    MtaSpeedoIcons.draw(iconKey, ix, iy, iconS, col, rotation or 0)
end

local function renderCompactCluster(px, py, pw, ph, data, fonts, mult)
    MtaSpeedoUi.panel(px, py, pw, ph, "bg0", 218, "line", mult, 230)

    local pad = P(10)
    local innerW = pw - pad * 2
    local x0 = px + pad
    local y0 = py + P(8)

    MtaSpeedoUi.meter(x0, y0, innerW, MtaSpeedoUi.clamp(data.speedKmh / 45.0, 0, 1), "brass", mult, math.max(2, P(2)))

    local rowY = y0 + P(7)
    local boxS = P(36)
    MtaSpeedoUi.panel(x0, rowY, boxS, boxS, "bg2", 240, "lineStrong", mult, 230)
    MtaSpeedoUi.label("B", x0, rowY, boxS, boxS, "brass", 255 * mult, fonts.gearLg, "center", "center")

    local speedX = x0 + boxS + P(10)
    local speedW = drawSplitSpeed(speedX, rowY - P(2), boxS, data.speedKmh, fonts.speedHuge, mult)

    local metaX = speedX + speedW + P(6)
    local metaW = (px + pw - pad) - metaX
    MtaSpeedoUi.label("KM/H", metaX, rowY + P(2), metaW, P(14), "inkDim", 230 * mult, fonts.uiBold, "left", "center")
    MtaSpeedoUi.label(string.format("%.1f KM", data.odometerKm), metaX, rowY + P(18), metaW, P(14), "brass", 230 * mult, fonts.monoSm, "left", "center")
end

local function renderFullCluster(px, py, pw, ph, data, fonts, mult, now)
    MtaSpeedoUi.panel(px, py, pw, ph, "bg0", 222, "line", mult, 235)

    local pad = P(12)
    local innerW = pw - pad * 2
    local x0 = px + pad
    local y = py + P(10)
    local hudCfg = Config.HUD

    local rpmH = P(10)
    if data.engineOn then
        local rpmBarW = innerW - P(54)
        MtaSpeedoUi.rpmStrip(
            x0,
            y,
            rpmBarW,
            rpmH,
            data.rpmRatio,
            hudCfg.rpmCells or 18,
            hudCfg.powerBandRatio or 0.74,
            hudCfg.redlineRatio or 0.88,
            mult
        )
        local rpmTone = data.rpmRatio >= (hudCfg.redlineRatio or 0.88) and "signal" or "inkDim"
        MtaSpeedoUi.label(string.format("%04d RPM", data.rpm), x0 + rpmBarW + P(4), y - P(2), P(50), rpmH + P(4), rpmTone, 240 * mult, fonts.monoSm, "right", "center")
    else
        MtaSpeedoUi.panel(x0, y - P(2), innerW, rpmH + P(5), "bg2", 240, "signalDeep", mult, 220)
        MtaSpeedoUi.label("MOTOR DESLIGADO  ·  [J] LIGAR", x0, y - P(2), innerW, rpmH + P(5), "signal", 245 * mult, fonts.uiBold, "center", "center")
    end

    y = y + rpmH + P(8)

    local gearW, gearH = P(40), P(44)
    local gearLine = (data.gearTone == "signal") and "signal" or "lineStrong"
    MtaSpeedoUi.panel(x0, y, gearW, gearH, "bg2", 245, gearLine, mult, 235)
    MtaSpeedoUi.label(data.gearText, x0, y - P(2), gearW, gearH, data.gearTone, 255 * mult, fonts.gearLg, "center", "center")

    local speedX = x0 + gearW + P(12)
    local speedW = drawSplitSpeed(speedX, y - P(2), gearH, data.speedKmh, fonts.speedHuge, mult)

    local infoX = speedX + speedW + P(8)
    local wheelBlockW = P(20)
    local infoW = (x0 + innerW - wheelBlockW) - infoX
    MtaSpeedoUi.label("KM/H", infoX, y + P(5), infoW, P(14), "inkDim", 235 * mult, fonts.uiBold, "left", "center")
    MtaSpeedoUi.label(string.format("%06.1f KM", data.odometerKm), infoX, y + P(23), infoW + wheelBlockW, P(14), "brass", 240 * mult, fonts.monoSm, "left", "center")

    drawWheelDiagram(x0 + innerW - P(15), y + P(4), data.wheels, mult)

    y = y + gearH + P(8)

    local rowStep = P(16)
    drawMeterRow(x0, y, innerW, "fuel", "Comb.", data.fuelPct, data.fuelTone, fonts, mult)
    y = y + rowStep
    drawMeterRow(x0, y, innerW, "engine", "Motor", data.enginePct, data.engineTone, fonts, mult)
    y = y + rowStep

    if data.nosInstalled then
        local nosTone = data.nosActive and "signal" or "brass"
        drawMeterRow(x0, y, innerW, nil, "Nitro", data.nosPct, nosTone, fonts, mult)
        y = y + rowStep
    end

    y = y + P(3)
    dxDrawRectangle(px + 1, y, pw - 2, 1, MtaSpeedoUi.color("line", 220, mult))
    y = y + P(6)

    local slotCount = 8
    local slotGap = P(4)
    local slotH = P(20)
    local slotW = math.floor((innerW - slotGap * (slotCount - 1)) / slotCount)
    local blinkOn = (now % ((hudCfg.indicatorBlinkMs or 420) * 2)) < (hudCfg.indicatorBlinkMs or 420)

    local beltActive = data.seatbeltSupported and true or false
    local beltTone = data.seatbeltFastened and "ok" or "signal"

    local slots = {
        { "arrow",  data.turnLeft and blinkOn,  "ok",     0 },
        { "belt",   beltActive,                 beltTone, 0 },
        { "engine", data.engineOn,              data.engineTone == "signal" and "signal" or "ok", 0 },
        { "lights", data.lightsOn,              "brass",  0 },
        { "lock",   data.locked,                "ok",     0 },
        { "brake",  data.handbrake,             "signal", 0 },
        { "window", data.windowOpen,            "brass",  0 },
        { "arrow",  data.turnRight and blinkOn, "ok",     180 },
    }

    for i, s in ipairs(slots) do
        local sx = x0 + (i - 1) * (slotW + slotGap)
        local w = (i == slotCount) and ((x0 + innerW) - sx) or slotW
        drawStatusSlot(sx, y, w, slotH, s[1], s[2], s[3], mult, s[4])
    end
end

local function onRenderSpeedometer()
    local now = getTickCount()
    local dt = (lastRenderTick > 0) and math.min(0.1, (now - lastRenderTick) / 1000.0) or 0.016
    lastRenderTick = now

    local vehicle = getPedOccupiedVehicle(localPlayer)
    local shouldShow = manualVisible and isElement(vehicle) and not isPlayerMapVisible()

    if shouldShow then
        cachedSample = MtaSpeedoTelemetry.sample(vehicle, now)
        if cachedSample.isHidden then
            shouldShow = false
        end
    end

    local fadeSec = ((MtaSpeedoTheme.hud and MtaSpeedoTheme.hud.fadeMs) or 180) / 1000.0
    local step = dt / math.max(0.05, fadeSec)
    if shouldShow then
        transitionState = math.min(1, transitionState + step)
    else
        transitionState = math.max(0, transitionState - step)
    end

    if transitionState <= 0.005 or not cachedSample then
        return
    end

    local e = MtaSpeedoUi.easeOutCubic(transitionState)
    local hudCfg = Config.HUD
    local slideOffset = math.floor((1.0 - e) * P(28))

    local fonts = {
        speedHuge = MtaSpeedoFonts.get("speedHuge"),
        gearLg    = MtaSpeedoFonts.get("gearLg"),
        uiBold    = MtaSpeedoFonts.get("uiBold"),
        uiSm      = MtaSpeedoFonts.get("uiSm"),
        monoMd    = MtaSpeedoFonts.get("monoMd"),
        monoSm    = MtaSpeedoFonts.get("monoSm"),
    }

    if cachedSample.isCompact then
        local pw = P(hudCfg.compactWidth or 176)
        local ph = P(62)
        local px = screenW - P(hudCfg.rightOffset or 24) - pw + slideOffset
        local py = screenH - P(hudCfg.bottomOffset or 24) - ph
        renderCompactCluster(px, py, pw, ph, cachedSample, fonts, e)
    else
        local pw = P(hudCfg.panelWidth or 252)
        local ph = P(cachedSample.nosInstalled and 164 or 148)
        local px = screenW - P(hudCfg.rightOffset or 24) - pw + slideOffset
        local py = screenH - P(hudCfg.bottomOffset or 24) - ph
        renderFullCluster(px, py, pw, ph, cachedSample, fonts, e, now)
    end
end

addEventHandler("onClientRender", root, onRenderSpeedometer)

function setSpeedoVisible(state)
    if state == nil then
        manualVisible = not manualVisible
    else
        manualVisible = (state ~= false)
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
