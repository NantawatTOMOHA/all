-- The faction window's Schedule section in the design's look (docs/ui-rework.md, milestone 2): the base select with
-- Shifts by after it, the Auto-schedule switch and Deal again / Fill the gaps at the right of the top row; the gap
-- sentence in a banner with the shift on and the clock at its right (the other sentences under it); the people's table
-- (Person, the three shifts with the one on highlighted, Role) with each kind in its colour; the Posts table under it
-- ("nobody" in the warn colour) and the asleep / free row; the hint at the foot with Undo and Apply (n) at its right.
-- The rows are still the grid list's (FactionWindow.lua W.grid: its click, right-click and double-click, the cell menu,
-- the Role and name menus, the drafts); this file only says where things go (S.layout, S.topRow, S.columns, with the
-- boxes W.fit checks) and draws them (S.draw for the panel, S.drawRow for a row). The rows' data is FactionCards.lua's.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/FactionCards"
require "ProjectALifeJimmy/Services/Style"
require "ProjectALifeJimmy/Features/Residents/FactionNav"
require "ProjectALifeJimmy/Features/Residents/FactionHome"
require "ProjectALifeJimmy/Features/Residents/FactionPeople"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local UIFont = J.Chrome15.fonts   -- (A-Life 1.5: its text scale; the game's fonts on 1.4.6)
local F = J.FactionCards
local N = J.FactionNav
local H = J.FactionHome
local P = J.FactionPeople

local S = {}
J.FactionSchedule = S

S.minRows = 6        -- grid rows the list shows at least; below that the rows and gaps go compact (a doubled font)
S.unit = { person = 1.4, shift = 1, role = 1, duty = 3, now = 1 }   -- column widths, as the design's grid fractions

-- Schedule's names for the window's palette (Services/Style.lua): no colours of its own. Each kind keeps its own hue
-- (guard green, sleep blue, work tan, training violet, trips ochre), muted to sit with the rest.
local SC0 = J.FactionStyle.colors
S.colors = {
    head = SC0.head, nowHead = SC0.nowHead, edge = SC0.panelEdge, rule = SC0.rule,
    banner = SC0.attnBg, bannerEdge = SC0.attnEdge, plain = SC0.tile,
    guard = SC0.good, sleep = SC0.info, work = SC0.accent, train = SC0.train,
    trip = SC0.trip, free = SC0.muted, dim = SC0.dim, red = SC0.bad, selected = SC0.selected,
}

local function list(t) return type(t) == "table" and t or {} end
local function shifts() return J.RosterRules and J.RosterRules.shifts or { "day", "evening", "night" } end

-- ---------------------------------------------------------------- colours and texts
-- A cell's colour in the design: refused red, dimmed (someone away, a trip with trips off) grey, else its kind's.
function S.cellTone(cell)
    if type(cell) ~= "table" then return S.colors.free end
    if cell.err then return S.colors.red end
    if cell.dim then return S.colors.dim end
    return S.colors[cell.kind] or S.colors.free
end

-- One of FactionCards' colours (a status, a Posts cell) in the window's palette.
function S.tone(color) return J.FactionStyle.tone(color) end

-- A column's heading: "06-14 Day", "06-14 Day · now" for the shift on; Person, Role, Duty, Now.
function S.head(id, now)
    if id == "person" then return J.t("IGUI_ALJ_Roster_HeadPerson") end
    if id == "role" then return J.t("IGUI_ALJ_Roster_HeadRole") end
    if id == "now" then return J.t("IGUI_ALJ_Roster_HeadNowCol") end
    if id == "duty" then return J.t("IGUI_ALJ_Roster_HeadDuty") end
    local text = J.t("IGUI_ALJ_Schedule_HeadShift", P.hours(id), J.t(F.shiftKeys[id] or "IGUI_ALJ_Shifts_Auto"))
    if now == id then text = J.t("IGUI_ALJ_People_TileNow", text) end
    return text
end

-- The Role cell's text: the role, "· away" after it for someone out on a mission (the Now column's word, which the
-- schedule's table no longer has).
function S.roleText(row)
    local role = type(row) == "table" and row.role or nil
    if role == nil then return nil end
    if row.away then return J.t("IGUI_ALJ_Schedule_RoleAway", tostring(role.text)) end
    return tostring(role.text)
end

-- The hover on a person's name: what is unsent on their row, else what they are doing now (and where a party is, when
-- it's due), which the Now column said before.
function S.nameTip(row)
    if type(row) ~= "table" then return nil end
    if row.draft ~= nil and row.draft.why ~= nil then return row.draft.why end
    if type(row.now) == "table" then return row.now.why or row.now.text end
    return nil
end

-- The banner: { first = { text, color }, second = { text, color } or nil, right (the shift on and the clock, and how many
-- rows are locked), warn (the gap: the warn banner) }. lines: F.scheduleLines for the base.
function S.banner(lines, b, tod)
    local out = {}
    if type(lines) ~= "table" or type(lines.first) ~= "table" then return nil end
    local C = F.colors
    out.warn = lines.first.color == C.red or lines.first.color == C.orange
    out.first = { text = lines.first.text, color = out.warn and N.colors.text or (lines.first.color == C.green and S.colors.guard or N.colors.muted) }
    if type(lines.second) == "table" then out.second = { text = lines.second.text, color = N.colors.muted } end
    if type(b) == "table" and b.mode == "schedule" and tod ~= nil then
        local parts = { J.t("IGUI_ALJ_Home_ShiftNow", F.shiftKeys[F.shiftNow(b, tod)] or "IGUI_ALJ_Shifts_Auto"), H.clock(tod) }
        local locked = type(b.auto) == "table" and tonumber(b.auto.locked) or 0
        if locked > 0 then parts[#parts + 1] = J.t("IGUI_ALJ_Roster_HeadLocked", locked) end
        out.right = table.concat(parts, J.t("IGUI_ALJ_Home_Sep"))
    end
    return out
end

-- The hint at the foot: how editing works on the schedule; how to open someone at a base by tiredness.
function S.hint(b)
    if type(b) == "table" and b.mode == "schedule" then return J.t("IGUI_ALJ_Schedule_Hint") end
    return J.t("IGUI_ALJ_Schedule_HintTired")
end

-- ---------------------------------------------------------------- layout
local function buttonW(text) return J.Chrome15.buttonW(text, math.max(60, F.textW(UIFont.Small, text) + 16)) end
local function comboW(texts, least, most)
    local w = 0
    for _, text in ipairs(texts) do w = math.max(w, F.textW(UIFont.Small, text)) end
    return math.max(least or 0, math.min(most or 100000, w + 36))
end
S.buttonW = buttonW

-- The Auto-schedule tick box's box (the game's ISTickBox): as tall as the small font, at least 14.
function S.boxSize(m) return math.max(14, m.small) end

-- The top row for a section that wide: "Base" and the select at the left, Shifts by after it (its short title when the
-- long one would reach the switch, as at a doubled font), the Auto-schedule switch (a tick box and its label) and Deal
-- again / Fill the gaps at the right: { labelX, labelW, comboX, combo, modeX, modeW, modeShort, autoX, autoW, dealX, dealW }.
function S.topRow(m, w, report)
    local baseNames = {}
    for _, b in ipairs(list(type(report) == "table" and report.bases or nil)) do baseNames[#baseNames + 1] = tostring(b.name) .. " *" end
    local out = { labelX = F.pad, labelW = F.textW(UIFont.Small, J.t("IGUI_ALJ_Schedule_Base")) }
    out.comboX = out.labelX + out.labelW + 8
    out.combo = comboW(baseNames, 120, 220)
    out.modeX = out.comboX + out.combo + F.gap
    out.dealW = math.max(buttonW(J.t("IGUI_ALJ_Roster_BtnDeal")), buttonW(J.t("IGUI_ALJ_Roster_BtnFill")))
    out.dealX = w - F.pad - out.dealW
    out.autoW = S.boxSize(m) + 8 + F.textW(UIFont.Small, J.t("IGUI_ALJ_Schedule_Auto")) + 8
    out.autoX = out.dealX - 2 * F.gap - out.autoW
    local long = math.max(buttonW(J.t("IGUI_ALJ_Roster_HeadModeSchedule")), buttonW(J.t("IGUI_ALJ_Roster_HeadModeTiredness")))
    out.modeShort = out.modeX + long + F.gap > out.autoX
    out.modeW = out.modeShort and math.max(buttonW(J.t("IGUI_ALJ_Roster_ModeSchedule")), buttonW(J.t("IGUI_ALJ_Roster_ModeTiredness"))) or long
    return out
end

-- The table's columns over rows that wide (the list's width less the scrollbar, left free so the heading and the rows
-- line up whether or not the list scrolls), from x = 0: Person, the three shifts, Role on the schedule; Person, Duty, Now
-- at a base by tiredness. { { id, x, w } }, shared by the design's fractions, the last one taking what rounding leaves.
function S.columns(width, withRole, duty)
    local u = S.unit
    local ids = { "person" }
    if duty then
        ids[#ids + 1] = "duty"
        ids[#ids + 1] = "now"
    else
        for _, s in ipairs(shifts()) do ids[#ids + 1] = s end
        if withRole then ids[#ids + 1] = "role" end
    end
    local function units(id) return u[id] or u.shift end
    local total = 0
    for _, id in ipairs(ids) do total = total + units(id) end
    width = math.max(120, tonumber(width) or 0)
    local cols, x = {}, 0
    for i, id in ipairs(ids) do
        local w = i == #ids and (width - x) or math.floor(width * units(id) / total)
        cols[i] = { id = id, x = x, w = w }
        x = x + w
    end
    return cols
end

-- The sizes at the normal spacing, or compact.
function S.sizes(m, compact)
    if compact then return { rowH = m.small + 6, headH = m.small + 6, gap = F.gap, bannerPad = 5, lineH = m.small + 2, inset = 6 } end
    return { rowH = m.small + 12, headH = m.small + 10, gap = 12, bannerPad = 10, lineH = m.small + 4, inset = math.max(8, math.floor(m.small * 0.6)) }
end

-- The section laid out in w x h: { top = { y, h }, banner = { x, y, w, h }, head = { y, h }, list = { x, y, w, h },
-- foot = { y, h }, cols, rows (rows the list shows at once), rowH, postsH (the Posts table's heading row: a gap and the
-- band), compact, inset }. lines: the banner's lines (1, or 2 with the other sentences). When the normal spacing leaves
-- the list fewer than S.minRows rows, the rows and gaps go compact.
function S.layout(m, w, h, opts, compact)
    opts = opts or {}
    local z = S.sizes(m, compact)
    local pad = F.pad
    local out = { compact = compact == true, rowH = z.rowH, inset = z.inset, gap = z.gap, lineH = z.lineH, bannerPad = z.bannerPad }
    out.top = { y = pad, h = m.btn }
    local lines = opts.lines == 1 and 1 or 2
    out.banner = { x = pad, y = out.top.y + out.top.h + z.gap, w = w - 2 * pad, h = 2 * z.bannerPad + lines * z.lineH, lines = lines }
    out.head = { y = out.banner.y + out.banner.h + z.gap, h = z.headH }
    out.foot = { y = h - pad - m.btn, h = m.btn }
    local listY = out.head.y + out.head.h
    out.list = { x = pad, y = listY, w = w - 2 * pad, h = math.max(z.rowH * 3, out.foot.y - z.gap - listY) }
    out.rows = math.floor(out.list.h / z.rowH)
    out.postsH = z.rowH + z.gap
    if not compact and out.rows < S.minRows then return S.layout(m, w, h, opts, true) end
    out.cols = S.columns(out.list.w - F.scrollW, opts.withRole ~= false and not opts.duty, opts.duty)
    return out
end

-- What is wrong with a layout (empty: it fits): a box outside the section or over another one, the list too short, the
-- top row's controls crowded. top: S.topRow.
function S.problems(m, lay, top, w, h)
    local out = {}
    local boxes = {
        { id = "combo", x = top.comboX, y = lay.top.y, w = top.combo, h = m.btn },
        { id = "mode", x = top.modeX, y = lay.top.y, w = top.modeW, h = m.btn },
        { id = "auto", x = top.autoX, y = lay.top.y, w = top.autoW, h = m.btn },
        { id = "deal", x = top.dealX, y = lay.top.y, w = top.dealW, h = m.btn },
        { id = "banner", x = lay.banner.x, y = lay.banner.y, w = lay.banner.w, h = lay.banner.h },
        { id = "grid", x = lay.list.x, y = lay.head.y, w = lay.list.w, h = lay.head.h + lay.list.h },
        { id = "foot", x = F.pad, y = lay.foot.y, w = w - 2 * F.pad, h = lay.foot.h },
    }
    for i, a in ipairs(boxes) do
        if a.x < F.pad - 0.5 or a.y < F.pad - 0.5 or a.x + a.w > w - F.pad + 0.5 or a.y + a.h > h - F.pad + 0.5 then out[#out + 1] = a.id .. " outside" end
        for j = i + 1, #boxes do
            local b = boxes[j]
            if a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h then out[#out + 1] = a.id .. " over " .. b.id end
        end
    end
    if lay.rows < S.minRows then out[#out + 1] = "grid too short" end
    return out
end

-- Where Undo and Apply go at the right of the foot: { apply = { x, w }, undo = { x, w } }.
function S.footButtons(w)
    local applyW, undoW = buttonW(J.t("IGUI_ALJ_Roster_BtnApply", 99)), buttonW(J.t("IGUI_ALJ_Roster_BtnUndo"))
    local apply = { x = w - F.pad - applyW, w = applyW }
    return { apply = apply, undo = { x = apply.x - F.gap - undoW, w = undoW } }
end

-- A row's height in the list: the Posts table's heading row is taller (the gap between the two tables is in it).
function S.rowHeight(lay, row)
    if type(row) == "table" and row.k == "divider" then return lay.postsH end
    return lay.rowH
end

-- ---------------------------------------------------------------- drawing
local clip = F.clip
local function write(el, text, x, y, c, font) el:drawText(tostring(text), x, y, c[1], c[2], c[3], 1, font or UIFont.Small) end
local function rect(el, x, y, w, h, c, a) el:drawRect(x, y, w, h, a or 1, c[1], c[2], c[3]) end
local function frame(el, x, y, w, h, fill, edge, a)
    if J.Style and J.Style.frame(el, x, y, w, h, fill, edge) then return end   -- (A-Life 1.5: its well)
    rect(el, x, y, w, h, fill, a or 0.9)
    el:drawRectBorder(x, y, w, h, 1, edge[1], edge[2], edge[3])
end

local function col(cols, id)
    for _, c in ipairs(cols or {}) do if c.id == id then return c end end
    return nil
end
S.col = col

-- Text in a cell, cut to it, with a mark at its right (the draft's "*", the Role's "!").
local function cellText(el, c, text, y, color, inset, mark, markColor)
    local markW = mark and (F.textW(UIFont.Small, mark) + 6) or 0
    local cut = clip(text, UIFont.Small, math.max(10, c.w - 2 * inset - markW))
    write(el, cut, c.x + inset, y, color)
    if mark then write(el, mark, c.x + inset + F.textW(UIFont.Small, cut) + 4, y, markColor or N.colors.accent) end
end

-- One row of the list (its own coordinates; width: the rows' width, less the scrollbar). ctx = { lay, now (the shift on),
-- selected, last (the list's last row), full (the list's whole width, for the table's edges), m (the sizes) }.
function S.drawRow(el, top, row, width, ctx)
    local lay, NC, SC = ctx.lay, N.colors, S.colors
    local cols, inset = lay.cols, lay.inset
    local h = S.rowHeight(lay, row)
    local full = ctx.full or width
    local m = ctx.m or { small = F.fontH(UIFont.Small) }
    if row.k == "divider" then   -- the people's table ends; a gap; the Posts table's heading band
        rect(el, 0, top, full, 1, SC.edge)
        local by = top + lay.gap
        rect(el, 0, by, full, h - lay.gap, SC.head)
        el:drawRectBorder(0, by, full, h - lay.gap + 1, 1, SC.edge[1], SC.edge[2], SC.edge[3])
        write(el, row.text, inset, by + math.floor((h - lay.gap - m.small) / 2), NC.muted)
        return
    end
    local y = top + math.floor((h - m.small) / 2)
    local nowC = ctx.now and col(cols, ctx.now) or nil
    if ctx.selected then
        rect(el, 0, top, full, h, SC.selected)
        rect(el, 0, top, N.edge, h, NC.accent)
    elseif nowC ~= nil then
        rect(el, nowC.x, top, nowC.w, h, NC.accent, 0.05)
    end
    rect(el, 0, top, full, 1, SC.rule)
    rect(el, 0, top, 1, h, SC.edge)
    rect(el, full - 1, top, 1, h, SC.edge)
    if ctx.last then rect(el, 0, top + h - 1, full, 1, SC.edge) end
    local person = col(cols, "person") or { x = 0, w = 120 }
    if row.k == "person" then
        local mark, markC
        if row.draft then
            mark = (row.draft.clash or row.draft.err) and "!" or J.t(F.draftMark)
            markC = (row.draft.clash or row.draft.err) and SC.red or NC.accent
        end
        cellText(el, person, row.name, y, row.away and SC.dim or NC.name, inset, mark, markC)
        for _, s in ipairs({ "day", "evening", "night", "duty" }) do
            local c, cell = col(cols, s), row.cells[s]
            if c ~= nil and cell ~= nil then
                if cell.err then rect(el, c.x + 1, top + 1, c.w - 2, h - 2, SC.red, 0.12) end
                local tone = s == "duty" and (cell.dim and SC.dim or NC.muted) or S.cellTone(cell)
                cellText(el, c, cell.text, y, tone, inset, cell.draft and J.t(F.draftMark) or nil, cell.err and SC.red or NC.accent)
            end
        end
        local role = col(cols, "role")
        if role ~= nil and row.role ~= nil then
            local tone = row.away and SC.dim or (row.role.color == F.colors.text and NC.text or (row.role.color == F.colors.dim and SC.dim or NC.muted))
            cellText(el, role, S.roleText(row), y, tone, inset, row.role.bang and "!" or nil, NC.warn)
        end
        local nowCol = col(cols, "now")
        if nowCol ~= nil and row.now ~= nil then cellText(el, nowCol, row.now.text, y, S.tone(row.now.color), inset) end
        return
    end
    -- a post (who holds it each shift; nobody in the warn colour) or the asleep / free row
    local label = row.k == "post" and NC.text or NC.muted
    cellText(el, person, row.label, y, label, inset)
    for _, s in ipairs(shifts()) do
        local c, cell = col(cols, s), row.cells[s]
        if c ~= nil and cell ~= nil then
            if cell.bad then cellText(el, c, J.t("IGUI_ALJ_Schedule_Nobody"), y, NC.warn, inset)
            else cellText(el, c, cell.text, y, row.k == "post" and S.tone(cell.color) or NC.muted, inset) end
        end
    end
end

-- The section's panel: "Base" before the select, the banner, the table's heading row, the hint at the foot. W: the window
-- (its report, the base shown, the layout and the buttons).
function S.draw(el, W)
    local lay, r = W.gridLayout, W.report
    if lay == nil or r == nil or lay.banner == nil then return end
    local m = W.m or F.metrics()
    local NC, SC = N.colors, S.colors
    local w = el:getWidth()
    local b = W.scheduleBaseRow()
    local top = W.scheduleTop
    if top ~= nil then write(el, J.t("IGUI_ALJ_Schedule_Base"), top.labelX, lay.top.y + math.floor((m.btn - m.small) / 2), NC.muted) end
    -- the banner: the gap sentence (warn box) or the all-clear, the shift on and the clock at its right, the rest under it
    local bn = S.banner(W.gridLines, b, J.timeOfDay())
    local box = lay.banner
    if bn ~= nil then
        if bn.warn then frame(el, box.x, box.y, box.w, box.h, SC.banner, SC.bannerEdge) else frame(el, box.x, box.y, box.w, box.h, SC.plain, NC.panelEdge) end
        local inner = lay.inset + 4
        local ty = box.y + lay.bannerPad + math.floor((lay.lineH - m.small) / 2)
        local rightW = 0
        if bn.right ~= nil then
            rightW = F.textW(UIFont.Small, bn.right) + 16
            el:drawTextRight(bn.right, box.x + box.w - inner, ty, NC.muted[1], NC.muted[2], NC.muted[3], 1, UIFont.Small)
        end
        write(el, clip(bn.first.text, UIFont.Small, math.max(40, box.w - 2 * inner - rightW)), box.x + inner, ty, bn.first.color)
        if bn.second ~= nil and box.lines > 1 then
            write(el, clip(bn.second.text, UIFont.Small, box.w - 2 * inner), box.x + inner, ty + lay.lineH, bn.second.color)
        end
    end
    -- the heading row, the shift on in tan on its own tint
    local now = W.gridNow
    local hx, hw = lay.list.x, lay.list.w
    rect(el, hx, lay.head.y, hw, lay.head.h, SC.head)
    for _, c in ipairs(lay.cols) do
        if c.id == now then rect(el, hx + c.x, lay.head.y, c.w, lay.head.h, SC.nowHead) end
        write(el, clip(S.head(c.id, now), UIFont.Small, c.w - 2 * lay.inset), hx + c.x + lay.inset, lay.head.y + math.floor((lay.head.h - m.small) / 2),
            c.id == now and NC.accent or NC.muted)
    end
    el:drawRectBorder(hx, lay.head.y, hw, lay.head.h + 1, 1, SC.edge[1], SC.edge[2], SC.edge[3])
    -- the hint, up to Undo (or the whole foot when the buttons are hidden at a base by tiredness)
    local right = w - F.pad
    if W.undoBtn ~= nil and b ~= nil and b.mode == "schedule" then right = W.undoBtn.x - 2 * F.gap end
    if b ~= nil then
        write(el, clip(S.hint(b), UIFont.Small, math.max(40, right - F.pad)), F.pad, lay.foot.y + math.floor((lay.foot.h - m.small) / 2), NC.muted)
    end
end

return S
