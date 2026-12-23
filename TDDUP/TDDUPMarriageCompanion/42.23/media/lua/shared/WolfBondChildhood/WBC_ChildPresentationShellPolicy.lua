-- WolfBondChildhood Child Presentation Shell Policy
-- WolfForge p10a: profile-driven persistent/relinkable child presentation shell polish.
--
-- This policy promotes the p9a result from "temporary probe" to
-- "presentation shell" only.  It still does NOT enable:
--   * companion registration
--   * follow/pathing
--   * combat
--   * animation ownership
--   * adult handoff
--
-- Authoritative gameplay state remains the WolfBondChildhood profile.
-- The IsoPlayer shell is visual/presentation only and can be dismissed/relinked.

pcall(require, "WolfBondChildhood/WBC_ActorPolicy")
pcall(require, "WolfBondChildhood/WBC_DevelopmentProfile")
pcall(require, "WolfBondChildhood/WBC_ChildActorProbePolicy")

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.ChildPresentationShellPolicy = WolfBondChildhood.ChildPresentationShellPolicy or {}

local WBC = WolfBondChildhood
local P = WBC.ChildPresentationShellPolicy

P.VERSION = "v1_10d18p10a-child-presentation-shell-policy-polish"
P.presentationShellEnabled = true
P.profileDriven = true
P.autoRelinkSupported = true
P.pathingEnabled = false
P.animationOwnershipEnabled = false
P.combatEnabled = false
P.wolfCompanionRegistrationEnabled = false

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback end
        return a, b, c
    end
    return fallback
end

local function nowHours()
    if WBC._GetWorldHours then
        local v = safe("WBC._GetWorldHours", function() return WBC._GetWorldHours() end, nil)
        if tonumber(v) then return tonumber(v) end
    end
    if getGameTime then
        local gt = safe("getGameTime", function() return getGameTime() end, nil)
        if gt and gt.getWorldAgeHours then
            local v = safe("gt:getWorldAgeHours", function() return gt:getWorldAgeHours() end, nil)
            if tonumber(v) then return tonumber(v) end
        end
    end
    return 0
end

function P.NormalizeRecord(record)
    if not record then return nil end

    if WBC.ChildActorProbePolicy and WBC.ChildActorProbePolicy.NormalizeRecord then
        pcall(function() WBC.ChildActorProbePolicy.NormalizeRecord(record) end)
    elseif WBC.EnsureDevelopmentProfile then
        pcall(function() WBC.EnsureDevelopmentProfile(record, { advance = false, reason = "p10_child_presentation_policy" }) end)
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

    -- IMPORTANT: this flag remains false in p10.  A p10 shell is not yet a
    -- full lifecycle child actor with AI/pathing/combat ownership.
    record.childActorCreated = false
    record.pendingControllableCharacter = true
    record.pathingEnabled = false
    record.animationEnabled = false
    record.combatEnabled = false

    record.childPresentationShell = record.childPresentationShell or {}
    local ps = record.childPresentationShell
    ps.version = P.VERSION
    ps.profileDriven = true
    ps.presentationOnly = true
    ps.enabled = true
    ps.pathingEnabled = false
    ps.animationOwnershipEnabled = false
    ps.combatEnabled = false
    ps.wolfCompanionRegistrationEnabled = false
    ps.lastPolicyTouchWorldAgeHours = nowHours()
    ps.namePolish = true
    ps.duplicateGuard = true
    ps.quietRelink = true

    record.actorLayer = ps.desired == true and "presentation_shell_profile_driven" or "profile_only_child"
    return record
end

function P.CanHavePresentationShell(record, reason)
    if not record then return false, "missing_child_record" end
    P.NormalizeRecord(record)

    local age = tonumber(record.ageYears or record.debugAgeYears) or 0
    if age < 3 then return false, "age_below_child_profile_threshold" end
    if age >= 18 then return false, "adult_handoff_stage_not_for_p10_child_shell" end
    if record.familyRole ~= "child" then return false, "not_child_family_role" end
    if record.noAdultContent ~= true or record.childSafetyCensor ~= true then return false, "missing_child_safety_tags" end

    local ps = record.childPresentationShell or {}
    ps.lastCanPresentReason = tostring(reason or "p10_presentation_shell")
    ps.canHavePresentationShell = true
    record.childPresentationShell = ps
    return true, "child_profile_safe_for_presentation_shell"
end

function P.SetDesired(record, desired, reason)
    if not record then return nil, "missing_child_record" end
    local ok, why = P.CanHavePresentationShell(record, reason or "set_desired")
    if ok ~= true then return nil, why end

    record.childPresentationShell = record.childPresentationShell or {}
    local ps = record.childPresentationShell
    ps.desired = desired == true
    ps.autoRelink = desired == true
    ps.desiredReason = tostring(reason or "manual")
    ps.desiredWorldAgeHours = nowHours()

    record.childActorCreated = false
    record.pendingControllableCharacter = true
    record.pathingEnabled = false
    record.animationEnabled = false
    record.combatEnabled = false
    record.actorLayer = ps.desired == true and "presentation_shell_profile_driven" or "profile_only_child"

    return ps, "desired=" .. tostring(ps.desired)
end

function P.MarkShellSpawned(record, shell, details)
    if not record then return nil end
    P.NormalizeRecord(record)
    details = details or {}

    record.childPresentationShell = record.childPresentationShell or {}
    local ps = record.childPresentationShell
    ps.desired = true
    ps.autoRelink = true
    ps.active = true
    ps.spawned = true
    ps.shellKnown = true
    ps.lastSpawnWorldAgeHours = nowHours()
    ps.lastSpawnReason = tostring(details.reason or "spawned")
    ps.lastObjectText = tostring(shell)
    ps.lastPosition = details.position or ps.lastPosition
    ps.lastRelinked = details.relinked == true

    -- Separate presentation flag.  Keep the risky lifecycle flag false.
    record.childPresentationShellCreated = true
    record.childActorCreated = false
    record.pendingControllableCharacter = true
    record.pathingEnabled = false
    record.animationEnabled = false
    record.combatEnabled = false
    record.actorLayer = "presentation_shell_profile_driven"

    return ps
end

function P.MarkShellRemoved(record, reason, keepDesired)
    if not record then return nil end
    P.NormalizeRecord(record)

    record.childPresentationShell = record.childPresentationShell or {}
    local ps = record.childPresentationShell
    ps.active = false
    ps.shellKnown = false
    ps.lastRemoveReason = tostring(reason or "removed")
    ps.lastRemoveWorldAgeHours = nowHours()
    if keepDesired ~= true then
        ps.desired = false
        ps.autoRelink = false
        record.childPresentationShellCreated = false
        record.actorLayer = "profile_only_child"
    end

    record.childActorCreated = false
    record.pendingControllableCharacter = true
    record.pathingEnabled = false
    record.animationEnabled = false
    record.combatEnabled = false

    return ps
end

function WBC.CanHaveChildPresentationShell(record, reason)
    return P.CanHavePresentationShell(record, reason)
end

function WBC.SetChildPresentationShellDesired(record, desired, reason)
    return P.SetDesired(record, desired, reason)
end

return P
