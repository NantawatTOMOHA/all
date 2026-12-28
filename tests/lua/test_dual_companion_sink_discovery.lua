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
print("Dual Companion bounded sink-discovery tests passed")
