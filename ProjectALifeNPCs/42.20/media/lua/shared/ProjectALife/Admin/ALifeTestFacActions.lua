require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Admin/ALifeAdminActions"
require "ProjectALife/Experimental/ALifeTestFac"

ProjectALife = ProjectALife or {}

local Actions = ProjectALife.AdminActions
local Fac = ProjectALife.TestFac

if Fac.active() then
    local section = { id = "testfac", title = "TEST FACTIONS" }
    local found = false
    for index = 1, #Actions.TOOL_SECTIONS do
        if Actions.TOOL_SECTIONS[index].id == section.id then found = true end
    end
    if not found then Actions.TOOL_SECTIONS[#Actions.TOOL_SECTIONS + 1] = section end
    for _, place in ipairs(Fac.data.places) do
        Actions.add("tools", "tools.testfac.place." .. place.id, place.label,
            "Where the TEST buttons below put the squad. The clicked spot is the one set with the right-click spawn target; without one it falls back to 15 ahead.",
            "safe", "client", { section = "testfac", client = "testfacPlace:" .. place.id,
                keywords = "test faction squad place distance cursor target ahead me" })
    end
    for _, spec in ipairs(Fac.data.specs) do
        Actions.add("tools", "tools.testfac.spawn." .. spec.key, "Spawn " .. spec.name, spec.about,
            "caution", "client", { section = "testfac", client = "testfac:" .. spec.key,
                keywords = "test faction squad spawn combat lean cover " .. spec.key,
                riskNote = "Adds " .. tostring(#spec.members) .. " NPCs at the chosen place. Use Undo last TEST spawn to remove them." })
        Actions.add("spawn", "spawn.preset.testfac_" .. spec.key, spec.name, "Loads the Spawn form with this test squad",
            "safe", "client", { client = "spawnPreset:" .. Fac.presetId(spec.key),
                keywords = "test faction squad preset " .. spec.key })
    end
    Actions.add("tools", "tools.testfac.undo", "Undo last TEST spawn", "Removes the last batch you spawned from this console",
        "caution", "client", { section = "testfac", client = "spawnUndoLast", keywords = "test faction undo despawn remove last" })
    Actions.add("tools", "tools.testfac.undoAll", "Undo all my spawns", "Removes every NPC you spawned from this console",
        "danger", "client", { section = "testfac", client = "spawnUndoAll", keywords = "test faction undo despawn remove all",
            confirm = "Remove every NPC and object you spawned from this console?" })
end

return Actions
