
require "WolfBondIntimacy/WBI_Config"
local function adultAddonActive()
    if TDDUPAdultContent and TDDUPAdultContent.Installed == true then return true end
    if not getActivatedMods then return false end
    local ok, mods = pcall(getActivatedMods)
    if not ok or not mods then return false end
    if mods.contains then
        local okContains, yes = pcall(function() return mods:contains("TDDUPAdultContent") end)
        if okContains then return yes == true end
    end
    return false
end

local adultAnimationsLoaded = false
if adultAddonActive() then
    local ok = pcall(require, "WolfBondIntimacy/WBI_Animations")
    adultAnimationsLoaded = ok == true
end

local Main = WolfBondIntimacy.Client or {}
WolfBondIntimacy.Client = Main

Main.AnimationUtils = require "WolfBondIntimacy/WBI_AnimationUtils"
Main.AnimationHandler = require "WolfBondIntimacy/WBI_AnimationHandler"

pcall(require, "WolfBondIntimacy/WBI_ActionEvents")
pcall(require, "WolfBondIntimacy/WBI_OverlayBridge")
pcall(require, "WolfBondIntimacy/WBI_Censorship")
pcall(require, "WolfBondIntimacy/WBI_ChatterSuppression")
pcall(require, "WolfBondIntimacy/WBI_FamilySafetyGate")
if adultAddonActive() then
    pcall(require, "WolfBondIntimacy/WBI_SceneDressing")
    pcall(require, "WolfBondIntimacy/WBI_LegacyFxBridge")
end
pcall(require, "WolfBondIntimacy/WBI_PrivateScenePresentation")
if adultAddonActive() then
    pcall(require, "WolfBondIntimacy/WBI_RasFunctionalSceneBridge")
end

local function cfg() return WolfBondIntimacy and WolfBondIntimacy.Config or {} end

local function adultAssetsReady()
    -- Implied metadata never qualifies as actual action media. A declared mod
    -- without a successfully loaded real registry is not an animation provider.
    if not adultAddonActive() then return false end
    local real = WolfBondIntimacy and WolfBondIntimacy.AnimationById or nil
    local data = real and real.Bond_Missionary or nil
    local job = data and data.actors and data.actors[1] or nil
    return job ~= nil and job.stages and job.stages[1]
        and type(job.stages[1].perform) == "string"
end

Main.HasAdultAssets = adultAssetsReady

local function checkImpliedGate(actors, data, options)
    if not actors or #actors ~= 2 or actors[1] == actors[2] then return false, "two_distinct_adults_required" end
    local okSafety, safety = pcall(require, "WolfBondPrivatePlatform/WBP_FamilySafety")
    if not okSafety or not safety or not safety.ValidateActors then return false, "family_gate_missing" end
    local allowed, blocked = safety.ValidateActors(actors)
    if not allowed then
        if safety.ReportBlocked then safety.ReportBlocked(blocked) end
        return false, "family_safety"
    end
    for i = 1, 2 do
        local a = actors[i]
        if not a or (a.isDead and a:isDead()) then return false, "actor_unavailable" end
    end
    if options.WBR_gate and options.WBR_gate.consentGranted == true then return true end
    -- The normal WBR hook calls us with WBR_gate already approved. Protect
    -- early/direct calls too; fail closed if the normal gate is not available.
    local ok, gate = pcall(require, "WolfBondRelationship/WBR_Gatekeeper")
    if not ok or not gate or not gate.RollConsent then return false, "consent_gate_missing" end
    local consent = gate.RollConsent(actors[1], actors[2], data, options)
    options.WBR_gate = consent
    return consent and consent.consentGranted == true, "consent_denied"
end

local function playImplied(actors, data, options, callbacks)
    local allowed, reason = checkImpliedGate(actors, data, options)
    if not allowed then
        print("[TDDUP HF68] implied scene rejected reason=" .. tostring(reason))
        return nil
    end
    local ok, I = pcall(require, "WolfBondIntimacy/WBI_ImpliedScene")
    if not ok or not I or not I.Play then return nil end
    options.enableSounds = false
    options.noUndress = true
    options.forcePrivacyOverlay = true
    return I.Play(actors, data, options, callbacks)
end

Main.PlayImpliedApproved = playImplied

local function actorCounts(actors)
    local males, females = 0, 0
    for i = 1, #(actors or {}) do
        local a = actors[i]
        local isFemale = false
        if a and a.isFemale then
            local ok, result = pcall(function() return a:isFemale() end)
            isFemale = ok and result == true
        end
        if isFemale then females = females + 1 else males = males + 1 end
    end
    return males, females
end

function Main.PlayById(actors, animationId, options, callbacks)
    options = options or {}
    -- HF75: direct API callers and gate bypasses also honor live presentation.
    if TDDUPFamilyControls and TDDUPFamilyControls.SyncPresentationForPlayback then
        local okSync, err = pcall(TDDUPFamilyControls.SyncPresentationForPlayback, "WBI_PlayById")
        if not okSync then print("[TDDUP HF75 PresentationSync] failed " .. tostring(err)) end
    end
    if cfg().PublicFamilyFriendlyMode == true then return nil end
    local data = Main.AnimationUtils.getById(animationId)
    if not data then return nil end
    local mode = TDDUPFamilyControls and TDDUPFamilyControls.GetPresentationMode
        and TDDUPFamilyControls.GetPresentationMode() or "onscreen"
    if mode == "implied" or not adultAssetsReady() or data.impliedOnly == true
        or cfg().AnimationEnabled == false or cfg().DirectPlaybackEnabled == false
    then
        return playImplied(actors, data, options, callbacks)
    end
    return Main.AnimationHandler.Play(nil, actors, data, options, callbacks)
end

function Main.PlayRandom(actors, tags, options, callbacks)
    options = options or {}
    if TDDUPFamilyControls and TDDUPFamilyControls.SyncPresentationForPlayback then
        local okSync, err = pcall(TDDUPFamilyControls.SyncPresentationForPlayback, "WBI_PlayRandom")
        if not okSync then print("[TDDUP HF75 PresentationSync] failed " .. tostring(err)) end
    end
    if cfg().PublicFamilyFriendlyMode == true then return nil end
    if adultAssetsReady() ~= true then
        if cfg().Debug == true then print("[WolfBondIntimacy] optional adult asset pack not installed; random playback unavailable") end
        return nil
    end
    if cfg().RandomPlaybackEnabled ~= true and options.allowRandom ~= true then
        if cfg().Debug == true then print("[WolfBondIntimacy] random playback skipped: disabled") end
        return nil
    end
    local males, females = actorCounts(actors)
    local data = Main.AnimationUtils.getRandomAnimation(#(actors or {}), males, females, tags or {}, {"Fear","Coercive","Zombie","Bandit"}, true)
    if not data then
        if cfg().Debug == true then print("[WolfBondIntimacy] no matching random animation for requested tags") end
        return nil
    end
    return Main.AnimationHandler.Play(nil, actors, data, options, callbacks)
end

function Main.GetStatus()
    local status = WolfBondIntimacy.GetStatus()
    status.registeredAnimations = Main.AnimationUtils.count and Main.AnimationUtils.count() or 0
    status.directCandidates = Main.AnimationUtils.directCount and Main.AnimationUtils.directCount() or 0
    status.randomCandidates = Main.AnimationUtils.randomCount and Main.AnimationUtils.randomCount() or 0
    status.adultAssetAddon = adultAssetsReady()
    status.impliedAvailable = true
    return status
end

return Main
