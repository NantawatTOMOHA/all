-- Where each worker works (docs/jobs-plan.md J3): a station per worker, St.by[baseId][uid] = { job, stand, face, task, untilH },
-- (a farmer's also pickedH: the hour it was picked, Farmer.lua's hold on its plant)
-- that the layout reads for them (R.layout's workers) in place of the tiles by the materials store. A job whose kind has
-- a finder (St.kinds) gets one: a gatherer forages from spot to spot across the base's yard (the grounds outside its
-- buildings), moving on every St.moveHours; the quartermaster stands on a free tile beside the drop box, facing it, for as
-- long as the box is where it is (St.besideSpot); a woodcutter felling a tree stands where its phase puts them (Felling.lua,
-- with the task their act plays); the farmer stands beside one of the base's plants, facing it, one that needs work first
-- (Farmer.lua stationPlant), with the task their act plays (water, harvest, cure, tend), never on a plant (R.restFloor): on
-- to the next as soon as that plant needs nothing (walking the rows), else after St.plantHours, and every St.moveHours when
-- there's nothing to do; the others work by the store as before. Chosen here once a game minute
-- (R.tick, before the work blocks are written), never inside the layout, which reads this table only: it's called many
-- times a minute. A change is sent with the light retag, which also stores the layout's new signature. Kept in memory:
-- after a restart everyone starts at the store and moves out on the first tick. Only with work you can see
-- (Residents_WorkActs) on.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Services/AnimalPens"
local J = ProjectALifeJimmy
local R = J.Residents

local St = R.stations or {}
R.stations = St
St.moveHours = 1 / 3   -- a forager moves to another spot after this (a farmer with nothing to tend too)
St.plantHours = 0.5    -- a farmer at a plant needing work moves on after this even if it isn't done (the walk and two job ticks)
St.tries = 16          -- spots tried per pick
St.apart = 3           -- tiles between two foragers' spots, at least
St.kinds = { branches = "forage", twigs = "forage", stones = "forage", quartermaster = "dropbox", farmer = "crops",
    woodcutter = "felling" }   -- job -> how its station is found (felling: the tree and its phase, Felling.lua)
St.beside = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }   -- the sides first, then corners
St.by = St.by or {}
St.miss = St.miss or {}   -- baseId -> uid -> hour: a farmer whose station search found nothing, not searched again before it
St.metrics = St.metrics or { picked = 0, none = 0 }

local function B() return J.BaseAreas end
local function key(t) return math.floor(t.x) .. "," .. math.floor(t.y) .. "," .. math.floor(tonumber(t.z) or 0) end

-- Their station for this job (the layout's read), or nil: work by the store.
function St.get(base, uid, job)
    local mine = type(base) == "table" and St.by[base.id] or nil
    local s = mine and mine[uid] or nil
    if s == nil or s.job ~= job or not R.workActsOn() then return nil end
    return s
end

-- Grounds wider than 2 x forageReach + 1 on an axis are cut to forageReach tiles of home (the first building's middle,
-- else each grounds' own): random tiles over a 400-tile yard were mostly unloaded, and a forager sent 200 tiles off.
-- Grounds of the old size (80) are used whole.
St.forageReach = 40
function St.nearHome(grounds, home)
    local r, out = St.forageReach, {}
    local function axis(lo, hi, at)
        if hi - lo + 1 <= 2 * r + 1 then return lo, hi end
        local c = math.max(lo + r, math.min(hi - r, at))
        return c - r, c + r
    end
    for _, a in ipairs(grounds) do
        local h = home or { x = math.floor((a.x1 + a.x2) / 2), y = math.floor((a.y1 + a.y2) / 2) }
        local x1, x2 = axis(a.x1, a.x2, h.x)
        local y1, y2 = axis(a.y1, a.y2, h.y)
        out[#out + 1] = { x1 = x1, y1 = y1, x2 = x2, y2 = y2, role = a.role }
    end
    return out
end

-- A tile of the base's yard to forage on: outdoors (no room), free floor that isn't a farm plot, not a post, not near
-- another forager's spot (taken: key -> tile), not in an animal pen nor beside one, loaded here. Tried at spots spread by the uid and the hour. nil: none.
function St.forageSpot(base, uid, nowH, taken)
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return nil end
    local grounds, home = {}, nil
    for _, a in ipairs(B().areasOf(base.id)) do
        if a.role == "grounds" then grounds[#grounds + 1] = a
        elseif home == nil and B().isBuilding(a) then home = { x = math.floor((a.x1 + a.x2) / 2), y = math.floor((a.y1 + a.y2) / 2) } end
    end
    if #grounds == 0 then return nil end
    grounds = St.nearHome(grounds, home)
    if #grounds == 0 then return nil end
    local posts = {}
    for _, p in ipairs(base.posts or {}) do posts[key(p)] = true end
    local seed = tostring(uid) .. ":" .. tostring(math.floor((tonumber(nowH) or 0) / St.moveHours))
    for i = 1, St.tries do
        local a = grounds[math.floor(J.hash01(seed .. ":a" .. i) * #grounds) + 1]
        local x = a.x1 + math.floor(J.hash01(seed .. ":x" .. i) * (a.x2 - a.x1 + 1))
        local y = a.y1 + math.floor(J.hash01(seed .. ":y" .. i) * (a.y2 - a.y1 + 1))
        local t = { x = x, y = y, z = 0 }
        local near = false
        for _, o in pairs(taken) do
            if math.abs(o.x - x) < St.apart and math.abs(o.y - y) < St.apart then near = true end
        end
        if not near and not posts[key(t)] and B().roleAt(x, y) == "yard" and not J.AnimalPens.offLimits(x, y, 0) then
            local _, sq = J.call(cell, "getGridSquare", x, y, 0)
            if sq ~= nil and R.restFloor(sq) and J.roomKey(sq) == nil then return t end
        end
    end
    return nil
end

-- A free floor tile beside a store tile (st: { x, y, z }) to work at, the sides before the corners: loaded here, not a
-- post, not taken by another worker (key -> tile), not in an animal pen nor beside one. nil: none.
function St.besideSpot(base, st, taken)
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil or type(st) ~= "table" then return nil end
    local posts = {}
    for _, p in ipairs(base.posts or {}) do posts[key(p)] = true end
    local used = {}
    for _, o in pairs(taken or {}) do used[key(o)] = true end
    for _, d in ipairs(St.beside) do
        local t = { x = st.x + d[1], y = st.y + d[2], z = st.z or 0 }
        if not posts[key(t)] and not used[key(t)] and not J.AnimalPens.offLimits(t.x, t.y, t.z) then
            local _, sq = J.call(cell, "getGridSquare", t.x, t.y, t.z)
            if sq ~= nil and R.restFloor(sq) then return t end
        end
    end
    return nil
end

-- One base, one game minute. Returns how many stations changed. lay: this minute's layout when the caller has it
-- (Felling.lua read it just before; stations don't change between).
function St.tick(base, nowH, lay)
    if type(base) ~= "table" then return 0 end
    if not R.workActsOn() then
        St.by[base.id] = nil
        return 0
    end
    nowH = nowH or J.worldHours()
    local mine = St.by[base.id] or {}
    St.by[base.id] = mine
    lay = lay or R.layout(base, R.atHome(base.id))
    local taken, changed, seen, faced = {}, 0, {}, {}
    for uid, s in pairs(mine) do
        if lay[uid] ~= nil and lay[uid].work == s.job and nowH < s.untilH then
            taken[uid] = s.stand
            if St.kinds[s.job] == "crops" then faced[uid] = s.face end
        end
    end
    for uid, p in pairs(lay) do
        local kind = p.work ~= nil and St.kinds[p.work] or nil
        if kind == "forage" then
            seen[uid] = true
            local s = mine[uid]
            if s == nil or s.job ~= p.work or nowH >= s.untilH then
                taken[uid] = nil
                local spot = St.forageSpot(base, uid, nowH, taken)
                if spot ~= nil then
                    mine[uid] = { job = p.work, stand = spot, untilH = nowH + St.moveHours }
                    taken[uid] = spot
                    St.metrics.picked = St.metrics.picked + 1
                    changed = changed + 1
                elseif s ~= nil then
                    mine[uid] = nil   -- (no spot loaded: back by the store)
                    St.metrics.none = St.metrics.none + 1
                    changed = changed + 1
                end
            end
        elseif kind == "felling" then
            -- (the woodcutter's phase decides the tile, the face and the task: Felling.lua; none, by the store)
            seen[uid] = true
            local want = R.felling and R.felling.station(base, uid) or nil
            local s = mine[uid]
            if want == nil then
                if s ~= nil then mine[uid] = nil changed = changed + 1 end
            elseif s == nil or s.job ~= p.work or key(s.stand) ~= key(want.stand) or s.task ~= want.task
                    or (s.face and key(s.face) or "") ~= (want.face and key(want.face) or "") then
                mine[uid] = { job = p.work, stand = want.stand, face = want.face, task = want.task, untilH = math.huge }
                St.metrics.picked = St.metrics.picked + 1
                changed = changed + 1
            end
        elseif kind == "crops" then
            seen[uid] = true
            local s = mine[uid]
            local misses = St.miss[base.id] or {}
            St.miss[base.id] = misses
            local Fa = R.farmer
            local noWater = Fa ~= nil and Fa.noCan(uid)
            local ours = s ~= nil and s.job == p.work
            local need = ours and Fa ~= nil and Fa.stationTask(base, s.face, noWater) or nil
            -- (their plant done, or gone: on to the next at once, so they walk the rows)
            local done = ours and (need == "gone" or (need == nil and s.task ~= "tend"))
            local waiting = s == nil and misses[uid] ~= nil and nowH < misses[uid]   -- (the whole field was searched just now)
            if not waiting and (not ours or nowH >= s.untilH or done) then
                taken[uid], faced[uid] = nil, nil
                -- (a plant still needing work when its time ran out: they never got to it, so it isn't their next pick)
                local left = ours and not done and need ~= nil and s.face or nil
                local face, task, spot
                -- (only a plant with a free tile beside it: one in a pen, or boxed in, is passed over, not the whole field)
                if Fa then
                    face, task, spot = Fa.stationPlant(base, uid, nowH, faced, St.moveHours, noWater, left,
                        function(t) return St.besideSpot(base, t, taken) end)
                end
                if face ~= nil and spot == nil then spot = St.besideSpot(base, face, taken) end
                misses[uid] = spot == nil and nowH + St.moveHours or nil
                if spot ~= nil then
                    mine[uid] = { job = p.work, stand = spot, face = { x = face.x, y = face.y, z = face.z or 0 }, task = task or "tend",
                        pickedH = nowH, untilH = nowH + ((task == nil or task == "tend") and St.moveHours or St.plantHours) }
                    taken[uid], faced[uid] = spot, mine[uid].face
                    St.metrics.picked = St.metrics.picked + 1
                    changed = changed + 1
                elseif s ~= nil then
                    mine[uid] = nil   -- (no plant loaded with a free tile beside it: by the Food store)
                    St.metrics.none = St.metrics.none + 1
                    changed = changed + 1
                end
            elseif ours and need ~= nil and need ~= "gone" and need ~= s.task then
                s.task = need   -- (the same plant needs other work now: a can came, a crop ripened; the block is written again)
                changed = changed + 1
            end
        elseif kind == "dropbox" then
            seen[uid] = true
            local box = B().storesOf(base, "dropbox")[1]
            local s = mine[uid]
            local face = box and { x = box.x, y = box.y, z = box.z or 0 } or nil
            if s == nil or s.job ~= p.work or face == nil or key(s.face) ~= key(face) then
                taken[uid] = nil
                local spot = face and St.besideSpot(base, face, taken) or nil
                if spot ~= nil then
                    mine[uid] = { job = p.work, stand = spot, face = face, untilH = math.huge }
                    taken[uid] = spot
                    St.metrics.picked = St.metrics.picked + 1
                    changed = changed + 1
                elseif s ~= nil then
                    mine[uid] = nil   -- (no free tile loaded beside it: by the box, as the layout puts them)
                    St.metrics.none = St.metrics.none + 1
                    changed = changed + 1
                end
            end
        end
    end
    for uid in pairs(mine) do
        if not seen[uid] then mine[uid] = nil changed = changed + 1 end   -- (not foraging now: their station goes)
    end
    if changed > 0 and R.shifts ~= nil then R.shifts.retagChanged(base) end
    return changed
end

return St
