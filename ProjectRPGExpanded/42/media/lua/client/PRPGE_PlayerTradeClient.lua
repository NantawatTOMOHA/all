-- Survivor PDA 1.0.12 (user): live TRADES between online survivors, client side. Keeps the server's view of the trade
-- (both offers, READY, the swap), the requests waiting for an answer (a card slides in at the top of the screen like a
-- contact request: TRADE REQUEST - ACCEPT / DECLINE, with the time left) and the end of the last trade (done / failed /
-- closed) until the survivor closes it. Nothing is decided here. Module PRPGETrade.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
require 'ISUI/ISPanel'
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local Mail=require 'PRPGE_MailClient'
local Faces=require 'PRPGE_ContactPortrait'
local Q={MODULE='PRPGETrade',s=nil,invites={},out=nil,last=nil,status=nil,statusAt=-100,statusOk=true,W=460,H=132}
local P=PDA.P
local gold={1,.83,.40};local red={1,.36,.30}
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function player() return getSpecificPlayer and getSpecificPlayer(0) or nil end
local function T(key,fallback)
 local ok,s=pcall(getText,'UI_PRPGE_'..key);if ok and type(s)=='string' and s~='UI_PRPGE_'..key then return s end;return fallback
end
Q.T=T
local function single() return Mail.Single and Mail.Single() end
local function list(v) local out={};if type(v)=='table' then for i=1,#v do out[#out+1]=v[i] end end;return out end
function Q.Ask(command,args)
 local p=player();if not p then return false end
 if single() then return PRPGE_SP_Trade and PRPGE_SP_Trade(p,command,args or {}) or false end
 if sendClientCommand then sendClientCommand(p,Q.MODULE,command,args or {});return true end
 return false
end
local function cfg(key) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);return not ok or v~=false end
function Q.Enabled() return cfg('MailEnabled') and cfg('PlayerTradeEnabled') and not single() end
function Q.SetStatus(text,ok) Q.status=text;Q.statusOk=ok~=false;Q.statusAt=now();if Mail.SetStatus then Mail.SetStatus(text,ok) end end
-- a server code in the survivor's language (TradeCant_<why>: why an item cannot be offered)
function Q.CodeText(code)
 code=tostring(code or 'TradeFailed');local w=code:match('^TradeCant_(%a+)$')
 if w then return T('TrdCant','Cannot be traded')..': '..T('TrdWhy_'..w,w) end
 return T('TrdR_'..code,code)
end
function Q.Sound(name) if PDA.Sound then PDA.Sound(name) end end
-- the trade page is on screen while a trade runs or its end has not been closed
function Q.Active() return Q.s~=nil or Q.last~=nil end
function Q.Pending(u) local o=Q.out;return o~=nil and o.u==u and now()<o.til end
function Q.Invite(u) Q.out={u=u,til=now()+5};Q.SetStatus(T('TrdSending','Sending the request...'),true);return Q.Ask('Invite',{u=u}) end
function Q.Unvite(u) Q.out=nil;return Q.Ask('Unvite',{u=u}) end
function Q.Answer(u,accept)
 Q.Drop(u);Q.Ask('Answer',{u=u,accept=accept==true})
 if accept then Q.OpenPage() end
end
function Q.Cancel() return Q.Ask('Cancel',{}) end
function Q.Put(ids) if #ids>0 then return Q.Ask('Put',{ids=ids}) end end
function Q.Take(ids) if #ids>0 then return Q.Ask('Take',{ids=ids}) end end
function Q.Ready(on) return Q.Ask('Ready',{on=on~=false,rev=Q.s and Q.s.rev or nil}) end   -- the offer seen
function Q.Money(n) return Q.Ask('Money',{n=math.max(0,math.floor(tonumber(n) or 0))}) end
function Q.CloseEnd() Q.last=nil end
-- the PDA on CONTACTS (opened when it is closed)
function Q.OpenPage()
 local D=PDA;local UI=D.UI
 if UI and UI.instance then D.Tab='contacts' elseif UI and UI.open then D._nextTab='contacts';pcall(UI.open,player()) end
end
----------------------------------------------------------------------------
-- Requests on screen.
----------------------------------------------------------------------------
function Q.Push(r)
 for i,x in ipairs(Q.invites) do if x.u==r.u then table.remove(Q.invites,i);break end end
 Q.invites[#Q.invites+1]=r;Q.Ensure();if #Q.invites==1 then Q.shownAt=now() end
end
function Q.Drop(u)
 for i,x in ipairs(Q.invites) do if x.u==u then table.remove(Q.invites,i);Q.shownAt=now();break end end
 if #Q.invites==0 and Q.panel then Q.panel:setVisible(false) end
end
function Q.Current()
 local t=now()
 while #Q.invites>0 do local r=Q.invites[1];if t<r.til then return r end;table.remove(Q.invites,1);Q.shownAt=t end
end
local Panel=ISPanel:derive('PRPGE_TradeAlertPanel')
local function screen() local c=getCore and getCore();if not c then return 1280,720 end;return c:getScreenWidth(),c:getScreenHeight() end
function Q.Ensure()
 if Q.panel then Q.panel:setVisible(true);return Q.panel end
 local sw=screen()
 local p=Panel:new(math.floor((sw-Q.W)/2),-Q.H,Q.W,Q.H)
 p:initialise();p.keepOnScreen=false;p.moveWithMouse=false;p.background=false
 p:addToUIManager();p:setVisible(true)
 Q.panel=p;return p
end
local function tm() return getTextManager() end
local function lh(font) return tm():MeasureStringY(font or UIFont.Small,'Ag') end
local function inside(x,y,r) return r and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h end
local function line(ui,s,x,y,maxW,c,font,a)
 s=tostring(s);local w=tm():MeasureStringX(font or UIFont.Small,s);local sc=w>maxW and maxW/math.max(1,w) or 1
 ui:drawTextZoomed(s,x,y,sc,c[1],c[2],c[3],a or 1,font or UIFont.Small);return sc
end
function Panel:prerender() end
function Panel:render()
 local r=Q.Current()
 if not r then self:setVisible(false);return end
 if PRPGE_PDAMode and not PRPGE_PDAMode.Available(player()) then return end
 local t=now();local sw=screen();local k=math.min(1,(t-(Q.shownAt or 0))/.35);local ease=1-(1-k)^3
 -- under a contact request card when one shows
 local top=70;local CA=PRPGE_ContactAlert;if CA and CA.panel and CA.panel:isVisible() then top=top+(CA.H or 132)+10 end
 local y=math.floor(-Q.H+(Q.H+top)*ease);local x=math.floor((sw-Q.W)/2)
 if self.x~=x or self.y~=y then self:setX(x);self:setY(y) end
 if self.width~=Q.W then self:setWidth(Q.W);self:setHeight(Q.H) end
 local w,h=self.width,self.height
 Skin.Rounded(self,0,0,w,h,10,P.screen,.97)
 PDA.Panel(self,4,4,w-8,h-8,gold)
 local pulse=.5+.5*math.sin(t*6)
 self:drawRectBorder(1,1,w-2,h-2,.35+.4*pulse,gold[1],gold[2],gold[3])
 local pw,ph=84,h-24
 self:drawRect(14,12,pw,ph,1,P.well[1],P.well[2],P.well[3])
 self:drawRectBorder(14,12,pw,ph,.6,P.edge[1],P.edge[2],P.edge[3])
 Faces.Place('tradealert',self,14,12,pw,ph,{u=r.u,look=r.look,on=true})
 local tx=pw+28;local tw=w-tx-16;local ty=14
 line(self,T('TrdRequestTitle','TRADE REQUEST'),tx,ty,tw,gold);ty=ty+lh()+4
 line(self,r.n or r.u,tx,ty,tw,P.text,UIFont.Medium);ty=ty+lh(UIFont.Medium)+2
 line(self,T('TrdRequestText','wants to trade with you.'),tx,ty,tw,P.muted)
 if #Q.invites>1 then line(self,'+'..tostring(#Q.invites-1),w-40,14,30,gold) end
 -- the time left to answer
 local left=math.max(0,(r.til-t)/math.max(1,r.ttl));self:drawRect(tx,h-50,tw,3,.35,P.row[1],P.row[2],P.row[3]);self:drawRect(tx,h-50,tw*left,3,.9,gold[1],gold[2],gold[3])
 local bh=28;local bw=math.floor((tw-8)/2);local by=h-bh-14
 self._keys={{r={x=tx,y=by,w=bw,h=bh},accept=true,label=T('ContactAccept','ACCEPT'),c=P.accent},
             {r={x=tx+bw+8,y=by,w=bw,h=bh},accept=false,label=T('ContactDecline','DECLINE'),c=red}}
 local mx,my=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
 for _,kk in ipairs(self._keys) do
  local hov=inside(mx,my,kk.r)
  Skin.Rounded(self,kk.r.x,kk.r.y,kk.r.w,kk.r.h,6,hov and P.buttonHover or P.button,1)
  self:drawRectBorder(kk.r.x,kk.r.y,kk.r.w,kk.r.h,hov and .95 or .55,kk.c[1],kk.c[2],kk.c[3])
  local lw=tm():MeasureStringX(UIFont.Small,kk.label)
  line(self,kk.label,kk.r.x+(kk.r.w-math.min(lw,kk.r.w-8))/2,kk.r.y+(kk.r.h-lh())/2,kk.r.w-8,kk.c)
 end
end
function Panel:onMouseDown(x,y)
 local r=Q.Current();if not r then return true end
 for _,kk in ipairs(self._keys or {}) do
  if inside(x,y,kk.r) then Q.Sound(kk.accept and 'Key' or 'Deny');Q.Answer(r.u,kk.accept);return true end
 end
 return true
end
----------------------------------------------------------------------------
-- From the server.
----------------------------------------------------------------------------
local function view(a)
 local v={id=a.id,other=type(a.other)=='table' and a.other or {},st=a.st,rev=tonumber(a.rev) or 0,max=tonumber(a.max) or 40,swap=tonumber(a.swap) or 3200}
 for _,k in ipairs({'mine','theirs'}) do local o=type(a[k])=='table' and a[k] or {};v[k]={it=list(o.it),m=tonumber(o.m) or 0,r=o.r==true} end
 if a.st=='swap' then v.endsAt=now()+(tonumber(a.left) or 0)/1000 end
 return v
end
Q.HANDLERS={
 Invite=function(a)
  local u=tostring(a.u or '');if u=='' then return end
  local ttl=(tonumber(a.ttl) or 60000)/1000
  Q.Push({u=u,n=tostring(a.n or u),look=a.look,til=now()+ttl,ttl=ttl})
  Q.Sound('ContactRequest')
  local p=player();if p and HaloTextHelper and HaloTextHelper.addText then pcall(HaloTextHelper.addText,p,T('TrdRequestTitle','TRADE REQUEST')..': '..tostring(a.n or u)) end
 end,
 Invited=function(a) Q.out={u=tostring(a.u or ''),n=a.n,til=now()+(tonumber(a.ttl) or 60000)/1000} end,
 Uninvite=function(a) Q.Drop(tostring(a.u or '')) end,
 Declined=function(a) Q.out=nil;Q.SetStatus(tostring(a.n or a.u or '')..' '..T('TrdDeclinedNote','declined the trade.'),false);Q.Sound('ContactDeclined') end,
 Open=function(a) Q.out=nil;Q.last=nil;Q.s=view(a);Q.Drop(Q.s.other.u);Q.Sound('ContactAdded');Q.OpenPage();Q.opened=now() end,
 State=function(a)
  if a.none then Q.s=nil;return end
  local old=Q.s;Q.s=view(a)
  if Q.s.st=='swap' and not (old and old.st=='swap') then Q.swapAt=now();Q.Sound('Grow') end
  if old and old.theirs.r~=Q.s.theirs.r and Q.s.theirs.r then Q.Sound('Key') end
  Q.pending=nil
 end,
 Failed=function(a)
  Q.SetStatus(Q.CodeText(a.code)..(a.who and (' ('..tostring(a.who)..')') or ''),false);Q.Sound('Deny');Q.swapAt=nil
 end,
 Closed=function(a)
  Q.s=nil;Q.swapAt=nil;Q.pending=nil
  Q.last={kind='closed',why=tostring(a.why or 'cancel'),by=a.by,mine=a.mine==true,at=now()}
  if not a.mine then Q.Sound('ContactDeclined') end
 end,
 Done=function(a)
  Q.s=nil;Q.pending=nil
  Q.last={kind='done',got=list(a.got),gotM=tonumber(a.gotM) or 0,gave=list(a.gave),gaveM=tonumber(a.gaveM) or 0,n=a.n,fee=tonumber(a.fee) or 0,at=now()}
  Q.swapAt=nil;Q.Sound('TradeBuy')
 end,
 Result=function(a)
  local code=tostring(a.code or 'TradeFailed')
  if a.ok then if code=='TradeInvited' then Q.SetStatus(T('TrdR_TradeInvited','Trade request sent.'),true) end;return end
  Q.SetStatus(Q.CodeText(code),false);Q.Sound('Deny');Q.pending=nil
  if a.op=='Invite' then Q.out=nil end
 end,
}
function Q.OnServer(module,command,args)
 if module~=Q.MODULE or type(args)~='table' then return end
 local h=Q.HANDLERS[command];if h then local ok,err=pcall(h,args);if not ok then print('[PRPGE Trade] '..tostring(err)) end end
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(Q.OnServer) end
-- after a join: a trade or a request still running
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() Q.s=nil;Q.last=nil;Q.invites={} end) end
if Events and Events.OnTick then
 local ticks=0
 local function first() ticks=ticks+1;if ticks>=360 and player() then Events.OnTick.Remove(first);if Q.Enabled() then Q.Ask('Sync',{}) end end end
 Events.OnTick.Add(first)
end
PRPGE_PlayerTrade=Q
return Q
