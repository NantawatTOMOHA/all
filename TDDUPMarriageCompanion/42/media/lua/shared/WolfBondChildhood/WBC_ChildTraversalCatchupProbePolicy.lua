-- WolfBondChildhood Child Traversal Catchup Probe Policy
-- WolfForge p14: consolidated child presentation catch-up policy.
--
-- This policy intentionally permits only emergency presentation-shell catchup.
-- It does NOT grant:
--   * WolfCompanion registration
--   * child follow/pathfinding ownership
--   * combat
--   * animation ownership
--   * adult handoff
--
-- The child profile remains the real saved state.  The IsoPlayer shell remains
-- a presentation layer.

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.ChildTraversalCatchupProbePolicy = WolfBondChildhood.ChildTraversalCatchupProbePolicy or {}

local P = WolfBondChildhood.ChildTraversalCatchupProbePolicy
P.VERSION = "v1_10d18p14-child-presentation-catchup-consolidated-policy"

local function truthy(v)
    return v == true or v == 1 or v == "true"
end

local function ensureTable(t, k)
    t[k] = t[k] or {}
    return t[k]
end

function P.NormalizeRecord(record)
    if not record then return nil end

    record.role = "child"
    record.familyRole = "child"
    record.descendant = true
    record.noAdult = true
    record.noAdultContent = true
    record.censor = true
    record.childSafetyCensor = true
    record.pendingControllableCharacter = true

    -- Critical: this probe never promotes the child into the real actor layer.
    record.childActorCreated = false
    record.pathingEnabled = false
    record.animationEnabled = false
    record.combatEnabled = false
    record.wolfCompanionRegistered = false

    local ps = ensureTable(record, "childPresentationShell")
    ps.presentationOnly = true
    ps.childActorCreated = false
    ps.pathingEnabled = false
    ps.animationEnabled = false
    ps.combatEnabled = false
    ps.wolfCompanionRegistered = false

    local tc = ensureTable(record, "childTraversalCatchup")
    tc.enabled = truthy(tc.enabled)
    tc.presentationOnly = true
    tc.method = "p14_spouse_style_place_existing_shell_sizeguard"
    tc.noPathing = true
    tc.noCombat = true
    tc.consolidatedP14 = true
    tc.noAnimationOwnership = true
    tc.noRegistration = true

    return record
end

function P.CanCatchup(record, reason)
    record = P.NormalizeRecord(record)
    if not record then return false, "missing_child_record" end
    if tostring(record.role or record.familyRole or "") ~= "child" then
        return false, "not_child_profile"
    end
    if record.childProfileCreated ~= true and record.phase ~= "child" then
        return false, "child_profile_not_confirmed"
    end
    if record.noAdult ~= true or record.noAdultContent ~= true or record.childSafetyCensor ~= true then
        return false, "child_safety_flags_missing"
    end
    if record.childActorCreated == true then
        return false, "real_child_actor_layer_already_created"
    end
    if record.pathingEnabled == true or record.animationEnabled == true or record.combatEnabled == true then
        return false, "unsafe_actor_capability_enabled"
    end
    return true, tostring(reason or "allowed_p12_child_traversal_catchup")
end

function P.MarkCatchup(record, payload)
    record = P.NormalizeRecord(record)
    if not record then return nil end
    payload = payload or {}

    local tc = ensureTable(record, "childTraversalCatchup")
    tc.lastReason = tostring(payload.reason or "unknown")
    tc.lastMode = tostring(payload.mode or "spouse_style_place_existing_shell")
    tc.lastOk = payload.ok == true
    tc.lastWhy = tostring(payload.why or "")
    tc.lastDistance = tonumber(payload.distance)
    tc.lastSquareReason = tostring(payload.squareReason or "")
    tc.lastTick = tonumber(payload.tick) or tc.lastTick or 0
    if payload.position then
        tc.lastX = tonumber(payload.position.x)
        tc.lastY = tonumber(payload.position.y)
        tc.lastZ = tonumber(payload.position.z)
    end

    return tc
end

function P.Describe()
    return {
        version = P.VERSION,
        disabledByDefault = true,
        presentationOnly = true,
        spouseStylePlacement = true,
        existingShellOnly = true,
        recreateAllowed = false,
        pathingAllowed = false,
        combatAllowed = false,
        animationOwnershipAllowed = false,
        registrationAllowed = false,
        childActorCreated = false,
    }
end

print("[WolfBondChildTraversalCatchupProbePolicy] loaded " .. tostring(P.VERSION)
    .. " pathing=false animation=false combat=false registration=false recreate=false")
return P
