require "ISUI/ISCollapsableWindow"
require "ISUI/ISTextEntryBox"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/Admin/ALifeAdminConsole"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Hud"

ProjectALife = ProjectALife or {}

local Q = { window = nil, opened = 0, spawned = 0, failures = 0 }
ProjectALife.UI2QuickSpawn = Q

Q.stances = {
    { id = "profile", label = "Faction" }, { id = "friendly", label = "Friendly" }, { id = "neutral", label = "Neutral" },
    { id = "careful", label = "Careful" }, { id = "hostile", label = "Hostile" },
}
Q.modes = {
    { id = "roam", label = "Roam" }, { id = "patrol", label = "Patrol" }, { id = "guard", label = "Guard" },
    { id = "camp", label = "Camp" }, { id = "hunt", label = "Hunt" },
}
Q.places = {
    { id = "spot", label = "Cursor" }, { id = "me", label = "Me" }, { id = "ahead", label = "30 ahead" },
}
Q.listRows = 7

function Q.text(s, vars) return ProjectALife.Text.ui(s, vars) end
function Q.kit() return ProjectALife.UI2Kit end
function Q.theme() return ProjectALife.UI2Theme end
function Q.console() return ProjectALife.AdminConsole end

function Q.groupSize()
    local options = ProjectALife.Options
    if options ~= nil and type(options.quickGroupSize) == "function" then return options.quickGroupSize() end
    return 3
end

function Q.groupCap()
    local options = ProjectALife.Options
    if options ~= nil and type(options.groupCap) == "function" then return options.groupCap() end
    return ProjectALife.SpawnPlan.LIMITS.count
end

function Q.newSpec()
    local spec = ProjectALife.SpawnPlan.defaultSpec()
    spec.pool = "any"
    spec.count = Q.groupSize()
    return spec
end

Q.spec = Q.spec or nil
Q.place = Q.place or "spot"

function Q.factionRows(query)
    local rows = {}
    local words = ProjectALife.AdminActions.words(query)
    for _, row in ipairs(Q.console().factions.rows) do
        local text = string.lower(tostring(row.name) .. " " .. tostring(row.id) .. " " .. tostring(row.relation or ""))
        local match = row.visitorOnly ~= true
        for _, word in ipairs(words) do
            if string.find(text, word, 1, true) == nil then match = false end
        end
        if match then rows[#rows + 1] = row end
    end
    return rows
end

function Q.buildSpec(win)
    local plan = ProjectALife.SpawnPlan
    local spec = plan.copySpec(Q.spec)
    spec.kind = "squad"
    spec.quick = true
    if Q.place == "spot" and win.target ~= nil then
        spec.where, spec.x, spec.y, spec.z = "coords", win.target.x, win.target.y, win.target.z
    elseif Q.place == "ahead" then
        spec.where, spec.distance, spec.heading = "player", 30, "ahead"
    else
        spec.where, spec.distance = "player", 0
    end
    return spec
end

function Q.ready()
    local spec = Q.spec
    if ProjectALife.SpawnPlan.pool(spec.pool) ~= nil then
        return #ProjectALife.SpawnPlan.poolCandidates(Q.console().factions.rows, spec.pool) > 0
    end
    return type(spec.factionId) == "string" and spec.factionId ~= ""
end

function Q.spawn(win)
    if not Q.ready() then return end
    local built = Q.console().spawn(win.playerNum, Q.buildSpec(win))
    if type(built) == "table" and built.ok == true then
        Q.spawned = Q.spawned + 1
        win.flashAt = Q.kit().now()
    else
        Q.failures = Q.failures + 1
    end
end

function Q.moreOptions(win)
    local console = Q.console()
    local state = console.player(win.playerNum)
    state.spec = ProjectALife.SpawnPlan.normalize(Q.buildSpec(win))
    local playerNum = win.playerNum
    win:close()
    console.open(playerNum, { tab = "spawn" })
    console.markDirty(playerNum)
    local window = console.current(playerNum)
    if window ~= nil and type(window.refreshSpawn) == "function" then window:refreshSpawn() end
end

Q.Window = ISCollapsableWindow:derive("ALifeUI2QuickSpawn")

function Q.Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    self:setResizable(false)
    self.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    self.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    self.ui, self.hit, self.scroll = {}, {}, 0
    self:setTitle(Q.text("Spawn"))
    local entry = ISTextEntryBox:new("", 0, 0, 100, Q.kit().fontH(UIFont.Small) + 10)
    entry:initialise()
    entry:instantiate()
    entry.backgroundColor = Q.kit().T.rgba("black", 0.7)
    entry.borderColor = Q.kit().T.rgba("optKeyEdge", 0.6)
    if type(entry.setPlaceholderText) == "function" then entry:setPlaceholderText(Q.text("Search factions")) end
    entry.onTextChangeFunction = Q.onSearch
    entry.target = self
    self:addChild(entry)
    self.search = entry
end

function Q.onSearch(win, entry)
    win.query = entry:getText()
    win.scroll = 0
end

function Q.Window:prerender()
end

function Q.Window:render()
    local ok, err = pcall(Q.draw, self)
    if not ok and self.failedOnce ~= true then
        self.failedOnce = true
        print("[ALIFE-UI2] quick spawn failed: " .. string.sub(tostring(err), 1, 160))
    end
end

function Q.pills(win, x, y, w, items, current, kind, a)
    local Kit, T, Ch = Q.kit(), Q.theme(), ProjectALife.UI2Chrome
    local K = T.skin("tools")
    local u = Kit.fontH(UIFont.Small)
    local h = u + Ch.px(10)
    local mx, my = win:getMouseX(), win:getMouseY()
    local gap = Ch.px(6)
    local px, py = x, y
    for _, item in ipairs(items) do
        local label = Q.text(item.label)
        local tw = Ch.boldWidth(UIFont.Small, label)
        local pw = tw + Ch.px(24)
        if px + pw > x + w and px > x then px, py = x, py + h + gap end
        local on = item.id == current
        local hot = mx >= px and mx <= px + pw and my >= py and my <= py + h
        local cut = math.max(3, math.floor(h / 3))
        local tc = item.color or K.text
        if on then
            Ch.cutBR(win, px, py, pw, h, cut, item.color or K.optSelect, 0.97 * a)
            Kit.rect(win, px, py, pw, 1, K.optLight, 0.22 * a)
            tc = K.optOnSelect
        else
            Ch.tagFrame(win, px, py, pw, h, cut, item.color or K.line, K.optPlate, (hot and 1 or 0.8) * a)
            if hot then Kit.rect(win, px + 1, py + 1, pw - 2, h - 2, K.optLight, 0.07 * a) end
        end
        Ch.boldText(win, label, px + math.floor((pw - tw) / 2), py + math.floor((h - u) / 2), tc, a, UIFont.Small)
        win.hit.pills[#win.hit.pills + 1] = { x = px, y = py, w = pw, h = h, kind = kind, id = item.id }
        px = px + pw + gap
    end
    return py + h
end

function Q.label(win, text, x, y, a)
    local Kit, T = Q.kit(), Q.theme()
    local K = T.skin("tools")
    ProjectALife.UI2Chrome.boldText(win, Q.text(text), x, y, K.dim, a, UIFont.Small)
end

function Q.draw(win)
    local Kit, T = Q.kit(), Q.theme()
    local K = T.skin("tools")
    local Ch = ProjectALife.UI2Chrome
    local console = Q.console()
    Kit.tick(win.ui)
    local w, h = win.width, win.height
    local u, large = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Large)
    local a = ProjectALife.TalkUi.opacity() * Kit.anim(win.ui, "intro", 1, 0.8, 0)
    local pad = ProjectALife.UI2Chrome.px(20)
    local spec = Q.spec
    win.hit = { pills = {}, rows = {} }
    Ch.window(win, 0, 0, w, h, a)
    local headW, headH = Ch.heading(win, pad, pad, Q.text("SPAWN"), a, UIFont.Medium)
    local keyH = u + Ch.px(8)
    local closeX, closeW = Ch.closeKey(win, w - pad, pad + math.floor((headH - keyH) / 2), keyH, "Esc", a)
    win.hit.close = { x = closeX, y = pad, w = closeW, h = headH }
    local where = win.target ~= nil and (tostring(win.target.x) .. ", " .. tostring(win.target.y)) or Q.text("here")
    Kit.text(win, Kit.fit(UIFont.Small, where, closeX - pad - headW - Ch.px(24)), pad + headW + Ch.px(14), pad + math.floor((headH - u) / 2), K.dim, a)

    local y = pad + headH + Ch.px(14)
    Q.label(win, "WHO", pad, y, a)
    if ProjectALife.SpawnPlan.pool(spec.pool) ~= nil then
        local found = #ProjectALife.SpawnPlan.poolCandidates(console.factions.rows, spec.pool)
        Kit.textRight(win, Q.text("random of {n}", { n = found }), w - pad, y, K.faint, a)
    end
    y = y + u + 4
    local pools = {}
    for _, pool in ipairs(ProjectALife.SpawnPlan.POOLS) do
        if #ProjectALife.SpawnPlan.poolCandidates(console.factions.rows, pool.id) > 0 then
            pools[#pools + 1] = { id = pool.id, label = pool.label, color = pool.relations ~= nil and T.stanceColor(pool.id) or nil }
        end
    end
    y = Q.pills(win, pad, y, w - pad * 2, pools, spec.pool, "pool", a) + 8

    local entryH = u + 10
    win.search:setX(pad)
    win.search:setY(y)
    win.search:setWidth(w - pad * 2)
    win.search:setHeight(entryH)
    y = y + entryH + 6

    local rows = Q.factionRows(win.query or "")
    local inPool = nil
    if ProjectALife.SpawnPlan.pool(spec.pool) ~= nil then
        inPool = {}
        for _, row in ipairs(ProjectALife.SpawnPlan.poolCandidates(rows, spec.pool)) do inPool[row.id] = true end
    end
    local rowH = u + 10
    local listH = rowH * Q.listRows
    win.list = { x = pad, y = y, w = w - pad * 2, h = listH, rowH = rowH, count = #rows }
    win.scroll = math.max(0, math.min(win.scroll or 0, #rows - Q.listRows))
    Kit.rect(win, pad, y, w - pad * 2, listH, K.black, 0.35 * a)
    if #rows == 0 then
        local empty = #console.factions.rows == 0 and "Loading factions from the server" or "No faction matches"
        local tone, busy, lines = K.faint, false, nil
        local States = ProjectALife.UIStates
        if #console.factions.rows == 0 and States ~= nil and States.active() then
            local role
            lines, role, busy = States.factionLine(console, win.playerNum, w - pad * 2 - 20)
            tone = K[role]
        end
        local drawn = 1
        if lines ~= nil then
            drawn = #lines
            for index = 1, drawn do Kit.text(win, lines[index], pad + 10, y + 6 + (index - 1) * (u + 2), tone, a) end
        else
            Kit.text(win, Kit.fit(UIFont.Small, Q.text(empty), w - pad * 2 - 20), pad + 10, y + 6, tone, a)
        end
        if busy then States.bar(win, pad + 10, y + 6 + drawn * (u + 2) + 4, w - pad * 2 - 20, 3, nil, "normal") end
    end
    for offset = 0, Q.listRows - 1 do
        local row = rows[win.scroll + offset + 1]
        if row == nil then break end
        local ry = y + offset * rowH
        local on = spec.pool == nil and spec.factionId == row.id
        Ch.rowSoft(win, pad, ry, w - pad * 2 - Ch.px(8), rowH, on and 2 or 0, a)
        local out = inPool ~= nil and inPool[row.id] ~= true
        local ra = out and a * 0.45 or a
        local sc = T.stanceColor(row.relation == "allied" and "friendly" or row.relation)
        Kit.rect(win, pad + 10, ry + math.floor(rowH / 2) - 3, 6, 6, sc, ra)
        local detail = tostring(row.relation or "neutral") .. "  " .. tostring(row.count or "?")
        local dw = Kit.measure(UIFont.Small, detail)
        local nameColor = on and K.text or ((inPool ~= nil and not out) and K.text or (row.open == false and K.faint or K.dim))
        Kit.text(win, Kit.fit(UIFont.Small, tostring(row.name), w - pad * 2 - dw - 48), pad + 24, ry + 5, nameColor, ra)
        Kit.textRight(win, detail, w - pad - 10, ry + 5, K.faint, ra)
        win.hit.rows[#win.hit.rows + 1] = { x = pad, y = ry, w = w - pad * 2, h = rowH, id = row.id }
    end
    Ch.scroll(win, w - pad - 2, y, listH, #rows, win.scroll + 1, Q.listRows, a)
    y = y + listH + 14

    local labelW = math.max(Kit.measure(UIFont.Small, Q.text("HOW MANY")), Kit.measure(UIFont.Small, Q.text("BEHAVIOUR"))) + 18
    local fx, fw = pad + labelW, w - pad * 2 - labelW
    Q.label(win, "HOW MANY", pad, y + 5, a)
    local bh = u + 10
    local mxq, myq = win:getMouseX(), win:getMouseY()
    Ch.button(win, fx, y, bh, bh, "-", "ghost", mxq >= fx and mxq <= fx + bh and myq >= y and myq <= y + bh, a, UIFont.Small)
    win.hit.less = { x = fx, y = y, w = bh, h = bh }
    Kit.text(win, tostring(spec.count), fx + bh + 14, y + 5, K.text, a)
    local plusX = fx + bh + 14 + Kit.measure(UIFont.Small, "88") + 10
    local hint = Q.text("default {n}", { n = Q.groupSize() })
    Kit.text(win, hint, plusX + bh + 12, y + 5, K.faint, a)
    Ch.button(win, plusX, y, bh, bh, "+", "ghost", mxq >= plusX and mxq <= plusX + bh and myq >= y and myq <= y + bh, a, UIFont.Small)
    win.hit.more = { x = plusX, y = y, w = bh, h = bh }
    y = y + bh + 10
    Q.label(win, "STANCE", pad, y + 5, a)
    local stances = {}
    for _, item in ipairs(Q.stances) do
        stances[#stances + 1] = { id = item.id, label = item.label, color = item.id ~= "profile" and T.stanceColor(item.id) or nil }
    end
    y = Q.pills(win, fx, y, fw, stances, spec.stance, "stance", a) + 8
    Q.label(win, "BEHAVIOUR", pad, y + 5, a)
    y = Q.pills(win, fx, y, fw, Q.modes, spec.mode, "mode", a) + 8
    Q.label(win, "WHERE", pad, y + 5, a)
    local places = {}
    for _, item in ipairs(Q.places) do
        if item.id ~= "spot" or win.target ~= nil then places[#places + 1] = item end
    end
    y = Q.pills(win, fx, y, fw, places, Q.place, "place", a) + 16

    local ready = Q.ready()
    local flash = win.flashAt ~= nil and math.max(0, 1 - (Kit.now() - win.flashAt) / 600) or 0
    local spawnLabel = Q.text("Spawn")
    local sw = math.max(140, Kit.measure(UIFont.Medium, spawnLabel) + 48)
    local sh = Kit.fontH(UIFont.Medium) + 14
    local hotSpawn = ready and mxq >= pad and mxq <= pad + sw and myq >= y and myq <= y + sh
    Ch.button(win, pad, y, sw, sh, spawnLabel, flash > 0.3 and "warm" or "primary", hotSpawn, a, UIFont.Medium, not ready)
    local enterW = math.max(u + Ch.px(8), Ch.boldWidth(UIFont.Small, "Enter") + Ch.px(14))
    Ch.closeKey(win, pad + sw + 8 + enterW, y + math.floor((sh - u - Ch.px(8)) / 2), u + Ch.px(8), "Enter", a * 0.8)
    win.hit.spawn = ready and { x = pad, y = y, w = sw, h = sh } or nil
    local undoLabel = Q.text("Undo")
    local uw = Kit.measure(UIFont.Small, undoLabel) + 24
    local ux = pad + sw + 8 + Kit.measure(UIFont.Small, "Enter") + 30
    local uy = y + math.floor((sh - bh) / 2)
    Ch.button(win, ux, uy, uw, bh, undoLabel, "ghost", mxq >= ux and mxq <= ux + uw and myq >= uy and myq <= uy + bh, a, UIFont.Small)
    win.hit.undo = { x = ux, y = y, w = uw, h = sh }
    local moreLabel = Q.text("More")
    local mw = Kit.measure(UIFont.Small, moreLabel)
    Kit.text(win, moreLabel, w - pad - mw, y + math.floor((sh - u) / 2), K.optCyan, a)
    Kit.rect(win, w - pad - mw, y + math.floor((sh - u) / 2) + u + 1, mw, 1, K.optCyan, 0.5 * a)
    win.hit.options = { x = w - pad - mw - 4, y = y, w = mw + 8, h = sh }
    y = y + sh + 10

    local state = console.player(win.playerNum)
    local message = state.message
    if message ~= nil and message ~= "" then
        local c = state.messageSeverity == "error" and K.red or (state.messageSeverity == "warning" and K.amber or K.dim)
        Kit.text(win, Kit.fit(UIFont.Small, message, w - pad * 2), pad, y, c, a)
    end
    win.contentBottom = y + u + pad
end

function Q.Window:onMouseDown(x, y)
    local inside = function(r) return r ~= nil and x >= r.x and y >= r.y and x <= r.x + r.w and y <= r.y + r.h end
    local spec = Q.spec
    if inside(self.hit.close) then self:close(); return true end
    for _, pill in ipairs(self.hit.pills or {}) do
        if inside(pill) then
            if pill.kind == "pool" then spec.pool, spec.factionId = pill.id, nil
            elseif pill.kind == "stance" then spec.stance = pill.id
            elseif pill.kind == "mode" then spec.mode = pill.id
            elseif pill.kind == "place" then Q.place = pill.id end
            return true
        end
    end
    for _, row in ipairs(self.hit.rows or {}) do
        if inside(row) then spec.factionId, spec.pool = row.id, nil; return true end
    end
    if inside(self.hit.less) then spec.count = math.max(1, (spec.count or 3) - 1); return true end
    if inside(self.hit.more) then spec.count = math.min(Q.groupCap(), (spec.count or 3) + 1); return true end
    if inside(self.hit.spawn) then Q.spawn(self); return true end
    if inside(self.hit.undo) then Q.console().undo(self.playerNum); return true end
    if inside(self.hit.options) then Q.moreOptions(self); return true end
    return ISCollapsableWindow.onMouseDown(self, x, y)
end

function Q.Window:onMouseWheel(delta)
    local list = self.list
    if list == nil then return false end
    self.scroll = math.max(0, math.min((self.scroll or 0) + (delta > 0 and 2 or -2), list.count - Q.listRows))
    return true
end

function Q.Window:isKeyConsumed(key)
    return Keyboard ~= nil and (key == Keyboard.KEY_ESCAPE or key == Keyboard.KEY_RETURN)
end

function Q.Window:onKeyRelease(key)
    if Keyboard == nil then return end
    if key == Keyboard.KEY_ESCAPE then self:close()
    elseif key == Keyboard.KEY_RETURN then Q.spawn(self) end
end

function Q.Window:update()
    ISCollapsableWindow.update(self)
    local bottom = self.contentBottom
    if bottom ~= nil and math.abs(bottom - self.height) > 2 then
        self:setY(self:getY() + math.floor((self.height - bottom) / 2))
        self:setHeight(bottom)
    end
end

function Q.Window:close()
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    if Q.window == self then Q.window = nil end
end

function Q.open(playerNum, square)
    local console = Q.console()
    playerNum = playerNum or 0
    if not console.allowed(playerNum) then return nil, "not_allowed" end
    if Q.window ~= nil then Q.window:close() end
    Q.spec = Q.spec or Q.newSpec()
    local sw, sh = ProjectALife.UI2Hud.screen()
    local px = ProjectALife.TalkUi.px
    local w = math.min(math.max(px(460), math.min(px(560), px(math.floor(sw * 0.34)))), sw - 40)
    local h = math.min(sh - 40, 640)
    local win = Q.Window:new(math.floor((sw - w) / 2), math.floor((sh - h) / 2), w, h)
    win.playerNum = playerNum
    win.target = console.squarePosition(square)
    if win.target == nil and Q.place == "spot" then Q.place = "me" end
    if win.target ~= nil then Q.place = "spot" end
    win:initialise()
    win:setWantKeyEvents(true)
    win:addToUIManager()
    if ProjectALife.UIPos ~= nil then ProjectALife.UIPos.attach(win, "quickSpawn") end
    Q.window = win
    Q.opened = Q.opened + 1
    console.requestFactions(playerNum, false)
    return win
end

return Q
