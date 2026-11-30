ProjectALife = ProjectALife or {}
if ProjectALife.SquadMapIcons then return ProjectALife.SquadMapIcons end

local Icons = {
    minPx = 12,
    maxPx = 20,
    cosine = { [0] = 1, 0.7071, 0, -0.7071, -1, -0.7071, 0, 0.7071 },
    sine = { [0] = 0, 0.7071, 1, 0.7071, 0, -0.7071, -1, -0.7071 },
    cache = {},
    metrics = { built = 0, drawn = 0 },
    tiers = { { 0.15, 12 }, { 0.3, 14 }, { 0.6, 18 }, { 1.2, 20 } },
}
ProjectALife.SquadMapIcons = Icons

function Icons.pixelSize(scale)
    scale = tonumber(scale) or 1
    for index = 1, #Icons.tiers do
        local tier = Icons.tiers[index]
        if scale < tier[1] then return math.max(Icons.minPx, math.min(Icons.maxPx, tier[2])) end
    end
    return Icons.maxPx
end

function Icons.direction(dx, dy)
    dx, dy = tonumber(dx) or 0, tonumber(dy) or 0
    local ax, ay = math.abs(dx), math.abs(dy)
    if ax == 0 and ay == 0 then return nil end
    local sideways = ay <= ax * 0.4142
    local upright = ax <= ay * 0.4142
    if sideways then return dx >= 0 and 0 or 4 end
    if upright then return dy >= 0 and 2 or 6 end
    if dx >= 0 then return dy >= 0 and 1 or 7 end
    return dy >= 0 and 3 or 5
end

function Icons.heading(row)
    local route = type(row) == "table" and row.route or nil
    if type(route) ~= "table" or #route < 4 then return nil end
    local x0, y0 = tonumber(route[1]), tonumber(route[2])
    if x0 == nil or y0 == nil then return nil end
    for index = 3, #route - 1, 2 do
        local dx, dy = (tonumber(route[index]) or x0) - x0, (tonumber(route[index + 1]) or y0) - y0
        if dx ~= 0 or dy ~= 0 then return Icons.direction(dx, dy) end
    end
    return nil
end

function Icons.paintCar(grid, size)
    local mid = math.floor(size / 2)
    local width = math.max(6, math.floor(size * 0.6))
    local top = mid - math.floor(width / 2)
    local bottom = top + width - 1
    for x = 0, size - 1 do
        local inset = 0
        if x == 0 or x == size - 1 then inset = 2
        elseif x == 1 or x == size - 2 then inset = 1
        elseif x >= size - 4 then inset = 1 end
        for y = top + inset, bottom - inset do grid[y * size + x] = "#" end
    end
    local nub = math.max(2, math.floor(size * 0.18))
    for _, x0 in ipairs({ math.floor(size * 0.14), math.floor(size * 0.64) }) do
        for x = x0, x0 + nub - 1 do
            grid[(top - 1) * size + x] = "o"
            grid[(bottom + 1) * size + x] = "o"
        end
    end
    local glassTop, glassBottom = top + 2, bottom - 2
    local wsA, wsB = math.floor(size * 0.55), math.floor(size * 0.66)
    local rrA, rrB = math.floor(size * 0.24), math.floor(size * 0.31)
    for y = glassTop, glassBottom do
        for x = wsA, wsB do grid[y * size + x] = "o" end
        for x = rrA, rrB do grid[y * size + x] = "o" end
    end
end

function Icons.paintHeli(grid, size)
    local mid = math.floor(size / 2)
    local reachX, reachY = math.max(2.4, size * 0.24), math.max(2, size * 0.17)
    for y = 0, size - 1 do
        for x = 0, size - 1 do
            local ex, ey = (x - mid) / reachX, (y - mid) / reachY
            if ex * ex + ey * ey <= 1.15 then grid[y * size + x] = "#" end
        end
    end
    for x = 0, mid - 1 do grid[mid * size + x] = "#" end
    if size >= 14 then
        for x = 0, 1 do
            grid[(mid - 2) * size + x] = "#"
            grid[(mid - 1) * size + x] = "#"
            grid[(mid + 1) * size + x] = "#"
        end
    end
    local half = math.floor(size / 2) - 1
    for step = -half, half do
        grid[(mid + step) * size + mid + step] = "#"
        grid[(mid - step) * size + mid + step] = "#"
    end
    grid[(mid - 1) * size + mid + 1] = "o"
    grid[mid * size + mid + 1] = "o"
end

function Icons.rotate(grid, size, dir)
    if dir == nil or dir == 0 then return grid end
    local cosine, sine = Icons.cosine[dir], Icons.sine[dir]
    local centre = (size - 1) / 2
    local turned = {}
    for y = 0, size - 1 do
        for x = 0, size - 1 do
            local dx, dy = x - centre, y - centre
            local sx = math.floor(dx * cosine + dy * sine + centre + 0.5)
            local sy = math.floor(-dx * sine + dy * cosine + centre + 0.5)
            if sx >= 0 and sx < size and sy >= 0 and sy < size then
                local kind = grid[sy * size + sx]
                if kind ~= nil then turned[y * size + x] = kind end
            end
        end
    end
    return turned
end

function Icons.runsOf(grid, size)
    local pad = 2
    local wide = size + pad * 2
    local mask = {}
    for index, kind in pairs(grid) do
        local x, y = index % size, math.floor(index / size)
        mask[(y + pad) * wide + x + pad] = kind
    end
    local layers = { shadow = {}, outline = {}, body = {}, detail = {} }
    local first = -math.floor(size / 2) - pad
    for y = 0, wide - 1 do
        local runStart, runKind
        for x = 0, wide do
            local kind = x < wide and mask[y * wide + x] or nil
            local layer
            if kind == nil and x < wide then
                local solid = mask[y * wide + x - 1] ~= nil or mask[y * wide + x + 1] ~= nil
                    or mask[(y - 1) * wide + x] ~= nil or mask[(y + 1) * wide + x] ~= nil
                if solid then
                    layer = "outline"
                elseif mask[(y - 1) * wide + x - 1] ~= nil or mask[(y - 1) * wide + x] ~= nil or mask[y * wide + x - 1] ~= nil then
                    layer = "shadow"
                end
            elseif kind == "#" then
                layer = "body"
            elseif kind == "o" then
                layer = "detail"
            end
            if layer ~= runKind then
                if runKind ~= nil then
                    local list = layers[runKind]
                    list[#list + 1] = { first + runStart, first + y, x - runStart }
                end
                runStart, runKind = x, layer
            end
        end
    end
    local sil = {}
    for y = 0, wide - 1 do
        local runStart
        for x = 0, wide do
            local on = false
            if x < wide then
                on = mask[y * wide + x] ~= nil or mask[y * wide + x - 1] ~= nil or mask[y * wide + x + 1] ~= nil
                    or mask[(y - 1) * wide + x] ~= nil or mask[(y + 1) * wide + x] ~= nil
            end
            if on and runStart == nil then
                runStart = x
            elseif not on and runStart ~= nil then
                sil[#sil + 1] = { first + runStart, first + y, x - runStart }
                runStart = nil
            end
        end
    end
    layers.sil = Icons.merge(sil)
    layers.body = Icons.merge(layers.body)
    layers.detail = Icons.merge(layers.detail)
    return layers
end

function Icons.merge(list)
    local out, open = {}, {}
    for i = 1, #list do
        local run = list[i]
        local key = run[1] * 256 + run[3]
        local last = open[key]
        if last ~= nil and last[2] + last[4] == run[2] then
            last[4] = last[4] + 1
        else
            last = { run[1], run[2], run[3], 1 }
            open[key] = last
            out[#out + 1] = last
        end
    end
    return out
end

function Icons.sprite(name, size, dir)
    size = math.max(Icons.minPx, math.min(Icons.maxPx, math.floor(tonumber(size) or Icons.minPx)))
    local key = name .. ":" .. size .. ":" .. tostring(dir or 0)
    local built = Icons.cache[key]
    if built ~= nil then return built end
    local grid = {}
    if name == "heli" then Icons.paintHeli(grid, size) else Icons.paintCar(grid, size) end
    grid = Icons.rotate(grid, size, dir)
    built = Icons.runsOf(grid, size)
    built.size = size
    built.count = #built.sil + #built.body + #built.detail
    Icons.cache[key] = built
    Icons.metrics.built = Icons.metrics.built + 1
    return built
end

Icons.dir = "media/ui/ProjectALife/SquadMap/"
Icons.texCache = {}
Icons.texSize, Icons.texPad = 24, 3

function Icons.texture(name)
    local cached = Icons.texCache[name]
    if cached ~= nil then return cached or nil end
    local found
    if type(getTexture) == "function" then found = getTexture(Icons.dir .. name .. ".png") end
    Icons.texCache[name] = found or false
    return found
end

function Icons.texSet(kind, dir)
    local byKind = Icons.sets
    if byKind == nil then
        byKind = {}
        Icons.sets = byKind
    end
    local list = byKind[kind]
    if list == nil then
        list = {}
        byKind[kind] = list
    end
    local at = (dir or 0) + 1
    local set = list[at]
    if set == nil then
        local base = kind .. "_h" .. tostring(dir or 0)
        local o, f = Icons.texture(base .. "_o"), Icons.texture(base .. "_f")
        set = (o ~= nil and f ~= nil) and { o = o, f = f } or false
        list[at] = set
    end
    return set or nil
end

function Icons.drawTex(panel, set, size, cx, cy, main, tones, alpha, canvas, tier)
    local scale = size / tier
    local w = math.floor(canvas * scale + 0.5)
    local x, y = math.floor(cx - w / 2 + 0.5), math.floor(cy - w / 2 + 0.5)
    panel:drawTextureScaled(set.o, x, y, w, w, 0.96 * alpha, tones.ink[1], tones.ink[2], tones.ink[3])
    panel:drawTextureScaled(set.f, x, y, w, w, alpha, main[1], main[2], main[3])
    return 2
end

function Icons.softShadow(panel, cx, cy, size, alpha, tone)
    local half = math.floor(size / 2)
    panel:drawRect(cx - half + 2, cy + half, size - 3, 3, alpha, tone[1], tone[2], tone[3])
end

function Icons.paint(panel, layer, cx, cy, alpha, tone)
    for index = 1, #layer do
        local run = layer[index]
        panel:drawRect(cx + run[1], cy + run[2], run[3], run[4] or 1, alpha, tone[1], tone[2], tone[3])
    end
end

function Icons.draw(panel, name, size, dir, cx, cy, main, tones, alpha)
    alpha = alpha or 1
    if Icons.useTextures ~= false and type(panel.drawTextureScaled) == "function" then
        local set = Icons.texSet(name, dir)
        if set ~= nil then
            Icons.metrics.drawn = Icons.metrics.drawn + 1
            return Icons.drawTex(panel, set, size, cx, cy, main, tones, alpha, Icons.texSize + Icons.texPad * 2, Icons.texSize)
        end
    end
    local built = Icons.sprite(name, size, dir)
    Icons.softShadow(panel, cx, cy, size, 0.3 * alpha, tones.black)
    Icons.paint(panel, built.sil, cx, cy, 0.95 * alpha, tones.ink)
    Icons.paint(panel, built.body, cx, cy, alpha, main)
    Icons.paint(panel, built.detail, cx, cy, alpha, tones.ink)
    Icons.metrics.drawn = Icons.metrics.drawn + 1
    return built.count
end

function Icons.cross(panel, cx, cy, half, tone, ink)
    if Icons.useTextures ~= false and type(panel.drawTextureScaled) == "function" then
        local o, f = Icons.texture("cross_o"), Icons.texture("cross_f")
        if o ~= nil and f ~= nil then
            local size = half * 2 + 2
            local w = math.floor((16 + 6) * size / 16 + 0.5)
            local x, y = cx - math.floor(w / 2), cy - math.floor(w / 2)
            panel:drawTextureScaled(o, x, y, w, w, 0.9, ink[1], ink[2], ink[3])
            panel:drawTextureScaled(f, x, y, w, w, 1, tone[1], tone[2], tone[3])
            return
        end
    end
    for step = -half, half do
        panel:drawRect(cx + step - 1, cy + step, 3, 1, 0.9, ink[1], ink[2], ink[3])
        panel:drawRect(cx + step - 1, cy - step, 3, 1, 0.9, ink[1], ink[2], ink[3])
    end
    for step = -half, half do
        panel:drawRect(cx + step, cy + step, 1, 1, 1, tone[1], tone[2], tone[3])
        panel:drawRect(cx + step, cy - step, 1, 1, 1, tone[1], tone[2], tone[3])
    end
end

function Icons.extent(size)
    return math.floor(size / 2) + 2
end

return Icons
