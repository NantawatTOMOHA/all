require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"

ProjectALife = ProjectALife or {}

local A = { cache = {}, cacheCount = 0, cacheMax = 64, cone = 0.26, nearTiles = 0.6, gap = 6, metrics = { cells = 0 } }
ProjectALife.UI2BubbleArrow = A

local Kit = ProjectALife.UI2Kit
local PI = math.pi

function A.on()
    local x = ProjectALife.Experiments
    return x ~= nil and x.enabled("bubbles_arrow") == true
end

function A.relAngle(fx, fy, dx, dy)
    local cross = fx * dy - fy * dx
    local dot = fx * dx + fy * dy
    if cross == 0 and dot == 0 then return 0 end
    return (math.atan2 or math.atan)(cross, dot)
end

function A.screenAngle(dx, dy)
    if dx == 0 and dy == 0 then return 0 end
    return (math.atan2 or math.atan)(dx, -dy)
end

function A.sector(angle)
    local step = PI / 4
    local s = math.floor((angle + step / 2) / step)
    if s < 0 then s = s + 8 end
    if s >= 8 then s = s - 8 end
    return s
end

function A.vertical(pz, sz)
    local d = math.floor(sz + 0.5) - math.floor(pz + 0.5)
    if d >= 1 then return 1 end
    if d <= -1 then return -1 end
    return 0
end

function A.centered(angle, vertical)
    return vertical == 0 and math.abs(angle) <= A.cone
end

function A.locate(player, shell)
    if player == nil or shell == nil then return nil end
    if type(player.getForwardDirection) ~= "function" or type(shell.getX) ~= "function" then return nil end
    local forward = player:getForwardDirection()
    if forward == nil then return nil end
    local fx, fy = forward:getX(), forward:getY()
    if type(fx) ~= "number" or type(fy) ~= "number" then return nil end
    local dx, dy = shell:getX() - player:getX(), shell:getY() - player:getY()
    local vertical = A.vertical(player:getZ(), shell:getZ())
    if dx * dx + dy * dy < A.nearTiles * A.nearTiles then return 0, vertical, vertical == 0 end
    local angle = A.relAngle(fx, fy, dx, dy)
    return A.sector(angle), vertical, A.centered(angle, vertical)
end

local function inside(px, py, ax, ay, bx, by, cx, cy)
    local d1 = (px - bx) * (ay - by) - (ax - bx) * (py - by)
    local d2 = (px - cx) * (by - cy) - (bx - cx) * (py - cy)
    local d3 = (px - ax) * (cy - ay) - (cx - ax) * (py - ay)
    local neg = d1 < -0.6 or d2 < -0.6 or d3 < -0.6
    local pos = d1 > 0.6 or d2 > 0.6 or d3 > 0.6
    return not (neg and pos)
end

function A.spans(sector, r)
    local key = sector * 100 + r
    local hit = A.cache[key]
    if hit ~= nil then return hit end
    local theta = sector * PI / 4
    local c, s = math.cos(theta), math.sin(theta)
    local shape = { 0, -r, -0.78 * r, 0.7 * r, 0, 0.42 * r, 0.78 * r, 0.7 * r }
    local p = {}
    for i = 1, 8, 2 do
        local x, y = shape[i], shape[i + 1] + 0.125 * r
        p[i], p[i + 1] = x * c - y * s, x * s + y * c
    end
    local list = {}
    for iy = -r - 1, r + 1 do
        local runStart = nil
        for ix = -r - 1, r + 2 do
            local on = false
            if ix <= r + 1 then
                local px, py = ix + 0.5, iy + 0.5
                on = inside(px, py, p[1], p[2], p[3], p[4], p[5], p[6]) or inside(px, py, p[1], p[2], p[5], p[6], p[7], p[8])
            end
            if on and runStart == nil then runStart = ix end
            if not on and runStart ~= nil then
                list[#list + 1], list[#list + 2], list[#list + 3] = iy, runStart, ix - runStart
                runStart = nil
            end
        end
    end
    if A.cacheCount >= A.cacheMax then A.cache, A.cacheCount = {}, 0 end
    A.cache[key] = list
    A.cacheCount = A.cacheCount + 1
    return list
end

function A.glyph(el, cx, cy, sector, r, c, a)
    local list = A.spans(sector, r)
    for i = 1, #list, 3 do
        Kit.rect(el, cx + list[i + 1], cy + list[i], list[i + 2], 1, c, a)
    end
end

function A.chevrons(el, cx, y, up, c, a)
    for pair = 0, 1 do
        local top = y + pair * 5
        for k = 0, 3 do
            local row = up and (top + k) or (top + 3 - k)
            if k == 0 then
                Kit.rect(el, cx - 1, row, 2, 1, c, a)
            else
                Kit.rect(el, cx - k - 1, row, 2, 1, c, a)
                Kit.rect(el, cx + k - 1, row, 2, 1, c, a)
            end
        end
    end
end

function A.radio(el, cx, cy, c, a)
    Kit.rect(el, cx - 6, cy - 2, 12, 8, c, a)
    Kit.rect(el, cx - 3, cy - 1, 4, 1, A.dark, a * 0.9)
    Kit.rect(el, cx + 2, cy + 1, 2, 2, A.dark, a * 0.9)
    Kit.rect(el, cx + 3, cy - 7, 1, 5, c, a)
end

function A.cellSize()
    local h = Kit.fontH(UIFont.Medium)
    return math.max(22, h + 6)
end

function A.paintCell(el, rightX, cy, sector, vertical, centered, radio, alpha)
    local K = ProjectALife.UI2Theme.skin("talk")
    A.dark = K.ink
    local size = A.cellSize()
    local x = math.floor(rightX - size)
    local y = math.floor(cy - size / 2)
    local mx, my = x + math.floor(size / 2), y + math.floor(size / 2)
    Kit.rect(el, x, y, size, size, K.panel, alpha * 0.82)
    Kit.frame(el, x, y, size, size, K.line, alpha * 0.9)
    if radio then
        A.radio(el, mx, my, K.optSelect, alpha)
    elseif centered then
        Kit.diamond(el, mx, my, 3, K.optSelect, alpha)
    else
        A.glyph(el, mx, my, sector, math.max(6, math.floor(size * 0.36)), K.optSelect, alpha)
    end
    if vertical > 0 then
        A.chevrons(el, mx, y - 11, true, K.optSelect, alpha)
    elseif vertical < 0 then
        A.chevrons(el, mx, y + size + 3, false, K.optSelect, alpha)
    end
    A.metrics.cells = A.metrics.cells + 1
    return x
end

function A.subtitle(el, line, player, boxLeft, top, blockH, alpha)
    local cy = top + math.floor(blockH / 2) - 1
    if line.kind == "radio" or line.radio == true then
        return A.paintCell(el, boxLeft - A.gap, cy, 0, 0, false, true, alpha)
    end
    local sector, vertical, centered = A.locate(player, line.shell)
    if sector == nil then return nil end
    return A.paintCell(el, boxLeft - A.gap, cy, sector, vertical, centered, false, alpha)
end

function A.shellCell(el, shell, rightX, cy, alpha)
    local player = getSpecificPlayer(0)
    local sector, vertical, centered = A.locate(player, shell)
    if sector == nil then return nil end
    return A.paintCell(el, rightX, cy, sector, vertical, centered, false, alpha)
end

return A
