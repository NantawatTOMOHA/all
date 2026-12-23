Bridge = Bridge or {}
local CFG = Bridge.CFG
local log = Bridge.log
local vlog = Bridge.vlog
local warn = Bridge.warn
local split = Bridge.split
local decode = Bridge.decode
local dist2d = Bridge.dist2d
local ownerNearBody = Bridge.ownerNearBody
local tail = Bridge.tail
local isFragment = Bridge.isFragment
local sigOf = Bridge.sigOf
local perfAge = Bridge.perfAge
local bodyCacheOn = Bridge.bodyCacheOn
local zombieBodyVar = Bridge.zombieBodyVar
local zombieOutfitId = Bridge.zombieOutfitId
local aliveUncached = Bridge.aliveUncached
local engineState = Bridge.engineState
local traceState = Bridge.traceState
local handProbe = Bridge.handProbe
local probeT = Bridge.probeT
local probeAdd = Bridge.probeAdd
local setWant = Bridge.setWant
local outfitStore = Bridge.outfitStore
local checkInventoryWarning = Bridge.checkInventoryWarning
local updatePlayerBody = Bridge.updatePlayerBody
local carTick = Bridge.carTick
local driveTick = Bridge.driveTick
local healthBuffer = Bridge.healthBuffer
local applyOnce = Bridge.applyOnce
local bodyKilled = Bridge.bodyKilled
local humanize = Bridge.humanize
local release = Bridge.release
local reusedBody = Bridge.reusedBody
local function herOutfit(...) return Bridge.herOutfit(...) end
local function visualCount(...) return Bridge.visualCount(...) end
local function wornCount(...) return Bridge.wornCount(...) end
local snapshotMemoTick, snapshotMemoBody, snapshotMemoList = nil, nil, nil
local SHOVE_CONTACT = 0.5
local SHOVE_CONTACT_FAST = 0.8
local SHOVE_APPROACH = 0.3

local function lookShare(body)
    if not Bridge.mp then return end
    local b = ""
    pcall(function() b = tostring(body:getBumpType()) end)
    if b == Bridge.lookSent then return end
    Bridge.lookSent = b
    if CFG.LOOK.ONCE[b] then pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "look", { a = b }) end) end
end

Bridge.lookShare = lookShare

local function readAlifeMarks(body)
    local keys = {}
    local data = body:getModData()
    if type(data) == "table" then
        for k in pairs(data) do
            if string.find(tostring(k), "ALife", 1, true) ~= nil then keys[#keys + 1] = tostring(k) end
        end
    end
    table.sort(keys)
    local text = table.concat(keys, ",")
    if text ~= (Bridge.alifeMarks or "") then
        vlog("alife marks on body: [" .. text .. "] state=" .. tostring(body:getActionStateName()))
        Bridge.alifeMarks = text
    end
end

local function clearBodyFlags(body)
    if body:isBecomeCrawler() then body:setBecomeCrawler(false) end
    if body:isCrawling() then
        body:setCrawler(false)
        body:setCanWalk(true)
    end
    if body:isFakeDead() then body:setFakeDead(false) end
end

local function fixBodyOutfit(body)
    local fixed = nil
    if not body:isPersistentOutfitInit() then
        body:setPersistentOutfitID(body:getPersistentOutfitID(), true)
        fixed = "outfit init"
    end
    if body:shouldDressInRandomOutfit() then
        body:setDressInRandomOutfit(false)
        fixed = (fixed and (fixed .. ", ") or "") .. "random outfit"
    end
    if fixed ~= nil and Bridge.time - (Bridge.outfitFixLogAt or -99999) >= 600 then
        Bridge.outfitFixLogAt = Bridge.time
        log("her body was set to be re-dressed (" .. fixed .. "), kept hers: another mod?")
    end
end

local function clearBodyEat(body)
    body:setBodyToEat(nil)
    if body:getEatBodyTarget() ~= nil then body:setEatBodyTarget(nil, false) end
end

local function clearForceFakeDead(body)
    if body:isForceFakeDead() then body:setForceFakeDead(false) end
end

local function readBodySkin(body)
    return body:getHumanVisual():getSkinTexture()
end

local function refreshWornModel(body)
    BridgeInventory.applyWorn(body)
    body:resetModelNextFrame()
    body:resetModel()
    Bridge.reassertHair(body)
end

local function snapshotBody(body)
    local tick = Bridge.tick or 0
    if snapshotMemoTick == tick and snapshotMemoBody == body and snapshotMemoList ~= nil then
        return snapshotMemoList
    end
    local list = BridgeInventory.snapshot(body)
    snapshotMemoTick, snapshotMemoBody, snapshotMemoList = tick, body, list
    return list
end

Bridge.snapshotBodyFor = snapshotBody

local function armedIdleBlocked(body, red)
    if Bridge.pose ~= nil then return true end
    if BridgeMove.pathing or BridgeMove.moving or BridgeMove.steering or BridgeMove.redMoving then return true end
    if BridgeTask ~= nil and BridgeTask.active == true then return true end
    if BridgeHeal ~= nil and (BridgeHeal.active == true or BridgeHeal.current ~= nil) then return true end
    if BridgeWash ~= nil and BridgeWash.busy ~= nil and BridgeWash.busy() then return true end
    if BridgeInventory ~= nil and BridgeInventory.gestures ~= nil and BridgeInventory.gestures[1] ~= nil then return true end
    if BridgeCar ~= nil and BridgeCar.state ~= "idle" then return true end
    if BridgeFastForward ~= nil and BridgeFastForward.active() then return true end
    if BridgeWeapon.move ~= nil or BridgeWeapon.busy() then return true end
    if BridgeFight ~= nil and (BridgeFight.state ~= "idle" or BridgeFight.target ~= nil) then return true end
    if BridgeGunfight ~= nil then
        if BridgeGunfight.state ~= "idle" or BridgeGunfight.reloadStage ~= nil
            or BridgeGunfight.magCareStage ~= nil or BridgeGunfight.ammoItem ~= nil
            or BridgeGunfight.pendingShot ~= nil or Bridge.time < (BridgeGunfight.fireUntil or 0) then
            return true
        end
    end
    if red ~= nil then
        local aiming, attacking, car = false, false, nil
        pcall(function() aiming = red:isAiming() == true end)
        pcall(function() attacking = red:isAttacking() == true end)
        pcall(function() car = red:getVehicle() end)
        if aiming or attacking or car ~= nil then return true end
    end
    local car = nil
    pcall(function() car = body:getVehicle() end)
    if car ~= nil then return true end
    return false
end

local function armedIdleReady(body, kind)
    local red = BridgeData.owner()
    local now = Bridge.time
    local lastCombat = math.max(BridgeWeapon.lastFight or -1e9,
        BridgeFight ~= nil and BridgeFight.playerFightUntil or 0)
    if now - lastCombat < CFG.ARMED.CALM then
        Bridge.armedIdleSince = now
        return false
    end
    if armedIdleBlocked(body, red) then
        Bridge.armedIdleSince = now
        return false
    end
    if now - (Bridge.armedIdleSince or now) < CFG.ARMED.STILL then return false end
    if now < (Bridge.nextArmedIdleAnim or 0) then return false end
    return true
end

Bridge.armedIdleReady = armedIdleReady

function Bridge.probeFlush()
    if not Bridge.probe then return end
    local acc, cnt = Bridge.probeAcc, Bridge.probeCnt
    local keys = {}
    for k in pairs(acc) do keys[#keys + 1] = k end
    if #keys == 0 then return end
    table.sort(keys)
    local parts = {}
    for i = 1, #keys do
        local k = keys[i]
        parts[#parts + 1] = string.format("%s=%.1f/%d", k, acc[k], cnt[k] or 0)
    end
    Bridge.probeAcc, Bridge.probeCnt = {}, {}
    log("probe " .. table.concat(parts, " "))
end

local function bodyGestureGuard(b)
    BridgeInventory.gestureGuard(b)
end

local function readPlayerMoving(r)
    return r:isPlayerMoving()
end

local function bodyShoved(r, b)
    local rx, ry = r:getX() - b:getX(), r:getY() - b:getY()
    local d2 = rx * rx + ry * ry
    local fast = false
    pcall(function() fast = r:isRunning() == true or r:isSprinting() == true end)
    local sh = d2 < 1.3 * 1.3 and fast
    local moving = false
    pcall(function() moving = r:isPlayerMoving() == true end)
    if not sh and d2 < 0.9 * 0.9 and moving then sh = true end

    local contact = false
    local d = math.sqrt(d2)
    if (moving or fast) and d <= (fast and SHOVE_CONTACT_FAST or SHOVE_CONTACT) then
        contact = true
        local fx, fy = BridgeMove ~= nil and (BridgeMove.redVx or 0) or 0,
                       BridgeMove ~= nil and (BridgeMove.redVy or 0) or 0
        local vl = math.sqrt(fx * fx + fy * fy)
        if d > 0.01 and vl > 0.01 then
            local dot = (fx * (b:getX() - r:getX()) + fy * (b:getY() - r:getY())) / (vl * d)
            contact = dot > SHOVE_APPROACH
        end
    end
    return sh, contact
end

local function bodyHoldPos(b, hx, hy)
    b:setX(hx)
    b:setY(hy)
    b:setLastX(hx)
    b:setLastY(hy)
end

local function bodyCarUpdate(b)
    return BridgeCar.update(b)
end

local function readAsleep(r)
    return r ~= nil and r:isAsleep()
end

local function bodyFightUpdate(b)
    return BridgeFight.update(b)
end

local function bodyGestureTick(b)
    return BridgeInventory.gestureTick(b)
end

local function bodyWeaponBusy()
    return BridgeWeapon.busy()
end

local function bodyClearPath(b)
    local pf = b:getPathFindBehavior2()
    pf:cancel()
    pf:reset()
    b:setPath2(nil)
end

local function readIdleKind(b)
    return BridgeWeapon.idleKind(b)
end

local function idleAnimTick(body, moving, asn, bump)
    local kind = "none"
    local okKind, k = pcall(readIdleKind, body)
    if okKind then kind = k end
    local idleReady = Bridge.pose == nil and (asn == "idle" or bump == "Stand")
        and not (BridgeFastForward ~= nil and BridgeFastForward.active())

    if not moving and idleReady then
        if (Bridge.time - Bridge.idleSince) > 600 and Bridge.time >= Bridge.nextIdleAnim then
            if kind == "none" then
                local out = false
                pcall(function() out = BridgeWeapon.isOut(body) end)
                if not out then
                    local anims = CFG.ARMED.IDLE.none
                    local pick = anims[1 + ZombRand(#anims)]
                    pcall(function() body:setBumpType(pick) end)
                    log(string.format("idle start %s kind=none t=%d", pick, Bridge.tick))
                end
            end
            Bridge.nextIdleAnim = Bridge.time + 900 + ZombRand(900)
        end
        if kind == "none" then
            Bridge.armedIdleSince = Bridge.time
        elseif armedIdleReady(body, kind) then
            local pool = CFG.ARMED.IDLE[kind]
            if pool ~= nil then
                local pick = pool[1 + ZombRand(#pool)]
                pcall(function() body:setBumpType(pick) end)
                log(string.format("idle start %s kind=%s t=%d", pick, tostring(kind), Bridge.tick))
                Bridge.nextArmedIdleAnim = Bridge.time + CFG.ARMED.COOLDOWN + ZombRand(CFG.ARMED.COOLDOWN_RAND)
            end
        end
    elseif not moving then
        Bridge.armedIdleSince = Bridge.time
    end
end

local function updateZombieBody(body)
    if BridgeGore ~= nil then pcall(BridgeGore.guard, body) end
    Bridge.zombieTicks = Bridge.zombieTicks + 1
    local red = BridgeData.owner()
    local g0 = probeT()
    Bridge.keepHidden(body)

    local okGuard, errGuard = true, nil
    if Bridge.wornKeepBody ~= body or Bridge.zombieTicks % CFG.OUTFIT_EVERY == 0 then
        okGuard, errGuard = pcall(Bridge.guardOutfit, body)
    end
    if not okGuard then warn("guardOutfit failed: " .. tostring(errGuard)) end


    if not Bridge.mp and not Bridge.mortal and Bridge.zombieTicks % CFG.HEALTH.EVERY == 5 then
        pcall(Bridge.keepHealth, body)
    end
    lookShare(body)
    probeAdd("guard", g0, probeT())

    if BridgeHorse ~= nil and not BridgeHorse.softDisabled and type(BridgeHorse.frame) == "function" and BridgeHorse.frame(body) then
        if BridgeVoice ~= nil and type(BridgeVoice.ensure) == "function" then pcall(BridgeVoice.ensure, body) end
        return
    end

    pcall(bodyGestureGuard, body)
    handProbe(body, "frame start")

    if Bridge.verbose and Bridge.every(60, 40) then
        pcall(readAlifeMarks, body)
    end
    traceState(body)

    applyOnce("shootable", function() body:setShootable(false) end)

    pcall(clearBodyFlags, body)
    local hr = Bridge.hitRestore
    if hr ~= nil then
        Bridge.hitRestore = nil
        if hr.z == body and (Bridge.tick - hr.tick) <= 3 then
            pcall(function()
                if not body:isOnKillDone() and not body:isDead() and body:getHealth() < hr.hp then
                    body:setHealth(hr.hp)
                    log("body health restored after player hit")
                end
            end)
        end
    end
    pcall(body.setUseless, body, true)



    local okTeeth, hasTeeth = pcall(body.isNoTeeth, body)
    if okTeeth and not hasTeeth then pcall(body.setNoTeeth, body, true) end




    pcall(fixBodyOutfit, body)
    body:setTarget(nil)
    pcall(body.setVariable, body, "NoLungeTarget", true)




    pcall(clearBodyEat, body)

    if not Bridge.mortal then applyOnce("avoidDamage", function() body:setAvoidDamage(true) end) end
    Bridge.noFire(body)


    if Bridge.hitClean ~= nil and not Bridge.mortal then
        local age = Bridge.tick - Bridge.hitClean.tick


        if age <= 60 then
            Bridge.clearHitMarks(body)
            if age == 3 or age == 20 or age == 60 then
                pcall(body.resetModelNextFrame, body)
                pcall(BridgeInventory.redress, body)
            end
        else
            Bridge.hitClean = nil
        end
    end



    pcall(clearForceFakeDead, body)
    if Bridge.zombieTicks % 15 == 0 then Bridge.weaponVar(body) end
    do
        local sneak = false
        if Bridge.follow == true and red ~= nil then
            local okSneak, sn = pcall(red.isSneaking, red)
            if okSneak then sneak = sn end
        end
        Bridge.sneakVar(body, sneak == true)
        pcall(Bridge.sneakTrace, body, red, sneak == true)
    end
    local walk = BridgeMove.walkType
    local walkDist = nil
    if red ~= nil then walkDist = dist2d(body, red) end
    if walk == "Run" and type(BridgeMove.exhaustionRunBlocked) == "function"
            and BridgeMove.exhaustionRunBlocked(walkDist, Bridge.follow == true) then
        walk = "Walk"
    end
    body:setWalkType(walk)
    if walk ~= Bridge.walkTypeSet then


        Bridge.walkTypeSet = walk
        pcall(body.setSpeedTypeFromWalkType, body)
        pcall(body.setVariable, body, "WalkSpeed", (walk == "SlowWalk") and 0.75 or 1.0)
    end
    body:setSpeedMod((BridgeMove.moving and Bridge.follow) and BridgeMove.speed or 1)


    if BridgeMove.tallFence then
        local bump, asn0 = "", ""
        local okBump0, bumpRaw = pcall(body.getBumpType, body)
        if okBump0 then bump = tostring(bumpRaw) end
        local okAsn0, asnRaw = pcall(body.getActionStateName, body)
        if okAsn0 then asn0 = tostring(asnRaw) end
        if bump ~= "ClimbFenceTall" and asn0 ~= "climbfence" then
            pcall(body.setCollidable, body, true)
            BridgeMove.tallFence = false
        end
    end




    if Bridge.hiddenSince ~= nil and not (BridgeCar ~= nil and BridgeCar.holdHidden()) then
        local age = Bridge.tick - Bridge.hiddenSince
        local okReady, ready, why = pcall(Bridge.showReady, body)
        if not okReady then ready, why = age >= 90, "showReady failed: " .. tostring(ready) end
        if ready then
            Bridge.hideBody(body, false)
            Bridge.hiddenSince = nil
            log("body revealed after " .. tostring(age) .. " ticks, " .. tostring(why))
            if Bridge.greetOnReveal then
                Bridge.greetOnReveal = nil
                if why == "dressed" then
                    Bridge.speakGraceUntil = 0
                    Bridge.speak("Hello")
                    Bridge.noteSpawned()
                else
                    log("greet skipped: " .. tostring(why))
                end
            end
        end
    end
    local footBump = nil
    local okFootBump, footBumpRaw = pcall(body.getBumpType, body)
    if okFootBump then footBump = tostring(footBumpRaw) end
    local followBack = BridgeMove ~= nil and BridgeMove.backActive == true
    local meleeBump = BridgeMelee ~= nil and type(BridgeMelee.ownsBump) == "function"
        and BridgeMelee.ownsBump() == true
    if not followBack and not meleeBump then
        pcall(body.setAnimatingBackwards, body, false)
    end
    pcall(BridgeVoice.applyPrefix, body)
    if Bridge.zombieTicks % CFG.VOICE_EVERY == 3 then pcall(BridgeVoice.suppress, body) end



    if Bridge.zombieTicks % 5 == 2 then
        local fewer = false
        local okV, v = pcall(visualCount, body)
        local okW, w = pcall(wornCount, body)
        if okV and okW and v ~= nil and w ~= nil then fewer = v < w end
        if fewer then
            local okFell, fell = pcall(BridgeInventory.dropFallen, body)
            if okFell and fell ~= nil and #fell > 0 then
                Bridge.wornSeen = nil
            elseif not okFell then
                warn("dropFallen failed: " .. tostring(fell))
            end
        end
    end




    local okMB, mb = pcall(BridgeInventory.modelBusy, body)
    local modelBusy = okMB and mb == true
    if Bridge.time < BridgeInventory.redressUntil and Bridge.zombieTicks % 30 == 0 and not modelBusy then
        pcall(refreshWornModel, body)
    end




    local itemsDirtyDue = Bridge.itemsDirty == true
        and (Bridge.time - (Bridge.itemsDirtyAt or 0)) >= CFG.ITEMS_DIRTY_DEBOUNCE
    local i0 = probeT()
    if Bridge.zombieTicks % 30 == 15 or itemsDirtyDue then
        local ok, now = pcall(BridgeInventory.wornList, body)


        local lost = false
        local okVa, va = pcall(visualCount, body)
        local okWa, wa = pcall(wornCount, body)
        if okVa and okWa and va ~= nil and wa ~= nil then lost = va < wa end
        if lost and not modelBusy then Bridge.wornSeen = nil end
        if ok and now ~= Bridge.wornSeen and not modelBusy then
            Bridge.wornSeen = now
            pcall(refreshWornModel, body)
        end


        handProbe(body, "before dropGone")
        local okGone, gone = pcall(BridgeInventory.dropGone, body)
        handProbe(body, "dropGone")
        if okGone and gone and not modelBusy then
            pcall(refreshWornModel, body)
        end





        local zt = Bridge.zombieTicks or 0
        local fullDue = (zt - (Bridge.snapshotFullAt or 0)) >= 300
        if fullDue then Bridge.snapshotFullAt = zt end
        local seq = Bridge.itemsChangedSeq or 0
        local changed = seq ~= (Bridge.snapshotSeq or -1)
        local transferActive = BridgeTask ~= nil and BridgeTask.active == true
            and (BridgeTask.kind == "deposit" or BridgeTask.kind == "lootArea")
        local transferSnap = false
        if transferActive then
            Bridge.transferSnapPending = true
        elseif Bridge.transferSnapPending == true then
            Bridge.transferSnapPending = nil
            transferSnap = true
        end
        local showering = BridgeTask ~= nil and BridgeTask.active == true and (BridgeTask.kind == "shower" or BridgeTask.kind == "bath")
        local transferBusy = type(BridgeInventory.herTransferBusy) == "function" and BridgeInventory.herTransferBusy()
        local busy = showering or transferBusy
        local wantSnap = transferSnap or itemsDirtyDue or changed or fullDue
        if transferActive then wantSnap = false end
        local okSnap, list = nil, nil
        if wantSnap then
            Bridge.itemsDirty = nil
            Bridge.itemsDirtyAt = nil
            if busy then
                Bridge.transferSnapPending = true
            else
                okSnap, list = pcall(snapshotBody, body)
            end
        end
        if okSnap then
            Bridge.snapshotSeq = seq
            local sign = BridgeItems.signature(list)
            if sign ~= Bridge.itemsSign then
                Bridge.itemsSign = sign
                Bridge.saveOutfit(BridgeInventory.encode(list))






            elseif (Bridge.time - (Bridge.itemsSavedTick or 0)) > (Bridge.mp and 3600 or 300)
                    or (Bridge.itemsSpentAt ~= nil and Bridge.time - Bridge.itemsSpentAt > 600) then
                local stale = (Bridge.time - (Bridge.itemsSavedTick or 0)) > (Bridge.mp and 3600 or 300)
                local spent = (Bridge.itemsSpentAt ~= nil and Bridge.time - Bridge.itemsSpentAt > 600)
                local checked = (Bridge.time - (Bridge.itemsCheckedTick or 0)) >= (Bridge.mp and 3600 or 300)
                if spent or (stale and checked) then
                    Bridge.itemsCheckedTick = Bridge.time
                    vlog("snapshot full check: stale=" .. tostring(stale) .. " spent=" .. tostring(spent))
                    local full = BridgeInventory.encode(list)

                    if full ~= Bridge.itemsSeen then Bridge.saveOutfit(full) else Bridge.itemsSpentAt = nil end
                end
            end
        end
    end
    probeAdd("inv", i0, probeT())



    do
        local px, py = body:getX(), body:getY()
        if Bridge.enginePosX ~= nil then
            local dx = px - Bridge.enginePosX
            local dy = py - Bridge.enginePosY
            local step = math.sqrt(dx * dx + dy * dy)
            if step < 1 and not BridgeMove.pathing and not BridgeMove.moving then
                Bridge.engineAcc = Bridge.engineAcc + step
            end
        end
        Bridge.enginePosX = px
        Bridge.enginePosY = py
    end




    if body:getVehicle() ~= nil then
        Bridge.holdPos = nil
        BridgeMove.pathing = false
        BridgeMove.moving = false
        pcall(function()
            local pf = body:getPathFindBehavior2()
            pf:cancel()
            pf:reset()
            body:setPath2(nil)
        end)
        pcall(function()
            local st = body:getActionStateName()
            if st == "walktoward" or st == "pathfind" then body:changeState(ZombieIdleState.instance()) end
        end)
        body:clearAggroList()



        BridgeMove.obstacle = "car: " .. tostring(BridgeMove.exitCar(body))
        return
    end

    local asn = body:getActionStateName()
    if asn == "turnalerted" or asn == "lunge" or asn == "lunge-network" or asn == "attack" or asn == "attack-network"
        or asn == "thump" or asn == "face-target" or asn == "eatbody" or asn == "getdown" or asn == "fakedead" then




        Bridge.quenched = (Bridge.quenched or 0) + 1
        if Bridge.verbose and Bridge.time - (Bridge.quenchLog or -9999) >= 120 then
            pcall(function()
                local r = red
                local dx, dy = body:getX() - r:getX(), body:getY() - r:getY()
                log(string.format("engine state quenched: %s x%d d=%.2f bump=%s", tostring(asn), Bridge.quenched,
                    math.sqrt(dx * dx + dy * dy), tostring(body:getBumpType())))
            end)
            Bridge.quenched = 0
            Bridge.quenchLog = Bridge.time
        end
        pcall(function() body:changeState(ZombieIdleState.instance()) end)
        body:clearAggroList()
        return
    end

    local fallen = asn ~= nil and (string.sub(asn, 1, 8) == "onground" or string.sub(asn, 1, 8) == "falldown"
        or string.sub(asn, 1, 11) == "staggerback" or string.sub(asn, 1, 11) == "hitreaction"
        or string.sub(asn, 1, 11) == "knockeddown" or string.sub(asn, 1, 5) == "getup")
    if asn ~= Bridge.lastAsn and fallen then
        local onFloor, grapple, bumpFall, knocked, bump, fin = "?", "?", "?", "?", "?", "?"
        local fallFront, crawler, fakeDead, sitting, z, fallVar = "?", "?", "?", "?", "?", "?"
        pcall(function() onFloor = tostring(body:isOnFloor()) end)
        pcall(function() grapple = tostring(body:isReanimatedForGrappleOnly()) end)
        pcall(function() bumpFall = tostring(body:isBumpFall()) end)
        pcall(function() knocked = tostring(body:isKnockedDown()) end)
        pcall(function() bump = tostring(body:getBumpType()) end)
        pcall(function() fin = tostring(body:getVariableBoolean("BumpAnimFinished")) end)
        pcall(function() fallFront = tostring(body:isFallOnFront()) end)
        if type(body.isCrawler) == "function" then pcall(function() crawler = tostring(body:isCrawler()) end) end
        pcall(function() fakeDead = tostring(body:isFakeDead()) end)
        pcall(function() sitting = tostring(body:isSitting()) end)
        pcall(function() z = tostring(body:getZ()) end)
        pcall(function() fallVar = tostring(body:getVariableBoolean("fallonfront")) end)
        local sinceSpawn = Bridge.zombieTicks - (Bridge.hiddenTicks or Bridge.zombieTicks)
        log(string.format("body state %s after %s (onFloor=%s grapple=%s bumpFall=%s knocked=%s bump=%s fin=%s fallFront=%s crawler=%s fakeDead=%s sitting=%s z=%s fallVar=%s sinceSpawn=%s)",
            tostring(asn), tostring(Bridge.lastAsn), onFloor, grapple, bumpFall, knocked, bump, fin,
            fallFront, crawler, fakeDead, sitting, z, fallVar, tostring(sinceSpawn)))
        if string.sub(asn, 1, 8) == "falldown" or string.sub(asn, 1, 8) == "onground" then
            local posed = false
            if BridgeTask ~= nil then
                if BridgeTask.isSeated ~= nil and BridgeTask.isSeated(body) then posed = true end
                if BridgeTask.isLying ~= nil and BridgeTask.isLying(body) then posed = true end
                if BridgeTask.active == true and (BridgeTask.kind == "sit" or BridgeTask.kind == "lay") then
                    local ph = BridgeTask.phase
                    if ph == "down" or ph == "up" or ph == "sit" or ph == "lie" then posed = true end
                end
                if BridgeTask.active == true and BridgeTask.kind == "read"
                        and BridgeTask.readPosture == "chair"
                        and (BridgeTask.readPhase == "down" or BridgeTask.readPhase == "read") then posed = true end
            end
            if posed then
                local where = "while seated"
                if BridgeTask.isLying ~= nil and BridgeTask.isLying(body) then where = "while lying" end
                if Bridge.keepHealth ~= nil then pcall(Bridge.keepHealth, body) end
                if BridgeTask.active == true then
                    BridgeTask.failCount = (BridgeTask.failCount or 0) + 1
                    pcall(function() BridgeTask.cancel("pose-fell") end)
                end
                if BridgeMove ~= nil and type(BridgeMove.sitFlagOff) == "function" then pcall(BridgeMove.sitFlagOff, body) end
                if Bridge.notePoseFail("fell " .. where) then return end
            end
        end
    end
    Bridge.lastAsn = asn
    if asn ~= nil and (string.sub(asn, 1, 8) == "onground" or string.find(asn, "ragdoll", 1, true) ~= nil) then




        local groundWas = Bridge.groundTicks
        Bridge.groundTicks = Bridge.groundTicks + (Bridge.dt or 1)
        if Bridge.groundTicks >= 90 and math.floor(Bridge.groundTicks / 30) > math.floor(groundWas / 30) then
            pcall(function() body:setReanimateTimer(0) end)
        end
        if Bridge.groundTicks >= 180 and groundWas < 180 then
            local stepped = nil
            pcall(function() stepped = body:isBeingSteppedOn() end)
            log("body on ground 180 ticks, steppedOn=" .. tostring(stepped) .. ", getting up")
            pcall(function() body:changeState(ZombieGetUpState.instance()) end)
        end
    else
        Bridge.groundTicks = 0
    end

    local floorOn = false
    pcall(function() floorOn = body:isOnFloor() == true end)
    local floorExempt = false
    if not floorExempt and BridgeTask ~= nil then
        if type(BridgeTask.isLying) == "function" then
            local lying = false
            pcall(function() lying = BridgeTask.isLying(body) == true end)
            if lying then floorExempt = true end
        end
        if not floorExempt and type(BridgeTask.isSeated) == "function" then
            local seated = false
            pcall(function() seated = BridgeTask.isSeated(body) == true end)
            if seated then floorExempt = true end
        end
    end
    if not floorExempt and Bridge.pose ~= nil then floorExempt = true end
    if not floorExempt and BridgeFastForward ~= nil and BridgeFastForward.flagged ~= nil then floorExempt = true end
    if not floorExempt and BridgeCar ~= nil and type(BridgeCar.busy) == "function" then
        local busy = false
        pcall(function() busy = BridgeCar.busy() == true end)
        if busy then floorExempt = true end
    end
    if not floorExempt and BridgeFight ~= nil and BridgeFight.target ~= nil then floorExempt = true end
    if not floorExempt and BridgeGunfight ~= nil and BridgeGunfight.target ~= nil then floorExempt = true end
    if not floorExempt and (Bridge.hitRestore ~= nil or Bridge.hitClean ~= nil) then floorExempt = true end
    if not floorExempt and BridgeMove ~= nil then
        if BridgeMove.pendingClimb ~= nil or Bridge.time < (BridgeMove.climbUntil or 0) then floorExempt = true end
    end
    if not floorExempt then
        local dead = false
        pcall(function() dead = body:isDead() == true end)
        if dead then floorExempt = true end
    end

    local mpFloor = Bridge.mp == true
    local mpGetUp = false
    if mpFloor and floorOn and not floorExempt then
        pcall(function() mpGetUp = Bridge.drivable() == true end)
    end

    if floorOn and not floorExempt and (not mpFloor or mpGetUp) then
        Bridge.floorStuck = (Bridge.floorStuck or 0) + (Bridge.dt or 1)
        local tier = Bridge.floorTier or 0
        if tier < 1 and Bridge.floorStuck >= 300 then
            Bridge.floorTier = 1
            if Bridge.verbose then
                local asnNow, onFloorNow, knockedNow, bumpNow, fallNow, steppedNow = "?", "?", "?", "?", "?", "?"
                pcall(function() asnNow = tostring(body:getActionStateName()) end)
                pcall(function() onFloorNow = tostring(body:isOnFloor()) end)
                pcall(function() knockedNow = tostring(body:isKnockedDown()) end)
                pcall(function() bumpNow = tostring(body:getBumpType()) end)
                pcall(function() fallNow = tostring(body:isFallOnFront()) end)
                pcall(function() steppedNow = tostring(body:isBeingSteppedOn()) end)
                log(string.format("floor-stuck tier1: asn=%s onFloor=%s knocked=%s bump=%s fallFront=%s steppedOn=%s since=%.0f",
                    asnNow, onFloorNow, knockedNow, bumpNow, fallNow, steppedNow, Bridge.floorStuck))
            end
            pcall(function() Bridge.clearHitMarks(body) end)
            pcall(function() body:setBumpType("") body:setVariable("BumpAnimFinished", true) end)
            pcall(function() body:setReanimateTimer(0) end)
            pcall(function() body:changeState(ZombieGetUpState.instance()) end)
        elseif not mpFloor and tier < 2 and Bridge.floorStuck >= 600 then
            Bridge.floorTier = 2
            if Bridge.verbose then
                local asnNow, onFloorNow = "?", "?"
                pcall(function() asnNow = tostring(body:getActionStateName()) end)
                pcall(function() onFloorNow = tostring(body:isOnFloor()) end)
                log(string.format("floor-stuck tier2: asn=%s onFloor=%s since=%.0f",
                    asnNow, onFloorNow, Bridge.floorStuck))
            end
            local res = nil
            pcall(function() res = Bridge.teleportToRed() end)
            if Bridge.verbose then log("floor-stuck tier2 teleport=" .. tostring(res)) end
            pcall(function() Bridge.clearHitMarks(body) end)
            pcall(function() body:setBumpType("") body:setVariable("BumpAnimFinished", true) end)
            pcall(function() body:changeState(ZombieGetUpState.instance()) end)
        elseif not mpFloor and tier < 3 and Bridge.floorStuck >= 900 then
            Bridge.floorTier = 3
            if Bridge.verbose then
                local asnNow, onFloorNow = "?", "?"
                pcall(function() asnNow = tostring(body:getActionStateName()) end)
                pcall(function() onFloorNow = tostring(body:isOnFloor()) end)
                log(string.format("floor-stuck tier3 respawn: asn=%s onFloor=%s since=%.0f",
                    asnNow, onFloorNow, Bridge.floorStuck))
            end
            pcall(function() Bridge.failSafeRespawn("floor-stuck") end)
            return
        end
    else
        Bridge.floorStuck = 0
        Bridge.floorTier = 0
    end

    if asn == "climbwindow" or asn == "climbfence" then
        BridgeMove.pendingClimb = nil
        BridgeMove.climbUntil = Bridge.time + 30

        if BridgeMove.cross ~= nil then BridgeMove.cross.started = true end

        if Bridge.climbSoundAsn ~= asn then
            Bridge.climbSoundAsn = asn
            if asn == "climbfence" then
                pcall(function() BridgeSound.fence(body, "ClimbOverFenceLow", false) end)
                pcall(function() BridgeSound.voiceAuto(body, "JumpLow", 30) end)
            else
                pcall(function() BridgeSound.voiceAuto(body, "ClimbWindow", 30) end)
            end
        end
    else
        Bridge.climbSoundAsn = nil
    end

    local knocked = string.sub(asn or "", 1, 11) == "staggerback"
    if knocked and not Bridge.wasKnocked then
        pcall(function() BridgeSound.voiceAuto(body, "PainFromFallLow", 120) end)
    end
    Bridge.wasKnocked = knocked


    if Bridge.zombieTicks % 30 == 0 and Bridge.hiddenSince == nil then
        local okSkin, skin = pcall(readBodySkin, body)
        if not okSkin then skin = nil end
        if skin ~= nil and tostring(skin) ~= BridgeData.skinOf(Bridge.store) then
            pcall(BridgeInventory.skin, body, Bridge.store)
            pcall(body.resetModelNextFrame, body)
            log("skin restored, was " .. tostring(skin))
        end
    end

    if engineState(asn) then return end


    if Bridge.zombieTicks % 5 == 0 then
        local okDoor, errDoor = pcall(BridgeMove.closeBehind, body)
        if not okDoor then BridgeMove.doorLast = "error: " .. tostring(errDoor) Bridge.logError("move.door", errDoor) end
        pcall(BridgeMove.closeWindows, body)
    end


    local ownerDead = Bridge.mourning ~= nil or Bridge.redDead(red)
    local t0 = probeT()
    if not ownerDead then
        handProbe(body, "before weapon")
        if BridgeTask == nil or not BridgeTask.active then pcall(BridgeWeapon.update, body) end
        handProbe(body, "weapon")

        local okSoc, errSoc = pcall(BridgeSocial.update, body)
        if not okSoc and BridgeSocial ~= nil then BridgeSocial.info = "error: " .. tostring(errSoc) end
        if not okSoc then Bridge.logError("social", errSoc) end

        local okMom, errMom = pcall(BridgeMoments.update, body)
        if not okMom and BridgeMoments ~= nil then BridgeMoments.info = "error: " .. tostring(errMom) end
        if not okMom then Bridge.logError("moments", errMom) end

        local okCall, errCall = pcall(BridgeCallout.update, body)
        if not okCall and BridgeCallout ~= nil then BridgeCallout.info = "error: " .. tostring(errCall) end
        if not okCall then Bridge.logError("callout", errCall) end

        local okAmb, errAmb = pcall(BridgeAmbient.update, body)
        if not okAmb and BridgeAmbient ~= nil then BridgeAmbient.info = "error: " .. tostring(errAmb) end
        if not okAmb then Bridge.logError("ambient", errAmb) end

        local okTorch, errTorch = true, nil
        if BridgeTorch ~= nil then okTorch, errTorch = pcall(BridgeTorch.update, body) end
        if not okTorch and BridgeTorch ~= nil then BridgeTorch.info = "error: " .. tostring(errTorch) end
        if not okTorch then Bridge.logError("torch", errTorch) end
    end


    probeAdd("talk", t0, probeT())
    pcall(BridgeWeapon.animStep, body)


    pcall(BridgeMove.passTick, body, red)

    if not ownerDead then pcall(BridgeMove.runGuard, body, red) end

    if not ownerDead then pcall(BridgeMove.pushCheck, body, red) end






    local bump = ""
    local okBump, bumpRaw = pcall(body.getBumpType, body)
    if okBump then bump = tostring(bumpRaw) end
    local climbing = (bump == "ClimbFenceEnd" or bump == "ClimbFenceTall" or bump == "ClimbWindow"
        or bump == "Scramble") or Bridge.time < (BridgeMove.climbUntil or 0)
    local engineDriven = climbing or engineState(asn)
    local ladderTask = BridgeTask ~= nil and BridgeTask.active and BridgeTask.kind == "climbLadder"
    if not BridgeMove.pathing and not BridgeMove.moving and not engineDriven and not ladderTask then
        if Bridge.holdPos == nil then
            Bridge.holdPos = { body:getX(), body:getY(), body:getZ() }
        end
        if bump == "" or bump == "nil" then

            pcall(body.setBumpType, body, "Stand")
        end
        local hx, hy = Bridge.holdPos[1], Bridge.holdPos[2]
        local dx, dy = body:getX() - hx, body:getY() - hy


        local limit = (Bridge.pose ~= nil) and 0.0025 or 0.16



        local shoved = bump == "left" or bump == "right"
        local bumpContact = (bump == "left" or bump == "right")
        if not shoved and Bridge.pose == nil then
            local okShoved, sh, contact = pcall(bodyShoved, red, body)
            if okShoved then shoved, bumpContact = sh, contact == true end
        end
        if Bridge.pose ~= nil and Bridge.pose.move then


            Bridge.holdPos = { body:getX(), body:getY(), body:getZ() }
        elseif shoved and Bridge.pose == nil then
            Bridge.holdPos = { body:getX(), body:getY(), body:getZ() }
            if bumpContact then
                pcall(function()
                    if BridgeCallout ~= nil and type(BridgeCallout.bumpPush) == "function" then
                        BridgeCallout.bumpPush()
                    end
                end)
            end
        elseif Bridge.pose ~= nil and Bridge.poseNudged(body) then




            local o = Bridge.pose.origin
            local cap = Bridge.pose.seat and Bridge.POSE_DRIFT_SEAT or Bridge.POSE_DRIFT
            local ox, oy = body:getX() - o[1], body:getY() - o[2]
            local d = math.sqrt(ox * ox + oy * oy)
            if d > cap then
                local nx, ny = o[1] + ox * cap / d, o[2] + oy * cap / d
                pcall(function()
                    body:setX(nx)
                    body:setY(ny)
                    body:setLastX(nx)
                    body:setLastY(ny)
                end)
            end
            Bridge.holdPos = { body:getX(), body:getY(), body:getZ() }
        elseif (dx * dx + dy * dy) > limit then
            pcall(bodyHoldPos, body, hx, hy)
        end
    else
        Bridge.holdPos = nil
    end

    local redCar = red and red:getVehicle() or nil




    if ownerDead then
        if Bridge.mourning ~= nil or Bridge.mournAware(body, red) then
            local m0 = probeT()
    if not Bridge.mournFrame(body, red) then BridgeRoute.step(body) end
    probeAdd("move", m0, probeT())
            return
        end
        pcall(function() BridgeHeal.stop("player died far away") end)
        Bridge.mournVanish("player died far away")
        return
    end





    do
        local okCar, carBusy = pcall(bodyCarUpdate, body)
        if not okCar then
            if Bridge.warnReady("car", 10) then warn("car failed: " .. tostring(carBusy)) end
            Bridge.logError("car", carBusy)

            if redCar ~= nil and Bridge.mode == "follow" then
                local saved = false
                pcall(function() saved = Bridge.saveOutfitForRebuild() end)
                Bridge.parked = true
                if BridgeParked ~= nil then pcall(BridgeParked.enter, redCar, "car failed") end
                Bridge.hideBody(body, true)
                Bridge.despawn(saved == true)
                Bridge.result = "body parked: player in car"
                return
            end
        elseif carBusy then


            if BridgeTask ~= nil and BridgeTask.active and Bridge.mode == "follow" then pcall(BridgeTask.cancel, "car")
            elseif BridgeTask ~= nil and BridgeTask.active and BridgeTask.hold ~= nil then pcall(BridgeTask.hold) end
            Bridge.pose = nil
            pcall(function() BridgeMove.seatGuard(body) end)
            return
        end
    end





    local asleep = false
    local okAsleep, a = pcall(readAsleep, red)
    if okAsleep then asleep = a end
    if asleep and Bridge.sleepParked == nil then
        local near = false
        pcall(function()
            local dx, dy = body:getX() - red:getX(), body:getY() - red:getY()
            near = dx * dx + dy * dy < 20 * 20 and math.abs(body:getZ() - red:getZ()) < 2
        end)
        if near then
            if BridgeTask ~= nil and BridgeTask.active then pcall(BridgeTask.cancel, "sleep") end
            Bridge.sleepPark(body, "player asleep")
            return
        end
    end



    pcall(function() BridgeMove.seatGuard(body) end)
    pcall(function() BridgeMove.staySitTick(body) end)



    local okHeal, healing = true, false
    if not ownerDead then okHeal, healing = pcall(function() return BridgeHeal.update(body) end) end
    if not okHeal then BridgeHeal.info = "error: " .. tostring(healing) Bridge.logError("heal", healing) end
    if okHeal and healing then
        Bridge.pose = nil
        return
    end

    if not ownerDead and BridgeChores ~= nil and type(BridgeChores.tick) == "function" then
        local okCh, chErr = pcall(BridgeChores.tick, body)
        if not okCh then
            BridgeChores.info = "error " .. tostring(chErr)
            Bridge.logError("chores", chErr)
        end
    end

    if not ownerDead and BridgeTask ~= nil and BridgeTask.active then
        local okTask, taskBusy = pcall(function() return BridgeTask.update(body) end)
        if not okTask then BridgeTask.info = "error: " .. tostring(taskBusy) Bridge.logError("task", taskBusy) end
        if okTask and taskBusy then
            Bridge.pose = nil
            pcall(bodyGestureTick, body)
            return
        end
    end

    handProbe(body, "before fight")
    pcall(BridgeFight.staminaTick, body)
    local followPriority = false
    if Bridge.follow and BridgeMove ~= nil and type(BridgeMove.followPriority) == "function" then
        local okPri, pri = pcall(BridgeMove.followPriority, body, red)
        if okPri then followPriority = pri == true end
    end
    local okFight, fighting = true, false
    if followPriority then
        if BridgeFight ~= nil and type(BridgeFight.releaseForFollow) == "function" then
            pcall(BridgeFight.releaseForFollow, body, "player sprint")
        end
        if BridgeGunfight ~= nil and type(BridgeGunfight.followTick) == "function" then
            pcall(BridgeGunfight.followTick, body)
        end
    else
        okFight, fighting = pcall(bodyFightUpdate, body)
    end
    handProbe(body, "fight")
    if not okFight then
        if BridgeMelee ~= nil and type(BridgeMelee.publishFacade) == "function" then
            pcall(BridgeMelee.publishFacade, { info = "error: " .. tostring(fighting) })
        end
        Bridge.logError("fight", fighting)
    end
    if okFight and fighting then
        Bridge.pose = nil
        return
    end


    local okGesture, gesturing = pcall(bodyGestureTick, body)
    if okGesture and gesturing then return end




    local okMove, moving = pcall(bodyWeaponBusy)
    if okMove and moving then
        local leave = false
        pcall(function() leave = Bridge.follow and dist2d(body, red) > 10 end)
        if not leave then return end
        pcall(function() BridgeWeapon.cancelMove(body) end)
    end


    if Bridge.mode ~= "follow" and Bridge.mode ~= "home" and Bridge.target == nil and Bridge.zombieTicks % 60 == 0
        and Bridge.time >= (Bridge.waitRetryAt or 0)
        and not (BridgeAim ~= nil and BridgeAim.zone.on) then
        local st = Bridge.store
        if st ~= nil and st.waitX ~= nil and math.abs(body:getZ() - (st.waitZ or 0)) < 0.5 then
            local dx, dy = body:getX() - st.waitX, body:getY() - st.waitY

            local blocked = false
            pcall(function() blocked = BridgeMove.seatBlocks(st.waitX, st.waitY, st.waitZ or 0) end)
            if dx * dx + dy * dy > 4 and not blocked then
                local target = { x = st.waitX, y = st.waitY, z = st.waitZ or 0 }
                local spec = { owner = "wait", body = body, target = target, reach = 0.7, onTarget = false }
                local wst = BridgeRoute.request(spec)
                if wst == "walking" then
                    BridgeRoute.state.spec = spec
                    Bridge.target = target
                    Bridge.targetSince = Bridge.time
                end


                Bridge.pose = nil
            end
        end
    end


    if Bridge.mode ~= "follow" and Bridge.mode ~= "home" and Bridge.target == nil
            and not (Bridge.pose ~= nil and Bridge.pose.staySit == true) then
        pcall(function() BridgeRoute.seatAside(body) end)
    end

    if Bridge.follow then
        local okSeat, errSeat = pcall(function() BridgeMove.seatPose(body) end)
        if not okSeat then BridgeMove.seatInfo = "error: " .. tostring(errSeat) Bridge.logError("move.seat", errSeat) end
    end

    if Bridge.pose == nil and Bridge.mode == "rest" and Bridge.target == nil then Bridge.pose = { anim = "Sit" } end

    if Bridge.pose ~= nil then
        local pose = Bridge.pose
        if pose.untilTick ~= nil and Bridge.time > pose.untilTick then
            Bridge.pose = nil
        else
            if BridgeMove.onPath() then BridgeMove.stopPath(body) end


            local cur = tostring(body:getBumpType())
            local alt = BridgeFastForward ~= nil and BridgeFastForward.POSE_ALT ~= nil and BridgeFastForward.POSE_ALT[pose.anim] or nil
            if cur ~= pose.anim and (alt == nil or cur ~= alt) then
                pcall(function() body:setBumpType(pose.anim) end)
            end
            return
        end
    end





    if not BridgeMove.pathing and not BridgeMove.steering then
        pcall(bodyClearPath, body)
        body:clearAggroList()
        pcall(function() body:setTargetSeenTime(0) end)
        if asn == "walktoward" or asn == "pathfind" then
            pcall(function() body:changeState(ZombieIdleState.instance()) end)
        end
    end



    local moving = BridgeMove.pathing or BridgeMove.moving or BridgeMove.steering or BridgeMove.redMoving
    if moving then
        Bridge.idleSince = Bridge.time
        Bridge.armedIdleSince = Bridge.time
    end

    idleAnimTick(body, moving, asn, bump)

    if Bridge.mode ~= "follow" and Bridge.target == nil then
        BridgeMove.followDebug("main-exit", body, "not-follow")
        if BridgeMove.onPath() then BridgeMove.stopPath(body) end
        if red ~= nil and Bridge.zombieTicks % 30 == 0 and dist2d(body, red) < 6 then
            pcall(function() body:faceLocationF(red:getX(), red:getY()) end)
        end
        return
    end

    BridgeMove.followDebug("main-before-update", body, "call")
    local m1 = probeT()
    local meleeMove = BridgeMelee ~= nil and type(BridgeMelee.ownsMove) == "function"
        and BridgeMelee.ownsMove() == true
    if not meleeMove then
        BridgeRoute.step(body)
    end
    probeAdd("move", m1, probeT())
    handProbe(body, "frame end")
end

function Bridge.sleepPark(body, why)
    Bridge.saveOutfit()
    Bridge.sleepParked = { x = body:getX(), y = body:getY(), z = body:getZ(), mode = Bridge.mode }
    Bridge.despawn()
    Bridge.result = "body parked: " .. tostring(why)
    log("body parked: " .. tostring(why))
end

function Bridge.sleepParkNow()
    if not Bridge.alive() or Bridge.kind ~= "zombie" or Bridge.sleepParked ~= nil then return false end
    Bridge.sleepPark(Bridge.body, "before sleep")
    return true
end

local function lookOf(z)
    local l = Bridge.looks[z]
    if l == nil then
        l = { tick = -9999, speed = 0, pathTick = -9999 }
        Bridge.looks[z] = l
    end
    return l
end

local function copyFallen(st)
    for _, p in ipairs(CFG.COPY.FALL) do if string.sub(st, 1, #p) == p then return true end end
    return false
end

local function applyLook(z, visuals, rec, who)
    z:setVariable(CFG.BODY.VAR, true)
    if BridgeSizeMatterCompat ~= nil then pcall(BridgeSizeMatterCompat.neutralize, z, rec) end

    pcall(function()
        local laying = BridgeTask ~= nil and BridgeTask.active and BridgeTask.kind == "lay"
        if not laying then
            local seated = false
            local okSeat, seat = pcall(z.isSittingOnFurniture, z)
            if okSeat then seated = seat == true end
            if not seated and z:getVariableBoolean("SitOnFurnitureStarted") then
                z:clearVariable("SitOnFurnitureStarted")
                z:clearVariable("SitOnFurnitureDirection")
            end
        end
    end)




    pcall(function()
        if not z:getVariableBoolean("SurvivorNPC") then z:setVariable("SurvivorNPC", true) end
        local md = z:getModData()
        if md.ST_Ignore ~= true then md.ST_Ignore = true end
        if md.notAloneBody ~= true then md.notAloneBody = true end
        if md.arcadiaRVAuthorizedDiscoveryZombie ~= true then md.arcadiaRVAuthorizedDiscoveryZombie = true end
        if md.RandomZedsExcluded ~= true then md.RandomZedsExcluded = true end
    end)
    pcall(function() if BridgeCompanion ~= nil then BridgeCompanion.mark(z) end end)
    pcall(function() if BridgeQuestSurvivors ~= nil then BridgeQuestSurvivors.markCompanion(z) end end)
    local okPid, pid = pcall(z.getPersistentOutfitID, z)
    if okPid then Bridge.touched[z] = pid end
    pcall(z.setNoTeeth, z, true)
    pcall(z.setVariable, z, "ZombieHitReaction", "Chainsaw")
    pcall(z.setVariable, z, "NoLungeTarget", true)

    pcall(z.setVariable, z, "WalkInjury", 0.0)
    pcall(z.setVariable, z, "NotAloneAnimOld", false)


    local hitAt = Bridge.copyHit[z]
    if hitAt ~= nil then
        if Bridge.time - hitAt <= 60 then
            Bridge.clearHitMarks(z)
            pcall(function() if copyFallen(tostring(z:getActionStateName())) then z:changeState(ZombieIdleState.instance()) end end)
        else
            Bridge.copyHit[z] = nil
        end
    end

    pcall(function()
        if z:isRemoteZombie() then
            if z:getTarget() ~= nil then z:setTarget(nil) end
            if CFG.COPY.AGGRO[tostring(z:getActionStateName())] then z:changeState(ZombieIdleState.instance()) end
        end
    end)
    pcall(z.setDressInRandomOutfit, z, false)




    local hide = false
    if BridgeSleep ~= nil and type(BridgeSleep.hidingCopies) == "function" then
        local okHide, hid = pcall(BridgeSleep.hidingCopies)
        if okHide and hid == true then hide = true end
    end



    if type(rec) == "table" and type(rec.car) == "table" and rec.car.inside == true then hide = true end




    local now = nil
    local okInv, invNow = pcall(z.isInvisible, z)
    if okInv then now = invNow end
    if now ~= hide then Bridge.hideBody(z, hide) end
    pcall(z.setShootable, z, false)
    pcall(z.setInvulnerable, z, true)
    pcall(function() if not z:isGodMod() then z:setGodMod(true) end end)
    pcall(function() if z:getHealth() < healthBuffer() then z:setHealth(healthBuffer()) end end)






    pcall(BridgeVoice.ensure, z)

    local l = lookOf(z)
    local px, py = z:getX(), z:getY()
    if l.x ~= nil then
        local dx, dy = px - l.x, py - l.y
        local step = math.sqrt(dx * dx + dy * dy)

        local dt = math.max(Bridge.dt or 1, 0.05)
        if step < 1 then
            local a = 1 - 0.85 ^ dt
            l.speed = l.speed * (1 - a) + (step / dt) * a
        end
    end
    l.x, l.y = px, py
    local owner = nil
    if who ~= nil then
        pcall(function() owner = who == BridgeData.me() and BridgeData.owner() or getPlayerFromUsername(who) end)
    end
    local follow = false
    pcall(function()
        follow = owner ~= nil and not owner:isDead() and BridgeData.modeOf(rec) == "follow"
            and math.abs(owner:getZ() - z:getZ()) < 1
    end)
    local ws = 1.0
    if follow then
        local ownerRuns, ownerWs = false, nil
        local okRun, running = pcall(owner.isRunning, owner)
        local okSprint, sprinting = pcall(owner.isSprinting, owner)
        if okRun then ownerRuns = running == true end
        if not ownerRuns and okSprint then ownerRuns = sprinting == true end
        local okWs, wsVal = pcall(owner.getVariableFloat, owner, "WalkSpeed", 1.0)
        if okWs then ownerWs = wsVal end
        local gap = dist2d(z, owner)
        local want = ownerRuns or gap > CFG.LOOK.GAP_RUN or (l.run == true and gap > CFG.LOOK.GAP_WALK)
        if want ~= (l.run == true) and Bridge.time - (l.gaitAt or -9999) >= CFG.LOOK.GAIT_HOLD then
            l.run, l.gaitAt = want, Bridge.time
        end

        if ownerRuns and type(ownerWs) == "number" and ownerWs >= 0.3 then l.runBlend = ownerWs end
        if l.run then
            ws = (ownerRuns and ownerWs) or l.runBlend or 1.0
        else
            ws = ((not ownerRuns) and ownerWs) or 1.0
        end
        if type(ws) ~= "number" or ws < 0.3 then ws = 1.0 end
    else
        if l.speed > CFG.LOOK.RUN_ON then l.run = true elseif l.speed < CFG.LOOK.RUN_OFF then l.run = false end
    end
    pcall(z.setVariable, z, "WalkSpeed", ws)
    pcall(z.setWalkType, z, l.run and "Run" or "Walk")
    Bridge.weaponVar(z)


    if who ~= nil then
        local sneak = false
        if follow and owner ~= nil then
            local okSneak, sn = pcall(owner.isSneaking, owner)
            if okSneak then sneak = sn end
        end
        Bridge.sneakVar(z, sneak == true)
    end

    if BridgeData.modeOf(rec) == "rest" and l.speed < 0.01 then
        pcall(function() if z:getBumpType() ~= "Sit" then z:setBumpType("Sit") end end)
    end


    local sit = rec and rec.sit or nil
    local layBump = (sit == "bedasleep" and "LayAsleep") or (sit == "bedawake" and "LayAwake") or nil
    if (sit == "chair" or sit == "chairsleep") and l.speed < 0.02 then
        local chairBump = sit == "chairsleep" and "SitChairSleep" or "SitChair"
        pcall(z.setCollidable, z, false)
        pcall(function() if z:getBumpType() ~= chairBump then z:setBumpType(chairBump) end end)
        pcall(z.setVariable, z, "SitOnFurnitureStarted", true)
    elseif layBump ~= nil and l.speed < 0.02 then
        pcall(z.setCollidable, z, false)
        pcall(function() if z:getBumpType() ~= layBump then z:setBumpType(layBump) end end)
    else
        pcall(function() if z:isSittingOnFurniture() then z:setSittingOnFurniture(false) end end)
        pcall(z.clearVariable, z, "SitOnFurnitureStarted")
        if sit == "floor" and l.speed < 0.01 then
            pcall(function() if z:getBumpType() ~= "Sit" then z:setBumpType("Sit") end end)
        elseif sit == nil and BridgeData.modeOf(rec) ~= "rest" then

            pcall(function()
                local b = tostring(z:getBumpType())
                if b == "SitChair" or b == "Sit" or b == "SitChairSleep" then z:setBumpType("") end
                if b == "LayAwake" or b == "LayAsleep" then
                    z:setCollidable(true)
                    z:setBumpType("")
                end
            end)
        end
    end

    local remote = false
    pcall(function() remote = z:isRemoteZombie() == true end)
    if remote then
        local ladderPhase = rec and rec.ladder or nil
        if ladderPhase ~= nil then
            pcall(z.setVariable, z, "SWMLadderPhase", ladderPhase)
            pcall(z.setCollidable, z, false)
        else
            local hadLadder = false
            pcall(function() hadLadder = z:getVariableString("SWMLadderPhase") ~= nil end)
            if hadLadder then
                pcall(z.clearVariable, z, "SWMLadderPhase")
                pcall(z.setCollidable, z, true)
            end
        end
    end

    if not visuals then return end
    local items = (rec and rec.items) or ""


    if items ~= l.raw then
        l.raw = items
        l.key = BridgeItems.lookKey(BridgeItems.decode(items))
    end

    local hair = BridgeData.hairOf(rec)
    if hair ~= l.hair then
        l.hair = hair
        l.applied = nil
    end
    local hc = BridgeData.hairColorOf(rec)
    local hckey = tostring(hc.r) .. "," .. tostring(hc.g) .. "," .. tostring(hc.b)
    if hckey ~= l.hairColorKey then
        l.hairColorKey = hckey
        l.applied = nil
    end
    local faceApp = BridgeData.appearanceOf(rec)
    local faceKey = tostring(faceApp ~= nil and faceApp.face or "") .. "|" ..
        table.concat(BridgeData.cleanDetails(faceApp ~= nil and faceApp.details or nil, BridgeData.genderOf(rec)) or {}, ",") .. "|" .. tostring(BridgeData.muscleOf(rec)) ..
        "|" .. table.concat(BridgeData.makeupOf(rec), ",")
    if faceKey ~= l.faceKey then
        l.faceKey = faceKey
        l.applied = nil
    end
    local skin = nil
    local okSkin, skinVal = pcall(readBodySkin, z)
    if okSkin then skin = skinVal end
    local stale = l.applied ~= l.key or tostring(skin or "") ~= BridgeData.skinOf(rec)
    if stale and (Bridge.time - l.tick) >= 30 then
        l.tick = Bridge.time
        l.applied = l.key
        BridgeInventory.dressVisual(z, items, rec)
        local okHandP, handP = pcall(z.getPrimaryHandItem, z)
        local okHandS, handS = pcall(z.getSecondaryHandItem, z)
        if okHandP and okHandS then l.hands = { p = handP, s = handS } end
    elseif l.hands ~= nil and l.applied == l.key then


        pcall(function()
            if l.hands.p ~= nil and z:getPrimaryHandItem() ~= l.hands.p then z:setPrimaryHandItem(l.hands.p) end
            if l.hands.s ~= nil and z:getSecondaryHandItem() ~= l.hands.s then z:setSecondaryHandItem(l.hands.s) end
        end)
    end
end

local function guestDrive(z, who, rec)
    applyLook(z, true, rec, who)
    z:setUseless(true)
    z:setTarget(nil)
    z:clearAggroList()



    pcall(function()
        z:setBodyToEat(nil)
        if z:getEatBodyTarget() ~= nil then z:setEatBodyTarget(nil, false) end
        if z:isFakeDead() then z:setFakeDead(false) end
        if z:isForceFakeDead() then z:setForceFakeDead(false) end
        if z:isBecomeCrawler() then z:setBecomeCrawler(false) end
        if z:isCrawling() then z:setCrawler(false) end
    end)
    local asn = z:getActionStateName()
    if asn == "turnalerted" or asn == "lunge" or asn == "walktoward" or asn == "attack" or asn == "thump" or asn == "face-target"
        or asn == "eatbody" or asn == "getdown" or asn == "fakedead" then
        pcall(function() z:changeState(ZombieIdleState.instance()) end)
    end
    local owner = nil
    pcall(function() owner = getPlayerFromUsername(who) end)


    if ownerNearBody(z, owner) then return end
    local pf = z:getPathFindBehavior2()


    local ownerDead = false
    pcall(function() ownerDead = owner ~= nil and owner:isDead() end)
    if ownerDead then owner = nil end

    local sneak = false
    pcall(function() sneak = owner ~= nil and BridgeData.modeOf(rec) == "follow" and owner:isSneaking() end)
    Bridge.sneakVar(z, sneak == true)
    if BridgeData.modeOf(rec) ~= "follow" or owner == nil or math.abs(owner:getZ() - z:getZ()) >= 1 then
        pcall(function() pf:cancel() pf:reset() z:setPath2(nil) end)
        return
    end
    local l = lookOf(z)
    local d = dist2d(z, owner)
    if d > 2.5 then
        local walk = d > 5 and "Run" or "Walk"
        z:setWalkType(walk)
        pcall(function() z:setSpeedTypeFromWalkType() end)

        if (Bridge.time - l.pathTick) >= 30 then
            l.pathTick = Bridge.time
            pf:pathToLocationF(owner:getX(), owner:getY(), owner:getZ())
        end
        pf:update()
    else
        pcall(function() pf:cancel() pf:reset() z:setPath2(nil) end)
    end
end

function Bridge.lookSwing(args)
    if not Bridge.mp or args == nil or BridgeFight == nil then return false end
    if not BridgeFight.isAttackNode(args.a) and not Bridge.isLookOnce(args.a) then return false end
    for z, e in pairs(Bridge.seen) do
        if e.who == args.owner then
            local ok = false
            pcall(function() ok = z:getPersistentOutfitID() == args.id and z:isRemoteZombie() and not z:isDead() end)
            if ok then
                pcall(function()
                    z:setVariable("BumpAnimFinished", false)
                    z:setBumpType(args.a)
                end)
                Bridge.copySwing[z] = { a = args.a, at = Bridge.time }
                return true
            end
        end
    end
    return false
end

function Bridge.copyStaleEnd()
    for z, s in pairs(Bridge.copySwing) do
        if Bridge.time - s.at > 14 then
            Bridge.copySwing[z] = nil
        else
            pcall(function()
                if z:getVariableBoolean("BumpAnimFinished") and tostring(z:getActionStateName()) == "bumped"
                    and tostring(z:getBumpType()) == s.a then
                    z:setVariable("BumpAnimFinished", false)
                end
            end)
        end
    end
end

function Bridge.unstray(z)
    if Bridge.strays[z] == nil then return end
    Bridge.strays[z] = nil
    Bridge.hideBody(z, false)
end

function Bridge.strayCheck(z, pid, oid)
    local sign = false
    if BridgeRemnant ~= nil and BridgeRemnant.hasMark(pid) then
        pcall(function() sign = z:isFemale() == BridgeData.isFemale(Bridge.store) and herOutfit(z) and not z:isDead() end)
    end
    if not sign then
        Bridge.unstray(z)
        return false
    end

    if Bridge.staleIds ~= nil and Bridge.staleIds[pid] ~= nil then
        Bridge.strays[z] = nil

        if z == Bridge.body then Bridge.body, Bridge.kind = nil, nil end
        pcall(function() Bridge.unhumanize(z, true) end)
        pcall(function() z:removeFromSquare() end)
        pcall(function() z:removeFromWorld() end)
        log("stale companion body id=" .. tostring(pid) .. " arrived late, removed")
        return true
    end
    pcall(function() z:setUseless(true) end)
    pcall(function() z:setNoTeeth(true) end)
    pcall(function() z:setTarget(nil) end)
    pcall(function() z:clearAggroList() end)
    Bridge.hideBody(z, true)
    local s = Bridge.strays[z]
    if s == nil or s.pid ~= pid then
        s = { pid = pid, since = Bridge.time }
        Bridge.strays[z] = s
    end
    s.seenAt = Bridge.time
    if Bridge.time - s.since >= 600 and Bridge.time - (Bridge.strayAskAt or -99999) >= 3600 then
        Bridge.strayAskAt = Bridge.time
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "stray", { id = pid, oid = oid }) end)
        log("companion body without record id=" .. tostring(pid) .. " hidden, reported to server")
    end
    return true
end

function Bridge.indexBodies()
    local idx = {}
    local w = Bridge.world
    if w ~= nil and w.players ~= nil then
        for who, rec in pairs(w.players) do
            if rec.bodyId ~= nil then idx[rec.bodyId] = who end
        end
    end
    Bridge.bodyIndex = idx
end

function Bridge.watchGuest(z, who, remote)
    if not Bridge.verbose then return end
    local w = Bridge.guestWatch[z]
    local x, y = z:getX(), z:getY()
    local asn = tostring(z:getActionStateName())
    if w == nil then
        w = { x = x, y = y, asn = asn, jumps = 0, far = 0, since = Bridge.time }
        Bridge.guestWatch[z] = w
        return
    end
    local dx, dy = x - w.x, y - w.y
    local step = math.sqrt(dx * dx + dy * dy)
    if step > 0.5 then
        w.jumps = w.jumps + 1
        if step > w.far then w.far = step end
    end
    w.x, w.y = x, y
    if asn ~= w.asn then
        local fallen = string.sub(asn, 1, 8) == "onground" or string.sub(asn, 1, 8) == "falldown"
            or string.sub(asn, 1, 11) == "staggerback" or string.sub(asn, 1, 11) == "hitreaction"
            or string.sub(asn, 1, 11) == "knockeddown" or string.sub(asn, 1, 5) == "getup"
        if fallen then
            log(string.format("guest body of %s: state %s after %s, bump=%s remote=%s at %.1f %.1f", tostring(who), asn,
                tostring(w.asn), tostring(z:getBumpType()), tostring(remote), x, y))
        end
        w.asn = asn
    end
    if Bridge.time - w.since >= 120 then
        if w.jumps > 0 then
            local red = BridgeData.owner()
            local d = -1
            if red ~= nil then d = math.sqrt((x - red:getX()) ^ 2 + (y - red:getY()) ^ 2) end
            log(string.format("guest body of %s: %d position jumps in 2 s, longest %.2f, state=%s bump=%s remote=%s, %.1f tiles from me",
                tostring(who), w.jumps, w.far, asn, tostring(z:getBumpType()), tostring(remote), d))
        end
        w.jumps, w.far, w.since = 0, 0, Bridge.time
    end
end

function Bridge.companionUpdateGap()
    local idx = 1
    if BridgeData ~= nil and type(BridgeData.sandboxNumber) == "function" then
        local ok, v = pcall(BridgeData.sandboxNumber, "CompanionUpdateRate", 1, 1, 4)
        if ok and v ~= nil then
            idx = math.max(1, math.min(4, math.floor(tonumber(v) or 1)))
        end
    end
    if idx == 4 then return 2 end
    if idx == 3 then return 1.5 end
    if idx == 2 then return 1.2 end
    return CFG.BODY.AI_GAP
end

function Bridge.companionUpdateDue(state, key, gap)
    local now = tonumber(Bridge.time)
    if now == nil then return true end
    gap = tonumber(gap) or 1
    local nextAt = state[key]
    if nextAt == nil or now < nextAt - gap * 2 then nextAt = now end
    if now < nextAt then return false end
    nextAt = nextAt + gap
    if nextAt < now - gap then nextAt = now + gap end
    state[key] = nextAt
    return true
end

local function bodyAiDue(body, red)
    local now = tonumber(Bridge.time)
    if now == nil then return true end
    if now < (Bridge.bodyAiAt or 0) then
        Bridge.bodyAiAt = now
        return true
    end
    if BridgeFight ~= nil then
        if BridgeFight.state ~= nil and BridgeFight.state ~= "idle" then return true end
        if BridgeFight.target ~= nil then return true end
    end
    if BridgeGunfight ~= nil then
        if BridgeGunfight.state ~= nil and BridgeGunfight.state ~= "idle"
                and BridgeGunfight.state ~= "open" then
            return true
        end
        if BridgeGunfight.reloadStage ~= nil then
            return true
        end
    end
    if BridgeTask ~= nil and BridgeTask.active then return true end
    if Bridge.mourning ~= nil then return true end
    if Bridge.hiddenSince ~= nil then return true end
    if Bridge.hitRestore ~= nil or Bridge.hitClean ~= nil then return true end
    if (Bridge.groundTicks or 0) > 0 then return true end
    if BridgeMove ~= nil then
        if BridgeMove.pendingClimb ~= nil or BridgeMove.cross ~= nil then return true end
        if BridgeMove.climbUntil ~= nil and now < BridgeMove.climbUntil then return true end
        if BridgeMove.tallFence then return true end
    end
    if red == nil then pcall(function() red = BridgeData.owner() end) end
    if red ~= nil then
        local veh = nil
        pcall(function() veh = red:getVehicle() end)
        if veh ~= nil then return true end
        local asleep = false
        pcall(function() asleep = red:isAsleep() == true end)
        if asleep then return true end
    end
    return Bridge.companionUpdateDue(Bridge, "bodyAiNext", Bridge.companionUpdateGap())
end

local function runBodyUpdate(zombie, red)
    if not bodyAiDue(zombie, red) then return end
    local now = Bridge.time or 0
    local elapsed = now - (Bridge.bodyAiAt or now)
    if elapsed < 0 or elapsed > 5 then elapsed = Bridge.dt or 1 end
    Bridge.bodyAiAt = now
    local savedDt = Bridge.dt
    if elapsed > (savedDt or 1) then Bridge.dt = elapsed end
    local r0 = probeT()
    local ok, err = pcall(updateZombieBody, zombie)
    probeAdd("body", r0, probeT())
    Bridge.dt = savedDt
    if not ok then
        BridgeMove.pathResult = "update error: " .. tostring(err)
        Bridge.logError("body.update", err)
    end
end

local function onlineIdOf(z)
    return z:getOnlineID()
end

local function sameBodyRecord(rec, pid, oid)
    return rec ~= nil and rec.bodyId == pid and (rec.onlineId == nil or rec.onlineId == oid)
end

function Bridge.onZombieUpdate(zombie)
    if BridgeSeatPuppet ~= nil and BridgeSeatPuppet.p ~= nil
            and type(BridgeSeatPuppet.is) == "function" and BridgeSeatPuppet.is(zombie) then return end
    local isBody = zombieBodyVar(zombie)

    if not isBody and Bridge.hiddenObjs ~= nil and Bridge.hiddenObjs[zombie] then Bridge.hideBody(zombie, false) end



    if isBody and zombie == Bridge.body and BridgeSleep ~= nil and BridgeSleep.speedKeepEnabled then
        pcall(function() BridgeSleep.keepSpeed("body") end)
    end
    if reusedBody(zombie) then

        release(zombie)
        if Bridge.body == zombie then
            Bridge.body = nil
            Bridge.kind = nil
            if Bridge.store ~= nil and not Bridge.mp then Bridge.store.bodyId, Bridge.store.onlineId = nil, nil end
        end
        Bridge.seen[zombie] = nil
        Bridge.looks[zombie] = nil
        Bridge.guestWatch[zombie] = nil
        return
    end
    if Bridge.mp then

        local okPid, pid = pcall(zombieOutfitId, zombie)
        if not okPid then pid = nil end
        if pid == nil then return end
        local st = Bridge.store


        local oid = nil
        local okOid, gotOid = pcall(onlineIdOf, zombie)
        if okOid then oid = gotOid end
        local mine = st ~= nil and st.bodyId ~= nil and sameBodyRecord(st, pid, oid)
        local who, rec = nil, nil
        if mine then
            who, rec = BridgeData.me(), st
        else
            who = Bridge.bodyIndex[pid]





            if who == nil or Bridge.world == nil or Bridge.world.players == nil then
                Bridge.strayCheck(zombie, pid, oid)
                return
            end
            rec = Bridge.world.players[who]
            if not sameBodyRecord(rec, pid, oid) then
                Bridge.strayCheck(zombie, pid, oid)
                return
            end
        end


        Bridge.unstray(zombie)
        local okDead, dead = pcall(function() return zombie:isDead() end)
        if not okDead or dead then return end

        if mine and pid == Bridge.released then return end
        Bridge.seen[zombie] = { who = who, rec = rec, tick = Bridge.time }
        local remote = true
        pcall(function() remote = zombie:isRemoteZombie() end)
        if mine then
            if remote then






                if not ownerNearBody(zombie, BridgeData.owner()) then
                    local keep = false
                    if Bridge.mourning ~= nil and Bridge.mournDrivable ~= nil then
                        pcall(function() keep = Bridge.mournDrivable(zombie, BridgeData.owner()) == true end)
                    end
                    if not keep then
                        if BridgeGore ~= nil then pcall(BridgeGore.guard, zombie) end
                        pcall(function() applyLook(zombie, Bridge.body ~= zombie, rec, who) end)

                        Bridge.walkTypeSet = nil
                        return
                    end
                    if not Bridge.mournKeepLogged then
                        Bridge.mournKeepLogged = true
                        local d = -1
                        pcall(function()
                            d = math.sqrt((zombie:getX() - BridgeData.owner():getX()) ^ 2
                                + (zombie:getY() - BridgeData.owner():getY()) ^ 2)
                        end)
                        log(string.format("mourning: keeping remote body while owner dead, %.1f away", d))
                    end
                end
                if Bridge.remoteClaim ~= zombie then
                    Bridge.remoteClaim = zombie
                    vlog("own body is remote but the owner is near: keeping control")
                end
            end
            Bridge.remoteClaim = nil
            if Bridge.body ~= zombie then Bridge.adoptServerBody(zombie) end
            runBodyUpdate(zombie, BridgeData.owner())
            return
        end
        pcall(function() Bridge.watchGuest(zombie, who, remote) end)
        if BridgeGore ~= nil then pcall(BridgeGore.guard, zombie) end
        if remote then
            pcall(function() applyLook(zombie, true, rec, who) end)
            if BridgeHorse ~= nil and not BridgeHorse.softDisabled and type(BridgeHorse.pinRemote) == "function" then
                local pinned = false
                pcall(function() pinned = BridgeHorse.pinRemote(zombie, rec, who) == true end)
                if pinned then return end
            end
        else
            local okG, errG = pcall(function() guestDrive(zombie, who, rec) end)
            if not okG then Bridge.result = "guest error: " .. tostring(errG) Bridge.logError("guest", errG) end
        end
        return
    end
    if not isBody then
        if Bridge.body ~= nil and (Bridge.tick % CFG.MARKED_SCAN_EVERY) ~= 0 then return end
        local okPid, pid = pcall(zombieOutfitId, zombie)
        if not okPid then pid = nil end
        if Bridge.checked[zombie] == pid then return end
        Bridge.checked[zombie] = pid
        if not BridgeInventory.isMarked(zombie) then return end

        if BridgeData.foreign(zombie) then return end
        if Bridge.body ~= nil and Bridge.alive() then

            pcall(function() zombie:removeFromSquare() end)
            pcall(function() zombie:removeFromWorld() end)
            log("removed duplicate body from save")
            return
        end
        pcall(function() humanize(zombie) end)
        Bridge.hideBody(zombie, false)
        Bridge.body = zombie
        Bridge.kind = "zombie"
        Bridge.clearSpeechOverlay()
        Bridge.noteSpawned()
        Bridge.follow = true
        Bridge.mode = "follow"
        Bridge.pose = nil
        BridgeMove.reset(nil)
        BridgeFight.reset(nil)


        if not Bridge.parked and Bridge.sleepParked == nil and Bridge.claimParked == nil then BridgeFight.applyStamina(Bridge.store) end
        BridgeFight.guardOnly = false
        pcall(function() BridgeInventory.skin(zombie, Bridge.store) end)
        pcall(function() BridgeInventory.redress(zombie) end)
        Bridge.result = "restored body from save"
        log("restored body from save")
        return
    end
    if bodyKilled(zombie) then return end
    if Bridge.body == nil then

        pcall(function() if BridgeKnoxComp ~= nil then BridgeKnoxComp.markOurs(zombie) end end)
        pcall(function() if BridgeQuestSurvivors ~= nil then BridgeQuestSurvivors.markCompanion(zombie) end end)
        Bridge.body = zombie
        Bridge.kind = "zombie"
        Bridge.clearSpeechOverlay()
        Bridge.noteSpawned()
        Bridge.follow = true
        Bridge.hideBody(zombie, false)
        log("adopted existing body")
    end
    if Bridge.body ~= zombie then
        release(zombie)
        log("released stray NotAloneBody zombie")
        return
    end
    runBodyUpdate(zombie, BridgeData.owner())
end
