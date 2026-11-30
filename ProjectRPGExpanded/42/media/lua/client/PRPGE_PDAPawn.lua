-- Survivor PDA 1.0.12 (player requests, user): Bank > PAWN. Ambrose Whitlock's pawn shop, open on the weekend only. The
-- counter (right) says whether he is open (and until when) and the 5 kinds he wants this weekend with their prices; the
-- valuables the survivor carries (left) come first when wanted, with their price this weekend - a click on a row picks
-- all of that item, - / + change the count; the others are greyed ('not wanted this weekend', worn, favourite). SELL asks
-- the server (server/PRPGE_BankPawn.lua), which finds the items again, takes them and pays the account. His mails
-- (sys 'Pawn': open with the offer / closed) are written here too.
if isServer and isServer() and not (isClient and isClient()) then return {} end
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local TC=require 'PRPGE_TradersClient'
local B=require 'PRPGE_PDABank'
local PD=require 'PRPGE_PawnData'
local U=B.U;local P=PDA.P
local gold,red,green,amber=U.gold,U.red,U.green,U.amber
local line,right,centre,glyph,hit,inside,width,lh,money,clamp,now,sound=U.line,U.right,U.centre,U.glyph,U.hit,U.inside,U.width,U.lh,U.money,U.clamp,U.now,U.sound
local function T(k,fb) return TC.T and TC.T(k,fb) or fb end
local function sub(s,k,v) local i,j=string.find(s,'['..k..']',1,true);if i then return s:sub(1,i-1)..tostring(v)..s:sub(j+1) end;return s end
local W={sel={},page=1,list=nil,listAt=-10,anim=nil,result=nil}
local function cfg() return B.state and type(B.state.pawn)=='table' and B.state.pawn or {} end
local function offer() local c=cfg();if c.open and type(c.cats)=='table' then return {cats=c.cats} end;return nil end
local function player() return getSpecificPlayer and getSpecificPlayer(0) or nil end
local function pct() return tonumber(cfg().pct) or 100 end
function W.CatName(c) return T('PW_cat_'..tostring(c),tostring(c)) end
-- hours as "1 d 5 h" / "7 h"
function W.Hours(h)
 h=math.max(0,math.floor(tonumber(h) or 0));local d=math.floor(h/24);h=h-d*24
 if d>0 then return sub(sub(T('PW_dh','[D] d [H] h'),'D',d),'H',h) end
 return sub(T('PW_h','[H] h'),'H',h)
end
-- what is carried, read once a second (and again after a sale)
local function carried()
 local t=now();if W.list and t-W.listAt<1 then return W.list end
 local p=player();W.list=p and PD.Carried(p,offer()) or {};W.listAt=t
 local by={};for _,e in ipairs(W.list) do by[e.t]=e end
 for k,n in pairs(W.sel) do local e=by[k];if not e or e.n<=0 or not e.want then W.sel[k]=nil elseif n>e.n then W.sel[k]=e.n end end
 return W.list
end
W.Carried=carried
-- the pick: total, items, and what the weekend's limit lets through (dearest first, like the server)
local function plan()
 local list=carried();local total,n,lines=0,0,{};local of=offer()
 for _,e in ipairs(list) do local k=W.sel[e.t];if k and k>0 then local pr=PD.Price(e.t,of,pct());if pr>0 then lines[#lines+1]={t=e.t,n=k,p=pr};total=total+pr*k;n=n+k end end end
 table.sort(lines,function(a,b) if a.p~=b.p then return a.p>b.p end;return a.t<b.t end)
 local c=cfg();local cap=tonumber(c.cap) or 0;local left=nil
 if cap>0 then left=math.max(0,cap-(tonumber(c.sold) or 0)) end
 -- the survivor's own limit a weekend (2026-11-05): the smaller of the two decides
 local me=tonumber(c.me) or 0;local mineLeft=nil;local byMe=false
 if me>0 then mineLeft=math.max(0,me-(tonumber(c.mine) or 0));if left==nil or mineLeft<left then left=mineLeft;byMe=true end end
 local fit=total
 if left then fit=0;for _,l in ipairs(lines) do for _=1,l.n do if fit+l.p<=left then fit=fit+l.p end end end end
 return {total=total,n=n,lines=lines,left=left,cap=cap,fit=fit,me=me,mineLeft=mineLeft,byMe=byMe}
end
W.Plan=plan
function W.Busy() return W.anim~=nil end
local function sell()
 if W.anim then return end
 if not cfg().open then B.Status(T('BankPawnClosed','The pawn shop is closed: it opens on the weekend'),false);sound('Deny');return end
 local q=plan()
 if q.n==0 then B.Status(T('BankPawnNothing','Pick something he wants'),false);sound('Deny');return end
 if q.left and q.left<=0 then
  if q.byMe then B.Status(T('BankPawnLimitMine','You have sold him all you can this weekend'),false) else B.Status(T('BankPawnLimit','The pawn has paid its limit for this weekend'),false) end
  sound('Deny');return end
 local sel={};for _,l in ipairs(q.lines) do sel[#sel+1]={t=l.t,n=l.n} end
 W.result=nil;W.anim={t0=now(),total=q.fit}
 sound('Key');B.Ask('Pawn',{sel=sel})
end
W.Sell=sell   -- (tests)
local function update()
 local a=W.anim;if not a then return end
 local t=now()
 if a.fail then W.anim=nil;B.Status(T(tostring(a.fail),tostring(a.fail)),false);sound('Deny');return end
 if not a.r then if t-a.t0>8 then W.anim=nil;B.Status(T('BankFailed','The bank could not do that'),false) end;return end
 if t-a.t0<.6 then return end   -- the stamp falls first
 local r=a.r;W.anim=nil;W.result={r=r,at=t};W.sel={};W.list=nil
 sound('TradeSell');sound('BankCoin');B.burst(nil,nil,math.min(30,6+math.floor((r.total or 0)/150)),'Coin')
end
----------------------------------------------------------------------------
-- the page
----------------------------------------------------------------------------
local WHY={worn='PW_why_worn',hands='PW_why_hands',attached='PW_why_attached',fav='PW_why_fav',full='PW_why_worn'}
local WHYFB={worn='worn: take it off first',hands='in your hands',attached='attached: take it off first',fav='favourite: unmark it first',full='worn: take it off first'}
local function nameOf(t) return TC.ItemName and TC.ItemName(t) or tostring(t) end
local function rowsArea(ui,L,list,mx,my,t,busy,open)
 local y=L.y+lh(UIFont.Medium)+18;local rh=lh()*2+14;local bottom=L.y+L.h-8
 local pages=1;local per=math.max(1,math.floor((bottom-y-(lh()+16))/(rh+6)))
 if #list>per then pages=math.ceil(#list/per) else per=#list end
 W.page=clamp(W.page,1,math.max(1,pages))
 local first=(W.page-1)*per+1;local of=offer()
 for i=first,math.min(#list,first+per-1) do
  local e=list[i];local rr={x=L.x+8,y=y,w=L.w-16,h=rh}
  local k=W.sel[e.t] or 0;local col=PD.CATCOL[e.cat] or gold;local can=open and e.want and e.n>0
  Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,8,k>0 and P.buttonHover or (can and inside(mx,my,rr)) and P.button or P.screen,1)
  ui:drawRectBorder(rr.x,rr.y,rr.w,rr.h,k>0 and .95 or can and .45 or .18,col[1],col[2],col[3])
  ui:drawRect(rr.x+1,rr.y+4,3,rr.h-8,can and .9 or .25,col[1],col[2],col[3])
  local is=rh-10;if not U.item(ui,e.t,rr.x+8,rr.y+5,is,can and 1 or .4) then glyph(ui,'Coin',rr.x+8,rr.y+5,is,col,can and 1 or .4) end
  local x1=rr.x+is+16;local kw=math.floor(lh()*1.6);local keysW=can and (kw*3+20) or 0
  local tw=rr.w-is-24-keysW
  line(ui,nameOf(e.t),x1,rr.y+6,tw,can and P.text or P.muted)
  local s2
  if open and e.want then
   s2=money(PD.Price(e.t,of,pct()))..'  '..T('PW_each','each')..'   x'..e.n..'   '..W.CatName(e.via or e.cat)   -- the kind it sells as (a gold ring: Gold)
   if e.blocked>0 then s2=s2..'   ('..e.blocked..' '..T(WHY[e.why] or 'PW_why_worn',WHYFB[e.why] or 'worn')..')' end
  else s2=W.CatName(e.cat)..'   x'..(e.n+e.blocked)..'   '..(open and T('PW_not_wanted','not wanted this weekend') or '') end
  line(ui,s2,x1,rr.y+8+lh(),tw,can and col or P.muted)
  if can and not busy then
   local kx=rr.x+rr.w-keysW;local ky=rr.y+(rr.h-kw)/2
   local rm={x=kx,y=ky,w=kw,h=kw};local cnt={x=kx+kw+6,y=ky,w=kw,h=kw};local ad={x=kx+kw*2+12,y=ky,w=kw,h=kw}
   U.button(ui,rm,'-',function() W.sel[e.t]=math.max(0,(W.sel[e.t] or 0)-1);if W.sel[e.t]==0 then W.sel[e.t]=nil end;W.result=nil;sound('Tap') end,col,k<=0,false,mx,my)
   Skin.Rounded(ui,cnt.x,cnt.y,cnt.w,cnt.h,6,{.02,.03,.05},1);centre(ui,tostring(k),cnt.x+cnt.w/2,cnt.y+(cnt.h-lh())/2,cnt.w,k>0 and gold or P.muted)
   U.button(ui,ad,'+',function() W.sel[e.t]=math.min(e.n,(W.sel[e.t] or 0)+1);W.result=nil;sound('Tap') end,col,k>=e.n,false,mx,my)
   hit(ui,{x=rr.x,y=rr.y,w=rr.w-keysW-4,h=rr.h},function() if (W.sel[e.t] or 0)>=e.n then W.sel[e.t]=nil else W.sel[e.t]=e.n end;W.result=nil;sound('Tap') end)
  end
  y=y+rh+6
 end
 if pages>1 then
  local kh=lh()+10;local kw=kh*2;local by=L.y+L.h-kh-8
  U.button(ui,{x=L.x+12,y=by,w=kw,h=kh},'<',function() W.page=W.page-1;sound('Tap') end,gold,W.page<=1,false,mx,my)
  U.button(ui,{x=L.x+L.w-12-kw,y=by,w=kw,h=kh},'>',function() W.page=W.page+1;sound('Tap') end,gold,W.page>=pages,false,mx,my)
  centre(ui,sub(sub(T('PW_page','Page [P] / [N]'),'P',W.page),'N',pages),L.x+L.w/2,by+5,L.w-kw*2-40,P.muted)
 end
end
-- the pawnbroker's sign: three gold balls on a bar (lit while he is open), the stamp of a sale
local function sign(ui,cx,top,s,t,open)
 local anim=PDA.Animated();local sway=(anim and open) and math.sin(t*1.3)*s*.03 or 0
 local a=open and 1 or .35
 ui:drawRect(cx-s*.42,top,s*.84,s*.07,a,.55,.42,.20)
 for i,dx in ipairs({-.28,0,.28}) do
  local bx=cx+dx*s+sway;local by=top+s*.07+(i==2 and s*.46 or s*.26)
  ui:drawRect(bx-1,top+s*.07,2,by-(top+s*.07),a,.55,.42,.20)
  local br=s*.15;Skin.Rounded(ui,bx-br,by-br*.2,br*2,br*2,br,open and {.95,.74,.22} or {.35,.30,.20},1)
  if open then Skin.Rounded(ui,bx-br*.55,by+br*.05,br*.6,br*.5,br*.3,{1,.95,.70},.7) end
 end
end
local function stamp(ui,cx,cy,w0,word,c,k)
 local bw=math.min(w0,width(word,UIFont.Large)+50);local bh=lh(UIFont.Large)+14;local sc=1+(1-k)*.6
 local w2,h2=bw*sc,bh*sc;local x2,y2=cx-w2/2,cy-h2/2
 Skin.Rounded(ui,x2,y2,w2,h2,8,{c[1]*.2,c[2]*.2,c[3]*.2},.92*k+.08);ui:drawRectBorder(x2,y2,w2,h2,k,c[1],c[2],c[3]);ui:drawRectBorder(x2+3,y2+3,w2-6,h2-6,k*.7,c[1],c[2],c[3])
 centre(ui,word,cx,y2+(h2-lh(UIFont.Large))/2,w2-10,c,UIFont.Large,k)
end
-- Ambrose's live 3D portrait (the traders' camera framing, PRPGE_ContactPortrait's shared model pool); closed: the camera
-- feed is off (the 'offline' interference with CLOSED). false = no 3D model here (the page draws his sign instead)
W.FRAME={zoom=12,yOffset=-.76,ext=true}
function W.Face(ui,pr,open)
 local okF,Faces=pcall(require,'PRPGE_ContactPortrait');if not okF or type(Faces)~='table' or not Faces.Place then return false end
 local ok,shown=pcall(Faces.Place,'pawn:lou',ui,pr.x,pr.y,pr.w,pr.h,{u=nil,look=PD.LOOK,on=open==true},T('PW_closed','CLOSED'),W.FRAME)
 return ok and shown==true
end
function W.Render(ui,area,mx,my,t)
 update()
 local c=cfg()
 if c.on==false or (B.Part and not B.Part('pawn')) then centre(ui,T('BankPawnOff','The pawn is closed on this server'),area.x+area.w/2,area.y+area.h/2,area.w-40,P.muted,UIFont.Medium);return end
 local open=c.open==true
 -- (user) two tabs: Ambrose's shop and the MARKETPLACE where survivors sell to each other (open with him)
 do
  local th=lh(UIFont.Medium)+14;local x=area.x
  for _,tb in ipairs({{'shop',T('MK_tab_shop',"AMBROSE'S SHOP"),'Pawn'},{'market',T('MK_tab_market','MARKETPLACE'),'Transfer'}}) do
   local w=math.floor(width(tb[2],UIFont.Medium)+lh()+44);local on=(W.tab or 'shop')==tb[1];local r={x=x,y=area.y,w=w,h=th}
   Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,on and P.buttonHover or inside(mx,my,r) and P.button or P.screen,1)
   ui:drawRectBorder(r.x,r.y,r.w,r.h,on and .95 or .35,gold[1],gold[2],gold[3]);if on then ui:drawRect(r.x+8,r.y+r.h-3,r.w-16,2,1,gold[1],gold[2],gold[3]) end
   glyph(ui,tb[3],r.x+12,r.y+(th-lh())/2,lh(),on and gold or P.muted)
   line(ui,tb[2],r.x+lh()+20,r.y+(th-lh(UIFont.Medium))/2,w-lh()-28,on and gold or P.accent,UIFont.Medium)
   if not on and not W.anim then local id=tb[1];hit(ui,r,function() W.tab=id;sound('Tap') end) end
   x=x+w+8
  end
  area={x=area.x,y=area.y+th+10,w=area.w,h=area.h-th-10}
 end
 if W.tab=='market' then
  local okK,MK=pcall(require,'PRPGE_PDAMarket')
  if okK and type(MK)=='table' and MK.Render then return MK.Render(ui,area,mx,my,t,open) end
 end
 local list=carried();local busy=W.anim~=nil
 local lw=math.floor(area.w*.58);local rw=area.w-lw-12
 local L={x=area.x,y=area.y,w=lw,h=area.h};local R={x=L.x+lw+12,y=area.y,w=rw,h=area.h}
 -- the valuables
 PDA.Panel(ui,L.x,L.y,L.w,L.h,gold)
 line(ui,T('PW_yours','YOUR VALUABLES'),L.x+12,L.y+10,L.w*.5,gold,UIFont.Medium)
 local any=false;for _,e in ipairs(list) do if e.n>0 and e.want and open then any=true end end
 if any and not busy then
  local kh=lh(UIFont.Medium);local k1w=width(T('PW_all','ALL'))+24;local k2w=width(T('PW_none','NONE'))+24
  local picked=false;for _ in pairs(W.sel) do picked=true;break end   -- (never next(): Kahlua's can fail)
  U.button(ui,{x=L.x+L.w-12-k2w,y=L.y+8,w=k2w,h=kh+4},T('PW_none','NONE'),function() W.sel={};W.result=nil;sound('Tap') end,gold,not picked,false,mx,my)
  U.button(ui,{x=L.x+L.w-18-k2w-k1w,y=L.y+8,w=k1w,h=kh+4},T('PW_all','ALL'),function() for _,e in ipairs(list) do if e.n>0 and e.want then W.sel[e.t]=e.n end end;W.result=nil;sound('Tap') end,gold,false,false,mx,my)
 end
 if #list==0 then
  U.para(ui,T('PW_empty','You carry nothing the pawn buys.'),L.x+14,L.y+lh(UIFont.Medium)+22,L.w-28,P.text)
  U.para(ui,T('PW_buys','He buys gold and silver, coins, gems, jewelry (rings, necklaces, earrings, piercings, bracelets), gold watches, cups and trophies, medals and fine cutlery - each weekend 5 of these kinds. Items in your bags count; worn and favourite ones do not.'),L.x+14,L.y+lh(UIFont.Medium)*2+30,L.w-28,P.muted)
 else rowsArea(ui,L,list,mx,my,t,busy,open) end
 -- the counter
 PDA.Panel(ui,R.x,R.y,R.w,R.h,gold)
 local x0,w0=R.x+14,R.w-28
 -- Ambrose himself (his 3D look, framed like the traders' camera); closed: the feed is off; no 3D model: his sign
 local pw=math.floor(math.min(R.w*.36,170));local ph=math.floor(pw*1.12)
 local pr={x=R.x+R.w-pw-12,y=R.y+12,w=pw,h=ph}
 Skin.Rounded(ui,pr.x,pr.y,pr.w,pr.h,8,{.03,.025,.015},1);ui:drawRectBorder(pr.x,pr.y,pr.w,pr.h,open and .8 or .3,gold[1],gold[2],gold[3])
 local face=W.Face(ui,pr,open)
 if not face then sign(ui,pr.x+pr.w/2,pr.y+pr.h*.18,pr.w*.7,t,open) end
 local tw=w0-pw-14
 line(ui,T('PW_title','PAWN SHOP'),x0,R.y+10,tw,gold,UIFont.Large)
 line(ui,PD.NAME,x0,R.y+lh(UIFont.Large)+14,tw,P.text)
 line(ui,T('PW_broker','pawnbroker'),x0,R.y+lh(UIFont.Large)+lh()+16,tw,P.muted)
 local y=R.y+lh(UIFont.Large)+lh()*2+28
 local hrs=W.Hours(c.hrs)
 if open then
  glyph(ui,'Coin',x0,y,lh(),green);line(ui,T('PW_open','OPEN'),x0+lh()+8,y,tw-lh()-8,green);y=y+lh()+2
  line(ui,sub(T('PW_closes_in','closes in [T]'),'T',hrs),x0+lh()+8,y,tw-lh()-8,green);y=y+lh()+10
 else
  line(ui,T('PW_closed','CLOSED'),x0,y,tw,red);y=y+lh()+2
  line(ui,sub(T('PW_opens_in','opens in [T]'),'T',hrs),x0,y,tw,red);y=y+lh()+10
 end
 if y<pr.y+pr.h+10 then y=pr.y+pr.h+10 end
 if open then
  -- this weekend he wants: 5 kinds and their prices
  line(ui,T('PW_wanted','WANTED THIS WEEKEND'),x0,y,w0,gold);y=y+lh()+6
  for _,e in ipairs(c.cats or {}) do
   local cc=PD.CATCOL[e.c] or gold;local lo,hi=PD.Range(e.c,{cats=c.cats},pct())
   local rr={x=x0,y=y,w=w0,h=lh()+6};Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,6,{.03,.035,.05},1);ui:drawRect(rr.x,rr.y+3,3,rr.h-6,1,cc[1],cc[2],cc[3])
   line(ui,W.CatName(e.c),rr.x+10,rr.y+3,rr.w*.5,P.text)
   local ps=lo==hi and money(hi) or (money(lo)..' - '..money(hi));right(ui,ps,rr.x+rr.w-8,rr.y+3,rr.w*.5,cc)
   y=y+rr.h+3
  end
  y=y+6
 else
  U.para(ui,T('PW_closed_note','Ambrose opens his shop on the weekend only (Saturday and Sunday). Each weekend he wants 5 other kinds of valuables, at prices of that weekend: his mail tells you when he opens.'),x0,y,w0,P.muted,nil,5);y=y+lh()*5+12
 end
 local q=plan()
 local kh=math.max(64,math.floor(R.h*.12));local kr={x=x0,y=R.y+R.h-kh-12,w=w0,h=kh}
 if W.result then
  local r=W.result.r;local k=clamp((t-W.result.at)/.35,0,1)
  stamp(ui,R.x+R.w/2,y+lh(UIFont.Large)/2+8,w0,T('PW_sold','SOLD!'),red,k);y=y+lh(UIFont.Large)+24
  centre(ui,'+'..money(r.total or 0)..'   '..sub(T('PW_sold_n','[N] items paid into your account'),'N',r.n or 0),R.x+R.w/2,y,w0,green);y=y+lh()+6
  if r.stopped then centre(ui,r.byMe and T('PW_stoppedMine','The rest stays with you: you reached your limit for this weekend') or T('PW_stopped','The rest stays with you: his money for this weekend ran out'),R.x+R.w/2,y,w0,amber);y=y+lh()+6 end
 elseif open then
  if not (q.cap>0 or (q.me or 0)>0) or y+lh(UIFont.Medium)<=kr.y-lh()-28 then
   line(ui,sub(T('PW_picked','Picked: [N] items'),'N',q.n),x0,y,w0*.5,P.text)
   right(ui,money(q.total),x0+w0,y-2,w0*.5,q.n>0 and gold or P.muted,UIFont.Medium);y=y+lh(UIFont.Medium)+6
  end
 elseif W.anim==nil then stamp(ui,R.x+R.w/2,y+lh(UIFont.Large)/2,w0,T('PW_closed','CLOSED'),red,1);y=y+lh(UIFont.Large)+20 end
 -- the weekend's limit: always just above SELL (what does not fit, above it when there is room)
 local ly=kr.y-lh()-24
 local function bar(yy,f) local br={x=x0,y=yy,w=w0,h=8};Skin.Rounded(ui,br.x,br.y,br.w,br.h,4,{.06,.06,.08},1)
  if f>0 then Skin.Rounded(ui,br.x,br.y,math.max(8,br.w*f),br.h,4,f>=1 and red or f>.8 and amber or green,1) end end
 -- the shared purse and (2026-11-05) the survivor's own limit: one row, side by side when both are set
 local sold=tonumber(c.sold) or 0;local mine=tonumber(c.mine) or 0;local me=q.me or 0
 if q.cap>0 and me>0 then
  local hw=math.floor((w0-16)/2)
  local function half(xx,txt,f) line(ui,txt,xx,ly,hw,P.muted);local br={x=xx,y=ly+lh()+4,w=hw,h=8};Skin.Rounded(ui,br.x,br.y,br.w,br.h,4,{.06,.06,.08},1)
   if f>0 then Skin.Rounded(ui,br.x,br.y,math.max(8,br.w*f),br.h,4,f>=1 and red or f>.8 and amber or green,1) end end
  half(x0,sub(sub(T('PW_meShort','You: [S] / [C]'),'S',money(mine)),'C',money(me)),clamp(mine/me,0,1))
  half(x0+hw+16,sub(sub(T('PW_allShort','All survivors: [S] / [C]'),'S',money(sold)),'C',money(q.cap)),clamp(sold/q.cap,0,1))
 elseif q.cap>0 then
  line(ui,sub(sub(T('PW_week','His money this weekend: [S] paid of [C] (all survivors)'),'S',money(sold)),'C',money(q.cap)),x0,ly,w0,P.muted)
  bar(ly+lh()+4,clamp(sold/q.cap,0,1))
 elseif me>0 then
  line(ui,sub(sub(T('PW_mine','Your sales this weekend: [S] of your [C] limit'),'S',money(mine)),'C',money(me)),x0,ly,w0,P.muted)
  bar(ly+lh()+4,clamp(mine/me,0,1))
 end
 if q.cap>0 or me>0 then ly=ly-lh()-18 end
 if open and not W.result and q.n>0 and q.fit<q.total and y<=ly+14 then
  local fitT=q.byMe and T('PW_fitMine','You can sell only [M] more this weekend: the dearest items go first') or T('PW_fit','He has only [M] left this weekend: the dearest items go first')
  line(ui,sub(fitT,"M",money(q.fit)),x0,ly+14,w0,amber)
 end
 local can=open and not busy and q.n>0 and not (q.left and q.left<=0) and q.fit>0
 local label=busy and T('PW_weigh','Weighing...') or (open and T('PW_sell','SELL') or T('PW_closed','CLOSED'))
 local subl=not open and sub(T('PW_opens_in','opens in [T]'),'T',hrs) or (q.n>0 and money(q.fit)) or T('PW_pick','Pick what to sell')
 local okC,CZ=pcall(require,'PRPGE_PDACasino');if not okC then CZ=nil end
 if CZ and CZ.BigKey then CZ.BigKey(ui,kr,label,subl,can,busy,sell,mx,my,t)
 else U.button(ui,kr,label..'  '..subl,sell,gold,not can,false,mx,my) end
end
-- the server's answer (kept until the stamp has fallen)
local result=B.HANDLERS.Result
B.HANDLERS.Result=function(a)
 if type(a)=='table' and a.op=='Pawn' then
  local g=W.anim
  if g then if a.ok then g.r=type(a.info)=='table' and a.info or {} else g.fail=tostring(a.code) end
  elseif not a.ok then B.Status(T(tostring(a.code),tostring(a.code)),false) end
  return
 end
 return result(a)
end
----------------------------------------------------------------------------
-- his mails (sys 'Pawn'): open with the wanted kinds and their prices, closed
----------------------------------------------------------------------------
function W.MailText(m,part)
 local k=m.k=='close' and 'close' or 'open'
 if part=='S' then return T('PW_mail_'..k..'_S',k=='open' and 'The pawn shop is open' or 'The pawn shop is closed') end
 if k=='close' then return T('PW_mail_close_B','Ambrose here. I have closed the shop for this weekend. Next weekend I will want other things: keep your valuables safe until then.') end
 local s=T('PW_mail_open_B','Ambrose here. My shop is open this weekend, until Sunday night. This time I buy:')
 local of={cats=type(m.cats)=='table' and m.cats or {}}
 for _,e in ipairs(of.cats) do
  local lo,hi=PD.Range(e.c,of,tonumber(m.pct) or 100)
  s=s..'\n  - '..W.CatName(e.c)..':  '..(lo==hi and money(hi) or (money(lo)..' - '..money(hi)))
 end
 if (tonumber(m.me) or 0)>0 then s=s..'\n\n'..sub(T('PW_mail_me','Each survivor can sell me up to [M] a weekend.'),'M',money(m.me)) end
 if (tonumber(m.cap) or 0)>0 then s=s..'\n\n'..sub(T('PW_mail_cap','I have [M] for the whole weekend, for everyone: first come, first served.'),'M',money(m.cap)) end
 return s..'\n\n'..T('PW_mail_open_end','Every item of these kinds counts. Sell them at the PAWN tab of your bank; worn things stay on you, take them off first.')
end
do
 local okM,Mail=pcall(require,'PRPGE_MailClient')
 if okM and type(Mail)=='table' and not Mail._prpgePawn then
  Mail._prpgePawn=true
  local s0,b0,f0,g0=Mail.Subject,Mail.Body,Mail.From,Mail.Glyph
  Mail.Subject=function(m) if type(m)=='table' and m.sys=='Pawn' then return W.MailText(m,'S') end;return s0(m) end
  Mail.Body=function(m) if type(m)=='table' and m.sys=='Pawn' then return W.MailText(m,'B') end;return b0(m) end
  Mail.From=function(m) if type(m)=='table' and m.sys=='Pawn' then return PD.NAME end;return f0(m) end
  if g0 then Mail.Glyph=function(m) if type(m)=='table' and m.sys=='Pawn' then return 'Pawn' end;return g0(m) end end
 end
end
PRPGE_PDAPawn=W
return W
