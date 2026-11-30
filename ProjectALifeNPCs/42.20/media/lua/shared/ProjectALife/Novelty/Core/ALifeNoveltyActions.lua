require "ProjectALife/Admin/ALifeAdminActions"
require "ProjectALife/Novelty/Core/ALifeNoveltyCore"

ProjectALife = ProjectALife or {}

local Actions = ProjectALife.AdminActions

local function row(feature, action, risk)
    return { section = "novelty", keywords = "novelty surprise experiment " .. feature, command = "adminNovelty",
        args = { feature = feature, action = action }, riskNote = risk }
end

local list = {
    { "notes", "force", "Drop a note near me", "A written note by your feet, sometimes with a stash nearby", "caution",
        "Adds a note item and maybe a satchel to the world. Clean removes them." },
    { "notes", "stash", "Drop a note with a stash", "A note and a stash satchel 14 to 45 tiles away", "caution",
        "Adds a note and a loaded satchel. Clean removes them." },
    { "rumors", "force", "Tell me a rumor", "Queues a rumor and has a friendly NPC nearby say it", "safe",
        "Needs a friendly NPC within 12 tiles in sight." },
    { "memorials", "force", "Place a memorial", "A dog tag and a candle two tiles away", "caution",
        "Adds two items. Clean removes them." },
    { "mood", "force", "Weather comment", "A friendly NPC nearby comments on the weather or the hour", "safe",
        "Needs a friendly NPC within 14 tiles." },
    { "lost", "force", "Lost and found request", "A friendly NPC loses something and it appears 30 to 70 tiles away", "caution",
        "Adds one item to the world. Clean removes it." },
    { "board", "force", "Place a notice board", "A board item 2 to 6 tiles away", "caution",
        "Adds one item. Clean removes it." },
    { "board", "read", "Read the board state", "Sends the notice board rows to you", "safe", "Reads raid, task and rumor state." },
}

for _, spec in ipairs(list) do
    Actions.add("world", "novelty." .. spec[1] .. "." .. spec[2], spec[3], spec[4], spec[5], "server", row(spec[1], spec[2], spec[6]))
end

Actions.add("world", "novelty.qa", "Novelty counters", "Prints the Novelty QA line", "safe", "server",
    { section = "novelty", keywords = "novelty qa counters", command = "adminNovelty", args = { action = "qa" } })
Actions.add("world", "novelty.clean", "Clean novelties", "Removes every note, stash, memorial, request and board item", "caution", "server",
    { section = "novelty", keywords = "novelty clean remove", command = "adminNovelty", args = { action = "clean" } })

return Actions
