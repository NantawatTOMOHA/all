-- polished: load banner removed

WolfCompanion = WolfCompanion or {}
WolfCompanion.Dialogue = WolfCompanion.Dialogue or {}
WolfCompanion.Config = WolfCompanion.Config or {}

--------------------------------------------------
-- WOLF COMPANION DIALOGUE DEPOT
--------------------------------------------------
-- Purpose:
-- - Keep spoken lines out of movement/traversal/command logic.
-- - Let future modules ask for dialogue by event key.
-- - Make line expansion easy without hunting through every file.
-- - Fail safely if dialogue is disabled or a key is missing.
--
-- Design rule:
-- Gameplay modules should call:
--   WolfCompanion.sayDialogue(character, "category.event", "Fallback line")
-- or:
--   WolfCompanion.chooseDialogue("category.event", "Fallback line")
--
-- To expand later, add more strings to WolfCompanion.Dialogue.lines below.
--------------------------------------------------

WolfCompanion.Config.dialogueEnabled = WolfCompanion.Config.dialogueEnabled ~= false
WolfCompanion.Config.dialogueDebug = WolfCompanion.Config.dialogueDebug == true
WolfCompanion.Config.dialogueDefaultCooldownTicks = WolfCompanion.Config.dialogueDefaultCooldownTicks or 0

WolfCompanion.Dialogue.lines = WolfCompanion.Dialogue.lines or {
    --------------------------------------------------
    -- PACING / WAIT-UP
    --------------------------------------------------
    ["pacing.spacing"] = {
        "Hey--don't lose me!",
        "Wait up, I'm coming!",
        "I'm right here--slow down!",
        "Give me a second!",
        "You planning to leave without me?",
    },

    ["pacing.trailing"] = {
        "Hey--don't lose me!",
        "Wait up, I'm coming!",
        "I'm right here--slow down!",
        "Give me a second!",
    },

    ["pacing.waiting"] = {
        "Hey--don't lose me!",
        "Wait up, I'm coming!",
        "I'm right here--slow down!",
        "Give me a second!",
    },

    --------------------------------------------------
    -- DUO SURVIVAL / FOLLOW-MODE PADDING
    --------------------------------------------------
    ["survival.floor"] = {
        "I'm hurt, but I'm still here!",
        "Still with you!",
        "That was close!",
        "I'm not done yet!",
    },

    ["survival.dragdown"] = {
        "Not going down like that!",
        "Get them off me!",
        "I'm still up!",
        "I'm not done yet!",
    },

    ["survival.needHelp"] = {
        "Come here--I need you!",
        "I need help first!",
        "Help me up!",
        "Stay with me!",
    },

    ["survival.helpUp"] = {
        "Help me up!",
        "Hand. Now.",
        "Get me up--I've got you.",
        "I've got you, pull!",
    },

    ["survival.revived"] = {
        "I'm up... but I'm hurt.",
        "I'm back on my feet.",
        "That was close.",
        "I can move, but I'm not okay.",
        "I'm still with you. Just hurting.",
    },

    ["survival.medicalProtection"] = {
        "I need your hands on this. I'm hurt.",
        "Don't switch with me yet. I need treatment first.",
        "I'm still here, but this needs care.",
        "I can stay with you, but I need those wounds treated.",
        "Bleeding first. Then we argue.",
    },

    ["survival.switchBlockedMedical"] = {
        "Not yet. I need you to carry this one.",
        "I need treatment before I can handle this.",
        "Patch me up first. Then I'll be okay.",
        "I can't focus like this. Treat the wounds first.",
        "Don't make me be stubborn about this.",
    },

    ["survival.treatmentNeededMinor"] = {
        "It's not too bad, but I should clean it.",
        "Just a scratch, I think. Still needs a look.",
        "I can keep moving. Check it when we can.",
    },

    ["survival.treatmentNeededSubstantial"] = {
        "This is worse than a scratch.",
        "I'm bleeding. I need a bandage.",
        "I can move, but I need treatment soon.",
        "If I try to ignore it, yell at me.",
    },

    ["survival.treatmentNeededCritical"] = {
        "This is bad. I need you. Now.",
        "I'm not okay. Please treat this.",
        "I can't keep going like this.",
        "Stop the bleeding. Stay with me.",
        "I need help before this gets worse.",
    },

    ["survival.stabilized"] = {
        "Okay... that's better.",
        "I think you stopped the worst of it.",
        "I'm still hurting, but I'm stable.",
        "Okay. There you are. I can breathe again.",
    },

    ["survival.switchUnlockedMedical"] = {
        "I think I can manage now.",
        "I'm steady enough now.",
        "Okay. I can take over if you need me to.",
        "Still sore, but I'm not falling apart anymore.",
    },

    ["survival.partnerTreating"] = {
        "Hold still, {partner_soft}. I've got you.",
        "Let me see the wound.",
        "Nope, {partner_affectionate}. You're not doing this alone.",
        "Eyes on me. I'm fixing this.",
        "Stay with me. I've got the rest.",
    },

    --------------------------------------------------
    -- COMMANDS
    --------------------------------------------------
    ["command.follow"] = {
        "I'm with you, {partner_affectionate}.",
        "Yep, coming, {partner}.",
        "Go. I'm with you.",
        "You're not losing me that easy.",
    },

    ["command.stay"] = {
        "I'll be here, {partner_soft}.",
        "Yeah, yeah. I'm staying.",
        "Go do your thing, {partner}. I'll wait.",
        "Fine. But come back.",
    },

    --------------------------------------------------
    -- DEBUG / TEST
    --------------------------------------------------
    ["debug.test"] = {
        "Dialogue system online.",
        "I can talk from the dialogue depot now.",
        "Line bank test successful.",
    },
}

--------------------------------------------------
-- INTERNAL HELPERS
--------------------------------------------------

local function WCDLG_log(text)
    if WolfCompanion.Config.dialogueDebug ~= true then return end

    if WolfCompanion.log then
        WolfCompanion.log("[Dialogue] " .. tostring(text))
    else
        print("[WolfCompanion][Dialogue] " .. tostring(text))
    end
end
local function WCDLG_say(character, text)
    if not character or not text then return false end
    text = tostring(text)
    if WolfBond and WolfBond.PetNames and type(WolfBond.PetNames.renderForCharacter) == "function" then
        local ok, rendered = pcall(function() return WolfBond.PetNames.renderForCharacter(character, text) end)
        if ok and rendered then text = tostring(rendered) end
    end

    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok, result = pcall(function() return WolfBond.PairedDialogue.say(character, text, nil) end)
        if ok and result ~= false then return true end
    end

    -- Workshop subtitle build: do not fall back to vanilla Say(), because that
    -- recreates floating overhead text.
    print("[WolfCompanion][Dialogue][subtitle-missing] " .. text)
    return false
end


local function WCDLG_getCharacterDialogueMD(character)
    if not character or not character.getModData then return nil end

    local md = character:getModData()
    if not md then return nil end

    md.wolfCompanionDialogue = md.wolfCompanionDialogue or {}
    md.wolfCompanionDialogue.cooldowns = md.wolfCompanionDialogue.cooldowns or {}

    return md.wolfCompanionDialogue
end

local function WCDLG_getLines(key)
    if not key then return nil end
    if not WolfCompanion.Dialogue or not WolfCompanion.Dialogue.lines then return nil end
    return WolfCompanion.Dialogue.lines[key]
end

local function WCDLG_randomIndex(count)
    if not count or count <= 0 then return nil end

    if ZombRand then
        return ZombRand(count) + 1
    end

    return math.random(count)
end

local function WCDLG_tickCharacterCooldowns(character)
    local dlg = WCDLG_getCharacterDialogueMD(character)
    if not dlg or not dlg.cooldowns then return end

    for key, value in pairs(dlg.cooldowns) do
        if value and value > 0 then
            dlg.cooldowns[key] = value - 1
        end
    end
end

--------------------------------------------------
-- PUBLIC API
--------------------------------------------------

function WolfCompanion.getDialogueLines(key)
    return WCDLG_getLines(key)
end

function WolfCompanion.chooseDialogue(key, fallback)
    local lines = WCDLG_getLines(key)

    if lines and #lines > 0 then
        local idx = WCDLG_randomIndex(#lines)
        if idx and lines[idx] then
            return lines[idx]
        end
    end

    return fallback or "Okay."
end

function WolfCompanion.addDialogueLine(key, line)
    if not key or not line then return false end

    WolfCompanion.Dialogue.lines = WolfCompanion.Dialogue.lines or {}
    WolfCompanion.Dialogue.lines[key] = WolfCompanion.Dialogue.lines[key] or {}

    table.insert(WolfCompanion.Dialogue.lines[key], line)
    return true
end

function WolfCompanion.addDialogueLines(key, lines)
    if not key or not lines then return false end

    WolfCompanion.Dialogue.lines = WolfCompanion.Dialogue.lines or {}
    WolfCompanion.Dialogue.lines[key] = WolfCompanion.Dialogue.lines[key] or {}

    for i = 1, #lines do
        if lines[i] then
            table.insert(WolfCompanion.Dialogue.lines[key], lines[i])
        end
    end

    return true
end

function WolfCompanion.setDialogueLines(key, lines)
    if not key or not lines then return false end

    WolfCompanion.Dialogue.lines = WolfCompanion.Dialogue.lines or {}
    WolfCompanion.Dialogue.lines[key] = lines

    return true
end

function WolfCompanion.tickDialogueCooldowns(character)
    WCDLG_tickCharacterCooldowns(character)
end

function WolfCompanion.canSayDialogue(character, cooldownKey)
    if not cooldownKey then return true end

    local dlg = WCDLG_getCharacterDialogueMD(character)
    if not dlg or not dlg.cooldowns then return true end

    return not dlg.cooldowns[cooldownKey] or dlg.cooldowns[cooldownKey] <= 0
end

function WolfCompanion.sayDialogue(character, key, fallback, options)
    if WolfCompanion.Config.dialogueEnabled ~= true then return false end
    if not character then return false end

    options = options or {}

    local cooldownKey = options.cooldownKey
    local cooldownTicks = options.cooldownTicks or WolfCompanion.Config.dialogueDefaultCooldownTicks or 0

    if cooldownKey and WolfCompanion.canSayDialogue(character, cooldownKey) ~= true then
        return false
    end

    local line = WolfCompanion.chooseDialogue(key, fallback)
    if not line then return false end

    if WCDLG_say(character, line) ~= true then return false end

    if cooldownKey and cooldownTicks and cooldownTicks > 0 then
        local dlg = WCDLG_getCharacterDialogueMD(character)
        if dlg and dlg.cooldowns then
            dlg.cooldowns[cooldownKey] = cooldownTicks
        end
    end

    WCDLG_log("said key=" .. tostring(key) .. " line=" .. tostring(line))

    return true
end

function WolfCompanion.printDialogueBanks()
    if not WolfCompanion.Dialogue or not WolfCompanion.Dialogue.lines then
        print("[WolfCompanion][Dialogue] no dialogue banks loaded")
        return
    end

    print("[WolfCompanion][Dialogue] banks loaded:")

    for key, lines in pairs(WolfCompanion.Dialogue.lines) do
        local count = 0
        if lines then count = #lines end
        print("[WolfCompanion][Dialogue]  - " .. tostring(key) .. " = " .. tostring(count) .. " lines")
    end
end
