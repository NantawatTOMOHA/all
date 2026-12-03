local T = BridgeTask
local K = T.K
local S = T.S
local U = T.U
local fillSoundStop = T.fillSoundStop
local waterPourStart = T.waterPourStartFn
local waterPourStep = T.waterPourStep
local waterRefill = T.waterRefill
local waterStopSound = T.waterStopSound

BridgeTask.kinds.fillTroughs = {}

function BridgeTask.kinds.fillTroughs.available(body) return BridgeTask.TROUGHS_ENABLED == 1 end

function BridgeTask.kinds.fillTroughs.missing(body) return nil end

function BridgeTask.kinds.fillTroughs.update(body)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
    return BridgeTask.troughUpdate(body)
end

function BridgeTask.kinds.fillTroughs.leave(body) BridgeTask.troughLeave(body) end

local function troughTargetLua(target)
    if target == nil then return nil end
    if target.lua ~= nil then return target.lua end
    local lua = nil
    pcall(function()
        if CFeedingTroughSystem ~= nil and CFeedingTroughSystem.instance ~= nil then
            local sq = getCell():getGridSquare(target.x, target.y, target.z)
            if sq ~= nil then lua = CFeedingTroughSystem.instance:getLuaObjectOnSquare(sq) end
        end
    end)
    return lua
end

local function troughIso(target)
    if target == nil then return nil end
    if target.trough ~= nil then return target.trough end
    local lua = troughTargetLua(target)
    local iso = nil
    if lua ~= nil then pcall(function() iso = lua:getIsoObject() end) end
    return iso
end

function S.troughLevels(target)
    if type(target) ~= "table" then return 0, 0, 0, 0 end
    local lua = troughTargetLua(target)
    local iso = troughIso(target)
    local liveWater, maxWater = nil, nil
    if iso ~= nil then
        pcall(function() liveWater = tonumber(iso:getWater()) end)
        pcall(function() maxWater = tonumber(iso:getMaxWater()) end)
    end
    if liveWater == nil and lua ~= nil then liveWater = tonumber(lua.water) or 0 end
    if maxWater == nil and lua ~= nil then maxWater = tonumber(lua.maxWater) or 0 end
    local water = liveWater
    if target.waterKnown ~= nil then
        if water == nil or target.waterKnown > water then
            water = target.waterKnown
        elseif water >= target.waterKnown - 0.5 then
            target.waterKnown = nil
        end
    end
    local feed, maxFeed = 0, 0
    if iso ~= nil then
        pcall(function() feed = tonumber(iso:getCurrentFeedAmount()) or 0 end)
        pcall(function() maxFeed = tonumber(iso:getMaxFeed()) or 0 end)
    end
    return water or 0, maxWater or 0, feed or 0, maxFeed or 0
end

function BridgeTask.troughFeedContainer(target, iso)
    if iso == nil then iso = troughIso(target) end
    if iso == nil then return nil end
    local maxFeed = 0
    pcall(function() maxFeed = tonumber(iso:getMaxFeed()) or 0 end)
    if maxFeed <= 0 then return nil end
    local cont = nil
    pcall(function() cont = iso:getContainer() end)
    return cont
end

local function troughFeedFull(target)
    local cont = BridgeTask.troughFeedContainer(target)
    if cont == nil then return false end
    local n = 0
    pcall(function() n = cont:getItems():size() end)
    return n >= (BridgeTask.TROUGH_FEED_MAX or 50)
end

local function troughNeeds(target, raw)
    local water, maxWater, feed, maxFeed = S.troughLevels(target)
    local needWater = maxWater > 0 and water < maxWater * (BridgeTask.TROUGH_LOW or 0.5)
    local feedable = raw == true or BridgeTask.troughFeedContainer(target) ~= nil
    local needFeed = feedable and maxFeed > 0 and feed < maxFeed * (BridgeTask.TROUGH_LOW or 0.5)
        and not troughFeedFull(target)
    return needWater, needFeed, water, maxWater, feed, maxFeed
end

function BridgeTask.troughNeedInfo(target)
    if type(target) ~= "table" then return false, false, false, false end
    local needWater, needFeed = troughNeeds(target)
    local rawWater, rawFeed = troughNeeds(target, true)
    return needWater == true, needFeed == true, rawWater == true, rawFeed == true
end

function BridgeTask.troughsNeedWork(target)
    if type(target) ~= "table" then return false end
    local needWater, needFeed = troughNeeds(target)
    return needWater == true or needFeed == true
end

local function troughServesChickens(iso)
    local yes = false
    if iso == nil then return false end
    pcall(function()
        local list = iso:getLinkedAnimals()
        if list == nil then return end
        for i = 0, list:size() - 1 do
            local a = list:get(i)
            local t = nil
            pcall(function() t = a:getAnimalType() end)
            local s = string.lower(tostring(t or ""))
            if s == "chick" or s == "hen" or s == "cockerel" or s == "chicken"
                    or s == "turkeypoult" or s == "turkeyhen" or s == "gobblers" then
                yes = true
                break
            end
        end
    end)
    return yes
end

local function troughFindGrass(target, body)
    if target == nil or BridgePlants == nil then return nil end
    local r = BridgeTask.TROUGH_GRASS_RADIUS or 12
    local z = target.z
    local bad = BridgeTask.troughBadGrass
    local cands = {}
    for x = target.x - r, target.x + r do
        for y = target.y - r, target.y + r do
            if bad == nil or not bad[x .. "," .. y] then
                local sq = nil
                pcall(function() sq = getCell():getGridSquare(x, y, z) end)
                if sq ~= nil and BridgePlants.squareGrass(sq) then
                    local blocked = false
                    pcall(function()
                        if BridgeGardening ~= nil and BridgeGardening.plantAt ~= nil then
                            blocked = BridgeGardening.plantAt(sq, false) ~= nil
                        end
                    end)
                    if not blocked then
                        pcall(function()
                            if type(sq.hasFarmingPlant) == "function" then
                                blocked = sq:hasFarmingPlant() == true
                            end
                        end)
                    end
                    if not blocked then
                        local d = (target.x - x) ^ 2 + (target.y - y) ^ 2
                        cands[#cands + 1] = { x = x, y = y, z = z, d = d }
                    end
                end
            end
        end
    end
    table.sort(cands, function(a, b) return a.d < b.d end)
    local hasReach = body ~= nil and BridgeMove ~= nil and type(BridgeMove.walkReach) == "function"
    for i = 1, #cands do
        local c = cands[i]
        if not hasReach or BridgeMove.walkReach(body, c.x, c.y, z, 240, true, false) then
            U.log(string.format("trough grass pick %d,%d,%d (cand %d/%d)", c.x, c.y, z, i, #cands))
            return { x = c.x, y = c.y, z = z }
        end
    end
    return nil
end

local function troughFindFeed(iso, body)
    local found = nil
    if iso == nil or body == nil then return nil end
    local cont = nil
    pcall(function() cont = iso:getContainer() end)
    if cont == nil then return nil end
    pcall(function()
        local items = body:getInventory():getAllEvalRecurse(function(it)
            local ok = false
            pcall(function() ok = iso:isItemAllowedInContainer(cont, it) == true end)
            return ok
        end)
        if items ~= nil and items:size() > 0 then found = items:get(0) end
    end)
    return found
end

local function troughPourApply(body, T)
    local target = T.current
    local bucket = T.waterContainer
    if target == nil or bucket == nil then return "skip" end
    local iso = troughIso(target)
    if iso == nil then return "skip" end
    if iso.getWater == nil then
        BridgeTask.troughFailed = true
        if BridgeTask.troughSaidNoWater ~= true then
            BridgeTask.troughSaidNoWater = true
            Bridge.speak("JobTroughNoWater")
        end
        return "skip"
    end
    local fc = nil
    pcall(function() fc = bucket:getFluidContainer() end)
    if fc == nil then return "skip" end
    local have = tonumber(fc:getPrimaryFluidAmount()) or 0
    local water, maxWater = S.troughLevels(target)
    local free = math.max(0, (maxWater or 0) - (water or 0))
    local amount = math.min(have, free)
    if amount <= 0 then
        T.waterPhase = nil
        T.phase = nil
        T.waterPourStart = nil
        T.waterPourSpan = nil
        return "done"
    end
    local tainted = false
    pcall(function()
        local f = fc:getPrimaryFluid()
        if f ~= nil then tainted = f:getFluidType() == FluidType.TaintedWater end
    end)
    if Bridge ~= nil and Bridge.mp == true then
        BridgeTask.troughSeq = (BridgeTask.troughSeq or 0) + 1
        local id = BridgeTask.troughSeq
        BridgeTask.troughPending = {
            id = id,
            trough = target,
            bucket = bucket,
            itemId = bucket:getID(),
            amount = amount,
            water = water,
            at = Bridge.time,
        }
        BridgeTask.troughPendingAt = Bridge.time
        local ok = false
        local bx, by, bz = nil, nil, nil
        if Bridge ~= nil and Bridge.body ~= nil then
            pcall(function() bx, by, bz = Bridge.body:getX(), Bridge.body:getY(), Bridge.body:getZ() end)
        end
        pcall(function()
            sendClientCommand(BridgeData.owner(), "Bridge", "troughWater",
                { id = id, x = target.x, y = target.y, z = target.z,
                  bx = bx, by = by, bz = bz, amount = amount, tainted = tainted })
            ok = true
        end)
        if not ok then
            BridgeTask.troughPending = nil
            BridgeTask.troughPendingAt = nil
            T.waterPhase = nil
            T.phase = nil
            T.waterPourStart = nil
            T.waterPourSpan = nil
            return "skip"
        end
        T.waterPhase = "wait"
        T.waterPourStart = nil
        T.waterPourSpan = nil
        return "wait"
    end
    local before = tonumber(iso:getWater()) or water or 0
    local fluidType = tainted and FluidType.TaintedWater or FluidType.Water
    local ok = pcall(function() iso:addWater(fluidType, amount) end)
    pcall(function() iso:sendSyncEntity(nil) end)
    pcall(function() iso:checkOverlayAfterAnimalEat() end)
    local after = tonumber(iso:getWater()) or before
    local added = math.max(0, after - before)
    T.waterPhase = nil
    T.phase = nil
    T.waterPourStart = nil
    T.waterPourSpan = nil
    if not ok or added <= 0 then
        BridgeTask.troughFailed = true
        if BridgeTask.troughSaidNoWater ~= true then
            BridgeTask.troughSaidNoWater = true
            Bridge.speak("JobTroughNoWater")
        end
        return "skip"
    end
    pcall(function() fc:removeFluid(added, false) end)
    pcall(function() bucket:syncItemFields() end)
    pcall(function() sendItemStats(bucket) end)
    target.waterKnown = math.min(maxWater or (before + added), before + added)
    return "done"
end

local function troughClearPose(body)
    if body == nil then return end
    pcall(function() BridgeTask.clearChop(body) end)
    pcall(function() BridgeGardening.clearAnim(body) end)
    pcall(function() body:changeState(ZombieIdleState.instance()) end)
    pcall(function() body:setBumpType("") end)
    pcall(function() body:setVariable("PourType", "") end)
    pcall(function() body:setVariable("PerformingAction", "") end)
    pcall(function() BridgeMove.stopPath(body) end)
    pcall(function() BridgeTask.forceIdle(body) end)
end

local function troughWaterUpdate(body, target)
    local T = BridgeTask.troughWater
    if T == nil then return "feed" end
    T.current = target
    if BridgeTask.troughPending ~= nil then
        if Bridge.time - (BridgeTask.troughPendingAt or Bridge.time) > BridgeTask.TROUGH_PENDING_TIMEOUT then
            BridgeTask.troughPending = nil
            BridgeTask.troughPendingAt = nil
            if BridgeTask.troughSaidNoWater ~= true then
                BridgeTask.troughSaidNoWater = true
                BridgeTask.troughFailed = true
                Bridge.speak("JobTroughNoWater")
            end
            T.waterPhase = nil
            T.phase = nil
            return "feed"
        end
        return "busy"
    end
    local needWater = troughNeeds(target)
    if not needWater then return "feed" end
    if T.waterPhase == "wait" then
        if BridgeTask.troughPending == nil then
            T.waterPhase = nil
            T.phase = nil
            return "busy"
        end
        return "busy"
    end
    if T.waterPhase == "refill" then
        local res = waterRefill(body, T, 1, {
            say = function()
                if BridgeTask.troughSaidRefill ~= true then
                    BridgeTask.troughSaidRefill = true
                    Bridge.speak("JobTroughWater")
                end
            end,
            noSource = function(state)
                state.waterPhase = nil
                state.phase = nil
                return "nosource"
            end,
        })
        if res == "nosource" then
            if BridgeTask.troughSaidNoWater ~= true then
                BridgeTask.troughSaidNoWater = true
                BridgeTask.troughFailed = true
                Bridge.speak("JobTroughNoWater")
            end
            return "feed"
        end
        if T.waterPhase ~= "refill" then
            T.waterApproachFor = nil
            BridgeTask.troughFailed = false
        end
        return "busy"
    end
    if T.waterPhase == "pour" then
        local res = waterPourStep(body, T, troughPourApply)
        if res == "wait" then return "busy" end
        if res == "skip" then
            T.waterPourStart = nil
            T.waterPourSpan = nil
            if BridgeTask.troughSaidNoWater ~= true then
                BridgeTask.troughSaidNoWater = true
                BridgeTask.troughFailed = true
                Bridge.speak("JobTroughNoWater")
            end
            return "feed"
        end
        if res == "done" then
            if not troughNeeds(target) then return "feed" end
            local bucket = T.waterContainer
            local have = 0
            if bucket ~= nil then
                pcall(function() have = tonumber(bucket:getFluidContainer():getPrimaryFluidAmount()) or 0 end)
            end
            if have <= 0 then
                T.waterPhase = "refill"
                return "busy"
            end
            return "busy"
        end
        return "busy"
    end
    if T.waterContainer == nil or (BridgeGardening ~= nil and BridgeGardening.isWaterContainer ~= nil
            and not BridgeGardening.isWaterContainer(T.waterContainer)) then
        T.waterContainer = BridgeGardening.findWaterContainer(body)
    end
    if T.waterContainer == nil then
        if BridgeTask.troughSaidNoWater ~= true then
            BridgeTask.troughSaidNoWater = true
            Bridge.speak("JobTroughNoWater")
        end
        return "feed"
    end
    local have = 0
    pcall(function() have = tonumber(T.waterContainer:getFluidContainer():getPrimaryFluidAmount()) or 0 end)
    if have <= 0 then
        if BridgeTask.troughSaidRefill ~= true then
            BridgeTask.troughSaidRefill = true
            Bridge.speak("JobTroughWater")
        end
        T.waterPhase = "refill"
        return "busy"
    end
    if BridgeTask.troughTrip >= (BridgeTask.TROUGH_MAX_TRIPS or 60) then
        if BridgeTask.troughSaidNoWater ~= true then
            BridgeTask.troughSaidNoWater = true
            Bridge.speak("JobTroughNoWater")
        end
        return "feed"
    end
    if T.waterApproachFor ~= target then
        T.waterApproachFor = target
        T.waterPourStart = nil
        T.waterPourSpan = nil
        troughClearPose(body)
        BridgeTask.resetWalkDest()
    end
    local walk = T.walkTo(body, { x = target.x, y = target.y, z = target.z },
        BridgeTask.TROUGH_REACH or 1.45, false)
    if walk == "unreachable" then
        if T.waterRetryTarget ~= target then
            T.waterRetryTarget = target
            T.waterApproachFor = nil
            BridgeTask.resetWalkDest()
            T.info = "trough water retry"
            return "busy"
        end
        T.waterRetryTarget = nil
        if BridgeTask.troughSaidNoWater ~= true then
            BridgeTask.troughSaidNoWater = true
            Bridge.speak("JobTroughNoWater")
        end
        return "feed"
    end
    if walk ~= "arrived" then return "busy" end
    T.waterRetryTarget = nil
    pcall(function() BridgeMove.stopPath(body) end)
    T.forceIdle(body)
    T.waterUses = have
    BridgeTask.troughFailed = false
    waterPourStart(body, T, target, "AnimalFeederAddWater")
    T.waterPourSpan = 30 + 15 * math.max(1, have)
    BridgeTask.troughTrip = (BridgeTask.troughTrip or 0) + 1
    if BridgeTask.troughSaidWater ~= true then
        BridgeTask.troughSaidWater = true
        BridgeTask.troughSay("JobTroughPour")
    end
    return "busy"
end

local function troughFeedUpdate(body, target)
    local iso = troughIso(target)
    if iso == nil then return "done" end
    local _, _, feed, maxFeed = S.troughLevels(target)
    if maxFeed <= 0 or feed >= maxFeed then return "done" end
    local cont = BridgeTask.troughFeedContainer(target, iso)
    if cont == nil then
        BridgeTask.troughFailed = true
        if BridgeTask.troughSaidNoFeed ~= true then
            BridgeTask.troughSaidNoFeed = true
            Bridge.speak("JobTroughNoFeed")
        end
        return "done"
    end
    if BridgeTask.troughGrassWaitAt ~= nil then
        local waiting = troughFindFeed(iso, body)
        if waiting ~= nil then
            BridgeTask.troughGrassWaitAt = nil
        elseif Bridge.time - BridgeTask.troughGrassWaitAt < 2 * K.SECOND then
            return "busy"
        else
            BridgeTask.troughGrassWaitAt = nil
        end
    end
    if BridgeTask.troughFeedPending ~= nil then
        local have = BridgeFetch ~= nil and type(BridgeFetch.has) == "function"
            and BridgeFetch.has("animalFeed") == true
        if have then
            BridgeTask.troughFeedPending = nil
            BridgeTask.troughFeedAt = nil
        elseif Bridge.time - (BridgeTask.troughFeedAt or Bridge.time) > BridgeTask.TROUGH_PENDING_TIMEOUT then
            BridgeTask.troughFeedPending = nil
            BridgeTask.troughFeedAt = nil
            BridgeTask.troughFeedPulled = true
        else
            return "busy"
        end
    end
    if BridgeTask.lootPending ~= nil then
        local here = false
        pcall(function() here = BridgeTask.lootSrc ~= nil and BridgeTask.lootSrc:contains(BridgeTask.lootPending) end)
        if (not here) or (Bridge.time - (BridgeTask.lootPendingAt or Bridge.time)) > BridgeTask.LOOT_TRANSFER_WAIT then
            local doneItem = BridgeTask.lootPending
            BridgeTask.lootPending = nil
            BridgeTask.lootPendingAt = nil
            BridgeTask.lootNextAt = nil
            if not here then
                BridgeTask.lootAct = nil
                BridgeTask.lootSrc = nil
                local inCont, contN = false, -1
                pcall(function()
                    inCont = cont:contains(doneItem) == true
                    contN = cont:getItems():size()
                end)
                local _, _, fBefore, fMax = S.troughLevels(target)
                local _, _, fAfter = S.troughLevels(target)
                U.log(string.format(
                    "trough feed transfer item=%s inCont=%s contN=%d onFoodAdded=auto feed=%.2f->%.2f/%.2f",
                    tostring(doneItem), tostring(inCont), contN,
                    fBefore or -1, fAfter or -1, fMax or -1))
                BridgeTask.troughTripFeed = (BridgeTask.troughTripFeed or 0) + 1
                if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
            else
                pcall(BridgeTask.lootAbortAct)
            end
        end
        return "busy"
    end
    if BridgeTask.lootNextAt ~= nil and Bridge.time < BridgeTask.lootNextAt then return "busy" end
    if (BridgeTask.troughTripFeed or 0) >= (BridgeTask.TROUGH_FEED_TRIP or 20) then
        BridgeTask.troughFailed = false
        if BridgeTask.troughSaidNoFeed ~= true then
            BridgeTask.troughSaidNoFeed = true
            Bridge.speak("JobTroughNoFeed")
        end
        return "done"
    end
    local item = troughFindFeed(iso, body)
    if item == nil and BridgeTask.troughFeedPulled ~= true then
        local res = "unavailable"
        if BridgeFetch ~= nil and type(BridgeFetch.pull) == "function" then res = BridgeFetch.pull("animalFeed") end
        if res == "requested" then
            BridgeTask.troughFeedPending = true
            BridgeTask.troughFeedAt = Bridge.time
            return "busy"
        elseif res == "moved" then
            item = troughFindFeed(iso, body)
            if item == nil then BridgeTask.troughFeedPulled = true end
        else
            BridgeTask.troughFeedPulled = true
        end
    end
    if item == nil then
        if troughServesChickens(iso) then
            local grass = BridgeTask.troughGrassTarget
            if grass == nil then
                grass = troughFindGrass(target, body)
                BridgeTask.troughGrassTarget = grass
            end
            if grass ~= nil then
                if BridgeTask.troughClear == nil then
                    BridgeTask.troughClear = setmetatable({
                        phase = nil,
                        since = Bridge.time,
                        swings = 0,
                        swingStart = nil,
                        swingHit = false,
                        animHold = 0,
                        animLogged = false,
                        lastClearSayCheck = 0,
                        lastClearSay = -99999,
                        markDone = function() end,
                    }, { __index = BridgeTask })
                end
                local res, why = BridgeTask.clearPlantStep(body, grass, "grass", nil, BridgeTask.troughClear)
                if res == "done" then
                    BridgeTask.troughClear = nil
                    BridgeTask.troughGrassTarget = nil
                    BridgeTask.troughGrassWaitAt = Bridge.time
                    BridgeTask.troughTripFeed = (BridgeTask.troughTripFeed or 0) + 1
                    if BridgeTask.troughSaidGrass ~= true then
                        BridgeTask.troughSaidGrass = true
                        Bridge.speak("JobTroughGrass")
                    end
                elseif res == "noRoom" then
                    BridgeTask.troughClear = nil
                    BridgeTask.troughGrassTarget = nil
                    BridgeTask.troughFailed = true
                    if BridgeTask.troughSaidNoFeed ~= true then
                        BridgeTask.troughSaidNoFeed = true
                        Bridge.speak("JobTroughNoFeed")
                    end
                    return "done"
                elseif res == "unreachable" or res == "skip" then
                    BridgeTask.troughBadGrass = BridgeTask.troughBadGrass or {}
                    BridgeTask.troughBadGrass[grass.x .. "," .. grass.y] = true
                    U.log(string.format("trough grass skip %d,%d res=%s why=%s",
                        grass.x, grass.y, tostring(res), tostring(why)))
                    BridgeTask.troughClear = nil
                    BridgeTask.troughGrassTarget = nil
                    BridgeTask.resetWalkDest()
                    BridgeTask.troughTripFeed = (BridgeTask.troughTripFeed or 0) + 1
                end
                return "busy"
            end
        end
        if BridgeTask.troughSaidNoFeed ~= true then
            BridgeTask.troughSaidNoFeed = true
            BridgeTask.troughFailed = true
            Bridge.speak("JobTroughNoFeed")
        end
        return "done"
    end
    if BridgeTask.troughFeedApproachFor ~= target then
        BridgeTask.troughFeedApproachFor = target
        troughClearPose(body)
        BridgeTask.resetWalkDest()
    end
    local walk = BridgeTask.walkTo(body, { x = target.x, y = target.y, z = target.z },
        BridgeTask.TROUGH_REACH or 1.45, false)
    if walk == "unreachable" then
        if BridgeTask.troughFeedRetryTarget ~= target then
            BridgeTask.troughFeedRetryTarget = target
            BridgeTask.troughFeedApproachFor = nil
            BridgeTask.resetWalkDest()
            return "busy"
        end
        BridgeTask.troughFeedRetryTarget = nil
        if BridgeTask.troughSaidNoFeed ~= true then
            BridgeTask.troughSaidNoFeed = true
            BridgeTask.troughFailed = true
            Bridge.speak("JobTroughNoFeed")
        end
        return "done"
    end
    if walk ~= "arrived" then return "busy" end
    BridgeTask.troughFeedRetryTarget = nil
    pcall(function() BridgeMove.stopPath(body) end)
    BridgeTask.forceIdle(body)
    if BridgeTask.lootTake(body, nil, item, cont) then
        BridgeTask.lootPending = item
        BridgeTask.lootPendingAt = Bridge.time
        BridgeTask.lootNextAt = Bridge.time + (BridgeTask.LOOT_ITEM_TIME or 30) / BridgeTask.ffMult()
        BridgeTask.troughFeedStart = Bridge.time
        if BridgeTask.troughSaidFeed ~= true then
            BridgeTask.troughSaidFeed = true
            BridgeTask.troughSay("JobTroughFeed")
        end
        return "busy"
    end
    if BridgeTask.troughSaidNoFeed ~= true then
        BridgeTask.troughSaidNoFeed = true
        Bridge.speak("JobTroughNoFeed")
    end
    return "done"
end

function BridgeTask.troughWaterResult(args)
    local pending = BridgeTask.troughPending
    if pending == nil or args == nil then return end
    if tostring(args.id) ~= tostring(pending.id) then return end
    BridgeTask.troughPending = nil
    BridgeTask.troughPendingAt = nil
    local T = BridgeTask.troughWater
    if T == nil then return end
    local target = pending.trough
    if args.why == "troughfeed" then
        BridgeTask.troughFailed = true
        if BridgeTask.troughSaidNoWater ~= true then
            BridgeTask.troughSaidNoWater = true
            Bridge.speak("JobTroughNoWater")
        end
        T.waterPhase = nil
        T.phase = nil
        T.waterPourStart = nil
        T.waterPourSpan = nil
        BridgeTask.troughPhase = "feed"
        return
    end
    if args.ok ~= true then
        if args.why == "full" and target ~= nil then
            local _, maxWater = S.troughLevels(target)
            if maxWater ~= nil and maxWater > 0 then target.waterKnown = maxWater end
        else
            BridgeTask.troughFailed = true
            if BridgeTask.troughSaidNoWater ~= true then
                BridgeTask.troughSaidNoWater = true
                Bridge.speak("JobTroughNoWater")
            end
            BridgeTask.troughPhase = "feed"
        end
        T.waterPhase = nil
        T.phase = nil
        T.waterPourStart = nil
        T.waterPourSpan = nil
        return
    end
    local added = tonumber(args.added) or 0
    if added > 0 then
        BridgeTask.troughFailed = false
        local bucket = pending.bucket
        local item = nil
        if bucket ~= nil and (pending.itemId == nil or bucket:getID() == pending.itemId) then
            item = bucket
        end
        if item == nil and pending.itemId ~= nil and Bridge.body ~= nil then
            pcall(function() item = Bridge.body:getInventory():getItemWithIDRecursiv(pending.itemId) end)
        end
        if item ~= nil then
            pcall(function() item:getFluidContainer():removeFluid(added, false) end)
            pcall(function() item:syncItemFields() end)
            pcall(function() sendItemStats(item) end)
        end
        if target ~= nil then
            local _, maxWater = S.troughLevels(target)
            target.waterKnown = math.min(maxWater or ((pending.water or 0) + added),
                (pending.water or 0) + added)
        end
    elseif args.why == "full" and target ~= nil then
        local _, maxWater = S.troughLevels(target)
        if maxWater ~= nil and maxWater > 0 then target.waterKnown = maxWater end
    end
    T.waterPhase = nil
    T.phase = nil
    T.waterPourStart = nil
    T.waterPourSpan = nil
end

function BridgeTask.troughUpdate(body)
    if body == nil then return false end
    if BridgeTask.TROUGHS_ENABLED ~= 1 then return BridgeTask.finish() end
    local target = BridgeTask.current
    if target == nil then
        local picked = nil
        while #BridgeTask.queue > 0 do
            local t = table.remove(BridgeTask.queue, 1)
            if type(t) == "table" and t.trough ~= nil then
                local needW, needF = troughNeeds(t)
                if needW or needF then picked = t; break end
            end
        end
        if picked == nil then return BridgeTask.finish() end
        BridgeTask.current = picked
        BridgeTask.troughPhase = "check"
        BridgeTask.troughTrip = 0
        BridgeTask.troughTripFeed = 0
        BridgeTask.troughPending = nil
        BridgeTask.troughPendingAt = nil
        BridgeTask.troughFeedPending = nil
        BridgeTask.troughFeedAt = nil
        BridgeTask.troughFeedStart = nil
        BridgeTask.troughGrassTarget = nil
        BridgeTask.troughBadGrass = {}
        BridgeTask.troughGrassWaitAt = nil
        BridgeTask.troughClear = nil
        BridgeTask.troughFeedApproachFor = nil
        BridgeTask.troughFeedRetryTarget = nil
        BridgeTask.troughFeedPulled = nil
        BridgeTask.troughSaidWater = false
        BridgeTask.troughSaidRefill = false
        BridgeTask.troughSaidFeed = false
        BridgeTask.troughSaidGrass = false
        BridgeTask.troughSaidNoWater = false
        BridgeTask.troughSaidNoFeed = false
        BridgeTask.troughFailed = false
        BridgeTask.troughWater = setmetatable({}, { __index = BridgeTask })
        BridgeTask.troughWater.current = picked
        BridgeTask.resetWalkDest()
        BridgeTask.troughSig = nil
        BridgeTask.troughSigAt = nil
        BridgeTask.troughRefillAt = nil
        target = picked
    end
    local w = BridgeTask.troughWater
    local gt = BridgeTask.troughGrassTarget
    local tc = BridgeTask.troughClear
    local sig = tostring(BridgeTask.troughPhase)
        .. ":" .. tostring(w and w.waterPhase)
        .. ":" .. tostring(BridgeTask.troughTripFeed or 0)
        .. ":" .. tostring(BridgeTask.lootPending ~= nil)
        .. ":" .. (gt ~= nil and (gt.x .. "," .. gt.y) or "-")
        .. ":" .. tostring(tc and tc.phase)
    if BridgeTask.troughSig ~= sig then
        BridgeTask.troughSig = sig
        BridgeTask.troughSigAt = Bridge.time
    end
    if w ~= nil and w.waterPhase == "refill" then
        if BridgeTask.troughRefillAt == nil then BridgeTask.troughRefillAt = Bridge.time end
        if Bridge.time - BridgeTask.troughRefillAt > (30 * K.SECOND) then
            U.log("trough refill timeout " .. tostring(BridgeTask.troughPhase))
            w.waterPhase = nil
            w.waterFill = nil
            w.phase = nil
            BridgeTask.troughPhase = "feed"
            BridgeTask.troughRefillAt = nil
            BridgeTask.troughFailed = true
            if BridgeTask.troughSaidNoWater ~= true then
                BridgeTask.troughSaidNoWater = true
                BridgeTask.troughFailed = true
                Bridge.speak("JobTroughNoWater")
            end
            BridgeTask.resetWalkDest()
        end
    else
        BridgeTask.troughRefillAt = nil
    end
    local moving = BridgeMove ~= nil
        and (BridgeMove.moving == true or BridgeMove.pathing == true or BridgeMove.steering == true)
    local moveBusy = BridgeMove ~= nil and (
        BridgeMove.doorAct ~= nil
        or BridgeMove.cross ~= nil
        or BridgeMove.pendingClimb ~= nil
        or BridgeMove.window ~= nil
    )
    local busy = BridgeTask.troughPending ~= nil
        or BridgeTask.troughFeedPending ~= nil
        or BridgeTask.lootPending ~= nil
        or BridgeTask.troughGrassWaitAt ~= nil
        or (tc ~= nil and tc.phase == "work")
        or moveBusy
        or (w ~= nil and (w.waterFill ~= nil or w.waterPhase == "pour"))
    if not moving and not busy and BridgeTask.troughSigAt ~= nil
            and (Bridge.time - BridgeTask.troughSigAt) > (5 * K.SECOND) then
        U.log("trough stuck phase " .. sig .. " age=" .. string.format("%.1f", Bridge.time - BridgeTask.troughSigAt))
        local nw, nf = troughNeeds(target)
        local waterFailed = BridgeTask.troughPhase == "water" and nw
        local feedFailed = BridgeTask.troughPhase == "feed" and nf
        if waterFailed or feedFailed or BridgeTask.troughPhase == "check" then
            BridgeTask.troughFailed = true
            if waterFailed and BridgeTask.troughSaidNoWater ~= true then
                BridgeTask.troughSaidNoWater = true
                BridgeTask.troughFailed = true
                Bridge.speak("JobTroughNoWater")
            elseif feedFailed and BridgeTask.troughSaidNoFeed ~= true then
                BridgeTask.troughSaidNoFeed = true
                Bridge.speak("JobTroughNoFeed")
            end
        end
        if w ~= nil then
            w.waterPhase = nil
            w.waterFill = nil
            w.phase = nil
        end
        if BridgeTask.troughPhase == "water" then
            BridgeTask.troughPhase = "feed"
        else
            BridgeTask.troughPhase = "done"
        end
        BridgeTask.troughSig = nil
        BridgeTask.troughSigAt = nil
        BridgeTask.resetWalkDest()
    end
    local needWater, needFeed = troughNeeds(target)
    if not needWater and not needFeed then
        if BridgeTask.troughPhase ~= "check" and BridgeTask.troughFailed ~= true then
            BridgeTask.markDone()
        end
        BridgeTask.current = nil
        BridgeTask.troughPhase = nil
        BridgeTask.resetWalkDest()
        return true
    end
    if BridgeTask.troughPhase == "water" then
        if needWater then
            local res = troughWaterUpdate(body, target)
            if res == "feed" then
                BridgeTask.troughPhase = "feed"
                BridgeTask.troughWater = setmetatable({}, { __index = BridgeTask })
                BridgeTask.troughWater.current = target
                BridgeTask.resetWalkDest()
            end
            return true
        end
        BridgeTask.troughPhase = "feed"
        BridgeTask.resetWalkDest()
        return true
    end
    if BridgeTask.troughPhase == "feed" then
        if needFeed then
            local res = troughFeedUpdate(body, target)
            if res == "done" then BridgeTask.troughPhase = "done" end
            return true
        end
        BridgeTask.troughPhase = "done"
        return true
    end
    if BridgeTask.troughPhase == "done" then
        if BridgeTask.troughFailed ~= true then BridgeTask.markDone() end
        BridgeTask.current = nil
        BridgeTask.troughPhase = nil
        BridgeTask.resetWalkDest()
        return true
    end
    if needWater then
        BridgeTask.troughPhase = "water"
    else
        BridgeTask.troughPhase = "feed"
    end
    BridgeTask.resetWalkDest()
    return true
end

function BridgeTask.troughLeave(body)
    local T = BridgeTask.troughWater
    if T ~= nil then
        waterStopSound(body, T)
        if T.waterFill ~= nil then fillSoundStop(body, T.waterFill) end
    end
    pcall(function() BridgeGardening.clearAnim(body) end)
    pcall(function() BridgeTask.clearChop(body) end)
    pcall(BridgeTask.lootAbortAct)
    BridgeTask.troughWater = nil
    BridgeTask.troughClear = nil
    BridgeTask.troughPending = nil
    BridgeTask.troughPendingAt = nil
    BridgeTask.troughFeedPending = nil
    BridgeTask.troughFeedAt = nil
    BridgeTask.troughFeedStart = nil
    BridgeTask.troughFeedItem = nil
    BridgeTask.troughGrassTarget = nil
    BridgeTask.troughGrassWaitAt = nil
    BridgeTask.troughPhase = nil
    BridgeTask.troughTrip = nil
    BridgeTask.troughTripFeed = nil
    BridgeTask.troughFeedApproachFor = nil
    BridgeTask.troughFeedRetryTarget = nil
    BridgeTask.troughFeedPulled = nil
    BridgeTask.troughWaterApproachFor = nil
    BridgeTask.troughSig = nil
    BridgeTask.troughSigAt = nil
    BridgeTask.troughRefillAt = nil
    BridgeTask.troughFailed = nil
    BridgeTask.troughSaidWater = nil
    BridgeTask.troughSaidRefill = nil
    BridgeTask.troughSaidPour = nil
    BridgeTask.troughSaidFeed = nil
    BridgeTask.troughSaidGrass = nil
    BridgeTask.troughSaidNoWater = nil
    BridgeTask.troughSaidNoFeed = nil
    BridgeTask.troughSaidFull = nil
    BridgeTask.waterHandsSet = nil
    BridgeTask.waterSavedPrimary = nil
    BridgeTask.waterSavedSecondary = nil
    BridgeTask.waterSoundId = nil
    BridgeTask.waterEmitter = nil
    if body ~= nil then
        pcall(function() body:setVariable("PourType", "") end)
        pcall(function() body:setVariable("PerformingAction", "") end)
    end
end
