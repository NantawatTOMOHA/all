local T = BridgeTask
local K = T.K
local U = T.U
local holdFillItem = T.holdFillItem

local function feedStopSound(body)
    local T = BridgeTask
    local job = T.feedJob
    local id = job ~= nil and job.soundId or nil
    local emitter = job ~= nil and job.emitter or nil
    if job ~= nil then
        job.soundId = nil
        job.emitter = nil
    end
    if id == nil or emitter == nil or id == 0 then return end
    pcall(function() emitter:stopOrTriggerSound(id) end)
end

BridgeTask.feedSoundStop = feedStopSound

function BridgeTask.resetWalkDest()
    local T = BridgeTask
    T.spot = nil
    T.bestD = nil
    T.progressAt = Bridge.time
    T.since = Bridge.time
    T.pathFails = 0
    T.pathFailTick = nil
    T.still = 0
    T.checkX, T.checkY = nil, nil
end

local function feedResetDest()
    BridgeTask.resetWalkDest()
end

local function feedClearTarget(job)
    local T = BridgeTask
    if job == nil then return end
    feedStopSound(Bridge.body)
    pcall(function() BridgeGardening.clearAnim(Bridge.body) end)
    job.target = nil
    job.item = nil
    job.kind = nil
    job.phase = nil
    job.startAt = nil
    job.animAt = nil
    job.restarts = nil
    job.pending = nil
    job.pendingAt = nil
    job.retryTarget = nil
    job.pourType = nil
    T.phase = nil
    T.info = "feed target cleared"
end

BridgeTask.feedClearTarget = feedClearTarget

local function feedFinished(body)
    local T = BridgeTask
    local job = T.feedJob
    if (T.doneCount or 0) > 0 and (job == nil or job.doneSaid ~= true) then
        if job ~= nil then job.doneSaid = true end
        pcall(function()
            BridgeGardening.feedSay("EvFeedingDone", "FeedingDone")
        end)
    end
    return T.finish()
end

local function feedBegin(body, job)
    local T = BridgeTask
    local target = job.target
    local plant = BridgeGardening.plantAt(BridgeGardening.squareAt(target), false)
    local kind = BridgeGardening.feedKindFor(plant,
        BridgeGardening.findFeed(body, "compost") ~= nil,
        BridgeGardening.findFeed(body, "fertilizer") ~= nil)
    if kind == nil then
        feedClearTarget(job)
        return true
    end
    local item = BridgeGardening.findFeed(body, kind)
    if item == nil then
        feedClearTarget(job)
        return true
    end
    pcall(function() BridgeMove.stopPath(body) end)
    T.forceIdle(body)
    pcall(function() body:faceLocationF(target.x + 0.5, target.y + 0.5) end)
    local pour = nil
    pcall(function() pour = item:getPourType() end)
    job.item = item
    job.kind = kind
    job.pourType = pour or "Bucket"
    job.phase = "pour"
    job.startAt = Bridge.time
    job.animAt = Bridge.time
    job.restarts = 0
    T.phase = "pour"
    holdFillItem(body, item)
    pcall(function()
        body:setVariable("BumpAnimFinished", false)
        body:setVariable("PourType", job.pourType)
        body:setBumpType("pourFluid")
    end)
    local id = nil
    pcall(function()
        if BridgeSound ~= nil and type(BridgeSound.event) == "function" then
            id = BridgeSound.event(body, "DropSoilFromSandBag")
        end
    end)
    job.soundId = id
    local emitter = nil
    pcall(function() emitter = body:getEmitter() end)
    job.emitter = emitter
    local uses = 0
    pcall(function() uses = tonumber(item:getCurrentUses()) or 0 end)
    T.info = "feeding"
    U.log(string.format("feed start %d,%d kind=%s pour=%s uses=%.2f", target.x, target.y,
        tostring(kind), tostring(job.pourType), uses))
    return true
end

local function feedPourStep(body, job)
    local T = BridgeTask
    if job.target == nil then
        job.phase = nil
        return "skip"
    end
    local animAge = (Bridge.time - (job.animAt or job.startAt or Bridge.time)) * T.ffMult()
    if animAge >= (T.SCRUB_GUARD or 30) then
        local playing = false
        pcall(function()
            playing = body:getActionStateName() == "bumped" and tostring(body:getBumpType()) == "pourFluid"
        end)
        if not playing and (job.restarts or 0) < 6 then
            job.restarts = (job.restarts or 0) + 1
            pcall(function()
                BridgeGardening.clearAnim(body)
                body:setVariable("BumpAnimFinished", false)
                body:setVariable("PourType", job.pourType or "Bucket")
                body:setBumpType("pourFluid")
            end)
            job.animAt = Bridge.time
            T.info = "feed anim restarted"
            return "busy"
        end
    end
    local age = (Bridge.time - (job.startAt or Bridge.time)) * T.ffMult()
    if age < (BridgeGardening.FEED_TIME or 100) then return "busy" end

    feedStopSound(body)
    BridgeGardening.clearAnim(body)
    job.restarts = nil
    local compost = job.kind == "compost"
    if Bridge ~= nil and Bridge.mp == true then
        if BridgeGardening.requestFertilize(job.target, compost) then
            job.pending = { x = job.target.x, y = job.target.y, z = job.target.z, kind = job.kind }
            job.pendingAt = Bridge.time
            job.phase = "wait"
            T.phase = "wait"
            T.info = "feed waiting"
            return "busy"
        end
    end
    local ok, why = BridgeGardening.fertilizeAt(job.target, compost, false)
    if ok then
        BridgeTask.feedApply(body, job)
        return "done"
    end
    U.log("feed local failed: " .. tostring(why))
    if why == "nofeed" then
        feedClearTarget(job)
        return "skip"
    end
    if why == "gone" or why == "noplant" then
        pcall(function() Bridge.speak("CantFeedCrop") end)
        feedClearTarget(job)
        return "skip"
    end
    return T.cancel("feed error")
end

function BridgeTask.feedApply(body, job)
    local T = BridgeTask
    if T == nil or job == nil then return false end
    local item = job.item
    local kind = job.kind
    BridgeGardening.feedSpend(job)
    T.markDone()
    job.item = nil
    job.kind = nil
    job.target = nil
    job.phase = nil
    job.startAt = nil
    job.animAt = nil
    job.restarts = nil
    job.pourType = nil
    job.pending = nil
    job.pendingAt = nil
    T.phase = nil
    T.info = "fed"
    local left = 0
    if item ~= nil then pcall(function() left = tonumber(item:getCurrentUses()) or 0 end) end
    U.log(string.format("feed done kind=%s bag uses left %.2f", tostring(kind), left))
    return true
end

local function feedAfterApply(body, job)
    local T = BridgeTask
    if T == nil or job == nil then return false end
    if BridgeGardening.findFeed(body) == nil then
        if not job.outSaid then
            job.outSaid = true
            local said = false
            pcall(function()
                said = BridgeGardening.feedSay("EvFeedingOut", "FeedingOut") == true
            end)
            if not said then pcall(function() Bridge.speak("JobNoFeed") end) end
        end
        return T.finish()
    end
    if #T.queue == 0 then return feedFinished(body) end
    return true
end

function BridgeTask.feedCommit(body, job)
    local T = BridgeTask
    if T == nil or job == nil then return false end
    if not BridgeTask.feedApply(body, job) then return false end
    return feedAfterApply(body, job)
end

function BridgeTask.feedPlantStep(body, job, target)
    local T = BridgeTask
    if T == nil or job == nil or target == nil then return "skip" end
    if job.target ~= target then
        job.target = target
        job.phase = "walk"
        job.retryTarget = nil
        job.settled = nil
        job.settleAt = nil
    end

    local plant = BridgeGardening.plantAt(BridgeGardening.squareAt(target), false)
    if not BridgeGardening.needsFeed(plant) then
        feedClearTarget(job)
        return "skip"
    end

    if job.phase == "settle" then
        if (Bridge.time - (job.settleAt or Bridge.time)) * T.ffMult() < (job.settleFor or 0) then return "busy" end
        job.settled = true
    end

    if job.phase ~= "pour" then
        local walk, why = T.walkTo(body, target, BridgeGardening.FEED_RANGE, true)
        if walk == "unreachable" then
            if job.retryTarget ~= target then
                job.retryTarget = target
                BridgeTask.resetWalkDest()
                T.info = "feed retry"
                return "busy"
            end
            job.retryTarget = nil
            feedClearTarget(job)
            return "unreachable", why
        end
        if walk ~= "arrived" then return "busy" end
        job.retryTarget = nil
        pcall(function() BridgeMove.stopPath(body) end)
        T.forceIdle(body)
        pcall(function() body:faceLocationF(target.x + 0.5, target.y + 0.5) end)
        if (T.doneCount or 0) > 0 and job.settled ~= true then
            job.phase = "settle"
            job.settleAt = Bridge.time
            job.settleFor = BridgeGardening.FEED_SETTLE or 21
            T.info = "settling"
            return "busy"
        end
        job.settled = nil
        feedBegin(body, job)
        if job.phase ~= "pour" then
            feedClearTarget(job)
            return "skip"
        end
        return "busy"
    end
    return feedPourStep(body, job)
end

local function cureStopSound(body)
    local T = BridgeTask
    local job = T.cureJob
    local id = job ~= nil and job.soundId or nil
    local emitter = job ~= nil and job.emitter or nil
    if job ~= nil then
        job.soundId = nil
        job.emitter = nil
    end
    if id == nil or emitter == nil or id == 0 then return end
    pcall(function() emitter:stopOrTriggerSound(id) end)
end

BridgeTask.cureSoundStop = cureStopSound

function BridgeTask.curePlantStep(body, job, target)
    local T = BridgeTask
    if T == nil or job == nil or target == nil then return "skip" end
    if BridgeGardening == nil then return "skip" end
    if job.target ~= target then
        job.target = target
        job.phase = "walk"
        job.retryTarget = nil
        job.settled = nil
        job.settleAt = nil
    end

    local plant = BridgeGardening.plantAt(BridgeGardening.squareAt(target), false)
    if not BridgeGardening.needsCure(plant) then
        BridgeGardening.cureClearTarget(job)
        T.phase = nil
        return "skip"
    end
    if job.entry == nil then job.entry = BridgeGardening.diseaseOf(plant) end
    if job.entry == nil then
        BridgeGardening.cureClearTarget(job)
        T.phase = nil
        return "skip"
    end
    if job.item == nil or BridgeGardening.isCureItem(job.item, job.entry) ~= true then
        job.item = BridgeGardening.findCure(body, job.entry)
    end
    if job.item == nil then
        BridgeGardening.cureClearTarget(job)
        T.phase = nil
        return "skip"
    end

    if job.phase == "settle" then
        if (Bridge.time - (job.settleAt or Bridge.time)) * T.ffMult() < (job.settleFor or 0) then return "busy" end
        job.settled = true
    end

    if job.phase ~= "pour" then
        local walk, why = T.walkTo(body, target, BridgeGardening.TEND_RANGE, true)
        if walk == "unreachable" then
            if job.retryTarget ~= target then
                job.retryTarget = target
                BridgeTask.resetWalkDest()
                T.info = "cure retry"
                return "busy"
            end
            job.retryTarget = nil
            BridgeGardening.cureClearTarget(job)
            T.phase = nil
            return "unreachable", why
        end
        if walk ~= "arrived" then return "busy" end
        job.retryTarget = nil
        pcall(function() BridgeMove.stopPath(body) end)
        T.forceIdle(body)
        pcall(function() body:faceLocationF(target.x + 0.5, target.y + 0.5) end)
        if (T.doneCount or 0) > 0 and job.settled ~= true then
            job.phase = "settle"
            job.settleAt = Bridge.time
            job.settleFor = BridgeGardening.CURE_SETTLE or 21
            T.info = "settling"
            return "busy"
        end
        job.settled = nil
        local pour = nil
        pcall(function() pour = job.item:getPourType() end)
        job.pourType = pour or "Bottle"
        job.phase = "pour"
        job.startAt = Bridge.time
        job.animAt = Bridge.time
        job.restarts = 0
        T.phase = "pour"
        holdFillItem(body, job.item)
        pcall(function()
            body:setVariable("BumpAnimFinished", false)
            body:setVariable("PourType", job.pourType)
            body:setBumpType("pourFluid")
        end)
        local id = nil
        pcall(function()
            if BridgeSound ~= nil and type(BridgeSound.event) == "function" then
                id = BridgeSound.event(body, "WaterCrops")
            end
        end)
        job.soundId = id
        local emitter = nil
        pcall(function() emitter = body:getEmitter() end)
        job.emitter = emitter
        T.info = "curing"
        U.log(string.format("cure start %d,%d cure=%s", target.x, target.y, tostring(job.entry.cure)))
        return "busy"
    end

    local animAge = (Bridge.time - (job.animAt or job.startAt or Bridge.time)) * T.ffMult()
    if animAge >= (T.SCRUB_GUARD or 30) then
        local playing = false
        pcall(function()
            playing = body:getActionStateName() == "bumped" and tostring(body:getBumpType()) == "pourFluid"
        end)
        if not playing and (job.restarts or 0) < 6 then
            job.restarts = (job.restarts or 0) + 1
            pcall(function()
                BridgeGardening.clearAnim(body)
                body:setVariable("BumpAnimFinished", false)
                body:setVariable("PourType", job.pourType or "Bottle")
                body:setBumpType("pourFluid")
            end)
            job.animAt = Bridge.time
            T.info = "cure anim restarted"
            return "busy"
        end
    end
    local age = (Bridge.time - (job.startAt or Bridge.time)) * T.ffMult()
    if age < (BridgeGardening.CURE_TIME or 100) then return "busy" end

    cureStopSound(body)
    BridgeGardening.clearAnim(body)
    job.restarts = nil
    if Bridge ~= nil and Bridge.mp == true then
        if BridgeGardening.requestCure(target, job.entry, 1) then
            job.pending = { x = target.x, y = target.y, z = target.z, cure = job.entry.cure }
            job.pendingAt = Bridge.time
            job.phase = "wait"
            T.phase = "wait"
            T.info = "cure waiting"
            return "busy"
        end
    end
    local ok, why = BridgeGardening.cureAt(target, job.entry, 1, false)
    if ok then
        BridgeGardening.cureApply(body, job)
        T.tendHave = nil
        return "done"
    end
    U.log("cure local failed: " .. tostring(why))
    if why == "nocure" or why == "noplant" then
        BridgeGardening.cureClearTarget(job)
        T.phase = nil
        return "skip"
    end
    return T.cancel("cure error")
end

function BridgeTask.feedUpdate(body)
    local T = BridgeTask
    if T == nil or body == nil then return false end
    if T.FEED_PLANTS_ENABLED ~= 1 then return T.finish() end
    if BridgeGardening == nil then return T.finish() end
    local job = T.feedJob
    if job == nil then
        job = {}
        T.feedJob = job
    end
    if BridgeMove ~= nil then BridgeMove.forcedWalk = "Walk" end

    if job.pending ~= nil then
        if (Bridge.time - (job.pendingAt or Bridge.time)) > (BridgeGardening.PENDING_TIMEOUT or (20 * K.SECOND)) then
            job.pending = nil
            job.pendingAt = nil
            feedClearTarget(job)
            pcall(function() Bridge.speak("CantFeedCrop") end)
        end
        return true
    end

    if job.target == nil then
        if BridgeGardening.findFeed(body) == nil then
            if (T.doneCount or 0) > 0 then
                if job.outSaid ~= true then
                    job.outSaid = true
                    local said = false
                    pcall(function()
                        said = BridgeGardening.feedSay("EvFeedingOut", "FeedingOut") == true
                    end)
                    if not said then pcall(function() Bridge.speak("JobNoFeed") end) end
                end
            else
                pcall(function() Bridge.speak("JobNoFeed") end)
            end
            return T.finish()
        end
        local i = 1
        while i <= #T.queue do
            local t = T.queue[i]
            local p = BridgeGardening.plantAt(BridgeGardening.squareAt(t), false)
            if BridgeGardening.needsFeed(p) then i = i + 1
            else table.remove(T.queue, i) end
        end
        if #T.queue == 0 then return feedFinished(body) end
        local picked = BridgeGardening.nextTarget(body)
        if picked == nil then return feedFinished(body) end
        feedResetDest()
        job.target = picked
        job.phase = "walk"
        job.retryTarget = nil
        T.info = "feed target"
        if job.said ~= true then
            local said = false
            pcall(function()
                said = BridgeGardening.feedSay("EvFeedGo", "FeedGo") == true
            end)
            if said then job.said = true end
        end
    end

    local target = job.target
    if target == nil then return T.finish() end

    if job.phase ~= "walk" and job.said then
        if (Bridge.time - (job.workSayCheck or 0)) >= K.SECOND then
            job.workSayCheck = Bridge.time
            if (Bridge.time - (job.workSay or -99999)) >= (BridgeGardening.FEED_WORK_SAY_COOLDOWN or 0)
                    and ZombRand(100) < (BridgeGardening.FEED_WORK_SAY_CHANCE or 30) then
                local said = false
                pcall(function()
                    said = BridgeGardening.feedSay("EvFeedingWork", "FeedingWork") == true
                end)
                if said then job.workSay = Bridge.time end
            end
        end
    end

    local res, why = BridgeTask.feedPlantStep(body, job, target)
    if res == "done" then return feedAfterApply(body, job) end
    if res == "busy" then return true end
    if res == "unreachable" then
        T.current = nil
        T.phase = nil
        return T.dropTarget(why)
    end
    if res == "skip" then return true end
    return res
end

function BridgeTask.feedLeave(body)
    local T = BridgeTask
    feedStopSound(body)
    if BridgeGardening ~= nil then pcall(function() BridgeGardening.clearAnim(body) end) end
    T.feedJob = nil
    feedResetDest()
    if body ~= nil then
        pcall(function()
            body:setVariable("PourType", "")
            body:setVariable("PerformingAction", "")
        end)
    end
end
