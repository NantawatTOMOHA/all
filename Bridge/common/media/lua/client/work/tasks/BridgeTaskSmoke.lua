local T = BridgeTask
local U = T.U

BridgeTask.kinds.smoke = {}

BridgeTask.kinds.smoke.unavailableSpeech = "SmokeNoCigarette"

function BridgeTask.kinds.smoke.missing(body)
    local pick = BridgeTask.smokePick(body)
    if pick == nil then return "smokeItem" end
    local item = pick.item
    if BridgeTask.smokeFireSource(body, item) == nil then return "lighter" end
    return nil
end

function BridgeTask.kinds.smoke.available(body)
    return BridgeTask.SMOKE_ENABLED == 1
end

function BridgeTask.kinds.smoke.update(body)
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end
    if BridgeTask.SMOKE_ENABLED ~= 1 then return BridgeTask.finish() end
    local smoke = BridgeTask.smoke
    if smoke == nil then return BridgeTask.finish() end
    if smoke.phase == nil then
        local pick = nil
        if smoke.want ~= nil then pick = BridgeTask.smokePickFrom(body, smoke.want) end
        if pick == nil then pick = BridgeTask.smokePick(body) end
        if pick == nil then
            if BridgeTask.chore ~= true then Bridge.speak("SmokeNoCigarette") end
            return BridgeTask.finish()
        end
        local single = pick.item
        if single == nil and pick.pack ~= nil then
            single = BridgeTask.smokeExtract(body, pick.pack)
        end
        if single == nil and pick.carton ~= nil then
            local pack = BridgeTask.smokeUnpackCarton(body, pick.carton)
            if pack ~= nil then
                pick.pack = pack
                single = BridgeTask.smokeExtract(body, pack)
            end
        end
        if single == nil then
            if BridgeTask.chore ~= true then Bridge.speak("SmokeNoCigarette") end
            return BridgeTask.finish()
        end
        smoke.item = single
        smoke.pack = pick.pack
        local tool, sound = BridgeTask.smokeFireSource(body, single)
        if tool == nil then
            if BridgeTask.chore ~= true then Bridge.speak("SmokeNoLighter") end
            return BridgeTask.finish()
        end
        smoke.soundTool = sound
        BridgeTask.smokeHoldProp(body, single)
        smoke.phase = "light"
        smoke.since = Bridge.time
        BridgeTask.info = "smoke light"
        return true
    end
    if smoke.phase == "light" then
        if smoke.soundTool ~= nil and BridgeSound ~= nil and type(BridgeSound.sfx) == "function" then
            pcall(function() BridgeSound.sfx(body, smoke.soundTool) end)
        end
        smoke.phase = "smoke"
        smoke.since = Bridge.time
        smoke.ticks = BridgeTask.SMOKE_TICKS
        smoke.puffsDone = 0
        pcall(function() body:setVariable("BumpAnimFinished", false) end)
        pcall(function() body:setBumpType(BridgeTask.SMOKE_ANIM) end)
        BridgeTask.info = "smoking"
        return true
    end
    pcall(function()
        if tostring(body:getBumpType()) ~= BridgeTask.SMOKE_ANIM then body:setBumpType(BridgeTask.SMOKE_ANIM) end
    end)
    local elapsed = (Bridge.time - (smoke.since or Bridge.time)) * U.ffMult()
    local ticks = smoke.ticks or BridgeTask.SMOKE_TICKS
    local puffs = BridgeTask.SMOKE_PUFFS
    for i = 1, puffs do
        local boundary = i * ticks / (puffs + 1)
        if elapsed >= boundary and (smoke.puffsDone or 0) < i then
            smoke.puffsDone = i
            if BridgeSmokeCompat ~= nil and type(BridgeSmokeCompat.puff) == "function" then
                pcall(BridgeSmokeCompat.puff, body)
            end
            if BridgeSound ~= nil and type(BridgeSound.sfx) == "function" then
                pcall(function() BridgeSound.sfx(body, BridgeTask.SMOKE_SOUND) end)
            end
        end
    end
    if elapsed >= ticks then
        pcall(function() body:setBumpType("") end)
        local item = smoke.item
        if item ~= nil and BridgeGunRules ~= nil and type(BridgeGunRules.removeItem) == "function" then
            pcall(BridgeGunRules.removeItem, item)
        end
        smoke.consumed = true
        if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
        BridgeTask.doneCount = (BridgeTask.doneCount or 0) + 1
        BridgeTask.setSmokeCooldown()
        BridgeTask.info = "smoke done"
        return BridgeTask.finish()
    end
    BridgeTask.info = "smoking"
    return true
end

function BridgeTask.kinds.smoke.leave(body)
    if body ~= nil then
        pcall(function()
            if tostring(body:getBumpType()) == BridgeTask.SMOKE_ANIM then body:setBumpType("") end
        end)
    end
    local smoke = BridgeTask.smoke
    if smoke ~= nil and smoke.item ~= nil and not smoke.consumed then
        local inContainer = false
        pcall(function() inContainer = smoke.item:getContainer() ~= nil end)
        if not inContainer and BridgeGunRules ~= nil and type(BridgeGunRules.addToBody) == "function" then
            pcall(BridgeGunRules.addToBody, body, smoke.item)
            if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then pcall(Bridge.itemsChanged) end
        end
    end
    BridgeTask.smoke = nil
end
