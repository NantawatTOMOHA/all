-- v0.10.54: contact request alert. When a survivor near you sends a request, a
-- PDA-style card slides in at the top of the screen (PDA open or not) with
-- their 3D portrait: "X wants to add you to their contacts" - ACCEPT / DECLINE.
-- Several requests queue up; the same requests are listed in CONTACTS.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
require 'ISUI/ISPanel'
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local Mail=require 'PRPGE_MailClient'
local Faces=require 'PRPGE_ContactPortrait'
local A={queue={},W=460,H=132}
local P=PDA.P
local amber={1,.70,.26};local red={1,.36,.30}
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function T(key,fallback)
 local ok,s=pcall(getText,'UI_PRPGE_'..key);if ok and type(s)=='string' and s~='UI_PRPGE_'..key then return s end;return fallback
end
local function tm() return getTextManager() end
local function lh(font) return tm():MeasureStringY(font or UIFont.Small,'Ag') end
local function inside(x,y,r) return r and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h end
local function line(ui,s,x,y,maxW,c,font,a)
 s=tostring(s);local w=tm():MeasureStringX(font or UIFont.Small,s);local sc=w>maxW and maxW/math.max(1,w) or 1
 ui:drawTextZoomed(s,x,y,sc,c[1],c[2],c[3],a or 1,font or UIFont.Small);return sc
end
local function screen()
 local c=getCore and getCore();if not c then return 1280,720 end
 return c:getScreenWidth(),c:getScreenHeight()
end
function A.Push(u)
 if not u or u=='' then return end
 for _,q in ipairs(A.queue) do if q==u then return end end
 A.queue[#A.queue+1]=u;A.Ensure();if #A.queue==1 then A.shownAt=now() end
end
function A.Drop(u)
 for i,q in ipairs(A.queue) do if q==u then table.remove(A.queue,i);A.shownAt=now();break end end
 if #A.queue==0 and A.panel then A.panel:setVisible(false);Faces.HideAll() end
end
function A.Current()
 while #A.queue>0 do
  local r=Mail.Request(A.queue[1]);if r then return r end
  table.remove(A.queue,1)
 end
end
local Panel=ISPanel:derive('PRPGE_ContactAlertPanel')
function A.Ensure()
 if A.panel then A.panel:setVisible(true);return A.panel end
 local sw=screen()
 local p=Panel:new(math.floor((sw-A.W)/2),-A.H,A.W,A.H)
 p:initialise();p.keepOnScreen=false;p.moveWithMouse=false
 p.background=false
 p:addToUIManager();p:setVisible(true)
 A.panel=p;return p
end
function Panel:prerender() end
function Panel:render()
 local r=A.Current()
 if not r then self:setVisible(false);Faces.HideAll();return end
 -- v0.10.55: immersive mode without a PDA: the request waits (CONTACTS) until one is carried.
 if PRPGE_PDAMode and not PRPGE_PDAMode.Available(getSpecificPlayer and getSpecificPlayer(0)) then self:setVisible(false);Faces.HideAll();A.waiting=true;return end
 -- Slide in from the top edge.
 local sw=screen();local k=math.min(1,(now()-(A.shownAt or 0))/.35);local ease=1-(1-k)^3
 local y=math.floor(-A.H+(A.H+70)*ease)
 if self.width~=A.W then self:setWidth(A.W);self:setHeight(A.H) end
 local x=math.floor((sw-A.W)/2)
 if self.x~=x or self.y~=y then self:setX(x);self:setY(y) end
 local w,h=self.width,self.height
 Skin.Rounded(self,0,0,w,h,10,P.screen,.97)
 PDA.Panel(self,4,4,w-8,h-8,amber)
 local pulse=.5+.5*math.sin(now()*6)
 self:drawRectBorder(1,1,w-2,h-2,.35+.4*pulse,amber[1],amber[2],amber[3])
 -- Portrait well.
 local pw,ph=84,h-24
 self:drawRect(14,12,pw,ph,1,P.well[1],P.well[2],P.well[3])
 self:drawRectBorder(14,12,pw,ph,.6,P.edge[1],P.edge[2],P.edge[3])
 Faces.Place('alert',self,14,12,pw,ph,{u=r.u,look=r.look,on=true})
 local tx=pw+28;local tw=w-tx-16;local ty=14
 line(self,T('ContactRequestTitle','CONTACT REQUEST'),tx,ty,tw,amber);ty=ty+lh()+4
 line(self,r.n or r.u,tx,ty,tw,P.text,UIFont.Medium);ty=ty+lh(UIFont.Medium)+2
 line(self,T('ContactRequestText','wants to add you to their contacts.'),tx,ty,tw,P.muted)
 if #A.queue>1 then line(self,'+'..tostring(#A.queue-1),w-40,14,30,amber) end
 -- Keys.
 local bh=28;local bw=math.floor((tw-8)/2);local by=h-bh-14
 self._keys={{r={x=tx,y=by,w=bw,h=bh},accept=true,label=T('ContactAccept','ACCEPT'),c=P.accent},
             {r={x=tx+bw+8,y=by,w=bw,h=bh},accept=false,label=T('ContactDecline','DECLINE'),c=red}}
 local mx,my=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
 for _,k in ipairs(self._keys) do
  local hov=inside(mx,my,k.r)
  Skin.Rounded(self,k.r.x,k.r.y,k.r.w,k.r.h,6,hov and P.buttonHover or P.button,1)
  self:drawRectBorder(k.r.x,k.r.y,k.r.w,k.r.h,hov and .95 or .55,k.c[1],k.c[2],k.c[3])
  local lw=tm():MeasureStringX(UIFont.Small,k.label)
  line(self,k.label,k.r.x+(k.r.w-math.min(lw,k.r.w-8))/2,k.r.y+(k.r.h-lh())/2,k.r.w-8,k.c)
 end
end
function Panel:onMouseDown(x,y)
 local r=A.Current();if not r then return true end
 for _,k in ipairs(self._keys or {}) do
  if inside(x,y,k.r) then PDA.Sound(k.accept and 'Key' or 'Deny');Mail.Answer(r.u,k.accept);return true end
 end
 return true
end
-- Back on screen once a PDA is carried again.
if Events and Events.EveryOneMinute then
 Events.EveryOneMinute.Add(function()
  if A.waiting and #A.queue>0 and A.panel and not (PRPGE_PDAMode and not PRPGE_PDAMode.Available(getSpecificPlayer and getSpecificPlayer(0))) then
   A.waiting=false;A.shownAt=now();A.panel:setVisible(true)
  end
 end)
end
PRPGE_ContactAlert=A
return A
