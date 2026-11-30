require "ProjectALife/Admin/ALifeAdminActions"

ProjectALife = ProjectALife or {}

local Actions = ProjectALife.AdminActions

local function row(extra)
    local copy = { section = "radio", keywords = "ending day 365 extraction helicopter cutscene survived" }
    for name, value in pairs(extra) do copy[name] = value end
    return copy
end

local list = {
    { "ending_day365", "Ending: jump to day 365", "Starts the military broadcast as if day 365 was reached", "caution",
        "Single player and co-op only. The normal radio events stop until the ending is done or reset." },
    { "ending_jump", "Ending: jump to day 365 and start now", "Starts the broadcast and airs the message right now", "caution",
        "Single player and co-op only. Does not move the game clock. Normal radio events stop until the ending is done or reset." },
    { "ending_skip", "Ending: skip to cutscene", "Answers for you, moves you to the hospital, builds the pad, the heli lands and the boarding prompt shows", "caution",
        "No 3 day wait. Teleports you, edits roof floor tiles, spawns a helicopter. Climb in, then Yes, to run the cutscene." },
    { "ending_broadcast", "Ending: force the broadcast", "Airs the military message and the answer strip on the next tick", "caution",
        "Needs a powered radio with a mic to answer." },
    { "ending_answer", "Ending: answer the broadcast", "Skips the radio and sets the extraction 3 days ahead", "caution",
        "Puts a marker and a task on the Louisville hospital roof." },
    { "ending_goto", "Ending: go to the hospital", "Teleports you next to the Louisville hospital", "caution",
        "Moves your character." },
    { "ending_heli", "Ending: force the helicopter", "Builds the roof pad and lands the Black Hawk now, you stand next to the hospital", "caution",
        "Spawns a helicopter and edits floor tiles on the roof." },
    { "ending_cutscene", "Ending: run the cutscene", "Takes off from the roof and flies the burning route", "caution",
        "Locks your character for 163 seconds, spawns flames, zombies and corpses along the route." },
    { "ending_end", "Ending: show the end screen", "Black screen, the title and the stats", "safe", "Shows the screen only." },
    { "ending_reset", "Ending: reset", "Back to idle, removes the helicopter and unlocks the character", "caution", "Clears the ending state." },
    { "ending_qa", "Ending: counters", "Prints the EndingDirector counters", "safe", "Reads the ending director." },
    { "ending_card_1", "Ending: show ending 1 (monster)", "Shows the stats slides and the closing card of ending 1", "safe", "Shows the screen only, with sample numbers." },
    { "ending_card_2", "Ending: show ending 2 (leader)", "Shows the stats slides and the closing card of ending 2", "safe", "Shows the screen only, with sample numbers." },
    { "ending_card_3", "Ending: show ending 3 (ghost)", "Shows the stats slides and the closing card of ending 3", "safe", "Shows the screen only, with sample numbers." },
    { "ending_card_4", "Ending: show ending 4 (soldier)", "Shows the stats slides and the closing card of ending 4", "safe", "Shows the screen only, with sample numbers." },
    { "ending_card_preview", "Ending: preview chosen ending from current stats", "Picks the ending from your kills, reputation and deeds and shows its card", "safe", "Shows the screen only, nothing is saved." },
    { "ending_stats_monster", "Ending: test stats, monster", "Sets sample numbers that pick the monster ending for the next ending or preview", "caution", "Stored in the ending state until cleared or reset." },
    { "ending_stats_leader", "Ending: test stats, leader", "Sets sample numbers that pick the leader ending for the next ending or preview", "caution", "Stored in the ending state until cleared or reset." },
    { "ending_stats_ghost", "Ending: test stats, ghost", "Sets sample numbers that pick the ghost ending for the next ending or preview", "caution", "Stored in the ending state until cleared or reset." },
    { "ending_stats_soldier", "Ending: test stats, soldier", "Sets sample numbers that pick the soldier ending for the next ending or preview", "caution", "Stored in the ending state until cleared or reset." },
    { "ending_stats_clear", "Ending: clear test stats", "Removes the test numbers and the stored ending choice", "safe", "Clears the ending test numbers." },
}

for _, item in ipairs(list) do
    Actions.add("world", item[1], item[2], item[3], item[4], "server",
        row({ command = "adminRadio", args = { action = item[1] }, riskNote = item[5] }))
end

return Actions
