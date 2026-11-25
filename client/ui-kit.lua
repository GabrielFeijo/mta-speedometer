MtaSpeedoUi = {}

local floor = math.floor
local max = math.max

local cachedSW, cachedSH = guiGetScreenSize()
local cachedScale = nil
local pxCache = {}
local colorCache = {}

local SOLID_FILL_ALPHA = 230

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

function MtaSpeedoUi.syncResolution()
    local sw, sh = guiGetScreenSize()
    if cachedScale and sw == cachedSW and sh == cachedSH then
        return false
    end
    cachedSW = sw
    cachedSH = sh
    pxCache = {}
    local cfg = hudCfg()
    cachedScale = clamp(sh / (cfg.baselineHeight or 1080), cfg.scaleMin or 0.8, cfg.scaleMax or 1.3)
    return true
end

MtaSpeedoUi.syncResolution()

function MtaSpeedoUi.getScreenSize()
    return cachedSW, cachedSH
end

function MtaSpeedoUi.scale()
    if not cachedScale then
        MtaSpeedoUi.syncResolution()
    end
    return cachedScale
end

function MtaSpeedoUi.px(n)
    local cached = pxCache[n]
    if cached then
        return cached
    end
    local val = tonumber(n) or 0
    local scaled = floor(val * MtaSpeedoUi.scale() + 0.5)
    pxCache[val] = scaled
    return scaled
end

function MtaSpeedoUi.easeOutCubic(t)
    t = clamp(tonumber(t) or 0, 0, 1)
    local inv = 1 - t
    return 1 - inv * inv * inv
end

function MtaSpeedoUi.color(name, alpha, mult)
    local a = (alpha or 255) * (mult or 1)
    if a < 0 then
        a = 0
    elseif a > 255 then
        a = 255
    end
    a = floor(a)
    local byAlpha = colorCache[name]
    if not byAlpha then
        byAlpha = {}
        colorCache[name] = byAlpha
    end
    local packed = byAlpha[a]
    if not packed then
        packed = MtaSpeedoTheme.rgba(name, a)
        byAlpha[a] = packed
    end
    return packed
end

function MtaSpeedoUi.panel(x, y, w, h, bgName, bgAlpha, lineName, mult, lineAlpha)
    local solidFill = bgName and lineName and w > 2 and h > 2 and (bgAlpha or 215) * (mult or 1) >= SOLID_FILL_ALPHA
    if solidFill then
        dxDrawRectangle(x, y, w, h, MtaSpeedoUi.color(lineName, lineAlpha or 255, mult))
        dxDrawRectangle(x + 1, y + 1, w - 2, h - 2, MtaSpeedoUi.color(bgName, bgAlpha or 215, mult))
        return
    end
    if bgName then
        local fillCol = MtaSpeedoUi.color(bgName, bgAlpha or 215, mult)
        if lineName and w > 2 and h > 2 then
            dxDrawRectangle(x + 1, y + 1, w - 2, h - 2, fillCol)
        else
            dxDrawRectangle(x, y, w, h, fillCol)
        end
    end
    if not lineName then
        return
    end
    local c = MtaSpeedoUi.color(lineName, lineAlpha or 255, mult)
    dxDrawRectangle(x, y, w, 1, c)
    if h > 1 then
        dxDrawRectangle(x, y + h - 1, w, 1, c)
    end
    if h > 2 then
        dxDrawRectangle(x, y + 1, 1, h - 2, c)
        if w > 1 then
            dxDrawRectangle(x + w - 1, y + 1, 1, h - 2, c)
        end
    end
end

function MtaSpeedoUi.label(text, x, y, w, h, colorName, alpha, font, alignX, alignY, clip)
    dxDrawText(text, x, y, x + w, y + h, MtaSpeedoUi.color(colorName or "ink", alpha, 1), 1.0, font or "default", alignX or "left", alignY or "center", clip == true, false, false, false, true)
end

function MtaSpeedoUi.meter(x, y, w, ratio, fillName, mult, thickness)
    local th = thickness or 3
    local r = clamp(tonumber(ratio) or 0, 0, 1)
    dxDrawRectangle(x, y, w, th, MtaSpeedoUi.color("line", 255, mult))
    local fw = floor(w * r + 0.5)
    if fw > 0 then
        dxDrawRectangle(x, y, fw, th, MtaSpeedoUi.color(fillName or "ink", 255, mult))
    end
end

local function resolveActiveRpmTone(cellFrac, powerRatio, redlineRatio)
    if cellFrac >= redlineRatio then
        return "signal"
    end
    if cellFrac >= powerRatio then
        return "brass"
    end
    return "ink"
end

function MtaSpeedoUi.rpmStrip(x, y, w, h, ratio, cells, powerRatio, redlineRatio, mult)
    local totalCells = max(6, tonumber(cells) or 18)
    local r = clamp(tonumber(ratio) or 0, 0, 1)
    local pRatio = powerRatio or 0.74
    local rRatio = redlineRatio or 0.88
    local gap = max(1, MtaSpeedoUi.px(2))
    local span = w + gap
    local activeCells = (r > 0.01) and clamp(floor(r * totalCells + 0.5), 0, totalCells) or 0

    local inkCol = MtaSpeedoUi.color("ink", 245, mult)
    local brassCol = MtaSpeedoUi.color("brass", 245, mult)
    local signalCol = MtaSpeedoUi.color("signal", 245, mult)
    local emptyNormalCol = MtaSpeedoUi.color("bg2", 220, mult)
    local emptyRedlineCol = MtaSpeedoUi.color("signalDeep", 110, mult)

    for i = 1, totalCells do
        local cx = x + floor((i - 1) * span / totalCells)
        local nx = x + floor(i * span / totalCells) - gap
        local cw = max(2, nx - cx)
        local cellFrac = i / totalCells
        if i <= activeCells then
            local tone = resolveActiveRpmTone(cellFrac, pRatio, rRatio)
            local col = (tone == "signal" and signalCol) or (tone == "brass" and brassCol) or inkCol
            dxDrawRectangle(cx, y, cw, h, col)
        else
            local col = (cellFrac >= rRatio) and emptyRedlineCol or emptyNormalCol
            dxDrawRectangle(cx, y, cw, h, col)
        end
    end
end
