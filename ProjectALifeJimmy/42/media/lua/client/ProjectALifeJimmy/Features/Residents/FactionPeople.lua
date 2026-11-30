-- The faction window's People section (docs/ui-rework.md, milestone 1 step 3): a searchable list on the left (name, role
-- and post, status in colour; the who and base filters as two small selects) and the person sheet on the right: a live
-- portrait of the NPC while their body is loaded on this machine (else a drawn silhouette), health and wound chips,
-- TODAY's three shifts as tiles (a click opens the cell menu, the right button puts Free there), detail rows a click
-- changes (Weapon, Clothes, Role, Room, Training; Guard post, Job and Watch at a base by tiredness), read-only rows (now, needs,
-- food, bandages, the rounds) and one Actions menu for the rest (missions, every day, move, lock / unlock, presets, send
-- away). Everything shown is read from the server's report; the menus are the window's own (FactionWindow.lua: the cell
-- menu, the Role menu, Weapon..., Room..., Train...). The data (P.listRow, P.matches, P.sheet, P.actionRows) and the
-- layouts (P.layout, P.sheetLayout, with their hit rectangles) are plain functions the offline tests read.

require "ISUI/ISPanel"
require "ISUI/ISTextEntryBox"
require "ISUI/ISUI3DModel"
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/FactionCards"
require "ProjectALifeJimmy/Services/Style"
require "ProjectALifeJimmy/Features/Residents/FactionNav"
require "ProjectALifeJimmy/Services/ClothingSlots"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local UIFont = J.Chrome15.fonts   -- (A-Life 1.5: its text scale; the game's fonts on 1.4.6)
local F = J.FactionCards
local N = J.FactionNav

local P = { scroll = 0 }
J.FactionPeople = P

-- People's names for the window's palette (Services/Style.lua): no colours of its own.
local SC0 = J.FactionStyle.colors
P.colors = {
    green = SC0.good, red = SC0.bad, dim = SC0.dim, field = SC0.tile, selected = SC0.selected, rule = SC0.rule,
    chipBad = SC0.chipBad, chipBadEdge = SC0.chipBadEdge, nowTile = SC0.nowTile, nowEdge = SC0.nowEdge,
    portrait = SC0.portrait, figure = SC0.figure, mid = SC0.warn, hover = SC0.accentHover,
}
P.chipsShown = 4      -- wound chips before "+n"
P.portraitMaxW = 200  -- the portrait column's width at most (a third of the sheet, at least P.portraitMinW)
P.portraitMinW = 110
P.listMinW, P.listMaxW = 220, 300

local function list(t) return type(t) == "table" and t or {} end
local function sep() return J.t("IGUI_ALJ_Home_Sep") end

-- ---------------------------------------------------------------- the list
-- A status colour of the report's (F.status) in the design's tones: green on duty, red for trouble, the rest muted.
function P.tone(color)
    local C = F.colors
    if color == C.green then return P.colors.green end
    if color == C.red then return P.colors.red end
    if color == C.orange then return N.colors.warn end
    return N.colors.muted
end

-- Their role, as the list's second line starts: the schedule's role ("Sentry", "Worker (Woodcutter)"), at a base by
-- tiredness the job or the specialty.
function P.roleText(p, base, report)
    if F.onSchedule(p, base) then
        local k, job = F.roleOf(p)
        return F.roleName(k, job, report, p)
    end
    if p.jobName ~= nil then return J.shown(p.jobName) end   -- (the server sends keys: J.shown)
    if p.specialtyName ~= nil then return J.shown(p.specialtyName) end
    return nil
end

-- Where they are put now: the schedule's cell for the shift on ("Guard Post 1"), else the post they keep.
function P.postText(p, base, report)
    if F.onMission(p) then return nil end
    if F.onSchedule(p, base) then
        if type(p.roster) ~= "table" then return nil end
        local cell = F.cell(p.roster, F.shiftNow(base, J.timeOfDay()), base, report)
        return cell.text
    end
    if p.pin ~= nil then return F.postShort(base, p.pin) end
    return nil
end

-- A list row: { name, sub (role and post), status, color, away (dimmed), attn ("!") }.
function P.listRow(p, base, report)
    local status, color = F.status(p)
    local away = F.onMission(p)
    local tone = away and P.colors.dim or P.tone(color)
    if p.bleeding == true and not away then status, tone = J.t("IGUI_ALJ_People_Bleeding"), P.colors.red end
    if away and type(p.due) == "string" then status = J.t("IGUI_ALJ_People_AwayDue", status, p.due) end
    local parts = {}
    local role = P.roleText(p, base, report)
    if role ~= nil then parts[#parts + 1] = role end
    local post = P.postText(p, base, report)
    if post ~= nil then parts[#parts + 1] = post end
    return { name = tostring(p.name or "?"), sub = table.concat(parts, sep()), status = status, color = tone, away = away,
        attn = #F.attention(p) > 0 }
end

-- The search: every word of the query somewhere in the name, the role and post, the status or the base's name (any
-- case). An empty query lets everyone through.
function P.words(query)
    local out = {}
    for word in string.gmatch(string.lower(tostring(query or "")), "%S+") do out[#out + 1] = word end
    return out
end

function P.matches(p, query, base, report)
    local words = P.words(query)
    if #words == 0 then return true end
    local row = P.listRow(p, base, report)
    local hay = string.lower(table.concat({ row.name, row.sub, row.status, tostring(p.baseName or (type(base) == "table" and base.name) or ""),
        J.shown(p.specialtyName) or "", J.shown(p.jobName) or "" }, " "))
    for _, word in ipairs(words) do
        if string.find(hay, word, 1, true) == nil then return false end
    end
    return true
end

-- ---------------------------------------------------------------- the sheet's data
-- A wound chip: { text, bad (bleeding) }; the kinds and parts as the Injuries feature names them (IGUI_ALJ_Injury_*).
function P.kindKey(kind)
    local k = tostring(kind or "")
    return "IGUI_ALJ_Injury_Kind_" .. string.upper(string.sub(k, 1, 1)) .. string.sub(k, 2)
end

function P.chip(w)
    local part = J.t("IGUI_ALJ_Injury_Part_" .. tostring(w.p))
    if w.b and not w.d then return { text = J.t("IGUI_ALJ_People_WoundBleeding", part), bad = true } end
    local kind = J.t(P.kindKey(w.k))
    kind = string.upper(string.sub(kind, 1, 1)) .. string.sub(kind, 2)
    local text = J.t("IGUI_ALJ_People_Wound", kind, part)
    if w.d then text = J.t("IGUI_ALJ_People_WoundDressed", text) end
    return { text = text, bad = w.b == true or nil }
end

-- Their wounds as chips, worst first (the report's order), at most P.chipsShown and "+n" for the rest.
function P.chips(p)
    local out, wounds = {}, list(p.wounds)
    for i, w in ipairs(wounds) do
        if i > P.chipsShown then
            out[#out + 1] = { text = J.t("IGUI_ALJ_Home_More", #wounds - P.chipsShown) }
            break
        end
        if type(w) == "table" then out[#out + 1] = P.chip(w) end
    end
    return out
end

-- The hours of a shift ("06-14").
function P.hours(shift)
    local rr = J.RosterRules
    local h = rr and rr.hours and rr.hours[shift] or nil
    if h == nil then return "" end
    return string.format("%02d-%02d", tonumber(h.from) or 0, tonumber(h.to) or 0)
end

-- The task line (the old panel's NOW): the task and how far away they are, or where a party is and when it's due.
function P.nowText(p, opts)
    if p.away then
        local now = J.shown(p.whereText) or tostring(p.where or "")
        if type(p.due) == "string" then now = now .. "  |  " .. J.t("IGUI_ALJ_Roster_DueAbout", p.due) end
        return now
    end
    local now = p.taskKey and J.t(p.taskKey, unpack(J.noticeArgs(list(p.taskArgs)))) or p.task or J.shown(p.postText) or p.post or ""
    local px, py = tonumber(opts.px), tonumber(opts.py)
    if px ~= nil and py ~= nil and tonumber(p.x) ~= nil and tonumber(p.y) ~= nil then
        local dx, dy = p.x - px, p.y - py
        now = now .. "  |  " .. J.t("IGUI_ALJ_Person_TilesAway", math.floor(math.sqrt(dx * dx + dy * dy)))
    end
    if p.onScreen == false then now = now .. "  |  " .. J.t("IGUI_ALJ_Person_OffScreen") end
    if type(p.due) == "string" then now = now .. "  |  " .. J.t("IGUI_ALJ_Roster_DueAbout", p.due) end
    return now
end

-- The needs in one line ("Hunger 34 · Thirst 51 · Tired 62 · Stress 10"), its colour (the worst need's), and when they ate.
function P.needsText(p)
    local needs = type(p.needs) == "table" and p.needs or nil
    local parts, worst = {}, nil
    for _, k in ipairs(F.needOrder) do
        local v = needs ~= nil and tonumber(needs[k]) or nil
        if v ~= nil then
            parts[#parts + 1] = J.t("IGUI_ALJ_Person_Need_" .. k) .. " " .. math.floor(v)
            worst = math.max(worst or 0, v)
        end
    end
    local ate
    if tonumber(p.mealAgo) ~= nil then ate = p.mealAgo < 1 and J.t("IGUI_ALJ_Person_AteNow") or J.t("IGUI_ALJ_Person_Ate", math.floor(p.mealAgo)) end
    if #parts == 0 then return J.t("IGUI_ALJ_Person_NeedsNone"), N.colors.muted, ate end
    local color = worst >= 75 and P.colors.red or (worst >= 50 and P.colors.mid or nil)
    return table.concat(parts, sep()), color, ate
end

-- The dressings on them (Kit.lua counts them while they're on screen) and the base's Medical stores.
function P.bandagesText(p, base)
    local kit = type(p.kit) == "table" and p.kit or nil
    local n = kit ~= nil and tonumber(kit.dress) or nil
    local med
    for _, s in ipairs(list(type(base) == "table" and base.stores or nil)) do
        if type(s) == "table" and s.k == "medical" then med = (med or 0) + (tonumber(s.n) or 0) end
    end
    local text, color
    if n == nil then text, color = J.t("IGUI_ALJ_People_BandagesUnknown"), N.colors.muted
    elseif n == 0 then text, color = J.t("IGUI_ALJ_People_BandagesNone"), (p.bleeding == true and P.colors.red or nil)
    else text = tostring(math.floor(n)) end
    if med ~= nil then text = J.t("IGUI_ALJ_People_BandagesStore", text, med) end
    return text, color
end

-- What the Training row says: the training under way, else the specialty, else none.
function P.trainingText(p)
    if type(p.training) == "table" then
        local t = p.training
        local text = J.t("IGUI_ALJ_Faction_TrainingAs", J.shown(t.name) or "", string.format("%d%%", tonumber(t.pct) or 0),
            t.teacher and J.t("IGUI_ALJ_Faction_WithTeacher") or "")
        if tonumber(t.hoursLeft) ~= nil then text = text .. sep() .. J.t("IGUI_ALJ_Person_HoursLeft", math.floor(t.hoursLeft)) end
        return text
    end
    if p.specialtyName ~= nil then return J.t("IGUI_ALJ_Faction_Specialty", J.shown(p.specialtyName)) end
    return J.t("IGUI_ALJ_People_NoTraining")
end

-- The rows a base by tiredness has for duty: the post they keep, the job, the watch.
function P.tirednessRows(p, base, rows, home)
    local labels = type(base) == "table" and type(base.postLabels) == "table" and base.postLabels or {}
    local post = p.pin ~= nil and (J.shown(labels[p.pin]) or J.t("IGUI_ALJ_Faction_GuardPostN", p.pin)) or J.t("IGUI_ALJ_Person_AnyPost")
    rows[#rows + 1] = { id = "post", label = J.t("IGUI_ALJ_People_Row_Post"), value = post, action = "post",
        off = not (home and p.training == nil) or nil }
    rows[#rows + 1] = { id = "job", label = J.t("IGUI_ALJ_People_Row_Job"), value = p.jobName ~= nil and J.shown(p.jobName) or J.t("IGUI_ALJ_Faction_GuardDuty"),
        action = "job", off = not (home and p.missionId == nil) or nil }
    local shifts = type(base) == "table" and type(base.shifts) == "table" and base.shifts or nil
    -- (the report names the watch they would be dealt even where clock watches don't run: said only where they do)
    local watch = J.t("IGUI_ALJ_Faction_WatchTiredness")
    if shifts ~= nil and shifts.clock == true then
        watch = J.t("IGUI_ALJ_Faction_ShiftAuto")
        if p.watch ~= nil and F.watchKeys[p.watch] then
            local picked = p.shift ~= nil and p.shift ~= "auto"
            watch = J.t(picked and "IGUI_ALJ_Person_WatchPicked" or "IGUI_ALJ_Person_Watch", J.t(F.watchKeys[p.watch]))
        end
    end
    rows[#rows + 1] = { id = "shift", label = J.t("IGUI_ALJ_People_Row_Shift"), value = watch, action = "shift",
        off = not (home and p.missionId == nil) or nil }
end

-- The sheet for one person: { uid, name, sub, pills, attention, health, away, chips, today = { cells, link } (on the
-- schedule), rows = { { id, label, value, color, right, action (opens a menu), off (greyed) } } }. With nobody picked:
-- { empty = <text> }. opts: px / py (the player's tile), draft (their unsent row: the TODAY tiles show it).
function P.sheet(p, base, report, opts)
    opts = opts or {}
    if type(p) ~= "table" then return { empty = J.t("IGUI_ALJ_Person_Pick") } end
    local away = F.onMission(p)
    local home = not p.away
    local status = P.listRow(p, base, report)
    local subParts = {}
    if status.sub ~= "" then subParts[#subParts + 1] = status.sub end
    if p.baseName ~= nil then subParts[#subParts + 1] = tostring(p.baseName) end
    subParts[#subParts + 1] = status.status
    local out = { uid = p.uid, name = tostring(p.name or "?"), sub = table.concat(subParts, sep()), statusColor = status.color,
        health = tonumber(p.health), away = p.away == true, onMission = away, chips = P.chips(p), pills = {}, rows = {} }
    if p.bitten then out.pills[#out.pills + 1] = { text = J.t("IGUI_ALJ_Faction_Pill_Bitten", tostring(p.bitten) .. "%"), color = P.colors.red } end
    -- where they're from; the specialty here only while training fills the Training row
    local fromParts = {}
    if p.from ~= nil then fromParts[#fromParts + 1] = J.t("IGUI_ALJ_Person_From", tostring(p.from)) end
    if type(p.training) == "table" and p.specialtyName ~= nil then fromParts[#fromParts + 1] = J.t("IGUI_ALJ_Faction_Specialty", J.shown(p.specialtyName)) end
    if #fromParts > 0 then out.from = table.concat(fromParts, sep()) end
    local attention = F.attention(p)
    if #attention > 0 then out.attention = J.t("IGUI_ALJ_Person_Attention", F.attentionText(attention)) end
    if F.onSchedule(p, base) then
        out.today = { uid = p.uid, cells = F.todayCells(p, base, report, opts.draft), link = J.t("IGUI_ALJ_People_OpenSchedule") }
        for _, cell in ipairs(out.today.cells) do cell.range = P.hours(cell.shift) end
    end
    local rows = out.rows
    -- the rows a click changes: each opens the menu the old buttons opened
    local kit = F.kitLines(p, base)
    rows[#rows + 1] = { id = "weapon", label = J.t("IGUI_ALJ_People_Row_Weapon"), value = kit[1] and kit[1].text or J.t("IGUI_ALJ_Person_NoWeapon"),
        color = kit[1] and kit[1].color or nil, action = "weapon", off = not home or nil }
    for i = 2, #kit do rows[#rows + 1] = { id = "kit" .. i, value = kit[i].text, color = kit[i].color, right = kit[i].right } end
    rows[#rows + 1] = { id = "clothes", label = J.t("IGUI_ALJ_People_Row_Clothes"), value = P.clothesText(p), action = "clothes", off = not home or nil }
    if out.today ~= nil then
        local role = F.roleLine(p, base, report)
        if role ~= nil then
            rows[#rows + 1] = { id = "role", label = J.t("IGUI_ALJ_People_Row_Role"), value = role.text, color = role.color ~= F.colors.text and N.colors.muted or nil,
                action = "role" }
            if role.why ~= nil then rows[#rows + 1] = { id = "roleWhy", value = role.why, color = N.colors.warn } end
        end
    else
        P.tirednessRows(p, base, rows, home)
    end
    rows[#rows + 1] = { id = "room", label = J.t("IGUI_ALJ_People_Row_Room"), value = p.roomName ~= nil and tostring(p.roomName) or J.t("IGUI_ALJ_Faction_AnyRoom"),
        action = "room", off = not home or nil }
    rows[#rows + 1] = { id = "training", label = J.t("IGUI_ALJ_People_Row_Training"), value = P.trainingText(p), action = "train",
        off = not (home and p.missionId == nil) or nil }
    if p.trainNoShift == true then rows[#rows + 1] = { id = "trainWhy", value = J.t("IGUI_ALJ_Person_TrainNoShift"), color = N.colors.warn } end
    -- what they're doing, how they are, what feeds them
    rows[#rows + 1] = { id = "now", label = J.t("IGUI_ALJ_People_Row_Now"), value = P.nowText(p, opts) }
    local needs, needsColor, ate = P.needsText(p)
    rows[#rows + 1] = { id = "needs", label = J.t("IGUI_ALJ_People_Row_Needs"), value = needs, color = needsColor, right = ate }
    rows[#rows + 1] = { id = "food", label = J.t("IGUI_ALJ_People_Row_Food"), value = p.away and J.t("IGUI_ALJ_Person_AsOfLeaving") or F.foodText(base, report),
        color = N.colors.muted }
    local bandages, bandageColor = P.bandagesText(p, base)
    rows[#rows + 1] = { id = "bandages", label = J.t("IGUI_ALJ_People_Row_Bandages"), value = bandages, color = bandageColor }
    return out
end

-- ---------------------------------------------------------------- clothes (Residents/Dress.lua)
-- The Clothes row's value: "Store: 3 slots" while any slot has store clothes, "Taken off: 1" for slots only taken off,
-- else "Profile".
function P.clothesText(p)
    local store, off = 0, 0
    for _, v in pairs(list(type(p) == "table" and p.clothes or nil)) do
        if v == "none" then off = off + 1 else store = store + 1 end
    end
    if store > 0 then return J.t("IGUI_ALJ_People_ClothesStore", store) end
    if off > 0 then return J.t("IGUI_ALJ_People_ClothesOff", off) end
    return J.t("IGUI_ALJ_People_ClothesProfile")
end

-- The Clothes... picker as menu data (FactionWindow.lua buildMenu): a submenu per body slot (ClothingSlots.groups) with
-- what they wear there now (each "Take off ..."), the base's Clothing store items for that slot, and "Profile default".
-- Picks are factionAction args ({ op = "dress", uid, location, item } or { op = "dress", uid, group, item = "default" }).
-- b: the base's report row (clothingStores, clothesStock).
function P.clothesMenu(p, b)
    local S = J.ClothingSlots
    if type(p) ~= "table" or type(b) ~= "table" or S == nil then return nil end
    local uid, rows, tip = p.uid, {}, J.t("IGUI_ALJ_Clothes_Tip")
    local given = list(p.clothes)
    local anyGiven = false
    for _ in pairs(given) do anyGiven = true end
    local hasStore = (tonumber(b.clothingStores) or 0) > 0 or b.quartersStores == true   -- (every container in Quarters on)
    if not hasStore then
        rows[#rows + 1] = { label = J.t("IGUI_ALJ_Clothes_NoStore", tostring(b.name)), why = J.t("IGUI_ALJ_Clothes_NoStoreHow") }
        if anyGiven then rows[#rows + 1] = { label = J.t("IGUI_ALJ_Clothes_DefaultAll"), pick = { op = "dress", uid = uid, group = "all", item = "default" }, tip = tip } end
        return rows
    end
    local stock = type(b.clothesStock) == "table" and b.clothesStock or nil
    for _, g in ipairs(S.groups) do
        local sub, names = {}, {}
        for _, w in ipairs(list(p.wear)) do
            if w.g == g then
                local name = F.itemName(w.t)
                names[#names + 1] = name
                sub[#sub + 1] = { label = J.t("IGUI_ALJ_Clothes_TakeOff", name), pick = { op = "dress", uid = uid, location = w.loc, item = "none" }, tip = tip }
            end
        end
        local items = stock and list(stock[g]) or {}
        for _, it in ipairs(items) do
            sub[#sub + 1] = { label = J.t("IGUI_ALJ_Clothes_InStore", F.itemName(it.t, it.name), tonumber(it.n) or 0)
                .. (given[it.loc] == it.t and J.t("IGUI_ALJ_Faction_Now") or ""), pick = { op = "dress", uid = uid, location = it.loc, item = it.t }, tip = tip }
        end
        if stock == nil or stock.counted == false and #items == 0 then
            sub[#sub + 1] = { label = J.t("IGUI_ALJ_Faction_StoreUnchecked"), why = J.t("IGUI_ALJ_Clothes_UncheckedWhy") }
        elseif #items == 0 then
            sub[#sub + 1] = { label = J.t("IGUI_ALJ_Clothes_NoneInStore"), why = J.t("IGUI_ALJ_Clothes_NoneInStoreWhy", J.t(S.nameKeys[g])) }
        end
        local givenHere = false
        for loc in pairs(given) do if S.groupOf(loc) == g then givenHere = true end end
        if givenHere then
            sub[#sub + 1] = { label = J.t("IGUI_ALJ_Clothes_Default"), pick = { op = "dress", uid = uid, group = g, item = "default" }, tip = tip }
        else
            sub[#sub + 1] = { label = J.t("IGUI_ALJ_Clothes_Default") .. J.t("IGUI_ALJ_Faction_Now"), why = J.t("IGUI_ALJ_Clothes_DefaultNow") }
        end
        local label = J.t(S.nameKeys[g])
        if #names > 0 then label = J.t("IGUI_ALJ_Clothes_SlotWearing", label, table.concat(names, ", ")) end
        rows[#rows + 1] = { label = label, sub = sub, tip = tip }
    end
    return rows
end

-- The texts of a sheet, one line each ("Label value [right]"), for the tests and the full test.
function P.texts(model)
    local out = {}
    if type(model) ~= "table" then return out end
    if model.empty then out[1] = model.empty return out end
    out[#out + 1] = model.name .. " [" .. tostring(model.sub) .. "]"
    for _, pill in ipairs(model.pills or {}) do out[#out + 1] = "[" .. pill.text .. "]" end
    if model.from then out[#out + 1] = model.from end
    if model.attention then out[#out + 1] = model.attention end
    for _, chip in ipairs(model.chips or {}) do out[#out + 1] = "(" .. chip.text .. ")" end
    if model.today then
        local cells = {}
        for _, cell in ipairs(model.today.cells) do cells[#cells + 1] = tostring(cell.range) .. " " .. tostring(cell.text) .. (cell.now and " (now)" or "") end
        out[#out + 1] = "TODAY " .. table.concat(cells, " | ")
    end
    for _, row in ipairs(model.rows or {}) do
        out[#out + 1] = (row.label and (row.label .. " ") or "") .. tostring(row.value) .. (row.right and (" [" .. row.right .. "]") or "")
    end
    return out
end

-- ---------------------------------------------------------------- the Actions menu
-- Everything the old button rows did that isn't a row of the sheet, as menu data (FactionWindow.lua buildMenu): rows of
-- { label, pick, why, sub, tip }. A pick is one of { op = "mission", kind, size } / { op = "recall" } / { op = "routine",
-- kind, size } / { op = "move", baseId } / { op = "schedule" } / { op = "leave" }, or the name menu's own (F.nameMenuRows:
-- { lock } / { clear } / { preset, job }).
P.missionKinds = { { "IGUI_ALJ_Faction_MissionPick_Scavenge", "scavenge" }, { "IGUI_ALJ_Faction_MissionPick_Patrol", "patrol" },
    { "IGUI_ALJ_Faction_MissionPick_Escort", "escort" }, { "IGUI_ALJ_Faction_MissionPick_PatrolArea", "patrolArea" },
    { "IGUI_ALJ_Faction_MissionPick_Hunt", "hunt" }, { "IGUI_ALJ_Faction_MissionPick_Trade", "trade" } }
P.routineKinds = { scavenge = true, patrol = true, patrolArea = true }   -- (the others need you there, or a target picked at the time)
P.partyMax = 4

local function partyRows(op, kind)
    local out = {}
    for n = 1, P.partyMax do
        out[n] = { label = n == 1 and J.t("IGUI_ALJ_Faction_Party_JustThem") or J.t("IGUI_ALJ_Faction_Party_More", n - 1), pick = { op = op, kind = kind, size = n } }
    end
    return out
end

function P.actionRows(p, base, report)
    if type(p) ~= "table" then return nil end
    report = type(report) == "table" and report or {}
    local free = not p.away and p.missionId == nil
    local busy = (not free) and J.t("IGUI_ALJ_People_WhyAway") or nil
    local rows = { { label = tostring(p.name or "?"), head = true } }
    local missions = {}
    for _, k in ipairs(P.missionKinds) do missions[#missions + 1] = { label = J.t(k[1]), sub = partyRows("mission", k[2]) } end
    rows[#rows + 1] = { label = J.t("IGUI_ALJ_People_Act_Mission"), sub = free and missions or nil, why = busy }
    if p.missionId ~= nil then rows[#rows + 1] = { label = J.t("IGUI_ALJ_Faction_Btn_Recall"), pick = { op = "recall" } } end
    local routines = {}
    for _, k in ipairs(P.missionKinds) do
        if P.routineKinds[k[2]] then routines[#routines + 1] = { label = J.t(k[1]), sub = partyRows("routine", k[2]) } end
    end
    routines[#routines + 1] = { label = J.t("IGUI_ALJ_People_Act_Cleanup"), pick = { op = "routine" } }
    local routineWhy = (report.routinesOn == false and J.t("IGUI_ALJ_Routine_Off")) or (p.away and busy) or nil
    rows[#rows + 1] = { label = J.t("IGUI_ALJ_Faction_Btn_Routine"), sub = routineWhy == nil and routines or nil, why = routineWhy }
    local moves = {}
    local home = p.baseId or (type(base) == "table" and base.id or nil)
    for _, b in ipairs(list(report.bases)) do
        if type(b) == "table" and b.id ~= home then moves[#moves + 1] = { label = tostring(b.name), pick = { op = "move", baseId = b.id } } end
    end
    local moveWhy = busy or (#moves == 0 and J.t("IGUI_ALJ_People_WhyOneBase")) or nil
    rows[#rows + 1] = { label = J.t("IGUI_ALJ_People_Act_Move"), sub = moveWhy == nil and moves or nil, why = moveWhy }
    if F.onSchedule(p, base) then
        for i, r in ipairs(F.nameMenuRows(p, base, report) or {}) do
            if i > 1 then rows[#rows + 1] = r end   -- (its first row is the name)
        end
        rows[#rows + 1] = { label = J.t("IGUI_ALJ_People_OpenSchedule"), pick = { op = "schedule" } }
    end
    -- (someone the list shows at home who isn't there: Lost.lua on the server; it answers when they're here after all)
    rows[#rows + 1] = { label = J.t("IGUI_ALJ_People_Act_BringHome"), pick = free and { op = "bringHome" } or nil, why = busy }
    rows[#rows + 1] = { label = J.t("IGUI_ALJ_People_Act_Leave"), pick = (not p.away) and { op = "leave" } or nil, why = p.away and busy or nil }
    return rows
end

-- ---------------------------------------------------------------- the section's layout
local function comboW(texts, least, most)
    local w = 0
    for _, text in ipairs(texts) do w = math.max(w, F.textW(UIFont.Small, text)) end
    return math.max(least or 0, math.min(most or 100000, w + 36))
end

-- The two selects over the list: who (Everyone / Here / Away / Needs attention) and the base.
function P.filterItems(report)
    local bases, who = { J.t("IGUI_ALJ_Faction_Filter_AllBases") }, {}
    for _, b in ipairs(list(type(report) == "table" and report.bases or nil)) do bases[#bases + 1] = tostring(b.name) end
    for _, id in ipairs(F.filters) do who[#who + 1] = J.t("IGUI_ALJ_Faction_Filter_" .. id) end
    return { { id = "whoFilter", w = comboW(who, 90) }, { id = "baseFilter", w = comboW(bases, 90, 200) } }
end

-- A list row's height: the name (medium) over the role line.
function P.rowH(m) return m.medium + m.small + 14 end

-- The section laid out in w x h: { listW, search = { label, x, y, w, h }, items = { [id] = { x, y, w, h } }, list, sheet,
-- divider, apply / undo (with Apply and Undo for the TODAY tiles' draft: some base on the schedule) }.
function P.layout(m, w, h, filters, withApply)
    local pad, gap = F.pad, F.gap
    local listW = math.max(P.listMinW, math.min(P.listMaxW, math.floor(w * 0.31)))
    local out = { listW = listW, items = {} }
    out.search = { labelY = pad, x = pad, y = pad + m.small + 4, w = listW, h = m.btn }
    local fy = out.search.y + m.btn + gap
    local placed, filtersH = F.flow({ filters or {} }, listW, m.btn)
    for _, c in ipairs(placed) do out.items[c.item.id] = { x = pad + c.x, y = fy + c.y, w = c.w, h = m.btn } end
    local ly = fy + filtersH + gap
    out.list = { x = pad, y = ly, w = listW, h = math.max(P.rowH(m), h - ly - pad) }
    out.divider = pad + listW + math.floor(pad / 2)
    local sx = pad + listW + pad
    local below = withApply and (m.btn + gap) or 0
    out.sheet = { x = sx, y = pad, w = math.max(100, w - sx - pad), h = math.max(m.btn, h - 2 * pad - below) }
    if withApply then
        local apply = math.max(60, F.textW(UIFont.Small, J.t("IGUI_ALJ_Roster_BtnApply", 99)) + 16)
        local undo = math.max(60, F.textW(UIFont.Small, J.t("IGUI_ALJ_Roster_BtnUndo")) + 16)
        out.apply = { x = w - pad - apply, y = h - pad - m.btn, w = apply, h = m.btn }
        out.undo = { x = out.apply.x - gap - undo, y = out.apply.y, w = undo, h = m.btn }
    end
    out.filtersH = filtersH
    return out
end

-- What is wrong with a section layout, as words (empty: it fits): something outside the section or over something else.
function P.problems(m, lay, w, h)
    local out, boxes = {}, {}
    for id, box in pairs(lay.items) do boxes[#boxes + 1] = { id = id, x = box.x, y = box.y, w = box.w, h = box.h } end
    table.sort(boxes, function(a, b) return a.id < b.id end)
    boxes[#boxes + 1] = { id = "search", x = lay.search.x, y = lay.search.y, w = lay.search.w, h = lay.search.h }
    boxes[#boxes + 1] = { id = "list", x = lay.list.x, y = lay.list.y, w = lay.list.w, h = lay.list.h }
    boxes[#boxes + 1] = { id = "sheet", x = lay.sheet.x, y = lay.sheet.y, w = lay.sheet.w, h = lay.sheet.h }
    if lay.apply then
        boxes[#boxes + 1] = { id = "apply", x = lay.apply.x, y = lay.apply.y, w = lay.apply.w, h = lay.apply.h }
        boxes[#boxes + 1] = { id = "undo", x = lay.undo.x, y = lay.undo.y, w = lay.undo.w, h = lay.undo.h }
    end
    for i, a in ipairs(boxes) do
        if a.x < F.pad - 0.5 or a.y < F.pad - 0.5 or a.x + a.w > w - F.pad + 0.5 or a.y + a.h > h - F.pad + 0.5 then out[#out + 1] = a.id .. " outside" end
        for j = i + 1, #boxes do
            local b = boxes[j]
            if a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h then out[#out + 1] = a.id .. " over " .. b.id end
        end
    end
    if lay.list.h < 3 * P.rowH(m) then out[#out + 1] = "list too short" end
    return out
end

-- ---------------------------------------------------------------- the sheet's layout
-- The width a TODAY tile needs for its text: the hours (with "now"), the cell's text in the medium font and the draft mark.
function P.tileNeed(cells)
    local need = 0
    for _, cell in ipairs(type(cells) == "table" and cells or {}) do
        local hours = cell.now and J.t("IGUI_ALJ_People_TileNow", tostring(cell.range or "")) or tostring(cell.range or "")
        local mark = cell.draft and (F.textW(UIFont.Small, J.t(F.draftMark)) + 6) or 0
        need = math.max(need, F.textW(UIFont.Small, hours) + 20, F.textW(UIFont.Medium, tostring(cell.text or "")) + 20 + mark)
    end
    return need
end

-- Everything in a sheet w x h, in its own coordinates (the right column before scrolling): { pad, portrait = { x, y, w,
-- h }, health = { y, barY }, chips = { { x, y, w, h, chip } }, rx, rw, name, actions = { x, y, w, h }, attention = { lines,
-- y }, today = { y, tilesY, tiles = { { x, y, w, h, cell } }, link = { x, y, w, h } }, details (the heading's y), rows = { {
-- y, h, lines, row, labelW } }, contentH, hits = { { kind, x, y, w, h, ... } } }. Sizes come from the font.
function P.sheetLayout(m, w, h, model)
    local pad = math.max(12, math.floor(m.small * 0.75))
    local colGap = math.max(12, math.floor(m.small * 1.1))
    local out = { pad = pad, hits = {}, model = model }
    local function hit(kind, x, y, hw, hh, extra)
        local box = { kind = kind, x = x, y = y, w = hw, h = hh }
        for k, v in pairs(extra or {}) do box[k] = v end
        out.hits[#out.hits + 1] = box
        return box
    end
    -- the portrait column: the portrait, Health with its bar, the wound chips
    local pw = math.max(P.portraitMinW, math.min(P.portraitMaxW, math.floor(w * 0.3)))
    local chipH = m.small + 6
    local chips, cx, cy, rowsUsed = {}, 0, 0, 1
    for _, chip in ipairs(type(model.chips) == "table" and model.chips or {}) do
        local cw = math.min(pw, F.textW(UIFont.Small, chip.text) + 16)
        if cx > 0 and cx + cw > pw then cx, cy, rowsUsed = 0, cy + chipH + 6, rowsUsed + 1 end
        chips[#chips + 1] = { x = cx, y = cy, w = cw, h = chipH, chip = chip }
        cx = cx + cw + 6
    end
    local chipsH = #chips > 0 and (cy + chipH) or 0
    local healthH = m.small + 4 + 8
    local ph = math.floor(pw * 1.35)
    local room = h - 2 * pad - 10 - healthH - (chipsH > 0 and (10 + chipsH) or 0)
    ph = math.max(math.min(ph, room), math.floor(m.small * 3))
    out.portrait = { x = pad, y = pad, w = pw, h = ph }
    out.health = { y = pad + ph + 10, barY = pad + ph + 10 + m.small + 4 }
    local chipsY = out.health.barY + 8 + 10
    out.chips = {}
    for _, c in ipairs(chips) do out.chips[#out.chips + 1] = { x = pad + c.x, y = chipsY + c.y, w = c.w, h = c.h, chip = c.chip } end
    out.columnH = chipsY + chipsH - (chipsH > 0 and 0 or 10) + pad
    -- the right column
    local rx = pad + pw + colGap
    local rw = math.max(60, w - rx - pad)
    out.rx, out.rw = rx, rw
    local y = pad
    local actionsText = J.t("IGUI_ALJ_People_Actions")
    local aw, ah = F.textW(UIFont.Small, actionsText) + 32, m.btn + 4
    out.actions = hit("actions", rx + rw - aw, y, aw, ah, { text = actionsText })
    out.name = { y = y, w = math.max(20, rw - aw - 12) }
    out.subY = y + m.large + 2
    y = y + math.max(m.large + 2 + m.small, ah) + 8
    out.attention = { y = y, lines = {} }
    if model.attention ~= nil then
        out.attention.lines = F.wrap(model.attention, UIFont.Small, rw)
        y = y + #out.attention.lines * (m.small + 2) + 6
    end
    if model.from ~= nil or #(model.pills or {}) > 0 then
        out.fromY = y
        y = y + m.small + 8
    end
    y = y + 6
    if model.today ~= nil then
        -- three across; one under another when three across can't hold their text (a large font in a narrow sheet)
        local tg = 8
        local th = 8 + m.small + 2 + m.medium + 8
        local need = P.tileNeed(model.today.cells)
        local tw = math.floor((rw - 2 * tg) / 3)
        local stacked = tw < need
        if stacked then tw = rw end
        out.today = { y = y, tiles = {}, need = need, stacked = stacked }
        local linkW = F.textW(UIFont.Small, model.today.link)
        out.today.link = hit("schedule", rx + rw - linkW, y - 3, linkW, m.small + 6, { uid = model.today.uid })
        y = y + m.small + 6
        out.today.tilesY = y
        for i, cell in ipairs(model.today.cells) do
            local tx, ty = rx + (i - 1) * (tw + tg), y
            if stacked then tx, ty = rx, y + (i - 1) * (th + tg) end
            out.today.tiles[i] = hit("tile", tx, ty, tw, th, { cell = cell, shift = cell.shift, uid = model.today.uid })
        end
        local n = #model.today.cells
        y = y + (stacked and (n * th + math.max(0, n - 1) * tg) or th) + 16
    end
    out.details = y
    y = y + m.small + 6
    local labelW = 0
    for _, row in ipairs(model.rows) do
        if row.label then labelW = math.max(labelW, F.textW(UIFont.Small, row.label)) end
    end
    labelW = labelW + 16
    out.labelW = labelW
    local chevW = F.textW(UIFont.Small, ">") + 8
    local lineH = m.small + 2
    out.rows = {}
    for _, row in ipairs(model.rows) do
        local r = P.rowLayout(row, rw, labelW, chevW, lineH)
        r.y = y
        out.rows[#out.rows + 1] = r
        if row.action ~= nil and not row.off then hit("row", rx, y, rw, r.h, { action = row.action, id = row.id }) end
        y = y + r.h
    end
    out.chevW = chevW
    out.contentH = y + pad
    return out
end

-- One detail row in a column rw wide: { h, lines, row, valueW, rightW, stacked }. Beside its label, the value right-aligned
-- and the note (row.right) after it; stacked - the label on its own line, the value across the column under it, the note
-- on the line after - when beside the label the value would get less than P.rowStackShare of the column or wrap to more
-- than P.rowSideLines lines that stacking would shorten (a large font in a narrow sheet).
P.rowStackShare, P.rowSideLines = 0.45, 2
function P.rowLayout(row, rw, labelW, chevW, lineH)
    local rightW = row.right and (F.textW(UIFont.Small, row.right) + 12) or 0
    local valueW = rw - labelW - chevW - rightW
    local lines = valueW > 0 and F.wrap(row.value, UIFont.Small, valueW) or nil
    local wideW = math.max(40, rw - chevW)
    local stacked = lines == nil or valueW < rw * P.rowStackShare
    local wide
    if not stacked and #lines > P.rowSideLines then
        wide = F.wrap(row.value, UIFont.Small, wideW)
        stacked = #wide < #lines
    end
    if stacked then
        lines = wide or F.wrap(row.value, UIFont.Small, wideW)
        local h = ((row.label and 1 or 0) + #lines + (row.right and 1 or 0)) * lineH + 12
        return { h = h, lines = lines, row = row, valueW = wideW, rightW = 0, stacked = true }
    end
    return { h = #lines * lineH + 12, lines = lines, row = row, valueW = valueW, rightW = rightW, stacked = false }
end

-- The hit box under (x, y) of the sheet (y already in the column's coordinates for the scrolling parts), or nil.
function P.hit(lay, x, y, scroll)
    for _, box in ipairs(lay and lay.hits or {}) do
        local by = box.y - (scroll or 0)
        if x >= box.x and x < box.x + box.w and y >= by and y < by + box.h then return box end
    end
    return nil
end

-- How far the right column can scroll in a sheet h tall.
function P.maxScroll(lay, h)
    return math.max(0, (lay and lay.contentH or 0) - (tonumber(h) or 0))
end

-- The right column's scroll bar while it doesn't fit a sheet h tall (nil when it does): a track down the column's right
-- edge, in the gap before the sheet's edge, and a thumb as long as the share shown (at least a line), where the scroll is.
function P.scrollBar(lay, h, scroll)
    local most = P.maxScroll(lay, h)
    if most <= 0 then return nil end
    local w = 3
    local x = lay.rx + lay.rw + math.max(2, math.floor((lay.pad - w) / 2))
    local thumbH = math.max(F.fontH(UIFont.Small), math.floor(h * h / lay.contentH))
    local y = math.floor((h - thumbH) * math.max(0, math.min(1, (scroll or 0) / most)))
    return { x = x, w = w, trackH = h, y = y, h = thumbH }
end

-- ---------------------------------------------------------------- clicks
-- A click on the sheet: the Actions button opens the Actions menu, a tile the cell menu (the right button puts Free
-- there), "Open in Schedule" the Schedule section on them, a row its menu. Returns the box it acted on.
function P.click(W, el, x, y, right)
    local last = P.lastLayout
    if last == nil or last.el ~= el then return nil end
    local box = P.hit(last.layout, x, y, P.scroll)
    if box == nil then return nil end
    if right then
        if box.kind == "tile" then W.editCell(box.uid, box.shift, { k = "free" }) return box end
        return nil
    end
    if box.kind == "actions" then W.actionsMenu()
    elseif box.kind == "tile" then W.cellMenu(box.uid, box.shift)
    elseif box.kind == "schedule" then W.openSchedule(box.uid)
    elseif box.kind == "row" then W.rowMenu(box.action) end
    return box
end

function P.wheel(el, del)
    local last = P.lastLayout
    local _, h = J.call(el, "getHeight")
    local most = last ~= nil and P.maxScroll(last.layout, h) or 0
    P.scroll = math.max(0, math.min(most, P.scroll + (tonumber(del) or 0) * 3 * (F.fontH(UIFont.Small) + 2)))
    return true
end

-- ---------------------------------------------------------------- drawing
local clip = F.clip
P.clip = clip

local function write(el, text, x, y, c, font) el:drawText(tostring(text), x, y, c[1], c[2], c[3], 1, font or UIFont.Small) end
local function frame(el, x, y, w, h, fill, edge, a)
    if J.Style and J.Style.frame(el, x, y, w, h, fill, edge) then return end   -- (A-Life 1.5: its well)
    el:drawRect(x, y, w, h, a or 0.9, fill[1], fill[2], fill[3])
    el:drawRectBorder(x, y, w, h, 1, edge[1], edge[2], edge[3])
end
local function healthTone(v)
    if v == nil then return N.colors.muted end
    if v >= 70 then return P.colors.green elseif v >= 35 then return P.colors.mid end
    return P.colors.red
end

-- A list row: the selected one in the selection green with the tan edge; the name (with "!" when they need a look) over the role and post,
-- the status at the right in its colour; someone away dimmed.
function P.drawRow(el, top, p, width, selected, m, base, report)
    local NC = N.colors
    local h = P.rowH(m)
    if selected then
        el:drawRect(0, top, width, h, 1, P.colors.selected[1], P.colors.selected[2], P.colors.selected[3])
        el:drawRect(0, top, N.edge, h, 1, NC.accent[1], NC.accent[2], NC.accent[3])
    end
    if type(p.listRow) ~= "table" then p.listRow = P.listRow(p, base, report) end
    local row = p.listRow
    local inset = 14
    local statusW = math.min(math.floor(width * 0.45), F.textW(UIFont.Small, row.status))
    local status = clip(row.status, UIFont.Small, math.floor(width * 0.45))
    local midY = top + math.floor((h - m.small) / 2)
    el:drawTextRight(status, width - inset, midY, row.color[1], row.color[2], row.color[3], 1, UIFont.Small)
    local nameC = row.away and P.colors.dim or NC.name
    local room = math.max(20, width - 2 * inset - statusW - 10)
    local markW = row.attn and (F.textW(UIFont.Medium, "!") + 6) or 0
    local name = clip(row.name, UIFont.Medium, math.max(20, room - markW))
    local y = top + 7
    write(el, name, inset, y, nameC, UIFont.Medium)
    if row.attn then write(el, "!", inset + F.textW(UIFont.Medium, name) + 6, y, NC.warn, UIFont.Medium) end
    if row.sub ~= "" then write(el, clip(row.sub, UIFont.Small, room), inset, y + m.medium + 1, row.away and P.colors.dim or NC.muted) end
end

-- A drawn figure where the portrait would be (nobody near: their body isn't loaded on this machine).
local function silhouette(el, box)
    local c = P.colors.figure
    local u = math.max(2, math.floor(math.min(box.w / 6, box.h / 11.5)))
    local cx = box.x + math.floor(box.w / 2)
    local base = box.y + box.h - u
    local top = base - 11 * u
    el:drawRect(cx - u, top, 2 * u, 2 * u, 1, c[1], c[2], c[3])                  -- head
    el:drawRect(cx - math.floor(1.5 * u), top + 2 * u + 1, 3 * u, 4 * u, 1, c[1], c[2], c[3])   -- body
    el:drawRect(cx - 2 * u, top + 2 * u + 1, math.floor(u / 2) + 1, 4 * u, 1, c[1], c[2], c[3])  -- arms
    el:drawRect(cx + 2 * u - math.floor(u / 2) - 1, top + 2 * u + 1, math.floor(u / 2) + 1, 4 * u, 1, c[1], c[2], c[3])
    el:drawRect(cx - math.floor(1.5 * u), top + 6 * u + 1, u, 5 * u - 1, 1, c[1], c[2], c[3])   -- legs
    el:drawRect(cx + math.floor(0.5 * u), top + 6 * u + 1, u, 5 * u - 1, 1, c[1], c[2], c[3])
end

local function drawPortraitColumn(el, lay, model, m)
    local NC = N.colors
    local box = lay.portrait
    frame(el, box.x, box.y, box.w, box.h, P.colors.portrait, NC.panelEdge, 1)
    local live = P.portrait ~= nil and P.portrait.uid == model.uid and P.portrait.shell ~= nil
    if not live then silhouette(el, box) end
    local label = live and J.t("IGUI_ALJ_People_Live") or (model.onMission and J.t("IGUI_ALJ_People_AwayFigure") or J.t("IGUI_ALJ_People_NotNear"))
    write(el, clip(label, UIFont.Small, box.w - 16), box.x + 8, box.y + 6, P.colors.dim)
    local hy = lay.health.y
    write(el, J.t("IGUI_ALJ_People_Health"), box.x, hy, NC.muted)
    local value = model.away and "-" or (model.health ~= nil and tostring(model.health) or "?")
    el:drawTextRight(value, box.x + box.w, hy, NC.text[1], NC.text[2], NC.text[3], 1, UIFont.Small)
    el:drawRect(box.x, lay.health.barY, box.w, 8, 1, P.colors.rule[1], P.colors.rule[2], P.colors.rule[3])
    local frac = model.away and 0 or math.max(0, math.min(1, (model.health or 0) / 100))
    local tone = healthTone(model.health)
    if frac > 0 then el:drawRect(box.x, lay.health.barY, math.max(1, math.floor(box.w * frac)), 8, 1, tone[1], tone[2], tone[3]) end
    for _, c in ipairs(lay.chips) do
        if c.chip.bad then frame(el, c.x, c.y, c.w, c.h, P.colors.chipBad, P.colors.chipBadEdge, 1)
        else frame(el, c.x, c.y, c.w, c.h, P.colors.field, NC.panelEdge, 1) end
        write(el, clip(c.chip.text, UIFont.Small, c.w - 16), c.x + 8, c.y + 3, NC.text)
    end
end

local function drawTiles(el, lay, model, m, s, over)
    local NC = N.colors
    local today = lay.today
    write(el, J.t("IGUI_ALJ_People_TodayHead"), lay.rx, today.y - s, NC.muted)
    local link = today.link
    write(el, model.today.link, link.x, today.y - s, (over == link) and P.colors.hover or NC.accent)
    for _, t in ipairs(today.tiles) do
        local cell = t.cell
        local y = t.y - s
        local edge = cell.err and P.colors.red or (cell.now and P.colors.nowEdge or NC.panelEdge)
        local fill = cell.now and P.colors.nowTile or P.colors.field
        frame(el, t.x, y, t.w, t.h, fill, (over == t) and NC.accent or edge, 1)
        local hours = cell.now and J.t("IGUI_ALJ_People_TileNow", cell.range) or cell.range
        write(el, clip(hours, UIFont.Small, t.w - 20), t.x + 10, y + 8, NC.muted)
        local markW = 0
        if cell.draft then
            local mark = J.t(F.draftMark)
            markW = F.textW(UIFont.Small, mark) + 6
            local mc = cell.err and P.colors.red or NC.accent
            el:drawTextRight(mark, t.x + t.w - 8, y + 8, mc[1], mc[2], mc[3], 1, UIFont.Small)
        end
        local c = cell.dim and P.colors.dim or NC.text
        write(el, clip(cell.text, UIFont.Medium, t.w - 20 - markW), t.x + 10, y + 8 + m.small + 2, c, UIFont.Medium)
    end
end

local function drawRows(el, lay, model, m, s, over, h)
    local NC = N.colors
    write(el, J.t("IGUI_ALJ_People_DetailsHead"), lay.rx, lay.details - s, NC.muted)
    local right = lay.rx + lay.rw
    local lineH = m.small + 2
    for i, r in ipairs(lay.rows) do
        local y = r.y - s
        if y + r.h >= 0 and y <= h then
            local row = r.row
            el:drawRect(lay.rx, y, lay.rw, 1, 1, P.colors.rule[1], P.colors.rule[2], P.colors.rule[3])
            if i == #lay.rows then el:drawRect(lay.rx, y + r.h - 1, lay.rw, 1, 1, P.colors.rule[1], P.colors.rule[2], P.colors.rule[3]) end
            local clickable = row.action ~= nil and not row.off
            if clickable and over ~= nil and over.kind == "row" and over.id == row.id then
                el:drawRect(lay.rx, y + 1, lay.rw, r.h - 1, J.FactionStyle.alpha.over, NC.over[1], NC.over[2], NC.over[3])
            end
            if row.label then write(el, row.label, lay.rx, y + 6, NC.muted) end
            local c = row.off and P.colors.dim or (row.color or NC.text)
            if r.stacked then   -- (P.rowLayout: the value under the label, the note under the value)
                local vy = y + 6 + (row.label and lineH or 0)
                for j, line in ipairs(r.lines) do write(el, clip(line, UIFont.Small, r.valueW), lay.rx, vy + (j - 1) * lineH, c) end
                if row.right then write(el, clip(row.right, UIFont.Small, r.valueW), lay.rx, vy + #r.lines * lineH, P.colors.dim) end
            else
                local valueRight = right - lay.chevW - r.rightW
                for j, line in ipairs(r.lines) do
                    local text = clip(line, UIFont.Small, r.valueW)
                    el:drawTextRight(text, valueRight, y + 6 + (j - 1) * lineH, c[1], c[2], c[3], 1, UIFont.Small)
                end
                if row.right then
                    el:drawTextRight(row.right, right - lay.chevW, y + 6, P.colors.dim[1], P.colors.dim[2], P.colors.dim[3], 1, UIFont.Small)
                end
            end
            if clickable then el:drawTextRight(">", right, y + 6, NC.accent[1], NC.accent[2], NC.accent[3], 1, UIFont.Small) end
        end
    end
end

-- The sheet: the portrait column, then the right column (scrolled, cut to the sheet): name, Actions, TODAY, details.
function P.draw(el, W)
    local model = W.sheetModel
    if type(model) ~= "table" then return end
    local m = W.m or F.metrics()
    local NC = N.colors
    local _, w = J.call(el, "getWidth")
    local _, h = J.call(el, "getHeight")
    w, h = tonumber(w) or 0, tonumber(h) or 0
    if model.empty then
        P.lastLayout = nil
        write(el, model.empty, math.max(F.pad, math.floor((w - F.textW(UIFont.Small, model.empty)) / 2)), math.floor(h / 3), NC.muted)
        return
    end
    local lay = P.sheetLayout(m, w, h, model)
    P.lastLayout = { el = el, layout = lay }
    P.scroll = math.max(0, math.min(P.scroll, P.maxScroll(lay, h)))
    local s = P.scroll
    local over
    local _, inside = J.call(el, "isMouseOver")
    if inside == true then
        local _, mx = J.call(el, "getMouseX")
        local _, my = J.call(el, "getMouseY")
        over = P.hit(lay, tonumber(mx) or -1, tonumber(my) or -1, s)
    end
    drawPortraitColumn(el, lay, model, m)
    J.call(el, "setStencilRect", lay.rx, 0, lay.rw + lay.pad, h)
    -- name, the sub line, the Actions button
    write(el, clip(model.name, UIFont.Large, lay.name.w), lay.rx, lay.name.y - s, NC.name, UIFont.Large)
    write(el, clip(model.sub, UIFont.Small, lay.name.w), lay.rx, lay.subY - s, NC.muted)
    local a = lay.actions
    -- (drawn as the game's button looks in this palette: it scrolls with the sheet, which a child button could not)
    frame(el, a.x, a.y - s, a.w, a.h, (over == a) and NC.buttonOver or NC.button, (over == a) and NC.accent or NC.buttonEdge, J.FactionStyle.alpha.button)
    write(el, a.text, a.x + 10, a.y - s + math.floor((a.h - m.small) / 2), NC.text)
    local tx, ty = a.x + a.w - 16, a.y - s + math.floor(a.h / 2) - 2   -- (a small caret drawn: the fonts may lack one)
    for i = 0, 3 do el:drawRect(tx + i, ty + i, 7 - 2 * i, 1, 1, NC.text[1], NC.text[2], NC.text[3]) end
    for i, line in ipairs(lay.attention.lines) do write(el, line, lay.rx, lay.attention.y - s + (i - 1) * (m.small + 2), NC.warn) end
    if lay.fromY ~= nil then
        local x = lay.rx
        for _, pill in ipairs(model.pills or {}) do
            local pw = F.textW(UIFont.Small, pill.text) + 12
            frame(el, x, lay.fromY - s - 1, pw, m.small + 2, P.colors.chipBad, P.colors.chipBadEdge, 1)
            write(el, pill.text, x + 6, lay.fromY - s, pill.color)
            x = x + pw + 8
        end
        if model.from ~= nil then write(el, clip(model.from, UIFont.Small, math.max(20, lay.rx + lay.rw - x)), x, lay.fromY - s, P.colors.dim) end
    end
    if lay.today ~= nil then drawTiles(el, lay, model, m, s, over) end
    drawRows(el, lay, model, m, s, over, h)
    local bar = P.scrollBar(lay, h, s)
    if bar ~= nil then
        el:drawRect(bar.x, 0, bar.w, bar.trackH, 0.5, P.colors.rule[1], P.colors.rule[2], P.colors.rule[3])
        el:drawRect(bar.x, bar.y, bar.w, bar.h, 0.9, NC.muted[1], NC.muted[2], NC.muted[3])
    end
    J.call(el, "clearStencilRect")
end

-- ---------------------------------------------------------------- the portrait (ISUI3DModel, as A-Life's talk window)
-- What the body wears, as text: A-Life's clothing lists on the shell (its presentation sync and Clothes.redress keep them).
function P.dressSig(shell)
    local _, data = J.call(shell, "getModData")
    if type(data) ~= "table" then return "" end
    local parts = {}
    for _, key in ipairs({ "ProjectALifeClothingTypes", "ProjectALifeClothingTints" }) do
        local list = data[key]
        if type(list) == "table" then
            for i = 1, #list do parts[#parts + 1] = tostring(list[i]) end
        end
        parts[#parts + 1] = "|"
    end
    return table.concat(parts, ",")
end

-- Only while the NPC's body is loaded on this machine (W.findShell). The model is made once, given the shell of whoever
-- the sheet shows, and handed nothing (setCharacter(nil), hidden) when they go, the section hides or the window closes:
-- a zombie body the game reuses must never be drawn as someone else. Each frame it checks the body is still theirs, and
-- gives it the body again when what they wear changed (the model copies the clothes when it's given a character, as the
-- game's own character screen does on a clothing change).
function P.portraitFor(W, p)
    local shell = nil
    if type(p) == "table" and not p.away and type(W.findShell) == "function" then shell = W.findShell(p.uid) end
    if shell == nil or type(ISUI3DModel) ~= "table" or W.sheet == nil then
        P.releasePortrait()
        return false
    end
    local cur = P.portrait
    local lay = P.sheetLayout(W.m or F.metrics(), W.sheet.width or 400, W.sheet.height or 400, W.sheetModel or { rows = {} })
    local box = lay.portrait
    if cur ~= nil and cur.shell == shell and cur.uid == p.uid then   -- (the same body: only follow the box, wounds move it)
        P.placePortrait(cur.model, box)
        return true
    end
    local model = cur and cur.model or nil
    if model == nil then
        local ok, made = pcall(function()
            local mdl = ISUI3DModel:new(box.x + 1, box.y + 1, box.w - 2, box.h - 2)
            mdl:initialise()
            W.sheet:addChild(mdl)
            mdl:setIsometric(false)
            mdl:setDirection(IsoDirections.S)
            mdl:setDoRandomExtAnimations(false)
            mdl:setState("idle")
            mdl.prerender = function(self) J.call(self.javaObject, "setAnimate", false) end
            return mdl
        end)
        if not ok or made == nil then return false end
        model = made
    else
        P.placePortrait(model, box)
    end
    local ok = pcall(function() model:setCharacter(shell) end)
    if not ok then
        P.portrait = { model = model }
        P.releasePortrait()
        return false
    end
    J.call(model, "setVisible", true)
    P.portrait = { model = model, shell = shell, uid = p.uid, sig = P.dressSig(shell) }
    return true
end

-- The model inside the portrait's frame.
function P.placePortrait(model, box)
    J.call(model, "setX", box.x + 1)
    J.call(model, "setY", box.y + 1)
    J.call(model, "setWidth", box.w - 2)
    J.call(model, "setHeight", box.h - 2)
end

-- Hand the model nothing and hide it (it stays made, for the next person near).
function P.releasePortrait()
    local cur = P.portrait
    if cur == nil then return end
    if cur.model ~= nil then
        pcall(function() cur.model:setCharacter(nil) end)
        J.call(cur.model, "setVisible", false)
    end
    P.portrait = cur.model ~= nil and { model = cur.model } or nil
end

-- Forget the model with the window it was a child of.
function P.dropPortrait()
    P.releasePortrait()
    P.portrait = nil
end

-- Each frame: the body shown is still theirs (the game reuses zombie bodies once one is unloaded).
function P.checkPortrait()
    local cur = P.portrait
    if cur == nil or cur.shell == nil then return true end
    local _, data = J.call(cur.shell, "getModData")
    local _, square = J.call(cur.shell, "getCurrentSquare")
    local _, dead = J.call(cur.shell, "isDead")
    if type(data) ~= "table" or data.ProjectALifeUID ~= cur.uid or square == nil or dead == true then
        P.releasePortrait()
        return false
    end
    local sig = P.dressSig(cur.shell)
    if sig ~= cur.sig and cur.model ~= nil then
        cur.sig = sig
        pcall(function() cur.model:setCharacter(cur.shell) end)
    end
    return true
end

-- ---------------------------------------------------------------- the widgets
-- The section's children in its panel: the search box, the two selects, the list, the sheet, and Apply / Undo for the
-- TODAY tiles' draft where some base is on the schedule. W keeps them by the old names (W.list, W.whoFilter,
-- W.baseFilter, W.applyBtnP, W.undoBtnP) so the rest of the window and its tests read them as before.
function P.build(W, panel, plan)
    local m = plan.m
    local lay = P.layout(m, plan.w, plan.inner, P.filterItems(W.report), F.scheduleWorld(W.report))
    W.peopleLay = lay
    local NC = N.colors
    local base = panel.prerender
    panel.prerender = function(self)
        if type(base) == "function" then base(self) end
        pcall(function()
            write(self, J.t("IGUI_ALJ_People_Search"), lay.search.x, lay.search.labelY, NC.muted)
            self:drawRect(lay.divider, 0, 1, plan.inner, 1, NC.panelEdge[1], NC.panelEdge[2], NC.panelEdge[3])
        end)
    end
    if type(ISTextEntryBox) == "table" then
        local entry = ISTextEntryBox:new(W.filter.query or "", lay.search.x, lay.search.y, lay.search.w, lay.search.h)
        entry:initialise()
        entry:instantiate()
        J.call(entry, "setPlaceholderText", J.t("IGUI_ALJ_People_SearchHint"))
        J.FactionStyle.entry(entry)
        entry.target, entry.onTextChangeFunction = W, W.onSearch   -- (ISTextEntryBox:onTextChange calls it with the target)
        panel:addChild(entry)
        W.search = entry
    end
    local function combo(id)
        local at = lay.items[id]
        local c = ISComboBox:new(at.x, at.y, at.w, m.btn, W, W.onFilter)
        c:initialise()
        J.FactionStyle.combo(c)
        panel:addChild(c)
        W[id] = c
        return c
    end
    combo("whoFilter")
    combo("baseFilter")
    for _, id in ipairs(F.filters) do W.whoFilter:addOptionWithData(J.t("IGUI_ALJ_Faction_Filter_" .. id), id) end
    W.whoFilter.selected = 1
    for i, id in ipairs(F.filters) do if id == W.filter.who then W.whoFilter.selected = i end end
    -- the list: the design's rows; a click selects (and outlines them in the world, W.onPersonClick)
    local l = ISScrollingListBox:new(lay.list.x, lay.list.y, lay.list.w, lay.list.h)
    l:initialise()
    l:instantiate()
    l.itemheight = P.rowH(m)
    l.font = UIFont.Small
    J.FactionStyle.list(l)
    l.doDrawItem = function(self, top, item)
        local height = self.itemheight
        if (top + self:getYScroll() + height < 0) or (top + self:getYScroll() >= self.height) then return top + height end
        local width = self:getWidth() - (self.vscroll and self.vscroll:getWidth() or 0)
        if type(item.item) == "table" then
            local p = item.item
            pcall(P.drawRow, self, top, p, width, self.selected == item.index, W.m or m, W.baseById and W.baseById[p.baseId] or nil, W.report)
        else
            write(self, clip(item.text, UIFont.Small, width - 2 * F.pad), F.pad, top + math.floor((height - m.small) / 2), NC.muted)
        end
        return top + height
    end
    panel:addChild(l)
    W.list = l
    W.list:setOnMouseDownFunction(W, W.onPersonClick)
    -- the sheet
    local sheet = ISPanel:new(lay.sheet.x, lay.sheet.y, lay.sheet.w, lay.sheet.h)
    sheet:initialise()
    sheet.background = false
    local sheetBase = sheet.prerender
    sheet.prerender = function(self)
        if type(sheetBase) == "function" then sheetBase(self) end
        pcall(P.checkPortrait)
        pcall(P.draw, self, W)
    end
    sheet.onMouseDown = function(self, x, y) pcall(P.click, W, self, x, y, false) return true end
    sheet.onRightMouseUp = function(self, x, y) pcall(P.click, W, self, x, y, true) return true end
    sheet.onMouseWheel = function(self, del) return P.wheel(self, del) end
    panel:addChild(sheet)
    W.sheet = sheet
    P.portrait, P.scroll = nil, 0
    W.applyBtnP, W.undoBtnP = nil, nil
    if lay.apply ~= nil then
        W.applyBtnP = ISButton:new(lay.apply.x, lay.apply.y, lay.apply.w, m.btn, J.t("IGUI_ALJ_Roster_BtnApply", 0), W, function() W.onApply(W.peopleDraftBase()) end)
        W.applyBtnP:initialise()
        J.FactionStyle.button(W.applyBtnP, true)
        panel:addChild(W.applyBtnP)
        W.undoBtnP = ISButton:new(lay.undo.x, lay.undo.y, lay.undo.w, m.btn, J.t("IGUI_ALJ_Roster_BtnUndo"), W, function() W.onUndo(W.peopleDraftBase()) end)
        W.undoBtnP:initialise()
        J.FactionStyle.button(W.undoBtnP)
        panel:addChild(W.undoBtnP)
    end
    return lay
end

return P
