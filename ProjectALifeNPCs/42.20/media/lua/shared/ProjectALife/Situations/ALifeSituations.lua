require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Situations/ALifeSituationsData"

ProjectALife = ProjectALife or {}

if ProjectALife.Situations ~= nil then return ProjectALife.Situations end

local Data = ProjectALife.SituationsData
local S = { byId = {}, order = {}, metrics = {}, kinds = { encircled = true, defended = true, checkpoint = true, breakdown = true, hostage = true, camp = true } }
ProjectALife.Situations = S

function S.resetMetrics()
    S.metrics = { rolls = 0, spawned = 0, adminSpawned = 0, reacted = 0, asked = 0, broken = 0, expired = 0, ringMade = 0, ringDropped = 0,
        paid = 0, hostile = 0, ignored = 0, passed = 0, released = 0, beats = 0, missionHooks = 0, stamped = 0, refused = {}, outcomes = {} }
end
S.resetMetrics()

function S.enabled(name)
    local experiments = ProjectALife.Experiments
    if experiments == nil or type(experiments.enabled) ~= "function" then return false end
    return experiments.enabled(name or "factionscript_situations") == true
end

function S.refuse(reason)
    reason = tostring(reason or "unknown")
    S.metrics.refused[reason] = (S.metrics.refused[reason] or 0) + 1
    return reason
end

function S.hash(text)
    local value = 0
    text = tostring(text or "")
    for index = 1, #text do value = (value * 31 + string.byte(text, index)) % 2147483647 end
    return value
end

function S.clamp(value, low, high)
    value = tonumber(value) or low
    if value < low then return low end
    if value > high then return high end
    return value
end

local function text(value, limit)
    return type(value) == "string" and value ~= "" and #value <= limit and string.sub(value, -1) ~= "."
        and string.find(value, "\226\128\148", 1, true) == nil and string.find(value, "\226\128\147", 1, true) == nil
end

local function itemList(list)
    if type(list) ~= "table" or #list == 0 then return false end
    for _, pair in ipairs(list) do
        if type(pair) ~= "table" or type(pair[1]) ~= "string" or string.sub(pair[1], 1, 5) ~= "Base." or (tonumber(pair[2]) or 0) < 1 then return false end
    end
    return true
end

function S.validate(def)
    if type(def) ~= "table" then return false, "not_a_table" end
    if type(def.id) ~= "string" or def.id == "" then return false, "bad_id" end
    if not text(def.label, 40) then return false, "bad_label" end
    if type(def.factionId) ~= "string" or string.sub(def.factionId, 1, 6) ~= "alife_" then return false, "bad_faction" end
    if S.kinds[def.kind] ~= true then return false, "bad_kind" end
    if type(def.base) ~= "table" or type(def.base.encounter) ~= "string" then return false, "bad_base" end
    if type(def.spawn) ~= "table" or (tonumber(def.spawn.weight) or 0) <= 0 then return false, "bad_spawn" end
    local hours = def.spawn.hours
    if type(hours) ~= "table" or tonumber(hours[1]) == nil or tonumber(hours[2]) == nil then return false, "bad_hours" end
    if def.spawn.weather ~= "any" and def.spawn.weather ~= "rain" and def.spawn.weather ~= "clear" then return false, "bad_weather" end
    local crew = def.crew
    if type(crew) ~= "table" or type(crew.count) ~= "table" then return false, "bad_crew" end
    local low, high = tonumber(crew.count[1]), tonumber(crew.count[2])
    if low == nil or high == nil or low < Data.n.crewMin or high > Data.n.crewMax or low > high then return false, "bad_crew_count" end
    if type(def.entry) ~= "table" or Data.reactions[def.entry.reaction] == nil then return false, "bad_reaction" end
    if (tonumber(def.entry.radius) or 0) < 6 then return false, "bad_radius" end
    if type(def.routine) ~= "table" or type(def.routine.beats) ~= "table" or #def.routine.beats == 0 then return false, "bad_routine" end
    for _, beat in ipairs(def.routine.beats) do
        if Data.routineBeats[beat] == nil then return false, "bad_beat:" .. tostring(beat) end
    end
    if type(def.rows) ~= "table" or #def.rows == 0 or #def.rows > Data.limits.rowsMax then return false, "bad_rows" end
    if type(def.lines) ~= "table" or type(def.lines.enter) ~= "table" or #def.lines.enter == 0 then return false, "no_enter_lines" end
    local needsRing = false
    local seen = {}
    for _, row in ipairs(def.rows) do
        if type(row.key) ~= "string" or seen[row.key] then return false, "bad_row_key" end
        seen[row.key] = true
        if not text(row.text, Data.limits.optionMax) then return false, "bad_row_text:" .. row.key end
        if not text(row.impact, Data.limits.impactMax) then return false, "bad_row_impact:" .. row.key end
        if row.risk ~= nil and not text(row.risk, Data.limits.impactMax) then return false, "bad_row_risk:" .. row.key end
        if Data.effects[row.effect] ~= true then return false, "bad_effect:" .. row.key end
        if row.effect == "give" and (type(row.want) ~= "table" or type(row.want[1]) ~= "string") then return false, "give_without_want:" .. row.key end
        if (row.effect == "payout" or row.effect == "take") and not itemList(row.items) then return false, "no_items:" .. row.key end
        if row.effect == "payout" then needsRing = true end
        if row.effect == "help" then needsRing = true end
        if type(def.lines[row.key]) ~= "table" or #def.lines[row.key] == 0 then return false, "no_lines:" .. row.key end
        if row.need ~= nil and (row.need.kind ~= "rep" or tonumber(row.need.min) == nil) then return false, "bad_need:" .. row.key end
    end
    if needsRing and (type(def.help) ~= "table" or (def.help.kind ~= "ring" and def.help.kind ~= "timer")) then return false, "help_without_rule" end
    if def.help ~= nil and def.help.kind == "ring" and (type(def.spawn.ring) ~= "table") then return false, "ring_without_spawn" end
    if def.help ~= nil and def.help.kind == "timer" and (tonumber(def.help.hours) or 0) <= 0 then return false, "bad_timer" end
    for key, list in pairs(def.lines) do
        if type(list) ~= "table" then return false, "bad_line_set:" .. tostring(key) end
        for _, line in ipairs(list) do
            if not text(line, Data.limits.lineMax) then return false, "bad_line:" .. tostring(key) end
        end
    end
    return true, nil
end

function S.register(def)
    local ok, why = S.validate(def)
    if not ok then return false, why end
    if S.byId[def.id] == nil then S.order[#S.order + 1] = def end
    if S.byId[def.id] ~= nil then
        for index, old in ipairs(S.order) do
            if old.id == def.id then S.order[index] = def end
        end
    end
    S.byId[def.id] = def
    return true, nil
end

function S.load()
    S.byId, S.order = {}, {}
    local bad = {}
    for _, def in ipairs(Data.situations) do
        local ok, why = S.register(def)
        if not ok then bad[#bad + 1] = tostring(def.id) .. ":" .. tostring(why) end
    end
    S.badDefs = bad
    return #S.order, bad
end
S.load()

function S.get(id)
    return S.byId[id]
end

function S.normalize(state)
    state = type(state) == "table" and state or {}
    state.v = 1
    state.done = type(state.done) == "table" and state.done or {}
    state.last = type(state.last) == "table" and state.last or {}
    state.active = type(state.active) == "table" and state.active or {}
    state.seq = math.floor(tonumber(state.seq) or 0)
    state.nextRollH = tonumber(state.nextRollH) or 0
    return state
end

function S.inside(hour, low, high)
    hour = tonumber(hour)
    if hour == nil then return true end
    if low <= high then return hour >= low and hour < high end
    return hour >= low or hour < high
end

function S.eligible(def, facts, state)
    if type(def) ~= "table" or type(facts) ~= "table" then return false, "none" end
    if not S.enabled("factionscript_situations") then return false, "off" end
    state = S.normalize(state)
    if def.oncePerSave == true and state.done[def.id] == true then return false, "once" end
    local last = tonumber(state.last[def.id])
    local gap = tonumber(def.cooldownHours) or Data.n.cooldownHours
    if last ~= nil and (tonumber(facts.hours) or 0) - last < gap then return false, "cooldown" end
    local day = tonumber(facts.day) or 0
    if day < (tonumber(def.spawn.fromDay) or 0) then return false, "early" end
    if def.spawn.lastDay ~= nil and day > tonumber(def.spawn.lastDay) then return false, "late" end
    if not S.inside(facts.hour, def.spawn.hours[1], def.spawn.hours[2]) then return false, "hour" end
    if def.spawn.weather == "rain" and facts.raining ~= true then return false, "weather" end
    if def.spawn.weather == "clear" and facts.raining == true then return false, "weather" end
    if (tonumber(facts.active) or 0) >= Data.n.maxActive then return false, "active_cap" end
    if type(facts.activeIds) == "table" and facts.activeIds[def.id] == true then return false, "active_same" end
    return true, nil
end

function S.pick(facts, state, draw)
    local open, total = {}, 0
    for _, def in ipairs(S.order) do
        local ok, why = S.eligible(def, facts, state)
        if ok then
            open[#open + 1] = def
            total = total + def.spawn.weight
        else
            S.refuse("pick_" .. tostring(why))
        end
    end
    if #open == 0 then return nil, "none_eligible" end
    local point = S.clamp(draw, 0, 0.999999) * total
    for _, def in ipairs(open) do
        point = point - def.spawn.weight
        if point < 0 then return def, nil end
    end
    return open[#open], nil
end

function S.countIn(range, draw)
    local low, high = math.floor(tonumber(range[1]) or 1), math.floor(tonumber(range[2]) or 1)
    if high < low then high = low end
    return low + math.floor(S.clamp(draw, 0, 0.999999) * (high - low + 1))
end

function S.ringCount(def, draw, room)
    local ring = def.spawn.ring
    if type(ring) ~= "table" then return 0 end
    local count = S.countIn({ ring.min, ring.max }, draw)
    count = math.min(count, Data.n.ringHardCap)
    if room ~= nil then count = math.min(count, math.max(0, math.floor(room))) end
    return count
end

function S.ringPoints(cx, cy, count, low, high, seed)
    local points = {}
    if count < 1 then return points end
    local step = (2 * math.pi) / count
    local state = (S.hash(seed) % 2147483646) + 1
    for index = 1, count do
        state = (state * 48271) % 2147483647
        local jitter = (state / 2147483647 - 0.5) * 0.6 * step
        state = (state * 48271) % 2147483647
        local reach = low + (high - low) * (state / 2147483647)
        local angle = (index - 1) * step + jitter
        points[#points + 1] = { x = math.floor(cx + math.cos(angle) * reach), y = math.floor(cy + math.sin(angle) * reach) }
    end
    return points
end

function S.ringBroken(alive, total)
    total = tonumber(total) or 0
    if total <= 0 then return true end
    return (tonumber(alive) or 0) <= math.floor(total * Data.n.ringBrokenShare)
end

function S.newInstance(def, id, point, hours, extra)
    local inst = { id = id, sit = def.id, x = point.x, y = point.y, z = point.z or 0, bornH = tonumber(hours) or 0, phase = "set",
        uids = {}, flags = {}, ringTotal = 0, nextBeatMs = 0, farTicks = 0, beat = 0, reacted = false }
    for key, value in pairs(extra or {}) do inst[key] = value end
    return inst
end

function S.flagsOf(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    local block = memory ~= nil and memory.situation or nil
    if type(block) ~= "table" or type(block.sit) ~= "string" then return nil end
    return block
end

function S.rowOpen(def, row, flags)
    if type(def) ~= "table" or type(row) ~= "table" then return false end
    flags = type(flags) == "table" and flags or {}
    if flags.hostile == true then return false end
    if flags.ended == true then return row.effect == "info" end
    if row.effect == "info" then return flags.ignored ~= true or row.key == "ASK" end
    if flags.resolved == true or flags.ignored == true then return false end
    if row.when == "broken" then return flags.broken == true and flags.paid ~= true end
    if row.effect == "help" then return flags.broken ~= true end
    return true
end

function S.rowFor(def, key)
    for _, row in ipairs(def.rows) do
        if row.key == key then return row end
    end
    return nil
end

function S.rowId(def, row)
    return "FSC_" .. string.upper(def.id) .. "_" .. row.key
end

function S.parseRowId(id)
    if type(id) ~= "string" or string.sub(id, 1, 4) ~= "FSC_" then return nil, nil end
    for _, def in ipairs(S.order) do
        local head = "FSC_" .. string.upper(def.id) .. "_"
        if string.sub(id, 1, #head) == head then
            local row = S.rowFor(def, string.sub(id, #head + 1))
            if row ~= nil then return def, row end
        end
    end
    return nil, nil
end

function S.pool(def, flags, asked, repLevel, limit)
    limit = limit or Data.limits.visible
    asked = asked or {}
    local rows = {}
    for _, row in ipairs(def.rows) do rows[#rows + 1] = row end
    table.sort(rows, function(a, b)
        if (a.priority or 50) ~= (b.priority or 50) then return (a.priority or 50) < (b.priority or 50) end
        return a.key < b.key
    end)
    local visible, hint = {}, nil
    for _, row in ipairs(rows) do
        if S.rowOpen(def, row, flags) and asked[S.rowId(def, row)] ~= true then
            local met = row.need == nil or (row.need.kind == "rep" and (tonumber(repLevel) or 0) >= row.need.min)
            if met then
                if #visible < limit then visible[#visible + 1] = S.rowId(def, row) end
            elseif hint == nil then
                hint = S.rowId(def, row)
            end
        end
    end
    return visible, hint
end

function S.plan(def, row, flags, ctx)
    ctx = type(ctx) == "table" and ctx or {}
    flags = type(flags) == "table" and flags or {}
    local plan = { ok = true, key = row.key, effect = row.effect, rep = tonumber(row.rep), set = {}, mission = row.mission }
    if not S.rowOpen(def, row, flags) then
        plan.ok, plan.reason, plan.key = false, "closed", row.key
        if row.effect == "payout" then plan.key = row.key .. ".none" end
        plan.rep = nil
        return plan
    end
    local effect = row.effect
    if effect == "info" then
        return plan
    elseif effect == "help" then
        if flags.helping == true then
            plan.key, plan.rep = row.key .. ".again", nil
            return plan
        end
        plan.set.helping, plan.set.helpH, plan.stance = true, tonumber(ctx.hours) or 0, "defend"
        plan.rep = nil
        return plan
    elseif effect == "payout" then
        if flags.broken ~= true then
            plan.ok, plan.reason, plan.key, plan.rep = false, "not_broken", row.key .. ".none", nil
            return plan
        end
        plan.items, plan.deed, plan.set.paid = row.items, row.deed, true
        return plan
    elseif effect == "give" then
        local have = type(ctx.have) == "function" and tonumber(ctx.have(row.want[1])) or 0
        if have < (tonumber(row.want[2]) or 1) then
            plan.ok, plan.reason, plan.key, plan.rep = false, "missing", row.key .. ".none", nil
            return plan
        end
        plan.take = { row.want[1], tonumber(row.want[2]) or 1 }
        plan.items, plan.deed, plan.set.paid = row.items, row.deed, true
        if row.releases == true then
            plan.release, plan.set.released, plan.set.resolved = true, true, true
        end
        return plan
    elseif effect == "take" then
        plan.items, plan.hostile = row.items, true
        plan.set.hostile, plan.set.resolved = true, true
        return plan
    elseif effect == "fight" then
        plan.hostile = true
        plan.set.hostile, plan.set.resolved = true, true
        return plan
    elseif effect == "leave" then
        plan.set.ignored, plan.set.resolved = true, true
        return plan
    elseif effect == "pass" then
        plan.set.passed, plan.set.resolved = true, true
        return plan
    end
    plan.ok, plan.reason = false, "no_effect"
    return plan
end

function S.lineRecords(def, key)
    local list = def.lines[key]
    if type(list) ~= "table" then
        local base = string.match(tostring(key), "^(.-)%.")
        list = base ~= nil and def.lines[base] or nil
    end
    if type(list) ~= "table" then return nil end
    local records = {}
    for index = 1, #list do records[index] = { t = list[index], w = 1 } end
    return records
end

function S.step(def, inst, facts)
    local events = {}
    if type(def) ~= "table" or type(inst) ~= "table" or inst.phase == "ended" then return events end
    local n = Data.n
    local radius = tonumber(def.entry.radius) or 18
    local distance = tonumber(facts.distance)
    local now = tonumber(facts.nowMs) or 0
    local hours = tonumber(facts.hours) or 0
    if inst.phase == "set" and distance ~= nil and distance <= radius and inst.reacted ~= true then
        inst.phase, inst.reacted, inst.farTicks = "entered", true, 0
        events[#events + 1] = "react"
    elseif inst.phase == "entered" then
        if distance == nil or distance > radius + n.entryExitPad then
            inst.farTicks = inst.farTicks + 1
            if inst.farTicks >= n.forgetTicks then inst.phase, inst.farTicks = "set", 0 end
        else
            inst.farTicks = 0
        end
    end
    local flags = inst.flags
    if flags.helping == true and flags.broken ~= true and def.help ~= nil then
        local done = false
        if def.help.kind == "ring" and facts.ringAlive ~= nil then done = S.ringBroken(facts.ringAlive, inst.ringTotal) end
        if def.help.kind == "timer" then done = hours - (tonumber(flags.helpH) or hours) >= (tonumber(def.help.hours) or 1) end
        if done then
            flags.broken = true
            events[#events + 1] = "broken"
        end
    end
    if hours - inst.bornH >= n.endHours or (inst.phase == "set" and inst.reacted ~= true and hours - inst.bornH >= n.expireHours) then
        inst.phase = "ended"
        events[#events + 1] = "expire"
        return events
    end
    if distance ~= nil and distance <= n.routineRadius and now >= (tonumber(inst.nextBeatMs) or 0) and flags.hostile ~= true then
        inst.nextBeatMs = now + n.beatMs
        events[#events + 1] = "routine"
    end
    return events
end

function S.beatFor(def, inst, slot)
    local beats = def.routine.beats
    local index = ((tonumber(inst.beat) or 0) + (tonumber(slot) or 0)) % #beats + 1
    return beats[index]
end

function S.noteDone(state, def, hours)
    state.last[def.id] = tonumber(hours) or 0
    if def.oncePerSave == true then state.done[def.id] = true end
end

function S.prune(state)
    local ids, count = {}, 0
    for id in pairs(state.active) do ids[#ids + 1] = id; count = count + 1 end
    if count <= Data.n.stateKeep then return 0 end
    table.sort(ids)
    local dropped = 0
    for index = 1, count - Data.n.stateKeep do
        state.active[ids[index]] = nil
        dropped = dropped + 1
    end
    return dropped
end

function S.activeCount(state)
    local count = 0
    local ids = {}
    for _, inst in pairs(state.active) do
        if type(inst) == "table" and inst.phase ~= "ended" then
            count = count + 1
            ids[inst.sit] = true
        end
    end
    return count, ids
end

function S.qaLine(extra)
    local m = S.metrics
    local refused = {}
    for reason, count in pairs(m.refused) do refused[#refused + 1] = reason .. "=" .. tostring(count) end
    table.sort(refused)
    local outcomes = {}
    for effect, count in pairs(m.outcomes) do outcomes[#outcomes + 1] = effect .. "=" .. tostring(count) end
    table.sort(outcomes)
    return "[ALIFE-QA] Situations: defs=" .. tostring(#S.order) .. " rolls=" .. tostring(m.rolls) .. " spawned=" .. tostring(m.spawned)
        .. " admin=" .. tostring(m.adminSpawned) .. " stamped=" .. tostring(m.stamped) .. " reacted=" .. tostring(m.reacted)
        .. " asked=" .. tostring(m.asked) .. " broken=" .. tostring(m.broken) .. " expired=" .. tostring(m.expired)
        .. " ringMade=" .. tostring(m.ringMade) .. " ringDropped=" .. tostring(m.ringDropped) .. " paid=" .. tostring(m.paid)
        .. " hostile=" .. tostring(m.hostile) .. " ignored=" .. tostring(m.ignored) .. " passed=" .. tostring(m.passed)
        .. " released=" .. tostring(m.released) .. " beats=" .. tostring(m.beats)
        .. " outcomes{" .. table.concat(outcomes, ",") .. "} refused{" .. table.concat(refused, ",") .. "}"
        .. (extra ~= nil and (" " .. tostring(extra)) or "")
end

return S
