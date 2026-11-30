require "ProjectALife/Admin/ALifeAdminActions"
require "ProjectALife/Radio/ALifeRadioIndex"

ProjectALife = ProjectALife or {}

local Actions = ProjectALife.AdminActions
local Events = ProjectALife.RadioEvents

local function row(extra)
    local copy = { section = "radio", keywords = "radio event call ham walkie scripted scene" }
    for name, value in pairs(extra) do copy[name] = value end
    return copy
end

Actions.add("world", "radio.spawn.random", "Start a radio event", "A random radio event now, it starts even without a radio and the reply says why it did or did not reach you",
    "caution", "server", row({ command = "adminRadio", args = { action = "spawn" },
        riskNote = "Airs a call on the Field Band and puts a scripted scene 70-320 tiles away. Cleaned up when it ends." }))

for _, id in ipairs(Events.ids()) do
    local def = Events.get(id)
    Actions.add("world", "radio.spawn." .. id, "Radio event: " .. id, def.title, "caution", "server",
        row({ command = "adminRadio", args = { action = "spawn", id = id }, riskNote = "Same as a random radio event, this one forced." }))
end

Actions.add("world", "radio.list", "List live radio events", "Live events, phases and leftovers, to the log",
    "safe", "server", row({ command = "adminRadio", args = { action = "list" }, riskNote = "Reads the radio director." }))
Actions.add("world", "radio.clean", "Force clean radio events", "Removes every live radio event, its people, props and markers",
    "caution", "server", row({ command = "adminRadio", args = { action = "clean" } }))
Actions.add("world", "radio.status", "Radio status: next call and why", "Next call time, last roll result and what your radio hears, to the console and the log",
    "safe", "server", row({ command = "adminRadio", args = { action = "status" }, riskNote = "Reads the radio director." }))
Actions.add("world", "radio.chatter", "Radio chatter now", "Airs one ambient snippet on the Field Band now",
    "safe", "server", row({ command = "adminRadio", args = { action = "chatter" }, riskNote = "Airs a few lines on the Field Band." }))
Actions.add("world", "radio.qa", "Radio director counters", "Prints the RadioDirector QA line",
    "safe", "server", row({ command = "adminRadio", args = { action = "qa" }, riskNote = "Reads the radio director." }))

return Actions
