-- One physical input at a time. Used by menus, actions and server commands.
CamRecorderTVInput={}
local I=CamRecorderTVInput
function I.on(tv)
    local d=tv and tv.getDeviceData and tv:getDeviceData()
    return d and d:getIsTurnedOn()==true or false
end
function I.allows(tv,input)
    if not I.on(tv) then return false end
    local d=tv:getDeviceData()
    if d:isPlayingMedia() or d.hasMedia and d:hasMedia() then return false end
    local md=tv:getModData();local slots=md.movableData or {}
    local tape
    if CamRecorderVHSSlot then tape=CamRecorderVHSSlot.connected(tv) else tape=md.pzVideoVHSConnected==true end
    local circuit=md.pzVideoTV and md.pzVideoTV.enabled
    if input=="vhs" then return not slots.camRecorderRca and not circuit end
    if input=="rca" then return not tape and not circuit end
    if input=="circuit" then return not tape and not slots.camRecorderRca end
    return false
end
