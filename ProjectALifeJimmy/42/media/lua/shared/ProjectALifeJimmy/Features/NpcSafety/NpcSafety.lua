-- NPC safety: with your safety on, hitting, shooting or shoving one of your own people does nothing: no damage,
-- no wound, no anger, no lost standing. Who counts (NpcSafety_Who): your residents; your residents and allies
-- (default: an allied faction or crew, or an allied crew following you); or, as before 0.4.1, anyone not hostile
-- to you - which made every neutral stranger unkillable for a player who left safety on. People hostile to you
-- (raiders, grudges) and anyone attacking you or your people (S.attacking: even from an allied faction) can always
-- be hurt.
-- Safety is the game's own PvP safety switch in multiplayer (server option SafetySystem);
-- in single player (or when the server has no safety system) it's our button in the left
-- sidebar (NpcSafety/Button.lua).
-- How: A-Life weighs every player hit on an NPC (AIFence.weighPlayerHit, absorbShove: the
-- health it settles to; applyRemoteHit / remoteShove / remoteFinisher for hits another MP
-- client reports) and then books the wound and the anger (Health.onEngineHit, then turning
-- the group, marking the attacker, reporting a threat, panic). We let it weigh as usual but
-- settle back to the health before the hit, and skip everything else.
-- A-Life 1.5 also asks Health.sparedFrom (the check that spares a companion from its owner) before every other way a
-- player's blow can still land: its finishing blow on someone downed (a melee hit after half a second on the ground:
-- health 0 and killed outright, ALifeAIFence.lua), a health drop that came with no hit event (adoptSilentHit), a shove
-- or a hit another client reports. We answer "spared" there for anyone safety protects (S.sparedWrap), except inside our
-- own weighPlayerHit / absorbShove wraps (S.weighing), whose weighing settles the health back as before.
-- Runs on whichever machine handles the hit.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local S = J.NpcSafety or { on = false, windowMs = 1500 }
J.NpcSafety = S
S.shielded = setmetatable({}, { __mode = "k" })
S.weighing = setmetatable({}, { __mode = "k" })   -- shell -> true while our weighPlayerHit / absorbShove wrap runs A-Life's
S.metrics = S.metrics or { blocked = 0 }

local function enabled() return J.enabled("npc_safety") end

-- Is this player's safety on?
function S.safetyOn(player)
    local game = J.gameSafetyOn(player)   -- (the game's safety button, with the server's SafetySystem)
    if game ~= nil then return game end
    local _, data = J.call(player, "getModData")
    if type(data) == "table" and data.jimmySafety ~= nil then return data.jimmySafety == true end
    return S.on == true
end

-- Our fields straight, or from the old relay copy (J.relayCopy).
local function field(memory, key)
    if type(memory) ~= "table" then return nil end
    if memory[key] ~= nil then return memory[key] end
    local relay = J.relayCopy(memory) or nil
    return relay and relay[key] or nil
end

-- A-Life's uid for this shell, or nil.
function S.uidOf(shell)
    local uid
    local speech = ProjectALife and ProjectALife.Speech
    if speech and type(speech.variable) == "function" then
        local ok, value = pcall(speech.variable, shell, "ALifeUID")
        if ok and value ~= nil and value ~= "" then uid = tostring(value) end
    end
    if uid == nil then
        local _, data = J.call(shell, "getModData")
        uid = type(data) == "table" and data.ProjectALifeUID or nil
    end
    return uid
end

local function recordOf(shell)
    local uid = S.uidOf(shell)
    if uid == nil then return nil end
    local executor, registry = ProjectALife.Executor, ProjectALife.ActorRegistry
    local record = executor and type(executor.mirror) == "table" and type(executor.mirror.records) == "table" and executor.mirror.records[uid] or nil
    if record == nil and registry and type(registry.read) == "function" then record = registry.read(uid) end
    return record
end
S.recordOf = recordOf

-- Can A-Life's relations be asked about this record? Every A-Life actor record has a faction id (its ActorRegistry
-- refuses one without: ALifeActorRegistry.lua:69, 382). Without one, its Reputation.factionIdOf takes the record for a
-- shell and calls getModData on it: inside its pcall, but the game still dumps the error (a popup in -debug; 45 of
-- them from the full test's safety matrix, whose made-up records had none, 2026-09-28).
function S.askable(record)
    return type(record) == "table" and type(record.factionId) == "string" and record.factionId ~= ""
end

-- Hostile to this player by our own fields alone (a record A-Life can't be asked about: S.askable).
local function plainlyHostile(record, key)
    local memory = type(record.memory) == "table" and record.memory or {}
    if memory.hostileOverride == true then return true end
    return key ~= nil and type(memory.hostileToPlayerKeys) == "table" and memory.hostileToPlayerKeys[key] == true
end

-- Is this shell this player (or someone on their side) or one of their residents?
local function oneOfYours(shell, player, key)
    if shell == nil then return false end
    if J.isa(shell, "IsoPlayer") then return shell == player or J.sameSide(J.playerKey(shell), key) end
    local victim = recordOf(shell)
    return type(victim) == "table" and S.yourResident(victim, player)
end

-- Is this NPC only defending itself against this resident (a record, or a shell)? Only for a name tag (forTag): the
-- resident struck first (J.playerSideStarted). Safety, friendly fire and standing still treat the fight as an attack.
function S.defendingFrom(record, player, resident, forTag)
    if forTag ~= true or resident == nil then return false end
    local victim = type(resident) == "table" and resident.uid ~= nil and resident or recordOf(resident)
    return type(victim) == "table" and J.playerSideStarted(record, player, victim.uid)
end

-- Is this NPC attacking this player or their people? Someone who is never protected and never reads as a friend,
-- whatever their faction's standing: the raiders hitting your outpost come from factions you may be allied with.
-- Yes and why: A-Life's hostile override (raiders), hostile to you in person, out to attack (Discretion's attacker:
-- a raid or assassination, a hunt), fighting you or one of your residents right now, or hit one of your residents in
-- the last few seconds (A-Life's Perception.attackers).
function S.attacking(record, player, forTag)
    if type(record) ~= "table" or not J.isa(player, "IsoPlayer") then return false end
    local key = J.playerKey(player)
    local memory = type(record.memory) == "table" and record.memory or {}
    if memory.hostileOverride == true then return true, "hostile override" end
    if key ~= nil and type(memory.hostileToPlayerKeys) == "table" and memory.hostileToPlayerKeys[key] == true then return true, "hostile to you" end
    local D = J.Discretion
    if D and type(D.attacker) == "function" then
        local ok, yes, why = pcall(D.attacker, record)
        if ok and yes then return true, why end
    end
    -- fighting you: A-Life's live state where its AI runs; elsewhere its activity and target (the target alone is never
    -- cleared after a fight)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and record.uid and decisions.states[record.uid] or nil
    if type(state) == "table" and state.kind == "combat" and oneOfYours(state.threat, player, key)
            and not S.defendingFrom(record, player, state.threat, forTag) then return true, "fighting your people" end
    if record.activity == "combat" and field(memory, "combatTargetKind") == "player" then
        local target = field(memory, "combatTargetPlayerKey")
        if target ~= nil and J.sameSide(target, key) then return true, "fighting you" end
    end
    return S.attackingYours(record, player, forTag)
end

-- The "your people" part of S.attacking alone: fighting one of this player's residents right now, or hit one in the last
-- few seconds (A-Life's Perception.attackers). Not fighting the player: a victim who answers your blows fights you, and
-- that says nothing about who they were before (Opinions' O.wasAgainst asks only this). forTag (name tags only): not
-- when that resident struck first (S.defendingFrom).
function S.attackingYours(record, player, forTag)
    if type(record) ~= "table" or not J.isa(player, "IsoPlayer") then return false end
    local key = J.playerKey(player)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and record.uid and decisions.states[record.uid] or nil
    if type(state) == "table" and state.kind == "combat" and state.threat ~= nil and not J.isa(state.threat, "IsoPlayer")
            and oneOfYours(state.threat, player, key) and not S.defendingFrom(record, player, state.threat, forTag) then return true, "fighting your people" end
    local perception = ProjectALife and ProjectALife.Perception
    if record.uid ~= nil and perception and type(perception.attackers) == "table" then
        local now = J.nowMs()
        local registry = ProjectALife.ActorRegistry
        for victimUid, held in pairs(perception.attackers) do
            if type(held) == "table" and held.attacker ~= nil and now < (tonumber(held.untilMs) or 0)
                and S.uidOf(held.attacker) == record.uid and registry and type(registry.read) == "function" then
                local okV, victim = pcall(registry.read, victimUid)
                if okV and type(victim) == "table" and S.yourResident(victim, player)
                    and not S.defendingFrom(record, player, victim, forTag) then return true, "hit your resident" end
            end
        end
    end
    return false
end

-- Is this NPC (record) off limits to this player right now? Returns yes, and why not.
function S.protects(record, wielder)
    if not enabled() then return false, "switched off in sandbox" end
    if not J.isa(wielder, "IsoPlayer") then return false, "not a player" end
    if not S.safetyOn(wielder) then return false, "safety off" end
    if type(record) ~= "table" then return false, "not an A-Life NPC" end
    local relations = ProjectALife.Relations
    if relations == nil or type(relations.hostileToPlayer) ~= "function" then return false, "A-Life relations missing" end
    if not S.askable(record) then
        if plainlyHostile(record, J.playerKey(wielder)) then return false, "hostile to you" end
    else
        local ok, hostile = pcall(relations.hostileToPlayer, record, wielder)
        if not ok then return false, "relations failed" end
        if hostile == true then return false, "hostile to you" end
        -- marked hostile to you (the red skull on their tag: their attitude says hostile even when A-Life's hostility
        -- check doesn't, e.g. a truce or a crew label): never shielded
        if type(relations.playerStance) == "function" then
            local okS, stance = pcall(relations.playerStance, record, wielder)
            if okS and stance == "hostile" then return false, "marked hostile to you" end
        end
    end
    -- attacking you or your people, whatever their faction's or crew's standing (A-Life's hostility check says no for a
    -- raider from an allied faction)
    local attacking, attackWhy = S.attacking(record, wielder)
    if attacking then return false, "attacking you or yours (" .. tostring(attackWhy) .. ")" end
    local who = tonumber(J.opt("NpcSafety_Who", 2)) or 2
    if who >= 3 then return true, "not hostile to you" end
    if S.yourResident(record, wielder) then return true, "your resident" end
    if who == 1 then return false, "not one of your residents" end
    if S.yourAlly(record, wielder) then return true, "your ally" end
    if S.yourFollower(record, wielder) then return true, "following you" end
    if S.yourCompanion(record, wielder) then return true, "your side's companion" end
    return false, "not your ally"
end

-- One of the people living at a base this player manages?
function S.yourResident(record, player)
    local resident = field(record.memory, "jimmyResident")
    local B = J.BaseAreas
    if type(resident) ~= "table" or B == nil then return false end
    local base = B.base(resident.baseId)
    return base ~= nil and B.canManage(base, J.playerKey(player), B.factionName(player), false)
end

-- Allied with this player: their faction (A-Life's recorded status, where our standing writes "allied"; your own
-- faction is always allied), their crew (the crew standings Standing publishes), or an allied crew following them.
S.crewKey = "ProjectALifeJimmy.CrewStance"
function S.yourAlly(record, player)
    local key = J.playerKey(player)
    local reputation = ProjectALife and ProjectALife.Reputation
    if reputation and type(reputation.recordedStatus) == "function" and S.askable(record) then
        local ok, status = pcall(reputation.recordedStatus, player, record)
        if ok and status == "allied" then return true end
    end
    local memory = type(record.memory) == "table" and record.memory or {}
    local group = memory.groupId or (memory.outpostId and ("outpost:" .. tostring(memory.outpostId))) or nil
    if group ~= nil and key ~= nil and ModData ~= nil then
        local data = ModData.getOrCreate(S.crewKey)
        local mine = type(data.players) == "table" and data.players[key] or nil
        if type(mine) == "table" and mine[group] == "allied" then return true end
    end
    local order = field(memory, "jimmyOrder")
    return type(order) == "table" and order.ally == true and order.player == key
end

-- Following or waiting on this player's order, allied or not: they walk beside you, in your line of fire.
function S.yourFollower(record, player)
    local order = field(type(record.memory) == "table" and record.memory or {}, "jimmyOrder")
    return type(order) == "table" and order.player == J.playerKey(player)
end

-- An A-Life 1.5 companion (memory.companion.owner) of this player or of someone on their side. A-Life itself spares a
-- companion only from its own owner (Companions.spares), so a teammate's companion walking beside them took their hits.
function S.yourCompanion(record, player)
    local memory = type(record.memory) == "table" and record.memory or nil
    if not J.alifeCompanion(memory) then return false end
    local companions = ProjectALife and ProjectALife.Companions
    if type(companions) == "table" and type(companions.enabled) == "function" then
        local ok, on = pcall(companions.enabled)
        if ok and on ~= true then return false end   -- (A-Life's companions off: a leftover entry is no companion)
    end
    return J.sameSide(memory.companion.owner, J.playerKey(player))
end

-- Say once in a while why a hit was or wasn't blocked (for testing).
S.lastSaidMs = 0
local function explain(record, yes, why)
    local now = J.nowMs()
    if now - S.lastSaidMs < 3000 then return end
    S.lastSaidMs = now
    J.log(string.format("npc safety: hit on %s (%s): %s (%s)", tostring(record and record.uid), tostring(record and record.factionId),
        yes and "blocked" or "allowed", why))
end

-- Should this hit be harmless? (A player with safety on; an NPC not hostile to them.)
function S.guarded(shell, wielder)
    if shell == nil or not J.isa(wielder, "IsoPlayer") then return false end
    local record = recordOf(shell)
    local yes, why = S.protects(record, wielder)
    explain(record, yes, why)
    return yes
end

local function guardedUid(uid, attacker)
    if type(uid) ~= "string" or not J.isa(attacker, "IsoPlayer") then return false end
    local registry = ProjectALife.ActorRegistry
    local record = registry and type(registry.read) == "function" and registry.read(uid) or nil
    return (S.protects(record, attacker))
end

local function shield(shell)
    S.shielded[shell] = J.nowMs()
    S.metrics.blocked = S.metrics.blocked + 1
end

local function health(shell)
    local _, h = J.call(shell, "getHealth")
    return tonumber(h) or 0
end

-- A-Life 1.5's Health.sparedFrom: its own answer, else spared when a player with safety on hits someone it protects (not
-- while our weighing wraps run A-Life's: S.weighing).
function S.sparedWrap(original)
    return function(shell, attacker, ...)
        local spared = original(shell, attacker, ...)
        if spared == true or shell == nil or S.weighing[shell] or not J.isa(attacker, "IsoPlayer") then return spared end
        -- (not shield(): the finishing blow comes after a hit our weighPlayerHit wrap already shielded, and a fresh
        -- window would hide a zombie's real hit from the wound booking)
        return S.guarded(shell, attacker) == true or spared
    end
end

J.feature{
    id = "npc_safety", option = "NpcSafety_Enabled", default = true,
    diag = function(delta) return { npc_hits_blocked = delta("npc_hits_blocked", S.metrics.blocked) } end,
    install = function()
        J.wrap("npc_safety", "ProjectALife.AIFence", "weighPlayerHit", function(original)
            return function(shell, wielder, bodyPart, weapon, ...)
                if not S.guarded(shell, wielder) then return original(shell, wielder, bodyPart, weapon, ...) end
                local fence = ProjectALife.AIFence
                local pending = fence.pendingHit and fence.pendingHit[shell]
                local before = pending and pending.target or health(shell)
                S.weighing[shell] = true
                local ok, err = pcall(original, shell, wielder, bodyPart, weapon, ...)
                S.weighing[shell] = nil
                if not ok then error(err, 0) end
                pending = fence.pendingHit and fence.pendingHit[shell]
                if pending then pending.target = before end
                shield(shell)
                return before
            end
        end)
        J.wrap("npc_safety", "ProjectALife.AIFence", "absorbShove", function(original)
            return function(shell, stomp, wielder, ...)
                if not S.guarded(shell, wielder) then return original(shell, stomp, wielder, ...) end
                local fence = ProjectALife.AIFence
                local pending = fence.pendingHit and fence.pendingHit[shell]
                local before = pending and pending.target or health(shell)
                S.weighing[shell] = true
                local ok, err = pcall(original, shell, stomp, wielder, ...)
                S.weighing[shell] = nil
                if not ok then error(err, 0) end
                pending = fence.pendingHit and fence.pendingHit[shell]
                if pending then pending.target = before end
                shield(shell)
                return before
            end
        end)
        -- Multiplayer: a hit reported by another client is applied here instead (remote hit,
        -- shove, finishing blow on someone downed).
        J.wrap("npc_safety", "ProjectALife.AIFence", "applyRemoteHit", function(original)
            return function(shell, player, ...)
                if S.guarded(shell, player) then shield(shell) return 0 end
                return original(shell, player, ...)
            end
        end)
        J.wrap("npc_safety", "ProjectALife.AIFence", "remoteShove", function(original)
            return function(shell, player, ...)
                if S.guarded(shell, player) then shield(shell) return 0 end
                return original(shell, player, ...)
            end
        end)
        J.wrap("npc_safety", "ProjectALife.AIFence", "remoteFinisher", function(original)
            return function(shell, player, ...)
                if S.guarded(shell, player) then shield(shell) return false end
                return original(shell, player, ...)
            end
        end)
        -- After a hit A-Life also turns the group on you, marks you as their attacker,
        -- reports you as a threat and panics them if shot: none of that for a protected NPC.
        J.wrap("npc_safety", "ProjectALife.ModuleCareful", "turnGroup", function(original)
            return function(actor, shell, player, ...)
                if S.protects(actor, player) then return false end
                return original(actor, shell, player, ...)
            end
        end)
        J.wrap("npc_safety", "ProjectALife.Perception", "noteAttacker", function(original)
            return function(uid, attacker, ms, kind, ...)
                if kind == "player" and guardedUid(uid, attacker) then return nil end
                return original(uid, attacker, ms, kind, ...)
            end
        end)
        J.wrap("npc_safety", "ProjectALife.SquadTactics", "reportThreat", function(original)
            return function(actor, threat, kind, ...)
                if kind == "player" and S.protects(actor, threat) then return nil end
                return original(actor, threat, kind, ...)
            end
        end)
        J.wrap("npc_safety", "ProjectALife.ModulePanic", "onShot", function(original)
            return function(record, shell, shooter, ...)
                if S.protects(record, shooter) then return nil end
                return original(record, shell, shooter, ...)
            end
        end)
        -- A-Life 1.5 only (older ones have no sparedFrom: nothing to hook, and no downed finisher that skips the rest)
        local healthSystem = J.resolve("ProjectALife.Health")
        if type(healthSystem) == "table" and type(healthSystem.sparedFrom) == "function" then
            J.wrap("npc_safety", "ProjectALife.Health", "sparedFrom", S.sparedWrap)
        end
        J.wrap("npc_safety", "ProjectALife.Health", "onEngineHit", function(original)
            return function(shell, wielder, ...)
                local at = S.shielded[shell]
                if (at and J.nowMs() - at <= S.windowMs) or S.guarded(shell, wielder) then return nil end
                return original(shell, wielder, ...)
            end
        end)
    end,
}

-- Our button's state, told to the server (player mod data isn't shared automatically).
J.command("npcSafety", function(player, args)
    local _, data = J.call(player, "getModData")
    if type(data) == "table" and type(args) == "table" then data.jimmySafety = args.on == true end
end)

return S
