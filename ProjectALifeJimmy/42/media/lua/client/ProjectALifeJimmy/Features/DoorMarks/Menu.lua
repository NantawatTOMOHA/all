-- Door and window markers: right-click a door or window > [A-Life Jimmy] > "Door: not marked" > No trespassing /
-- Private / Remove (the server checks and stores it: shared/.../DoorMarks/Marks.lua). A whole double or garage door is
-- marked at once; a marker whose door is gone shows as "Doorway" (remove it there). An outside door or window always
-- protects its room side; for a door inside a building or a gate outdoors you pick the side (the far side / this side),
-- and the label says which. "Show markers" tints each marker's protected tile (amber: no trespassing, red: private), so
-- does the Bases overlay, and so does marking something, for a few seconds.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Features/DoorMarks/Marks"
local J = ProjectALifeJimmy
local DM = J.DoorMarks

local M = J.DoorMarksMenu or { show = false }
J.DoorMarksMenu = M
M.maxCandidates = 4
M.showRadius = 60
M.flashMs = 10000         -- after marking, the markers show this long (which tile it protects)
M.flashUntil = M.flashUntil or 0
M.colors = { keepout = { 1.0, 0.7, 0.1, 0.55 }, private = { 0.95, 0.15, 0.3, 0.55 } }
M.sideKeys = { near = "ContextMenu_ALJ_Doors_ThisSide", far = "ContextMenu_ALJ_Doors_FarSide" }
M.chooseKeys = { far = "ContextMenu_ALJ_Doors_SideFar", near = "ContextMenu_ALJ_Doors_SideNear" }

-- A Java list or a Lua array as a Lua array.
local function list(l)
    if type(l) == "table" and l.size == nil then return l end
    local out = {}
    local ok, n = J.call(l, "size")
    for i = 0, (ok and tonumber(n) or 0) - 1 do
        local _, o = J.call(l, "get", i)
        if o ~= nil then out[#out + 1] = o end
    end
    return out
end

-- "door", "window" or nil.
function M.whatOf(o)
    if o == nil then return nil end
    if J.isa(o, "IsoDoor") then return "door" end
    if J.isa(o, "IsoWindow") or J.isa(o, "IsoWindowFrame") then return "window" end
    if J.isa(o, "IsoThumpable") then
        local _, door = J.call(o, "isDoor")
        if door == true then return "door" end
        local _, window = J.call(o, "isWindow")
        if window == true then return "window" end
    end
    return nil
end

local function squareXYZ(sq)
    local x, y, z = DM.xyz(sq)
    return x, y, z
end

-- What the right-click is about: up to maxCandidates { what, object, keys = { key... } }, each key once. Doors and
-- windows among the clicked objects, then those on the clicked square's four edges (its own specials, and its east and
-- south neighbours' on the shared edge: 42.21 has no getDoor(north) / getWindow(north)), then markers on those edges
-- with nothing left on them (a door broken down): "doorway". A door's keys are its whole doorway (DM.openingKeys: the
-- four edges of a double door, open or shut).
function M.candidates(worldObjects, square)
    local out, taken, onEdge = {}, {}, {}
    local function add(o)
        local what = M.whatOf(o)
        if what == nil then return end
        local keys = {}
        for _, key in ipairs(DM.openingKeys(o)) do
            if not taken[key] then keys[#keys + 1] = key end
        end
        for _, key in ipairs(keys) do onEdge[key] = true end
        if #keys == 0 or #out >= M.maxCandidates then return end
        for _, key in ipairs(keys) do taken[key] = true end
        out[#out + 1] = { what = what, object = o, keys = keys }
    end
    for _, o in ipairs(type(worldObjects) == "table" and worldObjects or {}) do add(o) end
    local x, y, z = squareXYZ(square)
    if x == nil then return out end
    local okCell, cell = pcall(getCell)
    -- the clicked square (its north and west edges), then only the shared edge of each neighbour
    for _, d in ipairs({ { 0, 0 }, { 1, 0, "W" }, { 0, 1, "N" } }) do
        local sq = d[3] == nil and square or nil
        if sq == nil then local _, s = J.call(okCell and cell or nil, "getGridSquare", x + d[1], y + d[2], z) sq = s end
        local _, specials = J.call(sq, "getSpecialObjects")
        local shared = d[3] and DM.key(x + d[1], y + d[2], z, d[3]) or nil
        for _, o in ipairs(list(specials)) do
            if shared == nil or DM.keyOfObject(o) == shared then add(o) end
        end
    end
    local marks = DM.marks()
    for _, key in ipairs({ DM.key(x, y, z, "N"), DM.key(x, y, z, "W"), DM.key(x, y + 1, z, "N"), DM.key(x + 1, y, z, "W") }) do
        local m = marks[key]
        if type(m) == "table" and not onEdge[key] and not taken[key] and m.group ~= nil then
            -- the middle of an open double door: its leaves stand elsewhere, find the door by another edge of the group
            for k, other in pairs(marks) do
                if k ~= key and type(other) == "table" and other.group == m.group then
                    local o = DM.openingOn(k)
                    if o ~= nil then add(o) break end
                end
            end
        end
        if type(m) == "table" and not onEdge[key] and not taken[key] and #out < M.maxCandidates then
            taken[key] = true
            out[#out + 1] = { what = "doorway", keys = { key } }
        end
    end
    return out
end

-- The marker a candidate has (its first marked leaf's) and that leaf's key, or nil.
function M.markOf(c)
    for _, key in ipairs(c.keys) do
        local m = DM.markAt(key)
        if m then return m, key end
    end
    return nil
end

-- Which side a marker protects as seen from (px, py): "near" (the player's side) or "far"; nil for an outside door or
-- window (always its room side) or no marker.
function M.sideOf(key, mark, px, py)
    if mark == nil or key == nil or DM.fixedSide(key) ~= nil then return nil end
    local nx, ny = DM.sides(key, px, py)
    if nx == nil then return nil end
    return (mark.ix == nx and mark.iy == ny) and "near" or "far"
end

-- The edges to send: each leaf with its protected tile (the room side of an outside door or window, else which side
-- - "far" or "near" - of (px, py), where the player stood when the menu opened).
function M.edges(c, px, py, which)
    local out = {}
    for _, key in ipairs(c.keys) do
        local x, y, z, side = DM.parse(key)
        local ix, iy = DM.protectedSide(key, px, py, nil, which)
        out[#out + 1] = { x = x, y = y, z = z, side = side, ix = ix, iy = iy, key = key }
    end
    return out
end

local function send(player, args)
    for _, e in ipairs(args.edges) do e.key = nil end   -- (the server builds its own keys)
    if args.op == "set" then M.flashUntil = J.nowMs() + M.flashMs end   -- show which tile it protects
    J.Menu.run(player, "doorMark", args)
end

function M.label(c, mark, who, side)
    local what = J.t(DM.whatKeys[c.what] or DM.whatKeys.door)
    local kind = J.t(DM.kindKeys[mark and mark.kind or "none"] or DM.kindKeys.none)
    if mark and side and M.sideKeys[side] then kind = J.t("ContextMenu_ALJ_Doors_KindOnSide", kind, J.t(M.sideKeys[side])) end
    if mark and J.isMultiplayer() and mark.owner ~= nil and mark.owner ~= who.key then
        return J.t("ContextMenu_ALJ_Doors_LabelBy", what, kind, tostring(mark.owner))
    end
    return J.t("ContextMenu_ALJ_Doors_Label", what, kind)
end

-- One submenu per candidate on the [A-Life Jimmy] menu, and the Show markers toggle. Returns the candidates.
function M.fill(ctx)
    if not DM.enabled() then return {} end
    local player = ctx.player
    local found = M.candidates(ctx.worldObjects, ctx.square)
    if #found == 0 then return found end
    local who = DM.who(player)
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    for _, c in ipairs(found) do
        local mark, markKey = M.markOf(c)
        local choose = c.what ~= "doorway" and DM.fixedSide(c.keys[1]) == nil   -- an inside door or a gate: pick the side
        local current = M.sideOf(markKey, mark, px, py)
        local option = ctx.menu:addOption(M.label(c, mark, who, current))
        local sub = ISContextMenu:getNew(ctx.menu)
        ctx.menu:addSubMenu(option, sub)
        if c.what ~= "doorway" then
            local setOk = DM.mayEdit(who, player, c.keys, "set")
            for _, k in ipairs({ { "keepout", "ContextMenu_ALJ_Doors_SetKeepOut" }, { "private", "ContextMenu_ALJ_Doors_SetPrivate" } }) do
                if choose then
                    -- (the kind you have is greyed only on the side it's on: the other side flips it)
                    local o = sub:addOption(J.t(k[2]))
                    local sides = ISContextMenu:getNew(sub)
                    sub:addSubMenu(o, sides)
                    for _, which in ipairs({ "far", "near" }) do
                        local so = sides:addOption(J.t(M.chooseKeys[which]), player, function(p)
                            send(p, { op = "set", kind = k[1], what = c.what, edges = M.edges(c, px, py, which) })
                        end)
                        if (mark and mark.kind == k[1] and current == which) or not setOk then so.notAvailable = true end
                    end
                    if not setOk then o.notAvailable = true end
                else
                    local o = sub:addOption(J.t(k[2]), player, function(p)
                        send(p, { op = "set", kind = k[1], what = c.what, edges = M.edges(c, px, py) })
                    end)
                    if (mark and mark.kind == k[1]) or not setOk then o.notAvailable = true end
                end
            end
        end
        if mark then
            local o = sub:addOption(J.t("ContextMenu_ALJ_Doors_Remove"), player, function(p)
                local edges = {}
                for _, key in ipairs(c.keys) do
                    local x, y, z, side = DM.parse(key)
                    edges[#edges + 1] = { x = x, y = y, z = z, side = side }
                end
                send(p, { op = "remove", what = c.what, edges = edges })
            end)
            if not DM.mayEdit(who, player, c.keys, "remove") then o.notAvailable = true end
        end
    end
    ctx.menu:addOption(J.t(M.show and "ContextMenu_ALJ_Doors_Hide" or "ContextMenu_ALJ_Doors_Show"), nil, function() M.show = not M.show end)
    return found
end

-- ---------------------------------------------------------------- the overlay
-- Each marker within radius on the player's floor: its protected tile, in its kind's colour.
function M.draw(playerNum, player, radius)
    if not DM.enabled() or type(addAreaHighlightForPlayer) ~= "function" then return 0 end
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    local _, pz = J.call(player, "getZ")
    if tonumber(px) == nil or tonumber(py) == nil then return 0 end
    local floor, r, n = J.floorOf(pz), tonumber(radius) or M.showRadius, 0
    for key, m in pairs(DM.marks()) do
        local _, _, z = DM.parse(key)
        local c = type(m) == "table" and M.colors[m.kind] or nil
        if c and z == floor and tonumber(m.ix) and math.abs(m.ix - px) <= r and math.abs(m.iy - py) <= r then
            -- (through the Bases overlay's highlight when it's loaded: once per tile in a UI render, whoever asks)
            local O = J.BaseOverlay
            if O and O.highlight then O.highlight(playerNum, m.ix, m.iy, m.ix, m.iy, z, c)
            else addAreaHighlightForPlayer(playerNum, m.ix, m.iy, m.ix + 1, m.iy + 1, z, c[1], c[2], c[3], c[4]) end
            n = n + 1
        end
    end
    return n
end

-- M.tick counts UI renders (the game keeps a ground highlight until the next UI render: see BaseAreas/SelectTool.lua),
-- so the markers are asked for once per UI render, by the Bases overlay or else by M.onFrame.
M.tick, M.drawnTick = 0, -1
J.on("baseOverlayDraw", function(playerNum, player, radius)
    M.drawnTick = M.tick
    M.draw(playerNum, player, radius)
end)

-- A UI render starts (OnPreUIDraw).
function M.onFrameStart() M.tick = M.tick + 1 end

-- A UI render ends (OnPostUIDraw): Show markers (or just marked something) draws them itself (bases may be switched
-- off, so the Bases overlay may never run); not when the Bases overlay already drew them in this render.
function M.onFrame()
    if (M.show or M.flashUntil > J.nowMs()) and M.drawnTick ~= M.tick and type(getSpecificPlayer) == "function" then
        local player = getSpecificPlayer(0)
        if player ~= nil then pcall(M.draw, 0, player, M.showRadius) end
    end
end

if Events ~= nil then
    if Events.OnPreUIDraw and Events.OnPostUIDraw then
        Events.OnPreUIDraw.Add(function() M.onFrameStart() end)
        Events.OnPostUIDraw.Add(function() M.onFrame() end)
    end
    -- Fallback request for the markers on join.
    if Events.OnGameStart then
        Events.OnGameStart.Add(function()
            if J.isMultiplayerClient() and ModData ~= nil then ModData.request(DM.KEY) end
        end)
    end
end

J.Menu.provide(31, function(ctx)
    if ctx.menu then M.fill(ctx) end
end)

return M
