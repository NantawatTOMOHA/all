require "ProjectALife/Admin/ALifeSquadMapGeometry"

ProjectALife = ProjectALife or {}
if ProjectALife.SquadMapRoutes then return ProjectALife.SquadMapRoutes end

local Routes = {
    cap = 60,
    maxPoints = 8,
    dash = 6,
    gap = 4,
    maxDashes = 12,
    callBudget = 700,
    arrow = 7,
    cosine = 0.9,
    sine = 0.43,
    cache = {},
    order = {},
    stamp = 0,
    prepared = nil,
    fit = { 0, 0, 0, 0, 0, 0, true },
    metrics = { rebuilt = 0, reused = 0, drawn = 0, culled = 0, capped = 0, calls = 0, frames = 0 },
}
ProjectALife.SquadMapRoutes = Routes

function Routes.enabled()
    if Routes.forced ~= nil then return Routes.forced == true end
    local prefs = ProjectALife.MenuPrefs
    return prefs ~= nil and type(prefs.squadRoutesOn) == "function" and prefs.squadRoutesOn() == true
end

function Routes.keyOf(row, index)
    if row.groupId ~= nil then return tostring(row.groupId) end
    if row.siteId ~= nil then return "site:" .. tostring(row.siteId) end
    return "row:" .. tostring(index)
end

function Routes.build(row, previous)
    local Geometry = ProjectALife.SquadMapGeometry
    local pretty = Routes.pretty()
    local flat = Geometry.simplify(row.route, pretty and Routes.prettyPoints or Routes.maxPoints)
    if flat == nil then return nil end
    local minX, minY, maxX, maxY = Geometry.bounds(flat)
    local length = 0
    for index = 3, #flat - 1, 2 do
        local dx, dy = flat[index] - flat[index - 2], flat[index + 1] - flat[index - 1]
        length = length + math.sqrt(dx * dx + dy * dy)
    end
    local entry = { points = flat, minX = minX, minY = minY, maxX = maxX, maxY = maxY, length = length }
    if pretty then Routes.dress(entry, previous) end
    return entry
end

function Routes.prepare(rows)
    Routes.stamp = Routes.stamp + 1
    local Geometry = ProjectALife.SquadMapGeometry
    local order = {}
    if type(rows) == "table" then
        for index = 1, #rows do
            local row = rows[index]
            if type(row) == "table" and type(row.route) == "table" and #row.route >= 4 then
                local key = Routes.keyOf(row, index)
                local moving = row.moving == true
                local signature = Geometry.signature(row.route, moving)
                local entry = Routes.cache[key]
                if entry ~= nil and entry.signature == signature then
                    Routes.metrics.reused = Routes.metrics.reused + 1
                else
                    local built = Routes.build(row, entry)
                    if built ~= nil then
                        built.signature, built.moving = signature, moving
                        entry = built
                        Routes.cache[key] = entry
                        Routes.metrics.rebuilt = Routes.metrics.rebuilt + 1
                    else
                        entry = nil
                        Routes.cache[key] = nil
                    end
                end
                if entry ~= nil then
                    entry.seen, entry.row, entry.key = Routes.stamp, row, key
                    order[#order + 1] = entry
                end
            end
        end
    end
    for key, entry in pairs(Routes.cache) do
        if entry.seen ~= Routes.stamp then Routes.cache[key] = nil end
    end
    Routes.order = order
    Routes.prepared = rows
    return #order
end

function Routes.fitOf(api)
    local fit = Routes.fit
    local ok = pcall(function()
        local x0, y0 = api:worldToUIX(0, 0), api:worldToUIY(0, 0)
        local xa, ya = api:worldToUIX(1000, 0), api:worldToUIY(1000, 0)
        local xb, yb = api:worldToUIX(0, 1000), api:worldToUIY(0, 1000)
        fit[1], fit[2], fit[3] = (xa - x0) / 1000, (xb - x0) / 1000, x0
        fit[4], fit[5], fit[6] = (ya - y0) / 1000, (yb - y0) / 1000, y0
        local px, py = 1234, 4321
        local ex, ey = fit[1] * px + fit[2] * py + fit[3], fit[4] * px + fit[5] * py + fit[6]
        local tx, ty = api:worldToUIX(px, py), api:worldToUIY(px, py)
        fit[7] = math.abs(tx - ex) < 1 and math.abs(ty - ey) < 1
    end)
    if not ok then return nil end
    return fit
end

function Routes.project(fit, api, x, y)
    if fit[7] then return fit[1] * x + fit[2] * y + fit[3], fit[4] * x + fit[5] * y + fit[6] end
    return api:worldToUIX(x, y), api:worldToUIY(x, y)
end

function Routes.visible(entry, fit, api, width, height)
    local ax, ay = Routes.project(fit, api, entry.minX, entry.minY)
    local bx, by = Routes.project(fit, api, entry.maxX, entry.maxY)
    local left, right = math.min(ax, bx), math.max(ax, bx)
    local top, bottom = math.min(ay, by), math.max(ay, by)
    if right < -20 or left > width + 20 or bottom < -20 or top > height + 20 then return false end
    return true, (left + right) / 2, (top + bottom) / 2
end

function Routes.line(panel, x1, y1, x2, y2, alpha, tone, dashed, dashLength)
    local metrics = Routes.metrics
    if not dashed then
        panel:drawLine2(x1, y1, x2, y2, alpha, tone[1], tone[2], tone[3])
        metrics.calls = metrics.calls + 1
        return 1
    end
    local dx, dy = x2 - x1, y2 - y1
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 1 then return 0 end
    local ux, uy = dx / length, dy / length
    local at, calls = 0, 0
    while at < length do
        local stop = math.min(length, at + dashLength)
        panel:drawLine2(x1 + ux * at, y1 + uy * at, x1 + ux * stop, y1 + uy * stop, alpha, tone[1], tone[2], tone[3])
        calls = calls + 1
        at = stop + Routes.gap
    end
    metrics.calls = metrics.calls + calls
    return calls
end

function Routes.arrowhead(panel, x, y, fromX, fromY, alpha, tone)
    local dx, dy = x - fromX, y - fromY
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 1 then return 0 end
    local ux, uy = dx / length, dy / length
    local size, c, s = Routes.arrow, Routes.cosine, Routes.sine
    panel:drawLine2(x, y, x - (ux * c - uy * s) * size, y - (uy * c + ux * s) * size, alpha, tone[1], tone[2], tone[3])
    panel:drawLine2(x, y, x - (ux * c + uy * s) * size, y - (uy * c - ux * s) * size, alpha, tone[1], tone[2], tone[3])
    Routes.metrics.calls = Routes.metrics.calls + 2
    return 2
end

function Routes.pick(candidates, mx, my)
    if #candidates <= Routes.cap then return candidates end
    table.sort(candidates, function(a, b)
        if a.distance ~= b.distance then return a.distance < b.distance end
        return a.entry.key < b.entry.key
    end)
    local kept = {}
    for index = 1, Routes.cap do kept[index] = candidates[index] end
    Routes.metrics.capped = Routes.metrics.capped + (#candidates - Routes.cap)
    return kept
end

function Routes.frameOld(panel, api, rows, view)
    if not Routes.enabled() then return 0 end
    if type(panel.drawLine2) ~= "function" then return 0 end
    if Routes.prepared ~= rows then Routes.prepare(rows) end
    if #Routes.order == 0 then return 0 end
    local fit = Routes.fitOf(api)
    if fit == nil then return 0 end
    Routes.metrics.frames = Routes.metrics.frames + 1
    local width, height = view.width, view.height
    local mx, my = view.mx or width / 2, view.my or height / 2
    local candidates = {}
    for index = 1, #Routes.order do
        local entry = Routes.order[index]
        local inside, cx, cy = Routes.visible(entry, fit, api, width, height)
        if inside then
            local ox, oy = cx - mx, cy - my
            candidates[#candidates + 1] = { entry = entry, distance = ox * ox + oy * oy }
        else
            Routes.metrics.culled = Routes.metrics.culled + 1
        end
    end
    local chosen = Routes.pick(candidates, mx, my)
    local budget = Routes.callBudget
    local hover = view.hoverKey
    local drawn = 0
    for index = 1, #chosen do
        local entry = chosen[index].entry
        if budget <= 0 then break end
        local tone = view.colorOf(entry.row)
        local alpha = 0.6
        local lit = hover ~= nil and hover == entry.key
        if hover ~= nil then alpha = lit and 0.95 or 0.18 end
        if view.selectedKey ~= nil and view.selectedKey == entry.key then alpha, lit = 0.95, true end
        local points = entry.points
        local dashLength = Routes.dash
        local dashed = not entry.moving
        if dashed and entry.length > 0 then
            local scale = math.sqrt(fit[1] * fit[1] + fit[4] * fit[4])
            dashLength = math.max(Routes.dash, entry.length * scale / Routes.maxDashes - Routes.gap)
        end
        local lastX, lastY, previousX, previousY
        for at = 1, #points - 1, 2 do
            local x, y = Routes.project(fit, api, points[at], points[at + 1])
            if lastX ~= nil then
                budget = budget - Routes.line(panel, lastX, lastY, x, y, alpha, tone, dashed, dashLength)
                if lit then
                    budget = budget - Routes.line(panel, lastX, lastY + 1, x, y + 1, alpha, tone, dashed, dashLength)
                end
            end
            previousX, previousY = lastX, lastY
            lastX, lastY = x, y
        end
        if lastX ~= nil and previousX ~= nil then
            budget = budget - Routes.arrowhead(panel, lastX, lastY, previousX, previousY, math.min(1, alpha + 0.2), tone)
        end
        drawn = drawn + 1
    end
    Routes.metrics.drawn = Routes.metrics.drawn + drawn
    return drawn
end

Routes.prettyPoints = 16
Routes.prettyCap = 24
Routes.prettyBudget = 1600
Routes.tailPoints = 10
Routes.tailStep = 8
Routes.arrowEvery = 90
Routes.maxArrows = 5
Routes.dark = { 0.04, 0.04, 0.06 }
Routes.top = {}
Routes.metrics.prettyDrawn = 0

function Routes.pretty()
    if Routes.prettyForced ~= nil then return Routes.prettyForced == true end
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("map_routes_pretty") == true
end

function Routes.dress(entry, previous)
    local n = #entry.points / 2
    entry.n, entry.sx, entry.sy = n, {}, {}
    for i = 1, n do entry.sx[i], entry.sy[i] = 0, 0 end
    local tail = {}
    if previous ~= nil and type(previous.tail) == "table" then
        for i = 1, #previous.tail do tail[i] = previous.tail[i] end
    end
    if previous ~= nil and type(previous.points) == "table" and previous.points[1] ~= nil then
        local hx, hy = previous.points[1], previous.points[2]
        local lx, ly = tail[#tail - 1], tail[#tail]
        local moved = lx == nil or (hx - lx) * (hx - lx) + (hy - ly) * (hy - ly) >= Routes.tailStep * Routes.tailStep
        local ahead = (hx - entry.points[1]) * (hx - entry.points[1]) + (hy - entry.points[2]) * (hy - entry.points[2])
        if moved and ahead > 0 and ahead < 40000 then
            tail[#tail + 1] = hx
            tail[#tail + 1] = hy
        end
    end
    while #tail > Routes.tailPoints * 2 do table.remove(tail, 1) table.remove(tail, 1) end
    entry.tail = tail
end

function Routes.thick(panel, x1, y1, x2, y2, alpha, tone)
    local dx, dy = x2 - x1, y2 - y1
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.5 then return 0 end
    local nx, ny = -dy / length, dx / length
    local dark = Routes.dark
    panel:drawLine2(x1 + nx * 1.3, y1 + ny * 1.3, x2 + nx * 1.3, y2 + ny * 1.3, alpha * 0.75, dark[1], dark[2], dark[3])
    panel:drawLine2(x1 - nx * 1.3, y1 - ny * 1.3, x2 - nx * 1.3, y2 - ny * 1.3, alpha * 0.75, dark[1], dark[2], dark[3])
    panel:drawLine2(x1 + nx * 0.5, y1 + ny * 0.5, x2 + nx * 0.5, y2 + ny * 0.5, alpha, tone[1], tone[2], tone[3])
    panel:drawLine2(x1 - nx * 0.5, y1 - ny * 0.5, x2 - nx * 0.5, y2 - ny * 0.5, alpha, tone[1], tone[2], tone[3])
    Routes.metrics.calls = Routes.metrics.calls + 4
    return 4
end

function Routes.marker(panel, x, y, size, alpha, tone)
    if type(panel.drawRect) ~= "function" then return 0 end
    local dark = Routes.dark
    local h = size / 2
    panel:drawRect(x - h - 1, y - h - 1, size + 2, size + 2, alpha, dark[1], dark[2], dark[3])
    panel:drawRect(x - h, y - h, size, size, alpha, tone[1], tone[2], tone[3])
    Routes.metrics.calls = Routes.metrics.calls + 2
    return 2
end

function Routes.insertTop(entry, distance)
    local top, cap = Routes.top, Routes.prettyCap
    local count = top.count or 0
    local at = count + 1
    if count >= cap then
        if distance >= top[count].distance then return false end
        at = count
    else
        top.count = count + 1
    end
    local slot = top[at]
    if slot == nil then
        slot = { entry = nil, distance = 0 }
        top[at] = slot
    end
    slot.entry, slot.distance = entry, distance
    while at > 1 and top[at - 1].distance > top[at].distance do
        top[at - 1], top[at] = top[at], top[at - 1]
        at = at - 1
    end
    return true
end

function Routes.framePretty(panel, api, rows, view)
    if type(panel.drawLine2) ~= "function" then return 0 end
    if Routes.prepared ~= rows then Routes.prepare(rows) end
    if #Routes.order == 0 then return 0 end
    local fit = Routes.fitOf(api)
    if fit == nil then return 0 end
    local metrics = Routes.metrics
    metrics.frames = metrics.frames + 1
    local width, height = view.width, view.height
    local mx, my = view.mx or width / 2, view.my or height / 2
    local top = Routes.top
    top.count = 0
    local order = Routes.order
    for index = 1, #order do
        local entry = order[index]
        local inside, cx, cy = Routes.visible(entry, fit, api, width, height)
        if inside then
            local ox, oy = cx - mx, cy - my
            Routes.insertTop(entry, ox * ox + oy * oy)
        else
            metrics.culled = metrics.culled + 1
        end
    end
    local budget = Routes.prettyBudget
    local hover, selected = view.hoverKey, view.selectedKey
    local drawn = 0
    for rank = 1, top.count do
        local entry = top[rank].entry
        if budget <= 0 then break end
        if entry.sx == nil then Routes.dress(entry, nil) end
        local tone = view.colorOf(entry.row)
        local alpha = rank <= 8 and 0.85 or 0.55
        local lit = (hover ~= nil and hover == entry.key) or (selected ~= nil and selected == entry.key)
        if hover ~= nil or selected ~= nil then alpha = lit and 0.98 or 0.2 end
        local n, sx, sy, pts = entry.n, entry.sx, entry.sy, entry.points
        for i = 1, n do sx[i], sy[i] = Routes.project(fit, api, pts[2 * i - 1], pts[2 * i]) end
        local tail = entry.tail
        if tail ~= nil and #tail >= 2 then
            local px, py = Routes.project(fit, api, tail[1], tail[2])
            local startX, startY = px, py
            for i = 3, #tail - 1, 2 do
                local x, y = Routes.project(fit, api, tail[i], tail[i + 1])
                budget = budget - Routes.line(panel, px, py, x, y, alpha * 0.4, tone, false)
                px, py = x, y
            end
            budget = budget - Routes.line(panel, px, py, sx[1], sy[1], alpha * 0.4, tone, false)
            budget = budget - Routes.marker(panel, startX, startY, 3, alpha * 0.6, tone)
        elseif n >= 1 then
            budget = budget - Routes.marker(panel, sx[1], sy[1], 3, alpha * 0.6, tone)
        end
        local sinceArrow, arrows = Routes.arrowEvery * 0.5, 0
        for i = 2, n do
            local x1, y1, x2, y2 = sx[i - 1], sy[i - 1], sx[i], sy[i]
            if entry.moving then
                budget = budget - Routes.thick(panel, x1, y1, x2, y2, alpha, tone)
            else
                budget = budget - Routes.line(panel, x1, y1, x2, y2, alpha * 0.8, tone, true, 10)
            end
            local dx, dy = x2 - x1, y2 - y1
            local length = math.sqrt(dx * dx + dy * dy)
            sinceArrow = sinceArrow + length
            if sinceArrow >= Routes.arrowEvery and length >= 14 and arrows < Routes.maxArrows and i < n then
                arrows = arrows + 1
                sinceArrow = 0
                local mxp, myp = (x1 + x2) / 2, (y1 + y2) / 2
                budget = budget - Routes.arrowhead(panel, mxp + dx / length * 4, myp + dy / length * 4,
                    mxp - dx / length * 4, myp - dy / length * 4, math.min(1, alpha + 0.1), tone)
            end
        end
        if n >= 2 then
            budget = budget - Routes.arrowhead(panel, sx[n], sy[n], sx[n - 1], sy[n - 1], math.min(1, alpha + 0.1), tone)
        end
        if n >= 1 then budget = budget - Routes.marker(panel, sx[n], sy[n], 5, math.min(1, alpha + 0.1), tone) end
        drawn = drawn + 1
    end
    metrics.drawn = metrics.drawn + drawn
    metrics.prettyDrawn = metrics.prettyDrawn + drawn
    metrics.capped = metrics.capped + math.max(0, #order - top.count)
    return drawn
end

function Routes.frame(panel, api, rows, view)
    if not Routes.enabled() then return 0 end
    if Routes.pretty() then return Routes.framePretty(panel, api, rows, view) end
    return Routes.frameOld(panel, api, rows, view)
end

return Routes
