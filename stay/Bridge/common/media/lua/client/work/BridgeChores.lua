-- Home chores brain. Policy only: every action starts an existing owner
-- (BridgeTask, BridgeShower, BridgeExercise) and movement reuses
-- Bridge.target / BridgeMove. No second walker, timer, or state machine for a
-- job that already owns one.

BridgeChores = BridgeChores or {}
BridgeChores.info = "idle"

local FLOOR = 60
local SCAN_CHUNK = 8
local SCAN_BUDGET = 8
local TTL_OCCUPIED_MS = 45 * 1000
local TTL_EMPTY_MS = 30 * 1000
local TTL_DOOR_EMPTY_MS = 5 * 1000
local DECISION_GAP = 1 * FLOOR
local IDLE_GAP = 75 * FLOOR
local ROAM_DWELL_MIN = 30 * FLOOR
local ROAM_DWELL_MAX = 100 * FLOOR
local ROAM_SCENE_DWELL_MIN = 12 * FLOOR
local ROAM_SCENE_DWELL_MAX = 20 * FLOOR
local ROAM_STOPS_MIN = 2
local ROAM_STOPS_MAX = 4

local function randRange(lo, hi)
    lo, hi = math.floor(lo), math.floor(hi)
    if hi <= lo then return lo end
    return lo + ZombRand(hi - lo + 1)
end

local function roamDwell()
    return randRange(ROAM_DWELL_MIN, ROAM_DWELL_MAX)
end

local function roamSceneDwell()
    return randRange(ROAM_SCENE_DWELL_MIN, ROAM_SCENE_DWELL_MAX)
end

local function roamStopCount()
    return randRange(ROAM_STOPS_MIN, ROAM_STOPS_MAX)
end
local SIT_DWELL = 120 * FLOOR
local RESUME_HOME_DELAY = 7 * FLOOR
local STUCK = 120 * FLOOR
local START_FAIL = 3 * 60 * FLOOR
local START_FAIL_CAP = 2 * 60 * 60 * FLOOR
local BLACKLIST = 45 * 60 * FLOOR
local WASH_MIN_DIRTY = 2

local ROWS = {
    tend = { kind = "tendCrops", group = "gardening", flag = "TEND_ENABLED", cooldownH = 0.5, weight = 6 },
    harvest = { kind = "harvestCrops", group = "gardening", flag = "HARVESTING_ENABLED", cooldownH = 0.5, weight = 5 },
    animals = { group = "animals", cooldownH = 0.75, weight = 8, dynamic = true },
    troughs = { kind = "fillTroughs", group = "animals", flag = "TROUGHS_ENABLED", cooldownH = 0.5, weight = 7 },
    clean = { kind = "cleanUp", group = "cleanUp", flag = "CLEANING_ENABLED", cooldownH = 2, weight = 4 },
    yard = { kind = "clearPlants", group = "clearPlants", flag = "CLEARING_ENABLED", cooldownH = 2, weight = 2 },
    chop = { kind = "chopTree", group = "chopTree", flag = "TREECUTTING_ENABLED", cooldownH = 4, weight = 2 },
    deposit = { kind = "deposit", flag = "DEPOSIT_ENABLED", cooldownH = 1 },
    closeWindows = { kind = "closeWindows", group = "doors", flag = "WINDOWS_ENABLED", cooldownH = 1, weight = 1 },
    closeCurtains = { kind = "closeCurtains", group = "doors", flag = "CURTAINS_ENABLED", cooldownH = 1, weight = 1 },
    lightsOn = { kind = "lightsOn", group = "lights", flag = "LIGHTS_ENABLED", cooldownH = 12, weight = 3, onDemand = true },
    lightsOff = { kind = "lightsOff", group = "lights", flag = "LIGHTS_ENABLED", cooldownH = 12, weight = 3, onDemand = true },
    corpses = { kind = "moveCorpses", group = "moveCorpses", flag = "MOVE_CORPSES_ENABLED", cooldownH = 1, weight = 2 },
    wash = { idle = true, cooldownH = 1 },
    shower = { idle = true, cooldownH = 24 },
    bath = { idle = true, cooldownH = 24 },
    exercise = { idle = true, cooldownH = 2 },
    sit = { idle = true, cooldownH = 0.33 },
    read = { idle = true, cooldownH = 0.75 },
    brush = { idle = true, cooldownH = 12 },
    smoke = { idle = true, cooldownH = 3 },
    roam = { idle = true, cooldownH = 0 },
}

local SCAN_ROWS = { "animals", "troughs", "tend", "harvest", "clean", "yard", "chop", "closeWindows", "closeCurtains", "corpses" }

local ON_DEMAND = { closeWindows = true, lightsOn = true, lightsOff = true }

local function inWindow(id, hour)
    local from, to = BridgeData.lightWindowOf(Bridge.store, id)
    if from == nil or to == nil then return true end
    if from == to then return false end
    if from < to then return hour >= from and hour < to end
    return hour >= from or hour < to
end

local function hourOfDay()
    local h = nil
    pcall(function() h = getGameTime():getHour() end)
    h = tonumber(h)
    if h == nil then return nil end
    return math.floor(h)
end

local S = {
    scan = {},
    plans = {},
    planKey = nil,
    homeKey = nil,
    links = nil,
    linkKey = nil,
    stair = {},
    scanRow = 0,
    scanCount = 0,
    running = nil,
    waiting = nil,
    cooldown = {},
    retry = {},
    fails = {},
    blacklist = {},
    lastRow = nil,
    lastNeed = 0,
    lastIdle = nil,
    lastSeat = nil,
      nextDecisionAt = 0,
      nextIdleAt = 0,
      idleAllowedAt = 0,
      anchorRetryAt = 0,
      scanBootDone = false,
      forceRoam = false,
    armed = false,
    playerBusyUntil = 0,
    scanReady = false,
    seatReady = false,
    seatChunks = {},
    anchorChunks = {},
    seatCursor = 0,
    seatOrder = nil,
    seatOrderKey = nil,
    seatDirty = {},
    seatNextRefresh = 0,
    stopPending = nil,
    lastZ = nil,
    lastZAt = nil,
    danger = false,
    dangerTick = 0,
    closeAt = 0,
    diagAt = 0,
    statusCache = {},
    seatKey = nil,
    seatAt = 0,
    seatList = nil,
    showerKey = nil,
    showerAt = 0,
    showerObj = nil,
    showerSq = nil,
    bathKey = nil,
    bathAt = 0,
    bathObj = nil,
    bathTub = nil,
    bathSq = nil,
    bathFacing = nil,
}

local function log(text)
    if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeChores] " .. tostring(text)) end
end

function BridgeChores.arm()
    if S.armed then return end
    S.armed = true
    S.resumeHomeAt = nil
    S.scanBootDone = false
    S.scanReady = false
    S.seatReady = false
    S.seatChunks = {}
    S.anchorChunks = {}
    S.seatCursor = 0
    S.seatOrder = nil
    S.seatOrderKey = nil
    S.seatDirty = {}
    S.seatNextRefresh = 0
    S.stopPending = nil
    S.lastIdle = nil
    S.idleAllowedAt = (Bridge.time or 0) + 2 * FLOOR
    S.nextDecisionAt = 0
    S.nextIdleAt = 0
end

function BridgeChores.disarm()
    S.armed = false
    S.resumeHomeAt = nil
end

local MANUAL_STOP_HOURS = 3
local MANUAL_HOLD_HOURS = 0.75
local MANUAL_HOLD_TIME = MANUAL_HOLD_HOURS * 60 * 60 * FLOOR
local ABORT_RETRY_HOURS = 0.25
local ANCHOR_RETRY_HOURS = 0.25
local ANCHOR_RETRY_TIME = ANCHOR_RETRY_HOURS * 60 * 60 * FLOOR

local function nowH()
    local h = nil
    pcall(function() h = getGameTime():getWorldAgeHours() end)
    h = tonumber(h)
    if h == nil then return (Bridge.time or 0) / (3600 * FLOOR) end
    return h
end

local function ticksToHours(t)
    return (tonumber(t) or 0) / (3600 * FLOOR)
end
local KIND_ROW = {
    tendCrops = "tend", harvestCrops = "harvest",
    tendAnimals = "animals", animalCare = "animals", petAnimals = "animals",
    fillTroughs = "troughs", cleanUp = "clean", clearPlants = "yard",
    chopTree = "chop", deposit = "deposit", shower = "shower", bath = "bath", exercise = "exercise",
    wash = "wash", sit = "sit", roam = "roam", read = "read", brushTeeth = "brush", smoke = "smoke",
    closeWindows = "closeWindows", closeCurtains = "closeCurtains",
    lightsOn = "lightsOn", lightsOff = "lightsOff",
}

function BridgeChores.noteManualStop(kind)
    local id = KIND_ROW[kind]
    if id == nil then return end
    Bridge.noteEvent("chore_stop", tostring(id))
    local now = Bridge.time or 0
    local nowHrs = nowH()
    S.manualHoldUntil = 0
    if id == "deposit" then
        S.retry[id] = nowHrs + MANUAL_STOP_HOURS
        S.cooldown[id] = nil
        if S.running ~= nil and S.running.row == "deposit" then S.running = nil end
        if S.waiting ~= nil and S.waiting.row == "deposit" then S.waiting = nil end
    else
        S.cooldown[id] = nowHrs + MANUAL_STOP_HOURS
        S.retry[id] = nil
    end
    S.statusCache[id] = nil
    S.nextDecisionAt = now + DECISION_GAP
    S.nextIdleAt = now + IDLE_GAP
    if id == "roam" then S.forceRoam = false end
    -- A cancel before the fixture was ever used should not cost a cooldown.
    -- Only a manual stop after the body actually got in counts as a real stop.
    local used = true
    if id == "shower" or id == "bath" then
        used = BridgeTask ~= nil and BridgeTask.cancelUsed == true
    end
    if not used then
        S.cooldown[id] = nil
        S.retry[id] = nowHrs + ABORT_RETRY_HOURS
        log("manual stop before use, retry " .. tostring(id) .. " " .. tostring(ABORT_RETRY_HOURS) .. "h")
        return
    end
    if id == "shower" and BridgeShower ~= nil and type(BridgeShower.setCooldown) == "function" then
        pcall(BridgeShower.setCooldown, Bridge.store, MANUAL_STOP_HOURS)
    elseif id == "bath" and BridgeShower ~= nil and type(BridgeShower.setBathCooldown) == "function" then
        pcall(BridgeShower.setBathCooldown, Bridge.store, MANUAL_STOP_HOURS)
    elseif id == "exercise" and BridgeExercise ~= nil and type(BridgeExercise.setCooldown) == "function" then
        pcall(BridgeExercise.setCooldown, Bridge.store, MANUAL_STOP_HOURS)
    end
    log("manual stop cooldown " .. tostring(id) .. " " .. tostring(MANUAL_STOP_HOURS) .. "h")
end

function BridgeChores.noteAbort(kind)
    local id = KIND_ROW[kind]
    if id == nil then return end
    Bridge.noteEvent("chore_abort", tostring(id))
    local now = Bridge.time or 0
    S.cooldown[id] = nil
    S.retry[id] = nowH() + ABORT_RETRY_HOURS
    S.statusCache[id] = nil
    S.nextDecisionAt = now + DECISION_GAP
    S.nextIdleAt = now + IDLE_GAP
    if id == "roam" then S.forceRoam = false end
    log("abort retry " .. tostring(id) .. " " .. tostring(ABORT_RETRY_HOURS) .. "h")
end

function BridgeChores.noteSeat(x, y, z)
    if x == nil or y == nil then return end
    S.lastSeat = math.floor(x) .. ":" .. math.floor(y) .. ":" .. math.floor(z or 0)
    log("sit success seat=" .. S.lastSeat)
end

if Events ~= nil and Events.OnInventoryTransferActionPerform ~= nil then
    Events.OnInventoryTransferActionPerform.Add(function()
        S.playerBusyUntil = (Bridge.time or 0) + 4 * FLOOR
    end)
end

local function tr(key, a, b)
    if BridgeData ~= nil and type(BridgeData.text) == "function" then return BridgeData.text(key, a, b) end
    local out = key
    pcall(function()
        if b ~= nil then out = getText("IGUI_NotAlone_" .. key, a, b)
        elseif a ~= nil then out = getText("IGUI_NotAlone_" .. key, a)
        else out = getText("IGUI_NotAlone_" .. key) end
    end)
    return out
end

local function nowMs()
    local v = 0
    pcall(function() v = getTimestampMs() end)
    v = tonumber(v) or 0
    if v <= 0 and Bridge ~= nil then v = math.floor((Bridge.time or 0) * 1000 / 60) end
    return v
end

local function bodyZ(body)
    local z = 0
    pcall(function() z = math.floor(body:getZ()) end)
    return z
end

function BridgeChores.chunkStart(base, value, size)
    size = tonumber(size) or SCAN_CHUNK
    value = tonumber(value) or base
    return base + math.floor((value - base) / size) * size
end

local function home()
    if BridgeHome == nil or type(BridgeHome.get) ~= "function" then return nil end
    local raw = BridgeHome.get()
    if type(raw) ~= "table" then return nil end
    return BridgeData.cleanHome(raw)
end

local function rectFor(h, z)
    return { x1 = h.x, y1 = h.y, x2 = h.x + h.w - 1, y2 = h.y + h.h - 1, z = z }
end

local function targetKey(t)
    if type(t) ~= "table" then return nil end
    local x, y, z = tonumber(t.x), tonumber(t.y), tonumber(t.z)
    if x == nil and t.obj ~= nil then
        pcall(function()
            local sq = t.obj:getSquare()
            if sq ~= nil then x, y, z = sq:getX(), sq:getY(), sq:getZ() end
        end)
    end
    if x == nil or y == nil then return nil end
    return math.floor(x) .. ":" .. math.floor(y) .. ":" .. math.floor(z or 0)
end

local function targetPos(t)
    if type(t) ~= "table" then return nil, nil, nil end
    local x, y, z = tonumber(t.x), tonumber(t.y), tonumber(t.z)
    if x == nil and t.obj ~= nil then
        pcall(function()
            local sq = t.obj:getSquare()
            if sq ~= nil then x, y, z = sq:getX(), sq:getY(), sq:getZ() end
        end)
    end
    if x == nil or y == nil then return nil, nil, nil end
    return math.floor(x), math.floor(y), math.floor(z or 0)
end

local function choreKind(id)
    local row = ROWS[id]
    if row == nil then return nil end
    if row.flag ~= nil and (BridgeTask == nil or BridgeTask[row.flag] ~= 1) then return nil end
    if row.dynamic ~= true then return row.kind end
    local hutch = BridgeTask ~= nil and BridgeTask.HUTCHCARE_ENABLED == 1
    local pets = BridgeTask ~= nil and BridgeTask.PET_ANIMALS_ENABLED == 1
    if hutch and pets then return "tendAnimals" end
    if hutch then return "animalCare" end
    if pets then return "petAnimals" end
    return nil
end

local function collector(kind)
    if kind == nil or BridgeWorkSelect == nil or type(BridgeWorkSelect.kinds) ~= "table" then return nil end
    local def = BridgeWorkSelect.kinds[kind]
    if type(def) ~= "table" then return nil end
    return def.collect
end

local function scanSettled()
    for i = 1, #SCAN_ROWS do
        local id = SCAN_ROWS[i]
        local kind = choreKind(id)
        if kind ~= nil and collector(kind) ~= nil then
            local sh = S.scan[id]
            if sh == nil or sh.ready ~= true then return false end
        end
    end
    return true
end

local function groupIndexMap()
    local map = {}
    if BridgeData == nil or type(BridgeData.workOrder) ~= "function" then return map end
    local order = BridgeData.workOrder(Bridge.store)
    for i = 1, #order do map[order[i]] = i end
    return map
end

local function shown(group)
    if group == nil then return true end
    if BridgeData == nil or type(BridgeData.workShown) ~= "function" then return true end
    return BridgeData.workShown(Bridge.store, group) == true
end

local function on(id)
    if BridgeData == nil or type(BridgeData.choreOn) ~= "function" then return false end
    return BridgeData.choreOn(Bridge.store, id) == true
end

local function cooldownUntil(id)
    return S.cooldown[id] or 0
end

local function retryUntil(id)
    return S.retry[id] or 0
end

local function backoff(n)
    n = math.max(1, math.floor(tonumber(n) or 1))
    local value = START_FAIL * (2 ^ (n - 1))
    if value > START_FAIL_CAP then value = START_FAIL_CAP end
    return value
end

local function startFail(id, why)
    if id == nil then return end
    local n = (S.fails[id] or 0) + 1
    S.fails[id] = n
    S.retry[id] = nowH() + ticksToHours(backoff(n))
    S.statusCache[id] = nil
    Bridge.noteEvent("chore_fail", tostring(id) .. " " .. tostring(why) .. " x" .. tostring(n))
    log("backoff " .. tostring(id) .. " x" .. tostring(n) .. " why=" .. tostring(why))
end

local function startOk(id)
    if id ~= nil then
        S.fails[id] = nil
        S.retry[id] = nil
        S.statusCache[id] = nil
    end
end

local function chunkPlan(h)
    local all = BridgeHome.allFloorsOn()
    if S.plans ~= nil and S.planX == h.x and S.planY == h.y and S.planW == h.w
            and S.planH == h.h and S.planZ == h.z and S.planAll == all then
        return S.plans
    end
    local key = BridgeHome.homeKey(h) .. "|" .. tostring(all) .. "|" .. tostring(SCAN_CHUNK)
    if S.planKey == key then
        S.planX, S.planY, S.planW, S.planH, S.planZ, S.planAll = h.x, h.y, h.w, h.h, h.z, all
        return S.plans
    end
    S.plans = {}
    S.planKey = key
    S.planX, S.planY, S.planW, S.planH, S.planZ, S.planAll = h.x, h.y, h.w, h.h, h.z, all
    local floors = BridgeHome.includedFloors(h, all)
    for i = 1, #floors do
        local z = floors[i]
        for x = h.x, h.x + h.w - 1, SCAN_CHUNK do
            for y = h.y, h.y + h.h - 1, SCAN_CHUNK do
                local x2 = math.min(h.x + h.w - 1, x + SCAN_CHUNK - 1)
                local y2 = math.min(h.y + h.h - 1, y + SCAN_CHUNK - 1)
                local key2 = x .. ":" .. y .. ":" .. z
                S.plans[key2] = { x1 = x, y1 = y, x2 = x2, y2 = y2, z = z, key = key2, at = nil, empty = false, list = {} }
            end
        end
    end
    return S.plans
end

local function scanFor(id)
    local sh = S.scan[id]
    if sh == nil then
        sh = { byKey = {}, order = {}, list = {}, ready = false }
        S.scan[id] = sh
    end
    return sh
end

local function ensureScan(id, h)
    local sh = scanFor(id)
    local plan = chunkPlan(h)
    if sh.planKey == S.planKey then return sh end
    local added = false
    for key, ch in pairs(plan) do
        if sh.byKey[key] == nil then
            local copy = { x1 = ch.x1, y1 = ch.y1, x2 = ch.x2, y2 = ch.y2, z = ch.z,
                key = ch.key, at = nil, empty = false, list = {} }
            sh.byKey[key] = copy
            sh.order[#sh.order + 1] = copy
            added = true
        end
    end
    if added then sh.ready = false end
    sh.planKey = S.planKey
    return sh
end

local function rebuild(id, z)
    local sh = S.scan[id]
    if sh == nil then return end
    local out, seen = {}, {}
    local complete = #sh.order > 0
    for i = 1, #sh.order do
        local ch = sh.order[i]
        if (z == nil or ch.z == z) and ch.at == nil then complete = false end
        for j = 1, #(ch.list or {}) do
            local t = ch.list[j]
            local key = targetKey(t)
            if key ~= nil and not seen[key] then
                seen[key] = true
                out[#out + 1] = t
            end
        end
    end
    sh.list = out
    sh.ready = complete
end

local function refreshHomeKey(h)
    local key = BridgeHome.homeKey(h)
    if S.homeKey ~= key then
        S.homeKey = key
        S.scan = {}
        S.plans = {}
        S.planKey = nil
        S.planX, S.planY, S.planW, S.planH, S.planZ, S.planAll = nil, nil, nil, nil, nil, nil
        S.links = nil
        S.linkKey = nil
        S.stair = {}
        S.blacklist = {}
        S.statusCache = {}
        S.lastRow, S.lastNeed = nil, 0
        S.lastIdle = nil
        S.forceRoam = false
        S.idleAllowedAt = (Bridge.time or 0) + 2 * FLOOR
        S.scanReady = false
        S.seatReady = false
        S.seatChunks = {}
        S.anchorChunks = {}
        S.seatCursor = 0
        S.seatOrder = nil
        S.seatOrderKey = nil
        S.seatDirty = {}
        S.seatNextRefresh = 0
        S.stopPending = nil
        if Bridge.target ~= nil and Bridge.mode == "home" then Bridge.target = nil end
        log("home changed " .. tostring(key))
    end
end

local function hasStair(h, z)
    local key = BridgeHome.homeKey(h) .. ":" .. tostring(z)
    local hit = S.stair[key]
    if hit ~= nil then return hit, true end
    local yes = false
    local seen = 0
    local cell = nil
    pcall(function() cell = getCell() end)
    if cell ~= nil and Bridge.onStairs ~= nil then
        for x = h.x, h.x + h.w - 1 do
            if yes then break end
            for y = h.y, h.y + h.h - 1 do
                local sq = nil
                pcall(function() sq = cell:getGridSquare(x, y, z) end)
                if sq ~= nil then
                    seen = seen + 1
                    pcall(function() yes = Bridge.onStairs(sq) == true end)
                    if yes then break end
                end
            end
        end
    end
    if seen > 0 then S.stair[key] = yes end
    return yes, seen > 0
end

local function buildLinks(h)
    local key = BridgeHome.homeKey(h) .. ":links"
    if S.linkKey == key then return S.links end
    local floors = BridgeHome.includedFloors(h, true)
    local adj = {}
    for i = 1, #floors do adj[floors[i]] = adj[floors[i]] or {} end
    local definitive = true
    for i = 1, #floors - 1 do
        local a, b = floors[i], floors[i + 1]
        if b == a + 1 then
            local sa, da = hasStair(h, a)
            local sb, db = hasStair(h, b)
            if not da or not db then definitive = false end
            if sa or sb then
                adj[a][b] = true
                adj[b][a] = true
            end
        end
    end
    S.links = adj
    if definitive then S.linkKey = key else S.linkKey = nil end
    return adj
end

local function floorReachable(h, fromZ, toZ)
    if toZ == nil then return false end
    if toZ == fromZ then return true end
    if h == nil or BridgeHome.allFloorsOn() ~= true then return false end
    local adj = buildLinks(h)
    local seen, queue = {}, { fromZ }
    seen[fromZ] = true
    local i = 1
    while i <= #queue do
        local z = queue[i]
        i = i + 1
        if z == toZ then return true end
        local nxt = adj[z]
        if nxt ~= nil then
            for nz, yes in pairs(nxt) do
                if yes and not seen[nz] then seen[nz] = true queue[#queue + 1] = nz end
            end
        end
    end
    return false
end

local function pruneBlacklist()
    local now = Bridge.time or 0
    for key, untilT in pairs(S.blacklist) do
        if type(untilT) ~= "number" or untilT <= now then S.blacklist[key] = nil end
    end
end

local function currentZ()
    if Bridge ~= nil and Bridge.body ~= nil then return bodyZ(Bridge.body) end
    local red = BridgeData ~= nil and BridgeData.owner() or nil
    if red ~= nil then return bodyZ(red) end
    return 0
end

local function filterList(id, list, h, z)
    local out = {}
    if type(list) ~= "table" then return out end
    local now = Bridge.time or 0
    local spot = nil
    local skipR = nil
    if id == "corpses" then
        spot = BridgeData ~= nil and BridgeData.corpseSpotOf(Bridge.store) or nil
        if spot == nil then return out end
        local spotSq = nil
        pcall(function() spotSq = getCell():getGridSquare(spot.x, spot.y, spot.z) end)
        if spotSq == nil then return out end
        local search = 3
        if BridgeTask ~= nil and tonumber(BridgeTask.CORPSE_DROP_SEARCH) ~= nil then
            search = tonumber(BridgeTask.CORPSE_DROP_SEARCH)
        end
        skipR = search + 1
    end
    for i = 1, #list do
        local t = list[i]
        local x, y, tz = targetPos(t)
        if x ~= nil then
            local key = x .. ":" .. y .. ":" .. tz
            local untilT = S.blacklist[key]
            local nearSpot = false
            if spot ~= nil and tz == spot.z then
                if BridgeData.corpseHas(spot, x, y, tz, skipR) then nearSpot = true end
            end
            if not nearSpot and (untilT == nil or untilT <= now)
                    and BridgeHome.contains(x, y, tz) and floorReachable(h, z, tz) then
                out[#out + 1] = t
            end
        end
    end
    return out
end

local function distanceTo(body, t)
    local x, y, tz = targetPos(t)
    if x == nil then return 9999 end
    local dz = math.abs((body:getZ() or 0) - (tz or 0))
    local dx = (body:getX() or 0) - (x + 0.5)
    local dy = (body:getY() or 0) - (y + 0.5)
    return math.sqrt(dx * dx + dy * dy) + dz * 40
end

local function compareCands(a, b)
    if a.group ~= b.group then return a.group < b.group end
    if a.weight ~= b.weight then return a.weight > b.weight end
    if a.need ~= b.need then return a.need > b.need end
    if a.same ~= b.same then return a.same end
    return a.dist < b.dist
end

local function collectOnDemand(id, kind, h, z)
    local out = {}
    if BridgeWorkSelect == nil or type(BridgeWorkSelect.kinds) ~= "table" then return out end
    local def = BridgeWorkSelect.kinds[kind]
    local collect = def ~= nil and def.collect or nil
    if type(collect) ~= "function" then return out end
    local floors = nil
    pcall(function() floors = BridgeHome.includedFloors(h, BridgeHome.allFloorsOn()) end)
    if type(floors) ~= "table" then floors = {} end
    local seenFz, ordered = {}, {}
    if z ~= nil then seenFz[z] = true ordered[#ordered + 1] = z end
    if h.z ~= nil and not seenFz[h.z] then seenFz[h.z] = true ordered[#ordered + 1] = h.z end
    for _, fz in ipairs(floors) do
        if not seenFz[fz] then seenFz[fz] = true ordered[#ordered + 1] = fz end
    end
    for _, fz in ipairs(ordered) do
        local rect = { x1 = h.x, y1 = h.y, x2 = h.x + h.w - 1, y2 = h.y + h.h - 1, z = fz }
        local got = nil
        pcall(function() got = collect(rect) end)
        if type(got) == "table" and #got > 0 then
            for gi = 1, #got do out[#out + 1] = got[gi] end
            break
        end
    end
    return out
end

local function candidates(body)
    local h = home()
    if h == nil then return {} end
    local z = bodyZ(body)
    local groups = groupIndexMap()
    local out = {}
    for i = 1, #BridgeData.CHORE_IDS do
        local id = BridgeData.CHORE_IDS[i]
        local row = ROWS[id]
        if row ~= nil and row.idle ~= true and on(id) and shown(row.group) then
            local onDemand = ON_DEMAND[id] == true
            local corpseRow = (id == "corpses")
            local kind = choreKind(id)
            local sh = S.scan[id]
            local hourOk = true
            if id == "lightsOn" or id == "lightsOff" then
                local hod = hourOfDay()
                hourOk = hod == nil or inWindow(id, hod)
            end
            if kind ~= nil and hourOk and (onDemand or corpseRow or (sh ~= nil and sh.ready == true))
                    and nowH() >= cooldownUntil(id)
                    and nowH() >= retryUntil(id) then
                local list = nil
                if onDemand then
                    list = collectOnDemand(id, kind, h, z)
                elseif corpseRow then
                    if sh ~= nil and sh.ready == true and type(sh.list) == "table" then
                        list = filterList("corpses", sh.list, h, z)
                    else
                        list = {}
                        if BridgeWorkSelect ~= nil and type(BridgeWorkSelect.corpsesIn) == "function" then
                            local floors = nil
                            pcall(function() floors = BridgeHome.includedFloors(h, BridgeHome.allFloorsOn()) end)
                            if type(floors) ~= "table" then floors = {} end
                            local seenFz = {}
                            local ordered = {}
                            if z ~= nil then seenFz[z] = true ordered[#ordered + 1] = z end
                            if h.z ~= nil and not seenFz[h.z] then seenFz[h.z] = true ordered[#ordered + 1] = h.z end
                            for _, fz in ipairs(floors) do
                                if not seenFz[fz] then seenFz[fz] = true ordered[#ordered + 1] = fz end
                            end
                            for _, fz in ipairs(ordered) do
                                local rect = { x1 = h.x, y1 = h.y, x2 = h.x + h.w - 1, y2 = h.y + h.h - 1, z = fz }
                                local got = nil
                                pcall(function() got = BridgeWorkSelect.corpsesIn(rect) end)
                                if got ~= nil and #got > 0 then
                                    got = filterList("corpses", got, h, z)
                                    if #got > 0 then list = got break end
                                end
                            end
                        end
                    end
                else
                    list = filterList(id, sh.list, h, z)
                end
                if (onDemand or corpseRow) and #list > 1 then
                    local bx, by = body:getX(), body:getY()
                    table.sort(list, function(a, b)
                        local ax, ay, az = targetPos(a)
                        local bx2, by2, bz2 = targetPos(b)
                        local af = az == z
                        local bf = bz2 == z
                        if af ~= bf then return af end
                        local ad = (ax - bx) ^ 2 + (ay - by) ^ 2
                        local bd = (bx2 - bx) ^ 2 + (by2 - by) ^ 2
                        return ad < bd
                    end)
                end
                if #list > 0 then
                    local dest = nil
                    if id == "corpses" then
                        dest = BridgeData.corpseSpotOf(Bridge.store)
                        local cap = 40
                        if BridgeWorkSelect ~= nil and tonumber(BridgeWorkSelect.MAX_CORPSES) ~= nil then
                            cap = tonumber(BridgeWorkSelect.MAX_CORPSES)
                        end
                        if #list > cap then
                            local trimmed = {}
                            for j = 1, cap do trimmed[j] = list[j] end
                            list = trimmed
                        end
                    end
                    local same, best = false, nil
                    for j = 1, #list do
                        local _, _, tz = targetPos(list[j])
                        if tz == z then same = true end
                        local d = distanceTo(body, list[j])
                        if best == nil or d < best then best = d end
                    end
                    out[#out + 1] = {
                        row = id, kind = kind, list = list, need = #list,
                        group = groups[row.group] or 99, weight = row.weight or 1,
                        same = same, dist = best or 9999, dest = dest,
                    }
                end
            end
        end
    end
    table.sort(out, compareCands)
    if #out > 1 and S.lastRow ~= nil and out[1].row == S.lastRow
            and out[1].need <= (S.lastNeed or 0) then
        for i = 2, #out do
            if out[i].need > 0 then
                table.remove(out, 1)
                break
            end
        end
    end
    return out
end

local function insideHome(body, margin)
    local x, y, z = body:getX(), body:getY(), body:getZ()
    if x == nil then return false end
    return BridgeHome.contains(x, y, z, margin or 0)
end

local function returnToAnchor(body)
    if BridgeHome == nil or type(BridgeHome.anchor) ~= "function" then return end
    local now = Bridge.time or 0
    if now < (S.anchorRetryAt or 0) then return end
    if nowH() < retryUntil("roam") then return end
    local ax, ay, az = BridgeHome.anchor(bodyZ(body))
    if ax == nil then return end
    if BridgeTask ~= nil and BridgeTask.active ~= true then
        local res = BridgeTask.start("roam", { { x = ax, y = ay, z = az } })
        if res == "started" then
            S.running = { row = "roam", kind = "roam", idle = true, startedAt = Bridge.time,
                done0 = BridgeTask.doneCount or 0, need = 1, changedAt = Bridge.time, sig = nil,
                jobId = BridgeTask.jobId }
            S.nextIdleAt = 0
            return
        end
        S.anchorRetryAt = now + ANCHOR_RETRY_TIME
        log(string.format("anchor start failed, retry in %.2fh", ANCHOR_RETRY_HOURS))
        return
    end
    local ct = BridgeRoute.state.target
    if ct == nil or math.abs((ct.x or -9999) - ax) > 0.6
            or math.abs((ct.y or -9999) - ay) > 0.6 then
        local target = { x = ax, y = ay, z = az }
        local spec = { owner = "chore", body = body, target = target, reach = 0.7, onTarget = false }
        local st = BridgeRoute.request(spec)
        if st == "walking" then
            BridgeRoute.state.spec = spec
            Bridge.targetSince = Bridge.time
        end
    end
end

local function kindOfTarget(t)
    local x, y, z = targetPos(t)
    if x == nil then return nil end
    return x .. ":" .. y .. ":" .. z
end

local function markDirty(rowId, targets)
    local sh = S.scan[rowId]
    if sh == nil or type(targets) ~= "table" then return end
    local h = home()
    if h == nil then return end
    for i = 1, #targets do
        local x, y, z = targetPos(targets[i])
        if x ~= nil then
            local cx = BridgeChores.chunkStart(h.x, x, SCAN_CHUNK)
            local cy = BridgeChores.chunkStart(h.y, y, SCAN_CHUNK)
            local key = cx .. ":" .. cy .. ":" .. z
            local ch = sh.byKey[key]
            if ch ~= nil then ch.at = nil end
        end
    end
    sh.ready = false
end

local function blacklistFailed()
    local failed = BridgeTask ~= nil and BridgeTask.lastFailedTarget or nil
    if type(failed) == "table" and failed.x ~= nil and failed.y ~= nil then
        local key = math.floor(failed.x) .. ":" .. math.floor(failed.y) .. ":" .. math.floor(failed.z or 0)
        if failed.reason == nil then
            log("blacklist skip " .. key .. " reason=nil")
        else
            S.blacklist[key] = (Bridge.time or 0) + BLACKLIST
            Bridge.noteEvent("chore_blacklist", tostring(failed.reason))
            log("blacklist " .. key .. " reason=" .. tostring(failed.reason))
        end
    end
    if BridgeTask ~= nil then BridgeTask.lastFailedTarget = nil end
end

local function finishIdleRow(id, ok)
    S.running = nil
    S.lastIdle = id
    if ok == true then
        Bridge.noteEvent("chore_end", tostring(id))
        startOk(id)
        local row = ROWS[id]
        if row ~= nil and row.cooldownH ~= nil then
            S.cooldown[id] = nowH() + row.cooldownH
        end
        S.lastRow, S.lastNeed = id, 0
        blacklistFailed()
    else
        startFail(id, "idle")
    end
    S.nextDecisionAt = (Bridge.time or 0) + DECISION_GAP
    S.nextIdleAt = (Bridge.time or 0) + IDLE_GAP
end

local function finishJobRow()
    local r = S.running
    S.running = nil
    if r == nil then return end
    local done = (BridgeTask.doneCount or 0) - (r.done0 or 0)
    local fail = BridgeTask.failCount or 0
    local cancelled = BridgeTask.cancelled == true
    local succeeded = done > 0
    if r.idle == true and fail == 0 and not cancelled and not (r.row == "deposit" and done <= 0) then succeeded = true end
    if cancelled then succeeded = false end
    if succeeded then
        Bridge.noteEvent("chore_end", tostring(r.row) .. " done " .. tostring(done))
        startOk(r.row)
        local row = ROWS[r.row]
        if row ~= nil and row.cooldownH ~= nil then
            S.cooldown[r.row] = nowH() + row.cooldownH
        end
        S.lastRow, S.lastNeed = r.row, r.need or 0
    else
        startFail(r.row, "job")
        if fail == 0 then S.retry[r.row] = nowH() + ticksToHours(START_FAIL) end
    end
    if r.idle == true then
        S.lastIdle = r.row
        if r.row == "roam" then
            S.nextIdleAt = (Bridge.time or 0) + roamDwell()
        else
            S.nextIdleAt = (Bridge.time or 0) + IDLE_GAP
        end
    end
    log("job end row=" .. tostring(r.row) .. " id=" .. tostring(r.jobId or "-")
        .. " done=" .. tostring(done) .. " fail=" .. tostring(fail)
        .. " blocked=" .. tostring(BridgeTask.blockedReason))
    blacklistFailed()
    if type(r.targets) == "table" then markDirty(r.row, r.targets) end
    S.nextDecisionAt = (Bridge.time or 0) + DECISION_GAP
end

local function activitySignature(body)
    local current = BridgeTask.current
    local key = "nil"
    if type(current) == "table" then
        key = targetKey(current) or tostring(current)
    end
    local prog = nil
    pcall(function() prog = BridgeTask.progress() end)
    local moving = false
    pcall(function()
        moving = BridgeMove ~= nil and (BridgeMove.pathing == true or BridgeMove.moving == true
            or BridgeMove.steering == true or BridgeMove.redMoving == true)
    end)
    return table.concat({
        key, tostring(BridgeTask.doneCount or 0), tostring(BridgeTask.failCount or 0),
        tostring(BridgeTask.phase), tostring(BridgeTask.info),
        tostring(prog ~= nil and math.floor(prog * 20) or -1), tostring(moving),
    }, "|")
end

local function watch(body)
    if S.waiting ~= nil then
        if BridgeTask.active == true then
            local w = S.waiting
            S.waiting = nil
            S.running = {
                row = w.row, kind = BridgeTask.kind or w.kind, idle = w.idle == true,
                startedAt = Bridge.time, done0 = BridgeTask.doneCount or 0,
                need = w.need or 0, targets = w.targets, sig = nil, changedAt = Bridge.time,
                jobId = BridgeTask.jobId,
            }
            return true
        end
        if BridgeTask.pendingStart == nil then
            local w = S.waiting
            S.waiting = nil
            startFail(w.row, "fetch")
            S.nextDecisionAt = (Bridge.time or 0) + DECISION_GAP
            return false
        end
        return true
    end

    local r = S.running
    if r == nil then return false end

    if r.idle == true and r.row == "wash" then
        if BridgeTask == nil or BridgeTask.active ~= true then
            local done = (BridgeTask.doneCount or 0) - (r.done0 or 0)
            local cancelled = BridgeTask.cancelled == true
            S.running = nil
            if done > 0 and not cancelled then
                finishIdleRow("wash", true)
            else
                finishIdleRow("wash", false)
            end
            return false
        end
        if (Bridge.time or 0) - (r.changedAt or Bridge.time) > STUCK * 2 then
            pcall(function() BridgeTask.cancel("chores-stuck") end)
            finishIdleRow("wash", false)
            return false
        end
        r.changedAt = Bridge.time
        return true
    end

    if BridgeTask.active ~= true then
        finishJobRow()
        return false
    end

    if r.row == "sit" and BridgeTask.kind == "sit"
            and (BridgeTask.phase == "sit" or BridgeTask.phase == "floor")
            and (Bridge.time or 0) - (r.startedAt or Bridge.time) >= SIT_DWELL then
        BridgeTask.sitUp = true
    end

    if (Bridge.tick or 0) % 6 == 0 then
        local sig = activitySignature(body)
        if r.sig ~= sig then
            r.sig = sig
            r.changedAt = Bridge.time
        end
    end
    if r.row ~= "roam" and (Bridge.time or 0) - (r.changedAt or Bridge.time) > STUCK then
        log("stuck " .. tostring(r.row) .. " " .. tostring(BridgeTask.info))
        pcall(function() BridgeTask.cancel("chores-stuck") end)
        if Bridge.mode ~= "home" and Bridge.setMode ~= nil then Bridge.setMode("home") end
        S.running = nil
        startFail(r.row, "stuck")
        S.nextDecisionAt = (Bridge.time or 0) + DECISION_GAP
        return false
    end
    return true
end

local function scanIsComplete()
    for i = 1, #SCAN_ROWS do
        local id = SCAN_ROWS[i]
        local kind = choreKind(id)
        if kind ~= nil and collector(kind) ~= nil and on(id)
                and nowH() >= cooldownUntil(id) then
            local sh = S.scan[id]
            if sh == nil or sh.ready ~= true then return false end
        end
    end
    return true
end

local function scanStep(body)
    local h = home()
    if h == nil then return end
    local z = bodyZ(body)
    local _, _, anchorZ = BridgeHome.anchor(z)
    local allowOther = (S.scanCount % 4) == 3
    local start = nowMs()
    local budget = SCAN_BUDGET
    local n = #SCAN_ROWS
    local function normalFloor(fz)
        return fz == z or (anchorZ ~= nil and fz == anchorZ)
    end
    local misses = 0
    local base = S.scanRow
    for step = 1, n * SCAN_BUDGET do
        if misses >= n then return end
        local idx = ((base + step - 1) % n) + 1
        local id = SCAN_ROWS[idx]
        local doorsRow = (id == "closeWindows")
        local kind = choreKind(id)
        local collect = collector(kind)
        if collect ~= nil and on(id) and nowH() >= cooldownUntil(id) then
            local sh = ensureScan(id, h)
            local due = nil
            for i = 1, #sh.order do
                local ch = sh.order[i]
                if doorsRow or ch.z == z or normalFloor(ch.z) or allowOther then
                    local ttl = ch.empty and (doorsRow and TTL_DOOR_EMPTY_MS or TTL_EMPTY_MS) or TTL_OCCUPIED_MS
                    if ch.at == nil or (start - ch.at) >= ttl then due = ch break end
                end
            end
            if due == nil then
                for i = 1, #sh.order do
                    local ch = sh.order[i]
                    local ttl = ch.empty and (doorsRow and TTL_DOOR_EMPTY_MS or TTL_EMPTY_MS) or TTL_OCCUPIED_MS
                    if ch.at == nil or (start - ch.at) >= ttl then due = ch break end
                end
            end
            if due ~= nil then
                S.scanRow = idx
                S.scanCount = S.scanCount + 1
                local list = {}
                local rect = { x1 = due.x1, y1 = due.y1, x2 = due.x2, y2 = due.y2, z = due.z }
                local ok, got = pcall(function() return collect(rect) or {} end)
                if ok then
                    list = got
                else
                    log("scan error " .. tostring(kind) .. ": " .. tostring(got))
                end
                due.list = list
                due.empty = #list == 0
                due.at = nowMs()
                rebuild(id, z)
                local wasReady = S.scanReady
                if scanIsComplete() then S.scanReady = true end
                if S.scanReady and not wasReady and BridgeLog ~= nil and type(BridgeLog.scanSummary) == "function" then
                    pcall(BridgeLog.scanSummary)
                end
                budget = budget - 1
                if budget <= 0 then return end
            else
                misses = misses + 1
            end
        else
            misses = misses + 1
        end
    end
end

local ROAM_ANCHOR_NAMES = {
    kitchen = { "counter", "stove", "oven", "fridge", "freezer" },
    shelf = { "shelf", "dresser", "desk", "table" },
    mirror = { "mirror" },
    clock = { "clock" },
    art = { "painting", "poster", "picture" },
}

local function roamAnchorKind(o)
    if o == nil then return nil end
    if instanceof ~= nil and instanceof(o, "IsoWindow") then return "window" end
    if BridgeDoors ~= nil and type(BridgeDoors.isDoor) == "function" then
        local door = false
        pcall(function() door = BridgeDoors.isDoor(o) == true end)
        if door then return "door" end
    end
    if instanceof ~= nil then
        local fire = false
        pcall(function() fire = instanceof(o, "IsoFireplace") == true end)
        if fire then return "fireplace" end
        local tv = false
        pcall(function() tv = instanceof(o, "IsoTelevision") == true end)
        if tv then return "tv" end
        local radio = false
        pcall(function() radio = instanceof(o, "IsoRadio") == true end)
        if radio then return "radio" end
    end
    if BridgeDoors ~= nil and type(BridgeDoors.isCurtain) == "function" then
        local curtain = false
        pcall(function() curtain = BridgeDoors.isCurtain(o) == true end)
        if curtain then return "curtain" end
    end
    local nm = nil
    pcall(function() nm = o:getName() end)
    if nm == nil then
        pcall(function() nm = o:getSprite() and o:getSprite():getName() end)
    end
    nm = string.lower(tostring(nm or ""))
    if nm == "" then return nil end
    local kinds = { "kitchen", "shelf", "mirror", "clock", "art" }
    for i = 1, #kinds do
        local words = ROAM_ANCHOR_NAMES[kinds[i]]
        for j = 1, #words do
            if string.find(nm, words[j], 1, true) ~= nil then return kinds[i] end
        end
    end
    return nil
end

local function roamAnchorOn(o, kind)
    if o == nil or kind == nil then return nil end
    if kind == "fireplace" then
        local lit = nil
        pcall(function() lit = o:isLit() == true end)
        return lit
    end
    if kind == "tv" or kind == "radio" then
        local on = nil
        pcall(function()
            local dd = o:getDeviceData()
            if dd ~= nil then
                on = dd:getIsTurnedOn() == true and dd:isReceivingSignal() == true
            end
        end)
        return on
    end
    return nil
end

local function collectSeatChunk(ch)
    local cell = nil
    pcall(function() cell = getCell() end)
    if cell == nil or BridgeTask == nil or type(BridgeTask.seatIsSeat) ~= "function" then return end
    local list, anchors = {}, {}
    local squares = nil
    if BridgeWorkSelect ~= nil and type(BridgeWorkSelect.objectChunk) == "function" then
        local rect = { x1 = ch.x1, y1 = ch.y1, x2 = ch.x2, y2 = ch.y2, z = ch.z }
        squares = BridgeWorkSelect.objectChunk(rect, 120000)
    end
    if squares == nil then return end
    local function scan(objs, sq, rec)
        if type(objs) ~= "table" then return end
        for j = 1, #objs do
            local o = objs[j]
            if o ~= nil then
                local isSeat = false
                pcall(function() isSeat = BridgeTask.seatIsSeat(o) == true end)
                if isSeat then
                    local room = nil
                    pcall(function()
                        if BridgeDoors ~= nil and BridgeDoors.enclosureKey ~= nil then
                            room = BridgeDoors.enclosureKey(sq)
                        end
                    end)
                    list[#list + 1] = { obj = o, x = rec.x, y = rec.y, z = ch.z, room = room }
                end
                local kind = roamAnchorKind(o)
                if kind ~= nil then
                    anchors[#anchors + 1] = { obj = o, x = rec.x, y = rec.y, z = ch.z, kind = kind,
                        on = roamAnchorOn(o, kind) }
                end
            end
        end
    end
    for i = 1, #squares do
        local rec = squares[i]
        local sq = rec.sq
        scan(rec.objects, sq, rec)
        scan(rec.special, sq, rec)
        scan(rec.world, sq, rec)
        if rec.winNorth ~= nil then
            anchors[#anchors + 1] = { obj = rec.winNorth, x = rec.x, y = rec.y, z = ch.z, kind = "window" }
        end
        if rec.winSouth ~= nil then
            anchors[#anchors + 1] = { obj = rec.winSouth, x = rec.x, y = rec.y, z = ch.z, kind = "window" }
        end
    end
    S.seatChunks[ch.key] = { list = list, at = nowMs() }
    S.anchorChunks[ch.key] = { list = anchors, at = nowMs() }
    S.seatDirty[ch.key] = nil
end

local function seatScanStep(h)
    if h == nil then return end
    local plan = chunkPlan(h)
    if S.seatOrderKey ~= S.planKey then
        S.seatOrder = {}
        for key in pairs(plan) do S.seatOrder[#S.seatOrder + 1] = key end
        table.sort(S.seatOrder)
        S.seatOrderKey = S.planKey
        S.seatCursor = 0
        S.seatReady = false
        S.seatDirty = {}
        S.seatNextRefresh = 0
    end
    local order = S.seatOrder or {}
    if #order == 0 then S.seatReady = false return end
    local now = nowMs()
    if S.seatReady then
        if now >= (S.seatNextRefresh or 0) then
            S.seatReady = false
            S.seatCursor = 0
            S.seatChunks = {}
            S.anchorChunks = {}
            S.seatDirty = {}
            S.seatNextRefresh = now + 120000
        else
            local dirtyKey = nil
            for key in pairs(S.seatDirty) do dirtyKey = key break end
            if dirtyKey == nil then return end
            local ch = plan[dirtyKey]
            if ch ~= nil then collectSeatChunk(ch) end
            S.seatDirty[dirtyKey] = nil
            return
        end
    end
    S.seatCursor = (S.seatCursor % #order) + 1
    local ch = plan[order[S.seatCursor]]
    if ch ~= nil then collectSeatChunk(ch) end
    local ready = true
    for i = 1, #order do
        if S.seatChunks[order[i]] == nil then ready = false break end
    end
    local wasReady = S.seatReady
    S.seatReady = ready
    if ready then S.seatNextRefresh = now + 120000 end
    if ready and not wasReady and BridgeLog ~= nil and type(BridgeLog.scanSummary) == "function" then
        pcall(BridgeLog.scanSummary)
    end
end

local function seatTargets(body, h)
    local z = bodyZ(body)
    local key = BridgeHome.homeKey(h) .. ":" .. math.floor(body:getX()) .. ":" .. math.floor(body:getY()) .. ":" .. z
    local now = nowMs()
    local t0 = now
    local scanCalls = 0
    if not S.seatReady then
        local guard = 0
        while not S.seatReady and guard < 256 do
            seatScanStep(h)
            scanCalls = scanCalls + 1
            guard = guard + 1
        end
        if S.seatReady then S.seatKey = nil end
    end
    local chunkCount = 0
    for _ in pairs(S.seatChunks) do chunkCount = chunkCount + 1 end
    log(string.format("seat scan ready=%s chunks=%d calls=%d ms=%d",
        tostring(S.seatReady), chunkCount, scanCalls, nowMs() - t0))
    if S.seatKey == key and (now - (S.seatAt or 0)) < 10000 and S.seatList ~= nil then
        log("seat cache hit n=" .. tostring(#S.seatList))
        return S.seatList
    end
    local out = {}
    S.seatKey, S.seatAt, S.seatList = key, now, out
    if not S.seatReady or BridgeTask == nil or type(BridgeTask.seatIsSeat) ~= "function" then
        log("seat scan unavailable ready=" .. tostring(S.seatReady))
        S.seatKey, S.seatAt = nil, 0
        return out
    end
    local bodyKey = nil
    pcall(function()
        local bs = body:getCurrentSquare()
        if bs ~= nil and BridgeDoors ~= nil and BridgeDoors.enclosureKey ~= nil then
            bodyKey = BridgeDoors.enclosureKey(bs)
        end
    end)
    local cands = {}
    local function addFloor(fz)
        for _, chunk in pairs(S.seatChunks) do
            local list = chunk.list or {}
            for i = 1, #list do
                local c = list[i]
                if c.z == fz and BridgeHome.contains(c.x, c.y, c.z) then
                    local same = bodyKey ~= nil and c.room ~= nil and c.room == bodyKey
                    cands[#cands + 1] = { obj = c.obj, x = c.x, y = c.y, z = c.z,
                        read = true, same = same, seat = c, d = distanceTo(body, c) }
                end
            end
        end
    end
    addFloor(z)
    if #cands == 0 and BridgeHome.allFloorsOn() then
        local floors = BridgeHome.includedFloors(h, true)
        for i = 1, #floors do
            local fz = floors[i]
            if fz ~= z and floorReachable(h, z, fz) then addFloor(fz) end
        end
    end
    if #cands == 0 then
        log("seat cands=0 home filter")
        S.seatKey, S.seatAt = nil, 0
        return out
    end
    log("seat cands=" .. tostring(#cands))
    local bodySq = math.floor(body:getX()) .. ":" .. math.floor(body:getY()) .. ":" .. z
    table.sort(cands, function(a, b)
        if a.same ~= b.same then return a.same end
        return a.d < b.d
    end)
    for i = 1, #cands do
        if #out >= 4 or i > 6 then break end
        local c = cands[i]
        local rec = c.seat
        local plan = rec.plan
        local tPlan = nowMs()
        if rec.planKey ~= bodySq or rec.planAt == nil or (now - rec.planAt) >= 30000 then
            plan = nil
            BridgeTask.seatTrace = true
            pcall(function() plan = BridgeTask.seatPlan(body, c.obj) end)
            BridgeTask.seatTrace = nil
            if plan ~= nil then
                rec.plan, rec.planAt, rec.planKey = plan, now, bodySq
            else
                rec.plan, rec.planAt, rec.planKey = nil, nil, nil
            end
        end
        local taken = false
        if plan ~= nil then
            pcall(function() taken = BridgeTask.seatTaken(plan, body) == true end)
        end
        log(string.format("seat plan %d,%d -> %s taken=%s ms=%d", c.x, c.y,
            plan ~= nil and "ok" or "nil", tostring(taken), nowMs() - tPlan))
        if plan ~= nil and not taken then
            out[#out + 1] = { obj = c.obj, x = c.x, y = c.y, z = c.z, read = true }
        end
    end
    table.sort(out, function(a, b) return distanceTo(body, a) < distanceTo(body, b) end)
    S.seatList = out
    if #out == 0 then S.seatKey, S.seatAt = nil, 0 end
    log(string.format("seat out=%d totalMs=%d", #out, nowMs() - t0))
    return out
end

local function showerTarget(body, h)
    if BridgeShower == nil or type(BridgeShower.findNearest) ~= "function" then
        log("shower search result=nil reason=BridgeShower missing")
        return nil
    end
    local z = bodyZ(body)
    local key = BridgeHome.homeKey(h) .. ":" .. tostring(z)
    local now = nowMs()
    if S.showerKey == key and (now - (S.showerAt or 0)) < 30000 then
        log(string.format("shower cache z=%d found=%s", z, tostring(S.showerObj ~= nil)))
        return S.showerObj, S.showerSq
    end
    S.showerKey, S.showerAt, S.showerObj, S.showerSq = key, now, nil, nil
    local ok = false
    pcall(function() ok = BridgeShower.isTabas() == true end)
    if not ok then
        log(string.format("shower search z=%d result=nil reason=no tabas", z))
        return nil
    end
    local all = BridgeHome.allFloorsOn()
    local floors = BridgeHome.includedFloors(h, all)
    log(string.format("shower search z=%d tabas=%s all=%s floors=%s range=%s..%s rect=%d,%d..%d,%d",
        z, tostring(ok), tostring(all), table.concat(floors, ","),
        tostring(h.z1), tostring(h.z2), h.x, h.y, h.x + h.w - 1, h.y + h.h - 1))
    for i = 1, #floors do
        local fz = floors[i]
        if fz ~= z then
            log(string.format("shower floor fz=%d reach=%s stairFrom=%s stairTo=%s",
                fz, tostring(floorReachable(h, z, fz)), tostring(hasStair(h, z)), tostring(hasStair(h, fz))))
        end
    end
    for pass = 1, 2 do
        for i = 1, #floors do
            local fz = floors[i]
            if (pass == 1 and fz == z) or (pass == 2 and fz ~= z and floorReachable(h, z, fz)) then
                local obj, sq = BridgeShower.findNearest(nil, nil, rectFor(h, fz))
                local at = "-"
                if sq ~= nil then at = tostring(sq:getX()) .. "," .. tostring(sq:getY()) end
                log(string.format("shower scan pass=%d fz=%d found=%s at=%s",
                    pass, fz, tostring(obj ~= nil), at))
                if obj ~= nil then
                    S.showerObj, S.showerSq = obj, sq
                    return obj, sq
                end
            end
        end
    end
    log("shower search result=nil reason=no fixture on eligible floors")
    return nil
end

local function bathTarget(body, h)
    if BridgeBath == nil or type(BridgeBath.findNearest) ~= "function" then
        log("bath search result=nil reason=BridgeBath missing")
        return nil
    end
    local z = bodyZ(body)
    local key = BridgeHome.homeKey(h) .. ":" .. tostring(z)
    local now = nowMs()
    if S.bathKey == key and (now - (S.bathAt or 0)) < 30000 then
        log(string.format("bath cache z=%d found=%s", z, tostring(S.bathObj ~= nil)))
        return S.bathObj, S.bathTub, S.bathSq, S.bathFacing
    end
    S.bathKey, S.bathAt, S.bathObj, S.bathTub, S.bathSq, S.bathFacing = key, now, nil, nil, nil, nil
    local ok = false
    pcall(function() ok = BridgeBath.active() == true end)
    if not ok then
        log(string.format("bath search z=%d result=nil reason=no tabas", z))
        return nil
    end
    local all = BridgeHome.allFloorsOn()
    local floors = BridgeHome.includedFloors(h, all)
    log(string.format("bath search z=%d tabas=%s all=%s floors=%s range=%s..%s rect=%d,%d..%d,%d",
        z, tostring(ok), tostring(all), table.concat(floors, ","),
        tostring(h.z1), tostring(h.z2), h.x, h.y, h.x + h.w - 1, h.y + h.h - 1))
    for pass = 1, 2 do
        for i = 1, #floors do
            local fz = floors[i]
            if (pass == 1 and fz == z) or (pass == 2 and fz ~= z and floorReachable(h, z, fz)) then
                local obj, tub, sq, facing = BridgeBath.findNearest(nil, nil, rectFor(h, fz))
                local at = "-"
                if sq ~= nil then at = tostring(sq:getX()) .. "," .. tostring(sq:getY()) end
                log(string.format("bath scan pass=%d fz=%d found=%s at=%s",
                    pass, fz, tostring(obj ~= nil), at))
                if obj ~= nil then
                    S.bathObj, S.bathTub, S.bathSq, S.bathFacing = obj, tub, sq, facing
                    return obj, tub, sq, facing
                end
            end
        end
    end
    log("bath search result=nil reason=no fixture on eligible floors")
    return nil
end

local function roamAnchors(h, body)
    local out = {}
    if h == nil or body == nil then return out end
    local z = bodyZ(body)
    if not floorReachable(h, z, z) then return out end
    if BridgeDoors == nil or type(BridgeDoors.standNear) ~= "function" then return out end
    local plan = chunkPlan(h)
    local order = {}
    for key in pairs(plan) do order[#order + 1] = key end
    table.sort(order)
    local now = Bridge.time or 0
    local seen = {}
    local standCache = {}
    local function add(rec, o)
        local kind = rec.kind
        if kind == nil then kind = roamAnchorKind(o) end
        if kind == nil then return end
        if rec.on == false then return end
        local sqKey = rec.x .. ":" .. rec.y .. ":" .. rec.z
        local cacheKey = sqKey .. "|" .. kind
        local stand = standCache[cacheKey]
        if stand == nil then
            local sq = nil
            pcall(function() sq = getCell():getGridSquare(rec.x, rec.y, rec.z) end)
            if sq ~= nil then
                if kind == "curtain" then
                    if BridgeTask ~= nil and BridgeTask.U ~= nil
                            and type(BridgeTask.U.curtainStand) == "function" then
                        pcall(function() stand = BridgeTask.U.curtainStand(body, o) end)
                    end
                else
                    pcall(function() stand = BridgeDoors.standNear(sq, body) end)
                end
            end
            standCache[cacheKey] = stand or false
        end
        if stand == nil or stand == false then return end
        local sx, sy, sz = nil, nil, nil
        local standSq = nil
        if type(stand) == "table" and stand.x ~= nil and stand.y ~= nil then
            sx, sy, sz = stand.x, stand.y, stand.z
        else
            pcall(function() sx, sy, sz = stand:getX(), stand:getY(), stand:getZ() end)
            standSq = stand
        end
        if sx == nil or sy == nil then return end
        sx, sy, sz = math.floor(sx), math.floor(sy), math.floor(sz or z)
        if standSq == nil then
            pcall(function() standSq = getCell():getGridSquare(sx, sy, sz) end)
        end
        if not BridgeHome.contains(sx, sy, sz) then return end
        if Bridge.standSquareOk ~= nil then
            local ok = false
            if standSq ~= nil then
                pcall(function() ok = Bridge.standSquareOk(standSq) == true end)
            end
            if not ok then return end
        end
        local key = sx .. ":" .. sy .. ":" .. sz
        if seen[key] then return end
        local untilT = S.blacklist[key]
        if untilT ~= nil and untilT > now then return end
        seen[key] = true
        out[#out + 1] = { x = sx, y = sy, z = sz, faceX = rec.x + 0.5, faceY = rec.y + 0.5, anchor = kind }
    end
    for i = 1, #order do
        local ch = plan[order[i]]
        if ch ~= nil and floorReachable(h, z, ch.z) then
            local hit = S.anchorChunks[ch.key]
            if hit ~= nil and type(hit.list) == "table" then
                for j = 1, #hit.list do add(hit.list[j], hit.list[j].obj) end
            end
        end
    end
    return out
end

local function roamStops(body, h)
    local out = {}
    if not S.seatReady then
        local guard = 0
        while not S.seatReady and guard < 256 do
            seatScanStep(h)
            guard = guard + 1
        end
    end
    local anchors = roamAnchors(h, body)
    if #anchors == 0 then return out end
    local byKind = {}
    local kinds = {}
    for i = 1, #anchors do
        local a = anchors[i]
        local k = a.anchor or "plain"
        if byKind[k] == nil then
            byKind[k] = {}
            kinds[#kinds + 1] = k
        end
        local bucket = byKind[k]
        bucket[#bucket + 1] = a
    end
    for i = #kinds, 2, -1 do
        local j = 1 + ZombRand(i)
        kinds[i], kinds[j] = kinds[j], kinds[i]
    end
    local want = math.min(roamStopCount(), #anchors)
    for i = 1, #kinds do
        if #out >= want then break end
        local bucket = byKind[kinds[i]]
        if #bucket > 0 then
            out[#out + 1] = table.remove(bucket, 1 + ZombRand(#bucket))
        end
    end
    if #out < want then
        for i = 1, #kinds do
            if #out >= want then break end
            local bucket = byKind[kinds[i]]
            while #bucket > 0 and #out < want do
                out[#out + 1] = table.remove(bucket, 1 + ZombRand(#bucket))
            end
        end
    end
    return out
end

local function pickRoam(body, h)
    local cell = nil
    pcall(function() cell = getCell() end)
    if cell == nil then return nil end
    local z = bodyZ(body)
    if not floorReachable(h, z, z) then return nil end
    local anchors = roamAnchors(h, body)
    if #anchors > 0 then return anchors[1 + ZombRand(#anchors)] end
    local bx, by = body:getX(), body:getY()
    local px, py = nil, nil
    local red = BridgeData.owner()
    if red ~= nil then px, py = red:getX(), red:getY() end
    local bodyKey = nil
    pcall(function()
        local bs = body:getCurrentSquare()
        if bs ~= nil and BridgeDoors ~= nil and BridgeDoors.enclosureKey ~= nil then
            bodyKey = BridgeDoors.enclosureKey(bs)
        end
    end)
    local blockedNames = { "bath", "tub", "shower", "toilet", "sink", "bed", "chair", "table", "counter", "stove", "oven", "fridge", "freezer" }
    for attempt = 1, 30 do
        local dx = ZombRand(-12, 13)
        local dy = ZombRand(-12, 13)
        if math.abs(dx) + math.abs(dy) >= 3 then
            local x, y = math.floor(bx) + dx, math.floor(by) + dy
            if BridgeHome.contains(x, y, z) then
                local sq = nil
                pcall(function() sq = cell:getGridSquare(x, y, z) end)
                local ok = false
                pcall(function()
                    ok = sq ~= nil and sq:isFree(false) == true and sq:HasStairs() ~= true
                end)
                if ok and bodyKey ~= nil and BridgeDoors ~= nil and BridgeDoors.enclosureKey ~= nil then
                    pcall(function()
                        local sk = BridgeDoors.enclosureKey(sq)
                        if sk ~= nil and sk ~= bodyKey then ok = false end
                    end)
                end
                if ok then
                    pcall(function()
                        local objects = sq:getObjects()
                        for i = 0, objects:size() - 1 do
                            local o = objects:get(i)
                            local nm = o:getName()
                            if nm == nil then
                                pcall(function() nm = o:getSprite() and o:getSprite():getName() end)
                            end
                            nm = string.lower(tostring(nm or ""))
                            if instanceof ~= nil and instanceof(o, "IsoWindow") then ok = false break end
                            for j = 1, #blockedNames do
                                if string.find(nm, blockedNames[j], 1, true) ~= nil then ok = false break end
                            end
                            if not ok then break end
                        end
                    end)
                end
                if ok and Bridge.standSquareOk ~= nil then
                    pcall(function() ok = Bridge.standSquareOk(sq) == true end)
                end
                if ok and (px == nil or math.abs(px - (x + 0.5)) + math.abs(py - (y + 0.5)) > 1.5) then
                    local bkey = x .. ":" .. y .. ":" .. z
                    local untilT = S.blacklist[bkey]
                    if untilT == nil or untilT <= (Bridge.time or 0) then
                        return { x = x, y = y, z = z }
                    end
                end
            end
        end
    end
    return nil
end

local function invalidateRow(id)
    local sh = S.scan[id]
    if sh == nil then return end
    for i = 1, #sh.order do sh.order[i].at = nil end
    sh.ready = false
end

local function depositFull(body)
    if BridgeTask == nil or type(BridgeTask.lootDests) ~= "function" then return false end
    local dests = BridgeTask.lootDests(body)
    for i = 1, #dests do
        local left = BridgeTask.remainingCapacity(dests[i], BridgeData.owner())
        if type(left) == "number" and left > 0.001 then return false end
    end
    return true
end

local function startDeposit(body, h, now, force)
    if BridgeTask == nil or BridgeTask.DEPOSIT_ENABLED ~= 1 then return false, "disabled" end
    if BridgeDeposit == nil or type(BridgeDeposit.startHome) ~= "function" then
        return false, "unavailable"
    end
    if not on("deposit") then return false, "off" end
    if not insideHome(body, 0) then return false, "not home" end
    local marks = 0
    pcall(function() marks = BridgeDeposit.markedCount() end)
    if marks <= 0 then return false, "no marks" end
    local full = depositFull(body)
    if force ~= true then
        if not full and nowH() < cooldownUntil("deposit") then return false, "cooldown" end
        if nowH() < retryUntil("deposit") then return false, "backoff" end
    end
    local items = nil
    pcall(function() items = BridgeDeposit.storableItems(body) end)
    local n = items ~= nil and #items or 0
    if n <= 0 then return false, "nothing" end
    local isChore = force ~= true
    local res = BridgeDeposit.startHome({ quiet = isChore, chore = isChore, items = items })
    if res == "started" then
        startOk("deposit")
        S.running = {
            row = "deposit", kind = "deposit", idle = true,
            startedAt = now, done0 = BridgeTask.doneCount or 0, need = n,
            changedAt = now, sig = nil, jobId = BridgeTask.jobId,
        }
        return true, "started"
    end
    startFail("deposit", res)
    return false, res
end

local function startRow(body, cand, h, quiet, chore)
    local kind = cand.kind
    local res = nil
    local targets = cand.list
    if kind == "sit" then
        local seat = cand.list[1]
        targets = { { obj = seat.obj, x = seat.x, y = seat.y, z = seat.z, read = true } }
    end
    local isChore = chore
    if isChore == nil then isChore = quiet ~= true end
    local opts = { quiet = quiet == true, chore = isChore == true, choreRow = cand.row }
    res = BridgeTask.start(kind, targets, cand.dest, opts)
    if res == "started" then
        startOk(cand.row)
        S.running = {
            row = cand.row, kind = kind, idle = false, startedAt = Bridge.time,
            done0 = BridgeTask.doneCount or 0, need = cand.need or 0, targets = cand.list,
            sig = nil, changedAt = Bridge.time, jobId = BridgeTask.jobId,
        }
        return true, "started"
    end
    if res == "fetching" then
        S.waiting = {
            row = cand.row, kind = kind, idle = false, since = Bridge.time,
            need = cand.need or 0, targets = cand.list,
        }
        return true, "fetching"
    end
    if res == "busy" or res == "no body" or res == "not drivable" or res == "unknown job" or res == "disabled" then
        return false, res
    end
    startFail(cand.row, res)
    invalidateRow(cand.row)
    return false, res
end

local function sharedBathCooldownLeft()
    local showerLeft, bathLeft = 0, 0
    if BridgeShower ~= nil then
        if type(BridgeShower.cooldownLeft) == "function" then
            pcall(function() showerLeft = tonumber(BridgeShower.cooldownLeft(Bridge.store)) or 0 end)
        end
        if type(BridgeShower.bathCooldownLeft) == "function" then
            pcall(function() bathLeft = tonumber(BridgeShower.bathCooldownLeft(Bridge.store)) or 0 end)
        end
    end
    return math.max(showerLeft, bathLeft)
end

local function idleBook(body)
    if BridgeSkills == nil or type(BridgeSkills.eligibleBooks) ~= "function" then return nil end
    local list = nil
    pcall(function() list = BridgeSkills.eligibleBooks(body) end)
    local fallback = nil
    if type(list) == "table" then
        for i = 1, #list do
            local e = list[i]
            local info = e ~= nil and e.info or nil
            local status = info ~= nil and info.status or nil
            if e ~= nil and e.item ~= nil and type(e.item.getNumberOfPages) == "function"
                    and status ~= "read" and status ~= "too_hard" and status ~= "obsolete" then
                if info ~= nil and info.skill ~= nil and status == "ok" then
                    return { item = e.item, src = nil }
                end
                if fallback == nil then fallback = { item = e.item, src = nil } end
            end
        end
    end
    local home = nil
    if BridgeSkills ~= nil and type(BridgeSkills.eligibleBooksFromHome) == "function" then
        pcall(function() home = BridgeSkills.eligibleBooksFromHome(body) end)
    end
    if type(home) == "table" then
        for i = 1, #home do
            local e = home[i]
            if e ~= nil and e.item ~= nil then
                local info = e.info
                if info ~= nil and info.skill ~= nil and info.status == "ok" then
                    return { item = e.item, src = e.cont, x = e.x, y = e.y, z = e.z }
                end
                if fallback == nil then fallback = { item = e.item, src = e.cont, x = e.x, y = e.y, z = e.z } end
            end
        end
    end
    return fallback
end

local function brushSinkTarget(body, h)
    if BridgeWash == nil or BridgeWash.findBrushWater == nil then return nil end
    local z0 = bodyZ(body)
    local floors = BridgeHome.includedFloors(h, BridgeHome.allFloorsOn())
    if type(floors) ~= "table" or #floors == 0 then floors = { z0 } end
    local ordered = {}
    for i = 1, #floors do
        if floors[i] == z0 then ordered[#ordered + 1] = floors[i] end
    end
    for i = 1, #floors do
        if floors[i] ~= z0 then ordered[#ordered + 1] = floors[i] end
    end
    local targets = {}
    for f = 1, #ordered do
        local rect = rectFor(h, ordered[f])
        local list = nil
        pcall(function()
            local _s, _p, all = BridgeWash.findBrushWater(body, rect)
            list = all
        end)
        for i = 1, #(list or {}) do
            local entry = list[i]
            local spot = entry.spot
            if spot ~= nil then
                targets[#targets + 1] = { x = spot.x, y = spot.y, z = spot.z,
                    sink = entry.o, spot = spot }
            end
        end
    end
    if #targets == 0 then return nil end
    return targets
end

local function fetchHas(id)
    if BridgeFetch == nil or type(BridgeFetch.findItem) ~= "function" then return false end
    local got = false
    pcall(function() got = BridgeFetch.findItem(id) ~= nil end)
    if got then return true end
    pcall(function() got = BridgeFetch.findItem(id, true) ~= nil end)
    return got
end

local function idleAvailable(id, body, h)
    if id == "roam" then return true end
    if id == "sit" then return S.seatReady == true end
    if id == "read" then return idleBook(body) ~= nil end
    if id == "exercise" then
        if BridgeExercise == nil then return false end
        local ready = false
        pcall(function() ready = BridgeExercise.ready(Bridge.store) == true end)
        if not ready then return false end
        local tired = false
        pcall(function() tired = BridgeExercise.fatigue() > BridgeExercise.START_MAX_FATIGUE end)
        return not tired
    end
    if id == "wash" then
        if BridgeWash == nil or type(BridgeWash.dirtyParts) ~= "function" then return false end
        local dirty = 0
        pcall(function() dirty = BridgeWash.dirtyParts(body, "self") end)
        return dirty >= WASH_MIN_DIRTY
    end
    if id == "shower" then
        if BridgeShower == nil or sharedBathCooldownLeft() > 0 then return false end
        local ready = false
        pcall(function() ready = BridgeShower.ready(Bridge.store) == true end)
        if not ready then return false end
        return showerTarget(body, h) ~= nil
    end
    if id == "bath" then
        if BridgeShower == nil or sharedBathCooldownLeft() > 0 then return false end
        local ready = false
        pcall(function() ready = BridgeShower.bathReady(Bridge.store) == true end)
        if not ready then return false end
        return bathTarget(body, h) ~= nil
    end
    if id == "brush" then
        if BridgeTask == nil or BridgeTask.BRUSH_TEETH_ENABLED ~= 1 then return false end
        if BridgeTask.brushReady() ~= true then return false end
        if BridgeTask.brushItem(body) == nil then
            local fetchable = BridgeFetch ~= nil and BridgeFetch.findItem ~= nil
                and BridgeFetch.findItem("toothbrush") ~= nil
            if not fetchable then return false end
        end
        return brushSinkTarget(body, h) ~= nil
    end
    if id == "smoke" then
        if BridgeTask == nil or BridgeTask.SMOKE_ENABLED ~= 1 then return false end
        if BridgeTask.smokeReady() ~= true then return false end
        if BridgeTask.smokePick(body) == nil then
            if not fetchHas("cigarette") then return false end
        end
        if select(1, BridgeTask.smokeFireSource(body)) == nil then
            if not fetchHas("lighter") then return false end
        end
        return true
    end
    return false
end

local function startIdle(id, body, h, now, force)
    if id == "wash" then
        if BridgeWash == nil or BridgeWash.dirtyParts == nil then return false, "unavailable" end
        local dirty = 0
        pcall(function() dirty = BridgeWash.dirtyParts(body, "self") end)
        if force ~= true and dirty < WASH_MIN_DIRTY then return false, "clean" end
        local z0 = bodyZ(body)
        local floors = BridgeHome.includedFloors(h, BridgeHome.allFloorsOn())
        if type(floors) ~= "table" or #floors == 0 then floors = { z0 } end
        local ordered = {}
        for i = 1, #floors do
            if floors[i] == z0 then ordered[#ordered + 1] = floors[i] end
        end
        for i = 1, #floors do
            if floors[i] ~= z0 then ordered[#ordered + 1] = floors[i] end
        end
        local targets = {}
        local seen = {}
        for i = 1, #ordered do
            local r = rectFor(h, ordered[i])
            local list = {}
            pcall(function() list = BridgeWash.waterList(body, nil, nil, r) end)
            for j = 1, #list do
                local entry = list[j]
                local o = entry ~= nil and entry.o or nil
                local sq = nil
                if o ~= nil then pcall(function() sq = o:getSquare() end) end
                if sq ~= nil then
                    local key = sq:getX() .. ":" .. sq:getY() .. ":" .. sq:getZ()
                    if not seen[key] then
                        seen[key] = true
                        local avail = 0
                        pcall(function() avail = BridgeWash.waterUnits(o) or 0 end)
                        local need = 0
                        pcall(function() need = BridgeWash.waterNeeded(body, false, "self") or 0 end)
                        if avail > 0 and (need <= 0 or avail >= need) then
                            targets[#targets + 1] = { x = sq:getX(), y = sq:getY(), z = sq:getZ(), sink = o }
                        end
                    end
                end
            end
        end
        if #targets == 0 then
            if Bridge ~= nil and type(Bridge.speak) == "function" then
                pcall(Bridge.speak, "NoWater")
            end
            return false, "no water"
        end
        local res = nil
        pcall(function()
            res = BridgeTask.start("washSink", targets, nil,
                { scope = "self", chore = force ~= true, choreRow = "wash" })
        end)
        if res == "started" then
            startOk("wash")
            S.running = { row = "wash", kind = "washSink", idle = true, startedAt = now,
                done0 = BridgeTask.doneCount or 0, need = 1, changedAt = now, sig = nil,
                jobId = BridgeTask.jobId }
            return true, "started"
        end
        startFail("wash", res)
        return false, res
    end

    if id == "shower" then
        if BridgeShower == nil then return false, "unavailable" end
        if force ~= true then
            if sharedBathCooldownLeft() > 0 then return false, "cooldown" end
            local ready = false
            pcall(function() ready = BridgeShower.ready(Bridge.store) == true end)
            if not ready then return false, "cooldown" end
        end
        local obj, sq = showerTarget(body, h)
        if obj == nil then return false, "no shower" end
        local res = nil
        pcall(function() res = BridgeShower.start(obj, sq, force == true, force ~= true) end)
        if res == "started" then
            startOk("shower")
            S.running = { row = "shower", kind = "shower", idle = true, startedAt = now,
                done0 = BridgeTask.doneCount or 0, need = 0, changedAt = now, sig = nil,
                jobId = BridgeTask.jobId }
            return true, "started"
        end
        startFail("shower", res)
        return false, res
    end

    if id == "bath" then
        if BridgeBath == nil then return false, "unavailable" end
        if force ~= true then
            if sharedBathCooldownLeft() > 0 then return false, "cooldown" end
            local ready = false
            pcall(function() ready = BridgeShower.bathReady(Bridge.store) == true end)
            if not ready then return false, "cooldown" end
        end
        local obj, tub, sq, facing = bathTarget(body, h)
        if obj == nil then return false, "no bath" end
        local res = nil
        pcall(function() res = BridgeBath.startBath(obj, tub, nil, sq, facing, force ~= true) end)
        if res == "started" then
            startOk("bath")
            S.running = { row = "bath", kind = "bath", idle = true, startedAt = now,
                done0 = BridgeTask.doneCount or 0, need = 0, changedAt = now, sig = nil,
                jobId = BridgeTask.jobId }
            return true, "started"
        end
        startFail("bath", res)
        return false, res
    end

    if id == "exercise" then
        if BridgeExercise == nil then return false, "unavailable" end
        if force ~= true then
            local ready = false
            pcall(function() ready = BridgeExercise.ready(Bridge.store) == true end)
            if not ready then return false, "cooldown" end
        end
        local res = nil
        pcall(function() res = BridgeExercise.start(false, force == true, force ~= true) end)
        if res == "started" then
            startOk("exercise")
            S.running = { row = "exercise", kind = "exercise", idle = true, startedAt = now,
                done0 = BridgeTask.doneCount or 0, need = 0, changedAt = now, sig = nil,
                jobId = BridgeTask.jobId }
            return true, "started"
        end
        startFail("exercise", res)
        return false, res
    end

    if id == "sit" then
        if BridgeTask ~= nil and BridgeTask.isSeated ~= nil and BridgeTask.isSeated(body) == true then
            return false, "seated"
        end
        local seats = seatTargets(body, h)
        local targets = {}
        if #seats > 0 then
            local first = 1
            if force ~= true and #seats > 1 then
                local firstKey = seats[1].x .. ":" .. seats[1].y .. ":" .. seats[1].z
                if S.lastSeat == firstKey then first = 2 end
            end
            local order = {}
            order[1] = seats[first]
            for i = 1, #seats do
                if i ~= first then order[#order + 1] = seats[i] end
            end
            for i = 1, #order do
                local s = order[i]
                targets[i] = { obj = s.obj, x = s.x, y = s.y, z = s.z, read = true }
            end
            log(string.format("sit choose force=%s last=%s first=%d,%d n=%d",
                tostring(force == true), tostring(S.lastSeat),
                order[1].x, order[1].y, #order))
        else
            local ground = nil
            if BridgeTask ~= nil and type(BridgeTask.sitGroundSpot) == "function" then
                pcall(function() ground = BridgeTask.sitGroundSpot(body) end)
            end
            if ground == nil then return false, "no seat" end
            targets[1] = { ground = true, x = ground.x, y = ground.y, z = ground.z }
            log("sit ground fallback")
        end
        local res = nil
        pcall(function()
            res = BridgeTask.start("sit", targets, nil, { chore = force ~= true, choreRow = "sit" })
        end)
        if res == "started" then
            startOk("sit")
            S.running = { row = "sit", kind = "sit", idle = true, startedAt = now,
                manual = force == true,
                done0 = BridgeTask.doneCount or 0, need = 1, targets = targets, changedAt = now, sig = nil,
                jobId = BridgeTask.jobId }
            return true, "started"
        end
        startFail("sit", res)
        return false, res
    end

    if id == "roam" then
        local spots = roamStops(body, h)
        if #spots == 0 then
            local spot = pickRoam(body, h)
            if spot ~= nil then spots[1] = spot end
        end
        if #spots == 0 then
            local bs = nil
            pcall(function() bs = body:getCurrentSquare() end)
            if bs ~= nil then spots[1] = { x = bs:getX(), y = bs:getY(), z = bs:getZ() } end
        end
        if #spots == 0 then return false, "no spot" end
        local targets = {}
        local opts = { chore = force ~= true, choreRow = "roam", manual = force == true }
        for i = 1, #spots do
            local s = spots[i]
            targets[i] = { x = s.x, y = s.y, z = s.z }
            if s.anchor ~= nil then
                targets[i].roam = { dwell = true, dwellTicks = roamSceneDwell(),
                    faceX = s.faceX, faceY = s.faceY }
                targets[i].say = "ChoreStartRoam" .. string.upper(string.sub(s.anchor, 1, 1))
                    .. string.sub(s.anchor, 2)
                log(string.format("roam stop %d anchor=%s stand=%d,%d,%d face=%.1f,%.1f",
                    i, tostring(s.anchor), s.x, s.y, s.z, s.faceX, s.faceY))
            else
                log(string.format("roam stop %d plain stand=%d,%d,%d", i, s.x, s.y, s.z))
            end
        end
        if #spots == 1 and spots[1].anchor ~= nil then
            opts.choreRow = "roam" .. string.upper(string.sub(spots[1].anchor, 1, 1))
                .. string.sub(spots[1].anchor, 2)
            opts.roam = targets[1].roam
        end
        local res = nil
        pcall(function()
            res = BridgeTask.start("roam", targets, nil, opts)
        end)
        if res == "started" then
            if force == true then
                pcall(function() Bridge.speakJob(BridgeTask.choreStartKey(), nil, nil, { ack = true }) end)
            end
            S.running = { row = "roam", kind = "roam", idle = true, startedAt = now,
                manual = force == true,
                done0 = BridgeTask.doneCount or 0, need = 1, changedAt = now, sig = nil,
                jobId = BridgeTask.jobId }
            return true, "started"
        end
        startFail("roam", res)
        return false, res
    end

    if id == "read" then
        local book = idleBook(body)
        if book == nil then return false, "no book" end
        if book.src ~= nil then
            local pulled = nil
            pcall(function()
                if BridgeFetch ~= nil and type(BridgeFetch.pullItem) == "function" then
                    pulled = BridgeFetch.pullItem(book.item, "book")
                end
            end)
            if pulled == "requested" then
                S.waiting = { row = "read", kind = "read", idle = true, since = now, need = 1 }
                return true, "fetching"
            end
            if pulled ~= "moved" and pulled ~= "have" then
                return false, "no book"
            end
        end
        local res = nil
        pcall(function()
            res = BridgeTask.start("read", { { item = book.item } }, nil,
                { chore = force ~= true, choreRow = "read" })
        end)
        if res == "started" then
            startOk("read")
            S.running = { row = "read", kind = "read", idle = true, startedAt = now,
                done0 = BridgeTask.doneCount or 0, need = 1, changedAt = now, sig = nil,
                jobId = BridgeTask.jobId }
            return true, "started"
        end
        startFail("read", res)
        return false, res
    end

    if id == "brush" then
        if BridgeTask == nil then return false, "unavailable" end
        if force ~= true and BridgeTask.brushReady() ~= true then return false, "cooldown" end
        if BridgeTask.brushItem(body) == nil then
            local fetchable = BridgeFetch ~= nil and BridgeFetch.findItem ~= nil
                and BridgeFetch.findItem("toothbrush") ~= nil
            if not fetchable then return false, "no brush" end
        end
        local targets = brushSinkTarget(body, h)
        if targets == nil then return false, "no sink" end
        local res = nil
        pcall(function()
            res = BridgeTask.start("brushTeeth", targets, nil,
                { chore = force ~= true, choreRow = "brush" })
        end)
        if res == "started" then
            startOk("brush")
            S.running = { row = "brush", kind = "brushTeeth", idle = true, startedAt = now,
                done0 = BridgeTask.doneCount or 0, need = 1, changedAt = now, sig = nil,
                jobId = BridgeTask.jobId }
            return true, "started"
        end
        if res == "fetching" then
            S.waiting = { row = "brush", kind = "brushTeeth", idle = true, since = now, need = 1 }
            return true, "fetching"
        end
        startFail("brush", res)
        return false, res
    end

    if id == "smoke" then
        if BridgeTask == nil then return false, "unavailable" end
        if force ~= true and BridgeTask.smokeReady() ~= true then return false, "cooldown" end
        local pick = BridgeTask.smokePick(body)
        if pick == nil then
            if not fetchHas("cigarette") then return false, "no smoke" end
        end
        if select(1, BridgeTask.smokeFireSource(body)) == nil then
            if not fetchHas("lighter") then return false, "no lighter" end
        end
        local res = nil
        pcall(function()
            res = BridgeTask.start("smoke", { pick or {} }, nil,
                { chore = force ~= true, choreRow = "smoke" })
        end)
        if res == "started" then
            startOk("smoke")
            S.running = { row = "smoke", kind = "smoke", idle = true, startedAt = now,
                done0 = BridgeTask.doneCount or 0, need = 1, changedAt = now, sig = nil,
                jobId = BridgeTask.jobId }
            return true, "started"
        end
        if res == "fetching" then
            S.waiting = { row = "smoke", kind = "smoke", idle = true, since = now, need = 1 }
            return true, "fetching"
        end
        startFail("smoke", res)
        return false, res
    end

    return false, "unknown"
end

local function idleTargets(body, h)
    local now = Bridge.time or 0
    if now < (S.idleAllowedAt or 0) then return end
    if now < (S.nextIdleAt or 0) then return end
    if S.forceRoam ~= true and not S.scanReady then return end

    if S.forceRoam then
        S.forceRoam = false
        if on("roam") then
            local ok = startIdle("roam", body, h, now)
            if ok then return end
        end
    end

    local IDLE_ORDER = { "roam", "sit", "read", "exercise", "wash", "shower", "bath", "brush", "smoke" }
    local IDLE_TIERS = {
        { "exercise", "wash", "shower", "bath", "brush", "smoke" },
        { "roam" },
        { "sit", "read" },
    }
    local IDLE_WEIGHT = { roam = 3, sit = 2, read = 2, exercise = 1, wash = 1, shower = 1, bath = 1, brush = 1, smoke = 1 }
    local cands = {}
    for i = 1, #IDLE_ORDER do
        local id = IDLE_ORDER[i]
        if on(id) and nowH() >= cooldownUntil(id) and nowH() >= retryUntil(id) and idleAvailable(id, body, h) then
            cands[#cands + 1] = id
        end
    end
    local showerIdx, bathIdx = nil, nil
    for i = 1, #cands do
        if cands[i] == "shower" then showerIdx = i elseif cands[i] == "bath" then bathIdx = i end
    end
    if showerIdx ~= nil and bathIdx ~= nil then
        table.remove(cands, ZombRand(2) == 0 and showerIdx or bathIdx)
    end
    if #cands > 1 and S.lastIdle ~= nil then
        for i = #cands, 1, -1 do
            if cands[i] == S.lastIdle then table.remove(cands, i) break end
        end
    end
    local guard = 0
    for t = 1, #IDLE_TIERS do
        local tier = IDLE_TIERS[t]
        local pool = {}
        for i = 1, #tier do
            for j = 1, #cands do
                if cands[j] == tier[i] then pool[#pool + 1] = tier[i] break end
            end
        end
        while #pool > 0 and guard < 12 do
            guard = guard + 1
            local total = 0
            for i = 1, #pool do total = total + (IDLE_WEIGHT[pool[i]] or 1) end
            local pick, pickIdx = nil, nil
            if total > 0 then
                local roll = ZombRand(total)
                local acc = 0
                for i = 1, #pool do
                    acc = acc + (IDLE_WEIGHT[pool[i]] or 1)
                    if roll < acc then pick, pickIdx = pool[i], i break end
                end
            end
            if pick == nil then break end
            local started = startIdle(pick, body, h, now)
            if started then return end
            table.remove(pool, pickIdx)
        end
    end
    S.nextIdleAt = now + IDLE_GAP
end

local function threat(body)
    if BridgeTask == nil or BridgeTask.dangerNear == nil then return false end
    local tick = Bridge.tick or 0
    if tick >= (S.dangerTick or 0) + 6 then
        S.dangerTick = tick
        local danger = false
        if BridgeTask.active == true then
            danger = BridgeTask.danger == true
        else
            pcall(function() danger = BridgeTask.dangerNear(body) == true end)
        end
        S.danger = danger
    end
    return S.danger == true
end

local function breakIdle(body)
    local broke = S.running ~= nil or S.waiting ~= nil
    S.forceRoam = false
    S.manualHoldUntil = 0
    local r = S.running
    if r ~= nil then
        if r.row == "wash" then
            pcall(function() if BridgeWash ~= nil then BridgeWash.stop("danger") end end)
        elseif BridgeTask ~= nil and BridgeTask.active == true then
            pcall(function() BridgeTask.cancel("danger") end)
        end
        S.running = nil
    end
    if S.waiting ~= nil then
        if BridgeTask ~= nil and BridgeTask.pendingStart ~= nil
                and BridgeTask.pendingStart.kind == S.waiting.kind then
            BridgeTask.pendingStart = nil
        end
        if BridgeTask ~= nil and BridgeTask.active == true then
            pcall(function() BridgeTask.cancel("danger") end)
        end
        S.waiting = nil
    end
    if broke then
        S.nextDecisionAt = (Bridge.time or 0) + DECISION_GAP
        S.resumeHomeAt = (Bridge.time or 0) + RESUME_HOME_DELAY
        log("idle broken by danger")
    end
end

local function eligible(body)
    if BridgeTask == nil or BridgeTask.dangerNear == nil then return false end
    if Bridge.drivable ~= nil and Bridge.drivable() ~= true then return false end
    if BridgeWash ~= nil and BridgeWash.busy ~= nil and BridgeWash.busy() then return false end
    if BridgeHeal ~= nil and BridgeHeal.active == true then return false end
    if BridgeCar ~= nil and BridgeCar.state ~= nil and BridgeCar.state ~= "idle" then return false end
    if BridgeFight ~= nil and (BridgeFight.target ~= nil or (BridgeFight.state or "idle") ~= "idle") then return false end
    if Bridge.sleepParked ~= nil then return false end
    if S.danger then return false end
    return true
end

local function stairSettle(body)
    local z = bodyZ(body)
    if S.lastZ == nil or z ~= S.lastZ then
        S.lastZ, S.lastZAt = z, Bridge.time
    end
    if (Bridge.time or 0) - (S.lastZAt or 0) < 1 * FLOOR then return true end
    local sq = nil
    pcall(function() sq = body:getCurrentSquare() end)
    if sq ~= nil and Bridge.onStairs ~= nil then
        local on = false
        pcall(function() on = Bridge.onStairs(sq) == true end)
        if on then return true end
    end
    return false
end

local function playerBusy(red)
    if red == nil then return false end
    local busy = false
    if ISTimedActionQueue ~= nil and ISTimedActionQueue.getTimedActionQueue ~= nil then
        pcall(function()
            local q = ISTimedActionQueue.getTimedActionQueue(red)
            if q ~= nil and q.queue ~= nil then
                for i = 1, #q.queue do
                    local action = q.queue[i]
                    local kind = tostring(action ~= nil and (action.Type or action.TypeName) or "")
                    if string.find(kind, "InventoryTransfer", 1, true) ~= nil
                            or string.find(kind, "Equip", 1, true) ~= nil
                            or string.find(kind, "Unequip", 1, true) ~= nil then
                        busy = true
                        break
                    end
                end
            end
        end)
    end
    return busy
end

local function pauseForPlayer(now)
    local r = S.running
    local w = S.waiting
    if r ~= nil then
        if r.row == "wash" then
            pcall(function() if BridgeWash ~= nil then BridgeWash.stop("playerBusy") end end)
        elseif BridgeTask ~= nil and BridgeTask.active == true then
            pcall(function() BridgeTask.cancel("playerBusy") end)
        end
    end
    if w ~= nil then
        if BridgeTask ~= nil and BridgeTask.pendingStart ~= nil
                and BridgeTask.pendingStart.kind == w.kind then
            BridgeTask.pendingStart = nil
        end
        if BridgeTask ~= nil and BridgeTask.active == true then
            pcall(function() BridgeTask.cancel("playerBusy") end)
        end
    end
    S.running, S.waiting = nil, nil
    if Bridge.target ~= nil then Bridge.target = nil end
    S.nextDecisionAt = now + 5 * FLOOR
    S.nextIdleAt = now + 5 * FLOOR
    if r ~= nil or w ~= nil then log("paused for player action") end
end

local function cancelRunning(reason, now)
    local r = S.running
    if r ~= nil then
        if r.row == "wash" then
            pcall(function() if BridgeWash ~= nil then BridgeWash.stop(reason) end end)
        elseif BridgeTask ~= nil and BridgeTask.active == true then
            pcall(function() BridgeTask.cancel(reason) end)
        end
        if r.row == "roam" then S.forceRoam = false end
        if r.idle == true then S.lastIdle = r.row end
    end
    S.running, S.waiting = nil, nil
    S.stopPending = nil
    S.nextDecisionAt = now + DECISION_GAP
    S.nextIdleAt = now + IDLE_GAP
end

local function checkToggleStop(now)
    if S.waiting ~= nil and not on(S.waiting.row) then
        if BridgeTask ~= nil and BridgeTask.pendingStart ~= nil
                and BridgeTask.pendingStart.kind == S.waiting.kind then
            BridgeTask.pendingStart = nil
        end
        S.waiting = nil
        S.nextDecisionAt = now + DECISION_GAP
        return true
    end
    local r = S.running
    if r == nil then S.stopPending = nil return false end
    local row = ROWS[r.row]
    if row ~= nil and row.idle == true then
        if (r.row == "sit" or r.row == "roam") and not on(r.row) then
            cancelRunning("toggleOff", now)
            return true
        end
        return false
    end
    if on(r.row) then
        S.stopPending = nil
        return false
    end
    if S.stopPending == nil or S.stopPending.row ~= r.row then
        S.stopPending = { row = r.row, done = BridgeTask.doneCount or 0,
            key = targetKey(BridgeTask.current) }
        return false
    end
    local done = BridgeTask.doneCount or 0
    local cur = targetKey(BridgeTask.current)
    if done > (S.stopPending.done or 0)
            or (cur ~= nil and S.stopPending.key ~= nil and cur ~= S.stopPending.key) then
        cancelRunning("toggleOff", now)
        return true
    end
    return false
end

local function seatScanWanted()
    if BridgeTask ~= nil and BridgeTask.active and BridgeTask.kind == "sit" then return true end
    if not on("sit") then return false end
    if nowH() < cooldownUntil("sit") then return false end
    return true
end

function BridgeChores.tick(body)
    if Bridge == nil or BridgeData == nil or Bridge.store == nil or body == nil then return end
    if S.resumeHomeAt ~= nil and Bridge.mode == "follow" then
        local now = Bridge.time or 0
        if now >= S.resumeHomeAt then
            local danger = false
            pcall(function() danger = BridgeTask ~= nil and BridgeTask.dangerNear ~= nil
                and BridgeTask.dangerNear(body) == true end)
            if danger then
                S.resumeHomeAt = now + RESUME_HOME_DELAY
            else
                S.resumeHomeAt = nil
                if Bridge.setMode ~= nil then
                    local res = Bridge.setMode("home")
                    log("resume home " .. tostring(res))
                end
            end
        end
        return
    end
    if Bridge.mode ~= "home" then
        if S.waiting ~= nil and BridgeTask ~= nil and BridgeTask.pendingStart ~= nil
                and BridgeTask.pendingStart.kind == S.waiting.kind then
            BridgeTask.pendingStart = nil
        end
        if S.running ~= nil or S.waiting ~= nil then
            S.running, S.waiting = nil, nil
            S.forceRoam = false
            S.stopPending = nil
        end
        S.armed = false
        return
    end
    local h = home()
    if h == nil or BridgeHome == nil or type(BridgeHome.anchor) ~= "function" then
        if S.waiting ~= nil and BridgeTask ~= nil and BridgeTask.pendingStart ~= nil
                and BridgeTask.pendingStart.kind == S.waiting.kind then
            BridgeTask.pendingStart = nil
        end
        if Bridge.setMode ~= nil then Bridge.setMode("wait") end
        S.running, S.waiting = nil, nil
        S.forceRoam = false
        return
    end
    local ax = BridgeHome.anchor(bodyZ(body))
    if ax == nil then
        if S.waiting ~= nil and BridgeTask ~= nil and BridgeTask.pendingStart ~= nil
                and BridgeTask.pendingStart.kind == S.waiting.kind then
            BridgeTask.pendingStart = nil
        end
        if Bridge.setMode ~= nil then Bridge.setMode("wait") end
        S.running, S.waiting = nil, nil
        S.forceRoam = false
        return
    end
    if not S.armed then return end
    local red = BridgeData.owner()
    if red ~= nil then
        local now = Bridge.time or 0
        if playerBusy(red) then S.playerBusyUntil = now + 4 * FLOOR end
        if now < (S.playerBusyUntil or 0) then
            pauseForPlayer(now)
            return
        end
    end
    refreshHomeKey(h)
    pruneBlacklist()

    if threat(body) then
        breakIdle(body)
        return
    end

    local tickNow = Bridge.tick or 0
    if BridgeMove ~= nil and tickNow >= (S.closeAt or 0) + 10 then
        S.closeAt = tickNow
        pcall(function() BridgeMove.closeBehind(body) end)
        pcall(function() BridgeMove.closeWindows(body) end)
    end

    local busy = false
    if S.running ~= nil or S.waiting ~= nil then busy = watch(body) end
    if busy then
        local now = Bridge.time or 0
        local stopped = checkToggleStop(now)
        if not stopped then
            local r = S.running
            if r ~= nil and (r.row == "sit" or r.row == "roam")
                    and r.manual ~= true and S.forceRoam ~= true and S.scanReady
                    and now >= (S.nextDecisionAt or 0) then
                S.nextDecisionAt = now + DECISION_GAP
                local cands = candidates(body)
                if #cands > 0 then
                    cancelRunning("chore", now)
                    S.nextDecisionAt = 0
                    S.nextIdleAt = 0
                    stopped = true
                end
            end
        end
        if not stopped then
            if BridgeTask.active == true and (BridgeTask.kind == "sit"
                    or (S.running ~= nil and S.running.idle == true)) then
                scanStep(body)
            end
            if seatScanWanted() then seatScanStep(h) end
            return
        end
    end
    if BridgeTask.active == true or BridgeTask.pendingStart ~= nil then
        if BridgeTask.active == true and BridgeTask.kind == "sit" then scanStep(body) end
        if seatScanWanted() then seatScanStep(h) end
        return
    end
    if not eligible(body) then return end

    if stairSettle(body) then return end

    if seatScanWanted() then seatScanStep(h) end

    if not insideHome(body, 3) then
        returnToAnchor(body)
        return
    end

    scanStep(body)
    if not S.scanReady and scanIsComplete() then S.scanReady = true end
    if BridgeLog ~= nil and BridgeLog.on() then BridgeChores.diag() end

    if S.forceRoam then
        idleTargets(body, h)
        return
    end

    local now = Bridge.time or 0
    if now < (S.manualHoldUntil or 0) then
        if BridgeTask.active ~= true and S.running == nil then
            idleTargets(body, h)
        end
        return
    end
    if now < (S.nextDecisionAt or 0) then return end
    S.nextDecisionAt = now + DECISION_GAP

    local startedDeposit = startDeposit(body, h, now)
    if startedDeposit then return end

    local cands = candidates(body)
    for i = 1, #cands do
        if startRow(body, cands[i], h) then return end
    end
    idleTargets(body, h)
end

function BridgeChores.statusText()
    if Bridge.mode ~= "home" then return "chores off mode=" .. tostring(Bridge.mode) end
    local h = home()
    if h == nil then return "chores no home" end
    local parts = {}
    if S.running ~= nil then parts[#parts + 1] = "run=" .. tostring(S.running.row) end
    if S.waiting ~= nil then parts[#parts + 1] = "fetch=" .. tostring(S.waiting.row) end
    for key in pairs(S.blacklist) do parts[#parts + 1] = "bl=" .. tostring(key) end
    return "chores row=" .. tostring(S.running and S.running.row or "-")
        .. " scan=" .. tostring(S.scanCount) .. " " .. table.concat(parts, " ")
end

local function supplyStatus(missing)
    if type(missing) ~= "table" or #missing == 0 then return nil end
    local id = missing[1]
    if id == "cleanerFluid" then return tr("ChoreNeedBleach") end
    if id == "cleanImplement" then return tr("ChoreNeedTool") end
    if id == "petrol" then return tr("ChoreNeedPetrol") end
    if id == "ashTool" then return tr("ChoreNeedAsh") end
    if id == "cutTool" then return tr("ChoreNeedCut") end
    return tr("ChoreNoSupply")
end

local function computeStatus(id, out)
    local function no(text)
        if out ~= nil then out.runnable = false end
        return text
    end
    local function yes(text)
        if out ~= nil then out.runnable = true end
        return text
    end
    if id == nil or not BridgeData.CHORE_SET[id] then return no(tr("ChoreOff")) end
    pruneBlacklist()
    local h = home()
    if h == nil then return no(tr("ChoreNoHome")) end
    if not S.armed then return no(tr("ChoreOff")) end
    if not on(id) then return no(tr("ChoreOff")) end
    local row = ROWS[id]
    if row ~= nil and row.group ~= nil and not shown(row.group) then return no(tr("ChoreOff")) end
    if id == "corpses" then
        local spot = BridgeData.corpseSpotOf(Bridge.store)
        if spot == nil then return no(tr("ChoreNoPile")) end
        local sq = nil
        pcall(function() sq = getCell():getGridSquare(spot.x, spot.y, spot.z) end)
        if sq == nil then return no(tr("ChoreNoPile")) end
    end
    local now = Bridge.time or 0
    local nowHrs = nowH()
    if id == "roam" then
        local roaming = (S.running ~= nil and S.running.row == "roam")
            or (S.lastIdle == "roam" and now < (S.nextIdleAt or 0))
        if roaming then return no(tr("ChoreRoaming")) end
    end
    if S.running ~= nil and S.running.row == id then return no(tr("ChoreRunning")) end
    if nowHrs < cooldownUntil(id) then
        return no(tr("ChoreCooldown", string.format("%.1f", cooldownUntil(id) - nowHrs)))
    end
    if id == "deposit" then
        local marks = 0
        if BridgeDeposit ~= nil and type(BridgeDeposit.markedCount) == "function" then
            pcall(function() marks = BridgeDeposit.markedCount() end)
        end
        if marks <= 0 then return no(tr("ChoreNoMarked")) end
        local n = 0
        if BridgeDeposit ~= nil and type(BridgeDeposit.storableItems) == "function" then
            local body = Bridge.body or BridgeData.owner()
            if body ~= nil then pcall(function() n = #BridgeDeposit.storableItems(body) end) end
        end
        if n <= 0 then return no(tr("ChoreNone")) end
        if nowHrs < retryUntil(id) then
            return no(tr("ChoreCooldown", string.format("%.1f", retryUntil(id) - nowHrs)))
        end
        return yes(tr("ChoreReady", n))
    end
    if row ~= nil and row.idle == true then
        local rec = Bridge.store
        local body = Bridge.body or BridgeData.owner()
        if id == "wash" then
            local dirty = 0
            if body ~= nil and BridgeWash ~= nil and BridgeWash.dirtyParts ~= nil then
                pcall(function() dirty = BridgeWash.dirtyParts(body, "self") end)
            end
            if dirty < WASH_MIN_DIRTY then return no(tr("ChoreCleanSelf")) end
        elseif id == "shower" then
            local tabas = false
            pcall(function() tabas = BridgeShower ~= nil and BridgeShower.isTabas() == true end)
            if not tabas then return no(tr("ChoreNoShower")) end
            local cd = sharedBathCooldownLeft()
            if cd > 0 then return no(tr("ChoreCooldown", string.format("%.1f", cd))) end
            if body ~= nil and showerTarget(body, h) == nil then return no(tr("ChoreNoShower")) end
        elseif id == "bath" then
            local tabas = false
            pcall(function() tabas = BridgeBath ~= nil and BridgeBath.active() == true end)
            if not tabas then return no(tr("ChoreNoBath")) end
            local cd = sharedBathCooldownLeft()
            if cd > 0 then return no(tr("ChoreCooldown", string.format("%.1f", cd))) end
            if body ~= nil and bathTarget(body, h) == nil then return no(tr("ChoreNoBath")) end
        elseif id == "exercise" then
            local cd = 0
            pcall(function() cd = BridgeExercise.cooldownLeft(rec) end)
            if cd > 0 then return no(tr("ChoreCooldown", string.format("%.1f", cd))) end
            local tired = false
            pcall(function() tired = BridgeExercise.fatigue() > BridgeExercise.START_MAX_FATIGUE end)
            if tired then return no(tr("ChoreTired")) end
        elseif id == "read" then
            if body == nil or idleBook(body) == nil then return no(tr("ChoreNoBook")) end
        elseif id == "brush" then
            local cd = 0
            pcall(function() cd = BridgeTask.brushCooldownLeft(rec) end)
            if cd > 0 then return no(tr("ChoreCooldown", string.format("%.1f", cd))) end
            if body == nil then return no(tr("ChoreNoBrush")) end
            if BridgeTask.brushItem(body) == nil
                    and not (BridgeFetch ~= nil and BridgeFetch.findItem ~= nil and BridgeFetch.findItem("toothbrush") ~= nil) then
                return no(tr("ChoreNoBrush"))
            end
            if brushSinkTarget(body, h) == nil then return no(tr("ChoreNoSink")) end
        elseif id == "smoke" then
            local cd = 0
            pcall(function() cd = BridgeTask.smokeCooldownLeft(rec) end)
            if cd > 0 then return no(tr("ChoreCooldown", string.format("%.1f", cd))) end
            if body == nil then return no(tr("ChoreNoSmoke")) end
            if BridgeTask.smokePick(body) == nil
                    and not fetchHas("cigarette") then
                return no(tr("ChoreNoSmoke"))
            end
            if select(1, BridgeTask.smokeFireSource(body)) == nil
                    and not fetchHas("lighter") then
                return no(tr("ChoreNoLighter"))
            end
        elseif id == "sit" then
            local seats = 0
            if body ~= nil then
                local list = seatTargets(body, h)
                seats = #list
            end
            if seats <= 0 then
                local ground = nil
                if body ~= nil and BridgeTask ~= nil and type(BridgeTask.sitGroundSpot) == "function" then
                    pcall(function() ground = BridgeTask.sitGroundSpot(body) end)
                end
                if ground == nil then return no(tr("ChoreNone")) end
            end
        end
        if nowHrs < retryUntil(id) then
            return no(tr("ChoreCooldown", string.format("%.1f", retryUntil(id) - nowHrs)))
        end
        return yes(tr("ChoreIdleReady"))
    end
    local kind = choreKind(id)
    if kind == nil then return no(tr("ChoreOff")) end
    if id == "lightsOn" or id == "lightsOff" then
        local hod = hourOfDay()
        if hod ~= nil and not inWindow(id, hod) then return no(tr("ChoreOutsideHours")) end
        local list = collectOnDemand(id, kind, h, currentZ())
        if #list == 0 then return no(tr("ChoreNone")) end
        if nowHrs < retryUntil(id) then
            return no(tr("ChoreCooldown", string.format("%.1f", retryUntil(id) - nowHrs)))
        end
        return yes(tr("ChoreReady", #list))
    end
    local sh = S.scan[id]
    if sh == nil or sh.ready ~= true then return no(tr("ChoreScan")) end
    local list = filterList(id, sh.list, h, currentZ())
    local black, blackUntil = 0, 0
    for i = 1, #sh.list do
        local key = targetKey(sh.list[i])
        if key ~= nil and S.blacklist[key] ~= nil then
            black = black + 1
            if S.blacklist[key] > blackUntil then blackUntil = S.blacklist[key] end
        end
    end
    local blackMin = string.format("%.0f", math.max(0, blackUntil - now) / (60 * FLOOR))
    if #list == 0 then
        if #sh.list > 0 and black >= #sh.list then
            return no(tr("ChoreUnreachable", blackMin))
        end
        if #sh.list > 0 then
            local blocked = false
            local z = currentZ()
            for i = 1, #sh.list do
                local _, _, tz = targetPos(sh.list[i])
                if tz ~= nil and tz ~= z and not floorReachable(h, z, tz) then blocked = true break end
            end
            if blocked then return no(tr("ChoreNoStairs")) end
        end
        return no(tr("ChoreNone"))
    end
    if black >= #sh.list then
        return no(tr("ChoreUnreachable", blackMin))
    end
    if BridgeFetch ~= nil and type(BridgeFetch.jobMissing) == "function" then
        local missing = nil
        pcall(function() missing = BridgeFetch.jobMissing(kind, list) end)
        if type(missing) == "table" and #missing > 0 then return no(supplyStatus(missing)) end
    end
    if nowHrs < retryUntil(id) then
        return no(tr("ChoreCooldown", string.format("%.1f", retryUntil(id) - nowHrs)))
    end
    return yes(tr("ChoreReady", #list))
end

function BridgeChores.status(id)
    if type(id) ~= "string" then return computeStatus(id) end
    local now = nowMs()
    local hit = S.statusCache[id]
    if hit ~= nil and (now - (hit.at or 0)) < 2000 then return hit.text end
    local out = {}
    local text = computeStatus(id, out)
    S.statusCache[id] = { at = now, text = text, runnable = out.runnable == true }
    return text
end

function BridgeChores.runnable(id)
    if type(id) ~= "string" then return false end
    local now = nowMs()
    local hit = S.statusCache[id]
    if hit == nil or (now - (hit.at or 0)) >= 2000 then
        local out = {}
        local text = computeStatus(id, out)
        hit = { at = now, text = text, runnable = out.runnable == true }
        S.statusCache[id] = hit
    end
    return hit.runnable == true
end

function BridgeChores.cooldownLeft(id)
    local now = nowH()
    local cd = math.max(0, cooldownUntil(id) - now)
    local rt = math.max(0, retryUntil(id) - now)
    if rt > cd then cd = rt end
    local hours = cd
    if id == "shower" or id == "bath" then
        local shared = 0
        pcall(function() shared = sharedBathCooldownLeft() end)
        if shared > hours then hours = shared end
    elseif id == "smoke" and BridgeTask ~= nil and type(BridgeTask.smokeCooldownLeft) == "function" then
        local smoke = 0
        pcall(function() smoke = tonumber(BridgeTask.smokeCooldownLeft(Bridge.store)) or 0 end)
        if smoke > hours then hours = smoke end
    elseif id == "brush" and BridgeTask ~= nil and type(BridgeTask.brushCooldownLeft) == "function" then
        local brush = 0
        pcall(function() brush = tonumber(BridgeTask.brushCooldownLeft(Bridge.store)) or 0 end)
        if brush > hours then hours = brush end
    elseif id == "exercise" and BridgeExercise ~= nil and type(BridgeExercise.cooldownLeft) == "function" then
        local ex = 0
        pcall(function() ex = tonumber(BridgeExercise.cooldownLeft(Bridge.store)) or 0 end)
        if ex > hours then hours = ex end
    end
    return hours
end

function BridgeChores.isRunning()
    return S.running ~= nil
end

function BridgeChores.isArmed()
    return S.armed == true
end

function BridgeChores.diag()
    local now = Bridge.time or 0
    if now < (S.diagAt or 0) + 10 * FLOOR then return end
    S.diagAt = now
    local parts = { "row=" .. tostring(S.running and S.running.row or "-") }
    for i = 1, #BridgeData.CHORE_IDS do
        local id = BridgeData.CHORE_IDS[i]
        local sh = S.scan[id]
        if sh ~= nil then
            parts[#parts + 1] = string.format("%s:%s/%d", id, sh.ready and "r" or "p", #sh.list)
        end
    end
    log(table.concat(parts, " "))
end

function BridgeChores.debugLine(id)
    local row = ROWS[id]
    if row == nil then return tostring(id) .. " unknown" end
    local now = nowH()
    local cd = math.max(0, cooldownUntil(id) - now)
    local rt = math.max(0, retryUntil(id) - now)
    local sh = S.scan[id]
    local ready, raw, filtered = "none", 0, 0
    if sh ~= nil then
        ready = sh.ready and "ready" or "partial"
        raw = #sh.list
        local h = home()
        if h ~= nil then filtered = #filterList(id, sh.list, h, currentZ()) end
    end
    local bl = 0
    if sh ~= nil then
        for i = 1, #sh.list do
            local key = targetKey(sh.list[i])
            if key ~= nil and S.blacklist[key] ~= nil then bl = bl + 1 end
        end
    end
    local win = ""
    if id == "lightsOn" or id == "lightsOff" then
        local from, to = BridgeData.lightWindowOf(Bridge.store, id)
        if from ~= nil and to ~= nil then win = string.format(" win=%02d-%02d", from, to) end
    end
    return string.format("%s on=%s kind=%s cd=%.1fh retry=%.1fh fails=%d scan=%s/%d targets=%d bl=%d%s",
        id, tostring(on(id)), tostring(choreKind(id) or "-"), cd, rt, tonumber(S.fails[id]) or 0,
        ready, raw, filtered, bl, win)
end

function BridgeChores.debugText()
    local out = { "running=" .. tostring(S.running and S.running.row or "-")
        .. " waiting=" .. tostring(S.waiting and S.waiting.row or "-")
        .. " danger=" .. tostring(S.danger == true)
        .. " scans=" .. tostring(S.scanCount) }
    for i = 1, #BridgeData.CHORE_IDS do out[#out + 1] = BridgeChores.debugLine(BridgeData.CHORE_IDS[i]) end
    return table.concat(out, "\n")
end

function BridgeChores.debugReset(scope)
    scope = tostring(scope or "all")
    local function clearRow(id)
        S.cooldown[id] = nil
        S.retry[id] = nil
        S.fails[id] = nil
        S.statusCache[id] = nil
    end
    if scope == "all" then
        S.cooldown = {}
        S.retry = {}
        S.fails = {}
        S.statusCache = {}
        S.nextIdleAt = 0
        S.nextDecisionAt = 0
        S.lastIdle = nil
        S.seatKey, S.seatList = nil, nil
        S.showerKey, S.showerObj, S.showerSq = nil, nil, nil
        S.bathKey, S.bathObj, S.bathTub, S.bathSq, S.bathFacing = nil, nil, nil, nil, nil
    elseif scope == "idle" then
        S.nextIdleAt = 0
        S.lastIdle = nil
        S.seatKey, S.seatList = nil, nil
        S.showerKey, S.showerObj, S.showerSq = nil, nil, nil
        S.bathKey, S.bathObj, S.bathTub, S.bathSq, S.bathFacing = nil, nil, nil, nil, nil
        for _, id in ipairs({ "wash", "shower", "bath", "exercise", "sit", "read", "brush", "smoke", "roam" }) do clearRow(id) end
    elseif BridgeData.CHORE_SET[scope] then
        clearRow(scope)
    else
        return "chores reset [all|idle|" .. table.concat(BridgeData.CHORE_IDS, "|") .. "]"
    end
    log("debug reset " .. scope)
    return "reset " .. scope
end

function BridgeChores.debugClearBlacklist()
    S.blacklist = {}
    S.statusCache = {}
    log("debug blacklist cleared")
    return "blacklist cleared"
end

function BridgeChores.debugRescan(scope)
    scope = tostring(scope or "all")
    if BridgeData.CHORE_SET[scope] then
        invalidateRow(scope)
        S.statusCache[scope] = nil
        if BridgeWorkSelect ~= nil and type(BridgeWorkSelect.clearChunks) == "function" then
            pcall(BridgeWorkSelect.clearChunks)
        end
        S.seatKey, S.seatList = nil, nil
        S.showerKey, S.showerObj, S.showerSq = nil, nil, nil
        S.bathKey, S.bathObj, S.bathTub, S.bathSq, S.bathFacing = nil, nil, nil, nil, nil
        log("debug rescan " .. scope)
        return "rescan " .. scope
    end
    for i = 1, #SCAN_ROWS do invalidateRow(SCAN_ROWS[i]) end
    S.statusCache = {}
    S.scanReady = false
    if BridgeWorkSelect ~= nil and type(BridgeWorkSelect.clearChunks) == "function" then
        pcall(BridgeWorkSelect.clearChunks)
    end
    S.seatKey, S.seatList = nil, nil
    S.seatReady = false
    S.seatChunks = {}
    S.anchorChunks = {}
    S.seatDirty = {}
    S.seatNextRefresh = 0
    S.showerKey, S.showerObj, S.showerSq = nil, nil, nil
    S.bathKey, S.bathObj, S.bathTub, S.bathSq, S.bathFacing = nil, nil, nil, nil, nil
    log("debug rescan all")
    return "rescan all"
end

function BridgeChores.debugCancel()
    local r = S.running
    local w = S.waiting
    local active = BridgeTask ~= nil and BridgeTask.active == true
    local washing = BridgeWash ~= nil and BridgeWash.busy ~= nil and BridgeWash.busy()
    local pending = BridgeTask ~= nil and BridgeTask.pendingStart ~= nil
    local activeKind = active and BridgeTask ~= nil and BridgeTask.kind or nil
    local had = r ~= nil or w ~= nil or active or washing or pending

    if washing then
        pcall(function() BridgeWash.stop("debug") end)
    end
    if active then
        pcall(function() BridgeTask.cancel("debug") end)
    end
    if BridgeTask ~= nil and BridgeTask.pendingStart ~= nil then
        BridgeTask.pendingStart = nil
    end
    local now = Bridge.time or 0
    local stopped = r ~= nil and r.row or (w ~= nil and w.row or nil)
    if stopped == nil and activeKind ~= nil then stopped = activeKind end
    if stopped == nil and washing then stopped = "wash" end
    S.running, S.waiting = nil, nil
    if Bridge.target ~= nil then Bridge.target = nil end
    if stopped ~= nil then
        BridgeChores.noteManualStop(stopped)
        S.statusCache[stopped] = nil
    end
    S.forceRoam = false
    S.nextDecisionAt = now + 60 * FLOOR
    S.nextIdleAt = now + 5 * 60 * FLOOR
    log("debug cancel " .. tostring(had) .. " stopped=" .. tostring(stopped))
    return had and "cancelled" or "nothing running"
end

function BridgeChores.debugForce(id, index)
    if type(id) ~= "string" or not BridgeData.CHORE_SET[id] then return "bad chore: " .. tostring(id) end
    if Bridge == nil or Bridge.store == nil then return "not ready" end
    if Bridge.mode ~= "home" then return "not home" end
    if BridgeData.choreOn(Bridge.store, id) ~= true then return "chore off" end
    BridgeChores.arm()
    if BridgeTask == nil then return "task not loaded" end
    local row0 = ROWS[id]
    if id ~= "deposit" and row0 ~= nil and row0.idle ~= true then
        if choreKind(id) == nil then return "disabled" end
        if ON_DEMAND[id] ~= true then
            local sh0 = S.scan[id]
            if sh0 == nil or #sh0.list == 0 then
                invalidateRow(id)
                S.statusCache[id] = nil
                return "scanning"
            end
        end
    end
    local active = BridgeTask.active == true
    local washing = BridgeWash ~= nil and BridgeWash.busy ~= nil and BridgeWash.busy()
    local pending = BridgeTask.pendingStart ~= nil
    if active or washing or pending or S.running ~= nil or S.waiting ~= nil then
        local runningRow = S.running ~= nil and S.running.row or nil
        if runningRow == nil and active and BridgeTask.kind ~= nil then runningRow = BridgeTask.kind end
        if runningRow == id then return "already running" end
        BridgeChores.debugCancel()
    end
    local body = Bridge.alive ~= nil and Bridge.alive() and Bridge.body or nil
    if body == nil then return "no body" end
    if Bridge.drivable ~= nil and Bridge.drivable() ~= true then return "not drivable" end
    local h = home()
    if h == nil then return "no home" end
    if threat(body) then return "danger" end

    local now = Bridge.time or 0
    local row = ROWS[id]
    local ok, res
    if id == "deposit" then
        local dok, dres = startDeposit(body, h, now, true)
        local out = tostring(dres or (dok and "started" or "failed"))
        S.statusCache[id] = nil
        log("debug force " .. id .. " -> " .. out)
        return out
    end
    if row ~= nil and row.idle == true then
        if id ~= "roam" then S.forceRoam = false end
            ok, res = startIdle(id, body, h, now, true)
            if id == "roam" then S.forceRoam = false end
            if ok == true then
                S.manualHoldUntil = (Bridge.time or 0) + MANUAL_HOLD_TIME
                log(string.format("manual hold %s %.2fh until %.0f", tostring(id),
                    MANUAL_HOLD_HOURS, S.manualHoldUntil))
            end
    else
        S.forceRoam = false
        local kind = choreKind(id)
        if kind == nil then return "disabled" end
        local z = bodyZ(body)
        local onDemand = ON_DEMAND[id] == true
        local corpseRow = (id == "corpses")
        local list = nil
        if onDemand then
            list = collectOnDemand(id, kind, h, z)
        elseif corpseRow then
            list = {}
            if BridgeWorkSelect ~= nil and type(BridgeWorkSelect.corpsesIn) == "function" then
                local floors = nil
                pcall(function() floors = BridgeHome.includedFloors(h, BridgeHome.allFloorsOn()) end)
                if type(floors) ~= "table" or #floors == 0 then floors = { z } end
                local ordered = {}
                for _, fz in ipairs(floors) do if fz == z then ordered[#ordered + 1] = fz end end
                for _, fz in ipairs(floors) do if fz ~= z then ordered[#ordered + 1] = fz end end
                for _, fz in ipairs(ordered) do
                    local rect = { x1 = h.x, y1 = h.y, x2 = h.x + h.w - 1, y2 = h.y + h.h - 1, z = fz }
                    local got = nil
                    pcall(function() got = BridgeWorkSelect.corpsesIn(rect) end)
                    if got ~= nil and #got > 0 then
                        got = filterList("corpses", got, h, z)
                        if #got > 0 then list = got break end
                    end
                end
            end
        else
            local sh = S.scan[id]
            if sh == nil or #sh.list == 0 then
                invalidateRow(id)
                S.statusCache[id] = nil
                return "scanning"
            end
            list = filterList(id, sh.list, h, z)
        end
        if index ~= nil then
            local n = tonumber(index)
            local one = n ~= nil and list[n] or nil
            if one == nil then return "bad target: " .. tostring(index) end
            list = { one }
        end
        if #list == 0 then
            local key = nil
            if id == "clean" then key = "JobNoStains"
            elseif id == "corpses" then key = "JobNoCorpses"
            elseif id == "closeWindows" then key = "JobNoWindowsClose"
            elseif id == "closeCurtains" then key = "JobNoCurtainsClose"
            elseif id == "lightsOn" or id == "lightsOff" then key = "JobNoLights"
            end
            if key ~= nil and Bridge ~= nil and type(Bridge.speak) == "function" then
                pcall(Bridge.speak, key)
            end
            return "no targets"
        end
        local dest = nil
        if id == "corpses" then dest = BridgeData.corpseSpotOf(Bridge.store) end
        ok, res = startRow(body, { row = id, kind = kind, list = list, need = #list, dest = dest }, h, false, false)
    end
    local out = tostring(res or (ok and "started" or "failed"))
    S.statusCache[id] = nil
    log("debug force " .. id .. " -> " .. out)
    return out
end

function BridgeChores.debugNext()
    if Bridge == nil or Bridge.store == nil then return "not ready" end
    if Bridge.mode ~= "home" then return "not home" end
    BridgeChores.arm()
    if BridgeTask == nil then return "task not loaded" end
    if BridgeTask.active == true or BridgeTask.pendingStart ~= nil
            or (BridgeWash ~= nil and BridgeWash.busy ~= nil and BridgeWash.busy())
            or S.running ~= nil or S.waiting ~= nil then
        BridgeChores.debugCancel()
    end
    local body = Bridge.alive ~= nil and Bridge.alive() and Bridge.body or nil
    if body == nil then return "no body" end
    if Bridge.drivable ~= nil and Bridge.drivable() ~= true then return "not drivable" end
    local h = home()
    if h == nil then return "no home" end
    if threat(body) then return "danger" end
    local cands = candidates(body)
    if #cands == 0 then return "no candidates" end
    local ok, res = startRow(body, cands[1], h, false, false)
    local out = tostring(res or (ok and "started" or "failed"))
    log("debug next " .. tostring(cands[1].row) .. " -> " .. out)
    return out
end

function BridgeChores.debugTargets(id)
    if type(id) ~= "string" or not BridgeData.CHORE_SET[id] then return "bad chore: " .. tostring(id) end
    local h = home()
    if h == nil then return "no home" end
    local sh = S.scan[id]
    if sh == nil or #sh.list == 0 then return "no targets cached" end
    local list = filterList(id, sh.list, h, currentZ())
    if #list == 0 then return "no reachable targets" end
    local out = {}
    for i = 1, #list do
        local x, y, z = targetPos(list[i])
        if x ~= nil then
            local key = x .. ":" .. y .. ":" .. z
            local bl = S.blacklist[key] ~= nil and " blacklisted" or ""
            out[#out + 1] = i .. ": " .. x .. "," .. y .. ",z" .. z .. bl
        end
    end
    return table.concat(out, "; ")
end

function BridgeChores.chunkDump()
    local parts = {}
    if BridgeWorkSelect ~= nil and type(BridgeWorkSelect.chunkStats) == "table" then
        local s = BridgeWorkSelect.chunkStats
        parts[#parts + 1] = string.format("obj rebuild=%d hit=%d squares=%d",
            tonumber(s.rebuild) or 0, tonumber(s.hit) or 0, tonumber(s.squares) or 0)
    end
    if BridgeGardening ~= nil and type(BridgeGardening.chunkStats) == "table" then
        local s = BridgeGardening.chunkStats
        parts[#parts + 1] = string.format("plant rebuild=%d hit=%d ttl0=%d plants=%d",
            tonumber(s.rebuild) or 0, tonumber(s.hit) or 0, tonumber(s.ttl0) or 0, tonumber(s.plants) or 0)
    end
    if #parts == 0 then return "chunkdump: no stats" end
    return "chunkdump " .. table.concat(parts, " ")
end

function BridgeChores.command(parts)
    local sub = parts ~= nil and parts[3] or "status"
    local arg = parts ~= nil and parts[4] or nil
    if sub == nil or sub == "status" then return BridgeChores.statusText() end
    if sub == "selftest" then return BridgeChores.selftest() end
    if sub == "on" or sub == "off" then
        if Bridge.setChore ~= nil then return Bridge.setChore(arg, sub == "on") end
        return "chores not ready"
    end
    if sub == "debug" then
        if arg ~= nil then return BridgeChores.debugLine(arg) end
        return BridgeChores.debugText()
    end
    if sub == "reset" then return BridgeChores.debugReset(arg or "all") end
    if sub == "blacklist" and arg == "clear" then return BridgeChores.debugClearBlacklist() end
    if sub == "rescan" then return BridgeChores.debugRescan(arg or "all") end
    if sub == "cancel" then return BridgeChores.debugCancel() end
    if sub == "force" then return BridgeChores.debugForce(arg, parts ~= nil and parts[5] or nil) end
    if sub == "next" then return BridgeChores.debugNext() end
    if sub == "targets" then return BridgeChores.debugTargets(arg) end
    if sub == "chunkdump" then return BridgeChores.chunkDump() end
    return "chores [status|debug [id]|reset [all|idle|id]|blacklist clear|rescan [all|id]|cancel|force <id> [n]|next|targets <id>|chunkdump|on <id>|off <id>|selftest]"
end

function BridgeChores.invalidate()
    S.scan = {}
    S.plans = {}
    S.planKey = nil
    S.planX, S.planY, S.planW, S.planH, S.planZ, S.planAll = nil, nil, nil, nil, nil, nil
    S.homeKey = nil
    S.links = nil
    S.linkKey = nil
    S.stair = {}
    S.statusCache = {}
end

function BridgeChores.clearStatus()
    S.statusCache = {}
end

local function check(name, got, want, fails, checks)
    checks.n = checks.n + 1
    if got ~= want then fails[#fails + 1] = name .. " got=" .. tostring(got) .. " want=" .. tostring(want) end
end

function BridgeChores.selftest()
    if BridgeData == nil then return "choresselftest FAIL no BridgeData" end
    local fails, checks = {}, { n = 0 }
    local clean = BridgeData.cleanChores({ tend = false, yard = true, bogus = true, harvest = "yes" })
    check("clean bogus", clean.bogus, nil, fails, checks)
    check("clean string", clean.harvest, nil, fails, checks)
    check("clean tend", clean.tend, false, fails, checks)
    check("clean yard", clean.yard, true, fails, checks)
    check("choreOn default on", BridgeData.choreOn({}, "clean"), true, fails, checks)
    check("choreOn default off", BridgeData.choreOn({}, "yard"), false, fails, checks)
    check("tend default off", BridgeData.choreOn({}, "tend"), false, fails, checks)
    check("deposit registered", BridgeData.CHORE_SET.deposit, true, fails, checks)
    check("deposit default on", BridgeData.choreOn({}, "deposit"), true, fails, checks)
    check("closeWindows registered", BridgeData.CHORE_SET.closeWindows, true, fails, checks)
    check("closeWindows default on", BridgeData.choreOn({}, "closeWindows"), true, fails, checks)
    check("closeCurtains registered", BridgeData.CHORE_SET.closeCurtains, true, fails, checks)
    check("closeCurtains default off", BridgeData.choreOn({}, "closeCurtains"), false, fails, checks)
    check("read default on", BridgeData.choreOn({}, "read"), true, fails, checks)
    check("brush default on", BridgeData.choreOn({}, "brush"), true, fails, checks)
    check("smoke default off", BridgeData.choreOn({}, "smoke"), false, fails, checks)
    check("choreOn stored on", BridgeData.choreOn({ chores = { yard = true } }, "yard"), true, fails, checks)
    check("choreOn stored off", BridgeData.choreOn({ chores = { tend = false } }, "tend"), false, fails, checks)
    check("backoff 1", backoff(1), START_FAIL, fails, checks)
    check("backoff cap", backoff(20), START_FAIL_CAP, fails, checks)
    check("chunk base", BridgeChores.chunkStart(0, 10, 8), 8, fails, checks)
    check("chunk first", BridgeChores.chunkStart(4, 4, 8), 4, fails, checks)
    check("chunk edge", BridgeChores.chunkStart(4, 11, 8), 4, fails, checks)
    check("chunk next", BridgeChores.chunkStart(4, 12, 8), 12, fails, checks)
    local a = { group = 1, weight = 1, need = 1, same = false, dist = 1 }
    local b = { group = 2, weight = 99, need = 99, same = true, dist = 0 }
    check("group first", compareCands(a, b), true, fails, checks)
    local c = { group = 1, weight = 2, need = 1, same = false, dist = 50 }
    check("weight second", compareCands(c, a), true, fails, checks)
    check("lightsOn registered", BridgeData.CHORE_SET.lightsOn, true, fails, checks)
    check("lightsOff registered", BridgeData.CHORE_SET.lightsOff, true, fails, checks)
    check("lightsOn default off", BridgeData.choreOn({}, "lightsOn"), false, fails, checks)
    check("lightsOff default off", BridgeData.choreOn({}, "lightsOff"), false, fails, checks)
    check("cleanLightHours non-table", BridgeData.cleanLightHours("x"), nil, fails, checks)
    local clamped = BridgeData.cleanLightHours({ lightsOn = { from = 99, to = -5 } })
    check("cleanLightHours clamp from", clamped.lightsOn.from, 23, fails, checks)
    check("cleanLightHours clamp to", clamped.lightsOn.to, 0, fails, checks)
    local def = BridgeData.lightHoursOf({})
    check("light default on from", def.lightsOn.from, 19, fails, checks)
    check("light default on to", def.lightsOn.to, 7, fails, checks)
    check("light default off from", def.lightsOff.from, 7, fails, checks)
    check("light default off to", def.lightsOff.to, 19, fails, checks)
    local over = BridgeData.lightHoursOf({ lightHours = { lightsOff = { from = 22, to = 3 } } })
    check("light overlay from", over.lightsOff.from, 22, fails, checks)
    check("light overlay keeps default", over.lightsOn.from, 19, fails, checks)
    check("lightWindowOf bad id", select(1, BridgeData.lightWindowOf({}, "chop")), nil, fails, checks)
    check("window inside", inWindow("lightsOn", 20), true, fails, checks)
    check("window wraps", inWindow("lightsOn", 3), true, fails, checks)
    check("window outside", inWindow("lightsOn", 12), false, fails, checks)
    local keepStore = Bridge.store
    Bridge.store = { lightHours = { lightsOff = { from = 12, to = 12 } } }
    check("window equal hours", inWindow("lightsOff", 12), false, fails, checks)
    Bridge.store = keepStore
    if #fails == 0 then return "choresselftest PASS " .. tostring(checks.n) end
    return "choresselftest FAIL " .. table.concat(fails, "; ")
end

if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeChores] loaded") end
