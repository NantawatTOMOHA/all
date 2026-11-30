require "ISUI/ISPanel"
require "ISUI/ISScrollingListBox"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Records/ALifeRepLevels"
require "ProjectALife/Records/ALifeRepIcons"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/Interface/ALifeRepView"

ProjectALife = ProjectALife or {}

local Levels = ProjectALife.RepLevels
local Icons = ProjectALife.RepIcons
local View = ProjectALife.RepView
local Theme = ProjectALife.UI2Theme
local Tab = {
    wrapped = false,
    pad = 12,
    minWidth = 470,
    unknown = "???",
    requestGapMs = 4000,
    refreshMs = 45000,
    requestLastMs = -1000000,
    names = { card = "panel", panel = "ink", line = "line", accent = "optSelect", text = "text", dim = "dim", locked = "raised" },
    faultLimit = 3,
    metrics = { attached = 0, detached = 0, rebuilt = 0, refused = 0, faults = 0 },
}
ProjectALife.RepTab = Tab

function Tab.c(name)
    return Theme.color(Tab.names[name] or name)
end

function Tab.rgba(name, alpha)
    local source = Tab.c(name)
    return { r = source.r, g = source.g, b = source.b, a = alpha or 1 }
end

function Tab.rect(el, x, y, w, h, c, a)
    if w <= 0 or h <= 0 then return end
    el:drawRect(x, y, w, h, a or 1, c.r, c.g, c.b)
end

function Tab.frame(el, x, y, w, h, c, a)
    if w <= 0 or h <= 0 then return end
    el:drawRectBorder(x, y, w, h, a or 1, c.r, c.g, c.b)
end

function Tab.text(el, str, x, y, c, a, font)
    el:drawText(str, x, y, c.r, c.g, c.b, a or 1, font or UIFont.Small)
end

function Tab.textRight(el, str, x, y, c, a, font)
    el:drawTextRight(str, x, y, c.r, c.g, c.b, a or 1, font or UIFont.Small)
end

function Tab.textCentre(el, str, x, y, c, a, font)
    el:drawTextCentre(str, x, y, c.r, c.g, c.b, a or 1, font or UIFont.Small)
end

function Tab.width(font, str)
    return getTextManager():MeasureStringX(font, str)
end

function Tab.fit(font, str, maxWidth)
    str = tostring(str or "")
    if Tab.width(font, str) <= maxWidth then return str end
    local count = #str
    while count > 1 and Tab.width(font, string.sub(str, 1, count) .. "...") > maxWidth do count = count - 1 end
    return string.sub(str, 1, count) .. "..."
end

function Tab.tone(index, lift)
    local colors = Theme.skin("rep")
    local count, neutral = Levels.count(), Levels.neutralIndex()
    local side = index - neutral
    if index == count then return Theme.mix(colors.optImportant, colors.optLight, lift or 0) end
    local reach = math.max(1, math.max(neutral - 1, count - neutral))
    local target = colors.optSelect
    if side < 0 then target = colors.optRisky end
    local weight = 0
    if side ~= 0 then weight = 0.2 + 0.8 * math.min(1, math.abs(side) / reach) end
    local mixed = Theme.mix(colors.hair, target, weight)
    mixed.a = 1
    if lift ~= nil and lift > 0 then mixed = Theme.mix(mixed, colors.optLight, lift) end
    return mixed
end

function Tab.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Tab.wanted()
    local prefs = ProjectALife.MenuPrefs
    if prefs ~= nil and type(prefs.repTabOn) == "function" then return prefs.repTabOn() == true end
    return true
end

function Tab.title()
    return ProjectALife.Text.ui("Reputation")
end

function Tab.fonts()
    local manager = getTextManager()
    return manager:getFontHeight(UIFont.Small), manager:getFontHeight(UIFont.Medium), manager
end

function Tab.contentHeight(playerNum)
    local screen = 768
    if type(getPlayerScreenHeight) == "function" and playerNum ~= nil then
        screen = getPlayerScreenHeight(playerNum)
    elseif type(getCore) == "function" then
        screen = getCore():getScreenHeight()
    end
    return math.max(520, math.min(640, (tonumber(screen) or 768) - 200))
end

function Tab.wrapText(text, width)
    local screen = ProjectALife.RepScreen
    local manager = getTextManager()
    if screen ~= nil and type(screen.lines) == "function" then
        return screen.lines(text, math.max(60, width), UIFont.Small, manager)
    end
    return { text }
end

function Tab.segments(x, width)
    local rows = Levels.rows
    local first, last = Levels.scoreMin, Levels.scoreMax + 1
    local span = last - first
    local list = {}
    for index = 1, #rows do
        local from = first
        if index > 1 then from = rows[index].min end
        local to = last
        if rows[index + 1] ~= nil then to = rows[index + 1].min end
        local left = x + math.floor((from - first) / span * width + 0.5)
        local right = x + math.floor((to - first) / span * width + 0.5)
        list[index] = { index = index, x = left, w = math.max(1, right - left) }
    end
    return list
end

function Tab.markerX(score, x, width)
    return View.posOf(score, x, width)
end

function Tab.levelCenter(index, x, width)
    local low, high = Levels.rangeOf(index)
    if low == nil then return x end
    return Tab.markerX((low + high) / 2, x, width)
end

function Tab.rowFor(entry, textWidth, fontS, fontM)
    local row = { entry = entry, index = entry.index, id = entry.id, unlocked = entry.unlocked, current = entry.current }
    if entry.unlocked then
        local blurb = Levels.blurb(entry.id)
        row.title = Levels.name(entry.id)
        row.range = Icons.rangeText(entry.index)
        row.lines = {}
        if blurb ~= nil then row.lines = Tab.wrapText(ProjectALife.Text.ui(blurb), textWidth) end
        row.effects = {}
        for _, effect in ipairs(View.effects(entry.index)) do
            local wrapped = Tab.wrapText(effect.text, textWidth - 12)
            for position, line in ipairs(wrapped) do
                row.effects[#row.effects + 1] = { tone = effect.tone, text = line, first = position == 1 }
            end
        end
        row.height = 10 + fontM + 3 + #row.lines * fontS + 4 + #row.effects * fontS + 10
        row.tone = Tab.tone(entry.index)
    else
        row.title, row.range, row.lines, row.effects = Tab.unknown, nil, {}, {}
        row.hint = ProjectALife.Text.ui("Not reached yet")
        row.height = 44
        row.tone = nil
    end
    return row
end

function Tab.historySign(progress)
    local history = progress ~= nil and progress.history or nil
    if type(history) ~= "table" or #history == 0 then return "0" end
    local last = history[#history]
    return tostring(#history) .. ":" .. tostring(last.cause) .. ":" .. tostring(last.delta)
end

function Tab.snapshot(view)
    local store = ProjectALife.StatusStore
    local reputation = nil
    if store ~= nil then reputation = store.reputation end
    local sign = Tab.historySign(ProjectALife.RepProgress)
    if view.data ~= nil and view.seenReputation == reputation and view.seenWidth == view.width and view.seenHistory == sign then return view.data end
    view.seenReputation, view.seenWidth, view.seenHistory = reputation, view.width, sign
    local data = { reputation = reputation }
    local personal = nil
    if type(reputation) == "table" then personal = reputation.personal end
    if type(reputation) ~= "table" then
        data.status = "waiting"
    elseif type(personal) ~= "table" or Levels.indexOf(personal.level) == nil then
        data.status = "off"
    else
        data.status = "ok"
        data.level = personal.level
        data.index = Levels.indexOf(personal.level)
        data.score = tonumber(personal.score)
        data.entries, data.lo, data.hi = Icons.entries(personal)
        data.humans = tonumber(reputation.humans)
        data.tones = {}
        for index = 1, #data.entries do data.tones[index] = Tab.tone(index, 0.12) end
        data.history = View.history()
        if data.score ~= nil then data.up, data.down = View.reach(data.index, data.score, data.lo, data.hi) end
    end
    view.data = data
    Tab.fill(view, data)
    Tab.metrics.rebuilt = Tab.metrics.rebuilt + 1
    return data
end

function Tab.fill(view, data)
    local list = view.list
    if list == nil then return false end
    list:clear()
    Tab.fitList(view, Tab.layout(view))
    if data.status ~= "ok" then return true end
    local fontS, fontM = Tab.fonts()
    local textWidth = list:getWidth() - 54 - 14 - 22
    for _, entry in ipairs(data.entries) do
        local row = Tab.rowFor(entry, textWidth, fontS, fontM)
        local item = list:addItem(row.title, row)
        item.height = row.height
    end
    Tab.fillHistory(list, data, fontS)
    return true
end

function Tab.fillHistory(list, data, fontS)
    local head = { kind = "head", height = fontS + 18, title = ProjectALife.Text.ui("RECENT CHANGES") }
    list:addItem(head.title, head).height = head.height
    if #data.history == 0 then
        local empty = { kind = "empty", height = fontS * 2 + 16, title = ProjectALife.Text.ui("Nothing has changed yet"),
            hint = ProjectALife.Text.ui("Helping, robbing and killing move this score.") }
        list:addItem(empty.title, empty).height = empty.height
        return
    end
    for _, entry in ipairs(data.history) do
        local row = { kind = "recent", height = fontS + 12, title = entry.reason, amount = entry.amount, up = entry.delta > 0, clock = entry.clock }
        list:addItem(row.title, row).height = row.height
    end
end

function Tab.localHumans(view)
    local player = nil
    if type(getSpecificPlayer) == "function" then player = getSpecificPlayer(tonumber(view.playerNum) or 0) end
    if player == nil or type(player.hasModData) ~= "function" or player:hasModData() ~= true then return 0 end
    local data = player:getModData()
    if type(data) ~= "table" then return 0 end
    return math.max(0, math.floor(tonumber(data.palHumansKilled) or 0))
end

function Tab.counts(view, data)
    local humans = data.humans
    if humans == nil then humans = Tab.localHumans(view) end
    local zombies = 0
    local player = nil
    if type(getSpecificPlayer) == "function" then player = getSpecificPlayer(tonumber(view.playerNum) or 0) end
    if player ~= nil and type(player.getZombieKills) == "function" then zombies = tonumber(player:getZombieKills()) or 0 end
    return humans, zombies
end

function Tab.layout(view)
    local fontS, fontM = Tab.fonts()
    local key = tostring(view.width) .. ":" .. tostring(view.contentH) .. ":" .. tostring(fontS) .. ":" .. tostring(fontM)
    local geo = view.geo
    if geo ~= nil and geo.key == key then return geo end
    local pad = Tab.pad
    local width = view.width
    geo = { fontS = fontS, fontM = fontM }
    geo.hx, geo.hy, geo.hw = pad, pad, width - pad * 2
    geo.hh = math.max(72, 8 + fontS + fontM + 4 + (fontS + 2) * 2 + 8)
    local y = geo.hy + geo.hh + 8
    geo.bx, geo.by, geo.bw = pad, y, width - pad * 2
    geo.flagH = fontS + 4
    geo.barX, geo.barW = pad + 12, width - pad * 2 - 24
    geo.barY = y + geo.flagH + 9
    geo.barH = 16
    geo.tickY = geo.barY + geo.barH + 4
    geo.bh = geo.tickY + fontS + 6 - y
    geo.segments = Tab.segments(geo.barX, geo.barW)
    y = y + geo.bh + 8
    geo.sy, geo.sh = y, fontS + 14
    y = y + geo.sh + 8
    geo.noteY = y
    geo.noteLines = Tab.wrapText(ProjectALife.Text.ui("Your name travels. People react to what they have heard about you."), width - pad * 2 - 4)
    y = y + #geo.noteLines * fontS + 2
    geo.unitY = y
    geo.unitLines = Tab.wrapText(View.unitNote(), width - pad * 2 - 4)
    y = y + #geo.unitLines * fontS + 2
    geo.noteExtraY = y
    y = y + fontS + 8
    geo.ly = y
    if view.contentH < y + 90 + pad then view.contentH = y + 90 + pad end
    geo.lh = view.contentH - y - pad
    geo.key = tostring(view.width) .. ":" .. tostring(view.contentH) .. ":" .. tostring(fontS) .. ":" .. tostring(fontM)
    view.geo = geo
    return geo
end

function Tab.fitList(view, geo)
    local list = view.list
    if list == nil then return false end
    local width = view.width - Tab.pad * 2
    if list:getX() ~= Tab.pad or list:getY() ~= geo.ly or list:getWidth() ~= width or list:getHeight() ~= geo.lh then
        list:setX(Tab.pad)
        list:setY(geo.ly)
        list:setWidth(width)
        list:setHeight(geo.lh)
    end
    return true
end

function Tab.card(view, x, y, w, h)
    Tab.rect(view, x, y, w, h, Tab.c("card"), 0.96)
    Tab.frame(view, x, y, w, h, Tab.c("line"), 1)
end

function Tab.drawHeader(view, geo, data)
    local dim, text = Tab.c("dim"), Tab.c("text")
    Tab.card(view, geo.hx, geo.hy, geo.hw, geo.hh)
    if data.status ~= "ok" then
        local message = ProjectALife.Text.ui("Waiting for the server...")
        if data.status == "off" then
            message = ProjectALife.Text.ui("Reputation tracking is off. Turn on Track personal reputation in the sandbox options.")
        end
        for index, row in ipairs(Tab.wrapText(message, geo.hw - 24)) do
            Tab.text(view, row, geo.hx + 12, geo.hy + 8 + (index - 1) * geo.fontS, dim, 1)
        end
        return
    end
    local tone = data.tones[data.index]
    Tab.rect(view, geo.hx, geo.hy, 4, geo.hh, tone, 1)
    local texture = Icons.texture(data.level)
    local iconY = geo.hy + math.floor((geo.hh - 32) / 2)
    if texture ~= nil then
        view:drawTextureScaled(texture, geo.hx + 14, iconY, 32, 32, 1, 1, 1, 1)
    else
        Tab.rect(view, geo.hx + 14, iconY, 32, 32, tone, 1)
    end
    local x = geo.hx + 56
    local right = geo.hx + geo.hw - 14
    local scoreW = 0
    if data.score ~= nil then
        local number = Icons.signed(data.score)
        scoreW = Tab.width(UIFont.Medium, number)
        Tab.text(view, ProjectALife.Text.ui("Score"), right - scoreW, geo.hy + 6, dim, 1)
        Tab.textRight(view, number, right, geo.hy + 6 + geo.fontS, tone, 1, UIFont.Medium)
    end
    Tab.text(view, ProjectALife.Text.ui("Your reputation"), x, geo.hy + 6, dim, 1)
    Tab.text(view, Tab.fit(UIFont.Medium, Levels.name(data.level), right - x - scoreW - 16), x, geo.hy + 6 + geo.fontS, tone, 1, UIFont.Medium)
    local ly = geo.hy + 6 + geo.fontS + geo.fontM + 4
    local room = geo.hw - 56 - 14
    if data.up ~= nil then
        Tab.text(view, Tab.fit(UIFont.Small, data.up, room), x, ly, Tab.c("optSelect"), 1)
    end
    if data.down ~= nil then
        Tab.text(view, Tab.fit(UIFont.Small, data.down, room), x, ly + geo.fontS + 2, Tab.c("optRisky"), 1)
    end
    if data.up == nil and data.down == nil and data.score == nil then
        Tab.text(view, Tab.fit(UIFont.Small, ProjectALife.Text.ui("The score is hidden on this server"), room), x, ly, text, 0.8)
    end
end

function Tab.tickLabels(geo)
    local list = {}
    local first = { x = geo.barX, text = Icons.signed(Levels.scoreMin), edge = "left", force = true }
    local last = { x = geo.barX + geo.barW, text = Icons.signed(Levels.scoreMax), edge = "right", force = true }
    local zero = { x = View.posOf(0, geo.barX, geo.barW), text = "0", edge = "centre", force = true }
    list[1], list[2], list[3] = first, last, zero
    for index = 2, #Levels.rows do
        local min = Levels.rows[index].min
        list[#list + 1] = { x = View.posOf(min, geo.barX, geo.barW), text = Icons.signed(min), edge = "centre", force = false }
    end
    return list
end

function Tab.labelSpan(entry)
    local w = Tab.width(UIFont.Small, entry.text)
    if entry.edge == "left" then return entry.x, entry.x + w end
    if entry.edge == "right" then return entry.x - w, entry.x end
    return entry.x - math.floor(w / 2), entry.x + math.floor(w / 2)
end

function Tab.drawTicks(view, geo)
    local dim = Tab.c("faint")
    local placed = {}
    for pass = 1, 2 do
        for _, entry in ipairs(Tab.tickLabels(geo)) do
            if (pass == 1) == entry.force then
                local from, to = Tab.labelSpan(entry)
                local free = true
                for _, other in ipairs(placed) do
                    if from < other.to + 4 and to > other.from - 4 then free = false end
                end
                if free then
                    placed[#placed + 1] = { from = from, to = to }
                    Tab.text(view, entry.text, from, geo.tickY, dim, 1)
                end
            end
        end
    end
    for index = 2, #Levels.rows do
        Tab.rect(view, View.posOf(Levels.rows[index].min, geo.barX, geo.barW), geo.barY + geo.barH, 1, 3, Tab.c("hair"), 0.9)
    end
    Tab.rect(view, View.posOf(0, geo.barX, geo.barW), geo.barY + geo.barH, 1, 3, Tab.c("text"), 1)
end

function Tab.drawBar(view, geo, data)
    Tab.card(view, geo.bx, geo.by, geo.bw, geo.bh)
    local ok = data.status == "ok"
    for index, segment in ipairs(geo.segments) do
        local entry = nil
        if ok then entry = data.entries[index] end
        local width = math.max(1, segment.w - 1)
        if entry ~= nil and entry.unlocked then
            local alpha = 0.7
            if entry.current then alpha = 1 end
            Tab.rect(view, segment.x, geo.barY, width, geo.barH, data.tones[index], alpha)
        else
            Tab.rect(view, segment.x, geo.barY, width, geo.barH, Tab.c("locked"), 1)
            if width >= Tab.width(UIFont.Small, Tab.unknown) + 8 then
                Tab.textCentre(view, Tab.unknown, segment.x + width / 2, geo.barY + math.floor((geo.barH - geo.fontS) / 2), Tab.c("faint"), 0.8)
            end
        end
    end
    Tab.drawTicks(view, geo)
    if not ok then return end
    local tone = data.tones[data.index]
    local markerX = Tab.levelCenter(data.index, geo.barX, geo.barW)
    local label = nil
    if data.score ~= nil then
        markerX = Tab.markerX(data.score, geo.barX, geo.barW)
        label = Icons.signed(data.score)
    end
    local current = geo.segments[data.index]
    Tab.frame(view, current.x - 1, geo.barY - 1, math.max(1, current.w - 1) + 2, geo.barH + 2, Tab.c("optLight"), 1)
    Tab.rect(view, markerX, geo.barY - 3, 2, geo.barH + 6, Tab.c("optLight"), 1)
    if label ~= nil then
        local flagW = Tab.width(UIFont.Small, label) + 12
        local flagX = math.min(math.max(markerX - math.floor(flagW / 2), geo.barX), geo.barX + geo.barW - flagW)
        local flagY = geo.barY - geo.flagH - 6
        Tab.rect(view, flagX, flagY, flagW, geo.flagH, Tab.c("optPlate"), 1)
        Tab.frame(view, flagX, flagY, flagW, geo.flagH, tone, 1)
        Tab.textCentre(view, label, flagX + flagW / 2, flagY + 2, Tab.c("optLight"), 1)
        for step = 0, 3 do
            Tab.rect(view, markerX - (3 - step) + 1, flagY + geo.flagH + step, (3 - step) * 2, 1, tone, 1)
        end
    end
end

function Tab.tipLines(view, geo, data)
    if type(view.getMouseX) ~= "function" or type(view.getMouseY) ~= "function" then return nil end
    local mx, my = view:getMouseX(), view:getMouseY()
    if type(mx) ~= "number" or type(my) ~= "number" then return nil end
    if mx < geo.barX or mx > geo.barX + geo.barW or my < geo.barY - 4 or my > geo.tickY + geo.fontS then return nil end
    for _, segment in ipairs(geo.segments) do
        if mx >= segment.x and mx < segment.x + segment.w then
            local entry = data.entries[segment.index]
            if entry == nil then return nil end
            if not entry.unlocked then
                return { ProjectALife.Text.ui("Not reached yet"), ProjectALife.Text.ui("Levels you have not reached stay hidden") }
            end
            local lines = { Levels.name(entry.id) .. "  " .. tostring(Icons.rangeText(segment.index)) }
            for _, effect in ipairs(View.effects(segment.index)) do lines[#lines + 1] = effect.text end
            return lines
        end
    end
    return nil
end

function Tab.drawTip(view, geo, data)
    if data.status ~= "ok" then return end
    local lines = Tab.tipLines(view, geo, data)
    if lines == nil then return end
    local chrome = ProjectALife.UI2Chrome
    if chrome == nil or type(chrome.tip) ~= "function" then return end
    local widest = 0
    for _, line in ipairs(lines) do widest = math.max(widest, Tab.width(UIFont.Small, line)) end
    local w = math.min(geo.bw, widest + 24)
    local h = #lines * (geo.fontS + 2) + 18
    local x = math.max(geo.bx, math.min(view:getMouseX() - math.floor(w / 2), geo.bx + geo.bw - w))
    chrome.tip(view, x, math.max(2, geo.by - h - 4), w, lines, 1, UIFont.Small)
end

function Tab.drawStats(view, geo, data)
    local humans, zombies = Tab.counts(view, data)
    local gap = 8
    local cell = math.floor((geo.hw - gap) / 2)
    local cells = {
        { label = ProjectALife.Text.ui("Humans killed"), value = tostring(humans) },
        { label = ProjectALife.Text.ui("Zombies killed"), value = tostring(zombies) },
    }
    for index, entry in ipairs(cells) do
        local x = geo.hx + (index - 1) * (cell + gap)
        Tab.card(view, x, geo.sy, cell, geo.sh)
        Tab.text(view, entry.label, x + 10, geo.sy + 7, Tab.c("dim"), 1)
        Tab.textRight(view, entry.value, x + cell - 10, geo.sy + 7, Tab.c("text"), 1)
    end
end

function Tab.drawNote(view, geo, data)
    local dim = Tab.c("dim")
    for index, row in ipairs(geo.noteLines) do
        Tab.text(view, row, geo.hx + 2, geo.noteY + (index - 1) * geo.fontS, dim, 1)
    end
    for index, row in ipairs(geo.unitLines) do
        Tab.text(view, row, geo.hx + 2, geo.unitY + (index - 1) * geo.fontS, Tab.c("faint"), 1)
    end
    if data.status == "ok" then
        local known = data.hi - data.lo + 1
        local extra = ProjectALife.Text.ui("Levels you have not reached stay hidden. Known: {known} of {total}.",
            { known = tostring(known), total = tostring(Levels.count()) })
        Tab.text(view, extra, geo.hx + 2, geo.noteExtraY, Tab.c("faint"), 1)
    end
end

function Tab.drawRecent(list, y, row, width, height)
    local u = list.fontS
    local tone = Tab.c("optRisky")
    if row.up then tone = Tab.c("optSelect") end
    Tab.rect(list, 10, y + 1, width - 20, height - 3, tone, 0.06)
    Tab.rect(list, 10, y + 1, 2, height - 3, tone, 0.6)
    local ty = y + math.floor((height - u) / 2)
    Tab.text(list, row.amount, 20, ty, tone, 1)
    local left = 20 + Tab.width(UIFont.Small, row.amount) + 14
    local right = width - 22
    local stamp = nil
    local progress = ProjectALife.RepProgress
    if row.clock ~= nil and progress ~= nil then stamp = progress.clockText(row.clock) end
    local stampW = 0
    if stamp ~= nil and stamp ~= "" then
        stampW = Tab.width(UIFont.Small, stamp)
        Tab.textRight(list, stamp, right, ty, Tab.c("faint"), 1)
    end
    Tab.text(list, Tab.fit(UIFont.Small, row.title, right - left - stampW - 12), left, ty, Tab.c("text"), 1)
end

function Tab.drawRow(list, y, item, alt)
    local row = item.item
    if type(row) ~= "table" then return y + (item.height or list.itemheight) end
    local height = row.height
    local scroll = list:getYScroll()
    if y + scroll + height < 0 or y + scroll >= list.height then return y + height end
    local line, text, dim, locked = Tab.c("line"), Tab.c("text"), Tab.c("dim"), Tab.c("locked")
    local width = list:getWidth()
    local right = width - 22
    if row.kind == "head" then
        Tab.text(list, string.upper(row.title), 12, y + 6, dim, 1)
        local from = 12 + Tab.width(UIFont.Small, string.upper(row.title)) + 10
        Tab.rect(list, from, y + 6 + math.floor(list.fontS / 2), width - from - 12, 1, line, 0.6)
        return y + height
    elseif row.kind == "empty" then
        Tab.text(list, row.title, 20, y + 4, Tab.c("faint"), 1)
        Tab.text(list, Tab.fit(UIFont.Small, row.hint, right - 20), 20, y + 6 + list.fontS, dim, 1)
        return y + height
    elseif row.kind == "recent" then
        Tab.drawRecent(list, y, row, width, height)
        return y + height
    end
    local hover = list.mouseoverselected == item.index and list:isMouseOver()
    if hover and type(list.isMouseOverScrollBar) == "function" and list:isMouseOverScrollBar() then hover = false end
    local tone = row.tone
    if row.current and tone ~= nil then
        Tab.rect(list, 0, y, width, height - 1, tone, 0.14)
    elseif hover then
        Tab.rect(list, 0, y, width, height - 1, Tab.c("optLight"), 0.07)
    end
    if tone ~= nil then
        local alpha = 0.5
        if row.current then alpha = 1 end
        Tab.rect(list, 0, y, 3, height - 1, tone, alpha)
    else
        Tab.rect(list, 0, y, 3, height - 1, line, 0.6)
    end
    local texture = Icons.texture(row.unlocked and row.id or nil)
    local iconY = y + math.floor((height - 32) / 2)
    if texture ~= nil then
        list:drawTextureScaled(texture, 12, iconY, 32, 32, 1, 1, 1, 1)
    else
        Tab.rect(list, 12, iconY, 32, 32, locked, 1)
    end
    if row.unlocked then
        local rangeW = Tab.width(UIFont.Small, row.range or "")
        local tag = nil
        local tagW = 0
        if row.current then
            tag = ProjectALife.Text.ui("You are here")
            tagW = Tab.width(UIFont.Small, tag) + 12
        end
        Tab.textRight(list, row.range or "", right, y + 8, dim, 1)
        local titleRoom = right - rangeW - 12 - tagW - 54
        Tab.text(list, Tab.fit(UIFont.Medium, row.title, titleRoom), 54, y + 6, tone, 1, UIFont.Medium)
        if tag ~= nil then
            local tx = right - rangeW - 12 - tagW + 2
            Tab.rect(list, tx, y + 6, tagW - 4, list.fontS + 4, Tab.c("optImportant"), 0.16)
            Tab.frame(list, tx, y + 6, tagW - 4, list.fontS + 4, Tab.c("optImportant"), 0.9)
            Tab.textCentre(list, tag, tx + (tagW - 4) / 2, y + 8, Tab.c("optImportant"), 1)
        end
        local ty = y + 6 + list.fontM + 3
        for _, rowLine in ipairs(row.lines) do
            Tab.text(list, rowLine, 54, ty, text, 0.92)
            ty = ty + list.fontS
        end
        ty = ty + 4
        for _, effect in ipairs(row.effects) do
            local c = Tab.c(effect.tone)
            if effect.first then Tab.rect(list, 54, ty + math.floor(list.fontS / 2) - 1, 4, 4, c, 1) end
            Tab.text(list, effect.text, 66, ty, c, 0.95)
            ty = ty + list.fontS
        end
    else
        Tab.text(list, row.title, 54, y + math.floor((height - list.fontM) / 2), dim, 0.9, UIFont.Medium)
        Tab.textRight(list, row.hint, right, y + math.floor((height - list.fontS) / 2), Tab.c("faint"), 0.9)
    end
    Tab.rect(list, 10, y + height - 1, width - 20, 1, line, 0.5)
    return y + height
end

function Tab.build(view)
    local fontS, fontM = Tab.fonts()
    local pad = Tab.pad
    local geo = Tab.layout(view)
    local list = ISScrollingListBox:new(pad, geo.ly, view.width - pad * 2, geo.lh)
    list:initialise()
    list:instantiate()
    list.fontS, list.fontM = fontS, fontM
    list.font = UIFont.Small
    list.itemheight = 44
    list.drawBorder = true
    list.backgroundColor = Tab.rgba("panel", 0.96)
    list.borderColor = Tab.rgba("line", 1)
    list.selectionColor = Tab.rgba("accent", 0.0)
    list.mouseOverHighlightColor = Tab.rgba("text", 0.0)
    list.doDrawItem = Tab.drawRow
    list.selected = -1
    view:addChild(list)
    view.list = list
    return list
end

function Tab.ask(view, now, force)
    local store = ProjectALife.StatusStore
    if store == nil or type(store.request) ~= "function" then return false end
    if force ~= true and now - Tab.requestLastMs < Tab.requestGapMs then return false end
    if now - Tab.requestLastMs < 1500 then return false end
    local player = nil
    if type(getSpecificPlayer) == "function" then player = getSpecificPlayer(tonumber(view.playerNum) or 0) end
    if player == nil then return false end
    Tab.requestLastMs = now
    local ok = pcall(store.request, player)
    return ok
end

function Tab.opened(view, now)
    view.scrollPending = true
    view.askedAt = now
    Tab.ask(view, now, true)
end

function Tab.scrollToCurrent(view, data)
    local list = view.list
    if list == nil or data.status ~= "ok" or #list.items == 0 then return false end
    if type(list.topOfItem) ~= "function" or type(list.setYScroll) ~= "function" then return false end
    local top = list:topOfItem(data.index)
    local item = list.items[data.index]
    if top < 0 or item == nil then return false end
    local maxScroll = math.max(0, list:getScrollHeight() - list:getHeight())
    local target = math.min(maxScroll, math.max(0, top - math.floor((list:getHeight() - item.height) / 2)))
    list:setYScroll(-target)
    return true
end

function Tab.prerender(view)
    local now = Tab.nowMs()
    local fresh = view.lastFrameMs == nil or now - view.lastFrameMs > 400
    view.lastFrameMs = now
    if fresh then Tab.opened(view, now) end
    local data = Tab.snapshot(view)
    if data.status ~= "ok" then
        Tab.ask(view, now, false)
    elseif now - (view.askedAt or now) >= Tab.refreshMs then
        view.askedAt = now
        Tab.ask(view, now, false)
    end
end

function Tab.render(view)
    local geo = Tab.layout(view)
    local data = Tab.snapshot(view)
    Tab.fitList(view, geo)
    Tab.drawHeader(view, geo, data)
    Tab.drawBar(view, geo, data)
    Tab.drawStats(view, geo, data)
    Tab.drawNote(view, geo, data)
    Tab.drawTip(view, geo, data)
    if view.scrollPending == true and view.list ~= nil and view.list:getScrollHeight() > 0 then
        view.scrollPending = false
        Tab.scrollToCurrent(view, data)
    end
    Tab.size(view)
end

function Tab.size(view)
    if type(view.setWidthAndParentWidth) == "function" then view:setWidthAndParentWidth(view.width) end
    if type(view.setHeightAndParentHeight) == "function" then view:setHeightAndParentHeight(view.contentH) end
end

function Tab.fault(view, failure)
    view.faults = (view.faults or 0) + 1
    Tab.metrics.faults = Tab.metrics.faults + 1
    print("[ALIFE-REP] reputation tab fault " .. tostring(view.faults) .. ": " .. tostring(failure))
    if view.faults >= Tab.faultLimit then view.disabled = true end
end

function Tab.padOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("padfocus_reptab") == true
end

function Tab.padDown(view, button)
    if type(Joypad) ~= "table" or not Tab.padOn() then return false end
    local playerNum = tonumber(view.playerNum) or 0
    local window = nil
    if type(getPlayerInfoPanel) == "function" then window = getPlayerInfoPanel(playerNum) end
    if button == Joypad.LBumper or button == Joypad.RBumper then
        if type(window) == "table" and type(window.onJoypadDown) == "function" then window:onJoypadDown(button) end
        return true
    end
    if button == Joypad.BButton then
        local panel = type(window) == "table" and window.panel or nil
        if type(panel) == "table" and type(panel.getActiveView) == "function" and panel:getActiveView() == view
                and type(window.close) == "function" then
            window:close()
        end
        if type(setJoypadFocus) == "function" then setJoypadFocus(playerNum, nil) end
        Tab.metrics.padClosed = (Tab.metrics.padClosed or 0) + 1
        return true
    end
    if button == Joypad.AButton then
        view.scrollPending = true
        return true
    end
    return false
end

function Tab.padScroll(view, direction)
    if not Tab.padOn() then return false end
    local list = view.list
    if list == nil or type(list.getYScroll) ~= "function" or type(list.setYScroll) ~= "function" then return true end
    local step = (tonumber(list.itemheight) or 44) * direction
    local maxScroll = math.max(0, list:getScrollHeight() - list:getHeight())
    list:setYScroll(math.max(-maxScroll, math.min(0, list:getYScroll() - step)))
    return true
end

function Tab.padForget(window, view)
    if not Tab.padOn() or type(setJoypadFocus) ~= "function" then return false end
    if type(JoypadState) ~= "table" or type(JoypadState.players) ~= "table" then return false end
    local playerNum = tonumber(window.playerNum) or 0
    local data = JoypadState.players[playerNum + 1]
    if data == nil or data.focus ~= view then return false end
    setJoypadFocus(playerNum, nil)
    return true
end

function Tab.viewClass()
    if Tab.View ~= nil then return Tab.View end
    if type(ISPanel) ~= "table" or type(ISPanel.derive) ~= "function" then return nil end
    local View = ISPanel:derive("ALifeRepTab")
    function View:new(x, y, width, height, playerNum)
        local o = ISPanel.new(self, x, y, width, height)
        o.playerNum = playerNum or 0
        o.contentH = height
        o.background = false
        return o
    end
    function View:createChildren()
        Tab.build(self)
    end
    function View:prerender()
        if self.disabled == true then return end
        local ok, failure = pcall(Tab.prerender, self)
        if not ok then Tab.fault(self, failure) end
    end
    function View:render()
        if self.disabled == true then
            Tab.size(self)
            return
        end
        local ok, failure = pcall(Tab.render, self)
        if not ok then Tab.fault(self, failure) end
    end
    function View:onJoypadDown(button, joypadData)
        if Tab.padDown(self, button) then return end
        ISPanel.onJoypadDown(self, button, joypadData)
    end
    function View:onJoypadDirUp(joypadData)
        if Tab.padScroll(self, -1) then return end
        ISPanel.onJoypadDirUp(self, joypadData)
    end
    function View:onJoypadDirDown(joypadData)
        if Tab.padScroll(self, 1) then return end
        ISPanel.onJoypadDirDown(self, joypadData)
    end
    Tab.View = View
    return View
end

function Tab.widen(window, need)
    local panel = window.panel
    for _, entry in ipairs(panel.viewList) do
        local view = entry.view
        if type(view) == "table" then
            if type(view.setWidth) == "function" and (tonumber(view.width) or 0) < need then view:setWidth(need) end
            if tonumber(view.tabtotalwidth) ~= nil and view.tabtotalwidth < need then view.tabtotalwidth = need end
        end
    end
    if type(panel.setWidth) == "function" and (tonumber(panel.width) or 0) < need then panel:setWidth(need) end
    if type(window.setWidth) == "function" and (tonumber(window.width) or 0) < need then window:setWidth(need) end
end

function Tab.attach(window)
    if type(window) ~= "table" or window.alifeRepView ~= nil then return false end
    local panel = window.panel
    if type(panel) ~= "table" or type(panel.addView) ~= "function" or type(panel.viewList) ~= "table" then
        Tab.metrics.refused = Tab.metrics.refused + 1
        return false
    end
    if not Tab.wanted() then return false end
    local class = Tab.viewClass()
    if class == nil then
        Tab.metrics.refused = Tab.metrics.refused + 1
        return false
    end
    local width = math.max(Tab.minWidth, tonumber(panel.width) or 0)
    local view = class:new(0, 0, width, Tab.contentHeight(window.playerNum), window.playerNum)
    view:initialise()
    panel:addView(Tab.title(), view)
    window.alifeRepView = view
    if type(panel.getWidthOfAllTabs) == "function" then
        local need = panel:getWidthOfAllTabs() + 2
        Tab.widen(window, need)
        if need > view.width then view:setWidth(need) end
    end
    Tab.metrics.attached = Tab.metrics.attached + 1
    return true
end

function Tab.detach(window)
    local view = type(window) == "table" and window.alifeRepView or nil
    if view == nil then return false end
    local panel = window.panel
    if type(panel) ~= "table" or type(panel.removeView) ~= "function" then return false end
    local first = type(panel.viewList) == "table" and panel.viewList[1] or nil
    if type(panel.getActiveView) == "function" and panel:getActiveView() == view
            and first ~= nil and type(panel.activateView) == "function" then
        panel:activateView(first.name)
    end
    Tab.padForget(window, view)
    panel:removeView(view)
    window.alifeRepView = nil
    Tab.metrics.detached = Tab.metrics.detached + 1
    return true
end

function Tab.windows()
    local list = {}
    if type(getPlayerInfoPanel) ~= "function" then return list end
    local count = 1
    if type(getNumActivePlayers) == "function" then count = math.max(1, getNumActivePlayers()) end
    for index = 0, count - 1 do
        local ok, window = pcall(getPlayerInfoPanel, index)
        if ok and window ~= nil then list[#list + 1] = window end
    end
    return list
end

function Tab.apply()
    local changed = 0
    local wanted = Tab.wanted()
    for _, window in ipairs(Tab.windows()) do
        local done
        if wanted then done = Tab.attach(window) else done = Tab.detach(window) end
        if done then changed = changed + 1 end
    end
    return changed
end

function Tab.wrap()
    if Tab.wrapped then return true end
    local class = ISCharacterInfoWindow
    if type(class) ~= "table" or type(class.createChildren) ~= "function" then return false end
    local original = class.createChildren
    class.createChildren = function(self, ...)
        original(self, ...)
        pcall(Tab.attach, self)
    end
    Tab.wrapped = true
    return true
end

function Tab.install()
    Tab.wrap()
    return Tab.apply()
end

Tab.wrap()
if type(Events) == "table" and Events.OnGameStart ~= nil and type(Events.OnGameStart.Add) == "function" then
    Events.OnGameStart.Add(Tab.install)
end
if type(Events) == "table" and Events.OnCreatePlayer ~= nil and type(Events.OnCreatePlayer.Add) == "function" then
    Events.OnCreatePlayer.Add(Tab.install)
end

return Tab
