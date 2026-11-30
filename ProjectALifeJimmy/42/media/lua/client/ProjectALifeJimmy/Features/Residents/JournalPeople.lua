-- My people's People section inside A-Life 1.5's Journal (JournalTab.lua), in the look of the journal's Companions tab:
-- a rail of our people on the left (avatar, name, role and post, status, a health line), the picked person's header
-- (name, role and status chips, health bar), their tabs - Overview, Job, Needs & health, Gear, Orders - and under them
-- lines (a label and a value, bars for health and needs) and buttons that open the same menus the My people window's
-- person sheet opens (FactionWindow.lua: the cell menu, Role..., Weapon..., Room..., Train..., the Actions picks).
-- The header and the lines and buttons are drawn by A-Life's own CompanionSheetUi (drawHeader, drawLines with its
-- layout and scrolling, drawAvatar, clip): those take a model, and ours is built here from the window's person sheet
-- (FactionPeople.lua P.sheet) and list. Its rail and tabs read the companions' own data, so ours are drawn the same way
-- with its chrome (UI2Chrome.section / rowSoft / tab / scroll) instead. Where any of that is missing, JP.can() is false
-- and the People section shows the window's own panel in the journal.
-- The people listed and the one picked are the window's (W.list, W.filter): filters set from Home's links show as a line
-- over the rail that clears them. Clicks and the wheel come from the journal (JournalUi.click / wheel).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/FactionCards"
require "ProjectALifeJimmy/Features/Residents/FactionPeople"
require "ProjectALifeJimmy/Features/Residents/FactionNav"
local J = ProjectALifeJimmy

local JP = J.JournalPeople or {}
J.JournalPeople = JP

JP.tabs = {
    { id = "overview", key = "IGUI_ALJ_Faction_Tab_Overview" },
    { id = "job", key = "IGUI_ALJ_People_Row_Job" },
    { id = "needs", key = "IGUI_ALJ_Journal_Tab_Needs" },
    { id = "gear", key = "IGUI_ALJ_Journal_Tab_Gear" },
    { id = "orders", key = "IGUI_ALJ_Journal_Tab_Orders" },
}
JP.tab = JP.tab or "overview"   -- the person tab showing (kept across people, sections and opens)
JP.railFirst = JP.railFirst or 1
JP.modelMs = 1000               -- the model is built again at least this often (a pulse changes the rows in place)
JP.version = JP.version or 0
JP.portraitGrid = 13            -- the header's portrait, in A-Life's grid units (its companion window's is 96 px, 12)
JP.portraitFindMs = 1000        -- while nobody's body is found, look for it again this often (a scan of the cell's bodies)

local function alife() return type(ProjectALife) == "table" and ProjectALife or nil end
local function FW() return J.FactionWindow end

-- A-Life's pieces: CompanionSheetUi, UI2Chrome, UI2Kit, or nil where one we call is missing.
function JP.parts()
    local A = alife()
    if A == nil then return nil end
    local Ui, Ch, Kit = A.CompanionSheetUi, A.UI2Chrome, A.UI2Kit
    if type(Ui) ~= "table" or type(Ch) ~= "table" or type(Kit) ~= "table" or type(A.CompanionSheet) ~= "table" then return nil end
    -- (its header colours health with CompanionSheetData.hpTone; its avatar asks CompanionClient.iconFor for a role icon)
    local data, client = A.CompanionSheetData, A.CompanionClient
    if type(data) ~= "table" or type(data.hpTone) ~= "function" or type(client) ~= "table" or type(client.iconFor) ~= "function" then return nil end
    for _, fn in ipairs({ "newView", "drawHeader", "drawLines", "drawAvatar", "clip", "unclip", "color", "g", "inside", "hovered" }) do
        if type(Ui[fn]) ~= "function" then return nil end
    end
    for _, fn in ipairs({ "section", "rowSoft", "tab", "scroll", "badge" }) do if type(Ch[fn]) ~= "function" then return nil end end
    for _, fn in ipairs({ "text", "rect", "fit", "fontH", "measure", "wrap" }) do if type(Kit[fn]) ~= "function" then return nil end end
    return Ui, Ch, Kit
end

function JP.can() return JP.broken ~= true and JP.parts() ~= nil end

-- A drawing error of the person view (an A-Life piece that changed): logged once, and People shows the window's own panel
-- from then on (JP.can false) rather than a blank or half-drawn view.
function JP.fail(err)
    if JP.broken ~= true then J.log("journal person view failed, People shows its panel instead: " .. tostring(err)) end
    JP.broken = true
end

-- One of our colours (Style's palette, the cards' state colours) as a colour name of A-Life's theme.
function JP.tone(color)
    if color == nil then return "text" end
    local F, N, P = J.FactionCards, J.FactionNav, J.FactionPeople
    if color == P.colors.red or color == F.colors.red then return "red" end
    if color == N.colors.warn or color == F.colors.orange or color == F.colors.yellow then return "amber" end
    if color == P.colors.green or color == F.colors.green then return "green" end
    if color == F.colors.blue then return "teal" end
    if color == N.colors.muted or color == P.colors.dim or color == F.colors.dim or color == F.colors.grey then return "faint" end
    return "text"
end

function JP.hpTone(v)
    v = tonumber(v)
    if v == nil then return "dim" end
    if v < 30 then return "red" elseif v < 60 then return "amber" end
    return "green"
end

function JP.needTone(v)
    v = tonumber(v) or 0
    if v >= 75 then return "red" elseif v >= 50 then return "amber" end
    return "green"
end

-- ---------------------------------------------------------------- the model
-- A button: opens a menu of the window's (raised over the journal), or runs a pick.
local function button(label, run, extra)
    local b = { kind = "btn", label = label, run = run, id = "jeem" }
    for k, v in pairs(extra or {}) do b[k] = v end
    return b
end

local function rowsById(sheet)
    local out = {}
    for _, row in ipairs(type(sheet) == "table" and type(sheet.rows) == "table" and sheet.rows or {}) do
        if row.id ~= nil then out[row.id] = row end
    end
    return out
end

local function textRow(items, row)
    if row == nil then return end
    items[#items + 1] = { kind = "text", label = row.label or "", text = tostring(row.value or "") .. (row.right and ("  " .. tostring(row.right)) or ""),
        tone = JP.tone(row.color) }
end

-- A row's menu as a button ("Weapon..."), where the row has one and it can be used now.
local function rowButton(items, row)
    if row == nil or row.action == nil or row.off then return end
    local W = FW()
    local action = row.action
    items[#items + 1] = button(J.t("IGUI_ALJ_Journal_Change", row.label or ""), function() return W.rowMenu(action) end)
end

-- The lines of a person tab: { kind = "head" | "text" | "bar" | "line" | "btn", ... } as A-Life's CompanionSheetUi lays them out.
function JP.items(tab, sheet, p, base, report)
    local W, F, P = FW(), J.FactionCards, J.FactionPeople
    local rows = rowsById(sheet)
    local items = {}
    local uid = p.uid
    if tab == "overview" then
        textRow(items, rows.now)
        if sheet.from then items[#items + 1] = { kind = "text", label = J.t("IGUI_ALJ_Journal_About"), text = sheet.from, tone = "dim" } end
        if sheet.attention then items[#items + 1] = { kind = "text", label = J.t("IGUI_ALJ_Journal_Attention"), text = sheet.attention, tone = "amber" } end
        for _, pill in ipairs(sheet.pills or {}) do
            items[#items + 1] = { kind = "text", label = J.t("IGUI_ALJ_Journal_Attention"), text = pill.text, tone = JP.tone(pill.color) }
        end
        textRow(items, rows.food)
        items[#items + 1] = { kind = "head", label = J.t("IGUI_ALJ_People_Actions") }
        items[#items + 1] = button(J.t("IGUI_ALJ_Journal_Change", J.t("IGUI_ALJ_People_Actions")), function() return W.actionsMenu() end, { on = true })
        if sheet.today ~= nil then items[#items + 1] = button(J.t("IGUI_ALJ_People_OpenSchedule"), function() return W.openSchedule(uid) end) end
    elseif tab == "job" then
        if sheet.today ~= nil then
            items[#items + 1] = { kind = "head", label = J.t("IGUI_ALJ_Journal_Today") }
            for _, cell in ipairs(sheet.today.cells or {}) do
                local label = tostring(cell.range or "") .. "  " .. tostring(cell.text or "")
                if cell.now then label = J.t("IGUI_ALJ_Journal_NowShift", label) end
                local shift = cell.shift
                items[#items + 1] = button(label, function() return W.cellMenu(uid, shift) end, { on = cell.now == true or nil })
            end
        end
        items[#items + 1] = { kind = "head", label = J.t("IGUI_ALJ_Journal_Duty") }
        local order = { "role", "roleWhy", "post", "job", "shift", "training", "trainWhy", "room" }
        for _, id in ipairs(order) do textRow(items, rows[id]) end
        for _, id in ipairs(order) do rowButton(items, rows[id]) end
    elseif tab == "needs" then
        if sheet.health ~= nil then
            local hp = math.max(0, math.min(100, sheet.health))
            items[#items + 1] = { kind = "bar", id = "hp", label = J.t("IGUI_ALJ_Journal_Health"), value = hp / 100, text = math.floor(hp) .. "%", tone = JP.hpTone(hp) }
        end
        local needs = type(p.needs) == "table" and p.needs or nil
        local any = false
        for _, k in ipairs(F.needOrder) do
            local v = needs ~= nil and tonumber(needs[k]) or nil
            if v ~= nil then
                any = true
                items[#items + 1] = { kind = "bar", id = "need" .. k, label = J.t("IGUI_ALJ_Person_Need_" .. k), value = math.max(0, math.min(100, v)) / 100,
                    text = tostring(math.floor(v)), tone = JP.needTone(v) }
            end
        end
        if not any then textRow(items, rows.needs) end
        if rows.needs ~= nil and rows.needs.right ~= nil then
            items[#items + 1] = { kind = "text", label = J.t("IGUI_ALJ_Journal_Meal"), text = tostring(rows.needs.right), tone = "dim" }
        end
        textRow(items, rows.bandages)
        if #(sheet.chips or {}) > 0 then
            items[#items + 1] = { kind = "head", label = J.t("IGUI_ALJ_Journal_Wounds") }
            for _, chip in ipairs(sheet.chips) do items[#items + 1] = { kind = "line", when = "-", text = chip.text, tone = chip.bad and "red" or "text" } end
        end
    elseif tab == "gear" then
        textRow(items, rows.weapon)
        for i = 2, 9 do textRow(items, rows["kit" .. i]) end
        textRow(items, rows.clothes)
        rowButton(items, rows.weapon)
        rowButton(items, rows.clothes)
    elseif tab == "orders" then
        for _, r in ipairs(P.actionRows(p, base, report) or {}) do
            if r.head then
                -- (the name: the header has it)
            elseif r.pick ~= nil then
                local pick = r.pick
                items[#items + 1] = button(r.label, function() return W.runAction(uid, pick) end, { danger = pick.op == "leave" or nil })
            elseif r.sub ~= nil then
                local sub = r.sub
                items[#items + 1] = button(J.t("IGUI_ALJ_Journal_Change", r.label), function() return W.pickMenu(sub, uid) end)
            elseif r.why ~= nil then
                items[#items + 1] = { kind = "text", label = r.label, text = r.why, tone = "faint" }
            end
        end
    end
    return items
end

-- The model A-Life's drawing reads: { version, uid, tab, rail = { entries }, header, items, empty, filter }. Built again
-- when the window's list, its pick, its person sheet or the tab changes, and at least every JP.modelMs.
function JP.model()
    local W, P = FW(), J.FactionPeople
    local list = W.list
    local items = list and list.items or {}
    local sel = list and list.selected or 0
    local now = J.nowMs()
    local c = JP.cache
    if c ~= nil and c.items == items and c.sel == sel and c.sheet == W.sheetModel and c.report == W.report and c.tab == JP.tab
        and c.n == #items and now - c.at < JP.modelMs then
        return c.model
    end
    JP.version = JP.version + 1
    local model = { version = JP.version, tab = JP.tab, rail = {}, items = {} }
    local report = W.report
    local picked
    for i, row in ipairs(items) do
        local p = row.item
        if type(p) == "table" then
            local base = W.baseById and W.baseById[p.baseId] or nil
            local lr = P.listRow(p, base, report)
            local entry = { uid = p.uid, index = i, name = lr.name, role = { label = lr.sub ~= "" and lr.sub or tostring(p.baseName or "") },
                state = lr.status, stateTone = JP.tone(lr.color), hp = tonumber(p.health), hpTone = JP.hpTone(p.health), selected = i == sel }
            model.rail[#model.rail + 1] = entry
            if i == sel then picked = { p = p, base = base, entry = entry } end
        elseif row.text ~= nil then
            model.empty = tostring(row.text)
        end
    end
    if W.filter ~= nil and ((W.filter.who or "all") ~= "all" or W.filter.base ~= nil or (W.filter.query or "") ~= "") then
        local what = J.t("IGUI_ALJ_Faction_Filter_" .. tostring(W.filter.who or "all"))
        if W.filter.base ~= nil and W.baseById and W.baseById[W.filter.base] then what = what .. ", " .. tostring(W.baseById[W.filter.base].name) end
        model.filter = J.t("IGUI_ALJ_Journal_Showing", what)
    end
    local sheet = W.sheetModel
    if picked ~= nil and type(sheet) == "table" and sheet.empty == nil and sheet.uid == picked.p.uid then
        local role = P.roleText(picked.p, picked.base, report)
        model.uid = picked.p.uid
        model.away = picked.p.away and true or nil
        model.header = { name = sheet.name, role = { label = role or tostring(picked.p.baseName or picked.entry.role.label) },
            state = picked.entry.state, stateTone = picked.entry.stateTone, hp = sheet.health }
        model.items = JP.items(JP.tab, sheet, picked.p, picked.base, report)
    else
        model.pick = type(sheet) == "table" and sheet.empty or J.t("IGUI_ALJ_Person_Pick")
    end
    JP.cache = { items = items, sel = sel, sheet = sheet, report = report, tab = JP.tab, n = #items, at = now, model = model }
    return model
end

-- ---------------------------------------------------------------- drawing
-- The rail: as the Companions tab draws its own (a panel, a section rule, soft rows with an avatar and three lines and a
-- health line), with the filter line over it and a scroll when there are more people than room.
function JP.drawRail(el, view, model, x, y, w, h, a)
    local Ui, Ch, Kit = JP.parts()
    local u = Kit.fontH(UIFont.Small)
    local pad = Ui.g(2)
    Kit.rect(el, x, y, w, h, Ui.color("panel"), 0.99 * a)
    Kit.rect(el, x + w, y, 1, h, Ui.color("line"), a)
    local cy = y + pad
    Ch.section(el, x + pad, cy, w - 2 * pad, J.t("IGUI_ALJ_Faction_Tab_People"), a, UIFont.Small, Ui.color("heading"))
    cy = cy + u + Ui.g(1)
    if model.filter ~= nil then
        local text = Kit.fit(UIFont.Small, model.filter, w - 2 * pad)
        local clear = J.t("IGUI_ALJ_Journal_ShowAll")
        local r = { x = x + pad, y = cy, w = w - 2 * pad, h = 2 * u + 2 }
        Kit.text(el, text, r.x, cy, Ui.color("dim"), a, UIFont.Small)
        Kit.text(el, Kit.fit(UIFont.Small, clear, r.w), r.x, cy + u, Ui.color(Ui.hovered(el, r) and "optLight" or "optCyan"), a, UIFont.Small)
        view.hit.acts[#view.hit.acts + 1] = { x = r.x, y = r.y, w = r.w, h = r.h, run = JP.clearFilter }
        cy = cy + 2 * u + Ui.g(1)
    end
    JP.railBox = { x = x, y = y, w = w, h = h }
    if #model.rail == 0 then
        for _, line in ipairs(Kit.wrap(UIFont.Small, model.empty or "", w - 2 * pad)) do
            Kit.text(el, line, x + pad, cy, Ui.color("faint"), a, UIFont.Small)
            cy = cy + u + 2
        end
        return
    end
    local rowH = math.max(Ui.g(7), 3 * u + Ui.g(2))
    local room = math.max(1, math.floor((y + h - 4 - cy) / rowH))
    local most = math.max(1, #model.rail - room + 1)
    local sel
    for i, entry in ipairs(model.rail) do if entry.selected then sel = i end end
    if sel ~= nil and sel ~= JP.railSel then   -- (picked from elsewhere - Home's links, the Schedule grid: shown)
        if sel < JP.railFirst then JP.railFirst = sel elseif sel > JP.railFirst + room - 1 then JP.railFirst = sel - room + 1 end
    end
    JP.railSel = sel
    JP.railFirst = math.max(1, math.min(JP.railFirst or 1, most))
    local top = cy
    for i = JP.railFirst, math.min(#model.rail, JP.railFirst + room - 1) do
        local entry = model.rail[i]
        local r = { x = x + Ui.g(1), y = cy, w = w - Ui.g(2) - (most > 1 and 6 or 0), h = rowH - 4, uid = entry.uid }
        view.hit.rail[#view.hit.rail + 1] = r
        Ch.rowSoft(el, r.x, r.y, r.w, r.h, entry.selected and 2 or (Ui.hovered(el, r) and 1 or 0), a)
        local badge = r.h - Ui.g(2)
        Ui.drawAvatar(el, r.x + Ui.g(1) + 2, r.y + Ui.g(1), badge, entry, a)
        local tx = r.x + Ui.g(2) + badge + 4
        local roomW = r.x + r.w - tx - Ui.g(1)
        Kit.text(el, Kit.fit(UIFont.Small, entry.name, roomW), tx, r.y + Ui.g(1) - 2, Ui.color(entry.selected and "text" or "dim"), a, UIFont.Small)
        Kit.text(el, Kit.fit(UIFont.Small, entry.role.label, roomW), tx, r.y + Ui.g(1) - 2 + u, Ui.color("faint"), a, UIFont.Small)
        Kit.text(el, Kit.fit(UIFont.Small, entry.state or "", roomW), tx, r.y + Ui.g(1) - 2 + 2 * u, Ui.color(entry.stateTone or "dim"), a, UIFont.Small)
        if entry.hp ~= nil then
            local by = r.y + r.h - 5
            Kit.rect(el, tx, by, roomW, 3, Ui.color("black"), 0.7 * a)
            Kit.rect(el, tx, by, math.floor(roomW * math.max(0, math.min(100, entry.hp)) / 100), 3, Ui.color(entry.hpTone or "green"), a)
        end
        cy = cy + rowH
    end
    if most > 1 then Ch.scroll(el, x + w - 5, top, room * rowH, #model.rail, JP.railFirst, room, a) end
end

-- The person tabs: as the Companions tab draws its own (an ink strip, its tabs in caps), with ours.
function JP.drawTabs(el, view, model, x, y, w, a)
    local Ui, Ch, Kit = JP.parts()
    local u = Kit.fontH(UIFont.Small)
    local height = u + Ui.g(2)
    Kit.rect(el, x, y, w, height, Ui.color("ink"), 0.99 * a)
    Kit.rect(el, x, y + height - 1, w, 1, Ui.color("line"), a)
    local tx = x
    for _, t in ipairs(JP.tabs) do
        local label = string.upper(J.t(t.key))
        local tw = Kit.measure(UIFont.Small, label) + Ui.g(3)
        local r = { x = tx, y = y, w = tw, h = height, id = t.id }
        Ch.tab(el, tx, y, tw, height, label, model.tab == t.id or Ui.hovered(el, r), a, UIFont.Small)
        view.hit.tabs[#view.hit.tabs + 1] = r
        tx = tx + tw + 4
    end
    return height
end

-- The People section at x, y, w x h of the journal; false (and JP.can false from then on) when it couldn't be drawn.
function JP.draw(el, x, y, w, h, a)
    local ok, drawn, err = pcall(JP.drawNow, el, x, y, w, h, a)
    if ok and drawn ~= nil then return drawn end
    local Ui = JP.parts()
    if Ui ~= nil and JP.view ~= nil then pcall(Ui.unclip, el, JP.view) end
    JP.fail(ok and err or drawn)
    return false
end

function JP.drawNow(el, x, y, w, h, a)
    local Ui, _, Kit = JP.parts()
    if Ui == nil then return false end
    local view = JP.view
    if view == nil then
        view = Ui.newView()
        JP.view = view
    end
    view.hit = { rail = {}, tabs = {}, btns = {}, acts = {} }
    view.clipTop, view.clipBottom = nil, nil
    local model = JP.model()
    JP.lastModel = model
    local pad = Ui.g(2)
    local rw = math.max(Ui.g(22), math.min(Ui.g(30), math.floor(w * 0.26)))
    JP.drawRail(el, view, model, x, y, rw, h, a)
    local mx, mw = x + rw + pad, w - rw - pad * 2
    local my = y + Ui.g(1)
    if model.header == nil then
        JP.releasePortrait()
        Kit.text(el, model.pick or "", mx, my + pad, Ui.color("faint"), a, UIFont.Small)
        return true
    end
    local used = Ui.drawHeader(el, view, model, mx, my, mw, a, Ui.g(JP.portraitGrid))
    JP.syncPortrait(el, model, view.portraitRect)
    if JP.portraitShowing(el) then JP.coverSilhouette(el, view.portraitRect, a) end
    my = my + (tonumber(used) or 0) + Ui.g(1)
    my = my + JP.drawTabs(el, view, model, mx, my, mw, a) + Ui.g(1)
    local bottom = y + h - pad
    Ui.clip(el, view, mx, my, mw, bottom - my)
    local ok, err = pcall(Ui.drawLines, el, view, model, mx, my, mw - 8, bottom - my, a)
    Ui.unclip(el, view)
    if not ok then return nil, err end   -- (nil: failed, JP.draw falls back)
    return true
end

-- ---------------------------------------------------------------- the portrait (ISUI3DModel, as A-Life's companion window)
-- The header keeps a square for a portrait (CompanionSheetUi.drawHeader with a size: view.portraitRect, its silhouette
-- under it). While the picked person's body is loaded on this machine (W.findShell) a live model of them stands in it, a
-- child of the journal made once and given the body. It's given nothing (setCharacter(nil), hidden) when they're away or
-- unloaded, when nobody is picked, and on any frame the person view isn't drawn (another section or tab, the journal
-- closed): its prerender finds the header last drawn more than JP.portraitStaleMs ago (real time: a paused game still
-- switches sections), whichever of the two the game draws first in a frame. A body
-- the game reuses for someone else is never drawn as them (P.checkPortrait's checks), and a change of clothes gives the
-- model the body again (it copies what they wear when it's given a character).
JP.portrait = JP.portrait or nil   -- { model, parent, uid, shell, sig }
JP.portraitDrawnAt = nil
JP.portraitStaleMs = 500

function JP.portraitPrerender(model)
    if JP.portraitDrawnAt == nil or J.nowMs() - JP.portraitDrawnAt > JP.portraitStaleMs then
        JP.releasePortrait()
        return
    end
    J.call(model.javaObject, "setAnimate", false)
end

-- The body shown is still theirs: their uid on it, on a square, alive.
function JP.bodyStillTheirs(shell, uid)
    local _, data = J.call(shell, "getModData")
    local _, square = J.call(shell, "getCurrentSquare")
    local _, dead = J.call(shell, "isDead")
    return type(data) == "table" and data.ProjectALifeUID == uid and square ~= nil and dead ~= true
end

function JP.placePortrait(model, rect)
    J.call(model, "setX", rect.x)
    J.call(model, "setY", rect.y)
    J.call(model, "setWidth", rect.w)
    J.call(model, "setHeight", rect.h)
end

function JP.newPortrait(el, rect)
    local ok, made = pcall(function()
        local mdl = ISUI3DModel:new(rect.x, rect.y, rect.w, rect.h)
        mdl:initialise()
        el:addChild(mdl)
        mdl:setIsometric(false)
        mdl:setDirection(IsoDirections.S)
        mdl:setDoRandomExtAnimations(false)
        mdl:setState("idle")
        mdl:setZoom(10)
        mdl:setYOffset(-0.75)
        mdl.prerender = JP.portraitPrerender
        return mdl
    end)
    return ok and made or nil
end

-- Each frame the header is drawn: the model of the person picked in rect, or none. True when one shows.
function JP.syncPortrait(el, model, rect)
    local P, W = J.FactionPeople, FW()
    local cur = JP.portrait
    if cur ~= nil and cur.parent ~= el then JP.dropPortrait() cur = nil end   -- (a journal built again: the old one went with it)
    local uid = type(model) == "table" and model.uid or nil
    if rect == nil or uid == nil or model.away or type(ISUI3DModel) ~= "table" then JP.releasePortrait() return false end
    if cur ~= nil and cur.shell ~= nil and cur.uid == uid then
        if not JP.bodyStillTheirs(cur.shell, uid) then JP.releasePortrait() return false end
        local sig = P.dressSig(cur.shell)
        if sig ~= cur.sig then
            cur.sig = sig
            pcall(function() cur.model:setCharacter(cur.shell) end)
        end
        JP.placePortrait(cur.model, rect)
        J.call(cur.model, "setVisible", true)
        JP.portraitDrawnAt = J.nowMs()
        return true
    end
    if cur ~= nil and cur.shell ~= nil then JP.releasePortrait() cur = JP.portrait end   -- (someone else picked)
    local now = J.nowMs()
    if JP.lookedFor ~= nil and JP.lookedFor.uid == uid and now - JP.lookedFor.at < JP.portraitFindMs then return false end
    local shell = type(W.findShell) == "function" and W.findShell(uid) or nil
    if shell == nil or not JP.bodyStillTheirs(shell, uid) then
        JP.lookedFor = { uid = uid, at = now }
        return false
    end
    JP.lookedFor = nil
    local mdl = cur and cur.model or JP.newPortrait(el, rect)
    if mdl == nil then return false end
    JP.placePortrait(mdl, rect)
    local ok = pcall(function() mdl:setCharacter(shell) end)
    JP.portrait = { model = mdl, parent = el }
    if not ok then JP.releasePortrait() return false end
    J.call(mdl, "setVisible", true)
    JP.portrait.uid, JP.portrait.shell, JP.portrait.sig = uid, shell, P.dressSig(shell)
    JP.portraitDrawnAt = J.nowMs()
    return true
end

-- The header draws A-Life's plain figure in the square every time; with the model standing there it showed round them as
-- a box. Painted over in the square's own colour, its frame drawn again (CompanionSheetUi.drawSilhouette's "raised" fill
-- and drawHeader's "line" frame), while the model shows.
function JP.coverSilhouette(el, rect, a)
    local Ui, _, Kit = JP.parts()
    if Ui == nil or type(rect) ~= "table" then return false end
    Kit.rect(el, rect.x, rect.y, rect.w, rect.h, Ui.color("raised"), a)
    if type(Kit.frame) == "function" then Kit.frame(el, rect.x, rect.y, rect.w, rect.h, Ui.color("line"), a) end
    return true
end

-- A model with a body in it, a child of this journal (JournalTab's JT.under then draws the journal under its children).
function JP.portraitShowing(el)
    local cur = JP.portrait
    return cur ~= nil and cur.shell ~= nil and cur.parent == el
end

-- Hand the model nothing and hide it (it stays made, for the next person near).
function JP.releasePortrait()
    local cur = JP.portrait
    JP.lookedFor = nil
    if cur == nil then return end
    if cur.model ~= nil then
        pcall(function() cur.model:setCharacter(nil) end)
        J.call(cur.model, "setVisible", false)
    end
    JP.portrait = cur.model ~= nil and { model = cur.model, parent = cur.parent } or nil
end

-- Forget the model with the journal it was a child of.
function JP.dropPortrait()
    local cur = JP.portrait
    JP.releasePortrait()
    if cur ~= nil and cur.model ~= nil and cur.parent ~= nil then pcall(function() cur.parent:removeChild(cur.model) end) end
    JP.portrait = nil
end

-- ---------------------------------------------------------------- input
-- Pick someone on the rail: the window's list picks them (its menus act on the picked person), their sheet is made.
function JP.select(uid)
    local W = FW()
    local at = W.rowOf(uid)
    if at == nil then return false end
    W.list.selected = at
    W.updateButtons()
    W.showPerson()
    if JP.view then JP.view.first, JP.view.scroll = 1, 0 end
    return true
end

function JP.clearFilter()
    local W = FW()
    W.filter.base, W.filter.who = nil, "all"
    if type(W.clearSearch) == "function" then pcall(W.clearSearch) end
    if W.baseFilter then W.baseFilter.selected = 1 end
    if W.whoFilter then W.whoFilter.selected = 1 end
    local keep = W.selectedUid(W.list)
    W.fillPeople(keep, W.list.selected)
    W.updateButtons()
    W.showPerson()
    return true
end

-- Run a button: a menu it opens comes over the journal (W.raiseLater: the click raised the journal in this frame).
function JP.run(fn)
    local ok, menu = pcall(fn)
    if not ok then
        J.log("journal person view action failed: " .. tostring(menu))
        return false
    end
    if type(menu) == "table" then FW().raiseLater(menu) end
    return true
end

local function inside(r, x, y) return r ~= nil and x >= r.x and y >= r.y and x <= r.x + r.w and y <= r.y + r.h end

-- A click at x, y of the journal: an action (the filter line), a person on the rail, a tab, a button. True when one was hit.
function JP.click(el, x, y)
    local view = JP.view
    if view == nil or view.hit == nil then return false end
    for _, r in ipairs(view.hit.acts or {}) do
        if inside(r, x, y) and type(r.run) == "function" then JP.run(r.run) return true end
    end
    for _, r in ipairs(view.hit.rail or {}) do
        if inside(r, x, y) then JP.select(r.uid) return true end
    end
    for _, r in ipairs(view.hit.tabs or {}) do
        if inside(r, x, y) then
            JP.tab = r.id
            view.first, view.scroll = 1, 0
            return true
        end
    end
    for _, r in ipairs(view.hit.btns or {}) do
        if inside(r, x, y) and type(r.item) == "table" and type(r.item.run) == "function" then JP.run(r.item.run) return true end
    end
    return false
end

-- The wheel: over the rail it scrolls the people, elsewhere the lines (CompanionSheetUi.wheel, or by a line).
function JP.wheel(el, delta)
    local step = (tonumber(delta) or 0) > 0 and 1 or -1
    local _, mx = J.call(el, "getMouseX")
    local _, my = J.call(el, "getMouseY")
    if inside(JP.railBox, tonumber(mx) or -1, tonumber(my) or -1) then
        JP.railFirst = math.max(1, (JP.railFirst or 1) + step)
        return true
    end
    local Ui = JP.parts()
    local view = JP.view
    if view == nil then return false end
    if Ui ~= nil and type(Ui.wheel) == "function" then return Ui.wheel(view, delta) end
    view.first = math.max(1, (view.first or 1) + step)
    return true
end

return JP
