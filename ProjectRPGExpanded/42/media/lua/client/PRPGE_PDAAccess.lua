local Words=require 'PRPGE_Words'   -- 1.0.1: Chinese line breaks
-- v0.10.49: server control of the PDA and the locked TRADERS page.
-- * The admin (Settings tab > SERVER, or the server settings page, group PDA)
--   can switch off the whole PDA network or single tabs. Survivors then see a
--   glitched "could not connect to SURVIVOR.NET" page; admins keep full access
--   (their tabs show an OFF mark) so they can switch it back on.
-- * TRADERS: a SURVIVOR.NET trade centre reserved for a future firmware
--   (traders with daily stock, buying with money, selling what they look for).
-- Presentation only: no game state is changed here.
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local A={}
local P=PDA.P
A.TAB_KEYS={home='PDATabHome',tree='PDATabTree',danger='PDATabDanger',ops='PDATabOps',traders='PDATabTraders',contacts='PDATabContacts',settings='PDATabSettings'}
A.TAB_ORDER={'home','tree','danger','ops','traders','contacts','settings'}
A.TAB_ICON={home='TabHome',tree='TabTree',danger='Danger',ops='Contract',traders='Trader',contacts='Mail',settings='Gear'}
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function safe(f,default) local ok,v=pcall(f);if ok and v~=nil then return v end;return default end
local function tm() return getTextManager() end
local function ts() return PDA.TextScale and PDA.TextScale() or 1 end
local function width(s,font) return tm():MeasureStringX(font or UIFont.Small,tostring(s))*ts() end
local function lh(font) return tm():MeasureStringY(font or UIFont.Small,'Ag')*ts() end
local function T(key,fallback)
 local ok,s=pcall(getText,'UI_PRPGE_'..key);if ok and type(s)=='string' and s~='UI_PRPGE_'..key then return s end;return fallback
end
-- v0.10.78: text shrinks at most to 85 %; longer text is cut with "..." (never tiny, never unreadable).
local cuts,ncuts={},0
local function chop(s) local i=#s;while i>1 and s:byte(i)>=128 and s:byte(i)<192 do i=i-1 end;return s:sub(1,i-1) end
local function line(ui,s,x,y,maxW,c,font,a)
 s=tostring(s);local w=width(s,font);local sc=w>maxW and maxW/math.max(1,w) or 1
 if sc<.85 and maxW>0 then
  local k=s..'|'..math.floor(maxW)..'|'..tostring(font)..'|'..ts();local cut=cuts[k]
  if not cut then
   cut=s;while #cut>1 and width(cut..'...',font)*.85>maxW do cut=chop(cut) end
   cut=cut..'...';if ncuts>600 then cuts,ncuts={},0 end;cuts[k]=cut;ncuts=ncuts+1
  end
  s=cut;w=width(s,font);sc=math.min(1,maxW/math.max(1,w))
 end
 ui:drawTextZoomed(s,x,y,sc*ts(),c[1],c[2],c[3],a or 1,font or UIFont.Small);return sc
end
local function centre(ui,s,cx,y,maxW,c,font,a)
 local w=math.min(width(s,font),maxW);return line(ui,s,cx-w/2,y,maxW,c,font,a)
end
local function wrapLines(s,maxW,font)
 local out,cur={}, ''
 local ws,js=Words.Split(s)
 for i,word in ipairs(ws) do
  local cand=cur=='' and word or cur..js[i]
  if cur~='' and width(cand,font)>maxW then out[#out+1]=cur;cur=word else cur=cand end
 end
 if cur~='' then out[#out+1]=cur end
 return out
end
local icons={}
local function icon(ui,name,x,y,s,c,a)
 if icons[name]==nil then icons[name]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..name..'.png') or false end
 if icons[name] then ui:drawTextureScaled(icons[name],x,y,s,s,a or 1,c[1],c[2],c[3]) end
end
A.Icon=icon
local function hash(n) local x=math.sin(n*12.9898)*43758.5453;return x-math.floor(x) end
----------------------------------------------------------------------------
-- Access rules (world settings, synced by the server).
----------------------------------------------------------------------------
local function setting(key)
 local ok,S=pcall(require,'PRPGE_Settings')
 if not ok or type(S)~='table' or not S.Get then return true end
 -- v0.10.100: an admin set this survivor's own access: it wins over the world value
 local own=type(S.user)=='table' and S.user[key];if own~=nil then return own~=false and own~=0 end
 local v=safe(function() return S.Get(key) end,true)
 return v~=false and v~=0
end
function A.Admin()
 local ok,C=pcall(require,'PRPGE_SettingsClient')
 return ok and type(C)=='table' and C.CanOpen and safe(C.CanOpen,false)==true
end
function A.NetworkOn() return setting('PDAEnabled') end
-- v0.10.72: a feature switched off in the world settings takes its tab away for everyone
-- (admins too: there is nothing behind it). World danger goes when danger and hordes are off.
A.FEATURE={bank={'BankEnabled'},tree={'SkillTreeEnabled'},ops={'TradersEnabled'},traders={'TradersEnabled'},contacts={'MailEnabled'},danger={'WorldDangerEnabled','HordesEnabled'}}
function A.Removed(id)
 local keys=A.FEATURE[id];if not keys then return false end
 for _,k in ipairs(keys) do if setting(k) then return false end end
 return true
end
function A.TabOn(id) local k=A.TAB_KEYS[id];return not k or setting(k) end
-- Whole PDA offline for this player (admins are never locked out).
function A.Offline() return not A.NetworkOn() end
-- v0.10.50: this tab cannot be used by this player. Network off: every tab but
-- Settings (the device itself still works); a tab switched off: that tab.
function A.Blocked(id)
 if A.Removed(id) then return true end
 -- v0.10.52: admins see it too; Settings is never closed to an admin.
 if id=='settings' then return not A.TabOn(id) and not A.Admin() end
 if not A.TabOn(id) then return true end
 return not A.NetworkOn()
end
-- Admin view: the tab is hidden from survivors.
function A.OffForSurvivors(id) return not A.TabOn(id) or (id~='settings' and not A.NetworkOn()) end
----------------------------------------------------------------------------
-- "OOPS!" page: glitched screen, sad face, broken uplink.
----------------------------------------------------------------------------
local red={1,.30,.30}
function A.RenderOffline(ui,tab)
 local t=now();local anim=PDA.Animated()
 local r={x=14,y=76,w=ui.width-28,h=ui.height-90}
 PDA.Panel(ui,r.x,r.y,r.w,r.h,P.edge)
 -- v0.10.50: one lost-connection screen for the network and for a single tab.
 local whole=true
 local cx=r.x+r.w/2;local cy=r.y+r.h*.34
 -- Glitch: tearing bands that jump every few frames.
 local slot=anim and math.floor(t*9) or 1
 for i=1,9 do
  local k=hash(slot*13+i)
  if k>.45 then
   local by=r.y+8+hash(slot*7+i*3)*(r.h-30);local bh=2+hash(i*5+slot)*10
   local off=(hash(slot+i*11)-.5)*60
   ui:drawRect(r.x+8+math.max(0,off),by,r.w-16-math.abs(off),bh,.10+.18*k,P.phosphor[1],P.phosphor[2],P.phosphor[3])
  end
 end
 -- Sad face with a chromatic split and a little shake.
 local s=math.min(150,r.h*.30);local jx=anim and (hash(slot)-.5)*6 or 0;local jy=anim and (hash(slot+3)-.5)*3 or 0
 if anim and hash(slot+5)>.6 then
  icon(ui,'Sad',cx-s/2+jx-4,cy-s/2+jy,s,{1,.15,.25},.45);icon(ui,'Sad',cx-s/2+jx+4,cy-s/2+jy,s,{.2,.9,1},.35)
 end
 icon(ui,'Sad',cx-s/2+jx,cy-s/2+jy,s,P.accent,1)
 icon(ui,'NoLink',cx+s/2-10,cy+s/2-44,48,red,.95)
 -- OOPS! with an RGB split.
 local y=cy+s/2+14;local big=UIFont.Large;local title=T('OfflineOops','OOPS!')
 if anim then centre(ui,title,cx-3,y,r.w-60,{1,.15,.25},big,.55);centre(ui,title,cx+3,y,r.w-60,{.2,.9,1},big,.45) end
 local sc=centre(ui,title,cx,y,r.w-60,P.text,big);y=y+lh(big)*sc+10
 local head=whole and T('OfflineTitle','COULD NOT CONNECT TO SURVIVOR.NET') or T('OfflineTabTitle','MODULE DISABLED')
 sc=centre(ui,head,cx,y,r.w-60,red,UIFont.Medium);y=y+lh(UIFont.Medium)*sc+10
 local body=whole and T('OfflineBody','This PDA has no link to the SURVIVOR.NET network. Contact a SURVIVOR PDA ADMINISTRATOR.')
  or T('OfflineTabBody','This module was disabled by the server. Contact a SURVIVOR PDA ADMINISTRATOR.')
 local tw=math.min(r.w-80,620)
 for _,ln in ipairs(wrapLines(body,tw)) do centre(ui,ln,cx,y,tw,P.muted);y=y+lh()+4 end
 local blink=not anim or math.floor(t*2)%2==0
 local code=(whole and T('OfflineCode','ERROR 503  //  LINK REFUSED') or T('OfflineTabCode','ERROR 403  //  ACCESS DENIED'))..(blink and ' _' or '')
 centre(ui,code,cx,y+14,tw,P.accent)
end
-- Clicks on a blocked page do nothing (the tree below never receives them).
function A.Click(ui,x,y) return true end
----------------------------------------------------------------------------
-- TRADERS (locked): SURVIVOR.NET trade centre.
----------------------------------------------------------------------------
A.TRADERS={{key='TraderQuartermaster',fallback='QUARTERMASTER',icon='Parcel'},{key='TraderMedic',fallback='FIELD MEDIC',icon='Heart'},
 {key='TraderMechanic',fallback='MECHANIC',icon='Gear'},{key='TraderFence',fallback='THE FENCE',icon='Kills'},{key='TraderFarmer',fallback='FARMER',icon='Sun'}}
function A.RenderTraders(ui)
 local t=now();local anim=PDA.Animated()
 local r={x=14,y=76,w=ui.width-28,h=ui.height-90}
 PDA.Panel(ui,r.x,r.y,r.w,r.h,P.edge)
 local lw=math.min(440,math.floor(r.w*.42))
 local list={x=r.x+16,y=r.y+16,w=lw,h=r.h-32}
 PDA.Panel(ui,list.x,list.y,list.w,list.h,P.muted)
 line(ui,T('TradersBoard','SURVIVOR.NET TRADE CENTER'),list.x+14,list.y+10,list.w-28,P.muted)
 ui:drawRect(list.x+14,list.y+14+lh(),list.w-28,1,.5,P.edge[1],P.edge[2],P.edge[3])
 -- Trader cards: portrait slot, name, a stock bar that will refill daily.
 local y=list.y+26+lh();local ch=math.max(56,math.min(76,math.floor((list.h-40-lh())/#A.TRADERS)))
 for i,tr in ipairs(A.TRADERS) do
  if y+ch>list.y+list.h-8 then break end
  local a=.38+(anim and .12*math.sin(t*1.6+i) or 0)
  ui:drawRect(list.x+12,y,list.w-24,ch-6,.6,P.row[1],P.row[2],P.row[3])
  ui:drawRectBorder(list.x+12,y,list.w-24,ch-6,a*.8,P.muted[1],P.muted[2],P.muted[3])
  local ps=ch-18
  Skin.Rounded(ui,list.x+20,y+6,ps,ps,6,P.screen,1)
  icon(ui,tr.icon,list.x+20+ps*.18,y+6+ps*.18,ps*.64,P.muted,a+.2)
  line(ui,T(tr.key,tr.fallback),list.x+28+ps,y+8,list.w-ps-120,P.muted,UIFont.Small,a+.35)
  -- Placeholder stock: item slots greyed out.
  for k=0,4 do ui:drawRect(list.x+28+ps+k*22,y+14+lh(),18,18,a*.7,P.muted[1],P.muted[2],P.muted[3]) end
  icon(ui,'Lock',list.x+list.w-48,y+(ch-6-24)/2,24,P.muted,a+.2)
  y=y+ch
 end
 -- Right: the locked module.
 local rx=list.x+list.w;local cx=rx+(r.x+r.w-rx)/2;local cy=r.y+r.h*.34
 local ring=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Ring.png')
 if ring then
  for i=0,2 do
   local k=anim and ((t*.45+i/3)%1) or (i+1)/4;local rr=36+160*k
   ui:drawTextureScaled(ring,cx-rr,cy-rr,rr*2,rr*2,.40*(1-k),P.phosphor[1],P.phosphor[2],P.phosphor[3])
  end
 end
 icon(ui,'Trader',cx-46,cy-46,92,P.accent,.95)
 icon(ui,'Lock',cx+28,cy+20,30,P.accent,1)
 local tw=r.x+r.w-rx-60;local y2=cy+72
 local sc=centre(ui,T('ContactsLocked','MODULE NOT INSTALLED'),cx,y2,tw,P.accent,UIFont.Large)
 y2=y2+lh(UIFont.Large)*sc+12
 for _,ln in ipairs(wrapLines(T('TradersInfo','Trade through SURVIVOR.NET: buy supplies, sell wanted items and take jobs from the traders you have unlocked.'),tw)) do
  centre(ui,ln,cx,y2,tw,P.muted);y2=y2+lh()+4
 end
 local blink=not anim or math.floor(t*2)%2==0
 centre(ui,T('ContactsFirmware','FIRMWARE 1.0  //  LINK LOCKED')..(blink and ' _' or ''),cx,y2+14,tw,P.accent)
end
return A
