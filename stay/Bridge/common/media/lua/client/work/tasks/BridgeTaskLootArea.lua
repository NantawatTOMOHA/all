local T = BridgeTask
local K = T.K
local S = T.S
local U = T.U
local restoreForcedWalk = T.restoreForcedWalk

function BridgeTask.lootDests(body)
    local out = {}
    if body == nil then return out end
    if BridgeInventory ~= nil and BridgeInventory.wornBags ~= nil then
        pcall(function()
            for _, bag in ipairs(BridgeInventory.wornBags(body)) do
                local inv = nil
                pcall(function() inv = bag:getInventory() end)
                if inv ~= nil then out[#out + 1] = inv end
            end
        end)
    end
    local main = nil
    pcall(function() main = body:getInventory() end)
    if main ~= nil then out[#out + 1] = main end
    return out
end

function BridgeTask.lootDestsCached(body)
    if body == nil then return {} end
    local now = Bridge.time or 0
    local gen = 0
    if BridgeInventory ~= nil then gen = tonumber(BridgeInventory.wornBagGen) or 0 end
    if BridgeTask.lootDestsBody == body and BridgeTask.lootDestsCache ~= nil
            and (BridgeTask.lootDestsGen or -1) == gen
            and (now - (BridgeTask.lootDestsAt or 0)) < (BridgeTask.LOOT_DESTS_TTL or 30) then
        return BridgeTask.lootDestsCache
    end
    local d = BridgeTask.lootDests(body)
    BridgeTask.lootDestsBody = body
    BridgeTask.lootDestsGen = gen
    BridgeTask.lootDestsAt = now
    BridgeTask.lootDestsCache = d
    return d
end

function BridgeTask.lootDestFor(body, item, dests)
    if item == nil or dests == nil then return nil end
    if BridgeInventory ~= nil and type(BridgeInventory.capBlocked) == "function" and BridgeInventory.capBlocked() then
        return nil
    end
    for i = 1, #dests do
        local ok = nil
        pcall(function() ok = BridgeInventory.roomVerdict(dests[i], item, nil, true) end)
        if ok == true then return dests[i] end
    end
    return nil
end

function BridgeTask.lootWeight(item)
    local w = nil
    pcall(function() w = item:getActualWeight() end)
    if type(w) ~= "number" or w < 0 then
        w = nil
        pcall(function() w = item:getUnequippedWeight() end)
    end
    if type(w) ~= "number" or w < 0 then w = 0 end
    return w
end

function BridgeTask.actualWeight(item)
    return BridgeTask.lootWeight(item)
end

function BridgeTask.batchWeight(item)
    local w = BridgeTask.actualWeight(item)
    if w > 3 then w = 3 end
    return w
end

function BridgeTask.transferTime(group, chr)
    if chr == nil and BridgeData ~= nil and type(BridgeData.owner) == "function" then
        pcall(function() chr = BridgeData.owner() end)
    end
    local w = 0
    for i = 1, #(group or {}) do w = w + BridgeTask.batchWeight(group[i]) end
    if w > 3 then w = 3 end
    local t = 50 * w + 25
    pcall(function()
        if chr == nil then return end
        if chr:hasTrait(CharacterTrait.DEXTROUS) then t = t * 0.5 end
        if chr:hasTrait(CharacterTrait.ALL_THUMBS) or chr:isWearingAwkwardGloves() then t = t * 2 end
        if chr:isTimedActionInstant() then t = 1 end
    end)
    if t < 30 then t = 30 end
    return math.floor(t + 0.5)
end

function BridgeTask.remainingCapacity(cont, chr)
    if cont == nil then return math.huge end
    local cap, load = nil, nil
    pcall(function() cap = cont:getEffectiveCapacity(chr) end)
    if type(cap) ~= "number" or cap <= 0 then return math.huge end
    pcall(function() load = cont:getContentsWeight() end)
    if type(load) ~= "number" then load = 0 end
    pcall(function() load = ItemContainer.floatingPointCorrection(load) end)
    if type(load) ~= "number" then return math.huge end
    local free = cap - load
    if free < 0 then free = 0 end
    return free
end

function BridgeTask.batchLimit(item, remainingCapacity)
    local budget = tonumber(BridgeTask.TRANSFER_WEIGHT_BUDGET) or 3
    local maxBatch = tonumber(BridgeTask.TRANSFER_MAX_BATCH) or 100
    local minBatch = tonumber(BridgeTask.TRANSFER_MIN_BATCH) or 1
    local w = BridgeTask.batchWeight(item)
    if w < 0.001 then w = 0.001 end
    local cap = math.floor(budget / w)
    if cap < minBatch then cap = minBatch end
    if cap > maxBatch then cap = maxBatch end
    local left = tonumber(remainingCapacity)
    if left ~= nil and left ~= math.huge then
        local aw = BridgeTask.actualWeight(item)
        if aw < 0.001 then aw = 0.001 end
        local byCapacity = math.floor(left / aw)
        if byCapacity < minBatch then byCapacity = minBatch end
        if cap > byCapacity then cap = byCapacity end
    end
    return cap
end

S.lootTraceSeen = {}

local function lootTrace(key, text)
    if Bridge == nil or not Bridge.verbose then return end
    if S.lootTraceSeen[key] then return end
    S.lootTraceSeen[key] = true
    U.log(text)
end

function BridgeTask.lootFilter(item, kind)
    if item == nil or BridgeData == nil then return false end
    local thData = nil
    pcall(function() thData = item:getModData() end)
    if type(thData) == "table" and thData.TH_PhantomItem == true then
        return true
    end
    local isMap = false
    pcall(function() isMap = item:IsMap() == true end)
    if isMap then
        local stash = nil
        pcall(function() stash = item:getStashMap() end)
        if type(stash) == "string" and stash ~= "" then
            if Bridge ~= nil and Bridge.verbose then
                lootTrace("map|" .. tostring(item:getType()), "loot skip annotated map")
            end
            return true
        end
    end
    local rec = Bridge ~= nil and Bridge.store or nil
    local maxW = BridgeData.lootMaxWeight(rec)
    local w = BridgeTask.lootWeight(item)
    if maxW > 0 and w > maxW then
        if Bridge ~= nil and Bridge.verbose then
            local t = tostring(item:getType())
            lootTrace("heavy|" .. t .. "|" .. tostring(maxW),
                string.format("loot skip heavy %s w=%.2f > %.2f", t, w, maxW))
        end
        return true
    end
    local pool = nil
    pcall(function() pool = BridgeSocial.receivePool(item) end)
    local allowed = true
    pcall(function() allowed = BridgeData.lootPoolAllowed(rec, pool, item) == true end)
    if not allowed then
        if Bridge ~= nil and Bridge.verbose then
            local disp = nil
            pcall(function() disp = item:getDisplayCategory() end)
            local t = tostring(item:getType())
            lootTrace("cat|" .. t .. "|" .. tostring(pool),
                string.format("loot skip cat %s pool=%s disp=%s", t, tostring(pool), tostring(disp)))
        end
        return true
    end
    if Bridge ~= nil and Bridge.verbose then
        local disp = nil
        pcall(function() disp = item:getDisplayCategory() end)
        local t = tostring(item:getType())
        lootTrace("take|" .. t .. "|" .. tostring(pool),
            string.format("loot take %s pool=%s disp=%s", t, tostring(pool), tostring(disp)))
    end
    return false
end

function BridgeTask.lootItems(body, target)
    if target == nil then return {} end
    local c = target.cont
    if c == nil then return {} end
    local size = 0
    pcall(function() size = c:getItems():size() end)
    if target._lootCache ~= nil and target._lootCacheSize == size then
        return target._lootCache
    end
    local items = {}
    if type(target.only) == "table" and #target.only > 0 then
        for i = 1, #target.only do
            local it = target.only[i]
            local present = false
            pcall(function() present = it ~= nil and c:contains(it) == true end)
            if present then items[#items + 1] = { item = it, w = BridgeTask.lootWeight(it) } end
        end
        table.sort(items, function(a, b) return a.w < b.w end)
        target._lootCache = items
        target._lootCacheSize = size
        return items
    end
    pcall(function()
        local list = c:getItems()
        if list == nil then return end
        for i = 0, list:size() - 1 do
            local it = list:get(i)
            if it ~= nil then
                local skip = false
                if BridgeTask.lootFilter ~= nil then
                    pcall(function() skip = BridgeTask.lootFilter(it, target.kind) == true end)
                end
                if not skip then items[#items + 1] = { item = it, w = BridgeTask.lootWeight(it) } end
            end
        end
    end)
    table.sort(items, function(a, b) return a.w < b.w end)
    target._lootCache = items
    target._lootCacheSize = size
    return items
end

function BridgeTask.lootScan(body)
    if body == nil then return false, false end
    local dests = BridgeTask.lootDestsCached(body)
    local budget = BridgeTask.LOOT_SCAN_BUDGET
    local wanted = false
    for i = 1, #BridgeTask.queue do
        local list = BridgeTask.lootItems(body, BridgeTask.queue[i])
        if #list > 0 then wanted = true end
        for j = 1, #list do
            budget = budget - 1
            if budget < 0 then return true, true end
            if BridgeTask.lootDestFor(body, list[j].item, dests) ~= nil then return wanted, true end
        end
    end
    return wanted, false
end

function BridgeTask.lootAnyFits(body)
    local _, fits = BridgeTask.lootScan(body)
    return fits
end

function BridgeTask.lootQueueFits(body)
    return BridgeTask.lootAnyFits(body)
end

function BridgeTask.lootAnim(cont)
    if BridgeInventory ~= nil and BridgeInventory.lootAnimFor ~= nil then
        local a = nil
        pcall(function() a = BridgeInventory.lootAnimFor(cont) end)
        if a ~= nil then return a end
    end
    return BridgeTask.LOOT_MID
end

function BridgeTask.lootTake(body, target, item, dest)
    local src = nil
    pcall(function() src = item:getContainer() end)
    if src == nil and target ~= nil then src = target.cont end
    if src == nil or dest == nil then return false end
    local act = nil
    local chr = BridgeData ~= nil and BridgeData.owner() or nil
    pcall(function() act = ISInventoryTransferAction:new(chr, item, src, dest) end)
    if act == nil then return false end
    pcall(function()
        local only = (target ~= nil and type(target.only) == "table" and #target.only > 0)
            and target.only or nil
        local weightMode = BridgeTask.transferMode ~= "legacy"
        local full = item:getFullType()
        local group = { item }
        local cap = BridgeTask.LOOT_BATCH_MAX or 20
        local remaining = math.huge
        local budget, actual = 0, 0
        if weightMode and type(BridgeTask.batchLimit) == "function" then
            remaining = BridgeTask.remainingCapacity(dest, chr)
            cap = BridgeTask.batchLimit(item, remaining)
            budget = BridgeTask.batchWeight(item)
            actual = BridgeTask.actualWeight(item)
        end
        local function fits(it)
            if #group >= cap then return false end
            if not weightMode then return true end
            local bw = BridgeTask.batchWeight(it)
            local aw = BridgeTask.actualWeight(it)
            if budget + bw > BridgeTask.TRANSFER_WEIGHT_BUDGET + 1e-9 then return false end
            if remaining ~= math.huge and actual + aw > remaining + 1e-9 then return false end
            budget = budget + bw
            actual = actual + aw
            return true
        end
        if only ~= nil then
            for i = 1, #only do
                local it = only[i]
                local same = false
                if it ~= item then
                    pcall(function() same = it:getContainer() == src and it:getFullType() == full end)
                end
                if same then
                    if not fits(it) then break end
                    group[#group + 1] = it
                end
            end
        else
            local size = 0
            pcall(function() size = src:getItems():size() end)
            local now = Bridge.time or 0
            local cache = BridgeTask.lootSrcCache
            local ttl = BridgeTask.LOOT_SRC_TTL or 120
            if cache == nil or cache.src ~= src or size > (cache.size or 0)
                    or (now - (cache.at or 0)) > ttl then
                cache = { src = src, size = size, entries = {}, at = now }
                pcall(function()
                    local list = src:getItems()
                    for i = 0, list:size() - 1 do
                        local it = list:get(i)
                        if it ~= nil then
                            local f = nil
                            pcall(function() f = it:getFullType() end)
                            cache.entries[#cache.entries + 1] = { item = it, full = f }
                        end
                    end
                end)
                BridgeTask.lootSrcCache = cache
            elseif size < (cache.size or 0) then
                local kept = {}
                for i = 1, #cache.entries do
                    local e = cache.entries[i]
                    local it = e.item
                    local same = false
                    if it ~= nil then pcall(function() same = it:getContainer() == src end) end
                    if same then kept[#kept + 1] = e end
                end
                cache.entries = kept
                cache.size = size
                cache.at = now
            end
            for i = 1, #cache.entries do
                local e = cache.entries[i]
                local it = e.item
                local same = false
                if it ~= nil and it ~= item and e.full == full then
                    pcall(function() same = it:getContainer() == src end)
                end
                if same then
                    if not fits(it) then break end
                    group[#group + 1] = it
                end
            end
        end
        local t = BridgeTask.transferTime(group)
        act.maxTime = t
        act.bridgeMinTime = t
        if #group > 1 then
            if isClient() then
                if act.bridgeRelay ~= nil then
                    act.queueList = { { items = group, time = t, type = full } }
                    act.bridgeRelay.group = group
                else
                    act.group = group
                end
            else
                act.queueList = { { items = group, time = t, type = full } }
            end
        end
    end)
    pcall(function() act.bridgeHerLoot = BridgeTask.lootAnim(src) end)
    act.bridgeWithdrawTask = true
    BridgeTask.lootAct = act
    BridgeTask.lootSrc = src
    local ok = false
    pcall(function()
        if BridgeQueue ~= nil and BridgeQueue.push ~= nil then
            BridgeQueue.push(act)
        else
            ISTimedActionQueue.add(act)
        end
        ok = true
    end)
    return ok
end

function BridgeTask.lootAbortAct()
    local act = BridgeTask.lootAct
    BridgeTask.lootAct = nil
    BridgeTask.lootSrc = nil
    if act == nil then return end
    local started = act.started == true
    if not started and act.action ~= nil and BridgeQueue ~= nil
            and getmetatable(act.action) == BridgeQueue.Fake then
        started = act.action.started == true
    end
    if not started and act.loopSound ~= nil then started = true end
    pcall(function()
        if BridgeQueue ~= nil and BridgeQueue.indexOf ~= nil then
            local i = BridgeQueue.indexOf(act)
            if i ~= nil then table.remove(BridgeQueue.jobs, i) end
        end
        if started then
            act:stop()
        else
            act:forceCancel()
        end
    end)
end

function BridgeTask.lootSay(item, kind)
    if BridgeTask.lootFullSaid then return end
    if BridgeMoments == nil or BridgeMoments.say == nil then return end
    local event = nil
    local pool = nil
    if item ~= nil and BridgeSocial ~= nil and BridgeSocial.receivePool ~= nil then
        pcall(function() pool = BridgeSocial.receivePool(item) end)
    end
    if pool == "ReceiveGun" or pool == "ReceiveAmmo" or pool == "ReceiveAmmoParts" then
        if BridgeGunTalk ~= nil and BridgeGunTalk.loot ~= nil then
            pcall(function() BridgeGunTalk.loot(pool, item, kind) end)
        end
        return
    end
    if kind == "floor" then event = "LootGround"
    elseif kind == "body" then event = "LootCorpse" end
    if event == nil and type(pool) == "string" and string.sub(pool, 1, 7) == "Receive" then
        local cand = "Loot" .. string.sub(pool, 8)
        local exists = false
        pcall(function() exists = BridgeSpeech.exists("IGUI_NotAlone_Soc_" .. cand .. "_Near_1") end)
        if exists then
            event = cand
        end
    end
    if event == nil then
        if ZombRand(100) >= 30 then return end
        event = "EvLooting"
    end
    pcall(function() BridgeMoments.say(event, BridgeTask.LOOT_SAY_COOLDOWN, true, "Loot") end)
end

function BridgeTask.lootSayFull()
    if BridgeTask.lootFullSaid then return end
    BridgeTask.lootFullSaid = true
    BridgeTask.lootSaid = true
    if BridgeMoments == nil or BridgeMoments.say == nil then return end
    pcall(function() BridgeMoments.say("LootFull", 0, true, "LootFull") end)
end

BridgeTask.kinds.lootArea = {}

function BridgeTask.forceIdle(body)
    if body == nil then return end
    pcall(function()
        if BridgeMove ~= nil then
            BridgeMove.stopPath(body)
            BridgeMove.moving = false
            BridgeMove.pathing = false
            BridgeMove.steering = false
        end
        body:setVariable("bPathfind", false)
        pcall(function() body:setMoving(false) end)
        local asn = tostring(body:getActionStateName())
        if asn == "walktoward" or asn == "pathfind" then
            if ZombieIdleState ~= nil and ZombieIdleState.instance ~= nil then
                body:changeState(ZombieIdleState.instance())
            end
        end
    end)
end

function BridgeTask.kinds.lootArea.available(body)
    return BridgeTask.LOOTING_ENABLED == 1
end

function BridgeTask.kinds.lootArea.missing(body)
    return nil
end

function BridgeTask.kinds.lootArea.update(body)
    if BridgeTask.LOOTING_ENABLED ~= 1 then return BridgeTask.finish() end
    if BridgeMove ~= nil then
        BridgeMove.forcedWalk = "Walk"
    end
    pcall(function()
        if BridgeMove ~= nil and BridgeMove.doorAct == nil and BridgeMove.window == nil and BridgeMove.cross == nil
                and tostring(body:getActionStateName()) == "bumped"
                and tostring(body:getBumpType()) == "Stand" then
            if BridgeMove.releaseBump ~= nil then BridgeMove.releaseBump(body) end
        end
    end)

    local target = BridgeTask.current
    if target == nil then
        if #BridgeTask.queue == 0 then return BridgeTask.finish() end
        local bx, by = body:getX(), body:getY()
        local bestI, bestD = nil, nil
        local bestAnyI, bestAnyD = nil, nil
        local bodyKey = BridgeTask.enclosureKey(body)
        local i = 1
        while i <= #BridgeTask.queue do
            local t = BridgeTask.queue[i]
            local empty = false
            pcall(function() empty = t.cont == nil or t.cont:getItems():size() == 0 end)
            if empty then
                table.remove(BridgeTask.queue, i)
            else
                local d = (bx - t.x) ^ 2 + (by - t.y) ^ 2
                if bestAnyD == nil or d < bestAnyD then bestAnyD = d; bestAnyI = i end
                local sq = nil
                pcall(function() sq = getCell():getGridSquare(t.x, t.y, t.z) end)
                if bodyKey == nil or BridgeTask.enclosureKeyOf(sq) == bodyKey then
                    if bestD == nil or d < bestD then bestD = d; bestI = i end
                end
                i = i + 1
            end
        end
        if bestI == nil then bestI, bestD = bestAnyI, bestAnyD end
        if bestI == nil then return BridgeTask.finish() end
        target = table.remove(BridgeTask.queue, bestI)
        BridgeTask.current = target
        BridgeTask.phase = "walk"
        BridgeTask.since = Bridge.time
        BridgeRoute.state.spot = nil
        BridgeTask.routeReset()
        BridgeTask.still = 0
        BridgeTask.checkX = nil
        BridgeTask.animHold = 0
        BridgeTask.bestD = nil
        BridgeTask.progressAt = Bridge.time
        BridgeTask.pathFails = 0
        BridgeTask.pathFailTick = nil
        BridgeTask.lootList = nil
        BridgeTask.lootIdx = nil
        BridgeTask.lootPending = nil
        BridgeTask.lootPendingAt = nil
        BridgeTask.lootTook = 0
        BridgeTask.lootNoRoom = 0
        BridgeTask.lootSaid = false
        BridgeTask.lootSettled = false
        BridgeTask.openingRef, BridgeTask.openingKey, BridgeTask.openingTries = nil, nil, nil
    BridgeTask.openingSince = nil
    end

    local walk, why = BridgeTask.walkTo(body, target, BridgeTask.LOOT_RANGE, true)
    if walk == "unreachable" then
        pcall(function()
            local d = math.sqrt((body:getX() - (target.x + 0.5)) ^ 2 + (body:getY() - (target.y + 0.5)) ^ 2)
            local clear = BridgeTask.adjacentClear(body, getCell():getGridSquare(target.x, target.y, target.z))
            local snap = BridgeTask.lastUnreachable
            local branch = snap ~= nil and tostring(snap.branch) or "-"
            local dGoal = snap ~= nil and snap.dGoal or -1
            local dSpot = snap ~= nil and snap.dSpot or d
            U.log(string.format("loot drop %d,%d,%d why=%s branch=%s d=%.2f dGoal=%.2f dSpot=%.2f clear=%s bx=%.1f by=%.1f",
                target.x, target.y, target.z, tostring(why), branch, d, dGoal, dSpot, tostring(clear), body:getX(), body:getY()))
        end)
        return BridgeTask.dropTarget(why)
    end
    if walk == "walking" then return true end

    local climbing = false
    pcall(function()
        local asn = tostring(body:getActionStateName())
        climbing = asn == "climbwindow" or asn == "climbfence"
            or (BridgeMove ~= nil and (BridgeMove.pendingClimb ~= nil or BridgeMove.cross ~= nil))
    end)
    if climbing then
        BridgeTask.info = "climbing"
        return true
    end

    if BridgeTask.phase ~= "loot" then
        BridgeTask.phase = "loot"
        BridgeTask.since = Bridge.time
        BridgeTask.lootSettled = false
        BridgeTask.info = "looting"
        pcall(function() body:faceLocationF(target.x + 0.5, target.y + 0.5) end)
    end
    BridgeTask.forceIdle(body)

    local pend = BridgeTask.lootPending
    if pend ~= nil then
        local src = BridgeTask.lootSrc
        local here = false
        pcall(function() here = src ~= nil and src:contains(pend) end)
        if (not here) or (Bridge.time - (BridgeTask.lootPendingAt or Bridge.time)) > BridgeTask.LOOT_TRANSFER_WAIT then
            BridgeTask.lootPending = nil
            BridgeTask.lootPendingAt = nil
            if not here then
                BridgeTask.lootAct = nil
                BridgeTask.lootSrc = nil
                BridgeTask.lootTook = (BridgeTask.lootTook or 0) + 1
                if Bridge ~= nil and type(Bridge.lootAdd) == "function" then Bridge.lootAdd("area", pend) end
                if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
                if not BridgeTask.lootSaid then
                    BridgeTask.lootSaid = true
                    pcall(function() BridgeTask.lootSay(pend, target.kind) end)
                end
            else
                BridgeTask.lootAbortAct()
            end
        end
        return true
    end

    if not BridgeTask.lootSettled then
        local moving = false
        pcall(function()
            local asn = tostring(body:getActionStateName())
            moving = (asn == "walktoward" or asn == "pathfind")
                or (BridgeMove ~= nil and BridgeMove.moving == true)
        end)
        if moving and (Bridge.time - (BridgeTask.since or Bridge.time)) < (3 * K.SECOND) / U.ffMult() then
            BridgeTask.forceIdle(body)
            BridgeTask.info = "settling"
            return true
        end
        BridgeTask.lootSettled = true
    end

    if BridgeTask.lootNextAt ~= nil and Bridge.time < BridgeTask.lootNextAt then return true end

    local list = BridgeTask.lootList
    if list == nil then
        list = BridgeTask.lootItems(body, target)
        BridgeTask.lootList = list
        BridgeTask.lootIdx = 0
    end
    local dests = BridgeTask.lootDestsCached(body)
    while true do
        BridgeTask.lootIdx = (BridgeTask.lootIdx or 0) + 1
        local entry = list[BridgeTask.lootIdx]
        if entry == nil then
            local full = false
            if (BridgeTask.lootNoRoom or 0) > 0 and not BridgeTask.lootQueueFits(body) then full = true end
            BridgeTask.current = nil
            BridgeTask.lootList = nil
            BridgeTask.lootIdx = nil
            pcall(function() BridgeMove.stopPath(body) end)
            if BridgeMove ~= nil and BridgeMove.releaseBump ~= nil then pcall(BridgeMove.releaseBump, body) end
            BridgeTask.markDone()
            if full then
                BridgeTask.lootFull = true
                return BridgeTask.finish()
            end
            if #BridgeTask.queue == 0 then return BridgeTask.finish() end
            return true
        end
        local item = entry.item
        local present = false
        pcall(function() present = target.cont ~= nil and target.cont:contains(item) end)
        local skip = false
        if type(target.only) ~= "table" or #target.only == 0 then
            pcall(function() skip = BridgeTask.lootFilter(item, target.kind) == true end)
        end
        if present and not skip then
            local dest = BridgeTask.lootDestFor(body, item, dests)
            if dest == nil then
                BridgeTask.lootNoRoom = (BridgeTask.lootNoRoom or 0) + 1
                pcall(BridgeTask.lootSayFull)
            elseif BridgeTask.lootTake(body, target, item, dest) then
                BridgeTask.lootPending = item
                BridgeTask.lootPendingAt = Bridge.time
                BridgeTask.lootNextAt = Bridge.time + BridgeTask.LOOT_ITEM_TIME / U.ffMult()
                pcall(function() body:faceLocationF(target.x + 0.5, target.y + 0.5) end)
                return true
            end
        end
    end
end

function BridgeTask.kinds.lootArea.leave(body)
    BridgeTask.clearChop(body)
    if BridgeMove ~= nil and BridgeMove.releaseBump ~= nil then pcall(BridgeMove.releaseBump, body) end
    pcall(BridgeTask.lootAbortAct)
    restoreForcedWalk()
    BridgeTask.lootList = nil
    BridgeTask.lootIdx = nil
    BridgeTask.lootPending = nil
    BridgeTask.lootPendingAt = nil
    BridgeTask.lootDestsBody = nil
    BridgeTask.lootDestsCache = nil
    BridgeTask.lootSrcCache = nil
    BridgeTask.deferred = {}
end
