BridgeGunfight = BridgeGunfight or {}

local GUN = {}
local RELOAD = {}
local PEEK = {}
local MELEE = {}
local FIRE = {}

local function hasMagProfile(gun)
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

local function magCareProgress()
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

local function lineClearFor(cell, body, z)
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


local function clearNeedCache()
    BridgeGunfight.needAmmo = nil
    BridgeGunfight.needAmmoAt = nil
    BridgeGunfight.needRounds = nil
end


local M = {}
M.meleeCache = nil
M.reloadReadyCache = {}

local function clearAmmoPresence()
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
    clearAmmoPresence()
    BridgeGunfight.hasAmmoAt = nil
    BridgeGunfight.hasAmmoValue = nil
    BridgeGunfight.needAmmo = nil
    BridgeGunfight.needAmmoAt = nil
    BridgeGunfight.needRounds = nil
end


local function presenceTtl()
    if BridgePerf ~= nil and type(BridgePerf.age) == "function" then
        return BridgePerf.age("ammoPresence", 3)
    end
    return 1
end

local function presenceRead(field, body, force, items)
    local c = BridgeGunfight[field]
    if c == nil then return nil end
    local now = Bridge.time or 0
    local age = now - (tonumber(c.tick) or now)
    if age < 0 or age >= presenceTtl() then return nil end
    if c.body ~= body then return nil end
    if c.rounds ~= (BridgeGunfight.rounds or 0) then return nil end
    if c.item ~= BridgeGunfight.gunItem then return nil end
    if c.force ~= force then return nil end
    if c.items ~= items then return nil end
    return c.value
end


local function presenceWrite(field, body, force, items, value)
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
    clearNeedCache()
    clearAmmoPresence()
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
    clearAmmoPresence()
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

function BridgeGunfight.hasAmmo(body, forceMagPrep, items)
    body = body or BridgeGunfight.body
    local gun = BridgeGunfight.gun
    if body == nil or gun == nil then return false end
    local force = forceMagPrep == true
    local cached = presenceRead("ammoPresence", body, force, items)
    if cached ~= nil then return cached end
    local list = items or BridgeGunRules.itemsOf(body)
    local result = false
    if BridgeGunRules.hasReloadSource(body, gun, list) then
        result = true
    elseif hasMagProfile(gun)
            and (force or BridgeData.optionOf(Bridge.store, "gunMagCare")) then
        local magazine = BridgeGunRules.findPartialMagazine(body, gun, list)
        if magazine == nil and BridgeGunfight.gunItem ~= nil then
            local inserted = false
            pcall(function() inserted = BridgeGunfight.gunItem:isContainsClip() == true end)
            if inserted then magazine = BridgeGunfight.gunItem end
        end
        if magazine ~= nil then
            local _, loose = BridgeGunRules.findLooseRounds(body, gun, 1, list)
            if loose > 0 then
                result = true
            elseif BridgeGunRules.findAmmoBox(body, gun, list) ~= nil then
                result = true
            end
        end
    end
    presenceWrite("ammoPresence", body, force, items, result)
    return result
end


function BridgeGunfight.hasPrepAmmo(body, items)
    body = body or BridgeGunfight.body
    local gun = BridgeGunfight.gun
    if body == nil or gun == nil then return false end
    local cached = presenceRead("prepPresence", body, false, items)
    if cached ~= nil then return cached end
    local list = items or BridgeGunRules.itemsOf(body)
    local result = false
    if BridgeGunRules.hasReloadSource(body, gun, list) then
        result = true
    elseif not hasMagProfile(gun) then
        local _, loose = BridgeGunRules.findLooseRounds(body, gun, 1, list)
        if loose > 0 then
            result = true
        elseif BridgeGunRules.findAmmoBox(body, gun, list) ~= nil then
            result = true
        end
    else
        local _, loose = BridgeGunRules.findLooseRounds(body, gun, 1, list)
        result = (tonumber(loose) or 0) > 0
            or BridgeGunRules.findAmmoBox(body, gun, list) ~= nil
    end
    presenceWrite("prepPresence", body, false, items, result)
    return result
end

function BridgeGunfight.recoveringAmmo(body)
    if BridgeGunfight.suspended ~= true then return false end
    if (BridgeGunfight.rounds or 0) > 0 then return false end
    if (BridgeGunfight.recheckAt or 0) - (Bridge.time or 0) > K.OOA_RECHECK then return false end
    if BridgeGunfight.ammoItem ~= nil then return true end
    local gun = BridgeGunfight.gun
    if body == nil or gun == nil then return false end
    local mode = nil
    if BridgeFight ~= nil and type(BridgeFight.mode) == "function" then
        local ok, value = pcall(BridgeFight.mode)
        if ok then mode = value end
    end
    if mode == nil or mode.passive or (tonumber(mode.gunRangePct) or 0) <= 0 then return false end
    if hasMagProfile(gun) and not BridgeData.optionOf(Bridge.store, "gunMagCare") then return false end
    return BridgeGunfight.hasPrepAmmo(body) == true
end

function BridgeGunfight.reloadSourceReady(body)
    local gun = BridgeGunfight.gun
    if gun == nil then return false end
    local items = BridgeGunRules.itemsOf(body)
    local now = Bridge.time or 0
    local c = M.reloadReadyCache
    if c ~= nil and c.body == body and c.gunItem == BridgeGunfight.gunItem
            and c.rounds == (BridgeGunfight.rounds or 0) and c.items == items
            and c.at ~= nil and now - c.at < presenceTtl() then
        return c.value
    end
    local magazine, count = BridgeGunRules.findLoadedMagazine(body, gun, items)
    local result = magazine ~= nil and (tonumber(count) or 0) > 0
    if not result and gun.magazineType == nil then
        local _, loose = BridgeGunRules.findLooseRounds(body, gun, 1, items)
        result = (tonumber(loose) or 0) > 0
    end
    M.reloadReadyCache.body = body
    M.reloadReadyCache.gunItem = BridgeGunfight.gunItem
    M.reloadReadyCache.rounds = BridgeGunfight.rounds or 0
    M.reloadReadyCache.items = items
    M.reloadReadyCache.at = now
    M.reloadReadyCache.value = result
    return result
end

function BridgeGunfight.readyAmmo(body)
    return (BridgeGunfight.rounds or 0) > 0 or BridgeGunfight.hasAmmo(body)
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


local function tellServer(gunType, gunId, gunRounds)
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
        tellServer(BridgeGunfight.gun.fullType, BridgeGunfight.assignedId, BridgeGunfight.rounds)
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
    tellServer(BridgeGunfight.gun.fullType, BridgeGunfight.assignedId, BridgeGunfight.rounds)
    U.log("assigned primary gun " .. BridgeGunRules.summary(BridgeGunfight.gun))
    logGunState("gun state at assign", body)
    return true
end


function BridgeGunfight.unassign(body, reason)
    if BridgeGunfight.assignedId == nil then return false end
    local item = BridgeGunfight.gunItem
    if BridgeGunfight.drawn then pcall(function() BridgeGunfight.stow(body) end) end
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
    tellServer("", nil)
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
    U.clearBump(body)
    BridgeGunfight.moving = false
    U.log("stowed " .. tostring(item:getType()) .. (attached and " on her" or " in her bag"))
    return true
end


local function plant(body, name)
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
    plant(body, name)
end

local function maintenancePlant(body, name)
    local moving = false
    if BridgeMove ~= nil then
        moving = BridgeMove.moving == true or BridgeMove.steering == true
            or BridgeMove.pathing == true or BridgeMove.redMoving == true
    end
    if BridgeGunfight.reloadFleeMoving or BridgeGunfight.standoffMoving
            or (Bridge ~= nil and Bridge.follow) or moving then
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


function U.companionBody(z)
    if BridgeZScan ~= nil and type(BridgeZScan.isCompanion) == "function" then
        local ok, v = pcall(BridgeZScan.isCompanion, z)
        if ok then return v == true end
    end
    local ok, v = pcall(z.getVariableBoolean, z, "NotAloneBody")
    return ok and v == true
end

local function zsAlive(z)
    if z == nil then return false end
    if BridgeZScan ~= nil and type(BridgeZScan.isAlive) == "function" then
        return BridgeZScan.isAlive(z) == true
    end
    local ok, v = pcall(z.isAlive, z)
    return ok and v == true
end

local function zsHealth(z)
    if z == nil then return false end
    if BridgeZScan ~= nil and type(BridgeZScan.healthUp) == "function" then
        return BridgeZScan.healthUp(z) == true
    end
    local ok, v = pcall(z.getHealth, z)
    return ok and type(v) == "number" and v > 0
end

local function zsRisen(z, red)
    if z == nil or red == nil then return false end
    if BridgeZScan ~= nil and type(BridgeZScan.isOwnerRisen) == "function" then
        return BridgeZScan.isOwnerRisen(z, red) == true
    end
    if BridgeFight ~= nil and type(BridgeFight.ownerRisen) == "function" then
        return BridgeFight.ownerRisen(z, red) == true
    end
    return false
end

local function zsHarmless(z)
    if z == nil then return false end
    if BridgeZScan ~= nil and type(BridgeZScan.isHarmless) == "function" then
        return BridgeZScan.isHarmless(z) == true
    end
    return BridgeData.harmless(z) == true
end

M.speedAt = setmetatable({}, { __mode = "k" })
M.speedVal = setmetatable({}, { __mode = "k" })

local function speedScoreOf(z)
    if z == nil or BridgeFight == nil or type(BridgeFight.speedScore) ~= "function" then return 0 end
    local tick = Bridge.time or 0
    if M.speedAt[z] == tick then return M.speedVal[z] or 0 end
    local v = BridgeFight.speedScore(z) or 0
    M.speedAt[z] = tick
    M.speedVal[z] = v
    return v
end


local function nightRange(base, body)
    if BridgeSight ~= nil and type(BridgeSight.range) == "function" then
        return BridgeSight.range(base, body)
    end
    return base
end

local function nightRelease(base, body)
    if BridgeSight ~= nil and type(BridgeSight.releaseRange) == "function" then
        return BridgeSight.releaseRange(base, body)
    end
    return base
end

local function targetOk(z, body, red)
    if z == nil or body == nil or z == body then return false end
    if Bridge.body ~= nil and z == Bridge.body then return false end
    if BridgeKnoxNpc ~= nil and BridgeKnoxNpc.isNpc(z) then
        return BridgeKnoxNpc.allowGunTarget(z, red)
    end
    if U.companionBody(z) then return false end
    if not BridgeGunRules.foreignGunAllowed(z, BridgeData.foreignPeaceful)
        and not (BridgeBandits ~= nil and BridgeBandits.hostileTarget(z)) then
        return false
    end
    if instanceof(z, "IsoAnimal") then
        if BridgeAnimals == nil or BridgeAnimals.wanted ~= true or not BridgeAnimals.hostile(z) then return false end
        local ok, alive = pcall(function() return z:isAlive() and z:getHealth() > 0 end)
        return ok and alive
    end
    local okKill, killDone = pcall(z.isOnKillDone, z)
    if not (okKill and zsAlive(z) and zsHealth(z) and not (killDone == true)) then return false end
    if zsHarmless(z) then return false end
    if zsRisen(z, red) then return false end
    return true
end


local function validTarget(z, body, red)
    if BridgeGunfight.gun == nil then return false end
    if not targetOk(z, body, red) then return false end
    if math.abs(z:getZ() - body:getZ()) >= 0.8 then return false end
    local range = nightRelease(BridgeGunfight.modeRange or BridgeGunfight.gun.range, body)
    if range <= 0 or U.dist(body, z) > range + 0.9 then return false end
    local cell = getCell()
    local nowT = Bridge.time or 0
    local cached = BridgeGunfight.lineTarget == z
        and BridgeGunfight.lineAt ~= nil
        and nowT - BridgeGunfight.lineAt < 6
    local clear = false
    if cached then
        clear = BridgeGunfight.lineOk == true
    else
        pcall(function()
            clear = BridgeGunRules.fireLineClear(cell, body:getX(), body:getY(), body:getZ(),
                z:getX(), z:getY(), z:getZ()) == true
        end)
        BridgeGunfight.lineTarget, BridgeGunfight.lineAt, BridgeGunfight.lineOk = z, nowT, clear
    end
    if not clear then return false end
    if not BridgeGunRules.targetVisible(body, red, z) then return false end
    return true
end
BridgeGunfight.validTarget = validTarget


function BridgeGunfight.closeQuarters(body)
    if body == nil then return false end
    local inside = false
    pcall(function()
        local sq = body:getCurrentSquare()
        inside = sq ~= nil and sq:getBuilding() ~= nil
    end)
    return inside
end


function BridgeGunfight.preferredBand(body, mode)
    local gun = BridgeGunfight.gun
    if gun == nil then return 0, 0, 0 end
    local base = 0
    if BridgeGunfight.gunItem ~= nil then
        local ok, r = pcall(BridgeGunRules.range, BridgeGunfight.gunItem)
        if ok then base = tonumber(r) or 0 end
    end
    if base <= 0 then base = tonumber(gun.range) or 0 end
    if base <= 0 then return 0, 0, 0 end
    local modeRange = tonumber(BridgeGunfight.modeRange) or 0
    local preferred = 0
    local pellet = (tonumber(gun.projectileCount) or 1) > 1
    if pellet then
        preferred = U.clamp(base * 0.5, GUN.PELLET_MIN, GUN.PELLET_MAX)
    elseif BridgeGunfight.closeQuarters(body) then
        preferred = U.clamp(base * 0.5, GUN.CQ_MIN, GUN.CQ_MAX)
    else
        preferred = U.clamp(base * GUN.PREF_FACTOR, GUN.PREF_MIN, GUN.PREF_MAX)
    end
    if modeRange > 0 then
        local cap = modeRange * GUN.MODE_RANGE_CAP
        if preferred > cap then preferred = cap end
    end
    if preferred < GUN.PREF_FLOOR then preferred = GUN.PREF_FLOOR end
    local floor = preferred * GUN.BAND_FLOOR
    local ceiling = math.max(preferred * GUN.BAND_CEILING, modeRange > 0 and modeRange or base)
    return preferred, floor, ceiling
end


function BridgeGunfight.retreatDistance(preferred, floor)
    local p = tonumber(preferred) or 0
    local f = tonumber(floor) or 0
    return math.min(f, math.max(GUN.RETREAT_MIN, p * GUN.RETREAT_FACTOR))
end


function BridgeGunfight.holdBand(body)
    if body == nil then return false end
    if BridgeGunfight.reloadFlee or BridgeGunfight.followHold then return false end
    if BridgeGunfight.stance == "melee" then return false end
    if not (BridgeGunfight.drawn == true or BridgeGunfight.target ~= nil) then return false end
    local t = BridgeGunfight.target
    if t == nil then return false end
    local red = BridgeData.owner()
    if red == nil then return false end
    if not targetOk(t, body, red) then return false end
    local mode = nil
    if BridgeFight ~= nil and type(BridgeFight.mode) == "function" then
        pcall(function() mode = BridgeFight.mode() end)
    end
    local _, _, ceiling = BridgeGunfight.preferredBand(body, mode)
    if ceiling <= 0 then return false end
    if U.dist(body, t) > ceiling then return false end
    if BridgeGunfight.blockSinceTarget ~= t or BridgeGunfight.blockSince == nil then return true end
    if (Bridge.time or 0) - BridgeGunfight.blockSince < K.HOLD_RELEASE_TICKS then return true end
    if BridgeGunfight.reposition ~= nil or BridgeGunfight.standoffMoving == true
            or BridgeGunfight.fireUntil ~= nil or BridgeGunfight.pendingShot ~= nil then
        return true
    end
    if BridgeGunfight.holdReleasedFor ~= t then
        BridgeGunfight.holdReleasedFor = t
        U.vlog(string.format("hold band released: blocked %dt", (Bridge.time or 0) - BridgeGunfight.blockSince))
    end
    return false
end


GUN.AWARE_CLOSE = 4.0
GUN.ARC_HALF = math.pi / 2 + 0.05


function BridgeGunfight.facingOf(body)
    local fx, fy = nil, nil
    pcall(function()
        fx = tonumber(body:getForwardDirectionX())
        fy = tonumber(body:getForwardDirectionY())
    end)
    if fx == nil or fy == nil then return nil, nil end
    if math.sqrt(fx * fx + fy * fy) < 0.001 then return nil, nil end
    return fx, fy
end


function BridgeGunfight.inGunArc(fx, fy, bx, by, z, dSelf, zx, zy)
    if dSelf <= GUN.AWARE_CLOSE then return true end
    if fx == nil or fy == nil then return true end
    local tx, ty = zx, zy
    if tx == nil or ty == nil then
        tx, ty = z:getX(), z:getY()
    end
    local angle = BridgeGunRules.aimAngle(fx, fy, tx - bx, ty - by)
    return angle <= GUN.ARC_HALF
end


M.pickState = { cands = {}, entries = {}, n = 0,
    near = { tick = nil, body = nil, radius = -1, list = nil } }

M.pickState.nearForGun = function(body, radius, tag)
    local tick = Bridge.tick or 0
    local c = M.pickState.near
    if c.tick == tick and c.body == body and c.radius == radius and c.list ~= nil then return c.list end
    local list = nil
    if BridgeZS ~= nil then list = BridgeZS.near(body:getX(), body:getY(), radius, { tag = tag }) end
    if list == nil then list = getCell():getZombieList() end
    c.tick, c.body, c.radius, c.list = tick, body, radius, list
    return list
end

local function pickTarget(body, red, opts)
    local range = nightRange(BridgeGunfight.modeRange or (BridgeGunfight.gun and BridgeGunfight.gun.range) or 0, body)
    if range <= 0 then return nil end
    local cell = getCell()
    if cell == nil then return nil end
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local rx, ry = red:getX(), red:getY()
    local fx, fy = BridgeGunfight.facingOf(body)
    local range2 = range * range
    local list = M.pickState.nearForGun(body, range + 1.0, "gun.pick")
    local friends = U.friendlies(body)
    local cands = M.pickState.cands
    local cn = 0
    local function addCandidate(z, dSelf, bonus, dRed)
        if opts ~= nil and opts.exclude ~= nil and z == opts.exclude then return end
        cn = cn + 1
        local entry = M.pickState.entries[cn]
        if entry == nil then entry = {} M.pickState.entries[cn] = entry end
        entry.z, entry.d, entry.bonus = z, dSelf, bonus
        entry.blocked = BridgeGunRules.friendlyInLine(body, z, friends)
        entry.score = dRed + dSelf * 0.01 + bonus
            + (entry.blocked ~= nil and K.CLEAR_PENALTY or 0)
        cands[cn] = entry
    end
    local listSize = list:size()
    for i = 0, listSize - 1 do
        local z = list:get(i)
        if z ~= nil then
            local zz = z:getZ()
            if math.abs(zz - bz) < 0.8 then
                local zx, zy = z:getX(), z:getY()
                local dx, dy = zx - bx, zy - by
                local d2 = dx * dx + dy * dy
                if d2 <= range2 then
                    local dSelf = math.sqrt(d2)
                    if dSelf <= range and BridgeGunfight.inGunArc(fx, fy, bx, by, z, dSelf, zx, zy)
                            and targetOk(z, body, red) then
                        local dRed = math.sqrt((zx - rx) ^ 2 + (zy - ry) ^ 2)
                        addCandidate(z, dSelf, speedScoreOf(z), dRed)
                    end
                end
            end
        end
    end
    if BridgeAnimals ~= nil and BridgeAnimals.wanted then
        local animals = nil
        pcall(function() animals = cell:getAnimals() end)
        if animals ~= nil then
            local animalCount = animals:size()
            for i = 0, animalCount - 1 do
                local a = animals:get(i)
                if a ~= nil and math.abs(a:getZ() - bz) < 0.8 then
                    local dx, dy = a:getX() - bx, a:getY() - by
                    local d2 = dx * dx + dy * dy
                    if d2 <= range2 then
                        local dSelf = math.sqrt(d2)
                        if dSelf <= range and BridgeGunfight.inGunArc(fx, fy, bx, by, a, dSelf) and targetOk(a, body, red) then
                            addCandidate(a, dSelf, speedScoreOf(a), U.dist(red, a))
                        end
                    end
                end
            end
        end
    end
    if BridgeKnoxNpc ~= nil and BridgeKnoxNpc.active() then
        pcall(function()
            local npcs = BridgeKnoxNpc.near(bx, by, range, red)
            for i = 1, #npcs do
                local n = npcs[i]
                if math.abs(n:getZ() - bz) < 0.8 and targetOk(n, body, red) then
                    local dS = U.dist(body, n)
                    if dS <= range and BridgeGunfight.inGunArc(fx, fy, bx, by, n, dS) then
                        addCandidate(n, dS, speedScoreOf(n), U.dist(red, n))
                    end
                end
            end
        end)
    end
    if M.pickState.n > cn then
        for i = cn + 1, M.pickState.n do cands[i] = nil end
    end
    M.pickState.n = cn
    if cn == 0 then return nil end
    local function usable(z, blockedFriendly)
        if opts ~= nil and opts.requireFriendlyClear and blockedFriendly ~= nil then return false end
        if not BridgeGunRules.targetVisible(body, red, z) then return false end
        local okClear, clearVal = pcall(lineClearFor, cell, body, z)
        return okClear and clearVal == true
    end
    local function chosen(z, why)
        BridgeGunfight.lockSince = Bridge.time
        BridgeGunfight.lockReason = why
        if Bridge.verbose then
            local typ = "?"
            pcall(function() typ = tostring(z:getType()) end)
            local speed = "?"
            local bonus = speedScoreOf(z)
            if BridgeFight ~= nil and type(BridgeFight.speedName) == "function" then
                speed = BridgeFight.speedName(z)
            end
            U.vlog(string.format("pick %s type=%s d=%.1f dred=%.1f speed=%s bonus=%+.1f", tostring(why), typ,
                U.dist(body, z), U.dist(red, z), speed, bonus))
        end
        return z
    end

    local closeRange = tonumber(BridgeGunRules.MIN_RANGE) or 3
    local mode = nil
    if BridgeFight ~= nil and type(BridgeFight.mode) == "function" then
        pcall(function() mode = BridgeFight.mode() end)
    end
    local okBand, bandPreferred, bandFloor = pcall(BridgeGunfight.preferredBand, body, mode)
    if okBand and tonumber(bandFloor) and bandFloor > closeRange then closeRange = bandFloor end

    local prefer = BridgeGunfight.shovePreferred
    if prefer ~= nil then
        for _, c in ipairs(cands) do
            if c.z == prefer and c.d <= closeRange and usable(prefer, c.blocked) then
                BridgeGunfight.shovePreferred = nil
                return chosen(prefer, "shove retarget")
            end
        end
    end

    local cur = BridgeGunfight.target
    local curClose = false
    if cur ~= nil and targetOk(cur, body, red) and U.dist(body, cur) <= closeRange then curClose = true end
    if not curClose then
        local close = {}
        for _, c in ipairs(cands) do
            if c.d <= closeRange then close[#close + 1] = c end
        end
        if #close > 0 then
            table.sort(close, function(a, b)
                local ad = a.d + (a.bonus or 0) + (a.blocked ~= nil and K.CLEAR_PENALTY or 0)
                local bd = b.d + (b.bonus or 0) + (b.blocked ~= nil and K.CLEAR_PENALTY or 0)
                return ad < bd
            end)
            for _, c in ipairs(close) do
                if usable(c.z, c.blocked) then
                    BridgeGunfight.shovePreferred = nil
                    return chosen(c.z, "close override")
                end
            end
        end
    end

    BridgeGunfight.shovePreferred = nil
    table.sort(cands, function(a, b) return a.score < b.score end)
    for _, c in ipairs(cands) do
        if usable(c.z, c.blocked) then return chosen(c.z, "player priority") end
    end
    return nil
end


PEEK.OFFSET = 1.8
PEEK.TIMEOUT = 120
PEEK.RETRY = 180


local function peekTarget(body, red)
    local range = BridgeGunfight.modeRange or (BridgeGunfight.gun and BridgeGunfight.gun.range) or 0
    if range <= 0 then return nil end
    local best, bestD2 = nil, math.huge
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local fx, fy = BridgeGunfight.facingOf(body)
    local range2 = range * range
    local minRange = tonumber(BridgeGunRules.MIN_RANGE) or 3
    local mode = nil
    if BridgeFight ~= nil and type(BridgeFight.mode) == "function" then
        pcall(function() mode = BridgeFight.mode() end)
    end
    local okBand, _, bandFloor = pcall(BridgeGunfight.preferredBand, body, mode)
    if okBand and tonumber(bandFloor) and bandFloor > minRange then minRange = bandFloor end
    local min2 = minRange * minRange
    pcall(function()
        local list = nil
        if BridgeZS ~= nil then list = BridgeZS.near(bx, by, range + 0.2, { tag = "gun.pick" }) end
        if list == nil then list = getCell():getZombieList() end
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            local nearEnough, d2 = false, nil
            if z ~= nil then
                local zz = z:getZ()
                if math.abs(zz - bz) < 0.8 then
                    local dx, dy = z:getX() - bx, z:getY() - by
                    d2 = dx * dx + dy * dy
                    nearEnough = d2 <= range2
                end
            end
            if nearEnough and d2 > min2 and d2 < bestD2 then
                local dSelf = math.sqrt(d2)
                if BridgeGunfight.inGunArc(fx, fy, bx, by, z, dSelf) and targetOk(z, body, red)
                        and math.abs(z:getZ() - body:getZ()) < 0.8 then
                    best, bestD2 = z, d2
                end
            end
        end
    end)
    return best
end


local function peekTick(body, red)
    local now = Bridge.time or 0
    local p = BridgeGunfight.peek
    if p ~= nil then
        if now > p.untilT then
            BridgeGunfight.peek = nil
            BridgeGunfight.peekCooldown = now + PEEK.RETRY
            pcall(function() if BridgeMove.onPath() then BridgeMove.stopPath(body) end end)
            BridgeMove.moving = false
            BridgeMove.steering = false
            return false
        end
        local bx, by, bz = body:getX(), body:getY(), body:getZ()
        local dx, dy = p.x - bx, p.y - by
        local len = math.sqrt(dx * dx + dy * dy)
        if len <= 0.3 then
            BridgeGunfight.peek = nil
            BridgeGunfight.peekCooldown = now + PEEK.RETRY
            BridgeMove.moving = false
            BridgeMove.steering = false
            return false
        end
        pcall(function()
            BridgeMove.walkType = "Walk"
            BridgeMove.applyAnimVars(body)
            BridgeMove.steering = true
            BridgeMove.followWs = 1.0
            BridgeMove.followBump(body, "Walk")
            BridgeMove.goToward(body, p.x, p.y, bz)
        end)
        BridgeMove.moving = true
        return true
    end
    if BridgeGunfight.peekCooldown ~= nil and now < BridgeGunfight.peekCooldown then return false end
    local z = peekTarget(body, red)
    if z == nil then
        BridgeGunfight.peekCooldown = now + 30
        return false
    end
    local cell = getCell()
    if cell == nil then return false end
    local lineNow = false
    pcall(function()
        lineNow = BridgeGunRules.fireLineClear(cell, body:getX(), body:getY(), body:getZ(),
            z:getX(), z:getY(), z:getZ()) == true
    end)
    if lineNow then
        BridgeGunfight.peekCooldown = now + 30
        return false
    end
    if BridgeGunfight.startFenceApproach ~= nil then
        local mode = nil
        if BridgeFight ~= nil and BridgeFight.mode ~= nil then
            local okm, m = pcall(BridgeFight.mode)
            if okm then mode = m end
        end
        local okApproach = false
        pcall(function() okApproach = BridgeGunfight.startFenceApproach(body, red, z, mode) == true end)
        if okApproach then
            BridgeGunfight.canMelee = false
            return true
        end
    end
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local dx, dy = z:getX() - bx, z:getY() - by
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.6 then return false end
    local px, py = -dy / len, dx / len
    local range = BridgeGunfight.modeRange or (BridgeGunfight.gun and BridgeGunfight.gun.range) or 0
    for _, side in ipairs({ 1, -1 }) do
        local gx, gy = bx + px * PEEK.OFFSET * side, by + py * PEEK.OFFSET * side
        local okPath, clear = false, false
        pcall(function() okPath = BridgeMove.lineClear(body, gx, gy, bz) == true end)
        if okPath then
            local d = BridgeGunRules.dist2(z:getX(), z:getY(), gx, gy)
            if d <= range then
                pcall(function()
                    clear = BridgeGunRules.fireLineClear(cell, gx, gy, bz, z:getX(), z:getY(), z:getZ()) == true
                end)
            end
        end
        if okPath and clear then
            BridgeGunfight.peek = { x = gx, y = gy, z = bz, untilT = now + PEEK.TIMEOUT }
            pcall(function()
                BridgeMove.walkType = "Walk"
                BridgeMove.applyAnimVars(body)
                BridgeMove.steering = true
                BridgeMove.followWs = 1.0
                BridgeMove.followBump(body, "Walk")
                BridgeMove.goToward(body, gx, gy, bz)
            end)
            BridgeMove.moving = true
            U.vlog(string.format("peek %s to %.1f,%.1f", side > 0 and "right" or "left", gx, gy))
            return true
        end
    end
    BridgeGunfight.peekCooldown = now + 30
    return false
end


U.friendlies = function(body)
    local reach = BridgeGunfight.modeRange or 0
    if reach <= 0 then reach = (BridgeGunfight.gun and BridgeGunfight.gun.range) or 20 end
    local radius = math.max(20, reach + 1)
    if BridgeGunfight.friendlies ~= nil and BridgeGunfight.friendliesAt ~= nil
        and BridgeGunfight.friendliesRadius == radius
        and Bridge.time - BridgeGunfight.friendliesAt < K.FRIENDLY_TTL then
        return BridgeGunfight.friendlies
    end
    local list = {}
    local function add(c)
        if c ~= nil and c ~= body then list[#list + 1] = c end
    end
    add(BridgeData.owner())
    add(Bridge.body)
    pcall(function()
        local bxx, byy = body:getX(), body:getY()
        local zombies = nil
        if BridgeZS ~= nil then
            zombies = BridgeZS.near(bxx, byy, radius, { tag = "gun.friendlies" })
        end
        if zombies == nil then zombies = getCell():getZombieList() end
        if zombies == nil then return end
        local zombieCount = zombies:size()
        for i = 0, zombieCount - 1 do
            local z = zombies:get(i)
            if z ~= nil and z ~= body then
                if U.companionBody(z) then
                    add(z)
                elseif U.dist(body, z) <= 20 and BridgeGunRules.isForeignNpc(z) ~= nil
                    and not (BridgeBandits ~= nil and BridgeBandits.hostileTarget(z)) then
                    add(z)
                end
            end
        end
    end)
    BridgeGunfight.friendlies = list
    BridgeGunfight.friendliesAt = Bridge.time
    BridgeGunfight.friendliesRadius = radius
    return list
end


local blockBody, blockTarget, blockWhy, blockHit = nil, nil, nil, nil; M.blockAt = nil

local function blockedBy(body, t)
    local tick = Bridge.time or 0
    if M.blockAt == tick and blockBody == body and blockTarget == t then return blockWhy, blockHit end
    local hit = BridgeGunRules.friendlyInLine(body, t, U.friendlies(body))
    local why = nil
    if hit ~= nil then
        if Bridge.body ~= nil and hit == Bridge.body then why = "companion"
        elseif BridgeData.owner() ~= nil and hit == BridgeData.owner() then why = "player"
        else why = "friendly" end
    end
    M.blockAt, blockBody, blockTarget, blockWhy, blockHit = tick, body, t, why, hit
    return why, hit
end


local function blockedRetarget(body, red, t)
    if body == nil or red == nil or t == nil then return false end
    if BridgeGunfight.reposition ~= nil then return false end
    if BridgeGunfight.standoffMoving == true then return false end
    if BridgeGunfight.fireUntil ~= nil or BridgeGunfight.pendingShot ~= nil then return false end
    if BridgeGunfight.blockSince == nil then return false end
    local now = Bridge.time or 0
    if now - BridgeGunfight.blockSince < K.BLOCK_RETARGET_TICKS then return false end
    if BridgeGunfight.blockRetargetAt ~= nil
            and now - BridgeGunfight.blockRetargetAt < K.BLOCK_RETARGET_RETRY then
        return false
    end
    BridgeGunfight.blockRetargetAt = now
    local alt = pickTarget(body, red, { requireFriendlyClear = true, exclude = t })
    if alt == nil then return false end
    if BridgeGunfight.blockRetargetTo ~= alt then
        BridgeGunfight.blockRetargetTo = alt
        local oldType, newType = "?", "?"
        pcall(function() oldType = tostring(t:getType()) end)
        pcall(function() newType = tostring(alt:getType()) end)
        U.logf("blocked retarget: %s -> %s", oldType, newType)
    end
    BridgeGunfight.target = nil
    BridgeGunfight.lastPick = 0
    BridgeGunfight.state = "idle"
    return true
end


U.stopReposition = function(body)
    local r = BridgeGunfight.reposition
    if r == nil then return end
    BridgeGunfight.reposition = nil
    if body ~= nil then
        pcall(function() if BridgeMove.onPath() then BridgeMove.stopPath(body) end end)
        BridgeMove.moving = false
        BridgeMove.steering = false
        Bridge.holdPos = nil
        pcall(function() BridgeMove.endFollowBump(body, "") end)
    end
    BridgeGunfight.aimUntil = (Bridge.time or 0) + 20
    BridgeGunfight.nextShotAt = BridgeGunfight.aimUntil
end


local function stopForAim(body)
    if body == nil then return end
    pcall(function() if BridgeMove.onPath() then BridgeMove.stopPath(body) end end)
    BridgeMove.moving = false
    BridgeMove.steering = false
end


local function repositionTick(body, t, blocker)
    local gun = BridgeGunfight.gun
    if gun == nil then return false end
    local now = Bridge.time or 0

    local r = BridgeGunfight.reposition
    if r ~= nil then
        local still = BridgeGunRules.friendlyInLine(body, t, U.friendlies(body))
        local arrived = BridgeGunRules.dist2(body:getX(), body:getY(), r.x, r.y) < 0.7
        local stalled = now > (r.startT + 90) and BridgeGunRules.dist2(body:getX(), body:getY(), r.sx, r.sy) < 0.3
        if stalled then
            if not r.manual then
                r.manual = true
                r.startT = now
                r.sx, r.sy = body:getX(), body:getY()
                U.vlog("sidestep path made no progress, stepping directly")
            else
                U.vlog("sidestep no progress, giving up this step")
                U.stopReposition(body)
                return false
            end
        end
        if still == nil or arrived or now > r.untilT then
            U.stopReposition(body)
            return false
        end

        if r.manual then
            local bx, by, bz = body:getX(), body:getY(), body:getZ()
            local dx, dy = r.x - bx, r.y - by
            local len = math.sqrt(dx * dx + dy * dy)
            if len > 0.05 then
                local step = math.min(0.045, len)
                local nx, ny = bx + dx / len * step, by + dy / len * step
                local clear = false
                pcall(function() clear = BridgeMove.lineClear(body, nx, ny, bz) == true end)
                local far = true
                if r.blocker ~= nil then
                    pcall(function()
                        far = BridgeGunRules.dist2(r.blocker:getX(), r.blocker:getY(), nx, ny) >= 0.9
                    end)
                end
                if clear and far then
                    pcall(function()
                        body:setX(nx)
                        body:setY(ny)
                        body:setLastX(nx)
                        body:setLastY(ny)
                        body:setCurrentSquareFromPosition()
                    end)
                    pcall(function()
                        BridgeMove.walkType = "Walk"
                        BridgeMove.applyAnimVars(body)
                        BridgeMove.followBump(body, "Walk")
                    end)
                    BridgeMove.moving = true
                    return true
                end
            end
            U.stopReposition(body)
            return false
        end

        pcall(function()
            BridgeMove.walkType = "Walk"
            BridgeMove.applyAnimVars(body)
            BridgeMove.steering = true
            BridgeMove.followWs = 1.0
            BridgeMove.followBump(body, "Walk")
            BridgeMove.goToward(body, r.x, r.y, r.z)
        end)
        BridgeMove.moving = true
        return true
    end

    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local dx, dy = t:getX() - bx, t:getY() - by
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.001 then return false end
    local px, py = -dy / len, dx / len
    local first = BridgeGunfight.reposSide or 1
    if BridgeGunfight.reposSide == nil and blocker ~= nil then
        local sx, sy = blocker:getX() - bx, blocker:getY() - by
        if (px * sx + py * sy) > 0 then first = -1 end
    end

    local range = gun.range + 0.9
    local floorNow = BridgeGunRules.MIN_RANGE
    local mode = nil
    if BridgeFight ~= nil and type(BridgeFight.mode) == "function" then
        pcall(function() mode = BridgeFight.mode() end)
    end
    local okBand, _, bandFloor = pcall(BridgeGunfight.preferredBand, body, mode)
    if okBand and tonumber(bandFloor) and bandFloor > floorNow then floorNow = bandFloor end
    local function goalFor(side)
        local off = 2.0
        local x, y = bx + px * off * side, by + py * off * side
        local td = BridgeGunRules.dist2(t:getX(), t:getY(), x, y)
        if td > range or td < floorNow then return nil end
        if blocker ~= nil and BridgeGunRules.dist2(blocker:getX(), blocker:getY(), x, y) < 1.0 then
            return nil
        end
        local ok = false
        pcall(function() ok = BridgeMove.lineClear(body, x, y, bz) == true end)
        if not ok then return nil end
        return { x = x, y = y, z = bz, side = side }
    end
    local g = goalFor(first)
    if g == nil then g = goalFor(-first) end
    if g == nil then return false end

    BridgeGunfight.reposSide = g.side
    BridgeGunfight.reposition = {
        x = g.x, y = g.y, z = g.z,
        untilT = now + 180,
        startT = now,
        sx = bx,
        sy = by,
        blocker = blocker,
    }
    Bridge.pose = nil
    U.vlog(string.format("sidestep %s to %.1f,%.1f (line to target %.1f)",
        g.side > 0 and "right" or "left", g.x, g.y, BridgeGunRules.dist2(t:getX(), t:getY(), g.x, g.y)))
    pcall(function()
        BridgeMove.walkType = "Walk"
        BridgeMove.applyAnimVars(body)
        BridgeMove.steering = true
        BridgeMove.followWs = 1.0
        BridgeMove.followBump(body, "Walk")
        BridgeMove.goToward(body, g.x, g.y, g.z)
    end)
    BridgeMove.moving = true
    return true
end


local function noiseMultiplier()
    return BridgeGunRules.noiseMultiplier()
end


local function flash(body)
    pcall(function()
        local cell = getCell()
        if cell == nil then return end
        local src = IsoLightSource.new(math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()),
            1.0, 0.8, 0.25, 6, 5)
        if src == nil then return end
        local added = false
        pcall(function() cell:getLamppostPositions():add(src) added = true end)
        if not added then pcall(function() cell:addLamppost(src) end) end
        local list = BridgeGunfight.flashes
        if list ~= nil then
            list[#list + 1] = { src = src, cell = cell,
                untilT = ((Bridge ~= nil and Bridge.time) or 0) + K.FLASH_TICKS }
        end
    end)
end


local function hitBlood(target)
    if target == nil then return end
    pcall(function() target:splatBlood(3, 0.3) end)
    pcall(function() target:splatBloodFloorBig() end)
    pcall(function() target:playBloodSplatterSound() end)
    pcall(function() target:addBlood(nil, false, true, false) end)
end


local function playGunshotAt(x, y, z, sound)
    if type(sound) ~= "string" or sound == "" then return false end
    local emitter = nil
    pcall(function() emitter = getWorld():getFreeEmitter(x, y, z) end)
    if emitter == nil then return false end
    local handle = nil
    pcall(function() handle = emitter:playSoundImpl(sound, false, nil) end)
    if handle == nil or handle == 0 then return false end
    pcall(function()
        local player = getPlayer()
        if player == nil then return end
        local dx, dy = player:getX() - x, player:getY() - y
        local dz = (player:getZ() - z) * 3.0
        local inside, area = 0, 0
        local square = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z))
        local room = square ~= nil and square:getRoom() or nil
        if room ~= nil then
            local here = player:getCurrentSquare()
            inside = (here ~= nil and here:getRoom() == room) and 1 or -1
            local def = room:getRoomDef()
            if def ~= nil then area = def:getArea() end
        end
        local distance = math.sqrt(dx * dx + dy * dy + dz * dz)
        emitter:setParameterValueByName(handle, "FirearmDistance", math.max(0, math.min(1000, distance)))
        emitter:setParameterValueByName(handle, "FirearmInside", inside)
        emitter:setParameterValueByName(handle, "FirearmRoomSize", math.max(0, math.min(1000, tonumber(area) or 0)))
        emitter:setParameterValueByName(handle, "LocalPlayer", 0)
    end)
    return true
end


local function playShot(body, gun)
    if body == nil or gun == nil then return end
    if gun.sound ~= nil then
        local played = false
        pcall(function() played = playGunshotAt(body:getX(), body:getY(), body:getZ(), gun.sound) end)
        if not played then
            pcall(function()
                if BridgeSound ~= nil then BridgeSound.sfx(body, gun.sound) else body:getEmitter():playSound(gun.sound) end
            end)
        end
    end
    pcall(function()
        local radius = (gun.soundRadius or 20) * noiseMultiplier()
        local outside = true
        pcall(function() outside = body:isOutside() ~= false end)
        if not outside then radius = radius * 0.5 end
        pcall(addSound, nil, math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()),
            math.floor(radius), math.floor(gun.soundVolume or 10))
    end)
    flash(body)
end


local function retainBump(body, name)
    BridgeGunfight.bumps[#BridgeGunfight.bumps + 1] = {
        body = body, name = name, untilT = (Bridge.time or 0) + FIRE.TICKS,
    }
end


local function markStandHold(body)
    if body == nil then return end
    local hold = tonumber(BridgeGunfight.standHoldTicks) or 0
    if hold <= 0 then return end
    BridgeGunfight.standHold[body] = (Bridge.time or 0) + hold
end


local function smokeFx(body, tx, ty)
    if body == nil then return end
    local compat = rawget(_G, "BridgeMuzzleSmokeCompat")
    if compat ~= nil and type(compat.burst) == "function" then
        pcall(compat.burst, body, tx, ty)
    end
end


local function shotFx(body, gun, kind, target)
    plant(body, "NA_Fire" .. kind)
    pcall(function() body:setVariable(FIRE.VAR, false) end)
    BridgeGunfight.fireUntil = (Bridge.time or 0) + FIRE.TICKS
    retainBump(body, "NA_Aim" .. kind)
    markStandHold(body)
    playShot(body, gun)
    local fx = rawget(_G, "BridgeShotFx")
    if fx ~= nil and type(fx.shot) == "function" then
        pcall(fx.shot, body, target, gun, kind)
    end
    local tx, ty = nil, nil
    if target ~= nil then pcall(function() tx, ty = target:getX(), target:getY() end) end
    smokeFx(body, tx, ty)
end


local function loadableReserve(body, gun, items)
    if body == nil or gun == nil then return false end
    if items == nil then pcall(function() items = BridgeGunRules.itemsOf(body) end) end
    if hasMagProfile(gun) then
        local total, loaded = BridgeGunRules.magazineCount(body, gun)
        if (tonumber(loaded) or 0) > 0 then return true end
        if (tonumber(total) or 0) > 0 then
            local _, loose = BridgeGunRules.findLooseRounds(body, gun, 1, items)
            if (tonumber(loose) or 0) > 0 then return true end
            if BridgeGunRules.findAmmoBox(body, gun, items) ~= nil then return true end
        end
    else
        local _, loose = BridgeGunRules.findLooseRounds(body, gun, 1, items)
        if (tonumber(loose) or 0) > 0 then return true end
        if BridgeGunRules.findAmmoBox(body, gun, items) ~= nil then return true end
    end
    local home = false
    pcall(function()
        home = BridgeFetch ~= nil and type(BridgeFetch.hasAmmoStock) == "function"
            and BridgeFetch.hasAmmoStock(gun) == true
    end)
    return home
end


local function checkLowAmmo()
    local rounds = BridgeGunfight.rounds or 0
    if BridgeGunfight.lowSaid and BridgeGunfight.magLowSaid then return end
    local maxAmmo = BridgeGunfight.maxAmmo or 0
    if maxAmmo <= 0 then maxAmmo = tonumber(BridgeGunfight.gun and BridgeGunfight.gun.maxAmmo) or 0 end
    if maxAmmo <= 0 then return end
    if rounds <= 0 then
        BridgeGunfight.lowSaid = true
        BridgeGunfight.magLowSaid = true
        return
    end
    local now = Bridge.time or 0
    local checkTtl = 30
    if BridgePerf ~= nil and type(BridgePerf.age) == "function" then checkTtl = BridgePerf.age("needAmmo", 30) end
    if BridgeGunfight.lowCheckAt ~= nil and now - BridgeGunfight.lowCheckAt < checkTtl then return end
    BridgeGunfight.lowCheckAt = now
    local magThreshold = math.max(1, math.ceil(maxAmmo * 0.3))
    if rounds <= magThreshold and not BridgeGunfight.magLowSaid then
        local body = BridgeGunfight.body
        local items = nil
        if body ~= nil then pcall(function() items = BridgeGunRules.itemsOf(body) end) end
        if loadableReserve(body, BridgeGunfight.gun, items) then
            BridgeGunfight.magLowSaid = true
            pcall(function() BridgeCallout.lowMag() end)
            return
        end
    end
    if BridgeGunfight.lowSaid then return end
    local threshold = math.max(1, math.ceil(maxAmmo * 0.2))
    if rounds > threshold then return end
    local hasAmmo = nil
    local hasAmmoTtl = 30
    if BridgePerf ~= nil and type(BridgePerf.age) == "function" then hasAmmoTtl = BridgePerf.age("hasAmmo", 30) end
    if BridgeGunfight.hasAmmoAt ~= nil and now - BridgeGunfight.hasAmmoAt < hasAmmoTtl then
        hasAmmo = BridgeGunfight.hasAmmoValue
    else
        hasAmmo = BridgeGunfight.hasAmmo(BridgeGunfight.body) == true
        BridgeGunfight.hasAmmoAt = now
        BridgeGunfight.hasAmmoValue = hasAmmo
    end
    if hasAmmo then return end
    local usable = BridgeGunfight.gun ~= nil
        and (not hasMagProfile(BridgeGunfight.gun) or BridgeData.optionOf(Bridge.store, "gunMagCare"))
    if usable and BridgeGunfight.body ~= nil then
        local items = BridgeGunRules.itemsOf(BridgeGunfight.body)
        if BridgeGunRules.findAmmoBox(BridgeGunfight.body, BridgeGunfight.gun, items) ~= nil then return end
    end
    local home = false
    pcall(function() home = BridgeFetch ~= nil and type(BridgeFetch.hasAmmoStock) == "function" and BridgeFetch.hasAmmoStock(BridgeGunfight.gun) end)
    if home then
        BridgeGunfight.lowSaid = true
        return
    end
    BridgeGunfight.lowSaid = true
    pcall(function() BridgeCallout.lowAmmo() end)
end



local function applyGunHit(body, item, gun, target, damage, crit)
    if body == nil or item == nil or gun == nil or target == nil then
        return false, 0, 0, false, "ShotBelly", "missing argument"
    end
    if BridgeKnoxNpc ~= nil and BridgeKnoxNpc.isNpc(target) then
        local ok, hpB, hpA, killed = BridgeKnoxNpc.hit(target, body, item, damage, crit)
        return ok, hpB, hpA, killed, nil, nil
    end
    local hpBefore = 0
    pcall(function() hpBefore = target:getHealth() end)
    local fake = nil
    pcall(function() fake = getCell():getFakeZombieForHit() end)
    local attacker = fake or body
    local reaction = BridgeGunRules.shotReaction(body, target, crit)

    pcall(function() attacker:setVariable("ZombieHitReaction", reaction) end)
    pcall(function() body:setVariable("ZombieHitReaction", reaction) end)
    pcall(function() target:setHitFromBehind(body:isBehind(target)) end)
    pcall(function() target:setAttackedBy(attacker) end)
    pcall(function() target:setPlayerAttackPosition(target:testDotSide(body)) end)
    pcall(function() target:setHitHeadWhileOnFloor(0) end)
    pcall(function() target:setHitLegsWhileOnFloor(false) end)
    pcall(function() body:setCriticalHit(crit) end)

    local ok, err = pcall(function() target:Hit(item, attacker, damage, false, 1, false) end)
    pcall(function() body:setCriticalHit(false) end)

    if ok then
        BridgeGunfight.hits = BridgeGunfight.hits + 1
        hitBlood(target)
        pcall(function() target:playSound(gun.hitSound or "ZombieHit") end)
    end
    local hpAfter = hpBefore
    pcall(function() hpAfter = target:getHealth() end)
    local dead = false
    pcall(function() dead = target:isDead() == true or target:getHealth() <= 0 end)
    return ok, hpBefore, hpAfter, dead, reaction, err
end


local function gunCandidates(body, red, primary)
    local out = {}
    local range = BridgeGunfight.modeRange or (BridgeGunfight.gun and BridgeGunfight.gun.range) or 0
    if range <= 0 then return out end
    local cell = getCell()
    if cell == nil then return out end
    local friends = U.friendlies(body)
    local bz = body:getZ()
    local list = M.pickState.nearForGun(body, range + 1.0, "gun.candidates")
    local listSize = list:size()
    for i = 0, listSize - 1 do
        local z = list:get(i)
        if z ~= nil and z ~= primary and targetOk(z, body, red)
            and math.abs(z:getZ() - bz) < 0.8 then
            local d = U.dist(body, z)
            if d <= range + 0.9
                and BridgeGunRules.targetVisible(body, red, z)
                and BridgeGunRules.friendlyInLine(body, z, friends) == nil then
                local okClear, clearVal = pcall(lineClearFor, cell, body, z)
                if okClear and clearVal == true then out[#out + 1] = z end
            end
        end
    end
    return out
end


local function glassTo(body, target)
    if body == nil or target == nil then return 0 end
    local broken = 0
    pcall(function()
        broken = BridgeGunRules.breakGlassOnLine(getCell(), body:getX(), body:getY(), body:getZ(),
            target:getX(), target:getY(), target:getZ()) or 0
    end)
    return broken
end


local function fire(body)
    local item = BridgeGunfight.gunItem
    local gun = BridgeGunRules.shotDesc(BridgeGunfight.gun, item)
    local t = BridgeGunfight.target
    if item == nil or gun == nil or t == nil then return end
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
    if BridgeGunRules.gunsmith ~= nil then
        local prepared = BridgeGunRules.gunsmith.prepareShot(body, item) == true
        if prepared then BridgeGunRules.refreshStats(gun, item) end
    end
    if BridgeGunfight.reloadStage ~= nil or (BridgeGunfight.rounds or 0) <= 0 then return end
    local kind = gun.kind or "Handgun"
    local d = U.dist(body, t)
    local moving = BridgeGunfight.moving == true
    local chance = BridgeGunRules.hitChance(gun, d, moving, M.aimingLevel())
    BridgeGunfight.shots = BridgeGunfight.shots + 1
    BridgeGunfight.lastShotAt = Bridge.time
    BridgeGunfight.lastGunAt = Bridge.time
    BridgeGunfight.nextShotAt = (Bridge.time or 0) + math.max(24, (gun.recoilDelay or 24) + 6) + ZombRand(0, 6)
    BridgeGunfight.lastShotTarget = t
    BridgeGunfight.blockSince = nil
    BridgeGunfight.blockSinceTarget = nil
    BridgeGunfight.retargetUntil = (Bridge.time or 0) + BridgeGunRules.RETARGET_TICKS
    BridgeGunfight.plantRequired = false
    BridgeGunfight.retreatHoldUntil = (Bridge.time or 0) + GUN.SHOT_RETREAT_HOLD
    local fireType = "?"
    pcall(function() fireType = tostring(t:getType()) end)
    U.vlog(string.format("fire d=%.1f chance=%.0f moving=%s shots=%d target=%s", d, chance,
        tostring(moving), BridgeGunfight.shots, fireType))

    if Bridge ~= nil and Bridge.mp then
        local onlineId = nil
        pcall(function() onlineId = t:getOnlineID() end)
        local npcId = nil
        if BridgeKnoxNpc ~= nil and BridgeKnoxNpc.isNpc(t) then
            npcId = BridgeKnoxNpc.idOf(t)
            if npcId ~= nil then onlineId = nil end
        end
        local x, y, z = t:getX(), t:getY(), t:getZ()
        BridgeGunfight.pendingShot = { at = Bridge.time, chance = chance, dist = d, target = t }
        shotFx(body, gun, kind, t)
        pcall(function()
            sendClientCommand(BridgeData.owner(), "Bridge", "gunShot",
                { targetId = onlineId, npcId = npcId, x = x, y = y, z = z })
        end)
        U.vlog(string.format("shot request -> %s d=%.1f chance=%.0f%%", tostring(item:getType()), d, chance))
        BridgeGunfight.info = string.format("request d=%.1f chance=%.0f", d, chance)
        return
    end

    BridgeGunfight.rounds = math.max(0, (BridgeGunfight.rounds or 1) - 1)
    BridgeGunRules.setRounds(item, BridgeGunfight.rounds, true)
    BridgeGunRules.ggsConsumeRound(item)
    if BridgeGunRules.gunsmith ~= nil then BridgeGunRules.gunsmith.afterShot(item) end
    if BridgeSkills ~= nil then
        pcall(function() BridgeSkills.add("Aiming", 0.5, "shot") end)
    end
    shotFx(body, gun, kind, t)

    if instanceof(t, "IsoAnimal") then
        local roll = ZombRand(100)
        local hit = roll < chance
        if hit then
            local crit = ZombRand(100) < (tonumber(gun.critChance) or 0)
            local dmg = BridgeGunRules.rollDamage(gun)
            if crit then dmg = dmg * math.max(1, math.min(5, gun.critMult or 2)) end
            if BridgeAnimals ~= nil then BridgeAnimals.attack(t, dmg, body) end
            if BridgeSkills ~= nil then pcall(function() BridgeSkills.add("Aiming", 1, "hit") end) end
            BridgeGunfight.info = string.format("hit d=%.1f dmg=%.1f%s", d, dmg, crit and " crit" or "")
            U.vlog(string.format("shot animal d=%.1f chance=%.0f%% dmg=%.2f%s", d, chance, dmg, crit and " CRIT" or ""))
        else
            pcall(function()
                local sq = t:getSquare()
                if sq ~= nil then sq:playSound(gun.impactSound or "BulletImpact") end
            end)
            BridgeGunfight.info = string.format("miss d=%.1f chance=%.0f", d, chance)
            U.vlog(string.format("shot animal miss d=%.1f chance=%.0f%% roll=%d", d, chance, roll + 1))
        end
        checkLowAmmo()
        return
    end

    local shotgun = (tonumber(gun.projectileCount) or 1) > 1
    local red = BridgeData.owner()
    local crit = false
    local shellDamage = 0
    local plan = { kind = nil, extras = {}, primaryShare = 1 }
    local range = BridgeGunfight.modeRange or gun.range or 0
    local aty = BridgeGunRules.atyOn()
    if shotgun then
        pcall(function() crit = ZombRand(100) < (gun.critChance or 0) end)
        shellDamage = BridgeGunRules.rollDamage(gun)
        if crit then shellDamage = shellDamage * math.max(1, math.min(5, gun.critMult or 2)) end
        if not aty then
            plan = BridgeGunRules.multiPlan(body, t, gun, gunCandidates(body, red, t), range, {})
        end
    end

    local roll = 0
    local hit = false
    if aty then
        plan = BridgeGunRules.atyPlan(body, t, gun, gunCandidates(body, red, t), range)
        hit = true
        chance = 100
    else
        roll = ZombRand(100)
        hit = roll < chance
    end
    local primaryDamage = 0
    local primaryShare = tonumber(plan.primaryShare) or 1
    if hit then
        if shotgun then
            primaryDamage = shellDamage
        else
            pcall(function() crit = ZombRand(100) < (gun.critChance or 0) end)
            primaryDamage = BridgeGunRules.rollDamage(gun)
            if crit then primaryDamage = primaryDamage * math.max(1, math.min(5, gun.critMult or 2)) end
            if gun.piercingBullets == true and not aty then
                plan = BridgeGunRules.multiPlan(body, t, gun, gunCandidates(body, red, t), range, {})
                primaryShare = tonumber(plan.primaryShare) or 1
            end
        end
        local ok, hpBefore, hpAfter, dead, reaction, err = applyGunHit(body, item, gun, t,
            primaryDamage * primaryShare, crit)
        if ok and BridgeSkills ~= nil then
            pcall(function() BridgeSkills.add("Aiming", 1, "hit") end)
        end
        if dead and ok then
            pcall(function() if BridgeKills ~= nil then BridgeKills.credit(t) BridgeKills.confirm(t) end end)
            pcall(function() BridgeCallout.gunKill(t) end)
        end
        U.vlog(string.format("shot hit %s d=%.1f chance=%.0f%% roll=%d dmg=%.2f%s hp=%.2f->%.2f%s reaction=%s%s",
            tostring(item:getType()), d, chance, roll + 1, primaryDamage * primaryShare, crit and " CRIT" or "",
            hpBefore, hpAfter, dead and " KILL" or "", tostring(reaction),
            ok and "" or (" error=" .. tostring(err))))
        BridgeGunfight.info = string.format("hit d=%.1f dmg=%.1f hp=%.1f%s", d, primaryDamage * primaryShare, hpAfter,
            dead and " kill" or "")
    else
        pcall(function()
            local sq = t:getSquare()
            if sq ~= nil then sq:playSound(gun.impactSound or "BulletImpact") end
        end)
        U.vlog(string.format("shot miss %s d=%.1f chance=%.0f%% roll=%d", tostring(item:getType()), d, chance, roll + 1))
        BridgeGunfight.info = string.format("miss d=%.1f chance=%.0f", d, chance)
    end

    local extras = plan.extras or {}
    local extraHits, extraKills = 0, 0
    local extraLog = {}
    for _, ex in ipairs(extras) do
        local z = ex.target
        local ehit = true
        local echance = 100
        if shotgun then
            echance = U.clamp(BridgeGunRules.hitChance(gun, ex.dist or U.dist(body, z), moving, M.aimingLevel())
                * (ex.chanceScale or 1), BridgeGunRules.MIN_CHANCE, BridgeGunRules.MAX_CHANCE)
            ehit = ZombRand(100) < echance
        end
        if ex.forceHit == true then ehit = true end
        local edmg = 0
        local ok, dead = false, false
        if ehit then
            if shotgun then
                edmg = shellDamage * (ex.share or 0)
            else
                edmg = primaryDamage * (ex.share or 0)
            end
            ok, _, _, dead = applyGunHit(body, item, gun, z, edmg, crit)
            if ok then extraHits = extraHits + 1 end
            if ok and dead then
                extraKills = extraKills + 1
                pcall(function() if BridgeKills ~= nil then BridgeKills.credit(z) BridgeKills.confirm(z) end end)
            end
        else
            pcall(function()
                local sq = z:getSquare()
                if sq ~= nil then sq:playSound(gun.impactSound or "BulletImpact") end
            end)
        end
        extraLog[#extraLog + 1] = string.format("%.1f/s=%.2f/%s", U.dist(body, z), ex.share or 0,
            ehit and (ok and (dead and "kill" or "hit") or "error") or "miss")
    end
    if extraKills > 0 then pcall(function() BridgeCallout.gunMultiKill() end) end

    local glass = glassTo(body, t)
    for _, ex in ipairs(extras) do glass = glass + glassTo(body, ex.target) end

    if not hit and extraHits > 0 then
        BridgeGunfight.info = string.format("miss primary, extras hit=%d", extraHits)
    end
    if #extras > 0 or glass > 0 then
        U.vlog(string.format("multi-hit %s kind=%s primaryShare=%.2f extras=%d hits=%d kills=%d glass=%d [%s]",
            tostring(item:getType()), tostring(plan.kind or "none"), primaryShare, #extras,
            extraHits, extraKills, glass, table.concat(extraLog, " ")))
    end
    checkLowAmmo()
end


M.aimingLevel = function()
    if BridgeSkills == nil or BridgeSkills.level == nil then return 0 end
    return BridgeSkills.level("Aiming") or 0
end


local function reserveNear(body)
    local ttl = 15
    if BridgePerf ~= nil and type(BridgePerf.age) == "function" then ttl = BridgePerf.age("reserve", 15) end
    if BridgeGunfight.reserveAt == nil or (Bridge.time or 0) - BridgeGunfight.reserveAt >= ttl then
        BridgeGunfight.reserveAt = Bridge.time or 0
        local n = 0
        pcall(function()
            if BridgeHorde ~= nil and BridgeHorde.count ~= nil then
                n = BridgeHorde.count(body:getX(), body:getY(), body:getZ(), K.RESERVE_RADIUS)
            end
        end)
        BridgeGunfight.reserveN = tonumber(n) or 0
    end
    return BridgeGunfight.reserveN or 0
end


M.meleeCache = { body = nil, at = nil, ready = false }

local function meleeReady(body)
    local now = Bridge.time or 0
    local ttl = 30
    if BridgePerf ~= nil and type(BridgePerf.age) == "function" then ttl = BridgePerf.age("melee", 30) end
    local c = M.meleeCache
    if c.body == body and c.at ~= nil and now - c.at < ttl then return c.ready end
    local ok = false
    pcall(function()
        local item = BridgeWeapon.bestOwn(body, false)
        ok = item ~= nil and BridgeWeapon.isMelee(item)
    end)
    M.meleeCache.body, M.meleeCache.at, M.meleeCache.ready = body, now, ok
    return ok
end


local function liveThreat(body, target, maxRange)
    if target == nil then return nil end
    if not (zsAlive(target) and zsHealth(target)) then return nil end
    if U.dist(body, target) > (maxRange or BridgeGunRules.MIN_RANGE) then return nil end
    return target
end


M.nearestCache = { body = nil, at = nil, threat = nil }

local function nearestMeleeThreat(body, maxRange)
    if body == nil then return nil end
    local now = Bridge.time or 0
    local c = M.nearestCache
    local hit = nil
    if c.body == body and c.at ~= nil and now - c.at < 5 then
        hit = c.threat
    else
        local best, bestD = nil, MELEE.RELEASE_RANGE
        local red = BridgeData.owner()
        pcall(function()
            local list = nil
            if BridgeZS ~= nil then
                list = BridgeZS.near(body:getX(), body:getY(), MELEE.RELEASE_RANGE, { tag = "gun.target" })
            end
            if list == nil then list = getCell():getZombieList() end
            if list == nil then return end
            for i = 0, list:size() - 1 do
                local z = list:get(i)
                if z ~= nil and z ~= body and targetOk(z, body, red)
                    and math.abs(z:getZ() - body:getZ()) < 0.8 then
                    local d = U.dist(body, z)
                    if d <= bestD then best, bestD = z, d end
                end
            end
        end)
        c.body, c.at, c.threat = body, now, best
        hit = best
    end
    return liveThreat(body, hit, maxRange or BridgeGunRules.MIN_RANGE)
end


local function noMeleeFree()
    return BridgeData.optionOf(Bridge.store, "gunMelee") ~= true
        and BridgeData.ammoReserveOf(Bridge.store) == "free"
end


local function reloadFleeNeeded(body)
    return noMeleeFree() and (BridgeGunfight.rounds or 0) <= 0
        and BridgeGunfight.hasPrepAmmo(body)
end


local meleeBody, meleeValue = nil, nil; M.meleeAt = nil

local function meleeThreat(body)
    local tick = Bridge.time or 0
    if M.meleeAt == tick and meleeBody == body then return meleeValue end
    local value = nil
    if BridgeData.optionOf(Bridge.store, "gunMelee") and meleeReady(body) then
        value = liveThreat(body, BridgeFight.target, BridgeGunRules.MIN_RANGE)
        if value == nil then value = nearestMeleeThreat(body, BridgeGunRules.MIN_RANGE) end
    end
    M.meleeAt, meleeBody, meleeValue = tick, body, value
    return value
end


local function reloadBlocked(body)
    if (Bridge.time or 0) < (BridgeGunfight.reloadThreatUntil or 0) then return true end
    return meleeThreat(body) ~= nil
end


local function meleeReleaseReady(body)
    if not BridgeData.optionOf(Bridge.store, "gunMelee") or not meleeReady(body) then return true end
    if liveThreat(body, BridgeFight.target, MELEE.RELEASE_RANGE) ~= nil
        or nearestMeleeThreat(body, MELEE.RELEASE_RANGE) ~= nil then
        BridgeGunfight.meleeClearAt = nil
        return false
    end
    if BridgeGunfight.meleeClearAt == nil then
        BridgeGunfight.meleeClearAt = Bridge.time or 0
        return false
    end
    return (Bridge.time or 0) - BridgeGunfight.meleeClearAt >= MELEE.RELEASE_HOLD
end


local function swingRecoveryReady()
    if noMeleeFree() then return true end
    local at = BridgeFight.lastSwingAt
    if at == nil then return true end
    local len = BridgeFight.swingLen or 0
    return (Bridge.time or 0) >= at + len + MELEE.TO_GUN
end


local function transferHoldsReload(body)
    if BridgeGunfight.reloadHoldUntil ~= nil and (Bridge.time or 0) < BridgeGunfight.reloadHoldUntil then
        return true
    end
    if BridgeInventory ~= nil and type(BridgeInventory.transferPending) == "function" then
        local pending = false
        pcall(function() pending = BridgeInventory.transferPending(body) == true end)
        if pending then return true end
    end
    return false
end

function BridgeGunfight.clearManualEjectHold()
    BridgeGunfight.manualEjectHold = false
    BridgeGunfight.manualEjectGunId = nil
    BridgeGunfight.manualEjectMagId = nil
    BridgeGunfight.manualEjectAt = nil
end

function BridgeGunfight.manualEjectHoldActive(item)
    if not BridgeGunfight.manualEjectHold then return false end
    local now = Bridge.time or 0
    if BridgeFight ~= nil and BridgeFight.target ~= nil then
        BridgeGunfight.clearManualEjectHold()
        return false
    end
    if BridgeGunfight.assignedId == nil or BridgeGunfight.assignedId ~= BridgeGunfight.manualEjectGunId then
        BridgeGunfight.clearManualEjectHold()
        return false
    end
    if now - (BridgeGunfight.manualEjectAt or now) >= K.MANUAL_EJECT_HOLD then
        BridgeGunfight.clearManualEjectHold()
        return false
    end
    return item ~= nil and item:getID() == BridgeGunfight.assignedId
end

local function idleReloadWanted(body, gun)
    if body == nil or gun == nil then return false end
    local rounds = BridgeGunfight.rounds or 0
    if rounds <= 0 then return BridgeGunfight.readyAmmo(body) end
    if not BridgeData.optionOf(Bridge.store, "gunReloadIdle") then return false end
    local maxAmmo = tonumber(gun.maxAmmo) or 0
    if maxAmmo <= 0 then return false end
    if hasMagProfile(gun) then
        local magazine, best = BridgeGunRules.findLoadedMagazine(body, gun)
        if magazine == nil or best <= 0 then return false end
        if rounds <= 0 then return true end
        return rounds <= math.floor(maxAmmo * 0.25) and best > rounds
    end
    return rounds < maxAmmo and BridgeGunRules.hasReloadSource(body, gun)
end


local function magCareTicks(gun)
    local base = RELOAD.LOAD_HANDGUN
    if gun ~= nil and gun.reloadFamily == "rifle" then base = RELOAD.LOAD_RIFLE end
    return U.stageTicks(base)
end


local function handAlive(item)
    local ok = false
    if item ~= nil then pcall(function() ok = item:getContainer() ~= nil end) end
    return ok
end


local function magCareBegin(body, magazine, skipAnim)
    BridgeGunfight.magCareHand1 = nil
    BridgeGunfight.magCareHand2 = nil
    pcall(function() BridgeGunfight.magCareHand1 = body:getPrimaryHandItem() end)
    pcall(function() BridgeGunfight.magCareHand2 = body:getSecondaryHandItem() end)
    pcall(function() body:setPrimaryHandItem(nil) end)
    pcall(function() body:setSecondaryHandItem(nil) end)
    if magazine ~= nil then
        pcall(function() body:setSecondaryHandItem(magazine) end)
    end
    pcall(function() body:setVariable(RELOAD.VAR, U.reloadFactor()) end)
    pcall(function() body:resetEquippedHandsModels() end)
    if not skipAnim and not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
        maintenancePlant(body, "NA_InsertBullets")
    end
end


local function magCareEnd(body)
    local h1, h2 = BridgeGunfight.magCareHand1, BridgeGunfight.magCareHand2
    BridgeGunfight.magCareHand1 = nil
    BridgeGunfight.magCareHand2 = nil
    if body == nil then return end
    pcall(function() body:setPrimaryHandItem(nil) end)
    pcall(function() body:setSecondaryHandItem(nil) end)
    if handAlive(h1) then pcall(function() body:setPrimaryHandItem(h1) end) end
    if handAlive(h2) and h2 ~= h1 then pcall(function() body:setSecondaryHandItem(h2) end) end
    pcall(function() body:setVariable(RELOAD.VAR, 1) end)
    pcall(function() body:resetEquippedHandsModels() end)
    if not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
        U.clearBump(body)
    end
end


local function finishMagCare(body, reason)
    if BridgeGunfight.magCareStage == nil then return end
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
    BridgeGunfight.magCareStage = nil
    BridgeGunfight.magCareUntil = nil
    BridgeGunfight.magCareStageAt = nil
    BridgeGunfight.magCareStageTicks = 0
    BridgeGunfight.magCareMagId = nil
    BridgeGunfight.magCareMag = nil
    BridgeGunfight.magCareItems = nil
    BridgeGunfight.careUiAt = nil
    BridgeGunfight.magCareAt = Bridge.time or 0
    BridgeGunfight.info = "magazine ready"
    magCareEnd(body)
    if BridgeWeapon ~= nil then pcall(function() BridgeWeapon.lost = nil end) end
    U.log("magazine care done: " .. tostring(reason))
end


local function advanceMagCare(body, gun)
    local now = Bridge.time or 0
    local uiDue = U.careUiDue()
    if uiDue then U.showGunBar(magCareProgress()) end
    if not U.actionElapsed(BridgeGunfight.magCareStageAt, BridgeGunfight.magCareStageTicks) then
        if uiDue and not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
            maintenancePlant(body, "NA_InsertBullets")
        end
        return true
    end
    local magazine = nil
    if body ~= nil and BridgeGunfight.magCareMagId ~= nil then
        pcall(function() magazine = BridgeGunRules.findItemById(body, BridgeGunfight.magCareMagId) end)
    end
    if magazine == nil then magazine = BridgeGunfight.magCareMag end
    local alive = false
    if magazine ~= nil then
        pcall(function() alive = magazine:getContainer() ~= nil end)
    end
    if not alive then
        finishMagCare(body, "magazine gone")
        return false
    end
    local items = BridgeGunfight.magCareItems
    if items == nil then items = BridgeGunRules.itemsOf(body) end
    local removed = BridgeGunRules.removeOneLooseRound(body, gun, items)
    if removed == nil then
        finishMagCare(body, "no loose rounds")
        return false
    end
    clearAmmoPresence()
    items = BridgeGunRules.itemsOf(body)
    BridgeGunfight.magCareItems = items
    local got = 1
    U.tellLoadOne(removed, BridgeGunfight.magCareMagId)
    local maxAmmo = tonumber(gun.maxAmmo) or 0
    local magMax = 0
    pcall(function() magMax = math.floor(tonumber(magazine:getMaxAmmo()) or 0) end)
    if magMax > 0 then maxAmmo = magMax end
    local rounds = BridgeGunRules.roundsOf(magazine) + got
    if maxAmmo > 0 and rounds > maxAmmo then rounds = maxAmmo end
    BridgeGunRules.setRounds(magazine, rounds, false)
    local removedType = nil
    pcall(function() removedType = removed:getFullType() end)
    if type(removedType) == "string" then
        BridgeGunRules.ggsInsertLoadedRound(magazine, removedType)
    end
    pcall(function()
        local removedAmmo = removed:getAmmoType()
        if removedAmmo ~= nil then magazine:setAmmoType(removedAmmo) end
    end)
    U.playGunSound(body, "MagazineInsertAmmo")
    if BridgeSkills ~= nil and BridgeSkills.add ~= nil then
        pcall(function() BridgeSkills.add("Reloading", got, "round") end)
    end
    BridgeGunfight.magCareRounds = rounds
    BridgeGunfight.info = "loading magazine " .. tostring(rounds) .. "/" .. tostring(maxAmmo)
    U.logf("magazine care loaded %s/%s", tostring(rounds), tostring(maxAmmo))
    if maxAmmo > 0 and rounds >= maxAmmo then
        finishMagCare(body, "magazine full")
        return false
    end
    local _, total = BridgeGunRules.findLooseRounds(body, gun, 1, items)
    if total <= 0 then
        finishMagCare(body, "no loose rounds")
        return false
    end
    local nextTicks = U.stageTicks(RELOAD.ROUND_MAGAZINE)
    BridgeGunfight.magCareStageAt = now
    BridgeGunfight.magCareStageTicks = nextTicks
    BridgeGunfight.magCareUntil = now + (nextTicks / U.speedMult())
    if uiDue and not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
        maintenancePlant(body, "NA_InsertBullets")
    end
    return true
end


local function magazineCare(body, gun, force, items)
    if body == nil or gun == nil or not hasMagProfile(gun) then return false end
    if BridgeMove ~= nil and type(BridgeMove.followDebug) == "function" then
        BridgeMove.followDebug("care-enter", body, "enter", false, false)
    end
    if BridgeGunfight.magCareStage ~= nil then
        if BridgeFight ~= nil and BridgeFight.target ~= nil then
            finishMagCare(body, "target")
            BridgeGunfight.info = "magazine load cancelled"
            return false
        end
        return advanceMagCare(body, gun)
    end
    if transferHoldsReload(body) then return false end
    if force ~= true and not BridgeData.optionOf(Bridge.store, "gunMagCare") then return false end
    if BridgeFight == nil or BridgeFight.target ~= nil or BridgeFight.state == "swing" then return false end
    if BridgeGunfight.reloadStage ~= nil or BridgeGunfight.state ~= "idle" then return false end
    if BridgeTask ~= nil and BridgeTask.active then return false end
    if Bridge.time - (BridgeGunfight.magCareAt or 0) < magCareTicks(gun) then return false end
    local maxAmmo = tonumber(gun.maxAmmo) or 0
    if maxAmmo <= 0 then return false end
    items = items or BridgeGunRules.itemsOf(body)
    local _, total = BridgeGunRules.findLooseRounds(body, gun, 1, items)
    if total <= 0 then return false end
    local magazine = BridgeGunRules.findPartialMagazine(body, gun, items)
    if magazine == nil and BridgeGunfight.gunItem ~= nil then
        local inserted = false
        local clipType = nil
        pcall(function() inserted = BridgeGunfight.gunItem:isContainsClip() == true end)
        pcall(function()
            local part = BridgeGunfight.gunItem:getWeaponPart("Clip")
            if part ~= nil then clipType = part:getFullType() end
        end)
        local loaded = BridgeGunRules.findLoadedMagazine(body, gun, items)
        if loaded == nil and inserted and BridgeGunRules.roundsOf(BridgeGunfight.gunItem) <= 0 then
            magazine = BridgeGunRules.ejectMagazine(body, gun, 0)
            if magazine ~= nil then
                BridgeGunRules.setRounds(BridgeGunfight.gunItem, 0, false)
                BridgeGunRules.ggsSyncCount(BridgeGunfight.gunItem)
                BridgeGunfight.rounds = 0
                clearAmmoPresence()
                U.logf("magazine care: ejected inserted magazine id=%s type=%s rounds=%d clipPart=%s",
                    tostring(magazine:getID()), tostring(gun.magazineType), BridgeGunRules.roundsOf(magazine),
                    tostring(clipType or "-"))
            else
                U.logf("magazine care: eject failed type=%s clipPart=%s",
                    tostring(gun.magazineType), tostring(clipType or "-"))
            end
        elseif not inserted and loaded == nil then
            local key = tostring(clipType)
            if BridgeGunfight.magCareLogged ~= key then
                BridgeGunfight.magCareLogged = key
                U.logf("magazine care: no magazine (containsClip=false clipPart=%s spareMags=0)",
                    tostring(clipType or "-"))
            end
        end
    end
    if magazine == nil then
        BridgeGunfight.magCareAt = Bridge.time or 0
        return false
    end
    local firstTicks = U.stageTicks(RELOAD.ROUND_MAGAZINE)
    BridgeGunfight.magCareStage = "load"
    BridgeGunfight.careUiAt = nil
    BridgeGunfight.magCareStageAt = Bridge.time or 0
    BridgeGunfight.magCareStageTicks = firstTicks
    BridgeGunfight.magCareMagId = magazine:getID()
    BridgeGunfight.magCareMag = magazine
    BridgeGunfight.magCareItems = items
    BridgeGunfight.magCareRounds = BridgeGunRules.roundsOf(magazine)
    BridgeGunfight.magCareUntil = (Bridge.time or 0) + (firstTicks / U.speedMult())
    local startType, startCap = nil, 0
    pcall(function() startType = magazine:getFullType() end)
    pcall(function() startCap = math.floor(tonumber(magazine:getMaxAmmo()) or 0) end)
    BridgeGunfight.info = "loading magazine"
    BridgeGunfight.magCareLogged = nil
    magCareBegin(body, magazine, BridgeGunfight.reloadFleeMoving or BridgeGunfight.standoffMoving)
    U.logf("magazine care start type=%s rounds=%d cap=%d",
        tostring(startType or "-"), BridgeGunfight.magCareRounds or 0, startCap)
    return true
end


function BridgeGunfight.cancelMagCare(body)
    if BridgeGunfight.magCareStage == nil then return false end
    finishMagCare(body or BridgeGunfight.body, "cancelled")
    return true
end

local function reloadingLevel()
    if BridgeSkills == nil or BridgeSkills.level == nil then return 0 end
    return BridgeSkills.level("Reloading") or 0
end

U.reloadFactor = function()
    return BridgeGunRules.reloadFactor(reloadingLevel())
end

U.stageTicks = function(base)
    local ticks = base / U.reloadFactor()
    if ticks < 6 then ticks = 6 end
    return math.floor(ticks + 0.5)
end

U.playGunSound = function(body, name)
    if body == nil or type(name) ~= "string" or name == "" then return end
    pcall(function()
        if BridgeSound ~= nil then BridgeSound.sfx(body, name) else body:getEmitter():playSound(name) end
    end)
end

local function applyReloadSpeed(body, factor)
    if body == nil then return end
    if factor == nil or factor <= 0 then factor = 1 end
    pcall(function() body:setVariable(RELOAD.VAR, 1 / factor) end)
end

local function clearReloadSpeed(body)
    if body == nil then return end
    pcall(function() body:setVariable(RELOAD.VAR, 1) end)
end

U.bumpName = function(action, family)
    if family == "handgun" then
        if action == "unload" then return "NA_UnloadHandgun" end
        if action == "load" then return "NA_LoadHandgun" end
        return "NA_RackHandgun"
    end
    if family == "rifle" then
        if action == "unload" then return "NA_UnloadRifle" end
        if action == "load" then return "NA_LoadRifle" end
        return "NA_RackRifle"
    end
    if family == "shotgun" then
        if action == "unload" then return "NA_UnloadShotgun" end
        if action == "load" then return "NA_LoadShotgun" end
        return "NA_RackShotgun"
    end
    if family == "revolver" then
        if action == "unload" then return "NA_UnloadRevolver" end
        if action == "load" then return "NA_LoadRevolver" end
        return "NA_RackRevolver"
    end
    if action == "unload" then return "NA_UnloadRifleNoMag" end
    if action == "load" then return "NA_LoadRifleNoMag" end
    return "NA_RackRifleNoMag"
end

local function tellReload(action, extra)
    if Bridge == nil or not Bridge.mp then return end
    local args = { action = action }
    if type(extra) == "table" then
        for k, v in pairs(extra) do args[k] = v end
    end
    pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "gunReload", args) end)
end


U.tellLoadOne = function(item, magId)
    if Bridge == nil or not Bridge.mp then return end
    local args = {}
    if item ~= nil then
        pcall(function()
            args.itemId = item:getID()
            args.itemType = item:getFullType()
        end)
    end
    if magId ~= nil then args.magId = magId end
    pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "gunLoadOne", args) end)
end

local function setReloadStage(body, stage, ticks, desc, family)
    local now = Bridge.time or 0
    local base = tonumber(ticks) or 0
    local mult = U.speedMult()
    BridgeGunfight.reloadStage = stage
    BridgeGunfight.reloadStageAt = now
    BridgeGunfight.reloadStageTicks = base
    BridgeGunfight.reloadUntil = now + (base / mult)
    U.vlog(string.format("reload stage %s base=%d x=%.2f at=%.1f", tostring(stage), base, mult, now))
    local name = U.bumpName(stage, family or BridgeGunfight.reloadFamily)
    if not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
        plant(body, name)
    end
    pcall(function() body:setVariable(FIRE.VAR, false) end)
    local gun = desc or BridgeGunfight.gun or {}
    local sound = gun.insertSound
    if stage == "unload" then sound = gun.ejectSound
    elseif stage == "rack" then sound = gun.rackSound end
    U.playGunSound(body, sound)
end

local function finishReload(body)
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
    if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
    local external = BridgeGunfight.reloadMagId ~= nil
    local virtual = BridgeGunfight.reloadVirtual == true
    local clientAmmo = BridgeGunfight.reloadClientAmmo == true
    local taken = BridgeGunfight.reloadTaken or 0
    local sendRounds = BridgeGunfight.reloadNeed or BridgeGunfight.rounds or 0
    if virtual and (BridgeGunfight.rounds or 0) > 0 then sendRounds = BridgeGunfight.rounds end
    local baseLog = tonumber(BridgeGunfight.reloadBaseRounds) or 0
    local needLog = tonumber(BridgeGunfight.reloadNeed) or 0

    local maxAmmo = tonumber(BridgeGunfight.gun and BridgeGunfight.gun.maxAmmo) or 0
    if maxAmmo <= 0 then maxAmmo = tonumber(BridgeGunfight.maxAmmo) or 0 end
    local expected = tonumber(BridgeGunfight.reloadNeed) or 0
    if not external then
        expected = (tonumber(BridgeGunfight.reloadBaseRounds) or 0) + expected
        if maxAmmo > 0 and expected > maxAmmo then expected = maxAmmo end
    elseif maxAmmo > 0 and expected > maxAmmo then
        expected = maxAmmo
    end
    local authoritative = Bridge == nil or not Bridge.mp
    if authoritative and expected > (BridgeGunfight.rounds or 0) then
        BridgeGunfight.rounds = expected
    end

    if Bridge ~= nil and Bridge.mp then
        tellReload("complete", { rounds = sendRounds, external = external, taken = taken,
            maxAmmo = maxAmmo, magType = BridgeGunfight.gun and BridgeGunfight.gun.magazineType })
    end
    if authoritative and BridgeGunfight.gunItem ~= nil then
        BridgeGunRules.setRounds(BridgeGunfight.gunItem, BridgeGunfight.rounds or 0, true)
    end
    BridgeGunfight.reloadStage = nil
    BridgeGunfight.reloadUntil = nil
    BridgeGunfight.reloadStageAt = nil
    BridgeGunfight.reloadStageTicks = 0
    BridgeGunfight.reloadMagId = nil
    BridgeGunfight.reloadRoundsLeft = 0
    BridgeGunfight.reloadNeed = 0
    BridgeGunfight.reloadVirtual = false
    BridgeGunfight.reloadClientAmmo = false
    BridgeGunfight.reloadTaken = 0
    BridgeGunfight.reloadSavedRounds = 0
    BridgeGunfight.reloadBaseRounds = 0
    BridgeGunfight.reloadCancel = false
    BridgeGunfight.reloadDoneAt = Bridge.time
    clearNeedCache()
    clearAmmoPresence()
    BridgeGunfight.hasAmmoAt = nil
    BridgeGunfight.hasAmmoValue = nil
    BridgeGunfight.lowCheckAt = nil
    clearReloadSpeed(body)
    BridgeGunfight.lowSaid = false
    BridgeGunfight.magLowSaid = false
    BridgeGunfight.aimUntil = (Bridge.time or 0) + BridgeGunRules.aimTicks(BridgeGunfight.gun, M.aimingLevel())
    BridgeGunfight.nextShotAt = BridgeGunfight.aimUntil
    BridgeGunfight.state = "aim"
    if not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
        plant(body, "NA_Aim" .. ((BridgeGunfight.gun and BridgeGunfight.gun.kind) or "Handgun"))
    end
    if Bridge ~= nil and Bridge.verbose and BridgeGunfight.target ~= nil then
        local mv, st, pa = false, false, false
        if BridgeMove ~= nil then
            mv = BridgeMove.moving == true
            st = BridgeMove.steering == true
            pa = BridgeMove.pathing == true
        end
        local d = 0
        pcall(function() d = U.dist(body, BridgeGunfight.target) end)
        U.vlog(string.format("aim resume t=%.0f d=%.1f mv=%s steer=%s path=%s ss=%s plant=%s",
            Bridge.time or 0, d, tostring(mv), tostring(st), tostring(pa),
            tostring(BridgeGunfight.stationarySince), tostring(BridgeGunfight.plantRequired)))
    end
    U.logf("reload done rounds=%d/%d base=%d need=%d taken=%d clientAmmo=%s",
        BridgeGunfight.rounds or 0, BridgeGunfight.maxAmmo or 0, baseLog, needLog,
        taken, tostring(clientAmmo))
    return false
end

local function cancelReload(body, reason)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
    if BridgeGunfight.reloadStage == nil then return false end
    if Bridge ~= nil and Bridge.mp then tellReload("cancel", {}) end
    BridgeGunfight.reloadStage = nil
    BridgeGunfight.reloadUntil = nil
    BridgeGunfight.reloadStageAt = nil
    BridgeGunfight.reloadStageTicks = 0
    BridgeGunfight.reloadMagId = nil
    BridgeGunfight.reloadRoundsLeft = 0
    BridgeGunfight.reloadNeed = 0
    BridgeGunfight.reloadVirtual = false
    BridgeGunfight.reloadSavedRounds = 0
    BridgeGunfight.reloadBaseRounds = 0
    BridgeGunfight.reloadCancel = false
    BridgeGunfight.ejectOnly = false
    BridgeGunfight.ejectItemId = nil
    BridgeGunfight.ejectItem = nil
    BridgeGunfight.ejectDesc = nil
    BridgeGunfight.ejectFamily = nil
    BridgeGunfight.ejectApplied = false
    BridgeGunfight.ejectPerRound = false
    BridgeGunfight.ejectRoundsLeft = 0
    BridgeGunfight.ejectRoundTicks = nil
    clearReloadSpeed(body)
    U.clearBump(body)
    BridgeGunfight.state = "idle"
    U.log("reload cancelled: " .. tostring(reason or "?"))
    return false
end

function BridgeGunfight.interruptReload(body, reason, quiet)
    local stopped = false
    local hadReload = BridgeGunfight.reloadStage ~= nil
    clearNeedCache()
    clearAmmoPresence()
    BridgeGunfight.hasAmmoAt = nil
    BridgeGunfight.hasAmmoValue = nil
    if BridgeGunfight.magCareStage ~= nil then
        pcall(function() BridgeGunfight.cancelMagCare(body) end)
        stopped = true
    end
    if BridgeGunfight.reloadStage ~= nil then
        pcall(function() cancelReload(body, reason or "inventory transfer") end)
        stopped = true
    end
    if BridgeGunfight.ammoItem ~= nil then
        BridgeGunfight.ammoItem, BridgeGunfight.ammoOut, BridgeGunfight.ammoAmount = nil, nil, 0
        BridgeGunfight.ammoUntil = nil
        BridgeGunfight.ammoStageAt = nil
        BridgeGunfight.ammoStageTicks = 0
        BridgeGunfight.ammoCooldown = (Bridge.time or 0) + 60
        pcall(function() magCareEnd(body) end)
        if BridgeWeapon ~= nil then pcall(function() BridgeWeapon.lost = nil end) end
        stopped = true
    end
    if stopped then
        BridgeGunfight.reloadHoldUntil = math.max(tonumber(BridgeGunfight.reloadHoldUntil) or 0,
            (Bridge.time or 0) + 120)
        if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
        pcall(function() U.clearBump(body) end)
        BridgeGunfight.state = "idle"
        BridgeGunfight.info = "reload interrupted: " .. tostring(reason or "inventory transfer")
        if hadReload and quiet ~= true then
            pcall(function() BridgeCallout.reloadCancel() end)
        end
    end
    return stopped
end


function BridgeGunfight.ejectMagDesc(item, desc)
    local out = desc
    if type(out) ~= "table" then out = BridgeGunRules.describe(item) end
    local magType = nil
    pcall(function() magType = item:getMagazineType() end)
    if type(magType) ~= "string" or magType == "" then
        pcall(function()
            local part = item:getWeaponPart("Clip")
            if part ~= nil then magType = part:getFullType() end
        end)
    end
    if type(magType) == "string" and magType ~= "" then out.magazineType = magType end
    return out
end


local function clipEjectable(item, desc)
    local clip = false
    pcall(function() clip = item:isContainsClip() == true end)
    if not clip then return nil end
    local probe = BridgeGunfight.ejectMagDesc(item, desc)
    if type(probe) ~= "table" then return nil end
    local magType = probe.magazineType
    if type(magType) ~= "string" or magType == "" then return nil end
    return probe
end


function BridgeGunfight.canEjectGun(item)
    if item == nil or not BridgeGunRules.isGun(item) then return false end
    local desc = BridgeGunRules.describe(item)
    local internal = false
    if BridgeGunRules.gunsmith ~= nil then
        local ok = pcall(function() internal = BridgeGunRules.gunsmith.isInternal(item) == true end)
        if not ok then internal = false end
    end
    if desc.reloadFamily == "revolver" or internal then
        local probe = clipEjectable(item, desc)
        if probe == nil then return false end
        return true, probe
    end
    if not hasMagProfile(desc) then return false end
    local clip = false
    pcall(function() clip = item:isContainsClip() == true end)
    if not clip and BridgeGunRules.roundsOf(item) <= 0 then return false end
    return true, desc
end


function BridgeGunfight.canUnloadRounds(item)
    if item == nil or not BridgeGunRules.isGun(item) then return false end
    if BridgeGunRules.roundsOf(item) <= 0 then return false end
    local clip = false
    pcall(function() clip = item:isContainsClip() == true end)
    if clip then return false end
    local desc = BridgeGunRules.describe(item)
    if desc.reloadFamily == "revolver" then return true end
    if not hasMagProfile(desc) then return true end
    local internal = false
    if BridgeGunRules.gunsmith ~= nil then
        local ok = pcall(function() internal = BridgeGunRules.gunsmith.isInternal(item) == true end)
        if not ok then internal = false end
    end
    return internal == true
end


function BridgeGunfight.unloadRoundTicks(desc)
    local family = nil
    if type(desc) == "table" then family = desc.reloadFamily end
    if family == "revolver" then return RELOAD.ROUND_REVOLVER end
    if family == "shotgun" then return RELOAD.ROUND_SHOTGUN end
    return RELOAD.ROUND_RIFLE
end


function BridgeGunfight.ejectNow(body, item)
    if body == nil or item == nil then return false end
    local perRound = false
    local okRound = pcall(function() perRound = BridgeGunfight.canUnloadRounds(item) == true end)
    if not okRound then perRound = false end
    local magazine = false
    local desc = nil
    if not perRound then
        local canEject = false
        canEject, desc = BridgeGunfight.canEjectGun(item)
        magazine = canEject == true
    end
    if not perRound and not magazine then return false end
    if type(desc) ~= "table" then desc = BridgeGunRules.describe(item) end
    local clip = false
    pcall(function() clip = item:isContainsClip() == true end)
    local roundsNow = BridgeGunRules.roundsOf(item)
    if BridgeGunfight.ejectOnly then return false end

    BridgeGunfight.interruptReload(body, "manual eject", true)
    BridgeGunfight.body = body
    BridgeGunfight.target = nil
    BridgeGunfight.blockSince = nil
    BridgeGunfight.blockSinceTarget = nil
    BridgeGunfight.aimUntil = nil
    BridgeGunfight.nextShotAt = nil
    BridgeGunfight.fireUntil = nil
    pcall(function() body:setVariable(FIRE.VAR, false) end)
    BridgeGunfight.suspended = false
    BridgeGunfight.noAmmoUntil = nil
    if BridgeGunfight.manualEjectGunId ~= nil and BridgeGunfight.manualEjectGunId ~= item:getID() then
        BridgeGunfight.clearManualEjectHold()
    end

    BridgeGunfight.ejectOnly = true
    BridgeGunfight.ejectItemId = item:getID()
    BridgeGunfight.ejectItem = item
    BridgeGunfight.ejectDesc = desc
    BridgeGunfight.ejectFamily = desc.reloadFamily
    BridgeGunfight.ejectApplied = false
    BridgeGunfight.ejectPerRound = perRound == true
    BridgeGunfight.ejectRoundsLeft = 0
    BridgeGunfight.ejectRoundTicks = nil
    BridgeGunfight.reloadFleeMoving = false
    BridgeGunfight.standoffMoving = false

    BridgeGunfight.state = "reload"
    applyReloadSpeed(body, U.reloadFactor())
    pcall(function() BridgeCallout.reloading(true) end)

    if perRound then
        local ticks = U.stageTicks(BridgeGunfight.unloadRoundTicks(desc))
        BridgeGunfight.ejectRoundsLeft = roundsNow
        BridgeGunfight.ejectRoundTicks = ticks
        if Bridge ~= nil and Bridge.mp then
            tellReload("eject", { itemId = item:getID(), itemType = item:getFullType(),
                available = roundsNow, perRound = true })
            BridgeGunfight.reloadStage = "wait"
            BridgeGunfight.reloadStageAt = Bridge.time or 0
            BridgeGunfight.reloadStageTicks = 0
            BridgeGunfight.reloadUntil = (Bridge.time or 0) + 300
        else
            setReloadStage(body, "unload", ticks, desc, desc.reloadFamily)
        end
        U.logf("manual unload start %s rounds=%d", tostring(desc.fullType), roundsNow)
        return true
    end

    local base = (desc.reloadFamily == "rifle") and RELOAD.UNLOAD_RIFLE or RELOAD.UNLOAD_HANDGUN
    setReloadStage(body, "unload", U.stageTicks(base), desc, desc.reloadFamily)
    U.logf("manual eject start %s rounds=%d clip=%s", tostring(desc.fullType), roundsNow, tostring(clip))
    return true
end


function BridgeGunfight.resetAim(body, reason)
    BridgeGunfight.aimUntil = nil
    BridgeGunfight.nextShotAt = nil
    BridgeGunfight.plantRequired = true
    BridgeGunfight.stationarySince = Bridge.time or 0
    BridgeGunfight.target = nil
    BridgeGunfight.blockSince = nil
    BridgeGunfight.blockSinceTarget = nil
    BridgeGunfight.state = "idle"
    BridgeGunfight.moving = false
    BridgeGunfight.standoffMoving = false
    BridgeGunfight.standoffGoalX, BridgeGunfight.standoffGoalY, BridgeGunfight.standoffGoalZ = nil, nil, nil
    BridgeGunfight.info = "aim reset: " .. tostring(reason or "?")
    if body ~= nil then
        pcall(function() stopForAim(body) end)
        if BridgeMove ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
    end
    U.log("aim reset: " .. tostring(reason or "?"))
end


function BridgeGunfight.interruptForFlee(body)
    pcall(function() BridgeGunfight.interruptReload(body, "flee", true) end)
    if BridgeGunfight.reposition ~= nil then
        pcall(function() U.stopReposition(body) end)
    end
    BridgeGunfight.reposition = nil
    BridgeGunfight.reposSide = nil
    BridgeGunfight.blockSince = nil
    BridgeGunfight.blockSinceTarget = nil
    BridgeGunfight.target = nil
    BridgeGunfight.aimUntil = nil
    BridgeGunfight.nextShotAt = nil
    BridgeGunfight.plantRequired = false
    BridgeGunfight.moving = false
    BridgeGunfight.standoffMoving = false
    BridgeGunfight.standoffGoalX, BridgeGunfight.standoffGoalY, BridgeGunfight.standoffGoalZ = nil, nil, nil
    BridgeGunfight.state = "idle"
    BridgeGunfight.info = "flee"
    if body ~= nil then
        pcall(function() stopForAim(body) end)
        if BridgeMove ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
    end
    U.log("interrupted for flee drawn=" .. tostring(BridgeGunfight.drawn))
end

local function refillNeed(body, gun, items)
    if body == nil or gun == nil then return 0 end
    local cap = tonumber(gun.maxAmmo) or 0
    if cap <= 0 then return 0 end
    if not hasMagProfile(gun) then
        return math.max(0, cap - (BridgeGunfight.rounds or 0))
    end
    local mag = BridgeGunRules.findPartialMagazine(body, gun, items)
    if mag ~= nil then
        local magCap = 0
        pcall(function() magCap = math.floor(tonumber(mag:getMaxAmmo()) or 0) end)
        if magCap > 0 then cap = magCap end
        return math.max(0, cap - BridgeGunRules.roundsOf(mag))
    end
    if BridgeGunfight.gunItem ~= nil and BridgeGunRules.roundsOf(BridgeGunfight.gunItem) <= 0 then
        return cap
    end
    return 0
end


local function needOf(body, gun, items)
    local now = Bridge.time or 0
    local rounds = BridgeGunfight.rounds or 0
    local needTtl = 30
    if BridgePerf ~= nil and type(BridgePerf.age) == "function" then needTtl = BridgePerf.age("needAmmo", 30) end
    if BridgeGunfight.needAmmo ~= nil and BridgeGunfight.needAmmoAt ~= nil
        and BridgeGunfight.needRounds == rounds
        and now - BridgeGunfight.needAmmoAt < needTtl then
        return BridgeGunfight.needAmmo
    end
    local need = refillNeed(body, gun, items)
    BridgeGunfight.needAmmo = need
    BridgeGunfight.needAmmoAt = now
    BridgeGunfight.needRounds = rounds
    return need
end


local function ammoBoxProbe(body, gun)
    local parts = {}
    if body == nil or type(gun) ~= "table" then return "no gun" end
    local efz = gun.efzAmmo
    local efzBoxes = type(efz) == "table" and efz.boxSet or {}
    local baseBox = gun.ammoBox
    local gsBoxes, gsCartons = {}, {}
    if gun.gunsmith == true then
        local accept = nil
        pcall(function() accept = BridgeGunRules.ammoAccept(gun) end)
        if type(accept) == "table" then
            for _, t in ipairs(accept.boxes or {}) do gsBoxes[t] = true end
            for _, t in ipairs(accept.cartons or {}) do gsCartons[t] = true end
        end
    end
    for _, item in ipairs(BridgeGunRules.itemsOf(body)) do
        local full = nil
        pcall(function() full = item:getFullType() end)
        local known = type(full) == "string"
            and (full == baseBox or efzBoxes[full] == true or gsBoxes[full] == true or gsCartons[full] == true)
        if known then
            local spec = efzBoxes[full] == true and BridgeGunRules.efzUnpackOf(full) or BridgeGunRules.unpackOf(full)
            if spec ~= nil then
                parts[#parts + 1] = string.format("%s -> %s x%s (%s)",
                    full, tostring(spec.out and spec.out[1] or "?"), tostring(spec.amount), tostring(spec.recipe))
            else
                parts[#parts + 1] = full .. " -> unpack nil"
            end
        end
    end
    if #parts == 0 then return "none in inventory" end
    return table.concat(parts, "; ")
end


local function startAmmoOpen(body, force, items, allowDanger)
    if body == nil or BridgeGunfight.gun == nil then return false end
    if BridgeGunfight.ammoItem ~= nil then return true end
    if transferHoldsReload(body) then
        U.log("ammoOpen skip: inventory transfer holds reload")
        return false
    end
    if BridgeGunfight.ammoCooldown ~= nil and (Bridge.time or 0) < BridgeGunfight.ammoCooldown then
        return false
    end
    if hasMagProfile(BridgeGunfight.gun) and force ~= true
            and not BridgeData.optionOf(Bridge.store, "gunMagCare") then
        BridgeGunfight.ammoCooldown = (Bridge.time or 0) + 600
        U.log("ammoOpen skip: magazine gun without magazine care")
        return false
    end
    items = items or BridgeGunRules.itemsOf(body)
    local gun = BridgeGunfight.gun
    local need = needOf(body, gun, items)
    local partial = BridgeGunRules.findPartialMagazine(body, gun, items)
    local max = tonumber(BridgeGunfight.maxAmmo) or 0
    if max <= 0 then max = tonumber(gun.maxAmmo) or 0 end
    if max > 0 and (BridgeGunfight.rounds or 0) >= max and BridgeGunfight.magCareStage == nil
            and partial == nil and need <= 0 then
        return false
    end
    if need <= 0 then
        U.log("ammoOpen skip: refill need 0")
        return false
    end
    local _, loose = BridgeGunRules.findLooseRounds(body, gun, need, items)
    if loose >= need then
        BridgeGunfight.ammoCooldown = (Bridge.time or 0) + 30
        U.log(string.format("ammoOpen skip: loose rounds %d >= need %d", loose, need))
        return false
    end
    local guardRange = BridgeGunRules.MIN_RANGE
    if allowDanger == true and BridgeGunfight.reloadFlee == true then
        guardRange = math.min(guardRange, 1.5)
    end
    local danger = false
    pcall(function()
        local red = BridgeData.owner()
        local bx, by = body:getX(), body:getY()
        local list = nil
        if BridgeZS ~= nil then list = BridgeZS.near(bx, by, guardRange, { tag = "gun.target" }) end
        if list == nil then list = getCell():getZombieList() end
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and U.dist(body, z) <= guardRange and targetOk(z, body, red) then
                danger = true
                return
            end
        end
    end)
    if danger then
        BridgeGunfight.ammoCooldown = (Bridge.time or 0) + 30
        U.log("ammoOpen skip: zombie at melee range")
        return false
    end
    local found, pick = pcall(BridgeGunRules.findAmmoBox, body, gun, items)
    if not found then
        BridgeGunfight.ammoCooldown = (Bridge.time or 0) + 600
        U.log("ammo box lookup failed: " .. tostring(pick))
        return false
    end
    if pick == nil then
        BridgeGunfight.ammoCooldown = (Bridge.time or 0) + 300
        local probe = ""
        if BridgeLog ~= nil and BridgeLog.on() then probe = ammoBoxProbe(body, gun) end
        U.log("ammoOpen none; boxes: " .. probe)
        return false
    end
    BridgeGunfight.ammoItem = pick.item
    BridgeGunfight.ammoOut = pick.out
    BridgeGunfight.ammoAmount = pick.amount
    BridgeGunfight.careUiAt = nil
    local openTicks = math.max(15, tonumber(pick.ticks) or 75)
    BridgeGunfight.ammoStageAt = Bridge.time or 0
    BridgeGunfight.ammoStageTicks = openTicks
    BridgeGunfight.ammoUntil = (Bridge.time or 0) + (openTicks / U.speedMult())
    BridgeGunfight.ammoCooldown = nil
    BridgeGunfight.state = "open"
    BridgeGunfight.info = "opening " .. tostring(pick.type)
    BridgeGunfight.canMelee = false
    if BridgeGunfight.drawn then BridgeGunfight.stow(body) end
    magCareBegin(body, pick.item, true)
    if not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
        maintenancePlant(body, "NA_OpenAmmoBox")
    end
    U.logf("ammoOpen start box=%s out=%s n=%d ticks=%d",
        tostring(pick.type), tostring(pick.out), pick.amount, pick.ticks or 75)
    return true
end


local function homeAmmo(body, items)
    if body == nil or BridgeGunfight.gun == nil then return false end
    if BridgeFetch == nil or type(BridgeFetch.pullAmmo) ~= "function" then return false end
    local now = Bridge.time or 0
    local gun = BridgeGunfight.gun
    local max = tonumber(BridgeGunfight.maxAmmo) or 0
    if max <= 0 then max = tonumber(gun.maxAmmo) or 0 end
    if max > 0 and (BridgeGunfight.rounds or 0) >= max and BridgeGunfight.magCareStage == nil then
        BridgeGunfight.homeAmmoAt = now + 300
        return false
    end
    if BridgeGunfight.needAmmo == false then return false end
    local needTtl = 30
    if BridgePerf ~= nil and type(BridgePerf.age) == "function" then needTtl = BridgePerf.age("needAmmo", 30) end
    if BridgeGunfight.needAmmo ~= nil and BridgeGunfight.needAmmo <= 0
        and BridgeGunfight.needRounds == (BridgeGunfight.rounds or 0)
        and BridgeGunfight.needAmmoAt ~= nil
        and now - BridgeGunfight.needAmmoAt < needTtl then
        return false
    end
    if BridgeGunfight.ammoBorrow ~= nil then
        local held = nil
        pcall(function() held = BridgeGunRules.findItemById(body, BridgeGunfight.ammoBorrow.itemId) end)
        if held == nil then
            BridgeGunfight.ammoBorrow = nil
            U.log("home ammo: borrowed carton gone, clearing return record")
        end
    end
    if BridgeGunfight.homeAmmoAt ~= nil and now < BridgeGunfight.homeAmmoAt then return false end
    if not BridgeFetch.availableAmmo() then return false end
    items = items or BridgeGunRules.itemsOf(body)
    local need = needOf(body, gun, items)
    local minRounds = 0
    if hasMagProfile(gun) then
        local cap = tonumber(gun.maxAmmo) or 0
        local partial = BridgeGunRules.findPartialMagazine(body, gun, items)
        local best = nil
        if partial == nil then
            local _, loaded = BridgeGunRules.findLoadedMagazine(body, gun, items)
            best = loaded
        end
        local inserted = 0
        if BridgeGunfight.gunItem ~= nil then inserted = BridgeGunRules.roundsOf(BridgeGunfight.gunItem) end
        inserted = tonumber(inserted) or 0
        if cap > 0 and best ~= nil and best >= cap and partial == nil then return false end
        if partial ~= nil then
            minRounds = 0
        else
            minRounds = inserted
            if need <= 0 and inserted > 0 and inserted < cap then need = cap - inserted end
        end
    end
    if need <= 0 then
        BridgeGunfight.homeAmmoAt = now + 300
        return false
    end
    local _, loose = BridgeGunRules.findLooseRounds(body, gun, need, items)
    if loose >= need then
        BridgeGunfight.homeAmmoAt = now + 300
        return false
    end
    if BridgeGunRules.findAmmoBox(body, gun, items) ~= nil then return false end
    local pull = need - loose
    if pull < 1 then pull = 1 end
    local res = BridgeFetch.pullAmmo(gun, minRounds, pull)
    if res == "requested" or res == "moved" then
        BridgeGunfight.homeAmmoAt = now + 120
        BridgeGunfight.info = "taking ammo from home"
        U.log("home ammo " .. tostring(res))
        clearAmmoPresence()
        return true
    end
    if res == "absent" then
        U.log("home ammo: no matching ammo for " .. tostring(gun.fullType))
    end
    if res == "unsupported" then
        U.log("home ammo: unsupported carton breakdown")
    end
    if res ~= "have" then BridgeGunfight.homeAmmoAt = now + 600 end
    return false
end


local function finishAmmoOpen(body)
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
    local item = BridgeGunfight.ammoItem
    local out, amount = BridgeGunfight.ammoOut, BridgeGunfight.ammoAmount
    local openedId = nil
    if item ~= nil then pcall(function() openedId = item:getID() end) end
    BridgeGunfight.ammoItem, BridgeGunfight.ammoOut, BridgeGunfight.ammoAmount = nil, nil, 0
    BridgeGunfight.ammoUntil = nil
    BridgeGunfight.ammoStageAt = nil
    BridgeGunfight.ammoStageTicks = 0
    BridgeGunfight.careUiAt = nil
    BridgeGunfight.state = "idle"
    magCareEnd(body)
    BridgeGunfight.magCareAt = Bridge.time or 0
    if BridgeWeapon ~= nil then pcall(function() BridgeWeapon.lost = nil end) end
    local opened = false
    if item ~= nil and out ~= nil then
        local called, ok = pcall(BridgeGunRules.openAmmoBox, body, item, out, amount)
        if not called then
            U.log("ammo box open failed: " .. tostring(ok))
            ok = false
        end
        opened = ok == true
        BridgeGunfight.info = opened and ("opened box: +" .. tostring(amount) .. " " .. tostring(out)) or "ammo box failed"
        U.logf("ammoOpen done ok=%s out=%s n=%d", tostring(opened), tostring(out), amount)
        local borrow = BridgeGunfight.ammoBorrow
        if borrow ~= nil and openedId ~= nil and openedId == borrow.itemId then
            local calledReturn, moved, available, reason =
                pcall(BridgeGunRules.returnAmmoBoxes, body, borrow.src, borrow.boxType, borrow.count)
            if not calledReturn then
                moved, available, reason = 0, 0, tostring(moved)
            end
            moved = tonumber(moved) or 0
            available = tonumber(available) or 0
            local created = opened and amount or 0
            U.logf("home ammo: carton %s opened, created=%s, returned=%d, kept=%d, source=%s%s",
                tostring(borrow.cartonType), tostring(created), moved, math.max(0, available - moved),
                tostring(borrow.src), reason and (" reason=" .. tostring(reason)) or "")
            if not opened then
                U.log("home ammo: carton open failed, return result=" .. tostring(moved) .. "/" .. tostring(available))
            end
            if moved > 0 then
                BridgeGunfight.info = "kept 1 box, returned " .. tostring(moved) .. " to home"
            end
            BridgeGunfight.ammoBorrow = nil
        end
    end
    BridgeGunfight.ammoCooldown = (Bridge.time or 0) + (opened and 30 or 600)
    clearAmmoPresence()
    return true
end


local function ammoOpenTick(body)
    if BridgeGunfight.ammoItem == nil then return false end
    if not U.actionElapsed(BridgeGunfight.ammoStageAt, BridgeGunfight.ammoStageTicks) then
        if U.careUiDue() and not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
            maintenancePlant(body, "NA_OpenAmmoBox")
        end
        return true
    end
    return finishAmmoOpen(body)
end


local function trulyOutOfAmmo(body, items)
    local now = Bridge.time or 0
    local ttl = K.OOA_RECHECK
    if BridgePerf ~= nil and type(BridgePerf.age) == "function" then ttl = BridgePerf.age("ooa", K.OOA_RECHECK) end
    if BridgeGunfight.ooaAt ~= nil and now - BridgeGunfight.ooaAt < ttl then
        return BridgeGunfight.ooaValue == true
    end
    local gun = BridgeGunfight.gun
    local out = true
    if body == nil or gun == nil then
        BridgeGunfight.ooaAt = now
        BridgeGunfight.ooaValue = false
        return false
    end
    if (BridgeGunfight.rounds or 0) > 0 then out = false end
    local hadMag, hadLoose, hadBox, hadHome = false, 0, false, false
    if out then
        if items == nil then pcall(function() items = BridgeGunRules.itemsOf(body) end) end
        local mag = nil
        pcall(function() mag = BridgeGunRules.findLoadedMagazine(body, gun, items) end)
        hadMag = mag ~= nil
        if hadMag then out = false end
        if out then
            local _, loose = nil, 0
            pcall(function() _, loose = BridgeGunRules.findLooseRounds(body, gun, 1, items) end)
            hadLoose = tonumber(loose) or 0
            if hadLoose > 0 then out = false end
        end
        if out then
            local ok, box = pcall(BridgeGunRules.findAmmoBox, body, gun, items)
            hadBox = ok and box ~= nil
            if hadBox then out = false end
        end
        if out and BridgeFetch ~= nil and type(BridgeFetch.hasAmmoStock) == "function" then
            pcall(function() hadHome = BridgeFetch.hasAmmoStock(gun) == true end)
            if hadHome then out = false end
        end
    end
    BridgeGunfight.ooaAt = now
    BridgeGunfight.ooaValue = out
    U.vlog(string.format("truly out=%s rounds=%d mag=%s loose=%d box=%s home=%s",
        tostring(out), BridgeGunfight.rounds or 0, tostring(hadMag), hadLoose,
        tostring(hadBox), tostring(hadHome)))
    return out
end


local function ammoOutLine(body, items)
    if body == nil or BridgeGunfight.gun == nil then return end
    if not trulyOutOfAmmo(body, items) then
        local gun = BridgeGunfight.gun
        if hasMagProfile(gun) and (BridgeGunfight.rounds or 0) <= 0 then
            local loaded = BridgeGunRules.findLoadedMagazine(body, gun, items)
            local total = BridgeGunRules.magazineCount(body, gun)
            if loaded == nil and (tonumber(total) or 0) <= 0 then
                pcall(function() BridgeCallout.noSpare() end)
            end
        end
        return
    end
    pcall(function() BridgeCallout.outOfAmmo() end)
end


local function forceMeleeFallback(body)
    local announce = BridgeGunfight.meleeFallback ~= true
    if announce and BridgeFight ~= nil then
        BridgeFight.target = nil
        BridgeFight.state = "idle"
    end
    BridgeGunfight.stance = "melee"
    BridgeGunfight.meleeFallback = true
    BridgeGunfight.target = nil
    BridgeGunfight.blockSince = nil
    BridgeGunfight.blockSinceTarget = nil
    BridgeGunfight.state = "idle"
    BridgeGunfight.info = "out of ammo: melee fallback"
    BridgeGunfight.canMelee = true
    if announce then U.vlog("forced melee: no ammunition anywhere") end
end


local function outOfAmmo(body, items)
    BridgeGunfight.peek = nil
    if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
    clearNeedCache()
    clearAmmoPresence()
    BridgeGunfight.hasAmmoAt = nil
    BridgeGunfight.hasAmmoValue = nil
    BridgeGunfight.lowCheckAt = nil
    local first = BridgeGunfight.suspended ~= true
    BridgeGunfight.rounds = 0
    if BridgeGunfight.gunItem ~= nil then
        BridgeGunRules.setRounds(BridgeGunfight.gunItem, 0, true)
    end
    BridgeGunfight.canMelee = true
    BridgeGunfight.suspended = true
    BridgeGunfight.reloadStage = nil
    BridgeGunfight.reloadUntil = nil
    BridgeGunfight.reloadStageAt = nil
    BridgeGunfight.reloadStageTicks = 0
    BridgeGunfight.reloadMagId = nil
    BridgeGunfight.reloadRoundsLeft = 0
    BridgeGunfight.reloadNeed = 0
    BridgeGunfight.reloadSavedRounds = 0
    BridgeGunfight.reloadBaseRounds = 0
    clearReloadSpeed(body)
    BridgeGunfight.recheckAt = (Bridge.time or 0) + K.OOA_RECHECK
    BridgeGunfight.state = "idle"
    BridgeGunfight.target = nil
    BridgeGunfight.blockSince = nil
    BridgeGunfight.blockSinceTarget = nil
    BridgeGunfight.stow(body)
    U.clearBump(body)
    if first then
        local source = false
        local usable = BridgeGunfight.gun ~= nil
            and (not hasMagProfile(BridgeGunfight.gun) or BridgeData.optionOf(Bridge.store, "gunMagCare"))
        local found, pick = false, nil
        if usable then
            items = items or BridgeGunRules.itemsOf(body)
            found, pick = pcall(BridgeGunRules.findAmmoBox, body, BridgeGunfight.gun, items)
            source = found and pick ~= nil
        end
        local probe = ""
        if BridgeLog ~= nil and BridgeLog.on() then probe = ammoBoxProbe(body, BridgeGunfight.gun) end
        U.logf("ammo out probe: usable=%s found=%s pick=%s out=%s; %s",
            tostring(usable), tostring(found), tostring(pick and pick.type),
            tostring(pick and pick.out), probe)
        local home = false
        pcall(function() home = BridgeFetch ~= nil and type(BridgeFetch.hasAmmoStock) == "function" and BridgeFetch.hasAmmoStock(BridgeGunfight.gun) end)
        pcall(function() ammoOutLine(body, items) end)
    end
    U.log("out of ammo for " .. tostring(BridgeGunfight.gun and BridgeGunfight.gun.fullType or "?"))
    if trulyOutOfAmmo(body, items) then forceMeleeFallback(body) end
    return false
end

local function beginReload(body, args)
    local gun = BridgeGunfight.gun
    if body == nil or gun == nil then return false end
    local external = args.external == true
    local base = tonumber(args.base) or tonumber(args.rounds) or 0
    local need = tonumber(args.needed) or 0
    if need < 0 then need = 0 end
    BridgeGunfight.reloadBaseRounds = base
    BridgeGunfight.reloadSavedRounds = base
    BridgeGunfight.reloadRoundsLeft = external and 1 or need
    BridgeGunfight.reloadNeed = need
    BridgeGunfight.reloadFamily = args.family or gun.reloadFamily
    BridgeGunfight.reloadVirtual = args.virtual == true
    BridgeGunfight.reloadClientAmmo = args.clientAmmo == true
    BridgeGunfight.reloadTaken = 0
    BridgeGunfight.noAmmoUntil = nil
    BridgeGunfight.rounds = base
    if BridgeGunfight.gunItem ~= nil then
        BridgeGunRules.setRounds(BridgeGunfight.gunItem, base, true)
    end
    clearAmmoPresence()
    BridgeGunfight.state = "reload"
    pcall(function() BridgeCallout.reloading(external) end)
    if external then
        local baseTicks = (gun.reloadFamily == "rifle") and RELOAD.UNLOAD_RIFLE or RELOAD.UNLOAD_HANDGUN
        setReloadStage(body, "unload", U.stageTicks(baseTicks))
    else
        local per = RELOAD.ROUND_RIFLE
        if gun.reloadFamily == "shotgun" then per = RELOAD.ROUND_SHOTGUN
        elseif gun.reloadFamily == "revolver" then per = RELOAD.ROUND_REVOLVER end
        local total = gun.insertAll and (per * math.max(1, need)) or per
        setReloadStage(body, "load", U.stageTicks(total))
    end
    return true
end


local function startReload(body, t, idle)
    if BridgeGunfight.reloadStage ~= nil then return true end
    if idle == true and BridgeGunfight.manualEjectHoldActive(BridgeGunfight.gunItem) then return false end
    if transferHoldsReload(body) then return false end
    if reloadBlocked(body) then return false end
    if BridgeGunfight.reloadDoneAt ~= nil and (Bridge.time or 0) - BridgeGunfight.reloadDoneAt < 30 then
        return false
    end
    local gun = BridgeGunfight.gun
    if gun == nil or body == nil then return false end
    local rounds = BridgeGunfight.rounds or 0
    if BridgeGunfight.gunItem ~= nil then
        local actual = BridgeGunRules.roundsOf(BridgeGunfight.gunItem)
        if actual ~= rounds then
            rounds = actual
            BridgeGunfight.rounds = actual
        end
    end
    local maxAmmo = math.max(1, tonumber(gun.maxAmmo) or 1)
    if rounds > 0 then
        if idle ~= true then return false end
        if gun.magazineType ~= nil or gun.hasClipProfile == true then
            if rounds > math.floor(maxAmmo * 0.25) then return false end
        elseif rounds >= maxAmmo then
            return false
        end
    end
    local available = 0
    local items = BridgeGunRules.itemsOf(body)
    local magazine, count = nil, 0
    if hasMagProfile(gun) then
        magazine, count = BridgeGunRules.findLoadedMagazine(body, gun, items)
    end
    local external = false
    if gun.magazineType ~= nil then
        if magazine == nil then return outOfAmmo(body) end
        if rounds > 0 and count <= rounds then return false end
        external = true
    elseif magazine ~= nil and count > 0 then
        if rounds > 0 and count <= rounds then return false end
        external = true
    end
    if external then
        BridgeGunfight.reloadMagId = magazine:getID()
        BridgeGunfight.reloadRoundsLeft = 1
        BridgeGunfight.reloadNeed = count
        available = count
    else
        local _, total = BridgeGunRules.findLooseRounds(body, gun, maxAmmo, items)
        if total <= 0 then return outOfAmmo(body) end
        available = math.min(total, math.max(1, maxAmmo - rounds))
        if available <= 0 then return false end
        BridgeGunfight.reloadMagId = nil
        BridgeGunfight.reloadRoundsLeft = available
        BridgeGunfight.reloadNeed = available
    end
    BridgeGunfight.reloadSavedRounds = rounds
    BridgeGunfight.reloadBaseRounds = rounds
    BridgeGunfight.reloadFamily = gun.reloadFamily
    BridgeGunfight.reloadCancel = false
    BridgeGunfight.reloadStartedAt = Bridge.time
    applyReloadSpeed(body, U.reloadFactor())
    if Bridge ~= nil and Bridge.mp then
        BridgeGunfight.reloadStage = "wait"
        BridgeGunfight.reloadUntil = (Bridge.time or 0) + 180
        BridgeGunfight.state = "reload"
        tellReload("start", { rounds = available, available = available, external = external,
            idle = idle == true, saved = rounds })
    else
        if external then
            local base = (gun.reloadFamily == "rifle") and RELOAD.UNLOAD_RIFLE or RELOAD.UNLOAD_HANDGUN
            setReloadStage(body, "unload", U.stageTicks(base))
        else
            local per = RELOAD.ROUND_RIFLE
            if gun.reloadFamily == "shotgun" then per = RELOAD.ROUND_SHOTGUN
            elseif gun.reloadFamily == "revolver" then per = RELOAD.ROUND_REVOLVER end
            local total = gun.insertAll and (per * math.max(1, available)) or per
            setReloadStage(body, "load", U.stageTicks(total))
        end
        pcall(function() BridgeCallout.reloading(external) end)
        BridgeGunfight.state = "reload"
    end
    U.logf("reload start %s family=%s need=%d rounds=%d", tostring(gun.fullType),
        tostring(gun.reloadFamily), available, BridgeGunfight.rounds or 0)
    return true
end

local function advanceReload(body)
    local stage = BridgeGunfight.reloadStage
    local gun = BridgeGunfight.gun
    if stage == nil or gun == nil then return false end
    local mp = Bridge ~= nil and Bridge.mp
    local virtual = mp and BridgeGunfight.reloadVirtual == true
    local clientAmmo = mp and BridgeGunfight.reloadClientAmmo == true
    if stage == "unload" then
        if not mp or virtual then
            local hasClip = false
            if BridgeGunfight.gunItem ~= nil then
                pcall(function() hasClip = BridgeGunfight.gunItem:isContainsClip() == true end)
            end
            if gun.magazineType ~= nil and (hasClip or (BridgeGunfight.reloadSavedRounds or 0) > 0) then
                local ejected = false
                if BridgeGunRules.gunsmith ~= nil and BridgeGunfight.gunItem ~= nil then
                    ejected = BridgeGunRules.gunsmith.ejectMagazine(body, BridgeGunfight.gunItem) == true
                end
                if not ejected then
                    local stashed = BridgeGunRules.stashMagazine(body, gun, BridgeGunfight.reloadSavedRounds or 0, nil, nil, BridgeGunfight.gunItem)
                    if stashed ~= nil then
                        U.log(string.format("reload: ejected magazine id=%s rounds=%d",
                            tostring(stashed:getID()), BridgeGunRules.roundsOf(stashed)))
                    end
                end
            end
            if BridgeGunfight.gunItem ~= nil then
                BridgeGunRules.setRounds(BridgeGunfight.gunItem, 0, false)
                BridgeGunRules.ggsSyncCount(BridgeGunfight.gunItem)
            end
            BridgeGunfight.rounds = 0
            clearAmmoPresence()
        end
        local base = (gun.reloadFamily == "rifle") and RELOAD.LOAD_RIFLE or RELOAD.LOAD_HANDGUN
        setReloadStage(body, "load", U.stageTicks(base))
        return true
    end
    if stage == "load" then
        if BridgeGunfight.reloadMagId ~= nil and hasMagProfile(gun) then
            if not mp or virtual then
                local magazine = nil
                if BridgeGunfight.reloadMagId ~= nil then
                    pcall(function() magazine = BridgeGunRules.findItemById(body, BridgeGunfight.reloadMagId) end)
                end
                if magazine == nil then
                    cancelReload(body, "magazine gone")
                    return outOfAmmo(body)
                end
                local magId, magRounds, magCap, magType = nil, 0, 0, nil
                pcall(function() magId = magazine:getID() end)
                pcall(function() magType = magazine:getFullType() end)
                pcall(function() magCap = math.floor(tonumber(magazine:getMaxAmmo()) or 0) end)
                local isClip = type(gun.clipSet) == "table" and magType ~= nil and gun.clipSet[magType] == true
                magRounds = BridgeGunRules.roundsOf(magazine)
                BridgeGunfight.rounds = BridgeGunRules.insertMagazine(body, BridgeGunfight.gunItem, magazine, gun)
                if not isClip and magCap > 0 then
                    BridgeGunfight.maxAmmo = magCap
                    if gun ~= nil then gun.maxAmmo = magCap end
                    if BridgeGunfight.gunItem ~= nil then
                        pcall(function() BridgeGunfight.gunItem:setMaxAmmo(magCap) end)
                    end
                end
                if not isClip and magType ~= nil then
                    if gun ~= nil then gun.magazineType = magType end
                    if BridgeGunfight.gunItem ~= nil then
                        pcall(function() BridgeGunfight.gunItem:setMagazineType(magType) end)
                    end
                end
                if BridgeGunfight.gunItem ~= nil and BridgeGunRules.refreshStats ~= nil then
                    BridgeGunRules.refreshStats(gun, BridgeGunfight.gunItem)
                    BridgeGunfight.maxAmmo = tonumber(gun.maxAmmo) or BridgeGunfight.maxAmmo
                end
                U.logf("reload: inserted magazine id=%s type=%s rounds=%d cap=%d",
                    tostring(magId), tostring(magType or "-"), magRounds, magCap)
                clearAmmoPresence()
            end
            BridgeGunfight.reloadMagId = nil
            local base = (gun.reloadFamily == "rifle") and RELOAD.RACK_RIFLE or RELOAD.RACK_HANDGUN
            setReloadStage(body, "rack", U.stageTicks(base))
            return true
        end
        local got = 0
        local removedAmmo, removedType = nil, nil
        if not mp or clientAmmo then
            local removed = BridgeGunRules.removeOneLooseRound(body, gun)
            if removed == nil then
                cancelReload(body, "no rounds left")
                return outOfAmmo(body)
            end
            pcall(function() removedType = removed:getFullType() end)
            pcall(function() removedAmmo = removed:getAmmoType() end)
            got = 1
            if BridgeGunRules.gunsmith ~= nil and BridgeGunfight.gunItem ~= nil and type(removedType) == "string" then
                BridgeGunRules.gunsmith.addInternalRound(BridgeGunfight.gunItem, removedType)
            end
            BridgeGunfight.rounds = (BridgeGunfight.rounds or 0) + 1
            BridgeGunfight.reloadTaken = (BridgeGunfight.reloadTaken or 0) + 1
            clearAmmoPresence()
            if mp then U.tellLoadOne(removed) end
        else
            got = 1
        end
        BridgeGunfight.reloadRoundsLeft = math.max(0, (BridgeGunfight.reloadRoundsLeft or 0) - got)
        if BridgeSkills ~= nil and got > 0 then
            pcall(function() BridgeSkills.add("Reloading", got, "round") end)
        end
        local maxAmmo = tonumber(BridgeGunfight.maxAmmo) or 0
        if maxAmmo > 0 and BridgeGunfight.rounds > maxAmmo then BridgeGunfight.rounds = maxAmmo end
        if (not mp or clientAmmo) and BridgeGunfight.gunItem ~= nil then
            if removedAmmo ~= nil then
                pcall(function() BridgeGunfight.gunItem:setAmmoType(removedAmmo) end)
            end
            BridgeGunRules.setRounds(BridgeGunfight.gunItem, BridgeGunfight.rounds or 0, true)
            if BridgeGunRules.refreshStats ~= nil then
                BridgeGunRules.refreshStats(gun, BridgeGunfight.gunItem)
            end
            if type(removedType) == "string" then
                BridgeGunRules.ggsInsertLoadedRound(BridgeGunfight.gunItem, removedType)
            end
        end
        if BridgeGunfight.reloadRoundsLeft > 0 then
            local per = RELOAD.ROUND_RIFLE
            if gun.reloadFamily == "shotgun" then per = RELOAD.ROUND_SHOTGUN
            elseif gun.reloadFamily == "revolver" then per = RELOAD.ROUND_REVOLVER end
            setReloadStage(body, "load", U.stageTicks(per))
            return true
        end
        if (not mp or clientAmmo) and BridgeGunfight.rounds <= 0 then
            cancelReload(body, "no rounds loaded")
            return outOfAmmo(body)
        end
        if mp and not virtual and got <= 0 then
            cancelReload(body, "no rounds loaded")
            return outOfAmmo(body)
        end
        local base = (gun.reloadFamily == "rifle_nomag") and RELOAD.RACK_RIFLE or RELOAD.RACK_HANDGUN
        if gun.reloadFamily == "shotgun" or gun.reloadFamily == "revolver" then base = RELOAD.RACK_HANDGUN end
        setReloadStage(body, "rack", U.stageTicks(base))
        return true
    end
    if stage == "rack" then
        return finishReload(body)
    end
    return finishReload(body)
end

function BridgeGunfight.finishManualEject(body)
    local item = nil
    if body ~= nil and BridgeGunfight.ejectItemId ~= nil then
        pcall(function() item = BridgeGunRules.findItemById(body, BridgeGunfight.ejectItemId) end)
    end
    if item == nil and handAlive(BridgeGunfight.ejectItem) then item = BridgeGunfight.ejectItem end
    local isAssigned = item ~= nil and BridgeGunfight.assignedId ~= nil
        and item:getID() == BridgeGunfight.assignedId
    if item == nil then
        U.log("manual eject: gun gone")
        BridgeGunfight.ejectOnly = false
        BridgeGunfight.ejectItemId = nil
        BridgeGunfight.ejectItem = nil
        BridgeGunfight.ejectDesc = nil
        BridgeGunfight.ejectFamily = nil
        BridgeGunfight.ejectApplied = false
        BridgeGunfight.ejectPerRound = false
        BridgeGunfight.ejectRoundsLeft = 0
        BridgeGunfight.ejectRoundTicks = nil
        BridgeGunfight.reloadStage = nil
        BridgeGunfight.reloadStageAt = nil
        BridgeGunfight.reloadStageTicks = 0
        BridgeGunfight.reloadUntil = nil
        BridgeGunfight.state = "idle"
        if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
        clearReloadSpeed(body)
        U.clearBump(body)
        return false
    end

    if BridgeGunfight.ejectPerRound then
        local mp = Bridge ~= nil and Bridge.mp == true
        if not mp then
            local guard = 0
            while guard < 64 do
                local leftover = nil
                pcall(function() leftover = BridgeGunRules.roundsOf(item) end)
                if (tonumber(leftover) or 0) <= 0 then break end
                local roundItem = nil
                pcall(function() roundItem = BridgeGunRules.popGunRound(body, item) end)
                if roundItem == nil then break end
                BridgeGunRules.placeItem(body, roundItem)
                guard = guard + 1
            end
            if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
            if BridgeGunRules.roundsOf(item) > 0 then BridgeGunRules.setRounds(item, 0, false) end
            BridgeGunRules.ggsSyncCount(item)
        end
        if mp then
            tellReload("ejectDone", { itemId = item:getID(), perRound = true })
        elseif isAssigned then
            BridgeGunfight.rounds = 0
            clearAmmoPresence()
            BridgeGunfight.manualEjectHold = true
            BridgeGunfight.manualEjectGunId = item:getID()
            BridgeGunfight.manualEjectMagId = nil
            BridgeGunfight.manualEjectAt = Bridge.time or 0
        end
        U.logf("manual unload done %s rounds=%d assigned=%s",
            tostring(BridgeGunfight.ejectDesc and BridgeGunfight.ejectDesc.fullType or "?"),
            BridgeGunRules.roundsOf(item), tostring(isAssigned))
        BridgeGunfight.ejectOnly = false
        BridgeGunfight.ejectItemId = nil
        BridgeGunfight.ejectItem = nil
        BridgeGunfight.ejectDesc = nil
        BridgeGunfight.ejectFamily = nil
        BridgeGunfight.ejectApplied = false
        BridgeGunfight.ejectPerRound = false
        BridgeGunfight.ejectRoundsLeft = 0
        BridgeGunfight.ejectRoundTicks = nil
        BridgeGunfight.reloadStage = nil
        BridgeGunfight.reloadStageAt = nil
        BridgeGunfight.reloadStageTicks = 0
        BridgeGunfight.reloadUntil = nil
        BridgeGunfight.state = "idle"
        if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
        clearReloadSpeed(body)
        U.clearBump(body)
        return false
    end

    local rounds = BridgeGunRules.roundsOf(item)
    local ammoList = BridgeGunRules.ammoListOf(item)
    local magId = nil

    local desc = BridgeGunfight.ejectMagDesc(item, BridgeGunfight.ejectDesc)
    local ejected = false
    if BridgeGunRules.gunsmith ~= nil then
        pcall(function() ejected = BridgeGunRules.gunsmith.ejectMagazine(body, item) == true end)
    end
    local magazine = nil
    if not ejected then
        magazine = BridgeGunRules.stashMagazine(body, desc, rounds, nil, ammoList, item)
    end
    if magazine ~= nil then magId = magazine:getID() end
    if ejected or magazine ~= nil then
        BridgeGunRules.setRounds(item, 0, false)
        BridgeGunRules.ggsSyncCount(item)
        if isAssigned then
            BridgeGunfight.rounds = 0
            clearAmmoPresence()
        end
        U.logf("manual eject done %s rounds=%d mag=%s", tostring(desc.fullType), rounds, tostring(magId or "-"))
        if isAssigned then
            BridgeGunfight.manualEjectHold = true
            BridgeGunfight.manualEjectGunId = item:getID()
            BridgeGunfight.manualEjectMagId = magId
            BridgeGunfight.manualEjectAt = Bridge.time or 0
            if Bridge ~= nil and Bridge.mp then
                local fullType = (BridgeGunfight.gun and BridgeGunfight.gun.fullType) or desc.fullType
                tellServer(fullType, BridgeGunfight.assignedId, 0)
            end
        end
    else
        U.log("manual eject failed: no magazine created")
    end

    BridgeGunfight.ejectOnly = false
    BridgeGunfight.ejectItemId = nil
    BridgeGunfight.ejectItem = nil
    BridgeGunfight.ejectDesc = nil
    BridgeGunfight.ejectFamily = nil
    BridgeGunfight.ejectApplied = false
    BridgeGunfight.reloadStage = nil
    BridgeGunfight.reloadStageAt = nil
    BridgeGunfight.reloadStageTicks = 0
    BridgeGunfight.reloadUntil = nil
    BridgeGunfight.state = "idle"
    if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
    clearReloadSpeed(body)
    U.clearBump(body)
    return false
end


local function reloadMoving()
    if BridgeGunfight.reloadFleeMoving or BridgeGunfight.standoffMoving then return true end
    if BridgeMove == nil or BridgeMove.redMoving ~= true then return false end
    if Bridge == nil or Bridge.mode ~= "follow" then return false end
    return BridgeFight == nil or BridgeFight.target == nil
end

local function reloadTick(body)
    if BridgeGunfight.reloadStage == nil then return false end
    if BridgeGunfight.ejectOnly then
        if BridgeGunfight.reloadStage == "wait" then
            if (Bridge.time or 0) >= (BridgeGunfight.reloadUntil or 0) then
                cancelReload(body, "server eject timeout")
                return false
            end
            return true
        end
        local done = U.actionElapsed(BridgeGunfight.reloadStageAt, BridgeGunfight.reloadStageTicks)
        if not done then
            local fin = false
            local okFin, finVal = pcall(body.getVariableBoolean, body, FIRE.VAR)
            if okFin then fin = finVal == true end
            if fin then done = true end
        end
        if not done then
            if not reloadMoving() then
                maintenancePlant(body, U.bumpName(BridgeGunfight.reloadStage,
                    BridgeGunfight.ejectFamily or BridgeGunfight.reloadFamily))
            end
            return true
        end
        if BridgeGunfight.ejectPerRound then
            local item = nil
            if BridgeGunfight.ejectItemId ~= nil then
                pcall(function() item = BridgeGunRules.findItemById(body, BridgeGunfight.ejectItemId) end)
            end
            if item == nil and handAlive(BridgeGunfight.ejectItem) then item = BridgeGunfight.ejectItem end
            if item == nil then
                cancelReload(body, "unload: gun gone")
                return false
            end
            local isAssigned = BridgeGunfight.assignedId ~= nil
                and item:getID() == BridgeGunfight.assignedId
            local remaining = 0
            if Bridge ~= nil and Bridge.mp then
                pcall(function()
                    sendClientCommand(BridgeData.owner(), "Bridge", "gunUnloadOne", { itemId = item:getID() })
                end)
                remaining = math.max(0, (tonumber(BridgeGunfight.ejectRoundsLeft) or 0) - 1)
                if isAssigned then
                    BridgeGunfight.rounds = math.max(0, (tonumber(BridgeGunfight.rounds) or 0) - 1)
                    clearAmmoPresence()
                end
            else
                local roundItem, left = BridgeGunRules.popGunRound(body, item)
                if roundItem == nil then
                    cancelReload(body, "unload: no round")
                    return false
                end
                BridgeGunRules.placeItem(body, roundItem)
                if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
                remaining = tonumber(left) or 0
                if isAssigned then
                    BridgeGunfight.rounds = remaining
                    clearAmmoPresence()
                end
                U.logf("manual unload round %s left=%d", tostring(roundItem:getFullType()), remaining)
            end
            BridgeGunfight.ejectRoundsLeft = remaining
            if remaining > 0 then
                local ticks = tonumber(BridgeGunfight.ejectRoundTicks) or 0
                if ticks <= 0 then
                    ticks = U.stageTicks(BridgeGunfight.unloadRoundTicks(BridgeGunfight.ejectDesc))
                    BridgeGunfight.ejectRoundTicks = ticks
                end
                setReloadStage(body, "unload", ticks, BridgeGunfight.ejectDesc, BridgeGunfight.ejectFamily)
                return true
            end
            return BridgeGunfight.finishManualEject(body)
        end
        return BridgeGunfight.finishManualEject(body)
    end
    if BridgeGunfight.reloadStage == "wait" then
        if (Bridge.time or 0) >= (BridgeGunfight.reloadUntil or 0) then
            cancelReload(body, "server start timeout")
            return false
        end
        return true
    end
    local done = U.actionElapsed(BridgeGunfight.reloadStageAt, BridgeGunfight.reloadStageTicks)
    if not done then
        local fin = false
        local okFin, finVal = pcall(body.getVariableBoolean, body, FIRE.VAR)
        if okFin then fin = finVal == true end
        if fin then done = true end
    end
    if not done then
        if not reloadMoving() then
            maintenancePlant(body, U.bumpName(BridgeGunfight.reloadStage, BridgeGunfight.reloadFamily))
        end
        return true
    end
    if Bridge ~= nil and Bridge.verbose and BridgeGunfight.reloadStageAt ~= nil then
        local real = (Bridge.time or 0) - BridgeGunfight.reloadStageAt
        U.vlog(string.format("reload stage %s done real=%.1f eff=%.1f",
            tostring(BridgeGunfight.reloadStage), real, real * U.speedMult()))
    end
    return advanceReload(body)
end


function BridgeGunfight.fastForwardTick(body)
    if Bridge == nil or Bridge.mp or body == nil then return false end
    if BridgeGunfight.body ~= nil and BridgeGunfight.body ~= body then return false end
    if BridgeGunfight.reloadStage ~= nil then
        if BridgeGunfight.reloadStage == "wait" then return false end
        return reloadTick(body)
    end
    if BridgeGunfight.ammoItem ~= nil then
        return ammoOpenTick(body)
    end
    if BridgeGunfight.magCareStage ~= nil then
        return advanceMagCare(body, BridgeGunfight.gun)
    end
    return false
end


function BridgeGunfight.releaseForFollow(body, why)
    if BridgeGunfight.fireUntil ~= nil or BridgeGunfight.pendingShot ~= nil then return false end
    local wasHold = BridgeGunfight.followHold == true
    clearAmmoPresence()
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
    clearAmmoPresence()
end


function BridgeGunfight.followTick(body)
    if body == nil then return false end
    if BridgeGunfight.reloadStage ~= nil then
        if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
        return reloadTick(body) == true
    end
    if BridgeGunfight.ammoItem ~= nil then
        if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
        return ammoOpenTick(body) == true
    end
    if BridgeGunfight.magCareStage ~= nil then
        local ok, busy = pcall(function() return magazineCare(body, BridgeGunfight.gun, true) == true end)
        return ok and busy == true
    end
    if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
    return false
end


local function standoffClear(body, x, y, z)
    local ok = false
    if BridgeFight == nil or BridgeFight.clearAt == nil then return false end
    pcall(function() ok = BridgeFight.clearAt(body, x, y, z) == true end)
    return ok
end


local function standoffLeash(mode)
    return (tonumber(mode and mode.leash) or 999) * GUN.STANDOFF_LEASH_MULT
end


local function standoffWithinLeash(red, x, y, leash)
    if red == nil then return false end
    local dx, dy = x - red:getX(), y - red:getY()
    return dx * dx + dy * dy <= leash * leash
end


local function crowdDanger(S)
    if S == nil then return false end
    local sectors = S.sectorNCrowd or 0
    local opposite = S.oppositeCrowd or 0
    local press = S.pressN or 0
    return sectors >= GUN.CROWD_SECTORS
        or opposite >= GUN.CROWD_OPPOSITE
        or (sectors >= 4 and press >= 2)
end
BridgeGunfight.crowdDanger = crowdDanger


local function meleeEligible(body)
    if BridgeData.optionOf(Bridge.store, "gunMelee") ~= true then return false end
    if not swingRecoveryReady() or not meleeReady(body) then return false end
    local locked = BridgeGunfight.lastGunAt ~= nil
        and (Bridge.time or 0) - BridgeGunfight.lastGunAt < GUN.TO_MELEE
    return not locked
end


local function standoffMeleeEligible(body, S)
    if not meleeEligible(body) then return false end
    local held = BridgeGunfight.target
    if held ~= nil and blockedBy(body, held) ~= nil then
        if BridgeFight.reachable ~= nil and not BridgeFight.reachable(body, held) then return false end
        return true
    end
    local z = S.standThreat
    if z == nil or (S.standD or 999) > BridgeGunRules.MIN_RANGE then return false end
    if BridgeFight.reachable ~= nil and not BridgeFight.reachable(body, z) then return false end
    return true
end


local function reloadFleePlayerSafe(body, red, threat)
    if threat == nil then return true end
    if U.dist(red, threat) < RELOAD.FLEE_PLAYER_SAFE then return false end
    local off = 99
    pcall(function()
        off = BridgeGunRules.pointSegment(threat:getX(), threat:getY(),
            body:getX(), body:getY(), red:getX(), red:getY()) or 99
    end)
    if off < 1.2 then return false end
    local clear = false
    pcall(function() clear = BridgeMove.lineClear(body, red:getX(), red:getY(), red:getZ()) == true end)
    return clear
end


local function reloadFleeGoal(body, red, S, mode)
    local threat = S.standThreat
    local crowd = crowdDanger(S)
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local rx, ry = red:getX(), red:getY()
    local normalLeash = tonumber(mode and mode.leash) or 999
    local pd0 = U.dist(body, red)
    local safePlayer = reloadFleePlayerSafe(body, red, threat)
    if threat ~= nil and U.dist(body, threat) >= RELOAD.FLEE_SAFE and not crowd
            and (not safePlayer or pd0 <= 3.0) then
        return nil, nil, "safe"
    end
    if threat == nil and not crowd and pd0 <= 3.0 then
        return nil, nil, "safe"
    end
    if safePlayer then
        local ddx, ddy = rx - bx, ry - by
        local pd = math.sqrt(ddx * ddx + ddy * ddy)
        if pd > 0.001 then
            local step = math.min(3.5, math.max(0, pd - RELOAD.FLEE_PLAYER_GAP))
            if step >= 0.6 then
                local x, y = bx + ddx / pd * step, by + ddy / pd * step
                if standoffClear(body, x, y, bz) and standoffWithinLeash(red, x, y, normalLeash) then
                    return x, y, "player"
                end
            elseif pd <= RELOAD.FLEE_PLAYER_GAP + 0.6 then
                return nil, nil, "safe"
            end
            local px, py = -ddy / pd, ddx / pd
            local side = BridgeGunfight.reloadFleeSide or 1
            for _, s in ipairs({ side, -side }) do
                local lx, ly = bx + px * 3.0 * s, by + py * 3.0 * s
                if standoffClear(body, lx, ly, bz) and standoffWithinLeash(red, lx, ly, normalLeash) then
                    BridgeGunfight.reloadFleeSide = s
                    return lx, ly, "lateral"
                end
            end
        end
    end
    local leash = standoffLeash(mode)
    if threat ~= nil then
        local dx, dy = bx - threat:getX(), by - threat:getY()
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 0.001 then
            local x, y = bx + dx / len * RELOAD.FLEE_GOAL, by + dy / len * RELOAD.FLEE_GOAL
            if standoffClear(body, x, y, bz) and standoffWithinLeash(red, x, y, leash) then
                return x, y, "threat"
            end
            local px, py = -dy / len, dx / len
            local side = BridgeGunfight.reloadFleeSide or 1
            for _, s in ipairs({ side, -side }) do
                local lx, ly = bx + px * RELOAD.FLEE_GOAL * s, by + py * RELOAD.FLEE_GOAL * s
                if standoffClear(body, lx, ly, bz) and standoffWithinLeash(red, lx, ly, leash) then
                    BridgeGunfight.reloadFleeSide = s
                    return lx, ly, "lateral"
                end
            end
        end
        return nil, nil, "blocked"
    end
    local sx, sy = S.pushX, S.pushY
    local slen = math.sqrt(sx * sx + sy * sy)
    if slen > 0.001 then
        local x, y = bx + sx / slen * RELOAD.FLEE_GOAL, by + sy / slen * RELOAD.FLEE_GOAL
        if standoffClear(body, x, y, bz) and standoffWithinLeash(red, x, y, leash) then
            return x, y, "threat"
        end
    end
    local cx, cy = S.cx, S.cy
    if cx ~= nil then
        local dx, dy = bx - cx, by - cy
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 0.001 then
            local x, y = bx + dx / len * RELOAD.FLEE_GOAL, by + dy / len * RELOAD.FLEE_GOAL
            if standoffClear(body, x, y, bz) and standoffWithinLeash(red, x, y, leash) then
                return x, y, "threat"
            end
        end
    end
    return nil, nil, "blocked"
end


local function clearReloadFleeMove(body)
    if BridgeMove ~= nil then
        if body ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
        BridgeMove.moving = false
        BridgeMove.steering = false
    end
    BridgeGunfight.reloadFleeMoving = false
    BridgeGunfight.moving = false
    BridgeGunfight.reloadFleeGoalX, BridgeGunfight.reloadFleeGoalY, BridgeGunfight.reloadFleeGoalZ = nil, nil, nil
    BridgeGunfight.reloadFleeStartX, BridgeGunfight.reloadFleeStartY = nil, nil
    BridgeGunfight.reloadFleeGoalAt = nil
    BridgeGunfight.reloadFleeNav = nil
end


local function reloadFleeMove(body, red, mode, S)
    if BridgeMove == nil then return false end
    if S == nil then S = { pushX = 0, pushY = 0, standD = -1 } end
    local now = Bridge.time or 0
    if now < (BridgeGunfight.reloadFleeHoldUntil or 0) then
        clearReloadFleeMove(body)
        return false
    end
    local threat = S.standThreat
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local gx, gy = BridgeGunfight.reloadFleeGoalX, BridgeGunfight.reloadFleeGoalY
    local reached = false
    if gx ~= nil then
        local dx, dy = gx - bx, gy - by
        reached = (dx * dx + dy * dy) < 0.36
    end
    local stuck = false
    if BridgeGunfight.reloadFleeStartX ~= nil
            and now >= (BridgeGunfight.reloadFleeStuckAt or now) + RELOAD.FLEE_STUCK then
        local sx, sy = BridgeGunfight.reloadFleeStartX, BridgeGunfight.reloadFleeStartY
        local dx, dy = bx - sx, by - sy
        stuck = (dx * dx + dy * dy) < 0.16
    end
    local playerMoved = false
    if BridgeGunfight.reloadFleeGoalPlayerX == nil then
        playerMoved = true
    else
        local dx = red:getX() - BridgeGunfight.reloadFleeGoalPlayerX
        local dy = red:getY() - BridgeGunfight.reloadFleeGoalPlayerY
        playerMoved = dx * dx + dy * dy > 4.0
    end
    local threatMoved = false
    if threat == nil then
        threatMoved = BridgeGunfight.reloadFleeGoalThreatX ~= nil
    elseif BridgeGunfight.reloadFleeGoalThreatX == nil then
        threatMoved = true
    else
        local dx = threat:getX() - BridgeGunfight.reloadFleeGoalThreatX
        local dy = threat:getY() - BridgeGunfight.reloadFleeGoalThreatY
        threatMoved = dx * dx + dy * dy > 4.0
    end
    local stale = now >= (BridgeGunfight.reloadFleeGoalAt or 0) + RELOAD.FLEE_REPLAN

    local function storeGoal(nx, ny, nsrc)
        BridgeGunfight.reloadFleeGoalSource = nsrc
        BridgeGunfight.reloadFleeGoalX, BridgeGunfight.reloadFleeGoalY, BridgeGunfight.reloadFleeGoalZ = nx, ny, bz
        BridgeGunfight.reloadFleeGoalAt = now
        BridgeGunfight.reloadFleeGoalPlayerX, BridgeGunfight.reloadFleeGoalPlayerY = red:getX(), red:getY()
        if threat ~= nil then
            BridgeGunfight.reloadFleeGoalThreatX, BridgeGunfight.reloadFleeGoalThreatY = threat:getX(), threat:getY()
        else
            BridgeGunfight.reloadFleeGoalThreatX, BridgeGunfight.reloadFleeGoalThreatY = nil, nil
        end
        BridgeGunfight.reloadFleeStartX, BridgeGunfight.reloadFleeStartY = bx, by
        BridgeGunfight.reloadFleeStuckAt = now
        if BridgeRoute ~= nil and BridgeRoute.newState ~= nil then
            BridgeGunfight.reloadFleeNav = BridgeRoute.newState()
            BridgeGunfight.reloadFleeNav.progressAt = now
            BridgeGunfight.reloadFleeNav.since = now
        end
    end

    if gx == nil or reached or stuck or stale or playerMoved or threatMoved then
        local nx, ny, nsrc = reloadFleeGoal(body, red, S, mode)
        if nx == nil then
            clearReloadFleeMove(body)
            if nsrc == "blocked" then
                BridgeGunfight.reloadFleeFails = (BridgeGunfight.reloadFleeFails or 0) + 1
                U.vlog(string.format("reload flee blocked fails=%d", BridgeGunfight.reloadFleeFails))
                if BridgeGunfight.reloadFleeFails >= 2 then
                    BridgeGunfight.reloadFleeHoldUntil = now + 60
                    BridgeGunfight.reloadFleeFails = 0
                end
            end
            return false
        end
        if stuck then
            BridgeGunfight.reloadFleeFails = (BridgeGunfight.reloadFleeFails or 0) + 1
            U.vlog(string.format("reload flee stuck fails=%d", BridgeGunfight.reloadFleeFails))
            if BridgeGunfight.reloadFleeFails >= 2 then
                BridgeGunfight.reloadFleeHoldUntil = now + 60
                BridgeGunfight.reloadFleeFails = 0
                clearReloadFleeMove(body)
                return false
            end
        end
        if BridgeGunfight.reloadFleeGoalSource ~= nsrc then
            U.vlog(string.format("reload flee goal %s player=%.1f threat=%.1f",
                tostring(nsrc), U.dist(body, red), S.standD or -1))
        end
        storeGoal(nx, ny, nsrc)
        gx, gy = nx, ny
    end
    if not standoffClear(body, gx, gy, bz) then
        local nx, ny, nsrc = reloadFleeGoal(body, red, S, mode)
        if nx == nil then
            clearReloadFleeMove(body)
            return false
        end
        storeGoal(nx, ny, nsrc)
        gx, gy = nx, ny
    end
    if not standoffWithinLeash(red, gx, gy, standoffLeash(mode)) then
        clearReloadFleeMove(body)
        return false
    end

    local nav = BridgeGunfight.reloadFleeNav
    if nav ~= nil and BridgeRoute ~= nil then
        local goalD = math.sqrt(BridgeGunRules.dist2(body:getX(), body:getY(), gx, gy))
        if nav.bestD == nil or goalD < nav.bestD - 0.3 then
            nav.bestD = goalD
            nav.progressAt = now
            nav.pathFails = 0
        end
        local stall = BridgeRoute.stall(body, nav, {
            ticks = 90,
            move = 0.3,
            exempt = function()
                return BridgeMove.pendingClimb ~= nil or BridgeMove.cross ~= nil
                    or BridgeMove.doorAct ~= nil or BridgeMove.window ~= nil
                    or now < (BridgeMove.climbUntil or 0)
            end,
        })
        if stall == "stalled" then
            local px, py = nil, nil
            pcall(function()
                local point = BridgeRoute.detour(body, gx, gy, bz, nav, { step = 1.6, ticks = 150 })
                if point ~= nil then px, py = point.x, point.y end
            end)
            local safe = px ~= nil and standoffClear(body, px, py, bz)
                and standoffWithinLeash(red, px, py, standoffLeash(mode))
            if safe and threat ~= nil then
                local td0 = U.dist(body, threat)
                local tdp = math.sqrt(BridgeGunRules.dist2(px, py, threat:getX(), threat:getY()))
                if tdp < td0 - 0.25 then safe = false end
            end
            if safe then
                BridgeGunfight.reloadFleeGoalX, BridgeGunfight.reloadFleeGoalY, BridgeGunfight.reloadFleeGoalZ = px, py, bz
                BridgeGunfight.reloadFleeStartX, BridgeGunfight.reloadFleeStartY = bx, by
                BridgeGunfight.reloadFleeStuckAt = now
                BridgeGunfight.reloadFleeGoalAt = now
                BridgeGunfight.reloadFleeGoalPlayerX, BridgeGunfight.reloadFleeGoalPlayerY = red:getX(), red:getY()
                if threat ~= nil then
                    BridgeGunfight.reloadFleeGoalThreatX, BridgeGunfight.reloadFleeGoalThreatY = threat:getX(), threat:getY()
                end
                nav.bestD = nil
                nav.progressAt = now
                gx, gy = px, py
                U.vlog(string.format("reload flee detour %.1f,%.1f", px, py))
            else
                BridgeGunfight.reloadFleeFails = (BridgeGunfight.reloadFleeFails or 0) + 1
                U.vlog(string.format("reload flee detour blocked fails=%d", BridgeGunfight.reloadFleeFails))
                if BridgeGunfight.reloadFleeFails >= 2 then
                    BridgeGunfight.reloadFleeHoldUntil = now + 60
                    BridgeGunfight.reloadFleeFails = 0
                    clearReloadFleeMove(body)
                end
                return false
            end
        end
        local pf = BridgeRoute.notePathFail(nav, { limit = 2 })
        if pf == "failed" then
            U.vlog("reload flee path failed " .. tostring(BridgeRoute.blockedReason()))
            BridgeGunfight.reloadFleeHoldUntil = now + 60
            clearReloadFleeMove(body)
            return false
        end
        local prog = BridgeRoute.progress(nav, { noProgress = 300, timeout = 600 })
        if prog == "timeout" then
            U.vlog("reload flee no progress " .. tostring(BridgeRoute.blockedReason()))
            BridgeGunfight.reloadFleeHoldUntil = now + 60
            clearReloadFleeMove(body)
            return false
        end
    end

    BridgeMove.walkType = "Walk"
    pcall(function() body:setAnimatingBackwards(false) end)
    pcall(function() BridgeMove.goToward(body, gx, gy, bz, true) end)
    local busy = BridgeMove.moving == true or BridgeMove.pathing == true
        or BridgeMove.pendingClimb ~= nil or BridgeMove.cross ~= nil
        or BridgeMove.doorAct ~= nil or now < (BridgeMove.climbUntil or 0)
    if not busy then
        BridgeGunfight.reloadFleeMoving = false
        BridgeGunfight.moving = false
        return false
    end
    BridgeGunfight.reloadFleeMoving = true
    BridgeGunfight.moving = true
    BridgeGunfight.state = "reload-flee"
    BridgeGunfight.info = string.format("reload flee %.1f", S.standD or 0)
    return true
end


local function reloadFleeTick(body, red, mode, S)
    if not BridgeGunfight.reloadFlee then return false end
    if not reloadFleeNeeded(body) then
        BridgeGunfight.reloadFlee = false
        BridgeGunfight.reloadFleeMoving = false
        return false
    end
    local threatNear = S ~= nil and (S.standThreat ~= nil or crowdDanger(S))
    if BridgeGunfight.ammoItem ~= nil then
        pcall(function() ammoOpenTick(body) end)
    elseif BridgeGunfight.magCareStage ~= nil then
        if BridgeGunfight.reloadStage ~= nil then
            pcall(function() cancelReload(body, "magazine care") end)
        end
        BridgeGunfight.state = "idle"
        pcall(function() magazineCare(body, BridgeGunfight.gun, true) end)
    elseif BridgeGunfight.reloadStage == nil then
        local items = BridgeGunRules.itemsOf(body)
        local magazine = BridgeGunRules.findLoadedMagazine(body, BridgeGunfight.gun, items)
        if magazine ~= nil then
            if not BridgeGunfight.drawn then pcall(function() BridgeGunfight.draw(body) end) end
            pcall(function() startReload(body, nil, false) end)
            if BridgeGunfight.reloadStage == nil then BridgeGunfight.canMelee = false end
        else
            BridgeGunfight.state = "idle"
            local care = false
            pcall(function() care = magazineCare(body, BridgeGunfight.gun, true) == true end)
            if not care and BridgeGunfight.magCareStage == nil then
                pcall(function() startAmmoOpen(body, true, nil, true) end)
            end
        end
    else
        pcall(function() reloadTick(body) end)
    end
    BridgeGunfight.canMelee = false
    local busyStage = BridgeGunfight.ammoItem ~= nil or BridgeGunfight.magCareStage ~= nil
        or BridgeGunfight.reloadStage ~= nil
    local nowTick = Bridge.time or 0
    if busyStage then
        BridgeGunfight.reloadFleeIdleAt = nil
    elseif BridgeGunfight.reloadFleeIdleAt == nil then
        BridgeGunfight.reloadFleeIdleAt = nowTick
    elseif nowTick - BridgeGunfight.reloadFleeIdleAt >= 180 then
        BridgeGunfight.reloadFlee = false
        BridgeGunfight.reloadFleeMoving = false
        BridgeGunfight.reloadFleeIdleAt = nil
        BridgeGunfight.moving = false
        BridgeGunfight.state = "idle"
        if BridgeMove ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
        U.logf("reload flee abort: no reload progress")
        return false
    end
    local playerPull = U.dist(body, red) > math.max(3.0, RELOAD.FLEE_PLAYER_GAP + 0.6)
    if threatNear or playerPull then
        reloadFleeMove(body, red, mode, S)
    else
        if BridgeGunfight.reloadFleeMoving then
            U.vlog("reload flee hold: no threat near")
        end
        clearReloadFleeMove(body)
        BridgeGunfight.state = "idle"
    end
    if (BridgeGunfight.rounds or 0) > 0 or not BridgeGunfight.hasPrepAmmo(body) then
        BridgeGunfight.reloadFlee = false
        clearReloadFleeMove(body)
        if BridgeLog ~= nil and BridgeLog.on() then
            U.logf("reload flee end rounds=%d ammo=%s", BridgeGunfight.rounds or 0,
                tostring(BridgeGunfight.hasPrepAmmo(body)))
        end
    end
    return true
end


local function beginFenceClimb(body, dir, why)
    if BridgeMove == nil then return false end
    pcall(function() BridgeMove.askClimb(body, "fence", nil) end)
    if BridgeMove.pendingClimb ~= nil and dir ~= nil then
        BridgeMove.pendingClimb.dir = dir
    end
    BridgeGunfight.fenceApproachUntil = nil
    BridgeGunfight.fenceApproachTarget = nil
    BridgeGunfight.climbHoldUntil = (Bridge.time or 0) + 180
    BridgeGunfight.climbOwner = true
    BridgeGunfight.standoffMoving = false
    BridgeGunfight.moving = false
    BridgeGunfight.state = "climb"
    BridgeGunfight.info = "fence climb: " .. tostring(why)
    if BridgeFight ~= nil and BridgeFight.endGunStep ~= nil then
        pcall(BridgeFight.endGunStep, body)
    end
    U.vlog("fence climb " .. tostring(why))
    return true
end


local function tryEscapeClimb(body, red, threat, mode)
    if BridgeMove == nil or threat == nil or IsoDirections == nil then return false end
    if BridgeMove.pendingClimb ~= nil then return false end
    local cell = getCell()
    if cell == nil then return false end
    local cur = body:getCurrentSquare()
    if cur == nil then return false end
    local td = U.dist(body, threat)
    local normalLeash = tonumber(mode and mode.leash) or 999
    local best, bestScore = nil, nil
    local dirs = {
        { 1, 0, IsoDirections.E },
        { -1, 0, IsoDirections.W },
        { 0, 1, IsoDirections.S },
        { 0, -1, IsoDirections.N },
    }
    for _, e in ipairs(dirs) do
        local nx, ny = cur:getX() + e[1], cur:getY() + e[2]
        local nextSq = cell:getGridSquare(nx, ny, cur:getZ())
        if nextSq ~= nil then
            local kind = nil
            pcall(function() kind = BridgeMove.edgeBetween(body, cur, nextSq) end)
            if kind == "fence" then
                local free, safe = false, false
                pcall(function() free = nextSq:isFree(false) == true end)
                pcall(function() safe = BridgeMove.vaultSafe(body, cur, nextSq) == true end)
                if free and safe then
                    local lx, ly = nx + 0.5, ny + 0.5
                    local nd = math.sqrt((lx - threat:getX()) ^ 2 + (ly - threat:getY()) ^ 2)
                    local pd = math.sqrt((lx - red:getX()) ^ 2 + (ly - red:getY()) ^ 2)
                    if nd >= td - 0.25 and pd <= normalLeash * 1.5 then
                        local score = nd - pd * 0.05
                        if bestScore == nil or score > bestScore then
                            best, bestScore = e, score
                        end
                    end
                end
            end
        end
    end
    if best == nil then return false end
    return beginFenceClimb(body, best[3], "escape")
end


local function climbTick(body)
    local now = Bridge.time or 0
    if BridgeMove == nil then return false end
    if BridgeGunfight.climbOwner ~= true then
        if BridgeGunfight.climbHoldUntil ~= nil and now >= BridgeGunfight.climbHoldUntil then
            BridgeGunfight.climbHoldUntil = nil
        end
        return false
    end
    if BridgeMove.pendingClimb ~= nil then
        pcall(function() BridgeMove.climbStep(body) end)
        BridgeGunfight.climbHoldUntil = math.max(BridgeGunfight.climbHoldUntil or 0, now + 60)
        BridgeGunfight.canMelee = false
        BridgeGunfight.state = "climb"
        BridgeGunfight.moving = false
        return true
    end
    local hold = BridgeGunfight.climbHoldUntil
    if hold ~= nil and now < hold then
        if now < (BridgeMove.climbUntil or 0) then
            BridgeGunfight.canMelee = false
            BridgeGunfight.state = "climb"
            BridgeGunfight.moving = false
            return true
        end
        BridgeGunfight.climbHoldUntil = nil
        BridgeGunfight.climbOwner = false
        BridgeGunfight.state = "idle"
    end
    return false
end


local function fenceApproachTick(body, red, mode)
    if BridgeMove == nil then return false end
    if BridgeMove.pendingClimb ~= nil and BridgeGunfight.climbOwner ~= true then return false end
    local ft = BridgeGunfight.fenceApproachTarget
    if ft == nil then return false end
    local now = Bridge.time or 0
    local range = tonumber(BridgeGunfight.modeRange) or 0
    if now >= (BridgeGunfight.fenceApproachUntil or 0) or not targetOk(ft, body, red)
            or (range > 0 and U.dist(body, ft) > range + 0.9) then
        BridgeGunfight.fenceApproachUntil = nil
        BridgeGunfight.fenceApproachTarget = nil
        BridgeGunfight.fenceApproachCooldown = now + 120
        if BridgeMove ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
        return false
    end
    local bp, bf = BridgeGunfight.preferredBand(body, mode)
    local retreatAt = BridgeGunfight.retreatDistance(bp, bf)
    if U.dist(body, ft) <= retreatAt then
        BridgeGunfight.fenceApproachUntil = nil
        BridgeGunfight.fenceApproachTarget = nil
        if BridgeMove ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
        return false
    end
    local line = false
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local fc = BridgeGunfight.fenceLine
    if fc ~= nil and fc.t == ft and fc.at ~= nil and now - fc.at < 6
            and math.abs(bx - fc.x) < 0.25 and math.abs(by - fc.y) < 0.25 then
        line = fc.clear == true
    else
        local okLine, lineClear = pcall(BridgeGunRules.fireLineClear, getCell(), bx, by, bz,
            ft:getX(), ft:getY(), ft:getZ())
        line = okLine and lineClear == true
        if fc == nil then fc = {} BridgeGunfight.fenceLine = fc end
        fc.t, fc.at, fc.x, fc.y, fc.clear = ft, now, bx, by, line
    end
    if line then
        BridgeGunfight.fenceApproachUntil = nil
        BridgeGunfight.fenceApproachTarget = nil
        BridgeGunfight.fenceApproachCooldown = now + 120
        if BridgeMove ~= nil then pcall(function() BridgeMove.stopPath(body) end) end
        return false
    end
    if BridgeFight ~= nil and BridgeFight.vaultToward ~= nil then
        local vaulted = false
        pcall(function() vaulted = BridgeFight.vaultToward(body, ft) == true end)
        if vaulted then
            BridgeGunfight.fenceApproachUntil = nil
            BridgeGunfight.fenceApproachTarget = nil
            BridgeGunfight.fenceApproachCooldown = now + 120
            BridgeGunfight.climbHoldUntil = now + 180
            BridgeGunfight.climbOwner = true
            BridgeGunfight.canMelee = false
            BridgeGunfight.state = "climb"
            BridgeGunfight.moving = false
            BridgeGunfight.info = "fence approach climb"
            if BridgeFight.endGunStep ~= nil then pcall(BridgeFight.endGunStep, body) end
            U.vlog("fence approach climb")
            return true
        end
    end
    pcall(function() BridgeMove.goToward(body, ft:getX(), ft:getY(), ft:getZ(), true) end)
    BridgeMove.walkType = "Walk"
    BridgeGunfight.canMelee = false
    BridgeGunfight.moving = true
    BridgeGunfight.state = "approach"
    BridgeGunfight.info = "fence approach"
    return true
end


local function startFenceApproach(body, red, t, mode)
    if BridgeMove == nil or t == nil then return false end
    if BridgeMove.pendingClimb ~= nil then return false end
    local now = Bridge.time or 0
    if BridgeGunfight.fenceApproachCooldown ~= nil and now < BridgeGunfight.fenceApproachCooldown then
        return false
    end
    local range = tonumber(BridgeGunfight.modeRange) or 0
    if range > 0 and U.dist(body, t) > range + 0.9 then return false end
    local kind = nil
    pcall(function() kind = BridgeMove.edgeOnLine(body, t:getX(), t:getY(), t:getZ(), 6) end)
    if kind ~= "fence" then return false end
    local bp, bf = BridgeGunfight.preferredBand(body, mode)
    local retreatAt = BridgeGunfight.retreatDistance(bp, bf)
    if U.dist(body, t) <= retreatAt then return false end
    if BridgeFight ~= nil and BridgeFight.vaultToward ~= nil then
        local vaulted = false
        pcall(function() vaulted = BridgeFight.vaultToward(body, t) == true end)
        if vaulted then
            BridgeGunfight.climbHoldUntil = (Bridge.time or 0) + 180
            BridgeGunfight.climbOwner = true
            BridgeGunfight.fenceApproachCooldown = (Bridge.time or 0) + 120
            BridgeGunfight.canMelee = false
            BridgeGunfight.state = "climb"
            BridgeGunfight.moving = false
            BridgeGunfight.info = "fence approach climb"
            if BridgeFight.endGunStep ~= nil then pcall(BridgeFight.endGunStep, body) end
            U.vlog("fence approach climb")
            return true
        end
    end
    BridgeGunfight.fenceApproachTarget = t
    BridgeGunfight.fenceApproachUntil = (Bridge.time or 0) + 120
    pcall(function() BridgeMove.goToward(body, t:getX(), t:getY(), t:getZ(), true) end)
    BridgeMove.walkType = "Walk"
    BridgeGunfight.canMelee = false
    BridgeGunfight.moving = true
    BridgeGunfight.state = "approach"
    BridgeGunfight.info = "fence approach"
    U.vlog("fence approach start d=" .. string.format("%.1f", U.dist(body, t)))
    return true
end
BridgeGunfight.startFenceApproach = startFenceApproach


local function standoffStop()
    local wasMoving = BridgeGunfight.standoffMoving
    if wasMoving then
        local wasSatisfied = BridgeGunfight.standoffSatisfied == true
        local wasPlant = BridgeGunfight.plantRequired == true
        local ss = BridgeGunfight.stationarySince
        local mv = BridgeMove ~= nil and BridgeMove.moving == true
        local st = BridgeMove ~= nil and BridgeMove.steering == true
        local pa = BridgeMove ~= nil and BridgeMove.pathing == true
        local owner = BridgeFight ~= nil and BridgeFight.stepOwner or nil
        local d = -1
        pcall(function()
            if BridgeGunfight.body ~= nil and BridgeGunfight.target ~= nil then
                d = U.dist(BridgeGunfight.body, BridgeGunfight.target)
            end
        end)
        if not wasSatisfied then BridgeGunfight.plantRequired = true end
        BridgeGunfight.moving = false
        if BridgeMove ~= nil and BridgeMove.pendingClimb == nil and BridgeMove.cross == nil then
            BridgeMove.moving = false
            BridgeMove.steering = false
        end
        U.vlog(string.format("standoff stop d=%.1f satisfied=%s plant=%s ss=%s mv=%s steer=%s path=%s owner=%s",
            d, tostring(wasSatisfied), tostring(wasPlant), tostring(ss),
            tostring(mv), tostring(st), tostring(pa), tostring(owner)))
    end
    BridgeGunfight.standoffSatisfied = nil
    BridgeGunfight.standoffMoving = false
    BridgeGunfight.standoffGoalX, BridgeGunfight.standoffGoalY, BridgeGunfight.standoffGoalZ = nil, nil, nil
    BridgeGunfight.standoffStartX, BridgeGunfight.standoffStartY = nil, nil
    BridgeGunfight.standoffFlips = 0
    BridgeGunfight.standoffAt = 0
end


local function clearStandoffDetour()
    BridgeGunfight.standoffDetourUntil = nil
    BridgeGunfight.standoffDetourX = nil
    BridgeGunfight.standoffDetourY = nil
    BridgeGunfight.standoffDetourZ = nil
    BridgeGunfight.standoffNav = nil
    BridgeGunfight.standoffDetourFails = 0
end


local function standoffDetourTick(body, red, threat, mode, retreatAt, now)
    if BridgeMove == nil or threat == nil or BridgeRoute == nil then return false end
    local untilAt = BridgeGunfight.standoffDetourUntil
    if untilAt ~= nil then
        local gx, gy, gz = BridgeGunfight.standoffDetourX, BridgeGunfight.standoffDetourY, BridgeGunfight.standoffDetourZ
        local alive = false
        pcall(function() alive = threat:isAlive() and threat:getHealth() > 0 end)
        if not alive or gx == nil or now >= untilAt
                or U.dist(body, threat) >= retreatAt + 2.0
                or math.sqrt(BridgeGunRules.dist2(body:getX(), body:getY(), gx, gy)) < 0.6 then
            clearStandoffDetour()
            BridgeGunfight.standoffMoving = false
            BridgeGunfight.moving = false
            return false
        end
        BridgeMove.walkType = "Walk"
        pcall(function() BridgeMove.goToward(body, gx, gy, gz, true) end)
        BridgeGunfight.standoffMoving = true
        BridgeGunfight.moving = true
        BridgeGunfight.state = "backstep"
        BridgeGunfight.info = "backstep detour"
        return true
    end
    local nav = BridgeGunfight.standoffNav
    if nav == nil then
        nav = BridgeRoute.newState()
        nav.since = now
        nav.progressAt = now
        BridgeGunfight.standoffNav = nav
    end
    local stall = BridgeRoute.stall(body, nav, {
        ticks = 60,
        move = 0.3,
        exempt = function()
            return BridgeMove.pendingClimb ~= nil or BridgeMove.cross ~= nil
                or BridgeMove.doorAct ~= nil or BridgeMove.window ~= nil
                or now < (BridgeMove.climbUntil or 0)
        end,
    })
    if stall ~= "stalled" then return false end
    local px, py = nil, nil
    pcall(function()
        local p = BridgeRoute.detour(body, threat:getX(), threat:getY(), threat:getZ(), nav,
            { step = 1.6, ticks = 150 })
        if p ~= nil then px, py = p.x, p.y end
    end)
    local bz = body:getZ()
    local safe = px ~= nil and standoffClear(body, px, py, bz)
        and standoffWithinLeash(red, px, py, standoffLeash(mode))
    if safe then
        local td0 = U.dist(body, threat)
        local tdp = math.sqrt(BridgeGunRules.dist2(px, py, threat:getX(), threat:getY()))
        if tdp < td0 - 0.25 then safe = false end
    end
    if not safe then
        BridgeGunfight.standoffDetourFails = (BridgeGunfight.standoffDetourFails or 0) + 1
        U.vlog(string.format("standoff detour blocked fails=%d", BridgeGunfight.standoffDetourFails))
        if BridgeGunfight.standoffDetourFails >= 2 then
            BridgeGunfight.standoffHoldAt = now + 120
            clearStandoffDetour()
        end
        return false
    end
    BridgeGunfight.standoffDetourX, BridgeGunfight.standoffDetourY, BridgeGunfight.standoffDetourZ = px, py, bz
    BridgeGunfight.standoffDetourUntil = now + 150
    nav.bestD = nil
    nav.progressAt = now
    BridgeMove.walkType = "Walk"
    pcall(function() BridgeMove.goToward(body, px, py, bz, true) end)
    BridgeGunfight.standoffMoving = true
    BridgeGunfight.moving = true
    BridgeGunfight.state = "backstep"
    BridgeGunfight.info = "backstep detour"
    U.vlog(string.format("standoff detour %.1f,%.1f retreat=%.1f", px, py, retreatAt))
    return true
end


local function standoffTick(body, red, mode, S)
    if GUN.STANDOFF_ON ~= true then return false end
    if body == nil or red == nil or mode == nil or BridgeMove == nil then return false end
    if BridgeFight == nil or BridgeFight.flee or BridgeFight.state == "swing" then return false end
    if BridgeGunfight.reloadFlee or BridgeGunfight.followHold then return false end
    local rearming = false
    if BridgeGunfight.stance == "melee" and K.RELOAD_STANDOFF
            and type(BridgeGunfight.recoveringAmmo) == "function" then
        local ok, value = pcall(BridgeGunfight.recoveringAmmo, body)
        rearming = ok and value == true
    end
    local meleeFight = BridgeFight ~= nil and BridgeFight.target ~= nil
    if BridgeGunfight.stance == "melee" and not (rearming and not meleeFight) then
        standoffStop()
        return false
    end
    if BridgeGunfight.gunShoveAt ~= nil then standoffStop() return false end
    if BridgeData.gunUseOf(Bridge.store) == "off" then standoffStop() return false end
    S = S or BridgeGunfight.scan
    if S == nil and BridgeFight.scan ~= nil then S = BridgeFight.scan(body, red) end
    if S == nil then return false end
    BridgeGunfight.scan = S

    local preferred, floor, ceiling = BridgeGunfight.preferredBand(body, mode)
    local retreatAt = BridgeGunfight.retreatDistance(preferred, floor)
    BridgeGunfight.retreatAt = retreatAt
    BridgeFight.gunScanRadius = math.max(7.0, (preferred or 0) + 2.0)
    local scan = math.max(GUN.STANDOFF_SCAN, BridgeFight.gunScanRadius)
    local stepping = BridgeFight.stepOwner == "gun" and BridgeFight.state == "step"
    local crowd = crowdDanger(S)
    local threat, d = nil, 999
    local function usable(z, maxD)
        if z == nil then return false end
        local ok = zsAlive(z) and zsHealth(z)
        local harmless = zsHarmless(z)
        local downed = false
        if BridgeFight.isKnockedDown ~= nil then
            local okDown, d = pcall(BridgeFight.isKnockedDown, z)
            if okDown then downed = d == true end
        end
        if not ok or harmless or downed then return false end
        return U.dist(body, z) <= maxD
    end
    local stepT = BridgeFight.stepTarget
    if stepping and usable(stepT, scan) then
        threat, d = stepT, U.dist(body, stepT)
    else
        local function pick(z, maxD)
            if usable(z, maxD) then
                local dd = U.dist(body, z)
                if dd < d then threat, d = z, dd end
            end
        end
        pick(BridgeGunfight.target, retreatAt)
        pick(S.pressThreat, retreatAt)
        pick(S.standThreat, GUN.PERSONAL_SPACE)
        if threat == nil and crowd then pick(S.standThreat, scan) end
    end
    if threat == nil then
        BridgeGunfight.standoffHoldAt = 0
        clearStandoffDetour()
        standoffStop()
        return false
    end
    local now = Bridge.time or 0
    if BridgeGunfight.standoffDetourUntil ~= nil then
        if standoffDetourTick(body, red, threat, mode, retreatAt, now) then return true end
    end
    if standoffMeleeEligible(body, S) then
        clearStandoffDetour()
        standoffStop()
        return false
    end
    if BridgeGunfight.reposition ~= nil then
        clearStandoffDetour()
        standoffStop()
        return false
    end

    local need = false
    if stepping then need = true
    elseif d <= retreatAt then need = true
    elseif crowd then need = true end
    if not need then
        BridgeGunfight.standoffHoldAt = 0
        clearStandoffDetour()
        standoffStop()
        return false
    end

    if not stepping and now < (BridgeGunfight.standoffHoldAt or 0) then
        standoffStop()
        return false
    end
    if d >= retreatAt then
        if not stepping and now < (BridgeGunfight.retreatHoldUntil or 0) then
            standoffStop()
            return false
        end
        if not stepping and now < (BridgeGunfight.standoffAt or 0) + GUN.RETREAT_REPLAN then
            standoffStop()
            return false
        end
    end

    local opts = {
        gun = true,
        scan = S,
        preferred = preferred,
        floor = retreatAt + 0.01,
        ceiling = ceiling,
        stopAt = retreatAt + GUN.RETREAT_EXIT_ADD,
        leashMult = GUN.STANDOFF_LEASH_MULT,
        stepMin = GUN.STEP_MIN,
        stepMax = GUN.STEP_MAX,
        stepScale = GUN.STEP_SCALE,
        allowShoot = true,
        flank = true,
        validTarget = function(z) return usable(z, scan) end,
    }
    local started = false
    pcall(function() started = BridgeFight.footStepGun(body, red, threat, mode, opts) == true end)
    if started then
        clearStandoffDetour()
        BridgeGunfight.standoffAt = now
        BridgeGunfight.standoffMoving = true
        BridgeGunfight.moving = true
        BridgeGunfight.state = "backstep"
        BridgeGunfight.info = string.format("backstep %.1f band %.1f-%.1f", d, retreatAt, ceiling)
        U.vlog(string.format("gun backstep d=%.1f retreat=%.1f preferred=%.1f floor=%.1f ceiling=%.1f crowd=%s",
            d, retreatAt, preferred, floor, ceiling, tostring(crowd)))
        return true
    end
    if not started and d <= retreatAt then
        if standoffDetourTick(body, red, threat, mode, retreatAt, now) then return true end
        if now >= (BridgeFight.stepReadyAt or 0)
                and tryEscapeClimb(body, red, threat, mode) then
            return true
        end
    end
    local after = 999
    pcall(function() after = U.dist(body, threat) end)
    BridgeGunfight.standoffSatisfied = after >= retreatAt
    BridgeGunfight.standoffHoldAt = now + GUN.RETREAT_REPLAN
    standoffStop()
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
        if BridgeFight ~= nil then BridgeFight.gunShoveSwing = false end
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
        BridgeFight.gunShoveSwing = false
        BridgeGunfight.plantRequired = true
        BridgeGunfight.stationarySince = Bridge.time or 0
        local aim = BridgeGunRules.aimTicks(BridgeGunfight.gun, M.aimingLevel())
        BridgeGunfight.aimUntil = (Bridge.time or 0) + aim
        BridgeGunfight.nextShotAt = BridgeGunfight.aimUntil
    end

    if climbTick(body) then return true end
    local wantReloadFlee = not K.RELOAD_STANDOFF and allows == true and reloadFleeNeeded(body)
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
        if BridgeFight ~= nil then BridgeFight.target = nil end
        if BridgeLog ~= nil and BridgeLog.on() then
            U.logf("reload flee start player=%.1f speed=%.2f threat=%.1f rounds=%d ammo=%s",
                U.dist(body, red), tonumber(BridgeMove.redSpeed) or 0,
                S ~= nil and (S.standD or -1) or -1, BridgeGunfight.rounds or 0,
                tostring(BridgeGunfight.hasPrepAmmo(body)))
        end
    end
    if BridgeGunfight.reloadFlee and reloadFleeTick(body, red, mode, S) then
        return true
    end
    if BridgeGunfight.reloadStage == nil and BridgeGunfight.ammoItem == nil
            and BridgeGunfight.magCareStage == nil and fenceApproachTick(body, red, mode) then
        return true
    end

    local moving = false
    if allows then
        moving = standoffTick(body, red, mode, S) == true
    end
    BridgeGunfight.standoffMoving = moving
    if moving then BridgeGunfight.moving = true end

    if BridgeGunfight.reloadStage ~= nil then
        if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
        if U.dist(body, red) > (tonumber(mode and mode.leash) or 999) then
            cancelReload(body, "player far")
            BridgeGunfight.target = nil
            if BridgeGunfight.drawn then BridgeGunfight.stow(body) end
            BridgeGunfight.state = "idle"
            BridgeGunfight.info = "reload cancelled: player far"
            return false
        end
        if meleeThreat(body) ~= nil then
            cancelReload(body, "melee threat")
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
        local busy = reloadTick(body)
        if not busy and BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
        return moving == true or BridgeGunfight.reloadFlee == true
    end

    if BridgeGunfight.ammoItem ~= nil then
        if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
        local cancel = nil
        if U.dist(body, red) > (tonumber(mode and mode.leash) or 999) then
            cancel = "player far"
        elseif meleeThreat(body) ~= nil then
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
            magCareEnd(body)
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
        local busy = ammoOpenTick(body)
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
    if idleScan and hasMagProfile(BridgeGunfight.gun)
        and BridgeData.optionOf(Bridge.store, "gunMagCare")
        and (BridgeFight == nil or BridgeFight.target == nil)
        and BridgeGunfight.state == "idle"
        and (BridgeTask == nil or not BridgeTask.active)
        and ((BridgeGunfight.maxAmmo or 0) <= 0
            or (BridgeGunfight.rounds or 0) < (BridgeGunfight.maxAmmo or 0)
            or BridgeGunfight.magCareStage ~= nil) then
        idleItems = BridgeGunRules.itemsOf(body)
        local _, loose = BridgeGunRules.findLooseRounds(body, BridgeGunfight.gun, 1, idleItems)
        if loose <= 0 and (BridgeGunRules.findPartialMagazine(body, BridgeGunfight.gun, idleItems) ~= nil
            or refillNeed(body, BridgeGunfight.gun, idleItems) > 0) then
            homeAmmo(body, idleItems)
            idleItems = nil
        end
    end

    local care = false
    if BridgeGunfight.magCareStage ~= nil or idleScan then
        local okCare, careVal = pcall(magazineCare, body, BridgeGunfight.gun,
            BridgeGunfight.reloadFlee == true, idleItems)
        care = okCare and careVal == true
    end
    if care then
        idleItems = nil
        if noMeleeFree() then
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

    if BridgeGunfight.suspended and noMeleeFree() and BridgeGunfight.hasAmmo(body)
            and BridgeGunfight.reloadSourceReady(body) then
        BridgeGunfight.suspended = false
        BridgeGunfight.noAmmoUntil = nil
        BridgeGunfight.lowSaid = false
        BridgeGunfight.magLowSaid = false
    end
    if BridgeGunfight.suspended then
        if trulyOutOfAmmo(body) then
            forceMeleeFallback(body)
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
            if startAmmoOpen(body) then return false end
            if BridgeFight.target == nil and homeAmmo(body) then return false end
            BridgeGunfight.canMelee = true
            BridgeGunfight.info = "out of ammo"
            return false
        end
        if BridgeFight.target == nil and startAmmoOpen(body) then return false end
        if BridgeFight.target == nil and homeAmmo(body) then return false end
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
        reserveN = reserveNear(body)
        reserveNeed = reserve == "conserve" and 4 or 10
        reserveBlocked = reserveN < reserveNeed




        if reserveBlocked and idleScan and BridgeGunfight.target == nil
            and (BridgeFight == nil or BridgeFight.target == nil) then
            if hasMagProfile(BridgeGunfight.gun)
                and startAmmoOpen(body) then return false end

            if idleReloadWanted(body, BridgeGunfight.gun) and not reloadBlocked(body) then
                if not BridgeGunfight.drawn then BridgeGunfight.draw(body) end
                if BridgeGunfight.drawn and startReload(body, nil, true) then return true end
            end

            if not hasMagProfile(BridgeGunfight.gun)
                and startAmmoOpen(body) then return false end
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
    local threat = meleeThreat(body)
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
        and not reloadBlocked(body)
        and BridgeFight.state ~= "swing" then
        BridgeGunfight.stance = nil
        BridgeGunfight.meleeClearAt = nil
        BridgeGunfight.suspended = false
        BridgeGunfight.noAmmoUntil = nil
        if not BridgeGunfight.drawn then BridgeGunfight.draw(body) end
        if BridgeGunfight.drawn and startReload(body, nil, true) then return true end
    end
    if BridgeGunfight.stance == "melee" then
        if noMeleeFree() then
            BridgeGunfight.stance = nil
            BridgeGunfight.meleeFallback = false
            BridgeGunfight.meleeClearAt = nil
        elseif meleeReleaseReady(body) and swingRecoveryReady() and not gunLocked then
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
    if not swingRecoveryReady() then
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
    if t ~= nil and pick and not validTarget(t, body, red) then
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
        t = pickTarget(body, red, engaged and { requireFriendlyClear = true } or nil)
        if t ~= nil then
            BridgeGunfight.peek = nil
            if not BridgeGunfight.standoffMoving then stopForAim(body) end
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
        if f ~= nil and not gunLocked and swingRecoveryReady() and gunUse ~= "off"
            and BridgeData.optionOf(Bridge.store, "gunMelee") and meleeReady(body) then
            local alive = zsAlive(f) and zsHealth(f)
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

        if idleScan and hasMagProfile(BridgeGunfight.gun)
            and startAmmoOpen(body, BridgeGunfight.reloadFlee == true)
            then return BridgeGunfight.reloadFlee == true end

        if idleScan and idleReloadWanted(body, BridgeGunfight.gun) and not reloadBlocked(body) then
            if not BridgeGunfight.drawn then BridgeGunfight.draw(body) end
            if BridgeGunfight.drawn and startReload(body, nil, true) then return true end
        end

        if idleScan and not hasMagProfile(BridgeGunfight.gun)
            and startAmmoOpen(body, BridgeGunfight.reloadFlee == true)
            then return BridgeGunfight.reloadFlee == true end

        if homeAmmo(body) then return BridgeGunfight.reloadFlee == true end

        local hasGunAmmo = (BridgeGunfight.rounds or 0) > 0 or BridgeGunfight.hasAmmo(body)
        if hasGunAmmo and not BridgeGunfight.reloadFlee and peekTick(body, red) then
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

        return outOfAmmo(body)
    end

    if (BridgeGunfight.rounds or 0) <= 0 then
        if BridgeGunfight.reloadFlee then return true end
        if BridgeGunfight.hasAmmo(body) and BridgeGunfight.reloadSourceReady(body)
                and not reloadBlocked(body) then
            if not BridgeGunfight.drawn then BridgeGunfight.draw(body) end
            if BridgeGunfight.drawn and startReload(body, t, false) then return true end
            if noMeleeFree() then return true end
            BridgeGunfight.canMelee = true
            return false
        end
        if startAmmoOpen(body, BridgeGunfight.reloadFlee == true) then return false end
        return outOfAmmo(body)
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
    if d <= BridgeGunRules.MIN_RANGE and not gunLocked and swingRecoveryReady()
        and BridgeData.optionOf(Bridge.store, "gunMelee") and meleeReady(body) then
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
        local started = startReload(body, t, false)
        if started then return true end
        return false
    end

    local why, blocker = blockedBy(body, t)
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
        local moved = repositionTick(body, t, blocker)
        if moved then
            BridgeGunfight.blockSince = nil
            BridgeGunfight.blockSinceTarget = nil
        else
            BridgeGunfight.blockSince = BridgeGunfight.blockSince or Bridge.time
            BridgeGunfight.blockSinceTarget = t
            if blockedRetarget(body, red, t) then return true end
            if meleeEligible(body) and (BridgeFight.reachable == nil or BridgeFight.reachable(body, t))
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
        plant(body, (retreat and "NA_Backstep" or "NA_Aim") .. kind)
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

    fire(body)
    return true
end


local function extraTarget(e)
    if type(e) ~= "table" then return nil end
    local found = nil
    local eid = tonumber(e.id)
    local ex, ey, ez = tonumber(e.x), tonumber(e.y), tonumber(e.z)
    local list = nil
    if ex ~= nil and ey ~= nil and BridgeZS ~= nil then
        list = BridgeZS.near(ex, ey, 1.0, { tag = "gun.extra" })
    end
    if list == nil then pcall(function() list = getCell():getZombieList() end) end
    pcall(function()
        if list == nil then return end
        if eid ~= nil and eid ~= 0 then
            for i = 0, list:size() - 1 do
                local z = list:get(i)
                if z ~= nil then
                    local oid = nil
                    pcall(function() oid = z:getOnlineID() end)
                    if oid == eid then found = z break end
                end
            end
        end
        if found == nil and ex ~= nil and ey ~= nil then
            for i = 0, list:size() - 1 do
                local z = list:get(i)
                if z ~= nil and (ez == nil or math.abs(z:getZ() - ez) < 0.8)
                    and BridgeGunRules.dist2(z:getX(), z:getY(), ex, ey) <= 1.2 then
                    found = z
                    break
                end
            end
        end
    end)
    return found
end


function BridgeGunfight.onResult(args)
    local pending = BridgeGunfight.pendingShot
    BridgeGunfight.pendingShot = nil
    if type(args) ~= "table" then return end
    if args.ok == false then
        if args.rounds ~= nil then
            BridgeGunfight.rounds = math.max(0, math.floor(tonumber(args.rounds) or 0))
            if BridgeGunfight.gunItem ~= nil then
                BridgeGunRules.setRounds(BridgeGunfight.gunItem, BridgeGunfight.rounds, true)
            end
        end
        local why = tostring(args.why or "?")
        U.log("shot rejected: " .. why)
        BridgeGunfight.info = "rejected: " .. why
        if why == "out of ammo" then
            local first = BridgeGunfight.suspended ~= true
            BridgeGunfight.rounds = 0
            BridgeGunfight.canMelee = true
            BridgeGunfight.suspended = true
            BridgeGunfight.stance = "melee"
            BridgeGunfight.noAmmoUntil = (Bridge.time or 0) + 180
            BridgeGunfight.recheckAt = (Bridge.time or 0) + K.OOA_RECHECK
            if BridgeGunfight.drawn then BridgeGunfight.stow(BridgeGunfight.body) end
            U.clearBump(BridgeGunfight.body)
            if first then
                local source = false
                local usable = BridgeGunfight.gun ~= nil
                    and (not hasMagProfile(BridgeGunfight.gun) or BridgeData.optionOf(Bridge.store, "gunMagCare"))
                if usable and BridgeGunfight.body ~= nil then
                    pcall(function() source = BridgeGunRules.findAmmoBox(BridgeGunfight.body, BridgeGunfight.gun) ~= nil end)
                end
                local home = false
                pcall(function() home = BridgeFetch ~= nil and type(BridgeFetch.hasAmmoStock) == "function" and BridgeFetch.hasAmmoStock(BridgeGunfight.gun) end)
                pcall(function() ammoOutLine(BridgeGunfight.body, nil) end)
            end
        elseif why == "reloading" then
            BridgeGunfight.reloadStage = nil
            BridgeGunfight.reloadUntil = nil
            BridgeGunfight.reloadStageAt = nil
            BridgeGunfight.reloadStageTicks = 0
            BridgeGunfight.suspended = false
            BridgeGunfight.noAmmoUntil = nil
            BridgeGunfight.recheckAt = (Bridge.time or 0) + 20
            pcall(function() tellReload("cancel", {}) end)
            BridgeGunfight.info = "reload desync: cancel sent"
            pcall(function() BridgeCallout.reloadCancel() end)
        elseif why == "gun missing" or why == "no primary gun" then
            BridgeGunfight.canMelee = true
            BridgeGunfight.suspended = true
            BridgeGunfight.recheckAt = (Bridge.time or 0) + 600
            pcall(function() BridgeGunfight.stow(BridgeGunfight.body) end)
        end
        return
    end
    if args.rounds ~= nil then
        BridgeGunfight.rounds = math.max(0, math.floor(tonumber(args.rounds) or 0))
        if BridgeGunfight.gunItem ~= nil then
            BridgeGunRules.setRounds(BridgeGunfight.gunItem, BridgeGunfight.rounds, true)
        end
    else
        BridgeGunfight.rounds = math.max(0, (BridgeGunfight.rounds or 1) - 1)
    end
    if BridgeSkills ~= nil then
        pcall(function() BridgeSkills.add("Aiming", 0.5, "shot") end)
        if args.hit == true then pcall(function() BridgeSkills.add("Aiming", 1, "hit") end) end
    end
    if args.hit == true then BridgeGunfight.hits = BridgeGunfight.hits + 1 end
    local dmg = tonumber(args.damage)
    local hp = tonumber(args.hpAfter)
    local target = pending ~= nil and pending.target or nil
    if target ~= nil then
        local dead = false
        pcall(function() dead = target:isDead() or target:getHealth() <= 0 end)
        local gun = BridgeGunfight.gun or {}
        if args.hit == true and not dead then
            local reaction = type(args.reaction) == "string" and args.reaction or "ShotBelly"
            pcall(function() target:setHitReaction(reaction) end)
            pcall(function() target:setStaggerBack(true) end)
            pcall(function() target:playSound(gun.hitSound or "ZombieHit") end)
            hitBlood(target)
        elseif args.hit ~= true then
            pcall(function()
                local sq = target:getSquare()
                if sq ~= nil then sq:playSound(gun.impactSound or "BulletImpact") end
            end)
        end
        if dead and args.hit == true then
            pcall(function() BridgeCallout.gunKill(target) end)
        end
    end
    checkLowAmmo()
    U.log(string.format("shot result hit=%s dmg=%s hp=%s->%s", tostring(args.hit == true),
        tostring(dmg and string.format("%.2f", dmg) or "-"),
        tostring(tonumber(args.hpBefore) or "-"), tostring(hp and string.format("%.2f", hp) or "-")))
    BridgeGunfight.info = string.format("result hit=%s dmg=%s", tostring(args.hit == true),
        tostring(dmg and string.format("%.1f", dmg) or "-"))

    local extras = args.extras
    if type(extras) == "table" then
        local gun = BridgeGunfight.gun or {}
        local extraHits, extraKills = 0, 0
        for _, e in ipairs(extras) do
            if type(e) == "table" and e.hit == true then
                local z = extraTarget(e)
                if z ~= nil then
                    local reaction = type(e.reaction) == "string" and e.reaction or "ShotBelly"
                    pcall(function() z:setHitReaction(reaction) end)
                    pcall(function() z:setStaggerBack(true) end)
                    pcall(function() z:playSound(gun.hitSound or "ZombieHit") end)
                    hitBlood(z)
                    BridgeGunfight.hits = BridgeGunfight.hits + 1
                    extraHits = extraHits + 1
                    if e.killed == true then
                        extraKills = extraKills + 1
                        pcall(function() if BridgeKills ~= nil then BridgeKills.credit(z) BridgeKills.confirm(z) end end)
                    end
                end
            end
        end
        U.log(string.format("shot extras n=%d hits=%d kills=%d", #extras, extraHits, extraKills))
        if extraKills > 0 then pcall(function() BridgeCallout.gunMultiKill() end) end
        if extraHits > 0 then
            if args.hit ~= true then
                BridgeGunfight.info = string.format("miss primary, extras hit=%d", extraHits)
            else
                BridgeGunfight.info = string.format("result hit dmg=%s extras=%d kills=%d",
                    tostring(dmg and string.format("%.1f", dmg) or "-"), extraHits, extraKills)
            end
        end
    end
    if pending ~= nil then BridgeGunfight.lastShotAt = Bridge.time end
end


function BridgeGunfight.onReloadResult(args)
    if type(args) ~= "table" then return end
    local action = tostring(args.action or "")
    if args.ok == false then
        local why = tostring(args.why or "?")
        U.log("reload rejected: " .. why)
        BridgeGunfight.info = "reload rejected: " .. why
        if action == "eject" or action == "ejectDone" then
            BridgeGunfight.ejectOnly = false
            BridgeGunfight.ejectItemId = nil
            BridgeGunfight.ejectItem = nil
            BridgeGunfight.ejectDesc = nil
            BridgeGunfight.ejectFamily = nil
            BridgeGunfight.ejectApplied = false
            BridgeGunfight.ejectPerRound = false
            BridgeGunfight.ejectRoundsLeft = 0
            BridgeGunfight.ejectRoundTicks = nil
            BridgeGunfight.reloadStage = nil
            BridgeGunfight.reloadStageAt = nil
            BridgeGunfight.reloadStageTicks = 0
            BridgeGunfight.reloadUntil = nil
            BridgeGunfight.state = "idle"
            if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
            return
        end
        if action == "start" then
            BridgeGunfight.reloadStage = nil
            BridgeGunfight.reloadUntil = nil
            BridgeGunfight.reloadStageAt = nil
            BridgeGunfight.reloadStageTicks = 0
            BridgeGunfight.reloadMagId = nil
            BridgeGunfight.reloadRoundsLeft = 0
            BridgeGunfight.reloadNeed = 0
            BridgeGunfight.reloadVirtual = false
            clearReloadSpeed(BridgeGunfight.body)
            if why == "not empty" then
                BridgeGunfight.reloadMissingCount = 0
                BridgeGunfight.suspended = false
                BridgeGunfight.noAmmoUntil = nil
                BridgeGunfight.recheckAt = nil
                BridgeGunfight.canMelee = false
                BridgeGunfight.meleeFallback = false
                BridgeGunfight.stance = "gun"
                BridgeGunfight.state = "idle"
                if BridgeGunfight.gunItem ~= nil then
                    BridgeGunfight.rounds = BridgeGunRules.roundsOf(BridgeGunfight.gunItem)
                end
                BridgeGunfight.info = "reload skipped: gun already loaded"
            elseif why == "no magazine" or why == "no ammo" then
                pcall(function() outOfAmmo(BridgeGunfight.body) end)
                BridgeGunfight.noAmmoUntil = (Bridge.time or 0) + 180
            else
                BridgeGunfight.canMelee = true
                BridgeGunfight.suspended = true
                local wait = 180
                if why == "gun missing" or why == "no primary gun" then
                    BridgeGunfight.reloadMissingCount = (BridgeGunfight.reloadMissingCount or 0) + 1
                    if BridgeGunfight.reloadMissingCount >= 3 then
                        BridgeGunfight.unassign(BridgeGunfight.body, "server cannot find gun")
                        BridgeGunfight.canMelee = true
                        return
                    end
                    wait = 600
                else
                    BridgeGunfight.reloadMissingCount = 0
BridgeGunfight.reserveAt = nil
BridgeGunfight.reserveN = 0
                end
                BridgeGunfight.recheckAt = (Bridge.time or 0) + wait
                if BridgeGunfight.gunItem ~= nil then
                    BridgeGunfight.rounds = BridgeGunRules.roundsOf(BridgeGunfight.gunItem)
                end
                pcall(function() BridgeGunfight.stow(BridgeGunfight.body) end)
                BridgeGunfight.state = "idle"
                U.log("reload backoff " .. why .. " " .. tostring(wait))
            end
        end
        return
    end
    if action == "eject" then
        if BridgeGunfight.ejectOnly then
            local family = args.family
            if family == nil then family = BridgeGunfight.ejectFamily or "handgun" end
            BridgeGunfight.ejectFamily = family
            local ticks = nil
            if BridgeGunfight.ejectPerRound then
                local desc = BridgeGunfight.ejectDesc
                if type(desc) ~= "table" then
                    desc = { reloadFamily = family }
                end
                ticks = U.stageTicks(BridgeGunfight.unloadRoundTicks(desc))
                BridgeGunfight.ejectRoundTicks = ticks
            else
                local base = (tostring(family) == "rifle") and RELOAD.UNLOAD_RIFLE or RELOAD.UNLOAD_HANDGUN
                ticks = U.stageTicks(base)
            end
            BridgeGunfight.reloadStage = "unload"
            BridgeGunfight.reloadStageAt = Bridge.time or 0
            BridgeGunfight.reloadStageTicks = ticks
            BridgeGunfight.reloadUntil = (Bridge.time or 0) + (ticks / U.speedMult())
            BridgeGunfight.state = "reload"
            BridgeGunfight.info = "manual eject running"
        end
        return
    end
    if action == "ejectDone" then
        local ejectedId = tonumber(args.itemId) or BridgeGunfight.ejectItemId
        local wasAssigned = ejectedId ~= nil and BridgeGunfight.assignedId ~= nil
            and ejectedId == BridgeGunfight.assignedId
        if wasAssigned then
            local finalRounds = 0
            if args.perRound == true or BridgeGunfight.ejectPerRound == true then
                finalRounds = math.max(0, math.floor(tonumber(args.rounds) or 0))
            end
            BridgeGunfight.rounds = finalRounds
            clearAmmoPresence()
            BridgeGunfight.manualEjectHold = true
            BridgeGunfight.manualEjectGunId = BridgeGunfight.assignedId
            BridgeGunfight.manualEjectMagId = tonumber(args.magId)
            BridgeGunfight.manualEjectAt = Bridge.time or 0
        end
        BridgeGunfight.ejectOnly = false
        BridgeGunfight.ejectItemId = nil
        BridgeGunfight.ejectItem = nil
        BridgeGunfight.ejectDesc = nil
        BridgeGunfight.ejectFamily = nil
        BridgeGunfight.ejectApplied = false
        BridgeGunfight.ejectPerRound = false
        BridgeGunfight.ejectRoundsLeft = 0
        BridgeGunfight.ejectRoundTicks = nil
        BridgeGunfight.reloadStage = nil
        BridgeGunfight.reloadStageAt = nil
        BridgeGunfight.reloadStageTicks = 0
        BridgeGunfight.reloadUntil = nil
        BridgeGunfight.state = "idle"
        if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
        U.logf("manual eject result rounds=%d assigned=%s",
            math.floor(tonumber(args.rounds) or 0), tostring(wasAssigned))
        return
    end
    if action == "complete" then
        BridgeGunfight.canMelee = false
        BridgeGunfight.reloadMissingCount = 0
BridgeGunfight.reserveAt = nil
BridgeGunfight.reserveN = 0
        BridgeGunfight.reloadVirtual = false
        if args.rounds ~= nil then
            BridgeGunfight.rounds = math.max(0, math.floor(tonumber(args.rounds) or 0))
            if BridgeGunfight.gunItem ~= nil then
                BridgeGunRules.setRounds(BridgeGunfight.gunItem, BridgeGunfight.rounds, true)
            end
        end
        BridgeGunfight.suspended = false
        BridgeGunfight.lowSaid = false
        BridgeGunfight.magLowSaid = false
        BridgeGunfight.info = string.format("reload result rounds=%d", BridgeGunfight.rounds or 0)
    elseif action == "start" then
        BridgeGunfight.canMelee = false
        BridgeGunfight.reloadMissingCount = 0
BridgeGunfight.reserveAt = nil
BridgeGunfight.reserveN = 0
        BridgeGunfight.reloadTotal = tonumber(args.total) or 0
        if args.base == nil then args.base = BridgeGunfight.reloadBaseRounds or 0 end
        if args.needed == nil then args.needed = BridgeGunfight.reloadNeed or 0 end
        if args.external == nil then
            args.external = hasMagProfile(BridgeGunfight.gun)
        end
        if BridgeGunfight.reloadStage == "wait" then
            beginReload(BridgeGunfight.body, args)
        end
        BridgeGunfight.info = string.format("reload requested need=%d base=%d",
            tonumber(args.needed) or 0, tonumber(args.base) or 0)
    end
end


function U.bodyById(id)
    if id == nil then return nil end
    local found = nil
    pcall(function()
        if Bridge.body ~= nil and Bridge.body:getPersistentOutfitID() == id then found = Bridge.body return end
        local list = getCell():getZombieList()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and z:getPersistentOutfitID() == id then found = z break end
        end
    end)
    return found
end


function BridgeGunfight.onFx(args)
    if type(args) ~= "table" then return end
    if Bridge ~= nil and Bridge.mp and args.owner ~= nil
        and tostring(args.owner) == tostring(BridgeData.me()) then
        return
    end
    local fx = rawget(_G, "BridgeShotFx")
    if fx ~= nil and type(fx.shotAt) == "function" then
        pcall(fx.shotAt, args)
    end
    local body = U.bodyById(args.id)
    if body == nil then return end
    smokeFx(body, args.ax, args.ay)
    local kind = args.kind
    if (kind ~= "Rifle" and kind ~= "Handgun") then
        kind = BridgeGunfight.gun and BridgeGunfight.gun.kind or "Handgun"
    end
    pcall(function() body:setBumpType("NA_Fire" .. kind) end)
    BridgeGunfight.fireUntil = (Bridge.time or 0) + FIRE.TICKS
    retainBump(body, "NA_Aim" .. kind)
    markStandHold(body)
    if type(args.sound) == "string" and args.sound ~= "" then
        local played = false
        pcall(function() played = playGunshotAt(body:getX(), body:getY(), body:getZ(), args.sound) end)
        if not played then
            pcall(function()
                if BridgeSound ~= nil then BridgeSound.sfx(body, args.sound) else body:getEmitter():playSound(args.sound) end
            end)
        end
    end
    flash(body)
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
    if BridgeGunfight.ejectOnly and BridgeGunfight.reloadStage ~= nil and BridgeGunfight.body ~= nil then
        pcall(function() reloadTick(BridgeGunfight.body) end)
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
        pcall(function() tellReload("cancel", {}) end)
    end
    if BridgeGunfight.ammoItem ~= nil then
        pcall(function() magCareEnd(BridgeGunfight.body) end)
    end
    if BridgeGunfight.magCareStage ~= nil then
        pcall(function() magCareEnd(BridgeGunfight.body) end)
    end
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
    BridgeGunfight.magCareAt = nil
    BridgeGunfight.magCareHand1 = nil
    BridgeGunfight.magCareHand2 = nil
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





