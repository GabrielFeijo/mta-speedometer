MtaSpeedoFonts = {}

local uiScale = (MtaSpeedoUi and MtaSpeedoUi.scale and MtaSpeedoUi.scale()) or 1.0
local cache = {}
local fontBundle = nil

local function px(n, minV)
    return math.max(minV or 1, math.floor(n * uiScale + 0.5))
end

local FONT_SPECS = {
    speedHuge = {
        size = px(38, 18),
        bold = false,
        fallback = "default-bold",
        paths = { "assets/fonts/display.ttf", ":mta_racing/assets/fonts/display.ttf" },
    },
    gearLg = {
        size = px(24, 12),
        bold = false,
        fallback = "default-bold",
        paths = { "assets/fonts/display.ttf", ":mta_racing/assets/fonts/display.ttf" },
    },
    displaySm = {
        size = px(13, 9),
        bold = false,
        fallback = "default-bold",
        paths = { "assets/fonts/display-medium.ttf", "assets/fonts/display.ttf" },
    },
    uiBold = {
        size = px(9.5, 8),
        bold = true,
        fallback = "default-bold",
        paths = { "assets/fonts/ui.ttf", ":mta_racing/assets/fonts/ui.ttf" },
    },
    uiReg = {
        size = px(9, 8),
        bold = false,
        fallback = "default",
        paths = { "assets/fonts/ui.ttf", ":mta_racing/assets/fonts/ui.ttf" },
    },
    uiSm = {
        size = px(8, 7),
        bold = false,
        fallback = "default",
        paths = { "assets/fonts/ui.ttf", ":mta_racing/assets/fonts/ui.ttf" },
    },
    monoMd = {
        size = px(10.5, 8),
        bold = false,
        fallback = "default-bold",
        paths = { "assets/fonts/mono.ttf", ":mta_racing/assets/fonts/mono.ttf" },
    },
    monoSm = {
        size = px(8.5, 7),
        bold = false,
        fallback = "default",
        paths = { "assets/fonts/mono.ttf", ":mta_racing/assets/fonts/mono.ttf" },
    },
}

local function createFromCandidatePaths(spec)
    for _, path in ipairs(spec.paths) do
        if fileExists(path) then
            local handle = dxCreateFont(path, spec.size, spec.bold, "antialiased")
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
    for key in pairs(FONT_SPECS) do
        MtaSpeedoFonts.get(key)
    end
    fontBundle = {
        speedHuge = MtaSpeedoFonts.get("speedHuge"),
        gearLg    = MtaSpeedoFonts.get("gearLg"),
        displaySm = MtaSpeedoFonts.get("displaySm"),
        uiBold    = MtaSpeedoFonts.get("uiBold"),
        uiReg     = MtaSpeedoFonts.get("uiReg"),
        uiSm      = MtaSpeedoFonts.get("uiSm"),
        monoMd    = MtaSpeedoFonts.get("monoMd"),
        monoSm    = MtaSpeedoFonts.get("monoSm"),
    }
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

addEventHandler("onClientResourceStart", resourceRoot, MtaSpeedoFonts.preloadAll)
addEventHandler("onClientResourceStop", resourceRoot, MtaSpeedoFonts.destroyAll)
