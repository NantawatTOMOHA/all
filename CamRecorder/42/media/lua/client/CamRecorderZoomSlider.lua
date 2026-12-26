require "ISUI/ISPanel"
CamRecorderZoomSlider=ISPanel:derive("CamRecorderZoomSlider")
local S=CamRecorderZoomSlider
function S:new(x,y,w,h,owner,callback)
    local o=ISPanel.new(self,x,y,w,h)
    o.owner=owner;o.onValueChanged=callback;o.value=15;o.target=15;o.enabled=true
    return o
end
function S:setEnable(value) self.enabled=value==true end
function S:setValue(fov)
    if self.dragging or self.moving then return end
    self.value=75-math.max(20,math.min(75,fov or 60));self.target=self.value
end
function S:point(x)
    self.target=math.max(0,math.min(55,(x-14)/(self.width-28)*55));self.moving=true
end
function S:onMouseDown(x,y)
    if not self.enabled then return false end
    self.dragging=true;self:point(x);return true
end
function S:onMouseMove(dx,dy) if self.dragging then self:point(self:getMouseX()) end end
function S:onMouseMoveOutside(dx,dy) self:onMouseMove(dx,dy) end
function S:onMouseUp(x,y) if self.dragging then self:point(x);self.dragging=false;return true end end
function S:onMouseUpOutside(x,y) return self:onMouseUp(x,y) end
function S:prerender()
    local now=getTimestampMs();local dt=math.max(0,math.min(.1,(now-(self.lastTick or now-16))/1000));self.lastTick=now
    if self.moving and self.enabled then
        local delta=self.target-self.value
        self.value=self.value+delta*math.min(1,dt*14)
        local final=not self.dragging and math.abs(self.target-self.value)<.25
        if final then self.value=self.target;self.moving=false end
        if final or not self.lastSend or now-self.lastSend>=100 then
            local fov=math.floor(75-self.value+.5)
            if fov~=self.sent then self.onValueChanged(self.owner,fov);self.sent=fov;self.lastSend=now end
        end
    end
    local shade=self.enabled and 1 or .35
    local layout=self.owner.layout
    if self.consoleStyle then
        local mid=math.floor(self.height/2)
        local x=14+math.floor((self.width-28)*self.value/55)
        self:drawText("W",0,mid-7,.09,.09,.09,shade,UIFont.Small)
        self:drawText("T",self.width-10,mid-7,.09,.09,.09,shade,UIFont.Small)
        self:drawRect(14,mid-2,self.width-28,4,shade,.29,.29,.29)
        self:drawRect(14,mid+2,self.width-28,1,shade,.98,.98,.98)
        self:drawRect(x-5,mid-9,10,18,1,.64,.64,.64)
        self:drawRect(x-5,mid-9,2,18,1,.96,.96,.96)
        self:drawRect(x+4,mid-8,1,17,1,.30,.30,.30)
        return
    end
    if layout and layout.atlas and self.drawSubTexture then
        local skin=CamRecorderDeviceSkin
        local size=skin.textSize(layout,false)
        local y=math.floor((self.height-size)/2)
        skin.text(self,layout.atlas,"W",0,y,14,size,.93,.89,.73,shade)
        skin.text(self,layout.atlas,"T",self.width-12,y,14,size,.93,.89,.73,shade)
        local trackHeight=math.min(self.height,layout.pixel(30))
        skin.track(self,14,math.floor((self.height-trackHeight)/2),self.width-28,trackHeight,self.value/55,self.enabled,self.dragging)
        return
    else
        self:drawText("W",0,7,.86,.87,.75,shade,UIFont.Small)
        self:drawText("T",self.width-10,7,.86,.87,.75,shade,UIFont.Small)
    end
    self:drawRect(14,self.height/2-2,self.width-28,4,shade*.5,.45,.5,.34)
    local x=14+(self.width-28)*self.value/55
    self:drawRect(14,self.height/2-2,x-14,4,shade,.67,.76,.46)
    self:drawRect(x-4,self.height/2-9,8,18,shade,.86,.87,.75)
end
