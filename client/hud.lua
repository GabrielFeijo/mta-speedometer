MtaSpeedoHud = {}

local floor = math.floor
local max = math.max
local min = math.min

local manualVisible = true
local transitionState = 0
local lastRenderTick = 0
local cachedSample = nil

local PCT_TEXT = {}
for i = 0, 100 do
    PCT_TEXT[i] = tostring(i) .. "%"
end

local slotIcons = {}
local slotActive = {}
local slotTones = {}
local slotRots = {}

local speedCache = {
    value = -1,
    font = nil,
    lead = "00",
    active = "0",
    leadW = 0,
    activeW = 0
}

local rpmTextCache = {
    bucket = -1,
    prefix = "",
    text = "0000 RPM"
}

local odoFullCache = {
    tenths = -1,
    text = "0000.0 KM"
}

local odoCompactCache = {
    tenths = -1,
    text = "0.0 KM"
}

local airTelemetryCache = {
    alt = -1,
    hdg = -1,
    vState = 0,
    topText = "KM/H  ·  000°",
    bottomText = "ALT 0000M  —"
}

local boatTelemetryCache = {
    kts = -1,
    hdg = -1,
    topText = "KM/H  ·  00 KTS",
    bottomText = "HDG 000°"
}

local function P(n)
    return MtaSpeedoUi.px(n)
end

local function splitSpeedDigits(speed)
    local clamped = MtaSpeedoUi.clamp(floor(tonumber(speed) or 0), 0, 999)
    local formatted = string.format("%03d", clamped)
    if clamped == 0 then
        return "00", "0"
    end
    if clamped < 10 then
        return "00", formatted:sub(3, 3)
    end
    if clamped < 100 then
        return "0", formatted:sub(2, 3)
    end
    return "", formatted
end

local function drawSplitSpeed(x, y, h, speed, font, mult)
    if speedCache.value ~= speed or speedCache.font ~= font then
        local lead, active = splitSpeedDigits(speed)
        speedCache.value = speed
        speedCache.font = font
        speedCache.lead = lead
        speedCache.active = active
        speedCache.leadW = (lead ~= "") and dxGetTextWidth(lead, 1.0, font) or 0
        speedCache.activeW = dxGetTextWidth(active, 1.0, font)
    end
    local leadW = speedCache.leadW
    local activeW = speedCache.activeW
    if leadW > 0 then
        MtaSpeedoUi.label(speedCache.lead, x, y, leadW + 2, h, "inkFaint", 215 * mult, font, "left", "center")
    end
    MtaSpeedoUi.label(speedCache.active, x + leadW, y, activeW + 4, h, "ink", 255 * mult, font, "left", "center")
    return leadW + activeW
end

local function drawSingleWheelCell(wx, wy, w, h, state, mult)
    local tone = (state == 0 and "inkDim") or (state == 1 and "warn") or "signal"
    local alpha = (state == 0) and 160 or 255
    dxDrawRectangle(wx, wy, w, h, MtaSpeedoUi.color(tone, alpha, mult))
end

local function drawFourWheelDiagram(x, y, wheels, mult)
    local w = max(3, P(4))
    local h = max(5, P(7))
    local gapX = max(5, P(6))
    local gapY = max(3, P(4))
    local bridgeC = MtaSpeedoUi.color("lineStrong", 190, mult)
    local axleOffset = floor(h * 0.4)

    dxDrawRectangle(x + w, y + axleOffset, gapX, 1, bridgeC)
    dxDrawRectangle(x + w, y + h + gapY + axleOffset, gapX, 1, bridgeC)
    dxDrawRectangle(x + w + floor(gapX * 0.5), y + axleOffset, 1, h + gapY, bridgeC)

    drawSingleWheelCell(x, y, w, h, wheels[1] or 0, mult)
    drawSingleWheelCell(x, y + h + gapY, w, h, wheels[2] or 0, mult)
    drawSingleWheelCell(x + w + gapX, y, w, h, wheels[3] or 0, mult)
    drawSingleWheelCell(x + w + gapX, y + h + gapY, w, h, wheels[4] or 0, mult)
end

local function drawMotoWheelDiagram(x, y, wheels, mult)
    local totalW = max(13, P(14))
    local tireW = max(4, P(5))
    local tireH = max(5, P(7))
    local gapY = max(3, P(4))
    local cx = x + floor((totalW - tireW) * 0.5)
    local spineX = x + floor(totalW * 0.5)
    local bridgeC = MtaSpeedoUi.color("lineStrong", 200, mult)

    dxDrawRectangle(spineX - 2, y + 1, 5, 1, bridgeC)
    dxDrawRectangle(spineX, y + tireH, 1, gapY, bridgeC)

    drawSingleWheelCell(cx, y, tireW, tireH, wheels[1] or 0, mult)
    drawSingleWheelCell(cx, y + tireH + gapY, tireW, tireH, wheels[2] or 0, mult)
end

local function drawVerticalRateGauge(x, y, vSpeedMps, accentTone, mult)
    local barW = max(4, P(5))
    local barH = max(14, P(18))
    local gx = x + max(4, P(5))
    local midY = y + floor(barH * 0.5)

    dxDrawRectangle(gx, y, barW, barH, MtaSpeedoUi.color("bg2", 220, mult))
    dxDrawRectangle(gx - 2, midY, barW + 4, 1, MtaSpeedoUi.color("lineStrong", 220, mult))

    local norm = MtaSpeedoUi.clamp((vSpeedMps or 0) / 18.0, -1, 1)
    local fillH = floor(math.abs(norm) * (barH * 0.5) + 0.5)
    if fillH < 1 then
        return
    end
    local fillY = (norm >= 0) and (midY - fillH) or (midY + 1)
    dxDrawRectangle(gx + 1, fillY, max(2, barW - 2), fillH, MtaSpeedoUi.color(accentTone or "brass", 245, mult))
end

local function drawMeterRow(x, y, w, iconKey, label, pct, tone, fonts, mult)
    local iconS = P(12)
    local labelW = P(42)
    local valW = P(32)
    local rowH = P(15)

    if iconKey then
        local iconTone = (tone == "signal") and "signal" or "inkDim"
        MtaSpeedoIcons.draw(iconKey, x, y + floor((rowH - iconS) * 0.5), iconS, MtaSpeedoUi.color(iconTone, 230, mult), 0)
    end
    local lx = x + (iconKey and (iconS + P(5)) or 0)
    MtaSpeedoUi.label(label, lx, y, labelW, rowH, "inkDim", 235 * mult, fonts.uiSm, "left", "center")

    local barX = lx + labelW
    local barW = w - (barX - x) - valW - P(4)
    local barH = max(2, P(3))
    local barY = y + floor((rowH - barH) * 0.5)
    MtaSpeedoUi.meter(barX, barY, barW, pct * 0.01, tone, mult, barH)

    local pctStr = PCT_TEXT[pct] or (tostring(pct) .. "%")
    MtaSpeedoUi.label(pctStr, x + w - valW, y, valW, rowH, (tone == "ok") and "ink" or tone, 245 * mult, fonts.monoSm, "right", "center")
end

local function drawStatusSlot(x, y, w, h, iconKey, active, activeTone, mult, rotation)
    local bgName = active and "bg2" or "bg1"
    local lineName = active and (activeTone == "signal" and "signalDeep" or "lineStrong") or "line"
    MtaSpeedoUi.panel(x, y, w, h, bgName, 235, lineName, mult, active and 245 or 150)

    local iconS = min(w, h) - P(6)
    local ix = x + floor((w - iconS) * 0.5)
    local iy = y + floor((h - iconS) * 0.5)
    local col = active and MtaSpeedoUi.color(activeTone or "ok", 250, mult) or MtaSpeedoUi.color("inkFaint", 130, mult)
    MtaSpeedoIcons.draw(iconKey, ix, iy, iconS, col, rotation or 0)
end

local function formatCompactOdometer(km)
    local tenths = floor((tonumber(km) or 0) * 10 + 0.5)
    if odoCompactCache.tenths ~= tenths then
        odoCompactCache.tenths = tenths
        odoCompactCache.text = string.format("%.1f KM", tenths * 0.1)
    end
    return odoCompactCache.text
end

local function formatFullOdometer(km)
    local tenths = floor((tonumber(km) or 0) * 10 + 0.5)
    if odoFullCache.tenths ~= tenths then
        odoFullCache.tenths = tenths
        odoFullCache.text = string.format("%06.1f KM", tenths * 0.1)
    end
    return odoFullCache.text
end

local function formatRpmReadout(rpm, category)
    local bucket = floor((tonumber(rpm) or 0) * 0.1 + 0.5)
    local suffix = (category == "air") and "ROT" or "RPM"
    if rpmTextCache.bucket ~= bucket or rpmTextCache.prefix ~= suffix then
        rpmTextCache.bucket = bucket
        rpmTextCache.prefix = suffix
        rpmTextCache.text = string.format("%04d %s", bucket * 10, suffix)
    end
    return rpmTextCache.text
end

local function formatAirTelemetry(altM, hdgDeg, vSpeedMps)
    local vState = (vSpeedMps > 1.2 and 1) or (vSpeedMps < -1.2 and -1) or 0
    if airTelemetryCache.alt ~= altM or airTelemetryCache.hdg ~= hdgDeg or airTelemetryCache.vState ~= vState then
        airTelemetryCache.alt = altM
        airTelemetryCache.hdg = hdgDeg
        airTelemetryCache.vState = vState
        airTelemetryCache.topText = string.format("KM/H · %03d°", hdgDeg)
        airTelemetryCache.bottomText = string.format("ALT %04dM", min(9999, max(0, altM)))
    end
    return airTelemetryCache.topText, airTelemetryCache.bottomText, vState
end

local function formatBoatTelemetry(knots, hdgDeg, odoKm)
    local tenths = floor((tonumber(odoKm) or 0) * 10 + 0.5)
    if boatTelemetryCache.kts ~= knots or boatTelemetryCache.hdg ~= hdgDeg or boatTelemetryCache.tenths ~= tenths then
        boatTelemetryCache.kts = knots
        boatTelemetryCache.hdg = hdgDeg
        boatTelemetryCache.tenths = tenths
        boatTelemetryCache.topText = string.format("KM/H · %02dKT", min(999, max(0, knots)))
        boatTelemetryCache.bottomText = string.format("%03d° · %.1fKM", hdgDeg, tenths * 0.1)
    end
    return boatTelemetryCache.topText, boatTelemetryCache.bottomText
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
    local speedW = drawSplitSpeed(speedX, rowY - P(2), boxS, data.speedKmh, fonts.speedHuge, mult)

    local metaX = speedX + speedW + P(6)
    local metaW = (px + pw - pad) - metaX
    MtaSpeedoUi.label("KM/H", metaX, rowY + P(2), metaW, P(14), "inkDim", 230 * mult, fonts.uiBold, "left", "center")
    MtaSpeedoUi.label(formatCompactOdometer(data.odometerKm), metaX, rowY + P(18), metaW, P(14), "brass", 230 * mult, fonts.monoSm, "left", "center")
end

local function drawTachometerSection(x0, y, innerW, rpmH, data, hudCfg, fonts, mult)
    if not data.engineOn then
        MtaSpeedoUi.panel(x0, y - P(2), innerW, rpmH + P(5), "bg2", 240, "signalDeep", mult, 220)
        MtaSpeedoUi.label("MOTOR DESLIGADO  ·  [J] LIGAR", x0, y - P(2), innerW, rpmH + P(5), "signal", 245 * mult, fonts.uiBold, "center", "center")
        return
    end
    local rpmBarW = innerW - P(54)
    local redlineRatio = hudCfg.redlineRatio or 0.88
    MtaSpeedoUi.rpmStrip(x0, y, rpmBarW, rpmH, data.rpmRatio, hudCfg.rpmCells or 18, hudCfg.powerBandRatio or 0.74, redlineRatio, mult)
    local rpmTone = (data.rpmRatio >= redlineRatio) and "signal" or "inkDim"
    MtaSpeedoUi.label(formatRpmReadout(data.rpm, data.category), x0 + rpmBarW + P(4), y - P(2), P(50), rpmH + P(4), rpmTone, 240 * mult, fonts.monoSm, "right", "center")
end

local function drawPrimaryReadoutSection(x0, y, innerW, gearW, gearH, data, fonts, mult)
    local gearLine = (data.gearTone == "signal") and "signal" or "lineStrong"
    local gearFont = (string.len(data.gearText or "N") > 1) and fonts.displaySm or fonts.gearLg
    local gearOffsetY = (gearFont == fonts.displaySm) and 0 or -P(2)
    MtaSpeedoUi.panel(x0, y, gearW, gearH, "bg2", 245, gearLine, mult, 235)
    MtaSpeedoUi.label(data.gearText, x0, y + gearOffsetY, gearW, gearH, data.gearTone, 255 * mult, gearFont, "center", "center")

    local speedX = x0 + gearW + P(12)
    local speedW = drawSplitSpeed(speedX, y - P(2), gearH, data.speedKmh, fonts.speedHuge, mult)

    local infoX = speedX + speedW + P(8)
    local rightWidgetW = P(20)
    local infoW = (x0 + innerW - rightWidgetW) - infoX
    local category = data.category

    if category == "air" then
        local topTxt, botTxt, vState = formatAirTelemetry(data.altitudeM, data.headingDeg, data.verticalSpeedMps)
        local vTone = (vState == 1 and "ok") or (vState == -1 and "warn") or "brass"
        MtaSpeedoUi.label(topTxt, infoX, y + P(5), infoW + rightWidgetW, P(14), "inkDim", 235 * mult, fonts.uiBold, "left", "center")
        MtaSpeedoUi.label(botTxt, infoX, y + P(23), infoW + rightWidgetW, P(14), vTone, 240 * mult, fonts.monoSm, "left", "center")
        drawVerticalRateGauge(x0 + innerW - P(15), y + P(4), data.verticalSpeedMps, vTone, mult)
        return
    end

    if category == "boat" then
        local topTxt, botTxt = formatBoatTelemetry(data.knots, data.headingDeg, data.odometerKm)
        MtaSpeedoUi.label(topTxt, infoX, y + P(5), infoW + rightWidgetW, P(14), "inkDim", 235 * mult, fonts.uiBold, "left", "center")
        MtaSpeedoUi.label(botTxt, infoX, y + P(23), infoW + rightWidgetW, P(14), "brass", 240 * mult, fonts.monoSm, "left", "center")
        return
    end

    MtaSpeedoUi.label("KM/H", infoX, y + P(5), infoW, P(14), "inkDim", 235 * mult, fonts.uiBold, "left", "center")
    MtaSpeedoUi.label(formatFullOdometer(data.odometerKm), infoX, y + P(23), infoW + rightWidgetW, P(14), "brass", 240 * mult, fonts.monoSm, "left", "center")

    if data.wheelCount == 2 then
        drawMotoWheelDiagram(x0 + innerW - P(15), y + P(4), data.wheels, mult)
    elseif data.wheelCount == 4 then
        drawFourWheelDiagram(x0 + innerW - P(15), y + P(4), data.wheels, mult)
    end
end

local function pushStatusSlot(count, iconKey, isActive, tone, rot)
    count = count + 1
    slotIcons[count] = iconKey
    slotActive[count] = isActive
    slotTones[count] = tone
    slotRots[count] = rot or 0
    return count
end

local function buildAdaptiveStatusSlots(data, blinkOn)
    local count = 0
    local beltTone = data.seatbeltFastened and "ok" or "signal"
    local engineTone = (data.engineTone == "signal") and "signal" or "ok"

    if data.hasTurnSignals then
        count = pushStatusSlot(count, "arrow", data.turnLeft and blinkOn, "ok", 0)
    end
    if data.seatbeltSupported then
        count = pushStatusSlot(count, "belt", true, beltTone, 0)
    end
    count = pushStatusSlot(count, "engine", data.engineOn, engineTone, 0)
    count = pushStatusSlot(count, "lights", data.lightsOn, "brass", 0)
    count = pushStatusSlot(count, "lock", data.locked, "ok", 0)
    count = pushStatusSlot(count, "brake", data.handbrake, "signal", 0)
    if data.hasWindows then
        count = pushStatusSlot(count, "window", data.windowOpen, "brass", 0)
    end
    if data.hasTurnSignals then
        count = pushStatusSlot(count, "arrow", data.turnRight and blinkOn, "ok", 180)
    end
    return count
end

local function drawStatusRailSection(x0, y, innerW, data, hudCfg, mult, now)
    local blinkMs = hudCfg.indicatorBlinkMs or 420
    local blinkOn = (now % (blinkMs * 2)) < blinkMs
    local slotCount = buildAdaptiveStatusSlots(data, blinkOn)
    if slotCount <= 0 then
        return
    end

    local slotGap = P(4)
    local slotH = P(20)
    local slotW = floor((innerW - slotGap * (slotCount - 1)) / slotCount)
    local stepX = slotW + slotGap

    for i = 1, slotCount do
        local sx = x0 + (i - 1) * stepX
        local w = (i == slotCount) and ((x0 + innerW) - sx) or slotW
        drawStatusSlot(sx, y, w, slotH, slotIcons[i], slotActive[i], slotTones[i], mult, slotRots[i])
    end
end

local function renderFullCluster(px, py, pw, ph, data, fonts, mult, now)
    MtaSpeedoUi.panel(px, py, pw, ph, "bg0", 222, "line", mult, 235)

    local pad = P(12)
    local innerW = pw - pad * 2
    local x0 = px + pad
    local y = py + P(10)
    local hudCfg = Config.HUD

    local rpmH = P(10)
    drawTachometerSection(x0, y, innerW, rpmH, data, hudCfg, fonts, mult)
    y = y + rpmH + P(8)

    local gearW, gearH = P(40), P(44)
    drawPrimaryReadoutSection(x0, y, innerW, gearW, gearH, data, fonts, mult)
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

    drawStatusRailSection(x0, y, innerW, data, hudCfg, mult, now)
end

local function shouldShowSpeedometer(vehicle)
    if not manualVisible or not isElement(vehicle) or isPlayerMapVisible() then
        return false
    end
    local flags = MtaSpeedoTelemetry.getPlayerFlags()
    if not flags.loggedin or flags.screen or flags.hud or flags.victim then
        return false
    end
    return true
end

local function onRenderSpeedometer()
    local now = getTickCount()
    local dt = (lastRenderTick > 0) and min(0.1, (now - lastRenderTick) / 1000.0) or 0.016
    lastRenderTick = now

    local vehicle = getPedOccupiedVehicle(localPlayer)
    local shouldShow = shouldShowSpeedometer(vehicle)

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

    if transitionState <= 0.005 or not cachedSample then
        return
    end

    local e = MtaSpeedoUi.easeOutCubic(transitionState)
    local hudCfg = Config.HUD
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
