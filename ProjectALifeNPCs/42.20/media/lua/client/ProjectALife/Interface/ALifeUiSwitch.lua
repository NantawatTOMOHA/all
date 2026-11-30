require "ProjectALife/Core/ALifeText"

ProjectALife = ProjectALife or {}

local Switch = { keys = { "uiHud", "uiSideButtons", "uiJournalButton", "uiRepBar", "menuRows", "uiInventoryRows",
    "uiToasts", "speechBubbles", "startCard", "uiCompanionRows" } }
ProjectALife.UiSwitch = Switch

-- Client interface toggles kept in MenuPrefs. A missing module, pref or key reads as ON.
function Switch.rowOn()
    local ex = ProjectALife.Experiments
    if ex == nil or type(ex.enabled) ~= "function" then return true end
    return ex.enabled("featsw2_interface") == true
end

function Switch.on(key)
    if not Switch.rowOn() then return true end
    local prefs = ProjectALife.MenuPrefs
    if prefs == nil or type(prefs.load) ~= "function" then return true end
    local values = prefs.load()
    return type(values) ~= "table" or values[key] ~= false
end

function Switch.set(key, enabled)
    local prefs = ProjectALife.MenuPrefs
    if prefs == nil or type(prefs.load) ~= "function" then return false end
    local values = prefs.load()
    if type(values) ~= "table" then return false end
    values[key] = enabled == true
    if type(prefs.persist) == "function" then prefs.persist() end
    return values[key]
end

function Switch.flip(key)
    return Switch.set(key, not Switch.on(key))
end

-- Master interface style (MenuPrefs.uiClassic). Row off or a missing pref reads New.
function Switch.classicRowOn()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled("classic_ui_switch") == true
end

function Switch.classic()
    if not Switch.classicRowOn() then return false end
    local prefs = ProjectALife.MenuPrefs
    if prefs == nil or type(prefs.load) ~= "function" then return false end
    local values = prefs.load()
    return type(values) == "table" and values.uiClassic == true
end

function Switch.setClassic(enabled)
    if not Switch.classicRowOn() then return false end
    local prefs = ProjectALife.MenuPrefs
    if prefs == nil or type(prefs.load) ~= "function" then return false end
    local values = prefs.load()
    if type(values) ~= "table" then return false end
    values.uiClassic = enabled == true
    if type(prefs.persist) == "function" then prefs.persist() end
    return values.uiClassic
end

function Switch.flipClassic()
    return Switch.setClassic(not Switch.classic())
end

function Switch.rows()
    local Text = ProjectALife.Text
    return {
        { key = "uiHud", label = Text.ui("A-Life HUD"), tip = Text.ui("Task tracker, task arrow and task markers on the screen") },
        { key = "uiSideButtons", label = Text.ui("Window buttons"), tip = Text.ui("The A-Life button added to the radio window") },
        { key = "uiJournalButton", label = Text.ui("Journal button"), tip = Text.ui("The A-Life button on the left bar. The Journal key still works") },
        { key = "uiRepBar", label = Text.ui("Reputation bar"), tip = Text.ui("The reputation bar that shows when your standing changes") },
        { key = "menuRows", label = Text.ui("Right-click entries"), tip = Text.ui("A-Life rows in the right-click menu") },
        { key = "uiInventoryRows", label = Text.ui("Inventory entries"), tip = Text.ui("A-Life rows when you right-click an item") },
        { key = "uiToasts", label = Text.ui("Notification cards"), tip = Text.ui("Task and event cards in the corner. The journal log keeps them") },
        { key = "speechBubbles", label = Text.ui("Speech bubbles"), tip = Text.ui("Boxed NPC speech above heads. Off: the game's plain text") },
        { key = "startCard", label = Text.ui("Difficulty card"), tip = Text.ui("The difficulty card shown when a new game starts") },
        { key = "uiCompanionRows", label = Text.ui("Companion entries"), tip = Text.ui("Companion rows in the right-click menu") },
    }
end

return Switch
