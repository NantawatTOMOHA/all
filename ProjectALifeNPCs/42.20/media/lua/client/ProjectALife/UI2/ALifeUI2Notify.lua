require "ProjectALife/Core/ALifeDeathGuard"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Hud"
require "ProjectALife/UI2/ALifeUI2Prefs"

ProjectALife = ProjectALife or {}

local Notify = {
    stack = {},
    queue = {},
    history = {},
    historyCap = 80,
    lastShown = {},
    anim = {},
    gapPx = 8,
    maxDetail = 3,
    mergeMs = 10000,
    staleMs = 20000,
    metrics = { pushed = 0, shown = 0, merged = 0, held = 0, hidden = 0, dropped = 0, silent = 0 },
}
ProjectALife.UI2Notify = Notify

Notify.cats = {
    rep = { prio = 1, gap = 10000, tone = "info", icon = "up" },
    rank = { prio = 2, gap = 10000, tone = "info", icon = "up", ttl = 6500 },
    task = { prio = 2, gap = 0, tone = "warn", icon = "task", ttl = 6500 },
    crew = { prio = 2, gap = 6000, tone = "warn", icon = "crew" },
    car = { prio = 1, gap = 10000, tone = "info", icon = "car" },
    danger = { prio = 3, gap = 4000, tone = "bad", icon = "alert", ttl = 7000 },
    base = { prio = 1, gap = 10000, tone = "info", icon = "base" },
    talk = { prio = 1, gap = 6000, tone = "info", icon = "talk" },
    system = { prio = 0, gap = 10000, tone = "info", icon = "info" },
}

Notify.tones = { info = "accent", pos = "accent", good = "green", warn = "optImportant", bad = "red" }
Notify.order = { "rep", "rank", "task", "crew", "car", "danger", "base", "talk", "system" }

function Notify.color(tone)
    local T = ProjectALife.UI2Kit.T
    local K = T.skin("toast")
    return K[Notify.tones[tone] ~= nil and tone or "info"]
end

function Notify.now()
    return ProjectALife.UI2Kit.now()
end

function Notify.text(str, vars)
    return ProjectALife.Text.ui(str, vars)
end

function Notify.px(value)
    return ProjectALife.TalkUi.px(value)
end

function Notify.snap(value)
    return math.floor((value + 4) / 8) * 8
end

function Notify.snapUp(value)
    return math.ceil(value / 8) * 8
end

function Notify.mode()
    local value = ProjectALife.UI2Prefs.get("notify")
    if value == "important" or value == "off" then return value end
    return "full"
end

function Notify.maxCards()
    local value = ProjectALife.UI2Prefs.get("notifyMax")
    if value == "one" then return 1 end
    if value == "two" then return 2 end
    return 3
end

function Notify.moving()
    local prefs = ProjectALife.UI2Prefs
    return prefs.calm() ~= true and ProjectALife.UI2Kit.animated() == true
end

function Notify.ready()
    local hud = ProjectALife.UI2Hud
    if hud == nil or hud.layer == nil then return false end
    return type(getSpecificPlayer) == "function" and getSpecificPlayer(0) ~= nil
end

function Notify.quiet()
    local talk = ProjectALife.UI2Talk
    local panel = talk ~= nil and talk.active or nil
    if panel ~= nil and type(panel.isVisible) == "function" and panel:isVisible() then return true end
    local classic = ProjectALife.TalkMenu
    local window = classic ~= nil and classic.instance or nil
    return window ~= nil and type(window.isVisible) == "function" and window:isVisible() == true
end

function Notify.clock()
    if type(getGameTime) ~= "function" then return "--:--" end
    local time = getGameTime()
    if time == nil or type(time.getHour) ~= "function" then return "--:--" end
    local hour, minute = tonumber(time:getHour()) or 0, tonumber(time:getMinutes()) or 0
    return string.format("%02d:%02d", hour, minute)
end


function Notify.reset()
    Notify.stack, Notify.queue, Notify.lastShown = {}, {}, {}
    Notify.lay = nil
    Notify.anim = {}
end

function Notify.entry(spec, now)
    local def = Notify.cats[spec.cat] or Notify.cats.system
    local cat = Notify.cats[spec.cat] ~= nil and spec.cat or "system"
    local title = tostring(spec.title or spec.text or "")
    local detail = spec.title ~= nil and spec.text ~= nil and tostring(spec.text) or ""
    local prio = tonumber(spec.prio) or def.prio
    local ttl = tonumber(spec.ttl) or def.ttl or 4800
    if prio >= 2 and ttl < 6500 then ttl = 6500 end
    local extra = math.max(0, #title + #detail - 48) * 45
    ttl = math.min(9000, ttl + extra)
    local timer = tonumber(spec.timer)
    if timer ~= nil and timer > 0 then ttl = 7000 else timer = nil end
    if type(spec.raid) == "table" and tonumber(spec.ttl) ~= nil then ttl = tonumber(spec.ttl) end
    return {
        raid = spec.raid,
        timerEnd = timer ~= nil and now + timer or nil, timerTotal = timer,
        cat = cat, title = title, detail = detail, tone = Notify.tones[spec.tone] ~= nil and spec.tone or def.tone,
        icon = spec.icon or def.icon, prio = prio, ttl = ttl, key = spec.key or (cat .. ":" .. title), label = spec.label, live = spec.live == true,
        at = now, count = 1, silent = spec.silent == true,
    }
end

function Notify.record(entry, now)
    local list = Notify.history
    local last = list[#list]
    if last ~= nil and last.key == entry.key and now - last.at < Notify.mergeMs then
        if not entry.live then last.count = last.count + 1 end
        last.at, last.title, last.detail, last.tone, last.clock = now, entry.title, entry.detail, entry.tone, Notify.clock()
        return last
    end
    local row = { at = now, clock = Notify.clock(), cat = entry.cat, title = entry.title, detail = entry.detail,
        tone = entry.tone, key = entry.key, count = 1, label = entry.label }
    list[#list + 1] = row
    if #list > Notify.historyCap then table.remove(list, 1) end
    return row
end

function Notify.allowed(entry)
    local mode = Notify.mode()
    if mode == "off" then return entry.prio >= 3 end
    if mode == "important" then return entry.prio >= 2 end
    return true
end

function Notify.find(list, key)
    for index = 1, #list do
        if list[index].key == key then return list[index], index end
    end
    return nil
end

function Notify.findCat(list, cat)
    for index = 1, #list do
        if list[index].cat == cat then return list[index], index end
    end
    return nil
end

function Notify.absorb(card, entry, now)
    if not entry.live then card.count = card.count + 1 end
    card.title, card.detail, card.tone, card.icon = entry.title, entry.detail, entry.tone, entry.icon
    card.key, card.label = entry.key, entry.label
    if entry.raid ~= nil then card.raid = entry.raid end
    if entry.timerEnd ~= nil then
        card.timerEnd = entry.timerEnd
        card.timerTotal = math.max(card.timerTotal or 0, entry.timerTotal)
    end
    if card.born ~= nil then
        card.endAt = now + entry.ttl
        card.bump = now
    end
    if entry.prio > card.prio then card.prio = entry.prio end
    Notify.metrics.merged = Notify.metrics.merged + 1
    return card
end

function Notify.textBlank(value)
    local text = ProjectALife.Text
    return text ~= nil and type(text.on) == "function" and text.on() and text.blank(value)
end

function Notify.onceStore(create)
    Notify.onceMem = Notify.onceMem or {}
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil or type(player.getModData) ~= "function" then return Notify.onceMem end
    if create ~= true and type(player.hasModData) == "function" and player:hasModData() ~= true then return Notify.onceMem end
    local data = player:getModData()
    if type(data) ~= "table" then return Notify.onceMem end
    if type(data.ALifeTipsSeen) ~= "table" then
        if create ~= true then return Notify.onceMem end
        data.ALifeTipsSeen = {}
    end
    return data.ALifeTipsSeen
end

function Notify.onceSeen(key)
    if Notify.onceMem ~= nil and Notify.onceMem[key] == true then return true end
    return Notify.onceStore(false)[key] == true
end

function Notify.onceMark(key)
    Notify.onceMem = Notify.onceMem or {}
    Notify.onceMem[key] = true
    Notify.onceStore(true)[key] = true
end

function Notify.push(spec)
    if type(spec) ~= "table" then return false end
    local once = type(spec.once) == "string" and Notify.row("toast_wrap") and spec.once or nil
    if once ~= nil and Notify.onceSeen(once) then return false end
    local shown = Notify.pushCard(spec)
    if shown and once ~= nil then Notify.onceMark(once) end
    return shown
end

function Notify.pushCard(spec)
    local now = Notify.now()
    local entry = Notify.entry(spec, now)
    if entry.title == "" then return false end
    if Notify.textBlank(entry.title) then return false end
    Notify.metrics.pushed = Notify.metrics.pushed + 1
    Notify.record(entry, now)
    if ProjectALife.UiSwitch ~= nil and not ProjectALife.UiSwitch.on("uiToasts") then
        Notify.metrics.hidden = Notify.metrics.hidden + 1
        return false
    end
    if entry.silent then
        Notify.metrics.silent = Notify.metrics.silent + 1
        return false
    end
    if not Notify.allowed(entry) then
        Notify.metrics.hidden = Notify.metrics.hidden + 1
        return false
    end
    local same = Notify.find(Notify.stack, entry.key)
    if same ~= nil then Notify.absorb(same, entry, now); return true end
    same = Notify.find(Notify.queue, entry.key)
    if same ~= nil then Notify.absorb(same, entry, now); return true end
    local def = Notify.cats[entry.cat]
    local last = Notify.lastShown[entry.cat]
    if def.gap > 0 and last ~= nil and now - last < def.gap then
        local live = Notify.findCat(Notify.stack, entry.cat)
        if live ~= nil then Notify.absorb(live, entry, now); return true end
        local held = Notify.findCat(Notify.queue, entry.cat)
        if held ~= nil then Notify.absorb(held, entry, now); return true end
        if entry.prio < 3 then
            entry.notBefore = last + def.gap
            Notify.metrics.held = Notify.metrics.held + 1
        end
    end
    Notify.queue[#Notify.queue + 1] = entry
    return true
end

function Notify.drop(key)
    local now = Notify.now()
    local card = Notify.find(Notify.stack, key)
    if card ~= nil and card.endAt > now + 200 then card.endAt = now + 200 end
    local queued, at = Notify.find(Notify.queue, key)
    if queued ~= nil then table.remove(Notify.queue, at) end
end

function Notify.say(text, cat, tone, key)
    return Notify.push({ title = text, cat = cat, tone = tone, key = key })
end

function Notify.nextEntry(now, quiet)
    local best = nil
    for index, entry in ipairs(Notify.queue) do
        local due = entry.notBefore == nil or now >= entry.notBefore
        if due and (not quiet or entry.prio >= 3) then
            if best == nil or entry.prio > Notify.queue[best].prio then best = index end
        end
    end
    return best
end

function Notify.pump(now, L)
    local quiet = Notify.quiet()
    for index = #Notify.queue, 1, -1 do
        local entry = Notify.queue[index]
        if entry.prio < 3 and now - entry.at > Notify.staleMs then
            table.remove(Notify.queue, index)
            Notify.metrics.dropped = Notify.metrics.dropped + 1
        end
    end
    while #Notify.stack < L.maxCards do
        local at = Notify.nextEntry(now, quiet)
        if at == nil then break end
        local entry = Notify.queue[at]
        local used = Notify.used(L)
        local need = Notify.cardH(entry, L) + (used > 0 and L.gap or 0)
        if used + need > L.avail then break end
        local card = table.remove(Notify.queue, at)
        card.born, card.endAt = now, now + card.ttl
        Notify.stack[#Notify.stack + 1] = card
        Notify.lastShown[card.cat] = now
        Notify.metrics.shown = Notify.metrics.shown + 1
    end
    local waiting = Notify.nextEntry(now, quiet)
    if waiting ~= nil and Notify.queue[waiting].prio >= 3 then Notify.bump(now) end
end

function Notify.bump(now)
    local victim = nil
    for _, card in ipairs(Notify.stack) do
        if card.prio < 3 and card.endAt > now + 500 and (victim == nil or card.born < victim.born) then victim = card end
    end
    if victim ~= nil then victim.endAt = now + 300 end
end


function Notify.sidebarWidth()
    local width = 64
    if type(getCore) == "function" then
        local core = getCore()
        if core ~= nil and type(core.getOptionSidebarSize) == "function" then
            local size = tonumber(core:getOptionSidebarSize()) or 2
            if size == 6 and type(core.getOptionFontSizeReal) == "function" then size = (tonumber(core:getOptionFontSizeReal()) or 2) - 1 end
            if size <= 1 then width = 48
            elseif size == 2 then width = 64
            elseif size == 3 then width = 80
            elseif size == 4 then width = 96
            else width = 128 end
        end
    end
    return width
end

function Notify.reserved(sw, sh)
    local list = {}
    local tw = Notify.sidebarWidth()
    local th = math.floor(tw * 0.75)
    list[#list + 1] = { id = "sidebar", x = 10, y = 10, w = tw, h = tw + th + 5 + 7 * (th + 9) }
    local chat = type(ISChat) == "table" and ISChat.instance or nil
    if chat ~= nil and type(chat.getX) == "function" and type(chat.getHeight) == "function" then
        list[#list + 1] = { id = "chat", x = chat:getX(), y = chat:getY(), w = chat:getWidth(), h = chat:getHeight() }
    else
        list[#list + 1] = { id = "chat", x = 15, y = sh - 400, w = 500, h = 200 }
    end
    local hotW = math.min(sw - 40, 11 * 64 + 12)
    list[#list + 1] = { id = "hotbar", x = math.floor((sw - hotW) / 2), y = sh - 72, w = hotW, h = 72 }
    local bar = ProjectALife.UI2RepBar
    if bar ~= nil and type(bar.cardRect) == "function" then
        local rect = bar.cardRect(sw, sh)
        if rect ~= nil then list[#list + 1] = { id = "repcard", x = rect.x, y = rect.y, w = rect.w, h = rect.h } end
    end
    return list
end

function Notify.hits(a, b)
    return a.x < b.x + b.w and a.x + a.w > b.x and a.y < b.y + b.h and a.y + a.h > b.y
end

function Notify.row(name)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" then return true end
    return lab.enabled(name) == true
end

function Notify.wrapDetail(text, room)
    local Kit = ProjectALife.UI2Kit
    local rows = Kit.wrap(UIFont.Small, text, room)
    local cap = Notify.maxDetail
    if #rows <= cap then return rows end
    local out = {}
    for index = 1, cap - 1 do out[index] = rows[index] end
    local line = ""
    for word in string.gmatch(table.concat(rows, " ", cap), "%S+") do
        local try = line == "" and word or (line .. " " .. word)
        if Kit.measure(UIFont.Small, try .. "...") > room then break end
        line = try
    end
    if line == "" then out[cap] = Kit.fit(UIFont.Small, rows[cap], room) else out[cap] = line .. "..." end
    return out
end

function Notify.fitText(card, L)
    local Kit = ProjectALife.UI2Kit
    local room = L.w - 24 - L.badge - 12
    if card.count > 1 then room = room - Kit.measure(UIFont.Small, "x" .. tostring(card.count)) - 8 end
    card.fitW, card.fitN, card.fitT, card.fitD = L.w, card.count, card.title, card.detail
    card.shownTitle, card.shownDetail, card.dRows = card.title, card.detail, nil
    local wrap = Notify.row("toast_wrap")
    local detail = card.detail
    if Kit.measure(UIFont.Medium, card.title) > room then
        local lines = Kit.wrap(UIFont.Medium, card.title, room)
        if #lines >= 2 then
            card.shownTitle = lines[1]
            local rest = {}
            for index = 2, #lines do rest[#rest + 1] = lines[index] end
            detail = table.concat(rest, " ")
            if card.detail ~= "" then detail = detail .. " - " .. card.detail end
            card.shownDetail = detail
        end
    end
    if wrap and detail ~= "" then
        card.dRows = Notify.wrapDetail(detail, L.w - L.badge - 38)
        card.shownDetail = table.concat(card.dRows, " ")
    end
end

function Notify.cardH(card, L)
    if card.raid ~= nil and ProjectALife.RaidCard ~= nil then return ProjectALife.RaidCard.height(card, L) end
    if card.fitW ~= L.w or card.fitN ~= card.count or card.fitT ~= card.title or card.fitD ~= card.detail then Notify.fitText(card, L) end
    local rows = 1
    if card.label ~= nil then rows = rows + 1 end
    if card.shownDetail ~= "" then rows = rows + 1 end
    card.rows = rows
    local more = card.dRows ~= nil and #card.dRows or 0
    if more > 1 and L.med ~= nil and L.small ~= nil then
        local body = L.med + (card.label ~= nil and L.small + 2 or 0) + 2 + more * L.small
        return Notify.snapUp(L.pad * 2 + body)
    end
    if rows == 3 then return L.h3 end
    if rows == 2 then return L.h2 end
    return L.h1
end

function Notify.used(L)
    local total = 0
    for index, card in ipairs(Notify.stack) do total = total + Notify.cardH(card, L) + (index > 1 and L.gap or 0) end
    local last = Notify.stack[#Notify.stack]
    if last ~= nil and last.y ~= nil then total = math.max(total, math.floor(last.y + 0.5) + Notify.cardH(last, L) - L.y) end
    return total
end

function Notify.layout(sw, sh)
    local Kit = ProjectALife.UI2Kit
    local pad = math.max(8, Notify.snap(Notify.px(8)))
    local med, small = Kit.fontH(UIFont.Medium), Kit.fontH(UIFont.Small)
    local h1 = Notify.snapUp(pad * 2 + med)
    local h2 = Notify.snapUp(pad * 2 + med + 2 + small)
    local h3 = Notify.snapUp(pad * 2 + med + 4 + small * 2)
    local badge = Notify.snap(Notify.px(24))
    local gap = Notify.gapPx
    local w = math.min(Notify.snap(Notify.px(336)), Notify.snap(math.floor(sw * 0.36)))
    local x = Notify.snap(10 + Notify.sidebarWidth() + Notify.px(24))
    local top = Notify.snap(math.max(math.floor(sh * 0.14), 96))
    local zones = Notify.reserved(sw, sh)
    local column = { x = x, y = 0, w = w, h = sh }
    for _, zone in ipairs(zones) do
        if zone.id == "repcard" and Notify.hits(column, zone) and zone.y < top and zone.y + zone.h + 8 > top then
            top = Notify.snap(zone.y + zone.h + 8)
        end
    end
    local bottom = Notify.snapUp(sh * 0.7)
    for _, zone in ipairs(zones) do
        local probe = { x = x, y = top, w = w, h = bottom - top }
        if zone.y >= top and Notify.hits(probe, zone) then bottom = math.min(bottom, zone.y - 16) end
    end
    local avail = math.max(h1, bottom - top)
    return { x = x, y = top, w = w, h1 = h1, h2 = h2, h3 = h3, pad = pad, gap = gap, badge = badge, med = med, small = small, maxCards = Notify.maxCards(),
        avail = avail, bottom = top + avail, zones = zones }
end

function Notify.rects(L)
    local out, y = {}, L.y
    for _, card in ipairs(Notify.stack) do
        local h = Notify.cardH(card, L)
        out[#out + 1] = { x = L.x, y = y, w = L.w, h = h }
        y = y + h + L.gap
    end
    return out
end


Notify.glyphs = {}

function Notify.glyphs.up(el, x, y, c, a, ink)
    local Kit = ProjectALife.UI2Kit
    Kit.rect(el, x + 6, y, 4, 3, c, a)
    Kit.rect(el, x + 3, y + 3, 10, 3, c, a)
    Kit.rect(el, x, y + 6, 16, 2, c, a)
    Kit.rect(el, x + 5, y + 8, 6, 7, c, a)
end

function Notify.glyphs.down(el, x, y, c, a, ink)
    local Kit = ProjectALife.UI2Kit
    Kit.rect(el, x + 5, y + 1, 6, 7, c, a)
    Kit.rect(el, x, y + 8, 16, 2, c, a)
    Kit.rect(el, x + 3, y + 10, 10, 3, c, a)
    Kit.rect(el, x + 6, y + 13, 4, 3, c, a)
end

function Notify.glyphs.alert(el, x, y, c, a, ink)
    local Kit = ProjectALife.UI2Kit
    Kit.rect(el, x + 6, y + 1, 4, 4, c, a)
    Kit.rect(el, x + 3, y + 5, 10, 4, c, a)
    Kit.rect(el, x, y + 9, 16, 6, c, a)
    Kit.rect(el, x + 7, y + 5, 2, 5, ink, a)
    Kit.rect(el, x + 7, y + 11, 2, 2, ink, a)
end

function Notify.glyphs.task(el, x, y, c, a, ink)
    local Kit = ProjectALife.UI2Kit
    Kit.frame(el, x + 2, y + 2, 12, 12, c, a)
    Kit.rect(el, x + 6, y + 6, 4, 4, c, a)
end

function Notify.glyphs.car(el, x, y, c, a, ink)
    local Kit = ProjectALife.UI2Kit
    Kit.rect(el, x + 4, y + 3, 8, 4, c, a)
    Kit.rect(el, x + 1, y + 7, 14, 5, c, a)
    Kit.rect(el, x + 3, y + 12, 3, 3, c, a)
    Kit.rect(el, x + 10, y + 12, 3, 3, c, a)
end

function Notify.glyphs.crew(el, x, y, c, a, ink)
    local Kit = ProjectALife.UI2Kit
    Kit.rect(el, x + 1, y + 2, 5, 5, c, a)
    Kit.rect(el, x, y + 8, 7, 7, c, a)
    Kit.rect(el, x + 10, y + 2, 5, 5, c, a)
    Kit.rect(el, x + 9, y + 8, 7, 7, c, a)
end

function Notify.glyphs.base(el, x, y, c, a, ink)
    local Kit = ProjectALife.UI2Kit
    Kit.rect(el, x + 6, y + 1, 4, 3, c, a)
    Kit.rect(el, x + 3, y + 4, 10, 3, c, a)
    Kit.rect(el, x + 2, y + 8, 12, 7, c, a)
    Kit.rect(el, x + 6, y + 10, 4, 5, ink, a)
end

function Notify.glyphs.talk(el, x, y, c, a, ink)
    local Kit = ProjectALife.UI2Kit
    Kit.rect(el, x + 1, y + 2, 14, 9, c, a)
    Kit.rect(el, x + 4, y + 11, 3, 3, c, a)
    Kit.rect(el, x + 4, y + 5, 8, 4, ink, 0.6 * a)
end

function Notify.glyphs.info(el, x, y, c, a, ink)
    local Kit = ProjectALife.UI2Kit
    Kit.rect(el, x + 1, y + 1, 14, 14, c, a)
    Kit.rect(el, x + 7, y + 3, 2, 2, ink, a)
    Kit.rect(el, x + 7, y + 6, 2, 6, ink, a)
end

function Notify.glyphs.check(el, x, y, c, a, ink)
    local Kit = ProjectALife.UI2Kit
    Kit.rect(el, x + 1, y + 8, 4, 3, c, a)
    Kit.rect(el, x + 4, y + 10, 4, 3, c, a)
    Kit.rect(el, x + 7, y + 6, 4, 4, c, a)
    Kit.rect(el, x + 10, y + 2, 4, 5, c, a)
end

function Notify.phase(card, now)
    local moving = Notify.moving()
    local inMs, outMs = moving and 220 or 120, moving and 200 or 120
    local age = now - card.born
    local alpha, slide = 1, 0
    if age < inMs then
        local t = math.max(0, age / inMs)
        t = 1 - (1 - t) * (1 - t)
        alpha = t
        if moving then slide = -math.floor((1 - t) * Notify.px(16)) end
    end
    if now > card.endAt then
        local t = (now - card.endAt) / outMs
        if t >= 1 then return nil end
        alpha = math.min(alpha, 1 - t)
        if moving then slide = slide - math.floor(t * Notify.px(8)) end
    end
    return alpha, slide
end

function Notify.label(cat)
    local Text = ProjectALife.Text
    if cat == "rep" then return Text.ui("Reputation") end
    if cat == "rank" then return Text.ui("Standing") end
    if cat == "task" then return Text.ui("Task") end
    if cat == "crew" then return Text.ui("Companion") end
    if cat == "car" then return Text.ui("Vehicle") end
    if cat == "danger" then return Text.ui("Warning") end
    if cat == "base" then return Text.ui("Safehouse") end
    if cat == "talk" then return Text.ui("Talk") end
    return Text.ui("System")
end

function Notify.tag(card)
    if card.label ~= nil then return ProjectALife.UI2Theme.caseText(card.label) end
    return ProjectALife.UI2Theme.caseText(Notify.label(card.cat))
end

function Notify.clockText(ms)
    local seconds = math.max(0, math.ceil(ms / 1000))
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

function Notify.plain(str)
    return string.find(str, "[^\32-\126]") == nil
end

function Notify.trackedWidth(str, font, track)
    local Kit = ProjectALife.UI2Kit
    local total = 0
    for index = 1, #str do total = total + Kit.measure(font, string.sub(str, index, index)) + track end
    return total - track
end

function Notify.tracked(el, str, x, y, c, a, font, track, maxW)
    local Kit = ProjectALife.UI2Kit
    if not Notify.plain(str) or (maxW ~= nil and Notify.trackedWidth(str, font, track) > maxW) then
        Kit.shadow(el, Kit.fit(font, str, maxW or 4000), x, y, c, a, font)
        return false
    end
    local at = x
    for index = 1, #str do
        local ch = string.sub(str, index, index)
        if ch ~= " " then Kit.shadow(el, ch, at, y, c, a, font) end
        at = at + Kit.measure(font, ch) + track
    end
    return true
end

function Notify.backdrop(el, x, y, w, h, a, strength, fromRight)
    local Kit = ProjectALife.UI2Kit
    local black = Kit.T.skin("toast").back
    local strips = 8
    local step = math.ceil(w / strips)
    for index = 0, strips - 1 do
        local t = (index + 0.5) / strips
        local fall = 1
        if t > 0.4 then fall = 0.5 + 0.5 * math.cos((t - 0.4) / 0.6 * math.pi) end
        local sx = fromRight and (x + w - (index + 1) * step) or (x + index * step)
        local ex = sx + step
        if sx < x then sx = x end
        if ex > x + w then ex = x + w end
        if ex > sx then Kit.rect(el, sx, y, ex - sx, h, black, strength * fall * a) end
    end
end

function Notify.tile(el, x, y, w, h, c, a)
    local Kit = ProjectALife.UI2Kit
    Kit.rect(el, x, y, w - 3, h, c, 0.96 * a)
    Kit.rect(el, x + w - 3, y, 3, h, Kit.T.mix(c, Kit.T.skin("toast").back, 0.35), 0.96 * a)
    return x + w + 4
end

function Notify.headIcon(el, x, y, size, c, a)
    local Kit = ProjectALife.UI2Kit
    Kit.frame(el, x, y, size, size, c, a)
    Kit.rect(el, x + math.floor(size / 2) - 2, y + math.floor(size / 2) - 3, 2, 6, c, a)
    Kit.rect(el, x + math.floor(size / 2), y + math.floor(size / 2) - 2, 2, 4, c, a)
end

function Notify.paintCard(layer, L, card, y, a, slide, now)
    if card.raid ~= nil and ProjectALife.RaidCard ~= nil then return ProjectALife.RaidCard.paint(layer, L, card, y, a, slide, now) end
    if card.title ~= nil and Notify.textBlank(card.title) then return end
    local Kit = ProjectALife.UI2Kit
    local Ch = ProjectALife.UI2Chrome
    local T = Kit.T
    local K = T.skin("toast")
    local c = Notify.color(card.tone)
    local x = L.x + slide
    local w, h = L.w, Notify.cardH(card, L)
    card.px, card.py, card.ph = x, y, h
    local lit = card.bump ~= nil and now - card.bump < 300 and (1 - (now - card.bump) / 300) or 0
    Notify.backdrop(layer, x, y, w, h, a, 0.5 + lit * 0.1, false)
    local tileH = h - 4
    local tx = Notify.tile(layer, x + 8, y + 2, L.badge, tileH, c, a)
    local icon = card.icon
    local gx, gy = x + 8 + math.floor((L.badge - 16) / 2) + 1, y + 2 + math.floor((tileH - 16) / 2)
    if type(icon) == "string" then
        local draw = Notify.glyphs[icon] or Notify.glyphs.info
        draw(layer, gx, gy, K.ink, 0.92 * a, c)
    elseif icon ~= nil and type(layer.drawTextureScaled) == "function" then
        layer:drawTextureScaled(icon, x + 8, y + 2 + math.floor((tileH - L.badge) / 2), L.badge, L.badge, a, 1, 1, 1)
    end
    tx = tx + 14
    local right = x + w - 12
    local med, small = Kit.fontH(UIFont.Medium), Kit.fontH(UIFont.Small)
    local rowY = y + L.pad
    if card.rows == 1 then rowY = y + math.floor((h - med) / 2) end
    local track = math.max(1, math.floor(small / 12))
    if card.label ~= nil then
        local size = small - 2
        Notify.headIcon(layer, tx, rowY + 1, size, c, 0.95 * a)
        Ch.boldText(layer, ProjectALife.UI2Theme.caseText(card.label), tx + size + 8, rowY, c, a, UIFont.Small)
        rowY = rowY + small + 2
    end
    if card.timerEnd ~= nil then
        local left = card.timerEnd - now
        local tc = left < card.timerTotal * 0.25 and K.timerFill or c
        local clock = Notify.clockText(left)
        Kit.textRight(layer, clock, right, rowY + math.floor((med - small) / 2), tc, a, UIFont.Small)
        right = right - Kit.measure(UIFont.Small, clock) - 8
    elseif card.count > 1 then
        local label = "x" .. tostring(card.count)
        Kit.textRight(layer, label, right, rowY + math.floor((med - small) / 2), lit > 0 and K.text or c, a, UIFont.Small)
        right = right - Kit.measure(UIFont.Small, label) - 8
    end
    if card.label ~= nil then
        Ch.boldText(layer, Kit.fit(UIFont.Medium, ProjectALife.UI2Theme.caseText(card.shownTitle), right - tx), tx, rowY, K.text, a, UIFont.Medium)
    else
        Kit.shadow(layer, Kit.fit(UIFont.Medium, card.shownTitle, right - tx), tx, rowY, K.text, a, UIFont.Medium)
    end
    if card.dRows ~= nil and #card.dRows > 0 then
        for index = 1, #card.dRows do
            Kit.text(layer, Kit.fit(UIFont.Small, card.dRows[index], x + w - 12 - tx), tx, rowY + med + 2 + (index - 1) * small, K.detail, a, UIFont.Small)
        end
    elseif card.shownDetail ~= "" then
        Kit.text(layer, Kit.fit(UIFont.Small, card.shownDetail, x + w - 12 - tx), tx, rowY + med + 2, K.detail, a, UIFont.Small)
    end
    if card.timerEnd ~= nil then
        local fraction = math.max(0, math.min(1, (card.timerEnd - now) / math.max(1, card.timerTotal)))
        local bx, bw, by = tx, x + w - 12 - tx, y + h - 8
        Kit.rect(layer, bx, by, bw, 6, K.timerTrack, 0.55 * a)
        Kit.frame(layer, bx, by, bw, 6, K.timerFill, 0.7 * a)
        local fill = math.floor((bw - 2) * fraction)
        Kit.rect(layer, bx + 1, by + 1, fill, 4, K.timerFill, a)
        Kit.rect(layer, bx + 1, by + 1, fill, 2, K.text, 0.28 * a)
        return
    end
end

function Notify.cachedLayout(sw, sh, now)
    local L = Notify.lay
    local scale = ProjectALife.TalkUi.textScale()
    local max = Notify.maxCards()
    if L == nil or Notify.layAt == nil or now - Notify.layAt > 500 or Notify.laySw ~= sw or Notify.laySh ~= sh
        or Notify.layScale ~= scale or Notify.layMax ~= max then
        L = Notify.layout(sw, sh)
        Notify.lay, Notify.layAt, Notify.laySw, Notify.laySh, Notify.layScale, Notify.layMax = L, now, sw, sh, scale, max
    end
    return L
end

function Notify.paint(layer, sw, sh, dt, now)
    if #Notify.stack == 0 and #Notify.queue == 0 then return end
    local L = Notify.cachedLayout(sw, sh, now)
    Notify.step(now, L)
    local opacity = ProjectALife.TalkUi.opacity()
    local Kit = ProjectALife.UI2Kit
    local want, floor = L.y, L.y
    for _, card in ipairs(Notify.stack) do
        local alpha, slide = Notify.phase(card, now)
        local h = Notify.cardH(card, L)
        card.y = Kit.ease(card.y, want, 0.78, dt)
        if not Notify.moving() then card.y = want end
        if card.y < floor then card.y = floor end
        if alpha ~= nil then
            Notify.paintCard(layer, L, card, math.floor(card.y + 0.5), alpha * opacity, slide, now)
        end
        floor = math.floor(card.y + 0.5) + h + L.gap
        want = want + h + L.gap
    end
end

function Notify.step(now, L)
    for index = #Notify.stack, 1, -1 do
        local card = Notify.stack[index]
        if Notify.phase(card, now) == nil then table.remove(Notify.stack, index) end
    end
    while #Notify.stack > 1 and (#Notify.stack > L.maxCards or Notify.used(L) > L.avail) do
        local card = table.remove(Notify.stack)
        card.born, card.y = nil, nil
        table.insert(Notify.queue, 1, card)
    end
    Notify.pump(now, L)
end


Notify.filters = {
    { id = "all" },
    { id = "task", cats = { task = true, danger = true } },
    { id = "talk", cats = { talk = true, crew = true } },
    { id = "system", cats = { system = true, car = true, base = true } },
    { id = "rep", cats = { rep = true, rank = true } },
}

function Notify.filterLabel(id)
    local Text = ProjectALife.Text
    if id == "task" then return Text.ui("Tasks") end
    if id == "talk" then return Text.ui("Talk") end
    if id == "system" then return Text.ui("System") end
    if id == "rep" then return Text.ui("Reputation") end
    return Text.ui("All")
end

function Notify.logRows(filter)
    local list, source = {}, Notify.history
    local spec = nil
    for _, entry in ipairs(Notify.filters) do if entry.id == filter then spec = entry end end
    for index = #source, 1, -1 do
        local row = source[index]
        if spec == nil or spec.cats == nil or spec.cats[row.cat] == true then list[#list + 1] = row end
    end
    return list
end

function Notify.clear()
    Notify.history = {}
end

function Notify.drawChips(win, x, y, a)
    local Kit, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Chrome
    local T = Kit.T
    local K = T.skin("toast")
    local u = Kit.fontH(UIFont.Small)
    local h = u + Ch.px(10)
    win.hit.logChips = {}
    local cx = x
    for _, entry in ipairs(Notify.filters) do
        local label = Notify.filterLabel(entry.id)
        local on = (win.logFilter or "all") == entry.id
        local w = Ch.boldWidth(UIFont.Small, ProjectALife.UI2Theme.caseText(label), 0) + Ch.px(20)
        if on then
            Kit.rect(win, cx, y, w, h, K.tabOn, 0.18 * a)
            Kit.frame(win, cx, y, w, h, K.tabOn, 0.9 * a)
        else
            Kit.frame(win, cx, y, w, h, K.tabOff, 0.9 * a)
        end
        Ch.boldText(win, ProjectALife.UI2Theme.caseText(label), cx + Ch.px(10), y + math.floor((h - u) / 2), on and K.tabOn or K.tabText, a, UIFont.Small)
        win.hit.logChips[#win.hit.logChips + 1] = { x = cx, y = y, w = w, h = h, id = entry.id }
        cx = cx + w + Ch.px(6)
    end
    return h
end

function Notify.drawTab(win, x, y, w, h, a)
    local Kit, Ch = ProjectALife.UI2Kit, ProjectALife.UI2Chrome
    local T = Kit.T
    local K = T.skin("toast")
    local u, med = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium)
    win.hit = win.hit or {}
    local chipH = Notify.drawChips(win, x, y, a)
    local clearLabel = ProjectALife.Text.ui("Clear")
    local clearW = Ch.buttonWidth(clearLabel, UIFont.Small, Ch.px(30))
    local hot = win:getMouseX() >= x + w - clearW and win:getMouseX() <= x + w and win:getMouseY() >= y and win:getMouseY() <= y + chipH
    Ch.button(win, x + w - clearW, y, clearW, chipH, clearLabel, "ghost", hot, a, UIFont.Small)
    win.hit.logClear = { x = x + w - clearW, y = y, w = clearW, h = chipH }
    y = y + chipH + Ch.px(10)
    h = h - chipH - Ch.px(10)
    local rows = Notify.logRows(win.logFilter)
    local gap = Ch.px(4)
    local step = Notify.snapUp(med + u + Ch.px(16)) + gap
    local foot = u + Ch.px(10)
    local head = u + Ch.px(10)
    local fits = math.max(1, math.floor((h - foot - head) / step))
    win.logFirst = math.max(1, math.min(win.logFirst or 1, math.max(1, #rows - fits + 1)))
    if #rows == 0 then
        Kit.text(win, ProjectALife.Text.ui("Nothing has happened yet."), x + 4, y + 8, K.empty, a)
        return
    end
    local rw = w - Ch.px(14)
    local rowH = step - gap
    local clockW = Kit.measure(UIFont.Small, "00:00")
    y = y + Ch.section(win, x, y, rw, ProjectALife.Text.ui("TODAY"), a, UIFont.Small) + Ch.px(4)
    local ry = y
    for index = win.logFirst, math.min(#rows, win.logFirst + fits - 1) do
        local row = rows[index]
        local quiet = row.cat == "system"
        local c = quiet and K.quiet or Notify.color(row.tone)
        local textC = quiet and K.quietText or K.text
        Kit.rect(win, x, ry, rw, rowH, c, (quiet and 0.03 or 0.06) * a)
        Kit.rect(win, x, ry, 2, rowH, c, (quiet and 0.45 or 0.8) * a)
        Kit.text(win, row.clock or "--:--", x + Ch.px(14), ry + Ch.px(8), K.clock, a)
        local tx = x + Ch.px(14) + clockW + Ch.px(18)
        local right = x + rw - Ch.px(12)
        if row.count > 1 then
            local label = "x" .. tostring(row.count)
            Ch.boldText(win, label, right - Ch.boldWidth(UIFont.Small, label), ry + Ch.px(8), c, a, UIFont.Small)
            right = right - Ch.boldWidth(UIFont.Small, label) - Ch.px(10)
        end
        Kit.text(win, Kit.fit(UIFont.Medium, row.title, right - tx), tx, ry + Ch.px(5), textC, a, UIFont.Medium)
        local tag = Notify.tag(row)
        Ch.boldText(win, tag, tx, ry + Ch.px(7) + med, c, a, UIFont.Small)
        if row.detail ~= "" then
            local dx = tx + Ch.boldWidth(UIFont.Small, tag) + Ch.px(14)
            Kit.text(win, Kit.fit(UIFont.Small, row.detail, right - dx), dx, ry + Ch.px(7) + med, K.detail, a)
        end
        ry = ry + step
    end
    Ch.scroll(win, x + w - 3, y, ry - y - gap, #rows, win.logFirst, fits, a)
    local more = ProjectALife.Text.ui("{n} entries", { n = #rows })
    Ch.divider(win, x, y + h - foot - head, w, a)
    Kit.textRight(win, more, x + w, y + h - head - u - 2, K.clock, a)
end

function Notify.tabClick(win, x, y)
    local function inside(r) return r ~= nil and x >= r.x and y >= r.y and x <= r.x + r.w and y <= r.y + r.h end
    for _, chip in ipairs(win.hit.logChips or {}) do
        if inside(chip) then win.logFilter, win.logFirst = chip.id, 1; return true end
    end
    if inside(win.hit.logClear) then Notify.clear(); win.logFirst = 1; return true end
    return false
end

function Notify.tabWheel(win, delta)
    win.logFirst = math.max(1, (win.logFirst or 1) + (delta > 0 and 1 or -1))
    return true
end

function Notify.onStart()
    Notify.reset()
    Notify.history = {}
    Notify.onceMem = nil
end

ProjectALife.UI2Hud.register("notify", 55, Notify.paint)

if type(Events) == "table" then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(ProjectALife.TalkUi.guarded(Notify.onStart)) end
    if Events.OnPlayerDeath ~= nil then Events.OnPlayerDeath.Add(ProjectALife.DeathGuard.wrap(Notify.reset)) end
end

return Notify
