-- Friendly fire: hitting one of your own people or an ally by mistake is forgiven, up to a point.
--   Who        your own people (your faction: jimmy_pp_<key> / jimmy_pf_<faction>, J.isOwnPerson, or a resident of a base
--              you belong to) and your allies (our standing's "allied", A-Life's recorded allied, an allied crew, an
--              allied crew following you: NpcSafety.yourAlly). Not someone who already holds a grudge against you or is
--              attacking you or yours (NpcSafety.attacking), not one who turned on you in the last window (FF.held), and
--              not a hit your safety absorbs (NpcSafety.protects): those follow the usual rules.
--   Forgiven   the first FF.forgiven() hits by the same player on the same person within FF.windowMs. A-Life has the slot
--              for it: AIFence.friendForgives, asked for every player blow on the machine that handles it (the server
--              for a hit a client reports, the hitter's client when it runs that NPC itself), whose "yes" A-Life itself
--              carries through: no aggression mark, no Reputation.onPlayerDamagedActor (so no escalate: no faction row,
--              no Standing deed, no FirstStrike "the player started it", no crew patience lost), no PersonalRep or
--              opinion hit, no careful turn (ModuleCareful.onHitByPlayer, turnGroup), no attacker entry
--              (Perception.noteAttacker), no threat report, and a client running the NPC is told the hit was forgiven
--              (Executor.pushHealth), so the NPC doesn't shoot back. Its own "ow, watch it" bark (Talk.onHitByPlayer)
--              still plays. A-Life's own rule (a friendly NPC forgives one blow a minute) stays for everyone else.
--   Turned     the next hit inside the window turns that one person: a personal grudge against the hitter
--              (memory.hostileToPlayerKeys, stamped for A-Life 1.4's calm down), A-Life's ordinary opinion hit and
--              aggression mark, the hitter noted as the one who started it (FirstStrike), and the crew counts it as one
--              deliberate hit (npcHarmed: a resident's crew patience, a visitor flees). Never more than them: Health
--              books the hit as forgiven (no escalate, so no faction row or Standing deed; no careful turn), and A-Life's
--              group turn (ModuleCareful.turnGroup) and squad threat report are skipped for this blow. A-Life's attacker
--              entry after the blow (AIFence, or the server's pushHealth to the client running them) makes them fight back.
--   Kills      are untouched: a kill counts as a kill (Standing/Opinions.lua for your own people).
--   Shoves     that wake a sleeper (Residents/DayActs.lua's "sleeperShoved", emitted just before A-Life asks) are always
--              forgiven and never counted: waking someone isn't an attack. Only a blow that can be a shove (FF.shoveBlow)
--              takes the mark.
-- MP: a client that runs the NPC and decides a hit itself tells the server (J command "friendlyFire"), which counts it
-- and turns them; the server tells the hitter's client its count after every hit it counts ("friendlyFireCount"), so a
-- blow decided on either side counts toward the next. Sandbox FriendlyFire_Forgiven (0: off, A-Life's rule only).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local FF = J.FriendlyFire or { windowMs = 600000, turnMs = 1000 }
J.FriendlyFire = FF
FF.hits = FF.hits or {}         -- "uid|key" -> { ms, ... } within the window
FF.turning = FF.turning or {}   -- "uid|key" -> ms: this blow is the one that turns them (cleared by the next blow)
FF.held = FF.held or {}         -- "uid|key" -> ms they turned: no mercy again inside the window
FF.metrics = FF.metrics or { forgiven = 0, turned = 0, reported = 0 }
FF.metrics.shoves = FF.metrics.shoves or 0
FF.shoves = FF.shoves or {}     -- "uid|key" -> ms: a shove that woke a sleeper (DayActs' "sleeperShoved")
FF.shoveMs = 3000               -- ... counts for the blow A-Life asks about within this

local function enabled() return J.enabled("friendly_fire") end

-- How many hits are forgiven (0: off).
function FF.forgiven()
    return math.max(0, math.floor(tonumber(J.opt("FriendlyFire_Forgiven", 2)) or 2))
end

local function pairKey(uid, key) return tostring(uid) .. "|" .. tostring(key) end

local function registry() return ProjectALife and ProjectALife.ActorRegistry end

-- The record for a shell (the MP mirror on a client), or nil.
function FF.recordOf(shell)
    local safety = J.NpcSafety
    if safety and type(safety.recordOf) == "function" then
        local ok, record = pcall(safety.recordOf, shell)
        if ok then return record end
    end
    return nil
end

-- One of this player's own people: their faction, or a resident of a base they belong to.
function FF.ownOf(record, player)
    if J.isOwnPerson(record, player) then return true end
    local standing = J.StandingService
    if standing and type(standing.isOwn) == "function" then
        local ok, yes = pcall(standing.isOwn, J.playerKey(player), record.factionId)
        if ok and yes then return true end
    end
    local safety = J.NpcSafety
    if safety and type(safety.yourResident) == "function" then
        local ok, yes = pcall(safety.yourResident, record, player)
        if ok and yes then return true end
    end
    return false
end

-- An ally: our standing's allied label (where it's kept), A-Life's stance, or NpcSafety's ally (A-Life's recorded
-- allied, an allied crew, an allied crew following them).
function FF.allyOf(record, player)
    local key = J.playerKey(player)
    local standing = J.StandingService
    if J.isAuthority() and standing and type(standing.labelFor) == "function" and type(record.factionId) == "string" then
        local ok, label = pcall(standing.labelFor, key, record.factionId)
        if ok and label == "allied" then return true end
    end
    local relations = ProjectALife and ProjectALife.Relations
    if relations and type(relations.playerStance) == "function" and type(record.factionId) == "string" then
        local ok, stance = pcall(relations.playerStance, record, player)
        if ok and stance == "allied" then return true end
    end
    local safety = J.NpcSafety
    if safety and type(safety.yourAlly) == "function" then
        local ok, yes = pcall(safety.yourAlly, record, player)
        if ok and yes then return true end
    end
    return false
end

-- Does friendly fire mercy apply to this player hitting this record? Returns the player's key when it does.
function FF.appliesTo(record, player, now)
    if not enabled() or FF.forgiven() <= 0 or not J.isa(player, "IsoPlayer") then return nil end
    local key = J.playerKey(player)
    if key == nil or type(record) ~= "table" or record.uid == nil or record.lifecycle == "dead" then return nil end
    local memory = type(record.memory) == "table" and record.memory or {}
    if type(memory.hostileToPlayerKeys) == "table" and memory.hostileToPlayerKeys[key] == true then return nil end
    local held = FF.held[pairKey(record.uid, key)]
    if held ~= nil and (now or J.nowMs()) - held < FF.windowMs then return nil end
    local safety = J.NpcSafety
    if safety then
        if type(safety.protects) == "function" then
            local ok, yes = pcall(safety.protects, record, player)
            if ok and yes then return nil end   -- (absorbed: no hit to count)
        end
        if type(safety.attacking) == "function" then
            local ok, yes = pcall(safety.attacking, record, player)
            if ok and yes then return nil end
        end
    end
    if not (FF.ownOf(record, player) or FF.allyOf(record, player)) then return nil end
    return key
end

-- The same for a shell. Returns the record and the player's key when it does.
function FF.applies(shell, player, now)
    local record = FF.recordOf(shell)
    local key = FF.appliesTo(record, player, now)
    if key == nil then return nil end
    return record, key
end

-- Drop pairs whose last entry is past the window.
local function prune(now)
    for id, list in pairs(FF.hits) do
        if #list == 0 or now - list[#list] >= FF.windowMs then FF.hits[id] = nil end
    end
    for id, at in pairs(FF.held) do
        if now - at >= FF.windowMs then FF.held[id] = nil end
    end
    for id, at in pairs(FF.turning) do
        if now - at > FF.turnMs then FF.turning[id] = nil end
    end
end

-- Count one hit by key on uid. Returns how many there are within the window, this one included.
function FF.count(uid, key, now)
    now = now or J.nowMs()
    local id = pairKey(uid, key)
    local kept = {}
    for _, at in ipairs(FF.hits[id] or {}) do
        if now - at < FF.windowMs then kept[#kept + 1] = at end
    end
    kept[#kept + 1] = now
    prune(now)
    FF.hits[id] = kept
    return #kept
end

-- How many hits are counted now (the server's count told to a client).
function FF.counted(uid, key, now)
    now = now or J.nowMs()
    local n = 0
    for _, at in ipairs(FF.hits[pairKey(uid, key)] or {}) do
        if now - at < FF.windowMs then n = n + 1 end
    end
    return n
end

-- Is this blow the one that turned them?
function FF.isTurning(uid, key, now)
    local at = uid ~= nil and key ~= nil and FF.turning[pairKey(uid, key)] or nil
    return at ~= nil and (now or J.nowMs()) - at <= FF.turnMs
end

local function turningShell(shell, player)
    if not J.isa(player, "IsoPlayer") then return false end
    local record = type(shell) == "table" and shell.uid ~= nil and shell or FF.recordOf(shell)
    return type(record) == "table" and FF.isTurning(record.uid, J.playerKey(player))
end

-- The personal grudge: this one person against key (server or single player). Returns whether it was written.
function FF.grudge(uid, key)
    local reg = registry()
    if not J.isAuthority() or reg == nil or type(reg.read) ~= "function" or type(reg.update) ~= "function" then return false end
    local record = reg.read(uid)
    if record == nil or record.lifecycle == "dead" then return false end
    local calm = ProjectALife.CalmDown
    local ok, done = pcall(reg.update, uid, record.revision, function(fresh)
        fresh.memory = type(fresh.memory) == "table" and fresh.memory or {}
        if calm and type(calm.stamp) == "function" then pcall(calm.stamp, fresh, key) end   -- (1.4: it cools off in time)
        fresh.memory.hostileToPlayerKeys = type(fresh.memory.hostileToPlayerKeys) == "table" and fresh.memory.hostileToPlayerKeys or {}
        fresh.memory.hostileToPlayerKeys[key] = true
    end)
    return ok and done ~= false
end

-- They turn (server or single player): the grudge, A-Life's opinion hit and aggression mark for this one person, the
-- player noted as the one who started it, and the crew hears of it as one deliberate hit.
function FF.turn(record, key, player, now)
    FF.metrics.turned = FF.metrics.turned + 1
    now = now or J.nowMs()
    local wrote = FF.grudge(record.uid, key)
    local relations, opinion = ProjectALife.Relations, ProjectALife.NpcOpinion
    if player ~= nil then
        if relations and type(relations.noteAggression) == "function" then pcall(relations.noteAggression, player, record, now) end
        if opinion and type(opinion.note) == "function" then pcall(opinion.note, "hit", record, player) end
    end
    local strike = J.FirstStrike
    if strike and type(strike.note) == "function" and J.enabled("first_strike") then pcall(strike.note, key, record, "player", "friendly fire", now) end
    J.emit("npcHarmed", { key = key, uid = record.uid, deed = "attack", verdict = "deliberate", factionId = record.factionId,
        friendlyFire = true })
    J.log(string.format("friendly fire: %s hit %s (%s) once too often: they hold it against them now%s", tostring(key),
        tostring(record.uid), tostring(record.factionId), wrote and "" or " (grudge not written)"))
end

-- A hit decided here: forgiven (true), or the one that turns them (false, marked turning and held).
function FF.decide(record, key, now, player)
    now = now or J.nowMs()
    local n = FF.count(record.uid, key, now)
    local id = pairKey(record.uid, key)
    if n <= FF.forgiven() then
        FF.metrics.forgiven = FF.metrics.forgiven + 1
        return true, n
    end
    FF.hits[id] = nil
    FF.turning[id] = now
    FF.held[id] = now
    if J.isAuthority() then FF.turn(record, key, player, now) end
    return false, n
end

-- The server tells the hitter's client how many of their hits on uid it counts now (MP only).
function FF.tell(player, uid, key)
    if not (type(isServer) == "function" and isServer()) then return false end
    J.reply(player, "friendlyFireCount", { uid = tostring(uid), n = FF.counted(uid, key) })
    return true
end

-- A client heard the server's count: its own list becomes that many hits, now.
function FF.onCount(args, player, now)
    if type(args) ~= "table" or type(args.uid) ~= "string" then return false end
    local key = J.playerKey(player)
    if key == nil then return false end
    now = now or J.nowMs()
    local n = math.max(0, math.floor(tonumber(args.n) or 0))
    local list = {}
    for i = 1, n do list[i] = now end
    FF.hits[pairKey(args.uid, key)] = n > 0 and list or nil
    return true
end

-- An MP client that runs the NPC decided a hit: tell the server, which counts it and turns them.
function FF.report(record, turned)
    if J.isAuthority() or type(sendClientCommand) ~= "function" then return false end
    FF.metrics.reported = FF.metrics.reported + 1
    pcall(sendClientCommand, J.MODULE, "friendlyFire", { uid = tostring(record.uid), turned = turned == true })
    return true
end

-- The server's side of a client's report: count it, and turn them if the client did. Only for someone mercy covers.
function FF.onReport(player, args)
    if not J.isAuthority() or type(args) ~= "table" or type(args.uid) ~= "string" then return false end
    local reg = registry()
    local record = reg and type(reg.read) == "function" and reg.read(args.uid) or nil
    local now = J.nowMs()
    local key = FF.appliesTo(record, player, now)
    if key == nil then return false end
    local id = pairKey(record.uid, key)
    if args.turned == true then
        FF.hits[id] = nil
        FF.held[id] = now
        FF.turn(record, key, player, now)
    else
        FF.count(record.uid, key, now)
    end
    FF.tell(player, record.uid, key)
    return true
end

-- Can this player's blow be a shove, as far as this machine sees? isDoShove, else nothing but bare hands in the hands
-- (a server may not see a remote player's isDoShove: a shove with a weapon in hand then counts as any blow).
function FF.shoveBlow(player)
    local _, doShove = J.call(player, "isDoShove")
    if doShove == true then return true end
    local ok, item = J.call(player, "getPrimaryHandItem")
    if not ok then return false end
    if item == nil then return true end
    local _, t = J.call(item, "getFullType")
    return tostring(t) == "Base.BareHands"
end

-- Was this blow a shove that woke a sleeper (marked within FF.shoveMs, and the blow a shove)? The mark is spent either way,
-- so it never carries over to a later blow.
function FF.wakingShove(uid, key, now, player)
    local id = pairKey(uid, key)
    local at = FF.shoves[id]
    if at == nil then return false end
    FF.shoves[id] = nil
    return (now or J.nowMs()) - at <= FF.shoveMs and FF.shoveBlow(player)
end

J.on("sleeperShoved", function(e)
    if type(e) == "table" and e.uid ~= nil and e.key ~= nil then FF.shoves[pairKey(e.uid, e.key)] = J.nowMs() end
end)

-- A-Life's own forgiveness slot (AIFence.friendForgives), asked once for every player blow before it books the hit.
function FF.forgivesWrap(original)
    return function(shell, player, now, ...)
        local theirs = original(shell, player, now, ...)
        local at = J.nowMs()
        local okR, record = pcall(FF.recordOf, shell)
        if okR and type(record) == "table" and record.uid ~= nil and J.isa(player, "IsoPlayer") then
            local mine = J.playerKey(player)
            if mine ~= nil then FF.turning[pairKey(record.uid, mine)] = nil end   -- (a new blow: the last one's mark is spent)
        end
        local ok, found, key = pcall(FF.applies, shell, player, at)
        if not ok or found == nil then return theirs end
        if FF.wakingShove(found.uid, key, at, player) then
            FF.metrics.shoves = FF.metrics.shoves + 1
            return true
        end
        local okD, forgive = pcall(FF.decide, found, key, at, player)
        if not okD then return theirs end
        FF.report(found, not forgive)
        FF.tell(player, found.uid, key)
        return forgive
    end
end

-- The blow that turns them (Health.onDamage): booked as forgiven, so Health doesn't escalate it to their faction, turn
-- their careful group or mark the attacker itself (FF.turn did what's theirs alone; A-Life's AIFence or the server's
-- pushHealth then marks the attacker, so they fight back). Its "ow" bark still plays.
function FF.damageWrap(original)
    return function(attacker, target, zone, remaining, maximum, now, forgiven, ...)
        if forgiven ~= true and turningShell(target, attacker) then forgiven = true end
        return original(attacker, target, zone, remaining, maximum, now, forgiven, ...)
    end
end

-- After the turning blow A-Life's AIFence (not forgiven) turns the careful group (Careful.turnGroup) and reports the
-- threat to the squad (SquadTactics.reportThreat): only the one person turns.
function FF.turnGroupWrap(original)
    return function(actor, shell, player, ...)
        if turningShell(actor or shell, player) then return false end
        return original(actor, shell, player, ...)
    end
end

function FF.threatWrap(original)
    return function(actor, threat, kind, ...)
        if kind == "player" and turningShell(actor, threat) then return nil end
        return original(actor, threat, kind, ...)
    end
end

J.feature{
    id = "friendly_fire", option = "FriendlyFire_Forgiven", default = 2,
    diag = function(delta)
        return { ff_forgiven = delta("ff_forgiven", FF.metrics.forgiven), ff_turned = delta("ff_turned", FF.metrics.turned) }
    end,
    commands = { friendlyFire = function(player, args) FF.onReport(player, args) end },
    install = function()
        J.wrap("friendly_fire", "ProjectALife.AIFence", "friendForgives", FF.forgivesWrap)
        J.wrap("friendly_fire", "ProjectALife.Health", "onDamage", FF.damageWrap)
        J.wrap("friendly_fire", "ProjectALife.ModuleCareful", "turnGroup", FF.turnGroupWrap)
        J.wrap("friendly_fire", "ProjectALife.SquadTactics", "reportThreat", FF.threatWrap)
    end,
}

if Events ~= nil and Events.OnServerCommand then
    Events.OnServerCommand.Add(function(module, command, args)
        if module ~= J.MODULE or command ~= "friendlyFireCount" then return end
        local player = type(getPlayer) == "function" and getPlayer() or nil
        if player ~= nil then FF.onCount(args, player) end
    end)
end

return FF
