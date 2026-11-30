require "ProjectALife/Companions/ALifeCompanionClient"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Kit"

ProjectALife = ProjectALife or {}

local Wheel = {
    MAX = 14,
    INNER = 76,
    OUTER = 158,
    ICON = 36,
    ICON_RADIUS = 119,
    SIZE = 520,
    OPACITY = 0.85,
    OPEN_MS = 140,
    CLOSE_MS = 120,
    HOLD_BLOCK_MS = 4000,
    MOVE_PX = 3,
    MIN_PERCENT = 70,
    MAX_PERCENT = 130,
    slices = {},
    page = 1,
    sel = nil,
    el = nil,
    sink = nil,
    faults = 0,
    keyMode = false,
    lastMouse = nil,
    closedAtMs = -1000000,
    heldBlock = false,
    qDown = false,
    metrics = { opened = 0, closed = 0, activated = 0, pages = 0 },
}
ProjectALife.OrderWheel = Wheel

Wheel.IMPACT = { hold = true, hold_there = true, wait = true, hold_fire = true, retreat = true, dismiss = true }

Wheel.DESC = {
    follow = "Walk with you at a normal distance", follow_close = "Stay right next to you", follow_loose = "Follow from further away",
    hold = "Stand guard where they are now", hold_there = "Go to the marked spot and guard it", wait = "Stay put and wait for you",
    come = "Walk over to you now", go_to = "Go to the marked spot and wait", regroup = "Everyone gathers around you",
    cover_me = "Follow and watch your back", watch_there = "Hold and watch the marked spot", take_cover = "Duck behind the nearest cover",
    retreat = "Break off the fight and fall back", melee_only = "Never use firearms", guns_needed = "Guns only when things get bad",
    guns_free = "Use firearms freely", guns_people = "Guns on people, melee on the infected", guns_infected = "Guns on the infected only",
    hold_fire = "Do not shoot until told", fire_free = "Shoot at will", attack_target = "Attack whatever is at the marked spot",
    stealth_on = "Sneak and keep quiet", stealth_off = "Move at a normal pace", pickup_on = "Collect the items they find",
    pickup_use = "Collect items and use what helps", pickup_off = "Leave items where they lie", light_on = "Switch their light on",
    light_off = "Switch their light off", eat_now = "Eat something right now", heal_self = "Bandage their own wounds",
    heal_me = "Treat your wounds", stack_door = "Line up beside the marked door", stack_clear = "Stack on the door, then clear the room",
    clear_building = "Sweep the marked building", breach = "Force the marked door open", dismiss = "Leave your group for good",
    balanced = "A normal mix of caution and force", careful = "Stay close and avoid fights", aggressive = "Press the fight and take loot",
    quiet = "Sneak, melee only, hold fire", ride_in = "Walk to your car and take a free seat",
    ride_out = "Leave the car and wait beside it",
    weapons = "How and when they use weapons", tactics = "Positioning, cover and movement", items = "Pickups, light, food and first aid",
    cqb = "Doors, breaching and clearing rooms", style = "Presets and parting ways",
    back = "Return to the main page", who = "Choose who receives your orders", sheet = "Stats, tasks, journal and gear",
    emotes = "Open the standard emote wheel", pickEveryone = "Orders go to the whole group", pickOne = "Give your orders to this companion",
    other = "Choose this entry",
}

Wheel.TITLES = { root = "Companion orders", who = "Who", hintRoot = "Pick an order, Esc closes", hintSub = "Click the centre to go back" }

function Wheel.client()
    return ProjectALife.CompanionClient
end

function Wheel.text(value)
    local client = Wheel.client()
    if client ~= nil and type(client.text) == "function" then return client.text(value) end
    return tostring(value)
end

function Wheel.nowMs()
    return ProjectALife.UI2Kit.now()
end

function Wheel.theme()
    return ProjectALife.UI2Theme
end

function Wheel.percent()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    local value = 100
    if type(vars) == "table" and vars.Wheel_Scale ~= nil then value = tonumber(vars.Wheel_Scale) or 100 end
    return math.max(Wheel.MIN_PERCENT, math.min(Wheel.MAX_PERCENT, value))
end

function Wheel.scale()
    return Wheel.percent() / 100
end

function Wheel.animated()
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) == "table" and vars.Wheel_Animated == false then return false end
    return ProjectALife.UI2Kit.animated() ~= false
end

function Wheel.joypad(playerNum)
    if type(JoypadState) ~= "table" or type(JoypadState.players) ~= "table" then return false end
    return JoypadState.players[(playerNum or 0) + 1] ~= nil
end

function Wheel.usable(owner)
    if type(ISUIElement) ~= "table" or type(ISUIElement.derive) ~= "function" then return false end
    local number = type(owner) == "table" and owner.playerNum or 0
    return not Wheel.joypad(number)
end

function Wheel.pages()
    local client = Wheel.client()
    local list = { { kind = "root" } }
    for _, row in ipairs(client.WHEEL) do
        if row.menu ~= nil then list[#list + 1] = { kind = "sub", menu = row.menu, label = row.label } end
    end
    if #client.rows > 1 then list[#list + 1] = { kind = "who" } end
    return list
end

function Wheel.pageOfMenu(menu)
    for index, page in ipairs(Wheel.pages()) do
        if page.kind == "sub" and page.menu == menu then return index end
    end
    return 1
end

function Wheel.pageOfWho()
    local list = Wheel.pages()
    for index, page in ipairs(list) do
        if page.kind == "who" then return index end
    end
    return 1
end

function Wheel.title()
    local page = Wheel.pages()[Wheel.page] or Wheel.pages()[1]
    if page.kind == "sub" then return Wheel.text(page.label) end
    if page.kind == "who" then return Wheel.text(Wheel.TITLES.who) end
    return Wheel.text(Wheel.TITLES.root)
end

function Wheel.hint()
    local page = Wheel.pages()[Wheel.page] or Wheel.pages()[1]
    if page.kind == "root" then return Wheel.text(Wheel.TITLES.hintRoot) end
    return Wheel.text(Wheel.TITLES.hintSub)
end

function Wheel.sinkClear(self)
    self.slices = {}
end

function Wheel.sinkAdd(self, label, texture, fn, a1, a2, a3, a4)
    self.slices[#self.slices + 1] = { label = label, texture = texture, fn = fn, a1 = a1, a2 = a2, a3 = a3, a4 = a4 }
end

function Wheel.newSink()
    return { slices = {}, clear = Wheel.sinkClear, addSlice = Wheel.sinkAdd }
end

function Wheel.kindOf(raw)
    local client = Wheel.client()
    local fn = raw.fn
    if fn == client.order then return "order", raw.a1 end
    if fn == client.preset then return "preset", raw.a1 end
    if fn == client.fillSub then return "group", raw.a1 end
    if fn == client.fillWheel then return "back", "back" end
    if fn == client.fillWho then return "who", "who" end
    if fn == client.pick then return "pick", raw.a1 end
    if fn == client.openEmotes then return "emotes", "emotes" end
    local sheet = ProjectALife.CompanionSheet
    if sheet ~= nil and fn == sheet.openFromWheel then return "sheet", "sheet" end
    return "other", "other"
end

function Wheel.describe(raw)
    local kind, id = Wheel.kindOf(raw)
    local key = id
    if kind == "pick" then key = raw.a1 == "all" and "pickEveryone" or "pickOne" end
    local slice = {
        label = tostring(raw.label), texture = raw.texture, fn = raw.fn, a1 = raw.a1, a2 = raw.a2, a3 = raw.a3, a4 = raw.a4,
        kind = kind, id = id, impact = (kind == "order" or kind == "preset") and Wheel.IMPACT[id] == true,
    }
    slice.desc = Wheel.text(Wheel.DESC[key] or Wheel.DESC.other)
    return slice
end

function Wheel.refresh()
    local sink = Wheel.sink
    if sink == nil then return false end
    local list, back = {}, nil
    for index, raw in ipairs(sink.slices) do
        local slice = Wheel.describe(raw)
        if index <= Wheel.MAX then list[index] = slice end
        if slice.kind == "back" then back = slice end
    end
    if #sink.slices > Wheel.MAX and back ~= nil then list[Wheel.MAX] = back end
    Wheel.slices = list
    Wheel.sel = nil
    Wheel.lastMouse = nil
    Wheel.metrics.pages = Wheel.metrics.pages + 1
    return true
end

Wheel.owner = { display = function() Wheel.refresh() end }

function Wheel.indexAt(dx, dy, count, inner, outer)
    if count == nil or count < 1 then return nil end
    local distance = math.sqrt(dx * dx + dy * dy)
    if distance < inner or distance > outer * 1.12 then return nil end
    local step = 2 * math.pi / count
    local angle = math.atan2(dx, -dy)
    if angle < 0 then angle = angle + 2 * math.pi end
    return math.floor((angle + step / 2) / step) % count + 1
end

function Wheel.geometry(el)
    local k = Wheel.scale() * (Wheel.zoom or 1)
    return {
        cx = (el ~= nil and el.width or Wheel.SIZE) / 2, cy = (el ~= nil and el.height or Wheel.SIZE) / 2, k = k,
        inner = Wheel.INNER * k, outer = Wheel.OUTER * k, iconR = Wheel.ICON_RADIUS * k, icon = Wheel.ICON * k,
    }
end

function Wheel.point(g, radius, angle)
    return g.cx + radius * math.sin(angle), g.cy - radius * math.cos(angle)
end

function Wheel.hoverAt(g, x, y)
    return Wheel.indexAt(x - g.cx, y - g.cy, #Wheel.slices, g.inner, g.outer)
end

function Wheel.pagerRects(g)
    local count = #Wheel.pages()
    local row = g.cy + g.outer + 20 * g.k
    local half = count * 7
    return {
        y = row, count = count, left = g.cx - half,
        prev = { x = g.cx - half - 34, y = row - 9, w = 26, h = 22 },
        next = { x = g.cx + half + 8, y = row - 9, w = 26, h = 22 },
    }
end

function Wheel.inside(rect, x, y)
    return x >= rect.x and x <= rect.x + rect.w and y >= rect.y and y <= rect.y + rect.h
end

function Wheel.wrap(index, count)
    local zero = index - 1
    return zero - math.floor(zero / count) * count + 1
end

function Wheel.goPage(index)
    local list = Wheel.pages()
    if #list < 2 then return false end
    index = Wheel.wrap(index, #list)
    local page = list[index]
    local client = Wheel.client()
    Wheel.page = index
    if page.kind == "root" then client.fillWheel(Wheel.owner)
    elseif page.kind == "who" then client.fillWho()
    else client.fillSub(page.menu) end
    return true
end

function Wheel.turn(step)
    return Wheel.goPage(Wheel.page + step)
end

function Wheel.run(slice)
    slice.fn(slice.a1, slice.a2, slice.a3, slice.a4)
end

function Wheel.activate(index)
    local slice = Wheel.slices[index]
    if slice == nil or Wheel.closingAt ~= nil then return false end
    Wheel.metrics.activated = Wheel.metrics.activated + 1
    local kind = slice.kind
    if kind == "group" then
        Wheel.page = Wheel.pageOfMenu(slice.a1)
        Wheel.run(slice)
    elseif kind == "back" or kind == "pick" then
        Wheel.page = 1
        Wheel.run(slice)
    elseif kind == "who" then
        Wheel.page = Wheel.pageOfWho()
        Wheel.run(slice)
    else
        Wheel.close(kind == "emotes" or kind == "sheet", false)
        Wheel.run(slice)
    end
    return true
end

function Wheel.centerClick()
    local page = Wheel.pages()[Wheel.page] or Wheel.pages()[1]
    if page.kind == "root" then return Wheel.close(false, false) end
    Wheel.page = 1
    Wheel.client().fillWheel(Wheel.owner)
    return true
end

function Wheel.click(x, y)
    local el = Wheel.el
    if el == nil or Wheel.closingAt ~= nil then return false end
    local g = Wheel.geometry(el)
    local rects = Wheel.pagerRects(g)
    if Wheel.inside(rects.prev, x, y) then return Wheel.turn(-1) end
    if Wheel.inside(rects.next, x, y) then return Wheel.turn(1) end
    local distance = math.sqrt((x - g.cx) ^ 2 + (y - g.cy) ^ 2)
    if distance < g.inner then return Wheel.centerClick() end
    local index = Wheel.hoverAt(g, x, y)
    if index ~= nil then return Wheel.activate(index) end
    return false
end

function Wheel.keyMap()
    if Wheel.keys ~= nil then return Wheel.keys end
    local keyboard = type(Keyboard) == "table" and Keyboard or {}
    local map = {}
    local function put(name, action, value)
        local code = keyboard[name]
        if code ~= nil then map[code] = { action = action, value = value } end
    end
    for digit = 1, 9 do
        put("KEY_" .. digit, "slice", digit)
        put("KEY_NUMPAD" .. digit, "slice", digit)
    end
    put("KEY_0", "slice", 10)
    put("KEY_NUMPAD0", "slice", 10)
    put("KEY_LEFT", "rotate", -1)
    put("KEY_UP", "rotate", -1)
    put("KEY_RIGHT", "rotate", 1)
    put("KEY_DOWN", "rotate", 1)
    put("KEY_RETURN", "confirm")
    put("KEY_NUMPADENTER", "confirm")
    put("KEY_ESCAPE", "close")
    put("KEY_PRIOR", "page", -1)
    put("KEY_NEXT", "page", 1)
    put("KEY_TAB", "page", 1)
    Wheel.keys = map
    return map
end

function Wheel.rotate(step)
    local count = #Wheel.slices
    if count < 1 then return false end
    if Wheel.sel == nil then
        Wheel.sel = step > 0 and 1 or count
    else
        Wheel.sel = Wheel.wrap(Wheel.sel + step, count)
    end
    return true
end

function Wheel.onKey(key)
    local entry = Wheel.keyMap()[key]
    if entry == nil or Wheel.el == nil or Wheel.closingAt ~= nil then return false end
    Wheel.keyMode = true
    if entry.action == "slice" then
        if Wheel.slices[entry.value] == nil then return true end
        Wheel.sel = entry.value
        Wheel.activate(entry.value)
    elseif entry.action == "rotate" then
        Wheel.rotate(entry.value)
    elseif entry.action == "confirm" then
        if Wheel.sel ~= nil then Wheel.activate(Wheel.sel) end
    elseif entry.action == "close" then
        Wheel.close(false, true)
    elseif entry.action == "page" then
        Wheel.turn(entry.value)
    end
    return true
end

function Wheel.isEmoteKey(key)
    if type(getCore) ~= "function" or type(KeybindId) ~= "table" or KeybindId.EMOTE == nil then return false end
    local core = getCore()
    return core ~= nil and core:isKey(KeybindId.EMOTE, key) == true
end

function Wheel.keyToggle()
    if type(getCore) ~= "function" then return false end
    local core = getCore()
    return core ~= nil and type(core.getOptionRadialMenuKeyToggle) == "function" and core:getOptionRadialMenuKeyToggle() == true
end

function Wheel.onKeyPress(key)
    return Wheel.onKey(key)
end

function Wheel.onKeyRelease(key)
    if not Wheel.isEmoteKey(key) then return false end
    Wheel.qDown = false
    Wheel.heldBlock = false
    if Wheel.el ~= nil and not Wheel.keyToggle() then
        Wheel.close(false, false)
        return true
    end
    return false
end

function Wheel.ease(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

function Wheel.phase(now)
    if not Wheel.animated() then return 1, 1 end
    local t
    if Wheel.closingAt ~= nil then
        t = 1 - (now - Wheel.closingAt) / Wheel.CLOSE_MS
    else
        t = (now - (Wheel.openedAt or now)) / Wheel.OPEN_MS
    end
    local e = Wheel.ease(t)
    return 0.88 + 0.12 * e, e
end

function Wheel.center(playerNum)
    local core = type(getCore) == "function" and getCore() or nil
    local x, y, w, h = 0, 0, core ~= nil and core:getScreenWidth() or 1024, core ~= nil and core:getScreenHeight() or 768
    if type(getPlayerScreenLeft) == "function" then
        x, y = getPlayerScreenLeft(playerNum), getPlayerScreenTop(playerNum)
        w, h = getPlayerScreenWidth(playerNum), getPlayerScreenHeight(playerNum)
    end
    return x + w / 2, y + h / 2
end

function Wheel.open(owner)
    local now = Wheel.nowMs()
    if Wheel.el ~= nil then return true end
    if Wheel.heldBlock and now - Wheel.closedAtMs < Wheel.HOLD_BLOCK_MS then return true end
    local class = Wheel.class()
    local client = Wheel.client()
    if class == nil or client == nil then return false end
    local number = type(owner) == "table" and owner.playerNum or 0
    local cx, cy = Wheel.center(number)
    local el = class:new(cx - Wheel.SIZE / 2, cy - Wheel.SIZE / 2, Wheel.SIZE, Wheel.SIZE)
    el:initialise()
    Wheel.sink = Wheel.newSink()
    client.sink = Wheel.sink
    Wheel.page = 1
    Wheel.keyMode = false
    Wheel.closingAt = nil
    Wheel.zoom = 1
    Wheel.faults = 0
    Wheel.openedAt = now
    if not client.fillWheel(Wheel.owner) then
        client.sink = nil
        Wheel.sink = nil
        return false
    end
    el:setWantKeyEvents(true)
    el:addToUIManager()
    el:setVisible(true)
    el:bringToTop()
    Wheel.el = el
    Wheel.metrics.opened = Wheel.metrics.opened + 1
    return true
end

function Wheel.finish()
    local el = Wheel.el
    local client = Wheel.client()
    Wheel.el = nil
    Wheel.sink = nil
    Wheel.slices = {}
    Wheel.closingAt = nil
    Wheel.sel = nil
    if client ~= nil then client.sink = nil end
    if el ~= nil then
        el:setVisible(false)
        el:removeFromUIManager()
    end
end

function Wheel.close(immediate, byKey)
    if Wheel.el == nil then return false end
    local client = Wheel.client()
    if client ~= nil then client.sink = nil end
    Wheel.sink = nil
    Wheel.closedAtMs = Wheel.nowMs()
    Wheel.heldBlock = Wheel.qDown == true
    Wheel.metrics.closed = Wheel.metrics.closed + 1
    if immediate or not Wheel.animated() then
        Wheel.finish()
    elseif Wheel.closingAt == nil then
        Wheel.closingAt = Wheel.nowMs()
    end
    return true
end

function Wheel.active()
    return Wheel.el ~= nil
end

function Wheel.stateOrder()
    local client = Wheel.client()
    local rows = client.rows
    local found = nil
    if client.target ~= "all" then
        for _, row in ipairs(rows) do
            if row.uid == client.target then found = row end
        end
    end
    found = found or rows[1]
    return found ~= nil and found.order or nil
end

function Wheel.whoTag()
    local client = Wheel.client()
    if #client.rows < 2 then return nil end
    return Wheel.text("Who: ") .. client.targetLabel()
end

function Wheel.quad(el, x1, y1, x2, y2, x3, y3, x4, y4, c, a)
    el:drawPolygon(nil, x1, y1, x2, y2, x3, y3, x4, y4, c.r, c.g, c.b, a)
end

function Wheel.wedge(el, g, a0, a1, rin, rout, c, a)
    local parts = math.max(1, math.ceil((a1 - a0) / 0.18))
    for part = 0, parts - 1 do
        local s0 = a0 + (a1 - a0) * part / parts
        local s1 = a0 + (a1 - a0) * (part + 1) / parts
        local x1, y1 = Wheel.point(g, rin, s0)
        local x2, y2 = Wheel.point(g, rout, s0)
        local x3, y3 = Wheel.point(g, rout, s1)
        local x4, y4 = Wheel.point(g, rin, s1)
        Wheel.quad(el, x1, y1, x2, y2, x3, y3, x4, y4, c, a)
    end
end

function Wheel.disc(el, g, radius, c, a)
    for part = 0, 15 do
        local s0, s1 = part * math.pi / 8, (part + 1) * math.pi / 8
        local x1, y1 = Wheel.point(g, radius, s0)
        local x2, y2 = Wheel.point(g, radius, s1)
        Wheel.quad(el, g.cx, g.cy, x1, y1, x2, y2, g.cx, g.cy, c, a)
    end
end

function Wheel.drawIcon(el, texture, x, y, box, c, a)
    if texture == nil then return false end
    el:drawTextureScaledAspect(texture, x - box / 2, y - box / 2, box, box, a, c.r, c.g, c.b)
    return true
end

function Wheel.updateHover(el, g)
    local mx, my = el:getMouseX(), el:getMouseY()
    local last = Wheel.lastMouse
    local moved = last == nil or math.abs(mx - last.x) > Wheel.MOVE_PX or math.abs(my - last.y) > Wheel.MOVE_PX
    if moved then
        if last ~= nil and Wheel.keyMode then Wheel.keyMode = false end
        if not Wheel.keyMode then Wheel.sel = Wheel.hoverAt(g, mx, my) end
        Wheel.lastMouse = { x = mx, y = my }
    end
end

function Wheel.paintCenter(el, g, alpha)
    local Kit, T = ProjectALife.UI2Kit, Wheel.theme()
    local slice = Wheel.sel ~= nil and Wheel.slices[Wheel.sel] or nil
    local name = slice ~= nil and slice.label or Wheel.title()
    local desc = slice ~= nil and slice.desc or Wheel.hint()
    local width = g.inner * 1.64
    local nameFont = g.k < 0.9 and UIFont.Small or UIFont.Medium
    local nameLines = Kit.wrap(nameFont, name, width)
    local descLines = Kit.wrap(UIFont.Small, desc, width)
    while #nameLines > 2 do table.remove(nameLines) end
    while #descLines > 3 do table.remove(descLines) end
    local nameH, descH = Kit.fontH(nameFont), Kit.fontH(UIFont.Small)
    local total = #nameLines * nameH + 4 + #descLines * descH
    local y = g.cy - total / 2
    local nameColor = slice ~= nil and T.color("accent") or T.color("text")
    for _, line in ipairs(nameLines) do
        Kit.shadowCentre(el, Kit.fit(nameFont, line, width), g.cx, y, nameColor, alpha, nameFont)
        y = y + nameH
    end
    y = y + 4
    for _, line in ipairs(descLines) do
        Kit.shadowCentre(el, Kit.fit(UIFont.Small, line, width), g.cx, y, T.color("dim"), alpha, UIFont.Small)
        y = y + descH
    end
end

function Wheel.paintPager(el, g, alpha)
    local Kit, T = ProjectALife.UI2Kit, Wheel.theme()
    local rects = Wheel.pagerRects(g)
    local mx, my = el:getMouseX(), el:getMouseY()
    for index = 1, rects.count do
        local color = index == Wheel.page and T.color("accent") or T.color("faint")
        Kit.rect(el, rects.left + (index - 1) * 14, rects.y - 3, 7, 7, color, alpha)
    end
    local prevColor = Wheel.inside(rects.prev, mx, my) and T.color("accent") or T.color("dim")
    local nextColor = Wheel.inside(rects.next, mx, my) and T.color("accent") or T.color("dim")
    Kit.chevron(el, rects.prev.x + 9, rects.y - 5, 5, "left", prevColor, alpha)
    Kit.chevron(el, rects.next.x + 9, rects.y - 5, 5, "right", nextColor, alpha)
    Kit.shadowCentre(el, Wheel.page .. "/" .. rects.count, rects.next.x + rects.next.w + 16, rects.y - 7, T.color("faint"), alpha, UIFont.Small)
end

function Wheel.paintRim(el, g, alpha)
    local Kit, T = ProjectALife.UI2Kit, Wheel.theme()
    local tag = Wheel.whoTag()
    if tag ~= nil then
        local width = Kit.measure(UIFont.Small, tag) + 18
        local y = g.cy - g.outer - 34 * g.k
        ProjectALife.UI2Chrome.tagFrame(el, g.cx - width / 2, y, width, 22, 8, T.color("optKeyEdge"), T.color("optPlate"), alpha)
        Kit.shadowCentre(el, tag, g.cx, y + 3, T.color("text"), alpha, UIFont.Small)
    end
    local client = Wheel.client()
    local state = Wheel.stateOrder()
    local texture = state ~= nil and client.iconFor(state) or nil
    if texture ~= nil then
        local x, y = Wheel.point(g, g.outer + 22 * g.k, math.pi / 4)
        Wheel.disc2(el, x, y, 16 * g.k, T.color("panel"), alpha * 0.9)
        Wheel.drawIcon(el, texture, x, y, 22 * g.k, T.color("accent"), alpha)
    end
end

function Wheel.disc2(el, x, y, radius, c, a)
    local g = { cx = x, cy = y }
    Wheel.disc(el, g, radius, c, a)
end

function Wheel.paint(el)
    local now = Wheel.nowMs()
    if Wheel.closingAt ~= nil and (not Wheel.animated() or now - Wheel.closingAt >= Wheel.CLOSE_MS) then
        Wheel.finish()
        return
    end
    local zoom, fade = Wheel.phase(now)
    Wheel.zoom = zoom
    local alpha = fade * Wheel.OPACITY
    local T = Wheel.theme()
    local g = Wheel.geometry(el)
    if Wheel.closingAt == nil then Wheel.updateHover(el, g) end
    local count = #Wheel.slices
    if count < 1 then return end
    local step = 2 * math.pi / count
    local gap = 0.02
    local base = T.color("panel")
    local lit = T.mix(T.color("raised"), T.color("accent"), 0.22)
    for index = 1, count do
        local mid = (index - 1) * step
        local hot = index == Wheel.sel
        Wheel.wedge(el, g, mid - step / 2 + gap, mid + step / 2 - gap, g.inner, g.outer, hot and lit or base, hot and alpha or alpha * 0.82)
        if hot then Wheel.wedge(el, g, mid - step / 2 + gap, mid + step / 2 - gap, g.outer, g.outer + 3 * g.k, T.color("accent"), alpha) end
    end
    Wheel.disc(el, g, g.inner - 5 * g.k, T.color("ink"), alpha * 0.92)
    for index = 1, count do
        local slice = Wheel.slices[index]
        local x, y = Wheel.point(g, g.iconR, (index - 1) * step)
        local hot = index == Wheel.sel
        local drawn = Wheel.drawIcon(el, slice.texture, x, y, g.icon, hot and T.color("accent") or T.color("dim"), alpha)
        if not drawn then ProjectALife.UI2Kit.shadowCentre(el, string.sub(slice.label, 1, 3), x, y - 7, T.color("dim"), alpha, UIFont.Small) end
        if slice.impact then ProjectALife.UI2Kit.diamond(el, x + g.icon / 2 - 2, y - g.icon / 2 + 2, 3, T.color("amber"), alpha) end
        if index <= 10 then
            local bx, by = Wheel.point(g, g.inner + 10 * g.k, (index - 1) * step)
            ProjectALife.UI2Kit.shadowCentre(el, tostring(index % 10), bx, by - 6, T.color("faint"), alpha * 0.9, UIFont.Small)
        end
    end
    Wheel.paintCenter(el, g, alpha)
    Wheel.paintPager(el, g, alpha)
    Wheel.paintRim(el, g, alpha)
end

function Wheel.render(self)
    if Wheel.el ~= self then return end
    local ok, err = pcall(Wheel.paint, self)
    if not ok then
        Wheel.faults = Wheel.faults + 1
        print("[ALIFE-WHEEL] paint failed: " .. string.sub(tostring(err), 1, 160))
        if Wheel.faults >= 3 then Wheel.close(true, false) end
    end
end

function Wheel.noop() end

function Wheel.onMouseDown(self, x, y)
    Wheel.click(x, y)
    return true
end

function Wheel.onMouseUp(self, x, y)
    return true
end

function Wheel.onRightMouseDown(self, x, y)
    Wheel.close(false, false)
    return true
end

function Wheel.onRightMouseUp(self, x, y)
    return true
end

function Wheel.onOutside(self, x, y)
    if Wheel.el == self then Wheel.close(false, false) end
end

function Wheel.onMouseWheel(self, delta)
    Wheel.turn(delta > 0 and 1 or -1)
    return true
end

function Wheel.isKeyConsumed(self, key)
    return Wheel.keyMap()[key] ~= nil
end

function Wheel.elKeyPress(self, key)
    Wheel.onKeyPress(key)
end

function Wheel.elKeyRelease(self, key)
    Wheel.onKeyRelease(key)
end

function Wheel.globalPress(key)
    if not Wheel.isEmoteKey(key) then return end
    Wheel.qDown = true
    if Wheel.el ~= nil and Wheel.keyToggle() then Wheel.close(false, false) end
end

function Wheel.class()
    if Wheel.Element ~= nil then return Wheel.Element end
    if type(ISUIElement) ~= "table" or type(ISUIElement.derive) ~= "function" then return nil end
    local class = ISUIElement:derive("ALifeOrderWheel")
    class.prerender = Wheel.noop
    class.render = Wheel.render
    class.onMouseDown = Wheel.onMouseDown
    class.onMouseUp = Wheel.onMouseUp
    class.onRightMouseDown = Wheel.onRightMouseDown
    class.onRightMouseUp = Wheel.onRightMouseUp
    class.onMouseDownOutside = Wheel.onOutside
    class.onRightMouseDownOutside = Wheel.onOutside
    class.onMouseWheel = Wheel.onMouseWheel
    class.isKeyConsumed = Wheel.isKeyConsumed
    class.onKeyPress = Wheel.elKeyPress
    class.onKeyRelease = Wheel.elKeyRelease
    Wheel.Element = class
    return class
end

if type(Events) == "table" then
    if Events.OnKeyStartPressed ~= nil then Events.OnKeyStartPressed.Add(Wheel.globalPress) end
    if Events.OnKeyPressed ~= nil then Events.OnKeyPressed.Add(Wheel.onKeyRelease) end
end

return Wheel
