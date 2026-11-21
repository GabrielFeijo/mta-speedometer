MtaSpeedoIcons = {}

local loaded = false
local textures = {}

local ICON_PATHS = {
    arrow  = "assets/icons/arrow.svg",
    belt   = "assets/icons/belt.svg",
    brake  = "assets/icons/brake.svg",
    engine = "assets/icons/engine.svg",
    fuel   = "assets/icons/fuel.svg",
    lights = "assets/icons/lights.svg",
    lock   = "assets/icons/lock.svg",
    window = "assets/icons/window.svg",
}

local function loadSvg(path)
    if not fileExists(path) or type(svgCreate) ~= "function" then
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
    local tex = svgCreate(48, 48, xml)
    return isElement(tex) and tex or nil
end

function MtaSpeedoIcons.ensureLoaded()
    if loaded then
        return
    end
    loaded = true
    for key, path in pairs(ICON_PATHS) do
        textures[key] = loadSvg(path)
    end
end

function MtaSpeedoIcons.reloadMissing()
    loaded = true
    for key, path in pairs(ICON_PATHS) do
        if not isElement(textures[key]) then
            textures[key] = loadSvg(path)
        end
    end
end

function MtaSpeedoIcons.destroyAll()
    for key, tex in pairs(textures) do
        if isElement(tex) then
            destroyElement(tex)
        end
        textures[key] = nil
    end
    loaded = false
end

function MtaSpeedoIcons.draw(key, x, y, size, color, rotation)
    MtaSpeedoIcons.ensureLoaded()
    local tex = textures[key]
    if isElement(tex) then
        dxDrawImage(x, y, size, size, tex, rotation or 0, 0, 0, color, false)
    end
end

addEventHandler("onClientResourceStart", resourceRoot, MtaSpeedoIcons.ensureLoaded)
addEventHandler("onClientResourceStop", resourceRoot, MtaSpeedoIcons.destroyAll)
addEventHandler("onClientRestore", root, MtaSpeedoIcons.reloadMissing)
