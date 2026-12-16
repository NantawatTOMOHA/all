-- WolfBondChildhood Child Actor Probe Policy
-- WolfForge p9: disabled/manual child actor probe guard.
--
-- This file does not enable child actors. It only records probe intent and
-- keeps the existing profile-only safety contract intact unless the client
-- console probe is explicitly armed for the current session.
--
-- Safety:
--   * no automatic spawn
--   * no follow/pathing
--   * no animation ownership
--   * no combat
--   * no WolfCompanion registration
--   * no adult system unlock

pcall(require, "WolfBondChildhood/WBC_ActorPolicy")
pcall(require, "WolfBondChildhood/WBC_DevelopmentProfile")

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.ChildActorProbePolicy = WolfBondChildhood.ChildActorProbePolicy or {}

local WBC = WolfBondChildhood
local P = WBC.ChildActorProbePolicy

P.VERSION = "v1_10d18p9a-child-actor-probe-policy-disabled-save-cleanup-hotfix"
P.realActorLayerEnabled = false
P.manualProbeOnly = true
P.pathingEnabled = false
P.animationOwnershipEnabled = false
P.combatEnabled = false
P.wolfCompanionRegistrationEnabled = false

local function nowHours()
    if WBC._GetWorldHours then
        local ok, v = pcall(function() return WBC._GetWorldHours() end)
        if ok and tonumber(v) then return tonumber(v) end
    end
    if getGameTime then
        local ok, gt = pcall(getGameTime)
        if ok and gt and gt.getWorldAgeHours then
            local ok2, v = pcall(function() return gt:getWorldAgeHours() end)
            if ok2 and tonumber(v) then return tonumber(v) end
        end
    end
    return 0
end

local function normalizeBool(value)
    return value == true
end

function P.NormalizeRecord(record)
    if not record then return nil end

    if WBC.EnsureDevelopmentProfile then
        pcall(function() WBC.EnsureDevelopmentProfile(record, { advance = false, reason = "p9_actor_probe_policy" }) end)
    elseif WBC.ActorPolicy and WBC.ActorPolicy.NormalizeRecord then
        pcall(function() WBC.ActorPolicy.NormalizeRecord(record) end)
    end

    record.role = "child"
    record.familyRole = "child"
    record.descendant = true
    record.noAdult = true
    record.noAdultContent = true
    record.censor = true
    record.childSafetyCensor = true

    -- Keep the authoritative lifecycle flag false. A p9 shell is a temporary
    -- presentation probe, not a validated child actor handoff.
    record.childActorCreated = false
    record.pendingControllableCharacter = true
    record.actorLayer = "profile_only_probe_pending"
    record.pathingEnabled = false
    record.animationEnabled = false
    record.combatEnabled = false

    record.childActorProbe = record.childActorProbe or {}
    record.childActorProbe.version = P.VERSION
    record.childActorProbe.manualOnly = true
    record.childActorProbe.realActorLayerEnabled = false
    record.childActorProbe.pathingEnabled = false
    record.childActorProbe.animationOwnershipEnabled = false
    record.childActorProbe.combatEnabled = false
    record.childActorProbe.wolfCompanionRegistrationEnabled = false
    record.childActorProbe.lastPolicyTouchWorldAgeHours = nowHours()

    return record
end

function P.CanProbeRecord(record, reason)
    if not record then return false, "missing_child_record" end
    P.NormalizeRecord(record)

    local age = tonumber(record.ageYears or record.debugAgeYears) or 0
    if age < 3 then return false, "age_below_child_profile_threshold" end
    if age >= 18 then return false, "adult_handoff_stage_not_for_p9_child_probe" end
    if record.familyRole ~= "child" then return false, "not_child_family_role" end
    if record.noAdultContent ~= true or record.childSafetyCensor ~= true then return false, "missing_child_safety_tags" end

    record.childActorProbe.lastCanProbeReason = tostring(reason or "manual_probe")
    record.childActorProbe.canProbe = true
    return true, "profile_safe_for_manual_probe"
end

function P.CanCreateRealActorShell(record, armed, reason)
    local ok, why = P.CanProbeRecord(record, reason)
    if ok ~= true then return false, why end
    if armed ~= true then
        record.childActorProbe.canCreateRealActorShell = false
        record.childActorProbe.lastBlockedReason = "p9_probe_not_armed"
        return false, "p9_probe_not_armed"
    end

    -- This is not a global enable. It only permits the client console probe
    -- to try one temporary IsoPlayer shell when the user explicitly arms it.
    record.childActorProbe.canCreateRealActorShell = true
    record.childActorProbe.lastArmedWorldAgeHours = nowHours()
    return true, "armed_for_one_manual_temporary_shell"
end

function P.MarkProbeResult(record, result, details)
    if not record then return nil end
    P.NormalizeRecord(record)
    record.childActorProbe.lastResult = tostring(result or "unknown")
    record.childActorProbe.lastDetails = tostring(details or "")
    record.childActorProbe.lastResultWorldAgeHours = nowHours()

    -- Keep these false even after a shell probe. Promotion to a real lifecycle
    -- child actor must happen in a later proven build.
    record.childActorCreated = false
    record.pendingControllableCharacter = true
    record.pathingEnabled = false
    record.animationEnabled = false
    record.combatEnabled = false
    return record.childActorProbe
end

function WBC.CanProbeChildActor(record, reason)
    return P.CanProbeRecord(record, reason)
end

function WBC.CanCreateChildActorProbeShell(record, armed, reason)
    return P.CanCreateRealActorShell(record, armed, reason)
end

return P
