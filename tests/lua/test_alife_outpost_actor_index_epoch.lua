-- Regression coverage for the OutpostDirector actor-index generation.
-- Ordinary actor updates must not invalidate the index; outpost membership,
-- garrison, squad, lifecycle, create/remove and restore changes must.
local originalRequire = require
require = function() return true end
ProjectALife = {}
local ok, Registry = pcall(dofile,
    "ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Core/ALifeActorRegistry.lua")
require = originalRequire
if not ok then error(Registry) end

Registry.configure({
    newUid = function(sequence) return "epoch-test:" .. tostring(sequence) end,
    persist = function() return true end,
})

local function create(memory)
    local record, reason = Registry.create({
        operationId = "epoch-test-op:" .. tostring(Registry.sequence + 1),
        fingerprint = "epoch-test-fingerprint:" .. tostring(Registry.sequence + 1),
        profileId = "epoch-test-profile",
        factionId = "epoch-test-faction",
        worldPosition = { x = 100, y = 200, z = 0 },
        memory = memory or {},
    })
    assert(record ~= nil, "actor creation failed: " .. tostring(reason))
    return record
end

local function update(uid, mutation)
    local current = assert(Registry.read(uid), "actor missing")
    local changed, reason = Registry.update(uid, current.revision, mutation)
    assert(changed ~= nil, "actor update failed: " .. tostring(reason))
    return changed
end

Registry.reset()
local initial = Registry.outpostEpoch
local ordinary = create({ health = 100 })
assert(Registry.outpostEpoch == initial, "non-outpost actor creation must not invalidate outpost index")

local member = create({
    outpostId = "site:1",
    encounter = "outpost:site:1",
    outpostSquadId = "squad:1",
})
assert(Registry.outpostEpoch == initial + 1, "outpost member creation must advance epoch")
local epoch = Registry.outpostEpoch

ordinary = update(ordinary.uid, function(record)
    record.memory.health = 90
    record.worldPosition.x = 101
end)
assert(Registry.outpostEpoch == epoch, "ordinary health/position update must keep the cached outpost index")

member = update(member.uid, function(record)
    record.memory.outpostId = "site:2"
end)
assert(Registry.outpostEpoch == epoch + 1, "outpost home change must advance epoch")
epoch = Registry.outpostEpoch

member = update(member.uid, function(record)
    record.memory.encounter = "outpost:site:2"
end)
assert(Registry.outpostEpoch == epoch + 1, "outpost encounter change must advance epoch")
epoch = Registry.outpostEpoch

member = update(member.uid, function(record)
    record.memory.outpostSquadId = "squad:2"
end)
assert(Registry.outpostEpoch == epoch + 1, "outpost squad change must advance epoch")
epoch = Registry.outpostEpoch

local transient = Registry.updateTransient(member.uid, member.revision, function(record)
    record.lifecycle = "dead"
end)
assert(transient ~= nil and Registry.outpostEpoch == epoch + 1,
    "transient lifecycle change must advance epoch")
epoch = Registry.outpostEpoch

local second = create({ outpostId = "site:3", encounter = "outpost:site:3" })
assert(Registry.outpostEpoch == epoch + 1, "second member creation must advance epoch")
epoch = Registry.outpostEpoch
local batch = Registry.updateMany({ second.uid }, function(record)
    record.memory.outpostId = "site:4"
end)
assert(batch == 1 and Registry.outpostEpoch == epoch + 1,
    "batch membership change must advance epoch")
epoch = Registry.outpostEpoch

local removed, removeWhy = Registry.remove(member.uid, Registry.read(member.uid).revision, "epoch_test")
assert(removed == true, "inactive outpost actor removal failed: " .. tostring(removeWhy))
assert(Registry.outpostEpoch == epoch + 1, "removing an indexed outpost actor must advance epoch")
epoch = Registry.outpostEpoch

local snapshot = Registry.snapshot()
local restored, restoreWhy = Registry.restore(snapshot)
assert(restored == true, "actor registry restore failed: " .. tostring(restoreWhy))
assert(Registry.outpostEpoch == epoch + 1, "registry restore must invalidate any prior outpost index")
epoch = Registry.outpostEpoch

Registry.reset()
assert(Registry.outpostEpoch == epoch + 1, "registry reset must invalidate any prior outpost index")

-- Guard the production caller too: it must compare the cached index against the
-- registry epoch and must not throw the cache away unconditionally on every tick.
local sourceFile = assert(io.open(
    "ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Outposts/ALifeOutpostDirector.lua", "r"))
local source = sourceFile:read("*a")
sourceFile:close()
local actorStart = assert(source:find("local function actorIndex()", 1, true), "actorIndex missing")
local forgetStart = assert(source:find("local function forgetIndex()", actorStart, true), "forgetIndex missing")
local actorBody = source:sub(actorStart, forgetStart - 1)
assert(actorBody:find("outpostEpoch", 1, true) and actorBody:find("index.outpostEpoch == epoch", 1, true),
    "actorIndex must reuse a cached index only while the membership epoch is unchanged")
assert(actorBody:find("memberIds", 1, true) and actorBody:find("record.uid", 1, true),
    "cached member rows must store UIDs rather than replaceable actor record tables")
local resolverStart = assert(source:find("local function currentMembers(", 1, true),
    "current member resolver missing")
local resolverEnd = assert(source:find("local function nearestPlayer", resolverStart, true),
    "current member resolver boundary missing")
local resolverBody = source:sub(resolverStart, resolverEnd - 1)
assert(resolverBody:find("actors.read", 1, true),
    "cached member UIDs must resolve to current ActorRegistry records")
assert(select(2, source:gsub("currentMembers%(actorIndex%(%), site.id%)", "")) >= 2,
    "restaff and disposition paths must resolve current member records")
local tickStart = assert(source:find("function Director.tick()", 1, true), "Director.tick missing")
assert(source:find("Director.state.index = nil", tickStart, true) == nil,
    "Director.tick must not invalidate the full actor index unconditionally")
assert(source:find("local function forgetIndex()", 1, true),
    "explicit mutation invalidation must remain available")

print("ALife Outpost actor-index epoch regression passed")
