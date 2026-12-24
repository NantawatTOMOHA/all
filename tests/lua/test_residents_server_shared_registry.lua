-- Regression coverage for the ProjectALifeJimmy Residents server-tick registry pass.
-- Run from repository root: lua5.1 tests/lua/test_residents_server_shared_registry.lua

local ResidentLists = dofile(
    "ProjectALifeJimmy/42/media/lua/server/ProjectALifeJimmy/Features/Residents/ResidentLists.lua")

local bases = {
    { id = "base-a", siteId = "site-a" },
    { id = "base-b", siteId = "site-b" },
    { id = "base-empty", siteId = "site-empty" },
    { id = "inactive", siteId = nil },
}
local records = {
    { uid = "a-3", lifecycle = "active", resident = { baseId = "base-a", index = 3 } },
    { uid = "b-2", lifecycle = "active", resident = { baseId = "base-b", index = 2 } },
    { uid = "a-1", lifecycle = "active", resident = { baseId = "base-a", index = 1 } },
    { uid = "a-dead", lifecycle = "dead", resident = { baseId = "base-a", index = 0 } },
    { uid = "other", lifecycle = "active", resident = { baseId = "not-managed", index = 1 } },
    { uid = "no-resident", lifecycle = "active" },
}
local visits = 0
local registry = {
    each = function(callback)
        visits = visits + 1
        for _, record in ipairs(records) do callback(record) end
    end,
}
local residentOf = function(record) return record.resident end
local function legacy(baseId)
    local out = {}
    for _, record in ipairs(records) do
        local resident = residentOf(record)
        if resident and resident.baseId == baseId and record.lifecycle ~= "dead" then
            out[#out + 1] = record
        end
    end
    table.sort(out, function(a, b) return residentOf(a).index < residentOf(b).index end)
    return out
end

local lists, stats = ResidentLists.byBase(bases, registry, residentOf, legacy, false)
assert(visits == 1, "all active bases must share exactly one ActorRegistry traversal")
assert(stats.activeBases == 3, "only bases with a siteId are indexed")
assert(#lists["base-a"] == 2 and lists["base-a"][1].uid == "a-1" and lists["base-a"][2].uid == "a-3",
    "base-a membership and legacy index ordering must match")
assert(#lists["base-b"] == 1 and lists["base-b"][1].uid == "b-2", "base-b membership")
assert(#lists["base-empty"] == 0, "empty active base must have an empty list")

-- If the shared traversal fails, the compatibility reader must rebuild every base list.
local fallbackCalls = 0
local fallbackRegistry = { each = function() error("registry unavailable") end }
local fallback, fallbackStats = ResidentLists.byBase(bases, fallbackRegistry, residentOf, function(baseId)
    fallbackCalls = fallbackCalls + 1
    return legacy(baseId)
end, false)
assert(fallbackStats.usedFallback == true and fallbackCalls == 3,
    "failed shared traversal must use the legacy reader for each active base")
assert(#fallback["base-a"] == 2 and fallback["base-a"][1].uid == "a-1",
    "fallback membership and ordering must match the legacy reader")

-- Verify production R.tick wires the helper at the same snapshot point as the old per-base reads.
local path = "ProjectALifeJimmy/42/media/lua/server/ProjectALifeJimmy/Features/Residents/Server.lua"
local file = assert(io.open(path, "r"))
local source = file:read("*a")
file:close()
assert(source:find('require "ProjectALifeJimmy/Features/Residents/ResidentLists"', 1, true),
    "Residents server must load the shared list builder")
local startAt = assert(source:find("function R.tick(hours)", 1, true), "production R.tick must exist")
local nextFunction = source:find("\nfunction ", startAt + 1, true)
local tickBody = source:sub(startAt, nextFunction and nextFunction - 1 or #source)
local applyAt = assert(tickBody:find("R.applyPending(nowMs)", 1, true),
    "pending resident conversions must remain before the list snapshot")
local buildAt = assert(tickBody:find("ResidentLists.byBase(bases, reg, R.residentOf, R.residents, false)", 1, true),
    "R.tick must use the shared registry traversal")
local loopAt = assert(tickBody:find("for _, base in pairs(bases) do", buildAt, true),
    "base processing loop must follow the shared list build")
assert(applyAt < buildAt and buildAt < loopAt,
    "list snapshot must be built after pending conversions and before per-base processing")
assert(tickBody:find("local residents = residentsByBase[base.id] or {}", loopAt, true),
    "per-base processing must consume the prebuilt list")
assert(not tickBody:find("R.residents(base.id)", 1, true),
    "R.tick must not repeat a full ActorRegistry scan per base")

print("PASS: Residents server tick uses one shared registry pass with legacy fallback")
