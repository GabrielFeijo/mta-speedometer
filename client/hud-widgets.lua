MtaSpeedoWidgets = {}

local abs = math.abs
local ceil = math.ceil
local floor = math.floor
local max = math.max
local min = math.min

local slotIcons = {}
local slotActive = {}
local slotTones = {}
local slotRots = {}

local function P(n)
    return MtaSpeedoUi.px(n)
end

function MtaSpeedoWidgets.drawSplitSpeed(x, y, h, speed, font, mult)
    local d1, d2, d3, leadCount, digitW, digitStep, totalW = MtaSpeedoFormatters.getSpeedMetrics(speed, font)
    local leadAlpha = 215 * mult
    local activeAlpha = 255 * mult
    MtaSpeedoUi.label(d1, x, y, digitW, h, (leadCount >= 1) and "inkFaint" or "ink", (leadCount >= 1) and leadAlpha or activeAlpha, font, "center", "center")
    MtaSpeedoUi.label(d2, x + digitStep, y, digitW, h, (leadCount >= 2) and "inkFaint" or "ink", (leadCount >= 2) and leadAlpha or activeAlpha, font, "center", "center")
    MtaSpeedoUi.label(d3, x + digitStep * 2, y, digitW, h, "ink", activeAlpha, font, "center", "center")
    return totalW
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

local function drawVerticalRateGauge(x, y, vSpeedMps, maxRateMps, accentTone, mult)
    local barW = max(4, P(5))
    local barH = max(14, P(18))
    local gx = x + max(4, P(5))
    local midY = y + floor(barH * 0.5)

    dxDrawRectangle(gx, y, barW, barH, MtaSpeedoUi.color("bg2", 220, mult))
    dxDrawRectangle(gx - 2, midY, barW + 4, 1, MtaSpeedoUi.color("lineStrong", 220, mult))

    local norm = MtaSpeedoUi.clamp((vSpeedMps or 0) / (maxRateMps or 18.0), -1, 1)
    local fillH = floor(abs(norm) * (barH * 0.5) + 0.5)
    if fillH < 1 then
        return
    end
    local fillY = (norm >= 0) and (midY - fillH) or (midY + 1)
    dxDrawRectangle(gx + 1, fillY, max(2, barW - 2), fillH, MtaSpeedoUi.color(accentTone or "brass", 245, mult))
end

function MtaSpeedoWidgets.drawMeterRow(x, y, w, iconKey, label, pct, tone, fonts, mult)
    local iconS = P(12)
    local labelW = P(42)
    local valW = P(32)
    local rowH = P(15)

    if iconKey then
        local iconTone = (tone == "signal") and "signal" or (tone == "warn" and "warn" or "inkDim")
        MtaSpeedoIcons.draw(iconKey, x, y + floor((rowH - iconS) * 0.5), iconS, MtaSpeedoUi.color(iconTone, 230, mult), 0)
    end
    local lx = x + iconS + P(5)
    MtaSpeedoUi.label(label, lx, y, labelW, rowH, "inkDim", 235 * mult, fonts.uiSm, "left", "center", true)

    local barX = lx + labelW
    local barW = w - (barX - x) - valW - P(4)
    local barH = max(2, P(3))
    local barY = y + floor((rowH - barH) * 0.5)
    MtaSpeedoUi.meter(barX, barY, barW, pct * 0.01, tone, mult, barH)

    local pctStr = MtaSpeedoFormatters.getPercentText(pct)
    MtaSpeedoUi.label(pctStr, x + w - valW, y, valW, rowH, (tone == "ok") and "ink" or tone, 245 * mult, fonts.monoSm, "right", "center", true)
end

function MtaSpeedoWidgets.drawTachometerSection(x0, y, innerW, rpmH, data, hudCfg, fonts, mult)
    if not data.engineOn then
        MtaSpeedoUi.panel(x0, y - P(1), innerW, rpmH + P(3), "bg2", 240, "signalDeep", mult, 220)
        MtaSpeedoUi.label(hudCfg.engineOffLabel or "MOTOR DESLIGADO  ·  [J] LIGAR", x0, y - P(1), innerW, rpmH + P(3), "signal", 245 * mult, fonts.uiBold, "center", "center", true)
        return
    end
    local rpmTextW = ceil(MtaSpeedoFormatters.getRpmReadoutWidth(fonts.monoSm)) + P(2)
    local rpmGap = P(6)
    local rpmBarW = max(P(60), innerW - rpmTextW - rpmGap)
    local redlineRatio = hudCfg.redlineRatio or 0.88
    MtaSpeedoUi.rpmStrip(x0, y, rpmBarW, rpmH, data.rpmRatio, hudCfg.rpmCells or 18, hudCfg.powerBandRatio or 0.74, redlineRatio, mult)
    local rpmTone = (data.rpmRatio >= redlineRatio) and "signal" or "inkDim"
    MtaSpeedoUi.label(MtaSpeedoFormatters.formatRpmReadout(data.rpm, data.vType), x0 + rpmBarW + rpmGap, y - P(2), rpmTextW, rpmH + P(4), rpmTone, 240 * mult, fonts.monoSm, "right", "center", true)
end

function MtaSpeedoWidgets.drawPrimaryReadoutSection(x0, y, innerW, gearW, gearH, data, hudCfg, fonts, mult)
    local gearLine = (data.gearTone == "signal") and "signal" or "lineStrong"
    local gearFont = (string.len(data.gearText or "N") > 1) and fonts.displaySm or fonts.gearLg
    local gearOffsetY = (gearFont == fonts.displaySm) and 0 or -P(2)
    MtaSpeedoUi.panel(x0, y, gearW, gearH, "bg2", 245, gearLine, mult, 235)
    MtaSpeedoUi.label(data.gearText, x0, y + gearOffsetY, gearW, gearH, data.gearTone, 255 * mult, gearFont, "center", "center")

    local speedX = x0 + gearW + P(12)
    local speedW = MtaSpeedoWidgets.drawSplitSpeed(speedX, y - P(2), gearH, data.speedKmh, fonts.speedHuge, mult)

    local infoX = speedX + speedW + P(8)
    local rightWidgetW = P(20)
    local infoW = (x0 + innerW - rightWidgetW) - infoX
    local category = data.category

    if category == "air" then
        local topTxt, botTxt, vState = MtaSpeedoFormatters.formatAirTelemetry(data.altitudeM, data.headingDeg, data.verticalSpeedMps, hudCfg.variometerDeadzoneMps)
        local vTone = (vState == 1 and "ok") or (vState == -1 and "warn") or "brass"
        MtaSpeedoUi.label(topTxt, infoX, y + P(5), infoW, P(14), "inkDim", 235 * mult, fonts.uiBold, "left", "center", true)
        MtaSpeedoUi.label(botTxt, infoX, y + P(23), infoW + rightWidgetW, P(14), vTone, 240 * mult, fonts.monoSm, "left", "center", true)
        drawVerticalRateGauge(x0 + innerW - P(15), y + P(4), data.verticalSpeedMps, hudCfg.variometerMaxMps, vTone, mult)
        return
    end

    if category == "boat" then
        local topTxt, botTxt = MtaSpeedoFormatters.formatBoatTelemetry(data.knots, data.headingDeg, data.odometerKm)
        MtaSpeedoUi.label(topTxt, infoX, y + P(5), infoW + rightWidgetW, P(14), "inkDim", 235 * mult, fonts.uiBold, "left", "center", true)
        MtaSpeedoUi.label(botTxt, infoX, y + P(23), infoW + rightWidgetW, P(14), "brass", 240 * mult, fonts.monoSm, "left", "center", true)
        return
    end

    MtaSpeedoUi.label("KM/H", infoX, y + P(5), infoW, P(14), "inkDim", 235 * mult, fonts.uiBold, "left", "center", true)
    MtaSpeedoUi.label(MtaSpeedoFormatters.formatFullOdometer(data.odometerKm), infoX, y + P(23), infoW + rightWidgetW, P(14), "brass", 240 * mult, fonts.monoSm, "left", "center", true)

    if data.wheelCount == 2 then
        drawMotoWheelDiagram(x0 + innerW - P(15), y + P(4), data.wheels, mult)
    elseif data.wheelCount == 4 then
        drawFourWheelDiagram(x0 + innerW - P(15), y + P(4), data.wheels, mult)
    end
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
    local engineTone = data.engineTone or "ok"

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

function MtaSpeedoWidgets.drawStatusRailSection(x0, y, innerW, data, hudCfg, mult, now)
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
