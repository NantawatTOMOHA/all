require "ProjectALife/Admin/ALifeAdminActions"

ProjectALife = ProjectALife or {}

local Actions = ProjectALife.AdminActions

local function row(extra)
    local copy = { section = "radio", keywords = "tower war endgame helipad raiders skyscraper louisville oris" }
    for name, value in pairs(extra) do copy[name] = value end
    return copy
end

local list = {
    { "towerwar_force", "Tower war: force", "Arms the set piece at any time, it starts when you are near the tower", "caution",
        "Single player and co-op only. Removes zombies and A-Life NPCs near the Louisville tower, then spawns hostile squads." },
    { "towerwar_goto", "Tower war: go to the tower", "Teleports you to the plaza in front of the tower", "caution", "Moves your character." },
    { "towerwar_street", "Tower war: spawn the street squads", "Spawns every street squad at once", "caution", "Spawns up to 7 hostile squads." },
    { "towerwar_next", "Tower war: spawn the next floor", "Spawns the lowest floor that has no squads yet", "caution", "Spawns hostile squads inside the tower." },
    { "towerwar_build", "Tower war: build this floor", "Builds the stairs and barricades of the floor you stand on", "caution",
        "Removes floor tiles above new stairs and adds stairs, planks and sandbags, a few steps per tick." },
    { "towerwar_clear", "Tower war: clear all", "Removes every tower war NPC and the zombies around the tower", "caution", "Removes actors." },
    { "towerwar_stop", "Tower war: stop", "Stops spawning and clearing", "safe", "Sets the stop flag." },
    { "towerwar_reset", "Tower war: reset", "Back to idle, forgets what was spawned and built", "caution", "Clears the tower war state." },
    { "towerwar_qa", "Tower war: counters", "Prints the tower war counters", "safe", "Reads the tower war director." },
}

for _, item in ipairs(list) do
    Actions.add("world", item[1], item[2], item[3], item[4], "server",
        row({ command = "adminRadio", args = { action = item[1] }, riskNote = item[5] }))
end

return Actions
