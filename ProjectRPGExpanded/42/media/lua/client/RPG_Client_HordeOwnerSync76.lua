-- Project RPG 76 MP raid target correction (locally simulated zombies only).
-- V76 zombie ID/owner/expiry tags and original server spawn logic remain intact.
-- Build 42 may transfer zombie AI authority to a client before zombie ModData
-- reaches it. The server additionally sends short-lived *read-only* ID snapshots.
-- No zombie ModData, network ownership, spawning or network identity is changed here.
local MODULE='RPGSkillTree'
local SYNC_COMMAND='HordeRaidTrackerSync'
local function mp()
    return type(isMultiplayer)=='function' and isMultiplayer()
        and not (type(isServer)=='function' and isServer())
end
local frame=0
local cursor=0
-- ID fallback is short-lived; never assume an old network ID is a new raid zed.
local snapshots={}
local lastForced=setmetatable({}, {__mode='k'})
local lastPath=setmetatable({}, {__mode='k'})
-- Keep all active-raid steering commands to one attempt per zombie every 5 real seconds.
-- A weak key prevents deleted/unloaded zombies from accumulating in this table.
local lastSteerMs=setmetatable({}, {__mode='k'})
local STEER_INTERVAL_MS=5000
local warned=false
local function realMillis()
    if type(getTimestampMs)=='function' then
        local ok,v=pcall(getTimestampMs)
        if ok and tonumber(v) then return tonumber(v) end
    end
    if type(getTimeInMillis)=='function' then
        local ok,v=pcall(getTimeInMillis)
        if ok and tonumber(v) then return tonumber(v) end
    end
    if os and type(os.time)=='function' then return os.time()*1000 end
    -- Last-resort fallback if this game build exposes no real-time clock.
    return frame*(1000/60)
end
local function worldHours()
    local gt=getGameTime and getGameTime() or nil
    return gt and gt.getWorldAgeHours and tonumber(gt:getWorldAgeHours()) or 0
end
local function finite(v)
    return type(v)=='number' and v==v and v<math.huge and v>-math.huge
end
local function onServerCommand(module,command,args)
    if not mp() or module~=MODULE or command~=SYNC_COMMAND then return end
    if type(args)~='table' or type(args.owner)~='string' or args.owner==''
        or not finite(args.endsAt) or args.endsAt<=worldHours()
        or type(args.entries)~='table' then return end
    local accepted=0
    for _,info in ipairs(args.entries) do
        if type(info)=='table' then
            local id=tonumber(info.id)
            if finite(id) and id>=0 and id<=65535 and id==math.floor(id)
                and finite(info.x) and finite(info.y) then
                snapshots[id]={owner=args.owner,endsAt=args.endsAt,
                    x=info.x,y=info.y,received=frame}
                accepted=accepted+1
            end
        end
    end
    if accepted>0 and not warned then
        warned=true
        print('[Project RPG Horde] MP owner-tracking snapshots received (client-owned AI only)')
    end
end
local function ownersOnline()
    local owners={}
    local players=getOnlinePlayers and getOnlinePlayers() or nil
    if players then
        for i=0,players:size()-1 do
            local p=players:get(i)
            if p and p.getUsername then
                local ok,name=pcall(function()return p:getUsername()end)
                if ok and type(name)=='string' and name~='' then owners[name]=p end
            end
        end
    end
    local mine=(getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer())
    if mine and mine.getUsername then
        local ok,name=pcall(function()return mine:getUsername()end)
        if ok and type(name)=='string' and name~='' then owners[name]=mine end
    end
    return owners
end
local function localZombie(z)
    if z.isRemoteZombie then
        local ok,remote=pcall(function()return z:isRemoteZombie()end)
        if ok then return not remote end
        return false
    end
    if z.isLocal then
        local ok,localResult=pcall(function()return z:isLocal()end)
        return ok and localResult or false
    end
    -- Unknown ownership is never safe to drive in multiplayer.
    return false
end
local function clearForced(z,owner)
    local forced=lastForced[z]
    if not forced or forced~=owner then return end
    lastForced[z]=nil; lastPath[z]=nil; lastSteerMs[z]=nil
    if z.getTarget and z.setTarget then
        local ok,target=pcall(function()return z:getTarget()end)
        if ok and target and target.getUsername then
            local nameOK,name=pcall(function()return target:getUsername()end)
            if nameOK and name==owner then
                pcall(function()z:setTarget(nil)end)
                if z.setTargetSeenTime then pcall(function()z:setTargetSeenTime(0)end)end
            end
        end
    end
end
local function tick()
    if not mp() then return end
    frame=frame+1
    if frame%30~=0 then return end
    local cell=getCell and getCell() or nil
    local zs=cell and cell.getZombieList and cell:getZombieList() or nil
    if not zs or not zs.size then return end
    local count=zs:size()
    if count<1 then cursor=0;return end
    local now=worldHours()
    local owners=ownersOnline()
    local budget=math.min(60,count)
    for _=1,budget do
        if cursor>=count then cursor=0 end
        local z=zs:get(cursor)
        cursor=cursor+1
        if z and z.getModData and not (z.isDead and z:isDead()) and localZombie(z) then
            local ok,id=pcall(function()return z:getOnlineID()end)
            id=ok and tonumber(id) or nil
            if id and id>=0 then
                local md=z:getModData()
                local owner,expires
                if md and md.RPGHordeRaid_v28 then
                    -- Authoritative original ModData wins over fallback snapshots.
                    owner=md.RPGHordeRaidOwner
                    expires=tonumber(md.RPGHordeRaidEndsAt76)
                    if not expires or expires<=0 then owner=nil end
                else
                    local info=snapshots[id]
                    if info then
                        -- Guard against reused IDs or a different zombie at that ID.
                        local dx=z:getX()-info.x
                        local dy=z:getY()-info.y
                        if frame-info.received<=600 and now<info.endsAt
                            and dx*dx+dy*dy<=50*50 then
                            owner,expires=info.owner,info.endsAt
                        else
                            snapshots[id]=nil
                        end
                    end
                end
                local valid=type(owner)=='string' and owner~=''
                    and expires and expires>0 and now<expires
                local target=valid and owners[owner] or nil
                if not valid or not target or (target.isDead and target:isDead()) then
                    -- When the raid expires (or the owner leaves), stop forcing AI.
                    clearForced(z,lastForced[z])
                else
                    local dx=z:getX()-target:getX()
                    local dy=z:getY()-target:getY()
                    if dx*dx+dy*dy<=125*125 then
                        local current=nil
                        if z.getTarget then
                            local readOK,old=pcall(function()return z:getTarget()end)
                            if readOK then current=old end
                        end
                        local changed=current~=target
                        -- The original movement/target conditions stay unchanged;
                        -- only the frequency of issuing AI commands is limited.
                        local path=lastPath[z]
                        local x,y=target:getX(),target:getY()
                        local needPath=changed or not path or path.owner~=owner
                            or (x-path.x)^2+(y-path.y)^2>=9
                            or frame-path.frame>=120
                        if changed or needPath then
                            local ms=realMillis()
                            local prev=lastSteerMs[z]
                            if not prev or ms<prev or ms-prev>=STEER_INTERVAL_MS then
                                local steered=false
                                if changed and z.setTarget then
                                    local assigned=pcall(function()z:setTarget(target)end)
                                    if assigned then
                                        steered=true
                                        lastForced[z]=owner
                                        if z.setTargetSeenTime then
                                            pcall(function()z:setTargetSeenTime(3600)end)
                                        end
                                    end
                                end
                                if needPath and z.pathToCharacter then
                                    local moved=pcall(function()z:pathToCharacter(target)end)
                                    if moved then
                                        steered=true
                                        lastForced[z]=owner
                                        lastPath[z]={owner=owner,x=x,y=y,frame=frame}
                                    end
                                end
                                if steered then lastSteerMs[z]=ms end
                            end
                        end
                    end
                end
            end
        end
    end
    -- Bound retained IDs; no global ownership or game state changes.
    if frame%300==0 then
        for id,info in pairs(snapshots) do
            if frame-info.received>600 or now>=info.endsAt then snapshots[id]=nil end
        end
    end
end
if Events then
    if Events.OnServerCommand then Events.OnServerCommand.Add(onServerCommand) end
    if Events.OnTick then require('PRPGE_Tick').Add(tick,1,'HordeOwnerSync') end
end
return true
