require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/UI2/ALifeUI2Prefs"

ProjectALife = ProjectALife or {}

local Pref = { key = "heliMusic" }
ProjectALife.HeliMusicPref = Pref

function Pref.rowOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("helimusic_pref") == true
end

function Pref.off()
    if not Pref.rowOn() then return false end
    local prefs = ProjectALife.UI2Prefs
    if type(prefs) ~= "table" or type(prefs.get) ~= "function" then return false end
    return prefs.get(Pref.key) == "off"
end

function Pref.register()
    local prefs = ProjectALife.UI2Prefs
    if not Pref.rowOn() or type(prefs) ~= "table" or type(prefs.addRow) ~= "function" then return false end
    return prefs.addRow({ key = Pref.key, label = "Helicopter music", values = { "on", "off" },
        names = { on = "On", off = "Off" }, tip = "Off: helicopters never play music for you, only the rotor. Kept on this computer" }) == true
end

Pref.register()

return Pref
