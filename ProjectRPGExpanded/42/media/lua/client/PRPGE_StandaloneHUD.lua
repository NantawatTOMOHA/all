local Skin=require 'PRPGE_Skin'
local PDA=require 'PRPGE_PDA'
-- Expanded, readable external HUDs and an always-available tree launcher.
-- Reuses native state, visibility, dragging and saved preferences. No game rewards.
require 'ISUI/ISPanel'
require 'ISUI/ISButton'
require 'RPG_Client_XPBar'
require 'RPG_Client_HordeHUD'
local Config=require 'RPG_Shared_HUDConfig'
local HUD=require 'RPG_Client_HUDOptions'
local L=require 'PRPGE_Localization'
local Card=require 'PRPGE_PlayerCard'
local Levels=require 'RPG_Client_LevelTable'
local Raid=require 'RPG_Shared_HordeRaid'
local Danger=require 'RPG_Shared_WorldDanger'
local M={}
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function number(v) return math.max(0,math.floor(tonumber(v) or 0)) end
-- Former automatic idle/ready collapse is intentionally retired. Explicit OFF,
-- opacity, size and positioning remain optional and use the native save path.
if not Config._PRPGE_EXPANDED_27 then
 local read=Config.read;local defaults=Config.defaults
 Config.defaults=function(kind) local s=defaults(kind);s.autoHide='off';return s end
 Config.read=function(kind,raw) local s=read(kind,raw);s.autoHide='off';return s end
 Config._PRPGE_EXPANDED_27=true
end
local function rounded(ui,x,y,w,h,r,color,alpha) return Skin.Rounded(ui,x,y,w,h,r,color,alpha) end
-- v0.10.43: each HUD is a small rugged PDA screen in the tree's style.
local function shell(ui,accent,pulse)
 PDA.MiniShell(ui,0,0,ui.width,ui.height,accent,ui.hudOpacity or .9,pulse)
 ui:drawRect(9,12,2,ui.height-24,.9,accent[1],accent[2],accent[3])
end
local function label(ui,value,x,y,right,color,font)
 local fn=right and ui.drawTextRight or ui.drawText
 fn(ui,tostring(value),x,y,color[1],color[2],color[3],1,font or UIFont.Small)
end
local teal=PDA.P.edge;local white=PDA.P.text;local muted=PDA.P.muted
local orange={1,.65,.25}
function M.SPText(n) return string.format(L.Get(n==1 and 'HUDSPReadyOne' or 'HUDSPReady'),n) end
function M.Observe()
 local st=RPG_ClientState and RPG_ClientState.state or {}
 local sp=math.max(0,number(st.skillPoints)-number(st.spentPoints)-number(st.geneSpentPoints))
 local level=math.max(1,number(st.level));local a=M.activity or {}
 if a.level and level<a.level then a.untilTime=nil;a.message=nil end
 if a.level and (sp>(a.sp or 0) or level>a.level) then
  a.at=HUD.now();a.untilTime=a.at+4
  a.message=level>a.level and string.format(L.Get('HUDLevelUp'),level) or L.Get('HUDNewPoints')
 end
 a.sp=sp;a.level=level;M.activity=a;return a
end
local function glow(ui,color,pending,untilTime)
 local now=HUD.now();local event=untilTime and now<untilTime
 if not pending and not event then return end
 local pulse=.5+.5*math.sin(now*3.4)
 local alpha=.20+.30*pulse
 ui:drawRect(12,0,ui.width-24,2,alpha,color[1],color[2],color[3])
 ui:drawRect(12,ui.height-2,ui.width-24,2,alpha,color[1],color[2],color[3])
 ui:drawRect(0,12,2,ui.height-24,alpha,color[1],color[2],color[3])
 ui:drawRect(ui.width-2,12,2,ui.height-24,alpha,color[1],color[2],color[3])
 local x=8+(ui.width-46)*((now*.22)%1)
 ui:drawRect(x,0,30,2,.35+.3*pulse,color[1],color[2],color[3])
end
local Toast=ISPanel:derive('PRPGE_ProgressToast')
function Toast:new(x,y,w)
 local o=ISPanel.new(self,x,y,w,30);o.background=false;o.moveWithMouse=false;return o
end
function Toast:render()
 local a=M.activity;local now=HUD.now()
 -- v0.10.55: no PDA carried in immersive mode: no PDA popups.
 if PRPGE_PDAMode and not PRPGE_PDAMode.Available(getSpecificPlayer and getSpecificPlayer(0)) then return end
 if not a or not a.untilTime or now>=a.untilTime then return end
 local alpha=clamp(math.min(1,(now-a.at)/.15,(a.untilTime-now)/.5),0,1)
 PDA.MiniShell(self,0,0,self.width,30,orange,.95,true,alpha)
 self:drawText(HUD.clip(a.message..' - '..M.SPText(a.sp),self.width-24),12,5,1,.79,.43,alpha,UIFont.Small)
 self:drawRect(8,28,(self.width-16)*clamp((a.untilTime-now)/4,0,1),2,alpha,1,.65,.25)
end
-- World danger plus horde phase for the player card (SP local world, MP mirror).
-- Survivor PDA 1.0.4: computed again at most 4 times a second, on a later frame (it read the danger stage, six
-- settings and the world clock every frame); every caller gets its own copy.
local dangerAt,dangerV=nil,nil
function M.DangerStatus()
 local t=getTimestampMs and getTimestampMs() or nil
 if not (t and dangerAt and dangerV and t>dangerAt and t-dangerAt<250) then dangerV=M.DangerStatusNow();dangerAt=t end
 local c={};for k,v in pairs(dangerV) do c[k]=v end
 return c
end
function M.DangerStatusNow()
 local mp=isMultiplayer and isMultiplayer()
 local st=mp and M.raidState or not mp and Raid.worldState and Raid.worldState() or nil
 local phase,spawned,total,remaining
 if RPG_HordeHUD and RPG_HordeHUD.statusFor then
  local _;_,_,remaining,spawned,total,phase=RPG_HordeHUD.statusFor(st,Raid.worldTime and Raid.worldTime() or 0)
 end
 local d=M.WorldDanger();d.phase=phase;d.spawned=spawned;d.total=total;d.remaining=remaining
 return d
end
function M.WorldDanger()
 local enabled=Danger.enabled();local stage=Danger.stage();local hours=math.max(0,Danger.worldHours())
 local period=math.max(1,Danger.daysPerStage())*24
 local progress=enabled and (stage>=5 and 1 or clamp((hours-(stage-1)*period)/period,0,1)) or 0
 local left=enabled and stage<5 and math.max(0,math.ceil(stage*period-hours)) or 0
 return {enabled=enabled,stage=stage,progress=progress,days=math.floor(left/24),hours=left%24}
end
-- A short stationary left click opens its HUD's details. Native drag/save
-- behavior and right-click settings remain on their existing code paths.
function M.BindHUDClick(class,action)
 if not class or class._PRPGE_CLICK_33 then return end
 local down,up=class.onMouseDown,class.onMouseUp
 local move,outside=class.onMouseMove,class.onMouseMoveOutside
 local right=class.onRightMouseDown
 local function track(self)
  local tap=self._prpgeTap33
  if tap then
   tap.travel=math.max(tap.travel,math.abs(getMouseX()-tap.mx)+math.abs(getMouseY()-tap.my),
    math.abs(self.x-tap.x)+math.abs(self.y-tap.y))
  end
 end
 class.onMouseDown=function(self,x,y)
  self._prpgeTap33={mx=getMouseX(),my=getMouseY(),x=self.x,y=self.y,travel=0}
  HUD.touch(self,3)
  if self.locked then self:setCapture(true) elseif down then down(self,x,y) end
  return true
 end
 class.onMouseMove=function(self,dx,dy)
  track(self)
  if move and not self.locked then return move(self,dx,dy) end
  return self._prpgeTap33~=nil
 end
 class.onMouseMoveOutside=function(self,dx,dy)
  track(self)
  if outside and not self.locked then return outside(self,dx,dy) end
  if move and not self.locked then return move(self,dx,dy) end
  return self._prpgeTap33~=nil
 end
 local function finish(self,x,y,out)
  track(self);local tap=self._prpgeTap33;self._prpgeTap33=nil
  -- Both native outside handlers delegate only to onMouseUp. Calling the
  -- saved implementation directly prevents virtual-dispatch recursion.
  if up then up(self,x,y) end
  if self.locked then self:setCapture(false) end
  if tap and not out and tap.travel<=4 and x>=0 and y>=0 and x<self.width and y<self.height then action(self) end
  return true
 end
 class.onMouseUp=function(self,x,y) return finish(self,x,y,false) end
 class.onMouseUpOutside=function(self,x,y) return finish(self,x,y,true) end
 class.onRightMouseDown=function(self,x,y)
  self._prpgeTap33=nil
  if right then return right(self,x,y) end
  return true
 end
 class._PRPGE_CLICK_33=true
end
function M.Install()
 if RPG_XPBar and not RPG_XPBar._PRPGE_28 then
  RPG_XPBar.render=function(self)
   local st=RPG_ClientState and RPG_ClientState.state or {};local a=M.Observe()
   local lv=a.level;local xp=number(st.xp);local req=Levels.GetRequiredXP(lv);local maxed=lv>=999
   local ratio=maxed and 1 or clamp(xp/math.max(1,req),0,1)
   local w,h=self.width,self.height;shell(self,orange,a.sp>0);glow(self,orange,a.sp>0,a.untilTime)
   local y=math.max(5,math.floor(h*.10));local ready=M.SPText(a.sp)
   local availableWidth=w-38-getTextManager():MeasureStringX(UIFont.Small,L.Get('HUDLevel')..' '..lv)
   if getTextManager():MeasureStringX(UIFont.Small,ready)>availableWidth then ready=tostring(a.sp)..' SP' end
   label(self,L.Get('HUDLevel')..' '..lv,18,y,false,orange,w<300 and UIFont.Small or UIFont.Medium)
   label(self,ready,w-12,y+2,true,a.sp>0 and orange or muted)
   local detail=maxed and L.Get('HUDMax') or (tostring(xp)..' / '..tostring(req)..' '..L.Get('DisplayXP'))
   label(self,HUD.clip(detail,w-94),18,math.floor(h*.44),false,muted)
   label(self,string.format('%d%%',math.floor(ratio*100+.5)),w-12,math.floor(h*.44),true,white)
   local bx,by,bw=18,h-12,w-30
   self.smoothRatio=self.smoothRatio and self.smoothRatio+(ratio-self.smoothRatio)*.18 or ratio
   self:drawRect(bx,by,bw,5,1,.10,.08,.04)
   self:drawRect(bx,by,bw*self.smoothRatio,5,1,orange[1],orange[2],orange[3])
   self._prpgeValues={level=lv,ratio=ratio,sp=a.sp}
  end
  RPG_XPBar._PRPGE_28=true
 end
 if RPG_HordeHUD and not RPG_HordeHUD._PRPGE_28 then
  RPG_HordeHUD.render=function(self)
   local mp=isMultiplayer and isMultiplayer()
   local st=mp and M.raidState or not mp and Raid.worldState and Raid.worldState() or nil
   local _,raidProgress,remaining,spawned,total,phase=RPG_HordeHUD.statusFor(st,Raid.worldTime and Raid.worldTime() or 0)
   local d=M.WorldDanger();local colors={{.39,.79,.51},{.83,.78,.34},{1,.65,.25},{.98,.37,.26},{.95,.24,.36}}
   local color=phase=='active' and {.98,.30,.23} or colors[math.max(1,d.stage)]
   if self._dangerStage and (self._dangerStage~=d.stage or self._raidPhase~=phase and phase=='active') then self._dangerUntil=HUD.now()+5 end
   self._dangerStage=d.stage;self._raidPhase=phase
   local w,h=self.width,self.height;shell(self,color,phase=='active');glow(self,color,phase=='active',self._dangerUntil)
   local right=d.enabled and string.format(L.Get('HUDStageCount'),d.stage) or L.Get('HUDDisabledShort')
   local available=w-40-getTextManager():MeasureStringX(UIFont.Small,right)
   label(self,HUD.clip(L.Get('HUDDanger'),available),18,6,false,white)
   label(self,right,w-12,6,true,color)
   local detail=not d.enabled and L.Get('HUDDangerDisabled') or d.stage>=5 and L.Get('HUDDangerMax')
    or string.format(L.Get('HUDDangerNext'),d.days,d.hours)
   if phase=='active' then detail=string.format(L.Get('HUDHordeActive'),number(spawned),number(total),remaining) end
   label(self,HUD.clip(detail,w-32),18,math.floor(h*.43),false,muted)
   local by=h-11;self:drawRect(18,by,w-30,4,1,.03,.08,.05)
   self:drawRect(18,by,(w-30)*d.progress,4,1,color[1],color[2],color[3])
   self._prpgeValues={phase=phase,stage=d.stage,progress=d.progress,raidProgress=raidProgress,remaining=remaining,spawned=spawned,total=total,enabled=d.enabled}
  end
  RPG_HordeHUD._PRPGE_28=true
 end
 M.BindHUDClick(RPG_XPBar,function() M.Open() end)
 M.BindHUDClick(RPG_HordeHUD,function() M.OpenDangerDetails() end)
 -- The native bars keep running (saved preferences, server sync, the tree's
 -- ON/OFF toggles) but are never shown or clickable: the card draws their data.
 for _,cls in ipairs({RPG_XPBar,RPG_HordeHUD}) do
  if cls and not cls._PRPGE_CARD_44 then
   cls.setVisible=function(self) return ISPanel.setVisible(self,false) end
   if cls.instance then ISPanel.setVisible(cls.instance,false) end
   cls._PRPGE_CARD_44=true
  end
 end
end
-- Keep only controls which still apply to expanded HUDs.
HUD.openMenu=function(bar,kind)
 HUD.touch(bar,3)
 local p=getSpecificPlayer(0);local index=p and p.getPlayerNum and p:getPlayerNum() or 0
 local context=ISContextMenu.get(index,getMouseX(),getMouseY());bar.hudContext=context
 local settings=bar:getSettings()
 local function choice(title,key,rows)
  local opt=context:addOption(title,nil,nil);local menu=ISContextMenu:getNew(context);context:addSubMenu(opt,menu)
  for _,row in ipairs(rows) do
   local item=menu:addOption(row[2],bar,function(target,value) target:saveSettings({[key]=value}) end,row[1]);item.checkMark=settings[key]==row[1]
  end
 end
 choice(HUD.text('Opacity','Background opacity'),'opacity',{{.40,'40%'},{.65,'65%'},{.85,'85%'},{1,'100%'}})
 choice(HUD.text('Size','Size'),'scale',{{.75,'75%'},{1,'100%'},{1.25,'125%'},{1.5,'150%'},{2,'200%'}})
 choice(HUD.text('ContentOpacity','Text opacity'),'contentOpacity',{{.5,'50%'},{.75,'75%'},{1,'100%'}})
 local item=context:addOption(HUD.text('Lock','Lock position'),bar,function(target) target:saveSettings({locked=not target:getSettings().locked}) end);item.checkMark=settings.locked
 local pos=context:addOption(HUD.text('Position','Position'),nil,nil);local menu=ISContextMenu:getNew(context);context:addSubMenu(pos,menu)
 for _,row in ipairs({{'default','DefaultPosition'},{'bottomLeft','BottomLeft'},{'bottomRight','BottomRight'},{'topCenter','TopCenter'}}) do menu:addOption(HUD.text(row[2],row[2]),bar,bar.moveTo,row[1]) end
 context:addOption(HUD.text('Reset','Restore defaults'),bar,bar.resetSettings)
 context:addOption(HUD.text('Hide','Hide bar'),bar,function() if kind=='xp' then RPG_XPBar.SetVisible(false) else RPG_HordeHUD.SetVisible(false) end end)
 return true
end
Events.OnServerCommand.Add(function(module,command,args)
 if module=='RPGSkillTree' and command=='HordeHUDState' and type(args)=='table' then
  M.raidStatePlayer=getSpecificPlayer and getSpecificPlayer(0)
  M.raidState={active=args.active==true,startsAt=tonumber(args.startsAt) or 0,endsAt=tonumber(args.endsAt) or 0,
   nextEligibleAt=tonumber(args.nextEligibleAt) or 0,spawned=number(args.spawned),targetCount=math.max(1,number(args.targetCount)),eligibleKillRolls=number(args.eligibleKillRolls)}
 end
end)
function M.LocalizeDangerPanel(DangerPanel)
if DangerPanel.render and not DangerPanel._PRPGE_TRANSLATED_28 then
 local render=DangerPanel.render
 DangerPanel.render=function(self)
  if Danger.enabled() then return render(self) end
  shell(self,muted)
  label(self,L.Get('HUDDanger'),17,12,false,white,UIFont.Medium)
  label(self,L.Get('HUDDisabledShort'),self.width-17,45,true,muted)
  label(self,L.Get('HUDDangerDisabled'),17,80,false,muted)
 end
 DangerPanel._PRPGE_TRANSLATED_28=true
end
end
M.LocalizeDangerPanel(require 'RPG_Client_WorldDangerPanel')
Skin.InstallNative()
local DangerWindow=ISPanel:derive('PRPGE_DangerDetails')
function DangerWindow:prerender()
 PDA.MiniShell(self,0,0,self.width,self.height,teal,.96)
 self:drawText(L.Get('HUDDanger'),16,12,white[1],white[2],white[3],1,UIFont.Medium)
end
function M.CloseDangerDetails()
 if M.dangerWindow then M.dangerWindow:removeFromUIManager();M.dangerWindow:setVisible(false);M.dangerWindow=nil end
 M.dangerPlayer=nil
end
function M.OpenDangerDetails()
 local player=getSpecificPlayer and getSpecificPlayer(0)
 if not player or player.isDead and player:isDead() then return end
 if M.dangerWindow and M.dangerPlayer==player then M.dangerWindow:setVisible(true);M.dangerWindow:bringToTop();return M.dangerWindow end
 M.CloseDangerDetails()
 local core=getCore();local w=math.min(416,core:getScreenWidth()-16);local h=342
 local win=DangerWindow:new(math.max(8,(core:getScreenWidth()-w)/2),math.max(8,(core:getScreenHeight()-h)/2),w,h)
 win:initialise();win.background=false;win.moveWithMouse=true
 local panel=require('RPG_Client_WorldDangerPanel'):new(12,44,w-24)
 panel.moveWithMouse=false
 win:addChild(panel)
 local close=ISButton:new(w-94,8,80,28,L.Get('Close'),win,function() M.CloseDangerDetails() end)
 close:initialise();close.backgroundColor={r=PDA.P.button[1],g=PDA.P.button[2],b=PDA.P.button[3],a=1};close.backgroundColorMouseOver={r=PDA.P.buttonHover[1],g=PDA.P.buttonHover[2],b=PDA.P.buttonHover[3],a=1};close.borderColor={r=PDA.P.edge[1],g=PDA.P.edge[2],b=PDA.P.edge[3],a=1};close.textColor={r=PDA.P.text[1],g=PDA.P.text[2],b=PDA.P.text[3],a=1}
 win:addChild(close);win.closeButton=close;win.dangerPanel=panel
 M.dangerWindow=win;M.dangerPlayer=player;win:addToUIManager();win:bringToTop()
 return win
end
-- v0.10.47: World danger details are the PDA "World danger" tab. The small
-- window remains only when the PDA cannot be opened right now.
local dangerWindowOpen=M.OpenDangerDetails
function M.OpenDangerDetails()
 local UI=RPGSkillTreeUI;local p=getSpecificPlayer and getSpecificPlayer(0)
 if UI and p then
  local ui=UI.instance
  if ui then
   if PDA.Tab~='danger' then PDA.Tab='danger';PDA.Sound('Key');PDA.Transition(ui,L.Get('TabDanger')) end
   return ui
  end
  local previous=PDA.Tab;PDA.Tab='danger';PDA._nextTab='danger'
  local ok,res=pcall(UI.open,p)
  if ok and res then return res end
  PDA.Tab=previous;PDA._nextTab=nil
 end
 return dangerWindowOpen()
end
local Launcher=ISPanel:derive('PRPGE_TreeLauncher')
function Launcher:new(x,y)
 local o=ISPanel.new(self,x,y,80,80);o.background=false;o.moveWithMouse=false;return o
end
function Launcher:render()
 local hover=HUD.hovered(self);local a=M.Observe();local P=PDA.P
 -- A small hand-held PDA (the tree's device) with a phosphor label strip.
 local pulse=.5+.5*math.sin(HUD.now()*3)
 local halo=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Glow.png')
 if halo and (hover or a.sp>0) then self:drawTextureScaled(halo,-6,-8,92,84,hover and .35 or .18+.12*pulse,P.phosphor[1],P.phosphor[2],P.phosphor[3]) end
 local icon=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_PDALauncher.png')
 if icon then self:drawTextureScaled(icon,4,-10,72,72,1,1,1,1) end
 local text=L.Get('TreeLauncherShort');local tm=getTextManager()
 local scale=math.min(1,70/math.max(1,tm:MeasureStringX(UIFont.Small,text)))
 local tw=tm:MeasureStringX(UIFont.Small,text)*scale+12
 Skin.Rounded(self,40-tw/2,58,tw,20,6,P.rubber,.95)
 Skin.Rounded(self,40-tw/2+1,59,tw-2,18,5,hover and P.buttonHover or P.screen,.95)
 self:drawRect(40-tw/2+4,76,tw-8,1,.8,P.phosphor[1],P.phosphor[2],P.phosphor[3])
 self:drawTextZoomed(text,40-(tw-12)/2,60+(16-tm:MeasureStringY(UIFont.Small,'Ag')*scale)/2,scale,P.accent[1],P.accent[2],P.accent[3],1,UIFont.Small)
 if a.sp>0 then
  local badge=tostring(a.sp)..' SP';local w=math.max(44,getTextManager():MeasureStringX(UIFont.Small,badge)+14)
  rounded(self,math.min(80-w,36),-7,w,24,7,PDA.P.rubber)
  rounded(self,math.min(80-w,36)+1,-6,w-2,22,6,{.42,.24,.05})
  self:drawTextCentre(badge,math.min(80-w,36)+w/2,-4,1,.86,.50,1,UIFont.Small)
 end
 if hover then
  local caption=L.Get('TreeLauncherTip')..' - '..M.SPText(a.sp)
  local w=math.min(getCore():getScreenWidth()-16,getTextManager():MeasureStringX(UIFont.Small,caption)+20)
  local above=self.y>=40;local tx=clamp(self.x+(80-w)/2,8,math.max(8,getCore():getScreenWidth()-w-8))-self.x
  PDA.MiniShell(self,tx,above and -40 or 86,w,30,PDA.P.edge,.96)
  self:drawText(HUD.clip(caption,w-20),tx+10,above and -33 or 93,PDA.P.text[1],PDA.P.text[2],PDA.P.text[3],1,UIFont.Small)
 end
end
function M.Open()
 local player=getSpecificPlayer(0)
 if not player or (player.isDead and player:isDead()) then return end
 RPGSkillTreeUI.open(player)
 if RPGSkillTreeUI.instance then RPGSkillTreeUI.instance:bringToTop();RPGSkillTreeUI.instance._prpgeEntrance=HUD.now() end
end
-- Match native HUD capture, and track absolute mouse movement so dragging
-- continues even after the cursor leaves the icon or a Java move callback is missed.
function Launcher:updateDrag()
 if not self.dragging then return end
 local dx,dy=getMouseX()-self.pressX,getMouseY()-self.pressY
 self.travel=math.max(self.travel or 0,math.abs(dx)+math.abs(dy))
 if self.travel>4 then self:setX(self.originX+dx);self:setY(self.originY+dy) end
end
function Launcher:onMouseDown(x,y)
 self.dragging=true;self.travel=0;self.pressX=getMouseX();self.pressY=getMouseY();self.originX=self.x;self.originY=self.y
 self:bringToTop();self:setCapture(true);return true
end
function Launcher:onMouseMove(dx,dy) self:updateDrag();return self.dragging==true end
function Launcher:onMouseMoveOutside(dx,dy) return self:onMouseMove(dx,dy) end
function Launcher:finishDrag(x,y,outside)
 if not self.dragging then return false end
 self:updateDrag();self.dragging=false;self:setCapture(false)
 if self.travel<=4 and not outside and x>=0 and y>=0 and x<80 and y<80 then M.Open() else
  local core=getCore();self:setX(clamp(self.x,4,math.max(4,core:getScreenWidth()-84)));self:setY(clamp(self.y,4,math.max(4,core:getScreenHeight()-84)))
  local p=getSpecificPlayer(0)
  if p and p.getModData then p:getModData().PRPGE_TreeLauncher={x=self.x,y=self.y} end
 end
 return true
end
function Launcher:onMouseUp(x,y) return self:finishDrag(x,y,false) end
function Launcher:onMouseUpOutside(x,y) return self:finishDrag(x,y,true) end
function M.Ensure()
 M.Install()
 local p=getSpecificPlayer and getSpecificPlayer(0)
 if M.dangerWindow and M.dangerPlayer~=p then M.CloseDangerDetails() end
 if not p then if M.toast then M.toast:removeFromUIManager();M.toast=nil end;M.activity=nil;M.raidState=nil;M.raidStatePlayer=nil;if M.launcher then M.launcher:setCapture(false);M.launcher:removeFromUIManager();M.launcher=nil end;M.player=nil;return end
 if p~=M.player then
  M.activity=nil
  if M.raidStatePlayer~=p then M.raidState=nil end
  M.player=p
 end
 -- v0.10.44: one RPG player card (portrait, level/XP/SP, world danger, PDA
 -- button and popups) replaces the two bars, the launcher and the toast.
 if M.toast then M.toast:removeFromUIManager();M.toast=nil end
 if M.launcher then M.launcher:setCapture(false);M.launcher:removeFromUIManager();M.launcher=nil end
 M.Observe()
 M.card=Card.Ensure(M)
end
if RPGSkillTreeUI and not RPGSkillTreeUI._PRPGE_OPEN_27 then
 local open=RPGSkillTreeUI.open
 RPGSkillTreeUI.open=function(player)
  local result=open(player)
  if RPGSkillTreeUI.instance then RPGSkillTreeUI.instance._prpgeEntrance=HUD.now() end
  return result
 end
 RPGSkillTreeUI._PRPGE_OPEN_27=true
end
M.Launcher=Launcher
M.Install()
require('PRPGE_Tick').Add(M.Ensure,1,'StandaloneHUD')
return M
