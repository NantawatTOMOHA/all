require "ProjectALife/Factions/ALifeFollowB"
require "ProjectALife/Decisions/ALifeReputation"
require "ProjectALife/Decisions/ALifeReputationPersonal"
require "ProjectALife/Decisions/ALifeStanding"

ProjectALife = ProjectALife or {}

local FB = ProjectALife.FollowB
local D = ProjectALife.FollowBData

local St = { adapters = {}, metrics = { deeds = 0, shifts = 0, capped = 0, snapshots = 0 }, memo = {} }
ProjectALife.FollowBStance = St

St.data = D.stance

function St.store()
    if St.adapters.store ~= nil then return St.adapters.store() end
    if type(ModData) ~= "table" or type(ModData.getOrCreate) ~= "function" then return nil end
    local state = ModData.getOrCreate(St.data.store)
    if type(state) ~= "table" then return nil end
    state.players = type(state.players) == "table" and state.players or {}
    return state
end

function St.keyOf(player)
    if type(player) == "string" then return player end
    local reputation = ProjectALife.Reputation
    if reputation == nil or type(reputation.playerKey) ~= "function" then return nil end
    return reputation.playerKey(player)
end

function St.blocOf(factionId)
    if factionId == nil then return nil end
    local known = St.memo[factionId]
    if known ~= nil then return known or nil end
    local catalog = ProjectALife.Catalog
    local faction = catalog ~= nil and type(catalog.faction) == "function" and catalog.faction(factionId) or nil
    local rules = ProjectALife.FactionSpawnRules
    local bloc = nil
    if type(faction) == "table" then
        if rules ~= nil and type(rules.blocOf) == "function" then bloc = rules.blocOf(faction) end
        if bloc == nil and type(faction.relations) == "table" then bloc = faction.relations.bloc end
    end
    if bloc == nil and FB.on("qafull_fixes") then
        if type(faction) == "table" then St.memo[factionId] = false end
    else
        St.memo[factionId] = bloc == nil and false or tostring(bloc)
    end
    return bloc
end

function St.row(key, create)
    local state = St.store()
    if state == nil or key == nil then return nil end
    local row = state.players[key]
    if row == nil and create then
        row = {}
        state.players[key] = row
    end
    return row
end

function St.decayed(rec, hours)
    local score = tonumber(rec.s) or 0
    local last = tonumber(rec.h) or hours
    local drift = math.max(0, hours - last) / 24 * St.data.decayPerDay
    if score > 0 then score = math.max(0, score - drift) elseif score < 0 then score = math.min(0, score + drift) end
    rec.s, rec.h = score, hours
    return score
end

function St.add(key, bloc, delta, hours)
    local row = St.row(key, true)
    if row == nil or bloc == nil or delta == 0 then return 0 end
    local rec = row[bloc]
    if rec == nil then
        rec = { s = 0, h = hours, d = math.floor(hours / 24), g = 0 }
        row[bloc] = rec
    end
    St.decayed(rec, hours)
    local day = math.floor(hours / 24)
    if rec.d ~= day then rec.d, rec.g = day, 0 end
    local room = St.data.perDayCap - math.abs(tonumber(rec.g) or 0)
    if room <= 0 then
        St.metrics.capped = St.metrics.capped + 1
        return 0
    end
    local applied = delta
    if math.abs(applied) > room then applied = applied > 0 and room or -room end
    local before = St.shiftFromScore(rec.s)
    rec.s = math.max(-St.data.scoreCap, math.min(St.data.scoreCap, rec.s + applied))
    rec.g = (tonumber(rec.g) or 0) + math.abs(applied)
    if St.shiftFromScore(rec.s) ~= before then St.metrics.shifts = St.metrics.shifts + 1 end
    return applied
end

function St.shiftFromScore(score)
    local steps = score / St.data.stepPoints
    local whole = steps >= 0 and math.floor(steps) or -math.floor(-steps)
    if whole > St.data.maxRungs then whole = St.data.maxRungs elseif whole < -St.data.maxRungs then whole = -St.data.maxRungs end
    return whole
end

function St.note(key, factionId, kind, hours)
    if not FB.on("followb_stance") or key == nil then return 0 end
    local base = St.data.deeds[kind]
    local bloc = St.blocOf(factionId)
    if base == nil or bloc == nil then return 0 end
    hours = tonumber(hours) or FB.hours()
    St.metrics.deeds = St.metrics.deeds + 1
    local applied = St.add(key, bloc, base, hours)
    local spill = St.data.spill[bloc]
    if spill ~= nil then
        for other, share in pairs(spill) do St.add(key, other, base * share, hours) end
    end
    return applied
end

function St.shiftOf(key, bloc)
    local row = St.row(key, false)
    local rec = row ~= nil and row[bloc] or nil
    if rec == nil then return 0 end
    return St.shiftFromScore(St.decayed(rec, FB.hours()))
end

function St.shiftWord(word, shift)
    if shift == 0 or word == nil then return word end
    local rungs = St.data.rungs
    local at = nil
    for index = 1, #rungs do
        if rungs[index] == word then at = index end
    end
    if at == nil then return word end
    if at == 1 and shift > 0 and not St.data.hostileLifts then return word end
    local to = at + shift
    if to < 1 then to = 1 elseif to > #rungs then to = #rungs end
    return rungs[to]
end

function St.view(key)
    local out = {}
    local row = St.row(key, false)
    if row == nil then return out end
    local hours = FB.hours()
    for bloc, rec in pairs(row) do
        local score = St.decayed(rec, hours)
        local shift = St.shiftFromScore(score)
        if shift ~= 0 then out[#out + 1] = { bloc = bloc, shift = shift, score = math.floor(score + 0.5) } end
    end
    table.sort(out, function(a, b)
        if math.abs(a.shift) ~= math.abs(b.shift) then return math.abs(a.shift) > math.abs(b.shift) end
        return a.bloc < b.bloc
    end)
    while #out > St.data.sendMax do out[#out] = nil end
    return out
end

function St.install()
    if St.installed then return false end
    St.installed = true
    return St.wrap(ProjectALife.Reputation, ProjectALife.PersonalRep, ProjectALife.Standing)
end

function St.wrap(reputation, personal, standing)
    if reputation ~= nil then
        local baseline = reputation.baselineFor
        reputation.baselineFor = function(player, actorOrFaction)
            local word = baseline(player, actorOrFaction)
            if word == nil or not FB.on("followb_stance") then return word end
            local key = St.keyOf(player)
            if key == nil or St.row(key, false) == nil then return word end
            local factionId = type(actorOrFaction) == "string" and actorOrFaction
                or (type(actorOrFaction) == "table" and actorOrFaction.factionId) or nil
            if factionId == nil and type(actorOrFaction) ~= "table" and type(actorOrFaction) ~= "string" then return word end
            local bloc = St.blocOf(factionId)
            if bloc == nil then return word end
            return St.shiftWord(word, St.shiftOf(key, bloc))
        end
        local killed = reputation.onPlayerKilledActor
        reputation.onPlayerKilledActor = function(player, actorOrFaction, shell)
            local ok, why = killed(player, actorOrFaction, shell)
            if why ~= "robber" and why ~= "aggressor" and why ~= "self_defence" and why ~= "hostile_victim" and type(actorOrFaction) == "table" then
                St.note(St.keyOf(player), actorOrFaction.factionId, "kill")
            end
            return ok, why
        end
        local snapshot = reputation.snapshotFor
        reputation.snapshotFor = function(player)
            local result, reason = snapshot(player)
            if type(result) == "table" and FB.on("followb_stance") then
                local key = St.keyOf(player)
                local list = key ~= nil and St.view(key) or nil
                if list ~= nil and #list > 0 then
                    result.blocs = list
                    St.metrics.snapshots = St.metrics.snapshots + 1
                end
            end
            return result, reason
        end
    end
    if personal ~= nil then
        local onDeed = personal.onDeed
        personal.onDeed = function(kind, key, factionId, uid, token, extra)
            local ok, why = onDeed(kind, key, factionId, uid, token, extra)
            if ok == true then St.note(key, factionId, kind) end
            return ok, why
        end
        local onOpinion = personal.onOpinion
        personal.onOpinion = function(kind, record, player)
            local ok = onOpinion(kind, record, player)
            if ok == true and type(record) == "table" then St.note(St.keyOf(player), record.factionId, kind) end
            return ok
        end
    end
    if standing ~= nil then
        local onDeed = standing.onDeed
        standing.onDeed = function(kind, key, factionId, uid, token)
            local ok, why = onDeed(kind, key, factionId, uid, token)
            if ok == true then St.note(key, factionId, kind) end
            return ok, why
        end
    end
    return true
end

function St.qaLine()
    local m = St.metrics
    return "[ALIFE-QA] FollowBStance: deeds=" .. m.deeds .. " shifts=" .. m.shifts .. " capped=" .. m.capped .. " snapshots=" .. m.snapshots
end

St.install()

return St
