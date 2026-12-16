
local function TDDUPOptionText(key, fallback)
    local value = nil
    if getText then
        local ok, result = pcall(getText, key)
        if ok then value = result end
    end
    if type(value) ~= "string" or value == "" or value == key or value:find("IGUI_") or value:find("TDDUP") or value:find("_") then
        return fallback or tostring(key or ""):gsub("IGUI_TDDUP_", ""):gsub("_", " ")
    end
    return value
end

-- TDDUP dialogue display options
-- Client preference layer for choosing subtitle chatterbox, portrait chat UI, or emotion-styled floating overhead text.

WolfBond = WolfBond or {}
WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.pairedDialoguePortraitGearVisible = WolfBond.Config.pairedDialoguePortraitGearVisible ~= false
WolfBond.Config.pairedDialoguePortraitImages = WolfBond.Config.pairedDialoguePortraitImages ~= false
WolfBond.Config.pairedDialogueFloatingGearVisible = true
WolfBond.DialogueOptions = WolfBond.DialogueOptions or {}

local Options = WolfBond.DialogueOptions
Options.version = "r11-v1.1.13-startsetup-native-say"
Options.overrideMode = Options.overrideMode or "default"
Options.lastAppliedMode = Options.lastAppliedMode or nil
Options._lastComboValue = Options._lastComboValue or nil
Options._dialogueComboMirrorValue = Options._dialogueComboMirrorValue or nil
Options._lastBringComboValue = Options._lastBringComboValue or nil
Options._lastCommandUIComboValue = Options._lastCommandUIComboValue or nil
Options._lastConsoleNoiseComboValue = Options._lastConsoleNoiseComboValue or nil
Options._lastPortraitGearValue = Options._lastPortraitGearValue
Options._lastPortraitImagesValue = Options._lastPortraitImagesValue
Options.commandUIOverrideMode = Options.commandUIOverrideMode or "default"
Options.consoleNoiseOverrideMode = Options.consoleNoiseOverrideMode or "default"
Options.muteFollowNeedChatterOverride = Options.muteFollowNeedChatterOverride
Options.portraitLayoutGearVisible = true
Options.portraitImagesVisible = Options.portraitImagesVisible
Options.petNameClientOverrides = Options.petNameClientOverrides or {}

Options._loadedSavedClientOverride = Options._loadedSavedClientOverride or false
Options._sessionDialogueOverride = Options._sessionDialogueOverride == true
Options.savedDialogueOverrideMode = Options.savedDialogueOverrideMode or nil

local function splitPipe(line)
    local out = {}
    line = tostring(line or "")
    local startPos = 1
    while true do
        local pos = string.find(line, "|", startPos, true)
        if not pos then
            table.insert(out, string.sub(line, startPos))
            break
        end
        table.insert(out, string.sub(line, startPos, pos - 1))
        startPos = pos + 1
        if #out >= 3 then
            table.insert(out, string.sub(line, startPos))
            break
        end
    end
    return out
end

local function cleanLine(line)
    local s = string.lower(tostring(line or ""))
    s = string.gsub(s, "%s+", "")
    s = string.gsub(s, '"', "")
    s = string.gsub(s, "'", "")
    return s
end

local function isOurModOptionsId(id)
    id = tostring(id or "")
    return id == "TDDUPMarriageCompanion"
        or id == "MarriageCompanion"
        or id == "TDDUP"
        or id == "WolfBond"
        or id == "TillDeathDoUsPart"
end

local function modOptionsIdRank(id)
    id = tostring(id or "")
    if id == "MarriageCompanion" then return 4 end
    if id == "TDDUP" or id == "TillDeathDoUsPart" then return 3 end
    if id == "TDDUPMarriageCompanion" then return 2 end
    if id == "WolfBond" then return 1 end
    return 0
end

local function decodeDialogueSelection(selected)
    selected = tonumber(tostring(selected or ""):match("^(%d+)")) or 2
    -- v1.1.11: current three-choice ordering shared by Sandbox + Mod Options:
    -- 1 = Floating text, 2 = Subtitle box, 3 = Portrait chat.
    if selected == 1 then return "floating" end
    if selected == 2 then return "subtitle" end
    if selected == 3 then return "portrait" end
    return "subtitle"
end

local function parseSavedDialogueLine(line)
    local bestMode = nil
    local bestRank = -1
    local text = tostring(line or "")
    for id, selected in string.gmatch(text, "combobox|([^|]+)|DialogueDisplayMode|([^|%s]+)") do
        if isOurModOptionsId(id) then
            local rank = modOptionsIdRank(id)
            if rank >= bestRank then
                bestMode = decodeDialogueSelection(selected)
                bestRank = rank
            end
        end
    end
    if bestMode ~= nil then return bestMode, bestRank end

    local parts = splitPipe(line)
    if parts[1] == "combobox"
        and isOurModOptionsId(parts[2])
        and parts[3] == "DialogueDisplayMode" then
        return decodeDialogueSelection(parts[4]), modOptionsIdRank(parts[2])
    end

    local s = cleanLine(line)
    if not string.find(s, "dialoguedisplaymode", 1, true) then return nil end
    if string.find(s, "portrait", 1, true)
        or string.find(s, "facechat", 1, true)
        or string.find(s, "portraitchat", 1, true)
        or string.find(s, "selected=3", 1, true)
        or string.find(s, "value=3", 1, true) then
        return "portrait", 0
    end
    if string.find(s, "subtitle", 1, true)
        or string.find(s, "chatterbox", 1, true)
        or string.find(s, "selected=2", 1, true)
        or string.find(s, "value=2", 1, true) then
        return "subtitle", 0
    end
    if string.find(s, "floating", 1, true)
        or string.find(s, "floattext", 1, true)
        or string.find(s, "float", 1, true)
        or string.find(s, "overhead", 1, true)
        or string.find(s, "selected=1", 1, true)
        or string.find(s, "value=1", 1, true) then
        return "floating", 0
    end
    return nil
end

local function parseSavedBringLine(line)
    local parts = splitPipe(line)
    if parts[1] == "combobox"
        and isOurModOptionsId(parts[2])
        and parts[3] == "BringMeAlongEnabled" then
        local selected = tonumber(parts[4]) or 1
        if selected == 2 then return true end
        if selected == 3 then return false end
        return nil
    end

    local s = cleanLine(line)
    if not string.find(s, "bringmealongenabled", 1, true) then return nil end
    if string.find(s, "enabled", 1, true)
        or string.find(s, "=2", 1, true)
        or string.find(s, "|2", 1, true)
        or string.find(s, ":2", 1, true)
        or string.find(s, "true", 1, true) then
        return true
    end
    if string.find(s, "disabled", 1, true)
        or string.find(s, "=3", 1, true)
        or string.find(s, "|3", 1, true)
        or string.find(s, ":3", 1, true)
        or string.find(s, "false", 1, true) then
        return false
    end
    return nil
end

local function parseSavedConsoleNoiseLine(line)
    local parts = splitPipe(line)
    if parts[1] == "combobox"
        and isOurModOptionsId(parts[2])
        and parts[3] == "ConsoleNoiseSuppression" then
        local selected = tonumber(parts[4]) or 1
        if selected == 2 then return "enabled" end
        if selected == 3 then return "disabled" end
        return "default"
    end

    local s = cleanLine(line)
    if not string.find(s, "consolenoisesuppression", 1, true) then return nil end
    if string.find(s, "disabled", 1, true)
        or string.find(s, "selected=3", 1, true)
        or string.find(s, "value=3", 1, true)
        or string.find(s, "|3", 1, true) then
        return "disabled"
    end
    if string.find(s, "enabled", 1, true)
        or string.find(s, "selected=2", 1, true)
        or string.find(s, "value=2", 1, true)
        or string.find(s, "|2", 1, true) then
        return "enabled"
    end
    if string.find(s, "default", 1, true)
        or string.find(s, "selected=1", 1, true)
        or string.find(s, "value=1", 1, true)
        or string.find(s, "|1", 1, true) then
        return "default"
    end
    return nil
end

local function normalizeCommandUIMode(value)
    if value == nil then return nil end
    local s = cleanLine(value)
    if value == 1 or value == "1" or s == "radial" or s == "wheel" or s == "radialonly" or s == "wheelonly" then
        return "radial"
    end
    if value == 2 or value == "2" or s == "context" or s == "rightclick" or s == "contextonly" or s == "menu" then
        return "context"
    end
    if value == 3 or value == "3" or s == "both" or s == "radialandcontext" or s == "wheelandcontext" then
        return "both"
    end
    if s == "default" or s == "savedefault" or s == "" then return nil end
    return nil
end

local function parseSavedCommandUILine(line)
    local parts = splitPipe(line)
    if parts[1] == "combobox"
        and isOurModOptionsId(parts[2])
        and parts[3] == "SpouseCommandUIMode" then
        local selected = tonumber(parts[4]) or 1
        if selected == 2 then return "radial" end
        if selected == 3 then return "context" end
        if selected == 4 then return "both" end
        return nil
    end

    local s = cleanLine(line)
    if not string.find(s, "spousecommanduimode", 1, true)
        and not string.find(s, "commanduimode", 1, true) then
        return nil
    end
    if string.find(s, "both", 1, true)
        or string.find(s, "=4", 1, true)
        or string.find(s, "|4", 1, true)
        or string.find(s, ":4", 1, true)
        or string.find(s, "selected=4", 1, true)
        or string.find(s, "value=4", 1, true) then
        return "both"
    end
    if string.find(s, "context", 1, true)
        or string.find(s, "rightclick", 1, true)
        or string.find(s, "=3", 1, true)
        or string.find(s, "|3", 1, true)
        or string.find(s, ":3", 1, true)
        or string.find(s, "selected=3", 1, true)
        or string.find(s, "value=3", 1, true) then
        return "context"
    end
    if string.find(s, "radial", 1, true)
        or string.find(s, "wheel", 1, true)
        or string.find(s, "=2", 1, true)
        or string.find(s, "|2", 1, true)
        or string.find(s, ":2", 1, true)
        or string.find(s, "selected=2", 1, true)
        or string.find(s, "value=2", 1, true) then
        return "radial"
    end
    return nil
end

local function boolLike(value)
    if value == true or value == 1 or value == "1" then return true end
    if value == false or value == 0 or value == "0" then return false end
    local s = cleanLine(value)
    if s == "true" or s == "yes" or s == "on" or s == "enabled" then return true end
    if s == "false" or s == "no" or s == "off" or s == "disabled" then return false end
    return nil
end

local function setPortraitGearVisible(value)
    local bool = boolLike(value)
    if bool == nil then bool = true end
    Options.portraitLayoutGearVisible = bool
    WolfBond.Config.pairedDialoguePortraitGearVisible = bool
    WolfBond.Config.pairedDialogueFloatingGearVisible = true
    if WolfBond.PairedDialogue and WolfBond.PairedDialogue.applyPortraitGearVisibility then
        pcall(function() WolfBond.PairedDialogue.applyPortraitGearVisibility() end)
    end
    return bool
end

local function getPortraitGearVisible()
    if Options.portraitLayoutGearVisible ~= nil then
        local bool = boolLike(Options.portraitLayoutGearVisible)
        if bool ~= nil then return bool end
    end
    return WolfBond.Config.pairedDialogueFloatingGearVisible ~= false
end

local function setPortraitImagesVisible(value)
    local bool = boolLike(value)
    if bool == nil then bool = true end
    Options.portraitImagesVisible = bool
    WolfBond.Config.pairedDialoguePortraitImages = bool
    if WolfBond.PairedDialogue and WolfBond.PairedDialogue.applyPortraitImagesVisibility then
        pcall(function() WolfBond.PairedDialogue.applyPortraitImagesVisibility(bool) end)
    end
    return bool
end

local function getPortraitImagesVisible()
    if Options.portraitImagesVisible ~= nil then
        local bool = boolLike(Options.portraitImagesVisible)
        if bool ~= nil then return bool end
    end
    return WolfBond.Config.pairedDialoguePortraitImages ~= false
end

function Options.setPortraitLayoutGearVisible(value)
    local visible = setPortraitGearVisible(value)
    if Options._portraitGearTick and Options._portraitGearTick.setValue then
        pcall(function() Options._portraitGearTick:setValue(visible) end)
    end
    return visible
end

function Options.getPortraitLayoutGearVisible()
    return getPortraitGearVisible()
end

function Options.setPortraitImagesVisible(value)
    local visible = boolLike(value)
    if visible == nil then visible = true end
    -- User-facing setter: Face/Text button and Mod Options must write the same
    -- Sandbox-backed truth that the 90-tick mirror reads. Otherwise the mirror
    -- silently reverts the face after a few seconds.
    Options.setSandboxDialogueBool("DialoguePortraitImages", visible)
    setPortraitImagesVisible(visible)
    if Options._portraitImagesTick and Options._portraitImagesTick.setValue then
        local tick = Options._portraitImagesTick
        local current = tick.getValue and tick:getValue() or nil
        if current ~= visible then
            Options._portraitImagesSyncing = true
            pcall(function() tick:setValue(visible) end)
            Options._portraitImagesSyncing = false
        end
    end
    Options._lastPortraitImagesValue = visible
    print("[TDDUP PortraitSync v1.1.17] userChange visible=" .. tostring(visible))
    return visible
end

function Options.getPortraitImagesVisible()
    return getPortraitImagesVisible()
end


local PET_NAME_OPTION_IDS = {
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
}

local function trimOptionText(value)
    value = tostring(value or "")
    value = string.gsub(value, "[\r\n\t]", " ")
    value = string.gsub(value, "^%s+", "")
    value = string.gsub(value, "%s+$", "")
    value = string.gsub(value, "%s%s+", " ")
    if value == "nil" then return "" end
    return value
end

local function optionSandboxTable()
    if not SandboxVars then return nil end
    return SandboxVars.TDDUP
        or SandboxVars.MarriageCompanion
        or SandboxVars.TDDUPMarriageCompanion
        or SandboxVars.TillDeathDoUsPart
        or SandboxVars.WolfBond
end

-- v1.1.10 Phase A: Sandbox is the single source of truth.  Mod Options is only
-- a live editor/mirror of these values.  Keep every compatibility namespace in
-- sync so old modules cannot read a stale parallel copy.
local function setSandboxMirrorValue(key, value)
    if SandboxVars then
        SandboxVars.TDDUP = SandboxVars.TDDUP or {}
        local canonical = SandboxVars.TDDUP
        canonical[key] = value

        local aliases = {
            "MarriageCompanion",
            "TDDUPMarriageCompanion",
            "TillDeathDoUsPart",
            "WolfBond",
        }
        for _, name in ipairs(aliases) do
            if type(SandboxVars[name]) == "table" then
                SandboxVars[name][key] = value
            else
                SandboxVars[name] = canonical
            end
        end

        SandboxVars["TDDUP" .. tostring(key)] = value
        SandboxVars["MarriageCompanion" .. tostring(key)] = value
    end

    if getSandboxOptions then
        pcall(function()
            local so = getSandboxOptions()
            if so and so.set then
                so:set("TDDUP." .. tostring(key), value)
                if so.toLua then so:toLua() end
            end
        end)
    end
    return value
end

local function getSandboxBoolValue(key, fallback)
    local sv = optionSandboxTable()
    local value = nil
    if sv then value = sv[key] end -- preserve false; "sv and sv[key] or nil" discards it
    if value == nil and SandboxVars then
        value = SandboxVars["TDDUP" .. tostring(key)]
        if value == nil then value = SandboxVars["MarriageCompanion" .. tostring(key)] end
    end
    local b = boolLike(value)
    if b == nil then return fallback == true end
    return b
end

local function isPetNameOptionId(id)
    id = tostring(id or "")
    for _, key in ipairs(PET_NAME_OPTION_IDS) do
        if id == key then return true end
    end
    return false
end

local function setPetNameClientOverride(id, value)
    id = tostring(id or "")
    if not isPetNameOptionId(id) then return end
    local text = trimOptionText(value)
    -- Phase A only unifies storage.  Phase B will change pet-name precedence
    -- inside the dialogue/address-book resolver.
    setSandboxMirrorValue(id, text)
    Options.petNameClientOverrides[id] = text
    WolfBond = WolfBond or {}
    WolfBond.PetNames = WolfBond.PetNames or {}
    WolfBond.PetNames.clientOverrideSlots = WolfBond.PetNames.clientOverrideSlots or {}
    WolfBond.PetNames.clientOverrideSlots[id] = text
end

local function getPetNameClientOverride(id)
    id = tostring(id or "")
    WolfBond = WolfBond or {}
    WolfBond.PetNames = WolfBond.PetNames or {}
    local slots = WolfBond.PetNames.clientOverrideSlots
    if slots and slots[id] ~= nil then return trimOptionText(slots[id]) end
    if Options.petNameClientOverrides and Options.petNameClientOverrides[id] ~= nil then return trimOptionText(Options.petNameClientOverrides[id]) end
    return nil
end

local function setMuteFollowNeedChatterOverride(value)
    local bool = boolLike(value)
    if bool == nil then bool = false end
    Options.muteFollowNeedChatterOverride = bool
    TDDUPCompanionCore = TDDUPCompanionCore or {}
    TDDUPCompanionCore.state = TDDUPCompanionCore.state or {}
    TDDUPCompanionCore.state.spouseMuteFollowNeedDialogue = bool
    WolfCompanion = WolfCompanion or {}
    WolfCompanion.Config = WolfCompanion.Config or {}
    WolfCompanion.Config.muteFollowSurvivalNeedChatter = bool
end

local function getMuteFollowNeedChatterValue()
    return getSandboxBoolValue("MuteFollowSurvivalNeedChatter", false)
end

local function getSandboxConsoleNoiseSuppression()
    local sv = optionSandboxTable()
    local value = nil
    if sv and sv.ConsoleNoiseSuppression ~= nil then
        value = sv.ConsoleNoiseSuppression
    elseif SandboxVars then
        if SandboxVars.TDDUPConsoleNoiseSuppression ~= nil then
            value = SandboxVars.TDDUPConsoleNoiseSuppression
        elseif SandboxVars.MarriageCompanionConsoleNoiseSuppression ~= nil then
            value = SandboxVars.MarriageCompanionConsoleNoiseSuppression
        end
    end

    local bool = boolLike(value)
    if bool == nil then return true end
    return bool
end

local function applyConsoleNoiseSuppression()
    local value = getSandboxConsoleNoiseSuppression()
    Options.consoleNoiseOverrideMode = "default"

    TDDUP = TDDUP or {}
    TDDUP.Console = TDDUP.Console or {}
    TDDUP.Console.clientNoiseSuppressionOverride = nil

    if TDDUP.Console.setNoiseSuppressionClientOverride then
        pcall(function() TDDUP.Console.setNoiseSuppressionClientOverride(nil) end)
    end
    TDDUP.Console.quietConsole = value
    return value ~= false
end

local function syncConsoleNoiseCombo(option)
    if not option or not option.getValue then return end
    local selected = tonumber(option:getValue()) or tonumber(option.selected) or 1
    if selected == 2 then
        setSandboxMirrorValue("ConsoleNoiseSuppression", true)
    elseif selected == 3 then
        setSandboxMirrorValue("ConsoleNoiseSuppression", false)
    end
    Options.consoleNoiseOverrideMode = "default"
    Options._lastConsoleNoiseComboValue = getSandboxConsoleNoiseSuppression() and 2 or 3
    applyConsoleNoiseSuppression()
end

local function getSandboxPetNameSlot(id)
    local sv = optionSandboxTable()
    if sv and sv[id] ~= nil then return trimOptionText(sv[id]) end
    if SandboxVars and SandboxVars["TDDUP" .. tostring(id)] ~= nil then
        return trimOptionText(SandboxVars["TDDUP" .. tostring(id)])
    end
    return ""
end


function Options.readSavedClientOverride()
    if Options._loadedSavedClientOverride == true then return end
    Options._loadedSavedClientOverride = true
    if not getFileReader then return end

    local filenames = { "ModOptions.ini", "modOptions.ini", "modoptions.ini" }
    local bestDialogueMode = nil
    local bestDialogueRank = -1
    for _, filename in ipairs(filenames) do
        local reader = nil
        local okOpen = pcall(function() reader = getFileReader(filename, true) end)
        if okOpen and reader then
            while true do
                local line = nil
                local okRead = pcall(function() line = reader:readLine() end)
                if not okRead or line == nil then break end

                local dialogueMode, dialogueRank = parseSavedDialogueLine(line)
                dialogueRank = tonumber(dialogueRank) or 0
                if dialogueMode ~= nil and dialogueRank >= bestDialogueRank then
                    bestDialogueMode = dialogueMode
                    bestDialogueRank = dialogueRank
                end

                -- v1.1.10 Phase A: saved ModOptions.ini values for Sandbox-backed
                -- settings are diagnostics only.  Never let a stale client file win
                -- over the current save's Sandbox values.
                local bringValue = parseSavedBringLine(line)
                local commandUIMode = parseSavedCommandUILine(line)
                local consoleNoiseMode = parseSavedConsoleNoiseLine(line)
                Options.savedBringDiagnostic = bringValue ~= nil and bringValue or Options.savedBringDiagnostic
                Options.savedCommandUIDiagnostic = commandUIMode or Options.savedCommandUIDiagnostic
                Options.savedConsoleNoiseDiagnostic = consoleNoiseMode or Options.savedConsoleNoiseDiagnostic

                local parts = splitPipe(line)
                if isOurModOptionsId(parts[2]) then
                    if parts[1] == "tickbox" and parts[3] == "PortraitFloatingGearVisible" then
                        -- This cosmetic cog toggle has no Sandbox counterpart.
                        setPortraitGearVisible(parts[4])
                    elseif parts[1] == "textentry" and isPetNameOptionId(parts[3]) then
                        Options.savedPetNameDiagnostics = Options.savedPetNameDiagnostics or {}
                        Options.savedPetNameDiagnostics[parts[3]] = trimOptionText(parts[4])
                    end
                end
            end
            pcall(function() reader:close() end)
        end
    end
    if bestDialogueMode ~= nil then
        -- HF67F: preserve this only for diagnostics. A stale ModOptions.ini value
        -- must not silently override the per-save Sandbox dialogue surface.
        Options.savedDialogueOverrideMode = bestDialogueMode
    end
end


local function lower(value)
    if value == nil then return "" end
    return string.lower(tostring(value))
end

local function sandboxTable()
    if not SandboxVars then return nil end
    return SandboxVars.TDDUP
        or SandboxVars.TDDUPMarriageCompanion
        or SandboxVars.TillDeathDoUsPart
        or SandboxVars.WolfBond
end

local function normalizeMode(value)
    local s = lower(value)
    -- v28bi readable Sandbox order:
    -- 1 = Float Text, 2 = Subtitle, 3 = Portrait.
    -- Sandbox and Mod Options use the same 1/2/3 ordering.
    if s == "portrait" or s == "portraits" or s == "portraitchat" or s == "facechat" then
        return "portrait"
    end
    if value == 3 or value == "3" then
        return "portrait"
    end
    if value == 1 or value == "1" or s == "floating" or s == "overhead" or s == "float" or s == "floattext" or s == "say" then
        return "floating"
    end
    if value == 2 or value == "2" or s == "subtitle" or s == "subtitles" or s == "chatterbox" or s == "rail" then
        return "subtitle"
    end
    return nil
end

local function modeToEnum(mode)
    mode = normalizeMode(mode)
    if mode == "floating" then return 1 end
    if mode == "portrait" then return 3 end
    return 2
end

local function updateSandboxOptionValue(key, value)
    return setSandboxMirrorValue(key, value)
end

function Options.setSandboxMode(mode)
    local normalized = normalizeMode(mode) or "subtitle"
    updateSandboxOptionValue("DialogueDisplayMode", modeToEnum(normalized))
    Options.overrideMode = normalized
    Options._sessionDialogueOverride = false
    return normalized
end

function Options.setSandboxDialogueEnum(key, value, minValue, maxValue)
    local n = tonumber(value) or minValue or 1
    minValue = tonumber(minValue) or 1
    maxValue = tonumber(maxValue) or n
    if n < minValue then n = minValue end
    if n > maxValue then n = maxValue end
    n = math.floor(n)
    updateSandboxOptionValue(key, n)
    return n
end

function Options.setSandboxDialogueBool(key, value)
    local b = boolLike(value)
    if b == nil then b = false end
    updateSandboxOptionValue(key, b)
    return b
end

function Options.getSandboxMode()
    local sv = sandboxTable()
    if sv then
        local mode = normalizeMode(sv.DialogueDisplayMode or sv.DialogueDisplay or sv.DialogueMode)
        if mode then return mode end
    end

    -- Some modded sandbox parsers flatten custom names instead of nesting.
    if SandboxVars then
        local mode = normalizeMode(SandboxVars.TDDUPDialogueDisplayMode or SandboxVars.TDDUPDialogueDisplay)
        if mode then return mode end
    end

    return "subtitle"
end

function Options.getClientOverrideMode()
    if Options._loadedSavedClientOverride ~= true then
        Options.readSavedClientOverride()
    end
    if Options._sessionDialogueOverride ~= true then return nil end
    local mode = normalizeMode(Options.overrideMode)
    if mode then return mode end
    return nil
end

function Options.setClientOverrideMode(mode)
    local normalized = normalizeMode(mode)
    if normalized then
        Options.setSandboxMode(normalized)
    end
    Options.apply()
end

function Options.getDisplayMode()
    -- HF67G2: Sandbox and in-game Mod Options share one live value.
    return Options.getSandboxMode() or "subtitle"
end

function Options.isSubtitleMode()
    return Options.getDisplayMode() == "subtitle"
end

function Options.isFloatingMode()
    return Options.getDisplayMode() == "floating"
end

function Options.isPortraitMode()
    return Options.getDisplayMode() == "portrait"
end

function Options.getSandboxCommandUIMode()
    local sv = sandboxTable()
    if sv then
        local mode = normalizeCommandUIMode(sv.SpouseCommandUIMode or sv.CommandUIMode or sv.SpouseCommandsMode)
        if mode then return mode end

        -- Backward compatibility with the old boolean-only sandbox toggle:
        -- true means old radial plus mirrored context; false/nil means radial only.
        local oldContext = boolLike(sv.EnableContextSpouseCommands
            or sv.ContextSpouseCommands
            or sv.SpouseCommandsInContextMenu
            or sv.ControllerContextCommands)
        if oldContext == true then return "both" end
    end

    if SandboxVars then
        local mode = normalizeCommandUIMode(SandboxVars.TDDUPSpouseCommandUIMode or SandboxVars.TDDUPCommandUIMode)
        if mode then return mode end
        local oldContext = boolLike(SandboxVars.TDDUPEnableContextSpouseCommands
            or SandboxVars.TDDUPContextSpouseCommands
            or SandboxVars.TDDUPSpouseCommandsInContextMenu)
        if oldContext == true then return "both" end
    end

    return "radial"
end

function Options.getCommandUIOverrideMode()
    if Options._loadedSavedClientOverride ~= true then
        Options.readSavedClientOverride()
    end
    local mode = normalizeCommandUIMode(Options.commandUIOverrideMode)
    if mode then return mode end
    return nil
end

function Options.setCommandUIOverrideMode(mode)
    local normalized = normalizeCommandUIMode(mode)
    if normalized == "context" then
        setSandboxMirrorValue("SpouseCommandUIMode", 2)
    elseif normalized == "both" then
        setSandboxMirrorValue("SpouseCommandUIMode", 3)
    elseif normalized == "radial" then
        setSandboxMirrorValue("SpouseCommandUIMode", 1)
    end
    Options.commandUIOverrideMode = "default"
    return Options.applyCommandUIMode()
end

function Options.getCommandUIMode()
    -- v1.1.10 Phase A: Sandbox is authoritative.  Mod Options edits this value;
    -- it no longer creates a second client-only override.
    return Options.getSandboxCommandUIMode() or "radial"
end

function Options.applyCommandUIMode()
    WolfCompanion = WolfCompanion or {}
    WolfCompanion.Config = WolfCompanion.Config or {}

    local mode = normalizeCommandUIMode(Options.getCommandUIMode()) or "radial"
    local contextEnabled = (mode == "context" or mode == "both")
    local radialEnabled = (mode == "radial" or mode == "both")

    -- Hard guard: invalid external settings can never disable both.
    if contextEnabled ~= true and radialEnabled ~= true then
        radialEnabled = true
        mode = "radial"
    end

    WolfCompanion.Config.spouseCommandUIMode = mode
    WolfCompanion.Config.enableContextSpouseCommands = contextEnabled
    WolfCompanion.Config.contextCommandMenuEnabled = contextEnabled
    WolfCompanion.Config.enableRadialSpouseCommands = radialEnabled
    WolfCompanion.Config.disableRadialSpouseCommands = radialEnabled ~= true

    return mode
end

function WolfCompanionGetSpouseCommandUIMode()
    if WolfBond and WolfBond.DialogueOptions and WolfBond.DialogueOptions.getCommandUIMode then
        return WolfBond.DialogueOptions.getCommandUIMode()
    end
    return "radial"
end


local function sandboxEnumValue(key, fallback)
    local sv = sandboxTable()
    local value = sv and sv[key] or nil
    if value == nil and SandboxVars then
        value = SandboxVars["TDDUP" .. tostring(key)]
            or SandboxVars["MarriageCompanion" .. tostring(key)]
    end
    local n = tonumber(value)
    if n == nil then n = fallback end
    return math.floor(n or fallback or 1)
end

local function clampEnum(v, lo, hi)
    v = tonumber(v) or lo
    if v < lo then return lo end
    if v > hi then return hi end
    return math.floor(v)
end

function Options.getSandboxTextScale()
    local idx = clampEnum(sandboxEnumValue("DialogueTextScale", 1), 1, 5)
    local map = { 0.75, 0.875, 1.00, 1.15, 1.30 }
    return map[idx] or 0.75, idx
end

function Options.getSandboxTextDurationMultiplier()
    local idx = clampEnum(sandboxEnumValue("DialogueTextDuration", 3), 1, 5)
    local map = { 0.60, 0.80, 1.00, 1.40, 1.90 }
    return map[idx] or 1.00, idx
end

function Options.getSandboxMaxVisibleLines()
    return clampEnum(sandboxEnumValue("DialogueMaxVisibleLines", 3), 1, 5)
end

function Options.getSandboxConversationPaceMultiplier()
    local idx = clampEnum(sandboxEnumValue("DialogueConversationPace", 3), 1, 5)
    local map = { 0.70, 0.85, 1.00, 1.25, 1.55 }
    return map[idx] or 1.00, idx
end

function Options.applySandboxPresentation()
    WolfBond.Config = WolfBond.Config or {}
    local scale, scaleIdx = Options.getSandboxTextScale()
    local durationMul, durationIdx = Options.getSandboxTextDurationMultiplier()
    local paceMul, paceIdx = Options.getSandboxConversationPaceMultiplier()
    local maxLines = Options.getSandboxMaxVisibleLines()

    -- One Sandbox duration control now drives every dialogue surface.
    WolfBond.Config.pairedDialogueSubtitleTicks = math.max(24, math.floor(48 * durationMul + 0.5))
    WolfBond.Config.pairedDialoguePortraitTicks = math.max(48, math.floor(150 * durationMul + 0.5))
    WolfBond.Config.pairedDialogueCustomOverheadTicks = math.max(60, math.floor(210 * durationMul + 0.5))

    -- Conversation pace controls the spacing between turns without changing how
    -- long the individual line remains readable.
    WolfBond.Config.pairedDialogueLineSpacingTicks = math.max(90, math.floor(220 * paceMul + 0.5))
    WolfBond.Config.pairedDialogueInitialDelayTicks = math.max(30, math.floor(70 * paceMul + 0.5))
    WolfBond.Config.pairedDialogueSceneCompleteDelayTicks = math.max(70, math.floor(160 * paceMul + 0.5))
    WolfBond.Config.pairedDialogueDirectLineGapTicks = math.max(30, math.floor(70 * paceMul + 0.5))

    -- One Sandbox text-size control now establishes the baseline across surfaces.
    WolfBond.Config.pairedDialogueTextScale = scale
    WolfBond.Config.pairedDialogueSandboxTextScale = scale
    WolfBond.Config.pairedDialoguePortraitTextScale = scale
    WolfBond.Config.subtitlePanelMaxVisibleLines = maxLines
    if scale <= 0.80 then
        WolfBond.Config.subtitleSize = "normal"
    elseif scale >= 1.22 then
        WolfBond.Config.subtitleSize = "extraLarge"
    else
        WolfBond.Config.subtitleSize = "large"
    end

    WolfBond.DialogueOptions._resolvedTextScale = scale
    WolfBond.DialogueOptions._resolvedTextScaleIndex = scaleIdx
    WolfBond.DialogueOptions._resolvedDurationMultiplier = durationMul
    WolfBond.DialogueOptions._resolvedDurationIndex = durationIdx
    WolfBond.DialogueOptions._resolvedPaceMultiplier = paceMul
    WolfBond.DialogueOptions._resolvedPaceIndex = paceIdx
    return scale, durationMul, maxLines, paceMul
end

function Options.apply()
    Options.applySandboxPresentation()
    local mode = Options.getDisplayMode()

    if mode == "portrait" then
        WolfBond.Config.pairedDialogueDisplayMode = "portrait"
        WolfBond.Config.pairedDialogueInactiveDisplayMode = "custom"
        WolfBond.Config.pairedDialogueUseCustomForActive = false
        WolfBond.Config.subtitlePanelEnabled = false
        pcall(function()
            if WolfBond.PairedDialogue then
                WolfBond.PairedDialogue.subtitles = {}
                if WolfBond.PairedDialogue.subtitlePanel then
                    WolfBond.PairedDialogue.subtitlePanel:setVisible(false)
                end
                if WolfBond.PairedDialogue.applyPortraitGearVisibility then
                    WolfBond.PairedDialogue.applyPortraitGearVisibility()
                end
            end
        end)
    elseif mode == "floating" then
        WolfBond.Config.pairedDialogueDisplayMode = "floating"
        WolfBond.Config.pairedDialogueInactiveDisplayMode = "custom"
        -- v1.1.11: floating means the same anchored WolfBond renderer for BOTH
        -- partners. Vanilla Say() on the active player is intentionally avoided.
        WolfBond.Config.pairedDialogueUseCustomForActive = true
        WolfBond.Config.subtitlePanelEnabled = false
        pcall(function()
            if WolfBond.PairedDialogue then
                WolfBond.PairedDialogue.subtitles = {}
                if WolfBond.PairedDialogue.subtitlePanel then
                    WolfBond.PairedDialogue.subtitlePanel:setVisible(false)
                end
                if WolfBond.PairedDialogue.portraitPanels then
                    for _, panel in pairs(WolfBond.PairedDialogue.portraitPanels) do
                        panel.line = nil
                        panel:setVisible(false)
                    end
                end
                if WolfBond.PairedDialogue.portraitLayoutPanel then WolfBond.PairedDialogue.portraitLayoutPanel:setVisible(false) end
            end
        end)
    else
        WolfBond.Config.pairedDialogueDisplayMode = "subtitle"
        WolfBond.Config.pairedDialogueInactiveDisplayMode = "custom"
        WolfBond.Config.pairedDialogueUseCustomForActive = false
        WolfBond.Config.subtitlePanelEnabled = true
        pcall(function()
            if WolfBond.PairedDialogue and WolfBond.PairedDialogue.portraitPanels then
                for _, panel in pairs(WolfBond.PairedDialogue.portraitPanels) do
                    panel.line = nil
                    panel:setVisible(false)
                end
            end
            if WolfBond.PairedDialogue then
                if WolfBond.PairedDialogue.portraitLayoutPanel then WolfBond.PairedDialogue.portraitLayoutPanel:setVisible(false) end
            end
        end)
    end

    Options.applyCommandUIMode()
    Options.lastAppliedMode = mode
    return mode
end

local function syncFromCombo(option)
    if not option or not option.getValue then return end
    local selected = tonumber(option:getValue()) or tonumber(option.selected) or 2
    if selected < 1 then selected = 1 end
    if selected > 3 then selected = 3 end
    Options._lastComboValue = selected

    local requested = "subtitle"
    if selected == 1 then
        requested = "floating"
    elseif selected == 3 then
        requested = "portrait"
    end

    Options.setSandboxMode(requested)
    Options._dialogueComboMirrorValue = selected
    local applied = Options.apply()
    print("[TDDUP DialogueOptions v1.1.11] liveSwitch"
        .. " selected=" .. tostring(selected)
        .. " requested=" .. tostring(requested)
        .. " sandboxMode=" .. tostring(Options.getSandboxMode())
        .. " resolvedMode=" .. tostring(applied))
end

local function syncSandboxEnumCombo(option, key, minValue, maxValue)
    if not option or not option.getValue then return end
    local selected = tonumber(option:getValue()) or tonumber(option.selected) or minValue or 1
    Options.setSandboxDialogueEnum(key, selected, minValue, maxValue)
    Options.applySandboxPresentation()
end

local function syncBringCombo(option)
    if not option or not option.getValue then return end
    local selected = tonumber(option:getValue()) or tonumber(option.selected) or 1

    if selected == 2 then
        setSandboxMirrorValue("EnableBringMeAlong", true)
    elseif selected == 3 then
        setSandboxMirrorValue("EnableBringMeAlong", false)
    end

    WolfCompanion = WolfCompanion or {}
    WolfCompanion.BringMeAlong = WolfCompanion.BringMeAlong or {}
    WolfCompanion.BringMeAlong.clientOverrideEnabled = nil
    Options._lastBringComboValue = getSandboxBoolValue("EnableBringMeAlong", true) and 2 or 3
end

local function syncCommandUICombo(option)
    if not option or not option.getValue then return end
    local selected = tonumber(option:getValue()) or tonumber(option.selected) or 1

    if selected == 2 then
        setSandboxMirrorValue("SpouseCommandUIMode", 1) -- radial
    elseif selected == 3 then
        setSandboxMirrorValue("SpouseCommandUIMode", 2) -- context
    elseif selected == 4 then
        setSandboxMirrorValue("SpouseCommandUIMode", 3) -- both
    end

    Options.commandUIOverrideMode = "default"
    local mode = Options.getSandboxCommandUIMode()
    Options._lastCommandUIComboValue = mode == "context" and 3 or (mode == "both" and 4 or 2)
    Options.applyCommandUIMode()
end

local function registerPZAPIModOptions()
    if not PZAPI or not PZAPI.ModOptions or not PZAPI.ModOptions.create then
        return false
    end

    if Options._modOptionsRegistered == true then
        return true
    end

    local modOptions = PZAPI.ModOptions:create("MarriageCompanion", TDDUPOptionText("IGUI_TDDUP_Options_Title", "Marriage Companion"))
    if not modOptions then return false end

    modOptions:addTitle(TDDUPOptionText("IGUI_TDDUP_DialogueOptions_Title", "Dialogue"))
    modOptions:addDescription(TDDUPOptionText("IGUI_TDDUP_DialogueOptions_Description", "Choose how spouse dialogue appears."))

    local combo = modOptions:addComboBox(
        "DialogueDisplayMode",
        TDDUPOptionText("IGUI_TDDUP_DialogueDisplayMode", "Dialogue style"),
        TDDUPOptionText("IGUI_TDDUP_DialogueDisplayMode_Tooltip", "Floating text, subtitle box, or portrait chat.")
    )

    -- HF67G2: exact mirror of Sandbox enum.
    -- 1 = Floating text, 2 = Subtitle box, 3 = Portrait chat.
    combo:addItem(TDDUPOptionText("IGUI_TDDUP_DialogueDisplay_Floating", "Floating text"), false)
    combo:addItem(TDDUPOptionText("IGUI_TDDUP_DialogueDisplay_Subtitle", "Subtitle box"), true)
    combo:addItem(TDDUPOptionText("IGUI_TDDUP_DialogueDisplay_Portrait", "Portrait chat"), false)
    local initialDialogueMode = modeToEnum(Options.getSandboxMode())
    combo:setValue(initialDialogueMode)
    Options._lastComboValue = initialDialogueMode
    Options._dialogueComboMirrorValue = initialDialogueMode

    local oldOnChange = combo.onChange
    combo.onChange = function(self)
        if oldOnChange then pcall(oldOnChange, self) end
        syncFromCombo(self)
    end
    combo.onChangeApply = combo.onChange

    local textScaleCombo = modOptions:addComboBox(
        "DialogueTextScale",
        TDDUPOptionText("IGUI_TDDUP_SubtitleTextSize", "Dialogue text size"),
        "Matches the Sandbox dialogue text size."
    )
    textScaleCombo:addItem("75 percent", true)
    textScaleCombo:addItem("87.5 percent", false)
    textScaleCombo:addItem("100 percent", false)
    textScaleCombo:addItem("115 percent", false)
    textScaleCombo:addItem("130 percent", false)
    local _, initialTextScale = Options.getSandboxTextScale()
    textScaleCombo:setValue(initialTextScale)
    local oldTextScaleChange = textScaleCombo.onChange
    textScaleCombo.onChange = function(self)
        if oldTextScaleChange then pcall(oldTextScaleChange, self) end
        syncSandboxEnumCombo(self, "DialogueTextScale", 1, 5)
    end
    textScaleCombo.onChangeApply = textScaleCombo.onChange

    local durationCombo = modOptions:addComboBox(
        "DialogueTextDuration",
        TDDUPOptionText("IGUI_TDDUP_TextDuration", "Dialogue duration"),
        "Matches the Sandbox dialogue duration."
    )
    durationCombo:addItem("Brief", false)
    durationCombo:addItem("Short", false)
    durationCombo:addItem("Normal", true)
    durationCombo:addItem("Long", false)
    durationCombo:addItem("Very long", false)
    local _, initialDuration = Options.getSandboxTextDurationMultiplier()
    durationCombo:setValue(initialDuration)
    local oldDurationChange = durationCombo.onChange
    durationCombo.onChange = function(self)
        if oldDurationChange then pcall(oldDurationChange, self) end
        syncSandboxEnumCombo(self, "DialogueTextDuration", 1, 5)
    end
    durationCombo.onChangeApply = durationCombo.onChange

    local paceCombo = modOptions:addComboBox(
        "DialogueConversationPace",
        TDDUPOptionText("IGUI_TDDUP_ConversationPace", "Conversation pace"),
        "Matches the Sandbox conversation pace."
    )
    paceCombo:addItem("Tight", false)
    paceCombo:addItem("Quick", false)
    paceCombo:addItem("Normal", true)
    paceCombo:addItem("Relaxed", false)
    paceCombo:addItem("Cinematic", false)
    local _, initialPace = Options.getSandboxConversationPaceMultiplier()
    paceCombo:setValue(initialPace)
    local oldPaceChange = paceCombo.onChange
    paceCombo.onChange = function(self)
        if oldPaceChange then pcall(oldPaceChange, self) end
        syncSandboxEnumCombo(self, "DialogueConversationPace", 1, 5)
    end
    paceCombo.onChangeApply = paceCombo.onChange

    local lineCombo = modOptions:addComboBox(
        "DialogueMaxVisibleLines",
        TDDUPOptionText("IGUI_TDDUP_SubtitleLinesShown", "Subtitle lines shown"),
        "Matches the Sandbox subtitle line count."
    )
    lineCombo:addItem("1 line", false)
    lineCombo:addItem("2 lines", false)
    lineCombo:addItem("3 lines", true)
    lineCombo:addItem("4 lines", false)
    lineCombo:addItem("5 lines", false)
    local initialLines = Options.getSandboxMaxVisibleLines()
    lineCombo:setValue(initialLines)
    local oldLineChange = lineCombo.onChange
    lineCombo.onChange = function(self)
        if oldLineChange then pcall(oldLineChange, self) end
        syncSandboxEnumCombo(self, "DialogueMaxVisibleLines", 1, 5)
    end
    lineCombo.onChangeApply = lineCombo.onChange

    local portraitGearTick = modOptions:addTickBox(
        "PortraitFloatingGearVisible",
        TDDUPOptionText("IGUI_TDDUP_PortraitLayoutGearVisible", "Show portrait card cogs"),
        getPortraitGearVisible(),
        TDDUPOptionText("IGUI_TDDUP_PortraitLayoutGearVisible_Tooltip", "Shows matching portrait-card cogs. The floating UI launcher remains available.")
    )

    local oldPortraitGearOnChange = portraitGearTick.onChange
    portraitGearTick.onChange = function(self)
        if oldPortraitGearOnChange then pcall(oldPortraitGearOnChange, self) end
        setPortraitGearVisible(self:getValue())
    end
    portraitGearTick.onChangeApply = portraitGearTick.onChange

    local portraitImagesTick = modOptions:addTickBox(
        "DialoguePortraitImages",
        TDDUPOptionText("IGUI_TDDUP_DialoguePortraitImages", "Show portrait images"),
        (function()
            local sv = sandboxTable()
            local v = nil
            if sv then v = sv.DialoguePortraitImages end
            local b = boolLike(v)
            if b == nil then b = getPortraitImagesVisible() end
            return b
        end)(),
        TDDUPOptionText("IGUI_TDDUP_DialoguePortraitImages_Tooltip", "Keeps the portrait chat text cards visible while hiding the live character face panels.")
    )

    local oldPortraitImagesOnChange = portraitImagesTick.onChange
    portraitImagesTick.onChange = function(self)
        if Options._portraitImagesSyncing == true then return end
        if oldPortraitImagesOnChange then pcall(oldPortraitImagesOnChange, self) end
        Options.setPortraitImagesVisible(self:getValue())
    end
    portraitImagesTick.onChangeApply = portraitImagesTick.onChange

    modOptions:addTitle(TDDUPOptionText("IGUI_TDDUP_CompatibilityOptions_Title", "Recovery"))
    modOptions:addDescription(TDDUPOptionText("IGUI_TDDUP_CompatibilityOptions_Description", "Manual tools for stuck spouses or interior/teleport mods."))

    local bringCombo = modOptions:addComboBox(
        "BringMeAlongEnabled",
        TDDUPOptionText("IGUI_TDDUP_BringMeAlongEnabled", "Bring spouse to me"),
        TDDUPOptionText("IGUI_TDDUP_BringMeAlongEnabled_Tooltip", "Adds a manual rescue command. It is not automatic catch-up.")
    )

    bringCombo:addItem(TDDUPOptionText("IGUI_TDDUP_BringMeAlong_SaveDefault", "Use save default"), true)
    bringCombo:addItem(TDDUPOptionText("IGUI_TDDUP_BringMeAlong_Enabled", "Enabled"), false)
    bringCombo:addItem(TDDUPOptionText("IGUI_TDDUP_BringMeAlong_Disabled", "Disabled"), false)

    local initialBring = getSandboxBoolValue("EnableBringMeAlong", true) and 2 or 3
    bringCombo:setValue(initialBring)
    Options._lastBringComboValue = initialBring

    local oldBringOnChange = bringCombo.onChange
    bringCombo.onChange = function(self)
        if oldBringOnChange then pcall(oldBringOnChange, self) end
        syncBringCombo(self)
    end
    bringCombo.onChangeApply = bringCombo.onChange

    modOptions:addTitle(TDDUPOptionText("IGUI_TDDUP_ContextCommands_Title", "Commands"))
    modOptions:addDescription(TDDUPOptionText("IGUI_TDDUP_ContextCommands_Description", "Choose where spouse commands appear."))

    local commandUICombo = modOptions:addComboBox(
        "SpouseCommandUIMode",
        TDDUPOptionText("IGUI_TDDUP_SpouseCommandUIMode", "Command controls"),
        TDDUPOptionText("IGUI_TDDUP_SpouseCommandUIMode_Tooltip", "Use the command wheel, right-click menu, or both.")
    )

    commandUICombo:addItem(TDDUPOptionText("IGUI_TDDUP_CommandUI_SaveDefault", "Use save default"), true)
    commandUICombo:addItem(TDDUPOptionText("IGUI_TDDUP_CommandUI_RadialOnly", "Command wheel"), false)
    commandUICombo:addItem(TDDUPOptionText("IGUI_TDDUP_CommandUI_ContextOnly", "Right-click menu"), false)
    commandUICombo:addItem(TDDUPOptionText("IGUI_TDDUP_CommandUI_Both", "Both"), false)

    local initialCommandMode = Options.getSandboxCommandUIMode()
    local initialCommandSelected = initialCommandMode == "context" and 3
        or (initialCommandMode == "both" and 4 or 2)
    commandUICombo:setValue(initialCommandSelected)
    Options._lastCommandUIComboValue = initialCommandSelected

    local oldCommandUIOnChange = commandUICombo.onChange
    commandUICombo.onChange = function(self)
        if oldCommandUIOnChange then pcall(oldCommandUIOnChange, self) end
        syncCommandUICombo(self)
    end
    commandUICombo.onChangeApply = commandUICombo.onChange

    local showCompatTick = modOptions:addTickBox(
        "ShowCompatibilityContextMenu",
        TDDUPOptionText("IGUI_TDDUP_ShowCompatibilityContextMenu", "Show extra compatibility right-click menu"),
        getSandboxBoolValue("ShowCompatibilityContextMenu", false),
        TDDUPOptionText("IGUI_TDDUP_ShowCompatibilityContextMenu_Tooltip", "Optional Lifestyle, Nature's Call, CoolSit, and child hobby menus. Automatic care does not depend on showing menus.")
    )
    local oldShowCompatChange = showCompatTick.onChange
    showCompatTick.onChange = function(self)
        if oldShowCompatChange then pcall(oldShowCompatChange, self) end
        setSandboxMirrorValue("ShowCompatibilityContextMenu", self:getValue() == true)
    end
    showCompatTick.onChangeApply = showCompatTick.onChange

    modOptions:addTitle(TDDUPOptionText("IGUI_TDDUP_NeedChatterOptions_Title", "Need comments"))
    modOptions:addDescription(TDDUPOptionText("IGUI_TDDUP_NeedChatterOptions_Description", "Control minor hunger, thirst, and survival chatter."))

    local muteNeedTick = modOptions:addTickBox(
        "MuteFollowSurvivalNeedChatter",
        TDDUPOptionText("IGUI_TDDUP_MuteFollowSurvivalNeedChatter", "Quiet minor need comments"),
        getMuteFollowNeedChatterValue(),
        TDDUPOptionText("IGUI_TDDUP_MuteFollowSurvivalNeedChatter_Tooltip", "Severe warnings still appear.")
    )

    local oldMuteNeedOnChange = muteNeedTick.onChange
    muteNeedTick.onChange = function(self)
        if oldMuteNeedOnChange then pcall(oldMuteNeedOnChange, self) end
        local value = self:getValue() == true
        setSandboxMirrorValue("MuteFollowSurvivalNeedChatter", value)
        setMuteFollowNeedChatterOverride(value)
    end
    muteNeedTick.onChangeApply = muteNeedTick.onChange

    modOptions:addTitle(TDDUPOptionText("IGUI_TDDUP_ConsoleOptions_Title", "Diagnostics"))
    modOptions:addDescription(TDDUPOptionText("IGUI_TDDUP_ConsoleOptions_Description", "Control routine TDDUP console output without hiding real errors or warnings."))

    local consoleNoiseCombo = modOptions:addComboBox(
        "ConsoleNoiseSuppression",
        TDDUPOptionText("IGUI_TDDUP_ConsoleNoiseSuppression", "Console noise suppression"),
        TDDUPOptionText("IGUI_TDDUP_ConsoleNoiseSuppression_Tooltip", "Suppresses routine mod status lines. Errors, warnings, exceptions, crashes, and missing-data diagnostics are always kept.")
    )

    consoleNoiseCombo:addItem(TDDUPOptionText("IGUI_TDDUP_ConsoleNoise_SaveDefault", "Use save default"), true)
    consoleNoiseCombo:addItem(TDDUPOptionText("IGUI_TDDUP_ConsoleNoise_Enabled", "Enabled"), false)
    consoleNoiseCombo:addItem(TDDUPOptionText("IGUI_TDDUP_ConsoleNoise_Disabled", "Disabled"), false)

    local initialConsoleNoise = getSandboxConsoleNoiseSuppression() and 2 or 3
    consoleNoiseCombo:setValue(initialConsoleNoise)
    Options._lastConsoleNoiseComboValue = initialConsoleNoise

    local oldConsoleNoiseOnChange = consoleNoiseCombo.onChange
    consoleNoiseCombo.onChange = function(self)
        if oldConsoleNoiseOnChange then pcall(oldConsoleNoiseOnChange, self) end
        syncConsoleNoiseCombo(self)
    end
    consoleNoiseCombo.onChangeApply = consoleNoiseCombo.onChange

    modOptions:addTitle(TDDUPOptionText("IGUI_TDDUP_PetNameOptions_Title", "Pet names and nicknames"))
    modOptions:addDescription(TDDUPOptionText("IGUI_TDDUP_PetNameOptions_Description", "Choose readable nicknames used in spouse dialogue. Blank slots use first names."))

    local petNameEntries = {}
    local function addPetEntry(id, labelKey, tooltipKey, fallbackLabel, fallbackTooltip)
        local entry = modOptions:addTextEntry(
            id,
            TDDUPOptionText(labelKey, fallbackLabel),
            getSandboxPetNameSlot(id),
            TDDUPOptionText(tooltipKey, fallbackTooltip)
        )
        local oldPetOnChange = entry.onChange
        entry.onChange = function(self)
            if oldPetOnChange then pcall(oldPetOnChange, self) end
            setPetNameClientOverride(id, self:getValue())
        end
        entry.onChangeApply = entry.onChange
        petNameEntries[id] = entry
        setPetNameClientOverride(id, entry:getValue())
        return entry
    end

    local youCallTooltip = "Optional nickname you use for your spouse. Leave blank to use their first name."
    local spouseCallsTooltip = "Optional nickname your spouse uses for you. Leave blank to use your first name."

    addPetEntry("PlayerToSpousePetName1", "IGUI_TDDUP_PlayerToSpousePetName1", "IGUI_TDDUP_PlayerToSpousePetName_Tooltip", "You call spouse: nickname 1", youCallTooltip)
    addPetEntry("PlayerToSpousePetName2", "IGUI_TDDUP_PlayerToSpousePetName2", "IGUI_TDDUP_PlayerToSpousePetName_Tooltip", "You call spouse: nickname 2", youCallTooltip)
    addPetEntry("PlayerToSpousePetName3", "IGUI_TDDUP_PlayerToSpousePetName3", "IGUI_TDDUP_PlayerToSpousePetName_Tooltip", "You call spouse: nickname 3", youCallTooltip)
    addPetEntry("PlayerToSpousePetName4", "IGUI_TDDUP_PlayerToSpousePetName4", "IGUI_TDDUP_PlayerToSpousePetName_Tooltip", "You call spouse: nickname 4", youCallTooltip)
    addPetEntry("PlayerToSpousePetName5", "IGUI_TDDUP_PlayerToSpousePetName5", "IGUI_TDDUP_PlayerToSpousePetName_Tooltip", "You call spouse: nickname 5", youCallTooltip)
    addPetEntry("SpouseToPlayerPetName1", "IGUI_TDDUP_SpouseToPlayerPetName1", "IGUI_TDDUP_SpouseToPlayerPetName_Tooltip", "Spouse calls you: nickname 1", spouseCallsTooltip)
    addPetEntry("SpouseToPlayerPetName2", "IGUI_TDDUP_SpouseToPlayerPetName2", "IGUI_TDDUP_SpouseToPlayerPetName_Tooltip", "Spouse calls you: nickname 2", spouseCallsTooltip)
    addPetEntry("SpouseToPlayerPetName3", "IGUI_TDDUP_SpouseToPlayerPetName3", "IGUI_TDDUP_SpouseToPlayerPetName_Tooltip", "Spouse calls you: nickname 3", spouseCallsTooltip)
    addPetEntry("SpouseToPlayerPetName4", "IGUI_TDDUP_SpouseToPlayerPetName4", "IGUI_TDDUP_SpouseToPlayerPetName_Tooltip", "Spouse calls you: nickname 4", spouseCallsTooltip)
    addPetEntry("SpouseToPlayerPetName5", "IGUI_TDDUP_SpouseToPlayerPetName5", "IGUI_TDDUP_SpouseToPlayerPetName_Tooltip", "Spouse calls you: nickname 5", spouseCallsTooltip)

    Options._combo = combo
    Options._textScaleCombo = textScaleCombo
    Options._durationCombo = durationCombo
    Options._paceCombo = paceCombo
    Options._lineCombo = lineCombo
    Options._portraitGearTick = portraitGearTick
    Options._portraitImagesTick = portraitImagesTick
    Options._bringCombo = bringCombo
    Options._commandUICombo = commandUICombo
    Options._showCompatContextTick = showCompatTick
    Options._muteNeedTick = muteNeedTick
    Options._consoleNoiseCombo = consoleNoiseCombo
    Options._petNameEntries = petNameEntries
    Options._modOptionsRegistered = true
    Options.apply()
    setPortraitGearVisible(portraitGearTick:getValue())
    setPortraitImagesVisible(getSandboxBoolValue("DialoguePortraitImages", true))
    Options._lastPortraitImagesValue = getSandboxBoolValue("DialoguePortraitImages", true)
    syncBringCombo(bringCombo)
    syncCommandUICombo(commandUICombo)
    setMuteFollowNeedChatterOverride(muteNeedTick:getValue())
    syncConsoleNoiseCombo(consoleNoiseCombo)
    return true
end

function Options.registerModOptions()
    local ok, result = pcall(registerPZAPIModOptions)
    if not ok then
        print("[TDDUP DialogueOptions] Mod Options registration skipped: " .. tostring(result))
        return false
    end
    return result
end

local tickCounter = 0

local function mirrorModOptionsFromSandbox(reason)
    local function setCombo(field, desired)
        local c = Options[field]
        if not c or not c.getValue or not c.setValue then return end
        local current = tonumber(c:getValue()) or tonumber(c.selected) or -1
        if current ~= desired then pcall(function() c:setValue(desired) end) end
    end

    -- v1.1.10 Phase A correction:
    -- PZAPI ModOptions does not reliably invoke an individual option's onChange
    -- callback on every UI/apply path.  Track the value we last mirrored into
    -- the control.  If the control now differs from that value, treat it as a
    -- real user-side change and write it into Sandbox BEFORE any mirror-back.
    -- If the control still equals our last mirror while Sandbox changed, Sandbox
    -- wins and is mirrored outward.
    local dialogueSelected = modeToEnum(Options.getSandboxMode())
    local combo = Options._combo
    if combo and combo.getValue and combo.setValue then
        local current = tonumber(combo:getValue()) or tonumber(combo.selected) or dialogueSelected
        local lastMirror = tonumber(Options._dialogueComboMirrorValue)
        if lastMirror == nil then
            lastMirror = dialogueSelected
            Options._dialogueComboMirrorValue = lastMirror
        end

        if current ~= lastMirror then
            -- User changed the Mod Options control since our last programmatic
            -- mirror.  Capture it instead of overwriting it.
            syncFromCombo(combo)
            dialogueSelected = modeToEnum(Options.getSandboxMode())
            Options._dialogueComboMirrorValue = dialogueSelected
            print("[TDDUP DialogueOptions v1.1.11] controlChangeCaptured"
                .. " current=" .. tostring(current)
                .. " sandboxMode=" .. tostring(Options.getSandboxMode())
                .. " resolvedMode=" .. tostring(Options.getDisplayMode()))
        elseif current ~= dialogueSelected then
            -- Sandbox changed elsewhere (Sandbox UI/load/admin path). Mirror it
            -- into Mod Options without treating our own setValue as a user edit.
            pcall(function() combo:setValue(dialogueSelected) end)
            Options._dialogueComboMirrorValue = dialogueSelected
        end
    end
    Options._lastComboValue = dialogueSelected

    local _, scaleIdx = Options.getSandboxTextScale()
    local _, durationIdx = Options.getSandboxTextDurationMultiplier()
    local _, paceIdx = Options.getSandboxConversationPaceMultiplier()
    setCombo("_textScaleCombo", scaleIdx)
    setCombo("_durationCombo", durationIdx)
    setCombo("_paceCombo", paceIdx)
    setCombo("_lineCombo", Options.getSandboxMaxVisibleLines())

    local portraitImages = getSandboxBoolValue("DialoguePortraitImages", true)
    if Options._portraitImagesTick and Options._portraitImagesTick.getValue and Options._portraitImagesTick.setValue then
        local current = Options._portraitImagesTick:getValue() == true
        if current ~= portraitImages then
            Options._portraitImagesSyncing = true
            pcall(function() Options._portraitImagesTick:setValue(portraitImages) end)
            Options._portraitImagesSyncing = false
        end
    end
    if Options._lastPortraitImagesValue ~= portraitImages then
        print("[TDDUP PortraitSync v1.1.17] sandboxMirror visible=" .. tostring(portraitImages))
        setPortraitImagesVisible(portraitImages)
    end
    Options._lastPortraitImagesValue = portraitImages

    -- Sandbox-backed compatibility/command controls.
    local bringSelected = getSandboxBoolValue("EnableBringMeAlong", true) and 2 or 3
    setCombo("_bringCombo", bringSelected)
    Options._lastBringComboValue = bringSelected
    WolfCompanion = WolfCompanion or {}
    WolfCompanion.BringMeAlong = WolfCompanion.BringMeAlong or {}
    WolfCompanion.BringMeAlong.clientOverrideEnabled = nil

    local commandMode = Options.getSandboxCommandUIMode()
    local commandSelected = commandMode == "context" and 3 or (commandMode == "both" and 4 or 2)
    setCombo("_commandUICombo", commandSelected)
    Options._lastCommandUIComboValue = commandSelected
    Options.commandUIOverrideMode = "default"
    local extraMenu = getSandboxBoolValue("ShowCompatibilityContextMenu", false)
    if Options._showCompatContextTick and Options._showCompatContextTick.getValue and Options._showCompatContextTick.setValue then
        if (Options._showCompatContextTick:getValue() == true) ~= extraMenu then
            pcall(function() Options._showCompatContextTick:setValue(extraMenu) end)
        end
    end

    local muteNeed = getSandboxBoolValue("MuteFollowSurvivalNeedChatter", false)
    if Options._muteNeedTick and Options._muteNeedTick.getValue and Options._muteNeedTick.setValue then
        local current = Options._muteNeedTick:getValue() == true
        if current ~= muteNeed then pcall(function() Options._muteNeedTick:setValue(muteNeed) end) end
    end
    Options._lastMuteNeedValue = muteNeed
    setMuteFollowNeedChatterOverride(muteNeed)

    local consoleSelected = getSandboxConsoleNoiseSuppression() and 2 or 3
    setCombo("_consoleNoiseCombo", consoleSelected)
    Options._lastConsoleNoiseComboValue = consoleSelected
    Options.consoleNoiseOverrideMode = "default"
    applyConsoleNoiseSuppression()

    -- Pet-name text storage is now mirrored to Sandbox, but Phase B still owns
    -- address-book precedence and how often those names are spoken.
    if Options._petNameEntries then
        for id, entry in pairs(Options._petNameEntries) do
            if entry and entry.getValue and entry.setValue then
                local desired = getSandboxPetNameSlot(id)
                local current = trimOptionText(entry:getValue())
                if current ~= desired then pcall(function() entry:setValue(desired) end) end
                Options.petNameClientOverrides[id] = desired
                WolfBond.PetNames = WolfBond.PetNames or {}
                WolfBond.PetNames.clientOverrideSlots = WolfBond.PetNames.clientOverrideSlots or {}
                WolfBond.PetNames.clientOverrideSlots[id] = desired
            end
        end
    end

    Options.apply()
    Options.applyCommandUIMode()
    if reason then
        Options._lastMirrorReason = tostring(reason)
    end
end

local function pollOptions()
    tickCounter = tickCounter + 1
    if tickCounter < 90 then return end
    tickCounter = 0
    if Options._modOptionsRegistered ~= true then
        Options.registerModOptions()
    end
    mirrorModOptionsFromSandbox("tick")
end

Options.readSavedClientOverride()
Options.apply()
applyConsoleNoiseSuppression()

if Events and Events.OnGameBoot then
    Events.OnGameBoot.Add(function()
        Options.registerModOptions()
        Options.apply()
    end)
end

if Events and Events.OnMainMenuEnter then
    Events.OnMainMenuEnter.Add(function()
        Options.registerModOptions()
        Options.apply()
    end)
end

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function()
        Options.registerModOptions()
        mirrorModOptionsFromSandbox("game_start")
        print("[TDDUP DialogueOptions v1.1.11 PhaseA] authority=Sandbox"
            .. " sandboxMode=" .. tostring(Options.getSandboxMode())
            .. " resolvedMode=" .. tostring(Options.getDisplayMode())
            .. " durationEnum=" .. tostring(Options._resolvedDurationIndex)
            .. " textScaleEnum=" .. tostring(Options._resolvedTextScaleIndex)
            .. " paceEnum=" .. tostring(Options._resolvedPaceIndex or "?")
            .. " mirror=live")
    end)
end

-- v1.1.10 Phase A: this was previously wired to OnGameStart by mistake.
-- Polling is mirror-only; it never interprets a stale PZAPI control value as
-- authoritative over the save's Sandbox values.
if Events and Events.OnTick and Options._dialoguePollRegistered ~= true then
    Events.OnTick.Add(pollOptions)
    Options._dialoguePollRegistered = true
end
if Events and Events.OnCreatePlayer and Events.OnCreatePlayer.Add then
    Events.OnCreatePlayer.Add(function()
        mirrorModOptionsFromSandbox("create_player")
    end)
end

function TDDUP_DialogueOptions_Status()
    local comboValue = nil
    if Options._combo and Options._combo.getValue then
        local ok, value = pcall(function() return Options._combo:getValue() end)
        if ok then comboValue = value end
    end
    print("[TDDUP DialogueOptions Status]"
        .. " version=" .. tostring(Options.version)
        .. " sandboxMode=" .. tostring(Options.getSandboxMode())
        .. " resolvedMode=" .. tostring(Options.getDisplayMode())
        .. " comboSelected=" .. tostring(comboValue)
        .. " lastCombo=" .. tostring(Options._lastComboValue)
        .. " pollRegistered=" .. tostring(Options._dialoguePollRegistered == true)
        .. " authority=Sandbox"
        .. " mirrorReason=" .. tostring(Options._lastMirrorReason)
        .. " savedClientDiagnostic=" .. tostring(Options.savedDialogueOverrideMode))
    return Options.getDisplayMode()
end


print("[TDDUP DialogueOptions] loaded " .. tostring(Options.version) .. " default=" .. tostring(Options.getDisplayMode()) .. " unifiedPortrait=true portraitCardCogs=" .. tostring(getPortraitGearVisible()) .. " floatingLayoutGearAlwaysAvailable=true portraitImages=" .. tostring(getPortraitImagesVisible()) .. " petNameModOptions=true readablePetNameLabels=true needMuteModOptions=true consoleNoiseSandbox=true consoleNoiseModOptions=true modOptionsIdRepair=true")
