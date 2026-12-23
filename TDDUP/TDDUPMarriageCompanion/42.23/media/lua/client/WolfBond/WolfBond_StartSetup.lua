-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.StartSetup = WolfBond.StartSetup or {
    loaded = true,
    version = "v25c3-sandbox-preworld-setup-probe",
    probeHistory = {}
}

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.sandboxSpouseSetupProbe = WolfBond.Config.sandboxSpouseSetupProbe ~= false
WolfBond.Config.sandboxSpouseSetupAttemptCreator = WolfBond.Config.sandboxSpouseSetupAttemptCreator == true

require "WolfBond/WolfBond_State"

-- Phase A v1.1.15: this module is a proven always-loaded client entry point in
-- the user's B42.21 runtime.  Own dialogue bootstrap here as a deterministic
-- fallback instead of depending only on an unreferenced client bootstrap file.
local function TDDUP_EnsureDialogueRouterFromStartSetup(reason)
    local okOptions, errOptions = pcall(require, "WolfBond/WolfBond_DialogueOptions")
    local okPaired, errPaired = pcall(require, "WolfBond/WolfBond_PairedDialogue")
    local hasOptions = WolfBond and WolfBond.DialogueOptions
        and type(WolfBond.DialogueOptions.getDisplayMode) == "function"
    local hasPaired = WolfBond and WolfBond.PairedDialogue
        and type(WolfBond.PairedDialogue.say) == "function"
        and type(WolfBond.PairedDialogue.sayImmediate) == "function"

    print("[TDDUP DialogueBootstrap v1.1.15-startsetup]"
        .. " reason=" .. tostring(reason)
        .. " optionsRequire=" .. tostring(okOptions)
        .. " pairedRequire=" .. tostring(okPaired)
        .. " hasOptions=" .. tostring(hasOptions)
        .. " hasPaired=" .. tostring(hasPaired)
        .. (okOptions and "" or " optionsErr=" .. tostring(errOptions))
        .. (okPaired and "" or " pairedErr=" .. tostring(errPaired)))

    return hasOptions and hasPaired
end

_G.WolfBondEnsureDialogueRouter = TDDUP_EnsureDialogueRouterFromStartSetup
TDDUP_EnsureDialogueRouterFromStartSetup("StartSetup.module_load")

local STORE_KEY = "WolfBond_StartSetupProbe"

local function safeCall(label, fn)
    local ok, result = pcall(fn)
    if ok then return result end
    return nil
end

local function getStore()
    local data = nil
    if ModData and ModData.getOrCreate then
        local ok, result = pcall(function() return ModData.getOrCreate(STORE_KEY) end)
        if ok and type(result) == "table" then data = result end
    end
    if not data then
        WolfBond.__StartSetupStoreFallback = WolfBond.__StartSetupStoreFallback or {}
        data = WolfBond.__StartSetupStoreFallback
    end
    data.version = WolfBond.StartSetup.version
    data.probes = data.probes or {}
    return data
end

local function transmitStore()
    if ModData and ModData.transmit then
        pcall(function() ModData.transmit(STORE_KEY) end)
    end
end

local function boolText(value)
    if value then return "true" end
    return "false"
end

function WolfBond.StartSetup.probe(stage)
    if WolfBond.Config.sandboxSpouseSetupProbe ~= true then return nil end

    local playerExists = false
    local player = nil
    if getSpecificPlayer then
        player = safeCall("getSpecificPlayer", function() return getSpecificPlayer(0) end)
        playerExists = player ~= nil
    end

    local worldExists = false
    if getWorld then
        worldExists = safeCall("getWorld", function() return getWorld() end) ~= nil
    end

    local mainScreenExists = MainScreen ~= nil and MainScreen.instance ~= nil
    local mainScreenDescExists = mainScreenExists and MainScreen.instance.desc ~= nil
    local charCreationMainExists = CharacterCreationMain ~= nil
    local charCreationProfessionExists = CharacterCreationProfession ~= nil
    local companionCreatorAvailable = WolfCompanion ~= nil and WolfCompanion.openRecruitCreator ~= nil

    local phase = "unknown"
    if not playerExists and mainScreenExists then
        phase = "menu_or_character_setup"
    elseif playerExists then
        phase = "world_loaded"
    else
        phase = "pre_ui_or_boot"
    end

    local safeToOpenCurrentCreator = playerExists and companionCreatorAvailable
    local preWorldProfileOnlyPossible = (not playerExists) and mainScreenExists and charCreationMainExists and charCreationProfessionExists

    local result = {
        stage = tostring(stage or "probe"),
        phase = phase,
        playerExists = playerExists,
        worldExists = worldExists,
        mainScreenExists = mainScreenExists,
        mainScreenDescExists = mainScreenDescExists,
        charCreationMainExists = charCreationMainExists,
        charCreationProfessionExists = charCreationProfessionExists,
        companionCreatorAvailable = companionCreatorAvailable,
        safeToOpenCurrentCreator = safeToOpenCurrentCreator,
        preWorldProfileOnlyPossible = preWorldProfileOnlyPossible,
        reason = nil
    }

    if preWorldProfileOnlyPossible then
        result.reason = "profile_ui_exists_but_current_creator_needs_world_player_for_spawn"
    elseif safeToOpenCurrentCreator then
        result.reason = "world_player_exists_current_creator_safe"
    else
        result.reason = "required_ui_or_player_missing"
    end

    local store = getStore()
    store.last = result
    table.insert(store.probes, 1, result)
    while #store.probes > 12 do table.remove(store.probes) end
    transmitStore()

    print(
        "WolfBond_StartSetup: setup check stage=" .. tostring(result.stage)
        .. " phase=" .. tostring(result.phase)
        .. " player=" .. boolText(result.playerExists)
        .. " mainScreen=" .. boolText(result.mainScreenExists)
        .. " desc=" .. boolText(result.mainScreenDescExists)
        .. " companionCreator=" .. boolText(result.companionCreatorAvailable)
        .. " preWorldProfileOnly=" .. boolText(result.preWorldProfileOnlyPossible)
        .. " currentCreatorSafe=" .. boolText(result.safeToOpenCurrentCreator)
        .. " reason=" .. tostring(result.reason)
    )

    return result
end

function WolfBond.StartSetup.printLastProbe()
    local store = getStore()
    local result = store.last
    if not result then
        print("WolfBond_StartSetup: no setup check recorded")
        return
    end

    print("===== WolfBond StartSetup Check =====")
    print("stage=" .. tostring(result.stage) .. " phase=" .. tostring(result.phase))
    print("playerExists=" .. tostring(result.playerExists) .. " worldExists=" .. tostring(result.worldExists))
    print("mainScreenExists=" .. tostring(result.mainScreenExists) .. " mainScreenDescExists=" .. tostring(result.mainScreenDescExists))
    print("charCreationMainExists=" .. tostring(result.charCreationMainExists) .. " charCreationProfessionExists=" .. tostring(result.charCreationProfessionExists))
    print("companionCreatorAvailable=" .. tostring(result.companionCreatorAvailable))
    print("preWorldProfileOnlyPossible=" .. tostring(result.preWorldProfileOnlyPossible))
    print("safeToOpenCurrentCreator=" .. tostring(result.safeToOpenCurrentCreator))
    print("reason=" .. tostring(result.reason))
    print("===== End StartSetup Check =====")
end

function WolfBond.StartSetup.trySandboxSetup(stage)
    local result = WolfBond.StartSetup.probe(stage or "trySandboxSetup")
    if not result then return false, "probe_disabled" end

    if result.preWorldProfileOnlyPossible == true then
        -- v25c1 deliberately does not open a second character creator before world load yet.
        -- The current companion creator still needs an actual player object to determine spawn coordinates.
        print("WolfBond_StartSetup: sandbox profile probe positive, but materialization is deferred to world-load fallback")
        return false, "deferred_profile_only"
    end

    if result.safeToOpenCurrentCreator == true then
        print("WolfBond_StartSetup: current creator is safe only after world player exists; using IntroScene fallback")
        return false, "world_load_creator_required"
    end

    return false, result.reason or "not_supported"
end

function WolfBond.StartSetup.onMainMenuEnter()
    WolfBond.StartSetup.probe("OnMainMenuEnter")
end

function WolfBond.StartSetup.onGameBoot()
    TDDUP_EnsureDialogueRouterFromStartSetup("StartSetup.OnGameBoot")
    WolfBond.StartSetup.probe("OnGameBoot")
end

function WolfBond.StartSetup.onGameStart()
    TDDUP_EnsureDialogueRouterFromStartSetup("StartSetup.OnGameStart")
    WolfBond.StartSetup.trySandboxSetup("OnGameStart")
end

-- Register only against events that actually exist in this build.
if Events then
    if Events.OnGameBoot and not WolfBond.StartSetup.gameBootRegistered then
        Events.OnGameBoot.Add(WolfBond.StartSetup.onGameBoot)
        WolfBond.StartSetup.gameBootRegistered = true
    end

    if Events.OnMainMenuEnter and not WolfBond.StartSetup.mainMenuRegistered then
        Events.OnMainMenuEnter.Add(WolfBond.StartSetup.onMainMenuEnter)
        WolfBond.StartSetup.mainMenuRegistered = true
    end

    if Events.OnGameStart and not WolfBond.StartSetup.gameStartRegistered then
        Events.OnGameStart.Add(WolfBond.StartSetup.onGameStart)
        WolfBond.StartSetup.gameStartRegistered = true
    end
end

-- Immediate module-load probe helps reveal whether client Lua is loading while still in menu/sandbox setup.
WolfBond.StartSetup.probe("module_load")
