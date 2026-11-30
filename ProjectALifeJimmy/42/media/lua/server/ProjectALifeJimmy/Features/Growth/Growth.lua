-- Growth (v0.4, experimental): outposts visibly grow as they gain people and supplies.
-- See docs/design.md "Step 3" and docs/tuning.md "Outposts: growth".
--
--   Supplies  banked from returning expeditions (event "expeditionReturned"), plus
--             a little foraging per garrison member per day.
--   Stages    1 stocked    : supply crate inside, campfire in the yard
--             2 fortified  : log walls around the house, a double gate at the main entrance
--             3 settlement : annex a neighbouring building (Homes does the founding,
--                            via events "growthAnnex" / "homesAnnexed")
--   Placement only while every player is 40+ tiles away but one is within ~110
--             (squares loaded). Uses A-Life's own planner (OutpostArchitect) and
--             placers (OutpostBuilder); every tile is checked first, and pieces are
--             appended to site.props so A-Life removes them if the outpost falls.
--   Doors     the main entrance and the gate are never blocked; growth never boards.
--   Walls     real log walls (breakable); if much of the wall can't go down, sandbags go
--             across the entrance's approach instead (no janky walls); the gate goes in
--             whole (4 pieces) or not at all.
-- Everything runs on the server (or in single player).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local G = { KEY = "ProjectALifeJimmy.Growth", ready = false, playerClear = 40, loadedRadius = 110,
    foragePerMemberDay = 2.5, fenceMargin = 2, annexRadius = 40, maxSites = 3, annexEveryHours = 72,
    retryHours = 6,
    stages = {
        { name = "stocked", cost = 20, minPeople = 2 },
        { name = "fortified", cost = 60, minPeople = 3, buildingsOnly = true },
        { name = "settlement", cost = 100, nearCap = true },
    },
    metrics = { grown = 0, pieces = 0, skipped = 0, annexed = 0 } }
J.Growth = G

local function enabled() return G.ready and J.enabled("growth") end

function G.data()
    local data = ModData.getOrCreate(G.KEY)
    for _, key in ipairs({ "supplies", "stage", "forageAt", "retryAt", "settlement", "lastAnnex" }) do
        data[key] = type(data[key]) == "table" and data[key] or {}
    end
    return data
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

-- Sites that grow: not crewed, not scripted.
function G.managed(site)
    local preset = presetOf(site)
    if preset == nil or preset.fixedSite == true or type(preset.garrison) ~= "table" or preset.garrison.crew == true then
        return nil
    end
    return preset
end

function G.ceilingOf(preset)
    return math.max(1, math.min(16, math.floor(tonumber(preset.garrison.max) or 8)))
end

function G.garrisonCounts()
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

-- ---------------------------------------------------------------- tile checks
local function isa(object, class)
    local ok, yes = pcall(instanceof, object, class)
    return ok and yes == true
end

local function insideOtherSite(x, y, site, siteList)
    for _, other in ipairs(siteList or {}) do
        local b = other.bounds
        if other.id ~= site.id and other.state ~= "expired" and type(b) == "table"
                and x >= (b.x1 or 0) and x <= (b.x2 or 0) and y >= (b.y1 or 0) and y <= (b.y2 or 0) then
            return true
        end
    end
    return false
end

local function protected(x, y, square)
    local policy = ProjectALife and ProjectALife.SpawnPolicy
    if policy ~= nil and type(policy.inPlayerBase) == "function" then
        local ok, inBase = pcall(policy.inPlayerBase, { x = x, y = y, z = 0 })
        if ok and inBase then return true end
    end
    if SafeHouse ~= nil and type(SafeHouse.isSafeHouse) == "function" then
        local ok, safe = pcall(SafeHouse.isSafeHouse, square, nil, true)
        if ok and safe ~= nil and safe ~= false then return true end
    end
    return false
end

-- Nothing on the square but its floor and plants A-Life may clear: no items on the
-- ground (the placer would delete them), no walls, doors, windows or furniture.
local function bare(square)
    if select(2, J.call(square, "getVehicleContainer")) ~= nil then return false end
    local okObjects, objects = J.call(square, "getObjects")
    local okSize, size = J.call(okObjects and objects or nil, "size")
    if not okSize then return false end
    local _, floor = J.call(square, "getFloor")
    local builder = ProjectALife.OutpostBuilder
    for index = 0, size - 1 do
        local object = objects:get(index)
        if object ~= floor then
            if isa(object, "IsoWorldInventoryObject") or isa(object, "IsoDoor") or isa(object, "IsoWindow")
                    or isa(object, "IsoThumpable") or isa(object, "IsoWindowFrame") then
                return false
            end
            local okClear, clear = false, false
            if builder and type(builder.clearable) == "function" then okClear, clear = pcall(builder.clearable, object) end
            if not (okClear and clear) then return false end
        end
    end
    return true
end

-- An outdoor tile growth may build on.
function G.outdoorTile(x, y, z, site, siteList, keep)
    if keep and keep[x .. ":" .. y] then return nil, "keep_free" end
    local okCell, cell = pcall(getCell)
    local _, square = J.call(okCell and cell or nil, "getGridSquare", x, y, z or 0)
    if square == nil then return nil, "not_loaded" end
    if select(2, J.call(square, "getBuilding")) ~= nil then return nil, "building" end
    local road = ProjectALife and ProjectALife.Road
    if road and type(road.isRoadSquare) == "function" then
        local ok, isRoad = pcall(road.isRoadSquare, square)
        if ok and isRoad then return nil, "road" end
    end
    if insideOtherSite(x, y, site, siteList) then return nil, "other_outpost" end
    if protected(x, y, square) then return nil, "protected" end
    if not bare(square) then return nil, "occupied" end
    return square
end

-- An empty floor tile inside the outpost's own building.
function G.interiorTile(site)
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return nil end
    local _, home = J.call(select(2, J.call(cell, "getGridSquare", site.x, site.y, 0)), "getBuilding")
    local b = site.bounds
    if home == nil or type(b) ~= "table" then return nil end
    local cx, cy = math.floor((b.x1 + b.x2) / 2), math.floor((b.y1 + b.y2) / 2)
    local best, bestD
    for x = b.x1 + 1, b.x2 - 1 do
        for y = b.y1 + 1, b.y2 - 1 do
            local _, square = J.call(cell, "getGridSquare", x, y, 0)
            local _, building = J.call(square, "getBuilding")
            local _, free = J.call(square, "isFree", false)
            if building == home and free == true and bare(square) then
                local d = distance2(x, y, cx, cy)
                if bestD == nil or d < bestD then best, bestD = { x = x, y = y, z = 0 }, d end
            end
        end
    end
    return best
end

-- ---------------------------------------------------------------- stages
local function outward(side)
    if side == "N" then return 0, -1 elseif side == "S" then return 0, 1
    elseif side == "W" then return -1, 0 else return 1, 0 end
end

-- Stage 1: a supply crate inside, a campfire in the yard.
function G.stocked(site, siteList)
    local builder, architect, presets = ProjectALife.OutpostBuilder, ProjectALife.OutpostArchitect, ProjectALife.OutpostPresets
    local pieces = {}
    local crateSprite = presets and type(presets.Dressing) == "table" and presets.Dressing.rationsCrate or nil
    local spot = G.interiorTile(site)
    if spot and crateSprite and builder and type(builder.placeContainer) == "function" then
        local ok, object = pcall(builder.placeContainer, spot.x, spot.y, 0, crateSprite, "rations", 3)
        if ok and object ~= nil then pieces[#pieces + 1] = { op = "container", x = spot.x, y = spot.y, z = 0, sprite = crateSprite } end
    end
    local entrance = type(site.mainEntrance) == "table" and site.mainEntrance or nil
    local fire = architect and type(architect.piece) == "table" and architect.piece.campfire or nil
    if entrance and fire and builder and type(builder.placeObject) == "function" then
        local ox, oy = outward(entrance.side)
        for reach = 4, 6 do
            local x, y = entrance.x + ox * reach + (oy ~= 0 and 2 or 0), entrance.y + oy * reach + (ox ~= 0 and 2 or 0)
            if G.outdoorTile(x, y, 0, site, siteList) then
                local ok, object = pcall(builder.placeObject, x, y, 0, fire)
                if ok and object ~= nil then pieces[#pieces + 1] = { op = "campfire", x = x, y = y, z = 0, sprite = fire } end
                break
            end
        end
    end
    return pieces
end

-- Log walls (the ones players build: breakable, 500 health, climbable like vanilla's),
-- with log corner and post pieces.
G.logs = { w = "carpentry_02_80", n = "carpentry_02_81", nw = "carpentry_02_82", se = "carpentry_02_83", health = 500 }
-- A 4-piece wooden double gate (the set A-Life's own compounds use), left to right on
-- N/S walls, top to bottom on W/E walls. The main door lines up with piece 2.
G.gate = { N = { "fixtures_doors_fences_01_50", "fixtures_doors_fences_01_51", "fixtures_doors_fences_01_58", "fixtures_doors_fences_01_59" },
    W = { "fixtures_doors_fences_01_49", "fixtures_doors_fences_01_48", "fixtures_doors_fences_01_57", "fixtures_doors_fences_01_56" } }
G.maxGaps = 0.10   -- more of the wall than this can't go down: don't build it (no janky walls)

-- The wall plan: A-Life's box of log pieces, 2 tiles out, with a 4-tile opening for the
-- gate in line with the main entrance. Returns plan, keep (tiles to leave free), gate.
function G.fencePlan(site)
    local architect = ProjectALife and ProjectALife.OutpostArchitect
    if architect == nil or type(architect.newPlan) ~= "function" or type(architect.box) ~= "function" then return nil end
    local b = site.bounds
    if type(b) ~= "table" then return nil end
    local fam = { w = G.logs.w, n = G.logs.n, nw = G.logs.nw, se = G.logs.se }
    local m = G.fenceMargin
    local x1, y1, x2, y2 = b.x1 - m, b.y1 - m, b.x2 + m, b.y2 + m
    local entrance = type(site.mainEntrance) == "table" and site.mainEntrance
        or { x = math.floor((b.x1 + b.x2) / 2), y = b.y2, side = "S" }
    local side = entrance.side or "S"
    local openings, keep, gate = {}, {}, { side = side, tiles = {} }
    local horizontal = side == "N" or side == "S"
    local lo, hi = horizontal and x1 + 1 or y1 + 1, horizontal and x2 - 3 or y2 - 3
    local at = math.max(lo, math.min(hi, (horizontal and entrance.x or entrance.y) - 1))
    local line = side == "N" and y1 or side == "S" and y2 + 1 or side == "W" and x1 or x2 + 1
    local sprites = horizontal and G.gate.N or G.gate.W
    for k = 0, 3 do
        openings[#openings + 1] = { side = side, kind = "gap", at = at + k }
        local gx, gy = horizontal and at + k or line, horizontal and line or at + k
        gate.tiles[#gate.tiles + 1] = { x = gx, y = gy, sprite = sprites[k + 1], north = horizontal }
        -- The gate swings: keep the tiles either side of it free.
        keep[(horizontal and gx or gx - 1) .. ":" .. (horizontal and gy - 1 or gy)] = true
        keep[(horizontal and gx or gx + 1) .. ":" .. (horizontal and gy + 1 or gy)] = true
    end
    -- The path from the main door straight out to the wall stays clear.
    local ox, oy = outward(side)
    for step = 0, m do keep[(entrance.x + ox * step) .. ":" .. (entrance.y + oy * step)] = true end
    local plan = architect.newPlan(site.x * 31 + site.y)
    architect.box(plan, x1, y1, x2, y2, 0, fam, openings)
    return plan, keep, gate
end

-- Sandbags (vanilla sandbag walls: low, climbable) in a line G.sandbag.standoff tiles out
-- from the main entrance, across its approach, with a gap on the door line.
G.sandbag = { standoff = 3, halfRun = 3, minPlaced = 2, health = 700,
    sprites = { N = "carpentry_02_13", S = "carpentry_02_15", W = "carpentry_02_12", E = "carpentry_02_14" } }

function G.sandbags(site, siteList, keep)
    local builder = ProjectALife.OutpostBuilder
    local b = site.bounds
    if builder == nil or type(builder.placeThumpable) ~= "function" or type(b) ~= "table" then return {} end
    local entrance = type(site.mainEntrance) == "table" and site.mainEntrance
        or { x = math.floor((b.x1 + b.x2) / 2), y = b.y2, side = "S" }
    local side = entrance.side or "S"
    local ox, oy = outward(side)
    local ax, ay = oy ~= 0 and 1 or 0, ox ~= 0 and 1 or 0   -- along the line (across the approach)
    local cx, cy = entrance.x + ox * G.sandbag.standoff, entrance.y + oy * G.sandbag.standoff
    local sprite = G.sandbag.sprites[side]
    local north = side == "N" or side == "S"
    local pieces = {}
    for k = -G.sandbag.halfRun, G.sandbag.halfRun do
        if k ~= 0 then   -- the gap in line with the door
            local x, y = cx + ax * k, cy + ay * k
            if G.outdoorTile(x, y, 0, site, siteList, keep) ~= nil then
                local okPlace, object = pcall(builder.placeThumpable, x, y, 0, sprite, north,
                    { name = "Sandbag Wall", blockAllTheSquare = false, hoppable = true, canBarricade = false })
                if okPlace and object ~= nil then
                    J.call(object, "setMaxHealth", G.sandbag.health)
                    J.call(object, "setHealth", G.sandbag.health)
                    pieces[#pieces + 1] = { op = "tile", x = x, y = y, z = 0, sprite = sprite }
                end
            end
        end
    end
    return pieces
end

-- Stage 2: log walls and a gate. All-or-nothing-ish: if more than G.maxGaps of the wall
-- can't go down (road, other buildings, stuff on the ground), nothing is built and it
-- tries again later. The gate goes in whole or not at all (a partial gate won't open).
function G.fortified(site, siteList)
    local builder = ProjectALife.OutpostBuilder
    local plan, keep, gate = G.fencePlan(site)
    if plan == nil or builder == nil or type(builder.placeThumpable) ~= "function" or type(builder.placeMapTile) ~= "function" then
        return {}, "no_builder"
    end
    local ok, blocked = {}, 0
    for _, op in ipairs(plan.ops) do
        if op.op == "tile" then
            if G.outdoorTile(op.x, op.y, op.z or 0, site, siteList, keep) ~= nil then ok[#ok + 1] = op else blocked = blocked + 1 end
        end
    end
    if #ok == 0 or blocked > (#ok + blocked) * G.maxGaps then
        G.metrics.skipped = G.metrics.skipped + blocked
        -- No full wall: sandbags in front of the entrance instead.
        local bags = G.sandbags(site, siteList, keep)
        if #bags >= G.sandbag.minPlaced then
            return bags, string.format("sandbags at the entrance (a wall was blocked on %d of %d tiles)", blocked, #ok + blocked)
        end
        return {}, string.format("walls_blocked (%d of %d tiles)", blocked, #ok + blocked)
    end
    local pieces = {}
    for _, op in ipairs(ok) do
        local placed
        if op.sprite == G.logs.n or op.sprite == G.logs.w then
            local okPlace, object = pcall(builder.placeThumpable, op.x, op.y, op.z or 0, op.sprite, op.sprite == G.logs.n,
                { name = "Log Wall", blockAllTheSquare = false, hoppable = true, canBarricade = false })
            if okPlace and object ~= nil then
                J.call(object, "setMaxHealth", G.logs.health)
                J.call(object, "setHealth", G.logs.health)
                placed = true
            end
        else
            local okPlace, object = pcall(builder.placeMapTile, op.x, op.y, op.z or 0, op.sprite)
            placed = okPlace and object ~= nil
        end
        if placed then pieces[#pieces + 1] = { op = "tile", x = op.x, y = op.y, z = op.z or 0, sprite = op.sprite } end
    end
    -- The gate: all four pieces, or leave the opening.
    local gateOk = gate ~= nil
    for _, t in ipairs(gate and gate.tiles or {}) do
        if G.outdoorTile(t.x, t.y, 0, site, siteList) == nil then gateOk = false end
    end
    if gateOk then
        for _, t in ipairs(gate.tiles) do
            local okPlace, object = pcall(builder.placeMapTile, t.x, t.y, 0, t.sprite)
            -- Recorded by class, not sprite: an open gate shows a different sprite.
            if okPlace and object ~= nil then pieces[#pieces + 1] = { op = "tile", x = t.x, y = t.y, z = 0, class = "IsoDoor" } end
        end
    end
    return pieces, gateOk and "with a gate" or "no room for the gate: left open"
end

local function record(site, pieces)
    if #pieces == 0 then return end
    local sites = ProjectALife.OutpostRegistry
    local fresh = sites.read(site.id) or site
    sites.update(fresh.id, fresh.revision, function(s)
        s.props = type(s.props) == "table" and s.props or {}
        for _, piece in ipairs(pieces) do s.props[#s.props + 1] = piece end
        s.propCount = #s.props
    end)
end

local function settlementOf(siteId)
    local data = G.data()
    local root = data.settlement[siteId] or siteId
    local n = 1
    for _, r in pairs(data.settlement) do if r == root then n = n + 1 end end
    return root, n
end

-- Can this site take its next stage now (ignoring supplies and players when forced)?
function G.eligible(site, index, alive, force)
    local spec, preset = G.stages[index], G.managed(site)
    if spec == nil or preset == nil or site.state ~= "garrisoned" then return false, "no_stage" end
    if spec.buildingsOnly and preset.class ~= "building" then return true, "skip" end
    if force then return true end
    if spec.minPeople and alive < spec.minPeople then return false, "too_few_people" end
    if spec.nearCap and alive < G.ceilingOf(preset) - 1 then return false, "not_full" end
    if (tonumber(G.data().supplies[site.id]) or 0) < spec.cost then return false, "supplies" end
    if index == 3 then
        local root, n = settlementOf(site.id)
        if n >= G.maxSites then return false, "settlement_full" end
        if J.worldHours() - (tonumber(G.data().lastAnnex[root]) or -math.huge) < G.annexEveryHours then return false, "annex_cooldown" end
    end
    return true
end

-- Build the site's next stage now. Returns ok, and a note.
function G.grow(site, hours, siteList, force)
    local data = G.data()
    local index = (tonumber(data.stage[site.id]) or 0) + 1
    local spec = G.stages[index]
    if spec == nil then return false, "fully_grown" end
    local counts = G.garrisonCounts()
    local ok, why = G.eligible(site, index, counts[site.id] or 0, force)
    if not ok then return false, why end
    local pieces, note = {}, nil
    if why == "skip" then
        note = "no fence for this type"
    elseif index == 1 then
        pieces = G.stocked(site, siteList)
    elseif index == 2 then
        local detail
        pieces, detail = G.fortified(site, siteList)
        if #pieces == 0 and detail then
            data.retryAt[site.id] = hours + G.retryHours
            return false, detail
        end
        note = string.format("%d pieces, %s", #pieces, tostring(detail))
    elseif index == 3 then
        G.annexed = nil
        J.emit("growthAnnex", { siteId = site.id, factionId = site.factionId, radius = G.annexRadius })
        if G.annexed == nil then
            data.retryAt[site.id] = hours + G.retryHours
            return false, "no_room_to_annex"
        end
        note = "annexed " .. tostring(G.annexed)
    end
    if index <= 2 and why ~= "skip" and #pieces == 0 then
        data.retryAt[site.id] = hours + G.retryHours
        return false, "nothing_could_be_placed"
    end
    record(site, pieces)
    data.stage[site.id] = index
    local cost = (force or why == "skip") and 0 or spec.cost
    data.supplies[site.id] = math.max(0, (tonumber(data.supplies[site.id]) or 0) - cost)
    G.metrics.grown = G.metrics.grown + 1
    G.metrics.pieces = G.metrics.pieces + #pieces
    note = note or string.format("%d pieces", #pieces)
    J.log(string.format("growth: outpost %s (%s, %s) is now %s: %s", tostring(site.id), tostring(site.presetId),
        tostring(site.factionId), spec.name, note))
    J.emit("outpostGrew", { siteId = site.id, stage = index, name = spec.name, pieces = #pieces })
    return true, spec.name .. ": " .. note
end

function G.tick(hours)
    local data = G.data()
    local sites = ProjectALife.OutpostRegistry
    if sites == nil or type(sites.list) ~= "function" then return end
    local okList, siteList = pcall(sites.list)
    if not okList or type(siteList) ~= "table" then return end
    local counts = G.garrisonCounts()
    local players = playerPositions()
    for _, site in ipairs(siteList) do
        if site.state == "garrisoned" and G.managed(site) then
            local alive = counts[site.id] or 0
            local last = tonumber(data.forageAt[site.id]) or hours
            data.supplies[site.id] = (tonumber(data.supplies[site.id]) or 0) + alive * G.foragePerMemberDay * math.max(0, hours - last) / 24
            data.forageAt[site.id] = hours
            local near = nearestPlayer(site.x, site.y, players)
            if near >= G.playerClear and near <= G.loadedRadius and hours >= (tonumber(data.retryAt[site.id]) or 0)
                    and G.eligible(site, (tonumber(data.stage[site.id]) or 0) + 1, alive, false) then
                G.grow(site, hours, siteList, false)
            end
        end
    end
end

-- ---------------------------------------------------------------- debug (admin)
-- A debug answer to the admin (key, arguments): in their language, and in the log.
local function say(player, key, ...)
    J.notice(player, key, ...)
    J.log("growth debug: " .. J.t(key, ...))
end

local function nearestSite(player)
    local okX, x = J.call(player, "getX")
    local okY, y = J.call(player, "getY")
    local sites = ProjectALife.OutpostRegistry
    if not (okX and okY) or sites == nil then return nil end
    local best, bestD
    for _, site in ipairs(sites.list() or {}) do
        if site.state ~= "expired" then
            local d = distance2(x, y, site.x, site.y)
            if bestD == nil or d < bestD then best, bestD = site, d end
        end
    end
    return best
end

G.debug = {
    grow = function(player)
        local site = nearestSite(player)
        if site == nil then return say(player, "IGUI_ALJ_Growth_NoOutposts") end
        local sites = ProjectALife.OutpostRegistry
        local ok, note = G.grow(site, J.worldHours(), sites.list() or {}, true)
        say(player, ok and "IGUI_ALJ_Growth_Grew" or "IGUI_ALJ_Growth_CouldntGrow", site.id, tostring(note))
    end,
    supplies = function(player)
        local site = nearestSite(player)
        if site == nil then return say(player, "IGUI_ALJ_Growth_NoOutposts") end
        local data = G.data()
        data.supplies[site.id] = (tonumber(data.supplies[site.id]) or 0) + 50
        say(player, "IGUI_ALJ_Growth_Supplies", site.id, math.floor(data.supplies[site.id]), tonumber(data.stage[site.id]) or 0)
    end,
}

local commands = {}
for name, fn in pairs(G.debug) do
    commands["growth_" .. name] = function(player, args)
        if not J.isAdminPlayer(player) then return J.notice(player, "IGUI_ALJ_AdminOnly") end
        fn(player, args)
    end
end

J.feature{
    id = "growth", option = "Growth_Enabled", default = false,
    commands = commands,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        return { growth_stages = delta("growth_stages", G.metrics.grown), growth_pieces = delta("growth_pieces", G.metrics.pieces) }
    end,
    status = function(ctx)
        local data, lines = G.data(), {}
        lines[1] = J.t("IGUI_ALJ_Growth_Status", enabled() and J.t("IGUI_ALJ_Status_On") or J.t("IGUI_ALJ_Status_Off", "Growth_Enabled, experimental"),
            G.metrics.grown, G.metrics.pieces, G.metrics.skipped)
        for siteId, supplies in pairs(data.supplies) do
            if #lines < 10 then
                local stage = tonumber(data.stage[siteId]) or 0
                lines[#lines + 1] = J.t("IGUI_ALJ_Growth_Site", siteId,
                    stage > 0 and G.stages[stage].name or J.t("IGUI_ALJ_Growth_AsBuilt"), math.floor(tonumber(supplies) or 0),
                    data.settlement[siteId] and J.t("IGUI_ALJ_Growth_PartOf", data.settlement[siteId]) or "")
            end
        end
        return { title = J.t("IGUI_ALJ_Growth_Title"), adminOnly = true, order = 73, lines = lines }
    end,
}

J.on("expeditionReturned", function(event)
    if type(event) ~= "table" or event.siteId == nil then return end
    local data = G.data()
    data.supplies[event.siteId] = (tonumber(data.supplies[event.siteId]) or 0) + (tonumber(event.supplies) or 0)
end)

-- Supplies left in the outpost's crates by players.
J.on("outpostSupplies", function(event)
    if type(event) ~= "table" or event.siteId == nil then return end
    local data = G.data()
    data.supplies[event.siteId] = (tonumber(data.supplies[event.siteId]) or 0) + (tonumber(event.amount) or 0)
end)

-- Moving into ruins: the fence (and crate) are already there.
J.on("homesFounded", function(event)
    if type(event) ~= "table" or event.siteId == nil or (tonumber(event.ruinStage) or 0) <= 0 then return end
    G.data().stage[event.siteId] = math.min(2, math.floor(tonumber(event.ruinStage)))
end)

J.on("homesAnnexed", function(event)
    if type(event) ~= "table" or event.parentId == nil or event.siteId == nil then return end
    local data = G.data()
    local root = data.settlement[event.parentId] or event.parentId
    data.settlement[event.siteId] = root
    data.lastAnnex[root] = J.worldHours()
    G.annexed = event.siteId
    G.metrics.annexed = G.metrics.annexed + 1
end)

if Events ~= nil then
    if Events.OnInitGlobalModData then Events.OnInitGlobalModData.Add(function() G.ready = true end) end
    if Events.EveryHours then
        Events.EveryHours.Add(function()
            if not enabled() or not J.isAuthority() then return end
            local ok, err = pcall(G.tick, J.worldHours())
            if not ok then J.log("growth tick failed: " .. tostring(err)) end
        end)
    end
end

return G
