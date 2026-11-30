require "ISUI/ISCollapsableWindow"
require "ISUI/ISTextEntryBox"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/Admin/ALifeAdminConsole"
require "ProjectALife/Admin/ALifeGmClient"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Hud"
require "ProjectALife/UI2/ALifeUI2QuickSpawn"

ProjectALife = ProjectALife or {}

local G = { window = nil, opened = 0, spawned = 0, failures = 0, picked = 0, logged = 0 }
ProjectALife.UI2GmSpawn = G

G.listRows = 7
G.spec = G.spec or nil

function G.text(s, vars) return ProjectALife.Text.ui(s, vars) end
function G.kit() return ProjectALife.UI2Kit end
function G.theme() return ProjectALife.UI2Theme end
function G.console() return ProjectALife.AdminConsole end
function G.quick() return ProjectALife.UI2QuickSpawn end

function G.label(win, text, x, y, a)
    ProjectALife.UI2Chrome.boldText(win, text, x, y, G.theme().c.dim, a, UIFont.Small)
end

function G.newSpec()
    return { factionId = nil, count = 3, role = "none", stance = "profile", behaviour = "hold" }
end

function G.roles()
    return {
        { id = "none", label = ProjectALife.Text.ui("Squad") }, { id = "leader", label = ProjectALife.Text.ui("Leader") },
        { id = "medic", label = ProjectALife.Text.ui("Medic") }, { id = "sniper", label = ProjectALife.Text.ui("Marksman") },
        { id = "gunner", label = ProjectALife.Text.ui("Gunner") },
        { id = "juggernaut", label = ProjectALife.Text.ui("Juggernaut") },
    }
end

function G.behaviours()
    return {
        { id = "hold", label = ProjectALife.Text.ui("Hold position") }, { id = "patrol", label = ProjectALife.Text.ui("Patrol") },
        { id = "roam", label = ProjectALife.Text.ui("Roam") }, { id = "camp", label = ProjectALife.Text.ui("Camp") }, { id = "hunt", label = ProjectALife.Text.ui("Hunt") },
    }
end

function G.stances()
    local T = G.theme()
    return {
        { id = "profile", label = ProjectALife.Text.ui("Faction") },
        { id = "friendly", label = ProjectALife.Text.ui("Friendly"), color = T.stanceColor("friendly") },
        { id = "neutral", label = ProjectALife.Text.ui("Neutral"), color = T.stanceColor("neutral") },
        { id = "careful", label = ProjectALife.Text.ui("Careful"), color = T.stanceColor("careful") },
        { id = "hostile", label = ProjectALife.Text.ui("Hostile"), color = T.stanceColor("hostile") },
    }
end

function G.targetLabel(win)
    local mark = ProjectALife.GmClient.markTarget()
    if mark ~= nil then return ProjectALife.Text.ui("Mark M{n}", { n = mark.n }) end
    if win.target ~= nil then return tostring(win.target.x) .. ", " .. tostring(win.target.y) end
    return ProjectALife.Text.ui("here")
end

function G.ready()
    local spec = G.spec
    return type(spec.factionId) == "string" and spec.factionId ~= ""
end

function G.factionName(id)
    for _, row in ipairs(G.console().factions.rows) do
        if row.id == id then return tostring(row.name) end
    end
    return tostring(id)
end

function G.spawn(win)
    if not G.ready() then return end
    if win.mode == "faction" then
        ProjectALife.GmClient.placeFaction = G.spec.factionId
        G.picked = G.picked + 1
        win:close()
        return
    end
    local client = ProjectALife.GmClient
    local target = win.target
    local mark = client.markTarget()
    if mark ~= nil then target = mark end
    if target == nil then
        client.say(win.playerNum, ProjectALife.Text.ui("No tile to spawn on"))
        G.failures = G.failures + 1
        return
    end
    local mine = G.spec
    local count = math.max(1, math.min(ProjectALife.GmData.caps.spawnCount, mine.count or 3))
    local entry = client.logSpawn(win.playerNum, target, mark, { factionId = mine.factionId, count = count, role = mine.role,
        stance = mine.stance, behaviour = mine.behaviour }, G.factionName(mine.factionId))
    if entry ~= nil then
        G.logged = G.logged + 1
        win.flashAt = G.kit().now()
    else
        G.failures = G.failures + 1
    end
end

function G.specFromEntry(entry)
    local plan = ProjectALife.SpawnPlan
    local spec = plan.copySpec(plan.defaultSpec())
    spec.kind, spec.pool, spec.factionId = "squad", nil, entry.faction
    spec.count = math.max(1, math.min(ProjectALife.GmData.caps.spawnCount, entry.count or 3))
    spec.stance = entry.stance or "profile"
    spec.mode = entry.behaviour == "hold" and "guard" or (entry.behaviour or "guard")
    spec.adv = {}
    if entry.role ~= nil and entry.role ~= "none" then spec.adv.role = entry.role end
    if entry.behaviour == "hold" then spec.adv.stationary = true end
    spec.where, spec.x, spec.y, spec.z = "coords", entry.x, entry.y, entry.z
    return spec
end

function G.runEntry(playerNum, entry)
    local client = ProjectALife.GmClient
    if not client.execOn() then return false end
    local spec = G.specFromEntry(entry)
    local built = G.console().spawn(playerNum, spec)
    if type(built) == "table" and built.ok == true then
        G.spawned = G.spawned + 1
        client.pending[built.requestId] = { playerNum = playerNum, factionId = entry.faction,
            name = entry.factionName or entry.faction, count = spec.count }
        return true
    end
    G.failures = G.failures + 1
    return false
end

G.Window = ISCollapsableWindow:derive("ALifeUI2GmSpawn")

function G.Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    self:setResizable(false)
    self.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    self.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    self.ui, self.hit, self.scroll = {}, {}, 0
    self:setTitle(ProjectALife.Text.ui("GM spawn"))
    local entry = ISTextEntryBox:new("", 0, 0, 100, G.kit().fontH(UIFont.Small) + 10)
    entry:initialise()
    entry:instantiate()
    entry.backgroundColor = G.kit().T.rgba("black", 0.7)
    entry.borderColor = G.kit().T.rgba("optKeyEdge", 0.6)
    if type(entry.setPlaceholderText) == "function" then entry:setPlaceholderText(ProjectALife.Text.ui("Search factions")) end
    entry.onTextChangeFunction = G.onSearch
    entry.target = self
    self:addChild(entry)
    self.search = entry
end

function G.onSearch(win, entry)
    win.query = entry:getText()
    win.scroll = 0
end

function G.Window:prerender()
end

function G.Window:render()
    local ok, err = pcall(G.draw, self)
    if not ok and self.failedOnce ~= true then
        self.failedOnce = true
        print("[ALIFE-UI2] gm spawn failed: " .. string.sub(tostring(err), 1, 160))
    end
end

function G.draw(win)
    local Kit, T, Ch, Q = G.kit(), G.theme(), ProjectALife.UI2Chrome, G.quick()
    local K = T.skin("tools")
    local console = G.console()
    Kit.tick(win.ui)
    local w, h = win.width, win.height
    local u = Kit.fontH(UIFont.Small)
    local a = ProjectALife.TalkUi.opacity() * Kit.anim(win.ui, "intro", 1, 0.8, 0)
    local pad = Ch.px(20)
    local spec = G.spec
    win.hit = { pills = {}, rows = {} }
    Ch.window(win, 0, 0, w, h, a)
    local title = win.mode == "faction" and ProjectALife.Text.ui("GM FACTION") or ProjectALife.Text.ui("GM SPAWN PLAN")
    local headW, headH = Ch.heading(win, pad, pad, title, a, UIFont.Medium)
    local keyH = u + Ch.px(8)
    local closeX, closeW = Ch.closeKey(win, w - pad, pad + math.floor((headH - keyH) / 2), keyH, "Esc", a)
    win.hit.close = { x = closeX, y = pad, w = closeW, h = headH }
    Kit.text(win, Kit.fit(UIFont.Small, G.targetLabel(win), closeX - pad - headW - Ch.px(24)), pad + headW + Ch.px(14),
        pad + math.floor((headH - u) / 2), K.dim, a)

    local y = pad + headH + Ch.px(14)
    G.label(win, ProjectALife.Text.ui("WHO"), pad, y, a)
    y = y + u + 4
    local entryH = u + 10
    win.search:setX(pad)
    win.search:setY(y)
    win.search:setWidth(w - pad * 2)
    win.search:setHeight(entryH)
    y = y + entryH + 6

    local rows = Q.factionRows(win.query or "")
    local rowH = u + 10
    local listH = rowH * G.listRows
    win.list = { x = pad, y = y, w = w - pad * 2, h = listH, rowH = rowH, count = #rows }
    win.scroll = math.max(0, math.min(win.scroll or 0, #rows - G.listRows))
    Kit.rect(win, pad, y, w - pad * 2, listH, K.black, 0.35 * a)
    if #rows == 0 then
        local empty = #console.factions.rows == 0 and ProjectALife.Text.ui("Loading factions from the server") or ProjectALife.Text.ui("No faction matches")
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
            Kit.text(win, Kit.fit(UIFont.Small, empty, w - pad * 2 - 20), pad + 10, y + 6, tone, a)
        end
        if busy then States.bar(win, pad + 10, y + 6 + drawn * (u + 2) + 4, w - pad * 2 - 20, 3, nil, "normal") end
    end
    for offset = 0, G.listRows - 1 do
        local row = rows[win.scroll + offset + 1]
        if row == nil then break end
        local ry = y + offset * rowH
        local on = spec.factionId == row.id
        Ch.rowSoft(win, pad, ry, w - pad * 2 - Ch.px(8), rowH, on and 2 or 0, a)
        local sc = T.stanceColor(row.relation == "allied" and "friendly" or row.relation)
        Kit.rect(win, pad + 10, ry + math.floor(rowH / 2) - 3, 6, 6, sc, a)
        local detail = tostring(row.relation or "neutral") .. "  " .. tostring(row.count or "?")
        local dw = Kit.measure(UIFont.Small, detail)
        Kit.text(win, Kit.fit(UIFont.Small, tostring(row.name), w - pad * 2 - dw - 48), pad + 24, ry + 5,
            on and K.text or K.dim, a)
        Kit.textRight(win, detail, w - pad - 10, ry + 5, K.faint, a)
        win.hit.rows[#win.hit.rows + 1] = { x = pad, y = ry, w = w - pad * 2, h = rowH, id = row.id }
    end
    Ch.scroll(win, w - pad - 2, y, listH, #rows, win.scroll + 1, G.listRows, a)
    y = y + listH + 14

    local mx, my = win:getMouseX(), win:getMouseY()
    local bh = u + 10
    if win.mode ~= "faction" then
        local labelW = Kit.measure(UIFont.Small, ProjectALife.Text.ui("BEHAVIOUR")) + 18
        local fx, fw = pad + labelW, w - pad * 2 - labelW
        G.label(win, ProjectALife.Text.ui("HOW MANY"), pad, y + 5, a)
        Ch.button(win, fx, y, bh, bh, "-", "ghost", mx >= fx and mx <= fx + bh and my >= y and my <= y + bh, a, UIFont.Small)
        win.hit.less = { x = fx, y = y, w = bh, h = bh }
        Kit.text(win, tostring(spec.count), fx + bh + 14, y + 5, K.text, a)
        local plusX = fx + bh + 14 + Kit.measure(UIFont.Small, "88") + 10
        Ch.button(win, plusX, y, bh, bh, "+", "ghost", mx >= plusX and mx <= plusX + bh and my >= y and my <= y + bh, a, UIFont.Small)
        win.hit.more = { x = plusX, y = y, w = bh, h = bh }
        Kit.text(win, ProjectALife.Text.ui("max {n}", { n = ProjectALife.GmData.caps.spawnCount }), plusX + bh + 14, y + 5, K.faint, a)
        y = y + bh + 10
        G.label(win, ProjectALife.Text.ui("WHO IS IT"), pad, y + 5, a)
        y = Q.pills(win, fx, y, fw, G.roles(), spec.role, "role", a) + 8
        G.label(win, ProjectALife.Text.ui("STANCE"), pad, y + 5, a)
        y = Q.pills(win, fx, y, fw, G.stances(), spec.stance, "stance", a) + 8
        G.label(win, ProjectALife.Text.ui("BEHAVIOUR"), pad, y + 5, a)
        y = Q.pills(win, fx, y, fw, G.behaviours(), spec.behaviour, "behave", a) + 16
    end

    local ready = G.ready()
    local flash = win.flashAt ~= nil and math.max(0, 1 - (Kit.now() - win.flashAt) / 600) or 0
    local label = win.mode == "faction" and ProjectALife.Text.ui("Use faction") or ProjectALife.Text.ui("Log it")
    local sw = math.max(140, Kit.measure(UIFont.Medium, label) + 48)
    local sh = Kit.fontH(UIFont.Medium) + 14
    local hot = ready and mx >= pad and mx <= pad + sw and my >= y and my <= y + sh
    Ch.button(win, pad, y, sw, sh, label, flash > 0.3 and "warm" or "primary", hot, a, UIFont.Medium, not ready)
    win.hit.spawn = ready and { x = pad, y = y, w = sw, h = sh } or nil
    y = y + sh + 10
    local state = console.player(win.playerNum)
    local message = state.message
    if win.mode ~= "faction" and message ~= nil and message ~= "" then
        local c = state.messageSeverity == "error" and K.red or K.dim
        Kit.text(win, Kit.fit(UIFont.Small, message, w - pad * 2), pad, y, c, a)
    end
    win.contentBottom = y + u + pad
end

function G.Window:onMouseDown(x, y)
    local inside = function(r) return r ~= nil and x >= r.x and y >= r.y and x <= r.x + r.w and y <= r.y + r.h end
    local spec = G.spec
    if inside(self.hit.close) then self:close(); return true end
    for _, pill in ipairs(self.hit.pills or {}) do
        if inside(pill) then
            if pill.kind == "role" then spec.role = pill.id
            elseif pill.kind == "stance" then spec.stance = pill.id
            elseif pill.kind == "behave" then spec.behaviour = pill.id end
            return true
        end
    end
    for _, row in ipairs(self.hit.rows or {}) do
        if inside(row) then spec.factionId = row.id; return true end
    end
    local cap = ProjectALife.GmData.caps.spawnCount
    if inside(self.hit.less) then spec.count = math.max(1, (spec.count or 3) - 1); return true end
    if inside(self.hit.more) then spec.count = math.min(cap, (spec.count or 3) + 1); return true end
    if inside(self.hit.spawn) then G.spawn(self); return true end
    return ISCollapsableWindow.onMouseDown(self, x, y)
end

function G.Window:onMouseWheel(delta)
    local list = self.list
    if list == nil then return false end
    self.scroll = math.max(0, math.min((self.scroll or 0) + (delta > 0 and 2 or -2), list.count - G.listRows))
    return true
end

function G.Window:isKeyConsumed(key)
    return Keyboard ~= nil and (key == Keyboard.KEY_ESCAPE or key == Keyboard.KEY_RETURN)
end

function G.Window:onKeyRelease(key)
    if Keyboard == nil then return end
    if key == Keyboard.KEY_ESCAPE then self:close()
    elseif key == Keyboard.KEY_RETURN then G.spawn(self) end
end

function G.Window:update()
    ISCollapsableWindow.update(self)
    local bottom = self.contentBottom
    if bottom ~= nil and math.abs(bottom - self.height) > 2 then
        self:setY(self:getY() + math.floor((self.height - bottom) / 2))
        self:setHeight(bottom)
    end
end

function G.Window:close()
    ISCollapsableWindow.close(self)
    self:removeFromUIManager()
    if G.window == self then G.window = nil end
end

function G.open(playerNum, square, mode)
    local console = G.console()
    playerNum = playerNum or 0
    if not console.allowed(playerNum) then return nil, "not_allowed" end
    if not ProjectALife.GmClient.on() then return nil, "gm_off" end
    if G.window ~= nil then G.window:close() end
    G.spec = G.spec or G.newSpec()
    local sw, sh = ProjectALife.UI2Hud.screen()
    local px = ProjectALife.TalkUi.px
    local w = math.min(math.max(px(460), math.min(px(560), px(math.floor(sw * 0.34)))), sw - 40)
    local h = math.min(sh - 40, 640)
    local win = G.Window:new(math.floor((sw - w) / 2), math.floor((sh - h) / 2), w, h)
    win.playerNum = playerNum
    win.mode = mode == "faction" and "faction" or "spawn"
    win.target = console.squarePosition(square)
    win:initialise()
    win:setWantKeyEvents(true)
    win:addToUIManager()
    if ProjectALife.UIPos ~= nil then ProjectALife.UIPos.attach(win, "gmSpawn") end
    G.window = win
    G.opened = G.opened + 1
    console.requestFactions(playerNum, false)
    return win
end

return G
