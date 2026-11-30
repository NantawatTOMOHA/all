require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeDiagGate"
ProjectALife = ProjectALife or {}

if ProjectALife.RamGuard ~= nil then return ProjectALife.RamGuard end

local Guard = {
    settings = {
        every = 60,
        sweepGapMs = 60000,
        counterGapMs = 60000,
        entryBudget = 1500,
        historySize = 30,
        topRows = 5,
        jumpRatio = 1.2,
        jumpGapMs = 600000,
        floorGapMs = 900,
        dropKb = 262144,
        settleKb = 65536,
        floorKeep = 12,
        floorMinSpanMs = 120000,
    },
    caps = {
        { "DecisionLoop", "idleAlertAtMs", 4096, "ram_cap_uid_cooldowns" },
        { "SquadTactics", "maneuverNext", 4096, "ram_cap_uid_cooldowns" },
        { "Investigation", "lastShoutAtMs", 1024, "ram_cap_uid_cooldowns" },
        { "Talk", "noticeAt", 1024, "ram_cap_uid_cooldowns" },
        { "Companions", "torchAt", 2048, "ram_cap_uid_cooldowns" },
        { "Companions", "hitDeedAt", 2048, "ram_cap_uid_cooldowns" },
        { "Support", "relayLocks", 2048, "ram_cap_uid_cooldowns" },
        { "ModuleStances", "holdoutIntact", 1024, "ram_cap_uid_cooldowns" },
        { "Speech", "recent", 1500, "ram_cap_speech_memory" },
        { "Speech", "heard", 1500, "ram_cap_speech_memory" },
        { "Voice", "recentLines", 1500, "ram_cap_speech_memory" },
        { "Speech", "intelCache", 4000, "ram_cap_text_cache" },
    },
    sizes = {},
    history = {},
    strikes = {},
    pending = {},
    queue = nil,
    cursor = 0,
    lastSweepMs = nil,
    lastCounterMs = nil,
    lastJumpMs = nil,
    lastJumpKb = nil,
    passes = 0,
    metrics = { calls = 0, bodyDropped = 0, capDropped = 0, tablesSeen = 0, samples = 0, peakKb = 0, kb = 0, trendKbMin = 0 },
    floor = { mode = "up", drops = 0, climbKb = 0, lows = {} },
}
ProjectALife.RamGuard = Guard

function Guard.on(row)
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled(row) == true
end

function Guard.nowMs()
    local probe = ProjectALife.Profiler
    if probe ~= nil and type(probe.nowMs) == "function" then return probe.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Guard.stampOf(value)
    if type(value) == "number" then return value end
    if type(value) == "table" then
        return tonumber(value.atMs) or tonumber(value.at) or tonumber(value.untilMs) or tonumber(value.t) or 0
    end
    return 0
end

function Guard.countTo(tbl, limit)
    local n = 0
    for _ in pairs(tbl) do
        n = n + 1
        if n > limit then break end
    end
    return n
end

function Guard.capTable(tbl, cap)
    if Guard.countTo(tbl, cap) <= cap then return 0 end
    local rows = {}
    for key, value in pairs(tbl) do rows[#rows + 1] = { key, Guard.stampOf(value) } end
    table.sort(rows, function(a, b) return a[2] < b[2] end)
    local drop = #rows - math.floor(cap * 0.75)
    for index = 1, drop do tbl[rows[index][1]] = nil end
    return drop
end

function Guard.field(moduleName, field)
    local mod = ProjectALife[moduleName]
    if type(mod) ~= "table" then return nil end
    local tbl = mod[field]
    if type(tbl) ~= "table" then return nil end
    return tbl
end

function Guard.sweepCaps()
    local dropped = 0
    for index = 1, #Guard.caps do
        local spec = Guard.caps[index]
        if Guard.on(spec[4]) then
            local tbl = Guard.field(spec[1], spec[2])
            if tbl ~= nil then
                dropped = dropped + Guard.capTable(tbl, spec[3])
                Guard.sizes[spec[1] .. "." .. spec[2]] = Guard.countTo(tbl, spec[3] * 2)
            end
        end
    end
    Guard.metrics.capDropped = Guard.metrics.capDropped + dropped
    return dropped
end

function Guard.isBody(key)
    local kind = type(key)
    if kind ~= "userdata" and kind ~= "table" then return false end
    return type(key.isDead) == "function" and type(key.getCurrentSquare) == "function"
end

function Guard.isPlayer(key)
    return type(instanceof) == "function" and instanceof(key, "IsoPlayer") == true
end

function Guard.playerGone(player)
    if type(isServer) ~= "function" or not isServer() or type(getOnlinePlayers) ~= "function" then return false end
    local list = getOnlinePlayers()
    if list == nil then return false end
    for index = 0, list:size() - 1 do
        if list:get(index) == player then return false end
    end
    return true
end

function Guard.keyGone(key, live)
    if key.isDead(key) == true then return true end
    if live == nil or live[key] == true then return false end
    if Guard.isPlayer(key) then return Guard.on("perfm_ramguard_player_gone") and Guard.playerGone(key) end
    local fence = ProjectALife.AIFence
    if fence ~= nil and fence.owned ~= nil and fence.owned[key] == true then return false end
    return key.getCurrentSquare(key) == nil
end

Guard.extra = {
    { "NightLight.Loop.props", "NightLight", "Loop", "props" },
    { "NightLight.Loop.registers", "NightLight", "Loop", "registers" },
    { "NightLight.Loop.state", "NightLight", "Loop", "state" },
    { "PerfCombat.queue.waiting", "PerfCombat", "queue", nil, true, nil, "waiting" },
    { "Perception.ignored", "Perception", "ignored", nil, true },
    { "Perception.pickOnly", "Perception", "pickOnly", nil, true },
    { "ProfileHydrator.wardrobe.worn", "ProfileHydrator", "wardrobe", "worn" },
}
Guard.expiry = { { "Combat", "flashProfiles", "untilMs" } }
Guard.stamps = { { "ModuleGunner", "whizzRules", "last", "shooterGapMs" } }
Guard.stampSlackMs = 5000
Guard.eachProbe = { "" }

function Guard.entryTable(entry)
    local tbl = Guard.field(entry[2], entry[3])
    if tbl == nil or entry[4] == nil then return tbl end
    local inner = tbl[entry[4]]
    if type(inner) ~= "table" then return nil end
    return inner
end

function Guard.staleRef(x, live)
    local kind = type(x)
    if kind ~= "userdata" and kind ~= "table" then return false end
    if type(instanceof) == "function" then
        if instanceof(x, "IsoAnimal") then return x:isDead() == true or x:getCurrentSquare() == nil end
        if instanceof(x, "IsoGameCharacter") then return Guard.isBody(x) and Guard.keyGone(x, live) end
        if instanceof(x, "IsoDeadBody") then
            local sq = x:getSquare()
            return sq == nil or sq:getStaticMovingObjects():contains(x) ~= true
        end
        if instanceof(x, "BaseVehicle") then return type(getVehicleById) == "function" and getVehicleById(x:getId()) ~= x end
        if instanceof(x, "IsoMovingObject") then return x:isExistInTheWorld() ~= true end
        if instanceof(x, "IsoGridSquare") then
            local cell = nil
            if type(getCell) == "function" then cell = getCell() end
            return cell ~= nil and cell:getGridSquare(x:getX(), x:getY(), x:getZ()) ~= x
        end
        if instanceof(x, "IsoObject") then return x:getObjectIndex() < 0 end
    end
    return Guard.isBody(x) and Guard.keyGone(x, live)
end

function Guard.sweepEach(entry, tbl, live)
    local spent, dropped = 0, 0
    local probe = Guard.eachProbe
    probe[1] = entry[1]
    for _, value in pairs(tbl) do
        local inner = value
        if entry[7] ~= nil and type(value) == "table" then inner = value[entry[7]] end
        if type(inner) == "table" then
            local used, n = Guard.sweepBodies(probe, live, inner)
            spent, dropped = spent + used + 1, dropped + n
        end
    end
    Guard.sizes[entry[1]] = spent - dropped
    return spent, dropped
end

function Guard.dropWhere(tbl, limit, field)
    local dead = nil
    for key, value in pairs(tbl) do
        local stamp = value
        if field ~= nil then
            stamp = nil
            if type(value) == "table" then stamp = value[field] end
        end
        stamp = tonumber(stamp)
        if stamp ~= nil and stamp <= limit then
            dead = dead or {}
            dead[#dead + 1] = key
        end
    end
    if dead == nil then return 0 end
    for index = 1, #dead do tbl[dead[index]] = nil end
    return #dead
end

function Guard.sweepExpiry()
    local dropped = 0
    for index = 1, #Guard.expiry do
        local spec = Guard.expiry[index]
        local mod = ProjectALife[spec[1]]
        if type(mod) == "table" and type(mod[spec[2]]) == "table" and type(mod.nowMs) == "function" then
            local now = tonumber(mod.nowMs())
            if now ~= nil then dropped = dropped + Guard.dropWhere(mod[spec[2]], now, spec[3]) end
        end
    end
    for index = 1, #Guard.stamps do
        local spec = Guard.stamps[index]
        local mod = ProjectALife[spec[1]]
        local rules = nil
        if type(mod) == "table" then rules = mod[spec[2]] end
        if type(rules) == "table" and type(rules[spec[3]]) == "table" and tonumber(rules[spec[4]]) ~= nil
                and type(getTimestampMs) == "function" then
            local limit = getTimestampMs() - tonumber(rules[spec[4]]) - Guard.stampSlackMs
            dropped = dropped + Guard.dropWhere(rules[spec[3]], limit, nil)
        end
    end
    Guard.metrics.expiryDropped = (Guard.metrics.expiryDropped or 0) + dropped
    return dropped
end

function Guard.discover(only, tail)
    if only == nil then
        local cached = Guard.discoverHit()
        if cached ~= nil then return cached end
    end
    local list = {}
    for name, mod in pairs(only or ProjectALife) do
        if type(name) == "string" and type(mod) == "table" and mod ~= Guard then
            for field, value in pairs(mod) do
                if type(field) == "string" and type(value) == "table" then
                    local meta = getmetatable(value)
                    local mode = type(meta) == "table" and rawget(meta, "__mode") or nil
                    if type(mode) == "string" and string.find(mode, "k", 1, true) ~= nil then
                        list[#list + 1] = { name .. "." .. field, name, field }
                    elseif Guard.p15 == true and type(mode) == "string" and string.find(mode, "v", 1, true) ~= nil then
                        list[#list + 1] = { name .. "." .. field, name, field, nil, nil, true }
                    end
                end
            end
        end
    end
    if Guard.p15 == true and (only == nil or tail == true) then
        for index = 1, #Guard.extra do list[#list + 1] = Guard.extra[index] end
    end
    table.sort(list, function(a, b) return a[1] < b[1] end)
    return list
end

function Guard.sweepBodies(entry, live, direct)
    local tbl = direct
    if tbl == nil and Guard.p15 == true then
        tbl = Guard.entryTable(entry)
        if tbl ~= nil and entry[5] == true then return Guard.sweepEach(entry, tbl, live) end
    elseif tbl == nil then
        tbl = Guard.field(entry[2], entry[3])
    end
    if tbl == nil then return 0, 0 end
    local spent, dead = 0, nil
    local nextPending = Guard.nextPending
    local liveFast = live ~= nil and Guard.on("perf3_ramguard_live")
    local wide = Guard.p15 == true
    for key, value in pairs(tbl) do
        spent = spent + 1
        local gone
        if liveFast and live[key] == true then
            gone = key:isDead() == true
        elseif wide then
            gone = Guard.staleRef(key, live)
        else
            gone = Guard.isBody(key) and Guard.keyGone(key, live)
        end
        if wide and gone ~= true and entry[6] == true then gone = Guard.staleRef(value, live) end
        if gone then
            if Guard.pending[key] == true then
                dead = dead or {}
                dead[#dead + 1] = key
            else
                nextPending[key] = true
            end
        end
    end
    if dead ~= nil then
        for index = 1, #dead do tbl[dead[index]] = nil end
    end
    local n = dead ~= nil and #dead or 0
    Guard.sizes[entry[1]] = spent - n
    return spent, n
end

function Guard.liveSet()
    local fence = ProjectALife.AIFence
    if fence == nil or type(fence.liveBodies) ~= "function" then return nil end
    return fence.liveBodies()
end

function Guard.beginPass()
    Guard.p15 = Guard.on("perf15_weak_tables")
    Guard.queue = Guard.on("ram_cap_body_keys") and Guard.discover() or {}
    Guard.metrics.tablesSeen = #Guard.queue
    Guard.cursor = 0
    Guard.live = Guard.liveSet()
    Guard.nextPending = {}
    Guard.sweepCaps()
    if Guard.p15 == true then Guard.sweepExpiry() end
end

function Guard.endPass()
    Guard.pending, Guard.nextPending, Guard.live, Guard.queue = Guard.nextPending or {}, nil, nil, nil
    Guard.passes = Guard.passes + 1
    Guard.lastSweepMs = Guard.nowMs()
end

function Guard.step(budget)
    if Guard.sliceOn() then return Guard.sliceStep(budget) end
    if Guard.queue == nil then Guard.beginPass() end
    local spent = 0
    while Guard.cursor < #Guard.queue and spent < Guard.settings.entryBudget do
        Guard.cursor = Guard.cursor + 1
        local used, dropped = Guard.sweepBodies(Guard.queue[Guard.cursor], Guard.live)
        spent = spent + used + 1
        Guard.metrics.bodyDropped = Guard.metrics.bodyDropped + dropped
    end
    if Guard.cursor >= #Guard.queue then Guard.endPass() end
    return spent
end

Guard.slice = { budgetMs = 2, clockStepMs = 1, chunk = 32, rankRows = 512, refreshMs = 600000, staleMs = 120000,
    t0 = 0, units = 0, keys = {}, part = {}, held = {}, kn = 0, ki = 0, used = 0, dropped = 0, one = {}, none = {} }
Guard.sliceSolo = { t0 = 0, units = 0 }

function Guard.sliceOn()
    return Guard.on("perf22_ramguard_slice")
end

function Guard.topkOn()
    return Guard.on("perf22_memwatch_topk")
end

function Guard.sliceOver(b)
    if b.units < 1 then return false end
    local s = Guard.slice
    local limit = s.budgetMs - s.clockStepMs
    if limit < 0.5 then limit = 0.5 end
    return Guard.nowMs() - b.t0 >= limit
end

function Guard.sliceMark(now)
    local s = Guard.slice
    s.t0, s.units = now, 0
    if s.tbl ~= nil and s.openAt ~= nil then
        if s.ki ~= s.seen then
            s.seen, s.openAt = s.ki, now
        elseif now < s.openAt or now - s.openAt > s.staleMs then
            Guard.sliceReset()
        end
    end
end

function Guard.sliceReset()
    local s = Guard.slice
    local keys, held, part = s.keys, s.held, s.part
    for index = 1, s.kn do keys[index] = nil end
    for index = 1, #held do
        part[held[index]] = nil
        held[index] = nil
    end
    s.entry, s.tbl, s.kn, s.ki, s.openAt = nil, nil, 0, 0, nil
end

function Guard.topPut(job, key, value)
    local c, keys, vals = job.c, job.keys, job.vals
    if job.limit < 1 then return end
    if c >= job.limit then
        local lv = vals[c]
        if value < lv or (value == lv and key > keys[c]) then return end
        c = c - 1
    end
    local at = c + 1
    while at > 1 do
        local pv = vals[at - 1]
        if value > pv or (value == pv and key < keys[at - 1]) then
            keys[at], vals[at] = keys[at - 1], pv
            at = at - 1
        else
            break
        end
    end
    keys[at], vals[at] = key, value
    job.c = c + 1
end

function Guard.holdersTop()
    local best = {}
    for key, n in pairs(Guard.sizes) do best[key] = n end
    local top = Guard.rankOut
    Guard.rankOut = nil
    local watch = ProjectALife.MemWatch
    if top == nil and watch ~= nil and type(watch.ranked) == "function" and watch.enabled() then
        top = watch.ranked("size", Guard.settings.topRows)
    end
    if top ~= nil then
        for index = 1, #top do
            local key, n = top[index].key, top[index].value
            local have = best[key]
            if have == nil or n > have then best[key] = n end
        end
    end
    local job = { limit = math.floor(tonumber(Guard.settings.topRows) or 0), c = 0, keys = {}, vals = {} }
    for key, n in pairs(best) do Guard.topPut(job, key, n) end
    local out = {}
    for index = 1, job.c do out[index] = { job.keys[index], job.vals[index] } end
    return out
end

function Guard.rankWanted()
    if not (Guard.sliceOn() and Guard.topkOn()) then return false end
    local watch = ProjectALife.MemWatch
    return watch ~= nil and type(watch.rankNew) == "function" and type(watch.enabled) == "function" and watch.enabled() == true
end

function Guard.rankStop()
    local watch = ProjectALife.MemWatch
    if watch ~= nil and Guard.rankJob ~= nil and watch.live == Guard.rankJob then watch.live = nil end
    Guard.rankJob = nil
end

function Guard.rankAhead()
    if not Guard.rankWanted() then
        if Guard.rankJob ~= nil then Guard.rankStop() end
        return false
    end
    local watch = ProjectALife.MemWatch
    local job = Guard.rankJob
    if job == nil or job.stale == true then
        job = watch.rankNew("size", Guard.settings.topRows)
        Guard.rankJob = job
        Guard.metrics.rankJobs = (Guard.metrics.rankJobs or 0) + 1
    end
    local b = Guard.slice
    while not Guard.sliceOver(b) do
        b.units = b.units + 1
        if watch.rankRun(job, b.rankRows) then
            Guard.rankOut = watch.rankOut(job)
            Guard.rankStop()
            return false
        end
        if job.stale == true then break end
    end
    Guard.metrics.rankWaits = (Guard.metrics.rankWaits or 0) + 1
    return true
end

function Guard.rankTick(heavy, now)
    if not heavy then
        Guard.rankStop()
        return false
    end
    Guard.sample(now)
    return Guard.rankJob ~= nil
end

function Guard.byName(a, b)
    return a[1] < b[1]
end

function Guard.discoverHit()
    if not Guard.sliceOn() then return nil end
    local c = Guard.walkCache
    if c == nil or c.p15 ~= (Guard.p15 == true) then return nil end
    local now = Guard.nowMs()
    if now < c.atMs or now - c.atMs >= Guard.slice.refreshMs then return nil end
    return c.list
end

function Guard.walkReady()
    local c = Guard.walkCache
    if c == nil or c.p15 ~= (Guard.on("perf15_weak_tables") == true) then return false end
    local now = Guard.nowMs()
    return now >= c.atMs and now - c.atMs < Guard.slice.refreshMs
end

function Guard.walkRun(b)
    local w = Guard.walk
    if w == nil then
        local names = {}
        for name, mod in pairs(ProjectALife) do
            if type(name) == "string" and type(mod) == "table" and mod ~= Guard then names[#names + 1] = name end
        end
        w = { names = names, i = 0, list = {}, p15 = Guard.on("perf15_weak_tables") == true }
        Guard.walk = w
        b.units = b.units + 1
    end
    Guard.p15 = w.p15
    local one, list = Guard.slice.one, w.list
    if w.last ~= nil then
        one[w.last] = nil
        w.last = nil
    end
    while w.i < #w.names do
        if Guard.sliceOver(b) then return false end
        b.units = b.units + 1
        w.i = w.i + 1
        local name = w.names[w.i]
        local mod = ProjectALife[name]
        if type(mod) == "table" and mod ~= Guard then
            one[name], w.last = mod, name
            local part = Guard.discover(one)
            one[name], w.last = nil, nil
            for index = 1, #part do list[#list + 1] = part[index] end
        end
    end
    local tail = Guard.discover(Guard.slice.none, true)
    for index = 1, #tail do list[#list + 1] = tail[index] end
    table.sort(list, Guard.byName)
    Guard.walkCache = { list = list, atMs = Guard.nowMs(), p15 = w.p15 }
    Guard.walk = nil
    Guard.metrics.walks = (Guard.metrics.walks or 0) + 1
    return true
end

function Guard.stillWeak(entry, tbl)
    if entry[4] ~= nil or entry[5] == true then return true end
    local meta = getmetatable(tbl)
    local mode = type(meta) == "table" and rawget(meta, "__mode") or nil
    if type(mode) ~= "string" then return false end
    if entry[6] == true then return string.find(mode, "v", 1, true) ~= nil end
    return string.find(mode, "k", 1, true) ~= nil
end

function Guard.sliceTable(entry)
    local tbl
    if Guard.p15 == true then
        if entry[5] == true then return nil end
        tbl = Guard.entryTable(entry)
    else
        tbl = Guard.field(entry[2], entry[3])
    end
    if tbl == nil then return nil end
    if not Guard.stillWeak(entry, tbl) then return false end
    return tbl
end

function Guard.sliceOpen(entry, tbl)
    local s = Guard.slice
    local keys, n = s.keys, 0
    for key in pairs(tbl) do
        n = n + 1
        keys[n] = key
    end
    s.entry, s.tbl, s.kn, s.ki, s.used, s.dropped = entry, tbl, n, 0, 0, 0
    s.keep, s.openAt, s.seen = Guard.sizes[entry[1]], Guard.nowMs(), 0
end

function Guard.sliceChunk()
    local s = Guard.slice
    local tbl, keys, part, held = s.tbl, s.keys, s.part, s.held
    if held[1] ~= nil then
        for index = 1, #held do
            part[held[index]] = nil
            held[index] = nil
        end
    end
    local stop = s.ki + s.chunk
    if stop > s.kn then stop = s.kn end
    local c = 0
    for index = s.ki + 1, stop do
        local key = keys[index]
        local value = tbl[key]
        if value ~= nil then
            part[key] = value
            c = c + 1
            held[c] = key
        end
    end
    s.ki = stop
    if c > 0 then
        local used, n = Guard.sweepBodies(s.entry, Guard.live, part)
        s.used, s.dropped = s.used + used, s.dropped + n
        for index = 1, c do
            local key = held[index]
            if part[key] == nil then tbl[key] = nil else part[key] = nil end
            held[index] = nil
        end
        Guard.sizes[s.entry[1]] = s.keep
    end
    return s.ki >= s.kn
end

function Guard.sliceClose()
    local s = Guard.slice
    Guard.sizes[s.entry[1]] = s.used - s.dropped
    local keys = s.keys
    for index = 1, s.kn do keys[index] = nil end
    s.entry, s.tbl, s.kn, s.ki, s.openAt = nil, nil, 0, 0, nil
end

function Guard.sliceStep(budget)
    local b = budget
    if b == nil then
        b = Guard.sliceSolo
        b.t0, b.units = Guard.nowMs(), 0
    end
    local s = Guard.slice
    if Guard.queue == nil then
        if s.tbl ~= nil then Guard.sliceReset() end
        if s.dueAt == nil then s.dueAt = Guard.nowMs() end
        if Guard.sliceOver(b) then return 0 end
        if Guard.on("ram_cap_body_keys") and not Guard.walkReady() and not Guard.walkRun(b) then return 0 end
        if Guard.sliceOver(b) then return 0 end
        Guard.beginPass()
        b.units = b.units + 1
    end
    local spent = 0
    while true do
        if s.tbl == nil then
            if Guard.cursor >= #Guard.queue then
                Guard.endPass()
                if s.dueAt ~= nil and s.dueAt <= Guard.lastSweepMs then Guard.lastSweepMs = s.dueAt end
                s.dueAt = nil
                return spent
            end
            if spent >= Guard.settings.entryBudget or Guard.sliceOver(b) then return spent end
            b.units = b.units + 1
            local entry = Guard.queue[Guard.cursor + 1]
            local tbl = Guard.sliceTable(entry)
            if tbl == nil then
                Guard.cursor = Guard.cursor + 1
                local used, dropped = Guard.sweepBodies(entry, Guard.live)
                spent = spent + used + 1
                Guard.metrics.bodyDropped = Guard.metrics.bodyDropped + dropped
            elseif tbl == false then
                Guard.cursor = Guard.cursor + 1
                spent = spent + 1
            else
                Guard.sliceOpen(entry, tbl)
            end
        else
            if Guard.sliceOver(b) then return spent end
            b.units = b.units + 1
            if Guard.sliceChunk() then
                Guard.cursor = Guard.cursor + 1
                spent = spent + s.used + 1
                Guard.metrics.bodyDropped = Guard.metrics.bodyDropped + s.dropped
                Guard.sliceClose()
            end
        end
    end
end

function Guard.heapKb()
    if type(collectgarbage) ~= "function" then return nil end
    if Guard.heapBroken == true then return nil end
    local ok, kb = pcall(collectgarbage, "count")
    if not ok then
        Guard.heapBroken = true
        return nil
    end
    if type(kb) ~= "number" then return nil end
    return kb
end

function Guard.holders()
    if Guard.topkOn() then return Guard.holdersTop() end
    local rows = {}
    for key, n in pairs(Guard.sizes) do rows[#rows + 1] = { key, n } end
    local watch = ProjectALife.MemWatch
    if watch ~= nil and type(watch.ranked) == "function" and watch.enabled() then
        local top = watch.ranked("size", Guard.settings.topRows)
        for index = 1, #top do rows[#rows + 1] = { top[index].key, top[index].value } end
    end
    table.sort(rows, function(a, b)
        if a[2] ~= b[2] then return a[2] > b[2] end
        return a[1] < b[1]
    end)
    local out, seen = {}, {}
    for index = 1, #rows do
        if #out >= Guard.settings.topRows then break end
        if not seen[rows[index][1]] then
            seen[rows[index][1]] = true
            out[#out + 1] = rows[index]
        end
    end
    return out
end

function Guard.floorTick(now)
    if not Guard.on("perfg_ram_floor") then return end
    local gap = Guard.settings.floorGapMs
    if Guard.lastFloorMs ~= nil and now >= Guard.lastFloorMs and now - Guard.lastFloorMs < gap then return end
    local kb = Guard.heapKb()
    if kb == nil then return end
    Guard.lastFloorMs = now
    local f, set = Guard.floor, Guard.settings
    local prev = f.prevKb
    f.prevKb = kb
    if f.startMs == nil then
        f.startMs, f.hi = now, kb
        return
    end
    if prev ~= nil and kb > prev then f.climbKb = f.climbKb + (kb - prev) end
    f.lastMs = now
    if f.mode == "up" then
        if kb > f.hi then
            f.hi = kb
        elseif f.hi - kb >= set.dropKb then
            f.mode, f.lo = "down", kb
            f.drops = f.drops + 1
        end
    else
        if kb < f.lo then
            f.lo = kb
        elseif kb - f.lo >= set.settleKb then
            local lows = f.lows
            if now - f.startMs >= 300000 or not Guard.on("perfm_floor_verdict_settle") then lows[#lows + 1] = { now, f.lo } end
            while #lows > set.floorKeep do table.remove(lows, 1) end
            f.mode, f.hi, f.lo = "up", kb, nil
        end
    end
end

function Guard.floorSlopeKbMin()
    local lows = Guard.floor.lows
    local n = #lows
    if n < (Guard.on("perfm_floor_verdict_settle") and 6 or 3) then return nil end
    local span = lows[n][1] - lows[1][1]
    if span < Guard.settings.floorMinSpanMs then return nil end
    local sx, sy, sxx, sxy = 0, 0, 0, 0
    for index = 1, n do
        local x, y = (lows[index][1] - lows[1][1]) / 60000, lows[index][2]
        sx, sy, sxx, sxy = sx + x, sy + y, sxx + x * x, sxy + x * y
    end
    local den = n * sxx - sx * sx
    if den <= 0 then return nil end
    return (n * sxy - sx * sy) / den
end

function Guard.floorText()
    if not Guard.on("perfg_ram_floor") then return "" end
    local f = Guard.floor
    local last = f.lows[#f.lows]
    local text = string.format(" floorMb=%s floorSlopeMbMin=%s gcs=%d", last ~= nil and string.format("%.0f", last[2] / 1024) or "na",
        Guard.floorSlopeKbMin() ~= nil and string.format("%.1f", Guard.floorSlopeKbMin() / 1024) or "na", f.drops)
    if f.startMs ~= nil and f.lastMs ~= nil and f.lastMs > f.startMs then
        text = text .. string.format(" allocMbS=%.1f", f.climbKb / 1024 / ((f.lastMs - f.startMs) / 1000))
    end
    return text
end

function Guard.sample(now)
    if Guard.rankAhead() then return nil end
    local kb = Guard.heapKb()
    if kb == nil then return nil end
    local list, size = Guard.history, Guard.settings.historySize
    list[#list + 1] = { now, kb }
    while #list > size do table.remove(list, 1) end
    local m = Guard.metrics
    m.samples, m.kb = m.samples + 1, kb
    if kb > m.peakKb then m.peakKb = kb end
    local first = list[1]
    if #list > 1 and now > first[1] then m.trendKbMin = (kb - first[2]) / ((now - first[1]) / 60000) end
    local top = Guard.holders()
    local parts = {}
    for index = 1, #top do parts[#parts + 1] = top[index][1] .. ":" .. top[index][2] end
    m.top = table.concat(parts, ",")
    local runtime = ProjectALife.Runtime
    if type(runtime) == "table" and type(runtime.metrics) == "table" then
        runtime.metrics.ram = { kb = kb, peakKb = m.peakKb, trendKbMin = m.trendKbMin, top = m.top }
    end
    local plus = ProjectALife.BlackBoxPlus
    if plus ~= nil and type(plus.record) == "function" and Guard.lastJumpKb ~= nil
        and kb > Guard.lastJumpKb * Guard.settings.jumpRatio
        and (Guard.lastJumpMs == nil or now - Guard.lastJumpMs >= Guard.settings.jumpGapMs) then
        plus.record(now, string.format("heap-jump %.0f->%.0f MB", Guard.lastJumpKb / 1024, kb / 1024))
        Guard.lastJumpMs = now
    end
    if Guard.lastJumpKb == nil or Guard.lastJumpMs == nil or now - Guard.lastJumpMs >= Guard.settings.jumpGapMs then
        Guard.lastJumpKb = kb
    end
    return kb
end

function Guard.line(marker)
    local m = Guard.metrics
    return (marker or "[ALIFE-BB]") .. string.format(" ram heapMb=%.0f peakMb=%.0f trendMbMin=%.1f samples=%d bodyDropped=%d capDropped=%d tables=%d%s top=%s",
        m.kb / 1024, m.peakKb / 1024, m.trendKbMin / 1024, m.samples, m.bodyDropped, m.capDropped, m.tablesSeen, Guard.floorText(), tostring(m.top or ""))
end

function Guard.runtimeText()
    local m = Guard.metrics
    if m.samples == 0 then return nil end
    return string.format("ramMb=%.0f ramPeakMb=%.0f", m.kb / 1024, m.peakKb / 1024)
end

function Guard.tick()
    local m = Guard.metrics
    m.calls = m.calls + 1
    local now = Guard.nowMs()
    Guard.sliceMark(now)
    local heavy = Guard.on("ram_counter") and (ProjectALife.DiagGate == nil or ProjectALife.DiagGate.on() == true)
    if heavy then Guard.floorTick(now) end
    if Guard.rankJob ~= nil and Guard.rankTick(heavy, now) then return end
    if heavy and (Guard.lastCounterMs == nil or now - Guard.lastCounterMs >= Guard.settings.counterGapMs) then
        Guard.lastCounterMs = now
        Guard.sample(now)
    end
    if Guard.rankJob ~= nil then return end
    if not (Guard.on("ram_cap_body_keys") or Guard.on("ram_cap_uid_cooldowns")
        or Guard.on("ram_cap_speech_memory") or Guard.on("ram_cap_text_cache")) then
        return
    end
    if Guard.queue ~= nil or Guard.lastSweepMs == nil or now - Guard.lastSweepMs >= Guard.settings.sweepGapMs then
        Guard.step(Guard.slice)
    end
end

ProjectALife.Handlers.add("OnTick", "ALifeRamGuard", Guard.tick, { every = Guard.settings.every })

return Guard
