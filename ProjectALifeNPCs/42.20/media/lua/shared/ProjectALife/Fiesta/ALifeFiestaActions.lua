require "ProjectALife/Admin/ALifeAdminActions"

ProjectALife = ProjectALife or {}

local Actions = ProjectALife.AdminActions

local function row(extra)
    local copy = { section = "radio", keywords = "fiesta battle scene louisville helicopters crash fire gunfire extraction" }
    for name, value in pairs(extra) do copy[name] = value end
    return copy
end

local list = {
    { "fiesta_now", "Fiesta: start now", "Arms the battle scene, places it as the squares load and starts the helicopter show in 15 seconds", "caution",
        "Single player and co-op only. Spawns hostile squads and structures, three helicopters fly past, one crashes, buildings catch fire." },
    { "fiesta_seq", "Fiesta: helicopter show only", "Runs the flypass, the crash, the explosions and the fires again, nothing is spawned", "caution",
        "Spawns helicopters, starts fires and plays loud sounds near the scene." },
    { "fiesta_goto", "Fiesta: go to the plaza", "Teleports you about 60 tiles from the scene, inside the show range", "caution", "Moves your character." },
    { "fiesta_reset", "Fiesta: reset", "Removes the scene squads, the structures and the helicopters and forgets the state", "caution", "Removes actors and props." },
    { "fiesta_qa", "Fiesta: counters", "Prints the fiesta counters", "safe", "Reads the fiesta director." },
}

for _, item in ipairs(list) do
    Actions.add("world", item[1], item[2], item[3], item[4], "server",
        row({ command = "adminRadio", args = { action = item[1] }, riskNote = item[5] }))
end

return Actions
