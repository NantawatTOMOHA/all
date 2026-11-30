-- Expeditions (v0.3): outposts send real garrison members out, and they come back.
-- See docs/design.md "Step 2: expeditions".
--
--   Leave   while no player is within 120 tiles of the outpost, a few *dormant*
--           garrison members (never below the preset's garrison minimum) are
--           snapshotted, removed from the actor registry, and become an off-screen
--           ledger squad tagged homeOutpostId. Size by mission and faction (E.partySize),
--           the fittest and best-armed first (E.pick), never more than a third of the
--           garrison away; the interval comes from the preset; holdouts send nobody.
--   Out     A-Life tasks the squad like any other (scavenge, patrol, ...). It can
--           be met, fought and killed, but not retired for its faction's season.
--   Return  after 6-24 game hours it routes home. On arrival the survivors'
--           snapshotted records are recreated (same uid, identity, gear, post), so
--           the same people are back. The dead stay dead.
--   Replace A-Life's outpost squads (spawned from nothing, never saved, never back)
--           are switched off for sites we manage (OutpostDirector.squadCap -> 0).
-- Everything runs on the server (or in single player).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Fight"
local J = ProjectALifeJimmy

local E = { KEY = "ProjectALifeJimmy.Expeditions", ready = false, playerClear = 120,
    tripHours = { scavenge = { 12, 24 }, patrol = { 6, 12 } }, giveUpHours = 96,
    metrics = { left = 0, returned = 0, lost = 0, members = 0, died = 0 } }
J.Expeditions = E

local function enabled() return E.ready and J.enabled("expeditions") end

function E.data()
    local data = ModData.getOrCreate(E.KEY)
    data.out = type(data.out) == "table" and data.out or {}
    data.nextAt = type(data.nextAt) == "table" and data.nextAt or {}
    data.supplies = type(data.supplies) == "table" and data.supplies or {}
    return data
end

local hash01 = J.hash01

local function copy(value, depth)
    if type(value) ~= "table" or (depth or 0) > 12 then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v, (depth or 0) + 1) end
    return out
end

local function distance2(ax, ay, bx, by)
    local dx, dy = (tonumber(ax) or 0) - (tonumber(bx) or 0), (tonumber(ay) or 0) - (tonumber(by) or 0)
    return dx * dx + dy * dy
end

local function presetOf(site)
    local presets = ProjectALife and ProjectALife.OutpostPresets
    if presets == nil or type(presets.get) ~= "function" or type(site) ~= "table" then return nil end
    local ok, preset = pcall(presets.get, site.presetId)
    return ok and type(preset) == "table" and preset or nil
end

-- Sites whose squads we run: not crewed, not scripted, and the preset sends squads.
function E.managed(site)
    local preset = presetOf(site)
    if preset == nil or preset.fixedSite == true or type(preset.garrison) ~= "table" or preset.garrison.crew == true then
        return nil
    end
    local squad = type(preset.squad) == "table" and preset.squad or nil
    local size = squad and type(squad.size) == "table" and squad.size or nil
    if size == nil or (tonumber(size.max) or 0) <= 0 then return nil end
    return preset
end

local function playerPositions()
    local list = {}
    local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local okSize, size = J.call(players, "size")
    if okSize and size > 0 then
        for i = 0, size - 1 do list[#list + 1] = players:get(i) end
    elseif type(getSpecificPlayer) == "function" then
        for i = 0, 3 do local p = getSpecificPlayer(i); if p then list[#list + 1] = p end end
    end
    local result = {}
    for _, p in ipairs(list) do
        local okX, x = J.call(p, "getX")
        local okY, y = J.call(p, "getY")
        if okX and okY then result[#result + 1] = { x = x, y = y } end
    end
    return result
end

local function playerNear(x, y, radius, players)
    for _, p in ipairs(players) do
        if distance2(x, y, p.x, p.y) <= radius * radius then return true end
    end
    return false
end

-- Garrison records of a site: alive ones, and the dormant ones that could leave.
function E.garrison(siteId)
    local alive, dormant = 0, {}
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil or type(actors.each) ~= "function" then return alive, dormant end
    local tag = "outpost:" .. tostring(siteId)
    pcall(actors.each, function(record)
        local memory = type(record.memory) == "table" and record.memory or nil
        if memory and memory.encounter == tag and record.lifecycle ~= "dead" then
            alive = alive + 1
            if record.lifecycle == "dormant" then dormant[#dormant + 1] = record end
        end
    end)
    table.sort(dormant, function(a, b) return tostring(a.uid) < tostring(b.uid) end)
    return alive, dormant
end

local function outFrom(siteId)
    local n = 0
    for _, trip in pairs(E.data().out) do if type(trip) == "table" and trip.siteId == siteId then n = n + 1 end end
    return n
end

local function between(range, r)
    local lo, hi = tonumber(range and range[1] or range and range.min) or 1, tonumber(range and range[2] or range and range.max) or 1
    return lo + (hi - lo) * r
end

local function factionLabel(factionId)
    local catalog = ProjectALife and ProjectALife.Catalog
    local ok, faction = false, nil
    if catalog and type(catalog.faction) == "function" then ok, faction = pcall(catalog.faction, factionId) end
    local name = ok and type(faction) == "table" and type(faction.general) == "table" and faction.general.name or nil
    return name or tostring(factionId)
end

-- Recreate snapshotted garrison records (the returning people), with their current health.
local function restore(snapshots, healthBySeed, hours)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil or type(actors.create) ~= "function" then return 0 end
    local restored = 0
    for _, snap in ipairs(snapshots) do
        -- their seed on the road: A-Life's own (identitySeed, else the uid); "jimmy:<uid>" before 0.4.1 (still matched)
        local own = snap.memory and snap.memory.identitySeed
        local seed = own or tostring(snap.uid)
        local health = healthBySeed and healthBySeed[seed]
        if health == nil and own == nil and healthBySeed then health = healthBySeed["jimmy:" .. tostring(snap.uid)] end
        if healthBySeed == nil or health ~= nil then
            local memory = copy(snap.memory or {})
            if type(memory.shellState) == "table" and tonumber(health) then
                memory.shellState.health = tonumber(health) * (tonumber(memory.shellState.maximumHealth) or 100) / 100
            end
            memory.dormantSinceHours = hours
            local spec = { uid = snap.uid, operationId = "jimmy:return:" .. tostring(snap.uid) .. ":" .. tostring(math.floor(hours * 100)),
                fingerprint = "jimmy:return:" .. tostring(snap.uid), profileId = snap.profileId, factionId = snap.factionId,
                worldPosition = copy(snap.worldPosition), activity = snap.activity, intent = snap.intent, memory = memory }
            local record = J.createActor(spec, snap.generation)
            if record == nil then
                spec.uid = nil
                spec.operationId = spec.operationId .. ":new"
                record = actors.create(spec)
            end
            if record ~= nil then restored = restored + 1 end
        end
    end
    return restored
end

-- How many go: by mission (patrol 2, scavenge 2-3), one more for factions that aren't
-- peaceable, at most 2 for peaceable ones; within the preset's squad size; never below the
-- garrison minimum at home, nor more than a third of the garrison away at once.
E.sizes = { patrol = { 2, 2 }, scavenge = { 2, 3 } }
E.awayShare, E.hurtBelow = 1 / 3, 50

local function peaceable(factionId)
    local catalog = ProjectALife and ProjectALife.Catalog
    local ok, faction = false, nil
    if catalog and type(catalog.faction) == "function" then ok, faction = pcall(catalog.faction, factionId) end
    return ok and type(faction) == "table" and type(faction.spawn) == "table" and faction.spawn.peaceable == true
end

function E.partySize(site, preset, mission, alive, dormantCount, r)
    local range = E.sizes[mission] or { 2, 2 }
    local want = range[1] + math.floor((tonumber(r) or 0) * (range[2] - range[1] + 1))
    if peaceable(site.factionId) then want = math.min(want, 2) else want = want + 1 end
    local lo, hi = math.floor(tonumber(preset.squad.size.min) or 1), math.floor(tonumber(preset.squad.size.max) or 2)
    want = math.max(lo, math.min(hi, want))
    local keep = math.max(1, math.floor(tonumber(preset.garrison.min) or 1))
    local away = 0
    for _, trip in pairs(E.data().out) do
        if type(trip) == "table" and trip.siteId == site.id then away = away + #(trip.records or {}) end
    end
    local share = math.floor((alive + away) * E.awayShare) - away
    want = math.min(want, alive - keep, dormantCount, share)
    if want < 1 then return 0, share < 1 and "enough_away" or "too_few_spare" end
    return want
end

-- The fittest and best-armed go; anyone under half health stays home.
function E.pick(dormant, want)
    local fight = J.FightService
    local rows = {}
    for _, record in ipairs(dormant) do
        local memory = type(record.memory) == "table" and record.memory or {}
        local state = type(memory.shellState) == "table" and memory.shellState or nil
        local health = state and tonumber(state.health) or 100
        if state and tonumber(state.maximumHealth) and state.maximumHealth > 0 then health = health * 100 / state.maximumHealth end
        if health >= E.hurtBelow then
            local weapon = type(memory.jimmyWeapon) == "table" and memory.jimmyWeapon.fullType or nil
            local score = fight and fight.score({ profileId = record.profileId, weapon = weapon }) or 3
            rows[#rows + 1] = { record = record, value = health * score }
        end
    end
    table.sort(rows, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        return tostring(a.record.uid) < tostring(b.record.uid)
    end)
    local out = {}
    for i = 1, math.min(want, #rows) do out[i] = rows[i].record end
    return out
end

-- Send an expedition out of a site now. Returns the squad id, or nil and why.
function E.depart(site, hours, players, force)
    local data = E.data()
    local preset = E.managed(site)
    local squads, actors, roads = ProjectALife.SquadLedger, ProjectALife.ActorRegistry, ProjectALife.RoadGraph
    if preset == nil then return nil, "no_expeditions_from_this_type" end
    if site.state ~= "garrisoned" then return nil, "not_garrisoned" end
    if squads == nil or actors == nil or type(squads.create) ~= "function" or type(actors.remove) ~= "function" then
        return nil, "unavailable"
    end
    if not force and playerNear(site.x, site.y, E.playerClear, players) then return nil, "player_near" end
    local maxOut = math.max(1, math.floor(tonumber(preset.squad.maxLive) or 1))
    if outFrom(site.id) >= maxOut then return nil, "already_out" end
    local alive, dormant = E.garrison(site.id)
    local r = hash01(site.id .. ":size:" .. math.floor(hours))

    -- Mission from the preset's task weights (hunt waits for verified grudges: patrol).
    local weights = type(preset.squad.taskWeights) == "table" and preset.squad.taskWeights or {}
    local scav, patrol = tonumber(weights.scavenge) or 0, (tonumber(weights.patrol) or 0) + (tonumber(weights.hunt) or 0)
    local mission = (scav + patrol) > 0 and hash01(site.id .. ":mission:" .. math.floor(hours)) * (scav + patrol) < scav
        and "scavenge" or "patrol"

    local want, why = E.partySize(site, preset, mission, alive, #dormant, r)
    if want < 1 then return nil, why end
    local chosen = E.pick(dormant, want)
    if #chosen < 1 then return nil, "all_hurt" end

    local snapshots, members = {}, {}
    for index = 1, #chosen do
        local record = chosen[index]
        local memory = type(record.memory) == "table" and record.memory or {}
        local state = type(memory.shellState) == "table" and memory.shellState or nil
        local health = state and tonumber(state.health) or 100
        if state and tonumber(state.maximumHealth) and state.maximumHealth > 0 then health = health * 100 / state.maximumHealth end
        snapshots[#snapshots + 1] = { uid = record.uid, profileId = record.profileId, factionId = record.factionId,
            worldPosition = copy(record.worldPosition), activity = record.activity, intent = record.intent, memory = copy(memory) }
        members[#members + 1] = { profileId = record.profileId, health = health,
            identitySeed = memory.identitySeed or tostring(record.uid), shellState = copy(state), name = memory.name }
    end
    local node = roads and type(roads.nearest) == "function" and roads.nearest(site.x, site.y) or nil
    local squad = squads.create({ name = factionLabel(site.factionId) .. " expedition", factionId = site.factionId,
        x = site.x, y = site.y, nodeId = node, homeNodeId = node, homeOutpostId = site.id, members = members,
        decisionDueHours = hours, foundedHours = hours })
    if squad == nil then return nil, "squad_cap" end
    -- Only now take them out of the garrison; anyone we can't remove stays home.
    local left, kept = {}, {}
    for index, snap in ipairs(snapshots) do
        local fresh = actors.read and actors.read(snap.uid) or nil
        if fresh ~= nil and fresh.lifecycle == "dormant" and actors.remove(fresh.uid, fresh.revision, "expedition") then
            snap.generation = fresh.generation   -- (made again at it on the way back: J.createActor)
            left[#left + 1] = snap
            kept[#kept + 1] = members[index]
        end
    end
    if #left == 0 then
        squads.remove(squad.id, squad.revision, "expedition_cancelled")
        return nil, "members_busy"
    end
    -- (and no gear record: A-Life 1.5 seeds one as a squad is made, Evolution.onCreate; ours keep none, Features/Ownership,
    -- whose step hook doesn't reach a squad A-Life isn't stepping)
    if #left < #members or squad.evo ~= nil then
        squads.update(squad.id, squad.revision, function(q)
            if #left < #members then q.members = kept end
            q.evo = nil
        end)
    end
    local length = E.tripHours[mission]
    local trip = { siteId = site.id, mission = mission, departedHours = hours, returnAt = hours + between(length, r),
        records = left, startSupplies = tonumber(squad.supplies) or 35 }
    data.out[squad.id] = trip
    local interval = type(preset.squad.intervalHours) == "table" and preset.squad.intervalHours or { min = 6, max = 12 }
    data.nextAt[site.id] = hours + between(interval, hash01(site.id .. ":next:" .. math.floor(hours)))
    E.metrics.left = E.metrics.left + 1
    E.metrics.members = E.metrics.members + #left
    J.log(string.format("expeditions: %d left outpost %s (%s, %s) to %s, back in about %d hours (%s)", #left, tostring(site.id),
        tostring(site.presetId), tostring(site.factionId), mission, math.floor(trip.returnAt - hours), tostring(squad.id)))
    J.emit("expeditionLeft", { siteId = site.id, squadId = squad.id, count = #left, mission = mission })
    return squad.id
end

-- Route an expedition home (as A-Life's assignTask would).
local function sendHome(q, site, hours)
    local squads, roads = ProjectALife.SquadLedger, ProjectALife.RoadGraph
    if roads == nil or type(roads.nearest) ~= "function" or type(roads.route) ~= "function" then return false end
    local dest = roads.nearest(site.x, site.y)
    local nodes = type(roads.nodes) == "table" and roads.nodes or {}
    local from = (q.nodeId ~= nil and nodes[q.nodeId] ~= nil) and q.nodeId or roads.nearest(q.x, q.y)
    if dest == nil or from == nil then return false end
    local route = from == dest and { from } or roads.route(from, dest)
    if type(route) ~= "table" or #route == 0 then return false end
    local legs = {}
    for index = 2, #route do legs[#legs + 1] = route[index] end
    return squads.update(q.id, q.revision, function(s)
        s.task = { kind = "travel", label = "returning to " .. tostring(site.id), dest = dest, jimmyReturn = site.id,
            assignedHours = hours, untilHours = hours + 48 }
        s.route = legs
        s.legFrom = from
        s.legStartedHours = hours
        s.legHours = nil
        if #legs == 0 then s.nodeId = from; s.decisionDueHours = hours + 1 end
    end) ~= nil
end

-- The expedition is back (or forced home): recreate the survivors at their posts.
function E.returnHome(squadId, trip, q, site, hours)
    local data = E.data()
    local healthBySeed = {}
    for _, member in ipairs(q.members or {}) do
        if member.identitySeed ~= nil then healthBySeed[member.identitySeed] = tonumber(member.health) or 100 end
    end
    local restored = restore(trip.records or {}, healthBySeed, hours)
    local died = #(trip.records or {}) - restored
    local gained = math.max(0, (tonumber(q.supplies) or 0) - (tonumber(trip.startSupplies) or 0))
    data.supplies[site.id] = (tonumber(data.supplies[site.id]) or 0) + gained
    ProjectALife.SquadLedger.remove(q.id, q.revision, "expedition_returned")
    data.out[squadId] = nil
    E.metrics.returned = E.metrics.returned + 1
    E.metrics.died = E.metrics.died + math.max(0, died)
    J.log(string.format("expeditions: %d back at outpost %s from %s%s, +%d supplies", restored, tostring(site.id),
        tostring(trip.mission), died > 0 and string.format(" (%d didn't make it)", died) or "", math.floor(gained)))
    J.emit("expeditionReturned", { siteId = site.id, count = restored, died = died, supplies = gained })
    return restored
end

-- The saved memory of the expedition member A-Life is about to bring on the map (squad, member index), or nil (not one of
-- ours). Matched by seed, as restore matches the survivors (the squad's list loses its dead between renders); without an
-- index, by the stand-in's own memory.
function E.savedFor(squad, index, memory)
    local trip = type(squad) == "table" and squad.id ~= nil and E.data().out[squad.id] or nil
    if type(trip) ~= "table" then return nil end
    local member = index ~= nil and type(squad.members) == "table" and squad.members[index] or nil
    local seed = type(member) == "table" and member.identitySeed or (type(memory) == "table" and memory.identitySeed) or nil
    if seed == nil then return nil end
    for _, snap in ipairs(trip.records or {}) do
        local own = type(snap.memory) == "table" and snap.memory.identitySeed or nil
        if (own or tostring(snap.uid)) == seed or (own == nil and "jimmy:" .. tostring(snap.uid) == seed) then return snap.memory end
    end
    return nil
end

-- An expedition member brought on the map is a new record each time (RenderProtocol.memoryFor), with a name A-Life drew
-- from its new uid and nobody met: the body stays A-Life's stand-in (its own uid; the saved record is made again at the
-- outpost, matched by seed) and only carries who they are (J.carryIdentity).
-- (RenderProtocol.refreshTask asks memoryFor again for members already on the map, renderedUids[index], and keeps only
-- task fields: nothing to carry there.)
function E.carryIdentity(squad, index, memory)
    if type(squad.renderedUids) == "table" and squad.renderedUids[index] ~= nil then return false end
    local saved = E.savedFor(squad, index, memory)
    if saved == nil or not J.carryIdentity(memory, saved) then return false end
    E.metrics.identities = (E.metrics.identities or 0) + 1
    return true
end

-- A stand-in coming off the map: who they introduced themselves to and their newer opinion and talk rows go into the
-- saved copy (J.learnIdentity). true when it changed.
function E.learnFrom(memory)
    if type(memory) ~= "table" or memory.squadId == nil then return false end
    local saved = E.savedFor({ id = memory.squadId }, nil, memory)
    if saved == nil or not J.learnIdentity(saved, memory) then return false end
    E.metrics.learnt = (E.metrics.learnt or 0) + 1
    return true
end

-- The wrap of ActorRegistry.remove: A-Life's release removes a stand-in with "render_out" (after putting it away).
function E.removeHook(original)
    return function(uid, revision, reason, ...)
        local reg = ProjectALife and ProjectALife.ActorRegistry
        local before = reason == "render_out" and enabled() and reg ~= nil and type(reg.read) == "function" and reg.read(uid) or nil
        local removed, why = original(uid, revision, reason, ...)
        if removed == true and type(before) == "table" and before.lifecycle ~= "dead" then
            local ok, err = pcall(E.learnFrom, before.memory)
            if not ok then J.log("expeditions: keeping what a member learnt failed: " .. tostring(err)) end
        end
        return removed, why
    end
end

-- One of this player's own expeditions: from an outpost of one of their own factions.
function E.mine(squadId, key)
    local trip = squadId ~= nil and key ~= nil and E.data().out[squadId] or nil
    local sites = ProjectALife and ProjectALife.OutpostRegistry
    local site = type(trip) == "table" and sites ~= nil and type(sites.read) == "function" and sites.read(trip.siteId) or nil
    if type(site) ~= "table" or site.factionId == nil then return false end
    for _, id in ipairs(J.ownFactionIds(key, J.isMultiplayer() and J.factionOfKey(key) or nil)) do
        if id == site.factionId then return true end
    end
    return false
end

J.addTrip("expeditions", { onTrip = function(squadId) return squadId ~= nil and E.data().out[squadId] ~= nil end,
    savedFor = E.savedFor, mine = E.mine })

-- Let a squad whose outpost is gone carry on as an ordinary squad.
local function strand(q, hours)
    ProjectALife.SquadLedger.update(q.id, q.revision, function(s)
        s.homeOutpostId = nil
        s.task = { kind = "idle", label = "idle" }
        s.route = {}
        s.decisionDueHours = hours
    end)
end

function E.tick(hours)
    local data = E.data()
    local sites, squads = ProjectALife.OutpostRegistry, ProjectALife.SquadLedger
    if sites == nil or squads == nil or type(sites.list) ~= "function" or type(squads.read) ~= "function" then return end
    local players = playerPositions()

    -- Expeditions already out.
    for squadId, trip in pairs(data.out) do
        local q = type(trip) == "table" and squads.read(squadId) or nil
        local site = type(trip) == "table" and sites.read(trip.siteId) or nil
        if q == nil or q.state == "wiped" then
            data.out[squadId] = nil
            E.metrics.lost = E.metrics.lost + 1
            J.log(string.format("expeditions: the %s party from %s never came back", tostring(trip and trip.mission), tostring(trip and trip.siteId)))
            J.emit("expeditionLost", { siteId = trip and trip.siteId, squadId = squadId })
        elseif site == nil or site.state == "expired" then
            data.out[squadId] = nil
            strand(q, hours)
            J.log(string.format("expeditions: %s has no outpost to go back to; carrying on as a squad", tostring(squadId)))
        elseif q.state == "offline" then
            local task = type(q.task) == "table" and q.task or {}
            if task.jimmyReturn == site.id then
                if (type(q.route) ~= "table" or #q.route == 0) and q.nodeId == task.dest then
                    E.returnHome(squadId, trip, q, site, hours)
                end
            elseif hours >= (tonumber(trip.returnAt) or 0) then
                if not sendHome(q, site, hours) and hours - (tonumber(trip.departedHours) or hours) > E.giveUpHours then
                    data.out[squadId] = nil
                    strand(q, hours)
                end
            end
        end
    end

    -- New expeditions.
    local okList, list = pcall(sites.list)
    for _, site in ipairs(okList and type(list) == "table" and list or {}) do
        if site.state == "garrisoned" and E.managed(site) and hours >= (tonumber(data.nextAt[site.id]) or 0) then
            if data.nextAt[site.id] == nil then
                -- First sight: stagger, so every outpost doesn't leave at once.
                data.nextAt[site.id] = hours + 1 + hash01(site.id .. ":first") * 6
            else
                local _, why = E.depart(site, hours, players, false)
                if why == "too_few_spare" or why == "already_out" then data.nextAt[site.id] = hours + 2 end
            end
        end
    end
end

-- ---------------------------------------------------------------- debug (admin)
local function hereOf(player)
    local okX, x = J.call(player, "getX")
    local okY, y = J.call(player, "getY")
    if okX and okY then return x, y end
    return nil
end

-- A debug answer to the admin (key, arguments): in their language, and in the log.
local function say(player, key, ...)
    J.notice(player, key, ...)
    J.log("expeditions debug: " .. J.t(key, ...))
end

local function nearestSite(x, y)
    local sites = ProjectALife.OutpostRegistry
    local best, bestD
    for _, site in ipairs(sites and sites.list() or {}) do
        if site.state ~= "expired" then
            local d = distance2(x, y, site.x, site.y)
            if bestD == nil or d < bestD then best, bestD = site, d end
        end
    end
    return best
end

E.debug = {
    -- Send an expedition from the nearest outpost now. Only dormant (off-screen) members can leave.
    send = function(player)
        local x, y = hereOf(player)
        local site = x and nearestSite(x, y)
        if site == nil then return say(player, "IGUI_ALJ_Expeditions_NoOutposts") end
        local squadId, why = E.depart(site, J.worldHours(), playerPositions(), true)
        if squadId then say(player, "IGUI_ALJ_Expeditions_Left", squadId, site.id)
        else say(player, "IGUI_ALJ_Expeditions_NoExpedition", site.id, tostring(why),
            why == "too_few_spare" and J.t("IGUI_ALJ_Expeditions_TooFewHint") or "") end
    end,
    -- Every expedition from the nearest outpost is back now.
    recall = function(player)
        local x, y = hereOf(player)
        local site = x and nearestSite(x, y)
        if site == nil then return say(player, "IGUI_ALJ_Expeditions_NoOutposts") end
        local back, people = 0, 0
        for squadId, trip in pairs(E.data().out) do
            local q = type(trip) == "table" and trip.siteId == site.id and ProjectALife.SquadLedger.read(squadId) or nil
            if q ~= nil and q.state == "offline" then
                back = back + 1
                people = people + E.returnHome(squadId, trip, q, site, J.worldHours())
            end
        end
        say(player, "IGUI_ALJ_Expeditions_Back", back, people, site.id)
    end,
}

local commands = {}
for name, fn in pairs(E.debug) do
    commands["expeditions_" .. name] = function(player, args)
        if not J.isAdminPlayer(player) then return J.notice(player, "IGUI_ALJ_AdminOnly") end
        fn(player, args)
    end
end

J.feature{
    id = "expeditions", option = "Expeditions_Enabled", default = true,
    commands = commands,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        local m, out = E.metrics, 0
        for _ in pairs(E.data().out) do out = out + 1 end
        return { expeditions_out = out, expeditions_left = delta("expeditions_left", m.left),
            expeditions_returned = delta("expeditions_returned", m.returned), expeditions_lost = delta("expeditions_lost", m.lost) }
    end,
    status = function(ctx)
        local lines, m = {}, E.metrics
        lines[1] = J.t("IGUI_ALJ_Expeditions_Status", enabled() and J.t("IGUI_ALJ_Status_On") or J.t("IGUI_ALJ_Status_Off", "Expeditions_Enabled"),
            m.left, m.returned, m.died, m.lost)
        local hours = J.worldHours()
        for squadId, trip in pairs(E.data().out) do
            if type(trip) == "table" and #lines < 10 then
                lines[#lines + 1] = J.t("IGUI_ALJ_Expeditions_Trip", squadId, tostring(trip.siteId),
                    tostring(trip.mission), #(trip.records or {}), math.max(0, math.floor((tonumber(trip.returnAt) or hours) - hours)))
            end
        end
        return { title = J.t("IGUI_ALJ_Expeditions_Title"), adminOnly = true, order = 72, lines = lines }
    end,
    install = function()
        -- A-Life's own outpost squads are replaced by expeditions on the sites we manage.
        J.wrap("expeditions", "ProjectALife.OutpostDirector", "squadCap", function(original)
            return function(site, preset, ...)
                if enabled() and E.managed(site) then return 0 end
                return original(site, preset, ...)
            end
        end)
        -- A-Life (1.3.14) deletes an off-screen squad whose faction is past its season (RenderProtocol.tick ->
        -- retireOutOfSeason). An expedition is garrison people on a trip, their records gone until they're back, from
        -- an outpost we keep past its season: it always comes home. (The brief A-Life passes has no homeOutpostId:
        -- our trip list says which squads are ours.)
        J.wrap("expeditions", "ProjectALife.RenderProtocol", "retireOutOfSeason", function(original)
            return function(brief, ...)
                if enabled() and type(brief) == "table" and brief.id ~= nil and E.data().out[brief.id] ~= nil then
                    return false
                end
                return original(brief, ...)
            end
        end)
        if J.resolve("ProjectALife.ActorRegistry.remove") ~= nil then
            J.wrap("expeditions", "ProjectALife.ActorRegistry", "remove", E.removeHook)
        end
        J.wrap("expeditions", "ProjectALife.RenderProtocol", "memoryFor", function(original)
            return function(squad, index, ...)
                local memory = original(squad, index, ...)
                if enabled() and type(memory) == "table" then
                    local ok, err = pcall(E.carryIdentity, squad, index, memory)
                    if not ok then J.log("expeditions: carrying a member's identity failed: " .. tostring(err)) end
                    -- (marked as one of ours, relayed to the machine running them: J.oursToRun, A-Life 1.5's routines)
                    if type(squad) == "table" and squad.id ~= nil and E.data().out[squad.id] ~= nil then memory.jimmyTrip = "expeditions" end
                end
                return memory
            end
        end)
    end,
}

if Events ~= nil then
    if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(function() E.ready = true end) end
    if Events.EveryTenMinutes then
        Events.EveryTenMinutes.Add(function()
            if not enabled() or not J.isAuthority() then return end
            local ok, err = pcall(E.tick, J.worldHours())
            if not ok then J.log("expeditions tick failed: " .. tostring(err)) end
        end)
    end
end

return E
