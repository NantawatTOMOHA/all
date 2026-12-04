-- Regression test for the production Residents snapshot builder and A.tick integration.
-- Run from the repository root with Lua 5.1.

local function read(path)
    local file, err = io.open(path, "rb")
    assert(file, err or ("cannot open " .. path))
    local content = file:read("*a")
    file:close()
    return content
end

local serverSource = read("ProjectALifeJimmy/42/media/lua/server/ProjectALifeJimmy/Features/Residents/Server.lua")
local adoptSource = read("ProjectALifeJimmy/42/media/lua/server/ProjectALifeJimmy/Features/Residents/Adopt.lua")

local startAt = assert(serverSource:find("function R.residentsByBase(baseIds)", 1, true),
    "production R.residentsByBase function missing")
local endAt = assert(serverSource:find("\nend\n", startAt, true),
    "production R.residentsByBase function terminator missing")
local functionSource = serverSource:sub(startAt, endAt + 4)
functionSource = functionSource:gsub("^function R%.residentsByBase%((.-)%)", "return function(R, actors, %1)", 1)
local loader, loadErr = loadstring(functionSource)
assert(loader, loadErr)
local buildSnapshot = loader()

local records = {
    { uid = "a2", lifecycle = "active", memory = { jimmyResident = { baseId = "a", index = 2 } } },
    { uid = "dead", lifecycle = "dead", memory = { jimmyResident = { baseId = "a", index = 0 } } },
    { uid = "b1", lifecycle = "active", memory = { jimmyResident = { baseId = "b", index = 1 } } },
    { uid = "c1", lifecycle = "active", memory = { jimmyResident = { baseId = "c", index = 1 } } },
    { uid = "a1", lifecycle = "dormant", memory = { jimmyResident = { baseId = "a", index = 1 } } },
    { uid = "not-resident", lifecycle = "active", memory = {} },
}
local registryCalls, visited = 0, 0
local registry = {
    each = function(callback)
        registryCalls = registryCalls + 1
        for _, record in ipairs(records) do
            visited = visited + 1
            callback(record)
        end
    end,
}
local R = {
    residentOf = function(record)
        return type(record.memory) == "table" and record.memory.jimmyResident or nil
    end,
}
local result = buildSnapshot(R, function() return registry end, { a = true, b = true })
assert(registryCalls == 1, "snapshot must traverse ActorRegistry exactly once")
assert(visited == #records, "snapshot must visit each registry record once")
assert(#result.a == 2 and result.a[1].uid == "a1" and result.a[2].uid == "a2",
    "base a must retain live residents sorted by resident index")
assert(#result.b == 1 and result.b[1].uid == "b1", "base b resident missing")
assert(result.c == nil, "base filter must exclude unrequested bases")
assert(result.dead == nil, "dead residents must be excluded")

-- Compare the new per-base result to the previous per-base filtering contract.
local function oldResidents(baseId)
    local out = {}
    for _, record in ipairs(records) do
        local resident = R.residentOf(record)
        if resident and resident.baseId == baseId and record.lifecycle ~= "dead" then
            out[#out + 1] = record
        end
    end
    table.sort(out, function(a, b)
        return (tonumber(R.residentOf(a).index) or 0) < (tonumber(R.residentOf(b).index) or 0)
    end)
    return out
end
for _, baseId in ipairs({ "a", "b" }) do
    local expected = oldResidents(baseId)
    local actual = result[baseId] or {}
    assert(#actual == #expected, "resident count differs for base " .. baseId)
    for i = 1, #expected do
        assert(actual[i] == expected[i], "resident order/reference differs for base " .. baseId)
    end
end

-- Integration guard: A.tick must use the batched production snapshot, not reintroduce
-- one full ActorRegistry traversal per base.
local aTickStart = assert(adoptSource:find("function A.tick()", 1, true), "production A.tick missing")
local aTickEnd = assert(adoptSource:find("\nend\n\nif Events", aTickStart, true), "A.tick terminator missing")
local aTickSource = adoptSource:sub(aTickStart, aTickEnd)
assert(aTickSource:find("R.residentsByBase(baseIds)", 1, true), "A.tick does not use the batched snapshot")
local aTickCode = aTickSource:gsub("%-%-[^\\n]*", "")
assert(not aTickCode:find("R.residents(base.id)", 1, true), "A.tick still performs per-base full registry scans")
assert(aTickSource:find("lists%[base%.id%]", 1), "A.tick no longer feeds its snapshot to rebuild/adopt")
assert(aTickSource:find("A.rebuild", 1, true), "A.tick rebuild path missing")
assert(aTickSource:find("A.adopt", 1, true), "A.tick adoption path missing")

print("Residents single-pass snapshot regression tests: PASS")
