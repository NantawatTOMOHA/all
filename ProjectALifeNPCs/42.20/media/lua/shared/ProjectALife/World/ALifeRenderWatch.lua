require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeDiagGate"
ProjectALife = ProjectALife or {}

if ProjectALife.RenderWatch ~= nil then return ProjectALife.RenderWatch end

local Watch = {
    radius = 28,
    levels = 3,
    batch = 30,
    every = 20,
    maxHits = 4,
    maxFaults = 3,
    cursor = 0,
    seen = {},
    stopped = false,
    last = "none",
    metrics = { passes = 0, checked = 0, empty = 0, noChunk = 0, mismatches = 0, reported = 0, faults = 0, deep = 0 },
}
ProjectALife.RenderWatch = Watch

function Watch.rowOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("perferr_render_watch") == true
end

function Watch.enabled()
    return Watch.rowOn() and (ProjectALife.DiagGate == nil or ProjectALife.DiagGate.on() == true)
end

function Watch.total()
    local side = Watch.radius * 2 + 1
    return side * side * Watch.levels
end

function Watch.slot(index, px, py, pz)
    local side = Watch.radius * 2 + 1
    local zi = index % Watch.levels
    local rest = (index - zi) / Watch.levels
    local dx = rest % side
    local dy = (rest - dx) / side
    return px - Watch.radius + math.floor(dx), py - Watch.radius + math.floor(dy), pz - zi
end

function Watch.check(cell, x, y, z)
    local square = cell:getGridSquare(x, y, z)
    local metrics = Watch.metrics
    if square == nil then
        metrics.empty = metrics.empty + 1
        return nil, nil
    end
    metrics.checked = metrics.checked + 1
    if square:getX() ~= x or square:getY() ~= y or square:getZ() ~= z then return "slot_xy", square end
    local own = square:getChunk()
    if own == nil then
        metrics.noChunk = metrics.noChunk + 1
        return nil, square
    end
    local expect = cell:getChunkForGridSquare(x, y, z)
    if expect ~= nil and expect ~= own then return "chunk_differs", square end
    return nil, square
end

function Watch.describe(square)
    local parts = {}
    local objects = type(square.getObjects) == "function" and square:getObjects() or nil
    local count = objects ~= nil and objects:size() or 0
    for index = 0, math.min(count, 5) - 1 do
        local object = objects:get(index)
        local name = nil
        if object ~= nil and type(object.getSprite) == "function" then
            local sprite = object:getSprite()
            if sprite ~= nil and type(sprite.getName) == "function" then name = sprite:getName() end
        end
        if name == nil and object ~= nil and type(object.getObjectName) == "function" then name = object:getObjectName() end
        parts[#parts + 1] = tostring(name)
    end
    local moving, bodies = 0, 0
    if type(square.getMovingObjects) == "function" then
        local list = square:getMovingObjects()
        moving = list ~= nil and list:size() or 0
    end
    if type(square.getStaticMovingObjects) == "function" then
        local list = square:getStaticMovingObjects()
        bodies = list ~= nil and list:size() or 0
    end
    local vehicle = type(square.getVehicleContainer) == "function" and square:getVehicleContainer() ~= nil
    return "objects=" .. count .. " [" .. table.concat(parts, ",") .. "] moving=" .. moving .. " bodies=" .. bodies
        .. " vehicle=" .. tostring(vehicle)
end

function Watch.report(square, x, y, z, reason)
    local metrics = Watch.metrics
    metrics.mismatches = metrics.mismatches + 1
    local key = x .. "," .. y .. "," .. z
    if Watch.seen[key] then return false end
    Watch.seen[key] = true
    metrics.reported = metrics.reported + 1
    Watch.last = reason .. "@" .. key
    local text = "[ALIFE-RENDER] square mismatch " .. reason .. " slot=" .. key .. " squareAt=" .. tostring(square:getX())
        .. "," .. tostring(square:getY()) .. "," .. tostring(square:getZ()) .. " " .. Watch.describe(square)
    if type(print) == "function" then print(text) end
    if metrics.reported >= Watch.maxHits then
        Watch.stopped = true
        if type(print) == "function" then print("[ALIFE-RENDER] watch stopped after " .. metrics.reported .. " reports") end
    end
    return true
end

function Watch.sweep(cell, px, py, pz, count)
    local total = Watch.total()
    for _ = 1, count do
        local index = Watch.cursor
        Watch.cursor = (index + 1) % total
        local x, y, z = Watch.slot(index, px, py, pz)
        if z >= 0 then
            local reason, square = Watch.check(cell, x, y, z)
            if reason ~= nil then
                Watch.report(square, x, y, z, reason)
                if Watch.stopped then break end
            end
        end
    end
    Watch.metrics.passes = Watch.metrics.passes + 1
end

function Watch.around()
    if type(getPlayer) ~= "function" or type(getCell) ~= "function" then return nil end
    local player, cell = getPlayer(), getCell()
    if player == nil or cell == nil then return nil end
    return cell, math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
end

Watch.slowEvery = 3
Watch.beat = 0

function Watch.slow()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("perfe_render_watch_slow") == true
end

function Watch.tick()
    if Watch.stopped then return end
    local beat = Watch.beat + 1
    if beat < Watch.slowEvery and Watch.slow() then
        Watch.beat = beat
        return
    end
    Watch.beat = 0
    if not Watch.enabled() then return end
    local cell, px, py, pz = Watch.around()
    if cell == nil then return end
    local ok = pcall(Watch.sweep, cell, px, py, pz, Watch.batch)
    if not ok then
        Watch.metrics.faults = Watch.metrics.faults + 1
        if Watch.metrics.faults >= Watch.maxFaults then Watch.stopped = true end
    end
end

function Watch.deep()
    if not Watch.rowOn() then return false end
    local cell, px, py, pz = Watch.around()
    if cell == nil then return false end
    Watch.metrics.deep = Watch.metrics.deep + 1
    local ok = pcall(Watch.sweep, cell, px, py, pz, Watch.total())
    if not ok then Watch.metrics.faults = Watch.metrics.faults + 1 end
    return ok
end

function Watch.reset()
    Watch.seen, Watch.stopped, Watch.cursor, Watch.last = {}, false, 0, "none"
    Watch.metrics.reported, Watch.metrics.faults = 0, 0
end

function Watch.qaLine(deep)
    if deep == true then Watch.deep() end
    local m = Watch.metrics
    return "RenderWatch on=" .. tostring(Watch.enabled()) .. " stopped=" .. tostring(Watch.stopped) .. " passes=" .. m.passes
        .. " checked=" .. m.checked .. " empty=" .. m.empty .. " noChunk=" .. m.noChunk .. " mismatches=" .. m.mismatches
        .. " reported=" .. m.reported .. " deep=" .. m.deep .. " faults=" .. m.faults .. " last=" .. Watch.last
end

ProjectALife.Handlers.add("OnTick", "ALifeRenderWatch", Watch.tick, { every = Watch.every })

return Watch
