-- PZ_StutterEvidence 1.0.2
-- Diagnostic-only client mod for Project Zomboid Build 42.
-- Records frame/logic hitches and lightweight context. Does not change gameplay,
-- zombie AI, population, player state, or save data.

local S = {
    VERSION = "1.0.2",
    FILE_PREFIX = "PZ_StutterEvidence_",
    FRAME_THRESHOLD_MS = 33,
    LOGIC_THRESHOLD_MS = 40,
    CONTEXT_INTERVAL_MS = 1000,
    FLUSH_INTERVAL_MS = 5000,
    MAX_BUFFER_ROWS = 512,
    buffer = {},
    lastFrameMs = nil,
    lastLogicMs = nil,
    lastContextMs = nil,
    lastFlushMs = nil,
    fileName = nil,
    fileStarted = false,
    started = false,
    registered = {},
    clockName = "getTimestampMs"
}

local function nowMs()
    if type(getTimestampMs) == "function" then
        local ok, value = pcall(getTimestampMs)
        if ok and type(value) == "number" then
            return value
        end
    end
    S.clockName = "os.clock"
    return os.clock() * 1000
end

local function log(message)
    print("[PZ_StutterEvidence] " .. tostring(message))
end

local function csv(value)
    if value == nil then return "" end
    local s = tostring(value)
    s = string.gsub(s, '"', '""')
    if string.find(s, '[,"\r\n]') then
        return '"' .. s .. '"'
    end
    return s
end

local function row(values)
    local out = {}
    for i = 1, #values do
        out[i] = csv(values[i])
    end
    return table.concat(out, ",") .. "\n"
end

local function getPlayerContext()
    local x, y, z, moving = "", "", "", ""
    local zombies = ""

    if type(getPlayer) == "function" then
        local ok, player = pcall(getPlayer)
        if ok and player then
            local okX, valueX = pcall(function() return player:getX() end)
            local okY, valueY = pcall(function() return player:getY() end)
            local okZ, valueZ = pcall(function() return player:getZ() end)
            local okM, valueM = pcall(function() return player:isMoving() end)
            if okX then x = valueX end
            if okY then y = valueY end
            if okZ then z = valueZ end
            if okM then moving = valueM and 1 or 0 end
        end
    end

    if type(getCell) == "function" then
        local okCell, cell = pcall(getCell)
        if okCell and cell then
            local okList, list = pcall(function() return cell:getZombieList() end)
            if okList and list then
                local okSize, size = pcall(function() return list:size() end)
                if okSize then zombies = size end
            end
        end
    end

    local luaKB = ""
    if type(collectgarbage) == "function" then
        local ok, value = pcall(collectgarbage, "count")
        if ok then luaKB = value end
    end

    return x, y, z, moving, zombies, luaKB
end

local function queue(eventName, deltaMs, note)
    local x, y, z, moving, zombies, luaKB = getPlayerContext()
    S.buffer[#S.buffer + 1] = row({
        os.time(), eventName, string.format("%.3f", deltaMs or 0),
        x, y, z, moving, zombies, luaKB, note or ""
    })

    if #S.buffer > S.MAX_BUFFER_ROWS then
        table.remove(S.buffer, 1)
    end
end

local function writeBatch()
    if #S.buffer == 0 then return true end
    if type(getFileWriter) ~= "function" then
        log("CSV unavailable: getFileWriter is not defined; will retry.")
        return false
    end

    local okOpen, writer = pcall(getFileWriter, S.fileName, S.fileStarted, true)
    if not okOpen or not writer then
        log("CSV open failed; will retry on next flush.")
        return false
    end

    local okWrite, err = pcall(function()
        if not S.fileStarted then
            writer:write("unix_time,event,delta_ms,x,y,z,moving,loaded_zombies,lua_heap_kb,note\n")
        end
        for i = 1, #S.buffer do
            writer:write(S.buffer[i])
        end
        writer:close()
    end)

    if not okWrite then
        pcall(function() writer:close() end)
        log("CSV write failed: " .. tostring(err))
        return false
    end

    S.fileStarted = true
    S.buffer = {}
    return true
end

local function flushIfDue(force)
    local t = nowMs()
    if force or not S.lastFlushMs or (t - S.lastFlushMs) >= S.FLUSH_INTERVAL_MS then
        if writeBatch() then
            S.lastFlushMs = t
        end
    end
end

local function onRenderTick()
    local t = nowMs()
    if S.lastFrameMs then
        local delta = t - S.lastFrameMs
        if delta >= S.FRAME_THRESHOLD_MS then
            queue("FRAME_HITCH", delta, "threshold_ms=" .. S.FRAME_THRESHOLD_MS)
        end
    end
    S.lastFrameMs = t
end

local function onTick()
    local t = nowMs()
    if S.lastLogicMs then
        local delta = t - S.lastLogicMs
        if delta >= S.LOGIC_THRESHOLD_MS then
            queue("LOGIC_HITCH", delta, "threshold_ms=" .. S.LOGIC_THRESHOLD_MS)
        end
    end
    S.lastLogicMs = t

    if not S.lastContextMs or (t - S.lastContextMs) >= S.CONTEXT_INTERVAL_MS then
        queue("CONTEXT", 0, "clock=" .. S.clockName)
        S.lastContextMs = t
    end

    flushIfDue(false)
end

local function registerEvent(eventName, callback)
    if type(Events) ~= "table" then
        log("Events table unavailable; cannot register " .. eventName)
        return false
    end

    local event = Events[eventName]
    if event == nil or type(event.Add) ~= "function" then
        log("Event unavailable: " .. eventName)
        return false
    end

    local ok, err = pcall(function() event.Add(callback) end)
    if not ok then
        log("Event registration failed for " .. eventName .. ": " .. tostring(err))
        return false
    end

    S.registered[eventName] = true
    log("Registered " .. eventName)
    return true
end

local function initialize()
    if S.started then return end
    S.started = true
    local stamp = tostring(os.time())
    S.fileName = S.FILE_PREFIX .. stamp .. ".csv"
    S.lastFlushMs = nowMs()
    log("Version " .. S.VERSION .. " initializing; output: Zomboid/Lua/" .. S.fileName)
    log("Clock source: " .. S.clockName)
    registerEvent("OnRenderTick", onRenderTick)
    registerEvent("OnTick", onTick)
    queue("SESSION_START", 0, "version=" .. S.VERSION)
    flushIfDue(true)
end

-- Register the startup hook defensively. Some game versions/load orders may
-- not expose it to client Lua, so initialize immediately as a safe fallback.
if not registerEvent("OnGameStart", initialize) then
    initialize()
end
