-- Playback gain only. Capturing a remote camera needs its own listener/mix.
CamRecorderAudio={}
function CamRecorderAudio.update(output,object,playerNum,world,key)
    if not output or not output.audioEnvironment then return end
    local master=getSoundManager():getSoundVolume()
    local listener=getSpecificPlayer(playerNum or 0)
    local radius=CamRecorderConsole and CamRecorderConsole.displayRange() or 6
    local distance,volume=0,1
    if not listener then volume=0 end
    if world then
        local square=object and object.getSquare and object:getSquare()
        if not square or not listener or math.abs(listener:getZ()-square:getZ())>=1 then
            volume=0
        else
            local dx,dy=listener:getX()-square:getX()-.5,listener:getY()-square:getY()-.5
            distance=math.sqrt(dx*dx+dy*dy)
            local device=object.getDeviceData and object:getDeviceData()
            if device then
                -- RCA/VHS suppress vanilla TV noise; retain the saved user volume.
                local md=object:getModData()
                volume=md.pzVideoMutedVolume
                if volume==nil then volume=device:getDeviceVolume() end
                if not device:getIsTurnedOn() then volume=0 end
            end
        end
    end
    if key then output.audioEnvironment(key,distance,radius,master,volume)
    else output.audioEnvironment(distance,radius,master,volume) end
end
