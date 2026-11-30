-- Ownership (A-Life 1.5): people our features run (J.oursToRun: residents, our followers and captives, our traders and
-- refugees, our mission and expedition parties) stay under our rules where A-Life 1.5 brought routines of its own for
-- everyone else. Each hook is put in only where its A-Life function exists; on 1.4.6 none does and nothing is installed.
--   Evolution     Evolution.groupOf hands an actor its group's (or, with evo2_solo, its own) gear record, which swaps
--                 guns and clothes as they spawn (applyPlan), adds guns and free ammo (EvolutionLive), re-dresses them,
--                 books loot and shifts how they fight, scavenge and take cover. For ours it answers nil: their kit is the
--                 one we gave them. Our party squads get no record (Evolution.init refuses them: offline power scale,
--                 the dry-squad trip home and the patrol shift all read it), and one made as the squad was founded
--                 (SquadLedger.create's onCreate, before the feature knows the squad id) goes at its first offline step.
--                 Our followers on a short order keep theirs: they are A-Life's people, only walking with a player.
--   Day trips     NpcPurpose (DecisionLoop, before the old roaming) runs trips, patrols and scavenging for anyone with no
--                 stance or stance "route": our traders, refugees and followers between our orders. Purpose.free says no
--                 for ours, so they fall through to the roaming they had on 1.4.6 (or the module that moves them).
--   Side jobs     TaskDirector.eligible picks side-job givers and receivers, and ActivityLife asks it before a rest or
--                 mess window; a giver is walked to the player (orderedTo follow) with four times its health for hours.
--                 It says no for ours ("jimmy"); so do the job board's giver check (TaskBoard.giverOk: a side job offered
--                 in conversation) and the walk-up offer's (FollowBOffers.giverOk), for a side-job mark set before.
--   Tower war     the day-365 endgame retires everyone within 150 tiles of the Louisville tower but companions and party
--                 groups (TowerWarWorld.companion), and later turns out intruders near it the same way. Ours count as
--                 companions there: spared, the way A-Life spares those.
--   Companions    every way A-Life 1.5 takes someone on as a player's companion (its companionRecruit command, the "Come
--                 with me" talk row, a talk tree's join, a captive's or a visitor's joining) goes through Companions.recruit,
--                 which also clears their stance. It refuses ours but a follower on a short order (reason "jimmy", with
--                 our line where A-Life shows the reason: CompanionClient.receive), and the talk row's gate
--                 (CompanionTalk.eligible) hides it for them: on the server always, on a client where our fields reached it
--                 (Relay: the NPCs that client runs). Unless the feature that runs them lets them go (J.companionAllowed:
--                 Residents, a resident of a base the player belongs to, CompanionAway.lua): then the recruit goes ahead
--                 past A-Life's candidate and reputation checks (its open recruit, as for a visitor who joins), and the
--                 row shows while A-Life's own cap for that player has room. Around each recruit let through it emits
--                 companionTaking / companionTaken (Core), so the feature saves what it needs and a follower's short
--                 order of ours goes (Friendlies).
-- Runs where A-Life runs these (its server/ Lua: the server, single player, and MP clients once a world starts).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local O = { metrics = { evolution = 0, squads = 0, stripped = 0, purpose = 0, tasks = 0, spared = 0, recruits = 0, allowed = 0 } }
J.Ownership = O

local function enabled() return J.enabled("ownership") end

-- Our people for Evolution and companions: anyone ours but a follower on a short order (O.keptKinds): they are A-Life's
-- people walking with a player for a few hours.
O.keptKinds = { resident = true, mission = true, visit = true, trip = true }
function O.keptOurs(actor)
    local why = J.oursToRun(actor)
    return why ~= nil and O.keptKinds[why] == true
end
O.evolutionOurs = O.keptOurs

-- A ledger squad that is one of our parties (q: the squad record; J.onTrip remembers the answer a moment).
function O.ourSquad(q)
    return type(q) == "table" and q.id ~= nil and J.onTrip(q.id)
end

-- Has NpcPurpose given this NPC a day of its own lately (an entry it touched within withinMs)? Its actors table keeps one
-- per NPC it ran (Purpose.actorOf, made only past Purpose.free; seenAt each decision). For the release check.
function O.purposeSeen(uid, nowMs, withinMs)
    local purpose = ProjectALife and ProjectALife.NpcPurpose
    local rec = type(purpose) == "table" and type(purpose.actors) == "table" and purpose.actors[uid] or nil
    if type(rec) ~= "table" then return false end
    local seen = tonumber(rec.seenAt)
    return seen == nil or (nowMs or J.nowMs()) - seen <= (withinMs or 60000)
end

function O.groupOfWrap(original)
    return function(actor, ...)
        if enabled() and O.keptOurs(actor) then
            O.metrics.evolution = O.metrics.evolution + 1
            return nil
        end
        return original(actor, ...)
    end
end

function O.initWrap(original)
    return function(q, ...)
        if enabled() and O.ourSquad(q) then
            O.metrics.squads = O.metrics.squads + 1
            return nil
        end
        return original(q, ...)
    end
end

-- (q is the squad A-Life's offline service is writing, inside its revision-checked update: clearing evo there is saved
-- with that write)
function O.stepWrap(original)
    return function(q, ...)
        if enabled() and O.ourSquad(q) then
            if q.evo ~= nil then
                q.evo = nil
                O.metrics.stripped = O.metrics.stripped + 1
            end
            return 0
        end
        return original(q, ...)
    end
end

function O.freeWrap(original)
    return function(actor, ...)
        if enabled() and J.oursToRun(actor) ~= nil then
            O.metrics.purpose = O.metrics.purpose + 1
            return false
        end
        return original(actor, ...)
    end
end

function O.eligibleWrap(original)
    return function(record, ...)
        if enabled() and J.oursToRun(record) ~= nil then
            O.metrics.tasks = O.metrics.tasks + 1
            return false, "jimmy"
        end
        return original(record, ...)
    end
end

function O.giverOkWrap(original)
    return function(record, ...)
        if enabled() and J.oursToRun(record) ~= nil then
            O.metrics.tasks = O.metrics.tasks + 1
            return false, "jimmy"
        end
        return original(record, ...)
    end
end

function O.companionWrap(original)
    return function(record, ...)
        if enabled() and J.oursToRun(record) ~= nil then
            O.metrics.spared = O.metrics.spared + 1
            return true
        end
        return original(record, ...)
    end
end

-- Companions.recruit(player, uid, opts): A-Life 1.5.0 ALifeCompanions.lua 527-568.
function O.recruitWrap(original)
    return function(player, uid, opts, ...)
        local reg = ProjectALife and ProjectALife.ActorRegistry
        local record = enabled() and reg ~= nil and type(reg.read) == "function" and reg.read(uid) or nil
        if record == nil then return original(player, uid, opts, ...) end
        local companions = ProjectALife and ProjectALife.Companions
        if O.keptOurs(record) then
            if not J.companionAllowed(record, player) then
                if type(companions) == "table" and type(companions.refuse) == "function" then
                    O.metrics.recruits = O.metrics.recruits + 1
                    return companions.refuse(player, "jimmy", uid)
                end
                return original(player, uid, opts, ...)
            end
            -- (one of ours that may go: past A-Life's candidate list and reputation gate; its other checks, its cap among them, hold)
            local open = {}
            for k, v in pairs(type(opts) == "table" and opts or {}) do open[k] = v end
            open.open = true
            opts = open
            O.metrics.allowed = O.metrics.allowed + 1
        end
        local ctx = { uid = uid, record = record, player = player, key = J.playerKey(player), saved = {} }
        J.emit("companionTaking", ctx)
        local ok, why = original(player, uid, opts, ...)
        if ok == true then J.emit("companionTaken", ctx) end
        return ok, why
    end
end

-- One of ours a feature lets go, as A-Life's talk row would have it less its candidate and reputation checks (Core
-- J.alifeCompanionRoom).
function O.mayJoin(record, player) return J.alifeCompanionRoom(record, player) end

function O.talkEligibleWrap(original)
    return function(ctx, ...)
        if enabled() and type(ctx) == "table" and O.keptOurs(ctx.record) then
            if not J.companionAllowed(ctx.record, ctx.player) then return false, "owned" end
            return O.mayJoin(ctx.record, ctx.player)
        end
        return original(ctx, ...)
    end
end

-- A-Life shows a refusal's reason word as it is ("Companion: jimmy"): ours gets its line instead, in its own note.
function O.clientReceiveWrap(original)
    return function(command, payload, ...)
        local client = ProjectALife and ProjectALife.CompanionClient
        if command == "companionResult" and type(payload) == "table" and payload.ok ~= true and payload.reason == "jimmy"
                and type(client) == "table" and type(client.note) == "function" then
            pcall(client.note, J.t("IGUI_ALJ_Ownership_CompanionRefused"), false)
            return true
        end
        return original(command, payload, ...)
    end
end

-- Put in every hook whose function exists (A-Life 1.5); J.NOTHING_TO_INSTALL when none does (A-Life 1.4.6: no status
-- line, no retries, and no feature marked missing for a function that release never had).
local function has(path) return type(J.resolve(path)) == "function" end
function O.install()
    local any = false
    if has("ProjectALife.Evolution.groupOf") then any = true J.wrap("ownership", "ProjectALife.Evolution", "groupOf", O.groupOfWrap) end
    if has("ProjectALife.Evolution.init") then any = true J.wrap("ownership", "ProjectALife.Evolution", "init", O.initWrap) end
    if has("ProjectALife.Evolution.step") then any = true J.wrap("ownership", "ProjectALife.Evolution", "step", O.stepWrap) end
    if has("ProjectALife.NpcPurpose.free") then any = true J.wrap("ownership", "ProjectALife.NpcPurpose", "free", O.freeWrap) end
    if has("ProjectALife.TaskDirector.eligible") then
        any = true
        J.wrap("ownership", "ProjectALife.TaskDirector", "eligible", O.eligibleWrap)
    end
    if has("ProjectALife.TaskBoard.giverOk") then any = true J.wrap("ownership", "ProjectALife.TaskBoard", "giverOk", O.giverOkWrap) end
    if has("ProjectALife.FollowBOffers.giverOk") then
        any = true
        J.wrap("ownership", "ProjectALife.FollowBOffers", "giverOk", O.giverOkWrap)
    end
    if has("ProjectALife.Companions.recruit") then any = true J.wrap("ownership", "ProjectALife.Companions", "recruit", O.recruitWrap) end
    if has("ProjectALife.CompanionTalk.eligible") then
        any = true
        J.wrap("ownership", "ProjectALife.CompanionTalk", "eligible", O.talkEligibleWrap)
    end
    if has("ProjectALife.CompanionClient.receive") then
        any = true
        J.wrap("ownership", "ProjectALife.CompanionClient", "receive", O.clientReceiveWrap)
    end
    if has("ProjectALife.TowerWarWorld.companion") then
        any = true
        J.wrap("ownership", "ProjectALife.TowerWarWorld", "companion", O.companionWrap)
    end
    if not any then return J.NOTHING_TO_INSTALL end
end

J.feature{
    id = "ownership",
    diag = function(delta, side)
        if side ~= "world" then return nil end
        return { evo_refused = delta("evo_refused", O.metrics.evolution), evo_squads = delta("evo_squads", O.metrics.squads),
            trips_refused = delta("trips_refused", O.metrics.purpose), tasks_refused = delta("tasks_refused", O.metrics.tasks),
            towerwar_spared = delta("towerwar_spared", O.metrics.spared), companions_refused = delta("companions_refused", O.metrics.recruits),
            companions_allowed = delta("companions_allowed", O.metrics.allowed) }
    end,
    install = function() return O.install() end,
}

return O
