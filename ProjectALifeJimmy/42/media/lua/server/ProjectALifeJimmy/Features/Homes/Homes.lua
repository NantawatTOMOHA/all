-- Homes (v0.2 step 1): squads join their faction's outposts.
-- See docs/design.md "Outposts: homes -> outposts -> settlements".
--
--   Reinforcements  A-Life's requestReinforcement is answered by any faction and
--                   nothing happens on arrival. We queue the request with the
--                   site's faction and send the nearest squad of that faction.
--   Going home      once per game hour, a non-nomad offline squad may head for a
--                   same-faction outpost with room (Homes_JoinChance, doubled
--                   when the garrison is under half strength).
--   Joining         an offline squad that reached the outpost's road node merges:
--                   the site goes back to "built" with a raised garrisonCount, so
--                   A-Life's own garrison wave spawns just the newcomers at the
--                   outpost's posts when a player is near. The squad leaves the
--                   ledger. Their profileIds are swapped into that wave, and the records
--                   it creates get their identity seeds, names and saved state back
--                   (so the same people arrive, not lookalikes).
--
--   Mixed homes     a small squad (3 or fewer) with no outpost of its own faction in
--                   reach may settle with a compatible faction instead (both peaceable,
--                   neither hostile nor wary of the other; Homes_Mixed): a lone nurse
--                   moving in with a family. They keep their own faction - A-Life spawns
--                   each person with their profile's faction and treats everyone at one
--                   outpost as friends. Half the usual chance.
--
-- Only non-crewed, non-scripted presets take joiners, up to min(16, garrison.max).
-- Everything runs on the server (or in single player).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local H = { KEY = "ProjectALifeJimmy.Homes", ready = false, scanEveryMs = 15000, nextScanMs = 0,
    requestHours = 72, hardCeiling = 16, maxRefusals = 3, waveBackoffHours = 1,
    metrics = { assigned = 0, answered = 0, joined = 0, members = 0, cancelled = 0, deferred = 0,
        swapped = 0, requests = 0, gaveUp = 0, founded = 0, queueFull = 0, returned = 0, dropped = {} },
    saidNoRoom = {} }
J.Homes = H

local function enabled() return H.ready and J.enabled("homes") end

H.mixed = { maxMembers = 3, chanceFactor = 0.5 }

-- May a squad of guestFaction join an outpost of hostFaction?
function H.compatible(guestFaction, hostFaction)
    if guestFaction == nil or hostFaction == nil then return false end
    if guestFaction == hostFaction then return true end
    if J.opt("Homes_Mixed", true) ~= true then return false end
    -- Never mix with our own player factions (residents, your people).
    if string.sub(tostring(guestFaction), 1, 6) == "jimmy_" or string.sub(tostring(hostFaction), 1, 6) == "jimmy_" then return false end
    local catalog, relations = ProjectALife and ProjectALife.Catalog, ProjectALife and ProjectALife.Relations
    if catalog == nil or relations == nil or type(catalog.faction) ~= "function" or type(relations.status) ~= "function" then return false end
    for _, id in ipairs({ guestFaction, hostFaction }) do
        local ok, faction = pcall(catalog.faction, id)
        if not ok or type(faction) ~= "table" or type(faction.spawn) ~= "table" or faction.spawn.peaceable ~= true then return false end
    end
    local guest = { uid = "jimmy:guest", factionId = guestFaction, memory = {} }
    local host = { uid = "jimmy:host", factionId = hostFaction, memory = {} }
    for _, pair in ipairs({ { guest, host }, { host, guest } }) do
        local ok, stance = pcall(relations.status, pair[1], pair[2])
        if not ok or stance == "hostile" or stance == "careful" then return false end
    end
    return true
end

function H.data()
    local data = ModData.getOrCreate(H.KEY)
    data.requests = type(data.requests) == "table" and data.requests or {}
    data.incoming = type(data.incoming) == "table" and data.incoming or {}
    data.joiners = type(data.joiners) == "table" and data.joiners or {}
    data.identities = type(data.identities) == "table" and data.identities or {}   -- siteId -> { { profileId, seed, name, personName, personFirst, personLast, introducedTo, state, hours } }
    data.considered = type(data.considered) == "table" and data.considered or {}
    data.refusals = type(data.refusals) == "table" and data.refusals or {}
    data.pending = type(data.pending) == "table" and data.pending or {}
    return data
end

-- Deterministic 0..1 from a string (djb2).
local hash01 = J.hash01
H.hash01 = hash01

function H.isNomad(squadId)
    local share = (tonumber(J.opt("Homes_NomadShare", 30)) or 30) / 100
    return hash01("nomad:" .. tostring(squadId)) < share
end

local function registry() return ProjectALife and ProjectALife.OutpostRegistry end
local function ledger() return ProjectALife and ProjectALife.SquadLedger end
local function graph() return ProjectALife and ProjectALife.RoadGraph end

-- Garrison ceiling for sites that can take joiners; nil for crewed or scripted presets.
function H.ceilingOf(site)
    local presets = ProjectALife and ProjectALife.OutpostPresets
    if type(site) ~= "table" or presets == nil or type(presets.get) ~= "function" then return nil end
    local ok, preset = pcall(presets.get, site.presetId)
    if not ok or type(preset) ~= "table" or preset.fixedSite == true or type(preset.garrison) ~= "table"
            or preset.garrison.crew == true then
        return nil
    end
    return math.max(1, math.min(H.hardCeiling, math.floor(tonumber(preset.garrison.max) or 8)))
end

-- Alive garrison members per site, counted the way A-Life does (encounter tag).
function H.garrisonCounts()
    local counts = {}
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil or type(actors.each) ~= "function" then return counts end
    pcall(actors.each, function(record)
        local memory = type(record.memory) == "table" and record.memory or nil
        local encounter = memory and memory.encounter
        if record.lifecycle ~= "dead" and type(encounter) == "string" and string.sub(encounter, 1, 8) == "outpost:" then
            local siteId = string.sub(encounter, 9)
            counts[siteId] = (counts[siteId] or 0) + 1
        end
    end)
    return counts
end

-- Members out on an expedition (ledger squads tagged with their home outpost) still
-- belong to it: their places are kept.
function H.awayCounts()
    local away = {}
    local squads = ledger()
    if squads == nil or type(squads.list) ~= "function" then return away end
    local ok, list = pcall(squads.list, true)
    for _, q in ipairs(ok and type(list) == "table" and list or {}) do
        if q.homeOutpostId ~= nil and q.state ~= "wiped" then
            away[q.homeOutpostId] = (away[q.homeOutpostId] or 0) + #(q.members or {})
        end
    end
    return away
end

local function pendingWave(siteId)
    local director = ProjectALife and ProjectALife.OutpostDirector
    local pending = director and type(director.state) == "table" and director.state.pendingGarrisons
    return type(pending) == "table" and pending[siteId] ~= nil
end

-- How many the site holds now (alive, or the target while our joiners wait to spawn),
-- or nil when it can't take joiners in its current state.
function H.baseOf(site, alive)
    if site.disabled == true then return nil end
    if site.state == "garrisoned" then return alive end
    if site.state == "built" and H.data().joiners[site.id] ~= nil then
        return math.max(alive, tonumber(site.garrisonCount) or alive)
    end
    return nil
end

local function incomingTo(siteId)
    local n = 0
    for _, entry in pairs(H.data().incoming) do
        if type(entry) == "table" and entry.siteId == siteId then n = n + (tonumber(entry.n) or 0) end
    end
    return n
end

-- Free places at a site, counting squads on their way in and members away on expeditions.
function H.roomAt(site, counts, away)
    local ceiling = H.ceilingOf(site)
    if ceiling == nil then return 0 end
    local base = H.baseOf(site, counts[site.id] or 0)
    if base == nil then return 0 end
    return ceiling - base - incomingTo(site.id) - ((away or H.awayCounts())[site.id] or 0)
end

local function distance2(ax, ay, bx, by)
    local dx, dy = (tonumber(ax) or 0) - (tonumber(bx) or 0), (tonumber(ay) or 0) - (tonumber(by) or 0)
    return dx * dx + dy * dy
end

-- Send a squad to a site along the road graph, as A-Life's assignTask would.
function H.assign(squad, site, hours, why)
    local roads, squads = graph(), ledger()
    if roads == nil or squads == nil or type(roads.nearest) ~= "function" or type(roads.route) ~= "function" then
        return false
    end
    local dest = roads.nearest(site.x, site.y)
    local nodes = type(roads.nodes) == "table" and roads.nodes or {}
    local from = (squad.nodeId ~= nil and nodes[squad.nodeId] ~= nil) and squad.nodeId or roads.nearest(squad.x, squad.y)
    if dest == nil or from == nil then return false end
    local route = from == dest and { from } or roads.route(from, dest)
    if type(route) ~= "table" or #route == 0 then return false end
    local legs = {}
    for index = 2, #route do legs[#legs + 1] = route[index] end
    local updated = squads.update(squad.id, squad.revision, function(q)
        q.task = { kind = "reinforce", label = "joining " .. tostring(site.id), dest = dest, outpostId = site.id,
            jimmyJoin = true, assignedHours = hours, untilHours = hours + 48 }
        q.route = legs
        q.legFrom = from
        q.legStartedHours = hours
        q.legHours = nil
        if #legs == 0 then
            q.nodeId = from
            q.decisionDueHours = hours + 1
        end
    end)
    if updated == nil then return false end
    H.data().incoming[squad.id] = { siteId = site.id, n = #(squad.members or {}), since = hours }
    H.metrics.assigned = H.metrics.assigned + 1
    J.log(string.format("homes: %s (%s, %d) heading to outpost %s (%s) [%s]", tostring(squad.name or squad.id),
        tostring(squad.factionId), #(squad.members or {}), tostring(site.id), tostring(site.presetId), why))
    return true
end

-- Let A-Life pick the squad's next task.
local function release(q, hours)
    local squads = ledger()
    if squads ~= nil and q ~= nil then
        squads.update(q.id, q.revision, function(s)
            s.task = { kind = "idle", label = "idle" }
            s.route = {}
            s.decisionDueHours = hours
        end)
    end
end

local function arrived(q)
    local task = q.task
    return q.state == "offline" and type(task) == "table" and task.jimmyJoin == true
        and (type(q.route) ~= "table" or #q.route == 0) and q.nodeId == task.dest
end

-- Remember who's joining a site, so the garrison wave brings back the same people
-- (their identity seed decides looks and voice; their name and saved state too). A member carrying A-Life 1.4's person
-- name or who they've told it to keeps those as well.
function H.rememberIdentities(siteId, members, n, hours)
    local list = H.data().identities[siteId] or {}
    for index = 1, n do
        local m = members[index]
        if type(m) == "table" and m.identitySeed ~= nil then
            list[#list + 1] = { profileId = tostring(m.profileId), seed = m.identitySeed, name = m.name,
                personName = type(m.personName) == "string" and m.personName ~= "" and m.personName or nil,
                personFirst = type(m.personFirst) == "string" and m.personFirst ~= "" and m.personFirst or nil,
                personLast = type(m.personLast) == "string" and m.personLast or nil,
                introducedTo = type(m.introducedTo) == "table" and m.introducedTo or nil,
                state = type(m.shellState) == "table" and m.shellState or nil, hours = hours }
        end
    end
    H.data().identities[siteId] = list
end

-- Put a kept identity's name and introductions on a record about to be created (A-Life 1.4). Runs before A-Life's
-- Names.assign, which keeps a personName already there: the person keeps the name the player knows (J.syncName: ours
-- first, else the person name they had), and whoever they'd told it to still knows them.
function H.carryName(memory, who)
    if type(who.personName) == "string" and who.personName ~= "" then
        memory.personName = who.personName
        if type(who.personFirst) == "string" and who.personFirst ~= "" then   -- (kept as A-Life drew them: a nickname isn't a last name)
            memory.personFirst, memory.personLast = who.personFirst, type(who.personLast) == "string" and who.personLast or ""
        else
            memory.personFirst, memory.personLast = J.splitName(who.personName)
        end
    end
    if type(who.introducedTo) == "table" then
        local met = type(memory.introducedTo) == "table" and memory.introducedTo or {}
        for key, known in pairs(who.introducedTo) do if known == true then met[tostring(key)] = true end end
        memory.introducedTo = met
    end
    J.syncName(memory, who.profileId)
    return true
end

-- A record about to be created for an outpost's garrison: give it the next waiting
-- joiner's identity (same profile). Returns true if it did.
function H.applyIdentity(spec)
    local memory = type(spec) == "table" and type(spec.memory) == "table" and spec.memory or nil
    if memory == nil then return false end
    local siteId = memory.outpostId
    if siteId == nil and type(memory.encounter) == "string" and string.sub(memory.encounter, 1, 8) == "outpost:" then
        siteId = string.sub(memory.encounter, 9)
    end
    local list = siteId and H.data().identities[siteId]
    if type(list) ~= "table" then return false end
    for index, who in ipairs(list) do
        if who.profileId == tostring(spec.profileId) then
            memory.identitySeed = who.seed
            if who.name then memory.name = who.name end
            if type(who.state) == "table" then memory.shellState = who.state end
            H.carryName(memory, who)
            table.remove(list, index)
            if #list == 0 then H.data().identities[siteId] = nil end
            H.metrics.identities = (H.metrics.identities or 0) + 1
            return true
        end
    end
    return false
end

-- Merge an incoming squad into its outpost once it has arrived (or now, if forced).
-- Returns true when it joined.
function H.merge(squadId, entry, hours, force)
    local data = H.data()
    local squads, sites = ledger(), registry()
    if squads == nil or sites == nil then return false end
    local q = squads.read(squadId)
    if q == nil or q.state == "wiped" or type(q.task) ~= "table" or q.task.jimmyJoin ~= true
            or q.task.outpostId ~= entry.siteId then
        data.incoming[squadId] = nil
        H.metrics.cancelled = H.metrics.cancelled + 1
        return false
    end
    if q.state ~= "offline" then return false end
    if not force and not arrived(q) then return false end
    local site = sites.read(entry.siteId)
    local counts = H.garrisonCounts()
    local alive = site and counts[site.id] or 0
    local ceiling = H.ceilingOf(site)
    local base = site and H.compatible(q.factionId, site.factionId) and H.baseOf(site, alive) or nil
    if site == nil or ceiling == nil or base == nil then
        data.incoming[squadId] = nil
        release(q, hours)
        H.metrics.cancelled = H.metrics.cancelled + 1
        J.log(string.format("homes: %s gave up joining %s (outpost gone or not taking people)", tostring(q.name), tostring(entry.siteId)))
        return false
    end
    if pendingWave(site.id) then
        H.metrics.deferred = H.metrics.deferred + 1
        return false
    end
    local members = q.members or {}
    local n = math.min(ceiling - base - (H.awayCounts()[site.id] or 0), #members)
    if n <= 0 then
        data.incoming[squadId] = nil
        release(q, hours)
        H.metrics.cancelled = H.metrics.cancelled + 1
        J.log(string.format("homes: %s found outpost %s full", tostring(q.name), tostring(site.id)))
        return false
    end
    local updated = sites.update(site.id, site.revision, function(s)
        if s.state == "garrisoned" then
            s.garrisonSpawned = alive
            s.garrisonArrived = alive
            s.garrisonCount = alive + n
            s.state = "built"
        else
            s.garrisonCount = math.max(alive, tonumber(s.garrisonCount) or alive) + n
        end
        s.nextGarrisonHour = nil
        s.garrisonWaveFails = nil
        s.garrisonDeadHours = nil
        s.reinforcementAskedHours = nil
    end)
    if updated == nil then
        H.metrics.deferred = H.metrics.deferred + 1
        return false
    end
    local joiners = data.joiners[site.id] or {}
    for index = 1, n do joiners[#joiners + 1] = tostring(members[index].profileId) end
    H.rememberIdentities(site.id, members, n, hours)
    data.joiners[site.id] = joiners
    if n >= #members then
        squads.remove(q.id, q.revision, "joined_outpost")
    else
        squads.update(q.id, q.revision, function(s)
            local rest = {}
            for index = n + 1, #(s.members or {}) do rest[#rest + 1] = s.members[index] end
            s.members = rest
            s.task = { kind = "idle", label = "idle" }
            s.route = {}
            s.decisionDueHours = hours
        end)
    end
    data.incoming[squadId] = nil
    H.metrics.joined = H.metrics.joined + 1
    H.metrics.members = H.metrics.members + n
    J.log(string.format("homes: %s (%d) joined outpost %s (%s, %s): %d there, %d on the way in",
        tostring(q.name), n, tostring(site.id), tostring(site.presetId), tostring(site.factionId), alive, #joiners))
    J.emit("homesJoined", { siteId = site.id, squadId = squadId, count = n })
    return true
end

function H.checkArrivals(hours)
    for squadId, entry in pairs(H.data().incoming) do
        if type(entry) ~= "table" then H.data().incoming[squadId] = nil
        else H.merge(squadId, entry, hours, false) end
    end
end

-- Squads that could be sent somewhere now.
local function candidates(list)
    local incoming, result = H.data().incoming, {}
    for _, q in ipairs(list) do
        if type(q) == "table" and q.state == "offline" and q.factionId ~= nil and incoming[q.id] == nil
                and not (type(q.task) == "table" and q.task.jimmyJoin == true)
                and q.homeOutpostId == nil and #(q.members or {}) > 0 then
            result[#result + 1] = q
        end
    end
    return result
end

-- A wave with our joiners that spawnEncounter refused outright. A-Life only notes that (garrisonDeferred, no
-- nextGarrisonHour) and tries again on every Director tick, for ever; H.watchWaves backs it off and counts it.
function H.noteRefusal(siteId, why)
    local data = H.data()
    local seen = data.refusals[siteId] or { n = 0 }
    seen.refused = tostring(why or "refused")
    data.refusals[siteId] = seen
end

-- A profile's own faction (A-Life's catalog), or nil.
function H.homeFactionOf(profileId)
    local catalog = ProjectALife and ProjectALife.Catalog
    if catalog == nil or type(catalog.npc) ~= "function" then return nil end
    local ok, profile = pcall(catalog.npc, profileId)
    return ok and type(profile) == "table" and type(profile.general) == "table" and profile.general.faction or nil
end

-- The identity kept for someone waiting to appear at a site, taken off the list (nil when there is none).
local function takeIdentity(siteId, profileId)
    local list = H.data().identities[siteId]
    if type(list) ~= "table" then return nil end
    for index, who in ipairs(list) do
        if who.profileId == tostring(profileId) then
            table.remove(list, index)
            if #list == 0 then H.data().identities[siteId] = nil end
            return who
        end
    end
    return nil
end

-- People who were to appear at a site leave as squads instead, from the site, as who they were (the identity kept for
-- their wave: looks, name, saved state). As their own faction, a squad per faction (mixed homes): A-Life keeps a
-- squad's members to its faction (Runtime.rehomeSquads swaps anyone else for one of its own at the next start), and a
-- squad of a host past its season would be retired at once (1.3.14 RenderProtocol.retireOutOfSeason). No more to a
-- squad than A-Life's ledger keeps (it drops the rest without a word).
-- Returns the new squads' ids, and the profile ids the squad list had no room for (their identities stay kept).
function H.leaveAsSquads(site, joiners, hours)
    local squads, roads = ledger(), graph()
    local groups, order = {}, {}
    for _, profileId in ipairs(joiners) do
        local faction = H.homeFactionOf(profileId) or site.factionId
        if faction ~= nil then
            if groups[faction] == nil then groups[faction] = {}; order[#order + 1] = faction end
            table.insert(groups[faction], profileId)
        end
    end
    local node = roads and type(roads.nearest) == "function" and roads.nearest(site.x, site.y) or nil
    local settings = squads and type(squads.settings) == "table" and squads.settings or {}
    local most = math.max(1, math.floor(tonumber(settings.membersMaximum) or 8))
    local left, stay = {}, {}
    for _, faction in ipairs(order) do
        local ids = groups[faction]
        for first = 1, #ids, most do
            local members, taken = {}, {}
            for index = first, math.min(#ids, first + most - 1) do
                local who = takeIdentity(site.id, ids[index])
                local member = { profileId = ids[index], health = 100 }
                if who ~= nil then
                    taken[#taken + 1] = who
                    member.identitySeed, member.name, member.shellState = who.seed, who.name or who.personName, who.state
                end
                members[#members + 1] = member
            end
            local squad = squads and type(squads.create) == "function" and squads.create({
                name = tostring(faction) .. " movers", factionId = faction, x = site.x, y = site.y, nodeId = node,
                homeNodeId = node, members = members, decisionDueHours = hours, foundedHours = hours }) or nil
            if squad ~= nil then
                left[#left + 1] = tostring(squad.id)
            else
                local kept = H.data().identities[site.id] or {}
                for _, who in ipairs(taken) do kept[#kept + 1] = who end
                if #kept > 0 then H.data().identities[site.id] = kept end
                for _, member in ipairs(members) do stay[#stay + 1] = member.profileId end
            end
        end
    end
    return left, stay
end

-- A site's lifetime ran out with people still waiting to appear there: a home nobody came back to in time (the squad
-- that founded it left the ledger as it moved in), or newcomers whose wave never came. A-Life has deleted the site,
-- and they used to be gone with it. They leave as squads again, free to join or found elsewhere. With the squad list
-- full they wait for room, for as long as A-Life remembers the site (Registry's tombstone, 48 h).
-- Deleted by an admin (any other reason), they go with the site, as its garrison does.
function H.expired(site, hours)
    local data = H.data()
    local joiners = data.joiners[site.id]
    if type(joiners) ~= "table" then return end
    if site.expiredReason ~= "max_life" then
        data.joiners[site.id] = nil
        return
    end
    local left, stay = H.leaveAsSquads(site, joiners, hours)
    data.joiners[site.id] = #stay > 0 and stay or nil
    H.metrics.returned = H.metrics.returned + (#joiners - #stay)
    if #left > 0 then
        J.log(string.format("homes: outpost %s (%s) ran out of time; %d waiting to appear there left as %s",
            tostring(site.id), tostring(site.presetId), #joiners - #stay, table.concat(left, ", ")))
    end
    if #stay > 0 and H.saidNoRoom[site.id] ~= #stay then
        H.saidNoRoom[site.id] = #stay
        J.log(string.format("homes: outpost %s (%s) ran out of time; %d waiting to appear there wait for room in the squad list",
            tostring(site.id), tostring(site.presetId), #stay))
    end
end

-- A home founded in a ruin whose lifetime ran out: A-Life took away what it had built for the home, the ruin stands
-- as it did, and nothing else frees the claim (a home that falls leaves ruins of its own instead).
local function releaseRuin(site)
    local service = J.RuinsService
    if service ~= nil and type(service.release) == "function" and service.release(site.jimmyRuin, site.id) then
        J.log(string.format("homes: outpost %s ran out of time; the ruins of %s are free again", tostring(site.id), tostring(site.jimmyRuin)))
    end
end

-- A-Life marks a refused wave with nextGarrisonHour (e.g. a house with too few
-- floor posts); one refused outright (H.noteRefusal) gets the same mark here, retried
-- after waveBackoffHours. After maxRefusals, put the site back as it was and send the
-- newcomers off again as a squad, rather than leaving it stuck in "built".
-- Returns the site as it is now.
function H.watchWaves(site, alive, hours)
    local data = H.data()
    local joiners = data.joiners[site.id]
    if site.state ~= "built" or joiners == nil then data.refusals[site.id] = nil return site end
    -- A-Life forgets every site's garrisonSpawned when a session starts (OutpostDirector.resumeSession), so the next wave
    -- would be the whole garrison again: new host people on top of those still there, and the newcomers. Count everyone
    -- but the newcomers as spawned (not the garrison alive: members back from an expedition since would count twice).
    local host = math.max(0, (tonumber(site.garrisonCount) or 0) - #joiners)
    if site.garrisonSpawned == nil and host > 0 and not pendingWave(site.id) then
        local counted = registry().update(site.id, site.revision, function(s) s.garrisonSpawned, s.garrisonArrived = host, host end)
        if counted ~= nil then site = counted end
    end
    local marked = tonumber(site.nextGarrisonHour)
    local seen = data.refusals[site.id] or { n = 0 }
    if seen.refused ~= nil then
        local why = seen.refused
        seen.refused = nil
        data.refusals[site.id] = seen
        if marked == nil or marked <= hours then
            local backedOff = registry().update(site.id, site.revision, function(s) s.nextGarrisonHour = hours + H.waveBackoffHours end)
            if backedOff ~= nil then
                site, marked = backedOff, tonumber(backedOff.nextGarrisonHour)
                J.log(string.format("homes: outpost %s refused the newcomers' wave (%s); trying again in %d h (%d of %d)",
                    tostring(site.id), why, H.waveBackoffHours, seen.n + 1, H.maxRefusals))
            end
        end
    end
    if marked == nil or marked == seen.at then return site end
    seen.n, seen.at = seen.n + 1, marked
    data.refusals[site.id] = seen
    if seen.n < H.maxRefusals then return site end
    local restored = registry().update(site.id, site.revision, function(s)
        s.state = "garrisoned"
        s.garrisonCount = alive
        s.garrisonSpawned = nil
        s.garrisonArrived = nil
        s.nextGarrisonHour = nil
    end)
    if restored == nil then return site end
    data.joiners[site.id], data.refusals[site.id] = nil, nil
    H.metrics.gaveUp = H.metrics.gaveUp + 1
    local left, lost = H.leaveAsSquads(site, joiners, hours)
    if #lost > 0 then left[#left + 1] = #lost .. " lost (squad cap)" end
    J.log(string.format("homes: outpost %s (%s) couldn't fit %d newcomers after %d tries; they left as %s", tostring(site.id),
        tostring(site.presetId), #joiners, H.maxRefusals, table.concat(left, ", ")))
    return restored
end

-- ---------------------------------------------------------------- founding homes
-- A small squad with no outpost of its faction nearby may want a home. Choosing a
-- spot needs loaded squares, so the home is founded when a player is 60-150
-- tiles from the squad's town (never within 40 of the spot): the smallest type
-- the faction holds (holdout, forest camp, held house) in an unvisited building
-- or open ground near the town. A-Life builds and garrisons it the normal way;
-- the squad moves in as its garrison.
--
-- The queue of squads waiting to settle is short (maxPending), so a place in it must not be held by a squad that
-- can't found: one farther than squadReach from its town isn't queued and leaves the queue at once, and with the
-- queue full the squad that has waited longest, past giveWayHours, gives its place to the next one that wants in.
H.homeTypes = { "holdout_house", "forest_camp", "sturdy_house" }
H.found = { maxMembers = 3, maxPending = 3, playerMin = 60, playerMax = 150, searchRadius = 60,
    step = 5, clearOfPlayers = 40, squadReach = 400, pendingHours = 24 * 7, giveWayHours = 24,
    ruinRadius = 150, ruinChanceBoost = 2, lifeHours = 120 }

-- Why a waiting squad isn't founding, and why one left the queue (status panel; anything else, A-Life's own refusal
-- of the spot, is shown as it is).
H.whyKeys = { busy = "IGUI_ALJ_Homes_Why_busy", no_player_in_range = "IGUI_ALJ_Homes_Why_no_player_in_range",
    site_cap = "IGUI_ALJ_Homes_Why_site_cap", no_spot = "IGUI_ALJ_Homes_Why_no_spot", city_quota = "IGUI_ALJ_Homes_Why_city_quota",
    gone = "IGUI_ALJ_Homes_Why_gone", no_town = "IGUI_ALJ_Homes_Why_no_town", squad_away = "IGUI_ALJ_Homes_Why_squad_away",
    expired = "IGUI_ALJ_Homes_Why_expired", gave_way = "IGUI_ALJ_Homes_Why_gave_way" }

-- A squad leaves the queue without a home: counted per reason (this session), and said in the log.
function H.dropPending(squadId, why)
    local data = H.data()
    local entry = data.pending[squadId]
    data.pending[squadId] = nil
    H.metrics.dropped[why] = (H.metrics.dropped[why] or 0) + 1
    J.log(string.format("homes: %s no longer waits to settle near %s (%s)", tostring(squadId),
        tostring(type(entry) == "table" and entry.nodeId or "?"), tostring(why)))
end

-- A waiting squad's try failed: kept on its entry, and said in the log when the reason changes (it failed silently).
local function waits(squadId, entry, why, force)
    if not force and entry.why ~= why then
        entry.why = why
        J.log(string.format("homes: %s can't settle near %s yet (%s)", tostring(squadId), tostring(entry.nodeId), tostring(why)))
    end
    return false, why
end

-- Squads waiting per reason, for the status panel and the diag line.
function H.waitingWhy()
    local counts, n = {}, 0
    for _, entry in pairs(H.data().pending) do
        local why = type(entry) == "table" and entry.why or "no_player_in_range"   -- (not tried yet: nobody online)
        counts[why] = (counts[why] or 0) + 1
        n = n + 1
    end
    return counts, n
end

-- Home types this faction may hold, smallest first ({} if none).
function H.homeTypesFor(factionId)
    local catalog = ProjectALife and ProjectALife.Catalog
    local rules = ProjectALife and ProjectALife.FactionSpawnRules
    if catalog == nil or rules == nil or type(catalog.faction) ~= "function" or type(rules.seatAllows) ~= "function" then return {} end
    local ok, faction = pcall(catalog.faction, factionId)
    local seats = ok and type(faction) == "table" and type(faction.spawn) == "table" and faction.spawn.seats or nil
    if seats == nil or tostring(seats) == "" then return {} end
    local result = {}
    for _, id in ipairs(H.homeTypes) do
        local okSeat, allowed = pcall(rules.seatAllows, faction, id)
        if okSeat and allowed then result[#result + 1] = id end
    end
    return result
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

local function nearestPlayer(x, y, players)
    local best
    for _, p in ipairs(players) do
        local d = math.sqrt(distance2(x, y, p.x, p.y))
        if best == nil or d < best then best = d end
    end
    return best or math.huge
end

local function overlapsSite(bounds, siteList, margin)
    for _, site in ipairs(siteList) do
        local b = type(site.bounds) == "table" and site.bounds or { x1 = site.x, y1 = site.y, x2 = site.x, y2 = site.y }
        if site.state ~= "expired" and bounds.x1 - margin <= (b.x2 or 0) and bounds.x2 + margin >= (b.x1 or 0)
                and bounds.y1 - margin <= (b.y2 or 0) and bounds.y2 + margin >= (b.y1 or 0) then
            return true
        end
    end
    return false
end

local function protectedSpot(x, y, square)
    local policy = ProjectALife and ProjectALife.SpawnPolicy
    if policy ~= nil and type(policy.inPlayerBase) == "function" then
        local ok, inBase = pcall(policy.inPlayerBase, { x = x, y = y, z = 0 })
        if ok and inBase then return true end
    end
    if square ~= nil and SafeHouse ~= nil and type(SafeHouse.isSafeHouse) == "function" then
        local ok, safe = pcall(SafeHouse.isSafeHouse, square, nil, true)
        if ok and safe ~= nil and safe ~= false then return true end
    end
    return false
end

-- The unvisited building of the right size closest to (cx, cy), clear of players.
function H.findBuilding(cx, cy, preset, siteList, players, radius)
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return nil end
    local seen, best, bestD = {}, nil, nil
    local r, step = tonumber(radius) or H.found.searchRadius, H.found.step
    for dx = -r, r, step do
        for dy = -r, r, step do
            local okSq, square = J.call(cell, "getGridSquare", cx + dx, cy + dy, 0)
            local okB, building = J.call(okSq and square or nil, "getBuilding")
            local okD, def = J.call(okB and building or nil, "getDef")
            if okD and def ~= nil and not seen[def] then
                seen[def] = true
                local _, x1 = J.call(def, "getX")
                local _, y1 = J.call(def, "getY")
                local _, x2 = J.call(def, "getX2")
                local _, y2 = J.call(def, "getY2")
                local _, visited = J.call(def, "isHasBeenVisited")
                if tonumber(x1) and tonumber(y1) and tonumber(x2) and tonumber(y2) and visited ~= true then
                    local bounds = { x1 = x1, y1 = y1, x2 = x2 - 1, y2 = y2 - 1, z = 0 }
                    local area = (x2 - x1) * (y2 - y1)
                    local mx, my = math.floor((x1 + x2) / 2), math.floor((y1 + y2) / 2)
                    -- The site point must be inside the building (A-Life looks the building up there).
                    local _, mid = J.call(cell, "getGridSquare", mx, my, 0)
                    local _, midBuilding = J.call(mid, "getBuilding")
                    local px, py = mx, my
                    if midBuilding ~= building then px, py = cx + dx, cy + dy end
                    if area >= (tonumber(preset.minArea) or 0) and area <= (tonumber(preset.maxArea) or math.huge)
                            and nearestPlayer(px, py, players) >= H.found.clearOfPlayers
                            and not overlapsSite(bounds, siteList, 4) and not protectedSpot(px, py, square) then
                        local d = distance2(px, py, cx, cy)
                        if bestD == nil or d < bestD then best, bestD = { x = px, y = py, bounds = bounds }, d end
                    end
                end
            end
        end
    end
    return best
end

-- Open ground for a clearing preset near (cx, cy), clear of players.
function H.findClearing(cx, cy, preset, siteList, players)
    local builder = ProjectALife and ProjectALife.OutpostBuilder
    if builder == nil or type(builder.naturalSpace) ~= "function" then return nil end
    local w = preset.footprint and tonumber(preset.footprint.w) or 10
    local h = preset.footprint and tonumber(preset.footprint.h) or 10
    local allowance = preset.footprint and preset.footprint.roadAllowance
    for radius = 25, 70, 15 do
        for turn = 0, 7 do
            local angle = turn * math.pi / 4
            local x, y = math.floor(cx + math.cos(angle) * radius), math.floor(cy + math.sin(angle) * radius)
            local bounds = { x1 = x - math.floor(w / 2), y1 = y - math.floor(h / 2), x2 = x + math.floor(w / 2), y2 = y + math.floor(h / 2), z = 0 }
            local okSpace, open = pcall(builder.naturalSpace, bounds.x1, bounds.y1, 0, w, h, allowance)
            if okSpace and open and nearestPlayer(x, y, players) >= H.found.clearOfPlayers
                    and not overlapsSite(bounds, siteList, 6) and not protectedSpot(x, y, nil) then
                return { x = x, y = y, bounds = bounds }
            end
        end
    end
    return nil
end

-- Does the faction use this outpost type (its presence.holds)?
local function factionHolds(factionId, presetId)
    local catalog = ProjectALife and ProjectALife.Catalog
    local rules = ProjectALife and ProjectALife.FactionSpawnRules
    if catalog == nil or rules == nil or type(catalog.faction) ~= "function" or type(rules.seatAllows) ~= "function" then return false end
    local ok, faction = pcall(catalog.faction, factionId)
    local seats = ok and type(faction) == "table" and type(faction.spawn) == "table" and faction.spawn.seats or nil
    if seats == nil or tostring(seats) == "" then return false end
    local okSeat, allowed = pcall(rules.seatAllows, faction, presetId)
    return okSeat and allowed == true
end

local function ruinsOn() return J.RuinsService ~= nil and J.enabled("ruins") end

-- Ruins this faction could move into (houses of a type it uses), nearest first.
local function usableRuins(cx, cy, factionId, radius)
    if not ruinsOn() then return {} end
    return J.RuinsService.near(cx, cy, radius, function(ruin)
        return ruin.class == "building" and factionHolds(factionId, ruin.presetId)
    end)
end

-- A fallen outpost's building near (cx, cy) the faction can resettle now: still
-- standing, clear of players, not in a base area, no live outpost on it.
function H.ruinSpot(cx, cy, factionId, siteList, players, radius)
    local okCell, cell = pcall(getCell)
    for _, row in ipairs(usableRuins(cx, cy, factionId, radius)) do
        local ruin = row.ruin
        local x, y = math.floor(tonumber(ruin.x) or 0), math.floor(tonumber(ruin.y) or 0)
        local _, square = J.call(okCell and cell or nil, "getGridSquare", x, y, 0)
        local _, building = J.call(square, "getBuilding")
        local b = type(ruin.bounds) == "table" and ruin.bounds or { x1 = x, y1 = y, x2 = x, y2 = y }
        if building ~= nil and nearestPlayer(x, y, players) >= H.found.clearOfPlayers
                and not overlapsSite(b, siteList, 0) and not protectedSpot(x, y, square) then
            return { typeId = ruin.presetId, ruinId = row.id, stage = tonumber(ruin.stage) or 0,
                spot = { x = x, y = y, bounds = { x1 = b.x1, y1 = b.y1, x2 = b.x2, y2 = b.y2, z = 0 } } }
        end
    end
    return nil
end

-- How long a new home (or an annex) may wait to be built and manned: the longest A-Life gives a site of its type
-- (lifeHours for a type without one). Left to itself foundFixed gives the shortest (a holdout 24 h), and Outposts only
-- keeps a site once it is manned: a home founded as a player drove past was gone before anyone came back.
function H.homeLife(preset)
    local lifetime = type(preset) == "table" and type(preset.lifetime) == "table" and preset.lifetime or nil
    return lifetime ~= nil and (tonumber(lifetime.maxHours) or tonumber(lifetime.minHours)) or H.found.lifeHours
end

-- Found an outpost of typeId at spot for faction; returns the site, or nil and why.
-- settle = { garrisonCount, foundedBy, parent, ruin }
function H.settle(factionId, typeId, spot, hours, settle)
    local sites, director, presets = registry(), ProjectALife.OutpostDirector, ProjectALife.OutpostPresets
    local okPreset, preset = pcall(presets.get, typeId)
    if not okPreset or type(preset) ~= "table" then return nil, "no_preset" end
    local settings = type(director.settings) == "table" and director.settings or {}
    local cityKey = type(sites.cityKeyFor) == "function" and sites.cityKeyFor(spot.x, spot.y, nil) or nil
    local quota = tonumber(preset.perCity) or tonumber(settings.perCity) or 1
    if cityKey ~= nil and type(sites.countIn) == "function" and sites.countIn(cityKey) >= quota then return nil, "city_quota" end
    local site, why = director.foundFixed(typeId, spot.x, spot.y, hours, factionId, H.homeLife(preset))
    if site == nil then return nil, why end
    local ruin = settle.ruin
    sites.update(site.id, site.revision, function(s)
        s.x, s.y, s.bounds = spot.x, spot.y, spot.bounds
        s.garrisonCount = settle.garrisonCount
        s.jimmyHome = true
        s.jimmyFoundedBy = settle.foundedBy
        s.jimmyParent = settle.parent
        s.jimmyRuin = ruin and ruin.ruinId or nil
    end)
    if ruin ~= nil then J.RuinsService.claim(ruin.ruinId, site.id) end
    J.emit("homesFounded", { siteId = site.id, presetId = typeId, factionId = factionId,
        ruinId = ruin and ruin.ruinId or nil, ruinStage = ruin and ruin.stage or 0 })
    return site
end

-- Does this squad want a home (no outpost of its faction within reach)? Records it.
function H.maybeWantHome(q, siteList, radius, hourKey)
    local data = H.data()
    if data.pending[q.id] ~= nil or #(q.members or {}) > H.found.maxMembers then return false end
    for _, site in ipairs(siteList) do
        if site.factionId == q.factionId and site.state ~= "expired" and distance2(q.x, q.y, site.x, site.y) <= radius * radius then
            return false
        end
    end
    local types = H.homeTypesFor(q.factionId)
    if #types == 0 then return false end
    local roads = graph()
    local nodeId = q.homeNodeId or q.nodeId
    if nodeId == nil and roads ~= nil and type(roads.nearest) == "function" then nodeId = roads.nearest(q.x, q.y) end
    if nodeId == nil then return false end
    local node = roads and type(roads.nodes) == "table" and roads.nodes[nodeId] or nil
    -- Too far from its town to found there (H.tryFound's squadReach): it would only hold a place in the queue.
    if node ~= nil and math.sqrt(distance2(q.x, q.y, node.x, node.y)) > H.found.squadReach then return false end
    -- A ruin of a type they use near their town makes settling more tempting.
    local chance = (tonumber(J.opt("Homes_FoundChance", 2)) or 2) / 100
    if node ~= nil and #usableRuins(node.x, node.y, q.factionId, H.found.ruinRadius) > 0 then
        chance = chance * H.found.ruinChanceBoost
    end
    if hash01(q.id .. ":found:" .. hourKey) >= chance then return false end
    -- The queue is full: whoever has waited longest, past giveWayHours, gives their place up (the lower id on a tie:
    -- pairs has no order to rely on).
    local pending, oldest, oldestSince = 0, nil, nil
    for squadId, entry in pairs(data.pending) do
        pending = pending + 1
        local since = type(entry) == "table" and tonumber(entry.since) or -math.huge
        if oldest == nil or since < oldestSince or (since == oldestSince and tostring(squadId) < tostring(oldest)) then
            oldest, oldestSince = squadId, since
        end
    end
    if pending >= H.found.maxPending then
        if oldest == nil or hourKey - oldestSince < H.found.giveWayHours then
            H.metrics.queueFull = H.metrics.queueFull + 1
            return false
        end
        H.dropPending(oldest, "gave_way")
    end
    data.pending[q.id] = { factionId = q.factionId, nodeId = nodeId, since = hourKey }
    J.log(string.format("homes: %s (%s, %d) wants to settle near %s", tostring(q.name), tostring(q.factionId),
        #(q.members or {}), tostring(nodeId)))
    return true
end

-- Found a home for one pending squad, if a player is at the right distance (or forced).
-- The first n of squad q become the new site's garrison (their profiles spawn in its
-- first wave); whoever doesn't fit carries on as the squad.
function H.moveIn(q, siteId, n, hours)
    local squads = ledger()
    local members = q.members or {}
    local joiners = {}
    for index = 1, n do joiners[index] = tostring(members[index].profileId) end
    H.data().joiners[siteId] = joiners
    H.rememberIdentities(siteId, members, n, hours)
    if n >= #members then
        squads.remove(q.id, q.revision, "founded_home")
    else
        squads.update(q.id, q.revision, function(rest)
            local left = {}
            for index = n + 1, #(rest.members or {}) do left[#left + 1] = rest.members[index] end
            rest.members = left
            rest.task = { kind = "idle", label = "idle" }
            rest.route = {}
            rest.decisionDueHours = hours
        end)
    end
end

function H.tryFound(squadId, entry, hours, siteList, players, force)
    local data = H.data()
    local squads, sites, roads = ledger(), registry(), graph()
    local director = ProjectALife and ProjectALife.OutpostDirector
    local presets = ProjectALife and ProjectALife.OutpostPresets
    if squads == nil or sites == nil or roads == nil or director == nil or presets == nil
            or type(director.foundFixed) ~= "function" then
        return false, "unavailable"
    end
    local q = squads.read(squadId)
    if q == nil or q.state == "wiped" then
        H.dropPending(squadId, "gone")
        return false, "gone"
    end
    if hours - (tonumber(entry.since) or hours) > H.found.pendingHours then
        H.dropPending(squadId, "expired")
        return false, "gone"
    end
    if q.state ~= "offline" or data.incoming[squadId] ~= nil then return waits(squadId, entry, "busy", force) end
    local node = type(roads.nodes) == "table" and roads.nodes[entry.nodeId] or nil
    if node == nil then H.dropPending(squadId, "no_town") return false, "no_town" end
    -- It has wandered out of reach of its town: nothing sends it back, so it could wait out its whole week holding a
    -- place in the queue (three such squads, thousands of tiles off, held all three for six days on the server).
    if not force and math.sqrt(distance2(q.x, q.y, node.x, node.y)) > H.found.squadReach then
        H.dropPending(squadId, "squad_away")
        return false, "squad_away"
    end
    local near = nearestPlayer(node.x, node.y, players)
    if not force and (near < H.found.playerMin or near > H.found.playerMax) then
        return waits(squadId, entry, "no_player_in_range", force)
    end
    local settings = type(director.settings) == "table" and director.settings or {}
    if type(sites.count) == "function" and sites.count() >= (tonumber(settings.maxSites) or 6) then
        return waits(squadId, entry, "site_cap", force)
    end
    local refused
    local choices = {}
    local ruin = H.ruinSpot(node.x, node.y, q.factionId, siteList, players, H.found.ruinRadius)
    if ruin ~= nil then choices[1] = ruin end
    for _, typeId in ipairs(H.homeTypesFor(q.factionId)) do choices[#choices + 1] = { typeId = typeId } end
    for _, choice in ipairs(choices) do
        local okPreset, preset = pcall(presets.get, choice.typeId)
        if okPreset and type(preset) == "table" then
            local spot = choice.spot
            if spot == nil and preset.class == "building" then spot = H.findBuilding(node.x, node.y, preset, siteList, players)
            elseif spot == nil then spot = H.findClearing(node.x, node.y, preset, siteList, players) end
            if spot ~= nil then
                local members = q.members or {}
                local ceiling = math.max(1, math.min(H.hardCeiling, math.floor(tonumber(preset.garrison and preset.garrison.max) or 8)))
                local n = math.min(#members, ceiling)
                local site, why = H.settle(q.factionId, choice.typeId, spot, hours,
                    { garrisonCount = n, foundedBy = q.name, ruin = choice.ruinId and choice or nil })
                if site ~= nil then
                    H.moveIn(q, site.id, n, hours)
                    data.pending[squadId] = nil
                    H.metrics.founded = H.metrics.founded + 1
                    J.log(string.format("homes: %s founded a %s at %d,%d (%s) for %d%s; A-Life builds it when a player is within 120 tiles",
                        tostring(q.name), choice.typeId, spot.x, spot.y, tostring(site.id), n,
                        choice.ruinId and (" in the ruins of " .. tostring(choice.ruinId)) or ""))
                    return true, site.id
                elseif why ~= nil then
                    refused = refused or tostring(why)
                    if force then J.log("homes: founding " .. tostring(choice.typeId) .. " refused: " .. tostring(why)) end
                end
            end
        end
    end
    waits(squadId, entry, refused or "no_spot", force)
    return false, "no_spot"
end

-- Growth asks for a neighbouring building (or ground) to annex: a settlement's
-- next site. Same faction; the parent's own type if it's a house, else the
-- smallest home type the faction holds. Garrison: the type's minimum, spawned
-- by A-Life as new faction members.
function H.annex(event)
    local sites, director, presets = registry(), ProjectALife and ProjectALife.OutpostDirector, ProjectALife and ProjectALife.OutpostPresets
    local parent = sites and type(sites.read) == "function" and sites.read(event.siteId) or nil
    if parent == nil or director == nil or presets == nil or type(director.foundFixed) ~= "function" then return false end
    -- The annex's garrison is new faction members: A-Life 1.3.14 refuses every such wave once the faction is past its
    -- season, so it would stand empty, holding a site slot, until its lifetime ran out.
    if J.outOfSeason(parent.factionId) then
        J.log("homes: can't annex next to " .. tostring(parent.id) .. ": " .. tostring(parent.factionId) .. " is out of season")
        return false
    end
    local settings = type(director.settings) == "table" and director.settings or {}
    if type(sites.count) == "function" and sites.count() >= (tonumber(settings.maxSites) or 6) then
        J.log("homes: can't annex next to " .. tostring(parent.id) .. ": site cap")
        return false
    end
    local okList, siteList = pcall(sites.list)
    siteList = okList and type(siteList) == "table" and siteList or {}
    local players = playerPositions()
    local types = {}
    local okParent, parentPreset = pcall(presets.get, parent.presetId)
    if okParent and type(parentPreset) == "table" and parentPreset.class == "building" then types[1] = parent.presetId end
    for _, id in ipairs(H.homeTypesFor(parent.factionId)) do if id ~= types[1] then types[#types + 1] = id end end
    local hours = J.worldHours()
    local choices = {}
    local ruin = H.ruinSpot(parent.x, parent.y, parent.factionId, siteList, players, event.radius or 40)
    if ruin ~= nil then choices[1] = ruin end
    for _, typeId in ipairs(types) do choices[#choices + 1] = { typeId = typeId } end
    for _, choice in ipairs(choices) do
        local okPreset, preset = pcall(presets.get, choice.typeId)
        if okPreset and type(preset) == "table" then
            local spot = choice.spot
            if spot == nil and preset.class == "building" then spot = H.findBuilding(parent.x, parent.y, preset, siteList, players, event.radius)
            elseif spot == nil then spot = H.findClearing(parent.x, parent.y, preset, siteList, players) end
            if spot ~= nil then
                local garrisonMin = type(preset.garrison) == "table" and tonumber(preset.garrison.min) or 1
                local site = H.settle(parent.factionId, choice.typeId, spot, hours,
                    { garrisonCount = math.max(1, math.floor(garrisonMin)), parent = parent.id, ruin = choice.ruinId and choice or nil })
                if site ~= nil then
                    J.log(string.format("homes: %s annexed a %s at %d,%d (%s) next to %s%s", tostring(parent.factionId),
                        choice.typeId, spot.x, spot.y, tostring(site.id), tostring(parent.id),
                        choice.ruinId and (" (the ruins of " .. tostring(choice.ruinId) .. ")") or ""))
                    J.emit("homesAnnexed", { parentId = parent.id, siteId = site.id, presetId = choice.typeId })
                    return true
                end
            end
        end
    end
    J.log("homes: no room to annex next to " .. tostring(parent.id))
    return false
end

-- Attackers who broke an outpost want to move into its ruins.
J.on("siegeConquered", function(event)
    if not enabled() or type(event) ~= "table" or event.squadId == nil then return end
    local roads = graph()
    local nodeId = roads and type(roads.nearest) == "function" and roads.nearest(event.x, event.y) or nil
    if nodeId == nil then return end
    H.data().pending[event.squadId] = { factionId = event.factionId, nodeId = nodeId, since = math.floor(J.worldHours()),
        conquered = event.siteId }
    J.log(string.format("homes: %s want to move into the ruins of %s", tostring(event.squadId), tostring(event.siteId)))
end)

J.on("growthAnnex", function(event)
    if not enabled() or type(event) ~= "table" then return end
    local ok, err = pcall(H.annex, event)
    if not ok then J.log("homes annex failed: " .. tostring(err)) end
end)

function H.tryFoundAll(hours, siteList)
    local data = H.data()
    if J.isEmpty(data.pending) then return end
    local players = playerPositions()
    if #players == 0 then return end
    for squadId, entry in pairs(data.pending) do
        if type(entry) ~= "table" then data.pending[squadId] = nil
        else H.tryFound(squadId, entry, hours, siteList, players, false) end
    end
end

function H.scan(hours)
    local sites, squads = registry(), ledger()
    if sites == nil or squads == nil or type(sites.list) ~= "function" or type(squads.list) ~= "function" then return end
    local data = H.data()
    local counts = H.garrisonCounts()
    local okSites, siteList = pcall(sites.list)
    if not okSites or type(siteList) ~= "table" then return end
    local byId = {}
    for _, site in ipairs(siteList) do
        byId[site.id] = site
        -- Joiners waiting for a wave that has landed are done; at a site whose time ran out they leave as squads.
        if data.joiners[site.id] ~= nil and site.state == "garrisoned" then
            data.joiners[site.id] = nil
        elseif site.state == "expired" then
            if data.joiners[site.id] ~= nil then H.expired(site, hours) end
            if site.jimmyRuin ~= nil and site.expiredReason == "max_life" then releaseRuin(site) end
        end
        byId[site.id] = H.watchWaves(site, counts[site.id] or 0, hours) or site
    end
    for siteId, list in pairs(data.joiners) do
        if byId[siteId] == nil then
            if type(list) == "table" and #list > 0 then
                J.log(string.format("homes: %d waiting to appear at %s are gone with it", #list, tostring(siteId)))
            end
            data.joiners[siteId] = nil
        end
    end
    for siteId in pairs(H.saidNoRoom) do if data.joiners[siteId] == nil then H.saidNoRoom[siteId] = nil end end
    -- Identities: gone sites, and waves that never came (3 days); kept as long as their people still wait to appear (a
    -- new home may wait longer than that, and if its time runs out they leave as who they were).
    for siteId, list in pairs(data.identities) do
        local keep = {}
        for _, who in ipairs(type(list) == "table" and list or {}) do
            if data.joiners[siteId] ~= nil or hours - (tonumber(who.hours) or hours) <= 72 then keep[#keep + 1] = who end
        end
        data.identities[siteId] = (byId[siteId] ~= nil and #keep > 0) and keep or nil
    end
    for siteId in pairs(data.refusals) do if byId[siteId] == nil then data.refusals[siteId] = nil end end
    local okList, list = pcall(squads.list, true)
    if not okList or type(list) ~= "table" then return end
    local pool = candidates(list)
    local taken = {}
    local away = H.awayCounts()

    -- Reinforcement requests: nearest squad of the site's own faction.
    for siteId, request in pairs(data.requests) do
        local site = byId[siteId]
        local room = site and H.roomAt(site, counts, away) or 0
        if site == nil or site.state == "expired" then
            data.requests[siteId] = nil
        elseif hours - (tonumber(request.atHours) or hours) > H.requestHours then
            data.requests[siteId] = nil
            -- Let A-Life ask again later.
            sites.update(site.id, site.revision, function(s) s.reinforcementAskedHours = nil end)
        elseif room > 0 then
            local best, bestD
            for _, q in ipairs(pool) do
                if not taken[q.id] and q.factionId == site.factionId and not H.isNomad(q.id) then
                    local d = distance2(q.x, q.y, site.x, site.y)
                    if bestD == nil or d < bestD then best, bestD = q, d end
                end
            end
            if best ~= nil and H.assign(best, site, hours, "reinforcement") then
                taken[best.id] = true
                data.requests[siteId] = nil
                H.metrics.answered = H.metrics.answered + 1
            end
        end
    end

    -- Going home: one roll per squad per game hour.
    local chance = (tonumber(J.opt("Homes_JoinChance", 4)) or 4) / 100
    local radius = tonumber(J.opt("Homes_JoinRadius", 900)) or 900
    local hourKey = math.floor(hours)
    local present = {}
    for _, q in ipairs(pool) do
        present[q.id] = true
        if not taken[q.id] and not H.isNomad(q.id) and data.considered[q.id] ~= hourKey then
            data.considered[q.id] = hourKey
            local best, bestD
            for _, site in ipairs(siteList) do
                if site.factionId == q.factionId and H.roomAt(site, counts, away) > 0 then
                    local d = distance2(q.x, q.y, site.x, site.y)
                    if d <= radius * radius and (bestD == nil or d < bestD) then best, bestD = site, d end
                end
            end
            local mixed, mixedD
            if best == nil and #(q.members or {}) <= H.mixed.maxMembers then
                for _, site in ipairs(siteList) do
                    if site.factionId ~= q.factionId and H.roomAt(site, counts, away) >= #(q.members or {})
                            and H.compatible(q.factionId, site.factionId) then
                        local d = distance2(q.x, q.y, site.x, site.y)
                        if d <= radius * radius and (mixedD == nil or d < mixedD) then mixed, mixedD = site, d end
                    end
                end
            end
            if best ~= nil then
                local ceiling = H.ceilingOf(best) or 1
                local weak = (counts[best.id] or 0) < ceiling / 2
                if hash01(q.id .. ":" .. hourKey) < chance * (weak and 2 or 1) then
                    if H.assign(q, best, hours, weak and "going home (short-handed)" or "going home") then
                        taken[q.id] = true
                    end
                end
            elseif mixed ~= nil and hash01(q.id .. ":" .. hourKey) < chance * H.mixed.chanceFactor then
                if H.assign(q, mixed, hours, "moving in with " .. tostring(mixed.factionId)) then
                    taken[q.id] = true
                    H.metrics.mixed = (H.metrics.mixed or 0) + 1
                end
            else
                H.maybeWantHome(q, siteList, radius, hourKey)
            end
        end
    end
    for squadId in pairs(data.considered) do if not present[squadId] then data.considered[squadId] = nil end end
    H.tryFoundAll(hours, siteList)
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
    J.log("homes debug: " .. J.t(key, ...))
end

local function nearestSite(x, y)
    local sites = registry()
    if sites == nil then return nil end
    local best, bestD
    for _, site in ipairs(sites.list() or {}) do
        if site.state ~= "expired" then
            local d = distance2(x, y, site.x, site.y)
            if bestD == nil or d < bestD then best, bestD = site, d end
        end
    end
    return best, bestD and math.floor(math.sqrt(bestD)) or nil
end

function H.describe(site, counts)
    local incoming = 0
    for _, entry in pairs(H.data().incoming) do if type(entry) == "table" and entry.siteId == site.id then incoming = incoming + 1 end end
    local ceiling = H.ceilingOf(site)
    local waiting = #(H.data().joiners[site.id] or {})
    return J.t("IGUI_ALJ_Homes_Describe", tostring(site.id) .. " " .. tostring(site.presetId), tostring(site.factionId), tostring(site.state),
        counts[site.id] or 0, ceiling and tostring(ceiling) or J.t("IGUI_ALJ_Homes_NoCap"),
        (waiting > 0 and J.t("IGUI_ALJ_Homes_Waiting", waiting) or "")
        .. (incoming > 0 and J.t("IGUI_ALJ_Homes_Incoming", incoming) or "")
        .. (H.data().requests[site.id] and J.t("IGUI_ALJ_Homes_AskedHelp") or ""))
end

H.debug = {
    -- The nearest off-screen squad whose faction holds a home type settles near you now
    -- (the spot is still 40+ tiles from every player).
    found = function(player)
        local x, y = hereOf(player)
        local squads, roads, sites = ledger(), graph(), registry()
        if x == nil or squads == nil or roads == nil or sites == nil then return end
        local best, bestD
        for _, q in ipairs(candidates(squads.list(true) or {})) do
            if #H.homeTypesFor(q.factionId) > 0 then
                local d = distance2(q.x, q.y, x, y)
                if bestD == nil or d < bestD then best, bestD = q, d end
            end
        end
        if best == nil then return say(player, "IGUI_ALJ_Homes_NoHomeSquad") end
        local entry = { factionId = best.factionId, nodeId = roads.nearest(x, y), since = math.floor(J.worldHours()) }
        H.data().pending[best.id] = entry
        local players = playerPositions()
        local ok, result = H.tryFound(best.id, entry, J.worldHours(), sites.list() or {}, players, true)
        if ok then
            local site = sites.read(result)
            say(player, "IGUI_ALJ_Homes_Founded", tostring(best.name) .. " (" .. tostring(best.factionId) .. ")", tostring(site and site.presetId),
                string.format("%d,%d", site and site.x or 0, site and site.y or 0), tostring(result))
        else
            H.data().pending[best.id] = nil
            local reasons = { no_spot = "IGUI_ALJ_Homes_NoSpot", site_cap = "IGUI_ALJ_Homes_SiteCap" }
            say(player, "IGUI_ALJ_Homes_FoundFailed", tostring(best.name), reasons[result] and J.t(reasons[result]) or tostring(result))
        end
    end,
    -- The nearest off-screen squad whose faction holds a house type moves into the
    -- building at args.x, args.y (the one right-clicked). Ignores the usual rules
    -- (unvisited, 40+ tiles from players, size). A-Life boards it up on its next tick.
    foundThis = function(player, args)
        local x, y = tonumber(type(args) == "table" and args.x), tonumber(type(args) == "table" and args.y)
        local squads, sites, presets = ledger(), registry(), ProjectALife.OutpostPresets
        if x == nil or squads == nil or sites == nil or presets == nil then return say(player, "IGUI_ALJ_Homes_RightClickBuilding") end
        local okCell, cell = pcall(getCell)
        local _, square = J.call(okCell and cell or nil, "getGridSquare", x, y, 0)
        local _, building = J.call(square, "getBuilding")
        local _, def = J.call(building, "getDef")
        local _, x1 = J.call(def, "getX")
        local _, y1 = J.call(def, "getY")
        local _, x2 = J.call(def, "getX2")
        local _, y2 = J.call(def, "getY2")
        if not (tonumber(x1) and tonumber(x2)) then return say(player, "IGUI_ALJ_Homes_NotInBuilding") end
        local best, bestD, typeId
        for _, q in ipairs(candidates(squads.list(true) or {})) do
            for _, t in ipairs(H.homeTypesFor(q.factionId)) do
                local okP, preset = pcall(presets.get, t)
                if okP and type(preset) == "table" and preset.class == "building" then
                    local d = distance2(q.x, q.y, x, y)
                    if bestD == nil or d < bestD then best, bestD, typeId = q, d, t end
                    break
                end
            end
        end
        if best == nil then return say(player, "IGUI_ALJ_Homes_NoHouseSquad") end
        local okP, preset = pcall(presets.get, typeId)
        local ceiling = math.max(1, math.min(H.hardCeiling, math.floor(tonumber(okP and preset.garrison and preset.garrison.max) or 8)))
        local n = math.min(#(best.members or {}), ceiling)
        local spot = { x = math.floor(x), y = math.floor(y), bounds = { x1 = x1, y1 = y1, x2 = x2 - 1, y2 = y2 - 1, z = 0 } }
        local hours = J.worldHours()
        local site, why = H.settle(best.factionId, typeId, spot, hours, { garrisonCount = n, foundedBy = best.name })
        if site == nil then
            local reasons = { player_base = "IGUI_ALJ_Homes_PlayerBase", city_quota = "IGUI_ALJ_Homes_CityQuota", site_cap = "IGUI_ALJ_Homes_SiteCap" }
            return say(player, "IGUI_ALJ_Homes_FoundItFailed", reasons[why] and J.t(reasons[why]) or tostring(why))
        end
        H.moveIn(best, site.id, n, hours)
        H.metrics.founded = H.metrics.founded + 1
        say(player, "IGUI_ALJ_Homes_HoldBuilding", string.format("%s (%s, %d)", tostring(best.name), tostring(best.factionId), n), typeId, site.id)
    end,
    -- Spawn the nearest built outpost's garrison now, even with you right there.
    man = function(player)
        local x, y = hereOf(player)
        local director = ProjectALife.OutpostDirector
        if x == nil or director == nil or type(director.garrisonNow) ~= "function" then return say(player, "IGUI_ALJ_Homes_NoDirector") end
        local site = nearestSite(x, y)
        if site == nil then return say(player, "IGUI_ALJ_Homes_NoOutposts") end
        if site.state == "proposed" then return say(player, "IGUI_ALJ_Homes_NotBuilt", site.id) end
        if site.state == "garrisoned" then return say(player, "IGUI_ALJ_Homes_AlreadyManned", site.id) end
        local ok, started = pcall(director.garrisonNow, site, player, J.worldHours())
        if ok and started then say(player, "IGUI_ALJ_Homes_Manning", site.id)
        else say(player, "IGUI_ALJ_Homes_WontMan", site.id, tostring(site.state)) end
    end,
    info = function(player)
        local x, y = hereOf(player)
        if x == nil then return end
        local site, d = nearestSite(x, y)
        if site == nil then return say(player, "IGUI_ALJ_Homes_NoOutposts") end
        say(player, "IGUI_ALJ_Homes_Info", H.describe(site, H.garrisonCounts()), d or -1)
    end,
    -- Send the nearest squad of the outpost's faction there now (ignores nomads, chance and radius).
    send = function(player)
        local x, y = hereOf(player)
        local site = x and nearestSite(x, y)
        if site == nil then return say(player, "IGUI_ALJ_Homes_NoOutposts") end
        if H.roomAt(site, H.garrisonCounts()) <= 0 then return say(player, "IGUI_ALJ_Homes_NoRoom", site.id) end
        local squads = ledger()
        local best, bestD
        for _, q in ipairs(candidates(squads and squads.list(true) or {})) do
            if q.factionId == site.factionId then
                local d = distance2(q.x, q.y, site.x, site.y)
                if bestD == nil or d < bestD then best, bestD = q, d end
            end
        end
        if best == nil then return say(player, "IGUI_ALJ_Homes_NoFactionSquad", tostring(site.factionId)) end
        local ok = H.assign(best, site, J.worldHours(), "debug")
        if ok then say(player, "IGUI_ALJ_Homes_Sent", string.format("%s (%d)", tostring(best.name), #(best.members or {})),
            site.id, math.floor(math.sqrt(bestD)))
        else say(player, "IGUI_ALJ_Homes_NoRoute") end
    end,
    -- Merge every squad heading to the nearest outpost now, as if they had arrived.
    arrive = function(player)
        local x, y = hereOf(player)
        local site = x and nearestSite(x, y)
        if site == nil then return say(player, "IGUI_ALJ_Homes_NoOutposts") end
        local joined = 0
        for squadId, entry in pairs(H.data().incoming) do
            if type(entry) == "table" and entry.siteId == site.id and H.merge(squadId, entry, J.worldHours(), true) then
                joined = joined + 1
            end
        end
        say(player, "IGUI_ALJ_Homes_Arrived", joined, site.id, H.describe(site, H.garrisonCounts()))
    end,
}

local commands = {}
for name, fn in pairs(H.debug) do
    commands["homes_" .. name] = function(player, args)
        if not J.isAdminPlayer(player) then return J.notice(player, "IGUI_ALJ_AdminOnly") end
        fn(player, args)
    end
end

J.feature{
    id = "homes", option = "Homes_Enabled", default = true,
    commands = commands,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        local m = H.metrics
        local incoming = 0
        for _ in pairs(H.data().incoming) do incoming = incoming + 1 end
        local fields = { homes_assigned = delta("homes_assigned", m.assigned), homes_joined = delta("homes_joined", m.joined),
            homes_founded = delta("homes_founded", m.founded), homes_returned = delta("homes_returned", m.returned),
            homes_members = delta("homes_members", m.members), homes_incoming = incoming,
            homes_requests = delta("homes_requests", m.requests) }
        -- Why founding isn't happening: squads waiting to settle per reason (now), those that left the queue per
        -- reason and those turned away from a full queue (since the last line).
        local waiting, pending = H.waitingWhy()
        fields.homes_pending = pending
        for why, n in pairs(waiting) do fields["homes_wait_" .. tostring(why)] = n end
        for why, n in pairs(m.dropped) do
            local d = delta("homes_drop." .. tostring(why), n)
            if d > 0 then fields["homes_drop_" .. tostring(why)] = d end
        end
        local full = delta("homes_queue_full", m.queueFull)
        if full > 0 then fields.homes_queue_full = full end
        return fields
    end,
    status = function(ctx)
        local lines = {}
        local m = H.metrics
        local waiting, pending = H.waitingWhy()
        lines[1] = J.t("IGUI_ALJ_Homes_Status", enabled() and J.t("IGUI_ALJ_Status_On") or J.t("IGUI_ALJ_Status_Off", "Homes_Enabled"),
            m.assigned, m.joined, m.members, m.answered, m.founded, pending)
        -- Why founding isn't happening: who waits for what, who left the queue, how many found it full.
        local function reasons(counts)
            local keys, parts = {}, {}
            for why in pairs(counts) do keys[#keys + 1] = tostring(why) end
            table.sort(keys)
            for _, why in ipairs(keys) do
                parts[#parts + 1] = tostring(counts[why]) .. " " .. (H.whyKeys[why] and J.t(H.whyKeys[why]) or why)
            end
            return #parts > 0 and table.concat(parts, ", ") or J.t("IGUI_ALJ_Homes_Why_none")
        end
        lines[2] = J.t("IGUI_ALJ_Homes_FoundStatus", reasons(waiting), reasons(m.dropped), m.queueFull)
        local sites = registry()
        local counts = H.garrisonCounts()
        local ok, list = pcall(function() return sites and sites.list() or {} end)
        for _, site in ipairs(ok and list or {}) do
            if site.state ~= "expired" and #lines < 12 then lines[#lines + 1] = H.describe(site, counts) end
        end
        return { title = J.t("IGUI_ALJ_Homes_Title"), adminOnly = true, order = 71, lines = lines }
    end,
    install = function()
        J.wrap("homes", "ProjectALife.SquadLedger", "requestReinforcement", function(original)
            return function(outpostId, nodeId, priority, ...)
                if enabled() and J.isAuthority() then
                    local sites = registry()
                    local site = sites and sites.read(outpostId)
                    if type(site) == "table" and site.factionId ~= nil then
                        H.data().requests[tostring(outpostId)] = { factionId = site.factionId, atHours = J.worldHours() }
                        H.metrics.requests = H.metrics.requests + 1
                        J.log(string.format("homes: outpost %s (%s) asked for help", tostring(outpostId), tostring(site.factionId)))
                        return true
                    end
                end
                return original(outpostId, nodeId, priority, ...)
            end
        end)
        J.wrap("homes", "ProjectALife.OfflineDirector", "serviceSquads", function(original)
            return function(hours, now, ...)
                if enabled() and J.isAuthority() then
                    local okArrive, errArrive = pcall(H.checkArrivals, tonumber(hours) or J.worldHours())
                    if not okArrive then J.log("homes arrivals failed: " .. tostring(errArrive)) end
                    local t = J.nowMs()
                    if t >= H.nextScanMs then
                        H.nextScanMs = t + H.scanEveryMs
                        local okScan, errScan = pcall(H.scan, tonumber(hours) or J.worldHours())
                        if not okScan then J.log("homes scan failed: " .. tostring(errScan)) end
                    end
                end
                return original(hours, now, ...)
            end
        end)
        -- The people the wave creates are the joiners themselves (identity, name, state).
        J.wrap("homes", "ProjectALife.ActorRegistry", "create", function(original)
            return function(spec, ...)
                if enabled() then pcall(H.applyIdentity, spec) end
                return original(spec, ...)
            end
        end)
        -- The garrison wave for our joiners spawns their own profiles. They are people who already exist, not a new
        -- spawn: A-Life (1.3.14) refuses a wave whose faction, or a profile's home faction, is past its season unless
        -- it is an admin pick, and would refuse it on every try for ever (mixed homes are mostly short-season lone and
        -- pair factions). A refusal all the same is noted for H.watchWaves.
        J.wrap("homes", "ProjectALife.DebugService", "spawnEncounter", function(original)
            return function(player, args, allowAdminFlags, ...)
                local joined
                if enabled() and type(args) == "table" and args.outpostId ~= nil
                        and args.encounterId == "outpost:" .. tostring(args.outpostId) and type(args.profileIds) == "table" then
                    local list = H.data().joiners[args.outpostId]
                    if type(list) == "table" and #list > 0 then
                        local ids = {}
                        for index, id in ipairs(args.profileIds) do ids[index] = id end
                        local k = math.min(#list, #ids)
                        for index = 1, k do ids[#ids - k + index] = list[index] end
                        args.profileIds = ids
                        args.adminPick = true
                        joined = args.outpostId
                        H.metrics.swapped = H.metrics.swapped + k
                    end
                end
                local ok, why, result = original(player, args, allowAdminFlags, ...)
                if joined ~= nil and not ok then pcall(H.noteRefusal, joined, why) end
                return ok, why, result
            end
        end)
    end,
}

if Events ~= nil and Events.OnInitGlobalModData then
    Events.OnInitGlobalModData.Add(function() H.ready = true end)
end

return H
