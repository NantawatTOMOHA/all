-- The faction window's side menu (docs/ui-rework.md, milestone 1): Home, People, Schedule, Bases, Missions, Reputation,
-- News down the left edge, each with a small badge (how many people, the schedule's gaps, how many bases, missions out,
-- news not seen yet), and NPC safety at its foot. It replaces the tab strip: each section is one of the window's panels,
-- shown alone in the content area (FactionWindow.lua W.showSection). The badges and the layout are data here, so the
-- offline tests read them; NPC safety is another feature, reached only through the events npcSafetyState / npcSafetyToggle.

require "ISUI/ISPanel"
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/FactionCards"
require "ProjectALifeJimmy/Services/Style"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local UIFont = J.Chrome15.fonts   -- (A-Life 1.5: its text scale; the game's fonts on 1.4.6)
local F = J.FactionCards

local N = {}
J.FactionNav = N

-- In the menu's order. Keys only: translated when drawn.
N.sections = {
    { id = "home", key = "IGUI_ALJ_Faction_Nav_Home" },
    { id = "people", key = "IGUI_ALJ_Faction_Tab_People" },
    { id = "schedule", key = "IGUI_ALJ_Faction_Tab_Schedule" },
    { id = "bases", key = "IGUI_ALJ_Faction_Tab_Bases" },
    { id = "missions", key = "IGUI_ALJ_Faction_Tab_Missions" },
    { id = "reputation", key = "IGUI_ALJ_Faction_Nav_Reputation" },
    { id = "news", key = "IGUI_ALJ_Faction_Tab_News" },
}

-- The window's one palette (Services/Style.lua, A-Life's colours): every section reads it through here or J.FactionStyle.
N.colors = J.FactionStyle.colors
N.edge = 2   -- the selected item's tan left edge, in pixels
N.pad, N.inset, N.gap, N.minW = 8, 12, 4, 150   -- around the items, the text inside an item, between items, the narrowest menu

-- An item's height, from the font (a doubled font doubles it).
function N.rowH(m) return math.max(30, m.small + 16) end

-- The menu's width for the fonts in use: the longest label and the widest badge side by side (badges measured at two
-- digits), or the safety item, whichever is wider.
function N.width()
    local font = UIFont.Small
    local label, badge = 0, F.textW(font, "99")
    for _, s in ipairs(N.sections) do label = math.max(label, F.textW(font, J.t(s.key))) end
    for _, key in ipairs({ "IGUI_ALJ_Faction_Badge_Gaps", "IGUI_ALJ_Faction_Badge_Out", "IGUI_ALJ_Faction_Badge_New" }) do
        badge = math.max(badge, F.textW(font, J.t(key, 99)))
    end
    local foot = math.max(F.textW(font, J.t("IGUI_ALJ_Faction_Nav_SafetyOn")), F.textW(font, J.t("IGUI_ALJ_Faction_Nav_SafetyOff")))
    return math.floor(math.max(N.minW, 2 * N.pad + 2 * N.inset + math.max(label + N.inset + badge, foot)))
end

-- Where each item goes in a menu h tall: { rows = { { id, key, y, h } }, footer = { y, h } } (the footer at the bottom,
-- never over the last item).
function N.layout(m, h)
    local rowH = N.rowH(m)
    local out, y = { rows = {} }, N.pad
    for i, s in ipairs(N.sections) do
        out.rows[i] = { id = s.id, key = s.key, y = y, h = rowH }
        y = y + rowH + N.gap
    end
    out.footer = { id = "safety", y = math.max(y, (tonumber(h) or 0) - N.pad - rowH), h = rowH }
    return out
end

-- The item at y (an id, "safety" for the footer while it shows), or nil.
function N.hit(layout, y, safetyShown)
    for _, r in ipairs(layout.rows) do
        if y >= r.y and y < r.y + r.h then return r.id end
    end
    local f = layout.footer
    if safetyShown and y >= f.y and y < f.y + f.h then return f.id end
    return nil
end

-- ---------------------------------------------------------------- badges
-- News items newer than seen (the newest hour the player had seen; nil: never looked, so all of them).
function N.newsCount(news, seen)
    local n = 0
    for _, item in ipairs(type(news) == "table" and news or {}) do
        if type(item) == "table" and (seen == nil or (tonumber(item.h) or 0) > seen) then n = n + 1 end
    end
    return n
end

function N.newestNews(news)
    local newest
    for _, item in ipairs(type(news) == "table" and news or {}) do
        local h = type(item) == "table" and tonumber(item.h) or nil
        if h ~= nil and (newest == nil or h > newest) then newest = h end
    end
    return newest
end

-- { [section id] = { text, warn } } for a report: People the head count, Schedule the posts and shifts nobody stands (warn),
-- Bases how many, Missions how many are under way, News what came in since the player last opened News. Nothing for a zero.
function N.badges(report, seen)
    local out = {}
    if type(report) ~= "table" then return out end
    local bases = type(report.bases) == "table" and report.bases or {}
    local people = tonumber(report.people) or 0
    if people > 0 then out.people = { text = tostring(people) } end
    local gaps = 0
    for _, b in ipairs(bases) do
        if type(b) == "table" and type(b.gaps) == "table" then gaps = gaps + #b.gaps end
    end
    if gaps > 0 then out.schedule = { text = gaps == 1 and J.t("IGUI_ALJ_Faction_Badge_Gap1") or J.t("IGUI_ALJ_Faction_Badge_Gaps", gaps), warn = true } end
    if #bases > 0 then out.bases = { text = tostring(#bases) } end
    local missions = type(report.missions) == "table" and #report.missions or 0
    if missions > 0 then out.missions = { text = J.t("IGUI_ALJ_Faction_Badge_Out", missions) } end
    local new = N.newsCount(report.news, seen)
    if new > 0 then out.news = { text = J.t("IGUI_ALJ_Faction_Badge_New", new) } end
    return out
end

-- ---------------------------------------------------------------- news seen (per player, on this machine)
-- The newest news hour each player has seen, per window (your people, or a faction an admin looks at): in the player's
-- mod data (jimmyNewsSeen), and in memory when there is no player to keep it on.
N.memory = {}

function N.scopeKey(report)
    local scope = type(report) == "table" and type(report.scope) == "table" and report.scope or {}
    return tostring(scope.kind or "") .. ":" .. tostring(scope.name or "")
end

local function store()
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    local _, data = J.call(player, "getModData")
    if type(data) ~= "table" then return N.memory end
    if type(data.jimmyNewsSeen) ~= "table" then data.jimmyNewsSeen = {} end
    return data.jimmyNewsSeen
end

function N.seen(report)
    return tonumber(store()[N.scopeKey(report)])
end

-- The player looked at the report's news: everything in it is seen.
function N.markSeen(report)
    local newest = N.newestNews(type(report) == "table" and report.news or nil)
    if newest == nil then return false end
    local s, key = store(), N.scopeKey(report)
    s[key] = math.max(tonumber(s[key]) or newest, newest)
    return true
end

-- ---------------------------------------------------------------- NPC safety (another feature: events only)
N.safetyState = { shown = false, on = false }

function N.safety()
    local st = N.safetyState
    st.shown, st.on = false, false
    J.emit("npcSafetyState", st)
    return st
end

-- ---------------------------------------------------------------- the widget
local function text(el, s, x, y, c) el:drawText(s, x, y, c[1], c[2], c[3], 1, UIFont.Small) end

function N.draw(el, W)
    local m = W.m or F.metrics()
    local c = N.colors
    local w, h = el:getWidth(), el:getHeight()
    local a15 = J.Chrome15.on()   -- (A-Life 1.5: its soft rows on the plate, no fill of our own)
    if not a15 then el:drawRect(0, 0, w, h, J.FactionStyle.alpha.panel, c.panel[1], c.panel[2], c.panel[3]) end
    el:drawRect(w - 1, 0, 1, h, a15 and 0.6 * J.Chrome15.opacity() or 1, c.panelEdge[1], c.panelEdge[2], c.panelEdge[3])
    local lay = N.layout(m, h)
    local st = N.safety()
    local over
    local _, inside = J.call(el, "isMouseOver")
    if inside == true then
        local _, my = J.call(el, "getMouseY")
        over = N.hit(lay, tonumber(my) or -1, st.shown)
    end
    local badges = W.badges or {}
    for _, r in ipairs(lay.rows) do
        local on = r.id == W.section
        if a15 then J.Chrome15.rowSoft(el, N.pad, r.y, w - 2 * N.pad, r.h, on and 2 or (r.id == over and 1 or 0))
        elseif on then   -- (the selection green, a thin tan edge at its left)
            el:drawRect(N.pad, r.y, w - 2 * N.pad, r.h, 1, c.selected[1], c.selected[2], c.selected[3])
            el:drawRect(N.pad, r.y, N.edge, r.h, 1, c.accent[1], c.accent[2], c.accent[3])
        elseif r.id == over then el:drawRect(N.pad, r.y, w - 2 * N.pad, r.h, J.FactionStyle.alpha.over, c.over[1], c.over[2], c.over[3]) end
        local ty = r.y + math.floor((r.h - m.small) / 2)
        text(el, J.t(r.key), N.pad + N.inset, ty, on and c.name or c.text)
        local b = badges[r.id]
        if b ~= nil then
            local bc = b.warn and c.warn or c.muted
            el:drawTextRight(b.text, w - N.pad - N.inset, ty, bc[1], bc[2], bc[3], 1, UIFont.Small)
        end
    end
    if st.shown then
        local f = lay.footer
        if not (a15 and J.Chrome15.divider(el, N.pad, f.y - N.gap, w - 2 * N.pad)) then
            el:drawRect(N.pad, f.y - N.gap, w - 2 * N.pad, 1, 1, c.panelEdge[1], c.panelEdge[2], c.panelEdge[3])
        end
        text(el, J.t(st.on and "IGUI_ALJ_Faction_Nav_SafetyOn" or "IGUI_ALJ_Faction_Nav_SafetyOff"), N.pad + N.inset,
            f.y + math.floor((f.h - m.small) / 2), over == "safety" and c.text or c.muted)
    end
end

-- A click: a section shows; the footer toggles NPC safety, as its sidebar button does.
function N.click(W, el, y)
    local m = W.m or F.metrics()
    local _, h = J.call(el, "getHeight")
    local id = N.hit(N.layout(m, tonumber(h) or 0), y, N.safety().shown)
    if id == "safety" then
        J.emit("npcSafetyToggle")
        return id
    end
    if id ~= nil then W.showSection(id) end
    return id
end

-- The menu as a child of the window at x, y, w x h.
function N.build(W, window, x, y, w, h)
    local panel = ISPanel:new(x, y, w, h)
    panel:initialise()
    panel.background = false
    local basePrerender = panel.prerender
    panel.prerender = function(self)
        if type(basePrerender) == "function" then basePrerender(self) end
        pcall(N.draw, self, W)
    end
    panel.onMouseDown = function(self, _, my)
        pcall(N.click, W, self, my)
        return true
    end
    window:addChild(panel)
    return panel
end

return N
