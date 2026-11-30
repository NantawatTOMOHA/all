-- v0.10.47: PDA "Settings" tab (always the last tab).
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
-- v0.10.48: three columns - PDA (size, text size, opening tab, screen colour,
-- boot animation, effects, sounds, volume, pose, rank rotation), HUD (on/off,
-- size, opacity, lock, 3D portrait, popups) and DEVICE / SERVER. The server
-- column, with quick admin actions, exists only for whoever may change the
-- server (single player, or a confirmed multiplayer admin); other players see
-- device information and help instead. The server re-checks every admin action.
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local L=require 'PRPGE_Localization'
local S={}
local Access=require 'PRPGE_PDAAccess'
local Access=require 'PRPGE_PDAAccess'
local P=PDA.P
local amber={1,.70,.26};local red={1,.36,.30}
S.VERSION='1.10.16b'   -- the public version (shown as the firmware on the settings page)
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function tm() return getTextManager() end
local function ts() return PDA.TextScale and PDA.TextScale() or 1 end
local function width(s,font) return tm():MeasureStringX(font or UIFont.Small,tostring(s))*ts() end
local function lh(font) return tm():MeasureStringY(font or UIFont.Small,'Ag')*ts() end
local function safe(f,default) local ok,v=pcall(f);if ok and v~=nil then return v end;return default end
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
local function inside(x,y,r) return r and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h end
local icons={}
local function glyph(ui,name,x,y,s,c,a)
 if icons[name]==nil then icons[name]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..name..'.png') or false end
 if icons[name] then ui:drawTextureScaled(icons[name],x,y,s,s,a or 1,c[1],c[2],c[3]) end
end
----------------------------------------------------------------------------
-- Option access.
----------------------------------------------------------------------------
local function modOption(id)
 local api=PZAPI and PZAPI.ModOptions;local page=api and api.getOptions and api:getOptions('ProjectRPGExpanded')
 return page and page.getOption and page:getOption(id) or nil
end
local function modValue(id,default)
 local o=modOption(id);if not o or not o.getValue then return default end
 return math.floor(tonumber(safe(function() return o:getValue() end,default)) or default)
end
local function setMod(id,v)
 local o=modOption(id);if not o or not o.setValue then return false end
 pcall(function() o:setValue(v) end)
 if PZAPI and PZAPI.ModOptions and PZAPI.ModOptions.save then pcall(function() PZAPI.ModOptions:save() end) end
 return true
end
local function card() local ok,M=pcall(require,'PRPGE_StandaloneHUD');return ok and type(M)=='table' and M.card or nil end
local function sidebar() local ok,B=pcall(require,'PRPGE_SidebarPDA');return ok and type(B)=='table' and B or nil end   -- v0.10.112
local function cardModule() local ok,C=pcall(require,'PRPGE_PlayerCard');return ok and C or nil end
function S.HUDVisible() local C=cardModule();return C and C.ShowLevel and C.ShowLevel() or false end
-- Whoever may change the server configuration (SP always; MP: confirmed admins).
function S.IsAdmin()
 local ok,C=pcall(require,'PRPGE_SettingsClient')
 return ok and type(C)=='table' and C.CanOpen and safe(C.CanOpen,false)==true
end
local function on() return L.Get('On') end
local function off() return L.Get('Off') end
local function pref(k) return PDA.Pref(k) end
local function setPref(k) return function(v) PDA.SetPref(k,v) end end
-- PDA column.
function S.PDARows(ui)
 local levels=PDA.LEVELS or 6;local step=1/(levels-1)
 local sizes={};for i=1,levels do sizes[i]={i,({'XS','S','M','L','XL','XXL'})[i] or tostring(i)} end
 local rows={
  {id='size',icon='Layout',label=T('SetPDASize','PDA size'),choices=sizes,
   get=function() return math.floor((PDA.LoadPrefs().size or 0)/step+.5)+1 end,
   set=function(v) if ui then PDA.Resize(ui,(v-1)*step);PDA.SavePrefs() end end},
  {id='textsize',icon='Profession',label=T('SetTextSize','Text size'),choices={{1,T('SetSmall','Small')},{2,T('SetNormal','Normal')},{3,T('SetLarge','Large')}},
   get=function() return pref('textsize') end,set=setPref('textsize')},
  {id='starttab',icon='Device',label=T('SetStartTab','Opens on'),choices={{1,'',icon='TabHome'},{2,'',icon='TabTree'},{3,'',icon='Danger'},{0,'',icon='Reset'}},
   get=function() return pref('starttab') end,set=setPref('starttab')},
  {id='theme',icon='Radar',label=T('SetTheme','Screen colour'),choices={{1,T('SetThemeDangerShort','Danger')},{2,T('SetThemeGreen','Green')}},
   get=function() return pref('theme') end,set=function(v) PDA.SetPref('theme',v);pcall(PDA.ThemeTick,true) end},
  {id='boot',icon='Timer',label=T('SetBoot','Boot animation'),choices={{1,on()},{0,off()}},get=function() return pref('boot') end,set=setPref('boot')},
  {id='fx',icon='Cloud',label=T('PDAEffects','PDA effects'),choices={{1,T('FXFull','Full')},{2,T('FXReduced','Reduced')},{3,off()}},
   get=function() return PDA.FX() end,set=function(v) PDA.SetFX(v) end},
  {id='sounds',icon='Volume',label=T('PDASounds','PDA sounds'),choices={{1,T('PDASounds_All','All')},{2,T('SetSoundsEssential','Essential')},{3,off()}},
   get=function() return modValue('PDASounds',1) end,set=function(v) setMod('PDASounds',v) end},
  {id='volume',icon='Volume',label=T('SetVolume','PDA sound volume'),choices={{1,'0'},{2,'25'},{3,'50'},{4,'75'},{5,'100'}},
   get=function() return modValue('SoundVolume',5) end,set=function(v) setMod('SoundVolume',v) end},
  -- 1.0.10 (player report): the World Danger alarm sound can be switched off (the stage name still shows)
  {id='alarm',icon='Danger',label=T('SetDangerAlarm','Danger alarm'),choices={{1,on()},{0,off()}},get=function() return pref('alarm') end,set=setPref('alarm')},
  {id='holditem',icon='Device',label=T('SetHoldItem','PDA in the hand'),choices={{1,T('SetHoldItemReal','Item')},{0,T('SetHoldItemPose','Pose')}},get=function() return pref('holditem') end,set=setPref('holditem')},
 }
 -- v0.10.55: the item exists only in immersive mode.
 if not (PRPGE_PDAMode and PRPGE_PDAMode.Immersive()) then table.remove(rows) end
 return rows
end
S.Rows=S.PDARows
-- HUD column.
function S.HUDRows()
 local C=cardModule();local pr=C and C.Prefs and C.Prefs() or {scale=1,opacity=.92,locked=0}
 local function applyCard() local c=card();if c and C.Apply then C.Apply(c) end;if C and C.Save then C.Save() end end
 return {
  {id='hud',icon='Device',label=T('PlayerHUD','Player HUD'),choices={{true,on()},{false,off()}},
   get=function() return S.HUDVisible() end,set=function(v) if RPG_XPBar and RPG_XPBar.SetVisible then RPG_XPBar.SetVisible(v) end end},
  {id='scale',icon='Layout',label=T('SetHUDSize','HUD size'),choices={{.75,'75%'},{1,'100%'},{1.25,'125%'},{1.5,'150%'}},
   get=function() return pr.scale end,set=function(v) pr.scale=v;applyCard() end},
  {id='opacity',icon='Cloud',label=T('SetHUDOpacity','HUD opacity'),choices={{.6,'60%'},{.8,'80%'},{.92,'92%'},{1,'100%'}},
   get=function() return pr.opacity end,set=function(v) pr.opacity=v;applyCard() end},
  {id='lock',icon='Lock',label=T('SetHUDLockShort','Lock HUD'),choices={{1,on()},{0,off()}},
   get=function() return pr.locked==1 and 1 or 0 end,set=function(v) pr.locked=v;applyCard() end},
  {id='portrait',icon='Heart',label=T('SetPortrait','3D portrait'),choices={{1,on()},{0,off()}},get=function() return pref('portrait') end,set=setPref('portrait')},
  {id='popups',icon='SP',label=T('SetPopups','Popups and shake'),choices={{1,on()},{0,off()}},get=function() return pref('popups') end,set=setPref('popups')},
  -- v0.10.112: the PDA button of the left side panel (the same switch as Options > Mods > Survivor PDA)
  {id='sidebar',icon='Device',label=T('SetSidebarPDA','Side panel PDA button'),choices={{1,on()},{0,off()}},
   get=function() local B=sidebar();return (not B or not B.Enabled or B.Enabled()) and 1 or 0 end,
   set=function(v) local B=sidebar();if B and B.SetEnabled then B.SetEnabled(v==1) end end},
  -- 1.0.12 (user): how the event tags beside the card show (a click on them changes it too)
  {id='evtags',icon='XP',label=T('SetEventTags','Event tags'),choices={{1,T('EvTagFull','Full')},{2,T('EvTagCompact','Compact')},{3,T('EvTagIcons','Icons')},{4,T('EvTagHidden','Hidden')}},
   get=function() return pref('evtags') end,set=function(v) local D=PRPGE_DropEventsClient;if D and D.SetLook then D.SetLook(v) else PDA.SetPref('evtags',v) end end},
 }
end
function S.Buttons()
 return {
  {id='resetPDA',label=T('SetResetPDA','Reset PDA size and position'),fn=function(ui)
   PDA.ResetPrefs();local x,y,w,h=PDA.Geometry();ui:setWidth(w);ui:setHeight(h);ui:setX(x);ui:setY(y)
   if ui._pda then ui._pda.y=y end;PDA.Remember(ui);PDA.SavePrefs() end},
  {id='resetHUD',label=T('SetResetHUD','Reset HUD'),fn=function()
   local C=cardModule();local c=card();local pr=C and C.Prefs and C.Prefs()
   if pr then pr.x,pr.y=nil,nil;pr.scale=1;pr.opacity=.92;pr.locked=0 end
   if c and C.Apply then C.Apply(c);C.Default(c) end;if C and C.Save then C.Save() end end},
 }
end
----------------------------------------------------------------------------
-- Admin quick actions (asked to the server, which checks the permission).
----------------------------------------------------------------------------
S.admin={target=nil,message=nil,messageAt=-100}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
function S.Players()
 local me=getSpecificPlayer and getSpecificPlayer(0)
 local names={};local own=me and me.getUsername and tostring(me:getUsername() or '') or ''
 if not single() and getOnlinePlayers then
  local list=safe(getOnlinePlayers)
  if list then for i=0,list:size()-1 do local o=list:get(i);local n=o and o.getUsername and tostring(o:getUsername() or '');if n and n~='' then names[#names+1]=n end end end
 end
 if #names==0 then names[1]=own~='' and own or T('AdminSelf','You') end
 table.sort(names)
 -- v0.10.100: first entry ALL ('*'): a change for every player at once
 if not single() then table.insert(names,1,'*') end
 return names,own
end
function S.TargetName(n) return n=='*' and T('AdminAll','ALL PLAYERS') or tostring(n or '') end
-- the PDA switch the admin is looking at: the world value for ALL, else that player's own value if set
function S.TargetValue(key)
 local Set=require 'PRPGE_Settings';local who=S.Target()
 local u=who~='*' and type(Set.users)=='table' and Set.users[who];if type(u)=='table' and u[key]~=nil then return u[key]~=false end
 local v=Set.Get(key);return v~=false and v~=0
end
function S.Target()
 local names,own=S.Players()
 for _,n in ipairs(names) do if n==S.admin.target then return n end end
 S.admin.target=names[1];if names[1]~='*' then for _,n in ipairs(names) do if n==own then S.admin.target=n end end end;return S.admin.target   -- v0.10.100: ALL by default in MP
end
function S.Admin(command,args)
 local p=getSpecificPlayer and getSpecificPlayer(0);if not p then return false end
 args=args or {};args.target=S.Target()
 S.admin.message=T('AdminSent','Sending to the server...');S.admin.messageAt=now();S.admin.ok=true
 if single() then return PRPGE_SP_Admin and PRPGE_SP_Admin(p,command,args) or false end
 if sendClientCommand then sendClientCommand(p,'PRPGEAdmin',command,args);return true end
 return false
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(function(module,command,args)
 if module~='PRPGEAdmin' or command~='Result' or type(args)~='table' then return end
 S.admin.ok=args.ok==true;S.admin.message=T(args.message or 'AdminDone',args.message or 'Done')
 if args.target and args.target~='' then S.admin.message=S.admin.message..' - '..S.TargetName(args.target) end
 S.admin.messageAt=now();PDA.Sound(args.ok and 'Tap' or 'Deny')
end) end
-- v0.10.49: one key per tab, lit while survivors can use it (click toggles).
function S.TabKeys(act)
 local keys={}
 for _,id in ipairs(Access.TAB_ORDER) do
  -- v0.10.72: no key for a tab whose feature is switched off.
  if not (Access.Removed and Access.Removed(id)) then
   local onNow=S.TargetValue(Access.TAB_KEYS[id])   -- v0.10.100: the selected target's state
   keys[#keys+1]={'',act('SetTab',{tab=id,on=not onNow}),onNow,icon=Access.TAB_ICON[id]}
  end
 end
 return keys
end
-- Survivor PDA 1.0.4e: the target's whole progress back to level 1; a second press within 4 s confirms
function S.WipeKeys()
 local a=S.admin.wipe;local armed=a~=nil and a.who==S.Target() and now()-a.at<4
 return {{armed and T('AdminWipeConfirm','Press again to confirm') or T('AdminWipeKey','Reset to level 1'),function()
  local b=S.admin.wipe
  if b and b.who==S.Target() and now()-b.at<4 then S.admin.wipe=nil;S.Admin('ResetProgress',{})
  else S.admin.wipe={who=S.Target(),at=now()};PDA.Sound('Tap') end
 end,armed}}
end
function S.AdminRows()
 local forced=math.floor(tonumber(safe(function() return require('PRPGE_Settings').Get('WorldDangerForcedStage') end,0)) or 0)
 local function act(cmd,args) return function() S.Admin(cmd,args) end end
 return {
  {id='sp',icon='SP',label=T('AdminSP','Skill points'),keys={{'+1',act('GiveSP',{amount=1})},{'+5',act('GiveSP',{amount=5})},{'+10',act('GiveSP',{amount=10})},{'-1',act('GiveSP',{amount=-1})}}},
  {id='xp',icon='XP',label=T('AdminXP','Experience'),keys={{'+1K',act('GiveXP',{amount=1000})},{'+10K',act('GiveXP',{amount=10000})},{'+100K',act('GiveXP',{amount=100000})}}},
  {id='money',icon='Coin',label=T('AdminMoney','Money'),keys={{'+$100',act('GiveMoney',{n=100})},{'+$1K',act('GiveMoney',{n=1000})},{'+$5K',act('GiveMoney',{n=5000})},{'+$10K',act('GiveMoney',{n=10000})}}},   -- 1.0.12
  {id='rp',icon='Reset',label=T('HomeResets','Reset points'),keys={{'+1',act('GiveRP',{})}}},
  {id='wipe',icon='Reset',label=T('AdminWipe','Progress'),keys=S.WipeKeys()},   -- 1.0.4e
  {id='box',icon='Parcel',label=T('AdminBox','Mystery Box'),keys={{T('AdminNormal','Normal'),act('GiveBox',{tier='Normal'})},{T('AdminRare','Rare'),act('GiveBox',{tier='Rare'})},{T('AdminLegendary','Legendary'),act('GiveBox',{tier='Legendary'})}}},
  {id='stage',icon='Danger',label=T('AdminStage','World danger'),keys={{T('AdminAuto','Auto'),act('ForceStage',{stage=0}),forced==0},{'1',act('ForceStage',{stage=1}),forced==1},{'2',act('ForceStage',{stage=2}),forced==2},{'3',act('ForceStage',{stage=3}),forced==3},{'4',act('ForceStage',{stage=4}),forced==4},{'5',act('ForceStage',{stage=5}),forced==5}}},
  {id='horde',icon='Horde',label=T('DangerHorde','HORDE'),keys={{T('AdminStart','Start'),act('StartHorde',{})},{T('AdminEnd','End'),act('EndHorde',{})}}},
  {id='pda',icon='NoLink',label=T('AdminPDA','PDA network'),keys={{on(),act('SetPDA',{on=true}),S.TargetValue('PDAEnabled')},{off(),act('SetPDA',{on=false}),not S.TargetValue('PDAEnabled')}}},
  {id='tabs',icon='Layout',label=T('AdminTabs','Tabs'),keys=S.TabKeys(act)},
 }
end
-- Key server values shown to admins (read only here; edited in the server page).
S.SERVER_SUMMARY={'BoxSPEnabled','BoxSPCost','HordesEnabled','HordeRaidChancePercent','WorldDangerEnabled','WorldDangerDaysPerStage','PrestigeEnabled','KillXP'}
----------------------------------------------------------------------------
-- Drawing.
----------------------------------------------------------------------------
local function panel(ui,r,title,accent,ic)
 PDA.Panel(ui,r.x,r.y,r.w,r.h,accent)
 local c=accent or P.accent
 if ic then glyph(ui,ic,r.x+12,r.y+8,lh()+4,c) end
 line(ui,title,r.x+(ic and 18+lh() or 14),r.y+10,r.w-40,c)
 ui:drawRect(r.x+14,r.y+14+lh(),r.w-28,1,.5,P.edge[1],P.edge[2],P.edge[3])
 return r.y+22+lh()
end
local function key(ui,r,label,active,hover,c)
 c=c or P.accent
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,6,active and P.buttonHover or hover and P.button or P.screen,1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,active and .95 or hover and .7 or .35,c[1],c[2],c[3])
 if active then ui:drawRect(r.x+4,r.y+r.h-3,r.w-8,2,1,c[1],c[2],c[3]) end
 local w=math.min(width(label),r.w-8)
 line(ui,label,r.x+(r.w-w)/2,r.y+(r.h-lh())/2,r.w-8,active and P.text or P.muted)
end
-- One option row: icon, label, then its choices as keys.
-- v0.10.78: a row whose label or keys do not fit at full size puts the label on its own line and the
-- keys across the whole row under it (the page scrolls), so no text shrinks to nothing.
local function keyNeed(labels) local n,m=0,0;for _,s in ipairs(labels) do n=n+1;m=math.max(m,width(s)) end;return n*(m+14)+(n-1)*3 end
function S.RowFits(area,label,labels,labelFrac)
 local is=24;local lx=area.x+20+is;local kx=area.x+area.w*labelFrac
 return width(label)<=kx-lx-6 and keyNeed(labels)<=area.x+area.w-14-kx
end
local function rowPlan(area,rows,labelFrac)
 local plan,stacked={},0
 for i,row in ipairs(rows) do local ls={};for _,ch in ipairs(row.choices) do ls[#ls+1]=ch[2] end;plan[i]=not S.RowFits(area,row.label,ls,labelFrac);if plan[i] then stacked=stacked+1 end end
 return plan,stacked
end
function S.RowsHeight(area,rows,labelFrac)
 local _,stacked=rowPlan(area,rows,labelFrac);return #rows*42+stacked*(lh()+6)
end
local function optionRows(ui,area,y,rows,mx,my,labelFrac)
 local plan,stacked=rowPlan(area,rows,labelFrac)
 local rh=clamp(math.floor((area.y+area.h-10-y-stacked*(lh()+6))/#rows),lh()+10,42)
 for ri,row in ipairs(rows) do
  local st=plan[ri];local rowH=rh+(st and lh()+6 or 0)
  ui:drawRect(area.x+10,y,area.w-20,rowH-4,.32,P.row[1],P.row[2],P.row[3])
  local is=math.min(rh-10,24);glyph(ui,row.icon,area.x+14,y+(st and 3 or (rh-4-is)/2),is,P.accent)
  local lx=area.x+20+is;local kx=st and lx or area.x+area.w*labelFrac
  line(ui,row.label,lx,y+(st and 4 or (rh-4-lh())/2),st and area.x+area.w-14-lx or kx-lx-6,P.text)
  local ky=y+3+(st and lh()+6 or 0)
  local n=#row.choices;local kw=math.floor((area.x+area.w-14-kx-(n-1)*3)/n)
  local cur=row.get()
  for i,ch in ipairs(row.choices) do
   local kr={x=kx+(i-1)*(kw+3),y=ky,w=kw,h=rh-10}
   local active=type(ch[1])=='number' and type(cur)=='number' and math.abs(cur-ch[1])<.001 or cur==ch[1]
   key(ui,kr,ch[2],active,inside(mx,my,kr))
   if ch.icon then local s=math.min(kr.h-6,20);glyph(ui,ch.icon,kr.x+(kr.w-s)/2,kr.y+(kr.h-s)/2,s,active and P.accent or P.muted) end
   ui._settingsHits[#ui._settingsHits+1]={r=kr,row=row.id,fn=function() row.set(ch[1]) end}
  end
  y=y+rowH
 end
 return y
end
-- 1.0.10 (user): PDA TABS, for every player: one click switches a tab ON / OFF (the player's own choice, remembered
-- in the PDA preferences). DOSSIER and SETTINGS always stay; a feature the world switched off has no switch.
S.TAB_ICONS={tree='TabTree',danger='Danger',ops='Contract',traders='Trader',contacts='Mail',bank='Bank'}
function S.TabSwitches()
 local Access=require 'PRPGE_PDAAccess';local out={}
 for _,id in ipairs(PDA.TAB_SWITCHES or {}) do
  if not (Access.Removed and Access.Removed(id)) then
   out[#out+1]={id=id,icon=S.TAB_ICONS[id] or 'Device',label=L.Get('Tab'..({tree='Tree',danger='Danger',ops='Ops',traders='Traders',contacts='Contacts',bank='Bank'})[id]),
    on=PDA.TabShown(id)}
  end
 end
 return out
end
function S.TabsHeight(cols)
 local n=#S.TabSwitches();local rows=math.max(1,math.ceil(n/cols))
 return 30+lh()+rows*(lh()+22)+lh()+12
end
function S.RenderTabs(ui,r,mx,my,cols,hint)
 local y=panel(ui,r,T('SetTabs','PDA TABS'),P.accent,'Layout')
 local list=S.TabSwitches();local rows=math.max(1,math.ceil(#list/cols));local gap=6
 local hintH=hint and lh()+10 or 0
 local th=clamp(math.floor((r.y+r.h-10-hintH-y-(rows-1)*gap)/rows),lh()+8,lh()*2+20)
 local tw=math.floor((r.w-28-(cols-1)*gap)/cols)
 local onS,offS=on(),off();local pw=math.max(width(onS),width(offS))+18
 local green=P.phosphor or P.accent
 for i,s in ipairs(list) do
  local col=(i-1)-math.floor((i-1)/cols)*cols;local row=math.floor((i-1)/cols)
  local tr={x=r.x+14+col*(tw+gap),y=y+row*(th+gap),w=tw,h=th}
  local hover=inside(mx,my,tr);local c=s.on and P.accent or P.muted
  Skin.Rounded(ui,tr.x,tr.y,tr.w,tr.h,6,hover and P.button or P.screen,1)
  ui:drawRectBorder(tr.x,tr.y,tr.w,tr.h,s.on and .85 or (hover and .6 or .3),c[1],c[2],c[3])
  if s.on then ui:drawRect(tr.x+4,tr.y+tr.h-3,tr.w-8,2,1,green[1],green[2],green[3]) end
  local is=math.min(tr.h-10,22);glyph(ui,s.icon,tr.x+8,tr.y+(tr.h-is)/2,is,c,s.on and 1 or .55)
  -- the ON / OFF pill at the right
  local ph=math.min(tr.h-10,lh()+6);local pr={x=tr.x+tr.w-8-pw,y=tr.y+(tr.h-ph)/2,w=pw,h=ph}
  local pc=s.on and green or {.55,.32,.30}
  Skin.Rounded(ui,pr.x,pr.y,pr.w,pr.h,ph/2,{pc[1]*.18,pc[2]*.18,pc[3]*.18},1)
  ui:drawRectBorder(pr.x,pr.y,pr.w,pr.h,.9,pc[1],pc[2],pc[3])
  local ps=s.on and onS or offS;line(ui,ps,pr.x+(pr.w-math.min(width(ps),pr.w-6))/2,pr.y+(pr.h-lh())/2,pr.w-6,pc)
  local lx=tr.x+14+is;line(ui,s.label,lx,tr.y+(tr.h-lh())/2,pr.x-lx-6,s.on and P.text or P.muted)
  ui._settingsHits[#ui._settingsHits+1]={r=tr,row='tab_'..s.id,fn=function() PDA.SetPref('tab'..s.id,s.on and 0 or 1) end}
 end
 if hint then line(ui,T('SetTabsHint','One click: ON / OFF. Only your PDA changes.'),r.x+14,r.y+r.h-8-lh(),r.w-28,P.muted,UIFont.Small,.8) end
end
-- Read once (the game must restart to change language anyway).
local langName
function S.LanguageName()
 if langName==nil then
  langName=safe(function() return Translator.getLanguage():text() end) or '-'
  langName=tostring(langName)
 end
 return langName
end
-- 1.0.12 (Workshop reports: no admin panel key): while this page is open, ask the server again who is an admin
local adminAskAt=-100
function S.AdminRefresh(admin)
 if single() then return false end
 local t=now();if t-adminAskAt<(admin and 30 or 15) and t>=adminAskAt then return false end;adminAskAt=t
 local ok,C=pcall(require,'PRPGE_SettingsClient');if ok and type(C)=='table' and C.Refresh then return C.Refresh() end
 return false
end
function S.Render(ui)
 local r=PDA.PageRect(ui);local gap=12;local t=now()
 local mx,my=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
 ui._settingsHits={}
 local admin=S.IsAdmin();ui._settingsAdmin=admin;S.AdminRefresh(admin)
 -- v0.10.87: the admin tools only with the switch on (Features); off by default, also in single player.
 local tools=admin and require('PRPGE_Settings').Get('AdminPanelEnabled')==true;ui._settingsTools=tools
 if not tools and PDA.PAGE_MIN then PDA.PAGE_MIN.settings=860 end   -- 1.0.12: taller only for the admin tools
 local w1=math.floor((r.w-2*gap)*.36);local w2=math.floor((r.w-2*gap)*.29);local w3=r.w-2*gap-w1-w2
 local c1={x=r.x,y=r.y,w=w1,h=r.h};local c2={x=r.x+w1+gap,y=r.y,w=w2,h=r.h};local c3={x=c2.x+w2+gap,y=r.y,w=w3,h=r.h}
 ---------------- Column 1: the PDA itself.
 local y=panel(ui,c1,T('SetPDA','PDA'),P.accent,'Gear')
 optionRows(ui,c1,y,S.PDARows(ui),mx,my,.44)
 ---------------- Column 2: the player HUD, language, resets.
 local hudRows=S.HUDRows();local hudH=math.floor(math.min(c2.h*.62,22+lh()+S.RowsHeight(c2,hudRows,.50)+16))
 local hr={x=c2.x,y=c2.y,w=c2.w,h=hudH}
 y=panel(ui,hr,T('SetHUD','PLAYER HUD'),P.accent,'Device')
 optionRows(ui,hr,y,hudRows,mx,my,.50)
 local gr={x=c2.x,y=hr.y+hr.h+gap,w=c2.w,h=c2.h-hudH-gap}
 y=panel(ui,gr,T('SetGeneral','GENERAL'),P.accent,'Calendar')
 -- PDA language: < name > (only this mod's texts change; 'game' = game language).
 local Lang=require 'PRPGE_PDALang'
 local kh=math.max(22,lh()+8)
 -- v0.10.78: the label gets its own line when it does not fit beside the < name > keys.
 local langLabel=T('SetPDALang','PDA language')
 if width(langLabel)>gr.w*.40 then line(ui,langLabel,gr.x+14,y,gr.w-28,P.text);y=y+lh()+4 end
 local langInline=width(langLabel)<=gr.w*.40
 if langInline then line(ui,langLabel,gr.x+14,y+(kh-lh())/2,gr.w*.40,P.text) end
 local lp={x=langInline and gr.x+gr.w*.42 or gr.x+14,y=y,w=kh,h=kh};local ln={x=gr.x+gr.w-14-kh,y=y,w=kh,h=kh}
 key(ui,lp,'<',false,inside(mx,my,lp));key(ui,ln,'>',false,inside(mx,my,ln))
 local name=Lang.Name();local nw=ln.x-lp.x-lp.w-8;local tw=math.min(width(name),nw)
 line(ui,name,lp.x+lp.w+4+(nw-tw)/2,y+(kh-lh())/2,nw,P.accent)
 ui._settingsHits[#ui._settingsHits+1]={r=lp,row='lang',fn=function() Lang.Step(-1) end}
 ui._settingsHits[#ui._settingsHits+1]={r=ln,row='lang',fn=function() Lang.Step(1) end}
 y=y+kh+2
 line(ui,T('SetLanguageHint','Only the PDA texts change.'),gr.x+14,y,gr.w-28,P.muted,UIFont.Small,.8);y=y+lh()+8
 local bh=math.max(26,math.min(34,math.floor((gr.y+gr.h-10-y-6)/2)))
 for _,b in ipairs(S.Buttons()) do
  local br={x=gr.x+12,y=y,w=gr.w-24,h=bh}
  if br.y+br.h<=gr.y+gr.h-6 then
   key(ui,br,b.label,false,inside(mx,my,br),amber)
   ui._settingsHits[#ui._settingsHits+1]={r=br,row=b.id,fn=b.fn}
  end
  y=y+bh+6
 end
 ---------------- Column 3: device, the player's PDA tabs (1.0.10), then server (admins).
 -- with the admin tools the tabs take the device's place (three across); otherwise device, then the tabs (two across)
 local dh=tools and 0 or math.min(30+lh()+4*(lh()+6),math.floor(c3.h*.34))
 local dr={x=c3.x,y=c3.y,w=c3.w,h=math.max(1,dh)}
 if dh>0 then y=panel(ui,dr,T('SetDevice','DEVICE'),P.accent,'Device') else y=dr.y+dr.h+999 end
 local mp=not single()
 local info={{T('SetFirmware','Firmware'),'SURVIVOR NET '..S.VERSION},{T('SetMode','Mode'),mp and T('SetMultiplayer','Multiplayer') or T('SetSingleplayer','Single player')},
  {T('SetLink','Network link'),mp and T('SetLinkOnline','ONLINE') or T('SetLinkLocal','LOCAL')},{T('SetRole','Access'),admin and T('SetAdmin','Administrator') or T('SetPlayer','Survivor')}}
 for _,row in ipairs(info) do
  if y+lh()+6>dr.y+dr.h-6 then break end
  line(ui,row[1],dr.x+14,y,dr.w*.45,P.muted)
  local vw=math.min(width(row[2]),dr.w*.5);line(ui,row[2],dr.x+dr.w-14-vw,y,dr.w*.5,P.text);y=y+lh()+6
 end
 local ty=dh>0 and dr.y+dr.h+gap or c3.y
 local mpKey=admin and not tools and isClient and isClient()   -- 1.0.12: a server admin keeps the admin panel key
 local thh=tools and math.floor(c3.h*.30) or (mpKey and math.min(S.TabsHeight(2),c3.y+c3.h-ty-gap-(30+lh()*2+16)) or c3.y+c3.h-ty)
 S.RenderTabs(ui,{x=c3.x,y=ty,w=c3.w,h=thh},mx,my,tools and 3 or 2,not tools)
 local sr={x=c3.x,y=ty+thh+gap,w=c3.w,h=c3.y+c3.h-(ty+thh+gap)}
 if not tools then   -- v0.10.88: the quick admin keys only with the admin panel on
  -- Survivor PDA 1.0.6: an admin always keeps the way back to the server settings (the admin panel switch, the
  -- features, the PDA network and the tabs are there): switching the admin panel off no longer locks them out
  -- 1.0.12 (user report): single player shows nothing of the admin panel while it is switched off; a server's admin
  -- keeps the admin panel key (the server decides who is an admin)
  if not mpKey or not require('PRPGE_AdminConsole').Allowed() then return end
  y=panel(ui,sr,T('SetServer','SERVER (ADMIN)'),amber,'Server')
  local open={x=sr.x+14,y=y+4,w=sr.w-28,h=S.BigKeyHeight()}   -- 1.0.12: the big key
  -- 1.0.7b: a multiplayer admin opens the admin panel; single player with the admin panel off keeps the settings
  local Console=require 'PRPGE_AdminConsole';local con=Console.Allowed()
  S.BigAdminKey(ui,open,con and T('AdminConsoleOpen','Admin panel') or T('SetOpenServer','Server settings'),con and T('AdminPanelSub','Players, events, money, boxes, world, settings') or nil,mx,my,
   function() local p=getSpecificPlayer(0);if con then Console.Open(p) else require('PRPGE_SettingsPanel').Open(p) end end,'server')
  return
 end
 ---------------- Server director (admins only).
 y=panel(ui,sr,T('SetServer','SERVER (ADMIN)'),amber,'Server')
 -- Target survivor.
 local names=S.Players();local who=S.Target()
 local tkh=math.max(22,lh()+8)
 -- 1.0.12 (Workshop reports: no admin panel key): the key first, where it is seen without scrolling the page
 do local open={x=sr.x+14,y=y,w=sr.w-28,h=S.BigKeyHeight()}   -- 1.0.12: the big key
  S.BigAdminKey(ui,open,T('AdminConsoleOpen','Admin panel'),T('AdminPanelSub','Players, events, money, boxes, world, settings'),mx,my,function() require('PRPGE_AdminConsole').Open(getSpecificPlayer(0)) end,'console')
  y=y+open.h+8 end
 line(ui,T('AdminTarget','Target'),sr.x+14,y+(tkh-lh())/2,sr.w*.30,P.muted)
 local prev={x=sr.x+sr.w*.32,y=y,w=tkh,h=tkh};local nxt={x=sr.x+sr.w-14-tkh,y=y,w=tkh,h=tkh}
 key(ui,prev,'<',false,inside(mx,my,prev),amber);key(ui,nxt,'>',false,inside(mx,my,nxt),amber)
 local nw=nxt.x-prev.x-prev.w-8;local shownWho=S.TargetName(who);local tw=math.min(width(shownWho),nw)
 line(ui,shownWho,prev.x+prev.w+4+(nw-tw)/2,y+(tkh-lh())/2,nw,who=='*' and amber or P.text)
 local function cycle(d) local i=1;for k,n in ipairs(names) do if n==who then i=k end end;S.admin.target=names[PRPGE_Wrap(i+d,#names)] end
 ui._settingsHits[#ui._settingsHits+1]={r=prev,row='target',fn=function() cycle(-1) end}
 ui._settingsHits[#ui._settingsHits+1]={r=nxt,row='target',fn=function() cycle(1) end}
 y=y+tkh+6
 -- 1.0.12: QUICK ACTIONS (heal and money go to the target; the events are for everyone)
 line(ui,T('AdminQuick','Quick actions'),sr.x+14,y,sr.w-28,amber);y=y+lh()+4
 y=y+S.RenderQuick(ui,sr.x+14,y,sr.w-28,mx,my)+6
 local rows=S.AdminRows()
 -- v0.10.78: the three admin keys stack (full width) when their names do not fit three across.
 local bottom=sr.y+sr.h-10-(lh()+6)   -- 1.0.12: the admin panel key is at the top of the column
 -- v0.10.78: like the option rows, an admin row stacks (label line, keys under it) when it does not fit.
 local aplan,astack={},0
 for i,row in ipairs(rows) do local ls={};for _,k in ipairs(row.keys) do ls[#ls+1]=k[1] end;aplan[i]=not S.RowFits({x=sr.x-6,w=sr.w},row.label,ls,.36);if aplan[i] then astack=astack+1 end end
 local rh=clamp(math.floor((bottom-y-astack*(lh()+4))/#rows),lh()+8,36)
 if PDA.PAGE_MIN then   -- 1.0.12: the page tall enough for every row at its smallest (it scrolls)
  local need=y+#rows*(lh()+8)+astack*(lh()+4);PDA.PAGE_MIN.settings=math.max(860,math.min(1800,math.ceil(r.h+need-bottom)))
 end
 for ri,row in ipairs(rows) do
  local st=aplan[ri]
  local is=math.min(rh-8,22);glyph(ui,row.icon,sr.x+14,y+(st and 2 or (rh-4-is)/2),is,amber)
  local kx=st and sr.x+20+is or sr.x+sr.w*.36
  line(ui,row.label,sr.x+20+is,y+(st and 3 or (rh-4-lh())/2),st and sr.w-34-is or kx-sr.x-26-is,P.text)
  if st then y=y+lh()+4 end
  local n=#row.keys;local kw=math.floor((sr.x+sr.w-14-kx-(n-1)*3)/n)
  for i,k in ipairs(row.keys) do
   local kr={x=kx+(i-1)*(kw+3),y=y+2,w=kw,h=rh-8}
   key(ui,kr,k[1],k[3]==true,inside(mx,my,kr),amber)
   if k.icon then local s=math.min(kr.h-6,18);glyph(ui,k.icon,kr.x+(kr.w-s)/2,kr.y+(kr.h-s)/2,s,k[3] and amber or P.muted) end   -- v0.10.78: drawn once
   ui._settingsHits[#ui._settingsHits+1]={r=kr,row='admin_'..row.id,fn=k[2]}
  end
  y=y+rh
 end
 -- Result of the last action.
 local msg=S.admin.message
 if msg and t-S.admin.messageAt<6 then line(ui,msg,sr.x+14,y+2,sr.w-28,S.admin.ok and P.accent or red) end
 -- 1.0.7b: one key opens the admin panel (1.0.12: drawn at the top of this column)
end
-- 1.0.12 (user: "make the button in the PDA for admins better and bigger ... more fast buttons outside of the admin
-- panel"): the admin panel key - the server glyph, its name and what it holds - and the QUICK ACTIONS tiles
function S.BigAdminKey(ui,r,title,sub,mx,my,fn,row)
 local over=inside(mx,my,r)
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,over and P.buttonHover or P.button,1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,over and 1 or .75,amber[1],amber[2],amber[3]);ui:drawRect(r.x+6,r.y+r.h-3,r.w-12,2,.9,amber[1],amber[2],amber[3])
 local is=math.min(r.h-12,40);glyph(ui,'Server',r.x+12,r.y+(r.h-is)/2,is,amber)
 local tx=r.x+22+is;local tw=r.w-34-is
 if sub and r.h>=lh(UIFont.Medium)+lh()+10 then
  local top=r.y+(r.h-lh(UIFont.Medium)-lh()-2)/2
  line(ui,title,tx,top,tw,amber,UIFont.Medium);line(ui,sub,tx,top+lh(UIFont.Medium)+2,tw,P.muted)
 else line(ui,title,tx,r.y+(r.h-lh(UIFont.Medium))/2,tw,amber,UIFont.Medium) end
 ui._settingsHits[#ui._settingsHits+1]={r=r,row=row or 'console',fn=fn}
end
function S.BigKeyHeight() return math.max(46,lh(UIFont.Medium)+lh()+18) end
-- ends every running event (XP, box hunt, the drops): only the ones running
function S.EndEvents()
 local n=0;local okB,B=pcall(require,'PRPGE_XPBoostClient');local okD,D=pcall(require,'PRPGE_DropEventsClient')
 if okB and type(B)=='table' then
  if safe(function() return B.Active() end,false) then S.Admin('XPBoostEnd',{});n=n+1 end
  if safe(function() return B.HuntActive() end,false) then S.Admin('BoxHuntEnd',{});n=n+1 end
 end
 if okD and type(D)=='table' then for _,k in ipairs({'blood','soul','marrow','bile','money'}) do if safe(function() return D.On(k) end,false) then S.Admin('DropEventEnd',{kind=k});n=n+1 end end end
 if n==0 then S.admin.message=T('AdminEvNone','No event running.');S.admin.messageAt=now();S.admin.ok=true end
 return n
end
function S.QuickActions()
 local function act(cmd,args) return function() S.Admin(cmd,args) end end
 return {
  {'Heart',T('AdminQkHeal','Heal'),act('Heal',{})},
  {'XP',T('AdminQkXP','XP x2 1 h'),act('XPBoost',{mult=2,minutes=60})},
  {'Parcel',T('AdminQkHunt','Box hunt'),act('BoxHunt',{chance=5,minutes=60})},
  {'Coin',T('AdminQkMoney','Money x2'),act('DropEvent',{kind='money',v=2,minutes=30})},
  {'Item_PRPGE_EvilBlood',T('AdminQkBlood','Evil Blood'),act('DropEvent',{kind='blood',v=25,minutes=30})},
  {'Item_PRPGE_EvilSoul',T('AdminQkSoul','Evil Souls'),act('DropEvent',{kind='soul',v=25,minutes=30})},
  {'Timer',T('AdminQkEvents','Events'),function() local Con=require 'PRPGE_AdminConsole';local w=Con.Open(getSpecificPlayer(0));if w and w.go then w:go('events') end end},
  {'Reset',T('AdminQkEnd','End all'),function() S.EndEvents() end,red},
 }
end
local itemTex={}
function S.RenderQuick(ui,x,y,w,mx,my)
 local list=S.QuickActions();local per=4;local gap=4;local tw=math.floor((w-(per-1)*gap)/per);local th=math.max(40,lh()+28)
 for i,q in ipairs(list) do
  local kr={x=x+((i-1)%per)*(tw+gap),y=y+math.floor((i-1)/per)*(th+gap),w=tw,h=th};local over=inside(mx,my,kr);local c=q[4] or amber
  Skin.Rounded(ui,kr.x,kr.y,kr.w,kr.h,6,over and P.buttonHover or P.screen,1)
  ui:drawRectBorder(kr.x,kr.y,kr.w,kr.h,over and .95 or .45,c[1],c[2],c[3])
  local is=th-lh()-12
  if q[1]:sub(1,5)=='Item_' then
   if itemTex[q[1]]==nil then itemTex[q[1]]=getTexture('media/textures/'..q[1]..'.png') or getTexture(q[1]) or false end
   if itemTex[q[1]] then ui:drawTextureScaled(itemTex[q[1]],kr.x+(kr.w-is)/2,kr.y+4,is,is,1,1,1,1) end
  else glyph(ui,q[1],kr.x+(kr.w-is)/2,kr.y+4,is,c) end
  local lw=math.min(width(q[2]),kr.w-6);line(ui,q[2],kr.x+(kr.w-lw)/2,kr.y+kr.h-lh()-4,kr.w-6,over and P.text or P.muted)
  ui._settingsHits[#ui._settingsHits+1]={r=kr,row='quick'..i,fn=q[3]}
 end
 return math.ceil(#list/per)*(th+gap)
end
function S.Click(ui,x,y)
 for _,h in ipairs(ui._settingsHits or {}) do
  if inside(x,y,h.r) then PDA.Sound('Key');pcall(h.fn,ui);return true end
 end
 return false
end
return S
