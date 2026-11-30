-- The Bases section's data (My people > Bases, docs/base-manager.md): a base's parts, the PLAN (a top-down drawing of its
-- stored rectangles and tiles, scaled to a box, one floor at a time) and the PARTS list's rows, the left list's line and the
-- header line.
-- Nothing here draws or touches a control, so the offline tests read it all. Manager.lua draws from it.
--   info   what the faction window's last report knows about the base (the "baseInfo" event, filled by the Residents
--          feature when it has a report): { people, posts = { ["x,y,z"] = { name } or false }, rooms = { [areaId] = beds } };
--          nil fields when it doesn't know (a post missing from posts: placed after the report).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/StoreKinds"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/BaseAreas/SelectTool"
local J = ProjectALifeJimmy

local Pl = {}
J.BaseManagerPlan = Pl

Pl.planPad = 10        -- px inside the plan's box around the drawing
Pl.dotMin, Pl.dotMax = 4, 7       -- a guard post's dot radius: half a tile, within these
Pl.boxMin, Pl.boxMax = 6, 12      -- a store's square: a tile, within these
Pl.cross = 5           -- half the body dump's cross
Pl.hitSlack = 3        -- px around a dot or square that still hovers it

local function B() return J.BaseAreas end
local function K() return J.StoreKinds end
local function floor0(z) return math.floor(tonumber(z) or 0) end

local roleText = { grounds = "IGUI_ALJ_BaseManager_RoleGrounds", main = "IGUI_ALJ_BaseManager_RoleMain", quarters = "IGUI_ALJ_BaseManager_RoleQuarters" }

-- After a part's label: ", floor 2" upstairs, ", basement" (", basement 2" further down) below, nothing on the ground.
local function floorText(z)
    z = floor0(z)
    if z > 0 then return J.t("IGUI_ALJ_Select_Floor", z + 1) end
    if z == -1 then return J.t("IGUI_ALJ_BaseManager_InBasement") end
    if z < -1 then return J.t("IGUI_ALJ_BaseManager_InBasementN", -z) end
    return ""
end
Pl.floorText = floorText

-- The floor switch's title: "Floor 1" for the ground, "Basement" (or "Basement 2") below it.
function Pl.floorTitle(z)
    z = floor0(z)
    if z == -1 then return J.t("IGUI_ALJ_BaseManager_Basement") end
    if z < -1 then return J.t("IGUI_ALJ_BaseManager_BasementN", -z) end
    return J.t("IGUI_ALJ_BaseManager_FloorBtn", z + 1)
end

-- A post's tile as the report keys it ("x,y,z").
function Pl.tileKey(part)
    return math.floor(part.x) .. "," .. math.floor(part.y) .. "," .. floor0(part.z)
end

-- Rows for a base's parts: { key, kind (area / post / dump / store), label, color (the ground tint), x, y, z | rect,
-- area, index, kinds }.
function Pl.parts(base)
    local out, colors = {}, J.BaseOverlay.colors
    for _, area in ipairs(B().areasOf(base.id)) do
        out[#out + 1] = { key = "area:" .. area.id, kind = "area", area = area, color = colors[area.role] or colors.grounds,
            label = area.roomId and J.t("IGUI_ALJ_BaseManager_RoomLabel", B().quartersName(area))
                or J.t("IGUI_ALJ_BaseManager_AreaLabel", area.drawn == true and B().quartersName(area) or (roleText[area.role] and J.t(roleText[area.role]) or area.role),
                    area.x2 - area.x1 + 1, area.y2 - area.y1 + 1),
            rect = area, z = area.roomId and floor0(area.z) or nil }
    end
    for _, zone in ipairs(B().zonesOf(base)) do   -- (work zones: a woodlot, on every floor as the grounds)
        out[#out + 1] = { key = "zone:" .. tostring(zone.id), kind = "zone", zone = zone, rect = zone, color = colors[zone.kind] or colors.grounds,
            label = J.t("IGUI_ALJ_BaseManager_WoodlotLabel", zone.x2 - zone.x1 + 1, zone.y2 - zone.y1 + 1) }
    end
    for i, post in ipairs(base.posts or {}) do
        out[#out + 1] = { key = string.format("post:%d,%d,%d", post.x, post.y, post.z or 0), kind = "post", index = i,
            label = B().postLabel(post, i), color = colors.post, x = post.x, y = post.y, z = post.z or 0 }
    end
    if type(base.dump) == "table" then
        local d = base.dump
        out[#out + 1] = { key = "dump", kind = "dump", label = J.t("IGUI_ALJ_BaseManager_Dump") .. floorText(d.z), color = colors.dump, x = d.x, y = d.y, z = d.z or 0 }
    end
    -- One row per store container: "Store: Weapons, Ammo, floor 2", in its first kind's colour.
    for _, st in ipairs(B().storesOf(base)) do
        local names, first = {}, nil
        for _, k in ipairs(K().order) do
            if st.kinds[k] then names[#names + 1] = J.t(K().nameKeys[k]) first = first or k end
        end
        out[#out + 1] = { key = string.format("store:%d,%d,%d", st.x, st.y, st.z or 0), kind = "store", kinds = st.kinds,
            label = J.t("IGUI_ALJ_BaseManager_StoreRow", table.concat(names, ", ")) .. floorText(st.z), color = colors[first] or colors.weapons,
            x = st.x, y = st.y, z = st.z or 0 }
    end
    return out
end

-- ---------------------------------------------------------------- floors
-- The floors the base has parts on, lowest first: the ground floor, and every floor a room, post, store or the dump is on.
-- (Grounds and whole buildings show on every floor.)
function Pl.floors(base)
    local out = { 0 }
    for _, part in ipairs(Pl.parts(base)) do
        if part.z ~= nil then
            -- (an insertion, lowest first: a handful of floors, and no table.sort to keep in mind)
            local z, at = floor0(part.z), nil
            for i, f in ipairs(out) do
                if f == z then at = 0 break end
                if at == nil and f > z then at = i end
            end
            if at == nil then out[#out + 1] = z elseif at > 0 then table.insert(out, at, z) end
        end
    end
    return out
end

-- The floor to show first: the one the player stands on when the base has parts there, else the ground floor.
function Pl.startFloor(base, z)
    z = floor0(z)
    for _, f in ipairs(Pl.floors(base)) do if f == z then return z end end
    return 0
end

-- The floor after this one (back to the lowest after the top).
function Pl.nextFloor(base, z)
    local floors = Pl.floors(base)
    for i, f in ipairs(floors) do
        if f == floor0(z) then return floors[i + 1] or floors[1] end
    end
    return floors[1]
end

-- Is the part on that floor? Grounds and whole buildings: every floor; rooms, posts, stores, the dump: their own.
function Pl.onFloor(part, z)
    if part.z == nil then return true end
    return floor0(part.z) == floor0(z)
end

-- ---------------------------------------------------------------- the plan
-- The plan's items for a base: { key, kind (grounds / main / quarters / post / store / dump), part, rect | x, y, z,
-- label (on the plan; nil for grounds and stores), color (a palette name) }, grounds first so smaller parts draw on top.
function Pl.items(base, info)
    local out, later = {}, {}
    info = type(info) == "table" and info or {}
    local rooms = type(info.rooms) == "table" and info.rooms or {}
    for _, part in ipairs(Pl.parts(base)) do
        local item = { key = part.key, part = part, z = part.z }
        if part.kind == "area" then
            local a = part.area
            item.kind, item.rect = a.role, a
            if a.role == "main" then item.label, item.color = J.t("IGUI_ALJ_BaseManager_PlanMain"), "accent"
            elseif a.role == "quarters" then
                local beds = rooms[a.id]
                local name = (a.roomId or a.drawn == true) and B().quartersName(a) or J.t("IGUI_ALJ_BaseManager_PlanQuarters")
                item.label = beds and J.t("IGUI_ALJ_BaseManager_PlanQuartersBeds", name, beds) or name
                item.color = "info"
            else item.color = "muted" end
            if a.role == "grounds" then out[#out + 1] = item else later[#later + 1] = item end
        elseif part.kind == "zone" then
            item.kind, item.rect, item.label, item.color = "zone", part.zone, J.t("IGUI_ALJ_BaseManager_PlanWoodlot"), "good"
            out[#out + 1] = item   -- (under the buildings and the dots, as the grounds)
        else
            item.kind, item.x, item.y = part.kind, part.x, part.y
            if part.kind == "post" then
                local post = base.posts[part.index] or {}
                item.label = type(post.name) == "string" and post.name ~= "" and post.name or J.t("IGUI_ALJ_BaseManager_PlanPost", part.index)
                item.color = "good"
            elseif part.kind == "dump" then item.label, item.color = J.t("IGUI_ALJ_BaseManager_PlanDump"), "bad"
            else item.color = "warn" end
            later[#later + 1] = item
        end
    end
    for _, item in ipairs(later) do out[#out + 1] = item end
    return out
end

-- The tiles every item covers, on every floor (so switching floors keeps the scale): minX, minY, maxX, maxY, or nil.
local function bounds(items)
    local x1, y1, x2, y2
    local function take(ax, ay, bx, by)
        x1 = x1 and math.min(x1, ax) or ax
        y1 = y1 and math.min(y1, ay) or ay
        x2 = x2 and math.max(x2, bx) or bx
        y2 = y2 and math.max(y2, by) or by
    end
    for _, it in ipairs(items) do
        if it.rect then take(it.rect.x1, it.rect.y1, it.rect.x2, it.rect.y2)
        elseif it.x then take(it.x, it.y, it.x, it.y) end
    end
    return x1, y1, x2, y2
end

-- A tile corner on the plan (px, py inside the box).
function Pl.toPlan(lay, x, y)
    return lay.ox + (x - lay.minX) * lay.s, lay.oy + (y - lay.minY) * lay.s
end

-- The plan in a box { x, y, w, h } for one floor: { s (px a tile), ox, oy, minX, minY, floor, items = the floor's
-- items, each with r = { x, y, w, h } (rects) or cx, cy and size (posts: the dot's radius; stores: the square's side;
-- the dump: half its cross) }. North up, east right; the drawing centred in the box.
function Pl.layout(base, box, floor, info)
    local all = Pl.items(base, info)
    local lay = { box = box, floor = floor0(floor), items = {}, s = 1, ox = box.x, oy = box.y, minX = 0, minY = 0 }
    local x1, y1, x2, y2 = bounds(all)
    if x1 == nil then return lay end
    local spanX, spanY = x2 - x1 + 1, y2 - y1 + 1
    local pad = Pl.planPad
    local s = math.min((box.w - 2 * pad) / spanX, (box.h - 2 * pad) / spanY)
    if s <= 0 then s = 0.01 end
    lay.s, lay.minX, lay.minY = s, x1, y1
    lay.ox = box.x + (box.w - spanX * s) / 2
    lay.oy = box.y + (box.h - spanY * s) / 2
    for _, it in ipairs(all) do
        if Pl.onFloor(it, lay.floor) then
            local d = { key = it.key, kind = it.kind, part = it.part, label = it.label, color = it.color }
            if it.rect then
                local px, py = Pl.toPlan(lay, it.rect.x1, it.rect.y1)
                d.r = { x = px, y = py, w = math.max(2, (it.rect.x2 - it.rect.x1 + 1) * s), h = math.max(2, (it.rect.y2 - it.rect.y1 + 1) * s) }
            else
                local px, py = Pl.toPlan(lay, it.x + 0.5, it.y + 0.5)
                d.cx, d.cy = px, py
                if it.kind == "post" then d.size = math.max(Pl.dotMin, math.min(Pl.dotMax, s / 2))
                elseif it.kind == "store" then d.size = math.max(Pl.boxMin, math.min(Pl.boxMax, s))
                else d.size = Pl.cross end
            end
            lay.items[#lay.items + 1] = d
        end
    end
    return lay
end

-- Where a dot's, square's or cross's label goes (top left), tw x th px, in a plan of w x h: right of it, or left of it
-- when it would run past the plan's right edge; never above or below the plan, never left of it (a label wider than
-- the room on both sides starts at the edge and is cut by the caller).
Pl.labelGap, Pl.labelEdge = 5, 2
function Pl.labelAt(it, tw, th, w, h)
    local s, gap, edge = it.size or 0, Pl.labelGap, Pl.labelEdge
    local x = it.cx + s + gap
    if x + tw > w - edge then x = it.cx - s - gap - tw end
    x = math.max(edge, x)
    local y = math.max(edge, math.min(h - th - edge, it.cy - math.floor(th / 2)))
    return x, y
end

-- The item under a point of the plan (box coordinates), or nil: dots, squares and the cross first, then the smallest
-- rectangle that holds it (a room before its building, a building before the grounds).
function Pl.hit(lay, px, py)
    if type(lay) ~= "table" then return nil end
    local slack = Pl.hitSlack
    for _, it in ipairs(lay.items) do
        if it.cx then
            local half = it.kind == "store" and it.size / 2 or it.size
            if math.abs(px - it.cx) <= half + slack and math.abs(py - it.cy) <= half + slack then return it end
        end
    end
    local best, bestArea
    for _, it in ipairs(lay.items) do
        local r = it.r
        if r and px >= r.x and px <= r.x + r.w and py >= r.y and py <= r.y + r.h then
            local area = r.w * r.h
            if best == nil or area < bestArea then best, bestArea = it, area end
        end
    end
    return best
end

-- ---------------------------------------------------------------- the parts list
-- What the PARTS list shows: { k = "head", text } headings, { k = "part", key, part, label, detail, detailColor } rows,
-- { k = "none", text, color } for an empty heading, { k = "stores", cells = { { kind, label, n, limit, none } } } for a
-- line of the stores' grid (per cells a line). detailColor and color are palette names.
function Pl.partRows(base, info, per)
    info = type(info) == "table" and info or {}
    per = math.max(1, math.floor(tonumber(per) or 3))
    local rows = {}
    local parts = Pl.parts(base)
    local function row(r) rows[#rows + 1] = r end
    local function size(a) return J.t("IGUI_ALJ_BaseManager_Size", a.x2 - a.x1 + 1, a.y2 - a.y1 + 1) end
    -- Buildings: Main first, then quarters (in two passes: the game's sort doesn't keep order)
    row({ k = "head", text = J.t("IGUI_ALJ_BaseManager_HeadBuildings") })
    local n = 0
    local rooms = type(info.rooms) == "table" and info.rooms or {}
    for _, role in ipairs({ "main", "quarters" }) do
        for _, part in ipairs(parts) do
            local a = part.area
            if part.kind == "area" and a.role == role then
                n = n + 1
                local label, detail
                if role == "main" then label, detail = J.t("IGUI_ALJ_BaseManager_RoleMain"), size(a)
                else
                    label = B().quartersName(a)
                    detail = rooms[a.id] and J.t("IGUI_ALJ_BaseManager_BedsN", rooms[a.id]) or size(a)
                end
                row({ k = "part", key = part.key, part = part, label = label, detail = detail, detailColor = "muted" })
            end
        end
    end
    if n == 0 then row({ k = "none", text = J.t("IGUI_ALJ_BaseManager_NoBuildings"), color = "dim" }) end
    -- Guard posts, with who stands each now when the report says
    row({ k = "head", text = J.t("IGUI_ALJ_BaseManager_HeadPosts") })
    n = 0
    local cover = type(info.posts) == "table" and info.posts or nil
    for _, part in ipairs(parts) do
        if part.kind == "post" then
            n = n + 1
            local detail, color = "", "muted"
            local on = cover and cover[Pl.tileKey(part)]
            if type(on) == "table" and on.name then detail, color = J.t("IGUI_ALJ_BaseManager_PostOn", tostring(on.name)), "good"
            elseif cover ~= nil and on == false then detail, color = J.t("IGUI_ALJ_BaseManager_PostNobody"), "warn" end
            row({ k = "part", key = part.key, part = part, label = part.label, detail = detail, detailColor = color })
        end
    end
    if n == 0 then row({ k = "none", text = J.t("IGUI_ALJ_BaseManager_NoPosts"), color = "warn" }) end
    -- Stores: every kind with its count, per a line
    row({ k = "head", text = J.t("IGUI_ALJ_BaseManager_HeadStores") })
    local line
    for _, kind in ipairs(K().order) do
        local count = #B().storesOf(base, kind)
        local name = J.t(K().nameKeys[kind])
        if count == 0 and not K().offered(kind) then name = nil end   -- (Trade goods only while resident traders are on)
        if name ~= nil then
            local cell = { kind = kind, key = "kind:" .. kind, n = count, limit = K().limit(kind), none = count == 0,
                label = count == 0 and J.t("IGUI_ALJ_BaseManager_StoreCellNone", name) or J.t("IGUI_ALJ_BaseManager_StoreCell", name, count) }
            if line == nil or #line.cells >= per then line = { k = "stores", cells = {} } row(line) end
            line.cells[#line.cells + 1] = cell
        end
    end
    -- under the grid, the "Use every container in Quarters" switch (a click: its menu, Manager.partMenuRows)
    local on = B().usesQuarters(base)
    row({ k = "part", key = "quartersStores", part = { key = "quartersStores", kind = "quarters" }, label = J.t("IGUI_ALJ_BaseManager_QuartersStoresRow"),
        detail = J.t(on and "IGUI_ALJ_BaseManager_On" or "IGUI_ALJ_BaseManager_Off"), detailColor = on and "good" or "dim" })
    -- Grounds: each piece of land, then the body dump
    row({ k = "head", text = J.t("IGUI_ALJ_BaseManager_HeadGrounds") })
    local dump
    for _, part in ipairs(parts) do
        if part.kind == "area" and part.area.role == "grounds" then
            local a = part.area
            row({ k = "part", key = part.key, part = part, label = J.t("IGUI_ALJ_BaseManager_AreaLabel", J.t("IGUI_ALJ_BaseManager_RoleGrounds"), a.x2 - a.x1 + 1, a.y2 - a.y1 + 1),
                detail = J.t("IGUI_ALJ_BaseManager_RectWhere", a.x1, a.y1, a.x2, a.y2), detailColor = "dim" })
        elseif part.kind == "dump" then dump = part end
    end
    if dump then
        row({ k = "part", key = "dump", part = dump, label = J.t("IGUI_ALJ_BaseManager_Dump"),
            detail = string.format("%d, %d", dump.x, dump.y) .. floorText(dump.z), detailColor = "muted" })
    else
        row({ k = "part", key = "dump", part = { key = "dump", kind = "dump", unset = true }, label = J.t("IGUI_ALJ_BaseManager_Dump"),
            detail = J.t("IGUI_ALJ_BaseManager_DumpNotSet"), detailColor = "dim" })
    end
    return rows
end

-- ---------------------------------------------------------------- lines
local function plural(n, one, many) return n == 1 and J.t(one) or J.t(many, n) end

-- The left list's second line and its palette colour: what's missing first (no guard posts, no quarters) in warn, else
-- "6 people · 3 posts" (people when the report knows them, else the stores).
function Pl.baseLine(base, info)
    info = type(info) == "table" and info or {}
    local posts = #(base.posts or {})
    if posts == 0 then return J.t("IGUI_ALJ_BaseManager_WarnNoPosts"), "warn" end
    if #B().quartersOf(base.id) == 0 then return J.t("IGUI_ALJ_BaseManager_WarnNoQuarters"), "warn" end
    local first
    if tonumber(info.people) then first = plural(info.people, "IGUI_ALJ_BaseManager_LinePeople1", "IGUI_ALJ_BaseManager_LinePeople")
    else first = plural(#B().storesOf(base), "IGUI_ALJ_BaseManager_LineStores1", "IGUI_ALJ_BaseManager_LineStores") end
    return first .. J.t("IGUI_ALJ_Home_Sep") .. plural(posts, "IGUI_ALJ_BaseManager_LinePosts1", "IGUI_ALJ_BaseManager_LinePosts"), "muted"
end

-- The header's line under the name: "Owned by X · 6 people · 8 beds".
function Pl.headLine(base, info)
    info = type(info) == "table" and info or {}
    local parts = { J.t("IGUI_ALJ_BaseManager_OwnedBy", B().ownerLabel(base)) }
    if tonumber(info.people) then parts[#parts + 1] = plural(info.people, "IGUI_ALJ_BaseManager_LinePeople1", "IGUI_ALJ_BaseManager_LinePeople") end
    local cap = tonumber(J.opt("Base_MaxResidents", 12)) or 12
    if tonumber(base.beds) then
        if tonumber(base.bedsUncounted) ~= nil and base.beds < cap then   -- (some quarters never counted: what's known is a floor)
            parts[#parts + 1] = J.t("IGUI_ALJ_BaseManager_BedsPartial", base.beds)
        else
            parts[#parts + 1] = base.beds >= cap and J.t("IGUI_ALJ_BaseManager_LineBedsMax", base.beds, cap) or J.t("IGUI_ALJ_BaseManager_BedsN", base.beds)
        end
    else
        -- (none while a quarters area has never been seen, else no quarters at all)
        parts[#parts + 1] = J.t(#B().quartersOf(base.id) > 0 and "IGUI_ALJ_BaseManager_BedsUnknown" or "IGUI_ALJ_BaseManager_NoBeds")
    end
    return table.concat(parts, J.t("IGUI_ALJ_Home_Sep"))
end

-- ---------------------------------------------------------------- glow
-- What glows on the ground for a hovered key: { { x1, y1, x2, y2, z } } (a part's rectangle or tile; "kind:<kind>" every
-- store of that kind). z nil: the floor the player stands on.
function Pl.glowTargets(base, key)
    local out = {}
    if base == nil or key == nil then return out end
    local kind = string.match(key, "^kind:(.+)$")
    local quarters = key == "quartersStores"   -- (the switch's row: every quarters building and room glows)
    for _, part in ipairs(Pl.parts(base)) do
        local hit = part.key == key or (kind ~= nil and part.kind == "store" and type(part.kinds) == "table" and part.kinds[kind] == true)
            or (quarters and part.kind == "area" and type(part.area) == "table" and part.area.role == "quarters")
        if hit then
            if part.rect then out[#out + 1] = { x1 = part.rect.x1, y1 = part.rect.y1, x2 = part.rect.x2, y2 = part.rect.y2, z = part.z, rect = true }
            else out[#out + 1] = { x1 = part.x, y1 = part.y, x2 = part.x, y2 = part.y, z = part.z } end
        end
    end
    return out
end

return Pl
