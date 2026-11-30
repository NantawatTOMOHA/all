-- Bases as A-Life houses, and a new base from the house you live in (server and single player).
--
-- Bases as houses: A-Life's safehouse director (SafehouseDirector) runs its door events,
-- visitors, guests and front door for one house per player, found by houseFor: a debug mark, then a vanilla safehouse,
-- then a flagged BaseHeat base. We wrap houseFor so a player who manages one of our bases (their own, or their
-- faction's: BaseAreas.canManage) gets that base as their house instead, under the key "jimmy:<base id>" and the
-- source "jimmy". Everything else is A-Life's own: its sandbox options decide how often anything happens.
--   box       the base's grounds (all its grounds areas; a base without grounds: all its building areas), our inclusive
--             x2 / y2 turned into A-Life's exclusive ones (+1); floor 0
--   centre    a tile of the Main building (A-Life's Door.buildingOf looks for the building there first, and the middle of
--             an L-shaped building's rectangle can be outside it: H.mainCentre finds one inside it once its cell is loaded,
--             until then the house keeps the one it has); no Main: the first whole-building Quarters; neither: the grounds'
--             centre, where A-Life takes the building there or the first one in the box, and its front door may come out
--             as "street" or "none" (still adopted: H.boundsOf)
--   which     a player in several bases gets the one they stand in, else the one whose house they were last seen at,
--             else the nearest (H.pick). One house a player: the others they manage lose them (H.release), so A-Life
--             runs its events for one place per player, not one per base.
--   residents the base's players (owner and creator, or the faction's owner and members) in MP, up to A-Life's cap, except
--             one already living in another of our houses (their own pick); anyone who no longer belongs is dropped. In
--             single player, the player (A-Life's adopt). A full house takes a newcomer in place of an offline resident,
--             never an online one (A-Life's cap drops the longest unseen, which would turn residency over every tick).
--   leaving   a player whose base is gone, who no longer manages it, or with base houses off is dropped from our houses
--             the next time A-Life asks for their house (H.release), so A-Life stops running events at the old place.
--   changes   grounds or Main moved: the house's box and centre follow, and its front door is found again
--   overlaps  an A-Life house of another source (vanilla safehouse, BaseHeat base; not a debug mark) overlapping the
--             base loses the base's players from its residents, so A-Life never runs two houses for one place: with
--             nobody left it is no longer checked and A-Life's own prune removes it. A "jimmy:" house whose base is
--             gone loses its residents the same way.
-- Our other systems agree without changes: base protection lets A-Life's visitors and guests through (J.visitorOf; our
-- residents are never visitors), residents stay invited at their base (DoorPolicy.invitedAt), Sieges leave a base that
-- is an A-Life house to its raids, Traders keep to one trader a house (J.alifeHousesNear), and our areas stay in
-- SpawnPolicy.playerBases.
--
-- New base from my house (BaseAreas.fromHouse, the "base" command's op "fromHouse"): the house A-Life gives the player
-- (read without adopting: its mark, safehouse claim or BaseHeat base) or, without one, the
-- building the player stands in, made into a base through the usual createBase / addArea (same checks and limits):
--   grounds   a BaseHeat base's box when it reaches past the building (its yard), else the building + H.margin tiles,
--             cut to Base_MaxSide (admins: BaseAreas.maxSide) around the building and away from other bases
--   main      the building
--   quarters  its bedrooms (rooms whose name holds a word in H.bedroomWords), each as a room area, up to
--             BaseAreas.roomLimit()

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
local J = ProjectALifeJimmy
local BaseAreas = J.BaseAreas

local H = { PREFIX = "jimmy:", SOURCE = "jimmy", margin = 3, bedroomWords = { "bedroom" }, maxCuts = 8 }
J.BaseHouses = H

local function director()
    local alife = ProjectALife
    local d = type(alife) == "table" and alife.SafehouseDirector or nil
    return type(d) == "table" and d or nil
end

local function cell()
    local ok, c = pcall(getCell)
    return ok and c or nil
end

-- Bases are houses here: A-Life 1.4, the authority, bases in use.
function H.active()
    return J.isAuthority() and BaseAreas.inUse() and J.enabled("base_houses")
end

local function num(v) return tonumber(v) end

-- ---------------------------------------------------------------- a base as a house

-- The house box of a base: { key, x1, y1, x2, y2 (exclusive), z, cx, cy, main = the area the centre is on }, or nil
-- for a base with no areas.
function H.boundsOf(base)
    if type(base) ~= "table" then return nil end
    local grounds, buildings = {}, {}
    for _, a in ipairs(BaseAreas.areasOf(base.id)) do
        if a.role == "grounds" then grounds[#grounds + 1] = a
        elseif a.roomId == nil and a.drawn ~= true then buildings[#buildings + 1] = a end   -- (a dragged-out quarters area is no building)
    end
    local outline = #grounds > 0 and grounds or buildings
    if #outline == 0 then return nil end
    local x1, y1, x2, y2
    for _, a in ipairs(outline) do
        x1, y1 = math.min(x1 or a.x1, a.x1), math.min(y1 or a.y1, a.y1)
        x2, y2 = math.max(x2 or a.x2, a.x2), math.max(y2 or a.y2, a.y2)
    end
    local centre
    for _, a in ipairs(buildings) do if centre == nil and a.role == "main" then centre = a end end
    for _, a in ipairs(buildings) do if centre == nil and a.role == "quarters" then centre = a end end
    local cx, cy, sure
    if centre ~= nil then
        cx, cy, sure = H.mainCentre(centre)
    else
        cx, cy, sure = math.floor((x1 + x2) / 2) + 0.5, math.floor((y1 + y2) / 2) + 0.5, true
    end
    return { key = H.PREFIX .. tostring(base.id), x1 = x1, y1 = y1, x2 = x2 + 1, y2 = y2 + 1, z = 0,
        cx = cx, cy = cy, centreSure = sure, main = centre }
end

-- A tile inside a building area's building: { cx, cy, sure }. Its rectangle's middle first, then the whole rectangle,
-- for a square whose building has the area's footprint (else the first building there). Cached per area and rectangle once
-- its cell is loaded; not loaded: the middle, not sure.
H.centres = {}
function H.mainCentre(area)
    local mx, my = math.floor((area.x1 + area.x2) / 2), math.floor((area.y1 + area.y2) / 2)
    local key = string.format("%s:%d:%d:%d:%d", tostring(area.id), area.x1, area.y1, area.x2, area.y2)
    local known = H.centres[key]
    if known ~= nil then return known.cx, known.cy, true end
    local c = cell()
    local _, middle = J.call(c, "getGridSquare", mx, my, 0)
    if middle == nil then return mx + 0.5, my + 0.5, false end
    local function fits(sq)
        local _, building = J.call(sq, "getBuilding")
        if building == nil then return false, false end
        local r = H.buildingRect(building)
        return r ~= nil and r.x1 == area.x1 and r.y1 == area.y1 and r.x2 == area.x2 and r.y2 == area.y2, true
    end
    local found, firstX, firstY
    local same, any = fits(middle)
    if same then found = { cx = mx + 0.5, cy = my + 0.5 } elseif any then firstX, firstY = mx, my end
    if found == nil then
        for x = area.x1, area.x2 do
            for y = area.y1, area.y2 do
                if found == nil then
                    local _, sq = J.call(c, "getGridSquare", x, y, 0)
                    if sq ~= nil then
                        local ok, inside = fits(sq)
                        if ok then found = { cx = x + 0.5, cy = y + 0.5 }
                        elseif inside and firstX == nil then firstX, firstY = x, y end
                    end
                end
            end
        end
    end
    found = found or (firstX ~= nil and { cx = firstX + 0.5, cy = firstY + 0.5 }) or { cx = mx + 0.5, cy = my + 0.5 }
    H.centres[key] = found
    return found.cx, found.cy, true
end

-- The players of a base, as A-Life's player keys (usernames in MP): its owner and creator, or for a faction's base the
-- faction's owner and members. Nil in single player (the one player is everyone's).
function H.members(base)
    if not J.isMultiplayer() or type(base) ~= "table" then return nil end
    local out, seen = {}, {}
    local function add(key)
        key = key ~= nil and tostring(key) or nil
        if key ~= nil and key ~= "" and key ~= "?" and not seen[key] then seen[key] = true out[#out + 1] = key end
    end
    add(base.createdBy)
    if base.ownerKind == "faction" then
        local ok, faction = false, nil
        if Faction ~= nil and type(Faction.getFaction) == "function" then ok, faction = pcall(Faction.getFaction, base.owner) end
        if ok and faction ~= nil then
            local _, owner = J.call(faction, "getOwner")
            add(owner)
            local _, players = J.call(faction, "getPlayers")
            local _, size = J.call(players, "size")
            for i = 0, math.min(tonumber(size) or 0, 64) - 1 do add(players:get(i)) end
        end
    else
        add(base.owner)
    end
    return out
end

local function position(player)
    local _, x = J.call(player, "getX")
    local _, y = J.call(player, "getY")
    return tonumber(x), tonumber(y)
end

-- How far (x, y) is from a box (x2 / y2 exclusive): 0 inside.
local function gap(b, x, y)
    local dx = x < b.x1 and b.x1 - x or (x >= b.x2 and x - b.x2 + 1 or 0)
    local dy = y < b.y1 and b.y1 - y or (y >= b.y2 and y - b.y2 + 1 or 0)
    return math.sqrt(dx * dx + dy * dy)
end

-- Which of the player's bases is their house: { { base, bounds } ... } -> one of them. The one they stand in; else the
-- one whose house was theirs most recently (its resident row's seenHours); else the nearest. Ties: the lower base id.
function H.pick(rows, playerKey, x, y, houses)
    local function better(a, b) return b == nil or tostring(a.base.id) < tostring(b.base.id) end
    local inside, recent, recentSeen, near, nearGap
    for _, row in ipairs(rows) do
        if x ~= nil and gap(row.bounds, x, y) == 0 and (inside == nil or better(row, inside)) then inside = row end
        local house = type(houses) == "table" and houses[row.bounds.key] or nil
        local resident = type(house) == "table" and type(house.residents) == "table" and playerKey ~= nil and house.residents[playerKey] or nil
        local seen = type(resident) == "table" and tonumber(resident.seenHours) or nil
        if seen ~= nil and (recentSeen == nil or seen > recentSeen or (seen == recentSeen and better(row, recent))) then recent, recentSeen = row, seen end
        local d = x ~= nil and gap(row.bounds, x, y) or math.huge
        if nearGap == nil or d < nearGap or (d == nearGap and better(row, near)) then near, nearGap = row, d end
    end
    return inside or recent or near
end

local function overlaps(a, b)
    return a.x1 < b.x2 and b.x1 < a.x2 and a.y1 < b.y2 and b.y1 < a.y2
end

local function ours(key) return string.sub(tostring(key), 1, #H.PREFIX) == H.PREFIX end

-- Does this player live in one of our houses other than this one?
local function livesElsewhere(houses, house, key)
    for hkey, other in pairs(type(houses) == "table" and houses or {}) do
        if other ~= house and ours(hkey) and type(other) == "table" and type(other.residents) == "table"
                and other.residents[key] ~= nil then return true end
    end
    return false
end

-- The base's players as its residents (MP): those missing added (up to A-Life's cap; not one living in another of our
-- houses: that's their pick), those who left dropped. The adopting player is always kept (A-Life's adopt adds them).
function H.syncResidents(house, base, playerKey, now, cap, houses)
    local members = H.members(base)
    if members == nil then return false end
    house.residents = type(house.residents) == "table" and house.residents or {}
    local keep, changed = {}, false
    for _, key in ipairs(members) do keep[key] = true end
    if playerKey ~= nil then keep[playerKey] = true end
    local gone = {}
    for key in pairs(house.residents) do if not keep[key] then gone[#gone + 1] = key end end
    for _, key in ipairs(gone) do house.residents[key] = nil changed = true end
    local count = 0
    for _ in pairs(house.residents) do count = count + 1 end
    for _, key in ipairs(members) do
        if house.residents[key] == nil and count < (tonumber(cap) or 8) and not livesElsewhere(houses, house, key) then
            house.residents[key] = { since = now, name = key }
            count, changed = count + 1, true
        end
    end
    return changed
end

-- Other houses that would make two houses of one place lose these players (see the header); a "jimmy:" house whose
-- base is gone loses everyone. Returns how many residents were dropped.
function H.retireOverlaps(houses, house, players)
    local dropped = 0
    for key, other in pairs(houses) do
        if type(other) == "table" and other ~= house and type(other.residents) == "table" then
            local mine = ours(key)
            if mine and BaseAreas.base(string.sub(tostring(key), #H.PREFIX + 1)) == nil then
                local all = {}
                for k in pairs(other.residents) do all[#all + 1] = k end
                for _, k in ipairs(all) do other.residents[k] = nil dropped = dropped + 1 end
            elseif not mine and other.mark == nil and num(other.x1) and num(other.y1) and num(other.x2) and num(other.y2)
                    and overlaps(house, other) then
                for k in pairs(players) do
                    if other.residents[k] ~= nil then other.residents[k] = nil dropped = dropped + 1 end
                end
            end
        end
    end
    if dropped > 0 then J.log(string.format("base house %s: %d resident(s) moved off other A-Life houses there", tostring(house.key), dropped)) end
    return dropped
end

-- This player off every one of our houses but keepKey's (nil: all of them). Returns how many they were dropped from.
function H.release(houses, playerKey, keepKey)
    if type(houses) ~= "table" or playerKey == nil then return 0 end
    local dropped = 0
    for key, house in pairs(houses) do
        if key ~= keepKey and ours(key) and type(house) == "table" and type(house.residents) == "table"
                and house.residents[playerKey] ~= nil then
            house.residents[playerKey] = nil
            dropped = dropped + 1
        end
    end
    return dropped
end

-- The keys of the players online, as A-Life's director knows them (nil: it can't say).
local function onlineKeys(d)
    if type(d.players) ~= "function" then return nil end
    local ok, list = pcall(d.players)
    if not ok or type(list) ~= "table" then return nil end
    local keys = {}
    for _, p in ipairs(list) do
        local okKey, key = false, nil
        if type(d.playerKey) == "function" then okKey, key = pcall(d.playerKey, p) end
        if not okKey then key = J.playerKey(p) end
        if key ~= nil then keys[tostring(key)] = true end
    end
    return keys
end

-- Room for a newcomer in a full house: the longest unseen offline resident goes. False: everyone there is online (or
-- A-Life can't say who is), so the newcomer stays out rather than A-Life's cap dropping an online resident.
function H.makeRoom(d, house, playerKey, cap)
    if type(house) ~= "table" or type(house.residents) ~= "table" or playerKey == nil or house.residents[playerKey] ~= nil then return true end
    local count = 0
    for _ in pairs(house.residents) do count = count + 1 end
    if count < (tonumber(cap) or 8) then return true end
    local online = onlineKeys(d)
    if online == nil then return false end
    local gone, oldest
    for key, r in pairs(house.residents) do
        local seen = type(r) == "table" and (tonumber(r.seenHours) or tonumber(r.since)) or 0
        if not online[key] and (oldest == nil or seen < oldest or (seen == oldest and tostring(key) < tostring(gone))) then gone, oldest = key, seen end
    end
    if gone == nil then return false end
    house.residents[gone] = nil
    return true
end

-- Adopt a base as this player's house (A-Life's adopt), then keep its box, centre and residents in step.
function H.adopt(d, base, bounds, player, now)
    local settings = type(d.settings) == "table" and d.settings or {}
    local playerKey = J.playerKey(player)
    local okStore, store = pcall(d.store)
    local houses = okStore and type(store) == "table" and type(store.houses) == "table" and store.houses or nil
    local had = houses and houses[bounds.key] or nil
    local house
    if type(had) == "table" and not H.makeRoom(d, had, playerKey, settings.residentCap) then
        house = had   -- (full of online residents: the house runs, this player isn't one of them)
    else
        house = d.adopt(bounds.key, H.SOURCE, bounds, player, now)
    end
    if type(house) ~= "table" then return nil end
    if not bounds.centreSure and type(bounds.main) == "table" and tonumber(house.cx) and tonumber(house.cy)
            and house.cx >= bounds.main.x1 and house.cx < bounds.main.x2 + 1 and house.cy >= bounds.main.y1 and house.cy < bounds.main.y2 + 1 then
        bounds.cx, bounds.cy = house.cx, house.cy   -- (its cell isn't loaded: the centre found before stands)
    end
    house.source = H.SOURCE
    local changed = false
    if house.x1 ~= bounds.x1 or house.y1 ~= bounds.y1 or house.x2 ~= bounds.x2 or house.y2 ~= bounds.y2
            or house.cx ~= bounds.cx or house.cy ~= bounds.cy or (house.z or 0) ~= bounds.z then
        house.x1, house.y1, house.x2, house.y2 = bounds.x1, bounds.y1, bounds.x2, bounds.y2
        house.cx, house.cy, house.z = bounds.cx, bounds.cy, bounds.z
        house.door = nil   -- (found again for the new box: Door.stale)
        changed = true
    end
    if H.release(houses, playerKey, bounds.key) > 0 then changed = true end
    if H.syncResidents(house, base, playerKey, now, settings.residentCap, houses) then changed = true end
    local players = {}
    for k in pairs(house.residents or {}) do players[k] = true end
    if houses ~= nil and H.retireOverlaps(houses, house, players) > 0 then changed = true end
    if changed and type(d.dirty) == "function" then pcall(d.dirty) end
    return house
end

-- This player's base as their house, or nil (not in any base: A-Life's own houseFor answers).
function H.houseFor(player, now)
    local d = director()
    if d == nil or type(d.adopt) ~= "function" then return nil end
    if type(d.isPlayer) == "function" and not d.isPlayer(player) then return nil end
    if now == nil and type(d.hours) == "function" then now = d.hours() end
    now = tonumber(now) or J.worldHours()
    local who = BaseAreas.who(player)
    local rows = {}
    for _, base in pairs(BaseAreas.data().bases) do
        if BaseAreas.canManage(base, who.key, who.faction, false) then
            local bounds = H.boundsOf(base)
            if bounds ~= nil then rows[#rows + 1] = { base = base, bounds = bounds } end
        end
    end
    if #rows == 0 then return nil end
    local okStore, store = pcall(d.store)
    local x, y = position(player)
    local row = H.pick(rows, J.playerKey(player), x, y, okStore and type(store) == "table" and store.houses or nil)
    return H.adopt(d, row.base, row.bounds, player, now)
end

-- No base of theirs is their house (none left, none they manage, or base houses off): off all of ours.
function H.leave(player)
    if not J.isAuthority() then return 0 end
    local d = director()
    if d == nil or type(d.store) ~= "function" then return 0 end
    local ok, store = pcall(d.store)
    local n = ok and type(store) == "table" and H.release(store.houses, J.playerKey(player), nil) or 0
    if n > 0 then
        J.log(string.format("base house: %s no longer lives at %d of our houses", tostring(J.playerKey(player)), n))
        if type(d.dirty) == "function" then pcall(d.dirty) end
    end
    return n
end

function H.install()
    J.wrap("base_houses", "ProjectALife.SafehouseDirector", "houseFor", function(original)
        return function(player, now, ...)
            local ok, house = true, nil
            if H.active() then
                ok, house = pcall(H.houseFor, player, now)
                if ok and house ~= nil then
                    H.adopted = (H.adopted or 0) + 1
                    return house, H.SOURCE
                end
                if not ok then J.log("base house: " .. tostring(house)) end
            end
            if ok then
                local okLeft, err = pcall(H.leave, player)
                if not okLeft then J.log("base house: " .. tostring(err)) end
            end
            return original(player, now, ...)
        end
    end)
end

-- ---------------------------------------------------------------- a new base from the house you live in

local function buildingAt(x, y, z)
    if x == nil or y == nil then return nil end
    local _, sq = J.call(cell(), "getGridSquare", math.floor(x), math.floor(y), math.floor(tonumber(z) or 0))
    local _, building = J.call(sq, "getBuilding")
    return building
end

-- A building's footprint as our building areas keep it (the game's BuildingDef, as the right-click menu reads it).
function H.buildingRect(building)
    local _, def = J.call(building, "getDef")
    local _, x1 = J.call(def, "getX")
    local _, y1 = J.call(def, "getY")
    local _, x2 = J.call(def, "getX2")
    local _, y2 = J.call(def, "getY2")
    if not (tonumber(x1) and tonumber(y1) and tonumber(x2) and tonumber(y2)) then return nil end
    return { x1 = math.floor(x1), y1 = math.floor(y1), x2 = math.floor(x2), y2 = math.floor(y2) }
end

-- The house A-Life gives this player, read without adopting it (houseFor's order: mark, safehouse claim, BaseHeat
-- base): { x1, y1, x2, y2 (exclusive), cx, cy, source }, or nil. A-Life 1.4 only.
function H.alifeHouseOf(player)
    local d = director()
    if d == nil then return nil end
    local function call(name, ...)
        if type(d[name]) ~= "function" then return nil end
        local ok, value = pcall(d[name], ...)
        return ok and type(value) == "table" and value or nil
    end
    local key = J.playerKey(player)
    local found, source = key ~= nil and call("markOf", key) or nil, "mark"
    if found == nil then found, source = call("claimOf", player), "safehouse" end
    if found == nil then found, source = call("baseOf", player), "baseheat" end
    if found == nil or not (num(found.x1) and num(found.y1) and num(found.x2) and num(found.y2)) then return nil end
    return { x1 = num(found.x1), y1 = num(found.y1), x2 = num(found.x2), y2 = num(found.y2),
        cx = num(found.cx) or (found.x1 + found.x2) / 2, cy = num(found.cy) or (found.y1 + found.y2) / 2, source = source }
end

-- One axis of the grounds cut to `side` tiles around the building's [m1, m2] (the building always inside).
function H.clampAxis(g1, g2, m1, m2, side)
    if g2 - g1 + 1 <= side then return g1, g2 end
    local a = math.max(g1, math.floor((m1 + m2) / 2) - math.floor((side - 1) / 2))
    local b = a + side - 1
    if b > g2 then b = g2 a = b - side + 1 end
    if a > m1 then a = m1 b = a + side - 1 end
    if b < m2 then b = m2 a = b - side + 1 end
    return a, b
end

local function rectOverlaps(a, b)
    return a.x1 <= b.x2 and b.x1 <= a.x2 and a.y1 <= b.y2 and b.y1 <= a.y2
end

-- Grounds cut back from other bases' areas, keeping the building whole: each time the cut that keeps the most land.
-- Returns the grounds, or nil and the reason ("overlaps <name>": the building itself is in another base).
function H.avoidOthers(grounds, main)
    local g = { x1 = grounds.x1, y1 = grounds.y1, x2 = grounds.x2, y2 = grounds.y2 }
    for _ = 1, H.maxCuts do
        local hit
        for _, other in ipairs(BaseAreas.list()) do
            if hit == nil and rectOverlaps(g, other) then hit = other end
        end
        if hit == nil then return g end
        if rectOverlaps(main, hit) then return nil, "overlaps " .. tostring((BaseAreas.base(hit.baseId) or hit).name) end
        local cuts = {}
        if hit.x2 < main.x1 then cuts[#cuts + 1] = { x1 = hit.x2 + 1, y1 = g.y1, x2 = g.x2, y2 = g.y2 } end
        if hit.x1 > main.x2 then cuts[#cuts + 1] = { x1 = g.x1, y1 = g.y1, x2 = hit.x1 - 1, y2 = g.y2 } end
        if hit.y2 < main.y1 then cuts[#cuts + 1] = { x1 = g.x1, y1 = hit.y2 + 1, x2 = g.x2, y2 = g.y2 } end
        if hit.y1 > main.y2 then cuts[#cuts + 1] = { x1 = g.x1, y1 = g.y1, x2 = g.x2, y2 = hit.y1 - 1 } end
        local best, bestArea
        for _, c in ipairs(cuts) do
            local area = (c.x2 - c.x1 + 1) * (c.y2 - c.y1 + 1)
            if bestArea == nil or area > bestArea then best, bestArea = c, area end
        end
        if best == nil then return nil, "overlaps " .. tostring((BaseAreas.base(hit.baseId) or hit).name) end
        g = best
    end
    return nil, "overlaps"
end

-- Is this room name a bedroom?
function H.isBedroom(name)
    if type(name) ~= "string" then return false end
    name = string.lower(name)
    for _, word in ipairs(H.bedroomWords) do
        if string.find(name, word, 1, true) then return true end
    end
    return false
end

-- A room's exact key (J.roomKey) from a loaded square of it, else the game's own string for it.
local function sameRoom(a, b, name, x1, y1, x2, y2)
    if a == nil then return false end
    if a == b then return true end
    local _, n = J.call(a, "getName")
    local ax1, ay1, ax2, ay2 = BaseAreas.roomBounds(a)
    return n == name and ax1 == x1 and ay1 == y1 and ax2 == x2 and ay2 == y2
end

local function roomKeyOf(def, name, x1, y1, x2, y2, z)
    local c = cell()
    for x = x1, x2 do
        for y = y1, y2 do
            local _, sq = J.call(c, "getGridSquare", x, y, z)
            local _, sqDef = J.call(sq, "getRoomDef")
            if sq ~= nil and sameRoom(sqDef, def, name, x1, y1, x2, y2) then
                local key = J.roomKey(sq)
                if key ~= nil then return key end
            end
        end
    end
    local _, id = J.call(def, "getIDString")
    return type(id) == "string" and id ~= "" and id ~= "-1" and id or nil
end

-- The building's bedrooms as room areas: { { x1, y1, x2, y2, z, roomId, roomName } }, by floor, then west to east.
function H.bedrooms(building)
    local _, def = J.call(building, "getDef")
    local _, rooms = J.call(def, "getRooms")
    local _, size = J.call(rooms, "size")
    local out = {}
    for i = 0, (tonumber(size) or 0) - 1 do
        local room = rooms:get(i)
        local _, name = J.call(room, "getName")
        if H.isBedroom(name) then
            local x1, y1, x2, y2 = BaseAreas.roomBounds(room)
            local _, z = J.call(room, "getZ")
            z = math.floor(tonumber(z) or 0)
            local key = x1 ~= nil and roomKeyOf(room, name, x1, y1, x2, y2, z) or nil
            if key ~= nil then
                out[#out + 1] = { x1 = x1, y1 = y1, x2 = x2, y2 = y2, z = z, roomId = key, roomName = name, order = #out + 1 }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.z ~= b.z then return a.z < b.z end
        if a.x1 ~= b.x1 then return a.x1 < b.x1 end
        if a.y1 ~= b.y1 then return a.y1 < b.y1 end
        return a.order < b.order
    end)
    return out
end

-- The base a player's house makes: { grounds, main, rooms, source = "mark"|"safehouse"|"baseheat"|"building" }, or nil
-- and why ("no_house": no house and not in a building; "not_loaded": the house's building isn't loaded here;
-- "too_large"; "overlaps <name>").
function H.suggest(player, admin)
    local house = H.alifeHouseOf(player)
    local building, source
    if house ~= nil then
        building = buildingAt(house.cx, house.cy, 0) or buildingAt((house.x1 + house.x2) / 2, (house.y1 + house.y2) / 2, 0)
        source = house.source
        if building == nil then
            -- (its building isn't loaded here: the one the player stands in, as a plain building, without the far yard)
            local _, sq = J.call(player, "getCurrentSquare")
            _, building = J.call(sq, "getBuilding")
            house, source = nil, "building"
        end
        if building == nil then return nil, "not_loaded" end
    else
        local _, sq = J.call(player, "getCurrentSquare")
        if sq == nil then _, sq = J.call(player, "getSquare") end
        _, building = J.call(sq, "getBuilding")
        source = "building"
        if building == nil then return nil, "no_house" end
    end
    local main = H.buildingRect(building)
    if main == nil then return nil, "not_loaded" end
    local side = BaseAreas.sideLimit(nil, admin)   -- (a new base: nobody lives there yet)
    if main.x2 - main.x1 + 1 > side or main.y2 - main.y1 + 1 > side then return nil, "too_large" end
    local g
    -- (a BaseHeat base's box is inclusive: its yard's tiles, and its building's footprint read as ours is)
    local yard = house ~= nil and house.source == "baseheat"
        and { x1 = math.floor(house.x1), y1 = math.floor(house.y1), x2 = math.floor(house.x2), y2 = math.floor(house.y2) } or nil
    if yard ~= nil and (yard.x1 < main.x1 or yard.y1 < main.y1 or yard.x2 > main.x2 or yard.y2 > main.y2) then
        g = { x1 = math.min(yard.x1, main.x1), y1 = math.min(yard.y1, main.y1), x2 = math.max(yard.x2, main.x2), y2 = math.max(yard.y2, main.y2) }
    else
        g = { x1 = main.x1 - H.margin, y1 = main.y1 - H.margin, x2 = main.x2 + H.margin, y2 = main.y2 + H.margin }
    end
    g.x1, g.x2 = H.clampAxis(g.x1, g.x2, main.x1, main.x2, side)
    g.y1, g.y2 = H.clampAxis(g.y1, g.y2, main.y1, main.y2, side)
    local grounds, why = H.avoidOthers(g, main)
    if grounds == nil then return nil, why end
    local rooms = H.bedrooms(building)
    while #rooms > BaseAreas.roomLimit() do table.remove(rooms) end
    return { grounds = grounds, main = main, rooms = rooms, source = source }
end

-- Make the base: grounds, Main and the bedrooms, through createBase / addArea (the same checks and limits as by hand).
-- Returns the base and the number of rooms added, or nil and why. A Main the checks refuse takes the new base away again.
function BaseAreas.fromHouse(player, args, who)
    args = type(args) == "table" and args or {}
    who = who or BaseAreas.who(player)
    local plan, why = H.suggest(player, who.admin)
    if plan == nil then return nil, why end
    local g, m = plan.grounds, plan.main
    local base, area = BaseAreas.createBase({ name = args.name, role = "grounds", x1 = g.x1, y1 = g.y1, x2 = g.x2, y2 = g.y2 }, who)
    if base == nil then return nil, area end
    local main, reason = BaseAreas.addArea(base.id, { role = "main", x1 = m.x1, y1 = m.y1, x2 = m.x2, y2 = m.y2 }, who)
    if main == nil then
        BaseAreas.remove(base.id, who)
        return nil, reason
    end
    local rooms = 0
    for _, r in ipairs(plan.rooms) do
        if BaseAreas.addArea(base.id, { role = "quarters", x1 = r.x1, y1 = r.y1, x2 = r.x2, y2 = r.y2, roomId = r.roomId,
                roomName = r.roomName, z = r.z }, who) ~= nil then
            rooms = rooms + 1
        end
    end
    J.log(string.format("base %s '%s' made from %s's %s: grounds %d,%d-%d,%d, main %d,%d-%d,%d, %d bedroom(s)", base.id, base.name,
        tostring(who.key), plan.source, g.x1, g.y1, g.x2, g.y2, m.x1, m.y1, m.x2, m.y2, rooms))
    return base, rooms
end

J.feature{
    id = "base_houses",
    install = H.install,
    diag = function(delta, side)
        if side == "world" then return { base_houses_adopted = delta("base_houses_adopted", H.adopted or 0) } end
    end,
}

return H
