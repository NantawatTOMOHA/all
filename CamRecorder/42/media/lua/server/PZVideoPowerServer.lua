require "PZVideoNetwork"
require "PZVideoMemoryServer"
CamRecorderPowerServer={}
local S=CamRecorderPowerServer
local N=CamRecorderNet
local function copy(b)
    return b and {version=2,id=b.id,charge=b.charge,condition=b.condition} or nil
end
function S.command(player,args,state)
    if not N.validId(args.cameraId) or not N.validId(args.requestId) then return end
    local camera,square,world=CamRecorderMemoryServer.resolveCamera(player,args)
    local function result(ok,reason,d,item)
        local powered=d and d.powered==true and d.battery and d.battery.charge>0 or false
        sendServerCommand(player,N.module,"powerResult",{requestId=args.requestId,cameraId=args.cameraId,success=ok,reason=reason or "",cameraKnown=d~=nil,battery=copy(d and d.battery),powered=powered,batteryItemId=item and item:getID() or nil})
    end
    local kind=camera and camera.getFullType and camera:getFullType()
    if kind~="CamRecorder.VideoCameraPrototype" and kind~="CamRecorder.VideoCameraNormal" and kind~="CamRecorder.VideoCameraVHSPreview" and kind~="CamRecorder.VideoCameraVHSCPreview" then result(false,"camera_unavailable");return end
    local md=camera:getModData();local d=md.pzVideoCamera
    if not d and args.source=="inventory" then d={version=1,id=args.cameraId,yaw=0,pitch=0,height=0,fov=60,powered=false};md.pzVideoCamera=d end
    if not d or d.id~=args.cameraId then result(false,"camera_changed");return end
    local lease=d.memory and state.leases[d.memory.id]
    if args.action~="sync" and lease and (lease.expires or 0)>getGameTime():getWorldAgeHours()*3600 then result(false,"busy",d);return end
    local returned
    if args.action=="insert" then
        if d.battery then result(false,"occupied",d);return end
        local id=N.integer(args.batteryItemId,-9007199254740991,9007199254740991)
        local inv=player:getInventory();local battery=id and inv.getItemById and inv:getItemById(id)
        if not battery or battery:getFullType()~="Base.Battery" or not inv:contains(battery,true) then result(false,"battery_missing",d);return end
        local charge=N.number(battery:getCurrentUsesFloat(),0,1)
        local container=battery:getContainer()
        if not charge or charge<=0 or not container then result(false,"battery_empty",d);return end
        local condition=battery:getCondition()
        container:Remove(battery);sendRemoveItemFromContainer(container,battery)
        d.battery={version=2,id=getRandomUUID(),charge=charge,condition=condition}
        d.powered=false
    elseif args.action=="remove" or args.action=="sync" then
        local battery=d.battery
        if not battery or (battery.id and battery.id~=args.batteryId) then result(false,"battery_changed",d);return end
        local charge=N.number(args.charge,0,1)
        if not charge then result(false,"invalid_charge",d);return end
        -- The client simulates online consumption. It may only lower the saved charge.
        battery.charge=math.min(battery.charge,charge);battery.id=battery.id or getRandomUUID();battery.version=2
        if args.action=="remove" then
            returned=player:getInventory():AddItem("Base.Battery")
            if not returned then result(false,"inventory_failed",d);return end
            returned:setCurrentUsesFloat(battery.charge);returned:setCondition(battery.condition or 10)
            sendAddItemToContainer(player:getInventory(),returned)
            d.battery=nil;d.powered=false
        else
            d.powered=args.powered==true and battery.charge>0
        end
    else result(false,"invalid_action",d);return end
    if world then CamRecorderMemoryServer.syncWorldCamera(camera,square,"power")
    elseif syncItemModData then syncItemModData(player,camera) end
    result(true,"",d,returned)
end
