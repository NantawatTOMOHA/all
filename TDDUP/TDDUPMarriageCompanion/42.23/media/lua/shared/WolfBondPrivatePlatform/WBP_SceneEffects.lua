require "WolfBondPrivatePlatform/WBP_Config"
local U = require "WolfBondPrivatePlatform/WBP_Utils"
local Registry = require "WolfBondPrivatePlatform/WBP_MatureRegistry"
local ScenePolicy = require "WolfBondPrivatePlatform/WBP_ScenePolicy"
local Protection = require "WolfBondPrivatePlatform/WBP_Protection"
local Readiness = require "WolfBondRelationship/WBR_IntimacyReadiness"

WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
local WBP = WolfBondPrivatePlatform
local E = {}
E.animationToBucket = E.animationToBucket or {}

-- HF73: B42.21 Kahlua can reject boxed Java Doubles in tonumber().
-- Normalize Java/Lua values before calculating scene and hygiene effects.
local rawTonumber = tonumber
local function numberValue(v, fallback)
    if v == nil then return fallback end
    if type(v) == "number" then return v end
    local ok, n = pcall(function() return v + 0 end)
    if ok and n ~= nil then return n end
    ok, n = pcall(function() return rawTonumber(tostring(v)) end)
    if ok and n ~= nil then return n end
    return fallback
end

local function indexRegistry()
    if E.indexed then return end
    E.indexed = true
    E.animationToBucket = {}
    if Registry and Registry.RebuildActiveAnimationIndex then
        pcall(function() Registry.RebuildActiveAnimationIndex() end)
    end
    for bucketName, bucket in pairs((Registry and Registry.Buckets) or {}) do
        if bucket and bucket.animationPlaybackAvailable == true then
            for i=1,#(bucket.animations or {}) do
                E.animationToBucket[bucket.animations[i]] = bucketName
            end
        end
    end
end

local function textForAction(action)
    local parts = {}
    if action then
        if action.animation then parts[#parts+1] = tostring(action.animation) end
        if action.animationData then
            local data = action.animationData
            if data.id then parts[#parts+1] = tostring(data.id) end
            if data.sourceId then parts[#parts+1] = tostring(data.sourceId) end
            if data.animName then parts[#parts+1] = tostring(data.animName) end
            if data.tags then for i=1,#data.tags do parts[#parts+1] = tostring(data.tags[i]) end end
        end
    end
    return table.concat(parts, " ")
end

function E.FindBucketName(action)
    indexRegistry()
    if not action then return nil end
    local candidates = {}
    if action.animation then candidates[#candidates+1] = tostring(action.animation) end
    if action.animationData then
        if action.animationData.id then candidates[#candidates+1] = tostring(action.animationData.id) end
        if action.animationData.sourceId then candidates[#candidates+1] = tostring(action.animationData.sourceId) end
        if action.animationData.animName then candidates[#candidates+1] = tostring(action.animationData.animName) end
    end
    for i=1,#candidates do
        local id = candidates[i]
        if Registry and Registry.IsAnimationQuarantined and Registry.IsAnimationQuarantined(id) then
            return "quarantined_unavailable_animation"
        end
        if E.animationToBucket[id] then return E.animationToBucket[id] end
        if Registry and Registry.GetBucketNameForAnimationId then
            local activeBucket = Registry.GetBucketNameForAnimationId(id, false)
            if activeBucket then return activeBucket end
        end
    end

    if WBP.Config.AllowHeuristicSceneBucketFallback ~= true then
        return nil
    end

    local text = string.lower(textForAction(action))
    if string.find(text, "hardcore", 1, true) or string.find(text, "ravage", 1, true) or string.find(text, "plaything", 1, true) then
        return "drop_hardcore"
    end
    if string.find(text, "vag", 1, true) or string.find(text, "pregnancy", 1, true) then
        if string.find(text, "front", 1, true) then return "adult_soft_pregnancy_face_to_face" end
        return "adult_regular_pregnancy_face_to_back"
    end
    if string.find(text, "jerk", 1, true) or string.find(text, "finger", 1, true) or string.find(text, "manual", 1, true) then
        return "adult_shy_manual_contact"
    end
    if string.find(text, "front", 1, true) then return "adult_regular_nonpreg_face_to_face" end
    if string.find(text, "back", 1, true) then return "adult_regular_nonpreg_face_to_back" end
    return nil
end

function E.GetBucket(action)
    local name = E.FindBucketName(action)
    if not name then return nil, nil end
    local bucket = Registry and Registry.Buckets and Registry.Buckets[name] or nil
    return name, bucket
end

function E.IsAllowedBucket(name, bucket, action)
    if WBP.Config.PublicFamilyFriendlyMode == true then return false end
    if name == "quarantined_unavailable_animation" then return false end
    if not name or not bucket then
        -- A known, directly selected scene does not need a random-play bucket.
        -- Reject unknown/quarantined scenes as before.
        local explicit = action and ScenePolicy and ScenePolicy.GetForAction
            and ScenePolicy.GetForAction(action) or nil
        if explicit then return true end
        return WBP.Config.DialogueRequireCuratedBucket ~= true
    end
    if bucket.drop == true then return false end
    if WBP.Config.RespectDisabledBuckets == true and bucket.enabled == false then
        -- A bucket can be disabled for random discovery yet mapped to an
        -- explicitly curated direct scene the player already launched.
        -- Preserve banned/drop buckets above; only allow policy-known action IDs.
        local explicitPolicy = action and ScenePolicy and ScenePolicy.GetForAction
            and ScenePolicy.GetForAction(action) or nil
        if not explicitPolicy then return false end
    end
    if name == "drop_hardcore" or (bucket.wolfBondCategory == "drop") then return false end
    return true
end

local function addStat(actor, key, delta)
    local md = U.md(actor)
    if not md then return end
    md.WolfBondPrivate = md.WolfBondPrivate or {}
    md.WolfBondPrivate[key] = (numberValue(md.WolfBondPrivate[key]) or 0) + (numberValue(delta) or 0)
end

local function applyDirtyHands(actor, amount)
    amount = numberValue(amount) or 0
    if amount <= 0 then return end
    if DirtyHands and DirtyHands.setDirt and DirtyHands.getDirt then
        local current = numberValue(DirtyHands.getDirt(actor)) or 0
        DirtyHands.setDirt(actor, math.min(100, current + amount))
        if DirtyHands.Client and DirtyHands.Client.updateMoodle then
            pcall(function() DirtyHands.Client.updateMoodle(actor) end)
        end
    else
        local md = U.md(actor)
        if md then
            md.WolfBondDirtyHands = math.min(100, numberValue(md.WolfBondDirtyHands, 0) + amount)
            md.WolfBondDirtyHandsFromScene = true
        end
    end
end

local function markHygiene(actor, bucket, policy, condomUsed)
    local md = U.md(actor)
    if not md then return end
    md.WolfBondPrivate = md.WolfBondPrivate or {}

    local sceneShower = true
    if policy and policy.sceneShower == false then sceneShower = false end
    if sceneShower then
        md.WolfBondPrivate.needsSceneShower = true
        md.WolfBondPrivate.needsTABASCleanup = (policy and policy.tabasCleanup == true) or (bucket and bucket.tabasCleanup == true) or true
        md.WolfBondNeedsSceneShower = true
        md.WolfBondNeedsTABASShower = md.WolfBondPrivate.needsTABASCleanup == true
    end

    md.WolfBondPrivate.sceneHygieneWeight = policy and policy.hygieneWeight or bucket and bucket.hygieneWeight or "medium"
    md.WolfBondPrivate.sceneRoute = policy and policy.route or md.WolfBondPrivate.sceneRoute
    md.WolfBondPrivate.sceneCondomUsed = condomUsed == true
    md.WolfBondPrivate.lastMatureSceneHour = actor.getHoursSurvived and actor:getHoursSurvived() or nil

    if (policy and policy.oralBrush == true) or (bucket and bucket.oralBrush == true) then
        md.WolfBondPrivate.needBrushTeeth = true
        md.WolfBondNeedBrushTeeth = true
    end
end

local function hygieneDirtyForPolicy(policy, condomUsed)
    if not policy then return nil end
    local risk = tostring(policy.hygieneRisk or policy.hygieneWeight or "medium")
    local amount = 18
    if risk == "none" then amount = 0
    elseif risk == "low" then amount = 8
    elseif risk == "low_medium" then amount = 12
    elseif risk == "medium" then amount = 20
    elseif risk == "medium_high" then amount = 28
    elseif risk == "high" or risk == "high_oral" then amount = 35
    end
    if condomUsed and policy.condomReducesHygieneRisk == true then
        if policy.route == "anal" then
            amount = math.floor(amount * (numberValue(WBP.Config.AnalCondomHygieneMultiplier) or 0.45))
        elseif policy.route == "vaginal" then
            amount = math.floor(amount * (numberValue(WBP.Config.VaginalCondomHygieneMultiplier) or 0.60))
        end
    end
    return amount
end


local function nowHours(actor)
    if actor and actor.getHoursSurvived then
        local ok, h = pcall(function() return actor:getHoursSurvived() end)
        if ok and numberValue(h) then return numberValue(h) end
    end
    if getGameTime and getGameTime() and getGameTime().getWorldAgeHours then
        local ok, h = pcall(function() return getGameTime():getWorldAgeHours() end)
        if ok and numberValue(h) then return numberValue(h) end
    end
    return 0
end

local function scriptItemExists(fullType)
    local sm = getScriptManager and getScriptManager() or nil
    if not sm then return true end
    if sm.FindItem then
        local ok, result = pcall(function() return sm:FindItem(fullType) end)
        if ok and result ~= nil then return true end
    end
    if sm.getItem then
        local ok, result = pcall(function() return sm:getItem(fullType) end)
        if ok and result ~= nil then return true end
    end
    return false
end

local function condomReady(primary, partner, policy, sceneToken)
    if not policy then return false end
    return select(1,
        Protection.AvailableForPair(
            primary, partner, policy, sceneToken)) == true
end

local function consumeCondomForNonPregnancyRoute(
    primary, partner, policy, sceneToken)

    if not policy or policy.pregnancyPayload == true then return false end
    return select(1,
        Protection.ConsumeForPair(
            primary, partner, policy, sceneToken,
            "scene_effects_nonpregnancy")) == true
end

function E.Apply(action, startedAt)
    if WBP.Config.PublicFamilyFriendlyMode == true then return end
    local elapsed = U.nowMs() - (numberValue(startedAt) or U.nowMs())
    if elapsed < (numberValue(WBP.Config.MinimumSceneMsForEffects) or 2500) then
        print("[TDDUP HF76 SceneOutcome] short_scene elapsedMs=" .. tostring(elapsed))
        return
    end

    local bucketName, bucket = E.GetBucket(action)
    if not E.IsAllowedBucket(bucketName, bucket, action) then
        print("[TDDUP HF76 SceneOutcome] rejected_bucket=" .. tostring(bucketName))
        return
    end
    -- B42 paired actions complete independently. Apply bonding, protection
    -- consumption and conception exactly once for the shared scene, not once
    -- for each partner's animation callback. Implied scenes use the same key.
    local actions = action and action.otherActions or nil
    local lead = (type(actions) == "table" and actions[1]) or action
    if not lead or lead.__TDDUPSceneEffectsApplied == true then return end
    lead.__TDDUPSceneEffectsApplied = true
    bucket = bucket or {}
    local policy = ScenePolicy and ScenePolicy.GetForAction and ScenePolicy.GetForAction(action) or nil
    if not bucketName and policy then
        bucketName = "direct:" .. tostring(action and action.animationData and action.animationData.id or "curated")
    end
    if policy then bucket = ScenePolicy.ApplyToBucket(bucket, policy) end

    local actors = U.getActors(action)
    local male = U.firstMale and U.firstMale(actors) or nil
    local female = U.firstFemale and U.firstFemale(actors) or nil
    local sceneToken = action and ("effects:" .. tostring(action)) or nil
    local condomUsed = condomReady(
        male, female, policy, sceneToken)

    if policy and policy.pregnancyPayload ~= true then
        condomUsed = consumeCondomForNonPregnancyRoute(
            male, female, policy, sceneToken) or condomUsed
    end
    for i=1,#actors do
        local actor = actors[i]
        if WBP.Config.ApplyBondingEffects == true then
            local mood = policy and policy.mood or nil
            addStat(actor, "affinityPulse", numberValue(mood and mood.affinity or bucket.affinity) or 1)
            addStat(actor, "happinessPulse", numberValue(mood and mood.happiness or bucket.happiness) or 1)
            addStat(actor, "stressRelief", math.abs(numberValue(mood and mood.stress or bucket.stress) or 1))
            addStat(actor, "longingRelief", math.abs(numberValue(mood and mood.longing or bucket.longing) or 1))
            addStat(actor, "fatiguePulse", numberValue(mood and mood.fatigue or 0) or 0)
        end
        if WBP.Config.ApplyHygieneEffects == true then markHygiene(actor, bucket, policy, condomUsed) end
        if WBP.Config.ApplyDirtyHands == true then applyDirtyHands(actor, hygieneDirtyForPolicy(policy, condomUsed) or numberValue(bucket.dirtyHands) or 12) end
    end

    -- Shared lead guard above ensures exactly one roll and one recovery ledger
    -- for both animated and implied presentation, never on stop/cancellation.
    local physicalOutcome = lead.__TDDUPHF81Outcome or Readiness.OnCompleted(actors, policy, sceneToken)

    local okGameplay, Gameplay = pcall(require, "TDDUPMoodArc/TDDUP_RelationshipGameplayBridge")
    Gameplay = (okGameplay and Gameplay) or (TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.GameplayBridge)
    if Gameplay and Gameplay.OnIntimateSceneCompleted then
        lead.__TDDUPHF81MoodAttempted = true
        local okMood, applied, reason = pcall(function()
            return Gameplay.OnIntimateSceneCompleted(actors, policy, bucketName, physicalOutcome,
                lead.__TDDUPHF81Outcome ~= nil)
        end)
        lead.__TDDUPHF81MoodHandled = okMood and applied == true
        print("[TDDUP HF81 Readiness] relationship_result=" .. tostring(lead.__TDDUPHF81MoodHandled)
            .. " reason=" .. tostring(okMood and reason or applied))
    else
        print("[TDDUP HF81 Readiness] relationship_bridge_unavailable=" .. tostring(Gameplay))
    end

    -- A completed scene does not imply ejaculation. Pregnancy attempts are
    -- only eligible when the separate male outcome actually completed, in
    -- addition to the existing route, condom and fertility checks.
    if physicalOutcome and physicalOutcome.maleClimax == true
        and ((policy and policy.pregnancyPayload == true) or bucket.pregnancyPayload == true)
        and WBP.Fertility and WBP.Fertility.HandlePregnancyScene then
        local okFertility, err = pcall(function()
            WBP.Fertility.HandlePregnancyScene(action, bucketName, bucket, policy)
        end)
        if not okFertility then
            print("[TDDUP HF74] fertility outcome failed without blocking hygiene: " .. tostring(err))
        end
    end

    -- HF74: authoritative successful-scene callback, shared by animated and
    -- implied completion. Never driven by Stop/cancel or animation sprite markers.
    -- The client bridge is optional for dedicated servers / family-safe builds.
    if WBP.Config.ApplyHygieneEffects == true then
        local okBridge, bridge = pcall(require, "WolfBondSceneHygieneBridge/WBSHB_Main")
        if okBridge and bridge and type(bridge.ApplySceneHygiene) == "function" then
            local okOutcome, err = pcall(bridge.ApplySceneHygiene, lead, {
                policy = policy,
                condomUsed = condomUsed,
                bucketName = bucketName,
                implied = action and action.options and action.options.impliedPresentation == true,
            })
            if not okOutcome then print("[TDDUP HF76 SceneOutcome] hygiene_completion_error=" .. tostring(err)) end
        else
            print("[TDDUP HF76 SceneOutcome] hygiene_bridge_unavailable=" .. tostring(bridge))
        end
    end
    lead.__TDDUPHF81EffectsFinished = true
end

WBP.SceneEffects = E
return E
