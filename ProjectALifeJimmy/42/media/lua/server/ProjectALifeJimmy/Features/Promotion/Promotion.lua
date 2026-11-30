-- v0.1 #6: promote encounter crews a player interacts with into real squads.
-- An encounter crew exists only as a session event. When a player talks to or
-- fights one of its members, or is robbed by the crew, we turn the whole crew (memory.groupId) into a
-- SquadLedger squad that is already "rendered", with the live NPCs as its
-- renderedUids. From then on A-Life treats it like any squad it staged itself:
-- when players leave, RenderProtocol's release folds it into an off-screen
-- squad that travels, scavenges and is saved with the world.
--
-- The squad gets an idle task that lasts one game hour, so whatever the crew
-- was doing (a robbery, a fight) plays out before A-Life retasks it.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Promotion = { metrics = { promoted = 0, refused = {} } }
J.Promotion = Promotion

local function refuse(reason)
    Promotion.metrics.refused[reason] = (Promotion.metrics.refused[reason] or 0) + 1
    return nil, reason
end

local function factionLabel(factionId)
    local catalog = ProjectALife.Catalog
    local label
    pcall(function()
        local faction = catalog.faction(factionId)
        label = faction and ((faction.general and faction.general.name) or faction.name)
    end)
    return label or tostring(factionId or "Unknown")
end

-- Promoted squads currently in the ledger (not wiped).
function Promotion.promotedAlive()
    local ledger = ProjectALife.SquadLedger
    local count = 0
    pcall(function()
        for _, squad in ipairs(ledger.list() or {}) do
            if squad.state ~= "wiped" and type(squad.jimmyPromoted) == "table" then count = count + 1 end
        end
    end)
    return count
end

-- One of the raiders of A-Life 1.5's own mission ambushes (MissionService: each player's missions keep their ambush's
-- uids; their memory carries no mark of it). False wherever it isn't loaded (A-Life 1.4.6, an MP client).
function Promotion.ambushRaider(uid)
    local service = ProjectALife and ProjectALife.MissionService
    if uid == nil or type(service) ~= "table" or type(service.peekStore) ~= "function" then return false end
    local ok, store = pcall(service.peekStore)
    local players = ok and type(store) == "table" and store.byPlayer or nil
    for _, entry in pairs(type(players) == "table" and players or {}) do
        for _, mission in pairs(type(entry) == "table" and type(entry.missions) == "table" and entry.missions or {}) do
            local ambush = type(mission) == "table" and mission.ambush or nil
            for _, id in ipairs(type(ambush) == "table" and type(ambush.uids) == "table" and ambush.uids or {}) do
                if id == uid then return true end
            end
        end
    end
    return false
end

-- Why a record can't be promoted, or nil if it can.
-- A-Life 1.5 runs people of its own that a squad would retask away: companions (and one dismissed, waiting to be taken
-- back: companionKept), captives, a situation's cast, a fiesta's, a placed GM scene's, someone giving or doing a side
-- job (taskGiver; taskFrom: who gave it, the world, the player), and a mission ambush's raiders. Not someone on one of its
-- rest or mess windows (ActivityLife: taskActivity with life = true and no taskFrom), which any threat ends.
function Promotion.ineligible(record)
    if type(record) ~= "table" or type(record.memory) ~= "table" then return "no_record" end
    local m = record.memory
    if record.lifecycle == "dead" then return "dead" end
    if m.squadId ~= nil then return "already_squad" end
    if m.outpostId ~= nil or m.outpostSquadId ~= nil then return "outpost" end
    if m.sessionOnly == true then return "session_only" end
    if m.encounter == "raid" or m.encounter == "fullscale_raid" then return "raid" end
    if m.jimmyTrader ~= nil then return "trader" end   -- a visit (Features/Traders) owns them; a squad would be retasked away
    if m.companion ~= nil or m.companionKept ~= nil then return "companion" end
    if m.captive ~= nil then return "captive" end
    if m.situation ~= nil or m.fiesta ~= nil or m.gmPlace ~= nil then return "scripted" end
    if m.taskFrom ~= nil or m.taskGiver ~= nil then return "task" end
    if Promotion.ambushRaider(record.uid) then return "ambush" end
    return nil
end

-- Living members of record's crew (same groupId), leader first. excludeUid is
-- an NPC that has just been killed: the kill hook hands us its record from
-- before A-Life marked it dead, so it still reads as active.
function Promotion.crewOf(record, excludeUid)
    local actors = ProjectALife.ActorRegistry
    local groupId = record.memory.groupId
    if groupId == nil or actors == nil or type(actors.each) ~= "function" then
        if record.uid == excludeUid then return {} end
        return { record }
    end
    local crew = {}
    actors.each(function(other)
        local m = type(other.memory) == "table" and other.memory or nil
        if m ~= nil and m.groupId == groupId and other.uid ~= excludeUid
                and (other.lifecycle == "active" or other.lifecycle == "dormant")
                and Promotion.ineligible(other) == nil then
            crew[#crew + 1] = other
        end
    end)
    table.sort(crew, function(a, b)
        return (tonumber(a.memory.groupIndex) or 99) < (tonumber(b.memory.groupIndex) or 99)
    end)
    return crew
end

local function memberFor(record)
    local m = record.memory
    local state = type(m.shellState) == "table" and m.shellState or nil
    local health = 100
    if state ~= nil and tonumber(state.health) and tonumber(state.maximumHealth) and state.maximumHealth > 0 then
        health = state.health * 100 / state.maximumHealth
    end
    return { profileId = record.profileId, health = health,
        identitySeed = m.identitySeed or record.uid, shellState = state, name = m.name or record.name }
end

-- Turn record's crew into a rendered squad. Authority only. Returns the squad or nil, reason.
-- excludeUid: an NPC just killed, left out of the crew.
function Promotion.promote(record, player, reason, excludeUid)
    if not J.isAuthority() then return refuse("not_authority") end
    if not J.enabled("promotion") then return refuse("disabled") end
    local why = Promotion.ineligible(record)
    if why ~= nil then return refuse(why) end
    local ledger, actors = ProjectALife.SquadLedger, ProjectALife.ActorRegistry
    if ledger == nil or type(ledger.create) ~= "function" or type(ledger.update) ~= "function"
            or actors == nil or type(actors.update) ~= "function" then
        return refuse("api_missing")
    end
    -- Promoted crews may go past A-Life's founding cap (a new world fills it
    -- at once), up to our own limit of promoted squads alive at the same time.
    local maximum = ledger.settings and tonumber(ledger.settings.maximum)
    local overCap = maximum ~= nil and type(ledger.count) == "function" and ledger.count() >= maximum
    if overCap and Promotion.promotedAlive() >= (tonumber(J.opt("Promote_MaxExtra", 10)) or 10) then
        return refuse("promotion_limit")
    end

    local crew = Promotion.crewOf(record, excludeUid)
    if #crew == 0 then return refuse("no_living_members") end
    local limit = ledger.settings and tonumber(ledger.settings.membersMaximum) or 8
    while #crew > limit do table.remove(crew) end
    local members, uids, sx, sy = {}, {}, 0, 0
    for index, member in ipairs(crew) do
        members[index] = memberFor(member)
        uids[index] = member.uid
        local p = member.worldPosition or {}
        sx, sy = sx + (tonumber(p.x) or 0), sy + (tonumber(p.y) or 0)
    end
    local x, y = sx / #crew, sy / #crew
    local hours = J.worldHours()
    local graph = ProjectALife.RoadGraph
    local nodeId = graph and type(graph.nearest) == "function" and graph.nearest(x, y) or nil

    if overCap then ledger.settings.maximum = ledger.count() + 1 end
    local okCreate, squad, err = pcall(ledger.create, {
        name = factionLabel(record.factionId) .. " crew",
        factionId = record.factionId, partyKind = record.memory.partyKind,
        x = x, y = y, nodeId = nodeId, homeNodeId = nodeId, members = members,
        task = { kind = "idle", label = "idle", untilHours = hours + 1 },
        foundedHours = hours, decisionDueHours = hours + 1,
    })
    if overCap then ledger.settings.maximum = maximum end
    if not okCreate then return refuse("ledger_error") end
    if squad == nil then return refuse("ledger_" .. tostring(err)) end

    local who = J.playerKey(player) or "?"
    local rendered = ledger.update(squad.id, squad.revision, function(q)
        q.state = "rendered"
        q.renderedUids = uids
        q.stageHead = { x = x, y = y }
        q.jimmyPromoted = { by = who, reason = tostring(reason or "?"), atHours = hours }
    end)
    if rendered == nil then
        if type(ledger.remove) == "function" then pcall(ledger.remove, squad.id, squad.revision, "jimmy_promote_failed") end
        return refuse("ledger_update")
    end

    for index, member in ipairs(crew) do
        local fresh = (actors.read and actors.read(member.uid)) or member
        local ok = actors.update(fresh.uid, fresh.revision, function(r)
            r.memory.squadId = squad.id
            r.memory.groupId = squad.id
            r.memory.groupIndex = index
            r.memory.groupSize = #crew
            r.memory.groupRole = index == 1 and "leader" or "member"
            r.memory.persistent = true
            r.memory.jimmyPersistent = true
            r.memory.jimmyPromotedFrom = fresh.memory.groupId
        end)
        if ok == nil then J.log("promotion: could not retag " .. tostring(fresh.uid)) end
    end

    Promotion.metrics.promoted = Promotion.metrics.promoted + 1
    J.log(string.format("promoted %s '%s' (%d members, %s) after %s by %s", squad.id, rendered.name,
        #crew, tostring(record.factionId), tostring(reason), who))
    return rendered
end

local function consider(actor, player, reason)
    return Promotion.consider(actor, player, reason)
end

Promotion.lastLogged = {}

function Promotion.consider(actor, player, reason)
    local record = J.recordOf(actor)
    if type(record) ~= "table" or record.uid == nil then return end
    local excludeUid = reason == "kill" and record.uid or nil
    local ok, squad, why = pcall(Promotion.promote, record, player, reason, excludeUid)
    if not ok then J.log("promotion failed: " .. tostring(squad)) return end
    if squad == nil and why ~= "already_squad" then
        -- One line per crew and outcome per game minute, so a firefight doesn't flood the log.
        local crew = tostring(type(record.memory) == "table" and record.memory.groupId or record.uid)
        local stamp = crew .. ":" .. tostring(why)
        local now = J.worldHours()
        if (Promotion.lastLogged[stamp] or -1) + (1 / 60) < now then
            Promotion.lastLogged[stamp] = now
            J.log(string.format("promotion: %s by %s -> not promoted (%s), crew %s, faction %s", tostring(reason),
                tostring(J.playerKey(player) or "?"), tostring(why), crew, tostring(record.factionId)))
        end
    end
end

-- A fight or a kill (A-Life's Reputation hooks) promotes the crew. Not a kill A-Life 1.5 calls a robber kill (it answers
-- false, "robber"): its robbery still runs that crew (state keyed by the crew's groupId), and the robbery's own end
-- promotes them if they walk away (ModuleRobbery.finish, "released"). An aggressor kill or a self-defence hit (false,
-- "aggressor" / "self_defence") still promotes, as on 1.4.6: being promoted keeps a crew the player met in the world, it
-- isn't blame, and a crew that attacked the player is one worth keeping.
function Promotion.onFight(original, reason)
    return function(player, actor, ...)
        local a, b, c = original(player, actor, ...)
        if reason == "kill" and a == false and b == "robber" then
            Promotion.metrics.refused.robber_kill = (Promotion.metrics.refused.robber_kill or 0) + 1
        elseif J.opt("Promote_OnFight", true) == true then
            consider(actor, player, reason)
        end
        return a, b, c
    end
end

J.feature{
    id = "promotion", option = "Promote_Enabled",
    diag = function(delta, side)
        if side ~= "world" then return nil end
        return { promoted = delta("promoted", Promotion.metrics.promoted) }
    end,
    status = function(ctx)
        local refused = {}
        for reason, count in pairs(Promotion.metrics.refused) do refused[#refused + 1] = reason .. " " .. count end
        table.sort(refused)
        return { title = J.t("IGUI_ALJ_Promotion_Title"), adminOnly = true, order = 60, lines = {
            J.t("IGUI_ALJ_Promotion_Promoted", tostring(Promotion.metrics.promoted)),
            J.t("IGUI_ALJ_Promotion_NotPromoted", #refused > 0 and table.concat(refused, ", ") or J.t("IGUI_ALJ_Promotion_None")) } }
    end,
    commands = {
        -- From the client running an NPC's AI when it starts fighting a player
        -- (Engagement.lua). Only NPCs near the sender, so a client can't
        -- promote crews across the map.
        engaged = function(player, args)
            if type(args) ~= "table" or args.uid == nil then return end
            local registry = ProjectALife.ActorRegistry
            local record = registry and registry.read and registry.read(args.uid)
            local p = record and record.worldPosition
            if type(p) ~= "table" then return end
            local ok, px, py = pcall(function() return player:getX(), player:getY() end)
            if not ok or (p.x - px) ^ 2 + (p.y - py) ^ 2 > 80 * 80 then return end
            Promotion.consider(record, type(args.player) == "string" and args.player or player, "engaged")
        end,
    },
    install = function()
        J.on("talked", function(ctx) if ctx.record then consider(ctx.record, ctx.player, "talk") end end)
        J.wrap("promotion", "ProjectALife.Reputation", "onPlayerDamagedActor",
            function(original) return Promotion.onFight(original, "fight") end)
        J.wrap("promotion", "ProjectALife.Reputation", "onPlayerKilledActor",
            function(original) return Promotion.onFight(original, "kill") end)
        -- A robbery that ends with the crew walking away ("released"). Promoting at
        -- the end, not the start, keeps A-Life's robbery state (keyed by the crew's
        -- groupId) intact while it runs.
        J.wrap("promotion", "ProjectALife.ModuleRobbery", "finish", function(original)
            return function(state, reason, ...)
                local a, b, c = original(state, reason, ...)
                if reason == "released" and type(state) == "table" and J.opt("Promote_OnRobbery", true) == true then
                    local actors = ProjectALife.ActorRegistry
                    local leader = actors and actors.read and state.leaderUid and actors.read(state.leaderUid)
                    if leader ~= nil then consider(leader, state.player or state.playerKey, "robbery") end
                end
                return a, b, c
            end
        end)
    end,
}

-- Single player: Engagement.lua emits this directly instead of sending a command.
J.on("npcEngagedPlayer", function(record, player)
    Promotion.consider(record, player, "engaged")
end)

return Promotion
