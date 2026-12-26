require "ISUI/ISPanel"
require "CamRecorderEscape"
require "ISUI/ISButton"
require "CamRecorderFixtures"
CamRecorderInstallationUI={}
local UI=CamRecorderInstallationUI
local Panel=ISPanel:derive("CamRecorderInstallationPanel")
function Panel:close() self:removeFromUIManager();if UI.panel==self then UI.panel=nil end end
function Panel:update()
    ISPanel.update(self)
    if not PZVideoFixtures.accessible(self.camera,self.playerNum,2) then self:close();return end
    local data=self.camera:getModData().pzVideoCamera
    local recording=FixedProbe.recordingActive and FixedProbe.recordingActive(data.id)
    for _,control in ipairs(self.controls) do control:setEnable(not recording) end
end
function Panel:prerender()
    ISPanel.prerender(self)
    self:drawRect(0,0,self.width,40,1,.075,.08,.064)
    self:drawText(CamRecorderText("AdjustInstallation"),14,10,.86,.87,.75,1,UIFont.Medium)
    self:drawText(CamRecorderText("InstallationMove"),14,50,.86,.87,.75,1,UIFont.Small)
    local mount=self.camera:getModData().pzVideoMount
    self:drawText(CamRecorderText("MountHeight",mount.height),14,204,.86,.87,.75,1,UIFont.Small)
    self:drawText(CamRecorderText("MountDepth",mount.depth or 0),14,240,.86,.87,.75,1,UIFont.Small)
end
function UI.open(camera,playerNum)
    if CamRecorderAccess and not CamRecorderAccess.can(camera,"admin",playerNum) then return false end
    if not PZVideoFixtures.accessible(camera,playerNum,2) or PZVideoFixtures.kind(camera)=="floor" then return false end
    if UI.panel then UI.panel:close() end
    local p=Panel:new(24,90,320,326);p:initialise();p.camera=camera;p.playerNum=playerNum;p.controls={};p.moveWithMouse=true
    p.backgroundColor={r=.105,g=.115,b=.09,a=.96};p.borderColor={r=.46,g=.5,b=.36,a=1}
    local function button(x,y,w,title,callback,glyph)
        local b=ISButton:new(x,y,w,34,title,p,callback);b:initialise();p:addChild(b);p.controls[#p.controls+1]=b
        if glyph then
            local texture=getTexture("media/ui/CamRecorderHub/"..glyph..".png")
            function b:render() if texture then self:drawTextureScaled(texture,math.floor((self.width-22)/2),6,22,22,1,.86,.87,.75) end end
        end
        return b
    end
    button(139,76,42,"",function() PZVideoFixtures.nudge(camera,"up",playerNum) end,"up")
    button(89,116,42,"",function() PZVideoFixtures.nudge(camera,"left",playerNum) end,"left")
    button(189,116,42,"",function() PZVideoFixtures.nudge(camera,"right",playerNum) end,"right")
    button(139,156,42,"",function() PZVideoFixtures.nudge(camera,"down",playerNum) end,"down")
    button(200,232,48,"-",function() PZVideoFixtures.adjustDepth(camera,-.02,playerNum) end)
    button(258,232,48,"+",function() PZVideoFixtures.adjustDepth(camera,.02,playerNum) end)
    local close=ISButton:new(14,278,292,34,CamRecorderText("InstallationClose"),p,Panel.close);close:initialise();p:addChild(close)
    CamRecorderEscape.attach(p,Panel.close)
    p:addToUIManager();UI.panel=p;return true
end
