-- My people's Bases section (docs/base-manager.md): everything about your bases in one place, inside the My people window
-- (the Residents feature's FactionWindow.lua gives it the section's panel through the "basesSection" event; features
-- never call each other).
--   left       your bases (admins in MP: all of them), each with a line ("6 people · 3 posts", or what's missing in
--              warn), the chosen one marked as the side menu marks its section; "Show bases on the ground"; + New base
--   right      the chosen base's name, owner, people and beds, the Plan / Overview tabs and its Base... menu (rename,
--              give to my faction, delete). Plan: one "Place in the world" toolbar (land, building, guard posts, stores by
--              kind, body dump); the PLAN (a top-down drawing of its parts for one floor) and the PARTS list (buildings,
--              guard posts, stores by kind, grounds): hovering a part in either makes it glow on the ground, clicking one
--              opens its menu. Overview: My people draws the base's counts there (tiles, stores, ammo by calibre, notes:
--              FactionBases.lua) in the box this sends with the "basesView" event.
-- A tool hides My people while you click in the world (SelectTool.lua: a slim bar at the top of the screen; the event
-- "basesPlacing") and brings it back on Bases with Done, Esc or a right-click ("basesPlaced"). Clicking an existing post
-- with its tool removes it; clicking a store turns that kind on or off for it. It reads the bases the client already has
-- (BaseAreas ModData) and sends edits through the usual "base" command; who stands each post and the beds come from My
-- people's last report (the "baseInfo" event). Every old way in (right-click > Bases > Base manager, the "openBasesManager"
-- and "newBase" events) opens My people on this section.

require "ISUI/ISScrollingListBox"
require "ISUI/ISButton"
require "ISUI/ISPanel"
require "ISUI/ISTickBox"
require "ISUI/ISModalDialog"
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Services/Style"
require "ProjectALifeJimmy/Services/StoreKinds"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/BaseAreas/SelectTool"
require "ProjectALifeJimmy/Features/BaseAreas/Menu"
require "ProjectALifeJimmy/Features/BaseAreas/ManagerPlan"
require "ProjectALifeJimmy/Features/BaseAreas/ManagerLayout"
require "ProjectALifeJimmy/Services/Chrome15"
local J = ProjectALifeJimmy
local UIFont = J.Chrome15.fonts   -- (A-Life 1.5: its text scale; the game's fonts on 1.4.6)

local M = { panel = nil, baseId = nil, sig = nil, frame = 0, floor = nil, picked = nil, infos = {}, tab = "plan" }
J.BaseManager = M

local Pl, L, St = J.BaseManagerPlan, J.BaseManagerLayout, J.Style
local SC = St.colors
local C15 = J.Chrome15

local roleHelp = {
    main = "IGUI_ALJ_BaseManager_HelpMain",
    quarters = "IGUI_ALJ_BaseManager_HelpQuarters",
}

local function B() return J.BaseAreas end
local function O() return J.BaseOverlay end
local function K() return J.StoreKinds end
local function player() return getSpecificPlayer(0) end
local function send(args) local p = player() if p then J.BaseAreaMenu.send(p, args) end end
local function textW(font, text) return L.textW(font, text) end

local function sameTile(a, x, y, z)
    return type(a) == "table" and a.x == x and a.y == y and math.floor(tonumber(a.z) or 0) == math.floor(tonumber(z) or 0)
end

-- The bases this player can manage (admins in MP: every base), sorted by name.
function M.bases(p)
    local who = B().who(p)
    local list = B().basesFor(who.key, who.faction, who.admin and J.isMultiplayer())
    table.sort(list, function(a, b) return tostring(a.name) < tostring(b.name) or (a.name == b.name and tostring(a.id) < tostring(b.id)) end)
    return list, who
end

M.parts = Pl.parts

-- What the faction window's last report knows about a base (people, who stands each post now, the beds per quarters):
-- the Residents feature fills it through the "baseInfo" event when it has a report; else empty.
function M.info(base)
    local ask = { baseId = base and base.id }
    if base ~= nil then J.emit("baseInfo", ask) end
    return ask
end

local function infoSig(info)
    local parts = { tostring(info.people) }
    for i, p in pairs(type(info.posts) == "table" and info.posts or {}) do parts[#parts + 1] = i .. "=" .. tostring(type(p) == "table" and p.name or p) end
    for id, n in pairs(type(info.rooms) == "table" and info.rooms or {}) do parts[#parts + 1] = tostring(id) .. ":" .. tostring(n) end
    return table.concat(parts, ",")
end

-- Changes whenever anything the window shows changes.
function M.signature(bases, infos)
    local parts = {}
    for _, base in ipairs(bases) do
        parts[#parts + 1] = base.id .. "|" .. tostring(base.name) .. "|" .. B().ownerLabel(base) .. "|" .. tostring(base.beds) .. "|" .. tostring(base.quartersStores)
        for _, row in ipairs(M.parts(base)) do parts[#parts + 1] = row.key .. "=" .. row.label end
        local d = base.dump
        if type(d) == "table" then parts[#parts + 1] = "dump@" .. tostring(d.x) .. "," .. tostring(d.y) .. "," .. tostring(d.z) end
        if infos and infos[base.id] then parts[#parts + 1] = infoSig(infos[base.id]) end
    end
    return table.concat(parts, ";")
end

-- Why a tile can't take a store (of kind, when given: that kind is full and this tile isn't one yet), or nil.
function M.storeProblem(base, x, y, z, kind)
    local here = B().baseAt(x, y, 0)
    if here == nil or here.id ~= base.id then return J.t("IGUI_ALJ_BaseManager_Outside", tostring(base.name)) end
    if B().containerAt(x, y, z) ~= true then return J.t("IGUI_ALJ_BaseManager_NoContainer") end
    if kind then
        local clash = B().storeClash(B().storeAt(B().base(base.id) or base, x, y, z), kind)
        if clash then return B().explain(clash) end
    end
    local limit = kind and K().limit(kind) or nil   -- (nil: no limit for this kind; K.maxTiles is the server's)
    if limit then
        local fresh = B().base(base.id) or base
        local st = B().storeAt(fresh, x, y, z)
        if not (st and st.kinds and st.kinds[kind]) and #B().storesOf(fresh, kind) >= limit then return B().explain("too_many_kind:" .. kind) end
    end
    return nil
end

function M.postProblem(base, x, y, z)
    local here = B().baseAt(x, y, 0)
    if here == nil or here.id ~= base.id then return J.t("IGUI_ALJ_BaseManager_Outside", tostring(base.name)) end
    return nil
end

local function selectedBase()
    return M.baseId and B().base(M.baseId) or nil
end
M.selectedBase = selectedBase

-- ---------------------------------------------------------------- tools
-- My people hides while a tool is open (the event "basesPlacing": ask.hid when it did, and the bar then says Esc or Done
-- brings it back) and comes back on Bases when the tool closes ("basesPlaced": with My people closed, as after the
-- "newBase" event from elsewhere, it opens on Bases then).
local function withTool(tool)
    if tool == nil then return end
    local ask = { tool = tool }
    J.emit("basesPlacing", ask)
    if ask.hid then tool.backNote = true end
    M.tool = tool
    tool.onClose = function()
        if M.tool == tool then M.tool = nil end
        M.sig = nil
        J.emit("basesPlaced", { tool = tool })
    end
end

-- A running count for the placing bar ("+2 added"): how many of a part the base has now.
local function counter(baseId, fn)
    return function()
        local fresh = B().base(baseId)
        return fresh and fn(fresh) or 0
    end
end

function M.addLand()
    local base = selectedBase()
    if base == nil then return end
    withTool(J.BaseSelectTool.open(player(), "grounds", base.id, function(q, r)
        J.BaseAreaMenu.send(q, { op = "addArea", baseId = base.id, role = "grounds", x1 = r.x1, y1 = r.y1, x2 = r.x2, y2 = r.y2 })
    end, { title = J.t("IGUI_ALJ_BaseManager_LandTitle", tostring(base.name)) }))
end

-- A woodlot (docs/jobs-plan.md J5a): a drag on the ground, where the woodcutter fells trees; outside the grounds too.
function M.addWoodlot()
    local base = selectedBase()
    if base == nil then return end
    local def = B().zoneKinds.woodlot
    withTool(J.BaseSelectTool.open(player(), "zone", base.id, function(q, r)
        J.BaseAreaMenu.send(q, { op = "zone", baseId = base.id, kind = "woodlot", x1 = r.x1, y1 = r.y1, x2 = r.x2, y2 = r.y2, z = 0 })
    end, { title = J.t("IGUI_ALJ_BaseManager_WoodlotTitle", tostring(base.name), def.maxSide), zoneKind = "woodlot" }))
end

-- A quarters area (BaseAreas.drawnProblem): a drag anywhere on the grounds, indoors or out - a tent camp, a building you
-- built - where the crew sleeps in whatever beds, tents and sleeping bags it holds.
function M.addQuarters()
    local base = selectedBase()
    if base == nil then return end
    withTool(J.BaseSelectTool.open(player(), "quarters", base.id, function(q, r)
        J.BaseAreaMenu.send(q, { op = "addArea", baseId = base.id, role = "quarters", drawn = true, x1 = r.x1, y1 = r.y1, x2 = r.x2, y2 = r.y2 })
    end, { title = J.t("IGUI_ALJ_BaseManager_QuartersAreaTitle", tostring(base.name), B().drawnMaxSide) }))
end

function M.newBase()
    local p = player()
    local who = B().who(p)
    local tool = J.BaseSelectTool.open(p, "create", nil, function(q, r)
        J.BaseAreaMenu.prompt(who.faction and J.t("IGUI_ALJ_BaseMenu_NameOwned", who.faction) or J.t("IGUI_ALJ_BaseMenu_Name"), J.t("IGUI_ALJ_BaseMenu_DefaultName"),
            function(name) J.BaseAreaMenu.send(q, { op = "create", name = name, role = "grounds", x1 = r.x1, y1 = r.y1, x2 = r.x2, y2 = r.y2 }) end)
    end)
    withTool(tool)
    return tool
end

-- + New base: draw its grounds, or start from your house.
function M.newBaseRows(p)
    local rows = { { label = J.t("IGUI_ALJ_BaseManager_NewDraw"), run = M.newBase } }
    local fromHouse = function() return J.BaseAreaMenu.fromHouse(p or player()) end
    rows[2] = { label = J.t("IGUI_ALJ_BaseManager_NewFromHouse"), run = fromHouse, tip = J.t("IGUI_ALJ_BaseManager_NewFromHouseTip") }
    return rows
end

function M.newBaseMenu()
    local p = player()
    if p == nil then return nil end
    return M.menu(M.newBaseRows(p))
end

-- New base asked from elsewhere (the "newBase" event): the same drag; My people opens on Bases when it is done.
-- ask.started says the tool opened.
function M.newBaseAsked(ask)
    if type(ask) ~= "table" or not B().inUse() or player() == nil then return end
    local tool = M.newBase()
    if tool == nil then return end
    ask.started = true
end

-- The building on a tile: its footprint, and the area already marked on it (if any).
local function buildingAt(x, y, z)
    local okCell, cell = pcall(getCell)
    local _, square = J.call(okCell and cell or nil, "getGridSquare", x, y, z)
    local rect = J.BaseAreaMenu.buildingRect(square)
    if rect == nil then return nil end
    local marked = B().areaMatching(rect.x1, rect.y1, rect.x2, rect.y2)
    if marked and marked.role == "grounds" then marked = nil end
    return rect, marked
end

-- The room on a tile (the game's RoomDef): its footprint, floor, id and name, or nil.
local function roomAt(x, y, z)
    local okCell, cell = pcall(getCell)
    local _, square = J.call(okCell and cell or nil, "getGridSquare", x, y, z)
    local id = J.roomKey(square)   -- exact (a Lua number can't hold a room id)
    local _, room = J.call(square, "getRoom")
    local _, def = J.call(room, "getRoomDef")
    -- A room can be several rectangles (an L-shaped bedroom): take in all of them.
    local x1, y1, x2, y2 = B().roomBounds(def)
    if id == nil or x1 == nil then return nil end
    local _, name = J.call(def, "getName")
    return { id = id, legacy = J.roomLegacyKey(square), at = { x = math.floor(x), y = math.floor(y) },
        name = type(name) == "string" and name or nil, z = math.floor(tonumber(z) or 0),
        -- (tiles are checked by room id too: the outline is the rectangles' box)
        x1 = math.floor(x1), y1 = math.floor(y1), x2 = math.floor(x2), y2 = math.floor(y2) }
end
M.roomAt = roomAt

local function roomArea(baseId, room) return B().roomArea(baseId, room) end

function M.markBuilding()
    local base = selectedBase()
    if base == nil then return end
    local check = function(x, y, z)
        local rect, marked = buildingAt(x, y, z)
        if rect == nil then return J.t("IGUI_ALJ_BaseManager_NotBuilding") end
        if marked and marked.baseId ~= base.id then return J.t("IGUI_ALJ_BaseManager_OtherBase") end
        return nil
    end
    withTool(J.BaseSelectTool.openPick(player(), J.t("IGUI_ALJ_BaseManager_MarkTitle", base.name), O().colors.main, function(q, x, y, z)
        local rect, marked = buildingAt(x, y, z)
        if rect == nil then return end
        local menu = ISContextMenu.get(0, getMouseX(), getMouseY())
        if marked then
            for _, role in ipairs({ "main", "quarters" }) do
                if role ~= marked.role then
                    menu:addOption(J.t("ContextMenu_ALJ_BaseMenu_MakeIt", J.t(roleHelp[role])), q, function(p) J.BaseAreaMenu.send(p, { op = "role", id = marked.id, role = role }) end)
                end
            end
            menu:addOption(J.t("ContextMenu_ALJ_BaseMenu_Unmark"), q, function(p) J.BaseAreaMenu.send(p, { op = "remove", id = marked.id }) end)
        else
            for _, role in ipairs({ "main", "quarters" }) do
                menu:addOption(J.t(roleHelp[role]), q, function(p)
                    J.BaseAreaMenu.send(p, { op = "addArea", baseId = base.id, role = role, x1 = rect.x1, y1 = rect.y1, x2 = rect.x2, y2 = rect.y2 })
                end)
            end
        end
        -- Just this room as quarters (residents live and sleep in their own room; its beds decide how many).
        local room = roomAt(x, y, z)
        if room then
            local shown = J.t("IGUI_ALJ_BaseManager_RoomOnFloor", room.name or J.t("IGUI_ALJ_BaseManager_ThisRoom"), room.z + 1)
            local existing = roomArea(base.id, room)
            if existing then
                menu:addOption(J.t("ContextMenu_ALJ_BaseMenu_UnmarkRoom", shown), q, function(p) J.BaseAreaMenu.send(p, { op = "remove", id = existing.id }) end)
            else
                menu:addOption(J.t("ContextMenu_ALJ_BaseMenu_RoomQuarters", shown), q, function(p)
                    J.BaseAreaMenu.send(p, { op = "addArea", baseId = base.id, role = "quarters", x1 = room.x1, y1 = room.y1, x2 = room.x2, y2 = room.y2,
                        roomId = room.id, roomName = room.name, z = room.z })
                end)
            end
        end
    end, false, { check = check, hint = J.t("IGUI_ALJ_BaseManager_MarkHint") }))
end

function M.placePosts()
    local base = selectedBase()
    if base == nil then return end
    withTool(J.BaseSelectTool.openPick(player(), J.t("IGUI_ALJ_BaseManager_PostsTitle", base.name), O().colors.post, function(q, x, y, z)
        local fresh = B().base(base.id) or base
        for _, post in ipairs(fresh.posts or {}) do
            if sameTile(post, x, y, z) then return J.BaseAreaMenu.send(q, { op = "unpost", baseId = base.id, x = x, y = y, z = z }) end
        end
        J.BaseAreaMenu.send(q, { op = "post", baseId = base.id, x = x, y = y, z = z })
    end, true, { check = function(x, y, z) return M.postProblem(base, x, y, z) end,
        hint = J.t("IGUI_ALJ_BaseManager_PostsHint"), count = counter(base.id, function(b) return #(b.posts or {}) end) }))
end

function M.placeDump()
    local base = selectedBase()
    if base == nil then return end
    withTool(J.BaseSelectTool.openPick(player(), J.t("IGUI_ALJ_BaseManager_DumpTitle", base.name), O().colors.dump, function(q, x, y, z)
        local fresh = B().base(base.id) or base
        if sameTile(fresh.dump, x, y, z) then return J.BaseAreaMenu.send(q, { op = "dump", baseId = base.id, clear = true }) end
        J.BaseAreaMenu.send(q, { op = "dump", baseId = base.id, x = x, y = y, z = z })
    end, false, { hint = J.t("IGUI_ALJ_BaseManager_DumpHint") }))
end

-- "(n/limit)" for a kind with a limit, "(n)" without one: the text key's arguments (key, ...).
function M.kindCount(key, name, n, kind)
    local limit = K().limit(kind)
    if limit == nil then return J.t(key .. "Any", name, n) end
    return J.t(key, name, n, limit)
end

-- Click containers to turn this kind on or off for them (the tool stays open for more; the stall, drop box and compost bin
-- are one each, so their tool closes after one click).
function M.placeStore(kind)
    local base = selectedBase()
    if base == nil or not K().known[kind] then return nil end
    local limit = K().limit(kind)
    local name = J.t(K().nameKeys[kind])
    local tool = J.BaseSelectTool.openPick(player(), J.t("IGUI_ALJ_BaseManager_StoreTitle", name, base.name), O().colors[kind] or O().colors.weapons, function(q, x, y, z)
        local st = B().storeAt(B().base(base.id) or base, x, y, z)
        local has = st ~= nil and type(st.kinds) == "table" and st.kinds[kind] == true
        J.BaseAreaMenu.send(q, { op = "store", baseId = base.id, x = x, y = y, z = z, kind = kind, on = not has })
    end, limit ~= 1, { check = function(x, y, z) return M.storeProblem(base, x, y, z, kind) end,
        hint = limit ~= nil and J.t("IGUI_ALJ_BaseManager_StoreHint", name, limit) or J.t("IGUI_ALJ_BaseManager_StoreHintAny", name),
        count = counter(base.id, function(b) return #B().storesOf(b, kind) end) })
    withTool(tool)
    return tool
end

-- ---------------------------------------------------------------- part and base actions
function M.removePart(part)
    local base = selectedBase()
    if base == nil or type(part) ~= "table" then return end
    if part.kind == "area" then send({ op = "remove", id = part.area.id })
    elseif part.kind == "post" then send({ op = "unpost", baseId = base.id, x = part.x, y = part.y, z = part.z })
    elseif part.kind == "dump" then send({ op = "dump", baseId = base.id, clear = true })
    elseif part.kind == "zone" then send({ op = "unzone", baseId = base.id, id = part.zone.id })
    elseif part.kind == "store" then send({ op = "store", baseId = base.id, x = part.x, y = part.y, z = part.z, kind = "all", on = false }) end
end

function M.renamePart(part)
    local base = selectedBase()
    if base == nil or type(part) ~= "table" or part.kind ~= "post" then return end
    local post = base.posts[part.index] or {}
    J.BaseAreaMenu.prompt(J.t("IGUI_ALJ_BaseMenu_PostNamePrompt"), post.name or "", function(name)
        send({ op = "postname", baseId = base.id, x = part.x, y = part.y, z = part.z, name = name })
    end)
end

function M.switchRole(part)
    if type(part) ~= "table" or part.kind ~= "area" or part.area.role == "grounds" then return end
    send({ op = "role", id = part.area.id, role = part.area.role == "main" and "quarters" or "main" })
end

-- "Use every container in Quarters": on or off for the chosen base (the server checks it's theirs).
function M.toggleQuartersStores()
    local base = selectedBase()
    if base == nil then return end
    send({ op = "quartersStores", baseId = base.id, on = not B().usesQuarters(base) })
end

-- The switch as a menu row: its state in the label, what it does in the tip.
function M.quartersRow(base)
    local on = B().usesQuarters(base)
    return { label = J.t("IGUI_ALJ_BaseManager_QuartersStores", J.t(on and "IGUI_ALJ_BaseManager_On" or "IGUI_ALJ_BaseManager_Off")),
        run = M.toggleQuartersStores, tip = J.t("IGUI_ALJ_BaseManager_QuartersStoresTip") }
end

function M.renameBase()
    local base = selectedBase()
    if base == nil then return end
    J.BaseAreaMenu.prompt(J.t("IGUI_ALJ_BaseManager_NewName"), base.name, function(name) send({ op = "rename", baseId = base.id, name = name }) end)
end

-- Why this player can't give the base to their faction (in none, or it's already the faction's), or nil.
function M.giveProblem(base, who)
    if base == nil then return "" end
    who = who or B().who(player())
    if who.faction == nil then return J.t("IGUI_ALJ_BaseManager_GiveNoFaction") end
    if base.ownerKind == "faction" and base.owner == who.faction then return J.t("IGUI_ALJ_BaseManager_GiveOwned") end
    return nil
end

function M.giveBase()
    local base = selectedBase()
    if base and M.giveProblem(base) == nil then send({ op = "give", baseId = base.id }) end
end

function M.deleteBase()
    local base = selectedBase()
    if base == nil then return end
    local text = J.t("IGUI_ALJ_BaseManager_DeleteConfirm", tostring(base.name))
    local dialog = ISModalDialog:new(getCore():getScreenWidth() / 2 - 175, getCore():getScreenHeight() / 2 - 60, 350, 120, text, true, nil,
        function(_, button) if button.internal == "YES" then send({ op = "remove", id = base.id }) end end)
    dialog:initialise()
    dialog:addToUIManager()
end

-- Removing a part asks first (the menu opens where you click, so a slip shouldn't undo work): label is the menu line.
function M.confirm(label, fn, arg)
    local base = selectedBase()
    local text = J.t("IGUI_ALJ_BaseManager_ConfirmPart", tostring(label), tostring(base and base.name or ""))
    local dialog = ISModalDialog:new(getCore():getScreenWidth() / 2 - 175, getCore():getScreenHeight() / 2 - 60, 350, 120, text, true, nil,
        function(_, button) if button.internal == "YES" then fn(arg) end end)
    dialog:initialise()
    dialog:addToUIManager()
    return dialog
end

-- ---------------------------------------------------------------- menus
-- Rows of a menu: { label, run (called with arg), arg, tip, sub (rows) }; a row with neither run nor sub is greyed.
local function storeAtLabel(st)
    local names = {}
    for _, k in ipairs(K().order) do if type(st.kinds) == "table" and st.kinds[k] then names[#names + 1] = J.t(K().nameKeys[k]) end end
    return J.t("IGUI_ALJ_BaseManager_MenuStoreAt", st.x, st.y, Pl.floorText(st.z), table.concat(names, ", "))
end

-- A part's menu (a click on it in the PARTS list or the plan). Every old button's action is here: Rename post,
-- Switch Main / Quarters and Remove.
function M.partMenuRows(base, part)
    if base == nil or type(part) ~= "table" then return {} end
    local rows = {}
    local function add(key, run, arg, tip)
        local label, asks = J.t(key), nil
        if run == M.removePart then asks, run = M.removePart, function(a) M.confirm(label, M.removePart, a) end end
        rows[#rows + 1] = { label = label, run = run, arg = arg, tip = tip, asks = asks }
    end
    if part.kind == "area" then
        local a = part.area
        if a.role == "grounds" then add("IGUI_ALJ_BaseManager_MenuRemoveLand", M.removePart, part)
        else
            if a.drawn ~= true then   -- (a dragged-out area is quarters only)
                add(a.role == "main" and "IGUI_ALJ_BaseManager_MenuMakeQuarters" or "IGUI_ALJ_BaseManager_MenuMakeMain", M.switchRole, part,
                    J.t(roleHelp[a.role == "main" and "quarters" or "main"]))
            end
            add(a.roomId and "IGUI_ALJ_BaseManager_MenuUnmarkRoom" or "IGUI_ALJ_BaseManager_MenuUnmark", M.removePart, part)
        end
    elseif part.kind == "zone" then
        add("IGUI_ALJ_BaseManager_MenuRemoveWoodlot", M.removePart, part)
    elseif part.kind == "post" then
        add("IGUI_ALJ_BaseManager_MenuRenamePost", M.renamePart, part)
        add("IGUI_ALJ_BaseManager_MenuRemovePost", M.removePart, part)
    elseif part.kind == "dump" then
        if part.unset then add("IGUI_ALJ_BaseManager_MenuPlaceDump", M.placeDump, nil, J.t("IGUI_ALJ_BaseManager_DumpTip"))
        else
            add("IGUI_ALJ_BaseManager_MenuMoveDump", M.placeDump, nil, J.t("IGUI_ALJ_BaseManager_DumpTip"))
            add("IGUI_ALJ_BaseManager_MenuRemoveDump", M.removePart, part)
        end
    elseif part.kind == "quarters" then
        rows[#rows + 1] = M.quartersRow(base)
    elseif part.kind == "store" then
        local kinds = 0
        for _, k in ipairs(K().order) do
            if type(part.kinds) == "table" and part.kinds[k] then
                kinds = kinds + 1
                local label = J.t("IGUI_ALJ_BaseManager_MenuNotKind", J.t(K().nameKeys[k]))
                rows[#rows + 1] = { label = label, arg = k,
                    run = function(kind) M.confirm(label, function(kd) send({ op = "store", baseId = base.id, x = part.x, y = part.y, z = part.z, kind = kd, on = false }) end, kind) end }
            end
        end
        if kinds ~= 1 then add("IGUI_ALJ_BaseManager_MenuNotStore", M.removePart, part) end
    end
    return rows
end

-- A store kind's menu (a click on its cell): place more or take some away (the tool), and each container of that kind
-- with its own menu.
function M.kindMenuRows(base, kind)
    if base == nil or not K().known[kind] then return {} end
    local rows = { { label = M.kindCount("IGUI_ALJ_BaseManager_MenuPlaceStores", J.t(K().nameKeys[kind]), #B().storesOf(base, kind), kind),
        run = M.placeStore, arg = kind, tip = J.t("IGUI_ALJ_BaseManager_StoresTip") } }
    for _, part in ipairs(M.parts(base)) do
        if part.kind == "store" and type(part.kinds) == "table" and part.kinds[kind] then
            rows[#rows + 1] = { label = storeAtLabel(part), sub = M.partMenuRows(base, part) }
        end
    end
    return rows
end

-- Stores... in the toolbar: the kinds with how many the base has ("Food (1/3)", "Food (1)" with no limit); a kind opens the
-- pick tool.
function M.storesRows(base)
    local rows = {}
    for _, k in ipairs(K().order) do
        local n = #B().storesOf(base, k)
        if n > 0 or K().offered(k) then   -- (Trade goods only while resident traders are on)
            rows[#rows + 1] = { label = M.kindCount("IGUI_ALJ_BaseManager_StoreKindCount", J.t(K().nameKeys[k]), n, k), run = M.placeStore, arg = k }
        end
    end
    rows[#rows + 1] = M.quartersRow(base)
    return rows
end

-- Base...: rename, give to my faction (greyed with why when it can't be), every container in Quarters on / off, delete
-- (asks first).
function M.baseMenuRows(base, who)
    if base == nil then return {} end
    local give = M.giveProblem(base, who)
    return {
        { label = J.t("IGUI_ALJ_BaseManager_MenuRename"), run = M.renameBase },
        { label = J.t("IGUI_ALJ_BaseManager_Give"), run = give == nil and M.giveBase or nil, tip = give or J.t("IGUI_ALJ_BaseManager_GiveTip") },
        M.quartersRow(base),
        { label = J.t("IGUI_ALJ_BaseManager_MenuDelete"), run = M.deleteBase },
    }
end

local function tooltip(option, text)
    if ISToolTip == nil or option == nil or text == nil then return end
    local ok, tip = pcall(function() return ISToolTip:new() end)
    if not ok or tip == nil then return end
    pcall(function() tip:initialise() end)
    tip.description = text
    option.toolTip = tip
end

-- The game raises windows once a frame, as one batch that keeps their order: a menu opened by a click in this window
-- lands in that batch and stays under the window, so it is raised again a couple of frames later.
M.raiseFrames = 2
function M.raiseLater(menu) M.menuRaise = { menu = menu, frames = M.raiseFrames } end

function M.raiseTick()
    local r = M.menuRaise
    if r == nil then return false end
    r.frames = r.frames - 1
    if r.frames > 0 then return false end
    M.menuRaise = nil
    local _, visible = J.call(r.menu, "getIsVisible")
    if visible ~= true then return false end
    J.call(r.menu, "bringToTop")
    for _, sub in ipairs(type(r.menu.instanceMap) == "table" and r.menu.instanceMap or {}) do J.call(sub, "bringToTop") end
    return true
end

-- A menu at the mouse from rows.
function M.menu(rows)
    local menu = ISContextMenu.get(0, getMouseX(), getMouseY())
    local function build(into, list)
        for _, r in ipairs(list) do
            local option = into:addOption(r.label, r.arg, r.run)
            if option ~= nil and r.run == nil and r.sub == nil then option.notAvailable = true end
            tooltip(option, r.tip)
            if r.sub ~= nil then
                local sub = ISContextMenu:getNew(into)
                into:addSubMenu(option, sub)
                build(sub, r.sub)
            end
        end
    end
    build(menu, rows)
    M.raiseLater(menu)
    return menu
end

function M.storesMenu()
    local base = selectedBase()
    if base == nil then return nil end
    return M.menu(M.storesRows(base))
end

function M.baseMenu()
    local base = selectedBase()
    if base == nil then return nil end
    return M.menu(M.baseMenuRows(base, B().who(player())))
end

-- A click on a part (PARTS list or plan): it stays marked and glowing while its menu is open.
function M.openPart(part)
    local base = selectedBase()
    if base == nil or type(part) ~= "table" then return nil end
    M.picked = part.key
    return M.menu(M.partMenuRows(base, part))
end

function M.openKind(kind)
    local base = selectedBase()
    if base == nil then return nil end
    M.picked = "kind:" .. tostring(kind)
    return M.menu(M.kindMenuRows(base, kind))
end

-- ---------------------------------------------------------------- the section
local function write(el, text, x, y, c, font, a)
    c = c or SC.text
    el:drawText(tostring(text), x, y, c[1], c[2], c[3], a or 1, font or UIFont.Small)
end

local function fill(el, x, y, w, h, c, a) el:drawRect(x, y, w, h, a or 1, c[1], c[2], c[3]) end
local function edge(el, x, y, w, h, c, a) el:drawRectBorder(x, y, w, h, a or 1, c[1], c[2], c[3]) end

-- The text cut to a width, with "..." when it had to be.
local function cut(font, text, w)
    text = tostring(text)
    if textW(font, text) <= w then return text end
    while #text > 1 and textW(font, text .. "...") > w do text = string.sub(text, 1, #text - 1) end
    return text .. "..."
end

-- A store kind cell's boxes on a line of the grid, list-relative: { x, w } each.
M.cellGap, M.rowInset, M.scrollRoom = 6, 4, 16
function M.cellBoxes(width, per)
    local inner = width - 2 * M.rowInset - M.scrollRoom
    local w = math.floor((inner - (per - 1) * M.cellGap) / per)
    local out = {}
    for i = 1, per do out[i] = { x = M.rowInset + (i - 1) * (w + M.cellGap), w = w } end
    return out
end

-- The list row under a y (list coordinates), as the game's rowAt counts heights.
local function rowAtY(list, y)
    local y0 = 0
    for i, it in ipairs(type(list.items) == "table" and list.items or {}) do
        local h = tonumber(it.height) or list.itemheight or 0
        if y >= y0 and y < y0 + h then return it, i end
        y0 = y0 + h
    end
    return nil
end

-- Is the mouse on this row? As the game's own doDrawItem asks: over the list, not on its scroll bar (moving onto the
-- bar keeps mouseoverselected as it was).
function M.rowHovered(list, item)
    if list.mouseoverselected ~= item.index then return false end
    local _, inList = J.call(list, "isMouseOver")
    local _, onBar = J.call(list, "isMouseOverScrollBar")
    return inList == true and onBar ~= true
end

function M.drawBaseRow(list, y, item, alt)
    local h = item.height or list.itemheight
    local base = item.item
    local m = M.m
    if base == nil then
        write(list, item.text, 10, y + 8, SC.muted)
        return y + h
    end
    local chosen = base.id == M.baseId
    local w = list:getWidth()
    if C15.on() then   -- (A-Life 1.5: its soft rows, the chosen base picked)
        C15.rowSoft(list, 2, y + 2, w - 4, h - 4, chosen and 2 or (M.rowHovered(list, item) and 1 or 0))
    elseif chosen then
        fill(list, 0, y + 2, w, h - 4, SC.selected, 1)
        fill(list, 0, y + 2, 2, h - 4, SC.accent, 1)
    elseif M.rowHovered(list, item) then
        fill(list, 0, y + 2, w, h - 4, SC.over, St.alpha.over)
    end
    write(list, cut(UIFont.Medium, base.name, w - 20), 12, y + 10, chosen and SC.name or SC.text, UIFont.Medium)
    local line, color = Pl.baseLine(base, M.infos[base.id])
    write(list, cut(UIFont.Small, line, w - 20), 12, y + 10 + m.medium + 2, SC[color] or SC.muted)
    return y + h
end

-- A row of the PARTS list: a heading, a part (its label, its detail at the right, ">"), a "none" line, or a line of the
-- stores' grid. The row under the mouse (and the cell, on a grid line) is what glows on the ground.
function M.drawPartRow(list, y, item, alt)
    local h = item.height or list.itemheight
    local r = item.item
    local m = M.m
    local w = list:getWidth() - M.scrollRoom
    if r == nil then return y + h end
    local over = M.rowHovered(list, item)
    if r.k == "head" then
        if not C15.section(list, M.rowInset, y + h - m.small - 3, w - M.rowInset, r.text) then write(list, r.text, M.rowInset, y + h - m.small - 3, SC.dim) end
    elseif r.k == "none" then
        write(list, cut(UIFont.Small, r.text, w - 16), 12, y + math.floor((h - m.small) / 2), SC[r.color] or SC.dim)
    elseif r.k == "part" then
        if C15.on() then C15.rowSoft(list, 0, y + 1, w, h - 2, M.picked == r.key and 2 or (over and 1 or 0))
        elseif M.picked == r.key then
            fill(list, 0, y + 1, w, h - 2, SC.selected, 1)
            fill(list, 0, y + 1, 3, h - 2, SC.accent, 1)
        elseif over then fill(list, 0, y + 1, w, h - 2, SC.over, St.alpha.over) end
        if over then M.hoverList = r.key end
        local ty = y + math.floor((h - m.small) / 2)
        local arrowW = textW(UIFont.Small, ">")
        local detail = r.detail ~= "" and r.detail or nil
        local detailW = detail and math.min(textW(UIFont.Small, detail), math.floor(w * 0.5)) or 0
        write(list, cut(UIFont.Small, r.label, w - 24 - detailW - arrowW - 16), 12, ty, SC.text)
        if detail then
            local c = SC[r.detailColor] or SC.muted
            local shown = cut(UIFont.Small, detail, detailW)
            list:drawTextRight(shown, w - 10 - arrowW - 8, ty, c[1], c[2], c[3], 1, UIFont.Small)
        end
        list:drawTextRight(">", w - 10, ty, SC.accent[1], SC.accent[2], SC.accent[3], 1, UIFont.Small)
    elseif r.k == "stores" then
        local per = M.lay and M.lay.per or 3
        local boxes = M.cellBoxes(list:getWidth(), per)
        local mx = over and list:getMouseX() or -1
        local ch = h - M.cellGap
        for i, cell in ipairs(r.cells) do
            local b = boxes[i]
            if b == nil then break end
            local hot = mx >= b.x and mx < b.x + b.w
            fill(list, b.x, y, b.w, ch, SC.panel, St.alpha.panel)
            edge(list, b.x, y, b.w, ch, M.picked == cell.key and SC.accent or SC.panelEdge, 1)
            if hot then
                fill(list, b.x, y, b.w, ch, SC.over, St.alpha.over)
                M.hoverList = cell.key
            end
            write(list, cut(UIFont.Small, cell.label, b.w - 16), b.x + 8, y + math.floor((ch - m.small) / 2), cell.none and SC.dim or SC.text)
        end
    end
    return y + h
end

function M.onPartsClick(list, x, y)
    local item = rowAtY(list, y)
    local r = item and item.item
    if r == nil then return end
    if r.k == "part" then return M.openPart(r.part) end
    if r.k == "stores" then
        local boxes = M.cellBoxes(list:getWidth(), M.lay and M.lay.per or 3)
        for i, cell in ipairs(r.cells) do
            local b = boxes[i]
            if b ~= nil and x >= b.x and x < b.x + b.w then return M.openKind(cell.kind) end
        end
    end
end

-- A dashed outline (the plan's grounds).
local function dashed(el, rect, c, a)
    local dash, gap = 4, 3
    local x2, y2 = rect.x + rect.w - 1, rect.y + rect.h - 1
    local x = rect.x
    while x <= x2 do
        local len = math.min(dash, x2 - x + 1)
        fill(el, x, rect.y, len, 1, c, a)
        fill(el, x, y2, len, 1, c, a)
        x = x + dash + gap
    end
    local y = rect.y
    while y <= y2 do
        local len = math.min(dash, y2 - y + 1)
        fill(el, rect.x, y, 1, len, c, a)
        fill(el, x2, y, 1, len, c, a)
        y = y + dash + gap
    end
end

local function thick(el, r, c, a)
    edge(el, r.x, r.y, r.w, r.h, c, a)
    if r.w > 4 and r.h > 4 then edge(el, r.x + 1, r.y + 1, r.w - 2, r.h - 2, c, a) end
end

-- One plan item, in its palette colour; hot: the one under the mouse (or picked), outlined in the name colour.
local function drawItem(el, it, hot, w, h)
    local m = M.m
    local c = SC[it.color] or SC.muted
    if it.r then
        local r = it.r
        if it.kind == "grounds" then
            fill(el, r.x, r.y, r.w, r.h, SC.selected, 0.35)
            dashed(el, r, hot and SC.name or SC.muted, 1)
        else
            fill(el, r.x, r.y, r.w, r.h, it.kind == "main" and SC.selected or c, it.kind == "main" and 0.7 or 0.12)
            thick(el, r, hot and SC.name or c, 1)
            if it.label and r.w >= textW(UIFont.Small, it.label) + 12 and r.h >= m.small + 8 then write(el, it.label, r.x + 6, r.y + 4, c) end
        end
        return
    end
    local s, x, y = it.size, it.cx, it.cy
    if it.kind == "post" then   -- a dot (a rounded square: the UI draws no circles)
        fill(el, x - s, y - s + 1, 2 * s, 2 * s - 2, c, 1)
        fill(el, x - s + 1, y - s, 2 * s - 2, 2 * s, c, 1)
        if hot then edge(el, x - s - 2, y - s - 2, 2 * s + 4, 2 * s + 4, SC.name, 1) end
    elseif it.kind == "store" then
        fill(el, x - s / 2, y - s / 2, s, s, c, 1)
        if hot then edge(el, x - s / 2 - 2, y - s / 2 - 2, s + 4, s + 4, SC.name, 1) end
    else   -- the dump: a cross from small squares along both diagonals
        for i = -s, s do
            fill(el, x + i - 1, y + i - 1, 2, 2, c, 1)
            fill(el, x + i - 1, y - i - 1, 2, 2, c, 1)
        end
        if hot then edge(el, x - s - 3, y - s - 3, 2 * s + 6, 2 * s + 6, SC.name, 1) end
    end
    if it.label then
        local lx, ly = Pl.labelAt(it, textW(UIFont.Small, it.label), m.small, w, h)
        write(el, cut(UIFont.Small, it.label, w - Pl.labelEdge - lx), lx, ly, c)
    end
end

-- What glows on the ground: the part under the mouse in the plan or the list, else the one last clicked.
function M.glowKey() return M.hoverPlan or M.hoverList or M.picked end

-- The plan is drawn every frame but laid out only when something it shows changes: the bases' signature (M.sig, made
-- by M.refresh every 20 frames: parts, labels, the dump's tile, the faction window's report), the chosen base, the
-- floor or the panel's size. Before the first refresh (no signature) it is laid out each time.
function M.planLayout(panel)
    local base = selectedBase()
    if base == nil then M.planCache = nil return nil end
    local w, h, floor = panel:getWidth(), panel:getHeight(), M.floor or 0
    local key = M.sig and (M.sig .. "#" .. tostring(base.id) .. "#" .. tostring(floor) .. "#" .. tostring(w) .. "x" .. tostring(h))
    local c = M.planCache
    if key ~= nil and c ~= nil and c.key == key then return c.lay end
    local lay = Pl.layout(base, { x = 0, y = 0, w = w, h = h }, floor, M.infos[base.id])
    M.planCache = key and { key = key, lay = lay } or nil
    return lay
end

function M.drawPlan(panel)
    local w, h = panel:getWidth(), panel:getHeight()
    fill(panel, 0, 0, w, h, SC.portrait, 1)
    edge(panel, 0, 0, w, h, SC.panelEdge, 1)
    local lay = M.planLayout(panel)
    M.planLay = lay
    M.hoverPlan = nil
    if lay == nil then return end
    local hot
    local _, mouseOver = J.call(panel, "isMouseOver")
    if mouseOver == true then
        hot = Pl.hit(lay, panel:getMouseX(), panel:getMouseY())
        M.hoverPlan = hot and hot.key or nil
    end
    local key = M.glowKey()
    local kind = key and string.match(key, "^kind:(.+)$")
    for _, it in ipairs(lay.items) do
        local hotStore = kind ~= nil and it.kind == "store" and type(it.part.kinds) == "table" and it.part.kinds[kind] == true
        drawItem(panel, it, it.key == key or hotStore, w, h)
    end
end

function M.onPlanClick(x, y)
    local hit = Pl.hit(M.planLay, x, y)
    if hit == nil then return end
    return M.openPart(hit.part)
end

-- The left column's fill, the header, and on the Plan tab the toolbar's label, the headings and the legend (the section's
-- own drawing, before its controls).
function M.drawWindow(window)
    local lay, m = M.lay, M.m
    if lay == nil then return end
    local a15 = C15.on()   -- (A-Life 1.5: no fill of our own under the bases, its section rules over the plan and the parts)
    if not a15 then fill(window, lay.nav.x, lay.nav.y, lay.nav.w, lay.nav.h, SC.panel, St.alpha.panel) end
    fill(window, lay.nav.x + lay.nav.w - 1, lay.nav.y, 1, lay.nav.h, SC.panelEdge, a15 and 0.6 * C15.opacity() or 1)
    local base = selectedBase()
    if base == nil then
        write(window, M.bases(player())[1] and J.t("IGUI_ALJ_BaseManager_PickBase") or J.t("IGUI_ALJ_BaseManager_NoBasesHint"), lay.name.x, lay.name.y + 4, SC.muted)
        return
    end
    write(window, cut(UIFont.Large, base.name, lay.name.w), lay.name.x, lay.name.y, SC.name, UIFont.Large)
    write(window, cut(UIFont.Small, Pl.headLine(base, M.infos[base.id]), lay.line.w), lay.line.x, lay.line.y, SC.muted)
    if M.tab ~= "plan" then return end
    if lay.toolLabel then write(window, J.t("IGUI_ALJ_BaseManager_PlaceIn"), lay.toolLabel.x, lay.toolLabel.y + math.floor((lay.toolLabel.h - m.small) / 2), SC.muted) end
    local floorX = lay.floorBtn and lay.floorBtn.x or (lay.plan.x + lay.plan.w)
    if not (a15 and C15.section(window, lay.planHead.x, lay.planHead.y, floorX - m.gapS - lay.planHead.x, lay.planHead.text)) then
        write(window, lay.planHead.text, lay.planHead.x, lay.planHead.y, SC.muted)
    end
    if not (a15 and C15.section(window, lay.partsHead.x, lay.partsHead.y, lay.parts.w, lay.partsHead.text)) then
        write(window, lay.partsHead.text, lay.partsHead.x, lay.partsHead.y, SC.muted)
    end
    for i, line in ipairs(lay.legend or {}) do write(window, line, lay.plan.x, lay.legendY + (i - 1) * m.line, SC.dim) end
end

local function glow(p)
    local base = selectedBase()
    local targets = Pl.glowTargets(base, M.glowKey())
    if #targets == 0 then return end
    local pulse = 0.35 + 0.25 * math.sin((getTimestampMs and getTimestampMs() or 0) / 250)
    for _, t in ipairs(targets) do
        local z = t.z or math.floor(p:getZ())
        if t.rect then O().highlight(0, t.x1, t.y1, t.x2, t.y2, z, { 1, 1, 1, pulse * 0.6 })
        else O().highlight(0, t.x1, t.y1, t.x2, t.y2, z, { 1, 1, 1, pulse + 0.3 }) end
    end
end

local function button(parent, box, title, fn, tip, primary)
    local b = ISButton:new(box.x, box.y, box.w, box.h, title, M, fn)
    b:initialise()
    St.button(b, primary)
    if tip then J.call(b, "setTooltip", tip) end
    parent:addChild(b)
    return b
end

local function newList(parent, box, rowH, draw)
    local list = ISScrollingListBox:new(box.x, box.y, box.w, box.h)
    list:initialise()
    list:instantiate()
    list.itemheight = rowH
    list.font = UIFont.Small
    St.list(list)
    St.well(list)   -- (A-Life 1.5: the list in its well)
    list.doDrawItem = draw
    parent:addChild(list)
    return list
end

M.toolFns = { land = "addLand", building = "markBuilding", posts = "placePosts", stores = "storesMenu", dump = "placeDump", woodlot = "addWoodlot",
    quarters = "addQuarters" }
M.toolTips = { land = "IGUI_ALJ_BaseManager_AddLandTip", building = "IGUI_ALJ_BaseManager_MarkBuildingTip", posts = "IGUI_ALJ_BaseManager_PostsTip",
    stores = "IGUI_ALJ_BaseManager_StoresTip", dump = "IGUI_ALJ_BaseManager_DumpTip", woodlot = "IGUI_ALJ_BaseManager_WoodlotTip",
    quarters = "IGUI_ALJ_BaseManager_QuartersAreaTip" }

-- ---------------------------------------------------------------- the section's controls
local function show(el, on) if el ~= nil then J.call(el, "setVisible", on == true) end end

-- What the Overview tab shows and where, for My people (the event "basesView": { baseId, tab, box }, the box in the
-- section's coordinates); sent when any of it changes (force: anyway, as after the section is built).
function M.sendView(force)
    local lay = M.lay
    if lay == nil or M.panel == nil then return nil end
    local b = lay.overview
    local view = { baseId = M.baseId, tab = M.tab, box = { x = b.x, y = b.y, w = b.w, h = b.h } }
    local sig = tostring(view.baseId) .. "|" .. tostring(view.tab) .. "|" .. b.x .. "," .. b.y .. "," .. b.w .. "," .. b.h
    if sig == M.viewSig and not force then return nil end
    M.viewSig = sig
    J.emit("basesView", view)
    return view
end

-- Show one tab ("plan" or "overview"); false for another id. The Plan's toolbar, floor switch, plan and parts show only
-- on Plan; My people shows its counts on Overview.
function M.showTab(id)
    if id ~= "plan" and id ~= "overview" then return false end
    M.tab = id
    for tid, b in pairs(M.tabBtns or {}) do if not C15.tab(b, tid == id) then St.button(b, tid == id) end end
    M.paint()
    M.sendView()
    return true
end

-- Once a frame while the section shows: its own drawing, a menu raised again, the lists refreshed every 20 frames, the
-- ground tint and the glow of the part under the mouse (not while a tool is out: it draws its own).
function M.frameTick(panel)
    pcall(M.drawWindow, panel)
    M.frame = M.frame + 1
    pcall(M.raiseTick)
    if M.frame % 20 == 0 then pcall(M.refresh) end
    local p = player()
    if p and J.BaseSelectTool.instance == nil then
        pcall(O().draw, 0, p)
        pcall(glow, p)
    end
end

-- Build the section in My people's panel (the event "basesSection": ask = { panel, w, h, fresh }); ask.mounted says it
-- did (bases unused: it doesn't, and My people shows its counts alone). fresh: My people has just opened, so it starts on
-- the Plan tab, on the floor you stand on, nothing marked; else My people was laid out again for a new size and the base,
-- the tab, the floor and what's marked stay.
function M.mount(ask)
    if type(ask) ~= "table" or ask.panel == nil or not B().inUse() then return nil end
    local panel = ask.panel
    local m = L.metrics()
    local lay = L.layout(m, ask.w, ask.h)
    M.m, M.lay, M.panel = m, lay, panel
    if ask.fresh then M.floor, M.picked, M.tab = nil, nil, "plan" end
    M.hoverPlan, M.hoverList, M.menuRaise, M.viewSig, M.planCache = nil, nil, nil, nil, nil
    local basePrerender = panel.prerender
    panel.prerender = function(self)
        if type(basePrerender) == "function" then basePrerender(self) end
        M.frameTick(self)
    end

    -- left: the bases, Show bases on the ground, + New base
    M.baseList = newList(panel, lay.list, m.baseRow, M.drawBaseRow)
    M.baseList:setOnMouseDownFunction(M, M.onPickBase)
    M.showTick = St.tickBox(lay.tick.x, lay.tick.y, lay.tick.w, lay.tick.h, lay.tick.box, lay.tick.label, M, M.onShowTick)
    J.call(M.showTick, "setTooltip", J.t("IGUI_ALJ_BaseManager_OverlayTip"))
    panel:addChild(M.showTick)
    M.newBaseBtn = button(panel, lay.newBase, J.t("IGUI_ALJ_BaseManager_NewBase"), M.newBaseMenu, J.t("IGUI_ALJ_BaseManager_NewBaseTip"))

    -- right: the tabs, Base..., the toolbar, the floor switch, the plan and the parts
    M.tabBtns = {}
    for _, t in ipairs(L.tabItems()) do
        M.tabBtns[t.id] = button(panel, lay.tabs[t.id], t.text, function() return M.showTab(t.id) end, nil, t.id == M.tab)
        C15.tab(M.tabBtns[t.id], t.id == M.tab)   -- (A-Life 1.5: its tabs)
    end
    M.baseBtn = button(panel, lay.baseBtn, J.t("IGUI_ALJ_BaseManager_BaseMenu"), M.baseMenu)
    M.toolBtns = {}
    for _, it in ipairs(L.toolbarItems()) do
        M.toolBtns[it.id] = button(panel, lay.tools[it.id], it.text, function() return M[M.toolFns[it.id]]() end, J.t(M.toolTips[it.id]))
    end
    M.floorBtn = button(panel, lay.floorBtn, "", M.nextFloor)

    local plan = ISPanel:new(lay.plan.x, lay.plan.y, lay.plan.w, lay.plan.h)
    plan:initialise()
    plan.prerender = function(self) pcall(M.drawPlan, self) end
    plan.onMouseDown = function() return true end
    plan.onMouseUp = function(self, x, y) pcall(M.onPlanClick, x, y) return true end   -- (on release: a menu opened on the press took the release as a pick)
    panel:addChild(plan)
    M.planPanel = plan

    M.partList = newList(panel, lay.parts, m.partRow, M.drawPartRow)
    local listPrerender = M.partList.prerender
    M.partList.prerender = function(self)
        M.hoverList = nil
        if listPrerender then listPrerender(self) end
    end
    M.partList.onMouseDown = function() return true end
    M.partList.onMouseUp = function(self, x, y) pcall(M.onPartsClick, self, x, y) return true end

    ask.mounted = true
    M.sig = nil
    M.refresh()
    M.sendView(true)
    return true
end

function M.onShowTick(_, _, ticked)
    if (ticked == true) ~= (O().on == true) then O().toggle() end
end

function M.onPickBase()
    local row = M.baseList.items[M.baseList.selected]
    local base = row and row.item
    if base and base.id ~= M.baseId then
        M.baseId, M.picked, M.floor = base.id, nil, nil
        M.sig = nil
        M.refresh()
    end
end

-- Show a base (and a tab) from elsewhere in My people (the event "basesShow": { baseId, tab }), as Home's "Open stores".
function M.showBase(ask)
    if type(ask) ~= "table" or M.panel == nil then return false end
    if ask.baseId ~= nil and ask.baseId ~= M.baseId and B().base(ask.baseId) ~= nil then
        M.baseId, M.picked, M.floor = ask.baseId, nil, nil
        M.sig = nil
        M.refresh()
    end
    if ask.tab ~= nil then M.showTab(ask.tab) end
    ask.shown = true
    return true
end

function M.nextFloor()
    local base = selectedBase()
    if base == nil then return end
    M.floor = Pl.nextFloor(base, M.floor or 0)
    M.paint()
end

-- The PARTS list's rows with their heights.
function M.partItems(base, info)
    local m, out = M.m or L.metrics(), {}
    for _, r in ipairs(Pl.partRows(base, info, M.lay and M.lay.per or 3)) do
        local h = m.partRow
        if r.k == "head" then h = m.headRow elseif r.k == "stores" then h = m.cellH + M.cellGap end
        out[#out + 1] = { row = r, h = h }
    end
    return out
end

-- Rebuild the lists when the bases changed, keeping what's chosen.
function M.refresh()
    if M.panel == nil then return end
    local bases = M.bases(player())
    M.infos = {}
    for _, base in ipairs(bases) do M.infos[base.id] = M.info(base) end
    -- (the stores grid's cells a row change with the width, so a resize builds the rows again)
    local sig = M.signature(bases, M.infos) .. "#" .. tostring(M.baseId) .. "#" .. tostring(M.lay and M.lay.per)
    if sig == M.sig then return M.paint() end
    M.sig = sig
    M.baseList:clear()
    local chosen
    for i, base in ipairs(bases) do
        M.baseList:addItem(base.name, base)
        if base.id == M.baseId then chosen = i end
    end
    if #bases == 0 then M.baseList:addItem(J.t("IGUI_ALJ_BaseManager_NoBases"), nil) end
    if chosen == nil and bases[1] then chosen, M.baseId, M.picked, M.floor = 1, bases[1].id, nil, nil end
    if chosen == nil then M.baseId = nil end
    M.baseList.selected = chosen or 1
    M.partList:clear()
    local base = selectedBase()
    if base then
        for _, it in ipairs(M.partItems(base, M.infos[base.id])) do
            local item = M.partList:addItem(it.row.text or it.row.label or it.row.k, it.row)
            if type(item) == "table" then item.height = it.h end
        end
        local p = player()
        local floors = Pl.floors(base)
        local known = false
        for _, f in ipairs(floors) do if f == M.floor then known = true end end
        if not known then M.floor = Pl.startFloor(base, p and p:getZ() or 0) end
    end
    M.paint()
    M.sendView()
end

-- Enable the buttons that make sense now; the Plan's controls only on its tab, the floor switch only for a base with
-- parts on several floors.
function M.paint()
    if M.panel == nil then return end
    local base = selectedBase()
    local plan = M.tab == "plan"
    if M.showTick and type(M.showTick.selected) == "table" then M.showTick.selected[1] = O().on == true end
    J.call(M.baseBtn, "setEnable", base ~= nil)
    for _, b in pairs(M.toolBtns or {}) do
        J.call(b, "setEnable", base ~= nil)
        show(b, plan)
    end
    show(M.planPanel, plan)
    show(M.partList, plan)
    local floors = base and Pl.floors(base) or {}
    show(M.floorBtn, plan and #floors > 1)
    J.call(M.floorBtn, "setTitle", Pl.floorTitle(M.floor or 0))
end

-- Would the section fit w x h? For My people's fit and minimum size (the event "basesFit": ask = { w, h } gets fit,
-- problems and overview, the Overview's box) and the self-test. Nothing when bases are unused (no section is built).
function M.fit(w, h) return L.fit(w, h) end

function M.fitAsked(ask)
    if type(ask) ~= "table" or not B().inUse() then return end
    local f = L.fit(ask.w, ask.h)
    ask.fit, ask.problems, ask.overview = f, f.problems, f.lay.overview
end

J.on("basesSection", M.mount)
J.on("basesShow", M.showBase)
J.on("basesFit", M.fitAsked)
J.on("newBase", M.newBaseAsked)

return M
