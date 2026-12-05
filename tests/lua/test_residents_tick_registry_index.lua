-- Regression tests for the Residents per-tick ActorRegistry index.
-- The production R.residents / R.applyPending / R.tick functions are extracted from
-- Server.lua so the test exercises the actual implementations, not copied test logic.

local serverPath = "ProjectALifeJimmy/42/media/lua/server/ProjectALifeJimmy/Features/Residents/Server.lua"
local file = assert(io.open(serverPath, "r"))
local source = file:read("*a")
file:close()

local function extract(startMarker, endMarker)
    local first = assert(source:find(startMarker, 1, true), "missing production marker: " .. startMarker)
    local last = assert(source:find(endMarker, first, true), "missing production end marker: " .. endMarker)
    return source:sub(first, last - 1)
end

local function residentOf(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    return memory and type(memory.jimmyResident) == "table" and memory.jimmyResident or nil
end

local current = {
    a2 = { uid = "a2", lifecycle = "active", revision = 2, memory = { jimmyResident = { baseId = "A", index = 2 } } },
    a1 = { uid = "a1", lifecycle = "active", revision = 1, memory = { jimmyResident = { baseId = "A", index = 1 } } },
    dead = { uid = "dead", lifecycle = "dead", revision = 1, memory = { jimmyResident = { baseId = "A", index = 0 } } },
    moved = { uid = "moved", lifecycle = "active", revision = 3, memory = { jimmyResident = { baseId = "B", index = 0 } } },
}
local eachCalls, readCalls = 0, 0
local registry = {
    each = function(callback)
        eachCalls = eachCalls + 1
        for _, record in pairs(current) do callback(record) end
    end,
    read = function(uid)
        readCalls = readCalls + 1
        return current[uid]
    end,
}
ProjectALife = { ActorRegistry = registry }
R = { residentOf = residentOf, pending = {} }
local function actors() return ProjectALife and ProjectALife.ActorRegistry end

local residentsSource = extract(
    "function R.residents(baseId)",
    "\n\n-- The base's crew")
local residentsChunk, residentsError = loadstring(
    "local function actors() return ProjectALife and ProjectALife.ActorRegistry end\n"
        .. residentsSource .. "\nreturn R.residents",
    "@production-R.residents")
assert(residentsChunk ~= nil, "production R.residents must compile: " .. tostring(residentsError))
local residents = residentsChunk()

-- No tick index: preserve the legacy full-registry fallback and stable ordering.
eachCalls, readCalls = 0, 0
local fallback = residents("A")
assert(eachCalls == 1 and readCalls == 0, "outside a tick, R.residents must retain the registry.each fallback")
assert(#fallback == 2 and fallback[1].uid == "a1" and fallback[2].uid == "a2",
    "fallback results must exclude dead/moved records and preserve resident-index ordering")

-- With a tick index, no full traversal is allowed. Each UID is re-read so updates made
-- earlier in the same tick are visible and stale/dead/moved records are rejected.
R.tickResidentIds = { A = { "a2", "a1", "dead", "moved", "missing" } }
eachCalls, readCalls = 0, 0
current.a2.memory.jimmyResident.index = 4 -- fresh value differs from the original index
local indexed = residents("A")
assert(eachCalls == 0 and readCalls == 5, "indexed R.residents must use read(uid), never each()")
assert(#indexed == 2 and indexed[1].uid == "a1" and indexed[2].uid == "a2",
    "indexed results must re-read fresh records, reject dead/moved/missing UIDs, and sort by current index")

-- Extract the production pending-conversion function. A successful conversion adds its
-- UID to the active index only after the live record proves it belongs to that base.
local applySource = extract("function R.applyPending(nowMs)", "\n\n-- Is the crew allied with this player?")
local function convert(uid, entry)
    if entry.convert ~= true then return false end
    current[uid] = {
        uid = uid, lifecycle = "active", revision = 1,
        memory = { jimmyResident = { baseId = entry.baseId, index = entry.index } },
    }
    return true
end
local applyChunk, applyError = loadstring(
    "local function actors() return ProjectALife and ProjectALife.ActorRegistry end\n"
        .. "local function convert(uid, entry) return _TEST_CONVERT(uid, entry) end\n"
        .. applySource .. "\nreturn R.applyPending",
    "@production-R.applyPending")
assert(applyChunk ~= nil, "production R.applyPending must compile: " .. tostring(applyError))
-- The extracted function has a local convert; supply the controlled conversion through a temporary global.
_TEST_CONVERT = convert
local applyPending = applyChunk()
R.tickResidentIds = { A = { "a1" } }
R.tickResidentSeen = { A = { a1 = true } }
R.pending = {
    new = { baseId = "A", index = 3, convert = true, untilMs = 100 },
    expired = { baseId = "A", index = 4, convert = false, untilMs = 0 },
}
applyPending(10)
_TEST_CONVERT = nil
assert(R.pending.new == nil and R.pending.expired == nil, "converted and expired pending rows must be cleared")
assert(#R.tickResidentIds.A == 2 and R.tickResidentIds.A[2] == "new",
    "a newly converted resident must be appended to the active base index")
assert(R.tickResidentSeen.A.new == true, "the membership set must be updated with appended UIDs")
assert(#residents("A") == 3,
    "R.residents must include the converted resident in the same tick")
assert(R.tickResidentIds.A[1] == "a1" and R.tickResidentIds.A[2] == "new",
    "an existing UID must not be duplicated when pending conversions are appended")

-- The one-time own-people repair must also avoid a registry scan per base.
local repairSource = extract("function R.repairOwn()", "\n\nlocal function tickBody(hours)")
assert(not repairSource:find("R.residents(", 1, true),
    "R.repairOwn must not call the full-scan R.residents reader per base")
local _, repairScans = repairSource:gsub("pcall%(reg%.each", "")
assert(repairScans == 1, "R.repairOwn must build all base lists with exactly one registry traversal")

-- The tick wrapper must clear its temporary index even if a subsystem throws.
local wrapperSource = extract("function R.tick(hours)", "\n\nJ.on(\"basePostsChanged\"")
local wrapperChunk, wrapperError = loadstring(
    "local function tickBody(hours) error('simulated subsystem fault') end\\n"
        .. wrapperSource .. "\\nreturn R.tick",
    "@production-R.tick")
assert(wrapperChunk ~= nil, "production R.tick wrapper must compile: " .. tostring(wrapperError))
R.tickResidentIds, R.tickResidentSeen = { A = {} }, { A = {} }
local tick = wrapperChunk()
local ok = pcall(tick, 123)
assert(not ok and R.tickResidentIds == nil and R.tickResidentSeen == nil,
    "R.tick must clear temporary index state after an exception")

print("Residents tick registry-index regression passed")
