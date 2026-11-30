-- Residents' news: what happened at each base, for the People window's News tab (and a note on screen
-- for the bigger things: back from a mission, someone died, bitten, left, a raid).
--   R.data().news[baseId] = { { h = game hours, k = text key, a = { args } }, ... }   newest last, at most keep
-- Args are plain values (strings, numbers); the key is translated on the client that shows it.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local N = { keep = 30 }
R.news = N

local function list(baseId)
    local data = R.data()
    data.news = type(data.news) == "table" and data.news or {}
    data.news[baseId] = type(data.news[baseId]) == "table" and data.news[baseId] or {}
    return data.news[baseId]
end

-- The online players who manage this base (they get the note).
function N.managers(base)
    local out, B = {}, J.BaseAreas
    local players = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(players, "size")
    if (tonumber(size) or 0) == 0 and type(getSpecificPlayer) == "function" then   -- single player
        local p = getSpecificPlayer(0)
        if p then out[1] = p end
        return out
    end
    for i = 0, (tonumber(size) or 0) - 1 do
        local p = players:get(i)
        local who = B.who(p)
        if B.canManage(base, who.key, who.faction, who.admin) then out[#out + 1] = p end
    end
    return out
end

-- Add one item (notify: also a note on screen for the base's people online).
function N.add(baseId, key, args, notify)
    if baseId == nil or key == nil then return false end
    local items = list(baseId)
    items[#items + 1] = { h = J.worldHours(), k = key, a = args or {} }
    while #items > N.keep do table.remove(items, 1) end
    if notify then
        local base = J.BaseAreas.base(baseId)
        if base then for _, p in ipairs(N.managers(base)) do J.notice(p, key, unpack(args or {})) end end
    end
    return true
end

-- The latest items for these bases, newest first: { { h, k, a, base } }.
function N.recent(bases, limit)
    local out = {}
    for _, base in ipairs(bases) do
        for i, item in ipairs(list(base.id)) do out[#out + 1] = { h = item.h, k = item.k, a = item.a, base = base.name, i = i } end
    end
    -- newest first; the same game minute: the one added later first
    table.sort(out, function(a, b) if (a.h or 0) ~= (b.h or 0) then return (a.h or 0) > (b.h or 0) end return a.i > b.i end)
    while #out > (limit or 40) do table.remove(out) end
    return out
end

local function nameOf(uid)
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local record = reg and reg.read(uid)
    return J.nameOf(record, "IGUI_ALJ_Missions_SomeoneName"), record   -- (the key: each reader's game words it)
end

local function residentBase(record)
    local resident = record and R.residentOf(record)
    return resident and resident.baseId or nil
end

J.on("missionStarted", function(e)
    -- (a roster trip, docs/schedule.md §2.12, S17a: the schedule sent them, and the line says when they are due back; the
    -- trip's name goes as a key, which the client that shows the line translates)
    if e.roster ~= nil and tonumber(e.backBy) ~= nil and R.missions and type(R.missions.clockAt) == "function" then
        return N.add(e.baseId, "IGUI_ALJ_Roster_TripLeft", { e.count or 1, "IGUI_ALJ_Roster_Trip_" .. tostring(e.kind), R.missions.clockAt(e.backBy) })
    end
    local kind = R.missions and R.missions.labelKeys and R.missions.labelKeys[e.kind] or tostring(e.kind)   -- (a key: the reader's language)
    N.add(e.baseId, "IGUI_ALJ_News_MissionOut", { e.count or 1, kind })
end)
J.on("missionReturned", function(e) N.add(e.baseId, "IGUI_ALJ_News_MissionBack", { e.line or "" }, true) end)   -- (keyed: Missions.returnHome)
J.on("missionLost", function(e) N.add(e.baseId, "IGUI_ALJ_News_MissionLost", {}, true) end)
-- A faction's people set to treat other players as hostile, or not (HostileFaction): at its first base, a note to its people.
J.on("factionHostility", function(e)
    if e.baseId ~= nil then N.add(e.baseId, e.newsKey or (e.on and "IGUI_ALJ_News_HostileOn" or "IGUI_ALJ_News_HostileOff"), { tostring(e.by or "?") }, true) end
end)
J.on("residentsJoined", function(e) N.add(e.baseId, "IGUI_ALJ_News_Joined", { e.count or 1 }) end)
J.on("residentsLeft", function(e) N.add(e.baseId, "IGUI_ALJ_News_Left", { e.count or 1, tostring(e.reason or "") }, true) end)
J.on("residentsEvicted", function(e) N.add(e.baseId, "IGUI_ALJ_News_Evicted", { e.count or 1 }, true) end)
J.on("residentsHungry", function(e) N.add(e.baseId, "IGUI_ALJ_News_Hungry", {}, true) end)
-- Needs started costing someone health (Needs' "residentWeakening", once an episode): named, so a crew weakening together
-- overnight isn't a mystery.
N.weakKeys = { thirst = "IGUI_ALJ_News_WeakThirst", hunger = "IGUI_ALJ_News_WeakHunger", sickness = "IGUI_ALJ_News_WeakSickness" }
J.on("residentWeakening", function(e)
    local key = type(e) == "table" and N.weakKeys[e.cause] or nil
    if key == nil or e.baseId == nil then return end
    N.add(e.baseId, key, { (nameOf(e.uid)) }, true)
end)
-- (freed: on the schedule their locked row's Train shift is Free now, docs/schedule.md §2.11)
J.on("residentTrained", function(e) local name = nameOf(e.uid) N.add(e.baseId, e.freed and "IGUI_ALJ_News_TrainedFree" or "IGUI_ALJ_News_Trained", { name, R.specialtyKeys and R.specialtyKeys[e.conduct] or (R.specialtyLabel and R.specialtyLabel(e.conduct) or tostring(e.conduct)) }) end)
J.on("npcInfected", function(e)
    local name, record = nameOf(e.uid)
    local baseId = residentBase(record)
    if baseId then N.add(baseId, "IGUI_ALJ_News_Bitten", { name }, true) end
end)
-- What our own code killed them with (Services/Deaths.lua's cause): A-Life calls those "zombie".
N.causeKeys = { bled_out = "IGUI_ALJ_News_BledOut", hunger = "IGUI_ALJ_News_Hunger", thirst = "IGUI_ALJ_News_Thirst",
    sickness = "IGUI_ALJ_News_Sickness", burned = "IGUI_ALJ_News_Burned", turned = "IGUI_ALJ_News_Turned", bite = "IGUI_ALJ_News_Bite" }
-- (as keys, J.keyed: the news is worded in each reader's language)
function N.howDied(e)
    local byCause = e.cause and N.causeKeys[e.cause] or nil
    -- (a bleed-out from someone's hit still names them; a fire never does: A-Life names whoever hit them last)
    if byCause and not (e.cause == "bled_out" and (e.kind == "player" or e.kind == "actor")) then return byCause end
    if e.kind == "player" and type(e.actor) == "table" and not J.NpcHits.within(e.actor.uid, e.key) then return "" end   -- (only A-Life's stale name)
    return e.kind == "zombie" and "IGUI_ALJ_News_ByZombies" or e.kind == "player" and J.keyed("IGUI_ALJ_News_ByPlayer", tostring(e.key))
        or e.kind == "actor" and "IGUI_ALJ_News_ByNpc" or ""
end
J.on("actorDied", function(e)
    local record = e.actor
    local baseId = residentBase(record)
    if baseId == nil then return end
    N.add(baseId, "IGUI_ALJ_News_Died", { J.nameOf(record, "IGUI_ALJ_Missions_SomeoneName"), N.howDied(e) }, true)
end)
-- Visiting traders (Features/Traders sends its own notes; these are the News tab's lines).
J.on("traderArrived", function(e)
    if not J.TraderGoods.isTrader(e.kind) then return end   -- (refugees have their own event: refugeesArrived)
    N.add(e.baseId, "IGUI_ALJ_News_TraderArrived", { tostring(e.faction), "IGUI_ALJ_Traders_Archetype_" .. tostring(e.archetype) })
end)
J.on("traderLeft", function(e)
    if e.reason == "killed" then N.add(e.baseId, "IGUI_ALJ_News_TraderAllDead", { tostring(e.faction) })
    else N.add(e.baseId, "IGUI_ALJ_News_TraderLeft", { tostring(e.faction), e.sold or 0, e.bought or 0 }) end
end)
-- The farmer's harvest (Farmer.lua): one line a farmer while they bring a field in, its count added to, so a field of
-- plants picked over a few ticks reads as one harvest. A new line after N.harvestHours, or once another line came between.
N.harvestHours = 3
function N.harvest(e)
    if e == nil or e.baseId == nil or (tonumber(e.crops) or 0) <= 0 then return false end
    local items = list(e.baseId)
    local last = items[#items]
    if last ~= nil and last.k == "IGUI_ALJ_News_FarmerHarvest" and type(last.a) == "table" and last.uid == e.uid
        and J.worldHours() - (tonumber(last.h) or -math.huge) <= N.harvestHours then
        last.a[2] = (tonumber(last.a[2]) or 0) + e.crops
        last.h = J.worldHours()
        return true
    end
    N.add(e.baseId, "IGUI_ALJ_News_FarmerHarvest", { e.name or "IGUI_ALJ_Missions_SomeoneName", e.crops })
    items[#items].uid = e.uid
    return true
end
J.on("cropsHarvested", N.harvest)
J.on("traderKilled", function(e) N.add(e.baseId, "IGUI_ALJ_News_TraderKilled", { tostring(e.faction) }) end)
-- Refugees at the gate (Features/Traders/Refugees.lua): arrived, and gone once their stay ran out.
J.on("refugeesArrived", function(e) N.add(e.baseId, "IGUI_ALJ_News_RefugeesArrived", { tostring(e.baseName or e.baseId) }) end)
J.on("refugeesFled", function(e) N.add(e.baseId, "IGUI_ALJ_News_RefugeesFled", { tostring(e.faction) }) end)
J.on("refugeesLeft", function(e)
    if e.reason == "time" then N.add(e.baseId, "IGUI_ALJ_News_RefugeesLeft", {}) end
end)
J.on("traderFled", function(e) N.add(e.baseId, "IGUI_ALJ_News_TraderFled", { tostring(e.faction) }) end)
J.on("siege", function(e)
    for id, base in pairs(J.BaseAreas.data().bases) do
        if base.siteId ~= nil and base.siteId == e.siteId then
            N.add(id, e.attackersWin and "IGUI_ALJ_News_RaidLost" or "IGUI_ALJ_News_RaidHeld", { e.defendersLeft or 0 }, true)
        end
    end
end)

return N
