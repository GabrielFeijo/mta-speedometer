MtaSpeedoFonts = {}

local cache = {}
local fontBundle = nil

local FONT_SPECS = {
    speedHuge = {
        baseSize = 38,
        minSize = 18,
        bold = false,
        fallback = "default-bold",
        paths = { "assets/fonts/display.ttf" },
    },
    gearLg = {
        baseSize = 24,
        minSize = 12,
        bold = false,
        fallback = "default-bold",
        paths = { "assets/fonts/display.ttf" },
    },
    displaySm = {
        baseSize = 13,
        minSize = 9,
        bold = false,
        fallback = "default-bold",
        paths = { "assets/fonts/display-medium.ttf", "assets/fonts/display.ttf" },
    },
    uiBold = {
        baseSize = 9.5,
        minSize = 8,
        bold = true,
        fallback = "default-bold",
        paths = { "assets/fonts/ui.ttf" },
    },
    uiReg = {
        baseSize = 9,
        minSize = 8,
        bold = false,
        fallback = "default",
        paths = { "assets/fonts/ui.ttf" },
    },
    uiSm = {
        baseSize = 8,
        minSize = 7,
        bold = false,
        fallback = "default",
        paths = { "assets/fonts/ui.ttf" },
    },
    monoMd = {
        baseSize = 10.5,
        minSize = 8,
        bold = false,
        fallback = "default-bold",
        paths = { "assets/fonts/mono.ttf" },
    },
    monoSm = {
        baseSize = 8.5,
        minSize = 7,
        bold = false,
        fallback = "default",
        paths = { "assets/fonts/mono.ttf" },
    },
}

local function computeScaledSize(spec)
    local uiScale = (MtaSpeedoUi and MtaSpeedoUi.scale and MtaSpeedoUi.scale()) or 1.0
    return math.max(spec.minSize or 1, math.floor(spec.baseSize * uiScale + 0.5))
end

local function createFromCandidatePaths(spec)
    local size = computeScaledSize(spec)
    for _, path in ipairs(spec.paths) do
        if fileExists(path) then
            local handle = dxCreateFont(path, size, spec.bold, "antialiased")
            if isElement(handle) then
                return handle
            end
        end
    end
    return spec.fallback
end

function MtaSpeedoFonts.get(key)
    local cached = cache[key]
    if cached ~= nil and (type(cached) == "string" or isElement(cached)) then
        return cached
    end

    local spec = FONT_SPECS[key]
    if not spec then
        return "default-bold"
    end

    local resolved = createFromCandidatePaths(spec)
    cache[key] = resolved
    return resolved
end

function MtaSpeedoFonts.preloadAll()
    local bundle = {}
    for key in pairs(FONT_SPECS) do
        bundle[key] = MtaSpeedoFonts.get(key)
    end
    fontBundle = bundle
end

function MtaSpeedoFonts.getAll()
    if not fontBundle then
        MtaSpeedoFonts.preloadAll()
    end
    return fontBundle
end

function MtaSpeedoFonts.destroyAll()
    for key, fontHandle in pairs(cache) do
        if isElement(fontHandle) then
            destroyElement(fontHandle)
        end
        cache[key] = nil
    end
    fontBundle = nil
end

function MtaSpeedoFonts.rebuild()
    MtaSpeedoFonts.destroyAll()
    MtaSpeedoFonts.preloadAll()
end

addEventHandler("onClientResourceStart", resourceRoot, MtaSpeedoFonts.preloadAll)
addEventHandler("onClientResourceStop", resourceRoot, MtaSpeedoFonts.destroyAll)
