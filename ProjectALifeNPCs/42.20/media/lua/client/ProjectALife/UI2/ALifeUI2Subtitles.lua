require "ProjectALife/Talk/ALifeSpeechBubbles"
require "ProjectALife/Talk/ALifeSpeech"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Viewpoint"
require "ProjectALife/UI2/ALifeUI2Hud"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2TalkPlace"
require "ProjectALife/UI2/ALifeUI2TextBox"

ProjectALife = ProjectALife or {}

local Subs = { lines = {}, maxLines = 3, cps = 55, metrics = { shown = 0, merged = 0 } }
ProjectALife.UI2Subtitles = Subs

local Bubbles = ProjectALife.SpeechBubbles
if type(Bubbles) ~= "table" or type(Bubbles.show) ~= "function" then return Subs end

function Subs.now() return type(getTimestampMs) == "function" and getTimestampMs() or 0 end

function Subs.add(shell, text, color, kind, uid)
    if type(text) ~= "string" or string.find(text, "%S") == nil then return true end
    if ProjectALife.UI2Prefs.get("barkSubs") == "off" then return true end
    local player = getSpecificPlayer(0)
    if player == nil or shell == nil then return false end
    local dx, dy = shell:getX() - player:getX(), shell:getY() - player:getY()
    local distance = math.sqrt(dx * dx + dy * dy)
    if distance > Bubbles.pinRange() + 10 then return true end
    if uid == nil or tostring(uid) == "" then uid = ProjectALife.Speech.variable(shell, "ALifeUID") end
    local talk = ProjectALife.UI2Talk
    if talk ~= nil and talk.active ~= nil and talk.active:isVisible() and tostring(talk.active.uid) == tostring(uid) then return true end
    local now = Subs.now()
    for _, line in ipairs(Subs.lines) do
        if line.shell == shell and line.text == text and now - line.at < 4000 then
            Subs.metrics.merged = Subs.metrics.merged + 1
            return true
        end
    end
    local r, g, b = Bubbles.colorOf(color, uid)
    local hold = math.max(2600, math.min(9000, 1400 + #text * 55))
    Subs.lines[#Subs.lines + 1] = { shell = shell, text = text, name = Bubbles.nameFor(uid, player), uid = uid,
        r = r, g = g, b = b, at = now, untilMs = now + hold, ambient = kind == "ambient", kind = kind }
    while #Subs.lines > 6 do table.remove(Subs.lines, 1) end
    Subs.metrics.shown = Subs.metrics.shown + 1
    return true
end

Subs.voiceColor = { 0.7, 0.85, 1.0 }

function Subs.voiceOn()
    local lab = ProjectALife.Experiments
    if lab ~= nil and type(lab.enabled) == "function" and lab.enabled("toast_speech_to_subtitles") ~= true then return false end
    return Bubbles.enabled() == true
end

function Subs.voice(name, text, opts)
    if type(text) ~= "string" or string.find(text, "%S") == nil then return true end
    if not Subs.voiceOn() then return false end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil then return false end
    opts = type(opts) == "table" and opts or {}
    local uid = opts.uid
    if (name == nil or name == "") and opts.shell ~= nil then
        uid = uid or ProjectALife.Speech.variable(opts.shell, "ALifeUID")
        name = Bubbles.nameFor(uid, player)
    end
    name = tostring(name or "")
    if name == "" then name = Bubbles.stranger() end
    local now = Subs.now()
    for _, line in ipairs(Subs.lines) do
        if line.voice == true and line.name == name and line.text == text and now - line.at < 4000 then
            Subs.metrics.merged = Subs.metrics.merged + 1
            return true
        end
    end
    local r, g, b = Bubbles.colorOf(type(opts.color) == "table" and opts.color or Subs.voiceColor, uid)
    local hold = math.max(2600, math.min(9000, 1400 + #text * 55))
    Subs.lines[#Subs.lines + 1] = { voice = true, text = text, name = name, uid = uid, r = r, g = g, b = b,
        at = now, untilMs = now + hold, kind = "voice" }
    while #Subs.lines > 6 do table.remove(Subs.lines, 1) end
    Subs.metrics.shown = Subs.metrics.shown + 1
    Subs.metrics.voice = (Subs.metrics.voice or 0) + 1
    return true
end

Subs.previousShow = Bubbles.show

function Subs.talkingTo(shell, uid)
    local talk = ProjectALife.UI2Talk
    local win = talk ~= nil and talk.active or nil
    if win == nil or win.failed ~= nil or type(win.isVisible) ~= "function" or not win:isVisible() then return false end
    if shell ~= nil and win.shell == shell then return true end
    return uid ~= nil and tostring(uid) ~= "" and tostring(win.uid) == tostring(uid)
end

function Bubbles.show(shell, text, color, kind, uid)
    if Subs.talkingTo(shell, uid) then return true end
    local speech = ProjectALife.Speech
    if speech ~= nil and type(speech.aboardHeli) == "function" and speech.aboardHeli(shell) then return true end
    local view = ProjectALife.UI2Viewpoint
    if view ~= nil and view.threeD(0) and Bubbles.enabled() then
        local ok, handled = pcall(Subs.add, shell, text, color, kind, uid)
        if ok and handled == true then return true end
    end
    return Subs.previousShow(shell, text, color, kind, uid)
end

function Subs.side(player, shell)
    if type(player.getForwardDirection) ~= "function" then return 0 end
    local forward = player:getForwardDirection()
    if forward == nil then return 0 end
    local fx, fy = forward:getX(), forward:getY()
    if fx == nil then return 0 end
    local dx, dy = shell:getX() - player:getX(), shell:getY() - player:getY()
    local cross = fx * dy - fy * dx
    local dot = fx * dx + fy * dy
    local angle = (math.atan2 or math.atan)(cross, dot)
    if math.abs(angle) < 0.9 then return 0 end
    if math.abs(angle) > 2.4 then return 2 end
    return angle > 0 and 1 or -1
end

function Subs.arrow(layer, x, y, dir, c, a)
    local Kit = ProjectALife.UI2Kit
    for row = 0, 4 do
        local len = 5 - row
        if dir < 0 then
            Kit.rect(layer, x + row, y - len, 1, len * 2, c, a)
        else
            Kit.rect(layer, x + 4 - row, y - len, 1, len * 2, c, a)
        end
    end
end

function Subs.paint(layer, sw, sh, dt, now)
    if #Subs.lines == 0 then return end
    local Kit, T = ProjectALife.UI2Kit, ProjectALife.UI2Theme
    local K = T.skin("talk")
    local view = ProjectALife.UI2Viewpoint
    for index = #Subs.lines, 1, -1 do
        local line = Subs.lines[index]
        if now > line.untilMs + 600 then table.remove(Subs.lines, index) end
    end
    if not view.threeD(0) then
        local kept = {}
        for _, line in ipairs(Subs.lines) do
            if line.voice == true then kept[#kept + 1] = line end
        end
        Subs.lines = kept
        if #kept == 0 then return end
    end
    local player = getSpecificPlayer(0)
    if player == nil then return end
    local font = UIFont.Medium
    local lineH = Kit.fontH(font) + 6
    local nameFont = UIFont.Small
    local talk = ProjectALife.UI2Talk
    local base = math.floor(sh * 0.86)
    if talk ~= nil and talk.active ~= nil and talk.active:isVisible() then base = math.floor(sh * 0.62) end
    local answer = ProjectALife.UI2Answer
    local stripTop = answer ~= nil and type(answer.topEdge) == "function" and answer.topEdge() or nil
    if stripTop ~= nil then base = math.min(base, stripTop - 10) end
    local hotbar = ProjectALife.UI2TalkPlace.vanilla(sw, sh, now).hotbar
    if hotbar ~= nil then base = math.min(base, hotbar.y - 12) end
    local maxW = math.floor(sw * 0.56)
    local opa = ProjectALife.TalkUi.opacity()
    local first = math.max(1, #Subs.lines - Subs.maxLines + 1)
    local y = base
    for index = #Subs.lines, first, -1 do
        local line = Subs.lines[index]
        local age = now - line.at
        local fade = 1
        if now > line.untilMs then fade = math.max(0, 1 - (now - line.untilMs) / 600) end
        fade = fade * math.min(1, age / 200) * (index == #Subs.lines and 1 or 0.72)
        local softBox = ProjectALife.TextBox
        local lift = 0
        if softBox ~= nil and softBox.on() then
            fade, lift = softBox.fade(age, line.untilMs - line.at)
            fade = fade * (index == #Subs.lines and 1 or 0.72)
        else
            softBox = nil
        end
        local name = tostring(line.name or "")
        local nameW = Kit.measure(nameFont, name)
        local wrapW = math.min(maxW, math.floor(Kit.measure(font, "abcdefghijklmnopqrstuvwxyz ABCDEFGHIJ") / 37 * 44))
        local rows = line.rows
        if rows == nil or line.rowsW ~= wrapW then
            rows = Kit.wrap(font, line.text, wrapW)
            if #rows > 2 then rows = { rows[1], Kit.fit(font, table.concat(rows, " ", 2), wrapW) } end
            line.rows, line.rowsW = rows, wrapW
        end
        local count = #line.text
        if age < 4000 and Kit.animated() then count = math.min(count, math.floor(age * Subs.cps / 1000) + 1) end
        local textW = 0
        for _, row in ipairs(rows) do textW = math.max(textW, Kit.measure(font, row)) end
        local blockH = #rows * lineH
        local total = nameW + 14 + textW
        local x = math.floor((sw - total) / 2)
        local top = y - blockH + lineH
        local rest = top
        if softBox ~= nil then top = top + softBox.drop(lift) end
        local side = 0
        if line.voice ~= true then side = Subs.side(player, line.shell) end
        if softBox ~= nil then
            softBox.box(layer, x - 6, top - 4, total + 12, blockH + 2, line.r, line.g, line.b, ProjectALife.UI2Prefs.backgroundAlpha(0.5), fade * opa)
        else
            local c = { r = line.r, g = line.g, b = line.b }
            Kit.roundFill(layer, x - 16, top - 4, total + 32, blockH + 2, 5, K.black, ProjectALife.UI2Prefs.backgroundAlpha(0.38) * fade * opa)
            Kit.rect(layer, x - 16, top - 2, 2, blockH - 2, c, 0.9 * fade * opa)
        end
        local cells = ProjectALife.UI2BubbleArrow
        if line.voice == true then cells = nil end
        if cells ~= nil and cells.on() then
            cells.subtitle(layer, line, player, softBox ~= nil and x - 6 or x - 16, top, blockH, fade * opa)
        elseif side == -1 then Subs.arrow(layer, x - 30, top + math.floor(blockH / 2) - 2, -1, K.gold, fade * opa)
        elseif side == 1 then Subs.arrow(layer, x + total + 22, top + math.floor(blockH / 2) - 2, 1, K.gold, fade * opa)
        elseif side == 2 then Kit.text(layer, "v", x - 30, top, K.gold, fade * opa) end
        Kit.shadow(layer, name, x, top + math.floor((lineH - Kit.fontH(nameFont)) / 2) - 2, K.gold, fade * opa, nameFont)
        local remaining = count
        for ri, row in ipairs(rows) do
            if remaining <= 0 then break end
            Kit.shadow(layer, Kit.cut(row, remaining), x + nameW + 14, top - 1 + (ri - 1) * lineH, K.text, fade * opa, font)
            remaining = remaining - #row - 1
        end
        y = rest - lineH - 8
    end
end

Subs.previousPaintBox = Bubbles.paintBox

function Bubbles.paintBox(layer, e)
    local alpha = e.alpha
    if alpha <= 0.01 then return end
    if e.viewpointHud == true then return Subs.previousPaintBox(layer, e) end
    if Bubbles.blankEntry(e) then return end
    local Kit, T = ProjectALife.UI2Kit, ProjectALife.UI2Theme
    local K = T.skin("talk")
    local x, y, w, h = e.x, e.y, e.w, e.h
    local shade = layer.shade or 1
    local softBox = ProjectALife.TextBox
    if softBox ~= nil and softBox.on() then
        softBox.box(layer, x + 4, y, w - 8, h, e.r, e.g, e.b, math.max(0.45, ProjectALife.UI2Prefs.backgroundAlpha(0.62)), alpha * shade)
    else
        Kit.rect(layer, x, y, w, h, K.ink, alpha * 0.8 * shade)
        Kit.rect(layer, x, y + math.floor(h * 0.6), w, h - math.floor(h * 0.6), K.black, alpha * 0.22 * shade)
        Kit.rect(layer, x + 1, y + 1, w - 2, 1, K.hair, alpha * 0.18 * shade)
        Kit.frame(layer, x, y, w, h, K.line, alpha * 0.75 * shade)
        layer:drawRect(x, y, e.accentW, h, alpha * 0.95, e.r, e.g, e.b)
    end
    local left = x + e.inner
    local top = y + e.padY
    Bubbles.shadowText(layer, tostring(e.name or ""), left, top, K.gold.r, K.gold.g, K.gold.b, alpha, e.nameFont)
    if e.rightText ~= nil then
        Bubbles.shadowRight(layer, e.rightText, x + w - e.padX, top, K.dim.r, K.dim.g, K.dim.b, alpha, e.nameFont)
    end
    local page = e.pages[e.page]
    if page == nil then return end
    local lineY = top + e.nameH + e.nameGap
    local reveal = math.huge
    if e.page == 1 and e.startMs ~= nil and ProjectALife.UI2Kit.animated() then reveal = math.floor((Subs.now() - e.startMs) * Subs.cps / 1000) + 1 end
    for row = 1, #page do
        if reveal <= 0 then break end
        local text = page[row]
        Bubbles.shadowText(layer, ProjectALife.UI2Kit.cut(text, reveal), left, lineY, e.tr, e.tg, e.tb, alpha, e.textFont)
        reveal = reveal - #text - 1
        lineY = lineY + e.lineH
    end
end

ProjectALife.UI2Hud.register("subtitles", 30, Subs.paint)

return Subs
