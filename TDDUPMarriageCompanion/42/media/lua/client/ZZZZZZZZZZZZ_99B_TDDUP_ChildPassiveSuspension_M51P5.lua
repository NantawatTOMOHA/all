TDDUPChildPassiveSuspension = TDDUPChildPassiveSuspension or {}
local C=TDDUPChildPassiveSuspension
C.VERSION="HF67G3M51P5-child-household-passive-suspend"
C.suspended=C.suspended==true
local TAG="[TDDUP ChildPassive M51P5]"
local function log(s) print(TAG.." "..tostring(s)) end
local function safe(label,fn,fallback) local ok,a,b,c=pcall(fn); if ok then return a,b,c end; log("safe fail "..tostring(label)..": "..tostring(a)); return fallback end
local function num(v,d) if type(v)=="number" then return v end; if v==nil then return d end; local ok,n=pcall(function() return tonumber(tostring(v)) end); return ok and n or d end
local function md(a) return a and a.getModData and safe("getModData",function() return a:getModData() end,nil) or nil end
local function resolveChild()
    local L=rawget(_G,"TDDUPChildLocomotion")
    if L and type(L.ResolveChild)=="function" then local a,s=safe("locomotion child",function() return L.ResolveChild() end,nil); if a then return a,s end end
    local H=rawget(_G,"TDDUPChildHousehold")
    if H and type(H.ResolveChild)=="function" then local a,s=safe("household child",function() return H.ResolveChild() end,nil); if a then return a,s end end
    return nil,"child_not_found"
end
local function worldHours() local gt=getGameTime and safe("getGameTime",function() return getGameTime() end,nil) or nil; return gt and gt.getWorldAgeHours and num(safe("worldHours",function() return gt:getWorldAgeHours() end,0),0) or 0 end
local function recordOf(a) local m=md(a); return m and (m.WolfBondChildhood or m.WolfBondChildRecord) or nil end
local function copyNeeds(t) local o={}; if type(t)=="table" then for k,v in pairs(t) do local ty=type(v); if ty=="number" or ty=="string" or ty=="boolean" then o[k]=v end end end; return o end
local function readNative(a,key)
    local P=TDDUPCompanionCore and TDDUPCompanionCore.Private or nil
    if P and type(P.readNativeSurvivalNeed01)=="function" then return safe("read "..key,function() local v=P.readNativeSurvivalNeed01(a,key); return v~=nil and num(v,0)*100 or nil end,nil) end
end
local function writeNative(a,key,v)
    local P=TDDUPCompanionCore and TDDUPCompanionCore.Private or nil
    if v~=nil and P and type(P.writeNativeSurvivalNeedPercent)=="function" then pcall(function() P.writeNativeSurvivalNeedPercent(a,key,num(v,0)) end) end
end
local function clearMovement(a,reason)
    local L=rawget(_G,"TDDUPChildLocomotion")
    if L and type(L.SuspendForActivity)=="function" then pcall(function() L.SuspendForActivity(reason or "passive_order_suspend") end) end
    if ISTimedActionQueue and ISTimedActionQueue.clear then pcall(function() ISTimedActionQueue.clear(a) end) end
    local f=rawget(_G,"TDDUPChildInputClear"); if type(f)=="function" then pcall(f,a) end
    pcall(function() if a.setAutoWalk then a:setAutoWalk(false) end; if a.setRunning then a:setRunning(false) end; if a.setSprinting then a:setSprinting(false) end; if a.setMoving then a:setMoving(false) end; if a.setBlockMovement then a:setBlockMovement(true) end end)
end
function C.IsSuspended(a) a=a or select(1,resolveChild()); local m=md(a); return C.suspended==true or (m and m.TDDUPChildPassiveSuspended==true) or false end
function C.Suspend(reason)
    local child,source=resolveChild(); if not child then return false,"child_not_found" end; if C.IsSuspended(child) then return true,"already_suspended" end
    local H=rawget(_G,"TDDUPChildHousehold")
    if H and type(H.SyncNeeds)=="function" then pcall(function() H.SyncNeeds(child,"passive_suspend_snapshot") end) end
    local m=md(child); if not m then return false,"child_moddata_missing" end
    local rec=recordOf(child); local snap={active=true,version=C.VERSION,reason=tostring(reason or "spouse_passive_suspend"),source=tostring(source),followMode=tostring(m.TDDUPHF67G3FollowMode or "spouse"),profileNeeds=copyNeeds(rec and rec.needs or nil),native_hunger=readNative(child,"hunger"),native_thirst=readNative(child,"thirst"),native_fatigue=readNative(child,"fatigue"),suspendedAtWorldHours=worldHours()}
    m.TDDUPChildPassiveSnapshot=snap; m.TDDUPChildPassiveSuspended=true; m.TDDUPChildPassiveReason=snap.reason; C.suspended=true
    if H and H.state and H.state.active==true and type(H.CancelActivity)=="function" then pcall(function() H.CancelActivity("passive_order_suspend") end) end
    local S=rawget(_G,"TDDUPChildSafety"); if S then S.active=false; S.lastReason="passive_order_suspend" end
    m.TDDUPChildSafetyEscapeActive=nil; m.TDDUPChildSafetyEscapeReason=nil
    clearMovement(child,"passive_order_suspend")
    log("SUSPEND source="..tostring(source).." followMode="..tostring(snap.followMode).." reason="..tostring(snap.reason)); return true,"suspended"
end
local function restoreNeeds(child,snap)
    local rec=recordOf(child); if rec then rec.needs=rec.needs or {}; for k,v in pairs(snap.profileNeeds or {}) do rec.needs[k]=v end; rec.needs.TDDUPChildLastHouseholdHour=worldHours() end
    writeNative(child,"hunger",snap.native_hunger); writeNative(child,"thirst",snap.native_thirst); writeNative(child,"fatigue",snap.native_fatigue)
end
local function rehydrate(child)
    local result="unavailable"; pcall(function()
        local p=getSpecificPlayer and getSpecificPlayer(0) or (getPlayer and getPlayer() or nil)
        local R=WolfCompanion and WolfCompanion.VisibilityRepair or nil
        if R and type(R.rehydrateInPlacePreserveOrder)=="function" then local ok,why=R.rehydrateInPlacePreserveOrder(child,p,"child-passive-wake"); result=tostring(ok)..":"..tostring(why)
        elseif R and type(R.refreshVisibleOnly)=="function" then local ok,why=R.refreshVisibleOnly(child,p,"child-passive-wake-fallback"); result="fallback:"..tostring(ok)..":"..tostring(why) end
    end); return result
end
function C.Wake(reason)
    local child,source=resolveChild(); if not child then C.suspended=false; return false,"child_not_found" end
    local m=md(child); local snap=m and m.TDDUPChildPassiveSnapshot or {}; restoreNeeds(child,snap)
    if m then m.TDDUPChildPassiveSuspended=false; m.TDDUPChildPassiveReason=nil; if type(m.TDDUPChildPassiveSnapshot)=="table" then m.TDDUPChildPassiveSnapshot.active=false; m.TDDUPChildPassiveSnapshot.wakeReason=tostring(reason or "wake") end end
    C.suspended=false; local vis=rehydrate(child); local mode=tostring(snap.followMode or (m and m.TDDUPHF67G3FollowMode) or "spouse")
    pcall(function() if child.setBlockMovement then child:setBlockMovement(mode=="stay") end end)
    local L=rawget(_G,"TDDUPChildLocomotion"); if L and type(L.ResumeAfterActivity)=="function" then pcall(function() L.ResumeAfterActivity("passive_order_wake") end) end; if mode~="stay" and L and type(L.Pulse)=="function" then pcall(function() L.Pulse("passive_order_wake") end) end
    log("WAKE source="..tostring(source).." followMode="..mode.." reason="..tostring(reason or "wake").." visibility="..tostring(vis)); return true,"woke"
end
function C.RehydrateSuspended() local child=select(1,resolveChild()); local m=md(child); if child and m and m.TDDUPChildPassiveSuspended==true then C.suspended=true; clearMovement(child,"passive_order_rehydrate"); return true end; return false end
TDDUPChildPassive_IsSuspended=function(a) return C.IsSuspended(a) end
TDDUPChildPassive_Suspend=function(r) return C.Suspend(r) end
TDDUPChildPassive_Wake=function(r) return C.Wake(r) end
TDDUPChildPassive_Rehydrate=function() return C.RehydrateSuspended() end
TDDUP_ChildPassive_Status=function() local child,source=resolveChild(); local m=md(child); local snap=m and m.TDDUPChildPassiveSnapshot or nil; log("STATUS source="..tostring(source).." suspended="..tostring(C.IsSuspended(child)).." followMode="..tostring(m and m.TDDUPHF67G3FollowMode or "nil").." snapshotActive="..tostring(type(snap)=="table" and snap.active==true)); return snap end
log("loaded version="..C.VERSION.." owner=spouse_passive_household_anchor needsSnapshot=true pathingSuspended=true safetyScansSuspended=true lifecycleAgeContinues=true")
