-- The faction window's Reputation section in the design's look (docs/ui-rework.md, milestone 2): "Search factions" and
-- its box at the left of the top row, how many factions stand where at its right ("Hostile 2 · Careful 3 · ..."), then
-- the table of the factions you know - the faction, its standing in its colour, a bar toward the next step (the points
-- and how many to go beside it) and the last thing that moved it - and at the foot the note on crews with Reset
-- standing... at its right. Admins keep the bar to set a standing or add and take points, above the foot. In multiplayer
-- the switch "Our people treat other players as hostile" (HostileFaction) sits just above the foot, with why it's greyed
-- out beside it when it is.
-- This file says what is shown (Rp.model, from the report) and where (Rp.layout: compact when the design's spacing would
-- leave the table too few rows, as at a doubled font on 1280 x 720), and draws it (Rp.draw for the panel, Rp.drawRow for a
-- row). FactionWindow.lua builds the controls and runs the commands.
-- On A-Life 1.4 with its per-person opinion on (the report's repPeople), each faction row has an arrow: a click on its name
-- opens it to the people of that faction you've dealt with (FactionPage P.metPeople, asked per open faction with the
-- repPeople command), each with what they think of you in its colour and the reason they remember, one line each. An
-- admin's right-click on one of them opens Rp.personMenuRows: set how they see you to one of A-Life's labels, or forget it.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/FactionCards"
require "ProjectALifeJimmy/Features/Residents/FactionNav"
require "ProjectALifeJimmy/Features/Residents/FactionPeople"
require "ProjectALifeJimmy/Features/Residents/FactionSchedule"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local UIFont = J.Chrome15.fonts   -- (A-Life 1.5: its text scale; the game's fonts on 1.4.6)
local F = J.FactionCards
local N = J.FactionNav
local P = J.FactionPeople
local S = J.FactionSchedule

local Rp = {}
J.FactionReputation = Rp

Rp.order = { "hostile", "careful", "neutral", "friendly", "allied" }   -- the counts line's order, worst first
Rp.labelKeys = { hostile = "IGUI_ALJ_Rep_Label_Hostile", careful = "IGUI_ALJ_Rep_Label_Careful", neutral = "IGUI_ALJ_Rep_Label_Neutral",
    friendly = "IGUI_ALJ_Rep_Label_Friendly", allied = "IGUI_ALJ_Rep_Label_Allied" }
Rp.unit = { name = 2, standing = 1, next = 2, last = 1.4 }   -- the table's columns, as the design's grid fractions
Rp.searchMaxW = 280   -- the search box at most (the design's)
Rp.minRows = 4        -- table rows shown at least at the design's spacing; fewer and it goes compact
Rp.minRowsCompact = 2 -- and at least this many when compact, or the layout has a problem
Rp.pointSteps = { -100, -50, -10, 10, 50, 100 }   -- the admin bar's point buttons
Rp.factionComboW = 330
-- The admin bar's levels: { label, key } (keys only: translated when shown).
Rp.levels = { { "allied", "IGUI_ALJ_Standing_Level_Allied" }, { "friendly", "IGUI_ALJ_Standing_Level_Friendly" }, { "neutral", "IGUI_ALJ_Standing_Level_Neutral" },
    { "careful", "IGUI_ALJ_Standing_Level_Wary" }, { "hostile", "IGUI_ALJ_Standing_Level_Hostile" } }

-- The design's colours are the window's (the menu's, People's, Schedule's): no palette of its own.
Rp.colors = { hostile = P.colors.red, careful = N.colors.warn, neutral = N.colors.text, friendly = P.colors.green, allied = S.colors.sleep,
    neutralBar = N.colors.muted, track = P.colors.rule, head = S.colors.head, edge = S.colors.edge, rule = P.colors.rule,
    selected = P.colors.selected, dim = P.colors.dim }

-- The people rows (A-Life 1.4): which factions are open (kept for the session, across windows) and the lists the server sent
-- for them ({ list, more, sig } by faction id).
Rp.expanded = {}
Rp.people = {}
Rp.arrowW = 16   -- the arrow's room before a faction's name, and the people's indent
-- A-Life's opinion labels, worst first (NpcOpinion.labels), as our keys for when its own text has no translation.
Rp.opinionKeys = { "IGUI_ALJ_Rep_Opinion_1", "IGUI_ALJ_Rep_Opinion_2", "IGUI_ALJ_Rep_Opinion_3", "IGUI_ALJ_Rep_Opinion_4",
    "IGUI_ALJ_Rep_Opinion_5", "IGUI_ALJ_Rep_Opinion_6", "IGUI_ALJ_Rep_Opinion_7" }
Rp.opinionLabels = { "hostile", "hostile", "careful", "neutral", "friendly", "allied", "allied" }   -- each one's standing colour

local function list(t) return type(t) == "table" and t or {} end
local function sep() return J.t("IGUI_ALJ_Home_Sep") end

-- ---------------------------------------------------------------- what is shown
-- A standing label as a word ("Hostile"), and its colour; the bar's colour (neutral's bar is grey, its word light).
function Rp.labelText(label)
    local key = Rp.labelKeys[label]
    return key ~= nil and J.t(key) or tostring(label or "?")
end
function Rp.color(label) return Rp.colors[label] or N.colors.muted end
function Rp.barColor(label) return label == "neutral" and Rp.colors.neutralBar or Rp.color(label) end

-- What last moved a standing (the report's `last`: { k = attack / kill / provoked / helped / rumor / other, soft = accident
-- / doubt, p = points }) as a short line; "-" with nothing.
function Rp.lastText(last)
    if type(last) ~= "table" then return J.t("IGUI_ALJ_Rep_LastNone") end
    local k = last.k
    local p = tonumber(last.p) or 0
    if k == "rumor" then return J.t(p < 0 and "IGUI_ALJ_Rep_Last_RumorBad" or "IGUI_ALJ_Rep_Last_RumorGood") end
    local known = { attack = "IGUI_ALJ_Rep_Last_Attack", kill = "IGUI_ALJ_Rep_Last_Kill", provoked = "IGUI_ALJ_Rep_Last_Provoked",
        helped = "IGUI_ALJ_Rep_Last_Helped" }
    local text = known[k] and J.t(known[k]) or J.t("IGUI_ALJ_Rep_Last_Other", string.format("%+d", math.floor(p)))
    if last.soft == "accident" then text = J.t("IGUI_ALJ_Rep_Last_Accident", text)
    elseif last.soft == "doubt" then text = J.t("IGUI_ALJ_Rep_Last_Doubt", text) end
    return text
end

-- Beside the bar: the points and how many to the next step ("-80 · 20 to go"), or that it is as high as it goes.
function Rp.nextText(s)
    local points = string.format("%+d", math.floor(tonumber(s.points) or 0))
    local toNext = tonumber(s.toNext)
    if toNext == nil then return J.t("IGUI_ALJ_Rep_Top", points) end
    return J.t("IGUI_ALJ_Rep_ToGo", points, math.ceil(toNext))
end

-- A faction of the report's standing as a row of the table: { id, name, label, word, color, frac, next, last, s, arrow
-- (it opens to its people: peopleOn), open }.
function Rp.row(s, peopleOn)
    return { id = s.id, name = tostring(s.name or s.id or "?"), label = s.label, word = Rp.labelText(s.label), color = Rp.color(s.label),
        barColor = Rp.barColor(s.label), frac = math.max(0, math.min(1, tonumber(s.progress) or 0)), next = Rp.nextText(s),
        last = Rp.lastText(s.last), s = s, arrow = peopleOn == true or nil, open = peopleOn == true and Rp.expanded[s.id] == true or nil }
end

-- ---------------------------------------------------------------- the people you've dealt with (A-Life 1.4)
-- Does the report open factions to their people (A-Life 1.4 with its per-person opinion on: the report's repPeople)?
function Rp.peopleOn(report)
    return type(report) == "table" and report.repPeople == true
end

-- A-Life's own text for one of its English strings, in the player's language where it has one (its Text.ui); nil without.
function Rp.alifeText(en)
    local text = ProjectALife and ProjectALife.Text
    if type(en) ~= "string" or en == "" or type(text) ~= "table" or type(text.ui) ~= "function" then return nil end
    local ok, out = pcall(text.ui, en)
    return ok and type(out) == "string" and out ~= "" and out or nil
end

-- What they think of you ("Likes you"): A-Life's label as it words it (translated where A-Life has the text), else ours
-- for its place in the list.
function Rp.opinionText(e)
    local own = Rp.alifeText(e.l)
    local key = Rp.opinionKeys[tonumber(e.t) or 0]
    if own ~= nil and own ~= e.l then return own end
    if key ~= nil then return J.t(key) end
    return own or "?"
end

-- Its colour: the standing colour of its place (hostile .. allied); with no place, from the value as A-Life bands it.
function Rp.opinionColor(e)
    local label = Rp.opinionLabels[tonumber(e.t) or 0]
    if label == nil then
        local v = tonumber(e.v) or 0
        label = (v < -40 and "hostile") or (v < -15 and "careful") or (v < 16 and "neutral") or (v < 41 and "friendly") or "allied"
    end
    return Rp.color(label)
end

-- Their name as this player may see it (the server sent it through J.shownName): a stranger is A-Life's "Stranger" with
-- their role ("Stranger (Medic)", as its talk menu says it).
function Rp.personName(e)
    if type(e.n) == "string" and e.n ~= "" then return e.n end
    local preset = Rp.alifeText(e.r) or e.r
    local names = ProjectALife and ProjectALife.Names
    local role
    if type(preset) == "string" and type(names) == "table" and type(names.role) == "function" then
        local ok, found = pcall(names.role, preset)
        if ok and type(found) == "string" and found ~= "" then role = found end
    end
    if e.s ~= true then return preset or "?" end
    local word = J.strangerText()
    return role ~= nil and J.t("IGUI_ALJ_Rep_StrangerRole", word, role) or word
end

-- One person as a row under their faction: { person, factionId, name, word, color, why }.
function Rp.personRow(e, factionId)
    local why = Rp.alifeText(e.w) or e.w
    return { person = true, factionId = factionId, uid = e.u, name = Rp.personName(e), word = Rp.opinionText(e), color = Rp.opinionColor(e),
        why = type(why) == "string" and why or "" }
end

-- One reputation (A-Life 1.4): what the standing is made of, from the report's parts ("From people +30 · Remembered +45 ·
-- Rumours +5"); nil when the report has no parts.
function Rp.partsText(s)
    if type(s) ~= "table" or s.people == nil then return nil end
    local function n(v) return string.format("%+d", math.floor(tonumber(v) or 0)) end
    return J.t("IGUI_ALJ_Rep_Parts", n(s.people), n(s.kept), n(s.rumor))
end

-- The rows under an open faction: what its standing is made of (one reputation), then its people, "+N more", or a line
-- while the list is on its way / when there is nobody.
function Rp.subRows(factionId, s)
    local parts = Rp.partsText(s)
    local head = parts ~= nil and { sub = true, parts = true, factionId = factionId, text = parts } or nil
    local got = Rp.people[factionId]
    if type(got) ~= "table" then
        local wait = { sub = true, factionId = factionId, text = J.t("IGUI_ALJ_Rep_PeopleLoading") }
        return head and { head, wait } or { wait }
    end
    local out = {}
    if head then out[1] = head end
    for _, e in ipairs(list(got.list)) do
        if type(e) == "table" then out[#out + 1] = Rp.personRow(e, factionId) end
    end
    if #out == (head and 1 or 0) then out[#out + 1] = { sub = true, factionId = factionId, text = J.t("IGUI_ALJ_Rep_PeopleNone") } end
    local more = tonumber(got.more) or 0
    if more > 0 then out[#out + 1] = { sub = true, factionId = factionId, text = J.t("IGUI_ALJ_Rep_PeopleMore", more) } end
    return out
end

-- An admin's menu for a person row (FactionWindow buildMenu rows): "Set how they see you" > A-Life's seven labels, worst
-- first (pick { rank }), and Forget (pick { forget }, asks first). nil for any other row or a non-admin.
function Rp.personMenuRows(row, report)
    if type(row) ~= "table" or row.person ~= true or row.uid == nil or not Rp.peopleOn(report) or report.admin ~= true then return nil end
    local labels = {}
    for i, key in ipairs(Rp.opinionKeys) do labels[i] = { label = J.t(key), pick = { rank = i } } end
    return { { label = J.t("IGUI_ALJ_Rep_PersonSet"), sub = labels },
        { label = J.t("IGUI_ALJ_Rep_PersonForget"), pick = { forget = true }, tip = J.t("IGUI_ALJ_Rep_PersonForgetTip") } }
end

-- Open or close a faction (kept for the session). Returns whether it is open now.
function Rp.toggle(factionId)
    if factionId == nil then return false end
    Rp.expanded[factionId] = not Rp.expanded[factionId] or nil
    return Rp.expanded[factionId] == true
end

-- What the repPeople command asks for: the open factions the report lists (only = one faction), with the sig of the list
-- held for each, so the server sends only what changed. nil when there is nothing to ask.
function Rp.peopleAsk(report, only)
    if not Rp.peopleOn(report) then return nil end
    local ids, sigs = {}, {}
    for _, s in ipairs(list(report.standing)) do
        if type(s) == "table" and Rp.expanded[s.id] == true and (only == nil or only == s.id) then
            ids[#ids + 1] = s.id
            local got = Rp.people[s.id]
            if type(got) == "table" and got.sig ~= nil then sigs[s.id] = got.sig end
        end
    end
    if #ids == 0 then return nil end
    return { ids = ids, sigs = sigs }
end

-- The server's answer: the lists it sent, a "same" keeping the one held. Returns how many changed.
function Rp.takePeople(reply)
    local changed = 0
    for id, entry in pairs(type(reply) == "table" and type(reply.factions) == "table" and reply.factions or {}) do
        if type(entry) == "table" and entry.same ~= true then
            Rp.people[id] = { list = list(entry.list), more = tonumber(entry.more) or 0, sig = entry.sig }
            changed = changed + 1
        end
    end
    return changed
end

-- Does the row match the search (every word somewhere in the faction's name, its standing or its last line)?
function Rp.matches(row, query)
    local words = P.words(query)
    if #words == 0 then return true end
    local hay = string.lower(row.name .. " " .. row.word .. " " .. row.last)
    for _, word in ipairs(words) do
        if string.find(hay, word, 1, true) == nil then return false end
    end
    return true
end

-- How many stand where, worst first, the labels with none left out ("Hostile 2 · Careful 3"); "" with nobody known.
function Rp.counts(standing)
    local n = {}
    for _, s in ipairs(list(standing)) do
        if type(s) == "table" and s.label ~= nil then n[s.label] = (n[s.label] or 0) + 1 end
    end
    local parts = {}
    for _, label in ipairs(Rp.order) do
        if (n[label] or 0) > 0 then parts[#parts + 1] = J.t("IGUI_ALJ_Rep_Count", Rp.labelText(label), n[label]) end
    end
    return table.concat(parts, sep())
end

-- A-Life's personal reputation (the report's `personal`: { level, score }) as the counts line's lead ("Known as:
-- Helper (+75)"), named by A-Life's own level list in the player's language; nil without it (none yet).
function Rp.personalText(personal)
    if type(personal) ~= "table" or type(personal.level) ~= "string" then return nil end
    local levels = ProjectALife and ProjectALife.RepLevels
    local name
    if type(levels) == "table" and type(levels.name) == "function" then
        local ok, found = pcall(levels.name, personal.level)
        if ok and type(found) == "string" and found ~= "" then name = found end
    end
    if name == nil then return nil end
    local score = tonumber(personal.score)
    if score == nil then return J.t("IGUI_ALJ_Rep_Personal", name) end
    return J.t("IGUI_ALJ_Rep_PersonalScore", name, string.format("%+d", math.floor(score)))
end

-- The counts line, after the personal reputation when there is one.
function Rp.countsLine(personal, counts)
    if personal == nil then return counts end
    if counts == "" then return personal end
    return personal .. sep() .. counts
end

-- What the section shows: { rows (through the search; an open faction's people rows after it), total (factions known),
-- counts, personal, empty (the line when no row shows) }.
function Rp.model(report, query)
    local all = list(type(report) == "table" and report.standing or nil)
    local rows = {}
    local peopleOn = Rp.peopleOn(report)
    for _, s in ipairs(all) do
        if type(s) == "table" then
            local row = Rp.row(s, peopleOn)
            if Rp.matches(row, query) then
                rows[#rows + 1] = row
                if row.open then
                    for _, sub in ipairs(Rp.subRows(s.id, s)) do rows[#rows + 1] = sub end
                end
            end
        end
    end
    local personal = Rp.personalText(type(report) == "table" and report.personal or nil)
    local out = { rows = rows, total = #all, counts = Rp.countsLine(personal, Rp.counts(all)), personal = personal }
    if #all == 0 then out.empty = J.t("IGUI_ALJ_Faction_Empty_Standing")
    elseif #rows == 0 then out.empty = J.t("IGUI_ALJ_Rep_NoMatch", tostring(query or "")) end
    return out
end

-- ---------------------------------------------------------------- layout
-- The sizes at the design's spacing, or compact (smaller gaps and rows).
function Rp.sizes(m, compact)
    if compact then return { gap = F.gap, headH = m.small + 6, rowH = m.small + 8, cellPad = 8 } end
    return { gap = 14, headH = m.small + 12, rowH = m.small + 20, cellPad = 12 }
end

-- The admin bar's controls, by id with their widths, as F.flow takes them: the faction and level selects and Set my
-- standing on a row, the point buttons, Clear opinions (shown on A-Life 1.4 with its per-person opinion) and Reset A-Life
-- reputation (A-Life 1.4) on the next.
function Rp.barGroups()
    local levelW = 0
    for _, level in ipairs(Rp.levels) do levelW = math.max(levelW, F.textW(UIFont.Small, J.t(level[2]))) end
    local points = {}
    for i, delta in ipairs(Rp.pointSteps) do points[i] = { id = "points" .. i, w = S.buttonW(string.format("%+d", delta)) } end
    points[#points + 1] = { id = "clearOpinionsBtn", w = S.buttonW(J.t("IGUI_ALJ_Faction_Btn_ClearOpinions")) }   -- (1.4: Clear opinions)
    points[#points + 1] = { id = "resetAlifeBtn", w = S.buttonW(J.t("IGUI_ALJ_Faction_Btn_ResetAlife")) }   -- (1.4)
    return { { { id = "factionCombo", w = Rp.factionComboW }, { id = "levelCombo", w = math.max(100, levelW + 36) },
        { id = "setStandingBtn", w = S.buttonW(J.t("IGUI_ALJ_Faction_Btn_SetStanding")) } }, points }
end

-- The table's columns over rows that wide: { { id, x, w } } by the design's fractions.
function Rp.columns(width)
    local total = Rp.unit.name + Rp.unit.standing + Rp.unit.next + Rp.unit.last
    local out, x = {}, 0
    for i, id in ipairs({ "name", "standing", "next", "last" }) do
        local w = i == 4 and (width - x) or math.floor(width * Rp.unit[id] / total)
        out[i] = { id = id, x = x, w = w }
        out[id] = out[i]
        x = x + w
    end
    return out
end

-- The section laid out in w x h: { search (labelY, x, y, w, h), counts (x: its right edge, y, maxW, below: on its own line
-- under the box when it doesn't fit beside it), head (the table's heading row), list, cols, listRows, bar (admins: y, h,
-- spots by id), reset, note, hostile (the switch's row: x, y, w, h, noteX, noteMaxW), compact, z }. opts = { admin, reset,
-- hostile }: what the foot holds.
function Rp.layout(m, w, h, model, opts, compact)
    model = model or Rp.model(nil)
    opts = type(opts) == "table" and opts or {}
    local z = Rp.sizes(m, compact)
    local pad = F.pad
    local innerW = w - 2 * pad
    local out = { compact = compact == true, z = z, rowH = z.rowH }
    out.search = { labelY = pad, x = pad, y = pad + m.small + 4, w = math.max(120, math.min(Rp.searchMaxW, math.floor(innerW * 0.4))), h = m.btn }
    local y = out.search.y + m.btn
    local beside = innerW - out.search.w - 16
    local countsW = model.counts ~= "" and F.textW(UIFont.Small, model.counts) or 0
    if countsW <= beside then
        out.counts = { x = w - pad, y = out.search.y + math.floor((m.btn - m.small) / 2), maxW = beside }
    else
        out.counts = { x = w - pad, y = y + 4, maxW = innerW, below = true }
        y = y + 4 + m.small
    end
    y = y + z.gap
    out.head = { x = pad, y = y, w = innerW, h = z.headH }
    local footY = h - pad - m.btn
    local bottom = footY - z.gap
    if opts.hostile then
        local tickW = math.min(innerW, S.boxSize(m) + 16 + F.textW(UIFont.Small, J.t("IGUI_ALJ_Hostile_Switch")))
        out.hostile = { x = pad, y = bottom - m.btn, w = tickW, h = m.btn, noteX = pad + tickW + 12, noteMaxW = math.max(0, innerW - tickW - 12) }
        bottom = out.hostile.y - z.gap
    end
    if opts.reset then
        local resetW = S.buttonW(J.t("IGUI_ALJ_Rep_Reset"))
        out.reset = { x = w - pad - resetW, y = footY, w = resetW, h = m.btn }
    end
    out.note = { x = pad, y = footY + math.floor((m.btn - m.small) / 2), maxW = (out.reset and (out.reset.x - 16) or (w - pad)) - pad }
    if opts.admin then
        local placed, barH = F.flow(Rp.barGroups(), innerW, m.btn)
        out.bar = { x = pad, y = bottom - barH, w = innerW, h = barH, spots = {} }
        for _, c in ipairs(placed) do out.bar.spots[c.item.id] = { x = pad + c.x, y = out.bar.y + c.y, w = c.w, h = m.btn } end
        bottom = out.bar.y - z.gap
    end
    local listY = out.head.y + out.head.h
    out.list = { x = pad, y = listY, w = innerW, h = bottom - listY }
    out.cols = Rp.columns(innerW - F.scrollW)
    out.listRows = math.floor(math.max(0, out.list.h) / z.rowH)
    if not compact and out.listRows < Rp.minRows then return Rp.layout(m, w, h, model, opts, true) end
    return out
end

-- What is wrong with a layout (empty: it fits): a box outside the section or over another, the table too short.
function Rp.problems(m, lay, w, h)
    local out = {}
    local boxes = {
        { id = "search", x = lay.search.x, y = lay.search.y, w = lay.search.w, h = lay.search.h },
        { id = "table", x = lay.head.x, y = lay.head.y, w = lay.head.w, h = lay.head.h + math.max(0, lay.list.h) },
    }
    if lay.reset then boxes[#boxes + 1] = { id = "reset", x = lay.reset.x, y = lay.reset.y, w = lay.reset.w, h = lay.reset.h } end
    if lay.bar then boxes[#boxes + 1] = { id = "admin bar", x = lay.bar.x, y = lay.bar.y, w = lay.bar.w, h = lay.bar.h } end
    if lay.hostile then boxes[#boxes + 1] = { id = "hostile switch", x = lay.hostile.x, y = lay.hostile.y, w = lay.hostile.w, h = lay.hostile.h } end
    for i, a in ipairs(boxes) do
        if a.x < F.pad - 0.5 or a.y < F.pad - 0.5 or a.x + a.w > w - F.pad + 0.5 or a.y + a.h > h - F.pad + 0.5 then out[#out + 1] = a.id .. " outside" end
        for j = i + 1, #boxes do
            local b = boxes[j]
            if a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h then out[#out + 1] = a.id .. " over " .. b.id end
        end
    end
    if lay.listRows < Rp.minRowsCompact then out[#out + 1] = "reputation table too short" end
    if lay.note.maxW < 80 then out[#out + 1] = "reputation note too narrow" end
    return out
end

-- The fit for a report (W.fit): the most room the section takes - the admin bar, the hostile switch and Reset shown, every
-- label counted.
function Rp.fit(m, w, h, report)
    local model = Rp.model(report)
    local all = {}
    for _, label in ipairs(Rp.order) do all[#all + 1] = { label = label } end
    model.counts = Rp.countsLine(model.personal, Rp.counts(all))
    local lay = Rp.layout(m, w, h, model, { admin = true, reset = true, hostile = true })
    return lay, Rp.problems(m, lay, w, h)
end

-- ---------------------------------------------------------------- drawing
local clip = F.clip
local function write(el, text, x, y, c, font) el:drawText(tostring(text), x, y, c[1], c[2], c[3], 1, font or UIFont.Small) end
local function rect(el, x, y, w, h, c, a) el:drawRect(x, y, w, h, a or 1, c[1], c[2], c[3]) end

-- A word in the design's semibold: the small font drawn twice, a pixel apart.
local function strong(el, text, x, y, c)
    write(el, text, x, y, c)
    write(el, text, x + 1, y, c)
end
Rp.strong = strong

-- One row of the table (the list's own coordinates; width: the rows' width, less the scrollbar). ctx = { lay, m, selected }.
function Rp.drawRow(el, top, row, width, ctx)
    local lay, NC = ctx.lay, N.colors
    local m = ctx.m or F.metrics()
    local z = lay.z or Rp.sizes(m, lay.compact)
    local cols = Rp.columns(width)
    local h = z.rowH
    if ctx.selected then rect(el, 0, top, width, h, Rp.colors.selected) end
    rect(el, 0, top, width, 1, Rp.colors.rule)
    local ty = top + math.floor((h - m.small) / 2)
    local cp = z.cellPad
    if row.empty then
        write(el, clip(row.text, UIFont.Small, width - 2 * cp), cp, ty, NC.muted)
        return
    end
    local indent = Rp.arrowW
    if row.person or row.sub then return Rp.drawPerson(el, ty, row, cols, cp + indent, width) end
    local c = cols.name
    if row.arrow then
        Rp.drawArrow(el, c.x + cp, top + math.floor(h / 2), row.open == true, NC.muted)
        write(el, clip(row.name, UIFont.Small, c.w - 2 * cp - indent), c.x + cp + indent, ty, NC.text)
    else
        write(el, clip(row.name, UIFont.Small, c.w - 2 * cp), c.x + cp, ty, NC.text)
    end
    c = cols.standing
    strong(el, clip(row.word, UIFont.Small, c.w - 2 * cp - 1), c.x + cp, ty, row.color)
    c = cols.next
    local inner = c.w - 2 * cp
    local nextW = F.textW(UIFont.Small, row.next)
    local barW = inner - nextW - 10
    if barW < 40 then barW, nextW = inner, 0 end   -- (too narrow for both: the bar alone)
    local barH = math.max(6, math.floor(m.small / 2))
    local by = top + math.floor((h - barH) / 2)
    rect(el, c.x + cp, by, barW, barH, Rp.colors.track)
    if row.frac > 0 then rect(el, c.x + cp, by, math.max(1, math.floor(barW * row.frac)), barH, row.barColor) end
    if nextW > 0 then write(el, row.next, c.x + cp + barW + 10, ty, Rp.colors.dim) end
    c = cols.last
    write(el, clip(row.last, UIFont.Small, c.w - 2 * cp), c.x + cp, ty, NC.muted)
end

-- A small triangle at x, centred on y: pointing right (closed) or down (open).
function Rp.drawArrow(el, x, y, open, c)
    local n = 4
    for i = 0, n - 1 do
        if open then rect(el, x + i, y - 2 + i, 2 * (n - i) - 1, 1, c)
        else rect(el, x + 1 + i, y - (n - 1) + i, 1, 2 * (n - i) - 1, c) end
    end
end

-- A person under their faction (indented): the name, what they think of you in its colour where the standing goes, and
-- the reason across the last two columns; a line (loading, nobody, +N more) is muted at the same indent.
function Rp.drawPerson(el, ty, row, cols, x, width)
    local NC = N.colors
    local cp = x - Rp.arrowW
    if row.sub then
        write(el, clip(row.text, UIFont.Small, width - x - cp), x, ty, NC.muted)
        return
    end
    local c = cols.name
    write(el, clip(row.name, UIFont.Small, c.x + c.w - cp - x), x, ty, NC.text)
    c = cols.standing
    -- (A-Life's longer labels, "Would stand by you", run on into the next column; the reason starts after them)
    local word = clip(row.word, UIFont.Small, c.w + cols.next.w - 2 * cp - 1)
    strong(el, word, c.x + cp, ty, row.color)
    local whyX = math.max(cols.next.x + cp, c.x + cp + F.textW(UIFont.Small, word) + 1 + cp)
    if row.why ~= "" and width - cp - whyX > 20 then write(el, clip(row.why, UIFont.Small, width - cp - whyX), whyX, ty, NC.muted) end
end

-- Is a click at x (the list's own coordinates) on a faction row's arrow or name, where it opens and closes?
function Rp.onToggle(row, x, width)
    if type(row) ~= "table" or not row.arrow or tonumber(x) == nil then return false end
    return x < Rp.columns(width).standing.x
end

-- Every row drawn one under another from `top` (the offline tests); returns the height used.
function Rp.drawAll(el, top, lay, model, width, m)
    local y = top
    for _, row in ipairs(model.rows) do
        Rp.drawRow(el, y, row, width, { lay = lay, m = m })
        y = y + lay.z.rowH
    end
    return y - top
end

-- The panel: the search box's label, the counts, the table's frame and heading, the note at the foot. W: the window.
function Rp.draw(el, W)
    local lay = W.repLayout
    if lay == nil then return end
    local m = W.m or F.metrics()
    local NC, z = N.colors, lay.z
    write(el, J.t("IGUI_ALJ_Rep_Search"), lay.search.x, lay.search.labelY, NC.muted)
    local counts = W.repModel and W.repModel.counts or ""
    if counts ~= "" then
        local text = clip(counts, UIFont.Small, lay.counts.maxW)
        if lay.counts.below then write(el, text, lay.search.x, lay.counts.y, NC.muted)
        else el:drawTextRight(text, lay.counts.x, lay.counts.y, NC.muted[1], NC.muted[2], NC.muted[3], 1, UIFont.Small) end
    end
    local hd = lay.head
    rect(el, hd.x, hd.y, hd.w, hd.h, Rp.colors.head)
    el:drawRectBorder(hd.x, hd.y, hd.w, hd.h + math.max(0, lay.list.h), 1, Rp.colors.edge[1], Rp.colors.edge[2], Rp.colors.edge[3])
    local heads = { name = "IGUI_ALJ_Rep_HeadFaction", standing = "IGUI_ALJ_Rep_HeadStanding", next = "IGUI_ALJ_Rep_HeadNext", last = "IGUI_ALJ_Rep_HeadLast" }
    for _, c in ipairs(lay.cols) do
        write(el, clip(J.t(heads[c.id]), UIFont.Small, c.w - 2 * z.cellPad), hd.x + c.x + z.cellPad, hd.y + math.floor((hd.h - m.small) / 2), NC.muted)
    end
    write(el, clip(J.t("IGUI_ALJ_Rep_Note"), UIFont.Small, lay.note.maxW), lay.note.x, lay.note.y, NC.muted)
    local hs = lay.hostile
    if hs and W.hostileNote and hs.noteMaxW > 40 then
        write(el, clip(W.hostileNote, UIFont.Small, hs.noteMaxW), hs.noteX, hs.y + math.floor((hs.h - m.small) / 2), NC.muted)
    end
end

return Rp
