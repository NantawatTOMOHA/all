-- Survivor PDA 1.0.12 (user): the EVIL BLOOD (red), EVIL SOULS (blue) and MONEY (green) events on this machine and the
-- EVENT TICKETS. What the server sent ('Drops', module PRPGEBoost) joins the XP event and the box hunt in the HUD side
-- tags of PRPGE_XPBoostClient (B.Rows; the column grows under the card when more run than fit beside it). A ticket in
-- the inventory: right-click > Activate asks the server (module PRPGETicket); everyone online sees who used one.
-- Presentation only.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local B=require 'PRPGE_XPBoostClient'
local D={MODULE='PRPGEBoost',TMODULE='PRPGETicket',drops={},
 COL={blood={1,.32,.30},soul={.40,.62,1},marrow={1,.84,.25},bile={.50,.95,.35},money={.40,.92,.45}},ICON={blood='Item_PRPGE_EvilBlood',soul='Item_PRPGE_EvilSoul',marrow='Item_PRPGE_EvilMarrow',bile='Item_PRPGE_EvilBile',money='Coin'},
 TICKETS={['Base.PRPGE_TicketXP']='xp',['Base.PRPGE_TicketBox']='box',['Base.PRPGE_TicketBlood']='blood',['Base.PRPGE_TicketSoul']='soul',['Base.PRPGE_TicketMarrow']='marrow',['Base.PRPGE_TicketBile']='bile',['Base.PRPGE_TicketMoney']='money'}}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function ms() return getTimestampMs and getTimestampMs() or 0 end
local function T(k,fb) local ok,s=pcall(getText,'UI_PRPGE_'..k);if ok and type(s)=='string' and s~='UI_PRPGE_'..k then return s end;return fb end
D.T=T
local function player() return getSpecificPlayer and getSpecificPlayer(0) or nil end
D.ver=0
function D.Accept(a)
 D.ver=(D.ver or 0)+1
 if type(a)~='table' then return end
 local n=tonumber(a.now);if n then B.offset=n-ms() end
 local out={}
 for _,k in ipairs({'blood','soul','marrow','bile','money'}) do
  local e=type(a[k])=='table' and a[k] or nil
  if e and tonumber(e.endsAt) and n and tonumber(e.endsAt)>n then out[k]={v=tonumber(e.v) or 0,endsAt=tonumber(e.endsAt),mins=tonumber(e.mins),id=e.id} end
 end
 D.drops=out
end
function D.Left(kind) local s=D.drops[kind];if not s then return 0 end;local r=s.endsAt-(ms()+(B.offset or 0));if r<=0 then return 0 end;return math.floor(r/1000) end
function D.On(kind) return D.drops[kind]~=nil and D.Left(kind)>0 end
function D.Any() for _,k in ipairs({'blood','soul','marrow','bile','money'}) do if D.On(k) then return true end end;return false end
B.DropsActive=D.Any;B.DropLeft=D.Left;B.DropOn=D.On;B.drops=D.drops
-- the start of an event this machine shows: once per event, only when it began moments ago (like the XP event)
local function intro(kind,s)
 if not s or not s.id then return nil end
 B.seen=B.seen or {};local seen=B.seen[kind]
 if not seen or seen.id~=s.id then
  seen={id=s.id};B.seen[kind]=seen
  local started=s.endsAt-(tonumber(s.mins) or 0)*60000
  if (ms()+(B.offset or 0))-started<20000 then seen.at=ms();pcall(function() require('PRPGE_PDA').Sound('XPEvent') end) end
 end
 return seen.at
end
local LATE={1,.48,.28}
D.TAG={blood={'DropBloodTag','EVIL BLOOD'},soul={'DropSoulTag','EVIL SOULS'},marrow={'DropMarrowTag','EVIL MARROW'},bile={'DropBileTag','EVIL BILE'},money={'DropMoneyTag','MONEY'}}
-- 1.0.12: the clothing forge's materials (their start lines like the blood's)
D.START={marrow={'DropMarrowStart','EVIL MARROW EVENT!','DropMarrowStartSub','Every kill can leave Evil Marrow in the body (%s) for %s'},
 bile={'DropBileStart','EVIL BILE EVENT!','DropBileStartSub','Every kill can leave Evil Bile in the body (%s) for %s'}}
function D.Rows()
 local rows={}
 for _,k in ipairs({'blood','soul','marrow','bile','money'}) do
  if D.On(k) then
   local s=D.drops[k];local r=D.Left(k);local big=k=='money' and ('x'..B.FmtMult(s.v)) or (B.FmtMult(s.v)..'%')
   local st=D.START[k]
   local title=st and T(st[1],st[2]) or k=='blood' and T('DropBloodStart','EVIL BLOOD EVENT!') or k=='soul' and T('DropSoulStart','EVIL SOULS EVENT!') or T('DropMoneyStart','MONEY EVENT!')
   local sub=st and T(st[3],st[4]) or k=='blood' and T('DropBloodStartSub','Every kill can leave Evil Blood in the body (%s) for %s') or k=='soul' and T('DropSoulStartSub','Every kill can leave Evil Souls in the body (%s) for %s')
    or T('DropMoneyStartSub','Every body carries %s the money for %s')
   rows[#rows+1]={D.ICON[k],big,B.Clock(r),r<60 and LATE or D.COL[k],title,string.format(sub,big,B.Duration(s.mins)),intro(k,s),T(D.TAG[k][1],D.TAG[k][2])}
  end
 end
 return rows
end
-- the XP event and the box hunt first, then these
if not B._PRPGE_DROPS then
 B._PRPGE_DROPS=true
 local rows=B.Rows
 B.Rows=function() local r=rows();for _,x in ipairs(D.Rows()) do r[#r+1]=x end;return r end
 -- the rows are asked several times a frame (card, tags, A-Life tracker): built at most every 100 ms (a new state at once)
 local built=B.Rows;local cache,at=nil,-1e9
 B.Rows=function()
  local t=getTimestampMs and getTimestampMs() or 0
  if cache and t>=at and t-at<100 and cache.ver==D.ver then return cache.r end
  local r=built();cache={r=r,ver=D.ver};at=t;return r
 end
 B.RowsDirty=function() cache=nil end
 for _,n in ipairs({'Accept','AcceptHunt'}) do local f=B[n];if f then B[n]=function(...) D.ver=(D.ver or 0)+1;return f(...) end end end   -- a new XP event / hunt state
 local req=B.Request
 B.Request=function()
  req()
  if single() then local ok,E=pcall(require,'PRPGE_DropEventsServer');if ok and type(E)=='table' and E.State then D.Accept(E.State()) end end
 end
end
-- the item icons of the tags (Evil Blood, Evil Souls) are drawn in their own colours
local tex={}
function B.ItemTex(n) if tex[n]==nil then tex[n]=getTexture and (getTexture(n) or getTexture('media/textures/'..n..'.png')) or false end;return tex[n] or nil end
----------------------------------------------------------------------------
-- Tickets.
----------------------------------------------------------------------------
function D.EventName(ev)
 if ev=='xp' then return T('XPTag','XP EVENT') elseif ev=='box' then return T('HuntTag','BOX HUNT') end
 local t=D.TAG[ev];return t and T(t[1],t[2]) or tostring(ev)
end
function D.Use(it)
 local p=player();if not (p and it) then return false end
 local ok,id=pcall(function() return it:getID() end);if not ok then return false end
 if single() then return PRPGE_SP_Ticket and PRPGE_SP_Ticket(p,'Use',{id=id}) or false end
 if sendClientCommand then sendClientCommand(p,D.TMODULE,'Use',{id=id});return true end
 return false
end
local function halo(s) local p=player();if p and HaloTextHelper and HaloTextHelper.addText then pcall(HaloTextHelper.addText,p,s) end end
D.HANDLERS={
 Used=function(a)
  local s=tostring(a.n or a.u or '?')..': '..D.EventName(a.ev)..'  +'..B.Duration(a.mins)
  halo(s);D.last={text=s,at=ms(),ev=a.ev,how=a.how}
  if a.how=='more' then pcall(function() require('PRPGE_PDA').Sound('XPEvent') end) end
 end,
 Result=function(a) if not a.ok then halo(T('TicketR_'..tostring(a.code),tostring(a.code)));pcall(function() require('PRPGE_PDA').Sound('Deny') end) end end,
}
if Events and Events.OnServerCommand then
 Events.OnServerCommand.Add(function(module,command,args)
  if module==D.MODULE and command=='Drops' then D.Accept(args)
  elseif module==D.TMODULE and type(args)=='table' then local h=D.HANDLERS[command];if h then local ok,err=pcall(h,args);if not ok then print('[Survivor PDA] ticket: '..tostring(err)) end end end
 end)
end
-- right-click a ticket: Activate (one ticket of a stack)
local function ticketOf(v)
 local it=v;if type(v)=='table' and v.items then it=v.items[1] end
 if not it then return nil end
 local ok,ft=pcall(function() return it:getFullType() end)
 if ok and D.TICKETS[tostring(ft)] then return it,D.TICKETS[tostring(ft)] end
end
function D.Menu(playerNum,context,items)
 if type(items)~='table' or not context then return end
 for _,v in ipairs(items) do
  local it,ev=ticketOf(v)
  if it then
   local label=T('TicketUse','Activate')..': '..D.EventName(ev)
   local opt=context:addOption(label,it,function(item) D.Use(item) end)
   local okT,tip=pcall(function() return ISInventoryPaneContextMenu.addToolTip() end)
   if okT and tip and opt then tip.description=T('TicketUseTip','Starts this event for everyone on the server, or adds its time when it already runs.');opt.toolTip=tip end
   return
  end
 end
end
if Events and Events.OnFillInventoryObjectContextMenu then Events.OnFillInventoryObjectContextMenu.Add(D.Menu) end
----------------------------------------------------------------------------
-- 1.0.12 (user: "too much visible ... hide it or reduce it to icons ... with a click"): the event tags have four looks,
-- the PDA preference 'evtags' (Settings > PLAYER HUD > Event tags) - 1 FULL (name, value, time), 2 COMPACT (one line:
-- icon, value, time), 3 ICONS (the icon alone; the rest when the mouse is over it), 4 HIDDEN (one small chip with the
-- number of events). A click on the tags goes to the next look. The card's glow follows (full, softer, none).
----------------------------------------------------------------------------
D.LOOKS=4
local lookAt,lookV=-1e9,1
function D.Look()
 local t=ms();if t-lookAt<1000 and t>=lookAt then return lookV end
 lookAt=t;local ok,P=pcall(require,'PRPGE_PDA');local v=ok and P.Pref and tonumber(P.Pref('evtags')) or 1
 lookV=math.max(1,math.min(D.LOOKS,math.floor(v or 1)));return lookV
end
function D.SetLook(v)
 v=math.max(1,math.min(D.LOOKS,math.floor(tonumber(v) or 1)))
 local ok,P=pcall(require,'PRPGE_PDA');if ok and P.SetPref then P.SetPref('evtags',v) end
 lookV=v;lookAt=ms();return v
end
function D.NextLook() local v=D.Look()+1;if v>D.LOOKS then v=1 end;return D.SetLook(v) end
B.Glow=function() local v=D.Look();return v==1 and 1 or v==2 and .55 or 0 end
local function smallH() local tm=getTextManager and getTextManager();local ok,h=pcall(function() return tm:MeasureStringY(UIFont.Small,'A') end);return ok and tonumber(h) or 16 end
-- the height of one tag and the width of the column in a look
function D.Size(look,s,h,n)
 s=s or 1
 if look==1 then return math.max(B.MinRow(s),math.floor(((h or 0)-(n-1)*4*s)/math.max(1,n))),math.floor(132*s) end
 if look==2 then return math.max(math.floor(24*s),smallH()+10),math.floor(124*s) end
 if look==3 then return math.floor(34*s),math.floor(34*s) end
 return math.max(math.floor(22*s),smallH()+6),math.floor(44*s)
end
-- the layout of B.Layout (down beside the card, up, or in columns; never off the screen), for every look
function B.Layout(ui,h,s,n)
 s=s or 1;n=n or #B.Rows();h=h or 0;local gy=4*s;local look=D.Look()
 if look==4 then n=1 end
 local rh=D.Size(look,s,h,n)
 local sh,ay=1080,0;pcall(function() sh=getCore():getScreenHeight();ay=ui:getAbsoluteY() end)
 local down=sh-4-ay;local up=ay+h-4
 local function tall(k) return k*rh+(k-1)*gy end
 local per=math.max(1,n);local full=tall(per)
 if full>down and full>up then
  local room=math.max(down,up,h);per=math.max(1,math.floor((room+gy)/(rh+gy)));per=math.ceil(n/math.ceil(n/per));full=tall(per)
 end
 local top=0
 if full>down then if full<=up then top=h-full else top=math.max(4-ay,math.min(0,down-full)) end end
 return {rh=rh,per=per,cols=math.ceil(math.max(1,n)/per),top=top,full=full,look=look}
end
local function rounded(ui,x,y,w,h,r,fill,fa)
 local ok,Skin=pcall(require,'PRPGE_Skin')
 if ok and Skin.Rounded then Skin.Rounded(ui,x,y,w,h,r,fill,fa) else ui:drawRect(x,y,w,h,fa,fill[1],fill[2],fill[3]) end
end
local itex={}
local function icon(n)
 if tostring(n):sub(1,5)=='Item_' then return B.ItemTex(n),true end
 if itex[n]==nil then itex[n]=getTexture and getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..n..'.png') or false end
 return itex[n] or nil,false
end
local function text(ui,s,x,y,maxW,c,font,a)
 local tm=getTextManager();local w=tm:MeasureStringX(font or UIFont.Small,s);local k=math.min(1,maxW/math.max(1,w))
 ui:drawTextZoomed(s,x,y,k,c[1],c[2],c[3],a or 1,font or UIFont.Small);return w*k
end
local function drawIcon(ui,r,x,y,sz)
 local ic,item=icon(r[1]);if not ic then return end
 local c=r[4];if item then ui:drawTextureScaled(ic,x,y,sz,sz,1,1,1,1) else ui:drawTextureScaled(ic,x,y,sz,sz,1,c[1],c[2],c[3]) end
end
-- COMPACT, ICONS and HIDDEN (FULL is the XP event module's own drawing)
function D.DrawSmall(ui,animated,ox,oy,h,s,rows,look)
 local core=getCore();local gap=math.floor(7*s);local n=#rows;local L=B.Layout(ui,h,s,n);local rh=L.rh
 local _,tw=D.Size(look,s,h,n)
 local right=ui:getAbsoluteX()+ui.width+gap+L.cols*(tw+gap)-gap<=core:getScreenWidth()-4
 local x0=right and ui.width+gap+ox or -gap-tw+ox
 local t=ms()/1000;local mx,my=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
 local list=look==4 and {rows[1]} or rows
 local tip=nil
 for i,r in ipairs(list) do
  local col=math.floor((i-1)/L.per);local row=(i-1)-col*L.per
  local x=right and x0+col*(tw+gap) or x0-col*(tw+gap);local y=oy+L.top+row*(rh+4*s);local c=r[4]
  local pulse=animated and .7+.3*math.sin(t*2.2+i) or .85
  if col==0 then local cx=right and ui.width+ox or x+tw;ui:drawRect(cx,y+rh/2-1*s,gap,2*s,.55,c[1],c[2],c[3]) end
  rounded(ui,x,y,tw,rh,math.floor(6*s),{c[1]*.10,c[2]*.10,c[3]*.10},look==2 and .88 or .80)
  ui:drawRectBorder(x,y,tw,rh,(look==2 and .45 or .35)+.35*pulse,c[1],c[2],c[3])
  if look==2 then
   local is=rh-8;drawIcon(ui,r,x+4,y+4,is)
   local tx=x+is+10;local w1=text(ui,r[2],tx,y+(rh-smallH())/2,tw*.40,c)
   text(ui,r[3],tx+w1+6,y+(rh-smallH())/2,x+tw-tx-w1-10,{1,.95,.85})
  elseif look==3 then
   local is=rh-8;drawIcon(ui,r,x+4,y+4,is)
   if mx>=x and my>=y and mx<x+tw and my<y+rh then tip={r=r,x=x,y=y} end
  else
   drawIcon(ui,r,x+4,y+3,rh-6)
   text(ui,tostring(n),x+rh,y+(rh-smallH())/2,tw-rh-4,c)
  end
 end
 -- ICONS: the whole tag beside the one under the mouse
 if tip then
  local r=tip.r;local s2=r[8]..'  '..r[2]..'  '..r[3];local tm=getTextManager();local w=tm:MeasureStringX(UIFont.Small,s2)+16
  local x=right and tip.x+tw+6 or tip.x-w-6
  rounded(ui,x,tip.y+4,w,rh-8,4,{.02,.03,.03},.92);ui:drawRectBorder(x,tip.y+4,w,rh-8,.8,r[4][1],r[4][2],r[4][3])
  text(ui,s2,x+8,tip.y+4+(rh-8-smallH())/2,w-12,r[4])
 end
 D.area={x=right and x0 or x0-(L.cols-1)*(tw+gap),y=oy+L.top,w=L.cols*(tw+gap),h=L.full,right=right}
end
-- a click on the tags (any look): the next look. Polled like the HUD card (another element may take the press).
function D.Poll(ui)
 local a=D.area;if not a then return end
 local okD,down=pcall(function() return isMouseButtonDown(0) end);down=okD and down==true
 local mx,my=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
 local over=mx>=a.x and my>=a.y and mx<a.x+a.w and my<a.y+a.h
 if down and not D._down then D._down=true;D._pressIn=over
 elseif not down and D._down then
  D._down=false
  if D._pressIn and over then D.NextLook();pcall(function() require('PRPGE_PDA').Sound('Key') end) end
 end
end
if not B._PRPGE_LOOKS then
 B._PRPGE_LOOKS=true
 local draw=B.Draw
 B.Draw=function(ui,animated,ox,oy,h,s)
  local rows=B.Rows();if #rows==0 then D.area=nil;return end
  ox,oy,s=ox or 0,oy or 0,s or 1;h=h or ui.height
  local look=D.Look()
  if look==1 then
   draw(ui,animated,ox,oy,h,s)
   local core=getCore();local gap=math.floor(7*s);local L=B.Layout(ui,h,s,#rows);local tw=math.floor(132*s)
   local right=ui:getAbsoluteX()+ui.width+gap+L.cols*(tw+gap)-gap<=core:getScreenWidth()-4
   local x0=right and ui.width+gap+ox or -gap-tw+ox
   D.area={x=right and x0 or x0-(L.cols-1)*(tw+gap),y=oy+L.top,w=L.cols*(tw+gap),h=L.full,right=right}
  else D.DrawSmall(ui,animated,ox,oy,h,s,rows,look) end
  D.Poll(ui)
 end
end
PRPGE_DropEventsClient=D
return D
