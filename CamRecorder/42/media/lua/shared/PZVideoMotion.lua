-- Geometry mirrors CameraAim and the renderer world-space conversion (-X,-Z,Y).
CamRecorderMotionMath={}
local M=CamRecorderMotionMath
function M.pose(x,y,z,yaw,pitch,fov)
    local a=math.rad(yaw);local b=math.rad(math.max(-80,math.min(80,pitch or 0)))
    local sa,ca,sb,cb=math.sin(a),math.cos(a),math.sin(b),math.cos(b)
    local t=math.tan(math.rad(math.max(20,math.min(75,fov or 60)))*.5)
    return {x=x,y=y,z=z,fx=-sa*cb,fy=ca*cb,fz=sb,rx=ca,ry=sa,ux=sa*sb,uy=-ca*sb,uz=cb,tanV=t,tanH=t*4/3}
end
function M.visible(p,x,y,z,radius)
    local dx,dy,dz=x-p.x,y-p.y,(z-p.z)*2.4494895935058594
    local r=radius or 0
    local depth=dx*p.fx+dy*p.fy+dz*p.fz
    if depth+r<=0 then return false end
    return math.abs(dx*p.rx+dy*p.ry)<=math.max(0,depth)*p.tanH+r*math.sqrt(1+p.tanH*p.tanH)
        and math.abs(dx*p.ux+dy*p.uy+dz*p.uz)<=math.max(0,depth)*p.tanV+r*math.sqrt(1+p.tanV*p.tanV)
end
function M.inside(x,y,z,yaw,tx,ty,tz)
    return math.floor(z)==math.floor(tz) and (tx-x)^2+(ty-y)^2<=100 and M.visible(M.pose(x,y,z,yaw,0,60),tx,ty,tz,0)
end
