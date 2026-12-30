-- Actor-owned Brush Teeth adapter regression tests (Lua 5.1).
local now = 10000
local worldAge = 24
getTimestampMs = function() return now end
ZombRand = function(maximum) return maximum == 361 and 120 or 0 end
instanceof = function(object, className)
    return className == "IsoZombie"
        or (className == "InventoryContainer" and type(object) == "table" and object.isInventoryContainer == true)
end
BridgeTask = {BRUSH_TEETH_ENABLED=1,BRUSH_TICKS_MIN=600,BRUSH_TICKS_MAX=960,BRUSH_SOUND_EVERY=180,BRUSH_SOUND="NA_BrushTeeth"}
Bridge = {time=1000}

local squareX = 10
local square = {getX=function() return squareX end,getY=function() return 10 end,getZ=function() return 0 end}
local inventory = {}
local attachedSlots = {}
local brush = {
    getID=function() return 7 end,
    getFullType=function() return "Base.Toothbrush" end,
    getAttachedToModel=function() return false end,
    getContainer=function() return inventory end,
}
local items = {brush}
inventory.getItems = function()
    return {size=function() return #items end,get=function(_,i) return items[i+1] end}
end
inventory.getOutermostContainer = function() return inventory end
local primary, secondary, bump = nil, nil, ""
local soundPlays, soundStops, nextSoundId = 0, 0, 100
local failSoundStopOnce = false
local emitter = {
    playSound=function(_,name)
        assert(name:match("^NA_BrushTeeth[1-4]$"),"Original BrushTeeth sound name must be used")
        soundPlays=soundPlays+1
        nextSoundId=nextSoundId+1
        return nextSoundId
    end,
    stopSound=function(_,id)
        assert(type(id)=="number" and id>0)
        if failSoundStopOnce then
            failSoundStopOnce=false
            error("simulated sound stop failure")
        end
        soundStops=soundStops+1
        return true
    end,
}
local body = {
    getInventory=function() return inventory end,
    getEmitter=function() return emitter end,
    isDead=function() return false end,
    getCurrentSquare=function() return square end,
    getVehicle=function() return nil end,
    isAsleep=function() return false end,
    getActionStateName=function() return "idle" end,
    getBumpType=function() return bump end,
    setBumpType=function(_,v) bump=v end,
    getPrimaryHandItem=function() return primary end,
    getSecondaryHandItem=function() return secondary end,
    getAttachedItem=function(_,location) return attachedSlots[location] end,
    setPrimaryHandItem=function(_,v) primary=v end,
    setSecondaryHandItem=function(_,v) secondary=v end,
    resetModelNextFrame=function() return true end,
    faceLocationF=function() return true end,
    getX=function() return 10.5 end,
    getY=function() return 10.5 end,
    getZ=function() return 0 end,
}
local record={body=body,persistentId="secondary-1",generation=3}
local candidate={object={},square={},targetKey="sink:12:10:0:4",objectIndex=4,
    x=12,y=10,z=0,waterUnits=80}
local stand={x=10.5,y=10.5,z=0}
local queued
local handler
local cooldownCalls, activityCalls = 0, 0
local failCooldownOnce, failActivityOnce = false, false
DualCompanion = {
    Registry={resolve=function(slot)
        assert(slot==2)
        return record,"loaded"
    end},
    TaskRuntime={
        _handlers={},
        register=function(kind,value)
            assert(kind=="brushTeeth" and handler==nil)
            handler=value
            DualCompanion.TaskRuntime._handlers[kind]=value
            return true
        end,
        enqueue=function(slot,pid,generation,kind,targetKey,payload,options)
            queued={slot=slot,pid=pid,generation=generation,kind=kind,
                targetKey=targetKey,payload=payload,options=options}
            return true,"job-1"
        end,
    },
    SimLife={
        Scheduler={readGameClock=function() return 0,0,worldAge end},
        cooldownLeft=function(slot,key,age)
            assert(slot==2 and key=="brush_teeth" and age==worldAge)
            return 0
        end,
        setCooldown=function(slot,key,untilAge)
            assert(slot==2 and key=="brush_teeth")
            cooldownCalls=cooldownCalls+1
            if failCooldownOnce then
                failCooldownOnce=false
                return false,"injected cooldown failure"
            end
            DualCompanion.SimLife.cooldownUntil=untilAge
            return true
        end,
        recordActivity=function(slot,activity,outcome,note,operationId)
            assert(slot==2 and activity=="brushing_teeth" and outcome=="completed")
            assert(type(operationId)=="string" and operationId==queued.payload.bindingToken,
                "profile activity commit must use the exact Brush task idempotency token")
            activityCalls=activityCalls+1
            if failActivityOnce then
                failActivityOnce=false
                return false,"injected activity failure"
            end
            DualCompanion.SimLife.activity=activity
            return true
        end,
    },
    SimLifeSafety={threatSafe=function() return true end},
    SinkDiscovery={
        bindCandidate=function(c,token)
            assert(c==candidate and type(token)=="string" and token~="")
            if DualCompanion.SinkDiscovery.boundKey~=nil then
                return false,"already bound"
            end
            DualCompanion.SinkDiscovery.boundKey=c.targetKey
            DualCompanion.SinkDiscovery.boundToken=token
            return true
        end,
        release=function(key,token)
            assert(key==candidate.targetKey)
            if DualCompanion.SinkDiscovery.boundToken~=token then return true end
            DualCompanion.SinkDiscovery.boundKey=nil
            DualCompanion.SinkDiscovery.boundToken=nil
            DualCompanion.SinkDiscovery.releaseCount=(DualCompanion.SinkDiscovery.releaseCount or 0)+1
            return true
        end,
        discover=function(_,opts)
            assert(opts.radius==5)
            return {candidates={candidate}}
        end,
        resolveAdjacent=function(_,c)
            assert(c==candidate)
            return stand
        end,
        resolveExact=function(_,_,_,_,_,key,token)
            assert(key==candidate.targetKey)
            assert(DualCompanion.SinkDiscovery.boundToken==token,
                "exact sink re-resolution must use the owning task binding token")
            assert(DualCompanion.SinkDiscovery.boundKey==key,
                "exact sink re-resolution must require the active object binding")
            return candidate
        end,
    },
    approachSecondary=function(slot,pid,generation,x,y,z,distance,ownerToken)
        assert(slot==2 and pid=="secondary-1" and generation==3)
        assert(x==10.5 and y==10.5 and z==0 and distance==0.25)
        assert(ownerToken==queued.payload.bindingToken,
            "secondary path acquisition must use the same per-task ownership token")
        return true,"arrived"
    end,
    stopSecondaryPath=function() return true end,
}
local RT = DualCompanion.TaskRuntime
BridgeGear = {
    canAttach=function(item) return item==brush or (type(item)=="table" and item.gearAttachable==true) end,
    slotsFor=function(actor,item)
        assert(actor==body,"gear slot discovery must receive the explicit Companion 2 body")
        assert(item==brush or (type(item)=="table" and item.gearAttachable==true))
        return {
            {location="Back",type="Back",index=1,providerId=nil},
            {location="Belt",type="Belt",index=2,providerId=nil},
        }
    end,
}
dofile("stay/DualCompanion/42/media/lua/client/ZZZ_DualCompanionZZBrushAdapter.lua")
local BA = DualCompanion.BrushAdapter
assert(BA.registered and handler~=nil,"Brush Teeth handler must register")
local ok, jobId = BA.enqueue(2)
assert(ok and jobId=="job-1" and queued.kind=="brushTeeth","Companion 2 task must enqueue")
assert(queued.targetKey==candidate.targetKey and queued.payload.objectIndex==4,
    "task lease and payload must use exact sink identity")
local duplicateQueued, duplicateReason=BA.enqueue(2)
assert(duplicateQueued==false and duplicateReason=="already bound"
        and DualCompanion.SinkDiscovery.boundKey==candidate.targetKey,
    "duplicate enqueue must not overwrite or release the first task's active sink binding")
assert(queued.payload.brushId==7 and queued.payload.brushFullType=="Base.Toothbrush",
    "payload must store primitive brush identity only")
assert(queued.options.timeoutMs==180000,"task must have a bounded path/animation timeout")
assert(BA.enqueue(1)==false,"Companion 1 must never be controlled by this adapter")

local context={identity={slot=2,persistentId="secondary-1",generation=3}}
local job={id="job-1",kind="brushTeeth",targetKey=queued.targetKey,payload=queued.payload,state={}}
local valid, validateReason = handler.validate(body,context,job)
assert(valid==true,validateReason)
squareX=11
local wrongStand, wrongStandReason=handler.start(body,context,job)
assert(wrongStand==false and wrongStandReason=="Companion 2 is not at the sink stand square",
    "BrushTeeth must reject a character whose current square differs from the reserved stand square")
assert(handler.cancel(body,context,job,"wrong-stand-square")==true,
    "wrong stand square rejection must release only its task binding")
assert(DualCompanion.SinkDiscovery.boundKey==nil
        and DualCompanion.SinkDiscovery.releaseCount==1,
    "wrong-stand rejection must release its own active sink binding exactly once")
squareX=10
assert(BA.enqueue(2)==true,"Brush task must be queueable again after wrong-stand rejection")
job={id="job-1b",kind="brushTeeth",targetKey=queued.targetKey,payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true,"requeued Brush task must validate after exact stand square is restored")
local started, startReason = handler.start(body,context,job)
assert(started=="running",startReason)
assert(bump=="BrushTeeth" and primary==brush and secondary==nil,
    "start must equip Companion 2 brush and own BrushTeeth animation")
assert(job.state.durationMs==BA.DURATION_MS and soundPlays==0,
    "task must use randomized Original tick timing without playing sound before the Original tick gate")
local state = job.state
for key,value in pairs(state) do
    assert(type(value)=="string" or type(value)=="number" or type(value)=="boolean",
        "handler state must contain only primitive values")
end
assert(handler.update(body,context,job)=="running","brush task must wait for its duration")
assert(soundPlays==1,"Original zero-based sound timer must play once after the first eligible tick")
Bridge.time = Bridge.time + 180
assert(handler.update(body,context,job)=="running",
    "BrushTeeth sound loop must continue while animation is active")
assert(soundPlays==2 and soundStops==1,
    "sound loop must stop the previous Companion 2 emitter handle before replay")
Bridge.time = Bridge.time + 720
assert(handler.update(body,context,job)=="completed","brush task must complete after its duration")
assert(bump=="" and primary==nil and secondary==nil,
    "completion must clear owned animation and restore both hands")
assert(DualCompanion.SimLife.cooldownUntil==worldAge+12,
    "completion must persist a 12-hour profile-local cooldown")
assert(DualCompanion.SimLife.activity=="brushing_teeth",
    "completion must record the hygiene activity exactly once")
assert(soundStops==3 and soundPlays==3,
    "Original sound timer must play then stop its final interval sound before completion")
assert(DualCompanion.SinkDiscovery.boundKey==nil
        and DualCompanion.SinkDiscovery.releaseCount==2,
    "successful completion must release its active Java sink binding after the earlier rejected task released its own binding")

-- Completion must remain retryable after animation cleanup, hand restoration,
-- cooldown commit failure, and a later activity commit failure.
now=now+1
worldAge=30
queued=nil
failCooldownOnce=true
failActivityOnce=true
local cooldownCallsBefore, activityCallsBefore=cooldownCalls,activityCalls
assert(BA.enqueue(2)==true)
job={id="job-profile-retry",kind="brushTeeth",targetKey=queued.targetKey,
    payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true)
assert(handler.start(body,context,job)=="running")
Bridge.time=Bridge.time+720
assert(handler.update(body,context,job)=="running",
    "injected cooldown failure must keep task in retryable completion phase")
assert(job.state.phase=="committing" and bump=="" and primary==nil and secondary==nil,
    "animation and hand cleanup must settle before profile commit retries")
assert(handler.update(body,context,job)=="running",
    "injected activity failure must retry without repeating the successful cooldown")
assert(job.state.cooldownCommitted==true and job.state.activityCommitted~=true,
    "cooldown and activity commits must track independent success")
assert(handler.update(body,context,job)=="completed",
    "profile activity retry must complete the Brush Teeth task")
assert(cooldownCalls==cooldownCallsBefore+2,
    "cooldown must retry once after failure and must not repeat after success")
assert(activityCalls==activityCallsBefore+2,
    "activity must retry once after failure and must not be double-recorded")
assert(DualCompanion.SimLife.cooldownUntil==worldAge+BA.COOLDOWN_HOURS,
    "successful retry must persist the original bounded cooldown expiry")
assert(DualCompanion.SinkDiscovery.boundKey==nil,
    "successful retried completion must release the exact sink binding")

-- Sound cleanup is part of the actor-owned transaction. A failed emitter stop
-- retains its handle and lease so TaskRuntime can retry without losing ownership.
now=now+1
assert(BA.enqueue(2)==true)
job={id="job-sound-cleanup",kind="brushTeeth",targetKey=queued.targetKey,
    payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true)
assert(handler.start(body,context,job)=="running")
assert(handler.update(body,context,job)=="running",
    "sound cleanup test must first create an actor-owned emitter handle")
local ownedSoundId=job.state.soundId
assert(type(ownedSoundId)=="number" and ownedSoundId>0)
failSoundStopOnce=true
assert(handler.cancel(body,context,job,"sound-stop-retry")==false,
    "failed emitter stop must keep Brush task cleanup pending")
assert(job.state.soundId==ownedSoundId and DualCompanion.SinkDiscovery.boundKey==candidate.targetKey,
    "failed sound cleanup must retain exact sound handle and sink binding")
assert(handler.cancel(body,context,job,"sound-stop-retry-again")==true,
    "sound cleanup must settle on retry")
assert(job.state.soundId==nil and DualCompanion.SinkDiscovery.boundKey==nil,
    "successful sound cleanup retry must clear handle and release sink binding")

-- Verify the full upstream randomized 600–960 tick-equivalent duration range.
local originalZombRand=ZombRand
ZombRand=function(maximum) return maximum==361 and 0 or 0 end
now=now+1
assert(BA.enqueue(2)==true)
job={id="job-min-duration",kind="brushTeeth",targetKey=queued.targetKey,
    payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true)
assert(handler.start(body,context,job)=="running")
assert(job.state.durationMs==10000,"minimum Original brush duration must be 600 ticks")
assert(handler.cancel(body,context,job,"minimum-duration-test")==true)
ZombRand=function(maximum) return maximum==361 and 360 or 0 end
now=now+1
assert(BA.enqueue(2)==true)
job={id="job-max-duration",kind="brushTeeth",targetKey=queued.targetKey,
    payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true)
assert(handler.start(body,context,job)=="running")
assert(job.state.durationTicks==960 and math.abs(job.state.durationMs-16000)<0.001,
    "maximum Original brush duration must be 960 ticks (16,000 nominal ms)")
assert(handler.cancel(body,context,job,"maximum-duration-test")==true)
ZombRand=originalZombRand

-- Original U.ffMult semantics are reproduced from getGameTime():getTrueMultiplier().
local originalGetGameTime=getGameTime
getGameTime=function()
    return {getTrueMultiplier=function() return 4 end}
end
now=now+1
assert(BA.enqueue(2)==true)
job={id="job-fast-forward",kind="brushTeeth",targetKey=queued.targetKey,
    payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true)
assert(handler.start(body,context,job)=="running")
assert(job.state.durationTicks==720,
    "fast-forward test must use the same randomized Original tick duration")
Bridge.time=Bridge.time+180
assert(handler.update(body,context,job)=="completed",
    "4x true multiplier must complete 720 brush ticks after 180 Bridge.time ticks")
assert(DualCompanion.SinkDiscovery.boundKey==nil,
    "fast-forward completion must release the exact sink object binding")
getGameTime=originalGetGameTime


-- A foreign animation replacing BrushTeeth is never cleared by cancellation.
now = now + 1
queued=nil
assert(BA.enqueue(2)==true)
job={id="job-2",kind="brushTeeth",targetKey=queued.targetKey,payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true)
assert(handler.start(body,context,job)=="running")
bump="ClimbFence"
assert(handler.cancel(body,context,job,"foreign-controller")==true)
assert(bump=="ClimbFence","foreign bump animation must remain untouched")

-- Path cleanup is retryable; no animation/hands are changed while stop is pending.
bump=""
DualCompanion.approachSecondary=function() return false,"moving" end
assert(BA.enqueue(2)==true)
job={id="job-3",kind="brushTeeth",targetKey=queued.targetKey,payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true)
assert(handler.start(body,context,job)=="running")
assert(job.state.pathOwned==true,"approach phase must mark the shared path as owned")
local stopCount=0
DualCompanion.stopSecondaryPath=function(slot,pid,generation,ownerToken)
    assert(slot==2 and pid=="secondary-1" and generation==3)
    assert(ownerToken==queued.payload.bindingToken,
        "path cleanup must use the same task ownership token as acquisition")
    stopCount=stopCount+1
    return stopCount>1, stopCount>1 and nil or "abort pending"
end
assert(handler.cancel(body,context,job,"test")==false,"failed path abort must retain cleanup")
assert(job.state.pathOwned==true,"failed path abort must remain retryable")
assert(handler.cancel(body,context,job,"test")==true,"path abort retry must settle cleanup")
assert(job.state.pathOwned==false,"successful path abort must clear path ownership")

-- A path-update failure may leave the engine abort deferred. Keep this task's
-- token ownership so cancellation retries that exact route cleanup.
DualCompanion.approachSecondary=function() return false,"path-update-retry: injected" end
assert(BA.enqueue(2)==true)
job={id="job-path-update-failure",kind="brushTeeth",targetKey=queued.targetKey,
    payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true)
assert(handler.start(body,context,job)=="running")
assert(job.state.pathOwned==true,
    "path-update failure must retain cleanup ownership of the previously requested route")
local stopsBeforeUpdateFailure=stopCount
assert(handler.cancel(body,context,job,"path-update-failure")==true)
assert(stopCount==stopsBeforeUpdateFailure+1,
    "cancel must retry cleanup for a route previously owned by this task")

-- A deferred abort from a route already owned by this task must retain its
-- ownership marker; a fresh task with no route must not claim it.
DualCompanion.approachSecondary=function() return false,"moving" end
assert(BA.enqueue(2)==true)
job={id="job-path-deferred-abort",kind="brushTeeth",targetKey=queued.targetKey,
    payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true)
assert(handler.start(body,context,job)=="running")
DualCompanion.approachSecondary=function() return false,"path-cleanup-pending" end
assert(handler.update(body,context,job)==false,
    "unsettled engine abort must fail closed")
assert(job.state.pathOwned==true,
    "cleanup-pending must preserve an already owned route for cancel retry")
assert(handler.cancel(body,context,job,"deferred-abort-retry")==true)


-- A failed route re-request may leave the prior task's abort pending. Preserve
-- the old ownership marker until token-scoped cancellation settles it.
DualCompanion.approachSecondary=function() return false,"moving" end
assert(BA.enqueue(2)==true)
job={id="job-path-rerequest",kind="brushTeeth",targetKey=queued.targetKey,
    payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true)
assert(handler.start(body,context,job)=="running")
DualCompanion.approachSecondary=function() return false,"path-request-retry" end
assert(handler.update(body,context,job)=="running")
assert(job.state.pathOwned==true,
    "path re-request retry must preserve ownership from the prior successful route")
local stopsBeforeRerequest=stopCount
assert(handler.cancel(body,context,job,"path-rerequest-cleanup")==true)
assert(stopCount==stopsBeforeRerequest+1,
    "cancel must retry cleanup after a failed route re-request")


-- A busy actor must not be mistaken for a route owned by this task. Cancelling
-- this rejected start must not stop an unrelated secondary path/action.
local stopsBeforeBusy=stopCount
DualCompanion.approachSecondary=function() return false,"actor-busy" end
assert(BA.enqueue(2)==true)
job={id="job-busy-path",kind="brushTeeth",targetKey=queued.targetKey,
    payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true)
local busyStart,busyReason=handler.start(body,context,job)
assert(busyStart==false and busyReason=="actor-busy",
    "busy actor must reject Brush Teeth instead of waiting with false path ownership")
assert(job.state.pathOwned==false,
    "failed busy approach must not claim the shared secondary path")
assert(handler.cancel(body,context,job,"busy-start-rejected")==true,
    "busy start rejection must clean only the sink binding")
assert(stopCount==stopsBeforeBusy,
    "cleanup must not stop a path that this Brush task never owned")

-- A controller retry with no active route may wait, but it must not claim a
-- path until a later call positively reports "moving".
DualCompanion.approachSecondary=function() return false,"path-request-retry" end
assert(BA.enqueue(2)==true)
job={id="job-path-retry",kind="brushTeeth",targetKey=queued.targetKey,
    payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true)
assert(handler.start(body,context,job)=="running")
assert(job.state.pathOwned==false,
    "path request retry without an active route must not claim path ownership")
assert(handler.cancel(body,context,job,"path-retry-cancel")==true)
assert(stopCount==stopsBeforeBusy,
    "cancelling a no-route retry must not stop a foreign path")


-- Threat interruption fails the task before further animation work.
DualCompanion.approachSecondary=function() return true,"arrived" end
DualCompanion.stopSecondaryPath=function() return true end
assert(BA.enqueue(2)==true)
job={id="job-4",kind="brushTeeth",targetKey=queued.targetKey,payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true)
assert(handler.start(body,context,job)=="running")
DualCompanion.SimLifeSafety.threatSafe=function() return false end
local interrupted = handler.update(body,context,job)
assert(interrupted==false,"nearby threat must interrupt stationary brushing")
assert(handler.cancel(body,context,job,"threat")==true,"threat interruption must roll back owned animation")
assert(bump=="" and primary==nil and secondary==nil,
    "threat rollback must restore owned animation and hands")

-- A partial hand mutation (primary set succeeds, secondary clear throws) must
-- restore the exact prior primary and preserve the untouched secondary item.
DualCompanion.SimLifeSafety.threatSafe=function() return true end
local oldPrimary={getID=function() return 20 end,getFullType=function() return "Base.Knife" end,
    getContainer=function() return inventory end}
local oldSecondary={getID=function() return 21 end,getFullType=function() return "Base.WaterBottle" end,
    getContainer=function() return inventory end}
items[#items+1]=oldPrimary
items[#items+1]=oldSecondary
primary,secondary,bump=oldPrimary,oldSecondary,""
local normalSetSecondary=body.setSecondaryHandItem
local failSecondaryOnce=true
body.setSecondaryHandItem=function(self,value)
    if value==nil and failSecondaryOnce then
        failSecondaryOnce=false
        error("simulated secondary-hand setter failure")
    end
    return normalSetSecondary(self,value)
end
assert(BA.enqueue(2)==true)
job={id="job-5",kind="brushTeeth",targetKey=queued.targetKey,payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true)
local partialStart=handler.start(body,context,job)
assert(partialStart==false,"injected secondary-hand setter failure must abort task start")
assert(handler.cancel(body,context,job,"partial-hand-start")==true,
    "partial hand mutation must roll back through retry-safe cancellation")
assert(primary==oldPrimary and secondary==oldSecondary and bump=="",
    "rollback must restore primary and preserve the untouched secondary item")
body.setSecondaryHandItem=normalSetSecondary
primary,secondary,bump=nil,nil,""

-- If secondary restore fails after primary has been restored, a later foreign
-- primary-hand change must prevent a retry from equipping the saved secondary.
local foreignPrimary={getID=function() return 22 end,getFullType=function() return "Base.Hammer" end,
    getContainer=function() return inventory end}
items[#items+1]=foreignPrimary
primary,secondary,bump=oldPrimary,oldSecondary,""
local failRestoreSecondaryOnce=true
body.setSecondaryHandItem=function(self,value)
    if value==oldSecondary and failRestoreSecondaryOnce then
        failRestoreSecondaryOnce=false
        error("simulated secondary restore failure")
    end
    return normalSetSecondary(self,value)
end
assert(BA.enqueue(2)==true)
job={id="job-6",kind="brushTeeth",targetKey=queued.targetKey,payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true)
assert(handler.start(body,context,job)=="running")
assert(handler.cancel(body,context,job,"restore-retry")==false,
    "first cleanup must retain pending secondary restore after injected failure")
assert(primary==oldPrimary and secondary==nil,
    "first cleanup must settle primary restore while leaving secondary pending")
primary=foreignPrimary
assert(handler.cancel(body,context,job,"foreign-primary-after-retry")==true,
    "retry must settle without overwriting a later foreign primary hand")
assert(primary==foreignPrimary and secondary==nil and bump=="",
    "delayed secondary restore must not overwrite hands after foreign primary ownership")
body.setSecondaryHandItem=normalSetSecondary
primary,secondary,bump=nil,nil,""

BridgeTask.BRUSH_TEETH_ENABLED=0
local disabled, disabledReason=BA.hasBrush(2)
assert(disabled==false and disabledReason:find("disabled"),
    "Original Brush Teeth disabled setting must be respected")
BridgeTask.BRUSH_TEETH_ENABLED=1

local normalEnqueue=RT.enqueue
local releaseBefore=DualCompanion.SinkDiscovery.releaseCount
RT.enqueue=function() return true,nil end
local noId, noIdReason=BA.enqueue(2)
assert(noId==false and noIdReason:find("stable task ID"),
    "adapter must reject a TaskRuntime success without a stable job ID")
local noIdBindingToken=DualCompanion.SinkDiscovery.boundToken
assert(DualCompanion.SinkDiscovery.boundKey==candidate.targetKey
        and type(noIdBindingToken)=="string" and noIdBindingToken~=""
        and DualCompanion.SinkDiscovery.releaseCount==releaseBefore,
    "accepted job without an ID must retain its sink binding until bounded expiry")
assert(DualCompanion.SinkDiscovery.release(candidate.targetKey,noIdBindingToken)==true,
    "test cleanup must release the retained no-ID binding with its exact token")

-- A runtime can commit an enqueue and then throw from a post-commit hook. The
-- caller cannot distinguish that from a pre-commit failure, so it must not
-- release the sink object binding and create a second-owner race.
local ambiguousReleaseCount=DualCompanion.SinkDiscovery.releaseCount
RT.enqueue=function()
    queued={payload={bindingToken="post-commit-ambiguous"}}
    error("injected exception after simulated queue commit")
end
local ambiguous, ambiguousReason=BA.enqueue(2)
assert(ambiguous==false and ambiguousReason:find("outcome is ambiguous"),
    "post-commit enqueue exception must be reported as an ambiguous result")
local ambiguousBindingToken=DualCompanion.SinkDiscovery.boundToken
assert(DualCompanion.SinkDiscovery.boundKey==candidate.targetKey
        and type(ambiguousBindingToken)=="string" and ambiguousBindingToken~=""
        and DualCompanion.SinkDiscovery.releaseCount==ambiguousReleaseCount,
    "ambiguous enqueue exception must retain the sink binding until expiry")
assert(DualCompanion.SinkDiscovery.release(candidate.targetKey,
    ambiguousBindingToken)==true,
    "test cleanup must release ambiguous binding using the exact retained token")
RT.enqueue=normalEnqueue

local normalReleaseCount=DualCompanion.SinkDiscovery.releaseCount
RT.enqueue=function() return false,"queue full" end
local queueFull, queueFullReason=BA.enqueue(2)
assert(queueFull==false and queueFullReason=="queue full",
    "TaskRuntime queue rejection must fail Brush enqueue")
assert(DualCompanion.SinkDiscovery.boundKey==nil
        and DualCompanion.SinkDiscovery.releaseCount==normalReleaseCount+1,
    "explicit queue rejection must release only the newly created sink binding")
RT.enqueue=normalEnqueue

-- A throwing sink-release callback must not escape the adapter boundary or
-- erase ownership evidence. The binding remains until exact-token cleanup or
-- its bounded expiry.
local normalRelease=DualCompanion.SinkDiscovery.release
RT.enqueue=function() return false,"queue full" end
DualCompanion.SinkDiscovery.release=function() error("injected sink release failure") end
local releaseThrowOK, releaseThrowAccepted, releaseThrowReason=pcall(BA.enqueue,2)
assert(releaseThrowOK==true and releaseThrowAccepted==false
        and releaseThrowReason:find("cleanup is pending"),
    "throwing sink release must be contained at the Brush enqueue boundary")
local retainedReleaseToken=DualCompanion.SinkDiscovery.boundToken
assert(DualCompanion.SinkDiscovery.boundKey==candidate.targetKey
        and type(retainedReleaseToken)=="string" and retainedReleaseToken~="",
    "failed sink release must retain exact binding until expiry")
DualCompanion.SinkDiscovery.release=normalRelease
assert(normalRelease(candidate.targetKey,retainedReleaseToken)==true,
    "test cleanup must release retained binding with exact token")
RT.enqueue=normalEnqueue

local malformedCancelOK, malformedCancelResult = pcall(handler.cancel, body, context,
    {state=nil}, "malformed-payload")
assert(malformedCancelOK==true and malformedCancelResult==false,
    "cancel with a missing payload must fail closed without throwing")

assert(BA.enqueue(2)==true)
job={id="job-validate-fail",kind="brushTeeth",targetKey=queued.targetKey,
    payload=queued.payload,state={}}
DualCompanion.SimLifeSafety.threatSafe=function() return false end
local rejected, rejectedReason=handler.validate(body,context,job)
assert(rejected==false and type(rejectedReason)=="string",
    "unsafe threat state must reject Brush task during validation")
assert(DualCompanion.SinkDiscovery.boundKey==nil,
    "validation rejection must release its own sink object binding")
DualCompanion.SimLifeSafety.threatSafe=function() return true end

-- B42.23 nested inventory regression: the bounded walk must find a toothbrush
-- in an InventoryContainer, verify the nested container's outermost owner,
-- and resolve the same item identity again during task validation.
local nestedInventory = {}
local nestedBrush = {
    getID=function() return 88 end,
    getFullType=function() return "Base.Toothbrush" end,
    getContainer=function() return nestedInventory end,
}
local nestedItems = {nestedBrush}
nestedInventory.getItems = function()
    return {size=function() return #nestedItems end,get=function(_,i) return nestedItems[i+1] end}
end
nestedInventory.getOutermostContainer = function() return inventory end
local bag = {
    isInventoryContainer=true,
    getID=function() return 89 end,
    getFullType=function() return "Base.Bag" end,
    getContainer=function() return inventory end,
    getInventory=function() return nestedInventory end,
}
items = {bag}
local nestedFound, nestedFindError = BA.findBrush(body)
assert(nestedFound ~= nil and nestedFound.itemId == 88
        and nestedFound.itemFullType == "Base.Toothbrush",
    "bounded recursive inventory scan must find a supported toothbrush inside a bag: " .. tostring(nestedFindError))
assert(BA.enqueue(2)==true,
    "Companion 2 must be able to enqueue Brush Teeth with a nested-inventory toothbrush")
job={id="job-nested-inventory",kind="brushTeeth",targetKey=queued.targetKey,
    payload=queued.payload,state={}}
assert(handler.validate(body,context,job)==true,
    "Brush Teeth validation must re-resolve the exact toothbrush inside its nested owner container")
assert(handler.start(body,context,job)=="running",
    "Brush Teeth must be able to equip the exact nested-inventory toothbrush for Companion 2")
assert(primary==nestedBrush and secondary==nil and bump=="BrushTeeth",
    "nested toothbrush start must mutate only Companion 2 hand and animation state")
assert(handler.cancel(body,context,job,"nested-inventory-test")==true,
    "nested-inventory active task must restore hands and release its own sink binding")
assert(primary==nil and secondary==nil and bump=="",
    "nested-inventory cancellation must roll back only the adapter-owned hand and animation state")
assert(DualCompanion.SinkDiscovery.boundKey==nil,
    "nested-inventory task cleanup must not strand the sink object binding")

-- A nested container whose outermost owner is another actor/container is not
-- part of Companion 2 inventory and must fail closed.
local foreignRoot = {}
nestedInventory.getOutermostContainer = function() return foreignRoot end
local foreignNested, foreignNestedError = BA.findBrush(body)
assert(foreignNested==nil and type(foreignNestedError)=="string",
    "foreign nested inventory ownership must be rejected")
nestedInventory.getOutermostContainer = function() return inventory end

local normalBagGetInventory = bag.getInventory
bag.getInventory = function() error("simulated nested inventory getter failure") end
local unreadableNested, unreadableNestedError = BA.findBrush(body)
assert(unreadableNested==nil and tostring(unreadableNestedError):find("nested InventoryContainer inventory"),
    "throwing nested inventory getter must fail closed")
bag.getInventory = normalBagGetInventory

-- A malformed cyclic inventory graph must never recurse indefinitely or
-- revisit the root container as a nested child.
local cyclicBag = {
    isInventoryContainer=true,
    getID=function() return 90 end,
    getFullType=function() return "Base.CyclicBag" end,
    getContainer=function() return nestedInventory end,
    getInventory=function() return inventory end,
}
nestedItems = {nestedBrush,cyclicBag}
local cyclicFound, cyclicError = BA.findBrush(body)
assert(cyclicFound==nil and tostring(cyclicError):find("cycle detected"),
    "cyclic nested inventory graph must be rejected")

-- Distinct Java wrappers reporting one world item ID are ambiguous and
-- must not be counted as separate items or returned as a valid inventory tree.
local duplicateBrush = {
    getID=function() return 88 end,
    getFullType=function() return "Base.Toothbrush" end,
    getContainer=function() return nestedInventory end,
}
nestedItems = {nestedBrush,duplicateBrush}
local duplicateFound, duplicateError = BA.findBrush(body)
assert(duplicateFound==nil and tostring(duplicateError):find("duplicate item identity"),
    "duplicate item IDs across distinct wrappers must invalidate the inventory snapshot")

-- The total cap includes root and nested items; a large nested bag cannot
-- bypass the 512-item budget merely because each individual list is small.
nestedInventory.getOutermostContainer = function() return inventory end
nestedItems = {}
for i=1,512 do
    local itemId = 1000 + i
    nestedItems[i] = {
        getID=function() return itemId end,
        getFullType=function() return "Base.TestItem" end,
        getContainer=function() return nestedInventory end,
    }
end
local overflowBrush, overflowError = BA.findBrush(body)
assert(overflowBrush==nil and tostring(overflowError):find("total item cap"),
    "nested traversal must enforce one total item budget across all containers")

-- Read-only inventory snapshot must reuse the bounded tree walk, bind to
-- the exact actor generation, and return primitives only (never Java wrappers).
items = {brush}
record.generation = 3
local snapshotContext = {identity={slot=2,persistentId="secondary-1",generation=3}}
DualCompanion.Registry.getContext = function(slot,pid,generation)
    assert(slot==2 and pid=="secondary-1" and generation==3)
    return snapshotContext,3,"secondary-1"
end
local snapshot, snapshotError = BA.snapshotInventory(2)
assert(snapshot ~= nil and snapshot.slot==2 and snapshot.persistentId=="secondary-1"
        and snapshot.generation==3 and snapshot.itemCount==1
        and snapshot.items[1].itemId==7
        and snapshot.items[1].itemFullType=="Base.Toothbrush",
    "read-only inventory snapshot must return exact actor identity and primitive item records: "
        .. tostring(snapshotError))
assert(snapshot.items[1] ~= brush and type(snapshot.items[1])=="table",
    "inventory snapshot must not expose live Java item wrappers")
local originalGetItems = inventory.getItems
inventory.getItems = function(...)
    local result = originalGetItems(...)
    record.generation = 4
    return result
end
local staleSnapshot, staleSnapshotError = BA.snapshotInventory(2)
assert(staleSnapshot==nil and tostring(staleSnapshotError):find("identity changed during inventory inspection"),
    "inventory snapshot must be discarded when actor generation changes during traversal")
inventory.getItems = originalGetItems
record.generation = 3

-- Actor generation may remain stable while its root ItemContainer is replaced.
-- A snapshot spanning that replacement must be discarded.
local originalBodyGetInventory = body.getInventory
local replacementInventory = {
    getItems=function()
        return {size=function() return 0 end,get=function() return nil end}
    end,
}
local inventoryReads = 0
body.getInventory = function()
    inventoryReads = inventoryReads + 1
    if inventoryReads >= 3 then return replacementInventory end
    return inventory
end
local replacedRoot, replacedRootError = BA.snapshotInventory(2)
assert(replacedRoot==nil and tostring(replacedRootError):find("root inventory changed during inventory inspection"),
    "snapshot must reject a root ItemContainer replacement even when actor generation is unchanged")
body.getInventory = originalBodyGetInventory

-- A root replacement between the initial capture and traversal must also fail
-- closed; the walk must never silently switch to a different container tree.
inventoryReads = 0
body.getInventory = function()
    inventoryReads = inventoryReads + 1
    if inventoryReads >= 2 then return replacementInventory end
    return inventory
end
local preWalkRootChange, preWalkRootError = BA.snapshotInventory(2)
assert(preWalkRootChange==nil and tostring(preWalkRootError):find("root inventory changed before traversal"),
    "snapshot must reject a root replacement between initial capture and traversal")
body.getInventory = originalBodyGetInventory

-- Replacing the identity fields inside the same context table is also a race;
-- checking only context object identity and the Registry tuple is insufficient.
local originalIdentityGeneration = snapshotContext.identity.generation
inventory.getItems = function()
    local result = originalGetItems()
    snapshotContext.identity.generation = 4
    return result
end
local changedContext, changedContextError = BA.snapshotInventory(2)
assert(changedContext==nil and tostring(changedContextError):find("context identity changed during inventory inspection"),
    "snapshot must reject in-place actor-context identity mutation")
inventory.getItems = originalGetItems
snapshotContext.identity.generation = originalIdentityGeneration

-- Exact item-instance reservation uses the existing WorldCoordinator and
-- transiently binds wrappers; it must never move or expose the Java item.
local leases = {}
local nextLeaseToken = 40
local swapRootDuringAcquire = false
local occupyGearDuringAcquire = false
local failGearReleaseOnce = false
DualCompanion.WorldCoordinator = {
    acquire=function(key,owner,task,duration)
        assert(type(key)=="string" and (key:find("inventory%-item:") or key:find("inventory%-container:") or key:find("gear%-slot:")))
        assert(owner=="secondary-1" and type(task)=="string" and duration>=1000 and duration<=30000)
        if leases[key] and leases[key].expires<=now then leases[key]=nil end
        if leases[key] then return false,"target already reserved" end
        nextLeaseToken=nextLeaseToken+1
        leases[key]={owner=owner,task=task,token=nextLeaseToken,expires=now+duration}
        if swapRootDuringAcquire then
            body.getInventory=function() return replacementInventory end
        end
        if occupyGearDuringAcquire and key=="gear-slot:secondary-1:Belt" then
            attachedSlots.Belt={}
        end
        return true,"acquired",nextLeaseToken
    end,
    prune=function()
        local removed=0
        for key,lease in pairs(leases) do
            if lease.expires<=now then leases[key]=nil; removed=removed+1 end
        end
        return removed
    end,
    isReserved=function(key)
        local lease=leases[key]
        if lease and lease.expires<=now then leases[key]=nil; lease=nil end
        if not lease then return false end
        return true,lease.owner,lease.task,lease.expires,lease.token
    end,
    release=function(key,owner,task,token)
        if failGearReleaseOnce and key:find("gear%-slot:") then
            failGearReleaseOnce=false
            return false,"injected gear release failure"
        end
        local lease=leases[key]
        if not lease or lease.owner~=owner or lease.task~=task or lease.token~=token then
            return false,"lease ownership mismatch"
        end
        leases[key]=nil
        return true
    end,
}
local itemBeforeReservation=items[1]
-- A one-shot coordinator release failure during a failed post-acquire
-- validation must be retried; the acquired lease must not be orphaned.
local originalCoordinatorRelease=DualCompanion.WorldCoordinator.release
local failItemReleaseOnce=true
DualCompanion.WorldCoordinator.release=function(key,owner,task,token)
    if failItemReleaseOnce and key:find("inventory%-item:") then
        failItemReleaseOnce=false
        error("injected item lease release failure")
    end
    return originalCoordinatorRelease(key,owner,task,token)
end
swapRootDuringAcquire=true
local rootRace,rootRaceReason=BA.reserveItem(2,7,"Base.Toothbrush","test:reserve:root-race")
assert(rootRace==false and tostring(rootRaceReason):find("root inventory"),
    "a root-container replacement during lease acquisition must reject the reservation")
assert(next(leases)==nil,
    "a reservation rejected after root replacement must retry a transient release failure and release its exact lease")
DualCompanion.WorldCoordinator.release=originalCoordinatorRelease
body.getInventory=originalBodyGetInventory
swapRootDuringAcquire=false
local reserveOK,reservation=BA.reserveItem(2,7,"Base.Toothbrush","test:reserve:1")
assert(reserveOK==true and type(reservation)=="table"
        and reservation.itemId==7 and reservation.itemFullType=="Base.Toothbrush"
        and reservation.persistentId=="secondary-1" and reservation.generation==3
        and type(reservation.handle)=="string",
    "exact Companion 2 item reservation must return a primitive identity handle")
do
local originalAttachedToModel=brush.getAttachedToModel
brush.getAttachedToModel=function() return "Back" end
local alreadyAttached,alreadyAttachedReason=BA.reserveGearSlot(2,reservation.handle,
    "Back","Back",nil,"test:reserve:1")
assert(alreadyAttached==false and tostring(alreadyAttachedReason):find("already attached"),
    "gear reservation must reject an item already attached to a model location")
brush.getAttachedToModel=originalAttachedToModel
local gearReserveOK,gearReservation=BA.reserveGearSlot(2,reservation.handle,
    "Back","Back",nil,"test:reserve:1")
assert(gearReserveOK==true and type(gearReservation)=="table"
        and gearReservation.handle==reservation.handle
        and gearReservation.gearSlotLocation=="Back"
        and gearReservation.gearSlotType=="Back",
    "gear slot reservation must augment the exact Companion 2 item handle")
local gearDuplicate,gearDuplicateReason=BA.reserveGearSlot(2,reservation.handle,
    "Back","Back",nil,"test:reserve:1")
assert(gearDuplicate==false and tostring(gearDuplicateReason):find("already owns"),
    "one item binding must not create duplicate gear slot leases")
assert(items[1]==itemBeforeReservation,
    "reservation must not remove, replace, or mutate the source inventory item")
local itemValid,itemValidation=BA.validateInventoryReservation(2,reservation.handle)
assert(itemValid==true and type(itemValidation)=="table"
        and itemValidation.kind=="item" and itemValidation.itemId==7
        and itemValidation.fullType=="Base.Toothbrush"
        and itemValidation.gearSlotLocation=="Back" and itemValidation.gearLeaseToken==gearReservation.leaseToken,
    "item reservation validation must also verify the exact actor-scoped gear slot lease")
local itemLease=leases["inventory-item:secondary-1:7"]
local exactLeaseToken=itemLease.token
itemLease.token=exactLeaseToken+1
local wrongTokenValid,wrongTokenReason=BA.validateInventoryReservation(2,reservation.handle)
assert(wrongTokenValid==false and tostring(wrongTokenReason):find("token mismatch"),
    "reservation validation must reject a mismatched live lease token")
itemLease.token=exactLeaseToken
local gearLease=leases["gear-slot:secondary-1:Back"]
local exactGearToken=gearLease.token
gearLease.token=exactGearToken+1
local wrongGearTokenValid,wrongGearTokenReason=BA.validateInventoryReservation(2,reservation.handle)
assert(wrongGearTokenValid==false and tostring(wrongGearTokenReason):find("gear slot lease token mismatch"),
    "reservation validation must reject a mismatched gear-slot lease token")
gearLease.token=exactGearToken
local foreignAttachedItem={}
attachedSlots.Back=foreignAttachedItem
local occupiedGearValid,occupiedGearReason=BA.validateInventoryReservation(2,reservation.handle)
assert(occupiedGearValid==false and tostring(occupiedGearReason):find("occupied"),
    "reservation validation must reject a gear slot occupied after acquisition")
attachedSlots.Back=nil
local originalBrushContainer=brush.getContainer
brush.getContainer=function() return nestedInventory end
local movedItemValid,movedItemReason=BA.validateInventoryReservation(2,reservation.handle)
assert(movedItemValid==false and tostring(movedItemReason):find("inventory"),
    "reservation validation must reject an item moved away from its exact reserved source container")
brush.getContainer=originalBrushContainer
assert(BA.validateInventoryReservation(2,reservation.handle)==true,
    "restoring the exact source container must restore validation while the lease remains live")
local otherGearItem={gearAttachable=true,getID=function() return 8 end,
    getFullType=function() return "Base.Hat" end,getAttachedToModel=function() return nil end,
    getContainer=function() return inventory end}
items[2]=otherGearItem
local otherItemOK,otherItemReservation=BA.reserveItem(2,8,"Base.Hat","test:reserve:other")
assert(otherItemOK==true,"a second item may be reserved independently before gear-slot arbitration")
occupyGearDuringAcquire=true
failGearReleaseOnce=true
local rejectedGear,rejectedGearReason=BA.reserveGearSlot(2,otherItemReservation.handle,
    "Belt","Belt",nil,"test:reserve:other")
assert(rejectedGear==false and tostring(rejectedGearReason):find("cleanup pending"),
    "a failed gear postcondition must report cleanup pending when exact lease release fails")
assert(leases["gear-slot:secondary-1:Belt"]~=nil,
    "a failed cleanup must retain the gear lease and its transient token binding")
occupyGearDuringAcquire=false
attachedSlots.Belt=nil
assert(BA.releaseInventoryReservation(2,otherItemReservation.handle)==true,
    "retry must release the retained gear lease and the competing item lease")
assert(leases["gear-slot:secondary-1:Belt"]==nil,
    "retry cleanup must not leave an orphaned gear-slot lease")
local otherItemAgainOK,otherItemReservationAgain=BA.reserveItem(2,8,"Base.Hat","test:reserve:other-again")
assert(otherItemAgainOK==true,"the competing item can be reserved again after cleanup")
local otherGearOK,otherGearReason=BA.reserveGearSlot(2,otherItemReservationAgain.handle,
    "Back","Back",nil,"test:reserve:other-again")
assert(otherGearOK==false and tostring(otherGearReason):find("target already reserved"),
    "two different item tasks must not reserve the same actor gear attachment location")
local shortGearOK,shortGear=BA.reserveGearSlot(2,otherItemReservationAgain.handle,
    "Belt","Belt",nil,"test:reserve:other-again",1000)
assert(shortGearOK==true and type(shortGear)=="table",
    "a live item lease may acquire a shorter gear-slot lease")
local oldShortGearToken=shortGear.leaseToken
now=now+1001
local expiredGearValid,expiredGearReason=BA.validateInventoryReservation(2,otherItemReservationAgain.handle)
assert(expiredGearValid==false and tostring(expiredGearReason):find("gear slot lease is absent"),
    "validation must reject an expired gear-slot lease while the item lease remains active")
local renewedGearOK,renewedGear=BA.reserveGearSlot(2,otherItemReservationAgain.handle,
    "Belt","Belt",nil,"test:reserve:other-again")
assert(renewedGearOK==true and renewedGear.leaseToken~=oldShortGearToken,
    "expired gear metadata must be pruned so the same item task can reserve a fresh gear lease")
now=now-1001
assert(BA.releaseInventoryReservation(2,otherItemReservationAgain.handle)==true,
    "the renewed gear-slot lease and item lease must release together")
items[2]=nil
end
local competingReserve,competingReason=BA.reserveItem(2,7,"Base.Toothbrush","test:reserve:2")
assert(competingReserve==false and tostring(competingReason):find("target already reserved"),
    "the same exact item instance must not be reserved by a competing task")
local duplicateTaskReserve,duplicateTaskReason=BA.reserveItem(2,7,"Base.Toothbrush","test:reserve:1")
assert(duplicateTaskReserve==false and tostring(duplicateTaskReason):find("already has"),
    "the same task must not create two transient handles for one renewed item lease")
snapshotContext.identity.generation=4
local staleValidation,staleValidationReason=BA.validateInventoryReservation(2,reservation.handle)
assert(staleValidation==false and tostring(staleValidationReason):find("identity"),
    "reservation validation must reject a stale actor generation before exposing a binding")
local staleRelease,staleReleaseReason=BA.releaseItemReservation(2,reservation.handle)
assert(staleRelease==false and tostring(staleReleaseReason):find("identity"),
    "a stale actor generation must not release an item reservation")
snapshotContext.identity.generation=3
local releaseOK=BA.releaseInventoryReservation(2,reservation.handle)
assert(releaseOK==true and next(leases)==nil,
    "the exact owner/task/gear-token/item-token must release both item and gear leases")
local duplicateRelease,duplicateReleaseReason=BA.releaseItemReservation(2,reservation.handle)
assert(duplicateRelease==false and tostring(duplicateReleaseReason):find("unavailable"),
    "an already released transient binding must not release a later lease")
local expiringOK,expiringReservation=BA.reserveItem(2,7,"Base.Toothbrush","test:reserve:expiring",1000)
assert(expiringOK==true and type(expiringReservation)=="table",
    "bounded item reservation should accept the minimum supported lease duration")
now=now+1001
local expiredValidation,expiredValidationReason=BA.validateInventoryReservation(2,expiringReservation.handle)
assert(expiredValidation==false and (tostring(expiredValidationReason):find("absent") or tostring(expiredValidationReason):find("expired")),
    "reservation validation must reject a lease after its monotonic deadline")
local afterExpiry,afterExpiryReservation=BA.reserveItem(2,7,"Base.Toothbrush","test:reserve:after-expiry",30000)
assert(afterExpiry==true and type(afterExpiryReservation)=="table",
    "expired item leases and their transient wrappers must be pruned before capacity checks")
local expiredRelease,expiredReleaseReason=BA.releaseItemReservation(2,expiringReservation.handle)
assert(expiredRelease==false and tostring(expiredReleaseReason):find("unavailable"),
    "expired transient wrapper binding must not release a later reservation")
assert(BA.releaseItemReservation(2,afterExpiryReservation.handle)==true,
    "replacement reservation after expiry must release normally")
now=now-1001

-- Destination container reservations use stable actor/container identities and
-- the same coordinator; root and nested bags are independent resources.
items={bag}
nestedItems={nestedBrush}
local rootDestOK,rootDest=BA.reserveContainer(2,nil,"test:container-root")
assert(rootDestOK==true and type(rootDest)=="table" and rootDest.containerItemId==nil,
    "Companion 2 root inventory must support a primitive destination reservation")
local rootValid,rootValidation=BA.validateInventoryReservation(2,rootDest.handle)
assert(rootValid==true and type(rootValidation)=="table"
        and rootValidation.kind=="container" and rootValidation.containerItemId==nil,
    "root destination validation must confirm the exact root wrapper and lease: "
        .. tostring(rootValid) .. "/" .. tostring(rootValidation)
        .. "/kind=" .. tostring(type(rootValidation)=="table" and rootValidation.kind)
        .. "/containerItemId=" .. tostring(type(rootValidation)=="table" and rootValidation.containerItemId))
local duplicateRootDest,duplicateRootReason=BA.reserveContainer(2,nil,"test:container-root")
assert(duplicateRootDest==false and tostring(duplicateRootReason):find("already has"),
    "one task must not create duplicate wrapper bindings for the same destination lease")
local competingRootDest,competingRootReason=BA.reserveContainer(2,nil,"test:container-other")
assert(competingRootDest==false and tostring(competingRootReason):find("target already reserved"),
    "a different task must not reserve the already leased root destination")
assert(BA.releaseItemReservation(2,rootDest.handle)==true,
    "root destination reservation must release using its exact lease identity")
-- If both bounded release attempts fail while the exact acquired lease
-- remains authoritative, preserve a cleanup-only binding until its TTL expires.
local originalContainerRelease=DualCompanion.WorldCoordinator.release
DualCompanion.WorldCoordinator.release=function(key,owner,task,token)
    if key:find("inventory%-item:") then
        error("injected persistent destination lease release failure")
    end
    return originalContainerRelease(key,owner,task,token)
end
swapRootDuringAcquire=true
local rootRaceDest,rootRaceDestReason=BA.reserveContainer(2,89,"test:container-root-race",1000)
assert(rootRaceDest==false and tostring(rootRaceDestReason):find("root inventory"),
    "nested destination reservation must reject a root replacement during lease acquisition")
local retainedCount=0
for key,lease in pairs(leases) do
    if key:find("inventory%-item:") and lease.owner=="secondary-1"
            and lease.task=="test:container-root-race" then retainedCount=retainedCount+1 end
end
assert(retainedCount==1,
    "persistent release failure must retain the exact acquired lease for cleanup rather than orphan ownership")
DualCompanion.WorldCoordinator.release=originalContainerRelease
body.getInventory=originalBodyGetInventory
swapRootDuringAcquire=false
now=now+1001
local nestedDestOK,nestedDest=BA.reserveContainer(2,89,"test:container-nested")
assert(nestedDestOK==true and type(nestedDest)=="table" and nestedDest.containerItemId==89,
    "a verified nested InventoryContainer must support destination reservation")
local nestedValid,nestedValidation=BA.validateInventoryReservation(2,nestedDest.handle)
assert(nestedValid==true and nestedValidation.kind=="container"
        and nestedValidation.containerItemId==89 and nestedValidation.fullType=="Base.Bag",
    "nested destination validation must re-resolve the exact owning bag and child container")
local originalBagGetInventoryForValidation=bag.getInventory
bag.getInventory=function() return replacementInventory end
local changedNestedValid,changedNestedReason=BA.validateInventoryReservation(2,nestedDest.handle)
assert(changedNestedValid==false and tostring(changedNestedReason):find("nested"),
    "nested destination validation must reject a replaced child inventory wrapper")
bag.getInventory=originalBagGetInventoryForValidation
assert(BA.validateInventoryReservation(2,nestedDest.handle)==true,
    "restoring the exact nested container must restore validation while the lease remains live")
assert(items[1]==bag and nestedItems[1]==nestedBrush,
    "destination reservation must not insert, remove, or mutate inventory contents")
local nestedDestConflict,nestedDestConflictReason=BA.reserveContainer(2,89,"test:container-conflict")
assert(nestedDestConflict==false and tostring(nestedDestConflictReason):find("target already reserved"),
    "a nested destination must be exclusively reserved across tasks")
local bagMoveConflict,bagMoveConflictReason=BA.reserveItem(2,89,"Base.Bag","test:bag-move")
assert(bagMoveConflict==false and tostring(bagMoveConflictReason):find("target already reserved"),
    "a task reserving a bag's contents must prevent another task from moving the owning bag")
assert(BA.releaseItemReservation(2,nestedDest.handle)==true,
    "nested destination reservation must release with the exact owner/task/token")
items={brush}

-- Stale transient wrappers must not survive merely because a replacement
-- task currently owns the same resource key. Fill the binding cap with 32
-- valid reservations first, then replace every lease under a foreign owner.
-- The next reservation must prune all stale wrappers without releasing any
-- of the newer foreign leases.
do
    items={}
    local staleHandles={}
    local staleKeys={}
    for i=1,32 do
        local itemId=100+i
        local item={getID=function() return itemId end,
            getFullType=function() return "Base.TestItem" end,
            getContainer=function() return inventory end}
        items[#items+1]=item
        local staleOK,stale=BA.reserveItem(2,itemId,"Base.TestItem","test:stale:"..tostring(i))
        assert(staleOK==true and type(stale)=="table","stale-binding fixture must reserve each exact item")
        staleHandles[#staleHandles+1]=stale.handle
        staleKeys[#staleKeys+1]="inventory-item:secondary-1:"..tostring(itemId)
    end
    for i=1,#staleKeys do
        local lease=leases[staleKeys[i]]
        assert(lease~=nil,"stale-binding fixture must retain every coordinator lease")
        lease.owner="replacement-owner"
        lease.task="replacement-task"
        lease.token=lease.token+1000
        lease.expires=now+60000
    end
    local originalIsReserved=DualCompanion.WorldCoordinator.isReserved
    DualCompanion.WorldCoordinator.isReserved=function()
        error("injected coordinator read failure")
    end
    local unknownStateItem={getID=function() return 249 end,
        getFullType=function() return "Base.TestItem" end,
        getContainer=function() return inventory end}
    items[#items+1]=unknownStateItem
    for attempt=1,4 do
        local unknownStateOK,unknownStateReason=BA.reserveItem(2,249,"Base.TestItem",
            "test:coordinator-read-failure:"..tostring(attempt))
        assert(unknownStateOK==false and tostring(unknownStateReason):find("capacity"),
            "repeated unknown lease state must fail closed while all 32 transient bindings are retained")
        for i=1,#staleKeys do
            assert(leases[staleKeys[i]]~=nil,
                "repeated coordinator read failures must never discard an unresolved lease binding")
        end
    end
    DualCompanion.WorldCoordinator.isReserved=originalIsReserved
    local freshItem={getID=function() return 250 end,
        getFullType=function() return "Base.TestItem" end,
        getContainer=function() return inventory end}
    items[#items+1]=freshItem
    local freshOK,fresh=BA.reserveItem(2,250,"Base.TestItem","test:after-stale-prune")
    assert(freshOK==true and type(fresh)=="table",
        "32 stale foreign-replaced bindings must be pruned before transient capacity rejects a valid reservation")
    for i=1,#staleHandles do
        local lease=leases[staleKeys[i]]
        assert(lease~=nil and lease.owner=="replacement-owner",
            "pruning a stale wrapper must never release a newer foreign lease")
        leases[staleKeys[i]]=nil
    end
    assert(BA.releaseInventoryReservation(2,fresh.handle)==true,
        "fresh reservation after stale-binding pruning must release normally")
end
items={brush}

-- Error objects may implement a hostile __tostring metamethod. The adapter's
-- public validation boundary must still return a bounded failure instead of
-- throwing while formatting the original JNI/callback exception.
local originalIsDead = body.isDead
local hostileError = setmetatable({}, {
    __tostring=function() error("hostile error stringifier") end,
})
body.isDead = function() error(hostileError) end
local hostileCallOK, hostileAccepted, hostileReason = pcall(BA.enqueue, 2)
assert(hostileCallOK == true and hostileAccepted == false,
    "hostile actor getter error must not escape the Brush adapter boundary")
assert(type(hostileReason) == "string"
        and hostileReason:find("unprintable callback error", 1, true) ~= nil,
    "hostile error object must produce the fixed safe diagnostic fallback")
body.isDead = originalIsDead

print("Dual Companion Brush Teeth adapter tests passed")
