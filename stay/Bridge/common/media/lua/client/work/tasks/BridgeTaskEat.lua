local T = BridgeTask
local U = T.U
local applyEat = T.applyEat

function BridgeTask.eatPick(body)
    if body == nil then return nil end
    local items = nil
    pcall(function() items = BridgeInventoryScan.items(body) end)
    if type(items) ~= "table" then return nil end
    for i = 1, #items do
        local it = items[i]
        if it ~= nil and BridgeTask.eatRefusal(it) == nil then return { item = it } end
    end
    return nil
end

function BridgeTask.eatFetchTarget(body, item)
    if body == nil or item == nil then return nil end
    local cont = nil
    pcall(function() cont = item:getContainer() end)
    if cont == nil then return nil end
    if U.ownedByBody(body, item) then return nil end
    if BridgeWorkSelect == nil or type(BridgeWorkSelect.lootTargetForContainer) ~= "function" then return nil end
    local target = nil
    pcall(function() target = BridgeWorkSelect.lootTargetForContainer(cont, { item }) end)
    return target
end

BridgeTask.kinds.eat = {}

BridgeTask.kinds.eat.unavailableSpeech = "EatNoFood"

function BridgeTask.kinds.eat.available(body) return BridgeTask.EAT_ENABLED == 1 end

function BridgeTask.kinds.eat.missing(body)
    local pick = BridgeTask.eatPick(body)
    if pick == nil then return "eatItem" end
    return nil
end

function BridgeTask.kinds.eat.update(body)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
    if BridgeTask.EAT_ENABLED ~= 1 then return BridgeTask.finish() end
    local eat = BridgeTask.eat
    if eat == nil then return BridgeTask.finish() end
    if eat.phase == nil then
        local item = eat.want
        if item == nil then
            local pick = BridgeTask.eatPick(body)
            if pick ~= nil then item = pick.item end
        end
        if item == nil then
            if BridgeTask.chore ~= true then Bridge.speak("EatNoFood") end
            return BridgeTask.finish()
        end
        local why = BridgeTask.eatRefusal(item)
        if why ~= nil then
            if BridgeTask.chore ~= true then Bridge.speak(why) end
            return BridgeTask.finish()
        end
        if not BridgeTask.eatReady() then
            if BridgeTask.chore ~= true then Bridge.speak("EatNotHungry") end
            return BridgeTask.finish()
        end
        eat.item = item
        eat.since = Bridge.time
        eat.ticks = BridgeTask.EAT_TICKS
        eat.bitesDone = 0
        eat.sound = nil
        pcall(function() eat.sound = item:getCustomEatSound() end)
        if type(eat.sound) ~= "string" or eat.sound == "" then eat.sound = BridgeTask.EAT_SOUND end
        if U.ownedByBody(body, item) then
            eat.phase = "eat"
            pcall(function() body:setVariable("BumpAnimFinished", false) end)
            pcall(function() body:setBumpType(BridgeTask.EAT_ANIM) end)
            BridgeTask.info = "eating"
            return true
        end
        local target = BridgeTask.eatFetchTarget(body, item)
        if target == nil then
            BridgeTask.info = "eat: item not hers"
            return BridgeTask.finish()
        end
        eat.target = target
        eat.phase = "fetch"
        eat.fetchTries = 0
        BridgeTask.info = "eat: fetching"
        return true
    end
    if eat.phase == "fetch" then
        local item = eat.item
        local target = eat.target
        if item == nil or target == nil then
            BridgeTask.info = "eat: no fetch target"
            return BridgeTask.finish()
        end
        if U.ownedByBody(body, item) then
            eat.phase = "eat"
            eat.since = Bridge.time
            eat.bitesDone = 0
            pcall(function() body:setVariable("BumpAnimFinished", false) end)
            pcall(function() body:setBumpType(BridgeTask.EAT_ANIM) end)
            BridgeTask.info = "eating"
            return true
        end
        local present = false
        pcall(function() present = target.cont ~= nil and target.cont:contains(item) end)
        if not present then
            BridgeTask.info = "eat: food gone from source"
            return BridgeTask.finish()
        end
        local walk = BridgeTask.walkTo(body, target, BridgeTask.LOOT_RANGE, true)
        if walk == "unreachable" then
            BridgeTask.info = "eat: source unreachable"
            return BridgeTask.finish()
        end
        if walk ~= "arrived" then
            BridgeTask.info = "eat: walking to food"
            return true
        end
        pcall(function() BridgeMove.stopPath(body) end)
        if BridgeTask.lootPending ~= nil then
            local here = false
            pcall(function() here = target.cont:contains(BridgeTask.lootPending) end)
            if here then
                if (Bridge.time - (BridgeTask.lootPendingAt or Bridge.time)) < BridgeTask.LOOT_TRANSFER_WAIT then
                    BridgeTask.info = "eat: taking food"
                    return true
                end
                pcall(BridgeTask.lootAbortAct)
            end
            BridgeTask.lootPending, BridgeTask.lootPendingAt = nil, nil
            BridgeTask.lootAct, BridgeTask.lootSrc = nil, nil
        end
        if U.ownedByBody(body, item) then
            eat.phase = "eat"
            eat.since = Bridge.time
            eat.bitesDone = 0
            pcall(function() body:setVariable("BumpAnimFinished", false) end)
            pcall(function() body:setBumpType(BridgeTask.EAT_ANIM) end)
            BridgeTask.info = "eating"
            return true
        end
        eat.fetchTries = (eat.fetchTries or 0) + 1
        if eat.fetchTries > 2 then
            BridgeTask.info = "eat: take failed"
            return BridgeTask.finish()
        end
        local dest = nil
        pcall(function() dest = BridgeInventory.overflowDest(body, BridgeData.owner(), item, nil) end)
        if dest == nil then
            BridgeTask.info = "eat: no room for food"
            return BridgeTask.finish()
        end
        if BridgeTask.lootTake(body, target, item, dest) then
            BridgeTask.lootPending = item
            BridgeTask.lootPendingAt = Bridge.time
            BridgeTask.info = "eat: taking food"
            return true
        end
        BridgeTask.info = "eat: take failed"
        return BridgeTask.finish()
    end
    pcall(function()
        if tostring(body:getBumpType()) ~= BridgeTask.EAT_ANIM then body:setBumpType(BridgeTask.EAT_ANIM) end
    end)
    local elapsed = (Bridge.time - (eat.since or Bridge.time)) * U.ffMult()
    local ticks = eat.ticks or BridgeTask.EAT_TICKS
    for i = 1, 3 do
        local boundary = i * ticks / 4
        if elapsed >= boundary and (eat.bitesDone or 0) < i then
            eat.bitesDone = i
            if BridgeSound ~= nil and type(BridgeSound.sfx) == "function" then
                pcall(function() BridgeSound.sfx(body, eat.sound or BridgeTask.EAT_SOUND) end)
            end
        end
    end
    if elapsed >= ticks then
        pcall(function() body:setBumpType("") end)
        local item = eat.item
        if item ~= nil then applyEat(body, item) end
        BridgeTask.doneCount = (BridgeTask.doneCount or 0) + 1
        BridgeTask.setEatCooldown()
        BridgeTask.info = "eat done"
        return BridgeTask.finish()
    end
    BridgeTask.info = "eating"
    return true
end

function BridgeTask.kinds.eat.leave(body)
    if body ~= nil then
        pcall(function()
            if tostring(body:getBumpType()) == BridgeTask.EAT_ANIM then body:setBumpType("") end
        end)
    end
    local eat = BridgeTask.eat
    if body ~= nil and eat ~= nil then
        local snd = eat.sound or BridgeTask.EAT_SOUND
        pcall(function() body:getEmitter():stopSoundByName(snd) end)
    end
    if BridgeTask.lootPending ~= nil then
        pcall(BridgeTask.lootAbortAct)
        BridgeTask.lootPending, BridgeTask.lootPendingAt = nil, nil
    end
    BridgeTask.eat = nil
end
