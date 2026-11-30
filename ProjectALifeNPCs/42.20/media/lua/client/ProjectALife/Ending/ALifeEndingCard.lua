require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Ending/ALifeEndingVerdict"
require "ProjectALife/Ending/ALifeEndingStory"
require "ProjectALife/Ending/ALifeEndingPolish"
require "ProjectALife/Audio/ALifeAudioWire"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingCard ~= nil then return ProjectALife.EndingCard end

local Card = { textures = {}, metrics = { prepared = 0, painted = 0, missing = 0 } }
ProjectALife.EndingCard = Card

function Card.px(value)
    local ui = ProjectALife.TalkUi
    if ui ~= nil and type(ui.px) == "function" then return ui.px(value) end
    return value
end

function Card.clamp(value)
    if value < 0 then return 0 end
    if value > 1 then return 1 end
    return value
end

function Card.tone(names)
    local theme = ProjectALife.UI2Theme
    local r, g, b, count = 0, 0, 0, 0
    for _, name in ipairs(names) do
        local color = theme ~= nil and theme.c ~= nil and theme.skin("ending")[name] or nil
        if color ~= nil then
            r, g, b, count = r + color.r, g + color.g, b + color.b, count + 1
        end
    end
    if count == 0 then return ProjectALife.UI2Theme.copyOf("text") end
    return { r = r / count, g = g / count, b = b / count }
end

function Card.texture(path)
    local cached = Card.textures[path]
    if cached == nil then
        local found
        if type(getTexture) == "function" then found = getTexture(path) end
        cached = found or false
        Card.textures[path] = cached
        if not found then Card.metrics.missing = Card.metrics.missing + 1 end
    end
    if cached == false then return nil end
    return cached
end

function Card.rep(stats)
    if type(stats) == "table" and type(stats.reputation) == "string" and stats.reputation ~= "" then return stats.reputation end
    local levels = ProjectALife.RepLevels
    if levels ~= nil and type(levels.neutralId) == "function" and type(levels.name) == "function" then return levels.name(levels.neutralId()) end
    return ProjectALife.Text.ui("Neutral")
end

function Card.prepare(ending, stats)
    local Verdict = ProjectALife.EndingVerdict
    if not Verdict.on("ending4_card") or type(ending) ~= "table" then return nil end
    local def = Verdict.ending(ending.id)
    if def == nil then return nil end
    local Text = ProjectALife.Text
    local ending4 = type(ending.vars) == "table" and ending.vars or {}
    local vars = { zombies = Card.fact(ending4.zombies), humans = Card.fact(ending4.humans), days = Card.fact(ending4.days), rep = Card.rep(stats) }
    local story = ProjectALife.EndingStory.get(ending)
    if story == nil then return nil end
    local echo = ending.echo ~= nil and Verdict.echo[ending.echo] or nil
    local fallback = Verdict.imageDir .. tostring(ending.id) .. ".png"
    if ending.id == "monster" and ending.variant ~= "execution" then fallback = story.scenes[1].image end
    local card = { id = ending.id, index = ending.index, variant = story.variant, title = Text.ui(story.title),
        tone = Card.tone(def.tone), scenes = {}, statsLine = Text.ui("{zombies} zombies, {humans} people, {rep}", vars),
        recap = Card.recap(ending), echo = echo ~= nil and Text.ui(echo) or nil }
    if ending4.zombieLowerBound == true then card.statsLine = Text.ui("at least {zombies} zombies, {humans} people, {rep}", vars) end
    local polish = ProjectALife.EndingPolish
    if polish ~= nil then card.recap = polish.recap(card.recap) end
    local tight = polish ~= nil and polish.storyLines(story.variant) or nil
    for index, scene in ipairs(story.scenes) do
        local lines = {}
        for _, template in ipairs(scene.lines) do lines[#lines + 1] = Text.ui(template, vars) end
        if tight ~= nil and tight[index] ~= nil then lines = { Text.ui(tight[index], vars) } end
        if polish == nil or polish.statsOnScene(index, #story.scenes) then lines[#lines + 1] = card.statsLine end
        local texture = Card.texture(scene.image) or Card.texture(fallback)
        card.scenes[index] = { image = scene.image, texture = texture, lines = lines }
    end
    Card.selectScene(card, 1)
    card.durationMs = #card.scenes * ProjectALife.EndingStory.sceneMs
    Card.metrics.prepared = Card.metrics.prepared + 1
    return card
end

function Card.fact(value)
    local number = tonumber(value)
    if number == nil or number ~= number or number < 0 or number >= 1000000000000000 then return ProjectALife.Text.ui("unknown") end
    return tostring(math.floor(number))
end

function Card.recap(ending)
    local facts = type(ending.vars) == "table" and ending.vars or {}
    local Text, vars = ProjectALife.Text, {}
    for _, key in ipairs({ "days", "helpRecipients", "helpDays", "civilian", "surrendered", "allied", "hostile", "unknown", "animals" }) do
        vars[key] = Card.fact(facts[key])
    end
    vars.helped, vars.helpdays = vars.helpRecipients, vars.helpDays
    local lines = {
        Text.ui("Days: {days} | Helped: {helped} | Help days: {helpdays}", vars),
        Text.ui("Recorded kills: civilians {civilian}, surrendered {surrendered}, allies {allied}, hostile {hostile}, unclassified {unknown}.", vars),
    }
    if ending.coverage == "partial" then lines[#lines + 1] = Text.ui("Partial history: recorded counts only.")
    elseif ending.coverage ~= "complete" then lines[#lines + 1] = Text.ui("History coverage: unknown.") end
    if facts.animals ~= nil and vars.animals ~= Text.ui("unknown") then lines[#lines + 1] = Text.ui("Animals killed: {animals}.", vars) end
    if ending.id == "leader" and ((tonumber(facts.zombies) or 0) > 0 or (tonumber(facts.hostile) or 0) > 0) then
        lines[#lines + 1] = Text.ui("Your record also includes combat.")
    elseif (ending.id == "soldier" or ending.id == "monster") and (tonumber(facts.helpRecipients) or 0) > 0 then
        lines[#lines + 1] = Text.ui("You also helped people along the way.")
    elseif ending.id == "ghost" and ending.variant ~= "low_profile" then
        if (tonumber(facts.unknown) or 0) > 0 then lines[#lines + 1] = Text.ui("Some deaths remain unclassified.")
        else lines[#lines + 1] = Text.ui("Your record does not point to one clear role.") end
    end
    return lines
end

function Card.animated()
    local kit = ProjectALife.UI2Kit
    if kit ~= nil and type(kit.animated) == "function" then return kit.animated() == true end
    return true
end

function Card.frame(card, at, final)
    local story = ProjectALife.EndingStory
    if final or not Card.animated() then return #card.scenes, nil, 1, story.sceneMs end
    at = math.max(0, tonumber(at) or 0)
    local index = math.min(#card.scenes, math.floor(at / story.sceneMs) + 1)
    local elapsed = at - (index - 1) * story.sceneMs
    local mix = Card.clamp(elapsed / story.fadeMs)
    if index > 1 and mix < 1 then return index, index - 1, mix, elapsed end
    return index, nil, 1, elapsed
end

function Card.selectScene(card, index)
    if card.sceneIndex == index then return end
    local scene = card.scenes[index]
    card.sceneIndex, card.image, card.texture = index, scene.image, scene.texture
    card.lines = scene.lines
    card.fallback, card.layout, card.wire = scene.texture == nil, nil, nil
end

function Card.fontH(font)
    if type(getTextManager) == "function" then
        local manager = getTextManager()
        if manager ~= nil and type(manager.getFontHeight) == "function" then return manager:getFontHeight(font) end
    end
    return 18
end

function Card.width(font, text)
    if type(getTextManager) == "function" then
        local manager = getTextManager()
        if manager ~= nil and type(manager.MeasureStringX) == "function" then return manager:MeasureStringX(font, text) end
    end
    return #text * 8
end

function Card.wrap(text, font, maxWidth)
    local out, current = {}, ""
    for word in string.gmatch(text, "%S+") do
        local attempt = current == "" and word or (current .. " " .. word)
        if current ~= "" and Card.width(font, attempt) > maxWidth then
            out[#out + 1] = current
            current = word
        else
            current = attempt
        end
    end
    if current ~= "" then out[#out + 1] = current end
    if #out == 0 then out[1] = "" end
    return out
end

function Card.layout(w, h, card, final)
    local cached = card.layout
    if cached ~= nil and cached.w == w and cached.h == h and cached.final == final then return cached end
    local px, numbers = Card.px, ProjectALife.EndingVerdict.numbers
    local ph = math.floor(h * numbers.posterHeightShare)
    local pw = math.floor(ph * 2 / 3)
    local maxPw = math.floor(w * numbers.posterShare)
    if pw > maxPw then
        pw = maxPw
        ph = math.floor(pw * 1.5)
    end
    local gap = px(36)
    local textW = math.max(px(220), math.min(px(560), w - pw - gap - px(64)))
    local x0 = math.floor((w - (pw + gap + textW)) / 2)
    local y0 = math.floor((h - ph) / 2)
    local layout = { w = w, h = h, final = final, poster = { x = x0, y = y0, w = pw, h = ph }, tx = x0 + pw + gap, tw = textW, rows = {}, buttons = {} }
    local large, medium, small = UIFont.Large, UIFont.Medium, UIFont.Small
    local function add(kind, text, font, space)
        local wrapped = Card.wrap(text, font, textW)
        local height = Card.fontH(font) * #wrapped
        layout.rows[#layout.rows + 1] = { kind = kind, lines = wrapped, font = font, h = height, space = space }
    end
    if not card.fallback then add("title", card.title, large, px(14)) end
    for _, line in ipairs(card.lines) do add("line", line, medium, px(10)) end
    if final then
        for _, line in ipairs(card.recap) do add("recap", line, small, px(4)) end
    end
    if card.echo ~= nil then add("echo", card.echo, small, px(10)) end
    local total = 0
    for _, row in ipairs(layout.rows) do total = total + row.h + row.space end
    local bh = px(38)
    local buttonsH = bh * 2 + px(12)
    if total + buttonsH + px(32) > h then
        total = 0
        for _, row in ipairs(layout.rows) do
            row.space = math.min(row.space, px(3))
            total = total + row.h + row.space
        end
    end
    local top = math.max(px(8), math.min(y0 + math.max(0, math.floor((ph - total - buttonsH - px(20)) / 2)), h - total - buttonsH - px(24)))
    local y = top
    for _, row in ipairs(layout.rows) do
        row.y = y
        y = y + row.h + row.space
    end
    layout.accentY = layout.rows[1] ~= nil and layout.rows[1].y + layout.rows[1].h + px(4) or top
    layout.buttonY = y + px(16)
    layout.fallbackLines = Card.wrap(card.title, large, pw - px(32))
    card.layout = layout
    return layout
end

function Card.buttons(w, h, show)
    Card.selectScene(show.card, #show.card.scenes)
    local layout = Card.layout(w, h, show.card, true)
    if layout.list ~= nil then return layout.list end
    local px = Card.px
    local bw, bh = math.min(layout.tw, px(260)), px(38)
    local first = show.preview == true and "keep" or "menu"
    local list = { { id = first, x = layout.tx, y = layout.buttonY, w = bw, h = bh } }
    if show.keep and show.preview ~= true then list[2] = { id = "keep", x = layout.tx, y = layout.buttonY + bh + px(12), w = bw, h = bh } end
    layout.list = list
    return list
end

function Card.typing()
    local wire = ProjectALife.AudioWire
    if wire == nil or not wire.on("audiowire_typewriter") then return false end
    local kit = ProjectALife.UI2Kit
    if kit ~= nil and type(kit.animated) == "function" then return kit.animated() == true end
    return true
end

function Card.typedLines(lines, shown)
    local kit = ProjectALife.UI2Kit
    local out, left = {}, shown
    for index, line in ipairs(lines) do
        local take = math.min(#line, left)
        if kit ~= nil and type(kit.cut) == "function" then out[index] = kit.cut(line, take) else out[index] = string.sub(line, 1, take) end
        left = left - take
    end
    return out
end

function Card.rowChars(lines)
    local total = 0
    for _, line in ipairs(lines) do total = total + #line end
    return total
end

function Card.wireNote(card, lineIndex, complete)
    local client = ProjectALife.AudioWireClient
    if client == nil then return end
    local state = card.wire
    if state == nil then
        state = { done = {} }
        card.wire = state
    end
    if not state.began then
        state.began = true
        state.burst = client.typeBegin()
    end
    if complete and not state.done[lineIndex] then
        state.done[lineIndex] = true
        if lineIndex >= #card.lines then
            client.typeEnd(state.burst)
        else
            client.typeLine()
        end
    end
end

function Card.drawPoster(el, layout, scene, alpha, card)
    local p, tone = layout.poster, card.tone
    if scene.texture ~= nil then
        el:drawTextureScaled(scene.texture, p.x, p.y, p.w, p.h, alpha, 1, 1, 1)
        return
    end
    el:drawRect(p.x, p.y, p.w, p.h, alpha * 0.94, tone.r * 0.1, tone.g * 0.1, tone.b * 0.1)
    local lines = layout.fallbackLines
    local rowH = Card.fontH(UIFont.Large)
    local y = p.y + math.floor((p.h - rowH * #lines) / 2)
    for _, line in ipairs(lines) do
        el:drawTextCentre(line, p.x + p.w / 2, y, tone.r, tone.g, tone.b, alpha, UIFont.Large)
        y = y + rowH
    end
end

function Card.paint(el, w, h, show, final, into)
    local card = show.card
    local index, previous, mix, elapsed = Card.frame(card, into, final)
    Card.selectScene(card, index)
    local layout = Card.layout(w, h, card, final)
    local numbers = ProjectALife.EndingVerdict.numbers
    local theme = ProjectALife.UI2Theme
    local Text = ProjectALife.Text
    local tone, dim, text = card.tone, theme.skin("ending").dim, theme.skin("ending").text
    local at = elapsed
    local static = final or not Card.animated()
    if static then at = 1000000000 end
    local p = layout.poster
    local posterA = Card.clamp(at / numbers.cardInMs)
    if index > 1 then posterA = 1 end
    if previous ~= nil then
        local before = card.scenes[previous]
        Card.drawPoster(el, layout, before, posterA, card)
    end
    Card.drawPoster(el, layout, card.scenes[index], posterA * mix, card)
    el:drawRectBorder(p.x, p.y, p.w, p.h, posterA, tone.r, tone.g, tone.b)
    local lineIndex = 0
    local typing = Card.typing()
    for _, row in ipairs(layout.rows) do
        local from, color
        if row.kind == "title" then
            from, color = numbers.titleDelayMs, tone
        elseif row.kind == "line" then
            lineIndex = lineIndex + 1
            from, color = numbers.cardInMs + (lineIndex - 1) * numbers.lineMs, text
        else
            from, color = numbers.cardInMs + lineIndex * numbers.lineMs, dim
        end
        local a = Card.clamp((at - from) / 700)
        local shownLines = row.lines
        if row.kind == "line" and not static and typing and at >= from then
            local cps = ProjectALife.AudioWire.n.typewriter.cps
            local shown = math.floor((at - from) * cps / 1000)
            shownLines = Card.typedLines(row.lines, shown)
            a = 1
            Card.wireNote(card, lineIndex, shown >= Card.rowChars(row.lines))
        end
        if a > 0 then
            local y = row.y
            for _, line in ipairs(shownLines) do
                el:drawText(line, layout.tx, y, color.r, color.g, color.b, a, row.font)
                y = y + Card.fontH(row.font)
            end
        end
        if row.kind == "title" and a > 0 then el:drawRect(layout.tx, layout.accentY, Card.px(80), 2, a, tone.r, tone.g, tone.b) end
    end
    if card.fallback and layout.rows[1] ~= nil then
        local a = Card.clamp((at - numbers.titleDelayMs) / 700)
        el:drawRect(layout.tx, layout.rows[1].y - Card.px(8), Card.px(80), 2, a, tone.r, tone.g, tone.b)
    end
    if final then
        local a = Card.clamp(into / 900)
        local mx, my = el:getMouseX(), el:getMouseY()
        for _, button in ipairs(Card.buttons(w, h, show)) do
            local hot = mx >= button.x and mx <= button.x + button.w and my >= button.y and my <= button.y + button.h
            local primary = button.id == "menu" or show.preview == true
            local c = primary and tone or dim
            el:drawRect(button.x, button.y, button.w, button.h, (hot and 0.28 or 0.12) * a, c.r, c.g, c.b)
            el:drawRectBorder(button.x, button.y, button.w, button.h, a, c.r, c.g, c.b)
            local label = button.id == "menu" and Text.ui("Main menu") or Text.ui("Keep playing")
            el:drawTextCentre(string.upper(label), button.x + button.w / 2, button.y + Card.px(9), text.r, text.g, text.b, a, UIFont.Small)
        end
    end
    Card.metrics.painted = Card.metrics.painted + 1
end

return Card
