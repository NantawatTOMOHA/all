-- P2: optional upstream native actions. All selectors are character-specific.
-- Manual actions require spouse and target fixture to be adjacent; no silent teleportation.
require "TDDUPCompat/00_Core"
require "TDDUPCompat/20_NativeActions"
require "TDDUPCompat/25_RedDaysSafety"
local C = TDDUPCompat
C.__P7LoadedModules = C.__P7LoadedModules or {}
if C.__P7LoadedModules["40_PersonalCare"] then return end
C.__P7LoadedModules["40_PersonalCare"] = true

function C.readyCare(p, b, automatic, approachingToilet)
    if not C.isSP() then return false, "Singleplayer only" end
    if C.active then return false, "Compatibility interaction in progress" end
    if not b or not p or b == p or C.getPartner(p) ~= b then return false, "No bonded spouse" end
    if C.call(b,"isDead") or C.call(b,"isAsleep") or C.call(b,"getVehicle") then return false, "Spouse unavailable" end
    if not C.isLiveSpouse(b) then return false,"Spouse is in snapshot/offscreen mode; physical self-care deferred" end
    if (not approachingToilet and C.call(b,"isPlayerMoving")) or C.call(b,"isAiming") then return false, "Spouse must be standing still" end
    if C.call(b,"isPerformingAnAction") then return false, "Spouse is busy" end
    if C.call(b,"isSitOnGround") or C.call(b,"isSittingOnFurniture") then return false,"Spouse must stand up" end
    if not automatic then
        local x,y = b:getX()-p:getX(),b:getY()-p:getY()
        if x*x+y*y>9 then return false,"Move closer to your spouse" end
    end
    local core = TDDUPCompanionCore
    if core and type(core.IsPassiveOrderSuspended)=="function" then
        local ok,suspended=pcall(core.IsPassiveOrderSuspended,b)
        if ok and suspended then return false,"TDDUP companion control is suspended" end
    end
    local md=b:getModData()
    if not md then return false,"Spouse state missing" end
    local cmd=tostring(md.wolfCompanionCommand or "")
    if automatic then
        if not C.stationaryMode(b) then return false,"Automatic care requires Stay Here (guardposition) or simple Stay" end
    elseif cmd~="" and cmd~="stay" and cmd~="guardposition" and cmd~="follow" then
        return false,"Spouse is on another order ("..cmd..")"
    end
    local cell=getCell and getCell() or nil
    local zombies=cell and cell.getZombieList and cell:getZombieList() or nil
    if zombies then
        local r=(C.Config.ThreatDistance or 8)^2
        for i=0,zombies:size()-1 do
            local z=zombies:get(i)
            if z and not C.call(z,"isDead") and math.abs(z:getZ()-b:getZ())<0.5 then
                local dx,dy=z:getX()-b:getX(),z:getY()-b:getY()
                if dx*dx+dy*dy<r and not (C.NPCProtection and C.NPCProtection.protected(z)) then return false,"Nearby zombies" end
            end
        end
    end
    return true
end

local function around(b, radius, isMatch)
    local cell=getCell and getCell() or nil
    if not cell then return nil end
    local x,y,z=math.floor(b:getX()),math.floor(b:getY()),math.floor(b:getZ())
    local best, bestSquare, bestDist
    for dx=-radius,radius do
        for dy=-radius,radius do
            local sq=cell:getGridSquare(x+dx,y+dy,z)
            if sq and sq.getObjects then
                local objects=sq:getObjects()
                if objects then for i=0,objects:size()-1 do
                    local obj=objects:get(i)
                    local ok,match=pcall(isMatch,obj,sq)
                    if ok and match then
                        local dist=(b:getX()-(x+dx+0.5))^2+(b:getY()-(y+dy+0.5))^2
                        if not bestDist or dist<bestDist then best,bestSquare,bestDist=obj,sq,dist end
                    end
                end end
            end
        end
    end
    return best,bestSquare,bestDist
end
C.findCareObject=around
local function closeToSquare(b,sq,maxTiles)
    if not b or not sq then return false end
    if math.floor(b:getZ())~=sq:getZ() then return false end
    local x,y=b:getX()-(sq:getX()+0.5),b:getY()-(sq:getY()+0.5)
    local d=maxTiles or 1.25
    return x*x+y*y <= d*d
end

function C.nativeToilet(kind,p,b,automatic,skipSupply,preferredObj,preferredSq)
    if not C.hasMod("NC_NaturesCall") then return false,"Nature's Call not installed" end
    local nc=NaturesCall
    if not nc or not nc.ToiletUtils or not nc.State or not nc.ActionCore or not NaturesCallEmptyAction then
        return false,"Nature's Call toilet API not loaded"
    end
    local T=nc.ToiletUtils
    local obj,sq=preferredObj,preferredSq
    if not obj or not sq then
        obj,sq=around(b,C.Config.CareSearchRadius or 7,function(o) return T.isToiletObject(o) end)
    end
    if not sq then return false,"No supported toilet found within "..tostring(C.Config.CareSearchRadius or 7).." tiles" end
    local ok,useSquare=pcall(T.getUseSquare,b,sq)
    if not ok or not useSquare then
        return false,"Toilet front/use square is missing or obstructed"
    end
    local actionKind=kind=="urine" and nc.ActionCore.ActionType.Urinate or nc.ActionCore.ActionType.Defecate
    local check,fill=pcall(function()
        local record=nc.State.ensurePlayerData(b)
        if not record then return nil end
        if kind=="urine" then return tonumber(record.bladderFill) or 0 end
        return tonumber(record.bowelFill) or 0
    end)
    local threshold=nc.ActionCore.getFillThreshold and nc.ActionCore.getFillThreshold(b, nc.ActionCore.TargetType.Toilet, actionKind) or nil
    if check and fill and threshold and fill < threshold then
        return false,string.format("Nature's Call %s needs time to build: %.1f / %.1f",kind,fill,threshold)
    end
    -- P16: if native wiping needs supplies, borrow an actual Nature's Call
    -- compatible item from a loaded, same-building cabinet. Never conjure TP.
    local wiping=nc.Wiping
    local requiresWipe=kind=="feces" or (b.isFemale and b:isFemale())
    local supplied=wiping and wiping.findFirstWipeItem and wiping.findFirstWipeItem(b) or nil
    if requiresWipe and not supplied and not skipSupply and C.CareSupplies then
        local fetched,why=C.CareSupplies.fetch(p,b,sq,'wipe',function()
            return C.nativeToilet(kind,p,b,automatic,true,obj,sq)
        end)
        if fetched then return true,why end
    end
    if requiresWipe and not supplied then
        local md=b:getModData()
        local t=getTimestampMs and getTimestampMs() or 0
        if md and t>(tonumber(md.TDDUPCompatWipeWarnAt) or 0) then
            md.TDDUPCompatWipeWarnAt=t+120000
            C.msg(p,'Spouse needs toilet paper or a usable wipe item; using toilet without wiping')
            C.trace('WIPE WARNING: no accessible Nature\'s Call wipe supplies')
        end
    end
    -- P15: even within range, a character that is still coming to a stop must
    -- pass the same navigation settle gate. NaturesCall stopOnWalk otherwise
    -- cancels the action while the character is still finishing a path.
    if not closeToSquare(b,useSquare,0.85) or C.call(b,"isPlayerMoving")==true then
        if C.CareNavigation and C.CareNavigation.requestToilet then
            return C.CareNavigation.requestToilet(kind,p,b,useSquare,automatic)
        end
        return false,"Spouse must stop at the front of the toilet"
    end
    local started,why=C.startNative("Nature's Call: toilet "..tostring(kind),p,b,function()
        nc.State.ensurePlayerData(b)
        local wipe=wiping and wiping.findFirstWipeItem and wiping.findFirstWipeItem(b) or nil
        local wipeId=wipe and wipe.getID and wipe:getID() or nil
        local relief=NaturesCallEmptyAction:new(b,actionKind,nc.ActionCore.TargetType.Toilet,sq,
            wipeId~=nil,false,nil,false,wipeId)
        if wipeId then C.trace('NATURE WIPE: native auto-wipe enabled for real item '..tostring(wipeId)) end
        -- P15 singleplayer-only success marker. Only an actually successful
        -- native :complete() may queue flushing, never an aborted/stopped action.
        if relief and type(relief.complete)=="function" then
            local sourceComplete=relief.complete
            relief.complete=function(self,...)
                local result=sourceComplete(self,...)
                self.TDDUPCompatReliefSucceeded=(result==true)
                return result
            end
        end
        return relief
    end,{care=true,auto=automatic})
    if started and C.active and C.active.kind=="native" then
        local a=C.active
        a.onNativeComplete=function(previous)
            if not previous.action or previous.action.TDDUPCompatReliefSucceeded~=true then
                C.trace("TOILET FLUSH SKIPPED: relief completion not confirmed")
                return false
            end
            local wr=nc.WorldRelief
            if not wr or type(wr.canFlushToilet)~="function" or wr.canFlushToilet(sq)~=true then
                C.trace("TOILET FLUSH SKIPPED: no usable flush water")
                return false
            end
            if not NaturesCallFlushToiletAction then
                pcall(require,"NaturesCall/TimedActions/NC_FlushToiletAction")
            end
            if not NaturesCallFlushToiletAction then
                C.trace("TOILET FLUSH SKIPPED: native flush action unavailable")
                return false
            end
            return C.queueNativeFollowup(previous,"Nature's Call: flush toilet",function()
                return NaturesCallFlushToiletAction:new(b,sq)
            end)
        end
        C.trace("TOILET RELIEF QUEUED: flush will follow confirmed successful completion if water is available")
    end
    return started,why
end

local function findSink(b)
    return around(b,C.Config.CareRadius or 2,function(o,sq)
        if not o or not o.hasWater then return false end
        local sink= NaturesCall and NaturesCall.ToiletUtils and NaturesCall.ToiletUtils.isSinkObject
        if sink then local ok,result=pcall(sink,o);if ok and result then return true end end
        local sprite=o.getSprite and o:getSprite() or nil
        local name=sprite and sprite.getName and sprite:getName() or ""
        local display=o.getName and o:getName() or ""
        local word=string.lower(tostring(name or "").." "..tostring(display or ""))
        return word:find("sink",1,true)~=nil or word:find("basin",1,true)~=nil
    end)
end

function C.nativeBrushTeeth(p,b,automatic)
    if not C.hasMod("LifestyleHobbies") then return false,"Lifestyle not installed" end
    if not LSBrushTeeth then pcall(require, "TimedActions/LSBrushTeeth") end
    if not LSBrushTeeth or type(LSBrushTeeth.new)~="function" then return false,"Lifestyle toothbrush action unavailable" end
    local sink,sq=findSink(b)
    if not sink or not closeToSquare(b,sq,1.6) or not C.call(sink,"hasWater") then
        return false,"Spouse needs to be beside a working sink"
    end
    local inv=b:getInventory()
    if not inv then return false,"Spouse inventory missing" end
    local brush=inv:FindAndReturn("Toothbrush")
    local paste=inv:FindAndReturn("Toothpaste")
    if not brush or not paste then return false,"Give spouse toothbrush and toothpaste" end
    if not brush.getWorldStaticItem or not paste.getWorldStaticItem or not brush:getWorldStaticItem() or not paste:getWorldStaticItem() then
        return false,"Toothbrush/toothpaste hand models missing" end
    local md=b:getModData()
    local last=tonumber(md.lastBrushTeeth) or 0
    local age=b.getHoursSurvived and b:getHoursSurvived() or 0
    if last>0 and age-last<6 then return false,"Lifestyle six-hour brushing cooldown" end
    return C.startNative("Lifestyle: brush teeth",p,b,function()
        return LSBrushTeeth:new(b,sink,sink,{Toothbrush=brush,Toothpaste=paste},nil,500)
    end,{care=true,auto=automatic})
end

function C.nativeShower(p,b,automatic)
    if not C.hasMod("TakeABathAndShowerNew") then return false,"TABAS not installed" end
    if not C.Config.ExperimentalTABASShower then return false,"TABAS shower disabled for inactive spouse (animation locks risk); opt in via 00_Core.lua only for isolated tests" end
    local okIso, tabasIso=pcall(require,"TABAS_Iso")
    local okWater, waterReader=pcall(require,"TABAS_WaterReader")
    if not TABAS_TakeShower then pcall(require,"TimedActions/TABAS_TakeShower") end
    if not okIso or not okWater or not tabasIso or not waterReader or not TABAS_TakeShower then
        return false,"TABAS shower runtime unavailable"
    end
    local obj,sq=around(b,C.Config.CareRadius or 2,function(o)
        return tabasIso.isShowerObject(o,false)
    end)
    if not obj or not sq then return false,"No nearby supported shower" end
    -- TABAS showers require the actor ON their actual shower tile; walking and
    -- NPC outfit re-equipping are intentionally not emulated in P2.
    if not closeToSquare(b,sq,0.85) or sq:canStand()==false then
        return false,"Move spouse onto the shower tile first"
    end
    if obj:getModData().using then return false,"Shower is occupied" end
    local amount=waterReader.getWaterAmount(obj)
    local required=SandboxVars and SandboxVars.TakeABathAndShower and
       tonumber(SandboxVars.TakeABathAndShower.ShowerConsumeWater) or 1
    if not tonumber(amount) or amount<required then return false,"Not enough shower water" end
    local facing=tabasIso.getObjectFacing(obj)
    if not facing then return false,"Shower direction missing" end
    return C.startNative("TABAS: shower",p,b,function()
        return TABAS_TakeShower:new(b,obj,sq,facing,{}, {},0,false,false,false)
    end,{care=true,auto=automatic})
end

C.CareNotAvailable={
  Bathtub="TABAS bath needs enter/stance/wash/exit session; not enabled in P2",
  Shower="TABAS shower experimental; opt-in and must already stand on shower tile",
  Movement="No bathroom pathfinding or movement-lock takeover in P2",
}
