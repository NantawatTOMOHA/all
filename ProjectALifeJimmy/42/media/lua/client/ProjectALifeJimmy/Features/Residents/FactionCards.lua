-- What the faction window's person sheet, base card and Overview tiles say, and how big things are
-- (docs/schedule.md §3.1, §3.3, §3.4; steps S13a and S13b). No widgets here: FactionWindow.lua and FactionPeople.lua draw
-- what these return, and the offline tests read them as data.
--   sizes     F.metrics (every height from the font heights), F.size (the window from the screen), F.flow (controls laid
--             out by their own widths, wrapping to the next row), F.wrap (a text cut into lines)
--   a person  F.status (the pill, from the report's state code), F.attention (what "Needs attention" means), F.kitLines
--             (the weapon and its rounds), F.foodText, F.todayCells (today's three shifts on the schedule); the sheet that
--             shows them is FactionPeople.lua
--   a base    F.baseLines (its lines: food, ammo by calibre, watch, stores, rooms...; FactionBases.lua shows them), F.tiles
--   the grid  the Schedule tab (S15a, §3.2): F.scheduleRows (people, the Posts rows, the summary), F.scheduleLines (the
--             two lines under it), F.scheduleColumns / F.scheduleLayout (the columns and the tab's layout); people away
--             (S17b): F.onMission, F.nowCell (the Now column's "(away)" and the clock they are due home)
--   editing   (S15b, §2.5, §3.2): F.draftCells (a cell put in a row, one Sleep kept), F.menuRows (the cell menu as data),
--             F.markCell / F.draftMarks / F.draftCount / F.draftPayload (a draft laid over the rows, counted, sent)
--   the auto-schedule (S15c, §2A.7, §3.3, §3.4): F.roleMenuRows (the Role menu as data), F.nameMenuRows (a name's
--             right-click: lock / unlock, no schedule, the presets), F.presetRow (a preset's row), F.roleLine (the sheet's
--             Role row), F.watchLine on the schedule (Auto-schedule, guards per shift, the first empty post, the people needed)
-- In a tiredness world the sheet has the post, job and watch rows in place of the three shifts.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/StoreKinds"
require "ProjectALifeJimmy/Features/Residents/RosterRules"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local UIFont = J.Chrome15.fonts   -- (A-Life 1.5: its text scale; the game's fonts on 1.4.6)

local F = {}
J.FactionCards = F

F.colors = {
    green = { 0.40, 0.82, 0.45 }, yellow = { 0.96, 0.80, 0.32 }, blue = { 0.45, 0.68, 1.00 }, purple = { 0.78, 0.55, 1.00 },
    red = { 0.95, 0.38, 0.32 }, orange = { 1.00, 0.62, 0.25 }, grey = { 0.62, 0.62, 0.66 }, dim = { 0.45, 0.45, 0.50 },
    text = { 0.92, 0.92, 0.94 }, tile = { 0.10, 0.10, 0.12 }, edge = { 0.32, 0.32, 0.36 },
}
local C = F.colors
local SEP = "  |  "

function F.fontH(font) return getTextManager():getFontHeight(font) end
function F.textW(font, text) return getTextManager():MeasureStringX(font, tostring(text)) end

-- text cut with "..." to maxW in font. The cuts are kept (texts are drawn every frame), by font, text and width; the
-- table starts again past F.clipCap entries, as texts with changing numbers (health, clocks, counts) add new ones.
F.clipCap = 400
local clipped, clippedN = {}, 0
function F.clip(text, font, maxW)
    text = tostring(text or "")
    local key = tostring(font) .. "\0" .. text .. "\0" .. tostring(maxW)
    local hit = clipped[key]
    if hit ~= nil then return hit end
    local out = text
    if F.textW(font, text) > maxW then
        local n = #text
        while n > 0 and F.textW(font, string.sub(text, 1, n) .. "...") > maxW do n = n - 1 end
        out = string.sub(text, 1, n) .. "..."
    end
    if clippedN >= F.clipCap then clipped, clippedN = {}, 0 end
    clipped[key], clippedN = out, clippedN + 1
    return out
end

-- How many cuts are kept now (for the tests).
function F.clipCount() return clippedN end

-- ---------------------------------------------------------------- sizes
F.pad, F.gap, F.ruleH, F.scrollW = 12, 6, 9, 17   -- (17: the game's scrollbar, ISScrollBar)
F.maxW, F.minH, F.marginW, F.marginH = 960, 640, 40, 80   -- (§3.1: 960 x 640 on the game's smallest screen, 1280 x 720)

-- Every height the window uses, from the three font heights (the game's font size option scales them).
function F.metrics()
    local s, md, l = F.fontH(UIFont.Small), F.fontH(UIFont.Medium), F.fontH(UIFont.Large)
    local m = { small = s, medium = md, large = l, pad = F.pad, gap = F.gap }
    m.btn = math.max(24, s + 8)            -- buttons and combos
    m.title = math.max(16, s + 1)          -- (ISCollapsableWindow:titleBarHeight)
    m.header = math.max(54, l + 20)        -- the name and chips under the title bar
    m.line = s + 4                         -- a text row of the person panel
    m.head = md + 10                       -- its first row: name, pill, health
    m.needs = s + 8                        -- a row of two need bars
    m.personRow = math.max(30, s + 14)     -- a row of the People list
    m.standingRow, m.missionRow, m.newsRow = s + 24, md + s + 18, 2 * s + 10
    m.today = s + 10                       -- the person panel's TODAY row (three cells in boxes)
    m.foot = F.pad                         -- under Refresh (the resize strip runs along there: Refresh sits over its left part)
    m.chrome = m.title + m.header + m.btn + F.pad + m.foot   -- everything around a section's own area (the side menu has no tab strip)
    return m
end

-- The window's size: as wide as 960 and as tall as its content asks, inside the screen with a margin.
function F.size(screenW, screenH, content)
    local px = J.Chrome15.px   -- (A-Life 1.5: its text scale widens the window as it does its own)
    local w = math.min((tonumber(screenW) or 1280) - F.marginW, px(F.maxW))
    local h = math.min((tonumber(screenH) or 720) - F.marginH, math.max(px(F.minH), tonumber(content) or 0))
    return math.floor(w), math.floor(h)
end

-- Lay controls out left to right by their own widths, each group starting a new row and wrapping when a row is full.
-- groups: lists of { w = width, right = true (pushed to its row's right edge when it ends the row), ... }.
-- Returns the placed items ({ item, x, y, w }) and the height used.
function F.flow(groups, width, rowH, gap)
    gap = gap or F.gap
    local out, y, row = {}, 0, {}
    local function close()
        local last = row[#row]
        if last ~= nil and last.item.right then last.x = math.max(last.x, width - last.w) end
        row = {}
    end
    local any = false
    for _, group in ipairs(groups) do
        if #group > 0 then
            if any then y = y + rowH + gap end
            any = true
            local x = 0
            for _, item in ipairs(group) do
                local w = math.min(math.floor(tonumber(item.w) or 0), width)
                if x > 0 and x + w > width then
                    close()
                    x, y = 0, y + rowH + gap
                end
                local placed = { item = item, x = x, y = y, w = w }
                out[#out + 1], row[#row + 1] = placed, placed
                x = x + w + gap
            end
            close()
        end
    end
    return out, any and (y + rowH) or 0
end

-- A text as lines no wider than maxW. Parts joined with "  |  " stay whole when they fit a line (a line never ends on
-- the bar); a part that is too wide is broken at its spaces (a single word that is too wide stays whole: it is cut when
-- drawn).
function F.wrap(text, font, maxW)
    text = tostring(text or "")
    if maxW <= 0 or F.textW(font, text) <= maxW then return { text } end
    local lines, line = {}, ""
    local function push()
        if line ~= "" then lines[#lines + 1] = line end
        line = ""
    end
    local from = 1
    while from <= #text + 1 do
        local a, b = string.find(text, SEP, from, true)
        local part = string.sub(text, from, (a or (#text + 1)) - 1)
        from = (b or #text) + 1
        if a == nil then from = #text + 2 end
        local joined = line == "" and part or (line .. SEP .. part)
        if F.textW(font, joined) <= maxW then
            line = joined
        else
            push()
            if F.textW(font, part) <= maxW then
                line = part
            else
                for word in string.gmatch(part, "%S+") do
                    local try = line == "" and word or (line .. " " .. word)
                    if line ~= "" and F.textW(font, try) > maxW then
                        push()
                        line = word
                    else
                        line = try
                    end
                end
            end
        end
    end
    push()
    if #lines == 0 then lines[1] = text end
    return lines
end

-- A number as people read it: whole when it is whole, else to a tenth.
function F.num(n)
    n = tonumber(n) or 0
    if n == math.floor(n) then return string.format("%d", n) end
    return string.format("%.1f", n)
end

-- An item's name in this player's game (the server's name is English on a dedicated server), else the fallback, else
-- the type without its module.
F.names = {}
function F.itemName(fullType, fallback)
    if type(fullType) ~= "string" or fullType == "" then return tostring(fallback or "?") end
    local known = F.names[fullType]
    if known ~= nil then return known end
    if type(getItemNameFromFullType) == "function" then
        local ok, name = pcall(getItemNameFromFullType, fullType)
        if ok and type(name) == "string" and name ~= "" and name ~= fullType then
            F.names[fullType] = name
            return name
        end
    end
    if fallback ~= nil then return tostring(fallback) end
    return (string.gsub(fullType, "^[^.]*%.", ""))
end

-- "counted 2 h ago" / "counted just now" (a store's count keeps its last reading while its tile is unloaded).
function F.counted(ageH)
    local age = tonumber(ageH)
    if age == nil then return nil end
    if age < 1 then return J.t("IGUI_ALJ_Faction_CountedNow") end
    return J.t("IGUI_ALJ_Faction_Counted", math.floor(age))
end

-- ---------------------------------------------------------------- a person: the pill
-- The report's state code (FactionPage.lua P.states) as the pill's colour; its text is IGUI_ALJ_FactionPage_State_<code>.
F.stateColors = { away = "blue", escort = "purple", follow = "purple", wait = "purple", patrol = "blue", heading = "blue", mission = "blue",
    alert = "orange", body = "yellow", fetch = "yellow", cleanup = "yellow", train = "purple", work = "yellow", relief = "green",
    guard = "green", walking = "yellow", grieve = "grey", sleep = "blue", meal = "grey", relax = "grey", smoke = "grey", read = "grey",
    exercise = "grey", rest = "grey", trade = "yellow", companion = "purple" }

-- A person's status pill: text, colour. From the state code; a row without one (an older server) by the words of
-- post / where, as before.
function F.status(p)
    local color = type(p.state) == "string" and F.stateColors[p.state] or nil
    if color ~= nil then return J.t("IGUI_ALJ_FactionPage_State_" .. p.state), C[color] end
    local where = tostring(p.where or "")
    if p.away or string.sub(where, 1, 4) == "away" then return J.t("IGUI_ALJ_Faction_Status_Away"), C.blue end
    if where == "escorting" then return J.t("IGUI_ALJ_Faction_Status_Escorting"), C.purple end
    if string.sub(where, 1, 11) == "heading out" then return J.t("IGUI_ALJ_Faction_Status_HeadingOut"), C.blue end
    if where == "on the way" then return J.t("IGUI_ALJ_Faction_Status_OnTheWay"), C.yellow end
    if p.post and string.sub(p.post, 1, 5) == "guard" then return J.t("IGUI_ALJ_Faction_Status_OnGuard"), C.green end
    if p.post and string.sub(p.post, 1, 7) == "working" then return J.t("IGUI_ALJ_Faction_Status_Working"), C.yellow end
    if p.post == "training" then return J.t("IGUI_ALJ_Faction_Status_Training"), C.purple end
    return J.t("IGUI_ALJ_Faction_Status_OffDuty"), C.grey
end

-- On a mission (docs/schedule.md §2A.5, S17b): away as a snapshot (p.away: the record is gone while the party is out), or
-- still a record with the mission's id while they walk out, patrol an area or escort you. The schedule holds both alike.
function F.onMission(p)
    return type(p) == "table" and (p.away == true or p.missionId ~= nil)
end

-- The Schedule tab's Now column (§3.2: the task line they have on the People tab): { text, color, why (the hover) }.
-- Someone on a mission reads "(away)" after their state ("Heading out (away)"; a party off the map is plainly "Away"),
-- and ", due 22:00" when the report knows the clock they are due home by (p.due, Missions.dueBy); the hover says where
-- they are and "due back about 22:00" in full, which the column is too narrow for.
function F.nowCell(p)
    local text, color = F.status(p)
    if not F.onMission(p) then return { text = text, color = color } end
    if p.state ~= "away" and not p.away then text = J.t("IGUI_ALJ_Roster_CellAway", text) end
    local where = J.shown(p.whereText)   -- (the server sends keys: J.shown)
    local why = type(where) == "string" and where ~= "" and where or text
    if type(p.due) == "string" then
        text = J.t("IGUI_ALJ_Roster_NowDue", text, p.due)
        why = J.t("IGUI_ALJ_Roster_NowDueTip", why, p.due)
    end
    return { text = text, color = color, why = why }
end

-- ---------------------------------------------------------------- a person: needs attention
-- What the list's "!" and the "Needs attention" filter mean (codes; texts IGUI_ALJ_Person_Attn_<code>). Nobody away:
-- there is nothing to do for them from here.
F.attn = { health = 35, hunger = 80, thirst = 80, tired = 90 }
F.attnCodes = { "bitten", "hurt", "hungry", "thirsty", "tired", "rounds", "unarmed", "notrain" }

-- Nothing to fight with, as far as the report knows: no weapon from us, none of their own, and empty hands.
function F.unarmed(p)
    local kit = type(p.kit) == "table" and p.kit or nil
    if p.weapon ~= nil or (type(p.own) == "table" and #p.own > 0) then return false end
    if kit == nil then return true end
    return kit.hand == nil and (type(kit.own) ~= "table" or #kit.own == 0)
end

function F.attention(p)
    local out = {}
    if type(p) ~= "table" or p.away then return out end
    if p.bitten then out[#out + 1] = "bitten" end
    if tonumber(p.health) ~= nil and tonumber(p.health) < F.attn.health then out[#out + 1] = "hurt" end
    local needs = type(p.needs) == "table" and p.needs or {}
    if (tonumber(needs.h) or 0) >= F.attn.hunger then out[#out + 1] = "hungry" end
    if (tonumber(needs.t) or 0) >= F.attn.thirst then out[#out + 1] = "thirsty" end
    if (tonumber(needs.f) or 0) >= F.attn.tired then out[#out + 1] = "tired" end
    local kit = type(p.kit) == "table" and p.kit or nil
    if kit ~= nil and kit.gun == true and kit.inf ~= true and kit.src ~= "plan" and kit.loaded ~= nil
        and (tonumber(kit.loaded) or 0) + (tonumber(kit.reserve) or 0) <= 0 then
        out[#out + 1] = "rounds"
    end
    if F.unarmed(p) then out[#out + 1] = "unarmed" end
    if p.trainNoShift == true then out[#out + 1] = "notrain" end   -- (docs/schedule.md §2.11: training with no Train cell, S16)
    return out
end

function F.attentionText(codes)
    local words = {}
    for _, code in ipairs(codes) do words[#words + 1] = J.t("IGUI_ALJ_Person_Attn_" .. code) end
    return table.concat(words, ", ")
end

-- Does the People list show them under this filter ("all", "here", "away", "attention")? Here and away as the header's
-- pills and the base card count them (S17b): someone on a mission is away from the minute they are sent (F.onMission), a
-- party still walking out included.
F.filters = { "all", "here", "away", "attention" }
function F.passes(p, who)
    if who == "here" then return not F.onMission(p) end
    if who == "away" then return F.onMission(p) end
    if who == "attention" then return #F.attention(p) > 0 end
    return true
end

-- ---------------------------------------------------------------- a person: the panel
F.needOrder = { "h", "t", "f", "s" }   -- hunger, thirst, tiredness, stress (IGUI_ALJ_Person_Need_<k>)
F.watchKeys = { day = "IGUI_ALJ_Shifts_Day", evening = "IGUI_ALJ_Shifts_Evening", night = "IGUI_ALJ_Shifts_Night" }

-- A need's bar colour: all four are worse the higher they are.
function F.needColor(value)
    value = tonumber(value) or 0
    if value >= 75 then return C.red elseif value >= 50 then return C.yellow end
    return C.green
end

-- The base card's row for a calibre (the loose round's type), or nil: no gun of the crew at home takes it.
function F.calRow(base, cal)
    if cal == nil or type(base) ~= "table" or type(base.ammo) ~= "table" then return nil end
    for _, a in ipairs(base.ammo) do if a.t == cal then return a end end
    return nil
end

-- "9mm Rounds in the stores: 45" ("?" while a store isn't counted), and the row; nil when the base's card has no row
-- for the calibre or the base has no Ammo or Weapons store at all (the armory arms them: nothing to count).
function F.inStores(base, cal)
    local a = F.calRow(base, cal)
    if a == nil or (tonumber(base.ammoStores) or 0) == 0 then return nil end
    return J.t("IGUI_ALJ_Person_InStores", F.itemName(a.t, a.name), a.stores ~= nil and tostring(a.stores) or "?"), a
end

-- How old the reading of the rounds on them is: "seen 1 min ago" for their own machine's report, "as last saved" for
-- what A-Life saved when they left the screen, "as of leaving" for someone away.
function F.kitAge(p, kit)
    if kit.src == "live" then
        local age = tonumber(kit.ageMin) or 0
        if age < 1 then return J.t("IGUI_ALJ_Person_SeenNow") end
        if age < 90 then return J.t("IGUI_ALJ_Person_Seen", math.floor(age)) end
        return J.t("IGUI_ALJ_Person_SeenH", math.floor(age / 60))
    end
    if p.away then return J.t("IGUI_ALJ_Person_Left") end
    return J.t("IGUI_ALJ_Person_Saved")
end

-- The weapon block: { { text, right, color } }. In hand and whose it is; the rounds on them and how old that reading is;
-- that calibre in the base's stores and how old that count is; what else they carry, each with its calibre's count.
function F.kitLines(p, base)
    local out = {}
    local kit = type(p.kit) == "table" and p.kit or nil
    local getting = p.loadout ~= nil and p.loadout ~= p.weapon and J.t("IGUI_ALJ_Faction_Getting", F.itemName(p.loadout)) or ""
    local others = {}
    if kit == nil then
        -- nothing known of their hands: the weapon from us, their own by their profile
        if p.weapon ~= nil then out[#out + 1] = { text = J.t("IGUI_ALJ_Person_Given", F.itemName(p.weapon)) .. getting }
        elseif type(p.own) ~= "table" or #p.own == 0 then out[#out + 1] = { text = J.t("IGUI_ALJ_Person_NoWeapon") .. getting, color = C.orange } end
        for _, t in ipairs(type(p.own) == "table" and p.own or {}) do others[#others + 1] = F.itemName(t) end
        if #others > 0 then
            out[#out + 1] = { text = J.t(#out == 0 and "IGUI_ALJ_Person_Carries" or "IGUI_ALJ_Person_AlsoCarries", table.concat(others, "; "))
                .. (#out == 0 and getting or "") }
        end
        return out
    end
    if kit.src == "plan" then
        out[#out + 1] = { text = J.t("IGUI_ALJ_Person_Given", F.itemName(kit.hand)) .. getting }
    elseif kit.hand == nil then
        out[#out + 1] = { text = J.t("IGUI_ALJ_Person_EmptyHands") .. getting, color = F.unarmed(p) and C.orange or nil }
    else
        -- (kit.ours: the server says so - someone away has no weapon field; p.weapon: a server without it)
        local ours = kit.ours == true or kit.hand == p.weapon
        out[#out + 1] = { text = J.t("IGUI_ALJ_Person_InHand", F.itemName(kit.hand),
            J.t(ours and "IGUI_ALJ_Person_Ours" or "IGUI_ALJ_Person_Theirs")) .. getting }
    end
    if kit.gun == true then
        if kit.src == "plan" then
            out[#out + 1] = { text = J.t("IGUI_ALJ_Person_RoundsUnknown"), color = C.grey }
        elseif kit.inf == true then
            out[#out + 1] = { text = J.t("IGUI_ALJ_Person_RoundsInf"), right = F.kitAge(p, kit) }
        else
            local loaded, reserve = math.floor(tonumber(kit.loaded) or 0), tonumber(kit.reserve)
            local text = reserve ~= nil and J.t("IGUI_ALJ_Person_Rounds", loaded, math.floor(reserve)) or J.t("IGUI_ALJ_Person_RoundsLoaded", loaded)
            out[#out + 1] = { text = text, right = F.kitAge(p, kit), color = loaded + (reserve or 0) <= 0 and C.orange or nil }
        end
    end
    local stores, row
    if kit.gun == true then stores, row = F.inStores(base, kit.cal) end   -- (holding a melee weapon: their gun's count is with the gun, below)
    if stores ~= nil then
        out[#out + 1] = { text = stores, right = row.stores ~= nil and F.counted(row.ageH) or nil, color = row.stores == 0 and C.red or nil }
    end
    for _, o in ipairs(type(kit.own) == "table" and kit.own or {}) do
        local name = F.itemName(o.t)
        if o.ours then name = J.t("IGUI_ALJ_Person_CarriesOurs", name) end
        local count = F.inStores(base, o.cal)
        others[#others + 1] = count ~= nil and J.t("IGUI_ALJ_Person_CarriesCal", name, count) or name
    end
    -- (kit.ownSrc "saved": on screen with no list from their own machine, so it is what A-Life last saved, and says so)
    if #others > 0 then
        out[#out + 1] = { text = J.t("IGUI_ALJ_Person_AlsoCarries", table.concat(others, "; ")),
            right = kit.ownSrc == "saved" and J.t("IGUI_ALJ_Person_Saved") or nil }
    end
    return out
end

-- Today's duty, in one line: training, a job, or guard duty with their pinned post and their watch. (The schedule's
-- three shifts take this row's place when the engine is built.)
function F.dutyText(p, base)
    local parts = {}
    local shifts = type(base) == "table" and type(base.shifts) == "table" and base.shifts or nil
    if type(p.training) == "table" then
        local t = p.training
        parts[#parts + 1] = J.t("IGUI_ALJ_Faction_TrainingAs", J.shown(t.name) or "", string.format("%d%%", tonumber(t.pct) or 0),
            t.teacher and J.t("IGUI_ALJ_Faction_WithTeacher") or "")
        if tonumber(t.hoursLeft) ~= nil then parts[#parts + 1] = J.t("IGUI_ALJ_Person_HoursLeft", math.floor(t.hoursLeft)) end
        if p.trainNoShift == true then parts[#parts + 1] = J.t("IGUI_ALJ_Person_TrainNoShift") end
    elseif p.jobName ~= nil then
        parts[#parts + 1] = J.t("IGUI_ALJ_Faction_Job", J.shown(p.jobName))
        if p.toolWhy ~= nil then parts[#parts + 1] = J.shown(p.toolWhy) end
    else
        local label = p.pin ~= nil and type(base) == "table" and type(base.postLabels) == "table" and J.shown(base.postLabels[p.pin]) or nil
        if p.pin ~= nil then parts[#parts + 1] = J.t("IGUI_ALJ_Person_Pinned", tostring(label or J.t("IGUI_ALJ_Faction_GuardPostN", p.pin)))
        else parts[#parts + 1] = J.t("IGUI_ALJ_Person_AnyPost") end
    end
    -- (the report names the watch they would be dealt even where clock watches don't run: said only where they do)
    if shifts ~= nil and shifts.clock == true and p.watch ~= nil and F.watchKeys[p.watch] then
        local picked = p.shift ~= nil and p.shift ~= "auto"
        parts[#parts + 1] = J.t(picked and "IGUI_ALJ_Person_WatchPicked" or "IGUI_ALJ_Person_Watch", J.t(F.watchKeys[p.watch]))
    elseif shifts ~= nil and shifts.mode == "tiredness" and type(p.training) ~= "table" and p.jobName == nil then
        parts[#parts + 1] = J.t("IGUI_ALJ_Faction_WatchTiredness")
    end
    return table.concat(parts, SEP)
end

-- Where their food comes from: residents carry none. Days left only while the crew eats supplies.
function F.foodText(base, report)
    local food = type(base) == "table" and type(base.food) == "table" and base.food or nil
    local eats = food ~= nil and food.eats == true or (food == nil and type(report) == "table" and report.foodOn == true)
    if not eats then return J.t("IGUI_ALJ_Person_FoodFree") end
    if food ~= nil and tonumber(food.days) ~= nil then return J.t("IGUI_ALJ_Person_FoodBase", F.num(food.days)) end
    return J.t("IGUI_ALJ_Person_FoodBaseNoDays")
end

-- ---------------------------------------------------------------- the schedule (docs/schedule.md §3.2, §3.3; S15a)
-- The grid's data: a person's three cells (F.cell), the Role column (F.roleCell), the Posts rows (F.coverCell), the rows of
-- the one list (F.scheduleRows) and the two lines of the banner (F.scheduleLines); the columns and the section's layout
-- are FactionSchedule.lua's. Everything is read off the report: a person's `roster` / `role` / `locked` / `roleNote`, the
-- base's `cover` / `gaps` / `need` / `doubles` / `kept` / `noSchedule` / `auto` / `mode` (FactionPage.lua). The shared rules
-- (RosterRules.lua) read a row the server's way: a post is a tile, found among the base's `postTiles`.
F.kindColors = { sleep = "blue", guard = "green", work = "yellow", train = "purple", free = "grey", trip = "orange" }
F.shiftKeys = F.watchKeys
F.byShiftKeys = { day = "IGUI_ALJ_Roster_ByDay", evening = "IGUI_ALJ_Roster_ByEvening", night = "IGUI_ALJ_Roster_ByNight" }
F.roleKeys = { all = "IGUI_ALJ_Roster_Role_all", sentry = "IGUI_ALJ_Roster_Role_sentry", scavenger = "IGUI_ALJ_Roster_Role_scavenger",
    worker = "IGUI_ALJ_Roster_Role_worker", locked = "IGUI_ALJ_Roster_Role_locked", none = "IGUI_ALJ_Roster_Role_none" }
F.roleWhyKeys = { no_post = "IGUI_ALJ_Roster_RoleWhyNoPost", no_store = "IGUI_ALJ_Roster_RoleWhyNoStore",
    no_dropbox = "IGUI_ALJ_Roster_RoleWhyNoDropbox", no_food_store = "IGUI_ALJ_Roster_RoleWhyNoFoodStore", trips_off = "IGUI_ALJ_Roster_RoleWhyTripsOff",
    kept = "IGUI_ALJ_Roster_RoleWhyKept", keep_home = "IGUI_ALJ_Roster_RoleWhyKeepHome", pending = "IGUI_ALJ_Roster_RoleWhyPending",
    training = "IGUI_ALJ_Roster_RoleWhyTraining", on_watch = "IGUI_ALJ_Roster_RoleWhyOnWatch" }
F.tripKeys = { scavenge = "IGUI_ALJ_Roster_Trip_scavenge", patrol = "IGUI_ALJ_Roster_Trip_patrol", patrolArea = "IGUI_ALJ_Roster_Trip_patrolArea" }
-- a Posts cell's tail by how they hold the post (Roster.coverage's how); "named" has none
F.howKeys = { any = "IGUI_ALJ_Roster_CellAny", handover = "IGUI_ALJ_Roster_CellHandover", stays = "IGUI_ALJ_Roster_CellStays",
    sub = "IGUI_ALJ_Roster_CellSub", early = "IGUI_ALJ_Roster_CellEarly", away = "IGUI_ALJ_Roster_CellAway", auto = "IGUI_ALJ_Roster_CellAuto" }
F.staysHours = 2   -- (decision 2's overtime: a guard with no relief stays on 2 h at most, Shifts.lua)
F.defaultRow = { day = { k = "free" }, evening = { k = "free" }, night = { k = "sleep" } }   -- (no row: off duty, decision 24)

local function RR() return J.RosterRules end

-- Some base of the report is on the schedule (the mode is per base: the People tab needs Apply / Undo for the Today cells
-- then), and some base goes by tiredness or has shifts off (it needs Guard post..., Job... and Shift...).
function F.scheduleWorld(report)
    for _, b in ipairs(type(report) == "table" and type(report.bases) == "table" and report.bases or {}) do
        if b.mode == "schedule" then return true end
    end
    return false
end
function F.tirednessBase(report)
    for _, b in ipairs(type(report) == "table" and type(report.bases) == "table" and report.bases or {}) do
        if b.mode ~= "schedule" then return true end
    end
    return false
end

-- The Shifts by button's title for a base: what it is on now (a click sends the other mode, W.onModeSwitch); short: the
-- mode alone, for a top row with no room for "Shifts by:". nil with the master switch off (the button is hidden: the mode
-- decides nothing).
function F.modeTitle(b, short)
    if type(b) ~= "table" or b.mode == "off" or b.mode == nil then return nil end
    if short then return J.t(b.mode == "schedule" and "IGUI_ALJ_Roster_ModeSchedule" or "IGUI_ALJ_Roster_ModeTiredness") end
    return J.t(b.mode == "schedule" and "IGUI_ALJ_Roster_HeadModeSchedule" or "IGUI_ALJ_Roster_HeadModeTiredness")
end

-- The schedule runs for them: the base's mode says so (an older server: their kind now is set).
function F.onSchedule(p, base)
    if type(base) == "table" and base.mode ~= nil then return base.mode == "schedule" end
    return type(p) == "table" and p.now ~= nil
end

function F.jobName(report, id)
    for _, job in ipairs(type(report) == "table" and type(report.jobs) == "table" and report.jobs or {}) do
        if job.id == id then return J.shown(job.name) end
    end
    return tostring(id)
end

-- A post's short name for a cell: its own name, else "Post N".
function F.postShort(base, i)
    local short = type(base) == "table" and type(base.postShort) == "table" and base.postShort[i] or nil
    if type(short) == "string" and short ~= "" then return short end
    return J.t("IGUI_ALJ_Roster_CellPostN", tostring(i))
end

-- Which post of the base a cell's tile is (RosterRules.postIndex over the report's postTiles), or nil: any post, or gone.
function F.postIndexOf(base, post)
    local rr = RR()
    if rr == nil or type(base) ~= "table" then return nil end
    return rr.postIndex(base.postTiles, post)
end

function F.nameOf(base, uid)
    for _, p in ipairs(type(base) == "table" and type(base.people) == "table" and base.people or {}) do
        if p.uid == uid then return tostring(p.name or uid) end
    end
    return tostring(uid)
end

-- "Ben", "Ben and Cho", "Ben, Cho and Dee".
function F.nameList(list)
    if #list == 0 then return "" end
    if #list == 1 then return tostring(list[1]) end
    local head = {}
    for i = 1, #list - 1 do head[i] = tostring(list[i]) end
    return J.t("IGUI_ALJ_Roster_And", table.concat(head, ", "), tostring(list[#list]))
end

-- One cell of a row, as the grid and the TODAY row show it: { text, color, kind, dim (no row: the default they live by),
-- why (the hover) }. roster: their row or nil; shift: day / evening / night. A Trip cell with Residents_Routines off
-- (report.routinesOn == false: nothing fires, it counts as Free, §2.12) is greyed and dimmed, the reason on its hover.
function F.cell(roster, shift, base, report)
    local row = type(roster) == "table" and roster or F.defaultRow
    local c = type(row[shift]) == "table" and row[shift] or nil
    local k = c and c.k or "free"
    local out = { kind = k, color = C[F.kindColors[k] or "grey"], dim = type(roster) ~= "table" or nil }
    if k == "guard" then
        local i = F.postIndexOf(base, c.post)
        out.post = i
        out.text = J.t("IGUI_ALJ_Roster_CellGuard", i and F.postShort(base, i) or J.t("IGUI_ALJ_Roster_CellAnyPost"))
    elseif k == "work" then
        out.text = J.t("IGUI_ALJ_Roster_CellWork", F.jobName(report, c.job))
    elseif k == "trip" then
        local rr = RR()
        local name = J.t(F.tripKeys[c.trip] or "IGUI_ALJ_Roster_Kind_trip")
        local first = rr and rr.tripStart(row, shift) or shift
        local nxt = rr and rr.nextShift(shift) or nil
        local after = nxt and type(row[nxt]) == "table" and row[nxt].k == "trip" and row[nxt].trip == c.trip
        if first == shift and after then out.text = J.t("IGUI_ALJ_Roster_CellTrip1", name)
        elseif first ~= shift then out.text = J.t("IGUI_ALJ_Roster_CellTrip2", name)
        else out.text = name end
        if type(report) == "table" and report.routinesOn == false then
            out.color, out.dim, out.why = C.grey, true, J.t("IGUI_ALJ_Roster_MenuTripsOff")
        end
    else
        out.text = J.t("IGUI_ALJ_Roster_Kind_" .. tostring(k))
    end
    return out
end

-- The Role column: { text, color, bang (the base could not give the role what it asks), why (the hover text) }. A Worker
-- shows the job; a row a player made reads Locked; no row, "no schedule".
function F.roleCell(p, report)
    local out = {}
    if type(p.roster) ~= "table" then out.text, out.color = J.t(F.roleKeys.none), C.dim
    elseif p.locked == true then out.text, out.color = J.t(F.roleKeys.locked), C.text
    else
        local role = type(p.role) == "table" and p.role or nil
        local k = role and role.k or "all"
        if k == "worker" then out.text = p.jobName ~= nil and J.shown(p.jobName) or F.jobName(report, role.job) end
        out.text = out.text or J.t(F.roleKeys[k] or F.roleKeys.all)
        out.color = C.grey
    end
    if type(p.roleNote) == "string" and F.roleWhyKeys[p.roleNote] then out.bang, out.why = true, J.t(F.roleWhyKeys[p.roleNote]) end
    return out
end

-- A Posts cell from Roster.coverage: { text, color, bad }. false: nobody; { uid, how }: the name with how they hold it.
function F.coverCell(cell, base)
    if type(cell) ~= "table" then return { text = J.t("IGUI_ALJ_Roster_CellNobody"), color = C.red, bad = true } end
    local name = F.nameOf(base, cell.uid)
    local how = cell.how
    if how == "named" or how == nil then return { text = name, color = C.text } end
    if how == "stays" then return { text = J.t("IGUI_ALJ_Roster_CellStays", name, F.staysHours), color = C.yellow } end
    local key = F.howKeys[how]
    return { text = key and J.t(key, name) or name, color = how == "away" and C.dim or C.grey }
end

-- "Day (06-14)"
function F.shiftHead(s)
    local rr = RR()
    local h = rr and rr.hours[s] or nil
    if h == nil then return J.t(F.shiftKeys[s] or "IGUI_ALJ_Shifts_Auto") end
    return J.t("IGUI_ALJ_Faction_ShiftWatch", J.t(F.shiftKeys[s]), string.format("%02d", h.from), string.format("%02d", h.to))
end

-- The shift on at this base: the engine's (cover.now, laid over by each pulse), else the clock's. A cover from before a
-- shift edge (its hour, cover.h, in another shift than the clock's) is stale: the clock's then, until the pulse says.
function F.shiftNow(base, tod)
    local cover = type(base) == "table" and type(base.cover) == "table" and base.cover or nil
    local rr = RR()
    local clock = rr and rr.shiftAt(tonumber(tod) or 0) or "day"
    if cover ~= nil and cover.now ~= nil then
        local h = tonumber(cover.h)
        if h == nil or tod == nil or rr == nil or rr.shiftAt(J.mod(h, 24)) == clock then return cover.now end
    end
    return clock
end

-- The person panel's TODAY cells: { { shift, hours ("06"), text, color, now, draft (changed, not sent), err, why } x 3 }.
-- d: their draft (F.draftMarks), whose row is shown in place of the server's.
function F.todayCells(p, base, report, d)
    local out, now = {}, F.shiftNow(base, J.timeOfDay())
    local rr = RR()
    local row = type(d) == "table" and d.row or p.roster
    for _, s in ipairs(rr and rr.shifts or { "day", "evening", "night" }) do
        local cell = F.cell(row, s, base, report)
        cell.shift, cell.hours, cell.now = s, string.format("%02d", rr and rr.hours[s].from or 0), (s == now) or nil
        if type(d) == "table" then F.markCell(cell, s, p, d) end
        out[#out + 1] = cell
    end
    return out
end

-- The grid's rows for one base, top to bottom (one list, §3.2):
--   { k = "person", uid, name, away, cells = { day, evening, night (F.cell) }, role (F.roleCell), now = { text, color, why } (F.nowCell) }
--   { k = "divider", text }                              the "Posts" line (with posts, on the schedule)
--   { k = "post", i, label, cells = { ... (F.coverCell) } }
--   { k = "summary", label, cells = { day = { text } ... } }   asleep / free per shift (and in the shift on, how many are away)
-- Someone on a mission (F.onMission, S17b) has their row and their own cells like anyone (a held row is theirs, §2A.5),
-- the name dimmed, and "(away)" with the clock they are due home in the Now column (F.nowCell).
-- At a base by tiredness there is one Duty cell per person in place of the three shifts (their pin, job or training, as
-- the People tab's DUTY line reads) and there are no Posts rows. drafts: this base's drafts by uid (S15b,
-- W.draft[baseId]): a drafted row shows its draft's cells with the marks (F.markCell) and reads Locked.
function F.scheduleRows(base, report, drafts)
    local rows = {}
    local rr = RR()
    local shifts = rr and rr.shifts or { "day", "evening", "night" }
    local schedule = type(base) == "table" and base.mode == "schedule"
    for _, p in ipairs(type(base) == "table" and type(base.people) == "table" and base.people or {}) do
        local row = { k = "person", uid = p.uid, name = tostring(p.name or "?"), away = F.onMission(p), cells = {}, p = p }
        local d = schedule and type(drafts) == "table" and drafts[p.uid] or nil
        if schedule then
            for _, s in ipairs(shifts) do
                row.cells[s] = F.cell(d and d.row or p.roster, s, base, report)
                if d ~= nil then F.markCell(row.cells[s], s, p, d) end
            end
        else
            row.cells.duty = { text = F.dutyText(p, base), color = C.grey, kind = "none", dim = F.onMission(p) }
        end
        if schedule then row.role = F.roleCell(p, report) end
        if d ~= nil then
            row.role = { text = J.t(F.roleKeys.locked), color = C.text }   -- (any edit locks the row, §2A.2)
            row.draft = F.draftMarks(p, d)
        end
        row.now = F.nowCell(p)
        rows[#rows + 1] = row
    end
    local cover = schedule and type(base.cover) == "table" and base.cover or nil
    if cover ~= nil then
        local labels = type(base.postLabels) == "table" and base.postLabels or {}
        if #labels > 0 then
            rows[#rows + 1] = { k = "divider", text = J.t("IGUI_ALJ_Roster_HeadPosts") }
            for i, label in ipairs(labels) do
                local row = { k = "post", i = i, label = J.shown(label) or "", cells = {} }
                for _, s in ipairs(shifts) do
                    local shift = type(cover[s]) == "table" and cover[s] or nil
                    row.cells[s] = F.coverCell(shift and type(shift.posts) == "table" and shift.posts[i] or false, base)
                end
                rows[#rows + 1] = row
            end
        end
        local row = { k = "summary", label = J.t("IGUI_ALJ_Roster_HeadAsleepFree"), cells = {} }
        for _, s in ipairs(shifts) do
            local shift = type(cover[s]) == "table" and cover[s] or {}
            local asleep, free, away = tonumber(shift.asleep) or 0, tonumber(shift.free) or 0, tonumber(shift.away) or 0
            -- (S17b: the shift on also says how many are out on a mission - the counts are the people at home)
            local text = away > 0 and J.t("IGUI_ALJ_Roster_SummaryAway", asleep, free, away) or string.format("%d / %d", asleep, free)
            row.cells[s] = { text = text, color = C.grey }
        end
        rows[#rows + 1] = row
    end
    return rows
end

-- How many of each shift's cells among the people at home are Guard cells, per shift.
local function guardCount(base)
    local out = {}
    for _, p in ipairs(type(base.people) == "table" and base.people or {}) do
        if not F.onMission(p) and type(p.roster) == "table" then
            for s, c in pairs(p.roster) do
                if type(c) == "table" and c.k == "guard" then out[s] = (out[s] or 0) + 1 end
            end
        end
    end
    return out
end

-- More people on one trip starting in one shift than a party holds (§2.5, §2.12: "they leave as parties of four"):
-- { { trip, shift, n, size } } in the order first met down the list, by the rows of the people at home (an area patrol
-- counted by area). Every `every` counts: two rhythms meet on some days.
function F.tripCrowds(base, report)
    local rr = RR()
    local size = type(report) == "table" and tonumber(report.party) or 4
    local out, count, order = {}, {}, {}
    if rr == nil or type(base) ~= "table" then return out end
    for _, p in ipairs(type(base.people) == "table" and base.people or {}) do
        local row = not F.onMission(p) and type(p.roster) == "table" and p.roster or nil
        for _, s in ipairs(row and rr.shifts or {}) do
            local c = row[s]
            if type(c) == "table" and c.k == "trip" and rr.tripStart(row, s) == s then
                local a = type(c.area) == "table" and c.area or nil
                local key = tostring(c.trip) .. ":" .. s .. (a and ("@" .. tostring(a.x1) .. "," .. tostring(a.y1) .. "," .. tostring(a.x2) .. "," .. tostring(a.y2)) or "")
                if count[key] == nil then
                    count[key] = { trip = c.trip, shift = s, n = 0, size = size }
                    order[#order + 1] = key
                end
                count[key].n = count[key].n + 1
            end
        end
    end
    for _, key in ipairs(order) do if count[key].n > size then out[#out + 1] = count[key] end end
    return out
end

-- The two lines under the grid (§2A.7, §2.5): { first = { text, color }, second = { text, color } or nil }. The first is the
-- gap line with the count of people needed, or "Every post is covered."; the second strings together whichever of the
-- other sentences apply. At a base by tiredness the first is the base card's Watch line (the posts manned now; nothing
-- with no posts) and the second says how tiredness shifts work and where the switch is; with shifts off, that.
function F.scheduleLines(base, report)
    local rr = RR()
    local shifts = rr and rr.shifts or { "day", "evening", "night" }
    if type(base) ~= "table" or base.mode ~= "schedule" then
        local watch, short = nil, false
        if type(base) == "table" then watch, short = F.watchLine(base) end
        local first = { text = watch or J.t("IGUI_ALJ_Roster_NeedNoPosts"), color = (watch ~= nil and short) and C.orange or C.grey }
        return { first = first, second = { text = J.t(type(base) == "table" and base.mode == "off" and "IGUI_ALJ_Roster_HintOff" or "IGUI_ALJ_Roster_HintTiredness"), color = C.grey } }
    end
    local posts = type(base.postLabels) == "table" and #base.postLabels or (tonumber(base.posts) or 0)
    local first
    if posts == 0 then
        first = { text = J.t("IGUI_ALJ_Roster_NeedNoPosts"), color = C.grey }
    else
        local gaps = type(base.gaps) == "table" and base.gaps or {}
        if #gaps == 0 then
            first = { text = J.t("IGUI_ALJ_Roster_NeedCovered"), color = C.green }
        else
            local distinct, n = {}, 0
            for _, g in ipairs(gaps) do if not distinct[g.post] then distinct[g.post], n = true, n + 1 end end
            local text
            if #gaps == 1 then text = J.t("IGUI_ALJ_Roster_NeedOne", F.postShort(base, gaps[1].post), J.t(F.byShiftKeys[gaps[1].shift] or "IGUI_ALJ_Roster_ByDay"))
            elseif n == 1 then text = J.t("IGUI_ALJ_Roster_NeedOnePost", F.postShort(base, gaps[1].post), #gaps)
            else text = J.t("IGUI_ALJ_Roster_NeedMany", n) end
            local need = type(base.need) == "table" and tonumber(base.need.people) or nil
            if need ~= nil and need > 0 then
                text = text .. " " .. (need == 1 and J.t("IGUI_ALJ_Roster_NeedPerson1") or J.t("IGUI_ALJ_Roster_NeedPeople", need))
            end
            first = { text = text, color = C.red }
        end
    end
    local parts = {}
    local function names(uids)
        local out = {}
        for _, uid in ipairs(type(uids) == "table" and uids or {}) do out[#out + 1] = F.nameOf(base, uid) end
        return out
    end
    local doubles = names(base.doubles)
    if #doubles == 1 then parts[#parts + 1] = J.t("IGUI_ALJ_Roster_NeedDouble1", doubles[1])
    elseif #doubles > 1 then parts[#parts + 1] = J.t("IGUI_ALJ_Roster_NeedDoubles", F.nameList(doubles)) end
    local kept = names(base.kept)
    if #kept == 1 then parts[#parts + 1] = J.t("IGUI_ALJ_Roster_NeedKept1", kept[1])
    elseif #kept > 1 then parts[#parts + 1] = J.t("IGUI_ALJ_Roster_NeedKept", F.nameList(kept)) end
    local people = type(base.people) == "table" and base.people or {}
    local onWatch, noTrain, daily, trips, anyGuard, keptHome = {}, {}, {}, false, false, {}
    for _, p in ipairs(people) do
        if p.roleNote == "on_watch" then onWatch[#onWatch + 1] = tostring(p.name or p.uid) end
        if p.roleNote == "keep_home" then keptHome[#keptHome + 1] = tostring(p.name or p.uid) end   -- (the report's kept are the posts')
        if p.trainNoShift == true then noTrain[#noTrain + 1] = tostring(p.name or p.uid) end
        for _, s in ipairs(shifts) do
            local c = type(p.roster) == "table" and p.roster[s] or nil
            if type(c) == "table" and c.k == "trip" then
                trips = true
                if (tonumber(c.every) or 1) == 1 and not F.onMission(p) then daily[p.uid] = tostring(p.name or p.uid) end
            end
            if type(c) == "table" and c.k == "guard" then anyGuard = true end
        end
    end
    if #keptHome == 1 then parts[#parts + 1] = J.t("IGUI_ALJ_Roster_NeedKeptHome1", keptHome[1])
    elseif #keptHome > 1 then parts[#parts + 1] = J.t("IGUI_ALJ_Roster_NeedKeptHome", F.nameList(keptHome)) end
    for _, name in ipairs(onWatch) do parts[#parts + 1] = J.t("IGUI_ALJ_Roster_NeedWorkerWatch", name) end
    local noSchedule = tonumber(base.noSchedule) or 0
    if noSchedule == 1 then
        local who
        for _, p in ipairs(people) do if who == nil and not F.onMission(p) and type(p.roster) ~= "table" then who = tostring(p.name or p.uid) end end
        parts[#parts + 1] = J.t("IGUI_ALJ_Roster_WarnNoSchedule1", tostring(who))
    elseif noSchedule > 1 then parts[#parts + 1] = J.t("IGUI_ALJ_Roster_WarnNoSchedule", noSchedule) end
    local cover = type(base.cover) == "table" and base.cover or nil
    local here = tonumber(base.here) or 0
    local guards = guardCount(base)
    for _, s in ipairs(shifts) do
        local shift = cover and type(cover[s]) == "table" and cover[s] or nil
        if shift ~= nil and here > 0 and (tonumber(shift.asleep) or 0) >= here then parts[#parts + 1] = J.t("IGUI_ALJ_Roster_WarnNobodyAwake", J.t(F.shiftKeys[s])) end
        if posts > 0 and (guards[s] or 0) > posts then parts[#parts + 1] = J.t("IGUI_ALJ_Roster_WarnSpareGuards", J.t(F.shiftKeys[s])) end
    end
    if posts == 0 and anyGuard then parts[#parts + 1] = J.t("IGUI_ALJ_Roster_WarnNoPosts") end
    for _, name in ipairs(noTrain) do parts[#parts + 1] = J.t("IGUI_ALJ_Roster_WarnNoTrain", name) end
    if trips and type(report) == "table" and report.routinesOn == false then parts[#parts + 1] = J.t("IGUI_ALJ_Roster_WarnTripsOff") end
    for _, w in ipairs(F.tripCrowds(base, report)) do parts[#parts + 1] = J.t("IGUI_ALJ_Roster_WarnTripParties", w.n, J.t(F.tripKeys[w.trip] or "IGUI_ALJ_Roster_Kind_trip"), w.size) end
    local dailyNames = {}
    for _, p in ipairs(people) do if daily[p.uid] then dailyNames[#dailyNames + 1] = daily[p.uid] end end
    if #dailyNames > 0 then parts[#parts + 1] = J.t("IGUI_ALJ_Roster_WarnTripDaily", F.nameList(dailyNames)) end
    local out = { first = first }
    if #parts > 0 then out.second = { text = table.concat(parts, " "), color = C.grey } end
    return out
end

-- The column under an x (in the list's own coordinates), or nil.
function F.columnAt(cols, x)
    for _, c in ipairs(cols) do
        if x >= c.x and x < c.x + c.w then return c.id end
    end
    return nil
end

-- ---------------------------------------------------------------- editing: drafts and the cell menu (docs/schedule.md §2.5, §3.2, §3.3; S15b)
-- A draft is one person's row as the player wants it, kept outside the list items (FactionWindow.lua W.draft[baseId][uid])
-- until Apply: d = { row = { day, evening, night } of cells as a client sends them, from = the server's row when the
-- edit began (a copy, or false with no row), moving = the last Apply found them mid-move (send again), err = { slot, k, a }
-- the last Apply refused this row for }. Everything here is pure: the window asks these and draws what they return.
F.draftMark = "IGUI_ALJ_Roster_CellMark"   -- (the "*" on a cell changed but not sent)

function F.copyCell(c)
    if type(c) ~= "table" then return { k = "free" } end
    local out = { k = c.k, job = c.job, trip = c.trip, every = c.every }
    if type(c.post) == "table" then out.post = { x = c.post.x, y = c.post.y, z = c.post.z or 0 } end
    if type(c.area) == "table" then out.area = { x1 = c.area.x1, y1 = c.area.y1, x2 = c.area.x2, y2 = c.area.y2 } end
    return out
end

-- A row's three cells as a client sends them (auto and v left out): a copy of theirs, or of the default row they live by
-- when they have none (decision 24: Free, Free, Sleep at night), so an edit starts from what the grid shows.
function F.rowCells(roster)
    local src = type(roster) == "table" and roster or F.defaultRow
    local out = {}
    for _, s in ipairs(RR() and RR().shifts or { "day", "evening", "night" }) do out[s] = F.copyCell(src[s]) end
    return out
end

-- The row with `cell` put in `shift` (and in the next shift too when `two`: Guard or Work for two shifts running, a trip of
-- two), keeping the row valid on the way to Apply (§2.5, S15b), so the menu can grey what the server would refuse:
--   Sleep  exactly one: picking Sleep turns the old Sleep cell into Free; giving the Sleep cell another kind moves Sleep
--          to the first Free cell in RosterRules.sleepOrder (night, day, evening), or is refused when no cell is Free
--   Trips  a trip picked on a later cell of a trip run replaces the run from its first shift (RosterRules.tripStart: a
--          pair's every or area is changed from either of its cells); a run the edit cuts too short (a pair left with one
--          shift) turns Free, as the Sleep rule moves Sleep; a run the edit makes too long (a Patrol next to a Patrol) is
--          refused with the server's reason (RosterRules.tripRunWhy)
-- Returns a new row, or nil and the reason (a RosterRules.whys code: "one_sleep", "trip_one", "trip_pair"); `row` is not
-- changed.
function F.draftCells(row, shift, cell, two)
    local rr = RR()
    local shifts = rr and rr.shifts or { "day", "evening", "night" }
    local out = {}
    for _, s in ipairs(shifts) do out[s] = F.copyCell(row and row[s]) end
    if rr ~= nil and type(cell) == "table" and cell.k == "trip" then shift = rr.tripStart(out, shift) or shift end
    local written = {}
    -- (the remnant of a run the edit cut short goes Free; the cells just written stay, for the check below to refuse)
    local function mend()
        if rr == nil then return end
        for _, run in ipairs(rr.tripRunsOf(out)) do
            if rr.tripRunWhy(run) == "trip_pair" then
                for _, s in ipairs(run.shifts) do if not written[s] then out[s] = { k = "free" } end end
            end
        end
    end
    local function put(s)
        if type(cell) ~= "table" or out[s] == nil then return false end
        if cell.k == "sleep" then
            for _, o in ipairs(shifts) do if o ~= s and out[o].k == "sleep" then out[o] = { k = "free" } end end
        elseif out[s].k == "sleep" then
            local to
            for _, o in ipairs(rr and rr.sleepOrder or { "night", "day", "evening" }) do
                if to == nil and o ~= s and out[o].k == "free" then to = o end
            end
            if to == nil then return false end
            out[to] = { k = "sleep" }
        end
        out[s] = F.copyCell(cell)
        written[s] = true
        mend()
        return true
    end
    if not put(shift) then return nil, "one_sleep" end
    if two and not put(rr and rr.nextShift(shift) or shift) then return nil, "one_sleep" end
    for _, run in ipairs(rr and rr.tripRunsOf(out) or {}) do
        local why = rr.tripRunWhy(run)
        if why ~= nil then return nil, why end
    end
    return out
end

-- Mark a drawn cell against the person's server row: draft (changed, not sent: the "*"), err / why (the last Apply named
-- this cell: red, with the reason).
function F.markCell(cell, s, p, d)
    local rr = RR()
    local server = type(p.roster) == "table" and p.roster[s] or nil
    if server == nil or rr == nil or not rr.sameCell(d.row[s], server) then cell.draft = true end
    if type(d.err) == "table" and (d.err.slot == s or (d.err.slot == nil and d.err.k == "sleep")) then
        cell.err = true
        cell.why = J.t(rr and rr.whyKeys[d.err.a] or "IGUI_ALJ_Residents_RosterInvalid")
    end
    return cell
end

-- Whether the server's row changed since the edit began: another player, or the base's deal (§3.2: the row is marked, and
-- Apply asks first).
function F.draftClash(p, d)
    local rr = RR()
    local now = type(p.roster) == "table" and p.roster or false
    if now == false or d.from == false then return now ~= d.from end
    return rr ~= nil and not rr.sameRow(now, d.from)
end

-- The row's marks for the grid: { unsent = true, moving, clash, err, why (the hover text) }.
function F.draftMarks(p, d)
    local out = { unsent = true, moving = d.moving == true or nil, clash = F.draftClash(p, d) or nil, err = type(d.err) == "table" or nil }
    if out.err then out.why = J.t(RR() and RR().whyKeys[d.err.a] or "IGUI_ALJ_Residents_RosterInvalid")
    elseif out.clash then out.why = J.t("IGUI_ALJ_Roster_HintClash")
    elseif out.moving then out.why = J.t("IGUI_ALJ_Roster_HintMoving")
    else out.why = J.t("IGUI_ALJ_Roster_HintUnsent") end
    return out
end

-- How many rows a base's drafts hold, and how many of them clash with the server's rows now.
function F.draftCount(drafts, base)
    local n, clashes = 0, 0
    local people = {}
    for _, p in ipairs(type(base) == "table" and type(base.people) == "table" and base.people or {}) do people[p.uid] = p end
    for uid, d in pairs(type(drafts) == "table" and drafts or {}) do
        n = n + 1
        if people[uid] ~= nil and F.draftClash(people[uid], d) then clashes = clashes + 1 end
    end
    return n, clashes
end

-- The rows of one Apply: { [uid] = row } (a copy of each draft's cells).
function F.draftPayload(drafts)
    local rows = {}
    for uid, d in pairs(type(drafts) == "table" and drafts or {}) do
        local row = {}
        for s, c in pairs(d.row) do row[s] = F.copyCell(c) end
        rows[uid] = row
    end
    return rows
end

-- Who names post i in that shift at this base, by their draft when they have one, else their row: a name, or nil.
function F.postHolder(base, drafts, i, shift, except)
    local tile = type(base.postTiles) == "table" and base.postTiles[i] or nil
    local rr = RR()
    if tile == nil or rr == nil then return nil end
    for _, o in ipairs(type(base.people) == "table" and base.people or {}) do
        if o.uid ~= except then
            local d = type(drafts) == "table" and drafts[o.uid] or nil
            local row = d and d.row or o.roster
            local c = type(row) == "table" and row[shift] or nil
            if type(c) == "table" and c.k == "guard" and rr.samePost(c.post, tile) then return tostring(o.name or o.uid) end
        end
    end
    return nil
end

-- Why a job can't run at this base, as text (the report's jobsOk: true, or the server's reason; a report without it reads
-- the materials store, as before jobs had needs of their own), or nil when it can.
function F.jobWhy(base, id)
    base = type(base) == "table" and base or {}
    local v = type(base.jobsOk) == "table" and base.jobsOk[id] or nil
    if v == true then return nil end
    if base.jobsOk == nil and base.materialStore == true then return nil end
    if base.jobsOk == nil or v == "no_material_store" then return J.t("IGUI_ALJ_Faction_NoMaterialsStore", tostring(base.name)) end
    local rr = RR()
    return J.t(rr and rr.whyKeys[v] or "IGUI_ALJ_Residents_UnknownJob")
end

-- A job's help with what it needs at this base (the report's jobNeeds: Manage.lua M.needsOf) under it, as tooltip text
-- (lines split by <LINE>): "Needs: an axe in
-- a Tools store, a woodlot, ..." and, when some are missing, "Missing: a woodlot". One the server couldn't look at (its
-- store not loaded) is only listed. Just the help without a list.
function F.jobTip(base, job)
    local help = J.shown(job.help)
    local needs = type(base) == "table" and type(base.jobNeeds) == "table" and base.jobNeeds[job.id] or nil
    if type(needs) ~= "table" or #needs == 0 then return help end
    local all, missing = {}, {}
    for _, n in ipairs(needs) do
        local text = n.arg ~= nil and J.t(n.key, J.shown(n.arg)) or J.t(n.key)
        all[#all + 1] = text
        if n.ok == false then missing[#missing + 1] = text end
    end
    local out = (help ~= nil and help ~= "" and (help .. " <LINE> ") or "") .. J.t("IGUI_ALJ_Jobs_Needs", table.concat(all, ", "))
    if #missing > 0 then out = out .. " <LINE> " .. J.t("IGUI_ALJ_Jobs_Missing", table.concat(missing, ", ")) end
    return out
end

-- Why no job at all can run at this base (the first job's reason), or nil when one can.
function F.noJobWhy(base, jobs)
    if #jobs == 0 then return nil end
    for _, job in ipairs(jobs) do if F.jobWhy(base, job.id) == nil then return nil end end
    return F.jobWhy(base, jobs[1].id)
end

-- Why F.draftCells refuses this pick, as the text the menu greys it with (the server's own reason: RosterRules.whyKeys),
-- or nil when it fits.
function F.refusal(row, shift, cell, two)
    local out, why = F.draftCells(row, shift, cell, two)
    if out ~= nil then return nil end
    local rr = RR()
    return J.t(rr and rr.whyKeys[why] or "IGUI_ALJ_Roster_WhyOneSleep")
end

-- The cell menu (§3.2's table), as data the window turns into a context menu: a list of
--   { label, pick = { cell, two }, why (greyed, with the reason as its tooltip), sub = { ... }, tip, head (the first line) }
-- for the person's cell in `shift`, reading their draft's row (`row`) or their server row. Sleep / Guard > any post, each
-- post with who has it that shift, "...and the next shift too" > the same / Work > each job (greyed when the base has no
-- materials store), the same for two shifts / Train (only while training) / Free / the trips (F.tripMenuRows). A pick
-- F.draftCells would refuse is greyed with its reason (F.refusal): when the cell is the row's only Sleep and no other cell
-- is Free, every other kind reads "They need one shift to sleep."; a Patrol next to a Patrol, "A patrol is one shift.".
-- The kind the cell holds now is marked "(now)".
function F.menuRows(p, base, report, shift, row, drafts)
    row = row or F.rowCells(p.roster)
    local now = type(row[shift]) == "table" and row[shift].k or "free"
    local rows = {}
    local function fits(cell, two) return F.refusal(row, shift, cell, two) == nil end
    local function entry(label, cell, two, why)
        why = why or F.refusal(row, shift, cell, two)
        return { label = label, pick = why == nil and { cell = cell, two = two or nil } or nil, why = why }
    end
    local function nowTail(k) return now == k and J.t("IGUI_ALJ_Faction_Now") or "" end
    rows[#rows + 1] = { label = J.t("IGUI_ALJ_Roster_MenuHead", tostring(p.name or p.uid), F.shiftHead(shift)), head = true }
    rows[#rows + 1] = entry(J.t("IGUI_ALJ_Roster_Kind_sleep") .. nowTail("sleep"), { k = "sleep" })
    -- Guard
    local posts = type(base.postTiles) == "table" and #base.postTiles or 0
    if posts == 0 then
        rows[#rows + 1] = { label = J.t("IGUI_ALJ_Roster_Kind_guard"), why = J.t("IGUI_ALJ_Faction_NoPosts") }
    elseif not fits({ k = "guard" }) then
        rows[#rows + 1] = { label = J.t("IGUI_ALJ_Roster_Kind_guard"), why = F.refusal(row, shift, { k = "guard" }) }
    else
        local function guardRows(two)
            local out = { entry(J.t("IGUI_ALJ_Roster_MenuAnyPost"), { k = "guard" }, two) }
            for i = 1, posts do
                local t = base.postTiles[i]
                local label = type(base.postLabels) == "table" and J.shown(base.postLabels[i]) or J.t("IGUI_ALJ_Faction_GuardPostN", i)
                local holder = F.postHolder(base, drafts, i, shift, p.uid)
                if holder ~= nil then label = J.t("IGUI_ALJ_Roster_MenuPostHas", label, holder) end
                out[#out + 1] = entry(label, { k = "guard", post = { x = t.x, y = t.y, z = t.z or 0 } }, two)
            end
            return out
        end
        local sub = guardRows(false)
        if fits({ k = "guard" }, true) then sub[#sub + 1] = { label = J.t("IGUI_ALJ_Roster_MenuNextToo"), sub = guardRows(true) }
        else sub[#sub + 1] = { label = J.t("IGUI_ALJ_Roster_MenuNextToo"), why = F.refusal(row, shift, { k = "guard" }, true) } end
        rows[#rows + 1] = { label = J.t("IGUI_ALJ_Roster_Kind_guard") .. nowTail("guard"), sub = sub }
    end
    -- Work
    local jobs = type(report) == "table" and type(report.jobs) == "table" and report.jobs or {}
    if F.noJobWhy(base, jobs) ~= nil then
        rows[#rows + 1] = { label = J.t("IGUI_ALJ_Roster_Kind_work"), why = F.noJobWhy(base, jobs) }
    elseif #jobs == 0 or not fits({ k = "work", job = jobs[1].id }) then
        rows[#rows + 1] = { label = J.t("IGUI_ALJ_Roster_Kind_work"), why = #jobs == 0 and J.t("IGUI_ALJ_Residents_UnknownJob") or F.refusal(row, shift, { k = "work", job = jobs[1].id }) }
    else
        local function workRows(two)
            local out = {}
            for _, job in ipairs(jobs) do
                local e = entry(J.shown(job.name), { k = "work", job = job.id }, two, F.jobWhy(base, job.id))
                e.tip = F.jobTip(base, job)
                out[#out + 1] = e
            end
            return out
        end
        local sub = workRows(false)
        if fits({ k = "work", job = jobs[1].id }, true) then sub[#sub + 1] = { label = J.t("IGUI_ALJ_Roster_MenuNextToo"), sub = workRows(true) }
        else sub[#sub + 1] = { label = J.t("IGUI_ALJ_Roster_MenuNextToo"), why = F.refusal(row, shift, { k = "work", job = jobs[1].id }, true) } end
        rows[#rows + 1] = { label = J.t("IGUI_ALJ_Roster_Kind_work") .. nowTail("work"), sub = sub }
    end
    if type(p.training) == "table" then rows[#rows + 1] = entry(J.t("IGUI_ALJ_Roster_Kind_train") .. nowTail("train"), { k = "train" }) end
    rows[#rows + 1] = entry(J.t("IGUI_ALJ_Roster_Kind_free") .. nowTail("free"), { k = "free" })
    for _, r2 in ipairs(F.tripMenuRows(p, base, report, shift, row, now)) do rows[#rows + 1] = r2 end
    return rows
end

-- The trips of the cell menu (S17a, docs/schedule.md §2.12, §3.2): Scavenge > every day / 2nd / 3rd day (this shift and the
-- next: F.tripShifts), Patrol > the same (one shift), Patrol an area > each area of the base (two shifts, every day, as a
-- routine's area patrol runs; one the missions would refuse is greyed with the reason) and "Draw an area..." (the window's
-- select tool; the pick carries `draw`). Every trip is greyed with the reason while Residents_Routines is off
-- (report.routinesOn == false): nothing would fire; one F.draftCells refuses, with its reason (F.refusal). On a later cell
-- of a trip run a trip replaces the run from its first shift (F.draftCells). The trip the cell holds now is marked "(now)".
F.tripShifts = { scavenge = 2, patrol = 1, patrolArea = 2 }
F.tripTips = { scavenge = "IGUI_ALJ_Roster_MenuTripScavengeTip", patrol = "IGUI_ALJ_Roster_MenuTripPatrolTip", patrolArea = "IGUI_ALJ_Roster_MenuTripAreaTip" }
F.tripEveryKeys = { "IGUI_ALJ_Roster_MenuTripEvery1", "IGUI_ALJ_Roster_MenuTripEvery2", "IGUI_ALJ_Roster_MenuTripEvery3" }

function F.tripMenuRows(p, base, report, shift, row, now)
    local rr = RR()
    row = row or F.rowCells(p.roster)
    local cellNow = type(row[shift]) == "table" and row[shift] or nil
    now = now or (cellNow and cellNow.k) or "free"
    local off = type(report) == "table" and report.routinesOn == false
    local out = {}
    for _, trip in ipairs({ "scavenge", "patrol", "patrolArea" }) do
        local two = (F.tripShifts[trip] or 1) > 1
        local nowTail = (now == "trip" and cellNow and cellNow.trip == trip) and J.t("IGUI_ALJ_Faction_Now") or ""
        local label = J.t(F.tripKeys[trip]) .. nowTail
        local refused = F.refusal(row, shift, { k = "trip", trip = trip, every = 1 }, two)
        if off then
            out[#out + 1] = { label = label, why = J.t("IGUI_ALJ_Roster_MenuTripsOff") }
        elseif refused ~= nil then
            out[#out + 1] = { label = label, why = refused }
        elseif trip == "patrolArea" then
            local sub = {}
            local areas = type(base.patrolAreas) == "table" and base.patrolAreas or {}
            for _, a in ipairs(areas) do
                local own = a.name ~= nil and tostring(a.name) or J.t(a.nameKey or "IGUI_ALJ_Bases_RoleGrounds", a.n)
                local name = J.t("IGUI_ALJ_Roster_MenuTripAreaOf", own, math.abs((tonumber(a.x2) or 0) - (tonumber(a.x1) or 0)) + 1, math.abs((tonumber(a.y2) or 0) - (tonumber(a.y1) or 0)) + 1)
                local why = a.why ~= nil and J.t(rr and rr.whyKeys[a.why] or "IGUI_ALJ_Residents_NoArea") or nil
                local same = cellNow ~= nil and cellNow.trip == "patrolArea" and type(cellNow.area) == "table" and rr ~= nil
                    and rr.sameCell(cellNow, { k = "trip", trip = "patrolArea", every = cellNow.every, area = { x1 = a.x1, y1 = a.y1, x2 = a.x2, y2 = a.y2 } })
                sub[#sub + 1] = { label = name .. (same and J.t("IGUI_ALJ_Faction_Now") or ""), why = why,
                    pick = why == nil and { cell = { k = "trip", trip = "patrolArea", every = 1, area = { x1 = a.x1, y1 = a.y1, x2 = a.x2, y2 = a.y2 } }, two = two } or nil }
            end
            if #sub == 0 then sub[#sub + 1] = { label = J.t("IGUI_ALJ_Roster_MenuTripNoAreas"), head = true } end
            sub[#sub + 1] = { label = J.t("IGUI_ALJ_Roster_MenuTripAreaDraw"), pick = { draw = true, cell = { k = "trip", trip = "patrolArea", every = 1 }, two = two } }
            out[#out + 1] = { label = label, sub = sub, tip = J.t(F.tripTips[trip]) }
        else
            local sub = {}
            for every, key in ipairs(F.tripEveryKeys) do
                local same = cellNow ~= nil and cellNow.trip == trip and (tonumber(cellNow.every) or 1) == every
                sub[#sub + 1] = { label = J.t(key) .. (same and J.t("IGUI_ALJ_Faction_Now") or ""), pick = { cell = { k = "trip", trip = trip, every = every }, two = two } }
            end
            out[#out + 1] = { label = label, sub = sub, tip = J.t(F.tripTips[trip]) }
        end
    end
    return out
end

-- ---------------------------------------------------------------- the auto-schedule: roles, locks, presets (docs/schedule.md §2A.7, §3.2, §3.3; S15c)
-- A role, a lock and the switch are one command each, not part of the draft (§3.2): the server deals around them at once
-- and the report that answers carries the rows it changed. The presets write a row into the draft like a cell edit.
F.rolesOffered = { "all", "sentry", "scavenger", "worker" }   -- (the Scavenger since S17a: the role needs trips, so it is greyed with routines off)
F.presets = { "dayGuard", "nightGuard", "worker" }
F.presetKeys = { dayGuard = "IGUI_ALJ_Roster_MenuPresetDay", nightGuard = "IGUI_ALJ_Roster_MenuPresetNight", worker = "IGUI_ALJ_Roster_MenuPresetWorker" }

-- Their stored role as a key ("all" for none) and a Worker's job.
function F.roleOf(p)
    local role = type(p) == "table" and type(p.role) == "table" and p.role or nil
    return role and role.k or "all", role and role.job or nil
end

-- A role's name: "Sentry", "Worker (Woodcutter)", "All-rounder".
function F.roleName(k, job, report, p)
    if k == "worker" and job ~= nil then
        local name = (type(p) == "table" and p.jobName ~= nil) and J.shown(p.jobName) or F.jobName(report, job)
        return J.t("IGUI_ALJ_Roster_RoleWorkerJob", name)
    end
    return J.t(F.roleKeys[k] or F.roleKeys.all)
end

-- The switch at this base, as the report says (nil = on, as the server stores it).
function F.autoOn(base)
    local auto = type(base) == "table" and type(base.auto) == "table" and base.auto or nil
    return auto == nil or auto.on ~= false
end

-- The person panel's ROLE row: { text, color, links = { { id = "role", text }, { id = "lock", text } }, why } or nil (a
-- tiredness world). An auto row: "<role>, planned by Auto-schedule"; a locked row: "Locked: planned by you (<role> when
-- unlocked)"; no row: no schedule yet. With the switch off the text says roles are used by Fill the gaps. Role... always;
-- Lock / Unlock while there is a row and the switch is on (with it off a lock changes nothing, §2A.3).
function F.roleLine(p, base, report)
    if not F.onSchedule(p, base) then return nil end
    local k, job = F.roleOf(p)
    local name = F.roleName(k, job, report, p)
    local on = F.autoOn(base)
    local out = { color = C.text, links = { { id = "role", text = J.t("IGUI_ALJ_Person_RoleLink") } } }
    if type(p.roster) ~= "table" then
        out.text, out.color = J.t(on and "IGUI_ALJ_Person_RoleNone" or "IGUI_ALJ_Person_RoleNoneOff"), C.grey
    elseif p.locked == true then
        out.text = k == "all" and J.t("IGUI_ALJ_Person_RoleLocked") or J.t("IGUI_ALJ_Person_RoleLockedRole", name)
        if on then out.links[#out.links + 1] = { id = "lock", text = J.t("IGUI_ALJ_Roster_MenuUnlock") } end
    else
        out.text = J.t(on and "IGUI_ALJ_Person_RoleAuto" or "IGUI_ALJ_Person_RoleAutoOff", name)
        if on then out.links[#out.links + 1] = { id = "lock", text = J.t("IGUI_ALJ_Roster_MenuLockRow") } end
    end
    if type(p.roleNote) == "string" and F.roleWhyKeys[p.roleNote] then out.why = J.t(F.roleWhyKeys[p.roleNote]) end
    -- (why their Work shift made nothing, a tool or the crops: on the schedule the job is a Work cell's, so the duty line that
    -- says it in a tiredness world isn't shown)
    if p.toolWhy ~= nil then out.why = out.why ~= nil and (out.why .. "; " .. J.shown(p.toolWhy)) or J.shown(p.toolWhy) end
    return out
end

-- The Role menu (§2A.7's table) as data: rows of { label, pick = { role, job, unlock } | { lock = true }, why, sub, tip, head }.
--   an auto row       All-rounder / Sentry / Scavenger (greyed with the reason with trips off) / Worker > each job (greyed
--                     with the reason with no materials store) / Lock this row as it is; the stored role reads "(now)" and
--                     is greyed (nothing to send)
--   a locked row      Unlock as All-rounder / as Sentry / as Worker > each job (one command: the role and the unlock);
--                     the stored role marked
--   no row            the roles (the assigner deals them in within a minute where the switch is on)
--   the switch off    the roles, under the hint that Fill the gaps uses them; no unlock
-- The Scavenger (S17a) is greyed with the reason while Residents_Routines is off (report.routinesOn == false: no trip would
-- fire, and Manage.setRole refuses it), the stored role and its Unlock as included; a role stored that isn't offered still
-- shows, marked. nil in a tiredness world.
function F.roleMenuRows(p, base, report)
    if not F.onSchedule(p, base) then return nil end
    local nowK, nowJob = F.roleOf(p)
    local on = F.autoOn(base)
    local locked = type(p.roster) == "table" and p.locked == true and on
    local rows = { { label = J.t("IGUI_ALJ_Roster_MenuRoleHead", tostring(p.name or p.uid)), head = true } }
    if not on then rows[#rows + 1] = { label = J.t("IGUI_ALJ_Roster_RoleWhyAutoOff"), head = true, tip = J.t("IGUI_ALJ_Roster_RoleWhyAutoOff") } end
    local offered = {}
    for _, k in ipairs(F.rolesOffered) do offered[#offered + 1] = k end
    local known = false
    for _, k in ipairs(offered) do if k == nowK then known = true end end
    if not known then offered[#offered + 1] = nowK end
    local jobs = type(report) == "table" and type(report.jobs) == "table" and report.jobs or {}
    local function label(k, job)
        local text = F.roleName(k, job, report, nil)
        if locked then text = J.t("IGUI_ALJ_Roster_MenuUnlockAs", text) end
        if k == nowK and (k ~= "worker" or job == nowJob) then text = text .. J.t("IGUI_ALJ_Faction_Now") end
        return text
    end
    for _, k in ipairs(offered) do
        if k == "worker" then
            if F.noJobWhy(base, jobs) ~= nil then
                rows[#rows + 1] = { label = label(k), why = F.noJobWhy(base, jobs) }
            elseif #jobs == 0 then
                rows[#rows + 1] = { label = label(k), why = J.t("IGUI_ALJ_Residents_UnknownJob") }
            else
                local sub = {}
                for _, job in ipairs(jobs) do
                    local same = nowK == "worker" and nowJob == job.id
                    local cant = F.jobWhy(base, job.id)
                    sub[#sub + 1] = { label = (J.shown(job.name) or "") .. (same and J.t("IGUI_ALJ_Faction_Now") or ""), tip = F.jobTip(base, job), why = cant,
                        pick = cant == nil and (locked or not same) and { role = "worker", job = job.id, unlock = locked or nil } or nil }
                end
                rows[#rows + 1] = { label = label(k), sub = sub }
            end
        elseif k == "scavenger" and type(report) == "table" and report.routinesOn == false then
            -- (greyed whatever the stored role: Unlock as Scavenger would be refused too, routines_off)
            rows[#rows + 1] = { label = label(k), why = J.t("IGUI_ALJ_Roster_MenuTripsOff") }
        else
            rows[#rows + 1] = { label = label(k), pick = (locked or k ~= nowK) and { role = k, unlock = locked or nil } or nil }
        end
    end
    if on and type(p.roster) == "table" and p.locked ~= true then rows[#rows + 1] = { label = J.t("IGUI_ALJ_Roster_MenuLock"), pick = { lock = true } } end
    return rows
end

-- A right-click on a name (§3.2's table) as data: rows of { label, pick = { lock = on } | { clear = true } | { preset, job }, why, sub, head }.
-- With the switch on: Lock this row (an auto row) / Unlock (a locked row); with it off: No schedule, which clears the row;
-- then Presets > Day guard / Night guard (greyed at a base with no posts), and with the switch off Worker > each job (with
-- it on, Worker is a role, §2A.7). A preset writes a locked row into the draft. nil in a tiredness world.
function F.nameMenuRows(p, base, report)
    if not F.onSchedule(p, base) then return nil end
    local on = F.autoOn(base)
    local hasRow = type(p.roster) == "table"
    local rows = { { label = tostring(p.name or p.uid), head = true } }
    if on and hasRow then
        if p.locked == true then rows[#rows + 1] = { label = J.t("IGUI_ALJ_Roster_MenuUnlock"), pick = { lock = false } }
        else rows[#rows + 1] = { label = J.t("IGUI_ALJ_Roster_MenuLockRow"), pick = { lock = true } } end
    elseif not on and hasRow then
        rows[#rows + 1] = { label = J.t("IGUI_ALJ_Roster_MenuNoSchedule"), pick = { clear = true }, tip = J.t("IGUI_ALJ_Roster_MenuNoScheduleTip") }
    end
    local posts = type(base.postTiles) == "table" and #base.postTiles or 0
    local sub = {}
    for _, preset in ipairs({ "dayGuard", "nightGuard" }) do
        sub[#sub + 1] = { label = J.t(F.presetKeys[preset]), pick = posts > 0 and { preset = preset } or nil, why = posts == 0 and J.t("IGUI_ALJ_Faction_NoPosts") or nil }
    end
    if not on then
        local jobs = type(report) == "table" and type(report.jobs) == "table" and report.jobs or {}
        if F.noJobWhy(base, jobs) ~= nil then sub[#sub + 1] = { label = J.t(F.presetKeys.worker), why = F.noJobWhy(base, jobs) }
        elseif #jobs == 0 then sub[#sub + 1] = { label = J.t(F.presetKeys.worker), why = J.t("IGUI_ALJ_Residents_UnknownJob") }
        else
            local workers = {}
            for _, job in ipairs(jobs) do
                local cant = F.jobWhy(base, job.id)
                workers[#workers + 1] = { label = J.shown(job.name), tip = F.jobTip(base, job), why = cant, pick = cant == nil and { preset = "worker", job = job.id } or nil }
            end
            sub[#sub + 1] = { label = J.t(F.presetKeys.worker), sub = workers }
        end
    end
    rows[#rows + 1] = { label = J.t("IGUI_ALJ_Roster_MenuPresets"), sub = sub }
    return rows
end

-- A preset's row, as a client sends it: Day guard = Guard by day, Free in the evening, Sleep at night; Night guard = Sleep
-- by day, Free in the evening, Guard at night (§4.3's rows; the post of their first Guard cell is kept, as the bridge did);
-- Worker = Work in the day and the evening, Sleep at night (§2A.3's Worker). row: the row the preset starts from (their
-- draft's or the server's), for the post. nil for an unknown preset, or a Worker with no job.
function F.presetRow(preset, job, row)
    local post
    for _, s in ipairs(RR() and RR().shifts or { "day", "evening", "night" }) do
        local c = type(row) == "table" and row[s] or nil
        if post == nil and type(c) == "table" and c.k == "guard" and type(c.post) == "table" then post = { x = c.post.x, y = c.post.y, z = c.post.z or 0 } end
    end
    if preset == "dayGuard" then return { day = { k = "guard", post = post }, evening = { k = "free" }, night = { k = "sleep" } } end
    if preset == "nightGuard" then return { day = { k = "sleep" }, evening = { k = "free" }, night = { k = "guard", post = post } } end
    if preset == "worker" and job ~= nil then return { day = { k = "work", job = job }, evening = { k = "work", job = job }, night = { k = "sleep" } } end
    return nil
end

-- ---------------------------------------------------------------- a base: the watch
-- Who keeps watch at a base, from what the report has today: { posts, manned (people the layout has on a guard post now:
-- their row's post, "guard post N", whether they stand on it or are still walking there), mode
-- ("clock" / "tiredness" / "off" / nil), clock (clock watches run here), watches = { { name, people, short } },
-- short (how many watches have fewer people than posts) }.
function F.watch(b)
    local out = { posts = tonumber(b.posts) or 0, manned = 0, watches = {}, short = 0 }
    for _, p in ipairs(type(b.people) == "table" and b.people or {}) do
        if not p.away and type(p.post) == "string" and string.sub(p.post, 1, 5) == "guard" then out.manned = out.manned + 1 end
    end
    out.manned = math.min(out.manned, out.posts)
    local shifts = type(b.shifts) == "table" and b.shifts or nil
    out.mode = shifts and shifts.mode or nil
    -- On the schedule (S15c, §3.4): the engine's coverage per shift (Roster.coverage, as the report's cover), each with
    -- the guards it has against the posts and the first post nobody stands; short = shifts with a gap.
    if b.mode == "schedule" and type(b.cover) == "table" and out.posts > 0 then
        out.schedule, out.clock, out.auto = true, true, F.autoOn(b)
        for _, s in ipairs(RR() and RR().shifts or { "day", "evening", "night" }) do
            local shift = type(b.cover[s]) == "table" and b.cover[s] or {}
            local people, gap = 0, nil
            for i = 1, out.posts do
                if type(shift.posts) == "table" and type(shift.posts[i]) == "table" then people = people + 1
                elseif gap == nil then gap = i end
            end
            out.watches[#out.watches + 1] = { nameKey = F.shiftKeys[s], people = people, short = gap ~= nil, gap = gap, now = b.cover.now == s }
            if gap ~= nil then out.short = out.short + 1 end
        end
        out.need = type(b.need) == "table" and tonumber(b.need.people) or nil
        return out
    end
    out.clock = shifts ~= nil and shifts.clock == true and out.posts > 0
    if out.clock then
        for _, w in ipairs(type(shifts.watches) == "table" and shifts.watches or {}) do
            local people = tonumber(w.people) or 0
            local short = people < out.posts
            out.watches[#out.watches + 1] = { nameKey = w.nameKey, people = math.min(people, out.posts), short = short, now = shifts.now == w.id }
            if short then out.short = out.short + 1 end
        end
    end
    return out
end

-- "Watch: 2 of 3 posts manned now  |  Day 3/3  |  Evening 3/3  |  Night 2/3 (short)", and whether something is short. On
-- the schedule (§3.4): "Watch: Auto-schedule on  |  Day 3/3  |  Evening 3/3  |  Night 2/3 ! Yard  |  1 more person needed".
function F.watchLine(b)
    local w = F.watch(b)
    if w.posts == 0 then return nil end
    local parts = {}
    if w.schedule then
        parts[1] = J.t(w.auto and "IGUI_ALJ_Faction_WatchAutoOn" or "IGUI_ALJ_Faction_WatchAutoOff")
        for _, watch in ipairs(w.watches) do
            if watch.gap ~= nil then parts[#parts + 1] = J.t("IGUI_ALJ_Faction_WatchGap", J.t(watch.nameKey), watch.people, w.posts, F.postShort(b, watch.gap))
            else parts[#parts + 1] = J.t("IGUI_ALJ_Faction_WatchCount", J.t(watch.nameKey), watch.people, w.posts) end
        end
        if w.need ~= nil and w.need > 0 then parts[#parts + 1] = w.need == 1 and J.t("IGUI_ALJ_Faction_WatchNeed1") or J.t("IGUI_ALJ_Faction_WatchNeed", w.need) end
        return table.concat(parts, SEP), w.short > 0
    end
    parts[1] = J.t("IGUI_ALJ_Faction_Watch", w.manned, w.posts)
    for _, watch in ipairs(w.watches) do
        parts[#parts + 1] = J.t(watch.short and "IGUI_ALJ_Faction_WatchShort" or "IGUI_ALJ_Faction_WatchCount", J.t(watch.nameKey), watch.people, w.posts)
    end
    if not w.clock and w.mode == "tiredness" then parts[#parts + 1] = J.t("IGUI_ALJ_Faction_WatchTiredness") end
    return table.concat(parts, SEP), w.short > 0 or w.manned < w.posts
end

-- ---------------------------------------------------------------- a base: the card
-- Names for a line: the first four, then "+n".
function F.namesShort(names)
    local out = {}
    for i = 1, math.min(4, #names) do out[i] = tostring(names[i]) end
    local text = table.concat(out, ", ")
    if #names > 4 then text = text .. " " .. J.t("IGUI_ALJ_Faction_NamesMore", #names - 4) end
    return text
end

-- "Beds  4 / 12 (max)": room is the beds, up to the resident limit (Residents per base).
function F.bedsText(people, beds, cap)
    if beds == nil then return J.t("IGUI_ALJ_Faction_BedsUnknown") end
    cap = tonumber(cap)
    if cap and beds >= cap then
        return J.t("IGUI_ALJ_Faction_BedsMax", people, cap, beds > cap and J.t("IGUI_ALJ_Faction_BedsRoom", beds, cap) or "")
    end
    return J.t("IGUI_ALJ_Faction_Beds", people, beds)
end

-- "Stores: Weapons 6 (30 rds)  |  Ammo 120 rds  |  Food 34" from the report's readings ("?" not counted yet).
function F.storesLine(stores)
    local K = J.StoreKinds
    local parts = {}
    for _, s in ipairs(type(stores) == "table" and stores or {}) do
        local key = K and K.lineKeys[s.k]
        if key then
            local known = s.n ~= nil
            parts[#parts + 1] = J.t(key, known and tostring(s.n) or "?", known and tostring(tonumber(s.rounds) or 0) or "?")
        end
    end
    if #parts == 0 then return nil end
    return J.t("IGUI_ALJ_Stores_Line", table.concat(parts, SEP))
end

-- The supplies text and bar beside the beds: { text, frac, color }. With Residents_NeedFood on, the days left and a bar
-- whose full mark is the pantry target; off, nothing is eaten and no days are shown.
function F.supplies(b, report)
    local food = type(b.food) == "table" and b.food or nil
    local n = math.floor(tonumber(food and food.supplies or b.supplies) or 0)
    local eats = (food ~= nil and food.eats == true) or (food == nil and type(report) == "table" and report.foodOn == true)
    local text
    if food == nil then text = J.t("IGUI_ALJ_Faction_Supplies", n)
    elseif not eats then text = J.t("IGUI_ALJ_Faction_FoodUnused", n)
    elseif tonumber(food.days) ~= nil then text = J.t("IGUI_ALJ_Faction_FoodDays", n, F.num(food.days))
    else text = J.t("IGUI_ALJ_Faction_Supplies", n) end
    local target = food ~= nil and tonumber(food.target) or nil
    if target == nil or target <= 0 then target = 50 end
    return { text = text, frac = n / target, color = (eats and b.hungry) and C.red or C.yellow }
end

-- The card's lines under its bars, top to bottom. Each is { text, color, right } or, for columns,
-- { parts = { { x, text, color } }, right }. The Bases section (FactionBases.lua) shows them all: the ammo rows as its table,
-- the Stores line as its grid, the rest as its notes.
function F.baseLines(b, report)
    local lines = {}
    local function add(text, color, right) lines[#lines + 1] = { text = text, color = color or C.grey, right = right } end

    -- food: the Food stores' own count beside the supplies number, each labelled for what it is
    local food = type(b.food) == "table" and b.food or nil
    if food ~= nil then
        local text
        if (tonumber(food.stores) or 0) == 0 then text = J.t("IGUI_ALJ_Faction_FoodStoreNone")
        elseif food.items == nil then text = J.t("IGUI_ALJ_Faction_FoodStoreUnknown")
        else text = J.t("IGUI_ALJ_Faction_FoodStore", math.floor(tonumber(food.items) or 0), F.counted(food.itemsAgeH) or J.t("IGUI_ALJ_Faction_CountedNow")) end
        if food.eats == true and (tonumber(food.perDay) or 0) > 0 then
            text = text .. SEP .. J.t("IGUI_ALJ_Faction_FoodUse", tonumber(food.crew) or b.here or 0, F.num(food.perDay))
        end
        add(text)
    end

    -- ammo: one row per calibre the crew's guns take (most guns first, as sent), then the rounds no gun of theirs takes
    local ammo = type(b.ammo) == "table" and b.ammo or {}
    local hasStores = (tonumber(b.ammoStores) or 0) > 0
    local label = J.t("IGUI_ALJ_Faction_Ammo")
    local x1, nameW, names = F.textW(UIFont.Small, label) + 10, 0, {}
    for i, a in ipairs(ammo) do
        names[i] = F.itemName(a.t, a.name)
        nameW = math.max(nameW, F.textW(UIFont.Small, names[i]) + 12)
    end
    local labelled = false
    local function ammoRow(parts, right)
        if not labelled then table.insert(parts, 1, { x = 0, text = label, color = C.grey }) end
        labelled = true
        lines[#lines + 1] = { parts = parts, right = right }
    end
    for i, a in ipairs(ammo) do
        local guns = tonumber(a.guns) == 1 and J.t("IGUI_ALJ_Faction_AmmoGun") or J.t("IGUI_ALJ_Faction_AmmoGuns", tonumber(a.guns) or 0)
        local held = math.floor(tonumber(a.held) or 0)
        local empty = hasStores and a.stores == 0
        local text = hasStores and J.t(empty and "IGUI_ALJ_Faction_AmmoRowEmpty" or "IGUI_ALJ_Faction_AmmoRow", a.stores ~= nil and tostring(a.stores) or "?", held, guns)
            or J.t("IGUI_ALJ_Faction_AmmoRowNoStore", held, guns)
        local right
        if i == 1 and hasStores then
            if a.stores ~= nil then right = F.counted(a.ageH) else right = J.t("IGUI_ALJ_Faction_AmmoUncounted") end
        end
        ammoRow({ { x = x1, text = names[i], color = C.text }, { x = x1 + nameW, text = text, color = empty and C.red or C.grey } }, right)
    end
    if (tonumber(b.otherRounds) or 0) > 0 then
        ammoRow({ { x = x1, text = J.t("IGUI_ALJ_Faction_AmmoOther", math.floor(b.otherRounds)), color = C.grey } })
    end
    local stored = (b.weaponStores or 0) > 0 or b.quartersStores == true   -- (a Weapons store, or every container in Quarters on)
    if stored and (tonumber(b.armoryRounds) or 0) > 0 then   -- (the next gun handed out uses them first)
        add(J.t("IGUI_ALJ_Faction_ArmoryRounds", math.floor(tonumber(b.armoryRounds))))
    end

    local watch, short = F.watchLine(b)
    if watch ~= nil then add(watch, short and C.orange or C.grey) end

    local storesText = F.storesLine(b.stores)
    if storesText then add(storesText) end
    if type(b.noBed) == "table" and #b.noBed > 0 then   -- who sleeps rough (no bed of their own)
        add(J.t("IGUI_ALJ_Faction_NoBed", F.namesShort(b.noBed)), C.orange)
    end
    if type(b.rooms) == "table" and #b.rooms > 1 then   -- more than one quarters area: who sleeps where
        local parts = {}
        for _, room in ipairs(b.rooms) do parts[#parts + 1] = J.t("IGUI_ALJ_Faction_RoomUse", tostring(room.name), room.people or 0, room.beds or 0) end
        add(J.t("IGUI_ALJ_Faction_Rooms", table.concat(parts, ", ")))
    end
    if storesText == nil and (b.weaponStores or 0) > 0 then   -- (a server without store readings)
        local stock = type(b.stock) == "table" and b.stock or nil
        local n = 0
        for _, w in ipairs(stock and stock.weapons or {}) do n = n + (tonumber(w.n) or 0) end
        add(stock and J.t("IGUI_ALJ_Faction_WeaponStores", b.weaponStores, n, tonumber(stock.rounds) or 0)
            or J.t("IGUI_ALJ_Faction_WeaponStoresUnknown", b.weaponStores))
    elseif not stored and b.armory then   -- no weapon store: the armory arms them
        add(J.t("IGUI_ALJ_Faction_Armory", J.shown(b.armory)))
    end
    if b.lastRaid then add(J.t("IGUI_ALJ_Faction_LastRaid", J.shown(b.lastRaid)), C.orange) end
    if b.materialStore then
        local pile = {}
        for t, n in pairs(type(b.jobPile) == "table" and b.jobPile or {}) do pile[#pile + 1] = string.format("%d %s", n, F.itemName(t)) end
        table.sort(pile)
        if #pile > 0 then add(J.t("IGUI_ALJ_Faction_MaterialsWaiting", table.concat(pile, ", ")))
        elseif storesText == nil then add(J.t("IGUI_ALJ_Faction_MaterialsSet")) end
    end
    local news = b.lastMission or b.recent
    if news then add(J.t("IGUI_ALJ_Faction_Latest", J.shown(news)), C.dim) end
    return lines
end

-- ---------------------------------------------------------------- the Overview's tiles
function F.bedsLine(r)
    local used, total, known = 0, 0, false
    for _, b in ipairs(r.bases) do
        used = used + (b.here or 0) + (b.away or 0)
        if b.beds then total, known = total + (b.cap and math.min(b.beds, b.cap) or b.beds), true end
    end
    return known and string.format("%d / %d", used, total) or "?"
end

-- { { label, value, sub, color } }: people, bases, beds, missions, then food (supplies, and the days left at the base
-- that runs out first while they eat) and watch (posts manned now; with clock watches, how many are short of people).
function F.tiles(r)
    local tiles = {
        { label = J.t("IGUI_ALJ_Faction_Tile_People"), value = string.format("%d", (r.people or 0) - (r.away or 0)),
            sub = (r.away or 0) > 0 and J.t("IGUI_ALJ_Faction_Tile_Away", r.away) or J.t("IGUI_ALJ_Faction_Tile_AtHome") },
        { label = J.t("IGUI_ALJ_Faction_Tile_Bases"), value = tostring(#r.bases), sub = "" },
        { label = J.t("IGUI_ALJ_Faction_Tile_Beds"), value = F.bedsLine(r), sub = J.t("IGUI_ALJ_Faction_Tile_UsedTotal") },
        { label = J.t("IGUI_ALJ_Faction_Tile_Missions"), value = tostring(#(r.missions or {})), sub = J.t("IGUI_ALJ_Faction_Tile_UnderWay") },
    }
    local supplies, days, hungry, eats = 0, nil, false, r.foodOn == true
    local posts, manned, short, clock, schedule = 0, 0, 0, false, false
    for _, b in ipairs(r.bases) do
        local food = type(b.food) == "table" and b.food or nil
        supplies = supplies + math.floor(tonumber(food and food.supplies or b.supplies) or 0)
        if food ~= nil and food.eats == true then eats = true end
        if food ~= nil and tonumber(food.days) ~= nil and (days == nil or food.days < days) then days = food.days end
        if b.hungry then hungry = true end
        local w = F.watch(b)
        posts, manned, short = posts + w.posts, manned + w.manned, short + w.short
        if w.clock then clock = true end
        if w.schedule then schedule = true end   -- (S15c: short counts shifts with a gap, from the engine's coverage)
    end
    local foodSub = J.t("IGUI_ALJ_Faction_Tile_FoodUnused")
    if eats then foodSub = days ~= nil and J.t("IGUI_ALJ_Faction_Tile_FoodDays", F.num(days)) or "" end
    tiles[#tiles + 1] = { label = J.t("IGUI_ALJ_Faction_Tile_Food"), value = string.format("%d", supplies), sub = foodSub,
        color = (eats and hungry) and C.red or nil }
    local watchSub
    if posts == 0 then watchSub = J.t("IGUI_ALJ_Faction_Tile_WatchNone")
    elseif short == 1 then watchSub = J.t(schedule and "IGUI_ALJ_Faction_Tile_WatchGap1" or "IGUI_ALJ_Faction_Tile_WatchShort1")
    elseif short > 1 then watchSub = J.t(schedule and "IGUI_ALJ_Faction_Tile_WatchGaps" or "IGUI_ALJ_Faction_Tile_WatchShort", short)
    elseif clock then watchSub = J.t("IGUI_ALJ_Faction_Tile_WatchCovered")
    else watchSub = J.t("IGUI_ALJ_Faction_Tile_WatchManned") end
    -- (on the schedule the colour follows the plan's gaps alone: a post nobody stands this minute is a hand-over or a walk, which the grid shows)
    tiles[#tiles + 1] = { label = J.t("IGUI_ALJ_Faction_Tile_Watch"), value = posts > 0 and string.format("%d / %d", manned, posts) or "-",
        sub = watchSub, color = (posts > 0 and (short > 0 or (not schedule and manned < posts))) and C.orange or nil }
    return tiles
end

-- How many tiles go on a row of that width: all of them when their texts fit side by side, else as many as do.
function F.tilesPerRow(tiles, width)
    local need = 0
    for _, t in ipairs(tiles) do
        need = math.max(need, F.textW(UIFont.Small, t.label), F.textW(UIFont.Large, t.value), F.textW(UIFont.Small, t.sub))
    end
    need = need + 20
    local per = math.floor((width - F.pad) / (need + F.pad))
    return math.max(1, math.min(#tiles, per))
end

return F
