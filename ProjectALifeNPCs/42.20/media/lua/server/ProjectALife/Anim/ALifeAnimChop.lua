require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Core/ALifeFloorGuard"

ProjectALife = ProjectALife or {}

local Experiments = ProjectALife.Experiments
local Animations = ProjectALife.Animations

local Chop = {
    state = setmetatable({}, { __mode = "k" }),
    swings = setmetatable({}, { __mode = "k" }),
    bad = setmetatable({}, { __mode = "k" }),
    groups = {},
    felled = {},
    settings = {
        scanRadius = 9, rescanMs = 30000, swingMs = 1100, maxGapMs = 3000,
        swingsToFell = 24, dropLogs = 2, fellPerDay = 1, standOff = 1.3, swingReach = 3.2,
    },
    metrics = { worked = 0, noTree = 0, scans = 0, felled = 0, capped = 0, protected = 0, stuck = 0, multi = 0 },
}
ProjectALife.AnimChop = Chop

function Chop.reset()
    Chop.state = setmetatable({}, { __mode = "k" })
    Chop.swings = setmetatable({}, { __mode = "k" })
    Chop.bad = setmetatable({}, { __mode = "k" })
    Chop.groups, Chop.felled = {}, {}
    Chop.metrics = { worked = 0, noTree = 0, scans = 0, felled = 0, capped = 0, protected = 0, stuck = 0, multi = 0 }
end

function Chop.groupKey(actor)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or {}
    return tostring(memory.groupId or memory.squadId or (type(actor) == "table" and actor.uid) or "solo")
end

function Chop.day()
    if type(getGameTime) ~= "function" then return 0 end
    local time = getGameTime()
    if time == nil or type(time.getWorldAgeHours) ~= "function" then return 0 end
    return math.floor(time:getWorldAgeHours() / 24)
end

function Chop.guarded()
    return Experiments.enabled("crashfix_chop_guard")
end

function Chop.treeValid(tree)
    if tree == nil or type(tree.getObjectIndex) ~= "function" then return false end
    if Chop.bad[tree] == true then return false end
    local ok, index = pcall(tree.getObjectIndex, tree)
    return ok and tonumber(index) ~= nil and index >= 0 and tree:getSquare() ~= nil
end

function Chop.treeOnSquare(square)
    local objects = square ~= nil and square:getObjects() or nil
    if objects == nil then return nil end
    for index = 0, objects:size() - 1 do
        local object = objects:get(index)
        if instanceof(object, "IsoTree") and not (Chop.bad[object] == true and Chop.guarded()) then return object end
    end
    return nil
end

function Chop.scan(x, y, z)
    if type(getCell) ~= "function" then return nil end
    local cell = getCell()
    if cell == nil then return nil end
    Chop.metrics.scans = Chop.metrics.scans + 1
    local radius = Chop.settings.scanRadius
    local cx, cy = math.floor(x), math.floor(y)
    local best, bestGap
    for dx = -radius, radius do
        for dy = -radius, radius do
            local square = cell:getGridSquare(cx + dx, cy + dy, z)
            if square ~= nil then
                local tree = Chop.treeOnSquare(square)
                if tree ~= nil then
                    local gap = dx * dx + dy * dy
                    if bestGap == nil or gap < bestGap then best, bestGap = tree, gap end
                end
            end
        end
    end
    return best
end

function Chop.capped(key)
    local row = Chop.felled[key]
    return row ~= nil and row.day == Chop.day() and row.count >= Chop.settings.fellPerDay
end

function Chop.treeFor(key, spot, now)
    local group = Chop.groups[key]
    if group ~= nil and group.tree ~= nil and Chop.treeValid(group.tree) then return group.tree end
    if group ~= nil and now < group.nextScanMs then return nil end
    group = group or {}
    group.tree = Chop.scan(spot.x, spot.y, tonumber(spot.z) or 0)
    group.nextScanMs = now + Chop.settings.rescanMs
    Chop.groups[key] = group
    return group.tree
end

function Chop.station(actor, shell, spot, station, now)
    if shell == nil or type(spot) ~= "table" or not Experiments.enabled("anim_chop") then return nil end
    now = tonumber(now) or 0
    local key = Chop.groupKey(actor)
    if Chop.capped(key) then return nil end
    local tree = Chop.treeFor(key, spot, now)
    if tree == nil then return nil end
    local square = tree:getSquare()
    local tx, ty = square:getX() + 0.5, square:getY() + 0.5
    local dx, dy = (tonumber(spot.x) or tx) - tx, (tonumber(spot.y) or ty) - ty
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.01 then return nil end
    local off = Chop.settings.standOff
    return { x = tx + dx / length * off, y = ty + dy / length * off, z = tonumber(station.z) or 0 }
end

function Chop.stuck(square, tree)
    local objects = square:getObjects()
    if objects ~= nil and type(objects.contains) == "function" then return objects:contains(tree) == true end
    return Chop.treeValid(tree)
end

function Chop.fell(key, tree)
    local square = tree:getSquare()
    if square == nil then return false end
    if type(SafeHouse) == "table" and type(SafeHouse.getSafeHouse) == "function"
            and SafeHouse.getSafeHouse(square) ~= nil then
        Chop.metrics.protected = Chop.metrics.protected + 1
        Chop.felled[key] = { day = Chop.day(), count = Chop.settings.fellPerDay }
        return false
    end
    local guarded = Chop.guarded()
    if guarded and Chop.bad[tree] == true then
        Chop.groups[key] = nil
        return false
    end
    if guarded and ProjectALife.FloorGuard.multi(tree) then
        Chop.bad[tree] = true
        Chop.metrics.multi = Chop.metrics.multi + 1
        Chop.felled[key] = { day = Chop.day(), count = Chop.settings.fellPerDay }
        Chop.groups[key] = nil
        return false
    end
    square:transmitRemoveItemFromSquare(tree)
    if guarded and Chop.stuck(square, tree) then
        Chop.bad[tree] = true
        Chop.metrics.stuck = Chop.metrics.stuck + 1
        Chop.felled[key] = { day = Chop.day(), count = Chop.settings.fellPerDay }
        Chop.groups[key] = nil
        return false
    end
    for _ = 1, Chop.settings.dropLogs do
        pcall(square.AddWorldInventoryItem, square, "Base.Log", 0.5, 0.5, 0)
    end
    local day = Chop.day()
    local row = Chop.felled[key]
    if row == nil or row.day ~= day then
        row = { day = day, count = 0 }
        Chop.felled[key] = row
    end
    row.count = row.count + 1
    Chop.groups[key] = nil
    Chop.swings[tree] = nil
    Chop.metrics.felled = Chop.metrics.felled + 1
    return true
end

function Chop.work(actor, shell, spot, now)
    if shell == nil or type(spot) ~= "table" or not Experiments.enabled("anim_chop") then return nil end
    now = tonumber(now) or 0
    local key = Chop.groupKey(actor)
    local tree = not Chop.capped(key) and Chop.treeFor(key, spot, now) or nil
    if tree == nil then
        Chop.metrics.noTree = Chop.metrics.noTree + 1
        return nil
    end
    local square = tree:getSquare()
    local tx, ty = square:getX() + 0.5, square:getY() + 0.5
    local dx, dy = shell:getX() - tx, shell:getY() - ty
    if dx * dx + dy * dy > Chop.settings.swingReach * Chop.settings.swingReach then return nil end
    local fence = ProjectALife.AIFence
    if fence ~= nil and type(fence.faceAimPoint) == "function" then fence.faceAimPoint(shell, tx, ty, now) end
    if Animations.apply(shell, "chop_wood") ~= true then return nil end
    local state = Chop.state[shell]
    if state == nil then
        state = { lastMs = now }
        Chop.state[shell] = state
    end
    local gap = math.min(Chop.settings.maxGapMs, math.max(0, now - state.lastMs))
    state.lastMs = now
    local total = (Chop.swings[tree] or 0) + gap / Chop.settings.swingMs
    Chop.swings[tree] = total
    Chop.metrics.worked = Chop.metrics.worked + 1
    if total >= Chop.settings.swingsToFell and Experiments.enabled("anim_chop_fell")
            and not (type(isClient) == "function" and isClient()) then
        if not pcall(Chop.fell, key, tree) then
            Chop.groups[key] = nil
            if Chop.guarded() then Chop.bad[tree] = true end
        end
    end
    return true
end

function Chop.forget(shell)
    if shell ~= nil then Chop.state[shell] = nil end
end

return Chop
