require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/TowerWar/ALifeTowerWarData"
require "ProjectALife/TowerWar/ALifeTowerWarPlan"

ProjectALife = ProjectALife or {}

local Build = { metrics = { ops = 0, stairs = 0, holes = 0, sand = 0, doors = 0, windows = 0, skipped = 0, deferred = 0, floors = 0 } }
ProjectALife.TowerWarBuild = Build

function Build.ops(f)
    local data = ProjectALife.TowerWarData
    local row = ProjectALife.TowerWarPlan.floors[f]
    local out = {}
    if row == nil or row.zone == nil then return out end
    local z = row.z
    for _, flight in ipairs(row.stairs or {}) do
        local sprites = flight.north and data.stairSprites.north or data.stairSprites.west
        for level = 0, 2 do
            local x, y = flight.x, flight.y
            if flight.north then y = y - level else x = x - level end
            out[#out + 1] = { op = "hole", x = x, y = y, z = z + 1 }
            out[#out + 1] = { op = "stairs", x = x, y = y, z = z, sprite = sprites[level + 1], north = flight.north, level = level }
        end
    end
    for _, spot in ipairs(row.sandbags or {}) do
        for i = 0, 2 do
            out[#out + 1] = { op = "sand", x = spot[1] + i, y = spot[2], z = z, sprite = data.stairSprites.sandbag, north = true }
        end
    end
    for _, spot in ipairs(row.doors or {}) do out[#out + 1] = { op = "door", x = spot[1], y = spot[2], z = z } end
    for _, spot in ipairs(row.windows or {}) do out[#out + 1] = { op = "window", x = spot[1], y = spot[2], z = z } end
    return out
end

function Build.exec(op, api)
    if op.op == "hole" then
        local done, why = api.removeFloor(op.x, op.y, op.z)
        if done then Build.metrics.holes = Build.metrics.holes + 1 end
        return done, why
    elseif op.op == "stairs" then
        if api.hasSprite(op.x, op.y, op.z, op.sprite) then return true, "present" end
        local done, why = api.stairs(op.x, op.y, op.z, op.sprite, op.north, op.level)
        if done then Build.metrics.stairs = Build.metrics.stairs + 1 end
        return done, why
    elseif op.op == "sand" then
        if api.hasSprite(op.x, op.y, op.z, op.sprite) then return true, "present" end
        local done, why = api.thumpable(op.x, op.y, op.z, op.sprite, op.north)
        if done then Build.metrics.sand = Build.metrics.sand + 1 end
        return done, why
    elseif op.op == "door" then
        local done, why = api.door(op.x, op.y, op.z, ProjectALife.TowerWarData.n.planks)
        if done then Build.metrics.doors = Build.metrics.doors + 1 end
        return done, why
    elseif op.op == "window" then
        local done, why = api.window(op.x, op.y, op.z, ProjectALife.TowerWarData.n.planks)
        if done then Build.metrics.windows = Build.metrics.windows + 1 end
        return done, why
    end
    return true, "unknown"
end

function Build.job(f)
    return { floor = f, ops = Build.ops(f), cursor = 1, tries = {}, done = false, failed = 0 }
end

function Build.run(job, api, maxOps, budgetMs)
    if job.done then return 0, true end
    local began = api.nowMs()
    local ran = 0
    local limit = ProjectALife.TowerWarData.n.buildTriesPerOp
    while job.cursor <= #job.ops and ran < maxOps do
        local op = job.ops[job.cursor]
        local done, why = api.guard(Build.exec, op, api)
        ran = ran + 1
        Build.metrics.ops = Build.metrics.ops + 1
        if done then
            job.cursor = job.cursor + 1
        else
            local tries = (job.tries[job.cursor] or 0) + 1
            job.tries[job.cursor] = tries
            if tries >= limit then
                job.cursor = job.cursor + 1
                job.failed = job.failed + 1
                Build.metrics.skipped = Build.metrics.skipped + 1
            else
                Build.metrics.deferred = Build.metrics.deferred + 1
                break
            end
        end
        if api.nowMs() - began >= budgetMs then break end
    end
    if job.cursor > #job.ops then
        job.done = true
        Build.metrics.floors = Build.metrics.floors + 1
    end
    return ran, job.done
end

function Build.adapters()
    local api = {}
    function api.nowMs()
        if type(getTimestampMs) == "function" then return getTimestampMs() end
        return math.floor(os.time() * 1000)
    end
    function api.guard(fn, a, b)
        local ok, done, why = pcall(fn, a, b)
        if not ok then return false, "error" end
        return done, why
    end
    local function square(x, y, z)
        local found
        pcall(function() found = getCell():getGridSquare(x, y, z) end)
        return found
    end
    function api.removeFloor(x, y, z)
        local sq = square(x, y, z)
        if sq == nil then return false, "unloaded" end
        local floor = sq:getFloor()
        if floor == nil then return true, "open" end
        pcall(function() sq:transmitRemoveItemFromSquare(floor) end)
        if sq:getFloor() ~= nil then pcall(function() sq:RemoveTileObject(floor) end) end
        pcall(function() sq:RecalcAllWithNeighbours(true) end)
        return sq:getFloor() == nil, "removed"
    end
    function api.hasSprite(x, y, z, sprite)
        local sq = square(x, y, z)
        local objects = sq ~= nil and sq:getObjects() or nil
        if objects == nil then return false end
        for index = 0, objects:size() - 1 do
            local object = objects:get(index)
            local texture = object ~= nil and object:getSprite() or nil
            if texture ~= nil and texture:getName() == sprite then return true end
        end
        return false
    end
    local function builder()
        return ProjectALife.OutpostBuilder
    end
    function api.stairs(x, y, z, sprite, north, level)
        local b = builder()
        if b == nil or square(x, y, z) == nil then return false, "unloaded" end
        return b.placeStairs(x, y, z, sprite, north, level) ~= nil, "stairs"
    end
    function api.thumpable(x, y, z, sprite, north)
        local b = builder()
        if b == nil or square(x, y, z) == nil then return false, "unloaded" end
        return b.placeThumpable(x, y, z, sprite, north) ~= nil, "thumpable"
    end
    function api.door(x, y, z, planks)
        local b = builder()
        if b == nil or square(x, y, z) == nil then return false, "unloaded" end
        local done = b.barricadeDoor(x, y, z, planks, nil)
        return true, done and "boarded" or "none"
    end
    function api.window(x, y, z, planks)
        local b = builder()
        if b == nil or square(x, y, z) == nil then return false, "unloaded" end
        local done = b.barricadeWindow(x, y, z, planks, "wood", nil)
        return true, done and "boarded" or "none"
    end
    return api
end

return Build
