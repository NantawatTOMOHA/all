require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeNotice"
require "ProjectALife/World/ALifeRaidText"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Chrome"
require "ProjectALife/UI2/ALifeUI2Prefs"
require "ProjectALife/UI2/ALifeUI2Notify"

ProjectALife = ProjectALife or {}

local Card = {
    state = nil,
    counter = 0,
    installed = false,
    adapters = {},
    settings = {
        key = "raid:live",
        typeCps = 70,
        detailCps = 130,
        mergeMs = 1500,
        bar = 3,
        strip = 4,
        stripGap = 3,
        inset = 12,
        track = 1,
    },
    tokens = { info = "optSelect", warn = "optImportant", bad = "optRisky", pos = "optSelect", good = "optSelect" },
    metrics = { phases = 0, posted = 0, ignored = 0, merged = 0, fallback = 0, cancelled = 0, resets = 0 },
}
ProjectALife.RaidCard = Card

function Card.enabled(name)
    local x = ProjectALife.Experiments
    return x ~= nil and type(x.enabled) == "function" and x.enabled(name or "raidtext_cards") == true
end

function Card.now()
    return ProjectALife.UI2Kit.now()
end

function Card.install()
    if Card.installed then return true end
    local Notify = ProjectALife.UI2Notify
    if Notify == nil or type(Notify.cats) ~= "table" then return false end
    Notify.cats.raid = { prio = 3, gap = 0, tone = "warn", icon = "alert", ttl = 9000 }
    for _, entry in ipairs(Notify.filters or {}) do
        if entry.id == "task" and type(entry.cats) == "table" then entry.cats.raid = true end
    end
    Card.installed = true
    return true
end

function Card.uninstall()
    local Notify = ProjectALife.UI2Notify
    if Notify ~= nil and type(Notify.cats) == "table" then Notify.cats.raid = nil end
    for _, entry in ipairs(Notify ~= nil and Notify.filters or {}) do
        if entry.id == "task" and type(entry.cats) == "table" then entry.cats.raid = nil end
    end
    Card.installed = false
end

function Card.color(tone)
    local T = ProjectALife.UI2Kit.T
    local K = T.skin("raid")
    local token = Card.tokens[tone] or "optSelect"
    return T.skin("raid")[token] or K.accent
end

function Card.playerPoint()
    if type(Card.adapters.point) == "function" then return Card.adapters.point() end
    if type(getSpecificPlayer) ~= "function" then return nil end
    local subject = getSpecificPlayer(0)
    if subject == nil or type(subject.getX) ~= "function" or type(subject.getY) ~= "function" then return nil end
    return tonumber(subject:getX()), tonumber(subject:getY())
end

function Card.facts(p)
    local facts = { leadHours = p.leadHours, faction = p.met == true and p.faction or nil, count = p.count }
    local px, py = Card.playerPoint()
    local x, y = tonumber(p.x), tonumber(p.y)
    local needsPoint = p.phase ~= "warning" and p.phase ~= "near" and p.phase ~= "aftermath"
    if needsPoint and px ~= nil and py ~= nil and x ~= nil and y ~= nil then
        facts.dx, facts.dy = x - px, y - py
    end
    return facts
end

function Card.compose(p)
    local R = ProjectALife.RaidText
    local phase = p.phase
    local plain = not Card.enabled("raidtext_lines")
    Card.counter = Card.counter + 1
    local seed = (tonumber(p.seed) or 0) + Card.counter
    local headline = R.line(phase, p.voice, p.delivery, seed, plain)
    local parts = {}
    if not plain then parts = R.parts(phase, Card.facts(p)) end
    local wave = nil
    if phase == "arrived" or phase == "assault" then wave = R.waveLabel(p.wave, p.waves) end
    return {
        phase = phase,
        rank = R.rank[phase],
        tag = R.tag(phase),
        headline = headline,
        parts = parts,
        wave = wave,
        tone = R.tones[phase],
        ttl = R.ttl[phase],
        prio = R.prio[phase],
        typeAt = Card.now(),
    }
end

function Card.spec(view)
    local R = ProjectALife.RaidText
    return {
        cat = "raid", title = view.headline, text = R.join(view.parts), tone = view.tone, key = Card.settings.key,
        label = view.tag, live = true, prio = view.prio, ttl = view.ttl, icon = "alert", raid = view,
    }
end

function Card.fallback(view)
    if view.rank > 2 then return false end
    local subject = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if subject == nil or type(subject.Say) ~= "function" then return false end
    Card.metrics.fallback = Card.metrics.fallback + 1
    pcall(subject.Say, subject, view.headline)
    return true
end

function Card.accept(p, state, rank)
    if state.resolved == true then return false end
    if rank < state.rank and state.phase ~= "retreat" then return false end
    return true
end

function Card.onPhase(p)
    if not Card.enabled("raidtext_cards") then return false end
    if type(p) ~= "table" then return false end
    local phase = tostring(p.phase or "")
    if phase == "cancel" then return Card.cancel(p.raidId) end
    if Card.enabled("raid_ui_off") then return false end
    local R = ProjectALife.RaidText
    local rank = R.rank[phase]
    if rank == nil or p.raidId == nil then
        Card.metrics.ignored = Card.metrics.ignored + 1
        return false
    end
    Card.install()
    local id = tostring(p.raidId)
    local state = Card.state
    if state == nil or state.raidId ~= id then
        state = { raidId = id, rank = 0 }
        Card.state = state
    end
    local now = Card.now()
    if not Card.accept(p, state, rank) then
        Card.metrics.ignored = Card.metrics.ignored + 1
        return false
    end
    if state.phase == phase and state.wave == p.wave and state.at ~= nil and now - state.at < Card.settings.mergeMs then
        Card.metrics.merged = Card.metrics.merged + 1
        return false
    end
    p.phase = phase
    local view = Card.compose(p)
    Card.metrics.phases = Card.metrics.phases + 1
    state.rank = math.max(state.rank, rank)
    if phase == "retreat" then state.rank = rank end
    state.phase, state.wave, state.at = phase, p.wave, now
    state.resolved = phase == "aftermath"
    if ProjectALife.Notice ~= nil and ProjectALife.Notice.post(Card.spec(view)) then
        Card.metrics.posted = Card.metrics.posted + 1
        return true
    end
    return Card.fallback(view)
end

function Card.cancel(raidId)
    local state = Card.state
    if state == nil then return false end
    if raidId ~= nil and tostring(raidId) ~= state.raidId then return false end
    Card.state = nil
    Card.metrics.cancelled = Card.metrics.cancelled + 1
    if ProjectALife.Notice ~= nil then ProjectALife.Notice.drop(Card.settings.key) end
    return true
end

function Card.reset()
    Card.state = nil
    Card.counter = 0
    Card.metrics.resets = Card.metrics.resets + 1
    if ProjectALife.RaidText ~= nil then ProjectALife.RaidText.last = {} end
    if ProjectALife.Notice ~= nil then ProjectALife.Notice.drop(Card.settings.key) end
end

function Card.animated()
    local prefs = ProjectALife.UI2Prefs
    return ProjectALife.UI2Kit.animated() == true and not (prefs ~= nil and prefs.calm())
end

function Card.typedText(text, startMs, cps)
    local Kit = ProjectALife.UI2Kit
    if not Card.animated() then return text, true end
    local count, done = Kit.typed(text, startMs, cps)
    return Kit.cut(text, count), done
end

function Card.detailFor(card, L)
    local raid = card.raid
    local parts = raid.parts
    if #parts == 0 then return "" end
    local Kit = ProjectALife.UI2Kit
    local scale = ProjectALife.TalkUi.textScale()
    if raid.fitW == L.w and raid.fitScale == scale and raid.fitParts == #parts then return raid.fitText end
    local R = ProjectALife.RaidText
    local room = L.w - Card.settings.bar - Card.settings.inset * 2
    local text = R.join(parts, #parts)
    local count = #parts
    while count > 1 and Kit.measure(UIFont.Small, text) > room do
        count = count - 1
        text = R.join(parts, count)
    end
    text = Kit.fit(UIFont.Small, text, room)
    raid.fitW, raid.fitScale, raid.fitParts, raid.fitText = L.w, scale, #parts, text
    return text
end

function Card.height(card, L)
    local Kit = ProjectALife.UI2Kit
    local small, med = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium)
    local h = L.pad + small + 3 + med + 6 + Card.settings.strip + L.pad
    if Card.detailFor(card, L) ~= "" then h = h + 2 + small end
    return ProjectALife.UI2Notify.snapUp(h)
end

function Card.paintStrip(layer, x, y, w, raid, c, a)
    local Kit = ProjectALife.UI2Kit
    local T = Kit.T
    local K = T.skin("raid")
    local gap, h = Card.settings.stripGap, Card.settings.strip
    local seg = math.floor((w - gap * 3) / 4)
    local pulse = Card.animated() and Kit.pulse(1400) or 0.75
    for index = 1, 4 do
        local sx = x + (index - 1) * (seg + gap)
        local sw = index == 4 and (x + w - sx) or seg
        if index < raid.rank then
            Kit.rect(layer, sx, y, sw, h, c, 0.5 * a)
        elseif index == raid.rank then
            Kit.rect(layer, sx, y, sw, h, c, (0.7 + 0.3 * pulse) * a)
        else
            Kit.frame(layer, sx, y, sw, h, K.line, 0.9 * a)
        end
    end
end

function Card.paint(layer, L, card, y, a, slide, now)
    local Kit = ProjectALife.UI2Kit
    local Ch = ProjectALife.UI2Chrome
    local Notify = ProjectALife.UI2Notify
    local T = Kit.T
    local K = T.skin("raid")
    local raid = card.raid
    local c = Card.color(card.tone)
    local x = L.x + slide
    local w, h = L.w, Card.height(card, L)
    card.px, card.py, card.ph = x, y, h
    local lit = card.bump ~= nil and now - card.bump < 300 and (1 - (now - card.bump) / 300) or 0
    Notify.backdrop(layer, x, y, w, h, a, 0.66 + lit * 0.1, false)
    Kit.rect(layer, x, y, Card.settings.bar, h, c, 0.95 * a)
    Kit.rect(layer, x + Card.settings.bar, y, w - Card.settings.bar, 1, c, (0.35 + lit * 0.4) * a)
    local tx = x + Card.settings.bar + Card.settings.inset
    local right = x + w - Card.settings.inset
    local small, med = Kit.fontH(UIFont.Small), Kit.fontH(UIFont.Medium)
    local rowY = y + L.pad
    local marker = math.max(4, math.floor(small / 3))
    Kit.rect(layer, tx, rowY + math.floor((small - marker) / 2), marker, marker, c, a)
    local tagX = tx + marker + 8
    Ch.boldText(layer, raid.tag, tagX, rowY, c, a, UIFont.Small, Card.settings.track)
    if raid.wave ~= nil then Kit.textRight(layer, raid.wave, right, rowY, K.dim, a, UIFont.Small) end
    rowY = rowY + small + 3
    local shown, done = Card.typedText(card.title, raid.typeAt, Card.settings.typeCps)
    Kit.shadow(layer, Kit.fit(UIFont.Medium, shown, right - tx), tx, rowY, K.text, a, UIFont.Medium)
    rowY = rowY + med
    local detail = Card.detailFor(card, L)
    if detail ~= "" then
        rowY = rowY + 2
        local lead = raid.typeAt + math.floor(#card.title * 1000 / Card.settings.typeCps)
        local text = detail
        if Card.animated() then
            if not done then text = "" else text = Card.typedText(detail, lead, Card.settings.detailCps) end
        end
        Kit.text(layer, text, tx, rowY, K.dim, a, UIFont.Small)
        rowY = rowY + small
    end
    Card.paintStrip(layer, tx, y + h - L.pad - Card.settings.strip, right - tx, raid, c, a)
end

return Card
