require "ProjectALife/Core/ALifeText"
require "ProjectALife/Companions/ALifeCompanionRules"
require "ProjectALife/Companions/ALifeCompanionSheetData"
require "ProjectALife/Companions/ALifeCompanionClient"

ProjectALife = ProjectALife or {}

local Sheet = {
    uid = nil,
    tab = "stats",
    picker = false,
    note = nil,
    extras = {},
    model = nil,
    builtMs = -1000000000,
    polledMs = -1000000000,
    seenMs = -1000000000,
    version = 0,
    dirty = true,
    confirmUid = nil,
    confirmUntil = 0,
    metrics = { builds = 0, polls = 0, opens = 0, orders = 0, blocked = 0 },
}
ProjectALife.CompanionSheet = Sheet

function Sheet.client()
    return ProjectALife.CompanionClient
end

function Sheet.data()
    return ProjectALife.CompanionSheetData
end

function Sheet.nowMs()
    local client = Sheet.client()
    if client ~= nil and type(client.nowMs) == "function" then return client.nowMs() end
    return 0
end

function Sheet.rows()
    local client = Sheet.client()
    return client ~= nil and type(client.rows) == "table" and client.rows or {}
end

function Sheet.rowOf(uid)
    for _, row in ipairs(Sheet.rows()) do
        if row.uid == uid then return row end
    end
    return nil
end

function Sheet.ensureSelection()
    if Sheet.uid ~= nil and Sheet.rowOf(Sheet.uid) ~= nil then return Sheet.uid end
    local first = Sheet.rows()[1]
    local uid = first ~= nil and first.uid or nil
    if uid ~= Sheet.uid then
        Sheet.uid = uid
        Sheet.dirty = true
    end
    return uid
end

function Sheet.select(uid)
    if Sheet.rowOf(uid) == nil then return false end
    Sheet.uid = uid
    Sheet.confirmUid = nil
    Sheet.dirty = true
    Sheet.polledMs = -1000000000
    return true
end

function Sheet.setTab(id)
    for _, known in ipairs(Sheet.data().TAB_IDS) do
        if known == id then
            Sheet.tab = id
            Sheet.dirty = true
            Sheet.picker = false
            Sheet.polledMs = -1000000000
            return true
        end
    end
    return false
end

function Sheet.build()
    local data = Sheet.data()
    local uid = Sheet.ensureSelection()
    local row = uid ~= nil and Sheet.rowOf(uid) or nil
    local extra = uid ~= nil and Sheet.extras[uid] or nil
    local model = { rail = data.railRows(Sheet.rows(), uid), uid = uid, tab = Sheet.tab, count = #Sheet.rows() }
    if row ~= nil then
        model.header = data.header(row, extra)
        model.items = data.tabItems(Sheet.tab, row, extra)
        if Sheet.tab == "stats" then model.panels = data.statPanels(row, extra) end
        if Sheet.tab == "gear" then
            model.gear = data.gearModel(extra)
            model.canEdit = ProjectALife.CompanionInventory.enabled() and model.gear ~= nil and model.gear.edit == true
        end
        model.note = Sheet.noteFor(Sheet.nowMs())
        model.empty = (#model.items == 0 and model.gear == nil) and data.emptyText(Sheet.tab) or nil
        if model.empty ~= nil then model.panels = nil end
        model.confirming = Sheet.confirmUid == uid and Sheet.confirmUntil > Sheet.nowMs()
    else
        model.items = {}
    end
    Sheet.version = Sheet.version + 1
    model.version = Sheet.version
    Sheet.metrics.builds = Sheet.metrics.builds + 1
    return model
end

function Sheet.poll(now)
    Sheet.polledMs = now
    Sheet.metrics.polls = Sheet.metrics.polls + 1
    local client = Sheet.client()
    if client == nil then return false end
    return client.send("companionSheet", { uid = Sheet.uid or "all", inv = Sheet.tab == "gear" and ProjectALife.CompanionInventory.enabled() or nil })
end

function Sheet.tick(now)
    now = now or Sheet.nowMs()
    local data = Sheet.data()
    Sheet.seenMs = now
    if not data.enabled() then return Sheet.model end
    Sheet.ensureSelection()
    if now - Sheet.polledMs >= data.pollMs then Sheet.poll(now) end
    if Sheet.model == nil or now - Sheet.builtMs >= data.refreshMs then
        Sheet.model = Sheet.build()
        Sheet.builtMs = now
        Sheet.dirty = false
    end
    return Sheet.model
end

function Sheet.receive(payload)
    if type(payload) ~= "table" or type(payload.uid) ~= "string" or type(payload.sheet) ~= "table" then return false end
    Sheet.extras[payload.uid] = payload.sheet
    if type(payload.note) == "table" then
        local inv = ProjectALife.CompanionInventory
        local ok = payload.note.ok == true
        Sheet.note = { text = ok and inv.okText(payload.note.op) or inv.reasonText(payload.note.reason), tone = ok and "green" or "amber",
            untilMs = Sheet.nowMs() + 3500 }
        Sheet.polledMs = -1000000000
    end
    Sheet.dirty = true
    return true
end

function Sheet.open(uid, tab)
    local data = Sheet.data()
    if not data.enabled() then
        Sheet.metrics.blocked = Sheet.metrics.blocked + 1
        return false, "disabled"
    end
    local ui = ProjectALife.CompanionSheetUi
    if ui == nil or type(ui.show) ~= "function" then return false, "no_window" end
    if uid ~= nil and Sheet.rowOf(uid) ~= nil then Sheet.uid = uid end
    if tab ~= nil then Sheet.setTab(tab) end
    Sheet.ensureSelection()
    Sheet.polledMs = -1000000000
    Sheet.dirty = true
    Sheet.metrics.opens = Sheet.metrics.opens + 1
    Sheet.guardPrompt()
    ui.show()
    return true
end

function Sheet.openFromWheel()
    local client = Sheet.client()
    local target = client ~= nil and client.target or nil
    if target == "all" then target = nil end
    return Sheet.open(target, nil)
end

function Sheet.openFor(uid)
    return Sheet.open(uid, nil)
end

function Sheet.quickPoll(now)
    Sheet.polledMs = (now or Sheet.nowMs()) - Sheet.data().pollMs + 400
end

function Sheet.order(id)
    local client = Sheet.client()
    if client == nil or Sheet.uid == nil or not Sheet.data().orderAllowed(id) then return false end
    Sheet.metrics.orders = Sheet.metrics.orders + 1
    local sent = client.menuOrder({ id = id, uid = Sheet.uid })
    Sheet.dirty = true
    Sheet.quickPoll()
    return sent
end

function Sheet.preset(id)
    local client = Sheet.client()
    if client == nil or Sheet.uid == nil or ProjectALife.CompanionRules.PRESETS[id] == nil then return false end
    Sheet.metrics.orders = Sheet.metrics.orders + 1
    local sent = client.menuPreset({ id = id, uid = Sheet.uid })
    Sheet.dirty = true
    Sheet.quickPoll()
    return sent
end

function Sheet.dismiss()
    local client = Sheet.client()
    local uid = Sheet.uid
    if client == nil or uid == nil then return false end
    local now = Sheet.nowMs()
    if Sheet.confirmUid ~= uid or Sheet.confirmUntil <= now then
        Sheet.confirmUid, Sheet.confirmUntil = uid, now + Sheet.data().confirmMs
        Sheet.dirty = true
        return "confirm"
    end
    Sheet.confirmUid = nil
    Sheet.dirty = true
    local sent = client.dismiss(uid)
    Sheet.quickPoll()
    return sent
end

function Sheet.press(item)
    if type(item) ~= "table" then return false end
    if item.id == "dismiss" then return Sheet.dismiss() end
    if item.preset == true then return Sheet.preset(item.id) end
    return Sheet.order(item.id)
end

function Sheet.noteFor(now)
    local note = Sheet.note
    if note == nil or note.untilMs <= now then return nil end
    return note
end

function Sheet.step(list, current, direction)
    for index, known in ipairs(list) do
        if known == current then
            local wrapped = (index - 1 + direction + #list) % #list + 1
            return list[wrapped]
        end
    end
    return list[1]
end

function Sheet.nextTab(direction)
    return Sheet.setTab(Sheet.step(Sheet.data().TAB_IDS, Sheet.tab, direction))
end

function Sheet.nextCompanion(direction)
    local uids = {}
    for _, row in ipairs(Sheet.rows()) do uids[#uids + 1] = row.uid end
    if #uids == 0 then return false end
    return Sheet.select(Sheet.step(uids, Sheet.uid, direction))
end

function Sheet.itemOp(op, entry, count)
    local client = Sheet.client()
    if client == nil or Sheet.uid == nil or not ProjectALife.CompanionInventory.enabled() or ProjectALife.CompanionInventory.OPS[op] ~= true then return false end
    if type(entry) ~= "table" or type(entry.t) ~= "string" then return false end
    Sheet.metrics.orders = Sheet.metrics.orders + 1
    local sent = client.send("companionItem", { uid = Sheet.uid, op = op, t = entry.t, n = count, cur = entry.cur == true or nil, wn = entry.wn == true or nil })
    Sheet.dirty = true
    return sent
end

function Sheet.guardPrompt()
    local prompt = ProjectALife.TalkPrompt
    if prompt == nil or Sheet.promptWrapped == true or type(prompt.windowOpen) ~= "function" then return false end
    local base = prompt.windowOpen
    prompt.windowOpen = function()
        local ui = ProjectALife.CompanionSheetUi
        if ui ~= nil and ui.window ~= nil then return true end
        return base()
    end
    Sheet.promptWrapped = true
    return true
end

function Sheet.cancelOrder()
    return Sheet.order("follow")
end

function Sheet.bodyFor(uid)
    local watchdog = ProjectALife.Watchdog
    local binding = watchdog ~= nil and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    local shell = binding ~= nil and binding.shell or nil
    if shell == nil then return nil end
    local dead = false
    pcall(function() dead = shell:isDead() == true end)
    if dead then return nil end
    return shell
end

function Sheet.addSlice(menu)
    if menu == nil or not Sheet.data().enabled() then return false end
    local client = Sheet.client()
    menu:addSlice(ProjectALife.Text.ui("Companion sheet"), client.iconFor("who"), Sheet.openFromWheel)
    return true
end

function Sheet.addOption(target, builder, uid)
    if target == nil or not Sheet.data().enabled() then return nil end
    local client = Sheet.client()
    local option = target:addOption(ProjectALife.Text.ui("Companion sheet"), uid, Sheet.openFor)
    if option ~= nil then option.iconTexture = client.iconFor("who") end
    if builder ~= nil and option ~= nil and type(builder.rank) == "function" and type(builder.RANK) == "table" then
        builder.rank(target, option, builder.RANK.companion)
    end
    return option
end

local client = ProjectALife.CompanionClient
client.COMMANDS[#client.COMMANDS + 1] = { command = "companionItem" }
client.sheetReceive = Sheet.receive
client.addSheetSlice = Sheet.addSlice
client.addSheetOption = Sheet.addOption

return Sheet
