MtaSpeedoTheme = {
    color = {
        bg0 = { 15, 16, 18 },
        bg1 = { 22, 23, 26 },
        bg2 = { 30, 32, 36 },
        bg3 = { 38, 40, 45 },
        line = { 44, 46, 51 },
        lineStrong = { 61, 64, 70 },
        ink = { 236, 232, 220 },
        inkDim = { 162, 159, 148 },
        inkFaint = { 107, 105, 95 },
        signal = { 217, 72, 47 },
        signalDeep = { 142, 47, 32 },
        brass = { 200, 164, 85 },
        ok = { 127, 163, 122 },
        warn = { 212, 155, 63 },
    },
    hud = {
        baselineHeight = 1080,
        scaleMin = 0.8,
        scaleMax = 1.3,
        fadeMs = 180,
        rightOffset = 24,
        bottomOffset = 24,
        rpmCells = 18,
    },
}

function MtaSpeedoTheme.rgba(name, alpha)
    local c = MtaSpeedoTheme.color[name] or MtaSpeedoTheme.color.ink
    return tocolor(c[1], c[2], c[3], alpha or 255)
end
