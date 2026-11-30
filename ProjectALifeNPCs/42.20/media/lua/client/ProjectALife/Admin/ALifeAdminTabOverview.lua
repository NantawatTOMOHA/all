require "ProjectALife/Admin/ALifeAdminConsole"
require "ProjectALife/Admin/ALifeAdminUI"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Admin/ALifeSpawnDoctor"

ProjectALife = ProjectALife or {}

local Tab = {}
ProjectALife.AdminOverviewTab = Tab

Tab.common = { "spawn.undoLast", "world.raid", "world.support", "pop.map",
    "pop.doctor", "diag.blackbox", "world.silence", "pop.remove40" }
Tab.sections = "population,world"
Tab.perfSections = "population,world,perf2"

function Tab.perfOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("diag2_admin") == true and ProjectALife.Diag2 ~= nil
end

function Tab.wantSections()
    if Tab.perfOn() then return Tab.perfSections end
    return Tab.sections
end

function Tab.build(panel, window)
    local UI = ProjectALife.AdminUI
    local actions = ProjectALife.AdminActions
    local metrics = UI.metrics()
    panel.playerNum, panel.window = window.playerNum, window
    panel.layout, panel.onReply, panel.autoRefresh = Tab.layout, Tab.onReply, Tab.autoRefresh
    UI.scrollInit(panel)
    panel.cards = {}
    for _, id in ipairs({ "npcs", "world", "you", "mine" }) do
        local card = UI.panel(panel, 0, 0, 100, 100, true)
        card.prerender = Tab.drawCard
        card.title, card.value, card.lines = "", "-", {}
        panel.cards[id] = card
    end
    local perfCard = UI.panel(panel, 0, 0, 100, 100, true)
    perfCard.prerender = Tab.drawCard
    perfCard.title, perfCard.value, perfCard.lines = "PERFORMANCE", "-", {}
    panel.perfCard = perfCard
    panel.quick = UI.button(panel, 0, 0, 100, metrics.buttonH * 2, "QUICK SPAWN", window, UI.onAction, true)
    panel.quick.actionId = "overview.quickSpawn"
    panel.quick.tooltip = actions.tooltip(actions.get("overview.quickSpawn"), ProjectALife.AdminConsole.context(window.playerNum))
    local specs = {}
    for _, id in ipairs(Tab.common) do
        local spec = actions.get(id)
        if spec ~= nil then specs[#specs + 1] = spec end
    end
    panel.grid = UI.actionGrid(window, panel, specs, 4)
    panel.history = UI.List:new(0, 0, 100, 100, { target = panel, onPick = Tab.onHistory, drawRow = Tab.drawHistory,
        empty = "No spawns yet" })
    panel.history:initialise()
    panel:addChild(panel.history)
    panel.undoSel = UI.button(panel, 0, 0, 100, metrics.buttonH, "Undo", panel, Tab.onUndoSelected, false)
    panel.undoSel.tooltip = ProjectALife.Text.ui("Remove the selected batch")
    UI.addLabel(panel, "QUICK ACTIONS", 0, 0, UI.colors.accent).heading = true
    UI.addLabel(panel, "RECENT SPAWNS", 0, 0, UI.colors.accent).heading = true
    Tab.fill(panel)
end

function Tab.onHistory(panel, row)
    ProjectALife.AdminConsole.player(panel.playerNum).historySelected = row.requestId
end

function Tab.onUndoSelected(panel)
    local console = ProjectALife.AdminConsole
    local state = console.player(panel.playerNum)
    local entry = state.historySelected ~= nil and state.history.byRequest[state.historySelected] or nil
    if entry == nil then
        console.log(panel.playerNum, "Pick a spawn first", "warning")
        return
    end
    console.undo(panel.playerNum, entry)
end

function Tab.onShow(panel, window)
    local console = ProjectALife.AdminConsole
    console.requestSnapshot(window.playerNum, Tab.wantSections(), true)
    console.send(window.playerNum, "adminRepView", {})
    console.requestFactions(window.playerNum, false)
    Tab.fill(panel)
end

function Tab.autoRefresh(panel)
    local console = ProjectALife.AdminConsole
    console.requestSnapshot(panel.playerNum, Tab.wantSections(), false)
    Tab.fill(panel)
end

function Tab.onReply(panel, command, arguments)
    if command == "adminSnapshotResult" or command == "adminRepViewResult" or command == "adminSpawnResult"
            or command == "adminSpawnBatchResult" or command == "adminSpawnUndoResult" then
        Tab.fill(panel)
    end
end

function Tab.drawCard(card)
    local UI = ProjectALife.AdminUI
    local colors = UI.colors
    local metrics = UI.metrics()
    ISPanel.prerender(card)
    local tone = colors[card.tone or "accent"] or colors.accent
    local Ch = ProjectALife.UI2Chrome
    Ch.cutBR(card, 0, 0, card.width, card.height, 8, ProjectALife.UI2Theme.skin("tools").optPlate, 0.9)
    Ch.frameBR(card, 0, 0, card.width, card.height, 8, colors.border, 1)
    card:drawRect(0, 0, 3, card.height - 8, 1, tone.r, tone.g, tone.b)
    card:drawRect(3, 0, math.min(40, card.width - 3), 1, 1, tone.r, tone.g, tone.b)
    Ch.boldText(card, card.title, 12, 8, colors.muted, 1, ProjectALife.TalkUi.font(UIFont.Small))
    card:drawText(UI.fit(card.value, card.width - 20), 12, 10 + metrics.fontH, colors.text.r, colors.text.g, colors.text.b, 1, ProjectALife.TalkUi.font(UIFont.Medium))
    local y = 14 + metrics.fontH + getTextManager():getFontHeight(ProjectALife.TalkUi.font(UIFont.Medium))
    for _, line in ipairs(card.lines) do
        if y + metrics.fontH > card.height - 4 then break end
        local color = colors[line.color or "muted"] or colors.muted
        card:drawText(UI.fit(line.text, card.width - 20), 12, y, color.r, color.g, color.b, 1, ProjectALife.TalkUi.font(UIFont.Small))
        y = y + metrics.fontH + 2
    end
end

function Tab.addDoctor(card, life, states, playerNum)
    local doctor = ProjectALife.SpawnDoctor
    if doctor == nil or (life.active or 0) > 0 then return end
    local facts = doctor.collect()
    local store = ProjectALife.StatusStore
    if facts.status == nil and store ~= nil and type(getSpecificPlayer) == "function" and type(getTimestampMs) == "function" then
        local now = getTimestampMs()
        if now - (Tab.askedAt or -1e9) > 10000 then
            Tab.askedAt = now
            store.request(getSpecificPlayer(playerNum or 0))
        end
    end
    local dormant = tonumber(states.dormant) or 0
    facts.status = facts.status or { active = 0, dormant = dormant, total = dormant }
    local findings = doctor.diagnose(facts)
    local text = doctor.summary(findings)
    if text == nil then return end
    card.tone = doctor.blockers(findings) > 0 and "bad" or "warn"
    card.lines[2] = { text = text, color = card.tone }
end

function Tab.cardData(playerNum)
    local console = ProjectALife.AdminConsole
    local snapshot = console.snapshot or {}
    local cards = {}
    local population = snapshot.population
    if population ~= nil then
        local life = population.lifecycle or {}
        local states = population.byState or {}
        cards.npcs = { title = "NPCS", value = tostring(life.active or 0) .. " active", tone = "good", lines = {
            { text = tostring(population.squads or 0) .. " squads, " .. tostring(states.dormant or 0) .. " dormant" },
            { text = tostring(population.shells or 0) .. " loaded, " .. tostring(life.dead or 0) .. " dead" } } }
        Tab.addDoctor(cards.npcs, life, states, playerNum)
    else
        cards.npcs = { title = "NPCS", value = "-", lines = { { text = "Waiting" } } }
    end
    local world = snapshot.world
    if world ~= nil then
        local raid = world.raid or {}
        local funnel = console.funnel or world.funnel or {}
        cards.world = { title = "WORLD", value = "Day " .. tostring(world.day or "?") .. "   " .. tostring(world.hour or "?") .. ":00",
            tone = raid.active and "bad" or "accent", lines = {
                raid.active and { text = "RAID wave " .. tostring(raid.wave) .. "/" .. tostring(raid.wavesTotal), color = "bad" }
                    or { text = "No raid" },
                { text = "Stage " .. tostring(funnel.stage or "?") .. " " .. tostring(funnel.name or ""),
                    color = funnel.overridden and "warn" or "muted" },
                { text = tostring(world.worldLife or "World life: waiting"), color = "muted" } } }
    else
        cards.world = { title = "WORLD", value = "-", lines = { { text = "Waiting" } } }
    end
    local view = console.repView
    local personal = view ~= nil and view.personal or nil
    if personal ~= nil then
        cards.you = { title = "REPUTATION", value = tostring(personal.score), tone = (tonumber(personal.score) or 0) < 0 and "bad" or "good",
            lines = { { text = "level " .. tostring(personal.level) .. " " .. tostring(personal.band or "") },
                { text = tostring(#(view.relations or {})) .. " overrides" } } }
    else
        cards.you = { title = "REPUTATION", value = view ~= nil and "off" or "-",
            lines = { { text = view ~= nil and "Off in the sandbox" or "Waiting" } } }
    end
    local plan = ProjectALife.SpawnPlan
    local state = console.player(playerNum)
    local alive, last = 0, nil
    for _, entry in ipairs(plan.historyMine(state.history)) do
        if plan.undoable(entry) then alive = alive + 1 end
        last = last or entry
    end
    cards.mine = { title = "YOURS", value = tostring(alive) .. " batches", tone = "warn",
        lines = { { text = last ~= nil and plan.historyLine(last) or "None yet" } } }
    if Tab.perfOn() then cards.perf = Tab.perfCardData(snapshot.perf2) end
    return cards
end

function Tab.perfTone(verdict)
    if verdict == "OK" then return "good" end
    if verdict == "warming up" or verdict == "off" then return "accent" end
    if string.find(verdict, "leak", 1, true) ~= nil or string.find(verdict, "heavy", 1, true) ~= nil then return "bad" end
    return "warn"
end

function Tab.perfCardData(remote)
    local diag = ProjectALife.Diag2
    local ok, lines, verdict = pcall(diag.cardLines)
    if not ok or type(lines) ~= "table" then return { title = "PERFORMANCE", value = "-", lines = { { text = "Not available" } } } end
    local rows = {}
    for _, text in ipairs(lines) do rows[#rows + 1] = { text = text, color = "muted" } end
    if type(remote) == "table" and remote.side ~= diag.sideOf() and type(remote.lines) == "table" then
        rows[#rows + 1] = { text = "Server: " .. tostring(remote.verdict) .. " - " .. tostring(remote.lines[1] or ""), color = "muted" }
    end
    return { title = "PERFORMANCE", value = tostring(verdict), tone = Tab.perfTone(tostring(verdict)), lines = rows }
end

function Tab.fill(panel)
    local data = Tab.cardData(panel.playerNum)
    for id, card in pairs(panel.cards) do
        local row = data[id]
        if row ~= nil then card.title, card.value, card.lines, card.tone = row.title, row.value, row.lines, row.tone end
    end
    if panel.perfCard ~= nil then
        local row = data.perf
        if type(panel.perfCard.setVisible) == "function" then panel.perfCard:setVisible(row ~= nil) end
        if row ~= nil then panel.perfCard.title, panel.perfCard.value, panel.perfCard.lines, panel.perfCard.tone = row.title, row.value, row.lines, row.tone end
    end
    local rows = {}
    local plan = ProjectALife.SpawnPlan
    for _, entry in ipairs(plan.historyMine(ProjectALife.AdminConsole.player(panel.playerNum).history)) do
        rows[#rows + 1] = { requestId = entry.requestId, entry = entry, label = plan.historyLine(entry) }
    end
    panel.history:setRows(rows, true)
end

function Tab.drawHistory(list, row, y, selected)
    local panel = ProjectALife.SpawnerPanel
    if panel ~= nil and type(panel.drawHistory) == "function" then return panel.drawHistory(list, row, y, selected) end
end

function Tab.layout(panel, width, height)
    local UI = ProjectALife.AdminUI
    local metrics = UI.metrics()
    local gap = 10
    local cardH = metrics.fontH * 4 + getTextManager():getFontHeight(ProjectALife.TalkUi.font(UIFont.Medium)) + 26
    local perfH = 0
    if panel.perfCard ~= nil and Tab.perfOn() then
        perfH = metrics.fontH * 5 + getTextManager():getFontHeight(ProjectALife.TalkUi.font(UIFont.Medium)) + 26 + 10
    end
    local rows = math.ceil(#panel.grid.entries / math.max(1, panel.grid.columns))
    local listY = cardH + perfH + 14 + metrics.fontH + 4 + math.max(metrics.buttonH * 3 + 4, rows * (metrics.buttonH + 4)) + 12
        + metrics.buttonH + 2
    local minList = metrics.rowH * 3
    local scrolling
    width, scrolling = UI.scrollApply(panel, width, height, listY + minList + 4)
    local cardW = math.floor((width - gap * 3) / 4)
    local x = 0
    for _, id in ipairs({ "npcs", "world", "you", "mine" }) do
        UI.setBounds(panel.cards[id], x, 0, cardW, cardH)
        x = x + cardW + gap
    end
    local y = cardH + 14
    if perfH > 0 then
        UI.setBounds(panel.perfCard, 0, y - 4, width, perfH - 10)
        y = y + perfH
    end
    local leftW = math.floor(width * 0.26)
    panel.labels[1].x, panel.labels[1].y = leftW + gap + 4, y
    y = y + metrics.fontH + 4
    local used = UI.placeGrid(panel.grid, leftW + gap, y, width - leftW - gap)
    local gridH = math.max(metrics.buttonH * 3 + 4, used)
    UI.setBounds(panel.quick, 0, y, leftW, gridH)
    y = y + gridH + 12
    panel.labels[2].x, panel.labels[2].y = 4, y
    local undoW = UI.measure(panel.undoSel.title) + 24
    UI.setBounds(panel.undoSel, width - undoW, y - 3, undoW, metrics.buttonH)
    y = y + metrics.buttonH + 2
    UI.setBounds(panel.history, 0, y, width, scrolling and minList or math.max(metrics.rowH * 2, height - y))
end

function Tab.register()
    local tab = ProjectALife.AdminActions.tab("overview")
    ProjectALife.AdminConsole.addTab({ id = "overview", title = tab.title, order = tab.order, tip = tab.tip, builtin = true,
        build = Tab.build, onShow = Tab.onShow,
        controls = {
            { id = "overview.cards", label = "Home", tip = "NPCs, world, reputation",
                keywords = "summary status dashboard count", run = Tab.focus },
        } })
end

function Tab.focus(playerNum, window)
    if window ~= nil then
        window:clearSearch()
        window:showTab("overview")
    end
end

Tab.register()

return Tab
