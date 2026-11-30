-- Full test stations: preflight (checks, sites, the player and the world set up for testing), base (teleport to a
-- house, build the test base round it, stores, quarters, spawn and recruit a crew, check their first minutes and the
-- quarters' containers), attach (a single station on the base kept from before) and cleanup (everything put back).
-- The framework is Services/FullTest.lua; every number here is in docs/tuning.md ("Full test").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/FullTest"
local J = ProjectALifeJimmy

local F = J.FullTest
local W = F.W
local T = J.SelfTest

local Base = F.base or {}
F.base = Base
Base.crewSize = 4
Base.spawnClear = 20       -- the crew spawns this far past the grounds (A-Life refuses the grounds plus 8, SpawnPolicy.safehouseMargin)
Base.spawnMargin = 10      -- and never on a tile within this of any base (8, plus room for the group to scatter)
Base.yardGap = 5           -- "quarters left alone": stand this far from the building (Stores looks 3 tiles round a quarters area)
Base.maxOpen = 300         -- standable tiles kept per floor
Base.maxBlocked = 20
Base.closetTiles = 8
Base.quiet = { { "Traders_Chance", 0 }, { "Bases_Raids", false }, { "Sieges_Chance", 0 }, { "Homes_FoundChance", 0 },
    { "Homes_JoinChance", 0 } }   -- nothing of ours visits or raids uninvited mid-test
Base.why = { IGUI_ALJ_FullTest_WhyMultiplayer = "single player only",
    IGUI_ALJ_FullTest_WhyNotTestSave = "tick the sandbox option 'Allow the destructive scenario test' or use a save named with 'test'" }

local function key(x, y, z) return tostring(x) .. "," .. tostring(y) .. "," .. tostring(z or 0) end

-- ---------------------------------------------------------------- the layout survey (every floor of the house)
function Base.newLayout()
    return { rooms = {}, roomOrder = {}, containers = {}, doors = {}, windows = {}, open = {}, openSet = {}, blockedMaybe = {},
        tally = {}, closets = {}, blocked = {}, floors = {} }
end

-- The rooms either side of a door or window (it sits on its square's north or west edge), as J.roomKey text (exact:
-- tostring(getRoomID()) merged neighbouring rooms).
local function sideRooms(e, sq)
    local out = {}
    local other = e.north and W.square(e.x, e.y - 1, e.z) or W.square(e.x - 1, e.y, e.z)
    for _, s in ipairs({ sq, other }) do
        local id = J.roomKey(s)
        if id ~= nil then out[#out + 1] = id end
    end
    return out
end

local function tally(L, ids, field, e)
    for _, id in ipairs(ids) do
        local t = L.tally[id] or { doors = 0, windows = 0 }
        L.tally[id] = t
        t[field] = t[field] + 1
        if field == "doors" then t.door = e end
    end
end

function Base.surveySquare(L, x, y, z, sq)
    local edges = { doors = {}, windows = {} }
    W.edgesOnSquare(sq, x, y, z, edges, true)
    for _, e in ipairs(edges.doors) do L.doors[#L.doors + 1] = e tally(L, sideRooms(e, sq), "doors", e) end
    for _, e in ipairs(edges.windows) do L.windows[#L.windows + 1] = e tally(L, sideRooms(e, sq), "windows", e) end
    local id = J.roomKey(sq)
    if id == nil then return end
    local room = L.rooms[id]
    if room == nil then
        local _, r = J.call(sq, "getRoom")
        local _, name = J.call(r, "getName")
        room = { id = id, z = z, name = type(name) == "string" and name or "?", tiles = 0, beds = 0, x1 = x, y1 = y, x2 = x, y2 = y, first = { x = x, y = y, z = z } }
        L.rooms[id] = room
        L.roomOrder[#L.roomOrder + 1] = id
    end
    room.tiles = room.tiles + 1
    room.x1, room.y1, room.x2, room.y2 = math.min(room.x1, x), math.min(room.y1, y), math.max(room.x2, x), math.max(room.y2, y)
    local R = J.Residents
    local _, objects = J.call(sq, "getObjects")
    if R and type(R.bedPlaces) == "function" then
        for _, obj in ipairs(W.toTable(objects)) do local ok, n = pcall(R.bedPlaces, obj) if ok then room.beds = room.beds + (tonumber(n) or 0) end end
    end
    if W.standable(x, y, z) then
        L.open[z] = L.open[z] or {}
        if #L.open[z] < Base.maxOpen then L.open[z][#L.open[z] + 1] = { x = x, y = y, z = z, room = id } end
        L.openSet[key(x, y, z)] = true
        if room.open == nil then room.open = { x = x, y = y, z = z } end
    elseif #L.blockedMaybe < Base.maxBlocked * 4 then
        L.blockedMaybe[#L.blockedMaybe + 1] = { x = x, y = y, z = z, room = id }
    end
    for _, c in ipairs(W.containersOn(sq, x, y, z)) do
        L.containers[#L.containers + 1] = { x = x, y = y, z = z, type = c.type, room = room.name, roomId = id }
    end
end

-- After the scan: door and window counts per room, closets (a small room with one door and no window: the unreachable
-- case once its door is boarded), blocked tiles (furniture next to somewhere standable), the floors with rooms.
function Base.finishLayout(L)
    for id, t in pairs(L.tally) do
        local room = L.rooms[id]
        if room then room.doors, room.windows, room.door = t.doors, t.windows, t.door end
    end
    for _, id in ipairs(L.roomOrder) do
        local room = L.rooms[id]
        room.doors, room.windows = room.doors or 0, room.windows or 0
        if room.tiles <= Base.closetTiles and room.doors == 1 and room.windows == 0 and room.open ~= nil then
            L.closets[#L.closets + 1] = { roomId = id, z = room.z, name = room.name, x1 = room.x1, y1 = room.y1, x2 = room.x2, y2 = room.y2,
                door = room.door, inside = room.open }
        end
    end
    for _, t in ipairs(L.blockedMaybe) do
        local near = false
        for dx = -3, 3 do for dy = -3, 3 do if L.openSet[key(t.x + dx, t.y + dy, t.z)] then near = true end end end
        if near and #L.blocked < Base.maxBlocked then L.blocked[#L.blocked + 1] = t end
    end
    L.floors = {}
    for z, list in pairs(L.open) do if #list > 0 then L.floors[#L.floors + 1] = z end end
    table.sort(L.floors)
    L.blockedMaybe, L.tally = nil, nil
    return L
end

-- Plain data for ModData (and back): the open tiles as one list.
function Base.plainLayout(L)
    if type(L) ~= "table" then return nil end
    local out = { rooms = L.rooms, roomOrder = L.roomOrder, containers = L.containers, doors = L.doors, windows = L.windows,
        closets = L.closets, blocked = L.blocked, floors = L.floors, openList = {} }
    for _, z in ipairs(L.floors or {}) do for _, t in ipairs(L.open[z] or {}) do out.openList[#out.openList + 1] = t end end
    return out
end

-- A layout saved before room ids were read exactly: its room keys are the old lossy text ("9.85180457349943E15",
-- J.isLegacyRoomKey), which no room read now matches (the walks' "in the room" checks would never pass).
function Base.legacyLayout(saved)
    for id in pairs(type(saved) == "table" and type(saved.rooms) == "table" and saved.rooms or {}) do
        if J.isLegacyRoomKey(id) then return true end
    end
    return false
end

function Base.loadLayout(saved)
    local L = Base.newLayout()
    if type(saved) ~= "table" then return L end
    for _, k in ipairs({ "rooms", "roomOrder", "containers", "doors", "windows", "closets", "blocked", "floors" }) do
        if type(saved[k]) == "table" then L[k] = saved[k] end
    end
    for _, t in ipairs(saved.openList or {}) do
        L.open[t.z] = L.open[t.z] or {}
        L.open[t.z][#L.open[t.z] + 1] = t
        L.openSet[key(t.x, t.y, t.z)] = true
    end
    L.blockedMaybe, L.tally = nil, nil
    return L
end

-- Up to want standable tiles on floor z, at least apart tiles from each other. Farthest first: the tile farthest from
-- the middle of them, then each time the one farthest from those picked (ties: lowest x, then y). Taking them in survey
-- order could start in the middle of a room and find nothing far enough away.
function Base.pickTiles(L, z, want, apart)
    local open, out = L.open[z] or {}, {}
    if #open == 0 or want <= 0 then return out end
    local cx, cy = 0, 0
    for _, t in ipairs(open) do cx, cy = cx + t.x, cy + t.y end
    cx, cy = cx / #open, cy / #open
    local function better(d, t, bestD, best)
        return best == nil or d > bestD or (d == bestD and (t.x < best.x or (t.x == best.x and t.y < best.y)))
    end
    local first, firstD
    for _, t in ipairs(open) do
        local d = (t.x - cx) ^ 2 + (t.y - cy) ^ 2
        if better(d, t, firstD, first) then first, firstD = t, d end
    end
    out[1] = { x = first.x, y = first.y, z = z }
    while #out < want do
        local best, bestD
        for _, t in ipairs(open) do
            local d
            for _, o in ipairs(out) do
                local e = (o.x - t.x) ^ 2 + (o.y - t.y) ^ 2
                if d == nil or e < d then d = e end
            end
            if d >= apart * apart and better(d, t, bestD, best) then best, bestD = t, d end
        end
        if best == nil then break end
        out[#out + 1] = { x = best.x, y = best.y, z = z }
    end
    return out
end

function Base.bedRooms(L)
    local out = {}
    for _, id in ipairs(L.roomOrder or {}) do
        local room = L.rooms[id]
        if room and room.beds >= 1 and room.z >= 0 and room.z <= 3 then out[#out + 1] = room end
    end
    table.sort(out, function(a, b) return a.beds > b.beds end)
    return out
end

-- ---------------------------------------------------------------- base helpers
local function houseRect(ctx) return ctx.ft.house and ctx.ft.house.def or ctx.ft.base and ctx.ft.base.def end

local function inOurBase(ctx, x, y)
    local B = J.BaseAreas
    local base = B and B.baseAt(x, y, 0)
    return base ~= nil and ctx.base ~= nil and base.id == ctx.base.id
end

-- An outdoor tile in the grounds at least gap tiles from the building (east, west, south, north in turn).
function Base.yardSpot(ctx, gap)
    local r = houseRect(ctx)
    if r == nil then return nil end
    local cx, cy = F.Sites.centre(r)
    local tries = { { r.x2 + gap + 1, cy }, { r.x1 - gap - 1, cy }, { cx, r.y2 + gap + 1 }, { cx, r.y1 - gap - 1 } }
    for _, p in ipairs(tries) do
        local spot = W.outdoorTileNear(p[1], p[2], 1, { allowBase = true })
        if spot and inOurBase(ctx, spot.x, spot.y) and F.Sites.gap(r, { x1 = spot.x, y1 = spot.y, x2 = spot.x, y2 = spot.y }) >= gap then return spot end
    end
    return nil
end

-- Where the crew spawns: open ground past the grounds and A-Life's no-spawn margin round them.
function Base.crewSpot(ctx)
    local r = houseRect(ctx)
    if r == nil then return nil end
    local cx, cy = F.Sites.centre(r)
    local out = F.Sites.grounds + Base.spawnClear
    local margin = Base.spawnMargin
    for _, p in ipairs({ { r.x2 + out, cy }, { r.x1 - out, cy }, { cx, r.y2 + out }, { cx, r.y1 - out } }) do
        local spot = W.outdoorTileNear(p[1], p[2], 8, { baseMargin = margin })
        if spot then return spot end
    end
    return nil
end

-- The crew's spawn (the base station's, and replacements for the dead): guard mode, friendly, never hostile.
function Base.crewArgs(spot, n)
    return { mode = "guard", count = n or Base.crewSize, x = spot.x, y = spot.y, z = 0, radius = 6, playerStance = "friendly", hostileOverride = false }
end

function Base.hostileTo(ctx, uids)
    local relations = ProjectALife and ProjectALife.Relations
    local out = {}
    for _, uid in ipairs(uids) do
        local ok, hostile = false, nil
        if relations and type(relations.hostileToPlayer) == "function" then ok, hostile = pcall(relations.hostileToPlayer, W.record(uid), ctx.player) end
        if ok and hostile == true then out[#out + 1] = T.nameOf(W.record(uid)) end
    end
    return out
end

function Base.names(uids)
    local out = {}
    for _, uid in ipairs(uids or {}) do out[#out + 1] = T.nameOf(W.record(uid) or { uid = uid }) end
    return table.concat(out, ", ")
end

-- What the quarters' test container (and the Tools store in the quarters) holds now.
function Base.controlCounts(ctx)
    local c = ctx.ft.base and ctx.ft.base.control
    if c == nil then return nil end
    local box = W.containerAt(c.x, c.y, c.z, c.type)
    local out = { beans = W.count(box, "Base.TinnedBeans"), bandage = W.count(box, "Base.Bandage"), plank = W.count(box, "Base.Plank") }
    if c.tools then out.toolsBeans = W.count(W.containerAt(c.tools.x, c.tools.y, c.tools.z, c.tools.type), "Base.TinnedBeans") end
    return out
end

-- Breach house, open ground and far point round the base (the base can move to another candidate on the way).
function Base.chooseAround(ctx, info)
    local S, sites = F.Sites, ctx.ft.sites
    sites.breach = S.findBreach(ctx, info, F.baseName)
    sites.field = S.findField(ctx, info, F.baseName)
    sites.far = S.findFar(ctx, info, sites.field[1] and sites.field[1].dir)
    F.info(ctx, "sites - breach house: " .. S.describe(sites.breach[1]) .. (#sites.breach > 1 and (" (+" .. (#sites.breach - 1) .. " more)") or ""))
    F.info(ctx, "sites - open ground: " .. S.describe(sites.field[1]) .. "; far point: " .. S.describe(sites.far[1]))
end

-- Everything a later single-station run needs to pick the base up again (plain data only).
function Base.persist(ctx)
    local b = ctx.ft.base
    local posts = {}
    for _, p in ipairs(ctx.base.posts or {}) do posts[#posts + 1] = { x = p.x, y = p.y, z = p.z or 0 } end
    return { id = b.id, name = b.name, rect = b.rect, def = b.def, info = b.info, floors = b.floors, entry = b.entry, yard = b.yard,
        posts = posts, dump = b.dump, stores = b.stores, rooms = b.rooms, crew = b.crew, guard = ctx.guard, control = b.control,
        layout = Base.plainLayout(ctx.ft.layout), sites = { breach = ctx.ft.sites.breach, field = ctx.ft.sites.field, far = ctx.ft.sites.far } }
end

-- Attach: the flat keys the scenario's steps use, and ctx.ft.base / layout / sites, from what was saved.
function Base.restore(ctx, saved, base)
    local B, R = J.BaseAreas, J.Residents
    ctx.base, ctx.who, ctx.rect, ctx.z = base, B.who(ctx.player), saved.rect, 0
    ctx.posts = {}
    for _, p in ipairs(base.posts or {}) do ctx.posts[#ctx.posts + 1] = { x = p.x, y = p.y, z = p.z or 0 } end
    ctx.rooms = {}
    for _, a in ipairs(B.quartersOf(base.id)) do if a.roomId ~= nil then ctx.rooms[#ctx.rooms + 1] = a end end
    ctx.crew, ctx.known = {}, {}
    local guardHere = false
    for _, r in ipairs(R.residents(base.id)) do
        ctx.crew[#ctx.crew + 1] = r.uid
        if r.uid == saved.guard then guardHere = true end
    end
    ctx.guard = guardHere and saved.guard or ctx.crew[1]
    ctx.ft.base = {}
    for k, v in pairs(saved) do ctx.ft.base[k] = v end
    ctx.ft.base.crew = ctx.crew
    ctx.ft.house = { info = saved.info, def = saved.def, floors = saved.floors, entry = saved.entry }
    ctx.ft.layout = Base.loadLayout(saved.layout)
    local s = type(saved.sites) == "table" and saved.sites or {}
    ctx.ft.sites.breach, ctx.ft.sites.field, ctx.ft.sites.far = s.breach or {}, s.field or {}, s.far or {}
end

-- A-Life's own random encounters and scout-led raids off for the run, each an undo entry that puts it back as it was
-- (final: the clean-up; the first original wins, so a resumed run's second preflight keeps it). Encounters:
-- EncounterDirector.configure{ enabled = false } (ALifeEncounterDirector.lua:87-99; its tick returns at once, :779).
-- Raids: RaidDirector.settings.enabled, which the hourly check reads (RaidDirector.allowed); its configure would also
-- replace the adapters it was started with. Four encounter parties spawned at your position during the 2026-09-28 paths
-- station, and an NPC from one fought the residents. A-Life's picked-over world too (its PickedOver_Enabled, read live):
-- no building near the test base turns looted mid-run. Returns { encounters, raids, pickedOver = switched off, ...Were =
-- was it on }.
function Base.alifeQuiet(ctx)
    local out = {}
    local al = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(al) == "table" then
        local entry = F.undo(ctx, { kind = "alifeSandbox", key = "PickedOver_Enabled", value = al.PickedOver_Enabled, final = true })
        al.PickedOver_Enabled = false
        out.pickedOver, out.pickedOverWere = true, entry.value ~= false
    end
    local director = ProjectALife and ProjectALife.EncounterDirector
    if director and type(director.configure) == "function" then
        local entry = F.undo(ctx, { kind = "encounters", enabled = director.enabled ~= false, final = true })
        local ok = pcall(director.configure, { enabled = false })
        out.encounters, out.encountersWere = ok and director.enabled == false, entry.enabled ~= false
    end
    local raids = ProjectALife and ProjectALife.RaidDirector
    if raids and type(raids.settings) == "table" then
        local entry = F.undo(ctx, { kind = "raids", enabled = raids.settings.enabled == true, final = true })
        raids.settings.enabled = false
        out.raids, out.raidsWere = true, entry.enabled == true
    end
    return out
end

-- ---------------------------------------------------------------- preflight
local function preflightSteps()
    local steps = {}
    steps[#steps + 1] = { id = "throwaway save", required = true, start = function()
        local ok, why = F.allowed()
        if not ok then return "FAIL", Base.why[why] or tostring(why) end
        return "PASS", "save '" .. J.ScenarioTest.saveName() .. "', single player"
    end }

    steps[#steps + 1] = { id = "game ready", required = true, start = function(ctx)
        local AL, missing, notes = ProjectALife or {}, {}, {}
        local function need(ok, what) if not ok then missing[#missing + 1] = what end end
        local ds, dl, ss, reg = AL.DebugService, AL.DecisionLoop, AL.SpawnService, AL.ActorRegistry
        need(ds and type(ds.spawnEncounter) == "function", "DebugService.spawnEncounter")
        need(dl and type(dl.setOrder) == "function", "DecisionLoop.setOrder")
        need(ss and type(ss.dehydrate) == "function", "SpawnService.dehydrate")
        need(reg and type(reg.read) == "function" and type(reg.update) == "function" and type(reg.remove) == "function", "ActorRegistry.read/update/remove")
        need(J.BaseAreas ~= nil, "our BaseAreas")
        need(J.Residents ~= nil and type(J.Residents.recruit) == "function", "our Residents (server part)")
        need(J.BaseAreaMenu ~= nil and type(J.BaseAreaMenu.buildingRect) == "function", "our BaseAreaMenu.buildingRect")
        need(J.BaseManager ~= nil and type(J.BaseManager.roomAt) == "function", "our BaseManager.roomAt")
        local x, y, z = W.playerPos(ctx.player)
        local okGrid = x ~= nil and J.call(W.metaGrid(), "getBuildingAt", math.floor(x), math.floor(y), z or 0)
        need(okGrid == true, "the map index (getMetaGrid():getBuildingAt)")
        if not (ds and type(ds.groupStatus) == "function") then notes[#notes + 1] = "no DebugService.groupStatus: spawns are matched by area" end
        if #missing > 0 then return "FAIL", "missing: " .. table.concat(missing, ", ") end
        return "PASS", "A-Life and our parts are all here" .. (#notes > 0 and ("; " .. table.concat(notes, "; ")) or "")
    end }

    for _, id in ipairs({ "hooks", "modules registered", "translations", "game clock", "store kinds", "zombie bite gap",
        "door markers: shut behind" }) do
        steps[#steps + 1] = F.selfTestStep(id)
    end

    -- Our path timings are applied (stock A-Life already has 800 / 1600 / 3, so compare with this world's options).
    steps[#steps + 1] = { id = "tuning values", needs = "tuning", start = function()
        local settings = ProjectALife and ProjectALife.BehaviorSettings
        local m = settings and type(settings.movement) == "table" and settings.movement or nil
        if m == nil then return "FAIL", "A-Life's movement settings aren't here" end
        if not (J.Tuning and J.Tuning.applied == true) then return "FAIL", "our path timings were never applied (Tuning.apply)" end
        local stall = tonumber(J.opt("Tuning_StallMs", 800)) or 800
        local want = { stallMs = stall, pathStartupGraceMs = math.max(tonumber(J.opt("Tuning_StartupGraceMs", 1600)) or 1600, stall),
            maximumConsecutiveStalls = tonumber(J.opt("Tuning_MaxStalls", 3)) or 3 }
        local wrong = {}
        for _, k in ipairs({ "stallMs", "pathStartupGraceMs", "maximumConsecutiveStalls" }) do
            if tonumber(m[k]) ~= want[k] then wrong[#wrong + 1] = k .. " " .. tostring(m[k]) .. " (options say " .. want[k] .. ")" end
        end
        if #wrong > 0 then return "FAIL", table.concat(wrong, ", ") end
        return "PASS", string.format("stall %d ms, startup grace %d ms, %d stalls, as the sandbox options say", want.stallMs, want.pathStartupGraceMs, want.maximumConsecutiveStalls)
    end }

    -- A crashed or quit run left things behind: put them back first (a single station keeps the test base, whether it
    -- attaches to it or doesn't need it: captives, world, mponly).
    steps[#steps + 1] = { id = "leftovers", start = function(ctx)
        local data = F.data()
        local keepBase = ctx.ft.attach or F.keepsBase(ctx.ft.plan)   -- (a run with the base station to do builds it afresh)
        local before = #data.undo
        local done, failed = F.runUndo(ctx.player, function(e) return not (keepBase and e.base) end)
        local bases = 0
        if not keepBase then
            for uid in pairs(data.npcs) do if W.record(uid) ~= nil then W.purge(uid) end data.npcs[uid] = nil end
            bases = F.removeTestBases(ctx.player)
            data.base = nil
        end
        if before == 0 and bases == 0 then return "PASS", "nothing left over from an earlier run" end
        local detail = done .. " change(s) from an earlier run undone, " .. bases .. " old test base(s) removed"
        if #failed > 0 then return "WARN", detail .. "; couldn't undo: " .. table.concat(failed, "; ") end
        return "PASS", detail
    end }

    steps[#steps + 1] = { id = "player setup", start = function(ctx)
        local p = ctx.player
        F.saveOrigin(ctx)
        local _, god = J.call(p, "isGodMod")
        local _, ghost = J.call(p, "isGhostMode")
        F.undo(ctx, { kind = "godMode", god = god == true, ghost = ghost == true, final = true })
        F.playerMode(p, "visible")
        local _, godNow = J.call(p, "isGodMod")
        local speed = F.getSpeed()
        if speed ~= nil then F.undo(ctx, { kind = "speed", value = speed, final = true }) end
        local speedOk = F.setSpeed(1)
        local tod, timeNote = J.timeOfDay(), ""
        if tod ~= nil and (tod < 8 or tod > 16) and type(getGameTime) == "function" then
            F.undo(ctx, { kind = "time", hours = tod, final = true })
            local okG, gt = pcall(getGameTime)
            J.call(okG and gt or nil, "setTimeOfDay", 9)
            timeNote = string.format(", clock moved from %.1f h to 9 h (daylight)", tod)
        end
        F.minuteMs = W.minuteMs()
        ctx.ft.minuteMs = F.minuteMs
        local o = ctx.ft.origin
        local detail = "god mode on, game speed normal" .. timeNote .. (o and string.format(", start point %d,%d,%d saved", o.x, o.y, o.z or 0) or "")
        local problems = {}
        if godNow ~= true then problems[#problems + 1] = "god mode didn't read back as on" end
        if not speedOk then problems[#problems + 1] = "couldn't set the game speed" end
        if #problems > 0 then return "WARN", detail .. "; " .. table.concat(problems, ", ") end
        return "PASS", detail
    end }

    steps[#steps + 1] = { id = "quiet world", start = function(ctx)
        local vars = SandboxVars and SandboxVars.ALifeJimmy
        if type(vars) ~= "table" then return "SKIP", "no sandbox options here" end
        local set = {}
        for _, q in ipairs(Base.quiet) do
            F.undo(ctx, { kind = "sandbox", key = q[1], value = vars[q[1]], final = true })
            vars[q[1]] = q[2]
            set[#set + 1] = q[1] .. "=" .. tostring(q[2])
        end
        local off = Base.alifeQuiet(ctx)
        local al, warn = SandboxVars.ALife, {}
        if off.encounters then set[#set + 1] = "A-Life's own encounters off (were " .. (off.encountersWere and "on" or "off") .. ")"
        elseif type(al) == "table" and al.Encounters_Enabled == true then warn[#warn + 1] = "A-Life's own encounters" end
        if off.pickedOver then set[#set + 1] = "A-Life's picked-over world off (was " .. (off.pickedOverWere and "on" or "off") .. ")" end
        if off.raids then set[#set + 1] = "A-Life's raids off (were " .. (off.raidsWere and "on" or "off") .. ")"
        elseif type(al) == "table" and al.Raid_Enabled == true then warn[#warn + 1] = "A-Life's raids" end
        local detail = "for the run: " .. table.concat(set, ", ")
        if #warn > 0 then return "WARN", detail .. "; " .. table.concat(warn, " and ") .. " are on in this world and couldn't be switched off here: strangers may join in (make the test world with them off)" end
        return "PASS", detail
    end }

    steps[#steps + 1] = { id = "debug mode", start = function()
        if type(isDebugEnabled) == "function" and select(2, pcall(isDebugEnabled)) == true then
            return "WARN", "the game runs in -debug: make sure the Cheats 'unlock doors' option is off, or the locked-door tests mean nothing"
        end
        return "PASS", "not in -debug"
    end }

    steps[#steps + 1] = { id = "zombies can spawn", start = function(ctx)
        local x, y = W.playerPos(ctx.player)
        if x == nil then return "SKIP", "no position" end
        local spot = W.outdoorTileNear(x + 15, y, 10, { allowBase = true }) or { x = math.floor(x) + 15, y = math.floor(y) }
        local list = W.zombies(spot.x, spot.y, 0, 1)
        for _, z in ipairs(list) do J.call(z, "removeFromWorld") J.call(z, "removeFromSquare") end
        if #list >= 1 then return "PASS", "a test zombie came and went" end
        ctx.ft.noZombies = true
        return "WARN", "no zombie could be made (sandbox Zombies set to None?): the zombie steps will skip"
    end }

    -- Real seconds a game minute takes here, measured (the day-length setting can be off): times the waits on game-time work.
    steps[#steps + 1] = { id = "clock speed", timeoutMs = 16000,
        start = function(ctx) ctx.ft.clock = { h = J.worldHours() } end,
        check = function(ctx, elapsed)
            if elapsed < 10000 then return nil end
            local byDay = W.minuteMs()
            local dh = J.worldHours() - ctx.ft.clock.h
            if dh <= 0 then
                F.minuteMs, ctx.ft.minuteMs = byDay, byDay
                return "WARN", string.format("the clock didn't move in 10 s: using the day length (a game minute = %.1f s)", byDay / 1000)
            end
            local ms = math.max(100, math.min(60000, elapsed / (dh * 60)))
            F.minuteMs, ctx.ft.minuteMs = ms, ms
            return "PASS", string.format("a game minute takes %.1f s here (the day length says %.1f s)", ms / 1000, byDay / 1000)
        end,
        onTimeout = function() return "never measured" end }

    steps[#steps + 1] = { id = "choose sites", required = true, start = function(ctx)
        local S, sites = F.Sites, ctx.ft.sites
        local info
        if ctx.ft.attach then
            local saved = F.savedBase()
            info = saved and saved.info
            if info == nil then return "FAIL", "the kept test base has no record of its house: run the base station again" end
            F.info(ctx, "sites - base: the kept test base " .. S.describe({ x = saved.entry.x, y = saved.entry.y, info = info, town = "kept" }))
        else
            local list = S.findBase(ctx, F.baseName)
            if #list == 0 then
                local needed = false
                for _, id in ipairs(ctx.ft.plan and ctx.ft.plan.ids or {}) do if id == "base" then needed = true end end
                local why = "no house will do for the base: stand inside a two-storey house with a bedroom and start it again"
                if needed then return "FAIL", why end
                return "WARN", why .. " (no station in this run needs it)"
            end
            sites.bases, sites.base, info = list, list[1], list[1].info
            F.info(ctx, "sites - base: " .. S.describe(list[1]) .. (#list > 1 and (" (+" .. (#list - 1) .. " more to try)") or ""))
        end
        Base.chooseAround(ctx, info)
        local detail = string.format("%d breach house(s), %d open ground point(s), %d far point(s)", #sites.breach, #sites.field, #sites.far)
        local h = sites.field[1] and sites.field[1].hostile
        if h then return "WARN", detail .. string.format("; every open ground point has something hostile to you within %d tiles (the nearest: %s, %.0f tiles): fights there can pull residents in",
            S.field.hostileClear, tostring(h.name), h.dist) end
        return "PASS", detail
    end }
    return steps
end

F.station{ id = "preflight", kind = "first", nameKey = "IGUI_ALJ_FullTest_Station_Preflight", order = 0, part = 1, minutes = 1,
    build = function() return preflightSteps() end }

-- ---------------------------------------------------------------- the base station
local function travelToHouse(ctx)
    local list = ctx.ft.sites.bases or {}
    if #list == 0 then return nil, "no base house chosen" end
    local index = 1
    local function target(i)
        local site = list[i]
        if site == nil then return nil end
        return { x = site.x, y = site.y, z = 0, label = tostring(site.town) .. " " .. site.x .. "," .. site.y, need = site.need, site = site,
            validate = function(c, t)
                local _, sq = J.call(c.player, "getCurrentSquare")
                local _, building = J.call(sq, "getBuilding")
                local _, def = J.call(building, "getDef")
                if def == nil then return false, "you aren't inside a building there" end
                if W.defId(def) ~= t.site.info.id then return false, "a different building than the map said" end
                return true
            end,
            next = function(c)
                index = index + 1
                c.ft.sites.base = list[index]
                return target(index)
            end }
    end
    ctx.ft.sites.base = list[1]
    return target(1)
end

local function baseSteps()
    local steps = {}
    steps[#steps + 1] = F.travel{ id = "travel", sectionRequired = true, to = travelToHouse }

    steps[#steps + 1] = { id = "building", sectionRequired = true, start = function(ctx)
        local site = ctx.ft.sites.base
        local _, sq = J.call(ctx.player, "getCurrentSquare")
        local rect = J.BaseAreaMenu.buildingRect(sq)
        if rect == nil or site == nil then return "FAIL", "not standing in the chosen house after the teleport" end
        local i = site.info
        if math.abs(rect.x1 - i.x1) > 1 or math.abs(rect.y1 - i.y1) > 1 or math.abs(rect.x2 - (i.x2 + 1)) > 1 or math.abs(rect.y2 - (i.y2 + 1)) > 1 then
            return "FAIL", string.format("the building here (%d,%d-%d,%d) isn't the one chosen (%d,%d-%d,%d)", rect.x1, rect.y1, rect.x2, rect.y2, i.x1, i.y1, i.x2, i.y2)
        end
        ctx.rect, ctx.z = rect, 0
        ctx.ft.house = { info = i, def = { x1 = i.x1, y1 = i.y1, x2 = i.x2, y2 = i.y2 }, floors = { min = math.max(0, i.minLevel or 0), max = math.max(0, i.maxLevel or 0) },
            entry = { x = site.x, y = site.y, z = 0 } }
        return "PASS", string.format("%s: %d,%d-%d,%d, %d floor(s), %d rooms", tostring(site.town), i.x1, i.y1, i.x2, i.y2, (i.maxLevel or 0) + 1, #(i.rooms or {}))
    end }

    steps[#steps + 1] = { id = "layout survey", timeoutMs = 20000,
        start = function(ctx) ctx.ft.layout = Base.newLayout() ctx.ft.scans.layout = nil end,
        check = function(ctx)
            local h = ctx.ft.house
            local floors = {}
            for z = h.floors.min, h.floors.max do floors[#floors + 1] = z end
            local rect = { x1 = h.def.x1, y1 = h.def.y1, x2 = h.def.x2 + 1, y2 = h.def.y2 + 1 }   -- one past: south / east wall openings
            local L = ctx.ft.layout
            if not W.scan(ctx, "layout", rect, floors, W.scanPerTick, function(x, y, z, sq) Base.surveySquare(L, x, y, z, sq) end) then return nil end
            Base.finishLayout(L)
            local ext = 0
            for _, d in ipairs(L.doors) do if d.exterior then ext = ext + 1 end end
            local detail = string.format("%d rooms, %d containers, %d doors (%d outside), %d windows, %d closet(s), %d blocked tile(s), floors with room to stand: %s",
                #L.roomOrder, #L.containers, #L.doors, ext, #L.windows, #L.closets, #L.blocked, table.concat(L.floors, ","))
            local upstairs = false
            for _, z in ipairs(L.floors) do if z >= 1 then upstairs = true end end
            if not upstairs then return "WARN", detail .. " - no upstairs rooms: the stairs tests will skip" end
            return "PASS", detail
        end,
        onTimeout = function() return "the survey didn't finish in 20 s" end }

    steps[#steps + 1] = { id = "base", sectionRequired = true, start = function(ctx)
        local B = J.BaseAreas
        local who = B.who(ctx.player)
        local r, g = ctx.rect, F.Sites.grounds
        local base, why = B.createBase({ name = F.baseName, x1 = r.x1 - g, y1 = r.y1 - g, x2 = r.x2 + g, y2 = r.y2 + g }, who)
        if base == nil then return "FAIL", "couldn't make the base: " .. tostring(why) end
        ctx.base, ctx.who = base, who
        F.undo(ctx, { kind = "base", id = base.id, base = true })
        local main, whyM = B.addArea(base.id, { role = "main", x1 = r.x1, y1 = r.y1, x2 = r.x2, y2 = r.y2 }, who)
        local L = ctx.ft.layout
        local posts = Base.pickTiles(L, 0, 2, 4)
        for _, z in ipairs(L.floors) do
            if z >= 1 then local up = Base.pickTiles(L, z, 1, 0) if up[1] then posts[#posts + 1] = up[1] end break end
        end
        for _, t in ipairs(posts) do B.addPost(base.id, t.x, t.y, t.z, who) end
        ctx.posts = {}
        for _, p in ipairs(base.posts) do ctx.posts[#ctx.posts + 1] = { x = p.x, y = p.y, z = p.z or 0 } end
        B.setDump(base.id, r.x1 - 5, r.y1 - 5, 0, who)
        local h = ctx.ft.house
        ctx.ft.base = { id = base.id, name = base.name, rect = r, def = h.def, info = h.info, floors = h.floors, entry = h.entry,
            dump = base.dump, stores = {}, rooms = {}, crew = {} }
        local list = {}
        for n, p in ipairs(ctx.posts) do list[#list + 1] = string.format("P%d %d,%d,%d", n, p.x, p.y, p.z) end
        local detail = string.format("%s: grounds %d,%d-%d,%d, building marked Main%s; posts %s; body dump %d,%d", base.id, r.x1 - g, r.y1 - g, r.x2 + g, r.y2 + g,
            main and "" or (" (failed: " .. tostring(whyM) .. ")"), #list > 0 and table.concat(list, ", ") or "none", r.x1 - 5, r.y1 - 5)
        if main == nil or #ctx.posts < 2 then return "WARN", detail end
        return "PASS", detail
    end }

    -- Each refusal answers as it should (and anything wrongly allowed is taken back at once).
    steps[#steps + 1] = { id = "base refusals", needs = "base_areas", start = function(ctx)
        local B, base, who, r, g = J.BaseAreas, ctx.base, ctx.who, ctx.rect, F.Sites.grounds
        local _, cy = F.Sites.centre(r)
        local wrong, fine = {}, {}
        local b2, why = B.createBase({ name = F.baseName, x1 = r.x1, y1 = r.y1, x2 = r.x1 + 3, y2 = r.y1 + 3 }, who)
        if b2 ~= nil then B.remove(b2.id, who) wrong[#wrong + 1] = "a second base on top of this one was allowed"
        elseif string.sub(tostring(why), 1, 8) ~= "overlaps" then wrong[#wrong + 1] = "overlap refused as " .. tostring(why)
        else fine[#fine + 1] = "overlaps" end
        local yard = Base.yardSpot(ctx, 2)
        if yard == nil or W.containerAt(yard.x, yard.y, 0) ~= nil then
            fine[#fine + 1] = "(no empty yard tile for the store check)"
        else
            local ok, whyS = B.setStore(base.id, yard.x, yard.y, 0, "tools", true, who)
            if ok then B.setStore(base.id, yard.x, yard.y, 0, "all", false, who) wrong[#wrong + 1] = "a store on an empty tile was allowed"
            elseif whyS ~= "no_container" then wrong[#wrong + 1] = "an empty tile as a store refused as " .. tostring(whyS)
            else fine[#fine + 1] = "no_container" end
        end
        local px = r.x2 + g + 5
        local post, whyP = B.addPost(base.id, px, cy, 0, who)
        if post ~= nil then B.removePost(base.id, px, cy, who, 0) wrong[#wrong + 1] = "a post outside the grounds was allowed"
        elseif whyP ~= "outside_base" then wrong[#wrong + 1] = "a post outside refused as " .. tostring(whyP)
        else fine[#fine + 1] = "outside_base" end
        local old = base.dump
        local okD, whyD = B.setDump(base.id, r.x2 + g + 35, cy, 0, who)
        if okD then base.dump = old wrong[#wrong + 1] = "a body dump 35 tiles out was allowed"
        elseif whyD ~= "too_far" then wrong[#wrong + 1] = "a far body dump refused as " .. tostring(whyD)
        else fine[#fine + 1] = "too_far" end
        if #wrong > 0 then return "FAIL", table.concat(wrong, "; ") end
        return "PASS", "refused as they should be: " .. table.concat(fine, ", ")
    end }

    steps[#steps + 1] = { id = "quarters rooms", sectionRequired = true, start = function(ctx)
        local B = J.BaseAreas
        local rooms = Base.bedRooms(ctx.ft.layout)
        ctx.rooms = {}
        local names = {}
        for n = 1, math.min(2, #rooms) do
            local room = rooms[n]
            local area, why = B.addArea(ctx.base.id, { role = "quarters", x1 = room.x1, y1 = room.y1, x2 = room.x2, y2 = room.y2,
                roomId = room.id, roomName = room.name, z = room.z }, ctx.who)
            if area == nil then return "FAIL", "couldn't mark room " .. tostring(room.name) .. ": " .. tostring(why) end
            ctx.rooms[#ctx.rooms + 1] = area
            ctx.ft.base.rooms[#ctx.ft.base.rooms + 1] = { areaId = area.id, roomId = room.id, z = room.z, name = room.name, beds = room.beds }
            names[#names + 1] = string.format("%s (floor %d, %.0f beds)", room.name, room.z + 1, room.beds)
        end
        if #ctx.rooms == 0 then
            local r = ctx.rect
            B.addArea(ctx.base.id, { role = "quarters", x1 = r.x1, y1 = r.y1, x2 = r.x2, y2 = r.y2 }, ctx.who)
            return "WARN", "no room with a bed on any floor: the whole building is the quarters instead"
        end
        return "PASS", #ctx.rooms .. " room(s) as quarters: " .. table.concat(names, ", ")
    end }

    -- 0.4.1: a quarters room upstairs counts only on its own floor (right-click > Quarters: just this room).
    steps[#steps + 1] = { id = "room area floors", needs = "base_areas", start = function(ctx)
        local B = J.BaseAreas
        local okCell, cell = pcall(getCell)
        for _, area in ipairs(ctx.rooms or {}) do
            local z = math.floor(tonumber(area.z) or 0)
            local room = ctx.ft.layout.rooms[area.roomId]
            local t = room and (room.open or room.first)
            if z >= 1 and t ~= nil then
                local here = B.tileIn(area, okCell and cell or nil, t.x, t.y, z) ~= nil
                local below = B.tileIn(area, okCell and cell or nil, t.x, t.y, z - 1) ~= nil
                if here and not below then return "PASS", string.format("%s on floor %d counts on its own floor only", tostring(area.roomName), z + 1) end
                return "FAIL", string.format("%s on floor %d: its own floor %s, the floor below %s", tostring(area.roomName), z + 1,
                    here and "counts" or "doesn't count", below and "counts too" or "doesn't")
            end
        end
        return "SKIP", "every quarters room is on the ground floor"
    end }

    steps[#steps + 1] = { id = "stores", needs = "residents", start = function(ctx)
        local B, L = J.BaseAreas, ctx.ft.layout
        local quarters, inQ = {}, 0
        for _, area in ipairs(ctx.rooms or {}) do quarters[area.roomId] = true end
        for _, c in ipairs(L.containers) do if quarters[c.roomId] then inQ = inQ + 1 end end
        local used = {}
        local function pick(fn)
            for _, c in ipairs(L.containers) do
                if not used[key(c.x, c.y, c.z)] and fn(c) then used[key(c.x, c.y, c.z)] = true return c end
            end
            return nil
        end
        local function out(c) return not quarters[c.roomId] end
        local function ground(c) return out(c) and c.z == 0 end
        local picks = {}
        picks.food = pick(function(c) return out(c) and c.room == "kitchen" and c.type == "fridge" end) or pick(function(c) return out(c) and c.room == "kitchen" end) or pick(ground)
        picks.medical = pick(function(c) return out(c) and c.room == "bathroom" end) or pick(out)
        picks.weapons = pick(ground) or pick(out)
        picks.ammo = pick(ground) or pick(out)
        picks.materials = pick(ground) or pick(out)
        -- tools inside the quarters (F1: a store there is the base's), when that leaves a container for the quarters check
        if inQ >= 2 then picks.tools = pick(function(c) return quarters[c.roomId] end) end
        if picks.tools == nil then picks.tools = pick(out) end
        local stores, missing, parts = {}, {}, {}
        for _, kind in ipairs({ "food", "medical", "weapons", "ammo", "materials", "tools" }) do
            local c = picks[kind]
            if c == nil then missing[#missing + 1] = kind .. " (no container left)"
            else
                local ok, why = B.setStore(ctx.base.id, c.x, c.y, c.z, kind, true, ctx.who)
                if ok then
                    stores[kind] = { x = c.x, y = c.y, z = c.z, type = c.type, room = c.room, quarters = quarters[c.roomId] == true }
                    parts[#parts + 1] = string.format("%s %d,%d,%d (%s, %s)", kind, c.x, c.y, c.z, tostring(c.type), tostring(c.room))
                else missing[#missing + 1] = kind .. " (" .. tostring(why) .. ")" end
            end
        end
        ctx.ft.base.stores = stores
        local detail = table.concat(parts, "; ")
        if #missing > 0 then return "WARN", detail .. (#parts > 0 and "; " or "") .. "not set: " .. table.concat(missing, ", ") end
        return "PASS", detail
    end }

    -- A container in the quarters that isn't a store, filled with known things (checked at the end of the station).
    steps[#steps + 1] = { id = "quarters control", needs = "residents", start = function(ctx)
        local L, stores = ctx.ft.layout, ctx.ft.base.stores or {}
        local quarters, storeTiles = {}, {}
        for _, area in ipairs(ctx.rooms or {}) do quarters[area.roomId] = true end
        for _, st in pairs(stores) do storeTiles[key(st.x, st.y, st.z)] = true end
        local chosen
        for _, c in ipairs(L.containers) do if quarters[c.roomId] and not storeTiles[key(c.x, c.y, c.z)] then chosen = c break end end
        if chosen == nil then return "SKIP", "no container in the quarters that isn't a store" end
        local box = W.containerAt(chosen.x, chosen.y, chosen.z, chosen.type)
        if box == nil then return "SKIP", "the quarters' container isn't loaded" end
        W.clear(box)
        local beans, bandage, plank = W.add(box, "Base.TinnedBeans", 2), W.add(box, "Base.Bandage", 1), W.add(box, "Base.Plank", 1)
        if beans < 2 or bandage < 1 or plank < 1 then return "SKIP", "couldn't fill the test container (item types missing?)" end
        local c = { x = chosen.x, y = chosen.y, z = chosen.z, type = chosen.type, room = chosen.room,
            beans = W.count(box, "Base.TinnedBeans"), bandage = W.count(box, "Base.Bandage"), plank = W.count(box, "Base.Plank") }
        local t = stores.tools
        if t and t.quarters then
            local tbox = W.containerAt(t.x, t.y, t.z, t.type)
            if tbox and W.add(tbox, "Base.TinnedBeans", 1) == 1 then c.tools = t c.toolsBeans = W.count(tbox, "Base.TinnedBeans") end
        end
        ctx.ft.base.control = c
        return "PASS", string.format("%s %d,%d,%d (%s) holds 2 beans, a bandage and a plank%s", tostring(c.type), c.x, c.y, c.z, tostring(c.room),
            c.tools and "; the Tools store in the quarters holds beans too" or "")
    end }

    steps[#steps + 1] = { id = "crew arrives", sectionRequired = true, timeoutMs = 90000,
        start = function(ctx)
            local spot = Base.crewSpot(ctx)
            if spot == nil then return "FAIL", "no open ground round the base to spawn the crew on" end
            ctx.ft.s.base = { crewSpot = spot, tries = 1 }
            local ok, why = W.spawn(ctx, "crew", Base.crewArgs(spot))
            if not ok then return "FAIL", why end
        end,
        check = function(ctx, elapsed)
            local s = ctx.ft.s.base
            if s.crew == nil then
                local uids, why = W.spawned(ctx, "crew", Base.crewSize, { base = true })
                if uids == nil then if why then return "FAIL", why end return nil end
                local hostile = Base.hostileTo(ctx, uids)
                if #hostile > 0 then
                    for _, uid in ipairs(uids) do W.purge(uid) end
                    if s.tries >= 2 then return "FAIL", "the crew came hostile to you twice (their faction's standing): " .. table.concat(hostile, ", ") end
                    s.tries = s.tries + 1
                    local ok, why2 = W.spawn(ctx, "crew", Base.crewArgs(s.crewSpot))
                    if not ok then return "FAIL", why2 end
                    return nil
                end
                s.crew = uids
                ctx.crew, ctx.known = uids, ctx.ft.req.crew.known
                ctx.ft.base.crew = uids
            end
            local shells = 0
            for _, uid in ipairs(s.crew) do if W.shell(uid) ~= nil then shells = shells + 1 end end
            if shells >= #s.crew or (shells >= 1 and elapsed > 40000) then
                return "PASS", string.format("%d arrived at %d,%d (%s), %d on screen", #s.crew, s.crewSpot.x, s.crewSpot.y, Base.names(s.crew), shells)
            end
            return nil
        end,
        onTimeout = function(ctx)
            local s = ctx.ft.s.base or {}
            return "no crew within 90 s (" .. #(s.crew or {}) .. " seen; see [ALIFE-SPAWN] lines in console.txt)"
        end }

    steps[#steps + 1] = { id = "track crew", start = function(ctx)
        local data = F.data()
        data.base = Base.persist(ctx)   -- saved early: a crash from here on still knows its crew
        return "PASS", #ctx.crew .. " crew tracked for cleanup: " .. table.concat(ctx.crew, ", ")
    end }

    steps[#steps + 1] = { id = "beds", needs = "residents", start = function(ctx)
        local R = J.Residents
        local okB, beds = pcall(R.beds, ctx.base)
        local cap = R.capacity(ctx.base) or 0
        local want = #(ctx.crew or {})
        local detail = tostring(okB and beds or "?") .. " beds counted, room for " .. cap
        if cap < want then
            F.undo(ctx, { kind = "bedsOverride", baseId = ctx.base.id, value = ctx.base.bedsOverride, base = true })
            R.setBedsOverride(ctx.player, ctx.base.id, want)
            return "WARN", detail .. ": set to " .. want .. " by hand so the crew fits"
        end
        return "PASS", detail
    end }

    steps[#steps + 1] = F.scenarioStep("recruit", { required = false, sectionRequired = true })

    steps[#steps + 1] = { id = "all moved in", needs = "residents", timeoutMs = 30000, timeoutStatus = "WARN",
        check = function(ctx)
            local n = #F.residents(ctx)
            if n >= #ctx.crew then return "PASS", n .. " of " .. #ctx.crew .. " live at the base" end
        end,
        onTimeout = function(ctx) return #F.residents(ctx) .. " of " .. #ctx.crew .. " moved in within 30 s" end }

    -- Joined: in the owner's faction with the faction they had noted (A.adopt), or already in it when they moved in (their
    -- recruit note, fromFaction: A-Life's spawn picked copies of old residents' profiles, which the adoption never takes
    -- from anyone - the fifth Full test waited for a note that never comes, then listed all four "in" the faction).
    local function joined(r, want)
        local res = J.Residents.residentOf(r)
        if r.factionId ~= want or res == nil then return nil end
        if res.originalFaction ~= nil then return "joined" end
        if res.fromFaction == want then return "already" end
        return nil
    end
    steps[#steps + 1] = { id = "faction adopted", needs = "residents", timeoutMs = 10000, timeoutStatus = "WARN",
        check = function(ctx)
            local R = J.Residents
            local A = R.adoption
            if A == nil then return "SKIP", "adoption isn't loaded" end
            local want = A.factionOf(ctx.base)
            local list = F.residents(ctx)
            if #list == 0 then return nil end
            local already = {}
            for _, r in ipairs(list) do
                local how = joined(r, want)
                if how == nil then return nil end
                if how == "already" then already[#already + 1] = T.nameOf(r) end
            end
            if #already > 0 then
                return "WARN", #already .. " of " .. #list .. " were in " .. tostring(want) .. " before they moved in (A-Life's spawn picked "
                    .. "old residents' profile copies), so the adoption wasn't tried on them: " .. table.concat(already, ", ")
            end
            return "PASS", #list .. " joined " .. tostring(want) .. " (single player also writes it to alife_custom_factions.ini)"
        end,
        onTimeout = function(ctx)
            local R = J.Residents
            local want = R.adoption and R.adoption.factionOf(ctx.base)
            local parts = {}
            for _, r in ipairs(F.residents(ctx)) do
                local how = joined(r, want)
                parts[#parts + 1] = T.nameOf(r) .. ": " .. tostring(r.factionId) .. (how and "" or (r.factionId == want
                    and " (their faction from before isn't noted)" or " (not joined)"))
            end
            return "not all joined " .. tostring(want) .. " after 10 s: " .. table.concat(parts, ", ")
        end }

    steps[#steps + 1] = F.scenarioStep("room placement")
    steps[#steps + 1] = F.scenarioStep("guard post")
    steps[#steps + 1] = F.scenarioStep("routine")
    steps[#steps + 1] = F.scenarioStep("residents friendly", { always = false })
    steps[#steps + 1] = F.scenarioStep("news", { id = "news: joined" })
    steps[#steps + 1] = F.scenarioStep("highlight")

    -- 0.4.1: the quarters' own containers aren't the crew's (off by default). Stand in the yard (nobody in the quarters).
    steps[#steps + 1] = { id = "quarters left alone", needs = "residents", start = function(ctx)
        local c = ctx.ft.base.control
        if c == nil then return "SKIP", "no test container in the quarters" end
        if J.opt("Residents_QuartersIntake", false) == true then return "SKIP", "Residents_QuartersIntake is on in this world" end
        local spot = Base.yardSpot(ctx, Base.yardGap)
        if spot then W.teleport(ctx.player, spot.x, spot.y, 0) ctx.ft.base.yard = spot end
        local stores = J.Residents.stores
        pcall(stores.tick, J.worldHours())
        pcall(stores.tick, J.worldHours())
        local now = Base.controlCounts(ctx)
        if now.beans == c.beans and now.bandage == c.bandage and now.plank == c.plank then
            return "PASS", "after two store ticks the quarters' container still has its 2 beans, bandage and plank" .. (spot and "" or " (no yard tile: you may be too close)")
        end
        return "FAIL", string.format("the quarters' container went from %d beans, %d bandage, %d plank to %d, %d, %d (Residents_QuartersIntake is off)",
            c.beans, c.bandage, c.plank, now.beans, now.bandage, now.plank)
    end }

    -- With the option on, the old way: food and medicine taken in, materials and any store left alone (F1).
    steps[#steps + 1] = { id = "quarters intake", needs = "residents", start = function(ctx)
        local c = ctx.ft.base.control
        local vars = SandboxVars and SandboxVars.ALifeJimmy
        if c == nil then return "SKIP", "no test container in the quarters" end
        if type(vars) ~= "table" then return "SKIP", "no sandbox options here" end
        F.undo(ctx, { kind = "sandbox", key = "Residents_QuartersIntake", value = vars.Residents_QuartersIntake })
        local old = vars.Residents_QuartersIntake
        vars.Residents_QuartersIntake = true
        local ok, err = pcall(J.Residents.stores.tick, J.worldHours())
        vars.Residents_QuartersIntake = old
        if not ok then return "FAIL", "the store tick failed: " .. tostring(err) end
        local now = Base.controlCounts(ctx)
        local problems = {}
        if now.beans > 0 or now.bandage > 0 then problems[#problems + 1] = string.format("left %d beans and %d bandage (should be taken in)", now.beans, now.bandage) end
        if now.plank < c.plank then problems[#problems + 1] = "took the plank (materials are never taken in)" end
        if c.tools and (now.toolsBeans or 0) < c.toolsBeans then problems[#problems + 1] = "took the beans from the Tools store inside the quarters (stores are the base's)" end
        if #problems > 0 then
            return "FAIL", table.concat(problems, "; ") .. (ctx.ft.base.yard and "" or " (no yard tile was found: you may have been too close to the quarters)")
        end
        return "PASS", "beans and bandage taken in, the plank left" .. (c.tools and ", and the Tools store in the quarters untouched" or "")
    end }

    steps[#steps + 1] = { id = "base saved", start = function(ctx)
        Base.chooseAround(ctx, ctx.ft.base.info)
        local data = F.data()
        data.base = Base.persist(ctx)
        F.stationDone(ctx, "base")
        local n = 0
        for _ in pairs(ctx.ft.base.stores or {}) do n = n + 1 end
        return "PASS", string.format("%d residents, %d posts, %d stores, %d quarters room(s) saved for the other stations", #F.residents(ctx),
            #(ctx.posts or {}), n, #(ctx.rooms or {}))
    end }
    return steps
end

F.station{ id = "base", nameKey = "IGUI_ALJ_FullTest_Station_Base", order = 10, part = 1, minutes = 7, build = function() return baseSteps() end }

-- ---------------------------------------------------------------- the crew topped up (stations with residents = true)
-- The player's ask after the 2026-09-28 run ("Just one resident left now... Maybe we should respawn some if they die?"):
-- at the start of a station that uses the residents, when fewer than Base.crewSize of the base's people are alive
-- (residents, and anyone out on a mission), replacements come the base station's way: spawned 20 tiles past the grounds,
-- recruited, moved in, tracked with the base like the first crew. Deaths are never hidden: the line WARNs, naming each
-- death since the last check, where and how (FullTest.lua's death log), and anyone of the crew gone unseen (their record
-- dead, gone, or no longer a resident; the News' "died" line gives the how); the summary lists them all again.
Base.topUpMs = 150000   -- the spawn (A-Life's queue: up to 45 s), recruiting and moving in (30 s), with room to spare

local function inList(list, v)
    for _, x in ipairs(type(list) == "table" and list or {}) do if x == v then return true end end
    return false
end

-- The base's people now: residents, and those away on a mission (their records are gone while they're out). Set, count.
function Base.present(ctx)
    local set, n = {}, 0
    local function add(uid) if uid ~= nil and not set[uid] then set[uid], n = true, n + 1 end end
    for _, r in ipairs(F.residents(ctx)) do add(r.uid) end
    local M = J.Residents and J.Residents.missions
    if M and type(M.ofBase) == "function" and ctx.base then
        local ok, list = pcall(M.ofBase, ctx.base.id)
        for _, m in ipairs(ok and type(list) == "table" and list or {}) do
            for _, snap in ipairs(type(m.snapshots) == "table" and m.snapshots or {}) do add(snap.uid) end
        end
    end
    return set, n
end

-- The News' "died" line for someone (its how, as the News words it), or nil.
function Base.newsHow(ctx, name)
    local N = J.Residents and J.Residents.news
    if N == nil or type(N.recent) ~= "function" or ctx.base == nil then return nil end
    local ok, items = pcall(N.recent, { ctx.base }, 40)
    for _, item in ipairs(ok and type(items) == "table" and items or {}) do
        if item.k == "IGUI_ALJ_News_Died" and type(item.a) == "table" and item.a[1] == name then
            local how = J.shown(item.a[2]) or ""   -- a cause key, or a keyed text (a player kill)
            return how ~= "" and how or "no cause given"
        end
    end
    return nil
end

-- The deaths not named yet, then anyone of the crew gone unseen since the last check: texts, each named once a run.
function Base.deathNews(ctx)
    local log = F.deathLog(ctx)
    F.resolveDeaths(ctx, J.nowMs(), true)
    local out, seen = {}, {}
    for _, d in ipairs(log.list) do
        seen[d.uid] = true
        if not d.named then d.named = true out[#out + 1] = F.deathText(d) end
    end
    local present = Base.present(ctx)
    log.gone, log.names = log.gone or {}, log.names or {}
    for _, r in ipairs(F.residents(ctx)) do log.names[r.uid] = T.nameOf(r) end   -- (a record that goes takes its name with it)
    local since = log.checkedAt or "base"
    for _, uid in ipairs(ctx.ft.base and ctx.ft.base.crew or {}) do
        if not present[uid] and not seen[uid] and not log.gone[uid] then
            log.gone[uid] = true
            local record = W.record(uid)
            local name = record and T.nameOf(record) or log.names[uid] or tostring(uid)
            local how = Base.newsHow(ctx, name)
            local text
            if record ~= nil and record.lifecycle == "dead" then
                text = string.format("%s died unseen since %s (%s)", name, since, how and ("News: " .. how) or "unknown")
            elseif record == nil then
                text = string.format("%s is gone since %s (no record%s)", name, since, how and ("; News: died, " .. how) or "")
            else
                text = string.format("%s is no longer one of the base's since %s (%s)", name, since, tostring(record.lifecycle))
            end
            out[#out + 1] = text
            log.missing[#log.missing + 1] = text
        end
    end
    log.checkedAt = tostring(ctx.ft.station or "?")
    return out
end

function Base.topUpText(ctx, tail)
    local t = ctx.ft.s.topUp or {}
    local named = t.named or {}
    return (#named > 0 and (table.concat(named, "; ") .. "; ") or "") .. string.format("%d of %d were alive; ", t.have or 0, Base.crewSize) .. tail
end

-- The replacements join the crew (the clean-up and a later station's attach know them); a dead guard's post 1 goes to
-- someone alive.
function Base.adopt(ctx, uids)
    local R = J.Residents
    local crew = type(ctx.ft.base.crew) == "table" and ctx.ft.base.crew or {}
    ctx.ft.base.crew, ctx.crew = crew, crew
    for _, uid in ipairs(uids) do if not inList(crew, uid) then crew[#crew + 1] = uid end end
    local list = F.residents(ctx)
    local guardHere = false
    for _, r in ipairs(list) do if r.uid == ctx.guard then guardHere = true end end
    if not guardHere and list[1] and #(ctx.posts or {}) >= 1 and R and R.manage and type(R.manage.pin) == "function" then
        ctx.guard = list[1].uid
        pcall(R.manage.pin, ctx.player, ctx.guard, 1)
    end
    pcall(function() F.data().base = Base.persist(ctx) end)
end

function Base.topUpStart(ctx)
    if ctx.base == nil or ctx.ft.base == nil then return "SKIP", "no test base" end
    local named = Base.deathNews(ctx)
    local _, n = Base.present(ctx)
    local t = { named = named, have = n, need = Base.crewSize - n, tries = 1 }
    ctx.ft.s.topUp = t
    if t.need <= 0 then
        if #named > 0 then return "WARN", Base.topUpText(ctx, "nobody to replace") end
        return "INFO", n .. " of " .. Base.crewSize .. " residents alive"
    end
    local cx, cy = F.housePoint(ctx)
    local px, py = W.playerPos(ctx.player)
    if cx == nil or px == nil or W.dist(px, py, cx, cy) > F.keepClearNear then return "WARN", Base.topUpText(ctx, "not topped up: you aren't at the base") end
    t.spot = Base.crewSpot(ctx)
    if t.spot == nil then return "WARN", Base.topUpText(ctx, "not topped up: no open ground round the base to spawn replacements on") end
    local ok, why = W.spawn(ctx, "topup", Base.crewArgs(t.spot, t.need))
    if not ok then return "WARN", Base.topUpText(ctx, "not topped up: " .. tostring(why)) end
end

function Base.topUpCheck(ctx)
    local t = ctx.ft.s.topUp
    local R = J.Residents
    if t.uids == nil then
        local uids, why = W.spawned(ctx, "topup", t.need, { base = true })
        if uids == nil then
            if why then return "WARN", Base.topUpText(ctx, "not topped up: " .. tostring(why)) end
            return nil
        end
        local hostile = Base.hostileTo(ctx, uids)
        if #hostile > 0 then
            for _, uid in ipairs(uids) do W.purge(uid) end
            if t.tries >= 2 then return "WARN", Base.topUpText(ctx, "not topped up: the replacements came hostile to you twice: " .. table.concat(hostile, ", ")) end
            t.tries = t.tries + 1
            local ok, why2 = W.spawn(ctx, "topup", Base.crewArgs(t.spot, t.need))
            if not ok then return "WARN", Base.topUpText(ctx, "not topped up: " .. tostring(why2)) end
            return nil
        end
        t.uids = uids
        local okC, cap = pcall(R.capacity, ctx.base)
        if not okC or (tonumber(cap) or 0) < Base.crewSize then
            F.undo(ctx, { kind = "bedsOverride", baseId = ctx.base.id, value = ctx.base.bedsOverride, base = true })
            pcall(R.setBedsOverride, ctx.player, ctx.base.id, Base.crewSize)
        end
        local okR, n, whyR = pcall(R.recruit, ctx.player, uids[1], ctx.base.id, true)
        if not okR or n == nil then
            return "WARN", Base.topUpText(ctx, "not topped up: recruiting " .. Base.names(uids) .. " was refused (" .. tostring(okR and whyR or n) .. ")")
        end
        return nil
    end
    for _, uid in ipairs(t.uids) do
        local r = W.record(uid)
        if not (r and R.residentOf(r)) then return nil end
    end
    -- (done once they've all moved in: someone lost meanwhile is named here and replaced at the next station's top-up;
    -- waiting for a full crew waited out the 150 s and called the replacements who had moved in "never all moved in")
    local _, have = Base.present(ctx)
    Base.adopt(ctx, t.uids)
    ctx.ft.toppedUp = (ctx.ft.toppedUp or 0) + #t.uids
    local lost = have < Base.crewSize and Base.deathNews(ctx) or {}
    return "WARN", Base.topUpText(ctx, string.format("topped up with %d: %s moved in (%d of %d live at the base now)%s", #t.uids, Base.names(t.uids), have, Base.crewSize,
        #lost > 0 and ("; lost while topping up: " .. table.concat(lost, "; ")) or ""))
end

function F.topUpSteps()
    return { { id = "crew topped up", needs = "residents", timeoutMs = Base.topUpMs, timeoutStatus = "WARN",
        start = function(ctx) return Base.topUpStart(ctx) end,
        check = function(ctx) return Base.topUpCheck(ctx) end,
        onTimeout = function(ctx)
            local t = ctx.ft.s.topUp or {}
            return Base.topUpText(ctx, "not topped up in " .. Base.topUpMs / 1000 .. " s: " .. (t.uids and ("the replacements " .. Base.names(t.uids) .. " never all moved in")
                or "the replacements never turned up"))
        end } }
end

-- ---------------------------------------------------------------- attach (a station on the kept base)
function F.attachSteps()
    return {
        { id = "attach: base", sectionRequired = true, start = function(ctx)
            local saved, base = F.savedBase()
            if saved == nil then return "FAIL", "no test base kept: run the base station first" end
            local list = J.Residents and J.Residents.residents(base.id) or {}
            if #list < 2 then return "FAIL", "the test base has " .. #list .. " resident(s): run the base station first" end
            if Base.legacyLayout(saved.layout) then return "FAIL", "the kept test base's rooms were surveyed before room ids were read exactly: run the base station again" end
            Base.restore(ctx, saved, base)
            return "PASS", string.format("%s with %d residents, %d posts", base.id, #list, #(ctx.posts or {}))
        end },
        F.travel{ id = "attach: travel", sectionRequired = true, approach = F.approach,
            to = function(ctx)
                local b = ctx.ft.base
                if b == nil or b.entry == nil then return nil, "no base to go to" end
                return { x = b.entry.x, y = b.entry.y, z = 0, label = "the test base", need = F.Sites.needFor(b.info),
                    validate = function(c, t) if inOurBase(c, t.x, t.y) then return true end return false, "the base isn't there any more" end }
            end,
            waitFor = function(ctx)
                local list, shells = F.residents(ctx), 0
                for _, r in ipairs(list) do if W.shell(r.uid) ~= nil then shells = shells + 1 end end
                if shells >= #list then return true end
                return false, shells .. " of " .. #list .. " residents back on screen"
            end },
    }
end

-- ---------------------------------------------------------------- cleanup
local function cleanupSteps()
    local steps = {}
    steps[#steps + 1] = { id = "test NPCs", start = function(ctx)
        local keep = ctx.ft.keep
        local done, failed = F.runUndo(ctx.player, function(e) return e.kind == "npc" and not (keep and e.base) end)
        local data, crew, extra = F.data(), keep and F.keptCrew() or {}, 0
        if keep then for _, uid in ipairs(ctx.ft.base and ctx.ft.base.crew or {}) do crew[uid] = true end end
        for _, r in ipairs(keep and F.residents(ctx) or {}) do crew[r.uid] = true end
        for uid in pairs(data.npcs) do
            if not crew[uid] then
                if W.record(uid) ~= nil and W.purge(uid) then extra = extra + 1 end
                if W.record(uid) == nil then data.npcs[uid] = nil end
            end
        end
        local detail = (done + extra) .. " test NPC(s) removed" .. (keep and " (the base's crew stays)" or "")
        if #failed > 0 then return "WARN", detail .. "; couldn't remove: " .. table.concat(failed, "; ") end
        return "PASS", detail
    end }
    steps[#steps + 1] = { id = "doors and windows", start = function(ctx)
        local done, failed = F.runUndo(ctx.player, function(e) return e.kind == "openings" end)
        if #failed > 0 then return "WARN", "couldn't put back: " .. table.concat(failed, "; ") end
        return "PASS", done == 0 and "none changed" or (done .. " set(s) put back")
    end }
    steps[#steps + 1] = { id = "base", start = function(ctx)
        if ctx.ft.keep then return "SKIP", "kept for the next station (Full test: clean up removes it)" end
        local _, failed = F.runUndo(ctx.player, function(e) return e.base == true end)
        local bases = F.removeTestBases(ctx.player)
        F.data().base = nil
        if #failed > 0 then return "WARN", bases .. " base(s) removed; couldn't undo: " .. table.concat(failed, "; ") end
        return "PASS", "test base, crew and beds setting removed"
    end }
    steps[#steps + 1] = { id = "settings", start = function(ctx)
        local keep = ctx.ft.keep
        local x, y = W.playerPos(ctx.player)
        if x then W.clearZombies(x, y, F.clearRadius) end   -- (a test zombie that wandered off, before god mode goes)
        local done, failed = F.runUndo(ctx.player, function(e) return not (keep and e.base) end)
        if #failed > 0 then return "WARN", done .. " put back; couldn't undo: " .. table.concat(failed, "; ") end
        return "PASS", done .. " setting(s) put back (sandbox options, clock, game speed, god mode)"
    end }
    steps[#steps + 1] = F.travel{ id = "back home",
        skipIf = function(ctx)
            if ctx.ft.keep then return "one station at a time: you stay here (Full test: clean up takes you back)" end
            if F.data().origin == nil then return "no starting point saved" end
            return nil
        end,
        to = function()
            local o = F.data().origin
            if o == nil then return nil, "no starting point saved" end
            return { x = o.x, y = o.y, z = o.z or 0, label = "where you started" }
        end }
    return steps
end

F.station{ id = "cleanup", kind = "last", nameKey = "IGUI_ALJ_FullTest_Station_Cleanup", order = 99, part = 1, minutes = 2,
    build = function() return cleanupSteps() end }

return Base
