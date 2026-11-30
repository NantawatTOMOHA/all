-- Scenario test (admin, DESTRUCTIVE): [A-Life Jimmy] > Debug > Self-test > Scenario test. Plays the mod for
-- real on a throwaway save: builds a base around the building you stand in, spawns a crew and recruits it,
-- pins a guard post, wounds someone, spawns zombies and a hostile group, and checks what happens at each
-- step (Zomboid/Lua/alj_scenario.txt). It changes the world for good, so it only runs in single player, on a
-- world with the sandbox option Scenario_Allow ticked (or a save named with "test"), after a confirmation. "Remove the scenario base" sends the crew away and
-- deletes the base afterwards. Runs on the self-test's runner (shared Services/SelfTest.lua).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/SelfTest"
local J = ProjectALifeJimmy

local S = { fileName = "alj_scenario.txt", baseName = "ALJ Scenario", crewSize = 4, zombies = 6, margin = 8, outside = 6, raidOutside = 25 }
J.ScenarioTest = S

local T = J.SelfTest
local function nameOf(record) return T.nameOf(record) end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function residents(ctx) return ctx.base and J.Residents and J.Residents.residents(ctx.base.id) or {} end

function S.saveName()
    local ok, world = pcall(getWorld)
    local _, name = J.call(ok and world or nil, "getWorld")
    return type(name) == "string" and name or ""
end

-- Only in single player, on a world made for testing: the sandbox option "Allow the destructive scenario
-- test" ticked (Project Zomboid names saves itself), or a save whose name contains "test".
function S.allowed()
    if J.isMultiplayer() then return false, "IGUI_ALJ_FullTest_WhyMultiplayer" end   -- (keys: the full test's reasons, the same rule)
    if J.opt("Scenario_Allow", false) == true then return true end
    if string.find(string.lower(S.saveName()), "test", 1, true) then return true end
    return false, "IGUI_ALJ_FullTest_WhyNotTestSave"
end

local function pos(uid)
    local shell = T.shellOf(uid)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    return tonumber(x), tonumber(y), shell
end

local function allUids()
    local out, reg = {}, actors()
    if reg and type(reg.each) == "function" then pcall(reg.each, function(r) if type(r) == "table" and r.uid then out[r.uid] = true end end) end
    return out
end

local function stateOf(uid)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    return decisions and type(decisions.states) == "table" and decisions.states[uid] or nil
end

local function zombiesNear(x, y, radius)
    local okCell, cell = pcall(getCell)
    local _, list = J.call(okCell and cell or nil, "getZombieList")
    local _, size = J.call(list, "size")
    local n = 0
    for i = 0, (tonumber(size) or 0) - 1 do
        local z = list:get(i)
        local _, data = J.call(z, "getModData")
        local _, zx = J.call(z, "getX")
        local _, zy = J.call(z, "getY")
        local _, dead = J.call(z, "isDead")
        if not (type(data) == "table" and data.ProjectALifeUID) and dead ~= true and tonumber(zx) and (zx - x) ^ 2 + (zy - y) ^ 2 <= radius * radius then n = n + 1 end
    end
    return n
end

local function spawnZombies(x, y, z, count)
    if type(addZombiesInOutfit) ~= "function" then return false end
    local ok = pcall(addZombiesInOutfit, x, y, z, count, nil, 50, false, false, false, false, false, false, 1.0, false, 0, false, false)
    if not ok then ok = pcall(addZombiesInOutfit, x, y, z, count, nil, 50) end
    return ok
end

-- A few open tiles inside the building, spread apart (for guard posts).
local function openTiles(rect, z, want, apart)
    local out = {}
    local mover = J.Residents and J.Residents.mover
    for x = rect.x1 + 1, rect.x2 - 1 do
        for y = rect.y1 + 1, rect.y2 - 1 do
            local ok = mover == nil or mover.standable(x, y, z)
            for _, t in ipairs(out) do if (t.x - x) ^ 2 + (t.y - y) ^ 2 < apart * apart then ok = false end end
            if ok then out[#out + 1] = { x = x, y = y, z = z } if #out >= want then return out end end
        end
    end
    return out
end

-- Container tiles in the building (up to want).
local function containersIn(rect, z, want)
    local okCell, cell = pcall(getCell)
    local out = {}
    for x = rect.x1, rect.x2 do
        for y = rect.y1, rect.y2 do
            local _, sq = J.call(okCell and cell or nil, "getGridSquare", x, y, z)
            local _, objects = J.call(sq, "getObjects")
            local _, size = J.call(objects, "size")
            for i = 0, (tonumber(size) or 0) - 1 do
                local _, container = J.call(objects:get(i), "getContainer")
                if container ~= nil then out[#out + 1] = { x = x, y = y, z = z } break end
            end
            if #out >= want then return out end
        end
    end
    return out
end

-- The building's rooms that have beds, on any floor: { { room (as J.BaseManager.roomAt gives it), beds } },
-- most beds first. (Bedrooms are often upstairs: a firehouse's are on the second floor.)
S.floors = { 0, 1, 2, 3 }
local function roomsWithBeds(rect)
    local okCell, cell = pcall(getCell)
    local seen, out = {}, {}
    local roomAt = J.BaseManager and J.BaseManager.roomAt
    if roomAt == nil then return out end
    for _, z in ipairs(S.floors) do
    for x = rect.x1, rect.x2 do
        for y = rect.y1, rect.y2 do
            local room = roomAt(x, y, z)
            if room and not seen[room.id] then
                seen[room.id] = { room = room, beds = 0 }
                out[#out + 1] = seen[room.id]
            end
            if room then
                local _, sq = J.call(okCell and cell or nil, "getGridSquare", x, y, z)
                local _, objects = J.call(sq, "getObjects")
                local _, size = J.call(objects, "size")
                for i = 0, (tonumber(size) or 0) - 1 do seen[room.id].beds = seen[room.id].beds + J.Residents.bedPlaces(objects:get(i)) end
            end
        end
    end
    end
    local withBeds = {}
    for _, r in ipairs(out) do if r.beds >= 1 then withBeds[#withBeds + 1] = r end end
    table.sort(withBeds, function(a, b) return a.beds > b.beds end)
    return withBeds
end

-- For the full test (Services/FullTest*.lua), which reuses these.
S.util = { residents = residents, pos = pos, allUids = allUids, stateOf = stateOf, zombiesNear = zombiesNear,
    spawnZombies = spawnZombies, openTiles = openTiles, containersIn = containersIn, roomsWithBeds = roomsWithBeds }

local Steps = {}
S.steps = Steps

Steps[#Steps + 1] = { id = "throwaway save", required = true, start = function()
    local ok, why = S.allowed()
    if not ok then return "FAIL", J.t(why) end
    return "PASS", "save '" .. S.saveName() .. "', single player"
end }

Steps[#Steps + 1] = { id = "building", required = true, start = function(ctx)
    local _, sq = J.call(ctx.player, "getSquare")
    local rect = J.BaseAreaMenu and J.BaseAreaMenu.buildingRect(sq) or nil
    if rect == nil then return "FAIL", "stand inside a building (one with beds, ideally a container too)" end
    local _, z = J.call(ctx.player, "getZ")
    ctx.rect, ctx.z = rect, math.floor(tonumber(z) or 0)
    return "PASS", string.format("%d,%d-%d,%d", rect.x1, rect.y1, rect.x2, rect.y2)
end }

Steps[#Steps + 1] = { id = "base", required = true, start = function(ctx)
    local B = J.BaseAreas
    local who = B.who(ctx.player)
    local r = ctx.rect
    local base, why = B.createBase({ name = S.baseName, x1 = r.x1 - S.margin, y1 = r.y1 - S.margin, x2 = r.x2 + S.margin, y2 = r.y2 + S.margin }, who)
    if base == nil then return "FAIL", "couldn't make the base: " .. tostring(why) .. " (another base here? remove it first)" end
    ctx.base, ctx.who = base, who
    local main, whyM = B.addArea(base.id, { role = "main", x1 = r.x1, y1 = r.y1, x2 = r.x2, y2 = r.y2 }, who)
    local posts = openTiles(r, ctx.z, 2, 4)
    for _, t in ipairs(posts) do B.addPost(base.id, t.x, t.y, t.z, who) end
    ctx.posts = posts
    B.setDump(base.id, r.x1 - 5, r.y1 - 5, ctx.z, who)
    local boxes = containersIn(r, ctx.z, 2)
    if boxes[1] then B.setWeaponStore(base.id, boxes[1].x, boxes[1].y, boxes[1].z, true, who) end
    if boxes[2] then B.setMaterialStore(base.id, boxes[2].x, boxes[2].y, boxes[2].z, true, who) ctx.materials = boxes[2] end
    return "PASS", string.format("%s: building marked Main%s, %d guard posts, body dump, weapon store %s, materials store %s", base.id,
        main and "" or (" (failed: " .. tostring(whyM) .. ")"), #posts, boxes[1] and (boxes[1].x .. "," .. boxes[1].y) or "none",
        boxes[2] and (boxes[2].x .. "," .. boxes[2].y) or "none (needs a second container)")
end }

-- Quarters rooms inside the Main building: the rooms with beds become quarters (up to two).
Steps[#Steps + 1] = { id = "quarters rooms", required = true, start = function(ctx)
    local B = J.BaseAreas
    local rooms = roomsWithBeds(ctx.rect)
    ctx.rooms = {}
    for n = 1, math.min(2, #rooms) do
        local room = rooms[n].room
        local area, why = B.addArea(ctx.base.id, { role = "quarters", x1 = room.x1, y1 = room.y1, x2 = room.x2, y2 = room.y2,
            roomId = room.id, roomName = room.name, z = room.z }, ctx.who)
        if area then ctx.rooms[#ctx.rooms + 1] = area else return "FAIL", "couldn't mark room " .. tostring(room.name) .. ": " .. tostring(why) end
    end
    if #ctx.rooms == 0 then
        local r = ctx.rect
        B.addArea(ctx.base.id, { role = "quarters", x1 = r.x1, y1 = r.y1, x2 = r.x2, y2 = r.y2 }, ctx.who)
        return "WARN", "no room with a bed on any floor: marked the whole building as quarters instead"
    end
    local names = {}
    for n, a in ipairs(ctx.rooms) do names[#names + 1] = J.BaseAreas.quartersName(a) .. ": " .. string.format("%.0f", rooms[n].beds) .. " beds" end
    return "PASS", #ctx.rooms .. " room(s) inside the Main building marked as quarters: " .. table.concat(names, ", ")
end }

Steps[#Steps + 1] = { id = "crew arrives", required = true, timeoutMs = 45000,
    start = function(ctx)
        ctx.known = allUids()
        local service = ProjectALife and ProjectALife.DebugService
        if service == nil or type(service.spawnEncounter) ~= "function" then return "FAIL", "A-Life's spawn service isn't here" end
        -- Outside the base and A-Life's no-spawn margin around it (SpawnPolicy.safehouseMargin, 8 by default;
        -- members scatter around the point, so well clear of it).
        local r = ctx.rect
        local policy = ProjectALife and ProjectALife.SpawnPolicy
        local clear = (policy and tonumber(policy.safehouseMargin) or 8) + 12
        local ok, accepted, why = pcall(service.spawnEncounter, ctx.player, { mode = "guard", count = S.crewSize, distance = 0,
            x = r.x2 + S.margin + clear, y = math.floor((r.y1 + r.y2) / 2), z = 0,
            playerStance = "friendly", requestId = "aljscenario:crew:" .. tostring(J.nowMs()),
            playerKeepOut = 0 }, true)   -- no 40-tile keep-out ring / view cone: a test world, and you may stand anywhere
        if not ok then return "FAIL", "spawn failed: " .. tostring(accepted) end
        if accepted ~= true then return "FAIL", "A-Life refused the spawn: " .. tostring(why) end
    end,
    check = function(ctx, elapsed)
        local _, px = J.call(ctx.player, "getX")
        local _, py = J.call(ctx.player, "getY")
        local crew = {}
        for _, uid in ipairs(J.aiUids()) do
            local x, y = pos(uid)
            local r = actors().read(uid)
            if not ctx.known[uid] and r and r.lifecycle == "active" and x and (x - px) ^ 2 + (y - py) ^ 2 <= 90 * 90 then crew[#crew + 1] = uid end
        end
        ctx.crew = crew
        if #crew >= S.crewSize or (elapsed > 20000 and #crew >= 1) then return "PASS", #crew .. " arrived" end
    end,
    onTimeout = function(ctx) return "nobody showed up within 45 s (" .. #(ctx.crew or {}) .. " seen; see [ALIFE-SPAWN] lines in console.txt)" end }

-- Enough room for the whole crew (they only move in if they all fit).
Steps[#Steps + 1] = { id = "beds", start = function(ctx)
    local R = J.Residents
    local ok, beds = pcall(R.beds, ctx.base)
    local cap = R.capacity(ctx.base) or 0
    local by = R.lastBedsByArea[ctx.base.id] or {}
    local parts = {}
    for _, a in ipairs(J.BaseAreas.quartersOf(ctx.base.id)) do parts[#parts + 1] = J.BaseAreas.quartersName(a) .. ": " .. tostring(by[a.id] or "?") end
    local detail = tostring(ok and beds or "?") .. " beds (" .. table.concat(parts, ", ") .. ")"
    if cap < #(ctx.crew or {}) then
        pcall(R.setBedsOverride, ctx.player, ctx.base.id, #ctx.crew)
        return "WARN", detail .. ", room for " .. cap .. ": set to " .. #ctx.crew .. " by hand so the crew fits"
    end
    return "PASS", detail .. ", room for " .. cap
end }

Steps[#Steps + 1] = { id = "recruit", required = true, timeoutMs = 20000,
    start = function(ctx)
        local n, why = J.Residents.recruit(ctx.player, ctx.crew[1], ctx.base.id, true)
        if n == nil then return "FAIL", "refused: " .. tostring(why) end
        ctx.recruited = n
    end,
    check = function(ctx)
        local list = residents(ctx)
        if #list >= 1 then
            local names = {}
            for _, r in ipairs(list) do names[#names + 1] = nameOf(r) end
            return "PASS", #list .. " moved in: " .. table.concat(names, ", ")
        end
    end,
    onTimeout = function() return "they were accepted but never counted as residents" end }

-- Everyone sleeps in a room, no room over its beds, and their resting spot is inside their own room.
Steps[#Steps + 1] = { id = "room placement", timeoutMs = 20000,
    start = function(ctx)
        if #(ctx.rooms or {}) == 0 then return "SKIP", "no quarters rooms (whole building instead)" end
        pcall(J.Residents.assignRooms, ctx.base)
    end,
    check = function(ctx)
        local R, B = J.Residents, J.BaseAreas
        local list = residents(ctx)
        if #list == 0 then return nil end
        local cap, counts = R.areaCapacity(ctx.base), R.roomCounts(ctx.base, list)
        for id, n in pairs(counts) do if n > (cap[id] or 0) then return "FAIL", "a room has " .. n .. " people for " .. tostring(cap[id]) .. " beds" end end
        local layout = R.layout(ctx.base, list)
        local okCell, cell = pcall(getCell)
        local inRoom, roomed, parts = 0, 0, {}
        for _, r in ipairs(list) do
            local room = R.roomOf(ctx.base, r)
            local spot = layout[r.uid] and layout[r.uid].spot
            if room then
                roomed = roomed + 1
                if spot and (layout[r.uid].hasPost or B.tileIn(room, cell, math.floor(spot.x), math.floor(spot.y), math.floor(spot.z or 0))) then inRoom = inRoom + 1 end
                parts[#parts + 1] = nameOf(r) .. ": " .. B.quartersName(room)
            end
        end
        if roomed == 0 then return nil end
        if inRoom < roomed then return "FAIL", (roomed - inRoom) .. " resident(s) rest outside their own room | " .. table.concat(parts, ", ") end
        return "PASS", roomed .. " placed in rooms, each resting in their own (or on a post) | " .. table.concat(parts, ", ")
    end,
    onTimeout = function() return "nobody was given a room within 20 s" end }

Steps[#Steps + 1] = { id = "guard post", timeoutMs = 90000,
    start = function(ctx)
        local list = residents(ctx)
        if #list == 0 or #(ctx.posts or {}) == 0 then return "SKIP", "no resident or no post" end
        ctx.guard = list[1].uid
        local ok, why = J.Residents.manage.pin(ctx.player, ctx.guard, 1)
        if not ok then return "FAIL", "couldn't pin them: " .. tostring(why) end
    end,
    check = function(ctx)
        local x, y = pos(ctx.guard)
        local p = ctx.posts[1]
        if x and (x - (p.x + 0.5)) ^ 2 + (y - (p.y + 0.5)) ^ 2 <= 2.5 ^ 2 then return "PASS", nameOf(actors().read(ctx.guard)) .. " is at the post" end
    end,
    onTimeout = function(ctx)
        local x, y, shell = pos(ctx.guard)
        return string.format("not at the post %d,%d after 90 s (at %s); %s", ctx.posts[1].x, ctx.posts[1].y,
            x and string.format("%.0f,%.0f", x, y) or "?", T.explainOf(ctx.guard, shell))
    end }

Steps[#Steps + 1] = { id = "routine", timeoutMs = 15000,
    start = function(ctx)
        ctx.start = {}
        for _, r in ipairs(residents(ctx)) do local x, y = pos(r.uid) ctx.start[r.uid] = { x = x, y = y, seen = {} } end
        if J.isEmpty(ctx.start) then return "SKIP", "no residents" end
    end,
    check = function() return nil end,
    sample = function(ctx)
        for uid, s in pairs(ctx.start) do
            local st = stateOf(uid)
            local what = type(st) == "table" and (tostring(st.kind) .. "/" .. tostring(st.intent)) or "none"
            s.seen[what] = (s.seen[what] or 0) + 1
        end
    end,
    report = function(ctx)
        local moved, frozen, parts = 0, 0, {}
        for uid, s in pairs(ctx.start) do
            local x, y = pos(uid)
            local walked = x and s.x and (x - s.x) ^ 2 + (y - s.y) ^ 2 > 1
            local held = false
            for what in pairs(s.seen) do if string.find(what, "hold_position", 1, true) then held = true end end
            if walked then moved = moved + 1 elseif held then frozen = frozen + 1 end
            local seen = {}
            for what, n in pairs(s.seen) do seen[#seen + 1] = what .. " x" .. n end
            parts[#parts + 1] = nameOf(actors().read(uid)) .. (walked and " (moved)" or "") .. ": " .. table.concat(seen, ", ")
        end
        return frozen > 0 and "WARN" or "PASS", moved .. " moved, " .. frozen .. " held in place | " .. table.concat(parts, " | ")
    end }

Steps[#Steps + 1] = { id = "bandaging", needs = "injuries", timeoutMs = 60000, skipIf = function() return T.ourWoundsStandDown() end,
    start = function(ctx)
        local list = residents(ctx)
        local r = list[2] or list[1]
        if r == nil then return "SKIP", "no residents" end
        ctx.patient = r.uid
        ctx.part = T.freePart(r.uid, "arm_l")
        T.send(ctx.player, "npcInjured", { uid = r.uid, part = ctx.part, kind = "deep", severity = 35 })
    end,
    check = function(ctx)
        local w = T.woundOn(ctx.patient, ctx.part, "deep")
        if w and w.bandaged then return "PASS", nameOf(actors().read(ctx.patient)) .. "'s wound got bandaged" end
    end,
    onTimeout = function(ctx) local _, _, shell = pos(ctx.patient) return "not bandaged in 60 s; " .. T.explainOf(ctx.patient, shell) end }

Steps[#Steps + 1] = { id = "news", start = function(ctx)
    local N = J.Residents.news
    if N == nil then return "SKIP", "no news here" end
    local keys = {}
    for _, item in ipairs(N.recent({ ctx.base }, 40)) do keys[item.k] = true end
    if not keys.IGUI_ALJ_News_Joined then return "FAIL", "the crew moving in isn't in the news" end
    return "PASS", "news has the crew moving in"
end }

Steps[#Steps + 1] = { id = "scavenged loot", start = function(ctx)
    local Mi, Ma, N = J.Residents.missions, J.Residents.manage, J.Residents.news
    local containers, where = Ma.lootContainers(ctx.base)
    if containers == nil then return "FAIL", "no container loaded to put a haul in" end
    local function count() local _, items = J.call(containers[1], "getItems") local _, n = J.call(items, "size") return tonumber(n) or 0 end
    local before = count()
    local items = Mi.rollLoot(2)
    ctx.base.lootDeliveries = items
    local n = Ma.deliverLoot(ctx.base)
    local after = count()
    if N then N.add(ctx.base.id, "IGUI_ALJ_News_MissionBack", { { "IGUI_ALJ_Scenario_Haul", J.keyed("IGUI_ALJ_Missions_Brought", Mi.lootText(items)) } }, true) end
    if n == 0 or after <= before then return "FAIL", "items weren't put in the " .. tostring(where) .. " (" .. before .. " -> " .. after .. ")" end
    return (where == "materials" and "PASS" or "WARN"), n .. " items in the " .. tostring(where) .. " store: " .. Mi.lootText(items)
        .. (where ~= "materials" and " (no materials store: needs a second container in the building)" or "")
end }

Steps[#Steps + 1] = { id = "highlight", start = function(ctx)
    local W = J.FactionWindow
    local list = residents(ctx)
    if W == nil or W.highlight == nil or #list == 0 then return "SKIP", "no People window or residents" end
    W.highlight({ uid = list[1].uid, name = nameOf(list[1]) })
    local g, shown = W.glowing, W.shown
    local shell = g and g.shell
    local _, lit = J.call(shell, "isOutlineHighlight", 0)   -- (read in the call that set it: proves the setter works, not that it lasts)
    local _, onScreen = J.call(shell, "isOnScreen")
    local _, alpha = J.call(shell, "getAlpha", 0)
    W.highlight(nil)
    if g == nil then return "FAIL", "couldn't find " .. nameOf(list[1]) .. " in the world to outline" end
    local detail = string.format("%s: outline %s, on screen %s, alpha %.2f", nameOf(list[1]), tostring(lit), tostring(onScreen), tonumber(alpha) or -1)
    if lit ~= true then return "FAIL", detail .. " - the outline flag didn't take" end
    if type(shown) ~= "table" then return "FAIL", detail .. " - the click didn't say what it showed" end
    if not shown.inSight and shown.note == nil then return "FAIL", detail .. " - out of sight, and no note says where" end
    return "PASS", detail .. (shown.inSight and " (in sight)" or (" (out of sight: the note says \"" .. tostring(shown.note) .. "\")"))
end }

Steps[#Steps + 1] = { id = "zombies", timeoutMs = 90000,
    start = function(ctx)
        local r = ctx.rect
        ctx.zx, ctx.zy = r.x2 + 10, math.floor((r.y1 + r.y2) / 2)
        ctx.zBefore = zombiesNear(ctx.zx, ctx.zy, 25)
        if not spawnZombies(ctx.zx, ctx.zy, 0, S.zombies) then return "SKIP", "couldn't spawn zombies here" end
        ctx.fought = {}
    end,
    check = function(ctx)
        for _, r in ipairs(residents(ctx)) do
            local st = stateOf(r.uid)
            if type(st) == "table" and st.kind == "combat" then ctx.fought[r.uid] = true end
        end
        local left = zombiesNear(ctx.zx, ctx.zy, 25)
        local killed = math.max(0, ctx.zBefore + S.zombies - left)
        local fighters = 0
        for _ in pairs(ctx.fought) do fighters = fighters + 1 end
        ctx.zKilled = killed
        if fighters > 0 and killed >= math.min(S.zombies, 3) then return "PASS", fighters .. " resident(s) fought; " .. killed .. " zombies down" end
    end,
    onTimeout = function(ctx)
        local fighters = 0
        for _ in pairs(ctx.fought or {}) do fighters = fighters + 1 end
        return fighters .. " resident(s) fought, " .. tostring(ctx.zKilled or 0) .. " zombies down in 90 s"
    end }

Steps[#Steps + 1] = { id = "raid", timeoutMs = 150000,
    start = function(ctx)
        ctx.knownRaid = allUids()
        local service = ProjectALife and ProjectALife.DebugService
        local r = ctx.rect
        local policy = ProjectALife and ProjectALife.SpawnPolicy
        local clear = (policy and tonumber(policy.safehouseMargin) or 8) + S.raidOutside
        local ok, accepted, why = pcall(service.spawnEncounter, ctx.player, { mode = "hunt", count = 3, distance = 0,
            x = r.x1 - S.margin - clear, y = math.floor((r.y1 + r.y2) / 2), z = 0,
            playerStance = "hostile", requestId = "aljscenario:raid:" .. tostring(J.nowMs()),
            playerKeepOut = 0 }, true)   -- no 40-tile keep-out ring / view cone: a test world, and you may stand anywhere
        if not ok or accepted ~= true then return "SKIP", "A-Life wouldn't spawn a hostile group: " .. tostring(ok and why or accepted) end
        ctx.raidFought = {}
    end,
    check = function(ctx)
        for _, r in ipairs(residents(ctx)) do
            local st = stateOf(r.uid)
            if type(st) == "table" and st.kind == "combat" and st.threat ~= nil then
                local _, data = J.call(st.threat, "getModData")
                if type(data) == "table" and data.ProjectALifeUID and not ctx.knownRaid[data.ProjectALifeUID] then ctx.raidFought[r.uid] = true end
            end
        end
        local fighters, dead, hostiles = 0, 0, 0
        for _ in pairs(ctx.raidFought) do fighters = fighters + 1 end
        local reg = actors()
        pcall(reg.each, function(rec)
            if type(rec) == "table" and rec.uid and not ctx.knownRaid[rec.uid] and not ctx.known[rec.uid] then
                hostiles = hostiles + 1
                if rec.lifecycle == "dead" then dead = dead + 1 end
            end
        end)
        ctx.raidInfo = { fighters = fighters, dead = dead, hostiles = hostiles }
        if fighters > 0 and (dead >= 1 or fighters >= 2) then return "PASS", fighters .. " resident(s) fought the raiders; " .. dead .. " raider(s) dead" end
    end,
    onTimeout = function(ctx)
        local i = ctx.raidInfo or {}
        return string.format("%s resident(s) fought, %s of %s raiders dead in 150 s (see 'discretion:' log lines for why they held off)",
            tostring(i.fighters or 0), tostring(i.dead or 0), tostring(i.hostiles or 0))
    end }

-- A visiting trader (Features/Traders): made off-screen, walks in, waits outside the grounds with goods to sell.
Steps[#Steps + 1] = { id = "trader visit", needs = "traders", timeoutMs = 150000,
    start = function(ctx)
        local V = J.Traders and J.Traders.visits
        if V == nil then return "SKIP", "the traders' server part isn't loaded" end
        local visit, why = V.start(ctx.base, J.worldHours(), V.players(), { force = true, party = 1 })
        if visit == nil then return "SKIP", "no visit: " .. tostring(why) end
        ctx.visit = visit
    end,
    check = function(ctx)
        local visit, V = ctx.visit, J.Traders.visits
        if visit.phase ~= "waiting" then return nil end
        local box = V.box(ctx.base.id)
        -- (a door party has no waiting spot: where its first member stands)
        local spot = visit.wait
        if spot == nil then
            local first = type(visit.members) == "table" and visit.members[1] or nil
            local x, y = J.xy(first and (actors().read(first.uid) or {}).worldPosition)
            spot = x and { x = x, y = y } or nil
        end
        local gap = (box and spot) and V.gap(box, spot.x, spot.y) or -1
        local q = { label = "neutral", ok = true }
        local lead = type(visit.members) == "table" and visit.members[1] or nil
        local record = lead and actors().read(lead.uid) or nil
        if J.TraderTrade and record then pcall(J.TraderTrade.addToQuote, q, ctx.player, record, visit) end
        local detail = string.format("%s (%s) waiting on the %s side, %d tiles outside the grounds, %d goods, %d on the trade list",
            tostring(visit.faction), tostring(visit.archetype), tostring(visit.side), math.floor(gap), J.TraderStock.left(visit), #(q.theirs or {}))
        pcall(V.debug.purge, ctx.player)
        if gap < 3 and visit.wait ~= nil then return "FAIL", detail .. " - inside or against the grounds" end
        if #(q.theirs or {}) == 0 then return "WARN", detail .. " - nothing to trade" end
        return "PASS", detail
    end,
    onTimeout = function(ctx)
        local visit, V = ctx.visit, J.Traders.visits
        local parts = {}
        for _, m in ipairs(visit and visit.members or {}) do
            local r = actors().read(m.uid)
            local x, y   -- (not "r and livePosition(r)": an and keeps one value, and format raised on the nil y)
            if r then x, y = V.livePosition(r) end
            parts[#parts + 1] = string.format("%s %s at %s (wait %d,%d)", tostring(m.uid), r and tostring(r.lifecycle) or "gone",
                tonumber(x) and string.format("%d,%d", math.floor(x), math.floor(tonumber(y) or 0)) or "?", math.floor(m.waitAt.x), math.floor(m.waitAt.y))
        end
        pcall(V.debug.purge, ctx.player)
        return "phase " .. tostring(visit and visit.phase) .. " after 150 s: " .. table.concat(parts, "; ")
    end }

Steps[#Steps + 1] = { id = "residents friendly", always = true, start = function(ctx)
    local relations = ProjectALife and ProjectALife.Relations
    local bad = {}
    for _, r in ipairs(residents(ctx)) do
        local ok, hostile = pcall(relations.hostileToPlayer, actors().read(r.uid), ctx.player)
        if ok and hostile == true then bad[#bad + 1] = nameOf(r) end
    end
    if #bad > 0 then return "FAIL", "hostile to you: " .. table.concat(bad, ", ") end
    return "PASS", #residents(ctx) .. " residents, none hostile to you (after the fighting)"
end }

function S.start(player)
    local ok, why = S.allowed()
    if not ok then J.call(player, "setHaloNote", J.t("IGUI_ALJ_Scenario_Refused", why), 255, 120, 90, 400) return false end
    return T.start(player, nil, { steps = Steps, fileName = S.fileName, startedKey = "IGUI_ALJ_Scenario_Started", doneKey = "IGUI_ALJ_Scenario_Done" })
end

-- Debug: only the setup (same throwaway-save rule): the building you stand in becomes a base (Main, quarters rooms, posts,
-- stores, a body dump) and a friendly crew spawned beside it moves in, for trying things by hand (the animation spike,
-- watches) without the scenario's zombies, raid and trader. "Remove the scenario base" takes it away again.
S.setupIds = { ["throwaway save"] = true, building = true, base = true, ["quarters rooms"] = true, ["crew arrives"] = true,
    beds = true, recruit = true, ["room placement"] = true }
function S.setupSteps()
    local out = {}
    for _, step in ipairs(Steps) do if S.setupIds[step.id] then out[#out + 1] = step end end
    return out
end
function S.setup(player)
    local ok, why = S.allowed()
    if not ok then J.call(player, "setHaloNote", J.t("IGUI_ALJ_Scenario_Refused", why), 255, 120, 90, 400) return false end
    return T.start(player, nil, { steps = S.setupSteps(), fileName = S.fileName, startedKey = "IGUI_ALJ_Scenario_SetupStarted",
        doneKey = "IGUI_ALJ_Scenario_SetupDone" })
end

-- Afterwards: the crew leaves and the base goes. name: the bases to remove (default the scenario's).
function S.cleanup(player, name)
    local B, R = J.BaseAreas, J.Residents
    local removed = 0
    name = name or S.baseName
    for id, base in pairs(B.data().bases) do
        if base.name == name then
            pcall(R.dismiss, player, id)
            base.siteId = nil
            if B.remove(id, B.who(player)) then removed = removed + 1 end
        end
    end
    J.log("scenario test: removed " .. removed .. " scenario base(s)")
    J.call(player, "setHaloNote", J.t("IGUI_ALJ_Scenario_Removed", removed), 200, 220, 120, 300)
    return removed
end

return S
