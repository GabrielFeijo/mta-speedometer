MtaSpeedoUi = {}

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

MtaSpeedoUi.clamp = clamp

function MtaSpeedoUi.lerp(a, b, t)
    return a + (b - a) * clamp(t, 0, 1)
end

local function hudCfg()
    return (MtaSpeedoTheme and MtaSpeedoTheme.hud) or { baselineHeight = 1080, scaleMin = 0.8, scaleMax = 1.3, fadeMs = 180 }
end

function MtaSpeedoUi.scale()
    local _, h = guiGetScreenSize()
    local cfg = hudCfg()
    return clamp(h / (cfg.baselineHeight or 1080), cfg.scaleMin or 0.8, cfg.scaleMax or 1.3)
end

function MtaSpeedoUi.px(n)
    return math.floor((tonumber(n) or 0) * MtaSpeedoUi.scale() + 0.5)
end

function MtaSpeedoUi.easeOutCubic(t)
    t = clamp(tonumber(t) or 0, 0, 1)
    local inv = 1 - t
    return 1 - inv * inv * inv
end

function MtaSpeedoUi.color(name, alpha, mult)
    return MtaSpeedoTheme.rgba(name, math.floor(clamp((alpha or 255) * (mult or 1), 0, 255)))
end

function MtaSpeedoUi.panel(x, y, w, h, bgName, bgAlpha, lineName, mult, lineAlpha)
    if bgName then
        dxDrawRectangle(x, y, w, h, MtaSpeedoUi.color(bgName, bgAlpha or 215, mult))
    end
    if lineName then
        local c = MtaSpeedoUi.color(lineName, lineAlpha or 255, mult)
        dxDrawRectangle(x, y, w, 1, c)
        dxDrawRectangle(x, y + h - 1, w, 1, c)
        dxDrawRectangle(x, y, 1, h, c)
        dxDrawRectangle(x + w - 1, y, 1, h, c)
    end
end

function MtaSpeedoUi.label(text, x, y, w, h, colorName, alpha, font, alignX, alignY, scale, withShadow)
    local a = clamp(alpha or 255, 0, 255)
    local sc = scale or 1.0
    local ft = font or "default"
    local ax = alignX or "left"
    local ay = alignY or "center"
    if withShadow then
        dxDrawText(text, x + 1, y + 1, x + w + 1, y + h + 1, MtaSpeedoTheme.rgba("bg0", math.floor(a * 0.8)), sc, ft, ax, ay, false, false, false, false, true)
    end
    dxDrawText(text, x, y, x + w, y + h, MtaSpeedoTheme.rgba(colorName or "ink", a), sc, ft, ax, ay, false, false, false, false, true)
end

function MtaSpeedoUi.meter(x, y, w, ratio, fillName, mult, thickness)
    thickness = thickness or 3
    ratio = clamp(tonumber(ratio) or 0, 0, 1)
    dxDrawRectangle(x, y, w, thickness, MtaSpeedoUi.color("line", 255, mult))
    local fw = math.floor(w * ratio + 0.5)
    if fw > 0 then
        dxDrawRectangle(x, y, fw, thickness, MtaSpeedoUi.color(fillName or "ink", 255, mult))
    end
end

function MtaSpeedoUi.rpmStrip(x, y, w, h, ratio, cells, powerRatio, redlineRatio, mult)
    cells = math.max(6, tonumber(cells) or 18)
    ratio = clamp(tonumber(ratio) or 0, 0, 1)
    powerRatio = powerRatio or 0.74
    redlineRatio = redlineRatio or 0.88
    local gap = math.max(1, MtaSpeedoUi.px(2))
    local totalGaps = (cells - 1) * gap
    local cellW = math.max(2, math.floor((w - totalGaps) / cells))
    local activeCells = math.floor(ratio * cells + 0.5)

    for i = 1, cells do
        local cx = x + (i - 1) * (cellW + gap)
        local cellFrac = i / cells
        if i <= activeCells and ratio > 0.01 then
            local tone = "ink"
            if cellFrac >= redlineRatio then
                tone = "signal"
            elseif cellFrac >= powerRatio then
                tone = "brass"
            end
            dxDrawRectangle(cx, y, cellW, h, MtaSpeedoUi.color(tone, 245, mult))
        else
            local emptyTone = cellFrac >= redlineRatio and "signalDeep" or "bg2"
            local emptyAlpha = cellFrac >= redlineRatio and 110 or 220
            dxDrawRectangle(cx, y, cellW, h, MtaSpeedoUi.color(emptyTone, emptyAlpha, mult))
        end
    end
end
