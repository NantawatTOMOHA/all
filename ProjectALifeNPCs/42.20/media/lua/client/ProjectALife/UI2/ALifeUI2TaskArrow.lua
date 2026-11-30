require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Hud"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2Missions"
require "ProjectALife/UI2/ALifeUI2Tracker"
require "ProjectALife/UI2/ALifeUI2Notify"

ProjectALife = ProjectALife or {}

local A = { st = {}, anim = {}, out = {}, ins = {}, tilePx = { 32, 16 }, nearTiles = 4, noteMs = 6000, flashMs = 1600,
    metrics = { paints = 0, edge = 0, pin = 0, hidden = 0 } }
ProjectALife.TaskArrow = A

ProjectALife.UI2Prefs.addRow({ key = "taskArrow", label = "Task arrow", values = { "on", "off" },
    names = { on = "On", off = "Off" }, tip = "Points at the task you track, with the distance" })

function A.rowOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("journalui_arrow") == true
end

function A.on()
    if not A.rowOn() then return false end
    return ProjectALife.UI2Prefs.get("taskArrow") ~= "off"
end

function A.insets(sw, sh)
    local px = ProjectALife.TalkUi.px
    local notify = ProjectALife.UI2Notify
    local side = notify ~= nil and notify.sidebarWidth() or 64
    local ins = A.ins
    ins.l, ins.r, ins.t, ins.b = side + px(40), px(40), px(40), px(112)
    return ins
end

function A.clampPoint(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function A.atan2(y, x)
    local tracker = ProjectALife.UI2Tracker
    if tracker ~= nil and type(tracker.atan2) == "function" then return tracker.atan2(y, x) end
    return (math.atan2 or math.atan)(y, x)
end

function A.project(player, tx, ty, tz, sw, sh, out)
    local hud = ProjectALife.UI2Hud
    local px, py, pz = player:getX(), player:getY(), player:getZ()
    local ox, oy = hud.project(px, py, pz)
    local sx, sy = hud.project(tx, ty, tz or pz)
    if ox == nil or oy == nil or sx == nil or sy == nil then
        local dx, dy = tx - px, ty - py
        ox, oy = sw / 2, sh / 2
        sx, sy = ox + (dx - dy) * A.tilePx[1], oy + (dx + dy) * A.tilePx[2]
    end
    out.ox, out.oy, out.sx, out.sy = ox, oy, sx, sy
    return out
end

function A.plan(out, sw, sh, ox, oy, tx, ty, ins)
    local left, right, top, bottom = ins.l, sw - ins.r, ins.t, sh - ins.b
    if right < left + 40 then left, right = 20, sw - 20 end
    if bottom < top + 40 then top, bottom = 20, sh - 20 end
    if tx >= left and tx <= right and ty >= top and ty <= bottom then
        out.mode, out.x, out.y = "pin", tx, ty
        out.angle = A.atan2(ty - oy, tx - ox)
        return out
    end
    ox = A.clampPoint(ox, left, right)
    oy = A.clampPoint(oy, top, bottom)
    local vx, vy = tx - ox, ty - oy
    if vx == 0 and vy == 0 then vy = -1 end
    local scale = math.huge
    if vx > 0 then scale = math.min(scale, (right - ox) / vx) elseif vx < 0 then scale = math.min(scale, (left - ox) / vx) end
    if vy > 0 then scale = math.min(scale, (bottom - oy) / vy) elseif vy < 0 then scale = math.min(scale, (top - oy) / vy) end
    out.mode = "edge"
    out.x = A.clampPoint(ox + vx * scale, left, right)
    out.y = A.clampPoint(oy + vy * scale, top, bottom)
    out.angle = A.atan2(vy, vx)
    return out
end

function A.avoid(x, y, half, sw, sh, ins)
    local pub = ProjectALife.UI2Tracker ~= nil and ProjectALife.UI2Tracker.publish or nil
    if pub == nil or pub.y == nil then return x, y end
    local px = ProjectALife.TalkUi.px
    local gap = px(10)
    if x + half > pub.x - gap and x - half < pub.x + pub.w + gap and y + half > pub.y - gap and y - half < pub.y + pub.H + gap then
        local below = pub.y + pub.H + gap + half
        if below <= sh - ins.b then return x, below end
        return pub.x - gap - half, y
    end
    return x, y
end

function A.label(distance)
    if distance < 8 then return nil end
    local value
    if distance < 100 then value = math.floor(distance / 5 + 0.5) * 5
    elseif distance < 1000 then value = math.floor(distance / 10 + 0.5) * 10
    else value = math.floor(distance / 100 + 0.5) * 100 end
    return value
end

function A.labelText(value)
    local st = A.st
    if st.labelValue ~= value or st.labelText == nil then
        st.labelValue = value
        if value == nil then st.labelText = string.upper(ProjectALife.Text.ui("Here"))
        elseif value >= 1000 then st.labelText = string.format("%.1f km", value / 1000)
        else st.labelText = tostring(value) .. " m" end
    end
    return st.labelText
end

function A.noteFor(mission)
    local st = A.st
    if st.mission ~= mission then
        st.mission = mission
        local M = ProjectALife.UI2Missions
        local info = M.trackerText(mission)
        st.objective = ProjectALife.UI2Tracker.clean(info.objective)
    end
    return st.objective
end

function A.track(mission, now)
    local st = A.st
    if st.id ~= mission.id or st.stage ~= mission.stage then
        st.id, st.stage, st.changedAt = mission.id, mission.stage, now
    end
end

function A.goal(mission, target, player)
    if mission == nil or target == nil or player == nil then return 0 end
    if not A.on() then return 0 end
    local notify = ProjectALife.UI2Notify
    if notify ~= nil and notify.quiet() then return 0 end
    if type(player.isDead) == "function" and player:isDead() then return 0 end
    return 1
end

function A.paint(layer, sw, sh, dt, now)
    local M, Kit = ProjectALife.UI2Missions, ProjectALife.UI2Kit
    local mission = M.tracked()
    local target = mission ~= nil and mission.target or nil
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    local goal = A.goal(mission, target, player)
    local show = A.anim.show
    if show == nil and goal == 0 then return end
    if show ~= goal then show = Kit.anim(A.anim, "show", goal, 0.86, 0) end
    if show < 0.02 or mission == nil or target == nil or player == nil then
        A.metrics.hidden = A.metrics.hidden + 1
        return
    end
    A.metrics.paints = A.metrics.paints + 1
    A.track(mission, now)
    local T = Kit.T
    local K = T.skin("missions")
    local ins = A.insets(sw, sh)
    local out = A.out
    local scr = A.project(player, target.x, target.y, target.z, sw, sh, out)
    local dx, dy = target.x - player:getX(), target.y - player:getY()
    local distance = math.sqrt(dx * dx + dy * dy)
    A.plan(out, sw, sh, scr.ox, scr.oy, scr.sx, scr.sy, ins)
    local a = show * ProjectALife.TalkUi.opacity()
    local gold, cream = K.optImportant, K.optCream
    local px = ProjectALife.TalkUi.px
    local st = A.st
    local text = A.labelText(A.label(distance))
    local small = Kit.fontH(UIFont.Small)
    local newly = now - (st.changedAt or -1e9) < A.noteMs
    if out.mode == "pin" then
        A.metrics.pin = A.metrics.pin + 1
        local r = px(9)
        local lift = px(58)
        local cx, cy = math.floor(out.x), math.floor(out.y)
        local pulse = 0.65 + 0.35 * Kit.pulse(1200)
        local head = cy - lift
        Kit.diamond(layer, cx, cy, px(7), gold, 0.16 * a * pulse)
        Kit.rect(layer, cx - 1, head + r, 2, lift - r - px(3), gold, 0.55 * a)
        Kit.diamond(layer, cx, head, r + 2, K.black, 0.55 * a)
        Kit.diamond(layer, cx, head, r, gold, a * pulse)
        Kit.rect(layer, cx - 1, head - px(4), 2, px(5), K.optOnImportant, a)
        Kit.rect(layer, cx - 1, head + px(2), 2, 2, K.optOnImportant, a)
        local tw = Kit.measure(UIFont.Small, text)
        Kit.shadow(layer, text, cx - math.floor(tw / 2), head - r - small - 4, cream, a, UIFont.Small)
        if newly then
            local note = A.noteFor(mission)
            local nw = Kit.measure(UIFont.Small, note)
            Kit.shadow(layer, note, cx - math.floor(nw / 2), head - r - small * 2 - 8, K.text, a, UIFont.Small)
        end
        return
    end
    A.metrics.edge = A.metrics.edge + 1
    local size = px(36)
    local half = math.floor(size / 2) + px(6)
    local ex, ey = A.avoid(out.x, out.y, half, sw, sh, ins)
    if st.mode ~= "edge" then st.x, st.y, st.angle = ex, ey, out.angle end
    st.mode = "edge"
    st.x = Kit.ease(st.x, ex, 0.8, dt)
    st.y = Kit.ease(st.y, ey, 0.8, dt)
    local tracker = ProjectALife.UI2Tracker
    if type(tracker.turn) == "function" then st.angle = tracker.turn(st.angle, out.angle, 0.82, dt) else st.angle = out.angle end
    local cx, cy = math.floor(st.x), math.floor(st.y)
    local plate = size + px(10)
    Kit.cutFill(layer, cx - math.floor(plate / 2), cy - math.floor(plate / 2), plate, plate, px(6), K.optPlate, 0.78 * a)
    Kit.cutFrame(layer, cx - math.floor(plate / 2), cy - math.floor(plate / 2), plate, plate, px(6), K.optSelect, 0.6 * a)
    tracker.arrow(layer, cx, cy, size, st.angle, gold, a, now)
    local tw = Kit.measure(UIFont.Small, text)
    local ly = cy + math.floor(plate / 2) + 3
    if ly + small > sh - px(8) then ly = cy - math.floor(plate / 2) - small - 3 end
    local lx = A.clampPoint(cx - math.floor(tw / 2), 6, sw - tw - 6)
    Kit.shadow(layer, text, lx, ly, cream, a, UIFont.Small)
    if newly then
        local note = Kit.fit(UIFont.Small, A.noteFor(mission), px(220))
        local nw = Kit.measure(UIFont.Small, note)
        local nx = A.clampPoint(cx - math.floor(nw / 2), 6, sw - nw - 6)
        local ny = ly + (ly > cy and (small + 2) or -(small + 2))
        Kit.shadow(layer, note, nx, ny, K.text, a * 0.9, UIFont.Small)
    end
end

ProjectALife.UI2Hud.register("taskArrow", 41, A.paint)

return A
