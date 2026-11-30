require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeText"

ProjectALife = ProjectALife or {}

local Retry = ProjectALife.RuntimeRetry or {}
ProjectALife.RuntimeRetry = Retry

Retry.settings = Retry.settings or {
    delaysMs = { 5000, 15000, 30000 },
    everyMs = 60000,
    maxTries = 10,
    reasonChars = 96,
    maxLogLines = 16,
}

function Retry.reset()
    Retry.state = { tries = 0, nextAtMs = nil, reason = nil, failed = false,
        logged = {}, logCount = 0, recoveredAfter = nil }
end
if Retry.state == nil then Retry.reset() end

function Retry.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("runtime_start_retry") == true
end

function Retry.now()
    if type(Retry.clock) == "function" then return Retry.clock() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Retry.say(line)
    if type(Retry.printer) == "function" then
        Retry.printer(line)
    elseif type(print) == "function" then
        print(line)
    end
end

function Retry.short(reason)
    local text = tostring(reason or "unknown")
    local cut = string.find(text, "\n", 1, true)
    if cut ~= nil then text = string.sub(text, 1, cut - 1) end
    text = string.gsub(text, "^[^:]*%.lua:%d+: ", "")
    local limit = tonumber(Retry.settings.reasonChars) or 96
    if #text > limit then text = string.sub(text, 1, limit) end
    text = string.gsub(text, "[%.%s]+$", "")
    if text == "" then text = "unknown" end
    return text
end

function Retry.delayFor(tries)
    local list = Retry.settings.delaysMs or {}
    return tonumber(list[tries + 1]) or tonumber(Retry.settings.everyMs) or 60000
end

function Retry.log(reason)
    local st = Retry.state
    local key = Retry.short(reason)
    if st.logged[key] == true or st.logCount >= (tonumber(Retry.settings.maxLogLines) or 16) then return false end
    st.logged[key] = true
    st.logCount = st.logCount + 1
    Retry.say("[ALife] runtime start failed (try " .. tostring(st.tries + 1) .. "): " .. tostring(reason))
    return true
end

function Retry.clear(started)
    local st = Retry.state
    if started and st.reason ~= nil then
        st.recoveredAfter = st.tries
        Retry.say("[ALife] runtime started after " .. tostring(st.tries) .. " retries")
    end
    st.nextAtMs, st.reason, st.failed = nil, nil, false
end

function Retry.note(reason, now)
    local st = Retry.state
    st.reason = reason
    Retry.log(reason)
    if st.tries >= (tonumber(Retry.settings.maxTries) or 10) then
        st.failed, st.nextAtMs = true, nil
        Retry.say("[ALife] runtime start gave up after " .. tostring(st.tries) .. " retries: " .. tostring(reason))
        return "failed"
    end
    st.nextAtMs = now + Retry.delayFor(st.tries)
    return "scheduled"
end

function Retry.skippable(reason)
    return reason == "server_authority_required" or reason == "already_started"
end

function Retry.begin(attempt, now)
    if not Retry.on() then return "off" end
    if type(attempt) == "function" then Retry.attempt = attempt end
    local runtime = ProjectALife.Runtime
    if type(runtime) ~= "table" then return "no_runtime" end
    if runtime.started == true then
        Retry.clear(true)
        return "started"
    end
    local st = Retry.state
    if st.nextAtMs ~= nil or st.failed then return "pending" end
    if Retry.skippable(runtime.lastError) then return "skipped" end
    return Retry.note(runtime.lastError, now or Retry.now())
end

function Retry.tick(now)
    local st = Retry.state
    if st.nextAtMs == nil then return nil end
    now = now or Retry.now()
    if now < st.nextAtMs then return nil end
    local runtime = ProjectALife.Runtime
    if type(runtime) ~= "table" then return nil end
    if runtime.started == true then
        Retry.clear(true)
        return "started"
    end
    if not Retry.on() or type(Retry.attempt) ~= "function" then
        st.nextAtMs = nil
        return "off"
    end
    st.tries = st.tries + 1
    st.nextAtMs = nil
    local ok, thrown = pcall(Retry.attempt)
    if runtime.started == true then
        Retry.clear(true)
        return "started"
    end
    local reason = runtime.lastError
    if not ok then reason = thrown end
    if Retry.skippable(reason) then
        st.reason = nil
        return "skipped"
    end
    return Retry.note(reason, now)
end

function Retry.status()
    local st = Retry.state
    if st.failed then return { state = "failed", tries = st.tries, reason = Retry.short(st.reason) } end
    if st.reason ~= nil then return { state = "retrying", tries = st.tries + 1, reason = Retry.short(st.reason) } end
    return nil
end

function Retry.line(state, tries, reason)
    local Text = ProjectALife.Text
    local vars = { n = tostring(tries or 0), reason = tostring(reason or "unknown") }
    if state == "failed" then
        return Text.ui("A-Life could not start: {reason}, restart the game and send console.txt", vars)
    end
    return Text.ui("A-Life is starting (retry {n}): {reason}", vars)
end

function Retry.statusLine()
    local row = Retry.status()
    if row == nil then return nil end
    return Retry.line(row.state, row.tries, row.reason)
end
