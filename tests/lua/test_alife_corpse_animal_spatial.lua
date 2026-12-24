-- Regression coverage for indexed CorpseAnimal zombie proximity queries.
-- Run from repository root: lua5.1 tests/lua/test_alife_corpse_animal_spatial.lua

local originalRequire = require
require = function() return true end
ProjectALife = {
    Experiments = { enabled = function() return true end },
}
local CA = dofile("ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Senses/ALifeCorpseAnimal.lua")
require = originalRequire

local function key(x, y, size)
    return math.floor(x / size) * 2097152 + math.floor(y / size)
end

local function buildSnapshot(bodies, cellSize)
    cellSize = cellSize or 8
    local cells = {}
    for index, row in ipairs(bodies) do
        local k = key(row.x, row.y, cellSize)
        local list = cells[k]
        if list == nil then list = {}; cells[k] = list end
        list[#list + 1] = index
    end
    return { bodies = bodies, cells = cells, cellSize = cellSize }
end

-- Match the production Perception.cellOrder result shape and its exact cell lower-bound test.
local function cellOrder(snapshot, ox, oy, oz, range)
    local size = snapshot.cellSize
    local reach = range + 1
    local x1, x2 = math.floor((ox - reach) / size), math.floor((ox + reach) / size)
    local y1, y2 = math.floor((oy - reach) / size), math.floor((oy + reach) / size)
    local result, range2 = {}, range * range
    for cx = x1, x2 do
        local left, right = cx * size, (cx + 1) * size
        local dx = ox < left and left - ox or (ox > right and ox - right or 0)
        local base = cx * 2097152
        for cy = y1, y2 do
            local indices = snapshot.cells[base + cy]
            if indices ~= nil and #indices > 0 then
                local bottom, top = cy * size, (cy + 1) * size
                local dy = oy < bottom and bottom - oy or (oy > top and oy - top or 0)
                if dx * dx + dy * dy <= range2 then
                    result[#result + 1] = { indices = indices }
                end
            end
        end
    end
    return result
end

local perception = { cellOrder = cellOrder }
local bodies = {
    { x = 100, y = 100, z = 0 },
    { x = 101, y = 100, z = 1 },
    { x = 100, y = 101, z = 2 },
    { x = 120, y = 100, z = 0 },
    { x = -8, y = -8, z = 0 },
    { x = 400, y = 400, z = 0 },
}
local snapshot = buildSnapshot(bodies)
local queries = {
    { 100, 100, 0, 100 },
    { 110, 100, 0, 100 },
    { 110, 100, 2, 100 },
    { 100, 100, 3, 100 },
    { 200, 200, 0, 100 },
    { -8, -8, 0, 1 },
    { 399, 400, 0, 1 },
}
for _, q in ipairs(queries) do
    local expected = CA.nearAny(bodies, q[1], q[2], q[3], q[4])
    local actual = CA.nearAnyIndexed(snapshot, q[1], q[2], q[3], q[4], perception)
    assert(actual == expected, "indexed query must match legacy proximity result")
end

-- Deterministic broad fixture: compare indexed and full-scan answers across many positions,
-- including negative coordinates, cell boundaries, and floor differences.
local generated = {}
local seed = 2463534242
local function rand(maximum)
    seed = (seed * 1664525 + 1013904223) % 4294967296
    return seed % maximum
end
for index = 1, 600 do
    generated[index] = {
        x = rand(801) - 400,
        y = rand(801) - 400,
        z = rand(4),
    }
end
local largeSnapshot = buildSnapshot(generated)
for index = 1, 250 do
    local x, y, z = rand(801) - 400, rand(801) - 400, rand(4)
    local limit = ({ 1, 25, 64, 100, 225 })[(index % 5) + 1]
    local expected = CA.nearAny(generated, x, y, z, limit)
    local actual = CA.nearAnyIndexed(largeSnapshot, x, y, z, limit, perception)
    assert(actual == expected, "randomized indexed/full-scan parity failed at query " .. index)
end

-- Unavailable or throwing indexes must request the exact legacy fallback.
assert(CA.nearAnyIndexed(snapshot, 100, 100, 0, 100, {}) == nil,
    "missing cellOrder must request fallback")
assert(CA.nearAnyIndexed(snapshot, 100, 100, 0, 100, {
    cellOrder = function() error("index unavailable") end,
}) == nil, "cellOrder errors must request fallback")

-- A valid empty indexed result is false, not nil: calmAnimal must not repeat the full-body scan.
local actorRows = { { x = 100, y = 100, z = 0 } }
local farBodies = { { x = 500, y = 500, z = 0 } }
local farSnapshot = buildSnapshot(farBodies)
local scanCalls = 0
local originalNearAny = CA.nearAny
CA.nearAny = function(...)
    scanCalls = scanCalls + 1
    return originalNearAny(...)
end
local animal = {
    isWild = function() return false end,
    isDead = function() return false end,
    getX = function() return 100 end,
    getY = function() return 100 end,
    getZ = function() return 0 end,
    getStress = function() return 10 end,
}
CA.calmAnimal(animal, actorRows, farBodies, 100, 1000, farSnapshot, perception)
assert(scanCalls == 1, "only actor proximity should use the full-list scan when indexed bodies return false")
CA.nearAny = originalNearAny

print("PASS: CorpseAnimal indexed proximity matches full scan and safely falls back")
