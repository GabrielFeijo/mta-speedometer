MtaSpeedoFormatters = {}

local floor = math.floor
local max = math.max
local min = math.min

local PCT_TEXT = {}
for i = 0, 100 do
    PCT_TEXT[i] = tostring(i) .. "%"
end

local speedCache = {
    value = -1,
    font = nil,
    lead = "00",
    active = "0",
    leadW = 0,
    activeW = 0,
}

local rpmTextCache = {
    bucket = -1,
    prefix = "",
    text = "0000 RPM",
}

local odoFullCache = {
    tenths = -1,
    text = "0000.0 KM",
}

local odoCompactCache = {
    tenths = -1,
    text = "0.0 KM",
}

local airTelemetryCache = {
    alt = -1,
    hdg = -1,
    vState = 0,
    topText = "KM/H · 000°",
    bottomText = "ALT 0000M",
}

local boatTelemetryCache = {
    kts = -1,
    hdg = -1,
    tenths = -1,
    topText = "KM/H · 00KT",
    bottomText = "000° · 0.0KM",
}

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

function MtaSpeedoFormatters.getPercentText(pct)
    return PCT_TEXT[pct] or (tostring(pct) .. "%")
end

function MtaSpeedoFormatters.getSpeedMetrics(speed, font)
    if speedCache.value ~= speed or speedCache.font ~= font then
        local lead, active = splitSpeedDigits(speed)
        speedCache.value = speed
        speedCache.font = font
        speedCache.lead = lead
        speedCache.active = active
        speedCache.leadW = (lead ~= "") and dxGetTextWidth(lead, 1.0, font) or 0
        speedCache.activeW = dxGetTextWidth(active, 1.0, font)
    end
    return speedCache.lead, speedCache.active, speedCache.leadW, speedCache.activeW
end

function MtaSpeedoFormatters.formatCompactOdometer(km)
    local tenths = floor((tonumber(km) or 0) * 10 + 0.5)
    if odoCompactCache.tenths ~= tenths then
        odoCompactCache.tenths = tenths
        odoCompactCache.text = string.format("%.1f KM", tenths * 0.1)
    end
    return odoCompactCache.text
end

function MtaSpeedoFormatters.formatFullOdometer(km)
    local tenths = floor((tonumber(km) or 0) * 10 + 0.5)
    if odoFullCache.tenths ~= tenths then
        odoFullCache.tenths = tenths
        odoFullCache.text = string.format("%06.1f KM", tenths * 0.1)
    end
    return odoFullCache.text
end

function MtaSpeedoFormatters.formatRpmReadout(rpm, category)
    local bucket = floor((tonumber(rpm) or 0) * 0.1 + 0.5)
    local suffix = (category == "air") and "ROT" or "RPM"
    if rpmTextCache.bucket ~= bucket or rpmTextCache.prefix ~= suffix then
        rpmTextCache.bucket = bucket
        rpmTextCache.prefix = suffix
        rpmTextCache.text = string.format("%04d %s", bucket * 10, suffix)
    end
    return rpmTextCache.text
end

function MtaSpeedoFormatters.formatAirTelemetry(altM, hdgDeg, vSpeedMps)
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

function MtaSpeedoFormatters.formatBoatTelemetry(knots, hdgDeg, odoKm)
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

function MtaSpeedoFormatters.resetMetricsCache()
    speedCache.value = -1
    speedCache.font = nil
end
