-- The woodcutter fells real trees (docs/jobs-plan.md J5). With work you can see on (Residents_WorkActs) and a woodlot
-- marked at the base (BaseAreas.zonesOf(base, "woodlot")), a woodcutter at work picks a tree there (F.findTree: loaded,
-- size F.minSize or more, outdoors, not in someone else's safehouse, nobody else's, nearest the materials store first)
-- and goes through phases, kept here per worker (F.by[baseId][uid]; a restart finds a tree again):
--   chop    beside the tree, facing it. Each game minute they stand within F.reach of that tile playing the chop (F.swinging)
--           the tree takes one axe hit
--           on the server (Damage(TreeDamage x F.hitScale): Damage takes f x 0.05, so that's one swing of the axe they
--           hold). At 0 health the game topples it on every client and drops its wood round the stump (spike T1). What
--           lay on the 3 x 3 before the first hit is counted, so only what's new after the fall is theirs.
--   gather  beside the stump: after F.gatherMinutes the server takes those new things off the ground and they carry them
--           (memory.jimmyLoad = { [fullType] = n }).
--   stow    beside the materials store (or after F.stowMinutes on the way): the load goes into base.jobPile and on into
--           the store when it's loaded, as the job's output does. On the way they carry a log (F.carryOn: every client near
--           puts a Base.Log prop in their hand, FellingFx.lua), taken off when the stow ends however it ends (F.carryOff).
--   plant   with Jobs_ReplantTrees on: back at the stump, a young tree of the felled one's kind (F.saplingFor).
-- Then the next tree. Stations.lua asks F.station for the stand, the face and the task (the act DayActs plays), so the
-- layout sends them there and the work block carries it. While a felling is live (F.live) the hours still count but make
-- no logs (Manage.lua doWork): the logs are the tree's. With no woodlot, no tree loaded or work acts off, nothing here
-- runs and the woodcutter chops by the store, the logs from the hours, as before.
-- A tree outside the base's padded bounds (memory.jimmyBounds) is reached as an errand: jimmyJob, which lifts A-Life's
-- bounds for the walk (R.walk), owned here (F.errands) so R.sweepJob leaves it alone. Not R.onErrand: that sends the
-- retag into its errand branch, which drops the work block and stops writing where they're headed, and the phases move
-- them by that very target (the layout's spot).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Trees"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local F = R.felling or {}
R.felling = F
F.job = "woodcutter"
F.reach = 2              -- tiles from the stand tile's centre within which a hit lands (or a phase's wait counts)
F.hitScale = 20          -- Damage(f) takes f x 0.05: TreeDamage x 20 is one swing
F.defaultTreeDamage = 35 -- an axe's (vanilla Base.Axe), for a tool whose TreeDamage can't be read
F.maxHits = 60           -- a tree still standing after this many hits is given up (skipped)
F.minSize = 3            -- smaller trees give nothing (saplings)
F.scanMinutes = 10       -- a base's woodlots are scanned for trees at most this often
F.scanMax = 64           -- trees kept from a scan, the nearest the materials store
F.scanBudget = 400       -- woodlot tiles scanned a minute per base (four 40 x 40 woodlots: 16 minutes)
F.reachMinutes = 30      -- a stand not reached in this long: the tree is skipped ...
F.skipHours = 6          -- ... for this long
F.gatherMinutes = 3      -- beside the stump this long before the wood is picked up
F.plantMinutes = 2       -- beside the stump this long before the young tree goes in
F.stowMinutes = 60       -- on the way to the store this long: the load goes in anyway
F.idleMinutes = 10       -- not at work this long (an alert, a call, the tool gone): the felling ends
F.liveHours = 10 / 60    -- a felling this recent counts as live for the job's pay (the 10-minute tick's span)
F.soundTiles = 40        -- players this near hear the hits (and see the tree shudder)
F.carryTiles = 60        -- players this near are told the woodcutter carries a log (their copy of the body shows it)
F.saplingFallback = "e_virginiapine_1_0"   -- (spike T5: grows as the world's young pines do)
F.by = F.by or {}            -- baseId -> uid -> { phase, tree, stand, face, since, waited, near, hits, before, drops, sapling, idle }
F.scans = F.scans or {}      -- baseId -> { atH, trees = { { x, y, z } } }
F.skip = F.skip or {}        -- tree key -> world hours it may be tried again
F.errands = F.errands or {}  -- uid -> baseId: their jimmyJob is ours
F.liveAt = F.liveAt or {}    -- uid -> world hours of their last live felling minute
F.damageOf = F.damageOf or {}   -- tool fullType -> TreeDamage
F.metrics = F.metrics or { started = 0, hits = 0, felled = 0, gathered = 0, stowed = 0, planted = 0, refused = 0, skipped = 0,
    ended = 0, errands = 0, piled = 0 }

local function B() return J.BaseAreas end
local function Tr() return J.Trees end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function server() return type(isServer) == "function" and isServer() == true end
local function key(t) return math.floor(t.x) .. "," .. math.floor(t.y) .. "," .. math.floor(tonumber(t.z) or 0) end
local function tile(t) return { x = math.floor(t.x), y = math.floor(t.y), z = math.floor(tonumber(t.z) or 0) } end
local function cellNow()
    local ok, cell = pcall(getCell)
    return ok and cell or nil
end
local function squareAt(cell, t)
    local _, sq = J.call(cell, "getGridSquare", math.floor(t.x), math.floor(t.y), math.floor(tonumber(t.z) or 0))
    return sq
end

function F.replantOn() return J.opt("Jobs_ReplantTrees", false) == true end

-- Felling runs at this base: work acts on and a woodlot marked.
function F.on(base)
    return type(base) == "table" and R.workActsOn() and #B().zonesOf(base, "woodlot") > 0
end

function F.state(baseId, uid)
    local mine = F.by[baseId]
    return mine and mine[uid] or nil
end

-- Is this woodcutter felling for real now (or within F.liveHours)? The job's pay makes no logs for them then.
function F.live(baseId, uid, nowH)
    local s = F.state(baseId, uid)
    if s ~= nil and (s.idle or 0) == 0 then return true end
    local at = F.liveAt[uid]
    return at ~= nil and (tonumber(nowH) or J.worldHours()) - at <= F.liveHours
end

-- Their station for Stations.lua: { stand, face, task }, or nil (none: by the store).
function F.station(base, uid)
    local s = type(base) == "table" and F.state(base.id, uid) or nil
    if s == nil or (s.idle or 0) > 0 or s.stand == nil then return nil end
    return { stand = s.stand, face = s.face, task = s.phase }
end

-- ---------------------------------------------------------------- trees
-- A square in a safehouse that isn't the base's: one whose rectangle doesn't touch any of the base's areas.
function F.foreignSafehouse(base, sq)
    if SafeHouse == nil or SafeHouse.getSafeHouse == nil then return false end
    local ok, house = pcall(SafeHouse.getSafeHouse, sq)
    if not ok or house == nil then return false end
    local _, x = J.call(house, "getX")
    local _, y = J.call(house, "getY")
    local _, w = J.call(house, "getW")
    local _, h = J.call(house, "getH")
    x, y, w, h = tonumber((x)), tonumber((y)), tonumber((w)), tonumber((h))
    if x == nil or y == nil or w == nil or h == nil then return true end
    for _, a in ipairs(B().areasOf(base.id)) do
        if x <= a.x2 and x + w - 1 >= a.x1 and y <= a.y2 and y + h - 1 >= a.y1 then return false end
    end
    return true
end

-- The tree on this tile if a woodcutter may fell it, else nil and why.
function F.treeOk(base, cell, t)
    local sq = squareAt(cell, t)
    if sq == nil then return nil, "not loaded" end
    local _, tree = J.call(sq, "getTree")
    if tree == nil then return nil, "no tree" end
    local _, size = J.call(tree, "getSize")
    if (tonumber((size)) or 0) < F.minSize then return nil, "too small" end
    local _, outside = J.call(sq, "isOutside")
    if outside ~= true then return nil, "indoors" end
    if F.foreignSafehouse(base, sq) then return nil, "safehouse" end
    return tree, sq
end

-- Where trees are measured from: the first materials store, else the base's site.
local function origin(base)
    local st = B().materialStores(base)[1]
    if type(st) == "table" then return st.x, st.y end
    local site = R.site and R.site(base) or nil
    return site and tonumber(site.x) or 0, site and tonumber(site.y) or 0
end

-- The base's ground-floor woodlots, scanned a few tiles a minute (F.scanBudget): a scan in progress (scan.pending) goes
-- on from where it stopped, and when it's through the trees found, nearest the store first (at most F.scanMax), replace
-- the old list. Returns true once a scan is finished.
function F.scanStep(base, cell, nowH, budget)
    local scan = F.scans[base.id] or { trees = {} }
    F.scans[base.id] = scan
    local p = scan.pending
    if p == nil then
        p = { zi = 1, found = {} }
        scan.pending = p
    end
    local zones = {}
    for _, z in ipairs(B().zonesOf(base, "woodlot")) do if math.floor(tonumber(z.z) or 0) == 0 then zones[#zones + 1] = z end end
    local ox, oy = origin(base)
    local left = budget or F.scanBudget
    while left > 0 and p.zi <= #zones do
        local z = zones[p.zi]
        if p.x == nil then p.x, p.y = z.x1, z.y1 end
        local t = { x = p.x, y = p.y, z = 0 }
        if F.treeOk(base, cell, t) ~= nil then
            t.d = (t.x - ox) ^ 2 + (t.y - oy) ^ 2
            p.found[#p.found + 1] = t
        end
        left = left - 1
        p.y = p.y + 1
        if p.y > z.y2 then p.x, p.y = p.x + 1, z.y1 end
        if p.x > z.x2 then p.zi, p.x, p.y = p.zi + 1, nil, nil end
    end
    scan.stepAt = nowH
    if p.zi <= #zones then return false end
    local found = p.found
    -- (ties broken by the tile: the game's sort doesn't keep equal items in order)
    table.sort(found, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        if a.x ~= b.x then return a.x < b.x end
        return a.y < b.y
    end)
    local trees = {}
    for i = 1, math.min(#found, F.scanMax) do trees[i] = { x = found[i].x, y = found[i].y, z = 0 } end
    scan.trees, scan.full, scan.atH, scan.pending = trees, #found <= F.scanMax, nowH, nil
    return true
end

-- A whole scan now (tests, the Release check's reading).
function F.scan(base, cell, nowH)
    if F.scans[base.id] then F.scans[base.id].pending = nil end
    F.scanStep(base, cell, nowH, math.huge)
    return F.scans[base.id].trees
end

-- Has the base's woodlot been looked over and no tree is left to fell (a whole scan, every tree on it felled, someone
-- else's or skipped for now)? Nobody felling there either. false while it can't tell (no scan, or one under way).
function F.noTrees(base, nowH)
    if type(base) ~= "table" or not F.on(base) then return false end
    for _, s in pairs(F.by[base.id] or {}) do if s ~= nil then return false end end
    local scan = F.scans[base.id]
    if scan == nil or not scan.full or scan.pending ~= nil then return false end
    nowH = tonumber(nowH) or J.worldHours()
    local claims = F.claims()
    for _, t in ipairs(scan.trees or {}) do
        local k = key(t)
        if claims[k] == nil and not ((F.skip[k] or -math.huge) > nowH) then return false end
    end
    return true
end

-- Trees claimed by woodcutters (any base): tree key -> uid.
function F.claims()
    local out = {}
    for _, mine in pairs(F.by) do
        for uid, s in pairs(mine) do if s.tree ~= nil then out[key(s.tree)] = uid end end
    end
    return out
end

-- The tree for uid: the nearest the store of the scan's that is still fellable, nobody else's and not skipped. nil: none.
-- A rescan once the list is F.scanMinutes old, except while every tree on a complete list is someone's or skipped (a
-- rescan would find the same ones; after F.skipHours it runs anyway, for trees that grew). One scan step a minute.
function F.rescanDue(scan, claims, uid, nowH)
    if scan == nil or scan.atH == nil then return true end
    local age = nowH - scan.atH
    if age < 0 or age >= F.skipHours then return true end
    if age < F.scanMinutes / 60 then return false end
    if not scan.full then return true end
    for _, t in ipairs(scan.trees) do
        local k = key(t)
        if (claims[k] == nil or claims[k] == uid) and not ((F.skip[k] or -math.huge) > nowH) then return true end
    end
    return false
end

function F.findTree(base, uid, cell, nowH)
    local scan = F.scans[base.id]
    local claims = F.claims()
    if scan == nil or scan.pending ~= nil or F.rescanDue(scan, claims, uid, nowH) then
        if scan == nil or scan.stepAt ~= nowH then F.scanStep(base, cell, nowH) end
        scan = F.scans[base.id]
    end
    for _, t in ipairs(scan.trees) do
        local k = key(t)
        if (claims[k] == nil or claims[k] == uid) and not ((F.skip[k] or -math.huge) > nowH) then
            local tree = F.treeOk(base, cell, t)
            if tree ~= nil then return t, tree end
        end
    end
    return nil
end

-- Stands other workers have at this base (Stations' and other fellers'): key -> tile, to stay off them.
function F.taken(base, uid)
    local out = {}
    local St = R.stations
    for u, s in pairs(St and St.by[base.id] or {}) do if u ~= uid and s.stand ~= nil then out[u] = s.stand end end
    for u, s in pairs(F.by[base.id] or {}) do if u ~= uid and s.stand ~= nil then out["f:" .. tostring(u)] = s.stand end end
    return out
end

-- A free tile beside t to stand on (Stations' St.besideSpot), or nil.
function F.standBeside(base, uid, t)
    local St = R.stations
    if St == nil then return nil end
    return St.besideSpot(base, tile(t), F.taken(base, uid))
end

-- The TreeDamage of a tool type (read once off a fresh item, else its script), else F.defaultTreeDamage.
function F.treeDamage(fullType)
    if type(fullType) ~= "string" then return F.defaultTreeDamage end
    if F.damageOf[fullType] ~= nil then return F.damageOf[fullType] end
    local v
    if type(instanceItem) == "function" then
        local ok, item = pcall(instanceItem, fullType)
        if ok and item ~= nil then
            local _, d = J.call(item, "getTreeDamage")
            v = tonumber((d))
        end
    end
    if v == nil or v <= 0 then
        local okSm, sm = pcall(getScriptManager)
        local _, script = J.call(okSm and sm or nil, "FindItem", fullType)
        local _, d = J.call(script, "getTreeDamage")
        v = tonumber((d))
    end
    if v == nil or v <= 0 then v = F.defaultTreeDamage end
    F.damageOf[fullType] = v
    return v
end

-- A young tree of the felled one's kind: its sprite's last number made 0 ("e_americanholly_1_3" -> "e_americanholly_1_0")
-- when that sprite exists, else a young pine.
function F.saplingFor(spriteName)
    local stem = type(spriteName) == "string" and string.match(spriteName, "^(.+)_%d+$") or nil
    local young = stem and (stem .. "_0") or nil
    if young ~= nil and Tr().spriteExists(young) then return young end
    return F.saplingFallback
end

-- ---------------------------------------------------------------- the worker
-- Within F.reach of the stand tile's centre, on its floor?
function F.near(record, t)
    if t == nil then return false end
    local x, y, z = R.livePosition(record)
    if x == nil then return false end
    if math.floor(tonumber(z) or 0) ~= math.floor(tonumber(t.z) or 0) then return false end
    return (x - (math.floor(t.x) + 0.5)) ^ 2 + (y - (math.floor(t.y) + 0.5)) ^ 2 <= F.reach * F.reach
end

-- The tool's type they work with (Tools.lua), or nil: none needed.
function F.toolType(record)
    local held = R.tools and R.tools.held(record) or nil
    return held ~= nil and held.job == F.job and held.type or nil
end

-- At work now: the layout sets them to the woodcutter's job, the work block would play (WorkActs' rule), and they hold
-- an axe when the job needs one.
function F.working(base, record, p, nowH)
    if type(p) ~= "table" or p.work ~= F.job then return false end
    local WA = R.workActs
    if WA == nil or WA.eligible(base, record, p, nowH) ~= "work" then return false end
    -- (with the day plan on, its block decides: a meal inside a Work shift is eaten on the same tile, and no hit lands then.
    -- No block at all is a woodcutter with no tree yet: the plan writes their work block only once they're felling one,
    -- Manage.lua M.workReady, so they may start; the hits still wait for the chop, F.swinging)
    if R.dayPlanOn() then
        local day = R.liveDay(record, nowH)
        if type(day) == "table" and day.act ~= "work" then return false end
        -- (only on the schedule does the plan write a Work shift's block; by tiredness it writes none for a job holder, so
        -- there no block means no felling, and the logs come from the hours)
        if type(day) ~= "table" and not R.scheduleOn(base) then return false end
    end
    local T = R.tools
    if T ~= nil and T.tagOf(F.job) ~= nil then
        local held = T.held(record)
        if held == nil or held.job ~= F.job or (tonumber(held.condition) or 0) <= 0 then return false end
    end
    return true
end

-- Are they playing the chop now (Acts.lua A.stepOf: in multiplayer as their owner last said)? Without the acts service,
-- nothing to ask: true.
function F.swinging(record)
    local A = J.Acts
    if A == nil or type(A.stepOf) ~= "function" then return true end
    return A.stepOf(record.uid) == "chop"
end

-- ---------------------------------------------------------------- the load
function F.loadOf(record)
    local m = type(record) == "table" and record.memory or nil
    local load = type(m) == "table" and type(m.jimmyLoad) == "table" and m.jimmyLoad or nil
    if load == nil then return nil end
    for _, n in pairs(load) do if (tonumber(n) or 0) > 0 then return load end end
    return nil
end

local function writeLoad(record, load)
    local reg = actors()
    if reg == nil or type(reg.update) ~= "function" or record == nil then return false end
    return reg.update(record.uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        r.memory.jimmyLoad = load or nil
    end) ~= nil
end

local function fresh(record) return (actors() and actors().read(record.uid)) or nil end

-- Counts into the base's job pile, and on into the materials stores that are loaded (Manage.lua M.flushPile), nearest
-- `from` ({ x, y, z }: where they put it down) first when given.
function F.toPile(base, counts, from)
    base.jobPile = type(base.jobPile) == "table" and base.jobPile or {}
    local n = 0
    for t, k in pairs(counts or {}) do
        k = math.floor(tonumber(k) or 0)
        if k > 0 then base.jobPile[t] = (base.jobPile[t] or 0) + k n = n + k end
    end
    local M = R.manage
    if n > 0 and M ~= nil and type(M.flushPile) == "function" then
        local containers = type(from) == "table" and type(M.materialContainers) == "function" and M.materialContainers(base, from.x, from.y, from.z) or nil
        M.flushPile(base, containers)
    end
    F.metrics.piled = F.metrics.piled + n
    return n
end

-- What they carry added to (the record written, once more on a fresh copy if A-Life moved it on). true when written.
function F.addLoad(record, taken)
    for _ = 1, 2 do
        if record == nil then return false end
        local load = {}
        for t, n in pairs(F.loadOf(record) or {}) do load[t] = n end
        for t, n in pairs(taken) do load[t] = (load[t] or 0) + n end
        if writeLoad(record, load) then return true end
        record = fresh(record)
    end
    return false
end

-- What they carry goes into the pile (and the store): stowed, or they died, left, went on a mission or stopped. The
-- record is cleared first, so nothing is counted twice. Returns the load, or nil (none, or the write lost twice).
function F.unload(base, record, from)
    for _ = 1, 2 do
        local load = F.loadOf(record)
        if load == nil then return nil end
        if writeLoad(record, false) then
            F.toPile(base, load, from)
            return load
        end
        record = fresh(record)
    end
    return nil
end

-- ---------------------------------------------------------------- effects
-- A command to the online players within tiles of x, y (every one with tiles nil), and to also (a player) when it isn't
-- one of them. Returns how many were sent it.
function F.sendNear(command, args, x, y, tiles, also)
    if type(getOnlinePlayers) ~= "function" or type(sendServerCommand) ~= "function" then return 0 end
    local ok, players = pcall(getOnlinePlayers)
    local _, n = J.call(ok and players or nil, "size")
    local sent = 0
    for i = 0, (tonumber((n)) or 0) - 1 do
        local _, p = J.call(players, "get", i)
        local near = tiles == nil
        if not near then
            local _, px = J.call(p, "getX")
            local _, py = J.call(p, "getY")
            px, py = tonumber((px)), tonumber((py))
            near = px ~= nil and py ~= nil and (px - x) ^ 2 + (py - y) ^ 2 <= tiles * tiles
        end
        if near then
            pcall(sendServerCommand, p, J.MODULE, command, args)
            sent = sent + 1
            if p == also then also = nil end
        end
    end
    if also ~= nil then
        pcall(sendServerCommand, also, J.MODULE, command, args)
        sent = sent + 1
    end
    return sent
end

-- Here in single player (FellingFx.lua is loaded with the world).
local function fxHere(fn, args)
    local FX = J.FellingFx
    if FX ~= nil and type(FX[fn]) == "function" then pcall(FX[fn], args) end
    return 0
end

-- The chop's sound from the woodcutter for the players near, and the tree's shudder (with the game's one chopping noise)
-- on the machine running them, which gets it wherever it is (a client's FellingFx.lua); here in single player.
function F.effects(record, t, fell)
    local args = { uid = record.uid, x = math.floor(t.x), y = math.floor(t.y), z = math.floor(tonumber(t.z) or 0), fell = fell or nil }
    if not server() then return fxHere("play", args) end
    local Acts = J.Acts
    local owner = Acts ~= nil and type(Acts.ownerOf) == "function" and Acts.ownerOf(record.uid) or nil
    return F.sendNear("felling_hit", args, args.x, args.y, F.soundTiles, owner)
end

-- The log in their hands on the way to the store: told to the players near every game minute of the walk (late comers,
-- and each client's hold lapses without it). Returns how many were sent it.
function F.carryOn(s, record)
    s.carrying = true
    local args = { uid = record.uid, on = true }
    if not server() then return fxHere("carry", args) end
    local x, y = R.livePosition(record)
    if x == nil then return 0 end
    return F.sendNear("felling_carry", args, x, y, F.carryTiles)
end

-- ... and off, to everyone (they may have walked off since), once.
function F.carryOff(s, uid)
    if type(s) ~= "table" or not s.carrying then return 0 end
    s.carrying = nil
    local args = { uid = uid, on = false }
    if not server() then return fxHere("carry", args) end
    return F.sendNear("felling_carry", args)
end

-- ---------------------------------------------------------------- phases
local function nameOf(record) return J.nameOf(record, tostring(record.uid)) end
local function at(t) return string.format("%d,%d,%d", math.floor(t.x), math.floor(t.y), math.floor(tonumber(t.z) or 0)) end

function F.finish(base, uid, why)
    local mine = F.by[base.id]
    if mine ~= nil and mine[uid] ~= nil then
        F.carryOff(mine[uid], uid)
        mine[uid] = nil
        F.metrics.ended = F.metrics.ended + 1
    end
end

-- A felling starts: the tree, and a free tile beside it. nil: no tree (or none they can stand by; that one is skipped).
function F.start(base, record, cell, nowH)
    local t, tree = F.findTree(base, record.uid, cell, nowH)
    if t == nil then return nil end
    local stand = F.standBeside(base, record.uid, t)
    if stand == nil then
        F.skip[key(t)] = nowH + F.skipHours
        F.metrics.skipped = F.metrics.skipped + 1
        return nil
    end
    local s = { phase = "chop", tree = { x = t.x, y = t.y, z = t.z, sprite = Tr().spriteName(tree) }, stand = stand, face = tile(t),
        since = nowH, waited = 0, near = 0, hits = 0, idle = 0 }
    F.by[base.id][record.uid] = s
    F.metrics.started = F.metrics.started + 1
    return s
end

-- Waiting at a phase's stand: true once there (counted), false on the way; a stand not reached in F.reachMinutes ends it.
local function arrived(base, record, s, nowH, skipTree)
    if F.near(record, s.stand) then
        s.waited = 0
        return true
    end
    s.waited = (s.waited or 0) + 1
    if s.waited >= F.reachMinutes then
        if skipTree then
            F.skip[key(s.tree)] = nowH + F.skipHours
            F.metrics.skipped = F.metrics.skipped + 1
            J.log(string.format("residents: %s couldn't reach the tree at %s (%s): skipped for %d h", nameOf(record), at(s.tree), tostring(base.id), F.skipHours))
        end
        F.finish(base, record.uid, "unreachable")
    end
    return false
end

-- On to the next phase, with its stand. false: no tile to stand on for it (the plant then doesn't happen).
local function toPhase(base, record, s, phase, standOn, nowH)
    local stand
    if phase == "stow" then   -- (the materials store nearest the tree)
        local tree = type(s.tree) == "table" and s.tree or {}
        local st = B().materialStores(base, tree.x, tree.y, tree.z)[1]
        if st == nil then return false end
        stand = F.standBeside(base, record.uid, st) or { x = math.floor(st.x) + 1, y = math.floor(st.y), z = math.floor(tonumber(st.z) or 0) }
        standOn = st
    else
        stand = F.standBeside(base, record.uid, standOn)
        if stand == nil and phase == "gather" then stand = s.stand end   -- (where they chopped: beside the stump too)
    end
    if stand == nil then return false end
    s.phase, s.since, s.waited, s.near = phase, nowH, 0, 0
    s.face, s.stand = tile(standOn), stand
    return true
end

local function around(cell, t) return Tr().groundCounts(cell, t.x, t.y, t.z, Tr().dropTypes) end

-- The tree is down: what's new of its wood round the stump is theirs, the gather phase next.
local function felled(base, record, s, cell, nowH)
    s.drops = Tr().diff(around(cell, s.tree), s.before)
    s.sapling = F.saplingFor(s.tree.sprite)
    F.metrics.felled = F.metrics.felled + 1
    J.log(string.format("residents: %s felled a %s at %s for %s (%d hits)", nameOf(record), tostring(s.tree.sprite), at(s.tree), tostring(base.id), s.hits))
    toPhase(base, record, s, "gather", s.tree, nowH)
end

function F.chop(base, record, s, cell, nowH)
    local sq = squareAt(cell, s.tree)
    if sq == nil then return F.finish(base, record.uid, "unloaded") end
    local _, tree = J.call(sq, "getTree")
    if tree == nil then
        -- (down after our hits, though the killing hit didn't read as gone: theirs to gather; with none, someone else's)
        if s.hits > 0 and s.before ~= nil then return felled(base, record, s, cell, nowH) end
        return F.finish(base, record.uid, "gone")
    end
    if not arrived(base, record, s, nowH, true) then return end
    -- (a hit is a swing they're seen to make: standing by the tree between acts, walking up to it, no axe shown, it holds.
    -- Beside it with no chop for F.reachMinutes, something keeps the act from playing: the felling ends, the tree freed)
    if not F.swinging(record) then
        s.still = (s.still or 0) + 1
        if s.still >= F.reachMinutes then F.finish(base, record.uid, "not chopping") end
        return
    end
    s.still = 0
    if s.before == nil then s.before = around(cell, s.tree) end
    J.call(tree, "Damage", F.treeDamage(F.toolType(record)) * F.hitScale)
    s.hits = s.hits + 1
    F.metrics.hits = F.metrics.hits + 1
    local fell = Tr().gone(tree)
    F.effects(record, s.tree, fell)
    if not fell then
        if s.hits >= F.maxHits then
            F.skip[key(s.tree)] = nowH + F.skipHours
            F.metrics.skipped = F.metrics.skipped + 1
            F.finish(base, record.uid, "won't fall")
        end
        return
    end
    felled(base, record, s, cell, nowH)
end

function F.gather(base, record, s, cell, nowH)
    if squareAt(cell, s.tree) == nil then return F.finish(base, record.uid, "unloaded") end
    if not arrived(base, record, s, nowH, false) then return end
    s.near = s.near + 1
    if s.near < F.gatherMinutes then return end
    -- (no more of a type than is still new: a player who picked some up meanwhile leaves their older ones on the ground)
    local now, want = around(cell, s.tree), {}
    for t, n in pairs(s.drops or {}) do want[t] = math.min(n, math.max(0, (now[t] or 0) - ((s.before or {})[t] or 0))) end
    local taken = Tr().takeGround(cell, s.tree.x, s.tree.y, s.tree.z, want)
    local any = not J.isEmpty(taken)
    if any and not F.addLoad(record, taken) then F.toPile(base, taken) any = false end   -- (A-Life kept the record: straight in)
    F.metrics.gathered = F.metrics.gathered + 1
    J.log(string.format("residents: %s gathered %s at %s", nameOf(record), Tr().describe(taken), at(s.tree)))
    if any and #B().materialStores(base) > 0 and toPhase(base, record, s, "stow", nil, nowH) then
        F.carryOn(s, record)
        return
    end
    if any then F.unload(base, fresh(record) or record) end   -- (no materials store to walk to: into the pile)
    F.afterStow(base, record, s, nowH)
end

function F.afterStow(base, record, s, nowH)
    if F.replantOn() and s.sapling ~= nil and toPhase(base, record, s, "plant", s.tree, nowH) then return end
    F.finish(base, record.uid, "done")   -- (replanting off, or no free tile beside the stump to plant from)
end

function F.stow(base, record, s, cell, nowH)
    if not F.near(record, s.stand) and (nowH - s.since) * 60 < F.stowMinutes then return F.carryOn(s, record) end
    local load = F.unload(base, fresh(record) or record, s.face)   -- (into the store they walked to first: s.face is its tile)
    if load == nil and F.loadOf(fresh(record) or record) ~= nil then return F.carryOn(s, record) end   -- (A-Life holds the record: next minute)
    F.carryOff(s, record.uid)
    F.metrics.stowed = F.metrics.stowed + 1
    J.log(string.format("residents: %s stowed %s in the materials store at %s", nameOf(record), Tr().describe(load), tostring(base.id)))
    F.afterStow(base, record, s, nowH)
end

function F.plant(base, record, s, cell, nowH)
    if not arrived(base, record, s, nowH, false) then return end
    s.near = s.near + 1
    if s.near < F.plantMinutes then return end
    local sq = squareAt(cell, s.tree)
    local why = Tr().blocker(sq)
    local tree
    if why == nil then
        local reason
        tree, reason = Tr().plant(sq, s.sapling)
        if tree == nil then why = tostring(reason) end
    end
    if why ~= nil then
        F.metrics.refused = F.metrics.refused + 1
        J.log(string.format("residents: %s didn't plant at %s: %s", nameOf(record), at(s.tree), why))
    else
        F.metrics.planted = F.metrics.planted + 1
        J.log(string.format("residents: %s planted %s at %s", nameOf(record), tostring(s.sapling), at(s.tree)))
    end
    F.finish(base, record.uid, "planted")
end

F.phases = { chop = F.chop, gather = F.gather, stow = F.stow, plant = F.plant }

-- Loads with no felling behind them (after a restart, the job changed, the felling ended): into the pile. records: the
-- base's people as read this minute (nil: read them); nothing at all unless one of them holds a load.
function F.settleLoads(base, records)
    records = records or R.residents(base.id)
    local any = false
    for _, record in ipairs(records) do if F.loadOf(record) ~= nil then any = true break end end
    if not any then return 0 end
    local n = 0
    for _, record in ipairs(records) do
        local s = F.state(base.id, record.uid)
        if F.loadOf(record) ~= nil and (s == nil or s.phase ~= "stow") and F.unload(base, record) ~= nil then n = n + 1 end
    end
    return n
end

-- One base, one game minute (R.tick, before the stations). Returns how many are felling, and the layout it read (nil when
-- felling is off here), which the stations reuse this minute: nothing here changes it.
function F.tick(base, nowH)
    if type(base) ~= "table" then return 0 end
    nowH = nowH or J.worldHours()
    if not F.on(base) then
        for uid, s in pairs(F.by[base.id] or {}) do F.carryOff(s, uid) end
        F.by[base.id] = nil
        F.settleLoads(base)
        return 0, nil
    end
    local mine = F.by[base.id] or {}
    F.by[base.id] = mine
    local cell = cellNow()
    local home = R.atHome(base.id)
    local lay = R.layout(base, home)
    local seen, live = {}, 0
    for _, r in ipairs(home) do
        local p = lay[r.uid]
        if p ~= nil and p.work == F.job then
            seen[r.uid] = true
            local s = mine[r.uid]
            if F.working(base, r, p, nowH) then
                if s == nil and cell ~= nil then s = F.start(base, r, cell, nowH) end
                if s ~= nil then
                    s.idle = 0
                    F.phases[s.phase](base, r, s, cell, nowH)
                    F.liveAt[r.uid] = nowH
                    live = live + 1
                end
            elseif s ~= nil then
                F.carryOff(s, r.uid)   -- (back at work mid-stow, F.stow gives it back)
                s.idle = (s.idle or 0) + 1
                if s.idle >= F.idleMinutes then F.finish(base, r.uid, "stopped") end
            end
        end
    end
    for uid in pairs(mine) do if not seen[uid] then F.finish(base, uid, "not working") end end
    F.settleLoads(base, home)
    return live, lay
end

-- ---------------------------------------------------------------- the errand out
-- Is tile t outside their padded base bounds (memory.jimmyBounds, the retag's)?
function F.outside(memory, t)
    local b = type(memory) == "table" and memory.jimmyBounds or nil
    if type(b) ~= "table" or type(t) ~= "table" then return false end
    return t.x < b.x1 or t.x > b.x2 or t.y < b.y1 or t.y > b.y2
end

local function writeErrand(record, on)
    local reg = actors()
    if reg == nil or type(reg.update) ~= "function" then return false end
    return reg.update(record.uid, record.revision, function(r)
        if on then
            r.memory.jimmyJob, r.memory.garrisonBounds = true, nil
        elseif r.memory.jimmyJob == true then
            r.memory.jimmyJob = nil
        end
    end) ~= nil
end

-- One base, one game minute, after the work blocks: a felling whose stand is outside the bounds is an errand (jimmyJob,
-- bounds lifted; again after a retag put the bounds back), ended once they're back inside or not felling. Someone else's
-- errand (a weapon fetch, a body) is never touched. Returns how many records were written.
function F.errandTick(base)
    if type(base) ~= "table" then return 0 end
    local n, here = 0, {}
    for _, r in ipairs(R.atHome(base.id)) do
        here[r.uid] = true
        local m = r.memory
        local s = F.state(base.id, r.uid)
        local ours = F.errands[r.uid] ~= nil
        local want = s ~= nil and (s.idle or 0) == 0 and F.outside(m, s.stand)
        if want then
            if (m.jimmyJob == nil or (ours and m.garrisonBounds ~= nil)) and writeErrand(r, true) then
                n = n + 1
                if not ours then F.metrics.errands = F.metrics.errands + 1 end
                F.errands[r.uid] = base.id
            end
        elseif ours then
            local x, y = R.livePosition(r)
            local inside = x ~= nil and not F.outside(m, { x = math.floor(x), y = math.floor(y) })
            if (s == nil or (s.idle or 0) > 0 or inside) and writeErrand(r, false) then
                n = n + 1
                F.errands[r.uid] = nil
            end
        end
    end
    for uid, baseId in pairs(F.errands) do if baseId == base.id and not here[uid] then F.errands[uid] = nil end end
    return n
end

-- ---------------------------------------------------------------- death
function F.onDeath(e)
    local record = type(e) == "table" and e.actor or nil
    local resident = R.residentOf(record)
    if resident == nil then return nil end
    F.errands[record.uid], F.liveAt[record.uid] = nil, nil
    local base = B().base(resident.baseId)
    if base == nil then return nil end
    F.finish(base, record.uid, "died")
    local now = fresh(record)
    if F.loadOf(now or record) == nil then return nil end
    local load = F.unload(base, now or record)
    if load ~= nil then return load end
    -- (the record gone or moved on under the death: the wood still goes in, from what they carried; a dead record is
    -- never settled again, so it isn't counted twice)
    load = F.loadOf(now or record)
    F.toPile(base, load)
    return load
end
J.on("actorDied", function(e) pcall(F.onDeath, e) end)

return F
