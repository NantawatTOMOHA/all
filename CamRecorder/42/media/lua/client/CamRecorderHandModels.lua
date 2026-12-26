-- Cosmetic only: no item replacement, packet stream, or world-model changes.
CamRecorderHandModels={}
local H=CamRecorderHandModels
local records=setmetatable({},{__mode="k"})
local definitions={
 ["CamRecorder.VideoCameraPrototype"]={"01","CamRecorder.VideoCameraDigital_Hand"},
 ["CamRecorder.VideoCameraNormal"]={"02","CamRecorder.VideoCameraNormal_Hand"},
 ["CamRecorder.VideoCameraVHSPreview"]={"03","CamRecorder.VideoCameraVHS_Hand"},
 ["CamRecorder.VideoCameraVHSCPreview"]={"04","CamRecorder.VideoCameraVHSC_Hand"},
}
function H.update(player)
 if not player then return end
 local item=player:getPrimaryHandItem()
 local d=item and definitions[item:getFullType()]
 local old=records[player]
 if old and old.item~=item then
  old.item:setStaticModel(old.original)
  records[player]=nil
  player:resetModelNextFrame()
 end
 if not d then return end
 local raised=player:getVariableBoolean("CamRecorderRaisedRight")
 local name="CamRecorder.Pose"..d[1]..((raised or d[1]=="03") and "Open" or "Closed")
 if item:getStaticModel()~=name then
  item:setStaticModel(name)
  player:resetModelNextFrame()
 end
 if not records[player] then records[player]={item=item,original=d[2]} end
end
local nextPeers=0
Events.OnTick.Add(function()
 H.update(getSpecificPlayer(0))
 if not isClient() then return end
 local now=getTimestampMs()
 if now<nextPeers then return end
 nextPeers=now+250
 local players=getOnlinePlayers()
 if players then for i=0,players:size()-1 do H.update(players:get(i)) end end
end)
