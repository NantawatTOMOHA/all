local tick = 10000
getTimestampMs = function() return tick end
DualCompanion = {}
dofile("stay/DualCompanion/42/media/lua/client/DualCompanionWorldCoordinator.lua")
local W = DualCompanion.WorldCoordinator
local ok, status, token = W.acquire("container:10:20:0:3", "npc:1", "loot:1", 5000)
assert(ok and status == "acquired" and token)
local blocked, reason, owner = W.acquire("container:10:20:0:3", "npc:2", "loot:2", 5000)
assert(not blocked and reason == "target already reserved" and owner == "npc:1")
local otherOK = W.acquire("container:11:20:0:3", "npc:2", "loot:3", 5000)
assert(otherOK, "different targets must be usable concurrently")
assert(W.release("container:10:20:0:3", "npc:2", "loot:2", token) == false, "wrong owner cannot release lease")
assert(W.release("container:10:20:0:3", "npc:1", "loot:1") == false,
    "release must require the exact lease token; owner/task alone are insufficient")
assert(W.release("container:10:20:0:3", "npc:1", "loot:1", token) == true)
local reacquired, _, newToken = W.acquire("container:10:20:0:3", "npc:1", "loot:1", 5000)
assert(reacquired and newToken ~= token, "a reacquired lease must receive a fresh token")
assert(W.release("container:10:20:0:3", "npc:1", "loot:1", token) == false,
    "a stale token must not release a later lease with the same owner and task")
assert(W.release("container:10:20:0:3", "npc:1", "loot:1", newToken) == true)
assert(W.acquire("container:10:20:0:3", "npc:2", "loot:2", 5000))
tick = tick + 6000
assert(W.prune() == 2, "expired leases must be released")
assert(W.isReserved("container:10:20:0:3") == false)
assert(W.acquire("tree:5:5:0", "npc:1", "chop:1", 5000))
assert(W.acquire("corpse:5:6:0", "npc:1", "clean:1", 5000))
assert(W.releaseOwner("npc:1") == 2, "owner cleanup must release all its leases")
assert(#W.snapshot() == 0)
local canonical = W.makeTargetKey("container", 12, 34, 0, "cabinet:7")
assert(canonical == "container:12:34:0:cabinet:7")
assert(W.makeTargetKey("container", 12.5, 34, 0, "cabinet:7") == nil, "fractional square coordinates must be rejected")
assert(W.makeTargetKey("container", "12", 34, 0, "cabinet:7") == nil,
    "numeric-string coordinates must be rejected instead of coerced")
assert(W.makeTargetKey("container", 12, "34", 0, "cabinet:7") == nil,
    "every coordinate component must have the engine numeric type")
assert(W.makeTargetKey("container", true, 34, 0, "cabinet:7") == nil,
    "boolean coordinates must be rejected")
assert(W.makeTargetKey("container", 9007199254740992, 34, 0, "cabinet:7") == nil,
    "coordinates outside the exact integer range must be rejected")
assert(W.makeTargetKey("container", 12, 34, 0/0, "cabinet:7") == nil, "NaN coordinates must be rejected")
assert(W.acquire("door:1:2:0", "npc:1", "door:open", 5000) == true)
assert(W.acquire("door:1:2:0", "npc:1", "door:other", 5000) == false, "same owner cannot claim same target for conflicting tasks")
assert(W.acquire("bad", "npc:2", "task", 10) == false, "too-short lease must be rejected")
assert(W.acquire("negative-owner", -1, "task", 5000) == false,
    "negative numeric owner IDs must be rejected consistently with the actor runtime")
assert(W.acquire("string-duration", "npc:duration", "task:duration", "5000") == false,
    "lease durations must be numeric values, not coerced numeric strings")
assert(W.acquire("fraction-duration", "npc:fraction", "task:fraction", 5000.5) == false,
    "lease durations must be integral millisecond counts")

W._leases.corrupt = { ownerId = "npc:9", taskId = "bad", expiresAt = "not-a-number" }
assert(W.prune() == 1, "corrupt lease records must be pruned without type errors")
print("PASS: dual companion resource leases, exclusivity, concurrent targets, expiry, and ownership")

-- Clock failure must never turn a lease into an immediately-expired or immortal
-- newly-acquired reservation. Existing leases remain conservatively reserved.
local savedClock = getTimestampMs
getTimestampMs = function() error("clock unavailable") end
local before = #W.snapshot()
local noClock, noClockReason = W.acquire("clock:1:1:0", "npc:clock", "task:clock", 5000)
assert(noClock == false and noClockReason:find("clock unavailable", 1, true),
    "new leases must fail closed when the monotonic clock is unavailable")
assert(W.prune() == 0, "prune must not invent a timestamp when the clock fails")
assert(#W.snapshot() == before, "clock failure must not erase valid existing leases")
getTimestampMs = function() return 0/0 end
assert(W.acquire("nan-clock:1:1:0", "npc:nan", "task:nan", 5000) == false,
    "NaN clock values must be rejected")
getTimestampMs = savedClock

-- A finite but enormous clock can no longer represent a positive lease duration:
-- adding 5 seconds rounds back to the same IEEE-754 value. Reject it before
-- publishing a lease that would be expired immediately on the next prune.
local savedTick = tick
tick = 1e308
local beforePrecisionBoundary = #W.snapshot()
local noDeadline, noDeadlineReason = W.acquire(
    "precision-clock:1:1:0", "npc:precision", "task:precision", 5000)
assert(noDeadline == false and noDeadlineReason:find("deadline", 1, true),
    "lease acquisition must reject deadlines that do not advance the monotonic clock")
assert(#W.snapshot() == beforePrecisionBoundary,
    "unrepresentable lease deadline must not publish a reservation")
tick = savedTick
print("PASS: coordinator rejects clock values that cannot represent a future lease deadline")
print("PASS: coordinator fails closed on missing, throwing, or non-finite clocks")

assert(W.acquire("unstable:1:1:0", {}, "task:unstable", 5000) == false,
    "table addresses must not be accepted as stable owner IDs")
assert(W.acquire("unstable:1:1:0", "npc:1", true, 5000) == false,
    "boolean values must not be accepted as stable task IDs")
assert(W.makeTargetKey("container", 1, 2, 0, {}) == nil,
    "table addresses must not be accepted as stable world-object IDs")
print("PASS: resource coordinator rejects unstable non-primitive identities")

W._leases.bad_token = { ownerId = "npc:bad", taskId = "task:bad",
    acquiredAt = tick, expiresAt = tick + 60000, token = 0/0 }
assert(W.prune() == 1, "leases with non-finite tokens must be pruned")
W._leases.bad_owner = { ownerId = {}, taskId = "task:bad",
    acquiredAt = tick, expiresAt = tick + 60000, token = 99 }
assert(W.prune() == 1, "leases with unstable owner identities must be pruned")
print("PASS: coordinator prunes malformed ownership tokens and owner IDs")

-- Corrupt secondary indexes and token counters must not strand reservations or
-- cause a stale action token to be reused.
local existingOK, _, existingToken = W.acquire("recover:1:1:0", "npc:recover", "task:old", 5000)
assert(existingOK and existingToken)
W._byOwner = "corrupt-index"
W._nextToken = 0/0
local recoveredOK, _, recoveredToken = W.acquire("recover:2:1:0", "npc:recover", "task:new", 5000)
assert(recoveredOK and recoveredToken > existingToken,
    "corrupt token counter must recover above all active lease tokens")
local keptTraversal, otherCombat = "window:10:10:0:window:4", "combat:0:0:0:zombie:4"
local traversalOK, _, traversalToken = W.acquire(keptTraversal, "npc:climber", "traversal:window", 5000)
assert(traversalOK and traversalToken ~= nil, "climber traversal lease must be acquired")
assert(W.acquire(otherCombat, "npc:climber", "combat:target", 5000) == true,
    "same actor must be able to own an independent combat lease")
local removedCount, keptExact = W.releaseOwnerExcept("npc:climber", keptTraversal, traversalToken)
assert(removedCount == 1 and keptExact == true,
    "owner cleanup must preserve only the exact active traversal token")
assert(W.isReserved(keptTraversal) == true and W.isReserved(otherCombat) == false,
    "unrelated owner leases must be released while the exact climb lease remains")
assert(W.releaseOwnerExcept("npc:climber", keptTraversal, traversalToken + 1) == 1,
    "a stale traversal token must not be preserved")
assert(W.isReserved(keptTraversal) == false,
    "stale keep token must result in full owner cleanup")

-- Owner invalidation must not preserve an already-expired traversal reservation.
local expiredTraversal = "window:20:20:0:window:expired"
local expiredOK, _, expiredToken = W.acquire(
    expiredTraversal, "npc:expired-climber", "traversal:window", 1000)
assert(expiredOK and expiredToken ~= nil, "expired-lease regression needs a valid reservation")
tick = tick + 1001
local expiredRemoved, expiredKept = W.releaseOwnerExcept(
    "npc:expired-climber", expiredTraversal, expiredToken)
assert(expiredRemoved == 1 and expiredKept == false,
    "expired traversal lease must be released, not preserved during owner invalidation")
assert(W.isReserved(expiredTraversal) == false,
    "expired traversal lease must no longer block another actor")

-- A malformed task identity cannot qualify for the traversal exception.
local malformedTraversal = "window:21:20:0:window:malformed"
W._leases[malformedTraversal] = {
    ownerId = "npc:malformed-climber", taskId = {}, acquiredAt = tick,
    expiresAt = tick + 5000, token = 9001,
}
local malformedRemoved, malformedKept = W.releaseOwnerExcept(
    "npc:malformed-climber", malformedTraversal, 9001)
assert(malformedRemoved == 1 and malformedKept == false,
    "malformed traversal task identity must not be preserved")
assert(W.isReserved(malformedTraversal) == false,
    "malformed traversal lease must be removed during owner cleanup")

local malformedTimeTraversal = "window:21:21:0:window:bad-time"
W._leases[malformedTimeTraversal] = {
    ownerId = "npc:bad-time", taskId = "traversal:window",
    acquiredAt = 0/0, expiresAt = tick + 5000, token = 9002,
}
local malformedTimeRemoved, malformedTimeKept = W.releaseOwnerExcept(
    "npc:bad-time", malformedTimeTraversal, 9002)
assert(malformedTimeRemoved == 1 and malformedTimeKept == false,
    "non-finite acquisition timestamp must not qualify for traversal preservation")
assert(W.isReserved(malformedTimeTraversal) == false,
    "malformed acquisition timestamp must not leave a stale traversal reservation")

local zeroDurationTraversal = "window:21:22:0:window:zero-duration"
W._leases[zeroDurationTraversal] = {
    ownerId = "npc:zero-duration", taskId = "traversal:window",
    acquiredAt = tick, expiresAt = tick, token = 9003,
}
local savedZeroClock = getTimestampMs
getTimestampMs = function() error("clock unavailable for zero-duration lease") end
local zeroDurationRemoved, zeroDurationKept = W.releaseOwnerExcept(
    "npc:zero-duration", zeroDurationTraversal, 9003)
assert(zeroDurationRemoved == 1 and zeroDurationKept == false,
    "zero-duration lease must never be preserved when expiry cannot be checked")
getTimestampMs = savedZeroClock
assert(W.isReserved(zeroDurationTraversal) == false,
    "zero-duration lease must not remain reserved")

-- If the clock becomes unreadable during an engine-owned climb, preserve only
-- the exact structurally valid traversal lease; never invent an expiry time.
local unknownClockTraversal = "window:22:20:0:window:unknown-clock"
local unknownClockOK, _, unknownClockToken = W.acquire(
    unknownClockTraversal, "npc:unknown-clock", "traversal:window", 5000)
assert(unknownClockOK and unknownClockToken ~= nil,
    "unknown-clock regression needs a valid traversal lease")
local previousClock = getTimestampMs
getTimestampMs = function() error("clock lost during climb") end
local unknownClockRemoved, unknownClockKept = W.releaseOwnerExcept(
    "npc:unknown-clock", unknownClockTraversal, unknownClockToken)
assert(unknownClockRemoved == 0 and unknownClockKept == true,
    "unreadable clock must preserve the exact valid in-progress traversal lease")
assert(W.isReserved(unknownClockTraversal) == true,
    "unknown expiry must not expose the active traversal resource to another actor")
getTimestampMs = previousClock
assert(W.release(unknownClockTraversal, "npc:unknown-clock", "traversal:window", unknownClockToken),
    "test must explicitly release the preserved traversal lease after clock recovery")
assert(W.releaseOwner("npc:recover") == 2,
    "owner cleanup must scan authoritative leases even when its index was corrupt")
local savedLeases = W._leases
W._leases = false
assert(W.acquire("blocked:1:1:0", "npc:blocked", "task:blocked", 5000) == false,
    "corrupt root lease table must reject new acquisitions")
assert(W.isReserved("blocked:1:1:0") == true,
    "corrupt root lease table must fail closed as unverified/reserved")
W._leases = savedLeases
print("PASS: coordinator recovers corrupt indexes/counters and fails closed on corrupt root state")

W._leases.numeric_owner = { ownerId = 123, taskId = "task:numeric",
    acquiredAt = tick, expiresAt = tick + 60000, token = 100 }
assert(W.prune() == 1, "lease records must store normalized string identities only")
print("PASS: malformed numeric owner records are pruned instead of becoming unreleaseable")

W._leases.bad_acquired = { ownerId = "npc:bad-acquired", taskId = "task:bad",
    acquiredAt = 0/0, expiresAt = tick + 60000, token = 101 }
assert(W.prune() == 1, "non-finite acquiredAt must be pruned")
W._leases.string_expiry = { ownerId = "npc:string-expiry", taskId = "task:bad",
    acquiredAt = tick, expiresAt = tostring(tick + 60000), token = 102 }
assert(W.prune() == 1, "string expiry metadata must be pruned rather than coerced")
print("PASS: coordinator rejects malformed acquisition/expiry timestamp types")

local indexedOK, _, indexedToken = W.acquire(
    "index:1:1:0", "npc:corrupt-index-entry", "task:index", 5000)
assert(indexedOK and indexedToken)
W._byOwner["npc:corrupt-index-entry"] = "not-an-owner-set"
assert(W.release("index:1:1:0", "npc:corrupt-index-entry", "task:index", indexedToken) == true,
    "corrupt per-owner index entries must not block authoritative lease release")
assert(W.isReserved("index:1:1:0") == false,
    "lease release must succeed even when the secondary owner index entry is corrupt")
print("PASS: per-owner index corruption cannot interrupt lease cleanup")

local strictTimeOK, _, strictTimeToken = W.acquire(
    "strict-time:1:1:0", "npc:strict-time", "task:strict-time", 5000)
assert(strictTimeOK and strictTimeToken)
assert(W.prune(tostring(tick + 100000)) == 0,
    "explicit numeric-string timestamps must not be coerced into lease-expiry authority")
assert(W.isReserved("strict-time:1:1:0") == true,
    "invalid explicit prune timestamp must not expire a valid lease")
assert(W.release("strict-time:1:1:0", "npc:strict-time", "task:strict-time", strictTimeToken),
    "strict timestamp test must release its lease cleanly")
print("PASS: explicit prune timestamps require a finite numeric value")
