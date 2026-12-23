BridgeGunfight = BridgeGunfight or {}
local GF = BridgeGunfight
local U = GF.U
local M = GF.M
local C = GF.C
local GUN = C.GUN
local RELOAD = C.RELOAD
local PEEK = C.PEEK
local MELEE = C.MELEE
local FIRE = C.FIRE
local K = C.K

function BridgeGunfight.hasAmmo(body, forceMagPrep, items)
    body = body or BridgeGunfight.body
    local gun = BridgeGunfight.gun
    if body == nil or gun == nil then return false end
    local force = forceMagPrep == true
    local cached = GF._.presenceRead("ammoPresence", body, force, items)
    if cached ~= nil then return cached end
    local list = items or BridgeInventoryScan.items(body)
    local result = false
    if BridgeGunRules.hasReloadSource(body, gun, list) then
        result = true
    elseif GF._.hasMagProfile(gun)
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
    GF._.presenceWrite("ammoPresence", body, force, items, result)
    return result
end


function BridgeGunfight.hasPrepAmmo(body, items)
    body = body or BridgeGunfight.body
    local gun = BridgeGunfight.gun
    if body == nil or gun == nil then return false end
    local cached = GF._.presenceRead("prepPresence", body, false, items)
    if cached ~= nil then return cached end
    local list = items or BridgeInventoryScan.items(body)
    local result = false
    if BridgeGunRules.hasReloadSource(body, gun, list) then
        result = true
    elseif not GF._.hasMagProfile(gun) then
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
    GF._.presenceWrite("prepPresence", body, false, items, result)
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
    if GF._.hasMagProfile(gun) and not BridgeData.optionOf(Bridge.store, "gunMagCare") then return false end
    return BridgeGunfight.hasPrepAmmo(body) == true
end

function BridgeGunfight.reloadSourceReady(body)
    local gun = BridgeGunfight.gun
    if gun == nil then return false end
    local items = BridgeInventoryScan.items(body)
    local now = Bridge.time or 0
    local c = M.reloadReadyCache
    if c ~= nil and c.body == body and c.gunItem == BridgeGunfight.gunItem
            and c.rounds == (BridgeGunfight.rounds or 0) and c.items == items
            and c.at ~= nil and now - c.at < GF._.presenceTtl() then
        return c.value
    end
    local result = BridgeGunRules.hasReloadSource(body, gun, items)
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
    if gun.flash ~= false then flash(body) end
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


function GF._.isBowGun(gun)
    if type(gun) ~= "table" then return false end
    local compat = rawget(_G, "BridgeBowCompat")
    if compat ~= nil and type(compat.isBowDesc) == "function" then
        local ok, yes = pcall(compat.isBowDesc, gun)
        if ok then return yes == true end
    end
    return gun.sound == "BowRelease"
end

local function shotFx(body, gun, kind, target)
    local bow = GF._.isBowGun(gun)
    GF._.plant(body, bow and "NA_FireBow" or ("NA_Fire" .. kind))
    pcall(function() body:setVariable(FIRE.VAR, false) end)
    BridgeGunfight.fireUntil = (Bridge.time or 0) + FIRE.TICKS
    retainBump(body, bow and "NA_AimBow" or ("NA_Aim" .. kind))
    markStandHold(body)
    playShot(body, gun)
    local fx = rawget(_G, "BridgeShotFx")
    if fx ~= nil and type(fx.shot) == "function" then
        pcall(fx.shot, body, target, gun, kind)
    end
    local tx, ty = nil, nil
    if target ~= nil then pcall(function() tx, ty = target:getX(), target:getY() end) end
    if gun.smoke ~= false then smokeFx(body, tx, ty) end
end


local function loadableReserve(body, gun, items)
    if body == nil or gun == nil then return false end
    if items == nil then pcall(function() items = BridgeInventoryScan.items(body) end) end
    if GF._.hasMagProfile(gun) then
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
        if body ~= nil then pcall(function() items = BridgeInventoryScan.items(body) end) end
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
        and (not GF._.hasMagProfile(BridgeGunfight.gun) or BridgeData.optionOf(Bridge.store, "gunMagCare"))
    if usable and BridgeGunfight.body ~= nil then
        local items = BridgeInventoryScan.items(BridgeGunfight.body)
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


local function gunCandidates(body, red, primary, mode)
    local out = {}
    local range = BridgeGunfight.modeRange or (BridgeGunfight.gun and BridgeGunfight.gun.range) or 0
    if range <= 0 then return out end
    local cell = getCell()
    if cell == nil then return out end
    local friends = U.friendlies(body)
    local bz = body:getZ()
    local bx, by = body:getX(), body:getY()
    local list = M.pickState.nearForGun(body, range + 1.0, "gun.candidates")
    local listSize = list:size()
    local cands = {}
    for i = 0, listSize - 1 do
        local z = list:get(i)
        if z ~= nil and z ~= primary and GF._.targetOk(z, body, red)
            and math.abs(z:getZ() - bz) < 0.8 then
            local d = U.dist(body, z)
            if d <= range + 0.9
                and BridgeGunRules.targetVisible(body, red, z)
                and BridgeGunRules.friendlyInLine(body, z, friends) == nil then
                cands[#cands + 1] = { z = z, d = d }
            end
        end
    end
    if #cands == 0 then return out end
    if primary ~= nil and (mode == "pierce" or mode == "aty" or mode == "shotgun") then
        local px, py = primary:getX(), primary:getY()
        local pdx, pdy = px - bx, py - by
        local pd = math.sqrt(pdx * pdx + pdy * pdy)
        if pd < 0.001 then return out end
        local ux, uy = pdx / pd, pdy / pd
        local half = nil
        local cone = nil
        if mode == "aty" then
            local desc = BridgeGunfight.gun
            if desc ~= nil and BridgeGunRules.atyShotgun(desc) then
                half = BridgeGunRules.ATY_CORRIDOR_SHOTGUN
            else
                half = BridgeGunRules.ATY_CORRIDOR
            end
        elseif mode == "shotgun" then
            cone = BridgeGunRules.shotgunConeDot(BridgeGunfight.gun)
        end
        local kept = {}
        for _, c in ipairs(cands) do
            local dx, dy = c.z:getX() - bx, c.z:getY() - by
            local along = dx * ux + dy * uy
            local lateral = math.abs(dx * uy - dy * ux)
            local keep = false
            if mode == "pierce" then
                keep = along > pd + 0.3 and along <= range + 0.3
                    and lateral <= 0.35 + 0.05 * along
            elseif mode == "shotgun" then
                keep = c.d > 0.001 and (along / c.d) >= cone
            else
                keep = along > 0 and along <= range + 0.9 and lateral <= half
            end
            if keep then kept[#kept + 1] = c end
        end
        cands = kept
    end
    table.sort(cands, function(a, b) return a.d < b.d end)
    local n = #cands
    local first = math.min(n, K.PICK_RAY_MAX)
    for i = 1, first do
        local c = cands[i]
        local okClear, clearVal = pcall(GF._.lineClearFor, cell, body, c.z)
        if okClear and clearVal == true then out[#out + 1] = c.z end
    end
    if #out < first then
        for i = first + 1, n do
            local c = cands[i]
            local okClear, clearVal = pcall(GF._.lineClearFor, cell, body, c.z)
            if okClear and clearVal == true then out[#out + 1] = c.z end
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


function GF._.fire(body)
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
            plan = BridgeGunRules.multiPlan(body, t, gun, gunCandidates(body, red, t, "shotgun"), range, {})
        end
    end

    local roll = 0
    local hit = false
    if aty then
        plan = BridgeGunRules.atyPlan(body, t, gun, gunCandidates(body, red, t, "aty"), range)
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
                plan = BridgeGunRules.multiPlan(body, t, gun, gunCandidates(body, red, t, "pierce"), range, {})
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
    if extraKills > 0 then pcall(function() BridgeCallout.gunMultiKill(extraKills) end) end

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


function GF._.reserveNear(body)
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

function GF._.meleeReady(body)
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
    if not (GF._.zsAlive(target) and GF._.zsHealth(target)) then return nil end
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
                list = BridgeZS.near(body:getX(), body:getY(), MELEE.RELEASE_RANGE, { tag = "gun.target", z = body:getZ(), zTol = 0.8 })
            end
            if list == nil then list = getCell():getZombieList() end
            if list == nil then return end
            for i = 0, list:size() - 1 do
                local z = list:get(i)
                if z ~= nil and z ~= body and GF._.targetOk(z, body, red)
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


function GF._.noMeleeFree()
    return BridgeData.optionOf(Bridge.store, "gunMelee") ~= true
        and BridgeData.ammoReserveOf(Bridge.store) == "free"
end


function GF._.reloadFleeNeeded(body)
    return GF._.noMeleeFree() and (BridgeGunfight.rounds or 0) <= 0
        and BridgeGunfight.hasPrepAmmo(body)
end


local meleeBody, meleeValue = nil, nil; M.meleeAt = nil

function GF._.meleeThreat(body)
    local tick = Bridge.time or 0
    if M.meleeAt == tick and meleeBody == body then return meleeValue end
    local value = nil
    if BridgeData.optionOf(Bridge.store, "gunMelee") and GF._.meleeReady(body) then
        value = liveThreat(body, BridgeFight.target, BridgeGunRules.MIN_RANGE)
        if value == nil then value = nearestMeleeThreat(body, BridgeGunRules.MIN_RANGE) end
    end
    M.meleeAt, meleeBody, meleeValue = tick, body, value
    return value
end


function GF._.reloadBlocked(body)
    if (Bridge.time or 0) < (BridgeGunfight.reloadThreatUntil or 0) then return true end
    return GF._.meleeThreat(body) ~= nil
end


function GF._.meleeReleaseReady(body)
    if not BridgeData.optionOf(Bridge.store, "gunMelee") or not GF._.meleeReady(body) then return true end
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


function GF._.swingRecoveryReady()
    if GF._.noMeleeFree() then return true end
    local at = BridgeFight.lastSwingAt
    if at == nil then return true end
    local len = BridgeFight.swingLen or 0
    return (Bridge.time or 0) >= at + len + MELEE.TO_GUN
end


function GF._.transferHoldsReload(body)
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



function GF._.idleReloadWanted(body, gun)
    if body == nil or gun == nil then return false end
    local rounds = BridgeGunfight.rounds or 0
    if rounds <= 0 then return BridgeGunfight.readyAmmo(body) end
    if not BridgeData.optionOf(Bridge.store, "gunReloadIdle") then return false end
    local maxAmmo = tonumber(gun.maxAmmo) or 0
    if maxAmmo <= 0 then return false end
    if GF._.hasMagProfile(gun) then
        local magazine, best = BridgeGunRules.findLoadedMagazine(body, gun)
        if magazine == nil or best <= 0 then return false end
        if rounds <= 0 then return true end
        return rounds <= math.floor(maxAmmo * 0.25) and best > rounds
    end
    return rounds < maxAmmo and BridgeGunRules.hasReloadSource(body, gun)
end




function GF._.refillNeed(body, gun, items)
    if body == nil or gun == nil then return 0 end
    local cap = tonumber(gun.maxAmmo) or 0
    if cap <= 0 then return 0 end
    if not GF._.hasMagProfile(gun) then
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
    local need = GF._.refillNeed(body, gun, items)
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
    for _, item in ipairs(BridgeInventoryScan.items(body)) do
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


function GF._.startAmmoOpen(body, force, items, allowDanger)
    if body == nil or BridgeGunfight.gun == nil then return false end
    if BridgeGunfight.ammoItem ~= nil then return true end
    if GF._.transferHoldsReload(body) then
        U.log("ammoOpen skip: inventory transfer holds reload")
        return false
    end
    if BridgeGunfight.ammoCooldown ~= nil and (Bridge.time or 0) < BridgeGunfight.ammoCooldown then
        return false
    end
    if GF._.hasMagProfile(BridgeGunfight.gun) and force ~= true
            and not BridgeData.optionOf(Bridge.store, "gunMagCare") then
        BridgeGunfight.ammoCooldown = (Bridge.time or 0) + 600
        U.log("ammoOpen skip: magazine gun without magazine care")
        return false
    end
    items = items or BridgeInventoryScan.items(body)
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
            if z ~= nil and U.dist(body, z) <= guardRange and GF._.targetOk(z, body, red) then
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
    GF._.magCareBegin(body, pick.item, true)
    if not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
        GF._.maintenancePlant(body, "NA_OpenAmmoBox")
    end
    U.logf("ammoOpen start box=%s out=%s n=%d ticks=%d",
        tostring(pick.type), tostring(pick.out), pick.amount, pick.ticks or 75)
    return true
end


function GF._.homeAmmo(body, items)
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
    items = items or BridgeInventoryScan.items(body)
    local need = needOf(body, gun, items)
    local minRounds = 0
    if GF._.hasMagProfile(gun) then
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
        GF._.clearAmmoPresence()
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
    GF._.magCareEnd(body)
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
    GF._.clearAmmoPresence()
    return true
end


function GF._.ammoOpenTick(body)
    if BridgeGunfight.ammoItem == nil then return false end
    if not U.actionElapsed(BridgeGunfight.ammoStageAt, BridgeGunfight.ammoStageTicks) then
        if U.careUiDue() and not BridgeGunfight.reloadFleeMoving and not BridgeGunfight.standoffMoving then
            GF._.maintenancePlant(body, "NA_OpenAmmoBox")
        end
        return true
    end
    return finishAmmoOpen(body)
end


function GF._.trulyOutOfAmmo(body, items)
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
        if items == nil then pcall(function() items = BridgeInventoryScan.items(body) end) end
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
    if not GF._.trulyOutOfAmmo(body, items) then
        local gun = BridgeGunfight.gun
        if GF._.hasMagProfile(gun) and (BridgeGunfight.rounds or 0) <= 0 then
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


function GF._.forceMeleeFallback(body)
    local announce = BridgeGunfight.meleeFallback ~= true
    if announce and BridgeFight ~= nil and type(BridgeFight.handoffMelee) == "function" then
        pcall(BridgeFight.handoffMelee, body, "gun melee fallback")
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


function GF._.outOfAmmo(body, items)
    BridgeGunfight.peek = nil
    if BridgeMove ~= nil then BridgeMove.forcedWalk = nil end
    GF._.clearNeedCache()
    GF._.clearAmmoPresence()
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
    GF._.clearReloadSpeed(body)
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
            and (not GF._.hasMagProfile(BridgeGunfight.gun) or BridgeData.optionOf(Bridge.store, "gunMagCare"))
        local found, pick = false, nil
        if usable then
            items = items or BridgeInventoryScan.items(body)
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
    if GF._.trulyOutOfAmmo(body, items) then GF._.forceMeleeFallback(body) end
    return false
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
                    and (not GF._.hasMagProfile(BridgeGunfight.gun) or BridgeData.optionOf(Bridge.store, "gunMagCare"))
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
            pcall(function() GF._.tellReload("cancel", {}) end)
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
        if extraKills > 0 then pcall(function() BridgeCallout.gunMultiKill(extraKills) end) end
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




function U.bodyById(id)
    if id == nil then return nil end
    local found = nil
    pcall(function()
        if Bridge.body ~= nil and Bridge.body:getPersistentOutfitID() == id then found = Bridge.body return end
        local hit = nil
        if BridgeZS ~= nil and type(BridgeZS.find) == "function" then
            hit = BridgeZS.find(function(z) return z ~= nil and z:getPersistentOutfitID() == id end, 1, { tag = "gun.fx" })
        end
        if hit ~= nil then
            if hit[1] ~= nil then found = hit[1] end
            return
        end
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
    local bowFx = args.sound == "BowRelease"
    if not bowFx then smokeFx(body, args.ax, args.ay) end
    local kind = args.kind
    if (kind ~= "Rifle" and kind ~= "Handgun") then
        kind = BridgeGunfight.gun and BridgeGunfight.gun.kind or "Handgun"
    end
    pcall(function() body:setBumpType(bowFx and "NA_FireBow" or ("NA_Fire" .. kind)) end)
    BridgeGunfight.fireUntil = (Bridge.time or 0) + FIRE.TICKS
    retainBump(body, bowFx and "NA_AimBow" or ("NA_Aim" .. kind))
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
    if not bowFx then flash(body) end
end
