



BridgeFight = BridgeFight or {}

local SWING = {}
local STR = {}
local FIT = {}
local CROWD = {}
local STAM = {}
local SHOVE = {}
local FOOT = {}

local AIM_BUMPS = {
    NA_Aim1H = true, NA_Aim2H = true, NA_AimHeavy = true, NA_AimSpear = true,
    NA_AimWalk1H = true, NA_AimWalk2H = true, NA_AimWalkHeavy = true, NA_AimWalkSpear = true,
}

local PRONE_BONUS = 2.0
local PRONE_BONUS_RANGE = 4.0
local FENCE_HOP_PENALTY = 1.5


local TIRED_SAY = 0.5
local RESTED_SAY = 0.2

BridgeFight.TIRED_THRESHOLD = TIRED_SAY
function BridgeFight.tiredThreshold() return TIRED_SAY end

BridgeFight.EXHAUSTION_PROFILES = {
    [1] = {
        id = "default", moveSpeed = { 1.0, 1.0, 1.0, 1.0, 1.0 }, noRunFrom = 99,
        moveDrain = 0.0, swingMode = "fatigue", critMode = "fatigue",
        missScale = 1.0, damageScale = 1.0,
        work = { chopStart = 0.40, corpseStart = 0.40, pryStart = 0.30,
            restFatigue = 0.90, resumeStamina = 0.80 },
        speech = "legacy", needRestPool = false,
    },
    [2] = {
        id = "player", moveSpeed = { 1.0, 0.95, 0.90, 0.80, 0.60 }, noRunFrom = 2,
        moveDrain = 0.25, swingMode = "level", critMode = "level",
        missScale = 0.0, damageScale = 0.0,
        work = { chopStart = 0.40, corpseStart = 0.40, pryStart = 0.30,
            restFatigue = 0.90, resumeStamina = 0.80 },
        speech = "level", needRestPool = true,
    },
    [3] = {
        id = "harsh", moveSpeed = { 1.0, 0.95, 0.90, 0.80, 0.60 }, noRunFrom = 2,
        moveDrain = 0.50, swingMode = "fatigue", critMode = "fatigue",
        missScale = 1.0, damageScale = 1.0,
        work = { chopStart = 0.50, corpseStart = 0.50, pryStart = 0.50,
            restFatigue = 0.75, resumeStamina = 0.75 },
        speech = "level", needRestPool = true,
    },
}

BridgeFight.exhaustionOn = true
BridgeFight.profileTick = nil
BridgeFight.profileValue = nil
BridgeFight.fatigueSpeech = { tired = false, level = 0, recovered = nil }

function BridgeFight.exhaustionLevel(stamina)
    local s = tonumber(stamina)
    if s == nil then s = 1 - (tonumber(BridgeFight.fatigue) or 0) end
    if s > 0.75 then return 0 end
    if s > 0.50 then return 1 end
    if s > 0.25 then return 2 end
    if s > 0.10 then return 3 end
    return 4
end

function BridgeFight.profile()
    if BridgeFight.exhaustionOn == false then return BridgeFight.EXHAUSTION_PROFILES[1] end
    local tick = tonumber(Bridge and Bridge.tick) or 0
    if BridgeFight.profileTick == tick and BridgeFight.profileValue ~= nil then
        return BridgeFight.profileValue
    end
    local index = 1
    if BridgeData ~= nil and type(BridgeData.sandboxNumber) == "function" then
        local ok, value = pcall(BridgeData.sandboxNumber, "ExhaustionImpact", 1, 1, 3)
        if ok then index = tonumber(value) or 1 end
    end
    if index < 1 then index = 1 elseif index > 3 then index = 3 end
    local value = BridgeFight.EXHAUSTION_PROFILES[index] or BridgeFight.EXHAUSTION_PROFILES[1]
    BridgeFight.profileTick, BridgeFight.profileValue = tick, value
    return value
end

function BridgeFight.setExhaustion(value)
    local off = value == "off" or value == false
    BridgeFight.exhaustionOn = not off
    BridgeFight.profileTick, BridgeFight.profileValue = nil, nil
    return "exhaustion=" .. (off and "off" or "on")
end

SWING.MIN = 35
SWING.MAX = 120
local HIT_FALLBACK_MAX = 50




local CLIP_FRAMES = {
    Attack1H1 = 60, Attack1H2 = 60, Attack1H3 = 60, Attack1H4 = 60, Attack1H5 = 60,
    Attack1HFloor = 60, Attack1HFloorB = 60,
    Attack2H1 = 60, Attack2H2 = 60, Attack2H3 = 60, Attack2H4 = 60,
    Attack2HFloor = 60, Attack2HFloorB = 60,
    AttackHeavy1 = 150, AttackHeavy2 = 132, AttackHeavy3 = 150, AttackHeavyFloor = 120,
    AttackKnife = 60, AttackKnifeB = 60, AttackKnifeFloor = 82, AttackKnifeFloorB = 82,
    AttackS1 = 60, AttackS1B = 60, AttackS2 = 94, AttackS2B = 94,
    AttackS1Floor = 66, AttackS1FloorB = 66,
    AttackStomp = 74, AttackStompB = 74,
}




local HIT_REACTION = {
    Attack2H1 = "HeadLeft", Attack2H2 = "HeadTop", Attack2H3 = "Uppercut", Attack2H4 = "HeadLeft", Attack2HFloor = "Floor",
    AttackHeavy1 = "HeadLeft", AttackHeavy2 = "HeadTop", AttackHeavy3 = "HeadLeft", AttackHeavyFloor = "Floor",
    Attack1H1 = "HeadLeft", Attack1H2 = "HeadTop", Attack1H3 = "Uppercut", Attack1H4 = "HeadLeft", Attack1H5 = "HeadTop",
    Attack1HFloor = "Floor", AttackS1 = "HeadRight", AttackS2 = "HeadRight", AttackS1Floor = "Floor",
    AttackKnife = "Uppercut", AttackKnifeFloor = "Floor", AttackStomp = "Floor",

    AttackKnifeB = "Uppercut", AttackKnifeFloorB = "Floor", AttackStompB = "Floor", Attack1HFloorB = "Floor",
    Attack2HFloorB = "Floor", AttackS1FloorB = "Floor", AttackS1B = "HeadRight", AttackS2B = "HeadRight",
}

local CRIT_REACTION = {
    AttackS1 = "HitSpearDeath1", AttackS2 = "HitSpearDeath1",
    AttackS1B = "HitSpearDeath1", AttackS2B = "HitSpearDeath1",
    AttackKnife = "KnifeDeath", AttackKnifeB = "KnifeDeath",
}

do
    local add = {}
    for k, v in pairs(HIT_REACTION) do add[#add + 1] = { k, v } end
    for _, kv in ipairs(add) do
        local b = kv[1] .. "Bwd"
        if HIT_REACTION[b] == nil then HIT_REACTION[b] = kv[2] end
        local nb = "NA_" .. b
        if HIT_REACTION[nb] == nil then HIT_REACTION[nb] = kv[2] end
    end
    local addc = {}
    for k, v in pairs(CRIT_REACTION) do addc[#addc + 1] = { k, v } end
    for _, kv in ipairs(addc) do
        local b = kv[1] .. "Bwd"
        if CRIT_REACTION[b] == nil then CRIT_REACTION[b] = kv[2] end
        local nb = "NA_" .. b
        if CRIT_REACTION[nb] == nil then CRIT_REACTION[nb] = kv[2] end
    end
end

local ATTACK_NODES = {}
for _, n in ipairs({ "Attack2H1", "Attack2H2", "Attack2H3", "Attack2H4", "Attack2HFloor", "Attack2HFloorB",
    "AttackHeavy1", "AttackHeavy2", "AttackHeavy3", "AttackHeavyFloor",
    "Attack1H1", "Attack1H2", "Attack1H3", "Attack1H4", "Attack1H5", "Attack1HFloor", "Attack1HFloorB",
    "AttackS1", "AttackS2", "AttackS1B", "AttackS2B", "AttackS1Floor", "AttackS1FloorB", "AttackKnife", "AttackKnifeB", "AttackKnifeFloor",
    "AttackKnifeFloorB", "AttackStomp", "AttackStompB", "AttackBareHands1", "AttackBareHands2", "AttackBareHands3",
    "AttackBareHands4", "AttackBareHands5", "AttackBareHands6", "Shove", "ShoveRifle" }) do ATTACK_NODES[n] = true end
function BridgeFight.isAttackNode(name) return type(name) == "string" and ATTACK_NODES[name] == true end

BridgeFight.BUTTSTROKE_ANIM = "ShoveRifle"
function BridgeFight.buttstrokeOn()
    if BridgeFight.buttstrokeCache ~= nil then return BridgeFight.buttstrokeCache end
    local on = false
    pcall(function()
        local mods = getActivatedMods()
        if mods ~= nil then
            on = mods:contains("Buttstroke") == true or mods:contains("\\Buttstroke") == true
        end
    end)
    BridgeFight.buttstrokeCache = on
    return on
end

local BACK_ATTACK = {
    Attack1H1 = true, Attack1H2 = true, Attack1H3 = true, Attack1H4 = true, Attack1H5 = true,
    Attack2H1 = true, Attack2H2 = true, Attack2H3 = true, Attack2H4 = true,
    AttackS1 = true, AttackS2 = true, AttackKnife = true,
    AttackBareHands1 = true, AttackBareHands2 = true, AttackBareHands3 = true,
    AttackBareHands4 = true, AttackBareHands5 = true, AttackBareHands6 = true,
}
for base in pairs(BACK_ATTACK) do ATTACK_NODES["NA_" .. base .. "Bwd"] = true end

local POSE = {
    seq = 0,
    tokens = {},
    appliedBackwards = false,
}

local function poseToken(name)
    return POSE.tokens[name]
end
BridgeFight.poseToken = poseToken

local function poseTopName()
    local bestName, best = nil, nil
    for name, tok in pairs(POSE.tokens) do
        if tok ~= nil and (best == nil or tok.seq > best.seq) then
            bestName, best = name, tok
        end
    end
    return bestName, best
end

local function refreshPoseMirrors()
    local aim = POSE.tokens.aim
    BridgeFight.aimBump = aim ~= nil and aim.bump or nil
    local best = nil
    for _, name in ipairs({ "melee_step", "gun_step" }) do
        local tok = POSE.tokens[name]
        if tok ~= nil and (best == nil or tok.seq > best.seq) then best = tok end
    end
    local stepBump = best ~= nil and best.bump or nil
    BridgeFight.stepBump = stepBump
    if BridgeMelee ~= nil and BridgeMelee.s ~= nil and BridgeMelee.s.pub ~= nil then
        BridgeMelee.s.pub.stepBump = stepBump
    end
end
BridgeFight.refreshPoseMirrors = refreshPoseMirrors

local function setBodyBump(body, bump)
    if body == nil then return end
    local cur = ""
    pcall(function() cur = tostring(body:getBumpType()) end)
    if cur ~= (bump or "") then pcall(function() body:setBumpType(bump or "") end) end
end

local function setBodyBackwards(body, backwards)
    local want = backwards == true
    if POSE.appliedBackwards == want then return end
    POSE.appliedBackwards = want
    if body ~= nil then pcall(function() body:setAnimatingBackwards(want) end) end
end

local function poseTop(body)
    local name, tok = poseTopName()
    if tok == nil then
        refreshPoseMirrors()
        return nil
    end
    setBodyBump(body, tok.bump)
    setBodyBackwards(body, tok.backwards == true)
    refreshPoseMirrors()
    return name, tok
end
BridgeFight.poseTop = poseTop

function BridgeFight.setCombatPose(body, token, bump, backwards)
    if token == nil then return end
    if bump == nil then
        BridgeFight.clearCombatPose(body, token, nil)
        return
    end
    POSE.seq = POSE.seq + 1
    POSE.tokens[token] = { bump = bump, backwards = backwards == true, seq = POSE.seq }
    poseTop(body)
end

function BridgeFight.clearCombatPose(body, token, bump)
    if token == nil then return end
    local tok = POSE.tokens[token]
    if tok == nil then
        refreshPoseMirrors()
        return
    end
    POSE.tokens[token] = nil
    local removedBump = tok.bump or bump
    local removedBackwards = tok.backwards == true
    local _, nextTok = poseTopName()
    if nextTok ~= nil then
        setBodyBump(body, nextTok.bump)
        setBodyBackwards(body, nextTok.backwards == true)
    else
        if body ~= nil and removedBump ~= nil then
            local cur = ""
            pcall(function() cur = tostring(body:getBumpType()) end)
            if cur == removedBump then pcall(function() body:setBumpType("") end) end
        end
        if removedBackwards then setBodyBackwards(body, false) end
    end
    refreshPoseMirrors()
end

local function isCombatPoseBump(name)
    if type(name) ~= "string" or name == "" then return false end
    if AIM_BUMPS[name] then return true end
    if string.sub(name, 1, 11) == "NA_Backstep" then return true end
    if ATTACK_NODES[name] then return true end
    if name == "ShoveRifle" then return true end
    return false
end

function BridgeFight.resetCombatPose(body)
    local anyBackwards = false
    for _, tok in pairs(POSE.tokens) do
        if tok ~= nil and tok.backwards == true then anyBackwards = true end
    end
    POSE.tokens = {}
    if body ~= nil then
        local cur = ""
        pcall(function() cur = tostring(body:getBumpType()) end)
        if isCombatPoseBump(cur) then pcall(function() body:setBumpType("") end) end
    end
    if anyBackwards or POSE.appliedBackwards then setBodyBackwards(body, false) end
    refreshPoseMirrors()
end

local function setFightState(value)
    if BridgeMelee ~= nil and type(BridgeMelee.publishFacade) == "function" then
        BridgeMelee.publishFacade({ state = value })
    else
        BridgeFight.state = value
    end
end

local function backAttackNode(name)
    if name == nil then return nil end
    local base = name
    if base == "AttackS1B" then base = "AttackS1"
    elseif base == "AttackS2B" then base = "AttackS2"
    elseif base == "AttackKnifeB" then base = "AttackKnife"
    end
    if BACK_ATTACK[base] == true then return "NA_" .. base .. "Bwd" end
    return nil
end

local BARRIER_STATE = { thump = true, climbfence = true, climbwindow = true }
SWING.DEFAULT = 55
local SWING_BY_ANIM = { Stab = 40, Bat = 55, Heavy = 75, Spear = 60, Shove = 45 }


local STALE_END_MAX = 40

















local CRIT_PER_LEVEL = 3
local SKILL_DMG_PER_LEVEL = 0.10
local SKILL_SPEED_PER_LEVEL = 0.03
STR.DMG_PER_LEVEL = 0.05
STR.CENTER = 5
STR.PUSH_BASE = 0.75
STR.PUSH_PER_LEVEL = 0.05
FIT.SPEED_PER_LEVEL = 0.02
FIT.DRAIN_BASE = 1.00
FIT.DRAIN_PER_LEVEL = 0.057
FIT.DRAIN_MIN = 0.43
FIT.RECOVER_BASE = 1.00
FIT.RECOVER_PER_LEVEL = 0.06
FIT.RECOVER_MAX = 1.60
local TIRED_CRIT = 20
local MISS_CHANCE = 0
CROWD.RADIUS = 2.0
CROWD.MISS = 0
CROWD.MISS_MAX = 0







STAM.BASE_SCALE = 0.28
STAM.WEIGHT_MOD = 0.3
STAM.FINAL = 0.04
local FATIGUE_MULT = 1.0
STAM.TWOHAND_DIV = 1.5
STAM.TWOHAND_SCALE = 10
STAM.CLOSE_KILL = 0.2


local CHOP_STAMINA_MULT = 0.5
local FATIGUE_REST = 1 / 10800
local FATIGUE_REST_SIT = 2
local FATIGUE_REST_BUSY = 0.5
local TIRED_SWING = 0.5
local TIRED_MISS = 0
local TIRED_DAMAGE = 0.25
local MULTIHIT_ON = 1
local NO_CLIMB_ON = 1
local COMBATTEXT_ON = 1
local GROUND_BONUS_ON = 1
local MULTIHIT_MAX = 4
local HEAD_SPLIT = 3.0
local REACH_TTL = 120
local REACH_NODES = 240
local REACH_CACHE_MAX = 400
local reachCache = setmetatable({}, { __mode = "k" })
local reachCacheN = 0




SHOVE.ON            = 1
SHOVE.RANGE         = 1.3
SHOVE.DOT           = 0.5
SHOVE.MAX           = 3
SHOVE.COOLDOWN      = 25
SHOVE.FORCE_MULT    = 1.0
SHOVE.KNOCKDOWN     = 1
SHOVE.BEHIND_BONUS  = 5
SHOVE.BEHIND_UNARMED_BONUS = 30
BridgeFight.SHOVE = SHOVE
BridgeFight.SHOVE_COOLDOWN = SHOVE.COOLDOWN

BridgeFight.enabled = true
BridgeFight.guardOnly = false
BridgeFight.target = nil
BridgeFight.state = "idle"
BridgeFight.info = "none"
BridgeFight.playerFightUntil = 0
BridgeFight.playerTarget = nil
BridgeFight.lastHitChar = nil
BridgeFight.lastHitHealth = nil



BridgeFight.blacklist = (BridgeMelee ~= nil and BridgeMelee.blacklist) or setmetatable({}, { __mode = "k" })
BridgeFight.targetInfo = "none"
BridgeFight.fatigue = 0
BridgeFight.crowd = 0
BridgeFight.lastMiss = MISS_CHANCE

local function log(text) if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeFight] " .. tostring(text)) end end
local function warn(text) print("[BridgeFight] " .. tostring(text)) end


local function vlog(text) if Bridge ~= nil and Bridge.verbose then log(text) end end



BridgeFight.COMBAT_DEBUG = false
local function dbg(text)
    if BridgeFight.COMBAT_DEBUG and BridgeLog ~= nil and BridgeLog.on() then print("[BridgeFight] " .. tostring(text)) end
end




local function weaponSkill(item)
    if BridgeSkills == nil or BridgeSkills.categoryFor == nil then return nil, 0, 0 end
    local cat = BridgeSkills.categoryFor(item)
    if cat == nil then return nil, 0, 0 end
    local raw = BridgeSkills.level(cat) or 0
    local eff = (cat == "Axe") and raw or math.max(0, raw - 1)
    return cat, raw, eff
end

local function strengthLevel()
    if BridgeSkills == nil or BridgeSkills.level == nil then return STR.CENTER end
    return BridgeSkills.level("Strength") or STR.CENTER
end

local function damageMultiplier(skillEff, str)
    return 1 + SKILL_DMG_PER_LEVEL * (skillEff or 0) + STR.DMG_PER_LEVEL * ((str or STR.CENTER) - STR.CENTER)
end

local function pushMultiplier(str)
    return STR.PUSH_BASE + STR.PUSH_PER_LEVEL * (str or 0)
end




local function fitnessLevel()
    if BridgeSkills == nil or BridgeSkills.level == nil then return 0 end
    return BridgeSkills.level("Fitness") or 0
end

local function fitnessSpeedAdd(n)
    n = math.max(0, math.min(10, n or 0))
    return FIT.SPEED_PER_LEVEL * n
end

local function fitnessDrainMult(n)
    n = math.max(0, math.min(10, n or 0))
    return math.max(FIT.DRAIN_MIN, FIT.DRAIN_BASE - FIT.DRAIN_PER_LEVEL * n)
end

local function fitnessRecoverMult(n)
    n = math.max(0, math.min(10, n or 0))
    return math.min(FIT.RECOVER_MAX, FIT.RECOVER_BASE + FIT.RECOVER_PER_LEVEL * n)
end

local function dist(a, b)
    local dx, dy = a:getX() - b:getX(), a:getY() - b:getY()
    return math.sqrt(dx * dx + dy * dy)
end

local function bodyVarImpl(z)
    return z:getVariableBoolean("NotAloneBody")
end

local function isBody(z)
    if BridgeZScan ~= nil and type(BridgeZScan.cachedBodyVar) == "function" then
        local v = BridgeZScan.cachedBodyVar(z)
        if v ~= nil then return v == true end
    end
    local ok, v = pcall(bodyVarImpl, z)
    return ok and v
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
    return BridgeFight.ownerRisen(z, red)
end

local function zsHarmless(z)
    if z == nil then return false end
    if BridgeZScan ~= nil and type(BridgeZScan.isHarmless) == "function" then
        return BridgeZScan.isHarmless(z) == true
    end
    return BridgeData.harmless(z) == true
end



local function remoteZombie(z)
    if z == nil then return false end
    if BridgeZScan ~= nil and type(BridgeZScan.isRemote) == "function" then
        return BridgeZScan.isRemote(z) == true
    end
    if not isClient() then return false end
    local ok, v = pcall(z.isRemoteZombie, z)
    return ok and v == true
end


local function bareHands()
    if BridgeFight.bareHands == nil then
        BridgeFight.bareHands = instanceItem("Base.BareHands")
    end
    return BridgeFight.bareHands
end

local function weapon(body)
    local item = body:getPrimaryHandItem()



    local thrown = false
    if item ~= nil and type(item.getSwingAnim) == "function" then
        local okSwing, swing = pcall(item.getSwingAnim, item)
        thrown = okSwing and swing == "Throw"
    end
    if item ~= nil and instanceof(item, "HandWeapon") and not item:isRanged() and not thrown then return item end
    return bareHands()
end

local function weaponKind(item)
    return WeaponType.getWeaponType(item)
end

local function attackAnims(item, prone, crit)
    local kind = weaponKind(item)
    if item:getFullType() == "Base.BareHands" or kind == WeaponType.UNARMED then
        if prone then return { "AttackStomp" }, "AttackStomp" end
        return { "AttackBareHands1", "AttackBareHands2", "AttackBareHands3",
                 "AttackBareHands4", "AttackBareHands5", "AttackBareHands6" }, item:getSwingSound()
    elseif kind == WeaponType.TWO_HANDED or kind == WeaponType.HEAVY then
        if prone then return { "Attack2HFloor" }, item:getSwingSound() end
        if crit then return { "Attack2H4" }, item:getSwingSound() end
        return { "Attack2H1", "Attack2H2", "Attack2H3" }, item:getSwingSound()
    elseif kind == WeaponType.ONE_HANDED then
        if prone then return { "Attack1HFloor" }, item:getSwingSound() end
        if crit then return { "Attack1H4", "Attack1H5" }, item:getSwingSound() end
        return { "Attack1H1", "Attack1H2", "Attack1H3" }, item:getSwingSound()
    elseif kind == WeaponType.SPEAR then
        if prone then return { "AttackS1Floor" }, item:getSwingSound() end
        if crit then return { "AttackS2" }, item:getSwingSound() end
        return { "AttackS1" }, item:getSwingSound()
    elseif kind == WeaponType.KNIFE then
        if prone then return { "AttackKnifeFloor" }, item:getSwingSound() end
        return { "AttackKnife" }, item:getSwingSound()
    end
    if prone then return { "Attack2HFloor" }, item:getSwingSound() end
    return { "Attack2H1", "Attack2H2", "Attack2H3", "Attack2H4" }, item:getSwingSound()
end
BridgeFight.attackAnims = attackAnims

SHOVE.TIMING = { Shove = { 50, 8 }, ShoveRifle = { 45, 5 } }
BridgeFight.SHOVE_TIMING = SHOVE.TIMING
function BridgeFight.swingTiming(anim)
    local t = SHOVE.TIMING[anim or "Shove"] or SHOVE.TIMING.Shove
    return t[1], t[2]
end

function BridgeFight.weaponReach(body, item)
    local it = item or weapon(body)
    local range, minAngle = 1.0, 0
    if it ~= nil then
        if type(it.getMaxRange) == "function" then
            local okRange, gotRange = pcall(it.getMaxRange, it)
            if okRange then range = gotRange end
        end
        if type(it.getMinAngle) == "function" then
            local okMin, gotMin = pcall(it.getMinAngle, it)
            if okMin then minAngle = gotMin end
        end
    end
    if type(range) ~= "number" or range <= 0 then range = SHOVE.RANGE end
    if type(minAngle) ~= "number" then minAngle = 0 end
    return {
        item = it,
        range = range,
        hitTol = 0.3,
        minAngle = minAngle,
        shoveReach = range,
        shoveDot = SHOVE.DOT,
        shoveGunReach = SHOVE.RANGE - 0.25,
    }
end

local function aimBump(item, moving)
    if item == nil then return nil end
    local kind = weaponKind(item)
    if item:getFullType() == "Base.BareHands" or kind == WeaponType.UNARMED then return nil end
    local suffix = nil
    if kind == WeaponType.ONE_HANDED or kind == WeaponType.KNIFE then suffix = "1H"
    elseif kind == WeaponType.HEAVY then suffix = "Heavy"
    elseif kind == WeaponType.SPEAR then suffix = "Spear"
    else suffix = "2H" end
    return (moving and "NA_AimWalk" or "NA_Aim") .. suffix
end

local function plantAimBump(body, name, moving, d)
    if body == nil or name == nil then return end
    local prev = poseToken("aim")
    local prevBump = prev ~= nil and prev.bump or nil
    BridgeFight.setCombatPose(body, "aim", name, false)
    if prevBump ~= name then
        log(string.format("aim stance start %s %s d=%.2f", tostring(name), moving and "walk" or "idle", tonumber(d) or -1))
    end
end

local function clearAimBump(body, reason)
    local prev = poseToken("aim")
    if prev ~= nil then
        BridgeFight.clearCombatPose(body, "aim", prev.bump)
        log(string.format("aim stance end %s %s", tostring(prev.bump), tostring(reason or "")))
    else
        BridgeFight.clearCombatPose(body, "aim", nil)
    end
end

local function actionBusy()
    return BridgeMove ~= nil and (BridgeMove.doorAct ~= nil or BridgeMove.window ~= nil
        or BridgeMove.cross ~= nil or BridgeMove.pendingClimb ~= nil)
end

local function plantWalkAim(body, name, d)
    if actionBusy() then return false end
    local cur = ""
    pcall(function() cur = tostring(body:getBumpType()) end)
    if cur ~= "" and cur ~= "StartMove" and not AIM_BUMPS[cur] then return false end
    plantAimBump(body, name, true, d)
    return true
end

local CLASS_KINDS = {
    standing = { kind = "standing", targetable = true, danger = true, crowd = true, shoveable = true, floorAnim = false, pressing = false },
    climber = { kind = "standing", targetable = true, danger = true, crowd = true, shoveable = false, floorAnim = false, pressing = false },
    crawler = { kind = "crawler", targetable = true, danger = true, crowd = true, shoveable = false, floorAnim = true, pressing = false },
    downed = { kind = "downed", targetable = true, danger = false, crowd = false, shoveable = false, floorAnim = true, pressing = false },
    dead = { kind = "dead", targetable = false, danger = false, crowd = false, shoveable = false, floorAnim = false, pressing = false },
    invalid = { kind = "invalid", targetable = false, danger = false, crowd = false, shoveable = false, floorAnim = false, pressing = false },
}
BridgeFight.CLASS_KINDS = CLASS_KINDS

local classifyAt = setmetatable({}, { __mode = "k" })
local classifyVal = setmetatable({}, { __mode = "k" })

local function classifyUncached(z)
    if z == nil then return CLASS_KINDS.invalid end
    if type(z.isExistInTheWorld) == "function" then
        local okWorld, inWorld = pcall(z.isExistInTheWorld, z)
        if okWorld and inWorld == false then return CLASS_KINDS.invalid end
    end
    local dead = false
    local killFn = z.isOnKillDone
    if type(killFn) == "function" then
        local okKill, killDone = pcall(killFn, z)
        if okKill and killDone == true then dead = true end
    end
    if not dead and type(z.isDead) == "function" then
        local okDead, isDead = pcall(z.isDead, z)
        if okDead and isDead == true then dead = true end
    end
    if not dead and type(z.isAlive) == "function" then
        local okAlive, alive = pcall(z.isAlive, z)
        if okAlive and alive == false then dead = true end
    end
    if not dead and type(z.getHealth) == "function" then
        local okHp, hp = pcall(z.getHealth, z)
        if okHp and type(hp) == "number" and hp <= 0 then dead = true end
    end
    if dead then return CLASS_KINDS.dead end
    local asn, crawl, prone = "?", false, false
    local asnFn = z.getActionStateName
    if type(asnFn) == "function" then
        local okAsn, gotAsn = pcall(asnFn, z)
        if okAsn and gotAsn ~= nil then asn = tostring(gotAsn) end
    end
    if type(asn) ~= "string" then asn = "?" end
    local crawlFn = z.isCrawling
    if type(crawlFn) == "function" then
        local okCrawl, crawlNow = pcall(crawlFn, z)
        crawl = okCrawl and crawlNow == true
    end
    local proneFn = z.isProne
    if type(proneFn) == "function" then
        local okProne, proneNow = pcall(proneFn, z)
        prone = okProne and proneNow == true
    end
    if crawl then return CLASS_KINDS.crawler end
    if prone or asn == "onground" or asn == "sitonground" or string.sub(asn, 1, 5) == "getup" then
        return CLASS_KINDS.downed
    end
    if asn == "climbfence" or asn == "climbwindow" then
        return CLASS_KINDS.climber
    end
    return CLASS_KINDS.standing
end

function BridgeFight.classifyTarget(z)
    if z == nil then return CLASS_KINDS.invalid end
    local tick = Bridge ~= nil and Bridge.tick or 0
    if classifyAt[z] == tick then return classifyVal[z] end
    local cls = classifyUncached(z)
    classifyAt[z] = tick
    classifyVal[z] = cls
    return cls
end

function BridgeFight.isProne(z)
    local kind = BridgeFight.classifyTarget(z).kind
    return kind == "crawler" or kind == "downed"
end
function BridgeFight.isKnockedDown(z)
    return BridgeFight.classifyTarget(z).kind == "downed"
end
function BridgeFight.isCrawler(z)
    return BridgeFight.classifyTarget(z).kind == "crawler"
end



local function wallBetween(a, b)
    local blocked = false
    pcall(function()
        local sa, sb = a:getCurrentSquare(), b:getCurrentSquare()
        if sa == nil or sb == nil then return end
        if sa:getZ() ~= sb:getZ() then blocked = true return end
        local dx, dy = sb:getX() - sa:getX(), sb:getY() - sa:getY()
        if dx == 0 and dy == 0 then return end
        if math.abs(dx) > 1 or math.abs(dy) > 1 then return end
        blocked = sa:isBlockedTo(sb)
    end)
    return blocked
end
BridgeFight.wallBetween = wallBetween





local function swingFrames(body, item, anim, crit)
    if item == nil then item = body end
    local t = nil
    pcall(function() t = item:getSwingTime() end)
    local kind = "?"
    pcall(function() kind = item:getType() end)
    if BridgeFight.swingLogged ~= kind then
        BridgeFight.swingLogged = kind
        local mn = nil
        pcall(function() mn = item:getMinimumSwingTime() end)
        vlog("weapon " .. tostring(kind) .. " swingTime=" .. tostring(t) ..
            " minSwing=" .. tostring(mn) .. " dmg=" .. tostring(item:getMinDamage()) ..
            ".." .. tostring(item:getMaxDamage()))
    end
    local itemAnim, speed = nil, 1.0
    pcall(function() itemAnim = item:getSwingAnim() end)
    pcall(function() speed = item:getBaseSpeed() end)
    if type(speed) ~= "number" or speed <= 0 then speed = 1.0 end
    local _, _, eff = weaponSkill(item)
    speed = speed + SKILL_SPEED_PER_LEVEL * (eff or 0)
    speed = speed + fitnessSpeedAdd(fitnessLevel())
    local len = math.floor((SWING_BY_ANIM[itemAnim] or SWING.DEFAULT) / speed + 0.5)
    if len < SWING.MIN then len = SWING.MIN end
    if len > SWING.MAX then len = SWING.MAX end
    return len, math.min(math.floor(len * 0.45 + 0.5), HIT_FALLBACK_MAX)
end
BridgeFight.swingFrames = swingFrames



local function crowdAround(body, radius)
    radius = radius or CROWD.RADIUS
    local n = 0
    if body == nil then return n end
    local red = nil
    pcall(function() red = BridgeData.owner() end)
    local S = nil
    if BridgeFight.combatSnapshot ~= nil then
        local ok, snap = pcall(BridgeFight.combatSnapshot, body, red)
        if ok then S = snap end
    end
    if S ~= nil and S.enemies ~= nil then
        for i = 1, #S.enemies do
            local e = S.enemies[i]
            if e.z ~= body and e.kind ~= "dead" and e.kind ~= "invalid"
                and e.dSelf ~= nil and e.dSelf < radius then
                n = n + 1
            end
        end
    end
    return n
end
BridgeFight.crowdAround = crowdAround


local function missChance(body)
    local crowd = crowdAround(body)
    BridgeFight.crowd = crowd
    local fromCrowd = math.min(CROWD.MISS_MAX, CROWD.MISS * math.max(0, crowd - 1))
    local chance = MISS_CHANCE + TIRED_MISS * BridgeFight.profile().missScale * BridgeFight.fatigue + fromCrowd
    BridgeFight.lastMiss = chance
    return math.min(90, chance)
end



local function sayFatigue()
    if BridgeMoments == nil then return end
    local FS = BridgeFight.fatigueSpeech
    local prof = BridgeFight.profile()
    if prof.speech == "level" then
        local level = BridgeFight.exhaustionLevel()
        if level >= 3 then FS.recovered = false end
        if level > (FS.level or 0) then
            local event, cool = nil, 0
            if level == 1 or level == 2 then
                event, cool = "EvWinded", 120 * 60
            elseif level == 3 then
                event, cool = "EvSpent", 180 * 60
            elseif level == 4 then
                event, cool = "EvExhausted", 240 * 60
            end
            local said = false
            if event ~= nil then
                pcall(function() said = BridgeMoments.say(event, cool, true, event) == true end)
            end
            if said then FS.level = level end
        elseif level <= 2 and FS.recovered == false then
            local said = false
            pcall(function() said = BridgeMoments.say("EvRecovered", 120 * 60, true, "EvRecovered") == true end)
            if said then FS.recovered = true end
        end
        return
    end


    if not FS.tired and BridgeFight.fatigue >= TIRED_SAY then
        local said = false
        pcall(function() said = BridgeMoments.say("EvWinded", 2 * 3600, true) == true end)
        if said then FS.tired = true end
    elseif FS.tired and BridgeFight.fatigue <= RESTED_SAY then


        local said = false
        pcall(function() said = BridgeMoments.say("EvRested", 2 * 3600, true) == true end)
        if said then FS.tired = false end
    end
end

function BridgeFight.addFatigue(delta, opts)
    opts = opts or {}
    local before = BridgeFight.exhaustionLevel()
    local f = (tonumber(BridgeFight.fatigue) or 0) + (tonumber(delta) or 0)
    if f > 1 then f = 1 elseif f < 0 then f = 0 end
    BridgeFight.fatigue = f
    if opts.lastTire ~= nil then BridgeFight.lastTire = opts.lastTire end
    if opts.say == "none" then
        -- no speech
    elseif opts.say == "increase" then
        if BridgeFight.exhaustionLevel() > before then sayFatigue() end
    else
        sayFatigue()
    end
    return f
end

function BridgeFight.staminaTick(body)
    if Bridge == nil or body == nil then return end
    if not Bridge.alive() or Bridge.kind ~= "zombie" then return end
    local prof = BridgeFight.profile()
    if (tonumber(prof.moveDrain) or 0) <= 0 then return end
    if Bridge.mp then
        local owner, player = nil, nil
        pcall(function() owner = BridgeData.owner() end)
        pcall(function() player = getPlayer() end)
        if owner == nil or player == nil or owner ~= player then return end
    end
    local move = rawget(_G, "BridgeMove")
    if move == nil then return end
    if move.walkType ~= "Run" then return end
    if move.stepTick == nil or (Bridge.time - move.stepTick) > 5 then return end
    local red, sprinting = nil, false
    pcall(function() red = BridgeData.owner() end)
    if red ~= nil then pcall(function() sprinting = red:isSprinting() == true end) end
    local globals = rawget(_G, "ZomboidGlobals")
    local rate
    if sprinting and move.redMoving == true then
        rate = (globals ~= nil and tonumber(globals.SprintingEnduranceReduce)) or 0.000455
    else
        rate = (globals ~= nil and tonumber(globals.RunningEnduranceReduce)) or 0.000052
    end
    local delta = rate * (tonumber(prof.moveDrain) or 0) * (tonumber(Bridge.dt) or 1)
    BridgeFight.addFatigue(delta, { say = "increase" })
end



local function tire(item, dealt, hp, prone, body)
    local w, fat, endu, maxD = 1.0, 1.0, 1.0, 1.0
    pcall(function() w = item:getWeight() end)


    pcall(function() fat = item:getFatigueMod(body) end)
    pcall(function() endu = item:getEnduranceMod() end)
    pcall(function() maxD = item:getMaxDamage() end)
    if type(w) ~= "number" then w = 1.0 end
    if type(fat) ~= "number" or fat <= 0 then fat = 1.0 end
    if type(endu) ~= "number" or endu <= 0 then endu = 1.0 end
    if type(maxD) ~= "number" or maxD <= 0 then maxD = 1.0 end
    local two = false
    pcall(function() two = item:isTwoHandWeapon() end)

    local oneHand = 0
    if two and BridgeFight.oneHanded then oneHand = w / STAM.TWOHAND_DIV / STAM.TWOHAND_SCALE end
    local cost = (w * STAM.BASE_SCALE * fat * endu * STAM.WEIGHT_MOD + oneHand) * STAM.FINAL
    local scale = 1
    if prone then
        scale = STAM.CLOSE_KILL
    elseif dealt ~= nil and dealt > 0 then
        scale = math.min(math.min(dealt, hp or dealt) / maxD, 1)
    end
    local fitDrain = fitnessDrainMult(fitnessLevel())
    local delta = cost * scale * FATIGUE_MULT * fitDrain
    BridgeFight.addFatigue(delta, { lastTire = delta, say = "always" })
end


local function restScale()
    local m = 1
    if BridgeTask ~= nil and type(BridgeTask.ffMult) == "function" then
        pcall(function() m = BridgeTask.ffMult() end)
    else
        pcall(function() m = getGameTime():getTrueMultiplier() end)
    end
    if type(m) ~= "number" or m < 1 then m = 1 end
    if m > 10 then m = 10 end
    return m
end


local function rest(busy, sitting)
    if BridgeFight.fatigue <= 0 then return end
    local r = FATIGUE_REST * (busy and FATIGUE_REST_BUSY or 1)

    if Bridge.pose ~= nil or sitting then r = r * FATIGUE_REST_SIT end

    r = r * (Bridge.dt or 1) * restScale()
    r = r * fitnessRecoverMult(fitnessLevel())
    BridgeFight.addFatigue(-r, { say = "always" })
end
BridgeFight.rest = rest






function BridgeFight.tireTree(axe, body)
    local w, fat, charFat, endu = 1.0, 1.0, 1.0, 1.0
    local useEnd = true
    pcall(function() useEnd = axe:isUseEndurance() end)
    if axe == nil or body == nil or not useEnd then return 0 end
    pcall(function() w = axe:getWeight() end)
    pcall(function() fat = axe:getFatigueMod(body) end)
    pcall(function() charFat = body:getFatigueMod() end)
    pcall(function() endu = axe:getEnduranceMod() end)
    if type(w) ~= "number" or w <= 0 then w = 1.0 end
    if type(fat) ~= "number" or fat <= 0 then fat = 1.0 end
    if type(charFat) ~= "number" or charFat <= 0 then charFat = 1.0 end
    if type(endu) ~= "number" or endu <= 0 then endu = 1.0 end
    local use = w * fat * charFat * endu * 0.1 * 0.041
    local two = false
    pcall(function() two = axe:isTwoHandWeapon() end)
    if two then use = use + w / 1.5 / 10 / 20 end
    local fitLevel = fitnessLevel()
    use = use * CHOP_STAMINA_MULT
    use = use * fitnessDrainMult(fitLevel)
    if use > 0 then
        BridgeFight.addFatigue(use, { lastTire = use, say = "always" })
        dbg(string.format("FIT chop L%d drain x%.2f rec x%.2f fatigue=%.2f",
            fitLevel, fitnessDrainMult(fitLevel), fitnessRecoverMult(fitLevel), BridgeFight.fatigue))
    end
    return use
end

local function critRoll(item)
    local critChance, critMult = 0, 1
    pcall(function() critChance = item:getCriticalChance() end)
    pcall(function() critMult = item:getCriticalDamageMultiplier() end)
    if type(critChance) ~= "number" then critChance = 0 end
    if type(critMult) ~= "number" or critMult <= 0 then critMult = 1 end
    local _, _, eff = weaponSkill(item)
    local tired = TIRED_CRIT * BridgeFight.fatigue
    if BridgeFight.profile().critMode == "level" then tired = 5 * BridgeFight.exhaustionLevel() end
    critChance = math.max(10, math.min(90, critChance + CRIT_PER_LEVEL * eff - tired))
    return ZombRand(100) < critChance, critChance, critMult
end

local function headSound(item)
    local kind = nil
    pcall(function() kind = WeaponType.getWeaponType(item) end)
    if kind == WeaponType.SPEAR or kind == WeaponType.KNIFE then return "NA_HeadStab" end
    local cat = nil
    pcall(function() cat = item:getDamageCategory() end)
    if cat == "Blunt" then return "NA_HeadSmash" end
    if cat == "Slash" or cat == "Stab" then return "NA_HeadSlice" end
    return "NA_HeadSmash"
end

local function combatTextHit(victim, item, crit)
    if COMBATTEXT_ON ~= 1 then return end
    if CombatTextCache == nil or CombatTextCache.TrackingList == nil then return end
    pcall(function()
        local uid = victim:getUID()
        local hp = victim:getHealth() * 100.0
        local tick = getGameTime():getCalender():getTimeInMillis()
        local itm = CombatTextCache.TrackingList[uid]
        if itm == nil then
            CombatTextCache.TrackingList[uid] = { fullHp = hp, hp = hp, isDead = victim:isDead(),
                entity = victim, isOnFire = false, isBleeding = false, weapon = item, isCrit = crit, tick = tick }
            CombatTextCache.TrackingListCount = (CombatTextCache.TrackingListCount or 0) + 1
            itm = CombatTextCache.TrackingList[uid]
        else
            itm.weapon = item
            itm.isCrit = crit
            itm.tick = tick
        end
        if CombatTextCache.HealthBarManagers ~= nil then
            for _, m in pairs(CombatTextCache.HealthBarManagers) do
                if m ~= nil then pcall(function() m:onHit(uid, item, crit, itm) end) end
            end
        end
    end)
end

local function computeSwing(item, fixedDmg)
    local P = BridgeMelee ~= nil and BridgeMelee.s ~= nil and BridgeMelee.s.pub or {}
    local crit, critChance, critMult
    if P.swingCrit ~= nil then
        crit = P.swingCrit
        critChance = P.swingCritChance or 0
        critMult = P.swingCritMult or 1
    else
        crit, critChance, critMult = critRoll(item)
    end
    local dmg, rawDmg
    local headFloor = false
    local cat, rawSkill, eff = weaponSkill(item)
    local str = strengthLevel()
    local fitN = fitnessLevel()
    local mult = damageMultiplier(eff, str)
    if type(fixedDmg) == "number" then
        dmg = fixedDmg
        rawDmg = BridgeFight.lastRawDmg or fixedDmg
    else
        local dmgMin, dmgMax = 0.3, 1.0
        pcall(function() dmgMin = item:getMinDamage() end)
        pcall(function() dmgMax = item:getMaxDamage() end)
        dmg = dmgMin + (dmgMax - dmgMin) * ZombRandFloat(0, 1)
        rawDmg = dmg
        if crit then dmg = dmg * math.max(2, critMult) end
        dmg = dmg * mult
        dmg = dmg * (1 - TIRED_DAMAGE * BridgeFight.profile().damageScale * BridgeFight.fatigue)
        if GROUND_BONUS_ON == 1 and P.floorSwing then
            dmg = dmg * math.max(critMult, 5)
        end
        if P.floorSwing then
            headFloor = ZombRand(2) > 0
            if headFloor then dmg = dmg * HEAD_SPLIT end
        end
        BridgeFight.lastRawDmg = rawDmg
        BridgeFight.lastHitDmg = dmg
    end
    dbg(string.format("HIT %s roll=%.3f crit=%s skill=%s L%d(eff %d, +%d%%) str=%d(+%d%%) mult=%.2f dmg=%.3f fatigue=%.2f fit=L%d(spd+%.0f%% drain x%.2f rec x%.2f)",
        tostring(item:getType()), rawDmg or 0,
        crit and ("x" .. tostring(math.max(2, critMult))) or "no",
        tostring(cat or "-"), rawSkill or 0, eff or 0,
        math.floor(SKILL_DMG_PER_LEVEL * (eff or 0) * 100 + 0.5),
        str or STR.CENTER, math.floor(STR.DMG_PER_LEVEL * ((str or STR.CENTER) - STR.CENTER) * 100 + 0.5),
        mult, dmg, BridgeFight.fatigue,
        fitN, fitnessSpeedAdd(fitN) * 100, fitnessDrainMult(fitN), fitnessRecoverMult(fitN)))
    BridgeFight.lastHead = headFloor
    return crit, critChance, critMult, dmg, rawDmg, headFloor
end

function BridgeFight.confirmKill(victim)
    pcall(function() BridgeCallout.kill(victim) end)
    pcall(function() if BridgeKills ~= nil then BridgeKills.credit(victim) BridgeKills.confirm(victim) end end)
end

local function hitTarget(body, item, victim, noMiss, fixedDmg, reach, kind)
    local isAnimal = instanceof(victim, "IsoAnimal")
    local range = (reach ~= nil and reach.range) or item:getMaxRange()
    local hitTol = (reach ~= nil and reach.hitTol) or 0.3
    if BridgeKnoxNpc ~= nil and BridgeKnoxNpc.isNpc(victim) then
        local d = dist(body, victim)
        if d >= range + hitTol then return string.format("miss range d=%.2f r=%.2f", d, range), false end
        if wallBetween(body, victim) then return "miss wall", false end
        local miss = 0
        if not noMiss then
            miss = missChance(body)
            if miss > 0 and ZombRand(100) >= 100 - miss then
                return string.format("miss roll (%.0f%% f=%.2f crowd=%d)", miss, BridgeFight.fatigue, BridgeFight.crowd), false
            end
        end
        local crit, critChance, critMult, dmg, rawDmg, headFloor = computeSwing(item, fixedDmg)
        local hpBefore = 0
        pcall(function() hpBefore = victim:getHealth() end)
        BridgeKnoxNpc.hit(victim, body, item, dmg, crit)
        combatTextHit(victim, item, crit)
        tire(item, rawDmg, hpBefore, false, body)
        vlog(string.format("hit knox npc %s dmg=%.2f hp=%.2f crit=%.0f%%", tostring(item:getType()),
            dmg, hpBefore, critChance))
        return "hit", true
    end
    local fake = isAnimal and nil or getCell():getFakeZombieForHit()
    local d = dist(body, victim)

    if d >= range + hitTol then return string.format("miss range d=%.2f r=%.2f", d, range), false end
    if isAnimal then
        if victim:isDead() then return "miss dead", false end
    elseif kind ~= nil then
        if kind == "dead" or kind == "invalid" then return "miss killdone", false end
    elseif victim:isOnKillDone() then
        return "miss killdone", false
    end
    if wallBetween(body, victim) then return "miss wall", false end

    local miss = 0
    if not noMiss then
        miss = missChance(body)
        if miss > 0 and ZombRand(100) >= 100 - miss then
            if not isAnimal then pcall(function() victim:setHitFromBehind(false) end) end
            if (BridgeFight.crowd or 0) >= 2 then pcall(function() BridgeCallout.noRoom() end) end
            return string.format("miss roll (%.0f%% f=%.2f crowd=%d)", miss, BridgeFight.fatigue, BridgeFight.crowd), false
        end
    end

    local crit, critChance, critMult, dmg, rawDmg, headFloor = computeSwing(item, fixedDmg)

    local hpBefore = 0
    pcall(function() hpBefore = victim:getHealth() end)

    if isAnimal then
        if BridgeAnimals ~= nil then BridgeAnimals.attack(victim, dmg, body) end
        tire(item, rawDmg, hpBefore, false, body)
        vlog(string.format("hit animal %s dmg=%.3f hp=%.2f%s crit=%.0f%%", tostring(item:getType()),
            dmg, hpBefore, crit and " CRIT" or "", critChance))
        return "hit", false
    end

    local behind = body:isBehind(victim)
    victim:setHitFromBehind(behind)
    victim:setAttackedBy(fake)

    victim:setPlayerAttackPosition(victim:testDotSide(body))
    pcall(function() victim:setHitHeadWhileOnFloor(headFloor and 1 or 0) end)
    pcall(function() victim:setHitLegsWhileOnFloor(false) end)


    local P = BridgeMelee ~= nil and BridgeMelee.s ~= nil and BridgeMelee.s.pub or {}
    local reaction = HIT_REACTION[P.anim or ""] or ""
    if crit then
        local cr = CRIT_REACTION[P.anim or ""]
        if cr ~= nil then reaction = cr end
    end
    pcall(function()
        if victim:getEatBodyTarget() ~= nil then reaction = victim:getVariableBoolean("onknees") and "OnKnees" or "Eating" end
    end)
    if reaction ~= "" then
        pcall(function() victim:setHitReaction(reaction) end)
    else
        pcall(function()
            victim:setStaggerBack(true)
            victim:setHitReaction("")
        end)
    end
    BridgeFight.lastReaction = reaction
    combatTextHit(victim, item, crit)
    BridgeFight.lastHeadSound = nil
    if headFloor then
        local hs = headSound(item)
        if hs ~= nil then
            pcall(function()
                local em = victim:getEmitter()
                if em ~= nil then em:playSound(hs) end
            end)
            BridgeFight.lastHeadSound = hs
        end
    end
    victim:Hit(item, fake, dmg, false, 1, false)

    BridgeFight.confirmKill(victim)

    local floorHit = kind == "crawler" or kind == "downed"
    if kind == nil then floorHit = BridgeFight.isProne(victim) end
    tire(item, rawDmg, hpBefore, floorHit, body)
    pcall(function() victim:playSound(item:getZombieHitSound()) end)

    pcall(function()
        vlog(string.format("hit %s dmg=%.2f%s hp=%.2f->%.2f f=%.3f (+%.4f) miss=%.0f%% crit=%.0f%% crowd=%d head=%s reaction=%s snd=%s", tostring(item:getType()),
            dmg, crit and " CRIT" or "", hpBefore, victim:getHealth(), BridgeFight.fatigue, BridgeFight.lastTire or 0, miss, critChance, BridgeFight.crowd,
            tostring(BridgeFight.lastHead), BridgeFight.lastReaction ~= "" and tostring(BridgeFight.lastReaction) or "stagger",
            tostring(BridgeFight.lastHeadSound or "-")))
    end)



    pcall(function()
        if body:DistToSquared(victim) < 2 and math.abs(body:getZ() - victim:getZ()) < 0.5 then
            body:addBlood(nil, false, false, false)
        end
    end)

    if BridgeMelee ~= nil and type(BridgeMelee.clearShoveStreak) == "function" then
        pcall(BridgeMelee.clearShoveStreak)
    end

    return "hit", true
end




local function visible(z, red)
    local viewer = red
    if red ~= nil then
        local okDead, dead = pcall(red.isDead, red)
        if okDead and dead and Bridge.body ~= nil then viewer = Bridge.body end
    end
    if viewer == nil then return true end
    if BridgeZScan ~= nil and type(BridgeZScan.canSee) == "function" then
        local okSee, seen = pcall(BridgeZScan.canSee, z, viewer, nil)
        if okSee then return seen == true end
    end
    local okSee, v = pcall(viewer.CanSee, viewer, z)
    if okSee then return v == true end
    return true
end
BridgeFight.visible = visible



local function reachableImpl(body, z)
    local bsq, zsq = body:getCurrentSquare(), z:getCurrentSquare()
    if bsq == nil or zsq == nil then return true end
    local bx, by, bz = bsq:getX(), bsq:getY(), bsq:getZ()
    local zx, zy, zz = zsq:getX(), zsq:getY(), zsq:getZ()
    local rec = reachCache[z]
    if rec ~= nil and rec.bx == bx and rec.by == by and rec.bz == bz
            and rec.zx == zx and rec.zy == zy and rec.zz == zz
            and (Bridge.time - rec.tick) < REACH_TTL then
        return rec.reach
    end
    local reach = false
    if BridgeMove ~= nil and BridgeMove.lineClear ~= nil then
        reach = BridgeMove.lineClear(body, z:getX(), z:getY(), z:getZ()) == true
        if not reach and BridgeMove.walkReach ~= nil then
            reach = BridgeMove.walkReach(body, z:getX(), z:getY(), z:getZ(), REACH_NODES) == true
        end
    end
    reachCache[z] = { bx = bx, by = by, bz = bz, zx = zx, zy = zy, zz = zz, tick = Bridge.time, reach = reach }
    reachCacheN = reachCacheN + 1
    if reachCacheN > REACH_CACHE_MAX then
        reachCache = setmetatable({}, { __mode = "k" })
        reachCacheN = 0
    end
    return reach
end

function BridgeFight.reachable(body, z)
    local ok, res = pcall(reachableImpl, body, z)
    if ok then return res == true end
    return true
end




function BridgeFight.mode()
    if BridgeMelee ~= nil and type(BridgeMelee.mode) == "function" then return BridgeMelee.mode() end
    return BridgeData.COMBAT.bodyguard
end


BridgeFight.SPEED_SCORE = {
    sprinter = -2.2,
    fast     = -1.1,
    shambler =  0.0,
    crawler  =  1.1,
}

local speedAt = setmetatable({}, { __mode = "k" })
local speedVal = setmetatable({}, { __mode = "k" })

function BridgeFight.speedClass(z)
    if z == nil then return nil end
    local tick = Bridge ~= nil and Bridge.tick or 0
    if speedAt[z] == tick then
        local v = speedVal[z]
        if v == false then return nil end
        return v
    end
    local cls = nil
    if BridgeData.isZombie(z) then
        local crawling = false
        if type(z.isCrawling) == "function" then
            pcall(function() crawling = z:isCrawling() == true end)
        end
        if crawling then
            cls = "crawler"
        elseif type(z.getSpeedType) == "function" then
            local t = -1
            pcall(function() t = z:getSpeedType() end)
            if t == 1 then cls = "sprinter"
            elseif t == 2 then cls = "fast"
            elseif t == 3 then cls = "shambler" end
        end
    end
    speedAt[z] = tick
    speedVal[z] = cls or false
    return cls
end

function BridgeFight.speedScore(z)
    local c = BridgeFight.speedClass(z)
    if c == nil then return 0 end
    return BridgeFight.SPEED_SCORE[c] or 0
end

function BridgeFight.speedName(z)
    return BridgeFight.speedClass(z) or "?"
end


function BridgeFight.threat(z, body, red, mode, dSelf, dRed, zx, zy, zz)
    mode = mode or BridgeFight.mode()
    local bySelf = BridgeFight.guardOnly or mode.rank == "self"
    if zx == nil then zx, zy = z:getX(), z:getY() end
    if zz == nil then zz = z:getZ() end
    if dSelf == nil then
        local bx, by = body:getX(), body:getY()
        dSelf = math.sqrt((zx - bx) ^ 2 + (zy - by) ^ 2)
    end
    if dRed == nil and red ~= nil then
        local rx, ry = red:getX(), red:getY()
        dRed = math.sqrt((zx - rx) ^ 2 + (zy - ry) ^ 2)
    end
    local d = bySelf and dSelf or dRed or dSelf
    local cls = BridgeFight.classifyTarget(z)
    local down = cls.kind == "downed"
    if down and d > PRONE_BONUS_RANGE then down = false end
    local score = d + (down and PRONE_BONUS or 0)
    if d <= 6.0 then
        local clear = true
        if BridgeMove ~= nil and type(BridgeMove.lineClear) == "function" then
            local okClear, gotClear = pcall(BridgeMove.lineClear, body, zx, zy, zz)
            clear = okClear and gotClear == true
        end
        if not clear then score = score + FENCE_HOP_PENALTY end
    end
    if cls.kind == "crawler" then
        if dSelf <= 1.5 then
            score = dSelf - 1.0
        else
            score = score + BridgeFight.speedScore(z)
        end
    else
        score = score + BridgeFight.speedScore(z)
    end
    return score
end




local function barrierSide(z, body)
    local clear = false
    if BridgeMove ~= nil and type(BridgeMove.lineClear) == "function" then
        local ok, got = pcall(BridgeMove.lineClear, body, z:getX(), z:getY(), z:getZ())
        if ok then clear = got == true end
    end
    return not clear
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

local function reanimatedImpl(z, red)
    if not BridgeData.isZombie(z) then return false end
    if type(z.isReanimatedPlayer) ~= "function" or type(z.getReanimatedPlayer) ~= "function" then return false end
    return z:isReanimatedPlayer() and z:getReanimatedPlayer() == red
end

function BridgeFight.ownerRisen(z, red)
    if z == nil or red == nil then return false end
    local ok, risen = pcall(reanimatedImpl, z, red)
    return ok and risen == true
end

BridgeFight.isBody = isBody
BridgeFight.zsAlive = zsAlive
BridgeFight.zsHealth = zsHealth
BridgeFight.zsRisen = zsRisen
BridgeFight.zsHarmless = zsHarmless
BridgeFight.remoteZombie = remoteZombie
BridgeFight.BARRIER_STATE = BARRIER_STATE
BridgeFight.barrierSide = barrierSide
BridgeFight.nightRange = nightRange
BridgeFight.nightRelease = nightRelease
BridgeFight.weapon = weapon
BridgeFight.weaponKind = weaponKind
BridgeFight.hitTarget = hitTarget
BridgeFight.critRoll = critRoll
BridgeFight.aimBumpFor = aimBump
BridgeFight.plantAimBump = plantAimBump
BridgeFight.clearAimBump = clearAimBump
BridgeFight.actionBusy = actionBusy
BridgeFight.plantWalkAim = plantWalkAim
BridgeFight.backAttackNode = backAttackNode


function BridgeFight.nearestInfo(body)
    local red = BridgeData.owner()
    if red == nil then return "no player" end
    local best, bestD, text = nil, math.huge, "none"
    pcall(function()
        local S = BridgeFight.combatSnapshot(body, red)
        if S ~= nil and S.enemies ~= nil then
            for i = 1, #S.enemies do
                local e = S.enemies[i]
                local z = e.z
                if z ~= nil and z ~= body and e.kind ~= "dead" and e.kind ~= "invalid"
                    and not isBody(z) and not BridgeData.harmless(z) then
                    local d = math.min(e.dRed or math.huge, e.dSelf or math.huge)
                    if d < bestD then best, bestD = z, d end
                end
            end
        end
        if best ~= nil then
            local banned = false
            if BridgeMelee ~= nil and type(BridgeMelee.blacklistCheck) == "function" then
                pcall(function() banned = BridgeMelee.blacklistCheck(best, body, red, nil) == true end)
            end
            local see = false
            pcall(function() see = body:CanSee(best) end)
            text = string.format("dred=%.1f dself=%.1f st=%s hp=%.2f banned=%s see=%s", dist(best, red),
                dist(best, body), tostring(best:getActionStateName()), best:getHealth(),
                tostring(banned), tostring(see))
        end
    end)
    return text
end



function BridgeFight.resetFatigue()
    BridgeFight.addFatigue(-(tonumber(BridgeFight.fatigue) or 0), { say = "none" })
    BridgeFight.fatigueSpeech.tired = false
    BridgeFight.fatigueSpeech.level = 0
    BridgeFight.fatigueSpeech.recovered = nil
end


local FATIGUE_FULL_HOURS = 3


local function staminaHours()
    local h = nil
    pcall(function() h = getGameTime():getWorldAgeHours() end)
    return h
end


function BridgeFight.persistStamina(rec)
    rec = rec or (Bridge ~= nil and Bridge.store) or nil
    if rec == nil then return end
    local cur = math.max(0, math.min(1, tonumber(BridgeFight.fatigue) or 0))
    rec.fatigue = cur
    rec.fatigueAt = staminaHours()
    if Bridge ~= nil and Bridge.mp and BridgeData ~= nil and BridgeData.owner ~= nil then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { fatigue = cur, fatigueAt = rec.fatigueAt }) end)
    end
end


function BridgeFight.applyStamina(rec)
    rec = rec or (Bridge ~= nil and Bridge.store) or nil
    local saved = 0
    if rec ~= nil then saved = tonumber(rec.fatigue) or 0 end
    if saved <= 0 then
        BridgeFight.resetFatigue()
        return
    end
    local now = staminaHours()
    local at = rec ~= nil and tonumber(rec.fatigueAt) or nil
    local elapsed = 0
    if now ~= nil and at ~= nil and now > at then elapsed = now - at end
    local left = saved - elapsed / FATIGUE_FULL_HOURS
    if left < 0 then left = 0 end
    BridgeFight.addFatigue(left - (tonumber(BridgeFight.fatigue) or 0), { say = "none" })
    BridgeFight.fatigueSpeech.tired = false
    BridgeFight.fatigueSpeech.level = 0
    BridgeFight.fatigueSpeech.recovered = nil
    if Bridge ~= nil and Bridge.mp and BridgeData ~= nil and BridgeData.owner ~= nil then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { fatigue = left }) end)
    end
end

BridgeFight.FOOTWORK_ON = true
FOOT.CROWD = 3.5
FOOT.STAND_SCAN = 7.0
FOOT.PRESS = 1.2
FOOT.AROUND = 2.2
FOOT.NEAR = 1.1
FOOT.REACH = 0.3
FOOT.GAP = 0.75
FOOT.STEP = 1.2
FOOT.OUT = 2.0
FOOT.GAIN = 0.15
FOOT.COOLDOWN = 15
FOOT.STEP_MAX = 72
FOOT.STALL = 30
FOOT.ARRIVE = 0.35
local FOOT_SCALES = { 1.0, 0.6, 0.35 }
local DEFAULT_ESCAPE_RADII = { 2.0, 3.0 }

BridgeFight.stepUntil = 0
BridgeFight.stepGoalX = nil
BridgeFight.stepGoalY = nil
BridgeFight.stepGoalZ = nil
BridgeFight.stepTarget = nil
BridgeFight.stepWhy = nil
BridgeFight.stepBump = nil
BridgeFight.stepStart = nil
BridgeFight.stepThreatX = nil
BridgeFight.stepThreatY = nil
BridgeFight.stepLastCrowdDist = nil
BridgeFight.stepStallAt = nil
BridgeFight.stepReadyAt = 0
BridgeFight.stepScan = nil
BridgeFight.stepScanBody = nil
BridgeFight.stepScanAt = nil

function BridgeFight.clearStepRecord()
    BridgeFight.stepUntil = 0
    BridgeFight.stepGoalX, BridgeFight.stepGoalY, BridgeFight.stepGoalZ = nil, nil, nil
    BridgeFight.stepTarget, BridgeFight.stepWhy = nil, nil
    BridgeFight.stepBump = nil
    BridgeFight.stepStart = nil
    BridgeFight.stepThreatX, BridgeFight.stepThreatY = nil, nil
    BridgeFight.stepLastCrowdDist = nil
    BridgeFight.stepScan, BridgeFight.stepScanBody, BridgeFight.stepScanAt = nil, nil, nil
    BridgeFight.stepOwner = nil
end

BridgeFight.flee = false
BridgeFight.pressN = 0
BridgeFight.sectorN = 0
BridgeFight.opposite = 0
BridgeFight.sectorNGun = 0
BridgeFight.oppositeGun = 0
BridgeFight.sectorNCrowd = 0
BridgeFight.oppositeCrowd = 0
BridgeFight.gunShoveSwing = false

function FOOT.footPressImpl(z)
    if type(z.getTarget) ~= "function" then return nil end
    return z:getTarget()
end

local function readPosRaw(z)
    return z:getX(), z:getY(), z:getZ()
end

local function posOf(z)
    if z == nil then return nil end
    if BridgeZScan ~= nil and type(BridgeZScan.pos) == "function" then
        local x, y, zz = BridgeZScan.pos(z)
        if x ~= nil then return x, y, zz end
    end
    local ok, x, y, zz = pcall(readPosRaw, z)
    if ok then return x, y, zz end
    return nil, nil, nil
end
BridgeFight.posOf = posOf

local snapshotMemo = nil
local snapshotOpts = { tag = "fight.snapshot", filter = nil, z = nil, zTol = 0.8, out = {} }

local function enemyThreatLess(a, b)
    if a.threatScore == b.threatScore then return a.dSelf < b.dSelf end
    return a.threatScore < b.threatScore
end

local function combatSnapshot(body, red)
    if body == nil then return nil end
    local FLEE = BridgeMelee.FLEE
    local tick = Bridge.tick or 0
    local target = BridgeFight.target
    local mode = BridgeFight.mode()
    local aggLimit = FOOT.CROWD
    if BridgeGunfight ~= nil and BridgeGunfight.isAssigned ~= nil then
        local ok, assigned = pcall(BridgeGunfight.isAssigned, body)
        if ok and assigned == true then
            aggLimit = FOOT.STAND_SCAN
            local want = tonumber(BridgeFight.gunScanRadius) or 0
            if want > aggLimit then aggLimit = want end
        end
    end
    local radius = aggLimit
    local engage = BridgeMelee.engageRadius(body, red, mode)
    if engage + 0.2 > radius then radius = engage + 0.2 end
    local wr = BridgeFight.weaponReach(body)
    if wr.range + 0.5 > radius then radius = wr.range + 0.5 end
    if CROWD.RADIUS + 0.05 > radius then radius = CROWD.RADIUS + 0.05 end
    if radius > 80 then radius = 80 end
    local memo = snapshotMemo
    if memo ~= nil and memo.tick == tick and memo.body == body and memo.red == red
            and memo.target == target and memo.radius == radius and memo.aggLimit == aggLimit
            and memo.mode == mode then
        return memo.S
    end
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local rx, ry = bx, by
    if red ~= nil then rx, ry = red:getX(), red:getY() end
    local out = { n = 0, pressN = 0, nearN = 0, otherNear = 0, g2 = 0, g25 = 0, pushX = 0, pushY = 0,
                  cx = nil, cy = nil, centerDist = nil, threat = nil, threatD = math.huge,
                  standThreat = nil, standD = math.huge, pressThreat = nil, pressD = math.huge,
                  crowded = false, enemies = {},
                  sectorMask = 0, sectorN = 0, opposite = 0,
                  sectorMaskGun = 0, sectorNGun = 0, oppositeGun = 0,
                  sectorMaskCrowd = 0, sectorNCrowd = 0, oppositeCrowd = 0,
                  tick = tick, body = body, target = target, scanLimit = radius, aggLimit = aggLimit }
    local sumX, sumY, cn = 0, 0, 0

    local function addEnemy(z, zx, zy, zz, isNpc)
        if z == nil or z == body then return end
        if zx == nil or zz == nil then zx, zy, zz = posOf(z) end
        if zx == nil or zz == nil then return end
        if math.abs(zz - bz) >= 0.8 then return end
        local dx, dy = zx - bx, zy - by
        local dSelf = math.sqrt(dx * dx + dy * dy)
        if dSelf > radius then return end
        if isBody(z) or zsHarmless(z) or zsRisen(z, red) then return end
        local cls
        if isNpc then
            cls = CLASS_KINDS.standing
        else
            if remoteZombie(z) then return end
            cls = BridgeFight.classifyTarget(z)
            if cls.kind == "dead" or cls.kind == "invalid" then return end
        end
        local rdx, rdy = 0, 0
        if red ~= nil then rdx, rdy = zx - rx, zy - ry end
        local dRed = math.sqrt(rdx * rdx + rdy * rdy)
        local crawling = cls.kind == "crawler"
        local downed = cls.kind == "downed"
        local pressing = dSelf <= FOOT.PRESS
        if not pressing then
            local called, pressed = pcall(FOOT.footPressImpl, z)
            pressing = called and pressed == body
        end
        local ang = math.atan2(zy - by, zx - bx) + math.pi
        local idx = math.floor(ang / (2 * math.pi) * 8) % 8
        local score = BridgeFight.threat(z, body, red, mode, dSelf, dRed, zx, zy, zz)
        out.enemies[#out.enemies + 1] = {
            z = z, x = zx, y = zy, sz = zz, dSelf = dSelf, dRed = dRed, kind = cls.kind,
            pressing = pressing, crawling = crawling, downed = downed, angle = ang,
            threatScore = score, floorAnim = cls.floorAnim, shoveable = cls.shoveable,
            targetable = cls.targetable, danger = cls.danger, crowd = cls.crowd,
            npc = isNpc == true,
        }
        if dSelf > aggLimit then return end
        if cls.danger and not downed and dSelf < out.standD then
            out.standD, out.standThreat = dSelf, z
        end
        if cls.crowd and dSelf <= FLEE.GUN_CROWD_R then
            local bitCrowd = 2 ^ idx
            if math.floor(out.sectorMaskCrowd / bitCrowd) % 2 < 1 then
                out.sectorMaskCrowd = out.sectorMaskCrowd + bitCrowd
                out.sectorNCrowd = out.sectorNCrowd + 1
            end
            if dSelf <= FLEE.GUN_SECTOR_R then
                local bitGun = 2 ^ idx
                if math.floor(out.sectorMaskGun / bitGun) % 2 < 1 then
                    out.sectorMaskGun = out.sectorMaskGun + bitGun
                    out.sectorNGun = out.sectorNGun + 1
                end
            end
        end
        out.n = out.n + 1
        if pressing and not downed then out.pressN = out.pressN + 1 end
        if pressing and not downed and dSelf < out.pressD then out.pressD, out.pressThreat = dSelf, z end
        if dSelf <= FOOT.NEAR and not downed then
            out.nearN = out.nearN + 1
            if z ~= target then out.otherNear = out.otherNear + 1 end
        end
        if not downed then
            if dSelf <= 2.0 then out.g2 = out.g2 + 1 end
            if dSelf <= 2.5 then out.g25 = out.g25 + 1 end
        end
        if cls.crowd and dSelf <= FLEE.SECTOR_R then
            local bit = 2 ^ idx
            if math.floor(out.sectorMask / bit) % 2 < 1 then
                out.sectorMask = out.sectorMask + bit
                out.sectorN = out.sectorN + 1
            end
        end
        if not downed then
            local px, py = bx - zx, by - zy
            local len = math.sqrt(px * px + py * py)
            if len > 0.001 then
                local w = 1 / math.max(dSelf, 0.5)
                out.pushX = out.pushX + (px / math.max(dSelf, 0.1)) * w
                out.pushY = out.pushY + (py / math.max(dSelf, 0.1)) * w
            end
            if dSelf <= FOOT.AROUND then
                cn = cn + 1
                sumX, sumY = sumX + zx, sumY + zy
            end
        end
        if dSelf < out.threatD then
            out.threatD, out.threat = dSelf, z
        end
    end

    local list = nil
    local guardOnly = BridgeFight.guardOnly or red == nil
    local filter = nil
    if BridgeZScan ~= nil and BridgeZScan.PROFILES ~= nil then filter = BridgeZScan.PROFILES.canonical end
    snapshotOpts.filter = filter
    snapshotOpts.z = bz
    local opts = snapshotOpts
    if BridgeZS ~= nil then
        local ok, l = false, nil
        if guardOnly or (rx == bx and ry == by) then
            ok, l = pcall(BridgeZS.near, bx, by, radius, opts)
        else
            ok, l = pcall(BridgeZS.nearUnion, bx, by, rx, ry, radius, opts)
        end
        if ok then list = l end
    end
    if list == nil then list = getCell():getZombieList() end
    if list ~= nil then
        local listSize = list:size()
        for i = 0, listSize - 1 do
            local z = list:get(i)
            if z ~= nil and z ~= body then
                local zx, zy, zz = posOf(z)
                addEnemy(z, zx, zy, zz, false)
            end
        end
    end

    local npcOn = false
    if BridgeKnoxNpc ~= nil and type(BridgeKnoxNpc.near) == "function" then
        npcOn = true
        if type(BridgeKnoxNpc.allowMelee) == "function" then
            local okm, allow = pcall(BridgeKnoxNpc.allowMelee)
            npcOn = okm and allow == true
        end
    end
    if npcOn then
        pcall(function()
            local npcs = BridgeKnoxNpc.near(bx, by, radius, red)
            for i = 1, #npcs do
                local n = npcs[i]
                local ok = false
                local nx, ny, nz = nil, nil, nil
                pcall(function()
                    ok = n ~= nil and n ~= body and BridgeKnoxNpc.isNpc(n)
                        and n:isAlive() == true and n:isDead() ~= true
                        and math.abs(n:getZ() - bz) < 0.8
                        and BridgeKnoxNpc.hostile(n, red) == true
                    nx, ny, nz = n:getX(), n:getY(), n:getZ()
                end)
                if ok then addEnemy(n, nx, ny, nz, true) end
            end
        end)
    end

    table.sort(out.enemies, enemyThreatLess)

    if cn > 0 then
        out.cx, out.cy = sumX / cn, sumY / cn
        out.centerDist = math.sqrt((out.cx - bx) ^ 2 + (out.cy - by) ^ 2)
    elseif target ~= nil then
        out.cx, out.cy = target:getX(), target:getY()
        out.centerDist = dist(target, body)
    end
    for i = 0, 3 do
        local bi, bj = 2 ^ i, 2 ^ (i + 4)
        if math.floor(out.sectorMask / bi) % 2 >= 1
                and math.floor(out.sectorMask / bj) % 2 >= 1 then
            out.opposite = out.opposite + 1
        end
        if math.floor(out.sectorMaskGun / bi) % 2 >= 1
                and math.floor(out.sectorMaskGun / bj) % 2 >= 1 then
            out.oppositeGun = out.oppositeGun + 1
        end
        if math.floor(out.sectorMaskCrowd / bi) % 2 >= 1
                and math.floor(out.sectorMaskCrowd / bj) % 2 >= 1 then
            out.oppositeCrowd = out.oppositeCrowd + 1
        end
    end
    out.crowded = out.otherNear >= 1 or (out.nearN >= 1 and out.pressN >= 2)
    snapshotMemo = { tick = tick, body = body, red = red, target = target, radius = radius,
        aggLimit = aggLimit, mode = mode, S = out }
    return out
end
BridgeFight.combatSnapshot = combatSnapshot
BridgeFight.scan = combatSnapshot

local function footBodyClearImpl(body, x, y, z, skip, lim)
    local cell = getCell()
    local gx, gy, gz = math.floor(x), math.floor(y), math.floor(z)
    local dest = cell:getGridSquare(gx, gy, gz)
    if dest == nil or not dest:isFree(false) then return false end
    if dest:isVehicleIntersecting() then return false end
    if dest.HasStairs ~= nil and dest:HasStairs() then return false end
    for dx = -1, 1 do
        for dy = -1, 1 do
            local sq = cell:getGridSquare(gx + dx, gy + dy, gz)
            if sq ~= nil then
                local movers = sq:getMovingObjects()
                if movers ~= nil then
                    local n = movers:size()
                    for i = 0, n - 1 do
                        local m = movers:get(i)
                        if m ~= nil and m ~= body and m ~= skip then
                            local mx, my = m:getX(), m:getY()
                            local ddx, ddy = mx - x, my - y
                            if ddx * ddx + ddy * ddy < lim * lim then return false end
                        end
                    end
                end
            end
        end
    end
    return true
end

function FOOT.footBodyClear(body, x, y, z, skip, gap)
    local ok = false
    local lim = gap or FOOT.GAP
    local called, result = pcall(footBodyClearImpl, body, x, y, z, skip, lim)
    if called then ok = result == true end
    return ok
end

function FOOT.footClear(body, x, y, z, skip, gap)
    if not BridgeMove.lineClear(body, x, y, z) then return false end
    return FOOT.footBodyClear(body, x, y, z, skip, gap)
end

BridgeFight.clearAt = FOOT.footClear

function FOOT.footPoint(body, dx, dy, len)
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local size = math.sqrt(dx * dx + dy * dy)
    if size < 0.001 then return nil end
    local x, y = bx + (dx / size) * len, by + (dy / size) * len
    if not FOOT.footClear(body, x, y, bz) then return nil end
    return x, y
end

function FOOT.footLeash(mode)
    local leash = tonumber(mode and mode.leash) or 999
    if BridgeFight.guardOnly and leash > 3.0 then leash = 3.0 end
    return leash
end

function FOOT.footCandidate(body, red, mode, dx, dy, want, how, leashMult)
    local size = math.sqrt(dx * dx + dy * dy)
    if size < 0.001 then return nil end
    dx, dy = dx / size, dy / size
    local rx, ry = red:getX(), red:getY()
    local leash = FOOT.footLeash(mode)
    if leashMult ~= nil then leash = leash * leashMult end
    local scales = FOOT_SCALES
    for i = 1, #scales do
        local len = want * scales[i]
        local x, y = FOOT.footPoint(body, dx, dy, len)
        if x ~= nil then
            local ddx, ddy = x - rx, y - ry
            if ddx * ddx + ddy * ddy <= leash * leash then
                return x, y, how
            end
        end
    end
    return nil
end

function FOOT.footBump(body)
    local v, rifle = "", ""
    pcall(function()
        v = tostring(body:getVariableString("NotAloneWeapon") or "")
        rifle = tostring(body:getVariableString("NotAloneRifle") or "")
    end)
    if v == "handgun" then return "NA_BackstepHandgun" end
    if v == "2h" then
        if rifle == "1" then return "NA_BackstepRifle" end
        return "NA_Backstep2H"
    end
    return "NA_Backstep1H"
end

BridgeFight.footClear = FOOT.footClear
BridgeFight.footPoint = FOOT.footPoint
BridgeFight.footLeash = FOOT.footLeash
BridgeFight.footCandidate = FOOT.footCandidate
BridgeFight.footBump = FOOT.footBump

function FOOT.footEnd(body)
    if body == nil and Bridge ~= nil then body = Bridge.body end
    local owner = BridgeFight.stepOwner
    local bump = BridgeFight.stepBump
    BridgeFight.clearCombatPose(body, "gun_step", bump)
    BridgeMove.walkType = "Walk"
    if owner ~= "melee" then
        BridgeFight.clearStepRecord()
        if BridgeFight.state == "step" then setFightState("idle") end
        BridgeFight.stepReadyAt = Bridge.time + FOOT.COOLDOWN
    end
end
BridgeFight.footEnd = FOOT.footEnd

function FOOT.footFinish(body, red, why)
    local before = BridgeFight.stepLastCrowdDist
    if before ~= nil then
        local S = combatSnapshot(body, red)
        local after = S.centerDist
        if after ~= nil and after >= before + FOOT.GAIN then
            BridgeFight.stepStallAt = nil
        elseif BridgeFight.stepStallAt == nil then
            BridgeFight.stepStallAt = BridgeFight.stepStart or Bridge.time
        end
        vlog(string.format("footwork %s: crowd %.2f -> %s (%+.2f)",
            tostring(why), before, after ~= nil and string.format("%.2f", after) or "?", after ~= nil and (after - before) or 0))
    end
    FOOT.footEnd(body)
end

local function gateToGap(body, red, t, mode, x, y, maxGap)
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local dx, dy = x - bx, y - by
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.001 then return nil end
    local s = 1
    if t ~= nil then
        local ux, uy = dx / len, dy / len
        local wx, wy = bx - t:getX(), by - t:getY()
        local c = wx * wx + wy * wy - maxGap * maxGap
        if c > 0 then return nil end
        local b = 2 * (wx * ux + wy * uy)
        local disc = b * b - 4 * c
        if disc < 0 then return nil end
        local maxS = (-b + math.sqrt(disc)) / 2
        if maxS < 0 then return nil end
        if maxS < len then s = maxS / len end
    end
    if s < 0.2 then return nil end
    local gx, gy = bx + dx * s, by + dy * s
    if not BridgeFight.footClear(body, gx, gy, bz) then return nil end
    local rx, ry = red:getX(), red:getY()
    local leash = BridgeFight.footLeash(mode)
    local lx, ly = gx - rx, gy - ry
    if lx * lx + ly * ly > leash * leash then return nil end
    return gx, gy
end

function FOOT.resolveStepGoal(body, red, t, mode, S, opts)
    opts = opts or {}
    local bx, by = body:getX(), body:getY()
    local step = tonumber(opts.step) or FOOT.STEP
    local leashMult = opts.leashMult
    local pressN = S ~= nil and (S.pressN or 0) or 0
    local pushX = S ~= nil and S.pushX or 0
    local pushY = S ~= nil and S.pushY or 0
    local function tryEscape()
        if BridgeFight.escapePoint == nil then return nil end
        local leash = BridgeFight.footLeash(mode)
        if leashMult ~= nil then leash = leash * leashMult end
        local ex, ey = nil, nil
        pcall(function()
            ex, ey = BridgeFight.escapePoint(body, red, S, mode, opts.escapeRadii, leash)
        end)
        return ex, ey
    end
    local function tryGate(x, y, how)
        if x == nil then return nil end
        if opts.gateThreat ~= nil then
            local gx, gy = gateToGap(body, red, opts.gateThreat, mode, x, y, opts.maxGap)
            if gx == nil then return nil end
            return gx, gy, how
        end
        return x, y, how
    end
    local dirX, dirY = 0, 0
    if opts.directThreat ~= nil then
        dirX, dirY = bx - opts.directThreat:getX(), by - opts.directThreat:getY()
        local dl = math.sqrt(dirX * dirX + dirY * dirY)
        if dl < 0.001 then
            if S ~= nil and S.cx ~= nil then
                dirX, dirY = bx - S.cx, by - S.cy
                dl = math.sqrt(dirX * dirX + dirY * dirY)
            end
            if dl < 0.001 and opts.fallbackT ~= nil then
                dirX, dirY = bx - opts.fallbackT:getX(), by - opts.fallbackT:getY()
            end
        end
    elseif opts.escapeAsGoal then
        local ex, ey = tryEscape()
        if ex ~= nil then
            local gx, gy, how = tryGate(ex, ey, "escape")
            if gx ~= nil then return gx, gy, how end
        end
        local ref = opts.fallbackT
        if ref ~= nil then dirX, dirY = bx - ref:getX(), by - ref:getY() end
        if pressN >= 2 then dirX, dirY = pushX, pushY end
        local size = math.sqrt(dirX * dirX + dirY * dirY)
        if size < 0.001 and S ~= nil and S.cx ~= nil then
            dirX, dirY = bx - S.cx, by - S.cy
            size = math.sqrt(dirX * dirX + dirY * dirY)
        end
        if size < 0.001 and ref ~= nil then
            dirX, dirY = bx - ref:getX(), by - ref:getY()
        end
    else
        if pressN >= 2 then
            dirX, dirY = pushX, pushY
        else
            local ex, ey = tryEscape()
            if ex ~= nil then dirX, dirY = ex - bx, ey - by else dirX, dirY = 0, 0 end
        end
        local size = math.sqrt(dirX * dirX + dirY * dirY)
        if size < 0.001 and S ~= nil and S.cx ~= nil then
            dirX, dirY = bx - S.cx, by - S.cy
            size = math.sqrt(dirX * dirX + dirY * dirY)
        end
        if size < 0.001 and opts.fallbackT ~= nil then
            dirX, dirY = bx - opts.fallbackT:getX(), by - opts.fallbackT:getY()
        end
    end
    local size = math.sqrt(dirX * dirX + dirY * dirY)
    local x, y, how = nil, nil, nil
    local cx, cy = BridgeFight.footCandidate(body, red, mode, dirX, dirY, step, "push", leashMult)
    if cx ~= nil then
        x, y, how = tryGate(cx, cy, "push")
    end
    if x == nil and size > 0.001 then
        local px, py = -dirY / size, dirX / size
        local refX, refY = nil, nil
        if S ~= nil and S.cx ~= nil then refX, refY = S.cx, S.cy
        elseif opts.sideRef ~= nil then refX, refY = opts.sideRef:getX(), opts.sideRef:getY() end
        if refX ~= nil then
            local d1 = (bx + px - refX) ^ 2 + (by + py - refY) ^ 2
            local d2 = (bx - px - refX) ^ 2 + (by - py - refY) ^ 2
            if d2 > d1 then px, py = -px, -py end
        end
        local sx, sy = BridgeFight.footCandidate(body, red, mode, px, py, step, "side", leashMult)
        if sx ~= nil then
            x, y, how = tryGate(sx, sy, "side")
        end
    end
    if x == nil then
        local bestX, bestY, bestDot = nil, nil, nil
        local outR = opts.outRadius or FOOT.OUT
        for i = 0, 7 do
            local a = i * math.pi / 4
            local ox, oy = math.cos(a), math.sin(a)
            local px, py = BridgeFight.footPoint(body, ox, oy, outR)
            if px ~= nil then
                local fits = true
                if opts.outFit ~= nil then fits = opts.outFit(px, py) end
                local dot = 0
                if size > 0.001 then dot = (ox * dirX + oy * dirY) / size end
                if fits and (bestDot == nil or dot > bestDot) then
                    bestX, bestY, bestDot = px, py, dot
                end
            end
        end
        if bestX ~= nil then
            local rx, ry = red:getX(), red:getY()
            local leash = BridgeFight.footLeash(mode)
            if leashMult ~= nil then leash = leash * leashMult end
            local ddx, ddy = bestX - rx, bestY - ry
            if ddx * ddx + ddy * ddy <= leash * leash then
                x, y, how = bestX, bestY, "out"
            end
        end
    end
    if x == nil then return nil end
    return x, y, how
end
BridgeFight.resolveStepGoal = FOOT.resolveStepGoal

function FOOT.footStart(body, red, t, mode, range, opts, scan)
    local gun = opts ~= nil and opts.gun == true
    if not gun then return false end
    if BridgeFight.state == "swing" then return false end
    if Bridge.time < (BridgeFight.stepReadyAt or 0) then return false end
    local S = scan or combatSnapshot(body, red)
    BridgeFight.stepScan, BridgeFight.stepScanBody, BridgeFight.stepScanAt = S, body, Bridge.time
    local d = (t ~= nil) and dist(body, t) or math.huge
    local crowded = S.crowded == true
    local danger = false
    local tooClose = t ~= nil and d < (opts.floor or 0)
    if BridgeGunfight ~= nil and type(BridgeGunfight.crowdDanger) == "function" then
        pcall(function() danger = BridgeGunfight.crowdDanger(S) == true end)
    end
    if t == nil then return false end
    local vt = false
    if opts.validTarget ~= nil then pcall(function() vt = opts.validTarget(t) == true end) end
    if not vt then return false end
    local alive = false
    pcall(function() alive = t:isAlive() and t:getHealth() > 0 end)
    if not alive then return false end
    if (S.standD or 999) > (BridgeFight.gunScanRadius or 7.0) then return false end
    if not (tooClose or crowded or danger) then return false end

    local step = FOOT.STEP
    local stepMin = tonumber(opts.stepMin) or 1.2
    local stepMax = tonumber(opts.stepMax) or 3.5
    local scale = tonumber(opts.stepScale) or 0.8
    local deficit = (opts.floor or 0) - d
    step = math.max(stepMin, math.min(stepMax, stepMin + deficit * scale))
    local room = (opts.ceiling or 0) - d
    if room > 0 and room < step then step = room end
    if step < 0.3 then return false end

    local x, y, how = FOOT.resolveStepGoal(body, red, t, mode, S, {
        escapeAsGoal = false,
        escapeRadii = { tonumber(opts.preferred) or 1.2, tonumber(opts.floor) or 1.2 },
        step = step,
        fallbackT = t,
        sideRef = t,
        outRadius = FOOT.OUT,
        leashMult = opts.leashMult,
        outFit = function(px, py)
            if range ~= nil and t ~= nil then
                local gx, gy = px - t:getX(), py - t:getY()
                return gx * gx + gy * gy <= (range - 0.1) * (range - 0.1)
            end
            return true
        end,
    })
    if x == nil then
        vlog(string.format("footwork reject: press=%d near=%d other=%d push=%.2f,%.2f d=%.2f",
            S.pressN, S.nearN, S.otherNear, S.pushX, S.pushY, d))
        return false
    end

    local bx, by = body:getX(), body:getY()
    local len = math.sqrt((x - bx) ^ 2 + (y - by) ^ 2)
    local bump = FOOT.footBump(body)
    local threat = S.threat or t
    setFightState("step")
    BridgeFight.stepOwner = "gun"
    BridgeFight.setCombatPose(body, "gun_step", bump, true)
    BridgeFight.stepGoalX, BridgeFight.stepGoalY, BridgeFight.stepGoalZ = x, y, body:getZ()
    BridgeFight.stepTarget = t
    BridgeFight.stepWhy = how
    BridgeFight.stepStart = Bridge.time
    BridgeFight.stepUntil = Bridge.time + FOOT.STEP_MAX
    BridgeFight.stepLastCrowdDist = S.centerDist
    BridgeFight.stepThreatX = threat ~= nil and threat:getX() or nil
    BridgeFight.stepThreatY = threat ~= nil and threat:getY() or nil
    local stepInfo = string.format("step %s %.1f", tostring(how), len)
    if BridgeMelee ~= nil and type(BridgeMelee.publishFacade) == "function" then
        BridgeMelee.publishFacade({ info = stepInfo })
    else
        BridgeFight.info = stepInfo
    end
    vlog(string.format("footwork step %s len=%.2f step=%.2f reach=%.2f gap=%.2f press=%d near=%d other=%d push=%.2f,%.2f crowd=%.2f bump=%s",
        tostring(how), len, step, range or -1, d, S.pressN, S.nearN, S.otherNear, S.pushX, S.pushY, S.centerDist or -1, bump))
    return true
end

function FOOT.footTick(body, red, t, mode, range, opts, scan)
    local gun = opts ~= nil and opts.gun == true
    if not gun then return false end
    if BridgeFight.state == "step" and BridgeFight.stepOwner ~= "gun" then return false end
    if BridgeFight.state == "step" then
        local valid = false
        if t ~= nil and opts.validTarget ~= nil then
            pcall(function() valid = opts.validTarget(t) == true end)
        end
        if not valid then
            FOOT.footFinish(body, red, "target lost")
            return false
        end
        local leash = FOOT.footLeash(mode)
        if opts.leashMult ~= nil then leash = leash * opts.leashMult end
        if dist(body, red) > leash then
            FOOT.footFinish(body, red, "leash")
            return false
        end
        if opts.stopAt ~= nil and dist(body, t) >= opts.stopAt then
            FOOT.footFinish(body, red, "satisfied")
            return false
        end
        local goalX, goalY, goalZ = BridgeFight.stepGoalX, BridgeFight.stepGoalY, BridgeFight.stepGoalZ
        if goalX == nil then
            FOOT.footFinish(body, red, "no goal")
            return false
        end
        local dx, dy = goalX - body:getX(), goalY - body:getY()
        if dx * dx + dy * dy <= FOOT.ARRIVE * FOOT.ARRIVE then
            FOOT.footFinish(body, red, "arrived")
            return false
        end
        if Bridge.time >= (BridgeFight.stepUntil or 0) then
            FOOT.footFinish(body, red, "timeout")
            return false
        end
        local bump = BridgeFight.stepBump
        local ok = BridgeMove.goStraight(body, goalX, goalY, goalZ, false,
            function(b, x, y, zz) return FOOT.footClear(b, x, y, zz) end, true)
        if not ok then
            FOOT.footFinish(body, red, "blocked")
            return false
        end
        if bump ~= nil then BridgeFight.setCombatPose(body, "gun_step", bump, true) end
        local tx, ty = BridgeFight.stepThreatX, BridgeFight.stepThreatY
        if tx == nil and t ~= nil then tx, ty = t:getX(), t:getY() end
        if tx ~= nil then pcall(function() body:faceLocationF(tx, ty) end) end
        BridgeMove.walkType = "Walk"
        return true
    end
    return FOOT.footStart(body, red, t, mode, range, opts, scan)
end


function BridgeFight.footStepGun(body, red, t, mode, opts)
    if BridgeFight.state == "swing" then return false end
    local use = opts or {}
    use.gun = true
    return FOOT.footTick(body, red, t, mode, 0, use, use.scan) == true
end


function BridgeFight.endGunStep(body)
    if BridgeFight.stepOwner ~= "gun" then return false end
    FOOT.footEnd(body)
    return true
end

function FOOT.escapePoint(body, red, S, mode, radii, leash)
    local gx, gy = S.cx, S.cy
    if gx == nil then return nil end
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local pushX, pushY = S.pushX, S.pushY
    local plen = math.sqrt(pushX * pushX + pushY * pushY)
    if plen > 0.001 then
        pushX, pushY = pushX / plen, pushY / plen
    else
        pushX, pushY = bx - gx, by - gy
        plen = math.sqrt(pushX * pushX + pushY * pushY)
        if plen > 0.001 then
            pushX, pushY = pushX / plen, pushY / plen
        else
            pushX, pushY = 0, 0
        end
    end
    local nowDist = math.sqrt((bx - gx) ^ 2 + (by - gy) ^ 2)
    local lim = leash or FOOT.footLeash(mode)
    local rx, ry = red:getX(), red:getY()
    local best, bestScore = nil, nil
    local farBest, farScore = nil, nil
    for _, radius in ipairs(radii or DEFAULT_ESCAPE_RADII) do
        for i = 0, 7 do
            local a = i * math.pi / 4
            local dx, dy = math.cos(a), math.sin(a)
            local x, y = bx + dx * radius, by + dy * radius
            if FOOT.footClear(body, x, y, bz) then
                local lx, ly = x - rx, y - ry
                if lx * lx + ly * ly <= lim * lim then
                    local nd = math.sqrt((x - gx) ^ 2 + (y - gy) ^ 2)
                    local dot = (plen > 0.001) and (dx * pushX + dy * pushY) or 0
                    local score = 2 * dot + (nd - nowDist)
                    local cand = { x = x, y = y, score = score, dist = nd }
                    if bestScore == nil or score > bestScore then best, bestScore = cand, score end
                    if nd > nowDist + 0.01 and (farScore == nil or score > farScore) then
                        farBest, farScore = cand, score
                    end
                end
            end
        end
    end
    local pick = farBest or best
    if pick == nil then return nil end
    return pick.x, pick.y, pick.score
end
BridgeFight.escapePoint = FOOT.escapePoint

function FOOT.fleeTick(body, red, mode, S, gunMode)
    local FLEE = BridgeMelee.FLEE
    local M = BridgeMelee.s
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local gx, gy = M.fleeGoalX, M.fleeGoalY
    if gx == nil or Bridge.time >= (M.fleeNext or 0) then
        local forcePlayer = (M.fleeFails or 0) >= FLEE.MAX_FAILS
        local playerSafe = false
        if forcePlayer then
            playerSafe = true
        elseif dist(body, red) <= mode.leash * FLEE.LEASH_MULT then
            playerSafe = true
            if S.cx ~= nil then
                local rcx, rcy = red:getX() - S.cx, red:getY() - S.cy
                local bdx, bdy = bx - S.cx, by - S.cy
                local rd = math.sqrt(rcx * rcx + rcy * rcy)
                local bd = math.sqrt(bdx * bdx + bdy * bdy)
                playerSafe = rd > 2.0 and rd <= bd
            end
        end
        if playerSafe then
            gx, gy = red:getX(), red:getY()
        else
            gx, gy = FOOT.escapePoint(body, red, S, mode,
                { FLEE.BURST_MIN + 1.0, FLEE.BURST_MAX }, mode.leash * FLEE.LEASH_MULT)
        end
        if gx == nil then
            local bestD = nil
            for i = 0, 7 do
                local a = i * math.pi / 4
                local px, py = bx + math.cos(a) * FLEE.BURST_MIN, by + math.sin(a) * FLEE.BURST_MIN
                if FOOT.footClear(body, px, py, bz) then
                    local dd = 0
                    if S.cx ~= nil then
                        dd = math.sqrt((px - S.cx) * (px - S.cx) + (py - S.cy) * (py - S.cy))
                    end
                    if bestD == nil or dd > bestD then gx, gy, bestD = px, py, dd end
                end
            end
        end
        if gx == nil then gx, gy = red:getX(), red:getY() end

        local dx, dy = gx - bx, gy - by
        local len = math.sqrt(dx * dx + dy * dy)
        if len > FLEE.BURST_MAX then
            gx, gy = bx + dx / len * FLEE.BURST_MAX, by + dy / len * FLEE.BURST_MAX
            len = FLEE.BURST_MAX
        end
        if len < 0.001 then return true end
        M.fleeGoalX, M.fleeGoalY, M.fleeGoalZ = gx, gy, bz
        M.fleeNext = Bridge.time + FLEE.REPLAN
        setFightState("idle")
        pcall(function() BridgeMove.stopPath(body) end)
    end

    local goalZ = M.fleeGoalZ or bz
    local straight = FOOT.footClear(body, gx, gy, goalZ)
    pcall(function() body:faceLocationF(gx, gy) end)
    local ran = false
    if straight then
        BridgeMove.walkType = "Run"
        ran = BridgeMove.goStraight(body, gx, gy, goalZ, true,
            function(b, x, y, z) return FOOT.footClear(b, x, y, z) end, false) == true
    end
    if not ran then
        BridgeMove.walkType = "Walk"
        pcall(function() BridgeMove.goToward(body, gx, gy, goalZ, true) end)
    end
    if Bridge.verbose and (Bridge.time % 10) == 0 then
        vlog(string.format("flee step goal=%.2f,%.2f dist=%.2f player=%s run=%s fails=%d",
            gx, gy, dist(body, red), tostring(dist(body, red) <= mode.leash * FLEE.LEASH_MULT),
            tostring(ran), M.fleeFails or 0))
    end
    return true
end
BridgeFight.fleeTick = FOOT.fleeTick

function BridgeFight.handoffMelee(body, reason, info)
    if BridgeMelee ~= nil and type(BridgeMelee.resetCombat) == "function" then
        pcall(BridgeMelee.resetCombat, body, reason or "handoff", info)
        return
    end
    BridgeFight.target = nil
    BridgeFight.state = "idle"
    if info ~= nil then BridgeFight.info = info end
end

function BridgeFight.resetExecution(body)
    if body ~= nil and BridgeMove ~= nil and BridgeMove.releaseBump ~= nil then pcall(BridgeMove.releaseBump, body) end
    BridgeFight.resetCombatPose(body)
    BridgeFight.clearStepRecord()
    BridgeFight.stepStallAt = nil
    BridgeFight.stepReadyAt = 0
    BridgeFight.playerTarget = nil
    BridgeFight.playerFightUntil = 0
    BridgeFight.lastHitChar = nil
    BridgeFight.lastHitHealth = nil
    if BridgeMelee == nil or BridgeMelee.s == nil then
        BridgeFight.flee = false
        BridgeFight.gunShoveSwing = false
    end
end

function BridgeFight.reset(body)
    if BridgeMelee ~= nil and type(BridgeMelee.resetCombat) == "function" then
        pcall(BridgeMelee.resetCombat, body, "reset")
    end
    BridgeFight.resetExecution(body)
    if BridgeGunfight ~= nil and BridgeGunfight.reset ~= nil then pcall(BridgeGunfight.reset) end
end




local hitCapCache = {}
local function hitCap(item)
    local key = nil
    if item ~= nil and type(item.getFullType) == "function" then
        local okKey, gotKey = pcall(item.getFullType, item)
        if okKey then key = gotKey end
    end
    if key ~= nil and hitCapCache[key] ~= nil then return hitCapCache[key] end
    local cap = 1
    if item ~= nil and type(item.getMaxHitCount) == "function" then
        local okCap, gotCap = pcall(item.getMaxHitCount, item)
        if okCap then cap = gotCap end
    end
    if type(cap) ~= "number" or cap < 1 then cap = 1 end
    if cap > MULTIHIT_MAX then cap = MULTIHIT_MAX end
    if key ~= nil then hitCapCache[key] = cap end
    return cap
end
BridgeFight.hitCap = hitCap

function BridgeFight.arcTargets(body, S, opts)
    opts = opts or {}
    local out = {}
    if body == nil then return out end
    local red = opts.red
    if red == nil then red = BridgeData.owner() end
    if S == nil then S = BridgeFight.scan(body, red) end
    if S == nil or S.enemies == nil then return out end
    local range = tonumber(opts.range) or 1.0
    local minAngle = tonumber(opts.minAngle) or 0
    local cap = tonumber(opts.cap) or 0
    if cap <= 0 then return out end
    local primary = opts.primary
    local filter = opts.filter
    local fx, fy = 0, 0
    pcall(function() fx, fy = body:getForwardDirectionX(), body:getForwardDirectionY() end)
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    for i = 1, #S.enemies do
        local e = S.enemies[i]
        local z = e.z
        if z ~= nil and z ~= body and z ~= primary and z ~= red and not e.npc
                and not instanceof(z, "IsoPlayer") then
            local ok = true
            if filter ~= nil then ok = filter(e, z) == true end
            if ok then
                local d = e.dSelf
                if d ~= nil and d <= range then
                    local dx, dy = e.x - bx, e.y - by
                    local len = math.sqrt(dx * dx + dy * dy)
                    local dot = (len > 0.001) and ((fx * dx + fy * dy) / len) or 1
                    if dot >= minAngle then
                        local clear = false
                        pcall(function() clear = BridgeMove.lineClear(body, e.x, e.y, bz) end)
                        if clear then out[#out + 1] = { z = z, d = d, dot = dot } end
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.d < b.d end)
    while #out > cap do out[#out] = nil end
    return out
end

local function extraTargets(body, item, primary, want, reach, S)
    if want <= 0 then return {} end
    local ctx = reach or BridgeFight.weaponReach(body, item)
    local cands = BridgeFight.arcTargets(body, S, {
        primary = primary,
        range = ctx.range + ctx.hitTol,
        minAngle = ctx.minAngle,
        cap = want,
        filter = function(e, z) return e.targetable == true end,
    })
    local out = {}
    for i = 1, #cands do out[i] = cands[i].z end
    return out
end

function BridgeFight.multiHit(body, item, primary, reach, S)
    if MULTIHIT_ON ~= 1 then return 0 end
    if not (SandboxVars and SandboxVars.MultiHitZombies) then return 0 end
    local primaryCls = BridgeFight.classifyTarget(primary)
    local P = BridgeMelee ~= nil and BridgeMelee.s ~= nil and BridgeMelee.s.pub or {}
    if P.floorSwing or primaryCls.floorAnim then return 0 end
    local cap = hitCap(item)
    if cap <= 1 then return 0 end
    local primaryDmg = BridgeFight.lastHitDmg
    if type(primaryDmg) ~= "number" then return 0 end
    local ctx = reach or BridgeFight.weaponReach(body, item)
    local extras = extraTargets(body, item, primary, cap - 1, ctx, S)
    local hitCount = 0
    for i = 1, #extras do
        local k = i + 1
        local ekind = BridgeFight.classifyTarget(extras[i]).kind
        local ok, res = pcall(function() return hitTarget(body, item, extras[i], true, primaryDmg / k, ctx, ekind) end)
        if ok and res == "hit" then hitCount = hitCount + 1 end
    end
    if #extras > 0 then
        vlog(string.format("multi-hit: %d extra target(s) (cap %d)", #extras, cap))
    end
    return hitCount
end






local function isUnarmed(item)
    local unarmed = false
    pcall(function()
        unarmed = item ~= nil and (item:getFullType() == "Base.BareHands" or WeaponType.getWeaponType(item) == WeaponType.UNARMED)
    end)
    return unarmed
end
BridgeFight.isUnarmed = isUnarmed



local function shoveDamageSplit()
    local mn, mx = 0.2, 0.4
    local bare = bareHands()
    pcall(function() mn = bare:getMinDamage() end)
    pcall(function() mx = bare:getMaxDamage() end)
    local roll = mn + (mx - mn) * ZombRandFloat(0, 1)
    return (roll / 0.5) * SHOVE.FORCE_MULT * pushMultiplier(strengthLevel())
end


local function shoveMaxTargets(body, item)
    local maxHit = SHOVE.MAX
    if isUnarmed(item or weapon(body)) then maxHit = 1 end
    if SandboxVars ~= nil and SandboxVars.MultiHitZombies == false then maxHit = 1 end
    return maxHit
end
BridgeFight.shoveMaxTargets = shoveMaxTargets

local function shoveTargets(body, snapshot, reach)
    local ctx = reach or BridgeFight.weaponReach(body)
    local minDot = ctx.minAngle
    if type(minDot) ~= "number" then minDot = SHOVE.DOT end
    local maxHit = shoveMaxTargets(body, ctx.item)
    return BridgeFight.arcTargets(body, snapshot, {
        range = ctx.shoveReach,
        minAngle = minDot,
        cap = maxHit,
        filter = function(e, z) return e.kind == "standing" and e.shoveable == true end,
    })
end
BridgeFight.shoveTargets = shoveTargets


local function shoveCritChance(body, victim)
    local chance = 35 + 2 * strengthLevel()
    local tier = 0
    if BridgeFight.exhaustionLevel ~= nil then
        local ok, t = pcall(BridgeFight.exhaustionLevel)
        if ok and type(t) == "number" then tier = t end
    end
    chance = chance - tier * 5
    local behind = false
    pcall(function() behind = body:isBehind(victim) end)
    if behind then
        local unaware = false
        pcall(function() unaware = victim:getTarget() == nil end)
        chance = chance + (unaware and SHOVE.BEHIND_UNARMED_BONUS or SHOVE.BEHIND_BONUS)
    end
    return chance
end


local function shoveApply(body, victim, dot, d, crit)
    local fake = getCell():getFakeZombieForHit()
    local rangeDel = d / 1.1 * 2
    if rangeDel < 0.3 then rangeDel = 1.0 end
    pcall(function() victim:setPlayerAttackPosition(victim:testDotSide(body)) end)
    pcall(function() victim:setHitFromBehind(body:isBehind(victim)) end)
    pcall(function() victim:setHitFromAngle(dot) end)
    pcall(function() victim:setAttackedBy(fake) end)

    pcall(function() victim:Hit(bareHands(), fake, shoveDamageSplit(), true, rangeDel * 1.5, false) end)
    pcall(function()
        if victim:isBecomeCrawler() then victim:setBecomeCrawler(false) end
    end)
    if SHOVE.KNOCKDOWN == 1 and crit then
        pcall(function()
            victim:setKnockedDown(true)
            victim:setStaggerBack(true)
            victim:setHitReaction("")
            victim:setHitForce(1.0)
            victim:setPlayerAttackPosition(body:isBehind(victim) and "BEHIND" or nil)
        end)
    else
        pcall(function()
            victim:setHitReaction("")
            victim:setStaggerBack(true)
        end)
    end
    BridgeFight.confirmKill(victim)
end


function BridgeFight.shoveResolve(body, primary, snapshot, reach)
    local crit, chance = false, 0
    if SHOVE.KNOCKDOWN == 1 then
        chance = shoveCritChance(body, primary)
        crit = ZombRand(100) < chance
    end
    BridgeFight.lastShoveCrit = chance
    BridgeFight.shoveCrit = crit
    local ctx = reach or BridgeFight.weaponReach(body)
    local targets = shoveTargets(body, snapshot, ctx)
    local hitCount, lethal = 0, false
    for i = 1, #targets do
        local e = targets[i]
        local ok = pcall(function() shoveApply(body, e.z, e.dot, e.d, crit) end)
        if ok then hitCount = hitCount + 1 end
        local dead = false
        pcall(function() dead = e.z:isDead() == true or e.z:getHealth() <= 0 end)
        if dead then lethal = true end
    end
    if hitCount > 0 and not lethal then
        pcall(function() BridgeCallout.shove() end)
    end
    local P = BridgeMelee ~= nil and BridgeMelee.s ~= nil and BridgeMelee.s.pub or {}
    if hitCount > 0 and P.anim == BridgeFight.BUTTSTROKE_ANIM then
        pcall(function() body:playSound("Buttstroke_Hit") end)
    end
    local str = strengthLevel()
    local fitN = fitnessLevel()
    dbg(string.format("SHOVE targets=%d str=%d forceMult=%.2f crit=%.0f%% kd=%s fit=L%d(spd+%.0f%% drain x%.2f rec x%.2f)",
        #targets, str, pushMultiplier(str), chance, tostring(crit),
        fitN, fitnessSpeedAdd(fitN) * 100, fitnessDrainMult(fitN), fitnessRecoverMult(fitN)))
    tire(bareHands(), 0, 0, false, body)
    return { count = #targets, hits = hitCount, lethal = lethal, crit = crit, chance = chance }
end


function BridgeFight.gunShove(body, t)
    return BridgeMelee ~= nil and type(BridgeMelee.gunShove) == "function" and BridgeMelee.gunShove(body, t) or false
end


function BridgeFight.releaseForFollow(body, why)
    if BridgeFight.state == "swing" then return false end
    local wasHold = BridgeGunfight ~= nil and BridgeGunfight.followHold == true
    if BridgeMelee ~= nil and type(BridgeMelee.resetCombat) == "function" then
        pcall(BridgeMelee.resetCombat, body, "follow", nil)
        pcall(function() BridgeCallout.breakOff() end)
    elseif BridgeMelee ~= nil and type(BridgeMelee.reset) == "function" then
        pcall(BridgeMelee.reset, body, "follow")
        pcall(function() BridgeCallout.breakOff() end)
    else
        BridgeFight.target = nil
        BridgeFight.state = "idle"
        BridgeFight.gunShoveSwing = false
    end
    if body ~= nil then
        if BridgeFight.stepOwner == "gun" then pcall(FOOT.footEnd, body) end
        clearAimBump(body, "follow")
        if BridgeMove ~= nil and not wasHold
                and BridgeMove.pendingClimb == nil and BridgeMove.cross == nil then
            pcall(function() BridgeMove.stopPath(body) end)
        end
    end
    if BridgeGunfight ~= nil and type(BridgeGunfight.releaseForFollow) == "function" then
        local assigned = false
        if type(BridgeGunfight.isAssigned) == "function" then
            pcall(function() assigned = BridgeGunfight.isAssigned(body) == true end)
        end
        if assigned then pcall(function() BridgeGunfight.releaseForFollow(body, why) end) end
    end
    if not wasHold and Bridge.verbose and BridgeLog ~= nil and BridgeLog.on() then
        log("release for follow: " .. tostring(why))
    end
    return true
end


local ASSIST_GRACE = 4 * 60

function BridgeFight.assistWindow(body, red)
    local attacking = false
    pcall(function() attacking = red:isAttacking() == true end)

    local hit, hp = nil, nil
    pcall(function()
        local h = red:getLastHitCharacter()
        if h ~= nil and instanceof(h, "IsoZombie") and h:isAlive() and h:getHealth() > 0 then
            hit, hp = h, h:getHealth()
        end
    end)
    local freshHit = hit ~= nil and hit ~= BridgeFight.lastHitChar
    local hurt = hit ~= nil and hit == BridgeFight.lastHitChar
        and BridgeFight.lastHitHealth ~= nil and hp < BridgeFight.lastHitHealth
    if hit ~= nil then
        BridgeFight.lastHitChar = hit
        BridgeFight.lastHitHealth = hp
    end

    if not (attacking or freshHit or hurt) then return end
    BridgeFight.playerFightUntil = Bridge.time + ASSIST_GRACE
    if hit ~= nil then BridgeFight.playerTarget = hit end
end




local function tryVault(body, t)
    if BridgeMove == nil or BridgeMove.askClimb == nil then return end
    if BridgeMove.pendingClimb ~= nil then return end
    pcall(function()
        if Bridge.time < (BridgeMove.noCrossUntil or 0) then return end
        if math.abs(body:getZ() - t:getZ()) >= 0.5 then return end
        local cur = body:getCurrentSquare()
        if cur == nil then return end
        local dx, dy = t:getX() - body:getX(), t:getY() - body:getY()
        if math.abs(dx) < 0.05 and math.abs(dy) < 0.05 then return end
        local sx, sy = 0, 0
        if math.abs(dx) >= math.abs(dy) then sx = (dx >= 0) and 1 or -1
        else sy = (dy >= 0) and 1 or -1 end
        local ahead = getCell():getGridSquare(cur:getX() + sx, cur:getY() + sy, cur:getZ())
        if ahead == nil then return end
        local kind = nil
        pcall(function() kind = BridgeMove.edgeBetween(body, cur, ahead) end)
        if kind ~= "fence" then return end
        local safe = true
        pcall(function() safe = BridgeMove.vaultSafe(body, cur, ahead) == true end)
        if not safe then return end
        pcall(function() body:faceLocationF(t:getX(), t:getY()) end)
        if BridgeMove.noteCrossLoop ~= nil and BridgeMove.noteCrossLoop(body, cur, ahead, "fight") then return end
        pcall(function() BridgeMove.askClimb(body, "fence", nil) end)
    end)
end
BridgeFight.vaultToward = tryVault

local function playerInArc(body, red, item)
    if body == nil or red == nil or item == nil then return false end
    local ok = false
    pcall(function()
        if math.abs(red:getZ() - body:getZ()) > BridgeCallout.SWING_Z_TOL then return end
        local reach = BridgeFight.weaponReach(body, item)
        local range, minA = reach.range, reach.minAngle
        if type(range) ~= "number" then range = 2.0 end
        if type(minA) ~= "number" then minA = 0 end
        local fx, fy = body:getForwardDirectionX(), body:getForwardDirectionY()
        local fl = math.sqrt(fx * fx + fy * fy)
        if fl < 0.01 then return end
        fx, fy = fx / fl, fy / fl
        local dx, dy = red:getX() - body:getX(), red:getY() - body:getY()
        local d = math.sqrt(dx * dx + dy * dy)
        if d <= 0.01 then return end
        if d > range + BridgeCallout.SWING_RANGE_TOL then return end
        if (fx * dx + fy * dy) / d < minA then return end
        ok = true
    end)
    return ok
end


local HOLD_MELEE = 1.0
local HOLD_LEASH = 3.0

local function engagedHold(body, red, mode)
    local t = BridgeFight.target
    if t == nil then return false end
    local leash = tonumber(mode and mode.leash) or 0
    if leash <= 0 then return false end
    if dist(body, red) > leash + HOLD_LEASH then return false end
    local reach = 1.0
    pcall(function() reach = weapon(body):getMaxRange() end)
    return dist(body, t) <= reach + HOLD_MELEE
end

BridgeFight.playerInArc = playerInArc
BridgeFight.engagedHold = engagedHold

function BridgeFight.update(body)
    return BridgeMelee.update(body)
end

















function BridgeFight.selftest()
    local checks, fails = 0, {}
    local function check(name, ok)
        checks = checks + 1
        if not ok then fails[#fails + 1] = name end
    end
    local function near(a, b) return math.abs((tonumber(a) or 0) - (tonumber(b) or 0)) < 1e-9 end
    local savedIsZombie = BridgeData.isZombie
    BridgeData.isZombie = function() return true end
    local function stub(speed, crawl)
        return {
            getSpeedType = function() return speed end,
            isCrawling = function() return crawl == true end,
        }
    end

    local sprinter, fast, shambler = stub(1), stub(2), stub(3)
    local crawler = stub(1, true)
    local unknown = stub(-1)
    local broken = {
        getSpeedType = function() error("boom") end,
        isCrawling = function() error("boom") end,
    }

    check("sprinter score", near(BridgeFight.speedScore(sprinter), -2.2))
    check("sprinter name", BridgeFight.speedName(sprinter) == "sprinter")
    check("fast score", near(BridgeFight.speedScore(fast), -1.1))
    check("fast name", BridgeFight.speedName(fast) == "fast")
    check("shambler score", near(BridgeFight.speedScore(shambler), 0.0))
    check("shambler name", BridgeFight.speedName(shambler) == "shambler")
    check("crawler score", near(BridgeFight.speedScore(crawler), 1.1))
    check("crawler name", BridgeFight.speedName(crawler) == "crawler")
    check("unknown score", near(BridgeFight.speedScore(unknown), 0))
    check("unknown name", BridgeFight.speedName(unknown) == "?")
    check("broken stub score", near(BridgeFight.speedScore(broken), 0))
    check("broken stub name", BridgeFight.speedName(broken) == "?")
    check("nil score", near(BridgeFight.speedScore(nil), 0))
    check("nil name", BridgeFight.speedName(nil) == "?")

    local d = 5
    local sSprinter = d + BridgeFight.speedScore(sprinter)
    local sFast = d + BridgeFight.speedScore(fast)
    local sShambler = d + BridgeFight.speedScore(shambler)
    local sCrawler = d + BridgeFight.speedScore(crawler)
    check("equal distance order", sSprinter < sFast and sFast < sShambler and sShambler < sCrawler)
    check("hysteresis sprinter to fast", sSprinter + 1.0 < sFast)
    check("hysteresis fast to shambler", sFast + 1.0 < sShambler)
    check("hysteresis shambler to crawler", sShambler + 1.0 < sCrawler)
    check("soft crawler at 2 still beats shambler at 5",
        (2 + BridgeFight.speedScore(crawler)) < (5 + BridgeFight.speedScore(shambler)))

    local savedTick = Bridge.tick
    Bridge.tick = 100
    local function mk(t)
        local o = t or {}
        local obj = {}
        obj.isAlive = function() return o.alive ~= false end
        obj.isDead = function() return o.dead == true end
        obj.getHealth = function() return o.hp or 100 end
        obj.isOnKillDone = function() return o.kill == true end
        obj.isExistInTheWorld = function() return o.world ~= false end
        obj.isCrawling = function() return o.crawl == true end
        obj.isProne = function() return o.prone == true end
        obj.getActionStateName = function() return o.st or "idle" end
        return obj
    end
    local sStand = mk({})
    local sCrawl = mk({ crawl = true })
    local sDown = mk({ prone = true })
    local sDead = mk({ dead = true })
    local sKill = mk({ kill = true })
    local sGone = mk({ world = false })
    local c1 = BridgeFight.classifyTarget(sStand)
    check("class standing", c1.kind == "standing" and c1.shoveable == true and c1.danger == true and c1.crowd == true and c1.targetable == true)
    local cr = BridgeFight.classifyTarget(sCrawl)
    check("class crawler", cr.kind == "crawler" and cr.targetable == true and cr.danger == true and cr.crowd == true and cr.shoveable == false and cr.floorAnim == true)
    local dn = BridgeFight.classifyTarget(sDown)
    check("class downed", dn.kind == "downed" and dn.targetable == true and dn.danger == false and dn.crowd == false and dn.shoveable == false and dn.floorAnim == true)
    check("class dead", BridgeFight.classifyTarget(sDead).kind == "dead")
    check("class killdone", BridgeFight.classifyTarget(sKill).kind == "dead")
    check("class invalid gone", BridgeFight.classifyTarget(sGone).kind == "invalid")
    check("class nil", BridgeFight.classifyTarget(nil).kind == "invalid")
    check("class cache hit", BridgeFight.classifyTarget(sStand) == c1)
    local flipCrawl = false
    local sFlip = {
        isAlive = function() return true end,
        isDead = function() return false end,
        getHealth = function() return 100 end,
        isOnKillDone = function() return false end,
        isExistInTheWorld = function() return true end,
        isCrawling = function() return flipCrawl end,
        isProne = function() return false end,
        getActionStateName = function() return "idle" end,
    }
    check("class cache initial standing", BridgeFight.classifyTarget(sFlip).kind == "standing")
    flipCrawl = true
    check("class cache same tick", BridgeFight.classifyTarget(sFlip).kind == "standing")
    Bridge.tick = 101
    check("class new tick reclass", BridgeFight.classifyTarget(sFlip).kind == "crawler")
    Bridge.tick = savedTick
    local slen, sat = BridgeFight.swingTiming("Shove")
    check("shove timing", slen == 50 and sat == 8)
    local blen, bat = BridgeFight.swingTiming("ShoveRifle")
    check("butt timing", blen == 45 and bat == 5)
    check("shove cooldown 25", BridgeFight.SHOVE_COOLDOWN == 25)
    local savedWT = WeaponType
    WeaponType = { UNARMED = 0, ONE_HANDED = 1, TWO_HANDED = 2, HEAVY = 3, SPEAR = 4, KNIFE = 5,
        getWeaponType = function(it) return it and it.kind or 0 end }
    local savedSV = SandboxVars
    SandboxVars = { MultiHitZombies = true }
    local unarmed = { kind = 0, getFullType = function() return "Base.BareHands" end,
        getMinDamage = function() return 0.2 end, getMaxDamage = function() return 0.4 end,
        getSwingAnim = function() return "" end, getMaxRange = function() return 1.0 end, getMinAngle = function() return 0 end }
    local armed = { kind = 1, getFullType = function() return "Base.Axe" end,
        getMinDamage = function() return 0.5 end, getMaxDamage = function() return 1.0 end,
        getSwingAnim = function() return "" end, getMaxRange = function() return 1.5 end, getMinAngle = function() return 0 end }
    local fb = { getPrimaryHandItem = function() return nil end }
    check("shove cap unarmed", BridgeFight.shoveMaxTargets(fb, unarmed) == 1)
    check("shove cap armed", BridgeFight.shoveMaxTargets(fb, armed) == 3)
    SandboxVars = { MultiHitZombies = false }
    check("shove cap sandbox", BridgeFight.shoveMaxTargets(fb, armed) == 1)
    SandboxVars = savedSV
    WeaponType = savedWT

    local saved = {
        guardOnly = BridgeFight.guardOnly, store = Bridge.store, time = Bridge.time,
        playerFightUntil = BridgeFight.playerFightUntil,
        weaponReach = BridgeFight.weaponReach, visible = BridgeFight.visible,
        reachable = BridgeFight.reachable, zsRisen = BridgeFight.zsRisen,
        zsHarmless = BridgeFight.zsHarmless, isBody = BridgeFight.isBody,
        remoteZombie = BridgeFight.remoteZombie, barrierSide = BridgeFight.barrierSide,
        nightRelease = BridgeFight.nightRelease, nightRange = BridgeFight.nightRange,
        fleeTick = BridgeFight.fleeTick, footEnd = BridgeFight.footEnd,
        clearAimBump = BridgeFight.clearAimBump, handoffMelee = BridgeFight.handoffMelee,
        callout = BridgeCallout, move = BridgeMove, idleState = ZombieIdleState,
        gunfight = BridgeGunfight, meet = BridgeMeet, aim = BridgeAim,
        knox = BridgeKnoxNpc, animals = BridgeAnimals, sight = BridgeSight,
        instanceof = instanceof,
        pub = {}, fleeUntil = BridgeMelee.s.fleeUntil, fleeClearAt = BridgeMelee.s.fleeClearAt,
        fleeNext = BridgeMelee.s.fleeNext, fleeFails = BridgeMelee.s.fleeFails,
        fleeGoalX = BridgeMelee.s.fleeGoalX, fleeGoalY = BridgeMelee.s.fleeGoalY, fleeGoalZ = BridgeMelee.s.fleeGoalZ,
        fleePathAt = BridgeMelee.s.fleePathAt, fleePathX = BridgeMelee.s.fleePathX, fleePathY = BridgeMelee.s.fleePathY,
        footLeash = BridgeFight.footLeash, footClear = BridgeFight.footClear,
        footPoint = BridgeFight.footPoint, footCandidate = BridgeFight.footCandidate,
        escapePoint = BridgeFight.escapePoint,
        footLeashFn = FOOT.footLeash, footClearFn = FOOT.footClear,
        footPointFn = FOOT.footPoint, footCandidateFn = FOOT.footCandidate,
        escapePointFn = FOOT.escapePoint,
        stepOwner = BridgeFight.stepOwner, stepTarget = BridgeFight.stepTarget,
        stepReadyAt = BridgeFight.stepReadyAt, stepBump = BridgeFight.stepBump,
        stepGoalX = BridgeFight.stepGoalX, stepGoalY = BridgeFight.stepGoalY, stepGoalZ = BridgeFight.stepGoalZ,
        stepUntil = BridgeFight.stepUntil, stepStart = BridgeFight.stepStart,
        stepThreatX = BridgeFight.stepThreatX, stepThreatY = BridgeFight.stepThreatY,
        stepLastCrowdDist = BridgeFight.stepLastCrowdDist,
        stepScan = BridgeFight.stepScan, stepScanBody = BridgeFight.stepScanBody, stepScanAt = BridgeFight.stepScanAt,
        stepStallAt = BridgeFight.stepStallAt, state = BridgeFight.state,
        phase = BridgeMelee.s.phase, startShove = BridgeMelee.startShove, shoveReady = BridgeMelee.shoveReady,
        pose = {},
    }
    for k, v in pairs(BridgeMelee.s.pub) do saved.pub[k] = v end
    for _, name in ipairs({ "aim", "melee", "melee_step", "gun_step" }) do
        local tok = BridgeFight.poseToken(name)
        if tok ~= nil then
            saved.pose[#saved.pose + 1] = { name = name, bump = tok.bump, backwards = tok.backwards, seq = tok.seq }
        end
    end
    table.sort(saved.pose, function(a, b) return a.seq < b.seq end)

    local bodyStub = { getX = function() return 0 end, getY = function() return 0 end, getZ = function() return 0 end,
        getPrimaryHandItem = function() return nil end }
    local redStub = { getX = function() return 0 end, getY = function() return 0 end, getZ = function() return 0 end }
    local function zStub(x, y, extra)
        local o = { x = x or 0, y = y or 0, z = 0, alive = true, dead = false, hp = 100, kill = false, world = true,
            crawl = false, prone = false, st = "idle" }
        if extra ~= nil then for k, v in pairs(extra) do o[k] = v end end
        local obj = {}
        obj.getX = function() return o.x end
        obj.getY = function() return o.y end
        obj.getZ = function() return o.z end
        obj.isAlive = function() return o.alive ~= false end
        obj.isDead = function() return o.dead == true end
        obj.getHealth = function() return o.hp or 100 end
        obj.isOnKillDone = function() return o.kill == true end
        obj.isExistInTheWorld = function() return o.world ~= false end
        obj.isCrawling = function() return o.crawl == true end
        obj.isProne = function() return o.prone == true end
        obj.getActionStateName = function() return o.st or "idle" end
        return obj
    end
    BridgeFight.weaponReach = function() return { range = 1.0, hitTol = 0.3 } end
    BridgeFight.visible = function() return true end
    instanceof = function() return false end
    BridgeFight.reachable = function() return true end
    BridgeFight.zsRisen = function() return false end
    BridgeFight.zsHarmless = function() return false end
    BridgeFight.isBody = function() return false end
    BridgeFight.remoteZombie = function() return false end
    BridgeFight.barrierSide = function() return false end
    BridgeFight.nightRelease = function(base) return base end
    BridgeFight.nightRange = function(base) return base end
    BridgeFight.guardOnly = false
    Bridge.store = { combat = "bodyguard" }
    Bridge.time = 100
    Bridge.tick = 100
    BridgeMeet = nil
    BridgeKnoxNpc = nil
    BridgeAnimals = nil
    BridgeAim = nil
    local modeBG = BridgeData.COMBAT.bodyguard
    local zNear = zStub(1, 0)
    local zFar = zStub(10, 0)
    local zDead = zStub(1, 0, { dead = true })
    local zThump = zStub(1, 0, { st = "thump" })
    local function vt(z)
        Bridge.time = Bridge.time + 1
        Bridge.tick = Bridge.time
        return BridgeMelee.validTarget(z, bodyStub, redStub, modeBG)
    end
    check("valid target near", vt(zNear) == true)
    check("valid target far", vt(zFar) == false)
    check("valid target dead", vt(zDead) == false)
    BridgeFight.barrierSide = function() return true end
    check("valid target thump barrier", vt(zThump) == false)
    BridgeFight.barrierSide = function() return false end
    BridgeFight.zsHarmless = function() return true end
    check("valid target harmless", vt(zNear) == false)
    BridgeFight.zsHarmless = function() return false end
    BridgeFight.guardOnly = true
    check("valid target guardOnly far", vt(zFar) == false)
    check("valid target guardOnly near", vt(zNear) == true)
    BridgeFight.guardOnly = false
    BridgeFight.remoteZombie = function() return true end
    check("valid target remote out of reach", vt(zFar) == false)
    BridgeFight.remoteZombie = function() return false end

    BridgeFight.guardOnly = true
    check("mode guardOnly", BridgeMelee.mode() == BridgeData.COMBAT.bodyguard)
    BridgeFight.guardOnly = false
    Bridge.store = { combat = "escort" }
    check("mode escort", BridgeMelee.mode() == BridgeData.COMBAT.escort)
    Bridge.store = { combat = "backup" }
    Bridge.time = 100
    BridgeFight.playerFightUntil = 200
    check("mode backup assist active", BridgeMelee.mode() == BridgeData.COMBAT.backup)
    BridgeFight.playerFightUntil = 50
    check("mode backup assist stayback", BridgeMelee.mode() == BridgeData.COMBAT.stayback)
    Bridge.store = { combat = "bodyguard" }
    BridgeFight.playerFightUntil = 0

    BridgeFight.guardOnly = false
    BridgeMeet = nil
    check("engage radius bodyguard", near(BridgeMelee.engageRadius(bodyStub, redStub, BridgeData.COMBAT.bodyguard), 3.0))
    BridgeFight.guardOnly = true
    check("engage radius guardOnly", near(BridgeMelee.engageRadius(bodyStub, redStub, BridgeData.COMBAT.bodyguard), 2.5))
    BridgeFight.guardOnly = false
    check("engage radius no red", near(BridgeMelee.engageRadius(bodyStub, nil, BridgeData.COMBAT.bodyguard), 2.5))
    BridgeMeet = { selfDefense = function() return true end }
    check("engage radius meet defense", near(BridgeMelee.engageRadius(bodyStub, redStub, BridgeData.COMBAT.bodyguard), 8.0))
    BridgeMeet = nil

    Bridge.time = 1000
    Bridge.tick = 1000
    BridgeFight.guardOnly = false
    BridgeMelee.s.pub.flee = false
    BridgeMelee.s.fleeUntil = 0
    BridgeMelee.s.fleeClearAt = nil
    BridgeMelee.s.fleeNext = 0
    BridgeMelee.s.fleeFails = 0
    BridgeMelee.s.fleeGoalX, BridgeMelee.s.fleeGoalY, BridgeMelee.s.fleeGoalZ = nil, nil, nil
    BridgeMelee.s.fleePathAt, BridgeMelee.s.fleePathX, BridgeMelee.s.fleePathY = nil, nil, nil
    local fleeBody = { getX = function() return 0 end, getY = function() return 0 end, getZ = function() return 0 end,
        setVariable = function() end, changeState = function() end, setAnimatingBackwards = function() end }
    BridgeMove = { stopPath = function() end, walkType = "Walk" }
    BridgeFight.footEnd = function() end
    BridgeFight.clearAimBump = function() end
    BridgeFight.handoffMelee = function() end
    BridgeCallout = { breakOff = function() end }
    ZombieIdleState = { instance = function() return {} end }
    BridgeGunfight = nil
    local fleeMode = BridgeData.COMBAT.bodyguard
    local fleeS = { sectorN = 0, nearN = 0, pressN = 0, g2 = 0, opposite = 0, oppositeGun = 0, cx = nil, cy = nil }
    check("flee start", BridgeMelee.fleeStart(fleeBody, redStub, fleeMode, fleeS, false, 5, false) == true)
    check("flee start sets state", BridgeMelee.s.pub.flee == true and BridgeFight.flee == true)
    check("flee start resets fails", BridgeMelee.s.fleeFails == 0 and BridgeMelee.s.fleeNext == 0 and BridgeMelee.s.fleeClearAt == nil)
    BridgeMelee.s.fleeClearAt = Bridge.time - BridgeMelee.FLEE.CLEAR_TICKS
    check("flee tick clear ends", BridgeMelee.fleeTick(fleeBody, redStub, fleeMode, fleeS, false) == false)
    check("flee end clears state", BridgeMelee.s.pub.flee == false and BridgeFight.flee == false)
    check("flee end lockout", BridgeMelee.s.fleeUntil == Bridge.time + BridgeMelee.FLEE.LOCKOUT)
    check("flee end clears clearAt", BridgeMelee.s.fleeClearAt == nil)
    BridgeMelee.s.pub.flee = true
    BridgeMelee.publishFacade()
    BridgeMelee.s.fleeClearAt = nil
    BridgeMelee.s.fleePathAt = Bridge.time - BridgeMelee.FLEE.STUCK
    BridgeMelee.s.fleePathX, BridgeMelee.s.fleePathY = 0, 0
    BridgeMelee.s.fleeFails = BridgeMelee.FLEE.MAX_FAILS * 2 - 1
    BridgeMelee.s.fleeGoalX, BridgeMelee.s.fleeGoalY, BridgeMelee.s.fleeGoalZ = 1, 1, 0
    BridgeMelee.s.fleeNext = 0
    local stuckS = { sectorN = 5, nearN = 5, pressN = 0, g2 = 0, opposite = 0, oppositeGun = 0 }
    check("flee tick stuck ends", BridgeMelee.fleeTick(fleeBody, redStub, fleeMode, stuckS, false) == false)
    check("flee stuck clears state", BridgeMelee.s.pub.flee == false and BridgeFight.flee == false)
    check("flee stuck lockout", BridgeMelee.s.fleeUntil == Bridge.time + BridgeMelee.FLEE.LOCKOUT)

    local poseBody = { bump = "", backwards = false }
    poseBody.getBumpType = function() return poseBody.bump end
    poseBody.setBumpType = function(_, v) poseBody.bump = tostring(v or "") end
    poseBody.setAnimatingBackwards = function(_, v) poseBody.backwards = v == true end
    BridgeFight.resetCombatPose(poseBody)
    poseBody.bump = ""
    poseBody.backwards = false
    BridgeFight.setCombatPose(poseBody, "aim", "NA_Aim1H", false)
    check("pose aim applied", poseBody.bump == "NA_Aim1H" and BridgeFight.aimBump == "NA_Aim1H")
    BridgeFight.setCombatPose(poseBody, "melee", "Attack1H1", false)
    check("pose melee top", poseBody.bump == "Attack1H1" and BridgeFight.poseToken("melee") ~= nil)
    BridgeFight.clearCombatPose(poseBody, "melee", "Attack1H1")
    check("pose clear melee restores aim", poseBody.bump == "NA_Aim1H" and BridgeFight.aimBump == "NA_Aim1H")
    BridgeFight.clearCombatPose(poseBody, "aim", "NA_Aim1H")
    check("pose clear aim clears bump", poseBody.bump == "" and BridgeFight.aimBump == nil)
    BridgeFight.setCombatPose(poseBody, "gun_step", "NA_Backstep1H", true)
    check("pose gun step backwards", poseBody.bump == "NA_Backstep1H" and poseBody.backwards == true and BridgeFight.stepBump == "NA_Backstep1H")
    BridgeFight.setCombatPose(poseBody, "aim", "NA_Aim2H", false)
    check("pose aim overrides step", poseBody.bump == "NA_Aim2H" and poseBody.backwards == false)
    BridgeFight.clearCombatPose(poseBody, "aim", "NA_Aim2H")
    check("pose clear aim restores step", poseBody.bump == "NA_Backstep1H" and poseBody.backwards == true)
    BridgeFight.clearCombatPose(poseBody, "gun_step", "NA_Backstep1H")
    check("pose clear step clears bump and backwards", poseBody.bump == "" and poseBody.backwards == false and BridgeFight.stepBump == nil)
    BridgeFight.setCombatPose(poseBody, "melee", "Attack1H1", false)
    poseBody.bump = "FollowWalkBwd"
    poseBody.backwards = true
    BridgeFight.resetCombatPose(poseBody)
    check("reset pose keeps follow bump", poseBody.bump == "FollowWalkBwd" and poseBody.backwards == true)
    check("reset pose clears tokens", BridgeFight.poseToken("melee") == nil and BridgeFight.poseToken("aim") == nil and BridgeFight.poseToken("gun_step") == nil)
    BridgeFight.setCombatPose(poseBody, "melee", "Attack1H1", false)
    BridgeFight.resetCombatPose(poseBody)
    check("reset pose clears combat bump", poseBody.bump == "")

    local stepBody = { getX = function() return 0 end, getY = function() return 0 end, getZ = function() return 0 end }
    local stepRed = { getX = function() return 0 end, getY = function() return 0 end, getZ = function() return 0 end }
    local stepThreat = { getX = function() return 0.5 end, getY = function() return 0 end, getZ = function() return 0 end }
    BridgeFight.footLeash = function() return 10 end
    BridgeFight.footClear = function() return true end
    BridgeFight.footPoint = function(b, dx, dy, len) return b:getX() + dx * len, b:getY() + dy * len end
    BridgeFight.footCandidate = function(b, r, m, dx, dy, want, how, lm)
        local size = math.sqrt(dx * dx + dy * dy)
        if size < 0.001 then return nil end
        return b:getX() + dx / size * want, b:getY() + dy / size * want, how
    end
    BridgeFight.escapePoint = function() return nil end
    local stepS = { pressN = 0, nearN = 0, otherNear = 0, pushX = 0, pushY = 0, cx = 0.5, cy = 0, threat = stepThreat }
    local mx, my, mhow = BridgeFight.resolveStepGoal(stepBody, stepRed, stepThreat, BridgeData.COMBAT.bodyguard, stepS, {
        escapeAsGoal = true, escapeRadii = { 1, 0.6 }, step = 1, gateThreat = stepThreat, maxGap = 1,
        fallbackT = stepThreat, sideRef = stepThreat, outRadius = 1,
        outFit = function(px, py)
            local fx, fy = px - stepThreat:getX(), py - stepThreat:getY()
            return fx * fx + fy * fy <= 1
        end,
    })
    check("step goal melee gated", mx ~= nil and near(mx, -0.5) and near(my, 0) and mhow == "push")
    local gx, gy, ghow = BridgeFight.resolveStepGoal(stepBody, stepRed, stepThreat, BridgeData.COMBAT.bodyguard, stepS, {
        escapeAsGoal = false, escapeRadii = { 1, 1 }, step = 1, fallbackT = stepThreat, sideRef = stepThreat, outRadius = 2,
        outFit = function(px, py)
            local fx, fy = px - stepThreat:getX(), py - stepThreat:getY()
            return fx * fx + fy * fy <= 1.9 * 1.9
        end,
    })
    check("step goal gun ungated", gx ~= nil and near(gx, -1) and near(gy, 0) and ghow == "push")

    BridgeMelee.s.phase = "idle"
    BridgeFight.resetCombatPose(poseBody)
    BridgeFight.setCombatPose(poseBody, "melee_step", "NA_Backstep1H", true)
    check("ownsMove reads melee_step token", BridgeMelee.ownsMove() == true)
    check("ownsBump reads melee_step token", BridgeMelee.ownsBump() == true)
    BridgeFight.clearCombatPose(poseBody, "melee_step", "NA_Backstep1H")
    check("ownsMove clears with token", BridgeMelee.ownsMove() == false)
    check("ownsBump clears with token", BridgeMelee.ownsBump() == false)
    BridgeMelee.s.phase = "swing"
    check("ownsMove swing phase", BridgeMelee.ownsMove() == true)
    check("ownsBump swing phase", BridgeMelee.ownsBump() == true)
    BridgeMelee.s.phase = "idle"

    BridgeFight.stepOwner = "gun"
    BridgeFight.stepTarget = stepThreat
    BridgeFight.stepGoalX, BridgeFight.stepGoalY, BridgeFight.stepGoalZ = 1, 2, 0
    BridgeFight.setCombatPose(poseBody, "gun_step", "NA_Backstep1H", true)
    check("endGunStep clears gun step", BridgeFight.endGunStep(poseBody) == true)
    check("endGunStep clears record", BridgeFight.stepOwner == nil and BridgeFight.stepTarget == nil and BridgeFight.stepGoalX == nil)
    check("endGunStep clears token", BridgeFight.poseToken("gun_step") == nil)

    check("gunShove public", type(BridgeFight.gunShove) == "function")
    check("handoffMelee public", type(BridgeFight.handoffMelee) == "function")
    check("endGunStep public", type(BridgeFight.endGunStep) == "function")
    check("footStepGun public", type(BridgeFight.footStepGun) == "function")
    check("vaultToward public", type(BridgeFight.vaultToward) == "function")
    check("assistWindow public", type(BridgeFight.assistWindow) == "function")
    BridgeFight.weaponReach = function() return { range = 1.0, hitTol = 0.3, shoveGunReach = 2.0 } end
    BridgeMelee.shoveReady = function() return true end
    BridgeMelee.startShove = function() return true end
    BridgeGunfight = nil
    local shoveTarget = zStub(1, 0)
    check("gunShove executes", BridgeFight.gunShove(bodyStub, shoveTarget) == true)
    BridgeFight.handoffMelee = saved.handoffMelee
    BridgeMelee.publishFacade({ state = "idle", target = stepThreat })
    BridgeFight.handoffMelee(bodyStub, "test handoff", "none")
    check("handoffMelee clears target", BridgeFight.target == nil and BridgeFight.state == "idle")

    local facadeTarget = { tag = "facade" }
    BridgeMelee.publishFacade({ state = "swing", target = facadeTarget, info = "facade info",
        targetInfo = "facade target", swingLen = 42, gunShoveSwing = true, flee = true, lastSwingAt = 123 })
    check("facade state", BridgeFight.state == "swing")
    check("facade target", BridgeFight.target == facadeTarget)
    check("facade info", BridgeFight.info == "facade info")
    check("facade targetInfo", BridgeFight.targetInfo == "facade target")
    check("facade swingLen", BridgeFight.swingLen == 42)
    check("facade gunShoveSwing", BridgeFight.gunShoveSwing == true)
    check("facade flee", BridgeFight.flee == true)
    check("facade lastSwingAt", BridgeFight.lastSwingAt == 123)
    check("facade no anim mirror", BridgeFight.anim == nil)
    check("facade no kind mirror", BridgeFight.kind == nil)
    check("facade no attackReadyAt mirror", BridgeFight.attackReadyAt == nil)
    check("facade no floorSwing mirror", BridgeFight.floorSwing == nil)
    check("facade no swingStart mirror", BridgeFight.swingStart == nil)
    check("facade no attackAt mirror", BridgeFight.attackAt == nil)
    check("facade no hit mirror", BridgeFight.hit == nil)
    check("facade no shoveReadyAt mirror", BridgeFight.shoveReadyAt == nil)
    check("facade no shoveStreak mirror", BridgeFight.shoveStreak == nil)
    check("facade no swingStartX mirror", BridgeFight.swingStartX == nil)
    check("facade no swingStartY mirror", BridgeFight.swingStartY == nil)
    check("facade no lastPick mirror", BridgeFight.lastPick == nil)
    check("facade no approachStart mirror", BridgeFight.approachStart == nil)
    check("facade no approachX mirror", BridgeFight.approachX == nil)
    check("facade no approachY mirror", BridgeFight.approachY == nil)
    check("facade no approachStuck mirror", BridgeFight.approachStuck == nil)
    check("facade no swingCrit mirror", BridgeFight.swingCrit == nil)
    check("facade no swingCritChance mirror", BridgeFight.swingCritChance == nil)
    check("facade no swingCritMult mirror", BridgeFight.swingCritMult == nil)
    check("publishMirror removed", BridgeMelee.publishMirror == nil)
    check("escapeReset removed", BridgeMelee.escapeReset == nil)
    check("footReset removed", BridgeFight.footReset == nil)
    check("validTarget removed from BridgeFight", BridgeFight.validTarget == nil)
    check("meleeEngageRadius removed", BridgeFight.meleeEngageRadius == nil)
    check("numberBan removed", BridgeFight.numberBan == nil)

    BridgeMelee.publishFacade({ state = "swing", target = stepThreat, info = "reset test", flee = true, gunShoveSwing = true })
    BridgeFight.stepOwner = "melee"
    BridgeFight.setCombatPose(poseBody, "melee_step", "NA_Backstep1H", true)
    BridgeFight.reset(poseBody)
    check("reset clears target", BridgeFight.target == nil)
    check("reset clears state", BridgeFight.state == "idle")
    check("reset clears flee", BridgeFight.flee == false and BridgeMelee.s.pub.flee == false)
    check("reset clears gunShoveSwing", BridgeFight.gunShoveSwing == false)
    check("reset clears step owner", BridgeFight.stepOwner == nil)
    check("reset clears pose token", BridgeFight.poseToken("melee_step") == nil)

    local savedLineClear = BridgeMove.lineClear
    local savedWeaponReach = BridgeFight.weaponReach
    local savedWeapon = BridgeFight.weapon
    local savedThreat = BridgeFight.threat
    local savedStartShove = BridgeMelee.startShove
    local savedShoveReady = BridgeMelee.shoveReady
    local savedPublishFacade = BridgeMelee.publishFacade
    local savedSkills = BridgeSkills
    local savedMoments = BridgeMoments
    local savedAnimals = BridgeAnimals
    local savedAnimalScan = BridgeAnimalScan
    local savedAim = BridgeAim
    local savedZS = BridgeZS
    local savedFatigue = BridgeFight.fatigue
    local savedLastTire = BridgeFight.lastTire
    local savedSpeech = BridgeFight.fatigueSpeech
    local savedCrowd = BridgeFight.crowd
    local savedLastMiss = BridgeFight.lastMiss
    local savedTarget = BridgeFight.target
    local savedTick = Bridge.tick
    local savedTime = Bridge.time
    local savedState = BridgeFight.state
    local savedPhase = BridgeMelee.s.phase
    local savedGunShove = BridgeMelee.gunShove
    local savedLastRawDmg = BridgeFight.lastRawDmg
    local savedIsClient = isClient

    BridgeMove.lineClear = function(b, x, y, z) return x ~= 1.2 end
    local arcBody = { getX = function() return 0 end, getY = function() return 0 end, getZ = function() return 0 end,
        getForwardDirectionX = function() return 1 end, getForwardDirectionY = function() return 0 end }
    local arcRed = { getX = function() return 0 end, getY = function() return 0 end, getZ = function() return 0 end }
    local function arcEnemy(x, y, extra)
        local e = { x = x, y = y, dSelf = math.sqrt(x * x + y * y), kind = "standing", targetable = true,
            shoveable = true, npc = false, z = { tag = x .. "," .. y } }
        if extra ~= nil then for k, v in pairs(extra) do e[k] = v end end
        return e
    end
    local ae1 = arcEnemy(1, 0)
    local ae2 = arcEnemy(0, 1)
    local ae3 = arcEnemy(1.2, 0)
    local ae4 = arcEnemy(0.5, 0)
    local ae5 = arcEnemy(0.2, 0, { npc = true })
    local ae6 = arcEnemy(0.3, 0, { targetable = false, shoveable = false })
    local arcS = { enemies = { ae1, ae2, ae3, ae4, ae5, ae6 } }
    local arcOut = BridgeFight.arcTargets(arcBody, arcS, { red = arcRed, range = 1.5, minAngle = 0.5, cap = 2,
        filter = function(e, z) return e.targetable == true end })
    check("arcTargets order/cap", #arcOut == 2 and arcOut[1].z == ae4.z and arcOut[2].z == ae1.z)
    local arcOut1 = BridgeFight.arcTargets(arcBody, arcS, { red = arcRed, range = 1.5, minAngle = 0.5, cap = 1,
        filter = function(e, z) return e.targetable == true end })
    check("arcTargets cap 1", #arcOut1 == 1 and arcOut1[1].z == ae4.z)
    local arcShove = BridgeFight.arcTargets(arcBody, arcS, { red = arcRed, range = 1.5, minAngle = 0.5, cap = 3,
        filter = function(e, z) return e.kind == "standing" and e.shoveable == true end })
    check("arcTargets shove filter", #arcShove == 2 and arcShove[1].z == ae4.z and arcShove[2].z == ae1.z)

    BridgeCallout.SWING_Z_TOL = 0.5
    BridgeCallout.SWING_RANGE_TOL = 0.2
    BridgeFight.weaponReach = function() return { range = 1.5, minAngle = 0.5, hitTol = 0.3 } end
    local arcItem = { getMaxRange = function() return 99 end, getMinAngle = function() return 0 end }
    local arcRedFront = { getX = function() return 1 end, getY = function() return 0 end, getZ = function() return 0 end }
    local arcRedSide = { getX = function() return 0 end, getY = function() return 1 end, getZ = function() return 0 end }
    local arcRedFar = { getX = function() return 2 end, getY = function() return 0 end, getZ = function() return 0 end }
    check("playerInArc uses weaponReach front", BridgeFight.playerInArc(arcBody, arcRedFront, arcItem) == true)
    check("playerInArc uses weaponReach angle", BridgeFight.playerInArc(arcBody, arcRedSide, arcItem) == false)
    check("playerInArc uses weaponReach range", BridgeFight.playerInArc(arcBody, arcRedFar, arcItem) == false)

    local swingBody = { bump = "", backwards = false, x = 0, y = 0, z = 0 }
    swingBody.getX = function() return swingBody.x end
    swingBody.getY = function() return swingBody.y end
    swingBody.getZ = function() return swingBody.z end
    swingBody.getBumpType = function() return swingBody.bump end
    swingBody.setBumpType = function(_, v) swingBody.bump = tostring(v or "") end
    swingBody.setAnimatingBackwards = function(_, v) swingBody.backwards = v == true end
    swingBody.getActionStateName = function() return "idle" end
    swingBody.changeState = function() end
    swingBody.faceLocationF = function() end
    swingBody.setVariable = function() end
    BridgeMelee.resetCombat(swingBody, "test")
    local okShove = BridgeMelee.beginSwing(swingBody, stepThreat, { anim = "Shove", kind = "shove", len = 50, at = 8,
        info = "shove 50f", reason = "shove", sound = "AttackShove", voice = "MeleeShove", floorSwing = false, swingWasBwd = false })
    check("beginSwing shove", okShove == true and BridgeMelee.s.phase == "swing" and BridgeMelee.s.pub.kind == "shove"
        and BridgeMelee.s.pub.anim == "Shove" and BridgeMelee.s.pub.swingLen == 50 and BridgeMelee.s.pub.attackAt == 8
        and BridgeMelee.s.pub.target == stepThreat and BridgeFight.state == "swing" and BridgeFight.target == stepThreat
        and BridgeFight.swingLen == 50 and BridgeFight.poseToken("melee") ~= nil)
    BridgeMelee.resetCombat(swingBody, "test")
    local okHit = BridgeMelee.beginSwing(swingBody, stepThreat, { anim = "Attack1H1", kind = "hit", len = 60, at = 28,
        info = "swing Attack1H1 60f", reason = "attack", voice = "MeleeAttack", floorSwing = false, swingWasBwd = false })
    check("beginSwing hit", okHit == true and BridgeMelee.s.pub.kind == "hit" and BridgeMelee.s.pub.anim == "Attack1H1"
        and BridgeMelee.s.pub.swingLen == 60 and BridgeMelee.s.pub.attackAt == 28 and BridgeFight.swingLen == 60
        and BridgeFight.poseToken("melee") ~= nil and BridgeFight.poseToken("melee").bump == "Attack1H1")
    BridgeMelee.resetCombat(swingBody, "test")

    local pressEnemy = zStub(0.5, 0)
    local otherEnemy = zStub(0.4, 0)
    local pressS = { enemies = {
        { z = pressEnemy, dSelf = 0.5, dRed = 0.5, kind = "standing", shoveable = true, npc = false, targetable = true, danger = true, downed = false, pressing = true },
        { z = otherEnemy, dSelf = 0.4, dRed = 0.4, kind = "standing", shoveable = true, npc = false, targetable = true, danger = true, downed = false, pressing = true },
    }, pressThreat = pressEnemy, pressN = 1, nearN = 0, otherNear = 0, crowded = false, threat = pressEnemy, cx = nil, cy = nil, pushX = 0, pushY = 0 }
    local capturedShove = nil
    BridgeMelee.shoveReady = function() return true end
    BridgeMelee.startShove = function(b, z, anim) capturedShove = z; return true end
    BridgeMelee.s.phase = "swing"
    BridgeMelee.publishFacade({ target = stepThreat, kind = "hit", hit = false, anim = "Attack1H1", state = "swing",
        swingStart = Bridge.time, swingLen = 60, attackAt = 28, lastSwingAt = Bridge.time, swingStartX = 0, swingStartY = 0 })
    BridgeMelee.tick(swingBody, redStub, BridgeData.COMBAT.bodyguard, pressS)
    check("swing ignores presser shove", capturedShove == nil)
    BridgeMelee.resetCombat(swingBody, "test")

    local candA = zStub(1, 0)
    local candB = zStub(2, 0)
    local candS = { enemies = {
        { z = candA, dSelf = 1, dRed = 1, kind = "standing", targetable = true, danger = true, downed = false, threatScore = 5, npc = false },
        { z = candB, dSelf = 2, dRed = 2, kind = "standing", targetable = true, danger = true, downed = false, threatScore = 1, npc = false },
    }, pressN = 0, nearN = 0, otherNear = 0, crowded = false, threat = nil, cx = nil, cy = nil, pushX = 0, pushY = 0 }
    local capturedTarget = nil
    BridgeMelee.publishFacade = function(fields, clears)
        if fields ~= nil and fields.target ~= nil then capturedTarget = fields.target end
        return savedPublishFacade(fields, clears)
    end
    BridgeFight.weapon = function() return { getMaxRange = function() return 1.0 end } end
    BridgeAim = { zone = { on = true }, inCone = function(x, y, z) return x == 1 end, TARGET_PENALTY = 30 }
    BridgeMelee.s.phase = "idle"
    BridgeMelee.publishFacade(nil, { "target" })
    BridgeMelee.s.pub.lastPick = 0
    BridgeMelee.tick(swingBody, redStub, { rank = "player", engageSelf = 2.5, engageRed = 3.0, targetMax = 6.0, approach = 0, leash = 4.0 }, candS)
    check("selectThreat aim penalty", capturedTarget == candB)
    BridgeAim = nil
    capturedTarget = nil
    BridgeMelee.s.phase = "idle"
    BridgeMelee.publishFacade(nil, { "target" })
    BridgeMelee.s.pub.lastPick = 0
    BridgeMelee.tick(swingBody, redStub, { rank = "player", engageSelf = 2.5, engageRed = 3.0, targetMax = 6.0, approach = 0, leash = 4.0 }, candS)
    check("selectThreat closest", capturedTarget == candA)

    local animal = zStub(1, 0)
    animal.isAlive = function() return true end
    BridgeAnimals = { wanted = true, hostile = function() return true end }
    BridgeAnimalScan = { find = function() return { { a = animal } } end }
    BridgeFight.threat = function(z) return z == animal and 0.5 or 10 end
    capturedTarget = nil
    BridgeMelee.s.phase = "idle"
    BridgeMelee.publishFacade(nil, { "target" })
    BridgeMelee.s.pub.lastPick = 0
    BridgeMelee.tick(swingBody, redStub, { rank = "player", engageSelf = 2.5, engageRed = 3.0, targetMax = 6.0, approach = 0, leash = 4.0 },
        { enemies = {}, pressN = 0, nearN = 0, otherNear = 0, crowded = false, threat = nil, cx = nil, cy = nil, pushX = 0, pushY = 0 })
    check("selectThreat animal", capturedTarget == animal)
    BridgeAnimals = savedAnimals
    BridgeAnimalScan = savedAnimalScan
    BridgeFight.threat = savedThreat
    BridgeMelee.resetCombat(swingBody, "test")

    local zc1 = zStub(1, 0)
    local zc2 = zStub(1.1, 0)
    local zlist = { size = function() return 2 end, get = function(_, i) if i == 0 then return zc1 else return zc2 end end }
    BridgeZS = { near = function() return zlist end }
    isClient = function() return false end
    BridgeMelee.publishFacade(nil, { "target" })
    Bridge.tick = 5000
    Bridge.time = 5000
    local snap = BridgeFight.combatSnapshot(swingBody, redStub)
    check("combatSnapshot crowded", snap ~= nil and snap.crowded == true)
    BridgeZS = savedZS

    local xpAdds = {}
    BridgeSkills = {
        add = function(k, v, why) xpAdds[#xpAdds + 1] = { k = k, v = v, why = why } end,
        categoryFor = function() return "Axe" end,
        rollMaintenance = function() return 2 end,
    }
    local xpBody = { getStats = function() return { get = function() return 1.0 end, getEnduranceWarning = function() return 0.5 end } end }
    BridgeFight.lastRawDmg = 2.0
    BridgeMelee.awardHitXP(xpBody, { tag = "axe" }, 3)
    local xpStrength, xpWeapon, xpMaint, xpFit = 0, 0, 0, 0
    for i = 1, #xpAdds do
        local a = xpAdds[i]
        if a.k == "Strength" then xpStrength = xpStrength + a.v
        elseif a.k == "Axe" then xpWeapon = xpWeapon + a.v
        elseif a.k == "Maintenance" then xpMaint = xpMaint + a.v
        elseif a.k == "Fitness" then xpFit = xpFit + a.v end
    end
    check("awardHitXP primary/extras", xpStrength == 3 and xpWeapon == 1.8 and xpMaint == 2 and xpFit == 1)
    xpAdds = {}
    BridgeMelee.awardHitXP(xpBody, { tag = "axe" }, 0)
    local xpStrength0 = 0
    for i = 1, #xpAdds do if xpAdds[i].k == "Strength" then xpStrength0 = xpStrength0 + xpAdds[i].v end end
    check("awardHitXP animal no strength", xpStrength0 == 0 and #xpAdds == 3)
    BridgeSkills = savedSkills

    local sayCount = 0
    BridgeMoments = { say = function() sayCount = sayCount + 1; return true end }
    BridgeFight.fatigue = 0.9
    BridgeFight.lastTire = nil
    BridgeFight.fatigueSpeech = { tired = false, level = 0, recovered = nil }
    BridgeFight.addFatigue(0.5, { lastTire = 0.5, say = "always" })
    check("addFatigue clamp high", BridgeFight.fatigue == 1 and BridgeFight.lastTire == 0.5)
    BridgeFight.addFatigue(-2, { say = "always" })
    check("addFatigue clamp low", BridgeFight.fatigue == 0)
    BridgeFight.fatigue = 0.48
    BridgeFight.fatigueSpeech = { tired = false, level = 0, recovered = nil }
    sayCount = 0
    BridgeFight.addFatigue(0.01, { say = "increase" })
    check("addFatigue increase no level", BridgeFight.fatigueSpeech.tired == false and sayCount == 0)
    BridgeFight.fatigue = 0.49
    BridgeFight.fatigueSpeech = { tired = false, level = 0, recovered = nil }
    sayCount = 0
    BridgeFight.addFatigue(0.02, { say = "always" })
    check("addFatigue always says", BridgeFight.fatigueSpeech.tired == true and sayCount == 1)
    BridgeFight.fatigue = 0.49
    BridgeFight.fatigueSpeech = { tired = false, level = 0, recovered = nil }
    sayCount = 0
    BridgeFight.addFatigue(0.02, { say = "increase" })
    check("addFatigue increase says", BridgeFight.fatigueSpeech.tired == true and sayCount == 1)
    BridgeFight.fatigueSpeech = { tired = true, level = 3, recovered = true }
    BridgeFight.resetFatigue()
    check("fatigueSpeech reset", BridgeFight.fatigue == 0 and BridgeFight.fatigueSpeech.tired == false
        and BridgeFight.fatigueSpeech.level == 0 and BridgeFight.fatigueSpeech.recovered == nil)
    BridgeFight.fatigueSpeech = { tired = true, level = 3, recovered = true }
    BridgeFight.applyStamina({ fatigue = 0.5, fatigueAt = 0 })
    check("fatigueSpeech apply", BridgeFight.fatigue == 0.5 and BridgeFight.fatigueSpeech.tired == false
        and BridgeFight.fatigueSpeech.level == 0 and BridgeFight.fatigueSpeech.recovered == nil)

    local delegated = false
    BridgeMelee.gunShove = function(b, t) delegated = true; return "delegated" end
    local gs = BridgeFight.gunShove(bodyStub, stepThreat)
    check("gunShove delegates", delegated == true and gs == "delegated")
    BridgeMelee.gunShove = savedGunShove

    BridgeMove.lineClear = savedLineClear
    BridgeFight.weaponReach = savedWeaponReach
    BridgeFight.weapon = savedWeapon
    BridgeFight.threat = savedThreat
    BridgeMelee.startShove = savedStartShove
    BridgeMelee.shoveReady = savedShoveReady
    BridgeMelee.publishFacade = savedPublishFacade
    BridgeSkills = savedSkills
    BridgeMoments = savedMoments
    BridgeAnimals = savedAnimals
    BridgeAnimalScan = savedAnimalScan
    BridgeAim = savedAim
    BridgeZS = savedZS
    BridgeFight.fatigue = savedFatigue
    BridgeFight.lastTire = savedLastTire
    BridgeFight.fatigueSpeech = savedSpeech
    BridgeFight.crowd = savedCrowd
    BridgeFight.lastMiss = savedLastMiss
    BridgeFight.target = savedTarget
    Bridge.tick = savedTick
    Bridge.time = savedTime
    BridgeFight.state = savedState
    BridgeMelee.s.phase = savedPhase
    BridgeMelee.gunShove = savedGunShove
    BridgeFight.lastRawDmg = savedLastRawDmg
    isClient = savedIsClient

    BridgeFight.resetCombatPose(poseBody)
    for i = 1, #saved.pose do
        local t = saved.pose[i]
        BridgeFight.setCombatPose(poseBody, t.name, t.bump, t.backwards)
    end
    FOOT.footLeash = saved.footLeashFn
    FOOT.footClear = saved.footClearFn
    FOOT.footPoint = saved.footPointFn
    FOOT.footCandidate = saved.footCandidateFn
    FOOT.escapePoint = saved.escapePointFn
    BridgeFight.footLeash = saved.footLeash
    BridgeFight.footClear = saved.footClear
    BridgeFight.footPoint = saved.footPoint
    BridgeFight.footCandidate = saved.footCandidate
    BridgeFight.escapePoint = saved.escapePoint
    BridgeFight.stepOwner = saved.stepOwner
    BridgeFight.stepTarget = saved.stepTarget
    BridgeFight.stepReadyAt = saved.stepReadyAt
    BridgeFight.stepBump = saved.stepBump
    BridgeFight.stepGoalX, BridgeFight.stepGoalY, BridgeFight.stepGoalZ = saved.stepGoalX, saved.stepGoalY, saved.stepGoalZ
    BridgeFight.stepUntil = saved.stepUntil
    BridgeFight.stepStart = saved.stepStart
    BridgeFight.stepThreatX, BridgeFight.stepThreatY = saved.stepThreatX, saved.stepThreatY
    BridgeFight.stepLastCrowdDist = saved.stepLastCrowdDist
    BridgeFight.stepScan, BridgeFight.stepScanBody, BridgeFight.stepScanAt = saved.stepScan, saved.stepScanBody, saved.stepScanAt
    BridgeFight.stepStallAt = saved.stepStallAt
    BridgeMelee.s.phase = saved.phase
    BridgeMelee.startShove = saved.startShove
    BridgeMelee.shoveReady = saved.shoveReady

    BridgeFight.guardOnly = saved.guardOnly
    Bridge.store = saved.store
    Bridge.time = saved.time
    Bridge.tick = savedTick
    BridgeFight.playerFightUntil = saved.playerFightUntil
    BridgeFight.weaponReach = saved.weaponReach
    BridgeFight.visible = saved.visible
    BridgeFight.reachable = saved.reachable
    BridgeFight.zsRisen = saved.zsRisen
    BridgeFight.zsHarmless = saved.zsHarmless
    BridgeFight.isBody = saved.isBody
    BridgeFight.remoteZombie = saved.remoteZombie
    BridgeFight.barrierSide = saved.barrierSide
    BridgeFight.nightRelease = saved.nightRelease
    BridgeFight.nightRange = saved.nightRange
    BridgeFight.fleeTick = saved.fleeTick
    BridgeFight.footEnd = saved.footEnd
    BridgeFight.clearAimBump = saved.clearAimBump
    BridgeFight.handoffMelee = saved.handoffMelee
    BridgeCallout = saved.callout
    BridgeMove = saved.move
    ZombieIdleState = saved.idleState
    BridgeGunfight = saved.gunfight
    BridgeMeet = saved.meet
    BridgeAim = saved.aim
    BridgeKnoxNpc = saved.knox
    BridgeAnimals = saved.animals
    BridgeSight = saved.sight
    instanceof = saved.instanceof
    BridgeMelee.s.fleeUntil = saved.fleeUntil
    BridgeMelee.s.fleeClearAt = saved.fleeClearAt
    BridgeMelee.s.fleeNext = saved.fleeNext
    BridgeMelee.s.fleeFails = saved.fleeFails
    BridgeMelee.s.fleeGoalX, BridgeMelee.s.fleeGoalY, BridgeMelee.s.fleeGoalZ = saved.fleeGoalX, saved.fleeGoalY, saved.fleeGoalZ
    BridgeMelee.s.fleePathAt, BridgeMelee.s.fleePathX, BridgeMelee.s.fleePathY = saved.fleePathAt, saved.fleePathX, saved.fleePathY
    for k, v in pairs(saved.pub) do BridgeMelee.s.pub[k] = v end
    BridgeMelee.publishFacade()

    BridgeData.isZombie = savedIsZombie
    if #fails == 0 then return string.format("targetselftest PASS (%d checks)", checks) end
    return string.format("targetselftest FAIL (%d of %d): %s", #fails, checks, table.concat(fails, "; "))
end


function BridgeFight.staleEnd(body)
    local P = BridgeMelee ~= nil and BridgeMelee.s ~= nil and BridgeMelee.s.pub or {}
    if body == nil or body ~= Bridge.body or BridgeFight.state ~= "swing" or P.hit then return false end
    if Bridge.time - (P.swingStart or 0) > STALE_END_MAX then return false end
    local fin, st, bump = false, "?", ""
    pcall(function() fin = body:getVariableBoolean("BumpAnimFinished") == true end)
    if not fin then return false end
    pcall(function() st = tostring(body:getActionStateName()) bump = tostring(body:getBumpType()) end)
    if st ~= "bumped" or bump ~= P.anim then return false end
    local ok = pcall(function() body:setVariable("BumpAnimFinished", false) end)
    if ok then
        vlog(string.format("old clip end during the swing ignored: %s at %.2f s", tostring(bump),
            (Bridge.time - (P.swingStart or 0)) / 60))
    end
    return ok
end

Events.OnTickEvenPaused.Add(function() pcall(BridgeFight.staleEnd, Bridge ~= nil and Bridge.body or nil) end)

if type(Events) == "table" and Events.OnSave ~= nil then
    Events.OnSave.Add(function()
        if Bridge ~= nil and Bridge.alive() then pcall(function() BridgeFight.persistStamina(Bridge.store) end) end
    end)
end

log("loaded")
