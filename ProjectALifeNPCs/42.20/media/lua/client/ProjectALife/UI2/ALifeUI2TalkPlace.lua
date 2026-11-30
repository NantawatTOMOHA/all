ProjectALife = ProjectALife or {}

local Place = { margin = 10, clear = 16, bodyHalf = 40, bodyUp = 28, bodyDown = 110 }
ProjectALife.UI2TalkPlace = Place

function Place.keepOut(point, scale)
    scale = scale or 1
    local half, up, down = math.floor(Place.bodyHalf * scale), math.floor(Place.bodyUp * scale), math.floor(Place.bodyDown * scale)
    return { x = math.floor(point.x) - half, y = math.floor(point.y) - up, w = half * 2, h = up + down }
end

function Place.bodyRects(head, feet, scale, lying)
    scale = scale or 1
    if feet == nil or feet.y <= head.y + 8 then return { Place.keepOut(head, scale) } end
    local span = feet.y - head.y
    local half = math.max(math.floor(24 * scale), math.floor(span * 0.30))
    local list = { { x = math.floor(head.x) - half, y = math.floor(head.y - span * 0.25), w = half * 2, h = math.floor(span * 1.35) } }
    if lying == true then
        list[2] = { x = math.floor(feet.x - span * 0.9), y = math.floor(feet.y - span * 0.3), w = math.floor(span * 1.8), h = math.floor(span * 0.5) }
    end
    return list
end

function Place.blockOf(entry, scale)
    if entry.w ~= nil and entry.h ~= nil then return entry end
    return Place.keepOut(entry, scale)
end

Place.vanillaCache = { at = -10000, sw = 0, sh = 0, rects = {}, list = {} }

function Place.rectOf(element)
    if element == nil or type(element.getX) ~= "function" or type(element.isVisible) ~= "function" or not element:isVisible() then return nil end
    local w, h = element:getWidth(), element:getHeight()
    if type(w) ~= "number" or type(h) ~= "number" or w <= 0 or h <= 0 then return nil end
    return { x = math.floor(element:getX()), y = math.floor(element:getY()), w = math.floor(w), h = math.floor(h) }
end

function Place.vanilla(sw, sh, now)
    local cache = Place.vanillaCache
    now = now or (type(getTimestampMs) == "function" and getTimestampMs() or 0)
    if now - cache.at < 500 and cache.sw == sw and cache.sh == sh then return cache.rects, cache.list end
    local hotbar = type(getPlayerHotbar) == "function" and getPlayerHotbar(0) or nil
    local rects = { hotbar = Place.rectOf(hotbar), chat = Place.rectOf(ISChat ~= nil and ISChat.instance or nil),
        sidebar = Place.rectOf(ISEquippedItem ~= nil and ISEquippedItem.instance or nil) }
    if hotbar ~= nil and rects.hotbar == nil and type(hotbar.isVisible) == "function" and hotbar:isVisible() then
        rects.hotbar = { x = math.floor(sw / 2) - 300, y = sh - 120, w = 600, h = 120 }
    end
    local list = {}
    for _, name in ipairs({ "hotbar", "chat", "sidebar" }) do
        if rects[name] ~= nil then list[#list + 1] = rects[name] end
    end
    cache.at, cache.sw, cache.sh, cache.rects, cache.list = now, sw, sh, rects, list
    return rects, list
end

function Place.overlap(a, b, pad)
    pad = pad or 0
    local w = math.min(a.x + a.w, b.x + b.w + pad) - math.max(a.x, b.x - pad)
    local h = math.min(a.y + a.h, b.y + b.h + pad) - math.max(a.y, b.y - pad)
    if w <= 0 or h <= 0 then return 0 end
    return w * h
end

function Place.clamp(sw, sh, x, y, w, h)
    local m = Place.margin
    x = math.max(m, math.min(x, sw - w - m))
    y = math.max(m, math.min(y, sh - h - m))
    return math.floor(x), math.floor(y)
end

function Place.candidates(sw, sh, w, h, preferredX, preferredY)
    local m = math.max(24, math.floor(sw * 0.03))
    local list = {
        { x = preferredX, y = preferredY },
        { x = sw - w - m, y = preferredY },
        { x = m, y = preferredY },
        { x = math.floor((sw - w) / 2), y = preferredY },
        { x = preferredX, y = sh - h - Place.margin },
        { x = sw - w - m, y = sh - h - Place.margin },
        { x = m, y = sh - h - Place.margin },
        { x = sw - w - m, y = math.floor((sh - h) / 2) },
        { x = m, y = math.floor((sh - h) / 2) },
        { x = sw - w - m, y = 40 },
        { x = m, y = 40 },
    }
    return list
end

function Place.choose(sw, sh, w, h, preferredX, preferredY, points, scale)
    local blocks = {}
    for _, point in ipairs(points or {}) do blocks[#blocks + 1] = Place.blockOf(point, scale) end
    local best, bestArea
    local list = Place.candidates(sw, sh, w, h, preferredX, preferredY)
    local gap = math.floor(Place.clear * (scale or 1))
    local at = 1
    for _, block in ipairs(blocks) do
        table.insert(list, at + 1, { x = block.x + block.w + gap, y = preferredY })
        table.insert(list, at + 2, { x = block.x - w - gap, y = preferredY })
        at = at + 2
    end
    for index, candidate in ipairs(list) do
        local x, y = candidate.x, candidate.y
        if index > 1 or x < 0 or y < 0 or x + w > sw or y + h > sh then x, y = Place.clamp(sw, sh, x, y, w, h) end
        local rect = { x = x, y = y, w = w, h = h }
        local area = 0
        for _, block in ipairs(blocks) do area = area + Place.overlap(rect, block, math.floor(Place.clear * (scale or 1))) end
        if area == 0 then return x, y, 0 end
        if bestArea == nil or area < bestArea then best, bestArea = { x = x, y = y }, area end
    end
    return best.x, best.y, bestArea
end

function Place.nearest(sw, sh, w, h, anchor, points, scale)
    local blocks = {}
    for _, point in ipairs(points or {}) do blocks[#blocks + 1] = Place.blockOf(point, scale) end
    local gap = math.floor(Place.clear * (scale or 1))
    local list = { { x = anchor.x, y = anchor.y }, { x = anchor.x, y = anchor.y + (anchor.h or h) - h },
        { x = anchor.x, y = sh - h - Place.margin } }
    for _, block in ipairs(blocks) do
        list[#list + 1] = { x = anchor.x, y = block.y - h - gap }
        list[#list + 1] = { x = anchor.x, y = block.y + block.h + gap }
        list[#list + 1] = { x = block.x + block.w + gap, y = anchor.y }
        list[#list + 1] = { x = block.x - w - gap, y = anchor.y }
    end
    local best, bestDistance
    for _, candidate in ipairs(list) do
        local x, y = Place.clamp(sw, sh, candidate.x, candidate.y, w, h)
        if Place.fits(x, y, w, h, points, scale) then
            local distance = math.abs(x - anchor.x) + math.abs(y - anchor.y)
            if bestDistance == nil or distance < bestDistance then best, bestDistance = { x = x, y = y }, distance end
        end
    end
    if best == nil then return nil end
    return best.x, best.y
end

function Place.fits(x, y, w, h, points, scale)
    local rect = { x = x, y = y, w = w, h = h }
    for _, point in ipairs(points or {}) do
        if Place.overlap(rect, Place.blockOf(point, scale), math.floor(Place.clear * (scale or 1))) > 0 then return false end
    end
    return true
end

return Place
