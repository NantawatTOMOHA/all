require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2Theme"

ProjectALife = ProjectALife or {}

local Pref = { key = "uiColours" }
ProjectALife.ColourPref = Pref

function Pref.rowOn()
    local theme = ProjectALife.UI2Theme
    return theme ~= nil and type(theme.rowOn) == "function" and theme.rowOn("ui_plain_theme") == true
end

function Pref.apply()
    local theme = ProjectALife.UI2Theme
    if theme == nil or type(theme.apply) ~= "function" or theme.id == nil or theme.id == "" then return false end
    return theme.apply(theme.id)
end

function Pref.press()
    local prefs = ProjectALife.UI2Prefs
    prefs.load()
    prefs.values[Pref.key] = prefs.values[Pref.key] == "blue" and "neutral" or "blue"
    prefs.save()
    Pref.apply()
end

function Pref.register()
    local prefs = ProjectALife.UI2Prefs
    if type(prefs) ~= "table" or type(prefs.addRow) ~= "function" then return false end
    local added = prefs.addRow({ key = Pref.key, label = "UI colours", values = { "neutral", "blue" },
        names = { neutral = "Neutral", blue = "Blue" }, visible = Pref.rowOn, press = Pref.press,
        tip = "Neutral: grey windows like the talk window. Blue: the older cyan look. Kept on this computer" })
    pcall(Pref.apply)
    return added == true
end

Pref.register()

return Pref
