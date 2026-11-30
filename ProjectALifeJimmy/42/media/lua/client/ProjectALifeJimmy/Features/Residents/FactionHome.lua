-- The faction window's Home section (docs/ui-rework.md, milestone 1 step 2): the base and the shift on, "Needs
-- attention" (problems the player can fix, each with a link to the screen that fixes it), three tiles (on duty now,
-- supplies, away) and the latest news. Everything here is read from the server's report (FactionPage.lua); nothing is
-- asked of the server. The data (H.attention, H.tiles, H.latest, H.headline) and the layout (H.layout, with the links'
-- rectangles) are plain functions the offline tests read; FactionWindow.lua gives the section's panel H.draw and H.click.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/FactionCards"
require "ProjectALifeJimmy/Features/Residents/FactionNav"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local UIFont = J.Chrome15.fonts   -- (A-Life 1.5: its text scale; the game's fonts on 1.4.6)
local F = J.FactionCards
local N = J.FactionNav

local H = { expanded = false }
J.FactionHome = H

H.cap = 5            -- attention lines shown before "+n more"
H.newsLines = 5      -- latest news lines at most (fewer when the panel has no room)
H.newsLeast = 3      -- news lines the box leaves room for while it can (fewer attention lines, behind "+n more")
H.raidHours = 72     -- a raid stays on the list this long (the old Overview's warning did too)

-- Home's names for the window's palette (Services/Style.lua): no colours of its own.
local SC0 = J.FactionStyle.colors
H.colors = { attnBg = SC0.attnBg, attnEdge = SC0.attnEdge, tileBg = SC0.tile, dim = SC0.dim, hover = SC0.accentHover,
    good = SC0.good, bad = SC0.bad }

local function list(t) return type(t) == "table" and t or {} end
local function clockText(h)
    local minutes = math.floor(J.mod(tonumber(h) or 0, 24) * 60 + 0.5)
    return string.format("%02d:%02d", J.mod(math.floor(minutes / 60), 24), J.mod(minutes, 60))
end
H.clock = clockText

-- ---------------------------------------------------------------- needs attention
-- Each rule adds { rank, key, args, link = { key, args, section, uid / base / who } }. Ranks put the urgent first
-- (someone bleeding before a short bed count); the list is built rank by rank, so equal ranks keep the report's order
-- (Kahlua's table.sort would not).
H.ranks = { "bleedingBare", "bleeding", "bitten", "hurt", "food", "gap", "watch", "ammo", "raid", "beds", "room", "noPosts",
    "fewPeople", "noSchedule", "people" }

local function personLink(p)
    return { key = "IGUI_ALJ_Home_Link_Show", args = { tostring(p.name) }, section = "people", uid = p.uid }
end
local function baseLink(b, key) return { key = key or "IGUI_ALJ_Home_Link_Base", section = "bases", base = b.id } end
local function scheduleLink(b) return { key = "IGUI_ALJ_Home_Link_Schedule", section = "schedule", base = b.id } end

-- The people at home (a party away has nothing to fix from here).
local function home(b)
    local out = {}
    for _, p in ipairs(list(b.people)) do
        if type(p) == "table" and not F.onMission(p) then out[#out + 1] = p end
    end
    return out
end

-- A person's problems: bleeding (and whether they carry anything to dress it: kit.dress, counted by their own machine
-- while they're on screen), bitten, badly hurt.
function H.personRules(p, add)
    if p.bleeding == true then
        local kit = type(p.kit) == "table" and p.kit or nil
        local bare = kit ~= nil and tonumber(kit.dress) == 0
        add(bare and "bleedingBare" or "bleeding", bare and "IGUI_ALJ_Home_BleedingNoBandage" or "IGUI_ALJ_Home_Bleeding", { tostring(p.name) }, personLink(p))
    end
    if p.bitten then add("bitten", "IGUI_ALJ_Home_Bitten", { tostring(p.name) }, personLink(p)) end
    local health = tonumber(p.health)
    if health ~= nil and health < F.attn.health then
        add("hurt", "IGUI_ALJ_Home_Hurt", { tostring(p.name), string.format("%d%%", math.floor(health)) }, personLink(p))
    end
end

-- A base's posts nobody stands: one line a post, its shifts counted (b.gaps: on the schedule; post 1 first).
function H.gapRules(b, add)
    local order, byPost = {}, {}
    for _, g in ipairs(list(b.gaps)) do
        if type(g) == "table" and g.post ~= nil then
            if byPost[g.post] == nil then
                byPost[g.post] = {}
                order[#order + 1] = g.post
            end
            table.insert(byPost[g.post], g.shift)
        end
    end
    for _, i in ipairs(order) do
        local label = J.shown(list(b.postLabels)[i]) or J.t("IGUI_ALJ_Faction_GuardPostN", i)
        local shifts = byPost[i]
        if #shifts == 1 then add("gap", "IGUI_ALJ_Home_Gap1", { tostring(label), "IGUI_ALJ_Home_Shift_" .. tostring(shifts[1]) }, scheduleLink(b), b)
        else add("gap", "IGUI_ALJ_Home_GapN", { tostring(label), #shifts }, scheduleLink(b), b) end
    end
    -- a base by the clock's watches (not on the schedule): a watch with fewer guards than posts
    if b.mode ~= "schedule" then
        for _, w in ipairs(F.watch(b).watches or {}) do
            if w.short and w.nameKey then add("watch", "IGUI_ALJ_Home_WatchShort", { w.nameKey }, baseLink(b), b) end
        end
    end
end

-- A calibre the crew's guns take with none in the stores (only where there are Ammo or Weapons stores to count).
function H.ammoRules(b, add)
    if (tonumber(b.ammoStores) or 0) == 0 then return end
    for _, a in ipairs(list(b.ammo)) do
        local guns = tonumber(a.guns) or 0
        if type(a) == "table" and a.stores == 0 and guns > 0 then
            add("ammo", guns == 1 and "IGUI_ALJ_Home_Ammo1" or "IGUI_ALJ_Home_Ammo", { F.itemName(a.t, a.name), guns },
                baseLink(b, "IGUI_ALJ_Home_Link_Stores"), b)
        end
    end
end

-- Beds, quarters, posts, the schedule, food and the last raid.
function H.baseRules(b, report, now, add)
    local people, at = list(b.people), home(b)
    if report.foodOn == true and b.hungry then add("food", "IGUI_ALJ_Home_OutOfFood", { tostring(b.name) }, baseLink(b, "IGUI_ALJ_Home_Link_Stores")) end
    if b.lastRaid ~= nil and tonumber(b.raidH) ~= nil and now - b.raidH <= H.raidHours then
        add("raid", "IGUI_ALJ_Faction_LastRaid", { J.shown(b.lastRaid) }, baseLink(b), b)
    end
    if #people > 0 and tonumber(b.beds) ~= nil and tonumber(b.bedsUncounted) == nil and b.beds < #people then
        add("beds", "IGUI_ALJ_Home_Beds", { #people, b.beds }, baseLink(b), b)
    end
    for _, room in ipairs(list(b.rooms)) do
        if type(room) == "table" and (tonumber(room.people) or 0) > (tonumber(room.beds) or 0) then
            add("room", "IGUI_ALJ_Home_RoomFull", { tostring(room.name), room.people, tonumber(room.beds) or 0 }, baseLink(b), b)
        end
    end
    local posts = tonumber(b.posts) or 0
    if #at > 0 and posts == 0 then add("noPosts", "IGUI_ALJ_Home_NoPosts", {}, baseLink(b), b)
    elseif #at > 0 and posts > #at and #list(b.gaps) == 0 then add("fewPeople", "IGUI_ALJ_Home_FewPeople", { posts, #at }, baseLink(b), b) end
    local missing = tonumber(b.noSchedule) or 0
    if missing > 0 then
        local name
        if missing == 1 then
            for _, p in ipairs(at) do if p.roster == nil and name == nil then name = p.name end end
        end
        if name ~= nil then add("noSchedule", "IGUI_ALJ_Home_NoSchedule1", { tostring(name) }, scheduleLink(b), b)
        else add("noSchedule", "IGUI_ALJ_Home_NoScheduleN", { missing }, scheduleLink(b), b) end
    end
end

-- Everyone else the People list marks with "!" (hungry, out of rounds, no weapon...), in one line that opens the list
-- filtered to them; the codes already listed above (bitten, badly hurt) aren't counted again.
function H.peopleRule(report, add)
    local names, words, seen = {}, {}, {}
    for _, b in ipairs(list(report.bases)) do
        for _, p in ipairs(home(b)) do
            local extra = false
            for _, code in ipairs(F.attention(p)) do
                if code ~= "bitten" and code ~= "hurt" then
                    extra = true
                    if not seen[code] then
                        seen[code] = true
                        words[#words + 1] = J.t("IGUI_ALJ_Person_Attn_" .. code)
                    end
                end
            end
            if extra then names[#names + 1] = tostring(p.name) end
        end
    end
    if #names == 0 then return end
    local link = { key = "IGUI_ALJ_Home_Link_People", section = "people", who = "attention" }
    if #names == 1 then add("people", "IGUI_ALJ_Home_PeopleAttn1", { names[1], table.concat(words, ", ") }, link)
    else add("people", "IGUI_ALJ_Home_PeopleAttnN", { #names, table.concat(words, ", ") }, link) end
end

-- Every problem in the report, most urgent first: { { rank, key, args, base (its name, when there is more than one
-- base), link } }.
function H.attention(report, now)
    local buckets = {}
    for _, r in ipairs(H.ranks) do buckets[r] = {} end
    if type(report) ~= "table" then return {} end
    now = tonumber(now) or J.worldHours()
    local many = #list(report.bases) > 1
    local function add(rank, key, args, link, b)
        local bucket = buckets[rank]
        bucket[#bucket + 1] = { rank = rank, key = key, args = args or {}, link = link, base = (many and b ~= nil) and tostring(b.name) or nil }
    end
    for _, b in ipairs(list(report.bases)) do
        if type(b) == "table" then
            for _, p in ipairs(home(b)) do H.personRules(p, add) end
            H.gapRules(b, add)
            H.ammoRules(b, add)
            H.baseRules(b, report, now, add)
        end
    end
    H.peopleRule(report, add)
    local out = {}
    for _, r in ipairs(H.ranks) do
        for _, item in ipairs(buckets[r]) do out[#out + 1] = item end
    end
    return out
end

-- An item's line in the player's language: its text (with the base's name when there are several), its link's text.
function H.itemText(item)
    local text = J.t(item.key, unpack(J.noticeArgs(item.args)))
    if item.base ~= nil then text = J.t("IGUI_ALJ_Home_AtBase", text, item.base) end
    local link = item.link and J.t(item.link.key, unpack(item.link.args or {})) or nil
    return text, link
end

-- The lines the box shows: up to H.cap (all when expanded), and how many more there are.
function H.shown(items, expanded)
    if expanded or #items <= H.cap then return items, 0 end
    local out = {}
    for i = 1, H.cap do out[i] = items[i] end
    return out, #items - H.cap
end

-- ---------------------------------------------------------------- the tiles
-- What someone at home is doing now, by the report's state code (FactionPage.lua P.states).
H.dutyOf = { guard = "guard", relief = "guard", alert = "guard", work = "work", train = "work", fetch = "work", cleanup = "work",
    body = "work", trade = "work", sleep = "sleep", follow = "you", wait = "you", companion = "you" }

function H.duty(report)
    local n = { guard = 0, work = 0, rest = 0, sleep = 0, you = 0 }
    for _, b in ipairs(list(type(report) == "table" and report.bases or nil)) do
        for _, p in ipairs(home(b)) do
            local kind = H.dutyOf[p.state] or "rest"
            n[kind] = n[kind] + 1
        end
    end
    return n
end

-- The medical stores' count over every base ("?" while one isn't counted, nil with no medical store).
local function medical(report)
    local n, any, unknown = 0, false, false
    for _, b in ipairs(list(report.bases)) do
        for _, s in ipairs(list(b.stores)) do
            if type(s) == "table" and s.k == "medical" then
                any = true
                if s.n == nil then unknown = true else n = n + (tonumber(s.n) or 0) end
            end
        end
    end
    if not any then return nil end
    return unknown and "?" or tostring(n)
end

-- Food (the bases' supplies), med (the Medical stores), and the rounds for the crew's guns: in the Ammo and Weapons
-- stores where there are some, else what they carry.
function H.supplies(report)
    local food, hungry, rounds, guns, inStores, counted = 0, false, 0, 0, false, true
    local eats = report.foodOn == true
    for _, b in ipairs(list(report.bases)) do
        local f = type(b.food) == "table" and b.food or nil
        food = food + math.floor(tonumber(f and f.supplies or b.supplies) or 0)
        if f ~= nil and f.eats == true then eats = true end
        if b.hungry then hungry = true end
        local stores = (tonumber(b.ammoStores) or 0) > 0
        if stores then inStores = true end
        for _, a in ipairs(list(b.ammo)) do
            guns = guns + (tonumber(a.guns) or 0)
            if stores then
                if a.stores == nil then counted = false else rounds = rounds + (tonumber(a.stores) or 0) end
            else
                rounds = rounds + (tonumber(a.held) or 0)
            end
        end
    end
    return { food = food, med = medical(report), rounds = math.floor(rounds), guns = guns, inStores = inStores, counted = counted,
        hungry = eats and hungry }
end

-- Missions out: { parties, people, first (the one due back first), due (its clock, or nil) }.
function H.away(report)
    local out = { parties = 0, people = 0 }
    for _, m in ipairs(list(report.missions)) do
        if type(m) == "table" then
            out.parties = out.parties + 1
            out.people = out.people + (tonumber(m.count) or 0)
            local eta = tonumber(m.eta)
            if out.first == nil or (eta ~= nil and (tonumber(out.first.eta) == nil or eta < tonumber(out.first.eta))) then out.first = m end
        end
    end
    return out
end

H.kindKeys = { scavenge = "IGUI_ALJ_Faction_Mission_Scavenge", patrol = "IGUI_ALJ_Faction_Mission_Patrol",
    patrolArea = "IGUI_ALJ_Faction_Mission_PatrolArea", hunt = "IGUI_ALJ_Faction_Mission_Hunt", trade = "IGUI_ALJ_Faction_Mission_Trade",
    escort = "IGUI_ALJ_Faction_Mission_Escort" }

-- The three tiles: { { label, value, sub, color } }.
function H.tiles(report)
    report = type(report) == "table" and report or {}
    local d = H.duty(report)
    local dutySub = J.t("IGUI_ALJ_Home_DutySub", d.rest, d.sleep)
    if d.you > 0 then dutySub = J.t("IGUI_ALJ_Home_DutyWithYou", dutySub, d.you) end
    local s = H.supplies(report)
    local ammo
    if s.guns == 0 then ammo = J.t("IGUI_ALJ_Home_NoGuns")
    elseif s.inStores then ammo = J.t("IGUI_ALJ_Home_AmmoSub", s.counted and tostring(s.rounds) or "?", s.guns)
    else ammo = J.t("IGUI_ALJ_Home_AmmoCarried", s.rounds, s.guns) end
    local a = H.away(report)
    local value, sub = J.t("IGUI_ALJ_Home_Nobody"), J.t("IGUI_ALJ_Home_NobodySub")
    if a.parties > 0 then
        local m = a.first
        local kind = H.kindKeys[m.kind] and J.t(H.kindKeys[m.kind]) or tostring(m.kind)
        value = a.parties == 1 and J.t("IGUI_ALJ_Home_Party", kind) or J.t("IGUI_ALJ_Home_Parties", a.parties)
        sub = a.people == 1 and J.t("IGUI_ALJ_Home_Person1") or J.t("IGUI_ALJ_Home_PersonN", a.people)
        if type(m.due) == "string" then sub = J.t(a.parties == 1 and "IGUI_ALJ_Home_DueBack" or "IGUI_ALJ_Home_FirstBack", sub, m.due)
        elseif tonumber(m.eta) ~= nil then sub = J.t("IGUI_ALJ_Home_BackIn", sub, math.max(0, math.ceil(m.eta))) end
    end
    return {
        { label = J.t("IGUI_ALJ_Home_Tile_Duty"), value = J.t("IGUI_ALJ_Home_DutyMain", d.guard, d.work), sub = dutySub },
        { label = J.t("IGUI_ALJ_Home_Tile_Supplies"), value = J.t("IGUI_ALJ_Home_SuppliesMain", s.food, s.med or "-"), sub = ammo,
            color = s.hungry and H.colors.bad or nil },
        { label = J.t("IGUI_ALJ_Home_Tile_Away"), value = value, sub = sub },
    }
end

-- ---------------------------------------------------------------- the heading and the news
-- { title (the base, or how many), line ("Day shift · 10:20 · next trip 13:00") }. tod: the clock (J.timeOfDay).
function H.headline(report, now, tod)
    local bases = list(type(report) == "table" and report.bases or nil)
    local title
    if #bases == 0 then title = J.t("IGUI_ALJ_Home_NoBase")
    elseif #bases == 1 then title = tostring(bases[1].name)
    else title = J.t("IGUI_ALJ_Home_Bases", #bases) end
    tod = tonumber(tod)
    now = tonumber(now) or J.worldHours()
    local parts = {}
    local onSchedule
    for _, b in ipairs(bases) do if onSchedule == nil and b.mode == "schedule" then onSchedule = b end end
    if onSchedule ~= nil and tod ~= nil then
        parts[#parts + 1] = J.t("IGUI_ALJ_Home_ShiftNow", F.shiftKeys[F.shiftNow(onSchedule, tod)] or "IGUI_ALJ_Shifts_Day")
    end
    if tod ~= nil then parts[#parts + 1] = clockText(tod) end
    local nextH
    if report ~= nil and report.routinesOn ~= false then
        for _, rt in ipairs(list(report.routines)) do
            local h = tonumber(rt.nextH)
            if h ~= nil and not rt.paused and h > now and (nextH == nil or h < nextH) then nextH = h end
        end
    end
    if nextH ~= nil and tod ~= nil then parts[#parts + 1] = J.t("IGUI_ALJ_Home_NextTrip", clockText(tod + nextH - now)) end
    return { title = title, line = table.concat(parts, J.t("IGUI_ALJ_Home_Sep")) }
end

-- When a news item came in: its clock today, "Yday", or "3 d ago".
function H.newsWhen(h, now, tod)
    local ago = math.max(0, (tonumber(now) or 0) - (tonumber(h) or 0))
    tod = tonumber(tod)
    if tod == nil then return J.t("IGUI_ALJ_Faction_NewsAgo", math.floor(ago)) end
    if ago <= tod then return clockText(tod - ago) end
    if ago <= tod + 24 then return J.t("IGUI_ALJ_Home_Yday") end
    return J.t("IGUI_ALJ_Home_DaysAgo", math.floor((ago - tod) / 24) + 1)
end

-- The newest n news lines: { { when, text } } (the report's news comes newest first).
function H.latest(report, n, now, tod)
    local out = {}
    for _, item in ipairs(list(type(report) == "table" and report.news or nil)) do
        if #out >= n then break end
        if type(item) == "table" then
            out[#out + 1] = { when = H.newsWhen(item.h, now, tod), text = J.t(item.k, unpack(J.noticeArgs(list(item.a)))) }   -- (keyed args: J.shown)
        end
    end
    return out
end

-- ---------------------------------------------------------------- layout
-- How many lines the box and the news get when `slots` lines fit beside the heading and the tiles: the box's lines first
-- (at most H.cap, or all of them opened), leaving H.newsLeast news lines while it can (none while opened), and always
-- one; "+n more" / "Show fewer" takes a line. { rows, toggle, more (hidden), news }.
function H.budget(slots, total, newsWant, expanded)
    local want = total == 0 and 1 or (expanded and total or math.min(total, H.cap))
    local keep = expanded and 0 or math.min(H.newsLeast, newsWant)
    local rows = math.min(want, math.max(1, slots - keep))
    local toggle = total > 0 and (rows < total or (expanded and total > H.cap))
    if toggle and rows > 1 and rows + 1 + keep > slots then rows = rows - 1 end
    local shown = total == 0 and 0 or rows
    return { rows = shown, toggle = toggle, more = total - shown, news = math.max(0, math.min(newsWant, slots - rows - (toggle and 1 or 0))) }
end

-- Where everything goes in a panel w x h: { head, box = { x, y, w, h, rows = { { y, text, link, linkX, linkW, target } },
-- more, empty }, tiles = { { x, y, w, h, tile, valueH } }, valueFont, newsY, news = { { y, when, text } }, newsLink,
-- links = { { x, y, w, h, target, text } } }. Sizes from the font; on a short panel (a doubled font on a small screen) the
-- box shows fewer lines behind "+n more" and the news fewer lines, so nothing leaves the panel. model: H.modelOf.
function H.layout(m, w, h, model, expanded)
    local pad = math.max(16, math.floor(m.small * 0.75))
    local inner = math.max(12, math.floor(m.small * 0.6))
    local rowH = m.small + 6
    local out = { pad = pad, inner = inner, links = {} }
    local function link(x, y, lw, target, text) out.links[#out.links + 1] = { x = x, y = y - 3, w = lw, h = rowH, target = target, text = text } end
    -- the tiles' size first: three side by side, the values in the large font when all three fit it
    local gap = 12
    local tw = math.floor((w - 2 * pad - 2 * gap) / 3)
    local values = UIFont.Large
    for _, t in ipairs(model.tiles) do
        if F.textW(UIFont.Large, t.value) > tw - 2 * inner then values = UIFont.Medium end
    end
    local valueH = values == UIFont.Large and m.large or m.medium
    local th = 2 * inner + m.small + valueH + m.small + 8
    local titleH = m.small + 8
    local fixed = pad + m.large + pad + (2 * inner + titleH - 6) + pad + th + pad + titleH + pad
    local plan = H.budget(math.floor((h - fixed) / rowH), #model.items, math.min(#model.news, H.newsLines), expanded)
    local y = pad
    out.head = { y = y, h = m.large }
    y = y + m.large + pad
    -- needs attention
    local box = { x = pad, y = y, w = w - 2 * pad, rows = {} }
    local ry = y + inner + titleH
    for i = 1, plan.rows do
        local item = model.items[i]
        local text, linkText = H.itemText(item)
        local row = { y = ry, text = text, link = linkText, target = item.link }
        if linkText ~= nil then
            row.linkW = F.textW(UIFont.Small, linkText)
            row.linkX = box.x + box.w - inner - row.linkW
            link(row.linkX, ry, row.linkW, item.link, linkText)
        end
        box.rows[#box.rows + 1] = row
        ry = ry + rowH
    end
    if #model.items == 0 then
        box.empty = ry
        ry = ry + rowH
    end
    if plan.toggle then
        local text = expanded and J.t("IGUI_ALJ_Home_Fewer") or J.t("IGUI_ALJ_Home_More", plan.more)
        box.more = { y = ry, text = text }
        link(box.x + inner, ry, F.textW(UIFont.Small, text), { toggle = true }, text)
        ry = ry + rowH
    end
    box.h = ry - y + inner - 6
    out.box = box
    y = y + box.h + pad
    out.tiles, out.valueFont = {}, values
    for i, t in ipairs(model.tiles) do
        out.tiles[i] = { x = pad + (i - 1) * (tw + gap), y = y, w = tw, h = th, tile = t, valueH = valueH }
    end
    y = y + th + pad
    -- latest news
    out.newsY = y
    local linkText = J.t("IGUI_ALJ_Home_Link_News")
    local lw = F.textW(UIFont.Small, linkText)
    out.newsLink = { x = w - pad - lw, text = linkText }
    link(w - pad - lw, y, lw, { section = "news" }, linkText)
    y = y + titleH
    out.news = {}
    out.whenW = math.max(F.textW(UIFont.Small, "00:00"), F.textW(UIFont.Small, J.t("IGUI_ALJ_Home_Yday")),
        F.textW(UIFont.Small, J.t("IGUI_ALJ_Home_DaysAgo", 9))) + 12
    for i = 1, plan.news do
        local n = model.news[i]
        out.news[#out.news + 1] = { y = y, when = n.when, text = n.text }
        y = y + rowH
    end
    if #model.news == 0 and y + m.small <= h - pad then out.newsEmpty = y end
    return out
end

-- The link under (x, y), or nil.
function H.hit(layout, x, y)
    for _, l in ipairs(layout and layout.links or {}) do
        if x >= l.x and x < l.x + l.w and y >= l.y and y < l.y + l.h then return l end
    end
    return nil
end

-- ---------------------------------------------------------------- the jumps
-- A link's target: a person on People, the People list filtered to who needs a look, a base on Schedule or Bases, News;
-- or the "+n more" line, which opens the box to every line and closes it again.
function H.jump(W, target)
    if type(target) ~= "table" then return false end
    if target.toggle then
        H.expanded = not H.expanded
        H.cache = nil
        return true
    end
    if target.section == "people" and target.uid ~= nil then W.openPerson(target.uid) return true end
    if target.section == "people" and target.who ~= nil then W.openPeopleFilter(target.who) return true end
    if target.section == "schedule" and target.base ~= nil then W.openScheduleBase(target.base) return true end
    if target.section == "bases" and target.base ~= nil then W.openBase(target.base) return true end
    return W.showSection(target.section)
end

-- ---------------------------------------------------------------- drawing
local clip = F.clip

local function write(el, text, x, y, c, font) el:drawText(tostring(text), x, y, c[1], c[2], c[3], 1, font or UIFont.Small) end
local function frame(el, x, y, w, h, fill, edge, a)
    if J.Style and J.Style.frame(el, x, y, w, h, fill, edge) then return end   -- (A-Life 1.5: its well)
    el:drawRect(x, y, w, h, a or 0.9, fill[1], fill[2], fill[3])
    el:drawRectBorder(x, y, w, h, 1, edge[1], edge[2], edge[3])
end

-- What the section shows for a report: { headline, items, tiles, news }.
function H.modelOf(report, now, tod)
    return { headline = H.headline(report, now, tod), items = H.attention(report, now), tiles = H.tiles(report),
        news = H.latest(report, H.newsLines, now, tod) }
end

-- The model, worked out once per report, clock minute and expanded state (not every frame).
function H.model(report, now, tod)
    local minute = tod ~= nil and math.floor(tod * 60) or -1
    local c = H.cache
    if c ~= nil and c.report == report and c.minute == minute and c.expanded == H.expanded then return c.model end
    local model = H.modelOf(report, now, tod)
    H.cache = { report = report, minute = minute, expanded = H.expanded, model = model }
    return model
end

function H.draw(el, W)
    local report = W.report
    if report == nil then return end
    local m = W.m or F.metrics()
    local NC, HC = N.colors, H.colors
    local w, h = el:getWidth(), el:getHeight()
    local model = H.model(report, J.worldHours(), J.timeOfDay())
    local lay = H.layout(m, w, h, model, H.expanded)
    H.lastLayout = { el = el, layout = lay }   -- (what a click tests against: the layout as drawn)
    local over
    local _, inside = J.call(el, "isMouseOver")
    if inside == true then
        local _, mx = J.call(el, "getMouseX")
        local _, my = J.call(el, "getMouseY")
        over = H.hit(lay, tonumber(mx) or -1, tonumber(my) or -1)
    end
    local function linkColor(l) return (over ~= nil and over.x == l.x and over.y == l.y) and HC.hover or NC.accent end
    local pad = lay.pad
    -- heading
    local hl = model.headline
    local lineW = hl.line ~= "" and F.textW(UIFont.Small, hl.line) + 16 or 0
    write(el, clip(hl.title, UIFont.Large, math.max(40, w - 2 * pad - lineW)), pad, lay.head.y, NC.text, UIFont.Large)
    if hl.line ~= "" then
        el:drawTextRight(hl.line, w - pad, lay.head.y + lay.head.h - m.small - 2, NC.muted[1], NC.muted[2], NC.muted[3], 1, UIFont.Small)
    end
    -- needs attention
    local box = lay.box
    local inner = lay.inner
    if #model.items > 0 then frame(el, box.x, box.y, box.w, box.h, HC.attnBg, HC.attnEdge)
    else frame(el, box.x, box.y, box.w, box.h, HC.tileBg, NC.panelEdge) end
    local attnC = #model.items > 0 and NC.warn or NC.muted
    if not J.Chrome15.section(el, box.x + inner, box.y + inner, box.w - 2 * inner, J.t("IGUI_ALJ_Home_NeedsAttention"), attnC) then   -- (A-Life 1.5: its caps section rule)
        write(el, J.t("IGUI_ALJ_Home_NeedsAttention"), box.x + inner, box.y + inner, attnC)
    end
    for _, row in ipairs(box.rows) do
        local textW = box.w - 2 * inner - (row.linkW and row.linkW + 16 or 0)
        write(el, clip(row.text, UIFont.Small, textW), box.x + inner, row.y, NC.text)
        if row.link ~= nil then write(el, row.link, row.linkX, row.y, linkColor({ x = row.linkX, y = row.y - 3 })) end
    end
    if box.empty ~= nil then write(el, J.t("IGUI_ALJ_Home_AllGood"), box.x + inner, box.empty, HC.good) end
    if box.more ~= nil then write(el, box.more.text, box.x + inner, box.more.y, linkColor({ x = box.x + inner, y = box.more.y - 3 })) end
    -- tiles
    for _, t in ipairs(lay.tiles) do
        frame(el, t.x, t.y, t.w, t.h, HC.tileBg, NC.panelEdge)
        local tx, ty = t.x + inner, t.y + inner
        write(el, clip(t.tile.label, UIFont.Small, t.w - 2 * inner), tx, ty, NC.muted)
        ty = ty + m.small + 4
        write(el, clip(t.tile.value, lay.valueFont, t.w - 2 * inner), tx, ty, t.tile.color or NC.text, lay.valueFont)
        ty = ty + t.valueH + 4
        write(el, clip(t.tile.sub, UIFont.Small, t.w - 2 * inner), tx, ty, NC.muted)
    end
    -- latest news
    if not J.Chrome15.section(el, pad, lay.newsY, lay.newsLink.x - pad - 12, J.t("IGUI_ALJ_Home_Latest")) then
        write(el, J.t("IGUI_ALJ_Home_Latest"), pad, lay.newsY, NC.muted)
    end
    write(el, lay.newsLink.text, lay.newsLink.x, lay.newsY, linkColor({ x = lay.newsLink.x, y = lay.newsY - 3 }))
    for _, n in ipairs(lay.news) do
        write(el, n.when, pad, n.y, HC.dim)
        write(el, clip(n.text, UIFont.Small, w - 2 * pad - lay.whenW), pad + lay.whenW, n.y, NC.text)
    end
    if lay.newsEmpty ~= nil then write(el, J.t("IGUI_ALJ_Home_NoNews"), pad, lay.newsEmpty, HC.dim) end
end

-- A click in the section: the link under it, from the layout last drawn.
function H.click(W, el, x, y)
    local last = H.lastLayout
    if last == nil or last.el ~= el then return nil end
    local l = H.hit(last.layout, x, y)
    if l == nil then return nil end
    H.jump(W, l.target)
    return l.target
end

return H
