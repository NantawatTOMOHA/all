-- WolfBond Family Care Priority Bridge
-- WolfForge v0.6 consolidation pass
--
-- Purpose:
--   Convert the read-only Family State Hub snapshot into one simple concern.
--   This is decision data only.
--
-- Hard safety rules:
--   * no pathing
--   * no timed actions
--   * no animation ownership
--   * no body/model mutation
--   * no forced pregnancy/birth/baby transitions

WolfBond = WolfBond or {}
WolfBond.FamilyCarePriorityBridge = WolfBond.FamilyCarePriorityBridge or {}

local Bridge = WolfBond.FamilyCarePriorityBridge
Bridge.version = "v1.0h-family-care-priority-managed-wound-aware-readonly"

WolfBond.Config = WolfBond.Config or {}
if WolfBond.Config.familyCarePriorityEnabled == nil then WolfBond.Config.familyCarePriorityEnabled = true end
if WolfBond.Config.familyCarePriorityDebug == nil then WolfBond.Config.familyCarePriorityDebug = false end
-- v1.0b: avoid false "injury/first aid" switch prompts from stale medical flags or exposure-only diagnostics.
if WolfBond.Config.familyMedicalPromptsRequireCurrentWound == nil then WolfBond.Config.familyMedicalPromptsRequireCurrentWound = true end

local function log(msg)
    if WolfBond.Config and WolfBond.Config.familyCarePriorityDebug == true then
        print("[WolfBondFamilyCarePriority] " .. tostring(msg))
    end
end

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback end
        return a, b, c
    end
    if WolfBond.Config and WolfBond.Config.familyCarePriorityDebug == true then
        print("[WolfBondFamilyCarePriority] safe failed " .. tostring(label) .. " err=" .. tostring(a))
    end
    return fallback
end

local function n(value, fallback)
    if type(value) == "number" then return value end
    if type(value) == "string" then
        local ok, result = pcall(function() return tonumber(value) end)
        if ok and result ~= nil then return result end
    end
    return fallback or 0
end

local function bool(value)
    return value == true
end

local function block(snapshot, role)
    if not snapshot then return nil end
    if role == "spouseA" then return snapshot.spouseA end
    if role == "spouseB" then return snapshot.spouseB end
    return nil
end

local function otherRole(role)
    if role == "spouseA" then return "spouseB" end
    if role == "spouseB" then return "spouseA" end
    return nil
end

local function actorName(snapshot, role)
    local b = block(snapshot, role)
    if b and b.name then return tostring(b.name) end
    if snapshot and snapshot.pair then
        if role == "spouseA" then return tostring(snapshot.pair.spouseAName or "Spouse A") end
        if role == "spouseB" then return tostring(snapshot.pair.spouseBName or "Spouse B") end
    end
    return "your spouse"
end

local function urgencyRank(value)
    if value == "critical" then return 5 end
    if value == "urgent" then return 4 end
    if value == "high" then return 3 end
    if value == "medium" then return 2 end
    if value == "low" then return 1 end
    return 0
end

local function concern(primary, reason, urgency, targetRole, opts)
    opts = opts or {}
    return {
        version = Bridge.version,
        primary = primary or "none",
        reason = reason or "none",
        urgency = urgency or "none",
        targetRole = targetRole,
        speakerRole = opts.speakerRole,
        suggestedAction = opts.suggestedAction or "notice",
        suggestedBehavior = opts.suggestedBehavior or "dialogue_only",
        promptEligible = opts.promptEligible == true,
        sharedEffect = opts.sharedEffect or "none",
        dialogueTone = opts.dialogueTone or "neutral",
        details = opts.details or {},
        movementAllowed = false,
        traversalCatchupMayStillRunForFollowFormation = true,
        timedActionsAllowed = false,
        animationAllowed = false,
        modelMutationAllowed = false,
        readOnly = true
    }
end

local function isSevereNeed(v)
    v = n(v, 0)
    return v >= 3 or v >= 0.75
end

local function isModerateNeed(v)
    v = n(v, 0)
    return v >= 2 or v >= 0.45
end

local function medicalConcern(snapshot, role)
    local b = block(snapshot, role)
    if not b then return nil end
    local h = b.health or {}
    local bleeding = n(h.bleedingParts, 0)
    local bitten = n(h.bittenParts, 0)
    local wounds = n(h.woundParts or h.currentWounds, 0)
    local managedWounds = n(h.managedWoundParts, 0)
    local followupWounds = n(h.woundFollowupParts, 0)
    local hasCurrentWound = (h.hasCurrentWound == true) or bleeding > 0 or bitten > 0 or wounds > 0
    local health = n(h.overallHealth, 100)
    local pain = n(h.pain, 0)
    local sickness = n(h.sickness, 0)
    local gi = n(h.giSymptomLevel, 0)
    local resp = n(h.respiratoryExposure, 0)
    local bloodLoss = n(h.bloodLossWeakness, 0)

    if bitten > 0 then
        return concern("medical", "bite_wound", "critical", role, {
            suggestedAction = "first_aid",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "fear",
            details = { bittenParts = bitten, currentWounds = wounds }
        })
    end

    if bleeding > 0 then
        return concern("medical", "bleeding", "critical", role, {
            suggestedAction = "first_aid",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "fear",
            details = { bleedingParts = bleeding, currentWounds = wounds }
        })
    end

    if hasCurrentWound == true then
        return concern("medical", "current_wound", "urgent", role, {
            suggestedAction = "first_aid",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "worry",
            details = { woundParts = wounds, overallHealth = health, pain = pain }
        })
    end

    -- v1.0h: A wound that has been bandaged, taped, dressed, immobilized, or
    -- otherwise controlled is still a medical state, but it is not an
    -- untreated first-aid emergency.  It should create calm monitoring/follow-up
    -- dialogue only unless the dressing is dirty/loose/follow-up flagged.
    if followupWounds > 0 then
        return concern("medical", "managed_wound_followup", "medium", role, {
            suggestedAction = "medical_check",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "worry",
            details = {
                woundFollowupParts = followupWounds,
                managedWoundParts = managedWounds,
                promptSuppressed = "managed_wound_followup_no_switch"
            }
        })
    end

    if managedWounds > 0 then
        return concern("medical", "managed_wound_monitor", "low", role, {
            suggestedAction = "medical_check",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "reassure",
            details = {
                managedWoundParts = managedWounds,
                promptSuppressed = "managed_wound_monitoring"
            }
        })
    end

    -- v1.0f: Pain and reduced overall health are not automatically treatable
    -- first-aid wounds.  They still matter, but they should be spoken as
    -- monitoring/rest/medical-check dialogue unless an actual current wound is
    -- detected above.
    if health > 0 and health < 55 then
        return concern("medical", "reduced_health_no_wound", "high", role, {
            suggestedAction = "medical_check",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "worry",
            details = {
                overallHealth = health,
                pain = pain,
                promptSuppressed = "reduced_health_without_current_wound"
            }
        })
    end

    if pain >= 3 or pain >= 0.75 then
        return concern("medical", "pain_no_wound", "high", role, {
            suggestedAction = "medical_check",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "worry",
            details = {
                pain = pain,
                overallHealth = health,
                promptSuppressed = "pain_without_current_wound"
            }
        })
    end

    if sickness >= 3 or sickness >= 0.75 or gi >= 50 or resp >= 50 or bloodLoss > 0 then
        return concern("medical", "sickness_or_exposure", "urgent", role, {
            suggestedAction = "medical_check",
            -- Exposure/sickness diagnostics should speak and apply concern pressure, but should not open
            -- a "first aid/injury" switch prompt unless a real wound signal is also present above.
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "worry",
            details = {
                sickness = sickness,
                gi = gi,
                respiratory = resp,
                bloodLossWeakness = bloodLoss,
                promptSuppressed = "no_current_wound"
            }
        })
    end

    if b.needs and n(b.needs.medical, 0) > 0 then
        return concern("medical", "medical_attention", "high", role, {
            suggestedAction = "medical_check",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "worry",
            details = { promptSuppressed = "generic_medical_need_without_current_wound" }
        })
    end

    return nil
end

local function thirstConcern(snapshot, role)
    local b = block(snapshot, role)
    if not b then return nil end
    local h = b.health or {}
    local thirst = n(h.thirst or (b.needs and b.needs.thirst), 0)
    if isSevereNeed(thirst) then
        return concern("thirst", "critical_thirst", "critical", role, {
            suggestedAction = "drink",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "strained",
            details = { thirst = thirst }
        })
    elseif isModerateNeed(thirst) then
        return concern("thirst", "thirst", "medium", role, {
            suggestedAction = "drink",
            suggestedBehavior = "dialogue_only",
            dialogueTone = "strained",
            details = { thirst = thirst }
        })
    end
    return nil
end

local function hungerConcern(snapshot, role)
    local b = block(snapshot, role)
    if not b then return nil end
    local h = b.health or {}
    local hunger = n(h.hunger or (b.needs and b.needs.hunger), 0)
    if isSevereNeed(hunger) then
        return concern("hunger", "critical_hunger", "critical", role, {
            suggestedAction = "eat_or_cook",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "strained",
            details = { hunger = hunger }
        })
    elseif isModerateNeed(hunger) then
        return concern("hunger", "hunger", "medium", role, {
            suggestedAction = "eat_or_cook",
            suggestedBehavior = "dialogue_only",
            dialogueTone = "strained",
            details = { hunger = hunger }
        })
    end
    return nil
end

local function pregnancyConcern(snapshot, role)
    local b = block(snapshot, role)
    if not b then return nil end
    local p = b.pregnancy or {}
    if bool(p.laborPending) then
        return concern("pregnancy", "labor_pending", "critical", role, {
            suggestedAction = "pregnancy_care",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "urgent",
            details = { stage = p.stage, month = p.month }
        })
    end
    if bool(p.babyCareHandoffReady) then
        return concern("pregnancy", "birth_handoff_ready", "urgent", role, {
            suggestedAction = "baby_care_handoff",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "urgent",
            details = { stage = p.stage }
        })
    end
    if bool(p.postpartum) then
        return concern("pregnancy", "postpartum_recovery", "medium", role, {
            suggestedAction = "rest_and_check",
            suggestedBehavior = "dialogue_only",
            dialogueTone = "gentle",
            details = { postpartumDay = p.postpartumDay }
        })
    end
    if bool(p.active) and (n(p.trimester, 0) >= 3 or tostring(p.stage or "") == "trimester_3") then
        return concern("pregnancy", "late_pregnancy_support", "medium", role, {
            suggestedAction = "rest_and_check",
            suggestedBehavior = "dialogue_only",
            dialogueTone = "gentle",
            details = { stage = p.stage, month = p.month }
        })
    end
    return nil
end

local function babyConcern(snapshot, role)
    local b = block(snapshot, role)
    if not b then return nil end
    local baby = b.baby or {}
    local crying = n(baby.cryingCount, 0)
    local hungry = n(baby.hungryCount, 0)
    local diaper = n(baby.diaperNeedCount, 0)
    local temp = n(baby.temperatureNeedCount, 0)
    local need = n(baby.careNeed, 0)

    if temp > 0 then
        return concern("baby", "baby_temperature", "critical", role, {
            suggestedAction = "baby_care",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "urgent",
            details = { babyName = baby.latestName, reason = baby.worstCryingReason }
        })
    end
    if hungry > 0 or crying > 0 then
        return concern("baby", hungry > 0 and "baby_hungry" or "baby_crying", "urgent", role, {
            suggestedAction = "baby_care",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "worry",
            details = { babyName = baby.latestName, reason = baby.worstCryingReason, hungry = hungry, crying = crying }
        })
    end
    if diaper > 0 or need >= 0.45 then
        return concern("baby", diaper > 0 and "baby_diaper" or "baby_care_need", "high", role, {
            suggestedAction = "baby_care",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "gentle",
            details = { babyName = baby.latestName, diaper = diaper, careNeed = need }
        })
    end
    return nil
end

local function childConcern(snapshot, role)
    local b = block(snapshot, role)
    if not b then return nil end
    local child = b.child or {}
    local stress = n(child.highestStress, 0)
    local need = n(child.careNeed, 0)
    if stress >= 70 or need >= 0.55 then
        return concern("child", "child_distress", "urgent", role, {
            suggestedAction = "child_care",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "worry",
            details = { childName = child.latestName, stress = stress, stage = child.youngestStage }
        })
    elseif child.hasChildProfile == true and (stress >= 40 or need >= 0.30) then
        return concern("child", "child_needs_attention", "medium", role, {
            suggestedAction = "child_check",
            suggestedBehavior = "dialogue_only",
            dialogueTone = "gentle",
            details = { childName = child.latestName, stress = stress, stage = child.youngestStage }
        })
    end
    return nil
end

local function restConcern(snapshot, role)
    local b = block(snapshot, role)
    if not b then return nil end
    local h = b.health or {}
    local fatigue = n(h.fatigue, 0)
    local endurance = n(h.endurance, 1)
    if fatigue >= 3 or fatigue >= 0.85 or (endurance > 0 and endurance < 0.15) then
        return concern("rest", "exhaustion", "urgent", role, {
            suggestedAction = "rest",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "strained",
            details = { fatigue = fatigue, endurance = endurance }
        })
    elseif b.needs and n(b.needs.rest, 0) > 0 then
        return concern("rest", "needs_rest", "medium", role, {
            suggestedAction = "rest",
            suggestedBehavior = "dialogue_only",
            dialogueTone = "gentle",
            details = { fatigue = fatigue, endurance = endurance }
        })
    end
    return nil
end

local function hygieneConcern(snapshot, role)
    local b = block(snapshot, role)
    if not b then return nil end
    local h = b.hygiene or {}
    local blood = n(h.bodyBlood, 0) + n(h.handBlood, 0)
    local dirt = n(h.bodyDirt, 0) + n(h.handDirt, 0)
    local oral = n(h.oralHygiene, 70)
    if blood >= 70 or dirt >= 110 or oral <= 20 then
        return concern("hygiene", "severe_hygiene", "high", role, {
            suggestedAction = "hygiene",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "discomfort",
            details = { blood = blood, dirt = dirt, oral = oral }
        })
    elseif h.needsHygiene == true then
        return concern("hygiene", "hygiene", "medium", role, {
            suggestedAction = "hygiene",
            suggestedBehavior = "dialogue_only",
            dialogueTone = "discomfort",
            details = { blood = blood, dirt = dirt, oral = oral }
        })
    end
    return nil
end

local function separationConcern(snapshot)
    if not snapshot or not snapshot.pair then return nil end
    local band = tostring(snapshot.pair.proximityBand or "")
    local dist = n(snapshot.pair.distance, 0)
    if band == "separated" or dist >= 18 then
        return concern("separation", "too_far_apart", "medium", nil, {
            suggestedAction = "regroup",
            suggestedBehavior = "dialogue_only",
            dialogueTone = "lonely",
            details = { distance = dist }
        })
    end
    return nil
end

local function comfortConcern(snapshot)
    if not snapshot or not snapshot.pair then return nil end
    local situation = snapshot.situation or {}
    local band = tostring(snapshot.pair.proximityBand or "")
    local safeTogether = (band == "close" or band == "near")
        and situation.breachDanger ~= true
        and (snapshot.pair.sameRoom == true or snapshot.pair.sameBuilding == true)

    if safeTogether and (situation.raining == true or situation.dark == true or n(situation.environmentStress, 0) < 0.15) then
        return concern("comfort", "safe_together", "low", nil, {
            suggestedAction = "bond",
            suggestedBehavior = "dialogue_only",
            dialogueTone = "warm",
            sharedEffect = "comfort"
        })
    end
    return nil
end

local function better(a, b)
    if not a then return b end
    if not b then return a end
    local ar = urgencyRank(a.urgency)
    local br = urgencyRank(b.urgency)
    if br > ar then return b end
    return a
end

function Bridge.Decide(snapshot)
    if WolfBond.Config and WolfBond.Config.familyCarePriorityEnabled ~= true then
        return concern("none", "disabled", "none", nil, { suggestedBehavior = "disabled" })
    end

    if not snapshot then
        if WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.Update then
            snapshot = safe("FamilyStateHub.Update", function() return WolfBond.FamilyStateHub.Update("FamilyCarePriority") end, nil)
        end
    end
    if not snapshot then
        return concern("none", "no_snapshot", "none", nil, { suggestedBehavior = "no_data" })
    end

    if snapshot.situation and snapshot.situation.breachDanger == true then
        return concern("danger", "zombie_breach_or_close_danger", "critical", nil, {
            suggestedAction = "defend_or_reposition",
            suggestedBehavior = "dialogue_only",
            promptEligible = false,
            dialogueTone = "urgent",
            sharedEffect = "danger"
        })
    end

    local best = nil
    best = better(best, medicalConcern(snapshot, "spouseA"))
    best = better(best, medicalConcern(snapshot, "spouseB"))
    best = better(best, thirstConcern(snapshot, "spouseA"))
    best = better(best, thirstConcern(snapshot, "spouseB"))
    best = better(best, hungerConcern(snapshot, "spouseA"))
    best = better(best, hungerConcern(snapshot, "spouseB"))
    best = better(best, pregnancyConcern(snapshot, "spouseA"))
    best = better(best, pregnancyConcern(snapshot, "spouseB"))
    best = better(best, babyConcern(snapshot, "spouseA"))
    best = better(best, babyConcern(snapshot, "spouseB"))
    best = better(best, childConcern(snapshot, "spouseA"))
    best = better(best, childConcern(snapshot, "spouseB"))
    best = better(best, restConcern(snapshot, "spouseA"))
    best = better(best, restConcern(snapshot, "spouseB"))
    best = better(best, hygieneConcern(snapshot, "spouseA"))
    best = better(best, hygieneConcern(snapshot, "spouseB"))

    best = best or separationConcern(snapshot)
    best = best or comfortConcern(snapshot)
    best = best or concern("none", "no_need", "none", nil, {
        suggestedAction = "hold",
        suggestedBehavior = "hold_position",
        dialogueTone = "quiet"
    })

    if best.targetRole and not best.speakerRole then
        best.speakerRole = best.targetRole
    elseif not best.speakerRole then
        best.speakerRole = "spouseB"
    end

    best.targetName = best.targetRole and actorName(snapshot, best.targetRole) or nil
    best.speakerName = best.speakerRole and actorName(snapshot, best.speakerRole) or nil
    best.partnerSpeakerRole = otherRole(best.speakerRole)

    log("primary=" .. tostring(best.primary) .. " reason=" .. tostring(best.reason) .. " urgency=" .. tostring(best.urgency) .. " target=" .. tostring(best.targetRole))
    return best
end

function Bridge.DecideForActor(actor)
    local snapshot = nil
    if WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.GetSnapshot then
        snapshot = safe("FamilyStateHub.GetSnapshot", function() return WolfBond.FamilyStateHub.GetSnapshot() end, nil)
    end
    local c = Bridge.Decide(snapshot)
    if actor and WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.GetActorSignals then
        local sig = safe("FamilyStateHub.GetActorSignals", function() return WolfBond.FamilyStateHub.GetActorSignals(actor) end, nil)
        c.actorSignals = sig
    end
    return c
end

function Bridge.PrintDecision(source)
    local snapshot = nil
    if WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.Update then
        snapshot = safe("FamilyStateHub.Update", function() return WolfBond.FamilyStateHub.Update(source or "FamilyCarePriorityPrint") end, nil)
    end
    local c = Bridge.Decide(snapshot)
    print("===== WolfBond Family Care Priority " .. tostring(Bridge.version) .. " =====")
    print("primary=" .. tostring(c.primary)
        .. " reason=" .. tostring(c.reason)
        .. " urgency=" .. tostring(c.urgency)
        .. " targetRole=" .. tostring(c.targetRole)
        .. " targetName=" .. tostring(c.targetName)
        .. " suggestedAction=" .. tostring(c.suggestedAction)
        .. " behavior=" .. tostring(c.suggestedBehavior))
    print("safety movement=false timedActions=false animations=false modelMutation=false readOnly=true")
    print("===== End WolfBond Family Care Priority =====")
    return c
end

print("[WolfBondFamilyCarePriority] loaded " .. tostring(Bridge.version) .. " read-only; first-aid prompts require untreated wound; managed/bandaged wounds dialogue-only")
return Bridge
