local originalRequire = require
require = function() return true end
ProjectALife = {}

local ok, Perception = pcall(dofile,
    "ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Senses/ALifePerception.lua")
require = originalRequire
if not ok then error(Perception) end
Perception = ProjectALife.Perception or Perception

assert(type(Perception.cellOrder) == "function", "production cellOrder must load")
assert(type(Perception.shortlistZombieRows) == "function",
    "production exact nearest shortlist helper must load")

assert(type(Perception.shouldExpandZombieCandidates) == "function",
    "production ignored-candidate expansion guard must load")
assert(Perception.shouldExpandZombieCandidates(48, 48, 3000, 0, 12, false) == true,
    "a fully rejected nearest batch must expand so a valid farther threat is not hidden")
assert(Perception.shouldExpandZombieCandidates(48, 48, 3000, 11, 12, false) == true,
    "expand while the LOS budget still has room")
assert(Perception.shouldExpandZombieCandidates(48, 48, 3000, 12, 12, false) == false,
    "do not expand after the existing LOS attempt budget is exhausted")
assert(Perception.shouldExpandZombieCandidates(47, 48, 3000, 0, 12, false) == false,
    "a short result means the full in-range set was already returned")
assert(Perception.shouldExpandZombieCandidates(48, 48, 48, 0, 12, false) == false,
    "do not expand when the shortlist already covers the complete snapshot")
assert(Perception.shouldExpandZombieCandidates(48, 48, 3000, 0, 12, true) == false,
    "legacy picker uses the full candidate set up front for danger-ring parity")

Perception.cellSize = 8
Perception.cellLimit = 10000000

-- A dense 3,000-zombie disk: all bodies are inside the NPC awareness radius,
-- but the nearest 48 occupy only a small fraction of the indexed cells.
local snapshot = { bodies = {} }
for index = 1, 3000 do
    local angle = index * 2.399963229728653
    local radius = 60 * math.sqrt(index / 3000)
    snapshot.bodies[index] = {
        body = { id = index },
        x = math.cos(angle) * radius,
        y = math.sin(angle) * radius,
        z = 0,
    }
end

assert(Perception.buildCells(snapshot) ~= nil, "dense snapshot must build its spatial cells")
local shortlist, count, stats = Perception.shortlistZombieRows(
    snapshot, 0, 0, 0, 64, 48, { shortlist = {} }, nil, false, true)

-- Brute-force oracle: exact nearest 48, with snapshot order as a stable tie-break.
local reference = {}
for index, sampled in ipairs(snapshot.bodies) do
    local distance = sampled.x * sampled.x + sampled.y * sampled.y + sampled.z * sampled.z
    if distance <= 64 * 64 then
        reference[#reference + 1] = { index = index, flat = distance }
    end
end
table.sort(reference, function(a, b)
    if a.flat ~= b.flat then return a.flat < b.flat end
    return a.index < b.index
end)

assert(count == 48 and #reference >= 48, "dense scan must retain exactly 48 nearest candidates")
for slot = 1, 48 do
    if shortlist[slot].index ~= reference[slot].index then
        print("nearest mismatch slot=" .. tostring(slot)
            .. " got=" .. tostring(shortlist[slot].index)
            .. " expected=" .. tostring(reference[slot].index)
            .. " gotDistance=" .. tostring(shortlist[slot].flat)
            .. " expectedDistance=" .. tostring(reference[slot].flat)
            .. " visited=" .. tostring(stats.visited)
            .. " cells=" .. tostring(stats.cellsVisited))
        for show = 1, 10 do
            print("candidate " .. tostring(show)
                .. " got=" .. tostring(shortlist[show].index) .. "/" .. tostring(shortlist[show].flat)
                .. " expected=" .. tostring(reference[show].index) .. "/" .. tostring(reference[show].flat))
        end
    end
    assert(shortlist[slot].index == reference[slot].index,
        "cell pruning changed exact nearest-candidate order at slot " .. tostring(slot))
    assert(shortlist[slot].flat == reference[slot].flat,
        "cell pruning changed candidate distance at slot " .. tostring(slot))
end
assert(stats.indexed == true, "dense horde must use the spatial index")
assert(stats.earlyStop == true, "nearest-cell scan must stop once remaining cells cannot beat candidate 48")
assert(stats.visited < 1000,
    "dense 3,000-zombie query should inspect fewer than 1,000 bodies; visited=" .. tostring(stats.visited))
local allCells = Perception.cellOrder(snapshot, 0, 0, 0, 64)
assert(stats.cellsVisited < #allCells,
    "query must stop before visiting every in-range cell")

-- Invalid spatial coordinates retain the exact full-scan fallback.
local fallbackSnapshot = { bodies = snapshot.bodies, cellsOff = true }
local fallback, fallbackCount, fallbackStats = Perception.shortlistZombieRows(
    fallbackSnapshot, 0, 0, 0, 64, 48, { shortlist = {} }, nil, false, true)
assert(fallbackCount == 48 and fallbackStats.indexed == false,
    "invalid cell index must safely fall back to the complete snapshot")
assert(fallbackStats.visited == 3000,
    "fallback must account for every body instead of silently dropping threats")
for slot = 1, 48 do
    assert(fallback[slot].index == reference[slot].index,
        "fallback must preserve exact nearest-candidate order")
end

-- A partial snapshot must never expose a seemingly-valid but incomplete cell index.
local incompleteSnapshot = {
    bodies = snapshot.bodies,
    cells = snapshot.cells,
    complete = false,
}
assert(Perception.cellOrder(incompleteSnapshot, 0, 0, 0, 64) == nil,
    "incomplete snapshots must disable spatial-cell queries")
local incompleteRows, incompleteCount, incompleteStats = Perception.shortlistZombieRows(
    incompleteSnapshot, 0, 0, 0, 64, 48, { shortlist = {} }, nil, false, true)
assert(incompleteStats.indexed == false and incompleteStats.visited == 3000 and incompleteCount == 48,
    "incomplete snapshots must use the complete-snapshot fallback path")

-- Snapshot building is protected against Java list failures. If a body throws during
-- sampling, the returned snapshot must be marked incomplete and its cells disabled.
local oldGetCell, oldGetTimestampMs = getCell, getTimestampMs
local brokenBody = { getX = function() error("synthetic Java body failure") end }
local brokenList = {
    size = function() return 1 end,
    get = function() return brokenBody end,
}
local brokenCell = { getZombieList = function() return brokenList end }
getCell = function() return brokenCell end
getTimestampMs = function() return 1000 end
Perception.zombieSnapshot = nil
local partial = Perception.snapshotFor(1000)
assert(type(partial) == "table" and partial.complete == false,
    "a failed protected scan must be marked incomplete")
assert(Perception.cellOrder(partial, 0, 0, 0, 64) == nil,
    "a partial scan must not publish its partial spatial cells")
getCell, getTimestampMs = oldGetCell, oldGetTimestampMs
Perception.zombieSnapshot = nil

-- Equal-distance candidates in different cells must use the original snapshot
-- index as a deterministic tie-break even when the farther cell is visited first.
local tieSnapshot = { bodies = {} }
tieSnapshot.bodies[1] = { body = { id = 1 }, x = 1, y = 0, z = 0 }
tieSnapshot.bodies[2] = { body = { id = 2 }, x = -1, y = 0, z = 0 }
for index = 3, 402 do
    tieSnapshot.bodies[index] = {
        body = { id = index }, x = 1000 + index, y = 1000, z = 0,
    }
end
assert(Perception.buildCells(tieSnapshot) ~= nil, "tie fixture must build cells")
local tied, tiedCount, tieStats = Perception.shortlistZombieRows(
    tieSnapshot, 0, 0, 0, 2, 1, { shortlist = {} }, nil, false, true)
assert(tieStats.indexed == true and tiedCount == 1 and tied[1].index == 1,
    "equal-distance nearest candidate must preserve the earlier snapshot index")

print("ALifePerception exact nearest-cell regression passed; dense visited="
    .. tostring(stats.visited) .. "/" .. tostring(stats.total)
    .. " (" .. tostring(math.floor((1 - stats.visited / stats.total) * 100 + 0.5)) .. "% fewer body visits)")
