-- TDDUP v28hx Build 42.20 safe active-core loader.
-- Keep only spouse creation/identity, dialogue, follow/stay/guard intent,
-- pair identity, command intent, dialogue surface routing, recruitment, and UI.
-- Addon systems (affection, hygiene, nails, relationship scoring,
-- wellness/yoga, family immersion, radio onboarding, lockboxes, custom
-- animation architecture, treatment overlays) are intentionally not loaded
-- from the main workshop package.

WolfCompanion = WolfCompanion or {}

local function safeRequire(name, check)
    if check then return true end
    local ok, err = pcall(require, name)
    if not ok and WolfCompanion and WolfCompanion.debug == true then
        print("[TDDUP v28hx] optional require skipped " .. tostring(name) .. " err=" .. tostring(err))
    end
    return ok
end

safeRequire("WolfCompanion/WolfCompanion_Core", WolfCompanion.registerMember)
safeRequire("WolfBond/WolfBond_SandboxVarsBridge", WolfBond and WolfBond.SandboxVarsBridge and WolfBond.SandboxVarsBridge.loaded)

-- Pair lookup/dialogue systems only. Traversal/combat are owned by Core; household tasks are explicit one-shot commands.
safeRequire("WolfCompanion/WolfCompanion_DuoRules", WolfCompanion.getDuo)
safeRequire("WolfCompanion/WolfCompanion_Dialogue", WolfCompanion.sayDialogue)

-- Bond/dialogue core.
safeRequire("WolfBond/WolfBond_State", WolfBond and WolfBond.State and WolfBond.State.loaded)
safeRequire("WolfBond/WolfBond_Conditions", WolfBond and WolfBond.Conditions and WolfBond.Conditions.loaded)
safeRequire("WolfBond/WolfBond_AddressBook", WolfBond and WolfBond.AddressBook and WolfBond.AddressBook.loaded)
safeRequire("WolfBond/WolfBond_StartSetup", WolfBond and WolfBond.StartSetup and WolfBond.StartSetup.loaded)
safeRequire("WolfBond/WolfBond_BondIdentity", WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.loaded)
safeRequire("WolfBond/WolfBond_MarriageProgression", WolfBond and WolfBond.MarriageProgression and WolfBond.MarriageProgression.loaded)
safeRequire("WolfBond/WolfBond_IntroScene", WolfBond and WolfBond.IntroScene and WolfBond.IntroScene.loaded)
safeRequire("WolfBond/WolfBond_PairedDialogue", WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.loaded)
safeRequire("WolfBond/WolfBond_ChatterFramework", WolfBond and WolfBond.ChatterFramework and WolfBond.ChatterFramework.loaded)
safeRequire("WolfBond/WolfBond_ChatterPack_CombatInjury", WolfBond and WolfBond.ChatterPackCombatInjury and WolfBond.ChatterPackCombatInjury.loaded)
safeRequire("WolfBond/WolfBond_ChatterPack_SurvivalHygieneBathroom", WolfBond and WolfBond.ChatterPackSurvivalHygieneBathroom and WolfBond.ChatterPackSurvivalHygieneBathroom.loaded)
safeRequire("WolfBond/WolfBond_ChatterPack_WeatherEnvironmentSafeIdle", WolfBond and WolfBond.ChatterPackWeatherEnvironmentSafeIdle and WolfBond.ChatterPackWeatherEnvironmentSafeIdle.loaded)
safeRequire("WolfBond/WolfBond_ChatterPack_FoodSleepVehicle", WolfBond and WolfBond.ChatterPackFoodSleepVehicle and WolfBond.ChatterPackFoodSleepVehicle.loaded)
safeRequire("WolfBond/WolfBond_ChatterPack_SicknessMoodCorpse", WolfBond and WolfBond.ChatterPackSicknessMoodCorpse and WolfBond.ChatterPackSicknessMoodCorpse.loaded)
safeRequire("WolfBond/WolfBond_ChatterTriggers", WolfBond and WolfBond.ChatterTriggers and WolfBond.ChatterTriggers.loaded)

-- Maintenance-only firearm logistics.
safeRequire("TimedActions/WolfBond_SpouseFirearmWorkAction", _G.WolfBondSpouseFirearmWorkAction)
safeRequire("WolfBond/WolfBond_FirearmMaintenanceDialogue", WolfBond and WolfBond.SpouseFirearmDialogue and WolfBond.SpouseFirearmDialogue.loaded)
safeRequire("WolfBond/WolfBond_FirearmMaintenance", WolfBond and WolfBond.SpouseFirearmSafety and WolfBond.SpouseFirearmSafety.eventRegistered)

-- Commands/UI/spawn.
safeRequire("WolfCompanion/WolfCompanion_Commands", WolfCompanion.updateCommands)
safeRequire("WolfCompanion/WolfCompanion_Recruitment", WolfCompanion.openRecruitCreator)
safeRequire("WolfCompanion/TDDUP_AppearanceEditor", TDDUPAppearanceEditor and TDDUPAppearanceEditor.open)
safeRequire("WolfCompanion/WolfCompanion_ContextMenu", WolfCompanion.onFillWorldObjectContextMenu)

print("[TDDUP v28hx] active-core loader complete; unified dialogue active; newer portrait card UI restored; direct grouped face/text card drag active; portrait click hitboxes repaired; portrait preview faces restored while editing; portrait image toggle active; floating gear strict click guard active; floating layout UI launcher always available; restored portrait sliders active; menu/session UI cleanup active; original pre-structural melee restored; ground finisher fallback removed; active firearm combat removed; firearm handling is maintenance-only; guarded vehicle traversal retained; donor traversal removed; targeted 42.20 spouse render hook active; native H/T/F survival clock active; fixed need OnTick drift removed; legacy full-class replacement remains removed; original melee SwipeStatePlayer transform active; ZombieBuddy-managed Java bridge supported (normal Steam launcher).")
return WolfCompanion
