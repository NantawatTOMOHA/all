require "ProjectALife/Talk/ALifeTalkIntents"
require "ProjectALife/Missions/ALifeMissionDefs"

ProjectALife = ProjectALife or {}

local Rows = { added = 0 }
ProjectALife.MissionRows = Rows

function Rows.visible(row, view)
    local client = ProjectALife.UI2Missions
    if client == nil or type(client.rowVisible) ~= "function" then return false end
    return client.rowVisible(row, view) == true
end

function Rows.install()
    local Intents, Defs = ProjectALife.TalkIntents, ProjectALife.MissionDefs
    if Intents == nil or type(Intents.addChoice) ~= "function" or Defs == nil then return 0 end
    local count = 0
    for _, row in ipairs(Defs.rows) do
        local def = row
        local ok = Intents.addChoice({
            id = def.id, text = def.text, words = string.lower(def.text), topic = "Job",
            ui2 = { scene = def.scene, chips = def.chips, hold = def.hold == true, tip = def.tip, bluff = def.bluff == true },
            show = function(view) return Rows.visible(def, view) end,
        })
        if ok then count = count + 1 end
    end
    Rows.added = count
    return count
end

Rows.install()

return Rows
