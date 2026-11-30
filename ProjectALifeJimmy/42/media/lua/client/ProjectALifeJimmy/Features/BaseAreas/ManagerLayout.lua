-- The Bases section's layout (My people > Bases, docs/base-manager.md) from the font and the room the section gets:
-- where every box goes, whether it all fits (L.problems, L.fit for the self-test and the offline tests), the sizes of the
-- PARTS list's rows. Manager.lua places its controls with the same functions; My people asks for the fit through the
-- "basesFit" event (features never call each other) when it works out its own minimum size.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local UIFont = J.Chrome15.fonts   -- (A-Life 1.5: its text scale; the game's fonts on 1.4.6)

local L = {}
J.BaseManagerLayout = L

L.navMin, L.navMax = 170, 300              -- the base list's column: 170, wider with the font up to 300
L.navShare = 0.28                          -- ... and at most this share of the section's width
L.planShare = 0.45                         -- the plan's share of the content's width (the design's 420 of 936)
L.planMax = 420
L.planMin = 160                            -- a problem below
L.partsMinW = 240
L.partsMinRows = 4                         -- the PARTS list shows at least this many rows (a problem below)
L.legendLines = 3                          -- the legend wraps to at most this many lines (else it is left out)
L.nameMin = 120                            -- the base's name gets at least this, else the tabs go on a row of their own
L.overviewMinH = 120                       -- the Overview's box at least this tall (a problem below)

local function fontH(font)
    local ok, h = pcall(function() return getTextManager():getFontHeight(font) end)
    return ok and tonumber(h) or 16
end

local function textW(font, text)
    local ok, w = pcall(function() return getTextManager():MeasureStringX(font, tostring(text)) end)
    return ok and tonumber(w) or #tostring(text) * 7
end
L.textW = textW

function L.metrics()
    local s, md, lg = fontH(UIFont.Small), fontH(UIFont.Medium), fontH(UIFont.Large)
    local m = { small = s, medium = md, large = lg, pad = 14, gap = 12, gapS = 6, navPad = 8 }
    m.btn = math.max(24, s + 8)              -- the floor switch
    m.bigBtn = math.max(30, s + 14)          -- Base..., the tabs, the toolbar, + New base
    m.baseRow = 20 + md + 2 + s              -- a base in the left list: its name and a line
    m.partRow = math.max(28, s + 12)         -- a part in the PARTS list
    m.headRow = s + 12                       -- a heading in it
    m.cellH = s + 12                         -- a store's cell in its grid
    m.line = s + 4
    m.tickBox = math.max(16, s)              -- the "Show bases on the ground" tick box's square
    return m
end

-- Words wrapped into lines no wider than w (at most max lines; nil when they don't fit in that many).
function L.wrap(font, text, w, max)
    local lines, cur = {}, ""
    for word in string.gmatch(tostring(text), "%S+") do
        local try = cur == "" and word or (cur .. " " .. word)
        if textW(font, try) <= w or cur == "" then cur = try
        else lines[#lines + 1] = cur cur = word end
    end
    if cur ~= "" then lines[#lines + 1] = cur end
    if max and #lines > max then return nil end
    return lines
end

-- The toolbar's buttons: { { id, text, w } } (their texts plus room) and the label's width.
function L.toolbarItems()
    local items = {
        { id = "land", text = J.t("IGUI_ALJ_BaseManager_ToolLand") },
        { id = "building", text = J.t("IGUI_ALJ_BaseManager_ToolBuilding") },
        { id = "quarters", text = J.t("IGUI_ALJ_BaseManager_ToolQuarters") },
        { id = "posts", text = J.t("IGUI_ALJ_BaseManager_Posts") },
        { id = "stores", text = J.t("IGUI_ALJ_BaseManager_Stores") },
        { id = "dump", text = J.t("IGUI_ALJ_BaseManager_Dump") },
        { id = "woodlot", text = J.t("IGUI_ALJ_BaseManager_ToolWoodlot") },
    }
    for _, it in ipairs(items) do it.w = textW(UIFont.Small, it.text) + 24 end
    return items, textW(UIFont.Small, J.t("IGUI_ALJ_BaseManager_PlaceIn"))
end

-- The header's tabs: { { id, text, w } }.
function L.tabItems()
    local items = { { id = "plan", text = J.t("IGUI_ALJ_BaseManager_TabPlan") }, { id = "overview", text = J.t("IGUI_ALJ_BaseManager_TabOverview") } }
    for _, it in ipairs(items) do it.w = textW(UIFont.Small, it.text) + 24 end
    return items
end

-- Everything in a section w x h (the section's own coordinates): { m, w, h, nav, list, tick (with its label), newBase,
-- content, name, line, baseBtn, tabs = { id = box }, toolLabel (nil when it doesn't fit), tools = { id = box },
-- toolRows, planHead (text), floorBtn, plan, legend (lines), partsHead (text), parts, per (store cells a line),
-- overview (the Overview tab's box: My people draws the counts there), compact (a heading, the label or the tick box's
-- label had to go short, or the toolbar wrapped) }.
function L.layout(m, w, h)
    local lay = { m = m, w = w, h = h, tools = {}, tabs = {}, compact = false }
    -- the left column: the bases, the "Show bases on the ground" tick box and + New base under them
    local np = m.navPad
    local label = J.t("IGUI_ALJ_BaseManager_ShowOnGround")
    local tickNeed = m.tickBox + 8 + textW(UIFont.Small, label)
    local navW = math.floor(math.max(L.navMin, math.min(L.navMax, math.max(11 * m.small, tickNeed + 2 * np), w * L.navShare)))
    lay.nav = { x = 0, y = 0, w = navW, h = h }
    local colW = navW - 2 * np
    lay.newBase = { x = np, y = h - np - m.bigBtn, w = colW, h = m.bigBtn }
    local tickH = math.max(m.tickBox, m.small) + 4
    if tickNeed > colW then label = J.t("IGUI_ALJ_BaseManager_ShowOnGroundShort") lay.compact = true end
    lay.tick = { x = np, y = lay.newBase.y - m.gapS - tickH, w = colW, h = tickH, box = m.tickBox, label = label,
        need = m.tickBox + 8 + textW(UIFont.Small, label) }
    lay.list = { x = np, y = np, w = colW, h = lay.tick.y - m.gapS - np }
    -- the content
    local x0 = navW + m.pad
    local cw = w - x0 - m.pad
    lay.content = { x = x0, w = cw }
    local y = np
    local baseW = math.max(80, textW(UIFont.Small, J.t("IGUI_ALJ_BaseManager_BaseMenu")) + 28)
    local tabs = L.tabItems()
    local tabsW = 0
    for i, t in ipairs(tabs) do tabsW = tabsW + t.w + (i > 1 and 2 or 0) end
    local headH = math.max(m.large + 2 + m.small, m.bigBtn)
    local by = y + math.floor((headH - m.bigBtn) / 2)
    lay.baseBtn = { x = x0 + cw - baseW, y = by, w = baseW, h = m.bigBtn }
    local nameW = cw - baseW - m.gap - tabsW - m.gap
    local tx, ty = lay.baseBtn.x - m.gap - tabsW, by
    if nameW < L.nameMin then   -- (narrow: the tabs on a row of their own under the name)
        nameW = cw - baseW - m.gap
        tx, ty = x0, y + headH + m.gapS
        lay.compact = true
    end
    for i, t in ipairs(tabs) do
        lay.tabs[t.id] = { x = tx, y = ty, w = t.w, h = m.bigBtn }
        tx = tx + t.w + 2
        if i == #tabs then lay.tabsRight = tx - 2 end
    end
    lay.name = { x = x0, y = y, w = nameW, h = m.large }
    lay.line = { x = x0, y = y + m.large + 2, w = nameW, h = m.small }
    y = math.max(y + headH, ty + m.bigBtn) + m.gap
    -- the Overview tab: everything under the header
    lay.overview = { x = x0, y = y, w = cw, h = h - np - y }
    -- the toolbar: the label when everything fits beside it on one row; else the buttons wrap onto more rows
    local items, labelW = L.toolbarItems()
    local need = 0
    for i, it in ipairs(items) do need = need + it.w + (i > 1 and m.gapS or 0) end
    local tx0 = x0
    if labelW + 8 + need <= cw then
        lay.toolLabel = { x = x0, y = y, w = labelW, h = m.bigBtn }
        tx0 = x0 + labelW + 8
    else lay.compact = true end
    lay.toolsNeed = need
    local rx, rows = tx0, 1
    lay.toolsRight = tx0
    for _, it in ipairs(items) do
        if rx > tx0 and rx + it.w > x0 + cw then
            rows = rows + 1
            rx = tx0
        end
        lay.tools[it.id] = { x = rx, y = y + (rows - 1) * (m.bigBtn + m.gapS), w = it.w, h = m.bigBtn }
        lay.toolsRight = math.max(lay.toolsRight, rx + it.w)
        rx = rx + it.w + m.gapS
    end
    lay.toolRows = rows
    y = y + rows * m.bigBtn + (rows - 1) * m.gapS + m.gap
    -- the body: the plan (heading with the floor switch, the box, the legend) and the parts
    local bodyH = h - np - y
    local headRow = math.max(m.small + 6, m.btn)
    -- (the plan gives way first: the PARTS list keeps L.partsMinW, and scrolls when it is short)
    local planW = math.floor(math.max(0, math.min(L.planMax, cw * L.planShare, cw - m.pad - L.partsMinW)))
    local legend = L.wrap(UIFont.Small, J.t("IGUI_ALJ_BaseManager_Legend"), planW, L.legendLines)
    local legendH = legend and (#legend * m.line + m.gapS) or 0
    local side = math.floor(math.min(planW, bodyH - headRow - m.gapS - legendH))
    if side < L.planMin and legend then legend, legendH = nil, 0 side = math.floor(math.min(planW, bodyH - headRow - m.gapS)) end
    side = math.max(0, side)
    lay.legend = legend
    local floorText = J.t("IGUI_ALJ_BaseManager_FloorBtn", 9)
    local floorW = textW(UIFont.Small, floorText) + 20
    lay.floorBtn = { x = x0 + side - floorW, y = y + math.floor((headRow - m.btn) / 2), w = floorW, h = m.btn }
    local planHead = J.t("IGUI_ALJ_BaseManager_PlanHead")
    if textW(UIFont.Small, planHead) + m.gapS + floorW > side then planHead = J.t("IGUI_ALJ_BaseManager_PlanHeadShort") lay.compact = true end
    lay.planHead = { x = x0, y = y + math.floor((headRow - m.small) / 2), text = planHead }
    lay.plan = { x = x0, y = y + headRow + m.gapS, w = side, h = side }
    lay.legendY = lay.plan.y + side + m.gapS
    local px = x0 + side + m.pad
    local pw = x0 + cw - px
    local partsHead = J.t("IGUI_ALJ_BaseManager_PartsHead")
    if textW(UIFont.Small, partsHead) > pw then partsHead = J.t("IGUI_ALJ_BaseManager_PartsHeadShort") lay.compact = true end
    lay.partsHead = { x = px, y = lay.planHead.y, text = partsHead }
    lay.parts = { x = px, y = lay.plan.y, w = pw, h = y + bodyH - lay.plan.y }
    lay.body = { y = y, h = bodyH }
    -- the stores' grid: three cells a line where "Materials · none" fits a third, else two, else one
    local cellNeed = textW(UIFont.Small, J.t("IGUI_ALJ_BaseManager_StoreCellNone", J.t("IGUI_ALJ_Stores_KindMaterials"))) + 20
    local inner = pw - 16 - 12   -- (the list's scroll bar and the row's insets)
    lay.per = 1
    for _, per in ipairs({ 3, 2 }) do
        if lay.per == 1 and (inner - (per - 1) * m.gapS) / per >= cellNeed then lay.per = per end
    end
    lay.partRows = math.floor(lay.parts.h / m.partRow)
    return lay
end

-- What's wrong with a layout: empty when every box lies inside the section, nothing is over anything else, the plan is
-- big enough to read, the PARTS list shows L.partsMinRows rows and the Overview's box is tall enough.
function L.problems(lay)
    local out = {}
    local m, w, h = lay.m, lay.w, lay.h
    local function inside(b, name)
        if b == nil then return end
        if b.x < 0 or b.y < 0 or b.x + b.w > w + 0.5 or b.y + b.h > h + 0.5 then out[#out + 1] = name .. " outside the section" end
    end
    inside(lay.list, "base list")
    inside(lay.newBase, "New base")
    inside(lay.tick, "show-bases tick box")
    inside(lay.baseBtn, "Base...")
    for id, b in pairs(lay.tabs) do inside(b, id .. " tab") end
    inside(lay.plan, "plan")
    inside(lay.parts, "parts list")
    inside(lay.floorBtn, "floor switch")
    for id, b in pairs(lay.tools) do inside(b, id .. " tool") end
    if lay.toolsRight > lay.content.x + lay.content.w + 0.5 then out[#out + 1] = "toolbar too wide" end
    if lay.tick.need > lay.tick.w + 0.5 then out[#out + 1] = "show-bases tick box label too wide" end
    if lay.list.h < 2 * m.baseRow then out[#out + 1] = "base list shows under 2 bases" end
    if lay.name.w < L.nameMin then out[#out + 1] = "base name too narrow" end
    if lay.tabsRight > lay.baseBtn.x and lay.tabs.plan.y == lay.baseBtn.y then out[#out + 1] = "tabs over Base..." end
    if lay.plan.w < L.planMin then out[#out + 1] = "plan too small" end
    if lay.parts.w < L.partsMinW then out[#out + 1] = "parts list too narrow" end
    if lay.partRows < L.partsMinRows then out[#out + 1] = "parts list shows under " .. L.partsMinRows .. " rows" end
    if lay.parts.x < lay.plan.x + lay.plan.w then out[#out + 1] = "parts list over the plan" end
    if lay.floorBtn.x < lay.plan.x + textW(UIFont.Small, lay.planHead.text) then out[#out + 1] = "floor switch over the plan's heading" end
    if lay.legend and lay.legendY + #lay.legend * m.line > h + 0.5 then out[#out + 1] = "legend outside the section" end
    if lay.list.x + lay.list.w > lay.content.x then out[#out + 1] = "base list over the content" end
    if lay.overview.h < L.overviewMinH then out[#out + 1] = "overview too short" end
    return out
end

-- Would the section fit w x h at the current font? { w, h, problems, plan (its side), partRows, per, compact, legend,
-- toolRows, lay }. For My people's fit (the "basesFit" event), the self-test and the offline fit tests.
function L.fit(w, h)
    local lay = L.layout(L.metrics(), w, h)
    return { w = w, h = h, problems = L.problems(lay), plan = lay.plan.w, partRows = lay.partRows, per = lay.per,
        compact = lay.compact, legend = lay.legend ~= nil, toolRows = lay.toolRows, lay = lay }
end

return L
