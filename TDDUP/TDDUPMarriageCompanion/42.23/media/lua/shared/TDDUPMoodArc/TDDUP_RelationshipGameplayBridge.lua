-- TDDUP Relationship Gameplay Bridge
-- HF32: bridges recognition, explicit relationship progression, intimacy milestone,
-- and family eligibility.  No movement, pathing, animation, combat, or render ownership.

pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_Core")
pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_StageHelpers")

TDDUP = TDDUP or {}
TDDUP.MoodArc = TDDUP.MoodArc or {}
TDDUP.MoodArc.GameplayBridge = TDDUP.MoodArc.GameplayBridge or {}

local M = TDDUP.MoodArc
local G = TDDUP.MoodArc.GameplayBridge

G.VERSION = "0.3-hf56-intimacy-event-owner"
G.loaded = true

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback, b, c end
        return a, b, c
    end
    print("[TDDUPRelationshipGameplay] " .. tostring(label) .. " failed: " .. tostring(a))
    return fallback
end

local function stageOf(a, b)
    local pair = M.GetActivePairRecordFlexible and select(1, M.GetActivePairRecordFlexible()) or nil
    if pair and M.GetStageFromPairRecord then
        local s = M.GetStageFromPairRecord(pair)
        if s and s ~= "none" then return M.NormalizeStage(s), pair end
    end
    local s = M.GetPairStage and M.GetPairStage(a, b) or "none"
    return M.NormalizeStage and M.NormalizeStage(s) or tostring(s or "none"), pair
end

local function axesOf(a, b)
    local p = M.GetPairRoot and M.GetPairRoot(a, b) or nil
    return p and p.axes or {}, p
end

local function numberAxis(axes, key, fallback)
    local v = tonumber(axes and axes[key])
    if v == nil then return tonumber(fallback) or 0 end
    return v
end

local function updateActivePairStage(stage, reason)
    local pair = M.GetActivePairRecordFlexible and select(1, M.GetActivePairRecordFlexible()) or nil
    if pair then
        pair.relationshipStage = stage
        pair.stage = stage
        pair.relationship = stage
        pair.stageReason = tostring(reason or "relationship_gameplay")
    end
end

function G.Promote(a, b, stage, reason)
    stage = M.NormalizeStage and M.NormalizeStage(stage) or tostring(stage or "")
    if not M.STAGES or M.STAGES[stage] ~= true then return false, "invalid_stage" end
    if not a or not b then return false, "missing_pair_actor" end

    local current = stageOf(a, b)
    local currentRank = M.StageRank and M.StageRank(current) or 0
    local nextRank = M.StageRank and M.StageRank(stage) or 0
    if nextRank <= currentRank then return false, "not_forward" end

    local ok, why = false, nil
    if M.ApplyRelationshipStageBothWays then
        ok, why = M.ApplyRelationshipStageBothWays(a, b, stage, reason or "relationship_gameplay")
    end
    if ok == true then
        updateActivePairStage(stage, reason)
        local amd = a.getModData and a:getModData() or nil
        local bmd = b.getModData and b:getModData() or nil
        if amd then amd.TDDUPMoodArcRelationshipStage = stage end
        if bmd then bmd.TDDUPMoodArcRelationshipStage = stage end
        print("[TDDUPRelationshipGameplay] promoted " .. tostring(current) .. " -> " .. tostring(stage)
            .. " reason=" .. tostring(reason))
        return true, stage
    end
    return false, why or "stage_apply_failed"
end

function G.EvaluateProgress(a, b, reason)
    if not a or not b then return false, "missing_pair_actor" end
    local stage = stageOf(a, b)
    local axes = axesOf(a, b)
    local trust = numberAxis(axes, "trust", 0)
    local affection = numberAxis(axes, "affection", 0)
    local friendship = numberAxis(axes, "friendship", 0)
    local romance = numberAxis(axes, "romance", 0)
    local attraction = numberAxis(axes, "attraction", 0)

    if stage == "stranger" or stage == "survivor" then
        if trust >= 30 and friendship >= 10 then
            return G.Promote(a, b, "acquaintance", reason or "earned_acquaintance")
        end
    elseif stage == "acquaintance" then
        if trust >= 45 and friendship >= 35 and affection >= 25 then
            return G.Promote(a, b, "friend", reason or "earned_friend")
        end
    elseif stage == "friend" then
        if trust >= 65 and friendship >= 70 and affection >= 55 then
            return G.Promote(a, b, "close_friend", reason or "earned_close_friend")
        end
    elseif stage == "close_friend" then
        if trust >= 65 and affection >= 65 and attraction >= 60 and romance >= 30 then
            return G.Promote(a, b, "romantic_interest", reason or "earned_romantic_interest")
        end
    end

    return false, "threshold_not_met"
end

local function signalBoth(a, b, axis, amount, reason)
    if not M.AddPairSignal then return end
    pcall(function() M.AddPairSignal(a, b, axis, amount, reason, "TDDUPRelationshipGameplay") end)
    pcall(function() M.AddPairSignal(b, a, axis, amount, reason, "TDDUPRelationshipGameplay") end)
end

function G.OnTraitTalk(owner, partner, def)
    if not owner or not partner then return false, "missing_pair_actor" end
    local stage = stageOf(owner, partner)
    local tone = tostring(def and def.tone or "positive")

    signalBoth(owner, partner, "trust", 2.0, "trait_recognition")
    signalBoth(owner, partner, "friendship", 3.0, "trait_recognition")
    signalBoth(owner, partner, "affection", 1.0, "trait_recognition")

    if tone == "positive" then
        if M.IsStageAtLeast and M.IsStageAtLeast(stage, "friend") then
            signalBoth(owner, partner, "attraction", 0.75, "trait_admiration")
        end
        if M.IsStageAtLeast and M.IsStageAtLeast(stage, "close_friend") then
            signalBoth(owner, partner, "romance", 0.50, "trait_admiration")
        end
    else
        signalBoth(owner, partner, "comfort", 1.0, "trait_support")
        signalBoth(owner, partner, "gratitude", 0.75, "trait_support")
    end

    return G.EvaluateProgress(owner, partner, "trait_recognition")
end

local function isIntimatePolicy(policy, bucketName)
    local route = string.lower(tostring(policy and policy.route or ""))
    if route == "vaginal" or route == "anal" or route == "oral" or route == "manual" then
        return true
    end
    local name = string.lower(tostring(bucketName or ""))
    if string.find(name, "adult_", 1, true) then return true end
    return false
end

function G.OnIntimateSceneCompleted(actors, policy, bucketName, physicalOutcome, approvedQueue)
    if isIntimatePolicy(policy, bucketName) ~= true then return false, "not_intimate_route" end
    if type(actors) ~= "table" or #actors < 2 then return false, "missing_pair_actors" end

    local a, b = actors[1], actors[2]
    if not a or not b then return false, "missing_pair_actors" end
    local stage = stageOf(a, b)
    local loverRank = M.StageRank and M.StageRank("lover") or 6
    local rank = M.StageRank and M.StageRank(stage) or 0
    -- HF81: the timed-action gateway independently verified mutual consent.
    -- A stale or not-yet-imported MoodArc stage must not discard the reward for
    -- a completed, approved scene. Other callers retain the old stage guard.
    if rank < loverRank and approvedQueue ~= true then return false, "relationship_below_lover" end

    local EventsBridge = nil
    local ok, loaded = pcall(require, "TDDUPMoodArc/TDDUP_RelationshipEvents")
    if ok then EventsBridge = loaded end
    EventsBridge = EventsBridge or (TDDUP and TDDUP.RelationshipEvents) or nil
    if EventsBridge and type(EventsBridge.Emit) == "function" then
        local applied, why, scale = EventsBridge.Emit("intimacy_completed", a, b, {
            reason = "completed_intimate_scene",
            kind = tostring(policy and policy.route or bucketName or "intimacy"),
            detail = tostring(bucketName or policy and policy.label or "scene"),
            -- Existing relationship event is the ONE positive award. Scale it
            -- by mutual satisfaction instead of issuing overlapping bonuses.
            scale = physicalOutcome and physicalOutcome.bothSatisfied and 1.15 or 0.85,
            -- Refractory/readiness is now the main anti-spam gate. Legitimate
            -- non-climax retry scenes can still earn a diminishing reward.
            cooldownHours = approvedQueue == true and 0.25 or nil,
        })
        if applied == true then return true, why or "relationship_event", scale end
        if approvedQueue == true and why == "missing_pair_record" and M.AddPairSignal then
            -- Allow the MoodArc core to establish a missing pair root, but do
            -- not bypass a real event cooldown with this fallback.
            local okA, resA = pcall(M.AddPairSignal, a, b, "affection", 1.5, "intimacy_completed_recovery", "TDDUPRelationshipGameplay")
            local okB, resB = pcall(M.AddPairSignal, b, a, "affection", 1.5, "intimacy_completed_recovery", "TDDUPRelationshipGameplay")
            if (okA and resA == true) or (okB and resB == true) then return true, "pair_record_restored", 1.0 end
        end
        return false, why or "relationship_event_refused", scale
    end

    -- Compatibility fallback only if the central event bridge is unavailable.
    signalBoth(a, b, "affection", 3, "intimate_scene_fallback")
    signalBoth(a, b, "romance", 5, "intimate_scene_fallback")
    signalBoth(a, b, "desire", 3, "intimate_scene_fallback")
    signalBoth(a, b, "intimacyComfort", 5, "intimate_scene_fallback")
    signalBoth(a, b, "comfort", 2, "intimate_scene_fallback")
    return true, "intimacy_recorded_fallback"
end

function G.CanConceivePair(a, b)
    if not a or not b then return false, "missing_pair_actor" end
    local stage = stageOf(a, b)

    if stage == "spouse" or stage == "lover" then
        return true, stage
    end

    -- Compatibility fallback for an old married pair that has not yet been imported
    -- into MoodArc but is definitely the active BondIdentity marriage.
    if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord then
        local pair = safe("active_bond_pair", function() return WolfBond.BondIdentity.getActivePairRecord() end, nil)
        if pair then
            local function key(ch)
                if WolfBond.getCharacterKey then
                    local ok, v = pcall(function() return WolfBond.getCharacterKey(ch) end)
                    if ok and v then return tostring(v) end
                end
                local md = ch.getModData and ch:getModData() or nil
                return md and tostring(md.wolfCompanionId or "") or ""
            end
            local ak, bk = key(a), key(b)
            if (tostring(pair.spouseAKey or "") == ak and tostring(pair.spouseBKey or "") == bk)
                or (tostring(pair.spouseAKey or "") == bk and tostring(pair.spouseBKey or "") == ak) then
                return true, "legacy_spouse_pair"
            end
        end
    end
    return false, "relationship_below_lover"
end

function G.PrintStatus()
    local p = (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer()) or nil
    local partner = M.GetActiveSpouse and M.GetActiveSpouse() or nil
    local pair = M.GetActivePairRecordFlexible and select(1, M.GetActivePairRecordFlexible()) or nil
    local stage = pair and M.GetStageFromPairRecord and M.GetStageFromPairRecord(pair) or "none"
    local axes = nil
    if p and partner and M.GetPairRoot then
        local pr = M.GetPairRoot(p, partner)
        axes = pr and pr.axes or nil
    end
    print("[TDDUPRelationshipGameplay] version=" .. tostring(G.VERSION)
        .. " stage=" .. tostring(stage)
        .. " trust=" .. tostring(axes and axes.trust)
        .. " friendship=" .. tostring(axes and axes.friendship)
        .. " affection=" .. tostring(axes and axes.affection)
        .. " romance=" .. tostring(axes and axes.romance)
        .. " attraction=" .. tostring(axes and axes.attraction)
        .. " desire=" .. tostring(axes and axes.desire))
end

function TDDUP_RelationshipGameplay_Status()
    return G.PrintStatus()
end

print("[TDDUPRelationshipGameplay] loaded " .. tostring(G.VERSION)
    .. " movement=false pathing=false animations=false conceptionStage=lover_or_spouse")
return G
