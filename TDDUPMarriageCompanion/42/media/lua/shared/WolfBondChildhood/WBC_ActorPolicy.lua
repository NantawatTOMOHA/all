-- WolfBondChildhood Actor Policy
-- v1.0a profile-only salvage build from d18p5h baseline.
-- Central hard lock against child actor spawning/pathing/animation/combat.

require "WolfBondChildhood/WBC_AgeStages"

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.ActorPolicy = WolfBondChildhood.ActorPolicy or {}
WolfBondChildhood.ActorPolicy.VERSION = "v1.0a-profile-only-actor-policy"

local WBC = WolfBondChildhood
local ActorPolicy = WBC.ActorPolicy

ActorPolicy.actorSpawningEnabled = false
ActorPolicy.pathingEnabled = false
ActorPolicy.animationOwnershipEnabled = false
ActorPolicy.combatEnabled = false
ActorPolicy.reason = "profile_only_child_development_v1_0a"

function ActorPolicy.NormalizeRecord(record)
    if not record then return nil end
    if WBC.AgeStages and WBC.AgeStages.ApplyToRecord then WBC.AgeStages.ApplyToRecord(record) end

    if record.childActorCreated == true then
        record.quarantinedActorCreatedFlag = true
        record.actorQuarantineReason = ActorPolicy.reason
    end

    record.actorLayer = "profile_only"
    record.childActorCreated = false
    record.actorSpawnBlocked = true
    record.actorSpawnBlockedReason = ActorPolicy.reason
    record.pathingEnabled = false
    record.animationEnabled = false
    record.combatEnabled = false
    record.noAdult = true
    record.noAdultContent = true
    record.censor = true
    record.childSafetyCensor = true
    record.role = "child"
    record.familyRole = "child"
    record.descendant = true
    return record
end

function ActorPolicy.CanCreateActor(record, reason)
    if record then ActorPolicy.NormalizeRecord(record) end
    return false, ActorPolicy.reason .. ":" .. tostring(reason or "not_requested")
end

function ActorPolicy.CanPath(record)
    if record then ActorPolicy.NormalizeRecord(record) end
    return false, "child_pathing_disabled_profile_only"
end

function ActorPolicy.CanAnimate(record)
    if record then ActorPolicy.NormalizeRecord(record) end
    return false, "child_animation_disabled_profile_only"
end

function ActorPolicy.CanCombat(record)
    if record then ActorPolicy.NormalizeRecord(record) end
    return false, "child_combat_disabled_profile_only"
end

function ActorPolicy.ApplySafetyTagsToExistingActor(actor, record)
    -- Future-proof only. This does not create, move, or animate an actor.
    if not actor or not actor.getModData then return false, "missing_actor" end
    local md = actor:getModData()
    md.WolfBondNoAdultContent = true
    md.WolfBondDescendant = true
    md.WolfBondFamilyRole = "child"
    md.WolfBondChildSafetyCensor = true
    md.WolfBondChildActorPolicy = ActorPolicy.reason
    if record and record.childId then md.WolfBondChildID = record.childId end
    return true, "safety_tags_only"
end

function WBC.IsChildActorSpawningEnabled()
    return false
end

function WBC.CanCreateChildActor(record, reason)
    return ActorPolicy.CanCreateActor(record, reason)
end

return ActorPolicy
