-- NPC tags: hover the mouse over an A-Life NPC to see a label above their head:
--   [TAG] Name     the faction's tag (its initials) and their name, coloured by how they
--                  feel about you: red hostile, orange wary, white neutral, green friendly,
--                  blue allied
--   skull          in front, for anyone hostile to you (the game's skull icon), or attacking you or
--                  your people whatever their faction's standing (NpcSafety.attacking)
-- Each part has its own sandbox switch (NpcTags_Names, NpcTags_Factions, NpcTags_Hostile). On A-Life 1.4 someone who
-- hasn't told you their name is "Stranger" (J.strangerTo), and with its mystery mode on has no faction tag either.
-- Other features may add lines under it through J.tagLines: functions (record, player,
-- shell) -> { text, color, spot } or nil; a spot is highlighted on the ground while hovered.
-- The box follows A-Life 1.4's speech bubbles: dark fill, thin grey border, a bar on the left in the stance colour, and
-- A-Life's talk opacity. While the NPC's own bubble is up (it shows their name) our label stays hidden.
-- Drawn by one small label that follows the NPC and never takes the mouse. It runs every frame, so it looks only at
-- A-Life's NPC bodies, looks for the one under the mouse only when something moved (or every T.pickMs), and keeps each
-- NPC's lines for T.labelMs (numbers in docs/tuning.md, "NPC safety and tags").

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local C15 = J.Chrome15

local T = { reach = 40, boxHalf = 26, boxUp = 135, boxDown = 12, headUp = 150, pickMs = 100, labelMs = 500, moveTiles = 0.05,
    screenMargin = 200 }
J.NpcTags = T

-- The box, as A-Life's speech bubbles draw theirs (ALifeSpeechBubbles paintBox): fill, border, bar, padding.
T.style = { fill = { 0.04, 0.05, 0.06 }, fillAlpha = 0.82, border = { 0.62, 0.66, 0.70 }, borderAlpha = 0.55, bar = 3,
    padX = 8, padY = 4, soften = 0.2 }

local COLORS = { hostile = { 1, 0.3, 0.25 }, careful = { 1, 0.65, 0.2 }, neutral = { 0.95, 0.95, 0.95 },
    friendly = { 0.45, 0.95, 0.45 }, allied = { 0.45, 0.7, 1 } }

local function on(option) return J.opt(option, true) == true end

function T.anyOn() return on("NpcTags_Names") or on("NpcTags_Factions") or on("NpcTags_Hostile") end

-- A faction's tag: the initials of its name (up to 4), or the first 4 letters of one word.
local SKIP = { the = true, of = true, ["and"] = true, a = true }
function T.tagOf(name)
    local words = {}
    for w in string.gmatch(tostring(name or ""), "[%w']+") do
        if not SKIP[string.lower(w)] then words[#words + 1] = w end
    end
    if #words == 0 then return nil end
    if #words == 1 then return string.upper(string.sub(words[1], 1, 4)) end
    local tag = ""
    for i = 1, math.min(4, #words) do tag = tag .. string.upper(string.sub(words[i], 1, 1)) end
    return tag
end

-- An NPC's record as this machine has it, without a copy: the mirror the server sends an MP client, else A-Life's
-- registry (peek hands back its own table; read, the fallback, copies).
local function recordOf(uid)
    local executor, registry = ProjectALife and ProjectALife.Executor, ProjectALife and ProjectALife.ActorRegistry
    local record = executor and type(executor.mirror) == "table" and type(executor.mirror.records) == "table" and executor.mirror.records[uid] or nil
    if record == nil and registry and type(registry.peek) == "function" then
        local ok, r = pcall(registry.peek, uid)
        if ok then record = r end
    end
    if record == nil and registry and type(registry.read) == "function" then
        local ok, r = pcall(registry.read, uid)
        if ok then record = r end
    end
    return type(record) == "table" and record or nil
end
T.recordOf = recordOf

-- What to show for this NPC: { text, color, stance, hostile }.
function T.labelFor(record, player)
    local catalog, relations = ProjectALife and ProjectALife.Catalog, ProjectALife and ProjectALife.Relations
    -- (A-Life 1.4: a stranger's name stays hidden, and in mystery mode their faction, as in its talk window: J.strangerTo)
    local name, _, masked = J.shownName(record, player, nil)
    local tag
    if not masked and catalog and type(catalog.faction) == "function" then
        local ok, faction = pcall(catalog.faction, record.factionId)
        tag = ok and type(faction) == "table" and type(faction.general) == "table" and T.tagOf(faction.general.name) or nil
    end
    local stance = "neutral"
    if relations and type(relations.playerStance) == "function" then
        local ok, value = pcall(relations.playerStance, record, player)
        if ok and COLORS[value] then stance = value end
    end
    local hostile = stance == "hostile"
    if relations and type(relations.hostileToPlayer) == "function" then
        local ok, value = pcall(relations.hostileToPlayer, record, player)
        if ok and value == true then hostile, stance = true, "hostile" end
    end
    -- attacking you or your people (a raider from a faction you're allied with): hostile, never a friend's colour
    local safety = J.NpcSafety
    if not hostile and safety and type(safety.attacking) == "function" then
        local ok, value = pcall(safety.attacking, record, player, true)
        if ok and value == true then hostile, stance = true, "hostile" end
    end
    local parts = {}
    if on("NpcTags_Factions") and tag then parts[#parts + 1] = "[" .. tag .. "]" end
    if on("NpcTags_Names") and name then parts[#parts + 1] = tostring(name) end
    return { text = table.concat(parts, " "), color = COLORS[stance], stance = stance, hostile = hostile and on("NpcTags_Hostile") }
end

-- Where a spot in the world is on this player's screen, or nil when it isn't on it (or the camera can't say: a
-- first-person camera mod can make the game's iso-to-screen maths hand back huge or odd numbers).
local function finite(v) return type(v) == "number" and v == v and v > -1e7 and v < 1e7 end
function T.screenOf(playerNum, x, y, z)
    if type(isoToScreenX) ~= "function" or type(isoToScreenY) ~= "function" then return nil end
    local okX, sx = pcall(isoToScreenX, playerNum, x, y, z)
    local okY, sy = pcall(isoToScreenY, playerNum, x, y, z)
    sx, sy = okX and tonumber(sx) or nil, okY and tonumber(sy) or nil
    if not (finite(sx) and finite(sy)) then return nil end
    if type(getPlayerScreenLeft) == "function" then sx = sx - (tonumber(getPlayerScreenLeft(playerNum)) or 0) end
    if type(getPlayerScreenTop) == "function" then sy = sy - (tonumber(getPlayerScreenTop(playerNum)) or 0) end
    local w = type(getPlayerScreenWidth) == "function" and tonumber(getPlayerScreenWidth(playerNum)) or nil
    local h = type(getPlayerScreenHeight) == "function" and tonumber(getPlayerScreenHeight(playerNum)) or nil
    local m = T.screenMargin
    if (w ~= nil and (sx < -m or sx > w + m)) or (h ~= nil and (sy < -m or sy > h + m)) then return nil end
    return sx, sy
end

-- The A-Life NPC under the mouse (screen box round each one near the player), or nil. Only A-Life's NPC bodies are
-- looked at (J.npcShells), never the cell's zombies.
function T.hovered(playerNum, player, now)
    local mx, my = getMouseX(), getMouseY()
    local zoom = tonumber(getCore():getZoom(playerNum)) or 1
    if zoom <= 0 then zoom = 1 end
    local px, py, pz = player:getX(), player:getY(), J.floorOf(player:getZ())
    local best, bestD, bx, by
    for _, entry in ipairs(J.npcShells(now)) do
        local shell = entry.shell
        local _, z = J.call(shell, "getZ")
        if J.floorOf(z) == pz then
            local _, x = J.call(shell, "getX")
            local _, y = J.call(shell, "getY")
            x, y = tonumber(x), tonumber(y)
            if x ~= nil and y ~= nil and (x - px) ^ 2 + (y - py) ^ 2 <= T.reach * T.reach then
                local sx, sy = T.screenOf(playerNum, x, y, z)
                if sx ~= nil and math.abs(mx - sx) <= T.boxHalf / zoom and my <= sy + T.boxDown / zoom and my >= sy - T.boxUp / zoom then
                    local d = math.abs(mx - sx) + math.abs(my - (sy - T.boxUp / zoom / 2))
                    if bestD == nil or d < bestD then best, bestD, bx, by = { uid = entry.uid, shell = shell }, d, sx, sy end
                end
            end
        end
    end
    return best, bx, by, zoom
end

-- Extra lines from other features (J.tagLines), in order.
function T.extraLines(record, player, shell)
    local out = {}
    for _, provider in ipairs(type(J.tagLines) == "table" and J.tagLines or {}) do
        local ok, line = pcall(provider, record, player, shell)
        if ok and type(line) == "table" and type(line.text) == "string" and line.text ~= "" then out[#out + 1] = line end
    end
    return out
end

-- What one NPC's tag says, kept for T.labelMs: { at, label, extra } (none = true: nothing to show). Every T.labelMs the
-- record is looked at again, so a change of heart shows within that.
function T.labelOf(uid, player, shell, now)
    local kept = T.labels[uid]
    if kept ~= nil and now >= kept.at and now - kept.at < T.labelMs then
        if kept.none then return nil end
        return kept
    end
    local entry = { at = now }
    local record = recordOf(uid)
    if record == nil then
        entry.none = true
    else
        entry.label = T.labelFor(record, player)
        entry.extra = T.extraLines(record, player, shell)
        entry.none = entry.label.text == "" and not entry.label.hostile and #entry.extra == 0
    end
    local fresh = { [uid] = entry }   -- (old ones dropped as new ones come in: never more than a handful)
    for id, e in pairs(T.labels) do
        if id ~= uid and now >= e.at and now - e.at < T.labelMs * 4 then fresh[id] = e end
    end
    T.labels = fresh
    if entry.none then return nil end
    return entry
end

-- One frame of the tag: { entry (T.labelOf), sx, sy (the NPC's feet on screen), zoom }, or nil for none. Who is under
-- the mouse is looked for again only when the mouse, the zoom or the player moved, or T.pickMs went by (an NPC walking
-- under a still mouse); between looks only the one hovered body is placed on screen. Nothing with every tag part off.
T.labels = T.labels or {}
function T.frame(playerNum, player, now)
    if not J.enabled("npc_tags") or not T.anyOn() then
        T.pick = nil
        return nil
    end
    now = now or J.nowMs()
    local mx, my = getMouseX(), getMouseY()
    local zoom = tonumber(getCore():getZoom(playerNum)) or 1
    local px, py, pz = player:getX(), player:getY(), player:getZ()
    local p = T.pick
    if p == nil or p.mx ~= mx or p.my ~= my or p.zoom ~= zoom or p.pz ~= pz or math.abs(p.px - px) > T.moveTiles
            or math.abs(p.py - py) > T.moveTiles or now < p.at or now - p.at >= T.pickMs then
        local okHit, hit = pcall(T.hovered, playerNum, player, now)
        p = { at = now, mx = mx, my = my, zoom = zoom, px = px, py = py, pz = pz, hit = okHit and hit or nil }
        T.pick = p
    end
    local hit = p.hit
    if hit == nil then return nil end
    local shell = hit.shell
    local _, dead = J.call(shell, "isDead")
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    x, y = tonumber(x), tonumber(y)
    if dead == true or x == nil or y == nil then return nil end
    local sx, sy = T.screenOf(playerNum, x, y, z)
    if sx == nil then return nil end
    local entry = T.labelOf(hit.uid, player, shell, now)
    if entry == nil then return nil end
    return { entry = entry, sx = sx, sy = sy, zoom = zoom > 0 and zoom or 1, uid = hit.uid }
end

-- Whether A-Life (1.4) has a speech bubble up over this NPC for player 0: it carries their name, so ours steps aside.
function T.speaking(uid)
    local bubbles = ProjectALife and ProjectALife.SpeechBubbles
    local layer = bubbles and type(bubbles.layers) == "table" and bubbles.layers[0] or nil
    if uid == nil or type(layer) ~= "table" or type(layer.entries) ~= "table" then return false end
    for index = 1, tonumber(layer.count) or 0 do
        local e = layer.entries[index]
        if type(e) == "table" and e.uid == uid and (tonumber(e.alpha) or 0) > 0.05 and e.fading ~= true then return true end
    end
    return false
end

-- A-Life's talk opacity (its menu preference), 1 without it.
function T.shade()
    local ui = ProjectALife and ProjectALife.TalkUi
    if ui == nil or type(ui.opacity) ~= "function" then return 1 end
    local ok, value = pcall(ui.opacity)
    value = ok and tonumber(value) or nil
    return value and math.max(0.2, math.min(1, value)) or 1
end

-- A colour a little toward white, as A-Life softens its bubble text.
function T.soft(c, mix)
    return { c[1] + (0.93 - c[1]) * mix, c[2] + (0.93 - c[2]) * mix, c[3] + (0.90 - c[3]) * mix }
end

-- A-Life 1.5: the label as its own hover tag (a plate with the bottom-right corner cut, an edge toward the stance colour,
-- a bar and the name in it, bold), coloured by its theme's roles: hostile danger, careful important, neutral text,
-- friendly success, allied accent.
T.roles15 = { hostile = "danger", careful = "important", neutral = "text", friendly = "success", allied = "accent" }
T.style15 = { padX = 9, padY = 5, bar = 3, gap = 4, fillAlpha = 0.82, edgeAlpha = 0.62, edgeMix = 0.55 }

function T.stance15(stance)
    local U = C15.skin("ui")
    return U and U[T.roles15[stance] or "text"] or nil
end

-- Can the tag be drawn in A-Life 1.5's look? Its chrome, and the kit and text functions the tag uses beyond what
-- J.Chrome15.on() asks for; not after a draw of it failed (T.broken15: the old box from then on, said once).
function T.can15()
    if T.broken15 or not C15.on() then return false end
    local Ch, _, Kit = C15.parts()
    return type(Kit.cutFill) == "function" and type(Kit.cutFrame) == "function" and type(Ch.boldText) == "function"
end

-- Sizes for a label in A-Life 1.5's look (its scaled font, padding scaled with its text size), or nil without it.
function T.size15(label, extra, skull)
    if not T.can15() then return nil end
    local st, px = T.style15, C15.px
    local font, small = C15.font(UIFont.Medium), C15.font(UIFont.Small)
    local tm = getTextManager()
    local tw, th, sh = tm:MeasureStringX(font, label.text) + 2, tm:getFontHeight(font), tm:getFontHeight(small)
    local padX, padY, bar, gap = px(st.padX), px(st.padY), px(st.bar), px(st.gap)
    local icon = label.hostile and skull and th or 0
    local inner = 2 + bar + padX
    local w = inner + tw + (icon > 0 and icon + gap or 0) + padX
    for _, line in ipairs(extra or {}) do w = math.max(w, inner + tm:MeasureStringX(small, line.text) + padX) end
    local h = padY * 2 + th + #(extra or {}) * (sh + 2)
    return { tw = tw, th = th, icon = icon, w = w, sh = sh, inner = inner, h = h, font = font, small = small, padY = padY, bar = bar,
        gap = gap, cut = math.max(3, math.floor((padY * 2 + th) / 3)) }
end

function T.render15(self, s)
    local Ch, Th, Kit = C15.parts()
    local K = C15.skin("chrome")
    if Ch == nil or K == nil or s.size15 == nil then return false end
    local st, z, shade = T.style15, s.size15, s.shade
    local accent = T.stance15(s.label.stance) or K.optSelect
    local w, h = self.width, self.height
    Kit.cutFill(self, 0, 0, w, h, z.cut, K.optPlate, st.fillAlpha * shade)
    if z.edge == nil then   -- (worked out once a label: its stance doesn't change, and the label is made again twice a second)
        z.edge = type(Th.mix) == "function" and Th.mix(K.hair, accent, st.edgeMix) or K.hair
    end
    local edge = z.edge
    Kit.cutFrame(self, 0, 0, w, h, z.cut, edge, st.edgeAlpha * shade)
    Kit.rect(self, 2, 2, z.bar, h - 4, accent, 0.9 * shade)
    local x, top = z.inner, z.padY
    if z.icon > 0 then
        self:drawTextureScaled(self.skull, x, top, z.icon, z.icon, shade, accent.r, accent.g, accent.b)
        x = x + z.icon + z.gap
    end
    Ch.boldText(self, s.label.text, x, top, accent, shade, UIFont.Medium, nil)   -- (the game's font: it scales it)
    local y = top + z.th
    local U = C15.skin("ui")
    for _, line in ipairs(s.extra or {}) do
        local lc = line.color and C15.rgb(line.color) or (U and U.textDim) or K.dim
        self:drawText(line.text, z.inner + 1, y + 1, 0, 0, 0, 0.7 * shade, z.small)
        self:drawText(line.text, z.inner, y, lc.r, lc.g, lc.b, shade, z.small)
        y = y + z.sh + 2
    end
    return true
end

-- ---------------------------------------------------------------- the label
if ISUIElement == nil then   -- no UI (offline tests)
    J.feature{ id = "npc_tags" }
    return T
end
local Label = ISUIElement:derive("ALifeJimmyNpcTag")

function Label:new()
    local o = ISUIElement.new(self, 0, 0, 10, 10)
    o.skull = getTexture("media/ui/Skull1.png")
    return o
end

function Label:initialise()
    ISUIElement.initialise(self)
end

function Label:instantiate()
    ISUIElement.instantiate(self)
    self.javaObject:setConsumeMouseEvents(false)
end

function Label:prerender()
    self.show = nil
    local player = getSpecificPlayer(0)
    if player == nil or player:isDead() then return end
    local f = T.frame(0, player, J.nowMs())
    if f == nil or T.speaking(f.uid) then return end
    local e = f.entry
    local font = UIFont.Medium
    if e.size15 == nil and T.can15() then e.size15 = T.size15(e.label, e.extra, self.skull) end   -- (A-Life 1.5's look)
    if e.size15 ~= nil then e.size = e.size15 end
    if e.size == nil then   -- (measured once a label: T.labelOf makes a new one when the text may have changed)
        local tm = getTextManager()
        local tw, th = tm:MeasureStringX(font, e.label.text), tm:getFontHeight(font)
        local icon = e.label.hostile and self.skull and th or 0
        local st = T.style
        local inner = 2 + st.bar + st.padX
        local w = inner + tw + (icon > 0 and icon + 4 or 0) + st.padX
        local sh = tm:getFontHeight(UIFont.Small)
        for _, line in ipairs(e.extra) do w = math.max(w, inner + tm:MeasureStringX(UIFont.Small, line.text) + st.padX) end
        e.size = { tw = tw, th = th, icon = icon, w = w, sh = sh, inner = inner, h = st.padY * 2 + th + #e.extra * (sh + 2) }
    end
    for _, line in ipairs(e.extra) do
        if line.spot and type(addAreaHighlightForPlayer) == "function" then
            local c = line.color or { 1, 1, 1 }
            pcall(addAreaHighlightForPlayer, 0, line.spot.x, line.spot.y, line.spot.x + 1, line.spot.y + 1, line.spot.z or 0, c[1], c[2], c[3], 0.6)
        end
    end
    local sz = e.size
    self:setWidth(sz.w)
    self:setHeight(sz.h)
    self:setX(f.sx - sz.w / 2)
    self:setY(f.sy - T.headUp / f.zoom - sz.h + 4)
    self.show = { label = e.label, font = font, icon = sz.icon, tw = sz.tw, th = sz.th, extra = e.extra, sh = sz.sh,
        inner = sz.inner, shade = T.shade(), size15 = e.size15 }
end

function Label:render()
    local s = self.show
    if s == nil then return end
    if s.size15 ~= nil and not T.broken15 then
        local ok, drew = pcall(T.render15, self, s)
        if ok and drew then return end
        if not ok then   -- (the old box from now on; said once)
            T.broken15 = true
            J.log("npc tags: A-Life 1.5's tag look failed, back to ours: " .. tostring(drew))
        end
    end
    local st, shade, c = T.style, s.shade, s.label.color
    self:drawRect(0, 0, self.width, self.height, st.fillAlpha * shade, st.fill[1], st.fill[2], st.fill[3])
    self:drawRectBorder(0, 0, self.width, self.height, st.borderAlpha * shade, st.border[1], st.border[2], st.border[3])
    self:drawRect(2, 2, st.bar, self.height - 4, 0.9 * shade, c[1], c[2], c[3])
    local x, top = s.inner, st.padY
    if s.icon > 0 then
        self:drawTextureScaled(self.skull, x, top, s.icon, s.icon, shade, 1, 0.3, 0.25)
        x = x + s.icon + 4
    end
    local tc = T.soft(c, st.soften)
    self:drawText(s.label.text, x + 1, top + 1, 0, 0, 0, 0.7 * shade, s.font)
    self:drawText(s.label.text, x, top, tc[1], tc[2], tc[3], shade, s.font)
    local y = top + s.th
    for _, line in ipairs(s.extra or {}) do
        local lc = line.color or { 0.75, 0.79, 0.82 }
        self:drawText(line.text, s.inner + 1, y + 1, 0, 0, 0, 0.7 * shade, UIFont.Small)
        self:drawText(line.text, s.inner, y, lc[1], lc[2], lc[3], shade, UIFont.Small)
        y = y + s.sh + 2
    end
end

J.feature{ id = "npc_tags" }   -- switched per part: NpcTags_Names, NpcTags_Factions, NpcTags_Hostile

if Events ~= nil and Events.OnGameStart then
    Events.OnGameStart.Add(function()
        if T.label then return end
        local label = Label:new()
        label:initialise()
        label:instantiate()
        label:addToUIManager()
        label:setAlwaysOnTop(false)
        T.label = label
    end)
end

return T
