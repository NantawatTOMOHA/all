-- Our talk rows in A-Life 1.5's talk window while its question pool is on (UI2TalkPool, its factions2_questions
-- experiment, on by default). The pool reshapes the window's tabs: Personal shows only questions from the NPC's faction
-- pool (gathered from Personal, World and Supplies), World only its general questions, Supplies nothing, Orders only its
-- own order rows. So every row of ours there (Let's trade., Here, take this., Equip, the medic, Come live at our base,
-- the resident trader's, the refugees' answers, your people's orders) was never offered, whatever its show rule said.
-- Our tab (JimmyHome) and A-Life's other tabs pass through the pool untouched; while it waits on an answer (pending) the
-- pool only trims answer rows, and none of ours is one.
-- The window's available is wrapped (outermost: installed at game start, after A-Life's own wraps loaded) and, while
-- the pool is on for that window, asks the window again without it (UI2TalkPool.on answering false for that window
-- alone, put back at once) and adds the rows of ours that list would have offered: those from Personal, World and
-- Supplies to Personal (where the pool itself gathers them), the impact ones (A-Life's TalkStyle: Let's trade.) first
-- and the rest after A-Life's questions, before its locked hint; those from Orders after its order rows. A row of ours
-- the pool picked itself isn't added twice. Its visible limit isn't applied to ours: the window pages.
-- A tab the server gave to its hook questions alone (TalkHook focus) is left to them.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local TP = J.TalkPool or {}
J.TalkPool = TP

-- The tab ours are added to -> the tabs (without the pool) they come from.
TP.gathers = { Personal = { "Personal", "World", "Supplies" }, Orders = { "Orders" } }
TP.metrics = TP.metrics or { added = 0, failed = 0 }

local function pool()
    local p = type(ProjectALife) == "table" and ProjectALife.UI2TalkPool or nil
    return (type(p) == "table" and type(p.on) == "function") and p or nil
end

-- Is A-Life's pool reshaping this window's tabs now (on, and no answer pending)?
function TP.pooled(win)
    local P = pool()
    if P == nil or type(win) ~= "table" or win.pending ~= nil then return false end
    local ok, on = pcall(P.on, win)
    return ok and on == true
end

function TP.ours(row)
    return type(row) == "table" and row.id ~= nil and J.talkChoiceIds[row.id] ~= nil
end

-- The rows of ours the window would offer under topic without the pool. Its marks (A-Life's per-row notes for the topic
-- shown) are put back as they were. The dialogue trees' prompts offered for the tab (win.treeOffer, TalkTrees) are left
-- out of that list too: with prompts it keeps them and only 4 rows besides (C.cap), which cut ours (a companion's or a
-- resident's orders). A tree being run (treeRun) is left alone: it owns the window then.
function TP.unpooled(original, win, topic)
    local P = pool()
    if P == nil then return {} end
    local saved, marks, offer = P.on, win.marks, win.treeOffer
    P.on = function(w, ...)
        if w == win then return false end
        return saved(w, ...)
    end
    win.treeOffer = nil
    local ok, list = pcall(original, win, topic)
    P.on = saved
    win.marks, win.treeOffer = marks, offer
    if not ok or type(list) ~= "table" then
        if not ok then TP.metrics.failed = TP.metrics.failed + 1 end
        return {}
    end
    local out = {}
    for _, row in ipairs(list) do if TP.ours(row) then out[#out + 1] = row end end
    return out
end

-- Shown first in Personal: what A-Life's own styling counts as an impact row (Let's trade. is one).
function TP.impact(row)
    local style = type(ProjectALife) == "table" and ProjectALife.TalkStyle or nil
    if type(style) == "table" and type(style.isImpact) == "function" then
        local ok, yes = pcall(style.isImpact, row, nil)
        if ok then return yes == true end
    end
    return row.id == "ASK_TRADE"
end

local function lockHint(row)
    return type(row) == "table" and row.locked == true and string.sub(tostring(row.id or ""), 1, 5) == "LOCK_"
end

-- list (the pool's) with ours added: impact ones first when front, the rest after the pool's rows and before its locked
-- hint; none twice.
function TP.merge(list, ours, front)
    local have = {}
    for _, row in ipairs(list) do if type(row) == "table" and row.id ~= nil then have[row.id] = true end end
    local lead, rest = {}, {}
    for _, row in ipairs(ours) do
        if not have[row.id] then
            have[row.id] = true
            if front and TP.impact(row) then lead[#lead + 1] = row else rest[#rest + 1] = row end
        end
    end
    if #lead == 0 and #rest == 0 then return list end
    local out, tail = {}, {}
    for _, row in ipairs(lead) do out[#out + 1] = row end
    for _, row in ipairs(list) do
        if lockHint(row) then tail[#tail + 1] = row else out[#out + 1] = row end
    end
    for _, row in ipairs(rest) do out[#out + 1] = row end
    for _, row in ipairs(tail) do out[#out + 1] = row end
    TP.metrics.added = TP.metrics.added + #lead + #rest
    return out
end

-- The server asked for its hook questions alone in this tab (TalkHook: ftState.hook.focus, with rows for the tab): the tab
-- is theirs, ours stay out of it.
function TP.hookFocus(win, topic)
    local state = win.ftState
    local hook = type(state) == "table" and type(state.hook) == "table" and state.hook or nil
    if hook == nil or hook.focus ~= true then return false end
    local H = type(ProjectALife) == "table" and ProjectALife.UI2TalkHook or nil
    if type(H) ~= "table" or type(H.rowsFor) ~= "function" then return true end
    local ok, rows = pcall(H.rowsFor, win, topic)
    return not ok or type(rows) ~= "table" or #rows > 0
end

function TP.availableWrap(original)
    return function(self, topic, ...)
        local list = original(self, topic, ...)
        local from = TP.gathers[topic]
        if from == nil or type(list) ~= "table" or not TP.pooled(self) or TP.hookFocus(self, topic) then return list end
        local ours = {}
        for _, t in ipairs(from) do
            for _, row in ipairs(TP.unpooled(original, self, t)) do ours[#ours + 1] = row end
        end
        return TP.merge(list, ours, topic == "Personal")
    end
end

-- A-Life 1.5.2 keeps only a talk tab's first 16 rows (TalkMenu.capChoices, its talk_close_guard), and ours come last in
-- its list, so on a crowded tab they were the ones cut. Its cap applies to its own rows; ours are all kept, in place.
local function isOurs(row) return type(row) == "table" and row.id ~= nil and J.talkChoiceIds[row.id] ~= nil end

function TP.capWrap(original)
    return function(list, ...)
        if type(list) ~= "table" then return original(list, ...) end
        local theirs, any = {}, false
        for _, row in ipairs(list) do
            if isOurs(row) then any = true else theirs[#theirs + 1] = row end
        end
        if not any then return original(list, ...) end
        local kept = {}
        for _, row in ipairs(original(theirs, ...) or theirs) do kept[row] = true end
        local out = {}
        for _, row in ipairs(list) do
            if kept[row] or isOurs(row) then out[#out + 1] = row end
        end
        return out
    end
end

-- Only where A-Life has the pool (1.5): on 1.4.6 nothing to install and nothing missing. The cap only where it exists.
J.addInstaller("talk_pool", function()
    local menu = J.resolve("ProjectALife.TalkMenu")
    local cap = type(menu) == "table" and type(menu.capChoices) == "function"
    if cap then J.wrap("talk_pool", "ProjectALife.TalkMenu", "capChoices", TP.capWrap) end
    if pool() == nil or type(J.resolve("ProjectALife.UI2Talk.Window")) ~= "table" then
        if not cap then return J.NOTHING_TO_INSTALL end
        return
    end
    J.wrap("talk_pool", "ProjectALife.UI2Talk.Window", "available", TP.availableWrap)
end)

return TP
