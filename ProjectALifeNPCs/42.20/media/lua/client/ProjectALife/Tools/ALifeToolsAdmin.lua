require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Admin/ALifeAdminActions"
require "ProjectALife/Admin/ALifeAdminClientActions"
require "ProjectALife/Tools/ALifeToolsMenu"

ProjectALife = ProjectALife or {}

if ProjectALife.ToolsAdmin ~= nil then return ProjectALife.ToolsAdmin end

local Admin = { section = { id = "mapping", title = "MARKS AND BUILDER" }, ids = {} }
ProjectALife.ToolsAdmin = Admin

function Admin.sectionAdded()
    local sections = ProjectALife.AdminActions.TOOL_SECTIONS
    for index = 1, #sections do
        if sections[index].id == Admin.section.id then return true end
    end
    return false
end

function Admin.register()
    local Actions, Handlers = ProjectALife.AdminActions, ProjectALife.AdminClientActions.handlers
    local experiments = ProjectALife.Experiments
    local rows = {}
    if experiments.enabled("tools_marks") then
        rows[#rows + 1] = { "tools.marks.open", "Marks list", "Open the numbered marks", "safe", "toolsMarksOpen",
            "marks coordinates list point area note copy export" }
        rows[#rows + 1] = { "tools.marks.here", "Mark my square", "Add a point where you stand", "safe", "toolsMarksHere",
            "marks coordinates point here square" }
    end
    if experiments.enabled("tools_builder") then
        rows[#rows + 1] = { "tools.builder.open", "Builder window", "Capture an area into a blueprint file", "safe", "toolsBuilderOpen",
            "builder blueprint capture area bp" }
        if experiments.enabled("tools_stamp") then
            rows[#rows + 1] = { "tools.stamp.open", "Stamp window", "Place a saved blueprint in the world", "caution", "toolsStampOpen",
                "builder blueprint stamp place paste bp", "Places blocks in the live world a few per tick. Undo last stamp in the window takes them back" }
        end
    end
    if #rows == 0 then return 0 end
    if not Admin.sectionAdded() then Actions.TOOL_SECTIONS[#Actions.TOOL_SECTIONS + 1] = Admin.section end
    for index = 1, #rows do
        local row = rows[index]
        Actions.add("tools", row[1], row[2], row[3], row[4], "client",
            { client = row[5], section = Admin.section.id, keywords = row[6], riskNote = row[7] })
        Admin.ids[#Admin.ids + 1] = row[1]
    end
    Handlers.toolsMarksOpen = function(playerNum)
        return ProjectALife.MarksWindow.open(playerNum) ~= nil
    end
    Handlers.toolsMarksHere = function(playerNum)
        local player = getSpecificPlayer(playerNum or 0)
        local square = player ~= nil and player:getCurrentSquare() or nil
        return ProjectALife.ToolsMenu.markPoint(playerNum, square) ~= nil
    end
    Handlers.toolsBuilderOpen = function(playerNum)
        return ProjectALife.ToolsMenu.openBuilder(playerNum, nil) ~= nil
    end
    Handlers.toolsStampOpen = function(playerNum)
        return ProjectALife.ToolsMenu.stampHere(playerNum, nil) ~= nil
    end
    return #rows
end

Admin.register()

return Admin
