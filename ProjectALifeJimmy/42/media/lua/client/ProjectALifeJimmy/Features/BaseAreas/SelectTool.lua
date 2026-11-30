-- Drag-to-select for base grounds, like vanilla's animal zones: a bar at the top of the screen;
-- click and drag on the ground; the rectangle is highlighted as you drag (red when
-- too big or over someone else's base); let go to save. Existing bases are tinted
-- while it's open, and "Show bases" tints them any time:
--   grounds blue, Main green, Quarters orange, guard posts yellow, the body dump red; stores in
--   their first kind's colour: weapons purple, ammo pink, food green, medical cyan, tools grey,
--   materials brown.

require "ISUI/ISPanel"
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/StoreKinds"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Services/Style"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local UIFont = J.Chrome15.fonts   -- (A-Life 1.5: its text scale; the game's fonts on 1.4.6)

local Overlay = { on = false, colors = {
    grounds = { 0.2, 0.5, 1.0, 0.18 }, main = { 0.2, 0.9, 0.3, 0.30 }, quarters = { 1.0, 0.6, 0.1, 0.30 },
    post = { 1.0, 0.95, 0.1, 0.8 }, dump = { 0.9, 0.2, 0.2, 0.7 }, weapons = { 0.7, 0.35, 1.0, 0.75 }, materials = { 0.65, 0.45, 0.2, 0.8 },
    ammo = { 0.95, 0.5, 0.75, 0.75 }, food = { 0.55, 0.85, 0.2, 0.75 }, medical = { 0.3, 0.9, 0.9, 0.75 }, tools = { 0.6, 0.6, 0.65, 0.8 },
    clothing = { 0.95, 0.85, 0.55, 0.75 }, dropbox = { 1.0, 0.75, 0.2, 0.8 }, compost = { 0.45, 0.3, 0.15, 0.8 }, woodlot = { 0.15, 0.55, 0.15, 0.22 },
    ok = { 0.2, 0.6, 1.0, 0.45 }, bad = { 1.0, 0.1, 0.1, 0.45 }, cursor = { 1, 1, 1, 0.8 } } }
J.BaseOverlay = Overlay

-- How the game keeps a ground highlight (FBORenderAreaHighlights in the jar): addAreaHighlight stamps it with the UI's
-- render time (UIManager.uiRenderTimeMS), and every frame the world draws each highlight with the current stamp and drops
-- the rest. The stamp moves only when the UI renders, and the UI renders at its own rate (Options: UI render offscreen,
-- on by default, at the UI FPS), not every frame. So a highlight must be asked for exactly once per UI render, from
-- inside it (a window's or the tool's prerender, OnPreUIDraw / OnPostUIDraw): asked for on OnTick it lasts until the next
-- UI render, and each further tick before that adds another copy on top, so the tint keeps changing strength.
-- Overlay.frame counts UI renders; inside one, highlight() draws each tile and colour once, however many callers ask.
Overlay.frame, Overlay.inUI, Overlay.lit = 0, false, {}

local function highlight(playerNum, x1, y1, x2, y2, z, c)
    if Overlay.inUI then
        local key = table.concat({ playerNum, x1, y1, x2, y2, z, c[1], c[2], c[3], c[4] }, ",")
        if Overlay.lit[key] then return end
        Overlay.lit[key] = true
    end
    if type(addAreaHighlightForPlayer) == "function" then
        addAreaHighlightForPlayer(playerNum, x1, y1, x2 + 1, y2 + 1, z, c[1], c[2], c[3], c[4])
    elseif type(addAreaHighlight) == "function" then
        addAreaHighlight(x1, y1, x2 + 1, y2 + 1, z, c[1], c[2], c[3], c[4])
    end
end

Overlay.highlight = highlight

-- The tiles to tint near (px, py) on floor pz: { { x1, y1, x2, y2, z, color } }, built from the bases' data. Everything
-- within radius + Overlay.cacheTiles of that spot, so one list serves while the player stays within Overlay.cacheTiles.
function Overlay.tiles(px, py, pz, radius)
    local out = {}
    local reach = radius + Overlay.cacheTiles
    for _, area in ipairs(J.BaseAreas.list()) do
        if area.x2 >= px - reach and area.x1 <= px + reach and area.y2 >= py - reach and area.y1 <= py + reach then
            out[#out + 1] = { area.x1, area.y1, area.x2, area.y2, pz, Overlay.colors[area.role] or Overlay.colors.grounds }
        end
    end
    for _, base in pairs(J.BaseAreas.data().bases) do
        for _, zone in ipairs(J.BaseAreas.zonesOf(base)) do   -- (work zones: a woodlot)
            if zone.x2 >= px - reach and zone.x1 <= px + reach and zone.y2 >= py - reach and zone.y1 <= py + reach then
                out[#out + 1] = { zone.x1, zone.y1, zone.x2, zone.y2, pz, Overlay.colors[zone.kind] or Overlay.colors.grounds }
            end
        end
        if type(base.dump) == "table" then out[#out + 1] = { base.dump.x, base.dump.y, base.dump.x, base.dump.y, base.dump.z or 0, Overlay.colors.dump } end
        for _, st in ipairs(J.BaseAreas.storesOf(base)) do   -- each store in its first kind's colour
            if math.abs(st.x - px) <= reach and math.abs(st.y - py) <= reach then
                local color = Overlay.colors.weapons
                for _, k in ipairs(J.StoreKinds.order) do
                    if st.kinds[k] then color = Overlay.colors[k] or color break end
                end
                out[#out + 1] = { st.x, st.y, st.x, st.y, st.z or 0, color }
            end
        end
        for _, post in ipairs(base.posts or {}) do
            if math.abs(post.x - px) <= reach and math.abs(post.y - py) <= reach then
                out[#out + 1] = { post.x, post.y, post.x, post.y, post.z or 0, Overlay.colors.post }
            end
        end
    end
    return out
end

-- Tint every base area (and post) near the player. The game wants the tint asked for every frame, but the list of tiles
-- is kept (Overlay.cache) until the bases change (their events), the player moves Overlay.cacheTiles or changes floor,
-- the radius changes, or Overlay.cacheMs goes by (data that came without an event: a server's copy arriving).
Overlay.cacheTiles = 10
Overlay.cacheMs = 1000
function Overlay.draw(playerNum, player, radius)
    local px, py, pz = player:getX(), player:getY(), math.floor(player:getZ())
    radius = radius or 150
    local now = J.nowMs()
    local c = Overlay.cache
    if c == nil or c.pz ~= pz or c.radius ~= radius or math.abs(c.px - px) > Overlay.cacheTiles or math.abs(c.py - py) > Overlay.cacheTiles
            or now < c.at or now - c.at >= Overlay.cacheMs then
        c = { px = px, py = py, pz = pz, radius = radius, at = now, tiles = Overlay.tiles(px, py, pz, radius) }
        Overlay.cache = c
    end
    for _, t in ipairs(c.tiles) do highlight(playerNum, t[1], t[2], t[3], t[4], t[5], t[6]) end
    Overlay.drawnFrame = Overlay.frame
    J.emit("baseOverlayDraw", playerNum, player, radius)   -- other features' tiles (door and window markers)
end

-- A base changed: the next frame builds the list again.
J.on("baseAreasChanged", function() Overlay.cache = nil end)
J.on("basePostsChanged", function() Overlay.cache = nil end)

function Overlay.toggle()
    Overlay.on = not Overlay.on
end

-- A UI render starts (OnPreUIDraw: the game has just moved the stamp): a new frame, nothing lit yet.
function Overlay.frameStart()
    Overlay.frame = Overlay.frame + 1
    Overlay.inUI = true
    Overlay.lit = {}
end

-- A UI render ends (OnPostUIDraw, still inside it): Show bases tints the bases unless the Bases window or the tool
-- already did in this render (they draw their own, the same tiles). It runs while the game is paused too (no OnTick).
function Overlay.frameEnd()
    if Overlay.on and J.BaseSelectTool.instance == nil and Overlay.drawnFrame ~= Overlay.frame then
        local player = getSpecificPlayer(0)
        if player ~= nil then pcall(Overlay.draw, 0, player) end
    end
    Overlay.inUI = false
end

if Events ~= nil and Events.OnPreUIDraw and Events.OnPostUIDraw then
    Events.OnPreUIDraw.Add(function() Overlay.frameStart() end)
    Events.OnPostUIDraw.Add(function() Overlay.frameEnd() end)
end

-- ---------------------------------------------------------------- the tool
-- The placing bar (docs/base-manager.md): a slim bar at the top centre of the screen in A-Life's look - the title in
-- caps ("GUARD POSTS · FIRESTATION"), the hint, the tile under the mouse and why it can't take the part, a running
-- "+n added" for tools that stay open, and Done (Cancel for one click or a drag). Done, a right-click or Esc closes it
-- (and brings the Bases window back, when it hid for the tool). The ground highlights are as before.
local Tool = ISPanel:derive("ALifeJimmyBaseSelectTool")
J.BaseSelectTool = Tool

local PAD = 12
Tool.minW, Tool.top, Tool.margin = 640, 24, 40

local function fontH(font)
    local ok, h = pcall(function() return getTextManager():getFontHeight(font) end)
    return ok and tonumber(h) or 16
end

local function textW(font, text)
    local ok, w = pcall(function() return getTextManager():MeasureStringX(font, tostring(text)) end)
    return ok and tonumber(w) or #tostring(text) * 7
end

local function palette() return J.Style and J.Style.colors end
local C15 = J.Chrome15

-- Click-to-place (guard posts, the body dump, stores, buildings): the tile under the mouse
-- is highlighted in the thing's colour; a click calls onPick(player, x, y, z). keepOpen:
-- stay open for more until Done / Cancel or a right-click. opts (optional):
--   check(x, y, z)  nil when the tile is fine, else why not (tile shown red, clicks refused)
--   hint            the line under the title
--   count()         how many of the part the base has now (the bar shows the change since the tool opened)
function Tool.openPick(player, title, color, onPick, keepOpen, opts)
    local o = Tool.open(player, "pick", nil, nil, { title = title })
    o.pickTitle, o.pickColor, o.onPick, o.keepOpen = title, color, onPick, keepOpen
    o.check, o.hint = opts and opts.check, opts and opts.hint
    o.count = opts and opts.count
    if o.count then
        local ok, n = pcall(o.count)
        o.startCount = ok and tonumber(n) or nil
    end
    o.cancel:setTitle(keepOpen and J.t("IGUI_ALJ_Select_Done") or J.t("IGUI_ALJ_Select_Cancel"))
    ISWorldObjectContextMenu.disableWorldMenu = true   -- right-click finishes instead (close() turns it back on)
    o:fitBar()
    return o
end

-- The bar's metrics at this font: { small, medium, btnH, h }.
function Tool.metrics()
    local s, md = fontH(UIFont.Small), fontH(UIFont.Medium)
    local m = { small = s, medium = md, btnH = math.max(30, s + 14) }
    m.titleH = C15.on() and C15.headingH() or md   -- (A-Life 1.5: the title is its caps tag)
    m.h = PAD * 2 + m.titleH + 4 + s + 4 + s
    return m
end

-- The bar's width for its texts: at least Tool.minW, at most the screen less a margin; Done at its right.
function Tool.barWidth(title, hint, doneText, screenW)
    local m = Tool.metrics()
    local doneW = textW(UIFont.Small, doneText) + 32
    local countW = textW(UIFont.Small, J.t("IGUI_ALJ_Select_Added", 99)) + 16
    local titleW = textW(UIFont.Medium, title) + (C15.on() and C15.px(26) or 0)
    local need = math.max(titleW, textW(UIFont.Small, hint)) + PAD * 3 + countW + doneW + Tool.escW()
    return math.floor(math.max(Tool.minW, math.min(need, screenW - Tool.margin))), doneW, m
end

-- A-Life 1.5: the room its "Esc" key chip takes left of Done (0 on 1.4.6, which has none).
function Tool.escW()
    if not C15.on() then return 0 end
    return math.max(Tool.metrics().btnH, textW(UIFont.Small, J.t("IGUI_ALJ_Select_EscKey")) + C15.px(14)) + 8
end

-- mode: "create" (a new base; onDone(rect) asks for the name), "grounds" (add to baseId), "quarters" (a quarters area
-- for baseId: BaseAreas.drawnProblem, then the grounds' rules) or "patrol" (an area for a mission; no base rules). opts.title: the bar's title (else the mode's).
function Tool.open(player, mode, baseId, onDone, opts)
    if Tool.instance then Tool.instance:close() end
    local m = Tool.metrics()
    local sw = getCore():getScreenWidth()
    local w = math.min(Tool.minW, sw - Tool.margin)
    local o = ISPanel.new(Tool, sw / 2 - w / 2, Tool.top, w, m.h)
    o.player, o.playerNum, o.mode, o.baseId, o.onDone = player, player:getPlayerNum(), mode, baseId, onDone
    o.title = opts and opts.title
    o.zoneKind = opts and opts.zoneKind   -- ("zone": a work zone of this kind, BaseAreas.zoneProblem)
    if J.Style then J.Style.refresh() end
    local c = palette()
    o.backgroundColor = c and J.Style.rgba(c.window, J.Style.alpha.window) or { r = 0, g = 0, b = 0, a = 0.8 }
    o.borderColor = c and J.Style.rgba(c.windowEdge, 1) or { r = 0.4, g = 0.4, b = 0.4, a = 1 }
    o.moveWithMouse = true
    o:initialise()
    o:addToUIManager()
    J.call(o, "setWantKeyEvents", true)   -- Esc closes it (isKeyConsumed / onKeyRelease)
    Tool.instance = o
    o:fitBar()
    return o
end

function Tool:initialise()
    ISPanel.initialise(self)
    local m = Tool.metrics()
    self.cancel = ISButton:new(self.width - 90 - PAD, math.floor((self.height - m.btnH) / 2), 90, m.btnH, J.t("IGUI_ALJ_Select_Cancel"), self, Tool.onCancel)
    self.cancel:initialise()
    if J.Style then J.Style.button(self.cancel, true) end
    self:addChild(self.cancel)
end

-- The bar's title as shown: the tool's own, else the mode's; in caps, as A-Life's window titles.
function Tool:titleText()
    local title = self.mode == "pick" and self.pickTitle or self.title
        or self.mode == "create" and J.t("IGUI_ALJ_Select_NewBase") or self.mode == "patrol" and J.t("IGUI_ALJ_Select_Patrol")
        or J.t("IGUI_ALJ_Select_AddGrounds")
    return string.upper(tostring(title))
end

function Tool:hintText()
    if self.mode == "pick" then return self.hint or (self.keepOpen and J.t("IGUI_ALJ_Select_HintMany") or J.t("IGUI_ALJ_Select_HintOne")) end
    return J.t("IGUI_ALJ_Select_HintDrag")
end

-- The running count: "+2 added", "1 removed", or nil (no count, or no change yet).
function Tool:countText()
    if self.count == nil or self.startCount == nil then return nil end
    local ok, n = pcall(self.count)
    if not ok or tonumber(n) == nil then return nil end
    local d = n - self.startCount
    if d > 0 then return J.t("IGUI_ALJ_Select_Added", d), "good" end
    if d < 0 then return J.t("IGUI_ALJ_Select_Removed", -d), "muted" end
    return nil
end

-- Size the bar for its texts and put Done at its right.
function Tool:fitBar()
    local sw = getCore():getScreenWidth()
    local w, doneW, m = Tool.barWidth(self:titleText(), self:hintText(), self.cancel and self.cancel.title or "", sw)
    J.call(self, "setWidth", w)
    J.call(self, "setHeight", m.h)
    J.call(self, "setX", math.floor(sw / 2 - w / 2))
    J.call(self, "setY", Tool.top)
    if self.cancel then
        J.call(self.cancel, "setWidth", doneW)
        J.call(self.cancel, "setX", w - doneW - PAD)
        J.call(self.cancel, "setY", math.floor((m.h - m.btnH) / 2))
    end
end

-- Esc closes the bar like Done (the game's way: the element asks for the key, then gets its release).
function Tool:isKeyConsumed(key)
    return Keyboard ~= nil and key == Keyboard.KEY_ESCAPE
end

function Tool:onKeyRelease(key)
    if Keyboard ~= nil and key == Keyboard.KEY_ESCAPE then self:close() end
end

function Tool:close()
    ISWorldObjectContextMenu.disableWorldMenu = false
    self:setVisible(false)
    self:removeFromUIManager()
    if Tool.instance == self then Tool.instance = nil end
    local onClose = self.onClose
    self.onClose = nil
    if onClose then pcall(onClose) end
end

-- Why the tile can't be picked, or nil.
function Tool:pickProblem(x, y, z)
    if self.check == nil then return nil end
    local ok, why = pcall(self.check, x, y, z)
    if not ok then return nil end
    return why
end

function Tool:onCancel() self:close() end

function Tool:pick(screenX, screenY)
    local z = math.floor(self.player:getZ())
    local x = screenToIsoX(self.playerNum, screenX, screenY, z)
    local y = screenToIsoY(self.playerNum, screenX, screenY, z)
    return math.floor(x), math.floor(y), z
end

function Tool:rect()
    if self.sx == nil then return nil end
    local x1, x2 = math.min(self.sx, self.ex), math.max(self.sx, self.ex)
    local y1, y2 = math.min(self.sy, self.ey), math.max(self.sy, self.ey)
    return { x1 = x1, y1 = y1, x2 = x2, y2 = y2 }
end

-- nil when fine, else why not (shown in red).
function Tool:problem(r)
    local B = J.BaseAreas
    if self.mode == "zone" then
        local why = B.zoneProblem(B.base(self.baseId), self.zoneKind, r)
        return why ~= nil and B.explain(why) or nil
    end
    if self.mode == "quarters" then   -- a quarters area dragged out (BaseAreas.drawnProblem), not over another base
        local why = B.drawnProblem(B.base(self.baseId), r)
        if why ~= nil then return B.explain(why) end
    end
    if self.mode == "patrol" then   -- an area for residents to patrol: anywhere, up to 80 a side
        if r.x2 - r.x1 + 1 > 80 or r.y2 - r.y1 + 1 > 80 then return J.t("IGUI_ALJ_Select_TooBig", 80) end
        if r.x2 - r.x1 < 2 or r.y2 - r.y1 < 2 then return J.t("IGUI_ALJ_Select_TooSmall") end
        return nil
    end
    -- (the base's residents raise its largest side, BaseAreas.sideLimit; a new base has nobody yet)
    local admin = J.isAdminPlayer(self.player) == true
    local side = B.sideLimit(self.baseId ~= nil and B.base(self.baseId) or nil, admin)
    if r.x2 - r.x1 + 1 > side or r.y2 - r.y1 + 1 > side then
        return J.t(admin and "IGUI_ALJ_Select_TooBig" or "IGUI_ALJ_Select_TooBigBase", side)
    end
    if r.x2 - r.x1 < 1 or r.y2 - r.y1 < 1 then return J.t("IGUI_ALJ_Select_TooSmall") end
    for _, other in ipairs(B.list()) do
        if other.baseId ~= self.baseId and r.x1 <= other.x2 and r.x2 >= other.x1 and r.y1 <= other.y2 and r.y2 >= other.y1 then
            local base = B.base(other.baseId)
            return J.t("IGUI_ALJ_Select_Overlaps", tostring(base and base.name or J.t("IGUI_ALJ_Select_AnotherBase")))
        end
    end
    return nil
end

function Tool:onRightMouseDownOutside(x, y)
    if self.mode == "pick" then self:close() end
end

function Tool:onMouseDownOutside(x, y)
    if self.mode == "pick" then
        local px, py, pz = self:pick(getMouseX(), getMouseY())
        if self:pickProblem(px, py, pz) then return end
        local onPick, player, keep = self.onPick, self.player, self.keepOpen
        if not keep then self:close() end
        if onPick then onPick(player, px, py, pz) end
        return
    end
    if self.sx ~= nil then return end
    self.sx, self.sy = self:pick(getMouseX(), getMouseY())
    self.ex, self.ey = self.sx, self.sy
    ISWorldObjectContextMenu.disableWorldMenu = true
end

function Tool:onMouseMoveOutside(dx, dy)
    if self.mode == "pick" or self.sx == nil then return end
    self.ex, self.ey = self:pick(getMouseX(), getMouseY())
end

function Tool:onMouseUpOutside(x, y)
    if self.mode == "pick" or self.sx == nil then return end
    local r = self:rect()
    if self:problem(r) then
        self.sx = nil  -- start again
        ISWorldObjectContextMenu.disableWorldMenu = false
        return
    end
    local onDone, player = self.onDone, self.player
    self:close()
    if onDone then onDone(player, r) end
end

-- The bar's lines as drawn: { title, hint, status (the tile or the drag's size), problem, count, countColor, back (the
-- Esc note, when the Bases window hid for this tool) }. mx, my, mz: the tile under the mouse.
function Tool:lines(mx, my, mz)
    local out = { title = self:titleText(), hint = self:hintText() }
    if self.mode == "pick" then
        out.status = J.t("IGUI_ALJ_Select_Tile", mx, my, mz > 0 and J.t("IGUI_ALJ_Select_Floor", mz + 1) or "")
        out.problem = self:pickProblem(mx, my, mz)
    else
        local r = self:rect()
        if r then
            out.status = J.t("IGUI_ALJ_Select_Size", r.x2 - r.x1 + 1, r.y2 - r.y1 + 1)
            out.problem = self:problem(r)
        end
    end
    out.count, out.countColor = self:countText()
    if self.backNote then out.back = J.t("IGUI_ALJ_Select_EscBack") end
    return out
end

function Tool:prerender()
    if C15.on() and J.Style then J.Style.sync15() end   -- (A-Life 1.5: a theme picked while the bar is out)
    local a15 = C15.on() and C15.plate(self, 0, 0, self.width, self.height)   -- (A-Life 1.5: its plate)
    if not a15 then
        self:drawRect(0, 0, self.width, self.height, self.backgroundColor.a, self.backgroundColor.r, self.backgroundColor.g, self.backgroundColor.b)
        self:drawRectBorder(0, 0, self.width, self.height, self.borderColor.a, self.borderColor.r, self.borderColor.g, self.borderColor.b)
    end
    local c = palette() or { text = { 1, 1, 1 }, muted = { 0.8, 0.8, 0.8 }, dim = { 0.6, 0.6, 0.6 }, bad = { 1, 0.3, 0.3 }, good = { 0.5, 0.9, 0.5 } }
    local m = Tool.metrics()
    local mx, my, mz = self:pick(getMouseX(), getMouseY())
    local t = self:lines(mx, my, mz)
    local okX, cx = J.call(self.cancel, "getX")
    local right = (okX and tonumber(cx) or self.width) - PAD
    if a15 then   -- its caps tag for the title, its "Esc" key chip left of Done
        C15.heading(self, PAD, PAD, t.title)
        local _, cy = J.call(self.cancel, "getY")
        local left = C15.closeKey(self, right + PAD - 8, tonumber(cy) or PAD, m.btnH, J.t("IGUI_ALJ_Select_EscKey"))
        if tonumber(left) then right = left - PAD end
    else
        self:drawText(t.title, PAD, PAD, c.text[1], c.text[2], c.text[3], 1, UIFont.Medium)
    end
    local line = PAD + m.titleH + 4
    self:drawText(t.hint, PAD, line, c.muted[1], c.muted[2], c.muted[3], 1, UIFont.Small)
    line = line + m.small + 4
    local x = PAD
    if t.status then
        self:drawText(t.status, x, line, c.dim[1], c.dim[2], c.dim[3], 1, UIFont.Small)
        x = x + textW(UIFont.Small, t.status) + 12
    end
    if t.problem then self:drawText(t.problem, x, line, c.bad[1], c.bad[2], c.bad[3], 1, UIFont.Small)
    elseif t.back then self:drawText(t.back, x, line, c.dim[1], c.dim[2], c.dim[3], 1, UIFont.Small) end
    if t.count then
        local cc = c[t.countColor] or c.muted
        self:drawTextRight(t.count, right, math.floor((self.height - m.small) / 2), cc[1], cc[2], cc[3], 1, UIFont.Small)
    end
    pcall(Overlay.draw, self.playerNum, self.player)
    if self.mode == "pick" then
        local col = t.problem and Overlay.colors.bad or self.pickColor or Overlay.colors.cursor
        highlight(self.playerNum, mx, my, mx, my, mz, { col[1], col[2], col[3], 0.9 })
        return
    end
    highlight(self.playerNum, mx, my, mx, my, mz, Overlay.colors.cursor)
    local r = self:rect()
    if r then highlight(self.playerNum, r.x1, r.y1, r.x2, r.y2, mz, t.problem and Overlay.colors.bad or Overlay.colors.ok) end
end

return Tool
