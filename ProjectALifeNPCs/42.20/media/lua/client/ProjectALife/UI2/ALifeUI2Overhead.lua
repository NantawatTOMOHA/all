require "ProjectALife/Compat/ALifeModCompat"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeSpeechBubbles"
require "ProjectALife/Talk/ALifeSpeech"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Viewpoint"
require "ProjectALife/UI2/ALifeUI2Hud"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2Subtitles"

ProjectALife = ProjectALife or {}

local O = {
    lines = {}, pool = {}, order = {}, count = 0,
    projectedAt = -1, detected = nil, wanted = false, bridgeFaults = 0, bridgeOff = false,
    modeAt = -1, mode = "engine", bgAlpha = 0.55, opacity = 1, skin = nil, styledAt = -1,
    metrics = { shown = 0, merged = 0, replaced = 0, dropped = 0, engine = 0, culled = 0, stacked = 0, faults = 0 },
}
ProjectALife.UI2Overhead = O

O.settings = {
    maxOnScreen = 4,
    maxStored = 8,
    projectMs = 33,
    modeMs = 250,
    headLift = 0.78,
    anchorGap = 6,
    fadeNear = 8,
    fadeFar = 22,
    minAlpha = 0.35,
    maxTiles = 26,
    holdBaseMs = 1200,
    holdPerCharMs = 45,
    holdMinMs = 2200,
    holdMaxMs = 6000,
    fadeInMs = 150,
    fadeOutMs = 450,
    mergeMs = 4000,
    maxWidth = 280,
    maxRows = 2,
    padX = 7,
    padY = 3,
    gap = 4,
    edge = 4,
    font = "Medium",
    takeEngineText = true,
}

O.centerKinds = { radio = true, system = true }
O.idFragments = { "view" .. "point" }
O.askerName = "ProjectALifeOverhead"
O.maxBridgeFaults = 3

local Bubbles = ProjectALife.SpeechBubbles
if type(Bubbles) ~= "table" or type(Bubbles.show) ~= "function" then return O end

function O.now() return type(getTimestampMs) == "function" and getTimestampMs() or 0 end

function O.row()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled("overhead_text") == true
end

function O.detect()
    if O.detected ~= nil then return O.detected end
    local found = Viewpoint ~= nil and Viewpoint.View ~= nil
    if not found then
        local compat = ProjectALife.ModCompat
        local set = compat ~= nil and type(compat.activeSet) == "function" and compat.activeSet() or nil
        if type(set) == "table" then
            for id in pairs(set) do
                local low = string.lower(tostring(id))
                for _, fragment in ipairs(O.idFragments) do
                    if string.find(low, fragment, 1, true) ~= nil then found = true end
                end
            end
        end
    end
    O.detected = found
    return found
end

function O.live()
    if not O.row() or not O.detect() then return false end
    local view = ProjectALife.UI2Viewpoint
    return view ~= nil and type(view.threeD) == "function" and view.threeD(0) == true
end

function O.bridge()
    if O.bridgeOff then return nil end
    local br = VALCBridge
    if br == nil or type(br.point) ~= "function" or type(br.active) ~= "function" then return nil end
    return br
end

function O.bridgeFault(err)
    O.bridgeFaults = O.bridgeFaults + 1
    O.metrics.faults = O.metrics.faults + 1
    if O.bridgeFaults >= O.maxBridgeFaults and not O.bridgeOff then
        O.bridgeOff = true
        print("[ALIFE-UI2] overhead text: camera bridge off after errors: " .. string.sub(tostring(err), 1, 120))
    end
end

function O.want(on)
    if O.wanted == on then return end
    local br = VALCBridge
    O.wanted = on
    if br == nil or type(br.want) ~= "function" then return end
    local ok, err = pcall(br.want, O.askerName, on)
    if not ok then O.bridgeFault(err) end
end

function O.projector(now)
    now = now or O.now()
    if now - O.modeAt < O.settings.modeMs and now >= O.modeAt then return O.mode end
    O.modeAt = now
    local mode = "engine"
    local br = O.bridge()
    if br ~= nil then
        local ok, on = pcall(br.active)
        if not ok then
            O.bridgeFault(on)
        elseif on == true then
            mode = "bridge"
            if type(br.status) == "function" then
                local okStatus, why = pcall(br.status)
                if okStatus and why ~= nil and tostring(why) ~= "" then mode = "engine" end
            end
        end
    end
    O.mode = mode
    return mode
end

function O.uidOf(shell)
    local speech = ProjectALife.Speech
    if speech == nil or type(speech.variable) ~= "function" then return nil end
    local ok, uid = pcall(speech.variable, shell, "ALifeUID")
    if ok then return uid end
    return nil
end

function O.isPartner(shell, uid)
    if uid == nil or tostring(uid) == "" then uid = O.uidOf(shell) end
    local subs = ProjectALife.UI2Subtitles
    if subs ~= nil and type(subs.talkingTo) == "function" and subs.talkingTo(shell, uid) then return true end
    local menu = ProjectALife.TalkMenu
    local panel = menu ~= nil and menu.instance or nil
    if panel == nil or type(panel.isVisible) ~= "function" or not panel:isVisible() then return false end
    if shell ~= nil and panel.shell == shell then return true end
    return uid ~= nil and tostring(uid) ~= "" and tostring(panel.uid) == tostring(uid)
end

function O.route(shell, kind, uid)
    if shell == nil then return "center" end
    if kind ~= nil and O.centerKinds[kind] == true then return "center" end
    if O.isPartner(shell, uid) then return "center" end
    return "overhead"
end

function O.hold(text)
    local s = O.settings
    return math.max(s.holdMinMs, math.min(s.holdMaxMs, s.holdBaseMs + #text * s.holdPerCharMs))
end

function O.distanceAlpha(dist)
    local s = O.settings
    if dist <= s.fadeNear then return 1 end
    if dist >= s.fadeFar then return s.minAlpha end
    return 1 - (dist - s.fadeNear) / (s.fadeFar - s.fadeNear) * (1 - s.minAlpha)
end

function O.timeAlpha(line, now)
    local s = O.settings
    local alpha = 1
    local age = now - line.at
    if age < s.fadeInMs then alpha = math.max(0, age / s.fadeInMs) end
    if now > line.untilMs then alpha = alpha * math.max(0, 1 - (now - line.untilMs) / s.fadeOutMs) end
    return alpha
end

function O.lineOf(shell)
    for index = 1, #O.lines do
        if O.lines[index].shell == shell then return O.lines[index] end
    end
    return nil
end

function O.release(index)
    local line = table.remove(O.lines, index)
    if line == nil then return end
    line.shell, line.rows, line.on = nil, nil, false
    O.pool[#O.pool + 1] = line
    O.projectedAt = -1
end

function O.clear()
    for index = #O.lines, 1, -1 do O.release(index) end
    for index = #O.order, 1, -1 do O.order[index] = nil end
    O.count = 0
end

function O.take()
    if #O.lines >= O.settings.maxStored then
        local soonest = 1
        for index = 2, #O.lines do
            if O.lines[index].untilMs < O.lines[soonest].untilMs then soonest = index end
        end
        O.release(soonest)
    end
    local line = O.pool[#O.pool]
    if line ~= nil then
        O.pool[#O.pool] = nil
    else
        line = {}
    end
    O.lines[#O.lines + 1] = line
    return line
end

function O.layout(line)
    local Kit, s = ProjectALife.UI2Kit, O.settings
    local font = UIFont ~= nil and UIFont[s.font] or nil
    local rows = Kit.wrap(font, line.text, s.maxWidth)
    if #rows > s.maxRows then
        local rest = rows[s.maxRows]
        for index = s.maxRows + 1, #rows do rest = rest .. " " .. rows[index] end
        local kept = {}
        for index = 1, s.maxRows - 1 do kept[index] = rows[index] end
        kept[s.maxRows] = Kit.fit(font, rest, s.maxWidth)
        rows = kept
    end
    local width = 0
    for index = 1, #rows do width = math.max(width, Kit.measure(font, rows[index])) end
    line.font, line.rows = font, rows
    line.lineH = Kit.fontH(font) + 2
    line.w = width + s.padX * 2 + 2
    line.h = #rows * line.lineH + s.padY * 2
end

function O.add(shell, text, color, kind, uid)
    if type(text) ~= "string" or string.find(text, "%S") == nil then return true end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil or shell == nil then return false end
    local dx, dy = shell:getX() - player:getX(), shell:getY() - player:getY()
    if math.sqrt(dx * dx + dy * dy) > O.settings.maxTiles then
        O.metrics.dropped = O.metrics.dropped + 1
        return true
    end
    local now = O.now()
    if uid == nil or tostring(uid) == "" then uid = O.uidOf(shell) end
    local line = O.lineOf(shell)
    if line ~= nil and line.text == text and now - line.at < O.settings.mergeMs then
        line.untilMs = math.max(line.untilMs, now + O.hold(text))
        O.metrics.merged = O.metrics.merged + 1
        return true
    end
    if line ~= nil then
        O.metrics.replaced = O.metrics.replaced + 1
    else
        line = O.take()
    end
    line.shell, line.text, line.uid, line.kind = shell, text, uid, kind
    line.r, line.g, line.b = Bubbles.colorOf(color, uid)
    line.at, line.untilMs = now, now + O.hold(text)
    line.on, line.dist, line.distA = false, 0, 1
    O.layout(line)
    O.projectedAt = -1
    O.metrics.shown = O.metrics.shown + 1
    return true
end

function O.present(shell)
    if shell == nil then return false end
    local ok, here = pcall(Bubbles.speakerHere, shell)
    return ok and here == true
end

function O.select()
    local order, limit = O.order, O.settings.maxOnScreen
    local stale = #order
    local n = 0
    for index = 1, #O.lines do
        local line = O.lines[index]
        if line.on then
            local at = n
            while at >= 1 and order[at].dist > line.dist do
                order[at + 1] = order[at]
                at = at - 1
            end
            order[at + 1] = line
            n = n + 1
        end
    end
    if n > limit then O.metrics.culled = O.metrics.culled + (n - limit) end
    local keep = math.min(n, limit)
    for index = math.max(stale, n), keep + 1, -1 do order[index] = nil end
    O.count = keep
    return keep
end

function O.overlaps(a, b)
    return a.bx < b.bx + b.w and b.bx < a.bx + a.w and a.by < b.by + b.h and b.by < a.by + a.h
end

function O.stack(sw)
    local s, order = O.settings, O.order
    for i = 1, O.count do
        local a = order[i]
        a.bx = math.floor(a.sx - a.w * 0.5)
        if sw ~= nil then a.bx = math.max(s.edge, math.min(sw - a.w - s.edge, a.bx)) end
        a.by = math.floor(a.sy - a.h - s.anchorGap)
        local moved, passes = true, 0
        while moved and passes <= O.count do
            moved, passes = false, passes + 1
            for j = 1, i - 1 do
                local b = order[j]
                if O.overlaps(a, b) then
                    a.by = b.by - s.gap - a.h
                    moved = true
                    O.metrics.stacked = O.metrics.stacked + 1
                end
            end
        end
    end
end

function O.refresh(now, player, br, sw)
    local s = O.settings
    O.projectedAt = now
    local px, py = player:getX(), player:getY()
    for index = #O.lines, 1, -1 do
        local line = O.lines[index]
        if now > line.untilMs + s.fadeOutMs or not O.present(line.shell) then
            O.release(index)
            O.projectedAt = now
        else
            local shell = line.shell
            local x, y, z = shell:getX(), shell:getY(), shell:getZ()
            local dx, dy = x - px, y - py
            line.dist = math.sqrt(dx * dx + dy * dy)
            line.distA = O.distanceAlpha(line.dist)
            line.on = false
            if line.dist <= s.maxTiles and br ~= nil then
                local ok, q = pcall(br.point, x, y, (z or 0) + s.headLift)
                if not ok then
                    O.bridgeFault(q)
                elseif q ~= nil and q:size() >= 2 then
                    line.sx, line.sy, line.on = q:get(0), q:get(1), true
                end
            end
        end
    end
    O.select()
    O.stack(sw)
    if O.skin == nil or now - O.styledAt >= s.modeMs or now < O.styledAt then
        O.styledAt = now
        O.bgAlpha = ProjectALife.UI2Prefs.backgroundAlpha(0.55)
        O.opacity = ProjectALife.TalkUi.opacity()
        O.skin = ProjectALife.UI2Theme.skin("talk")
    end
end

function O.paint(layer, sw, sh, dt, now)
    local live = O.live()
    local br = nil
    if live then br = O.bridge() end
    O.want(br ~= nil)
    if #O.lines == 0 then return end
    if br == nil or O.projector(now) ~= "bridge" then
        O.clear()
        return
    end
    local player = getSpecificPlayer(0)
    if player == nil then return end
    if O.projectedAt < 0 or now - O.projectedAt >= O.settings.projectMs or now < O.projectedAt then
        O.refresh(now, player, br, sw)
    end
    local Kit, s, K = ProjectALife.UI2Kit, O.settings, O.skin
    if K == nil then return end
    for index = O.count, 1, -1 do
        local line = O.order[index]
        local alpha = O.timeAlpha(line, now) * line.distA * O.opacity
        if alpha > 0.01 and line.rows ~= nil and not (ProjectALife.Text.on() and ProjectALife.Text.rowsBlank(line.rows)) then
            local stem = math.floor(line.sy) - (line.by + line.h)
            if stem > 1 and stem <= s.anchorGap + 2 then
                Kit.rect(layer, math.floor(line.sx), line.by + line.h, 1, stem, line, 0.5 * alpha)
            end
            Kit.roundFill(layer, line.bx, line.by, line.w, line.h, 4, K.black, O.bgAlpha * alpha)
            Kit.rect(layer, line.bx, line.by + 2, 2, line.h - 4, line, 0.9 * alpha)
            for row = 1, #line.rows do
                Kit.shadow(layer, line.rows[row], line.bx + s.padX + 2, line.by + s.padY + (row - 1) * line.lineH, K.text, alpha, line.font)
            end
        end
    end
end

function O.active()
    return O.live() and Bubbles.enabled()
end

O.previousShow = Bubbles.show

function Bubbles.show(shell, text, color, kind, uid)
    if O.active() and O.route(shell, kind, uid) == "overhead" and ProjectALife.UI2Prefs.get("barkSubs") ~= "off" then
        local speech = ProjectALife.Speech
        if speech ~= nil and type(speech.aboardHeli) == "function" and speech.aboardHeli(shell) then return true end
        if O.bridge() ~= nil and O.projector() == "bridge" then
            local ok, handled = pcall(O.add, shell, text, color, kind, uid)
            if ok and handled == true then return true end
            if not ok then O.bridgeFault(handled) end
        end
        O.metrics.engine = O.metrics.engine + 1
        return false
    end
    return O.previousShow(shell, text, color, kind, uid)
end

function O.takeEngine(shell, text, color)
    if not O.settings.takeEngineText or shell == nil or not O.active() then return false end
    if O.bridge() == nil or O.projector() ~= "bridge" then return false end
    if O.route(shell, nil, nil) ~= "overhead" then return false end
    local ok, handled = pcall(O.add, shell, text, color, "directed", nil)
    return ok and handled == true
end

local Speech = ProjectALife.Speech
if type(Speech) == "table" and type(Speech.engineLine) == "function" and type(Speech.engineSay) == "function" then
    O.previousEngineLine = Speech.engineLine
    O.previousEngineSay = Speech.engineSay
    function Speech.engineLine(shell, text, color)
        if O.takeEngine(shell, text, color) then return end
        return O.previousEngineLine(shell, text, color)
    end
    function Speech.engineSay(shell, text)
        if O.takeEngine(shell, text, nil) then return end
        return O.previousEngineSay(shell, text)
    end
end

ProjectALife.UI2Hud.register("overhead", 25, O.paint)

return O
