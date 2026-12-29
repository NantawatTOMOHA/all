-- Sim Life scheduler integration for actor-owned Brush Teeth tasks (Lua 5.1).
local now = 60000
local worldAge = 30
getTimestampMs = function() return now end
getGameTime = function()
    return {
        getTimeOfDay=function() return 12 end,
        getNightsSurvived=function() return 2 end,
        getWorldAgeHours=function() return worldAge end,
    }
end

local profile={autonomyEnabled=true,lastRestNight=nil,
    needs={hygiene=20,hunger=80,energy=80}}
local context={identity={slot=2,persistentId="secondary",generation=5},task={jobQueue={},jobRevision=4,activeJob=nil}}
local record={body={},persistentId="secondary",generation=5}
local enqueueCount, cancelCount, activityCount = 0, 0, 0
local queuedId="brush-job-1"
DualCompanion={
    Registry={
        resolve=function(slot) assert(slot==2); return record,"loaded" end,
        getContext=function(slot,pid,generation)
            assert(slot==2 and pid=="secondary" and generation==5)
            return context,generation,"secondary"
        end,
    },
    SimLife={
        getProfile=function(slot) assert(slot==2); return profile end,
        advanceNeeds=function() return false end,
        chooseActivity=function(slot,opts)
            assert(slot==2 and opts.available.brushing_teeth==true)
            return {activity="brushing_teeth",reason="hygiene_need"}
        end,
        recordActivity=function() activityCount=activityCount+1; return true end,
        markRestNight=function() return true end,
    },
    BrushAdapter={
        hasBrush=function(slot) assert(slot==2); return true end,
        enqueue=function(slot)
            assert(slot==2)
            enqueueCount=enqueueCount+1
            return true,queuedId
        end,
    },
    TaskRuntime={
        cancel=function(slot,pid,generation,id,reason)
            assert(slot==2 and pid=="secondary" and generation==5 and id==queuedId)
            cancelCount=cancelCount+1
            context.task.jobQueue={}
            context.task.activeJob=nil
            context.task.jobStatus="cancelled"
            context.task.jobRevision=context.task.jobRevision+1
            return true
        end,
    },
}
dofile("stay/DualCompanion/42/media/lua/client/DualCompanionSimLifeScheduler.lua")
local SL=DualCompanion.SimLife

-- A valid Registry record is insufficient if getContext returns a stale or
-- mismatched actor context. Reject it before needs/profile/task mutation.
context.identity.persistentId="different-secondary"
local mismatchOK,mismatchReason=SL.updateActor(2,"secondary",5,"stay",true,true)
assert(mismatchOK==false and mismatchReason=="secondary actor context identity mismatch",
    "scheduler must reject a context bound to a different persistent identity")
assert(enqueueCount==0 and context.task.jobRevision==4,
    "identity mismatch must not enqueue work or mutate task state")
context.identity.persistentId="secondary"

-- Hostile wrapper/indexer access must be contained at the actor identity boundary.
context.identity=setmetatable({}, {__index=function() error("injected hostile identity indexer") end})
local hostileOK,hostileReason=SL.updateActor(2,"secondary",5,"stay",true,true)
assert(hostileOK==false and hostileReason=="secondary actor context identity unreadable",
    "hostile identity field access must fail closed without escaping the scheduler")
assert(enqueueCount==0 and context.task.jobRevision==4,
    "unreadable identity must not enqueue work or mutate task state")
context.identity={slot=2,persistentId="secondary",generation=5}

-- Record/context hostile indexers must be rejected before scheduler mutation.
record=setmetatable({}, {__index=function() error("injected hostile actor record indexer") end})
local recordOK=SL.updateActor(2,"secondary",5,"stay",true,true)
assert(recordOK==false and enqueueCount==0 and context.task.jobRevision==4,
    "unreadable actor record must fail closed without enqueue or revision mutation")
record={body={},persistentId="secondary",generation=6}
local generationOK=SL.updateActor(2,"secondary",5,"stay",true,true)
assert(generationOK==false and enqueueCount==0 and context.task.jobRevision==4,
    "actor record generation mismatch must reject scheduler before mutation")
record={body={},persistentId="foreign-secondary",generation=5}
local persistentOK=SL.updateActor(2,"secondary",5,"stay",true,true)
assert(persistentOK==false and enqueueCount==0 and context.task.jobRevision==4,
    "actor record persistent ID mismatch must reject scheduler before mutation")
record={body={},persistentId="secondary",generation=5}
context.identity.generation=6
local identityGenerationOK=SL.updateActor(2,"secondary",5,"stay",true,true)
assert(identityGenerationOK==false and enqueueCount==0 and context.task.jobRevision==4,
    "context identity generation mismatch must reject scheduler before mutation")
context.identity.generation=5
context=setmetatable({identity={slot=2,persistentId="secondary",generation=5}},
    {__index=function() error("injected hostile context indexer") end})
local contextOK=SL.updateActor(2,"secondary",5,"stay",true,true)
assert(contextOK==false and enqueueCount==0,
    "unreadable context task/identity must fail closed")
context={identity={slot=2,persistentId="secondary",generation=5},
    task={jobQueue={},jobRevision=4,activeJob=nil}}
local ok, reason=SL.updateActor(2,"secondary",5,"stay",true,true)
assert(ok==true and reason=="Brush Teeth task queued",
    "low hygiene must queue the actor-owned Brush Teeth task")
local state=context.simLifeScheduler
assert(state.brushTaskId==queuedId and state.brushRevisionBefore==4,
    "scheduler must retain task ID/revision ownership")
assert(enqueueCount==1,"one hygiene decision must enqueue exactly one Brush Teeth job")

-- Once validated, scheduler state and its reentrancy lock must use raw context
-- slots. A hostile __index/__newindex must not redirect state writes or lock
-- ownership; existing actor-owned task/identity slots remain authoritative.
context.simLifeScheduler=nil
setmetatable(context, {
    __index=function() error("unexpected scheduler context index") end,
    __newindex=function() error("unexpected scheduler context write") end,
})
now=now+30000
local hostileMetaOK, hostileMetaReason=SL.updateActor(2,"secondary",5,"follow",true,true)
assert(hostileMetaOK==false and hostileMetaReason=="autonomous Sim Life activity is not currently eligible",
    "scheduler must operate safely with hostile context metamethods")
assert(rawget(context,"simLifeSchedulerUpdating")==nil,
    "raw actor lock must be released despite hostile context metamethods")
setmetatable(context,nil)

-- Autonomy disable must also clear scheduler state without invoking __newindex.
context.simLifeScheduler={lastDecisionAt=now}
setmetatable(context, {__newindex=function() error("unexpected scheduler cleanup write") end})
profile.autonomyEnabled=false
now=now+1
local disabledOK, disabledReason=SL.updateActor(2,"secondary",5,"stay",true,true)
assert(disabledOK==false and disabledReason=="autonomous Sim Life activity is disabled"
        and rawget(context,"simLifeScheduler")==nil,
    "autonomy disable must clear scheduler state through protected raw context access")
profile.autonomyEnabled=true
setmetatable(context,nil)
now=now+1
local reenabledOK=SL.updateActor(2,"secondary",5,"follow",true,true)
assert(reenabledOK==false,"scheduler must recover after autonomy is re-enabled")
state=context.simLifeScheduler

-- Scheduler state may be recreated while TaskRuntime still owns an actor task.
-- Adopt one exact queued job rather than enqueueing a duplicate; reject ambiguity.
context.simLifeScheduler=nil
context.task.jobQueue={{id="brush-existing-1",kind="brushTeeth"},
    {id="brush-existing-2",kind="brushTeeth"}}
now=now+30000
local ambiguousOK,ambiguousReason=SL.updateActor(2,"secondary",5,"stay",true,true)
assert(ambiguousOK==false and ambiguousReason=="multiple actor tasks share the brushTeeth kind",
    "multiple existing Brush Teeth jobs must fail closed instead of being adopted ambiguously")
assert(enqueueCount==1,"ambiguous existing Brush Teeth tasks must not enqueue another job")
context.task.jobQueue={{id=queuedId,kind="brushTeeth"}}
-- A queued task remains owned by the scheduler; mode changes cancel through TaskRuntime.
context.task.jobQueue={{id=queuedId,kind="brushTeeth"}}
now=now+30000
local queuedOK, queuedReason=SL.updateActor(2,"secondary",5,"stay",true,true)
assert(queuedOK==true and queuedReason=="Brush Teeth task queued",
    "queued Brush Teeth job must not be duplicated")
assert(enqueueCount==1,"queued Brush Teeth task must suppress duplicate scheduling")
-- The scheduler state was recreated after the ambiguity test; refresh the
-- test's state handle instead of asserting against the obsolete pre-reset table.
state=context.simLifeScheduler
assert(type(state)=="table" and state.brushTaskId==queuedId
        and state.brushRevisionBefore==context.task.jobRevision,
    "recreated scheduler must adopt the unique queued task and its revision baseline")

local cancelOK, cancelReason=SL.updateActor(2,"secondary",5,"follow",true,true)
assert(cancelOK==true and cancelReason=="Brush Teeth task cancelled safely",
    "leaving Stay mode must cancel the queued hygiene job")
assert(cancelCount==1 and state.brushTaskId==nil,
    "successful TaskRuntime cancellation must clear only the scheduler pointer")

-- An active Brush Teeth task is cancelled through the same actor-owned rollback path.
queuedId="brush-job-2"
now=now+30000
local activeQueued, activeReason=SL.updateActor(2,"secondary",5,"stay",true,true)
assert(activeQueued==true and activeReason=="Brush Teeth task queued")
context.task.jobQueue={}
context.task.activeJob={id=queuedId,kind="brushTeeth",handlerState={phase="brushing"}}
now=now+30000
local activeOK, activeStatus=SL.updateActor(2,"secondary",5,"wait",true,true)
assert(activeOK==true and activeStatus=="Brush Teeth task cancelled safely",
    "mode interruption must route active Brush Teeth through TaskRuntime.cancel")
assert(cancelCount==2 and state.brushTaskId==nil,
    "active task cancellation must clear scheduler ownership only after rollback settles")

-- Successful adapter completion already writes hygiene/cooldown; scheduler only
-- observes TaskRuntime settlement and must not record the activity a second time.
queuedId="brush-job-3"
now=now+30000
local finalQueued, finalReason=SL.updateActor(2,"secondary",5,"stay",true,true)
assert(finalQueued==true and finalReason=="Brush Teeth task queued")
local beforeRevision=state.brushRevisionBefore
context.task.jobQueue={}
context.task.activeJob=nil
context.task.jobStatus="completed"
context.task.jobRevision=beforeRevision+1
now=now+30000
local doneOK, doneReason=SL.updateActor(2,"secondary",5,"stay",true,true)
assert(doneOK==true and doneReason=="Brush Teeth completed after TaskRuntime settlement",
    "scheduler must recognize completed Brush Teeth TaskRuntime transaction")
assert(state.brushTaskId==nil and activityCount==0,
    "scheduler must not duplicate the adapter's profile hygiene commit")
-- Reentrant callbacks must not enter a second scheduler decision pass.
-- The outer call owns the actor lock while advanceNeeds is running.
local originalAdvanceNeeds=SL.advanceNeeds
local nestedResult=nil
SL.advanceNeeds=function()
    nestedResult={SL.updateActor(2,"secondary",5,"stay",true,true)}
    return false
end
now=now+1
local outerOK, outerReason=SL.updateActor(2,"secondary",5,"follow",true,true)
assert(outerOK==false and outerReason=="autonomous Sim Life activity is not currently eligible",
    "outer scheduler pass must complete normally after rejecting a nested callback")
assert(type(nestedResult)=="table" and nestedResult[1]==false
        and nestedResult[2]=="scheduler update already active",
    "nested scheduler tick must be rejected while the actor decision pass is active")
assert(context.simLifeSchedulerUpdating==nil,
    "context scheduler lock must always clear after the outer decision pass")
SL.advanceNeeds=originalAdvanceNeeds

-- An unexpected callback exception must not leave the scheduler permanently locked.
SL.advanceNeeds=function() error("injected needs persistence failure") end
now=now+1
local failedOK, failedReason=SL.updateActor(2,"secondary",5,"stay",true,true)
assert(failedOK==false and tostring(failedReason):find("scheduler update callback failed:",1,true),
    "scheduler must convert callback exceptions into a bounded failure result")
assert(context.simLifeSchedulerUpdating==nil,
    "context scheduler lock must clear even when an internal callback throws")
SL.advanceNeeds=originalAdvanceNeeds

-- Replacing the mutable scheduler state from inside a callback must not allow
-- a nested tick to bypass the actor-context lock.
local nestedAfterReset=nil
SL.advanceNeeds=function()
    context.simLifeScheduler=nil
    nestedAfterReset={SL.updateActor(2,"secondary",5,"stay",true,true)}
    return false
end
now=now+1
local resetOuterOK=SL.updateActor(2,"secondary",5,"follow",true,true)
assert(resetOuterOK==false and nestedAfterReset[1]==false
        and nestedAfterReset[2]=="scheduler update already active",
    "nested tick must remain blocked even after callback replaces scheduler state")
assert(context.simLifeSchedulerUpdating==nil,
    "context lock must clear after scheduler state replacement")
SL.advanceNeeds=originalAdvanceNeeds

now=now+1
local recoveredOK, recoveredReason=SL.updateActor(2,"secondary",5,"follow",true,true)
assert(recoveredOK==false and recoveredReason=="autonomous Sim Life activity is not currently eligible",
    "scheduler must accept a later tick after callback failure")
print("PASS: Sim Life scheduler rejects reentrant ticks and releases its lock after callback exceptions")

print("Dual Companion Sim Life Brush Teeth scheduler tests passed")
