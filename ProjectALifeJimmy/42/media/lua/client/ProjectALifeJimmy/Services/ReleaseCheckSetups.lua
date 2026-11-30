-- Release check "Set it up" helpers (the window's button runs a step's list of them in order: Services/ReleaseCheckAuto.lua
-- RCA.runSetups). Each stages one thing with the debug machinery we already have: the scenario test's base (ScenarioTest),
-- the self-test's admin field set and wounds (SelfTest), the Traders debug command, A-Life's own spawn, the full test's
-- world helpers (FullTestWorld), and the release check's server commands (server Services/ReleaseCheckServer.lua: the
-- clock, spawns, items, store contents) where the world lives on the server.
-- A helper is fn(player, job) and returns the key to show and its argument (what it did, for the window's list), and
-- optionally a wait = { untilFn = fn() -> true when done, timeoutMs, doneFn = fn() -> key, arg } for one that takes a while
-- (the test base, a server answer). What a later automatic test needs from it (who was made tired, who was wounded, the
-- standings before) goes in RCSu.state. The data (hint, confirm, single player only) is ReleaseChecks.lua's RC.setups.
-- A key in RCSu.unstaged means the helper couldn't stage its part: a test that then fails is NOT SET UP, not a fail
-- (ReleaseCheckAuto.lua RCA.settle).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/ReleaseChecks"
require "ProjectALifeJimmy/Services/SelfTest"
require "ProjectALifeJimmy/Services/ScenarioTest"
require "ProjectALifeJimmy/Services/FullTestWorld"
require "ProjectALifeJimmy/Services/Menu"
local J = ProjectALifeJimmy

local RCSu = J.ReleaseCheckSetups or {}
J.ReleaseCheckSetups = RCSu

RCSu.fns = RCSu.fns or {}
RCSu.state = RCSu.state or {}

RCSu.nightHour = 23       -- "night": everyone at home is in their sleep block (a 22-6 night at the latest)
RCSu.nightWithin = 1.5    -- ... a clock already 23:00-00:30 is left as it is (setting it back moved the world back)
RCSu.dayHour = 10         -- "day": inside the traders' hours (Visits.lua arriveHours 7-17) and the stall's day
RCSu.dayWithin = 4        -- ... a clock already 10:00-14:00 is left as it is
RCSu.tiredFatigue = 85    -- "tired": the nearest resident's fatigue (Needs, 0-100) is set to this
RCSu.residentRadius = 8   -- tiles: "tired", "follow", "wound": the nearest resident within this
RCSu.zombieCount = 6      -- "zombies": this many (the base alarm wants 5 within 6 tiles of a base building) ...
RCSu.zombieTiles = { 5, 4, 3 }   -- ... this far from you, the first distance with a standable tile along a row or column
RCSu.awayTiles = 300      -- "away": this many tiles east of the base (a walkie-talkie's call from far off)
RCSu.followMs = 1800000   -- "follow": the order lasts this long (real time)
RCSu.testBaseMs = 180000  -- "testbase": the scenario's setup gets this long
RCSu.testBaseReach = 40   -- "testbase": a scenario base with residents within this many tiles is used as it is
RCSu.askMs = 15000        -- a server answer gets this long
RCSu.woundSeverity = 40   -- "wound": a laceration this deep on an arm (bleeds: the medic comes at a run)
RCSu.quartersRooms = 2    -- "quarters": up to this many rooms with beds become quarters
RCSu.ammoBoxes = 3        -- "dry gun": this many boxes of their rounds go into the Ammo store
RCSu.spawnMs = 60000      -- a spawn gets this long to come (A-Life's group outcome) before the setup gives up on it
RCSu.traderMs = 300000    -- "trader stay": a visiting party's trader gets this long to arrive ...
RCSu.traderEveryMs = 2000 -- ... asked this often
RCSu.neutralGap = 3       -- "to neutral": you're put this many tiles from the neutral NPC
RCSu.tempPresetId = "aljrelcheck_setname"   -- "creator npc": the Set name preset made for the test (in memory only) ...
RCSu.tempName = "Rhea Testwell"             -- ... and the name it sets
RCSu.items = {
    vitamins = { "Base.PillsVitamins" },
    radio = { "Base.WalkieTalkie5" },
    equip_kit = { "Base.Pistol", "Base.Bullets9mmBox", "Base.Jacket_Black", "Base.TinnedBeans" },
    equip_bag = { "Base.Bag_ALICEpack", "Base.TinnedBeans", "Base.WaterBottle" },
    gun = { "Base.Pistol", "Base.Bullets9mmBox" },
    vest = { "Base.Vest_BulletCivilian" },
}
RCSu.medical = { ["Base.Bandage"] = 4, ["Base.Disinfectant"] = 1, ["Base.SutureNeedle"] = 2, ["Base.Tweezers"] = 1, ["Base.Splint"] = 1 }

-- Keys a helper returns when it couldn't stage its part. A single-player-only setup skipped in multiplayer (DidSpOnly,
-- SetupSpOnly) isn't one: the window's list tells you to do that part by hand, so the test's fail counts.
RCSu.unstaged = { IGUI_ALJ_RelCheck_SetupFailed = true, IGUI_ALJ_RelCheck_SetupTimedOut = true,
    IGUI_ALJ_RelCheck_NoResident = true, IGUI_ALJ_RelCheck_NoBase = true, IGUI_ALJ_RelCheck_NoMain = true,
    IGUI_ALJ_RelCheck_NoBedRooms = true, IGUI_ALJ_RelCheck_NoStore = true, IGUI_ALJ_RelCheck_NoGunner = true,
    IGUI_ALJ_RelCheck_NoCreatorPreset = true, IGUI_ALJ_RelCheck_NoSpawner = true, IGUI_ALJ_RelCheck_SpawnRefused = true,
    IGUI_ALJ_RelCheck_SpawnFailed = true, IGUI_ALJ_RelCheck_NoAnswer = true, IGUI_ALJ_RelCheck_TestBaseRefused = true,
    IGUI_ALJ_RelCheck_TestBaseFailed = true, IGUI_ALJ_SelfTest_Busy = true, IGUI_ALJ_RelCheck_NeedsAlife14 = true,
    IGUI_ALJ_RelCheck_DownRefused = true, IGUI_ALJ_RelCheck_SetupDone_DryNoBox = true, IGUI_ALJ_RelCheck_SetupDone_DryNoStore = true,
    IGUI_ALJ_RelCheck_NoResidentAtBase = true, IGUI_ALJ_RelCheck_NoDropbox = true, IGUI_ALJ_RelCheck_NoFaction = true, IGUI_ALJ_RelCheck_NoResidentTraders = true,
    IGUI_ALJ_RelCheck_TraderNotYet = true, IGUI_ALJ_RelCheck_TraderRefused = true, IGUI_ALJ_RelCheck_NoNeutral = true,
    IGUI_ALJ_Standing_AdminsOnly = true, IGUI_ALJ_Standing_PickAmount = true,
    IGUI_ALJ_Medic_Off = true, IGUI_ALJ_Medic_NotHurt = true, IGUI_ALJ_Medic_NoMedic = true }

local function T() return J.SelfTest end
local function W() return J.FullTestWorld end

-- A release check server command: straight here in single player (its answer is what it did), sent in multiplayer
-- (the server's note says what it did).
function RCSu.serverDo(player, name, args)
    if J.isMultiplayerClient() then
        T().send(player, "relcheck_" .. name, args or {})
        return "IGUI_ALJ_RelCheck_SetupSent"
    end
    local RCS = J.ReleaseCheckServer
    local fn = RCS and RCS.run and RCS.run[name] or nil
    if fn == nil then return "IGUI_ALJ_RelCheck_SetupFailed" end
    local ok, _, key, arg = pcall(fn, player, args or {})
    if not ok then
        J.log("release check: " .. name .. " failed: " .. tostring(_))
        return "IGUI_ALJ_RelCheck_SetupFailed"
    end
    return key or "IGUI_ALJ_RelCheck_SetupFailed", arg
end

-- Ask the server one of the release check's questions; the wait's doneFn gets the answer.
function RCSu.asking(player, what, args, onAnswer)
    local ctx = { player = player }
    local id = T().ask(ctx, what, args or {})
    return { timeoutMs = RCSu.askMs,
        untilFn = function() return ctx.answers ~= nil and ctx.answers[id] ~= nil end,
        doneFn = function()
            local a = ctx.answers and ctx.answers[id] or nil
            if a == nil or a.error ~= nil then return "IGUI_ALJ_RelCheck_NoAnswer" end
            return onAnswer(a.result)
        end }
end

-- The nearest resident within radius (this machine's NPCs: T.subjects), or nil.
function RCSu.nearestResident(player, radius, skip)
    for _, sub in ipairs(T().subjects(player, radius or RCSu.residentRadius)) do
        local m = type(sub.record.memory) == "table" and sub.record.memory or {}
        if type(J.jimmyField(m, "jimmyResident")) == "table" and not (skip and skip(sub)) then return sub end
    end
    return nil
end

-- The clock: on the server (the world's), and here at once in multiplayer so you see it. Only ever forward
-- (RC.setClock: an earlier hour is the next day's); within: left as it is when already that many hours past the hour.
function RCSu.setClock(player, hour, within)
    local key, arg = RCSu.serverDo(player, "time", { hour = hour, within = within })
    if J.isMultiplayerClient() then
        J.ReleaseChecks.setClock(hour, within)
        return "IGUI_ALJ_RelCheck_SetupDone_TimeSent", string.format("%02d:00", hour)
    end
    return key, arg
end

-- ---------------------------------------------------------------- the helpers
local F = RCSu.fns

-- The scenario test's setup: the building you stand in becomes a base with quarters and stores, and a crew spawned
-- beside it moves in (ScenarioTest's own guard: single player, a test save; its own steps and log).
function F.testbase(player)
    local S, St = J.ScenarioTest, T()
    local allowed, why = S.allowed()
    if not allowed then return "IGUI_ALJ_RelCheck_TestBaseRefused", J.keyed(why) end
    if St.active ~= nil then return "IGUI_ALJ_SelfTest_Busy" end
    -- One already here (an earlier Run all, or the other version's check) is used as it is: the scenario's setup
    -- refuses to build over a base.
    local RCS = J.ReleaseCheckServer
    local had = RCS and type(RCS.baseFor) == "function" and RCS.baseFor(player, RCSu.testBaseReach, S.baseName) or nil
    if had ~= nil and had.name == S.baseName and J.Residents and type(J.Residents.residents) == "function" then
        local n = #J.Residents.residents(had.id)
        if n > 0 then return "IGUI_ALJ_RelCheck_SetupDone_TestBase", n end
    end
    if S.setup(player) ~= true then return "IGUI_ALJ_RelCheck_SetupFailed" end
    return "IGUI_ALJ_RelCheck_TestBaseStarted", nil, { timeoutMs = RCSu.testBaseMs,
        untilFn = function() return St.active == nil end,
        doneFn = function()
            local last = St.last
            local c = type(last) == "table" and last.counts or {}
            if (c.FAIL or 0) > 0 then return "IGUI_ALJ_RelCheck_TestBaseFailed", S.fileName end
            local base = type(last) == "table" and last.base or nil
            local n = base and J.Residents and type(J.Residents.residents) == "function" and #J.Residents.residents(base.id) or 0
            return "IGUI_ALJ_RelCheck_SetupDone_TestBase", n
        end }
end

function F.night(player) return RCSu.setClock(player, RCSu.nightHour, RCSu.nightWithin) end
function F.day(player) return RCSu.setClock(player, RCSu.dayHour, RCSu.dayWithin) end
function F.calm(player) return RCSu.serverDo(player, "calm", {}) end

-- Call the medic for you, as the right-click entry does (MedicServer's MS.call; its answer is what the setup did: one
-- that isn't "on the way" couldn't stage the test). In multiplayer it's sent like the entry's command.
function F.call_medic(player)
    if J.isMultiplayerClient() then
        J.Menu.run(player, "medicCall", {})
        return "IGUI_ALJ_RelCheck_SetupSent"
    end
    local MS = J.Injuries and J.Injuries.medicServer or nil
    if MS == nil or type(MS.call) ~= "function" then return "IGUI_ALJ_RelCheck_SetupFailed" end
    local key, args = MS.call(player)
    args = type(args) == "table" and args or {}
    J.notice(player, key, unpack(args))
    J.log(string.format("release check: called the medic for %s: %s %s", tostring(J.playerKey(player)), tostring(key), tostring(args[1] or "")))
    return key, args[1]
end

function F.traders(player)
    J.Menu.run(player, "traders_now")
    return "IGUI_ALJ_RelCheck_SetupDone_Traders"
end

-- A refugee party now (the Traders menu's command: no roll, hours or cooldown, but the beds count). Nothing is said here
-- about a refusal: the admin is told why, and the refugee party's verdict is NOT SET UP while the base has no free bed.
function F.refugees(player)
    -- the visit this sends is the one the refugee steps read (ReleaseCheckAuto.refugeeSince): opened at or after this
    RCSu.state.refugees = { since = J.worldHours() }
    J.Menu.run(player, "traders_refugees")
    return "IGUI_ALJ_RelCheck_SetupDone_Refugees"
end

function F.hostiles(player) return RCSu.serverDo(player, "spawn", { kind = "hostiles" }) end

-- Single player: wait for the spawn of kind to come (A-Life takes the request, then may refuse it a moment later: the
-- neutral NPC was asked for inside the base and never came, while the setup said it was on its way). RCSu.state[stateKey]
-- (default: kind) gets { uids, x, y, z } once they're there. Multiplayer: nil (the server's note says what it did).
function RCSu.spawnWait(kind, doneKey, doneArg, stateKey)
    local RCS = J.ReleaseCheckServer
    if J.isMultiplayerClient() or RCS == nil or type(RCS.spawnStatus) ~= "function" then return nil end
    local spawn = RCS.spawns and RCS.spawns[kind] or nil
    local status, got
    return { timeoutMs = RCSu.spawnMs,
        untilFn = function()
            status, got = RCS.spawnStatus(spawn)
            return status ~= "waiting"
        end,
        doneFn = function()
            if status ~= "done" then return "IGUI_ALJ_RelCheck_SpawnFailed", tostring(got) end
            RCSu.state[stateKey or kind] = { uids = got, x = spawn.x, y = spawn.y, z = spawn.z, requestId = spawn.requestId }
            return doneKey, doneArg
        end }
end

function F.neutral_npc(player)
    local key, arg = RCSu.serverDo(player, "spawn", { kind = "neutral" })
    RCSu.state.neutral = nil
    local wait = key == "IGUI_ALJ_RelCheck_SetupDone_Spawn" and RCSu.spawnWait("neutral", "IGUI_ALJ_RelCheck_SetupDone_Arrived", arg) or nil
    return key, arg, wait
end

-- Next to the neutral NPC the setup before spawned (outside the base: A-Life spawns no one inside it), so the tests that
-- want someone within reach have them (single player).
function F.to_neutral(player)
    local n = RCSu.state.neutral
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local record = type(n) == "table" and type(n.uids) == "table" and reg and reg.read(n.uids[1]) or nil
    local x, y = J.xy(record and record.worldPosition)
    if x == nil then return "IGUI_ALJ_RelCheck_NoNeutral" end
    local z = math.floor(tonumber(record.worldPosition.z) or 0)
    x, y = math.floor(x), math.floor(y)
    local spot = W().outdoorTileNear(x - RCSu.neutralGap, y, 2, { allowBase = true, z = z })
    local tx, ty = spot and spot.x or (x - RCSu.neutralGap), spot and spot.y or y
    W().teleport(player, tx, ty, z)
    return "IGUI_ALJ_RelCheck_SetupDone_Teleport", string.format("%d,%d", tx, ty)
end

-- A preset from A-Life's NPC Creation panel set to "Set name": { id, name }, or nil.
function RCSu.fixedPreset()
    local custom = ProjectALife and ProjectALife.CustomProfiles
    for _, profile in ipairs(custom and type(custom.profiles) == "table" and custom.profiles or {}) do
        local general = type(profile) == "table" and type(profile.general) == "table" and profile.general or nil
        if general and string.lower(tostring(general.nameMode or "")) == "fixed" and type(general.fixedName) == "string" and general.fixedName ~= "" then
            return { id = profile.id, name = general.fixedName }
        end
    end
    return nil
end

-- Single player, with no Set name preset of yours: one made for the test, in A-Life's loaded catalog only (Catalog.current,
-- which its spawn and J.creatorName read), never in its presets file, so it's gone at the next load; RCSu.dropTempPreset
-- removes it, and the NPC, once the test is done. A blank preset (CustomProfiles.blank, the Creator's own) set to Set
-- name, with a spawn weight of 0 and out of the roster lists, so nothing else spawns from it. { id, name, temp } or nil.
function RCSu.tempPreset()
    local custom, catalog = ProjectALife and ProjectALife.CustomProfiles, ProjectALife and ProjectALife.Catalog
    local current = catalog and type(catalog.current) == "table" and catalog.current or nil
    if custom == nil or type(custom.blank) ~= "function" or current == nil or type(current.npcs) ~= "table" or type(catalog.faction) ~= "function" then
        return nil
    end
    local ok, profile = pcall(custom.blank, RCSu.tempPresetId)
    if not ok or type(profile) ~= "table" or type(profile.general) ~= "table" then return nil end
    local general = profile.general
    if catalog.faction(general.faction) == nil then
        local first = type(current.factionOrder) == "table" and current.factionOrder[1] or nil
        if type(first) ~= "table" or first.id == nil then return nil end
        general.faction = first.id
    end
    general.name, general.nameMode, general.fixedName, general.spawnWeight = "ALJ release check", "fixed", RCSu.tempName, 0
    current.npcs[RCSu.tempPresetId] = profile
    return { id = RCSu.tempPresetId, name = RCSu.tempName, temp = true }
end

-- Who came from the creator spawn: the uids the setup's wait saw, and whoever A-Life's group outcome for its request lists
-- (a spawn that came after the wait gave up, or is still on its way).
function RCSu.creatorSpawned()
    local spawned, uids, seen = RCSu.state.creator_spawn, {}, {}
    local function add(uid) if uid ~= nil and not seen[uid] then seen[uid] = true uids[#uids + 1] = uid end end
    if type(spawned) ~= "table" then return uids end
    for _, uid in ipairs(type(spawned.uids) == "table" and spawned.uids or {}) do add(uid) end
    local service = ProjectALife and ProjectALife.DebugService
    if spawned.requestId ~= nil and service and type(service.groupStatus) == "function" then
        local ok, outcome = pcall(service.groupStatus, spawned.requestId)
        for _, uid in ipairs(ok and type(outcome) == "table" and type(outcome.actorUids) == "table" and outcome.actorUids or {}) do add(uid) end
    end
    return uids
end

-- The made-up preset gone again, and whoever the test spawned from it (FullTestWorld's purge: A-Life's admin removal).
-- Runs after the creator test, on Stop, when the window closes, and before the next creator spawn.
function RCSu.dropTempPreset()
    local preset = RCSu.state.creator
    if type(preset) ~= "table" or not preset.temp then return false end
    for _, uid in ipairs(RCSu.creatorSpawned()) do pcall(W().purge, uid) end
    local catalog = ProjectALife and ProjectALife.Catalog
    if catalog and type(catalog.current) == "table" and type(catalog.current.npcs) == "table" then catalog.current.npcs[preset.id] = nil end
    RCSu.state.creator, RCSu.state.creator_spawn = nil, nil
    return true
end

function F.creator_npc(player)
    RCSu.dropTempPreset()   -- (the last one's preset and NPC, before this spawn writes over what it noted)
    RCSu.state.creator_spawn = nil
    local preset = RCSu.fixedPreset()
    if preset == nil and not J.isMultiplayer() then preset = RCSu.tempPreset() end
    if preset == nil then return "IGUI_ALJ_RelCheck_NoCreatorPreset" end
    RCSu.state.creator = preset
    local key, arg = RCSu.serverDo(player, "spawn", { kind = "creator", profileId = preset.id })
    if key ~= "IGUI_ALJ_RelCheck_SetupDone_Spawn" then return key, arg end
    -- (the request noted now, so the NPC is found to clear away even if the wait gives up before they come)
    local RCS = J.ReleaseCheckServer
    local spawn = RCS and type(RCS.spawns) == "table" and RCS.spawns.creator or nil
    if type(spawn) == "table" and spawn.requestId ~= nil then RCSu.state.creator_spawn = { requestId = spawn.requestId } end
    return "IGUI_ALJ_RelCheck_SetupDone_Creator", preset.name, RCSu.spawnWait("creator", "IGUI_ALJ_RelCheck_SetupDone_Creator", preset.name, "creator_spawn")
end

-- What runs after a step's test is done (ReleaseCheckAuto.lua RCA.runCheck): the made-up preset is cleared away.
RCSu.after = RCSu.after or {}
RCSu.after.creator_name = function() RCSu.dropTempPreset() end

function F.zombies(player)
    if J.isMultiplayer() then return "IGUI_ALJ_RelCheck_SetupSpOnly" end
    local w = W()
    local okX, x = J.call(player, "getX")
    local okY, y = J.call(player, "getY")
    local _, z = J.call(player, "getZ")
    if not (okX and okY) then return "IGUI_ALJ_RelCheck_SetupFailed" end
    x, y, z = math.floor(x), math.floor(y), math.floor(tonumber(z) or 0)
    for _, d in ipairs(RCSu.zombieTiles) do
        for _, o in ipairs({ { d, 0 }, { -d, 0 }, { 0, d }, { 0, -d } }) do
            if w.standable(x + o[1], y + o[2], z) then
                local made = w.zombies(x + o[1], y + o[2], z, RCSu.zombieCount)
                if #made > 0 then return "IGUI_ALJ_RelCheck_SetupDone_Zombies", #made end
            end
        end
    end
    return "IGUI_ALJ_RelCheck_SetupFailed"
end

-- Zombies on the neutral NPC the setup before spawned (single player): RCSu.rescueZombies of them on the first standable tile
-- next to them, so they're being mauled when you come to their rescue.
RCSu.rescueZombies = 3
function F.rescue_zombies(player)
    if J.isMultiplayer() then return "IGUI_ALJ_RelCheck_SetupSpOnly" end
    local n = RCSu.state.neutral
    local reg = ProjectALife and ProjectALife.ActorRegistry
    local record = type(n) == "table" and type(n.uids) == "table" and reg and reg.read(n.uids[1]) or nil
    local x, y = J.xy(record and record.worldPosition)
    if x == nil then return "IGUI_ALJ_RelCheck_NoNeutral" end
    local z = math.floor(tonumber(record.worldPosition.z) or 0)
    x, y = math.floor(x), math.floor(y)
    local w = W()
    for _, o in ipairs({ { 1, 0 }, { 0, 1 }, { 0, -1 }, { -1, 0 }, { 1, 1 } }) do
        if w.standable(x + o[1], y + o[2], z) then
            local made = w.zombies(x + o[1], y + o[2], z, RCSu.rescueZombies)
            if #made > 0 then return "IGUI_ALJ_RelCheck_SetupDone_Zombies", #made end
        end
    end
    return "IGUI_ALJ_RelCheck_SetupFailed"
end

-- Your nearest base (single player: the server's own reading) and its rectangle.
function RCSu.base(player)
    local RCS = J.ReleaseCheckServer
    if RCS == nil or type(RCS.baseFor) ~= "function" then return nil end
    return RCS.baseFor(player)
end

-- Quarters: with none at your nearest base, the rooms with beds in its Main building become quarters (the scenario's
-- own way), and the residents are given rooms and beds.
function F.quarters(player)
    local base = RCSu.base(player)
    if base == nil then return "IGUI_ALJ_RelCheck_NoBase" end
    local B, R = J.BaseAreas, J.Residents
    local have = #B.quartersOf(base.id)
    if have > 0 then
        if R and type(R.assignRooms) == "function" then pcall(R.assignRooms, base) end
        return "IGUI_ALJ_RelCheck_SetupDone_QuartersHad", have
    end
    local main
    for _, a in ipairs(B.areasOf(base.id)) do if a.role == "main" then main = a end end
    if main == nil then return "IGUI_ALJ_RelCheck_NoMain" end
    local util = J.ScenarioTest.util
    local rooms = util.roomsWithBeds(main)
    if #rooms == 0 then return "IGUI_ALJ_RelCheck_NoBedRooms" end
    local who, n = B.who(player), 0
    for i = 1, math.min(RCSu.quartersRooms, #rooms) do
        local room = rooms[i].room
        if B.addArea(base.id, { role = "quarters", x1 = room.x1, y1 = room.y1, x2 = room.x2, y2 = room.y2, roomId = room.id,
                roomName = room.name, z = room.z }, who) ~= nil then n = n + 1 end
    end
    if R and type(R.assignRooms) == "function" then pcall(R.assignRooms, base) end
    return n > 0 and "IGUI_ALJ_RelCheck_SetupDone_Quarters" or "IGUI_ALJ_RelCheck_SetupFailed", n
end

-- To the middle of your nearest base's Main building (else its grounds), on the ground floor.
function F.home(player)
    local base, rect = RCSu.base(player)
    if base == nil then return "IGUI_ALJ_RelCheck_NoBase" end
    for _, a in ipairs(J.BaseAreas.areasOf(base.id)) do if a.role == "main" then rect = a end end
    local x, y = math.floor((rect.x1 + rect.x2) / 2), math.floor((rect.y1 + rect.y2) / 2)
    W().teleport(player, x, y, 0)
    return "IGUI_ALJ_RelCheck_SetupDone_Teleport", string.format("%d,%d", x, y)
end

-- RCSu.awayTiles east of your nearest base (else of you).
function F.away(player)
    local _, rect = RCSu.base(player)
    local x, y
    if rect ~= nil then
        x, y = rect.x2 + RCSu.awayTiles, math.floor((rect.y1 + rect.y2) / 2)
    else
        local _, px = J.call(player, "getX")
        local _, py = J.call(player, "getY")
        if tonumber(px) == nil then return "IGUI_ALJ_RelCheck_SetupFailed" end
        x, y = math.floor(px) + RCSu.awayTiles, math.floor(py)
    end
    W().teleport(player, x, y, 0)
    return "IGUI_ALJ_RelCheck_SetupDone_Teleport", string.format("%d,%d", x, y)
end

-- The nearest resident very tired (the self-test's admin field set: Self-test > Undo self-test changes puts it back).
function F.tired(player)
    local target = RCSu.nearestResident(player, RCSu.residentRadius)
    if target == nil then return "IGUI_ALJ_RelCheck_NoResident", RCSu.residentRadius end
    local m = type(target.record.memory) == "table" and target.record.memory or {}
    local needs = {}
    local had = J.jimmyField(m, "jimmyNeeds")
    for k, v in pairs(type(had) == "table" and had or { hunger = 0, thirst = 0, stress = 0, drunk = 0, sickness = 0 }) do needs[k] = v end
    needs.fatigue, needs.lastHours = RCSu.tiredFatigue, J.worldHours()
    T().send(player, "selftest_snapshot", { uids = { target.uid } })
    T().send(player, "selftest_set", { uid = target.uid, field = "jimmyNeeds", value = needs })
    RCSu.state.tired = { uid = target.uid, name = J.nameOf(target.record, target.uid), fatigue = RCSu.tiredFatigue }
    return "IGUI_ALJ_RelCheck_SetupDone_Tired", RCSu.state.tired.name
end

-- The nearest resident dying of thirst (as "tired": Self-test > Undo self-test changes puts it back).
RCSu.thirstyThirst = 100
-- A message of ours shown the way the server's notices are (J.showNotice): into A-Life 1.5's journal (a card and a row in
-- its Log), else as a halo note. The test (journal_notice) then looks for it in the journal.
function F.jeem_notice(player)
    local where = J.showNotice(player, "IGUI_ALJ_RelCheck_NoticeTest")
    return (where == "journal" or where == "held") and "IGUI_ALJ_RelCheck_SetupDone_NoticeJournal" or "IGUI_ALJ_RelCheck_SetupDone_NoticeHalo"
end

function F.thirsty(player)
    local target = RCSu.nearestResident(player, RCSu.residentRadius)
    if target == nil then return "IGUI_ALJ_RelCheck_NoResident", RCSu.residentRadius end
    local m = type(target.record.memory) == "table" and target.record.memory or {}
    local needs = {}
    local had = J.jimmyField(m, "jimmyNeeds")
    for k, v in pairs(type(had) == "table" and had or { hunger = 0, fatigue = 0, stress = 0, drunk = 0, sickness = 0 }) do needs[k] = v end
    needs.thirst, needs.lastHours, needs.weak = RCSu.thirstyThirst, J.worldHours(), nil
    T().send(player, "selftest_snapshot", { uids = { target.uid } })
    T().send(player, "selftest_set", { uid = target.uid, field = "jimmyNeeds", value = needs })
    RCSu.state.thirsty = { uid = target.uid, name = J.nameOf(target.record, target.uid) }
    return "IGUI_ALJ_RelCheck_SetupDone_Thirsty", RCSu.state.thirsty.name
end

local function give(player, list) return RCSu.serverDo(player, "give", { items = list }) end
function F.vitamins(player) return give(player, RCSu.items.vitamins) end
function F.radio(player) return give(player, RCSu.items.radio) end
-- (a new lend: whoever an earlier test saw carrying your kit no longer proves this one came back)
function F.equip_kit(player)
    RCSu.state.lent = nil
    return give(player, RCSu.items.equip_kit)
end
function F.equip_bag(player)
    RCSu.state.lent = nil
    return give(player, RCSu.items.equip_bag)
end
function F.gun(player) return give(player, RCSu.items.gun) end
function F.vest(player) return give(player, RCSu.items.vest) end

-- The nearest resident follows you (A-Life's own follow order, as its talk window gives it; single player: the order is
-- kept where the NPC's AI runs).
function F.follow(player)
    local target = RCSu.nearestResident(player, RCSu.residentRadius)
    if target == nil then return "IGUI_ALJ_RelCheck_NoResident", RCSu.residentRadius end
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    if decisions == nil or type(decisions.setOrder) ~= "function" then return "IGUI_ALJ_RelCheck_SetupFailed" end
    local ok, done = pcall(decisions.setOrder, target.uid, target.record.generation,
        { kind = "follow", player = player, untilMs = J.nowMs() + RCSu.followMs, source = "player" })
    if not ok or done ~= true then return "IGUI_ALJ_RelCheck_SetupFailed" end
    RCSu.state.follow = { uid = target.uid, name = J.nameOf(target.record, target.uid) }
    return "IGUI_ALJ_RelCheck_SetupDone_Follow", RCSu.state.follow.name
end

-- The nearest resident holding a gun has it emptied (loaded rounds and A-Life's spare rounds for its slot), and boxes of
-- its rounds go into the base's Ammo store.
function RCSu.ranged(item)
    local _, ranged = J.call(item, "isRanged")
    return ranged == true
end
-- A box's full type ("Base.556Box": AddItem wants the module, and a gun's AmmoBox may come without it).
function RCSu.fullType(name)
    if type(name) ~= "string" or name == "" then return nil end
    if string.find(name, ".", 1, true) then return name end
    return "Base." .. name
end

function F.dry_gun(player)
    local target, gun
    for _, sub in ipairs(T().subjects(player, RCSu.residentRadius * 2)) do
        local m = type(sub.record.memory) == "table" and sub.record.memory or {}
        local _, item = J.call(sub.shell, "getPrimaryHandItem")
        if target == nil and type(J.jimmyField(m, "jimmyResident")) == "table" and RCSu.ranged(item) then target, gun = sub, item end
    end
    if target == nil then return "IGUI_ALJ_RelCheck_NoGunner", RCSu.residentRadius * 2 end
    J.call(gun, "setCurrentAmmoCount", 0)
    J.call(gun, "setRoundChambered", false)
    local _, data = J.call(target.shell, "getModData")
    if type(data) == "table" then data.ProjectALifePrimaryAmmoUnits, data.ProjectALifeSecondaryAmmoUnits = 0, 0 end
    local _, fullType = J.call(gun, "getFullType")
    local ammo = J.GiftWorth and J.GiftWorth.ammoOf(fullType) or nil
    RCSu.state.dry = { uid = target.uid, name = J.nameOf(target.record, target.uid), gun = fullType }
    if ammo == nil or ammo.box == nil then return "IGUI_ALJ_RelCheck_SetupDone_DryNoBox", RCSu.state.dry.name end
    RCSu.state.dry.box = RCSu.fullType(ammo.box)
    local key = RCSu.serverDo(player, "stock", { kind = "ammo", items = { [RCSu.state.dry.box] = RCSu.ammoBoxes } })
    if key ~= "IGUI_ALJ_RelCheck_SetupDone_Stock" and key ~= "IGUI_ALJ_RelCheck_SetupSent" then
        return "IGUI_ALJ_RelCheck_SetupDone_DryNoStore", RCSu.state.dry.name
    end
    -- (their next top-up comes at the next game minute: one drawn before the setup holds the next back half an hour)
    RCSu.serverDo(player, "topup", { uid = target.uid })
    return "IGUI_ALJ_RelCheck_SetupDone_DryGun", RCSu.state.dry.name
end

function F.medical_store(player) return RCSu.serverDo(player, "stock", { kind = "medical", items = RCSu.medical }) end

-- A resident at your nearest base becomes its medic (the test crew has none).
function F.make_medic(player) return RCSu.serverDo(player, "medic") end

-- The quartermaster (0.8.0): a drop box beside you with things to sort and a store of each of their kinds; a resident at
-- work as the quartermaster now; a rotten tomato in the Food store and in the drop box.
function F.dropbox(player) return RCSu.serverDo(player, "dropbox") end
function F.quartermaster(player) return RCSu.serverDo(player, "quartermaster") end
function F.rotten_food(player) return RCSu.serverDo(player, "rotten") end

-- 0.8.1: four tagged foods in the Food store of your nearest base, in the reverse of the pantry's order.
function F.pantry_food(player) return RCSu.serverDo(player, "pantry_food") end

-- 0.8.2: a second materials store at your nearest base (a free container nearest you).
function F.materials_two(player) return RCSu.serverDo(player, "materials_two") end

-- Jobs (0.8.0): a tool in your nearest base's Tools store (the first store tile holds tools too if it has none), and a
-- resident at work at a job now (the quartermaster's setup, for that job).
RCSu.tools = { axe = "Base.Axe", saw = "Base.Saw", watering_can = "Base.WateredCan" }
function F.axe(player) return RCSu.serverDo(player, "stock", { kind = "tools", items = { [RCSu.tools.axe] = 1 } }) end
function F.saw(player) return RCSu.serverDo(player, "stock", { kind = "tools", items = { [RCSu.tools.saw] = 1 } }) end
function F.watering_can(player) return RCSu.serverDo(player, "stock", { kind = "tools", items = { [RCSu.tools.watering_can] = 1 } }) end
function F.woodcutter(player) return RCSu.serverDo(player, "woodcutter") end
function F.carpenter(player) return RCSu.serverDo(player, "carpenter") end
function F.forager(player) return RCSu.serverDo(player, "forager") end
function F.farmer(player) return RCSu.serverDo(player, "farmer") end

-- A resident at your nearest base takes A-Life's Stealth specialty (the server writes the conduct), and every body near you
-- with it on their record gets it stamped as well: A-Life stamps a body's conduct only when it makes the body.
function F.make_stealth(player)
    local key, arg = RCSu.serverDo(player, "stealth")
    for _, sub in ipairs(T().subjects(player, RCSu.residentRadius * 4)) do
        local m = type(sub.record.memory) == "table" and sub.record.memory or {}
        local _, data = J.call(sub.shell, "getModData")
        if m.conduct == "stealth" and type(data) == "table" then data.ProjectALifeConduct = "stealth" end
    end
    return key, arg
end

-- Some standing with a faction (a fresh save has none for the reputation tests to read).
function F.standing(player) return RCSu.serverDo(player, "standing") end

-- The trader of the visiting party stays (rt_stay asks them in a conversation; the stall test needs one who did). Single
-- player: asked again every RCSu.traderEveryMs until a trader of the visit is there (the traders setup just sent them).
function F.trader_stay(player)
    local RCS = J.ReleaseCheckServer
    if J.isMultiplayerClient() or RCS == nil or type(RCS.run.trader_stay) ~= "function" then return RCSu.serverDo(player, "trader_stay") end
    local nextMs, ok, key, arg = 0, false, nil, nil
    return "IGUI_ALJ_RelCheck_TraderNotYet", nil, { timeoutMs = RCSu.traderMs,
        untilFn = function()
            local now = J.nowMs()
            if now < nextMs then return false end
            nextMs = now + RCSu.traderEveryMs
            local okCall, done, k, a = pcall(RCS.run.trader_stay, player)
            ok, key, arg = okCall and done == true, okCall and k or "IGUI_ALJ_RelCheck_SetupFailed", okCall and a or nil
            return ok or key ~= "IGUI_ALJ_RelCheck_TraderNotYet"
        end,
        doneFn = function() return key, arg end }
end

-- How many of an NPC's wounds are treated, as this machine sees the record.
function RCSu.treatedOn(record)
    local m = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    return J.ReleaseChecks.treated(J.ReleaseChecks.woundsOf(m, J.worldHours()))
end

-- The nearest resident within radius who isn't a medic (and isn't skipUid), else the nearest resident.
function RCSu.patient(player, radius, skipUid)
    -- (a medic is A-Life's conduct, as Medic.lua reads it: jimmyResident has no specialty field)
    local function isMedic(sub)
        local m = type(sub.record.memory) == "table" and sub.record.memory or {}
        return m.conduct == "medic" or sub.uid == skipUid
    end
    return RCSu.nearestResident(player, radius, isMedic)
        or RCSu.nearestResident(player, radius, function(sub) return sub.uid == skipUid end)
end

-- One cut on an arm of the nearest resident who isn't a medic. Our wound model (A-Life's wounds off): the self-test's
-- wound, undone by Self-test > Undo. A-Life's own wounds: its own way of adding one (Health.addInjury,
-- a blade on a limb), on the body this game runs: single player only.
function F.wound_resident(player)
    local target = RCSu.patient(player, RCSu.residentRadius * 2)
    if target == nil then return "IGUI_ALJ_RelCheck_NoResident", RCSu.residentRadius * 2 end
    local name = J.nameOf(target.record, target.uid)
    local before = RCSu.treatedOn(target.record)
    local W = J.Wounds14
    if W ~= nil and type(W.on) == "function" and W.on() then
        if J.isMultiplayer() then return "IGUI_ALJ_RelCheck_SetupSpOnly" end
        local health = ProjectALife and ProjectALife.Health
        local _, data = J.call(target.shell, "getModData")
        if health == nil or type(health.addInjury) ~= "function" or type(data) ~= "table" then return "IGUI_ALJ_RelCheck_SetupFailed" end
        local ok = pcall(health.addInjury, target.shell, data, "blade", "limb")
        if not ok then return "IGUI_ALJ_RelCheck_SetupFailed" end
    else
        T().send(player, "selftest_snapshot", { uids = { target.uid } })
        T().send(player, "npcInjured", { uid = target.uid, part = T().freePart(target.uid, "arm_l"), kind = "laceration", severity = RCSu.woundSeverity })
    end
    RCSu.state.wounded = { uid = target.uid, name = name, treated = before }
    return "IGUI_ALJ_RelCheck_SetupDone_Wound", name
end

-- Knocks down the nearest resident who isn't a medic or the one wounded (A-Life 1.4's own downed state: its injury debug
-- action, single player).
function F.down_resident(player)
    local wounded = RCSu.state.wounded
    local target = RCSu.patient(player, RCSu.residentRadius * 2, wounded and wounded.uid or nil)
    if target == nil then return "IGUI_ALJ_RelCheck_NoResident", RCSu.residentRadius * 2 end
    local injury = ProjectALife and ProjectALife.Injury
    if injury == nil or type(injury.debugCommand) ~= "function" then return "IGUI_ALJ_RelCheck_NeedsAlife14" end
    local ok, answer = pcall(injury.debugCommand, player, { uid = target.uid, action = "injure" })
    if not ok or type(answer) ~= "table" or answer.ok ~= true then
        return "IGUI_ALJ_RelCheck_DownRefused", tostring(ok and type(answer) == "table" and answer.reason or answer)
    end
    RCSu.state.downed = { uid = target.uid, name = J.nameOf(target.record, target.uid) }
    return "IGUI_ALJ_RelCheck_SetupDone_Down", RCSu.state.downed.name
end

-- Your body parts bandaged now, and how many are treated (bandaged, or disinfected: a medic cleans a scratch before
-- bandaging it, MedicServer's disinfect raising the part's alcohol level).
function RCSu.bandagedParts(player)
    local _, body = J.call(player, "getBodyDamage")
    local _, parts = J.call(body, "getBodyParts")
    local _, size = J.call(parts, "size")
    local n, treated = 0, 0
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, part = J.call(parts, "get", i)
        local _, bandaged = J.call(part, "bandaged")
        local _, alcohol = J.call(part, "getAlcoholLevel")
        if bandaged == true then n = n + 1 end
        if bandaged == true or (tonumber(alcohol) or 0) > 0 then treated = treated + 1 end
    end
    return n, treated
end

-- A scratch on your left hand (single player: your health is this machine's).
function F.hurt_me(player)
    local _, body = J.call(player, "getBodyDamage")
    local part = BodyPartType ~= nil and BodyPartType.Hand_L or nil
    local _, hand = J.call(body, "getBodyPart", part)
    if hand == nil then return "IGUI_ALJ_RelCheck_SetupFailed" end
    J.call(hand, "setScratched", true, true)
    local bandaged, treated = RCSu.bandagedParts(player)
    RCSu.state.hurt = { bandaged = bandaged, treated = treated }
    return "IGUI_ALJ_RelCheck_SetupDone_HurtMe"
end

-- Your standing with each faction now, for the reputation tests to compare against. Kept in a file too
-- (RCSu.repFile), so a test after quitting and loading the save still has it.
RCSu.repFile = "alj_release_check_rep.txt"

-- The snapshot as lines ("<player>\t<faction>\t<total>\t<people>\t<kept>\t<rumor>", a part with none: "-") and back.
function RCSu.encodeRep(who, rep)
    local out = {}
    local function n(v) return tonumber(v) ~= nil and tostring(tonumber(v)) or "-" end
    for _, row in ipairs(type(rep) == "table" and type(rep.factions) == "table" and rep.factions or {}) do
        if row.id ~= nil then
            out[#out + 1] = table.concat({ tostring(who), (string.gsub(tostring(row.id), "[\t\r\n]", " ")), n(row.total), n(row.people), n(row.kept), n(row.rumor) }, "\t")
        end
    end
    return out
end
function RCSu.decodeRep(who, lines)
    local factions = {}
    for _, line in ipairs(type(lines) == "table" and lines or {}) do
        local p, id, total, people, kept, rumor = string.match(tostring(line), "^([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)$")
        if p ~= nil and p == tostring(who) then
            factions[#factions + 1] = { id = id, total = tonumber(total), people = tonumber(people), kept = tonumber(kept), rumor = tonumber(rumor) }
        end
    end
    if #factions == 0 then return nil end
    return { factions = factions }
end

-- The snapshot this session took, else the one in the file (a reload since).
function RCSu.repOf(player)
    if type(RCSu.state.rep) ~= "table" then
        RCSu.state.rep = RCSu.decodeRep(J.ReleaseChecks.playerKey(player), J.ReleaseChecks.readLines(RCSu.repFile))
    end
    return RCSu.state.rep
end

function F.rep_snapshot(player)
    return "IGUI_ALJ_RelCheck_Asking", nil, RCSu.asking(player, "rc_standing", {}, function(result)
        local factions = type(result) == "table" and type(result.factions) == "table" and result.factions or {}
        RCSu.state.rep = { factions = factions, atMs = J.nowMs() }
        J.ReleaseChecks.writeLines(RCSu.repFile, RCSu.encodeRep(J.ReleaseChecks.playerKey(player), RCSu.state.rep))
        return "IGUI_ALJ_RelCheck_SetupDone_RepSnapshot", #factions
    end)
end

return RCSu
