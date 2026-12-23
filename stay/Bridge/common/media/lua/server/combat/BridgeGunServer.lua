if not isServer() then return end

local function register()
    if BridgeServer == nil or BridgeServer.Commands == nil then return end
BridgeServer.Commands.gunShot = function(player, args)
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    local function reject(why)
        sendServerCommand(player, "Bridge", "gunResult",
            { ok = false, why = why, rounds = tonumber(rec.gunRounds) or 0 })
        BridgeServer.log("gunShot rejected for " .. tostring(who) .. ": " .. tostring(why))
    end
    if rec.bodyId == nil then return reject("no companion") end
    local body = BridgeServer.currentBody(who, rec)
    if body == nil then return reject("no companion body") end
    if rec.gunType == nil then return reject("no primary gun") end
    if rec.gunReloadStage ~= nil then
        if BridgeServer.reloadStale(rec) then
            BridgeServer.clearReload(rec, who)
            BridgeServer.log("gunShot cleared stale reload for " .. tostring(who))
        else
            return reject("reloading")
        end
    end
    local gunUse = BridgeData.gunUseOf(rec)
    if gunUse == "off" then return reject("gun use off") end

    local gun = nil
    pcall(function() gun = instanceItem(rec.gunType) end)
    if gun == nil or not BridgeGunRules.valid(gun) then return reject("invalid gun") end
    local held = BridgeServer.gunItemFor(body, rec)
    local rounds = 0
    if held ~= nil then
        rounds = BridgeGunRules.roundsOf(held)
    elseif rec.gunRounds ~= nil then
        rounds = tonumber(rec.gunRounds) or 0
    else
        return reject("gun missing")
    end
    if rounds <= 0 then
        rec.gunRounds = 0
        return reject("out of ammo")
    end

    local target = BridgeServer.gunTarget(player, args)
    if target == nil then return reject("no target") end
    if target == body or BridgeServer.isCompanionBody(target) then return reject("companion target") end
    local knoxTarget = BridgeKnoxNpc ~= nil and BridgeKnoxNpc.allowGunTarget(target, player)
    local banditTarget = BridgeBandits ~= nil and BridgeBandits.hostileTarget(target)
    if not knoxTarget and not banditTarget
        and not BridgeGunRules.foreignGunAllowed(target, function(z) return BridgeServer.gunPeaceful(z, player) end) then
        return reject("friendly npc")
    end

    local alive = false
    pcall(function()
        local onKill = type(target.isOnKillDone) ~= "function" or target:isOnKillDone() ~= true
        alive = target:isAlive() and target:getHealth() > 0 and onKill
    end)
    if not alive then return reject("target dead") end
    if math.abs(target:getZ() - body:getZ()) >= 0.8 then return reject("target on another floor") end

    local desc = BridgeGunRules.shotDesc(BridgeServer.gunDescFor(who, rec.gunType, gun) or BridgeGunRules.describe(gun), held or gun)
    local mode = BridgeData.COMBAT[BridgeData.combatOf(rec)] or BridgeData.COMBAT.bodyguard
    local pct = tonumber(mode.gunRangePct) or 0
    if pct <= 0 then return reject("guns off for this mode") end
    local aimLevel = BridgeData.levelFromXp("Aiming", (BridgeData.skillsOf(rec) or {}).Aiming or 0)
    local modeRange = BridgeGunRules.effectiveRange(desc, aimLevel) * pct
    if BridgeServer.dist(player, body:getX(), body:getY()) > (tonumber(mode.leash) or 999) then
        return reject("player beyond leash")
    end
    local d = BridgeServer.dist(body, target:getX(), target:getY())
    if d > modeRange + 1 then return reject("target out of mode range") end
    if not BridgeGunRules.fireLineClear(getCell(), body:getX(), body:getY(), body:getZ(),
        target:getX(), target:getY(), target:getZ()) then
        return reject("no line")
    end

    local now = getTimestampMs()
    local interval = math.max(20, desc.recoilDelay) * 1000 / 60
    local last = BridgeServer.gunAt[who] or -1000000
    if now - last < interval then return reject("rate limited") end
    BridgeServer.gunAt[who] = now

    rounds = rounds - 1
    rec.gunRounds = rounds
    if held ~= nil then
        BridgeGunRules.setRounds(held, rounds, true)
        BridgeGunRules.ggsConsumeRound(held)
    end

    local chance = BridgeGunRules.hitChance(desc, d, false, aimLevel)
    local shotgun = (tonumber(desc.projectileCount) or 1) > 1
    local aty = BridgeGunRules.atyOn()
    local hit = false
    local plan = { kind = nil, extras = {}, primaryShare = 1 }
    if aty then
        plan = BridgeGunRules.atyPlan(body, target, desc,
            BridgeServer.gunExtraCandidates(body, player, target, modeRange), modeRange)
        hit = true
        chance = 100
    else
        hit = ZombRand(100) < chance
        if shotgun or (hit and desc.piercingBullets == true) then
            plan = BridgeGunRules.multiPlan(body, target, desc,
                BridgeServer.gunExtraCandidates(body, player, target, modeRange), modeRange, {})
        end
    end
    local crit = false
    if shotgun or hit then
        crit = ZombRand(100) < (desc.critChance or 0)
    end
    local extras = {}
    local extraHits, extraKills, glass = 0, 0, 0
    local reaction = nil
    local damage = 0
    local hpBefore, hpAfter = 0, 0
    pcall(function() hpBefore = target:getHealth() end)
    hpAfter = hpBefore
    local critDamage = crit and math.max(1, math.min(5, desc.critMult or 2)) or 1
    local shellDamage = 0
    if shotgun then shellDamage = BridgeGunRules.rollDamage(desc) * critDamage end
    local primaryShare = tonumber(plan.primaryShare) or 1
    local primaryOk = true
    local primaryDamage = 0
    if hit then
        damage = shotgun and shellDamage or (BridgeGunRules.rollDamage(desc) * critDamage)
        primaryDamage = damage * primaryShare
        local ok, hpB, hpA, _, react = BridgeServer.applyGunHit(body, gun, target, primaryDamage, crit)
        primaryOk = ok == true
        hpBefore, hpAfter, reaction = hpB, hpA, react
    end

    if shotgun or (hit and primaryOk) then
        for _, ex in ipairs(plan.extras or {}) do
            local z = ex.target
            local ehit = true
            if shotgun then
                local echance = BridgeGunRules.hitChance(desc, ex.dist or BridgeServer.dist(body, z:getX(), z:getY()), false, aimLevel)
                    * (ex.chanceScale or 1)
                if echance < BridgeGunRules.MIN_CHANCE then echance = BridgeGunRules.MIN_CHANCE end
                if echance > BridgeGunRules.MAX_CHANCE then echance = BridgeGunRules.MAX_CHANCE end
                ehit = ZombRand(100) < echance
            end
            if ex.forceHit == true then ehit = true end
            local entry = { x = z:getX(), y = z:getY(), z = z:getZ(), hit = ehit, crit = false,
                damage = 0, killed = false, hpAfter = 0, reaction = nil }
            pcall(function() entry.id = z:getOnlineID() end)
            pcall(function() entry.hpAfter = z:getHealth() end)
            if ehit then
                local edmg
                if shotgun then
                    edmg = shellDamage * (ex.share or 0)
                else
                    edmg = damage * (ex.share or 0)
                end
                local eok, _, ehp, ekilled, ereact = BridgeServer.applyGunHit(body, gun, z, edmg, crit)
                entry.hit = eok == true
                entry.crit = crit
                entry.damage = edmg
                entry.killed = ekilled == true
                entry.hpAfter = ehp
                entry.reaction = ereact
                if eok then extraHits = extraHits + 1 end
                if ekilled then extraKills = extraKills + 1 end
            end
            extras[#extras + 1] = entry
        end
    end

    pcall(function()
        local cell = getCell()
        glass = glass + (BridgeGunRules.breakGlassOnLine(cell, body:getX(), body:getY(), body:getZ(),
            target:getX(), target:getY(), target:getZ()) or 0)
        for _, e in ipairs(extras) do
            if e.x ~= nil and e.y ~= nil and e.z ~= nil then
                glass = glass + (BridgeGunRules.breakGlassOnLine(cell, body:getX(), body:getY(), body:getZ(),
                    e.x, e.y, e.z) or 0)
            end
        end
    end)

    pcall(function()
        local radius = (desc.soundRadius or 20) * BridgeGunRules.noiseMultiplier()
        local outside = true
        pcall(function() outside = body:isOutside() ~= false end)
        if not outside then radius = radius * 0.5 end
        pcall(addSound, nil, math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()),
            math.floor(radius), math.floor(desc.soundVolume or 10))
    end)

    sendServerCommand(player, "Bridge", "gunResult",
        { ok = true, hit = hit, crit = hit and crit or false, reaction = reaction, damage = primaryDamage,
            hpBefore = hpBefore, hpAfter = hpAfter, distance = d, chance = chance, rounds = rec.gunRounds,
            extras = extras })

    local fx = { owner = who, id = rec.bodyId, kind = desc.kind, sound = desc.sound,
        radius = desc.soundRadius, volume = desc.soundVolume,
        sx = body:getX(), sy = body:getY(), sz = body:getZ(),
        ax = target:getX(), ay = target:getY(), az = target:getZ(),
        pellets = tonumber(desc.projectileCount) or 1,
        spread = tonumber(desc.projectileSpread) or 1,
        ammoType = desc.ammoTypeKey,
        ammoTypeId = desc.ammoTypeId }
    for _, p in pairs(BridgeServer.online) do
        if p ~= nil then
            local near = true
            pcall(function() near = BridgeServer.dist(p, body:getX(), body:getY()) <= BridgeServer.LOOK_NEAR end)
            if near then sendServerCommand(p, "Bridge", "gunFx", fx) end
        end
    end

    BridgeServer.logf("gunShot %s d=%.1f chance=%.0f hit=%s dmg=%.2f hp=%.2f->%.2f rounds=%d extras=%d extraHits=%d extraKills=%d glass=%d kind=%s",
        tostring(rec.gunType), d, chance, tostring(hit), primaryDamage, hpBefore, hpAfter, rec.gunRounds or 0,
        #extras, extraHits, extraKills, glass, tostring(plan.kind or "none"))
end







BridgeServer.Commands.gunLoadOne = function(player, args)
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    local magId = tonumber(type(args) == "table" and args.magId or nil)
    if magId ~= nil then
        local body = BridgeServer.currentBody(who, rec)
        local itemId = tonumber(type(args) == "table" and args.itemId or nil)
        if body ~= nil and itemId ~= nil then
            pcall(function() BridgeGunRules.removeItemById(body, itemId) end)
        end
        if body ~= nil then
            local magazine = nil
            if BridgeServer.magRef == nil then BridgeServer.magRef = {} end
            local ref = BridgeServer.magRef[tostring(who)]
            if ref ~= nil and ref.id == magId and ref.item ~= nil then
                local live = false
                pcall(function() live = ref.item:getContainer() ~= nil end)
                if live then magazine = ref.item end
            end
            if magazine == nil then
                pcall(function() magazine = BridgeGunRules.findItemById(body, magId) end)
                if magazine ~= nil then BridgeServer.magRef[tostring(who)] = { id = magId, item = magazine } end
            end
            if magazine ~= nil then
                local rounds = BridgeGunRules.roundsOf(magazine) + 1
                local maxAmmo = 0
                pcall(function()
                    local d = BridgeServer.gunDescFor(who, rec.gunType)
                    maxAmmo = tonumber(d and d.maxAmmo) or 0
                end)
                if maxAmmo > 0 and rounds > maxAmmo then rounds = maxAmmo end
                BridgeGunRules.setRounds(magazine, rounds, false)
                local itemType = type(args) == "table" and args.itemType or nil
                if type(itemType) == "string" then
                    BridgeGunRules.ggsInsertLoadedRound(magazine, itemType)
                end
                if itemType ~= nil then
                    pcall(function()
                        local scriptItem = instanceItem(itemType)
                        local ammo = scriptItem and scriptItem:getAmmoType() or nil
                        if ammo ~= nil then magazine:setAmmoType(ammo) end
                    end)
                end
                local container = nil
                pcall(function() container = magazine:getContainer() end)
                if BridgeGunRules.canSync(container) then
                    pcall(function() sendItemStats(magazine) end)
                end
            end
        end
        if rec.magCareMagId ~= magId then
            rec.magCareMagId = magId
            rec.magCareUsed = 0
        end
        rec.magCareUsed = math.max(0, math.floor(tonumber(rec.magCareUsed) or 0)) + 1
        BridgeServer.logf("gunMagLoadOne used=%d mag=%d", rec.magCareUsed, magId)
        return
    end
    if rec.gunReloadStage == nil or rec.gunReloadClientAmmo ~= true then return end
    local used = math.max(0, math.floor(tonumber(rec.gunReloadUsed) or 0))
    local needed = math.max(0, math.floor(tonumber(rec.gunReloadRounds) or 0))
    if used >= needed then return end
    local body = BridgeServer.currentBody(who, rec)
    local itemId = tonumber(type(args) == "table" and args.itemId or nil)
    if body ~= nil and itemId ~= nil then
        pcall(function() BridgeGunRules.removeItemById(body, itemId) end)
    end
    used = used + 1
    rec.gunReloadUsed = used
    rec.gunRounds = math.max(0, (tonumber(rec.gunReloadBaseRounds) or 0) + used)
    local held = body ~= nil and BridgeServer.gunItemFor(body, rec) or nil
    if held ~= nil then
        BridgeGunRules.setRounds(held, rec.gunRounds, true)
        local itemType = type(args) == "table" and args.itemType or nil
        if type(itemType) == "string" then
            BridgeGunRules.ggsInsertLoadedRound(held, itemType)
        end
        if itemType ~= nil then
            pcall(function()
                local scriptItem = instanceItem(itemType)
                local ammo = scriptItem and scriptItem:getAmmoType() or nil
                if ammo ~= nil then held:setAmmoType(ammo) end
            end)
        end
    end
    BridgeServer.logf("gunLoadOne used=%d/%d rounds=%d", used, needed, rec.gunRounds)
end



BridgeServer.Commands.gunReload = function(player, args)
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    local action = type(args) == "table" and tostring(args.action or "") or ""
    local function answer(ok, why, extra)
        local out = { ok = ok, why = why, action = action }
        if type(extra) == "table" then
            for k, v in pairs(extra) do out[k] = v end
        end
        sendServerCommand(player, "Bridge", "gunReloadResult", out)
        if not ok then BridgeServer.log("gunReload rejected for " .. tostring(who) .. ": " .. tostring(why)) end
    end
    if action == "cancel" then
        BridgeServer.clearReload(rec, who)
        return answer(true, nil, { rounds = rec.gunRounds or 0 })
    end
    if action == "eject" then
        if rec.bodyId == nil then return answer(false, "no companion") end
        local body = BridgeServer.currentBody(who, rec)
        if body == nil then return answer(false, "no companion body") end
        if rec.gunReloadStage ~= nil then
            if BridgeServer.reloadStale(rec) then
                BridgeServer.clearReload(rec, who)
                BridgeServer.log("gunReload cleared stale reload for " .. tostring(who))
            else
                return answer(false, "already reloading")
            end
        end
        local item = nil
        if type(args) == "table" and args.itemId ~= nil then
            pcall(function() item = BridgeGunRules.findItemById(body, tonumber(args.itemId)) end)
        end
        if item == nil then item = BridgeServer.gunItemFor(body, rec) end
        if item == nil then return answer(false, "gun not found") end
        if not BridgeGunRules.isGun(item) then return answer(false, "invalid gun") end
        local desc = BridgeGunRules.describe(item)
        local clip = false
        pcall(function() clip = item:isContainsClip() == true end)
        local rounds = BridgeGunRules.roundsOf(item)
        if args.perRound == true then
            if clip then return answer(false, "gun has a clip") end
            if rounds <= 0 then return answer(false, "nothing to unload") end
            local base = 35
            if desc.reloadFamily == "shotgun" then
                base = 50
            elseif desc.reloadFamily == "revolver" then
                base = 57
            end
            local perRoundMs = (base / BridgeGunRules.reloadFactor(BridgeServer.reloadLevel(rec))) * (1000 / 60)
            if perRoundMs < 100 then perRoundMs = 100 end
            local totalMs = math.floor(perRoundMs * rounds) + 5000
            rec.gunReloadStage = "eject"
            rec.gunReloadUntil = getTimestampMs() + totalMs
            rec.gunEjectId = item:getID()
            rec.gunEjectFamily = desc.reloadFamily
            rec.gunEjectType = nil
            rec.gunEjectRound = true
            rec.gunEjectRoundsLeft = rounds
            BridgeServer.logf("gunReload unload gun=%s rounds=%d", tostring(desc.fullType), rounds)
            answer(true, nil, { total = totalMs, family = desc.reloadFamily, rounds = rounds, perRound = true })
            return
        end
        if desc.magazineType == nil and desc.hasClipProfile ~= true then
            return answer(false, "no magazine profile")
        end
        if desc.reloadFamily == "revolver" then return answer(false, "revolver") end
        if BridgeGunRules.gunsmith ~= nil then
            local internal = false
            pcall(function() internal = BridgeGunRules.gunsmith.isInternal(item) == true end)
            if internal then return answer(false, "internal magazine") end
        end
        if not clip and rounds <= 0 then return answer(false, "nothing to eject") end
        local base = (desc.reloadFamily == "rifle") and 45 or 36
        local ejectMs = (base / BridgeGunRules.reloadFactor(BridgeServer.reloadLevel(rec))) * (1000 / 60)
        if ejectMs < 1 then ejectMs = 1 end
        rec.gunReloadStage = "eject"
        rec.gunReloadUntil = getTimestampMs() + ejectMs
        rec.gunEjectId = item:getID()
        rec.gunEjectFamily = desc.reloadFamily
        rec.gunEjectType = desc.magazineType
        rec.gunEjectRound = nil
        rec.gunEjectRoundsLeft = nil
        BridgeServer.logf("gunReload eject gun=%s rounds=%d clip=%s", tostring(desc.fullType), rounds, tostring(clip))
        answer(true, nil, { total = math.floor(ejectMs), family = desc.reloadFamily, rounds = rounds })
        return
    end
    if action == "ejectDone" then
        if rec.gunReloadStage ~= "eject" then return answer(false, "not ejecting") end
        local now = getTimestampMs()
        local perRound = rec.gunEjectRound == true
        if not perRound and rec.gunReloadUntil ~= nil and now < rec.gunReloadUntil - 1500 then
            return answer(false, "too soon")
        end
        if rec.bodyId == nil then return answer(false, "no companion") end
        local body = BridgeServer.currentBody(who, rec)
        if body == nil then return answer(false, "no companion body") end
        local item = nil
        if rec.gunEjectId ~= nil then
            pcall(function() item = BridgeGunRules.findItemById(body, rec.gunEjectId) end)
        end
        if item == nil then
            BridgeServer.clearReload(rec, who)
            return answer(false, "gun missing")
        end
        local desc = BridgeGunRules.describe(item)
        if perRound then
            local assigned = BridgeServer.gunItemFor(body, rec)
            local isAssigned = assigned ~= nil and assigned:getID() == item:getID()
            local remaining = BridgeGunRules.roundsOf(item)
            if remaining > 0 then
                BridgeServer.logf("gunReload unload finishing %d remaining round(s)", remaining)
            end
            local guard = 0
            while remaining > 0 and guard < 64 do
                local roundItem = nil
                local left = remaining
                pcall(function() roundItem, left = BridgeGunRules.popGunRound(body, item) end)
                if roundItem == nil then break end
                remaining = tonumber(left) or math.max(0, remaining - 1)
                BridgeGunRules.placeItem(body, roundItem)
                local dest = nil
                pcall(function() dest = roundItem:getContainer() end)
                if dest ~= nil then pcall(function() sendAddItemToContainer(dest, roundItem) end) end
                pcall(function() sendItemStats(roundItem) end)
                guard = guard + 1
            end
            pcall(function() sendItemStats(item) end)
            if isAssigned then rec.gunRounds = BridgeGunRules.roundsOf(item) end
            BridgeServer.clearReload(rec, who)
            BridgeServer.logf("gunReload unload done gun=%s rounds=%d", tostring(desc.fullType), remaining)
            answer(true, nil, { itemId = item:getID(), rounds = remaining, perRound = true })
            return
        end
        local magType = nil
        pcall(function() magType = item:getMagazineType() end)
        if type(magType) ~= "string" or magType == "" then
            pcall(function()
                local part = item:getWeaponPart("Clip")
                if part ~= nil then magType = part:getFullType() end
            end)
        end
        if type(magType) == "string" and magType ~= "" then desc.magazineType = magType end
        local rounds = BridgeGunRules.roundsOf(item)
        local ammoList = BridgeGunRules.ammoListOf(item)
        local magazine = BridgeGunRules.stashMagazine(body, desc, rounds, nil, ammoList, item)
        if magazine == nil then
            BridgeServer.clearReload(rec, who)
            return answer(false, "no magazine")
        end
        BridgeGunRules.setRounds(item, 0, false)
        BridgeGunRules.ggsSyncCount(item)
        local assigned = BridgeServer.gunItemFor(body, rec)
        local isAssigned = assigned ~= nil and assigned:getID() == item:getID()
        if isAssigned then rec.gunRounds = 0 end
        if magazine ~= nil then
            local dest = nil
            pcall(function() dest = magazine:getContainer() end)
            if dest == nil then dest = body:getInventory() end
            pcall(function() sendAddItemToContainer(dest, magazine) end)
            pcall(function() sendItemStats(magazine) end)
        end
        pcall(function() sendItemStats(item) end)
        local magId = nil
        if magazine ~= nil then pcall(function() magId = magazine:getID() end) end
        BridgeServer.clearReload(rec, who)
        BridgeServer.logf("gunReload eject done gun=%s rounds=%d mag=%s",
            tostring(desc.fullType), rounds, tostring(magId or "-"))
        answer(true, nil, { rounds = rounds, magRounds = rounds, itemId = item:getID() })
        return
    end
    if rec.bodyId == nil then return answer(false, "no companion") end
    local body = BridgeServer.currentBody(who, rec)
    if body == nil then return answer(false, "no companion body") end
    if rec.gunType == nil then return answer(false, "no primary gun") end
    local held = BridgeServer.gunItemFor(body, rec)
    local gun = held
    local virtual = false
    if gun == nil then
        pcall(function() gun = instanceItem(rec.gunType) end)
        virtual = true
    end
    if gun == nil or not BridgeGunRules.valid(gun) then return answer(false, "invalid gun") end
    local desc = BridgeGunRules.describe(gun)
    if action == "start" then
        if rec.gunReloadStage ~= nil then
            if BridgeServer.reloadStale(rec) then
                BridgeServer.clearReload(rec, who)
                BridgeServer.log("gunReload cleared stale reload for " .. tostring(who))
            else
                return answer(false, "already reloading")
            end
        end
        local rounds = held ~= nil and BridgeGunRules.roundsOf(held) or (tonumber(rec.gunRounds) or 0)
        local maxAmmo = math.max(1, tonumber(desc.maxAmmo) or 1)
        rec.gunRounds = rounds
        local idle = args.idle == true
        if rounds > 0 then
            local ok = false
            if idle then
                if desc.magazineType ~= nil or desc.hasClipProfile == true then
                    ok = rounds <= math.floor(maxAmmo * 0.25)
                else
                    ok = rounds < maxAmmo
                end
            end
            if not ok then return answer(false, "not empty") end
        end
        rec.gunReloadSavedRounds = rounds
        rec.gunReloadBaseRounds = rounds
        local needed = 0
        local magazine = nil
        local external = false
        local clientAvailable = math.max(0, math.floor(tonumber(args.available) or 0))
        local clientNeeded = math.min(clientAvailable, math.max(1, maxAmmo - rounds))
        rec.gunReloadClientAmmo = nil
        if virtual then
            needed = (desc.magazineType ~= nil or desc.hasClipProfile == true) and clientAvailable or clientNeeded
            if needed > maxAmmo then needed = maxAmmo end
            if needed < 1 then return answer(false, "no ammo") end
            rec.gunReloadClientAmmo = true
            rec.gunReloadMagId = nil
            external = desc.magazineType ~= nil or desc.hasClipProfile == true
        elseif desc.magazineType ~= nil then
            local count = 0
            magazine, count = BridgeGunRules.findLoadedMagazine(body, desc)
            if magazine == nil then return answer(false, "no magazine") end
            needed = count
            rec.gunReloadMagId = magazine:getID()
            external = true
        elseif desc.hasClipProfile == true then
            local count = 0
            magazine, count = BridgeGunRules.findLoadedMagazine(body, desc)
            if magazine ~= nil and count > 0 then
                needed = count
                rec.gunReloadMagId = magazine:getID()
                external = true
            else
                needed = clientNeeded
                if needed < 1 then return answer(false, "no ammo") end
                rec.gunReloadClientAmmo = true
                rec.gunReloadMagId = nil
            end
        else
            needed = clientNeeded
            if needed < 1 then return answer(false, "no ammo") end
            rec.gunReloadClientAmmo = true
            rec.gunReloadMagId = nil
        end
        local timingDesc = desc
        if desc.external ~= external then
            timingDesc = {}
            for k, v in pairs(desc) do timingDesc[k] = v end
            timingDesc.external = external
        end
        local totalMs = BridgeServer.reloadTotalMs(timingDesc, needed, BridgeServer.reloadLevel(rec))
        if BridgeServer.gunDesc ~= nil then BridgeServer.gunDesc[who] = nil end
        rec.gunReloadStage = "loading"
        rec.gunReloadUntil = getTimestampMs() + totalMs
        rec.gunReloadFamily = desc.reloadFamily
        rec.gunReloadRounds = needed
        rec.gunReloadUsed = 0
        rec.gunReloadVirtual = virtual or nil
        BridgeServer.logf("gunReload start base=%d needed=%d external=%s virtual=%s clientAmmo=%s",
            rounds, needed, tostring(external), tostring(virtual),
            tostring(rec.gunReloadClientAmmo == true))
        answer(true, nil, { rounds = rounds, base = rounds, needed = needed, total = math.floor(totalMs),
            external = external, family = desc.reloadFamily, virtual = virtual,
            clientAmmo = rec.gunReloadClientAmmo == true })
        return
    end
    if action == "complete" then
        if rec.gunReloadStage == nil then return answer(false, "not reloading") end
        local now = getTimestampMs()
        if rec.gunReloadUntil ~= nil and now < rec.gunReloadUntil - 1500 then
            return answer(false, "too soon")
        end
        if rec.gunReloadClientAmmo and rec.gunReloadVirtual == true
                and (desc.magazineType ~= nil or desc.hasClipProfile == true) then
            local needed = math.floor(tonumber(rec.gunReloadRounds) or 0)
            local maxAmmo = math.max(1, tonumber(args.maxAmmo) or tonumber(desc.maxAmmo) or needed)
            if needed > maxAmmo then needed = maxAmmo end
            if needed < 1 then
                BridgeServer.clearReload(rec, who)
                return answer(false, "no ammo")
            end
            rec.gunRounds = needed
            if held ~= nil then
                BridgeGunRules.setRounds(held, needed, true)
                pcall(function() held:setMaxAmmo(maxAmmo) end)
                if args.magType ~= nil and not (desc.clipSet and desc.clipSet[args.magType]) then
                    pcall(function() held:setMagazineType(args.magType) end)
                end
            end
            BridgeServer.clearReload(rec, who)
            BridgeServer.logf("gunReload external complete needed=%d rounds=%d", needed, needed)
            answer(true, nil, { rounds = needed, taken = needed })
            return
        end
        if rec.gunReloadClientAmmo then
            local needed = math.floor(tonumber(rec.gunReloadRounds) or 0)
            local base = math.max(0, tonumber(rec.gunReloadBaseRounds) or 0)
            local maxAmmo = math.max(1, tonumber(desc.maxAmmo) or needed)
            local taken = math.floor(tonumber(rec.gunReloadUsed) or 0)
            if taken > needed then taken = needed end
            if taken < 1 then
                BridgeServer.clearReload(rec, who)
                return answer(false, "no ammo")
            end
            local rounds = base + taken
            if rounds > maxAmmo then rounds = maxAmmo end
            rec.gunRounds = rounds
            if held ~= nil then BridgeGunRules.setRounds(held, rounds, true) end
            BridgeServer.clearReload(rec, who)
            BridgeServer.logf("gunReload client-ammo complete base=%d needed=%d taken=%d rounds=%d",
                base, needed, taken, rounds)
            answer(true, nil, { rounds = rounds, taken = taken })
            return
        end
        if rec.gunReloadVirtual then
            local needed = math.floor(tonumber(rec.gunReloadRounds) or 1)
            local base = math.max(0, tonumber(rec.gunReloadBaseRounds) or 0)
            local maxAmmo = math.max(1, tonumber(desc.maxAmmo) or needed)
            if needed > maxAmmo then needed = maxAmmo end
            if needed < 1 then
                BridgeServer.clearReload(rec, who)
                return answer(false, "no ammo")
            end
            local taken = BridgeGunRules.takeLooseRounds(body, desc, needed)
            if taken < 1 then
                BridgeServer.clearReload(rec, who)
                return answer(false, "no ammo")
            end
            local rounds = base + taken
            if rounds > maxAmmo then rounds = maxAmmo end
            rec.gunRounds = rounds
            BridgeServer.clearReload(rec, who)
            BridgeServer.logf("gunReload virtual complete base=%d needed=%d taken=%d rounds=%d",
                base, needed, taken, rounds)
            answer(true, nil, { rounds = rounds, taken = taken })
            return
        end
        if held == nil then
            BridgeServer.clearReload(rec, who)
            return answer(false, "gun missing")
        end
        local rounds = 0
        if rec.gunReloadMagId ~= nil and (desc.magazineType ~= nil or desc.hasClipProfile == true) then
            local magazine = nil
            pcall(function() magazine = BridgeGunRules.findItemById(body, rec.gunReloadMagId) end)
            if magazine == nil or BridgeGunRules.roundsOf(magazine) <= 0 then
                BridgeServer.clearReload(rec, who)
                return answer(false, "magazine gone")
            end
            local magCap, magType = 0, nil
            pcall(function() magCap = math.floor(tonumber(magazine:getMaxAmmo()) or 0) end)
            pcall(function() magType = magazine:getFullType() end)
            local isClip = type(desc.clipSet) == "table" and magType ~= nil and desc.clipSet[magType] == true
            if isClip then
                rounds = BridgeGunRules.insertMagazine(body, held, magazine, desc)
            else
                rounds = BridgeGunRules.roundsOf(magazine)
                BridgeGunRules.ggsCopyQueue(magazine, held)
                BridgeGunRules.removeItem(magazine)
                local hadClip = false
                pcall(function() hadClip = held:isContainsClip() == true end)
                BridgeGunRules.setRounds(held, rounds, true)
                BridgeGunRules.ggsSyncCount(held)
                if magCap > 0 then pcall(function() held:setMaxAmmo(magCap) end) end
                if magType ~= nil then pcall(function() held:setMagazineType(magType) end) end
                if hadClip or (rec.gunReloadSavedRounds or 0) > 0 then
                    BridgeGunRules.stashMagazine(body, desc, rec.gunReloadSavedRounds or 0, nil, nil, held)
                end
            end
        else
            local needed = math.floor(tonumber(args.rounds) or tonumber(rec.gunReloadRounds) or 1)
            local maxAmmo = math.max(1, tonumber(desc.maxAmmo) or needed)
            if needed > maxAmmo then needed = maxAmmo end
            if needed < 1 then needed = 1 end
            local base = math.max(0, tonumber(rec.gunReloadBaseRounds) or 0)
            local taken = BridgeGunRules.takeLooseRounds(body, desc, needed)
            rounds = base + taken
            if rounds > maxAmmo then rounds = maxAmmo end
            BridgeGunRules.setRounds(held, rounds, true)
            BridgeServer.logf("gunReload complete base=%d needed=%d taken=%d rounds=%d",
                base, needed, taken, rounds)
        end
        rec.gunRounds = rounds
        BridgeServer.clearReload(rec, who)
        answer(true, nil, { rounds = rounds })
        return
    end
    answer(false, "bad action")
end



BridgeServer.Commands.gunUnloadOne = function(player, args)
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    if rec.gunReloadStage ~= "eject" or rec.gunEjectRound ~= true then
        BridgeServer.log("gunUnloadOne ignored for " .. tostring(who) .. ": no per-round unload")
        return
    end
    if BridgeServer.reloadStale(rec) then
        BridgeServer.clearReload(rec, who)
        BridgeServer.log("gunUnloadOne cleared stale unload for " .. tostring(who))
        return
    end
    if rec.bodyId == nil then return end
    local body = BridgeServer.currentBody(who, rec)
    if body == nil then return end
    local item = nil
    local wantId = tonumber(args.itemId) or rec.gunEjectId
    if wantId ~= nil then
        pcall(function() item = BridgeGunRules.findItemById(body, wantId) end)
    end
    if item == nil then item = BridgeServer.gunItemFor(body, rec) end
    if item == nil or not BridgeGunRules.isGun(item) then
        BridgeServer.log("gunUnloadOne: gun not found for " .. tostring(who))
        return
    end
    local roundItem, remaining = BridgeGunRules.popGunRound(body, item)
    if roundItem == nil then
        BridgeServer.log("gunUnloadOne: no round to unload for " .. tostring(who))
        return
    end
    BridgeGunRules.placeItem(body, roundItem)
    local dest = nil
    pcall(function() dest = roundItem:getContainer() end)
    if dest ~= nil then pcall(function() sendAddItemToContainer(dest, roundItem) end) end
    pcall(function() sendItemStats(roundItem) end)
    pcall(function() sendItemStats(item) end)
    rec.gunEjectRoundsLeft = remaining
    local assigned = BridgeServer.gunItemFor(body, rec)
    if assigned ~= nil and assigned:getID() == item:getID() then
        rec.gunRounds = remaining
    end
    BridgeServer.logf("gunUnloadOne %s left=%d", tostring(roundItem:getFullType()), remaining)
end



BridgeServer.Commands.gunUnloadMagOne = function(player, args)
    local who = player:getUsername()
    local rec = BridgeServer.record(who)
    local magId = tonumber(type(args) == "table" and args.magId or nil)
    if magId == nil then return end
    local body = BridgeServer.currentBody(who, rec)
    if body == nil then return end
    local magazine = nil
    if BridgeServer.magRef == nil then BridgeServer.magRef = {} end
    local ref = BridgeServer.magRef[tostring(who)]
    if ref ~= nil and ref.id == magId and ref.item ~= nil then
        local live = false
        pcall(function() live = ref.item:getContainer() ~= nil end)
        if live then magazine = ref.item end
    end
    if magazine == nil then
        pcall(function() magazine = BridgeGunRules.findItemById(body, magId) end)
        if magazine ~= nil then BridgeServer.magRef[tostring(who)] = { id = magId, item = magazine } end
    end
    if magazine == nil then
        BridgeServer.log("gunUnloadMagOne: magazine not found for " .. tostring(who))
        return
    end
    local roundItem, remaining = BridgeGunRules.popMagazineRound(body, magazine)
    if roundItem == nil then
        BridgeServer.log("gunUnloadMagOne: no round to unload for " .. tostring(who))
        return
    end
    BridgeGunRules.placeItem(body, roundItem)
    local dest = nil
    pcall(function() dest = roundItem:getContainer() end)
    if dest ~= nil then pcall(function() sendAddItemToContainer(dest, roundItem) end) end
    pcall(function() sendItemStats(roundItem) end)
    pcall(function() sendItemStats(magazine) end)
    BridgeServer.logf("gunUnloadMagOne %s left=%d", tostring(roundItem:getFullType()), remaining)
end



BridgeServer.Commands.chopHit = function(player, args)
    local body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    if body == nil or sq == nil then return end
    local tree = nil
    pcall(function()
        local t = sq:getTree()
        if t ~= nil and t:getObjectIndex() >= 0 then tree = t end
    end)
    if tree == nil then
        BridgeServer.log("chopHit: no tree at " .. tostring(args.x) .. "," .. tostring(args.y) .. "," .. tostring(args.z))
        return
    end





    local function usableAxe(item)
        local ok = false
        pcall(function()
            ok = item ~= nil and instanceof(item, "HandWeapon") and not item:isBroken()
                and ItemTag ~= nil and ItemTag.CHOP_TREE ~= nil and item:hasTag(ItemTag.CHOP_TREE)
        end)
        return ok
    end
    local axe = nil

    local made, prevPrimary, prevSecondary = nil, nil, nil
    pcall(function() if usableAxe(body:getPrimaryHandItem()) then axe = body:getPrimaryHandItem() end end)
    if axe == nil then
        pcall(function()
            local items = body:getInventory():getAllEvalRecurse(usableAxe)
            if items ~= nil and items:size() > 0 then axe = items:get(0) end
        end)
    end
    if axe == nil then
        pcall(function() prevPrimary, prevSecondary = body:getPrimaryHandItem(), body:getSecondaryHandItem() end)


        local types = {}
        if type(args.axe) == "string" and #args.axe <= 64 then types[#types + 1] = args.axe end
        types[#types + 1] = "Base.Axe"
        for i = 1, #types do
            local item = nil
            pcall(function() item = InventoryItemFactory.CreateItem(types[i]) end)
            if item == nil then pcall(function() item = instanceItem(types[i]) end) end
            if item ~= nil and usableAxe(item) then
                pcall(function()
                    local inv = body:getInventory()
                    if inv ~= nil then item = inv:AddItem(item) or item end
                end)
                axe, made = item, item
                break
            end
        end
    end
    if axe == nil then
        BridgeServer.log("chopHit: no chop axe available (client reported " .. tostring(args.axe) .. ")")
        return
    end
    pcall(function()
        if body:getPrimaryHandItem() ~= axe then
            body:setPrimaryHandItem(axe)
            if axe:isTwoHandWeapon() or axe:isRequiresEquippedBothHands() then
                body:setSecondaryHandItem(axe)
            end
            body:resetEquippedHandsModels()
        end
    end)



    local hitOk, hitErr = pcall(function() tree:WeaponHit(body, axe) end)
    if not hitOk then BridgeServer.log("chopHit: WeaponHit failed: " .. tostring(hitErr)) end
    if made ~= nil then
        pcall(function()
            body:setPrimaryHandItem(prevPrimary)
            body:setSecondaryHandItem(prevSecondary)
            body:resetEquippedHandsModels()
        end)
        pcall(function()
            local c = made:getContainer()
            if c ~= nil then c:Remove(made) end
        end)
    end
    pcall(function()
        if tree:getObjectIndex() < 0 then
            if sq ~= nil then sq:transmitRemoveItemFromSquare(tree) end
        else
            tree:transmitUpdatedSpriteToClients()
        end
    end)
end


BridgeServer.Commands.pryDoor = function(player, args)
    local _body, sq = BridgeServer.companionAtRelaxed(player, args, 6)
    if sq == nil then
        BridgeServer.log("pryDoor: no companion/square for " .. tostring(args.x) .. "," .. tostring(args.y)
            .. "," .. tostring(args.z))
        return
    end
    local door = nil
    pcall(function()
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
                    pcall(function() locked = o:isLocked() == true end)
                    if not locked then
                        pcall(function() locked = o:isLockedByKey() == true end)
                    end
                    pcall(function() bar = o:isBarricaded() end)
                    if closed and locked and not bar then door = o break end
                end
            end
        end
    end)
    if door == nil then
        BridgeServer.log("pryDoor: no locked door at " .. tostring(args.x) .. "," .. tostring(args.y)
            .. "," .. tostring(args.z))
        return
    end
    pcall(function()
        door:setLocked(false)
        door:setLockedByKey(false)
    end)
    local open = false
    pcall(function() open = door:IsOpen() == true end)
    if not open then
        local kind = "single"
        pcall(function()
            if instanceof(door, "IsoDoor") and IsoDoor ~= nil then
                if IsoDoor.getDoubleDoorIndex(door) ~= -1 then kind = "double"
                elseif IsoDoor.getGarageDoorIndex(door) ~= -1 then kind = "garage" end
            end
        end)
        if kind == "double" then
            pcall(function() IsoDoor.toggleDoubleDoor(door, true) end)
        elseif kind == "garage" then
            pcall(function() IsoDoor.toggleGarageDoor(door, true) end)
        else
            pcall(function() door:ToggleDoorSilent() end)
        end
    end
    pcall(function()
        door:DirtySlice()
        door:syncIsoObject(false, 1, nil, nil)
    end)
    pcall(function() door:transmitUpdatedSpriteToClients() end)
    pcall(function()
        local dsq = door:getSquare()
        if dsq ~= nil then
            dsq:InvalidateSpecialObjectPaths()
            dsq:RecalcProperties()
        end
    end)
end


end

Events.OnGameStart.Add(register)
Events.OnServerStarted.Add(register)
