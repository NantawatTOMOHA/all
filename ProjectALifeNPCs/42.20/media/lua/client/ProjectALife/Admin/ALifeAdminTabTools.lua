require "ProjectALife/Admin/ALifeAdminConsole"
require "ProjectALife/Admin/ALifeAdminUI"

ProjectALife = ProjectALife or {}

local Tab = {}
ProjectALife.AdminToolsTab = Tab

Tab.layoutOf = {
    ambient = { column = 1, columns = 2 }, building = { column = 1, columns = 2 }, safehouse = { column = 1, columns = 2 },
    funnel = { column = 2, columns = 3 }, logging = { column = 2, columns = 2 },
}

function Tab.build(panel, window)
    local UI = ProjectALife.AdminUI
    local actions = ProjectALife.AdminActions
    panel.playerNum, panel.window = window.playerNum, window
    panel.layout = Tab.layout
    UI.scrollInit(panel)
    panel.sections = {}
    for _, section in ipairs(actions.TOOL_SECTIONS) do
        local specs = {}
        for _, spec in ipairs(actions.forTab("tools")) do
            if spec.section == section.id then specs[#specs + 1] = spec end
        end
        if #specs > 0 then
            local place = Tab.layoutOf[section.id] or { column = 1, columns = 2 }
            local label = UI.addLabel(panel, section.title, 0, 0, UI.colors.accent)
            label.heading = true
            panel.sections[#panel.sections + 1] = { label = label, column = place.column,
                grid = UI.actionGrid(window, panel, specs, place.columns) }
        end
    end
end

function Tab.layout(panel, width, height)
    local UI = ProjectALife.AdminUI
    local metrics = UI.metrics()
    local gap = 14
    local needed = { 0, 0 }
    for _, section in ipairs(panel.sections) do
        local rows = math.ceil(#section.grid.entries / math.max(1, section.grid.columns))
        needed[section.column] = needed[section.column] + metrics.fontH + 6 + rows * (metrics.buttonH + 4) + 10
    end
    width = UI.scrollApply(panel, width, height, math.max(needed[1], needed[2]))
    local columnW = math.floor((width - gap) / 2)
    local y = { 0, 0 }
    for _, section in ipairs(panel.sections) do
        local column = section.column
        local x = (column - 1) * (columnW + gap)
        section.label.x, section.label.y, section.label.width = x + 4, y[column] + 2, columnW - 8
        y[column] = y[column] + metrics.fontH + 6
        y[column] = y[column] + UI.placeGrid(section.grid, x, y[column], columnW) + 10
    end
end

function Tab.register()
    local tab = ProjectALife.AdminActions.tab("tools")
    ProjectALife.AdminConsole.addTab({ id = "tools", title = tab.title, order = tab.order, tip = tab.tip, builtin = true,
        build = Tab.build })
end

Tab.register()

return Tab
