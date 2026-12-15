-- Client Mod Options for TDDUP Family Controls.
-- Tri-state: Use Sandbox default / Enabled / Disabled.

pcall(require, "TDDUPFamilyControls/TDDUP_FamilyControls_Core")

TDDUPFamilyControls = TDDUPFamilyControls or {}
local C = TDDUPFamilyControls
C.ModOptions = C.ModOptions or {}
local O = C.ModOptions

if O.__installed == true then return end
O.__installed = true
O.version = "0.8-hf74-scene-visual-modoptions"
O.registered = false

local function text(key, fallback)
    if getText then
        local ok, value = pcall(getText, key)
        if ok and type(value) == "string" and value ~= "" and value ~= key
            and not string.find(value, "IGUI_", 1, true)
        then
            return value
        end
    end
    return fallback or tostring(key or "")
end

local function selectedToMode(value)
    value = tonumber(value) or 1
    if value == 2 then return "enabled" end
    if value == 3 then return "disabled" end
    return "default"
end

local function modeToSelected(mode)
    if mode == "enabled" then return 2 end
    if mode == "disabled" then return 3 end
    return 1
end

local function splitPipe(line)
    local out = {}
    for part in string.gmatch(tostring(line or "") .. "|", "([^|]*)|") do
        out[#out + 1] = part
    end
    return out
end

function O.readSavedModes()
    if O._savedRead == true then return end
    O._savedRead = true
    if not getFileReader or not C or not C.OPTION_DEFS then return end

    local valid = {}
    for _, def in ipairs(C.OPTION_DEFS or {}) do valid[def.id] = true end
    valid.IntimacyPresentationMode = true
    valid.IntimacyDialogueMode = true

    for _, filename in ipairs({ "ModOptions.ini", "modOptions.ini", "modoptions.ini" }) do
        local reader = nil
        local ok = pcall(function() reader = getFileReader(filename, true) end)
        if ok and reader then
            while true do
                local line = nil
                local okLine = pcall(function() line = reader:readLine() end)
                if not okLine or line == nil then break end
                local p = splitPipe(line)
                if p[1] == "combobox" and p[2] == "TDDUPFamilyControls" and valid[tostring(p[3] or "")] then
                    if tostring(p[3]) == "IntimacyPresentationMode" then
                        local selected = tonumber(p[4]) or 1
                        C.savedModes.IntimacyPresentationMode = selected == 2 and "onscreen" or (selected == 3 and "implied" or "default")
                    elseif tostring(p[3]) == "IntimacyDialogueMode" then
                        local selected = tonumber(p[4]) or 1
                        C.savedModes.IntimacyDialogueMode = selected == 2 and "both"
                            or (selected == 3 and "onscreen" or (selected == 4 and "implied" or (selected == 5 and "off" or "default")))
                    else
                        C.savedModes[p[3]] = selectedToMode(p[4])
                    end
                end
            end
            pcall(function() reader:close() end)
        end
    end
end

local function presentationModeToSelected(mode)
    if mode == "onscreen" then return 2 end
    if mode == "implied" then return 3 end
    return 1
end

local function setupPresentationCombo(opts)
    local id = "IntimacyPresentationMode"
    local label = text("IGUI_TDDUPFamilyControls_IntimacyPresentationMode", "Intimacy presentation")
    local tooltip = text("IGUI_TDDUPFamilyControls_IntimacyPresentationMode_Tooltip",
        "Choose on-screen animation or an implied privacy card. Gameplay effects remain active in both modes.")
    local combo = opts:addComboBox(id, label, tooltip)
    combo:addItem(text("IGUI_TDDUPFamilyControls_UseSandbox", "Use Sandbox default"), true)
    combo:addItem(text("IGUI_TDDUPFamilyControls_IntimacyPresentation_OnScreen", "On Screen"), false)
    combo:addItem(text("IGUI_TDDUPFamilyControls_IntimacyPresentation_Implied", "Implied"), false)
    local mode = C.GetPresentationOverride and C.GetPresentationOverride() or "default"
    combo:setValue(presentationModeToSelected(mode))
    local old = combo.onChange
    combo.onChange = function(self)
        if old then pcall(old, self) end
        local selected = tonumber(self:getValue()) or 1
        local nextMode = selected == 2 and "onscreen" or (selected == 3 and "implied" or "default")
        if C.SetPresentationOverride then C.SetPresentationOverride(nextMode) end
    end
    combo.onChangeApply = combo.onChange
    O.presentationCombo = combo
    return combo
end

local function dialogueModeToSelected(mode)
    if mode == "both" then return 2 end
    if mode == "onscreen" then return 3 end
    if mode == "implied" then return 4 end
    if mode == "off" then return 5 end
    return 1
end

local function setupDialogueCombo(opts)
    local combo = opts:addComboBox("IntimacyDialogueMode",
        text("IGUI_TDDUPFamilyControls_IntimacyDialogueMode", "Intimacy dialogue"),
        text("IGUI_TDDUPFamilyControls_IntimacyDialogueMode_Tooltip", "Choose where brief private-scene reactions appear."))
    combo:addItem(text("IGUI_TDDUPFamilyControls_UseSandbox", "Use Sandbox default"), true)
    combo:addItem(text("IGUI_TDDUPFamilyControls_IntimacyDialogue_Both", "Both presentation modes"), false)
    combo:addItem(text("IGUI_TDDUPFamilyControls_IntimacyDialogue_OnScreen", "On Screen only"), false)
    combo:addItem(text("IGUI_TDDUPFamilyControls_IntimacyDialogue_Implied", "Implied only"), false)
    combo:addItem(text("IGUI_TDDUPFamilyControls_IntimacyDialogue_Off", "Off"), false)
    combo:setValue(dialogueModeToSelected(C.GetDialogueOverride and C.GetDialogueOverride() or "default"))
    combo.onChange = function(self)
        local selected = tonumber(self:getValue()) or 1
        local mode = selected == 2 and "both" or (selected == 3 and "onscreen"
            or (selected == 4 and "implied" or (selected == 5 and "off" or "default")))
        if C.SetDialogueOverride then C.SetDialogueOverride(mode) end
    end
    combo.onChangeApply = combo.onChange
    O.dialogueCombo = combo
    return combo
end

local function setupCombo(opts, def)
    local id = def.id
    local label = text("IGUI_TDDUPFamilyControls_" .. id, def.label or id)
    local tooltip = text("IGUI_TDDUPFamilyControls_" .. id .. "_Tooltip", "Override the save Sandbox default for " .. tostring(def.label or id) .. ".")
    local combo = opts:addComboBox(id, label, tooltip)
    combo:addItem(text("IGUI_TDDUPFamilyControls_UseSandbox", "Use Sandbox default"), true)
    combo:addItem(text("IGUI_TDDUPFamilyControls_Enabled", "Enabled"), false)
    combo:addItem(text("IGUI_TDDUPFamilyControls_Disabled", "Disabled"), false)

    local mode = C.GetOverrideMode and C.GetOverrideMode(id) or "default"
    combo:setValue(modeToSelected(mode))

    local old = combo.onChange
    combo.onChange = function(self)
        if old then pcall(old, self) end
        if C.SetOverrideMode then C.SetOverrideMode(id, selectedToMode(self:getValue())) end
    end
    combo.onChangeApply = combo.onChange
    return combo
end

function O.register()
    if O.registered == true then return true end
    if not PZAPI or not PZAPI.ModOptions or not PZAPI.ModOptions.create then
        return false
    end

    O.readSavedModes()

    local opts = PZAPI.ModOptions:create(
        "TDDUPFamilyControls",
        text("IGUI_TDDUPFamilyControls_Title", "Marriage Companion - Family & Parenthood")
    )
    if not opts then return false end

    opts:addTitle(text("IGUI_TDDUPFamilyControls_SystemsTitle", "Family and parenthood features"))
    opts:addDescription(text(
        "IGUI_TDDUPFamilyControls_Description",
        "Client overrides for the save Sandbox defaults. These switches preserve saved data; they only block new runtime actions and effects."
    ))

    for _, def in ipairs(C.OPTION_DEFS or {}) do
        setupCombo(opts, def)
        if def.id == "AdultContentEnabled" then
            setupPresentationCombo(opts)
            setupDialogueCombo(opts)
        end
    end

    O.modOptions = opts
    O.registered = true
    if C.ApplyAll then C.ApplyAll("mod_options_register") end
    return true
end

O.readSavedModes()
pcall(O.register)

if Events and Events.OnGameBoot then Events.OnGameBoot.Add(function() pcall(O.register) end) end
if Events and Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function() pcall(O.register) end) end
if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function()
        pcall(O.register)
        if C.ApplyAll then C.ApplyAll("mod_options_game_start") end
    end)
end

print("[TDDUPFamilyControls] Mod Options active " .. tostring(O.version))
