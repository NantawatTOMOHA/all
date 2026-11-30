require "ProjectALife/Core/ALifeHandlers"
require "ISUI/ISPanel"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Keys"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Rows"
require "ProjectALife/UI2/ALifeUI2TalkLook"
require "ProjectALife/UI2/ALifeUI2TalkBar"
require "ProjectALife/UI2/ALifeUI2TalkTone"
require "ProjectALife/UI2/ALifeTalkSurface"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2Pos"

ProjectALife = ProjectALife or {}

local A = {
    ask = nil, leaving = nil, open = false, panel = nil, flash = nil, wasDown = false,
    show = 0, strip = 0, lastMs = nil, hover = nil, hit = nil, failedDraw = false, failedTick = false,
    settings = { bottom = 0.12, chipTop = 0.875, flashMs = 360, maxOptions = 5, minW = 380, maxW = 540,
        slide = 14, wordsFadeMs = 350 },
    metrics = { asks = 0, rejected = 0, replaced = 0, opened = 0, closed = 0, answered = 0, emotes = 0, expired = 0,
        serverClosed = 0, ignoredMouse = 0 },
}
ProjectALife.UI2Answer = A

A.moods = { standoff = "amber", robbery = "red", callout = "teal" }
A.fallback = {
    ink = { r = 0.020, g = 0.030, b = 0.045 }, raised = { r = 0.060, g = 0.085, b = 0.110 },
    line = { r = 0.13, g = 0.31, b = 0.37 }, text = { r = 0.90, g = 0.96, b = 0.97 },
    dim = { r = 0.56, g = 0.68, b = 0.72 }, faint = { r = 0.36, g = 0.46, b = 0.50 },
    gold = { r = 0.20, g = 0.88, b = 0.95 }, amber = { r = 1.00, g = 0.72, b = 0.20 },
    red = { r = 1.00, g = 0.27, b = 0.35 }, teal = { r = 0.20, g = 0.88, b = 0.95 },
}

function A.f(font)
    local ui = ProjectALife.TalkUi
    if ui ~= nil and type(ui.font) == "function" then return ui.font(font) end
    return font
end

function A.px(value)
    local ui = ProjectALife.TalkUi
    if ui ~= nil and type(ui.px) == "function" then return ui.px(value) end
    return value
end

function A.text(s, vars)
    local Text = ProjectALife.Text
    if Text ~= nil and type(Text.ui) == "function" then return Text.ui(s, vars) end
    return tostring(s)
end

function A.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function A.color(name)
    local theme = ProjectALife.UI2Theme
    if theme ~= nil and type(theme.c) == "table" and theme.c[name] ~= nil then return theme.c[name] end
    return A.fallback[name] or A.fallback[A.alias[name] or "text"] or A.fallback.text
end

A.alias = { optNormal = "raised", optSelect = "gold", optImportant = "amber", optRisky = "red", optDark = "ink", optLight = "text", optEdge = "text" }
A.legend = { normal = "optNormal", select = "optSelect", important = "optImportant", risky = "optRisky" }

function A.look(tone, selected)
    local theme = ProjectALife.UI2Theme
    if theme ~= nil and type(theme.tone) == "function" then return theme.tone(tone, selected) end
    local key = tone
    if tone == "normal" or tone == nil then key = selected and "select" or "normal" end
    local solid = key ~= "normal"
    return { fill = A.color(A.legend[key] or "optNormal"), text = solid and A.color(key == "important" and "optDark" or "optLight") or A.color("text"),
        edge = A.color("optEdge"), key = key, solid = solid }
end

A.moodRoles = { standoff = "important", robbery = "danger", callout = "accent" }

function A.mood(kind)
    local theme = ProjectALife.UI2Theme
    if theme ~= nil and type(theme.unified) == "function" and theme.unified("talk") then
        return theme.s[A.moodRoles[kind] or "important"]
    end
    return A.color(A.moods[kind] or "amber")
end

function A.fontH(font)
    local manager = type(getTextManager) == "function" and getTextManager() or nil
    if manager == nil then return 16 end
    return manager:getFontHeight(font)
end

function A.measure(font, str)
    local manager = type(getTextManager) == "function" and getTextManager() or nil
    if manager == nil then return #tostring(str) * 7 end
    return manager:MeasureStringX(font, tostring(str))
end

function A.fit(font, str, width)
    str = tostring(str or "")
    if A.measure(font, str) <= width then return str end
    local low, high = 0, #str
    while low < high do
        local middle = math.ceil((low + high) / 2)
        if A.measure(font, string.sub(str, 1, middle) .. "...") <= width then low = middle else high = middle - 1 end
    end
    return string.sub(str, 1, low) .. "..."
end

function A.wrap(font, str, width, maxLines)
    local lines, line = {}, ""
    for word in string.gmatch(tostring(str or ""), "%S+") do
        local trial = line == "" and word or (line .. " " .. word)
        if line ~= "" and A.measure(font, trial) > width then
            lines[#lines + 1] = line
            line = word
        else
            line = trial
        end
    end
    if line ~= "" then lines[#lines + 1] = line end
    if #lines > maxLines then
        local rest = table.concat(lines, " ", maxLines)
        for index = #lines, maxLines, -1 do lines[index] = nil end
        lines[maxLines] = A.fit(font, rest, width)
    end
    return lines
end

function A.screen()
    local core = type(getCore) == "function" and getCore() or nil
    if core == nil then return 1920, 1080 end
    return core:getScreenWidth(), core:getScreenHeight()
end

function A.ease(current, target, dt, rate)
    local step = math.min(1, dt / rate)
    local value = current + (target - current) * step
    if math.abs(target - value) < 0.01 then return target end
    return value
end

function A.clean(args)
    if type(args) ~= "table" or args.id == nil then return nil end
    local options = {}
    for _, option in ipairs(type(args.options) == "table" and args.options or {}) do
        if type(option) == "table" and option.id ~= nil and #options < A.settings.maxOptions then
            options[#options + 1] = { id = tostring(option.id), label = tostring(option.label or option.id),
                via = option.via == "emote" and "emote" or "choice",
                tone = ProjectALife.UI2TalkTone.kinds[option.tone] == true and option.tone or nil }
        end
    end
    if #options == 0 then return nil end
    local now = A.now()
    local seconds = math.max(1, math.min(args.hold == true and 3600 or 120, tonumber(args.seconds) or 10))
    local kind = A.moods[args.kind] ~= nil and args.kind or "standoff"
    return { id = tostring(args.id), uid = args.uid, name = args.name ~= nil and tostring(args.name) or nil, kind = kind,
        text = tostring(args.text or ""), options = options, seconds = seconds, distance = tonumber(args.distance),
        at = now, untilMs = now + seconds * 1000, autoOpen = args.autoOpen == true }
end

function A.receive(module, command, args)
    if module ~= "ProjectALife" then return false end
    if command == "standoffAsk" then
        local ask = A.clean(args)
        if ask == nil then
            A.metrics.rejected = A.metrics.rejected + 1
            return false
        end
        local route, win = A.route()
        if route ~= "strip" then
            A.take()
            A.metrics.asks = A.metrics.asks + 1
            A.logEnding("received route=" .. tostring(route) .. " autoOpen=" .. tostring(ask.autoOpen), ask)
            local surface = ProjectALife.TalkSurface
            if route == "embed" then
                surface.metrics.embedded = surface.metrics.embedded + 1
                return ProjectALife.UI2TalkAsk.attach(win, ask)
            end
            surface.metrics.deferred = surface.metrics.deferred + 1
            A.deferred = ask
            return true
        end
        A.deferred = nil
        if A.ask ~= nil then A.metrics.replaced = A.metrics.replaced + 1 end
        A.logEnding("received route=strip autoOpen=" .. tostring(ask.autoOpen), ask)
        A.ask, A.flash, A.leaving = ask, nil, nil
        A.metrics.asks = A.metrics.asks + 1
        A.ensure()
        if ask.autoOpen == true then A.setOpen(true) end
        return true
    elseif command == "standoffAskClose" then
        local timerInput = ProjectALife.TalkInput
        if timerInput ~= nil and type(timerInput.askClosed) == "function" then timerInput.askClosed() end
        if type(args) == "table" then
            if A.deferred ~= nil and tostring(args.id) == A.deferred.id then
                A.deferred = nil
                A.metrics.serverClosed = A.metrics.serverClosed + 1
                return true
            end
            local embed = ProjectALife.UI2TalkAsk
            if A.ask == nil and embed ~= nil and embed.onClose(args.id, args.reason or "done") then return true end
        end
        if A.ask == nil or type(args) ~= "table" or tostring(args.id) ~= A.ask.id then return false end
        A.metrics.serverClosed = A.metrics.serverClosed + 1
        if A.flash == nil then A.drop(args.reason or "done") end
        return true
    end
    return false
end

function A.onServerCommand(module, command, args)
    local ok, err = pcall(A.receive, module, command, args)
    if not ok then print("[ALIFE-UI2] answer strip receive failed: " .. string.sub(tostring(err), 1, 160)) end
end

-- a dropped phone-call strip is logged by the phone client (one line per drop)
function A.noteDrop(ask, reason)
    local phones = ProjectALife.PhonesClient
    if ask ~= nil and phones ~= nil and type(phones.onStripDrop) == "function" then phones.onStripDrop(ask, tostring(reason or "done")) end
end

function A.noteToggle(ask, open)
    local phones = ProjectALife.PhonesClient
    if phones ~= nil and type(phones.onStripToggle) == "function" and string.sub(tostring(ask.id), 1, #phones.idPrefix) == phones.idPrefix then
        phones.onStripToggle(open)
    end
end

function A.logEnding(text, ask)
    if ask ~= nil and string.sub(tostring(ask.id), 1, 13) == "RADIO#ending#" then print("[ALIFE-UI2] ending strip " .. text .. " id=" .. tostring(ask.id)) end
end

function A.drop(reason)
    if A.ask == nil then return end
    A.logEnding("dropped reason=" .. tostring(reason) .. " open=" .. tostring(A.open), A.ask)
    A.noteDrop(A.ask, reason)
    A.leaving, A.ask, A.open, A.flash, A.hover = A.ask, nil, false, nil, nil
    A.metrics.closed = A.metrics.closed + 1
    A.lastReason = tostring(reason or "done")
end

function A.route()
    local surface = ProjectALife.TalkSurface
    if surface == nil then return "strip", nil end
    return surface.route(nil)
end

function A.take()
    local ask = A.ask
    if ask ~= nil then A.noteDrop(ask, "taken") end
    A.ask, A.open, A.flash, A.hover, A.leaving, A.deferred = nil, false, nil, nil, nil, nil
    return ask
end

function A.pump()
    local ask = A.deferred
    if ask == nil then return end
    if A.now() >= ask.untilMs then
        A.deferred = nil
        A.metrics.expired = A.metrics.expired + 1
        return
    end
    if A.route() == "strip" then
        A.deferred = nil
        if ProjectALife.TalkSurface ~= nil then ProjectALife.TalkSurface.metrics.promoted = ProjectALife.TalkSurface.metrics.promoted + 1 end
        A.ask, A.flash, A.leaving = ask, nil, nil
        A.ensure()
        if ask.autoOpen == true then A.setOpen(true) end
    end
end

function A.setOpen(open)
    if A.ask == nil then open = false end
    if A.ask ~= nil and (open == true) ~= (A.open == true) then A.noteToggle(A.ask, open == true) end
    if open and not A.open then
        A.metrics.opened = A.metrics.opened + 1
        A.sel, A.openedAt = 1, A.now()
    end
    A.open = open == true
    A.hover = nil
end

function A.moveSel(dir)
    local ask = A.ask
    if ask == nil or A.flash ~= nil or dir == nil or dir == 0 then return false end
    local count = #ask.options
    if count == 0 then return false end
    A.sel = ((A.sel or 1) - 1 + dir + count) % count + 1
    return true
end

function A.rate(kind, rising)
    local ux = ProjectALife.TalkUx
    if ux ~= nil then
        if not ux.fadeOn() then return 1 end
        if rising then return ux.settings.stripInMs end
        return ux.settings.stripOutMs
    end
    if kind == "show" then return 120 end
    return 110
end

function A.rowAlpha(index, chosen, alpha, now)
    local ux = ProjectALife.TalkUx
    if ux == nil or not ux.fadeOn() then return alpha end
    local value = alpha
    if A.openedAt ~= nil then
        value = value * ux.smooth((now - A.openedAt - (index - 1) * ux.settings.rowStaggerMs) / ux.settings.rowMs)
    end
    local flash = A.flash
    if flash ~= nil and not chosen and flash.at ~= nil then
        value = value * (1 - ux.smooth((now - flash.at) / ux.settings.othersMs))
    end
    return value
end

function A.toggle()
    A.setOpen(not A.open)
end

A.keyName = "ALife_AnswerStrip"

function A.registerKey()
    return ProjectALife.UI2Keys.register(A.keyName)
end

function A.boundKey()
    return ProjectALife.UI2Keys.code(A.keyName)
end

function A.keyCap()
    return ProjectALife.UI2Keys.label(A.keyName, "MMB")
end

function A.onKey(key)
    if A.ask == nil or A.flash ~= nil or not ProjectALife.UI2Keys.pressed(A.keyName, key) then return end
    A.toggle()
end

function A.guardedKey(key)
    local ok, err = pcall(A.onKey, key)
    if not ok and not A.failedKey then
        A.failedKey = true
        print("[ALIFE-UI2] answer strip key failed: " .. string.sub(tostring(err), 1, 160))
    end
end

function A.mouseDown()
    if Mouse == nil then return false end
    if type(Mouse.isMiddleDown) == "function" then return Mouse.isMiddleDown() == true end
    if type(Mouse.isMiddlePressed) == "function" then return Mouse.isMiddlePressed() == true end
    return false
end

function A.sendChoice(ask, option)
    local phones = ProjectALife.PhonesClient
    if phones ~= nil and string.sub(tostring(ask.id), 1, #phones.idPrefix) == phones.idPrefix then
        return phones.onChoice(ask.id, option.id) == true
    end
    local args = { id = ask.id, uid = ask.uid, option = option.id }
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil then return false end
    if type(isClient) == "function" and isClient() == true then
        if type(sendClientCommand) ~= "function" then return false end
        sendClientCommand(player, "ProjectALife", "standoffAnswer", args)
        return true
    end
    local input = ProjectALife.TalkInput
    if input ~= nil and type(input.local_) == "table" and type(input.local_.standoffAnswer) == "function"
            and type(input.deliver) == "function" then
        return input.deliver("standoffAnswer", args) == true
    end
    local channel = ProjectALife.AnswerChannel
    if channel ~= nil and type(channel.onAnswer) == "function" then
        local ok, result = pcall(channel.onAnswer, player, args)
        return ok and result ~= false
    end
    return false
end

function A.sendEmote(option)
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil then return false end
    if type(player.playEmote) == "function" then pcall(player.playEmote, player, option.id) end
    local input = ProjectALife.TalkInput
    if input ~= nil and type(input.deliver) == "function" then return input.deliver("talkEmote", { emote = option.id }) == true end
    if type(isClient) == "function" and isClient() == true and type(sendClientCommand) == "function" then
        sendClientCommand(player, "ProjectALife", "talkEmote", { emote = option.id })
        return true
    end
    return false
end

function A.pick(index)
    local ask = A.ask
    if ask == nil or A.flash ~= nil then return false end
    local option = ask.options[index]
    if option == nil then return false end
    local sent
    if option.via == "emote" then
        sent = A.sendEmote(option)
        A.metrics.emotes = A.metrics.emotes + 1
    else
        sent = A.sendChoice(ask, option)
        A.metrics.answered = A.metrics.answered + 1
    end
    A.flash = { index = index, untilMs = A.now() + A.settings.flashMs, sent = sent, at = A.now() }
    return sent
end

function A.idleSkip()
    if A.ask ~= nil or A.deferred ~= nil or A.flash ~= nil or A.panel ~= nil or A.open == true
            or A.show > 0 or A.strip > 0 then
        return false
    end
    local store = A.hurtStore
    if store ~= nil and store.health ~= nil then return false end
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("perf14_ui2answer_idle") ~= true then return false end
    A.idleSeen = true
    return true
end

function A.tick()
    if A.idleSkip() then return end
    local now = A.now()
    local down = A.mouseDown()
    if A.idleSeen == true then
        A.idleSeen = false
        A.wasDown, A.lastMs = down, nil
    end
    if down and not A.wasDown then
        if A.ask ~= nil and A.flash == nil then A.toggle() else A.metrics.ignoredMouse = A.metrics.ignoredMouse + 1 end
    end
    A.wasDown = down
    A.pump()
    if A.ask ~= nil then
        A.hurtStore = A.hurtStore or {}
        local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
        if (ProjectALife.Experiments == nil or ProjectALife.Experiments.enabled("qaport_ui_keys")) and (player == nil or (type(player.isDead) == "function" and player:isDead())) then
            A.drop("dead")
        elseif ProjectALife.UI2Prefs.get("closeOnHit") == "on" and ProjectALife.UI2Kit.hurtNow(A.hurtStore, player) then
            A.drop("hurt")
        end
    elseif A.hurtStore ~= nil then
        A.hurtStore.health = nil
    end
    if A.flash ~= nil and now >= A.flash.untilMs then A.drop("answered") end
    if A.ask ~= nil and A.flash == nil and now >= A.ask.untilMs then
        A.metrics.expired = A.metrics.expired + 1
        A.drop("timeout")
    end
    local dt = A.lastMs ~= nil and math.max(0, math.min(100, now - A.lastMs)) or 16
    A.lastMs = now
    A.show = A.ease(A.show, A.ask ~= nil and 1 or 0, dt, A.rate("show", A.ask ~= nil))
    A.strip = A.ease(A.strip, A.open and 1 or 0, dt, A.rate("strip", A.open))
    A.layout()
end

function A.onTick()
    local ok, err = pcall(A.tick)
    if not ok and not A.failedTick then
        A.failedTick = true
        print("[ALIFE-UI2] answer strip tick failed: " .. string.sub(tostring(err), 1, 160))
    end
end

function A.metricsFor(sw, sh)
    local ui = ProjectALife.TalkUi
    local m = ProjectALife.UI2TalkLook.metrics(sw, sh, ui ~= nil and type(ui.textScale) == "function" and ui.textScale() or 1)
    m.pad, m.badge = m.padL, ProjectALife.UI2Rows.badgeWidth(A.px, m.fh)
    m.bottom = math.floor(sh * (1 - A.settings.bottom))
    return m
end

function A.tones(ask)
    if ask.tones == nil then
        ask.tones = {}
        for index, option in ipairs(ask.options) do ask.tones[index] = ProjectALife.UI2TalkTone.of({ id = option.id, tone = option.tone }) end
    end
    return ask.tones
end

function A.keyText()
    local ux = ProjectALife.TalkUx
    if ux ~= nil and ux.hasKey() then return string.upper(ux.keyLabel()) end
    if A.boundKey() ~= nil then return A.keyCap() end
    return "K"
end

function A.tagText(ask)
    local name = tostring(ask.name or ProjectALife.Text.ui("Someone"))
    local first = string.match(name, "%S+") or name
    if #first > 14 then first = string.sub(first, 1, 14) end
    return string.upper(first)
end

function A.rowsFor(ask, m)
    local Look = ProjectALife.UI2TalkLook
    local texts = {}
    for index, option in ipairs(ask.options) do texts[index] = ProjectALife.Text.ui(option.label) end
    local key = tostring(m.sw) .. "x" .. tostring(m.sh) .. "|" .. tostring(m.k) .. "|" .. A.tagText(ask) .. "|" .. A.keyText() .. "|" .. table.concat(texts, "|")
    if ask.geo == nil or ask.geoKey ~= key then
        local Kit = ProjectALife.UI2Kit
        local font = m.fonts.row
        local items = {}
        for index, text in ipairs(texts) do items[index] = { text = text, glyph = Look.hasGlyph(A.tones(ask)[index]) and A.tones(ask)[index] or nil } end
        local tagW = Look.boldWidth(m.fonts.tag, A.tagText(ask), Look.track(m.k)) + Look.s(26, m.k)
        ask.tagW = tagW
        ask.geo = Look.layout(items, { padL = m.padL, padR = m.padR, badgeGap = m.badgeGap, hgap = m.hgap, rowH = m.row, gap = m.gap,
            vpad = Look.s(4, m.k), maxW = math.floor(math.min(m.sw * 0.46, 860 * m.k)) - tagW - m.tagH - m.hgap * 2, minText = Look.s(120, m.k),
            measure = function(str) return Kit.measure(font, str) end, boldMeasure = function(str, track) return Look.boldWidth(font, str, track) end,
            labelTrack = 1, actionW = m.iconW + m.leadGap, lineH = m.lineH, tagW = tagW, keyW = m.tagH, iconW = m.iconW,
            iconGap = m.iconGap, leadGap = m.leadGap })
        ask.geoKey = key
    end
    return ask.geo
end

function A.questionLines(ask, m, geo)
    local Kit = ProjectALife.UI2Kit
    local font = m.fonts.sub
    local nameText = tostring(ask.name or ProjectALife.Text.ui("Someone")) .. ": "
    local _, _, nameW = ProjectALife.UI2TalkLook.subtitleSize(nameText, {}, font)
    local wrapW = math.max(math.floor(geo.width * 0.98), math.floor(m.sw * 0.42)) - nameW - 24
    if ask.words == nil or ask.wordsW ~= wrapW then
        ask.wordsW = wrapW
        ask.words = Kit.wrap(font, ask.text, wrapW)
        if #ask.words > 2 then ask.words = { ask.words[1], Kit.fit(font, table.concat(ask.words, " ", 2), wrapW) } end
    end
    return ask.words, nameText, font
end

function A.stripSize(ask, sw, sh)
    local m = A.metricsFor(sw, sh)
    local geo = A.rowsFor(ask, m)
    local words, nameText, font = A.questionLines(ask, m, geo)
    local subW, subH = ProjectALife.UI2TalkLook.subtitleSize(nameText, words, font)
    local headH = math.max(geo.rowsH, m.tagH)
    local gap = ProjectALife.UI2TalkLook.s(14, m.k)
    return math.max(geo.width, subW), headH + gap + subH, words, m
end

function A.chipSize(ask)
    local u = A.fontH(A.f(UIFont.Small))
    local label = A.chipLabel(ask)
    return A.measure(A.f(UIFont.Small), A.keyCap()) + 16 + A.measure(A.f(UIFont.Small), label) + 14, u + 12, label
end

function A.chipLabel(ask)
    local name = ask.name or ProjectALife.Text.ui("Someone")
    return ProjectALife.Text.ui("answer {name}", { name = name })
end

function A.layout()
    local panel = A.panel
    if panel == nil then return end
    local ask = A.ask or A.leaving
    if ask == nil or (A.ask == nil and A.show <= 0.01) then
        A.leaving = nil
        A.release()
        return
    end
    local sw, sh = A.screen()
    local x, y, w, h
    if A.open or A.strip > 0.5 then
        local words, m
        w, h, words, m = A.stripSize(ask, sw, sh)
        local geo = ask.geo
        x = math.floor(sw * 0.478 - geo.width / 2)
        x = math.max(10, math.min(x, sw - w - 10))
        y = math.floor(sh * 0.75 - geo.rowsH / 2) + math.floor((1 - A.strip) * A.settings.slide)
        y = math.min(y, sh - 10 - h)
        panel.words, panel.mode = words, "strip"
    else
        w, h = A.chipSize(ask)
        x = math.floor((sw - w) / 2)
        y = math.floor(sh * A.settings.chipTop)
        panel.mode = "chip"
    end
    if ProjectALife.UIPos ~= nil then x, y = ProjectALife.UIPos.shift("talk", x, y, w, h) end
    panel:setX(x)
    panel:setY(y)
    panel:setWidth(w)
    panel:setHeight(h)
    if not panel:isVisible() then panel:setVisible(true) end
end

function A.topEdge()
    local panel = A.panel
    if panel == nil or not panel:isVisible() or panel.mode ~= "strip" then return nil end
    return panel:getY()
end

function A.ensure()
    if A.panel ~= nil or A.Panel == nil then return A.panel end
    local panel = A.Panel:new(0, 0, 10, 10)
    panel:initialise()
    if type(panel.setWantKeyEvents) == "function" then panel:setWantKeyEvents(true) end
    if type(panel.setAlwaysOnTop) == "function" then panel:setAlwaysOnTop(true) end
    panel:addToUIManager()
    panel:setVisible(false)
    A.panel = panel
    return panel
end

function A.release()
    local panel = A.panel
    if panel == nil then return end
    A.panel, A.hit, A.hover = nil, nil, nil
    panel:setVisible(false)
    panel:removeFromUIManager()
end

function A.rect(el, x, y, w, h, c, a)
    el:drawRect(x, y, w, h, a, c.r, c.g, c.b)
end

function A.fill(el, x, y, w, h, c, a)
    local Kit = ProjectALife.UI2Kit
    if Kit ~= nil and type(Kit.roundFill) == "function" then return Kit.roundFill(el, x, y, w, h, 4, c, a) end
    A.rect(el, x, y, w, h, c, a)
end

function A.say(el, str, x, y, c, a, font)
    el:drawText(str, x, y, c.r, c.g, c.b, a, font or A.f(UIFont.Small))
end

function A.drawStrip(el, ask, alpha, now)
    local sw, sh = A.screen()
    local m = A.metricsFor(sw, sh)
    local Look, Kit = ProjectALife.UI2TalkLook, ProjectALife.UI2Kit
    local mood = A.mood(ask.kind)
    A.hit = {}
    local geo = A.rowsFor(ask, m)
    local tones = A.tones(ask)
    local flash = A.flash
    local fonts = m.fonts
    local relation = mood
    Look.nameTag(el, 0, 0, ask.tagW, m.tagH, A.tagText(ask), relation, alpha, m.tagCut, fonts.tag, Look.track(m.k))
    local keyX = ask.tagW + m.hgap
    Look.keyChip(el, keyX, 0, m.tagH, A.keyText(), alpha, fonts.tag, false)
    Look.guide(el, geo, geo.leadX, 0, alpha)
    for index, option in ipairs(ask.options) do
        local row = geo.rows[index]
        local chosen = flash ~= nil and flash.index == index
        local rowA = A.rowAlpha(index, chosen, alpha, now)
        local blink = chosen and (0.55 + 0.45 * math.abs(math.sin((flash.untilMs - now) / 60))) or 0
        local hot = A.sel == index or chosen
        local sel = hot and 1 or 0
        Look.row(el, geo, row, { x = geo.leadX, y = row.y, tone = tones[index], sel = sel, enable = flash == nil or chosen, locked = false,
            alpha = rowA, cut = m.cut, glyph = Look.hasGlyph(tones[index]) and tones[index] or nil, font = fonts.row, fh = m.fh, flash = blink })
        A.hit[index] = { x = geo.leadX - 2, y = row.y, w = geo.bodyW + 2, h = row.h }
    end
    ProjectALife.UI2TalkBar.draw(el, ask, geo.leadX, 0, sw, m.k, alpha, fonts.small, now)
    local words, nameText, font = A.questionLines(ask, m, geo)
    local wordsA = alpha * math.min(1, math.max(0, now - ask.at) / A.settings.wordsFadeMs)
    local top = math.max(geo.rowsH, m.tagH) + Look.s(14, m.k)
    Look.subtitle(el, 0, top, nameText, relation, words, 100000, wordsA, font, ProjectALife.UI2Prefs ~= nil and ProjectALife.UI2Prefs.backgroundAlpha(0.42) or 0.42)
end

function A.drawChip(el, ask, alpha, now)
    local w, h = el.width, el.height
    local mood = A.mood(ask.kind)
    local ink, text, faint = A.color("ink"), A.color("text"), A.color("faint")
    A.fill(el, 0, 0, w, h, ink, 0.72 * alpha)
    el:drawRectBorder(0, 0, w, h, 0.45 * alpha, mood.r, mood.g, mood.b)
    local key = A.keyCap()
    local kw = A.measure(A.f(UIFont.Small), key) + 10
    A.fill(el, 6, 4, kw, h - 8, mood, 0.9 * alpha)
    el:drawTextCentre(key, 6 + math.floor(kw / 2), 6, ink.r, ink.g, ink.b, alpha, A.f(UIFont.Small))
    local label = A.chipLabel(ask)
    A.say(el, label, 6 + kw + 8, 6, text, alpha)
end

function A.draw(el)
    local ask = A.ask or A.leaving
    if ask == nil then return end
    local now = A.now()
    local alpha = math.max(0, math.min(1, A.show))
    if el.mode == "strip" then A.drawStrip(el, ask, alpha * math.max(0.2, A.strip), now)
    else A.drawChip(el, ask, alpha, now) end
end

if ISPanel ~= nil and type(ISPanel.derive) == "function" then
    A.Panel = ISPanel:derive("ALifeUI2AnswerStrip")

    function A.Panel:new(x, y, w, h)
        local o = ISPanel.new(self, x, y, w, h)
        o.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
        o.borderColor = { r = 0, g = 0, b = 0, a = 0 }
        o.mode = "chip"
        return o
    end

    function A.Panel:prerender()
    end

    function A.Panel:render()
        local ok, err = pcall(A.draw, self)
        if not ok and not A.failedDraw then
            A.failedDraw = true
            print("[ALIFE-UI2] answer strip draw failed: " .. string.sub(tostring(err), 1, 160))
        end
    end

    function A.Panel:rowAt(x, y)
        for index, row in pairs(A.hit or {}) do
            if y >= row.y and y <= row.y + row.h and x >= row.x and x <= row.x + row.w then return index end
        end
        return nil
    end

    function A.Panel:onMouseMove(dx, dy)
        if self.mode ~= "strip" then return end
        A.hover = self:rowAt(self:getMouseX(), self:getMouseY())
        if A.hover ~= nil and (math.abs(dx or 0) >= 2 or math.abs(dy or 0) >= 2) then A.sel = A.hover end
    end

    function A.Panel:onMouseMoveOutside(dx, dy)
        A.hover = nil
    end

    function A.Panel:onMouseDown(x, y)
        if self.mode ~= "strip" then
            A.setOpen(true)
            return true
        end
        local index = self:rowAt(x, y)
        if index ~= nil then A.pick(index) end
        return true
    end

    function A.Panel:onMouseUp(x, y)
        return true
    end

    function A.Panel:onRightMouseDown(x, y)
        local ux = ProjectALife.TalkUx
        if ux ~= nil then ux.rightPress()
        elseif A.open and A.flash == nil then A.setOpen(false) end
        return true
    end

    function A.Panel:onRightMouseUp(x, y)
        return true
    end

    function A.Panel:isKeyConsumed(key)
        local ux = ProjectALife.TalkUx
        return A.open == true and (A.keyIndex(key) ~= nil or (ux ~= nil and ux.bound(key) == true))
    end

    function A.Panel:onKeyPress(key)
        A.key(key)
    end
end

function A.keyIndex(key)
    if Keyboard == nil or key == nil then return nil end
    if key == Keyboard.KEY_ESCAPE then return 0 end
    for index = 1, A.settings.maxOptions do
        if key == Keyboard["KEY_" .. tostring(index)] then return index end
    end
    return nil
end

function A.key(key)
    if not A.open then return false end
    local ux = ProjectALife.TalkUx
    if ux ~= nil and ux.bound(key) then
        if not ux.keyReady(A.openedAt, A.now()) then return true end
        return A.pick(A.sel or 1)
    end
    local index = A.keyIndex(key)
    if index == nil then return false end
    if index == 0 then
        A.setOpen(false)
        return true
    end
    return A.pick(index)
end

if type(Events) == "table" then
    if Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(A.onServerCommand) end
    if Events.OnTick ~= nil then if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeUI2Answer", A.onTick) else Events.OnTick.Add(A.onTick) end end
    if Events.OnKeyPressed ~= nil then Events.OnKeyPressed.Add(A.guardedKey) end
end

A.registerKey()

if ProjectALife.UIPos ~= nil then
    ProjectALife.UIPos.panel("talk", function()
        local panel = A.panel
        if panel == nil or not panel:isVisible() then return nil end
        return panel:getX(), panel:getY(), panel:getWidth(), panel:getHeight()
    end)
end

return A
