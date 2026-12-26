CamRecorderDeviceSkin={}
local S=CamRecorderDeviceSkin
-- Compact only the video bay; the side controls retain their native size.
function S.compactX(pixel,left,right,height)
    local ratio=height*4/3/(right-left)
    return function(n)
        return pixel(n<=left and n or n<right and left+(n-left)*ratio or n-(right-left)*(1-ratio))
    end
end
function S.drawShell(panel,L)
    if not L.shell then return end
    local b=L.shellBounds
    if not b or not panel.drawSubTexture then panel:drawTextureScaled(L.shell,0,0,L.width,L.height,1,1,1,1);return end
    local px,xp=L.pixel,L.shellPixel or L.xPixel
    local sourceW=L.shellSourceWidth or b[3]
    local sourceH=L.shellSourceHeight or b[4]
    for _,range in ipairs({{0,b[1]},{b[1],b[2]},{b[2],b[3]}}) do
        local x,stop=range[1],range[2]
        panel:drawSubTexture(L.shell,x*sourceW/b[3],0,(stop-x)*sourceW/b[3],sourceH,xp(x),0,xp(stop)-xp(x),px(b[4]),1,1,1,1)
    end
end
local accent={
    [193]=64,[225]=64,[201]=65,[233]=65,[205]=66,[237]=66,[211]=67,[243]=67,
    [218]=68,[250]=68,[209]=69,[241]=69,[220]=70,[252]=70
}
local icons={power=0,close=1,left=2,right=3,up=4,down=5,play=6,pause=7,
    stop=8,rec=9,pencil=10,trash=11,eject=12,menu=13}
local punctuation=" +%()?!#&_,'.:/-=[]"

local function glyphs(value)
    local result={}
    local i=1
    while i<=#value do
        local c=value:byte(i);i=i+1
        if c==195 and i<=#value then
            c=accent[value:byte(i)+64];i=i+1
        elseif accent[c] then
            c=accent[c]
        else
            if c>=97 and c<=122 then c=c-32 end
            if (c>=48 and c<=57) or (c>=65 and c<=90)
                or (c<128 and punctuation:find(string.char(c),1,true)) then c=c-32
            else c=nil end
        end
        if not c then return end
        result[#result+1]=c
    end
    return result
end

local function advance(size) return math.max(1,math.floor(size*.58+.5)) end

function S.textSize(layout,large)
    return math.max(13,layout.pixel(large and 27 or 21))
end

function S.textWidth(value,size)
    local run=glyphs(value)
    return run and #run*advance(size)
end

function S.text(panel,atlas,value,x,y,width,size,red,green,blue,alpha,center)
    if not atlas or not panel.drawSubTexture then return false end
    local run=glyphs(value)
    if not run then return false end
    local step=advance(size)
    local limit=math.max(0,math.floor(width/step))
    if #run>limit then
        for i=math.max(1,limit-2),limit do run[i]=14 end
    end
    local count=math.min(#run,limit)
    if center then x=x+math.floor((width-count*step)/2) end
    for i=1,count do
        local index=run[i]
        if index~=0 then
            panel:drawSubTexture(atlas,index%16*16,math.floor(index/16)*24,16,24,
                x+(i-1)*step,y,step+1,size,alpha,red,green,blue)
        end
    end
    return true
end

function S.icon(panel,atlas,name,x,y,size,alpha,red,green,blue)
    local index=icons[name]
    if not atlas or index==nil or not panel.drawSubTexture then return end
    panel:drawSubTexture(atlas,index%8*32,192+math.floor(index/8)*32,32,32,
        x,y,size,size,alpha,red,green,blue)
end

function S.track(panel,x,y,w,h,fraction,enabled,dragging,amber)
    fraction=math.max(0,math.min(1,fraction))
    local thumb=math.max(8,math.floor(h*.47))
    local margin=math.floor(thumb/2)
    local rail=math.max(4,math.floor(h*.40))
    local top=y+math.floor((h-rail)/2)
    panel:drawRect(x,top,w,rail,1,.025,.030,.022)
    panel:drawRectBorder(x,top,w,rail,1,.36,.34,.26)
    if w>4 then
        panel:drawRect(x+2,top+2,w-4,rail-3,1,.21,.21,.16)
        local fill=math.floor((w-4)*fraction+.5)
        if enabled and fill>0 then
            panel:drawRect(x+2,top+2,fill,rail-3,1,amber and .82 or .58,amber and .51 or .70,amber and .17 or .36)
            panel:drawRect(x+2,top+2,fill,1,1,amber and 1 or .78,amber and .74 or .85,amber and .33 or .52)
        end
    end
    if not enabled then return end
    local handle=x+math.floor(w*fraction+.5)
    local grip=handle-margin
    local face=dragging and .90 or .74
    panel:drawRect(grip+1,y+2,thumb,h-1,.8,.018,.018,.014)
    panel:drawRect(grip,y,thumb,h,1,.13,.11,.07)
    panel:drawRect(grip+1,y+1,thumb-2,h-2,1,face,face*.92,face*.72)
    panel:drawRect(grip+1,y+1,thumb-2,1,1,.99,.95,.79)
    panel:drawRect(grip+2,y+3,1,h-6,.60,.97,.89,.68)
end

function S.analogLayout(screenW,screenH,mode)
    local compact=mode=="hand"
    local w,h=compact and 780 or 1291.3333,compact and 300 or 941
    local scale=math.min(1,(screenW-24)/w,(screenH-24)/h)
    local function pixel(n) return math.floor(n*scale+.5) end
    local xp=compact and pixel or S.compactX(pixel,60,1258,613)
    return {skin=true,analog=mode,pixel=pixel,xPixel=xp,width=pixel(w),height=pixel(h),
        shellBounds=not compact and {60,1258,1672,941} or nil,
        x=xp(60),y=pixel(116),w=pixel(613)*4/3,h=pixel(613),
        side=xp(1305),sideW=pixel(331),transport=pixel(823),hardware=pixel(775)}
end
function S.tvLayout(screenW,screenH)
    local scale=math.min((screenW-28)/1132.3333,(screenH-28)/704,1.25)
    local function px(n) return math.floor(n*scale+.5) end
    local xp=S.compactX(px,65,944,571)
    return {pixel=px,xPixel=xp,width=xp(1250),height=px(704),shellBounds={65,944,1250,704},shellSourceWidth=1672,shellSourceHeight=941}
end

function S.analogReadout(panel,x,y,w,h,value)
    local L=panel.layout
    local px=L.pixel
    panel:drawRect(px(x),px(y),px(w),px(h),.90,.062,.040,.018)
    panel:drawRectBorder(px(x),px(y),px(w),px(h),1,.30,.22,.12)
    local width=px(w-10)
    local fit=math.floor((math.floor(width/#value)+.49)/.58)
    local size=math.min(px(h-4),S.textSize(L,false),fit)
    S.centerText(panel,value,px(x+5),px(y)+math.floor((px(h)-size)/2),width,size,.96,.64,.23)
end

function S.centerText(panel,value,x,y,width,size,r,g,b)
    if S.text(panel,panel.layout.atlas,value,x,y,width,size,r,g,b,1,true) then return end
    local label=PZVideoPlaybackUI.fit(value,width,UIFont.Small)
    local left=x+math.floor((width-getTextManager():MeasureStringX(UIFont.Small,label))/2)
    panel:drawText(label,left,y,r,g,b,1,UIFont.Small)
end

local function drawCap(button,texture,row,depth,shade)
    local w,h=button.width,button.height
    local edge=math.min(9,math.floor(w/3),math.floor(h/3))
    local middle=w-2*edge
    button:drawSubTexture(texture,0,row,12,64,0,depth,edge,h-2,1,shade,shade,shade)
    button:drawSubTexture(texture,12,row,104,64,edge,depth,middle,h-2,1,shade,shade,shade)
    button:drawSubTexture(texture,116,row,12,64,edge+middle,depth,edge,h-2,1,shade,shade,shade)
end

local function renderButton(button)
    local w,h=button.width,button.height
    local enabled=button.enable~=false
    local pressed=enabled and button.pressed
    local hover=enabled and (button.mouseOver or button.joypadFocused)
    local c=hover and button.backgroundColorMouseOver or button.backgroundColor
    local depth=pressed and 2 or 0
    local layout=button.camcorderLayout
    local selected=button.camcorderLit or (button.camcorderTab and button.target.tab==button.camcorderTab)
    if layout.caps then
        local row=selected and 64 or button.camcorderRed and 128 or 0
        local shade=pressed and .72 or hover and 1 or selected and .98 or enabled and .90 or .70
        drawCap(button,layout.caps,row,depth,shade)
    else
        local shade=pressed and .75 or 1
        if selected then c={r=.27,g=.40,b=.17} end
        button:drawRect(0,2,w,h-2,1,.055,.057,.043)
        button:drawRect(1,depth,w-2,h-2,1,c.r*shade,c.g*shade,c.b*shade)
        button:drawRectBorder(0,depth,w,h-2,1,.48,.45,.34)
    end
    local size=math.min(h-6,button.camcorderTextSize and layout.pixel(button.camcorderTextSize) or S.textSize(layout,true))
    local iconSize=math.min(w-6,h-6,math.max(15,layout.pixel(38)))
    local alpha=enabled and 1 or .45
    local title=button.title or ""
    local icon=button.camcorderGlyph
    local left=4
    if icon=="rewind" or icon=="forward" then
        local arrow=icon=="rewind" and "left" or "right"
        local size=math.floor(iconSize*.8)
        local step=math.floor(size*.56)
        local x,y=math.floor((w-size-step)/2),math.floor((h-size)/2)+depth
        S.icon(button,layout.atlas,arrow,x,y,size,alpha,.98,.91,.73)
        S.icon(button,layout.atlas,arrow,x+step,y,size,alpha,.98,.91,.73)
    elseif icon then
        local titleWidth=S.textWidth(title,size) or getTextManager():MeasureStringX(UIFont.Small,title)
        local total=iconSize+(#title>0 and math.min(w-iconSize-12,titleWidth)+5 or 0)
        left=math.max(3,math.floor((w-total)/2))
        local lit=button.camcorderLit
        S.icon(button,layout.atlas,icon,left,math.floor((h-iconSize)/2)+depth,iconSize,alpha,lit and .72 or .98,lit and 1 or .91,lit and .46 or .73)
        left=left+iconSize+5
    end
    if title~="" then
        local available=w-left-4
        local y=math.floor((h-size)/2)+depth
        if not S.text(button,layout.atlas,title,left,y,available,size,.98,.91,.73,alpha,not icon) then
            local label=PZVideoPlaybackUI.fit(title,available,UIFont.Small)
            local x=icon and left or left+math.floor((available-getTextManager():MeasureStringX(UIFont.Small,label))/2)
            button:drawText(label,x,y,.98,.91,.73,alpha,UIFont.Small)
        end
    end
end

function S.layout(screenW,screenH)
    local scale=math.min(1,(screenW-24)/1286.6157,(screenH-24)/941)
    local function pixel(n) return math.floor(n*scale+.5) end
    local sx=S.compactX(pixel,21.4198,1202.1374,664)
    local function xp(n) return sx(math.min(n,1310)*1220/1310+math.max(0,n-1310)) end
    local top,bottom=pixel(86),pixel(750)
    return {skin=true,pixel=pixel,xPixel=xp,shellPixel=sx,width=sx(1582),height=pixel(941),
        shellBounds={21.4198,1202.1374,1582,941},
        x=xp(23),y=top,w=(bottom-top)*4/3,h=bottom-top,
        side=xp(1320),sideW=xp(1650)-xp(1320),transport=pixel(770),hardware=pixel(830)}
end

function S.place(layout,widget,x,y,w,h)
    local px,py=layout.xPixel,layout.pixel
    local left,width=px(x),px(x+w)-px(x)
    widget:setX(left);widget:setY(py(y))
    widget:setWidth(width);widget:setHeight(py(h))
    widget.originalWidth=width
end

function S.button(layout,widget,x,y,w,h,red)
    S.place(layout,widget,x,y,w,h)
    widget.backgroundColor=red and {r=.42,g=.12,b=.09,a=1} or {r=.18,g=.18,b=.14,a=1}
    widget.backgroundColorMouseOver=red and {r=.61,g=.21,b=.15,a=1} or {r=.31,g=.32,b=.23,a=1}
    widget.borderColor={r=.52,g=.49,b=.37,a=1}
    widget.textColor={r=.93,g=.90,b=.76,a=1}
    if layout.atlas then
        widget.camcorderLayout=layout
        widget.camcorderRed=red
        widget.displayBackground=false
        widget.render=renderButton
    end
    return widget
end

function S.slot(layout,widget,x)
    S.place(layout,widget,x,837,83,83)
    widget.background=false
    widget.backgroundColor={r=.05,g=.06,b=.045,a=0}
    widget.borderColor={r=.56,g=.52,b=.36,a=0}
end
