ProjectALife = ProjectALife or {}
require "ProjectALife/Talk/ALifeTalkIntents"

local Intents = ProjectALife.TalkIntents

local Rows = { metrics = { rows = 0 } }
ProjectALife.HomeLeaveRows = Rows

function Rows.show(view)
    return type(view) == "table" and view.homeLeave == true
end

Rows.row = { id = "HOME_LEAVE", text = "This is my place, you need to go", words = "get out of my house", topic = "Personal",
    show = Rows.show, tip = "Ask them to leave your home. No reputation cost, they walk out on their own." }

if Intents.addChoice(Rows.row, "FAREWELL") then Rows.metrics.rows = Rows.metrics.rows + 1 end

return Rows
