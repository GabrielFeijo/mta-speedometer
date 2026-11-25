MtaSpeedoIcons = {}

local RETRY_INTERVAL_MS = 2000

local allLoaded = false
local warnedUnsupported = false
local lastRetryTick = 0
local textures = {}

local ICON_PATHS = {
    arrow  = "assets/icons/arrow.svg",
    belt   = "assets/icons/belt.svg",
    brake  = "assets/icons/brake.svg",
    engine = "assets/icons/engine.svg",
    fuel   = "assets/icons/fuel.svg",
    lights = "assets/icons/lights.svg",
    lock   = "assets/icons/lock.svg",
    nitro  = "assets/icons/nitro.svg",
    window = "assets/icons/window.svg",
}

local function loadSvg(path)
    if type(svgCreate) ~= "function" then
        if not warnedUnsupported then
            warnedUnsupported = true
            outputDebugString("[mta_speedometer] svgCreate unavailable; vector icons disabled", 2)
        end
        return nil
    end
    if not fileExists(path) then
        return nil
    end
    local f = fileOpen(path, true)
    if not f then
        return nil
    end
    local size = fileGetSize(f)
    local xml = size > 0 and fileRead(f, size) or nil
    fileClose(f)
    if not xml or xml == "" then
        return nil
    end
    local tex = svgCreate(32, 32, xml)
    return isElement(tex) and tex or nil
end

local function loadIcons(forceAll)
    local now = getTickCount()
    if not forceAll and (allLoaded or warnedUnsupported) then
        return
    end
    if not forceAll and lastRetryTick > 0 and now >= lastRetryTick and (now - lastRetryTick) < RETRY_INTERVAL_MS then
        return
    end
    lastRetryTick = now
    local complete = true
    for key, path in pairs(ICON_PATHS) do
        if forceAll or not isElement(textures[key]) then
            if isElement(textures[key]) then
                destroyElement(textures[key])
            end
            textures[key] = loadSvg(path)
            if not isElement(textures[key]) then
                complete = false
            end
        end
    end
    allLoaded = complete
end

function MtaSpeedoIcons.ensureLoaded()
    loadIcons(false)
end

function MtaSpeedoIcons.reloadMissing()
    lastRetryTick = 0
    loadIcons(false)
end

function MtaSpeedoIcons.destroyAll()
    for key, tex in pairs(textures) do
        if isElement(tex) then
            destroyElement(tex)
        end
        textures[key] = nil
    end
    allLoaded = false
    lastRetryTick = 0
end

function MtaSpeedoIcons.draw(key, x, y, size, color, rotation)
    MtaSpeedoIcons.ensureLoaded()
    local tex = textures[key]
    if isElement(tex) then
        dxDrawImage(x, y, size, size, tex, rotation or 0, 0, 0, color, false)
    end
end

addEventHandler("onClientResourceStart", resourceRoot, function()
    loadIcons(true)
end)
addEventHandler("onClientResourceStop", resourceRoot, MtaSpeedoIcons.destroyAll)
addEventHandler("onClientRestore", root, function(didClearRenderTargets)
    if didClearRenderTargets then
        MtaSpeedoIcons.destroyAll()
        loadIcons(true)
        return
    end
    MtaSpeedoIcons.reloadMissing()
end)
