CamRecorderNet = CamRecorderNet or {}
local N = CamRecorderNet

N.module = "CamRecorder"
N.protocol = 1
N.maxChunk = 12288
N.leaseSeconds = 45
N.securityRange = 40
function N.captureRange()
    local settings=SandboxVars and SandboxVars.CamRecorder
    return ({20,30,40,50})[settings and settings.FixedCameraCoverage or 3] or 40
end
N.maxRecordingBytes = 268435456
N.postHeightMax = 4.00

function N.validId(value)
    return type(value) == "string" and #value >= 8 and #value <= 64
        and value:match("^[A-Za-z0-9_-]+$") ~= nil
end

function N.number(value, low, high)
    value = tonumber(value)
    if not value or value ~= value or value < low or value > high then return nil end
    return value
end

function N.integer(value, low, high)
    value = N.number(value, low, high)
    return value and math.floor(value) == value and value or nil
end

function N.safeName(value, limit)
    if type(value) ~= "string" or #value < 1 or #value > (limit or 96) then return nil end
    return value:match("^[A-Za-z0-9_.-]+$") and value or nil
end

function N.copy(source)
    local result = {}
    if type(source) ~= "table" then return result end
    for key, value in pairs(source) do
        if type(value) ~= "table" then result[key] = value end
    end
    return result
end
