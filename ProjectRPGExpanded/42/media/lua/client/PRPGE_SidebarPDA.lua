-- v0.10.110: a PDA button in the vanilla left side panel (ISEquippedItem), under all the others.
-- Same size and style as the vanilla buttons (media/ui/Sidebar/PRPGE/PDA_Off_/PDA_On_<size>.png, the sidebar size
-- option picks 48..128), grey when idle, in colour on hover or while the PDA is open. Animations (off with the PDA's
-- reduced effects): a little press bounce, a soft glow and a pulsing dot when there are unread mails (light blue)
-- or a mission is waiting (red when critical). A click opens the PDA, or closes it with its own animation.
-- Kept as a real ISButton child (the panel's shrinkWrap counts it); placed under the lowest visible vanilla button
-- every frame (the admin / war buttons come and go); one button per panel, re-added when the panel is rebuilt.
require 'ISUI/ISButton'
require 'ISUI/ISEquippedItem'
local L=require 'PRPGE_Localization'
local PDA=require 'PRPGE_PDA'
local B={GAP=15,PRESS=.28}
local Compat=require 'PRPGE_Compat'
-- v0.10.111: Options > Mods > Survivor PDA: the button on or off (on by default)
local option
local function label(key,fb) local ok,s=pcall(getText,key);if ok and type(s)=='string' and s~=key and s~='' then return s end;return fb end
local function register()
 if not PZAPI or not PZAPI.ModOptions then pcall(require,'PZAPI/ModOptions') end
 local api=PZAPI and PZAPI.ModOptions;if not api or not api.create then return end
 local page=api.getOptions and api:getOptions('ProjectRPGExpanded') or nil
 if not page then page=api:create('ProjectRPGExpanded','PDA');page.name=label('UI_PRPGE_ModOptionsTitle','Survivor PDA') end
 option=page.getOption and page:getOption('SidebarPDAButton') or nil
 if not option and page.addTickBox then option=page:addTickBox('SidebarPDAButton',label('UI_PRPGE_SidebarPDAOption','PDA button in the left side panel'),true,label('UI_PRPGE_SidebarPDAOption_Tooltip','')) end
end
pcall(register)
-- v0.10.112: registered again when the Mod Options page was not ready at load (a few tries); without it the
-- choice lives for the session only
local tries,session=0,nil
local function ensure() if not option and tries<5 then tries=tries+1;pcall(register) end;return option end
function B.Enabled()
 ensure()
 if not option or not option.getValue then return session~=false end
 local ok,v=pcall(option.getValue,option);if not ok then return true end   -- 1.0.12: every frame, no new function
 return v~=false
end
-- v0.10.112: on / off from the PDA settings page and the button's own right-click menu
function B.SetEnabled(v)
 ensure();v=v==true
 if option and option.setValue then
  pcall(function() option:setValue(v) end)
  if PZAPI and PZAPI.ModOptions and PZAPI.ModOptions.save then pcall(function() PZAPI.ModOptions:save() end) end
 else session=v end
 return v
end
-- v0.10.112: right-click: the PDA battery (immersive mode). v0.10.113: only the battery - the button is switched
-- off in the settings (PDA settings page, Options > Mods); no menu at all when the world uses no batteries.
-- 1.0.7b: admins (single player: with the admin panel on) also get the admin panel here
function B.Menu(btn)
 local p=getSpecificPlayer and getSpecificPlayer(0);if not p or not ISContextMenu then return nil end
 local Mode=PRPGE_PDAMode;local battery=Mode and Mode.BatteryOn and Mode.BatteryOn()
 local ok,Bat=pcall(require,'PRPGE_PDABattery');battery=battery and ok and type(Bat)=='table' and Bat.AddMenu~=nil
 local okC,Console=pcall(require,'PRPGE_AdminConsole');local admin=okC and type(Console)=='table' and Console.Allowed and Console.Allowed()==true
 if not battery and not admin then return nil end
 local menu=ISContextMenu.get(p.getPlayerNum and p:getPlayerNum() or 0,getMouseX(),getMouseY())
 if battery then pcall(Bat.AddMenu,menu,p) end
 if admin then menu:addOption(label('UI_PRPGE_AdminConsoleOpen','Admin panel'),p,function() Console.Open(p) end) end
 return menu
end
local texCache={}
local function tex(kind,w)
 local k=kind..w;if texCache[k]==nil then texCache[k]=getTexture('media/ui/Sidebar/PRPGE/PDA_'..kind..'_'..w..'.png') or false end
 return texCache[k] or nil
end
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function size(panel)
 local w=48;local ok,v=pcall(function() return panel.mainHand:getWidth() end)
 if ok and tonumber(v) then w=math.floor(tonumber(v)+.5) end
 for _,s in ipairs({48,64,80,96,128}) do if w<=s then return s end end
 return 128
end
local function pdaUI()
 local ui=RPGSkillTreeUI and RPGSkillTreeUI.instance
 if ui and ui._pda and ui._pda.phase~='closing' and not ui._pdaRemoved then return ui end
end
function B.IsOpen() return pdaUI()~=nil end
function B.Toggle(panel)
 local ui=pdaUI()
 if ui and PDA.Close then PDA.Close(ui);return 'close' end
 local ok,H=pcall(require,'PRPGE_StandaloneHUD')
 if ok and type(H)=='table' and H.Open then H.Open();return 'open' end
 local p=panel and panel.chr or getSpecificPlayer(0)
 if RPGSkillTreeUI and RPGSkillTreeUI.open and p then RPGSkillTreeUI.open(p);return 'open' end
end
-- what the button signals: 'critical' (a critical mission waits), 'mission', 'mail' or nil
function B.Signal()
 local M=PRPGE_Mail;if not M then return nil end
 local a=M.MissionAlert and M.MissionAlert();if a=='critical' then return 'critical' end
 if a=='active' then
  for _,x in ipairs(M.story or {}) do if x.state=='active' and not x.waiting then return 'mission' end end
 end
 local ok,n=pcall(function() return M.Unread() end)
 if ok and (tonumber(n) or 0)>0 then return 'mail' end
 return nil
end
local function animated() return not PDA.Animated or PDA.Animated() end
local SKY={.55,.85,1};local RED={1,.25,.2};local GREEN={.35,1,.55}
-- v0.10.111: Minimal Sidebar (auto-hide) fades this button with the others: only when it is in the mod list
-- (PRPGE_Compat); without it the button is the normal one
function B.Fade(btn)
 if not Compat.SidebarAutoHide() then return 1 end
 local a=tonumber(btn._minimalAlpha)
 if a==nil then local p=btn.parent;a=p and tonumber(p.fadeAlpha) end
 if a==nil then return 1 end
 return math.max(0,math.min(1,a))
end
local function render(btn)
 local w,h=btn.width,btn.height;local s=btn.prpgeSize or 48
 local fa=B.Fade(btn);if fa<.01 then return end
 local open=B.IsOpen();local hover=btn:isMouseOver()
 local img=(hover or open) and tex('On',s) or tex('Off',s)
 local t=now();local anim=animated();local scale=1;local lift=0
 if anim and btn.prpgePress then
  local k=(t-btn.prpgePress)/B.PRESS
  if k<1 then scale=1-.14*math.sin(k*math.pi) else btn.prpgePress=nil end
 end
 if anim and hover then lift=-math.abs(math.sin(t*5))*h*.03 end
 if not btn.prpgeSigAt or t-btn.prpgeSigAt>.5 or t<btn.prpgeSigAt then btn.prpgeSigAt=t;btn.prpgeSig=B.Signal() or false end   -- 1.0.12: twice a second
 local sig=btn.prpgeSig or nil;local col=sig=='critical' and RED or (sig=='mission' or sig=='mail') and SKY or GREEN
 local pulse=anim and (.5+.5*math.sin(t*(sig=='critical' and 7 or 3.5))) or 1
 local glow=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Glow.png')
 if glow and (sig or open) then
  local ga=open and .30 or (.12+.20*pulse)
  btn:drawTextureScaled(glow,-w*.12,-h*.12,w*1.24,h*1.24,ga*fa,col[1],col[2],col[3])
 end
 if img then
  local iw,ih=w*scale,h*scale
  btn:drawTextureScaled(img,(w-iw)/2,(h-ih)/2+lift,iw,ih,fa,1,1,1)
 end
 if sig then
  local r=math.max(5,math.floor(h*.13));local cx,cy=w*.80,h*.14
  btn:drawRect(cx-r-1,cy-r-1,2*r+2,2*r+2,.85*fa,0,0,0)
  btn:drawRect(cx-r,cy-r,2*r,2*r,(.6+.4*pulse)*fa,col[1],col[2],col[3])
 end
 if open and anim then   -- a scan line over the screen while the PDA is on
  local k=(t*1.6)%1;btn:drawRect(w*.36,h*(.22+.30*k),w*.30,1,.55*fa,GREEN[1],GREEN[2],GREEN[3])
 end
end
function B.Add(panel)
 if not panel or panel.prpgePDABtn then return panel and panel.prpgePDABtn end
 local s=size(panel);local w,h=s,math.floor(s*.75)
 local btn=ISButton:new(0,0,w,h,'',panel,function(target,button)
  button.prpgePress=now();B.Toggle(target)
 end)
 btn.internal='PRPGE_PDA';btn.prpgeSize=s
 btn:initialise();btn:instantiate();btn:setDisplayBackground(false)
 btn:ignoreWidthChange();btn:ignoreHeightChange()
 btn:setImage(tex('Off',s))
 btn.render=render
 btn.onRightMouseDown=function() return true end
 btn.onRightMouseUp=function(self) B.Menu(self);return true end
 panel:addChild(btn);panel.prpgePDABtn=btn;btn.parent=btn.parent or panel
 if panel.addMouseOverToolTipItem then pcall(panel.addMouseOverToolTipItem,panel,btn,L.Get('SidebarPDATip')) end
 B.Place(panel)
 return btn
end
-- the side panel's own buttons (vanilla ISEquippedItem fields)
local OWN={'invBtn','healthBtn','craftingBtn','buildBtn','movableBtn','searchBtn','zoneBtn','mapBtn','debugBtn','arfBtn','safetyBtn','clientBtn','adminBtn','warManagerBtn'}
local function own(panel,c) for _,k in ipairs(OWN) do if rawget(panel,k)==c then return true end end return false end
-- under the lowest visible button that is the panel's own or sits at or above ours (1.0.8): a button another mod keeps
-- under ours (Companion Dogs) is not counted, else both move under each other every frame until one leaves the screen
function B.Place(panel)
 local btn=panel and panel.prpgePDABtn;if not btn then return end
 local bottom=0;local top=btn.prpgePlaced and btn:getY() or nil
 for _,c in pairs(panel:getChildren()) do
  if c~=btn and c.Type=='ISButton' and c:isVisible() and (top==nil or own(panel,c) or c:getY()<=top) then bottom=math.max(bottom,c:getBottom()) end
 end
 btn.prpgePlaced=true
 if not B.Enabled() then   -- switched off in the options: hidden, the panel back to its vanilla height
  if btn:isVisible() then btn:setVisible(false) end
  if bottom>0 and panel:getHeight()>bottom and panel:getHeight()<=btn:getBottom() then panel:setHeight(bottom) end
  return
 end
 local y=bottom>0 and bottom+B.GAP or 0
 if btn:getY()~=y then btn:setY(y) end
 if panel:getHeight()<btn:getBottom() then panel:setHeight(btn:getBottom()) end
 if panel:getWidth()<btn:getRight() then panel:setWidth(btn:getRight()) end
 local p=panel.chr;local dead=p and p.isDead and p:isDead()
 btn:setVisible(not dead)
end
if not ISEquippedItem._PRPGE_PDA_110 then
 local init=ISEquippedItem.initialise
 ISEquippedItem.initialise=function(self,...)
  local r=init(self,...)
  pcall(B.Add,self)
  return r
 end
 local pre=ISEquippedItem.prerender
 ISEquippedItem.prerender=function(self,...)
  local r=pre(self,...)
  -- 1.0.12 (profiler): placed every 10 frames, at once when the side panel changes height
  local b=self.prpgePDABtn
  if b then b.prpgeN=(b.prpgeN or 0)+1;local h=self.height
   local on=B.Enabled()   -- switched on / off in the options: at once too
   if b.prpgeN>=10 or h~=b.prpgeH or on~=b.prpgeOn then b.prpgeN=0;pcall(B.Place,self);b.prpgeH=self.height;b.prpgeOn=on end
  end
  return r
 end
 ISEquippedItem._PRPGE_PDA_110=true
end
-- panels created before this file loaded (a reload) get their button on the first tick
local function sweep()
 for i=0,3 do
  local ok,d=pcall(getPlayerData,i)
  if ok and d and d.equipped and not d.equipped.prpgePDABtn then pcall(B.Add,d.equipped) end
 end
end
require('PRPGE_Tick').Add(function() if not B.swept then B.swept=true;sweep() end end,1,'SidebarPDA')
Events.OnCreatePlayer.Add(function() B.swept=false end)
PRPGE_SidebarPDA=B
return B
