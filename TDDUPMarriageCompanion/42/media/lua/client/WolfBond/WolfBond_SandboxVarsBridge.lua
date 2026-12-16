-- Marriage Companion sandbox bridge.
-- Sandbox option IDs remain TDDUP for save compatibility; translations/page labels
-- present them publicly as Marriage Companion. Runtime mirrors both namespaces.

WolfBond = WolfBond or {}
WolfBond.SandboxVarsBridge = WolfBond.SandboxVarsBridge or {}
local Bridge = WolfBond.SandboxVarsBridge
Bridge.loaded = true
Bridge.version = "v1.1.9-phaseA-sandbox-authority"

local OPTION_KEYS = {
    "DialogueDisplayMode",
    "EnableBringMeAlong",
    "SpouseCommandUIMode",
    "MuteFollowSurvivalNeedChatter",
    "ConsoleNoiseSuppression",
    "PlayerToSpousePetName1",
    "PlayerToSpousePetName2",
    "PlayerToSpousePetName3",
    "PlayerToSpousePetName4",
    "PlayerToSpousePetName5",
    "SpouseToPlayerPetName1",
    "SpouseToPlayerPetName2",
    "SpouseToPlayerPetName3",
    "SpouseToPlayerPetName4",
    "SpouseToPlayerPetName5",
    "DialogueTextDuration",
    "DialogueConversationPace",
    "DialogueMaxVisibleLines",
    "DialogueTextScale",
    "DialogueAlertProtection",
    "DialoguePortraitImages",
}

local function install()
    if not SandboxVars then return false end

    -- v1.1.9 Phase A: TDDUP.* is the registered Sandbox namespace and is the
    -- canonical save-backed table.  Older aliases may provide migration values,
    -- but once a canonical value exists they never overwrite it.
    local canonical = SandboxVars.TDDUP
    if type(canonical) ~= "table" then
        canonical = {}
        SandboxVars.TDDUP = canonical
    end

    local sources = {
        SandboxVars.MarriageCompanion,
        SandboxVars.TDDUPMarriageCompanion,
        SandboxVars.TillDeathDoUsPart,
        SandboxVars.WolfBond,
    }

    for _, key in ipairs(OPTION_KEYS) do
        if canonical[key] == nil then
            for _, source in ipairs(sources) do
                if type(source) == "table" and source[key] ~= nil then
                    canonical[key] = source[key]
                    break
                end
            end
        end
        if canonical[key] == nil and SandboxVars["TDDUP" .. key] ~= nil then
            canonical[key] = SandboxVars["TDDUP" .. key]
        end
        if canonical[key] ~= nil then
            SandboxVars["TDDUP" .. key] = canonical[key]
            SandboxVars["MarriageCompanion" .. key] = canonical[key]
        end
    end

    -- Collapse all compatibility namespaces onto the same table.  This prevents
    -- the old "Sandbox says Portrait / config alias says Subtitle" split-brain.
    SandboxVars.MarriageCompanion = canonical
    SandboxVars.TDDUPMarriageCompanion = canonical
    SandboxVars.TillDeathDoUsPart = canonical
    SandboxVars.WolfBond = canonical

    Bridge.installed = true
    Bridge.canonical = canonical
    return true
end

Bridge.install = install
install()

if Events and Events.OnGameStart then Events.OnGameStart.Add(function() install() end) end
if Events and Events.OnLoad then Events.OnLoad.Add(function() install() end) end
if Events and Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function() install() end) end

print("[WolfBond SandboxVarsBridge] loaded " .. tostring(Bridge.version) .. " authority=TDDUP aliases=collapsed")

return Bridge
