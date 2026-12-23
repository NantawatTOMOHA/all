-- P16: visual shower/bath for loaded, inactive TDDUP spouse.
-- Does not call TABAS's local-player session/entry/exit controller, change game
-- speed, create water world objects, or unequip all clothing. Uses TABAS's
-- actual fixture classifiers, skin-cleaning utilities, and grime API.
require 'TDDUPCompat/42_CareSupplies'
require 'TDDUPCompat/45_CareNavigation'
require 'TimedActions/ISBaseTimedAction'
pcall(require,'TABAS_Utils')
local C=TDDUPCompat
C.__P7LoadedModules=C.__P7LoadedModules or {}
if C.__P7LoadedModules['48_HygieneSim'] then return end
C.__P7LoadedModules['48_HygieneSim']=true
C.Hygiene=C.Hygiene or {}
local H=C.Hygiene
local function warnOnce(p,b,text)
    local md=b and b:getModData()
    if not md then return end
    local t=getTimestampMs and getTimestampMs() or 0
    if t>(tonumber(md.TDDUPCompatBathWarnAt) or 0) then
        md.TDDUPCompatBathWarnAt=t+120000
        C.msg(p,text)
    end
end
local function distTo(b,sq)
    local dx=b:getX()-(sq:getX()+0.5)
    local dy=b:getY()-(sq:getY()+0.5)
    return math.sqrt(dx*dx+dy*dy)
end
local function fixture(b,kind)
    local ok,iso=pcall(require,'TABAS_Iso')
    if not ok or not iso then return nil,nil end
    local origin=b:getCurrentSquare()
    if not origin or not origin:getBuilding() then return nil,nil end
    local obj,sq=C.findCareObject(b,C.Config.CareSearchRadius or 7,function(o,s)
        if not s or s:getBuilding()~=origin:getBuilding() or s:getZ()~=origin:getZ() then return false end
        if kind=='bath' then return iso.isBathObject(o) end
        return iso.isShowerObject(o,true)
    end)
    return obj,sq
end
local function standSquare(b,sq)
    if not sq then return nil end
    local origin=b:getCurrentSquare()
    local cell=getCell()
    if not origin or not cell or not origin:getBuilding() then return nil end
    local positions={{0,0},{1,0},{-1,0},{0,1},{0,-1}}
    local best,score
    for _,offset in ipairs(positions) do
        local spot=cell:getGridSquare(sq:getX()+offset[1],sq:getY()+offset[2],sq:getZ())
        if spot and spot:canStand() and spot:getBuilding()==origin:getBuilding() then
            local d=distTo(b,spot)
            if not score or d<score then best,score=spot,d end
        end
    end
    return best
end
local function waterOkay(obj)
    local ok,reader=pcall(require,'TABAS_WaterReader')
    if ok and reader and reader.getWaterAmount then
        local valid,n=pcall(reader.getWaterAmount,obj)
        if valid and tonumber(n) then return tonumber(n)>0 end
    end
    local ok2,yes=pcall(function() return obj:hasWater() end)
    return ok2 and yes==true
end
local TDDUPCompatSimWash=ISBaseTimedAction:derive('TDDUPCompatSimWash')
function TDDUPCompatSimWash:isValid()
    return self.character and self.fixture and self.square and C.isLiveSpouse(self.character)
       and distTo(self.character,self.square)<1.35 and C.stationaryMode(self.character)~=nil
end
function TDDUPCompatSimWash:waitToStart()
    return C.call(self.character,'isPlayerMoving')==true
end
function TDDUPCompatSimWash:start()
    -- Small vanilla wash gesture. Never set TABAS_ShowerStarted or BathStarted,
    -- which would require its full local-player session ownership.
    self:setActionAnim('WashFace')
    C.trace('TABAS LIGHT '..self.mode..': wash action started; no outfit removal')
end
function TDDUPCompatSimWash:stop()
    ISBaseTimedAction.stop(self)
end
function TDDUPCompatSimWash:perform()
    ISBaseTimedAction.perform(self)
end
function TDDUPCompatSimWash:complete()
    if self._applied then return true end
    if not self:isValid() then return false end
    self._applied=true
    local b=self.character
    local soap=C.CareSupplies and C.CareSupplies.carried(b,'soap')
    local towel=C.CareSupplies and C.CareSupplies.carried(b,'towel')
    local efficacy=soap and 1.0 or 0.55
    local goodBath,utils=pcall(require,'Bathing/TABAS_BathingUtils')
    if goodBath and utils and type(utils.cleaningBody)=='function' then
        pcall(utils.cleaningBody,b,1.0,efficacy)
    end
    local goodGrime,grime=pcall(require,'TABAS_BodyGrimeUtils')
    if goodGrime and grime and grime.setBodyGrime then
        local md=b:getModData()
        local old=tonumber(md.tabas_BodyGrime) or 0
        pcall(grime.setBodyGrime,b,soap and 0 or math.max(0,old*0.45))
    end
    local md=b:getModData()
    if md and tonumber(md.hygieneNeed) then
        md.hygieneNeed=soap and 0 or (tonumber(md.hygieneNeed)*0.45)
    end
    -- Optional safe mood improvement. Build 42's CharacterStat API may not
    -- be available on every modded inactive actor, so this is guarded.
    pcall(function()
        local stats=b:getStats()
        if stats and CharacterStat and stats.get and stats.set then
            local stress=CharacterStat.STRESS
            local boredom=CharacterStat.BOREDOM
            if stress then stats:set(stress,math.max(0,stats:get(stress)-0.03*efficacy)) end
            if boredom then stats:set(boredom,math.max(0,stats:get(boredom)-0.025*efficacy)) end
        end
    end)
    if soap and soap.Use then pcall(function() soap:Use(false,false,true) end) end
    -- Drying remains simulated. No persistent wet state is introduced into
    -- TABAS for an inactive IsoPlayer; towel presence affects only the log.
    C.trace('TABAS LIGHT COMPLETE: '..tostring(self.mode)..' soap='..tostring(soap~=nil)
       ..' towel='..tostring(towel~=nil)..' TABAS grime+visual skin cleaned')
    return true
end
function TDDUPCompatSimWash:new(character,fixtureObj,stand,mode)
    local o=ISBaseTimedAction.new(self,character)
    o.fixture=fixtureObj;o.square=stand;o.mode=mode
    o.stopOnWalk=true;o.stopOnRun=true;o.stopOnAim=true
    o.maxTime=220
    return o
end
function H.start(p,b,mode,automatic,supplyStep,preferredObj,preferredSq)
    if not C.Config.SimulatedTABASHygiene then return false,'Simulated TABAS hygiene disabled' end
    if not C.hasMod('TakeABathAndShowerNew') then return false,'TABAS not installed' end
    if mode~='shower' and mode~='bath' then return false,'Unknown hygiene fixture' end
    if not C.isLiveSpouse(b) or not C.stationaryMode(b) then
        return false,'Loaded spouse on Stay Here or simple Stay required'
    end
    if C.active then return false,'Spouse is already using an action' end
    if C.CareSupplies and C.CareSupplies.active then return false,'Spouse is acquiring supplies' end
    local obj,sq=preferredObj,preferredSq
    if not obj or not sq then obj,sq=fixture(b,mode) end
    if not obj or not sq then return false,'No supported TABAS '..mode..' in range' end
    if not waterOkay(obj) then return false,'TABAS fixture has no water' end
    local stand=standSquare(b,sq)
    if not stand then return false,'No safe standing tile by '..mode end
    -- A bounded same-building supply acquisition; if unavailable, continue
    -- with reduced washing effectiveness and a single nonspam warning.
    local step=tonumber(supplyStep) or 1
    if step<=2 and C.CareSupplies then
        local category=step==1 and 'soap' or 'towel'
        if not C.CareSupplies.carried(b,category) then
            local started,reason=C.CareSupplies.fetch(p,b,sq,category,function()
                return H.start(p,b,mode,automatic,step+1,obj,sq)
            end)
            if started then return true,reason end
            warnOnce(p,b,'No reachable '..category..' for '..mode..'; proceeding with limited hygiene')
        end
        if step==1 then return H.start(p,b,mode,automatic,2,obj,sq) end
    end
    local function startWash()
        return C.startNative('TABAS: simulated '..mode,p,b,function()
            return TDDUPCompatSimWash:new(b,obj,stand,mode)
        end,{care=true,auto=automatic==true})
    end
    if distTo(b,stand)>0.75 or C.call(b,'isPlayerMoving')==true then
        if C.CareNavigation and C.CareNavigation.requestHygiene then
            return C.CareNavigation.requestHygiene(mode,p,b,stand,automatic,startWash)
        end
        return false,'Spouse must stop beside the '..mode
    end
    return startWash()
end
C.simBath=H.start
