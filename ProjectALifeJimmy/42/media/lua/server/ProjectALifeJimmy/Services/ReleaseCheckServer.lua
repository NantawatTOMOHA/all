-- Release check, server side (or single player): what the release check's "Set it up" changes where the world lives
-- (client Services/ReleaseCheckSetups.lua sends these; in single player it calls them straight), and the facts its
-- "Run test" reads (client Services/ReleaseCheckAuto.lua asks through the self-test's "selftest_query": SelfTestServer.lua
-- S.answer hands every "rc_*" question to RCS.facts). Admin only, like the rest of Debug.
--   relcheck_time  { hour, within }               the game clock to that hour (night, day, trader hours), only ever
--                                                 forward (RC.setClock: an earlier hour is the next day's); left as
--                                                 it is when already within `within` hours past it
--   relcheck_calm  { }                            the release check's hostile spawn removed (A-Life's own purge) and
--                                                 the base alarm ended for the residents of your nearest base
--   relcheck_spawn { kind = "hostiles" | "neutral" | "creator", profileId }
--                                                 A-Life's own spawn (DebugService.spawnEncounter): a hostile group
--                                                 outside your nearest base, or one neutral NPC (a Creator preset's)
--                                                 a few tiles from you, outside any player base (A-Life refuses a
--                                                 spawn inside one: RCS.clearSpot)
--   relcheck_give  { items = { fullType, ... } }  things into your inventory (a walkie-talkie switched on with a
--                                                 battery, a gun loaded)
--   relcheck_stock { kind, items = { [fullType] = n } }   into the first store of that kind at your nearest base (with
--                                                 none, the first store tile there holds that kind too: RCS.storeFor)
--   relcheck_topup { uid }                        that resident's next store top-up comes at the next game minute
--   relcheck_medic { }                            a resident at your nearest base becomes its medic (A-Life's conduct)
--   relcheck_stealth { }                          a resident at your nearest base takes the Stealth specialty (conduct)
--   relcheck_standing { }                         some standing with the faction of the nearest NPC who isn't yours
--                                                 (else any of A-Life's factions): the Standing debug nudge
--   relcheck_trader_stay { }                      the trader of a party visiting your nearest base stays (TraderShop's
--                                                 join, past its conditions; a bed made for them if the base is full)
--   relcheck_dropbox { }                          your nearest base gets a drop box (the container nearest you that
--                                                 isn't a store) holding a pistol, a box of rounds, beans, a bandage
--                                                 and a plank, and a store of each of their kinds (RCS.storeFor)
--   relcheck_quartermaster { }                    a resident there becomes the quartermaster, working now (their
--                                                 shift now a Work cell on the schedule; the job by tiredness)
--   relcheck_rotten { }                           a rotten tomato in the Food store and one in the drop box
--   relcheck_woodcutter, _carpenter, _forager (branches), _farmer { }
--                                                 a resident there works at that job now, as the quartermaster's
--   relcheck_pantry_food { }                      four foods in the Food store there, tagged, in the reverse of the
--                                                 pantry's order (0.8.1: RCS.pantryFood)
-- Every number is in docs/tuning.md ("Release check").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/ReleaseChecks"
require "ProjectALifeJimmy/Services/DebugSpawn"
local J = ProjectALifeJimmy

local RCS = J.ReleaseCheckServer or {}
J.ReleaseCheckServer = RCS

RCS.hostileOut = 30      -- the hostile group is put this many tiles outside the base's grounds (west of them) ...
RCS.hostileCount = 3     -- ... this many of them
RCS.noBaseOut = 45       -- with no base: this far from you
RCS.npcGap = 6           -- the neutral (or Creator preset) NPC appears this many tiles east of you
RCS.nearTiles = 40       -- "rc_near": NPCs within this many tiles of you
RCS.tradeTiles = 8       -- "rc_trade": the nearest NPC within this many tiles
RCS.newsKept = 12        -- "rc_base": the base's newest news lines
RCS.homeMargin = 20      -- a resident counts as at the base within this many tiles of one of its areas
RCS.setupTiles = 60      -- spawns and store contents go to your base only while you're within this many tiles of it
RCS.maxHour = 23.99
RCS.clearFar = 24        -- a neutral spawn is moved out of a player base at most this many tiles from you (RCS.clearSpot)
RCS.clearStep = 2        -- ... looking this many tiles further each time
RCS.standingPoints = 10  -- relcheck_standing: this many points with the faction

local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function B() return J.BaseAreas end
local function R() return J.Residents end
local function server() return type(isServer) == "function" and isServer() == true end

local function posOf(player)
    local _, x = J.call(player, "getX")
    local _, y = J.call(player, "getY")
    local _, z = J.call(player, "getZ")
    if tonumber(x) == nil or tonumber(y) == nil then return nil end
    return tonumber(x), tonumber(y), math.floor(tonumber(z) or 0)
end

local function copy(value, depth)
    if type(value) ~= "table" or (depth or 0) > 6 then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v, (depth or 0) + 1) end
    return out
end

-- ---------------------------------------------------------------- the base
-- The rectangle round every area of a base, or nil.
function RCS.grounds(base)
    local Bs = B()
    if Bs == nil or type(base) ~= "table" then return nil end
    local r
    for _, a in ipairs(Bs.areasOf(base.id)) do
        if r == nil then r = { x1 = a.x1, y1 = a.y1, x2 = a.x2, y2 = a.y2 }
        else r.x1, r.y1, r.x2, r.y2 = math.min(r.x1, a.x1), math.min(r.y1, a.y1), math.max(r.x2, a.x2), math.max(r.y2, a.y2) end
    end
    return r
end

-- Tiles from (x, y) to a rectangle (0 inside it).
function RCS.gap(rect, x, y)
    local dx = math.max(rect.x1 - x, 0, x - rect.x2)
    local dy = math.max(rect.y1 - y, 0, y - rect.y2)
    return math.sqrt(dx * dx + dy * dy)
end

-- The nearest base that is yours (you made it, or it's yours or your faction's: an admin's say over every base doesn't
-- count, so a setup never lands at someone else's), and its rectangle; nil without one. maxGap: only a base within that
-- many tiles of you; name: only a base of that name (the test base, past a nearer one of yours).
function RCS.baseFor(player, maxGap, name)
    local Bs = B()
    if Bs == nil then return nil end
    local who = Bs.who(player)
    local x, y = posOf(player)
    local best, bestRect, bestGap
    for _, base in ipairs(Bs.basesFor(who.key, who.faction, false)) do
        local rect = (name == nil or base.name == name) and RCS.grounds(base) or nil
        if rect ~= nil then
            local gap = x and RCS.gap(rect, x, y) or 0
            if bestGap == nil or gap < bestGap then best, bestRect, bestGap = base, rect, gap end
        end
    end
    if best ~= nil and maxGap ~= nil and (x == nil or bestGap > maxGap) then return nil end
    return best, bestRect
end

-- Is (x, y) at this base (within margin of one of its areas)?
function RCS.atBase(base, x, y, margin)
    local Bs = B()
    if Bs == nil or x == nil then return false end
    for _, a in ipairs(Bs.areasOf(base.id)) do
        if x >= a.x1 - margin and x <= a.x2 + margin and y >= a.y1 - margin and y <= a.y2 + margin then return true end
    end
    return false
end

-- Above the ground floor on a square in no building (a roof, as A-Life's own search finds them), where it's loaded here.
function RCS.onRoof(x, y, z)
    if x == nil or (tonumber(z) or 0) < 1 or type(getCell) ~= "function" then return false end
    local okC, cell = pcall(getCell)
    local _, sq = J.call(okC and cell or nil, "getGridSquare", math.floor(x), math.floor(y), math.floor(z))
    if sq == nil then return false end
    local _, building = J.call(sq, "getBuilding")
    return building == nil
end

-- A resident row (RCS.npcRow) on a roof: upstairs on a square in no building, and either outside the base's areas or on
-- another floor than their target's (post or spot): a guard up the base's own tower or on its balcony is where they belong.
function RCS.roofFor(base, row)
    if type(row) ~= "table" or not RCS.onRoof(row.x, row.y, row.z) then return false end
    if not RCS.atBase(base, row.x, row.y, 0) then return true end
    local target = type(row.target) == "table" and row.target or nil
    return J.floorOf(target and target.z) ~= (tonumber(row.z) or 0)
end

-- ---------------------------------------------------------------- commands
-- Each returns true or false, the key to show and its argument.
RCS.run = {}

function RCS.run.time(player, args)
    local hour = tonumber(type(args) == "table" and args.hour or nil)
    if hour == nil or type(getGameTime) ~= "function" then return false, "IGUI_ALJ_RelCheck_SetupFailed" end
    hour = math.max(0, math.min(RCS.maxHour, hour))
    local before = J.timeOfDay()
    local plan = J.ReleaseChecks.setClock(hour, tonumber(args.within))
    J.log(string.format("release check: clock set to %.2f by %s (%s, it was %.2f)", hour, tostring(J.playerKey(player)),
        plan == "keep" and "left as it was: already there" or (plan == "next" and "the next day: the world never goes back" or tostring(plan)),
        tonumber(before) or -1))
    if plan == "keep" then hour = tonumber(before) or hour end
    return plan ~= nil, plan ~= nil and "IGUI_ALJ_RelCheck_SetupDone_Time" or "IGUI_ALJ_RelCheck_SetupFailed",
        string.format("%02d:%02d", math.floor(hour), math.floor(J.mod(hour, 1) * 60))
end

-- Calm: the hostile group the release check last spawned is removed (A-Life's DebugService.purgeActor, each of the
-- spawn's people and anyone of their group), and the base alarm ends for the residents of your nearest base
-- (jimmyAlarmUntil and its muster point cleared). Run all's beds step came straight after the base alarm's, with its
-- hostiles still fighting the crew: nobody could lie down. Returns how many it removed and how many alarms it ended.
function RCS.calm(player)
    local removed, ended, loading = 0, 0, false
    local reg, service = actors(), ProjectALife and ProjectALife.DebugService
    local spawn = RCS.spawns.hostiles
    if spawn ~= nil and reg ~= nil and service ~= nil and type(service.purgeActor) == "function" and type(service.groupStatus) == "function" then
        local ok, outcome = pcall(service.groupStatus, spawn.requestId)
        -- (a group still loading: A-Life has no actor list for it yet - its record is kept for the next calm to purge it)
        loading = ok and type(outcome) == "table" and outcome.completed == false and type(outcome.actorUids) ~= "table"
        local uids, groups = {}, {}
        for _, uid in ipairs(ok and type(outcome) == "table" and type(outcome.actorUids) == "table" and outcome.actorUids or {}) do
            uids[uid] = true
            local record = reg.read(uid)
            local g = type(record) == "table" and type(record.memory) == "table" and record.memory.groupId or nil
            if type(g) == "string" and g ~= "" then groups[g] = true end
        end
        local doomed = {}
        local function pick(record)
            if type(record) ~= "table" or record.uid == nil or record.lifecycle == "dead" then return end
            local m = type(record.memory) == "table" and record.memory or {}
            if R() ~= nil and R().residentOf(record) ~= nil then return end   -- (never one of yours)
            if uids[record.uid] or (type(m.groupId) == "string" and groups[m.groupId]) then doomed[#doomed + 1] = record end
        end
        if type(reg.each) == "function" then pcall(reg.each, pick) end
        for _, record in ipairs(doomed) do
            local okP, done = pcall(service.purgeActor, record, "aljrelcheck_calm")
            if okP and done then removed = removed + 1 end
        end
        if not loading then RCS.spawns.hostiles = nil end
    end
    local base = RCS.baseFor(player, RCS.setupTiles)
    if base ~= nil and reg ~= nil and R() ~= nil then
        for _, record in ipairs(R().residents(base.id)) do
            local m = type(record.memory) == "table" and record.memory or {}
            if m.jimmyAlarmUntil ~= nil or m.jimmyAlarmLead ~= nil then
                if reg.update(record.uid, record.revision, function(x) x.memory.jimmyAlarmUntil, x.memory.jimmyAlarmLead = nil, nil end) ~= nil then
                    ended = ended + 1
                end
            end
        end
    end
    J.log(string.format("release check: calm by %s - %d of the release check's hostiles removed, the alarm ended for %d resident(s)%s%s",
        tostring(J.playerKey(player)), removed, ended, base and (" at " .. tostring(base.id)) or " (no base near)",
        loading and "; their group is still loading: calm again once it has" or ""))
    return removed, ended, loading
end

function RCS.run.calm(player)
    local removed, _, loading = RCS.calm(player)
    return true, loading and "IGUI_ALJ_RelCheck_SetupDone_CalmLoading" or "IGUI_ALJ_RelCheck_SetupDone_Calm", removed
end

-- A spot for a neutral spawn: (x, y) when A-Life wouldn't refuse it as inside a player base (SpawnPolicy.inPlayerBase,
-- its own test, margin included), else the nearest that isn't, RCS.npcGap + RCS.clearStep * k tiles east, west, south or
-- north of the player, up to RCS.clearFar. The scenario's base is 25 tiles across, and six tiles east of the player in it
-- was inside it: A-Life took the request, then refused it ("inside_player_base"). Returns x, y (unchanged when it can't
-- tell, or nothing clears).
function RCS.clearSpot(px, py, z)
    local policy = ProjectALife and ProjectALife.SpawnPolicy
    if policy == nil or type(policy.inPlayerBase) ~= "function" then return px + RCS.npcGap, py end
    local function clear(x, y)
        local ok, inside = pcall(policy.inPlayerBase, { x = x + 0.5, y = y + 0.5, z = z or 0 })
        return ok and inside ~= true
    end
    local d = RCS.npcGap
    while d <= RCS.clearFar do
        for _, o in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local x, y = px + o[1] * d, py + o[2] * d
            if clear(x, y) then return x, y end
        end
        d = d + RCS.clearStep
    end
    return px + RCS.npcGap, py
end

-- Where a spawn goes and how: A-Life's spawnEncounter arguments, or nil and why.
function RCS.spawnArgs(player, args)
    local kind = type(args) == "table" and args.kind or nil
    local x, y, z = posOf(player)
    if x == nil then return nil, "IGUI_ALJ_RelCheck_SetupFailed" end
    local a = { distance = 0, playerKeepOut = 0, requestId = "aljrelcheck:" .. tostring(kind) .. ":" .. tostring(J.nowMs()) }
    if kind == "hostiles" then
        local _, rect = RCS.baseFor(player, RCS.setupTiles)
        a.mode, a.count, a.playerStance, a.z = "hunt", RCS.hostileCount, "hostile", 0
        if rect ~= nil then
            a.x, a.y = rect.x1 - RCS.hostileOut, math.floor((rect.y1 + rect.y2) / 2)
        else
            a.x, a.y = math.floor(x) - RCS.noBaseOut, math.floor(y)
        end
    elseif kind == "neutral" or kind == "creator" then
        a.mode, a.count, a.playerStance = "guard", 1, "neutral"
        a.x, a.y = RCS.clearSpot(math.floor(x), math.floor(y), z)
        a.z = z
        a.moduleOverrides = { leader = "off" }
        if kind == "creator" then
            if type(args.profileId) ~= "string" or args.profileId == "" then return nil, "IGUI_ALJ_RelCheck_NoCreatorPreset" end
            a.profileId = args.profileId
        end
    else
        return nil, "IGUI_ALJ_RelCheck_SetupFailed"
    end
    return a
end

function RCS.run.spawn(player, args)
    local a, why = RCS.spawnArgs(player, args)
    if a == nil then return false, why end
    local ok, reason = J.DebugSpawn.ask(player, a)
    if reason == "no_spawner" then return false, "IGUI_ALJ_RelCheck_NoSpawner" end
    if not ok then
        J.log("release check: spawn " .. tostring(args.kind) .. " refused: " .. tostring(reason))
        return false, "IGUI_ALJ_RelCheck_SpawnRefused", tostring(reason)
    end
    J.log(string.format("release check: asked A-Life for %s (%d) at %d,%d (%s)", tostring(args.kind), a.count, a.x, a.y, a.requestId))
    RCS.spawns[tostring(args.kind)] = { requestId = a.requestId, kind = args.kind, x = a.x, y = a.y, z = a.z or 0, atMs = J.nowMs(), count = a.count }
    return true, "IGUI_ALJ_RelCheck_SetupDone_Spawn", string.format("%d,%d", a.x, a.y)
end

-- The last spawn of each kind ({ requestId, x, y, z, atMs, count }): what the setup waits on (RCS.spawnStatus).
RCS.spawns = RCS.spawns or {}

-- How a spawn went (Services/DebugSpawn.lua DS.status, A-Life's own group outcome): "waiting"; "done" and the uids that
-- are there; or "failed" and why.
function RCS.spawnStatus(spawn)
    if type(spawn) ~= "table" then return "failed", "never asked" end
    return J.DebugSpawn.status(spawn.requestId)
end

-- An item made ready for the check: a radio on with a battery, a gun loaded.
function RCS.ready(item)
    local _, dd = J.call(item, "getDeviceData")
    if dd ~= nil then
        J.call(dd, "setHasBattery", true)
        J.call(dd, "setPower", 1.0)
        J.call(dd, "setIsTurnedOn", true)
    end
    local _, max = J.call(item, "getMaxAmmo")
    if (tonumber(max) or 0) > 0 then
        J.call(item, "setContainsClip", true)
        J.call(item, "setCurrentAmmoCount", tonumber(max))
        J.call(item, "setRoundChambered", true)
    end
end

function RCS.run.give(player, args)
    local _, inventory = J.call(player, "getInventory")
    if inventory == nil then return false, "IGUI_ALJ_RelCheck_SetupFailed" end
    local n = 0
    for _, fullType in ipairs(type(args) == "table" and type(args.items) == "table" and args.items or {}) do
        local ok, item = J.call(inventory, "AddItem", tostring(fullType))
        if ok and item ~= nil and item ~= false then
            RCS.ready(item)
            if server() and type(sendAddItemToContainer) == "function" then pcall(sendAddItemToContainer, inventory, item) end
            n = n + 1
        end
    end
    return n > 0, n > 0 and "IGUI_ALJ_RelCheck_SetupDone_Give" or "IGUI_ALJ_RelCheck_SetupFailed", n
end

-- The item container on a tile, or nil.
function RCS.containerOn(x, y, z)
    if type(getCell) ~= "function" then return nil end
    local okCell, cell = pcall(getCell)
    local _, square = J.call(okCell and cell or nil, "getGridSquare", x, y, z or 0)
    local _, objects = J.call(square, "getObjects")
    local _, size = J.call(objects, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, container = J.call(objects:get(i), "getContainer")
        if container ~= nil then return container end
    end
    return nil
end

-- The first store of kind at base; with none, the first store tile of any kind holds kind too (the scenario's base has a
-- Weapons and a Materials store only, so "stock the Ammo store" and "the Medical store" had nowhere to go). Returns the
-- store and whether it was marked now, or nil.
function RCS.storeFor(base, kind, who)
    local Bs = B()
    local st = Bs.storesOf(base, kind)[1]
    if st ~= nil then return st, false end
    for _, other in ipairs(Bs.storesOf(base)) do
        -- (never the drop box or the compost bin: what's sorted out of the box would stay in it)
        local ok = not (other.kinds.dropbox or other.kinds.compost) and Bs.setStore(base.id, other.x, other.y, other.z, kind, true, who)
        if ok then
            J.log(string.format("release check: the store at %d,%d,%d of %s holds %s too", other.x, other.y, other.z or 0, tostring(base.id), tostring(kind)))
            return Bs.storesOf(base, kind)[1] or other, true
        end
    end
    return nil
end

function RCS.run.stock(player, args)
    local base = RCS.baseFor(player, RCS.setupTiles)
    if base == nil then return false, "IGUI_ALJ_RelCheck_NoBase" end
    local kind = type(args) == "table" and args.kind or nil
    local st = RCS.storeFor(base, kind, B().who(player))
    if st == nil then return false, "IGUI_ALJ_RelCheck_NoStore", J.StoreKinds and J.StoreKinds.nameKeys[kind] or tostring(kind) end
    local container = RCS.containerOn(st.x, st.y, st.z)
    if container == nil then return false, "IGUI_ALJ_RelCheck_SetupFailed" end
    local n = 0
    for fullType, count in pairs(type(args.items) == "table" and args.items or {}) do
        for _ = 1, math.max(0, math.floor(tonumber(count) or 0)) do
            local ok, item = J.call(container, "AddItem", tostring(fullType))
            if ok and item ~= nil and item ~= false then
                n = n + 1
                if server() and type(sendAddItemToContainer) == "function" then pcall(sendAddItemToContainer, container, item) end
            end
        end
    end
    return n > 0, n > 0 and "IGUI_ALJ_RelCheck_SetupDone_Stock" or "IGUI_ALJ_RelCheck_SetupFailed", n
end

-- A resident's next top-up from the stores comes at the next game minute (Manage.tickTopUp draws once per resident per
-- half game hour: one an earlier fight started would hold this one back).
function RCS.run.topup(player, args)
    local manage = R() and R().manage or nil
    local uid = type(args) == "table" and args.uid or nil
    if manage == nil or type(manage.toppedAt) ~= "table" or uid == nil then return false, "IGUI_ALJ_RelCheck_SetupFailed" end
    manage.toppedAt[uid] = nil
    return true, "IGUI_ALJ_RelCheck_SetupDone_TopUp"
end

-- A resident at your nearest base takes one of A-Life's conducts (specialties), switched on in their overrides (what
-- training writes, Manage.tickTraining). One who already has it stays. Returns ok, key, their name.
function RCS.giveConduct(player, conduct, doneKey, hadKey)
    local base = RCS.baseFor(player, RCS.setupTiles)
    if base == nil then return false, "IGUI_ALJ_RelCheck_NoBase" end
    local reg, Rs = actors(), R()
    if reg == nil or Rs == nil then return false, "IGUI_ALJ_RelCheck_SetupFailed" end
    local pick
    for _, record in ipairs(Rs.residents(base.id)) do
        local m = type(record.memory) == "table" and record.memory or {}
        if record.lifecycle == "active" and m.jimmyMission == nil then
            if m.conduct == conduct then return true, hadKey, J.nameOf(record, record.uid) end
            if pick == nil then pick = record end
        end
    end
    if pick == nil then return false, "IGUI_ALJ_RelCheck_NoResidentAtBase" end
    local done = reg.update(pick.uid, pick.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        local old = r.memory.conduct
        r.memory.conduct = conduct
        r.memory.moduleOverrides = type(r.memory.moduleOverrides) == "table" and r.memory.moduleOverrides or {}
        if old and old ~= conduct then r.memory.moduleOverrides[old] = nil end
        r.memory.moduleOverrides[conduct] = "on"
    end) ~= nil
    if not done then return false, "IGUI_ALJ_RelCheck_SetupFailed" end
    local name = J.nameOf(pick, pick.uid)
    J.log(string.format("release check: %s (%s) has the %s conduct at %s now, by %s", tostring(pick.uid), name, conduct, tostring(base.id),
        tostring(J.playerKey(player))))
    return true, doneKey, name
end

-- The base's medic (Medic.lua's isMedic reads the conduct).
function RCS.run.medic(player)
    return RCS.giveConduct(player, "medic", "IGUI_ALJ_RelCheck_SetupDone_Medic", "IGUI_ALJ_RelCheck_SetupDone_MedicHad")
end

-- A stealth resident (A-Life's Stealth specialty), for the at-home step: they sneak everywhere but at home.
function RCS.run.stealth(player)
    return RCS.giveConduct(player, "stealth", "IGUI_ALJ_RelCheck_SetupDone_Stealth", "IGUI_ALJ_RelCheck_SetupDone_StealthHad")
end

-- The faction to give standing with: the nearest NPC's who isn't one of your residents (and isn't your own faction),
-- else the first of A-Life's factions that isn't. nil when there's none.
function RCS.standingFaction(player)
    local S = J.StandingService
    local key = J.playerKey(player)
    local function fits(f) return type(f) == "string" and f ~= "" and not (S and type(S.isOwn) == "function" and S.isOwn(key, f)) end
    local reg = actors()
    for _, row in ipairs(RCS.facts.rc_near(player).npcs) do
        local record = not row.resident and reg and reg.read(row.uid) or nil
        if record ~= nil and fits(record.factionId) then return record.factionId end
    end
    local catalog = ProjectALife and ProjectALife.Catalog
    local current = catalog and type(catalog.current) == "table" and catalog.current or nil
    for _, faction in ipairs(current and type(current.factionOrder) == "table" and current.factionOrder or {}) do
        if type(faction) == "table" and fits(faction.id) then return faction.id end
    end
    return nil
end

-- Some standing with a faction (Standing's debug nudge: admins only, not a deed, nothing heard by rumours). A fresh save
-- has none, and the reputation tests had nothing to read.
function RCS.run.standing(player)
    local F = J.Standing
    if F == nil or type(F.debugAdd) ~= "function" then return false, "IGUI_ALJ_RelCheck_SetupFailed" end
    local factionId = RCS.standingFaction(player)
    if factionId == nil then return false, "IGUI_ALJ_RelCheck_NoFaction" end
    local label, why = F.debugAdd(player, factionId, RCS.standingPoints)
    if label == nil then return false, why or "IGUI_ALJ_RelCheck_SetupFailed" end
    return true, "IGUI_ALJ_RelCheck_SetupDone_Standing", factionId
end

-- The trader of a party visiting your nearest base, once they're there: { visit, member, index, record }, or nil.
function RCS.visitingTrader(base)
    local St, reg = J.TraderStock, actors()
    if St == nil or reg == nil then return nil end
    for _, visit in pairs(St.data().visits) do
        if St.isOpen(visit) and visit.baseId == base.id then
            for i, member in ipairs(type(visit.members) == "table" and visit.members or {}) do
                local record = member.role == "trader" and member.uid ~= nil and member.stayed ~= true and not member.dead and not member.gone
                    and reg.read(member.uid) or nil
                if record ~= nil and record.lifecycle ~= "dead" then return { visit = visit, member = member, index = i, record = record } end
            end
        end
    end
    return nil
end

-- The visiting trader stays (TraderShop's own join, past the conditions asking them checks: the step tests the trader at
-- the stall, not the conversation), with a bed made for them when the base is full. No Trade goods store is marked: the
-- trader buys what's put in it, and the only containers the test base has are its Weapons and Materials stores (the
-- stall is then the Main building's spot, R.stallSpot). "waiting" (key IGUI_ALJ_RelCheck_TraderNotYet) while no trader
-- of a visit has arrived.
function RCS.run.trader_stay(player)
    local RS = R() and R().traderShop or nil
    local base = RCS.baseFor(player, RCS.setupTiles)
    if base == nil then return false, "IGUI_ALJ_RelCheck_NoBase" end
    if RS == nil or type(RS.join) ~= "function" or not J.enabled("resident_traders") then return false, "IGUI_ALJ_RelCheck_NoResidentTraders" end
    for _, shop in pairs(J.TraderStock.shops()) do
        if type(shop) == "table" and shop.baseId == base.id then return true, "IGUI_ALJ_RelCheck_SetupDone_TraderHad" end
    end
    local t = RCS.visitingTrader(base)
    if t == nil then return false, "IGUI_ALJ_RelCheck_TraderNotYet" end
    local Rs = R()
    local capacity = Rs.capacity(base)
    if capacity ~= nil and Rs.headcount(base.id) >= capacity then Rs.setBedsOverride(player, base.id, Rs.headcount(base.id) + 1) end
    local ok, done, why = pcall(RS.join, player, t.record, t.visit, t.member, t.index, base)
    if not ok or done ~= true then
        J.log("release check: the trader wouldn't stay: " .. tostring(ok and why or done))
        return false, "IGUI_ALJ_RelCheck_TraderRefused", tostring(ok and why or done)
    end
    return true, "IGUI_ALJ_RelCheck_SetupDone_TraderStay", J.nameOf(t.record, t.record.uid)
end

-- ---------------------------------------------------------------- the quartermaster (0.8.0)
RCS.dropboxTiles = 6     -- relcheck_dropbox: the drop box is the container nearest you within this many tiles
RCS.dropboxItems = { "Base.Pistol", "Base.Bullets9mmBox", "Base.TinnedBeans", "Base.Bandage", "Base.Plank" }

-- The container nearest the player inside the base that isn't a store (nil: none loaded within RCS.dropboxTiles).
function RCS.freeContainer(base, player)
    local x, y, z = posOf(player)
    if x == nil then return nil end
    x, y = math.floor(x), math.floor(y)
    local best, bestGap
    for dx = -RCS.dropboxTiles, RCS.dropboxTiles do
        for dy = -RCS.dropboxTiles, RCS.dropboxTiles do
            local tx, ty = x + dx, y + dy
            local gap = math.max(math.abs(dx), math.abs(dy))
            local inside = B().baseAt(tx, ty, 0)
            if (bestGap == nil or gap < bestGap) and inside ~= nil and inside.id == base.id and B().storeAt(base, tx, ty, z) == nil
                and RCS.containerOn(tx, ty, z) ~= nil then
                best, bestGap = { x = tx, y = ty, z = z }, gap
            end
        end
    end
    return best
end

function RCS.run.dropbox(player)
    local base = RCS.baseFor(player, RCS.setupTiles)
    if base == nil then return false, "IGUI_ALJ_RelCheck_NoBase" end
    local who = B().who(player)
    for _, kind in ipairs({ "weapons", "ammo", "food", "medical", "materials" }) do RCS.storeFor(base, kind, who) end
    local st = B().storesOf(base, "dropbox")[1]
    if st == nil then
        local t = RCS.freeContainer(base, player)
        if t == nil then return false, "IGUI_ALJ_RelCheck_NoFreeContainer" end
        local ok, why = B().setStore(base.id, t.x, t.y, t.z, "dropbox", true, who)
        if not ok then
            J.log("release check: no drop box: " .. tostring(why))
            return false, "IGUI_ALJ_RelCheck_SetupFailed"
        end
        st = B().storesOf(base, "dropbox")[1]
    end
    local container = st and RCS.containerOn(st.x, st.y, st.z) or nil
    if container == nil then return false, "IGUI_ALJ_RelCheck_SetupFailed" end
    local n = 0
    for _, fullType in ipairs(RCS.dropboxItems) do
        local ok, item = J.call(container, "AddItem", fullType)
        if ok and item ~= nil and item ~= false then
            n = n + 1
            if server() and type(sendAddItemToContainer) == "function" then pcall(sendAddItemToContainer, container, item) end
        end
    end
    J.log(string.format("release check: the drop box at %d,%d,%d of %s holds %d new things", st.x, st.y, st.z or 0, tostring(base.id), n))
    return n > 0, n > 0 and "IGUI_ALJ_RelCheck_SetupDone_Dropbox" or "IGUI_ALJ_RelCheck_SetupFailed", n
end

-- A resident at your nearest base works at job now (on the schedule: their shift now a Work cell of it, a Sleep shift
-- and Free; by tiredness: the job). Refused with the store the job lacks (M.jobOk's reason). Returns ok, key, their name.
RCS.jobLacks = { no_dropbox = { "IGUI_ALJ_RelCheck_NoDropbox" }, no_food_store = { "IGUI_ALJ_RelCheck_NoStore", "food" },
    no_material_store = { "IGUI_ALJ_RelCheck_NoStore", "materials" } }
function RCS.workAs(player, job, doneKey)
    local base = RCS.baseFor(player, RCS.setupTiles)
    if base == nil then return false, "IGUI_ALJ_RelCheck_NoBase" end
    local Rs = R()
    local M, Ro = Rs and Rs.manage or nil, Rs and Rs.roster or nil
    if M == nil or Ro == nil or M.jobs[job] == nil then return false, "IGUI_ALJ_RelCheck_SetupFailed" end
    local okJob, lacks = M.jobOk(base, job)
    if okJob ~= true then
        local why = RCS.jobLacks[lacks] or { "IGUI_ALJ_RelCheck_SetupFailed" }
        local kind = why[2]
        return false, why[1], kind and J.StoreKinds and J.StoreKinds.nameKeys[kind] or kind
    end
    local pick
    for _, record in ipairs(Rs.residents(base.id)) do
        local m = type(record.memory) == "table" and record.memory or {}
        if pick == nil and record.lifecycle == "active" and m.jimmyMission == nil and R().traderOf(record) == nil then pick = record end
    end
    if pick == nil then return false, "IGUI_ALJ_RelCheck_NoResidentAtBase" end
    local ok, why
    if Ro.on(base) then
        local now = Ro.slotNow(base)
        local row, slept = { v = 1 }, false
        for _, shift in ipairs(J.RosterRules.shifts) do
            if shift == now then row[shift] = { k = "work", job = job }
            elseif not slept then row[shift], slept = { k = "sleep" }, true
            else row[shift] = { k = "free" } end
        end
        ok, why = M.setRoster(player, base.id, { [pick.uid] = row })
    else
        ok, why = M.setJob(player, pick.uid, job)
    end
    if not ok then
        J.log("release check: no " .. tostring(job) .. ": " .. tostring(why))
        return false, "IGUI_ALJ_RelCheck_SetupFailed"
    end
    return true, doneKey or "IGUI_ALJ_RelCheck_SetupDone_Worker", J.nameOf(pick, pick.uid)
end

function RCS.run.quartermaster(player) return RCS.workAs(player, "quartermaster", "IGUI_ALJ_RelCheck_SetupDone_Quartermaster") end
function RCS.run.woodcutter(player) return RCS.workAs(player, "woodcutter") end
function RCS.run.carpenter(player) return RCS.workAs(player, "carpenter") end
function RCS.run.forager(player) return RCS.workAs(player, "branches") end
function RCS.run.farmer(player) return RCS.workAs(player, "farmer") end

-- A rotten tomato in the Food store and one in the drop box (aged past its rot: Food setAge, getOffAgeMax).
function RCS.run.rotten(player)
    local base = RCS.baseFor(player, RCS.setupTiles)
    if base == nil then return false, "IGUI_ALJ_RelCheck_NoBase" end
    local n = 0
    for _, kind in ipairs({ "food", "dropbox" }) do
        local st = kind == "food" and RCS.storeFor(base, kind, B().who(player)) or B().storesOf(base, kind)[1]
        local container = st and RCS.containerOn(st.x, st.y, st.z) or nil
        local ok, item = J.call(container, "AddItem", "Base.Tomato")
        if ok and item ~= nil and item ~= false then
            local _, offMax = J.call(item, "getOffAgeMax")
            J.call(item, "setAge", (tonumber(offMax) or 0) + 1)
            n = n + 1
            if server() and type(sendAddItemToContainer) == "function" then pcall(sendAddItemToContainer, container, item) end
        end
    end
    return n > 0, n > 0 and "IGUI_ALJ_RelCheck_SetupDone_Rotten" or "IGUI_ALJ_RelCheck_SetupFailed", n
end

-- ---------------------------------------------------------------- 0.8.1: playtest notes
-- relcheck_pantry_food: four foods in the Food store of your nearest base, each tagged (modData jimmyRcPantry), put in so
-- the container's own order is the reverse of the pantry's: an apple half a day from stale ("soon"), a new one ("later"),
-- one half a day stale ("stale"), a tin of beans ("keeps"). Ages from each item's own getOffAge (Food setAge).
RCS.pantryFood = { { "Base.Apple", "soon", -0.5 }, { "Base.Apple", "later" }, { "Base.Apple", "stale", 0.5 }, { "Base.TinnedBeans", "keeps" } }
function RCS.run.pantry_food(player)
    local base = RCS.baseFor(player, RCS.setupTiles)
    if base == nil then return false, "IGUI_ALJ_RelCheck_NoBase" end
    local st = RCS.storeFor(base, "food", B().who(player))
    local container = st and RCS.containerOn(st.x, st.y, st.z) or nil
    if container == nil then return false, "IGUI_ALJ_RelCheck_NoStore", J.StoreKinds and J.StoreKinds.nameKeys.food or "food" end
    local n = 0
    for _, row in ipairs(RCS.pantryFood) do
        local ok, item = J.call(container, "AddItem", row[1])
        if ok and item ~= nil and item ~= false then
            if row[3] ~= nil then
                local _, off = J.call(item, "getOffAge")
                J.call(item, "setAge", math.max(0, (tonumber(off) or 0) + row[3]))
            else
                J.call(item, "setAge", 0)
            end
            local _, data = J.call(item, "getModData")
            if type(data) == "table" then data.jimmyRcPantry = row[2] end
            n = n + 1
            if server() and type(sendAddItemToContainer) == "function" then pcall(sendAddItemToContainer, container, item) end
        end
    end
    return n > 0, n > 0 and "IGUI_ALJ_RelCheck_SetupDone_PantryFood" or "IGUI_ALJ_RelCheck_SetupFailed", n
end

-- 0.8.2: relcheck_materials_two: your nearest base gets two materials stores (the first stays; free containers nearest you
-- that aren't stores make up the rest). Returns ok, key, how many it has.
function RCS.run.materials_two(player)
    local base = RCS.baseFor(player, RCS.setupTiles)
    if base == nil then return false, "IGUI_ALJ_RelCheck_NoBase" end
    local who = B().who(player)
    for _ = 1, 2 do
        if #B().storesOf(base, "materials") >= 2 then break end
        local t = RCS.freeContainer(base, player)
        if t == nil then return false, "IGUI_ALJ_RelCheck_NoFreeContainer" end
        local ok, why = B().setStore(base.id, t.x, t.y, t.z, "materials", true, who)
        if not ok then
            J.log("release check: no second materials store: " .. tostring(why))
            return false, "IGUI_ALJ_RelCheck_SetupFailed"
        end
    end
    local n = #B().storesOf(base, "materials")
    return n >= 2, n >= 2 and "IGUI_ALJ_RelCheck_SetupDone_MaterialsTwo" or "IGUI_ALJ_RelCheck_SetupFailed", n
end

local function admin(player)
    if J.isAdminPlayer(player) then return true end
    J.notice(player, "IGUI_ALJ_AdminOnly")
    return false
end

for name, fn in pairs(RCS.run) do
    J.command("relcheck_" .. name, function(player, args)
        if not admin(player) then return end
        local ok, done, key, arg = pcall(fn, player, type(args) == "table" and args or {})
        if not ok then
            J.log("release check: " .. name .. " failed: " .. tostring(done))
            return J.notice(player, "IGUI_ALJ_RelCheck_SetupFailed")
        end
        if key ~= nil then J.notice(player, key, arg) end
    end)
end

-- ---------------------------------------------------------------- facts
-- Plain tables for the client's verdicts (ReleaseCheckAuto.lua judges them). Each is a question S.answer passes on.
RCS.facts = {}

-- One NPC's record as the checks read it.
function RCS.npcRow(record, key, hours)
    local m = type(record.memory) == "table" and record.memory or {}
    local Rs = R()
    local resident = Rs and Rs.residentOf(record) or nil
    local x, y = J.xy(record.worldPosition)
    local z = type(record.worldPosition) == "table" and math.floor(tonumber(record.worldPosition.z) or 0) or 0
    local order = type(m.jimmyOrder) == "table" and m.jimmyOrder or nil
    local kit = type(m.jimmyEquip) == "table" and type(m.jimmyEquip.items) == "table" and m.jimmyEquip or nil
    local target = type(m.jimmyTarget) == "table" and m.jimmyTarget or m.garrisonPost
    local day = Rs and Rs.liveDay(record, hours) or nil
    local needs = type(m.jimmyNeeds) == "table" and m.jimmyNeeds or nil
    -- (why a sleeper isn't lying down, where this machine runs them: the day module's latest note for this block)
    local D = Rs and Rs.dayActs or nil
    local w = D ~= nil and type(D.why) == "table" and D.why[record.uid] or nil
    local sleepWhy = (w ~= nil and day ~= nil and type(D.blockKey) == "function" and w.block == D.blockKey(day)) and w.why or nil
    local kitItems = {}
    for _, e in ipairs(kit and kit.items or {}) do kitItems[#kitItems + 1] = tostring(e.t or e.fullType or "?") end
    return { uid = record.uid, name = J.nameOf(record, tostring(record.uid)), lifecycle = record.lifecycle, x = x, y = y, z = z,
        resident = resident ~= nil, baseId = resident and resident.baseId or nil, specialty = resident and m.conduct or nil,
        bed = resident and type(resident.bed) == "table" and { x = resident.bed.x, y = resident.bed.y, z = resident.bed.z } or nil,
        trader = Rs and Rs.traderOf(record) ~= nil or false,
        alarmUntil = tonumber(m.jimmyAlarmUntil), alarmed = Rs and Rs.alarmed(record, hours) or false,
        pose = Rs and Rs.sleepPose(record) or nil, dayAct = day and day.act or nil, sleepWhy = sleepWhy,
        -- (a work block's job and the tool its act shows; the tool they hold from a Tools store: Tools.lua memory.jimmyTool)
        dayJob = day and day.job or nil, dayTool = day and day.tool or nil,
        tool = type(m.jimmyTool) == "table" and m.jimmyTool.type or nil, toolJob = type(m.jimmyTool) == "table" and m.jimmyTool.job or nil,
        task = type(m.jimmyTask) == "table" and m.jimmyTask.key or nil,
        hold = m.jimmyTargetHold == true, target = type(target) == "table" and { x = target.x, y = target.y, z = target.z } or nil,
        order = order and { kind = order.kind, source = order.source, mine = order.player == key } or nil,
        mission = type(m.jimmyMission) == "table" and m.jimmyMission.kind or nil,
        fatigue = needs and tonumber(needs.fatigue) or nil,
        relayCopy = J.relayCopy(m) ~= nil,
        injuries = J.ReleaseChecks.woundsOf(m, hours),
        lent = kitItems, lentBy = kit and kit.by or nil, lentMine = kit ~= nil and kit.by ~= nil and J.sameSide(kit.by, key) or false,
        disarmed = m.jimmyDisarmed == true,
        creator = J.creatorName(m, record.profileId), memoryName = m.name or m.displayName, personName = m.personName,
        known = type(m.introducedTo) == "table" and m.introducedTo[tostring(key)] == true,
        party = RCS.partyOf(m, key),
        alifeOrder = RCS.alifeOrder(record.uid) }
end

-- A member of one of the player's own parties on a trip (a mission from their base, an expedition from an outpost of their
-- faction: J.tripOf) that A-Life has on the map: the name their saved copy holds and whether they had told it to this
-- player when they left ({ name, known }; name nil: no saved copy matched). nil for anyone else.
function RCS.partyOf(m, key)
    local trip = J.tripOf(m.squadId)
    if trip == nil or type(trip.savedFor) ~= "function" or type(trip.mine) ~= "function" or trip.mine(m.squadId, key) ~= true then
        return nil
    end
    local saved = trip.savedFor({ id = m.squadId }, nil, m)
    if type(saved) ~= "table" then return { name = nil, known = false } end
    local met = type(saved.introducedTo) == "table" and saved.introducedTo or {}
    return { name = saved.personName or saved.name, known = met[tostring(key)] == true }
end

-- The kind of A-Life order an NPC is under here (follow, hold, ...: its talk window's, F.follow's), or nil.
function RCS.alifeOrder(uid)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local order = decisions and type(decisions.orders) == "table" and uid ~= nil and decisions.orders[uid] or nil
    return type(order) == "table" and tostring(order.kind or "order") or nil
end

function RCS.facts.rc_base(player)
    local base, rect = RCS.baseFor(player)
    local x, y, z = posOf(player)
    local hours = J.worldHours()
    local out = { hours = hours, hour = J.timeOfDay(), player = { x = x, y = y, z = z }, residents = {}, news = {} }
    if base == nil then return out end
    local roles = {}
    for _, a in ipairs(B().areasOf(base.id)) do roles[a.role] = (roles[a.role] or 0) + 1 end
    local posts = {}
    for _, p in ipairs(type(base.posts) == "table" and base.posts or {}) do posts[#posts + 1] = { x = p.x, y = p.y, z = p.z or 0 } end
    out.base = { id = base.id, name = tostring(base.name), roles = roles, posts = posts, rect = rect, createdBy = base.createdBy }
    local key = J.playerKey(player)
    local Rs = R()
    for _, record in ipairs(Rs and type(Rs.residents) == "function" and Rs.residents(base.id) or {}) do
        local row = RCS.npcRow(record, key, hours)
        row.atBase = RCS.atBase(base, row.x, row.y, RCS.homeMargin)
        row.roof = RCS.roofFor(base, row)
        out.residents[#out.residents + 1] = row
    end
    local data = Rs and type(Rs.data) == "function" and Rs.data() or nil
    local news = data and type(data.news) == "table" and data.news[base.id] or nil
    news = type(news) == "table" and news or {}
    for i = math.max(1, #news - RCS.newsKept + 1), #news do out.news[#out.news + 1] = { h = news[i].h, k = news[i].k } end
    return out
end

-- The drop box of your nearest base and what the quartermaster has left to do: { marked, loaded, items, sortable (things
-- in it a marked store of their kind would take), rotten (in it and in the Food stores), bin = { marked, loaded, items,
-- compost }, gap (tiles from you to the box, the larger of the two axes), workers (residents whose job or a Work cell is
-- the quartermaster's) }.
function RCS.facts.rc_dropbox(player)
    local out = { marked = false, bin = { marked = false } }
    local base = RCS.baseFor(player)
    if base == nil then return out end
    local K = J.StoreKinds
    local Q = R() and R().quartermaster or nil
    local st = B().storesOf(base, "dropbox")[1]
    local px, py = posOf(player)
    local function each(tile, fn)
        local list = tile and R() and R().stores and R().stores.tileContainers(tile.x, tile.y, tile.z or 0) or nil
        if list == nil then return false end
        for _, inventory in ipairs(list) do
            local _, items = J.call(inventory, "getItems")
            local _, size = J.call(items, "size")
            for i = 0, (tonumber(size) or 0) - 1 do fn(items:get(i), inventory) end
        end
        return true
    end
    local function rotten(item) return Q ~= nil and Q.rotten(item) end
    out.rotten = 0
    if st ~= nil then
        out.marked, out.items, out.sortable = true, 0, 0
        if px ~= nil then out.gap = math.max(math.abs(math.floor(px) - st.x), math.abs(math.floor(py) - st.y)) end
        out.loaded = each(st, function(item)
            out.items = out.items + 1
            local kind = K.of(item)
            if K.routed(kind) and not st.kinds[kind] and #B().storesOf(base, kind) > 0 then out.sortable = out.sortable + 1 end
            if rotten(item) then out.rotten = out.rotten + 1 end
        end)
    end
    for _, food in ipairs(B().storesOf(base, "food")) do
        each(food, function(item) if rotten(item) then out.rotten = out.rotten + 1 end end)
    end
    local bin = B().storesOf(base, "compost")[1]
    if bin ~= nil then
        out.bin = { marked = true, items = 0 }
        out.bin.loaded = each(bin, function() out.bin.items = out.bin.items + 1 end)
        local okCell, cell = pcall(getCell)
        local _, square = J.call(okCell and cell or nil, "getGridSquare", bin.x, bin.y, bin.z or 0)
        local _, objects = J.call(square, "getObjects")
        local _, size = J.call(objects, "size")
        for i = 0, (tonumber(size) or 0) - 1 do
            local _, c = J.call(objects:get(i), "getCompost")
            if tonumber(c) ~= nil then out.bin.compost = tonumber(c) end
        end
    end
    out.workers = 0
    local Rs = R()
    for _, record in ipairs(Rs and Rs.residents(base.id) or {}) do
        local row = Rs.roster and Rs.roster.of(record) or nil
        local jobs = Rs.manage and Rs.manage.jobsOf(row) or {}
        local res = Rs.residentOf(record)
        local is = res ~= nil and res.job == "quartermaster"
        for _, j in ipairs(jobs) do if j == "quartermaster" then is = true end end
        if is then out.workers = out.workers + 1 end
    end
    return out
end

-- NPCs within RCS.nearTiles of the player, nearest first, residents and strangers alike.
function RCS.facts.rc_near(player)
    local x, y = posOf(player)
    local out = { player = { x = x, y = y }, hours = J.worldHours(), npcs = {} }
    local reg = actors()
    if x == nil or reg == nil or type(reg.each) ~= "function" then return out end
    local key, hours = J.playerKey(player), J.worldHours()
    pcall(reg.each, function(record)
        if type(record) == "table" and record.uid and record.lifecycle == "active" then
            local rx, ry = J.xy(record.worldPosition)
            if rx ~= nil then
                local d = math.sqrt((rx - x) ^ 2 + (ry - y) ^ 2)
                if d <= RCS.nearTiles then
                    local row = RCS.npcRow(record, key, hours)
                    row.dist = d
                    out.npcs[#out.npcs + 1] = row
                end
            end
        end
    end)
    table.sort(out.npcs, function(a, b) if a.dist ~= b.dist then return a.dist < b.dist end return tostring(a.uid) < tostring(b.uid) end)
    return out
end

function RCS.facts.rc_standing(player)
    local S = J.StandingService
    local out = { oneRep = false, factions = {} }
    if S == nil or type(S.breakdown) ~= "function" then out.unavailable = true return out end
    out.oneRep = S.oneRep() == true
    local key = J.playerKey(player)
    for _, factionId in ipairs(type(S.knownFactions) == "function" and S.knownFactions(key) or {}) do
        local ok, split = pcall(S.breakdown, key, factionId)
        if ok and type(split) == "table" then
            out.factions[#out.factions + 1] = { id = factionId, total = split.total, people = split.people, kept = split.kept, rumor = split.rumor }
        end
    end
    return out
end

-- Standing's last verdicts on this player's hits and kills (Standing F.recent, newest last): { uid, deed, verdict, turned,
-- why (the rescue test's answer), ago (ms) }, and its rescue counts.
function RCS.facts.rc_rescue(player)
    local F = J.Standing
    if type(F) ~= "table" or type(F.recent) ~= "table" then return { unavailable = true } end
    local key, now, rows = J.playerKey(player), J.nowMs(), {}
    for _, r in ipairs(F.recent) do
        if r.key == key then
            rows[#rows + 1] = { uid = r.uid, deed = r.deed, verdict = r.verdict, turned = r.turned == true, why = r.why,
                ago = now - (tonumber(r.atMs) or now) }
        end
    end
    return { rows = rows, rescues = F.metrics.rescues, refused = F.metrics.rescueRefused }
end

-- How far the nearest live member of a visit is from the base's grounds (tiles, 0 inside), or nil (nobody out yet, or
-- no base).
function RCS.visitGap(visit, base)
    local rect = base ~= nil and RCS.grounds(base) or nil
    local reg = actors()
    if rect == nil or reg == nil then return nil end
    local best
    for _, member in ipairs(type(visit.members) == "table" and visit.members or {}) do
        local record = type(member) == "table" and not member.dead and not member.gone and reg.read(member.uid) or nil
        local x, y = J.xy(record and record.worldPosition)
        if x ~= nil and record.lifecycle ~= "dead" then
            local g = RCS.gap(rect, x, y)
            if best == nil or g < best then best = g end
        end
    end
    return best
end

function RCS.facts.rc_traders(player)
    local St = J.TraderStock
    local base = RCS.baseFor(player)
    local out = { visits = {}, shops = {}, shopsOn = J.enabled("resident_traders"), canStay = J.opt("Traders_CanStay", true) == true,
        hasBase = base ~= nil }
    if St == nil then out.unavailable = true return out end
    for id, visit in pairs(St.data().visits) do
        if St.isOpen(visit) and (base == nil or visit.baseId == base.id) then
            out.visits[#out.visits + 1] = { id = id, phase = visit.phase, via = visit.via, archetype = visit.archetype, faction = visit.faction,
                members = #(type(visit.members) == "table" and visit.members or {}), gap = RCS.visitGap(visit, base) }
        end
    end
    -- a door visit waiting for A-Life to load its visitors (VisitsDoor.lua, V.waiting)
    local V = J.Traders and J.Traders.visits
    for id, wait in pairs(V and type(V.waiting) == "table" and V.waiting or {}) do
        if type(wait) == "table" and (base == nil or id == base.id) then
            local waited = J.nowMs() - (tonumber(wait.sinceMs) or J.nowMs())
            out.waiting = { why = tostring(wait.why), tries = tonumber(wait.tries) or 0, secs = math.floor(waited / 1000),
                leftSecs = math.max(0, math.floor(((tonumber(V.C.alifeWaitMs) or 0) - waited) / 1000)) }
        end
    end
    local Rs = R()
    local reg = actors()
    local stall = base and Rs and type(Rs.stallSpot) == "function" and Rs.stallSpot(base, 0) or nil
    out.stall = stall
    for uid, shop in pairs(St.shops()) do
        if type(shop) == "table" then
            local record = reg and reg.read(uid) or nil
            local rx, ry = J.xy(record and record.worldPosition)
            out.shops[#out.shops + 1] = { uid = uid, name = J.nameOf(record, tostring(uid)), baseId = shop.baseId, rows = #(type(shop.stock) == "table" and shop.stock or {}),
                credit = tonumber(shop.credit) or 0, surplus = shop.surplus == true, trader = record ~= nil and Rs ~= nil and Rs.traderOf(record) ~= nil,
                stallGap = (stall ~= nil and rx ~= nil) and math.sqrt((rx - stall.x) ^ 2 + (ry - stall.y) ^ 2) or nil }
        end
    end
    table.sort(out.shops, function(a, b) return tostring(a.uid) < tostring(b.uid) end)
    return out
end

-- Each of a refugee party's people, as the refugee steps read them: a resident of the base, still carrying a trader's
-- memory, still a visitor of some visit.
function RCS.peopleOf(uids, base)
    local reg, St, Rs = actors(), J.TraderStock, R()
    local residents = {}
    for _, record in ipairs(Rs and type(Rs.residents) == "function" and Rs.residents(base.id) or {}) do residents[record.uid] = true end
    local out = {}
    for _, uid in ipairs(type(uids) == "table" and uids or {}) do
        local record = reg and reg.read(uid) or nil
        local memory = record and type(record.memory) == "table" and record.memory or {}
        out[#out + 1] = { uid = uid, name = J.nameOf(record, tostring(uid)), resident = residents[uid] == true,
            trader = memory.jimmyTrader ~= nil, visiting = St ~= nil and St.visitOf(uid) ~= nil }
    end
    return out
end

-- The refugee visit at your nearest base, for the refugee steps: the one on the map now (open: its phase, its route, its
-- living members and how far out), else the last one that closed (why: its reason, route, how A-Life settled it, and its
-- people). freeBeds: the base's free beds (nil while they aren't counted).
function RCS.facts.rc_refugees(player)
    local St, RF = J.TraderStock, J.Refugees
    local base = RCS.baseFor(player)
    local out = { hasBase = base ~= nil, enabled = J.enabled("refugees"), latest = nil }
    if base == nil or St == nil then return out end
    out.freeBeds = RF and type(RF.freeBeds) == "function" and RF.freeBeds(base) or nil
    for id, visit in pairs(St.data().visits) do
        if St.isOpen(visit) and visit.kind == "refugees" and visit.baseId == base.id then
            local living = 0
            for _, m in ipairs(visit.members) do if not m.dead and not m.gone then living = living + 1 end end
            out.latest = { id = id, open = true, phase = visit.phase, leftReason = visit.leftReason, via = visit.via,
                members = living, gap = RCS.visitGap(visit, base), opened = visit.createdHours }
            return out
        end
    end
    local history = St.data().history
    for i = #history, 1, -1 do
        local h = history[i]
        if h.kind == "refugees" and h.baseId == base.id then
            out.latest = { id = h.id, open = false, reason = h.reason, via = h.via, settledAs = h.settledAs, opened = h.opened,
                people = RCS.peopleOf(h.uids, base) }
            return out
        end
    end
    return out
end

-- A-Life 1.5 and our people (Features/Ownership), by what its routines left behind rather than by asking our hooks:
-- which of its routines this A-Life has and whether each of our hooks on them is in; every live resident NpcPurpose has run
-- lately here (its actors entry, made only past Purpose.free: O.purposeSeen); every live party squad of ours (missions,
-- expeditions) with a gear record in A-Life's ledger (SquadLedger.peek(id).evo). side: "sp" or "server". On a dedicated
-- server the residents delegated to a client have their day decided there: the client's own reading (RCA gather
-- "ownership") covers those.
RCS.ownershipHooks = { { "Evolution", "groupOf" }, { "Evolution", "init" }, { "Evolution", "step" }, { "NpcPurpose", "free" },
    { "TaskDirector", "eligible" }, { "TaskBoard", "giverOk" }, { "FollowBOffers", "giverOk" }, { "TowerWarWorld", "companion" },
    { "Companions", "recruit" }, { "CompanionTalk", "eligible" } }
function RCS.facts.rc_ownership()
    local out = { present = 0, missing = {}, residents = 0, withTrip = {}, squads = 0, squadsWithEvo = {},
        side = (type(isServer) == "function" and isServer()) and "server" or "sp" }
    for _, hook in ipairs(RCS.ownershipHooks) do
        local path = "ProjectALife." .. hook[1] .. "." .. hook[2]
        if type(J.resolve(path)) == "function" then
            out.present = out.present + 1
            if J.wrapped["ownership:ProjectALife." .. hook[1] .. "." .. hook[2]] == nil then out.missing[#out.missing + 1] = path end
        end
    end
    local reg, O = actors(), J.Ownership
    if reg == nil or type(reg.each) ~= "function" or type(O) ~= "table" then out.unavailable = true return out end
    local now = J.nowMs()
    pcall(reg.each, function(record)
        local memory = type(record) == "table" and record.memory or nil
        if type(memory) == "table" and type(memory.jimmyResident) == "table" and record.lifecycle ~= "dead" then
            out.residents = out.residents + 1
            if O.purposeSeen(record.uid, now) and #out.withTrip < 5 then out.withTrip[#out.withTrip + 1] = J.nameOf(record, tostring(record.uid)) end
        end
    end)
    local ledger = ProjectALife.SquadLedger
    if type(ledger) == "table" and type(ledger.list) == "function" and type(ledger.peek) == "function" then
        local ok, list = pcall(ledger.list)
        for _, q in ipairs(ok and type(list) == "table" and list or {}) do
            if type(q) == "table" and q.state ~= "wiped" and J.tripOf(q.id) ~= nil then
                out.squads = out.squads + 1
                local live = ledger.peek(q.id)
                if type(live) == "table" and live.evo ~= nil and #out.squadsWithEvo < 5 then out.squadsWithEvo[#out.squadsWithEvo + 1] = tostring(q.id) end
            end
        end
    end
    return out
end

-- Residents as A-Life 1.5's companions (Residents/CompanionAway.lua): on (A-Life's companions there), every resident who is
-- someone's companion now (saved: their stance or post in jimmyCompanionAway; posted: a post still on the record), those
-- with a snapshot but no companion (stuck: not brought home yet), the last few who came home (stance and post back, and
-- nothing of the companion left: back) and who moved in from being a companion (a resident now, no companion, no kept one).
RCS.companionsMax = 5
function RCS.facts.rc_companions()
    local CA, R = J.ResidentCompanions, J.Residents
    local out = { on = false, away = {}, stuck = {}, home = {}, movedIn = {} }
    local reg = actors()
    if type(CA) ~= "table" or reg == nil or type(reg.each) ~= "function" then out.unavailable = true return out end
    out.on = CA.on() == true
    local max = RCS.companionsMax
    pcall(reg.each, function(r)
        local m = type(r) == "table" and r.memory or nil
        if type(m) ~= "table" or r.lifecycle == "dead" or R.residentOf(r) == nil then return end
        local away = type(m.jimmyCompanionAway) == "table" and m.jimmyCompanionAway or nil
        if J.alifeCompanion(m) then
            local kept = away and type(away.kept) == "table" and away.kept or nil
            if #out.away < max then
                out.away[#out.away + 1] = { name = J.nameOf(r, tostring(r.uid)), owner = tostring(m.companion.owner),
                    saved = kept ~= nil and (kept.stance ~= nil or kept.garrisonPost ~= nil), posted = type(m.garrisonPost) == "table" }
            end
        elseif away ~= nil and #out.stuck < max then
            out.stuck[#out.stuck + 1] = J.nameOf(r, tostring(r.uid))
        end
    end)
    for _, h in ipairs(CA.history.home) do
        local r = reg.read(h.uid)
        local m = r and type(r.memory) == "table" and r.memory or {}
        out.home[#out.home + 1] = { name = h.name, why = h.why, stance = h.stance == true, post = h.post == true,
            back = r ~= nil and not J.alifeCompanion(m) and m.jimmyCompanionAway == nil and m.companionKept == nil }
    end
    for _, h in ipairs(CA.history.letGo) do
        local r = reg.read(h.uid)
        local m = r and type(r.memory) == "table" and r.memory or {}
        out.movedIn[#out.movedIn + 1] = { name = h.name, resident = r ~= nil and R.residentOf(r) ~= nil,
            companion = J.alifeCompanion(m), kept = m.companionKept ~= nil }
    end
    return out
end

-- Every record still carrying the old relay copy (memory.admin.jimmy).
function RCS.facts.rc_relay()
    local out = { records = 0, withCopy = 0, names = {} }
    local reg = actors()
    if reg == nil or type(reg.each) ~= "function" then out.unavailable = true return out end
    pcall(reg.each, function(record)
        if type(record) == "table" and record.uid then
            out.records = out.records + 1
            if J.relayCopy(record.memory) ~= nil then
                out.withCopy = out.withCopy + 1
                if #out.names < 5 then out.names[#out.names + 1] = J.nameOf(record, tostring(record.uid)) end
            end
        end
    end)
    return out
end

-- The nearest NPC that isn't one of the player's residents, within RCS.tradeTiles: what the Trade window lists as theirs
-- and what it greys (Trade.scan, the window's own reading).
function RCS.facts.rc_trade(player)
    local T, H = J.Trade, J.HandGifts
    local out = {}
    if T == nil or H == nil or type(T.scan) ~= "function" then out.unavailable = true return out end
    local near = RCS.facts.rc_near(player)
    for _, row in ipairs(near.npcs) do
        if not row.resident and row.dist <= RCS.tradeTiles then
            local record = actors().read(row.uid)
            local shell = record and T.shellOf(record.uid) or nil
            out.name, out.uid, out.dist = row.name, row.uid, row.dist
            if shell == nil then out.offScreen = true return out end
            local ok, items, blocked = pcall(T.scan, record, shell)
            if not ok then out.error = tostring(items) return out end
            out.items = #items
            out.blocked = {}
            for _, b in ipairs(T.blockedRows(blocked)) do out.blocked[#out.blocked + 1] = { name = b.name, why = b.why, kind = b.kind, n = b.n } end
            return out
        end
    end
    return out
end

-- Every feature's install state here: { [id] = status text } for the ones switched on.
function RCS.facts.rc_status()
    local out = { status = {} }
    for _, id in ipairs(J.featureOrder or {}) do
        if J.enabled(id) then out.status[id] = J.status[id] ~= nil and tostring(J.status[id]) or nil end
    end
    return out
end

-- 0.8.1: the order the pantry would take your nearest base's food in (Stores.lua S.pantryFood, the 3-tile rule left out:
-- you stand by the store): { base, stores (Food stores), items, tagged (relcheck_pantry_food's tags in that order),
-- first = { { t, rank, days } } for the first RCS.pantryShown }.
RCS.pantryShown = 8
function RCS.facts.rc_pantry(player)
    local base = RCS.baseFor(player)
    local S = R() and R().stores or nil
    if base == nil or S == nil or type(S.pantryFood) ~= "function" then return { base = base ~= nil } end
    local out = { base = true, stores = #B().storesOf(base, "food"), items = 0, tagged = {}, first = {} }
    for _, row in ipairs(S.pantryFood(base, {})) do
        out.items = out.items + 1
        local _, data = J.call(row.item, "getModData")
        local tag = type(data) == "table" and data.jimmyRcPantry or nil
        if tag ~= nil then out.tagged[#out.tagged + 1] = tostring(tag) end
        if #out.first < RCS.pantryShown then
            local _, t = J.call(row.item, "getFullType")
            out.first[#out.first + 1] = { t = tostring(t), rank = row.rank, days = math.floor(row.days * 10 + 0.5) / 10 }
        end
    end
    return out
end

-- 0.8.1: A-Life 1.5's walk-up side-job offer at a base (BaseAreas/Protection.lua's FollowBOffers.giverOk wrap): asked here,
-- where its offers are made (FollowBOffers runs on the server and in single player only), of a made-up giver with you as the
-- player. Its refusal count is put back. { offers (A-Life has them), hooked, inBase (you in a base, +trip.margin), ok, why }.
function RCS.facts.rc_base_offer(player)
    local offers, P = ProjectALife and ProjectALife.FollowBOffers, J.BaseProtection
    if type(offers) ~= "table" or type(offers.giverOk) ~= "function" or type(P) ~= "table" then return { offers = false } end
    local out = { offers = true, hooked = J.wrapped["base_protection:ProjectALife.FollowBOffers.giverOk"] ~= nil }
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    out.inBase = tonumber(px) ~= nil and tonumber(py) ~= nil and B().baseAt(px, py, P.trip.margin) ~= nil
    local refused = P.metrics.offersRefused
    local okO, ok, why = pcall(offers.giverOk, { uid = "aljrc_giver", lifecycle = "active", memory = { taskGiver = {} } }, nil, player)
    P.metrics.offersRefused = refused
    out.ok, out.why = okO and ok == true, okO and tostring(why) or "error"
    return out
end

-- 0.8.2: what your nearest base's residents give it (BaseAreas.sideLimit / areaLimit) and what the options say it should:
-- { base, residents (the base data's count), headcount (R.headcount now), side, areas, maxSide, perResident, baseAreas,
-- every, cap }.
function RCS.facts.rc_base_growth(player)
    local base = RCS.baseFor(player)
    local Bs = B()
    if base == nil or type(Bs.sideLimit) ~= "function" then return { base = base ~= nil } end
    local function opt(name, default) return tonumber(J.opt(name, default)) or default end
    local Rs = R()
    return { base = true, residents = Bs.residentsOf(base), headcount = Rs and type(Rs.headcount) == "function" and Rs.headcount(base.id) or nil,
        side = Bs.sideLimit(base, false), areas = Bs.areaLimit(base, false), maxSide = opt("Base_MaxSide", 80),
        perResident = opt("Base_SidePerResident", 20), baseAreas = opt("Base_MaxAreas", 6), every = opt("Base_ResidentsPerArea", 3),
        cap = Bs.maxSide }
end

-- 0.8.2: the store limits and your nearest base's materials stores: { base, perKind (the option), food (K.limit; -1: none),
-- dropbox, compost, maxTiles, stores, materials (marked), read (materials store tiles loaded now), mirror (the old weapons
-- mirror still written) }.
function RCS.facts.rc_stores_many(player)
    local base = RCS.baseFor(player)
    local K, Bs = J.StoreKinds, B()
    if base == nil or type(K) ~= "table" or type(K.limit) ~= "function" then return { base = base ~= nil } end
    local M = R() and R().manage or nil
    local list = M and type(M.materialContainers) == "function" and M.materialContainers(base) or nil
    local tiles, read = {}, 0   -- (store tiles read, not containers: one tile may hold a counter and a shelf)
    for _, st in pairs(list and type(list.tileOf) == "table" and list.tileOf or {}) do
        if type(st) == "table" and not tiles[st] then tiles[st], read = true, read + 1 end
    end
    return { base = true, perKind = tonumber(J.opt("Base_StoresPerKind", 0)) or 0, food = K.limit("food") or -1,
        dropbox = K.limit("dropbox"), compost = K.limit("compost"), maxTiles = K.maxTiles, stores = #Bs.storesOf(base),
        materials = #Bs.storesOf(base, "materials"), read = read, mirror = base.weaponStores ~= nil }
end

-- The answer to one of the release check's questions, or nil when it isn't one.
function RCS.answer(player, what, args)
    local fn = RCS.facts[what]
    if type(fn) ~= "function" then return nil end
    return copy(fn(player, args))
end

return RCS
