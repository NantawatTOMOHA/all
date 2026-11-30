require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

if ProjectALife.MapLabels ~= nil then return ProjectALife.MapLabels end

local M = { rows = {}, order = {}, wrappedMaps = 0, hitRects = {}, metrics = { drawn = 0, frames = 0, hovered = 0, faults = 0 } }
ProjectALife.MapLabels = M

M.maxRows = 32
M.size = 18
M.gap = 3
M.maxTries = 6
M.modKey = "ALifeMapMarks"
M.kinds = {
    task = { tone = { 1.00, 0.76, 0.20 }, title = "Task" },
    extraction = { tone = { 0.35, 0.80, 0.95 }, title = "Extraction zone" },
    base = { tone = { 0.55, 0.85, 0.45 }, title = "Outpost" },
    radio = { tone = { 0.80, 0.62, 1.00 }, title = "Radio mark" },
    generic = { tone = { 0.95, 0.85, 0.55 }, title = "Marked place" },
}
M.fallback = { plate = { 0.07, 0.08, 0.10 }, edge = { 0.72, 0.74, 0.78 }, text = { 0.96, 0.96, 0.92 }, dim = { 0.68, 0.70, 0.72 } }

function M.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("map_mark_icons") == true
end

function M.keyOf(text, x, y)
    return tostring(text) .. "@" .. tostring(math.floor((tonumber(x) or 0) + 0.5)) .. "," .. tostring(math.floor((tonumber(y) or 0) + 0.5))
end

function M.kindOf(text, hint)
    if hint == "task" then return "task" end
    local low = string.lower(tostring(text or ""))
    if string.find(low, "extraction", 1, true) then return "extraction" end
    if string.find(low, "outpost", 1, true) or string.find(low, "camp", 1, true) or string.find(low, "safehouse", 1, true) then return "base" end
    if type(hint) == "string" and M.kinds[hint] ~= nil then return hint end
    return "generic"
end

function M.clean(text, limit)
    text = string.gsub(tostring(text or ""), "[<>]", "")
    return string.sub(text, 1, limit or 80)
end

-- info: { icon = kind, lines = { strings } }; returns the key
function M.set(text, x, y, info)
    x, y = tonumber(x), tonumber(y)
    if type(text) ~= "string" or text == "" or x == nil or y == nil then return nil end
    info = type(info) == "table" and info or {}
    local key = M.keyOf(text, x, y)
    if M.rows[key] == nil then
        if #M.order >= M.maxRows then
            local oldest = table.remove(M.order, 1)
            M.rows[oldest] = nil
        end
        M.order[#M.order + 1] = key
    end
    local lines = {}
    for index, line in ipairs(type(info.lines) == "table" and info.lines or {}) do
        if index > 4 then break end
        lines[#lines + 1] = M.clean(line, 90)
    end
    M.rows[key] = { text = M.clean(text, 60), x = x, y = y, kind = M.kindOf(text, info.icon), lines = lines }
    return key
end

function M.clear(text, x, y)
    local key = M.keyOf(text, x, y)
    if M.rows[key] == nil then return false end
    M.rows[key] = nil
    for index = #M.order, 1, -1 do
        if M.order[index] == key then table.remove(M.order, index) end
    end
    return true
end

-- replaces every row of one kind with the given list ({ text, x, y, lines }); used by the task giver sync
function M.replaceKind(kind, list)
    for index = #M.order, 1, -1 do
        local key = M.order[index]
        local row = M.rows[key]
        if row ~= nil and row.kind == kind then
            M.rows[key] = nil
            table.remove(M.order, index)
        end
    end
    for _, item in ipairs(list) do M.set(item.text, item.x, item.y, { icon = kind, lines = item.lines }) end
    return true
end

function M.count()
    local total = 0
    for _ in pairs(M.rows) do total = total + 1 end
    return total
end

function M.overlap(a, b)
    return a.x < b.x + b.w + M.gap and b.x < a.x + a.w + M.gap and a.y < b.y + b.h + M.gap and b.y < a.y + a.h + M.gap
end

-- items sorted top to bottom: { sx, sy }. Each icon is centred on its point; an icon that collides with a placed one
-- is pushed to the right in icon-wide steps (a short row), and dropped after maxTries.
function M.place(items)
    local placed = {}
    local size = M.size
    for _, item in ipairs(items) do
        local rect = { x = item.sx - size / 2, y = item.sy - size / 2, w = size, h = size, item = item }
        local tries, free = 0, false
        while tries <= M.maxTries do
            free = true
            for _, other in ipairs(placed) do
                if M.overlap(rect, other) then
                    rect.x = other.x + other.w + M.gap
                    free = false
                    break
                end
            end
            if free then break end
            tries = tries + 1
        end
        if free then placed[#placed + 1] = rect end
    end
    return placed
end

function M.hit(placed, mx, my)
    for index = #placed, 1, -1 do
        local rect = placed[index]
        if mx >= rect.x and mx <= rect.x + rect.w and my >= rect.y and my <= rect.y + rect.h then return rect end
    end
    return nil
end

function M.colors()
    local theme = ProjectALife.UI2Theme
    local skin = theme ~= nil and type(theme.skin) == "function" and theme.skin("misc") or nil
    local out = { plate = M.fallback.plate, edge = M.fallback.edge, text = M.fallback.text, dim = M.fallback.dim }
    if type(skin) == "table" then
        if type(skin.optPlate) == "table" and skin.optPlate.r ~= nil then out.plate = { skin.optPlate.r, skin.optPlate.g, skin.optPlate.b } end
        if type(skin.line) == "table" and skin.line.r ~= nil then out.edge = { skin.line.r, skin.line.g, skin.line.b } end
    end
    return out
end

-- simple drawn glyphs, 18x18 cell, one per kind
function M.glyph(target, kind, x, y, tone, hover)
    local s = M.size
    local r, g, b = tone[1], tone[2], tone[3]
    target:drawRect(x + 1, y + 2, s, s, 0.4, 0, 0, 0)
    target:drawRect(x, y, s, s, 1, 0.05, 0.06, 0.08)
    local edge = hover and 1 or 0.85
    target:drawRect(x, y, s, 1, edge, r, g, b)
    target:drawRect(x, y + s - 1, s, 1, edge, r, g, b)
    target:drawRect(x, y, 1, s, edge, r, g, b)
    target:drawRect(x + s - 1, y, 1, s, edge, r, g, b)
    local cx, cy = x + s / 2, y + s / 2
    if kind == "task" then
        target:drawRect(cx - 1, y + 4, 3, 7, 1, r, g, b)
        target:drawRect(cx - 1, y + 13, 3, 2, 1, r, g, b)
    elseif kind == "extraction" then
        target:drawRect(x + 5, y + 4, 2, 10, 1, r, g, b)
        target:drawRect(x + 11, y + 4, 2, 10, 1, r, g, b)
        target:drawRect(x + 5, y + 8, 8, 2, 1, r, g, b)
    elseif kind == "base" then
        target:drawRect(x + 4, y + 9, 10, 6, 1, r, g, b)
        target:drawRect(x + 6, y + 6, 6, 3, 1, r, g, b)
        target:drawRect(x + 8, y + 4, 2, 2, 1, r, g, b)
    elseif kind == "radio" then
        target:drawRect(cx - 1, y + 9, 3, 6, 1, r, g, b)
        target:drawRect(x + 4, y + 6, 1, 4, 1, r, g, b)
        target:drawRect(x + 13, y + 6, 1, 4, 1, r, g, b)
        target:drawRect(x + 6, y + 4, 1, 4, 1, r, g, b)
        target:drawRect(x + 11, y + 4, 1, 4, 1, r, g, b)
    else
        target:drawRect(cx - 3, cy - 3, 6, 6, 1, r, g, b)
        target:drawRect(cx - 1, cy - 1, 2, 2, 1, 0.05, 0.06, 0.08)
    end
end

function M.tipLines(row)
    local info = M.kinds[row.kind] or M.kinds.generic
    local out = { { text = row.text, head = true } }
    if row.kind == "task" then
        out[#out + 1] = { text = "A task is here" }
    elseif row.kind ~= "generic" or #row.lines == 0 then
        out[#out + 1] = { text = info.title }
    end
    for _, line in ipairs(row.lines) do out[#out + 1] = { text = line } end
    return out
end

function M.drawTip(target, row, mx, my, width, height, c)
    local font = UIFont.Small
    local manager = type(getTextManager) == "function" and getTextManager() or nil
    local lineH = manager ~= nil and manager:getFontHeight(font) or 14
    local lines = M.tipLines(row)
    local w = 0
    for _, line in ipairs(lines) do
        local lw = manager ~= nil and manager:MeasureStringX(font, line.text) or #line.text * 7
        if lw > w then w = lw end
    end
    local pad = 6
    local tipH = 0
    w, tipH = w + pad * 2 + 4, #lines * (lineH + 1) + pad * 2
    local x, y = mx + 16, my + 14
    if x + w > width then x = mx - 16 - w end
    if y + tipH > height then y = my - 14 - tipH end
    if x < 0 then x = 0 end
    if y < 0 then y = 0 end
    local tone = (M.kinds[row.kind] or M.kinds.generic).tone
    target:drawRect(x + 2, y + 3, w, tipH, 0.35, 0, 0, 0)
    target:drawRect(x, y, w, tipH, 0.96, c.plate[1], c.plate[2], c.plate[3])
    target:drawRect(x, y, 3, tipH, 1, tone[1], tone[2], tone[3])
    target:drawRect(x, y, w, 1, 0.8, c.edge[1], c.edge[2], c.edge[3])
    target:drawRect(x, y + tipH - 1, w, 1, 0.8, c.edge[1], c.edge[2], c.edge[3])
    for index, line in ipairs(lines) do
        local col = line.head and c.text or c.dim
        target:drawText(line.text, x + pad + 3, y + pad + (index - 1) * (lineH + 1), col[1], col[2], col[3], 1, font)
    end
end

function M.draw(target, api, width, height)
    if not M.on() or target == nil or api == nil then return end
    if type(api.worldToUIX) ~= "function" or type(target.drawRect) ~= "function" or type(target.drawText) ~= "function" then return end
    if M.count() == 0 then return end
    width, height = tonumber(width) or 0, tonumber(height) or 0
    local items = {}
    for _, row in pairs(M.rows) do
        local sx, sy = api:worldToUIX(row.x, row.y), api:worldToUIY(row.x, row.y)
        if sx ~= nil and sy ~= nil and sx >= -10 and sy >= -10 and sx <= width + 10 and sy <= height + 10 then
            items[#items + 1] = { sx = sx, sy = sy, row = row }
        end
    end
    table.sort(items, function(a, b) if a.sy ~= b.sy then return a.sy < b.sy end return a.sx < b.sx end)
    local placed = M.place(items)
    M.hitRects = placed
    local mx, my = -100000, -100000
    if type(target.getMouseX) == "function" and type(target.getMouseY) == "function" then mx, my = target:getMouseX(), target:getMouseY() end
    local hovered = M.hit(placed, mx, my)
    for _, rect in ipairs(placed) do
        local row = rect.item.row
        M.glyph(target, row.kind, rect.x, rect.y, (M.kinds[row.kind] or M.kinds.generic).tone, rect == hovered)
        M.metrics.drawn = M.metrics.drawn + 1
    end
    if hovered ~= nil then
        M.metrics.hovered = M.metrics.hovered + 1
        M.drawTip(target, hovered.item.row, mx, my, width, height, M.colors())
    end
    M.metrics.frames = M.metrics.frames + 1
end

function M.save()
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil or type(player.getModData) ~= "function" then return false end
    local data = player:getModData()
    local list = {}
    for _, key in ipairs(M.order) do
        local row = M.rows[key]
        if row ~= nil and row.kind ~= "task" then list[#list + 1] = { text = row.text, x = row.x, y = row.y, kind = row.kind, lines = row.lines } end
    end
    data[M.modKey] = list
    return true
end

function M.restore()
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil or type(player.getModData) ~= "function" then return 0 end
    local list = player:getModData()[M.modKey]
    if type(list) ~= "table" then return 0 end
    local restored = 0
    for _, row in ipairs(list) do
        if type(row) == "table" and M.set(row.text, row.x, row.y, { icon = row.kind, lines = row.lines }) ~= nil then restored = restored + 1 end
    end
    return restored
end

function M.wrap(map)
    if map == nil then return false end
    if map.alifeMarkIcons == true then return true end
    local base = map.render
    if type(base) ~= "function" then return false end
    map.alifeMarkIcons = true
    map.render = function(self, ...)
        local result = base(self, ...)
        local ok = pcall(M.draw, self, self.mapAPI, self.width, self.height)
        if not ok then M.metrics.faults = M.metrics.faults + 1 end
        return result
    end
    M.wrappedMaps = M.wrappedMaps + 1
    return true
end

function M.attach()
    if not M.on() then return false end
    return M.wrap(ISWorldMap_instance)
end

function M.install()
    if M.installed == true then return end
    M.installed = true
    if ISWorldMap ~= nil and type(ISWorldMap.ShowWorldMap) == "function" then
        local show = ISWorldMap.ShowWorldMap
        ISWorldMap.ShowWorldMap = function(...)
            local result = show(...)
            M.attach()
            return result
        end
    end
    if type(Events) == "table" and Events.OnGameStart ~= nil and type(Events.OnGameStart.Add) == "function" then
        Events.OnGameStart.Add(function() if M.on() then M.restore() end end)
    end
end

M.install()

return M
