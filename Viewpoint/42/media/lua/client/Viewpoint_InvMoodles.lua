








require "Viewpoint_InvStyle"

ViewpointInvMoodles = {}
local M = ViewpointInvMoodles
M.__index = M
local S = ViewpointInvStyle


local TILE = 1.7

local ART = { 32, 48, 64, 80, 96, 128 }


local LEVELS, ROOM, ROUND = 4, 8, 4


local LIT_MS, BREATH_MS, AWAY_MS = 900, 1800, 500


local OVER, LIT, BREATH = { 1.0, 1.0, 1.0, 0.15 }, 0.3, 0.35


local function art(size)
    local best = ART[1]
    for _, s in ipairs(ART) do
        if math.abs(s - size) < math.abs(best - size) then best = s end
    end
    return best
end

function M.new()
    return setmetatable({ hits = {}, seen = {}, lit = {}, colour = { 0, 0, 0, 1 }, x = 0, w = 0, h = 0, foot = 0,
        lift = 0, across = 1 }, M)
end



function M:refresh(player)
    local v = Viewpoint and Viewpoint.Inventory
    local font = getTextManager():getFontHeight(UIFont.Small)
    local list = v and v.moodles and v.moodles(player, math.floor(font * TILE)) or nil
    local now = getTimestampMs()
    local fresh = not self.at or now - self.at > AWAY_MS
    self.at = now
    if list ~= self.list or fresh then
        local seen = {}
        for _, e in ipairs(list or {}) do
            if not fresh and self.seen[e.id] ~= e.level then self.lit[e.id] = now end
            seen[e.id] = e.level
        end
        self.seen, self.list = seen, list
    end
    return list and #list or 0
end




function M:layout(x, foot, w, lift, m, count)

    local tile, room = art(math.floor(m.font * TILE)), S.px(m, ROOM)
    local across = math.max(1, math.floor((w + room) / (tile + room)))
    local rows = math.max(1, math.ceil((count or 0) / across))
    self.m, self.tile, self.across, self.x, self.w, self.foot, self.lift = m, tile, across, x, w, foot, lift
    self.h = rows * tile + (rows - 1) * room
    return self.h
end


local function tile(self, ui, e, x, y, over, now)
    local m, c, side = self.m, self.colour, self.tile
    c[1], c[2], c[3] = e.r, e.g, e.b
    local round = S.px(m, ROUND)
    local strength = 1.0
    if e.level >= LEVELS and not e.good then
        strength = 1.0 - BREATH * (0.5 + 0.5 * math.sin(now / BREATH_MS * 2 * math.pi))
    end
    S.soft(ui, x, y, side, side, round, c, strength)
    if e.texture then S.icon(ui, e.texture, x, y, side) end
    if over then S.soft(ui, x, y, side, side, round, OVER) end
    local since = self.lit[e.id] and now - self.lit[e.id]
    if since and since < LIT_MS then S.soft(ui, x, y, side, side, round, S.bright, LIT * (1 - since / LIT_MS)) end
end




function M:render(ui, view, lifted)
    self.hits = {}
    local list, m = self.list, self.m
    if not list or #list == 0 or not m then return end
    local step, now = self.tile + S.px(m, ROOM), getTimestampMs()
    local top = self.foot - self.h - (lifted and self.lift or 0)
    for i, e in ipairs(list) do
        local row = math.floor((i - 1) / self.across)
        if row * step + self.tile > self.h then break end
        local abreast = math.min(self.across, #list - row * self.across)
        local left = self.x + math.floor((self.w - abreast * step + step - self.tile) / 2)
        local x, y = left + (i - 1) % self.across * step, top + row * step
        e.target = e.target or { kind = "moodle", lines = (e.words and e.words ~= "") and { e.name, e.words } or { e.name } }
        tile(self, ui, e, x, y, view.hover == e.target, now)
        table.insert(self.hits, { x = x, y = y, w = self.tile, h = self.tile, target = e.target })
    end
end


function M:hit(mx, my)
    for _, h in ipairs(self.hits) do
        if mx >= h.x and mx < h.x + h.w and my >= h.y and my < h.y + h.h then return h.target end
    end
    return nil
end
