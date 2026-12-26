require "PZVideoMotionOcclusion"
require "PZVideoMotion"
require "PZVideoMemoryServer"
CamRecorderMotionServer={}
local S=CamRecorderMotionServer
local cameras,displays={},{}
local clock=0
local indicator
local function live(o)
    local q=o and o:getSquare()
    return q and getCell():getGridSquare(q:getX(),q:getY(),q:getZ())==q and q:getObjects():contains(o) and q
end
local function grid(q) return q and (q:haveElectricity() or q:hasGridPower()) end
function S.track(o)
    if not o then return end
    if o:hasModData() then
        local md=o:getModData();local m=md.pzVideoMount
        if m and m.body~="digital" and m.body~="normal" and md.pzVideoCamera and md.pzVideoCamera.motionSensor then cameras[o]=cameras[o] or {next=0,previous={}} end
    end
    local sprite=o:getSprite();local name=sprite and sprite:getName() or ""
    if name:match("^security_01_[0-5]$") then displays[o]=displays[o] or 0 end
end
function S.change(player,o,item,action)
    local d=o:getModData().pzVideoCamera;local m=o:getModData().pzVideoMount
    if not d or not m or m.body=="digital" or m.body=="normal" then return false end
    if action=="insert" then
        if d.motionSensor or not item or item:getFullType()~="Base.MotionSensor" or not player:getInventory():contains(item,true) then return false end
        local container=item:getContainer();if not container then return false end
        container:Remove(item);if isServer() then sendRemoveItemFromContainer(container,item) end
        d.motionSensor=true;d.motionEnabled=true
    elseif action=="remove" then
        if not d.motionSensor then return false end
        local returned=player:getInventory():AddItem("Base.MotionSensor");if not returned then return false end
        if isServer() then sendAddItemToContainer(player:getInventory(),returned) end
        d.motionSensor=nil;d.motionEnabled=nil
    else return false end
    if indicator and cameras[o] then indicator(cameras[o],d.id,false) end
    o:transmitModData();cameras[o]=d.motionSensor and {next=0,previous={}} or nil
    return true
end
function S.setEnabled(o,enabled)
    local d=o:getModData().pzVideoCamera
    if not d or not d.motionSensor or type(enabled)~="boolean" then return false end
    if indicator and cameras[o] then indicator(cameras[o],d.id,false) end
    d.motionEnabled=enabled;o:transmitModData()
    cameras[o]={next=0,previous={}}
    return true
end
function S.command(state,player,args)
    if args.source~="fixture" then return end
    local o=CamRecorderMemoryServer.resolveCamera(player,args)
    if not o or not CamRecorderAccessServer.allow(state,player,o,"admin") then return end
    local itemId=CamRecorderNet.integer(args.itemId,-9007199254740991,9007199254740991)
    local item=itemId and player:getInventory():getItemById(itemId)
    local changed=S.change(player,o,item,args.action)
    print("[CamRecorder motion] action="..tostring(args.action).." camera="..tostring(args.cameraId).." success="..tostring(changed))
end
local function players()
    if isServer() then return getOnlinePlayers() end
    local list={};local p=getSpecificPlayer(0);if p then list[1]=p end
    return {size=function() return #list end,get=function(_,i) return list[i+1] end}
end
local function covered(q,list)
    list=list or players()
    for i=0,list:size()-1 do local p=list:get(i)
        if math.floor(p:getZ())==q:getZ() and (p:getX()-q:getX())^2+(p:getY()-q:getY())^2<=1600 then return true end
    end
    return false
end
indicator=function(state,id,active)
    if not isServer() then
        if CamRecorderMotion then CamRecorderMotion.setActive(id,active) end
        return
    end
    local previous=state.recipients or {};local recipients={};local online={}
    local hadRecipients=false;for _ in pairs(previous) do hadRecipients=true;break end
    if active or hadRecipients then
        local list=players();for i=0,list:size()-1 do online[list:get(i)]=true end
    end
    if active then
        for display in pairs(displays) do
            local q=live(display);local data=q and display:getModData().pzVideoTerminal
            local matched=false
            for _,camera in pairs(data and data.assignments or {}) do if camera==id then matched=true;break end end
            if matched and data.enabled~=false and data.alarmVisual~=false and grid(q) then
                for player in pairs(online) do
                    if (player:getX()-q:getX())^2+(player:getY()-q:getY())^2<=400 then recipients[player]=true end
                end
            end
        end
    end
    for player in pairs(recipients) do
        if not previous[player] then sendServerCommand(player,"CamRecorder","motionState",{cameraId=id,active=true}) end
    end
    for player in pairs(previous) do
        if not recipients[player] and online[player] then sendServerCommand(player,"CamRecorder","motionState",{cameraId=id,active=false}) end
    end
    state.recipients=recipients
end
local function beep(o,id,now,force)
    local linked=0
    for display,last in pairs(displays) do
        local q=live(display)
        if not q then displays[display]=nil
        elseif grid(q) and (force or now-last>=10000) then
            local settings=display:getModData().pzVideoTerminal
            local matched=false
            for _,camera in pairs(settings and settings.assignments or {}) do if camera==id then matched=true;break end end
            local sound=matched and settings.enabled~=false and settings.alarmSound~=false
            local visual=matched and settings.enabled~=false and settings.alarmVisual~=false and force==true
            if sound or visual then
                if sound then displays[display]=now end
                linked=linked+1
                if isServer() then
                    local list=players();for i=0,list:size()-1 do local p=list:get(i)
                        if (p:getX()-q:getX())^2+(p:getY()-q:getY())^2<=400 then
                            sendServerCommand(p,"CamRecorder","motionAlert",{x=q:getX(),y=q:getY(),z=q:getZ(),cameraId=id,test=visual,sound=sound})
                        end
                    end
                elseif CamRecorderMotion and CamRecorderMotion.notify then
                    CamRecorderMotion.notify(q,id,visual,sound)
                elseif sound then q:playSound("CamRecorderMotionBeep") end
            end
        end
    end
    print("[CamRecorder motion] detected camera="..tostring(id).." linked-powered-displays="..linked)
end
function S.test(o)
    local q=live(o);local d=o:getModData().pzVideoCamera
    if not q or not grid(q) or not d or not d.motionSensor then return false end
    local now=getTimestampMs();local entry=cameras[o] or {next=0,previous={}}
    if now-(entry.testAt or 0)<5000 then return false end
    entry.testAt=now;cameras[o]=entry;beep(o,d.id,now,true);return true
end
function S.scan(o,state,now,batch)
    local q=live(o);if not q then local d=o:getModData().pzVideoCamera;if d then indicator(state,d.id,false) end;cameras[o]=nil;return end
    local md=o:getModData();local d,m=md.pzVideoCamera,md.pzVideoMount
    if not d or not m or not d.motionSensor or d.motionEnabled==false or not grid(q) or not covered(q,batch and batch.players) then
        if d then indicator(state,d.id,false) end
        state.motionAt=nil;state.previous={};state.armed=false;return
    end
    local x,y=q:getX()+(m.x or .5),q:getY()+(m.y or .5)
    local base=math.rad(m.yaw or 0)
    local yaw=(m.yaw or 0)+(d.yaw or 0);local seen={};local moved=false
    local a=math.rad(yaw)
    if m.version==2 then
        local rear=m.kind=="floor" and 0 or .084
        x=x+math.sin(base)*(.028-rear)-math.sin(a)*.028
        y=y-math.cos(base)*(.028-rear)+math.cos(a)*.028
    end
    -- Same optical origin as Fixtures.position -> automaticAnchor -> CameraAim.lensOrigin.
    x=x-math.sin(base)*.12;y=y+math.cos(base)*.12
    local height=q:getZ()+(m.height or 0)+.025+(d.height or 0)
    local pose=CamRecorderMotionMath.pose(x,y,height,yaw,d.pitch or 0,d.fov or 60)
    local rayX,rayY=x-math.sin(a)*.13,y+math.cos(a)*.13
    local inCone,visible=0,0
    local reportBlock
    if now-(state.obstacleDiagnostic or 0)>=15000 then
        reportBlock=function(description)
            if now-(state.obstacleDiagnostic or 0)<15000 then return end
            state.obstacleDiagnostic=now
            print("[CamRecorder motion] obstacle camera="..d.id.." "..description)
        end
    end
    local candidates={};local nearCount=0;local trigger
    -- Dedicated-server players are not guaranteed to be in square moving-object lists.
    local online=batch and batch.players or players();for i=0,online:size()-1 do candidates[online:get(i)]=true end
    local cell=batch and batch.cell or getCell()
    -- Zombies still come from the bounded loaded-square area; deduplicate all entities.
    for dx=-10,10 do for dy=-10,10 do
        local tileX,tileY=math.floor(x)+dx,math.floor(y)+dy
        -- Broad phase includes the whole tile/body height, so edge actors are not lost.
        local possible=(tileX+.5-x)^2+(tileY+.5-y)^2<=144
            and CamRecorderMotionMath.visible(pose,tileX+.5,tileY+.5,q:getZ()+.38,1.8)
        if possible then
            -- Share broad-phase tile membership only within this tick's bounded batch.
            -- Pose, occlusion and motion history remain independent for each camera.
            local key=tileX..":"..tileY..":"..q:getZ()
            local entities=batch and batch.tiles[key]
            if not entities then
                entities={}
                local sq=cell:getGridSquare(tileX,tileY,q:getZ())
                local objects=sq and sq:getMovingObjects()
                if objects then for i=0,objects:size()-1 do local entity=objects:get(i)
                    if instanceof(entity,"IsoPlayer") or instanceof(entity,"IsoZombie") then entities[#entities+1]=entity end
                end end
                if batch then batch.tiles[key]=entities end
            end
            for _,entity in ipairs(entities) do candidates[entity]=true end
        end
    end end
    for entity in pairs(candidates) do
        local ex,ey,ez=entity:getX(),entity:getY(),entity:getZ()
        if not entity:isDead() and math.floor(ez)==q:getZ() and (ex-x)^2+(ey-y)^2<=100 then
            nearCount=nearCount+1
            local low=entity.isCrawling and entity:isCrawling()
            local crouch=entity.isSneaking and entity:isSneaking()
            local offsets=low and {.12,.22,.05} or crouch and {.25,.43,.1} or {.34,.64,.12}
            local inFrame,unobstructed=false,false
            for _,offset in ipairs(offsets) do
                -- Tight body sample points replace the old oversized bounding sphere.
                if CamRecorderMotionMath.visible(pose,ex,ey,ez+offset,.05) then
                    inFrame=true
                    if CamRecorderMotionOcclusion.visible(cell,rayX,rayY,height,ex,ey,ez+offset,q:getZ(),reportBlock) then unobstructed=true;break end
                    if reportBlock and now-(state.obstacleDiagnostic or 0)<15000 then reportBlock=nil end
                end
            end
            if inFrame then inCone=inCone+1 end
            if unobstructed then
                visible=visible+1
                local old=state.previous[entity]
                local moving=not old or (ex-old.x)^2+(ey-old.y)^2>=.0225
                if moving then moved=true;seen[entity]={x=ex,y=ey};trigger={kind=instanceof(entity,"IsoPlayer") and "player" or "zombie",x=ex,y=ey}
                else seen[entity]=old end
            end
        end
    end
    if now-(state.diagnostic or 0)>=15000 then state.diagnostic=now;print("[CamRecorder motion] scan camera="..d.id.." nearby="..nearCount.." origin="..x..","..y.." cone="..inCone.." visible="..visible.." moving="..tostring(moved).." yaw="..yaw.." pitch="..tostring(d.pitch or 0).." fov="..tostring(d.fov or 60)) end
    state.previous=seen
    if state.armed and moved then state.motionAt=now end
    indicator(state,d.id,state.motionAt~=nil and now-state.motionAt<2000)
    if state.armed and moved and now-(state.alert or 0)>=10000 then
        state.alert=now
        if trigger then print("[CamRecorder motion] trigger camera="..d.id.." kind="..trigger.kind.." position="..trigger.x..","..trigger.y) end
        beep(o,d.id,now)
    end
    state.armed=true
end
Events.LoadGridsquare.Add(function(q) local objects=q:getObjects();for i=0,objects:size()-1 do S.track(objects:get(i)) end end)
Events.OnTick.Add(function()
    if isClient() then return end
    local now=getTimestampMs();if now-clock<250 then return end;clock=now
    local budget=2
    local batch
    while budget>0 do
        local selected,earliest
        for o,state in pairs(cameras) do if state.next<=now and (not earliest or state.next<earliest.next) then selected=o;earliest=state end end
        if not selected then break end
        if not batch then batch={players=players(),cell=getCell(),tiles={}} end
        earliest.next=now+1000;budget=budget-1;S.scan(selected,earliest,now,batch)
    end
end)
Events.OnGameStart.Add(function() clock=0 end)

print("[CamRecorder motion] server module ready: PIR-v6-body-fences")
