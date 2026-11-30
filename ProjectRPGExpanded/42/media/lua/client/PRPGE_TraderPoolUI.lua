-- v0.10.72: trader stock editor (admins; single player: the player). Pick a trader, then her
-- list FOR SALE or WANTED: add any item the game knows (other mods too, by search), change
-- its base price, the minimum / maximum amount she has or wants each restock and, for sale,
-- the relationship level needed. The server checks and stores everything (PRPGE_TraderPoolServer).
require 'ISUI/ISPanel'
require 'ISUI/ISButton'
require 'ISUI/ISTextEntryBox'
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local L=require 'PRPGE_Localization'
local Skin=require 'PRPGE_Skin'
local C=require 'PRPGE_SettingsClient'
local U=ISPanel:derive('PRPGE_TraderPoolUI')
U.MODULE='PRPGETraderPool'
U.state={data=nil,draft={},message=nil,ok=true}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function T(key,...) local s=L.Get('TrPool'..key);if select('#',...)>0 then local ok,r=pcall(string.format,s,...);if ok then return r end end;return s end
local function copy(e,kind)
 local c={item=e.item,price=e.price}
 if kind=='sells' then c.stock={e.stock[1],e.stock[2]};c.tier=e.tier else c.want={e.want[1],e.want[2]} end
 return c
end
local function copyList(l,kind) local out={};for i=1,#(l or {}) do out[i]=copy(l[i],kind) end;return out end
local function num(s) s=tostring(s or ''):gsub('%s','');return tonumber(s) end
function U.Request(command,args)
 local p=getSpecificPlayer and getSpecificPlayer(0);if not p then return false end
 if single() then return PRPGE_SP_TraderPool and PRPGE_SP_TraderPool(p,command,args or {}) or false end
 if sendClientCommand then sendClientCommand(p,U.MODULE,command,args or {});return true end
 return false
end
-- Display name of an item type (the type itself when the game does not know it).
local names={}
function U.ItemName(full)
 if names[full]==nil then
  local n=false
  if getScriptManager then pcall(function() local it=getScriptManager():FindItem(full);if it then n=it:getDisplayName() end end) end
  names[full]=n or false
 end
 return names[full] or full
end
-- Every item the game knows (once): {full, name, low}.
local all
function U.AllItems()
 if all then return all end
 all={}
 if getScriptManager then pcall(function()
  local list=getScriptManager():getAllItems()
  for i=0,list:size()-1 do
   local it=list:get(i);local full=it:getFullName();local name=it:getDisplayName() or full
   local hidden=it.isHidden and it:isHidden()
   if full and not hidden then all[#all+1]={full=full,name=name,low=(tostring(name)..' '..tostring(full)):lower()} end
  end
 end) end
 table.sort(all,function(a,b) return a.name<b.name end)
 return all
end
function U.Search(text,max)
 text=tostring(text or ''):lower():gsub('^%s+',''):gsub('%s+$','')
 local out={};if #text<2 then return out end
 for _,e in ipairs(U.AllItems()) do if e.low:find(text,1,true) then out[#out+1]=e;if #out>=(max or 200) then break end end end
 return out
end
----------------------------------------------------------------------------
-- Window.
----------------------------------------------------------------------------
local function tint(b)
 local function c(r,g,bb,a) if Skin.Recolor then r,g,bb=Skin.Recolor(r,g,bb) end;return {r=r,g=g,b=bb,a=a} end
 b.backgroundColor=c(.026,.078,.052,1);b.backgroundColorMouseOver=c(.052,.150,.098,1)
 b.borderColor=c(.17,.50,.34,1);b.textColor=c(.84,.95,.87,1)
end
function U:button(title,x,y,w,fn)
 local b=ISButton:new(x,y,w,26,title,self,fn);b:initialise();b:instantiate();self:addChild(b);tint(b);return b
end
function U:entry(text,x,y,w)
 local e=ISTextEntryBox:new(tostring(text or ''),x,y,w,24);e:initialise();e:instantiate();self:addChild(e);return e
end
function U:traders()
 local out={};local d=U.state.data
 for _,t in ipairs(d and d.traders or {}) do if t.active then out[#out+1]=t end end
 return out
end
function U:current()
 local list=self:traders();if #list==0 then return nil end
 self.ti=math.max(1,math.min(#list,self.ti or 1));return list[self.ti]
end
-- The working copy of a trader's lists (edits stay here until Save).
function U:draft(t)
 local d=U.state.draft[t.id]
 if not d or d.rev~=t.rev then d={rev=t.rev,sells=copyList(t.sells,'sells'),buys=copyList(t.buys,'buys'),dirty=false};U.state.draft[t.id]=d end
 return d
end
function U:list()
 local t=self:current();if not t then return {},nil end
 local d=self:draft(t);return d[self.kind],d
end
function U:fill(e)
 local kind=self.kind
 self.fItem:setText(e and e.item or '');self.fPrice:setText(e and tostring(e.price) or '')
 local q=e and (kind=='sells' and e.stock or e.want) or {}
 self.fMin:setText(q[1] and tostring(q[1]) or '');self.fMax:setText(q[2] and tostring(q[2]) or '')
 self.fTier:setText(kind=='sells' and tostring(e and e.tier or 1) or '-')
end
function U:read()
 local e={item=tostring(self.fItem:getText() or ''):gsub('%s',''),price=num(self.fPrice:getText())}
 local q={num(self.fMin:getText()),num(self.fMax:getText())}
 if self.kind=='sells' then e.stock=q;e.tier=num(self.fTier:getText()) else e.want=q end
 local P=require 'PRPGE_TraderPool'
 local why=P.Check(e,self.kind)
 if why then self:say(T(why),false);return nil end
 local known=true
 if getScriptManager then local ok,it=pcall(function() return getScriptManager():FindItem(e.item) end);known=ok and it~=nil end
 if not known then self:say(T('Unknown'),false);return nil end
 return e
end
function U:say(text,ok) U.state.message=text;U.state.ok=ok~=false end
function U:onAdd()
 local list,d=self:list();if not d then return end
 local e=self:read();if not e then return end
 for _,x in ipairs(list) do if x.item==e.item then self:say(T('Duplicate'),false);return end end
 if #list>=require('PRPGE_TraderPool').MAX then self:say(T('TooMany'),false);return end
 list[#list+1]=e;self.sel=#list;d.dirty=true;self:say(T('Added'),true)
 self.page=math.ceil(#list/self.rows)
end
function U:onUpdate()
 local list,d=self:list();if not d or not list[self.sel or 0] then self:say(T('PickRow'),false);return end
 local e=self:read();if not e then return end
 for i,x in ipairs(list) do if i~=self.sel and x.item==e.item then self:say(T('Duplicate'),false);return end end
 list[self.sel]=e;d.dirty=true;self:say(T('Updated'),true)
end
function U:onRemove()
 local list,d=self:list();if not d or not list[self.sel or 0] then self:say(T('PickRow'),false);return end
 if #list<=1 then self:say(T('Empty'),false);return end
 table.remove(list,self.sel);self.sel=nil;d.dirty=true;self:fill(nil);self:say(T('Removed'),true)
end
function U:onSave()
 local t=self:current();if not t then return end
 local d=self:draft(t);self:say(T('Sending'),true)
 U.Request('Save',{tr=t.id,rev=t.rev,sells=d.sells,buys=d.buys})
end
function U:onReset() local t=self:current();if t then self:say(T('Sending'),true);U.Request('Reset',{tr=t.id,rev=t.rev}) end end
function U:onReload() U.state.draft={};self.sel=nil;self:fill(nil);self:say(T('Loading'),true);U.Request('Get',{}) end
function U:onTrader(d) local n=#self:traders();if n==0 then return end;self.ti=PRPGE_Wrap((self.ti or 1)+d,n);self.sel=nil;self.page=1;self:fill(nil) end
function U:onKind(kind) self.kind=kind;self.sel=nil;self.page=1;self:fill(nil);self.fTier:setVisible(kind=='sells') end
function U:onSearch() self.found=U.Search(self.fSearch:getText(),200);self.fpage=1;if #self.found==0 then self:say(T('NoResults'),false) end end
function U:prerender()
 if not C.CanOpen() then self:close();return end
 ISPanel.prerender(self)
 Skin.Decor(self,0,0,self.width,self.height,Skin.EDGE,.35)
 local TX,MU=Skin.TEXT,Skin.MUTED
 self:drawText(T('Title'),22,15,Skin.IVORY[1],Skin.IVORY[2],Skin.IVORY[3],1,UIFont.Medium)
 self:drawText(T('Note'),22,46,MU[1],MU[2],MU[3],1,UIFont.Small)
 local t=self:current();self.hits={}
 if not t then self:drawText(T(U.state.data and 'NoTraders' or 'Loading'),22,120,TX[1],TX[2],TX[3],1,UIFont.Small);return end
 local d=self:draft(t)
 self:drawText(t.name..'   '..((d.dirty and T('Unsaved')) or (t.custom and T('Edited')) or T('Default')),64,82,TX[1],TX[2],TX[3],1,UIFont.Small)
 self.bSells.borderColor.a=self.kind=='sells' and 1 or .35;self.bBuys.borderColor.a=self.kind=='buys' and 1 or .35
 -- Left: the list.
 local list=d[self.kind];local lx,ly,lw=22,150,math.floor(self.width*.55)-30
 local mx,my=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
 self:drawText(T('Item'),lx+6,ly-20,MU[1],MU[2],MU[3],1,UIFont.Small)
 self:drawText(T(self.kind=='sells' and 'Price' or 'Pays'),lx+lw*.56,ly-20,MU[1],MU[2],MU[3],1,UIFont.Small)
 self:drawText(T(self.kind=='sells' and 'Stock' or 'Wants'),lx+lw*.72,ly-20,MU[1],MU[2],MU[3],1,UIFont.Small)
 if self.kind=='sells' then self:drawText(T('Level'),lx+lw*.88,ly-20,MU[1],MU[2],MU[3],1,UIFont.Small) end
 local pages=math.max(1,math.ceil(#list/self.rows));self.page=math.max(1,math.min(pages,self.page or 1))
 for k=1,self.rows do
  local i=(self.page-1)*self.rows+k;local e=list[i];if not e then break end
  local y=ly+(k-1)*26;local r={x=lx,y=y,w=lw,h=24}
  local on=self.sel==i;local over=mx>=r.x and my>=r.y and mx<r.x+r.w and my<r.y+r.h
  self:drawRect(r.x,r.y,r.w,r.h,on and .55 or over and .35 or .18,Skin.EDGE[1],Skin.EDGE[2],Skin.EDGE[3])
  local q=self.kind=='sells' and e.stock or e.want
  self:drawText(U.ItemName(e.item),lx+6,y+4,TX[1],TX[2],TX[3],1,UIFont.Small)
  self:drawText('$'..tostring(e.price),lx+lw*.56,y+4,TX[1],TX[2],TX[3],1,UIFont.Small)
  self:drawText(tostring(q[1])..' - '..tostring(q[2]),lx+lw*.72,y+4,TX[1],TX[2],TX[3],1,UIFont.Small)
  if self.kind=='sells' then self:drawText(tostring(e.tier),lx+lw*.88,y+4,TX[1],TX[2],TX[3],1,UIFont.Small) end
  self.hits[#self.hits+1]={r=r,fn=function() self.sel=i;self:fill(e) end}
 end
 self:drawText(self.page..' / '..pages..'   ('..#list..')',lx+lw/2-30,ly+self.rows*26+8,MU[1],MU[2],MU[3],1,UIFont.Small)
 -- Right: the edit fields and the item search.
 local rx=self.rx
 self:drawText(T('Item'),rx,self.fItem.y+4,MU[1],MU[2],MU[3],1,UIFont.Small)
 self:drawText(T(self.kind=='sells' and 'Price' or 'Pays'),rx,self.fPrice.y+4,MU[1],MU[2],MU[3],1,UIFont.Small)
 self:drawText(T('Min'),rx,self.fMin.y+4,MU[1],MU[2],MU[3],1,UIFont.Small)
 self:drawText(T('Max'),self.fMax.x-60,self.fMax.y+4,MU[1],MU[2],MU[3],1,UIFont.Small)
 if self.kind=='sells' then self:drawText(T('Level'),self.fTier.x-60,self.fTier.y+4,MU[1],MU[2],MU[3],1,UIFont.Small) end
 local item=tostring(self.fItem:getText() or '')
 if item~='' then self:drawText(U.ItemName(item),self.fItem.x,self.fItem.y+26,TX[1],TX[2],TX[3],.9,UIFont.Small) end
 local found=self.found or {};local fy=self.fSearch.y+32;local fw=self.width-22-rx
 local fpages=math.max(1,math.ceil(#found/self.frows));self.fpage=math.max(1,math.min(fpages,self.fpage or 1))
 for k=1,self.frows do
  local i=(self.fpage-1)*self.frows+k;local e=found[i];if not e then break end
  local y=fy+(k-1)*24;local r={x=rx,y=y,w=fw,h=22}
  local over=mx>=r.x and my>=r.y and mx<r.x+r.w and my<r.y+r.h
  self:drawRect(r.x,r.y,r.w,r.h,over and .35 or .15,Skin.EDGE[1],Skin.EDGE[2],Skin.EDGE[3])
  self:drawText(e.name..'  ('..e.full..')',rx+6,y+3,TX[1],TX[2],TX[3],1,UIFont.Small)
  self.hits[#self.hits+1]={r=r,fn=function() self.fItem:setText(e.full) end}
 end
 if #found>0 then self:drawText(self.fpage..' / '..fpages,rx+fw/2-20,fy+self.frows*24+4,MU[1],MU[2],MU[3],1,UIFont.Small) end
 local msg=U.state.message
 if msg then local c=U.state.ok and {.55,.95,.65} or {1,.45,.35};self:drawText(msg,22,self.height-84,c[1],c[2],c[3],1,UIFont.Small) end
end
function U:onMouseDown(x,y)
 for _,h in ipairs(self.hits or {}) do
  if x>=h.r.x and y>=h.r.y and x<h.r.x+h.r.w and y<h.r.y+h.r.h then h.fn();return true end
 end
 return ISPanel.onMouseDown(self,x,y)
end
function U:close() self:removeFromUIManager();U.instance=nil end
function U.Open(player)
 if not C.CanOpen() then return nil end
 if U.instance then U.instance:close() end
 local core=getCore();local w=math.min(1100,core:getScreenWidth()-40);local h=math.min(720,core:getScreenHeight()-60)
 local self=U:new((core:getScreenWidth()-w)/2,(core:getScreenHeight()-h)/2,w,h)
 self:initialise();self:instantiate();self.moveWithMouse=true
 self.backgroundColor={r=Skin.BG[1],g=Skin.BG[2],b=Skin.BG[3],a=.97};self.borderColor={r=Skin.EDGE[1],g=Skin.EDGE[2],b=Skin.EDGE[3],a=1}
 self.kind='sells';self.ti=1;self.page=1;self.fpage=1;self.found={}
 self.rows=math.max(6,math.floor((h-150-130)/26));self.frows=math.max(4,math.floor((h-450)/24))
 self:button('<',22,78,34,function() self:onTrader(-1) end)
 self:button('>',math.floor(w*.55)-60,78,34,function() self:onTrader(1) end)
 self.bSells=self:button(T('ForSale'),math.floor(w*.55)+10,78,140,function() self:onKind('sells') end)
 self.bBuys=self:button(T('Wanted'),self.bSells.x+150,78,140,function() self:onKind('buys') end)
 self:button(T('Prev'),22,h-122,110,function() self.page=(self.page or 1)-1 end)
 self:button(T('Next'),math.floor(w*.55)-140,h-122,110,function() self.page=(self.page or 1)+1 end)
 local rx=math.floor(w*.55)+10;self.rx=rx;local fx=rx+110;local fw=w-22-fx
 self.fItem=self:entry('',fx,124,fw)
 self.fPrice=self:entry('',fx,170,90);self.fTier=self:entry('1',fx+fw-90,170,90)
 self.fMin=self:entry('',fx,200,90);self.fMax=self:entry('',fx+fw-90,200,90)
 local bw=math.floor((w-22-rx-16)/3)
 self:button(T('Add'),rx,236,bw,function() self:onAdd() end)
 self:button(T('Update'),rx+bw+8,236,bw,function() self:onUpdate() end)
 self:button(T('Remove'),rx+2*(bw+8),236,bw,function() self:onRemove() end)
 self.fSearch=self:entry('',rx,286,w-22-rx-130)
 self:button(T('Search'),w-22-120,286,120,function() self:onSearch() end)
 self:button(T('Prev'),rx,h-122,110,function() self.fpage=(self.fpage or 1)-1 end)
 self:button(T('Next'),w-22-110,h-122,110,function() self.fpage=(self.fpage or 1)+1 end)
 self:button(T('Save'),22,h-50,200,function() self:onSave() end)
 self:button(T('Reset'),232,h-50,200,function() self:onReset() end)
 self:button(T('Reload'),442,h-50,140,function() self:onReload() end)
 self:button(L.Get('ConfigClose'),w-142,h-50,120,function() self:close() end)
 self:fill(nil);self:addToUIManager();self:bringToTop();U.instance=self;PRPGE_TraderPoolInstance=self
 self:onReload()
 return self
end
U.HANDLERS={
 Pools=function(a) U.state.data=a;U.state.message=nil end,
 Result=function(a)
  local code=tostring(a.code or 'Failed');local text=T(code)
  if a.row then text=text..'  ('..T(a.list=='buys' and 'Wanted' or 'ForSale')..' #'..tostring(a.row)..')' end
  U.state.message=text;U.state.ok=a.ok==true
  if a.ok and a.tr then U.state.draft[tostring(a.tr)]=nil end
 end,
}
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(function(module,command,args)
 if module~=U.MODULE or type(args)~='table' then return end
 local h=U.HANDLERS[command];if h then local ok,err=pcall(h,args);if not ok then print('[PRPGE TraderPool] '..tostring(err)) end end
end) end
PRPGE_TraderPoolUI=U
return U
