require "ProjectALife/Admin/ALifeAdminConsole"
require "ProjectALife/Admin/ALifeAdminUI"
require "ProjectALife/Driving/ALifeCarsTool"
require "ProjectALife/Driving/ALifeDrivingProbe"

ProjectALife = ProjectALife or {}

local Tab = { refreshMs = 500, reasonText = {
    no_car = "No NPC car with a crew is near you. Spawn one first.",
    busy = "The car is busy. Wait for it, or press Stop and idle.",
    crew_out = "The crew is already outside the car.",
    no_road = "No road was found around the car.",
    not_armed = "Press Drive to clicked spot first.",
    not_loaded = "The car is not loaded.",
} }
ProjectALife.AdminCarsTab = Tab

function Tab.why(reason)
    local own = Tab.reasonText[reason]
    if own ~= nil then return own end
    return ProjectALife.CarsTool.reason(reason)
end

function Tab.addRow(panel, name, label, rows, selected, onChange)
    local UI = ProjectALife.AdminUI
    local combo = UI.combo(panel, 0, 0, 100, UI.metrics().buttonH, panel, onChange)
    UI.fillCombo(combo, rows, selected)
    panel.combos[name] = combo
    panel.rowLabels[name] = UI.addLabel(panel, label, 0, 0, UI.colors.muted)
    return combo
end

function Tab.build(panel, window)
    local UI = ProjectALife.AdminUI
    local actions = ProjectALife.AdminActions
    local tool = ProjectALife.CarsTool
    panel.playerNum, panel.window = window.playerNum, window
    panel.layout, panel.onReply, panel.autoRefresh = Tab.layout, Tab.onReply, Tab.autoRefresh
    UI.scrollInit(panel)
    panel.prerender = Tab.prerender
    panel.combos, panel.rowLabels, panel.sections = {}, {}, {}
    local state = tool.state(window.playerNum)
    panel.heads = {
        spawn = UI.addLabel(panel, "NEW CAR", 0, 0, UI.colors.accent),
        status = UI.addLabel(panel, "STATUS", 0, 0, UI.colors.accent),
    }
    panel.heads.spawn.heading, panel.heads.status.heading = true, true
    local types = {}
    for _, row in ipairs(tool.types) do types[#types + 1] = { row.label, row.id } end
    Tab.addRow(panel, "type", "Car type", types, state.type, Tab.onType)
    local crews = {}
    for _, count in ipairs(tool.crews) do crews[#crews + 1] = { tostring(count) .. (count == 1 and " NPC" or " NPCs"), count } end
    Tab.addRow(panel, "count", "Crew size", crews, state.count, Tab.onCount)
    local pools = {}
    for _, pool in ipairs(ProjectALife.SpawnPlan.POOLS) do pools[#pools + 1] = { pool.label, pool.id } end
    Tab.addRow(panel, "pool", "Faction", pools, state.pool, Tab.onPool)
    panel.friendly = UI.tick(panel, 0, 0, 200, UI.metrics().buttonH - 6, "Crew is friendly to me", state.friendly == true,
        panel, Tab.onFriendly)
    panel.friendly.tooltipText = "Friendly crews never shoot you. Untick to use the faction's own attitude."
    for _, section in ipairs(actions.CAR_SECTIONS) do
        local specs = {}
        for _, spec in ipairs(actions.forTab("cars")) do
            if spec.section == section.id then specs[#specs + 1] = spec end
        end
        panel.sections[section.id] = { specs = specs, grid = UI.actionGrid(window, panel, specs, Tab.columnsOf[section.id] or 2) }
        if section.id == "send" or section.id == "switches" then
            panel.sections[section.id].label = UI.addLabel(panel, section.title, 0, 0, UI.colors.accent)
            panel.sections[section.id].label.heading = true
        end
    end
    panel.advanced = UI.button(panel, 0, 0, 100, UI.metrics().buttonH, "Advanced", panel, Tab.onAdvanced)
    UI.tooltip(panel.advanced, "Open the driving map, crew attachments, tuning, route presets, logs and performance recorder.")
    panel.report = UI.Report:new(0, 0, 100, 100)
    panel.report:initialise()
    panel:addChild(panel.report)
    Tab.fill(panel)
end

Tab.columnsOf = { spawn = 1, send = 2, status = 1, switches = 2 }

function Tab.onType(panel, combo)
    ProjectALife.CarsTool.setType(panel.playerNum, ProjectALife.AdminUI.comboData(combo))
end

function Tab.onCount(panel, combo)
    ProjectALife.CarsTool.setCount(panel.playerNum, ProjectALife.AdminUI.comboData(combo))
end

function Tab.onPool(panel, combo)
    ProjectALife.CarsTool.setPool(panel.playerNum, ProjectALife.AdminUI.comboData(combo))
end

function Tab.onFriendly(panel, index, selected)
    ProjectALife.CarsTool.state(panel.playerNum).friendly = selected == true
end

function Tab.advancedAllowed(playerNum)
    local console, probe = ProjectALife.AdminConsole, ProjectALife.DrivingProbe
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum or 0) or nil
    return console.allowed(playerNum) and console.access(playerNum).ok
        and probe.enabled() and probe.admin(player)
end

function Tab.onAdvanced(panel)
    if not Tab.advancedAllowed(panel.playerNum) then
        ProjectALife.AdminConsole.log(panel.playerNum, "Advanced driving requires admin access, Diagnostics and driving enabled.", "error")
        return
    end
    require "ProjectALife/Driving/ALifeDrivingPanel"
    return ProjectALife.DrivingPanel.show(panel.playerNum)
end

function Tab.onShow(panel, window)
    Tab.fill(panel)
end

function Tab.autoRefresh(panel)
    Tab.fill(panel)
end

function Tab.onReply(panel, command, arguments)
    if command == "adminCarsResult" then Tab.fill(panel) end
end

function Tab.prerender(panel)
    ProjectALife.AdminUI.scrollPrerender(panel)
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    if now - (panel.filledAt or 0) >= Tab.refreshMs then Tab.fill(panel) end
end

function Tab.rows(playerNum)
    local UI = ProjectALife.AdminUI
    local tool = ProjectALife.CarsTool
    local player = tool.player(playerNum)
    local lines = {}
    local source = tool.lines(playerNum, player, nil)
    for _, row in ipairs(source) do lines[#lines + 1] = UI.line(row.text, row.tone) end
    if tool.armed(playerNum) then
        lines[#lines + 1] = UI.line("Pick armed: right-click a square and choose Send the car here.", "warn")
    end
    return lines
end

function Tab.fill(panel)
    panel.filledAt = type(getTimestampMs) == "function" and getTimestampMs() or 0
    panel.report:setLines(Tab.rows(panel.playerNum))
    panel.advanced:setEnable(Tab.advancedAllowed(panel.playerNum))
end

function Tab.reportText(panel)
    return panel.report:text()
end

function Tab.layout(panel, width, height)
    local UI = ProjectALife.AdminUI
    local needed = Tab.arrange(panel, width, height)
    width = UI.scrollApply(panel, width, height, needed)
    Tab.arrange(panel, width, height)
end

function Tab.arrange(panel, width, height)
    local UI = ProjectALife.AdminUI
    local metrics = UI.metrics()
    local gap = 14
    local leftW = math.floor((width - gap) * 0.52)
    local rightX = leftW + gap
    local rightW = width - rightX
    local rowH = metrics.buttonH + 4
    local y = 0
    panel.heads.spawn.x, panel.heads.spawn.y = 4, 2
    y = metrics.fontH + 6
    local labelW = 0
    for _, label in pairs(panel.rowLabels) do labelW = math.max(labelW, UI.measure(label.text)) end
    labelW = labelW + 12
    for _, name in ipairs({ "type", "count", "pool" }) do
        local label, combo = panel.rowLabels[name], panel.combos[name]
        label.x, label.y = 4, y + 4
        UI.setBounds(combo, labelW, y, math.max(60, leftW - labelW), metrics.buttonH)
        y = y + rowH
    end
    UI.setBounds(panel.friendly, 4, y + 2, math.max(60, leftW - 8), metrics.buttonH - 6)
    y = y + rowH
    y = y + UI.placeGrid(panel.sections.spawn.grid, 0, y, leftW) + 10
    for _, id in ipairs({ "send", "switches" }) do
        local section = panel.sections[id]
        section.label.x, section.label.y = 4, y + 2
        y = y + metrics.fontH + 6
        y = y + UI.placeGrid(section.grid, 0, y, leftW) + 10
    end
    local leftNeeded = y
    panel.heads.status.x, panel.heads.status.y = rightX + 4, 2
    local reportH = metrics.rowH * 9
    UI.setBounds(panel.report, rightX, metrics.fontH + 6, rightW, reportH)
    local ry = metrics.fontH + 6 + reportH + 8
    ry = ry + UI.placeGrid(panel.sections.status.grid, rightX, ry, rightW) + 10
    UI.setBounds(panel.advanced, rightX, ry, rightW, metrics.buttonH)
    ry = ry + metrics.buttonH + 10
    return math.max(leftNeeded, ry)
end

function Tab.register()
    local tab = ProjectALife.AdminActions.tab("cars")
    ProjectALife.AdminConsole.addTab({ id = "cars", title = tab.title, order = tab.order, tip = tab.tip, builtin = true,
        build = Tab.build, onShow = Tab.onShow })
    ProjectALife.AdminConsole.onReply("adminCarsResult", Tab.result)
end

function Tab.refresh(playerNum)
    local window = ProjectALife.AdminConsole.current(playerNum)
    local panel = window ~= nil and window.tabPanels ~= nil and window.tabPanels.cars or nil
    if panel ~= nil then Tab.fill(panel) end
end

function Tab.result(arguments)
    local tool = ProjectALife.CarsTool
    local console = ProjectALife.AdminConsole
    local playerNum = 0
    if type(arguments) ~= "table" then return end
    if arguments.action == "driveAway" then
        local ok, why = tool.awayResult(arguments)
        if ok then console.log(playerNum, "Car " .. tostring(arguments.vehicleId) .. " is driving away.")
        else console.log(playerNum, "Drive away: " .. Tab.why(why), "error") end
    elseif arguments.action == "option" and arguments.ok ~= true then
        console.log(playerNum, "The server refused the option: " .. tostring(arguments.reason), "error")
    end
    Tab.refresh(playerNum)
end

Tab.register()

return Tab
