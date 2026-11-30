require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Visitors/ALifeVisitorSchema"
require "ProjectALife/Visitors/ALifeVisitorInstance"
require "ProjectALife/Visitors/ALifeVisitorLedger"
require "ProjectALife/Companions/ALifeCompanions"

ProjectALife = ProjectALife or {}

local Instance = ProjectALife.VisitorInstance
local Ledger = ProjectALife.VisitorLedger

local Join = {
    qid = "VQ_JOIN_CREW",
    cap = 5,
    storeMax = 400,
    metrics = { offered = 0, joined = 0, capped = 0, refused = 0, detached = 0, detachFailed = 0, excluded = 0 },
}
ProjectALife.VisitorJoin = Join

Join.question = { id = "VQ_JOIN_CREW", tab = "talk", kind = "join", visibility = "open", labels = { "Stay and join me" } }

Join.lines = {
    accept = {
        { "Yeah, alright", "Nobody out there is waiting for me anyway", "Lead the way" },
        { "You know what, yes", "I'm sick of doing this alone", "Where to first" },
        { "Fine by me", "Beats sleeping in a ditch", "Just don't leave me behind" },
        { "Yeah, count me in", "I'll watch your back, you watch mine" },
        { "Alright, I'm in", "Show me where you need me" },
    },
    cap = {
        { "I would, but you already have a crew" },
        { "You've got a whole crew already", "I'd only be in the way" },
        { "I'd love to, but there's no room left in your crew" },
    },
    far = {
        { "Come closer first", "I can't hear you from over there" },
        { "Say that again, a bit closer" },
    },
    no = {
        { "Not right now, sorry" },
        { "Give me a minute, then ask me again" },
    },
}

function Join.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name or "visitcomp_join") == true
end

function Join.roll(count)
    if type(ZombRand) == "function" then return ZombRand(count) + 1 end
    return 1
end

function Join.pool(kind)
    local pool = Join.lines[kind] or Join.lines.no
    return pool[Join.roll(#pool)] or pool[1]
end

function Join.say(kind)
    local lines = Join.pool(kind)
    local beats = {}
    for position = 2, #lines do beats[#beats + 1] = { afterMs = (position - 1) * 1900, t = lines[position] } end
    return lines[1], beats
end

function Join.companions()
    local companions = ProjectALife.Companions
    if companions == nil or type(companions.recruit) ~= "function" then return nil end
    return companions
end

function Join.recordOf(uid)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(uid) ~= "string" then return nil end
    if type(registry.peek) == "function" then return registry.peek(uid) end
    if type(registry.read) == "function" then return registry.read(uid) end
    return nil
end

function Join.owner(record)
    local memory = type(record) == "table" and record.memory or nil
    local entry = type(memory) == "table" and memory.companion or nil
    if type(entry) == "table" and type(entry.owner) == "string" and entry.owner ~= "" then return entry.owner end
    return nil
end

function Join.kept(record)
    return Join.owner(record) ~= nil
end

function Join.count(key)
    local companions = Join.companions()
    if companions == nil or key == nil then return 0 end
    local total = 0
    for _, uid in ipairs(companions.roster(key)) do
        local record = Join.recordOf(uid)
        if type(record) == "table" and type(record.memory) == "table" and record.memory.visitorCrew == true then total = total + 1 end
    end
    return total
end

function Join.full(key)
    if not Join.on("visitcomp_cap") then return false end
    return Join.count(key) >= Join.cap
end

function Join.crewStore()
    local store = Ledger.store()
    if type(store) ~= "table" then return nil end
    if type(store.visitCrew) ~= "table" then store.visitCrew = {} end
    return store.visitCrew
end

function Join.excludedSet()
    if not Join.on("visitcomp_cap") then return {} end
    local store = Ledger.store()
    if type(store) ~= "table" or type(store.visitCrew) ~= "table" then return {} end
    return store.visitCrew
end

function Join.exclude(personId, key)
    if not Join.on("visitcomp_cap") or type(personId) ~= "string" or personId == "" then return false end
    local crew = Join.crewStore()
    if crew == nil then return false end
    if crew[personId] == nil then
        local size = 0
        for _ in pairs(crew) do size = size + 1 end
        if size >= Join.storeMax then return false end
        Join.metrics.excluded = Join.metrics.excluded + 1
    end
    crew[personId] = tostring(key or "")
    Ledger.dirty()
    return true
end

function Join.excludes(personId)
    return Join.excludedSet()[personId] ~= nil
end

function Join.pendingOf(uid)
    local visit = ProjectALife.SafehouseVisit
    if visit == nil or type(visit.live) ~= "function" then return nil end
    local ok, pending, house = pcall(visit.live, uid)
    if ok and type(pending) == "table" then return pending, house end
    return nil
end

function Join.offered(env, adult)
    if not Join.on("visitcomp_join") or type(env) ~= "table" then return false end
    local companions = Join.companions()
    if companions == nil or not companions.enabled() then return false end
    local record = env.record
    if type(record) ~= "table" or record.lifecycle ~= "active" or Instance.of(record) == nil then return false end
    if Join.kept(record) or adult ~= true then return false end
    local pending = Join.pendingOf(record.uid)
    if pending ~= nil and pending.state ~= "inside" then return false end
    Join.metrics.offered = Join.metrics.offered + 1
    return true
end

function Join.detach(uid, player)
    local visit = ProjectALife.SafehouseVisit
    local pending, house = Join.pendingOf(uid)
    local companions = Join.companions()
    if pending ~= nil and visit ~= nil then
        local generation = type(pending.generations) == "table" and pending.generations[uid] or nil
        local kept = {}
        for _, id in ipairs(type(pending.uids) == "table" and pending.uids or {}) do
            if id ~= uid then kept[#kept + 1] = id end
        end
        pending.uids = kept
        if type(pending.generations) == "table" then pending.generations[uid] = nil end
        if type(pending.person) == "table" and type(pending.person.byUid) == "table" then pending.person.byUid[uid] = nil end
        if type(visit.clear) == "function" then pcall(visit.clear, uid, pending.id, generation) end
        if #kept == 0 and type(visit.settle) == "function" then
            local director = ProjectALife.SafehouseDirector
            local now = director ~= nil and type(director.hours) == "function" and director.hours() or 0
            local by = director ~= nil and type(director.playerKey) == "function" and director.playerKey(player) or nil
            pcall(visit.settle, house, pending, "left", by, now, "joined_crew")
        end
    end
    if companions ~= nil and type(companions.write) == "function" then
        companions.write(uid, function(record)
            record.memory.visitorCrew = true
            record.memory.guest = nil
            record.memory.visit = nil
            record.memory.stanceAnchor = nil
        end)
    end
    Join.metrics.detached = Join.metrics.detached + 1
    return true
end

function Join.refusal(why)
    if why == "roster_full" then return "cap" end
    if why == "too_far" then return "far" end
    return "no"
end

function Join.attempt(env, player, record, say)
    local companions = Join.companions()
    local uid = type(record) == "table" and record.uid or nil
    local function speak(kind)
        local text, beats = Join.say(kind)
        if type(say) == "function" then say(text, beats) end
        return text, beats
    end
    if companions == nil or uid == nil or not companions.enabled() then
        Join.metrics.refused = Join.metrics.refused + 1
        local text = speak("no")
        return { ok = false, joined = false, kind = "no", text = text }
    end
    local key = companions.playerKey(player)
    if Join.full(key) then
        Join.metrics.capped = Join.metrics.capped + 1
        local text = speak("cap")
        return { ok = true, joined = false, kind = "cap", text = text }
    end
    local done, why = companions.recruit(player, uid, { open = true })
    if done ~= true then
        Join.metrics.refused = Join.metrics.refused + 1
        local kind = Join.refusal(why)
        if kind == "cap" then Join.metrics.capped = Join.metrics.capped + 1 end
        local text = speak(kind)
        return { ok = true, joined = false, kind = kind, text = text, why = why }
    end
    local personId = Instance.of(record) ~= nil and Instance.of(record).id or nil
    local text = speak("accept")
    local ok = pcall(Join.detach, uid, player)
    if not ok then Join.metrics.detachFailed = Join.metrics.detachFailed + 1 end
    Join.exclude(personId, key)
    Join.metrics.joined = Join.metrics.joined + 1
    return { ok = true, joined = true, kind = "accept", text = text, person = personId }
end

function Join.qaLine()
    local m = Join.metrics
    return "[ALIFE-QA] VisitorJoin offered=" .. tostring(m.offered) .. " joined=" .. tostring(m.joined) .. " capped=" .. tostring(m.capped)
        .. " refused=" .. tostring(m.refused) .. " detached=" .. tostring(m.detached) .. " detachFailed=" .. tostring(m.detachFailed)
        .. " excluded=" .. tostring(m.excluded)
end

return Join
