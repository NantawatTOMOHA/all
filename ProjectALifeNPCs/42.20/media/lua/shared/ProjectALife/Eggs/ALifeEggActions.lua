require "ProjectALife/Admin/ALifeAdminActions"
require "ProjectALife/Eggs/ALifeEggIndex"
require "ProjectALife/Eggs/ALifeEggRegistry"

ProjectALife = ProjectALife or {}

local Actions = ProjectALife.AdminActions
local Registry = ProjectALife.EggRegistry

local extra = {
    section = "eggs",
    keywords = "easter egg meme joke spawn encounter",
    riskNote = "Spawns a harmless scripted encounter 25-70 tiles away. Never inside a base. Eggs seen are not recorded for admin spawns.",
}

local function row(key)
    local copy = { section = extra.section, keywords = extra.keywords, riskNote = extra.riskNote }
    for name, value in pairs(key) do copy[name] = value end
    return copy
end

Actions.add("world", "eggs.spawn.random", "Spawn random egg near me", "A random egg from the registry",
    "caution", "server", row({ command = "adminEggs", args = { action = "spawn" } }))

for _, id in ipairs(Registry.ids()) do
    local egg = Registry.get(id)
    Actions.add("world", "eggs.spawn." .. id, "Spawn egg: " .. id, egg.title .. " (" .. egg.rarity .. ")",
        "caution", "server", row({ command = "adminEggs", args = { action = "spawn", id = id } }))
end

Actions.add("world", "eggs.list", "List seen eggs", "Which eggs were seen in this world, to the log",
    "safe", "server", row({ command = "adminEggs", args = { action = "list" }, riskNote = "Reads the egg memory." }))
Actions.add("world", "eggs.remove", "Remove live egg", "Retire the egg that is standing now",
    "caution", "server", row({ command = "adminEggs", args = { action = "remove" } }))
Actions.add("world", "eggs.clear", "Clear egg memory", "Forget seen eggs and cooldowns",
    "caution", "server", row({ command = "adminEggs", args = { action = "clear" },
        confirm = "Forget every egg this world has seen? Once-per-world eggs can appear again." }))

return Actions
