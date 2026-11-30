require "ProjectALife/Core/ALifeDeathGuard"
ProjectALife = ProjectALife or {}
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Records/ALifeNames"
require "ProjectALife/Talk/ALifeSpeech"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/Talk/ALifeSpeechBubbleLayout"
require "ProjectALife/Compat/ALifeViewpointAdapter"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Bubble"

local Layout = ProjectALife.SpeechBubbleLayout
local Speech = ProjectALife.Speech
local ViewpointAdapter = ProjectALife.ViewpointAdapter
local Bub = ProjectALife.UI2Bubble
local Chrome = ProjectALife.UI2Chrome
local Kit = ProjectALife.UI2Kit

local Bubbles = {
    layers = {},
    session = 1,
    faults = 0,
    failed = nil,
    manager = nil,
    font = nil,
    metrics = { shown = 0, offscreen = 0, dropped = 0, fallback = 0, merged = 0, faults = 0 },
}
ProjectALife.SpeechBubbles = Bubbles

Bubbles.maxFaults = 3
Bubbles.fillAlpha = 0.85
Bubbles.borderAlpha = 0.55
Bubbles.calmMix = 0.9
Bubbles.soft = { 0.98, 0.96, 0.90 }

function Bubbles.enabled()
    if Bubbles.failed ~= nil then return false end
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("SpeechBubbles")) then return false end
    local prefs = ProjectALife.MenuPrefs
    if prefs ~= nil and type(prefs.speechBubblesOn) == "function" and not prefs.speechBubblesOn() then return false end
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) == "table" and vars.Text_Bubbles == false then return false end
    return true
end

function Bubbles.scaled(font)
    return ProjectALife.TalkUi.font(font)
end

function Bubbles.now()
    if type(getTimestampMs) ~= "function" then return nil end
    return getTimestampMs()
end

function Bubbles.textManager()
    if type(getTextManager) ~= "function" then return nil end
    local manager = getTextManager()
    if manager == nil or type(manager.MeasureStringX) ~= "function" or type(manager.getFontHeight) ~= "function" then
        return nil
    end
    return manager
end

function Bubbles.measureCurrent(text)
    return Bubbles.manager:MeasureStringX(Bubbles.font, text)
end

function Bubbles.position(object)
    local kind = type(object)
    if object == nil or kind == "number" or kind == "string" or kind == "boolean" then return nil end
    if type(object.getX) ~= "function" or type(object.getY) ~= "function" or type(object.getZ) ~= "function" then
        return nil
    end
    local x, y, z = object:getX(), object:getY(), object:getZ()
    if type(x) ~= "number" or type(y) ~= "number" then return nil end
    if type(z) ~= "number" then z = 0 end
    return x, y, z
end

function Bubbles.speakerHere(shell)
    if type(Speech.alive) == "function" and Speech.alive(shell) ~= true then return false end
    if type(shell.getCurrentSquare) == "function" and shell:getCurrentSquare() == nil then return false end
    return true
end

function Bubbles.pinRange()
    local range = 0
    if type(Speech.textRange) == "function" then range = tonumber(Speech.textRange()) or 0 end
    if range <= 0 then range = tonumber(Speech.settings.earshot) or 40 end
    return range
end

function Bubbles.screenRect(num)
    if type(getPlayerScreenLeft) == "function" and type(getPlayerScreenTop) == "function"
            and type(getPlayerScreenWidth) == "function" and type(getPlayerScreenHeight) == "function" then
        local width, height = getPlayerScreenWidth(num), getPlayerScreenHeight(num)
        if type(width) == "number" and type(height) == "number" and width > 0 and height > 0 then
            return getPlayerScreenLeft(num), getPlayerScreenTop(num), width, height
        end
    end
    if type(getCore) == "function" then
        local core = getCore()
        if core ~= nil and type(core.getScreenWidth) == "function" and type(core.getScreenHeight) == "function" then
            return 0, 0, core:getScreenWidth(), core:getScreenHeight()
        end
    end
    return nil
end

function Bubbles.playerNumber(player, fallback)
    if player ~= nil and type(player.getPlayerNum) == "function" then
        local num = player:getPlayerNum()
        if type(num) == "number" then return num end
    end
    return fallback
end

function Bubbles.cleanName(name)
    local cleaned = string.gsub(name, "[<>]", "")
    return cleaned
end

function Bubbles.stranger()
    if ProjectALife.Text ~= nil and type(ProjectALife.Text.ui) == "function" then return ProjectALife.Text.ui("Stranger") end
    return "Stranger"
end

function Bubbles.recordOf(uid)
    local menu = ProjectALife.TalkMenu
    if menu ~= nil and type(menu.recordFor) == "function" then
        local ok, record = pcall(menu.recordFor, uid)
        if ok and type(record) == "table" then return record end
    end
    return nil
end

function Bubbles.nameFor(uid, player)
    local names = ProjectALife.Names
    if uid == nil or tostring(uid) == "" or names == nil or type(names.shown) ~= "function" then
        return Bubbles.stranger()
    end
    local record = Bubbles.recordOf(tostring(uid))
    if record == nil then return Bubbles.stranger() end
    local key = nil
    if type(Speech.playerKey) == "function" then
        local ok, value = pcall(Speech.playerKey, player)
        if ok then key = value end
    end
    local ok, name, known = pcall(names.shown, record, key)
    if ok and known == true and type(name) == "string" and name ~= "" then return Bubbles.cleanName(name) end
    return Bubbles.stranger()
end

function Bubbles.tilesText(count)
    if ProjectALife.Text == nil or type(ProjectALife.Text.ui) ~= "function" then return tostring(count) .. " tiles" end
    if count == 1 then return ProjectALife.Text.ui("1 tile") end
    return ProjectALife.Text.ui("{n} tiles", { n = count })
end

function Bubbles.colorOf(color, uid)
    if type(color) ~= "table" and type(Speech.colorFor) == "function" then color = Speech.colorFor(uid, nil) end
    local r, g, b = 0.82, 0.82, 0.82
    if type(color) == "table" then
        r = Layout.clamp(tonumber(color[1]) or r, 0, 1)
        g = Layout.clamp(tonumber(color[2]) or g, 0, 1)
        b = Layout.clamp(tonumber(color[3]) or b, 0, 1)
    end
    return r, g, b
end

function Bubbles.textColor(r, g, b, color)
    if type(color) == "table" and color.exact == true then return r, g, b end
    local mix, soft = Bubbles.calmMix, Bubbles.soft
    return r + (soft[1] - r) * mix, g + (soft[2] - g) * mix, b + (soft[3] - b) * mix
end

function Bubbles.build(shell, text, color, kind, uid, player, now)
    local manager = Bubbles.textManager()
    if manager == nil or UIFont == nil then return nil end
    local s = Layout.settings
    local ambient = kind == "ambient"
    local prefs = ProjectALife.MenuPrefs
    local compact = prefs ~= nil and type(prefs.compactSpeechOn) == "function" and prefs.compactSpeechOn()
    local size = prefs ~= nil and type(prefs.speechSize) == "function" and prefs.speechSize() or (compact and 1 or 2)
    local num = Bubbles.playerNumber(player, 0)
    local _, _, vw, vh = Bubbles.screenRect(num)
    if vw == nil then return nil end
    local nameBase, textBase, shoutBase = Bub.fonts(size, vh, ambient)
    local nameFont, textFont = Bubbles.scaled(nameBase), Bubbles.scaled(textBase)
    local e = { shell = shell, uid = uid, kind = kind, ambient = ambient, text = text, startMs = now,
        checkAt = 0, losAt = 0, mode = Layout.HIDDEN, page = 1, alpha = 0, occluded = false, here = true, pop = 1 }
    e.r, e.g, e.b = Bubbles.colorOf(color, uid)
    e.tr, e.tg, e.tb = Bubbles.textColor(e.r, e.g, e.b, color)
    e.tone = Bub.toneOf(uid, Bubbles.recordOf(tostring(uid or "")), player)
    local accent = Bub.tone(e.tone)
    if accent ~= nil then e.ar, e.ag, e.ab = accent.r, accent.g, accent.b else e.ar, e.ag, e.ab = e.r, e.g, e.b end
    local nr, ng, nb = Bub.lift(e.ar, e.ag, e.ab, 0.2)
    e.nameColor = { r = nr, g = ng, b = nb }
    Layout.scale(e, manager:getFontHeight(Bubbles.scaled(UIFont.Small)))
    e.accentW = Layout.px(2, e.factor)
    e.gap = Layout.px(8, e.factor)
    e.nameGap = Layout.px(s.nameGap, e.factor)
    e.inner = e.accentW + e.padX
    e.nameBase, e.nameFont, e.textFont = nameBase, nameFont, textFont
    e.lineH = manager:getFontHeight(textFont) + s.lineGap
    e.nameH = manager:getFontHeight(nameFont)
    Bubbles.manager, Bubbles.font = manager, textFont
    local wrapWidth = Layout.textWidth(vw, size, manager:MeasureStringX(textFont, Layout.sample), vh)
    e.speechSize = size
    e.pageLimit = math.max(1, math.min(s.maxPageLines, math.floor((vh * .2 - e.padY * 2 - e.nameH - e.nameGap) / e.lineH)))
    local lines = Bub.lines(text, textFont, wrapWidth, Bubbles.measureCurrent)
    local pages = Layout.paginate(lines, e.pageLimit)
    e.pages, e.pageCount, e.pageMs = pages, #pages, {}
    if Bubbles.blankEntry(e) then return nil end
    local textW, maxLines, total = 0, 1, 0
    for index = 1, #pages do
        local page = pages[index]
        local chars = 0
        for row = 1, #page do
            local width = manager:MeasureStringX(textFont, page[row])
            if width > textW then textW = width end
            chars = chars + #page[row]
        end
        if #page > maxLines then maxLines = #page end
        e.pageMs[index] = Layout.holdMs(chars)
        total = total + e.pageMs[index]
    end
    e.totalMs = total
    e.endMs = now + total
    e.name = Bubbles.nameFor(uid, player)
    e.nameShown = string.upper(e.name)
    e.nameW = Chrome.boldWidth(nameBase, e.nameShown, nil)
    local tagW = 0
    if e.pageCount > 1 then
        e.tags = {}
        for index = 1, e.pageCount do e.tags[index] = tostring(index) .. "/" .. tostring(e.pageCount) end
        tagW = manager:MeasureStringX(nameFont, tostring(e.pageCount) .. "/" .. tostring(e.pageCount))
    end
    local headRight = tagW
    local pinRight = manager:MeasureStringX(nameFont, Bubbles.tilesText(99))
    if tagW > 0 then pinRight = pinRight + e.gap + tagW end
    local headName = e.nameW
    if headRight > 0 then headName = headName + e.gap + headRight end
    e.wHead = e.inner + math.max(textW, headName) + e.padX
    e.wPin = e.inner + math.max(textW, e.nameW + e.gap + pinRight) + e.padX
    if ambient then e.wPin = e.wHead end
    e.w = e.wHead
    e.h = e.padY * 2 + e.nameH + e.nameGap + maxLines * e.lineH - s.lineGap
    if e.tags ~= nil then e.rightText = e.tags[1] end
    if e.pageCount == 1 and Bub.isShout(text, kind) and not ViewpointAdapter.active(num) then
        local shoutFont = Bubbles.scaled(shoutBase)
        if manager:MeasureStringX(shoutFont, string.upper(text)) <= vw * 0.55 then
            Bub.shape(e, manager, shoutFont, Bub.intent(text, kind, e.tone))
        end
    end
    return e
end

function Bubbles.rightOf(e, count, page)
    local text = Bubbles.tilesText(count)
    if e.tags ~= nil then text = text .. "  " .. e.tags[page] end
    return text
end

function Bubbles.reflowHud(e, num, viewportWidth)
    if e.hudViewportWidth == viewportWidth then return true end
    local manager = Bubbles.textManager()
    if manager == nil then return false end
    if e.isoLayout == nil then
        e.isoLayout = { pages = e.pages, pageCount = e.pageCount, pageMs = e.pageMs, tags = e.tags, wHead = e.wHead, h = e.h }
    end
    Bubbles.manager, Bubbles.font = manager, e.textFont
    local width = Layout.textWidth(viewportWidth, e.speechSize, ViewpointAdapter.wrapWidth(manager:MeasureStringX(e.textFont, Layout.sample), e, num))
    local pages = Layout.paginate(Layout.balanced(e.text, width, Bubbles.measureCurrent), e.pageLimit)
    local durations, total, textW, maxLines = {}, 0, 0, 1
    for index = 1, #pages do
        local page, chars = pages[index], 0
        for row = 1, #page do
            textW = math.max(textW, manager:MeasureStringX(e.textFont, page[row]))
            chars = chars + #page[row]
        end
        maxLines = math.max(maxLines, #page)
        durations[index] = Layout.holdMs(chars)
        total = total + durations[index]
    end
    for index = 1, #durations do durations[index] = durations[index] * e.totalMs / total end
    e.pages, e.pageCount, e.pageMs, e.tags = pages, #pages, durations, nil
    local tagW = 0
    if e.pageCount > 1 then
        e.tags = {}
        for index = 1, e.pageCount do e.tags[index] = tostring(index) .. "/" .. tostring(e.pageCount) end
        tagW = manager:MeasureStringX(e.nameFont, e.tags[e.pageCount])
    end
    local nameWidth = viewportWidth - e.inner - e.padX - e.pad * 2
    if tagW > 0 then nameWidth = nameWidth - tagW - e.gap end
    e.hudName = ViewpointAdapter.name(e.name, nameWidth, manager, e.nameFont)
    local headerW = manager:MeasureStringX(e.nameFont, e.hudName)
    if tagW > 0 then headerW = headerW + e.gap + tagW end
    e.wHead = e.inner + math.max(textW, headerW) + e.padX
    e.h = e.padY * 2 + e.nameH + e.nameGap + maxLines * e.lineH - Layout.settings.lineGap
    e.hudViewportWidth = viewportWidth
    return true
end

function Bubbles.restoreIso(e)
    local saved = e.isoLayout
    if saved == nil then return end
    e.pages, e.pageCount, e.pageMs, e.tags = saved.pages, saved.pageCount, saved.pageMs, saved.tags
    e.wHead, e.h = saved.wHead, saved.h
    e.isoLayout, e.hudViewportWidth, e.hudName = nil, nil, nil
end

function Bubbles.locate(layer, e, now, player)
    local s = Layout.settings
    if now >= e.checkAt then
        e.checkAt = now + s.aliveMs
        e.here = Bubbles.speakerHere(e.shell)
    end
    local x, y, z
    if e.here then x, y, z = Bubbles.position(e.shell) end
    if x ~= nil then
        e.lx, e.ly, e.lz = x, y, z
    elseif e.kind == "final" and e.lx ~= nil then
        x, y, z = e.lx, e.ly, e.lz
    else
        return false
    end
    local num = layer.playerNum
    local rise = z + s.headRise
    local px, py, pz = Bubbles.position(player)
    local distance = 0
    if px ~= nil then
        local dx, dy = x - px, y - py
        distance = math.sqrt(dx * dx + dy * dy)
    end
    e.distance = distance
    if now >= e.losAt then
        e.losAt = now + s.losMs
        local clear = true
        if px ~= nil then
            clear = math.floor(pz) == math.floor(z) and Speech.sees(player, e.shell) == true
        end
        e.occluded = not clear
    end
    local view = layer.view
    local page = Layout.pageAt(e.pageMs, e.pageCount, now - e.startMs)
    e.viewpointHud = false
    if ViewpointAdapter.active(num) then
        e.viewpointHud = true
        if e.occluded or distance > Bubbles.pinRange() then e.mode = Layout.HIDDEN; return true end
        if not Bubbles.reflowHud(e, num, view.w) then e.mode = Layout.HIDDEN; return true end
        page = Layout.pageAt(e.pageMs, e.pageCount, now - e.startMs)
        e.page = page
        ViewpointAdapter.hud(e, view)
        if e.tags ~= nil then e.rightText = e.tags[page] else e.rightText = nil end
        return true
    end
    Bubbles.restoreIso(e)
    page = Layout.pageAt(e.pageMs, e.pageCount, now - e.startMs)
    local hx = isoToScreenX(num, x, y, rise) - layer.left
    local hy = isoToScreenY(num, x, y, rise) - layer.top
    if Layout.onScreen(view, hx, hy, e.pad) then
        Layout.placeHead(e, view, hx, hy)
        e.distanceCount = nil
        if e.tags ~= nil then e.rightText = e.tags[page] else e.rightText = nil end
    elseif e.ambient ~= true and e.shout == nil and distance <= Bubbles.pinRange() then
        Layout.pin(e, view, hx, hy)
        local count = math.floor(distance + 0.5)
        if count ~= e.distanceCount or page ~= e.rightPage then
            e.distanceCount, e.rightPage = count, page
            e.rightText = Bubbles.rightOf(e, count, page)
        end
    else
        e.mode = Layout.HIDDEN
    end
    e.page = page
    return true
end

function Bubbles.liveCount(layer)
    local live = 0
    for index = 1, layer.count do
        if layer.entries[index].fading ~= true then live = live + 1 end
    end
    return live
end

function Bubbles.victim(layer, incomingAmbient)
    local oldest, oldestAmbient = nil, nil
    for index = 1, layer.count do
        local e = layer.entries[index]
        if e.fading ~= true then
            if oldest == nil then oldest = e end
            if e.ambient and oldestAmbient == nil then oldestAmbient = e end
        end
    end
    if oldestAmbient ~= nil then return oldestAmbient end
    if incomingAmbient then return nil end
    return oldest
end

function Bubbles.remove(layer, index)
    local entries = layer.entries
    local count = layer.count
    for slot = index, count - 1 do entries[slot] = entries[slot + 1] end
    entries[count] = nil
    layer.count = count - 1
    if layer.count == 0 then
        for slot = 1, #layer.order do layer.order[slot] = nil end
        layer.dragHidden = nil
        layer:setVisible(false)
    end
end

function Bubbles.fadeOut(e, now)
    e.fading = true
    local last = now + (e.fadeOutMs or Layout.settings.fadeOutMs)
    if e.endMs > last then e.endMs = last end
end

function Bubbles.attach(layer, e, now)
    local s = Layout.settings
    local entries = layer.entries
    if Bubbles.liveCount(layer) >= s.maxLive then
        local victim = Bubbles.victim(layer, e.ambient)
        if victim == nil then
            Bubbles.metrics.dropped = Bubbles.metrics.dropped + 1
            return false
        end
        Bubbles.fadeOut(victim, now)
    end
    if layer.count >= s.maxTotal then
        for index = 1, layer.count do
            if entries[index].fading == true then
                Bubbles.remove(layer, index)
                Bubbles.metrics.dropped = Bubbles.metrics.dropped + 1
                break
            end
        end
    end
    layer.count = layer.count + 1
    entries[layer.count] = e
    return true
end

function Bubbles.offer(shell, text, color, kind, uid, player, num, now)
    local layer = Bubbles.layerFor(num)
    if layer == nil then return false end
    Bubbles.syncRect(layer)
    local entries = layer.entries
    for index = 1, layer.count do
        local other = entries[index]
        if other.shell == shell and other.text == text and now - other.startMs < Layout.settings.duplicateMs then
            Bubbles.metrics.merged = Bubbles.metrics.merged + 1
            return true
        end
    end
    local e = Bubbles.build(shell, text, color, kind, uid, player, now)
    if e == nil then return false end
    if kind == "pain" then
        for index = layer.count, 1, -1 do
            local other = entries[index]
            if other.shell == shell or (uid ~= nil and uid ~= "" and other.uid == uid) then
                Bubbles.remove(layer, index)
            end
        end
    end
    if Bubbles.locate(layer, e, now, player) == false or e.mode == Layout.HIDDEN then
        Bubbles.metrics.dropped = Bubbles.metrics.dropped + 1
        return true
    end
    if Bubbles.attach(layer, e, now) then
        Bubbles.metrics.shown = Bubbles.metrics.shown + 1
        if type(ProjectALife.TalkUi.showLayer) == "function" then ProjectALife.TalkUi.showLayer(layer) else layer:setVisible(true) end
    end
    return true
end

function Bubbles.accept(shell, text, color, kind, uid)
    if type(text) ~= "string" or text == "" then return false end
    if string.find(text, "%S") == nil then return true end
    if type(isoToScreenX) ~= "function" or type(isoToScreenY) ~= "function" then return false end
    if Bubbles.layerClass() == nil then return false end
    local players = Speech.localPlayers()
    if #players == 0 then return false end
    if kind ~= "ambient" and kind ~= "final" and kind ~= "pain" then kind = "directed" end
    if uid == nil or tostring(uid) == "" then uid = Speech.variable(shell, "ALifeUID") end
    local now = Bubbles.now()
    if now == nil then return false end
    local handled = false
    for index = 1, #players do
        local player = players[index]
        local num = Bubbles.playerNumber(player, index - 1)
        if Bubbles.offer(shell, text, color, kind, uid, player, num, now) then handled = true end
    end
    return handled
end

function Bubbles.show(shell, text, color, kind, uid)
    if not Bubbles.enabled() then return false end
    local speech = ProjectALife.Speech
    if speech ~= nil and type(speech.aboardHeli) == "function" and speech.aboardHeli(shell) then return true end
    local ok, handled = pcall(Bubbles.accept, shell, text, color, kind, uid)
    if ok and handled == true then return true end
    if not ok then Bubbles.fault(handled) end
    Bubbles.metrics.fallback = Bubbles.metrics.fallback + 1
    return false
end

function Bubbles.fault(err)
    Bubbles.faults = Bubbles.faults + 1
    Bubbles.metrics.faults = Bubbles.faults
    Bubbles.clear()
    if Bubbles.faults >= Bubbles.maxFaults and Bubbles.failed == nil then
        Bubbles.failed = tostring(err)
        print("[ALIFE-UI] speech bubbles off for this session: " .. Bubbles.failed)
    end
end

function Bubbles.discard(layer)
    if layer == nil then return end
    if type(layer.removeFromUIManager) == "function" then pcall(layer.removeFromUIManager, layer) end
    layer.removed = true
end

function Bubbles.clear()
    for num, layer in pairs(Bubbles.layers) do
        Bubbles.discard(layer)
        Bubbles.layers[num] = nil
    end
end

function Bubbles.restart()
    Bubbles.clear()
    Bubbles.session = Bubbles.session + 1
end

function Bubbles.empty(layer)
    for index = layer.count, 1, -1 do layer.entries[index] = nil end
    layer.count = 0
    for slot = #layer.order, 1, -1 do layer.order[slot] = nil end
    layer.dragHidden = nil
    layer:setVisible(false)
end

function Bubbles.onDeath(player)
    local num = Bubbles.playerNumber(player, nil)
    if num == nil then return end
    local layer = Bubbles.layers[num]
    if layer ~= nil then Bubbles.empty(layer) end
end

function Bubbles.syncRect(layer)
    local left, top, width, height = Bubbles.screenRect(layer.playerNum)
    if left == nil then return false end
    if left ~= layer.left or top ~= layer.top then
        layer:setX(left)
        layer:setY(top)
        layer.left, layer.top = left, top
    end
    if width ~= layer.vw or height ~= layer.vh then
        layer:setWidth(width)
        layer:setHeight(height)
        layer.vw, layer.vh = width, height
        layer.view.w, layer.view.h = width, height
    end
    return true
end

function Bubbles.trim(order, shown, limit)
    while shown > limit do
        local farAt, far = 1, -1
        for slot = 1, shown do
            local distance = order[slot].distance or 0
            if distance > far then farAt, far = slot, distance end
        end
        for slot = farAt, shown - 1 do order[slot] = order[slot + 1] end
        order[shown] = nil
        shown = shown - 1
    end
    return shown
end

function Bubbles.step(layer, now)
    if ViewpointAdapter.active(layer.playerNum) then Bubbles.syncRect(layer) end
    local player = nil
    if type(getSpecificPlayer) == "function" then player = getSpecificPlayer(layer.playerNum) end
    if player == nil then
        Bubbles.empty(layer)
        return 0
    end
    local entries, order = layer.entries, layer.order
    local shown, index = 0, 1
    while index <= layer.count do
        local e = entries[index]
        if now >= e.endMs then
            Bubbles.remove(layer, index)
        elseif Bubbles.locate(layer, e, now, player) == false then
            Bubbles.metrics.dropped = Bubbles.metrics.dropped + 1
            Bubbles.remove(layer, index)
        else
            local prefs = ProjectALife.MenuPrefs
            if #e.text > 100 and prefs ~= nil and type(prefs.hideMovingSpeechOn) == "function" and prefs.hideMovingSpeechOn()
                    and type(player.isPlayerMoving) == "function" and player:isPlayerMoving() then e.mode = Layout.HIDDEN end
            if e.mode ~= Layout.HIDDEN then
                shown = shown + 1
                order[shown] = e
                local alpha = Layout.fade(now, e.startMs, e.endMs, e.fadeInMs, e.fadeOutMs)
                if e.ambient then alpha = alpha * Layout.settings.ambientAlpha end
                if e.occluded and e.mode == Layout.HEAD then alpha = alpha * Layout.settings.occludedAlpha end
                e.alpha = alpha
                e.pop = Bub.popAt(e, now)
                if e.mode == Layout.PIN and e.pinCounted ~= true then
                    e.pinCounted = true
                    Bubbles.metrics.offscreen = Bubbles.metrics.offscreen + 1
                end
            end
            index = index + 1
        end
    end
    for slot = shown + 1, #order do order[slot] = nil end
    if shown > Layout.settings.maxDrawn then shown = Bubbles.trim(order, shown, Layout.settings.maxDrawn) end
    Layout.stack(order, shown, layer.view)
    for slot = 1, shown do
        if order[slot].mode == Layout.HEAD then Layout.finishTail(order[slot]) end
    end
    return shown
end

function Bubbles.fillTriangle(layer, ax, ay, bx, by, cx, cy, alpha, r, g, b, dash)
    local x1, y1, x2, y2, x3, y3 = ax, ay, bx, by, cx, cy
    if y2 < y1 then x1, y1, x2, y2 = x2, y2, x1, y1 end
    if y3 < y1 then x1, y1, x3, y3 = x3, y3, x1, y1 end
    if y3 < y2 then x2, y2, x3, y3 = x3, y3, x2, y2 end
    local height = y3 - y1
    if height < 1 then
        local low, high = math.min(x1, x2, x3), math.max(x1, x2, x3)
        layer:drawRect(low, y1, high - low + 1, 1, alpha, r, g, b)
        return
    end
    local step = math.max(1, math.ceil(height / 24))
    local row, y = 0, y1
    while y < y3 do
        local sample = y + step * 0.5
        if sample > y3 then sample = y3 end
        local long = x1 + (x3 - x1) * (sample - y1) / height
        local short
        if sample < y2 then
            local span = y2 - y1
            if span > 0 then short = x1 + (x2 - x1) * (sample - y1) / span else short = x2 end
        else
            local span = y3 - y2
            if span > 0 then short = x2 + (x3 - x2) * (sample - y2) / span else short = x2 end
        end
        local low, high = long, short
        if low > high then low, high = high, low end
        if dash ~= true or row % 2 == 0 then
            layer:drawRect(low, y, high - low + 1, math.min(step, y3 - y), alpha, r, g, b)
        end
        y = y + step
        row = row + 1
    end
end

function Bubbles.roundFill(layer, x, y, w, h, radius, alpha, r, g, b)
    local insets = Layout.insets(radius)
    for row = 1, radius do
        local inset = insets[row]
        layer:drawRect(x + inset, y + row - 1, w - 2 * inset, 1, alpha, r, g, b)
        layer:drawRect(x + inset, y + h - row, w - 2 * inset, 1, alpha, r, g, b)
    end
    layer:drawRect(x, y + radius, w, h - 2 * radius, alpha, r, g, b)
end

function Bubbles.roundBorder(layer, x, y, w, h, radius, alpha, r, g, b)
    local insets = Layout.insets(radius)
    layer:drawRect(x + insets[1], y, w - 2 * insets[1], 1, alpha, r, g, b)
    layer:drawRect(x + insets[1], y + h - 1, w - 2 * insets[1], 1, alpha, r, g, b)
    for row = 2, radius do
        local inset = insets[row]
        local run = math.max(1, insets[row - 1] - inset)
        layer:drawRect(x + inset, y + row - 1, run, 1, alpha, r, g, b)
        layer:drawRect(x + w - inset - run, y + row - 1, run, 1, alpha, r, g, b)
        layer:drawRect(x + inset, y + h - row, run, 1, alpha, r, g, b)
        layer:drawRect(x + w - inset - run, y + h - row, run, 1, alpha, r, g, b)
    end
    layer:drawRect(x, y + radius, 1, h - 2 * radius, alpha, r, g, b)
    layer:drawRect(x + w - 1, y + radius, 1, h - 2 * radius, alpha, r, g, b)
end

function Bubbles.shadowText(layer, str, x, y, r, g, b, alpha, font)
    layer:drawText(str, x + 1, y + 1, 0, 0, 0, alpha * 0.8, font)
    layer:drawText(str, x - 1, y - 1, 0, 0, 0, alpha * 0.8, font)
    layer:drawText(str, x + 1, y - 1, 0, 0, 0, alpha * 0.8, font)
    layer:drawText(str, x - 1, y + 1, 0, 0, 0, alpha * 0.8, font)
    layer:drawText(str, x, y, r, g, b, alpha, font)
end

function Bubbles.shadowRight(layer, str, x, y, r, g, b, alpha, font)
    layer:drawTextRight(str, x + 1, y + 1, 0, 0, 0, alpha * 0.8, font)
    layer:drawTextRight(str, x - 1, y - 1, 0, 0, 0, alpha * 0.8, font)
    layer:drawTextRight(str, x + 1, y - 1, 0, 0, 0, alpha * 0.8, font)
    layer:drawTextRight(str, x - 1, y + 1, 0, 0, 0, alpha * 0.8, font)
    layer:drawTextRight(str, x, y, r, g, b, alpha, font)
end

function Bubbles.paintLink(layer, e)
    if e.viewpointHud == true or e.shout ~= nil then return end
    local alpha = e.alpha
    if alpha <= 0.01 then return end
    if e.mode == Layout.HEAD then
        if e.tailVisible then
            Bub.tailDraw(layer, e, ProjectALife.UI2Theme.skin("talk").optPlate, alpha * Bubbles.fillAlpha * layer.shade)
        end
        return
    end
    local half = e.arrow * 0.6
    local nx, ny = -e.dirY, e.dirX
    local lx, ly = e.arrowBaseX + nx * half, e.arrowBaseY + ny * half
    local rx, ry = e.arrowBaseX - nx * half, e.arrowBaseY - ny * half
    Bubbles.fillTriangle(layer, lx + 1, ly + 1, rx + 1, ry + 1, e.arrowX + 1, e.arrowY + 1, alpha * 0.7, 0, 0, 0, false)
    Bubbles.fillTriangle(layer, lx, ly, rx, ry, e.arrowX, e.arrowY, alpha, e.ar, e.ag, e.ab, false)
end

function Bubbles.blankEntry(e)
    local text = ProjectALife.Text
    if text == nil or type(text.on) ~= "function" or not text.on() then return false end
    if text.blank(e.text) then return true end
    local pages = e.pages
    if type(pages) ~= "table" then return false end
    for index = 1, #pages do
        if not text.rowsBlank(pages[index]) then return false end
    end
    return true
end

function Bubbles.paintBox(layer, e)
    local alpha = e.alpha
    if alpha <= 0.01 then return end
    if Bubbles.blankEntry(e) then return end
    local theme = ProjectALife.UI2Theme.skin("talk")
    local x, y, w, h = Bub.box(e)
    local cut = Bub.cutOf(e)
    Bub.fill(layer, x, y, w, h, cut, theme.optPlate, alpha * Bubbles.fillAlpha * layer.shade)
    Bub.edge(layer, x, y, w, h, cut, theme.line, alpha * Bubbles.borderAlpha * layer.shade)
    layer:drawRect(x, y + cut, e.accentW, h - cut, alpha * 0.95, e.ar, e.ag, e.ab)
    local left = e.x + e.inner
    local top = e.y + e.padY
    Bub.nameDraw(layer, e, left, top, alpha, e.viewpointHud == true)
    if e.rightText ~= nil then
        Bubbles.shadowRight(layer, e.rightText, e.x + e.w - e.padX, top, theme.dim.r, theme.dim.g, theme.dim.b, alpha, e.nameFont)
    end
    local page = e.pages[e.page]
    local lineY = top + e.nameH + e.nameGap
    local typed = Bub.reveal(e)
    for row = 1, #page do
        local str = page[row]
        if typed ~= nil then
            if typed <= 0 then break end
            if typed < #str then
                str, typed = Kit.cut(str, typed), 0
            else
                typed = typed - #str - 1
            end
        end
        Bubbles.shadowText(layer, str, left, lineY, e.tr, e.tg, e.tb, alpha, e.textFont)
        lineY = lineY + e.lineH
    end
end

function Bubbles.paintBody(layer)
    if not Bubbles.enabled() then Bubbles.empty(layer); return end
    if layer.count == 0 then return end
    local now = Bubbles.now()
    if now == nil then return end
    layer.shade = ProjectALife.TalkUi.opacity()
    local shown = Bubbles.step(layer, now)
    if shown == 0 then return end
    local order = layer.order
    for index = 1, shown do Bubbles.paintLink(layer, order[index]) end
    for index = 1, shown do
        local e = order[index]
        if e.shout ~= nil and e.viewpointHud ~= true then Bub.shoutDraw(layer, e) else Bubbles.paintBox(layer, e) end
    end
end

function Bubbles.paint(layer)
    local ok, err = pcall(Bubbles.paintBody, layer)
    if not ok then Bubbles.fault(err) end
end

function Bubbles.layerClass()
    if Bubbles.class ~= nil then return Bubbles.class end
    if ISUIElement == nil or type(ISUIElement.derive) ~= "function" then return nil end
    local class = ISUIElement:derive("ALifeSpeechBubbleLayer")
    function class:prerender()
        Bubbles.syncRect(self)
    end
    function class:render()
        Bubbles.paint(self)
    end
    Bubbles.class = class
    return class
end

function Bubbles.layerFor(num)
    local layer = Bubbles.layers[num]
    if layer ~= nil and layer.session == Bubbles.session and layer.removed ~= true then return layer end
    if layer ~= nil then
        Bubbles.discard(layer)
        Bubbles.layers[num] = nil
    end
    local class = Bubbles.layerClass()
    if class == nil then return nil end
    local left, top, width, height = Bubbles.screenRect(num)
    if left == nil then return nil end
    layer = class:new(left, top, width, height)
    ProjectALife.TalkUi.passThrough(layer)
    layer.playerNum = num
    layer.session = Bubbles.session
    layer.left, layer.top, layer.vw, layer.vh = left, top, width, height
    layer.view = { w = width, h = height }
    layer.entries, layer.order, layer.count = {}, {}, 0
    layer.shade = 1
    layer:initialise()
    layer:addToUIManager()
    layer:setVisible(false)
    if type(layer.backMost) == "function" then layer:backMost() end
    if type(ProjectALife.TalkUi.dragPass) == "function" then ProjectALife.TalkUi.dragPass("bubbles" .. tostring(num), layer) end
    Bubbles.layers[num] = layer
    return layer
end

function Bubbles.qaLine()
    local m = Bubbles.metrics
    local state = "on"
    if Bubbles.failed ~= nil then state = "failed" elseif not Bubbles.enabled() then state = "off" end
    return "[ALIFE-QA] Bubbles: shown=" .. tostring(m.shown) .. " offscreen=" .. tostring(m.offscreen)
        .. " dropped=" .. tostring(m.dropped) .. " fallback=" .. tostring(m.fallback)
        .. " merged=" .. tostring(m.merged)
        .. " faults=" .. tostring(m.faults) .. " state=" .. state
end

function Bubbles.reset()
    Bubbles.clear()
    Bubbles.session = 1
    Bubbles.faults = 0
    Bubbles.failed = nil
    Bubbles.metrics = { shown = 0, offscreen = 0, dropped = 0, fallback = 0, merged = 0, faults = 0 }
end

if type(Events) == "table" then
    if Events.OnGameStart ~= nil and type(Events.OnGameStart.Add) == "function" then Events.OnGameStart.Add(Bubbles.restart) end
    if Events.OnPlayerDeath ~= nil and type(Events.OnPlayerDeath.Add) == "function" then
        Events.OnPlayerDeath.Add(ProjectALife.DeathGuard.wrap(Bubbles.onDeath))
    end
end

return Bubbles
