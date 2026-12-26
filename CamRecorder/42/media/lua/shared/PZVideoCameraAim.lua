-- Optical controls shared by client/server. Never changes mount or world position.
PZVideoCameraAim={}
local A=PZVideoCameraAim
local function angles(data)
    if type(data)~="table" then return nil end
    local y,p=tonumber(data.yaw) or 0,tonumber(data.pitch) or 0
    if y~=y or p~=p or math.abs(y)>360 or math.abs(p)>90 then return nil end
    return y,p
end
function A.step(data,yaw,pitch)
    if not (((yaw==2.5 or yaw==-2.5 or yaw==5 or yaw==-5) and pitch==0) or (yaw==0 and (pitch==2.5 or pitch==-2.5 or pitch==5 or pitch==-5))) then return nil end
    local y,p=angles(data);if y==nil then return nil end
    return (y+yaw+180)%360-180,math.max(-80,math.min(80,p+pitch))
end
function A.apply(data,action,yaw,pitch,zoom)
    local y,p=angles(data);if y==nil then return nil end
    local fov=math.max(20,math.min(75,tonumber(data.fov) or 60))
    if action==nil or action=="turn" then
        local ny,np=A.step(data,yaw,pitch);if ny==nil then return nil end
        return ny,np,fov
    elseif action=="reset" then return 0,0,60
    elseif action=="lens" and type(zoom)=="number" and zoom==math.floor(zoom) and zoom>=20 and zoom<=75 then return y,p,zoom
    elseif action=="zoom" and (zoom==1 or zoom==-1) then
        local index=fov==45 and 1 or fov==75 and 3 or 2
        local values={45,60,75};return y,p,values[math.max(1,math.min(3,index-zoom))]
    end
    return nil
end