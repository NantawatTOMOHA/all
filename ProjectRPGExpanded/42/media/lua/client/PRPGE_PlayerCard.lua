-- v0.10.44: one compact RPG player card replaces the separate level HUD,
-- World Danger HUD and tree launcher. Presentation only: it reads the same
-- client state as the native bars (which stay alive, hidden, for their saved
-- preferences and network sync) and never grants or changes anything.
require 'ISUI/ISPanel'
local PDA=require 'PRPGE_PDA'
local Portrait=require 'PRPGE_Portrait'
local Skin=require 'PRPGE_Skin'
local L=require 'PRPGE_Localization'
local Levels=require 'RPG_Client_LevelTable'
local Compat=require 'PRPGE_Compat'   -- v0.10.113: Knox Inventory (only when it is active)
local C={FILE='PRPGE_HUD_Layout.txt',W=330,H=100}
local P=PDA.P
local path='media/ui/RPGSkillTreeExpanded/'
local ring=getTexture(path..'PRPGE_PDA_Ring.png');local glowTex=getTexture(path..'PRPGE_PDA_Glow.png')
-- v0.10.58: mail notification envelope (closed / open with a letter rising).
local envTex=getTexture(path..'PRPGE_UI_MailEnvelope.png');local envOpenTex=getTexture(path..'PRPGE_UI_MailEnvelopeOpen.png')
local function mail() local ok,M=pcall(require,'PRPGE_MailClient');return ok and type(M)=='table' and M or nil end
-- Unread mail in the inbox (0 without the mail module); the newest unread one.
function C.Unread()
 local M=mail();if not M or not M.inbox then return 0,nil end
 -- v0.10.72: nothing while mail is switched off; hidden trader mails do not count.
 if M.Enabled and not M.Enabled() then return 0,nil end
 -- 1.0.4: reused until a later frame (at most 10 times a second): the card asked every frame
 local t=getTimestampMs and getTimestampMs() or nil
 if t and C._unreadAt and C._unreadBox==M.inbox and t>C._unreadAt and t-C._unreadAt<100 then return C._unreadN,C._unreadLast end
 local n,last=0,nil;for _,m in ipairs(M.inbox) do if not m.r and (not M.Shown or M.Shown(m)) then n=n+1;last=m end end
 C._unreadAt,C._unreadBox,C._unreadN,C._unreadLast=t,M.inbox,n,last
 return n,last
end
-- Open the PDA on CONTACTS (the inbox).
-- v0.10.61: open the PDA on a page (or switch to it when the PDA is already open).
local TAB_KEYS={home='TabHome',tree='TabTree',danger='TabDanger',contacts='TabContacts'}
function C.OpenTab(tab)
 local M=C.Host;local ui=PDA.UI and PDA.UI.instance
 if ui and ui:isVisible() then
  if tab and PDA.Tab~=tab then PDA.Tab=tab;PDA.Sound('Key');if PDA.Transition then PDA.Transition(ui,L.Get(TAB_KEYS[tab] or 'TabTree')) end end
  return true
 end
 PDA._nextTab=tab;if M and M.Open then M.Open() end
 return true
end
function C.OpenMail() return C.OpenTab('contacts') end
local amber={1,.70,.26};local gold={1,.83,.40};local red={1,.32,.26}
local STAGE={{.39,.79,.51},{.83,.78,.34},{1,.65,.25},{.98,.37,.26},{.95,.24,.36}}
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function num(v) return math.max(0,math.floor(tonumber(v) or 0)) end
local function text(key,fallback)
 local ok,s=pcall(getText,'UI_PRPGE_'..key);if ok and type(s)=='string' and s~='UI_PRPGE_'..key then return s end;return fallback
end
local function thousands(n)
 local s=tostring(num(n));local r=s:reverse():gsub('(%d%d%d)','%1,'):reverse()
 if r:sub(1,1)==',' then r=r:sub(2) end;return r
end
----------------------------------------------------------------------------
-- Per-machine layout (position, scale, opacity, lock).
----------------------------------------------------------------------------
local prefs
function C.Prefs()
 if prefs then return prefs end
 prefs={scale=1,opacity=.92,locked=0}
 pcall(function()
  local r=getFileReader and getFileReader(C.FILE,false);if not r then return end
  local line=r:readLine()
  while line do
   local k,v=string.match(line,'^(%a+)=([%d%.%-]+)$');v=tonumber(v)
   if v and v==v then prefs[k]=v end
   line=r:readLine()
  end
  r:close()
 end)
 prefs.scale=clamp(tonumber(prefs.scale) or 1,.75,1.5);prefs.opacity=clamp(tonumber(prefs.opacity) or .92,.4,1)
 return prefs
end
function C.Save()
 local p=C.Prefs()
 pcall(function()
  local w=getFileWriter and getFileWriter(C.FILE,true,false);if not w then return end
  w:write(string.format('scale=%.2f\nopacity=%.2f\nlocked=%d\nbatopen=%d\n',p.scale,p.opacity,p.locked==1 and 1 or 0,p.batopen==1 and 1 or 0))   -- v0.10.114: + the battery panel
  if p.x and p.y then w:write(string.format('x=%d\ny=%d\n',math.floor(p.x),math.floor(p.y))) end
  w:close()
 end)
end
----------------------------------------------------------------------------
-- State shared with the native HUDs.
----------------------------------------------------------------------------
function C.Values()
 local st=RPG_ClientState and RPG_ClientState.state or {}
 local level=math.max(1,num(st.level));local xp=math.max(0,tonumber(st.xp) or 0)
 local req=math.max(1,tonumber(Levels.GetRequiredXP and Levels.GetRequiredXP(level)) or 1)
 local maxed=level>=999
 local sp=math.max(0,num(st.skillPoints)-num(st.spentPoints)-num(st.geneSpentPoints))
 return {level=level,xp=xp,req=req,ratio=maxed and 1 or clamp(xp/req,0,1),sp=sp,maxed=maxed,total=tonumber(st.totalXP)}
end
local function showLevel()
 local st=RPG_ClientState and RPG_ClientState.state;local c=st and st.ui and st.ui.xpbar
 return not (c and c.visible==false)
end
-- v0.10.45: one switch for the whole card (PDA configuration: Player HUD);
-- the danger strip is always part of it.
-- Survivor PDA 1.0.4: a feature switched off shows nothing of itself on the card
local function access() local ok,A=pcall(require,'PRPGE_PDAAccess');return ok and type(A)=='table' and A or nil end
function C.TreeOn() local A=access();return not (A and A.Removed and A.Removed('tree')) end
local function showDanger() local A=access();return not (A and A.Removed and A.Removed('danger')) end   -- 1.0.4: gone with world danger and hordes off
C.ShowLevel=showLevel;C.ShowDanger=showDanger
-- v0.10.112: immersive mode with batteries: the PDA charge (0..1) and whether a battery is in, else nil
function C.Battery(p)
 if not (PRPGE_PDAMode and PRPGE_PDAMode.BatteryOn and PRPGE_PDAMode.BatteryOn()) then return nil end
 local B=PRPGE_PDABattery;if not (B and B.Level) then return nil end
 local ok,lv,has=pcall(B.Level,p);if not ok or lv==nil then return nil end
 return {level=has and math.max(0,math.min(1,tonumber(lv) or 0)) or 0,has=has==true}
end
----------------------------------------------------------------------------
-- The card.
----------------------------------------------------------------------------
local Card=ISPanel:derive('PRPGE_PlayerCard')
C.Card=Card
function Card:new(x,y)
 local o=ISPanel.new(self,x,y,C.W,C.H);o.background=false;o.moveWithMouse=false;o.fx={};o.smooth=nil
 o.keepOnScreen=false
 return o
end
function Card:createChildren()
 -- Live 3D survivor head (vanilla UI3DModel, same calls as the character screen).
 -- v0.10.46: a top-level element kept above the card, because a panel's own
 -- render() paints over its children and hid the portrait in v0.10.45.
 self.portrait=Portrait.New({zoom=21,yOffset=-0.88,relay=true})
end
function Card:scale() return C.Prefs().scale end
-- Layout in unscaled card units.
local function zones(self)
 local s=self:scale()
 return {level={x=100*s,y=4*s,w=(C.W-108)*s,h=68*s},portrait={x=8*s,y=8*s,w=84*s,h=84*s},pda={x=(C.W-58)*s,y=8*s,w=48*s,h=20*s},mail={x=(C.W-96)*s,y=2*s,w=34*s,h=30*s},
  danger={x=100*s,y=76*s,w=(C.W-108)*s,h=18*s}}
end
C.Zones=zones
local function inside(x,y,r) return r and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h end
local function txt(ui,s,x,y,c,font,scale,a) ui:drawTextZoomed(tostring(s),x,y,scale,c[1],c[2],c[3],a or 1,font or UIFont.Small) end
-- Survivor PDA 1.0.4: a text's width and a font's line height are measured once (the card asked Java every frame);
-- the store restarts every 10 s, so a changed game font size is picked up.
local widths,wcount,heights,measuredAt={},{},{},nil
local function fresh()
 local t=getTimestampMs and getTimestampMs() or 0
 if not measuredAt or t<measuredAt or t-measuredAt>10000 then widths,wcount,heights,measuredAt={},{},{},t end
end
local function width(s,font)
 font=font or UIFont.Small;s=tostring(s);fresh()
 local t=widths[font];if not t then t={};widths[font]=t;wcount[font]=0 end
 local w=t[s];if w then return w end
 if wcount[font]>400 then t={};widths[font]=t;wcount[font]=0 end
 w=getTextManager():MeasureStringX(font,s);t[s]=w;wcount[font]=wcount[font]+1
 return w
end
local function lineH(font)
 fresh();local h=heights[font]
 if not h then h=getTextManager():MeasureStringY(font,'Ag');heights[font]=h end
 return h
end
C.Width,C.LineH=width,lineH
-- (1.0.12, 4K / Chinese report) a line's scale fitted to the height of its row too (the fonts grow with the
-- resolution, the card's rows do not)
function C.Tall(font,scale,h) local l=lineH(font);if l and l>0 and l*scale>h then return h/l end;return scale end
-- the survivor's first name, read once a second
local fnP,fnAt,fnV=nil,nil,''
function C.Forename(p)
 local t=getTimestampMs and getTimestampMs() or nil
 if p==fnP and t and fnAt and t>fnAt and t-fnAt<1000 then return fnV end
 local name=''
 if p and p.getDescriptor and p:getDescriptor() then local ok,n=pcall(function() return p:getDescriptor():getForename() end);if ok and n then name=tostring(n) end end
 fnP,fnAt,fnV=p,t,name;return name
end
-- Fit text to a width by shrinking it (every language stays on one line).
local function fit(s,font,maxW,scale) local w=width(s,font)*scale;return w>maxW and scale*maxW/math.max(1,w) or scale end
----------------------------------------------------------------------------
-- v0.10.50: round level badge, a top-level element kept just above the 3D face.
----------------------------------------------------------------------------
local Badge=ISPanel:derive('PRPGE_LevelBadge')
C.Badge=Badge
function Badge:new() local o=ISPanel.new(self,0,0,34,34);o.background=false;o.keepOnScreen=false;o.moveWithMouse=false;o.data={};return o end
function Badge:initialise() ISPanel.initialise(self) end
function Badge:prerender()
 -- Hidden as soon as its card stops drawing it (card hidden, PDA, removed).
 if not self.owner or now()-(self.owner._badgeAt or -10)>.3 then self:setVisible(false) end
end
function Badge:render()
 local d=self.data;local s=d.scale or 1;local w=self.width;local r=w/2
 local rim=d.sp and {amber[1],amber[2]*(.8+.2*(d.pulse or .5)),amber[3]} or gold
 Skin.Rounded(self,0,0,w,w,r,P.rubber,1)
 Skin.Rounded(self,2,2,w-4,w-4,r-2,rim,1)
 Skin.Rounded(self,4,4,w-8,w-8,r-4,{.13,.09,.03},1)
 -- XP progress: a ring of dots filled clockwise from the top.
 local n=20;local filled=d.maxed and n or math.floor((d.ratio or 0)*n+.5)
 for i=0,n-1 do
  local a=-math.pi/2+i/n*math.pi*2;local px,py=r+math.cos(a)*(r-6),r+math.sin(a)*(r-6)
  local on=i<filled
  self:drawRect(px-1,py-1,2,2,on and 1 or .25,on and 1 or .5,on and .86 or .42,on and .45 or .2)
 end
 if (d.flash or 0)>0 then Skin.Rounded(self,4,4,w-8,w-8,r-4,{1,.92,.6},.6*d.flash) end
 local lvl=tostring(d.level or 1);local tm=getTextManager()
 local ls=math.min(s,(w-16)/math.max(1,tm:MeasureStringX(UIFont.Medium,lvl)))
 -- v0.10.51: centred by the engine (drawTextCentre) when not shrunk; the digit
 -- height (not 'Ag') sets the vertical centre.
 local room=w-12;local font=UIFont.Medium
 if tm:MeasureStringX(font,lvl)>room then font=UIFont.Small end
 local hgt=tm:MeasureStringY(font,lvl)
 -- v0.10.52: a leading "1" (narrow glyph, stem on the right) is nudged left.
 local nudge=lvl=='1' and -2 or lvl:sub(1,1)=='1' and -1 or 0
 if tm:MeasureStringX(font,lvl)<=room then self:drawTextCentre(lvl,r+nudge,r-hgt/2,1,.92,.62,1,font)
 else local sc=room/math.max(1,tm:MeasureStringX(font,lvl));txt(self,lvl,r-tm:MeasureStringX(font,lvl)*sc/2,r-hgt*sc/2,{1,.92,.62},font,sc) end
end
-- Clicks and drags on the badge belong to the card.
local function relay(self,name,x,y)
 local c=self.owner;if not c or not c[name] then return false end
 return c[name](c,x+self:getAbsoluteX()-c:getAbsoluteX(),y+self:getAbsoluteY()-c:getAbsoluteY())
end
for _,name in ipairs({'onMouseDown','onMouseUp','onMouseMove','onMouseMoveOutside','onMouseUpOutside','onRightMouseDown','onRightMouseUp'}) do
 Badge[name]=function(self,x,y) return relay(self,name,x,y) end
end
function C.PlaceBadge(card,x,y,size,data)
 local b=card.levelBadge
 if not b then
  b=Badge:new();b:initialise();b:addToUIManager();b.owner=card;card.levelBadge=b
 end
 b.data=data;card._badgeAt=now()
 local ax,ay=card:getAbsoluteX()+x,card:getAbsoluteY()+y
 if b.width~=size then b:setWidth(size);b:setHeight(size) end
 if b.x~=ax or b.y~=ay then b:setX(ax);b:setY(ay) end
 if not b:isVisible() then b:setVisible(true) end
 -- Above the 3D face (which keeps itself above the card).
 local m=card.portrait
 if UIManager and UIManager.getUI and b.javaObject then
  local ok,list=pcall(UIManager.getUI)
  if ok and list and list.indexOf then
   local bi=list:indexOf(b.javaObject)
   local mi=m and m.javaObject and list:indexOf(m.javaObject) or -1
   local ci=card.javaObject and list:indexOf(card.javaObject) or -1
   if bi>=0 and (bi<mi or bi<ci) and b.bringToTop then b:bringToTop() end
  end
 end
end
function C.DropBadge(card)
 local b=card and card.levelBadge;if not b then return end
 card.levelBadge=nil;b.owner=nil;b:setVisible(false)
 pcall(function() b:removeFromUIManager() end)
end
function Card:popup(kind,message,color)
 if kind=='banner' and PDA.Pref and PDA.Pref('popups')==0 then return end
 self.fx[#self.fx+1]={kind=kind,t=now(),message=message,color=color}
 if #self.fx>12 then table.remove(self.fx,1) end
end
function Card:shake(power)
 if PDA.Pref and PDA.Pref('popups')==0 then return end
 self.shakeUntil=now()+.45;self.shakePower=power or 3
end
-- Watch state changes for popups, alerts and sounds.
function Card:observe(v,d)
 local t=now();local prev=self.prev
 if prev and C.TreeOn() then   -- 1.0.4: level, experience and points only with the skill tree
  local gain=(v.total and prev.total and v.total-prev.total) or (v.level==prev.level and v.xp-prev.xp) or 0
  if gain>0 then
   -- Merge rapid gains (several kills) into one rising number.
   local last=self.fx[#self.fx]
   if last and last.kind=='xp' and t-last.t<.6 then last.amount=last.amount+gain;last.t=t
   else self.fx[#self.fx+1]={kind='xp',t=t,amount=gain} end
   self.xpFlash=t;PDA.Sound('HudXP')
  end
  if v.level>prev.level then
   self:popup('banner',string.format(L.Get('HUDLevelUp'),v.level),gold);self:shake(4);self.burst=t
  end
  if v.sp>prev.sp then   -- (skill tree on)
   self:popup('banner',v.sp==1 and text('CardNewPoint','NEW SKILL POINT!') or string.format(text('CardNewPoints','%d SKILL POINTS READY'),v.sp),amber)
   self:shake(3);self.spAlert=t;PDA.Sound('HudSP')
  end
 end
 if prev then
  if d and prev.stage and d.stage>prev.stage then
   self:popup('banner',string.format(L.Get('HUDStageCount'),d.stage),STAGE[math.max(1,math.min(5,d.stage))]);self:shake(5);PDA.Sound('HudDanger')
  end
  if d and d.phase=='active' and prev.phase~='active' then self:popup('banner',text('CardHorde','HORDE INCOMING!'),red);self:shake(6);PDA.Sound('HudDanger') end
  if v.unread>(prev.unread or 0) then
   local M=mail();local who=M and v.lastMail and M.From and M.From(v.lastMail) or ''
   self:popup('banner',text('CardNewMail','NEW MAIL')..(who~='' and (': '..who) or ''),P.accent);self:shake(2);self.mailAt=t
  end
 end
 self.prev={level=v.level,xp=v.xp,total=v.total,sp=v.sp,stage=d and d.stage,phase=d and d.phase,unread=v.unread}
end
----------------------------------------------------------------------------
-- v0.10.114: the PDA battery (immersive mode with batteries): a tab on the HUD's right side with a little battery
-- showing the charge; a click slides a panel out from under the HUD (and back in). The panel has the HUD's own
-- shell and holds a battery standing up - cap on top, ten notches lit from the bottom (one after another as it
-- opens), the top one breathing while the PDA is on and draining - the charge and the time left, and the battery
-- slot: the battery that is in the PDA, as the game's item.
-- Interactive: drag a charged battery from the inventory onto the panel (or onto the tab: it opens) to put it in
-- or swap it; drag the battery out of the slot to take it out (it goes to the inventory with its charge). The same
-- timed actions and server checks as the right-click menu.
-- Green, amber below 35 %, red below 15 % (blinking below 5 %); closed and low, the tab pulses.
----------------------------------------------------------------------------
C.TAB_W,C.TAB_H,C.PANEL,C.SLOT=16,48,136,32
local function batColor(l) return l<.15 and {1,.30,.25} or l<.35 and {1,.70,.26} or {.46,.91,.65} end
local function ease(k) return 1-(1-k)*(1-k) end
function C.BatteryOpen() return C.Prefs().batopen==1 end
function C.SetBatteryOpen(v)
 local p=C.Prefs();local n=v and 1 or 0;if p.batopen==n then return v end
 p.batopen=n;C.Save();if PDA.Sound then pcall(PDA.Sound,'Key') end
 return v
end
function C.ToggleBattery() return C.SetBatteryOpen(not C.BatteryOpen()) end
-- how open the panel is (0 .. 1): glides toward the saved state (a quarter of a second), at once without animations
function C.BatteryK(card,now_)
 local want=C.BatteryOpen() and 1 or 0
 if not PDA.Animated() then card.batK=want;return want end
 local k=card.batK or want;local dt=card.batT and math.max(0,math.min(.1,now_-card.batT)) or 0
 card.batT=now_
 if k<want then k=math.min(want,k+dt*4) elseif k>want then k=math.max(want,k-dt*4) end
 card.batK=k;return k
end
-- what the panel adds to the HUD's width (unscaled)
function C.BatteryWidth(card) return C.TAB_W+C.PANEL*ease(card.batK or (C.BatteryOpen() and 1 or 0)) end
-- the time a battery at this charge lasts, in minutes (the Tactician's device battery life counted)
function C.BatteryMinutes(p,level)
 local M=PRPGE_PDAMode;local mins=M and M.BatteryMinutes and M.BatteryMinutes() or 120
 local f=1
 pcall(function() f=require('PRPGE_TacticianDevices').Factor(require('PRPGE_VanguardCore').GetNodes(p)) end)
 f=tonumber(f) or 1;if f<=0 then f=1 end
 return math.floor(mins*level/f+.5)
end
local function timeText(m)
 local hh,mm=math.floor(m/60),m%60
 local H,Mi=text('BatHours','h'),text('BatMinutes','min')
 if hh>0 then return hh..' '..H..' '..string.format('%02d',mm)..' '..Mi end
 return mm..' '..Mi
end
-- the battery icon of the game (the item's own picture), found once
local batIcon=nil
local function batteryIcon()
 if batIcon==nil then
  batIcon=false
  local t=getTexture and getTexture('Item_Battery')
  if not t then pcall(function() local it=instanceItem and instanceItem('Base.Battery');t=it and it:getTex() end) end
  if t then batIcon=t end
 end
 return batIcon or nil
end
-- a charged battery the game's drag (inventory, loot, Knox's hand-off) is carrying, if any
function C.DragBattery()
 local d=ISMouseDrag and ISMouseDrag.dragging;if type(d)~='table' then return nil end
 local list=d
 if ISInventoryPane and ISInventoryPane.getActualItems then local ok,l=pcall(ISInventoryPane.getActualItems,d);if ok and type(l)=='table' then list=l end end
 local M=PRPGE_PDAMode;local want=M and M.BATTERY_TYPE or 'Base.Battery'
 for _,it in ipairs(list) do
  local ok,ft=pcall(function() return it:getFullType() end)
  if ok and ft==want then return it end
 end
 return nil
end
-- the battery item drawn when the game's picture cannot be found: a cell with its cap, in its charge colour
local function drawBatteryItem(ui,x,y,size,c,level,a)
 local w,h=size*.46,size*.78;local bx,by=x+(size-w)/2,y+(size-h)/2+size*.04
 ui:drawRect(bx+w*.32,by-size*.06,w*.36,size*.07,a,c[1],c[2],c[3])
 ui:drawRectBorder(bx,by,w,h,a,c[1],c[2],c[3]);ui:drawRectBorder(bx+1,by+1,w-2,h-2,a*.6,c[1],c[2],c[3])
 local fh=math.floor((h-6)*math.max(0,math.min(1,level or 1))+.5)
 if fh>0 then ui:drawRect(bx+3,by+h-3-fh,w-6,fh,a*.95,c[1],c[2],c[3]) end
end
local function batteryApi() local ok,B=pcall(require,'PRPGE_PDABattery');return ok and type(B)=='table' and B or nil end
local function say(p,s) if p and HaloTextHelper and HaloTextHelper.addTextWithArrow and HaloTextHelper.getColorRed then pcall(HaloTextHelper.addTextWithArrow,p,s,false,HaloTextHelper.getColorRed()) end end
-- a battery dropped on the panel: in (or in place of the one there), after the same checks as the menu
function C.DropBattery(card,p,b)
 local B=batteryApi();local M=PRPGE_PDAMode;if not (B and M and p and b) then return false end
 local pda=M.Best(p);if not pda then return false end
 if B.Carried and not B.Carried(p,b) then say(p,text('BatCarryFirst','Put the battery in your inventory first'));if PDA.Sound then pcall(PDA.Sound,'Deny') end;return false end
 local ok,c=pcall(function() return b:getCurrentUsesFloat() end)
 if not ok or not tonumber(c) or c<=0 then say(p,text('BatDead','That battery is empty'));if PDA.Sound then pcall(PDA.Sound,'Deny') end;return false end
 local _,has=M.Charge(pda)
 return B.Queue(p,pda,has and 'Swap' or 'Insert',b)
end
function C.RemoveBattery(card,p)
 local B=batteryApi();local M=PRPGE_PDAMode;if not (B and M and p) then return false end
 local pda=M.Best(p);if not pda then return false end
 local _,has=M.Charge(pda);if not has then return false end
 return B.Queue(p,pda,'Remove')
end
-- every frame (from Ensure): a battery the game's drag carries, let go over the panel or the tab
function C.WatchDrop(card,p)
 local down=isMouseButtonDown and isMouseButtonDown(0)==true
 if down then
  local b=C.DragBattery();card._dragBat=b
  if b and card:isVisible() then
   -- held over the closed tab for a moment: the panel opens to take it
   local mx,my=getMouseX()-card:getAbsoluteX(),getMouseY()-card:getAbsoluteY()
   if card._batTab and mx>=card._batTab.x and my>=card._batTab.y and mx<card._batTab.x+card._batTab.w and my<card._batTab.y+card._batTab.h then
    card._tabHover=card._tabHover or now()
    if now()-card._tabHover>.35 and not C.BatteryOpen() then C.SetBatteryOpen(true) end
   else card._tabHover=nil end
  end
  return nil
 end
 card._tabHover=nil
 local b=card._dragBat;card._dragBat=nil
 if not b or not card:isVisible() then return nil end
 local mx,my=getMouseX()-card:getAbsoluteX(),getMouseY()-card:getAbsoluteY()
 local z=card._batDrop
 if z and mx>=z.x and my>=z.y and mx<z.x+z.w and my<z.y+z.h then return C.DropBattery(card,p,b) end
 return nil
end
local function drawBattery(self,ox,oy,w,h,s,t,op)
 local bat=self._bat;self._batTab,self._batZone,self._batSlot,self._batDrop=nil,nil,nil,nil
 if not bat then return end
 self.batShown=self.batShown and self.batShown+(bat.level-self.batShown)*.08 or bat.level
 local lv=math.max(0,math.min(1,self.batShown))
 local k=C.BatteryK(self,t);local e=ease(k)
 local bc=batColor(bat.level);local on=bat.level>=.05 or math.floor(t*3)%2==0
 local pct=bat.has and (math.floor(bat.level*100+.5)..'%') or '--'
 local open=PDA.UI and PDA.UI.instance~=nil
 local carrying=self._dragBat~=nil
 local mx,my=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
 local pw=C.PANEL*s*e
 -- the panel: the HUD's shell, coming out from under its right edge
 if pw>4*s then
  local px,py,ph=ox+w-8*s,oy+8*s,h-16*s
  PDA.MiniShell(self,px,py,pw+8*s,ph,carrying and P.accent or P.edge,op,carrying)
  local a=math.max(0,math.min(1,(e-.45)/.55))
  if a>0 then
   -- the battery standing up: cap, outline, ten notches
   local bw,bh=18*s,ph-22*s;local bx,by=px+16*s,py+13*s
   local cw=8*s
   Skin.Rounded(self,bx+(bw-cw)/2,by-5*s,cw,6*s,2,P.edge,a)
   Skin.Rounded(self,bx,by,bw,bh,4,P.edge,a)
   Skin.Rounded(self,bx+2*s,by+2*s,bw-4*s,bh-4*s,3,{.02,.05,.035},a)
   local n=10;local gap=2*s;local y0,y1=by+4*s,by+bh-4*s;local ch=(y1-y0-(n-1)*gap)/n
   local lit=math.floor(lv*n+.5);if bat.has and bat.level>0 and lit==0 then lit=1 end
   local shown=math.min(lit,math.floor(a*n+.5))          -- the notches light one after another as it opens
   for i=1,n do
    local yy=y1-i*ch-(i-1)*gap;local f=i<=shown and on
    local al=a
    if f and i==lit and open and PDA.Animated() then al=a*(.65+.35*math.sin(t*4)) end   -- draining: the top one breathes
    self:drawRect(bx+4*s,yy,bw-8*s,ch,f and al or a,f and bc[1] or .09,f and bc[2] or .14,f and bc[3] or .11)
   end
   -- the battery slot: the battery in the PDA, as the game's item; empty: a dashed well
   local ss=C.SLOT*s;local sx,sy=px+pw-ss-2*s,py+(ph-ss)/2
   local overSlot=mx>=sx-ox and my>=sy-oy and mx<sx-ox+ss and my<sy-oy+ss
   local glow=carrying and (.55+.45*math.sin(t*6)) or (overSlot and .9 or .6)
   Skin.Rounded(self,sx,sy,ss,ss,5,{.02,.05,.035},a)
   local sc=carrying and P.accent or P.edge
   self:drawRectBorder(sx,sy,ss,ss,glow*a,sc[1],sc[2],sc[3])
   if bat.has and not self.batDrag then
    local ic=batteryIcon()
    if ic then self:drawTextureScaled(ic,sx+4*s,sy+4*s,ss-8*s,ss-8*s,a,1,1,1) else drawBatteryItem(self,sx+2*s,sy+2*s,ss-4*s,bc,lv,a) end
   else
    for i=0,3 do self:drawRect(sx+ss/2-1*s,sy+8*s+i*4*s,2*s,2*s,a*.8,sc[1],sc[2],sc[3]) end   -- a dotted line: put one here
    self:drawRect(sx+8*s,sy+ss/2-1*s,ss-16*s,2*s,a*.8,sc[1],sc[2],sc[3])
   end
   self._batSlot={x=sx-ox,y=sy-oy,w=ss,h=ss}
   -- the charge and the time left
   local tx=bx+bw+9*s;local tw=sx-6*s-tx
   if tw>8*s then
    local th=lineH(UIFont.Small)
    local ls=fit('PDA',UIFont.Small,tw,s*.8);txt(self,'PDA',tx,by-2*s,P.muted,UIFont.Small,ls,a)
    local ps=fit(pct,UIFont.Medium,tw,s);txt(self,pct,tx,by+th*s*.8+2*s,bc,UIFont.Medium,ps,a)
    if bat.has then
     local left=timeText(C.BatteryMinutes(getSpecificPlayer and getSpecificPlayer(0),bat.level))
     local ms=fit(left,UIFont.Small,tw,s*.85);txt(self,left,tx,by+bh-th*ms,P.muted,UIFont.Small,ms,a)
    end
   end
  end
 end
 -- the tab: always on the right edge (the HUD's, or the open panel's); a little battery and an arrow
 local tw,th=C.TAB_W*s,C.TAB_H*s;local tx=ox+w+pw-1*s;local ty=oy+(h-th)/2
 local hov=mx>=tx-ox and my>=ty-oy and mx<tx-ox+tw and my<ty-oy+th
 local low=bat.level<.15 and k<.01 and PDA.Animated()
 Skin.Rounded(self,tx,ty,tw,th,5,P.rubber,1)
 Skin.Rounded(self,tx+2*s,ty+2*s,tw-4*s,th-4*s,4,(hov or carrying) and P.buttonHover or P.button,1)
 local ec=(low and bc) or (carrying and P.accent) or P.edge
 self:drawRectBorder(tx+2*s,ty+2*s,tw-4*s,th-4*s,(low or carrying) and (.55+.45*math.sin(t*5)) or .7,ec[1],ec[2],ec[3])
 local gx,gy,gw,gh=tx+5*s,ty+9*s,tw-10*s,18*s
 self:drawRect(gx+gw*.3,gy-2*s,gw*.4,2*s,1,bc[1],bc[2],bc[3])
 self:drawRectBorder(gx,gy,gw,gh,1,bc[1],bc[2],bc[3])
 local fh=math.floor((gh-4*s)*lv+.5);if on and fh>0 then self:drawRect(gx+2*s,gy+gh-2*s-fh,gw-4*s,fh,.95,bc[1],bc[2],bc[3]) end
 local cx,cy=tx+tw/2,ty+th-12*s;local dir=k>.5 and -1 or 1
 for i=0,3 do
  local xx=cx+dir*(i-2)*s
  self:drawRect(xx,cy-3*s+i*s,1*s,1*s,1,P.edge[1],P.edge[2],P.edge[3]);self:drawRect(xx,cy+3*s-i*s,1*s,1*s,1,P.edge[1],P.edge[2],P.edge[3])
 end
 self._batTab={x=tx-ox,y=ty-oy,w=tw,h=th}
 self._batZone={x=w-8*s,y=8*s,w=pw+8*s+tw,h=h-16*s,pct=pct}
 self._batDrop=self._batZone
 -- the battery being dragged out of the slot, at the mouse
 if self.batDrag then
  local ic=batteryIcon();local ds=C.SLOT*s
  if ic then self:drawTextureScaled(ic,mx-ds/2,my-ds/2,ds,ds,.9,1,1,1) else drawBatteryItem(self,mx-ds/2,my-ds/2,ds,batColor(bat.level),bat.level,.9) end
 end
end
C.DrawBattery=drawBattery
-- the slot pressed: the battery is picked up (not the HUD); let go away from the slot: it is taken out
function C.BatteryPress(card,x,y)
 local z=card._batSlot
 if not (z and card._bat and card._bat.has and x>=z.x and y>=z.y and x<z.x+z.w and y<z.y+z.h) then return false end
 card.batDrag={x=getMouseX(),y=getMouseY()};card:setCapture(true)
 return true
end
function C.BatteryRelease(card)
 local d=card.batDrag;if not d then return false end
 card.batDrag=nil;card:setCapture(false)
 local x,y=getMouseX()-card:getAbsoluteX(),getMouseY()-card:getAbsoluteY()
 local z=card._batSlot
 local moved=math.abs(getMouseX()-d.x)+math.abs(getMouseY()-d.y)
 local back=z and x>=z.x and y>=z.y and x<z.x+z.w and y<z.y+z.h
 if moved>6 and not back then C.RemoveBattery(card,getSpecificPlayer and getSpecificPlayer(0)) end
 return true
end
function Card:render()
 local M=C.Host;local v=C.Values();local d=M and M.DangerStatus and M.DangerStatus() or nil
 v.unread,v.lastMail=C.Unread()
 self:observe(v,d)
 local s=self:scale();local t=now();local w,h=C.W*s,C.H*s
 -- Shake: brief decaying jitter after alerts.
 local ox,oy=0,0
 if self.shakeUntil and t<self.shakeUntil and PDA.Animated() then
  local k=(self.shakeUntil-t)/.45;local pw=(self.shakePower or 3)*k
  ox=math.sin(t*90)*pw;oy=math.cos(t*73)*pw*.6
 end
 self.ox,self.oy=ox,oy
 local op=C.Prefs().opacity;local hover=require('RPG_Client_HUDOptions').hovered(self)
 local spOn=v.sp>0;local pulse=PDA.Animated() and .5+.5*math.sin(t*4) or .5
 -- Device body.
 drawBattery(self,ox,oy,w,h,s,t,op)   -- v0.10.114: under the HUD's shell, so the panel slides out from beneath it
 PDA.MiniShell(self,ox,oy,w,h,spOn and amber or P.edge,op,spOn)
 -- Portrait well with level-coloured rim; amber when points are waiting.
 local z=zones(self);local pr=z.portrait
 local rim=spOn and {amber[1],amber[2]*(.8+.2*pulse),amber[3]} or P.edge
 Skin.Rounded(self,pr.x+ox-2,pr.y+oy-2,pr.w+4,pr.h+4,9,rim,1)
 Skin.Rounded(self,pr.x+ox,pr.y+oy,pr.w,pr.h,8,{.02,.05,.035},1)
 if glowTex then self:drawTextureScaled(glowTex,pr.x+ox,pr.y+oy+pr.h*.15,pr.w,pr.h,.25,P.phosphor[1],P.phosphor[2],P.phosphor[3]) end
 if self.portrait then
  if PDA.Pref and PDA.Pref('portrait')==0 then
   -- 3D head off (Settings): the survivor's initials in the well instead.
   Portrait.Hide(self.portrait)
   local pl=getSpecificPlayer and getSpecificPlayer(0);local d=pl and pl.getDescriptor and pl:getDescriptor()
   local ini=d and ((tostring(d:getForename() or ''):sub(1,1))..(tostring(d:getSurname() or ''):sub(1,1))) or '?'
   local c=P.accent;local f=UIFont.Large;local tw=getTextManager():MeasureStringX(f,ini);local th=getTextManager():MeasureStringY(f,ini)
   self:drawText(ini,pr.x+ox+(pr.w-tw)/2,pr.y+oy+(pr.h-th)/2,c[1],c[2],c[3],1,f)
  else
   Portrait.Place(self.portrait,self,pr.x+ox+4*s,pr.y+oy+4*s,pr.w-8*s,pr.h-8*s,op)
  end
 end
 if self.burst and t-self.burst<.8 and ring then
  local k=(t-self.burst)/.8;local r=pr.w*(.5+k)
  self:drawTextureScaled(ring,pr.x+pr.w/2+ox-r,pr.y+pr.h/2+oy-r,r*2,r*2,(1-k)*.9,gold[1],gold[2],gold[3])
 end
 if self.spAlert and t-self.spAlert<1.2 and ring then
  local k=(t-self.spAlert)/1.2;local r=pr.w*(.45+.8*k)
  self:drawTextureScaled(ring,pr.x+pr.w/2+ox-r,pr.y+pr.h/2+oy-r,r*2,r*2,(1-k)*.8,amber[1],amber[2],amber[3])
 end
 -- Level badge on the portrait corner: its own element above the 3D face (v0.10.50).
 local bs=34*s;local bx,by=pr.x+pr.w-bs+8*s+ox,pr.y+pr.h-bs+8*s+oy
 if not C.TreeOn() then if self.levelBadge then self.levelBadge:setVisible(false) end else   -- 1.0.4: no level badge without the skill tree
 C.PlaceBadge(self,bx,by,bs,{level=v.level,ratio=v.ratio,maxed=v.maxed,sp=spOn,pulse=pulse,scale=s,
  flash=self.burst and t-self.burst<.8 and 1-(t-self.burst)/.8 or 0})
 end
 -- Right column.
 local x0=100*s+ox;local right=(C.W-10)*s+ox;local y=10*s+oy
 local pz=z.pda
 Skin.Rounded(self,pz.x+ox,pz.y+oy,pz.w,pz.h,6,hover and inside(getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY(),pz) and P.buttonHover or P.button,1)
 self:drawRectBorder(pz.x+ox,pz.y+oy,pz.w,pz.h,.7,P.edge[1],P.edge[2],P.edge[3])
 txt(self,'PDA',pz.x+ox+pz.w/2-width('PDA')*s/2,pz.y+oy+(pz.h-lineH(UIFont.Small)*s)/2,P.accent,UIFont.Small,s)
 local name='';local p=getSpecificPlayer and getSpecificPlayer(0)
 if p then name=C.Forename(p) end   -- 1.0.4: read once a second
 -- Rows (unscaled): 8 title | 31 name + SP chip | 52 XP bar | 62 XP numbers | 76 danger.
 local th=lineH(UIFont.Small)
 if showLevel() and C.TreeOn() then   -- 1.0.4: without the skill tree the name takes the title row
  local title=L.Get('HUDLevel')..' '..v.level;local tmax=(v.unread>0 and z.mail.x or pz.x)+ox-x0-8*s
  txt(self,title,x0,y-3*s,P.text,UIFont.Medium,C.Tall(UIFont.Medium,fit(title,UIFont.Medium,tmax,s),23*s))
  -- Skill points chip (right) and survivor name (left, whatever space remains).
  local spText=spOn and string.format(L.Get(v.sp==1 and 'HUDSPReadyOne' or 'HUDSPReady'),v.sp) or '0 SP'
  local cs=C.Tall(UIFont.Small,fit(spText,UIFont.Small,(right-x0)*.62,s*.92),16*s)
  local cw=width(spText)*cs+12*s;local cy=31*s+oy;local chH=17*s
  Skin.Rounded(self,right-cw,cy,cw,chH,5,spOn and {.30+.12*pulse,.17+.06*pulse,.04} or P.row,1)
  txt(self,spText,right-cw+6*s,cy+(chH-th*cs)/2,spOn and amber or P.muted,UIFont.Small,cs)
  if name~='' then
   local avail=right-cw-x0-8*s
   if avail>20*s then local ns=C.Tall(UIFont.Small,fit(name,UIFont.Small,avail,s*.9),16*s);txt(self,name,x0,cy+(chH-th*ns)/2,P.muted,UIFont.Small,ns) end
  end
  -- XP bar with smoothing, ticks and a flash on each gain.
  local bxw=right-x0;local byy=52*s+oy
  self.smooth=self.smooth and self.smooth+(v.ratio-self.smooth)*.15 or v.ratio
  self:drawRect(x0,byy,bxw,7*s,1,.04,.06,.04)
  self:drawRect(x0,byy,bxw*self.smooth,7*s,1,amber[1],amber[2],amber[3])
  if self.xpFlash and t-self.xpFlash<.4 then self:drawRect(x0,byy,bxw*self.smooth,7*s,(1-(t-self.xpFlash)/.4)*.8,1,.95,.75) end
  for i=1,9 do self:drawRect(x0+bxw*i/10,byy,1,7*s,.35,0,0,0) end
  self.xpEnd={x=x0+bxw*self.smooth,y=byy}
  local detail=v.maxed and L.Get('HUDMax') or (thousands(v.xp)..' / '..thousands(v.req)..' XP')
  local pct=v.maxed and '' or (math.floor(v.ratio*100+.5)..'%')
  local ps=C.Tall(UIFont.Small,s*.85,14*s);local pw=width(pct)*ps
  txt(self,detail,x0,61*s+oy,P.muted,UIFont.Small,fit(detail,UIFont.Small,bxw-pw-10*s,ps))
  if pct~='' then txt(self,pct,right-pw,61*s+oy,amber,UIFont.Small,ps) end
 else
  local title=name~='' and name or 'PDA'
  txt(self,title,x0,y,P.text,UIFont.Medium,fit(title,UIFont.Medium,(v.unread>0 and z.mail.x or pz.x)+ox-x0-8*s,s))
 end
 -- v0.10.58: unread mail. Stays until every mail is read (PDA, CONTACTS).
 if v.unread>0 and envTex then
  local mz=z.mail;local anim=PDA.Animated();local mx0,my0=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
  local hov=hover and inside(mx0,my0,mz)
  local bob=anim and math.sin(t*3.2)*1.6*s or 0;local tilt=anim and math.sin(t*1.7)*.6*s or 0
  local fresh=self.mailAt and t-self.mailAt<2.4
  local open=anim and (fresh and math.floor((t-self.mailAt)*3)%2==0 or (t%3.4)<.45)
  local es=mz.h*(hov and 1.12 or 1);local ex=mz.x+ox+(mz.w-es)/2+tilt;local ey=mz.y+oy+(mz.h-es)/2+bob
  local glow=anim and (.35+.25*math.sin(t*4)) or .3
  if glowTex then self:drawTextureScaled(glowTex,ex-es*.3,ey-es*.2,es*1.6,es*1.4,glow,P.accent[1],P.accent[2],P.accent[3]) end
  self:drawTextureScaled(open and envOpenTex or envTex,ex,ey,es,es,1,1,1,1)
  if fresh and ring then
   local k=(t-self.mailAt)/2.4;local r=es*(.5+1.1*k)
   self:drawTextureScaled(ring,ex+es/2-r,ey+es/2-r,r*2,r*2,(1-k)*.9,P.accent[1],P.accent[2],P.accent[3])
  end
  -- Unread count: a red bubble on the corner.
  local cnt=v.unread>99 and '99+' or tostring(v.unread);local cs=s*.8;local cw=math.max(15*s,width(cnt)*cs+8*s);local ch=14*s
  local cx,cy=ex+es-cw*.6,ey-ch*.25
  local pop=fresh and anim and 1+.25*math.max(0,1-(t-self.mailAt)*2) or 1
  Skin.Rounded(self,cx-(pop-1)*cw/2,cy-(pop-1)*ch/2,cw*pop,ch*pop,ch*pop/2,{.86,.18,.15},1)
  txt(self,cnt,cx+(cw-width(cnt)*cs)/2,cy+(ch-lineH(UIFont.Small)*cs)/2,{1,1,1},UIFont.Small,cs)
 end
 -- World danger strip: five stage pips, stage label, countdown or horde.
 if showDanger() and d then
  local dz=z.danger;local dx,dy=dz.x+ox,dz.y+oy
  local active=d.phase=='active';local col=active and red or STAGE[math.max(1,math.min(5,d.stage))]
  for i=1,5 do
   local on=d.enabled and i<=d.stage;local c=STAGE[i]
   local a=active and on and (.5+.5*math.sin(t*9)) or 1
   self:drawRect(dx+(i-1)*12*s,dy+5*s,9*s,9*s,on and a or .25,on and c[1] or .3,on and c[2] or .3,on and c[3] or .3)
  end
  local info=not d.enabled and L.Get('HUDDisabledShort') or active and string.format(L.Get('HUDHordeActive'),num(d.spawned),num(d.total),d.remaining or '')
   or d.stage>=5 and L.Get('HUDDangerMax') or string.format(L.Get('HUDDangerNext'),d.days,d.hours)
  local ix=dx+64*s;local is=C.Tall(UIFont.Small,fit(info,UIFont.Small,dz.w-64*s,s*.85),19*s)
  txt(self,info,ix,dy+(20*s-lineH(UIFont.Small)*is)/2,active and red or col,UIFont.Small,is)
 end
 -- Popups: floating XP numbers and alert banners above the card.
 local keep={}
 for _,f in ipairs(self.fx) do
  local age=t-f.t
  if f.kind=='xp' and age<1.2 then
   -- Rises from the end of the XP bar to above the card, fading out.
   local k=age/1.2;local s2='+'..thousands(f.amount)..' XP';local e=self.xpEnd or {x=right,y=52*s+oy}
   local zs=s*(1+.2*(1-k));local sw2=width(s2,UIFont.Medium)*zs
   local fx=clamp(e.x-sw2/2,x0,right-sw2)
   txt(self,s2,fx,e.y-(10+70*k)*s,amber,UIFont.Medium,zs,1-k*k)
   keep[#keep+1]=f
  elseif f.kind=='banner' and age<3.2 then
   local a=math.min(1,age/.15,(3.2-age)/.5);local rise=(1-math.min(1,age/.25))*10*s
   local msg=f.message or '';local fs=fit(msg,UIFont.Medium,w-48*s,s)
   local bw=width(msg,UIFont.Medium)*fs+44*s;local bh=30*s;local bxp=(w-bw)/2+ox;local byp=-bh-8*s+rise+oy
   PDA.MiniShell(self,bxp,byp,bw,bh,f.color,.95,true,a)
   txt(self,msg,bxp+22*s,byp+(bh-lineH(UIFont.Medium)*fs)/2,f.color,UIFont.Medium,fs,a)
   keep[#keep+1]=f
  end
 end
 self.fx=keep
 -- server events (admin panel): the card glows (gold: XP event, blue: box hunt); their tag sits at the side of the
 -- card, joined to it, never over it or its alerts (PRPGE_XPBoostClient.Draw; nothing while no event runs)
 local Boost=C.BoostMod;if Boost==nil then local okB,m=pcall(require,'PRPGE_XPBoostClient');Boost=okB and type(m)=='table' and m or false;C.BoostMod=Boost end
 if Boost and (Boost.Active() or Boost.HuntActive()) then
  local gc=Boost.Active() and {1,.80,.25} or {.45,.75,1};local gp=(PDA.Animated() and .55+.45*math.sin(t*3) or .8)*(Boost.Glow and Boost.Glow() or 1)   -- 1.0.12
  self:drawRectBorder(ox-2*s,oy-2*s,w+4*s,h+4*s,.95*gp,gc[1],gc[2],gc[3]);self:drawRectBorder(ox-5*s,oy-5*s,w+10*s,h+10*s,.40*gp,gc[1],gc[2],gc[3])
  pcall(Boost.Draw,self,PDA.Animated(),ox,oy,h,s)
 elseif Boost and Boost.DropsActive and Boost.DropsActive() then   -- 1.0.12: only drop events: the card glows in the first one's colour
  local rw=Boost.Rows();local gc=rw[1] and rw[1][4] or {1,.80,.25};local gp=(PDA.Animated() and .55+.45*math.sin(t*3) or .8)*(Boost.Glow and Boost.Glow() or 1)
  self:drawRectBorder(ox-2*s,oy-2*s,w+4*s,h+4*s,.95*gp,gc[1],gc[2],gc[3]);self:drawRectBorder(ox-5*s,oy-5*s,w+10*s,h+10*s,.40*gp,gc[1],gc[2],gc[3])
  local okD=pcall(Boost.Draw,self,PDA.Animated(),ox,oy,h,s)
 end
 -- the A-Life contract you follow: in the same column, beside the card or under the event tags (PRPGE_ALifeJobsHUD)
 local JH=PRPGE_ALifeJobsHUD;if JH and JH.OnCard then pcall(JH.OnCard,self,PDA.Animated(),ox,oy,h,s) end
 -- Tooltip on hover.
 if hover and not self.dragging then
  local mx,my=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
  local n=C.Unread()
  local bz=self._batZone;local sz=self._batSlot
  local tip=inside(mx,my,sz) and ((self._bat and self._bat.has) and text('BatSlotTip','Drag the battery out to take it out; drop another one here to swap it') or text('BatSlotEmpty','Drop a charged battery here'))
   or inside(mx,my,bz) and (text('BatInfo','PDA battery')..': '..bz.pct..'  -  '..text('CardBatteryToggle','click: show or hide')..'  -  '..text('CardBatteryHint','right-click to change it'))
   or inside(mx,my,z.danger) and L.Get('HUDDanger') or (n>0 and inside(mx,my,z.mail) and (text('CardMailTip','[N] unread mail - click to open CONTACTS'):gsub('%[N%]',tostring(n))))
   or (L.Get('TreeLauncherTip')..'  -  '..text('CardMenuTip','right-click: settings'))
  local tw=math.min(getCore():getScreenWidth()-16,width(tip)+20)
  local tx=clamp(w/2-tw/2,-self.x+8,getCore():getScreenWidth()-self.x-tw-8)
  -- Below the card, or above it when the card sits at the bottom of the screen.
  local ty=self.y+h+40<getCore():getScreenHeight() and h+6 or -64
  PDA.MiniShell(self,tx,ty,tw,26,P.edge,.96)
  self:drawText(tip,tx+10,ty+5,P.text[1],P.text[2],P.text[3],1,UIFont.Small)
 end
end
----------------------------------------------------------------------------
-- Input: drag (polled, absolute), click to open the PDA / danger details,
-- right-click settings.
----------------------------------------------------------------------------
function Card:onMouseDown(x,y)
 if ISMouseDrag and ISMouseDrag.dragging~=nil then return false end   -- v0.10.114: an item is being dragged: a drop, not a press
 if C.BatteryPress(self,x,y) then return true end   -- v0.10.114: the battery slot: the battery is picked up
 self.dragging=true;self.travel=0;self.pressX=getMouseX();self.pressY=getMouseY();self.originX=self.x;self.originY=self.y
 self:setCapture(true);return true
end
function Card:updateDrag()
 if self.batDrag then if isMouseButtonDown and not isMouseButtonDown(0) then C.BatteryRelease(self) end;return end   -- v0.10.114
 if not self.dragging then return end
 -- v0.10.63: released before onMouseUp reached the card: the same as onMouseUp (a click when the
 -- mouse is still on the card), not a cancelled press.
 if isMouseButtonDown and not isMouseButtonDown(0) then
  local x,y=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
  return self:finish(x,y,not (x>=0 and y>=0 and x<self.width and y<self.height))
 end
 local dx,dy=getMouseX()-self.pressX,getMouseY()-self.pressY
 self.travel=math.max(self.travel or 0,math.abs(dx)+math.abs(dy))
 if self.travel>4 and C.Prefs().locked~=1 then self:setX(self.originX+dx);self:setY(self.originY+dy);C.Clamp(self) end
end
function Card:onMouseMove() self:updateDrag();return self.dragging==true end
function Card:onMouseMoveOutside() return self:onMouseMove() end
C.clickLogs=0
function Card:finish(x,y,outside)
 if self.batDrag then return C.BatteryRelease(self) end   -- v0.10.114: the battery let go
 if not self.dragging then return false end
 self.dragging=false;self:setCapture(false)
 -- v0.10.68: where the mouse really is, not what the engine says (it sent onMouseUpOutside for
 -- releases on the card, so every click but the level badge's was cancelled).
 x,y=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
 if (self.travel or 0)<=4 and x>=0 and y>=0 and x<self.width and y<self.height then
  local M=C.Host
  local z=zones(self);local zone
  if inside(x,y,self._batTab) or inside(x,y,self._batZone) then zone='battery';C.ToggleBattery()   -- v0.10.114: the battery tab / panel
  elseif inside(x,y,z.danger) and showDanger() then zone='danger';if M and M.OpenDangerDetails then M.OpenDangerDetails() end
  elseif C.Unread()>0 and inside(x,y,z.mail) then zone='mail';C.OpenMail()
  elseif inside(x,y,z.pda) then zone='pda';PDA._nextTab=nil;if M and M.Open then M.Open() end
  elseif inside(x,y,{x=z.portrait.x+z.portrait.w-34*self:scale()+8*self:scale(),y=z.portrait.y+z.portrait.h-34*self:scale()+8*self:scale(),w=34*self:scale(),h=34*self:scale()}) then zone='badge';C.OpenTab('tree')
  elseif inside(x,y,z.portrait) then zone='face';C.OpenTab('home')
  elseif inside(x,y,z.level) then zone='level';C.OpenTab('tree')
  else zone='card';if M and M.Open then M.Open() end end
  if C.clickLogs<12 then
   C.clickLogs=C.clickLogs+1
   local ui=PDA.UI and PDA.UI.instance;local open=ui~=nil and ui:isVisible()
   print('[PRPGE] HUD card click: zone='..zone..' pda='..(open and ('open tab='..tostring(PDA.Tab)) or 'closed'))
  end
 elseif (self.travel or 0)>4 then
  C.Clamp(self);local p=C.Prefs();p.x,p.y=self.x,self.y;C.Save()
 end
 return true
end
function Card:onMouseUp(x,y) return self:finish(x,y,false) end
function Card:onMouseUpOutside(x,y) return self:finish(x,y,true) end
function Card:onRightMouseUp(x,y) C.Menu(self);return true end
function Card:onRightMouseDown() return true end
-- Survivor PDA 1.0.4: the screen size read twice a second; a setter only for a changed value (every tick before)
local scrAt,scrW,scrH=nil,0,0
function C.Screen()
 local t=getTimestampMs and getTimestampMs() or nil
 if not (t and scrAt and t>=scrAt and t-scrAt<500) then local core=getCore();scrW,scrH=core:getScreenWidth(),core:getScreenHeight();scrAt=t end
 return scrW,scrH
end
function C.Clamp(card)
 local sw,sh=C.Screen()
 local x,y=clamp(card.x,4,math.max(4,sw-card.width-4)),clamp(card.y,4,math.max(4,sh-card.height-4))   -- (1.0.12 report) up to the top too
 if card.x~=x then card:setX(x) end;if card.y~=y then card:setY(y) end
end
function C.Menu(card)
 local p=getSpecificPlayer and getSpecificPlayer(0);if not p or not ISContextMenu then return end
 local HUD=require 'RPG_Client_HUDOptions';local pr=C.Prefs()
 local menu=ISContextMenu.get(p.getPlayerNum and p:getPlayerNum() or 0,getMouseX(),getMouseY())
 -- v0.10.112: immersive mode: the PDA battery first (charge, replace, remove / insert)
 local okB,Bat=pcall(require,'PRPGE_PDABattery')
 if okB and type(Bat)=='table' and Bat.AddMenu then pcall(Bat.AddMenu,menu,p) end
 local function sub(title,rows,key)
  local o=menu:addOption(title,nil,nil);local m=ISContextMenu:getNew(menu);menu:addSubMenu(o,m)
  for _,r in ipairs(rows) do local it=m:addOption(r[2],card,function() pr[key]=r[1];C.Apply(card);C.Save() end);it.checkMark=math.abs((pr[key] or 0)-r[1])<.001 end
 end
 sub(HUD.text('Size','Size'),{{.75,'75%'},{1,'100%'},{1.25,'125%'},{1.5,'150%'}},'scale')
 sub(HUD.text('Opacity','Background opacity'),{{.6,'60%'},{.8,'80%'},{.92,'92%'},{1,'100%'}},'opacity')
 local lock=menu:addOption(HUD.text('Lock','Lock position'),card,function() pr.locked=pr.locked==1 and 0 or 1;C.Save() end);lock.checkMark=pr.locked==1
 -- Turn it back on from the PDA configuration (Player HUD).
 menu:addOption(text('CardHide','Hide player HUD'),card,function() if RPG_XPBar and RPG_XPBar.SetVisible then RPG_XPBar.SetVisible(false) end
  local p=getSpecificPlayer and getSpecificPlayer(0)   -- 1.0.8: where it comes back
  if p and HaloTextHelper and HaloTextHelper.addText then pcall(HaloTextHelper.addText,p,text('CardHiddenHint','Player HUD hidden - turn it back on in the PDA: SETTINGS > Player HUD')) end end)
 menu:addOption(HUD.text('Reset','Restore defaults'),card,function() prefs={scale=1,opacity=.92,locked=0};C.Apply(card);C.Default(card);C.Save() end)
 return menu
end
-- v0.10.113: the battery cell widens the HUD while it is shown (immersive mode with batteries)
-- v0.10.114: the battery tab (and the panel, as open as it is) widen the HUD while the battery is shown
function C.Apply(card) local s=C.Prefs().scale;local w,h=(C.W+(card._bat and C.BatteryWidth(card) or 0))*s,C.H*s
 if card.width~=w then card:setWidth(w) end;if card.height~=h then card:setHeight(h) end   -- 1.0.4: only a change
end
function C.Default(card) local core=getCore();card:setX(22);card:setY(core:getScreenHeight()-C.H*C.Prefs().scale-26) end
-- v0.10.64: what is above the card under the mouse. 'window' (something you can see: a panel with
-- a background, a window), 'blocked' (only invisible elements: another mod's, a transparent
-- panel), or 'clear'. Vanilla UIElement methods, called directly; off after an error.
C.scanOff=false
function C.Above(card,mx,my)
 if C.scanOff or not (UIManager and UIManager.getUI and card and card.javaObject) then return 'clear' end
 local ok,res,names=pcall(function()
  local list=UIManager.getUI();local ci=list:indexOf(card.javaObject);if ci<0 then return 'clear' end
  local own={};for _,o in ipairs({card.portrait,card.levelBadge}) do if o and o.javaObject then own[o.javaObject]=true end end
  local blocked,names=false,{}
  for i=ci+1,list:size()-1 do
   local e=list:get(i)
   if e and not own[e] and e:isVisible() then
    local ex,ey=e:getAbsoluteX(),e:getAbsoluteY();local ew,eh=e:getWidth(),e:getHeight()
    if mx>=ex and my>=ey and mx<ex+ew and my<ey+eh then
     local t=e:getTable();local name=type(t)=='table' and tostring(t.Type or '?') or tostring(e)
     -- v0.10.66: something you can see (by its class), never by its properties.
     if type(t)=='table' and C.Visible(t) then return 'window',{name} end
     names[#names+1]=name;blocked=true
    end
   end
  end
  return blocked and 'blocked' or 'clear',names
 end)
 if not ok then C.scanOff=true;return 'clear' end
 return res,names
end
-- v0.10.66: the elements that keep a click on the card: those you can see on screen.
local function isa(t,cls)
 if type(cls)~='table' then return false end
 local mt=getmetatable(t);local n=0
 while mt and n<20 do if mt==cls then return true end;mt=getmetatable(mt);n=n+1 end
 return false
end
C.WINDOWS={'ISCollapsableWindow','ISCollapsableWindowJoypad','ISInventoryPage','ISContextMenu','ISModalDialog','ISTextBox','ISModalRichText','RPGSkillTreeUI',
 -- v0.10.113: Knox Inventory's screen and windows (absent without that mod: skipped by name)
 'KnoxScreen','KnoxContainerWindow','KnoxInspectWindow','KnoxFluidWindow','KnoxSplitDialog','KnoxStoveWindow','KnoxTVWindow','KnoxRadioWindow','KnoxSettings','KnoxFoundWindow','KnoxSlotPicker'}
function C.Visible(t)
 local P=PDA and PDA.UI
 if P and t==P.instance then return true end
 if ISWorldMap_instance and t==ISWorldMap_instance then return true end
 -- By name: a class that does not exist in this build is skipped (ipairs would stop at a nil).
 for _,name in ipairs(C.WINDOWS) do
  local cls=_G[name];if type(cls)=='table' and isa(t,cls) then return true end
 end
 return false
end
function C.Front(card)
 if not (card and card:isVisible()) or card.dragging or (isMouseButtonDown and isMouseButtonDown(0)) then return false end
 local mx,my=getMouseX(),getMouseY();local ax,ay=card:getAbsoluteX(),card:getAbsoluteY()
 if mx<ax or my<ay or mx>=ax+card.width or my>=ay+card.height then return false end
 if C.Above(card,mx,my)=='blocked' and card.bringToTop then card:bringToTop();return true end
 return false
end
-- The press, watched every frame: the engine may give it to an element above the card.
C.logs=0
function C.Poll(card)
 local down=isMouseButtonDown and isMouseButtonDown(0)==true
 local was=C._down;C._down=down
 if not down or was or card.dragging or not card:isVisible() then return false end
 local mx,my=getMouseX(),getMouseY();local ax,ay=card:getAbsoluteX(),card:getAbsoluteY()
 if mx<ax or my<ay or mx>=ax+card.width or my>=ay+card.height then return false end
 local what,names=C.Above(card,mx,my)
 -- v0.10.66: the first presses are written down (what lay above, what the card did).
 if C.logs<8 then C.logs=C.logs+1;print('[PRPGE] HUD card press: '..what..(names and #names>0 and (' above='..table.concat(names,', ')) or '')..(what=='window' and ' (left to it)' or ' (card handles it)')) end
 if what=='window' then return false end
 card:onMouseDown(mx-ax,my-ay);card._polled=true
 return true
end
-- Create/keep the card for the current local player.
function C.Ensure(M)
 C.Host=M
 local p=getSpecificPlayer and getSpecificPlayer(0)
 if not p or (p.isDead and p:isDead()) then
  if C.card then C.DropBadge(C.card);C.card:setCapture(false);C.card:removeFromUIManager();C.card=nil;C.player=nil end
  return nil
 end
 if C.card and C.player~=p then C.DropBadge(C.card);C.card:setCapture(false);C.card:removeFromUIManager();C.card=nil end
 if not C.card then
  -- addToUIManager instantiates the element, which calls createChildren (portrait).
  local pr=C.Prefs();local card=Card:new(0,0);card:initialise()
  C.Apply(card);if pr.x and pr.y then card:setX(pr.x);card:setY(pr.y) else C.Default(card) end
  C.Clamp(card);card:addToUIManager();C.card=card;C.player=p
 end
 local card=C.card;card:updateDrag()
 card._bat=C.Battery(p)   -- v0.10.113: read once a frame (drawn by render, sizes the HUD)
 if card._bat then pcall(C.WatchDrop,card,p) else card._dragBat=nil end   -- v0.10.114: a battery dropped on the panel
 if not card.dragging then C.Apply(card);C.Clamp(card) end
 -- v0.10.55: immersive mode without a PDA carried: no PDA HUD.
 -- v0.10.112: a PDA with an empty or missing battery keeps its HUD (to change the battery from it)
 local show=showLevel() and not (PRPGE_PDAMode and PRPGE_PDAMode.Immersive() and PRPGE_PDAMode.Status(p)=='none')
 -- v0.10.113: Knox Inventory's full-screen inventory is open: the HUD steps aside until it closes
 if show and Compat.KnoxOpen() then show=false end
 -- 1.0.4: shown or hidden on a change (and once a second, in case something else changed it); the scan of what
 -- lies above the card at most 5 times a second
 C._n=(C._n or 0)+1
 if card._shown~=show or C._n%60==0 then card:setVisible(show);card._shown=show end
 if not show and card.levelBadge and card._badgeOff~=true then card.levelBadge:setVisible(false) end
 card._badgeOff=not show
 if show then if C._n%12==0 then C.Front(card) end;C.Poll(card) else C._down=isMouseButtonDown and isMouseButtonDown(0)==true end
 return card
end
return C
