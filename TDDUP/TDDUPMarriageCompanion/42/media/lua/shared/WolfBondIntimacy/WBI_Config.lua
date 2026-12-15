
require "WolfBondIntimacy/WBI_Init"

WolfBondIntimacy.Config = WolfBondIntimacy.Config or {}
local C = WolfBondIntimacy.Config

-- Functional private-build defaults.
C.Enabled = (C.Enabled ~= false)
C.PublicFamilyFriendlyMode = C.PublicFamilyFriendlyMode == true
C.AssetsEnabled = (C.AssetsEnabled ~= false)
C.AnimationEnabled = (C.AnimationEnabled ~= false)
C.BodyLocationsEnabled = (C.BodyLocationsEnabled ~= false)
C.UIEnabled = (C.UIEnabled ~= false)
C.EventHooksEnabled = (C.EventHooksEnabled ~= false)
C.DirectPlaybackEnabled = (C.DirectPlaybackEnabled ~= false)

-- Random scene selection stays opt-in. Direct/debug/story calls can play by id.
C.RandomPlaybackEnabled = C.RandomPlaybackEnabled == true
C.RandomRequiresAllowRandom = (C.RandomRequiresAllowRandom ~= false)

C.CommandName = C.CommandName or "WolfBondIntimacyPlatform"
C.DefaultDuration = tonumber(C.DefaultDuration) or 600
C.LockPositionDuringScenes = (C.LockPositionDuringScenes ~= false)
C.RestoreOriginalPosition = (C.RestoreOriginalPosition ~= false)
C.EnableDevContextMenu = C.EnableDevContextMenu == true
C.Debug = C.Debug == true

-- Chatter/scene ownership.
C.SuppressWolfBondChatterDuringScenes = (C.SuppressWolfBondChatterDuringScenes ~= false)
C.ClearWolfBondChatterQueueOnSceneStart = (C.ClearWolfBondChatterQueueOnSceneStart ~= false)

-- Scene dressing / effect assets.
C.SceneDressingEnabled = false -- HF78 lean build omits world residue
C.AllowRawSpritePlacement = C.AllowRawSpritePlacement == true
C.EnableLegacyCompletionFx = C.EnableLegacyCompletionFx == true
C.LegacyFxApplyOverlay = false -- HF78 asset removed
C.LegacyFxApplyFloorSprite = false -- HF78 asset removed
C.LegacyFxPlaySounds = (C.LegacyFxPlaySounds ~= false)

-- Private build sound events. Public/no-animation forks can set this false.
C.SoundEventsEnabled = (C.SoundEventsEnabled ~= false)

-- Clothing handling. This is scene undress/redress, not censor clothing.
C.AutoUndressForScenes = (C.AutoUndressForScenes ~= false)
C.AutoRedressAfterScenes = (C.AutoRedressAfterScenes ~= false)
C.AutoUndressUseTABASFilterWhenAvailable = (C.AutoUndressUseTABASFilterWhenAvailable ~= false)
C.AutoUndressClothingOnly = (C.AutoUndressClothingOnly ~= false)
C.AutoUndressKeepJewelry = (C.AutoUndressKeepJewelry ~= false)
C.AutoUndressKeepShoes = C.AutoUndressKeepShoes == true
C.AutoUndressDebug = C.AutoUndressDebug == true
C.AutoRedressDelayWhenCensored = C.AutoRedressDelayWhenCensored == true
C.AutoUndressDropClothesToFloor = (C.AutoUndressDropClothesToFloor ~= false)
C.AutoUndressFloorScatter = tonumber(C.AutoUndressFloorScatter) or 0.42
C.AutoUndressImmediateForNonLocalActors = (C.AutoUndressImmediateForNonLocalActors ~= false)
C.AutoUndressResetStaleSceneState = (C.AutoUndressResetStaleSceneState ~= false)
C.SceneFunctionalRasEnabled = (C.SceneFunctionalRasEnabled ~= false)
C.SceneFunctionalRasDebug = C.SceneFunctionalRasDebug == true

-- p5d: scene presentation is separate from censorship. These are private-test defaults.
C.PrivateScenePresentationEnabled = (C.PrivateScenePresentationEnabled ~= false)
C.PrivateScenePresentationAutoOverlay = C.PrivateScenePresentationAutoOverlay == true
C.PrivateScenePresentationReleaseOverlayOnEnd = (C.PrivateScenePresentationReleaseOverlayOnEnd ~= false)
C.PrivateSceneSoundFallbackEnabled = C.PrivateSceneSoundFallbackEnabled == true
C.PrivateSceneDialogueUsePairedDialogue = (C.PrivateSceneDialogueUsePairedDialogue ~= false)
C.AllowPrivateSceneDialogueWhileSuppressingChatter = (C.AllowPrivateSceneDialogueWhileSuppressingChatter ~= false)

-- User/context toggle censorship. Uses UI overlay only.
C.CensorshipDefaultEnabled = C.CensorshipDefaultEnabled == true
-- p3: avoid duplicate overlay/debug roots. The primary overlay context is WolfBondIntimacyAssets_B42;
-- private scene triggers live in WolfBondPrivatePlatform/WBP_IntimacyContextMenu.
if C.CensorshipContextMenu == nil then
    C.CensorshipContextMenu = false
else
    C.CensorshipContextMenu = C.CensorshipContextMenu == true
end
C.CensorshipApplyOverlay = false
C.CensorshipMuteSounds = (C.CensorshipMuteSounds ~= false)
C.CensorshipClearOverlayOnSceneEnd = (C.CensorshipClearOverlayOnSceneEnd ~= false)
C.CensorshipDebug = C.CensorshipDebug == true
-- p2: fallback ISPanel is opt-in only. The primary privacy overlay is WolfBondIntimacyAssets_B42.
-- A full-screen fallback panel can steal mouse input if created during OnGameStart.
if C.CensorshipScreenFallback == nil then
    C.CensorshipScreenFallback = false
else
    C.CensorshipScreenFallback = C.CensorshipScreenFallback == true
end
C.CensorshipScreenDebug = C.CensorshipScreenDebug == true
C.CensorshipScreenLabel = (C.CensorshipScreenLabel ~= false)
C.CensorshipMinimumSeconds = tonumber(C.CensorshipMinimumSeconds) or 9
-- HF59 presentation mode. The blackout card is presentation-only; it does not
-- replace consent, relationship, hygiene, ScenePolicy, or fertility resolution.
C.ImpliedSceneText = C.ImpliedSceneText or "A private moment passes..."
C.ImpliedSceneDurationTicks = tonumber(C.ImpliedSceneDurationTicks) or 450
if C.CensorshipPostUIDraw == nil then
    C.CensorshipPostUIDraw = false
else
    C.CensorshipPostUIDraw = C.CensorshipPostUIDraw == true
end

-- Optional integrations.
C.AnatomyPropDebug = C.AnatomyPropDebug == true
C.AnatomyPropHideRas = (C.AnatomyPropHideRas ~= false)
C.AnatomyPropDefaultEnabled = C.AnatomyPropDefaultEnabled == true
C.AnatomyPropRequireOptIn = (C.AnatomyPropRequireOptIn ~= false)
C.SceneHygieneDebug = C.SceneHygieneDebug == true
C.BlockScenesWhenCarryingBaby = (C.BlockScenesWhenCarryingBaby ~= false)

WolfBondIntimacy.AnimationData = WolfBondIntimacy.AnimationData or {}
WolfBondIntimacy.AnimationById = WolfBondIntimacy.AnimationById or {}

local function hasTag(data, tag)
    if not data or not data.tags then return false end
    for i = 1, #data.tags do
        if tostring(data.tags[i]) == tostring(tag) then return true end
    end
    return false
end

function WolfBondIntimacy.RegisterAnimation(data)
    if not data or not data.id then return false end
    data.available = data.available ~= false
    data.allowDirectPlay = data.allowDirectPlay ~= false

    -- Random playback is intentionally not implied by "available".
    if data.allowRandom == nil then data.allowRandom = false end
    if hasTag(data, "Solo") and data.allowRandom == nil then data.allowRandom = false end

    WolfBondIntimacy.AnimationById[data.id] = data

    local replaced = false
    for i = 1, #(WolfBondIntimacy.AnimationData or {}) do
        if WolfBondIntimacy.AnimationData[i] and WolfBondIntimacy.AnimationData[i].id == data.id then
            WolfBondIntimacy.AnimationData[i] = data
            replaced = true
            break
        end
    end
    if not replaced then table.insert(WolfBondIntimacy.AnimationData, data) end
    return true
end

return C
