require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifePerfLog"
ProjectALife = ProjectALife or {}

if ProjectALife.SpikeTrace ~= nil then return ProjectALife.SpikeTrace end

-- Frame spike trace (row perf18_spike_trace). Fed by the PerfLive frame sampler, so it only runs while
-- Diagnostics and perf12_live_log are on. Records what A-Life ran between two frame samples.
local Trace = {
    rowName = "perf18_spike_trace",
    settings = { gapMs = 100, pauseMs = 5000, maxLines = 30, keepFrames = 3, topRows = 8, prevRows = 3, minMs = 1,
        refreshFrames = 120, heap = true, worstKeep = 30, recentKeep = 10, engineShare = 0.1,
        events = { "OnTick", "OnTickEvenPaused", "OnPlayerUpdate", "OnZombieUpdate", "OnRenderTick", "OnPreUIDraw",
            "OnPostUIDraw", "OnPostRender", "EveryOneMinute", "EveryTenMinutes", "EveryHours", "EveryDays" } },
    adapters = {},
    active = false,
    cur = nil,
    ring = {},
    ringAt = 0,
    lines = {},
    startedAtMs = nil,
    metrics = { frames = 0, spikes = 0, written = 0, capped = 0, activations = 0 },
}
ProjectALife.SpikeTrace = Trace

function Trace.nowMs()
    if type(Trace.adapters.nowMs) == "function" then return Trace.adapters.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Trace.rowOn()
    if type(Trace.adapters.rowOn) == "function" then return Trace.adapters.rowOn() == true end
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(Trace.rowName) == true
end

function Trace.heapKb()
    if type(Trace.adapters.heapKb) == "function" then return Trace.adapters.heapKb() end
    local log = ProjectALife.PerfLog
    if log == nil or type(log.memKb) ~= "function" then return nil end
    return log.memKb()
end

function Trace.bucket()
    return { gap = 0, tick = 0, rtn = 0 }
end

function Trace.flagSlots(on)
    local handlers = ProjectALife.Handlers
    if handlers == nil or type(handlers.events) ~= "table" then return end
    local events = Trace.settings.events
    for index = 1, #events do
        local slot = handlers.events[events[index]]
        if slot ~= nil then
            if on then slot.traced = true else slot.traced = nil end
        end
    end
end

function Trace.switch(flag)
    local on = flag == true and Trace.rowOn()
    if on and not Trace.active then
        Trace.metrics.activations = Trace.metrics.activations + 1
        if Trace.startedAtMs == nil then Trace.startedAtMs = Trace.nowMs() end
    end
    Trace.active = on
    Trace.keep = on and Trace.worstOn()
    Trace.ring, Trace.ringAt = {}, 0
    if on then Trace.cur = Trace.bucket() else Trace.cur = nil end
    Trace.flagSlots(on)
    local runtime = ProjectALife.Runtime
    if type(runtime) == "table" then runtime.traceOn = on end
    return on
end

function Trace.refresh()
    local want = Trace.rowOn()
    if want ~= Trace.active then return Trace.switch(want) end
    if want then
        Trace.flagSlots(true)
        Trace.keep = Trace.worstOn()
    end
    return want
end

function Trace.noteHnd(label, ms)
    local b = Trace.cur
    if b == nil then return end
    local map = b.hnd
    if map == nil then
        map = {}
        b.hnd = map
    end
    map[label] = (map[label] or 0) + (tonumber(ms) or 0)
end

function Trace.noteRt(name, ms)
    local b = Trace.cur
    if b == nil then return end
    local map = b.rt
    if map == nil then
        map = {}
        b.rt = map
    end
    map[name] = (map[name] or 0) + (tonumber(ms) or 0)
    b.rtn = b.rtn + 1
end

function Trace.noteTick(ms)
    local b = Trace.cur
    if b == nil then return end
    b.tick = b.tick + (tonumber(ms) or 0)
end

function Trace.handlerMs(b)
    local sum = 0
    if b.hnd ~= nil then
        for _, ms in pairs(b.hnd) do sum = sum + ms end
    end
    return sum
end

function Trace.rowOrder(a, b)
    if a.ms ~= b.ms then return a.ms > b.ms end
    return a.name < b.name
end

function Trace.topText(b, limit)
    local rows = {}
    local minMs = Trace.settings.minMs
    if b.rt ~= nil then
        for name, ms in pairs(b.rt) do
            if ms >= minMs then rows[#rows + 1] = { name = "rt:" .. tostring(name), ms = ms } end
        end
    end
    if b.hnd ~= nil then
        for name, ms in pairs(b.hnd) do
            if ms >= minMs then rows[#rows + 1] = { name = tostring(name), ms = ms } end
        end
    end
    if #rows == 0 then return "-" end
    table.sort(rows, Trace.rowOrder)
    local parts = {}
    for index = 1, math.min(limit, #rows) do
        parts[#parts + 1] = rows[index].name .. "=" .. tostring(math.floor(rows[index].ms + 0.5))
    end
    if #rows > limit then parts[#parts + 1] = "+" .. tostring(#rows - limit) end
    return table.concat(parts, ",")
end

function Trace.frameText(b, limit)
    local hnd = Trace.handlerMs(b)
    local alife = b.tick + hnd
    return "gap=" .. tostring(math.floor(b.gap + 0.5)) .. " alife=" .. tostring(math.floor(alife + 0.5))
        .. "(tick=" .. tostring(math.floor(b.tick + 0.5)) .. ",hnd=" .. tostring(math.floor(hnd + 0.5)) .. ")"
        .. " rtn=" .. tostring(b.rtn) .. " top=" .. Trace.topText(b, limit), alife
end

function Trace.previous(k)
    local keep = Trace.settings.keepFrames
    if Trace.ringAt == 0 then return nil end
    return Trace.ring[((Trace.ringAt - k) % keep) + 1]
end

function Trace.spike(b, now)
    local m = Trace.metrics
    m.spikes = m.spikes + 1
    local body = nil
    if Trace.keep == true then body = Trace.keepSpike(b, now) end
    if m.written >= Trace.settings.maxLines then
        m.capped = m.capped + 1
        return false
    end
    m.written = m.written + 1
    if body ~= nil then return Trace.say("[ALIFE-BB] spike n=" .. tostring(m.written) .. "/" .. tostring(Trace.settings.maxLines) .. " " .. body) end
    local text, alife = Trace.frameText(b, Trace.settings.topRows)
    local heap = "na"
    local before = Trace.previous(1)
    if b.heap ~= nil and before ~= nil and before.heap ~= nil then
        local mb = math.floor((b.heap - before.heap) / 1024 + 0.5)
        if mb >= 0 then heap = "+" .. tostring(mb) .. "MB" else heap = tostring(mb) .. "MB" end
    end
    local since = math.floor((now - (Trace.startedAtMs or now)) / 1000)
    local parts = { "[ALIFE-BB] spike n=" .. tostring(m.written) .. "/" .. tostring(Trace.settings.maxLines)
        .. " t=+" .. tostring(since) .. "s " .. text .. " other=" .. tostring(math.floor(math.max(0, b.gap - alife) + 0.5))
        .. " heap=" .. heap }
    for k = 1, Trace.settings.keepFrames do
        local prev = Trace.previous(k)
        if prev == nil then break end
        parts[#parts + 1] = "f-" .. tostring(k) .. " " .. (Trace.frameText(prev, Trace.settings.prevRows))
    end
    local line = table.concat(parts, " | ")
    Trace.lines[#Trace.lines + 1] = line
    if type(Trace.adapters.print) == "function" then Trace.adapters.print(line) elseif type(print) == "function" then print(line) end
    return true
end

Trace.kept = { worst = {}, recent = {}, recentAt = 0, seen = 0, engine = 0 }

function Trace.worstOn()
    if type(Trace.adapters.worstOn) == "function" then return Trace.adapters.worstOn() == true end
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perf25_spike_worst") == true
end

function Trace.reuse(b)
    b.gap, b.tick, b.rtn, b.heap = 0, 0, 0, nil
    local map = b.hnd
    if map ~= nil then
        for label in pairs(map) do map[label] = 0 end
    end
    map = b.rt
    if map ~= nil then
        for name in pairs(map) do map[name] = 0 end
    end
    return b
end

function Trace.say(line)
    Trace.lines[#Trace.lines + 1] = line
    if type(Trace.adapters.print) == "function" then Trace.adapters.print(line) elseif type(print) == "function" then print(line) end
    return true
end

function Trace.heapText(b)
    local before = Trace.previous(1)
    if b.heap == nil or before == nil or before.heap == nil then return "na" end
    local mb = math.floor((b.heap - before.heap) / 1024 + 0.5)
    if mb >= 0 then return "+" .. tostring(mb) .. "MB" end
    return tostring(mb) .. "MB"
end

function Trace.keepSpike(b, now)
    local s, kept = Trace.settings, Trace.kept
    local text, alife = Trace.frameText(b, s.topRows)
    local src = "alife"
    kept.seen = kept.seen + 1
    if alife < b.gap * s.engineShare then
        src = "engine"
        kept.engine = kept.engine + 1
    end
    local since = math.floor((now - (Trace.startedAtMs or now)) / 1000)
    local parts = { "t=+" .. tostring(since) .. "s " .. text .. " other=" .. tostring(math.floor(math.max(0, b.gap - alife) + 0.5))
        .. " heap=" .. Trace.heapText(b) .. " src=" .. src }
    for k = 1, s.keepFrames do
        local prev = Trace.previous(k)
        if prev == nil then break end
        parts[#parts + 1] = "f-" .. tostring(k) .. " " .. (Trace.frameText(prev, s.prevRows))
    end
    local body = table.concat(parts, " | ")
    Trace.keepEntry({ n = Trace.metrics.spikes, gap = b.gap, body = body })
    return body
end

function Trace.keepEntry(e)
    local s, kept = Trace.settings, Trace.kept
    local worst = kept.worst
    local c, cap = #worst, s.worstKeep
    if cap >= 1 and (c < cap or e.gap > worst[c].gap) then
        if c >= cap then
            worst[c].w = nil
            worst[c] = nil
            c = c - 1
        end
        local at = c + 1
        while at > 1 and e.gap > worst[at - 1].gap do
            worst[at] = worst[at - 1]
            at = at - 1
        end
        worst[at] = e
        e.w = true
    end
    if s.recentKeep >= 1 then
        kept.recentAt = kept.recentAt % s.recentKeep + 1
        local old = kept.recent[kept.recentAt]
        if old ~= nil then old.r = nil end
        kept.recent[kept.recentAt] = e
        e.r = true
    end
end

function Trace.byTime(a, b)
    return a.n < b.n
end

function Trace.keptList()
    local kept = Trace.kept
    local list = {}
    for index = 1, #kept.worst do list[#list + 1] = kept.worst[index] end
    for index = 1, #kept.recent do
        local e = kept.recent[index]
        if e.w ~= true then list[#list + 1] = e end
    end
    table.sort(list, Trace.byTime)
    return list
end

function Trace.keptLines(add)
    local list = Trace.keptList()
    if #list == 0 then return false end
    local total = tostring(Trace.metrics.spikes)
    for index = 1, #list do
        local e = list[index]
        local why = "recent"
        if e.w == true and e.r == true then
            why = "worst+recent"
        elseif e.w == true then
            why = "worst"
        end
        add("spike", "[ALIFE-BB] spike n=" .. tostring(e.n) .. "/" .. total .. " keep=" .. why .. " " .. e.body)
    end
    return true
end

function Trace.keptText()
    if not Trace.worstOn() then return "" end
    local s, kept = Trace.settings, Trace.kept
    return " kept=" .. tostring(#Trace.keptList()) .. "/" .. tostring(Trace.metrics.spikes)
        .. " worst=" .. tostring(#kept.worst) .. "/" .. tostring(s.worstKeep)
        .. " recent=" .. tostring(#kept.recent) .. "/" .. tostring(s.recentKeep)
        .. " engine=" .. tostring(kept.engine) .. "/" .. tostring(kept.seen)
end

function Trace.frame(now, gap)
    local m = Trace.metrics
    m.frames = m.frames + 1
    if m.frames % Trace.settings.refreshFrames == 0 then Trace.refresh() end
    local b = Trace.cur
    if b == nil then return end
    b.gap = tonumber(gap) or 0
    if Trace.settings.heap == true then b.heap = Trace.heapKb() end
    if b.gap > Trace.settings.gapMs and b.gap <= Trace.settings.pauseMs then Trace.spike(b, now) end
    Trace.ringAt = Trace.ringAt % Trace.settings.keepFrames + 1
    local spent = nil
    if Trace.keep == true then spent = Trace.ring[Trace.ringAt] end
    Trace.ring[Trace.ringAt] = b
    if spent ~= nil and spent ~= b then Trace.cur = Trace.reuse(spent) else Trace.cur = Trace.bucket() end
end

function Trace.summary()
    local m = Trace.metrics
    return "on=" .. tostring(Trace.active) .. " frames=" .. tostring(m.frames) .. " spikes=" .. tostring(m.spikes)
        .. " written=" .. tostring(m.written) .. "/" .. tostring(Trace.settings.maxLines) .. " capped=" .. tostring(m.capped)
        .. " gapMs=" .. tostring(Trace.settings.gapMs) .. Trace.keptText()
end

function Trace.boxLines(add)
    add("spike_trace", Trace.summary())
    if Trace.worstOn() and Trace.keptLines(add) then return end
    for index = 1, #Trace.lines do add("spike", Trace.lines[index]) end
end

return Trace
