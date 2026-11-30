require "ProjectALife/ClearMod/ALifeClearModWorld"

ProjectALife = ProjectALife or {}

local Core = ProjectALife.ClearMod
local Data = ProjectALife.ClearModData

local Avoid = { px = {}, py = {}, near = 0, lastPlan = {} }
ProjectALife.ClearModAvoid = Avoid

function Avoid.reset()
    Avoid.px, Avoid.py, Avoid.near, Avoid.lastPlan = {}, {}, 0, {}
end

function Avoid.penalty(x, y)
    local cfg = Data.travel
    local radius = cfg.avoidRadius
    local radius2 = radius * radius
    local hard = cfg.hardRadius
    local total = 0
    local px, py = Avoid.px, Avoid.py
    for index = 1, Avoid.near do
        local dx, dy = x - px[index], y - py[index]
        local d2 = dx * dx + dy * dy
        if d2 < radius2 then
            local t = 1 - math.sqrt(d2) / radius
            total = total + cfg.weight * t * t
            if d2 < hard * hard then total = total + cfg.hardPenalty end
        end
    end
    return total
end

function Avoid.segment(ax, ay, bx, by)
    local cfg = Data.travel
    local dx, dy = bx - ax, by - ay
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.05 then return 0, 0 end
    local steps = math.max(1, math.ceil(length / cfg.sampleStep))
    local pen = 0
    for step = 1, steps do
        local t = step / steps
        pen = pen + Avoid.penalty(ax + dx * t, ay + dy * t)
    end
    return length, pen
end

function Avoid.gather(sx, sy, sz, ux, uy, reach, rows)
    local cfg = Data.travel
    local margin = cfg.avoidRadius
    local maxOffset = 0
    for index = 1, #cfg.offsets do
        if math.abs(cfg.offsets[index]) > maxOffset then maxOffset = math.abs(cfg.offsets[index]) end
    end
    local nx, ny = -uy, ux
    local count = 0
    local px, py = Avoid.px, Avoid.py
    local limit = cfg.maxNear
    for index = 1, #rows do
        local row = rows[index]
        if math.abs(row.z - sz) < 1.5 then
            local rx, ry = row.x - sx, row.y - sy
            local along = rx * ux + ry * uy
            if along > -margin and along < reach + margin then
                local lateral = rx * nx + ry * ny
                if lateral > -(maxOffset + margin) and lateral < maxOffset + margin and count < limit then
                    count = count + 1
                    px[count], py[count] = row.x, row.y
                end
            end
        end
    end
    Avoid.near = count
    return count
end

function Avoid.plan(sx, sy, sz, gx, gy, rows, standable)
    local cfg = Data.travel
    local dx, dy = gx - sx, gy - sy
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 0.5 then return "go", nil, nil, 0 end
    local ux, uy = dx / length, dy / length
    local reach = math.min(length, cfg.lookAhead)
    local count = Avoid.gather(sx, sy, sz, ux, uy, reach, rows)
    if count == 0 then return "go", nil, nil, 0 end
    local tx, ty = sx + ux * reach, sy + uy * reach
    local straightLength, straightPen = Avoid.segment(sx, sy, tx, ty)
    if straightPen <= 0 then return "go", nil, nil, 0 end
    local straight = straightLength + straightPen
    local nx, ny = -uy, ux
    local midX, midY = sx + ux * reach * 0.45, sy + uy * reach * 0.45
    local bestCost, bestX, bestY
    for index = 1, #cfg.offsets do
        local offset = cfg.offsets[index]
        local wx, wy = midX + nx * offset, midY + ny * offset
        local ex, ey = tx + nx * offset * 0.6, ty + ny * offset * 0.6
        if standable == nil or standable(wx, wy, sz) then
            local l1, p1 = Avoid.segment(sx, sy, wx, wy)
            local l2, p2 = Avoid.segment(wx, wy, ex, ey)
            local cost = l1 + l2 + p1 + p2
            if bestCost == nil or cost < bestCost then bestCost, bestX, bestY = cost, wx, wy end
        end
    end
    if bestCost ~= nil then
        local gain = straight - bestCost
        if gain >= cfg.detourFloor and gain >= cfg.detourGain * straight then
            return "detour", bestX, bestY, straight
        end
    end
    if straightPen >= cfg.blockedCost then return "wait", nil, nil, straight end
    return "go", nil, nil, straight
end

function Avoid.waitState(uid, now)
    local mark = Core.waits[uid]
    if mark == nil then
        if Core.waitCount >= 96 then Core.waits, Core.waitCount = {}, 0 end
        mark = { n = 0, at = now }
        Core.waits[uid] = mark
        Core.waitCount = Core.waitCount + 1
    end
    return mark
end

function Avoid.verdict(actor, shell, goal, now)
    if not Core.on("clearmod_avoid") or type(goal) ~= "table" then return nil end
    local profile = Core.profile(actor)
    if profile == nil or profile.travel ~= true then return nil end
    local cfg = Data.travel
    local uid = actor.uid
    if uid == nil then return nil end
    local sx, sy, sz = Core.ad("posOf")(shell)
    local gx, gy = tonumber(goal.x), tonumber(goal.y)
    if sx == nil or gx == nil or gy == nil then return nil end
    if (gx - sx) ^ 2 + (gy - sy) ^ 2 < cfg.shortLeg * cfg.shortLeg then return nil end
    Core.noteSeen(Core.keyOf(actor), now)
    local mark = Avoid.waitState(uid, now)
    local metrics = Core.metrics
    metrics.plans = metrics.plans + 1
    local kind, wx, wy = Avoid.plan(sx, sy, sz, gx, gy, Core.ad("rows")(now), Core.ad("standable"))
    mark.at = now
    if kind == "detour" then
        mark.n = 0
        metrics.detours = metrics.detours + 1
        return "detour", { x = wx, y = wy, z = tonumber(goal.z) or sz }
    end
    if kind == "wait" then
        if mark.n < cfg.waitLimit then
            mark.n = mark.n + 1
            metrics.waits = metrics.waits + 1
            return "wait", nil, cfg.waitMs
        end
        mark.n = 0
        metrics.squeezes = metrics.squeezes + 1
        return "go"
    end
    mark.n = 0
    return "go"
end

return Avoid
