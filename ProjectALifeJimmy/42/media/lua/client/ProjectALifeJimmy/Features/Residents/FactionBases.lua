-- The counts of My people's Bases section (docs/ui-rework.md, docs/base-manager.md): the Overview tab of the Bases section
-- (BaseAreas/Manager.lua draws the rest: the base list, the plan, the parts) shows one list that scrolls for the base
-- chosen there: four tiles (people here and away, beds, guard posts manned - warn colour with nobody on one - and
-- supplies), STORES (a grid of every StoreKinds kind with their counts), AMMO BY CALIBRE (calibre, in stores, on people,
-- guns; a 0 in the stores in the warn colour) and the notes the old base card had besides (food store, watch, rooms,
-- armory, last raid, materials, latest news). With bases unused (no Bases section built) the section is just "Base", a
-- select and that list.
-- This file says what is shown (B.model, from the report's base row) and where (B.listLayout: the list's rows with their
-- heights in a box, compact when the design's spacing would cut the tiles or the stores; B.layout and B.topRow for the
-- section on its own), and draws it (B.draw for the panel, B.drawRow for a row). FactionWindow.lua builds the list
-- (W.fillBases).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/StoreKinds"
require "ProjectALifeJimmy/Features/Residents/FactionCards"
require "ProjectALifeJimmy/Features/Residents/FactionNav"
require "ProjectALifeJimmy/Features/Residents/FactionHome"
require "ProjectALifeJimmy/Features/Residents/FactionPeople"
require "ProjectALifeJimmy/Features/Residents/FactionSchedule"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local UIFont = J.Chrome15.fonts   -- (A-Life 1.5: its text scale; the game's fonts on 1.4.6)
local F = J.FactionCards
local N = J.FactionNav
local H = J.FactionHome
local P = J.FactionPeople
local S = J.FactionSchedule

local B = {}
J.FactionBases = B

B.minAmmoRows = 2    -- calibre rows the list shows unscrolled at the design's spacing; fewer and the rows go compact
B.unit = { calibre = 2, stores = 1, people = 1, guns = 1 }   -- the ammo table's columns, as the design's grid fractions
B.tilesPer = { 4, 2, 1 }   -- tiles on a row: four where every one's text fits, else two, else one
B.storesPer = { 3, 2, 1 }  -- store cells on a row, the same way
B.kinds = { "weapons", "ammo", "food", "medical", "tools", "materials", "clothing", "trade", "dropbox", "compost" }   -- the stores grid's order (StoreKinds.order)

-- The design's colours are the window's (the menu's, Home's, People's, Schedule's): no palette of its own.
B.colors = { tile = H.colors.tileBg, edge = S.colors.edge, rule = S.colors.rule, dim = P.colors.dim, bad = H.colors.bad }

local function list(t) return type(t) == "table" and t or {} end

-- ---------------------------------------------------------------- what is shown
-- The four tiles: { id, label, value, color (nil: the text colour) }.
function B.tiles(b, report)
    local here, away = math.floor(tonumber(b.here) or 0), math.floor(tonumber(b.away) or 0)
    local people = here + away
    local beds, cap = tonumber(b.beds), tonumber(b.cap)
    local uncounted = tonumber(b.bedsUncounted) ~= nil   -- (some quarters never counted: the beds shown are a floor)
    if beds ~= nil and cap ~= nil then beds = math.min(beds, cap) end
    local watch = F.watch(b)
    local food = type(b.food) == "table" and b.food or nil
    local supplies = math.floor(tonumber(food and food.supplies or b.supplies) or 0)
    local eats = (food ~= nil and food.eats == true) or (food == nil and type(report) == "table" and report.foodOn == true)
    local posts = watch.posts > 0 and J.t("IGUI_ALJ_Bases_OfN", watch.manned, watch.posts) or J.t("IGUI_ALJ_Bases_NoPosts")
    return {
        { id = "people", label = J.t("IGUI_ALJ_Bases_Tile_People"), value = J.t("IGUI_ALJ_Bases_HereAway", here, away) },
        { id = "beds", label = J.t("IGUI_ALJ_Bases_Tile_Beds"), value = beds ~= nil and (J.t("IGUI_ALJ_Bases_OfN", people, beds) .. (uncounted and "+" or "")) or "?",
            color = (beds ~= nil and not uncounted and people > beds) and B.colors.bad or nil },
        { id = "posts", label = J.t("IGUI_ALJ_Bases_Tile_Posts"), value = posts, color = watch.manned == 0 and N.colors.warn or nil },
        { id = "supplies", label = J.t("IGUI_ALJ_Bases_Tile_Supplies"), value = tostring(supplies),
            color = (eats and b.hungry) and B.colors.bad or nil },
    }
end

-- The stores grid: one cell per kind, { k, label, value, dim (no store of that kind, or no readings) }. The readings are
-- the report's `stores` (one row per kind: tiles, items, rounds; n nil while not counted).
function B.stores(b)
    local byKind, known = {}, type(b.stores) == "table"
    for _, s in ipairs(list(b.stores)) do
        if type(s) == "table" and s.k ~= nil then
            local e = byKind[s.k] or { n = 0, rounds = 0 }
            if s.n == nil then e.unknown = true
            else e.n, e.rounds = e.n + (tonumber(s.n) or 0), e.rounds + (tonumber(s.rounds) or 0) end
            byKind[s.k] = e
        end
    end
    local K = J.StoreKinds
    local out = {}
    for _, k in ipairs(B.kinds) do
        local e = byKind[k]
        -- (Trade goods only while resident traders are on, or once the base has one)
        local shown = e ~= nil or K == nil or type(K.offered) ~= "function" or K.offered(k)
        local cell = { k = k, label = J.t(K and K.nameKeys[k] or k) }
        if not known then cell.value, cell.dim = "?", true
        elseif e == nil then cell.value, cell.dim = J.t("IGUI_ALJ_Bases_StoreNone"), true
        elseif e.unknown then cell.value = "?"
        elseif (k == "ammo" and e.rounds or e.n) == 0 then cell.value = "0"
        elseif k == "weapons" then
            cell.value = e.rounds > 0 and J.t("IGUI_ALJ_Bases_StoreGunsRounds", e.n, e.rounds) or J.t("IGUI_ALJ_Bases_StoreGuns", e.n)
        elseif k == "ammo" then cell.value = J.t("IGUI_ALJ_Bases_StoreRounds", e.rounds)
        else cell.value = J.t("IGUI_ALJ_Bases_StoreItems", e.n) end
        if shown then out[#out + 1] = cell end
    end
    return out
end

-- Ammo by calibre: { rows = { { name, stores, held, guns, empty (0 in the stores: the warn colour) } }, counted (the count's age, at
-- the heading's right), hasStores }. "-" in the stores where the base has no Ammo or Weapons store (the armory arms
-- them); the rounds no gun of theirs takes close the table.
function B.ammo(b)
    local ammo = list(b.ammo)
    local hasStores = (tonumber(b.ammoStores) or 0) > 0
    local out = { rows = {}, hasStores = hasStores }
    for _, a in ipairs(ammo) do
        local stores = "-"
        if hasStores then stores = a.stores ~= nil and tostring(math.floor(tonumber(a.stores) or 0)) or "?" end
        out.rows[#out.rows + 1] = { name = F.itemName(a.t, a.name), stores = stores, held = tostring(math.floor(tonumber(a.held) or 0)),
            guns = tostring(math.floor(tonumber(a.guns) or 0)), empty = hasStores and a.stores ~= nil and (tonumber(a.stores) or 0) == 0 }
    end
    if (tonumber(b.otherRounds) or 0) > 0 then
        out.rows[#out.rows + 1] = { name = J.t("IGUI_ALJ_Bases_OtherRounds"), stores = tostring(math.floor(b.otherRounds)), held = "-", guns = "-", other = true }
    end
    if hasStores and #ammo > 0 then
        out.counted = ammo[1].stores ~= nil and F.counted(ammo[1].ageH) or J.t("IGUI_ALJ_Faction_AmmoUncounted")
    end
    return out
end

-- The notes: what the old card said besides the tiles, the stores and the ammo - the areas and the owner, the supplies
-- (days left while they eat), then every line of F.baseLines but its ammo rows and its Stores line. { { text, color } }.
function B.notes(b, report)
    local out = { { text = J.t("IGUI_ALJ_Bases_Owner", tonumber(b.areas) or 0, tostring(b.owner or "?")), color = N.colors.muted } }
    local sup = F.supplies(b, report)
    out[#out + 1] = { text = sup.text, color = sup.color == F.colors.red and B.colors.bad or N.colors.muted }
    local storesText = F.storesLine(b.stores)
    for _, line in ipairs(F.baseLines(b, report)) do
        if line.parts == nil and line.text ~= storesText then
            out[#out + 1] = { text = line.text, color = S.tone(line.color) }
        end
    end
    return out
end

-- What the section shows for a base: { base, tiles, stores, storesNote (every container in Quarters on: under the stores
-- grid), ammo, notes }; nil without one.
function B.model(b, report)
    if type(b) ~= "table" then return nil end
    return { base = b, tiles = B.tiles(b, report), stores = B.stores(b), ammo = B.ammo(b), notes = B.notes(b, report),
        storesNote = b.quartersStores == true and J.t("IGUI_ALJ_Bases_QuartersStoresNote") or nil }
end

-- ---------------------------------------------------------------- layout
local function comboW(texts, least, most)
    local w = 0
    for _, text in ipairs(texts) do w = math.max(w, F.textW(UIFont.Small, text)) end
    return math.max(least or 0, math.min(most or 100000, w + 36))
end

-- The top row of the section on its own (bases unused) that wide: "Base" and the select at the left:
-- { labelX, labelW, comboX, combo }.
function B.topRow(m, w, report)
    local names = {}
    for _, b in ipairs(list(type(report) == "table" and report.bases or nil)) do names[#names + 1] = tostring(b.name) end
    local out = { labelX = F.pad, labelW = F.textW(UIFont.Small, J.t("IGUI_ALJ_Schedule_Base")) }
    out.comboX = out.labelX + out.labelW + 8
    out.combo = math.min(comboW(names, 160, 240), math.max(60, w - F.pad - out.comboX))
    return out
end

-- The sizes at the design's spacing, or compact.
function B.sizes(m, compact)
    if compact then
        return { gap = F.gap, cellGap = 4, tilePad = 6, cellPad = 5, rowH = m.small + 6, headH = m.small + 6, titleH = m.small + 6, noteH = m.small + 2, inset = 6 }
    end
    return { gap = 12, cellGap = 8, tilePad = math.max(10, math.floor(m.small * 0.75)), cellPad = math.max(8, math.floor(m.small * 0.6)),
        rowH = m.small + 10, headH = m.small + 8, titleH = m.small + 12, noteH = m.small + 4, inset = math.max(8, math.floor(m.small * 0.6)) }
end

-- How many go on a row of that width (per: B.tilesPer / B.storesPer) when each needs `need` px and they are `gap` apart.
local function perRow(options, width, gap, need)
    for _, per in ipairs(options) do
        if per == 1 or math.floor((width - (per - 1) * gap) / per) >= need then return per end
    end
    return 1
end

-- The ammo table's columns over rows that wide, from x = 0: Calibre 2, In stores, On people, Guns 1 each.
function B.columns(width)
    local ids, total = { "calibre", "stores", "people", "guns" }, 0
    for _, id in ipairs(ids) do total = total + B.unit[id] end
    width = math.max(120, tonumber(width) or 0)
    local cols, x = {}, 0
    for i, id in ipairs(ids) do
        local w = i == #ids and (width - x) or math.floor(width * B.unit[id] / total)
        cols[i] = { id = id, x = x, w = w }
        x = x + w
    end
    return cols
end

-- The list's rows for a model at that width (the list's width less the scrollbar), top to bottom, each with its height
-- (the space under it included): tiles (a row of them each), the STORES title, store rows, the AMMO BY CALIBRE title, the
-- table's heading, a row per calibre, the notes (a line each, wrapped). No model: one row saying there is no base yet
-- (or a model { emptyText }: that line).
function B.rows(m, width, model, z)
    local rows = {}
    local function add(row) rows[#rows + 1] = row return row end
    if model == nil or model.emptyText ~= nil then
        add({ k = "empty", text = model and model.emptyText or J.t("IGUI_ALJ_BaseManager_NoBasesHint"), h = z.rowH })
        return rows
    end
    -- tiles: the label over the value (the medium font)
    local need = 0
    for _, t in ipairs(model.tiles) do need = math.max(need, F.textW(UIFont.Small, t.label), F.textW(UIFont.Medium, t.value)) end
    local per = perRow(B.tilesPer, width, z.cellGap, need + 2 * z.tilePad)
    local tw = math.floor((width - (per - 1) * z.cellGap) / per)
    local th = 2 * z.tilePad + m.small + 4 + m.medium
    local i = 1
    while i <= #model.tiles do
        local row = add({ k = "tiles", tiles = {}, boxH = th, w = tw, per = per })
        for j = i, math.min(#model.tiles, i + per - 1) do
            row.tiles[#row.tiles + 1] = { x = (j - i) * (tw + z.cellGap), tile = model.tiles[j] }
        end
        i = i + per
        row.h = th + (i <= #model.tiles and z.cellGap or z.gap)
    end
    -- stores: a cell per kind, the label at the left and the count at the right
    add({ k = "title", text = J.t("IGUI_ALJ_Bases_Stores"), h = z.titleH, id = "stores" })
    need = 0
    for _, c in ipairs(model.stores) do need = math.max(need, F.textW(UIFont.Small, c.label) + F.textW(UIFont.Small, c.value) + 12) end
    per = perRow(B.storesPer, width, z.cellGap, need + 2 * z.cellPad)
    local cw = math.floor((width - (per - 1) * z.cellGap) / per)
    local ch = 2 * z.cellPad + m.small
    i = 1
    while i <= #model.stores do
        local row = add({ k = "stores", cells = {}, boxH = ch, w = cw, per = per })
        for j = i, math.min(#model.stores, i + per - 1) do
            row.cells[#row.cells + 1] = { x = (j - i) * (cw + z.cellGap), cell = model.stores[j] }
        end
        i = i + per
        row.h = ch + (i <= #model.stores and z.cellGap or z.gap)
    end
    if model.storesNote then
        for _, line in ipairs(F.wrap(model.storesNote, UIFont.Small, width - 2 * z.inset)) do add({ k = "note", text = line, h = z.noteH }) end
        rows[#rows].h = rows[#rows].h + z.gap
    end
    -- ammo by calibre
    add({ k = "title", text = J.t("IGUI_ALJ_Bases_Ammo"), right = model.ammo.counted, h = z.titleH, id = "ammo" })
    if #model.ammo.rows == 0 then
        add({ k = "empty", text = J.t("IGUI_ALJ_Home_NoGuns"), h = z.rowH })
    else
        add({ k = "head", h = z.headH })
        for n, a in ipairs(model.ammo.rows) do add({ k = "cal", a = a, h = z.rowH, last = n == #model.ammo.rows }) end
    end
    -- the notes, a line each, wrapped to the width
    rows[#rows].h = rows[#rows].h + z.gap
    for _, note in ipairs(model.notes) do
        for _, line in ipairs(F.wrap(note.text, UIFont.Small, width - 2 * z.inset)) do add({ k = "note", text = line, color = note.color, h = z.noteH }) end
    end
    return rows
end

-- The list laid out in a box ({ x, y, w, h }, the panel's coordinates) for a model: { list (the box), rows, cols, rowH,
-- compact, inset, firstH (the rows down to the stores grid's end: the tiles and the stores), ammoH (down to the table's
-- heading and B.minAmmoRows calibre rows), shown (calibre rows the list shows unscrolled) }. When the design's spacing
-- would leave the ammo table's first rows (or the tiles and the stores) under the list's edge, the spacing goes compact.
function B.listLayout(m, box, model, compact)
    local z = B.sizes(m, compact)
    local out = { compact = compact == true, rowH = z.rowH, inset = z.inset, z = z }
    out.list = { x = box.x, y = box.y, w = box.w, h = math.max(1, box.h) }
    local width = out.list.w - F.scrollW
    out.rows = B.rows(m, width, model, z)
    out.cols = B.columns(width)
    local y, cals, storesEnd, ammoEnd, tilesEnd = 0, 0, nil, nil, nil
    out.shown = 0
    for _, row in ipairs(out.rows) do
        row.y = y
        y = y + row.h
        if row.k == "tiles" then tilesEnd = y - row.h + row.boxH end
        if row.k == "stores" then storesEnd = y - row.h + row.boxH end
        if row.k == "cal" then
            cals = cals + 1
            if y <= out.list.h then out.shown = out.shown + 1 end
            if cals == B.minAmmoRows or row.last then ammoEnd = ammoEnd or y end
        end
    end
    out.contentH = y
    out.firstH = storesEnd or 0
    out.tilesH = tilesEnd or 0
    out.ammoH = ammoEnd or y
    if not compact and (out.ammoH > out.list.h or out.firstH > out.list.h) then return B.listLayout(m, box, model, true) end
    return out
end

-- The section on its own (bases unused) laid out in w x h: the top row ({ y, h }) and the list under it (B.listLayout).
function B.layout(m, w, h, model, compact)
    local z = B.sizes(m, compact)
    local pad = F.pad
    local top = { y = pad, h = m.btn }
    local listY = top.y + top.h + z.gap
    local out = B.listLayout(m, { x = pad, y = listY, w = w - 2 * pad, h = math.max(z.rowH * 3, h - pad - listY) }, model, compact)
    out.top = top
    return out
end

-- What is wrong with a list's layout (empty: it fits): the tiles and the stores not whole in the list unscrolled (tilesOnly:
-- the tiles; the Bases section's Overview, where the stores may scroll at a big font on a small screen).
function B.listProblems(lay, tilesOnly)
    local out = {}
    if tilesOnly then
        if lay.tilesH > lay.list.h then out[#out + 1] = "bases tiles cut" end
    elseif lay.firstH > lay.list.h then out[#out + 1] = "bases tiles and stores cut" end
    return out
end

-- What is wrong with the section on its own (empty: it fits): the select or the list outside it or over each other, and
-- the list's own problems.
function B.problems(m, lay, top, w, h)
    local out = {}
    local boxes = {
        { id = "base select", x = top.comboX, y = lay.top.y, w = top.combo, h = m.btn },
        { id = "bases list", x = lay.list.x, y = lay.list.y, w = lay.list.w, h = lay.list.h },
    }
    for i, a in ipairs(boxes) do
        if a.x < F.pad - 0.5 or a.y < F.pad - 0.5 or a.x + a.w > w - F.pad + 0.5 or a.y + a.h > h - F.pad + 0.5 then out[#out + 1] = a.id .. " outside" end
        for j = i + 1, #boxes do
            local b = boxes[j]
            if a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h then out[#out + 1] = a.id .. " over " .. b.id end
        end
    end
    for _, p in ipairs(B.listProblems(lay)) do out[#out + 1] = p end
    return out
end

-- The fit for every base of a report (W.fit): the layout of the tallest one (its tiles and stores, then its ammo rows)
-- and its problems; in the Overview's box when one is given (the Bases section built), else the section on its own.
function B.fit(m, w, h, report, box)
    local function layOut(model) if box then return B.listLayout(m, box, model) end return B.layout(m, w, h, model) end
    local worst
    for _, b in ipairs(list(type(report) == "table" and report.bases or nil)) do
        local lay = layOut(B.model(b, report))
        if worst == nil or lay.firstH > worst.firstH or (lay.firstH == worst.firstH and lay.ammoH > worst.ammoH) then worst = lay end
    end
    worst = worst or layOut(nil)
    if box then return worst, B.listProblems(worst, true) end
    return worst, B.problems(m, worst, B.topRow(m, w, report), w, h)
end

-- ---------------------------------------------------------------- drawing
local clip = F.clip
local function write(el, text, x, y, c, font) el:drawText(tostring(text), x, y, c[1], c[2], c[3], 1, font or UIFont.Small) end
local function rect(el, x, y, w, h, c, a) el:drawRect(x, y, w, h, a or 1, c[1], c[2], c[3]) end
local function frame(el, x, y, w, h)
    if J.Style and J.Style.frame(el, x, y, w, h, nil, nil) then return end   -- (A-Life 1.5: its well)
    rect(el, x, y, w, h, B.colors.tile, 0.9)
    el:drawRectBorder(x, y, w, h, 1, B.colors.edge[1], B.colors.edge[2], B.colors.edge[3])
end

local function col(cols, id)
    for _, c in ipairs(cols or {}) do if c.id == id then return c end end
    return nil
end
B.col = col

-- One row of the list (its own coordinates; width: the rows' width, less the scrollbar). ctx = { lay, m }.
function B.drawRow(el, top, row, width, ctx)
    local lay, NC = ctx.lay, N.colors
    local m = ctx.m or { small = F.fontH(UIFont.Small), medium = F.fontH(UIFont.Medium) }
    local z = lay.z or B.sizes(m, lay.compact)
    if row.k == "tiles" then
        for _, t in ipairs(row.tiles) do
            frame(el, t.x, top, row.w, row.boxH)
            local inner = row.w - 2 * z.tilePad
            write(el, clip(t.tile.label, UIFont.Small, inner), t.x + z.tilePad, top + z.tilePad, NC.muted)
            write(el, clip(t.tile.value, UIFont.Medium, inner), t.x + z.tilePad, top + z.tilePad + m.small + 4, t.tile.color or NC.text, UIFont.Medium)
        end
    elseif row.k == "stores" then
        for _, c in ipairs(row.cells) do
            frame(el, c.x, top, row.w, row.boxH)
            local y = top + z.cellPad
            local valueW = F.textW(UIFont.Small, c.cell.value)
            write(el, clip(c.cell.label, UIFont.Small, math.max(20, row.w - 2 * z.cellPad - valueW - 8)), c.x + z.cellPad, y, NC.text)
            local tone = c.cell.dim and B.colors.dim or NC.text
            el:drawTextRight(tostring(c.cell.value), c.x + row.w - z.cellPad, y, tone[1], tone[2], tone[3], 1, UIFont.Small)
        end
    elseif row.k == "title" then
        local y = top + math.floor((z.titleH - m.small) / 2)
        local rightW = 0
        if row.right ~= nil then
            rightW = F.textW(UIFont.Small, row.right) + 16
            el:drawTextRight(tostring(row.right), width, y, B.colors.dim[1], B.colors.dim[2], B.colors.dim[3], 1, UIFont.Small)
        end
        write(el, clip(row.text, UIFont.Small, math.max(40, width - rightW)), 0, y, NC.muted)
    elseif row.k == "head" then
        local y = top + math.floor((z.headH - m.small) / 2)
        for _, c in ipairs(lay.cols) do
            write(el, clip(J.t("IGUI_ALJ_Bases_Col_" .. c.id), UIFont.Small, c.w - z.inset), c.x, y, B.colors.dim)
        end
    elseif row.k == "cal" then
        local y = top + math.floor((z.rowH - m.small) / 2)
        local a = row.a
        rect(el, 0, top, width, 1, B.colors.rule)
        local values = { calibre = a.name, stores = a.stores, people = a.held, guns = a.guns }
        for _, c in ipairs(lay.cols) do
            local tone = (c.id == "stores" and a.empty) and NC.warn or ((a.other and c.id ~= "calibre" and c.id ~= "stores") and B.colors.dim or NC.text)
            write(el, clip(values[c.id], UIFont.Small, c.w - z.inset), c.x, y, tone)
        end
    elseif row.k == "note" then
        write(el, clip(row.text, UIFont.Small, width), 0, top + math.floor((z.noteH - m.small) / 2), row.color or NC.muted)
    else   -- empty
        write(el, clip(row.text, UIFont.Small, width), 0, top + math.floor((z.rowH - m.small) / 2), NC.muted)
    end
end

-- Every row of a layout drawn one under another from `top` (the offline tests and W.draw.base); returns the height used.
function B.drawAll(el, top, lay, width, m)
    local y = top
    for _, row in ipairs(lay.rows) do
        B.drawRow(el, y, row, width, { lay = lay, m = m })
        y = y + row.h
    end
    return y - top
end

-- The section's panel on its own (bases unused): "Base" before the select. W: the window (its layout and the top row).
function B.draw(el, W)
    local lay, top = W.basesLayout, W.basesTop
    if lay == nil or top == nil or lay.top == nil then return end
    local m = W.m or F.metrics()
    write(el, J.t("IGUI_ALJ_Schedule_Base"), top.labelX, lay.top.y + math.floor((m.btn - m.small) / 2), N.colors.muted)
end

return B
