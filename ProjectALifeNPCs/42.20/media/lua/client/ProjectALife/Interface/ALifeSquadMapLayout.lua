require "ProjectALife/Admin/ALifeSquadMapGeometry"

ProjectALife = ProjectALife or {}
if ProjectALife.SquadMapLayout then return ProjectALife.SquadMapLayout end

local Layout = {
    cell = 48,
    clusterPx = 14,
    clusterMin = 3,
    maxLabels = 40,
    rings = 3,
    softRings = 0,
    metrics = { passes = 0, placed = 0, hidden = 0, reused = 0 },
}
ProjectALife.SquadMapLayout = Layout

function Layout.order(a, b)
    if a.priority ~= b.priority then return a.priority > b.priority end
    return a.index < b.index
end

function Layout.cellsOf(x, y, w, h)
    local size = Layout.cell
    return math.floor(x / size), math.floor(y / size), math.floor((x + w) / size), math.floor((y + h) / size)
end

function Layout.insert(grid, rect)
    local x0, y0, x1, y1 = Layout.cellsOf(rect[1], rect[2], rect[3], rect[4])
    for cx = x0, x1 do
        for cy = y0, y1 do
            local key = cx * 100003 + cy
            local bucket = grid[key]
            if bucket == nil then
                bucket = {}
                grid[key] = bucket
            end
            bucket[#bucket + 1] = rect
        end
    end
end

function Layout.free(grid, x, y, w, h)
    local overlap = ProjectALife.SquadMapGeometry.overlap
    local x0, y0, x1, y1 = Layout.cellsOf(x, y, w, h)
    for cx = x0, x1 do
        for cy = y0, y1 do
            local bucket = grid[cx * 100003 + cy]
            if bucket ~= nil then
                for index = 1, #bucket do
                    local rect = bucket[index]
                    if overlap(x, y, w, h, rect[1], rect[2], rect[3], rect[4]) then return false end
                end
            end
        end
    end
    return true
end

function Layout.candidates(item)
    local list = {}
    local gap = item.extent + 3
    local w, h = item.w, item.h
    local cx, cy = item.sx, item.sy
    list[1] = { cx + gap, cy - h / 2, false }
    list[2] = { cx - gap - w, cy - h / 2, false }
    list[3] = { cx - w / 2, cy - gap - h, false }
    list[4] = { cx - w / 2, cy + gap, false }
    list[5] = { cx + gap, cy - gap - h + 2, false }
    list[6] = { cx + gap, cy + gap - 2, false }
    list[7] = { cx - gap - w, cy - gap - h + 2, false }
    list[8] = { cx - gap - w, cy + gap - 2, false }
    local rings = item.forced and Layout.rings or Layout.softRings
    for ring = 1, rings do
        local step = ring * (h + 2)
        local push = gap + 4 * ring
        list[#list + 1] = { cx + push, cy - h / 2 - step, true }
        list[#list + 1] = { cx + push, cy - h / 2 + step, true }
        list[#list + 1] = { cx - push - w, cy - h / 2 - step, true }
        list[#list + 1] = { cx - push - w, cy - h / 2 + step, true }
    end
    return list
end

function Layout.place(items, width, height, reserved)
    Layout.metrics.passes = Layout.metrics.passes + 1
    local grid = {}
    for index = 1, #items do
        local item = items[index]
        item.placed, item.leader, item.lx, item.ly = false, false, nil, nil
        Layout.insert(grid, { item.sx - item.extent, item.sy - item.extent, item.extent * 2 + 1, item.extent * 2 + 1 })
    end
    if type(reserved) == "table" then
        for index = 1, #reserved do Layout.insert(grid, reserved[index]) end
    end
    local order = {}
    for index = 1, #items do order[index] = items[index] end
    table.sort(order, Layout.order)
    local placed = 0
    for index = 1, #order do
        local item = order[index]
        if item.w ~= nil and item.w > 0 and (placed < Layout.maxLabels or item.forced == true) then
            local list = Layout.candidates(item)
            for pick = 1, #list do
                local spot = list[pick]
                local x, y = math.floor(spot[1] + 0.5), math.floor(spot[2] + 0.5)
                if x >= 0 and y >= 0 and x + item.w <= width and y + item.h <= height
                        and Layout.free(grid, x, y, item.w, item.h) then
                    item.placed, item.lx, item.ly, item.leader = true, x, y, spot[3]
                    Layout.insert(grid, { x, y, item.w, item.h })
                    placed = placed + 1
                    break
                end
            end
        end
        if not item.placed then Layout.metrics.hidden = Layout.metrics.hidden + 1 end
    end
    Layout.metrics.placed = Layout.metrics.placed + placed
    return placed
end

function Layout.clusters(items, reach)
    local radius = math.max(Layout.clusterPx, math.floor(tonumber(reach) or 0))
    local grid, order = {}, {}
    for index = 1, #items do
        local item = items[index]
        item.cluster = nil
        if not item.pinned then
            order[#order + 1] = item
            local key = math.floor(item.sx / radius) * 100003 + math.floor(item.sy / radius)
            local bucket = grid[key]
            if bucket == nil then
                bucket = {}
                grid[key] = bucket
            end
            bucket[#bucket + 1] = item
        end
    end
    table.sort(order, Layout.order)
    local found = {}
    for index = 1, #order do
        local seed = order[index]
        if seed.cluster == nil then
            local members = { seed }
            seed.cluster = members
            local gx, gy = math.floor(seed.sx / radius), math.floor(seed.sy / radius)
            for dx = -1, 1 do
                for dy = -1, 1 do
                    local bucket = grid[(gx + dx) * 100003 + (gy + dy)]
                    if bucket ~= nil then
                        for pick = 1, #bucket do
                            local other = bucket[pick]
                            if other.cluster == nil then
                                local ox, oy = other.sx - seed.sx, other.sy - seed.sy
                                if ox * ox + oy * oy <= radius * radius then
                                    other.cluster = members
                                    members[#members + 1] = other
                                end
                            end
                        end
                    end
                end
            end
            if #members >= Layout.clusterMin then
                local sumX, sumY = 0, 0
                for pick = 1, #members do
                    sumX = sumX + members[pick].sx
                    sumY = sumY + members[pick].sy
                end
                members.cx, members.cy = sumX / #members, sumY / #members
                found[#found + 1] = members
            else
                for pick = 1, #members do members[pick].cluster = nil end
            end
        end
    end
    return found
end

function Layout.signature(items, scale)
    local hash, count = 0, #items
    for index = 1, count do
        local item = items[index]
        hash = (hash * 31 + item.index * 7 + (item.w or 0)) % 1000003
    end
    return tostring(count) .. ":" .. tostring(hash) .. ":" .. tostring(math.floor((tonumber(scale) or 1) * 50 + 0.5))
end

return Layout
