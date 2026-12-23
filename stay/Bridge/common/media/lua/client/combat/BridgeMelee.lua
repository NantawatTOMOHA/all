BridgeMelee = BridgeMelee or {}
BridgeMelee.blacklist = BridgeMelee.blacklist or setmetatable({}, { __mode = "k" })

local FLEE = {}
FLEE.ON              = true
FLEE.SECTOR_R        = 2.2
FLEE.GUN_SECTOR_R    = 3.2
FLEE.GUN_CROWD_R     = 5.0
FLEE.GUN_ENTER_SECTORS = 5
FLEE.ENTER_SECTORS   = 5
FLEE.ENTER_PRESS     = 3
FLEE.EXIT_SECTORS    = 3
FLEE.EXIT_NEAR       = 3
FLEE.CLEAR_TICKS     = 22
FLEE.LOCKOUT         = 60
FLEE.LEASH_MULT      = 1.5
FLEE.BURST_MIN       = 2.0
FLEE.BURST_MAX       = 4.0
FLEE.REPLAN          = 20
FLEE.STUCK           = 30
FLEE.MAX_FAILS       = 3
BridgeMelee.FLEE = FLEE

local ANIMAL_COMBAT_OPTS = { tag = "combat" }
local RETREAT_PROBES = { 0.9, 0.7, 0.5 }
local RETREAT_ANGLES = { 0, 45, -45, 90, -90 }
local CARDINAL_DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
local approachInfoD, approachInfoHp, approachInfoSt, approachInfoLast = nil, nil, nil, nil

local function goTowardTarget(body, t)
    BridgeMove.goToward(body, t:getX(), t:getY(), t:getZ(), true)
end

local function approachMove(body, t, walled)
    if BridgeMove.pathing then
        BridgeMove.goToward(body, t:getX(), t:getY(), t:getZ(), true)
        return
    end
    local okNear = BridgeMove.goStraight(body, t:getX(), t:getY(), t:getZ(), false, nil, false)
    if walled or not okNear then
        BridgeMove.goToward(body, t:getX(), t:getY(), t:getZ(), true)
    end
end

local HIT_VAR = "NotAloneHitNow"
local SHOVE_TRIGGER = 0.75
local STAND_ATTACK_REACH = 1.0
local CRAWLER_ATTACK_REACH = 1.3
local CRAWLER_DAMAGE_REACH = 1.5
local SAFE_GAP = 1.5
local ATTACK_RECOVER = 0
local APPROACH_MAX = 150
local BLACKLIST_TICKS = 900
local STUCK_TICKS = 60
local STUCK_MOVE = 0.4
local RETREAT_MIN = 0.4
local RETREAT_EXTRA = 0.15
local RETREAT_CAP = 1.0
local THREAT_PERSONAL = 1.5
local THREAT_ALERT = 2.6
local SHOVE_CROWD_RANGE = 1.3
local SWING_GAP_LOG = 2
local ATTACK_GAP = 0.1
local APPROACH_STOP = 0.35

local M = {
    phase = "idle",
    reason = nil,
    engaged = false,
    suspendReason = nil,
    prevGap = nil,
    prevTick = nil,
    prevTX = nil,
    prevTY = nil,
    prevTarget = nil,
    threat = nil,
    swingWasBwd = false,
    swingStartX = nil,
    swingStartY = nil,
    bwdLearned = 0,
    approachStuck = 0,
    lastSwingNow = nil,
    hitAt = nil,
    cooldownLogAt = nil,
    gunShoveSwing = false,
    flee = false,
    fleeUntil = 0,
    fleeClearAt = nil,
    fleeNext = 0,
    fleeFails = 0,
    fleeGoalX = nil,
    fleeGoalY = nil,
    fleeGoalZ = nil,
    fleePathAt = nil,
    fleePathX = nil,
    fleePathY = nil,
    pub = {
        state = "idle",
        target = nil,
        anim = nil,
        kind = "hit",
        attackReadyAt = 0,
        info = "none",
        targetInfo = "none",
        floorSwing = false,
        swingStart = 0,
        swingLen = nil,
        attackAt = nil,
        hit = false,
        shoveReadyAt = 0,
        shoveStreak = 0,
        stepBump = nil,
        gunShoveSwing = false,
        flee = false,
        swingStartX = nil,
        swingStartY = nil,
        lastSwingAt = nil,
        lastPick = 0,
        approachStart = 0,
        approachX = nil,
        approachY = nil,
        approachStuck = 0,
        swingCrit = nil,
        swingCritChance = nil,
        swingCritMult = nil,
    },
}
BridgeMelee.s = M

function BridgeMelee.publishFacade(fields, clears)
    local P = M.pub
    if fields ~= nil then
        for k, v in pairs(fields) do P[k] = v end
    end
    if clears ~= nil then
        for i = 1, #clears do P[clears[i]] = nil end
    end
    if BridgeFight == nil then return end
    BridgeFight.state = P.state
    BridgeFight.target = P.target
    BridgeFight.info = P.info
    BridgeFight.targetInfo = P.targetInfo
    BridgeFight.swingLen = P.swingLen
    BridgeFight.gunShoveSwing = P.gunShoveSwing
    BridgeFight.flee = P.flee
    BridgeFight.lastSwingAt = P.lastSwingAt
end

local function log(text)
    if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeMelee] " .. tostring(text)) end
end

local function vlog(text)
    if Bridge ~= nil and Bridge.verbose then log(text) end
end

local function dist(a, b)
    local dx, dy = a:getX() - b:getX(), a:getY() - b:getY()
    return math.sqrt(dx * dx + dy * dy)
end

local function setPhase(phase, reason)
    if M.phase == phase and M.reason == reason then return end
    M.phase, M.reason = phase, reason
    log("phase " .. tostring(phase) .. (reason ~= nil and (" " .. tostring(reason)) or ""))
end

function BridgeMelee.reachContext(range, selfDef)
    local r = tonumber(range) or 0
    local standoff = math.min(r + 0.25, math.max(SAFE_GAP, r - 0.05))
    local floor = math.max(CRAWLER_ATTACK_REACH + 0.05, STAND_ATTACK_REACH + 0.35)
    local retreatGap = math.min(standoff, math.max(floor, standoff - 0.05))
    local gateGap = math.max(CRAWLER_DAMAGE_REACH, r + 0.25)
    local personal = THREAT_PERSONAL
    local alert = THREAT_ALERT
    if selfDef then
        alert = alert + 1.0
        personal = personal + 0.4
    end
    return {
        range = r,
        standoff = standoff,
        retreatGap = retreatGap,
        gateGap = gateGap,
        personal = personal,
        alert = alert,
        shoveTrigger = SHOVE_TRIGGER,
        shoveCrowdRange = SHOVE_CROWD_RANGE,
        attackGap = ATTACK_GAP,
        approachStop = APPROACH_STOP,
    }
end

function BridgeMelee.shoveReady(now)
    now = now or (Bridge ~= nil and Bridge.time or 0)
    return now >= (M.pub.shoveReadyAt or 0)
end

function BridgeMelee.setGunShoveSwing(value)
    M.gunShoveSwing = value == true
    BridgeMelee.publishFacade({ gunShoveSwing = M.gunShoveSwing })
end

function BridgeMelee.clearShoveStreak()
    BridgeMelee.publishFacade({ shoveStreak = 0 })
end

function BridgeMelee.setPose(body, bump, backwards, token)
    if body == nil or bump == nil then return end
    if BridgeFight ~= nil and type(BridgeFight.setCombatPose) == "function" then
        BridgeFight.setCombatPose(body, token or "melee", bump, backwards)
    end
end

function BridgeMelee.clearPose(body, bump, token)
    if BridgeFight ~= nil and type(BridgeFight.clearCombatPose) == "function" then
        BridgeFight.clearCombatPose(body, token or "melee", bump)
    end
end

function BridgeMelee.mode()
    if BridgeFight.guardOnly then return BridgeData.COMBAT.bodyguard end
    local m = BridgeData.COMBAT[BridgeData.combatOf(Bridge.store)] or BridgeData.COMBAT.bodyguard
    if m.assist and (Bridge.time or 0) >= (BridgeFight.playerFightUntil or 0) then
        return BridgeData.COMBAT.stayback or m
    end
    return m
end

local function engageRadii(body, red, mode)
    mode = mode or BridgeMelee.mode()
    local engageSelf = mode.engageSelf or 0
    local engageRed = mode.engageRed or 0
    local meetDefense = false
    if BridgeMeet ~= nil and type(BridgeMeet.selfDefense) == "function" and BridgeMeet.selfDefense() then
        meetDefense = true
        engageSelf = 8.0
    else
        local night = BridgeFight.nightRange(1, body)
        engageSelf = engageSelf * night
        engageRed = engageRed * night
    end
    if engageSelf < 0 then engageSelf = 0 end
    if engageRed < 0 then engageRed = 0 end
    return engageSelf, engageRed, meetDefense
end

function BridgeMelee.engageRadius(body, red, mode)
    local engageSelf, engageRed, meetDefense = engageRadii(body, red, mode)
    local guardOnly = BridgeFight.guardOnly
    if meetDefense or guardOnly or red == nil then return engageSelf end
    return math.max(engageSelf, engageRed)
end

function BridgeMelee.blacklistBan(z, now)
    if z == nil then return end
    BridgeMelee.blacklist[z] = { untilT = (now or Bridge.time or 0) + BLACKLIST_TICKS, x = z:getX(), y = z:getY(),
        st = tostring(z:getActionStateName()) }
end

function BridgeMelee.blacklistCheck(z, body, red, engageRed)
    local b = BridgeMelee.blacklist[z]
    if b == nil then return false end
    if type(b) == "number" then
        if b > (Bridge.tick or 0) then return true end
        BridgeMelee.blacklist[z] = nil
        return false
    end
    local st = tostring(z:getActionStateName())
    local broke = BridgeFight.BARRIER_STATE[b.st] and not BridgeFight.BARRIER_STATE[st]
    local came = false
    if engageRed ~= nil then
        came = (z:getX() - b.x) ^ 2 + (z:getY() - b.y) ^ 2 > 1.0 and dist(z, red) < engageRed
            and not BridgeFight.wallBetween(body, z)
    end
    if b.untilT <= Bridge.time or broke or came then
        BridgeMelee.blacklist[z] = nil
        if b.untilT > Bridge.time then
            vlog(string.format("target unbanned: %s", broke and ("stopped " .. b.st .. ", now " .. st) or "came to player"))
        end
        return false
    end
    return true
end

local validAt, validZ, validBody, validMode, validValue = nil, nil, nil, nil, false

local function validTargetUncached(z, body, red, mode)
    mode = mode or BridgeMelee.mode()
    if z == nil then return false end
    if type(z.isExistInTheWorld) == "function" then
        local okWorld, inWorld = pcall(function() return z:isExistInTheWorld() end)
        if okWorld and inWorld == false then return false end
    end
    local meetDefense = false
    local anchor = red
    if BridgeMeet ~= nil and type(BridgeMeet.selfDefense) == "function" and BridgeMeet.selfDefense() then
        meetDefense = true
        anchor = body
    end
    local keep = BridgeFight.nightRelease(1, body)
    local guardMax = BridgeData.COMBAT.bodyguard.targetMax * keep
    if meetDefense then guardMax = 8.0 end
    local targetMax = mode.targetMax * keep
    local reachCtx = BridgeFight.weaponReach(body)
    if BridgeKnoxNpc ~= nil and BridgeKnoxNpc.isNpc(z) then
        if not BridgeKnoxNpc.hostile(z, red) then return false end
        local cls = BridgeFight.classifyTarget(z)
        if cls.kind == "dead" or cls.kind == "invalid" then return false end
        if math.abs(z:getZ() - anchor:getZ()) >= 0.8 then return false end
        if not BridgeFight.visible(z, anchor) then return false end
        if BridgeFight.guardOnly then
            return dist(z, body) <= guardMax
        end
        local d = mode.rank == "self" and dist(z, body) or dist(z, red)
        return d <= targetMax
    end
    if instanceof(z, "IsoAnimal") then
        if BridgeAnimals == nil or not BridgeAnimals.hostile(z) then return false end
        local cls = BridgeFight.classifyTarget(z)
        if cls.kind == "dead" or cls.kind == "invalid" then return false end
        if math.abs(z:getZ() - anchor:getZ()) >= 0.8 then return false end
        if not BridgeFight.visible(z, anchor) then return false end
        if BridgeFight.guardOnly then
            return dist(z, body) <= guardMax
        end
        return dist(z, body) <= targetMax
    end
    local cls = BridgeFight.classifyTarget(z)
    if cls.kind == "dead" or cls.kind == "invalid" then return false end
    if BridgeFight.zsRisen(z, red) or BridgeFight.zsHarmless(z) or BridgeFight.isBody(z) then return false end
    if BridgeFight.remoteZombie(z) then
        if dist(z, body) > reachCtx.range + reachCtx.hitTol then
            BridgeMelee.publishFacade({ info = "target remote, out of reach" })
            return false
        end
    end
    local thumping = false
    local okThump, thumpState = pcall(z.getActionStateName, z)
    if okThump then thumping = tostring(thumpState) == "thump" end
    if thumping and BridgeFight.barrierSide(z, body) then
        BridgeMelee.publishFacade({ info = "target behind a barrier (thump)" })
        if not meetDefense then pcall(function() BridgeCallout.cantReach() end) end
        return false
    end

    if BridgeFight.visible(z, anchor) then
        BridgeFight.unseenSince = nil
    else
        BridgeFight.unseenSince = BridgeFight.unseenSince or Bridge.time
        if Bridge.time - BridgeFight.unseenSince > 60 then
            BridgeFight.unseenSince = nil
            BridgeMelee.publishFacade({ info = "target out of sight" })
            if not meetDefense then pcall(function() BridgeCallout.lostTarget() end) end
            return false
        end
    end
    if BridgeFight.guardOnly then
        if dist(z, body) > guardMax then return false end
    else
        local d = mode.rank == "self" and dist(z, body) or dist(z, red)
        if d > targetMax then return false end
    end
    if BridgeAim ~= nil and BridgeAim.zone.on and BridgeAim.inCone(z:getX(), z:getY(), z:getZ()) then
        if dist(z, body) > reachCtx.range + reachCtx.hitTol then
            BridgeMelee.publishFacade({ info = "target in the aim line, out of reach" })
            return false
        end
    end
    return true
end

function BridgeMelee.validTarget(z, body, red, mode)
    mode = mode or BridgeMelee.mode()
    local tick = Bridge.time or 0
    if validAt == tick and validZ == z and validBody == body and validMode == mode then
        return validValue
    end
    local v = validTargetUncached(z, body, red, mode)
    validAt, validZ, validBody, validMode, validValue = tick, z, body, mode, v
    return v
end

local function selectThreat(body, red, mode, S)
    mode = mode or BridgeMelee.mode()
    local reach = BridgeFight.weaponReach(body)
    local anchor = red
    local meetDefense = false
    if BridgeMeet ~= nil and type(BridgeMeet.selfDefense) == "function" and BridgeMeet.selfDefense() then
        meetDefense = true
        anchor = body
    end
    local engageSelf, engageRed = engageRadii(body, red, mode)
    local guardOnly = BridgeFight.guardOnly
    local best, bestScore = nil, math.huge
    local bestDanger, bestDangerScore = nil, math.huge

    local function consider(z, e, dSelf, dRed, isAnimal)
        local kind = e ~= nil and e.kind or "standing"
        local pressing = e ~= nil and e.pressing == true or false
        local danger = e ~= nil and e.danger == true or false
        local downed = e ~= nil and (e.downed == true or e.kind == "downed") or false
        local shoveable = e ~= nil and e.shoveable == true or false
        local npc = e ~= nil and e.npc == true or false
        if isAnimal then
            local cls = BridgeFight.classifyTarget(z)
            kind = cls.kind
            danger = cls.danger == true
            downed = cls.kind == "downed"
            shoveable = false
            npc = false
        end
        local score = dSelf
        if pressing then score = score - 0.35 end
        if kind == "crawler" then score = score - 0.15 end
        if downed then score = score + 2.0 end
        if BridgeAim ~= nil and BridgeAim.zone.on and BridgeAim.inCone(z:getX(), z:getY(), z:getZ()) then
            score = score + (BridgeAim.TARGET_PENALTY or 30)
        end
        local winsDanger = danger and not downed
            and (score < bestDangerScore or (score == bestDangerScore and (bestDanger == nil or dSelf < bestDanger.d)))
        local winsBest = score < bestScore or (score == bestScore and (best == nil or dSelf < best.d))
        if not winsDanger and not winsBest then return end
        local cand = {
            z = z,
            e = e,
            d = dSelf,
            dRed = dRed,
            kind = kind,
            pressing = pressing,
            danger = danger,
            downed = downed,
            shoveable = shoveable,
            npc = npc,
            score = score,
        }
        if winsDanger then bestDanger, bestDangerScore = cand, score end
        if winsBest then best, bestScore = cand, score end
    end

    local enemies = S ~= nil and S.enemies or nil
    if enemies ~= nil then
        for i = 1, #enemies do
            local e = enemies[i]
            local z = e.z
            if z ~= nil and z ~= body then
                local nearEnough = e.dSelf < engageSelf or (not guardOnly and e.dRed < engageRed)
                local banned = false
                if BridgeMelee.blacklist[z] ~= nil then
                    local okBan, banRes = pcall(BridgeMelee.blacklistCheck, z, body, red, engageRed)
                    banned = okBan and banRes == true
                end
                local busy = false
                if e.kind == "standing" then
                    local stFn = z.getActionStateName
                    if type(stFn) == "function" then
                        local okSt, stNow = pcall(stFn, z)
                        if okSt and stNow == "thump" then busy = BridgeFight.barrierSide(z, body) end
                    end
                end
                local isRemote = e.npc ~= true and BridgeFight.remoteZombie(z)
                local reason = nil
                if banned then reason = "banned"
                elseif busy then reason = "busy"
                elseif e.kind == "dead" or e.kind == "invalid" then reason = "dead"
                elseif BridgeFight.isBody(z) then reason = "harmless"
                elseif e.npc ~= true and not e.targetable then reason = "dead"
                end
                if reason == nil and e.npc == true then
                    local okNpc = BridgeKnoxNpc ~= nil and BridgeKnoxNpc.isNpc ~= nil and BridgeKnoxNpc.isNpc(z) == true
                        and BridgeKnoxNpc.hostile(z, red) == true
                    if not okNpc then reason = "harmless" end
                end
                if reason == nil and e.npc ~= true then
                    if BridgeFight.zsRisen ~= nil then
                        local okR, risenNow = pcall(BridgeFight.zsRisen, z, red)
                        if okR and risenNow == true then reason = "dead" end
                    end
                    if reason == nil and BridgeFight.zsHarmless ~= nil then
                        local okH, harmlessNow = pcall(BridgeFight.zsHarmless, z)
                        if okH and harmlessNow == true then reason = "harmless" end
                    end
                end
                if reason == nil then
                    local dSelf = e.dSelf
                    local dRed = e.dRed or dSelf
                    local limit = reach.range + reach.hitTol
                    if isRemote and dSelf > limit then reason = "remote" end
                    if reason == nil and BridgeAim ~= nil and BridgeAim.zone.on
                            and BridgeAim.inCone(z:getX(), z:getY(), z:getZ())
                            and dSelf > limit then
                        reason = "aimline"
                    end
                    if reason == nil then
                        if nearEnough then
                            local keep = BridgeFight.nightRelease(1, body)
                            local maxD = mode.targetMax or 0
                            if guardOnly then
                                maxD = BridgeData.COMBAT.bodyguard.targetMax
                                if meetDefense then maxD = 8.0 end
                            end
                            maxD = maxD * keep
                            local dc = (guardOnly or mode.rank == "self" or meetDefense) and dSelf or dRed
                            if dc > maxD then reason = "far" end
                        else
                            reason = "far"
                        end
                    end
                    if reason == nil and not BridgeFight.visible(z, anchor) then reason = "invisible" end
                    if reason == nil and not BridgeFight.reachable(body, z) then reason = "unreachable" end
                    if reason == nil then consider(z, e, dSelf, dRed, false) end
                end
            end
        end
    end

    if BridgeAnimals ~= nil and BridgeAnimals.wanted
            and BridgeAnimalScan ~= nil and type(BridgeAnimalScan.find) == "function" then
        pcall(function()
            local found = BridgeAnimalScan.find(function(e)
                local a = e.a
                if a == nil then return false end
                local okH, hostile = pcall(BridgeAnimals.hostile, a)
                if not (okH and hostile == true) then return false end
                local aliveFn = a.isAlive
                local okA, alive = false, false
                if type(aliveFn) == "function" then okA, alive = pcall(aliveFn, a) end
                if not (okA and alive == true) then return false end
                return math.abs(a:getZ() - anchor:getZ()) < 0.8 and BridgeFight.visible(a, anchor)
            end, nil, ANIMAL_COMBAT_OPTS)
            for i = 1, #found do
                local a = found[i].a
                local dSelf = dist(a, body)
                local dRed = dist(a, red)
                if dSelf < engageSelf or (not guardOnly and dRed < engageRed) then
                    consider(a, nil, dSelf, dRed, true)
                end
            end
        end)
    end

    if bestDanger ~= nil then
        best, bestScore = bestDanger, bestDangerScore
    end
    if best ~= nil then return best end
    return nil
end

local function meleeStepActive()
    return BridgeFight ~= nil and type(BridgeFight.poseToken) == "function"
        and BridgeFight.poseToken("melee_step") ~= nil
end

local function clearOwnedPose(body, includeMelee)
    if BridgeFight ~= nil and type(BridgeFight.clearCombatPose) == "function" then
        if includeMelee then
            local melee = BridgeFight.poseToken ~= nil and BridgeFight.poseToken("melee") or nil
            if melee ~= nil then BridgeFight.clearCombatPose(body, "melee", melee.bump) end
        end
        local step = BridgeFight.poseToken ~= nil and BridgeFight.poseToken("melee_step") or nil
        if step ~= nil then BridgeFight.clearCombatPose(body, "melee_step", step.bump) end
    end
    if BridgeFight ~= nil and BridgeFight.stepOwner == "melee" then
        local gunStep = BridgeFight.poseToken ~= nil and BridgeFight.poseToken("gun_step") or nil
        if gunStep ~= nil then
            BridgeFight.stepOwner = "gun"
            BridgeFight.stepBump = gunStep.bump
        else
            if type(BridgeFight.clearStepRecord) == "function" then BridgeFight.clearStepRecord() end
            if BridgeFight.state == "step" then BridgeMelee.publishFacade({ state = "idle" }) end
        end
    end
end

function BridgeMelee.ownsBump()
    if M.phase == "swing" then return true end
    return meleeStepActive()
end

function BridgeMelee.owns(body)
    if M.phase ~= "idle" or M.engaged then return true end
    if M.pub.target ~= nil then return true end
    return false
end

function BridgeMelee.ownsMove()
    if M.phase == "swing" then return true end
    return meleeStepActive()
end

local function bodyNow()
    if Bridge ~= nil and Bridge.body ~= nil then return Bridge.body end
    return nil
end

function BridgeMelee.suspend(reason)
    reason = tostring(reason or "")
    local body = bodyNow()
    local wasActive = M.engaged or M.phase ~= "idle" or meleeStepActive()
    clearOwnedPose(body, true)
    if BridgeFight ~= nil and BridgeFight.state == "step" and BridgeFight.stepOwner == nil then
        BridgeMelee.publishFacade({ state = "idle" })
    end
    if M.phase ~= "idle" then setPhase("idle", "suspend " .. reason) end
    if wasActive and M.suspendReason ~= reason then
        log("suspend " .. reason)
    end
    M.engaged = false
    M.suspendReason = reason
    M.threat = nil
    M.prevGap = nil
    M.prevTick = nil
    M.prevTarget = nil
    M.prevTX = nil
    M.prevTY = nil
    M.approachStuck = 0
    M.lastSwingNow = nil
    M.hitAt = nil
end

function BridgeMelee.resetCombat(body, reason, info)
    reason = tostring(reason or "reset")
    local b = body or bodyNow()
    local P = M.pub
    local wasActive = M.engaged or M.phase ~= "idle" or P.target ~= nil or meleeStepActive()
    clearOwnedPose(b, true)
    M.engaged = false
    M.threat = nil
    M.prevGap = nil
    M.prevTick = nil
    M.prevTarget = nil
    M.prevTX = nil
    M.prevTY = nil
    M.swingWasBwd = false
    M.approachStuck = 0
    M.bwdLearned = 0
    M.lastSwingNow = nil
    M.hitAt = nil
    M.cooldownLogAt = nil
    M.gunShoveSwing = false
    M.flee = false
    M.fleeUntil = 0
    M.fleeClearAt = nil
    M.fleeNext = 0
    M.fleeFails = 0
    M.fleeGoalX, M.fleeGoalY, M.fleeGoalZ = nil, nil, nil
    M.fleePathAt, M.fleePathX, M.fleePathY = nil, nil, nil
    BridgeMelee.publishFacade({
        state = "idle",
        hit = false,
        kind = "hit",
        info = info ~= nil and info or "none",
        targetInfo = "none",
        gunShoveSwing = false,
        flee = false,
        floorSwing = false,
        swingStart = 0,
        approachStart = 0,
        approachStuck = 0,
    }, { "target", "attackReadyAt", "approachX", "approachY",
        "swingLen", "attackAt", "anim", "lastSwingAt", "swingCrit", "swingCritChance", "swingCritMult" })
    setPhase("idle", reason)
    if wasActive then log("reset " .. reason) end
    M.suspendReason = nil
end

function BridgeMelee.reset(body, reason, info)
    return BridgeMelee.resetCombat(body, reason, info)
end

function BridgeMelee.breakOff(body, reason, info, callout)
    reason = tostring(reason or "break off")
    BridgeMelee.reset(body, reason, info)
    if callout then pcall(function() BridgeCallout.breakOff() end) end
end

function BridgeMelee.playerFar(body, red, mode)
    if BridgeFight.guardOnly or BridgeFight.flee then return false end
    if dist(body, red) <= mode.leash then return false end
    return not BridgeFight.engagedHold(body, red, mode)
end

function BridgeMelee.fleeStart(body, red, mode, S, gunMode, sectors, panic)
    if BridgeGunfight ~= nil and BridgeGunfight.isAssigned(body) then
        pcall(function() BridgeGunfight.interruptForFlee(body) end)
    end
    BridgeFight.handoffMelee(body, "flee", "flee")
    if BridgeFight.footEnd ~= nil then pcall(BridgeFight.footEnd, body) end
    pcall(function() BridgeMove.stopPath(body) end)
    BridgeFight.clearAimBump(body, "flee")
    BridgeMelee.publishFacade({ flee = true })
    M.fleeClearAt = nil
    M.fleeNext = 0
    M.fleeFails = 0
    M.fleeGoalX, M.fleeGoalY, M.fleeGoalZ = nil, nil, nil
    M.fleePathAt, M.fleePathX, M.fleePathY = nil, nil, nil
    pcall(function() body:setVariable(HIT_VAR, false) end)
    pcall(function() body:changeState(ZombieIdleState.instance()) end)
    pcall(function() BridgeCallout.breakOff() end)
    vlog(string.format("flee start sectors=%d opp=%d pressN=%d g2=%d dist=%.1f gun=%s panic=%s ring=%.1f",
        sectors or 0, gunMode and (S.oppositeGun or 0) or (S.opposite or 0), S.pressN or 0, S.g2 or 0,
        dist(body, red), tostring(gunMode), tostring(panic), gunMode and FLEE.GUN_SECTOR_R or FLEE.SECTOR_R))
    return true
end

function BridgeMelee.fleeEnd(body, reason, sectors, nearN, gunMode, clearFor)
    local now = Bridge.time or 0
    BridgeMelee.publishFacade({ flee = false, state = "idle", info = "flee end" })
    M.fleeUntil = now + FLEE.LOCKOUT
    M.fleeClearAt = nil
    M.fleeGoalX, M.fleeGoalY, M.fleeGoalZ = nil, nil, nil
    M.fleePathAt, M.fleePathX, M.fleePathY = nil, nil, nil
    BridgeMove.walkType = "Walk"
    pcall(function() BridgeMove.stopPath(body) end)
    if BridgeGunfight ~= nil and BridgeGunfight.isAssigned(body) then
        pcall(function() BridgeGunfight.resetAim(body, "flee end") end)
    end
    if reason == "stuck" then
        vlog(string.format("flee end reason=stuck sectors=%d gun=%s ring=%.1f",
            sectors or 0, tostring(gunMode == true), gunMode == true and FLEE.GUN_SECTOR_R or FLEE.SECTOR_R))
    else
        vlog(string.format("flee end clearFor=%d sectors=%d nearN=%d gun=%s ring=%.1f",
            clearFor or 0, sectors or 0, nearN or 0, tostring(gunMode == true), gunMode == true and FLEE.GUN_SECTOR_R or FLEE.SECTOR_R))
        vlog(string.format("flee lockout until=%d", M.fleeUntil))
    end
end

function BridgeMelee.fleeTick(body, red, mode, S, gunMode)
    local now = Bridge.time or 0
    local sectors = gunMode == true and (S.sectorNGun or 0) or (S.sectorN or 0)
    local nearN = S.nearN or 0
    local panicHold = gunMode == true and (S.g2 or 0) >= 2 and (S.pressN or 0) >= 2
    local separated = S.cx == nil or (S.centerDist or 0) >= FLEE.SECTOR_R
    if not panicHold and separated and sectors <= FLEE.EXIT_SECTORS and nearN < FLEE.EXIT_NEAR then
        if M.fleeClearAt == nil then M.fleeClearAt = now end
        local clearFor = now - M.fleeClearAt
        if clearFor >= FLEE.CLEAR_TICKS then
            BridgeMelee.fleeEnd(body, "clear", sectors, nearN, gunMode, clearFor)
            return false
        end
    elseif M.fleeClearAt ~= nil then
        M.fleeClearAt = nil
    end
    local bx, by = body:getX(), body:getY()
    if M.fleePathAt == nil then
        M.fleePathAt = now
        M.fleePathX, M.fleePathY = bx, by
    elseif now - M.fleePathAt >= FLEE.STUCK then
        local px, py = M.fleePathX or bx, M.fleePathY or by
        local moved = math.sqrt((bx - px) * (bx - px) + (by - py) * (by - py))
        if moved < 0.4 then
            M.fleeFails = (M.fleeFails or 0) + 1
            vlog(string.format("flee blocked reason=stuck moved=%.2f fails=%d", moved, M.fleeFails))
            M.fleeGoalX, M.fleeGoalY, M.fleeGoalZ = nil, nil, nil
            M.fleeNext = 0
            if M.fleeFails >= FLEE.MAX_FAILS * 2 then
                BridgeMelee.fleeEnd(body, "stuck", sectors, nearN, gunMode)
                return false
            end
        else
            M.fleeFails = 0
        end
        M.fleePathAt = now
        M.fleePathX, M.fleePathY = bx, by
    end
    return BridgeFight.fleeTick(body, red, mode, S, gunMode)
end

local retreatTick

local function approachTick(body, red, t, mode, item, range, d, modeName, now, S, ctx)
    ctx = ctx or BridgeMelee.reachContext(range)
    local wallRange = range or 0
    local walled = d <= wallRange + ctx.attackGap and BridgeFight.wallBetween(body, t)
    if S ~= nil and (S.n or 0) >= 2 and BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function" then
        local bsq = body:getCurrentSquare()
        local bK = -1
        if bsq ~= nil then pcall(function() bK = BridgeDoors.enclosureKey(bsq) end) end
        if bK ~= -1 and retreatTick ~= nil then
            local any = 0
            pcall(function() any = #BridgeDoors.exteriorOpenings(BridgeDoors.buildingOf(bsq), math.floor(body:getZ())) end)
            if any > 0 and retreatTick(body, red, t, mode, S, range, d, now) then return true end
        end
    end
    local P = M.pub
    if M.phase ~= "approach" then
        M.approachStuck = 0
        pcall(function() BridgeMove.stopPath(body) end)
        setPhase("approach", "target")
        BridgeMelee.publishFacade({
            state = "approach",
            approachStart = now,
            approachX = body:getX(),
            approachY = body:getY(),
            approachStuck = 0,
        })
        log(string.format("approach start: t=%.0f d=%.2f range=%.2f mode=%s approach=%.1f leash=%.1f targetState=%s hp=%.2f walled=%s redMoving=%s path=%s",
            now, d, range or -1, tostring(modeName), mode.approach or -1, mode.leash or -1,
            tostring(t:getActionStateName()), t:getHealth(), tostring(walled),
            tostring(BridgeMove.redMoving), tostring(BridgeMove.pathResult)))
    elseif (now - (P.approachStart or now)) > APPROACH_MAX then
        BridgeMelee.blacklistBan(t, now)
        log(string.format("approach timeout: d=%.2f st=%s bump=%s path=%s elapsed=%.1f range=%.2f mode=%s walled=%s stuck=%d moved=%.2f hp=%.2f blacklistUntil=%.0f",
            d, tostring(t:getActionStateName()), tostring(body:getBumpType()), tostring(BridgeMove.pathResult),
            now - (P.approachStart or now), range or -1, tostring(modeName),
            tostring(walled), P.approachStuck or 0,
            math.sqrt((body:getX() - (P.approachX or body:getX())) ^ 2
                + (body:getY() - (P.approachY or body:getY())) ^ 2),
            t:getHealth(), now + BLACKLIST_TICKS))
        pcall(function() BridgeMove.stopPath(body) end)
        BridgeMelee.resetCombat(body, "approach timeout", "approach timeout, blacklisted")
        BridgeFight.clearAimBump(body, "approach timeout")
        return false
    end
    local adx = body:getX() - (P.approachX or body:getX())
    local ady = body:getY() - (P.approachY or body:getY())
    if math.sqrt(adx * adx + ady * ady) < STUCK_MOVE then
        M.approachStuck = (M.approachStuck or 0) + 1
    else
        M.approachStuck = 0
        P.approachX, P.approachY, P.approachStart = body:getX(), body:getY(), now
    end
    if P.approachStuck ~= M.approachStuck then
        BridgeMelee.publishFacade({ approachStuck = M.approachStuck })
    end
    if (M.approachStuck or 0) >= STUCK_TICKS then
        pcall(function() BridgeMove.stopPath(body) end)
        BridgeFight.clearAimBump(body, "approach stuck")
        if retreatTick ~= nil and retreatTick(body, red, t, mode, S, range, d, now) then
            return true
        end
        BridgeMelee.blacklistBan(t, now)
        log(string.format("approach stuck: d=%.2f st=%s bump=%s path=%s elapsed=%.1f range=%.2f mode=%s walled=%s stuck=%d moved=%.2f hp=%.2f blacklistUntil=%.0f",
            d, tostring(t:getActionStateName()), tostring(body:getBumpType()), tostring(BridgeMove.pathResult),
            now - (P.approachStart or now), range or -1, tostring(modeName),
            tostring(walled), M.approachStuck or 0,
            math.sqrt((body:getX() - (P.approachX or body:getX())) ^ 2
                + (body:getY() - (P.approachY or body:getY())) ^ 2),
            t:getHealth(), now + BLACKLIST_TICKS))
        BridgeMelee.resetCombat(body, "approach stuck", "stuck approaching, blacklisted")
        return false
    end
    local hpNow = t:getHealth()
    local stKey = tostring(t:getActionStateName())
    local dKey = math.floor(d * 10 + 0.5) / 10
    local hpKey = math.floor((tonumber(hpNow) or 0) * 100 + 0.5) / 100
    if approachInfoLast == nil or P.targetInfo ~= approachInfoLast
            or approachInfoD ~= dKey or approachInfoHp ~= hpKey or approachInfoSt ~= stKey then
        local infoStr = string.format("d=%.1f hp=%.2f st=%s", d, hpNow, stKey)
        BridgeMelee.publishFacade({ targetInfo = infoStr })
        approachInfoLast, approachInfoD, approachInfoHp, approachInfoSt = infoStr, dKey, hpKey, stKey
    end
    if walled and P.info ~= "target behind wall" then
        BridgeMelee.publishFacade({ info = "target behind wall" })
    end
    local aimLimit = (BridgeFight.aimBump ~= nil) and 3.0 or 2.5
    local aim = nil
    local aimReason = "weapon"
    if d <= aimLimit then
        aim = BridgeFight.aimBumpFor(item, true)
        if aim ~= nil then aimReason = nil end
    else
        aimReason = "far"
    end
    if aim ~= nil then
        BridgeMove.walkType = "Walk"
    else
        BridgeMove.walkType = (d > 3) and "Run" or "Walk"
    end
    pcall(BridgeMove.endFollowBump, body, "")
    pcall(BridgeMove.setCollide, body, true)
    if BridgeFight.vaultToward ~= nil then pcall(BridgeFight.vaultToward, body, t) end
    if d <= (range or 0) + ctx.approachStop then
        pcall(approachMove, body, t, walled)
    else
        pcall(goTowardTarget, body, t)
    end
    if aim ~= nil then
        BridgeFight.plantWalkAim(body, aim, d)
    else
        BridgeFight.clearAimBump(body, aimReason)
    end
    return true
end

local function sampleTarget(body, t, now)
    if t == nil then
        M.prevTX, M.prevTY, M.prevTick = nil, nil, nil
        return 0
    end
    local tx, ty = t:getX(), t:getY()
    local closing = 0
    if M.prevTX ~= nil and M.prevTY ~= nil and M.prevTick ~= nil and now > M.prevTick then
        local dt = now - M.prevTick
        if dt > 6 then dt = 6 end
        local bx, by = body:getX(), body:getY()
        local ux, uy = bx - tx, by - ty
        local ul = math.sqrt(ux * ux + uy * uy)
        if ul > 0.001 then
            ux, uy = ux / ul, uy / ul
            local toward = ((tx - M.prevTX) / dt) * ux + ((ty - M.prevTY) / dt) * uy
            if toward > 0 then closing = math.min(toward, 0.08) end
        end
    end
    M.prevTX, M.prevTY, M.prevTick = tx, ty, now
    return closing
end

local function retreatClear(body, gx, gy, gz)
    if body == nil or gx == nil or gy == nil then return false end
    local bx, by = body:getX(), body:getY()
    local dx, dy = gx - bx, gy - by
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.001 then return false end
    if not BridgeFight.footClear(body, gx, gy, gz) then return false end
    local probe = math.max(len, 0.85)
    local px, py = bx + dx / len * probe, by + dy / len * probe
    if not BridgeFight.footClear(body, px, py, gz) then return false end
    return true
end

local function clearRetreatPoint(body, red, t, mode, S)
    if body == nil or red == nil or t == nil then return nil end
    local bx, by = body:getX(), body:getY()
    local ax, ay = bx - t:getX(), by - t:getY()
    local al = math.sqrt(ax * ax + ay * ay)
    if al < 0.001 then
        if S ~= nil then ax, ay = S.pushX or 1, S.pushY or 0
        else ax, ay = 1, 0 end
        al = math.sqrt(ax * ax + ay * ay)
        if al < 0.001 then ax, ay, al = 1, 0, 1 end
    end
    ax, ay = ax / al, ay / al
    local base = math.atan2(ay, ax)
    local rx, ry = red:getX(), red:getY()
    local leash = BridgeFight.footLeash(mode)
    local probes = RETREAT_PROBES
    local angles = RETREAT_ANGLES
    local bestX, bestY, bestProbe, bestScore = nil, nil, nil, nil
    for pi = 1, #probes do
        local probe = probes[pi]
        for ai = 1, #angles do
            local a = base + angles[ai] * math.pi / 180
            local dx, dy = math.cos(a), math.sin(a)
            local px, py = BridgeFight.footPoint(body, dx, dy, probe)
            if px ~= nil then
                local lx, ly = px - rx, py - ry
                if lx * lx + ly * ly <= leash * leash then
                    local openN = 0
                    if BridgeMove ~= nil and BridgeMove.pointAt ~= nil and BridgeMove.lineClear ~= nil then
                        local pt = BridgeMove.pointAt(px, py, body:getZ())
                        for _, cd in ipairs(CARDINAL_DIRS) do
                            local okC, gotC = pcall(BridgeMove.lineClear, pt, px + cd[1] * 1.2, py + cd[2] * 1.2, body:getZ())
                            if okC and gotC == true then openN = openN + 1 end
                        end
                    end
                    local score = openN * 2.0 + probe - ai * 0.15
                    if bestScore == nil or score > bestScore then
                        bestX, bestY, bestProbe, bestScore = px, py, probe, score
                    end
                end
            end
        end
    end
    if bestX ~= nil then return bestX, bestY, bestProbe end
    return nil
end

local function nearestCloseEnemy(S, limit)
    if S == nil or S.enemies == nil then return nil end
    local best, bestD = nil, limit or 2.0
    for i = 1, #S.enemies do
        local e = S.enemies[i]
        if e.z ~= nil and e.danger == true and e.downed ~= true and e.dSelf ~= nil and e.dSelf < bestD then
            best, bestD = e.z, e.dSelf
        end
    end
    return best, bestD
end

function retreatTick(body, red, t, mode, S, range, d, now, ctx)
    ctx = ctx or BridgeMelee.reachContext(range)
    local deficit = ctx.standoff - d
    local want = math.max(RETREAT_MIN, math.min(RETREAT_CAP, deficit + RETREAT_EXTRA))
    local maxGap = ctx.gateGap
    local gz = body:getZ()
    local gx, gy, how = nil, nil, nil
    local forwardRoute = false
    if S ~= nil and (S.n or 0) >= 2 and BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function"
            and BridgeRoute ~= nil and type(BridgeRoute.openingWay) == "function" then
        local bsq = body:getCurrentSquare()
        local bK = -1
        if bsq ~= nil then pcall(function() bK = BridgeDoors.enclosureKey(bsq) end) end
        if bK ~= -1 then
            local ex, ey, ez = nil, nil, nil
            if BridgeRoute.state == nil or BridgeRoute.state.exitedBld ~= bK then
                local rk = -2
                local rsq = red:getCurrentSquare()
                if rsq ~= nil then pcall(function() rk = BridgeDoors.enclosureKey(rsq) end) end
                if rk ~= bK then
                    pcall(function()
                        ex, ey, ez = BridgeRoute.openingWay(body, red:getX(), red:getY(), red:getZ())
                    end)
                end
                if ex == nil and BridgeMove ~= nil and type(BridgeDoors.findOpening) == "function" then
                    local cur = BridgeMove.openingWay
                    if cur ~= nil and (cur.bld ~= bK or cur.far == nil or cur.interior) then cur = nil end
                    if cur == nil and bsq ~= nil then
                        local plan = nil
                        pcall(function()
                            plan = BridgeDoors.findOpening(BridgeDoors.buildingOf(bsq), math.floor(gz),
                                body:getX(), body:getY(), body:getX(), body:getY(), true, true,
                                BridgeMove.badDoors or nil)
                        end)
                        if plan ~= nil and plan.far ~= nil and plan.near ~= nil then
                            BridgeMove.openingWay = { x = plan.near:getX() + 0.5, y = plan.near:getY() + 0.5,
                                z = math.floor(gz), key = plan.key, bld = bK, obj = plan.obj, kind = plan.kind,
                                far = plan.far, near = plan.near, best = math.huge, bestAt = Bridge.time }
                            cur = BridgeMove.openingWay
                        end
                    end
                    if cur ~= nil and cur.far ~= nil then
                        pcall(function()
                            ex, ey, ez = BridgeRoute.openingWay(body, cur.far:getX() + 0.5, cur.far:getY() + 0.5, cur.far:getZ())
                        end)
                    end
                end
            end
            if ex ~= nil then
                gx, gy, gz, how = ex, ey, ez or gz, "exit"
            end
        elseif BridgeMove ~= nil and BridgeMove.openingWay ~= nil then
            BridgeMove.openingWay = nil
        end
    end
    if gx ~= nil and how == "exit" then
        local towardThreat = false
        if t ~= nil then
            local gdx, gdy = gx - body:getX(), gy - body:getY()
            local tdx, tdy = t:getX() - body:getX(), t:getY() - body:getY()
            towardThreat = (gdx * tdx + gdy * tdy) > 0
        end
        if towardThreat or not retreatClear(body, gx, gy, gz) then
            gx, gy, how = nil, nil, nil
        end
    end
    if gx == nil and d ~= nil and d > maxGap then
        if BridgeRoute ~= nil and BridgeRoute.state ~= nil and BridgeRoute.state.detour ~= nil then
            BridgeRoute.state.detour = nil
        end
        return false
    end
    if gx == nil then
        gx, gy, how = BridgeFight.resolveStepGoal(body, red, t, mode, S, {
            directThreat = t,
            step = want,
            gateThreat = t,
            maxGap = maxGap,
            fallbackT = t,
            sideRef = t,
            outRadius = want,
            outFit = function(px, py)
                if range ~= nil and t ~= nil then
                    local fx, fy = px - t:getX(), py - t:getY()
                    return fx * fx + fy * fy <= maxGap * maxGap
                end
                return true
            end,
        })
    end
    if gx ~= nil and how ~= "exit" and not retreatClear(body, gx, gy, gz) then
        gx, gy = clearRetreatPoint(body, red, t, mode, S)
        how = gx ~= nil and "around" or nil
    end
    if S ~= nil and (S.n or 0) >= 2 and (S.crowded == true or (S.pressN or 0) >= 1)
            and (M.fleeFails or 0) == 0
            and M.fleeGoalX == nil and BridgeMove ~= nil and type(BridgeMove.edgeBetween) == "function"
            and type(BridgeMove.vaultSafe) == "function" and type(BridgeMove.askClimb) == "function" then
        local cell = getCell()
        local cur = body:getCurrentSquare()
        if cell ~= nil and cur ~= nil then
            local cz = cur:getZ()
            local bx, by = body:getX(), body:getY()
            local best, bestGain = nil, nil
            for _, e in ipairs(CARDINAL_DIRS) do
                local nx, ny = cur:getX() + e[1], cur:getY() + e[2]
                local nextSq = cell:getGridSquare(nx, ny, cz)
                if nextSq ~= nil then
                    local edgeKind = nil
                    pcall(function() edgeKind = BridgeMove.edgeBetween(body, cur, nextSq) end)
                    if edgeKind == "fence" then
                        local tx, ty = nx + 0.5, ny + 0.5
                        local safe, beyond, free = false, false, false
                        pcall(function() safe = BridgeMove.vaultSafe(body, cur, nextSq) == true end)
                        pcall(function() beyond = BridgeMove.beyondEdge(cur, nextSq, tx, ty, 0) == true end)
                        pcall(function() free = nextSq:isFree(false) == true end)
                        if safe and beyond and free then
                            local gain = nil
                            local okZ = true
                            if S.enemies ~= nil then
                                for i = 1, #S.enemies do
                                    local en = S.enemies[i]
                                    local ez = en.z
                                    if ez ~= nil and en.kind == "standing" then
                                        local oldD = math.sqrt((ez:getX() - bx) ^ 2 + (ez:getY() - by) ^ 2)
                                        local newD = math.sqrt((ez:getX() - tx) ^ 2 + (ez:getY() - ty) ^ 2)
                                        local g2 = newD - oldD
                                        if g2 < 0.5 then okZ = false end
                                        if gain == nil or g2 < gain then gain = g2 end
                                    end
                                end
                            end
                            if okZ and gain ~= nil and (bestGain == nil or gain > bestGain) then
                                best = { x = tx, y = ty, z = cz, from = cur, to = nextSq }
                                bestGain = gain
                            end
                        end
                    end
                end
            end
            if best ~= nil then
                clearOwnedPose(body, false)
                pcall(function() BridgeMove.stopPath(body) end)
                pcall(function() body:faceLocationF(best.x, best.y) end)
                local okAsk = false
                pcall(function() okAsk = BridgeMove.askClimb(body, "fence", nil) == true end)
                if okAsk and BridgeMove.pendingClimb ~= nil then
                    local dir = nil
                    pcall(function()
                        if BridgeMove.stepDir ~= nil then dir = BridgeMove.stepDir(best.from, best.to) end
                    end)
                    if dir ~= nil then BridgeMove.pendingClimb.dir = dir end
                    M.fleeGoalX, M.fleeGoalY, M.fleeGoalZ = best.x, best.y, best.z
                    M.fleePathAt = now
                    M.fleePathX, M.fleePathY = body:getX(), body:getY()
                    BridgeFight.stepOwner = "melee"
                    BridgeFight.stepGoalX, BridgeFight.stepGoalY, BridgeFight.stepGoalZ = best.x, best.y, best.z
                    BridgeFight.stepTarget = t
                    BridgeFight.stepWhy = "escape"
                    BridgeFight.stepStart = now
                    BridgeFight.stepUntil = now + 120
                    BridgeMelee.publishFacade({ state = "step", info = string.format("escape fence %.1f", bestGain) })
                    setPhase("retreat_move", "fence escape")
                    log(string.format("escape fence start from=%d,%d to=%d,%d goal=%.1f,%.1f gain=%.2f body=%.2f,%.2f",
                        best.from:getX(), best.from:getY(), best.to:getX(), best.to:getY(),
                        best.x, best.y, bestGain, body:getX(), body:getY()))
                    pcall(function() BridgeMove.climbStep(body) end)
                    return true
                end
            end
        end
    end
    local routeOn = false
    local bxR, byR = body:getX(), body:getY()
    local RS = BridgeRoute ~= nil and BridgeRoute.state or nil
    local detR = RS ~= nil and RS.detour or nil
    local detActive = false
    if detR ~= nil and detR.x ~= nil and detR.y ~= nil and detR.expires ~= nil
            and now < detR.expires and math.abs((detR.z or gz) - gz) < 0.5 then
        detActive = true
    end
    if detActive then
        local gxR, gyR = detR.x, detR.y
        local rdx, rdy = gxR - bxR, gyR - byR
        local rd = math.sqrt(rdx * rdx + rdy * rdy)
        local okClear = false
        pcall(function() okClear = retreatClear(body, gxR, gyR, gz) == true end)
        local midOk = okClear
        if midOk then
            for _, frac in ipairs({ 0.35, 0.65 }) do
                local mx, my = bxR + rdx * frac, byR + rdy * frac
                local okM = false
                pcall(function() okM = BridgeFight.footClear(body, mx, my, gz) == true end)
                if not okM then midOk = false end
            end
        end
        if rd <= 0.45 then
            log(string.format("route exit arrived body=%.2f,%.2f goal=%.2f,%.2f", bxR, byR, gxR, gyR))
            if RS ~= nil then RS.detour = nil end
            detActive = false
        elseif midOk then
            gx, gy, how = gxR, gyR, "route"
            routeOn = true
            if BridgeFight.stepWhy == "route_forward" then forwardRoute = true end
        else
            local changedB = true
            if BridgeFight.stepGoalX ~= nil and BridgeFight.stepGoalY ~= nil then
                changedB = math.abs(BridgeFight.stepGoalX - gxR) > 0.5
                    or math.abs(BridgeFight.stepGoalY - gyR) > 0.5
            end
            if changedB then
                log(string.format("route exit replan reason=blocked body=%.2f,%.2f goal=%.2f,%.2f", bxR, byR, gxR, gyR))
            end
            if RS ~= nil then RS.detour = nil end
            detActive = false
        end
    end
    local weakStep = gx == nil
    if not weakStep and gx ~= nil and gy ~= nil then
        local wdx, wdy = gx - body:getX(), gy - body:getY()
        if wdx * wdx + wdy * wdy < 0.25 then weakStep = true end
    end
    local confined = false
    local bK0 = -1
    if BridgeDoors ~= nil and type(BridgeDoors.enclosureKey) == "function" then
        local bsqR = body:getCurrentSquare()
        if bsqR ~= nil then pcall(function() bK0 = BridgeDoors.enclosureKey(bsqR) end) end
    end
    if bK0 == -1 and BridgeMove ~= nil and type(BridgeMove.lineClear) == "function" and t ~= nil then
        local RAY = 3.6
        local okE, okW, okS, okN = false, false, false, false
        pcall(function() okE = BridgeMove.lineClear(body, bxR + RAY, byR, gz) == true end)
        pcall(function() okW = BridgeMove.lineClear(body, bxR - RAY, byR, gz) == true end)
        pcall(function() okS = BridgeMove.lineClear(body, bxR, byR + RAY, gz) == true end)
        pcall(function() okN = BridgeMove.lineClear(body, bxR, byR - RAY, gz) == true end)
        confined = ((not okE) or (not okW)) and ((not okS) or (not okN))
    end
    if not routeOn and not detActive and confined then
        if S ~= nil and (S.pressN or 0) >= 1
                and BridgeFight.escapePoint ~= nil
                and BridgeMove ~= nil and type(BridgeFight.footPoint) == "function" then
            local bestX, bestY, bestScore, bestMin, bestOpen, bestRad = nil, nil, nil, 0, 0, 0
            local rx0, ry0 = red:getX(), red:getY()
            local oldRedD = math.sqrt((bxR - rx0) ^ 2 + (byR - ry0) ^ 2)
            local cx0, cy0 = S.cx, S.cy
            local oldCrowdD = cx0 ~= nil and math.sqrt((bxR - cx0) ^ 2 + (byR - cy0) ^ 2) or 0
            local awx, awy, alen = 0, 0, 0
            if t ~= nil then
                awx, awy = bxR - t:getX(), byR - t:getY()
                alen = math.sqrt(awx * awx + awy * awy)
            end
            for ra = 0, 7 do
                local ang = ra * math.pi / 4
                local ux, uy = math.cos(ang), math.sin(ang)
                for ri = 1, 2 do
                    local rad = ri == 1 and 1.4 or 2.1
                    local cx, cy = BridgeFight.footPoint(body, ux, uy, rad)
                    if cx ~= nil then
                        local ddx, ddy = cx - bxR, cy - byR
                        local minE = 99
                        if S.enemies ~= nil then
                            for i = 1, #S.enemies do
                                local en = S.enemies[i]
                                if en.z ~= nil and en.danger == true and en.downed ~= true then
                                    local exx = en.x or en.z:getX()
                                    local eyy = en.y or en.z:getY()
                                    for _, fr in ipairs({ 0.5, 1.0 }) do
                                        local qx, qy = bxR + ddx * fr, byR + ddy * fr
                                        local de = math.sqrt((qx - exx) ^ 2 + (qy - eyy) ^ 2)
                                        if de < minE then minE = de end
                                    end
                                end
                            end
                        end
                        if minE >= 1.5 then
                            local openN = 0
                            if BridgeMove.pointAt ~= nil then
                                local pt = BridgeMove.pointAt(cx, cy, gz)
                        for _, cd in ipairs(CARDINAL_DIRS) do
                                    local okC, gotC = pcall(BridgeMove.lineClear, pt, cx + cd[1] * 1.2, cy + cd[2] * 1.2, gz)
                                    if okC and gotC == true then openN = openN + 1 end
                                end
                            end
                            if openN >= 3 then
                                local newRedD = math.sqrt((cx - rx0) ^ 2 + (cy - ry0) ^ 2)
                                local newCrowdD = cx0 ~= nil and math.sqrt((cx - cx0) ^ 2 + (cy - cy0) ^ 2) or 0
                                local sc = math.min(minE, 1.6) * 2.0 + openN * 0.35
                                    + (newCrowdD - oldCrowdD) * 0.45 + (oldRedD - newRedD) * 0.55 + rad * 0.08
                                if bestScore == nil or sc > bestScore then
                                    bestX, bestY, bestScore, bestMin, bestOpen, bestRad = cx, cy, sc, minE, openN, rad
                                end
                            end
                        end
                    end
                end
            end
            if bestX ~= nil then
                gx, gy, how = bestX, bestY, "route"
                routeOn = true
                if confined then forwardRoute = true end
                if RS ~= nil then
                    RS.detour = { x = bestX, y = bestY, z = gz, expires = now + 180 }
                end
                local changed = true
                if BridgeFight.stepGoalX ~= nil and BridgeFight.stepGoalY ~= nil then
                    changed = math.abs(BridgeFight.stepGoalX - bestX) > 0.5
                        or math.abs(BridgeFight.stepGoalY - bestY) > 0.5
                end
                if changed then
                    log(string.format("route exit start body=%.2f,%.2f goal=%.2f,%.2f rad=%.1f d=%.2f clear=%.2f open=%d press=%d n=%d",
                        bxR, byR, bestX, bestY, bestRad, d, bestMin, bestOpen, S.pressN or 0, S.n or 0))
                end
            end
        end
    end
    if gx == nil then
        if now >= (M.cooldownLogAt or 0) then
            M.cooldownLogAt = now + 60
            vlog(string.format("retreat blocked reason=no goal d=%.2f", d))
        end
        return false
    end
    if how == "route" and forwardRoute then
        clearOwnedPose(body, false)
        pcall(function() BridgeMove.endFollowBump(body, "") end)
        pcall(function() BridgeMove.setCollide(body, true) end)
        BridgeMove.walkType = "Walk"
        pcall(function() BridgeMove.goToward(body, gx, gy, gz, true) end)
        BridgeFight.stepOwner = "melee"
        BridgeFight.stepGoalX, BridgeFight.stepGoalY, BridgeFight.stepGoalZ = gx, gy, gz
        BridgeFight.stepTarget = t
        BridgeFight.stepWhy = "route_forward"
        BridgeFight.stepThreatX, BridgeFight.stepThreatY = t:getX(), t:getY()
        BridgeMelee.publishFacade({
            state = "step",
            info = string.format("step route %.1f", math.sqrt((gx - body:getX()) ^ 2 + (gy - body:getY()) ^ 2)),
        })
        setPhase("retreat_move", "route exit")
        return true
    end
    local bump = BridgeFight.footBump(body)
    local ok = BridgeMove.goStraight(body, gx, gy, gz, false,
        function(b, x, y, zzz) return BridgeFight.footClear(b, x, y, zzz) end, true)
    if not ok then
        pcall(function() BridgeMove.goToward(body, gx, gy, gz, true) end)
    end
    BridgeFight.setCombatPose(body, "melee_step", bump, true)
    local fx, fy = t:getX(), t:getY()
    local mdx, mdy = gx - body:getX(), gy - body:getY()
    local mlen = math.sqrt(mdx * mdx + mdy * mdy)
    if how ~= "exit" or mlen <= 0.001 then
        pcall(function() body:faceLocationF(fx, fy) end)
    else
        local faceX, faceY = body:getX() - mdx, body:getY() - mdy
        pcall(function() body:faceLocationF(faceX, faceY) end)
        if BridgeMove ~= nil and type(BridgeMove.pivotToward) == "function" then
            pcall(function() BridgeMove.pivotToward(body, faceX, faceY, 360) end)
        end
    end
    BridgeMove.walkType = "Walk"
    BridgeFight.stepOwner = "melee"
    BridgeFight.stepGoalX, BridgeFight.stepGoalY, BridgeFight.stepGoalZ = gx, gy, gz
    BridgeFight.stepTarget = t
    BridgeFight.stepWhy = how
    BridgeFight.stepThreatX, BridgeFight.stepThreatY = fx, fy
    BridgeMelee.publishFacade({
        state = "step",
        info = string.format("step %s %.1f", tostring(how), math.sqrt((gx - body:getX()) ^ 2 + (gy - body:getY()) ^ 2)),
    })
    setPhase("retreat_move", how == "route" and "route exit" or "standoff")
    return true
end

local SECOND_NODE = { AttackKnife = true, AttackKnifeFloor = true, AttackStomp = true, Attack1HFloor = true,
    Attack2HFloor = true, AttackS1Floor = true, AttackS1 = true, AttackS2 = true }

function BridgeMelee.beginSwing(body, t, opts)
    opts = opts or {}
    local now = Bridge.time or 0
    local anim = opts.anim
    local len = opts.len or 60
    local at = opts.at or 28
    pcall(function() BridgeMove.stopPath(body) end)
    clearOwnedPose(body, false)
    pcall(function()
        local st = body:getActionStateName()
        if st ~= "bumped" and st ~= "idle" then
            if opts.logState then vlog("swing from state " .. tostring(st) .. ": to idle first") end
            body:changeState(ZombieIdleState.instance())
        end
    end)
    pcall(function() body:faceLocationF(t:getX(), t:getY()) end)
    pcall(function() body:setVariable(HIT_VAR, false) end)
    pcall(function() body:setVariable("BumpAnimFinished", false) end)
    if opts.sound ~= nil then pcall(function() body:playSound(opts.sound) end) end
    if opts.voice ~= nil then pcall(function() BridgeSound.voiceAuto(body, opts.voice, 40) end) end
    BridgeMelee.setPose(body, anim, false)
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "look", { a = anim }) end)
    end
    M.phase = "swing"
    M.engaged = true
    M.suspendReason = nil
    M.swingWasBwd = opts.swingWasBwd == true
    M.swingStartX, M.swingStartY = body:getX(), body:getY()
    M.lastSwingNow = now
    M.hitAt = nil
    BridgeMelee.publishFacade({
        target = t,
        anim = anim,
        kind = opts.kind,
        state = "swing",
        swingStart = now,
        swingLen = len,
        attackAt = at,
        hit = false,
        swingStartX = M.swingStartX,
        swingStartY = M.swingStartY,
        info = opts.info,
        lastSwingAt = now,
        floorSwing = opts.floorSwing == true,
    })
    setPhase("swing", opts.reason)
    return true
end

function BridgeMelee.startShove(body, t, anim)
    if body == nil or t == nil then return false end
    anim = anim or "Shove"
    local now = Bridge.time or 0
    if not BridgeMelee.shoveReady(now) then
        log(string.format("shove blocked cooldown %.1f ticks", (M.pub.shoveReadyAt or 0) - now))
        return false
    end
    local len, at = BridgeFight.swingTiming(anim)
    local ok = BridgeMelee.beginSwing(body, t, {
        anim = anim,
        kind = "shove",
        len = len,
        at = at,
        info = "shove " .. tostring(len) .. "f",
        reason = "shove",
        sound = anim == "Shove" and "AttackShove" or nil,
        voice = "MeleeShove",
        floorSwing = false,
        swingWasBwd = false,
    })
    if not ok then return false end
    vlog(string.format("shove start len=%d anim=%s gap=%.2f", len, tostring(anim), dist(body, t)))
    return true
end

function BridgeMelee.gunShove(body, t)
    local SHOVE = BridgeFight.SHOVE or {}
    if SHOVE.ON ~= 1 then return false end
    if body == nil or t == nil then return false end
    if BridgeGunfight ~= nil and BridgeGunfight.gunShoveRetargetAt ~= nil then return false end
    if type(BridgeMelee.startShove) ~= "function" or type(BridgeMelee.shoveReady) ~= "function" then return false end
    if not BridgeMelee.shoveReady() then return false end
    local cls = BridgeFight.classifyTarget(t)
    if cls.kind ~= "standing" or not cls.shoveable then return false end
    local reach = BridgeFight.weaponReach(body)
    if dist(body, t) > reach.shoveGunReach then return false end
    if BridgeGunfight ~= nil then
        BridgeGunfight.target = nil
        BridgeGunfight.aimUntil = nil
        BridgeGunfight.nextShotAt = nil
        BridgeGunfight.plantRequired = false
        BridgeGunfight.moving = false
        BridgeGunfight.state = "idle"
        BridgeGunfight.gunShoveTarget = t
        BridgeGunfight.shovePreferred = t
    end
    local hand = nil
    pcall(function() hand = body:getPrimaryHandItem() end)
    local held = hand ~= nil and BridgeGunfight ~= nil and BridgeGunfight.gunItem ~= nil
        and hand == BridgeGunfight.gunItem
    local rifle = false
    if held and BridgeGunRules ~= nil then
        pcall(function() rifle = BridgeGunRules.kind(hand) ~= "Handgun" end)
    end
    local butt = BridgeFight.buttstrokeOn() and rifle
    local ok = BridgeMelee.startShove(body, t, butt and BridgeFight.BUTTSTROKE_ANIM or nil)
    if ok then
        if type(BridgeMelee.setGunShoveSwing) == "function" then BridgeMelee.setGunShoveSwing(true) end
        if BridgeGunfight ~= nil then
            BridgeGunfight.info = "shove"
            BridgeGunfight.gunShoveAt = Bridge.time
            BridgeGunfight.gunShoveRetargetAt = (Bridge.time or 0) + (BridgeFight.swingLen or 0)
            if Bridge.verbose and BridgeLog ~= nil and BridgeLog.on() then
                log(string.format("gun shove start d=%.2f retarget in %d", dist(body, t), BridgeFight.swingLen or 0))
            end
        end
    end
    return ok
end

local function swingTick(body, red, mode, S, now)
    BridgeWeapon.lastFight = now
    local P = M.pub
    local t = P.target
    if t ~= nil then pcall(function() body:faceLocationF(t:getX(), t:getY()) end) end
    sampleTarget(body, t, now)
    if M.lastSwingNow ~= nil and now - M.lastSwingNow > SWING_GAP_LOG then
        local gap = now - M.lastSwingNow
        local start = P.swingStart or now
        log(string.format("swing gap %d ticks age=%.2fs phase=%s state=%s",
            gap, (now - start) / 60, tostring(M.phase), tostring(P.state)))
        BridgeMelee.publishFacade({ swingStart = start + gap - 1 })
        P = M.pub
    end
    M.lastSwingNow = now
    local age = now - (P.swingStart or now)
    local swingLen = P.swingLen or 60
    local attackAt = P.attackAt or 28
    local mark = false
    pcall(function() mark = body:getVariableBoolean(HIT_VAR) end)
    if not P.hit and not mark and age >= attackAt then
        local playing = false
        pcall(function()
            playing = body:getActionStateName() == "bumped" and tostring(body:getBumpType()) == P.anim
        end)
        if not playing then
            local st = "?"
            pcall(function() st = tostring(body:getActionStateName()) .. "/" .. tostring(body:getBumpType()) end)
            vlog("swing without animation (" .. st .. "), swinging again")
            if P.kind == "shove" then
                local streak = (P.shoveStreak or 0) + 1
                local readyAt = now + (BridgeFight.SHOVE_COOLDOWN or 0)
                BridgeMelee.publishFacade({
                    shoveStreak = streak,
                    shoveReadyAt = readyAt,
                })
            end
            BridgeMelee.publishFacade({ state = "idle" })
            M.lastSwingNow = nil
            M.hitAt = nil
            setPhase("recover", "no anim")
            return true
        end
    end
    if not P.hit and (mark or age >= attackAt) then
        BridgeMelee.publishFacade({ hit = true })
        M.hitAt = now
        pcall(function() body:setVariable(HIT_VAR, false) end)
        vlog(string.format("hit moment: %s at %.2f s of the swing", mark and "animation mark" or "time (no mark)", age / 60))
        if P.kind == "shove" then
            local reach = BridgeFight.weaponReach(body)
            local res = nil
            local okR, r = pcall(function() return BridgeFight.shoveResolve(body, t, S, reach) end)
            if okR and type(r) == "table" then res = r end
            if res ~= nil then
                local streak = (P.shoveStreak or 0) + 1
                local remainder = math.max(0, (P.swingLen or 50) - (P.attackAt or 8))
                local readyAt = now + math.min(BridgeFight.SHOVE_COOLDOWN or 0, remainder)
                BridgeMelee.publishFacade({
                    shoveStreak = streak,
                    shoveReadyAt = readyAt,
                    info = string.format("shove %d%s", res.count or 0, res.crit and " KD" or ""),
                })
                vlog(string.format("shove: %d target(s) crit=%s (%.0f%%) streak=%d",
                    res.count or 0, tostring(res.crit), res.chance or 0, streak))
            end
        elseif t ~= nil and BridgeMelee.validTarget(t, body, red, mode) then
            local w = BridgeFight.weapon(body)
            local reach = BridgeFight.weaponReach(body, w)
            local cls = BridgeFight.classifyTarget(t)
            local ok, res, strengthXp = pcall(function() return BridgeFight.hitTarget(body, w, t, false, nil, reach, cls.kind) end)
            BridgeMelee.publishFacade({ info = ok and ("swing " .. tostring(res)) or ("hit error: " .. tostring(res)) })
            if not ok or res ~= "hit" then
                local st, crawl = "?", false
                pcall(function() st = tostring(t:getActionStateName()) crawl = t:isCrawling() end)
                vlog("swing " .. tostring(M.pub.info) .. " target state=" .. st .. " crawling=" .. tostring(crawl))
            else
                local extras = 0
                pcall(function() extras = BridgeFight.multiHit(body, w, t, reach, S) or 0 end)
                BridgeMelee.awardHitXP(body, w, (strengthXp == true) and (1 + extras) or 0)
            end
        else
            vlog("swing lost target before the hit")
        end
    end
    if M.pub.hit and BridgeMelee.playerFar(body, red, mode) then
        BridgeMelee.breakOff(body, "player far", "gave up mid-swing: player far", true)
        return false
    end
    if age >= swingLen and M.hitAt ~= now then
        local kind = M.pub.kind
        M.hitAt = nil
        M.lastSwingNow = nil
        BridgeMelee.publishFacade({
            gunShoveSwing = false,
            attackReadyAt = now + ((kind == "shove") and 0 or ATTACK_RECOVER),
        })
        if Bridge.verbose then
            local sx = M.swingStartX or body:getX()
            local sy = M.swingStartY or body:getY()
            local mx, my = body:getX() - sx, body:getY() - sy
            vlog(string.format("swing end %s dx=%.2f dy=%.2f dist=%.2f bump=%s hit=%s",
                tostring(M.pub.anim), mx, my, math.sqrt(mx * mx + my * my),
                tostring(body:getBumpType()), tostring(M.pub.hit)))
        end
        if M.swingWasBwd then
            local sx = M.swingStartX or body:getX()
            local sy = M.swingStartY or body:getY()
            local mx, my = body:getX() - sx, body:getY() - sy
            M.bwdLearned = math.sqrt(mx * mx + my * my)
        end
        M.swingWasBwd = false
        BridgeMelee.publishFacade({ state = "idle" })
        setPhase("recover", kind == "shove" and "shove" or "swing")
        return true
    end
    return true
end

function BridgeMelee.awardHitXP(body, item, strengthHits)
    if BridgeSkills == nil then return end
    if (strengthHits or 0) > 0 then
        pcall(function() BridgeSkills.add("Strength", strengthHits, "hit") end)
    end
    pcall(function()
        if BridgeSkills.categoryFor ~= nil then
            local cat = BridgeSkills.categoryFor(item)
            if cat ~= nil then
                BridgeSkills.add(cat, math.min((BridgeFight.lastRawDmg or 0) * 0.9, 3), "swing")
            end
        end
    end)
    pcall(function()
        if BridgeSkills.rollMaintenance ~= nil then
            local mxp = BridgeSkills.rollMaintenance(item)
            if mxp > 0 then BridgeSkills.add("Maintenance", mxp, "hit") end
        end
    end)
    pcall(function()
        local endur, warn = 1.0, 0.5
        pcall(function() endur = body:getStats():get(CharacterStat.ENDURANCE) end)
        pcall(function() warn = body:getStats():getEnduranceWarning() end)
        if endur > warn then BridgeSkills.add("Fitness", 1, "swing") end
    end)
end

local function startAttack(body, red, t, mode, item, range, d, S, now, closing)
    local cls = BridgeFight.classifyTarget(t)
    local prone = cls.floorAnim
    if BridgeFight.playerInArc(body, red, item) then pcall(function() BridgeCallout.inTheWay() end) end
    local crit, critChance, critMult = BridgeFight.critRoll(item)
    BridgeMelee.publishFacade({ swingCrit = crit, swingCritChance = critChance, swingCritMult = critMult, floorSwing = prone })
    local anims, swingSound = BridgeFight.attackAnims(item, prone, crit)
    local anim = anims[1 + ZombRand(#anims)]
    local curBump = nil
    pcall(function()
        if tostring(body:getActionStateName()) == "bumped" then curBump = tostring(body:getBumpType()) end
    end)
    local curBase = curBump
    if curBase ~= nil and string.sub(curBase, -3) == "Bwd" then curBase = string.sub(curBase, 1, #curBase - 3) end
    if curBase ~= nil and string.sub(curBase, 1, 3) == "NA_" then curBase = string.sub(curBase, 4) end
    if curBase ~= nil and (curBase == anim or curBase == anim .. "B") then
        if #anims > 1 then
            local others = {}
            for _, a in ipairs(anims) do if a ~= curBase then others[#others + 1] = a end end
            anim = others[1 + ZombRand(#others)]
        elseif SECOND_NODE[anim] and curBase == anim then
            anim = anim .. "B"
        end
    end
    if not prone and closing > 0 then
        local ctx = BridgeMelee.reachContext(range)
        local estLen = tonumber(M.pub.swingLen) or 60
        local projected = d - closing * estLen
        if projected < ctx.retreatGap then
            local back = BridgeFight.backAttackNode(anim)
            if back ~= nil then anim = back end
        end
    end
    local sfLen, sfAt, sfSpeed = BridgeFight.swingFrames(body, item, anim, crit)
    if sfSpeed ~= nil then pcall(function() body:setVariable("NotAloneCombatSpeed", sfSpeed) end) end
    if Bridge.verbose and S ~= nil and S.enemies ~= nil then
        local near = {}
        for i = 1, #S.enemies do
            local e = S.enemies[i]
            if e.z ~= nil and e.danger == true and e.downed ~= true and e.dSelf ~= nil and e.dSelf <= 1.6 then
                local st = "?"
                pcall(function() st = tostring(e.z:getActionStateName()) end)
                near[#near + 1] = string.format("%.2f:%s", e.dSelf, st)
            end
        end
        local tst = "?"
        pcall(function() tst = tostring(t:getActionStateName()) end)
        vlog(string.format("attack near states: %s target=%.2f:%s", table.concat(near, ","), d, tst))
    end
    local isBwd = string.sub(anim, -3) == "Bwd"
    local ok = BridgeMelee.beginSwing(body, t, {
        anim = anim,
        kind = "hit",
        len = sfLen,
        at = sfAt,
        info = "swing " .. anim .. " " .. tostring(sfLen) .. "f",
        reason = "attack",
        sound = swingSound,
        voice = "MeleeAttack",
        floorSwing = prone,
        swingWasBwd = isBwd,
        logState = true,
    })
    if not ok then return false end
    vlog(string.format("swing start %s kind=hit back=%s gap=%.2f len=%d since=%.2fs range=%.2f dt=%.3f",
        tostring(anim), tostring(isBwd), d, sfLen,
        M.pub.lastSwingAt and (now - M.pub.lastSwingAt) / 60 or -1,
        range or -1, Bridge.dt or 1))
    return true
end

function BridgeMelee.tick(body, red, mode, S)
    if body == nil or red == nil or BridgeFight == nil then return false end
    if type(BridgeFight.attackAnims) ~= "function" then return false end
    mode = mode or BridgeMelee.mode()
    if S == nil and BridgeFight.combatSnapshot ~= nil then S = BridgeFight.combatSnapshot(body, red) end
    local now = Bridge.time or 0
    local P = M.pub
    local modeName = BridgeFight.guardOnly and "bodyguard"
        or (BridgeData ~= nil and BridgeData.combatOf ~= nil and BridgeData.combatOf(Bridge.store) or "?")
    if M.phase == "swing" then return swingTick(body, red, mode, S, now) end

    if M.fleeGoalX ~= nil then
        local gx, gy, gz = M.fleeGoalX, M.fleeGoalY, M.fleeGoalZ
        local edgeKind = nil
        if BridgeMove ~= nil and type(BridgeMove.edgeOnLine) == "function" then
            pcall(function() edgeKind = BridgeMove.edgeOnLine(body, gx, gy, gz, 2) end)
        end
        if edgeKind ~= "fence" then
            M.fleeGoalX, M.fleeGoalY, M.fleeGoalZ = nil, nil, nil
            M.fleeFails = 1
            BridgeMelee.publishFacade({ state = "idle", info = "escape done" })
            log(string.format("escape done body=%.2f,%.2f goal=%.1f,%.1f", body:getX(), body:getY(), gx, gy))
            return true
        end
        if BridgeMove.pendingClimb ~= nil then
            pcall(function() BridgeMove.climbStep(body) end)
            return true
        end
        local asn = ""
        pcall(function() asn = tostring(body:getActionStateName()) end)
        if asn == "climbfence" then return true end
        if M.fleePathAt == nil then
            M.fleePathAt = now
            M.fleePathX, M.fleePathY = body:getX(), body:getY()
        elseif now - M.fleePathAt >= FLEE.STUCK then
            local moved = math.sqrt((body:getX() - (M.fleePathX or body:getX())) ^ 2
                + (body:getY() - (M.fleePathY or body:getY())) ^ 2)
            if moved < 0.4 then
                M.fleeGoalX, M.fleeGoalY, M.fleeGoalZ = nil, nil, nil
                M.fleeFails = 1
                BridgeMelee.publishFacade({ state = "idle", info = "escape stalled" })
                log(string.format("escape stalled moved=%.2f body=%.2f,%.2f goal=%.1f,%.1f",
                    moved, body:getX(), body:getY(), gx, gy))
                return true
            end
            M.fleePathAt = now
            M.fleePathX, M.fleePathY = body:getX(), body:getY()
        end
        if now >= (BridgeMove.climbUntil or 0) then
            M.fleeGoalX, M.fleeGoalY, M.fleeGoalZ = nil, nil, nil
            M.fleeFails = 1
            BridgeMelee.publishFacade({ state = "idle", info = "escape ended" })
            log(string.format("escape ended no climb body=%.2f,%.2f goal=%.1f,%.1f", body:getX(), body:getY(), gx, gy))
            return true
        end
        return true
    end

    local prev = P.target
    local prevValid = prev ~= nil and BridgeMelee.validTarget(prev, body, red, mode)
    local T = selectThreat(body, red, mode, S)
    if T == nil and prevValid and M.threat ~= nil and M.threat.z == prev then
        T = M.threat
    end
    if T == nil then
        M.threat = nil
        if prev ~= nil or M.phase ~= "idle" or meleeStepActive() then
            BridgeMelee.resetCombat(body, "no target", "none")
            BridgeFight.clearAimBump(body, "no target")
        else
            if M.engaged then
                setPhase("idle", "no target")
                log("suspend no target")
                M.engaged = false
                M.suspendReason = "no target"
            end
            BridgeFight.clearAimBump(body, "no target")
        end
        return false
    end

    M.threat = T
    local t = T.z
    local picked = prev ~= t
    if picked then
        if prev ~= nil then
            vlog(string.format("target switched: d=%.2f (dred %.1f -> %.1f)",
                T.d or 0, dist(prev, red), dist(t, red)))
        else
            pcall(function()
                local foreign = BridgeData.foreign(t)
                if foreign or Bridge.verbose then
                    local banditNpc, banditHostile = BridgeData.bandit(t)
                    local line = string.format("target picked: hp=%.2f d=%.1f dred=%.1f state=%s foreign=%s hostile=%s",
                        t:getHealth(), dist(t, body), dist(t, red), tostring(t:getActionStateName()), tostring(foreign),
                        banditNpc and ("bandit " .. tostring(banditHostile)) or tostring(foreign and BridgeData.alifeHostile(t) or "-"))
                    if foreign then log(line) else vlog(line) end
                end
            end)
        end
        BridgeMelee.publishFacade({ target = t, info = "target picked", approachEnterAt = now })
        if M.phase == "approach" then setPhase("idle", "switch") end
        M.approachStuck = 0
    end
    if M.prevTarget ~= t then
        M.prevTarget = t
        M.prevGap = nil
        M.prevTick = nil
        M.prevTX = nil
        M.prevTY = nil
    end

    local item = BridgeFight.weapon(body)
    local range = 1.0
    if type(item.getMaxRange) == "function" then
        local okRange, gotRange = pcall(item.getMaxRange, item)
        if okRange then range = gotRange end
    end
    local d = dist(body, t)
    local cls = BridgeFight.classifyTarget(t)
    local targetDowned = cls.kind == "downed"
    local closing = sampleTarget(body, t, now)
    local ctx = BridgeMelee.reachContext(range)

    if picked then
        pcall(function() BridgeCallout.engage(t) end)
        if BridgeFight.isUnarmed(item) then pcall(function() BridgeCallout.unarmed() end) end
    end
    if d > mode.approach then
        if M.phase ~= "idle" or meleeStepActive() then
            BridgeMelee.resetCombat(body, "too far", "target too far, waiting")
            BridgeFight.clearAimBump(body, "too far")
        else
            BridgeMelee.publishFacade({ state = "idle", info = "target too far, waiting" }, { "target" })
            BridgeFight.clearAimBump(body, "too far")
            if M.engaged then log("suspend too far") end
            M.engaged = false
            M.suspendReason = "too far"
        end
        return false
    end

    M.engaged = true
    M.suspendReason = nil
    local threatGap = ctx.retreatGap
    if not targetDowned and cls.kind == "crawler" and CRAWLER_DAMAGE_REACH + 0.05 > threatGap then
        threatGap = CRAWLER_DAMAGE_REACH + 0.05
    end
    local approachGate = range + ctx.attackGap
    if not targetDowned and threatGap > approachGate then approachGate = threatGap end
    local walled = d <= range + ctx.attackGap and BridgeFight.wallBetween(body, t)
    local routeHold = false
    if BridgeRoute ~= nil and BridgeRoute.state ~= nil then
        local rdet = BridgeRoute.state.detour
        if rdet ~= nil and rdet.x ~= nil and rdet.expires ~= nil and now < rdet.expires
                and math.abs((rdet.z or body:getZ()) - body:getZ()) < 0.5 then
            routeHold = true
        end
    end
    local underAttack = false
    if S ~= nil and S.enemies ~= nil then
        local bxT, byT = body:getX(), body:getY()
        for i = 1, #S.enemies do
            local en = S.enemies[i]
            local ez = en.z
            if ez ~= nil and en.danger == true and en.downed ~= true then
                local stz = ""
                local okSt, stNow = pcall(ez.getActionStateName, ez)
                if okSt then stz = tostring(stNow) end
                if stz == "attack" or stz == "staggerback" or (routeHold and stz == "lunge") then
                    local exx, eyy = en.x or ez:getX(), en.y or ez:getY()
                    local dd = math.sqrt((exx - bxT) ^ 2 + (eyy - byT) ^ 2)
                    local reachZ = ctx.retreatGap
                    if dd <= reachZ then underAttack = true end
                end
            end
        end
    end
    if d > approachGate or walled then
        if walled and underAttack then
            if retreatTick(body, red, t, mode, S, range, d, now, ctx) then return true end
        end
        local nearZ, nearD = nearestCloseEnemy(S, ctx.retreatGap + 0.6)
        if nearZ ~= nil and nearZ ~= t then
            if retreatTick(body, red, nearZ, mode, S, range, nearD, now, ctx) then return true end
        end
        if BridgeRoute ~= nil and BridgeRoute.state ~= nil then
            local rdet = BridgeRoute.state.detour
            if rdet ~= nil and rdet.x ~= nil and rdet.expires ~= nil and now < rdet.expires
                    and math.abs((rdet.z or body:getZ()) - body:getZ()) < 0.5 then
                if retreatTick(body, red, t, mode, S, range, d, now, ctx) then
                    local nd = BridgeRoute.state.detour
                    if nd ~= nil and nd.x ~= nil then return true end
                end
            end
        end
        if meleeStepActive() then
            clearOwnedPose(body, false)
        end
        return approachTick(body, red, t, mode, item, range, d, modeName, now, S, ctx)
    end

    local routeKeep = BridgeRoute ~= nil and BridgeRoute.state ~= nil and BridgeRoute.state.detour ~= nil
        and BridgeRoute.state.detour.x ~= nil and now < (BridgeRoute.state.detour.expires or 0)
        and math.abs((BridgeRoute.state.detour.z or body:getZ()) - body:getZ()) < 0.5

    if M.phase == "approach" then setPhase("hold", "close") end
    local crossing = false
    do
        local okSt, stNow = pcall(t.getActionStateName, t)
        if okSt then crossing = stNow == "climbfence" or stNow == "climbwindow" end
    end
    if crossing and d > range + ctx.attackGap then
        if not routeKeep then pcall(function() BridgeMove.stopPath(body) end) end
        BridgeMelee.publishFacade({ info = "target crossing edge" })
        return true
    end
    local ready = now >= (M.pub.attackReadyAt or 0)
    local selfDef = BridgeMeet ~= nil and type(BridgeMeet.selfDefense) == "function"
        and BridgeMeet.selfDefense() == true
    if selfDef then ctx = BridgeMelee.reachContext(range, true) end
    threatGap = ctx.retreatGap
    if not targetDowned and cls.kind == "crawler" and CRAWLER_DAMAGE_REACH + 0.05 > threatGap then
        threatGap = CRAWLER_DAMAGE_REACH + 0.05
    end

    local danger = T.danger == true and not targetDowned
    local backAttackOk = false
    if closing > 0 then
        local estLen = tonumber(M.pub.swingLen) or 60
        if d - closing * estLen < ctx.retreatGap then backAttackOk = true end
    end
    if picked and danger and d <= range + ctx.attackGap then
        if retreatTick(body, red, t, mode, S, range, d, now, ctx) then return true end
    end
    local pressing = danger and T.pressing == true
    local shoveable = danger and T.shoveable == true and T.npc ~= true
    local shoveBlocked = not BridgeMelee.shoveReady(now)
    local SHOVE = BridgeFight.SHOVE or {}
    local shoveBand = pressing and ctx.shoveCrowdRange or ctx.shoveTrigger
    local allowEmergency = pressing and d <= ctx.shoveCrowdRange
    local preferAttack = M.pub.kind == "shove" and ready and d <= range + ctx.attackGap
    local closeN = 0
    if S ~= nil and S.enemies ~= nil then
        for i = 1, #S.enemies do
            local e = S.enemies[i]
            if e.z ~= nil and e.danger == true and e.downed ~= true and e.dSelf ~= nil and e.dSelf <= 2.2 then
                closeN = closeN + 1
            end
        end
    end
    if danger and SHOVE.ON == 1 and not shoveBlocked and shoveable and not crossing
            and (ready or allowEmergency) and d <= shoveBand and d <= range
            and closeN <= 1 and not preferAttack then
        return BridgeMelee.startShove(body, t, nil)
    end

    local inShoveBand = danger and d <= shoveBand
    local cannotShove = danger and not shoveable
    local defend = (inShoveBand and (cannotShove or shoveBlocked or not ready))
        or (danger and not ready)
    local tooClose = danger and d < threatGap
    if not tooClose and not defend then
        local aimIdle = BridgeFight.aimBumpFor(item, false)
        if aimIdle ~= nil then
            pcall(function() body:faceLocationF(t:getX(), t:getY()) end)
            if not BridgeFight.actionBusy() then BridgeFight.plantAimBump(body, aimIdle, false, d) end
        else
            BridgeFight.clearAimBump(body, "weapon")
        end
    end

    local defended = false
    if defend then
        defended = true
        if retreatTick(body, red, t, mode, S, range, d, now, ctx) then return true end
    end
    if ready and d <= range + ctx.attackGap then
        clearOwnedPose(body, false)
        if M.phase == "retreat_move" then setPhase("hold", "standoff") end
        return startAttack(body, red, t, mode, item, range, d, S, now, closing)
    end

    if tooClose and not defended then
        if retreatTick(body, red, t, mode, S, range, d, now, ctx) then return true end
        if ready and (cls.floorAnim or backAttackOk) then
            clearOwnedPose(body, false)
            return startAttack(body, red, t, mode, item, range, d, S, now, closing)
        end
    end

    if not routeKeep then pcall(function() BridgeMove.stopPath(body) end) end
    clearOwnedPose(body, false)
    if M.phase == "retreat_move" then setPhase("hold", "standoff") end
    if M.phase ~= "recover" then setPhase("recover", "attack") end
    BridgeMelee.publishFacade({ state = "idle" })
    return true
end

local function logModeTransition(name, mode)
    if BridgeFight.loggedMode == name then return end
    BridgeFight.loggedMode = name
    log(string.format("combat mode: %s engageSelf=%.1f engageRed=%.1f targetMax=%.1f approach=%.1f leash=%.1f",
        tostring(name), mode.engageSelf or -1, mode.engageRed or -1, mode.targetMax or -1,
        mode.approach or -1, mode.leash or -1))
end

local function watchCrawlers(body, red)
    if not (Bridge.verbose and Bridge.every(60, 20)) then return end
    pcall(function()
        local S = BridgeFight.scan(body, red)
        if S == nil or S.enemies == nil then return end
        for i = 1, #S.enemies do
            local e = S.enemies[i]
            local z = e.z
            if z ~= nil and z ~= body and e.kind == "crawler" and e.dSelf < 4 then
                local stateName = "?"
                pcall(function() stateName = tostring(z:getActionStateName()) end)
                vlog(string.format("crawler d=%.2f dred=%.2f state=%s seen=%s target=%s fight=%s info=%s",
                    e.dSelf, e.dRed, stateName, tostring(BridgeFight.visible(z, red)),
                    tostring(BridgeFight.target == z), tostring(BridgeFight.state), tostring(BridgeFight.info)))
            end
        end
    end)
end

function BridgeMelee.update(body)
    if not BridgeFight.enabled then
        pcall(BridgeMelee.suspend, "disabled")
        BridgeFight.clearAimBump(body, "disabled")
        BridgeFight.rest(false)
        return false
    end
    local red = BridgeData.owner()
    if red == nil then
        pcall(BridgeMelee.suspend, "no owner")
        BridgeFight.clearAimBump(body, "no owner")
        return false
    end

    if BridgeFight.stepOwner == "gun" and BridgeFight.stepBump ~= nil
            and (BridgeFight.state ~= "step" or BridgeFight.FOOTWORK_ON ~= true) then
        pcall(BridgeFight.footEnd, body)
    end

    if BridgeData.combatOf(Bridge.store) == "backup" then
        pcall(BridgeFight.assistWindow, body, red)
    end

    local mode = BridgeMelee.mode()
    local modeName = BridgeFight.guardOnly and "bodyguard" or BridgeData.combatOf(Bridge.store)
    logModeTransition(modeName, mode)
    local S = nil
    if FLEE.ON and not mode.passive then
        S = BridgeFight.combatSnapshot(body, red)
        BridgeFight.pressN = S.pressN or 0
        BridgeFight.sectorN = S.sectorN or 0
        BridgeFight.opposite = S.opposite or 0
        BridgeFight.sectorNGun = S.sectorNGun or 0
        BridgeFight.oppositeGun = S.oppositeGun or 0
        BridgeFight.sectorNCrowd = S.sectorNCrowd or 0
        BridgeFight.oppositeCrowd = S.oppositeCrowd or 0
        local gunMode = BridgeGunfight ~= nil and BridgeGunfight.isAssigned ~= nil
            and BridgeGunfight.isAssigned(body) and BridgeGunfight.stance ~= "melee"
        local sectors = gunMode and (S.sectorNGun or 0) or (S.sectorN or 0)
        local needSectors = gunMode and FLEE.GUN_ENTER_SECTORS or FLEE.ENTER_SECTORS
        if M.pub.target == nil and M.threat == nil and needSectors > 2 then needSectors = 2 end
        local panic = gunMode and (S.g2 or 0) >= 2 and (S.pressN or 0) >= 2
        if not mode.passive then
            if M.pub.flee then
                pcall(BridgeMelee.suspend, "flee")
                BridgeFight.clearAimBump(body, "flee")
                return BridgeMelee.fleeTick(body, red, mode, S, gunMode)
            end
            local reloadFlee = BridgeGunfight ~= nil and BridgeGunfight.reloadFlee == true
            if not BridgeFight.gunShoveSwing and not reloadFlee
                    and Bridge.time >= (M.fleeUntil or 0)
                    and (panic or (sectors >= needSectors
                        and (S.pressN or 0) >= FLEE.ENTER_PRESS)) then
                return BridgeMelee.fleeStart(body, red, mode, S, gunMode, sectors, panic)
            end
        end
    end

    if BridgeAim ~= nil then
        BridgeAim.refresh(red)
        if BridgeAim.zone.on
            and (Bridge.mode ~= "follow"
                 or BridgeAim.inCone(body:getX(), body:getY(), body:getZ()))
            and BridgeAim.step(body, red) then
            pcall(BridgeMelee.suspend, "player aim")
            BridgeFight.clearAimBump(body, "player aim")
            return true
        end
    end
    local swinging = BridgeFight.state == "swing"
    if not swinging and BridgeGunfight ~= nil and BridgeGunfight.isAssigned ~= nil and BridgeGunfight.isAssigned(body) then
        local ok, busy = pcall(BridgeGunfight.update, body, S)
        if not ok then
            BridgeMelee.publishFacade({ info = "gun error: " .. tostring(busy) })
            Bridge.logError("gun", busy)
            BridgeFight.clearAimBump(body, "gun")
            return false
        end
        if busy == true then
            pcall(BridgeMelee.suspend, "gun")
            if BridgeFight.state ~= "step" then BridgeMelee.publishFacade({ state = "gun" }) end
            BridgeFight.clearAimBump(body, "gun")
            return true
        end
        if BridgeGunfight.canMelee ~= true and BridgeFight.state ~= "swing" then
            pcall(BridgeMelee.suspend, "gun")
            BridgeMelee.publishFacade({ state = "idle" })
            BridgeFight.clearAimBump(body, "gun")
            if BridgeFight.target == nil then BridgeFight.rest(false) end
            return false
        end
        if BridgeFight.state == "gun" then BridgeMelee.publishFacade({ state = "idle" }) end
    end
    watchCrawlers(body, red)

    if mode.passive then
        BridgeFight.handoffMelee(body, "passive", "none")
        BridgeFight.clearAimBump(body, "passive")
        BridgeFight.rest(false)
        return false
    end

    if BridgeFight.target == nil and BridgeFight.state ~= "swing" then BridgeFight.rest(false) end

    if BridgeMelee.playerFar(body, red, mode) and BridgeFight.state ~= "swing" then
        local gaveUpInfo = nil
        local callout = false
        if BridgeFight.target ~= nil then
            gaveUpInfo = "gave up: player far"
            callout = true
        end
        BridgeMelee.breakOff(body, "player far", gaveUpInfo, callout)
        BridgeFight.clearAimBump(body, "leash")
        return false
    end
    local t = BridgeFight.target

    local drawing = false
    if t ~= nil then
        pcall(BridgeWeapon.fight, body)
        local okDraw, drawNow = pcall(BridgeWeapon.busy)
        drawing = okDraw and drawNow == true
    end
    if drawing then
        local dt = BridgeFight.target
        if dt ~= nil then
            pcall(function() body:faceLocationF(dt:getX(), dt:getY()) end)
            local drawItem = BridgeFight.weapon(body)
            local drawAim = BridgeFight.aimBumpFor(drawItem, false)
            if drawAim ~= nil then
                if not BridgeFight.actionBusy() then BridgeFight.plantAimBump(body, drawAim, false, dist(body, dt)) end
            else
                BridgeFight.clearAimBump(body, "weapon")
            end
            BridgeMelee.publishFacade({ info = "drawing weapon" })
        else
            BridgeFight.clearAimBump(body, "weapon")
        end
        pcall(BridgeMelee.suspend, "drawing")
        return true
    end
    local okM, active = pcall(BridgeMelee.tick, body, red, mode, S)
    if not okM then
        BridgeMelee.publishFacade({ info = "melee error: " .. tostring(active) })
        if Bridge.logError ~= nil then Bridge.logError("melee", active) end
        return false
    end
    return active == true
end

if BridgeFight ~= nil then BridgeFight.blacklist = BridgeMelee.blacklist end
BridgeMelee.publishFacade()

log("loaded")
