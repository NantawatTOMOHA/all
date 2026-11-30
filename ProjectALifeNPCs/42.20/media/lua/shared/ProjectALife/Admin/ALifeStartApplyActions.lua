require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Admin/ALifeAdminActions"

ProjectALife = ProjectALife or {}

local Actions = ProjectALife.AdminActions

if ProjectALife.Experiments.enabled("startapply_admin") then
    local section = { id = "start", title = "START SETTINGS" }
    local found = false
    for index = 1, #Actions.TOOL_SECTIONS do
        if Actions.TOOL_SECTIONS[index].id == section.id then found = true end
    end
    if not found then Actions.TOOL_SECTIONS[#Actions.TOOL_SECTIONS + 1] = section end
    Actions.add("tools", "tools.startapply.reapply", "Re-apply start settings", "Rewrites the preset rows from the picked difficulty and population",
        "caution", "server", { section = "start", command = "adminStartApply", args = { action = "reapply" },
            keywords = "start settings difficulty population preset apply cards census hostile",
            riskNote = "Replaces the preset rows (NPC damage, raids, caps, outposts, census) with the picked tiers and refreshes the live caps. Squads already on the map stay. A save that kept custom sandbox values refuses." })
    Actions.add("tools", "tools.startapply.status", "Start settings status", "Prints what was applied when the game started",
        "safe", "server", { section = "start", command = "adminStartApply", args = { action = "status" },
            keywords = "start settings status applied difficulty population spawn" })
end

return Actions
