-- Cosmetic pose only. Recording/storage authority stays with the existing protocol.
local last={}
Events.OnClientCommand.Add(function(module,command,player,args)
    if module~="CamRecorderPortable" or command~="pose" or type(args)~="table" or not player then return end
    local hand=tonumber(args.hand)
    if hand~=0 and hand~=1 then return end
    local id=player:getOnlineID();local now=getTimestampMs()/1000
    if last[id] and now-last[id]<.1 then return end
    if hand~=0 then
        local item=hand==1 and player:getPrimaryHandItem() or player:getSecondaryHandItem()
        local kind=item and item:getFullType()
        local vehicle=player:getVehicle()
        local changingSeat=player:getVariableBoolean("bEnteringVehicle") or player:getVariableBoolean("bExitingVehicle")
            or player:getVariableBoolean("bSwitchingSeat")
        if player:isDead() or changingSeat or (vehicle and (vehicle:getSeat(player)<=0 or vehicle:getDriver()==player)) or not item
            or (kind~="CamRecorder.VideoCameraPrototype" and kind~="CamRecorder.VideoCameraNormal" and kind~="CamRecorder.VideoCameraVHSPreview" and kind~="CamRecorder.VideoCameraVHSCPreview") or item:getID()~=args.itemId then return end
    end
    last[id]=now
    sendServerCommand("CamRecorderPortable","pose",{id=id,hand=hand})
end)
