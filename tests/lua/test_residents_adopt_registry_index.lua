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
    { uid = "a-1", lifecycle = "active", memory = { jimmyResident = { baseId = "base-a", index = 1 } } },
    { uid = "dead", lifecycle = "dead", memory = { jimmyResident = { baseId = "base-a", index = 0 } } },
    { uid = "other", lifecycle = "active", memory = { jimmyResident = { baseId = "unowned", index = 1 } } },
    { uid = "not-resident", lifecycle = "active", memory = {} },
}
local scans = 0
local registry = {
    each = function(callback)
        scans = scans + 1
        for _, record in ipairs(records) do callback(record) end
    end,
}
local function residentOf(record)
    return type(record.memory) == "table" and record.memory.jimmyResident or nil
end

local lists = ResidentLists.byBase(bases, registry, residentOf, function()
    error("fallback must not run on a successful registry traversal")
end)
assert(scans == 1, "all base resident lists must be built from exactly one ActorRegistry traversal")
assert(#lists["base-a"] == 2, "base A must include both living residents and exclude dead residents")
assert(lists["base-a"][1].uid == "a-1" and lists["base-a"][2].uid == "a-2",
    "each base list must preserve the legacy resident-index ordering")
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

print("Residents single-pass adoption registry regression passed")
