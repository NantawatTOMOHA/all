require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/TowerWar/ALifeTowerWarData"
require "ProjectALife/TowerWar/ALifeTowerWarPlan"

ProjectALife = ProjectALife or {}

local Stairs = { opTries = 8, metrics = { scans = 0, cut = 0, patched = 0, deferred = 0, skipped = 0 } }
ProjectALife.TowerWarStairs = Stairs

function Stairs.row(f)
    return ProjectALife.TowerWarPlan.floors[f]
end

function Stairs.wanted(f)
    local row = Stairs.row(f)
    return row ~= nil and row.zone ~= nil and f >= ProjectALife.TowerWarData.war.stairsFrom
        and type(row.stairs) == "table" and #row.stairs > 0
end

function Stairs.flightTiles(f)
    local data = ProjectALife.TowerWarData
    local row = Stairs.row(f)
    local out = {}
    if row == nil then return out end
    for _, flight in ipairs(row.stairs or {}) do
        local sprites = flight.north and data.stairSprites.north or data.stairSprites.west
        for level = 0, 2 do
            local x, y = flight.x, flight.y
            if flight.north then y = y - level else x = x - level end
            out[#out + 1] = { x = x, y = y, z = row.z, sprite = sprites[level + 1] }
        end
    end
    return out
end

function Stairs.key(x, y)
    return tostring(x) .. ":" .. tostring(y)
end

function Stairs.plan(f, found)
    local row = Stairs.row(f)
    local ops, spots = {}, {}
    if row == nil or type(found) ~= "table" then return ops, spots end
    local skip = {}
    for _, tile in ipairs(Stairs.flightTiles(f)) do skip[Stairs.key(tile.x, tile.y)] = true end
    for _, spot in ipairs(found) do
        local key = Stairs.key(spot.x, spot.y)
        if skip[key] ~= true then
            skip[key] = true
            spots[#spots + 1] = { x = spot.x, y = spot.y }
        end
    end
    table.sort(spots, function(a, b)
        if a.x ~= b.x then return a.x < b.x end
        return a.y < b.y
    end)
    for _, spot in ipairs(spots) do ops[#ops + 1] = { op = "cut", x = spot.x, y = spot.y, z = row.z } end
    for _, spot in ipairs(spots) do ops[#ops + 1] = { op = "patch", x = spot.x, y = spot.y, z = row.z + 1 } end
    return ops, spots
end

function Stairs.job(f)
    local row = Stairs.row(f)
    local wanted = Stairs.wanted(f)
    return { floor = f, phase = wanted and "check" or "done", y = wanted and row.zone.y1 or 0, found = {}, ops = {}, spots = {},
        cursor = 1, tries = 0, opTries = {}, cut = 0, patched = 0, why = wanted and "pending" or "not_wanted" }
end

function Stairs.ready(f, api)
    for _, tile in ipairs(Stairs.flightTiles(f)) do
        if not api.loaded(tile.x, tile.y, tile.z) then return false, "unloaded" end
        if not api.hasSprite(tile.x, tile.y, tile.z, tile.sprite) then return false, "flight_missing" end
    end
    return true, "ready"
end

function Stairs.playerNear(spots, z, pos, tiles)
    if type(pos) ~= "table" then return false end
    local pz = math.floor(tonumber(pos.z) or 0)
    if pz ~= z and pz ~= z + 1 then return false end
    for _, spot in ipairs(spots) do
        if math.abs((tonumber(pos.x) or 0) - spot.x) <= tiles and math.abs((tonumber(pos.y) or 0) - spot.y) <= tiles then return true end
    end
    return false
end

function Stairs.finish(job, why)
    job.phase, job.why = "done", why
    return 1, true
end

function Stairs.scan(job, api)
    local row, war = Stairs.row(job.floor), ProjectALife.TowerWarData.war
    local zone = row.zone
    local last = math.min(zone.y2, job.y + war.stairsScanRows - 1)
    for y = job.y, last do
        for x = zone.x1, zone.x2 do
            if api.isStairs(x, y, row.z) then job.found[#job.found + 1] = { x = x, y = y } end
        end
    end
    Stairs.metrics.scans = Stairs.metrics.scans + 1
    job.y = last + 1
    if job.y <= zone.y2 then return 1, false end
    job.ops, job.spots = Stairs.plan(job.floor, job.found)
    if #job.spots == 0 then return Stairs.finish(job, "none") end
    if #job.spots > war.stairsMaxTiles then
        Stairs.metrics.skipped = Stairs.metrics.skipped + 1
        return Stairs.finish(job, "too_many")
    end
    job.phase = "cut"
    return 1, false
end

function Stairs.apply(job, op, api)
    if op.op == "cut" then
        local done, why = api.cut(op.x, op.y, op.z)
        if done and why == "cut" then
            job.cut = job.cut + 1
            Stairs.metrics.cut = Stairs.metrics.cut + 1
        end
        return done, why
    end
    local done, why = api.patch(op.x, op.y, op.z)
    if done and why == "patched" then
        job.patched = job.patched + 1
        Stairs.metrics.patched = Stairs.metrics.patched + 1
    end
    return done, why
end

function Stairs.run(job, api, pos)
    if job.phase == "done" then return 0, true end
    local war = ProjectALife.TowerWarData.war
    if job.phase == "check" then
        local ready, why = Stairs.ready(job.floor, api)
        if not ready then
            job.why = why
            Stairs.metrics.deferred = Stairs.metrics.deferred + 1
            if why == "flight_missing" then return Stairs.finish(job, why) end
            return 0, false
        end
        job.phase = "scan"
    end
    if job.phase == "scan" then return Stairs.scan(job, api) end
    local row = Stairs.row(job.floor)
    if Stairs.playerNear(job.spots, row.z, pos, war.stairsPlayerTiles) then
        job.why = "player_near"
        Stairs.metrics.deferred = Stairs.metrics.deferred + 1
        return 0, false
    end
    local ran = 0
    while job.cursor <= #job.ops and ran < war.stairsOpsPerTick do
        local op = job.ops[job.cursor]
        local done, why = Stairs.apply(job, op, api)
        ran = ran + 1
        if done then
            job.cursor = job.cursor + 1
        else
            local tries = (job.opTries[job.cursor] or 0) + 1
            job.opTries[job.cursor] = tries
            if tries < Stairs.opTries then break end
            job.cursor = job.cursor + 1
            Stairs.metrics.skipped = Stairs.metrics.skipped + 1
        end
    end
    if job.cursor > #job.ops then return Stairs.finish(job, "ok") end
    return ran, false
end

function Stairs.stairPart(object)
    if type(object.isStairsObject) == "function" and object:isStairsObject() == true then return true end
    local sprite = type(object.getSprite) == "function" and object:getSprite() or nil
    local name = sprite ~= nil and sprite:getName() or nil
    return type(name) == "string" and string.sub(name, 1, 15) == "fixtures_stairs"
end

function Stairs.adapters()
    local api = {}
    function api.square(x, y, z)
        local found
        pcall(function() found = getCell():getGridSquare(x, y, z) end)
        return found
    end
    function api.loaded(x, y, z)
        return api.square(x, y, z) ~= nil
    end
    function api.hasSprite(x, y, z, sprite)
        local sq = api.square(x, y, z)
        local objects = sq ~= nil and sq:getObjects() or nil
        if objects == nil then return false end
        for index = 0, objects:size() - 1 do
            local object = objects:get(index)
            local texture = object ~= nil and object:getSprite() or nil
            if texture ~= nil and texture:getName() == sprite then return true end
        end
        return false
    end
    function api.isStairs(x, y, z)
        local sq = api.square(x, y, z)
        return sq ~= nil and type(sq.HasStairs) == "function" and sq:HasStairs() == true
    end
    function api.cut(x, y, z)
        local sq = api.square(x, y, z)
        if sq == nil then return false, "unloaded" end
        local objects = sq:getObjects()
        local removed = 0
        for index = objects:size() - 1, 0, -1 do
            local object = objects:get(index)
            if object ~= nil and Stairs.stairPart(object) then
                pcall(function() sq:transmitRemoveItemFromSquare(object) end)
                removed = removed + 1
            end
        end
        if removed > 0 then pcall(function() sq:RecalcAllWithNeighbours(true) end) end
        return true, removed > 0 and "cut" or "absent"
    end
    function api.neighbourFloor(x, y, z)
        for radius = 1, 2 do
            for dx = -radius, radius do
                for dy = -radius, radius do
                    local sq = api.square(x + dx, y + dy, z)
                    local floor = sq ~= nil and sq:getFloor() or nil
                    local sprite = floor ~= nil and floor:getSprite() or nil
                    if sprite ~= nil and not (type(sq.HasStairs) == "function" and sq:HasStairs() == true) then return sprite:getName() end
                end
            end
        end
        return nil
    end
    function api.patch(x, y, z)
        local sq = api.square(x, y, z)
        if sq ~= nil and sq:getFloor() ~= nil then return true, "present" end
        if sq ~= nil and type(sq.HasStairs) == "function" and sq:HasStairs() == true then return true, "stacked" end
        local sprite = api.neighbourFloor(x, y, z)
        if sprite == nil then return true, "no_sprite" end
        if sq == nil then pcall(function() sq = getCell():createNewGridSquare(x, y, z, true) end) end
        local guard = ProjectALife.FloorGuard
        if sq == nil or guard == nil or type(guard.add) ~= "function" then return false, "no_square" end
        local placed = guard.add(sq, sprite, true)
        if placed == nil then return false, "refused" end
        pcall(function() sq:RecalcAllWithNeighbours(true) end)
        return true, "patched"
    end
    return api
end

return Stairs
