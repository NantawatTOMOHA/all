-- TDDUP Compat P3: safe, optional CoolSit/TTRP ambient pose while on Stay.
-- No upstream files altered. This intentionally does NOT call CoolSit.startAnchor
-- (it always targets getSpecificPlayer(0) and owns per-frame position corrections).
-- Only TDDUP's movement lane is borrowed; no continuous setX/setY, teleport, or sleep.
require "TDDUPCompat/00_Core"
local C = TDDUPCompat
C.__P7LoadedModules = C.__P7LoadedModules or {}
if C.__P7LoadedModules["60_CoolSitStay"] then return end
C.__P7LoadedModules["60_CoolSitStay"] = true
C.AmbientRest = C.AmbientRest or {}
local R = C.AmbientRest
R.active = nil
R._lastSpouse = nil
R._staySince = 0
R._retryAfter = 0
R._tick = 0
R._lastReason = "not_started"
R._lastEligibilityReason = "not_checked"
R._lastScanSummary = "not_scanned"
R._lastEligibilityLogAt = 0
R._lastEligibilityPrinted = nil
R._lastBlockLogAt = 0
R._lastBlockReason = nil
R._lastHoldMode = nil
R._clockSource = "unknown"
R._attemptCount = 0
local OWNER = "compat-coolsit-stay"

local function safe(fn, fallback)
    local ok, a = pcall(fn)
    if ok then return a end
    return fallback
end
local function now()
    -- P7 always advances even if a particular game build lacks getTimestampMs.
    local ms = safe(function()
        return getTimestampMs and tonumber(getTimestampMs())
    end)
    if ms and ms > 0 then R._clockSource = "getTimestampMs"; return math.floor(ms) end
    local seconds = safe(function()
        return getTimestamp and tonumber(getTimestamp())
    end)
    if seconds and seconds > 0 then R._clockSource = "getTimestamp"; return math.floor(seconds * 1000) end
    local osTime = safe(function()
        return os and os.time and tonumber(os.time())
    end)
    if osTime and osTime > 0 then R._clockSource = "os.time"; return math.floor(osTime * 1000) end
    R._clockSource = "tick-fallback"
    return R._tick * 33 -- monotonic tick fallback for rare missing global clock APIs
end
local function sqBuilding(sq)
    if not sq then return nil end
    local b = safe(function() return sq:getBuilding() end)
    if b then return b end
    return safe(function() local room=sq:getRoom(); return room and room:getBuilding() end)
end
-- TDDUP Farm P1 exposes two stationary intents. Its wheel's "Stay Here"
-- dispatches commandGuardPosition, not commandStay. Both must be recognized.
-- We do not clear either order or override the combat guard's state.
local function holdMode(b)
    if not b then return nil end
    local md=safe(function() return b:getModData() end)
    if not md then return nil end
    if md.TDDUPPassiveOrderSuspended == true or md.wolfCompanionRelaxActive == true then return nil end
    local state=TDDUPCompanionCore and TDDUPCompanionCore.state
    if state and state.npc and state.npc ~= b then return nil end
    if state and (state.directControlActive == true or state.passiveOrderSuspended == true) then return nil end
    if md.wolfCompanionStayMode == true and md.wolfCompanionGuardPositionActive ~= true then return "stay" end
    local isGuard = md.wolfCompanionGuardPositionActive == true
        or tostring(md.wolfCompanionCommand or "") == "guardposition"
    if isGuard and C.Config.CoolSitAcceptGuardPosition ~= false then return "guardposition" end
    return nil
end
local function isStay(b)
    return holdMode(b) ~= nil
end
local function holdFlags(b)
    local md=b and safe(function() return b:getModData() end) or nil
    if not md then return "md=missing" end
    return "md.stay="..tostring(md.wolfCompanionStayMode)
       .." md.guard="..tostring(md.wolfCompanionGuardPositionActive)
       .." md.command="..tostring(md.wolfCompanionCommand)
       .." lastExplicit="..tostring(md.TDDUPCommandUiLastExplicitOrder)
       .." roamFollow="..tostring(md.roamFollow ~= nil)
       .." coreOwner="..tostring(TDDUPCompanionCore and TDDUPCompanionCore.state and TDDUPCompanionCore.state.householdTaskName)
end
local function available(p,b)
    if not C.isSP() then return false,"singleplayer only" end
    if not C.hasMod("CoolSit") then return false,"CoolSit mod missing" end
    if not C.hasMod("TTRPPosesB42") then return false,"TTRP Poses mod missing" end
    local CS=CoolSit
    if not CS or not CS.bestSpot or not CS.localToWorld or not CS.playPose then return false,"CoolSit API unavailable" end
    if not p or not b or p==b then return false,"bonded spouse unavailable" end
    if C.active then return false,"another compatibility action active" end
    if not isStay(b) then return false,"not holding position ("..holdFlags(b)..")" end
    if safe(function() return b:isDead() end,true) then return false,"spouse dead" end
    if safe(function() return b:getVehicle() end) then return false,"spouse in vehicle" end
    if safe(function() return b:isAsleep() end,false) then return false,"spouse sleeping" end
    if not R.active and safe(function() return b:isPerformingAnAction() end,false) then return false,"spouse busy" end
    if math.abs(p:getZ()-b:getZ())>0.1 then return false,"different floors" end
    local dx,dy=p:getX()-b:getX(),p:getY()-b:getY()
    if dx*dx+dy*dy>26*26 then return false,"too far from controlled player" end
    local sq=safe(function() return b:getCurrentSquare() end)
    if not sq or not sqBuilding(sq) then return false,"spouse must be indoors" end
    local state=TDDUPCompanionCore and TDDUPCompanionCore.state
    if state and ((state.householdTaskActive==true and state.householdTaskName~=OWNER)
        or state.partnerCareTaskActive==true or state.survivalSelfCareActive==true) then
        return false,"another household or survival task owns spouse" end
    if TDDUPHousehold and TDDUPHousehold.state and TDDUPHousehold.state.active==true then return false,"TDDUP household task active" end
    if C.CareNavigation and C.CareNavigation.active then return false,"spouse going to toilet" end
    local P=TDDUPCompanionCore and TDDUPCompanionCore.Private
    local z=P and P.findNearestZombie and safe(function() return P.findNearestZombie(b,7) end)
    if z then return false,"zombie near spouse" end
    return true,"eligible holding="..tostring(holdMode(b))
end
local function categorise(object,pose)
    local CS=CoolSit
    local label=tostring(safe(function() return CS.objectKey(object) end, "")):lower()
    local p=tostring(pose or ""):lower()
    -- A toilet or basin is not a place to lean/rest. Exclude these before
    -- inheriting any general wall/lean preset from CoolSit.
    if label:find("toilet",1,true) or label:find("lavatory",1,true)
       or label:find("washbasin",1,true) or label:find("sink",1,true) then return nil end
    if NaturesCall and NaturesCall.ToiletUtils and NaturesCall.ToiletUtils.isToiletObject then
        local ok,isToilet=pcall(NaturesCall.ToiletUtils.isToiletObject,object)
        if ok and isToilet then return nil end
    end
    local bed=CS.isBed and safe(function() return CS.isBed(object) end,false)
    if bed then
        if not C.Config.CoolSitAllowBed then return nil end
        return 3
    end
    if label:find("couch",1,true) or label:find("sofa",1,true) then return 0 end
    if label:find("chair",1,true) or label:find("stool",1,true) or label:find("bench",1,true) then return 0.5 end
    if p:find("sit",1,true) or p:find("crossedlegs",1,true) then return 1 end
    if p:find("lean",1,true) then return 2 end
    if p:find("lying",1,true) or p:find("lounge",1,true) then return C.Config.CoolSitAllowBed and 3 or nil end
    return nil -- no invented resting effect for unrelated prop/standing emotes
end
local dirs={{1,0},{-1,0},{0,1},{0,-1}}
local function approachSquare(object,x,y,z,building)
    local cell=getCell()
    if not cell then return nil end
    local candidate=cell:getGridSquare(math.floor(x),math.floor(y),z)
    if candidate and sqBuilding(candidate)==building and safe(function() return candidate:canStand() end,false) then
        return x,y,z
    end
    local objsq=object:getSquare()
    local best,dist=nil,1e9
    if not objsq then return nil end
    for _,d in ipairs(dirs) do
        local sq=cell:getGridSquare(objsq:getX()+d[1],objsq:getY()+d[2],z)
        if sq and sqBuilding(sq)==building and safe(function() return sq:canStand() end,false) then
            -- Only a genuine cardinal doorway/adjacent approach: no walking through walls.
            local visible = not AdjacentFreeTileFinder or safe(function()
                return AdjacentFreeTileFinder.isTileOrAdjacent(objsq,sq)
            end,false)
            if visible then
                local tx,ty=sq:getX()+0.5,sq:getY()+0.5
                local ds=(tx-x)^2+(ty-y)^2
                if ds<dist then best={tx,ty,z};dist=ds end
            end
        end
    end
    if best and dist <= 2.25 then return best[1],best[2],best[3] end
    return nil
end
local function findSpot(b)
    local CS=CoolSit
    local cell=getCell()
    local from=safe(function() return b:getCurrentSquare() end)
    local building=sqBuilding(from)
    if not cell or not from or not building then return nil end
    local cx,cy,cz=math.floor(b:getX()),math.floor(b:getY()),math.floor(b:getZ())
    local radius=math.max(1,math.min(9,tonumber(C.Config.CoolSitRadius) or 6))
    local best=nil
    local stats={squares=0, anchorables=0, presets=0, restPoses=0, floorOK=0, approaches=0}
    for dx=-radius,radius do
        for dy=-radius,radius do
            if dx*dx+dy*dy <= radius*radius then
                local sq=cell:getGridSquare(cx+dx,cy+dy,cz)
                if sq and sqBuilding(sq)==building then
                    stats.squares=stats.squares+1
                    local objects=safe(function() return sq:getObjects() end)
                    if objects then
                        for i=0,objects:size()-1 do
                            local obj=objects:get(i)
                            if obj and safe(function() return CS.isAnchorable(obj) end,false) then
                                stats.anchorables=stats.anchorables+1
                                local pose,preset=safe(function()
                                    local pp,pr=CS.bestSpot(obj,b)
                                    return {pp,pr}
                                end)
                                if pose then
                                    -- safe() returns the packed table (not multiple return values)
                                    preset=pose[2];pose=pose[1]
                                end
                                if pose and preset then stats.presets=stats.presets+1 end
                                if pose and preset and (preset.provider==nil or preset.provider=="ttrp") then
                                    local penalty=categorise(obj,pose)
                                    if penalty then
                                        stats.restPoses=stats.restPoses+1
                                        local loc=safe(function() return {CS.localToWorld(obj,preset,b)} end)
                                        local x,y,z=loc and loc[1],loc and loc[2],loc and loc[3]
                                        -- same-floor only; no airborne furniture anchors
                                        if x and math.floor(z or -1)==cz and math.abs(tonumber(preset.up) or 0)<0.05 then
                                            stats.floorOK=stats.floorOK+1
                                            local tx,ty,tz=approachSquare(obj,x,y,cz,building)
                                            if tx then
                                                stats.approaches=stats.approaches+1
                                                local dist=(x-b:getX())^2+(y-b:getY())^2
                                                local priority=math.sqrt(dist)+penalty
                                                if not best or priority < best.priority then
                                                    local key=tostring(safe(function() return CS.objectKey(obj) end,"furniture"))
                                                    local lower=key:lower()
                                                    best={object=obj,pose=pose,preset=preset,
                                                        x=x,y=y,z=cz, tx=tx,ty=ty,tz=tz,
                                                        priority=priority, label=key,
                                                        isCouch=(lower:find("couch",1,true)~=nil or lower:find("sofa",1,true)~=nil),
                                                        sourceKey=tostring(preset.sourceKey or key)}
                                                end
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    R._lastScanSummary=string.format("scanned=%d anchorable=%d preset=%d restPose=%d floorOK=%d approach=%d selected=%s",
        stats.squares,stats.anchorables,stats.presets,stats.restPoses,stats.floorOK,stats.approaches,
        best and (best.label..":"..tostring(best.pose)) or "none")
    return best
end
local function releaseOwnership(b,onlyIfOwned)
    local state=TDDUPCompanionCore and TDDUPCompanionCore.state
    if state and state.householdTaskName == OWNER then
        state.householdTaskActive=false
        state.householdTaskNpc=nil
        state.householdTaskName=nil
        return true
    end
    return not onlyIfOwned
end
function R.stop(reason)
    local a=R.active
    if not a then return end
    if a.spot and a.spot.isCouch then
        C.trace("COUCH EXIT: "..tostring(reason or "done").."; "..holdFlags(a.spouse))
    end
    R.active=nil
    R._lastReason=tostring(reason or "done")
    local b=a.spouse
    -- Never unset another module's active movement ownership or clear its queue.
    local ours=releaseOwnership(b,true)
    if b then
        if a.poseStarted and CoolSit and CoolSit.stopPose then
            pcall(function()
                local value=b:getVariableString("TTRPEmote")
                if value==a.pose or value=="" or value==nil then CoolSit.stopPose(b) end
            end)
        end
        if a.resting and CoolSit and CoolSit.setResting then
            pcall(function() CoolSit.setResting(b,false) end)
        end
        if ours then
            local P=TDDUPCompanionCore and TDDUPCompanionCore.Private
            if P and P.clearAIControls then pcall(function() P.clearAIControls(b) end) end
            if b.setAutoWalk then pcall(function() b:setAutoWalk(false) end) end
            if a.stage=="walk" and ISTimedActionQueue and ISTimedActionQueue.clear then
                pcall(function() ISTimedActionQueue.clear(b) end)
            end
            pcall(function() b:setBlockMovement(isStay(b)) end)
        end
    end
    R._retryAfter=now()+math.max(10000,tonumber(C.Config.CoolSitRetryMs) or 45000)
    C.warn("CoolSit Stay ended: "..R._lastReason)
end
-- P9: a *temporary* care priority. Do not rewrite Stay/Guard flags.
-- When care completes we re-scan from the spouse's new location, so the
-- closest valid chair, couch or wall wins (not necessarily the old spot).
function R.pauseForCare(reason,b)
    if b and R.active and R.active.spouse~=b then return false end
    R._careHold=true
    if R.active then R.stop(reason or "self care takes priority") end
    return true
end
function R.resumeAfterCare(b)
    if not b or not isStay(b) then
        R._careHold=false
        return false
    end
    R._careHold=false
    R._lastSpouse=b
    R._lastHoldMode=holdMode(b)
    R._staySince=now()-(tonumber(C.Config.CoolSitStayDelayMs) or 5000)
    R._retryAfter=now()+math.max(750,tonumber(C.Config.CareReturnDelayMs) or 1600)
    C.trace("RETURN TO NEAREST REST: order="..tostring(R._lastHoldMode)
        .." delay="..tostring(C.Config.CareReturnDelayMs).."ms")
    return true
end
local function startPose(a)
    local b=a.spouse
    if not b or not CoolSit or not a.spot.object or not a.spot.object:getSquare() then return false,"fixture missing" end
    local x,y=a.spot.x,a.spot.y
    local dx,dy=x-b:getX(),y-b:getY()
    local d=math.sqrt(dx*dx+dy*dy)
    local max=tonumber(C.Config.CoolSitAlignMax) or 0.45
    if a.spot.isCouch then
        -- P8: couches are often not standable. Pathfinding reaches the clear square
        -- in front, while the inherited preset's precise seating point sits INSIDE
        -- the couch tile. Unlike CoolSit's player-only anchor, this does not tick-snap.
        local limit=math.min(0.90,math.max(0.20,tonumber(C.Config.CoolSitCouchAlignMax) or 0.85))
        C.trace("COUCH ARRIVAL key="..tostring(a.spot.label)
            .." inheritedFrom="..tostring(a.spot.sourceKey)
            .." offset="..string.format("%.3f",d)
            .." autoAlign="..tostring(C.Config.CoolSitCouchAlignOnce))
        if d>limit then
            return false,"couch seat offset too large for one-time correction ("..string.format("%.2f",d).." tiles)"
        end
        if d>0.18 then
            if C.Config.CoolSitCouchAlignOnce ~= true then
                return false,"couch needs positional alignment; one-time couch alignment disabled"
            end
            local from=safe(function() return b:getCurrentSquare() end)
            local to=safe(function() return getCell():getGridSquare(math.floor(x),math.floor(y),math.floor(b:getZ())) end)
            if not from or not to or sqBuilding(from)~=sqBuilding(to) then
                return false,"couch seat is outside current building"
            end
            if not safe(function() return CoolSit.canOccupy(x,y,b:getZ()) end,false)
                or not safe(function() return CoolSit.spotReachable(a.spot.object,x,y,b,from) end,false) then
                return false,"couch seat obstructed; one-time alignment rejected"
            end
            -- A single position assignment, no on-tick chasing, no z adjustment.
            local moved,err=pcall(function()
                b:setX(x)
                b:setY(y)
                if b.setCurrentSquareFromPosition then b:setCurrentSquareFromPosition() end
            end)
            if not moved then return false,"couch alignment error: "..tostring(err) end
            C.trace("COUCH ALIGNED ONCE: "..tostring(a.spot.label).." offset="..string.format("%.3f",d))
        end
    else
        if d>0.90 and not (C.Config.CoolSitAlignOnce and d<=max) then return false,"seat too far from safe approach ("..string.format("%.2f",d).." tiles)" end
        -- P7 non-couch behavior is unchanged.
        if d>0.18 and C.Config.CoolSitAlignOnce and d<=max then
            if not safe(function() return CoolSit.canOccupy(x,y,b:getZ()) end,false) then return false,"blocked preset" end
            pcall(function() b:setX(x); b:setY(y) end)
        end
    end
    local P=TDDUPCompanionCore and TDDUPCompanionCore.Private
    if P and P.clearAIControls then pcall(function() P.clearAIControls(b) end) end
    -- Clear only the route we own, *after* reaching its arrival tolerance.
    if ISTimedActionQueue and ISTimedActionQueue.clear then
        pcall(function() ISTimedActionQueue.clear(b) end)
    end
    pcall(function() b:setAutoWalk(false); b:setBlockMovement(true) end)
    local facing=safe(function() return {CoolSit.lookPoint(a.spot.object,a.spot.preset,x,y,b)} end)
    local lx,ly=facing and facing[1],facing and facing[2]
    if lx then pcall(function() b:faceLocationF(lx,ly) end) end
    local played=safe(function() return CoolSit.playPose(b,a.pose,"ttrp") end,false)
    if not played then return false,"TTRP pose rejected" end
    a.poseStarted=true
    a.stage="pose"
    a.startedAt=now()
    if CoolSit.grantsResting and safe(function() return CoolSit.grantsResting() end,false) then
        pcall(function() CoolSit.setResting(b,true) end)
        a.resting=true
    end
    C.warn("CoolSit Stay posing "..tostring(a.pose).." on "..a.spot.label)
    return true
end
function R.begin(p,b)
    p=p or C.getControl()
    b=b or (p and C.getPartner(p))
    if R.active then return false,"Already resting" end
    local eligible,why=available(p,b)
    if not eligible then return false,why end
    C.warn("CoolSit attempt: "..holdFlags(b).." mode="..tostring(holdMode(b)))
    local spot=findSpot(b)
    if not spot then return false,"No calibrated reachable sit/lean furniture: "..tostring(R._lastScanSummary) end
    local core=TDDUPCompanionCore
    local S=core and core.state
    local P=core and core.Private
    if not S or not P or type(P.tryPathToLocation)~="function" then return false,"TDDUP navigation unavailable" end
    S.householdTaskActive=true
    S.householdTaskNpc=b
    S.householdTaskName=OWNER
    local a={spouse=b,spot=spot,pose=spot.pose,stage="walk",startedAt=now(),
        lastX=b:getX(),lastY=b:getY(),lastProgressAt=now()}
    R.active=a
    pcall(function() b:setBlockMovement(false) end)
    local dx,dy=b:getX()-spot.tx,b:getY()-spot.ty
    if dx*dx+dy*dy < 0.3*0.3 then
        local ok,why=startPose(a)
        if not ok then R.stop(why);return false,why end
    else
        local ok=safe(function() return P.tryPathToLocation(b,spot.tx,spot.ty,spot.tz,false,false) end,false)
        if not ok then R.stop("navigation rejected");return false,"TDDUP rejected path" end
        C.warn("CoolSit Stay approaching "..spot.label)
    end
    R._retryAfter=now()+math.max(10000,tonumber(C.Config.CoolSitRetryMs) or 45000)
    return true
end
function R.diagnose(p,b)
    local ok,reason=available(p,b)
    if not ok then return "Unavailable: "..tostring(reason).."; scan="..tostring(R._lastScanSummary) end
    local spot=findSpot(b)
    if not spot then return "Eligible, but no usable CoolSit preset: "..tostring(R._lastScanSummary) end
    return "Eligible ("..tostring(holdMode(b)).."): "..tostring(spot.label).." ("..tostring(spot.pose).."), auto="..tostring(C.Config.AutoCoolSitStay)
end
-- Automatic trigger follows the stationary *order*, not momentary action eligibility.
-- Brief interruptions (timed-action activity, cooldowns, household priorities) must
-- not erase the Stay timer or the spouse will never reach the five-second delay.
local function update()
    local a=R.active
    local p=C.getControl()
    local b=p and C.getPartner(p)
    if a then
        if b~=a.spouse then R.stop("bonded spouse changed");return end
        local S=TDDUPCompanionCore and TDDUPCompanionCore.state
        if not S or S.householdTaskName~=OWNER or not S.householdTaskActive then
            R.stop("another movement owner");return
        end
        local eligible,reason=available(p,b)
        if not eligible then R.stop(reason);return end
        if not a.spot.object or not a.spot.object:getSquare() then R.stop("fixture removed");return end
        if a.stage=="walk" then
            local t=now()
            if t-a.startedAt > (tonumber(C.Config.CoolSitMaxPathMs) or 22000) then R.stop("path timeout");return end
            local dx,dy=b:getX()-a.spot.tx,b:getY()-a.spot.ty
            if dx*dx+dy*dy <= 0.60*0.60 then
                local ok,why=startPose(a)
                if not ok then R.stop(why) end
            else
                local progress=(b:getX()-a.lastX)^2+(b:getY()-a.lastY)^2
                if progress>0.09 then a.lastX=b:getX();a.lastY=b:getY();a.lastProgressAt=t end
                if t-a.lastProgressAt>9000 then R.stop("stalled navigation") end
            end
        elseif a.stage=="pose" then
            local pose=safe(function() return b:getVariableString("TTRPEmote") end)
            if pose~=a.pose then R.stop("pose overridden or ended") end
        end
        return
    end
    if R._careHold then return end
    if not C.Config.AutoCoolSitStay or not b then
        R._lastSpouse=nil
        R._staySince=0
        R._lastHoldMode=nil
        return
    end
    local mode=holdMode(b)
    local t=now()
    if not mode then
        if R._lastSpouse then C.trace("AUTO DISARM: stationary order ended; "..holdFlags(b)) end
        R._lastSpouse=nil
        R._staySince=0
        R._lastHoldMode=nil
        R._lastBlockReason=nil
        return
    end
    -- Re-arm when actor changes or the stationary order is newly entered.
    if R._lastSpouse~=b then
        R._lastSpouse=b
        R._staySince=t
        R._lastHoldMode=mode
        R._lastBlockReason=nil
        C.trace("AUTO ARMED: mode="..tostring(mode).." delay="..tostring(C.Config.CoolSitStayDelayMs)
            .."ms clock="..tostring(R._clockSource).."; "..holdFlags(b))
    elseif R._lastHoldMode~=mode then
        R._lastHoldMode=mode
        R._staySince=t
        C.trace("AUTO ORDER CHANGED: "..tostring(mode).."; timer restarted")
    end
    if t - R._staySince < (tonumber(C.Config.CoolSitStayDelayMs) or 5000) then return end
    if t < R._retryAfter then return end
    local eligible,reason=available(p,b)
    R._lastEligibilityReason=tostring(reason or "unknown")
    if not eligible then
        -- Keep the armed timer while a temporary actor/task condition blocks seating.
        if reason~=R._lastBlockReason or t-R._lastBlockLogAt>20000 then
            C.trace("AUTO BLOCKED: "..tostring(reason).."; "..holdFlags(b))
            R._lastBlockReason=reason
            R._lastBlockLogAt=t
        end
        return
    end
    R._attemptCount=R._attemptCount+1
    C.trace("AUTO ATTEMPT #"..tostring(R._attemptCount).." mode="..tostring(mode)
        .." clock="..tostring(R._clockSource))
    local ok,why=R.begin(p,b)
    if not ok then
        R._lastReason=tostring(why or "no location")
        R._retryAfter=t+(tonumber(C.Config.CoolSitRetryMs) or 45000)
        C.trace("AUTO REFUSED: "..R._lastReason.."; scan="..tostring(R._lastScanSummary))
    else
        C.trace("AUTO STARTED: "..tostring(R.active and R.active.stage or "unknown"))
    end
end
if Events.OnTick then Events.OnTick.Add(function()
    R._tick=R._tick+1
    if R._tick%12~=0 then return end -- light cadence, actual furniture scan at most once/45s
    local ok,err=pcall(update)
    if not ok then
        C.warn("CoolSit Stay tick: "..tostring(err))
        R.stop("error")
    end
end) end
if Events.OnGameStart then Events.OnGameStart.Add(function()
    R.active=nil;R._lastSpouse=nil;R._staySince=0;R._retryAfter=0;R._careHold=false
    C.trace("Stay adapter started; auto="..tostring(C.Config.AutoCoolSitStay)
        .." CoolSit="..tostring(C.hasMod("CoolSit")).." TTRP="..tostring(C.hasMod("TTRPPosesB42"))
        .." clock="..tostring(R._clockSource))
end) end
