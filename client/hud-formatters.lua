MtaSpeedoFormatters = {}

local floor = math.floor
local max = math.max
local min = math.min

local PCT_TEXT = {}
for i = 0, 100 do
    PCT_TEXT[i] = tostring(i) .. "%"
end

local DIGIT_CHARS = {
    [0] = "0",
    [1] = "1",
    [2] = "2",
    [3] = "3",
    [4] = "4",
    [5] = "5",
    [6] = "6",
    [7] = "7",
    [8] = "8",
    [9] = "9",
}

local speedCache = {
    value = -1,
    font = nil,
    d1 = "0",
    d2 = "0",
    d3 = "0",
    leadCount = 2,
    digitW = 0,
    digitStep = 0,
    totalW = 0,
}

local rpmWidthCache = {
    font = nil,
    width = 0,
}

local rpmTextCache = {
    bucket = -1,
    suffix = "",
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

function MtaSpeedoFormatters.getPercentText(pct)
    return PCT_TEXT[pct] or (tostring(pct) .. "%")
end

function MtaSpeedoFormatters.getRpmReadoutWidth(font)
    if rpmWidthCache.font ~= font then
        rpmWidthCache.font = font
        local wRpm = dxGetTextWidth("9990 RPM", 1.0, font)
        local wRot = dxGetTextWidth("9990 ROT", 1.0, font)
        rpmWidthCache.width = max(wRpm, wRot)
    end
    return rpmWidthCache.width
end

function MtaSpeedoFormatters.getSpeedMetrics(speed, font)
    if speedCache.font ~= font then
        speedCache.font = font
        local maxDigitW = 0
        for i = 0, 9 do
            local dw = dxGetTextWidth(DIGIT_CHARS[i], 1.0, font)
            if dw > maxDigitW then
                maxDigitW = dw
            end
        end
        speedCache.digitW = maxDigitW
        speedCache.digitStep = max(1, floor(maxDigitW * 0.92 + 0.5))
        speedCache.totalW = speedCache.digitStep * 2 + maxDigitW
    end

    local clamped = MtaSpeedoUi.clamp(floor((tonumber(speed) or 0) + 0.5), 0, 999)
    if speedCache.value ~= clamped then
        speedCache.value = clamped
        local c1 = floor(clamped / 100)
        local rem = clamped % 100
        local c2 = floor(rem / 10)
        local c3 = rem % 10
        speedCache.d1 = DIGIT_CHARS[c1]
        speedCache.d2 = DIGIT_CHARS[c2]
        speedCache.d3 = DIGIT_CHARS[c3]
        if clamped < 10 then
            speedCache.leadCount = 2
        elseif clamped < 100 then
            speedCache.leadCount = 1
        else
            speedCache.leadCount = 0
        end
    end

    return speedCache.d1, speedCache.d2, speedCache.d3, speedCache.leadCount, speedCache.digitW, speedCache.digitStep, speedCache.totalW
end

function MtaSpeedoFormatters.formatCompactOdometer(km)
    local tenths = max(0, floor((tonumber(km) or 0) * 10 + 0.5))
    if odoCompactCache.tenths ~= tenths then
        odoCompactCache.tenths = tenths
        odoCompactCache.text = string.format("%.1f KM", tenths * 0.1)
    end
    return odoCompactCache.text
end

function MtaSpeedoFormatters.formatFullOdometer(km)
    local tenths = max(0, floor((tonumber(km) or 0) * 10 + 0.5))
    if odoFullCache.tenths ~= tenths then
        odoFullCache.tenths = tenths
        odoFullCache.text = string.format("%06.1f KM", tenths * 0.1)
    end
    return odoFullCache.text
end

function MtaSpeedoFormatters.formatRpmReadout(rpm, vType)
    local clampedRpm = max(0, tonumber(rpm) or 0)
    local bucket = floor(clampedRpm * 0.1 + 0.5)
    local suffix = (vType == "Helicopter") and "ROT" or "RPM"
    if rpmTextCache.bucket ~= bucket or rpmTextCache.suffix ~= suffix then
        rpmTextCache.bucket = bucket
        rpmTextCache.suffix = suffix
        rpmTextCache.text = string.format("%04d %s", bucket * 10, suffix)
    end
    return rpmTextCache.text
end

function MtaSpeedoFormatters.formatAirTelemetry(altM, hdgDeg, vSpeedMps, deadzoneMps)
    local dz = deadzoneMps or 1.2
    local vState = (vSpeedMps > dz and 1) or (vSpeedMps < -dz and -1) or 0
    if airTelemetryCache.alt ~= altM or airTelemetryCache.hdg ~= hdgDeg then
        airTelemetryCache.alt = altM
        airTelemetryCache.hdg = hdgDeg
        airTelemetryCache.topText = string.format("KM/H · %03d°", hdgDeg)
        airTelemetryCache.bottomText = string.format("ALT %04dM", min(9999, max(0, altM)))
    end
    return airTelemetryCache.topText, airTelemetryCache.bottomText, vState
end

function MtaSpeedoFormatters.formatBoatTelemetry(knots, hdgDeg, odoKm)
    local tenths = max(0, floor((tonumber(odoKm) or 0) * 10 + 0.5))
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
    rpmWidthCache.font = nil
    rpmWidthCache.width = 0
end
