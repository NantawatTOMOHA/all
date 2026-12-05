-- Exercise the production OutpostRegistry.proposalList implementation.
-- This catches regressions that a Director-only fake registry cannot detect.
local originalRequire = require
require = function() return true end

local fixture = {
    schema = 1,
    order = { "site:1", "site:2", "missing" },
    sites = {
        ["site:1"] = {
            id = "site:1", state = "built", presetId = "camp",
            factionId = "faction-a", x = 123, y = 456,
            bounds = { x1 = 10, y1 = 20, x2 = 30, y2 = 40, z = 0, extra = "drop" },
            props = { { x = 1, y = 2 } },
            garrison = { { id = "npc-1" } },
            squads = { { id = "squad-1" } },
            pressureTicket = { id = "ticket-1" },
        },
        ["site:2"] = {
            id = "site:2", state = "expired", presetId = "building",
            factionId = "faction-b", x = 789, y = 987,
            bounds = { x1 = 50, y1 = 60, x2 = 70, y2 = 80, z = 0 },
            props = { { x = 3, y = 4 } },
        },
    },
}
ProjectALife = {
    Interop = {},
    LegacyIds = {
        mapField = function() end,
        mapKeys = function() end,
    },
    OutpostPresets = {},
}
local ok, Registry = pcall(dofile,
    "ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Outposts/ALifeOutpostRegistry.lua")
require = originalRequire
if not ok then error(Registry) end

Registry.configure({
    getOrCreate = function(tag)
        assert(tag == Registry.TAG, "registry must request its normal storage tag")
        return fixture
    end,
})

local result = Registry.proposalList()
assert(#result == 2, "proposal snapshot must preserve registry order and skip missing rows")
assert(result[1].id == "site:1" and result[2].id == "site:2",
    "proposal snapshot must preserve site identity and order")
assert(result[1].state == "built" and result[1].presetId == "camp"
    and result[1].factionId == "faction-a", "proposal snapshot must preserve eligibility fields")
assert(result[1].x == 123 and result[1].y == 456,
    "proposal snapshot must preserve site coordinates")
assert(result[1].bounds.x1 == 10 and result[1].bounds.y2 == 40 and result[1].bounds.z == 0,
    "proposal snapshot must preserve supported bounds")
assert(result[1].bounds.extra == nil, "proposal bounds must omit unrelated metadata")
assert(result[1].props == nil and result[1].garrison == nil and result[1].squads == nil
    and result[1].pressureTicket == nil,
    "proposal snapshot must not copy nested props, garrison, squads or pressure tickets")
assert(result[1] ~= fixture.sites["site:1"] and result[1].bounds ~= fixture.sites["site:1"].bounds,
    "proposal rows and bounds must be detached from mutable registry storage")
assert(fixture.sites["site:1"].props[1].x == 1,
    "proposal snapshot must not mutate persistent registry data")

-- Contrast the legacy API: it intentionally includes recursively copied metadata.
local legacy = Registry.list()
assert(legacy[1].props == nil and legacy[1].propCount == 1,
    "legacy list contract must continue to expose propCount")
assert(legacy[1].bounds ~= fixture.sites["site:1"].bounds,
    "legacy list must continue to return detached bounds")

local function countTables(value)
    if type(value) ~= "table" then return 0 end
    local count = 1
    for _, child in pairs(value) do count = count + countTables(child) end
    return count
end

local proposalTableNodes = countTables(result)
local legacyTableNodes = countTables(legacy)
assert(proposalTableNodes == 5,
    "compact proposal snapshot should allocate only result + two rows + two bounds tables")
assert(legacyTableNodes == 10,
    "legacy lightCopy fixture should recursively copy garrison, squads, pressure ticket and bounds")
assert(legacyTableNodes - proposalTableNodes == 5,
    "compact proposal snapshot must remove five nested table copies in this fixture")

print("ALifeOutpostRegistry proposalList production regression passed")
