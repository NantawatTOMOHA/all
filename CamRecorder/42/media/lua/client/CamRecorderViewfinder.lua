-- Original block-letter OSD. All geometry is drawn with native UI rectangles.
CamRecorderViewfinder={}
local V=CamRecorderViewfinder
local glyphs={
 ["0"]="01110/10001/10011/10101/11001/10001/01110",["1"]="00100/01100/00100/00100/00100/00100/01110",
 ["2"]="01110/10001/00001/00010/00100/01000/11111",["3"]="11110/00001/00001/01110/00001/00001/11110",
 ["4"]="00010/00110/01010/10010/11111/00010/00010",["5"]="11111/10000/10000/11110/00001/00001/11110",
 ["6"]="01110/10000/10000/11110/10001/10001/01110",["7"]="11111/00001/00010/00100/01000/01000/01000",
 ["8"]="01110/10001/10001/01110/10001/10001/01110",["9"]="01110/10001/10001/01111/00001/00001/01110",
 A="01110/10001/10001/11111/10001/10001/10001",B="11110/10001/10001/11110/10001/10001/11110",
 C="01111/10000/10000/10000/10000/10000/01111",D="11110/10001/10001/10001/10001/10001/11110",
 E="11111/10000/10000/11110/10000/10000/11111",F="11111/10000/10000/11110/10000/10000/10000",
 G="01111/10000/10000/10111/10001/10001/01111",H="10001/10001/10001/11111/10001/10001/10001",
 I="11111/00100/00100/00100/00100/00100/11111",J="00111/00010/00010/00010/10010/10010/01100",
 K="10001/10010/10100/11000/10100/10010/10001",L="10000/10000/10000/10000/10000/10000/11111",
 M="10001/11011/10101/10101/10001/10001/10001",N="10001/11001/10101/10011/10001/10001/10001",
 O="01110/10001/10001/10001/10001/10001/01110",P="11110/10001/10001/11110/10000/10000/10000",
 Q="01110/10001/10001/10001/10101/10010/01101",R="11110/10001/10001/11110/10100/10010/10001",
 S="01111/10000/10000/01110/00001/00001/11110",T="11111/00100/00100/00100/00100/00100/00100",
 U="10001/10001/10001/10001/10001/10001/01110",V="10001/10001/10001/10001/10001/01010/00100",
 W="10001/10001/10001/10101/10101/10101/01010",X="10001/10001/01010/00100/01010/10001/10001",
 Y="10001/10001/01010/00100/00100/00100/00100",Z="11111/00001/00010/00100/01000/10000/11111",
 [":"]="00000/00100/00100/00000/00100/00100/00000",["/"]="00001/00001/00010/00100/01000/10000/10000",
 ["."]="00000/00000/00000/00000/00000/00110/00110",["-"]="00000/00000/00000/11111/00000/00000/00000"
}
local rows={}
for char,bitmap in pairs(glyphs) do rows[char]={};for line in bitmap:gmatch("[^/]+") do table.insert(rows[char],line) end end
function V.text(panel,value,x,y,scale,r,g,b)
    value=tostring(value):upper()
    for i=1,#value do
        local glyph=rows[value:sub(i,i)]
        if glyph then for yy,line in ipairs(glyph) do for xx=1,5 do if line:sub(xx,xx)=="1" then
            local px,py=x+(i-1)*6*scale+(xx-1)*scale,y+(yy-1)*scale
            panel:drawRect(px+scale,py+scale,scale,scale,.8,0,0,0)
            panel:drawRect(px,py,scale,scale,1,r or .93,g or .95,b or .85)
        end end end end
    end
end
local function ease(t)
    t=math.max(0,math.min(1,t))
    return t*t*(3-2*t)
end
function V.transitionAlpha(now,started)
    return ease((now-(started or now))/.25)
end
function V.layout(w,h,digital)
    local sw=math.floor(math.min(w*.8,h*.8*4/3)/16)*16
    local sh=sw*3/4
    return {x=math.floor((w-sw)/2),y=math.floor((h-sh)/2),w=sw,h=sh,scale=sw>=1280 and 3 or 2}
end
function V.digitalEntry(now,raisedAt,signalAt)
    local opened=signalAt and ease((now-signalAt)/.25) or 0
    return V.transitionAlpha(now,raisedAt),opened,ease((opened-.45)/.55)
end
local function drawBand(panel,texture,L,y,height,zoom,alpha,r,g,b)
    local tw,th=texture:getWidth(),texture:getHeight()
    local scale=th/(L.h*zoom)
    local subW=L.w*scale
    local subX=(tw-subW)/2
    local subY=(th-L.h*scale)/2+(y-L.y)*scale
    panel:drawSubTexture(texture,subX,subY,subW,height*scale,L.x,y,L.w,height,alpha,r,g,b)
end
function V.drawDigitalImage(panel,texture,L,opened,r,g,b)
    if opened<=0 then return end
    local height=math.max(1,math.floor(L.h*opened))
    local y=L.y+math.floor((L.h-height)/2)
    local zoom=1+.08*(1-opened)*(1-opened)
    drawBand(panel,texture,L,y,height,zoom,ease(opened*3),r,g,b)
    if opened<1 then
        local edge=.2*math.sin(math.pi*opened)
        panel:drawRect(L.x,y,L.w,1,edge,.69,.87,.76)
        panel:drawRect(L.x,y+height-1,L.w,1,edge,.69,.87,.76)
    end
end
local function corners(panel,L)
    local x,y,w,h,s=L.x,L.y,L.w,L.h,L.scale
    local pad=10*s
    for _,corner in ipairs({{x+pad,y+pad,1,1},{x+w-pad,y+pad,-1,1},{x+pad,y+h-pad,1,-1},{x+w-pad,y+h-pad,-1,-1}}) do
        local cx,cy,dx,dy=corner[1],corner[2],corner[3],corner[4]
        panel:drawRect(cx+(dx<0 and -18*s or 0),cy,18*s,2*s,.8,.78,.84,.65)
        panel:drawRect(cx,cy+(dy<0 and -18*s or 0),2*s,18*s,.8,.78,.84,.65)
    end
end
local function dateStamp(panel,x,y,s,date,time,width)
    panel:drawRect(x-3*s,y-3*s,width*s,25*s,.55,.025,.035,.025)
    V.text(panel,date,x,y,s)
    V.text(panel,time,x,y+12*s,s)
end
function V.drawPlayback(panel,L,stamp,elapsed,playing)
    local day,month,year,time=stamp:match("^(%d%d)/(%d%d)/(%d%d%d%d)%s+(%d%d:%d%d)$")
    if not day then return false end
    local x,y,w,h,s=L.x,L.y,L.w,L.h,L.scale
    corners(panel,L)
    local tx,ty=x+15*s,y+15*s
    panel:drawRect(tx-3*s,ty-2*s,38*s,12*s,.65,.025,.035,.025)
    V.text(panel,playing and "PLAY" or "PAUSE",tx,ty,s)
    local bottom=y+h-33*s
    dateStamp(panel,tx,bottom,s,year.."."..month.."."..day,time,68)
    V.text(panel,elapsed,x+w/2-24*s,bottom+12*s,s)
    return true
end
function V.drawAnalog(panel,L,active,seconds,gt)
    local x,y,w,h,s=L.x,L.y,L.w,L.h,L.scale
    local left,bottom=x+12*s,y+h-19*s
    if gt and gt.getYear and (gt.getDayPlusOne or gt.getDay) then
        local day=gt.getDayPlusOne and gt:getDayPlusOne() or gt:getDay()+1
        local stamp=string.format("%04d-%02d-%02d %02d:%02d",gt:getYear(),gt:getMonth()+1,day,gt:getHour(),gt:getMinutes())
        V.text(panel,stamp,left,bottom,s,.96,.64,.23)
    end
    if active then
        panel:drawRect(left,y+14*s,6*s,6*s,1,.96,.29,.18)
        V.text(panel,"REC",left+9*s,y+13*s,s,.96,.29,.18)
        local counter=string.format("%02d:%02d:%02d",math.floor(seconds/3600),math.floor(seconds/60)%60,math.floor(seconds)%60)
        V.text(panel,counter,x+w-61*s,bottom,s,.96,.64,.23)
    end
end
function V.signalOverlay(panel,L,kind)
    if kind~="CamRecorder.VideoCameraVHSPreview" and kind~="CamRecorder.VideoCameraVHSCPreview" then return end
    if CamcorderStyle and CamcorderStyle.profile and CamcorderStyle.profile()==1 then return end
    local tick=math.floor((getTimestampMs and getTimestampMs() or 0)/100)
    -- A few translucent signal bands also affect the OSD; no extra scene capture.
    for n=1,18 do
        local y=L.y+(n/19)*L.h
        panel:drawRect(L.x,y,L.w,1,.045,0,0,0)
    end
    for n=1,8 do
        local f=(tick*37+n*113)%997/997
        panel:drawRect(L.x+f*L.w*.85,L.y+L.h-3-n%3,math.max(2,L.w*.025),1,.18,.85,.88,.81)
    end
end
function V.drawTape(panel,L,d,active,seconds,fov,gt,kind)
    local x,y,w,h,s=L.x,L.y,L.w,L.h,L.scale
    local compact=kind=="CamRecorder.VideoCameraVHSCPreview"
    local left,top=x+14*s,y+14*s
    local r,g,b=compact and .84 or .96,compact and .94 or .91,compact and .93 or .75
    V.text(panel,active and "REC" or "STBY",left+9*s,top,s,r,g,b)
    if active then panel:drawRect(left,top+2*s,5*s,5*s,1,.93,.20,.13) end
    V.text(panel,compact and "VHS-C SP" or "VHS SP",left,top+12*s,s,r,g,b)
    local charge=math.max(0,math.min(1,d.battery and d.battery.charge or 0))
    local bx=x+w-65*s
    V.text(panel,string.format("BAT %03d",math.floor(charge*100)),bx,top,s,r,g,b)
    local counter=string.format("%02d:%02d:%02d",math.floor(seconds/3600),math.floor(seconds/60)%60,math.floor(seconds)%60)
    V.text(panel,counter,x+w-63*s,y+h-22*s,s,r,g,b)
    if gt and gt.getYear then
        local day=gt.getDayPlusOne and gt:getDayPlusOne() or gt:getDay()+1
        V.text(panel,string.format("%04d.%02d.%02d",gt:getYear(),gt:getMonth()+1,day),left,y+h-34*s,s,r,g,b)
        V.text(panel,string.format("%02d:%02d",gt:getHour(),gt:getMinutes()),left,y+h-22*s,s,r,g,b)
    end
    V.signalOverlay(panel,L,kind)
end
function V.draw(panel,L,d,active,seconds,digital,fov,gt,kind)
    if kind=="CamRecorder.VideoCameraVHSPreview" or kind=="CamRecorder.VideoCameraVHSCPreview" then return V.drawTape(panel,L,d,active,seconds,fov,gt,kind) end
    if kind=="CamRecorder.VideoCameraNormal" then
        V.drawAnalog(panel,L,active,seconds,gt)
        V.text(panel,"VIDEO CCD",L.x+12*L.scale,L.y+27*L.scale,L.scale,.96,.72,.36)
        local charge=math.floor(math.max(0,math.min(1,d.battery and d.battery.charge or 0))*100)
        V.text(panel,string.format("BAT %03d",charge),L.x+L.w-65*L.scale,L.y+13*L.scale,L.scale,.96,.72,.36)
        return
    end
    if not digital then return V.drawAnalog(panel,L,active,seconds,gt) end
    local x,y,w,h,s=L.x,L.y,L.w,L.h,L.scale
    local pad=10*s;local line=12*s
    corners(panel,L)
    local tx,ty=x+pad+5*s,y+pad+5*s
    panel:drawRect(tx-3*s,ty-2*s,49*s,12*s,.65,.025,.035,.025)
    if active then panel:drawRect(tx,ty+2*s,4*s,4*s,1,.95,.2,.12) end
    V.text(panel,active and "REC" or "READY",tx+(active and 7*s or 0),ty,s,active and 1 or .93,active and .32 or .95,active and .24 or .85)
    V.text(panel,"DIGITAL",tx,ty+line+3*s,s)
    local charge=math.max(0,math.min(1,d.battery and d.battery.charge or 0))
    local bx,by=x+w-pad-47*s,ty
    panel:drawRectBorder(bx,by,35*s,9*s,1,.93,.95,.85)
    panel:drawRect(bx+35*s,by+2*s,3*s,5*s,1,.93,.95,.85)
    for n=1,5 do if charge>=n/5-.001 then panel:drawRect(bx+(2+(n-1)*6)*s,by+2*s,4*s,5*s,1,.93,.95,.85) end end
    V.text(panel,string.format("%03d",math.floor(charge*100)),bx,by+line,s)
    local bottom=y+h-pad-23*s
    dateStamp(panel,tx,bottom,s,string.format("%04d.%02d.%02d",gt:getYear(),gt:getMonth()+1,gt:getDay()+1),
        string.format("%02d:%02d",gt:getHour(),gt:getMinutes()),113)
    local counter=string.format("%02d:%02d:%02d",math.floor(seconds/3600),math.floor(seconds/60)%60,seconds%60)
    V.text(panel,counter,x+w/2-24*s,bottom+line,s)
    local zx=x+w-pad-83*s
    V.text(panel,"ZOOM",zx,bottom,s)
    local amount=(75-math.max(20,math.min(75,fov or 60)))/55
    for n=1,12 do panel:drawRect(zx+(n-1)*6*s,bottom+line,4*s,7*s,n/12<=amount and 1 or .35,.93,.95,.85) end
end


-- Mask only the handheld viewport corners; recorded framing stays unchanged.
function V.roundedLens(panel,L,alpha)
    local r=math.max(10,math.floor(math.min(L.w,L.h)*.045))
    local step=r/16
    for i=0,15 do
        local y=i*step
        local inset=r-math.sqrt(math.max(0,r*r-(r-y-step*.5)^2))
        local height=math.ceil(step)
        panel:drawRect(L.x,L.y+y,inset,height,alpha,0,0,0)
        panel:drawRect(L.x+L.w-inset,L.y+y,inset,height,alpha,0,0,0)
        panel:drawRect(L.x,L.y+L.h-y-height,inset,height,alpha,0,0,0)
        panel:drawRect(L.x+L.w-inset,L.y+L.h-y-height,inset,height,alpha,0,0,0)
    end
end
