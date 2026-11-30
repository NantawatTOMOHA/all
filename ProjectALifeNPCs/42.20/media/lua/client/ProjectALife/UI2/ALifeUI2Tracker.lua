require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Hud"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2Missions"

ProjectALife = ProjectALife or {}

local Tracker = { s = {}, anim = {}, rows = {}, hover = false, wakeUntil = 0, y = nil, publish = nil, plateW = nil, plateH = nil,
    ck = {}, cache = nil, textures = {}, missingAt = {}, arrowNames = {}, edgeNames = {},
    dist = { at = -100000, compass = "" }, stats = { builds = 0, paints = 0, refreshes = 0 },
    firstMs = 12000, changeMs = 4000, flashMs = 3200, tickMs = 600, slideMs = 260, distMs = 250, extraRows = 2, maxSteps = 5, hoverRows = 6 }
ProjectALife.UI2Tracker = Tracker

Tracker.corner = { iconMs = 8000, widthPx = 300, share = 0.22, padPx = 6, bottomPx = 88, bottomShare = 0.08, edgePx = 24 }

if type(ProjectALife.UI2Prefs.addRow) == "function" then ProjectALife.UI2Prefs.addRow({ key = "trackerPlace", label = "Tracker place", values = { "bottom", "top" },
    names = { bottom = "Bottom right", top = "Top right" }, tip = "Corner the task tracker sits in" }) end

function Tracker.lab(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Tracker.cornerOn()
    return Tracker.lab("uitracker_corner")
end

function Tracker.placeMode()
    if ProjectALife.UI2Prefs.get("trackerPlace") == "top" then return "top" end
    return "bottom"
end

function Tracker.bottomMode(corner)
    return corner == true and Tracker.placeMode() == "bottom"
end

function Tracker.cornerWidth(sw)
    return math.min(Tracker.px(Tracker.corner.widthPx), math.floor(sw * Tracker.corner.share))
end

function Tracker.rightEdge(sw, corner)
    if Tracker.bottomMode(corner) then return sw - math.max(Tracker.px(Tracker.corner.edgePx), math.floor(sw * 0.02)) end
    return sw - math.max(Tracker.px(80), math.floor(sw * 0.055))
end

function Tracker.bottomGap(sh)
    return math.max(Tracker.px(Tracker.corner.bottomPx), math.floor(sh * Tracker.corner.bottomShare))
end

function Tracker.avail(sh, corner)
    if Tracker.bottomMode(corner) then return sh - Tracker.bottomGap(sh) - 20 end
    return sh - Tracker.top(sh) - 20
end

function Tracker.pageRect(page)
    if page == nil or type(page.isVisible) ~= "function" or type(page.getWidth) ~= "function" or not page:isVisible() then return nil end
    return page:getX(), page:getY(), page:getWidth(), page:getHeight()
end

function Tracker.overVanilla(x, y)
    if not Tracker.lab("uitracker_yield") then return false end
    for index = 1, 2 do
        local get = getPlayerInventory
        if index == 2 then get = getPlayerLoot end
        if type(get) == "function" then
            local px, py, pw, ph = Tracker.pageRect(get(0))
            if px ~= nil and x >= px and x <= px + pw and y >= py and y <= py + ph then return true end
        end
    end
    return false
end

function Tracker.px(value)
    return ProjectALife.TalkUi.px(value)
end

function Tracker.clean(str)
    return ProjectALife.UI2Missions.clean(str)
end

function Tracker.atan2(y, x)
    if x > 0 then return math.atan(y / x) end
    if x < 0 then
        if y >= 0 then return math.atan(y / x) + math.pi end
        return math.atan(y / x) - math.pi
    end
    if y > 0 then return math.pi / 2 end
    if y < 0 then return -math.pi / 2 end
    return 0
end

function Tracker.wrap(angle)
    while angle > math.pi do angle = angle - math.pi * 2 end
    while angle < -math.pi do angle = angle + math.pi * 2 end
    return angle
end

function Tracker.screenAngle(dx, dy)
    return Tracker.atan2((dx + dy) * 0.5, dx - dy)
end

function Tracker.compass(dx, dy)
    local index = math.floor(Tracker.atan2(dy, dx) / (math.pi * 2) * 8 + 0.5)
    while index < 0 do index = index + 8 end
    while index > 7 do index = index - 8 end
    local Text = ProjectALife.Text
    if index == 0 then return Text.ui("E") end
    if index == 1 then return Text.ui("SE") end
    if index == 2 then return Text.ui("S") end
    if index == 3 then return Text.ui("SW") end
    if index == 4 then return Text.ui("W") end
    if index == 5 then return Text.ui("NW") end
    if index == 6 then return Text.ui("N") end
    return Text.ui("NE")
end

function Tracker.parts(distance)
    if distance < 20 then return nil end
    if distance < 100 then return tostring(math.floor(distance / 5 + 0.5) * 5), "m" end
    if distance < 1000 then return tostring(math.floor(distance / 10 + 0.5) * 10), "m" end
    return string.format("%.1f", distance / 1000), "km"
end

function Tracker.metres(distance)
    local value, unit = Tracker.parts(distance)
    if value == nil then return nil end
    return value .. " " .. unit
end

function Tracker.turn(current, target, rate, dt)
    if current == nil then return target end
    local delta = Tracker.wrap(target - current)
    if math.abs(delta) < 0.002 then return target end
    local keep = rate ^ (math.max(0, dt or 16) / 16)
    return current + delta * (1 - keep)
end

function Tracker.mode()
    local value = ProjectALife.UI2Prefs.get("trackerMode")
    if value == "full" or value == "compact" then return value end
    return "auto"
end

function Tracker.width(sw)
    return math.min(Tracker.px(360), math.floor(sw * 0.28))
end

function Tracker.compactWidth(sw)
    return math.min(Tracker.px(440), math.floor(sw * 0.28))
end

for index = 0, 31 do
    Tracker.arrowNames[index] = string.format("arrow_%02d", index)
    Tracker.edgeNames[index] = string.format("edge_%02d", index)
end

function Tracker.reset()
    Tracker.dropHit()
    Tracker.s, Tracker.anim, Tracker.rows, Tracker.y, Tracker.publish, Tracker.plateW, Tracker.plateH = {}, {}, {}, nil, nil, nil, nil
    Tracker.wakeUntil, Tracker.hover, Tracker.cache, Tracker.ck = 0, false, nil, {}
    Tracker.lastWant, Tracker.plateBox = nil, nil
    Tracker.dist.at = -100000
end

function Tracker.entry(mission, now)
    local s = Tracker.s[mission.id]
    if s == nil then
        s = { state = mission.state, stage = mission.stage, changedAt = -100000, flash = false }
        Tracker.s[mission.id] = s
        Tracker.wakeUntil = math.max(Tracker.wakeUntil, now + Tracker.firstMs)
    elseif s.stage ~= mission.stage or s.state ~= mission.state then
        s.prevStage, s.stage, s.state = s.stage, mission.stage, mission.state
        s.changedAt, s.flash = now, true
        Tracker.wakeUntil = math.max(Tracker.wakeUntil, now + Tracker.changeMs)
    end
    return s
end

Tracker.where = { at = -100000, id = nil, src = nil, text = nil, everyMs = 1000 }
Tracker.dirWords = { "east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east" }

function Tracker.whereOn()
    return Tracker.lab("reportback_marker")
end

function Tracker.dirWord(dx, dy)
    local index = math.floor(Tracker.atan2(dy, dx) / (math.pi * 2) * 8 + 0.5)
    while index < 0 do index = index + 8 end
    while index > 7 do index = index - 8 end
    return ProjectALife.Text.ui(Tracker.dirWords[index + 1])
end

function Tracker.onScreen(target)
    local Hud = ProjectALife.UI2Hud
    if Hud == nil or type(Hud.project) ~= "function" then return false end
    local x, y = Hud.project(target.x, target.y, target.z or 0)
    if x == nil or y == nil then return false end
    local w = type(getPlayerScreenWidth) == "function" and getPlayerScreenWidth(0) or nil
    local h = type(getPlayerScreenHeight) == "function" and getPlayerScreenHeight(0) or nil
    if w == nil or h == nil then return false end
    return x > 0 and y > 0 and x < w and y < h
end

function Tracker.whereText(mission, player)
    if player == nil or type(player.getX) ~= "function" then return nil end
    local target = mission.target
    local dx, dy = target.x - player:getX(), target.y - player:getY()
    local value, unit = Tracker.parts(math.sqrt(dx * dx + dy * dy))
    if value == nil or Tracker.onScreen(target) then return nil end
    local Text = ProjectALife.Text
    local name = Tracker.clean(tostring(mission.who or ""))
    if name == "" or name == "nil" then name = Text.ui("The one who asked") end
    local vars = { name = name, dist = value .. " " .. unit, dir = Tracker.dirWord(dx, dy) }
    if target.kind == "base" then return Text.ui("{name}'s base: {dist} {dir}", vars) end
    if target.kind == "last" then return Text.ui("{name}, last seen: {dist} {dir}", vars) end
    return Text.ui("{name}: {dist} {dir}", vars)
end

function Tracker.whereLine(mission)
    if type(mission) ~= "table" or mission.tree ~= true or mission.stage ~= 2 or type(mission.target) ~= "table" then return nil end
    if tonumber(mission.target.x) == nil or tonumber(mission.target.y) == nil or not Tracker.whereOn() then return nil end
    local w = Tracker.where
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    if w.id == mission.id and w.src == mission.target and now >= w.at and now - w.at < w.everyMs then return w.text end
    w.id, w.src, w.at = mission.id, mission.target, now
    w.text = Tracker.whereText(mission, type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil)
    return w.text
end

function Tracker.info(mission)
    local info = ProjectALife.UI2Missions.trackerText(mission)
    info.objective = Tracker.clean(info.objective)
    info.detail = Tracker.clean(Tracker.whereLine(mission) or info.detail)
    return info
end

function Tracker.titleShare()
    local lab = ProjectALife.Experiments
    if lab ~= nil and lab.enabled("helienter2_title") == true then return 0.55 end
    return 0.3
end

function Tracker.title(mission, width)
    return ProjectALife.UI2Chrome.capsFit(UIFont.Medium, Tracker.clean(ProjectALife.Text.ui(tostring(mission.title or ""))), 0, width)
end

function Tracker.stepRange(count, current)
    local first = 1
    if count > Tracker.maxSteps then first = math.max(1, math.min(count - Tracker.maxSteps + 1, current - 1)) end
    return first, math.min(count, first + Tracker.maxSteps - 1)
end

function Tracker.currentIndex(stages)
    for index, stage in ipairs(stages) do if stage.current then return index end end
    return 1
end

function Tracker.hideFuture(stages, last)
    local experiments = ProjectALife.Experiments
    if experiments == nil or experiments.enabled("task_hide_future") ~= true or type(stages) ~= "table" then return last end
    local shown, open = 0, nil
    for index, stage in ipairs(stages) do
        if index > last then break end
        if stage.current or stage.done then shown = index
        elseif open == nil then open = index end
    end
    if shown == 0 then shown = open or last end
    return shown
end

function Tracker.offset(mission, player)
    local target = mission.target
    if target == nil or player == nil or type(player.getX) ~= "function" then return nil end
    return target.x - player:getX(), target.y - player:getY()
end

function Tracker.repBottom(sw, sh, now)
    local bar = ProjectALife.UI2RepBar
    if bar == nil or bar.pop == nil or type(bar.visible) ~= "function" or not bar.visible(now) then return nil end
    if type(bar.layout) ~= "function" or type(bar.popLines) ~= "function" then return nil end
    local card = bar.layout(sw, sh, bar.popLines(bar.pop), nil)
    return card.x, card.y + card.h
end

function Tracker.top(sh)
    local top = math.max(Tracker.px(112), math.floor(sh * 0.12))
    return math.floor(top / 8 + 0.5) * 8
end

function Tracker.place(L, sw, sh, now)
    local top = Tracker.top(sh)
    local cx, cb = Tracker.repBottom(sw, sh, now)
    if cx ~= nil and cx < L.x + L.w and cx + Tracker.px(296) > L.x then top = math.max(top, cb + 8) end
    if top + L.h > sh - 20 then top = math.max(20, sh - 20 - L.h) end
    return top
end

function Tracker.widgetSize()
    local Kit = ProjectALife.UI2Kit
    local pad = Tracker.px(8)
    local arrow = Tracker.px(44)
    return Tracker.px(80), pad * 2 + Kit.fontH(UIFont.Small) + 4 + arrow + 6 + Kit.fontH(UIFont.Medium), arrow
end

function Tracker.cornerSize(L, sw, icon)
    if L.expanded then return end
    L.pad = Tracker.px(Tracker.corner.padPx)
    if icon then
        L.icon = true
        L.iconCount = tostring(#L.others + 1)
        L.w = L.pad * 2 + L.u + 6 + ProjectALife.UI2Kit.measure(UIFont.Small, L.iconCount)
    else
        L.w = Tracker.cornerWidth(sw)
    end
end

function Tracker.build(sw, sh, mission, others, expanded, now, hover, flash, icon)
    local Kit = ProjectALife.UI2Kit
    local M, Chrome = ProjectALife.UI2Missions, ProjectALife.UI2Chrome
    Tracker.stats.builds = Tracker.stats.builds + 1
    local u, med, big = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium), Kit.fontH(UIFont.Large)
    local pad = Tracker.px(12)
    local L = { w = Tracker.width(sw), pad = pad, u = u, med = med, big = big, expanded = expanded, others = others, flash = flash }
    if not expanded then L.w = Tracker.compactWidth(sw) end
    L.corner = Tracker.cornerOn()
    L.objFont = UIFont.Large
    if L.corner then
        Tracker.cornerSize(L, sw, icon == true)
        pad = L.pad
        L.objFont, L.big = UIFont.Medium, med
    end
    L.right = Tracker.rightEdge(sw, L.corner)
    L.x = math.max(10, L.right - L.w)
    local fit = ProjectALife.JournalUi
    if fit ~= nil and fit.on("journalui_task") then
        L.w = math.min(L.w, sw - 20)
        L.x = fit.clamp(L.x, 10, sw - 10 - L.w)
        L.right = L.x + L.w
    end
    L.fS, L.fM, L.fL = Kit.f(UIFont.Small), Kit.f(UIFont.Medium), Kit.f(L.objFont)
    L.info = Tracker.info(mission)
    L.stages = L.info.stages
    L.cut = Tracker.px(10)
    L.rowH = math.max(Tracker.px(22), med + 3)
    L.box = Tracker.px(12)
    L.widget, L.widgetH, L.arrow = 0, 0, 0
    if mission.target ~= nil then L.widget, L.widgetH, L.arrow = Tracker.widgetSize() end
    local inner = L.w - pad * 2
    L.accent = L.info.lost and "amber" or "optName"
    L.lost = L.info.lost and true or false
    if L.icon then
        L.h = pad * 2 + u
        L.more = 0
        return L
    end
    if not expanded then
        local lineFont, lineH = UIFont.Medium, med
        if L.corner then lineFont, lineH = UIFont.Small, u end
        L.lineH, L.fLine, L.dy = lineH, Kit.f(lineFont), L.corner and 0 or 3
        L.h = pad * 2 + lineH
        L.more = #others
        L.cTitle = Chrome.capsFit(UIFont.Small, Tracker.clean(M.text(mission.title)), 0, math.floor(inner * Tracker.titleShare()))
        if L.corner then L.cTitle = "" end
        local room = inner - lineH - 8 - Kit.measure(UIFont.Small, "9999 m") - (lineH + 12) - 8 - (L.more > 0 and 28 or 0)
        L.cTitleW = Chrome.capsWidth(UIFont.Small, L.cTitle, 0)
        L.objX = L.cTitle ~= "" and L.cTitleW + 10 or 0
        L.cObjective = Kit.fit(lineFont, L.info.objective, room - L.objX)
        L.moreMark = "+" .. tostring(L.more)
        L.labelRoom = Kit.measure(UIFont.Small, "9999 m") + 6
        L.arm = Tracker.px(16)
        return L
    end
    L.textW = inner - Tracker.px(24) - (L.widget > 0 and (L.widget + Tracker.px(10)) or 0)
    L.objective = M.capLines(L.objFont, L.info.objective, L.textW, 2)
    L.hint = M.capLines(UIFont.Small, L.info.detail, L.textW, 2)
    L.word = L.info.word
    L.wordW = Kit.measure(UIFont.Small, L.word)
    local titleRoom = inner - L.wordW - 12
    if L.info.timer ~= nil then titleRoom = titleRoom - Kit.measure(UIFont.Small, "00:00") - 10 end
    L.titleLine = Chrome.capsFit(UIFont.Medium, Tracker.clean(M.text(mission.title)), 0, titleRoom)
    local y = pad
    if flash then
        L.flashY = y
        y = y + u + 6
        Tracker.flashText = Tracker.flashText or string.upper(ProjectALife.Text.ui("Objective updated"))
    end
    L.titleY = y
    y = y + med + 6
    if mission.subtitle ~= nil then
        L.subLine = Kit.fit(UIFont.Small, Tracker.clean(M.text(mission.subtitle)), inner)
        L.subY = y - 3
        y = y + u + 2
    end
    L.objY = y
    local objH = #L.objective * (L.big + 2)
    local hintH = #L.hint > 0 and (#L.hint * (u + 2) + 4) or 0
    L.blockH = math.max(objH + hintH, L.widgetH)
    y = y + L.blockH + 8
    if L.info.timer ~= nil then L.timerY = y; y = y + 6 + 8 end
    L.segY = y
    y = y + 6 + 8
    L.count = #L.stages
    L.first, L.last = 1, 0
    if L.count > 1 then
        L.first, L.last = Tracker.stepRange(L.count, Tracker.currentIndex(L.stages))
        L.last = Tracker.hideFuture(L.stages, L.last)
    end
    L.stepText, L.stepW = {}, {}
    for index = L.first, L.last do
        L.stepText[index] = Kit.fit(UIFont.Medium, Tracker.clean(M.text(L.stages[index].text)), inner - L.box - 14)
        L.stepW[index] = Kit.measure(UIFont.Medium, L.stepText[index])
    end
    L.textH = med
    L.padS = Tracker.px(8)
    L.slide = Tracker.px(28)
    L.shiftPx = Tracker.px(14)
    L.arm = Tracker.px(16)
    L.room = hover and Tracker.hoverRows or Tracker.extraRows
    L.base = y
    local avail = Tracker.avail(sh, L.corner)
    Tracker.stack(L, true, true)
    if L.h > avail then Tracker.stack(L, false, true) end
    if L.h > avail then Tracker.stack(L, false, false) end
    L.extraTitle, L.extraObjective, L.extraX = {}, {}, {}
    for index = 1, L.shown do
        local other = others[index]
        local text = M.trackerText(other)
        local title = Chrome.capsFit(UIFont.Small, Tracker.clean(M.text(other.title)), 0, inner - L.box - 70)
        local titleW = Chrome.capsWidth(UIFont.Small, title, 0)
        L.extraTitle[index] = title
        L.extraX[index] = L.box + 12 + titleW
        L.extraObjective[index] = Kit.fit(UIFont.Small, Tracker.clean(text.objective), math.max(0, inner - L.box - 12 - titleW - 6))
        L.extraLost = L.extraLost or {}
        L.extraLost[index] = text.lost == true
    end
    if L.more > 0 then L.moreText = ProjectALife.Text.ui("{n} more", { n = L.more }) end
    return L
end

function Tracker.stack(L, withSteps, withExtras)
    local y = L.base
    L.steps, L.stepsY, L.extraY, L.shown, L.more = 0, nil, nil, 0, #L.others
    if withSteps and L.last >= L.first then
        L.steps = L.last - L.first + 1
        L.stepsY = y
        y = y + L.steps * L.rowH + 4
    end
    if withExtras and #L.others > 0 then
        L.shown = math.min(#L.others, L.room)
        L.more = #L.others - L.shown
        L.extraY = y
        y = y + 6 + L.shown * L.rowH + (L.more > 0 and L.rowH or 0)
    end
    L.h = y + L.pad
end


function Tracker.rect(el, x, y, w, h, c, a)
    if w > 0 and h > 0 then el:drawRect(x, y, w, h, a, c.r, c.g, c.b) end
end

function Tracker.text(el, str, x, y, c, a, f)
    el:drawText(str, x, y, c.r, c.g, c.b, a, f)
end

function Tracker.right(el, str, x, y, c, a, f)
    el:drawTextRight(str, x, y, c.r, c.g, c.b, a, f)
end

function Tracker.bold(el, str, x, y, c, a, f)
    local T = ProjectALife.UI2Theme
    el:drawText(str, x, y, c.r, c.g, c.b, T.inkAlpha(a), f)
    if T.drawBoldPass() then el:drawText(str, x + 1, y, c.r, c.g, c.b, a, f) end
end

function Tracker.shade(el, str, x, y, c, a, f)
    el:drawText(str, x + 1, y + 1, 0, 0, 0, ProjectALife.UI2Theme.shadeAlpha(a * 0.85), f)
    el:drawText(str, x, y, c.r, c.g, c.b, a, f)
end

function Tracker.heading(angle)
    local index = math.floor(angle / (math.pi * 2) * 32 + 0.5)
    while index < 0 do index = index + 32 end
    while index > 31 do index = index - 32 end
    return index
end

function Tracker.sprite(name, now)
    local cached = Tracker.textures[name]
    if cached ~= nil then return cached end
    local failed = Tracker.missingAt[name]
    if failed ~= nil and now - failed < 5000 then return nil end
    local texture = nil
    if type(getTexture) == "function" then texture = getTexture("media/ui/ProjectALife/Tracker/" .. name .. ".png") end
    if texture == nil then
        Tracker.missingAt[name] = now
        return nil
    end
    Tracker.textures[name] = texture
    return texture
end

function Tracker.arrow(el, cx, cy, size, angle, c, a, now)
    local index = Tracker.heading(angle)
    local fill = Tracker.sprite(Tracker.arrowNames[index], now)
    if fill == nil then
        ProjectALife.UI2Kit.rect(el, cx - 3, cy - 3, 6, 6, c, a)
        return
    end
    local half = math.floor(size / 2)
    local edge = Tracker.sprite(Tracker.edgeNames[index], now)
    if edge ~= nil then el:drawTextureScaled(edge, cx - half, cy - half, size, size, 0.65 * a, 0, 0, 0) end
    el:drawTextureScaled(fill, cx - half, cy - half, size, size, a, c.r, c.g, c.b)
end

function Tracker.mark(el, name, x, y, size, c, a, now)
    local texture = Tracker.sprite(name, now)
    if texture == nil then
        ProjectALife.UI2Kit.rect(el, x + 2, y + 2, size - 4, size - 4, c, a)
        return
    end
    if c == nil then el:drawTextureScaled(texture, x, y, size, size, a, 1, 1, 1)
    else el:drawTextureScaled(texture, x, y, size, size, a, c.r, c.g, c.b) end
end

function Tracker.refresh(mission, player, now)
    local dist = Tracker.dist
    if now - dist.at < Tracker.distMs then return dist end
    Tracker.stats.refreshes = Tracker.stats.refreshes + 1
    dist.at = now
    local dx, dy = Tracker.offset(mission, player)
    if dx == nil then
        dist.angle, dist.value, dist.unit, dist.compass, dist.label = nil, nil, nil, "", nil
        return dist
    end
    dist.angle = Tracker.screenAngle(dx, dy)
    dist.value, dist.unit = Tracker.parts(math.sqrt(dx * dx + dy * dy))
    dist.compass = Tracker.compass(dx, dy)
    dist.label = dist.value ~= nil and (dist.value .. " " .. dist.unit) or string.upper(ProjectALife.Text.ui("Here"))
    local Kit, Chrome = ProjectALife.UI2Kit, ProjectALife.UI2Chrome
    dist.cw = Kit.measure(UIFont.Small, dist.compass)
    dist.vw = dist.value ~= nil and Chrome.boldWidth(UIFont.Medium, dist.value, 0) or 0
    dist.uw = dist.unit ~= nil and Kit.measure(UIFont.Small, dist.unit) or 0
    dist.lw = Chrome.boldWidth(UIFont.Medium, dist.label, 0)
    dist.rw = Kit.measure(UIFont.Small, dist.label)
    return dist
end

function Tracker.clockText(ms)
    local seconds = math.max(0, math.ceil(ms / 1000))
    if Tracker.clockAt ~= seconds then
        Tracker.clockAt = seconds
        Tracker.clockStr = string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
    end
    return Tracker.clockStr
end


function Tracker.plateFlat(el, x, y, w, h, K, accent, a)
    local fill, ink, edge = K.plateFill, K.plateInk, K.plateEdge
    el:drawRect(x, y, w, h, 0.96 * a, fill.r, fill.g, fill.b)
    el:drawRect(x, y, w, math.floor(h * 0.3), 0.35 * a, ink.r, ink.g, ink.b)
    el:drawRectBorder(x, y, w, h, 0.9 * a, edge.r, edge.g, edge.b)
    el:drawRect(x, y, 3, h, a, accent.r, accent.g, accent.b)
end

function Tracker.plate(el, x, y, w, h, cut, accent, a)
    local T = ProjectALife.UI2Theme
    local K = T.skin("tracker")
    if T.unified("tracker") then return Tracker.plateFlat(el, x, y, w, h, K, accent, a) end
    local raised, ink, frame = T.c.raised, T.c.ink, T.c.frame
    local third = math.max(2, math.floor(cut / 3))
    local body = h - cut
    local base = 0.98 * a
    el:drawRect(x, y, w, body, base, raised.r, raised.g, raised.b)
    el:drawRect(x, y + body, w - third, third, base, raised.r, raised.g, raised.b)
    el:drawRect(x, y + body + third, w - third * 2, third, base, raised.r, raised.g, raised.b)
    el:drawRect(x, y + body + third * 2, w - third * 3, h - body - third * 2, base, raised.r, raised.g, raised.b)
    el:drawRect(x, y, w, math.floor(body * 0.4), 0.85 * a, ink.r, ink.g, ink.b)
    el:drawRect(x, y + math.floor(body * 0.4), w, math.floor(body * 0.25), 0.4 * a, ink.r, ink.g, ink.b)
    el:drawRectBorder(x, y, w, body + 1, 0.9 * a, frame.r, frame.g, frame.b)
    el:drawRect(x, y + h - 1, w - cut, 1, 0.9 * a, frame.r, frame.g, frame.b)
    el:drawRect(x, y, 3, body, a, accent.r, accent.g, accent.b)
    local hair = T.c.hair
    local arm = Tracker.cache ~= nil and Tracker.cache.arm or 16
    el:drawRect(x + w - arm, y, arm, 2, 0.9 * a, hair.r, hair.g, hair.b)
    el:drawRect(x + w - 2, y, 2, arm, 0.9 * a, hair.r, hair.g, hair.b)
end

function Tracker.widget(el, x, y, L, dist, a, now, dt)
    local T = ProjectALife.UI2Theme
    if dist.angle == nil then return end
    local K = T.skin("tracker")
    local gold = K.compassHere
    local anim = Tracker.anim
    anim.angle = Tracker.turn(anim.angle, dist.angle, 0.82, dt)
    local pad = L.padS
    local small, med = L.u, L.med
    local line = K.compassFrame
    el:drawRectBorder(x, y, L.widget, L.widgetH, (T.unified("tracker") and 0.7 or 0.9) * a, line.r, line.g, line.b)
    local cx = x + math.floor(L.widget / 2)
    local cy = y + pad + small + 4 + math.floor(L.arrow / 2)
    local rowY = y + L.widgetH - pad - med + 2
    if dist.value ~= nil then
        Tracker.text(el, dist.compass, x + math.floor((L.widget - dist.cw) / 2), y + pad, K.compassText, a, L.fS)
        Tracker.arrow(el, cx, cy, L.arrow, anim.angle, K.compassArrow, a, now)
        local at = x + math.floor((L.widget - dist.vw - dist.uw - 3) / 2)
        Tracker.bold(el, dist.value, at, rowY, K.compassValue, a, L.fM)
        Tracker.text(el, dist.unit, at + dist.vw + 3, rowY + (med - small), K.compassUnit, a, L.fS)
    else
        local pulse = (0.55 + 0.45 * ProjectALife.UI2Kit.pulse(700)) * a
        local size = math.floor(L.arrow * 2 / 3)
        Tracker.mark(el, "bang", cx - math.floor(size / 2), cy - math.floor(size / 2), size, nil, pulse, now)
        Tracker.bold(el, dist.label, x + math.floor((L.widget - dist.lw) / 2), rowY, gold, pulse, L.fM)
    end
end

function Tracker.drawFull(el, x, y, L, mission, s, a, now, dt, dist)
    local T = ProjectALife.UI2Theme
    local info = L.info
    local cx = x + L.pad
    local right = x + L.w - L.pad
    local K = T.skin("tracker")
    local accent = L.lost and K.titleLost or K.title
    local gold, cream = K.flash, K.head
    local fS, fM, fL = L.fS, L.fM, L.fL
    if L.flash then
        Tracker.mark(el, "box", cx, y + L.flashY + 1, L.u, gold, a, now)
        Tracker.bold(el, Tracker.flashText, cx + L.u + 8, y + L.flashY, gold, a, fS)
    end
    Tracker.right(el, L.word, right, y + L.titleY + 3, info.lost and K.wordLost or K.word, a, fS)
    if info.timer ~= nil then
        local left = Tracker.timerLeft(mission, L, now)
        local late = left < (info.limit or 1) * 0.25
        Tracker.right(el, Tracker.clockText(left), right - L.wordW - 10, y + L.titleY + 3, late and K.clockLate or K.clock, a, fS)
    end
    Tracker.bold(el, L.titleLine, cx, y + L.titleY, accent, a, fM)
    if L.subLine ~= nil then Tracker.text(el, L.subLine, cx, y + L.subY, T.skin("tracker").hint, a, fS) end
    local age = now - s.changedAt
    local slide = age < Tracker.slideMs and (1 - age / Tracker.slideMs) or 0
    local oa = a * (1 - slide)
    local ox = math.floor(slide * L.slide)
    local mark = L.big - 2
    if info.optional then Tracker.mark(el, "box", cx + ox, y + L.objY + 1, mark, K.markOptional, oa, now)
    else Tracker.mark(el, "bang", cx + ox, y + L.objY + 1, mark, nil, oa, now) end
    local tc = info.optional and K.headOptional or cream
    local ty = y + L.objY
    for _, line in ipairs(L.objective) do
        Tracker.shade(el, line, cx + mark + 8 + ox, ty, tc, oa, fL)
        ty = ty + L.big + 2
    end
    if #L.hint > 0 then
        ty = ty + 4
        for index, line in ipairs(L.hint) do
            Tracker.text(el, line, cx + mark + 8 + ox, ty, (index == 1 and info.optional) and K.hintLead or K.hint, oa, fS)
            ty = ty + L.u + 2
        end
    end
    if L.widget > 0 then Tracker.widget(el, right - L.widget, y + L.objY, L, dist, a, now, dt) end
    local barW = L.w - L.pad * 2
    if L.timerY ~= nil then
        local fraction = math.max(0, math.min(1, Tracker.timerLeft(mission, L, now) / math.max(1, info.limit or 1)))
        local by = y + L.timerY
        Tracker.rect(el, cx, by, barW, 6, K.timerTrack, 0.55 * a)
        Tracker.rect(el, cx, by, math.floor(barW * fraction), 6, fraction < 0.25 and K.timerLate or K.timerFill, a)
    end
    local cells = math.min(L.count, 12)
    local segW = math.floor((barW - (cells - 1) * 3) / math.max(1, cells))
    local segY = y + L.segY
    Tracker.rect(el, cx, segY, barW, 6, K.segTrack, 0.6 * a)
    for index = 1, cells do
        local sx = cx + (index - 1) * (segW + 3)
        local stage = L.stages[index]
        if stage.done then
            Tracker.rect(el, sx, segY, segW, 6, K.segDone, a)
        elseif stage.current then
            if type(stage.progress) == "number" then
                Tracker.rect(el, sx, segY, segW, 6, K.segCurrent, 0.28 * a)
                Tracker.rect(el, sx, segY, math.floor(segW * math.max(0, math.min(1, stage.progress))), 6, K.segCurrent, a)
            else
                Tracker.rect(el, sx, segY, segW, 6, K.segCurrent, (0.4 + 0.2 * ProjectALife.UI2Kit.pulse(1400)) * a)
            end
        end
    end
    if L.steps > 0 then
        local ry = y + L.stepsY
        local box = L.box
        local textH = L.textH
        for index = L.first, L.last do
            local stage = L.stages[index]
            local text = L.stepText[index]
            local tx = cx + box + 10
            local by = ry + math.floor((L.rowH - box) / 2)
            local ty2 = ry + math.floor((L.rowH - textH) / 2)
            if stage.done then
                local p = (s.prevStage == index) and math.min(1, (now - s.changedAt) / Tracker.tickMs) or 1
                Tracker.mark(el, "tick", cx, by, box, K.stepTick, a * p, now)
                Tracker.text(el, text, tx, ty2, K.stepDone, 0.5 * a, fM)
                Tracker.rect(el, tx, ty2 + math.floor(textH / 2), L.stepW[index], 1, K.stepDone, 0.5 * a)
            elseif stage.current then
                Tracker.rect(el, cx - 6, ry, barW + 12, L.rowH, K.stepCurrentBg, 0.09 * a)
                Tracker.mark(el, "bang", cx, by, box, nil, a, now)
                Tracker.text(el, text, tx, ty2, K.stepCurrent, a, fM)
            else
                Tracker.mark(el, "box", cx, by, box, K.stepNext, 0.8 * a, now)
                Tracker.text(el, text, tx, ty2, K.stepNextText, a, fM)
            end
            ry = ry + L.rowH
        end
    end
    Tracker.drawExtras(el, x, y, L, a, now)
end

function Tracker.drawExtras(el, x, y, L, a, now)
    local K = ProjectALife.UI2Theme.skin("tracker")
    local rows = Tracker.rows
    if L.extraY == nil then
        for index = #rows, 1, -1 do rows[index] = nil end
        return
    end
    local cx = x + L.pad
    local ry = y + L.extraY
    Tracker.rect(el, cx, ry - 3, L.w - L.pad * 2, 1, K.extraRule, 0.6 * a)
    ry = ry + 3
    for index = 1, L.shown do
        local rowC = L.extraLost[index] and K.extraLost or K.extraName
        Tracker.mark(el, "box", cx, ry + 2, L.box, rowC, 0.9 * a, now)
        Tracker.bold(el, L.extraTitle[index], cx + L.box + 8, ry, rowC, a, L.fS)
        if L.extraObjective[index] ~= "" then Tracker.text(el, L.extraObjective[index], cx + L.extraX[index], ry, K.extraObjective, a, L.fS) end
        local row = rows[index]
        if row == nil then row = {}; rows[index] = row end
        row.x, row.y, row.w, row.h, row.id = x, ry - 2, L.w, L.rowH, L.others[index].id
        ry = ry + L.rowH
    end
    for index = #rows, L.shown + 1, -1 do rows[index] = nil end
    if L.more > 0 then Tracker.text(el, L.moreText, cx + L.box + 8, ry, K.extraMore, a, L.fS) end
end

function Tracker.drawCompact(el, x, y, L, mission, a, now, dt, dist)
    local T = ProjectALife.UI2Theme
    local K = T.skin("tracker")
    local info = L.info
    local cx = x + L.pad
    local right = x + L.w - L.pad
    local ty = y + L.pad
    local lineH, dy = L.lineH, L.dy
    local mark = lineH - 2
    if info.optional then Tracker.mark(el, "box", cx, ty, mark, K.markOptional, a, now)
    else Tracker.mark(el, "bang", cx, ty, mark, nil, a, now) end
    if L.more > 0 then
        Tracker.right(el, L.moreMark, right, ty + dy, K.compactMore, a, L.fS)
        right = right - 28
    end
    if dist.angle ~= nil then
        local size = lineH + 8
        local anim = Tracker.anim
        anim.angle = Tracker.turn(anim.angle, dist.angle, 0.82, dt)
        if dist.value ~= nil then Tracker.arrow(el, right - math.floor(size / 2), ty + math.floor(lineH / 2), size, anim.angle, K.compactArrow, a, now)
        else Tracker.mark(el, "bang", right - size + 4, ty, lineH, nil, (0.55 + 0.45 * ProjectALife.UI2Kit.pulse(700)) * a, now) end
        right = right - size - 2
        Tracker.right(el, dist.label, right, ty + dy, K.compactLabel, a, L.fS)
        right = right - L.labelRoom
    end
    local x0 = cx + mark + 8
    if L.cTitle ~= "" then Tracker.bold(el, L.cTitle, x0, ty + dy, L.lost and K.titleLost or K.title, a, L.fS) end
    Tracker.shade(el, L.cObjective, x0 + L.objX, ty, info.optional and K.headOptional or K.head, a, L.fLine)
    for index = #Tracker.rows, 1, -1 do Tracker.rows[index] = nil end
end

function Tracker.drawIcon(el, x, y, L, a, now)
    local K = ProjectALife.UI2Theme.skin("tracker")
    local cx, ty = x + L.pad, y + L.pad
    if L.info.optional then Tracker.mark(el, "box", cx, ty, L.u, K.markOptional, a, now)
    else Tracker.mark(el, "bang", cx, ty, L.u, nil, a, now) end
    Tracker.bold(el, L.iconCount, cx + L.u + 6, ty, L.lost and K.titleLost or K.title, a, L.fS)
    for index = #Tracker.rows, 1, -1 do Tracker.rows[index] = nil end
end


function Tracker.timerLeft(mission, L, now)
    local M = ProjectALife.UI2Missions
    return math.max(0, (mission.remainingMs or 0) - (now - (M.receivedAt or now)))
end

function Tracker.current(M)
    local ck = Tracker.ck
    if ck.source == M.state and ck.received == M.receivedAt and ck.pick ~= nil then return ck.pick, ck.others end
    ck.source, ck.received = M.state, M.receivedAt
    local mission = M.tracked()
    local others = {}
    if mission ~= nil then
        for _, other in ipairs(M.activeMissions()) do
            if other.id ~= mission.id then others[#others + 1] = other end
        end
    end
    ck.pick, ck.others = mission, others
    return mission, others
end

function Tracker.stale(mission, sw, sh, scale, expanded, hover, flash, mode, icon, place)
    local ck = Tracker.ck
    if ck.built == nil or ck.built ~= mission or ck.source ~= ck.builtSource or ck.sw ~= sw or ck.sh ~= sh or ck.scale ~= scale
        or ck.expanded ~= expanded or ck.hover ~= hover or ck.flash ~= flash or ck.mode ~= mode or ck.stage ~= mission.stage
        or ck.state ~= mission.state or ck.count ~= #ck.others or ck.icon ~= icon or ck.place ~= place or ck.where ~= Tracker.whereLine(mission) then
        ck.built, ck.builtSource, ck.sw, ck.sh, ck.scale = mission, ck.source, sw, sh, scale
        ck.expanded, ck.hover, ck.flash, ck.mode, ck.stage, ck.state, ck.count = expanded, hover, flash, mode, mission.stage, mission.state, #ck.others
        ck.icon, ck.place, ck.where = icon, place, Tracker.whereLine(mission)
        return true
    end
    return false
end

function Tracker.slot(L, sw, sh, now)
    if not Tracker.bottomMode(L.corner) then return Tracker.place(L, sw, sh, now) end
    return math.max(20, sh - Tracker.bottomGap(sh) - L.h)
end

function Tracker.folded(mode, want, now)
    if want then Tracker.lastWant = now end
    if mode ~= "auto" or want or not Tracker.cornerOn() then return false end
    return now - (Tracker.lastWant or now) >= Tracker.corner.iconMs
end

Tracker.dragCfg = { fileName = "alife_tracker_pos.txt", slopPx = 4, doubleMs = 400, edgePx = 4 }
Tracker.drag = { pos = nil, loaded = false, down = false, grab = false, active = false, lastClick = nil, saves = 0, resets = 0 }

function Tracker.dragOn()
    return Tracker.lab("tracker_drag")
end

function Tracker.dragLoad()
    local d = Tracker.drag
    if d.loaded then return d.pos end
    d.loaded = true
    if type(getFileReader) ~= "function" then return nil end
    local reader = getFileReader(Tracker.dragCfg.fileName, true)
    if reader == nil then return nil end
    local line = reader:readLine()
    reader:close()
    local rx, by = string.match(tostring(line or ""), "^%s*(%-?%d+)%s+(%-?%d+)%s*$")
    if rx ~= nil then d.pos = { rx = tonumber(rx), by = tonumber(by) } end
    return d.pos
end

function Tracker.dragSave()
    local d = Tracker.drag
    d.saves = d.saves + 1
    if type(getFileWriter) ~= "function" then return false end
    local writer = getFileWriter(Tracker.dragCfg.fileName, true, false)
    if writer == nil then return false end
    if d.pos ~= nil then writer:write(tostring(math.floor(d.pos.rx + 0.5)) .. " " .. tostring(math.floor(d.pos.by + 0.5)) .. "\n") end
    writer:close()
    return true
end

function Tracker.dragReset()
    local d = Tracker.drag
    d.loaded, d.pos, d.active, d.lastClick = true, nil, false, nil
    d.resets = d.resets + 1
    Tracker.y, Tracker.cache = nil, nil
    return Tracker.dragSave()
end

function Tracker.onPlate(x, y)
    local box = Tracker.plateBox
    return box ~= nil and x >= box.left and x <= box.right and y >= box.top and y <= box.bottom
end

function Tracker.dragPoll(sw, sh, now)
    local d = Tracker.drag
    if type(isMouseButtonDown) ~= "function" or type(getMouseX) ~= "function" or type(getMouseY) ~= "function" then return end
    local mx, my = getMouseX(), getMouseY()
    local held = isMouseButtonDown(0) == true
    if held and not d.down then
        d.down, d.active, d.startX, d.startY = true, false, mx, my
        d.grab = Tracker.onPlate(mx, my) and not Tracker.overVanilla(mx, my) and Tracker.hitRow(mx, my) == nil
        if d.grab then
            local box = Tracker.plateBox
            d.offX, d.offY = box.right - mx, box.bottom - my
        end
    elseif held and d.grab then
        if not d.active and math.abs(mx - d.startX) + math.abs(my - d.startY) > Tracker.px(Tracker.dragCfg.slopPx) then d.active = true end
        if d.active then
            d.loaded = true
            d.pos = { rx = sw - (mx + d.offX), by = sh - (my + d.offY) }
        end
    elseif not held and d.down then
        d.down = false
        if d.active then
            d.active = false
            d.lastClick = nil
            Tracker.dragSave()
        elseif d.grab then
            if d.lastClick ~= nil and now - d.lastClick <= Tracker.dragCfg.doubleMs then Tracker.dragReset()
            else d.lastClick = now end
        end
        d.grab = false
    end
end

function Tracker.dragPlace(L, sw, sh, y, now)
    if not Tracker.dragOn() then return y end
    Tracker.dragPoll(sw, sh, now)
    if L.homeX == nil then L.homeX, L.homeRight = L.x, L.right end
    local pos = Tracker.dragLoad()
    if pos == nil then
        L.x, L.right = L.homeX, L.homeRight
        return y
    end
    local edge = Tracker.dragCfg.edgePx
    local right = math.max(L.w + edge, math.min(sw - edge, sw - pos.rx))
    local bottom = math.max(L.h + edge, math.min(sh - edge, sh - pos.by))
    L.x, L.right = right - L.w, right
    local top = bottom - L.h
    if Tracker.drag.active then Tracker.y = top end
    return top
end

function Tracker.paint(layer, sw, sh, dt, now)
    local M, Kit, T = ProjectALife.UI2Missions, ProjectALife.UI2Kit, ProjectALife.UI2Theme
    if ProjectALife.UI2Prefs.get("tracker") == "off" then return end
    local mission, others = Tracker.current(M)
    local show = M.anim.tracker
    local goal = mission ~= nil and 1 or 0
    if show ~= goal then show = Kit.anim(M.anim, "tracker", goal, 0.85, 0) end
    if show < 0.02 or mission == nil then return end
    local player = getSpecificPlayer(0)
    if player == nil then return end
    Tracker.stats.paints = Tracker.stats.paints + 1
    local s = Tracker.entry(mission, now)
    local mouseX = type(getMouseX) == "function" and getMouseX() or -1
    local mouseY = type(getMouseY) == "function" and getMouseY() or -1
    local pub = Tracker.publish
    Tracker.hover = pub ~= nil and mouseX >= pub.hx and mouseX <= pub.hx + pub.hw and mouseY >= pub.y and mouseY <= pub.y + pub.H
    if Tracker.hover and Tracker.overVanilla(mouseX, mouseY) then Tracker.hover = false end
    local mode = Tracker.mode()
    local want = mode == "full" or (mode == "auto" and (now < Tracker.wakeUntil or Tracker.hover))
    local openGoal = want and 1 or 0
    local open = Tracker.anim.open
    if open ~= openGoal then open = Kit.anim(Tracker.anim, "open", openGoal, 0.84, openGoal) end
    local expanded = open >= 0.5
    local icon = Tracker.folded(mode, want, now)
    local place = Tracker.cornerOn() and Tracker.placeMode() or "classic"
    local flash = s.flash and now - s.changedAt < Tracker.flashMs
    local L = Tracker.cache
    if Tracker.stale(mission, sw, sh, ProjectALife.TalkUi.textScale(), expanded, Tracker.hover, flash, mode, icon, place) or L == nil then
        L = Tracker.build(sw, sh, mission, others, expanded, now, Tracker.hover, flash, icon)
        Tracker.cache = L
        Tracker.layoutOut = nil
    end
    local y = Tracker.dragPlace(L, sw, sh, Tracker.slot(L, sw, sh, now), now)
    if Tracker.y ~= y then Tracker.y = Kit.ease(Tracker.y, y, 0.8, dt) end
    local h = Tracker.plateH
    if h ~= L.h then h = Kit.ease(h, L.h, 0.8, dt); Tracker.plateH = h end
    h = math.floor(h + 0.5)
    local pw = Tracker.plateW
    if pw ~= L.w then pw = Kit.ease(pw, L.w, 0.8, dt); Tracker.plateW = pw end
    pw = math.floor(pw + 0.5)
    local x = L.x + math.floor((1 - show) * 40)
    local py = math.floor(Tracker.y + 0.5)
    local a = show * ProjectALife.TalkUi.opacity()
    L.y, L.H = py, h
    Tracker.last = L
    local out = Tracker.layoutOut
    if out == nil then
        out = { x = L.x, w = L.w, H = L.h, h = L.h, info = L.info, u = L.u, med = L.med, extras = {}, more = L.more or 0, extraRows = L.shown or 0,
            title = {}, objective = L.objective or {}, detail = L.hint or {}, radius = 0, pipsY = 0 }
        Tracker.layoutOut = out
        M.layout = out
        local reach = math.max(Tracker.width(sw), Tracker.compactWidth(sw))
        Tracker.publish = { x = L.x, w = L.w, H = L.h, hx = L.right - reach, hw = reach }
        if L.corner then Tracker.publish.hx, Tracker.publish.hw = L.x, L.w end
    end
    out.y = y
    Tracker.publish.y = y
    if Tracker.drag.pos ~= nil and Tracker.dragOn() then Tracker.publish.x, Tracker.publish.hx, Tracker.publish.hw = L.x, L.x, L.w end
    local dist = Tracker.refresh(mission, player, now)
    local TK = T.skin("tracker")
    Tracker.plate(layer, x + L.w - pw, py, pw, h, L.cut, L.lost and TK.stripeLost or TK.stripe, a)
    local box = Tracker.plateBox
    if box == nil then box = {}; Tracker.plateBox = box end
    box.left, box.top, box.right, box.bottom = x + L.w - pw, py, x + L.w, py + h
    local fade = math.abs(open * 2 - 1)
    local ca = a * (fade * fade)
    if math.abs(open - (want and 1 or 0)) < 0.02 then ca, fade = a, 1 end
    local shift = math.floor((1 - fade) * Tracker.px(14))
    if expanded then Tracker.drawFull(layer, x + shift, py, L, mission, s, ca, now, dt, dist)
    elseif L.icon then Tracker.drawIcon(layer, x + shift, py, L, ca, now)
    else Tracker.drawCompact(layer, x + shift, py, L, mission, ca, now, dt, dist) end
    return true
end

function Tracker.hitRow(x, y)
    for _, row in ipairs(Tracker.rows) do
        if x >= row.x and x <= row.x + row.w and y >= row.y and y <= row.y + row.h then return row.id end
    end
    return nil
end

function Tracker.onMouseDown(x, y)
    if #Tracker.rows == 0 or Tracker.overVanilla(x, y) then return false end
    local id = Tracker.hitRow(x, y)
    if id == nil then return false end
    ProjectALife.UI2Missions.track(id)
    return true
end

function Tracker.syncHit(drawn)
    local rows = Tracker.rows
    if drawn ~= true then
        for index = #rows, 1, -1 do rows[index] = nil end
        Tracker.plateBox = nil
    end
    if Tracker.cornerOn() then
        Tracker.hitBox = Tracker.plateBox
        return
    end
    if #rows == 0 then
        Tracker.hitBox = nil
        return
    end
    local left, top, right, bottom = rows[1].x, rows[1].y, rows[1].x + rows[1].w, rows[1].y + rows[1].h
    for index = 2, #rows do
        local row = rows[index]
        left, top = math.min(left, row.x), math.min(top, row.y)
        right, bottom = math.max(right, row.x + row.w), math.max(bottom, row.y + row.h)
    end
    local box = Tracker.rowBox
    if box == nil then box = {}; Tracker.rowBox = box end
    box.left, box.top, box.right, box.bottom = left, top, right, bottom
    Tracker.hitBox = box
end

function Tracker.dropHit()
    Tracker.hitBox, Tracker.plateBox = nil, nil
end

function Tracker.paintAll(layer, sw, sh, dt, now)
    Tracker.syncHit(Tracker.paint(layer, sw, sh, dt, now))
end

ProjectALife.UI2Hud.register("missionTracker", 40, Tracker.paintAll)
if type(ProjectALife.UI2Hud.onClick) == "function" then ProjectALife.UI2Hud.onClick("missionTracker", Tracker.onMouseDown) end

function Tracker.dragDown(x, y)
    if not Tracker.dragOn() or Tracker.overVanilla(x, y) then return false end
    return Tracker.onPlate(x, y) and Tracker.hitRow(x, y) == nil
end
if type(ProjectALife.UI2Hud.onClick) == "function" then ProjectALife.UI2Hud.onClick("missionTrackerDrag", Tracker.dragDown) end

function Tracker.hover(x, y)
    local drag = Tracker.drag
    if drag.down == true or drag.active == true then return true end
    if Tracker.overVanilla(x, y) then return false end
    return Tracker.hitRow(x, y) ~= nil or (Tracker.dragOn() and Tracker.onPlate(x, y))
end
if type(ProjectALife.UI2Hud.onHover) == "function" then ProjectALife.UI2Hud.onHover("missionTracker", Tracker.hover) end

if type(Events) == "table" then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(ProjectALife.TalkUi.guarded(Tracker.reset)) end
end

return Tracker
