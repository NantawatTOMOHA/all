-- TDDUP HF67G3I Child Household Needs
-- Live child inventory, age-scaled carrying/food portions, native survival needs,
-- hygiene/clothing care, and safe kid Relax activities.
-- No combat ownership. No teleport. No risky sitting/lying states.

pcall(require, "ISUI/ISContextMenu")
pcall(require, "Vehicles/TimedActions/ISPathFindAction")
pcall(require, "TimedActions/ISBaseTimedAction")
pcall(require, "TimedActions/ISReadABook")
pcall(require, "TimedActions/ISEatFoodAction")
pcall(require, "TimedActions/ISWashYourself")
pcall(require, "TimedActions/ISWashClothing")
pcall(require, "WolfBondChildhood/WBC_Needs")
pcall(require, "WolfBondChildhood/WBC_Education")

TDDUPChildHousehold = TDDUPChildHousehold or {}
local H = TDDUPChildHousehold
H.VERSION = "0.1.1-hf67g3k1-java-number-safe"
H.state = H.state or {
    active = false,
    activity = nil,
    startedTick = 0,
    emptyQueueSince = nil,
    relaxEnabled = false,
    lastOutcome = "none",
    lastReason = "none",
    lastChild = nil,
}
H.tick = tonumber(H.tick) or 0

H.CARRY_BY_AGE = {
    [3]=3,[4]=3,[5]=4,[6]=4,[7]=5,[8]=5,[9]=6,[10]=6,[11]=7,[12]=8,
    [13]=8,[14]=9,[15]=10,[16]=10,[17]=11,[18]=12,
}
H.CALORIE_SCALE_BY_AGE = {
    [3]=0.45,[4]=0.47,[5]=0.50,[6]=0.53,[7]=0.56,[8]=0.60,[9]=0.64,
    [10]=0.68,[11]=0.72,[12]=0.76,[13]=0.80,[14]=0.84,[15]=0.88,
    [16]=0.92,[17]=0.96,[18]=1.00,
}

local function safe(label, fn, fallback)
    local ok,a,b,c = pcall(fn)
    if ok then
        if a == nil then return fallback,b,c end
        return a,b,c
    end
    return fallback
end


-- B42/Kahlua Java-number safety: java.lang.Double cannot always be passed
-- directly to Lua tonumber(). Convert through tostring() and protect both steps.
local function num(value, fallback)
    if value == nil then return fallback end
    if type(value) == "number" then return value end
    local okText, text = pcall(tostring, value)
    if not okText or text == nil then return fallback end
    local okNum, n = pcall(tonumber, text)
    if okNum and n ~= nil then return n end
    return fallback
end

local function md(actor)
    if not actor or not actor.getModData then return nil end
    return safe("getModData", function() return actor:getModData() end, nil)
end

local function isChild(actor)
    local m=md(actor)
    return m and (
        m.WolfBondFamilyRole=="child" or m.familyRole=="child"
        or m.WolfBondChildActor==true or m.WolfBondDescendant==true
        or m.WolfBondP35JPartyStyleChild==true
        or m.WolfBondChildID~=nil or m.WolfBondChildId~=nil
        or m.TDDUPHF67GAutoChild==true
    ) or false
end

function H.ResolveChild()
    if H.state.lastChild and isChild(H.state.lastChild) then return H.state.lastChild,"cached" end
    if TDDUPMorph and type(TDDUPMorph.GetLastActor)=="function" then
        local a=safe("TDDUPMorph.GetLastActor",function() return TDDUPMorph.GetLastActor() end,nil)
        if isChild(a) then H.state.lastChild=a; return a,"GrowthMorph.lastActor" end
    end
    local C=WolfBondChildhood or {}
    local a=C.P35JPartyStyleChildCreatorAdoptionProbe and C.P35JPartyStyleChildCreatorAdoptionProbe.lastActor or nil
    if isChild(a) then H.state.lastChild=a; return a,"P35J.lastActor" end
    local D=C.P35DChildIsoPlayerLaneShellRetirement
    a=D and D.activeChildActor or nil
    if isChild(a) then H.state.lastChild=a; return a,"P35D.activeChildActor" end
    return nil,"child_not_found"
end

local function getRecord(child)
    local m=md(child)
    if not m then return nil end
    return m.WolfBondChildhood or m.WolfBondChildRecord
end

local function age(child)
    local r=getRecord(child) or {}
    local a=num(r.ageYears or r.debugAgeYears or (md(child) or {}).TDDUPGrowthMorphDebugAge,3)
    if WolfBondChildhood and WolfBondChildhood.AgeStages and WolfBondChildhood.AgeStages.GetAgeFromRecord then
        a=num(safe("AgeStages.GetAgeFromRecord",function() return WolfBondChildhood.AgeStages.GetAgeFromRecord(r) end,a),a)
    end
    return math.max(3,math.min(18,math.floor(a))),r
end

local function nameOf(child)
    if not child then return "Child" end
    if child.getDescriptor then
        local d=safe("descriptor",function() return child:getDescriptor() end,nil)
        if d then
            local f=d.getForename and safe("forename",function() return d:getForename() end,"") or ""
            local s=d.getSurname and safe("surname",function() return d:getSurname() end,"") or ""
            local n=tostring(f or "")
            if tostring(s or "")~="" then n=n.." "..tostring(s) end
            if n~="" then return n end
        end
    end
    return "Child"
end

local function queueSize(child)
    if not child or not ISTimedActionQueue or not ISTimedActionQueue.getTimedActionQueue then return -1 end
    local q=safe("getTimedActionQueue",function() return ISTimedActionQueue.getTimedActionQueue(child) end,nil)
    if not q then return -1 end
    if q.queue and type(q.queue)=="table" then return #q.queue end
    return -1
end

local function carryCapForAge(a) return H.CARRY_BY_AGE[a] or 12 end
local function calorieScaleForAge(a) return H.CALORIE_SCALE_BY_AGE[a] or 1 end

function H.ApplyCarryCapacity(child)
    child=child or select(1,H.ResolveChild())
    if not child then return false,"child_not_found" end
    local a=age(child)
    local cap=carryCapForAge(a)
    safe("setMaxWeightBase",function() if child.setMaxWeightBase then child:setMaxWeightBase(cap) end return true end,false)
    safe("setMaxWeight",function() if child.setMaxWeight then child:setMaxWeight(cap) end return true end,false)
    local m=md(child)
    if m then
        m.TDDUPChildCarryCapacity=cap
        m.TDDUPChildCarryCapacityAge=a
        m.TDDUPChildCarryCapacityVersion=H.VERSION
    end
    return true,cap
end

local function nativeNeed(child,need)
    local P=TDDUPCompanionCore and TDDUPCompanionCore.Private or nil
    if P and type(P.readNativeSurvivalNeed01)=="function" then
        local v=safe("readNativeSurvivalNeed01",function() return P.readNativeSurvivalNeed01(child,need) end,nil)
        local nv=num(v,nil); if nv then return math.max(0,math.min(100,nv*100)) end
    end
    local stats=child and child.getStats and safe("getStats",function() return child:getStats() end,nil) or nil
    if not stats then return nil end
    local fn=need=="hunger" and "getHunger" or need=="thirst" and "getThirst" or need=="fatigue" and "getFatigue" or nil
    if fn and stats[fn] then
        local v=num(safe(fn,function() return stats[fn](stats) end,nil),nil)
        if v then return math.max(0,math.min(100,v*100)) end
    end
    return nil
end

local function hygieneState(child)
    local body=false
    local clothes={}
    if TDDUPHousehold and TDDUPHousehold.bodyNeedsWash then
        body=safe("BodyNeedsWash",function() return TDDUPHousehold.bodyNeedsWash(child) end,false)==true
    end
    if TDDUPHousehold and TDDUPHousehold.dirtyClothingList then
        clothes=safe("DirtyClothingList",function() return TDDUPHousehold.dirtyClothingList(child,8) end,{}) or {}
    end
    return body,clothes
end

local function worldHours()
    local gt=getGameTime and safe("getGameTime",getGameTime,nil) or nil
    return gt and gt.getWorldAgeHours and num(safe("worldAgeHours",function() return gt:getWorldAgeHours() end,0),0) or 0
end

function H.SyncNeeds(child,reason)
    child=child or select(1,H.ResolveChild())
    if not child then return false,"child_not_found" end
    local a,r=age(child)
    if type(r)~="table" then return false,"record_missing" end
    local N=WolfBondChildhood and WolfBondChildhood.Needs or nil
    local needs=N and N.Ensure and N.Ensure(r) or (r.needs or {})
    r.needs=needs

    local now=worldHours()
    local last=num(needs.TDDUPChildLastHouseholdHour,now)
    local elapsed=math.max(0,math.min(1,now-last))
    if N and N.Advance and elapsed>0 then
        safe("Needs.Advance",function() N.Advance(r,elapsed,{reason="child_household_tick"}) return true end,false)
    end
    needs.TDDUPChildLastHouseholdHour=now

    local h=nativeNeed(child,"hunger")
    local t=nativeNeed(child,"thirst")
    local f=nativeNeed(child,"fatigue")
    if h~=nil then needs.hunger=h end
    if t~=nil then needs.thirst=t end
    if f~=nil then needs.fatigue=f end

    local bodyDirty,dirtyClothes=hygieneState(child)
    if bodyDirty then needs.hygiene=math.min(num(needs.hygiene,65),40) end
    if #dirtyClothes>0 then needs.hygiene=math.min(num(needs.hygiene,65),math.max(15,55-#dirtyClothes*5)) end

    H.ApplyCarryCapacity(child)
    local m=md(child)
    if m then
        m.TDDUPChildNeedsSnapshot={
            version=H.VERSION,age=a,hunger=needs.hunger,thirst=needs.thirst,fatigue=needs.fatigue,
            hygiene=needs.hygiene,boredom=needs.boredom,comfort=needs.comfort,
            bodyNeedsWash=bodyDirty,dirtyClothing=#dirtyClothes,
            calorieScale=calorieScaleForAge(a),carryCapacity=carryCapForAge(a),
            source="native_HTF_plus_WBC_profile",reason=tostring(reason or "sync")
        }
    end
    return true,m and m.TDDUPChildNeedsSnapshot or needs
end

local function markActive(child,kind)
    local m=md(child)
    if m then
        m.TDDUPChildActivityActive=true
        m.TDDUPChildActivityKind=tostring(kind)
        m.TDDUPChildActivityStartedTick=H.tick
    end
    H.state.active=true
    H.state.activity=tostring(kind)
    H.state.startedTick=H.tick
    H.state.emptyQueueSince=nil
    H.state.lastOutcome="active"
    H.state.lastReason="queued"
    if TDDUPChildLocomotion and TDDUPChildLocomotion.SuspendForActivity then
        safe("SuspendForActivity",function() return TDDUPChildLocomotion.SuspendForActivity(kind) end,false)
    elseif ISTimedActionQueue then
        safe("clear queue",function() ISTimedActionQueue.clear(child) return true end,false)
        if TDDUPChildLocomotion then TDDUPChildLocomotion._lease=nil end
    end
end

function H.FinishActivity(child,outcome,reason)
    child=child or select(1,H.ResolveChild())
    local m=md(child)
    if m then
        m.TDDUPChildActivityActive=false
        m.TDDUPChildActivityKind=nil
        m.TDDUPChildActivityLastOutcome=tostring(outcome or "finished")
        m.TDDUPChildActivityLastReason=tostring(reason or "none")
    end
    H.state.active=false
    H.state.activity=nil
    H.state.emptyQueueSince=nil
    H.state.lastOutcome=tostring(outcome or "finished")
    H.state.lastReason=tostring(reason or "none")
    if TDDUPChildLocomotion and TDDUPChildLocomotion.ResumeAfterActivity then
        safe("ResumeAfterActivity",function() return TDDUPChildLocomotion.ResumeAfterActivity(reason) end,false)
    end
    H.SyncNeeds(child,"activity_finished:"..tostring(reason))
    return true
end

local function applyProfileDelta(child,deltas,reason)
    local r=getRecord(child)
    local N=WolfBondChildhood and WolfBondChildhood.Needs or nil
    if r and N and N.ApplyDelta then safe("Needs.ApplyDelta",function() N.ApplyDelta(r,deltas,reason) return true end,false) end
end

local function recordEducation(child,id,amount)
    local r=getRecord(child)
    local E=WolfBondChildhood and WolfBondChildhood.Education or nil
    if r and E and E.RecordActivity then
        return safe("Education.RecordActivity",function() return E.RecordActivity(r,id,amount or 1,"child_household") end,nil)
    end
    return nil
end

TDDUPChildHouseholdAction = ISBaseTimedAction and ISBaseTimedAction:derive("TDDUPChildHouseholdAction") or nil
if TDDUPChildHouseholdAction then
    function TDDUPChildHouseholdAction:isValid()
        return self.character ~= nil and (md(self.character) or {}).TDDUPChildActivityActive == true
    end
    function TDDUPChildHouseholdAction:update()
        if self.target and self.character then
            if self.character.faceThisObjectAlt then safe("face alt",function() self.character:faceThisObjectAlt(self.target) return true end,false)
            elseif self.character.faceThisObject then safe("face",function() self.character:faceThisObject(self.target) return true end,false) end
        end
    end
    function TDDUPChildHouseholdAction:start()
        if self.mediaObject then
            local d=safe("getDeviceData",function() return self.mediaObject:getDeviceData() end,nil)
            if d then
                local before=d.getIsTurnedOn and safe("getIsTurnedOn",function() return d:getIsTurnedOn() end,false) or false
                self.mediaOwnedPower=before~=true
                if before~=true and d.setIsTurnedOn then safe("setIsTurnedOn",function() d:setIsTurnedOn(true) return true end,false) end
                if d.TriggerPlayerListening then safe("TriggerPlayerListening",function() d:TriggerPlayerListening(true) return true end,false) end
                if d.updateSimple then safe("updateSimple",function() d:updateSimple() return true end,false) end
            end
        end
    end
    function TDDUPChildHouseholdAction:stop()
        if self.mediaObject and self.mediaOwnedPower==true then
            local d=safe("getDeviceData stop",function() return self.mediaObject:getDeviceData() end,nil)
            if d and d.setIsTurnedOn then safe("media off",function() d:setIsTurnedOn(false) return true end,false) end
        end
        H.FinishActivity(self.character,"interrupted",self.kind or "activity_stop")
        ISBaseTimedAction.stop(self)
    end
    function TDDUPChildHouseholdAction:complete()
        if self.mediaObject and self.mediaOwnedPower==true then
            local d=safe("getDeviceData complete",function() return self.mediaObject:getDeviceData() end,nil)
            if d and d.setIsTurnedOn then safe("media off",function() d:setIsTurnedOn(false) return true end,false) end
        end
        if self.needDelta then applyProfileDelta(self.character,self.needDelta,"child_activity_"..tostring(self.kind)) end
        if self.educationId then recordEducation(self.character,self.educationId,1) end
        H.FinishActivity(self.character,"completed",self.kind)
        return true
    end
    function TDDUPChildHouseholdAction:new(character,kind,duration,spec)
        local o=ISBaseTimedAction.new(self,character)
        spec=spec or {}
        o.character=character; o.kind=kind; o.target=spec.target; o.mediaObject=spec.mediaObject
        o.needDelta=spec.needDelta; o.educationId=spec.educationId
        o.stopOnWalk=true; o.stopOnRun=true; o.stopOnAim=false
        o.maxTime=math.max(30,math.floor(num(duration,300))); o.forceProgressBar=true; o.ignoreHandsWounds=true
        return o
    end
end

TDDUPChildDrinkAction = ISBaseTimedAction and ISBaseTimedAction:derive("TDDUPChildDrinkAction") or nil
if TDDUPChildDrinkAction then
    function TDDUPChildDrinkAction:isValid()
        if not self.character or not self.sink then return false end
        if self.sink.getFluidAmount then return num(safe("fluid",function() return self.sink:getFluidAmount() end,0),0)>0 end
        return true
    end
    function TDDUPChildDrinkAction:update()
        if self.character and self.sink and self.character.faceThisObjectAlt then safe("face sink",function() self.character:faceThisObjectAlt(self.sink) return true end,false) end
    end
    function TDDUPChildDrinkAction:start()
        if CharacterActionAnims and CharacterActionAnims.Drink then self:setActionAnim(CharacterActionAnims.Drink) else self:setActionAnim("Drink") end
        self:setOverrideHandModels(nil,nil)
    end
    function TDDUPChildDrinkAction:complete()
        local stats=self.character and self.character.getStats and safe("stats",function() return self.character:getStats() end,nil) or nil
        if stats and CharacterStat and CharacterStat.THIRST and stats.remove then
            safe("remove thirst",function() stats:remove(CharacterStat.THIRST,0.25) return true end,false)
        elseif stats and stats.setThirst then
            safe("set thirst",function() stats:setThirst(math.max(0,(stats:getThirst() or 0)-0.25)) return true end,false)
        end
        if self.sink and self.sink.useFluid then safe("useFluid",function() self.sink:useFluid(1) return true end,false) end
        applyProfileDelta(self.character,{thirst=-25},"child_drink")
        H.FinishActivity(self.character,"completed","drink")
        return true
    end
    function TDDUPChildDrinkAction:stop()
        H.FinishActivity(self.character,"interrupted","drink_stop")
        ISBaseTimedAction.stop(self)
    end
    function TDDUPChildDrinkAction:new(character,sink)
        local o=ISBaseTimedAction.new(self,character); o.character=character; o.sink=sink
        o.stopOnWalk=true; o.stopOnRun=true; o.stopOnAim=false; o.maxTime=110; o.forceProgressBar=true; return o
    end
end

local function queuePath(child,x,y,z)
    if not ISTimedActionQueue or not ISPathFindAction or not ISPathFindAction.pathToLocationF then return false,"path_action_missing" end
    local action=safe("pathToLocationF",function() return ISPathFindAction:pathToLocationF(child,x,y,z or 0) end,nil)
    if not action then return false,"path_action_create_failed" end
    ISTimedActionQueue.add(action); return true,"queued"
end

local function finishTail(child,kind,spec)
    if not TDDUPChildHouseholdAction then return false end
    ISTimedActionQueue.add(TDDUPChildHouseholdAction:new(child,kind,30,spec or {})); return true
end

local function invItems(child)
    local out={}; local inv=child and child.getInventory and safe("inventory",function() return child:getInventory() end,nil) or nil
    local items=inv and inv.getItems and safe("items",function() return inv:getItems() end,nil) or nil
    local n=items and items.size and num(safe("size",function() return items:size() end,0),0) or 0
    for i=0,n-1 do local item=safe("get",function() return items:get(i) end,nil); if item then out[#out+1]=item end end
    return out
end

local function itemText(item)
    local parts={}
    for _,fn in ipairs({"getDisplayName","getName","getFullType","getType","getCategory"}) do
        if item and item[fn] then local v=safe(fn,function() return item[fn](item) end,nil); if v then parts[#parts+1]=tostring(v) end end
    end
    return string.lower(table.concat(parts," "))
end

local function matureItem(item)
    local s=itemText(item)
    for _,word in ipairs({"lingerie","thong","corset","fetish","bdsm","bondage","erotic","porn","sexy","adult only","nude"}) do
        if s:find(word,1,true) then return true end
    end
    return false
end

local function bestFood(child)
    local best,bestScore=nil,-1
    for _,item in ipairs(invItems(child)) do
        if matureItem(item)~=true then
            local food=(instanceof and safe("instanceof Food",function() return instanceof(item,"Food") end,false)==true)
                or item.getHungerChange~=nil
            if food then
                local rotten=item.isRotten and safe("isRotten",function() return item:isRotten() end,false)==true
                local bad=item.isBurnt and safe("isBurnt",function() return item:isBurnt() end,false)==true
                if not rotten and not bad then
                    local hc=item.getHungerChange and num(safe("getHungerChange",function() return item:getHungerChange() end,0),0) or 0
                    local score=math.abs(hc or 0)
                    if score>bestScore then best,bestScore=item,score end
                end
            end
        end
    end
    return best
end

local function readingItem(child)
    local a=age(child)
    local best=nil
    for _,item in ipairs(invItems(child)) do
        local text=itemText(item)
        if matureItem(item)~=true then
            local literature=(instanceof and safe("instanceof Literature",function() return instanceof(item,"Literature") end,false)==true)
                or text:find("book",1,true) or text:find("comic",1,true) or text:find("magazine",1,true)
            if literature then
                local childFriendly=text:find("comic",1,true) or text:find("book",1,true) or text:find("magazine",1,true)
                if a>=9 or childFriendly then best=item; break end
            end
        end
    end
    return best
end

local function mediaAsset(child,kind)
    local HHC=TDDUPHousehold
    if not HHC or type(HHC.findDeviceTarget)~="function" then return nil,"household_device_api_missing" end
    local asset=safe("findDeviceTarget",function() return HHC.findDeviceTarget(child,kind,12) end,nil)
    return asset,asset and "ok" or "device_not_found"
end

local function startGenericAtAsset(child,kind,asset,duration,spec)
    if not child or not asset then return false,"missing_child_or_asset" end
    markActive(child,kind)
    ISTimedActionQueue.clear(child)
    local sq=asset.targetSquare or asset.objectSquare
    if sq then
        local x=(sq.getX and sq:getX() or child:getX())+0.5
        local y=(sq.getY and sq:getY() or child:getY())+0.5
        local z=sq.getZ and sq:getZ() or child:getZ()
        queuePath(child,x,y,z)
    end
    spec=spec or {}; spec.target=asset.object or spec.target
    ISTimedActionQueue.add(TDDUPChildHouseholdAction:new(child,kind,duration,spec))
    return true,"queued"
end

function H.StartActivity(kind)
    local child=select(1,H.ResolveChild())
    if not child then return false,"child_not_found" end
    if H.state.active then return false,"activity_busy:"..tostring(H.state.activity) end
    kind=string.lower(tostring(kind or ""))
    local a,r=age(child)
    H.SyncNeeds(child,"activity_preflight")

    if kind=="eat" then
        local food=bestFood(child); if not food then return false,"no_safe_food_in_child_inventory" end
        if not ISEatFoodAction then return false,"ISEatFoodAction_missing" end
        markActive(child,"eat"); ISTimedActionQueue.clear(child)
        local hunger=nativeNeed(child,"hunger") or num((r.needs or {}).hunger,50)
        local portion=math.max(0.20,math.min(1.0,calorieScaleForAge(a)*math.max(0.65,hunger/55)))
        local action=ISEatFoodAction:new(child,food,portion); ISTimedActionQueue.add(action)
        finishTail(child,"eat",{needDelta={hunger=-math.max(15,45*portion)}})
        return true,"eat_portion="..string.format("%.2f",portion)
    elseif kind=="drink" then
        local target=TDDUPHousehold and TDDUPHousehold.findWaterTarget and safe("FindWater",function() return TDDUPHousehold.findWaterTarget(child,16) end,nil) or nil
        if not target or not TDDUPChildDrinkAction then return false,"no_water_target_or_action" end
        markActive(child,"drink"); ISTimedActionQueue.clear(child); queuePath(child,target.x,target.y,target.z)
        ISTimedActionQueue.add(TDDUPChildDrinkAction:new(child,target.object)); return true,"drink_from_water_source"
    elseif kind=="wash" or kind=="wash_clothes" then
        local target=TDDUPHousehold and TDDUPHousehold.findWaterTarget and safe("FindWater",function() return TDDUPHousehold.findWaterTarget(child,16) end,nil) or nil
        if not target then return false,"no_water_target" end
        local body,dirty=hygieneState(child)
        if kind=="wash" and not body then return false,"body_clean" end
        if kind=="wash_clothes" and #dirty==0 then return false,"clothes_clean" end
        markActive(child,kind); ISTimedActionQueue.clear(child); queuePath(child,target.x,target.y,target.z)
        if kind=="wash" and ISWashYourself then ISTimedActionQueue.add(ISWashYourself:new(child,target.object)) end
        if kind=="wash_clothes" and ISWashClothing then
            for _,entry in ipairs(dirty) do
                ISTimedActionQueue.add(ISWashClothing:new(child,target.object,entry.item,entry.bloodAmount or 0,entry.dirtAmount or 0,false))
            end
        end
        finishTail(child,kind,{needDelta={hygiene=60}}); return true,"wash_queued"
    elseif kind=="read" then
        local book=readingItem(child); if not book then return false,"no_child_safe_literature_in_inventory" end
        if not ISReadABook then return false,"ISReadABook_missing" end
        markActive(child,"read"); ISTimedActionQueue.clear(child)
        local duration=a<=8 and 420 or a<=12 and 600 or 780
        local action=ISReadABook:new(child,book,duration); action.maxTime=duration; ISTimedActionQueue.add(action)
        local edu=a<=8 and "picture_book" or a<=12 and "beginner_reading" or nil
        finishTail(child,"read",{needDelta={boredom=-22,comfort=8},educationId=edu})
        return true,"reading"
    elseif kind=="tv" or kind=="radio" then
        local asset,why=mediaAsset(child,kind); if not asset then return false,why end
        return startGenericAtAsset(child,kind,asset,420,{mediaObject=asset.object,needDelta={boredom=-18,comfort=6}})
    elseif kind=="rest" then
        -- Child rest no longer depends on the removed spouse Relax target scanner.
        markActive(child,"rest"); ISTimedActionQueue.clear(child); ISTimedActionQueue.add(TDDUPChildHouseholdAction:new(child,"rest",360,{needDelta={fatigue=-18,comfort=10}})); return true,"rest_in_place"
    elseif kind=="draw" then
        if a>12 then return false,"age_outside_drawing_band" end
        markActive(child,"draw"); ISTimedActionQueue.clear(child); ISTimedActionQueue.add(TDDUPChildHouseholdAction:new(child,"draw",360,{needDelta={boredom=-20,comfort=10},educationId="drawing"})); return true,"drawing"
    elseif kind=="chores" then
        if a<6 or a>17 then return false,"age_outside_chores_band" end
        markActive(child,"chores"); ISTimedActionQueue.clear(child); ISTimedActionQueue.add(TDDUPChildHouseholdAction:new(child,"chores",420,{needDelta={boredom=-8},educationId="simple_chores"})); return true,"simple_chores"
    elseif kind=="sort" then
        if a<9 or a>17 then return false,"age_outside_sorting_band" end
        markActive(child,"sort"); ISTimedActionQueue.clear(child); ISTimedActionQueue.add(TDDUPChildHouseholdAction:new(child,"sort",420,{needDelta={boredom=-8},educationId="safehouse_sorting"})); return true,"safehouse_sorting"
    end
    return false,"unknown_activity:"..kind
end

function H.DecideRelax()
    if H.state.relaxEnabled~=true or H.state.active then return false,"not_ready" end
    local child=select(1,H.ResolveChild()); if not child then return false,"child_not_found" end
    local ok,s=H.SyncNeeds(child,"relax_decision"); if not ok then return false,s end
    local body,dirty=hygieneState(child)
    if num(s.thirst,0)>=42 then return H.StartActivity("drink") end
    if num(s.hunger,0)>=42 then return H.StartActivity("eat") end
    if body then return H.StartActivity("wash") end
    if #dirty>0 and num(s.hygiene,100)<60 then return H.StartActivity("wash_clothes") end
    if num(s.fatigue,0)>=62 then return H.StartActivity("rest") end
    if num(s.boredom,0)>=42 then
        local a=age(child)
        if readingItem(child) then return H.StartActivity("read") end
        if a<=12 then return H.StartActivity("draw") end
        local tv=mediaAsset(child,"tv"); if tv then return H.StartActivity("tv") end
        local radio=mediaAsset(child,"radio"); if radio then return H.StartActivity("radio") end
        if a>=9 then return H.StartActivity("sort") end
        if a>=6 then return H.StartActivity("chores") end
    end
    return true,"no_need_hold_with_family"
end

function H.OpenInventory(playerNum)
    local child=select(1,H.ResolveChild()); if not child then return false,"child_not_found" end
    if not TDDUPCompanionCore or type(TDDUPCompanionCore.OpenChildInventory)~="function" then return false,"family_inventory_api_missing" end
    return TDDUPCompanionCore.OpenChildInventory(playerNum or 0,child)
end

function H.DressFromInventory()
    local child=select(1,H.ResolveChild()); if not child then return false,"child_not_found" end
    local worn=0; local skipped=0
    for _,item in ipairs(invItems(child)) do
        local clothing=(instanceof and safe("instanceof Clothing",function() return instanceof(item,"Clothing") end,false)==true)
            or item.getBodyLocation~=nil
        if clothing and matureItem(item)~=true then
            local loc=item.getBodyLocation and safe("bodyLocation",function() return item:getBodyLocation() end,nil) or nil
            if loc and tostring(loc)~="" then
                safe("setWornItem",function() child:setWornItem(loc,item) return true end,false); worn=worn+1
            end
        elseif clothing then skipped=skipped+1 end
    end
    if worn>0 then
        local r=getRecord(child); r.childOutfit=r.childOutfit or {}; r.childOutfit.playerManaged=true; r.childOutfit.playerManagedVersion=H.VERSION
        local m=md(child); if m then m.WolfBondChildOutfitPlayerManaged=true; m.WolfBondChildOutfitApplied=true end
        safe("resetModel",function() if child.resetModel then child:resetModel() end return true end,false)
        print("[TDDUPChildHousehold] player-managed outfit applied worn="..tostring(worn).." blockedMature="..tostring(skipped))
        return true,"worn="..tostring(worn)
    end
    return false,"no_safe_clothing_in_inventory"
end

local function threatActive(child)
    local Hub=WolfBond and WolfBond.FamilyStateHub or nil
    if Hub and type(Hub.GetSnapshot)=="function" then
        local snap=safe("FamilyStateHub.GetSnapshot",function() return Hub.GetSnapshot() end,nil)
        if snap and snap.situation and snap.situation.breachDanger==true then return true,"family_breach" end
    end
    local P=TDDUPCompanionCore and TDDUPCompanionCore.Private or nil
    if P and type(P.findNearestZombie)=="function" then
        local z,d=safe("findNearestZombie",function() return P.findNearestZombie(child,6) end,nil)
        if z and num(d,999)<=6 then return true,"zombie_near_child" end
    end
    return false,"safe"
end

function H.CancelActivity(reason)
    local child=select(1,H.ResolveChild()); if not child then return false end
    if ISTimedActionQueue then safe("queue.clear",function() ISTimedActionQueue.clear(child) return true end,false) end
    return H.FinishActivity(child,"cancelled",reason or "cancelled")
end

function H.Status()
    local child,source=H.ResolveChild(); if not child then print("[TDDUPChildHousehold] STATUS child_missing"); return false end
    local ok,s=H.SyncNeeds(child,"status"); local a=age(child); local body,dirty=hygieneState(child)
    local cap=carryCapForAge(a); local weight=child.getInventoryWeight and num(safe("getInventoryWeight",function() return child:getInventoryWeight() end,0),0) or nil
    print("[TDDUPChildHousehold] STATUS"
        .." version="..H.VERSION.." child="..nameOf(child).." source="..tostring(source)
        .." age="..tostring(a).." hunger="..string.format("%.1f",num(s.hunger,0))
        .." thirst="..string.format("%.1f",num(s.thirst,0)).." fatigue="..string.format("%.1f",num(s.fatigue,0))
        .." hygiene="..string.format("%.1f",num(s.hygiene,0)).." boredom="..string.format("%.1f",num(s.boredom,0))
        .." bodyNeedsWash="..tostring(body).." dirtyClothing="..tostring(#dirty)
        .." calorieScale="..tostring(calorieScaleForAge(a)).." carry="..tostring(weight).."/"..tostring(cap)
        .." relax="..tostring(H.state.relaxEnabled).." activity="..tostring(H.state.activity).." queue="..tostring(queueSize(child)))
    return true,s
end

function TDDUP_ChildInventory_Open() return H.OpenInventory(0) end
function TDDUP_ChildDressFromInventory() return H.DressFromInventory() end
function TDDUP_ChildNeeds_Status() return H.Status() end
function TDDUP_ChildActivity(kind) local ok,why=H.StartActivity(kind); print("[TDDUPChildHousehold] ACTIVITY kind="..tostring(kind).." ok="..tostring(ok).." result="..tostring(why)); return ok,why end
function TDDUP_ChildRelax_On() H.state.relaxEnabled=true; print("[TDDUPChildHousehold] Relax ON"); return H.DecideRelax() end
function TDDUP_ChildRelax_Off() H.state.relaxEnabled=false; if H.state.active then H.CancelActivity("relax_off") end; print("[TDDUPChildHousehold] Relax OFF"); return true end

local function contextMenu(playerNum,context,worldobjects,test)
    if test or not context or not context.addOption then return end
    local child=select(1,H.ResolveChild()); if not child then return end
    local player=getSpecificPlayer and safe("getSpecificPlayer",function() return getSpecificPlayer(playerNum or 0) end,nil) or nil
    if not player then return end
    local dx=(player:getX() or 0)-(child:getX() or 0); local dy=(player:getY() or 0)-(child:getY() or 0)
    if (dx*dx+dy*dy)>9 then return end
    local rootOpt=context:addOption("Child: "..nameOf(child),nil,nil)
    if not ISContextMenu or not ISContextMenu.getNew then return end
    local sub=ISContextMenu:getNew(context); context:addSubMenu(rootOpt,sub)
    sub:addOption("Open Inventory",nil,function() H.OpenInventory(playerNum) end)
    sub:addOption("Needs / Carry Status",nil,function() H.Status() end)
    sub:addOption("Dress From Inventory",nil,function() H.DressFromInventory() end)
    sub:addOption(H.state.relaxEnabled and "Relax: Turn Off" or "Relax: Turn On",nil,function() if H.state.relaxEnabled then TDDUP_ChildRelax_Off() else TDDUP_ChildRelax_On() end end)
    local act=sub:addOption("Activity",nil,nil); local aSub=ISContextMenu:getNew(sub); sub:addSubMenu(act,aSub)
    for _,entry in ipairs({
        {"Eat Carried Food","eat"},{"Drink Water","drink"},{"Wash Self","wash"},{"Wash Clothing","wash_clothes"},
        {"Read","read"},{"Watch TV","tv"},{"Listen to Radio","radio"},{"Quiet Rest","rest"},
        {"Draw","draw"},{"Simple Chores","chores"},{"Sort Supplies","sort"},
    }) do aSub:addOption(entry[1],nil,function() TDDUP_ChildActivity(entry[2]) end) end
end
-- HF67G3L.3: world-context surface consolidated by
-- ZZZZZZZZZZZZ_97C_TDDUP_UnifiedChildContextMenu.lua.
-- Household APIs remain authoritative; only this duplicate root is retired.

local function tenMinutes()
    if TDDUPChildPassive_IsSuspended and TDDUPChildPassive_IsSuspended() == true then return end
    local child=select(1,H.ResolveChild()); if child then H.SyncNeeds(child,"EveryTenMinutes") end
    if H.state.relaxEnabled and not H.state.active then H.DecideRelax() end
end
if Events and Events.EveryTenMinutes then Events.EveryTenMinutes.Add(tenMinutes) end

local function onTick()
    H.tick=H.tick+1
    if TDDUPChildPassive_IsSuspended and TDDUPChildPassive_IsSuspended() == true then return end
    if H.tick%15~=0 then return end
    local child=select(1,H.ResolveChild()); if not child then return end
    if H.state.active then
        local danger,why=threatActive(child)
        if danger then H.CancelActivity(why); return end
        local q=queueSize(child)
        if q==0 then
            H.state.emptyQueueSince=H.state.emptyQueueSince or H.tick
            if H.tick-H.state.emptyQueueSince>=30 then H.FinishActivity(child,"interrupted","queue_empty_watchdog") end
        else H.state.emptyQueueSince=nil end
    end
end
if Events and Events.OnTick then Events.OnTick.Add(onTick) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() local child=select(1,H.ResolveChild()); if child then H.SyncNeeds(child,"OnGameStart") end end) end

print("[TDDUPChildHousehold] loaded "..H.VERSION
    .." nativeHTF=true ageScaledCalories=true ageScaledCarry=true hygiene=true clothing=true"
    .." relaxActivities=eat,drink,wash,wash_clothes,read,tv,radio,rest,draw,chores,sort"
    .." combat=false teleport=false riskySitStates=false")
