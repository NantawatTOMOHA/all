require "WolfBondPrivatePlatform/WBP_Config"
local U = require "WolfBondPrivatePlatform/WBP_Utils"
local Gate = require "WolfBondPrivatePlatform/WBP_FamilySafety"
local Effects = require "WolfBondPrivatePlatform/WBP_SceneEffects"
local Dialogue = require "WolfBondPrivatePlatform/WBP_Dialogue"
local Registry = require "WolfBondPrivatePlatform/WBP_MatureRegistry"
require "WolfBondPrivatePlatform/WBP_Fertility"

WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
local WBP = WolfBondPrivatePlatform
local I = {}
I.registered = I.registered or false
I.playPatched = I.playPatched or false
I.sceneStates = I.sceneStates or {}

local function stateKey(action) return tostring(action) end

local function bucketFor(action)
    local name, bucket = Effects.GetBucket(action)
    return name, bucket
end

local function validateActors(actors)
    local ok, block = Gate.ValidateActors(actors)
    if not ok then Gate.ReportBlocked(block); return false end
    return true
end

local function animationIds(animationData)
    local out = {}
    if type(animationData) == "table" then
        if animationData.id then out[#out + 1] = tostring(animationData.id) end
        if animationData.sourceId then out[#out + 1] = tostring(animationData.sourceId) end
        if animationData.animName then out[#out + 1] = tostring(animationData.animName) end
        if animationData.name then out[#out + 1] = tostring(animationData.name) end
    elseif animationData ~= nil then
        out[#out + 1] = tostring(animationData)
    end
    return out
end

local function isUnavailableAnimation(animationData)
    if WBP.Config.BlockUnavailableAnimationIds ~= true then return false, nil end
    local ids = animationIds(animationData)

    -- v0.5: functional restored IDs may carry both a WolfBond ID and an old source ID.
    -- If either resolves to an active bucket, do not let a stale alias quarantine block playback.
    for i=1,#ids do
        local id = ids[i]
        if Registry and Registry.IsAnimationAvailable and Registry.IsAnimationAvailable(id) then
            return false, nil
        end
        if Registry and Registry.GetBucketNameForAnimationId and Registry.GetBucketNameForAnimationId(id, false) then
            return false, nil
        end
    end

    for i=1,#ids do
        local id = ids[i]
        if Registry and Registry.IsAnimationQuarantined and Registry.IsAnimationQuarantined(id) then
            return true, id
        end
    end
    return false, nil
end

function I.PatchIntimacyHandler()
    local Handler = WolfBondIntimacy and WolfBondIntimacy.AnimationHandler or nil
    if not Handler then
        local ok, module = pcall(require, "WolfBondIntimacy/WBI_AnimationHandler")
        if ok then Handler = module end
    end
    if not Handler then return false end

    if Handler.Play and I.playPatched ~= true then
        local oldPlay = Handler.Play
        Handler.Play = function(worldobjects, actors, animationData, options, callbacks)
            if WBP.Config.PublicFamilyFriendlyMode == true then
                print("[WolfBondPrivatePlatform] mature scene blocked by PublicFamilyFriendlyMode")
                return nil
            end
            if WBP.Config.AnimationPlaybackEnabled ~= true or WBP.Config.DirectAnimationPlaybackEnabled ~= true then
                -- HF75: log effective flags rather than a misleading generic
                -- failure if a higher-priority permission really is disabled.
                print("[WolfBondPrivatePlatform] mature animation playback disabled by config"
                    .. " play=" .. tostring(WBP.Config.AnimationPlaybackEnabled)
                    .. " direct=" .. tostring(WBP.Config.DirectAnimationPlaybackEnabled)
                    .. " mode=" .. tostring(TDDUPFamilyControls and TDDUPFamilyControls.GetPresentationMode
                        and TDDUPFamilyControls.GetPresentationMode() or "unknown"))
                return nil
            end
            local unavailable, unavailableId = isUnavailableAnimation(animationData)
            if unavailable then
                print("[WolfBondPrivatePlatform] blocked quarantined/unavailable animation id=" .. tostring(unavailableId))
                return nil
            end
            if not validateActors(actors or {}) then return nil end
            return oldPlay(worldobjects, actors, animationData, options, callbacks)
        end
        I.playPatched = true
    end

    if Handler.ActionEvents and I.registered ~= true then
        table.insert(Handler.ActionEvents.Start, function(action)
            local actors = U.getActors(action)
            if not validateActors(actors) then
                if action and action.forceStop then pcall(function() action:forceStop() end) end
                return
            end
            local bucketName, bucket = bucketFor(action)
            -- HF80: curated direct scenes have an explicit ScenePolicy even when
            -- excluded from the random registry. HF79 silently discarded these.
            if not Effects.IsAllowedBucket(bucketName, bucket, action) then
                -- This adapter observes a scene already approved by the main
                -- launch gate; never forcibly stop an animation because its
                -- metadata bucket is disabled for random selection.
                print("[TDDUP HF76 SceneOutcome] skip unsupported bucket=" .. tostring(bucketName))
                return
            end
            I.sceneStates[stateKey(action)] = { startedAt = U.nowMs(), bucketName = bucketName, bucket = bucket }
            -- The mature direct scene already has curated animation dialogue.
            -- Do not add the legacy random-bucket chatter stream to it.
            if bucketName and bucket then Dialogue.Begin(action, bucket) end
        end)

        table.insert(Handler.ActionEvents.Update, function(action)
            local st = I.sceneStates[stateKey(action)]
            if st and st.bucketName and st.bucket then Dialogue.Update(action, st.bucket) end
        end)

        local function finish(action, completed)
            local key = stateKey(action)
            local st = I.sceneStates[key]
            I.sceneStates[key] = nil
            if st then
                -- HF74: only a completed action gets physical, fertility, visual and
                -- hygiene outcomes. Cancellation only releases dialogue ownership.
                if completed then
                    local ok, err = pcall(function() Effects.Apply(action, st.startedAt) end)
                    if not ok then print("[TDDUP HF74] completion outcome failed: " .. tostring(err)) end
                end
                if st.bucketName and st.bucket then Dialogue.End(action, st.bucket) end
            end
        end

        table.insert(Handler.ActionEvents.Perform, function(action) finish(action, true) end)
        table.insert(Handler.ActionEvents.Stop, function(action) finish(action, false) end)

        I.registered = true
        print("[TDDUP HF76 SceneOutcome] animation completion adapter registered")
    end

    return I.registered or I.playPatched
end

function I.PatchTABAS()
    local okH, hygiene = pcall(require, "WolfBondSceneHygieneBridge/WBSHB_Main")
    if okH and hygiene and hygiene.PatchTABAS then
        hygiene.PatchTABAS()
        return
    end
    local function patchPerform(globalName, reason)
        local cls = _G[globalName]
        if not cls or cls.WolfBondPrivatePatched then return false end
        local old = cls.perform
        if type(old) ~= "function" then return false end
        cls.perform = function(self, ...)
            local result = old(self, ...)
            if self and self.character then
                local md = U.md(self.character)
                if md and md.WolfBondPrivate then
                    md.WolfBondPrivate.needsSceneShower = nil
                    md.WolfBondPrivate.needsTABASCleanup = nil
                    md.WolfBondPrivate.sceneHygieneWeight = nil
                    md.WolfBondPrivate.needBrushTeeth = nil
                    md.WolfBondNeedBrushTeeth = nil
                end
            end
            return result
        end
        cls.WolfBondPrivatePatched = true
        return true
    end
    patchPerform("TABAS_TakeShower", "TABAS_TakeShower")
    patchPerform("TABAS_TakeBathWashSelf", "TABAS_TakeBathWashSelf")
    patchPerform("TABAS_ImprovedShowerAction", "TABAS_ImprovedShowerAction")
    patchPerform("TABAS_ImprovedTubAction", "TABAS_ImprovedTubAction")
end

function I.TryRegister()
    if Registry and Registry.RebuildActiveAnimationIndex then pcall(function() Registry.RebuildActiveAnimationIndex() end) end
    I.PatchIntimacyHandler()
    I.PatchTABAS()
end

if Events and Events.OnGameStart then Events.OnGameStart.Add(function() I.TryRegister() end) end
if Events and Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function() I.TryRegister() end) end
local retryCount = 0
local function coarseRetry()
    retryCount = retryCount + 1
    I.TryRegister()
    if retryCount >= 5 and Events and Events.EveryOneMinute and Events.EveryOneMinute.Remove then
        pcall(function() Events.EveryOneMinute.Remove(coarseRetry) end)
    end
end
if Events and Events.EveryOneMinute then Events.EveryOneMinute.Add(coarseRetry) end

WBP.Integration = I
I.TryRegister()
return I
