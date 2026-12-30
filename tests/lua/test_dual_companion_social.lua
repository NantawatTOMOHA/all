local tick = 100000
getTimestampMs = function() return tick end
Bridge = { store = { dualCompanionSocial = { version = 1, edges = { ["6:legacy7:npc:101"] = { friendship = 12, trust = 7 } }, dialogue = {} } } }
dofile("stay/DualCompanion/42/media/lua/client/DualCompanionSocial.lua")
local S = DualCompanion.Social
assert(S.configureIdentities("player:0", "npc:101", "npc:202"))
assert(Bridge.store.dualCompanionSocial.version == 2, "v1 social data must migrate")
assert(S.getRelationship("legacy", "npc:101").friendship == 12, "migration must preserve legacy edges")
assert(S.recordEvent("player:0", "npc:101", "helped", {trust=10, friendship=15, affection=10}))
assert(S.recordEvent("player:0", "npc:202", "helped", {trust=5, friendship=5, affection=5}))
assert(S.recordEvent("npc:101", "player:0", "companion_response", {trust=7, friendship=3, affection=4}))
assert(S.recordEvent("npc:202", "player:0", "companion_response", {trust=2, friendship=1, affection=1}))
assert(S.getRelationship("npc:101", "player:0").trust == 7,
    "Companion 1 must have its own directed response edge to the player")
assert(S.getRelationship("npc:202", "player:0").trust == 2,
    "Companion 2 must have a separate directed response edge to the player")
assert(S.getRelationship("player:0", "npc:101").friendship == 15)
assert(S.getRelationship("player:0", "npc:202").friendship == 5)
assert(S.proposeRomance("npc:101") == false)
assert(S.recordEvent("player:0", "npc:101", "shared_duty", {trust=20, friendship=25, affection=15}))
assert(S.proposeRomance("npc:101") == true)
assert(S.respondRomance("npc:101", "yes") == true)
assert(S.proposeRomance("npc:101") == false, "accepted route must not allow duplicate proposals")
assert(S.isSharedLifeUnlocked() == false)
assert(S.recordEvent("player:0", "npc:202", "personal_talk", {trust=30, friendship=35, affection=20}))
assert(S.proposeRomance("npc:202") == true)
assert(S.proposeRomance("npc:202") == false, "pending proposal must not be reset or spammed")
assert(S.respondRomance("npc:202", "yes") == true)
assert(S.isSharedLifeUnlocked() == false, "shared life requires mutual close friendship too")
assert(S.recordEvent("npc:101", "npc:202", "bond", {friendship=40, trust=20}))
assert(S.recordEvent("npc:202", "npc:101", "bond_back", {friendship=40, trust=20}))
assert(S.isSharedLifeUnlocked() == true)
assert(S.recordEvent("npc:101", "npc:202", "banter", {friendship=10, trust=5}))
assert(S.recordEvent("npc:202", "npc:101", "banter_back", {friendship=8, trust=4}))
assert(S.recordEvent("player:0", "npc:101", "romance_farm", {romance=100}) == false, "romance must not be writable through generic event deltas")
assert(S.recordEvent("player:0", "npc:999", "unconfigured", {friendship=10}) == false, "unknown identities must not create relationship edges")
assert(S.recordEvent("player:0", "npc:101", "repeat_guard", {trust=1}) == true)
assert(S.recordEvent("player:0", "npc:101", "repeat_guard", {trust=1}) == false, "same event must be rate-limited")
for i = 1, 9 do
    assert(S.recordEvent("player:0", "npc:101", "daily_" .. tostring(i), {trust=1}) == true)
end
assert(S.recordEvent("player:0", "npc:101", "daily_overflow", {trust=1}) == false, "daily event cap must prevent farming")
assert(S.recordEvent("npc:101", "npc:202", "forbidden", {romance=10}) == false)
assert(S.recordEvent("npc:202", "npc:101", "forbidden2", {affection=10}) == false)
assert(S.getRelationship("npc:101", "npc:202").friendship == 50)
assert(S.getRelationship("npc:202", "npc:101").friendship == 48)
assert(S.enqueueDialogue("npc:101", "npc:202", "friend_banter", "Nice work today.") == true)
assert(S.enqueueDialogue("npc:999", "npc:202", "spoofed", "Wrong speaker.") == false, "unconfigured speaker identity must be rejected")
local turn = S.popDialogue()
assert(turn.speakerId == "npc:101" and turn.targetId == "npc:202")
assert(S.enqueueDialogue("npc:101", "npc:202", "friend_banter", "Repeated line.") == false)
print("PASS: v1 migration, independent romance routes, consent, friendship-only companion bond, mutual close-friend gate, event validation, and speaker-safe dialogue queue")

-- Stable IDs, finite timestamps and the transient dialogue queue must fail closed
-- instead of accepting object addresses or throwing on corrupted values.
assert(S.configureIdentities({}, "npc:101", "npc:202") == false,
    "table addresses must not be accepted as social persistent identities")
local originalClockReader, originalBridgeTick = getTimestampMs, Bridge.tick
getTimestampMs = function() return 0/0 end
Bridge.tick = 50
assert(S.recordEvent("npc:101", "player:0", "social_clock_fallback", {trust=1}) == true,
    "social time must fall back to a valid engine tick when the timestamp API is invalid")
getTimestampMs = function() return math.huge end
Bridge.tick = 0/0
local clockFail, clockFailReason = S.recordEvent("player:0", "npc:101", "social_clock_fail", {trust=1})
assert(clockFail == false and clockFailReason == "social clock unavailable",
    "social events must fail closed when no finite clock exists")
local dialogueClockFail = S.enqueueDialogue("npc:101", "npc:202", "clock_fail", "No clock.")
assert(dialogueClockFail == false, "dialogue enqueue must fail closed without a finite clock")
getTimestampMs, Bridge.tick = originalClockReader, originalBridgeTick
S._dialogueQueue = "corrupt-queue"
assert(S.enqueueDialogue("npc:101", "npc:202", "queue_recovery", "Queue recovered.") == true,
    "a corrupt transient queue must be reset before enqueue")
local recoveredTurn = S.popDialogue()
assert(recoveredTurn ~= nil and recoveredTurn.sceneKey == "queue_recovery",
    "queue recovery must preserve the newly validated dialogue turn")
local invalidCooldownKey = tostring(#"npc:101") .. ":npc:101"
    .. tostring(#"npc:202") .. ":npc:202:bad_timestamp"
Bridge.store.dualCompanionSocial.dialogue[invalidCooldownKey] = { at = 0/0 }
local invalidCooldown, invalidCooldownReason = S.enqueueDialogue(
    "npc:101", "npc:202", "bad_timestamp", "Must not bypass cooldown.")
assert(invalidCooldown == false and invalidCooldownReason == "dialogue cooldown state is invalid",
    "corrupt dialogue cooldown data must fail closed instead of allowing spam")
S._dialogueQueue = { { speakerId = {}, targetId = "npc:202", sceneKey = "bad", line = "bad", queuedAt = tick } }
assert(S.popDialogue() == nil, "corrupt dialogue entries must be discarded before delivery")
print("PASS: social IDs, clocks, numeric normalization and dialogue queue corruption guards")

local savedSlot2SocialId = Bridge.store.dualCompanionSlot2SocialId
Bridge.store.dualCompanionSlot2SocialId = {}
assert(S.recordEvent("player:0", "npc:101", "invalid_saved_id", {trust=10}) == false,
    "an explicitly corrupted slot ID must not fall back to a legacy identity")
assert(S.syncIdentities() == false,
    "identity synchronization must reject an explicitly corrupted slot ID")
Bridge.store.dualCompanionSlot2SocialId = "npc:101"
assert(S.recordEvent("player:0", "npc:101", "identity_collision", {trust=10}) == false,
    "duplicate configured companion identities must disable relationship writes")
assert(S.enqueueDialogue("npc:101", "npc:202", "identity_collision", "No scene.") == false,
    "duplicate configured identities must disable dialogue delivery")
Bridge.store.dualCompanionSlot2SocialId = savedSlot2SocialId
local restoredRouteOK, restoredRouteReason = S.recordEvent(
    "npc:202", "player:0", "identity_restored", {trust=1})
assert(restoredRouteOK == true,
    "restoring distinct stable identities must restore the relationship route: " .. tostring(restoredRouteReason))
print("PASS: social graph rejects missing or colliding configured identities")

local originalMP = Bridge.mp
Bridge.mp = true
local multiplayerEvent, multiplayerReason = S.recordEvent(
    "player:0", "npc:101", "multiplayer_guard", {trust=1})
assert(multiplayerEvent == false and multiplayerReason == "social system is single-player only",
    "social state writes must reject multiplayer mode")
assert(S.enqueueDialogue("npc:101", "npc:202", "multiplayer_guard", "No MP dialogue.") == false,
    "social dialogue must reject multiplayer mode")
Bridge.mp = originalMP
print("PASS: social relationship and dialogue APIs enforce the single-player boundary")
