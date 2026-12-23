BridgeGunfight = BridgeGunfight or {}
BridgeGunfight._ = BridgeGunfight._ or {}
local GF = BridgeGunfight

local GUN = {}
local RELOAD = {}
local PEEK = {}
local MELEE = {}
local FIRE = {}

function GF._.hasMagProfile(gun)
    if gun == nil then return false end
    if gun.magazineType ~= nil or gun.hasClipProfile == true then return true end
    pcall(function() BridgeGunRules.refreshMagazineProfile(gun) end)
    return gun.magazineType ~= nil or gun.hasClipProfile == true
end

BridgeGunfight.assignedId = nil
BridgeGunfight.gunItem = nil
BridgeGunfight.gun = nil
BridgeGunfight.body = nil
BridgeGunfight.target = nil
BridgeGunfight.state = "idle"
BridgeGunfight.info = "none"
BridgeGunfight.drawn = false
BridgeGunfight.attached = nil
BridgeGunfight.aimUntil = nil
BridgeGunfight.nextShotAt = nil
BridgeGunfight.stowAt = nil
BridgeGunfight.lastTargetAt = nil
BridgeGunfight.lastShotAt = nil
BridgeGunfight.lastPick = 0
BridgeGunfight.fireUntil = nil
BridgeGunfight.lastBump = nil
BridgeGunfight.pendingShot = nil
BridgeGunfight.shots = 0
BridgeGunfight.hits = 0
BridgeGunfight.blockAt = nil
BridgeGunfight.blockSince = nil
BridgeGunfight.blockSinceTarget = nil
BridgeGunfight.blockRetargetAt = nil
BridgeGunfight.blockRetargetTo = nil
BridgeGunfight.holdReleasedFor = nil
BridgeGunfight.yieldFor = nil
BridgeGunfight.moving = false
BridgeGunfight.standoffMoving = false
BridgeGunfight.followHold = false
BridgeGunfight.retreatHoldUntil = nil
BridgeGunfight.gunShoveTarget = nil
BridgeGunfight.gunShoveRetargetAt = nil
BridgeGunfight.shovePreferred = nil
BridgeGunfight.ooaAt = nil
BridgeGunfight.ooaValue = nil
BridgeGunfight.climbHoldUntil = nil
BridgeGunfight.climbOwner = false
BridgeGunfight.fenceApproachUntil = nil
BridgeGunfight.fenceApproachTarget = nil
BridgeGunfight.fenceApproachCooldown = nil
BridgeGunfight.standoffGoalX = nil
BridgeGunfight.standoffGoalY = nil
BridgeGunfight.standoffGoalZ = nil
BridgeGunfight.standoffAt = 0
BridgeGunfight.standoffStuckAt = 0
BridgeGunfight.standoffStartX = nil
BridgeGunfight.standoffStartY = nil
BridgeGunfight.standoffSide = 1
BridgeGunfight.standoffFlips = 0
BridgeGunfight.standoffHoldAt = 0
BridgeGunfight.standoffNav = nil
BridgeGunfight.standoffDetourUntil = nil
BridgeGunfight.standoffDetourX = nil
BridgeGunfight.standoffDetourY = nil
BridgeGunfight.standoffDetourZ = nil
BridgeGunfight.standoffDetourFails = 0
BridgeGunfight.scan = nil
BridgeGunfight.gunShoveAt = nil
BridgeGunfight.reloadFlee = false
BridgeGunfight.reloadFleeMoving = false
BridgeGunfight.reloadFleeGoalX = nil
BridgeGunfight.reloadFleeGoalY = nil
BridgeGunfight.reloadFleeGoalZ = nil
BridgeGunfight.reloadFleeAt = 0
BridgeGunfight.reloadFleeStuckAt = 0
BridgeGunfight.reloadFleeStartX = nil
BridgeGunfight.reloadFleeStartY = nil
BridgeGunfight.reloadFleeFails = 0
BridgeGunfight.reloadFleeGoalAt = nil
BridgeGunfight.reloadFleeGoalSource = nil
BridgeGunfight.reloadFleeGoalPlayerX = nil
BridgeGunfight.reloadFleeGoalPlayerY = nil
BridgeGunfight.reloadFleeGoalThreatX = nil
BridgeGunfight.reloadFleeGoalThreatY = nil
BridgeGunfight.reloadFleeSide = 1
BridgeGunfight.reloadFleeHoldUntil = nil
BridgeGunfight.missingSince = nil
BridgeGunfight.friendlies = nil
BridgeGunfight.friendliesAt = nil
BridgeGunfight.flashes = {}
BridgeGunfight.bumps = {}
BridgeGunfight.standHold = setmetatable({}, { __mode = "k" })
BridgeGunfight.standHoldTicks = 180
BridgeGunfight.handSyncAt = nil
    BridgeGunfight.rounds = keepRounds
    BridgeGunfight.maxAmmo = 0
BridgeGunfight.reloadStage = nil
BridgeGunfight.reloadUntil = nil
BridgeGunfight.reloadFamily = nil
BridgeGunfight.reloadRoundsLeft = 0
BridgeGunfight.reloadNeed = 0
BridgeGunfight.reloadSavedRounds = 0
BridgeGunfight.reloadBaseRounds = 0
BridgeGunfight.reloadVirtual = false
    BridgeGunfight.reloadMagId = nil
    BridgeGunfight.reloadCancel = false
    BridgeGunfight.magCareStage = nil
    BridgeGunfight.magCareUntil = nil
    BridgeGunfight.magCareStageAt = nil
    BridgeGunfight.magCareStageTicks = 0
    BridgeGunfight.magCareMagId = nil
    BridgeGunfight.magCareMag = nil
    BridgeGunfight.magCareMode = nil
    BridgeGunfight.magCareDesc = nil
    BridgeGunfight.magCareBody = nil
    BridgeGunfight.magCareAt = nil
BridgeGunfight.reloadTotal = 0
BridgeGunfight.reloadStartedAt = nil
BridgeGunfight.reloadDoneAt = nil
BridgeGunfight.suspended = false
BridgeGunfight.recheckAt = nil
BridgeGunfight.lowSaid = false
BridgeGunfight.magLowSaid = false
BridgeGunfight.modeRange = 0
BridgeGunfight.canMelee = false
BridgeGunfight.meleeFallback = false
BridgeGunfight.stance = nil
BridgeGunfight.lastGunAt = nil
BridgeGunfight.meleeClearAt = nil
BridgeGunfight.reloadClientAmmo = false
BridgeGunfight.reloadTaken = 0
BridgeGunfight.noAmmoUntil = nil
BridgeGunfight.reloadMissingCount = 0
BridgeGunfight.reserveAt = nil
BridgeGunfight.reserveN = 0
BridgeGunfight.ammoItem = nil
BridgeGunfight.ammoOut = nil
BridgeGunfight.ammoAmount = 0
BridgeGunfight.ammoUntil = nil
BridgeGunfight.ammoCooldown = nil
BridgeGunfight.peek = nil
BridgeGunfight.peekCooldown = nil
BridgeGunfight.homeAmmoAt = nil
BridgeGunfight.ammoBorrow = nil
BridgeGunfight.reloadStageAt = nil
BridgeGunfight.reloadStageTicks = 0
BridgeGunfight.ejectOnly = false
BridgeGunfight.ejectItemId = nil
BridgeGunfight.ejectItem = nil
BridgeGunfight.ejectDesc = nil
BridgeGunfight.ejectFamily = nil
BridgeGunfight.ejectApplied = false
BridgeGunfight.ejectPerRound = false
BridgeGunfight.ejectRoundsLeft = 0
BridgeGunfight.ejectRoundTicks = nil
BridgeGunfight.manualEjectHold = false
BridgeGunfight.manualEjectGunId = nil
BridgeGunfight.manualEjectMagId = nil
BridgeGunfight.manualEjectAt = nil
BridgeGunfight.magCareStageAt = nil
BridgeGunfight.magCareStageTicks = 0
BridgeGunfight.ammoStageAt = nil
BridgeGunfight.ammoStageTicks = 0

GUN.STANDOFF_ON          = true
GUN.STANDOFF_MIN         = 4.0
GUN.STANDOFF_EXIT        = 5.0
GUN.STANDOFF_MAX         = 6.0
GUN.STANDOFF_SCAN        = 7.0
GUN.STANDOFF_LEASH_MULT  = 1.5
GUN.STANDOFF_REPLAN      = 15
GUN.STANDOFF_STUCK       = 20
GUN.STANDOFF_ARRIVE      = 0.35
GUN.SHOVE_RANGE          = 1.05
GUN.CROWD_SECTORS        = 5
GUN.CROWD_OPPOSITE       = 2
GUN.PREF_MIN             = 6.0
GUN.PREF_MAX             = 13.0
GUN.PREF_FACTOR          = 0.62
GUN.PELLET_MIN           = 2.75
GUN.PELLET_MAX           = 4.5
GUN.CQ_MIN               = 1.2
GUN.CQ_MAX               = 2.4
GUN.BAND_FLOOR           = 0.85
GUN.BAND_CEILING         = 1.55
GUN.MODE_RANGE_CAP       = 0.8
GUN.PREF_FLOOR           = 3.0
GUN.STEP_MIN             = 1.2
GUN.STEP_MAX             = 3.5
GUN.STEP_SCALE           = 0.8
GUN.SHOT_RETREAT_HOLD    = 30
GUN.RETREAT_REPLAN       = 15
GUN.RETREAT_FACTOR       = 0.5
GUN.RETREAT_MIN          = 3.0
GUN.RETREAT_EXIT_ADD     = 1.5
GUN.PERSONAL_SPACE       = 3.0
local K = {}
K.RESERVE_RADIUS           = 18
RELOAD.FLEE_GOAL         = 4.0
RELOAD.FLEE_SAFE         = 8.0
RELOAD.FLEE_PLAYER_SAFE  = 5.0
RELOAD.FLEE_PLAYER_GAP   = 2.0
RELOAD.FLEE_REPLAN       = 90
RELOAD.FLEE_STUCK        = 20

K.STOW_TICKS = 180
K.RECHECK = 12
K.CLEAR_PENALTY = 20.0
K.PICK_RAY_MAX = 8
K.BLOCK_RETARGET_TICKS = 30
K.BLOCK_RETARGET_RETRY = 60
K.HOLD_RELEASE_TICKS = 45
MELEE.TO_GUN = 90
GUN.TO_MELEE = 30
MELEE.RELEASE_RANGE = 3.5
MELEE.RELEASE_HOLD = 60
FIRE.TICKS = 24
K.FLASH_TICKS = 6
K.PENDING_TICKS = 180
K.FRIENDLY_TTL = 30
FIRE.VAR = "BumpAnimFinished"
RELOAD.VAR = "ReloadSpeed"
K.OOA_RECHECK = 60
K.RELOAD_STANDOFF = true
RELOAD.UNLOAD_HANDGUN = 36
RELOAD.UNLOAD_RIFLE = 45
K.MANUAL_EJECT_HOLD = 900
RELOAD.LOAD_HANDGUN = 66
RELOAD.LOAD_RIFLE = 81
RELOAD.RACK_HANDGUN = 21
RELOAD.RACK_RIFLE = 30
RELOAD.ROUND_SHOTGUN = 50
RELOAD.ROUND_REVOLVER = 57
RELOAD.ROUND_RIFLE = 35
RELOAD.ROUND_MAGAZINE = 30
local U = {}

function U.log(text) if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeGunfight] " .. tostring(text)) end end
function U.logf(fmt, ...)
    if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeGunfight] " .. string.format(fmt, ...)) end
end
function U.warn(text) print("[BridgeGunfight] " .. tostring(text)) end
function U.vlog(text) if Bridge ~= nil and Bridge.verbose then U.log(text) end end

function U.speedMult()
    if Bridge ~= nil and Bridge.mp then return 1 end
    local m = 1
    pcall(function() m = getGameTime():getTrueMultiplier() end)
    if type(m) ~= "number" or m ~= m or m < 1 then m = 1 end
    if m > 10 then m = 10 end
    return m
end

function U.actionElapsed(startAt, ticks)
    if startAt == nil then return false end
    return ((Bridge.time or 0) - startAt) * U.speedMult() >= (tonumber(ticks) or 0)
end

function U.showGunBar(value)
    if value == nil or BridgeProgress == nil or BridgeProgress.show == nil then return end
    pcall(function() BridgeProgress.show(value, true) end)
end

K.CARE_UI_EVERY = 4
function U.careUiDue()
    local now = Bridge.time or 0
    local at = BridgeGunfight.careUiAt
    if at == nil or now < at or (now - at) >= K.CARE_UI_EVERY then
        BridgeGunfight.careUiAt = now
        return true
    end
    return false
end

function U.stageFraction(startAt, ticks)
    local f = 0
    local t = tonumber(ticks) or 0
    if t > 0 and startAt ~= nil then
        f = ((Bridge.time or 0) - startAt) * U.speedMult() / t
        if f < 0 then f = 0 elseif f > 1 then f = 1 end
    end
    return f
end

function GF._.magCareProgress()
    if BridgeGunfight.magCareStage == nil then return nil end
    local cap = 0
    local mag = BridgeGunfight.magCareMag
    if mag ~= nil then pcall(function() cap = math.floor(tonumber(mag:getMaxAmmo()) or 0) end) end
    if cap <= 0 and BridgeGunfight.gun ~= nil then cap = tonumber(BridgeGunfight.gun.maxAmmo) or 0 end
    if cap <= 0 then return nil end
    local f = U.stageFraction(BridgeGunfight.magCareStageAt, BridgeGunfight.magCareStageTicks)
    local rounds = tonumber(BridgeGunfight.magCareRounds) or 0
    local v = (rounds + f) / cap
    if v < 0 then v = 0 elseif v > 1 then v = 1 end
    return v
end

function U.dist(a, b)
    local dx, dy = a:getX() - b:getX(), a:getY() - b:getY()
    return math.sqrt(dx * dx + dy * dy)
end

function GF._.lineClearFor(cell, body, z)
    return BridgeGunRules.fireLineClear(cell, body:getX(), body:getY(), body:getZ(),
        z:getX(), z:getY(), z:getZ())
end

function U.clamp(v, lo, hi)
    if type(v) ~= "number" or v ~= v then v = lo end
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end


local function marked(item)
    local yes = false
    pcall(function()
        yes = item ~= nil and item:hasModData() == true and item:getModData()[BridgeGunRules.MARK] == true
    end)
    return yes
end

local function setMark(item, on)
    pcall(function()
        if item == nil or item:hasModData() ~= true then return end
        local md = item:getModData()
        if on then md[BridgeGunRules.MARK] = true else md[BridgeGunRules.MARK] = nil end
    end)
end

local function inInventory(body, item)
    local ok = false
    pcall(function()
        if body == nil or item == nil then return end
        local inv = body:getInventory()
        local c = item:getContainer()
        ok = c == inv or (c ~= nil and c:getOutermostContainer() == inv)
    end)
    return ok
end


local function ensureInMain(body, item)
    if body == nil or item == nil then return false end
    local inv = nil
    local container = nil
    pcall(function()
        inv = body:getInventory()
        container = item:getContainer()
    end)
    if inv == nil then return false end
    if container == inv then return true end
    if container == nil then return true end
    local moved = false
    pcall(function()
        container:Remove(item)
        local added = inv:AddItem(item)
        if added ~= nil then
            moved = true
        else
            container:AddItem(item)
        end
    end)
    return moved
end


function GF._.clearNeedCache()
    BridgeGunfight.needAmmo = nil
    BridgeGunfight.needAmmoAt = nil
    BridgeGunfight.needRounds = nil
end


local M = {}
M.meleeCache = nil
M.reloadReadyCache = {}
BridgeGunfight.U = U
BridgeGunfight.M = M
BridgeGunfight.C = { GUN = GUN, RELOAD = RELOAD, PEEK = PEEK, MELEE = MELEE, FIRE = FIRE, K = K }

function GF._.clearAmmoPresence()
    BridgeGunfight.ammoPresence = nil
    BridgeGunfight.prepPresence = nil
    BridgeGunfight.ooaAt = nil
    BridgeGunfight.ooaValue = nil
    if M.meleeCache ~= nil then
        M.meleeCache.at = nil
        M.meleeCache.ready = false
    end
    if M.reloadReadyCache ~= nil then M.reloadReadyCache.at = nil end
end

function BridgeGunfight.invalidateAmmoPresence()
    GF._.clearAmmoPresence()
    BridgeGunfight.hasAmmoAt = nil
    BridgeGunfight.hasAmmoValue = nil
    BridgeGunfight.needAmmo = nil
    BridgeGunfight.needAmmoAt = nil
    BridgeGunfight.needRounds = nil
end


function GF._.presenceTtl()
    if BridgePerf ~= nil and type(BridgePerf.age) == "function" then
        return BridgePerf.age("ammoPresence", 3)
    end
    return 1
end

function GF._.presenceRead(field, body, force, items)
    local c = BridgeGunfight[field]
    if c == nil then return nil end
    local now = Bridge.time or 0
    local age = now - (tonumber(c.tick) or now)
    if age < 0 or age >= GF._.presenceTtl() then return nil end
    if c.body ~= body then return nil end
    if c.rounds ~= (BridgeGunfight.rounds or 0) then return nil end
    if c.item ~= BridgeGunfight.gunItem then return nil end
    if c.force ~= force then return nil end
    if c.items ~= items then return nil end
    return c.value
end


function GF._.presenceWrite(field, body, force, items, value)
    BridgeGunfight[field] = {
        tick = Bridge.time or 0,
        body = body,
        rounds = BridgeGunfight.rounds or 0,
        item = BridgeGunfight.gunItem,
        force = force,
        items = items,
        value = value,
    }
end


local function setFields(item)
    BridgeGunfight.gunItem = item
    BridgeGunfight.gunItemAt = nil
    BridgeGunfight.assignedId = item:getID()
    BridgeGunRules.invalidateAmmoTypes(BridgeGunfight.gun)
    BridgeGunfight.gun = BridgeGunRules.describe(item)
    BridgeGunRules.invalidateAmmoTypes(BridgeGunfight.gun)
    BridgeGunfight.maxAmmo = tonumber(BridgeGunfight.gun.maxAmmo) or 0
    BridgeGunfight.rounds = BridgeGunRules.roundsOf(item)
    BridgeGunfight.reloadFamily = BridgeGunfight.gun.reloadFamily
    BridgeGunfight.suspended = false
    BridgeGunfight.meleeFallback = false
    BridgeGunfight.lowSaid = false
    BridgeGunfight.magLowSaid = false
    BridgeGunfight.reloadMissingCount = 0
BridgeGunfight.reserveAt = nil
BridgeGunfight.reserveN = 0
    GF._.clearNeedCache()
    GF._.clearAmmoPresence()
    BridgeGunfight.hasAmmoAt = nil
    BridgeGunfight.hasAmmoValue = nil
    BridgeGunfight.lowCheckAt = nil
end

local function clearFields()
    BridgeGunfight.assignedId = nil
    BridgeGunfight.gunItem = nil
    BridgeGunfight.gunItemAt = nil
    BridgeGunfight.gun = nil
    BridgeGunfight.needAmmo = nil
    BridgeGunfight.needAmmoAt = nil
    BridgeGunfight.needRounds = nil
    BridgeGunfight.hasAmmoAt = nil
    BridgeGunfight.hasAmmoValue = nil
    BridgeGunfight.lowCheckAt = nil
    GF._.clearAmmoPresence()
    BridgeGunfight.target = nil
    BridgeGunfight.blockSince = nil
    BridgeGunfight.blockSinceTarget = nil
    BridgeGunfight.state = "idle"
    BridgeGunfight.drawn = false
    BridgeGunfight.attached = nil
    BridgeGunfight.aimUntil = nil
    BridgeGunfight.nextShotAt = nil
    BridgeGunfight.stowAt = nil
    BridgeGunfight.lastTargetAt = nil
    BridgeGunfight.lastShotAt = nil
    BridgeGunfight.lastPick = 0
    BridgeGunfight.fireUntil = nil
    BridgeGunfight.lastBump = nil
    BridgeGunfight.pendingShot = nil
    BridgeGunfight.moving = false
    BridgeGunfight.reloadFlee = false
    BridgeGunfight.reloadFleeMoving = false
    BridgeGunfight.stationarySince = 0
    BridgeGunfight.lastX = nil
    BridgeGunfight.lastY = nil
    BridgeGunfight.walkingNow = false
    BridgeGunfight.plantRequired = false
    BridgeGunfight.retargetUntil = nil
    BridgeGunfight.lastShotTarget = nil
    BridgeGunfight.missingSince = nil
    BridgeGunfight.rounds = 0
    BridgeGunfight.maxAmmo = 0
    BridgeGunfight.reloadStage = nil
    BridgeGunfight.reloadUntil = nil
    BridgeGunfight.reloadStageAt = nil
    BridgeGunfight.reloadStageTicks = 0
    BridgeGunfight.reloadFamily = nil
    BridgeGunfight.reloadRoundsLeft = 0
    BridgeGunfight.reloadNeed = 0
    BridgeGunfight.reloadVirtual = false
    BridgeGunfight.reloadSavedRounds = 0
    BridgeGunfight.reloadBaseRounds = 0
    BridgeGunfight.reloadMagId = nil
    BridgeGunfight.reloadCancel = false
    BridgeGunfight.reloadTotal = 0
    BridgeGunfight.reloadStartedAt = nil
    BridgeGunfight.reloadDoneAt = nil
    BridgeGunfight.suspended = false
    BridgeGunfight.recheckAt = nil
    BridgeGunfight.lowSaid = false
    BridgeGunfight.magLowSaid = false
    BridgeGunfight.modeRange = 0
    BridgeGunfight.canMelee = false
    BridgeGunfight.meleeFallback = false
    BridgeGunfight.stance = nil
    BridgeGunfight.lastGunAt = nil
    BridgeGunfight.meleeClearAt = nil
    BridgeGunfight.reloadClientAmmo = false
    BridgeGunfight.reloadTaken = 0
    BridgeGunfight.noAmmoUntil = nil
    BridgeGunfight.reloadMissingCount = 0
BridgeGunfight.reserveAt = nil
BridgeGunfight.reserveN = 0
    BridgeGunfight.ammoItem = nil
    BridgeGunfight.ammoOut = nil
    BridgeGunfight.ammoAmount = 0
    BridgeGunfight.ammoUntil = nil
    BridgeGunfight.ammoStageAt = nil
    BridgeGunfight.ammoStageTicks = 0
    BridgeGunfight.ammoCooldown = nil
    BridgeGunfight.reloadThreatUntil = nil
    BridgeGunfight.peek = nil
    BridgeGunfight.peekCooldown = nil
    BridgeGunfight.homeAmmoAt = nil
    BridgeGunfight.ammoBorrow = nil
    BridgeGunfight.ejectOnly = false
    BridgeGunfight.ejectItemId = nil
    BridgeGunfight.ejectItem = nil
    BridgeGunfight.ejectDesc = nil
    BridgeGunfight.ejectFamily = nil
    BridgeGunfight.ejectApplied = false
    BridgeGunfight.ejectPerRound = false
    BridgeGunfight.ejectRoundsLeft = 0
    BridgeGunfight.ejectRoundTicks = nil
end


function BridgeGunfight.isAssigned(body)
    if BridgeGunfight.assignedId ~= nil then return true end
    if body == nil or Bridge.store == nil or BridgeGunfight.recovering == true then return false end
    if Bridge.store.gunType == nil and Bridge.store.gunId == nil then
        if BridgeGunfight.noRecordLogged ~= true then
            BridgeGunfight.noRecordLogged = true
            U.log("recover skipped: no primary gun record")
        end
        return false
    end
    local now = Bridge.time or 0
    if BridgeGunfight.recoverAt ~= nil and now < BridgeGunfight.recoverAt then return false end
    BridgeGunfight.recovering = true
    pcall(function() BridgeGunfight.recover(body) end)
    BridgeGunfight.recovering = false
    BridgeGunfight.recoverAt = now + 600
    return BridgeGunfight.assignedId ~= nil
end

function BridgeGunfight.hasGun()
    return BridgeGunfight.assignedId ~= nil and BridgeGunfight.suspended ~= true
        and BridgeGunfight.meleeFallback ~= true
end



function BridgeGunfight.dump()
    local b = BridgeGunfight.body
    local t = BridgeGunfight.target
    local d = 0
    if b ~= nil and t ~= nil then d = U.dist(b, t) end
    local mv, st, pa = false, false, false
    if BridgeMove ~= nil then
        mv = BridgeMove.moving == true
        st = BridgeMove.steering == true
        pa = BridgeMove.pathing == true
    end
    local line = false
    local ttype = "nil"
    if b ~= nil and t ~= nil then
        pcall(function()
            line = BridgeGunRules.fireLineClear(getCell(), b:getX(), b:getY(), b:getZ(),
                t:getX(), t:getY(), t:getZ()) == true
            ttype = tostring(t:getType())
        end)
    end
    return string.format("state=%s info=%s d=%.1f modeRange=%s rounds=%d aim=%s next=%s plant=%s ss=%s mv=%s steer=%s path=%s reload=%s line=%s target=%s reason=%s",
        tostring(BridgeGunfight.state), tostring(BridgeGunfight.info), d,
        tostring(BridgeGunfight.modeRange), BridgeGunfight.rounds or 0,
        tostring(BridgeGunfight.aimUntil), tostring(BridgeGunfight.nextShotAt),
        tostring(BridgeGunfight.plantRequired), tostring(BridgeGunfight.stationarySince),
        tostring(mv), tostring(st), tostring(pa), tostring(BridgeGunfight.reloadStage),
        tostring(line), ttype, tostring(BridgeGunfight.lockReason))
end

function BridgeGunfight.isGunItem(item)
    return BridgeGunRules.isGun(item)
end


function BridgeGunfight.ownsHand(body)
    local item = BridgeGunfight.gunItem
    if item == nil or body == nil then return false end
    local ok = false
    pcall(function()
        ok = body:getPrimaryHandItem() == item or body:getSecondaryHandItem() == item
    end)
    return ok
end


function BridgeGunfight.assignedItem(body)
    local id = BridgeGunfight.assignedId
    if id == nil then return nil end
    local fullType = BridgeGunfight.gun and BridgeGunfight.gun.fullType or nil
    local item = BridgeGunRules.findGunItem(body, id, fullType)
    if item == nil then return nil end
    BridgeGunfight.gunItem = item
    if BridgeGunfight.gun == nil then BridgeGunfight.gun = BridgeGunRules.describe(item) end
    return item
end


local transferBody, transferValue = nil, false; M.transferAt = nil

local function transferPendingNow(body)
    if BridgeInventory == nil or type(BridgeInventory.transferPending) ~= "function" then return false end
    local now = Bridge.time or 0
    if M.transferAt ~= nil and transferBody == body and now - M.transferAt < 5 then
        return transferValue
    end
    local pending = false
    local ok, v = pcall(BridgeInventory.transferPending, body)
    if ok then pending = v == true end
    M.transferAt, transferBody, transferValue = now, body, pending
    return pending
end


local function cachedGunItem(body)
    local now = Bridge.time or 0
    local ttl = 60
    if BridgePerf ~= nil and type(BridgePerf.age) == "function" then ttl = BridgePerf.age("gunItem", 60) end
    local item = BridgeGunfight.gunItem
    if item ~= nil and BridgeGunfight.gunItemAt ~= nil
        and now - BridgeGunfight.gunItemAt < ttl then
        local alive = false
        pcall(function() alive = item:getContainer() ~= nil end)
        if alive and not transferPendingNow(body) then return item end
    end
    local found = BridgeGunfight.assignedItem(body)
    BridgeGunfight.gunItemAt = now
    return found
end


function GF._.tellServer(gunType, gunId, gunRounds)
    if Bridge == nil or not Bridge.mp then return end
    pcall(function()
        sendClientCommand(BridgeData.owner(), "Bridge", "state",
            { gunType = gunType or "", gunId = gunId, gunRounds = tonumber(gunRounds) or 0 })
    end)
end


local function findFlagged(body)
    local found = nil
    if body == nil then return nil end
    pcall(function()
        local inv = body:getInventory()
        local items = inv:getAllEvalRecurse(function(it)
            return marked(it) and BridgeGunRules.valid(it)
        end)
        if items ~= nil and items:size() > 0 then found = items:get(0) end
        if found == nil then
            local hand = body:getPrimaryHandItem()
            if marked(hand) and BridgeGunRules.valid(hand) then found = hand end
        end
        if found == nil then
            local secondary = body:getSecondaryHandItem()
            if marked(secondary) and BridgeGunRules.valid(secondary) then found = secondary end
        end
    end)
    return found
end


local function logGunState(tag, body)
    local item = BridgeGunfight.gunItem
    local gun = BridgeGunfight.gun
    if item == nil or gun == nil then return end
    local contains, rounds, clipType = false, 0, nil
    pcall(function() contains = item:isContainsClip() == true end)
    pcall(function() rounds = tonumber(item:getCurrentAmmoCount()) or 0 end)
    pcall(function()
        local part = item:getWeaponPart("Clip")
        if part ~= nil then clipType = part:getFullType() end
    end)
    local total, loaded = BridgeGunRules.magazineCount(body, gun)
    U.log(string.format("%s: containsClip=%s clipPart=%s magType=%s maxAmmo=%s rounds=%s spareMags=%d loadedMags=%d",
        tostring(tag), tostring(contains), tostring(clipType or "-"), tostring(gun.magazineType or "-"),
        tostring(gun.maxAmmo), tostring(rounds), total, loaded))
    local list = gun.magazineTypes
    if type(list) == "table" and #list > 0 then
        local shown = {}
        for i = 1, math.min(#list, 24) do
            local t = list[i]
            local cap = 0
            pcall(function()
                local it = instanceItem(t)
                if it ~= nil then cap = math.floor(tonumber(it:getMaxAmmo()) or 0) end
            end)
            shown[#shown + 1] = cap > 0 and string.format("%s(%d)", tostring(t), cap) or tostring(t)
        end
        local suffix = #list > 24 and string.format(" (+%d more)", #list - 24) or ""
        U.log(string.format("%s: accepts %d magazine types: %s%s",
            tostring(tag), #list, table.concat(shown, ", "), suffix))
    end
    if BridgeLog ~= nil and BridgeLog.on() then
        local accept = BridgeGunRules.ammoAccept(gun)
        local function join(t)
            if type(t) ~= "table" or #t == 0 then return "-" end
            local shown = {}
            for i = 1, math.min(#t, 12) do shown[#shown + 1] = tostring(t[i]) end
            local suffix = #t > 12 and string.format(" (+%d more)", #t - 12) or ""
            return table.concat(shown, ", ") .. suffix
        end
        U.log(string.format("%s: accepts loose rounds: %s", tostring(tag), join(accept.rounds)))
        U.log(string.format("%s: accepts ammo boxes: %s", tostring(tag), join(accept.boxes)))
        U.log(string.format("%s: accepts cartons: %s", tostring(tag), join(accept.cartons)))
    end
end



local function restoreStowedGun(body, item)
    if body == nil or item == nil then return false end
    if Bridge.body ~= nil and Bridge.body ~= body then return false end

    local hand = nil
    pcall(function() hand = body:getPrimaryHandItem() end)
    if hand == item then return false end

    local main = false
    pcall(function() main = item:getContainer() == body:getInventory() end)
    if not main then
        local key = "container|" .. tostring(item:getID())
        if BridgeGunfight.attachLogKey ~= key then
            BridgeGunfight.attachLogKey = key
            U.log("recovered primary gun left unattached: not in her main inventory")
        end
        return false
    end

    local ok = U.attachGun(body, item)
    if ok then
        BridgeGunfight.attachLogKey = nil
        pcall(function() body:resetModelNextFrame() end)
        U.log("recovered primary gun attachment restored at "
            .. tostring(BridgeGunfight.attached and BridgeGunfight.attached.slot or "?"))
    else
        local key = "slot|" .. tostring(item:getID())
        if BridgeGunfight.attachLogKey ~= key then
            BridgeGunfight.attachLogKey = key
            U.log("recovered primary gun left unattached: slot unavailable or occupied")
        end
    end
    return ok
end


function BridgeGunfight.recover(body)
    BridgeGunfight.reset()
    BridgeGunfight.body = body
    if body == nil then return nil end
    local found = findFlagged(body)
    if found == nil and Bridge.store ~= nil and Bridge.store.gunId ~= nil then
        pcall(function() found = BridgeGunRules.findItemById(body, Bridge.store.gunId) end)
        if found ~= nil and not BridgeGunRules.valid(found) then found = nil end
    end
    if found == nil and Bridge.store ~= nil and type(Bridge.store.gunType) == "string" then
        local wanted = Bridge.store.gunType
        pcall(function()
            local items = body:getInventory():getAllEvalRecurse(function(it)
                return BridgeGunRules.isGun(it) and it:getFullType() == wanted and BridgeGunRules.valid(it)
            end)
            if items ~= nil and items:size() > 0 then found = items:get(0) end
        end)
    end
    if found ~= nil then
        setMark(found, true)
        if BridgeGunRules.gunsmith ~= nil then BridgeGunRules.gunsmith.prepareGun(body, found) end
        setFields(found)
        setMark(found, true)
        if Bridge.store ~= nil then
            Bridge.store.gunType = BridgeGunfight.gun.fullType
            Bridge.store.gunId = BridgeGunfight.assignedId
            Bridge.store.gunRounds = BridgeGunfight.rounds
        end
        BridgeGunfight.recoverLogKey = nil
        BridgeGunfight.noRecordLogged = nil
        if BridgeGear ~= nil and BridgeGear.isGear(body, found) then
            pcall(function() BridgeGear.release(body, found) end)
            pcall(function() body:resetModelNextFrame() end)
        end
        GF._.tellServer(BridgeGunfight.gun.fullType, BridgeGunfight.assignedId, BridgeGunfight.rounds)
        U.log("recovered primary gun " .. BridgeGunRules.summary(BridgeGunfight.gun))
        restoreStowedGun(body, found)
        logGunState("gun state at recover", body)
        return found
    end
    if Bridge.store ~= nil then
        local key = tostring(Bridge.store.gunType) .. "|" .. tostring(Bridge.store.gunId)
        if BridgeGunfight.recoverLogKey ~= key then
            BridgeGunfight.recoverLogKey = key
            U.log(string.format("recover failed: record type=%s id=%s, no usable gun in her inventory",
                tostring(Bridge.store.gunType), tostring(Bridge.store.gunId)))
        end
    end
    return nil
end


function BridgeGunfight.assign(body, item)
    if not BridgeGunRules.valid(item) then
        U.log("assign refused: not a usable gun")
        return false
    end
    if body == nil or not inInventory(body, item) then
        U.log("assign refused: gun is not in her inventory")
        return false
    end
    if BridgeGunRules.gunsmith ~= nil then BridgeGunRules.gunsmith.prepareGun(body, item) end
    local desc = BridgeGunRules.describe(item)
    if desc.magazineType == nil and desc.ammoTypeKey == nil then
        U.log("assign refused: gun has no magazine or ammo type")
        return false
    end
    if not ensureInMain(body, item) then
        U.log("assign refused: gun could not move to her main inventory")
        return false
    end
    if BridgeGunfight.assignedId ~= nil and BridgeGunfight.assignedId ~= item:getID() then
        BridgeGunfight.unassign(body, "replaced")
    end
    if BridgeGear ~= nil and BridgeGear.isGear(body, item) then
        pcall(function() BridgeGear.release(body, item) end)
        pcall(function() body:resetModelNextFrame() end)
    end
    BridgeGunfight.cancelMagCare(body)
    BridgeGunfight.clearManualEjectHold()
    setMark(item, true)
    setFields(item)
    if Bridge.store ~= nil then
        Bridge.store.gunType = BridgeGunfight.gun.fullType
        Bridge.store.gunId = BridgeGunfight.assignedId
        Bridge.store.gunRounds = BridgeGunfight.rounds
    end
    BridgeGunfight.recoverLogKey = nil
    BridgeGunfight.noRecordLogged = nil
    BridgeGunfight.missingSince = nil
    BridgeGunfight.body = body
    BridgeGunfight.target = nil
    BridgeGunfight.state = "idle"
    BridgeGunfight.stowAt = nil
    BridgeGunfight.fireUntil = nil
    BridgeGunfight.reloadStage = nil
    BridgeGunfight.reloadUntil = nil
    BridgeGunfight.reloadStageAt = nil
    BridgeGunfight.reloadStageTicks = 0
    BridgeGunfight.reloadMagId = nil
    BridgeGunfight.peek = nil
    BridgeGunfight.peekCooldown = nil
    BridgeGunfight.magCareLogged = nil
    pcall(function() BridgeWeapon.putAway(body) end)
    GF._.tellServer(BridgeGunfight.gun.fullType, BridgeGunfight.assignedId, BridgeGunfight.rounds)
    U.log("assigned primary gun " .. BridgeGunRules.summary(BridgeGunfight.gun))
    logGunState("gun state at assign", body)
    return true
end


function BridgeGunfight.unassign(body, reason)
    if BridgeGunfight.assignedId == nil then return false end
    local item = BridgeGunfight.gunItem
    local inHand = false
    if item ~= nil and body ~= nil then
        pcall(function()
            inHand = body:getPrimaryHandItem() == item or body:getSecondaryHandItem() == item
        end)
    end
    if BridgeGunfight.drawn or inHand then pcall(function() BridgeGunfight.stow(body) end) end
    local attached = BridgeGunfight.attached
    if attached ~= nil and attached.item ~= nil and body ~= nil then
        local a = attached.item
        pcall(function() body:removeAttachedItem(a) end)
        pcall(function()
            if a.setAttachedToModel ~= nil then a:setAttachedToModel(nil) end
            if a.setAttachedSlotType ~= nil then a:setAttachedSlotType(nil) end
            if a.setAttachedSlot ~= nil then a:setAttachedSlot(-1) end
        end)
    end
    if item ~= nil and body ~= nil then
        pcall(function() if body:isAttachedItem(item) then body:removeAttachedItem(item) end end)
        pcall(function()
            if item.setAttachedToModel ~= nil then item:setAttachedToModel(nil) end
            if item.setAttachedSlotType ~= nil then item:setAttachedSlotType(nil) end
            if item.setAttachedSlot ~= nil then item:setAttachedSlot(-1) end
        end)
    end
    BridgeGunfight.attached = nil
    BridgeGunfight.clearManualEjectHold()
    setMark(item, false)
    local was = BridgeGunfight.gun and BridgeGunfight.gun.fullType or "?"
    BridgeGunfight.cancelMagCare(body)
    clearFields()
    BridgeGunfight.info = "none"
    BridgeGunfight.body = body
    if Bridge.store ~= nil then
        Bridge.store.gunType = nil
        Bridge.store.gunId = nil
        Bridge.store.gunRounds = nil
    end
    BridgeGunfight.missingSince = nil
    BridgeGunfight.recoverLogKey = nil
    BridgeGunfight.noRecordLogged = nil
    GF._.tellServer("", nil)
    U.log("unassigned primary gun " .. tostring(was) .. ": " .. tostring(reason or "no reason"))
    return true
end


local function refresh(body)
    pcall(function() body:resetModelNextFrame() end)
    pcall(function() if BridgeInventory ~= nil and BridgeInventory.redress ~= nil then BridgeInventory.redress(body) end end)
end


local function detachGun(body)
    local a = BridgeGunfight.attached
    if a == nil then return false end
    if body ~= nil then
        pcall(function() body:removeAttachedItem(a.item) end)
        pcall(function()
            if a.item.setAttachedToModel ~= nil then a.item:setAttachedToModel(nil) end
            if a.item.setAttachedSlotType ~= nil then a.item:setAttachedSlotType(nil) end
            if a.item.setAttachedSlot ~= nil then a.item:setAttachedSlot(-1) end
        end)
    end
    BridgeGunfight.attached = nil
    return true
end


U.attachGun = function(body, item)
    local slot, set, defType = nil, nil, nil
    pcall(function() slot, set, defType = BridgeWeapon.slotFor(body, item) end)
    if slot == nil then return false end
    local taken = nil
    pcall(function() taken = body:getAttachedItem(slot) end)
    if taken ~= nil and taken ~= item then return false end
    detachGun(body)
    local ok = pcall(function()
        body:setAttachedItem(slot, item)
        if item.setAttachedToModel ~= nil then item:setAttachedToModel(slot) end
        if defType ~= nil and item.setAttachedSlotType ~= nil then item:setAttachedSlotType(defType) end
    end)
    if not ok then return false end
    BridgeGunfight.attached = { slot = slot, item = item, set = set, defType = defType }
    if BridgeEFZCompat ~= nil then pcall(BridgeEFZCompat.visible, item) end
    local compat = rawget(_G, "BridgeBowCompat")
    if compat ~= nil and type(compat.syncFletcherVisual) == "function" then
        pcall(compat.syncFletcherVisual, body)
    end
    return true
end


function BridgeGunfight.clearStaleAttachment(body)
    local a = BridgeGunfight.attached
    if body == nil or a == nil or a.item == nil or type(a.slot) ~= "string" or a.slot == "" then return false end
    if Bridge.body ~= nil and body ~= Bridge.body then return false end
    if BridgeInventory ~= nil and type(BridgeInventory.modelBusy) == "function"
        and BridgeInventory.modelBusy(body) then return false end
    if BridgeGear == nil or type(BridgeGear.slotStill) ~= "function" then return false end
    if ISHotbarAttachDefinition == nil then return false end
    local ok, still = pcall(BridgeGear.slotStill, body, a.item, a.slot)
    if not ok or still == true then return false end
    detachGun(body)
    pcall(function() body:resetModelNextFrame() end)
    U.log("gun attachment cleared: " .. tostring(a.item:getType()) .. " at " .. a.slot .. " (slot no longer available)")
    return true
end


local function hands(body, item, on)
    if body == nil or item == nil then return end
    if BridgeEFZCompat ~= nil then pcall(BridgeEFZCompat.patchBody, body) end
    if Bridge.body ~= nil and body ~= Bridge.body then return end
    pcall(function()
        if on then
            local sec = body:getSecondaryHandItem()
            body:setPrimaryHandItem(nil)
            if sec ~= nil and sec ~= item then
                local weapon = false
                pcall(function()
                    weapon = instanceof(sec, "HandWeapon") and sec:getFullType() ~= "Base.BareHands"
                    if not weapon and BridgeGunRules ~= nil and type(BridgeGunRules.isGun) == "function" then
                        weapon = BridgeGunRules.isGun(sec) == true
                    end
                end)
                if weapon then body:setSecondaryHandItem(nil) end
            end
            body:setPrimaryHandItem(item)
            if BridgeGunfight.gun ~= nil and BridgeGunfight.gun.twoHanded then body:setSecondaryHandItem(item) end
        else
            if body:getPrimaryHandItem() == item then body:setPrimaryHandItem(nil) end
            if body:getSecondaryHandItem() == item then body:setSecondaryHandItem(nil) end
        end
        body:resetEquippedHandsModels()
    end)
    pcall(function() Bridge.weaponVar(body) end)
    if on and BridgeEFZCompat ~= nil then pcall(BridgeEFZCompat.visible, item) end
end


function BridgeGunfight.syncHands(body)
    if body == nil or BridgeGunfight.drawn ~= true then return end
    if BridgeEFZCompat ~= nil then pcall(BridgeEFZCompat.patchBody, body) end
    if BridgeGunfight.magCareStage ~= nil then return end
    local item = BridgeGunfight.gunItem
    if item == nil then return end
    pcall(function()
        local sec = body:getSecondaryHandItem()
        if sec ~= nil and sec ~= item then
            local weapon = false
            pcall(function()
                weapon = instanceof(sec, "HandWeapon") and sec:getFullType() ~= "Base.BareHands"
                if not weapon and BridgeGunRules ~= nil and type(BridgeGunRules.isGun) == "function" then
                    weapon = BridgeGunRules.isGun(sec) == true
                end
            end)
            if weapon then body:setSecondaryHandItem(nil) end
        end
        body:setPrimaryHandItem(item)
        if BridgeGunfight.gun ~= nil and BridgeGunfight.gun.twoHanded then body:setSecondaryHandItem(item) end
        body:resetEquippedHandsModels()
    end)
    pcall(function() Bridge.weaponVar(body) end)
    if BridgeEFZCompat ~= nil then pcall(BridgeEFZCompat.visible, item) end
    BridgeGunfight.handSyncAt = Bridge.time
    BridgeGunfight.meleeFallback = false
end


function BridgeGunfight.draw(body)
    local item = BridgeGunfight.assignedItem(body)
    if item == nil then return false end
    local hand = nil
    pcall(function() hand = body:getPrimaryHandItem() end)
    if hand == item then
        pcall(function() body:resetEquippedHandsModels() end)
        pcall(function() Bridge.weaponVar(body) end)
        BridgeGunfight.drawn = true
        BridgeGunfight.meleeFallback = false
        BridgeGunfight.stance = "gun"
        return false
    end
    if not ensureInMain(body, item) then
        U.log("draw refused: gun could not move to her main inventory")
        return false
    end
    if hand ~= nil then
        pcall(function() BridgeWeapon.putAway(body) end)
    end
    detachGun(body)
    pcall(function() if body:isAttachedItem(item) then body:removeAttachedItem(item) end end)
    hands(body, item, true)
    refresh(body)
    BridgeGunfight.handSyncAt = Bridge.time
    BridgeGunfight.drawn = true
    BridgeGunfight.meleeFallback = false
    BridgeGunfight.stance = "gun"
    BridgeGunfight.lastGunAt = Bridge.time
    U.log("drew " .. tostring(item:getType()))
    return true
end


function BridgeGunfight.stow(body)
    if body == nil or (Bridge.body ~= nil and body ~= Bridge.body) then return false end
    BridgeGunfight.meleeFallback = true
    BridgeGunfight.stance = "melee"
    BridgeGunfight.blockSince = nil
    BridgeGunfight.blockSinceTarget = nil
    U.stopReposition(body)
    BridgeGunfight.peek = nil
    local item = BridgeGunfight.assignedItem(body)
    if item == nil then
        BridgeGunfight.drawn = false
        return false
    end
    BridgeGunfight.drawn = false
    pcall(function()
        body:setPrimaryHandItem(nil)
        body:setSecondaryHandItem(nil)
        body:resetEquippedHandsModels()
    end)
    pcall(function() Bridge.weaponVar(body) end)
    detachGun(body)
    local attached = U.attachGun(body, item)
    refresh(body)
    pcall(function() body:resetEquippedHandsModels() end)
    local compat = rawget(_G, "BridgeBowCompat")
    if compat ~= nil and type(compat.syncFletcherVisual) == "function" then
        pcall(compat.syncFletcherVisual, body)
    end
    U.clearBump(body)
    BridgeGunfight.moving = false
    U.log("stowed " .. tostring(item:getType()) .. (attached and " on her" or " in her bag"))
    return true
end


function GF._.plant(body, name)
    if body == nil or name == nil then return end
    local cur = nil
    pcall(function() cur = tostring(body:getBumpType()) end)
    if cur ~= name then
        pcall(function() body:setBumpType(name) end)
    end
    BridgeGunfight.lastBump = name
end

local MOVEMENT_BUMPS = { FollowWalk = true, FollowRun = true, StartMove = true }

local function plantMaintenance(body, name)
    if body == nil or name == nil then return end
    local cur = nil
    pcall(function() cur = tostring(body:getBumpType()) end)
    if MOVEMENT_BUMPS[cur] then return end
    GF._.plant(body, name)
end

function GF._.maintenancePlant(body, name)
    local moving = false
    if BridgeMove ~= nil then
        moving = BridgeMove.moving == true or BridgeMove.steering == true
            or BridgeMove.pathing == true or BridgeMove.redMoving == true
    end
    if BridgeGunfight.reloadFleeMoving or BridgeGunfight.standoffMoving
            or moving then
        if BridgeGunfight.maintainSkip ~= name then
            BridgeGunfight.maintainSkip = name
            if BridgeMove ~= nil and type(BridgeMove.followDebug) == "function" then
                pcall(BridgeMove.followDebug, "maintenance-move", body, name)
            end
        end
        return
    end
    BridgeGunfight.maintainSkip = nil
    plantMaintenance(body, name)
end

U.clearBump = function(body)
    if body == nil then return end
    local cur = nil
    pcall(function() cur = tostring(body:getBumpType()) end)
    if cur ~= nil and string.sub(cur, 1, 3) == "NA_" then
        pcall(function() body:setBumpType("") end)
    end
    BridgeGunfight.lastBump = nil
end


function BridgeGunfight.releaseForFollow(body, why)
    if BridgeGunfight.fireUntil ~= nil or BridgeGunfight.pendingShot ~= nil then return false end
    local wasHold = BridgeGunfight.followHold == true
    GF._.clearAmmoPresence()
    BridgeGunfight.target = nil
    BridgeGunfight.blockSince = nil
    BridgeGunfight.blockSinceTarget = nil
    BridgeGunfight.aimUntil = nil
    BridgeGunfight.nextShotAt = nil
    BridgeGunfight.plantRequired = false
    BridgeGunfight.moving = false
    BridgeGunfight.standoffMoving = false
    BridgeGunfight.standoffGoalX, BridgeGunfight.standoffGoalY, BridgeGunfight.standoffGoalZ = nil, nil, nil
    BridgeGunfight.standoffStartX, BridgeGunfight.standoffStartY = nil, nil
    BridgeGunfight.standoffAt = 0
    BridgeGunfight.standoffHoldAt = 0
    BridgeGunfight.reposition = nil
    if body ~= nil and BridgeMove ~= nil and not wasHold
            and BridgeMove.pendingClimb == nil and BridgeMove.cross == nil then
        pcall(function() if BridgeMove.onPath() then BridgeMove.stopPath(body) end end)
        BridgeMove.moving = false
        BridgeMove.steering = false
        pcall(function() BridgeMove.endFollowBump(body, "") end)
    end
    BridgeGunfight.state = "idle"
    BridgeGunfight.info = "follow: " .. tostring(why)
    BridgeGunfight.followHold = true
    if not wasHold then U.vlog("follow hold on: " .. tostring(why)) end
    return true
end


function BridgeGunfight.endFollowHold()
    if BridgeGunfight.followHold then U.vlog("follow hold off") end
    BridgeGunfight.followHold = false
    GF._.clearAmmoPresence()
end


function BridgeGunfight.followTick(body)
    if body == nil then return false end
    if BridgeGunfight.reloadStage ~= nil then
        if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
        return GF._.reloadTick(body) == true
    end
    if BridgeGunfight.ammoItem ~= nil then
        if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
        return GF._.ammoOpenTick(body) == true
    end
    if BridgeGunfight.magCareStage ~= nil and BridgeGunfight.magCareMode == nil then
        local ok, busy = pcall(function() return GF._.magazineCare(body, BridgeGunfight.gun, true) == true end)
        return ok and busy == true
    end
    if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
    return false
end


function BridgeGunfight.update(body, S)
    BridgeGunfight.canMelee = false
    if body == nil then return false end
    if Bridge.body ~= nil and body ~= Bridge.body then
        BridgeGunfight.body = nil
        return false
    end
    BridgeGunfight.body = body
    if BridgeGunfight.assignedId == nil then return false end
    if BridgeGunfight.followHold then
        BridgeGunfight.canMelee = false
        BridgeGunfight.state = "idle"
        return false
    end
    local item = cachedGunItem(body)
    if item == nil then
        local gone = BridgeGunfight.gunItem
        BridgeGunfight.gunItem = nil
        BridgeGunfight.drawn = false
        if gone ~= nil then
            pcall(function()
                if body:getPrimaryHandItem() == gone then body:setPrimaryHandItem(nil) end
                if body:getSecondaryHandItem() == gone then body:setSecondaryHandItem(nil) end
                body:resetEquippedHandsModels()
            end)
            if BridgeGunfight.attached ~= nil and BridgeGunfight.attached.item == gone then
                detachGun(body)
                refresh(body)
            end
        end
        BridgeGunfight.missingSince = BridgeGunfight.missingSince or Bridge.time
        if Bridge.time - BridgeGunfight.missingSince >= 900 then
            local back = nil
            pcall(function() back = BridgeGunfight.recover(body) end)
            if back == nil then
                BridgeGunfight.unassign(body, "gun gone or broken")
            end
        end
        BridgeGunfight.canMelee = true
        BridgeGunfight.info = "gun missing"
        return false
    end
    BridgeGunfight.missingSince = nil
    if (BridgeGunfight.maxAmmo or 0) <= 0 and BridgeGunfight.gun ~= nil then
        BridgeGunfight.maxAmmo = tonumber(BridgeGunfight.gun.maxAmmo) or 0
    end
    local red = BridgeData.owner()
    if red == nil then return false end

    local mode = BridgeFight.mode()
    local allows = mode ~= nil and not mode.passive and (tonumber(mode.gunRangePct) or 0) > 0
    BridgeGunfight.modeRange = 0
    if allows and BridgeGunfight.gun ~= nil then
        BridgeGunfight.modeRange = BridgeGunRules.effectiveRange(BridgeGunfight.gun, M.aimingLevel())
            * (tonumber(mode.gunRangePct) or 0)
        if BridgeGunfight.modeRange < 1 then BridgeGunfight.modeRange = 0 end
    end

    if BridgeGunfight.gunShoveRetargetAt ~= nil
            and (Bridge.time or 0) >= BridgeGunfight.gunShoveRetargetAt
            and (BridgeFight == nil or BridgeFight.state ~= "swing") then
        BridgeGunfight.gunShoveAt = nil
        BridgeGunfight.gunShoveRetargetAt = nil
        if BridgeMelee ~= nil and type(BridgeMelee.setGunShoveSwing) == "function" then
            pcall(BridgeMelee.setGunShoveSwing, false)
        end
        BridgeGunfight.target = nil
        BridgeGunfight.aimUntil = nil
        BridgeGunfight.nextShotAt = nil
        BridgeGunfight.plantRequired = false
        BridgeGunfight.moving = false
        BridgeGunfight.state = "idle"
        BridgeGunfight.lastPick = 0
        BridgeGunfight.shovePreferred = BridgeGunfight.gunShoveTarget
        BridgeGunfight.gunShoveTarget = nil
        U.vlog("shove retarget: reacquire close")
    end
    if BridgeGunfight.gunShoveAt ~= nil then
        BridgeGunfight.gunShoveAt = nil
        if BridgeMelee ~= nil and type(BridgeMelee.setGunShoveSwing) == "function" then
            pcall(BridgeMelee.setGunShoveSwing, false)
        end
        BridgeGunfight.plantRequired = true
        BridgeGunfight.stationarySince = Bridge.time or 0
        local aim = BridgeGunRules.aimTicks(BridgeGunfight.gun, M.aimingLevel())
        BridgeGunfight.aimUntil = (Bridge.time or 0) + aim
        BridgeGunfight.nextShotAt = BridgeGunfight.aimUntil
    end

    if GF._.climbTick(body) then return true end
    local wantReloadFlee = not K.RELOAD_STANDOFF and allows == true and GF._.reloadFleeNeeded(body)
    if BridgeGunfight.reloadFlee and not wantReloadFlee then
        BridgeGunfight.reloadFlee = false
        BridgeGunfight.reloadFleeMoving = false
        BridgeGunfight.reloadFleeGoalX, BridgeGunfight.reloadFleeGoalY, BridgeGunfight.reloadFleeGoalZ = nil, nil, nil
        BridgeGunfight.reloadFleeStartX, BridgeGunfight.reloadFleeStartY = nil, nil
    end
    if wantReloadFlee and not BridgeGunfight.reloadFlee then
        BridgeGunfight.reloadFlee = true
        BridgeGunfight.reloadFleeMoving = false
        BridgeGunfight.reloadFleeGoalX, BridgeGunfight.reloadFleeGoalY, BridgeGunfight.reloadFleeGoalZ = nil, nil, nil
        BridgeGunfight.reloadFleeGoalAt = nil
        BridgeGunfight.reloadFleeGoalSource = nil
        BridgeGunfight.reloadFleeGoalPlayerX, BridgeGunfight.reloadFleeGoalPlayerY = nil, nil
        BridgeGunfight.reloadFleeGoalThreatX, BridgeGunfight.reloadFleeGoalThreatY = nil, nil
        BridgeGunfight.reloadFleeSide = 1
        BridgeGunfight.reloadFleeHoldUntil = nil
        BridgeGunfight.reloadFleeIdleAt = nil
        BridgeGunfight.reloadFleeNav = nil
        BridgeGunfight.reloadFleeFails = 0
        BridgeGunfight.standoffMoving = false
        BridgeGunfight.standoffGoalX, BridgeGunfight.standoffGoalY, BridgeGunfight.standoffGoalZ = nil, nil, nil
        BridgeGunfight.standoffStartX, BridgeGunfight.standoffStartY = nil, nil
        BridgeGunfight.standoffAt = 0
        if BridgeFight ~= nil and BridgeFight.endGunStep ~= nil then
            pcall(BridgeFight.endGunStep, body)
        end
        BridgeGunfight.target = nil
        if BridgeFight ~= nil and type(BridgeFight.handoffMelee) == "function" then
            pcall(BridgeFight.handoffMelee, body, "gun reload flee")
        end
        if BridgeLog ~= nil and BridgeLog.on() then
            U.logf("reload flee start player=%.1f speed=%.2f threat=%.1f rounds=%d ammo=%s",
                U.dist(body, red), tonumber(BridgeMove.redSpeed) or 0,
                S ~= nil and (S.standD or -1) or -1, BridgeGunfight.rounds or 0,
                tostring(BridgeGunfight.hasPrepAmmo(body)))
        end
    end
    if BridgeGunfight.reloadFlee and GF._.reloadFleeTick(body, red, mode, S) then
        return true
    end
    if BridgeGunfight.reloadStage == nil and BridgeGunfight.ammoItem == nil
            and BridgeGunfight.magCareStage == nil and GF._.fenceApproachTick(body, red, mode) then
        return true
    end

    local moving = false
    if allows then
        moving = GF._.standoffTick(body, red, mode, S) == true
    end
    BridgeGunfight.standoffMoving = moving
    if moving then BridgeGunfight.moving = true end

    if BridgeGunfight.reloadStage ~= nil then
        if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
        if U.dist(body, red) > (tonumber(mode and mode.leash) or 999) then
            GF._.cancelReload(body, "player far")
            BridgeGunfight.target = nil
            if BridgeGunfight.drawn then BridgeGunfight.stow(body) end
            BridgeGunfight.state = "idle"
            BridgeGunfight.info = "reload cancelled: player far"
            return false
        end
        if GF._.meleeThreat(body) ~= nil then
            GF._.cancelReload(body, "melee threat")
            BridgeGunfight.reloadThreatUntil = (Bridge.time or 0) + 60
            BridgeGunfight.stow(body)
            BridgeGunfight.stance = "melee"
            BridgeGunfight.meleeClearAt = nil
            BridgeGunfight.canMelee = true
            BridgeGunfight.target = nil
            BridgeGunfight.state = "idle"
            BridgeGunfight.info = "melee threat during reload"
            return false
        end
        local busy = GF._.reloadTick(body)
        if not busy and BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
        return moving == true or BridgeGunfight.reloadFlee == true
    end

    if BridgeGunfight.ammoItem ~= nil then
        if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
        local cancel = nil
        if U.dist(body, red) > (tonumber(mode and mode.leash) or 999) then
            cancel = "player far"
        elseif GF._.meleeThreat(body) ~= nil then
            cancel = "melee threat"
        end
        if cancel ~= nil then
            BridgeGunfight.ammoItem, BridgeGunfight.ammoOut, BridgeGunfight.ammoAmount = nil, nil, 0
            BridgeGunfight.ammoUntil = nil
            BridgeGunfight.ammoStageAt = nil
BridgeGunfight.ammoStageTicks = 0
BridgeGunfight.stationarySince = 0
BridgeGunfight.lastX = nil
BridgeGunfight.lastY = nil
BridgeGunfight.walkingNow = false
BridgeGunfight.plantRequired = false
BridgeGunfight.retargetUntil = nil
BridgeGunfight.lastShotTarget = nil

            BridgeGunfight.ammoCooldown = (Bridge.time or 0) + 60
            GF._.magCareEnd(body)
            if BridgeWeapon ~= nil then pcall(function() BridgeWeapon.lost = nil end) end
            if cancel == "melee threat" then
                BridgeGunfight.stow(body)
                BridgeGunfight.stance = "melee"
                BridgeGunfight.canMelee = true
            end
            BridgeGunfight.state = "idle"
            BridgeGunfight.info = "ammo open cancelled: " .. cancel
            if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
            return false
        end
        local busy = GF._.ammoOpenTick(body)
        if not busy and BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
        return moving == true or BridgeGunfight.reloadFlee == true
    end

    local idleScan = false
    if BridgeGunfight.idleScanAt == nil or (Bridge.time - BridgeGunfight.idleScanAt) >= 30 then
        idleScan = true
        BridgeGunfight.idleScanAt = Bridge.time
    end
    if idleScan and BridgeGunfight.manualEjectHoldActive(BridgeGunfight.gunItem) then idleScan = false end

    local idleItems = nil
    if idleScan and GF._.hasMagProfile(BridgeGunfight.gun)
        and BridgeData.optionOf(Bridge.store, "gunMagCare")
        and (BridgeFight == nil or BridgeFight.target == nil)
        and BridgeGunfight.state == "idle"
        and (BridgeTask == nil or not BridgeTask.active)
        and ((BridgeGunfight.maxAmmo or 0) <= 0
            or (BridgeGunfight.rounds or 0) < (BridgeGunfight.maxAmmo or 0)
            or BridgeGunfight.magCareStage ~= nil) then
        idleItems = BridgeInventoryScan.items(body)
        local _, loose = BridgeGunRules.findLooseRounds(body, BridgeGunfight.gun, 1, idleItems)
        if loose <= 0 and (BridgeGunRules.findPartialMagazine(body, BridgeGunfight.gun, idleItems) ~= nil
            or GF._.refillNeed(body, BridgeGunfight.gun, idleItems) > 0) then
            GF._.homeAmmo(body, idleItems)
            idleItems = nil
        end
    end

    local care = false
    if BridgeGunfight.magCareMode ~= nil then
        care = BridgeGunfight.magCareStage ~= nil
    elseif BridgeGunfight.magCareStage ~= nil or idleScan then
        local okCare, careVal = pcall(GF._.magazineCare, body, BridgeGunfight.gun,
            BridgeGunfight.reloadFlee == true, idleItems)
        care = okCare and careVal == true
    end
    if care then
        idleItems = nil
        if GF._.noMeleeFree() then
            BridgeGunfight.canMelee = false
            BridgeGunfight.state = "idle"
            return false
        end
        BridgeGunfight.canMelee = true
        BridgeGunfight.state = "idle"
        return false
    end

    local use = BridgeData.gunUseOf(Bridge.store)
    if use == "off" then
        if BridgeGunfight.drawn then BridgeGunfight.stow(body) end
        BridgeGunfight.stance = "melee"
        BridgeGunfight.canMelee = true
        BridgeGunfight.target = nil
        BridgeGunfight.state = "idle"
        BridgeGunfight.info = "gun use off"
        return false
    end

    if BridgeGunfight.suspended and GF._.noMeleeFree() and BridgeGunfight.hasAmmo(body)
            and BridgeGunfight.reloadSourceReady(body) then
        BridgeGunfight.suspended = false
        BridgeGunfight.noAmmoUntil = nil
        BridgeGunfight.lowSaid = false
        BridgeGunfight.magLowSaid = false
    end
    if BridgeGunfight.suspended then
        if GF._.trulyOutOfAmmo(body) then
            GF._.forceMeleeFallback(body)
            return false
        end
        if BridgeGunfight.noAmmoUntil ~= nil and Bridge.time < BridgeGunfight.noAmmoUntil then
            BridgeGunfight.canMelee = true
            BridgeGunfight.stance = "melee"
            BridgeGunfight.info = "out of ammo"
            return false
        end
        if Bridge.time < (BridgeGunfight.recheckAt or 0) then
            BridgeGunfight.canMelee = true
            BridgeGunfight.info = "out of ammo"
            return false
        end
        BridgeGunfight.recheckAt = Bridge.time + K.OOA_RECHECK
        BridgeGunfight.rounds = BridgeGunRules.roundsOf(item)
        if BridgeGunfight.rounds <= 0 and not BridgeGunfight.hasAmmo(body) then
            if GF._.startAmmoOpen(body) then return false end
            if BridgeFight.target == nil and GF._.homeAmmo(body) then return false end
            BridgeGunfight.canMelee = true
            BridgeGunfight.info = "out of ammo"
            return false
        end
        if BridgeFight.target == nil and GF._.startAmmoOpen(body) then return false end
        if BridgeFight.target == nil and GF._.homeAmmo(body) then return false end
        if BridgeGunfight.reloadSourceReady(body) then
            BridgeGunfight.suspended = false
            BridgeGunfight.lowSaid = false
            BridgeGunfight.magLowSaid = false
            U.log("ammo available, re-arming")
        else
            BridgeGunfight.canMelee = true
            BridgeGunfight.stance = "melee"
            BridgeGunfight.info = "out of ammo: no usable magazine"
            return false
        end
    end

    if not allows then
        if BridgeGunfight.drawn then BridgeGunfight.stow(body) end
        BridgeGunfight.stance = "melee"
        BridgeGunfight.canMelee = true
        BridgeGunfight.suspended = true
        BridgeGunfight.recheckAt = Bridge.time + K.OOA_RECHECK
        BridgeGunfight.target = nil
        BridgeGunfight.state = "idle"
        BridgeGunfight.info = "guns off for this mode"
        return false
    end

    if U.dist(body, red) > (tonumber(mode.leash) or 999) then
        BridgeGunfight.target = nil
        if BridgeGunfight.drawn then BridgeGunfight.stow(body) end
        BridgeGunfight.state = "idle"
        BridgeGunfight.info = "player far"
        return false
    end

    local reserve = BridgeData.ammoReserveOf(Bridge.store)
    local reserveBlocked, reserveN, reserveNeed = false, 0, 0
    if reserve ~= "free" then
        reserveN = GF._.reserveNear(body)
        reserveNeed = reserve == "conserve" and 4 or 10
        reserveBlocked = reserveN < reserveNeed




        if reserveBlocked and idleScan and BridgeGunfight.target == nil
            and (BridgeFight == nil or BridgeFight.target == nil) then
            if GF._.hasMagProfile(BridgeGunfight.gun)
                and GF._.startAmmoOpen(body) then return false end

            if GF._.idleReloadWanted(body, BridgeGunfight.gun) and not GF._.reloadBlocked(body) then
                if not BridgeGunfight.drawn then BridgeGunfight.draw(body) end
                if BridgeGunfight.drawn and GF._.startReload(body, nil, true) then return true end
            end

            if not GF._.hasMagProfile(BridgeGunfight.gun)
                and GF._.startAmmoOpen(body) then return false end
        end
    end
    if reserveBlocked then
        if BridgeGunfight.drawn then BridgeGunfight.stow(body) end
        BridgeGunfight.stance = "melee"
        BridgeGunfight.meleeClearAt = nil
        BridgeGunfight.meleeFallback = true
        BridgeGunfight.canMelee = true
        BridgeGunfight.target = nil
        BridgeGunfight.state = "idle"
        BridgeGunfight.info = string.format("ammo reserve %s: %d/%d", reserve, reserveN, reserveNeed)
        return false
    end
    BridgeGunfight.meleeFallback = false

    local gunLocked = BridgeGunfight.lastGunAt ~= nil
        and (Bridge.time or 0) - BridgeGunfight.lastGunAt < GUN.TO_MELEE
    local threat = GF._.meleeThreat(body)
    if threat ~= nil and not gunLocked then
        if BridgeGunfight.drawn then BridgeGunfight.stow(body) end
        BridgeGunfight.stance = "melee"
        BridgeGunfight.meleeClearAt = nil
        BridgeGunfight.meleeFallback = true
        BridgeGunfight.canMelee = true
        BridgeGunfight.target = nil
        BridgeGunfight.state = "idle"
        BridgeGunfight.info = "melee threat"
        return false
    end
    if (BridgeGunfight.rounds or 0) <= 0 and BridgeGunfight.hasAmmo(body)
        and BridgeGunfight.reloadSourceReady(body)
        and not GF._.reloadBlocked(body)
        and BridgeFight.state ~= "swing" then
        BridgeGunfight.stance = nil
        BridgeGunfight.meleeClearAt = nil
        BridgeGunfight.suspended = false
        BridgeGunfight.noAmmoUntil = nil
        if not BridgeGunfight.drawn then BridgeGunfight.draw(body) end
        if BridgeGunfight.drawn and GF._.startReload(body, nil, true) then return true end
    end
    if BridgeGunfight.stance == "melee" then
        if GF._.noMeleeFree() then
            BridgeGunfight.stance = nil
            BridgeGunfight.meleeFallback = false
            BridgeGunfight.meleeClearAt = nil
        elseif GF._.meleeReleaseReady(body) and GF._.swingRecoveryReady() and not gunLocked then
            BridgeGunfight.stance = nil
        else
            if BridgeGunfight.drawn then BridgeGunfight.stow(body) end
            BridgeGunfight.meleeFallback = true
            BridgeGunfight.canMelee = true
            BridgeGunfight.target = nil
            BridgeGunfight.state = "idle"
            BridgeGunfight.info = "holding melee"
            return false
        end
    end
    if not GF._.swingRecoveryReady() then
        if BridgeGunfight.drawn then BridgeGunfight.stow(body) end
        BridgeGunfight.stance = "melee"
        BridgeGunfight.meleeFallback = true
        BridgeGunfight.canMelee = true
        BridgeGunfight.target = nil
        BridgeGunfight.state = "idle"
        BridgeGunfight.info = "melee recovery"
        return false
    end

    if BridgeGunfight.target ~= nil or BridgeGunfight.drawn then Bridge.holdPos = nil end

    local hand = nil
    local okHand, handItem = pcall(body.getPrimaryHandItem, body)
    if okHand then hand = handItem end
    if hand == item then
        BridgeGunfight.drawn = true
        BridgeGunfight.meleeFallback = false
        BridgeGunfight.stance = "gun"
        if Bridge.time - (BridgeGunfight.handSyncAt or 0) >= 30 then
            BridgeGunfight.handSyncAt = Bridge.time
            pcall(body.resetEquippedHandsModels, body)
        end
    elseif BridgeGunfight.drawn then
        BridgeGunfight.draw(body)
    end

    if BridgeGunfight.fireUntil ~= nil then
        local fin = false
        local okFin, finVal = pcall(body.getVariableBoolean, body, FIRE.VAR)
        if okFin then fin = finVal == true end
        if fin or Bridge.time >= BridgeGunfight.fireUntil then
            BridgeGunfight.fireUntil = nil
            pcall(body.setVariable, body, FIRE.VAR, false)
        end
    end

    local t = BridgeGunfight.target
    local nowTick = Bridge.time or 0
    local bxNow, byNow = body:getX(), body:getY()
    local moved = 0
    if BridgeGunfight.lastX ~= nil and BridgeGunfight.lastY ~= nil then
        local dx = bxNow - BridgeGunfight.lastX
        local dy = byNow - BridgeGunfight.lastY
        moved = math.sqrt(dx * dx + dy * dy)
    end
    local moveFresh = BridgeMove ~= nil and BridgeMove.follow ~= nil
        and (BridgeMove.follow.frame == (Bridge.tick or 0)
            or BridgeMove.follow.frame == (Bridge.tick or 0) - 1)
    local locomoting = moveFresh and (BridgeMove.moving == true
        or BridgeMove.steering == true or BridgeMove.pathing == true)
    if locomoting or moved > BridgeGunRules.MOVE_EPS then
        BridgeGunfight.stationarySince = nowTick
    end
    BridgeGunfight.lastX = bxNow
    BridgeGunfight.lastY = byNow
    BridgeGunfight.walkingNow = locomoting or moved > BridgeGunRules.MOVE_EPS
    if locomoting and t ~= nil and BridgeGunfight.state ~= "backstep"
            and BridgeGunfight.standoffMoving ~= true and BridgeFight.stepOwner ~= "gun" then
        BridgeGunfight.plantRequired = true
    end
    local pick = not BridgeGunfight.reloadFlee
        and (Bridge.time - (BridgeGunfight.lastPick or 0)) >= K.RECHECK
    if t ~= nil and pick and not GF._.validTarget(t, body, red) then
        local lost = "body"
        local okType, typ = pcall(t.getType, t)
        if okType then lost = tostring(typ) end
        local line = false
        local okLine, lineClear = pcall(BridgeGunRules.fireLineClear, getCell(),
            body:getX(), body:getY(), body:getZ(), t:getX(), t:getY(), t:getZ())
        line = okLine and lineClear == true
        BridgeGunfight.lockReason = line and "lost: invalid" or "lost: line"
        U.vlog("target lost: " .. lost .. (line and "" or " (line blocked)"))
        t = nil
        BridgeGunfight.target = nil
        BridgeGunfight.blockSince = nil
        BridgeGunfight.blockSinceTarget = nil
        BridgeGunfight.state = "idle"
        BridgeGunfight.stowAt = Bridge.time + K.STOW_TICKS
    end
    if t == nil and pick then
        BridgeGunfight.lastPick = Bridge.time
        local engaged = BridgeFight ~= nil
            and (BridgeFight.state == "approach" or BridgeFight.state == "step" or BridgeFight.state == "swing")
        t = GF._.pickTarget(body, red, engaged and { requireFriendlyClear = true } or nil)
        if t ~= nil then
            BridgeGunfight.peek = nil
            if not BridgeGunfight.standoffMoving then GF._.stopForAim(body) end
            BridgeGunfight.target = t
            if BridgeGunfight.blockSinceTarget ~= t then
                BridgeGunfight.blockSince = nil
                BridgeGunfight.blockSinceTarget = nil
                BridgeGunfight.blockRetargetAt = nil
                BridgeGunfight.blockRetargetTo = nil
            end
            BridgeGunfight.lastTargetAt = Bridge.time
            BridgeGunfight.stowAt = nil
            pcall(BridgeCallout.gunEngage)
            local nowA = Bridge.time or 0
            local fx, fy = 0, 1
            local okFdx, fdx = pcall(body.getForwardDirectionX, body)
            local okFdy, fdy = pcall(body.getForwardDirectionY, body)
            if okFdx then fx = tonumber(fdx) or 0 end
            if okFdy then fy = tonumber(fdy) or 1 end
            local angle = BridgeGunRules.aimAngle(fx, fy, t:getX() - body:getX(), t:getY() - body:getY())
            local moving = BridgeGunfight.walkingNow == true
                or (nowA - (BridgeGunfight.stationarySince or 0)) <= BridgeGunRules.MOVE_WINDOW
            local turn = BridgeGunRules.turnTicks(angle)
            local plantAdd = 0
            if moving and not BridgeGunfight.standoffMoving then
                BridgeGunfight.plantRequired = true
                local plantAt = (BridgeGunfight.stationarySince or 0) + BridgeGunRules.PLANT_TICKS
                if plantAt > nowA then plantAdd = plantAt - nowA end
            end
            local retargetAdd = 0
            if BridgeGunfight.lastShotTarget ~= nil and BridgeGunfight.lastShotTarget ~= t then
                local untilT = BridgeGunfight.retargetUntil or 0
                if untilT > nowA then retargetAdd = untilT - nowA end
            end
            local start = nowA + math.max(plantAdd, turn, retargetAdd)
            local aim = BridgeGunRules.aimTicks(BridgeGunfight.gun, M.aimingLevel())
            BridgeGunfight.aimUntil = start + aim
            BridgeGunfight.nextShotAt = BridgeGunfight.aimUntil
            BridgeGunfight.state = "aim"
            local bp, bf, bc = BridgeGunfight.preferredBand(body, mode)
            U.vlog(string.format("target acquired d=%.1f aim=%d plant=%d turn=%d retarget=%d band=%.1f/%.1f/%.1f reason=%s",
                U.dist(body, t), aim, plantAdd, turn, retargetAdd, bp, bf, bc,
                tostring(BridgeGunfight.lockReason)))
        end
    end

    if t == nil then
        if Bridge.mode == "home" and BridgeGunfight.reloadStage == nil
                and BridgeGunfight.magCareStage == nil and BridgeGunfight.ammoItem == nil
                and BridgeGunfight.fireUntil == nil then
            if BridgeGunfight.drawn then BridgeGunfight.stow(body) end
            BridgeGunfight.meleeFallback = false
            BridgeGunfight.stance = "gun"
            BridgeGunfight.state = "idle"
            BridgeGunfight.info = "home: no target"
            return false
        end
        if BridgeGunfight.standoffMoving then return true end
        U.stopReposition(body)
        local gunUse = BridgeData.gunUseOf(Bridge.store)

        local f = BridgeFight.target
        local meleeHold = false
        if f ~= nil and not gunLocked and GF._.swingRecoveryReady() and gunUse ~= "off"
            and BridgeData.optionOf(Bridge.store, "gunMelee") and GF._.meleeReady(body) then
            local alive = GF._.zsAlive(f) and GF._.zsHealth(f)
            meleeHold = alive and U.dist(body, f) <= BridgeGunRules.MIN_RANGE
        end
        if meleeHold then
            if BridgeGunfight.peek ~= nil then
                BridgeGunfight.peek = nil
                if BridgeMove ~= nil then
                    BridgeMove.moving = false
                    BridgeMove.steering = false
                    if BridgeMove.onPath() then pcall(BridgeMove.stopPath, body) end
                end
            end
            if BridgeGunfight.drawn then BridgeGunfight.stow(body) end
            BridgeGunfight.stance = "melee"
            BridgeGunfight.meleeClearAt = nil
            BridgeGunfight.canMelee = true
            BridgeGunfight.target = nil
            BridgeGunfight.state = "idle"
            BridgeGunfight.info = "melee switch"
            return false
        end

        if idleScan and GF._.hasMagProfile(BridgeGunfight.gun)
            and GF._.startAmmoOpen(body, BridgeGunfight.reloadFlee == true)
            then return BridgeGunfight.reloadFlee == true end

        if idleScan and GF._.idleReloadWanted(body, BridgeGunfight.gun) and not GF._.reloadBlocked(body) then
            if not BridgeGunfight.drawn then BridgeGunfight.draw(body) end
            if BridgeGunfight.drawn and GF._.startReload(body, nil, true) then return true end
        end

        if idleScan and not GF._.hasMagProfile(BridgeGunfight.gun)
            and GF._.startAmmoOpen(body, BridgeGunfight.reloadFlee == true)
            then return BridgeGunfight.reloadFlee == true end

        if GF._.homeAmmo(body) then return BridgeGunfight.reloadFlee == true end

        local hasGunAmmo = (BridgeGunfight.rounds or 0) > 0 or BridgeGunfight.hasAmmo(body)
        if hasGunAmmo and not BridgeGunfight.reloadFlee and GF._.peekTick(body, red) then
            BridgeGunfight.canMelee = false
            BridgeGunfight.state = "peek"
            BridgeGunfight.info = "peeking for a line"
            return true
        end

        if BridgeGunfight.readyAmmo(body) then
            if not BridgeGunfight.drawn then BridgeGunfight.draw(body) end
            U.clearBump(body)
            BridgeGunfight.canMelee = false
            BridgeGunfight.stowAt = nil
            BridgeGunfight.state = "idle"
            BridgeGunfight.info = string.format("%s following rounds=%d shots=%d hits=%d",
                tostring(item:getType()), BridgeGunfight.rounds or 0, BridgeGunfight.shots, BridgeGunfight.hits)
            return BridgeGunfight.reloadFlee == true
        end

        return GF._.outOfAmmo(body)
    end

    if (BridgeGunfight.rounds or 0) <= 0 then
        if BridgeGunfight.reloadFlee then return true end
        if BridgeGunfight.hasAmmo(body) and BridgeGunfight.reloadSourceReady(body)
                and not GF._.reloadBlocked(body) then
            if not BridgeGunfight.drawn then BridgeGunfight.draw(body) end
            if BridgeGunfight.drawn and GF._.startReload(body, t, false) then return true end
            if GF._.noMeleeFree() then return true end
            BridgeGunfight.canMelee = true
            return false
        end
        if GF._.startAmmoOpen(body, BridgeGunfight.reloadFlee == true) then return false end
        return GF._.outOfAmmo(body)
    end

    pcall(body.faceLocationF, body, t:getX(), t:getY())

    local d = U.dist(body, t)
    local preferred, floor, ceiling = BridgeGunfight.preferredBand(body, mode)
    if Bridge.verbose and (Bridge.time or 0) % 30 == 0 then
        local line = false
        pcall(function()
            line = BridgeGunRules.fireLineClear(getCell(), body:getX(), body:getY(), body:getZ(),
                t:getX(), t:getY(), t:getZ()) == true
        end)
        local mv, st, pa = false, false, false
        if BridgeMove ~= nil then
            mv = BridgeMove.moving == true
            st = BridgeMove.steering == true
            pa = BridgeMove.pathing == true
        end
        U.vlog(string.format("lock state=%s d=%.1f aim=%s next=%s plant=%s ss=%s mv=%s steer=%s path=%s moved=%.3f owner=%s reload=%s rounds=%d canMelee=%s line=%s band=%.1f/%.1f/%.1f modeRange=%s reason=%s",
            tostring(BridgeGunfight.state), d, tostring(BridgeGunfight.aimUntil),
            tostring(BridgeGunfight.nextShotAt), tostring(BridgeGunfight.plantRequired),
            tostring(BridgeGunfight.stationarySince), tostring(mv), tostring(st),
            tostring(pa), moved, tostring(BridgeFight.stepOwner),
            tostring(BridgeGunfight.reloadStage), BridgeGunfight.rounds or 0,
            tostring(BridgeGunfight.canMelee), tostring(line),
            preferred, floor, ceiling, tostring(BridgeGunfight.modeRange),
            tostring(BridgeGunfight.lockReason)))
    end
    if d <= BridgeGunRules.MIN_RANGE and not gunLocked and GF._.swingRecoveryReady()
        and BridgeData.optionOf(Bridge.store, "gunMelee") and GF._.meleeReady(body) then
        local meleeReach = BridgeFight.reachable ~= nil and BridgeFight.reachable(body, t)
        if not meleeReach then
            BridgeGunfight.info = "melee switch skipped: not reachable"
        else
            if BridgeGunfight.drawn then BridgeGunfight.stow(body) end
            BridgeGunfight.canMelee = true
            BridgeGunfight.target = nil
            BridgeGunfight.state = "idle"
            BridgeGunfight.info = "melee switch"
            return false
        end
    end
    if d <= GUN.SHOVE_RANGE and BridgeFight.gunShove ~= nil then
        if BridgeFight.gunShove(body, t) then
            BridgeGunfight.standoffMoving = false
            BridgeGunfight.moving = false
            U.log(string.format("gun shove d=%.2f target=%s", d, tostring(t:getActionStateName())))
            return false
        end
    end
    if not BridgeGunfight.drawn then BridgeGunfight.draw(body) end
    local retreat = BridgeGunfight.standoffMoving == true or BridgeFight.stepOwner == "gun"
    BridgeGunfight.moving = retreat
    BridgeGunfight.state = retreat and "backstep" or "aim"

    if (BridgeGunfight.rounds or 0) <= 0 then
        if BridgeGunfight.reposition ~= nil then U.stopReposition(body) end
        BridgeGunfight.blockSince = nil
        BridgeGunfight.blockSinceTarget = nil
        BridgeGunfight.reposSide = nil
        if d < floor and retreat then
            BridgeGunfight.info = "backstep before reload"
            return true
        end
        local started = GF._.startReload(body, t, false)
        if started then return true end
        return false
    end

    local why, blocker = GF._.blockedBy(body, t)
    if why ~= nil then
        if BridgeGunfight.standoffMoving then
            if why == "player" then
                pcall(BridgeCallout.lineOfFire)
            else
                pcall(BridgeCallout.noShot)
            end
            BridgeGunfight.state = "backstep"
            BridgeGunfight.info = "hold fire: " .. why .. " (retreating)"
            return true
        end
        if why == "player" then
            pcall(BridgeCallout.lineOfFire)
        else
            pcall(BridgeCallout.noShot)
        end
        BridgeGunfight.state = "sidestep"
        if BridgeGunfight.blockAt == nil or Bridge.time - BridgeGunfight.blockAt >= 60 then
            BridgeGunfight.blockAt = Bridge.time
            U.vlog("hold fire: " .. why .. " in the line")
        end
        local moved = GF._.repositionTick(body, t, blocker)
        if moved then
            BridgeGunfight.blockSince = nil
            BridgeGunfight.blockSinceTarget = nil
        else
            BridgeGunfight.blockSince = BridgeGunfight.blockSince or Bridge.time
            BridgeGunfight.blockSinceTarget = t
            if GF._.blockedRetarget(body, red, t) then return true end
            if GF._.meleeEligible(body) and (BridgeFight.reachable == nil or BridgeFight.reachable(body, t))
                    and (Bridge.time - BridgeGunfight.blockSince) >= K.HOLD_RELEASE_TICKS then
                BridgeGunfight.state = "idle"
                BridgeGunfight.info = "yield: " .. why .. " in the line"
                if BridgeGunfight.yieldFor ~= t then
                    BridgeGunfight.yieldFor = t
                    U.vlog(string.format("line blocked %dt, yielding to follow", Bridge.time - BridgeGunfight.blockSince))
                end
                return false
            end
        end
        BridgeGunfight.info = (moved and "sidestep " or "hold fire: ") .. why
        if not moved and Bridge.time - (BridgeGunfight.blockSince or Bridge.time) > 300 then
            U.vlog("gave up: " .. why .. " in the line for 5 s")
            BridgeGunfight.target = nil
            BridgeGunfight.stowAt = Bridge.time + K.STOW_TICKS
            BridgeGunfight.blockSince = nil
            BridgeGunfight.blockSinceTarget = nil
            BridgeGunfight.reposSide = nil
        end
        return true
    end
    if BridgeGunfight.reposition ~= nil then U.stopReposition(body) end
    BridgeGunfight.blockSince = nil
    BridgeGunfight.blockSinceTarget = nil
    BridgeGunfight.reposSide = nil

    if BridgeGunfight.fireUntil == nil then
        local kind = BridgeGunfight.gun.kind or "Handgun"
        if GF._.isBowGun(BridgeGunfight.gun) then
            GF._.plant(body, retreat and "NA_BackstepBow" or "NA_AimBow")
        else
            GF._.plant(body, (retreat and "NA_Backstep" or "NA_Aim") .. kind)
        end
    end

    local readyAt = BridgeGunfight.aimUntil or 0
    local plantHold = false
    if BridgeGunfight.plantRequired and BridgeGunfight.state ~= "backstep" then
        local plantAt = (BridgeGunfight.stationarySince or 0) + BridgeGunRules.PLANT_TICKS
        plantHold = Bridge.time < plantAt
        if Bridge.time < plantAt then
            local leashMode = BridgeData.COMBAT[BridgeData.combatOf(Bridge.store)] or BridgeData.COMBAT.bodyguard
            local leash = tonumber(leashMode.leash) or 999
            if U.dist(red, body) > leash then
                BridgeGunfight.target = nil
                BridgeGunfight.blockSince = nil
                BridgeGunfight.blockSinceTarget = nil
                BridgeGunfight.state = "idle"
                BridgeGunfight.stowAt = Bridge.time + K.STOW_TICKS
                BridgeGunfight.plantRequired = false
                U.vlog("plant abort: player beyond leash")
                return true
            end
        end
        if plantAt > readyAt then readyAt = plantAt end
    end
    if Bridge.time < readyAt then
        if plantHold and BridgeGunfight.plantHoldLogged ~= true then
            BridgeGunfight.plantHoldLogged = true
            U.vlog(string.format("plant hold d=%.1f in=%d ss=%s mv=%s steer=%s path=%s",
                d, math.max(0, readyAt - Bridge.time), tostring(BridgeGunfight.stationarySince),
                tostring(BridgeMove ~= nil and BridgeMove.moving),
                tostring(BridgeMove ~= nil and BridgeMove.steering),
                tostring(BridgeMove ~= nil and BridgeMove.pathing)))
        end
        BridgeGunfight.info = string.format("%s aiming d=%.1f in %d", tostring(item:getType()), d,
            math.max(0, readyAt - Bridge.time))
        return true
    end
    BridgeGunfight.plantHoldLogged = false
    if Bridge.time < (BridgeGunfight.nextShotAt or 0) then
        BridgeGunfight.info = string.format("%s ready d=%.1f in %d", tostring(item:getType()), d,
            math.max(0, (BridgeGunfight.nextShotAt or 0) - Bridge.time))
        return true
    end

    local nowT = Bridge.time
    local cachedLine = BridgeGunfight.lineTarget == t
        and BridgeGunfight.lineAt ~= nil
        and nowT - BridgeGunfight.lineAt < 6
    local clear = false
    if cachedLine then
        clear = BridgeGunfight.lineOk == true
    else
        local okLine, lineClear = pcall(BridgeGunRules.fireLineClear, getCell(),
            body:getX(), body:getY(), body:getZ(), t:getX(), t:getY(), t:getZ())
        clear = okLine and lineClear == true
        BridgeGunfight.lineTarget, BridgeGunfight.lineAt, BridgeGunfight.lineOk = t, nowT, clear
    end
    if not clear then
        BridgeGunfight.info = "hold fire: no line"
        return true
    end

    if not BridgeGunRules.valid(item) then
        BridgeGunfight.canMelee = true
        BridgeGunfight.unassign(body, "gun became unusable")
        return false
    end

    if BridgeGunfight.reloadStage ~= nil then return true end
    if d > (BridgeGunfight.modeRange or 0) + 0.9 then
        BridgeGunfight.info = "out of mode range"
        return true
    end

    GF._.fire(body)
    return true
end


function BridgeGunfight.setSneakHold(value)
    local n = tonumber(value)
    if n == nil then return "sneakhold " .. tostring(BridgeGunfight.standHoldTicks) end
    BridgeGunfight.standHoldTicks = math.max(0, math.floor(n))
    return "sneakhold " .. tostring(BridgeGunfight.standHoldTicks)
end


function BridgeGunfight.tick()
    local busy = BridgeGunfight.reloadStage ~= nil or BridgeGunfight.magCareStage ~= nil
    if not busy
        and Bridge ~= nil and type(Bridge.companionUpdateDue) == "function"
        and not Bridge.companionUpdateDue(BridgeGunfight, "gunCapNext", 2) then
        return
    end
    local now = (Bridge ~= nil and Bridge.time) or 0
    if BridgeGunfight.body ~= nil then
        local compat = rawget(_G, "BridgeBowCompat")
        if compat ~= nil and type(compat.syncFletcherVisual) == "function" then
            pcall(compat.syncFletcherVisual, BridgeGunfight.body, BridgeGunfight.gunItem)
        end
    end
    if BridgeGunfight.magCareStage ~= nil and BridgeGunfight.magCareMode ~= nil then
        local mb = BridgeGunfight.magCareBody or BridgeGunfight.body
        if mb ~= nil then pcall(function() GF._.advanceMagCare(mb, BridgeGunfight.magCareDesc or BridgeGunfight.gun) end) end
    end
    if BridgeGunfight.ejectOnly and BridgeGunfight.reloadStage ~= nil and BridgeGunfight.body ~= nil then
        pcall(function() GF._.reloadTick(BridgeGunfight.body) end)
    end
    local flashes = BridgeGunfight.flashes
    for i = #flashes, 1, -1 do
        local f = flashes[i]
        if f == nil or now >= (f.untilT or 0) then
            if f ~= nil then
                pcall(function() if f.src ~= nil then f.src:setActive(false) end end)
                pcall(function() if f.cell ~= nil and f.src ~= nil then f.cell:removeLamppost(f.src) end end)
            end
            table.remove(flashes, i)
        end
    end
    local bumps = BridgeGunfight.bumps
    for i = #bumps, 1, -1 do
        local b = bumps[i]
        if b == nil or now >= (b.untilT or 0) then
            if b ~= nil and b.body ~= nil then
                local cur = nil
                pcall(function() cur = tostring(b.body:getBumpType()) end)
                if cur ~= nil and string.sub(cur, 1, 6) == "NA_Fir" then
                    pcall(function() b.body:setBumpType(b.name) end)
                end
            end
            table.remove(bumps, i)
        end
    end
    local p = BridgeGunfight.pendingShot
    if p ~= nil and now - (p.at or now) > K.PENDING_TICKS then
        BridgeGunfight.pendingShot = nil
        U.log("shot request timed out, no server answer")
        BridgeGunfight.info = "shot timeout"
    end
end


function BridgeGunfight.reset()
    if Bridge ~= nil and Bridge.mp and (BridgeGunfight.assignedId ~= nil or BridgeGunfight.reloadStage ~= nil) then
        pcall(function() GF._.tellReload("cancel", {}) end)
    end
    if BridgeGunfight.ammoItem ~= nil then
        pcall(function() GF._.magCareEnd(BridgeGunfight.body) end)
    end
    if BridgeGunfight.magCareStage ~= nil then
        pcall(function() GF._.magCareEnd(BridgeGunfight.body) end)
    end
    if Bridge ~= nil and Bridge.body ~= nil then pcall(function() U.clearBump(Bridge.body) end) end
    local keepRounds = 0
    if BridgeGunfight.gunItem ~= nil then
        pcall(function() keepRounds = BridgeGunRules.roundsOf(BridgeGunfight.gunItem) end)
    end
    if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
    if Bridge.body ~= nil and BridgeGunfight.reposition ~= nil then
        pcall(function() U.stopReposition(Bridge.body) end)
    end
    BridgeGunfight.reposition = nil
    BridgeGunfight.reposSide = nil
    for _, f in ipairs(BridgeGunfight.flashes or {}) do
        pcall(function() if f.src ~= nil then f.src:setActive(false) end end)
        pcall(function() if f.cell ~= nil and f.src ~= nil then f.cell:removeLamppost(f.src) end end)
    end
    BridgeGunfight.flashes = {}
    BridgeGunfight.bumps = {}
    BridgeGunfight.target = nil
    BridgeGunfight.state = "idle"
    BridgeGunfight.drawn = false
    if Bridge.body ~= nil then
        pcall(function() detachGun(Bridge.body) end)
        local gi = BridgeGunfight.gunItem
        if gi ~= nil then
            pcall(function() if Bridge.body:isAttachedItem(gi) then Bridge.body:removeAttachedItem(gi) end end)
            pcall(function()
                if gi.setAttachedToModel ~= nil then gi:setAttachedToModel(nil) end
                if gi.setAttachedSlotType ~= nil then gi:setAttachedSlotType(nil) end
                if gi.setAttachedSlot ~= nil then gi:setAttachedSlot(-1) end
            end)
        end
    end
    BridgeGunfight.attached = nil
    BridgeGunfight.aimUntil = nil
    BridgeGunfight.nextShotAt = nil
    BridgeGunfight.stowAt = nil
    BridgeGunfight.lastPick = 0
    BridgeGunfight.idleScanAt = nil
    BridgeGunfight.lineTarget = nil
    BridgeGunfight.lineAt = nil
    BridgeGunfight.lineOk = nil
    BridgeGunfight.fireUntil = nil
    BridgeGunfight.lastBump = nil
    BridgeGunfight.pendingShot = nil
    BridgeGunfight.moving = false
    BridgeGunfight.standoffMoving = false
    BridgeGunfight.standoffGoalX, BridgeGunfight.standoffGoalY, BridgeGunfight.standoffGoalZ = nil, nil, nil
    BridgeGunfight.standoffAt = 0
    BridgeGunfight.standoffStuckAt = 0
    BridgeGunfight.standoffStartX, BridgeGunfight.standoffStartY = nil, nil
    BridgeGunfight.standoffSide = 1
    BridgeGunfight.standoffFlips = 0
    BridgeGunfight.standoffHoldAt = 0
    BridgeGunfight.scan = nil
    BridgeGunfight.gunShoveAt = nil
    BridgeGunfight.reloadFlee = false
    BridgeGunfight.reloadFleeMoving = false
    BridgeGunfight.reloadFleeGoalX, BridgeGunfight.reloadFleeGoalY, BridgeGunfight.reloadFleeGoalZ = nil, nil, nil
    BridgeGunfight.reloadFleeAt = 0
    BridgeGunfight.reloadFleeStuckAt = 0
    BridgeGunfight.reloadFleeStartX, BridgeGunfight.reloadFleeStartY = nil, nil
    BridgeGunfight.reloadFleeFails = 0
    BridgeGunfight.stationarySince = 0
    BridgeGunfight.lastX = nil
    BridgeGunfight.lastY = nil
    BridgeGunfight.walkingNow = false
    BridgeGunfight.plantRequired = false
    BridgeGunfight.retargetUntil = nil
    BridgeGunfight.lastShotTarget = nil
    BridgeGunfight.blockAt = nil
    BridgeGunfight.blockSince = nil
    BridgeGunfight.blockSinceTarget = nil
    BridgeGunfight.blockRetargetAt = nil
    BridgeGunfight.blockRetargetTo = nil
    BridgeGunfight.holdReleasedFor = nil
    BridgeGunfight.yieldFor = nil
    BridgeGunfight.missingSince = nil
    BridgeGunfight.friendlies = nil
    BridgeGunfight.friendliesAt = nil
    BridgeGunfight.friendliesRadius = nil
    BridgeGunfight.gunItemAt = nil
    BridgeGunfight.needAmmo = nil
    BridgeGunfight.needAmmoAt = nil
    BridgeGunfight.needRounds = nil
    BridgeGunfight.hasAmmoAt = nil
    BridgeGunfight.hasAmmoValue = nil
    BridgeGunfight.lowCheckAt = nil
    BridgeGunfight.handSyncAt = nil
    BridgeGunfight.sideAt = nil
    BridgeGunfight.rounds = 0
    BridgeGunfight.maxAmmo = 0
    BridgeGunfight.reloadStage = nil
    BridgeGunfight.reloadUntil = nil
    BridgeGunfight.reloadStageAt = nil
    BridgeGunfight.reloadStageTicks = 0
    BridgeGunfight.reloadFamily = nil
    BridgeGunfight.reloadRoundsLeft = 0
    BridgeGunfight.reloadNeed = 0
    BridgeGunfight.reloadVirtual = false
    BridgeGunfight.reloadSavedRounds = 0
    BridgeGunfight.reloadBaseRounds = 0
    BridgeGunfight.reloadMagId = nil
    BridgeGunfight.reloadCancel = false
    BridgeGunfight.reloadTotal = 0
    BridgeGunfight.reloadStartedAt = nil
    BridgeGunfight.reloadDoneAt = nil
    BridgeGunfight.suspended = false
    BridgeGunfight.recheckAt = nil
    BridgeGunfight.lowSaid = false
    BridgeGunfight.magLowSaid = false
    BridgeGunfight.modeRange = 0
    BridgeGunfight.canMelee = false
    BridgeGunfight.meleeFallback = false
    BridgeGunfight.stance = nil
    BridgeGunfight.lastGunAt = nil
    BridgeGunfight.meleeClearAt = nil
    BridgeGunfight.reloadClientAmmo = false
    BridgeGunfight.reloadTaken = 0
    BridgeGunfight.noAmmoUntil = nil
    BridgeGunfight.reloadMissingCount = 0
BridgeGunfight.reserveAt = nil
BridgeGunfight.reserveN = 0
    BridgeGunfight.ammoItem = nil
    BridgeGunfight.ammoOut = nil
    BridgeGunfight.ammoAmount = 0
    BridgeGunfight.ammoUntil = nil
    BridgeGunfight.ammoStageAt = nil
    BridgeGunfight.ammoStageTicks = 0
    BridgeGunfight.ammoCooldown = nil
    BridgeGunfight.reloadThreatUntil = nil
    BridgeGunfight.peek = nil
    BridgeGunfight.peekCooldown = nil
    BridgeGunfight.homeAmmoAt = nil
    BridgeGunfight.ammoBorrow = nil
    BridgeGunfight.magCareStage = nil
    BridgeGunfight.magCareUntil = nil
    BridgeGunfight.magCareStageAt = nil
    BridgeGunfight.magCareStageTicks = 0
    BridgeGunfight.magCareMagId = nil
    BridgeGunfight.magCareMag = nil
    BridgeGunfight.magCareMode = nil
    BridgeGunfight.magCareDesc = nil
    BridgeGunfight.magCareBody = nil
    BridgeGunfight.magCareAt = nil
    BridgeGunfight.magCareHand1 = nil
    BridgeGunfight.magCareHand2 = nil
    BridgeGunfight.magCareBoxAt = nil
    BridgeGunfight.magCareBoxTicks = 0
    BridgeGunfight.ejectOnly = false
    BridgeGunfight.ejectItemId = nil
    BridgeGunfight.ejectItem = nil
    BridgeGunfight.ejectDesc = nil
    BridgeGunfight.ejectFamily = nil
    BridgeGunfight.ejectApplied = false
    BridgeGunfight.ejectPerRound = false
    BridgeGunfight.ejectRoundsLeft = 0
    BridgeGunfight.ejectRoundTicks = nil
    BridgeGunfight.manualEjectHold = false
    BridgeGunfight.manualEjectGunId = nil
    BridgeGunfight.manualEjectMagId = nil
    BridgeGunfight.manualEjectAt = nil
    BridgeGunfight.body = nil
end


Events.OnTick.Add(function() pcall(BridgeGunfight.tick) end)

U.log("loaded")





