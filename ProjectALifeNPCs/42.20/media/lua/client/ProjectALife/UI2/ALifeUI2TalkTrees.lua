require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkMenu"
require "ProjectALife/UI2/ALifeUI2Talk"
require "ProjectALife/UI2/ALifeUI2TalkPool"
require "ProjectALife/UI2/ALifeUI2TalkHook"
require "ProjectALife/Visitors/ALifeVisitorPanel"

ProjectALife = ProjectALife or {}

local C = { metrics = { offers = 0, prompts = 0, steps = 0, results = 0, notes = 0, advanced = 0 } }
ProjectALife.UI2TalkTrees = C

C.cap = 4
C.extraTabs = { "Info", "Trade", "Tasks" }
C.labels = { Info = "Info", Trade = "Trade", Tasks = "Tasks" }

function C.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("dlgtrees_engine") == true
end

function C.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function C.text(s) return ProjectALife.Text.ui(s) end

function C.open(win)
    return C.on() and win ~= nil and win.pending == nil and win.giftPicker == nil and win.surrendered ~= true and win.doorPeer ~= true
end

function C.promptRows(win, topic)
    local offer = type(win.treeOffer) == "table" and win.treeOffer[topic] or nil
    local out = {}
    if type(offer) ~= "table" then return out end
    for _, row in ipairs(offer) do
        if type(row) == "table" and type(row.id) == "string" and type(row.text) == "string" then
            out[#out + 1] = { id = "TREE_" .. row.id, text = row.text, visitor = true, treePrompt = row.id, topic = topic,
                info = row.locked == true or nil, locked = row.locked == true or nil }
        end
    end
    return out
end

function C.classicRows(win)
    local rows = C.promptRows(win, win.topic)
    if win.topic ~= "Personal" then return rows end
    local extra = 0
    for _, topic in ipairs(C.extraTabs) do
        for _, row in ipairs(C.promptRows(win, topic)) do
            if extra < 2 then
                row.topic = "Personal"
                rows[#rows + 1] = row
                extra = extra + 1
            end
        end
    end
    return rows
end

function C.runRows(win)
    local run = win.treeRun
    local out = {}
    for _, row in ipairs(type(run) == "table" and type(run.choices) == "table" and run.choices or {}) do
        if type(row) == "table" and tonumber(row.i) ~= nil and type(row.text) == "string" then
            out[#out + 1] = { id = "TREEC_" .. tostring(row.i), text = row.text, visitor = true, treeChoice = tonumber(row.i),
                topic = run.topic, info = row.locked == true or nil, locked = row.locked == true or nil }
        end
    end
    return out
end

function C.isExit(choice)
    local leave = ProjectALife.UI2TalkExit
    return leave ~= nil and type(leave.isExit) == "function" and leave.isExit(choice) == true
end

function C.keepOrder(choice)
    local pool, data = ProjectALife.UI2TalkPool, ProjectALife.FactionTalkData
    if pool == nil or type(pool.fullOrders) ~= "function" or not pool.fullOrders() then return false end
    return data ~= nil and type(data.holdUpSet) == "table" and data.holdUpSet[choice.id] == true
end

function C.merge(list, rows)
    if #rows == 0 then return list end
    local out, exits = {}, {}
    for _, row in ipairs(rows) do out[#out + 1] = row end
    for _, choice in ipairs(list) do
        if C.isExit(choice) then exits[#exits + 1] = choice
        elseif #out < C.cap or C.keepOrder(choice) then out[#out + 1] = choice end
    end
    for _, choice in ipairs(exits) do out[#out + 1] = choice end
    C.metrics.prompts = C.metrics.prompts + #rows
    return out
end

function C.available(win, topic, list)
    if not C.on() then return list end
    if type(win.treeRun) == "table" then
        if topic ~= win.treeRun.topic then return {} end
        return C.runRows(win)
    end
    if not C.open(win) then return list end
    return C.merge(list, C.promptRows(win, topic))
end

function C.send(win, args)
    local player = getSpecificPlayer(win.playerNum)
    if player == nil then return false end
    args.uid, args.sessionId = win.uid, win.sessionId
    C.metrics.steps = C.metrics.steps + 1
    if type(isClient) == "function" and isClient() then
        sendClientCommand(player, "ProjectALife", "treeStep", args)
    elseif ProjectALife.TreeServer ~= nil then
        ProjectALife.TreeServer.handle(player, args)
    end
    return true
end

function C.choose(win, choice)
    if win.waitingAt ~= nil or win.interrupted then return true end
    if choice.locked == true then return true end
    win:append(string.gsub(choice.text, "^%[Charm%] ", ""), "You")
    if choice.treePrompt ~= nil then
        win.treeRun = { tree = choice.treePrompt, topic = choice.topic or win.topic, choices = {} }
        win.topic = win.treeRun.topic
        win.waitingAt = C.now()
        win.page = 1
        win:refreshChoices()
        return C.send(win, { tree = choice.treePrompt })
    end
    local run = win.treeRun
    if type(run) ~= "table" then return true end
    run.choices = {}
    win.waitingAt = C.now()
    win:refreshChoices()
    return C.send(win, { tree = run.tree, choice = choice.treeChoice })
end

function C.advance(win, now)
    local run = win.treeRun
    if type(run) ~= "table" or run.nextAt == nil or now < run.nextAt or win.waitingAt ~= nil then return false end
    run.nextAt = nil
    win.waitingAt = now
    C.metrics.advanced = C.metrics.advanced + 1
    return C.send(win, { tree = run.tree, advance = true })
end

function C.panelFor(args)
    local Menu = ProjectALife.TalkMenu
    local panel = Menu ~= nil and Menu.instance or nil
    if panel == nil or type(args) ~= "table" or tostring(args.uid) ~= tostring(panel.uid) then return nil end
    if type(panel.isVisible) == "function" and not panel:isVisible() then return nil end
    if args.sessionId ~= nil and args.sessionId ~= panel.sessionId then return nil end
    return panel
end

function C.takeOffer(panel, offer)
    if type(offer) ~= "table" then return false end
    panel.treeOffer = offer
    C.metrics.offers = C.metrics.offers + 1
    return true
end

function C.result(panel, args)
    C.metrics.results = C.metrics.results + 1
    panel.waitingAt = nil
    if args.offer ~= nil then C.takeOffer(panel, args.offer) end
    if args.ok ~= true then
        if args.reason == "rate_limited" then
            local run = panel.treeRun
            if type(run) == "table" and run.choices ~= nil and #run.choices == 0 and run.lastChoices ~= nil then run.choices = run.lastChoices end
        else
            panel.treeRun = nil
            panel:append(C.text("That moment has passed"), "A-LIFE")
        end
        panel:refreshChoices()
        return
    end
    if type(args.text) == "string" and args.text ~= "" then panel:append(args.text) end
    for _, note in ipairs(type(args.notes) == "table" and args.notes or {}) do
        if type(note) == "string" then panel:append(note, "A-LIFE") end
    end
    local run = panel.treeRun
    if args.ended == true or type(run) ~= "table" then
        panel.treeRun = nil
    elseif type(args.finish) == "table" then
        run.choices, run.closing = {}, true
        panel.closeAt = C.now() + math.max(500, tonumber(args.finish.afterMs) or 3000)
    elseif args.next ~= nil then
        run.choices = {}
        run.nextAt = C.now() + math.max(600, tonumber(args.autoMs) or 2000)
    else
        run.choices = type(args.choices) == "table" and args.choices or {}
        run.lastChoices = run.choices
        if #run.choices == 0 then panel.treeRun = nil end
    end
    panel.page = 1
    panel:refreshChoices()
end

function C.note(args)
    local text = type(args) == "table" and args.text or nil
    if type(text) ~= "string" or text == "" then return end
    C.metrics.notes = C.metrics.notes + 1
    local player = getSpecificPlayer(0)
    local notice = ProjectALife.Notice
    local stacked = notice ~= nil and type(notice.line) == "function" and notice.line("talk", text, "info")
    if not stacked and player ~= nil and HaloTextHelper ~= nil and type(HaloTextHelper.addText) == "function" then HaloTextHelper.addText(player, text) end
end

function C.receive(module, command, args)
    if module ~= "ProjectALife" or type(args) ~= "table" then return end
    if command == "treeNote" then return C.note(args) end
    if command == "talkResult" then
        local panel = C.panelFor(args)
        if panel ~= nil and type(args.dlgTrees) == "table" and C.takeOffer(panel, args.dlgTrees.offer) and type(panel.refreshChoices) == "function" then
            panel:refreshChoices()
        end
        return
    end
    if command ~= "treeResult" then return end
    local panel = C.panelFor(args)
    if panel == nil then return end
    local player = getSpecificPlayer(panel.playerNum)
    if player == nil or args.playerKey ~= ProjectALife.Speech.playerKey(player) then return end
    C.result(panel, args)
end

function C.guarded(module, command, args)
    local ok, err = pcall(C.receive, module, command, args)
    if not ok then print("[ALIFE-TREES] client reply failed: " .. string.sub(tostring(err), 1, 160)) end
end


function C.batched(win, fn, button)
    local Menu = ProjectALife.TalkMenu
    if Menu == nil or type(Menu.chooseBatch) ~= "function" then return fn(win, button) end
    return Menu.chooseBatch(win, fn, button)
end

function C.batchReceive(fn, module, command, args)
    local Menu = ProjectALife.TalkMenu
    if Menu == nil or type(Menu.batch) ~= "function" then return fn(module, command, args) end
    return Menu.batch(Menu.instance, fn, module, command, args, true)
end

function C.install()
    if C.installed == true then return end
    local Menu, Talk2 = ProjectALife.TalkMenu, ProjectALife.UI2Talk
    if Menu == nil or Menu.Window == nil then return end
    C.installed = true
    local Base = Menu.Window
    local baseChoose = Base.choose
    local function chooseBase(self, button)
        local choice = button ~= nil and button.choice or nil
        if choice ~= nil and (choice.treePrompt ~= nil or choice.treeChoice ~= nil) then return C.choose(self, choice) end
        return baseChoose(self, button)
    end
    function Base:choose(button)
        return C.batched(self, chooseBase, button)
    end
    local baseUpdate = Base.update
    function Base:update()
        baseUpdate(self)
        if self.treeRun ~= nil and C.on() then C.advance(self, C.now()) end
    end
    local baseArranged = Base.arranged
    if type(baseArranged) == "function" then
        function Base:arranged(choices)
            local list, marks = baseArranged(self, choices)
            if not C.on() or self.isUI2 == true or self.visitor ~= nil or self.doorPeer == true then return list, marks end
            if type(self.treeRun) == "table" then
                if self.topic ~= self.treeRun.topic then return {}, {} end
                return C.runRows(self), {}
            end
            if not C.open(self) then return list, marks end
            local out = C.classicRows(self)
            for _, choice in ipairs(list) do out[#out + 1] = choice end
            return out, marks
        end
    end
    local W = Talk2 ~= nil and Talk2.Window or nil
    if W ~= nil then
        local uiChoose = W.choose
        local function chooseUi(self, button)
            local choice = button ~= nil and button.choice or nil
            if choice ~= nil and (choice.treePrompt ~= nil or choice.treeChoice ~= nil) then return C.choose(self, choice) end
            return uiChoose(self, button)
        end
        function W:choose(button)
            return C.batched(self, chooseUi, button)
        end
        local uiAvailable = W.available
        function W:available(topic)
            return C.available(self, topic, uiAvailable(self, topic))
        end
        local groupsFor = Talk2.groupsFor
        Talk2.groupsFor = function(win)
            local shown = groupsFor(win)
            if not C.on() then return shown end
            if type(win.treeRun) == "table" then
                local only = {}
                for _, tab in ipairs(shown) do if tab.topic == win.treeRun.topic then only[#only + 1] = tab end end
                if #only == 0 then only[1] = { topic = win.treeRun.topic, label = C.text(C.labels[win.treeRun.topic] or "Talk"), count = -1 } end
                return only
            end
            if not C.open(win) then return shown end
            for _, topic in ipairs(C.extraTabs) do
                local rows = C.promptRows(win, topic)
                if #rows > 0 then shown[#shown + 1] = { topic = topic, label = C.text(C.labels[topic]), count = topic == win.topic and -1 or #rows } end
            end
            return shown
        end
    end
    local panel = ProjectALife.VisitorPanel
    if panel ~= nil and type(panel.rows) == "function" then
        local visitorRows = panel.rows
        panel.rows = function(win, topic)
            local list = visitorRows(win, topic)
            if not C.on() then return list end
            if type(win.treeRun) == "table" then return C.runRows(win) end
            local groups = type(panel.groups) == "function" and panel.groups(win) or nil
            local first = type(groups) == "table" and groups[1] ~= nil and groups[1].id or nil
            if topic ~= first or win.giftPicker ~= nil then return list end
            local rows = {}
            for _, tab in ipairs({ "Personal", "World", "Info", "Trade", "Tasks" }) do
                for _, row in ipairs(C.promptRows(win, tab)) do
                    if #rows < 2 then row.topic = topic; rows[#rows + 1] = row end
                end
            end
            return C.merge(list, rows)
        end
    end
    local previous = ProjectALife.TalkClientReceive
    local function receiveAll(module, command, args)
        if previous ~= nil then previous(module, command, args) end
        C.guarded(module, command, args)
    end
    ProjectALife.TalkClientReceive = function(module, command, args)
        C.batchReceive(receiveAll, module, command, args)
    end
    if type(Events) == "table" and Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(C.guarded) end
end

C.install()

return C
