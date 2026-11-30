require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Admin/ALifeAdminActions"
require "ProjectALife/Experimental/ALifeAnimTest"

ProjectALife = ProjectALife or {}

local Actions = ProjectALife.AdminActions
local T = ProjectALife.AnimTest

function T.addSquadActions(spec, first)
    local risk = "Adds " .. tostring(#spec.members) .. " NPCs 4 tiles ahead of you. Undo last TEST spawn removes them"
    local base, client = "tools.animtest." .. spec.key, "animtest:" .. spec.key .. ":"
    if first then base, client = "tools.animtest", "animtest:" end
    Actions.add("tools", base .. ".spawn.guard", "Spawn " .. spec.button .. " (stand)",
        "Six NPCs that stand and idle next to you: holds, styles, fidgets, look around. " .. spec.about,
        "caution", "client", { section = "animtest", client = client .. "guard",
            keywords = "anim test squad animation spawn stand idle hold " .. spec.key, riskNote = risk })
    Actions.add("tools", base .. ".spawn.patrol", "Spawn " .. spec.button .. " (walk)",
        "The same six NPCs on a patrol, for the faction gaits and the tired and scared walks",
        "caution", "client", { section = "animtest", client = client .. "patrol",
            keywords = "anim test squad animation spawn walk patrol gait " .. spec.key, riskNote = risk })
    Actions.add("spawn", "spawn.preset." .. T.presetOf(spec), spec.name, "Loads the Spawn form with the " .. spec.name,
        "safe", "client", { client = "spawnPreset:" .. T.presetOf(spec), keywords = "anim test squad preset animation " .. spec.key })
end

function T.addActions()
    if T.actionsAdded or not T.active() or Actions == nil or type(Actions.add) ~= "function" then return false end
    T.actionsAdded = true
    local section = { id = "animtest", title = "ANIM TEST" }
    local found = false
    for index = 1, #Actions.TOOL_SECTIONS do
        if Actions.TOOL_SECTIONS[index].id == section.id then found = true end
    end
    if not found then Actions.TOOL_SECTIONS[#Actions.TOOL_SECTIONS + 1] = section end
    for index, spec in ipairs(T.data.specs) do T.addSquadActions(spec, index == 1) end
    Actions.add("tools", "tools.animtest.arena", "Spawn all four test factions around you",
        "Raiders 12 tiles north, Military south, Police east, Survivors west, standing. Press Make test squads hostile first to watch them fight",
        "caution", "client", { section = "animtest", client = "animtest:arena:guard",
            keywords = "anim test arena all four factions raider military police survivor fight",
            riskNote = "Adds 24 NPCs in four batches. Undo last TEST spawn removes one batch per press" })
    Actions.add("tools", "tools.animtest.war", "Make test squads hostile to each other",
        "Every Anim Test faction attacks the other Anim Test factions on sight. You stay neutral",
        "caution", "client", { section = "animtest", client = "animtestwar:versus",
            keywords = "anim test hostile war fight each other factions relations" })
    Actions.add("tools", "tools.animtest.warplayer", "Make test squads hostile to each other and to me",
        "Same as above, and every Anim Test faction attacks you too. New spawns come in Hostile",
        "caution", "client", { section = "animtest", client = "animtestwar:all",
            keywords = "anim test hostile player war fight relations" })
    Actions.add("tools", "tools.animtest.peace", "Make test squads neutral again",
        "Back to the default: the Anim Test factions are neutral to each other and to you",
        "safe", "client", { section = "animtest", client = "animtestwar:off",
            keywords = "anim test neutral peace relations reset" })
    Actions.add("tools", "tools.animtest.undo", "Undo last TEST spawn", "Removes the last batch you spawned from this console",
        "caution", "client", { section = "animtest", client = "spawnUndoLast", keywords = "anim test undo despawn remove last" })
    return true
end

T.addActions()

return Actions
