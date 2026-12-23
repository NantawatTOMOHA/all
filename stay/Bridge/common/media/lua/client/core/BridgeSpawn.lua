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
local humanize = Bridge.humanize
local release = Bridge.release
local reusedBody = Bridge.reusedBody
local standSquareOk = Bridge.standSquareOk
local teleportSquareOk = Bridge.teleportSquareOk
local function dress(...) return Bridge.dress(...) end

function Bridge.spawnSpot(cx, cy, z, aroundPlayer)
    if BridgeRoute ~= nil then BridgeRoute.reset() end
    local cell = getCell()
    if cell == nil then return nil end
    local from = nil
    pcall(function() from = cell:getGridSquare(cx, cy, z) end)

    if aroundPlayer then
        local spot, sz = nil, nil
        pcall(function()
            local red = BridgeData.owner()
            local zones = BridgeMove.seatZones(red)
            if zones ~= nil and zones.z == z then
                spot = BridgeMove.seatSpot(red, zones, cx + 0.5, cy + 0.5, nil, nil)
                sz = zones.z
            end
        end)
        if spot ~= nil then return spot.x, spot.y, sz end
    end
    local tries = { aroundPlayer and { 1, 1 } or { 0, 0 } }
    for r = 1, 3 do
        local ring = {}
        for dx = -r, r do
            for dy = -r, r do
                if math.max(math.abs(dx), math.abs(dy)) == r then ring[#ring + 1] = { dx, dy } end
            end
        end
        table.sort(ring, function(a, b) return a[1] * a[1] + a[2] * a[2] < b[1] * b[1] + b[2] * b[2] end)
        for _, d in ipairs(ring) do tries[#tries + 1] = d end
    end
    for _, d in ipairs(tries) do
        local sq = nil
        pcall(function() sq = cell:getGridSquare(cx + d[1], cy + d[2], z) end)
        if standSquareOk(sq, from) then return cx + d[1], cy + d[2], z end
    end
    return nil
end

local function spawnDiag(body, stage)
    if body == nil then log("spawn diag " .. tostring(stage) .. ": body=nil") return end
    local asn, onFloor, knocked, fallFront, fakeDead, crawler, sitting = "?", "?", "?", "?", "?", "?", "?"
    local bump, fallVar, x, y, z = "?", "?", "?", "?", "?"
    local sqTxt = "?"
    pcall(function() asn = tostring(body:getActionStateName()) end)
    pcall(function() onFloor = tostring(body:isOnFloor()) end)
    pcall(function() knocked = tostring(body:isKnockedDown()) end)
    pcall(function() fallFront = tostring(body:isFallOnFront()) end)
    pcall(function() fakeDead = tostring(body:isFakeDead()) end)
    if type(body.isCrawler) == "function" then pcall(function() crawler = tostring(body:isCrawler()) end) end
    pcall(function() sitting = tostring(body:isSitting()) end)
    pcall(function() bump = tostring(body:getBumpType()) end)
    pcall(function() fallVar = tostring(body:getVariableBoolean("fallonfront")) end)
    pcall(function() x, y, z = body:getX(), body:getY(), body:getZ() end)
    pcall(function()
        local sq = body:getCurrentSquare()
        if sq == nil then sqTxt = "nil" return end
        local floor, free, veh, water = "?", "?", "?", "?"
        pcall(function() floor = tostring(sq:getFloor() ~= nil) end)
        pcall(function() free = tostring(sq:isFree(false)) end)
        pcall(function() veh = tostring(sq:isVehicleIntersecting()) end)
        pcall(function() water = tostring(sq:isWaterSquare()) end)
        sqTxt = string.format("floor=%s free=%s veh=%s water=%s", floor, free, veh, water)
    end)
    log(string.format(
        "spawn diag %s: asn=%s onFloor=%s knocked=%s fallFront=%s fakeDead=%s crawler=%s sitting=%s bump=%s fallVar=%s pos=%.2f,%.2f,%.2f sq[%s] tick=%s zt=%s",
        tostring(stage), asn, onFloor, knocked, fallFront, fakeDead, crawler, sitting, bump, fallVar,
        tonumber(x) or -1, tonumber(y) or -1, tonumber(z) or -1, sqTxt,
        tostring(Bridge.tick), tostring(Bridge.zombieTicks)))
end

function Bridge.spawnZombie(px, py, pz)
    if BridgeParked ~= nil and BridgeParked.active then pcall(BridgeParked.exit, "spawn") end
    local red = BridgeData.owner()
    if red == nil then return "no player" end




    if Bridge.redDead(red) then return "owner dead" end
    if Bridge.alive() then return "already alive" end
    pcall(Bridge.pickStartGender)
    if BridgePregame ~= nil and type(BridgePregame.shouldWait) == "function"
        and BridgePregame.shouldWait(Bridge.store) then
        return "waiting for pregame appearance"
    end

    local x = math.floor(px or red:getX())
    local y = math.floor(py or red:getY())
    local z = math.floor(pz or red:getZ())
    local sx, sy, sz = Bridge.spawnSpot(x, y, z, px == nil)
    if sx ~= nil then
        x, y, z = sx, sy, sz
    elseif px == nil then
        x, y = x + 1, y + 1
    end

    if Bridge.mp then
        Bridge.spawnAsked = Bridge.time
        Bridge.askedNext = true
        sendClientCommand(red, "Bridge", "spawn", { x = x, y = y, z = z, newLife = Bridge.newLifePending == true or nil })
        return "spawn asked from server"
    end

    local failed = nil
    local created = nil
    local setupErr = nil
    local ok, err = pcall(function()

        local chance = BridgeData.isFemale(Bridge.store) and 100 or 0
        Bridge.creating = true
        log(string.format("spawn args: isCrawler=false isFallOnFront=false isFakeDead=false isKnockedDown=false isInvulnerable=false isSitting=false health=1 chance=%s outfit=%s",
            tostring(chance), tostring(BridgeBanditsCompat ~= nil and BridgeBanditsCompat.outfit() or "Naked")))
        local okAdd, list = pcall(addZombiesInOutfit, x, y, z, 1, (BridgeBanditsCompat ~= nil and BridgeBanditsCompat.outfit() or "Naked"), chance, false, false, false, false, false, false, 1)
        Bridge.creating = false
        if not okAdd then failed = "addZombiesInOutfit failed: " .. tostring(list) return end
        if list == nil or list:size() == 0 then failed = "addZombiesInOutfit returned nothing" return end
        local body = list:get(0)
        spawnDiag(body, "raw")
        pcall(BridgeVoice.ensure, body)
        created = body


        local bodySq = nil
        pcall(function() bodySq = body:getCurrentSquare() end)
        if bodySq == nil then
            pcall(function() body:removeFromWorld() end)
            failed = "new body has no square yet, removed; will try again"
            return
        end



        if BridgeRemnant ~= nil then pcall(function() BridgeRemnant.mark(body) end) end


        Bridge.body = body
        Bridge.kind = "zombie"
        Bridge.clearSpeechOverlay()
        Bridge.noteSpawned()
        pcall(function() body:setVariable(CFG.BODY.VAR, true) end)
        Bridge.hideBody(body, true)
        Bridge.hiddenSince = Bridge.tick
        Bridge.hiddenTicks = Bridge.zombieTicks
        Bridge.floorStuck = 0
        Bridge.floorTier = 0
        Bridge.createdTime = Bridge.time
        Bridge.target = nil


        local okSetup, errSetup = pcall(function()
            humanize(body)
            BridgeMove.reset(nil)
            BridgeFight.reset(nil)


            if not Bridge.parked and Bridge.sleepParked == nil and Bridge.claimParked == nil then BridgeFight.applyStamina(Bridge.store) end
            Bridge.applyStoredMode()
        end)
        if not okSetup then
            setupErr = tostring(errSetup)
            pcall(function()
                body:setNoTeeth(true)
                body:setUseless(true)
                body:setTarget(nil)
                body:clearAggroList()
                body:setInvulnerable(true)
                body:setGodMod(true)
            end)
        end
        spawnDiag(Bridge.body, "humanized")
    end)
    if not ok or failed ~= nil then
        if created ~= nil and Bridge.body ~= created then
            pcall(function() Bridge.unhumanize(created) end)
            pcall(function() created:removeFromSquare() end)
            pcall(function() created:removeFromWorld() end)
        end
        if setupErr ~= nil then warn("companion setup failed: " .. tostring(setupErr)) end
        return "spawn zombie failed: " .. tostring(failed or err)
    end

    if Bridge.store ~= nil then
        pcall(function()
            Bridge.store.bodyId = Bridge.body:getPersistentOutfitID()
            Bridge.store.onlineId = nil
        end)
    end

    local okDress, dressRes = pcall(function() return dress(Bridge.body) end)
    if not okDress then dressRes = "dress failed: " .. tostring(dressRes) end
    if okDress and type(Bridge.store) == "table" then
        local fur = Bridge.store.pregameFur
        if type(fur) == "string" and fur ~= "" and fur ~= "Hooman"
            and BridgeAppearance ~= nil and type(BridgeAppearance.setFur) == "function" then
            pcall(BridgeAppearance.setFur, fur)
        end
        if fur ~= nil then Bridge.store.pregameFur = nil end
    end

    spawnDiag(Bridge.body, "dressed")

    return string.format("spawned zombie at %d %d %d, %s", x, y, z, tostring(dressRes))
end

function Bridge.spawnPlayer()
    local red = BridgeData.owner()
    if red == nil then return "no player" end
    if Bridge.alive() then return "already alive" end

    local cell = getCell()
    if cell == nil then return "no cell" end

    local x = red:getX() + 1
    local y = red:getY() + 1
    local z = red:getZ()

    local ok, err = pcall(function()
        local desc = SurvivorFactory.CreateSurvivor()
        local body = IsoPlayer.new(cell, desc, x, y, z)
        body:setUsername(Bridge.companionName())
        body:setSceneCulled(false)
        pcall(function() body:setNpc(true) end)

        local square = cell:getGridSquare(x, y, z)
        if square ~= nil then
            body:setCurrent(square)
        else
            body:setCurrentSquareFromPosition()
        end

        pcall(function() cell:addMovingObject(body) end)
        pcall(function() cell:addToProcessIsoObject(body) end)

        Bridge.body = body
        Bridge.kind = "player"
        Bridge.clearSpeechOverlay()
        Bridge.noteSpawned()
    end)

    if not ok then return "spawn player failed: " .. tostring(err) end
    return string.format("spawned player at %.1f %.1f %.0f", x, y, z)
end

function Bridge.despawn(skipSave)
    if BridgeHorse ~= nil and type(BridgeHorse.release) == "function" then pcall(BridgeHorse.release, "despawn", false) end
    Bridge.clearSpeechOverlay()
    if not Bridge.mp and Bridge.alive() then
        pcall(function() if BridgeTask ~= nil and BridgeTask.closeOpenedDoors ~= nil then BridgeTask.closeOpenedDoors() end end)
    end
    pcall(function() BridgeWash.stop("despawn") end)
    if Bridge.alive() then pcall(function() BridgeFight.persistStamina(Bridge.store) end) end
    if not skipSave and Bridge.alive() and Bridge.kind == "zombie"
            and type(Bridge.saveOutfitForRebuild) == "function" then
        pcall(function() Bridge.saveOutfitForRebuild() end)
    end
    if Bridge.mp then
        Bridge.restoreRed()
        local id = Bridge.store and Bridge.store.bodyId or nil
        local items = Bridge.rebuildSnap
        log("despawn ask id=" .. tostring(id) .. " byCommand=" .. tostring(Bridge.despawnByCommand == true)
            .. " mine=" .. tostring(Bridge.body ~= nil))
        Bridge.companionCensus("despawn ask")
        pcall(function()
            sendClientCommand(BridgeData.owner(), "Bridge", "despawn",
                { byCommand = Bridge.despawnByCommand == true, id = id, items = BridgeItems.store(items) })
        end)
        Bridge.rebuildSnap = nil


        Bridge.released = Bridge.store and Bridge.store.bodyId or nil
        Bridge.releasedTick = Bridge.time
        Bridge.releasedByCommand = Bridge.despawnByCommand == true
        if Bridge.body ~= nil then Bridge.seen[Bridge.body] = nil end





        local mine = Bridge.body
        if mine ~= nil then
            pcall(function() Bridge.unhumanize(mine) end)
            pcall(function() mine:removeFromSquare() end)
            pcall(function() mine:removeFromWorld() end)
            log("own body object removed on client")
        end
        Bridge.body = nil
        Bridge.staleSweepWanted = true
        Bridge.kind = nil
        Bridge.hiddenSince = nil
        Bridge.holdPos = nil
        Bridge.follow = false
        BridgeMove.reset(nil)
        BridgeFight.reset(nil)


        if not Bridge.parked and Bridge.sleepParked == nil and Bridge.claimParked == nil then BridgeFight.resetFatigue() end
        return "despawn asked from server"
    end
    if Bridge.body == nil then return "no body" end
    Bridge.restoreRed()
    local dying = Bridge.body






    local wasId = Bridge.touched[dying]
    local taken = reusedBody(dying)



    if taken then
        local still = false
        pcall(function() still = dying:getVariableBoolean(CFG.BODY.VAR) == true end)
        if still then
            taken = false
            log("despawn: outfit id changed by someone else, the object is still hers: removed as usual")
        end
    end
    local ok, err = pcall(function()
        if taken then
            local nowId = nil
            pcall(function() nowId = dying:getPersistentOutfitID() end)


            release(dying, nowId == 0)
            log(string.format("body was already taken by the game (population): id=%s now=%s at %.1f %.1f %.0f",
                tostring(wasId), tostring(nowId), dying:getX(), dying:getY(), dying:getZ()))
            return
        end
        pcall(function() if dying:getVehicle() ~= nil then BridgeMove.exitCar(dying) end end)

        if Bridge.store ~= nil and Bridge.kind == "zombie" then
            pcall(function()
                BridgeData.notePrevBody(Bridge.store, dying:getPersistentOutfitID(),
                    dying:getX(), dying:getY(), dying:getZ(), false)
            end)
        end

        Bridge.unhumanize(dying)
        dying:removeFromSquare()
        dying:removeFromWorld()
    end)
    if Bridge.store ~= nil then Bridge.store.bodyId, Bridge.store.onlineId = nil, nil end
    Bridge.body = nil
    Bridge.staleSweepWanted = true
    Bridge.kind = nil
    Bridge.hiddenSince = nil
    Bridge.holdPos = nil
    Bridge.walkTypeSet = nil
    Bridge.follow = false
    Bridge.mode = "follow"
    if Bridge.despawnByCommand then Bridge.parked = false end
    Bridge.pose = nil
    Bridge.target = nil
    BridgeMove.reset(nil)
    BridgeFight.reset(nil)
    if not ok then return "despawn with errors: " .. tostring(err) end
    return "despawned"
end

function Bridge.goneCheck()
    if not Bridge.alive() or Bridge.kind ~= "zombie" or Bridge.mp then
        Bridge.goneChecks = nil
        return "not driven"
    end
    if Bridge.goneBody ~= Bridge.body then
        Bridge.goneBody = Bridge.body
        Bridge.goneChecks = nil
        Bridge.goneFarLogged = nil
    end
    local inList, square = true, nil
    pcall(function() inList = getCell():getZombieList():contains(Bridge.body) end)
    pcall(function() square = Bridge.body:getCurrentSquare() end)
    if inList then
        Bridge.goneChecks = nil
        if square == nil then log("body in cell list without a square") end

        if Bridge.spawnBackoff ~= nil and Bridge.createdTime ~= nil and Bridge.time - Bridge.createdTime > CFG.BACKOFF.RESET then
            Bridge.spawnBackoff = nil
        end
        return "in world"
    end
    log(string.format("body not in world: inCellList=false square=%s", tostring(square ~= nil)))
    Bridge.goneChecks = (Bridge.goneChecks or 0) + 1




    if Bridge.goneChecks >= 2 and (Bridge.hiddenSince == nil or Bridge.tick - Bridge.hiddenSince > 180) then
        return Bridge.bodyGone()
    end
    return "not in list"
end

function Bridge.bodyGone()
    local gone = Bridge.body
    if gone == nil then return "no body" end
    local near = false
    pcall(function()
        local red = BridgeData.owner()
        if red == nil or red:getVehicle() ~= nil then return end
        local dx, dy = gone:getX() - red:getX(), gone:getY() - red:getY()
        near = dx * dx + dy * dy <= 30 * 30
    end)
    if not near then
        if not Bridge.goneFarLogged then
            Bridge.goneFarLogged = true
            log("body not in world, player far or in a vehicle: left to the population path")
        end
        Bridge.goneChecks = nil
        return "far"
    end




    local fresh = nil
    pcall(function() fresh = BridgeInventory.encode(BridgeInventory.snapshot(gone)) end)
    local saved = nil
    pcall(function() saved = outfitStore().items end)
    if fresh ~= nil and fresh == "" and saved ~= nil and saved ~= "" then
        log("body was stripped before removal: keeping the last saved outfit")
    else
        pcall(function() Bridge.saveOutfit(fresh) end)
    end

    pcall(function() BridgeHeal.stop("body gone") end)
    pcall(function() BridgeWash.stop("body gone") end)
    pcall(function() Bridge.restoreRed() end)

    pcall(function() Bridge.unhumanize(gone, true) end)
    if Bridge.store ~= nil then Bridge.store.bodyId, Bridge.store.onlineId = nil, nil end
    Bridge.body = nil
    Bridge.staleSweepWanted = true
    Bridge.kind = nil
    Bridge.hiddenSince = nil
    Bridge.holdPos = nil
    Bridge.walkTypeSet = nil
    Bridge.pose = nil
    Bridge.target = nil
    Bridge.goneChecks = nil
    pcall(function() BridgeMove.reset(nil) end)
    pcall(function() BridgeFight.reset(nil) end)


    local age = Bridge.createdTime ~= nil and (Bridge.time - Bridge.createdTime) or nil
    Bridge.createdTime = nil
    if age ~= nil and age < CFG.GONE_SOON then
        Bridge.spawnBackoff = math.min((Bridge.spawnBackoff or (CFG.BACKOFF.FIRST / 2)) * 2, CFG.BACKOFF.MAX)
        Bridge.startTick = Bridge.time
        log(string.format("body removed %.1f s after creation: something clears zombies here, next attempt in %d s",
            age / 60, math.floor((CFG.APPEAR_DELAY + Bridge.spawnBackoff) / 60)))
    end
    log("body removed by another mod: she comes back from the saved outfit")
    return "gone"
end

function Bridge.autoTeleportAllowed()
    if not Bridge.follow or Bridge.mode ~= "follow" then return false end
    if BridgeTask ~= nil and BridgeTask.active == true then return false end
    if BridgeCar ~= nil and BridgeCar.taskHold == true then return false end
    return true
end

function Bridge.teleportToRed(prefer)
    local red = BridgeData.owner()
    if red == nil then return "no player" end
    if BridgeHorse ~= nil and type(BridgeHorse.blocksFollow) == "function" and BridgeHorse.blocksFollow() then
        return "riding"
    end
    if not Bridge.drivable() then return "no body or driven by another client" end
    Bridge.pose = nil
    if BridgeGunfight ~= nil and type(BridgeGunfight.interruptReload) == "function" then
        pcall(function() BridgeGunfight.interruptReload(Bridge.body, "teleport", true) end)
    end
    if BridgeGunfight ~= nil and type(BridgeGunfight.clearManualEjectHold) == "function" then
        pcall(function() BridgeGunfight.clearManualEjectHold() end)
    end
    if BridgeGunfight ~= nil then
        BridgeGunfight.ejectOnly = false
        BridgeGunfight.ejectItemId = nil
        BridgeGunfight.ejectItem = nil
        BridgeGunfight.ejectDesc = nil
        BridgeGunfight.ejectFamily = nil
        BridgeGunfight.ejectApplied = false
    end
    pcall(function()
        if BridgeGunfight ~= nil and type(BridgeGunfight.hasGun) == "function" and BridgeGunfight.hasGun()
            and type(BridgeGunfight.stow) == "function" then
            BridgeGunfight.stow(Bridge.body)
        end
    end)



    local square = nil
    if prefer ~= nil and teleportSquareOk(prefer, red:getCurrentSquare()) then square = prefer end
    if square == nil then pcall(function()
        local cell = getCell()
        local rx, ry, rz = math.floor(red:getX()), math.floor(red:getY()), math.floor(red:getZ())
        local redSq = cell:getGridSquare(rx, ry, rz)

        pcall(function()
            local zones = BridgeMove.seatZones(red)
            if zones == nil then return end
            local spot = BridgeMove.seatSpot(red, zones, red:getX(), red:getY(), nil, nil)
            if spot ~= nil then
                square = cell:getGridSquare(spot.x, spot.y, zones.z)
                log(string.format("teleport: player %s, to %d,%d (ring %d)", zones.why, spot.x, spot.y, spot.ring))
            end
        end)
        local spots = { {1, 0}, {-1, 0}, {0, 1}, {0, -1}, {1, 1}, {-1, -1}, {1, -1}, {-1, 1} }
        for i = 1, square == nil and #spots or 0 do
            local sq = cell:getGridSquare(rx + spots[i][1], ry + spots[i][2], rz)

            if teleportSquareOk(sq, redSq) then square = sq break end
        end
        if square == nil then
            local sq = cell:getGridSquare(rx, ry, rz)
            if teleportSquareOk(sq, redSq) then square = sq end
        end
    end) end
    if square == nil then return "teleport failed: no safe square near player" end

    local x, y = square:getX() + 0.5, square:getY() + 0.5
    local moved = pcall(function()
        Bridge.body:setX(x)
        Bridge.body:setY(y)
        Bridge.body:setZ(square:getZ())
    end)
    pcall(function() Bridge.body:setLastX(x) end)
    pcall(function() Bridge.body:setLastY(y) end)
    local attached = pcall(function() Bridge.body:setCurrent(square) end)
    if not attached then
        pcall(function() Bridge.body:setCurrentSquareFromPosition() end)
    end


    BridgeMove.reset(Bridge.body)
    if BridgeRoute ~= nil then BridgeRoute.reset() end
    BridgeFight.reset(Bridge.body)
    Bridge.holdPos = nil

    if not moved then return "teleport failed: cannot set position" end
    Bridge.result = "teleported to player"
    log("teleported to player")
    return "teleported"
end

function Bridge.teleportTo(x, y, z)
    if Bridge.body == nil then return "no body" end
    local square = nil
    pcall(function() square = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z)) end)
    local moved = pcall(function()
        Bridge.body:setX(x)
        Bridge.body:setY(y)
        Bridge.body:setZ(z)
    end)
    pcall(function() Bridge.body:setLastX(x) end)
    pcall(function() Bridge.body:setLastY(y) end)
    local attached = false
    if square ~= nil then attached = pcall(function() Bridge.body:setCurrent(square) end) end
    if not attached then pcall(function() Bridge.body:setCurrentSquareFromPosition() end) end
    pcall(function() BridgeMove.reset(Bridge.body) end)
    pcall(function() BridgeRoute.reset() end)
    pcall(function() BridgeFight.reset(Bridge.body) end)
    Bridge.holdPos = nil
    if not moved then return "teleport failed: cannot set position" end
    Bridge.result = string.format("teleported to %.1f,%.1f,%.1f", x, y, z)
    log(Bridge.result)
    return Bridge.result
end

function Bridge.ensurePresent()
    local red = BridgeData.owner()
    if red == nil then return end
    local okDead, deadRed = pcall(function() return red:isDead() end)
    if not okDead or deadRed then return end


    local complete = nil
    pcall(function() complete = red:getModData().SpawnSelectorComplete end)
    if Bridge.spawnSelectorStaging(red) then
        Bridge.ssComplete = complete
        Bridge.startTick = Bridge.time
        if Bridge.every(120) then log("companion waits: Spawn Selector staging area, zombies are removed there") end
        return
    end

    if complete == true and Bridge.ssComplete == false then Bridge.arrivalHoldStart("spawn point confirmed") end
    Bridge.ssComplete = complete
    if Bridge.arrivalHold ~= nil then
        local left = Bridge.arrivalHold - Bridge.nowMs()
        if left > 0 then
            Bridge.startTick = Bridge.time
            if Bridge.every(120) then
                log(string.format("companion waits: Spawn Selector removes zombies around the arrival point, %.1f s left", left / 1000))
            end
            return
        end
        Bridge.arrivalHold = nil

        Bridge.startTick = Bridge.time - CFG.APPEAR_DELAY
        log("Spawn Selector arrival safety is over: companion appears now")
    end


    local sqNow, sx, sy, sz = nil, -1, -1, -1
    pcall(function() sqNow = red:getCurrentSquare() end)
    if sqNow ~= nil then
        pcall(function() sx, sy, sz = sqNow:getX(), sqNow:getY(), sqNow:getZ() end)
        local w = Bridge.squareWatch
        if w == nil or w.sq ~= sqNow then
            local same = w ~= nil and w.x == sx and w.y == sy and w.z == sz
            Bridge.squareWatch = { sq = sqNow, x = sx, y = sy, z = sz, since = Bridge.time }
            if same then
                Bridge.startTick = Bridge.time
                if Bridge.every(120) then log("companion waits: the world under the player is being rebuilt") end
                return
            end
        end
    end
    if Bridge.startTick == nil then Bridge.startTick = Bridge.time return end

    if (Bridge.time - Bridge.startTick) < CFG.APPEAR_DELAY + (Bridge.spawnBackoff or 0) then return end



    local sq = nil
    pcall(function() sq = red:getCurrentSquare() end)
    if sq == nil then
        Bridge.startTick = Bridge.time
        if Bridge.every(120) then log("companion waits: player has no square yet") end
        return
    end

    local paused = false
    pcall(function() paused = UIManager.getSpeedControls():getCurrentGameSpeed() == 0 end)
    if paused then
        Bridge.startTick = Bridge.time
        if Bridge.every(120) then log("companion waits: game is paused") end
        return
    end


    local st = Bridge.store
    if st == nil or BridgeData.me() == nil or not BridgeData.wants(st) then return end
    if Bridge.alive() or Bridge.parked or Bridge.sleepParked ~= nil or Bridge.claimParked ~= nil or Bridge.respawnAt ~= nil
        or Bridge.spawnAsked ~= nil or Bridge.leaveAt ~= nil or Bridge.stash ~= nil then return end

    if Bridge.mp and (not Bridge.gotData or st.bodyId ~= nil or Bridge.released ~= nil) then return end



    if BridgeData.modeOf(st) ~= "follow" then
        local wx, wy, wz = st.waitX, st.waitY, st.waitZ
        if st.lastBodyX ~= nil and st.lastBodyY ~= nil then
            wx, wy, wz = st.lastBodyX, st.lastBodyY, st.lastBodyZ
        end
        if wx ~= nil then
            local dx, dy = red:getX() - wx, red:getY() - wy
            if math.sqrt(dx * dx + dy * dy) > CFG.HOME.NEAR or math.abs(red:getZ() - (wz or 0)) > 3 then return end
            Bridge.homeParked = false
            pcall(Bridge.dropLostBody)
            local res = Bridge.spawnZombie(wx, wy, wz)
            log("companion back at last place: " .. tostring(res))
            return
        end
    end

    if red:getVehicle() ~= nil then
        if Bridge.mode == "follow" then pcall(function() BridgeCar.markInside(red, "appears in his car") end) end
        return
    end
    Bridge.greetOnReveal = true
    pcall(Bridge.dropLostBody)
    local res = Bridge.spawnZombie()
    log("companion appears: " .. tostring(res))
end

local function staleNear(spots, z, radius)
    if spots == nil or z == nil then return false end
    local x, y, zz = nil, nil, nil
    pcall(function() x, y, zz = z:getX(), z:getY(), z:getZ() end)
    if x == nil or y == nil then return false end
    for _, s in ipairs(spots) do
        local e = s.e
        if e.x ~= nil and e.y ~= nil and math.abs(zz - (e.z or 0)) < 1.0 then
            local dx, dy = x - e.x, y - e.y
            if math.sqrt(dx * dx + dy * dy) <= radius then return true end
        end
    end
    return false
end

local function staleRemove(z)
    if z == nil then return false end
    pcall(function() Bridge.unhumanize(z, true) end)
    pcall(function() z:removeFromSquare() end)
    pcall(function() z:removeFromWorld() end)
    return true
end

function Bridge.sweepStaleBodies(reason)
    if Bridge.mp then return 0 end
    local prev, spots = {}, {}
    pcall(function()
        prev, spots = BridgeData.prevIndex(Bridge.world and Bridge.world.players, BridgeData.prevNow())
    end)
    local n = 0
    local toRemove = {}
    pcall(function()
        local cell = getCell()
        if cell == nil then return end
        local list = cell:getZombieList()
        if list == nil then return end
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and z ~= Bridge.body then
                local pid = zombieOutfitId(z)
                if pid ~= nil then
                    local marked = BridgeRemnant ~= nil
                        and BridgeRemnant.hasMark(pid) == true
                        and type(BridgeRemnant.isIssued) == "function"
                        and BridgeRemnant.isIssued(pid) == true
                    local candidate = marked or (prev[pid] ~= nil and staleNear(spots, z, 10))
                    if not candidate then
                        local mdFlag = false
                        local varBody = zombieBodyVar(z) == true
                        if not varBody then
                            pcall(function()
                                local md = z:getModData()
                                mdFlag = md ~= nil and md.notAloneBody == true
                            end)
                        end
                        local varSurvivor = false
                        if not mdFlag and not varBody then
                            pcall(function() varSurvivor = z:getVariableBoolean("SurvivorNPC") == true end)
                        end
                        candidate = mdFlag or varBody or varSurvivor
                    end
                    if candidate then
                        local bx, by, bz = 0, 0, 0
                        pcall(function() bx, by, bz = z:getX(), z:getY(), z:getZ() end)
                        local dead, foreign, dragged, reanim = false, false, false, false
                        pcall(function() dead = z:isDead() == true end)
                        pcall(function() foreign = BridgeData.foreign(z) == true end)
                        pcall(function() dragged = BridgeData.dragged(z) == true end)
                        pcall(function() reanim = z:isReanimatedPlayer() == true end)
                        if not dead and not foreign and not dragged and not reanim then
                            toRemove[#toRemove + 1] = { body = z, pid = pid, x = bx, y = by, z = bz }
                        end
                    end
                end
            end
        end
    end)
    for _, e in ipairs(toRemove) do
        if staleRemove(e.body) then
            n = n + 1
            if n == 1 then
                log(string.format("stale sweep %s: first body id=%s at %.1f %.1f %.0f",
                    tostring(reason), tostring(e.pid), e.x, e.y, e.z))
            end
        end
    end
    return n
end

local function pruneStaleIds()
    local ids = Bridge.staleIds
    if ids == nil then return end
    local n = 0
    for _ in pairs(ids) do n = n + 1 end
    if n <= CFG.STALE.ID_CAP then return end
    local cutoff = (Bridge.time or 0) - 3600
    for id, at in pairs(ids) do
        if (tonumber(at) or 0) < cutoff then
            ids[id] = nil
            n = n - 1
        end
    end
    while n > CFG.STALE.ID_CAP do
        local oldestId, oldestAt = nil, nil
        for id, at in pairs(ids) do
            local t = tonumber(at) or 0
            if oldestAt == nil or t < oldestAt then
                oldestId, oldestAt = id, t
            end
        end
        if oldestId == nil then break end
        ids[oldestId] = nil
        n = n - 1
    end
end

function Bridge.restartPass()
    if Bridge.mp then return 0 end
    local prev, spots = {}, {}
    pcall(function()
        prev, spots = BridgeData.prevIndex(Bridge.world and Bridge.world.players, BridgeData.prevNow())
    end)
    local seenBefore = Bridge.restartSeen or {}
    local seenNow = {}
    local active = {}
    for _, s in ipairs(spots) do
        local e = s.e
        if e.s == true then
            local loaded = false
            if e.x ~= nil and e.y ~= nil then
                pcall(function()
                    local cell = getCell()
                    if cell ~= nil then
                        loaded = cell:getGridSquare(math.floor(e.x), math.floor(e.y), math.floor(e.z or 0)) ~= nil
                    end
                end)
            end
            if loaded then active[#active + 1] = e end
        end
    end
    local best, bestD = {}, {}
    if #active > 0 then
        pcall(function()
            local cell = getCell()
            if cell == nil then return end
            local list = cell:getZombieList()
            if list == nil then return end
            for i = 0, list:size() - 1 do
                local z = list:get(i)
                if z ~= nil and z ~= Bridge.body then
                    local zx, zy, zz = nil, nil, nil
                    pcall(function() zx, zy, zz = z:getX(), z:getY(), z:getZ() end)
                    if zx ~= nil then
                        for k, e in ipairs(active) do
                            if math.abs(zz - (e.z or 0)) < 1.0 then
                                local dx, dy = zx - e.x, zy - e.y
                                local d = math.sqrt(dx * dx + dy * dy)
                                if d <= 1.5 and (bestD[k] == nil or d < bestD[k]) then
                                    best[k], bestD[k] = z, d
                                end
                            end
                        end
                    end
                end
            end
        end)
    end
    local n = 0
    local used = {}
    for k, e in ipairs(active) do
        local found = best[k]
        if found ~= nil and used[found] then found = nil end
        if found ~= nil then
            local dead, foreign, dragged, reanim = false, false, false, false
            pcall(function() dead = found:isDead() == true end)
            pcall(function() foreign = BridgeData.foreign(found) == true end)
            pcall(function() dragged = BridgeData.dragged(found) == true end)
            pcall(function() reanim = found:isReanimatedPlayer() == true end)
            if not dead and not foreign and not dragged and not reanim then
                local bx, by, bz = 0, 0, 0
                pcall(function() bx, by, bz = found:getX(), found:getY(), found:getZ() end)
                if staleRemove(found) then
                    n = n + 1
                    used[found] = true
                    e.s = nil
                    log(string.format("restart pass: removed body id=%s at %.1f %.1f %.0f",
                        tostring(e.pid), bx, by, bz))
                end
            end
        end
        if e.s == true then
            local seen = seenBefore[e] or Bridge.time
            if Bridge.time - seen >= 300 then
                e.s = nil
                log("restart note id=" .. tostring(e.pid) .. " expired without a body")
            else
                seenNow[e] = seen
            end
        end
    end
    Bridge.restartSeen = seenNow
    return n
end

function Bridge.dropStale(id, oid, x, y, z)
    local n = 0
    if id == nil and oid == nil and x == nil then return 0 end
    pcall(function()
        local list = getCell():getZombieList()
        if list == nil then return end
        local byId, byOid = {}, {}
        local best, bestD = nil, nil
        for i = 0, list:size() - 1 do
            local b = list:get(i)
            if b ~= nil and b ~= Bridge.body then
                local bid = nil
                pcall(function() bid = b:getPersistentOutfitID() end)
                if id ~= nil and bid == id then
                    byId[#byId + 1] = b
                else
                    local oidMatch = false
                    if oid ~= nil then
                        local boid = nil
                        pcall(function() boid = b:getOnlineID() end)
                        oidMatch = boid ~= nil and boid == oid
                        if oidMatch then byOid[#byOid + 1] = b end
                    end
                    if not oidMatch and x ~= nil and y ~= nil and z ~= nil then
                        local bx, by, bz = b:getX(), b:getY(), b:getZ()
                        if math.abs(bz - z) < 1.0 then
                            local dx, dy = bx - x, by - y
                            local d = math.sqrt(dx * dx + dy * dy)
                            if d <= 2 and (bestD == nil or d < bestD) then best, bestD = b, d end
                        end
                    end
                end
            end
        end
        local found = byId
        local how = "id"
        if #found == 0 then found = byOid; how = "oid" end
        if #found == 0 and best ~= nil then found = { best }; how = "position" end
        Bridge.companionCensus("stale sweep id=" .. tostring(id))
        for _, b in ipairs(found) do
            local bid, boid, alpha, remote, marked, bx, by, bz = -1, -1, -1, false, false, 0, 0, 0
            pcall(function() bid = b:getPersistentOutfitID() end)
            pcall(function() boid = b:getOnlineID() end)
            pcall(function() alpha = b:getAlpha(0) end)
            pcall(function() remote = b:isRemoteZombie() == true end)
            pcall(function() marked = b:getVariableBoolean(CFG.BODY.VAR) == true end)
            pcall(function() bx, by, bz = b:getX(), b:getY(), b:getZ() end)
            log(string.format("stale remove match=%s want id=%s oid=%s at=%s,%s,%s got id=%s oid=%s at %d,%d,%d alpha=%.2f remote=%s current=%s marked=%s",
                how, tostring(id), tostring(oid), tostring(x), tostring(y), tostring(z),
                tostring(bid), tostring(boid), math.floor(bx), math.floor(by), math.floor(bz),
                alpha, tostring(remote), tostring(b == Bridge.body), tostring(marked)))
            pcall(function() b:setUseless(true) end)
            pcall(function() b:setNoTeeth(true) end)
            pcall(function() b:setTarget(nil) end)
            pcall(function() b:clearAggroList() end)
            pcall(function() Bridge.unhumanize(b, true) end)
            pcall(function() b:removeFromSquare() end)
            pcall(function() b:removeFromWorld() end)
            pcall(function() if Bridge.seen ~= nil then Bridge.seen[b] = nil end end)
            pcall(function()
                if BridgeFight ~= nil then
                    if BridgeFight.target == b then
                        if type(BridgeFight.handoffMelee) == "function" then
                            pcall(BridgeFight.handoffMelee, nil, "body removed")
                        end
                    end
                    if BridgeFight.blacklist ~= nil then BridgeFight.blacklist[b] = nil end
                end
            end)
            n = n + 1
        end
        pcall(function()
            if BridgeZS ~= nil then BridgeZS.invalidate("cell") end
        end)
    end)
    return n
end

function Bridge.bodyInClientList(id)
    if id == nil then return false end
    local found = false
    pcall(function()
        local list = getCell():getZombieList()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and z:getPersistentOutfitID() == id then found = true break end
        end
    end)
    return found
end

function Bridge.companionBodies()
    local out = {}
    pcall(function()
        local list = getCell():getZombieList()
        if list == nil then return end
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil then
                local mine = false
                pcall(function() mine = z:getVariableBoolean(CFG.BODY.VAR) == true end)
                if mine then
                    local rec = { z = z, id = -1, oid = -1, alpha = -1, x = 0, y = 0, zz = 0,
                        remote = false, current = z == Bridge.body }
                    pcall(function() rec.id = z:getPersistentOutfitID() end)
                    pcall(function() rec.oid = z:getOnlineID() end)
                    pcall(function() rec.alpha = z:getAlpha(0) end)
                    pcall(function() rec.x, rec.y, rec.zz = z:getX(), z:getY(), z:getZ() end)
                    pcall(function() rec.remote = z:isRemoteZombie() == true end)
                    out[#out + 1] = rec
                end
            end
        end
    end)
    return out
end

function Bridge.companionCensus(tag)
    local list = Bridge.companionBodies()
    local parts = {}
    for i = 1, #list do
        local b = list[i]
        parts[#parts + 1] = string.format("%s%d id=%s oid=%s at %d,%d,%d a=%.2f%s",
            b.current and "*" or "", i, tostring(b.id), tostring(b.oid),
            math.floor(b.x), math.floor(b.y), math.floor(b.zz), b.alpha,
            b.remote and " remote" or "")
    end
    log(string.format("companion bodies %s: %d%s", tostring(tag), #list,
        #parts > 0 and (" | " .. table.concat(parts, " | ")) or ""))
    return list
end

local function lostReset()
    Bridge.lostId, Bridge.lostSince, Bridge.lostCall = nil, nil, nil
end

function Bridge.lostBodyCheck()
    local st = Bridge.store
    if not Bridge.mp or not Bridge.gotData or st == nil or st.bodyId == nil or not BridgeData.wants(st) then lostReset() return end

    if Bridge.alive() or Bridge.parked or Bridge.sleepParked ~= nil or Bridge.claimParked ~= nil or Bridge.leaveAt ~= nil
        or Bridge.released ~= nil or Bridge.respawnAt ~= nil or Bridge.stash ~= nil then lostReset() return end
    local red = BridgeData.owner()
    if red == nil then lostReset() return end
    local away = true
    pcall(function() away = red:isDead() or red:getVehicle() ~= nil or red:isAsleep() end)
    if away then lostReset() return end
    local waiting = BridgeData.modeOf(st) ~= "follow" and st.waitX ~= nil
    if waiting then

        local dx, dy = red:getX() - st.waitX, red:getY() - st.waitY
        if math.sqrt(dx * dx + dy * dy) > CFG.HOME.NEAR or math.abs(red:getZ() - (st.waitZ or 0)) > 3 then lostReset() return end
    end
    if Bridge.bodyInClientList(st.bodyId) then
        local marked = false
        local haveBody = Bridge.body ~= nil
        if haveBody then
            pcall(function() marked = Bridge.body:getVariableBoolean(CFG.BODY.VAR) == true end)
        end
        if marked or not haveBody then lostReset() return end
    end
    if Bridge.lostId ~= st.bodyId then
        Bridge.lostId = st.bodyId
        Bridge.lostSince = Bridge.time

        if Bridge.askedNext then Bridge.askedId, Bridge.askedNext = st.bodyId, nil end



        local asked = Bridge.askedId ~= nil and Bridge.askedId == st.bodyId
        local after = (asked or Bridge.newLifePending == true) and CFG.LOST.AFTER or CFG.LOST.EXISTED
        Bridge.lostNext = math.max(Bridge.lostNext or 0, Bridge.time + after)
    end



    if Bridge.lostCall then
        Bridge.lostCall = nil
        Bridge.lostNext = math.max(Bridge.time, (Bridge.lostSince or Bridge.time) + CFG.LOST.AFTER)
    end
    if Bridge.time < Bridge.lostNext then return end
    pcall(function()
        local marked = false
        if Bridge.body ~= nil then marked = Bridge.body:getVariableBoolean(CFG.BODY.VAR) == true end
        log(string.format("lostBodyCheck: id=%s alive=%s inList=%s marked=%s lostSince=%s lostTries=%s",
            tostring(st.bodyId), tostring(Bridge.alive()), tostring(Bridge.bodyInClientList(st.bodyId)),
            tostring(marked), tostring(Bridge.lostSince), tostring(Bridge.lostTries)))
    end)
    Bridge.lostTries = (Bridge.lostTries or 0) + 1
    Bridge.lostNext = Bridge.time + CFG.LOST.RETRY[math.min(Bridge.lostTries, #CFG.LOST.RETRY)]
    local x, y, z
    if waiting then
        x, y, z = math.floor(st.waitX), math.floor(st.waitY), math.floor(st.waitZ or 0)
    else
        local rx, ry, rz = math.floor(red:getX()), math.floor(red:getY()), math.floor(red:getZ())
        x, y, z = Bridge.spawnSpot(rx, ry, rz, true)
        if x == nil then x, y, z = rx + 1, ry + 1, rz end
    end
    local loaded = false
    pcall(function() loaded = getCell():getGridSquare(x, y, z) ~= nil end)
    log(string.format("body id=%s not driven for %.1f s, respawn ask %d at %d %d %d (square loaded=%s)",
        tostring(st.bodyId), (Bridge.time - Bridge.lostSince) / 60, Bridge.lostTries, x, y, z, tostring(loaded)))
    Bridge.companionCensus("lost " .. tostring(st.bodyId) .. " ask " .. tostring(Bridge.lostTries))
    Bridge.spawnAsked = Bridge.time
    Bridge.askedNext = true

    Bridge.staleIds = Bridge.staleIds or {}
    Bridge.staleIds[st.bodyId] = Bridge.time
    pruneStaleIds()

    pcall(function() sendClientCommand(red, "Bridge", "respawn", { id = st.bodyId, x = x, y = y, z = z, n = Bridge.lostTries,
        newLife = Bridge.newLifePending == true or nil }) end)
end

function Bridge.pullOnTeleport(red)
    red = red or BridgeData.owner()
    if red == nil then
        Bridge.redAt = nil
        return
    end
    local x, y = red:getX(), red:getY()
    local at = Bridge.redAt
    local px, py = nil, nil
    if at ~= nil then
        px, py = at.x, at.y
    else
        at = {}
        Bridge.redAt = at
    end
    at.x, at.y = x, y
    if px == nil then return end
    local dx, dy = x - px, y - py
    local d2 = dx * dx + dy * dy

    if d2 >= CFG.TELEPORT.JUMP * CFG.TELEPORT.JUMP and Bridge.spawnSelectorStagingAt(px, py) then
        Bridge.arrivalHoldStart("teleport from the Spawn Selector staging area")
    end
    if BridgeHorse ~= nil and type(BridgeHorse.blocksFollow) == "function" and BridgeHorse.blocksFollow() then return end
    if not Bridge.alive() or Bridge.kind ~= "zombie" then return end


    local far = false
    pcall(function()
        local bx, by = Bridge.body:getX() - x, Bridge.body:getY() - y
        far = bx * bx + by * by > CFG.TELEPORT.FAR * CFG.TELEPORT.FAR
    end)
    if d2 < CFG.TELEPORT.JUMP * CFG.TELEPORT.JUMP and not far then return end


    if Bridge.mode ~= "follow" then
        Bridge.parkAtHome()
        return
    end
    pcall(function() Bridge.saveOutfit() end)
    Bridge.despawn()
    Bridge.startTick = Bridge.time
    Bridge.result = "player jumped, body pulled"
    log(string.format("teleport: player jumped %.0f tiles (far=%s), body pulled", math.sqrt(d2), tostring(far)))
end

function Bridge.floorPullTick(red)
    red = red or BridgeData.owner()
    if red == nil then
        Bridge.floorPull, Bridge.floorMismatchSince = nil, nil
        Bridge.zPrev, Bridge.xyPrev = nil, nil
        return
    end

    local z, x, y = red:getZ(), red:getX(), red:getY()
    local prevZ = Bridge.zPrev
    local prevX = Bridge.xyPrev and Bridge.xyPrev.x or nil
    local prevY = Bridge.xyPrev and Bridge.xyPrev.y or nil
    local now = Bridge.tick
    local sig = Bridge.climbSignal(red)
    local pull = Bridge.floorPull

    if sig ~= nil then
        if pull == nil then
            local due = Bridge.ladderNearAt == nil or now >= Bridge.ladderNearAt
            if due then
                Bridge.ladderNearAt = now + CFG.LADDER.RETRY
                local hasLadder = false
                pcall(function()
                    hasLadder = BridgeLadder.near(prevX or x, prevY or y, prevZ or z, z)
                end)
                if sig == "rope" or hasLadder then
                    pull = {
                        fromZ = prevZ or z,
                        fromX = prevX or x,
                        fromY = prevY or y,
                        kind = hasLadder and "ladder" or "sheet rope",
                        seenAt = now,
                        endedAt = nil,
                        lastTryAt = nil,
                        failedLogged = nil,
                    }
                    Bridge.floorPull = pull
                    Bridge.ladderNearAt = nil
                    log(string.format("vertical: %s climb, z%.2f -> z%.2f (ladder evidence %s)",
                        pull.kind, pull.fromZ, z, tostring(hasLadder)))
                end
            end
        else
            pull.seenAt = now
            pull.endedAt = nil
        end
        Bridge.zPrev = z
        local prev = Bridge.xyPrev
        if prev == nil then prev = {} Bridge.xyPrev = prev end
        prev.x, prev.y = x, y
        return
    end

    Bridge.ladderNearAt = nil
    pull = Bridge.floorPull
    if pull == nil and prevZ ~= nil and math.abs(z - prevZ) >= 0.9 then
        local hasLadder = false
        pcall(function()
            hasLadder = BridgeLadder.near(prevX or x, prevY or y, prevZ, z)
        end)
        if hasLadder then
            pull = {
                fromZ = prevZ,
                fromX = prevX or x,
                fromY = prevY or y,
                kind = "ladder",
                seenAt = now,
                endedAt = now,
                lastTryAt = nil,
                failedLogged = nil,
            }
            Bridge.floorPull = pull
            log(string.format("vertical: ladder floor jump, z%.2f -> z%.2f", prevZ, z))
        end
    end

    if Bridge.floorPull == nil then
        local body = Bridge.body
        local mismatch = false
        local bodyZ = nil
        if body ~= nil and Bridge.mode == "follow" and Bridge.drivable() then
            pcall(function() bodyZ = body:getZ() end)
            mismatch = bodyZ ~= nil and math.abs(z - bodyZ) >= 0.9
        end
        local stairs = false
        if mismatch then
            pcall(function()
                stairs = Bridge.onStairs(red:getCurrentSquare())
                    or Bridge.onStairs(body:getCurrentSquare())
            end)
        end
        if mismatch and not stairs and (Bridge.walk60 or 0) < CFG.MISMATCH.STILL then
            if Bridge.floorMismatchSince == nil then
                Bridge.floorMismatchSince = now
                if Bridge.verbose then
                    log(string.format("vertical: mismatch start z=%.2f bodyZ=%.2f stairs=%s walk60=%.2f",
                        z, bodyZ or -1, tostring(stairs), Bridge.walk60 or 0))
                end
            end
            if now - Bridge.floorMismatchSince >= CFG.MISMATCH.TICKS then
                local route, down, ladder = nil, nil, nil
                pcall(function()
                    if BridgeLadder ~= nil and type(BridgeLadder.findRoute) == "function" then
                        route, down, ladder = BridgeLadder.findRoute(body, math.floor(z))
                    end
                end)
                if route ~= nil then
                    Bridge.floorPull = {
                        fromZ = body:getZ(),
                        fromX = body:getX(),
                        fromY = body:getY(),
                        kind = "ladder",
                        down = down,
                        route = route,
                        ladder = ladder,
                        seenAt = now,
                        endedAt = now,
                        lastTryAt = nil,
                        failedLogged = nil,
                    }
                    log(string.format("vertical: floor mismatch for %d ticks, ladder route down=%s (z=%.2f bodyZ=%.2f)",
                        CFG.MISMATCH.TICKS, tostring(down), z, bodyZ or -1))
                else
                    Bridge.floorPull = {
                        fromZ = body:getZ(),
                        fromX = body:getX(),
                        fromY = body:getY(),
                        kind = "floor",
                        seenAt = now,
                        endedAt = now,
                        lastTryAt = nil,
                        failedLogged = nil,
                    }
                    log(string.format("vertical: floor mismatch for %d ticks, pulling her (z=%.2f bodyZ=%.2f stairs=%s walk60=%.2f)",
                        CFG.MISMATCH.TICKS, z, bodyZ or -1, tostring(stairs), Bridge.walk60 or 0))
                end
                Bridge.floorMismatchSince = nil
            end
        else
            Bridge.floorMismatchSince = nil
        end
    else
        Bridge.floorMismatchSince = nil
    end

    pull = Bridge.floorPull
    if pull ~= nil then
        if pull.endedAt == nil then pull.endedAt = now end
        if now - pull.endedAt >= CFG.CLIMB.GRACE then
            if math.abs(z - pull.fromZ) < 0.9 then
                Bridge.floorPull = nil
            elseif now - pull.seenAt > CFG.MAX_PENDING then
                Bridge.floorPull = nil
                log("vertical: pull timed out")
            elseif Bridge.mode ~= "follow" and Bridge.mode ~= "wait" then
                Bridge.floorPull = nil
            elseif Bridge.mode == "wait" then
            elseif BridgeTask ~= nil and BridgeTask.active == true then
                Bridge.floorPull = nil
            elseif BridgeCar ~= nil and BridgeCar.busy() then
                Bridge.floorPull = nil
            else
                local playerReady = false
                pcall(function()
                    local moving = red:isPlayerMoving() == true
                    local inCar = red:getVehicle() ~= nil
                    local onStairs = Bridge.onStairs(red:getCurrentSquare())
                    playerReady = prevZ ~= nil and math.abs(z - prevZ) < 0.05
                        and not inCar and not onStairs
                        and (pull.kind == "ladder" or not moving)
                end)
                if not playerReady and not pull.settleLogged then
                    pull.settleLogged = true
                    log("vertical: waiting for player to finish the climb")
                elseif playerReady then
                    pull.settleLogged = nil
                end
                if playerReady and Bridge.autoTeleportAllowed() and Bridge.drivable()
                    and BridgeMove.cross == nil and BridgeMove.pendingClimb == nil then
                    if pull.lastTryAt == nil or now - pull.lastTryAt >= CFG.PULL_RETRY then
                        pull.lastTryAt = now
                        local handled = false
                        if pull.kind == "ladder" then
                            pcall(function() handled = BridgeLadder.tryFollowClimb(red, z, pull) == true end)
                        end
                        if not handled then
                            local result = Bridge.teleportToRed()
                            if result == "teleported" then
                                if pull.kind ~= "floor"
                                    and BridgeCallout ~= nil and type(BridgeCallout.climb) == "function" then
                                    pcall(function()
                                        BridgeCallout.climb(z >= pull.fromZ and "up" or "down")
                                    end)
                                end
                                Bridge.floorPull = nil
                                Bridge.floorMismatchSince = nil
                                if BridgeRoute ~= nil then BridgeRoute.reset() end
                            elseif not pull.failedLogged then
                                pull.failedLogged = true
                                log("vertical: pull failed: " .. tostring(result))
                            end
                        end
                    end
                end
            end
        end
    end

    Bridge.zPrev = z
    local prev = Bridge.xyPrev
    if prev == nil then prev = {} Bridge.xyPrev = prev end
    prev.x, prev.y = x, y
end

function Bridge.parkAtHome()
    if BridgeHorse ~= nil and type(BridgeHorse.blocksFollow) == "function" and BridgeHorse.blocksFollow() then return end
    if not Bridge.alive() or Bridge.kind ~= "zombie" or Bridge.mode == "follow" then return end
    local red = BridgeData.owner()
    if red == nil or dist2d(Bridge.body, red) <= CFG.HOME.FAR then return end
    local st = Bridge.store
    if st ~= nil and st.waitX == nil then
        st.waitX, st.waitY, st.waitZ = Bridge.body:getX(), Bridge.body:getY(), Bridge.body:getZ()
    end
    Bridge.saveOutfit()
    Bridge.homeParked = true
    Bridge.despawn()
    Bridge.result = "companion waits, player far"
    log(Bridge.result)
end

function Bridge.driveStart(route, gait)
    local red = BridgeData.owner()
    if red == nil then return "no player" end
    if route == "stop" then
        Bridge.drive = nil
        pcall(function() ISTimedActionQueue.clear(red) end)
        pcall(function() red:setRunning(false) red:setSneaking(false) end)
        return "drive stopped"
    end
    local items = CFG.DRIVE_ROUTES[route or ""]
    if route == "room" then


        local sq = red:getCurrentSquare()
        local building = sq and sq:getBuilding()
        if building == nil then return "drive room: stand inside a building" end
        local cell, z = getCell(), math.floor(red:getZ())
        local free = {}
        for dx = -8, 8 do
            for dy = -8, 8 do
                local s2 = cell:getGridSquare(math.floor(red:getX()) + dx, math.floor(red:getY()) + dy, z)
                if s2 ~= nil and s2:getBuilding() == building and s2:isFree(false) then
                    free[#free + 1] = { s2:getX() + 0.5 - red:getX(), s2:getY() + 0.5 - red:getY() }
                end
            end
        end
        if #free < 6 then return "drive room: too few free squares " .. #free end
        items = {}
        local px, py = 0, 0
        for i = 1, 10 do
            local pick = nil
            for try = 1, 40 do
                local c = free[ZombRand(#free) + 1]
                if (c[1] - px) ^ 2 + (c[2] - py) ^ 2 >= 9 then pick = c break end
            end
            if pick == nil then break end
            items[#items + 1] = { pick[1], pick[2] }
            px, py = pick[1], pick[2]
        end
        items[#items + 1] = { pause = 90 }
    end
    if items == nil then return "drive line|startstop|zigzag|circle|uturn|room walk|run|sneak | drive stop" end
    gait = gait or "walk"
    Bridge.drive = { items = items, idx = 1, gait = gait, ox = red:getX(), oy = red:getY(), oz = red:getZ(),
                     started = false, wait = 0, startTick = Bridge.tick }
    log("drive " .. route .. " " .. gait .. " from " .. string.format("%.1f %.1f", red:getX(), red:getY()))
    return "drive " .. route .. " " .. gait
end

function Bridge.driveStep()
    local dr = Bridge.drive
    if dr == nil then return end
    local red = BridgeData.owner()
    if red == nil then Bridge.drive = nil return end
    local item = dr.items[dr.idx]
    if item == nil then
        pcall(function() red:setRunning(false) red:setSneaking(false) end)
        log("drive done in " .. tostring(Bridge.tick - dr.startTick) .. " ticks")
        Bridge.drive = nil
        return
    end
    pcall(function()
        red:setSneaking(dr.gait == "sneak")
        red:setRunning(dr.gait == "run" and item.pause == nil)
    end)
    if item.pause ~= nil then
        dr.wait = dr.wait + 1
        if dr.wait >= item.pause then dr.idx, dr.wait, dr.started = dr.idx + 1, 0, false end
        return
    end
    if not dr.started then
        local ok, err = pcall(function()
            ISTimedActionQueue.add(ISPathFindAction:pathToLocationF(red, dr.ox + item[1], dr.oy + item[2], dr.oz))
        end)
        if not ok then
        if Bridge.warnReady("drive", 10) then warn("drive failed: " .. tostring(err)) end
        Bridge.drive = nil
        return
    end
        dr.started, dr.wait = true, 0
        return
    end
    dr.wait = dr.wait + 1
    local busy = true
    pcall(function() busy = ISTimedActionQueue.isPlayerDoingAction(red) end)

    if (not busy and dr.wait > 5) or dr.wait > 1200 then
        dr.idx, dr.wait, dr.started = dr.idx + 1, 0, false
    end
end

Bridge.pruneStaleIds = pruneStaleIds
