require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Admin/ALifeAdminActions"

ProjectALife = ProjectALife or {}

local Actions = ProjectALife.AdminActions
local Experiments = ProjectALife.Experiments

if Experiments.enabled("modloot_weapons") or Experiments.enabled("modloot_clothing") or Experiments.enabled("modloot_sets") then
    local section = { id = "modloot", title = "MODDED GEAR" }
    local found = false
    for index = 1, #Actions.TOOL_SECTIONS do
        if Actions.TOOL_SECTIONS[index].id == section.id then found = true end
    end
    if not found then Actions.TOOL_SECTIONS[#Actions.TOOL_SECTIONS + 1] = section end
    Actions.add("tools", "tools.modloot.dump", "Dump classified modded items", "Counts per mod: weapons, ammo, magazines, clothing, excluded with reasons",
        "safe", "server", { section = "modloot", command = "adminModLoot", args = { action = "dump" },
            keywords = "modded gear weapons clothing classify dump mods vfe guns" })
    Actions.add("tools", "tools.modloot.status", "Modded gear status", "Counters: classified, pickups, equips, set completions",
        "safe", "server", { section = "modloot", command = "adminModLoot", args = { action = "status" },
            keywords = "modded gear status counters pickups equips sets" })
    Actions.add("tools", "tools.modloot.rescan", "Rescan modded items", "Runs the classifier again in small slices",
        "caution", "server", { section = "modloot", command = "adminModLoot", args = { action = "rescan" },
            keywords = "modded gear rescan reclassify items",
            riskNote = "Rebuilds the item tables. Loot decisions fall back to the old rules until the scan ends, which takes a few seconds." })
end

return Actions
