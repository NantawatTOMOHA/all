require 'ISUI/ISPanel'
require 'ISUI/ISButton'
require 'ISUI/ISTextEntryBox'
local S=require 'PRPGE_Settings'
local C=require 'PRPGE_SettingsClient'
local L=require 'PRPGE_Localization'
local Skin=require 'PRPGE_Skin'
local P=ISPanel:derive('PRPGE_SettingsPanel')
-- 1.0.12 (user): the sections of the settings layout (shared/PRPGE_SettingsLayout.lua), the most important first; in each
-- its switch and main values, then MORE OPTIONS
local LAY=require 'PRPGE_SettingsLayout'
local groups=LAY.Ids()
P.GROUPS=groups
local GROUP_KEY={};for _,s in ipairs(LAY.SECTIONS) do GROUP_KEY[s.id]=s.key end
-- A number as typed (a comma works as the decimal point too).
local function parse(s) s=tostring(s or ''):gsub('%s',''):gsub(',','.');return tonumber(s) end
local function show(v)
 if type(v)~='number' then return tostring(v) end
 if v==math.floor(v) then return string.format('%d',v) end
 return (string.format('%.2f',v):gsub('0+$',''):gsub('%.$',''))
end
P.Parse=parse;P.Show=show
local function button(self,title,x,y,w,fn)
 local b=ISButton:new(x,y,w,28,title,self,fn);b:initialise();b:instantiate();self:addChild(b)
 -- PDA keys: dark phosphor body, edge and bright text in the danger colour.
 P.Tint(b);return b
end
function P:Capture()
 for key,entry in pairs(self.entries) do self.draft[key]=parse(entry:getText()) or entry:getText() end
end
function P:Page(group,page,skipCapture)
 if not skipCapture then self:Capture() end;self.group=group;self.page=page or 1
 for _,child in ipairs(self.fields) do self:removeChild(child) end
 self.fields={};self.entries={};self.rows={};self.heads={}
 -- v0.10.93: the detailed danger values (custom=true) only while the danger difficulty is Custom (6).
 local custom=math.floor(tonumber(self.draft.WorldDangerDifficulty) or 2)==6
 local matching=LAY.Rows(group,S.DEFS,function(d) return d.panel~=false and (custom or not d.custom) end)
 if self.page>math.max(1,math.ceil(#matching/math.max(1,self.pageSize or 1))) then self.page=1 end
 self.pageSize=math.max(4,math.floor((self.height-339)/34)+1);self.pageCount=math.max(1,math.ceil(#matching/self.pageSize))
 for i=(self.page-1)*self.pageSize+1,math.min(#matching,self.page*self.pageSize) do
  local y=115+(#self.rows+#self.heads)*34   -- (the MORE OPTIONS line takes a row of its own, kept apart in self.heads)
  if matching[i].head then self.heads[#self.heads+1]={y=y} else
  local d=matching[i].d;self.rows[#self.rows+1]={d=d,y=y}
  local x=self.width-210;local field
  if type(d.default)=='boolean' then
   field=button(self,L.Get(self.draft[d.key] and 'On' or 'Off'),x,y,176,function()
    self.draft[d.key]=not self.draft[d.key];self:Page(self.group,self.page)
   end)
  elseif d.choices then
   -- v0.10.72: named values (survivor mail: off / rare / normal / frequent) cycle on click.
   local cur=math.floor(tonumber(self.draft[d.key]) or d.default)
   field=button(self,L.Get(d.choices[cur-d.min+1] or tostring(cur)),x,y,176,function()
    local v=math.floor(tonumber(self.draft[d.key]) or d.default)
    if d.order then   -- v0.10.112: the display order (node power: x0.5, x1 ... x5)
     local i=0;for k,o in ipairs(d.order) do if o==v then i=k end end
     v=d.order[i>=#d.order and 1 or i+1]
    else v=v+1;if v>d.max then v=d.min end end
    self.draft[d.key]=v;self:Page(self.group,self.page)
   end)
  else
   field=ISTextEntryBox:new(show(self.draft[d.key]),x,y,100,26);field:initialise();field:instantiate()
   self:addChild(field);self.entries[d.key]=field
  end
  self.fields[#self.fields+1]=field
  end
 end
 self.previous:setEnable(self.page>1);self.next:setEnable(self.page<self.pageCount)
end
function P:Save()
 self:Capture()
 for _,d in ipairs(S.DEFS) do if not S.Valid(d,self.draft[d.key]) then self.status=L.Get('ConfigInvalid')..getText('UI_PRPGE_Config_'..d.key);return end end
 C.message=nil;self.status=nil
 -- 1.0.10: only the settings that differ from the server's are sent, merged there (another change meanwhile is kept)
 local diff={};for _,d in ipairs(S.DEFS) do if not S.Same(self.draft[d.key],S.Raw(d.key)) then diff[d.key]=self.draft[d.key] end end
 C.Request(self.player,'Apply',{revision=self.revision,values=diff,changed=true})
end
function P:Reload()
 C.message=nil;self.status=nil;self.awaitReload=true;C.Request(self.player)
end
-- v0.10.49: keys and frame follow the PDA danger colour.
function P.Tint(b)
 local function c(r,g,bb,a) if Skin.Recolor then r,g,bb=Skin.Recolor(r,g,bb) end;return {r=r,g=g,b=bb,a=a} end
 b.backgroundColor=c(.026,.078,.052,1);b.backgroundColorMouseOver=c(.052,.150,.098,1)
 b.borderColor=c(.17,.50,.34,1);b.textColor=c(.84,.95,.87,1);b._prpgeHue=Skin.HueShift or 0
end
function P:prerender()
 local hue=Skin.HueShift or 0
 if self._prpgeHue~=hue then
  self._prpgeHue=hue
  self.backgroundColor={r=Skin.BG[1],g=Skin.BG[2],b=Skin.BG[3],a=.97};self.borderColor={r=Skin.EDGE[1],g=Skin.EDGE[2],b=Skin.EDGE[3],a=1}
  for _,child in pairs(self.children or {}) do if child._prpgeHue~=nil then P.Tint(child) end end
 end
 if not C.CanOpen() then self:removeFromUIManager();P.instance=nil;PRPGE_SettingsPanelInstance=nil;return end
 ISPanel.prerender(self)
 Skin.Decor(self,0,0,self.width,self.height,Skin.EDGE,.35)
 self:drawRect(14,68,self.width-28,1,.8,Skin.EDGE[1],Skin.EDGE[2],Skin.EDGE[3])
 if C.message=='ConfigSaved' then self.revision=S.revision end
 if self.awaitReload and C.ready then
  self.draft=S.Snapshot();self.revision=S.revision;self.awaitReload=false;self:Page(self.group,1,true)
 end
 self:drawText(L.Get('ConfigTitle'),22,15,Skin.IVORY[1],Skin.IVORY[2],Skin.IVORY[3],1,UIFont.Medium)
 self:drawText(L.Get('ConfigNote'),22,49,Skin.MUTED[1],Skin.MUTED[2],Skin.MUTED[3],1,UIFont.Small)
 -- v0.10.72: what the setting under the mouse does, in one line.
 local mx,my=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY();local tip
 for _,hd in ipairs(self.heads or {}) do   -- 1.0.12: the detailed settings of the section from here
  self:drawRect(22,hd.y+12,self.width-44,1,.6,Skin.EDGE[1],Skin.EDGE[2],Skin.EDGE[3])
  self:drawText(L.Get('CfgMore'),22,hd.y+16,Skin.MUTED[1],Skin.MUTED[2],Skin.MUTED[3],1,UIFont.Small)
 end
 for _,row in ipairs(self.rows) do
  local over=mx>=14 and mx<=self.width-14 and my>=row.y-3 and my<row.y+31
  if over then self:drawRect(14,row.y-3,self.width-28,32,.35,Skin.EDGE[1],Skin.EDGE[2],Skin.EDGE[3]);tip=row.d.key end
  self:drawText(getText('UI_PRPGE_Config_'..row.d.key),22,row.y+4,Skin.TEXT[1],Skin.TEXT[2],Skin.TEXT[3],1,UIFont.Small)
  if type(row.d.default)~='boolean' and not row.d.choices then self:drawText(show(row.d.min)..' - '..show(row.d.max),self.width-102,row.y+5,.5,.56,.54,1,UIFont.Small) end
 end
 local tipText=tip and getText('UI_PRPGE_ConfigTip_'..tip)
 if tipText and tipText~='UI_PRPGE_ConfigTip_'..tip then
  local tm=getTextManager();local maxW=self.width-44;local sc=1
  if tm and tm.MeasureStringX then local w=tm:MeasureStringX(UIFont.Small,tipText);if w>maxW then sc=maxW/w end end
  if self.drawTextZoomed then self:drawTextZoomed(tipText,22,self.height-190,sc,.85,.80,.62,1,UIFont.Small)
  else self:drawText(tipText,22,self.height-190,.85,.80,.62,1,UIFont.Small) end
 end
 local message=self.status or (C.message and L.Get(C.message)) or (not C.ready and L.Get('ConfigLoading')) or ''
 self:drawText(message,22,self.height-111,.9,.72,.43,1,UIFont.Small)
 self:drawText(self.page..' / '..self.pageCount,self.width/2-20,self.height-150,.65,.7,.69,1,UIFont.Small)
 self.save:setEnable(C.ready and C.admin)
end
function P.Open(player)
 if not C.CanOpen() then return nil end
 if P.instance then P.instance:removeFromUIManager() end
 local core=getCore();local w=math.min(980,core:getScreenWidth()-40);local h=math.min(720,core:getScreenHeight()-60)
 local self=P:new((core:getScreenWidth()-w)/2,(core:getScreenHeight()-h)/2,w,h)
 self:initialise();self:instantiate();self.player=player;self.draft=S.Snapshot();self.revision=S.revision
 self.fields={};self.entries={};self.rows={};self.backgroundColor={r=.010,g=.030,b=.021,a=.97};self.borderColor={r=.17,g=.50,b=.34,a=1}
 self.moveWithMouse=true;self.group=groups[1];self.page=1
 for i,group in ipairs(groups) do button(self,L.Get(GROUP_KEY[group] or group),20+(i-1)*(w-40)/#groups,80,(w-40)/#groups-8,function() self:Page(group,1) end) end
 self.previous=button(self,L.Get('ConfigPrevious'),22,h-154,130,function() self:Page(self.group,self.page-1) end)
 self.next=button(self,L.Get('ConfigNext'),w-152,h-154,130,function() self:Page(self.group,self.page+1) end)
 self.save=button(self,L.Get('ConfigSave'),22,h-66,210,function() self:Save() end)
 button(self,L.Get('ConfigReload'),240,h-66,120,function() self:Reload() end)
 button(self,L.Get('ConfigClose'),w-142,h-66,120,function() self:removeFromUIManager();P.instance=nil;PRPGE_SettingsPanelInstance=nil end)
 button(self,L.Get('TrPoolOpen'),300,h-32,200,function() if C.CanOpen() and require('PRPGE_Settings').Get('AdminPanelEnabled') then require('PRPGE_TraderPoolUI').Open(player) end end)   -- v0.10.87
 button(self,L.Get('ConfigPool'),22,h-32,270,function() if C.admin and require('PRPGE_Settings').Get('AdminPanelEnabled') then require('RPG_Client_BoxAdminUI').Open(player) end end)
 button(self,L.Get('ConfigDefaults'),w-352,h-32,330,function()
  self:Capture();for _,d in ipairs(LAY.Keys(self.group,S.DEFS)) do self.draft[d.key]=d.default end;self:Page(self.group,1,true)
 end)
 self:Page(groups[1],1);self:addToUIManager();P.instance=self;PRPGE_SettingsPanelInstance=self;self:Reload();return self
end
return P
