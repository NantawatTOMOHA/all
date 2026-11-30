-- Project RPG | XP HUD v53: polished, movable, persistent.
-- All numbers come from server-synced RPG_ClientState; the UI grants no XP.
require 'ISUI/ISPanel'
require 'RPG_Client_Commands'
local LevelTable = require 'RPG_Client_LevelTable'
local Config = require 'RPG_Shared_HUDConfig'
local HUD = require 'RPG_Client_HUDOptions'

RPG_XPBar = ISPanel:derive('RPG_XPBar')
RPG_XPBar.instance = nil
HUD.installSkin(RPG_XPBar)

local BASE_W, BASE_H = 372, 64
local lastPlayer=nil
local function clamp(v, a, b)
    return math.max(a, math.min(b, v))
end
local function state()
    return RPG_ClientState and RPG_ClientState.state or nil
end
local function cfg()
    local s=state()
    if not s then return nil end
    s.ui=s.ui or {}
    s.ui.xpbar=s.ui.xpbar or {}
    return s.ui.xpbar
end
local function visibleFromState()
    local c=cfg()
    if c and type(c.visible)=='boolean' then return c.visible end
    return true
end
local function getBounds(w,h)
    local core=getCore()
    local sw,sh=core:getScreenWidth(),core:getScreenHeight()
    return math.max(0,sw-w), math.max(0,sh-h)
end
local function centerBottom(w,h)
    local mx,my=getBounds(w,h)
    return math.floor(mx/2),math.floor(math.max(0,my-8))
end
local function thousands(n)
    n=math.max(0, math.floor(tonumber(n) or 0))
    local s=tostring(n)
    local result=s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    if result:sub(1,1)==',' then result=result:sub(2) end
    return result
end
local function shorten(n)
    n=tonumber(n) or 0
    if n>=1000000 then return string.format('%.2fM',n/1000000) end
    if n>=10000 then return string.format('%.1fK',n/1000) end
    return thousands(n)
end
local function requiredXP(level)
    if LevelTable and LevelTable.GetRequiredXP then
        return tonumber(LevelTable.GetRequiredXP(level)) or 1
    end
    return 1
end
local function maxLevel(level)
    return LevelTable and tonumber(LevelTable.MAX_LEVEL) and level>=tonumber(LevelTable.MAX_LEVEL)
end
local function values(st)
    local level=math.max(1,math.floor(tonumber(st.level) or 1))
    local xp=math.max(0,tonumber(st.xp) or 0)
    local req=math.max(1,requiredXP(level))
    local maxed=maxLevel(level)
    local ratio=maxed and 1 or clamp(xp/req,0,1)
    local sp=math.max(0,math.floor((tonumber(st.skillPoints) or 0)-(tonumber(st.spentPoints) or 0)-(tonumber(st.geneSpentPoints) or 0)))
    local rp=math.max(0,math.floor(tonumber(st.resetPoints) or 0))
    return level,xp,req,ratio,sp,rp,maxed
end

function RPG_XPBar.SetVisible(isVisible)
    local value=isVisible==true
    local c=cfg()
    if c then c.visible=value end
    if RPG_XPBar.instance then
        RPG_XPBar.instance:setVisible(value)
        if value then HUD.touch(RPG_XPBar.instance,5) end
    end
    if RPG_ClientCommands and RPG_ClientCommands.SaveXPBarPos then
        RPG_ClientCommands.SaveXPBarPos({visible=value})
    elseif RPG_ClientCommands and RPG_ClientCommands.SaveXPBar then
        RPG_ClientCommands.SaveXPBar((c and c.x) or 0,(c and c.y) or 0,(c and c.locked) or false,(c and c.scale) or 1)
    end
end
function RPG_XPBar:getSettings()
    return Config.read('xp',cfg())
end
function RPG_XPBar:saveSettings(patch)
    local c=cfg()
    if not c then return false end
    Config.apply('xp',c,patch)
    if Config.finite(patch.x) then c.x=patch.x end
    if Config.finite(patch.y) then c.y=patch.y end
    HUD.touch(self,3)
    if RPG_ClientCommands and RPG_ClientCommands.SaveXPBarPos then
        RPG_ClientCommands.SaveXPBarPos(patch)
    end
    return true
end
function RPG_XPBar:moveTo(name)
    local settings=self:getSettings()
    local w,h=math.floor(BASE_W*settings.scale+0.5),math.floor(BASE_H*settings.scale+0.5)
    local dx,dy=centerBottom(w,h)
    local x,y=HUD.position(name,w,h,dx,dy)
    local mx,my=getBounds(w,h)
    self:saveSettings({x=math.floor(clamp(x,0,mx)),y=math.floor(clamp(y,0,my))})
end
function RPG_XPBar:resetSettings()
    local defaults=Config.defaults('xp')
    defaults.x,defaults.y=centerBottom(BASE_W,BASE_H)
    self:saveSettings(defaults)
end
function RPG_XPBar.ToggleVisible()
    RPG_XPBar.SetVisible(not visibleFromState())
end
function RPG_XPBar:new(x,y,w,h)
    local o=ISPanel:new(x,y,w,h)
    setmetatable(o,self)
    self.__index=self
    o.backgroundColor={r=0,g=0,b=0,a=0}
    o.borderColor={r=0,g=0,b=0,a=0}
    o.moveWithMouse=true
    o.dragging=false
    o.locked=false
    o.smoothRatio=nil
    o.lastLevel=nil
    o.lastXP=nil
    o.flash=0
    o.lastActivity=HUD.now()
    o.revealUntil=o.lastActivity+5
    return o
end

-- The LV medallion is a button; the rest of the XP bar keeps its original drag behavior.
-- Bounds follow the three existing render layouts (expanded, compact, auto-hidden).
function RPG_XPBar:getLevelButtonBounds()
    local w,h=self.width,self.height
    if self.collapsed then
        return math.max(0,w-64),2,math.min(61,w),math.max(0,h-4)
    end
    if w<300 or h<51 then
        return 5,2,55,math.max(0,math.min(18,h-15))
    end
    return 9,9,49,math.max(0,math.min(h-13,46))
end
function RPG_XPBar:isLevelButtonAt(x,y)
    if type(x)~='number' or type(y)~='number' then return false end
    local bx,by,bw,bh=self:getLevelButtonBounds()
    return x>=bx and x<bx+bw and y>=by and y<by+bh
end
function RPG_XPBar:isLevelButtonHovered()
    if not getMouseX or not getMouseY then return false end
    return self:isLevelButtonAt(getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY())
end
function RPG_XPBar:openSkillTree()
    local player=(getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer())
    if not player then return false end
    -- SkillTreeUI already requires the XP bar; lazy loading avoids a circular require.
    if not RPGSkillTreeUI then pcall(require,'RPG_Client_SkillTreeUI') end
    if not RPGSkillTreeUI or type(RPGSkillTreeUI.open)~='function' then return false end
    HUD.touch(self,5)
    if RPGSkillTreeUI.instance then
        RPGSkillTreeUI.instance:setVisible(true)
        RPGSkillTreeUI.instance:bringToTop()
    else
        RPGSkillTreeUI.open(player)
    end
    return true
end

-- Pure render helper: one skin, two responsive arrangements.
-- Tiny scales use an abbreviated one-line header without clipped overlapping labels.
function RPG_XPBar:render()
    ISPanel.render(self)
    local w,h=self.width,self.height
    if w<50 or h<20 then return end
    local st=state()
    local lv,xp,req,ratio,sp,rp,maxed
    if st then
        lv,xp,req,ratio,sp,rp,maxed=values(st)
        if self.smoothRatio==nil then self.smoothRatio=ratio end
        if self.lastLevel~=nil and (lv>self.lastLevel or (lv==self.lastLevel and xp>self.lastXP)) then
            self.flash=lv>self.lastLevel and 1.0 or 0.62
        end
        self.lastLevel,self.lastXP=lv,xp
        local diff=ratio-self.smoothRatio
        self.smoothRatio=self.smoothRatio+diff*0.18
        if math.abs(diff)<0.0008 then self.smoothRatio=ratio end
    else
        self.smoothRatio=nil
        self.lastLevel=nil
        self.lastXP=nil
        self.flash=0
    end
    local shown=clamp(self.smoothRatio or 0,0,1)
    local flash=clamp(self.flash or 0,0,1)
    if self.collapsed then
        HUD.collapsed(self,'XP',st and ('LV '..tostring(lv)) or '...',0.96,0.76,0.35)
        if self.lvButtonPressed or self:isLevelButtonHovered() then
            local x,y,bw,bh=self:getLevelButtonBounds()
            self:drawRectBorder(x,y,bw,bh,0.98,1.00,0.85,0.45)
        end
        return
    end

    -- Blue-black layered HUD glass + gilt trim (no textures or font dependencies).
    -- Three translucent layers compose to the requested background opacity.
    local layer=1-math.sqrt(1-(self.hudOpacity or 0.65))
    ISPanel.drawRect(self,0,0,w,h,layer,0.022,0.030,0.049)
    ISPanel.drawRect(self,2,2,w-4,h-4,layer,0.067,0.078,0.101)
    ISPanel.drawRect(self,3,3,w-6,math.max(1,math.floor(h*0.40)),0.10*(self.hudOpacity or 0.65),0.11,0.125,0.15)
    self:drawRectBorder(0,0,w,h,0.95,0.35,0.29,0.20)
    self:drawRect(2,2,w-4,2,0.94,0.78,0.59,0.25)
    self:drawRect(4,h-3,w-8,1,0.75,0.34,0.27,0.16)
    self:drawRect(0,0,4,4,1,0.96,0.76,0.35)
    self:drawRect(w-4,0,4,4,1,0.96,0.76,0.35)
    self:drawRect(0,h-4,4,4,1,0.96,0.76,0.35)
    self:drawRect(w-4,h-4,4,4,1,0.96,0.76,0.35)

    local compact=w<300 or h<51
    local bx,by,bw,bh
    if compact then
        local left=7
        local y=h<37 and 2 or 4
        local header=st and string.format('LV %d    SP %d  RP %d',lv,sp,rp) or 'PROJECT RPG  /  SYNC...'
        self:drawText(header,left,y,0.98,0.91,0.73,1,UIFont.Small)
        -- Clickable LV region also works in the 75% compact layout.
        local lvX,lvY,lvW,lvH=self:getLevelButtonBounds()
        self:drawRectBorder(lvX,lvY,lvW,lvH,
            (self.lvButtonPressed or self:isLevelButtonHovered()) and 0.98 or 0.46,
            0.98,0.79,0.40)
        if st then
            self:drawTextRight(maxed and 'MAX' or string.format('%d%%',math.floor(ratio*100+0.5)),w-7,y,0.96,0.76,0.37,1,UIFont.Small)
        end
        bx,by,bw,bh=8,h-13,w-16,8
    else
        -- Level medallion and separate information hierarchy.
        local badgeH=math.min(h-13,46)
        HUD.background(self,9,9,49,badgeH,0.10,0.105,0.13,0.5)
        self:drawRectBorder(9,9,49,badgeH,0.95,0.70,0.53,0.23)
        self:drawRect(12,12,43,2,0.75,0.95,0.78,0.38)
        local lvlFont=UIFont.Medium or UIFont.Small
        self:drawTextCentre('LV',33,12,0.81,0.68,0.43,1,UIFont.Small)
        local levelY=math.max(20,math.min(9+badgeH-22,math.floor(h*0.40)))
        self:drawTextCentre(st and tostring(lv) or '--',33,levelY,1,0.94,0.78,1,lvlFont)
        if self.lvButtonPressed or self:isLevelButtonHovered() then
            self:drawRectBorder(9,9,49,badgeH,1,1,0.88,0.45)
            self:drawRect(11,9+badgeH-3,45,2,0.95,1,0.83,0.30)
        end

        self:drawText('E X P E R I E N C E',68,7,0.86,0.81,0.68,1,UIFont.Small)
        self:drawTextRight(st and string.format('SP %d   |   RP %d',sp,rp) or 'PROJECT RPG',w-12,7,0.73,0.85,0.91,1,UIFont.Small)
        local xpLine='Synchronizing...'
        if st then
            xpLine=maxed and 'MAXIMUM LEVEL' or string.format('%s / %s XP',thousands(xp),thousands(req))
            if w<343 then xpLine=string.format('%s / %s XP',shorten(xp),shorten(req)) end
        end
        self:drawText(xpLine,68,26,0.96,0.96,0.92,1,UIFont.Small)
        if st then
            self:drawTextRight(maxed and 'MAX' or string.format('%.1f%%',ratio*100),w-12,26,1,0.78,0.36,1,UIFont.Small)
        end
        bx,by,bw,bh=68,h-16,w-81,11
    end
    bw=math.max(0,bw)
    -- XP track and animated golden progress with a narrow shining leading edge.
    self:drawRect(bx-1,by-1,bw+2,bh+2,0.93,0.23,0.20,0.17)
    self:drawRect(bx,by,bw,bh,1,0.035,0.050,0.070)
    local fill=math.floor(bw*shown+0.5)
    if fill>0 then
        self:drawRect(bx,by,fill,bh,1,0.69,0.43,0.13)
        self:drawRect(bx,by,fill,math.max(1,math.floor(bh/3)),0.98,1.0,0.83,0.43)
        if flash>0 then
            self:drawRect(bx,by,fill,bh,flash*0.44,1,0.96,0.67)
        end
        self:drawRect(bx+math.max(0,fill-2),by,math.min(2,fill),bh,0.80,1,0.94,0.70)
    end
    -- Dividers create the feel of an RPG experience meter without masking progress.
    for i=1,11 do
        local tx=bx+math.floor(bw*i/12)
        self:drawRect(tx,by+2,1,math.max(1,bh-4),0.28,0.04,0.05,0.07)
    end
    self:drawRectBorder(bx-1,by-1,bw+2,bh+2,0.86,0.54,0.41,0.25)
    if flash>0 then self.flash=math.max(0,flash-0.036) end
end

function RPG_XPBar:onMouseDown(x,y)
    if self:isLevelButtonAt(x,y) then
        -- Clicking LV should work while the position is locked and must not drag the HUD.
        self.lvButtonPressed=true
        HUD.touch(self,5)
        self:bringToTop()
        self:setCapture(true)
        return true
    end
    if self.locked then return false end
    -- Even the 24px auto-hidden tab must be draggable. Keep its dimensions
    -- stable until release so the panel cannot jump under the cursor.
    self.dragCollapsed=self.collapsed==true
    self.dragging=true
    self:bringToTop()
    self:setCapture(true)
    return ISPanel.onMouseDown(self,x,y)
end
function RPG_XPBar:onMouseUp(x,y)
    if self.lvButtonPressed then
        self.lvButtonPressed=false
        self:setCapture(false)
        if self:isLevelButtonAt(x,y) then self:openSkillTree() end
        return true
    end
    ISPanel.onMouseUp(self,x,y)
    if self.dragging then
        self.dragging=false
        self:setCapture(false)
        local settings=self:getSettings()
        local fullW=math.floor(BASE_W*settings.scale+0.5)
        local fullH=math.floor(BASE_H*settings.scale+0.5)
        local mx,my=getBounds(fullW,fullH)
        local px=math.floor(clamp(self.x,0,mx))
        -- Stored HUD coordinates are for the expanded bar; the collapsed tab
        -- is visually placed at its lower edge by ensureXPBar().
        local offset=self.dragCollapsed and fullH-24 or 0
        local py=math.floor(clamp(self.y-offset,0,my))
        self:setX(px)
        self:setY(py+offset)
        self.dragCollapsed=nil
        local c=cfg()
        if c then c.x=px; c.y=py end
        self:saveSettings({x=px,y=py})
    end
    return true
end
function RPG_XPBar:onMouseUpOutside(x,y)
    if self.lvButtonPressed then
        self.lvButtonPressed=false
        self:setCapture(false)
        return true
    end
    return self:onMouseUp(x,y)
end
function RPG_XPBar:onRightMouseDown(x,y)
    HUD.touch(self,3)
    return true
end
function RPG_XPBar:onRightMouseUp(x,y)
    return HUD.openMenu(self,'xp')
end

local function ensureXPBar()
    local player=(getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer())
    if not player then return end
    if player~=lastPlayer then
        lastPlayer=player
        if RPG_XPBar.instance then RPG_XPBar.instance:removeFromUIManager();RPG_XPBar.instance=nil end
    end
    if not RPG_XPBar.instance then
        local x,y=centerBottom(BASE_W,BASE_H)
        local bar=RPG_XPBar:new(x,y,BASE_W,BASE_H)
        bar:initialise()
        bar:addToUIManager()
        RPG_XPBar.instance=bar
    end
    local c=cfg()
    if not c then return end
    local settings=Config.read('xp',c)
    local scale=settings.scale
    local w=math.floor(BASE_W*scale+0.5)
    local h=math.floor(BASE_H*scale+0.5)
    local bar=RPG_XPBar.instance
    local now=HUD.now()
    local wantedVisible=visibleFromState()
    -- The existing skill-tree ON/OFF button saves directly to the server.
    -- Detect its OFF -> ON transition and give the player time to customize.
    if wantedVisible and bar.preferredVisible==false then HUD.touch(bar,5) end
    bar.preferredVisible=wantedVisible
    local st=state()
    if st then
        -- Compare values here, since render is skipped when a HUD is hidden.
        -- Cosmetic state pushes do not count as XP activity.
        local lv,xp,_,_,sp,rp=values(st)
        if bar.observedLevel~=lv or bar.observedXP~=xp or bar.observedSP~=sp or bar.observedRP~=rp then
            bar.lastActivity=now
            bar.observedLevel,bar.observedXP,bar.observedSP,bar.observedRP=lv,xp,sp,rp
        end
    end
    local interacting,hovered=HUD.isInteracting(bar,now)
    bar.locked=settings.locked
    bar.moveWithMouse=not bar.locked
    bar.collapsed=(bar.dragging and bar.dragCollapsed==true) or
        (not bar.dragging and (settings.autoHide=='fixed' or (settings.autoHide=='idle' and st~=nil
        and not interacting and now-(bar.lastActivity or now)>=settings.hideDelay)))
    HUD.appearance(bar,settings,hovered)
    bar:setWidth(bar.collapsed and math.min(w,146) or w)
    bar:setHeight(bar.collapsed and 24 or h)
    bar:setVisible(wantedVisible)
    if c.x==nil or c.y==nil then c.x,c.y=centerBottom(w,h) end
    if not bar.dragging then
        local mx,my=getBounds(w,h)
        -- Old 22-pixel HUD positions can be too near the bottom for the new HUD.
        -- Keep custom locations whenever possible; keep the resized HUD onscreen.
        local px,py=math.floor(clamp(tonumber(c.x) or 0,0,mx)),math.floor(clamp(tonumber(c.y) or 0,0,my))
        bar:setX(px)
        bar:setY(py+(bar.collapsed and h-24 or 0))
    end
end
-- Survivor PDA 1.0.4: hidden under the player card (PRPGE_StandaloneHUD) this bar is never drawn: updated twice a
-- second instead of every tick (a player's profiler showed this handler).
local xpTicks=0
require('PRPGE_Tick').Add(function()
    if RPG_XPBar._PRPGE_CARD_44 and RPG_XPBar.instance then
        xpTicks=xpTicks+1
        if xpTicks<30 then return end
    end
    xpTicks=0
    ensureXPBar()
end)
return true
