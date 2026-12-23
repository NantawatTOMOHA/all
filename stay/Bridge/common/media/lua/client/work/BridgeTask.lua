BridgeTask = BridgeTask or {}

BridgeTask.jobSeq = BridgeTask.jobSeq or 0

BridgeTask.ENABLED = 1
BridgeTask.TREECUTTING_ENABLED = 1
BridgeTask.CLEANING_ENABLED = 1
BridgeTask.CLEARING_ENABLED = 1
BridgeTask.LOOTING_ENABLED = 1
BridgeTask.SIT_ENABLED = 1
BridgeTask.LAY_ENABLED = 1
BridgeTask.LADDER_ENABLED = 1
BridgeTask.MOVE_CORPSES_ENABLED = 1
BridgeTask.DEPOSIT_ENABLED = 1
BridgeTask.HARVESTING_ENABLED = 1
BridgeTask.FURROWS_ENABLED = 1
BridgeTask.SOWING_ENABLED = 1
BridgeTask.WATER_PLANTS_ENABLED = 1
BridgeTask.FEED_PLANTS_ENABLED = 1
BridgeTask.TEND_ENABLED = 1
BridgeTask.PET_ANIMALS_ENABLED = 1
BridgeTask.ANIMAL_PRODUCTS_ENABLED = 1
BridgeTask.TROUGHS_ENABLED = 1
BridgeTask.HUTCHCARE_ENABLED = 1


local K = {}
K.SECOND = 60
K.MINUTE = 60 * K.SECOND

local U = {}
function U.ffMult()
    local m = 1
    pcall(function() m = getGameTime():getTrueMultiplier() end)
    if type(m) ~= "number" or m < 1 then m = 1 end
    if m > 10 then m = 10 end
    return m
end
BridgeTask.ffMult = U.ffMult

function BridgeTask.troughSay(base)
    local pick = 1
    pcall(function() pick = ZombRand(1, 4) end)
    if pick < 1 or pick > 3 then pick = 1 end
    if pick == BridgeTask.troughLastLine then pick = pick % 3 + 1 end
    BridgeTask.troughLastLine = pick
    local key = base
    if pick == 2 then key = base .. "2" elseif pick == 3 then key = base .. "3" end
    if Bridge ~= nil and Bridge.speak ~= nil then pcall(Bridge.speak, key) end
end

function U.exhaustionProfile()
    local bf = rawget(_G, "BridgeFight")
    if bf ~= nil and type(bf.profile) == "function" then
        local ok, prof = pcall(bf.profile)
        if ok and prof ~= nil and type(prof.work) == "table" then return prof end
    end
    return nil
end

function U.workValue(key, fallback)
    local prof = U.exhaustionProfile()
    local value = prof ~= nil and prof.work[key] or nil
    if type(value) ~= "number" then return fallback end
    return value
end

BridgeTask.CHOP_RANGE = 1.45
BridgeTask.STOP_DIST = 0.9
BridgeTask.ROAM_DWELL_TICKS = 300
BridgeTask.TOGETHER_WAIT = 20 * K.SECOND
BridgeTask.SPOT_NUDGE = 0.42
BridgeTask.STALL_TICKS = 1.5 * K.SECOND
BridgeTask.DANGER_RADIUS = 6
BridgeTask.MIN_SWING = 0.2 * K.SECOND
BridgeTask.SWING_MAX = 200
BridgeTask.ATTACK_AT = 0.5 * K.SECOND
BridgeTask.CHOP_TIMEOUT = 30 * K.SECOND
BridgeTask.WALK_TIMEOUT = 20 * K.SECOND
BridgeTask.HOME_WATER_TTL = 600
BridgeTask.TROUGH_LOW = 0.5
BridgeTask.TROUGH_FEED_MAX = 50
BridgeTask.TROUGH_REACH = 1.45
BridgeTask.TROUGH_MAX_TRIPS = 60
BridgeTask.TROUGH_FEED_TRIP = 20
BridgeTask.TROUGH_GRASS_RADIUS = 12
BridgeTask.TROUGH_PENDING_TIMEOUT = 20 * K.SECOND
BridgeTask.HUTCH_REACH = 1.45
BridgeTask.HUTCH_DIRT = 10
BridgeTask.HUTCH_PENDING_TIMEOUT = 20 * K.SECOND
BridgeTask.HUTCH_POSE_PER_POINT = 8
BridgeTask.HUTCH_CHECK_POINT = 0.001
BridgeTask.HUTCH_WATER_POINT = 0.01
BridgeTask.HUTCH_WATER_POINT_CLEAN = 0.005
BridgeTask.LOOT_DESTS_TTL = 30
BridgeTask.LOOT_SRC_TTL = 120


BridgeTask.WALK_NO_PROGRESS = 5 * K.SECOND
BridgeTask.PATH_FAIL_LIMIT = 2
BridgeTask.JOB_SAY_MAX = 2
BridgeTask.WINDOW_TRY_LIMIT = 2
BridgeTask.WATCHDOG_ENABLED = true
BridgeTask.WATCHDOG_WINDOW = 60
BridgeTask.WATCHDOG_FLIPS = 24
BridgeTask.WATCHDOG_COOLDOWN = 600
BridgeTask.WATCHDOG_HELD = 600
BridgeTask.DIAG_GAP = 300


BridgeTask.SIT_RANGE = 0.35
BridgeTask.SIT_TIMEOUT = 20 * K.SECOND
BridgeTask.SIT_SETTLE = 0.30
BridgeTask.SIT_ANIM_MAX = 240

BridgeTask.READ_TEST = false
BridgeTask.FARM_DEBUG = false
BridgeTask.SIT_READ_ANIM = "SitChairRead"
BridgeTask.SIT_SLEEP_ANIM = "SitChairSleep"
BridgeTask.READ_PROP = "Bridge.ReadBookProp"
BridgeTask.STAND_READ_ANIM = "StandRead"
BridgeTask.SIT_GROUND_READ_ANIM = "SitGroundRead"
BridgeTask.READ_CHAIR_RADIUS = 8
BridgeTask.GROUND_READ_AVAILABLE = false


BridgeTask.ABORT_AFTER_FAILS = 3
BridgeTask.CHOP_ANIM = "NA_Chop"
BridgeTask.CHOP_ANIM_B = "NA_ChopB"


BridgeTask.CHOP_REST_AT = 0.90
BridgeTask.CHOP_REFUSE_STAMINA = 0.40
BridgeTask.CHOP_RESUME_STAMINA = 0.80
BridgeTask.CHOP_REST_SIT_DELAY = 2 * K.SECOND
BridgeTask.CHOP_RESUME_DELAY = 2 * K.SECOND
BridgeTask.CHOP_REST_SAY_RANGE = 20
BridgeTask.CHOP_REST_SAY_COOLDOWN = 30 * K.SECOND

BridgeTask.CLEAN_RANGE = 1.45


BridgeTask.SCRUB_FLOOR_SPONGE = "NA_ScrubFloorSponge"
BridgeTask.SCRUB_FLOOR_BROOM = "NA_ScrubFloorBroom"
BridgeTask.SCRUB_FLOOR_BRUSH = "NA_ScrubFloorBrush"
BridgeTask.SCRUB_WALL_SPONGE = "NA_ScrubWallSponge"
BridgeTask.SCRUB_WALL_BROOM = "NA_ScrubWallBroom"
BridgeTask.SCRUB_WALL_BRUSH = "NA_ScrubWallBrush"
BridgeTask.SCRUB_FLOOR_BY_TOOL = {
    Sponge = "NA_ScrubFloorSponge", Broom = "NA_ScrubFloorBroom", Brush = "NA_ScrubFloorBrush",
}
BridgeTask.SCRUB_WALL_BY_TOOL = {
    Sponge = "NA_ScrubWallSponge", Broom = "NA_ScrubWallBroom", Brush = "NA_ScrubWallBrush",
}


BridgeTask.RAKE_ANIM = "NA_Rake"

BridgeTask.DIG_FLOOR = "NA_DigShovel"
BridgeTask.DIG_ANIMS = {
    DigShovel = "NA_DigShovel", DigTrowel = "NA_DigTrowel",
    DigHoe = "NA_DigHoe", DigPickAxe = "NA_DigPickAxe", Dig = "NA_DigShovel",
}


BridgeTask.VINE_TIME = 100
BridgeTask.VINE_ANIMS = {
    Axe = "NA_RemoveBushAxe", LongBlade = "NA_RemoveBushLongBlade",
    Knife = "NA_RemoveBushKnife", Default = "NA_RemoveBush",
}


BridgeTask.CLEAR_RANGE = 1.45
BridgeTask.GRASS_TIME = 50
BridgeTask.BUSH_TIME = 100
BridgeTask.CLEAR_TIMEOUT = K.MINUTE
BridgeTask.CLEAR_SAY_COOLDOWN = 25 * K.SECOND
BridgeTask.GRASS_ANIM = "NA_RemoveGrass"
BridgeTask.GRASS_ENDURANCE = 0.006
BridgeTask.SCRUB_TIME = 2.5 * K.SECOND
BridgeTask.SCRUB_GUARD = 0.5 * K.SECOND
BridgeTask.SCRUB_TIMEOUT = K.MINUTE
BridgeTask.CLEAN_FLUID_PER_SQUARE = 0.025
BridgeTask.CLEAN_SAY_COOLDOWN = 25 * K.SECOND
BridgeTask.CHOP_SAY_COOLDOWN = 25 * K.SECOND


BridgeTask.CORPSE_RANGE = 1.45
BridgeTask.CORPSE_WALK_TIMEOUT = 20 * K.MINUTE
BridgeTask.CORPSE_WALK_OPTS = { timeout = BridgeTask.CORPSE_WALK_TIMEOUT, noProgress = math.huge }
BridgeTask.ROAM_WALK_OPTS = { timeout = 60 * K.SECOND, noProgress = 900 }
BridgeTask.CORPSE_PICKUP_MS = 90
BridgeTask.CORPSE_DROP_MS = 90

BridgeTask.CORPSE_HAUL_WALK = "SlowWalk"
BridgeTask.CORPSE_TIMEOUT = 30 * K.SECOND
BridgeTask.CORPSE_SAY_COOLDOWN = 30 * K.SECOND
BridgeTask.CORPSE_DROP_SEARCH = 3
BridgeTask.CORPSE_STAMINA_PER = 0.02
BridgeTask.CORPSE_STAMINA_PER_TILE = 0.002
BridgeTask.CORPSE_REFUSE_STAMINA = 0.40
BridgeTask.CORPSE_REST_AT = 0.90
BridgeTask.CORPSE_RESUME_STAMINA = 0.80
BridgeTask.CORPSE_REST_SIT_DELAY = 2 * K.SECOND
BridgeTask.CORPSE_RESUME_DELAY = 2 * K.SECOND
BridgeTask.CORPSE_REST_SAY_RANGE = 20
BridgeTask.CORPSE_REST_SAY_COOLDOWN = 30 * K.SECOND
BridgeTask.CORPSE_XP_STRENGTH = 2
BridgeTask.CORPSE_XP_FITNESS = 1


BridgeTask.PRY_ENABLED = 1
BridgeTask.PRY_ANIM = "NA_Pry"
BridgeTask.PRY_RANGE = 0.85
BridgeTask.PRY_TIME = 190
BridgeTask.PRY_DANGER_RADIUS = 2
BridgeTask.PRY_NOISE_RADIUS = 15
BridgeTask.PRY_NOISE_EVERY = 30
BridgeTask.PRY_STAMINA = 0.12
BridgeTask.PRY_STAMINA_MIN = 0.30
BridgeTask.PRY_CHANCE_FLOOR = 0.30
BridgeTask.PRY_CHANCE_K = 3
BridgeTask.PRY_SOUND_START = "CrowbarHit"
BridgeTask.PRY_SOUND_SUCCESS = "BreakBarricadePlank"
BridgeTask.PRY_SOUND_FAIL = "CrowbarBreak"
BridgeTask.PRY_SOUND_VEHICLE = "BreakBarricadeMetal"
BridgeTask.PRY_VEHICLE_RANGE = 1.2
BridgeTask.SMASH_ENABLED = 1
BridgeTask.SMASH_ANIM = "NA_WindowSmash"
BridgeTask.SMASH_RANGE = 0.9
BridgeTask.SMASH_VEHICLE_RANGE = 1.2
BridgeTask.SMASH_DANGER_RADIUS = BridgeTask.PRY_DANGER_RADIUS or 3.0
BridgeTask.SMASH_SOUND_START = "AttackShove"
BridgeTask.SMASH_SOUND_FAIL = "CrowbarBreak"


BridgeTask.DOORS_ENABLED = 1
BridgeTask.DOOR_HAND_OPEN = 10
BridgeTask.DOOR_HAND_CLOSE = 4
BridgeTask.DOOR_DANGER_RADIUS = 4
BridgeTask.DOOR_REACH = 0.9
BridgeTask.WINDOW_REACH = 0.9
BridgeTask.DOOR_ACT_GAP_OPEN = 20
BridgeTask.DOOR_ACT_GAP_CLOSE = 30
BridgeTask.WINDOWS_ENABLED = 1
BridgeTask.WINDOW_HAND_CLOSE = 20
BridgeTask.WINDOW_ACT_GAP_CLOSE = 30
BridgeTask.CURTAINS_ENABLED = 1
BridgeTask.LIGHTS_ENABLED = 1
BridgeTask.LIGHT_HAND_TICKS = 4
BridgeTask.LIGHT_ACT_GAP = 10


BridgeTask.CLEAN_SOUND = "CleanBloodScrub"
BridgeTask.CLEAN_SOUND_HAND = "CleanBloodBleach"
BridgeTask.ASH_SOUND = "Shoveling"
BridgeTask.WASH_REACH = 1
BridgeTask.WASH_GREET_TICKS = 90
BridgeTask.WASH_SOUND = "WashYourself"
BridgeTask.WASH_SOUND_EVERY = 120
BridgeTask.WASH_PASSES = 12

BridgeTask.BRUSH_TEETH_ENABLED = 1
BridgeTask.BRUSH_TICKS_MIN = 600
BridgeTask.BRUSH_TICKS_MAX = 960
BridgeTask.BRUSH_SOUND_EVERY = 180
BridgeTask.BRUSH_REACH = BridgeTask.WASH_REACH
BridgeTask.BRUSH_ANIM = "BrushTeeth"
BridgeTask.BRUSH_SOUND = "NA_BrushTeeth"
BridgeTask.BRUSH_ITEMS = {
    ["Base.Toothbrush"] = true,
    ["Base.MakeshiftToothbrush"] = true,
    ["Base.HomemadeToothbrush"] = true,
}

BridgeTask.SMOKE_ENABLED = 1
BridgeTask.SMOKE_TICKS = 460
BridgeTask.SMOKE_PUFFS = 3
BridgeTask.SMOKE_ANIM = "Smoke"
BridgeTask.SMOKE_SOUND = "Smoke"
BridgeTask.SMOKE_ITEMS = {
    ["CigaretteSingle"] = true,
    ["CigaretteRolled"] = true,
}

BridgeTask.EAT_ENABLED = 1
BridgeTask.EAT_TICKS = 360
BridgeTask.EAT_ANIM = "Eat"
BridgeTask.EAT_SOUND = "Eating"


BridgeTask.FILL_REACH = BridgeTask.WASH_REACH
BridgeTask.FILL_MAX_DIST = 1.6
BridgeTask.BATH_REACH = 1.5
BridgeTask.FILL_UNIT_TICKS = 100
BridgeTask.FILL_BASE_TICKS = 30
BridgeTask.FILL_SOUND_EVERY = 120
BridgeTask.FILL_MIN_TICKS = 60


BridgeTask.EMPTY_ANIM = "pourFluid"
BridgeTask.EMPTY_UNIT_TICKS = 100
BridgeTask.EMPTY_BASE_TICKS = 30
BridgeTask.EMPTY_MIN_TICKS = 60


BridgeTask.LOOT_LOW = "LootLow"
BridgeTask.LOOT_MID = "LootMid"
BridgeTask.ASH_PREFIX = "floors_burnt"
BridgeTask.GLASS_PREFIX = "brokenglass"
BridgeTask.GLASS_ITEM = "Base.BrokenGlass"


BridgeTask.LOOT_RANGE = 1.45
BridgeTask.LOOT_TIMEOUT = 30 * K.SECOND
BridgeTask.LOOT_TRANSFER_WAIT = 20 * K.SECOND
BridgeTask.LOOT_ITEM_TIME = 0.5 * K.SECOND
BridgeTask.LOOT_SAY_COOLDOWN = 25 * K.SECOND
BridgeTask.LOOT_SCAN_BUDGET = 200
BridgeTask.LOOT_BATCH_MAX = 20
BridgeTask.TRANSFER_WEIGHT_BUDGET = 3.0
BridgeTask.TRANSFER_MAX_BATCH = 100
BridgeTask.TRANSFER_MIN_BATCH = 1
BridgeTask.transferMode = "weight"
BridgeTask.OPENING_GIVE_UP = 15 * K.SECOND


BridgeTask.DIRT_PREFIXES = { "overlay_grime", "trash&junk", "trash_", "d_floorleaves", "d_trash", "LS_Scraps" }

BridgeTask.active = false
BridgeTask.state = "idle"
BridgeTask.kind = nil


function BridgeTask.idleChatBlocked()
    if not BridgeTask.active then return false end
    local k = BridgeTask.kind
    if k == "sit" then return false end
    if k == "lay" then return BridgeTask.laySleep == true end
    return true
end
BridgeTask.kinds = {}
BridgeTask.U = U
BridgeTask.K = K
if BridgeLadder ~= nil and BridgeLadder.kind ~= nil then
    BridgeTask.kinds.climbLadder = BridgeLadder.kind
end
BridgeTask.body = nil
BridgeTask.queue = {}
BridgeTask.current = nil
BridgeTask.prevMode = "follow"
BridgeTask.phase = nil
BridgeTask.smoke = nil
BridgeTask.nextJob = nil
BridgeTask.nextSwing = 0
BridgeTask.since = 0
BridgeTask.swings = 0
BridgeTask.info = "none"
BridgeTask.cleanApplied = {}
BridgeTask.cleanSpend = nil
BridgeTask.cleanSoundHandle = nil
BridgeTask.subHands = nil
BridgeTask.cleanHandsKey = nil
BridgeTask.cleanStowPending = false
BridgeTask.cleanDrawPending = false
BridgeTask.tools = {}
BridgeTask.toolsAt = {}
BridgeTask.cleanGearCache = {}
BridgeTask.cleanGearAt = {}
BridgeTask.cleanKindCache = nil
BridgeTask.cleanClassKey = nil
BridgeTask.cleanClassAt = nil
BridgeTask.cleanWallCache = nil
BridgeTask.plantKindCache = nil
BridgeTask.plantKindKey = nil
BridgeTask.plantKindAt = nil
BridgeTask.danger = nil
BridgeTask.dangerAt = nil
BridgeTask.washSink = nil
BridgeTask.washPhase = nil
BridgeTask.washSince = 0
BridgeTask.washTicks = nil
BridgeTask.washScope = nil
BridgeTask.fillSink = nil
BridgeTask.fillSource = nil
BridgeTask.refuel = nil
BridgeTask.fillPhase = nil
BridgeTask.fillSince = 0
BridgeTask.fillItems = nil
BridgeTask.fillItem = nil
BridgeTask.fillIndex = nil
BridgeTask.fillTicks = nil
BridgeTask.fillAmount = nil
BridgeTask.fillTainted = false
BridgeTask.fillSoundAt = nil
BridgeTask.fillSoundHandle = nil
BridgeTask.fillSoundEmitter = nil
BridgeTask.fillPourType = nil
BridgeTask.emptyItems = nil
BridgeTask.emptyItem = nil
BridgeTask.emptyIndex = nil
BridgeTask.emptyTicks = nil
BridgeTask.emptySince = 0
BridgeTask.emptySound = nil
BridgeTask.emptyEmitter = nil
BridgeTask.emptyPourType = nil
BridgeTask.clearNeedCut = nil
BridgeTask.chopRest = false
BridgeTask.chopRestSitAt = nil
BridgeTask.chopResumeAt = nil
BridgeTask.savedPrimary = nil
BridgeTask.savedSecondary = nil
BridgeTask.sitRead = nil
BridgeTask.sitBook = nil
BridgeTask.sitReadWanted = nil
BridgeTask.sitPageAt = nil
BridgeTask.lootList = nil
BridgeTask.lootIdx = nil
BridgeTask.lootPending = nil
BridgeTask.lootPendingAt = nil
BridgeTask.lootAct = nil
BridgeTask.lootSrc = nil
    BridgeTask.lootSettled = false
    BridgeTask.lootNextAt = nil
    BridgeTask.lootFullSaid = false
    BridgeTask.lootTook = 0
    BridgeTask.lootNames = nil
    BridgeTask.lootNoRoom = 0
    BridgeTask.lootFull = false
    BridgeTask.exercisePhase = nil
BridgeTask.exerciseRepAt = nil
BridgeTask.exerciseRepMark = nil
BridgeTask.exerciseBudget = nil
BridgeTask.exerciseMirror = nil
BridgeTask.exerciseAnim = nil
BridgeTask.exerciseSwitchReps = nil
BridgeTask.exerciseStopReason = nil


BridgeTask.corpseDest = nil
BridgeTask.carryCorpse = nil
BridgeTask.carrySource = nil
BridgeTask.corpsePhase = nil
BridgeTask.corpseStart = nil
BridgeTask.corpseRest = false
BridgeTask.corpseRestSitAt = nil
BridgeTask.corpseResumeAt = nil
BridgeTask.corpseDropSq = nil
BridgeTask.corpseFailSaid = false
BridgeTask.corpseCarried = 0

function U.log(text) if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeTask] " .. tostring(text)) end end
function U.warn(text) print("[BridgeTask] " .. tostring(text)) end

function U.doorDebugSq(body)
    local sq = nil
    pcall(function() sq = body ~= nil and body:getCurrentSquare() or nil end)
    if sq == nil then return "-" end
    return sq:getX() .. "," .. sq:getY()
end

function U.doorDebugDist(body, sq)
    if body == nil or sq == nil then return -1 end
    return math.sqrt((body:getX() - (sq:getX() + 0.5)) ^ 2 + (body:getY() - (sq:getY() + 0.5)) ^ 2)
end

function U.doorDebugState(body, door)
    if BridgeDoors == nil or BridgeDoors.debugInfo == nil then return "-" end
    local text = nil
    pcall(function() text = BridgeDoors.debugInfo(body, door) end)
    if type(text) == "string" and text ~= "" then return text end
    return "-"
end

function BridgeTask.clearCorpseState()
    BridgeTask.corpseDest = nil
    BridgeTask.carryCorpse = nil
    BridgeTask.carrySource = nil
    BridgeTask.corpsePhase = nil
    BridgeTask.corpseStart = nil
    BridgeTask.corpseRest = false
    BridgeTask.corpseRestSitAt = nil
    BridgeTask.corpseResumeAt = nil
    BridgeTask.corpseDropSq = nil
    BridgeTask.corpseFailSaid = false
    BridgeTask.corpseCarried = 0
end


function BridgeTask.noteCleanSpend(item)
    if item == nil then return end
    if type(BridgeTask.cleanSpend) ~= "table" then BridgeTask.cleanSpend = {} end
    for _, it in ipairs(BridgeTask.cleanSpend) do
        if it == item then return end
    end
    BridgeTask.cleanSpend[#BridgeTask.cleanSpend + 1] = item
end

function BridgeTask.chargeCleanSpend()
    local list = BridgeTask.cleanSpend
    BridgeTask.cleanSpend = nil
    if type(list) ~= "table" or #list == 0 then return end
    for _, item in ipairs(list) do
        pcall(function()
            local c = item:getFluidContainer()
            if c ~= nil then
                c:adjustAmount(c:getAmount() - (BridgeTask.CLEAN_FLUID_PER_SQUARE or 0.025))
                item:syncItemFields()
            end
        end)
    end

    if Bridge ~= nil and Bridge.itemsSpentAt == nil then Bridge.itemsSpentAt = Bridge.time or 0 end
end


local function restoreForcedWalk()
    if BridgeTask.forcedWalkSaved and BridgeMove ~= nil then
        BridgeMove.forcedWalk = BridgeTask.prevForcedWalk
    end
    BridgeTask.forcedWalkSaved = false
    if BridgeTask.blendSaved and BridgeMove ~= nil then
        BridgeMove.blendOverride = BridgeTask.prevBlendOverride
    end
    BridgeTask.blendSaved = false
end

function U.dist2(a, b)
    local dx, dy = a:getX() - b:getX(), a:getY() - b:getY()
    return math.sqrt(dx * dx + dy * dy)
end

local function usableAxe(item)
    local ok = false
    pcall(function()
        ok = item ~= nil and not item:isBroken()
            and ItemTag ~= nil and ItemTag.CHOP_TREE ~= nil and item:hasTag(ItemTag.CHOP_TREE)
    end)
    return ok
end

function BridgeTask.isDigTool(item)
    local ok = false
    pcall(function()
        ok = item ~= nil and not item:isBroken()
            and ItemTag ~= nil and ItemTag.DIG_PLOW ~= nil and item:hasTag(ItemTag.DIG_PLOW)
    end)
    return ok
end

function BridgeTask.findDigTool(body)
    if body == nil then return nil end
    local tool = nil
    pcall(function()
        local hand = body:getPrimaryHandItem()
        if BridgeTask.isDigTool(hand) then tool = hand return end
        local best, bestScore = nil, -1
        local inv = body:getInventory()
        if inv == nil or inv.getAllEvalRecurse == nil then return end
        local items = inv:getAllEvalRecurse(BridgeTask.isDigTool)
        if items ~= nil then
            local n = items:size()
            for i = 0, n - 1 do
                local it = items:get(i)
                local score = 0
                if it ~= nil and it.getCondition ~= nil then
                    local okScore, value = pcall(it.getCondition, it)
                    if okScore and type(value) == "number" then score = value end
                end
                if score > bestScore then best, bestScore = it, score end
            end
        end
        tool = best
    end)
    return tool
end

function BridgeTask.findAxe(body)
    if body == nil then return nil end
    local axe = nil
    pcall(function()
        local hand = body:getPrimaryHandItem()
        if usableAxe(hand) then axe = hand return end
        local best, bestScore = nil, -1
        local inv = body:getInventory()
        if inv == nil or inv.getAllEvalRecurse == nil then return end
        local items = inv:getAllEvalRecurse(usableAxe)
        if items ~= nil then
            local n = items:size()
            for i = 0, n - 1 do
                local it = items:get(i)
                local score = 0
                if it ~= nil and it.getTreeDamage ~= nil then
                    local okScore, value = pcall(it.getTreeDamage, it)
                    if okScore and type(value) == "number" then score = value end
                end
                if score > bestScore then best, bestScore = it, score end
            end
        end
        axe = best
    end)
    return axe
end

local function usableCrowbar(item)
    local ok = false
    pcall(function()
        if item == nil or item:isBroken() then return end
        if ItemTag ~= nil and ItemTag.CROWBAR ~= nil then
            ok = item:hasTag(ItemTag.CROWBAR) == true
            return
        end
        local type = tostring(item:getType() or "")
        local full = tostring(item:getFullType() or "")
        ok = string.find(type, "Crowbar", 1, true) ~= nil
            or string.find(full, "Crowbar", 1, true) ~= nil
    end)
    return ok
end

function BridgeTask.findCrowbar(body)
    if body == nil then return nil end
    local crowbar = nil
    pcall(function()
        local hand = body:getPrimaryHandItem()
        if usableCrowbar(hand) then crowbar = hand return end
        local inv = body:getInventory()
        if inv == nil or inv.getAllEvalRecurse == nil then return end
        local items = inv:getAllEvalRecurse(usableCrowbar)
        if items ~= nil and items:size() > 0 then crowbar = items:get(0) end
    end)
    return crowbar
end

function BridgeTask.resolvePryDoor(target)
    local door = nil
    if target == nil then return nil end
    pcall(function()
        local sq = getCell():getGridSquare(target.x, target.y, target.z)
        if sq == nil then return end
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            if o ~= nil then
                local isDoor = false
                pcall(function()
                    isDoor = instanceof(o, "IsoDoor")
                        or (instanceof(o, "IsoThumpable") and o:isDoor())
                end)
                if isDoor then
                    local closed, locked, bar = false, false, false
                    pcall(function() closed = not o:IsOpen() end)
                    locked = BridgeDoors ~= nil and BridgeDoors.isLockedAny(o) or false
                    pcall(function() bar = o:isBarricaded() end)
                    if closed and locked and not bar then door = o return end
                end
            end
        end
    end)
    return door
end

function BridgeTask.resolvePryVehicle(target)
    if target == nil or target.v == nil or target.part == nil then return nil end
    local part, vehicle = nil, nil
    pcall(function()
        vehicle = getVehicleById(tonumber(target.v))
        if vehicle == nil then return end
        local p = vehicle:getPartById(tostring(target.part))
        if p == nil or p:getDoor() == nil or p:getInventoryItem() == nil then return end
        local d = p:getDoor()
        if d:isOpen() or not d:isLocked() then return end
        part = p
    end)
    if part == nil then return nil end
    return part, vehicle
end

function BridgeTask.findSmashWeapon(body)
    if body == nil then return nil end
    local item = nil
    pcall(function() item = BridgeWeapon ~= nil and BridgeWeapon.bestOwn(body) or nil end)
    if item == nil then return nil end
    local ok = false
    pcall(function()
        ok = instanceof(item, "HandWeapon") and not item:isRanged()
    end)
    if not ok then return nil end
    return item
end

function BridgeTask.resolveSmashWindow(target)
    if target == nil then return nil end
    local window = nil
    pcall(function() window = U.windowObjectAt(target) end)
    if window == nil then return nil end
    local ok = false
    pcall(function()
        ok = not window:IsOpen()
            and not window:isSmashed()
            and not window:isBarricaded()
            and not window:isInvincible()
            and window:getObjectIndex() >= 0
    end)
    if not ok then return nil end
    return window
end

function BridgeTask.resolveSmashVehicle(target)
    if target == nil or target.v == nil or target.part == nil then return nil end
    local part, vehicle, window = nil, nil, nil
    pcall(function()
        vehicle = getVehicleById(tonumber(target.v))
        if vehicle == nil then return end
        part = vehicle:getPartById(tostring(target.part))
        if part == nil then return end
        window = part:getWindow()
        if window == nil then return end
        if window:isDestroyed() or window:isOpen() then
            part, window = nil, nil
        end
    end)
    if part == nil or window == nil then return nil end
    return part, vehicle, window
end

function BridgeTask.pryVehicleStand(body, vehicle, part)
    local stand = nil
    local seat = -1
    pcall(function() seat = part:getContainerSeatNumber() end)
    if seat ~= nil and seat >= 0 and BridgeCar ~= nil then
        local wx, wy = nil, nil
        pcall(function() wx, wy = BridgeCar.walkPoint(vehicle, seat) end)
        if wx ~= nil and wy ~= nil then
            local sq = nil
            pcall(function()
                sq = getCell():getGridSquare(math.floor(wx), math.floor(wy), math.floor(vehicle:getZ() + 0.01))
            end)
            if sq ~= nil and Bridge.standSquareOk(sq, body:getCurrentSquare()) then
                stand = { x = sq:getX(), y = sq:getY(), z = sq:getZ() }
            end
        end
        if stand == nil then
            local sq = nil
            pcall(function() sq = BridgeCar.doorSquare(vehicle, seat) end)
            if sq ~= nil then stand = { x = sq:getX(), y = sq:getY(), z = sq:getZ() } end
        end
    end
    if stand == nil then
        local c = nil
        pcall(function() c = vehicle:getAreaCenter(part:getArea()) end)
        if c ~= nil then
            stand = { x = math.floor(c:getX()), y = math.floor(c:getY()), z = math.floor(vehicle:getZ() + 0.01) }
        end
    end
    return stand
end


function U.doorInList(list, north)
    if list == nil then return nil end
    local n = 0
    pcall(function() n = list:size() end)
    for i = 0, n - 1 do
        local o = nil
        pcall(function() o = list:get(i) end)
        if o ~= nil and BridgeDoors ~= nil and BridgeDoors.isDoor(o) then
            local oNorth = false
            pcall(function() oNorth = o:getNorth() == true end)
            if north == nil or oNorth == north then return o end
        end
    end
    return nil
end


function BridgeTask.doorObjectAt(target)
    if target == nil then return nil end
    if target.x == nil or target.y == nil or target.z == nil then return nil end
    local sq = nil
    pcall(function() sq = getCell():getGridSquare(target.x, target.y, target.z) end)
    if sq == nil then return nil end
    local north = target.north
    local door = nil
    pcall(function() door = U.doorInList(sq:getObjects(), north) end)
    if door == nil then pcall(function() door = U.doorInList(sq:getSpecialObjects(), north) end) end
    if door == nil then pcall(function() door = U.doorInList(sq:getWorldObjects(), north) end) end
    return door
end


function BridgeTask.doorOpen(door)
    local dkey = nil
    pcall(function() dkey = BridgeDoors ~= nil and BridgeDoors.key(door) or nil end)
    local rec = dkey ~= nil and BridgeMove ~= nil and BridgeMove.doorState
        and BridgeMove.doorState[dkey] or nil
    if rec ~= nil and (Bridge.time or 0) - (rec.at or 0) < 600 then
        return rec.open == true
    end
    local open = false
    pcall(function() open = door:IsOpen() == true end)
    if not open then
        local alt = false
        pcall(function() alt = door:isOpen() == true end)
        if alt then open = true end
    end
    if not open and IsoDoor ~= nil and IsoDoor.getDoubleDoorObject ~= nil then
        pcall(function()
            for i = 1, 4 do
                local p = IsoDoor.getDoubleDoorObject(door, i)
                if p ~= nil and p ~= door and p:IsOpen() then open = true break end
            end
        end)
    end
    return open
end


function BridgeTask.doorClosed(door)
    return not BridgeTask.doorOpen(door)
end


function BridgeTask.doorBlocked(door, mode)
    if door == nil then return "gone" end
    local dead = false
    pcall(function() dead = door:isDestroyed() == true or door:getObjectIndex() < 0 end)
    if dead then return "gone" end
    if mode == "open" then
        local ok = false
        pcall(function() ok = BridgeDoors.canOpen(door) == true end)
        if ok then return nil end
        local bar = false
        pcall(function() bar = door:isBarricaded() == true or door:isObstructed() == true end)
        if bar then return "barricade" end
        local ra, rb = nil, nil
        pcall(function()
            ra = door:getSquare():getRoom()
            rb = door:getOppositeSquare():getRoom()
        end)
        if ra == nil and rb == nil then return nil end
        return "locked"
    end
    local bar, obs = false, false
    pcall(function() bar = door:isBarricaded() == true end)
    pcall(function() obs = door:isObstructed() == true end)
    if bar or obs then return "barricade" end
    return nil
end


function BridgeTask.doorPreflight(targets, mode)
    local blockedReason = nil
    if type(targets) ~= "table" then return "none" end
    for i = 1, #targets do
        local door = BridgeTask.doorObjectAt(targets[i])
        if door ~= nil then
            local open = BridgeTask.doorOpen(door)
            if (mode == "open" and not open) or (mode ~= "open" and open) then
                local blocked = BridgeTask.doorBlocked(door, mode)
                if blocked == nil then return "ok" end
                if blocked ~= "gone" and blockedReason == nil then blockedReason = blocked end
            end
        end
    end
    if blockedReason ~= nil then return blockedReason end
    return "none"
end


function U.doorNeighbors(sq, cardinalOnly)
    local out = {}
    if sq == nil then return out end
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local cell = getCell()
    for dx = -1, 1 do
        for dy = -1, 1 do
            if dx ~= 0 or dy ~= 0 then
                if not cardinalOnly or dx == 0 or dy == 0 then
                    local s = nil
                    pcall(function() s = cell:getGridSquare(x + dx, y + dy, z) end)
                    if s ~= nil then out[#out + 1] = s end
                end
            end
        end
    end
    return out
end


function BridgeTask.doorNearSide(body, door)
    if body == nil or door == nil then return true end
    local dsq, osq = nil, nil
    pcall(function() dsq = door:getSquare() end)
    pcall(function() osq = door:getOppositeSquare() end)
    if dsq == nil or osq == nil then return true end
    local from = nil
    pcall(function() from = body:getCurrentSquare() end)
    if from == nil then return true end
    local ddx, ddy = from:getX() - dsq:getX(), from:getY() - dsq:getY()
    local odx, ody = from:getX() - osq:getX(), from:getY() - osq:getY()
    return (ddx * ddx + ddy * ddy) <= (odx * odx + ody * ody)
end


function BridgeTask.doorStand(body, door, label, farSide, preferOutside, sameSideOnly, preferInside)
    if body == nil or door == nil then return nil end
    label = label or "door"
    local dsq, osq = nil, nil
    pcall(function() dsq = door:getSquare() end)
    pcall(function() osq = door:getOppositeSquare() end)
    if dsq == nil then return nil end
    local from = nil
    pcall(function() from = body:getCurrentSquare() end)
    local fx, fy = body:getX(), body:getY()
    local nearDsq = BridgeTask.doorNearSide(body, door)
    local bodySideDsq = nearDsq
    if farSide then nearDsq = not nearDsq end
    local preferDsq = nearDsq
    if sameSideOnly then preferDsq = bodySideDsq end
    if preferOutside and not sameSideOnly then
        local dRoom, oRoom = nil, nil
        pcall(function() dRoom = dsq:getRoom() end)
        if osq ~= nil then pcall(function() oRoom = osq:getRoom() end) end
        if dRoom == nil and oRoom ~= nil then preferDsq = true
        elseif oRoom == nil and dRoom ~= nil then preferDsq = false
        elseif osq ~= nil then
            local red = BridgeData ~= nil and BridgeData.owner() or nil
            local rsq = nil
            if red ~= nil then pcall(function() rsq = red:getCurrentSquare() end) end
            if rsq ~= nil then
                local ddx, ddy = rsq:getX() - dsq:getX(), rsq:getY() - dsq:getY()
                local odx, ody = rsq:getX() - osq:getX(), rsq:getY() - osq:getY()
                preferDsq = (ddx * ddx + ddy * ddy) <= (odx * odx + ody * ody)
            end
        end
    end
    local insideOnly = false
    if preferInside and not sameSideOnly then
        local dRoom, oRoom = nil, nil
        pcall(function() dRoom = dsq:getRoom() end)
        if osq ~= nil then pcall(function() oRoom = osq:getRoom() end) end
        if dRoom ~= nil and oRoom == nil then preferDsq = true insideOnly = true
        elseif oRoom ~= nil and dRoom == nil then preferDsq = false insideOnly = true
        end
    end
    local face = nil
    if label == "window" then
        face = nearDsq and dsq or osq
        if face ~= nil then
            local ok = false
            pcall(function() ok = Bridge.standSquareOk(face, from) == true end)
            if not ok then face = nil end
        end
    end
    local seen = {}
    local best, bestScore = face, nil
    local axisX = osq ~= nil and dsq:getX() == osq:getX()
    local axisY = osq ~= nil and dsq:getY() == osq:getY()
    local relaxAxis = (label == "curtain")
    local rejects = nil
    local function reject(sq, why)
        if BridgeLog == nil or not BridgeLog.on() then return end
        rejects = rejects or {}
        rejects[#rejects + 1] = sq:getX() .. "," .. sq:getY() .. ":" .. why
    end
    local function consider(sq, sameSide)
        if sq == nil or sq == dsq or (osq ~= nil and sq == osq) then return end
        if sameSideOnly then
            if osq ~= nil then
                local vx, vy = osq:getX() - dsq:getX(), osq:getY() - dsq:getY()
                local cx, cy = sq:getX() - dsq:getX(), sq:getY() - dsq:getY()
                local onOsqSide = (vx * cx + vy * cy) > 0
                sameSide = (not onOsqSide) == preferDsq
            end
            if not sameSide then reject(sq, "sameSideOnly") return end
        end
        if insideOnly and not sameSide then reject(sq, "insideOnly") return end
        if not relaxAxis then
            if axisX and sq:getX() ~= dsq:getX() then reject(sq, "axisX") return end
            if axisY and sq:getY() ~= dsq:getY() then reject(sq, "axisY") return end
        end
        local key = sq:getX() .. ":" .. sq:getY() .. ":" .. sq:getZ()
        if seen[key] then return end
        seen[key] = true
        local ok = false
        pcall(function() ok = Bridge.standSquareOk(sq, from) == true end)
        if not ok then reject(sq, "standSquareOk") return end
        local dx, dy = sq:getX() + 0.5 - fx, sq:getY() + 0.5 - fy
        local score = dx * dx + dy * dy + (sameSide and 0 or 1000)
        if best == nil or score < bestScore then best, bestScore = sq, score end
    end
    if best == nil then
        local list = U.doorNeighbors(dsq, not relaxAxis)
        for i = 1, #list do consider(list[i], preferDsq) end
        if osq ~= nil then
            list = U.doorNeighbors(osq, not relaxAxis)
            for i = 1, #list do consider(list[i], not preferDsq) end
        end
    end
    if best == nil then
        local fromKey = from ~= nil and (from:getX() .. ":" .. from:getY()) or "-"
        local noneKey = "none:" .. dsq:getX() .. ":" .. dsq:getY() .. ":" .. fromKey
        if BridgeTask.doorStandKey ~= noneKey then
            BridgeTask.doorStandKey = noneKey
            U.log(string.format("%s stand none door=%d,%d from=%s nearDsq=%s sameSideOnly=%s preferInside=%s rejects=%s",
                label, dsq:getX(), dsq:getY(), U.doorDebugSq(body), tostring(nearDsq), tostring(sameSideOnly), tostring(preferInside),
                rejects ~= nil and table.concat(rejects, ";") or "-"))
        end
        return nil
    end
    local stand = { x = best:getX(), y = best:getY(), z = best:getZ() }
    local standKey = dsq:getX() .. ":" .. dsq:getY() .. ":" .. best:getX() .. ":" .. best:getY() .. ":" .. tostring(nearDsq) .. ":" .. tostring(sameSideOnly)
    if BridgeTask.doorStandKey ~= standKey then
        BridgeTask.doorStandKey = standKey
        U.log(string.format("%s stand door=%d,%d opp=%s from=%s chosen=%d,%d side=%s sameSideOnly=%s preferInside=%s",
            label, dsq:getX(), dsq:getY(),
            osq ~= nil and (osq:getX() .. "," .. osq:getY()) or "-",
            U.doorDebugSq(body), best:getX(), best:getY(), tostring(nearDsq), tostring(sameSideOnly), tostring(preferInside)))
    end
    return stand
end


function U.windowInList(list, north)
    if list == nil then return nil end
    local n = 0
    pcall(function() n = list:size() end)
    for i = 0, n - 1 do
        local o = nil
        pcall(function() o = list:get(i) end)
        if o ~= nil then
            local ok = false
            pcall(function() ok = instanceof(o, "IsoWindow") and o:getNorth() == north end)
            if ok then return o end
        end
    end
    return nil
end


function U.windowObjectAt(target)
    if target == nil then return nil end
    local obj = target.obj
    if obj ~= nil then
        local live = false
        pcall(function()
            live = instanceof(obj, "IsoWindow") and obj:getObjectIndex() ~= -1 and obj:isDestroyed() ~= true
        end)
        if live then return obj end
    end
    local sq = nil
    pcall(function() sq = getCell():getGridSquare(target.x, target.y, target.z) end)
    if sq == nil then return nil end
    local north = target.north == true
    local found = nil
    if BridgeDoors ~= nil and type(BridgeDoors.windowOnEdge) == "function" then
        pcall(function() found = BridgeDoors.windowOnEdge(sq, north) end)
    end
    if found == nil then pcall(function() found = U.windowInList(sq:getObjects(), north) end) end
    if found == nil then pcall(function() found = U.windowInList(sq:getSpecialObjects(), north) end) end
    if found == nil then pcall(function() found = U.windowInList(sq:getWorldObjects(), north) end) end
    return found
end


function U.windowOpen(obj)
    local open = false
    pcall(function() open = obj:IsOpen() == true end)
    return open
end


function U.windowBlocked(obj)
    if obj == nil then return "gone" end
    local dead, idx = false, 0
    pcall(function()
        dead = obj:isDestroyed() == true
        idx = tonumber(obj:getObjectIndex()) or 0
    end)
    if dead or idx < 0 then return "gone" end
    local smashed = false
    pcall(function() smashed = obj:isSmashed() == true end)
    if smashed then return "broken" end
    local bar = false
    pcall(function() bar = obj:isBarricaded() == true end)
    if bar then return "barricade" end
    return nil
end


function U.windowPlayerIn(obj)
    local rsq = nil
    local red = BridgeData ~= nil and BridgeData.owner() or nil
    if red ~= nil then pcall(function() rsq = red:getCurrentSquare() end) end
    if rsq == nil then return false end
    local a, b = nil, nil
    pcall(function() a = obj:getSquare(); b = obj:getOppositeSquare() end)
    return a ~= nil and (rsq == a or (b ~= nil and rsq == b))
end


function U.windowDebugState(obj, body)
    local open, smashed, bar, idx = false, false, false, -1
    pcall(function() open = obj:IsOpen() == true end)
    pcall(function() smashed = obj:isSmashed() == true end)
    pcall(function() bar = obj:isBarricaded() == true end)
    pcall(function() idx = obj:getObjectIndex() end)
    return string.format("open=%s smashed=%s barricaded=%s idx=%s", tostring(open),
        tostring(smashed), tostring(bar), tostring(idx))
end


function BridgeTask.windowPreflight(targets, mode)
    if type(targets) ~= "table" then return "none" end
    local wantOpen = mode ~= "open"
    local reason = nil
    for i = 1, #targets do
        local obj = U.windowObjectAt(targets[i])
        if obj ~= nil and U.windowOpen(obj) == wantOpen then
            local blocked = U.windowBlocked(obj)
            if blocked == nil then return "ok" end
            if blocked ~= "gone" and reason == nil then reason = blocked end
        end
    end
    if reason ~= nil then return reason end
    return "none"
end


function U.openingSkip(label)
    U.log(tostring(label) .. " skip info=" .. tostring(BridgeTask.info))
    BridgeTask.current = nil
    BridgeRoute.state.spot = nil
    BridgeTask.bestD = nil
    BridgeTask.pathFails = 0
    BridgeTask.pathFailTick = nil
    BridgeTask.openingRef, BridgeTask.openingKey, BridgeTask.openingTries = nil, nil, nil
    BridgeTask.openingSince = nil
    BridgeTask.doorStandKey = nil
    BridgeTask.doorWalkKey = nil
    if #BridgeTask.queue == 0 then return BridgeTask.finish() end
    return true
end


function U.doorSkip()
    return U.openingSkip("door")
end


function U.openingUpdate(body, mode, spec)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
    if BridgeTask.doorNextAt ~= nil and Bridge.time < BridgeTask.doorNextAt then return true end
    if not BridgeTask.doorOrdered then
        BridgeTask.doorOrdered = true
        local bx, by = body:getX(), body:getY()
        local bz = body:getZ()
        table.sort(BridgeTask.queue, function(a, b)
            local af = a.z == bz
            local bf = b.z == bz
            if af ~= bf then return af end
            local da = (a.x - bx) ^ 2 + (a.y - by) ^ 2
            local db = (b.x - bx) ^ 2 + (b.y - by) ^ 2
            return da < db
        end)
    end

    local target = BridgeTask.current
    local newTarget = false
    if target == nil then
        if #BridgeTask.queue == 0 then return BridgeTask.finish() end
        target = table.remove(BridgeTask.queue, 1)
        BridgeTask.current = target
        BridgeTask.phase = "walk"
        BridgeTask.since = Bridge.time
        BridgeRoute.state.spot = nil
        BridgeTask.bestD = nil
        BridgeTask.pathFails = 0
        BridgeTask.pathFailTick = nil
        BridgeTask.doorActAt = nil
        BridgeTask.still = 0
        BridgeTask.checkX = nil
        BridgeTask.animHold = 0
        BridgeTask.progressAt = Bridge.time
        BridgeTask.doorStandKey = nil
        BridgeTask.doorWalkKey = nil
        newTarget = true
    end

    local obj = spec.objectAt(target)
    if obj == nil then
        BridgeTask.info = spec.label .. " gone"
        return U.openingSkip(spec.label)
    end
    if newTarget then
        U.log(string.format("%s target %s=%d,%d,%d mode=%s queue=%d %s",
            spec.label, spec.label, target.x, target.y, target.z, tostring(mode),
            #BridgeTask.queue, spec.debug(body, obj)))
    end
    local open = spec.isOpen(obj)
    if BridgeTask.phase == "act" and BridgeLog ~= nil and BridgeLog.on()
            and ((Bridge.tick or 0) % 15) == 0 then
        local dsq = nil
        pcall(function() dsq = obj:getSquare() end)
        BridgeLog.event("task.decide", {
            job = BridgeTask.jobId, kind = BridgeTask.kind, phase = BridgeTask.phase,
            current = { x = target.x, y = target.y, z = target.z }, queue_n = #BridgeTask.queue,
            stand = BridgeTask.openingStand, reach = spec.reach or BridgeTask.DOOR_REACH,
            dDoor = U.doorDebugDist(body, dsq),
            body = { x = body:getX(), y = body:getY() }, mode = mode,
            fn = "BridgeTask.U.openingUpdate" })
    end
    if (mode == "open" and open) or (mode == "close" and not open) then
        BridgeTask.info = spec.label .. " already " .. tostring(mode)
        return U.openingSkip(spec.label)
    end
    local blocked = spec.blocked(obj, mode)
    if blocked == "gone" then
        BridgeTask.info = spec.label .. " gone"
        return U.openingSkip(spec.label)
    elseif blocked ~= nil then
        if spec.blockedSpeech then
            BridgeTask.markUnreachable(blocked)
        else
            BridgeTask.markUnreachable(blocked, true)
        end
        BridgeTask.info = spec.label .. " blocked: " .. tostring(blocked)
        return U.openingSkip(spec.label)
    end

    if BridgeTask.phase ~= "act" then
        local stand = nil
        local preferOutside = false
        local sameSideOnly = (mode == "close" and spec.label == "door")
        if BridgeTask.openingStandTarget == target and BridgeTask.openingStand ~= nil then
            stand = BridgeTask.openingStand
        else
            local exits = -1
            if mode == "close" and spec.label == "door" and BridgeAreaScan ~= nil
                    and type(BridgeAreaScan.roomExitCount) == "function" then
                exits = BridgeAreaScan.roomExitCount(body, obj)
            end
            preferOutside = (mode == "close" and spec.label == "door" and exits == 0)
            stand = spec.stand(body, obj, false, preferOutside, sameSideOnly)
            BridgeTask.openingStand = stand
            BridgeTask.openingStandTarget = target
        end
        if stand == nil then
            BridgeTask.info = "no " .. spec.label .. " stand square"
            U.log(string.format("no stand square for %s %d,%d,%d", spec.label, target.x, target.y, target.z))
            return U.openingSkip(spec.label)
        end
        local walkReach = spec.reach or BridgeTask.DOOR_REACH
        if sameSideOnly then walkReach = 0.6 end
        local walk, why = BridgeTask.walkTo(body, stand, walkReach, false, true)
        local dsq = nil
        pcall(function() dsq = obj:getSquare() end)
        local standSq = nil
        pcall(function() standSq = getCell():getGridSquare(stand.x, stand.y, stand.z) end)
        local walkKey = tostring(walk) .. "|" .. tostring(why) .. "|" .. stand.x .. "," .. stand.y
        if BridgeTask.doorWalkKey ~= walkKey then
            BridgeTask.doorWalkKey = walkKey
            U.log(string.format("%s walk walk=%s why=%s dDoor=%.2f dStand=%.2f body=%s stand=%d,%d %s",
                spec.label, tostring(walk), tostring(why), U.doorDebugDist(body, dsq), U.doorDebugDist(body, standSq),
                U.doorDebugSq(body), stand.x, stand.y, spec.debug(body, obj)))
        end
        if BridgeLog ~= nil and BridgeLog.on() then
            local now = Bridge.tick or 0
            local sig = tostring(target.x) .. "," .. tostring(target.y) .. "|" .. tostring(BridgeTask.phase)
                .. "|" .. tostring(stand.x) .. "," .. tostring(stand.y) .. "|" .. tostring(walk)
            if BridgeTask.decideSig ~= sig or (now % 15) == 0 then
                BridgeTask.decideSig = sig
                local red = BridgeData.owner()
                BridgeLog.event("task.decide", {
                    job = BridgeTask.jobId, kind = BridgeTask.kind, phase = BridgeTask.phase,
                    current = { x = target.x, y = target.y, z = target.z }, queue_n = #BridgeTask.queue,
                    stand = stand, side = preferOutside and "outside" or "inside",
                    sameSideOnly = sameSideOnly,
                    reach = walkReach,
                    dDoor = U.doorDebugDist(body, dsq), dStand = U.doorDebugDist(body, standSq),
                    body = { x = body:getX(), y = body:getY() },
                    player = red ~= nil and { x = red:getX(), y = red:getY() } or nil,
                    mode = mode, walk = walk, why = why, fn = "BridgeTask.U.openingUpdate" })
            end
        end
        if walk == "unreachable" then
            if sameSideOnly then
                BridgeTask.info = "door close skipped: no same-side stand"
                U.log(string.format("door close skipped: no same-side stand door=%d,%d body=%s",
                    target.x, target.y, U.doorDebugSq(body)))
                return U.openingSkip(spec.label)
            end
            local farStand = spec.stand(body, obj, true)
            if farStand ~= nil and (farStand.x ~= stand.x or farStand.y ~= stand.y) then
                BridgeTask.openingStand = farStand
                BridgeTask.openingStandTarget = target
                local walk2, why2 = BridgeTask.walkTo(body, farStand, spec.reach or BridgeTask.DOOR_REACH, false, true)
                if walk2 ~= "unreachable" then
                    U.log(string.format("%s stand fallback far=%d,%d walk=%s why=%s",
                        spec.label, farStand.x, farStand.y, tostring(walk2), tostring(why2)))
                    if BridgeLog ~= nil and BridgeLog.on() then
                        BridgeLog.event("task.fallback", { old_stand = stand, new_stand = farStand,
                            walk = walk2, why = why2, route_status = BridgeRoute.state.status,
                            reason = "farStand", fn = "BridgeTask.U.openingUpdate" })
                    end
                    stand = farStand
                    walk = walk2
                    why = why2
                    pcall(function() standSq = getCell():getGridSquare(farStand.x, farStand.y, farStand.z) end)
                end
            end
        end
        if walk == "unreachable" then
            U.log(spec.label .. " drop why=" .. tostring(why))
            if BridgeLog ~= nil and BridgeLog.on() then
                BridgeLog.event("task.fallback", { old_stand = stand, walk = walk, why = why,
                    route_status = BridgeRoute.state.status, reason = "drop",
                    fn = "BridgeTask.U.openingUpdate" })
            end
            return BridgeTask.dropTarget(why)
        end
        local actReady = (walk ~= "walking")
        if sameSideOnly then
            local bodySq = nil
            pcall(function() bodySq = body:getCurrentSquare() end)
            if bodySq ~= nil and dsq ~= nil and bodySq == dsq then
                BridgeTask.info = "door close skipped: in doorway"
                U.log(string.format("door close skipped: in doorway door=%d,%d body=%s",
                    target.x, target.y, U.doorDebugSq(body)))
                return U.openingSkip(spec.label)
            end
            local osq = nil
            pcall(function() osq = obj:getOppositeSquare() end)
            local bodySide = U.sameDoorSide(bodySq, dsq, osq)
            local standSide = U.sameDoorSide(standSq, dsq, osq)
            local onStandSide = (bodySide ~= nil and standSide ~= nil and bodySide == standSide)
            local dDoor = U.doorDebugDist(body, dsq)
            local doorReach = (BridgeMove ~= nil and BridgeMove.DOOR ~= nil
                and BridgeMove.DOOR.REACH) or 2.3
            if bodySq ~= nil and dsq ~= nil and onStandSide and dDoor <= doorReach then
                actReady = true
            end
            if actReady then
                local unsafe = U.closeUnsafe(body, obj)
                if unsafe ~= nil then
                    BridgeTask.info = "door close skipped: " .. unsafe
                    U.log(string.format("door close skipped: %s door=%d,%d body=%s",
                        unsafe, target.x, target.y, U.doorDebugSq(body)))
                    return U.openingSkip(spec.label)
                end
            end
        end
        if not actReady then return true end
        U.log(string.format("%s act start mode=%s door=%d,%d dDoor=%.2f dStand=%.2f body=%s stand=%d,%d %s",
            spec.label, tostring(mode), target.x, target.y, U.doorDebugDist(body, dsq), U.doorDebugDist(body, standSq),
            U.doorDebugSq(body), stand.x, stand.y, spec.debug(body, obj)))
        BridgeTask.phase = "act"
        BridgeTask.doorActAt = Bridge.time
        pcall(function()
            local dx, dy = obj:getX(), obj:getY()
            if dx == nil then dx, dy = target.x + 0.5, target.y + 0.5 end
            body:faceLocationF(dx, dy)
        end)
        if spec.beginAct ~= nil then pcall(spec.beginAct, body, obj, mode) end
        pcall(function() BridgeMove.stopPath(body) end)
        BridgeTask.info = spec.label .. ": " .. tostring(mode)
        return true
    end

    local handTicks = spec.handTicks(mode)
    if (Bridge.time - (BridgeTask.doorActAt or Bridge.time)) < handTicks then return true end

    obj = spec.objectAt(target)
    if obj == nil then
        BridgeTask.info = spec.label .. " gone"
        return U.openingSkip(spec.label)
    end
    open = spec.isOpen(obj)
    if (mode == "open" and open) or (mode == "close" and not open) then
        BridgeTask.info = spec.label .. " already " .. tostring(mode)
        return U.openingSkip(spec.label)
    end
    blocked = spec.blocked(obj, mode)
    if blocked ~= nil then
        if blocked ~= "gone" then
            if spec.blockedSpeech then
                BridgeTask.markUnreachable(blocked)
            else
                BridgeTask.markUnreachable(blocked, true)
            end
        end
        return U.openingSkip(spec.label)
    end

    local before = spec.isOpen(obj)
    if mode == "close" and spec.playerInOpening ~= nil and spec.playerInOpening(obj) then
        BridgeTask.info = spec.label .. " blocked by player"
        return U.openingSkip(spec.label)
    end
    local toggleSq = nil
    pcall(function() toggleSq = obj:getSquare() end)
    U.log(string.format("%s toggle mode=%s door=%d,%d dDoor=%.2f body=%s openBefore=%s %s",
        spec.label, tostring(mode), target.x, target.y, U.doorDebugDist(body, toggleSq), U.doorDebugSq(body),
        tostring(before), spec.debug(body, obj)))
    BridgeTask.current = nil
    pcall(function() if spec.finishAct ~= nil then spec.finishAct(body, obj, mode) end end)
    BridgeTask.doorNextAt = Bridge.time + spec.actGap(mode)
    if spec.isOpen(obj) ~= before then
        if spec.afterToggle ~= nil then pcall(spec.afterToggle, body, obj, mode) end
        BridgeTask.markDone()
        BridgeTask.info = spec.label .. " done"
    else
        BridgeTask.info = spec.label .. " toggle failed"
        BridgeTask.failCount = (BridgeTask.failCount or 0) + 1
    end
    local afterOpen = before
    pcall(function() afterOpen = spec.isOpen(obj) == true end)
    U.log(string.format("%s toggle result mode=%s door=%d,%d changed=%s open=%s",
        spec.label, tostring(mode), target.x, target.y, tostring(afterOpen ~= before), tostring(afterOpen)))
    if #BridgeTask.queue == 0 then return BridgeTask.finish() end
    return true
end


function U.doorPlayerInOpening(obj)
    local a, b = nil, nil
    pcall(function() a = obj:getSquare(); b = obj:getOppositeSquare() end)
    local rsq = nil
    local red = BridgeData ~= nil and BridgeData.owner() or nil
    if red ~= nil then pcall(function() rsq = red:getCurrentSquare() end) end
    return rsq ~= nil and (rsq == a or rsq == b)
end


function U.sameDoorSide(sq, dsq, osq)
    if sq == nil or dsq == nil or osq == nil then return nil end
    local dd = (sq:getX() - dsq:getX()) ^ 2 + (sq:getY() - dsq:getY()) ^ 2
    local od = (sq:getX() - osq:getX()) ^ 2 + (sq:getY() - osq:getY()) ^ 2
    return dd <= od
end


function U.closeUnsafe(body, obj)
    if body == nil or obj == nil then return nil end
    local bodySq = nil
    pcall(function() bodySq = body:getCurrentSquare() end)
    if bodySq == nil then return nil end
    local dsq, osq = nil, nil
    pcall(function() dsq = obj:getSquare(); osq = obj:getOppositeSquare() end)
    local onDoor = (dsq ~= nil and bodySq == dsq) or (osq ~= nil and bodySq == osq)
    local nextT = BridgeTask.queue[1]
    if nextT ~= nil and not onDoor and dsq ~= nil and osq ~= nil then
        local nsq = nil
        pcall(function() nsq = getCell():getGridSquare(nextT.x, nextT.y, nextT.z) end)
        if nsq ~= nil then
            local br, nr, dr, orr = nil, nil, nil, nil
            pcall(function() br = bodySq:getRoom() end)
            pcall(function() nr = nsq:getRoom() end)
            pcall(function() dr = dsq:getRoom() end)
            pcall(function() orr = osq:getRoom() end)
            if br ~= nil and nr ~= nil and dr ~= nil and orr ~= nil then
                local separates = (br == dr and nr == orr) or (br == orr and nr == dr)
                if separates then return "next target beyond" end
            end
        end
    end
    local exits = -1
    if BridgeAreaScan ~= nil and type(BridgeAreaScan.roomExitCount) == "function" then
        exits = BridgeAreaScan.roomExitCount(body, obj)
    end
    if exits == 0 then
        local br, pr = nil, nil
        local red = BridgeData ~= nil and BridgeData.owner() or nil
        pcall(function() br = bodySq:getRoom() end)
        if red ~= nil then pcall(function() pr = red:getCurrentSquare():getRoom() end) end
        if br ~= pr then return "only exit, player away" end
    end
    return nil
end


U.doorSpec = {
    label = "door",
    reach = BridgeTask.DOOR_REACH,
    objectAt = function(target) return BridgeTask.doorObjectAt(target) end,
    isOpen = function(obj) return BridgeTask.doorOpen(obj) end,
    blocked = function(obj, mode) return BridgeTask.doorBlocked(obj, mode) end,
    stand = function(body, obj, farSide, preferOutside, sameSideOnly) return BridgeTask.doorStand(body, obj, "door", farSide, preferOutside, sameSideOnly) end,
    beginAct = function(body, obj) pcall(function() body:setBumpType("Stand") end) end,
    finishAct = function(body, obj, mode)
        return BridgeMove.toggleDoor(body, obj)
    end,
    handTicks = function(mode)
        return mode == "open" and BridgeTask.DOOR_HAND_OPEN or BridgeTask.DOOR_HAND_CLOSE
    end,
    actGap = function(mode)
        return mode == "open" and BridgeTask.DOOR_ACT_GAP_OPEN or BridgeTask.DOOR_ACT_GAP_CLOSE
    end,
    afterToggle = function(body, obj, mode)
        if mode == "open" then
            if BridgeMove ~= nil and BridgeMove.markKeepOpen ~= nil then BridgeMove.markKeepOpen(obj) end
        elseif mode == "close" then
            if BridgeMove ~= nil and BridgeMove.clearKeepOpen ~= nil then BridgeMove.clearKeepOpen(obj) end
        end
    end,
    playerInOpening = U.doorPlayerInOpening,
    blockedSpeech = true,
    debug = function(body, obj) return U.doorDebugState(body, obj) end,
}


U.windowSpec = {
    label = "window",
    reach = BridgeTask.WINDOW_REACH,
    objectAt = function(target) return U.windowObjectAt(target) end,
    isOpen = function(obj) return U.windowOpen(obj) end,
    blocked = function(obj, mode) return U.windowBlocked(obj) end,
    stand = function(body, obj, farSide) return BridgeTask.doorStand(body, obj, "window", farSide) end,
    beginAct = function(body, obj, mode)
        local opening = mode == "open"
        if BridgeTask.windowProgressSaid ~= true then
            BridgeTask.windowProgressSaid = true
            Bridge.speakJob(opening and "WindowsOpenProgress" or "WindowsCloseProgress")
        end
        if BridgeMove ~= nil then BridgeMove.beginWindow(body, obj, opening) end
    end,
    finishAct = function(body, obj)
        if BridgeMove ~= nil then return BridgeMove.toggleWindow(body, obj) end
        return false
    end,
    handTicks = function(mode) return BridgeTask.WINDOW_HAND_CLOSE end,
    actGap = function(mode) return BridgeTask.WINDOW_ACT_GAP_CLOSE end,
    playerInOpening = U.windowPlayerIn,
    blockedSpeech = false,
    debug = function(body, obj) return U.windowDebugState(obj, body) end,
}


function U.curtainObjectAt(target)
    if target == nil then return nil end
    local obj = target.obj
    if obj ~= nil then
        local live = false
        pcall(function()
            live = instanceof(obj, "IsoCurtain") and obj:getObjectIndex() ~= -1 and obj:isDestroyed() ~= true
        end)
        if live then return obj end
    end
    local sq = nil
    pcall(function() sq = getCell():getGridSquare(target.x, target.y, target.z) end)
    if sq == nil then return nil end
    local found = nil
    local function scan(list)
        if list == nil or found ~= nil then return end
        local n = list:size()
        for i = 0, n - 1 do
            local o = list:get(i)
            if o ~= nil and instanceof(o, "IsoCurtain") then found = o return end
        end
    end
    pcall(function() scan(sq:getObjects()) end)
    if found == nil then pcall(function() scan(sq:getSpecialObjects()) end) end
    if found == nil then pcall(function() scan(sq:getWorldObjects()) end) end
    if found ~= nil then return found end
    local parent = nil
    local function scanParent(list)
        if list == nil or parent ~= nil then return end
        local n = list:size()
        for i = 0, n - 1 do
            local o = list:get(i)
            if o ~= nil and (instanceof(o, "IsoWindow") or instanceof(o, "IsoDoor")) then
                local c = nil
                pcall(function() c = o:HasCurtains() end)
                if c ~= nil then parent = c return end
            end
        end
    end
    pcall(function() scanParent(sq:getObjects()) end)
    if parent == nil then pcall(function() scanParent(sq:getSpecialObjects()) end) end
    if parent == nil then pcall(function() scanParent(sq:getWorldObjects()) end) end
    return parent
end


function U.curtainStand(body, obj)
    local stand = BridgeTask.doorStand(body, obj, "curtain", nil, nil, true, nil)
    if stand == nil and BridgeDoors ~= nil and type(BridgeDoors.curtainParent) == "function" then
        local parent = BridgeDoors.curtainParent(obj)
        if parent ~= nil then stand = BridgeTask.doorStand(body, parent, "curtain", nil, nil, true, nil) end
    end
    return stand
end


function U.curtainDebugState(obj, body)
    local open = nil
    local parent = nil
    if BridgeDoors ~= nil and type(BridgeDoors.curtainOpen) == "function" then open = BridgeDoors.curtainOpen(obj) end
    if BridgeDoors ~= nil and type(BridgeDoors.curtainParent) == "function" then parent = BridgeDoors.curtainParent(obj) end
    local cls = "none"
    if parent ~= nil then
        cls = instanceof(parent, "IsoWindow") and "window" or (instanceof(parent, "IsoDoor") and "door" or "other")
    end
    return string.format("open=%s parent=%s", tostring(open), cls)
end


U.curtainSpec = {
    label = "curtain",
    reach = BridgeTask.DOOR_REACH,
    objectAt = function(target) return U.curtainObjectAt(target) end,
    isOpen = function(obj) return BridgeDoors.curtainOpen(obj) end,
    blocked = function(obj, mode) return BridgeDoors.curtainBlocked(obj) end,
    stand = function(body, obj) return U.curtainStand(body, obj) end,
    beginAct = function(body, obj, mode)
        pcall(function() body:setBumpType("Stand") end)
        if BridgeTask.windowProgressSaid ~= true then
            BridgeTask.windowProgressSaid = true
            Bridge.speakJob(mode == "open" and "CurtainsOpenProgress" or "CurtainsCloseProgress")
        end
    end,
    finishAct = function(body, obj) return BridgeMove.toggleCurtain(body, obj) end,
    handTicks = function(mode) return BridgeTask.WINDOW_HAND_CLOSE end,
    actGap = function(mode) return BridgeTask.WINDOW_ACT_GAP_CLOSE end,
    playerInOpening = nil,
    blockedSpeech = false,
    debug = function(body, obj) return U.curtainDebugState(obj, body) end,
}


function U.curtainUpdate(body, mode)
    if BridgeTask.CURTAINS_ENABLED ~= 1 then return BridgeTask.finish() end
    return U.openingUpdate(body, mode, U.curtainSpec)
end


function BridgeTask.curtainPreflight(targets, mode)
    if type(targets) ~= "table" then return "none" end
    local wantOpen = mode ~= "open"
    local reason = nil
    for i = 1, #targets do
        local obj = U.curtainObjectAt(targets[i])
        if obj ~= nil and BridgeDoors.curtainOpen(obj) == wantOpen then
            local blocked = BridgeDoors.curtainBlocked(obj)
            if blocked == nil then return "ok" end
            if blocked ~= "gone" and reason == nil then reason = blocked end
        end
    end
    if reason ~= nil then return reason end
    return "none"
end


function U.lightOn(obj)
    local on = false
    pcall(function() on = obj:isActivated() == true end)
    return on
end


function U.lightBlocked(obj, mode)
    if obj == nil then return "gone" end
    local dead, idx = false, 0
    pcall(function()
        dead = obj:isDestroyed() == true
        idx = tonumber(obj:getObjectIndex()) or 0
    end)
    if dead or idx < 0 then return "gone" end
    local can = false
    pcall(function() can = obj:canSwitchLight() == true end)
    if not can then return "noPower" end
    return nil
end


function U.lightInList(list)
    if list == nil then return nil end
    local n = 0
    pcall(function() n = list:size() end)
    for i = 0, n - 1 do
        local o = nil
        pcall(function() o = list:get(i) end)
        if o ~= nil then
            local ok = false
            pcall(function() ok = instanceof(o, "IsoLightSwitch") end)
            if ok then return o end
        end
    end
    return nil
end


function U.lightObjectAt(target)
    if target == nil then return nil end
    local obj = target.obj
    if obj ~= nil then
        local live = false
        pcall(function()
            live = instanceof(obj, "IsoLightSwitch") and obj:getObjectIndex() ~= -1 and obj:isDestroyed() ~= true
        end)
        if live then return obj end
    end
    local sq = nil
    pcall(function() sq = getCell():getGridSquare(target.x, target.y, target.z) end)
    if sq == nil then return nil end
    local found = nil
    pcall(function() found = U.lightInList(sq:getObjects()) end)
    if found == nil then pcall(function() found = U.lightInList(sq:getSpecialObjects()) end) end
    if found == nil then pcall(function() found = U.lightInList(sq:getWorldObjects()) end) end
    return found
end


function U.lightStand(body, obj, farSide)
    local stand = nil
    local opp = nil
    pcall(function() opp = obj.getOppositeSquare end)
    if type(opp) == "function" then
        stand = BridgeTask.doorStand(body, obj, "light", farSide)
    end
    local dsq = nil
    pcall(function() dsq = obj:getSquare() end)
    local from = nil
    pcall(function() from = body:getCurrentSquare() end)
    local function usable(sq)
        if sq == nil then return false end
        local wall = false
        pcall(function() wall = dsq ~= nil and sq:isWallTo(dsq) end)
        if wall then return false end
        local ok = false
        pcall(function() ok = Bridge.standSquareOk(sq, from) == true end)
        return ok
    end
    local standSq = nil
    if stand ~= nil then pcall(function() standSq = getCell():getGridSquare(stand.x, stand.y, stand.z) end) end
    local failedStand = nil
    if farSide and BridgeTask.openingStand ~= nil
            and BridgeTask.openingStandTarget == BridgeTask.current then
        failedStand = BridgeTask.openingStand
    end
    if usable(standSq) and not (failedStand ~= nil
            and stand.x == failedStand.x and stand.y == failedStand.y) then
        return stand
    end
    if dsq == nil then return stand end
    local fromK = -1
    if from ~= nil and BridgeDoors ~= nil and BridgeDoors.enclosureKey ~= nil then
        pcall(function() fromK = BridgeDoors.enclosureKey(from) end)
    end
    local best, bestD, bestSame = nil, nil, nil
    local bx, by = body:getX(), body:getY()
    local dirs = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
    for i = 1, #dirs do
        local nx, ny = dsq:getX() + dirs[i][1], dsq:getY() + dirs[i][2]
        local nsq = nil
        pcall(function() nsq = getCell():getGridSquare(nx, ny, dsq:getZ()) end)
        if usable(nsq) then
            local skip = failedStand ~= nil
                and nx == failedStand.x and ny == failedStand.y
            if not skip then
                local same = false
                if fromK ~= -1 and BridgeDoors ~= nil and BridgeDoors.enclosureKey ~= nil then
                    local nk = -1
                    pcall(function() nk = BridgeDoors.enclosureKey(nsq) end)
                    same = nk == fromK
                end
                local d = (nx - bx) ^ 2 + (ny - by) ^ 2
                local better = false
                if best == nil then
                    better = true
                elseif farSide ~= true and same ~= bestSame then
                    better = same == true
                elseif same == bestSame and d < bestD then
                    better = true
                end
                if better then
                    best, bestD, bestSame = { x = nx, y = ny, z = dsq:getZ() }, d, same
                end
            end
        end
    end
    if best ~= nil then return best end
    if farSide then return nil end
    return stand
end


function U.toggleLight(body, obj, want)
    if obj == nil then return false end
    local before = U.lightOn(obj)
    if before ~= want then
        pcall(function() obj:toggle() end)
    end
    local sq = nil
    pcall(function() sq = obj:getSquare() end)
    local street = false
    pcall(function()
        local props = obj:getProperties()
        street = props ~= nil and props:has("streetlight") == true
    end)
    if not street and sq ~= nil then
        if BridgeSound ~= nil and type(BridgeSound.world) == "function" then
            BridgeSound.world("LightSwitch", sq, 10, 1.0)
        else
            pcall(function() sq:playSound("LightSwitch") end)
        end
    end
    return U.lightOn(obj) == want
end


function U.lightDebugState(obj)
    local on, can, idx = false, false, -1
    pcall(function() on = obj:isActivated() == true end)
    pcall(function() can = obj:canSwitchLight() == true end)
    pcall(function() idx = obj:getObjectIndex() end)
    return string.format("activated=%s canSwitch=%s idx=%s", tostring(on), tostring(can), tostring(idx))
end


U.lightSpec = {
    label = "light",
    reach = BridgeTask.DOOR_REACH,
    objectAt = function(target) return U.lightObjectAt(target) end,
    isOpen = function(obj) return U.lightOn(obj) end,
    blocked = function(obj, mode) return U.lightBlocked(obj, mode) end,
    stand = function(body, obj, farSide) return U.lightStand(body, obj, farSide) end,
    beginAct = function(body, obj, mode)
        if BridgeTask.windowProgressSaid ~= true then
            BridgeTask.windowProgressSaid = true
            Bridge.speak(mode == "open" and "LightsOnProgress" or "LightsOffProgress")
        end
    end,
    finishAct = function(body, obj, mode) return U.toggleLight(body, obj, mode == "open") end,
    handTicks = function(mode) return BridgeTask.LIGHT_HAND_TICKS end,
    actGap = function(mode) return BridgeTask.LIGHT_ACT_GAP end,
    playerInOpening = nil,
    blockedSpeech = false,
    debug = function(body, obj) return U.lightDebugState(obj) end,
}


function U.lightUpdate(body, mode)
    if BridgeTask.LIGHTS_ENABLED ~= 1 then return BridgeTask.finish() end
    return U.openingUpdate(body, mode, U.lightSpec)
end


function BridgeTask.lightPreflight(targets, mode)
    if type(targets) ~= "table" then return "none" end
    local wantOn = mode == "open"
    local reason = nil
    for i = 1, #targets do
        local obj = U.lightObjectAt(targets[i])
        if obj ~= nil and U.lightOn(obj) ~= wantOn then
            local blocked = U.lightBlocked(obj, mode)
            if blocked == nil then return "ok" end
            if blocked ~= "gone" and reason == nil then reason = blocked end
        end
    end
    if reason ~= nil then return reason end
    return "none"
end


function U.doorUpdate(body, mode)
    if BridgeTask.DOORS_ENABLED ~= 1 then return BridgeTask.finish() end
    return U.openingUpdate(body, mode, U.doorSpec)
end


function BridgeTask.openingLeave(body, label)
    U.log(tostring(label) .. " leave mode=" .. tostring(BridgeTask.doorMode))
    if BridgeTask.doorHold then
        if BridgeMove ~= nil then BridgeMove.holdDoors = BridgeTask.doorHoldPrev == true end
    end
    BridgeTask.doorHold = nil
    BridgeTask.doorHoldPrev = nil
    BridgeTask.doorOrdered = nil
    BridgeTask.doorMode = nil
    BridgeTask.doorActAt = nil
    BridgeTask.doorNextAt = nil
    BridgeTask.doorStandKey = nil
    BridgeTask.doorWalkKey = nil
    BridgeTask.openingStand = nil
    BridgeTask.openingStandTarget = nil
    BridgeTask.windowProgressSaid = nil
    local fromCar = BridgeTask.fromCar
    BridgeTask.fromCar = nil
    if fromCar then
        pcall(function() if BridgeCar ~= nil and BridgeCar.finishTask ~= nil then BridgeCar.finishTask() end end)
    end
end


function BridgeTask.doorLeave(body)
    BridgeTask.openingLeave(body, "door")
end


function BridgeTask.closeOpenedDoors()
    local mode = "all"
    if BridgeMove ~= nil and type(BridgeMove.doorCloseMode) == "function" then mode = BridgeMove.doorCloseMode() end
    if mode == "off" then
        if BridgeMove ~= nil then BridgeMove.opened = {} end
        return 0
    end
    local list = BridgeMove ~= nil and BridgeMove.opened or nil
    if type(list) ~= "table" then return 0 end
    local body = Bridge ~= nil and Bridge.body or nil
    local rsq = nil
    local red = BridgeData ~= nil and BridgeData.owner() or nil
    if red ~= nil then pcall(function() rsq = red:getCurrentSquare() end) end
    local n = 0
    local kept = 0
    for i = #list, 1, -1 do
        local rec = list[i]
        local door = rec ~= nil and rec.door or nil
        local keep = false
        if mode == "opened" and (rec == nil or rec.byHer ~= true) then
            table.remove(list, i)
        elseif door ~= nil then
            local open, dead, block = false, false, false
            pcall(function() open = door:IsOpen() == true end)
            pcall(function() dead = door:isDestroyed() == true or door:getObjectIndex() < 0 end)
            pcall(function() block = door:isObstructed() == true or door:isBarricaded() == true end)
            if open and not dead and not block then
                local skip = false
                if rsq ~= nil then
                    local a, b = nil, nil
                    pcall(function() a = door:getSquare(); b = door:getOppositeSquare() end)
                    skip = (rsq == a or rsq == b)
                end
                if skip then
                    keep = true
                    kept = kept + 1
                else
                    table.remove(list, i)
                    local ok, done = pcall(function() return BridgeMove.toggleDoor(body, door, rec.kind) == true end)
                    if ok and done then n = n + 1 end
                end
            else
                table.remove(list, i)
            end
        else
            table.remove(list, i)
        end
    end
    if BridgeLog ~= nil and BridgeLog.on() then
        U.log(string.format("despawn close sweep n=%d kept=%d", n, kept))
    end
    return n
end

local function resolveTree(target)
    local tree = nil
    pcall(function()
        local sq = getCell():getGridSquare(target.x, target.y, target.z)
        if sq ~= nil then
            local t = sq:getTree()
            if t ~= nil and t:getObjectIndex() >= 0 then tree = t end
        end
    end)
    return tree
end
BridgeTask.resolveTree = resolveTree


local function itemType(item)
    local t = nil
    pcall(function() t = item:getType() end)
    return type(t) == "string" and t or nil
end

local function isBroom(item)
    local t = itemType(item)
    if t == nil then return false end
    return t == "Broom" or t == "Broom_Twig" or t == "Broom_BarbedWire"
        or string.sub(t, 1, 5) == "Broom"
end

local function itemNotBroken(item)
    local ok = false
    pcall(function() ok = item ~= nil and not item:isBroken() end)
    return ok
end

local function itemHasTag(item, tag)
    local ok = false
    pcall(function() ok = item ~= nil and tag ~= nil and item:hasTag(tag) end)
    return ok
end


K.STAIN_TYPES = { Broom = true, Broom_Twig = true, Mop = true, Sponge = true,
                      BathTowel = true, DishCloth = true, GrillBrush = true, ToiletBrush = true }
local function cleanStainItem(item)
    if not itemNotBroken(item) then return false end
    if itemHasTag(item, ItemTag ~= nil and ItemTag.CLEAN_STAINS or nil) then return true end
    return K.STAIN_TYPES[itemType(item) or ""] == true
end


K.ASH_TYPES = {
    Broom = true, Broom_Twig = true,
    Shovel = true, Shovel2 = true, SpadeForged = true, SpadeWood = true,
    SnowShovel = true, HandShovel = true, EntrenchingTool = true,
}
local function ashToolItem(item)
    if not itemNotBroken(item) then return false end
    if itemHasTag(item, ItemTag ~= nil and ItemTag.CLEAR_ASHES or nil) then return true end
    return K.ASH_TYPES[itemType(item) or ""] == true
end

local function findImplement(body, predicate)
    if body == nil then return nil end
    local found = nil
    pcall(function()
        local hand = body:getPrimaryHandItem()
        if predicate(hand) then found = hand return end
        local items = body:getInventory():getAllEvalRecurse(predicate)
        if items ~= nil and items:size() > 0 then found = items:get(0) end
    end)
    return found
end


local function stainRank(item)
    local t = itemType(item)
    if t == nil then return 1 end
    if t == "Mop" or string.sub(t, 1, 3) == "Mop" then return 3 end
    if t == "Broom" or string.sub(t, 1, 5) == "Broom" then return 2 end
    return 1
end


function BridgeTask.findCleanStainItem(body)
    if body == nil then return nil end
    local best, bestRank = nil, -1
    pcall(function()
        local hand = body:getPrimaryHandItem()
        if cleanStainItem(hand) then best, bestRank = hand, stainRank(hand) end
        local items = body:getInventory():getAllEvalRecurse(cleanStainItem)
        if items ~= nil then
            for i = 0, items:size() - 1 do
                local it = items:get(i)
                if it ~= nil then
                    local r = stainRank(it)
                    if r > bestRank then best, bestRank = it, r end
                end
            end
        end
    end)
    return best
end


function BridgeTask.findAshTool(body)
    return findImplement(body, ashToolItem)
end


local function usableCutTool(item)
    local ok = false
    pcall(function()
        ok = item ~= nil and not item:isBroken()
            and ItemTag ~= nil and ItemTag.CUT_PLANT ~= nil and item:hasTag(ItemTag.CUT_PLANT)
    end)
    return ok
end

function BridgeTask.findCutTool(body)
    if body == nil then return nil end
    local tool = nil
    pcall(function()
        local hand = body:getPrimaryHandItem()
        if usableCutTool(hand) then tool = hand return end
        local items = body:getInventory():getAllEvalRecurse(usableCutTool)
        if items ~= nil and items:size() > 0 then tool = items:get(0) end
    end)
    return tool
end


local function vineCleanAnim(tool)
    if tool == nil then return BridgeTask.VINE_ANIMS.Default end
    local function hasCat(cat)
        local ok = false
        pcall(function()
            ok = WeaponCategory ~= nil and cat ~= nil
                and tool:getScriptItem() ~= nil
                and tool:getScriptItem():containsWeaponCategory(cat)
        end)
        return ok
    end
    local axe = WeaponCategory ~= nil and WeaponCategory.AXE or nil
    local long = WeaponCategory ~= nil and WeaponCategory.LONG_BLADE or nil
    local small = WeaponCategory ~= nil and WeaponCategory.SMALL_BLADE or nil
    if hasCat(axe) then return BridgeTask.VINE_ANIMS.Axe end
    if hasCat(long) then return BridgeTask.VINE_ANIMS.LongBlade end
    if hasCat(small) then return BridgeTask.VINE_ANIMS.Knife end
    return BridgeTask.VINE_ANIMS.Default
end
BridgeTask.vineCleanAnim = vineCleanAnim


local function vineUseEndurance(body, tool)
    if body == nil or tool == nil then return end
    pcall(function()
        local useEnd = true
        pcall(function() useEnd = tool:isUseEndurance() end)
        if not useEnd then return end
        local w, fat, charFat, endu = 1.0, 1.0, 1.0, 1.0
        pcall(function() w = tool:getWeight() end)
        pcall(function() fat = tool:getFatigueMod(body) end)
        pcall(function() charFat = body:getFatigueMod() end)
        pcall(function() endu = tool:getEnduranceMod() end)
        if type(w) ~= "number" or w <= 0 then w = 1.0 end
        if type(fat) ~= "number" or fat <= 0 then fat = 1.0 end
        if type(charFat) ~= "number" or charFat <= 0 then charFat = 1.0 end
        if type(endu) ~= "number" or endu <= 0 then endu = 1.0 end
        local use = w * fat * charFat * endu * 0.1
        use = use * 1.0 * 0.041
        local two = false
        pcall(function()
            two = tool:isTwoHandWeapon() and body:getSecondaryHandItem() ~= tool
        end)
        if two then use = use + w / 1.5 / 10 / 20 end
        if use > 0 then body:getStats():remove(CharacterStat.ENDURANCE, use) end
    end)
end
BridgeTask.vineUseEndurance = vineUseEndurance


local function isToiletBrush(item)
    return itemHasTag(item, ItemTag ~= nil and ItemTag.TOILET_BRUSH or nil)
end
BridgeTask.isToiletBrush = isToiletBrush

local function cleanerHasFluid(item)
    local ok = false
    pcall(function()
        local c = item ~= nil and item:getFluidContainer() or nil
        if c == nil then return end
        local need = BridgeTask.CLEAN_FLUID_PER_SQUARE or 0.025
        ok = (c:contains(Fluid.Bleach) and c:getAmount() >= need)
            or (c:contains(Fluid.CleaningLiquid) and c:getAmount() >= need)
    end)
    return ok
end

local function petrolHasFluid(item)
    local ok = false
    pcall(function()
        local c = item ~= nil and item:getFluidContainer() or nil
        if c == nil then return end
        local need = BridgeTask.CLEAN_FLUID_PER_SQUARE or 0.025
        ok = c:contains(Fluid.Petrol) and c:getAmount() >= need
    end)
    return ok
end

local function findFluidItem(body, predicate)
    if body == nil then return nil end
    local found = nil
    pcall(function()
        local secondary = body:getSecondaryHandItem()
        if predicate(secondary) then found = secondary return end
        local items = body:getInventory():getAllEvalRecurse(predicate)
        if items ~= nil and items:size() > 0 then found = items:get(0) end
    end)
    return found
end


function BridgeTask.findStainCleaner(body)
    return findFluidItem(body, cleanerHasFluid)
end


function BridgeTask.findPetrol(body)
    return findFluidItem(body, petrolHasFluid)
end


local function squareCleanKinds(square)
    if BridgeClean == nil then return {} end
    return BridgeClean.squareCleanKinds(square)
end

local function squareCleanKind(square)
    if BridgeClean == nil then return nil end
    return BridgeClean.squareCleanKind(square)
end

local function stainIsWall(square)
    if BridgeClean == nil then return false end
    return BridgeClean.stainIsWall(square)
end

BridgeTask.squareDirt = function(square)
    return BridgeClean ~= nil and BridgeClean.squareDirt(square) or false
end
BridgeTask.removeSquareDirt = function(square)
    if BridgeClean ~= nil then BridgeClean.removeSquareDirt(square) end
end
BridgeTask.squareCleanKinds = squareCleanKinds
BridgeTask.squareCleanKind = squareCleanKind

local function plantKind(square)
    if BridgePlants == nil then return nil end
    if BridgePlants.squareBush(square) then return "bush" end
    if BridgePlants.squareGrass(square) then return "grass" end
    return nil
end

local function twoHandedImplement(item)
    local two = false
    pcall(function() two = instanceof(item, "HandWeapon") and item:isTwoHandWeapon() end)
    return two
end
BridgeTask.isTwoHandImplement = twoHandedImplement


local function implementVariant(tool)
    if tool == nil then return "Sponge" end
    if isToiletBrush(tool) then return "Brush" end
    if twoHandedImplement(tool) then return "Broom" end
    return "Sponge"
end


local function digTypeIs(item, want)
    local v = nil
    pcall(function() v = item:getDigType() end)
    return v == want or tostring(v) == want
end
local function ashCleanAnim(tool)
    if tool == nil then return BridgeTask.LOOT_LOW end
    local t = itemType(tool)
    if isBroom(tool) then return BridgeTask.RAKE_ANIM end
    if digTypeIs(tool, "Trowel") or t == "HandShovel" or t == "EntrenchingTool" then
        return BridgeTask.DIG_ANIMS.DigTrowel
    end
    return BridgeTask.DIG_ANIMS.DigShovel
end

function BridgeTask.digAnimFor(tool)
    if tool == nil then return BridgeTask.DIG_ANIMS.DigShovel end
    local t = itemType(tool)
    if digTypeIs(tool, "Trowel") or t == "HandShovel" or t == "HandFork" or t == "EntrenchingTool" then
        return BridgeTask.DIG_ANIMS.DigTrowel
    end
    if t == "Hoe" or t == "GardenHoe" then return BridgeTask.DIG_ANIMS.DigHoe end
    if t == "PickAxe" then return BridgeTask.DIG_ANIMS.DigPickAxe end
    return BridgeTask.DIG_ANIMS.DigShovel
end

function BridgeTask.digSoundFor(tool)
    local t = nil
    if tool ~= nil then t = itemType(tool) end
    if tool ~= nil and (digTypeIs(tool, "Trowel") or t == "HandShovel"
            or t == "HandFork" or t == "EntrenchingTool") then
        return "DigFurrowWithTrowel"
    end
    return "DigFurrowWithShovel"
end


local function cleanKindReady(kind, tool, cleaner)
    if kind == "blood" or kind == "grime" or kind == "graffiti" then
        return tool ~= nil and cleaner ~= nil
    elseif kind == "ashes" or kind == "vine" then
        return tool ~= nil
    end
    return true
end

function BridgeTask.cleanKindTool(body, kind)
    local tool, cleaner = nil, nil
    if kind == "blood" or kind == "grime" then
        tool = BridgeTask.findCleanStainItem(body)
        cleaner = BridgeTask.findStainCleaner(body)
    elseif kind == "graffiti" then
        tool = BridgeTask.findCleanStainItem(body)
        cleaner = BridgeTask.findPetrol(body)
    elseif kind == "ashes" then
        tool = BridgeTask.findAshTool(body)
    elseif kind == "vine" then
        tool = BridgeTask.findCutTool(body)
    end
    return tool, cleaner, cleanKindReady(kind, tool, cleaner)
end


function BridgeTask.recordCleanNeeds(body, square)
    local kinds = squareCleanKinds(square)
    local canAny = false
    for i = 1, #kinds do
        local kind = kinds[i]
        local tool, cleaner = BridgeTask.cleanGear(body, kind)
        local canDo = cleanKindReady(kind, tool, cleaner)
        if canDo then
            canAny = true
        elseif kind == "blood" then
            if tool == nil then BridgeTask.needImplement = true end
            if cleaner == nil then BridgeTask.needFluid = true end
        elseif kind == "grime" then
            if tool == nil then BridgeTask.needImplement = true end
            if cleaner == nil then BridgeTask.needFluid = true end
        elseif kind == "graffiti" then
            if tool == nil then BridgeTask.needImplement = true end
            if cleaner == nil then BridgeTask.needPetrol = true end
        elseif kind == "ashes" then
            if tool == nil then BridgeTask.needAshTool = true end
        elseif kind == "vine" then
            if tool == nil then BridgeTask.needCut = true end
        end
    end
    return canAny
end


function BridgeTask.cleanCanDo(body, square, skip)
    local kinds = squareCleanKinds(square)
    for i = 1, #kinds do
        local k = kinds[i]
        if skip == nil or not skip[k] then
            local tool, cleaner = BridgeTask.cleanGear(body, k)
            if cleanKindReady(k, tool, cleaner) then return k end
        end
    end
    return nil
end


K.NEED_FRAG_KEY = {
    fluid = "JobNeedFragFluid",
    implement = "JobNeedFragImplement",
    petrol = "JobNeedFragPetrol",
    cut = "JobNeedFragCut",
    ash = "JobNeedFragAsh",
    feed = "JobNeedFragFeed",
    spray = "JobNeedFragSpray",
    water = "JobNeedFragWater",
}

function U.needFragmentKey(name)
    return K.NEED_FRAG_KEY[name]
end


function U.sayGet(key, a)
    return BridgeSpeech.getSay(key, a)
end

function BridgeTask.needText(needs, mode, order)
    if needs == nil then return nil end
    order = order or { "implement", "fluid", "petrol", "ash", "cut" }
    local frags = {}
    for i = 1, #order do
        local name = order[i]
        if needs[name] == true then
            local key = U.needFragmentKey(name)
            if key ~= nil then frags[#frags + 1] = U.sayGet(key) end
        end
    end
    if #frags == 0 then return nil end
    local body
    if #frags == 1 then
        body = frags[1]
    else
        local join = U.sayGet("JobNeedListJoin")
        local andw = U.sayGet("JobNeedListAnd")
        local head = {}
        for i = 1, #frags - 1 do head[#head + 1] = frags[i] end
        body = table.concat(head, join) .. andw .. frags[#frags]
    end
    if mode == "start" then
        return U.sayGet("JobStartNeedList", body)
    elseif mode == "partial" then
        return U.sayGet("JobPartialNeedList", body)
    end
    return U.sayGet("JobNeedList", body)
end

function BridgeTask.cleanNeedText(needs, mode)
    return BridgeTask.needText(needs, mode, { "implement", "fluid", "petrol", "ash", "cut" })
end


function BridgeTask.clearTendState()
    local T = BridgeTask
    T.tendAction = nil
    T.tendRounds = nil
    T.tendHave = nil
    T.tendNeedFeed = nil
    T.tendNeedWater = nil
    T.tendNeedSpray = nil
    T.tendNeedSkill = nil
    T.tendSaid = nil
    T.tendWorkSay = nil
    T.tendWorkSayCheck = nil
    T.tendSkillSaid = nil
    T.cureJob = nil
    T.feedJob = nil
    T.clearStart = nil
    T.lastClearSay = nil
    T.lastClearSayCheck = nil
end

function BridgeTask.recordTendNeeds(reason, advice)
    local T = BridgeTask
    if advice == "pests" or reason == "pests" then T.tendNeedSpray = true end
    if advice == "dontknow" or reason == "dontknow" then T.tendNeedSkill = true end
    if reason == "nofeed" then T.tendNeedFeed = true end
    if reason == "nowater" then T.tendNeedWater = true end
    return (T.tendNeedFeed == true or T.tendNeedWater == true
        or T.tendNeedSpray == true or T.tendNeedSkill == true)
end

function BridgeTask.tendNeedText(needs)
    if needs == nil then return nil end
    if needs.feed ~= true and needs.water ~= true and needs.spray ~= true then return nil end
    return BridgeTask.needText(needs, (BridgeTask.doneCount or 0) > 0 and "partial" or "need",
        { "feed", "spray", "water" })
end

local function cleanNeedsTable(implement, fluid, petrol, ash, cut)
    return { implement = implement == true, fluid = fluid == true,
             petrol = petrol == true, ash = ash == true, cut = cut == true }
end
BridgeTask.cleanNeedsTable = cleanNeedsTable


local function applyClean(body, square, kind)
    if square == nil then return end
    if Bridge ~= nil and Bridge.mp then


        if BridgeClean ~= nil then pcall(function() BridgeClean.applyClean(square, kind, body) end) end
        pcall(function()
            sendClientCommand(BridgeData.owner(), "Bridge", "cleanSquare",
                { x = square:getX(), y = square:getY(), z = square:getZ(), kind = kind })
        end)
        return
    end
    if BridgeClean ~= nil then BridgeClean.applyClean(square, kind, body) end
end
BridgeTask.applyClean = applyClean


K.CLEAN_EVENT = {
    blood = "EvCleaning", grime = "EvCleaning", graffiti = "EvGraffiti",
    ashes = "EvClearingAsh", glass = "EvGlassGround", window = "EvGlassWindow",
    vine = "EvCutVines",
}


local function ensureInMain(body, item)
    if body == nil or item == nil then return end
    local inv = body:getInventory()
    local src = nil
    local top = false
    pcall(function()
        src = item:getContainer()
        top = src == inv
    end)
    if top then return end
    if src == nil then return end
    pcall(function()
        src:Remove(item)
        inv:AddItem(item)
        if item:getContainer() ~= inv then src:AddItem(item) end
    end)
end


local S = {}
S.fillProps = {}
S.fillPropGeneric = nil
K.FILL_PROP_TYPE = {
    ["Base.Bucket"] = "Bridge.BucketProp",
    ["Base.BucketEmpty"] = "Bridge.BucketProp",
    ["Base.BucketForged"] = "Bridge.BucketProp",
    ["Base.BucketCarved"] = "Bridge.BucketProp",
    ["Base.WateredCan"] = "Bridge.WateringCanProp",
}

local function fillPropFor(item)
    local full = nil
    pcall(function() full = item:getFullType() end)
    local propType = full ~= nil and K.FILL_PROP_TYPE[full] or nil
    if propType ~= nil then
        if S.fillProps[propType] == nil then
            local ok, it = pcall(instanceItem, propType)
            if ok and it ~= nil then S.fillProps[propType] = it end
        end
        return S.fillProps[propType]
    end
    local model = nil
    pcall(function() model = item:getStaticModel() end)
    if type(model) ~= "string" or model == "" then return nil end
    if S.fillPropGeneric == nil then
        local ok, it = pcall(instanceItem, "Bridge.FluidProp")
        if ok and it ~= nil then S.fillPropGeneric = it end
    end
    if S.fillPropGeneric == nil then return nil end
    pcall(function() S.fillPropGeneric:setWeaponSprite(model) end)
    pcall(function() S.fillPropGeneric:setStaticModel(model) end)
    return S.fillPropGeneric
end

local function holdFillItem(body, item)
    if body == nil or item == nil then return end
    pcall(function()
        if BridgeWeapon ~= nil and type(BridgeWeapon.putAway) == "function" then
            BridgeWeapon.putAway(body)
        end
    end)
    local prop = fillPropFor(item)
    if prop == nil then ensureInMain(body, item) end
    local held = prop or item
    pcall(function()
        body:setPrimaryHandItem(held)
        body:setSecondaryHandItem(nil)
        body:resetModelNextFrame()
    end)
    pcall(function()
        if BridgeInventory ~= nil and type(BridgeInventory.redress) == "function" then
            BridgeInventory.redress(body)
        end
    end)
end


local function rememberHands(body)
    BridgeTask.savedPrimary, BridgeTask.savedSecondary = nil, nil
    if body == nil then return end
    pcall(function() BridgeTask.savedPrimary = body:getPrimaryHandItem() end)
    pcall(function() BridgeTask.savedSecondary = body:getSecondaryHandItem() end)
end

local function clearPoseHands(body)
    if body == nil then return end
    if BridgeWeapon ~= nil and type(BridgeWeapon.clearHands) == "function" then
        pcall(function() BridgeWeapon.clearHands(body) end)
    end
    local p, s = nil, nil
    pcall(function() p = body:getPrimaryHandItem() end)
    pcall(function() s = body:getSecondaryHandItem() end)
    if p == nil and s == nil then return end
    pcall(function()
        body:setPrimaryHandItem(nil)
        body:setSecondaryHandItem(nil)
        body:resetModelNextFrame()
    end)
    pcall(function()
        if BridgeInventory ~= nil and type(BridgeInventory.redress) == "function" then BridgeInventory.redress(body) end
    end)
end
BridgeTask.clearPoseHands = clearPoseHands

function U.ownedByBody(body, item)
    if item == nil then return false end
    local ok = false
    pcall(function()
        local c = item:getContainer()
        ok = c == body:getInventory() or (c ~= nil and c:getOutermostContainer() == body:getInventory())
    end)
    return ok
end

local function cleanerStillOk(item, kind)
    if item == nil then return false end
    local ok = false
    pcall(function()
        local c = item:getFluidContainer()
        ok = c ~= nil and c:getAmount() >= (BridgeTask.CLEAN_FLUID_PER_SQUARE or 0.025)
    end)
    return ok
end
BridgeTask.cleanerStillOk = cleanerStillOk

function BridgeTask.toolOk(body, item)
    if body == nil or item == nil then return false end
    local ok = false
    pcall(function() ok = not item:isBroken() end)
    if not ok then return false end
    local held = false
    pcall(function()
        held = body:getPrimaryHandItem() == item or body:getSecondaryHandItem() == item
    end)
    return held or U.ownedByBody(body, item)
end

function BridgeTask.cachedTool(body, key, finder, okFn)
    local item = BridgeTask.tools[key]
    local at = BridgeTask.toolsAt[key] or -99999
    if item ~= nil and (Bridge.tick - at) < 120 and (okFn == nil or okFn(body, item)) then
        return item
    end
    item = finder(body)
    BridgeTask.tools[key] = item
    BridgeTask.toolsAt[key] = Bridge.tick
    return item
end

function BridgeTask.cleanGear(body, kind)
    local entry = BridgeTask.cleanGearCache[kind]
    local at = BridgeTask.cleanGearAt[kind] or -99999
    local age = Bridge.tick - at
    if entry ~= nil and age < 120 then
        local toolOk = entry.tool == nil or BridgeTask.toolOk(body, entry.tool)
        local fluidOk = true
        if kind == "blood" or kind == "grime" or kind == "graffiti" then
            fluidOk = cleanerStillOk(entry.cleaner, kind)
        end
        if toolOk and fluidOk then return entry.tool, entry.cleaner end
        BridgeTask.cleanClassAt = -99999
    end
    local tool, cleaner = BridgeTask.cleanKindTool(body, kind)
    BridgeTask.cleanGearCache[kind] = { tool = tool, cleaner = cleaner }
    BridgeTask.cleanGearAt[kind] = Bridge.tick
    return tool, cleaner
end

local function restoreHands(body)
    local p, s = BridgeTask.savedPrimary, BridgeTask.savedSecondary
    BridgeTask.savedPrimary, BridgeTask.savedSecondary = nil, nil
    BridgeTask.subHands = nil


    if BridgeTask.cleanDrawPending then
        BridgeTask.cleanDrawPending = false
        return
    end
    if body == nil then return end
    pcall(function()
        if p == nil or U.ownedByBody(body, p) then body:setPrimaryHandItem(p) end
        if s == nil or U.ownedByBody(body, s) then body:setSecondaryHandItem(s) end
        body:resetModelNextFrame()
    end)
    pcall(function() BridgeInventory.redress(body) end)
end


local function beginCleanHands(body, kind, tool, cleaner)
    if body == nil then return end


    local key = tostring(kind) .. "|" .. tostring(tool and tool:getID() or "-")
        .. "|" .. tostring(cleaner and cleaner:getID() or "-")
    if BridgeTask.cleanHandsKey == key then return end
    if BridgeTask.subHands == nil then
        BridgeTask.subHands = {}
        pcall(function() BridgeTask.subHands.p = body:getPrimaryHandItem() end)
        pcall(function() BridgeTask.subHands.s = body:getSecondaryHandItem() end)
    end
    BridgeTask.cleanHandsKey = key
    if kind == "glass" or kind == "window" then
        local empty = false
        pcall(function() empty = body:getPrimaryHandItem() == nil and body:getSecondaryHandItem() == nil end)
        if not empty then
    pcall(function()
        if p == nil or U.ownedByBody(body, p) then body:setPrimaryHandItem(p) end
        if s == nil or U.ownedByBody(body, s) then body:setSecondaryHandItem(s) end
        body:resetModelNextFrame()
    end)
    pcall(function() BridgeInventory.redress(body) end)
end
BridgeTask.restoreHands = restoreHands
        return
    end
    if tool == nil then return end
    local two = twoHandedImplement(tool)


    local offWanted = two and tool or nil
    local same = false
    pcall(function()
        same = body:getPrimaryHandItem() == tool and body:getSecondaryHandItem() == offWanted
    end)
    if same then return end
    ensureInMain(body, tool)


    if cleaner ~= nil then ensureInMain(body, cleaner) end
    pcall(function()
        body:setPrimaryHandItem(tool)
        body:setSecondaryHandItem(offWanted)
        body:resetModelNextFrame()
    end)
    pcall(function() BridgeInventory.redress(body) end)
end


local function stowCleanWeapon(body)
    BridgeTask.cleanStowPending = false
    if body == nil or BridgeWeapon == nil or BridgeWeapon.putAwayMoved == nil then return false end
    local moved = false
    pcall(function() moved = BridgeWeapon.putAwayMoved(body, true) == true end)
    BridgeTask.cleanStowPending = moved
    return moved
end
BridgeTask.stowCleanWeapon = stowCleanWeapon


local function endCleanHands(body)
    if BridgeTask.subHands == nil and BridgeTask.cleanHandsKey == nil then return end

    local p, s = BridgeTask.savedPrimary, BridgeTask.savedSecondary
    BridgeTask.subHands = nil
    BridgeTask.cleanHandsKey = nil
    if body == nil then return end

    pcall(function()
        body:setPrimaryHandItem(nil)
        body:setSecondaryHandItem(nil)
    end)


    local assigned = false
    pcall(function()
        assigned = BridgeWeapon ~= nil and p ~= nil and BridgeWeapon.isAssigned(body, p)
    end)
    if assigned then


        local red = BridgeData ~= nil and BridgeData.owner() or nil
        local want = false
        pcall(function() want = red ~= nil and BridgeWeapon.wantNow(body, red) == true end)
        if want then


            pcall(function()
                local b = tostring(body:getBumpType())
                if b ~= "" and b ~= "nil" then body:setBumpType("") end
            end)
            pcall(function() BridgeWeapon.drawMoved(body, true, true) end)
            local moving = false
            pcall(function() moving = BridgeWeapon.move ~= nil end)
            if moving then
                BridgeTask.cleanDrawPending = true
                pcall(function() BridgeInventory.redress(body) end)
                return
            end
        end

        pcall(function()
            if p == nil or U.ownedByBody(body, p) then body:setPrimaryHandItem(p) end
            if s == nil or U.ownedByBody(body, s) then body:setSecondaryHandItem(s) end
            body:resetModelNextFrame()
        end)
        pcall(function() BridgeInventory.redress(body) end)
        return
    end
    pcall(function()
        if p == nil or U.ownedByBody(body, p) then body:setPrimaryHandItem(p) end
        if s == nil or U.ownedByBody(body, s) then body:setSecondaryHandItem(s) end
        body:resetModelNextFrame()
    end)
    pcall(function() BridgeInventory.redress(body) end)
end
BridgeTask.beginCleanHands = beginCleanHands
BridgeTask.endCleanHands = endCleanHands


local function playGlassSound(body, square, radius)
    if square == nil then return end
    pcall(function() square:playSound("RemoveBrokenGlass") end)
    if body ~= nil then
        pcall(function() addSound(body, body:getX(), body:getY(), body:getZ(), radius or 6, 1) end)
    end
end


local function cleanSound(body, square, kind, tool)


    if kind == "vine" then return end
    if kind == "window" then
        playGlassSound(body, square, 6)
        return
    elseif kind == "glass" then
        playGlassSound(body, square, 20)
        return
    end
    local name = nil
    if kind == "ashes" then
        name = BridgeTask.ASH_SOUND
    elseif kind == "grime" then
        name = BridgeTask.CLEAN_SOUND
    else
        name = (twoHandedImplement(tool) or isToiletBrush(tool))
            and BridgeTask.CLEAN_SOUND or BridgeTask.CLEAN_SOUND_HAND
    end
    if body == nil or name == nil then return end

    local prev = BridgeTask.cleanSoundHandle
    BridgeTask.cleanSoundHandle = nil
    if prev ~= nil then pcall(function() body:stopOrTriggerSound(prev) end) end
    local snd = nil
    pcall(function() snd = body:playSound(name) end)
    BridgeTask.cleanSoundHandle = snd
end


local function stopCleanSound(body)
    local snd = BridgeTask.cleanSoundHandle
    BridgeTask.cleanSoundHandle = nil
    if body == nil or snd == nil then return end
    pcall(function() body:stopOrTriggerSound(snd) end)
end
BridgeTask.stopCleanSound = stopCleanSound

function U.clearBetween(a, b)
    if a == nil or b == nil then return true end
    local yes = true
    pcall(function()
        yes = false
        if a:isWallTo(b) then yes = true return end
        local win = nil
        pcall(function() win = a:getWindowTo(b) end)
        if win ~= nil then
            local open = false
            pcall(function() open = win:IsOpen() end)
            if not open then yes = true end
        end
    end)
    return yes
end

function U.sealedBetween(a, b)
    if a == nil or b == nil then return true end
    local dx, dy = b:getX() - a:getX(), b:getY() - a:getY()
    if math.abs(dx) > 1 or math.abs(dy) > 1 then return true end
    if math.abs(dx) + math.abs(dy) == 1 then return U.clearBetween(a, b) end
    local cell = getCell()
    local p = cell:getGridSquare(a:getX() + dx, a:getY(), a:getZ())
    local q = cell:getGridSquare(a:getX(), a:getY() + dy, a:getZ())
    return (U.clearBetween(a, p) or U.clearBetween(p, b)) and (U.clearBetween(a, q) or U.clearBetween(q, b))
end

local function playerOnSquare(sq)
    if sq == nil then return false end
    local red = BridgeData ~= nil and BridgeData.owner() or nil
    if red == nil then return false end
    local yes = false
    pcall(function()
        yes = math.abs(red:getX() - (sq.x + 0.5)) < 0.6
            and math.abs(red:getY() - (sq.y + 0.5)) < 0.6
            and math.abs(math.floor(red:getZ()) - math.floor(sq.z or 0)) < 1
    end)
    return yes
end

local function isBadSpot(x, y)
    local set = BridgeTask.badSpots
    return set ~= nil and set[x .. "," .. y] == true
end

local function plantedSpot(sq)
    if sq == nil or BridgeGardening == nil or type(BridgeGardening.plantAt) ~= "function" then
        return false
    end
    local plant = BridgeGardening.plantAt(sq, false)
    if plant == nil then return false end
    local alive = false
    pcall(function() alive = plant:isAlive() == true end)
    return alive
end

function U.spotUsable(sq)
    if sq == nil then return false end
    local ok = false
    pcall(function() ok = sq:canStand() == true end)
    return ok
end

function U.freeAdjacent(body, target, ok)
    local orth, orthD, diag, diagD = nil, nil, nil, nil
    local targetSq = nil
    pcall(function() targetSq = getCell():getGridSquare(target.x, target.y, target.z) end)
    for dx = -1, 1 do
        for dy = -1, 1 do
            if dx ~= 0 or dy ~= 0 then
                local x, y = target.x + dx, target.y + dy
                local sq = nil
                pcall(function() sq = getCell():getGridSquare(x, y, target.z) end)
                if sq ~= nil then
                    local free = false
                    pcall(function() free = sq:canStand() end)


                    local blocked = false
                    if targetSq ~= nil then
                        pcall(function() blocked = sq:isSomethingTo(targetSq) end)
                    end
                    if free and not blocked and not isBadSpot(x, y)
                            and not U.sealedBetween(sq, targetSq)
                            and (ok == nil or ok(sq, targetSq)) then
                        local d = (body:getX() - (x + 0.5)) ^ 2 + (body:getY() - (y + 0.5)) ^ 2
                        if dx == 0 or dy == 0 then
                            if orthD == nil or d < orthD then orth, orthD = { x = x, y = y, z = target.z }, d end
                        else
                            if diagD == nil or d < diagD then diag, diagD = { x = x, y = y, z = target.z }, d end
                        end
                    end
                end
            end
        end
    end
    return orth or diag
end

function BridgeTask.clearChop(body)
    if body == nil then return end
    pcall(function()
        body:setVariable("NotAloneHitNow", false)


        local bump = tostring(body:getBumpType())
        local st = tostring(body:getActionStateName())
        if bump == BridgeTask.CHOP_ANIM or st == "bumped" then
            body:setVariable("BumpAnimFinished", true)
            body:setBumpType("Stand")
        end
    end)
end

function BridgeTask.markDone()
    BridgeTask.doneCount = (BridgeTask.doneCount or 0) + 1
end


function U.noPathKey(reason)
    if reason == "locked" then return "JobDoorLocked" end
    if reason == "barricade" then return "JobDoorBarricaded" end
    if reason == "stuck" then return "JobDoorStuck" end
    if reason == "blacklisted" then return "JobDoorStuck" end
    if reason == "unclimbable" then return "JobDoorBarricaded" end
    return "JobNoPath"
end


function BridgeTask.unreachableKey(reason)
    if reason == "locked" then return "JobDoorLockedNoPath" end
    if reason == "barricade" then return "JobDoorBarricadedNoPath" end
    if reason == "stuck" then return "JobDoorStuckNoPath" end
    if reason == "blacklisted" then return "JobDoorStuckNoPath" end
    if reason == "unclimbable" then return "JobDoorBarricadedNoPath" end
    return "JobNoPath"
end


function BridgeTask.markUnreachable(reason, quiet)
    BridgeTask.failCount = (BridgeTask.failCount or 0) + 1
    local failed = BridgeTask.current
    if type(failed) == "table" then
        local tx, ty, tz = tonumber(failed.x), tonumber(failed.y), tonumber(failed.z)
        if tx == nil and failed.obj ~= nil then
            pcall(function()
                local sq = failed.obj:getSquare()
                if sq ~= nil then tx, ty, tz = sq:getX(), sq:getY(), sq:getZ() end
            end)
        end
        if tx ~= nil and ty ~= nil then
            BridgeTask.lastFailedTarget = {
                x = math.floor(tx), y = math.floor(ty), z = math.floor(tz or 0),
                reason = reason, at = Bridge.time,
            }
        end
    end
    if reason ~= nil and BridgeTask.blockedReason == nil then
        BridgeTask.blockedReason = reason
    end
    if quiet then return end
    if BridgeTask.spokeUnreachable then return end
    BridgeTask.spokeUnreachable = true
    BridgeTask.spokeNoPath = true
    if BridgeTask.quiet ~= true then Bridge.speak(U.noPathKey(reason)) end
end


function BridgeTask.dropTarget(reason, quiet)
    local more = BridgeTask.queue ~= nil and #BridgeTask.queue > 0
    BridgeTask.markUnreachable(reason, quiet or more)


    local body = Bridge ~= nil and Bridge.body or nil
    pcall(stopCleanSound, body)
    BridgeTask.current = nil
    BridgeRoute.state.spot = nil
    BridgeTask.bestD = nil
    BridgeTask.vineObject = nil
    BridgeTask.cleanSpan = nil
    BridgeTask.progressAt = nil
    BridgeTask.pathFails = 0
    BridgeTask.pathFailTick = nil
    BridgeTask.still = 0
    BridgeTask.checkX, BridgeTask.checkY = nil, nil
    BridgeTask.openingRef, BridgeTask.openingKey, BridgeTask.openingTries = nil, nil, nil
    BridgeTask.openingSince = nil
    BridgeTask.routeReset()
    if BridgeMove ~= nil then
        BridgeMove.gapWay = nil
        BridgeMove.passFirst = 0
        BridgeMove.passCount = 0
        BridgeMove.noGapUntil = 0
        BridgeMove.edgeSeen = nil
        BridgeMove.edgeLogged = nil
    end
    if (BridgeTask.doneCount or 0) == 0 and (BridgeTask.failCount or 0) >= BridgeTask.ABORT_AFTER_FAILS
            and #BridgeTask.queue > 0 then
        BridgeTask.info = "area unreachable, stopping"
        return BridgeTask.finish()
    end
    if #BridgeTask.queue == 0 then return BridgeTask.finish() end
    return true
end

function BridgeTask.enclosureKey(body)
    if BridgeDoors == nil or BridgeDoors.enclosureKey == nil or body == nil then return nil end
    local k = nil
    pcall(function() k = BridgeDoors.enclosureKey(body:getCurrentSquare()) end)
    return k
end

function BridgeTask.enclosureKeyOf(sq)
    if BridgeDoors == nil or BridgeDoors.enclosureKey == nil or sq == nil then return nil end
    local k = nil
    pcall(function() k = BridgeDoors.enclosureKey(sq) end)
    return k
end

function BridgeTask.reachOk(body, targetSq)
    if targetSq == nil or BridgeDoors == nil or BridgeDoors.canReach == nil then return true end
    local bodySq = nil
    pcall(function() bodySq = body:getCurrentSquare() end)
    local bk = BridgeTask.enclosureKey(body)
    local tk = BridgeTask.enclosureKeyOf(targetSq)
    if tk == nil or tk == -1 then return true end
    local ok = true
    pcall(function() ok = BridgeDoors.canReach(bodySq, targetSq) == true end)
    if not ok then
        U.log(string.format("reachOk target=%d,%d,%d bk=%s tk=%s canReach=%s",
            targetSq:getX(), targetSq:getY(), targetSq:getZ(), tostring(bk), tostring(tk), tostring(ok)))
    end
    return ok
end

function U.spotDump(target)
    local cell = getCell()
    local t = nil
    pcall(function() t = cell:getGridSquare(target.x, target.y, target.z) end)
    local parts = {}
    for dx = -1, 1 do
        for dy = -1, 1 do
            if dx ~= 0 or dy ~= 0 then
                local sq = nil
                pcall(function() sq = cell:getGridSquare(target.x + dx, target.y + dy, target.z) end)
                if sq ~= nil then
                    local stand, free, seal = false, false, false
                    pcall(function() stand = sq:canStand() == true end)
                    pcall(function() free = sq:isFree(false) == true end)
                    if t ~= nil then pcall(function() seal = U.sealedBetween(sq, t) == true end) end
                    local pl = playerOnSquare({ x = target.x + dx, y = target.y + dy, z = target.z })
                    parts[#parts + 1] = string.format("%d,%d %s %s %s %s",
                        target.x + dx, target.y + dy,
                        stand and "stand" or "NOstand", free and "free" or "NOfree",
                        seal and "SEALED" or "open", pl and "player" or "-")
                end
            end
        end
    end
    return table.concat(parts, " | ")
end

function U.reachSpot(body, targetSq, target)
    local tkey = target.x .. "," .. target.y .. "," .. tostring(target.z)
    if BridgeTask.badSpotTarget ~= tkey then
        BridgeTask.badSpotTarget = tkey
        BridgeTask.badSpots = {}
        BridgeTask.stallKey = {}
    end
    local spot = nil
    if targetSq ~= nil and BridgeDoors ~= nil and BridgeDoors.standNear ~= nil then
        local sq = nil
        pcall(function() sq = BridgeDoors.standNear(targetSq, body) end)
        if sq ~= nil and U.spotUsable(sq) and not isBadSpot(sq:getX(), sq:getY())
                and not (sq:getX() == target.x and sq:getY() == target.y)
                and not plantedSpot(sq)
                and not U.sealedBetween(sq, targetSq) then
            pcall(function() spot = { x = sq:getX(), y = sq:getY(), z = sq:getZ() } end)
        end
    end
    if spot == nil then
        spot = U.freeAdjacent(body, target, function(sq) return not plantedSpot(sq) end)
    end
    if spot == nil then spot = U.freeAdjacent(body, target) end
    return spot
end

function BridgeTask.adjacentClear(body, sq)
    if body == nil or sq == nil then return true end
    local ok = true
    pcall(function()
        local bs = body:getCurrentSquare()
        if bs == nil or bs == sq then return end
        if math.floor(bs:getZ()) ~= math.floor(sq:getZ()) then return end
        local dx, dy = sq:getX() - bs:getX(), sq:getY() - bs:getY()
        if math.abs(dx) > 1 or math.abs(dy) > 1 then ok = false return end
        if U.sealedBetween(bs, sq) then ok = false end
    end)
    return ok
end

function BridgeTask.routeReset()
    BridgeTask.routeKey = nil
    BridgeTask.routeGoalX = nil
    BridgeTask.routeGoalY = nil
    BridgeTask.routeGoalZ = nil
    BridgeTask.routePrevX = nil
    BridgeTask.routePrevY = nil
    BridgeTask.routeAwaySince = nil
    BridgeTask.routeAwayTicks = nil
    BridgeTask.routeAwayLoggedFor = nil
    BridgeTask.routeAwayAt = nil
    BridgeTask.routeObsKey = nil
    BridgeTask.routeClimbKey = nil
    BridgeTask.routeOpeningKey = nil
    BridgeTask.routeBldKey = nil
    BridgeTask.lastUnreachable = nil
end

function U.buildingIdAt(x, y, z)
    if BridgeDoors == nil or BridgeDoors.buildingId == nil then return "-" end
    local id = "-"
    pcall(function()
        local cell = getCell()
        if cell == nil then return end
        local sq = cell:getGridSquare(x, y, z)
        if sq == nil then return end
        local v = BridgeDoors.buildingId(sq)
        if v ~= nil then id = tostring(v) end
    end)
    return id
end

function U.routeGoal(body, target)
    local goal = BridgeMove ~= nil and BridgeMove.goal or nil
    if goal == nil then return end
    local gx = math.floor((goal.x or 0) * 100 + 0.5) / 100
    local gy = math.floor((goal.y or 0) * 100 + 0.5) / 100
    local gz = goal.z
    local key = string.format("%.2f,%.2f,%s,%d,%d", gx, gy, tostring(gz), target.x, target.y)
    if key == BridgeTask.routeKey then return end
    BridgeTask.routeKey = key
    BridgeTask.routeGoalX = gx
    BridgeTask.routeGoalY = gy
    BridgeTask.routeGoalZ = gz
    BridgeTask.routeAwayLoggedFor = nil
    local dGoal = math.sqrt((body:getX() - gx) ^ 2 + (body:getY() - gy) ^ 2)
      local src = "path"
      local detourLive = BridgeRoute ~= nil and BridgeRoute.state ~= nil
          and BridgeRoute.state.detour ~= nil
          and (Bridge.time <= (BridgeRoute.state.detour.expires or 0))
      if detourLive then src = "detour"
      elseif BridgeMove.openingWay ~= nil then src = "opening"
      elseif BridgeMove.gapWay ~= nil then src = "gap" end
    local spot = BridgeTask.spot
    local spotText = spot ~= nil and string.format("%d,%d", spot.x, spot.y) or "-,-"
    U.log(string.format("route goal x=%.2f y=%.2f z=%s dGoal=%.2f src=%s target=%d,%d spot=%s",
        gx, gy, tostring(gz), dGoal, src, target.x, target.y, spotText))
end

function U.routeObstacle()
    local obs = BridgeMove ~= nil and BridgeMove.obstacle or nil
    local climb = BridgeMove ~= nil and BridgeMove.pendingClimb or nil
    local win = BridgeMove ~= nil and BridgeMove.window or nil
    local opening = BridgeMove ~= nil and BridgeMove.openingWay or nil
    local climbKind = climb ~= nil and tostring(climb.kind) or "-"
    local winText = win ~= nil and string.format("%d,%d", win.x, win.y) or "-"
    local openText = opening ~= nil and tostring(opening.key) or "-"
    local key = tostring(obs) .. "|" .. climbKind .. "|" .. winText .. "|" .. openText
    if key == BridgeTask.routeObsKey then return end
    BridgeTask.routeObsKey = key
    BridgeTask.routeClimbKey = climbKind
    BridgeTask.routeOpeningKey = openText
    local pathing = BridgeMove ~= nil and BridgeMove.pathing and "1" or "0"
    local result = BridgeMove ~= nil and tostring(BridgeMove.pathResult) or "-"
    U.log(string.format("route obstacle obs=%s climb=%s window=%s opening=%s pathing=%s result=%s",
        tostring(obs or "-"), climbKind, winText, openText, pathing, result))
end

function U.routeAway(body, target, dSpot)
    local goal = BridgeMove ~= nil and BridgeMove.goal or nil
    local bx, by = body:getX(), body:getY()
    local prevX, prevY = BridgeTask.routePrevX, BridgeTask.routePrevY
    BridgeTask.routePrevX, BridgeTask.routePrevY = bx, by
    if goal == nil then
        BridgeTask.routeAwaySince = nil
        BridgeTask.routeAwayTicks = nil
        return
    end
    if prevX == nil or prevY == nil then return end
    local dx, dy = bx - prevX, by - prevY
    local step = math.sqrt(dx * dx + dy * dy)
    if step < 0.02 then
        BridgeTask.routeAwaySince = nil
        BridgeTask.routeAwayTicks = nil
        return
    end
    local gdx, gdy = (goal.x or bx) - bx, (goal.y or by) - by
    local glen = math.sqrt(gdx * gdx + gdy * gdy)
    if glen <= 0.05 then
        BridgeTask.routeAwaySince = nil
        BridgeTask.routeAwayTicks = nil
        return
    end
    gdx, gdy = gdx / glen, gdy / glen
    local align = (dx * gdx + dy * gdy) / step
    if align >= -0.25 then
        BridgeTask.routeAwaySince = nil
        BridgeTask.routeAwayTicks = nil
        return
    end
    if BridgeTask.routeAwaySince == nil then BridgeTask.routeAwaySince = Bridge.time end
    BridgeTask.routeAwayTicks = (BridgeTask.routeAwayTicks or 0) + 1
    local dGoal = glen
    local key = BridgeTask.routeKey
    local loggedFor = BridgeTask.routeAwayLoggedFor
    if Bridge.time - BridgeTask.routeAwaySince >= 60 and loggedFor ~= key then
        BridgeTask.routeAwayLoggedFor = key
        BridgeTask.routeAwayAt = Bridge.time
        U.log(string.format("route away goal=%.2f,%.2f dGoal=%.2f align=%.2f for=%d ticks step=%.3f body=%.2f,%.2f target=%d,%d dSpot=%.2f path=%s obs=%s",
            goal.x or 0, goal.y or 0, dGoal, align, BridgeTask.routeAwayTicks, step, bx, by,
            target.x, target.y, dSpot, tostring(BridgeMove.pathResult), tostring(BridgeMove.obstacle)))
    elseif loggedFor == key and Bridge.time - (BridgeTask.routeAwayAt or Bridge.time) >= 120 then
        BridgeTask.routeAwayAt = Bridge.time
        U.log(string.format("route away still goal=%.2f,%.2f dGoal=%.2f align=%.2f for=%d ticks step=%.3f body=%.2f,%.2f",
            goal.x or 0, goal.y or 0, dGoal, align, BridgeTask.routeAwayTicks, step, bx, by))
    end
end

function U.routeAbort(branch, why, body, target)
    local spot = BridgeTask.spot
    local bx, by = body:getX(), body:getY()
    local dSpot = 0
    local dGoal = -1
    local goal = BridgeMove ~= nil and BridgeMove.goal or nil
    if spot ~= nil then
        dSpot = math.sqrt((bx - (spot.x + 0.5)) ^ 2 + (by - (spot.y + 0.5)) ^ 2)
    elseif target ~= nil then
        dSpot = math.sqrt((bx - (target.x + 0.5)) ^ 2 + (by - (target.y + 0.5)) ^ 2)
    end
    if goal ~= nil then
        dGoal = math.sqrt((bx - (goal.x or bx)) ^ 2 + (by - (goal.y or by)) ^ 2)
    end
    local pathing = BridgeMove ~= nil and BridgeMove.pathing and "1" or "0"
    local result = BridgeMove ~= nil and tostring(BridgeMove.pathResult) or "-"
    local climb = BridgeMove ~= nil and BridgeMove.pendingClimb or nil
    local climbText = climb ~= nil and tostring(climb.kind) or "-"
    local opening = BridgeMove ~= nil and BridgeMove.openingWay or nil
    local openText = opening ~= nil and tostring(opening.key) or "-"
    local obs = BridgeMove ~= nil and tostring(BridgeMove.obstacle) or "-"
    local snap = {
        branch = branch,
        why = why,
        progressAge = Bridge.time - (BridgeTask.progressAt or Bridge.time),
        sinceAge = Bridge.time - (BridgeTask.since or Bridge.time),
        bestD = BridgeTask.bestD,
        dSpot = dSpot,
        dGoal = dGoal,
        pathing = pathing,
        pathResult = result,
        obstacle = obs,
        pendingClimb = climbText,
        openingWay = openText,
        spot = spot,
    }
    BridgeTask.lastUnreachable = snap
    local doorExtra = ""
    if (BridgeTask.kind == "openDoors" or BridgeTask.kind == "closeDoors") and BridgeTask.current ~= nil then
        local doorObj = nil
        pcall(function() doorObj = BridgeTask.doorObjectAt(BridgeTask.current) end)
        local stand = BridgeTask.spot or target or BridgeTask.current
        local dsq = nil
        if doorObj ~= nil then pcall(function() dsq = doorObj:getSquare() end) end
        doorExtra = string.format(" door=%d,%d stand=%d,%d body=%s dDoor=%.2f",
            BridgeTask.current.x, BridgeTask.current.y, stand.x or -1, stand.y or -1,
            U.doorDebugSq(body), U.doorDebugDist(body, dsq))
    end
    U.log(string.format("route abort branch=%s why=%s progressAge=%.1f sinceAge=%.1f bestD=%s dSpot=%.2f dGoal=%.2f pathing=%s result=%s obs=%s climb=%s opening=%s%s",
        tostring(branch), tostring(why), snap.progressAge, snap.sinceAge, tostring(snap.bestD),
        dSpot, dGoal, pathing, result, obs, climbText, openText, doorExtra))
end

function BridgeTask.noteWindowAttempts(body)
    if body == nil then return end
    local list = BridgeMove ~= nil and BridgeMove.openWindows or nil
    if list == nil or #list == 0 then return end
    local seen = BridgeTask.windowSeen
    if seen == nil then
        seen = { tick = -1, keys = {} }
        BridgeTask.windowSeen = seen
    end
    local tries = BridgeTask.windowTries
    if tries == nil then
        tries = {}
        BridgeTask.windowTries = tries
    end
    local planned = BridgeMove.openingWay
    local plannedKey = planned ~= nil and planned.key or nil
    local bodySq = string.format("%d,%d,%d",
        math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()))
    local newest = seen.tick or -1
    for _, rec in ipairs(list) do
        local tick = rec.tick
        if tick ~= nil and tick > newest then newest = tick end
        if tick ~= nil and tick > (seen.tick or -1) then
            local key = nil
            if rec.obj ~= nil and BridgeDoors ~= nil and BridgeDoors.key ~= nil then
                pcall(function() key = BridgeDoors.key(rec.obj) end)
            end
            if key == nil and rec.x ~= nil and rec.y ~= nil and rec.z ~= nil then
                key = math.floor(rec.x) .. "," .. math.floor(rec.y) .. "," .. math.floor(rec.z)
            end
            if key ~= nil then
                local tag = tostring(tick) .. "|" .. key
                if not seen.keys[tag] then
                    seen.keys[tag] = true
                    if plannedKey == nil or plannedKey ~= key then
                        local prev = tries[key]
                        if prev ~= nil and prev.sq == bodySq then
                            prev.n = (prev.n or 0) + 1
                        else
                            tries[key] = { sq = bodySq, n = 1 }
                        end
                        local n = tries[key].n
                        if n >= BridgeTask.WINDOW_TRY_LIMIT and BridgeTask.windowLoopKey == nil then
                            BridgeTask.windowLoopKey = key
                            local cur = BridgeTask.current
                            local curText = "-"
                            if cur ~= nil and cur.x ~= nil and cur.y ~= nil and cur.z ~= nil then
                                curText = string.format("%d,%d,%d", cur.x, cur.y, cur.z)
                            end
                            U.log(string.format("window loop %s at %s after %d opens kind=%s target=%s planned=%s",
                                tostring(key), bodySq, n, tostring(BridgeTask.kind), curText, tostring(plannedKey)))
                        end
                    end
                end
            end
        end
    end
    seen.tick = newest
end


function BridgeTask.walkTo(body, target, reach, reachClear, onTarget, clearFn, opts)
    opts = opts or {}
    if body == nil or type(target) ~= "table" then return "unreachable", "badTarget" end

    local seg = BridgeTask.walkLadder
    if seg ~= nil and (seg.target == nil or seg.target.x ~= target.x
            or seg.target.y ~= target.y or seg.target.z ~= target.z) then
        if BridgeLadder ~= nil then pcall(BridgeLadder.cleanupSegment, body, false) end
        BridgeTask.walkLadder = nil
        seg = nil
    end
    if seg ~= nil then
        if seg.phase == "climb" then
            local st = BridgeLadder.climbSegment(body)
            if st == "climbing" then return "walking", nil end
            BridgeTask.walkLadder = nil
            if st == "failed" then return "unreachable", "ladderFail" end
        else
            local entry = seg.down and seg.route.top or seg.route.bottom
            local spec = {
                owner = BridgeTask.kind or "job",
                body = body,
                target = entry,
                reach = BridgeTask.STOP_DIST,
                onTarget = not seg.down,
                opts = opts,
            }
            local st, why = BridgeRoute.request(spec)
            if st ~= "walking" then
                if BridgeLadder ~= nil then pcall(BridgeLadder.cleanupSegment, body, false) end
                BridgeTask.walkLadder = nil
                return st, why
            end
            BridgeRoute.state.spec = spec
            local stepStatus, stepWhy = BridgeRoute.step(body)
            if stepStatus == "arrived" then
                BridgeTask.ladderPlan = seg.route
                BridgeTask.ladderDown = seg.down
                BridgeTask.ladderEntry = entry
                BridgeTask.ladderExit = seg.down and seg.route.bottom or seg.route.top
                BridgeTask.phase = "walk"
                BridgeLadder.beginSegment(body)
                seg.phase = "climb"
                return "walking", nil
            end
            return stepStatus, stepWhy
        end
    end

    local bodyZ = math.floor(body:getZ())
    local tz = tonumber(target.z)
    if tz ~= nil and math.abs(tz - bodyZ) >= 0.9 then
        local now = Bridge.time
        local miss = BridgeTask.walkLadderMiss
        local sameMiss = miss ~= nil and miss.x == target.x and miss.y == target.y and miss.z == target.z
        if not sameMiss or now - (miss.at or 0) >= 60 then
            local route, down = BridgeLadder.findRoute(body, tz)
            if route ~= nil then
                BridgeTask.walkLadder = { route = route, down = down, target = target, phase = "walk" }
                return BridgeTask.walkTo(body, target, reach, reachClear, onTarget, clearFn, opts)
            end
            BridgeTask.walkLadderMiss = { x = target.x, y = target.y, z = target.z, at = now }
        end
    end

    local spec = {
        owner = BridgeTask.kind or "job",
        body = body,
        target = target,
        reach = reach,
        reachClear = reachClear,
        onTarget = onTarget,
        clearFn = clearFn,
        opts = opts,
    }
    local st, why = BridgeRoute.request(spec)
    if st ~= "walking" then return st, why end
    BridgeRoute.state.spec = spec
    local stepStatus, stepWhy = BridgeRoute.step(body)
    return stepStatus, stepWhy
end

function BridgeTask.requireGlass(sq)
    if sq == nil or not BridgeTask.active or BridgeTask.kind ~= "cleanUp" then return false end
    local t = { x = sq:getX(), y = sq:getY(), z = sq:getZ() }
    local cur = BridgeTask.current
    if cur ~= nil and cur.x == t.x and cur.y == t.y and cur.z == t.z then return true end
    for i = 1, #BridgeTask.queue do
        local q = BridgeTask.queue[i]
        if q.x == t.x and q.y == t.y and q.z == t.z then
            BridgeTask.mustTarget = t
            return true
        end
    end
    if cur ~= nil then
        table.insert(BridgeTask.queue, 1, cur)
        BridgeTask.current = nil
        BridgeTask.cleanApplied = {}
        BridgeRoute.state.spot = nil
        pcall(stopCleanSound, Bridge.body)
    end
    table.insert(BridgeTask.queue, 1, t)
    BridgeTask.mustTarget = t
    U.log(string.format("glass window %d,%d queued for clean-up", t.x, t.y))
    return true
end

function BridgeTask.choreStartKeys()
    local row = BridgeTask.choreRow or BridgeTask.kind
    local out = {}
    local function have(key)
        return BridgeSpeech ~= nil and type(BridgeSpeech.exists) == "function"
            and BridgeSpeech.exists("IGUI_NotAlone_Say_" .. key)
    end
    if type(row) == "string" and row ~= "" then
        local suffix = "ChoreStart" .. string.upper(string.sub(row, 1, 1)) .. string.sub(row, 2)
        for i = 1, 4 do
            local key = suffix .. tostring(i)
            if have(key) then out[#out + 1] = key end
        end
        if #out == 0 and have(suffix) then out[1] = suffix end
    end
    if #out == 0 then
        for i = 1, 4 do
            local key = "ChoreStart" .. tostring(i)
            if have(key) then out[#out + 1] = key end
        end
    end
    if #out == 0 then out[1] = "ChoreStart" end
    return out
end

function BridgeTask.choreStartKey()
    local keys = BridgeTask.choreStartKeys()
    return keys[1 + ZombRand(#keys)]
end

function BridgeTask.speakMissing(kind, missingOverride)
    if BridgeTask.chore == true then return end
    local def = kind ~= nil and BridgeTask.kinds[kind] or nil
    local missing = nil
    if type(missingOverride) == "table" then
        if #missingOverride > 0 then missing = missingOverride[1] end
    elseif missingOverride ~= nil then
        missing = missingOverride
    elseif def ~= nil and def.missing ~= nil then
        pcall(function() missing = def.missing(Bridge.body) end)
    end


    if kind == "cleanUp" then
        local needs = cleanNeedsTable(BridgeTask.needImplement, BridgeTask.needFluid,
            BridgeTask.needPetrol, BridgeTask.needAshTool, BridgeTask.needCut)
        local text = BridgeTask.cleanNeedText(needs, "need")
        if text ~= nil then
            Bridge.speakText(text)
            return
        end
    end
    if kind == "washSink" then
        Bridge.speak("AlreadyClean")
        return
    end
    if kind == "sowSeeds" then
        Bridge.speak("JobNoSeeds")
        return
    end
    if kind == "animalCare" then
        if missing == "cleanImplement" then
            Bridge.speak("JobHutchNoTool")
        elseif missing == "waterContainer" then
            Bridge.speak("JobNoBucket")
        else
            Bridge.speak("JobNoHutches")
        end
        return
    end
    if kind == "tendCrops" then
        if missing == "waterContainer" then
            Bridge.speak("JobNoBucket")
        elseif missing == "cropFeed" then
            Bridge.speak("JobNoFeed")
        elseif missing ~= nil and string.sub(tostring(missing), 1, 4) == "cure" then
            Bridge.speak("JobNoSpray")
        else
            Bridge.speak("JobNoSupplies")
        end
        return
    end
    local key = "JobNoSupplies"
    if def ~= nil and type(def.unavailableSpeech) == "string" then key = def.unavailableSpeech end
    if missing == "axe" then key = "JobNoAxe"
    elseif missing == "implement" then key = "JobNeedImplement"
    elseif missing == "cleaner" then key = "JobNeedCleaner"
    elseif missing == "petrol" then key = "JobNeedPetrol"
    elseif missing == "ashes" then key = "JobNeedAshTool"
    elseif missing == "digTool" then key = "JobNeedShovel"
    elseif missing == "seeds" then key = "JobNoSeeds"
    elseif missing == "broom" then key = "JobNeedBroom"
    elseif missing == "waterContainer" then key = "JobNoBucket"
    elseif missing == "cropFeed" then key = "JobNoFeed"
    elseif missing == "shearTool" then key = "JobNoShears"
    elseif missing == "milkContainer" then key = "JobNoMilkContainer"
    elseif missing == "cleanImplement" then key = "JobHutchNoTool"
    elseif missing == "smokeItem" then key = "SmokeNoCigarette"
    elseif missing == "lighter" then key = "SmokeNoLighter"
    elseif missing == "eatItem" then key = "EatNoFood"
    elseif missing == "crowbar" then key = "JobNeedCrowbar"
    elseif missing == "weapon" then key = "Need_Weapon" end
    Bridge.speak(key)
end

function BridgeTask.needRestSay()
    if BridgeTask.chore == true then return true end
    local prof = U.exhaustionProfile()
    if prof ~= nil and prof.needRestPool == true then
        local said = false
        pcall(function()
            said = BridgeMoments ~= nil
                and BridgeMoments.say("EvNeedRest", 60 * K.SECOND, true, "NeedRest") == true
        end)
        return said
    end
    Bridge.speak("JobNeedRest")
    return true
end

S.dangerMemo = { tick = nil, body = nil, radius = nil, value = false }

function BridgeTask.dangerNear(body, radius)
    local danger = false
    local red = BridgeData.owner()
    local dr = radius or BridgeTask.DANGER_RADIUS
    local tick = Bridge ~= nil and Bridge.tick or 0
    if S.dangerMemo.tick == tick and S.dangerMemo.body == body and S.dangerMemo.radius == dr then
        return S.dangerMemo.value
    end
    pcall(function()
        if body ~= nil and BridgeFight ~= nil and (BridgeFight.target ~= nil or BridgeFight.state ~= "idle") then danger = true return end
        local bx, by, bz
        if body ~= nil then
            bx, by, bz = body:getX(), body:getY(), body:getZ()
        else
            if red == nil then return end
            bx, by, bz = red:getX(), red:getY(), red:getZ()
        end
        local rx, ry = bx, by
        if red ~= nil then rx, ry = red:getX(), red:getY() end
        local list = nil
        if BridgeZS ~= nil then list = BridgeZS.nearUnion(bx, by, rx, ry, dr + 0.01, { tag = "task.danger" }) end
        if list == nil then list = getCell():getZombieList() end
        local zl = list:size()
        for i = 0, zl - 1 do
            local z = list:get(i)
            local nearEnough = false
            if z ~= nil and z ~= body then
                local zx, zy, zz = nil, nil, nil
                if BridgeZScan ~= nil and type(BridgeZScan.pos) == "function" then
                    zx, zy, zz = BridgeZScan.pos(z)
                end
                if zx == nil then zx, zy, zz = z:getX(), z:getY(), z:getZ() end
                local ddx, ddy = zx - bx, zy - by
                local d2 = ddx * ddx + ddy * ddy
                local rdx, rdy = zx - rx, zy - ry
                local r2 = rdx * rdx + rdy * rdy
                local dr2 = dr * dr
                nearEnough = math.abs(zz - bz) < 0.8 and (d2 < dr2 or r2 < dr2)
            end
            if nearEnough then
                local threat = false
                if BridgeHorde ~= nil and BridgeHorde.threat ~= nil then
                    threat = BridgeHorde.threat(z)
                else
                    threat = z:isAlive() and z:getHealth() > 0
                        and not z:getVariableBoolean("NotAloneBody") and not BridgeData.harmless(z)
                end
                if threat then
                    local seen = false
                    pcall(function() seen = (red ~= nil and red:CanSee(z)) or (body ~= nil and body:CanSee(z)) end)
                    if seen then danger = true return end
                end
            end
        end
    end)
    S.dangerMemo.tick, S.dangerMemo.body, S.dangerMemo.radius, S.dangerMemo.value = tick, body, dr, danger
    return danger
end

function BridgeTask.reset()
    if Bridge ~= nil and type(Bridge.lootClear) == "function" then Bridge.lootClear("area") end
    if Bridge ~= nil and type(Bridge.depositClearAll) == "function" then Bridge.depositClearAll() end
    if BridgeTask.walkLadder ~= nil then
        if BridgeLadder ~= nil then pcall(BridgeLadder.cleanupSegment, Bridge.body, false) end
        BridgeTask.walkLadder = nil
    end
    if BridgeRoute ~= nil then BridgeRoute.reset() end
    local ckind = BridgeTask.kind
    local def = ckind ~= nil and BridgeTask.kinds[ckind] or nil
    if def ~= nil and def.leave ~= nil then pcall(def.leave, Bridge.body) end
    BridgeTask.active = false
    BridgeTask.state = "idle"
    BridgeTask.kind = nil
    BridgeTask.body = nil
    BridgeTask.queue = {}
    BridgeTask.current = nil
    BridgeTask.phase = nil
    BridgeTask.info = "reset"
    BridgeTask.chore = nil
    BridgeTask.choreRow = nil
    BridgeTask.choreReady = nil
    BridgeTask.roamOpts = nil
    BridgeTask.dwellSince = nil
    BridgeTask.dwellOpts = nil
    BridgeTask.pendingStart = nil
    BridgeTask.depositFull, BridgeTask.depositCount = nil, nil
    BridgeTask.deferred = {}
    BridgeTask.needImplement, BridgeTask.needFluid = nil, nil
    BridgeTask.needPetrol, BridgeTask.needAshTool = nil, nil
    BridgeTask.needCut = nil
    BridgeTask.clearNeedCut = nil
    BridgeTask.cleanApplied = {}
    BridgeTask.chargeCleanSpend()
    BridgeTask.cleanSoundHandle = nil
    BridgeTask.subHands = nil
    BridgeTask.cleanHandsKey = nil
    BridgeTask.cleanStowPending = false
    BridgeTask.cleanDrawPending = false
    BridgeTask.tools = {}
    BridgeTask.toolsAt = {}
    BridgeTask.cleanGearCache = {}
    BridgeTask.cleanGearAt = {}
    BridgeTask.cleanKindCache, BridgeTask.cleanClassKey, BridgeTask.cleanClassAt, BridgeTask.cleanWallCache = nil, nil, nil, nil
    BridgeTask.plantKindCache, BridgeTask.plantKindKey, BridgeTask.plantKindAt = nil, nil, nil
    BridgeTask.danger, BridgeTask.dangerAt = nil, nil
    BridgeTask.watchBumpSince = nil
    BridgeTask.washSink = nil
    BridgeTask.washPhase = nil
    BridgeTask.washSince = 0
    BridgeTask.washTicks = nil
    BridgeTask.brushSink = nil
    BridgeTask.brushPhase = nil
    BridgeTask.brushSince = 0
    BridgeTask.brushTicks = nil
    BridgeTask.brushSoundAt = nil
    BridgeTask.brushSoundId = nil
    BridgeTask.fillSink = nil
    BridgeTask.fillSource = nil
    BridgeTask.refuel = nil
    BridgeTask.fillPhase = nil
    BridgeTask.fillItems = nil
    BridgeTask.fillItem = nil
    BridgeTask.fillIndex = nil
    BridgeTask.fillTicks = nil
    BridgeTask.fillAmount = nil
    BridgeTask.emptyItems = nil
    BridgeTask.emptyItem = nil
    BridgeTask.emptyIndex = nil
    BridgeTask.emptyTicks = nil
    BridgeTask.chopRest = false
    BridgeTask.chopRestSitAt = nil
    BridgeTask.chopResumeAt = nil
    BridgeTask.savedPrimary, BridgeTask.savedSecondary = nil, nil
    BridgeTask.mustTarget = nil
    BridgeTask.lootList = nil
    BridgeTask.lootIdx = nil
    BridgeTask.lootPending = nil
    BridgeTask.lootPendingAt = nil
    BridgeTask.lootAct = nil
    BridgeTask.lootSrc = nil
    BridgeTask.lootSettled = false
    BridgeTask.lootNextAt = nil
    BridgeTask.lootFullSaid = false
    BridgeTask.lootTook = 0
    BridgeTask.lootNames = nil
    BridgeTask.lootNoRoom = 0
    BridgeTask.lootFull = false
    BridgeTask.sitPlan = nil
    BridgeTask.sitUp = nil
    BridgeTask.sitAnimSeen = false
    BridgeTask.sitPathFails = 0
    BridgeTask.sitFailTick = nil
    BridgeTask.sitBestD = nil
    BridgeTask.sitCloseAt = nil
    BridgeTask.sitFromX, BridgeTask.sitFromY, BridgeTask.sitSlideAt = nil, nil, nil
    BridgeTask.sitRead = nil
    BridgeTask.sitBook = nil
    BridgeTask.sitReadWanted = nil
    BridgeTask.sitPageAt = nil
    BridgeTask.layPlan = nil
    BridgeTask.layUp = nil
    BridgeTask.laySleep = false
    BridgeTask.layAnim = nil
    BridgeTask.layAnimSeen = false
    BridgeTask.layHintSaid = false
    BridgeTask.layCloseAt = nil
    BridgeTask.layFromX, BridgeTask.layFromY, BridgeTask.laySlideAt = nil, nil, nil
    BridgeTask.windowTries, BridgeTask.windowSeen, BridgeTask.windowLoopKey = nil, nil, nil
    BridgeTask.detour = nil
    BridgeTask.detourSide = nil
    BridgeTask.clearCorpseState()
    restoreForcedWalk()
    Bridge.target = nil
end

function BridgeTask.start(kind, targets, corpseDest, opts)
    if Bridge ~= nil and type(Bridge.lootClear) == "function" then Bridge.lootClear("area") end
    if Bridge ~= nil and type(Bridge.depositClearAll) == "function" then Bridge.depositClearAll() end
    if BridgeTask.ENABLED ~= 1 then return "disabled" end
    if BridgeTask.active then return "busy" end
    if Bridge == nil or not Bridge.alive() or Bridge.kind ~= "zombie" then return "no body" end
    if Bridge.drivable ~= nil and not Bridge.drivable() then return "not drivable" end
    local def = BridgeTask.kinds[kind]
    if def == nil then return "unknown job" end
    if type(targets) ~= "table" then return "no targets" end
    BridgeTask.chore = opts ~= nil and opts.chore == true
    BridgeTask.choreRow = opts ~= nil and opts.choreRow or nil
    BridgeTask.roamOpts = opts ~= nil and opts.roam or nil
    if #targets == 0 and def.noTargets ~= true then
        U.log("job reject kind=" .. tostring(kind) .. " reason=no-targets")
        return "no targets"
    end

    if kind == "fillTroughs" and type(BridgeTask.troughNeedInfo) == "function" then
        local anyNeed = false
        local feedOnly = false
        for i = 1, #targets do
            local needWater, needFeed, rawWater, rawFeed = BridgeTask.troughNeedInfo(targets[i])
            if needWater or needFeed then
                anyNeed = true
                break
            end
            if rawWater or rawFeed then feedOnly = true end
        end
        if not anyNeed then
            if BridgeTask.chore ~= true then Bridge.speak(feedOnly and "JobTroughNoFeed" or "JobTroughFull") end
            return "unavailable"
        end
    end

    if kind == "animalCare" and BridgeWorkSelect ~= nil
            and type(BridgeWorkSelect.hutchInfo) == "function" then
        local keep, anyNeed, needEggs = {}, false, false
        for i = 1, #targets do
            local t = targets[i]
            local info = nil
            if type(t) == "table" and t.hutch ~= nil then
                pcall(function() info = BridgeWorkSelect.hutchInfo(t.hutch) end)
            end
            if info ~= nil and info.needsWork == true then
                keep[#keep + 1] = t
                anyNeed = true
                if info.needsEggs == true then needEggs = true end
            end
        end
        if not anyNeed then
            if BridgeTask.chore ~= true then Bridge.speak("JobNoHutches") end
            return "unavailable"
        end
        if needEggs then
            local room = BridgeTask.hutchEggCapacity(Bridge.body)
            if room == nil or room <= 0 then
                if BridgeTask.chore ~= true then Bridge.speak("JobHutchFull") end
                return "unavailable"
            end
        end
        targets = keep
    end

    if kind == "tendAnimals" and BridgeWorkSelect ~= nil
            and type(BridgeWorkSelect.hutchInfo) == "function" then
        local keep, hutchCount = {}, 0
        local needEggs = false
        local droppedAnimal = nil
        local animalCount = 0
        for i = 1, #targets do
            local t = targets[i]
            if type(t) == "table" and t.hutch ~= nil then
                local info = nil
                pcall(function() info = BridgeWorkSelect.hutchInfo(t.hutch) end)
                if info ~= nil and info.needsWork == true then
                    keep[#keep + 1] = t
                    hutchCount = hutchCount + 1
                    if info.needsEggs == true then needEggs = true end
                end
            elseif type(t) == "table" and t.animal ~= nil then
                animalCount = animalCount + 1
                local a = t.animal
                local task = t.task
                if task == nil and BridgeAnimalCare ~= nil
                        and type(BridgeAnimalCare.taskFor) == "function" then
                    task = BridgeAnimalCare.taskFor(a)
                end
                if BridgeAnimalCare ~= nil and type(BridgeAnimalCare.readyForTask) == "function"
                        and BridgeAnimalCare.readyForTask(a, task) then
                    keep[#keep + 1] = t
                elseif BridgeAnimalCare == nil then
                    keep[#keep + 1] = t
                elseif droppedAnimal == nil then
                    droppedAnimal = a
                end
            else
                keep[#keep + 1] = t
            end
        end
        local branch = "keep"
        if #keep == 0 then
            if droppedAnimal ~= nil then
                local stress = 0
                if BridgeAnimalCare ~= nil and type(BridgeAnimalCare.stressOf) == "function" then
                    stress = BridgeAnimalCare.stressOf(droppedAnimal) or 0
                end
                branch = stress > 40 and "ProductStress" or "PetNotReady"
            elseif hutchCount > 0 then
                branch = "HutchFull"
            else
                branch = "NoAnimals"
            end
        end
        local dropInfo = "-"
        if droppedAnimal ~= nil and BridgeAnimalCare ~= nil then
            dropInfo = tostring(BridgeAnimalCare.nameOf(droppedAnimal))
            if BridgeLog ~= nil and BridgeLog.on() and type(BridgeAnimalCare.taskDebug) == "function" then
                dropInfo = dropInfo .. " " .. tostring(BridgeAnimalCare.taskDebug(droppedAnimal))
            end
        end
        U.log(string.format("tend filter in=%d hutches=%d animals=%d keep=%d dropped=%s needEggs=%s branch=%s",
            #targets, hutchCount, animalCount, #keep, dropInfo, tostring(needEggs), branch))
        if needEggs then
            local room = BridgeTask.hutchEggCapacity(Bridge.body)
            if room == nil or room <= 0 then
                local filtered = {}
                for i = 1, #keep do
                    local t = keep[i]
                    local drop = false
                    if type(t) == "table" and t.hutch ~= nil then
                        local info = nil
                        pcall(function() info = BridgeWorkSelect.hutchInfo(t.hutch) end)
                        drop = info ~= nil and info.needsEggs == true
                    end
                    if not drop then filtered[#filtered + 1] = t end
                end
                keep = filtered
            end
        end
        if #keep == 0 then
            if droppedAnimal ~= nil then
                if BridgeAnimalCare.stressOf(droppedAnimal) > 40 then
                    if BridgeTask.chore ~= true then Bridge.speak("JobProductStress", BridgeAnimalCare.nameOf(droppedAnimal)) end
                else
                    if BridgeTask.chore ~= true then Bridge.speak("JobPetNotReady") end
                end
            elseif hutchCount > 0 then
                if BridgeTask.chore ~= true then Bridge.speak("JobHutchFull") end
            else
                if BridgeTask.chore ~= true then Bridge.speak("JobNoAnimals") end
            end
            return "unavailable"
        end
        targets = keep
    end

    if kind == "petAnimals" and BridgeAnimalCare ~= nil
            and type(BridgeAnimalCare.readyForTask) == "function" then
        local keep, droppedAnimal = {}, nil
        for i = 1, #targets do
            local t = targets[i]
            if type(t) == "table" and t.animal ~= nil then
                local a = t.animal
                local task = t.task
                if task == nil and type(BridgeAnimalCare.taskFor) == "function" then
                    task = BridgeAnimalCare.taskFor(a)
                end
                if BridgeAnimalCare.readyForTask(a, task) then
                    keep[#keep + 1] = t
                elseif droppedAnimal == nil then
                    droppedAnimal = a
                end
            else
                keep[#keep + 1] = t
            end
        end
        if #keep == 0 and droppedAnimal ~= nil then
            if BridgeAnimalCare.stressOf(droppedAnimal) > 40 then
                if BridgeTask.chore ~= true then Bridge.speak("JobProductStress", BridgeAnimalCare.nameOf(droppedAnimal)) end
            else
                if BridgeTask.chore ~= true then Bridge.speak("JobPetNotReady") end
            end
            return "unavailable"
        end
        targets = keep
    end

    BridgeTask.pendingStart = nil
    BridgeTask.quiet = opts ~= nil and opts.quiet == true
    BridgeTask.needImplement, BridgeTask.needFluid = nil, nil
    BridgeTask.needPetrol, BridgeTask.needAshTool = nil, nil
    BridgeTask.needCut = nil

    if BridgeTask.chore == true and kind == "tendCrops"
            and BridgeGardening ~= nil and BridgeFetch ~= nil then
        local level = 0
        pcall(function() level = BridgeSkills.level("Agriculture") end)
        local missing = nil
        pcall(function() missing = BridgeFetch.jobMissing("tendCrops", targets) end)
        local probe = { level = level, water = nil, compost = nil, fertilizer = nil, cures = {} }
        pcall(function()
            local ctx = BridgeGardening.tendContext(Bridge.body, level)
            if ctx ~= nil then
                probe.water, probe.compost, probe.fertilizer = ctx.water, ctx.compost, ctx.fertilizer
                if type(ctx.cures) == "table" then
                    for k, v in pairs(ctx.cures) do probe.cures[k] = v end
                end
            end
        end)
        local fetchable = true
        if type(missing) == "table" then
            for i = 1, #missing do
                local id = missing[i]
                local item = nil
                pcall(function() item = BridgeFetch.findItem(id) end)
                if item == nil then fetchable = false break end
                if id == "waterContainer" then probe.water = true
                elseif id == "cropFeed" then probe.fertilizer = true
                else probe.cures[id] = true end
            end
        end
        local ready = false
        if fetchable then
            for i = 1, #targets do
                local t = targets[i]
                local sq = nil
                pcall(function() sq = BridgeGardening.squareAt(t) end)
                local plant = nil
                pcall(function() plant = BridgeGardening.plantAt(sq, false) end)
                local action = nil
                pcall(function() action = BridgeGardening.tendActionFor(plant, sq, probe) end)
                if action ~= nil then ready = true break end
            end
        end
        if not ready then
            U.log(string.format("tend preflight skip fetchable=%s missing=%s",
                tostring(fetchable), type(missing) == "table" and table.concat(missing, ",") or "-"))
            return "unavailable"
        end
    end

    if BridgeFetch ~= nil and type(BridgeFetch.primeJob) == "function" then
        local fetch, fetchMissing, fetchWhy = nil, nil, nil
        pcall(function() fetch, fetchMissing, fetchWhy = BridgeFetch.primeJob(kind, targets) end)
        if fetch == "pending" then
            BridgeTask.pendingStart = { kind = kind, targets = targets, corpseDest = corpseDest,
                missing = fetchMissing, since = Bridge.time, opts = opts }
    U.log("job defer kind=" .. tostring(kind) .. " reason=fetching")
    return "fetching"
        end
        if fetch == "blocked" then
            if fetchWhy == "noroom" then
                local key = "JobLootFull"
                if kind == "cleanUp" then key = "JobNoRoomForCleaner" end
                if BridgeTask.chore ~= true then Bridge.speak(key) end
                return "unavailable"
            end
            if kind == "cleanUp" and type(fetchMissing) == "table" then
                for i = 1, #fetchMissing do
                    local id = fetchMissing[i]
                    if id == "cleanerFluid" then BridgeTask.needFluid = true end
                    if id == "petrol" then BridgeTask.needPetrol = true end
                    if id == "ashTool" then BridgeTask.needAshTool = true end
                    if id == "cutTool" then BridgeTask.needCut = true end
                end
            end
            BridgeTask.speakMissing(kind, fetchMissing)
            return "unavailable"
        end
    end

    if kind == "tendCrops" then BridgeTask.tendHave = nil end

    local availScope = nil
    if kind == "washSink" then availScope = opts ~= nil and opts.scope or "self" end
    local availOk, availWhy = true, nil
    if def.available ~= nil then
        availOk, availWhy = def.available(Bridge.body, availScope, opts)
    end
    if not availOk then
    if kind == "gift" then
        BridgeTask.gift = { item = nil }
        local t = targets[1]
        if type(t) == "table" and t.item ~= nil then BridgeTask.gift.item = t.item end
    end
    if kind == "fillWater" then
            if BridgeTask.chore ~= true then
                local gas = false
                if opts ~= nil and opts.source ~= nil and type(opts.source.fluid) == "function" then
                    local fl = nil
                    pcall(function() fl = opts.source.fluid() end)
                    gas = fl == Fluid.Petrol
                end
                local key = gas and "JobFuelNothing" or "JobFillNothing"
                if availWhy == "noroom" then key = "JobLootFull"
                elseif availWhy == "dry" then key = gas and "JobFuelDry" or "JobFillDry"
                elseif availWhy == "unpowered" then key = gas and "JobFuelNothing" or "JobFillNothing" end
                Bridge.speak(key)
            end
            return "unavailable"
        end
        if kind == "emptyFluid" then
            if BridgeTask.chore ~= true then Bridge.speak("JobEmptyNothing") end
            return "unavailable"
        end
        BridgeTask.speakMissing(kind)
        return "unavailable"
    end

    if kind == "closeWindows" or kind == "openWindows" then
        local opening = kind == "openWindows"
        local pre = BridgeTask.windowPreflight(targets, opening and "open" or "close")
        if pre ~= "ok" then
            if BridgeTask.chore ~= true then Bridge.speak(opening and "JobNoWindowsClose" or "JobNoWindowsOpen") end
            return "unavailable"
        end
    end

    if kind == "closeCurtains" or kind == "openCurtains" then
        local opening = kind == "openCurtains"
        local pre = BridgeTask.curtainPreflight(targets, opening and "open" or "close")
        if pre ~= "ok" then
            if BridgeTask.chore ~= true then Bridge.speak(opening and "JobNoCurtainsClose" or "JobNoCurtainsOpen") end
            return "unavailable"
        end
    end

    if kind == "lightsOn" or kind == "lightsOff" then
        local opening = kind == "lightsOn"
        local pre = BridgeTask.lightPreflight(targets, opening and "open" or "close")
        if pre ~= "ok" then
            if BridgeTask.chore ~= true then
                Bridge.speak(pre == "noPower" and "JobNoPower" or "JobNoLights")
            end
            return "unavailable"
        end
    end

    if kind == "chopTree" and BridgeFight ~= nil
            and (1 - (BridgeFight.fatigue or 0)) < U.workValue("chopStart", BridgeTask.CHOP_REFUSE_STAMINA) then
        BridgeTask.needRestSay()
        return "tired"
    end
    if kind == "moveCorpses" and BridgeFight ~= nil
            and (1 - (BridgeFight.fatigue or 0)) < U.workValue("corpseStart", BridgeTask.CORPSE_REFUSE_STAMINA) then
        BridgeTask.needRestSay()
        return "tired"
    end
    if kind == "pryDoor" and BridgeFight ~= nil
            and (1 - (BridgeFight.fatigue or 0)) < U.workValue("pryStart", BridgeTask.PRY_STAMINA_MIN) then
        BridgeTask.needRestSay()
        return "tired"
    end

    BridgeTask.kind = kind
    if kind == "smashWindow" then
        BridgeTask.swingStart = nil
        BridgeTask.animHold = 0
        BridgeTask.smashAnim = nil
        BridgeTask.openingStand = nil
        BridgeTask.openingStandTarget = nil
    end
    BridgeTask.walkLadder = nil
    BridgeTask.walkLadderMiss = nil
    BridgeTask.lootDestsBody = nil
    BridgeTask.lootDestsCache = nil
    BridgeTask.lootSrcCache = nil
    for i = 1, #targets do
        local t = targets[i]
        if type(t) == "table" then
            t._lootCache = nil
            t._lootCacheSize = nil
        end
    end
    BridgeTask.queue = {}
    for i = 1, #targets do BridgeTask.queue[i] = targets[i] end
    if BridgeWorkSelect ~= nil and BridgeWorkSelect.sortTargets ~= nil then
        pcall(BridgeWorkSelect.sortTargets, BridgeTask.queue)
    end
    BridgeTask.grabOnly = false
    if kind == "lootArea" and #targets > 0 then
        local allOnly = true
        for i = 1, #targets do
            local t = targets[i]
            if type(t) ~= "table" or type(t.only) ~= "table" or #t.only == 0 then
                allOnly = false
                break
            end
        end
        BridgeTask.grabOnly = allOnly
    end
    if kind == "lootArea" then
        local wanted, fits = BridgeTask.lootScan(Bridge.body)
        if not wanted then
            if BridgeTask.chore ~= true then Bridge.speak("JobNoLoot") end
            BridgeTask.queue = {}
            BridgeTask.kind = nil
            return "unavailable"
        end
        if not fits then
            if BridgeTask.chore ~= true then Bridge.speak("JobLootFull") end
            BridgeTask.queue = {}
            BridgeTask.kind = nil
            return "unavailable"
        end
    end
    local clearNeedPlants = false
    if kind == "clearPlants" then
        local canAny, needCut = false, false
        local hasTool = BridgeTask.findCutTool(Bridge.body) ~= nil
        for i = 1, #BridgeTask.queue do
            local t = BridgeTask.queue[i]
            local sq = getCell():getGridSquare(t.x, t.y, t.z)
            if sq ~= nil and BridgePlants ~= nil then
                if BridgePlants.squareGrass(sq) then canAny = true end
                if BridgePlants.squareBush(sq) and not hasTool then needCut = true end
            end
        end
        if not canAny and needCut then
            if BridgeTask.chore ~= true then Bridge.speak("JobNeedCutTool") end
            BridgeTask.queue = {}
            BridgeTask.kind = nil
            return "unavailable"
        end
        clearNeedPlants = needCut
    end
    BridgeTask.prevMode = BridgeData.modeOf(Bridge.store)
    BridgeTask.body = Bridge.body
    rememberHands(Bridge.body)
    BridgeTask.active = true
    if BridgeRoute ~= nil then BridgeRoute.reset() end
    BridgeTask.jobSeq = (BridgeTask.jobSeq or 0) + 1
    BridgeTask.jobId = BridgeTask.jobSeq
    local startKind = kind
    if kind == "fillWater" and opts ~= nil and opts.source ~= nil and type(opts.source.fluid) == "function" then
        local fl = nil
        pcall(function() fl = opts.source.fluid() end)
        if fl == Fluid.Petrol then startKind = "fillPetrol" end
    end
    local startText = tostring(startKind)
    local firstTarget = type(targets) == "table" and targets[1] or nil
    local targetLabel = Bridge.targetLabel(firstTarget)
    if type(targetLabel) == "string" and targetLabel ~= "" then
        startText = startText .. " " .. targetLabel
    end
    if type(firstTarget) == "table" and firstTarget.together == true then
        startText = startText .. " together"
    end
    local now = Bridge.time or 0
    local last = BridgeTask.lastStart
    local same = last ~= nil and last.kind == kind and last.target == targetLabel
    if not (same and (now - (last.at or 0)) < 300) then
        BridgeTask.lastStart = { kind = kind, target = targetLabel, at = now }
        if kind ~= "lootArea" then Bridge.noteEvent("job_start", startText) end
    end
    BridgeTask.state = "running"
    BridgeTask.current = nil
    BridgeTask.phase = nil
    BridgeTask.swings = 0
    BridgeTask.since = Bridge.time
    BridgeTask.nextSwing = 0
    BridgeRoute.state.spot = nil
    BridgeTask.swingStart = nil
    BridgeTask.still = 0
    BridgeTask.checkX = nil
    BridgeTask.animHold = 0
    BridgeTask.bestD = nil
    BridgeTask.progressAt = Bridge.time
    BridgeTask.pathFails = 0
    BridgeTask.pathFailTick = nil
    BridgeTask.windowTries, BridgeTask.windowSeen, BridgeTask.windowLoopKey = nil, nil, nil
    BridgeTask.doneCount = 0
    BridgeTask.failCount = 0
    BridgeTask.lastFailedTarget = nil
    if kind == "petAnimals" or kind == "tendAnimals" then
        BridgeTask.petPending = nil
        BridgeTask.petPendingAt = nil
        BridgeTask.petHeld = nil
        BridgeTask.petStart = nil
        BridgeTask.petTicks = nil
        BridgeTask.petRetargets = 0
        BridgeTask.petRetryTarget = nil
        BridgeTask.petFarRetries = 0
        BridgeTask.petSaid = nil
        BridgeTask.petFailSaid = nil
        BridgeTask.petSaidShears = nil
        BridgeTask.petSaidMilk = nil
        BridgeTask.petHoldSeq = nil
        BridgeTask.petHoldOn = nil
        BridgeTask.petHoldAnimal = nil
        BridgeTask.petHoldId = nil
        BridgeTask.petHoldX, BridgeTask.petHoldY, BridgeTask.petHoldZ = nil, nil, nil
        BridgeTask.petHoldAction = nil
        BridgeTask.petIdSeq = nil
        BridgeTask.petValidRef = nil
        BridgeTask.petValidAt = nil
        BridgeTask.petTask = nil
        BridgeTask.petUnitsWanted = nil
        BridgeTask.petUnitsDone = nil
        BridgeTask.petTicksPerUnit = nil
        BridgeTask.petMilkType = nil
        BridgeTask.petWoolType = nil
        BridgeTask.petTool = nil
        BridgeTask.petDidWork = false
        BridgeTask.petSound = nil
        BridgeTask.petSoundHandle = nil
        BridgeTask.petSoundEmitter = nil
        BridgeTask.petOpSeq = nil
        BridgeTask.petWoolGot = 0
        BridgeTask.petWoolTypes = {}
        BridgeTask.petMilkGot = 0
        BridgeTask.petDepositPhase = nil
        BridgeTask.petDepositAct = nil
        BridgeTask.petDepositAt = nil
        BridgeTask.petDepositTarget = nil
    end
    if kind == "tendAnimals" then
        BridgeTask.tendPart = nil
        BridgeTask.tendHutch = nil
        BridgeTask.tendAnimal = nil
        BridgeTask.tendContinue = nil
    end
    if kind == "fillTroughs" then
        BridgeTask.troughPhase = nil
        BridgeTask.troughTrip = 0
        BridgeTask.troughTripFeed = 0
        BridgeTask.troughPending = nil
        BridgeTask.troughPendingAt = nil
        BridgeTask.troughFeedItem = nil
        BridgeTask.troughFeedPending = nil
        BridgeTask.troughFeedAt = nil
        BridgeTask.troughFeedStart = nil
        BridgeTask.troughGrassTarget = nil
        BridgeTask.troughGrassWaitAt = nil
        BridgeTask.troughClear = nil
        BridgeTask.troughFeedApproachFor = nil
        BridgeTask.troughFeedRetryTarget = nil
        BridgeTask.troughFeedPulled = nil
        BridgeTask.troughWaterApproachFor = nil
        BridgeTask.troughSaidWater = false
        BridgeTask.troughSaidRefill = false
        BridgeTask.troughSaidPour = false
        BridgeTask.troughSaidFeed = false
        BridgeTask.troughSaidGrass = false
        BridgeTask.troughSaidNoWater = false
        BridgeTask.troughSaidNoFeed = false
        BridgeTask.troughSaidFull = false
        BridgeTask.troughFailed = false
        BridgeTask.troughLastLine = nil
        BridgeTask.troughSeq = 0
        BridgeTask.troughSig = nil
        BridgeTask.troughSigAt = nil
        BridgeTask.troughRefillAt = nil
        BridgeTask.troughWater = setmetatable({}, { __index = BridgeTask })
    end
    if kind == "animalCare" or kind == "tendAnimals" then
        BridgeTask.hutchPhase = nil
        BridgeTask.hutchAfter = nil
        BridgeTask.hutchOpenedHatch = false
        BridgeTask.hutchOpenedDoor = false
        BridgeTask.hutchPending = nil
        BridgeTask.hutchPendingAt = nil
        BridgeTask.hutchResult = nil
        BridgeTask.hutchLastOp = nil
        BridgeTask.hutchWater = nil
        BridgeTask.hutchInfoCache = nil
        BridgeTask.hutchEggs = 0
        BridgeTask.hutchEggsDone = false
        BridgeTask.hutchEggBatch = nil
        BridgeTask.hutchNestDone = false
        BridgeTask.hutchFloorDone = false
        BridgeTask.hutchFloorPlan = nil
        BridgeTask.hutchPoseStart = nil
        BridgeTask.hutchPoseSpan = nil
        BridgeTask.hutchPosePhase = nil
        BridgeTask.hutchEggTypes = {}
        BridgeTask.hutchSaidTool = false
        BridgeTask.hutchSaidWater = false
        BridgeTask.hutchSaidFull = false
        BridgeTask.hutchFailSaid = false
        BridgeTask.hutchDepositPhase = nil
        BridgeTask.hutchDepositAct = nil
        BridgeTask.hutchDepositAt = nil
        BridgeTask.hutchDepositTarget = nil
        BridgeTask.hutchDidWork = false
        BridgeTask.hutchDirtApplied = 0
    end
    BridgeTask.spokeNoPath = false
    BridgeTask.spokeUnreachable = false
    BridgeTask.quiet = opts ~= nil and opts.quiet == true
    BridgeTask.blockedReason = nil
    BridgeTask.lastNoPathAt = nil
    if BridgeMove ~= nil then
        BridgeMove.openingBlocked = nil
        BridgeMove.openingWay = nil
        BridgeMove.doorFail = nil
        BridgeMove.doorFailObj = nil
        BridgeMove.doorFailUntil = 0
    end
    BridgeTask.deferred = {}
    BridgeTask.needImplement = nil
    BridgeTask.needFluid = nil
    BridgeTask.needPetrol = nil
    BridgeTask.needAshTool = nil
    BridgeTask.needCut = nil
    BridgeTask.clearNeedCut = nil
    BridgeTask.clearCorpseState()
    if kind == "moveCorpses" then
        BridgeTask.corpseDest = corpseDest
    end
    if kind == "openDoors" or kind == "closeDoors" or kind == "closeWindows" or kind == "openWindows"
            or kind == "closeCurtains" or kind == "openCurtains" or kind == "lightsOn" or kind == "lightsOff" then
        Bridge.speakGraceUntil = 0
        BridgeTask.doorMode = (kind == "openDoors" or kind == "openWindows" or kind == "openCurtains" or kind == "lightsOn") and "open" or "close"
        BridgeTask.doorOrdered = false
        BridgeTask.doorGreeted = false
        BridgeTask.doorActAt = nil
        BridgeTask.doorNextAt = nil
        BridgeTask.doorHold = kind == "openDoors"
        BridgeTask.doorHoldPrev = BridgeMove ~= nil and BridgeMove.holdDoors == true or false
        BridgeTask.windowProgressSaid = false
        if BridgeTask.doorHold and BridgeMove ~= nil then BridgeMove.holdDoors = true end
    end
    if kind == "washSink" then
        BridgeTask.washSink = opts ~= nil and opts.sink or nil
        if BridgeTask.washSink == nil and type(targets) == "table" and targets[1] ~= nil then
            BridgeTask.washSink = targets[1].sink
        end
        BridgeTask.washPhase = nil
        BridgeTask.washSince = 0
        BridgeTask.washTicks = nil
        BridgeTask.washScope = opts ~= nil and opts.scope or "self"
    end
    if kind == "brushTeeth" then
        BridgeTask.brushSink = opts ~= nil and opts.sink or nil
        BridgeTask.brushSpot = nil
        BridgeTask.brushPhase = nil
        BridgeTask.brushSince = 0
        BridgeTask.brushTicks = nil
        BridgeTask.brushSoundAt = nil
        BridgeTask.brushSoundId = nil
    end
    if kind == "smoke" then
        BridgeTask.smoke = {
            item = nil,
            pack = nil,
            phase = nil,
            since = 0,
            ticks = 0,
            puffsDone = 0,
            consumed = false,
            soundTool = nil,
            want = nil,
        }
        local t = targets[1]
        if type(t) == "table" and t.item ~= nil then BridgeTask.smoke.want = t.item end
    end
    if kind == "eat" then
        BridgeTask.eat = {
            item = nil,
            phase = nil,
            since = 0,
            ticks = 0,
            bitesDone = 0,
            sound = nil,
            want = nil,
            target = nil,
            fetchTries = 0,
        }
        local t = targets[1]
        if type(t) == "table" and t.item ~= nil then BridgeTask.eat.want = t.item end
    end
    if kind == "fillWater" then
        BridgeTask.fillSink = opts ~= nil and opts.sink or nil
        BridgeTask.fillSource = opts ~= nil and opts.source or nil
        BridgeTask.fillItems = opts ~= nil and opts.items or nil
        BridgeTask.fillItem = opts ~= nil and opts.item or nil
        BridgeTask.fillPhase = nil
        BridgeTask.fillSince = 0
        BridgeTask.fillIndex = nil
        BridgeTask.fillTicks = nil
        BridgeTask.fillAmount = nil
        BridgeTask.fillTainted = false
        BridgeTask.fillNoRoom = nil
        BridgeTask.fillSoundAt = nil
        BridgeTask.fillSoundHandle = nil
        BridgeTask.fillPourType = nil
        BridgeTask.fillAnim = nil
    end
    if kind == "refuelGenerator" then
        BridgeTask.current = targets[1]
        BridgeTask.refuel = setmetatable({}, { __index = BridgeTask })
        BridgeTask.refuel.current = targets[1]
        BridgeTask.refuel.waterContainer = opts ~= nil and opts.item or nil
        BridgeTask.refuel.waterPhase = nil
        BridgeTask.refuel.phase = nil
        BridgeTask.refuel.waterPourStart = nil
        BridgeTask.refuel.waterPourSpan = nil
        BridgeTask.refuel.waterSoundId = nil
        BridgeTask.refuel.waterEmitter = nil
    end
    if kind == "waterPlants" then
        BridgeTask.waterContainer = nil
        BridgeTask.waterPhase = nil
        BridgeTask.waterPending = nil
        BridgeTask.waterPendingAt = nil
        BridgeTask.waterSource = nil
        BridgeTask.waterFill = nil
        BridgeTask.waterSources = nil
        BridgeTask.waterSourceI = nil
        BridgeTask.waterTried = nil
        BridgeTask.waterUses = nil
        BridgeTask.waterNeed = nil
        BridgeTask.waterFillWant = nil
        BridgeTask.waterPourStart = nil
        BridgeTask.waterPourSpan = nil
        BridgeTask.waterAnimStart = nil
        BridgeTask.waterRestarts = nil
        BridgeTask.waterHandsSet = nil
        BridgeTask.waterSavedPrimary = nil
        BridgeTask.waterSavedSecondary = nil
        BridgeTask.waterGoSaid = nil
        BridgeTask.waterForcePour = nil
        BridgeTask.waterApproachFor = nil
        BridgeTask.waterRetryTarget = nil
        BridgeTask.waterSoundId = nil
        BridgeTask.waterEmitter = nil
    end
    if kind == "fertilizePlants" then
        BridgeTask.feedJob = nil
    end
    if kind == "tendCrops" then
        BridgeTask.clearTendState()
        BridgeTask.waterLeave(Bridge.body)
    end
    if kind == "emptyFluid" then
        BridgeTask.emptyItems = opts ~= nil and opts.items or nil
        BridgeTask.emptyItem = opts ~= nil and opts.item or nil
        BridgeTask.emptyIndex = nil
        BridgeTask.emptyTicks = nil
        BridgeTask.emptySince = 0
        BridgeTask.emptySound = nil
        BridgeTask.emptyEmitter = nil
        BridgeTask.emptyPourType = nil
    end
    if kind == "shower" then
        BridgeTask.showerObj = opts ~= nil and opts.shower or nil
        BridgeTask.showerSq = opts ~= nil and opts.sq or nil
        BridgeTask.showerWaterSq = opts ~= nil and opts.waterSq or nil
        BridgeTask.showerFacing = opts ~= nil and opts.facing or nil
        BridgeTask.showerPhase = nil
        BridgeTask.showerSince = 0
        BridgeTask.showerSeen = nil
        BridgeTask.showerWaterOn = nil
        BridgeTask.showerWashSince = nil
        BridgeTask.showerWashStartH = nil
        BridgeTask.showerWashSaid = nil
        BridgeTask.showerSink = nil
        BridgeTask.showerWaterTotal = nil
        BridgeTask.showerWaterUsed = nil
        BridgeTask.showerWaterDry = nil
        BridgeTask.showerProgressStart = nil
        BridgeTask.showerProgressTotal = nil
        BridgeTask.showerPart = nil
        BridgeTask.showerOffTo = nil
        BridgeTask.showerTowel = nil
        BridgeTask.showerTowelAt = nil
        BridgeTask.showerDressAt = nil
        BridgeTask.showerDressed = nil
    end
    if kind == "bath" then
        BridgeTask.bathFaucet = opts ~= nil and opts.faucet or nil
        BridgeTask.bathTubObj = opts ~= nil and opts.tub or nil
        BridgeTask.bathTubSq = opts ~= nil and opts.sq or nil
        BridgeTask.bathWaterSq = opts ~= nil and (opts.waterSq or opts.sq) or nil
        BridgeTask.bathFacing = opts ~= nil and opts.facing or nil
        BridgeTask.bathSink = opts ~= nil and opts.sink or nil
        BridgeTask.bathPhase = nil
        BridgeTask.bathSince = 0
        BridgeTask.bathSeen = nil
        BridgeTask.bathWaterTotal = nil
        BridgeTask.bathWaterUsed = nil
        BridgeTask.bathProgressStart = nil
        BridgeTask.bathProgressTotal = nil
        BridgeTask.bathStartH = nil
        BridgeTask.bathStance = nil
        BridgeTask.bathStanceAt = nil
        BridgeTask.bathWashI = nil
        BridgeTask.bathWashAt = nil
        BridgeTask.bathWashDone = nil
        BridgeTask.bathOffTo = nil
        BridgeTask.bathReturn = nil
        BridgeTask.bathStandX = nil
        BridgeTask.bathStandY = nil
        BridgeTask.bathStandZ = nil
        BridgeTask.bathTubAlpha = nil
        BridgeTask.bathFaceAt = nil
        BridgeTask.bathOutAt = nil
        BridgeTask.bathCollide = nil
        BridgeTask.bathSnapLogged = nil
        BridgeTask.bathFillAt = nil
        BridgeTask.bathFillDone = nil
        BridgeTask.bathFillSound = nil
    end
    BridgeTask.prevForcedWalk = BridgeMove ~= nil and BridgeMove.forcedWalk or nil
    BridgeTask.forcedWalkSaved = true
    if BridgeMove ~= nil then BridgeMove.noClimb = false end
    BridgeTask.prevBlendOverride = BridgeMove ~= nil and BridgeMove.blendOverride or nil
    BridgeTask.blendSaved = true
    BridgeTask.cleanApplied = {}
    BridgeTask.chargeCleanSpend()
    BridgeTask.cleanSoundHandle = nil
    BridgeTask.subHands = nil
    BridgeTask.cleanHandsKey = nil
    BridgeTask.cleanStowPending = false
    BridgeTask.cleanDrawPending = false
    BridgeTask.tools = {}
    BridgeTask.toolsAt = {}
    BridgeTask.cleanGearCache = {}
    BridgeTask.cleanGearAt = {}
    BridgeTask.cleanKindCache, BridgeTask.cleanClassKey, BridgeTask.cleanClassAt, BridgeTask.cleanWallCache = nil, nil, nil, nil
    BridgeTask.plantKindCache, BridgeTask.plantKindKey, BridgeTask.plantKindAt = nil, nil, nil
    BridgeTask.danger, BridgeTask.dangerAt = nil, nil
    BridgeTask.chopRest = false
    BridgeTask.chopRestSitAt = nil
    BridgeTask.chopResumeAt = nil
    BridgeTask.mustTarget = nil
    BridgeTask.lootList = nil
    BridgeTask.lootIdx = nil
    BridgeTask.lootPending = nil
    BridgeTask.lootPendingAt = nil
    BridgeTask.lootAct = nil
    BridgeTask.lootSrc = nil
    BridgeTask.lootSettled = false
    BridgeTask.lootNextAt = nil
    BridgeTask.lootFullSaid = false
    BridgeTask.lootTook = 0
    BridgeTask.lootNames = nil
    BridgeTask.lootNoRoom = 0
    BridgeTask.lootFull = false
    BridgeTask.sitPlan = nil
    BridgeTask.sitUp = nil
    BridgeTask.sitAnimSeen = false
    BridgeTask.sitPathFails = 0
    BridgeTask.sitFailTick = nil
    BridgeTask.sitBestD = nil
    BridgeTask.sitCloseAt = nil
    BridgeTask.sitFromX, BridgeTask.sitFromY, BridgeTask.sitSlideAt = nil, nil, nil
    BridgeTask.sitRead = nil
    BridgeTask.sitBook = nil
    BridgeTask.sitReadWanted = nil
    BridgeTask.sitPageAt = nil
    BridgeTask.sitSleep = nil
    BridgeTask.readBook = nil
    BridgeTask.readPosture = nil
    BridgeTask.readPhase = nil
    BridgeTask.readSrc = nil
    BridgeTask.readSrcX, BridgeTask.readSrcY, BridgeTask.readSrcZ = nil, nil, nil
    BridgeTask.readFetchTries = nil
    BridgeTask.readReturnTries = nil
    BridgeTask.readReturnAt = nil
    BridgeTask.readReturnAct = nil
    BridgeTask.readChairPlan = nil
    BridgeTask.readChairTried = nil
    BridgeTask.readAnim = nil
    BridgeTask.readProp = nil
    BridgeTask.readStartH = nil
    BridgeTask.readSpanH = nil
    BridgeTask.readTickStart = nil
    BridgeTask.readTickSpan = nil
    BridgeTask.readPages = nil
    BridgeTask.readMilestone = nil
    BridgeTask.readSoundAt = nil
    BridgeTask.readAnimSeen = nil
    BridgeTask.layPlan = nil
    BridgeTask.layUp = nil
    BridgeTask.laySleep = false
    BridgeTask.layAnim = nil
    BridgeTask.layAnimSeen = false
    BridgeTask.layHintSaid = false
    BridgeTask.layCloseAt = nil
    BridgeTask.layFromX, BridgeTask.layFromY, BridgeTask.laySlideAt = nil, nil, nil
    BridgeTask.routeReset()
    BridgeTask.info = "start " .. tostring(kind)
    Bridge.follow = false
    Bridge.target = nil
    pcall(function() BridgeMove.stopPath(Bridge.body) end)
    pcall(function() BridgeFight.reset(Bridge.body) end)
    pcall(function() BridgeWeapon.cancelMove(nil) end)
    pcall(function() BridgeTask.clearChop(Bridge.body) end)


    if kind == "cleanUp" or kind == "washSink" or kind == "fillWater" or kind == "emptyFluid" or kind == "refuelGenerator" then pcall(stowCleanWeapon, Bridge.body) end


    local choreReady = true
    if BridgeTask.chore == true and kind == "tendCrops" then
        choreReady = false
        local level = 0
        pcall(function() level = BridgeSkills.level("Agriculture") end)
        local ctx = nil
        pcall(function()
            ctx = BridgeGardening ~= nil and BridgeGardening.tendContext(Bridge.body, level) or nil
        end)
        for i = 1, #BridgeTask.queue do
            local t = BridgeTask.queue[i]
            local sq = nil
            pcall(function() sq = BridgeGardening.squareAt(t) end)
            local plant = nil
            pcall(function() plant = BridgeGardening.plantAt(sq, false) end)
            local action = nil
            pcall(function() action = BridgeGardening.tendActionFor(plant, sq, ctx) end)
            if action ~= nil then choreReady = true break end
        end
    end
    BridgeTask.choreReady = BridgeTask.chore == true and choreReady or nil

    if BridgeTask.chore == true then
        if choreReady then Bridge.speakJob(BridgeTask.choreStartKey(), nil, nil, { ack = true }) end
    else
        local startText = nil
        if kind == "cleanUp" then
            local canAny = false
            for i = 1, #BridgeTask.queue do
                local t = BridgeTask.queue[i]
                local sq = getCell():getGridSquare(t.x, t.y, t.z)
                if BridgeTask.recordCleanNeeds(Bridge.body, sq) then canAny = true end
            end
            local needs = BridgeTask.cleanNeedsTable(
                BridgeTask.needImplement, BridgeTask.needFluid,
                BridgeTask.needPetrol, BridgeTask.needAshTool, BridgeTask.needCut)
            if needs.implement or needs.fluid or needs.petrol or needs.ash or needs.cut then
                startText = BridgeTask.cleanNeedText(needs, canAny and "start" or "need")
            end
        end
        if kind == "clearPlants" then
            BridgeTask.clearNeedCut = clearNeedPlants
            Bridge.speakAck(clearNeedPlants and "JobStartNeedCutTool" or "JobStart")
        elseif kind == "tendCrops" then
            local needs = nil
            pcall(function()
                needs = BridgeGardening ~= nil and BridgeGardening.tendNeedScan(Bridge.body, BridgeTask.queue, nil) or nil
            end)
            if needs ~= nil then
                BridgeTask.tendNeedFeed = needs.feed == true
                BridgeTask.tendNeedWater = needs.water == true
                BridgeTask.tendNeedSpray = needs.spray == true
                BridgeTask.tendNeedSkill = needs.skill == true
                startText = BridgeTask.tendNeedText(needs)
            end
        elseif kind == "exercise" then
        elseif kind == "anim" then
        elseif kind == "washSink" then
        elseif kind == "brushTeeth" then
            Bridge.speakAckText(U.sayGet("BrushTeethNow"))
        elseif kind == "smoke" then
            Bridge.speakAck("SmokeStart")
        elseif kind == "eat" then
            Bridge.speakAck("EatStart")
        elseif kind == "fillWater" then
        elseif kind == "refuelGenerator" then
        elseif kind == "emptyFluid" then
        elseif kind == "shower" then
        elseif kind == "bath" then
        elseif kind == "climbLadder" then
        elseif kind == "roam" then
        elseif kind == "pryDoor" then
            Bridge.speakAck("PryStart")
        elseif kind == "smashWindow" then
            Bridge.speakAck("SmashWindowStart")
        elseif kind == "openDoors" then
            Bridge.speakAck("DoorsOpenStart")
        elseif kind == "closeDoors" then
            Bridge.speakAck("DoorsCloseStart")
        elseif kind == "closeWindows" then
            Bridge.speakAck("WindowsCloseStart")
        elseif kind == "openWindows" then
            Bridge.speakAck("WindowsOpenStart")
        elseif kind == "openCurtains" then
            Bridge.speakAck("CurtainsOpenStart")
        elseif kind == "closeCurtains" then
            Bridge.speakAck("CurtainsCloseStart")
        elseif kind == "lightsOn" then
            Bridge.speakAck("LightsOnStart")
        elseif kind == "lightsOff" then
            Bridge.speakAck("LightsOffStart")
        elseif kind == "deposit" then
            Bridge.speakAck("JobDepositStart")
        elseif kind == "petAnimals" then
            Bridge.speakAck("JobPetStart")
        elseif kind == "tendAnimals" then
            Bridge.speakAck("JobTendAnimalsStart")
        elseif kind == "fillTroughs" then
            Bridge.speakAck("JobTroughStart")
        elseif kind == "animalCare" then
            Bridge.speakAck("JobAnimalCareStart")
        elseif kind == "read" then
            local info = nil
            if targets ~= nil and targets[1] ~= nil and targets[1].item ~= nil then
                info = BridgeTask.readInfoOf(targets[1].item)
            end
            Bridge.speakAck((info ~= nil and info.kind == "lit") and "ReadStart" or "ReadStartSkill")
        elseif startText ~= nil then
            Bridge.speakAckText(startText)
        else
            Bridge.speakAck("JobStart")
        end
    end
    local startExtra = ""
    if kind == "openDoors" or kind == "closeDoors" or kind == "closeWindows" or kind == "openWindows"
            or kind == "closeCurtains" or kind == "openCurtains" or kind == "lightsOn" or kind == "lightsOff" then
        local reach = BridgeTask.DOOR_REACH
        if kind == "closeWindows" or kind == "openWindows" then reach = BridgeTask.WINDOW_REACH end
        startExtra = " reach=" .. tostring(reach) .. " mode=" .. tostring(BridgeTask.doorMode)
    end
    U.log(string.format("===== job begin id=%d kind=%s targets=%d prevMode=%s%s =====",
        BridgeTask.jobId or 0, tostring(kind), #targets,
        tostring(BridgeTask.prevMode), startExtra))
    BridgeTask.cancelled = false
    return "started"
end

function BridgeTask.cancel(reason)
    if Bridge ~= nil and type(Bridge.lootClear) == "function" then Bridge.lootClear("area") end
    if Bridge ~= nil and type(Bridge.depositClearAll) == "function" then Bridge.depositClearAll() end
    if not BridgeTask.active then return "idle" end
    BridgeTask.nextJob = nil
    BridgeTask.cancelled = true
    local body = Bridge.body
    if BridgeTask.walkLadder ~= nil then
        if BridgeLadder ~= nil then pcall(BridgeLadder.cleanupSegment, body, false) end
        BridgeTask.walkLadder = nil
    end
    if BridgeRoute ~= nil then BridgeRoute.reset() end
    local ckind = BridgeTask.kind
    local cid = BridgeTask.jobId
    Bridge.noteEvent("job_cancel", tostring(ckind) .. " " .. tostring(reason))
    local def = ckind ~= nil and BridgeTask.kinds[ckind] or nil
    local usedPhase = BridgeTask.showerPhase or BridgeTask.bathPhase
    BridgeTask.cancelUsed = usedPhase ~= nil and usedPhase ~= "approach"
    if def ~= nil and def.leave ~= nil then pcall(def.leave, body) end
    if BridgeChores ~= nil then
        if (reason == "menu" or reason == "command")
                and type(BridgeChores.noteManualStop) == "function" then
            pcall(BridgeChores.noteManualStop, ckind)
        elseif type(BridgeChores.noteAbort) == "function" then
            pcall(BridgeChores.noteAbort, ckind)
        end
    end
    BridgeTask.active = false
    BridgeTask.state = "idle"
    BridgeTask.kind = nil
    BridgeTask.body = nil
    BridgeTask.queue = {}
    BridgeTask.current = nil
    BridgeTask.phase = nil
    BridgeTask.info = "cancel " .. tostring(reason)
    BridgeTask.pendingStart = nil
    BridgeTask.depositFull, BridgeTask.depositCount = nil, nil
    BridgeTask.target = nil
    BridgeTask.needImplement, BridgeTask.needFluid = nil, nil
    BridgeTask.needPetrol, BridgeTask.needAshTool = nil, nil
    BridgeTask.needCut = nil
    BridgeTask.clearNeedCut = nil
    BridgeTask.cleanApplied = {}
    BridgeTask.chargeCleanSpend()
    BridgeTask.cleanStowPending = false
    BridgeTask.tools = {}
    BridgeTask.toolsAt = {}
    BridgeTask.cleanGearCache = {}
    BridgeTask.cleanGearAt = {}
    BridgeTask.cleanKindCache, BridgeTask.cleanClassKey, BridgeTask.cleanClassAt, BridgeTask.cleanWallCache = nil, nil, nil, nil
    BridgeTask.plantKindCache, BridgeTask.plantKindKey, BridgeTask.plantKindAt = nil, nil, nil
    BridgeTask.danger, BridgeTask.dangerAt = nil, nil
    BridgeTask.watchBumpSince = nil
    BridgeTask.washSink = nil
    BridgeTask.washPhase = nil
    BridgeTask.washSince = 0
    BridgeTask.washTicks = nil
    BridgeTask.brushSink = nil
    BridgeTask.brushPhase = nil
    BridgeTask.brushSince = 0
    BridgeTask.brushTicks = nil
    BridgeTask.brushSoundAt = nil
    BridgeTask.brushSoundId = nil
    BridgeTask.fillSink = nil
    BridgeTask.fillSource = nil
    BridgeTask.refuel = nil
    BridgeTask.fillPhase = nil
    BridgeTask.fillItems = nil
    BridgeTask.fillItem = nil
    BridgeTask.fillIndex = nil
    BridgeTask.fillTicks = nil
    BridgeTask.fillAmount = nil
    BridgeTask.emptyItems = nil
    BridgeTask.emptyItem = nil
    BridgeTask.emptyIndex = nil
    BridgeTask.emptyTicks = nil
    BridgeTask.clearCorpseState()
    BridgeTask.chopRest = false
    BridgeTask.chopRestSitAt = nil
    BridgeTask.chopResumeAt = nil
    BridgeTask.lootList = nil
    BridgeTask.lootIdx = nil
    BridgeTask.lootPending = nil
    BridgeTask.lootPendingAt = nil
    BridgeTask.lootAct = nil
    BridgeTask.lootSrc = nil
    BridgeTask.lootSettled = false
    BridgeTask.lootNextAt = nil
    BridgeTask.lootFullSaid = false
    BridgeTask.lootTook = 0
    BridgeTask.lootNames = nil
    BridgeTask.lootNoRoom = 0
    BridgeTask.lootFull = false
    BridgeTask.layPlan = nil
    BridgeTask.layUp = nil
    BridgeTask.laySleep = false
    BridgeTask.layAnim = nil
    BridgeTask.layAnimSeen = false
    BridgeTask.layHintSaid = false
    BridgeTask.layCloseAt = nil
    BridgeTask.layFromX, BridgeTask.layFromY, BridgeTask.laySlideAt = nil, nil, nil
    restoreForcedWalk()
    if body ~= nil then pcall(endCleanHands, body) end
    if body ~= nil then pcall(stopCleanSound, body) end
    if body ~= nil then pcall(restoreHands, body) end
    if body ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
    if reason ~= "mode" and Bridge.setMode ~= nil then
        local mode = "follow"
        if reason ~= "danger" and ((def ~= nil and def.restoreMode == true) or BridgeTask.prevMode == "home") then
            mode = BridgeTask.prevMode or "follow"
        end
        Bridge.setMode(mode)
    end
    if reason == "danger" then Bridge.speak("JobDanger")
    elseif reason == "noAxe" then
        if BridgeTask.chore ~= true then Bridge.speak("JobNoAxe") end
    elseif reason == "noSupplies" then BridgeTask.speakMissing(ckind) end
    U.log(string.format("===== job end id=%s kind=%s outcome=cancel reason=%s =====",
        tostring(cid or "-"), tostring(ckind), tostring(reason)))
    BridgeTask.jobId = nil
    BridgeTask.chore = nil
    BridgeTask.choreRow = nil
    BridgeTask.choreReady = nil
    BridgeTask.roamOpts = nil
    BridgeTask.dwellSince = nil
    BridgeTask.dwellOpts = nil
    return "cancelled"
end

function BridgeTask.finish()
    if not BridgeTask.active then return "idle" end
    if BridgeTask.walkLadder ~= nil then
        if BridgeLadder ~= nil then pcall(BridgeLadder.cleanupSegment, Bridge.body, false) end
        BridgeTask.walkLadder = nil
    end
    if BridgeTask.tendContinue ~= nil then
        local nextPart = BridgeTask.tendContinue
        if nextPart() == true then return "continue" end
        BridgeTask.tendContinue = nil
    end
    BridgeTask.chargeCleanSpend()
    local tendText = nil
    if BridgeTask.kind == "tendCrops" then
        pcall(function()
            local targets = {}
            for i = 1, #BridgeTask.queue do targets[i] = BridgeTask.queue[i] end
            if BridgeTask.current ~= nil then targets[#targets + 1] = BridgeTask.current end
            local needs = BridgeGardening ~= nil and BridgeGardening.tendNeedScan(Bridge.body, targets, nil) or nil
            if needs == nil then needs = {} end
            needs.feed = needs.feed == true or BridgeTask.tendNeedFeed == true
            needs.water = needs.water == true or BridgeTask.tendNeedWater == true
            needs.spray = needs.spray == true or BridgeTask.tendNeedSpray == true
            tendText = BridgeTask.tendNeedText(needs)
        end)
        if tendText == nil and (BridgeTask.doneCount or 0) > 0
                and BridgeGardening ~= nil and type(BridgeGardening.tendSay) == "function" then
            pcall(function() BridgeGardening.tendSay("EvTendingDone", "TendDone") end)
        end
    end
    local body = Bridge.body
    local clearNeed = BridgeTask.clearNeedCut == true
    BridgeTask.clearNeedCut = nil
    local finishKind = BridgeTask.kind
    local finishId = BridgeTask.jobId
    local finishLabel = tostring(finishKind)
    if finishKind == "fillWater" and BridgeTask.fillSource ~= nil
            and type(BridgeTask.fillSource.fluid) == "function" then
        local fl = nil
        pcall(function() fl = BridgeTask.fillSource.fluid() end)
        if fl == Fluid.Petrol then finishLabel = "fillPetrol" end
    end
    local doneN = BridgeTask.doneCount or 0
    local failN = BridgeTask.failCount or 0
    local outcome = "none"
    if BridgeTask.cancelled == true then
        outcome = "cancelled"
    elseif doneN > 0 and failN > 0 then
        outcome = "partial"
    elseif doneN > 0 then
        outcome = "done"
    elseif BridgeTask.blockedReason ~= nil then
        outcome = "blocked"
    end
    local endText = finishLabel .. " " .. outcome
    if doneN > 0 then endText = endText .. " done " .. tostring(doneN) end
    if failN > 0 then endText = endText .. " fail " .. tostring(failN) end
    if finishKind ~= "lootArea" then
        Bridge.noteEvent("job_end", endText)
        if finishKind ~= nil and Bridge.store ~= nil then
            local jobs = BridgeData.jobsOf(Bridge.store)
            if jobs[finishKind] ~= true then
                jobs[finishKind] = true
                Bridge.noteEvent("job_first", endText)
                if Bridge.mp then
                    pcall(function()
                        sendClientCommand(BridgeData.owner(), "Bridge", "state", { jobs = BridgeData.cleanJobs(Bridge.store.jobs) })
                    end)
                end
            end
        end
    end
    if BridgeRoute ~= nil then BridgeRoute.reset() end
    local def = BridgeTask.kind ~= nil and BridgeTask.kinds[BridgeTask.kind] or nil
    if def ~= nil and def.leave ~= nil then pcall(def.leave, body) end
    local prev = BridgeTask.prevMode or "follow"
    BridgeTask.active = false
    BridgeTask.state = "idle"
    BridgeTask.kind = nil
    BridgeTask.body = nil
    BridgeTask.queue = {}
    BridgeTask.current = nil
    BridgeTask.phase = nil
    BridgeTask.tendPart = nil
    BridgeTask.tendHutch = nil
    BridgeTask.tendAnimal = nil
    BridgeTask.tendContinue = nil
    BridgeTask.cleanStowPending = false
    BridgeTask.watchBumpSince = nil
    BridgeTask.washSink = nil
    BridgeTask.washPhase = nil
    BridgeTask.washSince = 0
    BridgeTask.washTicks = nil
    BridgeTask.brushSink = nil
    BridgeTask.brushPhase = nil
    BridgeTask.brushSince = 0
    BridgeTask.brushTicks = nil
    BridgeTask.brushSoundAt = nil
    BridgeTask.brushSoundId = nil
    BridgeTask.fillSink = nil
    BridgeTask.fillSource = nil
    BridgeTask.refuel = nil
    BridgeTask.fillPhase = nil
    BridgeTask.fillItems = nil
    BridgeTask.fillItem = nil
    BridgeTask.fillIndex = nil
    BridgeTask.fillTicks = nil
    BridgeTask.fillAmount = nil
    BridgeTask.emptyItems = nil
    BridgeTask.emptyItem = nil
    BridgeTask.emptyIndex = nil
    BridgeTask.emptyTicks = nil
    BridgeTask.chopRest = false
    BridgeTask.chopRestSitAt = nil
    BridgeTask.chopResumeAt = nil
    BridgeTask.info = "done"
    Bridge.target = nil
    local wasLootFull = BridgeTask.lootFull == true
    local wasGrabOnly = BridgeTask.grabOnly == true
    local depositFull = BridgeTask.depositFull == true
    if finishKind == "deposit" and Bridge ~= nil and type(Bridge.depositFlushAll) == "function" then
        Bridge.depositFlushAll()
    end
    BridgeTask.depositFull = nil
    BridgeTask.depositCount = nil
    BridgeTask.lootList = nil
    BridgeTask.lootIdx = nil
    BridgeTask.lootPending = nil
    BridgeTask.lootPendingAt = nil
    BridgeTask.lootAct = nil
    BridgeTask.lootSrc = nil
    BridgeTask.lootNames = nil
    BridgeTask.lootSettled = false
    BridgeTask.lootNextAt = nil
    BridgeTask.lootFullSaid = false
    if finishKind == "lootArea" and Bridge ~= nil and type(Bridge.lootFlush) == "function" then
        Bridge.lootFlush("area")
    end
    BridgeTask.lootTook = 0
    BridgeTask.lootNames = nil
    BridgeTask.lootNoRoom = 0
    BridgeTask.lootFull = false
    if body ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
    if Bridge.setMode ~= nil then Bridge.setMode(prev) end
    if finishKind == "deposit" or finishKind == "lootArea" then
        if BridgeBackup ~= nil and type(BridgeBackup.flushNow) == "function" then pcall(BridgeBackup.flushNow) end
    end
    if body ~= nil then pcall(endCleanHands, body) end
    if body ~= nil then pcall(stopCleanSound, body) end
    if body ~= nil then pcall(restoreHands, body) end


    local needs = BridgeTask.cleanNeedsTable(
        BridgeTask.needImplement, BridgeTask.needFluid,
        BridgeTask.needPetrol, BridgeTask.needAshTool, BridgeTask.needCut)
    BridgeTask.needImplement, BridgeTask.needFluid = nil, nil
    BridgeTask.needPetrol, BridgeTask.needAshTool = nil, nil
    BridgeTask.needCut = nil
    BridgeTask.clearCorpseState()
    restoreForcedWalk()
    local needText = nil
    if needs.implement or needs.fluid or needs.petrol or needs.ash or needs.cut then
        needText = BridgeTask.cleanNeedText(needs, (BridgeTask.doneCount or 0) > 0 and "partial" or "need")
    end


    if BridgeTask.chore == true then
    elseif BridgeTask.quiet == true then
    elseif depositCount ~= nil and depositCount > 0 then
        if depositFull then
            Bridge.speak(depositCount == 1 and "JobDepositDoneFullOne" or "JobDepositDoneFull", depositCount)
        else
            Bridge.speak(depositCount == 1 and "JobDepositDoneOne" or "JobDepositDone", depositCount)
        end
    elseif clearNeed then
        Bridge.speak((BridgeTask.doneCount or 0) > 0 and "JobPartialNeedCutTool" or "JobNeedCutTool")
    elseif needText ~= nil then
        Bridge.speakText(needText)
    elseif tendText ~= nil then
        Bridge.speakText(tendText)
    elseif finishKind == "roam" then
    elseif (BridgeTask.failCount or 0) > 0 then
        if (finishKind == "closeWindows" or finishKind == "openWindows"
                or finishKind == "closeCurtains" or finishKind == "openCurtains"
                or finishKind == "lightsOn" or finishKind == "lightsOff")
                and (BridgeTask.doneCount or 0) == 0 then
            Bridge.speakJob("JobNoPath")
        elseif finishKind == "openDoors" or finishKind == "closeDoors" then
        elseif (BridgeTask.doneCount or 0) > 0 then
            Bridge.speakJob("JobPartialUnreachable")
        elseif not BridgeTask.spokeUnreachable then

            Bridge.speakJob(BridgeTask.unreachableKey(BridgeTask.blockedReason))
        elseif U.noPathKey(BridgeTask.blockedReason) ~= "JobNoPath" then


            Bridge.speakJob("JobNoPath")
        end
    else
        if finishKind == "closeWindows" or finishKind == "openWindows"
                or finishKind == "closeCurtains" or finishKind == "openCurtains"
                or finishKind == "lightsOn" or finishKind == "lightsOff" then
            local opening = finishKind == "openWindows" or finishKind == "openCurtains" or finishKind == "lightsOn"
            local curtain = finishKind == "openCurtains" or finishKind == "closeCurtains"
            local light = finishKind == "lightsOn" or finishKind == "lightsOff"
            if (BridgeTask.doneCount or 0) > 0 then
                if light then
                    Bridge.speak(opening and "LightsOnDone" or "LightsOffDone")
                elseif curtain then
                    Bridge.speak(opening and "CurtainsOpenDone" or "CurtainsCloseDone")
                else
                    Bridge.speak(opening and "WindowsOpenDone" or "WindowsCloseDone")
                end
            else
                Bridge.speak("JobNoPath")
            end
        elseif finishKind == "smashWindow" then
            if (BridgeTask.doneCount or 0) > 0 then Bridge.speak("SmashWindowDone") else Bridge.speak("SmashWindowFail") end
        elseif finishKind == "sit" or finishKind == "lay" or finishKind == "exercise" or finishKind == "washSink"
                or finishKind == "fillWater" or finishKind == "refuelGenerator" or finishKind == "emptyFluid" or finishKind == "pryDoor"
                or finishKind == "shower" or finishKind == "bath" or finishKind == "anim" or finishKind == "harvestCrops"
                or finishKind == "digFurrows" or finishKind == "sowSeeds"
                or finishKind == "fertilizePlants" or finishKind == "tendCrops" or finishKind == "climbLadder"
                or finishKind == "read" then
            if (finishKind == "washSink" or finishKind == "shower" or finishKind == "bath")
                    and (BridgeTask.doneCount or 0) > 0 then
                Bridge.noteEvent("wash", tostring(finishKind) .. " x" .. tostring(BridgeTask.doneCount or 0))
            end
        elseif finishKind == "brushTeeth" then
            if (BridgeTask.doneCount or 0) > 0 then Bridge.speakText(U.sayGet("MintyFresh")) end
        elseif finishKind == "smoke" then
            if (BridgeTask.doneCount or 0) > 0 then Bridge.speak("SmokeDone") end
        elseif finishKind == "eat" then
            if (BridgeTask.doneCount or 0) > 0 then Bridge.speak("EatDone") end
        elseif finishKind == "petAnimals" then
            if (BridgeTask.doneCount or 0) > 0 then Bridge.speak("JobPetDone") end
        elseif finishKind == "tendAnimals" then
            if (BridgeTask.doneCount or 0) > 0 then Bridge.speak("JobTendAnimalsDone") end
        elseif finishKind == "fillTroughs" then
            if (BridgeTask.doneCount or 0) > 0 then BridgeTask.troughSay("JobTroughDone") end
        elseif finishKind == "animalCare" then
            if (BridgeTask.doneCount or 0) > 0 then Bridge.speak("JobAnimalCareDone") end
        elseif depositFull then
            Bridge.speak("JobLootFull")
        elseif wasLootFull then
            Bridge.speak("JobLootFull")
        elseif wasGrabOnly then
            Bridge.speak("JobDone")
        else
            Bridge.speak("JobDone")
        end
    end
    U.log(string.format("===== job end id=%s kind=%s done=%s failed=%s outcome=done =====",
        tostring(finishId or "-"), tostring(finishKind),
        tostring(BridgeTask.doneCount), tostring(BridgeTask.failCount)))
    BridgeTask.jobId = nil
    BridgeTask.chore = nil
    BridgeTask.choreRow = nil
    BridgeTask.choreReady = nil
    BridgeTask.roamOpts = nil
    BridgeTask.dwellSince = nil
    BridgeTask.dwellOpts = nil
    local nextJob = BridgeTask.nextJob
    BridgeTask.nextJob = nil
    if nextJob ~= nil then
        BridgeTask.start(nextJob.kind, nextJob.targets, nextJob.corpseDest, nextJob.opts)
    end
    return "done"
end


function BridgeTask.progress()
    if not BridgeTask.active or BridgeTask.state ~= "running" then return nil end
    local t = Bridge.time
    if BridgeTask.kind == "read" and BridgeTask.readPhase == "read" then
        local frac = BridgeTask.readFrac()
        if frac ~= nil then return frac end
    end
    if BridgeTask.kind == "animalCare"
            or (BridgeTask.kind == "tendAnimals" and BridgeTask.tendPart == "hutch") then
        local W = BridgeTask.hutchWater
        if W ~= nil and W.waterFill ~= nil and W.waterFill.fillTicks ~= nil
                and W.waterFill.fillSince ~= nil then
            local span = W.waterFill.fillTicks
            if span <= 0 then span = 1 end
            local p = (Bridge.time - W.waterFill.fillSince) * U.ffMult() / span
            if p < 0 then p = 0 elseif p > 1 then p = 1 end
            return p
        end
        if BridgeTask.hutchPoseStart ~= nil and BridgeTask.hutchPoseSpan ~= nil then
            local span = BridgeTask.hutchPoseSpan
            if span <= 0 then span = 1 end
            local p = (Bridge.time - BridgeTask.hutchPoseStart) * U.ffMult() / span
            if p < 0 then p = 0 elseif p > 1 then p = 1 end
            return p
        end
        if BridgeTask.hutchDepositAt ~= nil then
            local span = BridgeTask.LOOT_ITEM_TIME or 30
            if span <= 0 then span = 1 end
            local p = (Bridge.time - BridgeTask.hutchDepositAt) * U.ffMult() / span
            if p < 0 then p = 0 elseif p > 1 then p = 1 end
            return p
        end
    end
    if BridgeTask.kind == "fillTroughs" then
        local T = BridgeTask.troughWater
        if T ~= nil and T.waterFill ~= nil and T.waterFill.fillTicks ~= nil
                and T.waterFill.fillSince ~= nil then
            local span = T.waterFill.fillTicks
            if span <= 0 then span = 1 end
            local p = (Bridge.time - T.waterFill.fillSince) * U.ffMult() / span
            if p < 0 then p = 0 elseif p > 1 then p = 1 end
            return p
        end
        if T ~= nil and T.waterPourStart ~= nil and T.waterPourSpan ~= nil then
            local span = T.waterPourSpan
            if span <= 0 then span = 1 end
            local p = (Bridge.time - T.waterPourStart) * U.ffMult() / span
            if p < 0 then p = 0 elseif p > 1 then p = 1 end
            return p
        end
        if BridgeTask.troughFeedStart ~= nil then
            local span = BridgeTask.LOOT_ITEM_TIME or 30
            if span <= 0 then span = 1 end
            local p = (Bridge.time - BridgeTask.troughFeedStart) * U.ffMult() / span
            if p < 0 then p = 0 elseif p > 1 then p = 1 end
            return p
        end
    end
    if BridgeTask.kind == "refuelGenerator" then
        local T = BridgeTask.refuel
        if T ~= nil and T.waterPourStart ~= nil and T.waterPourSpan ~= nil then
            local span = T.waterPourSpan
            if span <= 0 then span = 1 end
            local p = (Bridge.time - T.waterPourStart) * U.ffMult() / span
            if p < 0 then p = 0 elseif p > 1 then p = 1 end
            return p
        end
    end
    if (BridgeTask.kind == "petAnimals"
            or (BridgeTask.kind == "tendAnimals" and BridgeTask.tendPart == "animal"))
            and BridgeTask.phase == "pose"
            and BridgeTask.petStart ~= nil and BridgeTask.petTicks ~= nil then
        local span = BridgeTask.petTicks
        if span <= 0 then span = 1 end
        local p = (t - BridgeTask.petStart) * U.ffMult() / span
        if p < 0 then p = 0 elseif p > 1 then p = 1 end
        return p
    end
    if BridgeTask.phase == "scrub" and BridgeTask.scrubStart ~= nil then
        local span = BridgeTask.cleanSpan or BridgeTask.SCRUB_TIME or 1
        if span <= 0 then span = 1 end
        local p = (t - BridgeTask.scrubStart) * U.ffMult() / span
        if p < 0 then p = 0 elseif p > 1 then p = 1 end
        return p
    end
    if BridgeTask.washPhase == "washing" and BridgeTask.washSince ~= nil then
        local span = BridgeTask.washTicks or 420
        if span <= 0 then span = 1 end
        local p = (t - BridgeTask.washSince) * U.ffMult() / span
        if p < 0 then p = 0 elseif p > 1 then p = 1 end
        return p
    end
    if BridgeTask.brushPhase == "brushing" and BridgeTask.brushSince ~= nil and BridgeTask.brushTicks ~= nil then
        local span = BridgeTask.brushTicks
        if span <= 0 then span = 1 end
        local p = (t - BridgeTask.brushSince) * U.ffMult() / span
        if p < 0 then p = 0 elseif p > 1 then p = 1 end
        return p
    end
    if BridgeTask.fillPhase == "filling" and BridgeTask.fillSince ~= nil and BridgeTask.fillTicks ~= nil then
        local span = BridgeTask.fillTicks
        if span <= 0 then span = 1 end
        local p = (t - BridgeTask.fillSince) * U.ffMult() / span
        if p < 0 then p = 0 elseif p > 1 then p = 1 end
        return p
    end
    local wf = BridgeTask.waterFill
    if wf ~= nil and wf.fillTicks ~= nil and wf.fillSince ~= nil then
        local span = wf.fillTicks
        if span <= 0 then span = 1 end
        local p = (t - wf.fillSince) * U.ffMult() / span
        if p < 0 then p = 0 elseif p > 1 then p = 1 end
        return p
    end
    if BridgeTask.emptyTicks ~= nil and BridgeTask.emptySince ~= nil then
        local span = BridgeTask.emptyTicks
        if span <= 0 then span = 1 end
        local p = (t - BridgeTask.emptySince) * U.ffMult() / span
        if p < 0 then p = 0 elseif p > 1 then p = 1 end
        return p
    end
    if BridgeTask.phase == "pry" and BridgeTask.swingStart ~= nil then
        local span = BridgeTask.PRY_TIME or 190
        if span <= 0 then span = 1 end
        local p = (t - BridgeTask.swingStart) * U.ffMult() / span
        if p < 0 then p = 0 elseif p > 1 then p = 1 end
        return p
    end
    if BridgeTask.kind == "harvestCrops" and BridgeTask.phase == "harvest"
            and BridgeTask.harvestStart ~= nil then
        local span = 1
        if BridgeGardening ~= nil and BridgeGardening.HARVEST_TIME ~= nil then
            span = BridgeGardening.HARVEST_TIME
        end
        if span <= 0 then span = 1 end
        local p = (t - BridgeTask.harvestStart) * U.ffMult() / span
        if p < 0 then p = 0 elseif p > 1 then p = 1 end
        return p
    end
    if BridgeTask.kind == "digFurrows" and BridgeTask.phase == "dig"
            and BridgeTask.digStart ~= nil then
        local span = 1
        if BridgeGardening ~= nil and BridgeGardening.DIG_TIME ~= nil then
            span = BridgeGardening.DIG_TIME
        end
        if span <= 0 then span = 1 end
        local p = (t - BridgeTask.digStart) * U.ffMult() / span
        if p < 0 then p = 0 elseif p > 1 then p = 1 end
        return p
    end
    if BridgeTask.kind == "shower" and BridgeTask.showerPhase == "washing"
            and BridgeTask.showerWashFrac ~= nil then
        local frac = nil
        pcall(function() frac = BridgeTask.showerWashFrac() end)
        if frac ~= nil then return frac end
    end
    if BridgeTask.kind == "bath" and BridgeTask.bathPhase == "soak" then
        local frac = nil
        pcall(function() frac = BridgeTask.bathWashFrac() end)
        if frac ~= nil then return frac end
    end
    if BridgeTask.kind == "tendCrops" then
        local cj = BridgeTask.cureJob
        if cj ~= nil and cj.phase == "pour" and cj.startAt ~= nil then
            local span = 1
            if BridgeGardening ~= nil and BridgeGardening.CURE_TIME ~= nil then
                span = BridgeGardening.CURE_TIME
            end
            if span <= 0 then span = 1 end
            local p = (t - cj.startAt) * U.ffMult() / span
            if p < 0 then p = 0 elseif p > 1 then p = 1 end
            return p
        end
        if BridgeTask.phase == "work" and BridgeTask.clearStart ~= nil then
            local span = BridgeTask.GRASS_TIME or 50
            if span <= 0 then span = 1 end
            local p = (t - BridgeTask.clearStart) * U.ffMult() / span
            if p < 0 then p = 0 elseif p > 1 then p = 1 end
            return p
        end
    end
    return nil
end

local function safeItemName(item)
    local name = nil
    pcall(function()
        if item ~= nil and item.getName ~= nil then name = item:getName() end
    end)
    if name == nil then return "-" end
    return tostring(name)
end

function BridgeTask.statusLine()
    local t = BridgeTask.current
    local tx, ty, tz = "-", "-", "-"
    if t ~= nil then
        tx, ty, tz = tostring(t.x or "-"), tostring(t.y or "-"), tostring(t.z or "-")
    end
    local spot = BridgeTask.spot
    local sx, sy = "-", "-"
    if spot ~= nil then
        sx, sy = tostring(spot.x or "-"), tostring(spot.y or "-")
    end
    local listN = 0
    if BridgeTask.lootList ~= nil then listN = #BridgeTask.lootList end
    local nextAt = "-"
    if BridgeTask.lootNextAt ~= nil then
        nextAt = string.format("%.1f", BridgeTask.lootNextAt - Bridge.time)
    end
    local gestures = 0
    if BridgeInventory ~= nil and BridgeInventory.gestures ~= nil then
        gestures = #BridgeInventory.gestures
    end
    local qn = BridgeTask.queue ~= nil and #BridgeTask.queue or 0
    return string.format("kind=%s phase=%s info=%s active=%s target=%s,%s,%s queue=%d spot=%s,%s progressAge=%.1f still=%s bestD=%s pathFails=%s lootSettled=%s list=%d idx=%s pending=%s nextAt=%s noRoom=%s gestures=%d",
        tostring(BridgeTask.kind), tostring(BridgeTask.phase), tostring(BridgeTask.info), tostring(BridgeTask.active),
        tx, ty, tz, qn, sx, sy,
        Bridge.time - (BridgeTask.progressAt or Bridge.time),
        tostring(BridgeTask.still or 0), tostring(BridgeTask.bestD or "-"), tostring(BridgeTask.pathFails or 0),
        tostring(BridgeTask.lootSettled), listN, tostring(BridgeTask.lootIdx or "-"),
        safeItemName(BridgeTask.lootPending), nextAt, tostring(BridgeTask.lootNoRoom or 0), gestures)
end

function BridgeTask.bodyLine()
    local body = Bridge.body
    if body == nil then return "body=-" end
    local bx, by, bz = 0, 0, 0
    local asn, bump, fin = "-", "-", "-"
    pcall(function() bx, by, bz = body:getX(), body:getY(), body:getZ() end)
    pcall(function() asn = tostring(body:getActionStateName()) end)
    pcall(function() bump = tostring(body:getBumpType()) end)
    pcall(function() fin = tostring(body:getVariableBoolean("BumpAnimFinished")) end)
    local pathing, moving, steering, hold = false, false, false, false
    if BridgeMove ~= nil then
        pathing = BridgeMove.pathing == true
        moving = BridgeMove.moving == true
        steering = BridgeMove.steering == true
    end
    hold = Bridge.holdPos ~= nil
    local pd = "-"
    local red = BridgeData ~= nil and BridgeData.owner ~= nil and BridgeData.owner() or nil
    if red ~= nil then
        pcall(function()
            local dx, dy = body:getX() - red:getX(), body:getY() - red:getY()
            pd = string.format("%.1f", math.sqrt(dx * dx + dy * dy))
        end)
    end
    return string.format("body=%.2f,%.2f,%.2f asn=%s bump=%s fin=%s pathing=%s moving=%s steering=%s holdPos=%s playerD=%s",
        bx, by, bz, tostring(asn), tostring(bump), tostring(fin),
        tostring(pathing), tostring(moving), tostring(steering), tostring(hold), tostring(pd))
end


function BridgeTask.diag()
    if not BridgeTask.active then return end
    local now = Bridge.time
    local t = BridgeTask.current
    local tx = t ~= nil and t.x or nil
    local ty = t ~= nil and t.y or nil
    local tz = t ~= nil and t.z or nil
    local qn = BridgeTask.queue ~= nil and #BridgeTask.queue or 0
    local changed = BridgeTask.diagKind ~= BridgeTask.kind
        or BridgeTask.diagPhase ~= BridgeTask.phase
        or BridgeTask.diagTx ~= tx
        or BridgeTask.diagTy ~= ty
        or BridgeTask.diagTz ~= tz
        or BridgeTask.diagQN ~= qn
        or BridgeTask.diagLootIdx ~= BridgeTask.lootIdx
        or BridgeTask.diagPending ~= BridgeTask.lootPending
    if changed and BridgeTask.diagLastAt ~= nil and (now - BridgeTask.diagLastAt) < 60 then
        changed = false
    end
    local due = BridgeTask.diagNextAt == nil or now >= BridgeTask.diagNextAt
    if not due and not changed then return end
    BridgeTask.diagKind = BridgeTask.kind
    BridgeTask.diagPhase = BridgeTask.phase
    BridgeTask.diagTx = tx
    BridgeTask.diagTy = ty
    BridgeTask.diagTz = tz
    BridgeTask.diagQN = qn
    BridgeTask.diagLootIdx = BridgeTask.lootIdx
    BridgeTask.diagPending = BridgeTask.lootPending
    BridgeTask.diagNextAt = now + BridgeTask.DIAG_GAP
    BridgeTask.diagLastAt = now
    U.log("taskdiag id=" .. tostring(BridgeTask.jobId or "-") .. " "
        .. BridgeTask.statusLine() .. " " .. BridgeTask.bodyLine())
    if BridgeTask.kind == "fillTroughs" then
        local w = BridgeTask.troughWater
        local contName = "-"
        if w ~= nil and w.waterContainer ~= nil then
            pcall(function() contName = w.waterContainer:getName() end)
        end
        local water, maxWater, feed, maxFeed = 0, 0, 0, 0
        if type(BridgeTask.current) == "table" then
            water, maxWater, feed, maxFeed = S.troughLevels(BridgeTask.current)
        end
        U.log(string.format("troughdiag phase=%s wphase=%s pending=%s age=%.1f fill=%s cont=%s feedPending=%s trips=%d/%d water=%.1f/%.1f feed=%.1f/%.1f",
            tostring(BridgeTask.troughPhase), tostring(w and w.waterPhase),
            tostring(BridgeTask.troughPending ~= nil),
            BridgeTask.troughPendingAt ~= nil and (Bridge.time - BridgeTask.troughPendingAt) or -1,
            tostring(w ~= nil and w.waterFill ~= nil),
            tostring(contName), tostring(BridgeTask.troughFeedPending ~= nil),
            BridgeTask.troughTrip or 0, BridgeTask.troughTripFeed or 0,
            water or 0, maxWater or 0, feed or 0, maxFeed or 0))
    end
    if BridgeTask.kind == "animalCare"
            or (BridgeTask.kind == "tendAnimals" and BridgeTask.tendPart == "hutch") then
        local w = BridgeTask.hutchWater
        local info = BridgeTask.hutchInfoCache
        local contName = "-"
        if w ~= nil and w.waterContainer ~= nil then
            pcall(function() contName = w.waterContainer:getName() end)
        end
        local entry = BridgeTask.current
        U.log(string.format("hutchdiag phase=%s icoords=%s,%s,%s dirt=%s nest=%s eggs=%s hatched=%s door=%s noToolSaid=%s noWaterSaid=%s wphase=%s fill=%s pending=%s age=%.1f cont=%s",
            tostring(BridgeTask.hutchPhase),
            tostring(entry ~= nil and entry.x or "-"), tostring(entry ~= nil and entry.y or "-"),
            tostring(entry ~= nil and entry.z or "-"),
            tostring(info ~= nil and info.floorDirt or "-"), tostring(info ~= nil and info.nestDirt or "-"),
            tostring(info ~= nil and info.eggs or "-"),
            tostring(BridgeTask.hutchOpenedHatch), tostring(BridgeTask.hutchOpenedDoor),
            tostring(BridgeTask.hutchSaidTool == true),
            tostring(BridgeTask.hutchSaidWater == true),
            tostring(w ~= nil and w.waterPhase), tostring(w ~= nil and w.waterFill ~= nil),
            tostring(BridgeTask.hutchPending ~= nil),
            BridgeTask.hutchPendingAt ~= nil and (Bridge.time - BridgeTask.hutchPendingAt) or -1,
            tostring(contName)))
    end
end

function BridgeTask.watchdog(body, def)
    if not BridgeTask.WATCHDOG_ENABLED then return end
    if not BridgeTask.active or body == nil or def == nil then return end
    local kind = BridgeTask.kind
    if kind == "roam" and BridgeTask.phase == "dwell" then return end
    if kind == "sit" or kind == "lay" or kind == "sleep" or kind == "exercise"
        or kind == "anim" or kind == "hug" or kind == "shower" or kind == "bath" or kind == "wash"
        or kind == "climbLadder" or kind == "smoke" or kind == "read" or kind == "eat"
        or ((kind == "petAnimals" or kind == "tendAnimals") and BridgeTask.phase == "pose") then
        return
    end
    local now = Bridge.time
    if BridgeTask.watchCooldown ~= nil and now < BridgeTask.watchCooldown then return end
    local moving = BridgeMove ~= nil and (BridgeMove.pathing or BridgeMove.moving or BridgeMove.steering)
    local busy = false
    if BridgeMove ~= nil and (BridgeMove.doorAct ~= nil or BridgeMove.window ~= nil
        or BridgeMove.cross ~= nil or BridgeMove.pendingClimb ~= nil) then busy = true end
    if BridgeTask.lootPending ~= nil then busy = true end
    if BridgeTask.lootNextAt ~= nil and now < BridgeTask.lootNextAt then busy = true end
    if BridgeInventory ~= nil and BridgeInventory.gestureRunning ~= nil and BridgeInventory.gestureRunning() then busy = true end
    if moving or busy then
        BridgeTask.watchFlips = 0
        BridgeTask.watchPrev = nil
        BridgeTask.watchSince = now
        BridgeTask.watchBumpSince = nil
        return
    end
    local asn, bump, fin = "", "", false
    pcall(function() asn = tostring(body:getActionStateName()) end)
    pcall(function() bump = tostring(body:getBumpType()) end)
    pcall(function() fin = body:getVariableBoolean("BumpAnimFinished") == true end)
    if BridgeTask.watchSince == nil or (now - BridgeTask.watchSince) >= BridgeTask.WATCHDOG_WINDOW then
        BridgeTask.watchSince = now
        BridgeTask.watchFlips = 0
        BridgeTask.watchPrev = nil
    end
    local standing = (bump == "Stand" or bump == "" or bump == "nil") and not fin
    local flipState = standing and (asn == "bumped" or asn == "idle")
    if flipState and BridgeTask.watchPrev ~= nil and BridgeTask.watchPrev ~= asn then
        if (BridgeTask.watchPrev == "bumped" and asn == "idle")
            or (BridgeTask.watchPrev == "idle" and asn == "bumped") then
            BridgeTask.watchFlips = (BridgeTask.watchFlips or 0) + 1
        end
    end
    BridgeTask.watchPrev = flipState and asn or nil
    local held = asn == "bumped" and bump ~= "" and bump ~= "nil" and not fin
    if held then
        if BridgeTask.watchBumpSince == nil then BridgeTask.watchBumpSince = now end
    else
        BridgeTask.watchBumpSince = nil
    end
    if BridgeTask.watchBumpSince ~= nil and (now - BridgeTask.watchBumpSince) >= BridgeTask.WATCHDOG_HELD then
        BridgeTask.watchBumpSince = nil
        BridgeTask.watchCooldown = now + BridgeTask.WATCHDOG_COOLDOWN
        U.log("task watchdog: bump held " .. tostring(bump) .. " " .. BridgeTask.statusLine() .. " " .. BridgeTask.bodyLine())
        BridgeTask.cancel("bump held")
        return
    end
    if (BridgeTask.watchFlips or 0) >= BridgeTask.WATCHDOG_FLIPS then
        local flips = BridgeTask.watchFlips
        BridgeTask.watchFlips = 0
        BridgeTask.watchPrev = nil
        BridgeTask.watchSince = now
        BridgeTask.watchBumpSince = nil
        BridgeTask.watchCooldown = now + BridgeTask.WATCHDOG_COOLDOWN
        U.log("task watchdog: oscillation flips=" .. tostring(flips) .. " " .. BridgeTask.statusLine() .. " " .. BridgeTask.bodyLine())
        BridgeTask.cancel("oscillation")
    end
end

function BridgeTask.update(body)
    BridgeTask.lastUpdateTick = Bridge.tick
    if not BridgeTask.active then return false end
    if body == nil or Bridge.body ~= body or BridgeTask.body ~= body then
        BridgeTask.reset()
        return false
    end
    if BridgeTask.state ~= "running" then return false end

    local def = BridgeTask.kinds[BridgeTask.kind]
    if def == nil or def.update == nil then
        BridgeTask.cancel("error")
        return false
    end
    local holdThreat = def.holdThreat == true and BridgeTask.phase ~= nil and BridgeTask.phase ~= "walk"
    if not holdThreat then
        local fighting = BridgeFight ~= nil and (BridgeFight.target ~= nil or BridgeFight.state ~= "idle")
        if fighting then
            BridgeTask.cancel("danger")
            return false
        end
        if BridgeTask.danger == nil
                or (Bridge.tick - (BridgeTask.dangerAt or -99999)) >= 6 then
            BridgeTask.dangerAt = Bridge.tick
            BridgeTask.danger = BridgeTask.dangerNear(body, def.dangerRadius) == true
        end
        if BridgeTask.danger then
            BridgeTask.cancel("danger")
            return false
        end
    end

    if BridgeMove ~= nil and BridgeMove.closeBehind ~= nil then pcall(BridgeMove.closeBehind, body) end
    local ok, res = pcall(def.update, body)
    if not ok then
        BridgeTask.info = "error " .. tostring(res)
        U.warn("job error: " .. tostring(res))
        BridgeTask.cancel("error")
        return false
    end

    if BridgeProgress ~= nil and BridgeTask.progress ~= nil then
        local okP, p = pcall(BridgeTask.progress)
        if okP and p ~= nil then
            local force = (BridgeTask.kind == "waterPlants" and BridgeTask.waterFill ~= nil)
                or (BridgeTask.kind == "fillTroughs" and BridgeTask.troughWater ~= nil
                    and (BridgeTask.troughWater.waterFill ~= nil
                        or BridgeTask.troughWater.waterPhase == "pour"))
                or ((BridgeTask.kind == "animalCare"
                    or (BridgeTask.kind == "tendAnimals" and BridgeTask.tendPart == "hutch"))
                    and ((BridgeTask.hutchWater ~= nil and BridgeTask.hutchWater.waterFill ~= nil)
                        or BridgeTask.hutchPoseStart ~= nil
                        or BridgeTask.hutchDepositAt ~= nil)) or nil
            pcall(BridgeProgress.show, p, force)
        end
    end
    if BridgeTask.active then
        pcall(BridgeTask.diag)
        pcall(BridgeTask.watchdog, body, def)
        if not BridgeTask.active then return false end
    end
    return res
end


local function ownerNear(body, range)
    local d = nil
    pcall(function()
        local red = BridgeData.owner()
        if red ~= nil and body ~= nil then
            local dx, dy = red:getX() - body:getX(), red:getY() - body:getY()
            d = math.sqrt(dx * dx + dy * dy)
        end
    end)
    return d ~= nil and d <= (range or 20)
end


local function sitDown(body)
    pcall(function()
        if tostring(body:getBumpType()) ~= "Sit" then body:setBumpType("Sit") end
    end)
end
local function standUp(body)
    pcall(function()
        if tostring(body:getBumpType()) == "Sit" then body:setBumpType("") end
    end)
end


function BridgeTask.chopBeginRest(body)
    if BridgeFight == nil or (BridgeFight.fatigue or 0) < U.workValue("restFatigue", BridgeTask.CHOP_REST_AT) then return false end
    BridgeTask.chopRest = true
    BridgeTask.chopRestSitAt = Bridge.time + BridgeTask.CHOP_REST_SIT_DELAY
    BridgeTask.swingStart = nil
    BridgeTask.clearChop(body)
    pcall(function() BridgeMove.stopPath(body) end)
    BridgeTask.info = "winded"
    if ownerNear(body, BridgeTask.CHOP_REST_SAY_RANGE) then
        pcall(function()
            if BridgeMoments ~= nil then
                BridgeMoments.say("EvWinded", BridgeTask.CHOP_REST_SAY_COOLDOWN, true, "ChopRest")
            end
        end)
    end
    return true
end


local function brushItem(body)
    if body == nil then return nil end
    local found = nil
    pcall(function()
        local inv = body:getInventory()
        if inv == nil then return end
        for full in pairs(BridgeTask.BRUSH_ITEMS) do
            local it = inv:getFirstTypeRecurse(full)
            if it ~= nil then found = it break end
        end
    end)
    return found
end
BridgeTask.brushItem = brushItem

local function brushSinkOk(sink)
    if sink == nil then return false end
    if BridgeWash ~= nil and BridgeWash.isFeedingTrough ~= nil then
        local trough = false
        pcall(function() trough = BridgeWash.isFeedingTrough(sink) == true end)
        if trough then return false end
    end
    local units = 0
    if BridgeWash ~= nil and BridgeWash.waterUnits ~= nil then
        pcall(function() units = BridgeWash.waterUnits(sink) or 0 end)
    end
    return units > 0
end
BridgeTask.brushSinkOk = brushSinkOk

local function worldHours()
    local h = nil
    pcall(function() h = getGameTime():getWorldAgeHours() end)
    return h
end

BridgeTask.BRUSH_COOLDOWN_HOURS = 12

function BridgeTask.brushCooldownLeft(rec)
    rec = rec or (Bridge ~= nil and Bridge.store) or nil
    if rec == nil then return 0 end
    local untilH = tonumber(rec.brushUntil)
    local now = worldHours()
    if untilH == nil or now == nil then return 0 end
    local left = untilH - now
    if left < 0 then left = 0 end
    return left
end

function BridgeTask.setBrushCooldown(rec, hours)
    rec = rec or (Bridge ~= nil and Bridge.store) or nil
    local now = worldHours()
    if now == nil then return end
    local h = tonumber(hours) or BridgeTask.BRUSH_COOLDOWN_HOURS
    local untilH = now + h
    if rec ~= nil then rec.brushUntil = untilH end
    if Bridge ~= nil and Bridge.mp and BridgeData ~= nil and BridgeData.owner ~= nil then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { brushUntil = untilH }) end)
    end
end

function BridgeTask.brushReady(rec)
    return BridgeTask.brushCooldownLeft(rec) <= 0
end

BridgeTask.SMOKE_COOLDOWN_HOURS = 3

function BridgeTask.smokeCooldownLeft(rec)
    rec = rec or (Bridge ~= nil and Bridge.store) or nil
    if rec == nil then return 0 end
    local untilH = tonumber(rec.smokeUntil)
    local now = worldHours()
    if untilH == nil or now == nil then return 0 end
    local left = untilH - now
    if left < 0 then left = 0 end
    return left
end

function BridgeTask.setSmokeCooldown(rec, hours)
    rec = rec or (Bridge ~= nil and Bridge.store) or nil
    local now = worldHours()
    if now == nil then return end
    local h = tonumber(hours) or BridgeTask.SMOKE_COOLDOWN_HOURS
    local untilH = now + h
    if rec ~= nil then rec.smokeUntil = untilH end
    if Bridge ~= nil and Bridge.mp and BridgeData ~= nil and BridgeData.owner ~= nil then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { smokeUntil = untilH }) end)
    end
end

function BridgeTask.smokeReady(rec)
    return BridgeTask.smokeCooldownLeft(rec) <= 0
end

function BridgeTask.eatCooldownHours()
    local h = 3
    pcall(function() h = BridgeData.sandboxNumber("EatCooldown", 3, 0, 24) end)
    return h
end

function BridgeTask.eatCooldownLeft(rec)
    rec = rec or (Bridge ~= nil and Bridge.store) or nil
    if rec == nil then return 0 end
    local untilH = tonumber(rec.eatUntil)
    local now = worldHours()
    if untilH == nil or now == nil then return 0 end
    local left = untilH - now
    if left < 0 then left = 0 end
    return left
end

function BridgeTask.setEatCooldown(rec, hours)
    rec = rec or (Bridge ~= nil and Bridge.store) or nil
    local now = worldHours()
    if now == nil then return end
    local h = tonumber(hours) or BridgeTask.eatCooldownHours()
    local untilH = now + h
    if rec ~= nil then rec.eatUntil = untilH end
    if Bridge ~= nil and Bridge.mp and BridgeData ~= nil and BridgeData.owner ~= nil then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { eatUntil = untilH }) end)
    end
end

function BridgeTask.eatReady(rec)
    return BridgeTask.eatCooldownLeft(rec) <= 0
end

function BridgeTask.clearEatCooldown()
    local rec = (Bridge ~= nil and Bridge.store) or nil
    if rec ~= nil then rec.eatUntil = nil end
    if Bridge ~= nil and Bridge.mp and BridgeData ~= nil and BridgeData.owner ~= nil then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { eatUntil = 0 }) end)
    end
    return "eatreset: eat cooldown cleared"
end

function BridgeTask.eatRefusal(item)
    if item == nil then return "EatNoFood" end
    local food = false
    pcall(function() food = item:IsFood() == true end)
    if not food then return "EatNoFood" end
    local rotten = false
    pcall(function() rotten = BridgeSocial ~= nil and BridgeSocial.itemRotten(item) == true end)
    if rotten then return "EatRotten" end
    local burnt = false
    pcall(function() burnt = item:isBurnt() == true end)
    if burnt then return "EatBurnt" end
    local frozen = false
    pcall(function() frozen = item:isFrozen() == true end)
    if frozen then return "EatFrozen" end
    local raw = false
    pcall(function() raw = BridgeSocial ~= nil and BridgeSocial.isRawMeat(item) == true end)
    if raw then return "EatRaw" end
    return nil
end

local function smokeTypeOf(item)
    local t = nil
    pcall(function() t = item:getType() end)
    return t
end

function BridgeTask.smokePick(body)
    if body == nil then return nil end
    local items = nil
    if BridgeInventoryScan ~= nil and type(BridgeInventoryScan.items) == "function" then
        pcall(function() items = BridgeInventoryScan.items(body) end)
    end
    if type(items) ~= "table" then return nil end
    local pack = nil
    local carton = nil
    for i = 1, #items do
        local it = items[i]
        if it ~= nil then
            local t = smokeTypeOf(it)
            if t == "CigaretteSingle" or t == "CigaretteRolled" then
                return { item = it }
            elseif t == "CigarettePack" and pack == nil then
                local uses = 0
                pcall(function() uses = it:getCurrentUses() end)
                if (tonumber(uses) or 0) > 0 then pack = it end
            elseif t == "CigaretteCarton" and carton == nil then
                carton = it
            end
        end
    end
    if pack ~= nil then return { pack = pack } end
    if carton ~= nil then return { carton = carton } end
    return nil
end

function BridgeTask.smokeOwned(body, item)
    if body == nil or item == nil then return false end
    local owned = false
    pcall(function()
        local c = item:getContainer()
        owned = c ~= nil and (c == body:getInventory() or c:getOutermostContainer() == body:getInventory())
    end)
    return owned
end

function BridgeTask.smokePickFrom(body, want)
    if body == nil or want == nil then return nil end
    local t = smokeTypeOf(want)
    if t == "CigaretteSingle" or t == "CigaretteRolled" then
        if BridgeTask.smokeOwned(body, want) then return { item = want } end
    elseif t == "CigarettePack" then
        local uses = 0
        pcall(function() uses = want:getCurrentUses() end)
        if (tonumber(uses) or 0) > 0 then return { pack = want } end
    elseif t == "CigaretteCarton" then
        if BridgeTask.smokeOwned(body, want) then return { carton = want } end
    end
    return nil
end

function BridgeTask.smokeUnpackCarton(body, carton)
    if body == nil or carton == nil then return nil end
    local pack = nil
    pcall(function() pack = instanceItem("Base.CigarettePack") end)
    if pack == nil then return nil end
    local added = false
    if BridgeGunRules ~= nil and type(BridgeGunRules.addToBody) == "function" then
        pcall(function() added = BridgeGunRules.addToBody(body, pack) == true end)
    end
    if not added then return nil end
    pcall(function() BridgeGunRules.removeItem(carton) end)
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
    return pack
end

function BridgeTask.smokeFireSource(body, item)
    if body == nil then return nil, nil end
    local probe = item
    if probe == nil then
        pcall(function() probe = instanceItem("Base.CigaretteSingle") end)
    end
    if probe == nil then return nil, nil end
    local types = nil
    pcall(function() types = probe:getRequireInHandOrInventory() end)
    if types == nil then return nil, nil end
    local inv = nil
    pcall(function() inv = body:getInventory() end)
    if inv == nil then return nil, nil end
    local found = nil
    for i = 1, types:size() do
        local fullType = nil
        pcall(function() fullType = moduleDotType(probe:getModule(), types:get(i - 1)) end)
        if fullType ~= nil then
            pcall(function()
                found = inv:getFirstTypeEvalRecurse(fullType, function(it) return it:getCurrentUsesFloat() > 0 end)
            end)
            if found ~= nil then break end
        end
    end
    if found == nil then return nil, nil end
    local sound = nil
    local fullType = nil
    pcall(function() fullType = found:getFullType() end)
    if fullType == "Base.Lighter" or fullType == "Base.LighterDisposable"
            or fullType == "Base.LighterBBQ" or fullType == "Base.Lighter_Battery" then
        sound = "UseLighter"
    elseif fullType == "Base.Matches" or fullType == "Base.Matchbox" then
        sound = "UseMatch"
    else
        pcall(function() sound = found:getSoundByID("Activate") end)
        if type(sound) ~= "string" or sound == "" then
            sound = nil
            local tag = false
            pcall(function() tag = found:hasTag(ItemTag.LIGHTER) == true end)
            if tag then sound = "UseLighter" end
            if sound == nil then
                pcall(function() tag = found:hasTag(ItemTag.START_FIRE) == true end)
                if tag then sound = "UseMatch" end
            end
        end
    end
    return found, sound
end

function BridgeTask.smokeExtract(body, pack)
    if body == nil or pack == nil then return nil end
    local uses = 0
    pcall(function() uses = pack:getCurrentUses() end)
    uses = tonumber(uses) or 0
    if uses <= 0 then return nil end
    local single = nil
    pcall(function() single = instanceItem("Base.CigaretteSingle") end)
    if single == nil then return nil end
    local added = false
    if BridgeGunRules ~= nil and type(BridgeGunRules.addToBody) == "function" then
        pcall(function() added = BridgeGunRules.addToBody(body, single) == true end)
    end
    if not added then return nil end
    pcall(function() pack:setCurrentUses(uses - 1) end)
    if Bridge ~= nil and Bridge.mp then
        pcall(function() sendItemStats(pack) end)
    end
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
    return single
end

function BridgeTask.smokeHoldProp(body, single)
    if body == nil then return end
    local glow = BridgeSmokeCompat ~= nil and type(BridgeSmokeCompat.ready) == "function" and BridgeSmokeCompat.ready()
    local rolled = false
    pcall(function() rolled = single:getType() == "CigaretteRolled" end)
    local typeName = "Bridge.CigaretteProp"
    if glow then
        typeName = rolled and "Bridge.CigaretteRolledPropGlow" or "Bridge.CigarettePropGlow"
    else
        typeName = rolled and "Bridge.CigaretteRolledProp" or "Bridge.CigaretteProp"
    end
    local prop = nil
    pcall(function() prop = instanceItem(typeName) end)
    if prop == nil then
        pcall(function() prop = instanceItem("Bridge.CigaretteProp") end)
    end
    if prop == nil then return end
    pcall(function()
        if BridgeWeapon ~= nil and type(BridgeWeapon.putAway) == "function" then BridgeWeapon.putAway(body) end
    end)
    pcall(function()
        body:setPrimaryHandItem(nil)
        body:setSecondaryHandItem(prop)
        body:resetModelNextFrame()
    end)
    pcall(function()
        if BridgeInventory ~= nil and type(BridgeInventory.redress) == "function" then BridgeInventory.redress(body) end
    end)
end


local function applyEat(body, item, pct)
    if body == nil or item == nil then return false end
    local replace = nil
    pcall(function() replace = item:getReplaceOnUse() end)
    local removed = false
    pcall(function()
        local cont = item:getContainer()
        if cont ~= nil then
            cont:Remove(item)
            removed = true
        end
    end)
    if not removed then
        pcall(BridgeCare.consume, item, Bridge.mp == true)
    end
    if type(replace) == "string" and replace ~= "" then
        local fullType = nil
        pcall(function() fullType = moduleDotType(item:getModule(), replace) end)
        local empty = nil
        if fullType ~= nil then pcall(function() empty = instanceItem(fullType) end) end
        if empty ~= nil and BridgeGunRules ~= nil and type(BridgeGunRules.addToBody) == "function" then
            pcall(BridgeGunRules.addToBody, body, empty)
        end
    end
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
    return true
end
BridgeTask.applyEat = applyEat


local function fillSoundStop(body, st)
    st = st or BridgeTask
    local emitter = st.fillSoundEmitter
    local snd = st.fillSoundHandle
    st.fillSoundEmitter, st.fillSoundHandle = nil, nil
    if snd == nil then return end
    if emitter ~= nil then
        pcall(function() emitter:stopSound(snd) end)
        return
    end
    if body ~= nil then
        local playing = false
        pcall(function() playing = body:getEmitter():isPlaying(snd) == true end)
        if playing then pcall(function() body:stopOrTriggerSound(snd) end) end
    end
end


local function waterStopSound(body, T)
    T = T or BridgeTask
    local id, emitter = T.waterSoundId, T.waterEmitter
    T.waterSoundId, T.waterEmitter = nil, nil
    if id == nil or emitter == nil or id == 0 then return end
    pcall(function() emitter:stopOrTriggerSound(id) end)
end

local function waterSourceKey(src)
    if src == nil then return "?" end
    local x, y, z = "", "", ""
    pcall(function()
        local sq = src:getSquare()
        if sq ~= nil then x, y, z = sq:getX(), sq:getY(), sq:getZ() end
    end)
    return tostring(x) .. "," .. tostring(y) .. "," .. tostring(z) .. "," .. tostring(src.bridgeTap)
end

local function waterSourceList(body, T)
    local centre = nil
    if T.current ~= nil then centre = { x = T.current.x + 0.5, y = T.current.y + 0.5, z = T.current.z } end
    local list = {}
    if BridgeWash == nil or type(BridgeWash.waterList) ~= "function" then return list end
    local h = BridgeHome ~= nil and BridgeHome.get() or nil
    local floors = nil
    if h ~= nil and type(BridgeHome.includedFloors) == "function" then
        pcall(function() floors = BridgeHome.includedFloors(h, BridgeHome.allFloorsOn()) end)
    end
    local bz = math.floor(body:getZ() or 0)
    if type(floors) ~= "table" or #floors == 0 then floors = { bz } end
    local ordered = {}
    for i = 1, #floors do
        if floors[i] == bz then ordered[#ordered + 1] = floors[i] end
    end
    for i = 1, #floors do
        if floors[i] ~= bz then ordered[#ordered + 1] = floors[i] end
    end
    for i = 1, #ordered do
        local fz = ordered[i]
        local rect = nil
        if h ~= nil then
            rect = { x1 = h.x, y1 = h.y, x2 = h.x + h.w - 1, y2 = h.y + h.h - 1, z = fz }
        end
        local got = {}
        if rect ~= nil then
            pcall(function() got = BridgeWash.waterList(body, centre, 12, rect) end)
        else
            pcall(function() got = BridgeWash.waterList(body, centre, 12, nil) end)
        end
        if #got > 0 then list = got break end
    end
    return list
end

local function waterNextSource(body, T)
    if T.waterSources == nil then
        T.waterSources = waterSourceList(body, T)
        T.waterSourceI = 1
        T.waterTried = T.waterTried or {}
    end
    while T.waterSources ~= nil and (T.waterSourceI or 1) <= #T.waterSources do
        local entry = T.waterSources[T.waterSourceI]
        T.waterSourceI = T.waterSourceI + 1
        local src = entry ~= nil and entry.o or nil
        local trough = false
        if src ~= nil and BridgeWash ~= nil and type(BridgeWash.isFeedingTrough) == "function" then
            trough = BridgeWash.isFeedingTrough(src) == true
        end
        if src ~= nil and not trough and not T.waterTried[waterSourceKey(src)] then return src end
    end
    return nil
end

local function waterHands(body, item)
    local T = BridgeTask
    if T.waterHandsSet ~= true then
        T.waterHandsSet = true
        pcall(function() T.waterSavedPrimary = body:getPrimaryHandItem() end)
        pcall(function() T.waterSavedSecondary = body:getSecondaryHandItem() end)
    end
    holdFillItem(body, item)
end

local function waterApplied(T)
    local uses = T.waterUses or 1
    BridgeGardening.useContainerWater(T.waterContainer, uses)
    if uses < (T.waterNeed or uses) and T.current ~= nil then
        table.insert(T.queue, 1, T.current)
    end
    T.waterUses = nil
    T.waterNeed = nil
    T.waterPhase = nil
    T.phase = nil
    T.waterApproachFor = nil
    T.waterRetryTarget = nil
    T.markDone()
end

local function waterPourStep(body, T, apply)
    local target = T.current
    if target == nil then
        T.waterPhase = nil
        T.phase = nil
        return true
    end
    local animAge = (Bridge.time - (T.waterAnimStart or T.waterPourStart or Bridge.time)) * T.ffMult()
    if animAge >= (T.SCRUB_GUARD or 30) then
        local playing = false
        pcall(function()
            playing = body:getActionStateName() == "bumped" and tostring(body:getBumpType()) == "pourFluid"
        end)
        if not playing and (T.waterRestarts or 0) < 6 then
            T.waterRestarts = (T.waterRestarts or 0) + 1
            pcall(function()
                BridgeGardening.clearAnim(body)
                body:setVariable("BumpAnimFinished", false)
                body:setVariable("PourType",
                    T.waterContainer ~= nil and (T.waterContainer:getPourType() or "Bottle") or "Bottle")
                body:setBumpType("pourFluid")
            end)
            T.waterAnimStart = Bridge.time
            T.info = "water anim restarted"
            return true
        end
    end
    local age = (Bridge.time - (T.waterPourStart or Bridge.time)) * T.ffMult()
    if age < (T.waterPourSpan or 20) then return true end

    waterStopSound(body, T)
    BridgeGardening.clearAnim(body)
    local uses = T.waterUses or 1
    T.waterRestarts = nil
    if apply ~= nil then return apply(body, T) end
    if Bridge ~= nil and Bridge.mp == true then
        BridgeGardening.requestWater(target, uses)
        T.waterPending = { x = target.x, y = target.y, z = target.z, uses = uses, need = T.waterNeed }
        T.waterPendingAt = Bridge.time
        T.waterPhase = nil
        T.phase = "wait"
        T.info = "water waiting"
        return true
    end
    local ok, why = BridgeGardening.waterAt(target, uses, false)
    if ok then
        waterApplied(T)
        return "done"
    end
    U.log("water local failed: " .. tostring(why))
    pcall(function() Bridge.speak("CantReachWater") end)
    T.waterUses = nil
    T.waterNeed = nil
    T.waterPhase = nil
    T.phase = nil
    T.current = nil
    T.waterApproachFor = nil
    T.waterRetryTarget = nil
    return "skip"
end

local function waterRefill(body, T, need, opts)
    opts = opts or {}
    if T.waterPhase ~= "refill" then
        T.waterPhase = "refill"
        T.waterFill = nil
        T.waterSources = nil
        T.waterSourceI = nil
        T.waterTried = {}
        if opts.say ~= nil then
            pcall(opts.say)
        else
            pcall(function() BridgeGardening.waterSay("EvWaterRefill", "WaterRefill") end)
        end
        T.info = "water refill"
    end
    if T.waterFill == nil then
        local src = waterNextSource(body, T)
        if src == nil then
            T.waterPhase = nil
            T.waterSources = nil
            T.waterTried = nil
            if BridgeGardening.containerUses(T.waterContainer) > 0 then
                T.waterForcePour = true
                return true
            end
            if opts.noSource ~= nil then return opts.noSource(T) end
            pcall(function() Bridge.speak("NoWater") end)
            return T.finish()
        end
        T.waterSource = src
        local ssq = nil
        pcall(function() ssq = src:getSquare() end)
        U.log(string.format("water source at %s,%s proxied=%s",
            tostring(ssq ~= nil and ssq:getX()), tostring(ssq ~= nil and ssq:getY()),
            tostring(type(src) == "table")))
        T.waterFillWant = nil
        T.waterFill = {
            fillSink = src,
            fillItems = { T.waterContainer },
            fillPhase = nil,
            fillSince = 0,
            fillIndex = nil,
            fillTicks = nil,
            fillAmount = nil,
            fillTainted = false,
        }
    end
    local res = BridgeTask.fillRun(body, T.waterFill, { single = true, quiet = true })
    if res == "filled" then
        T.waterFill = nil
        T.waterSource = nil
        if BridgeGardening.containerUses(T.waterContainer) >= (need or 1) then
            T.waterPhase = nil
            T.waterSources = nil
            T.waterTried = nil
        end
        return true
    end
    if res == "empty" then
        T.waterFill = nil
        T.waterSource = nil
        T.waterContainer = nil
        T.waterPhase = nil
        return true
    end
    if res == "dry" or res == "unreachable" then
        T.waterTried[waterSourceKey(T.waterSource)] = true
        T.waterFill = nil
        T.waterSource = nil
        return true
    end
    return true
end

local function waterPourStart(body, T, target, soundKey)
    if body == nil or T == nil or target == nil then return end
    T.waterPhase = "pour"
    T.phase = "pour"
    waterHands(body, T.waterContainer)
    pcall(function() body:faceLocationF(target.x + 0.5, target.y + 0.5) end)
    pcall(function()
        body:setVariable("BumpAnimFinished", false)
        local pour = "Bottle"
        if T.waterContainer ~= nil then
            pcall(function() pour = T.waterContainer:getPourType() or "Bottle" end)
        end
        body:setVariable("PourType", pour)
        body:setBumpType("pourFluid")
    end)
    local id = nil
    pcall(function()
        if BridgeSound ~= nil and type(BridgeSound.event) == "function" then
            id = BridgeSound.event(body, soundKey or "WaterCrops")
        end
    end)
    T.waterSoundId = id
    local emitter = nil
    pcall(function() emitter = body:getEmitter() end)
    T.waterEmitter = emitter
    T.waterPourStart = Bridge.time
    T.waterAnimStart = Bridge.time
    T.waterPourSpan = 20 + 6 * (T.waterUses or 1)
    T.waterRestarts = nil
    T.info = "watering"
    U.log(string.format("water start %d,%d uses=%d", target.x, target.y, T.waterUses or 1))
end

function BridgeTask.waterPendingWait()
    local T = BridgeTask
    if T.waterPending == nil then return false end
    if (Bridge.time - (T.waterPendingAt or Bridge.time)) > (BridgeGardening.PENDING_TIMEOUT or (20 * K.SECOND)) then
        T.waterPending = nil
        T.waterPendingAt = nil
        T.waterPhase = nil
        T.waterUses = nil
        T.waterNeed = nil
        T.current = nil
        T.phase = nil
        pcall(function() Bridge.speak("CantReachWater") end)
    end
    return true
end

function BridgeTask.waterPlantStep(body, target)
    local T = BridgeTask
    if T == nil or body == nil or target == nil then return "skip" end
    if BridgeGardening == nil then return "skip" end

    local plant = BridgeGardening.plantAt(BridgeGardening.squareAt(target), false)
    if not BridgeGardening.needsWater(plant) then
        if T.waterFill ~= nil then
            fillSoundStop(body, T.waterFill)
            T.waterFill = nil
            T.waterSource = nil
        end
        T.waterPhase = nil
        T.phase = nil
        return "skip"
    end
    local need = BridgeGardening.waterUsesFor(plant)
    if need <= 0 then
        T.waterPhase = nil
        T.phase = nil
        return "skip"
    end

    if T.waterPhase == "refill" then
        local res = waterRefill(body, T, need, nil)
        if type(res) == "string" then return "cancelled" end
        return "busy"
    end
    if T.waterPhase == "pour" then return waterPourStep(body, T, nil) end

    if T.waterContainer == nil or not BridgeGardening.isWaterContainer(T.waterContainer) then
        T.waterContainer = BridgeGardening.findWaterContainer(body)
    end
    if T.waterContainer == nil then
        T.waterPhase = nil
        T.phase = nil
        return "skip"
    end

    local have = BridgeGardening.containerUses(T.waterContainer)
    if have < need and T.waterForcePour ~= true then
        local res = waterRefill(body, T, need, nil)
        if type(res) == "string" then return "cancelled" end
        return "busy"
    end
    T.waterForcePour = nil

    if T.waterApproachFor ~= target then
        T.waterApproachFor = target
        BridgeTask.resetWalkDest()
    end
    local walk, why = T.walkTo(body, target, BridgeGardening.SOW_RANGE, true)
    if walk == "unreachable" then
        if T.waterRetryTarget ~= target then
            T.waterRetryTarget = target
            T.waterApproachFor = nil
            BridgeTask.resetWalkDest()
            T.info = "water retry"
            return "busy"
        end
        T.waterRetryTarget = nil
        T.waterPhase = nil
        T.phase = nil
        return "unreachable", why
    end
    if walk ~= "arrived" then return "busy" end
    T.waterRetryTarget = nil
    pcall(function() BridgeMove.stopPath(body) end)
    T.forceIdle(body)
    if T.waterGoSaid ~= true then
        T.waterGoSaid = true
        pcall(function() BridgeGardening.waterSay("EvWaterGo", "WaterGo") end)
    end
    T.waterUses = math.min(have, need)
    T.waterNeed = need
    waterPourStart(body, T, target, "WaterCrops")
    return "busy"
end

function BridgeTask.waterUpdate(body)
    local T = BridgeTask
    if T == nil or body == nil then return false end
    if T.WATER_PLANTS_ENABLED ~= 1 then return T.finish() end
    if BridgeGardening == nil then return T.finish() end

    if BridgeTask.waterPendingWait() then return true end

    if T.waterContainer == nil or not BridgeGardening.isWaterContainer(T.waterContainer) then
        T.waterContainer = BridgeGardening.findWaterContainer(body)
    end
    if T.waterContainer == nil then
        pcall(function() Bridge.speak("JobNoBucket") end)
        return T.finish()
    end

    if T.current == nil then
        local i = 1
        while i <= #T.queue do
            local t = T.queue[i]
            local p = BridgeGardening.plantAt(BridgeGardening.squareAt(t), false)
            if BridgeGardening.needsWater(p) then i = i + 1
            else table.remove(T.queue, i) end
        end
        if #T.queue == 0 then
            pcall(function() BridgeGardening.waterSay("EvWateringDone", "WateringDone") end)
            return T.finish()
        end
        T.current = BridgeGardening.nextTarget(body)
        T.phase = "walk"
        T.info = "water target"
        T.waterGoSaid = nil
        T.waterApproachFor = nil
        T.waterRetryTarget = nil
        BridgeTask.bestD = nil
        BridgeTask.progressAt = Bridge.time
        BridgeTask.since = Bridge.time
        BridgeTask.pathFails = 0
    end

    local target = T.current
    if target == nil then
        pcall(function() BridgeGardening.waterSay("EvWateringDone", "WateringDone") end)
        return T.finish()
    end

    local res, why = BridgeTask.waterPlantStep(body, target)
    if res == "done" then
        T.current = nil
        T.phase = nil
        T.waterApproachFor = nil
        T.waterRetryTarget = nil
        return true
    end
    if res == "busy" then return true end
    if res == "unreachable" then
        T.current = nil
        T.phase = nil
        return T.dropTarget(why)
    end
    if res == "skip" then
        T.current = nil
        T.phase = nil
        T.waterPhase = nil
        return true
    end
    return res
end

function BridgeTask.waterLeave(body)
    local T = BridgeTask
    waterStopSound(body)
    if T.waterFill ~= nil then fillSoundStop(body, T.waterFill) end
    BridgeGardening.clearAnim(body)
    T.waterContainer = nil
    T.waterPhase = nil
    T.waterPending = nil
    T.waterPendingAt = nil
    T.waterSource = nil
    T.waterFill = nil
    T.waterSources = nil
    T.waterSourceI = nil
    T.waterTried = nil
    T.waterUses = nil
    T.waterNeed = nil
    T.waterFillWant = nil
    T.waterPourStart = nil
    T.waterPourSpan = nil
    T.waterAnimStart = nil
    T.waterRestarts = nil
    T.waterHandsSet = nil
    T.waterSavedPrimary = nil
    T.waterSavedSecondary = nil
    T.waterGoSaid = nil
    T.waterForcePour = nil
    T.waterApproachFor = nil
    T.waterRetryTarget = nil
    if body ~= nil then
        pcall(function()
            body:setVariable("PourType", "")
            body:setVariable("PerformingAction", "")
        end)
    end
end


function BridgeTask.staleEnd(body)
    if body == nil or body ~= Bridge.body then return false end
    if not BridgeTask.active or BridgeTask.kind ~= "chopTree" then return false end
    if BridgeTask.swingStart == nil then return false end
    if (Bridge.time - BridgeTask.swingStart) > BridgeTask.ATTACK_AT then return false end
    local fin, st, bump = false, "?", ""
    pcall(function() fin = body:getVariableBoolean("BumpAnimFinished") == true end)
    if not fin then return false end
    pcall(function()
        st = tostring(body:getActionStateName())
        bump = tostring(body:getBumpType())
    end)
    if st ~= "bumped" or (bump ~= BridgeTask.CHOP_ANIM and bump ~= BridgeTask.CHOP_ANIM_B) then return false end
    return pcall(function() body:setVariable("BumpAnimFinished", false) end)
end
Events.OnTickEvenPaused.Add(function() pcall(BridgeTask.staleEnd, Bridge ~= nil and Bridge.body or nil) end)

BridgeTask.lastSpeed = nil
Events.OnTickEvenPaused.Add(function()
    local speed = nil
    pcall(function() speed = UIManager.getSpeedControls():getCurrentGameSpeed() end)
    if speed == nil then return end
    local was = BridgeTask.lastSpeed
    BridgeTask.lastSpeed = speed
    if was ~= 0 or speed <= 0 then return end
    if not BridgeTask.active then return end
    local body = Bridge.body
    if body == nil then return end
    if BridgeTask.kind == "exercise" then
        BridgeTask.exerciseRepMark = Bridge.time
        return
    end
    if BridgeTask.kind == "bath" then return end
    if BridgeMove ~= nil then
        if BridgeMove.cross ~= nil or BridgeMove.pendingClimb ~= nil
                or (BridgeMove.climbUntil or 0) > Bridge.time then
            return
        end
        local asn = ""
        pcall(function() asn = tostring(body:getActionStateName()) end)
        if asn == "climbwindow" or asn == "climbfence" then return end
    end
    if BridgeTask.kind == "sit" or BridgeTask.kind == "lay" then
        local posed = false
        if BridgeMove ~= nil and BridgeMove.isOnChair ~= nil and BridgeMove.isOnChair(body) then posed = true end
        if BridgeTask.isLying ~= nil and BridgeTask.isLying(body) then posed = true end
        if posed then return end
    end
    if BridgeTask.swingStart ~= nil then return end
    pcall(function() BridgeMove.stopPath(body) end)
    pcall(function() BridgeTask.clearChop(body) end)


    pcall(function() body:changeState(ZombieIdleState.instance()) end)
    BridgeRoute.state.spot = nil
    BridgeTask.swingStart = nil
    BridgeTask.attackAt = nil
    BridgeTask.animHold = 2
    BridgeTask.still = 0
    BridgeTask.checkX = nil
    BridgeTask.info = "unpaused"
    U.log("unpaused, task re-pathing")
end)


BridgeTask.reachSpot = U.reachSpot
BridgeTask.freeAdjacent = U.freeAdjacent
BridgeTask.spotDump = U.spotDump
BridgeTask.buildingIdAt = U.buildingIdAt
BridgeTask.routeGoal = U.routeGoal
BridgeTask.routeObstacle = U.routeObstacle
BridgeTask.routeAway = U.routeAway
BridgeTask.routeAbort = U.routeAbort
BridgeTask.doorDebugDist = U.doorDebugDist
BridgeTask.playerOnSquare = playerOnSquare


BridgeTask.S = S
BridgeTask.ashCleanAnim = ashCleanAnim
BridgeTask.cleanSound = cleanSound
BridgeTask.ensureInMain = ensureInMain
BridgeTask.fillSoundStop = fillSoundStop
BridgeTask.holdFillItem = holdFillItem
BridgeTask.implementVariant = implementVariant
BridgeTask.isBadSpot = isBadSpot
BridgeTask.isBroom = isBroom
BridgeTask.ownerNear = ownerNear
BridgeTask.plantKind = plantKind
BridgeTask.restoreForcedWalk = restoreForcedWalk
BridgeTask.sitDown = sitDown
BridgeTask.stainIsWall = stainIsWall
BridgeTask.standUp = standUp
BridgeTask.waterPourStep = waterPourStep
BridgeTask.waterRefill = waterRefill
BridgeTask.waterStopSound = waterStopSound
BridgeTask.waterPourStartFn = waterPourStart

if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeTask] loaded") end