-- TDDUP Family Controls Integration
-- HF22 bridge layer for optional FamilyCore + PrivateAdultAddon modules.
-- This file owns feature-resolution and safe runtime guards. It does not delete saved data.

TDDUPFamilyControls = TDDUPFamilyControls or {}
local C = TDDUPFamilyControls

C.VERSION = "0.8-hf75-presentation-runtime-sync"
C.savedModes = C.savedModes or {}
C.appliedCount = tonumber(C.appliedCount) or 0
C.wrapperCount = tonumber(C.wrapperCount) or 0
C.lastStatus = C.lastStatus or {}
C.retryTicks = tonumber(C.retryTicks) or 0

C.OPTION_DEFS = C.OPTION_DEFS or {
    { id = "AdultContentEnabled", label = "Adult content", default = true },
    { id = "MatureDialogueEnabled", label = "Adult scene dialogue", default = true },
    { id = "IntimacySoundsEnabled", label = "Intimacy sound effects", default = true },
    { id = "PregnancyEnabled", label = "Pregnancy", default = true },
    { id = "InseminationEnabled", label = "Conception and insemination", default = true },
    { id = "LactationEnabled", label = "Lactation", default = true },
    { id = "InfantsEnabled", label = "Infants and newborns", default = true },
    { id = "ChildrenEnabled", label = "Children and growth", default = true },
    { id = "FamilyMoodEffectsEnabled", label = "Family mood effects", default = true },
    { id = "DesireAttractionSignalsEnabled", label = "Attraction and desire", default = true },
    { id = "PrivateHygieneEffectsEnabled", label = "Private hygiene effects", default = true },
    { id = "SceneClothingGrimeEnabled", label = "Clothing grime", default = true },
    { id = "FamilyRelatedItemsEnabled", label = "Family and relationship items", default = true },
    { id = "FamilyImmersionEnabled", label = "Marriage memorabilia", default = true },
    { id = "TraitRecognitionDialogueEnabled", label = "Trait-based relationship dialogue", default = true },
}

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback, b, c end
        return a, b, c
    end
    print("[TDDUPFamilyControls] " .. tostring(label) .. " failed: " .. tostring(a))
    return fallback
end

local function asBool(v, fallback)
    if v == nil then return fallback == true end
    if v == true or v == false then return v end
    local s = string.lower(tostring(v))
    if s == "true" or s == "1" or s == "yes" or s == "enabled" then return true end
    if s == "false" or s == "0" or s == "no" or s == "disabled" then return false end
    return fallback == true
end

local function defFor(id)
    for _, def in ipairs(C.OPTION_DEFS or {}) do
        if def.id == id then return def end
    end
    return nil
end

local function normalizePresentationMode(value, fallback)
    local n = tonumber(value)
    if n == 2 then return "implied" end
    if n == 1 then return "onscreen" end
    local text = string.lower(tostring(value or ""))
    if text == "implied" or text == "2" or text == "off" or text == "disabled" then return "implied" end
    if text == "onscreen" or text == "on_screen" or text == "on screen" or text == "1" or text == "on" or text == "enabled" then return "onscreen" end
    return fallback == "implied" and "implied" or "onscreen"
end

local function normalizeDialogueMode(value, fallback)
    local n = tonumber(value)
    if n == 1 then return "both" end
    if n == 2 then return "onscreen" end
    if n == 3 then return "implied" end
    if n == 4 then return "off" end
    local text = string.lower(tostring(value or ""))
    if text == "both" or text == "all" then return "both" end
    if text == "onscreen" or text == "on_screen" or text == "on screen" then return "onscreen" end
    if text == "implied" then return "implied" end
    if text == "off" or text == "disabled" or text == "none" then return "off" end
    return fallback or "both"
end

local function liveComboValue(combo)
    if not combo then return nil end
    local ok, value = pcall(function()
        if combo.getValue then return combo:getValue() end
        return combo.selected
    end)
    if ok then return tonumber(value) end
    return nil
end

function C.GetLivePresentationOverride()
    local combo = C.ModOptions and C.ModOptions.presentationCombo or nil
    local n = liveComboValue(combo)
    if n == 2 then return "onscreen" end
    if n == 3 then return "implied" end
    if n == 1 then return "default" end
    return nil
end

function C.GetLiveDialogueOverride()
    local combo = C.ModOptions and C.ModOptions.dialogueCombo or nil
    local n = liveComboValue(combo)
    if n == 2 then return "both" end
    if n == 3 then return "onscreen" end
    if n == 4 then return "implied" end
    if n == 5 then return "off" end
    if n == 1 then return "default" end
    return nil
end

function C.GetSandboxPresentationMode()
    local sv = C.EnsureSandbox and C.EnsureSandbox() or nil
    if sv and sv.IntimacyPresentationMode ~= nil then
        return normalizePresentationMode(sv.IntimacyPresentationMode, "onscreen")
    end
    -- HF59 migration: old saves only have AdultAnimationPlaybackEnabled. Preserve
    -- that intent instead of silently changing their presentation preference.
    if sv and sv.AdultAnimationPlaybackEnabled ~= nil then
        return asBool(sv.AdultAnimationPlaybackEnabled, true) and "onscreen" or "implied"
    end
    return "onscreen"
end

function C.SetPresentationOverride(mode)
    mode = string.lower(tostring(mode or "default"))
    if mode ~= "onscreen" and mode ~= "implied" then mode = "default" end
    C.savedModes.IntimacyPresentationMode = mode
    print("[TDDUPIntimacyPresentation] mod option changed mode=" .. tostring(mode))
    C.ApplyAll("mod_options_changed:IntimacyPresentationMode")
    return true
end

function C.GetPresentationOverride()
    local mode = string.lower(tostring(C.savedModes.IntimacyPresentationMode or "default"))
    if mode ~= "onscreen" and mode ~= "implied" then return "default" end
    return mode
end

function C.GetPresentationMode()
    -- HF60: read the live PZAPI combobox first. HF59 relied only on its saved
    -- callback mirror, so changing Mod Options could leave gameplay on Sandbox
    -- On Screen until a later persistence/apply cycle.
    local live = C.GetLivePresentationOverride and C.GetLivePresentationOverride() or nil
    if live == "onscreen" or live == "implied" then return live end
    local mode = C.GetPresentationOverride()
    if mode == "onscreen" or mode == "implied" then return mode end
    return C.GetSandboxPresentationMode()
end

function C.GetSandboxDialogueMode()
    local sv = C.EnsureSandbox and C.EnsureSandbox() or nil
    return normalizeDialogueMode(sv and sv.IntimacyDialogueMode or 1, "both")
end

function C.SetDialogueOverride(mode)
    mode = string.lower(tostring(mode or "default"))
    if mode ~= "both" and mode ~= "onscreen" and mode ~= "implied" and mode ~= "off" then mode = "default" end
    C.savedModes.IntimacyDialogueMode = mode
    print("[TDDUPIntimacyDialogue] mod option changed mode=" .. tostring(mode))
    C.ApplyAll("mod_options_changed:IntimacyDialogueMode")
    return true
end

function C.GetDialogueOverride()
    local mode = string.lower(tostring(C.savedModes.IntimacyDialogueMode or "default"))
    if mode ~= "both" and mode ~= "onscreen" and mode ~= "implied" and mode ~= "off" then return "default" end
    return mode
end

function C.GetIntimacyDialogueMode()
    local live = C.GetLiveDialogueOverride and C.GetLiveDialogueOverride() or nil
    if live and live ~= "default" then return live end
    local mode = C.GetDialogueOverride()
    if mode ~= "default" then return mode end
    return C.GetSandboxDialogueMode()
end

function C.ShouldEmitIntimacyDialogue(presentation)
    if C.IsEnabled and C.IsEnabled("MatureDialogueEnabled") ~= true then return false end
    presentation = normalizePresentationMode(presentation or C.GetPresentationMode(), "onscreen")
    local mode = C.GetIntimacyDialogueMode()
    if mode == "off" then return false end
    if mode == "both" then return true end
    return mode == presentation
end

function C.EnsureSandbox()
    if not SandboxVars then return nil end
    SandboxVars.TDDUP = SandboxVars.TDDUP or {}
    SandboxVars.TDDUPFamilyControls = SandboxVars.TDDUPFamilyControls or {}

    -- HF28: all visible Sandbox options are registered in the proven
    -- TDDUP.* namespace on the MarriageCompanion page.  TDDUP is canonical.
    -- The old TDDUPFamilyControls table remains only as a compatibility mirror.
    local active = SandboxVars.TDDUP
    local family = SandboxVars.TDDUPFamilyControls
    for _, def in ipairs(C.OPTION_DEFS or {}) do
        if active[def.id] == nil and family[def.id] ~= nil then
            active[def.id] = family[def.id]
        end
        if active[def.id] == nil then
            active[def.id] = def.default == true
        end
        family[def.id] = active[def.id]
        active["Family_" .. def.id] = active[def.id]
    end
    if active.IntimacyPresentationMode == nil then
        if family.IntimacyPresentationMode ~= nil then
            active.IntimacyPresentationMode = family.IntimacyPresentationMode
        elseif active.AdultAnimationPlaybackEnabled ~= nil then
            active.IntimacyPresentationMode = asBool(active.AdultAnimationPlaybackEnabled, true) and 1 or 2
        else
            active.IntimacyPresentationMode = 1
        end
    end
    family.IntimacyPresentationMode = active.IntimacyPresentationMode
    if active.IntimacyDialogueMode == nil then
        if family.IntimacyDialogueMode ~= nil then active.IntimacyDialogueMode = family.IntimacyDialogueMode
        else active.IntimacyDialogueMode = 1 end
    end
    family.IntimacyDialogueMode = active.IntimacyDialogueMode
    return active
end

function C.GetSandboxValue(id)
    local def = defFor(id)
    local fallback = def and def.default == true
    local sv = C.EnsureSandbox()
    if not sv then return fallback end
    return asBool(sv[id], fallback)
end

function C.SetOverrideMode(id, mode)
    if not defFor(id) then return false end
    mode = tostring(mode or "default")
    if mode ~= "enabled" and mode ~= "disabled" then mode = "default" end
    C.savedModes[id] = mode
    C.ApplyAll("mod_options_changed:" .. tostring(id))
    return true
end

function C.GetOverrideMode(id)
    local mode = tostring(C.savedModes[id] or "default")
    if mode ~= "enabled" and mode ~= "disabled" then return "default" end
    return mode
end

function C.IsEnabled(id)
    local mode = C.GetOverrideMode(id)
    if mode == "enabled" then return true end
    if mode == "disabled" then return false end
    return C.GetSandboxValue(id)
end

function C.GetResolved()
    local r = {}
    for _, def in ipairs(C.OPTION_DEFS or {}) do
        r[def.id] = C.IsEnabled(def.id)
    end
    r.IntimacyPresentationMode = C.GetPresentationMode()
    r.IntimacyDialogueMode = C.GetIntimacyDialogueMode()
    -- Compatibility value for old private-platform code. HF59 treats this as a
    -- derived presentation flag, no longer as a separate user-facing option.
    r.AdultAnimationPlaybackEnabled = r.IntimacyPresentationMode == "onscreen"

    -- Hard dependencies. These do not rewrite the user's saved options; they only
    -- describe what the bridge will actually permit at runtime.
    if r.AdultContentEnabled ~= true then
        r.AdultAnimationPlaybackEnabled = false
        r.MatureDialogueEnabled = false
        r.PrivateHygieneEffectsEnabled = false
        r.SceneVisualEffectsEnabled = false
        r.InseminationEnabled = false
    end
    if r.PregnancyEnabled ~= true then
        r.InseminationEnabled = false
    end
    if r.InfantsEnabled ~= true then
        -- Lactation can exist as saved state, but active milk/baby handoff is blocked
        -- when infants are disabled to avoid orphaned BabyCare paths.
        r.LactationEnabled = false
    end
    return r
end

local function originalBucket(tbl)
    if type(tbl) ~= "table" then return nil end
    tbl.__TDDUPFamilyControlsOriginal = tbl.__TDDUPFamilyControlsOriginal or {}
    return tbl.__TDDUPFamilyControlsOriginal
end

function C.SetConfigBool(tbl, key, enabled, defaultWhenMissing)
    if type(tbl) ~= "table" or key == nil then return false end
    local orig = originalBucket(tbl)
    if orig[key] == nil then orig[key] = tbl[key] end

    if enabled == true then
        if orig[key] ~= nil then tbl[key] = orig[key]
        else tbl[key] = defaultWhenMissing == true end
    else
        tbl[key] = false
    end
    return true
end

function C.SetConfigInverseBool(tbl, key, invertedEnabled, defaultWhenMissing)
    if type(tbl) ~= "table" or key == nil then return false end
    local orig = originalBucket(tbl)
    if orig[key] == nil then orig[key] = tbl[key] end

    if invertedEnabled == true then
        tbl[key] = true
    else
        if orig[key] ~= nil then tbl[key] = orig[key]
        else tbl[key] = defaultWhenMissing == true end
    end
    return true
end

function C.SetConfigNumber(tbl, key, enabled, disabledValue, defaultWhenMissing)
    if type(tbl) ~= "table" or key == nil then return false end
    local orig = originalBucket(tbl)
    if orig[key] == nil then orig[key] = tbl[key] end

    if enabled == true then
        if tonumber(orig[key]) ~= nil then tbl[key] = orig[key]
        else tbl[key] = defaultWhenMissing end
    else
        tbl[key] = disabledValue
    end
    return true
end

function C.SetBooleanPattern(tbl, token, enabled)
    if type(tbl) ~= "table" then return 0 end
    token = string.lower(tostring(token or ""))
    if token == "" then return 0 end
    local count = 0
    for key, value in pairs(tbl) do
        if type(key) == "string" and type(value) == "boolean" then
            if string.find(string.lower(key), token, 1, true) then
                C.SetConfigBool(tbl, key, enabled, value)
                count = count + 1
            end
        end
    end
    return count
end

function C.ApplyPrivatePlatform(r)
    local WBP = WolfBondPrivatePlatform
    if type(WBP) ~= "table" then return false end
    WBP.Config = WBP.Config or {}
    local cfg = WBP.Config
    local adult = r.AdultContentEnabled == true
    local visual = adult and r.AdultAnimationPlaybackEnabled == true
    local mood = adult and r.FamilyMoodEffectsEnabled == true
    local hygiene = adult and r.PrivateHygieneEffectsEnabled == true
    local pregnancy = r.PregnancyEnabled == true
    local insemination = adult and pregnancy and r.InseminationEnabled == true
    local lactation = r.LactationEnabled == true
    local related = r.FamilyRelatedItemsEnabled == true

    C.SetConfigInverseBool(cfg, "PublicFamilyFriendlyMode", not adult, false)
    -- HF75: These two playback permissions are user-controlled outputs, not
    -- optional upstream feature defaults. Do not restore an earlier cached
    -- false value when a save switches from Implied to On Screen.
    cfg.AnimationPlaybackEnabled = visual
    cfg.DirectAnimationPlaybackEnabled = visual
    -- Random selection remains opt-in, even when direct animation is enabled.
    C.SetConfigBool(cfg, "RandomAnimationPlaybackEnabled", adult and visual, false)
    C.SetConfigBool(cfg, "SceneFunctionalRasEnabled", visual, true)
    C.SetConfigBool(cfg, "PublicNoAnimationImpliesScene", adult, true)

    C.SetConfigBool(cfg, "EnablePrivateIntimacyContextMenu", adult and related, true)
    C.SetConfigBool(cfg, "EnablePrivateIntimacyInteractionWheel", adult and related, true)
    C.SetConfigBool(cfg, "PrivateIntimacyContextShowHighDesire", adult and related and r.DesireAttractionSignalsEnabled == true, true)
    C.SetConfigBool(cfg, "PrivateIntimacyContextShowDebugForce", false, false)

    C.SetConfigBool(cfg, "DialogueEnabled", adult and r.MatureDialogueEnabled == true, true)
    C.SetConfigBool(cfg, "DialogueDuringScenes", adult and r.MatureDialogueEnabled == true, true)
    C.SetConfigBool(cfg, "DialogueEnding", adult and r.MatureDialogueEnabled == true, true)

    C.SetConfigBool(cfg, "ApplyBondingEffects", mood, true)
    C.SetConfigBool(cfg, "ApplyHygieneEffects", hygiene, true)
    C.SetConfigBool(cfg, "ApplyDirtyHands", hygiene, true)
    C.SetConfigBool(cfg, "ApplyHMLOralBrushNeed", hygiene, true)
    C.SetConfigBool(cfg, "ApplyTABASCleanupFlags", hygiene, true)

    C.SetConfigBool(cfg, "FertilityEnabled", pregnancy, true)
    C.SetConfigBool(cfg, "PregnancyEnabled", pregnancy, true)
    C.SetConfigBool(cfg, "RedDaysExportToPregnancy", pregnancy, true)
    C.SetConfigNumber(cfg, "InseminationViabilityHours", insemination, 0, 72)

    C.SetConfigBool(cfg, "AllowLactationAidInduction", lactation and related, true)
    C.SetConfigBool(cfg, "BlockScenesWhenCarryingBaby", true, true)
    C.SetConfigBool(cfg, "BlockScenesWithChildActors", true, true)

    return true
end

function C.ApplyIntimacyPlatform(r)
    local WBI = WolfBondIntimacy
    if type(WBI) ~= "table" then return false end
    WBI.Config = WBI.Config or {}
    local cfg = WBI.Config
    local adult = r.AdultContentEnabled == true
    local visual = adult and r.AdultAnimationPlaybackEnabled == true

    C.SetConfigBool(cfg, "Enabled", adult, true)
    C.SetConfigInverseBool(cfg, "PublicFamilyFriendlyMode", not adult, false)
    -- HF75: mirror the effective Sandbox/Mod Options presentation directly.
    -- Cached config originals may reflect an earlier Implied load; they are
    -- not authoritative after the player selects On Screen during this save.
    cfg.AssetsEnabled = visual
    cfg.AnimationEnabled = visual
    cfg.BodyLocationsEnabled = visual
    C.SetConfigBool(cfg, "UIEnabled", adult, true)
    C.SetConfigBool(cfg, "EventHooksEnabled", adult, true)
    cfg.DirectPlaybackEnabled = visual
    C.SetConfigBool(cfg, "RandomPlaybackEnabled", adult and visual, false)
    -- HF74: scene dressing follows scene outcome policy, NOT animation display.
    -- Implied scenes can carry the same post-scene consequences when privacy
    -- and visual toggles allow them, without playing any animation.
    C.SetConfigBool(cfg, "SceneDressingEnabled", false, true)
    C.SetConfigBool(cfg, "SoundEventsEnabled", visual and r.IntimacySoundsEnabled == true, true)
    C.SetConfigBool(cfg, "LegacyFxPlaySounds", visual and r.IntimacySoundsEnabled == true, true)
    C.SetConfigBool(cfg, "EnableDevContextMenu", false, false)
    return true
end

function C.ApplyFamilyCore(r)
    if type(WolfBond) ~= "table" then return false end
    WolfBond.Config = WolfBond.Config or {}
    local cfg = WolfBond.Config

    local pregnancy = r.PregnancyEnabled == true
    local lactation = r.LactationEnabled == true
    local infants = r.InfantsEnabled == true
    local children = r.ChildrenEnabled == true
    local mood = r.FamilyMoodEffectsEnabled == true
    local desire = r.DesireAttractionSignalsEnabled == true
    local adult = r.AdultContentEnabled == true

    -- Mood/effect layer.
    C.SetConfigBool(cfg, "familyEmotionHubEnabled", mood, true)
    C.SetConfigBool(cfg, "familyEmotionHubDialogueEnabled", mood, true)
    C.SetConfigBool(cfg, "familyEmotionHubPatchDialoguePack", mood, true)
    C.SetConfigBool(cfg, "familyAwarenessEffectsEnabled", mood, true)
    C.SetConfigBool(cfg, "familyEffectsLedgerEnabled", mood, true)
    C.SetConfigBool(cfg, "familyEffectsLedgerStatEffects", mood, true)
    C.SetConfigBool(cfg, "bondEffectsEnabled", mood, true)
    C.SetConfigBool(cfg, "bondEffectsApplyMood", mood, true)
    C.SetConfigBool(cfg, "bondEffectsApplyStress", mood, true)
    C.SetConfigBool(cfg, "bondEffectsApplyPanic", mood, true)

    -- Pregnancy / birth / lactation / infant / child layers.
    C.SetConfigBool(cfg, "pregnancySupportAdvisorEnabled", pregnancy, true)
    C.SetConfigBool(cfg, "pregnancySupportAdvisorApplyEffects", pregnancy and mood, true)
    C.SetConfigBool(cfg, "familyPregnancyLoopToolsEnabled", pregnancy, true)
    C.SetConfigBool(cfg, "familyLifecycleAutoBirthFromHub", false, true) -- HF56: labor completion explicitly owns birth
    C.SetConfigBool(cfg, "familyLifecycleBirthActuatorEnabled", pregnancy and infants, true)
    C.SetConfigBool(cfg, "familyLifecycleAutoCreateNewborn", pregnancy and infants, true)
    C.SetConfigBool(cfg, "familyLifecycleActuatorsEnabled", pregnancy or infants or children, true)
    C.SetConfigBool(cfg, "familyLifecycleRequirePregnancyCarrier", pregnancy, true)
    C.SetConfigBool(cfg, "familyNewbornChildActuatorEnabled", infants and children, true)
    C.SetConfigBool(cfg, "familyNewbornChildAutoConvertReady", infants and children, true)

    -- Prefix passes catch late-loaded booleans without touching numeric tuning.
    -- Apply broad mood/desire first, then baby/child gates last so childEmotion and
    -- childBaby flags cannot be accidentally re-enabled by generic emotion passes.
    C.SetBooleanPattern(cfg, "emotion", mood)
    C.SetBooleanPattern(cfg, "wif", desire)
    C.SetBooleanPattern(cfg, "pregnancy", pregnancy)
    C.SetBooleanPattern(cfg, "lactation", lactation)
    C.SetBooleanPattern(cfg, "privateadult", adult)
    C.SetBooleanPattern(cfg, "child", children)
    C.SetBooleanPattern(cfg, "newborn", infants)
    C.SetBooleanPattern(cfg, "baby", infants)

    -- Combined infant/child bridge flags should shut off if either side is disabled.
    if infants ~= true or children ~= true then
        for key, value in pairs(cfg) do
            local lk = type(key) == "string" and string.lower(key) or ""
            if type(value) == "boolean" and string.find(lk, "child", 1, true)
                and (string.find(lk, "baby", 1, true) or string.find(lk, "newborn", 1, true) or string.find(lk, "toddler", 1, true))
            then
                C.SetConfigBool(cfg, key, false, value)
            end
        end
    end

    if type(WolfBondRelationship) == "table" then
        WolfBondRelationship.Config = WolfBondRelationship.Config or {}
        local rcfg = WolfBondRelationship.Config
        if type(rcfg.PregnancyBridge) == "table" then
            C.SetConfigBool(rcfg.PregnancyBridge, "Enabled", pregnancy, true)
        end
        if type(rcfg.RedDays) == "table" then
            C.SetConfigBool(rcfg.RedDays, "Enabled", pregnancy or desire, true)
        end
        if desire ~= true and type(rcfg.DesireWeights) == "table" then
            -- Keep the scorer stable but zero relationship extras that act like attraction/desire spice.
            C.SetConfigNumber(rcfg.DesireWeights, "Affection", false, 0, 0.15)
            C.SetConfigNumber(rcfg.DesireWeights, "Longing", false, 0, 0.10)
        elseif type(rcfg.DesireWeights) == "table" then
            C.SetConfigNumber(rcfg.DesireWeights, "Affection", true, 0, 0.15)
            C.SetConfigNumber(rcfg.DesireWeights, "Longing", true, 0, 0.10)
        end
    end

    return true
end

local function wrapFunction(owner, flagName, fnName, blockMessage, predicate, disabledReturnA, disabledReturnB)
    if type(owner) ~= "table" or type(owner[fnName]) ~= "function" then return false end
    local marker = "__TDDUPFamilyControlsWrapped_" .. tostring(fnName)
    local originalName = "__TDDUPFamilyControlsOriginal_" .. tostring(fnName)
    if owner[marker] == true then return false end
    owner[originalName] = owner[fnName]
    owner[fnName] = function(...)
        local r = C.GetResolved()
        if predicate and predicate(r, ...) ~= true then
            C.lastBlocked = tostring(blockMessage or fnName)
            return disabledReturnA, disabledReturnB or "disabled_by_TDDUPFamilyControls"
        end
        return owner[originalName](...)
    end
    owner[marker] = true
    C.wrapperCount = (tonumber(C.wrapperCount) or 0) + 1
    return true
end

function C.InstallWrappers()
    local r = C.GetResolved()

    if type(WolfBondPrivatePlatform) == "table" then
        local WBP = WolfBondPrivatePlatform

        if type(WBP.Fertility) == "table" then
            wrapFunction(WBP.Fertility, "PregnancyEnabled", "TryConceive",
                "private conception blocked", function(rr)
                    return rr.AdultContentEnabled == true and rr.PregnancyEnabled == true and rr.InseminationEnabled == true
                end, false)
            wrapFunction(WBP.Fertility, "PregnancyEnabled", "HandlePregnancyScene",
                "private pregnancy scene blocked", function(rr)
                    return rr.AdultContentEnabled == true and rr.PregnancyEnabled == true and rr.InseminationEnabled == true
                end, false)
            wrapFunction(WBP.Fertility, "PregnancyEnabled", "UpdateActor",
                "private pregnancy update blocked", function(rr)
                    return rr.PregnancyEnabled == true
                end, nil)
            wrapFunction(WBP.Fertility, "InfantsEnabled", "GiveBirth",
                "private birth/newborn blocked", function(rr)
                    return rr.PregnancyEnabled == true and rr.InfantsEnabled == true
                end, false)
        end

        if type(WBP.Lactation) == "table" then
            for _, fn in ipairs({ "Activate", "OnBirth", "Update", "CanUseMilk", "UseMilk", "TakeAid", "MarkBottle" }) do
                wrapFunction(WBP.Lactation, "LactationEnabled", fn,
                    "lactation blocked", function(rr)
                        return rr.LactationEnabled == true and rr.InfantsEnabled == true and rr.FamilyRelatedItemsEnabled == true
                    end, false)
            end
        end

        if type(WBP.SceneEffects) == "table" then
            wrapFunction(WBP.SceneEffects, "AdultContentEnabled", "Apply",
                "private scene effects blocked", function(rr)
                    return rr.AdultContentEnabled == true
                end, nil)
        end

        if type(WBP.IntimacyContextMenu) == "table" then
            for _, fn in ipairs({
                "OnFillWorldObjectContextMenu", "OpenSpouseWheel", "OpenIntimacyWheel",
                "OpenIntimateWheel", "OpenDesireWheel", "OpenSoftWheel", "OpenOralWheel",
                "OpenHardWheel", "OpenRadial", "PlayById"
            }) do
                wrapFunction(WBP.IntimacyContextMenu, "AdultContentEnabled", fn,
                    "adult menu blocked", function(rr)
                        return rr.AdultContentEnabled == true and rr.FamilyRelatedItemsEnabled == true
                    end, nil)
            end
        end
    end

    if type(WolfBondIntimacy) == "table" then
        if type(WolfBondIntimacy.AnimationHandler) == "table" then
            wrapFunction(WolfBondIntimacy.AnimationHandler, "AdultContentEnabled", "Play",
                "adult animation blocked", function(rr)
                    return rr.AdultContentEnabled == true and rr.AdultAnimationPlaybackEnabled == true
                end, nil)
        end
        if type(WolfBondIntimacy.Client) == "table" then
            wrapFunction(WolfBondIntimacy.Client, "AdultContentEnabled", "PlayById",
                "adult direct play blocked", function(rr)
                    -- HF59: PlayById owns consent + presentation routing. Implied
                    -- scenes must reach it even though AnimationHandler.Play stays off.
                    return rr.AdultContentEnabled == true
                end, nil)
        end
        if type(WolfBondIntimacy.RelationshipSignalBridge) == "table" then
            wrapFunction(WolfBondIntimacy.RelationshipSignalBridge, "AdultContentEnabled", "CanPlayScene",
                "adult relationship scene blocked", function(rr)
                    return rr.AdultContentEnabled == true
                end, false)
        end
    end

    if type(WolfBondBabyCare) == "table" then
        wrapFunction(WolfBondBabyCare, "InfantsEnabled", "CreateNewborn",
            "newborn creation blocked", function(rr)
                return rr.PregnancyEnabled == true and rr.InfantsEnabled == true
            end, nil)
        wrapFunction(WolfBondBabyCare, "InfantsEnabled", "OnBeingFemaleBirth",
            "babycare birth handoff blocked", function(rr)
                return rr.PregnancyEnabled == true and rr.InfantsEnabled == true
            end, nil)
        for _, fn in ipairs({ "MarkFed", "MarkChanged", "MarkCleaned" }) do
            wrapFunction(WolfBondBabyCare, "InfantsEnabled", fn,
                "babycare action blocked", function(rr)
                    return rr.InfantsEnabled == true
                end, false)
        end
    end

    if type(WolfBond) == "table" then
        if type(WolfBond.FamilyBirthActuator) == "table" then
            wrapFunction(WolfBond.FamilyBirthActuator, "InfantsEnabled", "CreateNewbornOnce",
                "family newborn actuator blocked", function(rr)
                    return rr.PregnancyEnabled == true and rr.InfantsEnabled == true
                end, false)
            wrapFunction(WolfBond.FamilyBirthActuator, "InfantsEnabled", "PerformBirth",
                "family birth actuator blocked", function(rr)
                    return rr.PregnancyEnabled == true and rr.InfantsEnabled == true
                end, false)
            wrapFunction(WolfBond.FamilyBirthActuator, "LactationEnabled", "ConfirmLactation",
                "birth lactation confirmation blocked", function(rr)
                    return rr.LactationEnabled == true and rr.InfantsEnabled == true
                end, false)
        end

        if type(WolfBond.HygieneAttractionItems) == "table" then
            local H = WolfBond.HygieneAttractionItems
            wrapFunction(H, "DesireAttractionSignalsEnabled", "GetAttractionBonus",
                "attraction bonus blocked", function(rr)
                    return rr.DesireAttractionSignalsEnabled == true
                end, 0)
            wrapFunction(H, "DesireAttractionSignalsEnabled", "GetScentBonus",
                "scent bonus blocked", function(rr)
                    return rr.DesireAttractionSignalsEnabled == true and rr.FamilyRelatedItemsEnabled == true
                end, 0)
            wrapFunction(H, "DesireAttractionSignalsEnabled", "GetCosmeticBonus",
                "cosmetic bonus blocked", function(rr)
                    return rr.DesireAttractionSignalsEnabled == true and rr.FamilyRelatedItemsEnabled == true
                end, 0)
            wrapFunction(H, "DesireAttractionSignalsEnabled", "UseItem",
                "attraction item action blocked", function(rr)
                    return rr.DesireAttractionSignalsEnabled == true and rr.FamilyRelatedItemsEnabled == true
                end, false)
        end
    end

    return true
end

function C.ApplyAll(source)
    local r = C.GetResolved()
    C.ApplyPrivatePlatform(r)
    C.ApplyIntimacyPlatform(r)
    C.ApplyFamilyCore(r)
    C.InstallWrappers()
    C.appliedCount = (tonumber(C.appliedCount) or 0) + 1
    C.lastResolved = r
    C.lastSource = tostring(source or "unknown")
    return r
end

-- HF75: the live PZAPI combobox can change after OnGameStart or after a
-- previous onChange applied the old selection. Synchronize once, immediately
-- before an approved scene, rather than adding an OnTick polling loop.
function C.SyncPresentationForPlayback(source)
    local r = C.GetResolved()
    local visible = r.AdultContentEnabled == true and r.AdultAnimationPlaybackEnabled == true
    local private = type(WolfBondPrivatePlatform) == "table" and WolfBondPrivatePlatform.Config or nil
    local intimacy = type(WolfBondIntimacy) == "table" and WolfBondIntimacy.Config or nil
    local mismatch = (private and (private.AnimationPlaybackEnabled ~= visible
        or private.DirectAnimationPlaybackEnabled ~= visible))
        or (intimacy and (intimacy.AnimationEnabled ~= visible
            or intimacy.DirectPlaybackEnabled ~= visible or intimacy.AssetsEnabled ~= visible))
        or (C.lastResolved and C.lastResolved.IntimacyPresentationMode ~= r.IntimacyPresentationMode)
        or (C.lastResolved and C.lastResolved.AdultContentEnabled ~= r.AdultContentEnabled)

    if mismatch then
        C.ApplyAll("presentation_sync:" .. tostring(source or "scene"))
        print("[TDDUP HF75 PresentationSync] source=" .. tostring(source or "scene")
            .. " mode=" .. tostring(r.IntimacyPresentationMode)
            .. " sandbox=" .. tostring(C.GetSandboxPresentationMode())
            .. " saved=" .. tostring(C.GetPresentationOverride())
            .. " live=" .. tostring(C.GetLivePresentationOverride())
            .. " adult=" .. tostring(r.AdultContentEnabled)
            .. " WBP.play=" .. tostring(private and private.AnimationPlaybackEnabled)
            .. " WBP.direct=" .. tostring(private and private.DirectAnimationPlaybackEnabled)
            .. " WBI.anim=" .. tostring(intimacy and intimacy.AnimationEnabled)
            .. " WBI.direct=" .. tostring(intimacy and intimacy.DirectPlaybackEnabled))
    end
    return r.IntimacyPresentationMode, r
end

function C.ModuleStatus()
    local s = {}
    s.TDDUPUnified = getActivatedMods and tostring(getActivatedMods():contains("TDDUPUnified")) or "unknown"
    s.FamilyCore = type(WolfBondBabyCare) == "table" or (type(WolfBond) == "table" and type(WolfBond.FamilyStateHub) == "table")
    s.PrivateAdultAddon = type(WolfBondPrivatePlatform) == "table"
    s.IntimacyPlatform = type(WolfBondIntimacy) == "table"
    s.RelationshipCore = type(WolfBondRelationship) == "table"
    s.FamilyStateHub = type(WolfBond) == "table" and type(WolfBond.FamilyStateHub) == "table"
    s.FamilyEmotionHub = type(WolfBond) == "table" and type(WolfBond.FamilyEmotionHub) == "table"
    s.HygieneAttractionItems = type(WolfBond) == "table" and type(WolfBond.HygieneAttractionItems) == "table"
    s.BabyCare = type(WolfBondBabyCare) == "table"
    return s
end

local function boolText(v)
    if v == true then return "true" end
    if v == false then return "false" end
    return tostring(v)
end

function C.PrintStatus()
    local r = C.ApplyAll("status")
    local m = C.ModuleStatus()
    print("===== TDDUP Family Controls " .. tostring(C.VERSION) .. " =====")
    print("source=" .. tostring(C.lastSource) .. " applied=" .. tostring(C.appliedCount) .. " wrappers=" .. tostring(C.wrapperCount))
    print("IntimacyPresentationMode=" .. tostring(r.IntimacyPresentationMode)
        .. " sandbox=" .. tostring(C.GetSandboxPresentationMode())
        .. " modOption=" .. tostring(C.GetPresentationOverride())
        .. " live=" .. tostring(C.GetLivePresentationOverride and C.GetLivePresentationOverride() or "nil")
        .. " visibleAnimation=" .. tostring(r.AdultAnimationPlaybackEnabled == true))
    print("IntimacyDialogueMode=" .. tostring(r.IntimacyDialogueMode)
        .. " sandbox=" .. tostring(C.GetSandboxDialogueMode())
        .. " modOption=" .. tostring(C.GetDialogueOverride())
        .. " live=" .. tostring(C.GetLiveDialogueOverride and C.GetLiveDialogueOverride() or "nil"))
    for _, def in ipairs(C.OPTION_DEFS or {}) do
        print(def.id .. "=" .. boolText(r[def.id]) .. " sandbox=" .. boolText(C.GetSandboxValue(def.id)) .. " modOption=" .. tostring(C.GetOverrideMode(def.id)))
    end
    print("modules FamilyCore=" .. boolText(m.FamilyCore)
        .. " PrivateAdultAddon=" .. boolText(m.PrivateAdultAddon)
        .. " IntimacyPlatform=" .. boolText(m.IntimacyPlatform)
        .. " RelationshipCore=" .. boolText(m.RelationshipCore)
        .. " BabyCare=" .. boolText(m.BabyCare))
    if type(WolfBondPrivatePlatform) == "table" then
        print("privateVersion=" .. tostring(WolfBondPrivatePlatform.VERSION)
            .. " fertility=" .. tostring(WolfBondPrivatePlatform.Fertility and WolfBondPrivatePlatform.Fertility.VERSION)
            .. " lactation=" .. tostring(WolfBondPrivatePlatform.Lactation and WolfBondPrivatePlatform.Lactation.version))
    end
    if type(WolfBond) == "table" then
        print("familyBirth=" .. tostring(WolfBond.FamilyBirthActuator and WolfBond.FamilyBirthActuator.version)
            .. " emotion=" .. tostring(WolfBond.FamilyEmotionHub and WolfBond.FamilyEmotionHub.version)
            .. " attraction=" .. tostring(WolfBond.HygieneAttractionItems and WolfBond.HygieneAttractionItems.version))
    end
    if C.lastBlocked then print("lastBlocked=" .. tostring(C.lastBlocked)) end
    print("===== End TDDUP Family Controls =====")
    return r
end

function C.PrintMoodAudit()
    local m = C.ModuleStatus()
    print("===== TDDUP Mood / Desire / Attraction Audit =====")
    print("FamilyEmotionHub=" .. boolText(m.FamilyEmotionHub)
        .. " version=" .. tostring(WolfBond and WolfBond.FamilyEmotionHub and WolfBond.FamilyEmotionHub.version))
    print("HygieneAttractionItems=" .. boolText(m.HygieneAttractionItems)
        .. " version=" .. tostring(WolfBond and WolfBond.HygieneAttractionItems and WolfBond.HygieneAttractionItems.version))
    print("RelationshipCore=" .. boolText(m.RelationshipCore)
        .. " configVersion=" .. tostring(WolfBondRelationship and WolfBondRelationship.Config and WolfBondRelationship.Config.Version))
    print("PrivateScenePolicy=" .. boolText(WolfBondPrivatePlatform and WolfBondPrivatePlatform.ScenePolicy ~= nil)
        .. " SceneEffects=" .. boolText(WolfBondPrivatePlatform and WolfBondPrivatePlatform.SceneEffects ~= nil))
    print("Current desire/attraction enabled=" .. boolText(C.GetResolved().DesireAttractionSignalsEnabled)
        .. " family mood effects enabled=" .. boolText(C.GetResolved().FamilyMoodEffectsEnabled))
    print("===== End TDDUP Mood Audit =====")
end

TDDUP_FamilyControls_Status = function() return C.PrintStatus() end
TDDUP_FamilyControls_ApplyNow = function() return C.ApplyAll("console") end
TDDUP_FamilyControls_MoodAudit = function() return C.PrintMoodAudit() end
TDDUP_HF60_IntimacyStatus = function()
    local r = C.GetResolved()
    local implied = WolfBondIntimacy and WolfBondIntimacy.ImpliedScene and WolfBondIntimacy.ImpliedScene.GetStatus
        and WolfBondIntimacy.ImpliedScene.GetStatus() or nil
    print("[TDDUP HF60] presentation=" .. tostring(r.IntimacyPresentationMode)
        .. " sandbox=" .. tostring(C.GetSandboxPresentationMode())
        .. " override=" .. tostring(C.GetPresentationOverride())
        .. " live=" .. tostring(C.GetLivePresentationOverride and C.GetLivePresentationOverride() or "nil")
        .. " dialogue=" .. tostring(r.IntimacyDialogueMode)
        .. " dialogueSandbox=" .. tostring(C.GetSandboxDialogueMode())
        .. " dialogueOverride=" .. tostring(C.GetDialogueOverride())
        .. " dialogueLive=" .. tostring(C.GetLiveDialogueOverride and C.GetLiveDialogueOverride() or "nil")
        .. " adult=" .. tostring(r.AdultContentEnabled)
        .. " visual=" .. tostring(r.AdultAnimationPlaybackEnabled)
        .. " impliedActive=" .. tostring(implied and implied.active or false))
    if WolfBondIntimacy and WolfBondIntimacy.ClothingBridge and WolfBondIntimacy.ClothingBridge.PrintStatus then
        pcall(WolfBondIntimacy.ClothingBridge.PrintStatus)
    end
    return r
end
TDDUP_HF59_PresentationStatus = TDDUP_HF60_IntimacyStatus

TDDUP_HF60_SetPresentation = function(mode)
    C.SetPresentationOverride(mode)
    return C.GetPresentationMode()
end

C.EnsureSandbox()
C.ApplyAll("shared_load")

if Events and Events.OnGameBoot then Events.OnGameBoot.Add(function() C.ApplyAll("OnGameBoot") end) end
if Events and Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function() C.ApplyAll("OnMainMenuEnter") end) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() C.ApplyAll("OnGameStart") end) end


return C
