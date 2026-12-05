-- Compare the shared one-pass index with the legacy per-base R.residents algorithm.
-- Load the real shared Residents module so the test uses its actual R.residentOf implementation.
local originalRequire = require
require = function() return true end
ProjectALifeJimmy = { feature = function() end }
dofile("ProjectALifeJimmy/42/media/lua/shared/ProjectALifeJimmy/Features/Residents/Residents.lua")
require = originalRequire

local residentOf = ProjectALifeJimmy.Residents.residentOf
assert(type(residentOf) == "function", "the real Residents.residentOf implementation must load")

local ResidentLists = dofile(
    "ProjectALifeJimmy/42/media/lua/server/ProjectALifeJimmy/Features/Residents/ResidentLists.lua")

local bases = {
    { id = "base-a", siteId = "site-a" },
    { id = "base-b", siteId = "site-b" },
    { id = "base-empty", siteId = "site-empty" },
    { id = "not-a-site" },
}
local records = {
    { uid = "a-2", lifecycle = "active", memory = { jimmyResident = { baseId = "base-a", index = 2 } } },
    { uid = "b-1", lifecycle = "active", memory = { jimmyResident = { baseId = "base-b", index = 1 } } },
    { uid = "a-1-first", lifecycle = "active", memory = { jimmyResident = { baseId = "base-a", index = 1 } } },
    { uid = "dead", lifecycle = "dead", memory = { jimmyResident = { baseId = "base-a", index = 0 } } },
    { uid = "other", lifecycle = "active", memory = { jimmyResident = { baseId = "unowned", index = 1 } } },
    { uid = "not-resident", lifecycle = "active", memory = {} },
    { uid = "invalid-resident", lifecycle = "active", memory = { jimmyResident = false } },
    { uid = "a-1-second", lifecycle = "active", memory = { jimmyResident = { baseId = "base-a", index = 1 } } },
    { uid = "not-a-record", lifecycle = "active" },
}

local scans = 0
local registry = {
    each = function(callback)
        scans = scans + 1
        for _, record in ipairs(records) do callback(record) end
    end,
}

-- Oracle: this is the exact filtering and sorting behavior in Server.lua's R.residents(baseId).
local function legacyResidents(baseId)
    local out = {}
    pcall(registry.each, function(record)
        local resident = residentOf(record)
        if resident and resident.baseId == baseId and record.lifecycle ~= "dead" then
            out[#out + 1] = record
        end
    end)
    table.sort(out, function(a, b)
        return (tonumber(residentOf(a).index) or 0)
            < (tonumber(residentOf(b).index) or 0)
    end)
    return out
end

local expected = {}
for _, base in pairs(bases) do
    if base.siteId ~= nil then expected[base.id] = legacyResidents(base.id) end
end
local legacyScans = scans
assert(legacyScans == 3, "legacy behavior must traverse the registry once per active base")

scans = 0
local lists = ResidentLists.byBase(bases, registry, residentOf, function()
    error("fallback must not run on a successful registry traversal")
end)
assert(scans == 1, "all base resident lists must be built from exactly one ActorRegistry traversal")

for baseId, oldList in pairs(expected) do
    local newList = lists[baseId]
    assert(type(newList) == "table" and #newList == #oldList,
        "new list membership/count must match the legacy reader for " .. baseId)
    for i, oldRecord in ipairs(oldList) do
        assert(newList[i].uid == oldRecord.uid,
            "new list order must match the legacy reader for " .. baseId .. " at index " .. i)
    end
end
assert(#lists["base-a"] == 3, "base A must include living residents and exclude dead residents")
assert(#lists["base-b"] == 1 and lists["base-b"][1].uid == "b-1",
    "residents must be assigned only to their own base")
assert(#lists["base-empty"] == 0, "active bases without residents must receive an empty list")
assert(lists["not-a-site"] == nil, "bases without a site must not be indexed")

local emptyScans = 0
local empty = ResidentLists.byBase({}, { each = function() emptyScans = emptyScans + 1 end }, residentOf)
assert(next(empty) == nil and emptyScans == 0,
    "an empty base set must not scan the ActorRegistry")

local fallbackCalls = {}
local fallback = ResidentLists.byBase(bases, {
    each = function() error("simulated registry traversal failure") end,
}, residentOf, function(baseId)
    fallbackCalls[#fallbackCalls + 1] = baseId
    return { { uid = baseId } }
end)
assert(#fallback["base-a"] == 1 and #fallbackCalls == 3,
    "failed shared traversal must fall back to the legacy per-base reader")

print("Residents single-pass adoption registry differential regression passed")
