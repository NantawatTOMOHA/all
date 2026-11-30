require "ProjectALife/UI2/ALifeUI2Prefs"

ProjectALife = ProjectALife or {}

local Client = { metrics = { added = 0 } }
ProjectALife.GoreClient = Client

Client.row = { key = "goreLevel", label = "Gore level", values = { "ultra", "high", "normal", "off" },
    names = { ultra = "Ultra", high = "High", normal = "Normal", off = "Off" },
    tip = "How much blood an NPC loses when it dies. It can only lower what the server allows. Kept for you on this computer" }

function Client.install()
    local prefs = ProjectALife.UI2Prefs
    if type(prefs) ~= "table" or type(prefs.addRow) ~= "function" then return false end
    if prefs.addRow(Client.row) == true then Client.metrics.added = Client.metrics.added + 1 end
    return prefs.row(Client.row.key) ~= nil
end

Client.install()

return Client
