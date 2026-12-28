-- Bounded Companion 2 sink-discovery regression tests (Lua 5.1).
local clock = 5000
getTimestampMs = function() return clock end
DualCompanion = {WorldCoordinator={}}
dofile("stay/DualCompanion/42/media/lua/client/DualCompanionWorldCoordinator.lua")
dofile("stay/DualCompanion/42/media/lua/client/ZZZ_DualCompanionSinkDiscovery.lua")
local SD = DualCompanion.SinkDiscovery
local W = DualCompanion.WorldCoordinator

local function list(items, failGet)
    return {
        size=function() return #items end,
        get=function(_, index)
            if failGet then error("simulated JNI list failure") end
            return items[index + 1]
        end,
    }
end
local function square(x,y,z,objects)
    return {
        getX=function() return x end, getY=function() return y end, getZ=function() return z end,
        getObjects=function() return objects end,
    }
end
local function sink(sq,index,amount,tainted,rank)
    local obj={square=sq,index=index,amount=amount,tainted=tainted,rank=rank or 3}
    obj.getSquare=function(self) return self.square end
    obj.getObjectIndex=function(self) return self.index end
    obj.getFluidAmount=function(self) return self.amount end
    obj.isTaintedWater=function(self) return self.tainted end
    obj.getFluidContainer=function() return nil end
    obj.getName=function() return "Kitchen Sink" end
    return obj
end
BridgeWash = {
    isWaterObject=function(o) return o ~= nil and o.rank ~= 4 end,
    waterRank=function(o) return o.rank end,
    waterUnits=function(o) return o.amount end,
    isFeedingTrough=function(o) return o.trough==true end,
}
local actorSquare=square(10,10,0,list({}))
local body={
    getX=function() return 10.5 end, getY=function() return 10.5 end,
    getZ=function() return 0 end, getCurrentSquare=function() return actorSquare end,
}
local squares={}
getCell=function()
    return {getGridSquare=function(_,x,y,z)
        local key=x..":"..y..":"..z
        if squares[key] then return squares[key] end
        return square(x,y,z,list({}))
    end}
end

-- Exact, fluid-backed, untainted sink is returned with a deterministic lease key.
local targetSquare=square(12,10,0,list({}))
local target=sink(targetSquare,4,80,false)
squares["12:10:0"]=targetSquare
targetSquare.getObjects=function() return list({target}) end
local found, err=SD.discover(body,{radius=2})
assert(found and err==nil and #found.candidates==1,"one valid sink should be discovered")
assert(found.candidates[1].object==target,"exact sink object identity must be retained")
assert(found.candidates[1].targetKey=="sink:12:10:0:4","sink target key must include exact square/object index")
assert(found.scannedSquares==25,"radius-two scan must inspect exactly 25 squares")

local bindingToken="sink-test-token-1"
assert(SD.bindCandidate(found.candidates[1],bindingToken)==true,
    "selected candidate must be pinned to its exact live Java object for the active lease")
local duplicateBind, duplicateBindError=SD.bindCandidate(found.candidates[1],"sink-test-token-2")
assert(duplicateBind==false and type(duplicateBindError)=="string",
    "a second task must not overwrite an already active sink object binding")

-- Re-resolution uses only primitive coordinates/object identity, not persisted userdata.
assert(SD.release(found.candidates[1].targetKey,"stale-token")==true,
    "stale task release must not clear a newer active sink object binding")
local wrongToken, wrongTokenError=SD.resolveExact(body,12,10,0,4,
    found.candidates[1].targetKey,"stale-token")
assert(wrongToken==nil and type(wrongTokenError)=="string",
    "a stale task token must not resolve the active sink object binding")
local exact, exactError=SD.resolveExact(body,12,10,0,4,found.candidates[1].targetKey,bindingToken)
assert(exact and exactError==nil and exact.object==target and exact.square==targetSquare,
    "exact sink resolver must recover the same live object from primitive identity")
local stale, staleError=SD.resolveExact(body,12,10,0,99,found.candidates[1].targetKey,bindingToken)
assert(stale==nil and type(staleError)=="string",
    "replacement or changed object index must not inherit the old sink lease identity")

local replacement=sink(targetSquare,4,80,false)
targetSquare.getObjects=function() return list({replacement}) end
local replaced, replacedError=SD.resolveExact(body,12,10,0,4,found.candidates[1].targetKey,bindingToken)
assert(replaced==nil and type(replacedError)=="string",
    "a replacement object reusing the same square/index/key must not inherit the active sink lease")
targetSquare.getObjects=function() return list({target}) end
clock=clock+SD.BOUND_OBJECT_TTL_MS+1
local expiredBinding, expiredBindingError=SD.resolveExact(body,12,10,0,4,found.candidates[1].targetKey,bindingToken)
assert(expiredBinding==nil and type(expiredBindingError)=="string",
    "expired active object binding must fail closed rather than accept a stale sink")
assert(SD.release(found.candidates[1].targetKey,bindingToken)==true,
    "terminal sink lease cleanup must release the exact object binding")

local nextToken="sink-test-token-3"
assert(SD.bindCandidate(found.candidates[1],nextToken)==true,
    "a new task may bind the same sink after the previous identity expires")
assert(SD.release(found.candidates[1].targetKey,bindingToken)==true,
    "late cleanup from the expired task must not clear the newer task binding")
local nextExact, nextExactError=SD.resolveExact(body,12,10,0,4,
    found.candidates[1].targetKey,nextToken)
assert(nextExact and nextExactError==nil,
    "new task binding must remain resolvable after stale cleanup")
assert(SD.release(found.candidates[1].targetKey,nextToken)==true,
    "new task must release only its own binding token")

-- Adjacent resolution must pass the exact Companion 2 body to the engine finder.
local standSquare=square(13,10,0,list({}))
local finderActor=nil
AdjacentFreeTileFinder={Find=function(sinkSq,actor)
    assert(sinkSq==targetSquare,"finder must receive the exact sink square")
    finderActor=actor
    return standSquare
end}
local spot, spotError=SD.resolveAdjacent(body,found.candidates[1])
assert(spot and spotError==nil and finderActor==body,
    "adjacent finder must receive Companion 2, never the primary owner")
assert(spot.square==standSquare and spot.x==13.5 and spot.y==10.5 and spot.z==0,
    "resolved stand spot must be the exact adjacent square center")
local oldSquareX=targetSquare.getX
targetSquare.getX=function() return 99 end
assert(SD.resolveAdjacent(body,found.candidates[1])==nil,
    "changed sink-square coordinates must invalidate the candidate")
targetSquare.getX=oldSquareX

-- A different-floor or non-adjacent finder result is rejected.
AdjacentFreeTileFinder.Find=function() return square(13,10,1,list({})) end
assert(SD.resolveAdjacent(body,found.candidates[1])==nil,
    "different-floor adjacent result must reject")
AdjacentFreeTileFinder.Find=function() return square(14,10,0,list({})) end
assert(SD.resolveAdjacent(body,found.candidates[1])==nil,
    "non-adjacent result must reject")
AdjacentFreeTileFinder.Find=function() return standSquare end

-- Tainted, empty, non-sink fluid, and proxy-like objects are excluded.
local taintedSquare=square(10,11,0,list({}))
local tainted=sink(taintedSquare,1,40,true)
taintedSquare.getObjects=function() return list({tainted}) end
squares["10:11:0"]=taintedSquare
local emptySquare=square(10,12,0,list({}))
local empty=sink(emptySquare,2,0,false)
emptySquare.getObjects=function() return list({empty}) end
squares["10:12:0"]=emptySquare
local wellSquare=square(11,10,0,list({}))
local well=sink(wellSquare,3,100,false,2)
wellSquare.getObjects=function() return list({well}) end
squares["11:10:0"]=wellSquare
local proxySquare=square(9,10,0,list({}))
local proxy=sink(proxySquare,5,99999,false,4)
proxy.getObjectIndex=nil
proxySquare.getObjects=function() return list({proxy}) end
squares["9:10:0"]=proxySquare
local filtered=SD.discover(body,{radius=2})
assert(filtered and #filtered.candidates==1,"tainted/empty/well/proxy sources must not be selected")

local troughSquare=square(11,11,0,list({}))
local trough=sink(troughSquare,8,40,false)
trough.trough=true
troughSquare.getObjects=function() return list({trough}) end
squares["11:11:0"]=troughSquare
local noTrough, noTroughError=SD.discover(body,{radius=2})
assert(noTrough and noTroughError==nil and #noTrough.candidates==1,
    "feeding troughs must not be accepted as toothbrush sinks")
squares["11:11:0"]=nil

-- Enumeration failure and overflow fail closed; never return partial candidates.
local brokenSquare=square(10,9,0,list({target},true))
squares["10:9:0"]=brokenSquare
local broken, brokenError=SD.discover(body,{radius=2})
assert(broken==nil and type(brokenError)=="string","JNI enumeration failure must fail closed")
squares["10:9:0"]=nil

local oversized=square(10,9,0,{size=function() return SD.MAX_OBJECTS_PER_SQUARE+1 end})
squares["10:9:0"]=oversized
local overflow, overflowError=SD.discover(body,{radius=2})
assert(overflow==nil and overflowError:find("per%-square cap"),"oversized square list must fail closed")
squares["10:9:0"]=nil

assert(SD.discover(body,{radius=SD.MAX_RADIUS+1})==nil,"radius above hard cap must reject")
assert(SD.discover(nil)==nil,"missing actor must reject")
local oldGetX=body.getX
body.getX=function() return 20.5 end
local mismatch, mismatchError=SD.discover(body,{radius=2})
assert(mismatch==nil and mismatchError:find("do not match"),
    "actor coordinate/current-square mismatch must fail closed")
body.getX=oldGetX

-- A sink with unreadable quality must fail the entire discovery, not be assumed clean.
local unreadableSquare=square(10,9,0,list({}))
local unreadable=sink(unreadableSquare,7,30,false)
unreadable.isTaintedWater=function() error("simulated JNI taint read failure") end
unreadableSquare.getObjects=function() return list({unreadable}) end
squares["10:9:0"]=unreadableSquare
local qualityResult, qualityError=SD.discover(body,{radius=2})
assert(qualityResult==nil and qualityError:find("quality is unreadable"),
    "unreadable water quality must fail closed")
squares["10:9:0"]=nil

-- Candidate overflow must not leak a partial list.
local crowdedSquare=square(10,9,0,list({}))
local crowded={}
for i=1,SD.MAX_CANDIDATES+1 do crowded[i]=sink(crowdedSquare,i,10,false) end
crowdedSquare.getObjects=function() return list(crowded) end
squares["10:9:0"]=crowdedSquare
local crowdedResult, crowdedError=SD.discover(body,{radius=2})
assert(crowdedResult==nil and crowdedError:find("candidate cap"),
    "candidate overflow must fail closed")
squares["10:9:0"]=nil

-- The aggregate object budget applies across squares, not independently per square.
getCell=function()
    return {getGridSquare=function(_,x,y,z)
        local items={}
        for i=1,SD.MAX_OBJECTS_PER_SQUARE do items[i]={rank=4} end
        return square(x,y,z,list(items))
    end}
end
local aggregate, aggregateError=SD.discover(body,{radius=5})
assert(aggregate==nil and aggregateError:find("total sink object scan cap"),
    "aggregate object cap must fail closed")
print("Dual Companion bounded sink-discovery tests passed")
