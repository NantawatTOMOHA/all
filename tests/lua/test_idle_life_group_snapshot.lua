-- Standalone Lua 5.1 regression tests for IdleLife's group snapshot.
-- Run from repository root: lua5.1 tests/lua/test_idle_life_group_snapshot.lua

local path = "ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Behaviours/ALifeModuleIdleLife.lua"
local file = assert(io.open(path, "r"))
local source = file:read("*a")
file:close()

local first = assert(source:find("local function groupSnapshot(actor)", 1, true))
local last = assert(source:find("\nfunction Life.makeCamp", first, true))
local block = source:sub(first, last - 1)
local chunk = assert(loadstring(block .. "\nreturn groupSnapshot, shelterSquad, campSquad"))

local records = {}
for i = 1, 10000 do
    local group = (i <= 8) and "group-a" or ("group-" .. i)
    records[i] = {
        uid = "uid-" .. i,
        revision = 1,
        lifecycle = "active",
        memory = { groupId = group, groupIndex = i, stance = "old" },
    }
end

local visits, updates, listCalls = 0, 0, 0
local Actors = {
    each = function(callback)
        for _, record in ipairs(records) do
            visits = visits + 1
            if callback(record) == true then break end
        end
    end,
    list = function()
        listCalls = listCalls + 1
        error("IdleLife group transition must not deep-copy Actors.list()")
    end,
    update = function(uid, revision, mutate)
        for _, record in ipairs(records) do
            if record.uid == uid then
                if record.revision ~= revision then return nil end
                mutate(record)
                record.revision = record.revision + 1
                updates = updates + 1
                return record
            end
        end
        return nil
    end,
}
local awareness = {
    sentryOf = function(members)
        for _, member in ipairs(members) do
            if not member.dead then return member.uid end
        end
        return nil
    end,
}
local env = {
    Actors = Actors,
    Awareness = awareness,
    ProjectALife = { Awareness = awareness },
    memoryOf = function(actor) return actor.memory end,
    shareFor = function(role) return "share:" .. role end,
    Life = {},
    RINGS = {},
    Planks = {},
    positionOf = function() return nil end,
    squareAt = function() return nil end,
    math = math,
    pairs = pairs,
    ipairs = ipairs,
    type = type,
    tostring = tostring,
    tonumber = tonumber,
    table = table,
    pcall = pcall,
}
setfenv(chunk, env)
local groupSnapshot, shelterSquad, campSquad = chunk()

local actor = { uid = "uid-1", memory = { groupId = "group-a", shelterUntilHours = 12 } }
local group, sentry = groupSnapshot(actor)
assert(#group == 8, "snapshot must contain only the eight living group members")
assert(sentry == "uid-1", "sentry selection must use the snapshot's member list")
assert(visits == #records, "group snapshot must traverse the registry exactly once")
assert(listCalls == 0, "group snapshot must not call Actors.list()")

local beforeUpdates = updates
assert(shelterSquad(actor, { x = 10, y = 20, z = 0 }, "building-1", group, sentry) == 8,
    "shelter transition must update each group member")
assert(updates - beforeUpdates == 8, "shelter transition update count")
for i = 1, 8 do
    assert(records[i].memory.stance == "shelter", "shelter stance for member " .. i)
    assert(records[i].memory.stanceSentry == (records[i].uid == sentry), "shelter sentry flag " .. i)
    assert(records[i].memory.shelterUntilHours == 12, "shelter expiry " .. i)
end

local campGroup, campSentry = groupSnapshot(actor)
beforeUpdates = updates
campSquad(actor, { x = 30, y = 40, z = 0 }, "camp:group-a", true, campGroup, campSentry)
assert(updates - beforeUpdates == 8, "camp transition must update only group members")
for i = 1, 8 do
    assert(records[i].memory.nightCamp == true, "camp flag " .. i)
    assert(records[i].memory.nightCampRestore ~= nil, "camp restore snapshot " .. i)
end

local restoreGroup = groupSnapshot(actor)
beforeUpdates = updates
campSquad(actor, nil, nil, false, restoreGroup)
assert(updates - beforeUpdates == 8, "camp restore must update only group members")
for i = 1, 8 do
    assert(records[i].memory.nightCamp == nil, "camp flag cleared " .. i)
    assert(records[i].memory.stance == "shelter", "previous stance restored " .. i)
end

assert(visits == #records * 3, "each transition must use one registry traversal")
assert(listCalls == 0, "no full deep-copy list calls")
print("PASS: IdleLife group snapshot regression tests")
