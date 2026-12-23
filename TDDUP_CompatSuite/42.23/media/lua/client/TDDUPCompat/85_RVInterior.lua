-- P16.13 R2: optional PROJECT RV Interior 3.0 bridge (SP only).
-- Native RV hooks remain authoritative for room assignment and player return.
require "TDDUPCompat/00_Core"
local C = TDDUPCompat
C.__P7LoadedModules = C.__P7LoadedModules or {}
if C.__P7LoadedModules["85_RVInterior"] then return end
C.__P7LoadedModules["85_RVInterior"] = true
local B = { entry=nil, exit=nil, pending=nil, installed=false }
C.RVInterior = B
if C.Config.RVInteriorSpouse == nil then C.Config.RVInteriorSpouse = true end
local MOD = "PROJECTRVInterior42"
local function log(s) C.trace("RV INTERIOR: " .. tostring(s)) end
local function call(o,m,...) return C.call(o,m,...) end
local function invoke(o,m,...)
    if not o or not o[m] then return false end
    local ok,r=pcall(o[m],o,...)
    return ok and r~=false
end
local function enabled() return C.isSP() and C.Config.RVInteriorSpouse~=false and C.hasMod(MOD) end
local function controlled(p)
    if not p or p~=C.getControl() or call(p,"isDead") then return false end
    -- This bridge is for the single controlled TDDUP pair, not split-screen.
    if getNumActivePlayers and getNumActivePlayers()>1 then return false end
    return true
end
local function position(a)
    if not a then return nil end
    local x,y,z=call(a,"getX"),call(a,"getY"),call(a,"getZ")
    if type(x)~="number" or type(y)~="number" or type(z)~="number" then return nil end
    return {x=x,y=y,z=z}
end
local function near(a,b,r)
    return a and b and math.abs(a.z-b.z)<0.5 and (a.x-b.x)^2+(a.y-b.y)^2<=r*r
end
local function sameRoom(a,room,def)
    if not a or not room or not def or math.abs(a.z-(room.z or 0))>=0.5 then return false end
    local w,h=tonumber(def.roomWidth) or 2,tonumber(def.roomHeight) or 3
    return a.x>=math.min(room.x,room.x+w)-0.1 and a.x<math.max(room.x,room.x+w)+1
       and a.y>=math.min(room.y,room.y+h)-0.1 and a.y<math.max(room.y,room.y+h)+1
end
local function rvData() return ModData.getOrCreate("modPROJECTRVInterior") end
local function record(a,d)
    local md=call(a,"getModData")
    return md and md.projectRV_playerId and d.Players and d.Players[md.projectRV_playerId]
end
local function vehicleId(v)
    local md=call(v,"getModData")
    return md and md.projectRV_uniqueId and tostring(md.projectRV_uniqueId)
end
local function partner(p)
    local ok,b=pcall(C.getPartner,p)
    if not ok or not b or b==p or call(b,"isDead") or not position(b) then return nil end
    if not call(b,"getCurrentSquare") and not call(b,"getVehicle") then return nil end
    return b
end
local function ownedStop(module,field,actor,method,...)
    local m=C[module]
    if m and m.active and m.active[field]==actor and type(m[method])=="function" then
        pcall(m[method],...)
    end
end
local function prepare(b)
    if C.active and (C.active.a==b or C.active.b==b) then pcall(C.stop,"Interaction stopped",true) end
    ownedStop("FamilyLeisure","actor",b,"stop","RV transfer")
    ownedStop("Bedtime","spouse",b,"stop","RV transfer",true)
    ownedStop("CareNavigation","b",b,"stop","RV transfer",true,true)
    ownedStop("CareSupplies","b",b,"abort","RV transfer")
    ownedStop("CareCycle","b",b,"abort","RV transfer")
    ownedStop("AmbientRest","spouse",b,"stop","RV transfer")
    local v=call(b,"getVehicle")
    if v then
        if not invoke(v,"exit",b) or call(b,"getVehicle") then return false,"could not exit spouse seat" end
    end
    if ISTimedActionQueue and ISTimedActionQueue.clear then pcall(ISTimedActionQueue.clear,b) end
    local P=TDDUPCompanionCore and TDDUPCompanionCore.Private
    if P and P.clearAIControls then pcall(P.clearAIControls,b) end
    local path=call(b,"getPathFindBehavior2")
    invoke(path,"cancel"); invoke(path,"reset")
    invoke(b,"setAutoWalk",false)
    invoke(b,"setSitOnGround",false); invoke(b,"setSittingOnFurniture",false)
    invoke(b,"setBlockMovement",false)
    return true
end
local function squareAt(a)
    if not a then return nil end
    local cell=getCell and getCell()
    return cell and call(cell,"getGridSquare",math.floor(a.x),math.floor(a.y),math.floor(a.z))
end
local function free(s)
    if not s then return false end
    local ok,yes=pcall(function() return s:isFree(false) end)
    return ok and yes==true and not call(s,"getVehicleContainer")
end
local function landing(a,room,def,interior)
    -- Prefer an adjacent loaded walkable square, never another RV's room.
    local dirs={{1,0},{-1,0},{0,1},{0,-1},{1,1},{-1,1},{1,-1},{-1,-1},
                {2,0},{-2,0},{0,2},{0,-2},{3,0},{-3,0},{0,3},{0,-3}}
    for _,d in ipairs(dirs) do
        local q={x=math.floor(a.x)+d[1]+0.5,y=math.floor(a.y)+d[2]+0.5,z=a.z}
        if (not interior or sameRoom(q,room,def)) and free(squareAt(q)) then return q end
    end
    return nil
end
-- An inactive IsoPlayer is not streamed by the local player camera. Position
-- alone is insufficient: preserve its existing world membership and bind it
-- to a real destination square after the controlled player's chunk arrives.
local function member(list,b)
    if not list then return nil end
    return call(list,"contains",b)
end
local function squareMembers(sq) return call(sq,"getMovingObjects") end
local function describe(b)
    local a=position(b); local sq=call(b,"getCurrentSquare")
    local cell=getCell and getCell()
    return "pos="..(a and (a.x..","..a.y..","..a.z) or "nil")
      .." square="..(sq and (tostring(call(sq,"getX"))..","..tostring(call(sq,"getY"))..","..tostring(call(sq,"getZ"))) or "nil")
      .." squareMember="..tostring(member(squareMembers(sq),b))
      .." cellMember="..tostring(member(call(cell,"getObjectList"),b))
      .." dead="..tostring(call(b,"isDead"))
end
local function move(b,a)
    local ok,err=pcall(function()
        b:setX(a.x); b:setY(a.y); b:setZ(a.z)
        b:setLastX(a.x); b:setLastY(a.y); b:setLastZ(a.z)
    end)
    if not ok then log("coordinate transfer failed: "..tostring(err)); return false end
    -- Optional engine interpolation setters: only call when exposed.
    invoke(b,"setNx",a.x); invoke(b,"setNy",a.y)
    invoke(b,"setLx",a.x); invoke(b,"setLy",a.y); invoke(b,"setLz",a.z)
    return near(position(b),a,0.75)==true
end
local function bindWorld(a,q)
    local b=a.b; local dest=squareAt(q)
    if not dest then return false end
    local old=call(b,"getCurrentSquare")
    if not move(b,q) then return false end
    -- Let native square bookkeeping run first; check rather than assume it worked.
    invoke(b,"setCurrentSquareFromPosition")
    if call(b,"getCurrentSquare")~=dest then invoke(b,"setCurrent",dest) end
    if call(b,"getCurrentSquare")~=dest then
        log("R2 destination square binding rejected: "..describe(b)); return false
    end
    -- Only touch membership for this exact bonded actor, never any local player.
    local list=squareMembers(dest)
    if not list then return false end
    if member(list,b)==false then invoke(list,"add",b) end
    if member(list,b)~=true then return false end
    if old and old~=dest then
        local previous=squareMembers(old)
        if member(previous,b)==true then invoke(previous,"remove",b) end
    end
    if a.sourceSquare and a.sourceSquare~=dest and a.sourceSquare~=old then
        local previous=squareMembers(a.sourceSquare)
        if member(previous,b)==true then invoke(previous,"remove",b) end
    end
    local cell=getCell and getCell()
    -- Restore only memberships observed before the transition. Do not register a
    -- new player slot or construct a duplicate spouse. Use the cell add queue
    -- if the native world lists expose it and the original actor was removed.
    if a.wasWorldMember then
        local objects=call(cell,"getObjectList")
        local remove=call(cell,"getRemoveList")
        if member(remove,b)==true then invoke(remove,"remove",b) end
        if member(objects,b)==false then
            local add=call(cell,"getAddList")
            if member(add,b)==false then invoke(add,"add",b) end
            if member(add,b)~=true and member(objects,b)~=true then
                log("R2 cell add queue unavailable: "..describe(b)); return false
            end
        end
    end
    return true
end
local function follow(b,p)
    if WolfCompanion and type(WolfCompanion.commandFollow)=="function" then
        local ok,result=pcall(WolfCompanion.commandFollow,b,p)
        if ok and result~=false then return true end
    end
    log("Follow command unavailable/rejected; verify spouse order")
    return false
end
local function mirror(b,p,d,room,id,kind)
    local md=call(b,"getModData"); local pmd=call(p,"getModData")
    if not md or not pmd then return false end
    d.Players=d.Players or {}
    local pid=md.projectRV_playerId
    if not pid or pid==pmd.projectRV_playerId or (d.Players[pid] and d.Players[pid].ActualRoom) then
        pid=nil
        for i=1,32 do
            local candidate=tostring(ZombRand(1,99999999))
            if candidate~=pmd.projectRV_playerId and not d.Players[candidate] then pid=candidate; break end
        end
        if not pid then return false end
        md.projectRV_playerId=pid
    end
    -- Seat=-1 intentionally: the inactive spouse comes out on foot; native
    -- vehicle follow can choose a passenger seat. Also permits control swap.
    d.Players[pid]={ActualRoom=room,VehicleId=id,Seat=-1,RoomType=kind}
    return true
end
local function clearMirror(b,p,d,id)
    local md=call(b,"getModData"); local pmd=call(p,"getModData")
    local pid=md and md.projectRV_playerId
    local r=pid and d.Players and d.Players[pid]
    if r and pmd and pid~=pmd.projectRV_playerId and tostring(r.VehicleId)==tostring(id) then
        d.Players[pid]=nil
    end
end
local function transfer(s,target,interior)
    local ok,why=prepare(s.b)
    if not ok then log("transfer skipped: "..tostring(why)); return false end
    local cell=getCell and getCell()
    local source=call(s.b,"getCurrentSquare")
    local wasWorldMember=member(call(cell,"getObjectList"),s.b)==true or member(call(cell,"getAddList"),s.b)==true
    log("R2 SOURCE "..describe(s.b))
    -- Stage coordinates before the exterior unloads, but do NOT report success
    -- or issue Follow until destination square/world membership is verified.
    if not move(s.b,target) then return false end
    B.pending={b=s.b,p=s.p,target=target,room=s.room,def=s.def,
        interior=interior,ticks=0,sourceSquare=source,wasWorldMember=wasWorldMember,
        attempts=0,loadedTicks=0,stableTicks=0,bound=false}
    log("R2 "..(interior and "ENTER" or "EXIT").." staged vehicle="..tostring(s.id)
        .." destination="..target.x..","..target.y..","..target.z)
    return true
end
local function preEnter(ctx)
    B.entry=nil
    if not enabled() or ctx.side~="SP" or not controlled(ctx.player) or not ctx.room then return end
    local p,v=ctx.player,ctx.vehicle
    local b=partner(p)
    if not b then log("entry: live spouse unavailable"); return end
    local bv=call(b,"getVehicle")
    if (bv and bv~=v) or (not bv and not near(position(b),position(v),12)) then
        log("entry: spouse not in or near this vehicle"); return
    end
    local id=vehicleId(v)
    if not id then return end
    local d=rvData(); local r=record(b,d)
    if r and r.ActualRoom then log("entry: spouse already has an active RV room"); return end
    B.entry={p=p,b=b,v=v,id=id,room=ctx.room,def=ctx.typeDef,kind=ctx.typeKey}
end
local function postEnter(ctx)
    local s=B.entry; B.entry=nil
    if not s or not enabled() or ctx.side~="SP" or ctx.player~=s.p or ctx.vehicle~=s.v or not controlled(s.p) then return end
    local target=position(s.p)
    if not sameRoom(target,s.room,s.def) then log("entry: native teleport not confirmed"); return end
    local d=rvData(); local r=record(s.p,d)
    if not r or not r.ActualRoom or tostring(r.VehicleId)~=s.id then return end
    B.pending=nil
    if transfer(s,target,true) then
        if not mirror(s.b,s.p,d,r.ActualRoom,s.id,r.RoomType or s.kind) then log("entry: unable to mirror spouse RV record") end
    end
end
local function preExit(ctx)
    B.exit=nil
    if not enabled() or ctx.side~="SP" or not controlled(ctx.player) or not ctx.room or not ctx.vehicleId then return end
    local p=ctx.player; local b=partner(p)
    if not b then log("exit: live spouse unavailable"); return end
    local d=rvData(); local id=tostring(ctx.vehicleId)
    local r=record(b,d)
    if r and r.ActualRoom and tostring(r.VehicleId)~=id then return end
    if not sameRoom(position(b),ctx.room,ctx.typeDef) then log("exit: spouse not in this RV room"); return end
    local dest=d.Vehicles and d.Vehicles[ctx.vehicleId]
    if not dest or type(dest.x)~="number" or type(dest.y)~="number" or type(dest.z)~="number" then
        log("exit: native return coordinates unavailable"); return
    end
    B.exit={p=p,b=b,id=id,room=ctx.room,def=ctx.typeDef,dest={x=dest.x,y=dest.y,z=dest.z}}
end
local function postExit(ctx)
    local s=B.exit; B.exit=nil
    if not s or not enabled() or ctx.side~="SP" or ctx.player~=s.p or tostring(ctx.vehicleId)~=s.id or not controlled(s.p) then return end
    local target=position(s.p)
    if not near(target,s.dest,2) or sameRoom(target,s.room,s.def) then log("exit: native return not confirmed"); return end
    B.pending=nil
    if transfer(s,target,false) then clearMirror(s.b,s.p,rvData(),s.id) end
end
local function settle()
    local a=B.pending
    if not a then return end
    a.ticks=a.ticks+1
    if not enabled() or not controlled(a.p) or call(a.b,"isDead") then
        B.pending=nil; log("R2 transfer cancelled: control/actor changed"); return
    end
    if a.ticks>360 then
        B.pending=nil; log("R2 transfer timeout: "..describe(a.b)); return
    end
    if not near(position(a.p),a.target,12) then
        B.pending=nil; log("R2 player left destination before transfer finished"); return
    end
    -- Re-resolve by bonded key each attempt. Never move a stale/duplicate actor.
    local ok,live=pcall(C.getPartner,a.p)
    if not ok or not live or live~=a.b then
        if a.ticks==1 or a.ticks%60==0 then log("R2 bonded actor unavailable/changed; waiting") end
        return
    end
    if call(a.b,"getVehicle") then
        B.pending=nil; log("R2 actor entered a vehicle before handoff"); return
    end
    if not squareAt(a.target) then return end
    a.loadedTicks=a.loadedTicks+1
    if a.loadedTicks<3 then return end
    local sq=call(a.b,"getCurrentSquare")
    local cell=getCell and getCell()
    local same=near(position(a.b),position(a.p),12)
        and (not a.interior or sameRoom(position(a.b),a.room,a.def))
    local squareOK=sq and squareAt(position(a.b))==sq and member(squareMembers(sq),a.b)==true
    local worldOK=not a.wasWorldMember or member(call(cell,"getObjectList"),a.b)==true
    if a.bound and same and squareOK and worldOK then
        a.stableTicks=a.stableTicks+1
        if a.stableTicks>=12 then
            B.pending=nil; log("R2 VERIFIED "..(a.interior and "ENTER" or "EXIT").." "..describe(a.b))
        end
        return
    end
    a.stableTicks=0
    if a.bound and same and squareOK and not worldOK and a.ticks-a.lastAttempt<30 then return end
    if a.attempts>=4 then
        B.pending=nil; log("R2 transfer NOT VERIFIED after 4 attempts: "..describe(a.b)); return
    end
    if a.lastAttempt and a.ticks-a.lastAttempt<15 then return end
    local q=landing(a.target,a.room,a.def,a.interior)
    if not q then return end -- no placement on an obstructed or unloaded tile
    a.attempts=a.attempts+1; a.lastAttempt=a.ticks
    local bound=bindWorld(a,q)
    if bound and not a.bound then follow(a.b,a.p) end
    a.bound=bound
    log("R2 BIND attempt="..a.attempts.." success="..tostring(bound).." "..describe(a.b))
end
local function install()
    if B.installed or not enabled() then return end
    local hooks=RVHooks
    if not hooks then
        local ok,h=pcall(require,"RVHooks")
        if ok then hooks=h or RVHooks end
    end
    if type(hooks)~="table" or type(hooks.register)~="function" then log("RVHooks unavailable; bridge disabled"); return end
    hooks.register("preEnter",preEnter,1000)
    hooks.register("postEnter",postEnter,1000)
    hooks.register("preExit",preExit,1000)
    hooks.register("postExit",postExit,1000)
    B.installed=true
    Events.OnTick.Add(function()
        if B.pending then
            local ok,err=pcall(settle)
            if not ok then B.pending=nil; log("settle error: "..tostring(err)) end
        end
    end)
    log("READY R2 (SP, delayed square/world verification, bonded spouse only)")
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(install) end
