-- Survivor PDA 1.0.10: the SURVIVOR.NET BANK page reworked (user: better looks, a stock market that feels like a real
-- one, live). The header and tab bar, the account opening screen, the ACCOUNT page and the MARKET page. The slot
-- machine (CASINO) and the Mystery Box shop stay as they were in client/PRPGE_PDABank.lua.
-- Every view here is called through PRPGE_PDABank's B.View: if one fails, the 1.0.9 view draws instead.
-- The market follows the usual trading screen: a watchlist that drives everything, a live index and ticker tape, the
-- chart in the middle (candles or line, moving averages, volume, crosshair, your price and order lines), an order
-- ticket that is simple by default with a confirm step, the quote's key statistics and the order book, and the
-- positions / orders / trades / news below. Nothing is decided here: every action is a request to the server.
-- never % in this file (the game's Lua gets it wrong on big numbers and keeps the sign of a negative number)
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local BD=require 'PRPGE_BankData'
local TC=require 'PRPGE_TradersClient'
local M={}
local P=PDA.P
local blue={.42,.72,1};local violet={.78,.56,1}
local U,line,right,centre,wrap,para,glyph,key,button,hit,inside,width,lh,money,price,pctText,commas,clamp,mod,sound
local gold,red,green,amber
local function bind(B)
 if U==B.U then return end
 U=B.U;line,right,centre,wrap,para,glyph=U.line,U.right,U.centre,U.wrap,U.para,U.glyph
 key,button,hit,inside,width,lh=U.key,U.button,U.hit,U.inside,U.width,U.lh
 money,price,pctText,commas,clamp,mod,sound=U.money,U.price,U.pctText,U.commas,U.clamp,U.mod,U.sound
 gold,red,green,amber=U.gold,U.red,U.green,U.amber
end
local function T(B,k,fb) return B.T(k,fb) end
local function F(B,k,fb,...) local ok,s=pcall(string.format,B.T(k,fb),...);return ok and s or B.T(k,fb) end
-- the change shown everywhere (watchlist, tape, index): today's, against the previous close, like a real quote
local function chg(c) local pc=tonumber(c.pc);if pc and pc>0 then return (c.p-pc)/pc end;return tonumber(c.ch24) or 0 end
local function dim(c,k) return {c[1]*k,c[2]*k,c[3]*k} end
local function panel(ui,r,c,a) Skin.Rounded(ui,r.x,r.y,r.w,r.h,10,{.012,.026,.020},a or .96);ui:drawRectBorder(r.x,r.y,r.w,r.h,.45,(c or P.edge)[1],(c or P.edge)[2],(c or P.edge)[3]) end
-- a small rounded chip (label, colour); returns its width
local function chip(ui,x,y,s,c,h,fill)
 h=h or lh()+6;local w=width(s)+16
 Skin.Rounded(ui,x,y,w,h,h/2,fill or dim(c,.18),1);ui:drawRectBorder(x,y,w,h,.75,c[1],c[2],c[3])
 line(ui,s,x+8,y+(h-lh())/2,w-12,c);return w
end
-- a key in a row of keys (a segmented control): on = chosen
local function seg(B,ui,r,label,on,fn,c,mx,my,disabled)
 c=c or gold;local hov=not disabled and inside(mx,my,r)
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,6,on and dim(c,.30) or hov and P.button or {.02,.045,.035},1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,disabled and .15 or on and .95 or hov and .6 or .3,c[1],c[2],c[3])
 centre(ui,label,r.x+r.w/2,r.y+(r.h-lh())/2,r.w-8,disabled and P.muted or on and P.text or c,nil,disabled and .5 or 1)
 if not disabled then hit(ui,r,fn) end
end
local function short(n)
 n=tonumber(n) or 0;local a=math.abs(n)
 if a>=1e9 then return string.format('%.2fB',n/1e9) elseif a>=1e6 then return string.format('%.2fM',n/1e6) elseif a>=1e4 then return string.format('%.1fK',n/1e3) end
 return commas(n)
end
local function gameMinute() local ok,m=pcall(function() return getGameTime():getMinutes() end);return ok and tonumber(m) or nil end
local function ticker(id) local i=BD.CO_INFO and BD.CO_INFO[id];return i and i.tk or tostring(id) end
local function sharesOut(id) local i=BD.CO_INFO and BD.CO_INFO[id];return i and i.sh or 1e7 end
----------------------------------------------------------------------------
-- The header: the bank, the balance, the pocket, and the tab bar.
----------------------------------------------------------------------------
function M.Header(B,ui,r,mx,my,t)
 bind(B)
 local s=B.state;local hh=math.max(70,lh(UIFont.Large)+lh()+26)
 Skin.Rounded(ui,r.x,r.y,r.w,hh,12,{.015,.032,.024},1)
 for i=0,3 do ui:drawRect(r.x+2,r.y+hh-2-i,r.w-4,1,.08*(4-i),gold[1],gold[2],gold[3]) end
 ui:drawRectBorder(r.x,r.y,r.w,hh,.5,gold[1],gold[2],gold[3])
 -- the way back to the Dossier, unless the player keeps BANK as its own tab (Settings > PDA TABS)
 local asTab=PDA.TabShown and PDA.TabShown('bank')
 local back={x=r.x+12,y=r.y+(hh-36)/2,w=asTab and 0 or math.max(110,width(T(B,'BankBack','< DOSSIER'))+24),h=36}
 if not asTab then button(ui,back,T(B,'BankBack','< DOSSIER'),function() PDA.Tab='home' end,nil,false,false,mx,my) end
 local es=hh-18;local ix=back.x+back.w+(asTab and 4 or 16);local ecx,ecy=ix+es/2,r.y+hh/2
 B.Glow(ui,ecx,ecy,es*.85,gold,.35);Skin.Rounded(ui,ix,r.y+9,es,es,es/2-1,{.08,.06,.01},1);ui:drawRectBorder(ix,r.y+9,es,es,.6,gold[1],gold[2],gold[3])
 glyph(ui,'Bank',ix+es*.2,r.y+9+es*.18,es*.6,gold)
 local tx=ix+es+14;local tw=r.w*.36
 line(ui,T(B,'BankTitle','SURVIVOR.NET BANK'),tx,r.y+10,tw,gold,UIFont.Large)
 local nm=U.holder();if nm=='' then local p=U.player();pcall(function() nm=tostring(p:getUsername() or '') end) end
 local sub=F(B,'BankAccountOf','Account of %s',nm);if s and s.opened and s.no then sub=sub..'   '..tostring(s.no) end
 line(ui,sub,tx,r.y+14+lh(UIFont.Large),tw,P.muted)
 if s then
  -- right: the balance (with a glow when it changed) and the pocket
  local bx=r.x+r.w-16
  if s.opened then
   -- the balance glows green or red for a moment when it changes
   local bal=B.Balance() or 0
   if B.hdrBal and bal~=B.hdrBal then B.hdrUp=bal>B.hdrBal;B.hdrAt=t end;B.hdrBal=bal
   local k=B.hdrAt and clamp(1-(t-B.hdrAt)/1.2,0,1) or 0
   right(ui,money(bal),bx,r.y+8,r.w*.28,k>0 and (B.hdrUp and green or red) or gold,UIFont.Large)
   right(ui,T(B,'BankBalance','BALANCE'),bx-width(money(bal),UIFont.Large)-14,r.y+14,120,P.muted)
  else right(ui,T(B,'BankNoAccountYet','NO ACCOUNT YET'),bx,r.y+12,r.w*.3,P.muted,UIFont.Medium) end
  local pk=F(B,'BankCarried','Carried: %s',money(B.Carried()))
  local pw=width(pk)+20+lh();local py=r.y+hh-lh()-14
  Skin.Rounded(ui,bx-pw,py-3,pw,lh()+6,(lh()+6)/2,{.03,.07,.05},1);glyph(ui,'Weight',bx-pw+6,py,lh(),P.accent);line(ui,pk,bx-pw+lh()+12,py,pw-lh()-14,P.text)
 end
 local ty=r.y+hh+8;local th=math.max(44,lh()*2+12)
 local app=s and s.opened and not B.creating
 if not app then return ty+2 end
 -- the tab bar: one row of tabs, each with its icon, its name and a small live line under it
 local V=B.Views and B.Views() or U.VIEWS;local n=#V;local gap=8;local tw2=math.floor((r.w-(n-1)*gap)/n)
 for i,v in ipairs(V) do
  local vr={x=r.x+(i-1)*(tw2+gap),y=ty,w=tw2,h=th};local on=B.view==v.id;local hov=inside(mx,my,vr)
  Skin.Rounded(ui,vr.x,vr.y,vr.w,vr.h,10,on and {.10,.08,.02} or hov and P.button or {.014,.03,.024},1)
  ui:drawRectBorder(vr.x,vr.y,vr.w,vr.h,on and .95 or hov and .6 or .28,gold[1],gold[2],gold[3])
  if on then Skin.Rounded(ui,vr.x+10,vr.y+vr.h-4,vr.w-20,3,1,gold,1);B.Glow(ui,vr.x+vr.w/2,vr.y+vr.h,vr.w*.35,gold,.18) end
  local isz=th-16;glyph(ui,v.icon,vr.x+12,vr.y+8,isz,on and gold or P.accent)
  local lx=vr.x+isz+22;local lw=vr.w-isz-30
  line(ui,T(B,v.key,v.label),lx,vr.y+6,lw,on and P.text or P.accent)
  local sub,sc='',P.muted
  if v.id=='account' then sub=money(tonumber(s.bal) or 0)
  elseif v.id=='market' then
   local ix0,ch=M.Index(B);sub='SNX '..string.format('%.1f',ix0)..'  '..pctText(ch);sc=ch>=0 and green or red
  elseif v.id=='boxes' then sub=tostring(#(s.boxes or {}))..'  '..T(B,'BankBoxes','MYSTERY BOX SHOP')
  elseif v.id=='casino' then sub=T(B,'BankJackpot','JACKPOT')..' '..money(B.Jackpot());sc=gold
  elseif v.id=='forge' then sub=T(B,'FG_tab_sub2','Enhance and mend your weapons');sc=amber   -- 1.0.12
  elseif v.id=='pawn' then local pw=type(s.pawn)=='table' and s.pawn or {};local cap=tonumber(pw.cap) or 0   -- 1.0.12: the PAWN, open or not
   if not pw.open then sub=T(B,'PW_tab_closed','Opens on Saturday');sc=P.muted
   elseif cap>0 or (tonumber(pw.me) or 0)>0 then local lf=cap>0 and math.max(0,cap-(tonumber(pw.sold) or 0)) or nil;local me=tonumber(pw.me) or 0;if me>0 then local ml=math.max(0,me-(tonumber(pw.mine) or 0));if not lf or ml<lf then lf=ml end end;local m=money(lf);local s0=T(B,'PW_tab_left','[M] left this weekend');local i,j=string.find(s0,'[M]',1,true);sub=i and (s0:sub(1,i-1)..m..s0:sub(j+1)) or s0;sc=green
   else sub=T(B,'PW_tab_open','Open this weekend');sc=green end
  elseif v.id=='transfer' then   -- 1.0.10: requests waiting for you, or who can be paid
   local nq=#(type(s.req)=='table' and s.req or {})
   if nq>0 then sub=F(B,'BankXferWaiting','%s requests for you',nq);sc=amber elseif s.mp then sub=F(B,'BankXferOnline','%s online',#(type(s.payees)=='table' and s.payees or {})) else sub=T(B,'BankXferMP','Multiplayer') end
  end
  line(ui,sub,lx,vr.y+8+lh(),lw,sc)
  hit(ui,vr,function() if B.view~=v.id and not B.spin then B.view=v.id;B.shop.sel=nil end end)
 end
 return ty+th+10
end
----------------------------------------------------------------------------
-- The account to open: a card, three steps, what the bank does, the fee and the key.
----------------------------------------------------------------------------
-- a bank card (big): bands, chip, contactless mark, number, holder; shine sweeping across
local function bankCard(B,ui,r,t,num,holder,bal)
 Skin.Rounded(ui,r.x+6,r.y+10,r.w,r.h,18,{0,0,0},.5)
 local bands={{.03,.19,.14},{.04,.23,.16},{.05,.27,.19},{.06,.30,.20},{.05,.25,.17}}
 for i,c in ipairs(bands) do local by=r.y+(i-1)*r.h/#bands;Skin.Rounded(ui,r.x,by,r.w,r.h/#bands+(i<#bands and 10 or 0),i==1 and 18 or 8,c,1) end
 Skin.Rounded(ui,r.x,r.y+r.h-24,r.w,24,18,{.04,.21,.15},1)
 for q=0,2 do ui:drawRect(r.x+r.w*.55+q*r.w*.12,r.y,2,r.h,.05,1,1,1) end
 ui:drawRectBorder(r.x,r.y,r.w,r.h,.75,gold[1],gold[2],gold[3])
 if PDA.Animated() then local k=mod(t,4.5)/4.5;local sx=r.x+k*(r.w+160)-80;for e=0,2 do local x=sx+e*10;if x>r.x+6 and x<r.x+r.w-30 then ui:drawRect(x,r.y+6,18-e*5,r.h-12,.05+.02*(2-e),1,1,1) end end end
 local pad=math.floor(r.w*.06)
 glyph(ui,'Bank',r.x+pad,r.y+pad,lh()+10,gold);line(ui,T(B,'BankTitle','SURVIVOR.NET BANK'),r.x+pad+lh()+18,r.y+pad+3,r.w*.6,gold)
 -- contactless: three arcs drawn as short bars
 local cx,cy=r.x+r.w-pad-10,r.y+pad+lh()/2+4
 for q=1,3 do ui:drawRect(cx+q*5,cy-q*3,2,q*6+2,.55,1,1,1) end
 local chW,chH=math.floor(r.w*.14),math.floor(r.h*.19);local chx,chy=r.x+pad,r.y+r.h*.36
 Skin.Rounded(ui,chx,chy,chW,chH,6,{.90,.74,.34},1);ui:drawRect(chx+chW*.33,chy,1,chH,.5,.5,.35,.1);ui:drawRect(chx+chW*.66,chy,1,chH,.5,.5,.35,.1);ui:drawRect(chx,chy+chH/2,chW,1,.5,.5,.35,.1)
 line(ui,num,r.x+pad,r.y+r.h*.62,r.w-2*pad,P.text,UIFont.Large)
 line(ui,holder,r.x+pad,r.y+r.h-lh()-pad*.6-6,r.w*.6,P.text)
 if bal then right(ui,bal,r.x+r.w-pad,r.y+r.h-lh(UIFont.Medium)-pad*.6-4,r.w*.4,gold,UIFont.Medium) end
end
M.BankCard=bankCard
function M.Onboarding(B,ui,area,mx,my,t)
 bind(B)
 local s=B.state;local fee=tonumber(s.openFee) or 100;local cash=B.Carried();local can=cash>=fee;local anim=PDA.Animated()
 panel(ui,area,gold,.97)
 local pad=clamp(math.floor(math.min(area.w,area.h)*.04),14,40)
 local box={x=area.x+pad,y=area.y+pad,w=area.w-2*pad,h=area.h-2*pad}
 local wide=box.w>=880
 local lw=wide and math.floor(box.w*.40) or 0;local col={x=box.x+lw+(wide and pad or 0),w=box.w-lw-(wide and pad or 0)}
 if wide then
  -- left: the card that will be yours, coins around it, the three steps under it
  local cw=math.min(lw-20,math.floor(box.h*.62*1.58));local ch=math.floor(cw*.63)
  local stepsH=lh()*3+40;local gh=ch+28+stepsH;local y0=box.y+math.max(0,math.floor((box.h-gh)/2))
  local cx=box.x+lw/2;local cr={x=cx-cw/2,y=y0,w=cw,h=ch}
  B.Glow(ui,cx,y0+ch/2,cw*.75,gold,anim and (.30+.10*math.sin(t*1.6)) or .35)
  if anim then for q=0,7 do local a=t*.55+q*.785;local rx,ry=cw*.62,ch*.78;local sx=cx+math.cos(a)*rx;local sy=y0+ch/2+math.sin(a)*ry;local z=10+3*math.sin(t*2+q)
   if math.sin(a)>-.2 then glyph(ui,'Coin',sx-z/2,sy-z/2,z,gold,.45+.35*math.sin(a)) end end end
  bankCard(B,ui,cr,t,'SN-**** ****',U.holder():upper(),nil)
  -- the three steps
  local sy=y0+ch+28;local steps={{'Coin','BankStep1','Pay the opening fee'},{'Bank','BankStep2','Your card is printed'},{'Chart','BankStep3','Bank, trade and play'}}
  local sw=math.floor(lw/3)
  for i,st in ipairs(steps) do
   local scx=box.x+(i-.5)*sw;local rr=18
   if i<3 then for x=scx+rr+4,scx+sw-rr-4,8 do ui:drawRect(x,sy+rr,4,2,.6,gold[1],gold[2],gold[3]) end end
   Skin.Rounded(ui,scx-rr,sy,2*rr,2*rr,rr-1,{.10,.08,.02},1);ui:drawRectBorder(scx-rr,sy,2*rr,2*rr,.8,gold[1],gold[2],gold[3])
   centre(ui,tostring(i),scx,sy+rr-lh(UIFont.Medium)/2,2*rr,gold,UIFont.Medium)
   local ls=wrap(T(B,st[2],st[3]),sw-10,UIFont.Small,2)
   for j,l in ipairs(ls) do centre(ui,l,scx,sy+2*rr+8+(j-1)*(lh()+2),sw-8,P.text) end
  end
 end
 -- right: the title, the perks, the fee and the key
 local big=width(T(B,'BankOpenTitle','Open your SURVIVOR.NET BANK account'),UIFont.Large)<=col.w
 local tfont=big and UIFont.Large or UIFont.Medium
 local perks={{'Coin','BankPerkT1','Save and earn','BankPerk1','Deposit and withdraw with a small fee, and earn interest every day'},
  {'Chart','BankPerkT2','A live stock market','BankPerk2','Trade shares of the eight trader companies'},
  {'Trader','BankPerkT3','Pay any trader','BankPerk3','Pay traders straight from your account'},
  {'Parcel','BankPerkT4','Mystery Boxes','BankPerk4','Buy Mystery Boxes, open them at once or gift them'},
  {'Slots','BankPerkT5','LUCKY SURVIVOR','BankPerk5','Try your luck at the LUCKY SURVIVOR slot machine'},
  {'Heart','BankPerkT6','Yours for good','BankPerk6','The account belongs to your name: it stays when your survivor dies.'}}
 local cols=col.w>=560 and 2 or 1;local rows=math.ceil(#perks/cols);local g=clamp(math.floor(box.h*.016),6,12)
 local subLines=wrap(T(B,'BankOpenSub','One account in your name for everything the bank does. Your money stays yours, even after your survivor dies.'),col.w,UIFont.Small,2)
 local titleH=lh(tfont)+8;local subH=#subLines*(lh()+2);local feeH=lh()*3+30;local keyH=clamp(math.floor(box.h*.11),46,70)
 local fixed=titleH+subH+feeH+keyH+g*5
 local tileH=clamp(math.floor((box.h-fixed-(rows-1)*g)/rows),lh()*2+16,96)
 local total=fixed+rows*tileH+(rows-1)*g;local y=box.y+math.max(0,math.floor((box.h-total)/2))
 line(ui,T(B,'BankOpenTitle','Open your SURVIVOR.NET BANK account'),col.x,y,col.w,gold,tfont);y=y+titleH
 for i,l in ipairs(subLines) do line(ui,l,col.x,y+(i-1)*(lh()+2),col.w,P.muted) end;y=y+subH+g
 local tw=math.floor((col.w-(cols-1)*g)/cols)
 for i,row in ipairs(perks) do
  local c0=i-1-math.floor((i-1)/cols)*cols;local r0=math.floor((i-1)/cols)
  local tr={x=col.x+c0*(tw+g),y=y+r0*(tileH+g),w=tw,h=tileH};local hov=inside(mx,my,tr)
  Skin.Rounded(ui,tr.x,tr.y,tr.w,tr.h,10,hov and {.07,.06,.02} or {.02,.045,.035},1);ui:drawRectBorder(tr.x,tr.y,tr.w,tr.h,hov and .7 or .3,gold[1],gold[2],gold[3])
  local ic=math.min(tileH-14,44);local icx=tr.x+10;local icy=tr.y+(tileH-ic)/2
  if hov then B.Glow(ui,icx+ic/2,icy+ic/2,ic*.9,gold,.35) end
  Skin.Rounded(ui,icx,icy,ic,ic,ic/2-1,{.10,.08,.02},1);ui:drawRectBorder(icx,icy,ic,ic,.6,gold[1],gold[2],gold[3]);glyph(ui,row[1],icx+ic*.2,icy+ic*.2,ic*.6,gold)
  local tx=icx+ic+12;local w0=tr.w-(tx-tr.x)-10
  local d=wrap(T(B,row[4],row[5]),w0,UIFont.Small,math.max(1,math.min(2,math.floor((tileH-lh()-12)/(lh()+2)))))
  local hT=lh()+4+#d*(lh()+2);local ty=tr.y+(tileH-hT)/2
  line(ui,T(B,row[2],row[3]),tx,ty,w0,gold);for j,l in ipairs(d) do line(ui,l,tx,ty+lh()+4+(j-1)*(lh()+2),w0,P.text) end
 end
 y=y+rows*tileH+(rows-1)*g+g
 -- the fee: the opening fee, what you carry, what stays in your pocket
 local fr={x=col.x,y=y,w=col.w,h=feeH}
 Skin.Rounded(ui,fr.x,fr.y,fr.w,fr.h,10,{.06,.05,.01},1);ui:drawRectBorder(fr.x,fr.y,fr.w,fr.h,.7,gold[1],gold[2],gold[3])
 local rowsF={{T(B,'BankOpenFee','Account opening fee'),fee>0 and money(fee) or T(B,'BankFree','Free'),gold},{T(B,'BankOpenCarry','You carry'),money(cash),can and P.text or red},
  {T(B,'BankOpenLeft','Left in your pocket'),money(math.max(0,cash-fee)),can and P.muted or red}}
 for i,rw in ipairs(rowsF) do local yy=fr.y+10+(i-1)*(lh()+5);line(ui,rw[1],fr.x+14,yy,fr.w*.6,P.muted);right(ui,rw[2],fr.x+fr.w-14,yy,fr.w*.36,rw[3]) end
 ui:drawRect(fr.x+14,fr.y+10+2*(lh()+5)-3,fr.w-28,1,.3,gold[1],gold[2],gold[3])
 y=y+feeH+g
 local br={x=col.x,y=y,w=col.w,h=keyH};local hov=inside(mx,my,br) and can;local gl=anim and can and (.5+.5*math.sin(t*4)) or 0
 if gl>0 then Skin.Rounded(ui,br.x-3,br.y-3,br.w+6,br.h+6,12,gold,.10+.12*gl) end
 Skin.Rounded(ui,br.x,br.y,br.w,br.h,10,can and (hov and {1,.80,.25} or {.92,.64,.14}) or {.25,.22,.14},1)
 if can and anim then local kk=mod(t,2.4)/2.4;local sx=br.x+8+kk*(br.w-30);ui:drawRect(sx,br.y+5,12,br.h-10,.16,1,1,1) end
 centre(ui,can and (fee>0 and F(B,'BankOpenPay','PAY %s AND OPEN MY ACCOUNT',money(fee)) or T(B,'BankOpenFreeKey','OPEN MY ACCOUNT')) or T(B,'BankOpenNoCash','You do not carry enough money yet'),
  br.x+br.w/2,br.y+(br.h-lh(UIFont.Medium))/2,br.w-20,can and {.2,.08,0} or P.muted,UIFont.Medium)
 if can then hit(ui,br,function() B.Ask('Open',{}) end) end
end
----------------------------------------------------------------------------
-- ACCOUNT: the card, four action tiles, your wealth (bank / shares / pocket), the activity with filters (or the keypad).
----------------------------------------------------------------------------
local IN={dep=true,int=true,sell=true,lsell=true,win=true,take=true,tin=true}
local FILTERS={{'all','BankFilterAll','ALL'},{'in','BankFilterIn','IN'},{'out','BankFilterOut','OUT'},{'market','BankFilterMarket','MARKET'},{'boxes','BankFilterBoxes','BOXES'},{'casino','BankFilterCasino','CASINO'},{'xfer','BankFilterXfer','TRANSFERS'}}
local function pass(f,e)
 if f=='all' then return true end
 local a=tonumber(e.a) or 0
 if f=='in' then return a>0 elseif f=='out' then return a<0 end
 if f=='market' then return e.k=='buy' or e.k=='sell' or e.k=='stop' or e.k=='take' or e.k=='lbuy' or e.k=='lsell' end
 if f=='boxes' then return e.k=='box' or e.k=='gift' end
 if f=='casino' then return e.k=='bet' or e.k=='win' or e.k=='wheel' or e.k=='bj' end
 if f=='xfer' then return e.k=='tin' or e.k=='tout' end
 return true
end
local function activity(B,ui,r,mx,my)
 panel(ui,r)
 glyph(ui,'Timer',r.x+12,r.y+12,lh()+4,P.accent);line(ui,T(B,'BankActivity','ACTIVITY'),r.x+20+lh(),r.y+14,r.w*.3,P.accent)
 B.flt=B.flt or 'all'
 local fx=r.x+r.w-12;local fh=lh()+8
 for i=#FILTERS,1,-1 do
  local f=FILTERS[i];local lab=T(B,f[2],f[3]);local w=width(lab)+18;fx=fx-w
  seg(B,ui,{x=fx,y=r.y+10,w=w,h=fh},lab,B.flt==f[1],function() B.flt=f[1] end,gold,mx,my);fx=fx-4
 end
 local logs={};local sin,sout=0,0
 for _,e in ipairs(B.state.log or {}) do if pass(B.flt,e) then logs[#logs+1]=e;local a=tonumber(e.a) or 0;if a>0 then sin=sin+a else sout=sout-a end end end
 local y=r.y+fh+22
 line(ui,F(B,'BankFlowLine','In %s   Out %s',money(sin),money(sout)),r.x+14,y,r.w-28,P.muted);y=y+lh()+8
 if #logs==0 then centre(ui,T(B,'BankNoHistory','No movements yet.'),r.x+r.w/2,y+30,r.w-40,P.muted);return end
 local rows={};local last=nil
 local function dayKey(h) local d=math.floor(((TC.Hours and TC.Hours() or 0)-(tonumber(h) or 0))/24);if d<=0 then return T(B,'BankToday','TODAY') elseif d==1 then return T(B,'BankYesterday','YESTERDAY') end;return F(B,'BankAgoD','%s d ago',d) end
 for _,e in ipairs(logs) do local dk=dayKey(e.h);if dk~=last then rows[#rows+1]={head=dk};last=dk end;rows[#rows+1]=e end
 local H=require 'PRPGE_PDAHome';local rh=math.max(32,lh()*2+12)
 for _,e in ipairs(H.ListView(ui,'bankFeed',rows,r,y,rh+4,r.y+r.h-8)) do
  if e.head then line(ui,e.head,r.x+14,y+rh-lh()-2,r.w-28,gold)
  else
   local c=U.KINDCOL[e.k] or P.accent;local pos=(tonumber(e.a) or 0)>=0;local ic=rh-8
   Skin.Rounded(ui,r.x+12,y+2,r.w-24,rh,8,{.02,.045,.035},1)
   Skin.Rounded(ui,r.x+16,y+6,ic-8,ic-8,(ic-8)/2,dim(c,.25),1);ui:drawRectBorder(r.x+16,y+6,ic-8,ic-8,.6,c[1],c[2],c[3])
   glyph(ui,U.LOGICON[e.k] or 'Coin',r.x+16+(ic-8)*.2,y+6+(ic-8)*.2,(ic-8)*.6,c)
   local tx=r.x+ic+20;local tw=r.w-ic-40
   line(ui,U.logText(e),tx,y+6,tw*.64,P.text);line(ui,U.ago(e.h),tx,y+8+lh(),tw*.64,P.muted)
   right(ui,(pos and '+' or '')..money(e.a),r.x+r.w-22,y+(rh-lh(UIFont.Medium))/2+2,tw*.34,pos and green or red,UIFont.Medium)
  end
  y=y+rh+4
 end
end
function M.Account(B,ui,area,mx,my,t,dt)
 bind(B)
 local s=B.state;local gap=12
 local lw=math.floor(area.w*.44);local left={x=area.x,y=area.y,w=lw,h=area.h};local rgt={x=area.x+lw+gap,y=area.y,w=area.w-lw-gap,h=area.h}
 -- the card with the balance counting
 local bal=tonumber(s.bal) or 0
 B.cardBal=B.cardBal or bal;B.cardBal=B.cardBal+(bal-B.cardBal)*math.min(1,(dt or 0)*6);if math.abs(bal-B.cardBal)<.5 then B.cardBal=bal end
 local ch=clamp(math.floor(left.h*.40),170,260);local cw=math.min(left.w-16,math.floor(ch*1.62))
 local no=U.acctNo();local masked=no:sub(1,3)..'**** '..no:sub(-4)
 bankCard(B,ui,{x=left.x+(left.w-cw)/2,y=left.y+4,w=cw,h=ch},t,masked,U.holder():upper(),money(B.cardBal))
 -- four actions
 local y=left.y+ch+22;local n=4;local tw=math.floor((left.w-(n-1)*8)/n);local th=clamp(math.floor(left.h*.17),66,104)
 local acts={{'dep','BankDeposit','DEPOSIT','Coin',green,'BankDepSub','Pocket > account'},{'wd','BankWithdraw','WITHDRAW','Bank',amber,'BankWdSub','Account > pocket'},
  {'market','BankTileTrade','TRADE','Chart',blue,'BankTileTradeSub','Stock market'},{'boxes','BankTileBoxes','BOXES','Parcel',violet,'BankTileBoxesSub','Mystery Box shop'}}
 if B.Part then local keep={};for _,m in ipairs(acts) do if (m[1]~='market' or B.Part('market')) and (m[1]~='boxes' or B.Part('shop')) then keep[#keep+1]=m end end;acts=keep;n=#acts;tw=math.floor((left.w-(n-1)*8)/n) end   -- 1.0.12: parts switched off
 for i,m in ipairs(acts) do
  local tr={x=left.x+(i-1)*(tw+8),y=y,w=tw,h=th};local on=B.pad and B.pad.mode==m[1];local hov=inside(mx,my,tr);local c=m[5]
  Skin.Rounded(ui,tr.x,tr.y,tr.w,tr.h,12,on and dim(c,.32) or hov and dim(c,.18) or {.02,.045,.035},1)
  ui:drawRectBorder(tr.x,tr.y,tr.w,tr.h,on and 1 or hov and .8 or .4,c[1],c[2],c[3])
  if hov then B.Glow(ui,tr.x+tr.w/2,tr.y+tr.h*.35,tr.w*.45,c,.25) end
  local isz=math.min(th-lh()*2-16,40);glyph(ui,m[4],tr.x+(tr.w-isz)/2,tr.y+8,isz,c)
  centre(ui,T(B,m[2],m[3]),tr.x+tr.w/2,tr.y+isz+12,tr.w-10,c)
  centre(ui,T(B,m[6],m[7]),tr.x+tr.w/2,tr.y+isz+14+lh(),tr.w-10,P.muted)
  hit(ui,tr,function()
   if m[1]=='market' or m[1]=='boxes' then B.view=m[1];B.pad=nil
   elseif B.pad and B.pad.mode==m[1] then B.pad=nil else B.pad={mode=m[1],s=''} end
  end)
 end
 y=y+th+14
 -- your wealth: net worth, a bar of where it is, the day's interest and market result
 local inShares,dayPL=0,0
 for _,c in ipairs(s.co or {}) do local own=c.own or 0;inShares=inShares+math.floor(own*(c.p or 0));if own>0 and tonumber(c.pc) then dayPL=dayPL+own*(c.p-c.pc) end end
 local pocket=B.Carried();local net=bal+inShares+pocket
 local wr={x=left.x,y=y,w=left.w,h=left.y+left.h-y}
 if wr.h>lh()*5 then
  panel(ui,wr,gold,.9)
  line(ui,T(B,'BankWealth','NET WORTH'),wr.x+14,wr.y+10,wr.w*.4,P.muted);right(ui,money(net),wr.x+wr.w-14,wr.y+6,wr.w*.55,gold,UIFont.Large)
  local by=wr.y+16+lh(UIFont.Large);local bw=wr.w-28;local bh=12
  local parts={{bal,gold,T(B,'BankInBank','In the bank')},{inShares,blue,T(B,'BankInShares','In shares')},{pocket,green,T(B,'BankPocket','Your pocket')}}
  local x=wr.x+14;Skin.Rounded(ui,x,by,bw,bh,6,{.03,.06,.05},1)
  for _,pp in ipairs(parts) do local w=net>0 and bw*pp[1]/net or 0;if w>=1 then ui:drawRect(x,by+1,w,bh-2,.95,pp[2][1],pp[2][2],pp[2][3]);x=x+w end end
  local ly=by+bh+8;local cw2=math.floor(bw/3)
  for i,pp in ipairs(parts) do
   local lx=wr.x+14+(i-1)*cw2;ui:drawRect(lx,ly+4,8,8,1,pp[2][1],pp[2][2],pp[2][3])
   line(ui,pp[3],lx+14,ly,cw2-18,P.muted);line(ui,money(pp[1]),lx+14,ly+lh()+2,cw2-18,P.text)
  end
  local iy=ly+lh()*2+10
  if iy+lh()<wr.y+wr.h-4 then
   line(ui,F(B,'BankEarnDay','Interest: about %s a day',money(math.floor(bal*(tonumber(s.interest) or 0)))),wr.x+14,iy,bw*.5,P.muted)
   right(ui,F(B,'BankDayPL',"Today's market: %s",(dayPL>=0 and '+' or '')..money(dayPL)),wr.x+wr.w-14,iy,bw*.5,dayPL>=0 and green or red)
  end
 end
 if B.pad then U.keypad(ui,rgt,mx,my,t) else activity(B,ui,rgt,mx,my) end
end
----------------------------------------------------------------------------
-- MARKET.
----------------------------------------------------------------------------
local function co(B,id) for _,c in ipairs(B.state and B.state.co or {}) do if c.id==id then return c end end end
-- the SNX 8 index: the average of the eight companies against their usual price, x 1000; its hourly line
function M.Index(B)
 local list=B.state and B.state.co or {};local n=0;local now0,day0=0,0
 for _,c in ipairs(list) do local d=BD.COMPANIES[c.id];if d then n=n+1;now0=now0+(c.p or d.base)/d.base;local h=c.hh or {};local old=h[math.max(1,#h-24)] or c.p;day0=day0+(old or d.base)/d.base end end
 if n==0 then return 1000,0 end
 local v=now0/n*1000;local v0=day0/n*1000;return v,(v0>0 and (v-v0)/v0 or 0)
end
local function indexLine(B,len)
 local list=B.state and B.state.co or {};local out={}
 for i=1,len do
  local sum,n=0,0
  for _,c in ipairs(list) do local d=BD.COMPANIES[c.id];local h=c.hh or {};local v=h[#h-len+i];if d and v then sum=sum+v/d.base;n=n+1 end end
  if n>0 then out[#out+1]=sum/n*1000 end
 end
 return out
end
-- a price line drawn column by column (one thin bar per pixel column) with a soft fill under it
local function spark(ui,r,v,col,fill)
 local n=#v;if n<2 then return end
 local lo,hi=v[1],v[1];for i=2,n do lo=math.min(lo,v[i]);hi=math.max(hi,v[i]) end
 local span=math.max(1e-6,hi-lo);local w=math.max(2,math.floor(r.w));local prev=nil
 for x=0,w-1 do
  local f=x/(w-1)*(n-1)+1;local i=math.floor(f);local u=f-i;local a=v[i];local b=v[math.min(n,i+1)];local val=a+(b-a)*u
  local y=r.y+r.h-1-(val-lo)/span*(r.h-2)
  if fill then ui:drawRect(r.x+x,y,1,r.y+r.h-y,fill,col[1],col[2],col[3]) end
  local py=prev or y;ui:drawRect(r.x+x,math.min(y,py),1,math.abs(y-py)+1.5,.95,col[1],col[2],col[3]);prev=y
 end
end
M.Spark=spark
-- the candles of a range, each with its volume: LIVE (10-minute ticks), 1D (hours), 1W (6 hours), 1M / 4M (days)
local function build(c,range)
 local out={}
 if range=='LIVE' then
  local tk=c.tk or {};local prev=nil
  for i,v in ipairs(tk) do local o=prev or v;out[#out+1]={o=o,c=v,h=math.max(o,v),l=math.min(o,v),v=0,ago=(#tk-i)*10,u='m'};prev=v end
  if #out==0 or out[#out].c~=c.p then local o=prev or c.p;out[#out+1]={o=o,c=c.p,h=math.max(o,c.p),l=math.min(o,c.p),v=0,ago=0,u='m'} end
  return out
 end
 local hh,hx,hn,vh=c.hh or {},c.hx or {},c.hn or {},c.vh or {}
 if range=='1D' or range=='1W' then
  local per=range=='1D' and 1 or 6;local span=range=='1D' and 24 or 168
  local i=math.max(2,#hh-span+1)
  while i<=#hh do
   local j=math.min(#hh,i+per-1);local o=hh[i-1];local h,l,v=o,o,0
   for k=i,j do h=math.max(h,tonumber(hx[k]) or hh[k],hh[k]);l=math.min(l,tonumber(hn[k]) or hh[k],hh[k]);v=v+(tonumber(vh[k]) or 0) end
   out[#out+1]={o=o,c=hh[j],h=h,l=l,v=v,ago=#hh-j+1,u='h'};i=j+1
  end
  if #out==0 then out[1]={o=c.p,c=c.p,h=c.p,l=c.p,v=0,ago=1,u='h'} end
  -- the hour going on now (the live ticks since the last hour): a candle of its own on 1D, the last one grows on 1W
  local o=hh[#hh] or c.p;local h,l=math.max(o,c.p),math.min(o,c.p)
  if range=='1D' then out[#out+1]={o=o,c=c.p,h=h,l=l,v=0,ago=0,u='h'}
  else local L=out[#out];L.c=c.p;L.h=math.max(L.h,c.p);L.l=math.min(L.l,c.p);L.ago=0 end
  return out
 end
 local dd,dx,dn,vd=c.dd or {},c.ddx or {},c.ddn or {},c.vd or {}
 local from=range=='1M' and math.max(2,#dd-29) or 2
 for i=from,#dd do local o,cl=dd[i-1],dd[i];out[#out+1]={o=o,c=cl,h=math.max(o,cl,tonumber(dx[i]) or cl),l=math.min(o,cl,tonumber(dn[i]) or cl),v=tonumber(vd[i]) or 0,ago=#dd-i+1,u='d'} end
 local o=dd[#dd] or c.p;local h=math.max(o,c.p,tonumber(c.dh) or c.p);local l=math.min(o,c.p,tonumber(c.dl) or c.p)
 out[#out+1]={o=o,c=c.p,h=h,l=l,v=tonumber(c.vt) or 0,ago=0,u='d'}
 return out
end
M.Build=build
local function sma(list,n)
 local out={};local sum=0
 for i,k in ipairs(list) do sum=sum+k.c;if i>n then sum=sum-list[i-n].c end;out[i]=i>=n and sum/n or nil end
 return out
end
local function agoText(B,k)
 if k.ago==0 then return T(B,'BankNow','now') end
 if k.u=='m' then return F(B,'BankAgoM','%s min ago',k.ago) elseif k.u=='d' then return F(B,'BankAgoD','%s d ago',k.ago) end
 return F(B,'BankAgoH','%s h ago',k.ago)
end
-- the chart: price scale on the right, time under it, candles or a line with a fill, moving averages, your average
-- price and your orders as dashed lines with their tags, the last price tag, the volume under the price, a crosshair
local function dashH(ui,x0,x1,y,c,a) for x=x0,x1-6,11 do ui:drawRect(x,y,6,1,a or .85,c[1],c[2],c[3]) end end
local function tagR(ui,x,y,s,c,txtc) local w=width(s)+10;Skin.Rounded(ui,x,y-lh()/2-2,w,lh()+4,4,c,1);line(ui,s,x+5,y-lh()/2,w-8,txtc or {.02,.05,.03});return w end
local function chart(B,ui,r,list,c,mx,my,opts)
 local n=#list;if n==0 then return end
 local volH=opts.vol and math.floor(r.h*.20) or 0;local axW=math.max(66,width('$0000.00')+16)
 local pr={x=r.x,y=r.y,w=r.w-axW,h=r.h-volH-(volH>0 and 6 or 0)-lh()-6}
 local lo,hi=list[1].l,list[1].h;local hiI,loI=1,1
 for i,k in ipairs(list) do if k.h>hi then hi=k.h;hiI=i end;if k.l<lo then lo=k.l;loI=i end end
 local own=c.own or 0;local avg=own>0 and (c.cost or 0)/own or nil
 local lines={}
 if avg then lines[#lines+1]={v=avg,c=gold,s=T(B,'BankAvg','Your average')} end
 if c.o and c.o.stop then lines[#lines+1]={v=c.o.stop,c=red,s=T(B,'BankStopLoss','Stop loss')} end
 if c.o and c.o.take then lines[#lines+1]={v=c.o.take,c=green,s=T(B,'BankTakeProfit','Take profit')} end
 for _,o in ipairs(B.state.lim or {}) do if o.co==c.id then lines[#lines+1]={v=o.px,c=blue,s=(o.side=='buy' and T(B,'BankLimitBuy','Limit buy') or T(B,'BankLimitSell','Limit sell'))..' '..commas(o.n)} end end
 local top,bot=hi,lo
 local lastY=nil
 for _,l in ipairs(lines) do if l.v<=hi+(hi-lo)*.8+.01 and l.v>=lo-(hi-lo)*.8-.01 then top=math.max(top,l.v);bot=math.min(bot,l.v);l.near=true end end
 local pad=math.max(.01,(top-bot)*.10);top=top+pad;bot=math.max(0,bot-pad);local span=math.max(.01,top-bot)
 local function Y(v) return pr.y+pr.h-(v-bot)/span*pr.h end
 local first=list[1].o;local up=list[n].c>=first;local tone=up and green or red
 Skin.Rounded(ui,r.x-4,r.y-4,r.w+8,r.h+8,6,{.004,.012,.009},1)
 ui:drawRect(pr.x,pr.y,pr.w,pr.h,.035,tone[1],tone[2],tone[3])
 -- grid and scale
 lastY=Y(list[n].c)
 for g=0,5 do local v=bot+span*g/5;local y=Y(v);ui:drawRect(pr.x,y,pr.w,1,.10,P.edge[1],P.edge[2],P.edge[3])
  if math.abs(y-lastY)>lh()+2 then line(ui,price(v),pr.x+pr.w+8,y-lh()/2,axW-10,P.muted) end end   -- (not under the last price's tag)
 local cw=pr.w/n
 for g=0,4 do local i=math.max(1,math.min(n,math.floor(1+g*(n-1)/4+.5)));local x=pr.x+(i-.5)*cw;ui:drawRect(x,pr.y,1,pr.h,.06,P.edge[1],P.edge[2],P.edge[3])
  local s=agoText(B,list[i]);local w=width(s);line(ui,s,clamp(x-w/2,pr.x,pr.x+pr.w-w),r.y+r.h-lh()-2,w+4,P.muted) end
 -- price
 local hov=nil
 if opts.line or list[1].u=='m' then
  local v={};for i,k in ipairs(list) do v[i]=k.c end
  if #v==1 then v[2]=v[1] end
  local lo2,hi2=bot,top
  local w=math.max(2,math.floor(pr.w));local prev=nil
  for x=0,w-1 do
   local f=x/(w-1)*(#v-1)+1;local i=math.floor(f);local u=f-i;local a=v[i];local b=v[math.min(#v,i+1)];local val=a+(b-a)*u
   local y=Y(val);ui:drawRect(pr.x+x,y,1,pr.y+pr.h-y,.10,tone[1],tone[2],tone[3])
   local py=prev or y;ui:drawRect(pr.x+x,math.min(y,py),1,math.abs(y-py)+2,.95,tone[1],tone[2],tone[3]);prev=y
  end
 else
  local body=math.max(1,math.floor(cw*.66))
  for i,k in ipairs(list) do
   local cx=pr.x+(i-.5)*cw;local isUp=k.c>=k.o;local col=isUp and green or red
   local yh,yl,yo,yc=Y(k.h),Y(k.l),Y(k.o),Y(k.c);local ww=math.max(1,math.floor(cw*.12))
   ui:drawRect(cx-ww/2,yh,ww,math.max(1,yl-yh),.9,col[1],col[2],col[3])
   local bt=math.min(yo,yc);local bh=math.max(1,math.abs(yc-yo))
   ui:drawRect(cx-body/2,bt,body,bh,.92,col[1],col[2],col[3])
   if body>=6 and bh>=4 and isUp then ui:drawRect(cx-body/2+1,bt+1,body-2,bh-2,.55,.02,.08,.04) end
  end
 end
 for i,k in ipairs(list) do local cx=pr.x+(i-.5)*cw;if mx>=cx-cw/2 and mx<cx+cw/2 and my>=r.y and my<r.y+r.h then hov={k=k,x=cx,i=i} end end
 -- moving averages (7 and 25 candles)
 if opts.ma and n>=8 then
  for _,m in ipairs({{7,gold},{25,violet}}) do
   local s=sma(list,m[1]);local prev=nil
   for i=1,n do local v=s[i];if v then local x=pr.x+(i-.5)*cw;local y=Y(v);if prev then local x0,y0=prev[1],prev[2];local steps=math.max(1,math.floor(x-x0))
     for q=0,steps-1 do local u=q/steps;ui:drawRect(x0+q,y0+(y-y0)*u,1.5,1.5,.85,m[2][1],m[2][2],m[2][3]) end end;prev={x,y} end end
  end
 end
 -- the range's high and low
 local function mark(i,v,isHigh)
  local cx=pr.x+(i-.5)*cw;local y=Y(v);local s=(isHigh and T(B,'BankHigh','HIGH') or T(B,'BankLow','LOW'))..' '..price(v)
  local w=width(s)+10;local bx=clamp(cx-w/2,pr.x,pr.x+pr.w-w);local by=clamp(isHigh and (y-lh()-8) or (y+6),pr.y+1,pr.y+pr.h-lh()-3);local col=isHigh and green or red
  Skin.Rounded(ui,bx,by,w,lh()+2,4,{.02,.05,.035},.92);ui:drawRectBorder(bx,by,w,lh()+2,.7,col[1],col[2],col[3]);line(ui,s,bx+5,by+1,w-8,col)
 end
 if n>2 then mark(hiI,hi,true);mark(loI,lo,false) end
 -- your lines
 for _,l in ipairs(lines) do
  if l.near then local y=Y(l.v);dashH(ui,pr.x,pr.x+pr.w,y,l.c,.8);local s=l.s..' '..price(l.v);local w=width(s)+10
   Skin.Rounded(ui,pr.x+4,y-lh()-3,w,lh()+2,4,{.02,.04,.03},.92);line(ui,s,pr.x+9,y-lh()-2,w-8,l.c)
  end
 end
 -- the last price
 local last=list[n].c;local ly=Y(last);dashH(ui,pr.x,pr.x+pr.w,ly,tone,.6);tagR(ui,pr.x+pr.w+4,ly,price(last),tone)
 -- volume
 if volH>0 then
  local vr={x=pr.x,y=pr.y+pr.h+6,w=pr.w,h=volH};local vmax=1;for _,k in ipairs(list) do vmax=math.max(vmax,k.v or 0) end
  ui:drawRect(vr.x,vr.y,vr.w,1,.15,P.edge[1],P.edge[2],P.edge[3])
  for i,k in ipairs(list) do local h=(k.v or 0)/vmax*(vr.h-2);if h>0 then local col=k.c>=k.o and green or red;ui:drawRect(pr.x+(i-1)*cw+cw*.17,vr.y+vr.h-h,math.max(1,cw*.66),h,.45,col[1],col[2],col[3]) end end
  line(ui,T(B,'BankVolume','Volume'),pr.x+pr.w+8,vr.y,axW-10,P.muted);line(ui,short(vmax),pr.x+pr.w+8,vr.y+lh()+1,axW-10,P.muted)
 end
 -- crosshair and the candle's numbers
 if hov then
  local k=hov.k;ui:drawRect(hov.x,r.y,1,pr.h+volH+6,.4,1,1,1)
  if my>=pr.y and my<=pr.y+pr.h then ui:drawRect(pr.x,my,pr.w,1,.35,1,1,1);local v=bot+(pr.y+pr.h-my)/pr.h*span;tagR(ui,pr.x+pr.w+4,my,price(v),{.8,.85,.82}) end
  local s=agoText(B,k);local w=width(s)+10;Skin.Rounded(ui,clamp(hov.x-w/2,pr.x,pr.x+pr.w-w),r.y+r.h-lh()-4,w,lh()+4,4,{.8,.85,.82},1);line(ui,s,clamp(hov.x-w/2,pr.x,pr.x+pr.w-w)+5,r.y+r.h-lh()-2,w-8,{.02,.05,.03})
  local ch=k.o>0 and (k.c-k.o)/k.o or 0;local col=k.c>=k.o and green or red
  local leg='O '..price(k.o)..'  H '..price(k.h)..'  L '..price(k.l)..'  C '..price(k.c)..'  '..pctText(ch)..((k.v or 0)>0 and ('  '..T(B,'BankVolShort','Vol')..' '..short(k.v)) or '')
  Skin.Rounded(ui,pr.x+4,pr.y+4,math.min(pr.w-8,width(leg)+14),lh()+6,4,{.01,.03,.02},.9);line(ui,leg,pr.x+11,pr.y+7,pr.w-20,col)
 end
end
M.Chart=chart
-- the order book: asks above, bids under, the spread between; sizes from the company's usual volume (a picture of
-- the market's depth: trades fill at the last price)
local function spreadOf(id) local d=BD.COMPANIES[id];return .0006+(d and d.vol or .02)*.04 end
local function book(B,ui,r,c)
 local sp=spreadOf(c.id);local p=c.p;local bid,ask=p*(1-sp/2),p*(1+sp/2);local step=math.max(.01,p*sp*.8)
 local info=BD.CO_INFO and BD.CO_INFO[c.id] or {};local vb=tonumber(info.vol) or 3000
 local lv=math.max(2,math.min(8,math.floor((r.h-lh()*2-16)/(2*(lh()+3)))))
 local function size(i,side) local k=math.floor(p*100+.5)*31+i*977+(side=='a' and 13 or 0);local j=(k-math.floor(k/1000)*1000)/1000;return math.floor(vb*.05*(1+.5*i)*(.55+j)) end
 local rows={};local mx0=1
 for i=lv,1,-1 do local s=size(i,'a');rows[#rows+1]={px=ask+(i-1)*step,s=s,side='a'};mx0=math.max(mx0,s) end
 rows[#rows+1]={mid=true}
 for i=1,lv do local s=size(i,'b');rows[#rows+1]={px=bid-(i-1)*step,s=s,side='b'};mx0=math.max(mx0,s) end
 local y=r.y+4;local rh=lh()+3;local cw=r.w-16
 line(ui,T(B,'BankColPrice','PRICE'),r.x+8,y,cw*.4,P.muted);right(ui,T(B,'BankColSize','SIZE'),r.x+8+cw,y,cw*.4,P.muted);y=y+rh+4
 for _,q in ipairs(rows) do
  if q.mid then
   ui:drawRect(r.x+8,y+rh/2,cw,1,.25,gold[1],gold[2],gold[3])
   local s=T(B,'BankSpread','Spread')..' '..price(ask-bid)..'  ('..string.format('%.2f',sp*100)..'%)'
   Skin.Rounded(ui,r.x+r.w/2-width(s)/2-8,y,width(s)+16,rh,4,{.05,.04,.01},1);centre(ui,s,r.x+r.w/2,y+1,cw,gold)
  else
   local col=q.side=='a' and red or green;local w=cw*q.s/mx0
   ui:drawRect(r.x+8+cw-w,y+1,w,rh-2,.18,col[1],col[2],col[3])
   line(ui,price(q.px),r.x+12,y+1,cw*.5,col);right(ui,commas(q.s),r.x+4+cw,y+1,cw*.45,P.text)
  end
  y=y+rh
 end
end
-- the open orders of the account (limit orders, stop loss / take profit), each with its X
local function ordersTab(B,ui,r,mx,my)
 local rows={}
 for _,o in ipairs(B.state.lim or {}) do rows[#rows+1]={kind='lim',o=o} end
 for _,c in ipairs(B.state.co or {}) do if c.o then if c.o.stop then rows[#rows+1]={kind='stop',c=c} end;if c.o.take then rows[#rows+1]={kind='take',c=c} end end end
 if #rows==0 then centre(ui,T(B,'BankNoOrders','No open orders.'),r.x+r.w/2,r.y+r.h/2-lh()/2,r.w-20,P.muted);return end
 local cols={.18,.24,.16,.18,.16};local hdr={'BankColTicker','BankColSide','BankColQty','BankColPrice','BankColDist'};local hdf={'TICKER','SIDE','QTY','PRICE','DISTANCE'}
 local y=r.y+4;local x=r.x+10;local w0=r.w-50
 for i,h in ipairs(hdr) do line(ui,T(B,h,hdf[i]),x,y,w0*cols[i],P.muted);x=x+w0*cols[i] end
 y=y+lh()+6;local rh=lh()+8
 for _,q in ipairs(require('PRPGE_PDAHome').ListView(ui,'bankOrd',rows,r,y,rh+3,r.y+r.h-2)) do
  local id=q.o and q.o.co or q.c.id;local c=co(B,id);local px=q.kind=='lim' and q.o.px or (q.kind=='stop' and q.c.o.stop or q.c.o.take)
  local side=q.kind=='lim' and (q.o.side=='buy' and T(B,'BankLimitBuy','Limit buy') or T(B,'BankLimitSell','Limit sell')) or (q.kind=='stop' and T(B,'BankStopLoss','Stop loss') or T(B,'BankTakeProfit','Take profit'))
  local col=q.kind=='lim' and blue or (q.kind=='stop' and red or green)
  local qty=q.kind=='lim' and commas(q.o.n) or commas(q.c.own or 0)
  local dist=c and c.p>0 and (px-c.p)/c.p or 0
  Skin.Rounded(ui,r.x+6,y-2,r.w-12,rh,5,{.02,.045,.035},1)
  local vals={ticker(id),side,qty,price(px),pctText(dist)};x=r.x+10
  for i,v in ipairs(vals) do line(ui,v,x,y+2,w0*cols[i]-6,i==2 and col or P.text);x=x+w0*cols[i] end
  local xr={x=r.x+r.w-36,y=y,w=26,h=rh-4};local hov=inside(mx,my,xr)
  Skin.Rounded(ui,xr.x,xr.y,xr.w,xr.h,5,hov and red or dim(red,.35),1);centre(ui,'X',xr.x+xr.w/2,xr.y+(xr.h-lh())/2,xr.w,hov and {0,0,0} or {1,1,1})
  hit(ui,xr,function()
   if q.kind=='lim' then B.Ask('Cancel',{lid=q.o.id}) else B.Ask('Orders',{co=id,clear=q.kind});if q.kind=='stop' then B.stopPick=0 else B.takePick=0 end end
  end)
  y=y+rh+3
 end
end
local function positionsTab(B,ui,r,mx,my)
 local rows={};local tv,tpl=0,0
 for _,c in ipairs(B.state.co or {}) do if (c.own or 0)>0 then rows[#rows+1]=c end end
 if #rows==0 then centre(ui,T(B,'BankNoPositions','You own no shares yet.'),r.x+r.w/2,r.y+r.h/2-lh()/2,r.w-20,P.muted);return end
 local cols={.15,.13,.15,.15,.18,.24};local hdr={'BankColTicker','BankColQty','BankColAvg','BankColLast','BankColValue','BankColPL'};local hdf={'TICKER','QTY','AVG','LAST','VALUE','P/L'}
 local y=r.y+4;local x=r.x+10;local w0=r.w-20
 for i,h in ipairs(hdr) do line(ui,T(B,h,hdf[i]),x,y,w0*cols[i],P.muted);x=x+w0*cols[i] end
 y=y+lh()+6;local rh=lh()+8
 for _,c in ipairs(rows) do local own=c.own or 0;local val=math.floor(own*c.p);tv=tv+val;tpl=tpl+val-(c.cost or 0) end
 for _,c in ipairs(require('PRPGE_PDAHome').ListView(ui,'bankPos',rows,r,y,rh+3,r.y+r.h-lh()-10)) do
  local own=c.own or 0;local avg=(c.cost or 0)/math.max(1,own);local val=math.floor(own*c.p);local pl=val-(c.cost or 0)
  local rr={x=r.x+6,y=y-2,w=r.w-16,h=rh};local hov=inside(mx,my,rr)
  Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,5,B.sel==c.id and {.08,.07,.02} or hov and P.button or {.02,.045,.035},1)
  local vals={ticker(c.id),commas(own),price(avg),price(c.p),money(val),(pl>=0 and '+' or '')..money(pl)..'  '..pctText((c.cost or 0)>0 and pl/c.cost or 0)};x=r.x+10
  for i,v in ipairs(vals) do line(ui,v,x,y+2,w0*cols[i]-6,i==6 and (pl>=0 and green or red) or (i==1 and gold or P.text));x=x+w0*cols[i] end
  hit(ui,rr,function() B.sel=c.id;B.tk=nil end)
  y=y+rh+3
 end
 y=r.y+r.h-lh()-8
 ui:drawRect(r.x+10,y-3,w0,1,.3,gold[1],gold[2],gold[3])
 line(ui,T(B,'BankTotal','Total'),r.x+10,y,w0*.3,gold);right(ui,money(tv)..'    '..(tpl>=0 and '+' or '')..money(tpl),r.x+r.w-10,y,w0*.6,tpl>=0 and green or red)
end
local TRADEK={buy=true,sell=true,stop=true,take=true,lbuy=true,lsell=true}
local function tradesTab(B,ui,r)
 local y=r.y+4;local rh=lh()+8;local items={}
 for _,e in ipairs(B.state.log or {}) do if TRADEK[e.k] then items[#items+1]=e end end
 local any=#items>0
 for _,e in ipairs(require('PRPGE_PDAHome').ListView(ui,'bankTrades',items,r,y,rh+3,r.y+r.h-2)) do
  do
   local pos=(tonumber(e.a) or 0)>=0;local c=U.KINDCOL[e.k] or P.accent
   Skin.Rounded(ui,r.x+6,y-2,r.w-12,rh,5,{.02,.045,.035},1);ui:drawRect(r.x+6,y,3,rh-4,1,c[1],c[2],c[3])
   line(ui,U.ago(e.h),r.x+14,y+2,r.w*.18,P.muted);line(ui,ticker(tostring(e.x)),r.x+14+r.w*.18,y+2,r.w*.14,gold)
   line(ui,U.logText(e),r.x+14+r.w*.32,y+2,r.w*.42,P.text);right(ui,(pos and '+' or '')..money(e.a),r.x+r.w-14,y+2,r.w*.22,pos and green or red)
   y=y+rh+3
  end
 end
 if not any then centre(ui,T(B,'BankNoTrades','No trades yet.'),r.x+r.w/2,r.y+r.h/2-lh()/2,r.w-20,P.muted) end
end
local function newsTab(B,ui,r)
 local news=B.state.news or {};local y=r.y+4;local rh=lh()+8
 if #news==0 then centre(ui,T(B,'BankNoNews','Quiet markets.'),r.x+r.w/2,r.y+r.h/2-lh()/2,r.w-20,P.muted);return end
 for _,e in ipairs(require('PRPGE_PDAHome').ListView(ui,'bankNews',news,r,y,rh+3,r.y+r.h-2)) do
  local k=tonumber(e.k) or 1
  local nk=k==4 and 'BankNewsCrash' or k==5 and (e.up and 'BankNewsBull' or 'BankNewsBear') or ((e.up and 'BankNewsUp' or 'BankNewsDown')..tostring(math.max(1,math.min(3,k))))
  local txt=F(B,nk,'%s: %s',TC.Business(tostring(e.co)),tostring(e.pct)..'%')
  local col=e.up and green or red
  Skin.Rounded(ui,r.x+6,y-2,r.w-12,rh,5,{.02,.045,.035},1);ui:drawRect(r.x+6,y,3,rh-4,1,col[1],col[2],col[3])
  line(ui,U.ago(e.h),r.x+14,y+2,r.w*.16,P.muted);line(ui,ticker(tostring(e.co)),r.x+14+r.w*.16,y+2,r.w*.12,gold);line(ui,txt,r.x+14+r.w*.28,y+2,r.w*.68,col)
  y=y+rh+3
 end
end
-- the order ticket: BUY / SELL, the kind of order, how many, the price (limit), the summary and a confirm step
local function ticket(B,ui,r,c,mx,my,t)
 local s=B.state;local fee=tonumber(s.fee) or 0;local bal=tonumber(s.bal) or 0;local own=c.own or 0
 local tk=B.tk;if not tk or tk.co~=c.id then tk={co=c.id,side='buy',kind='market',qty=1};B.tk=tk end
 panel(ui,r,tk.side=='buy' and green or red)
 local x0=r.x+12;local w0=r.w-24;local y=r.y+10
 line(ui,T(B,'BankTicket','ORDER TICKET'),x0,y,w0*.6,P.accent);right(ui,ticker(c.id),x0+w0,y,w0*.35,gold);y=y+lh()+8
 -- buy / sell
 local half=math.floor((w0-6)/2);local sh=math.max(34,lh()+18)
 for i,sd in ipairs({{'buy','BankBuy','BUY',green},{'sell','BankSell','SELL',red}}) do
  local rr={x=x0+(i-1)*(half+6),y=y,w=half,h=sh};local on=tk.side==sd[1];local hov=inside(mx,my,rr)
  Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,8,on and dim(sd[4],.55) or hov and dim(sd[4],.2) or {.02,.045,.035},1);ui:drawRectBorder(rr.x,rr.y,rr.w,rr.h,on and 1 or .4,sd[4][1],sd[4][2],sd[4][3])
  centre(ui,T(B,sd[2],sd[3]),rr.x+rr.w/2,rr.y+(rr.h-lh(UIFont.Medium))/2,rr.w-10,on and P.text or sd[4],UIFont.Medium)
  hit(ui,rr,function() if tk.side~=sd[1] then tk.side=sd[1];tk.px=nil;tk.confirm=nil;if tk.kind=='stop' or tk.kind=='take' then tk.kind='market' end end end)
 end
 y=y+sh+8
 -- the kind of order
 local kinds=tk.side=='buy' and {{'market','BankTypeMarket','MARKET'},{'limit','BankTypeLimit','LIMIT'}} or {{'market','BankTypeMarket','MARKET'},{'limit','BankTypeLimit','LIMIT'},{'stop','BankTypeStop','STOP'},{'take','BankTypeTake','TARGET'}}
 local kw=math.floor((w0-(#kinds-1)*4)/#kinds);local kh=lh()+10
 for i,k in ipairs(kinds) do seg(B,ui,{x=x0+(i-1)*(kw+4),y=y,w=kw,h=kh},T(B,k[2],k[3]),tk.kind==k[1],function() tk.kind=k[1];tk.confirm=nil;tk.px=nil end,tk.side=='buy' and green or red,mx,my) end
 y=y+kh+10
 local col=tk.side=='buy' and green or red
 if tk.kind=='stop' or tk.kind=='take' then
  -- stop loss / take profit: a % under / over today's price; the server sells every share when it is reached
  if own<=0 then para(ui,T(B,'BankOwnFirst','Buy shares first to set a stop loss or take profit.'),x0,y,w0,P.muted,UIFont.Small,3);return end
  local isStop=tk.kind=='stop';local list=isStop and {0,5,10,15,20,30,50} or {0,10,20,30,50,100,200}
  local o=c.o;local okey=o and (tostring(o.sp)..'/'..tostring(o.tp)) or '-'
  if B.ordFor~=c.id or B.ordSeen~=okey then B.ordFor=c.id;B.ordSeen=okey;B.stopPick=o and o.sp or 0;B.takePick=o and o.tp or 0 end
  local cur=isStop and B.stopPick or B.takePick;local cc=isStop and red or green
  para(ui,isStop and T(B,'BankStopHint','Sells all your shares if the price falls to it.') or T(B,'BankTakeHint','Sells all your shares if the price rises to it.'),x0,y,w0,P.muted,UIFont.Small,2);y=y+(lh()+2)*2+6
  local bw2=lh()+20;local vr={x=x0,y=y,w=w0,h=lh(UIFont.Medium)+16}
  local function step(d) local i=1;for j,v in ipairs(list) do if v==cur then i=j end end;i=math.max(1,math.min(#list,i+d));if isStop then B.stopPick=list[i] else B.takePick=list[i] end end
  button(ui,{x=vr.x,y=vr.y,w=bw2,h=vr.h},'-',function() step(-1) end,cc,false,false,mx,my);button(ui,{x=vr.x+vr.w-bw2,y=vr.y,w=bw2,h=vr.h},'+',function() step(1) end,cc,false,false,mx,my)
  Skin.Rounded(ui,vr.x+bw2+4,vr.y,vr.w-2*bw2-8,vr.h,6,{.01,.03,.02},1)
  centre(ui,cur>0 and ((isStop and '-' or '+')..cur..'%  >  '..price(c.p*(1+(isStop and -cur or cur)/100))) or T(B,'BankOff','Off'),vr.x+vr.w/2,vr.y+(vr.h-lh(UIFont.Medium))/2,vr.w-2*bw2-16,cur>0 and cc or P.muted,UIFont.Medium)
  y=y+vr.h+10
  local changed=not o and (B.stopPick>0 or B.takePick>0) or (o and ((o.sp or 0)~=B.stopPick or (o.tp or 0)~=B.takePick))
  local lab=(o and B.stopPick==0 and B.takePick==0) and T(B,'BankOrdersClear','REMOVE ORDERS') or T(B,'BankOrdersSet','SET ORDERS')
  button(ui,{x=x0,y=y,w=w0,h=math.max(40,lh()+20)},lab,function() B.Ask('Orders',{co=c.id,stop=B.stopPick,take=B.takePick}) end,amber,not changed,false,mx,my)
  return
 end
 -- how many
 local limit=tk.kind=='limit'
 if limit and not tk.px then tk.px=math.floor(c.p*(tk.side=='buy' and .98 or 1.02)*100+.5)/100 end
 local px=limit and tk.px or c.p
 local maxN=tk.side=='buy' and math.max(0,math.floor(bal/(px*(1+fee)))) or own
 if tk.qty=='max' then tk.n=maxN else tk.n=math.max(0,math.floor(tonumber(tk.qty) or 0)) end
 local n=tk.n;if tk.side=='sell' then n=math.min(n,own) end
 line(ui,T(B,'BankQtyLabel','Quantity'),x0,y,w0*.5,P.muted)
 right(ui,tk.side=='buy' and (T(B,'BankBuyingPower','Buying power')..' '..money(bal)) or F(B,'BankOwned','Your shares: %s',commas(own)),x0+w0,y,w0*.5,P.muted);y=y+lh()+4
 local qh=lh(UIFont.Medium)+14;local bw2=qh
 local function setQ(v) tk.qty=math.max(0,math.floor(v));tk.confirm=nil end
 button(ui,{x=x0,y=y,w=bw2,h=qh},'-',function() setQ((tk.n or 0)-((tk.n or 0)>100 and 10 or 1)) end,col,false,false,mx,my)
 button(ui,{x=x0+w0-bw2,y=y,w=bw2,h=qh},'+',function() setQ((tk.n or 0)+((tk.n or 0)>=100 and 10 or 1)) end,col,false,false,mx,my)
 Skin.Rounded(ui,x0+bw2+4,y,w0-2*bw2-8,qh,6,{.01,.03,.02},1);centre(ui,commas(n),x0+w0/2,y+(qh-lh(UIFont.Medium))/2,w0-2*bw2-16,P.text,UIFont.Medium)
 y=y+qh+6
 local quick={{'1',1},{'10',10},{'100',100},{'25%',.25},{'50%',.5},{T(B,'BankMax','MAX'),'max'}}
 local qw=math.floor((w0-5*4)/6);local qq=lh()+8
 for i,q in ipairs(quick) do
  seg(B,ui,{x=x0+(i-1)*(qw+4),y=y,w=qw,h=qq},q[1],(type(q[2])=='number' and q[2]>=1 and tk.qty==q[2]) or (q[2]=='max' and tk.qty=='max'),function()
   if q[2]=='max' then tk.qty='max' elseif q[2]<1 then setQ(maxN*q[2]) else setQ(q[2]) end;tk.confirm=nil end,col,mx,my)
 end
 y=y+qq+10
 -- the limit price
 if limit then
  line(ui,T(B,'BankLimitPrice','Limit price'),x0,y,w0*.5,P.muted);right(ui,pctText((px-c.p)/c.p)..' '..T(B,'BankVsLast','vs last'),x0+w0,y,w0*.5,P.muted);y=y+lh()+4
  local pw=math.floor((w0-3*4)/4)
  local function setP(v) tk.px=math.max(1,math.floor(v*100+.5)/100);tk.confirm=nil end
  local steps2={{'-1%',-.01,true},{'-0.10',-.1},{'+0.10',.1},{'+1%',.01,true}}   -- {label, step, a share of the price}
  local pr2={x=x0,y=y,w=w0,h=qh}
  Skin.Rounded(ui,pr2.x,pr2.y,pr2.w,pr2.h,6,{.01,.03,.02},1);ui:drawRectBorder(pr2.x,pr2.y,pr2.w,pr2.h,.5,blue[1],blue[2],blue[3]);centre(ui,price(px),x0+w0/2,y+(qh-lh(UIFont.Medium))/2,w0-20,blue,UIFont.Medium)
  y=y+qh+4
  for i,st in ipairs(steps2) do seg(B,ui,{x=x0+(i-1)*(pw+4),y=y,w=pw,h=qq},st[1],false,function() if st[3] then setP(px*(1+st[2])) else setP(px+st[2]) end end,blue,mx,my) end
  y=y+qq+10
 end
 -- the summary
 local gross=px*n;local feeA=math.ceil(gross*fee);local total=tk.side=='buy' and math.ceil(gross+feeA) or math.floor(gross-feeA)
 local after=tk.side=='buy' and (bal-total) or (bal+total)
 local rows={{limit and T(B,'BankLimitPrice','Limit price') or T(B,'BankMarketPx','Market price'),price(px)},{T(B,'BankQty','Shares'),commas(n)},
  {T(B,'BankFeeWord','Fee'),money(feeA)},{tk.side=='buy' and T(B,'BankEstCost','Estimated cost') or T(B,'BankEstGets','Estimated proceeds'),money(total)},
  {T(B,'BankPowerAfter','Balance after'),money(after)}}
 -- short on room: the least needed rows go first (the total, the balance after and the fee stay longest)
 local room=math.floor((r.y+r.h-y-44-28)/(lh()+3))
 if room<#rows then
  local keep={};for _,i in ipairs({4,5,3,1,2}) do if #keep<math.max(1,room) then keep[i]=true;keep[#keep+1]=i end end
  local out={};for i,rw in ipairs(rows) do if keep[i] then rw.i=i;out[#out+1]=rw end end;rows=out
 else for i,rw in ipairs(rows) do rw.i=i end end
 local sr={x=x0,y=y,w=w0,h=#rows*(lh()+3)+10}
 Skin.Rounded(ui,sr.x,sr.y,sr.w,sr.h,8,{.01,.025,.02},1)
 for j,rw in ipairs(rows) do local i=rw.i;local yy=sr.y+5+(j-1)*(lh()+3);line(ui,rw[1],sr.x+10,yy,sr.w*.55,i==4 and P.text or P.muted);right(ui,rw[2],sr.x+sr.w-10,yy,sr.w*.42,i==4 and col or (i==5 and (after>=0 and P.text or red) or P.text)) end
 y=y+sr.h+8
 -- the key: a first click shows what will happen, a second sends it
 local ok=n>0 and (tk.side=='buy' and total<=bal or (tk.side=='sell' and own>0))
 if limit and tk.side=='sell' then ok=n>0 and n<=own end
 local kr={x=x0,y=y,w=w0,h=clamp(r.y+r.h-y-10,40,60)}
 if tk.confirm and t-tk.confirm>4 then tk.confirm=nil end
 local hov=inside(mx,my,kr) and ok
 local base=tk.confirm and gold or col
 Skin.Rounded(ui,kr.x,kr.y,kr.w,kr.h,10,ok and (hov and dim(base,.85) or dim(base,.62)) or P.screen,1);ui:drawRectBorder(kr.x,kr.y,kr.w,kr.h,ok and 1 or .3,base[1],base[2],base[3])
 local act=(tk.side=='buy' and T(B,'BankBuy','BUY') or T(B,'BankSell','SELL'))..' '..commas(n)..' '..ticker(c.id)..(limit and (' @ '..price(px)) or '')
 local lab=not ok and (n<=0 and T(B,'BankEnterAmount','Enter an amount') or T(B,'BankNoFunds','Not enough money in the bank')) or tk.confirm and F(B,'BankConfirmOrder','CONFIRM: %s',act) or (limit and T(B,'BankPlaceLimit','PLACE LIMIT ORDER') or T(B,'BankReview','REVIEW ORDER'))
 centre(ui,lab,kr.x+kr.w/2,kr.y+(kr.h-lh(UIFont.Medium))/2,kr.w-16,ok and {1,1,1} or P.muted,UIFont.Medium)
 if ok then hit(ui,kr,function()
  if not tk.confirm then tk.confirm=U.now();return end
  tk.confirm=nil
  if limit then B.Ask('Limit',{co=c.id,side=tk.side,n=n,px=px})
  elseif tk.side=='buy' then B.Ask('Buy',{co=c.id,n=n}) else B.Ask('Sell',{co=c.id,n=n}) end
 end) end
end
-- key statistics: open, previous close, the day's range, the four months' range, volume, market cap, bid / ask
local function rangeBar(ui,r,lo,hi,v,c)
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,r.h/2,{.03,.06,.05},1)
 local u=hi>lo and clamp((v-lo)/(hi-lo),0,1) or .5;local x=r.x+u*r.w
 ui:drawRect(r.x,r.y+1,u*r.w,r.h-2,.5,c[1],c[2],c[3]);ui:drawRect(x-1,r.y-3,3,r.h+6,1,1,1,1)
end
local function stats(B,ui,r,c,inTab)
 local x0=r.x+12;local w0=r.w-24;local y=r.y+10
 if not inTab then panel(ui,r);line(ui,T(B,'BankStats','KEY STATISTICS'),x0,y,w0,P.accent);y=y+lh()+8 end
 local dd=c.dd or {};local lo4,hi4=c.p,c.p;for i=1,#dd do lo4=math.min(lo4,tonumber((c.ddn or {})[i]) or dd[i]);hi4=math.max(hi4,tonumber((c.ddx or {})[i]) or dd[i]) end
 local dl,dh=math.min(tonumber(c.dl) or c.p,c.p),math.max(tonumber(c.dh) or c.p,c.p)
 local vd=c.vd or {};local sum,k=0,0;for i=math.max(1,#vd-6),#vd do sum=sum+(tonumber(vd[i]) or 0);k=k+1 end;local avgv=k>0 and sum/k or 0
 local sp=spreadOf(c.id)
 local cells={{T(B,'BankOpen','Open'),price(tonumber(c.pc) or c.p)},{T(B,'BankPrevClose','Prev. close'),price(tonumber(c.pc) or c.p)},
  {T(B,'BankBid','Bid'),price(c.p*(1-sp/2))},{T(B,'BankAsk','Ask'),price(c.p*(1+sp/2))},
  {T(B,'BankVolume','Volume'),short(c.vt or 0)},{T(B,'BankAvgVol','Avg. volume'),short(avgv)},
  {T(B,'BankMktCap','Market cap'),'$'..short(c.p*sharesOut(c.id))},{T(B,'BankVolatility','Volatility'),T(B,U.riskOf(c).key,U.riskOf(c).label)}}
 local nc=inTab and 4 or 2;local cw=math.floor((w0-(nc-1)*12)/nc);local ch=lh()*2+8
 for i,cell in ipairs(cells) do
  local cx=x0+((i-1)-math.floor((i-1)/nc)*nc)*(cw+12);local cy=y+math.floor((i-1)/nc)*(ch+2)
  if cy+ch>r.y+r.h-lh()*2-16 then break end
  line(ui,cell[1],cx,cy,cw,P.muted);line(ui,cell[2],cx,cy+lh()+2,cw,i==8 and U.riskOf(c).c or P.text)
 end
 y=y+math.ceil(#cells/nc)*(ch+2)+2
 local bars={{T(B,'BankDayRange',"Day's range"),dl,dh},{T(B,'BankRangeLong','4-month range'),lo4,hi4}}
 local bw=inTab and math.floor((w0-12)/2) or w0
 for i,rb in ipairs(bars) do
  local bx=inTab and (x0+(i-1)*(bw+12)) or x0
  if y+lh()+12>r.y+r.h then break end
  line(ui,rb[1],bx,y,bw*.45,P.muted);right(ui,price(rb[2])..'  -  '..price(rb[3]),bx+bw,y,bw*.55,P.text)
  rangeBar(ui,{x=bx,y=y+lh()+5,w=bw,h=6},rb[2],rb[3],c.p,(c.p>=(tonumber(c.pc) or c.p)) and green or red)
  if not inTab then y=y+lh()+21 end
 end
end
-- the watchlist: every company with its ticker, price (flashing when it moves), change and a small day line
local B_SORTS={{'name','BankSortName','NAME'},{'price','BankSortPrice','PRICE'},{'chg','BankSortChg','CHG'},{'vol','BankSortVol','VOL'}}
local function sorted(B)
 local list={};for _,id in ipairs(BD.CO_ORDER) do local c=co(B,id);if c then list[#list+1]=c end end
 local k=B.msort or 'name';local dir=B.mdir or 1
 if k~='name' then table.sort(list,function(a,b)
  local va,vb2
  if k=='price' then va,vb2=a.p,b.p elseif k=='chg' then va,vb2=chg(a),chg(b) else va,vb2=tonumber(a.vt) or 0,tonumber(b.vt) or 0 end
  if dir>0 then return va>vb2 end;return va<vb2 end) end
 return list
end
local function flashOf(B,c,t)
 B.flash=B.flash or {};local f=B.flash[c.id]
 if not f then f={p=c.p,at=-100};B.flash[c.id]=f end
 if c.p~=f.p then f.up=c.p>f.p;f.p=c.p;f.at=t end
 return clamp(1-(t-f.at)/1.5,0,1),f.up
end
local function watchlist(B,ui,r,mx,my,t)
 panel(ui,r)
 local x0=r.x+10;local w0=r.w-20;local y=r.y+10
 glyph(ui,'Chart',x0,y-2,lh()+4,P.accent);line(ui,T(B,'BankWatchlist','WATCHLIST'),x0+lh()+10,y,w0*.5,P.accent);y=y+lh()+8
 local sw=math.floor((w0-3*3)/4);local sh=lh()+6
 for i,sv in ipairs(B_SORTS) do
  local on=(B.msort or 'name')==sv[1];local lab=T(B,sv[2],sv[3])..(on and sv[1]~='name' and ((B.mdir or 1)>0 and ' v' or ' ^') or '')
  seg(B,ui,{x=x0+(i-1)*(sw+3),y=y,w=sw,h=sh},lab,on,function() if B.msort==sv[1] then B.mdir=-(B.mdir or 1) else B.msort=sv[1];B.mdir=1 end end,P.accent,mx,my)
 end
 y=y+sh+8
 local list=sorted(B);local n=#list
 local foot=lh()*2+30;local rh=clamp(math.floor((r.y+r.h-foot-y-(n-1)*4)/math.max(1,n)),lh()*2,64)
 local Tr=PRPGE_PDATraders
 for _,c in ipairs(list) do
  if y+rh>r.y+r.h-foot+2 then break end
  local rr={x=r.x+6,y=y,w=r.w-12,h=rh};local sel=B.sel==c.id;local hov=inside(mx,my,rr);local fl,up=flashOf(B,c,t)
  Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,7,sel and {.09,.075,.02} or hov and P.button or {.016,.036,.028},1)
  if fl>0 then local fc=up and green or red;Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,7,fc,.16*fl) end
  if sel then ui:drawRect(rr.x,rr.y+4,3,rr.h-8,1,gold[1],gold[2],gold[3]) end
  local isz=rh-10;if Tr and Tr.TraderIcon then Tr.TraderIcon(ui,c.id,rr.x+6,rr.y+5,isz,1) end
  local tx=rr.x+isz+12;local spw=math.min(70,math.floor(rr.w*.22));local tw=rr.w-isz-24-spw
  line(ui,ticker(c.id),tx,rr.y+4,tw*.45,sel and gold or P.text);right(ui,price(c.p),tx+tw,rr.y+4,tw*.55,fl>0 and (up and green or red) or P.text)
  line(ui,TC.Business(c.id),tx,rr.y+6+lh(),tw*.6,P.muted)
  local ch=chg(c);local cs=pctText(ch);local cw2=width(cs)+10
  Skin.Rounded(ui,tx+tw-cw2,rr.y+5+lh(),cw2,lh()+2,4,dim(ch>=0 and green or red,.22),1);right(ui,cs,tx+tw-5,rr.y+6+lh(),cw2,ch>=0 and green or red)
  local hh=c.hh or {};local v={};for i=math.max(1,#hh-24),#hh do v[#v+1]=hh[i] end;v[#v+1]=c.p
  spark(ui,{x=rr.x+rr.w-spw-6,y=rr.y+6,w=spw,h=rh-12},v,ch>=0 and green or red,.08)
  if (c.own or 0)>0 then glyph(ui,'Pin',rr.x+rr.w-spw-22,rr.y+4,12,gold) end
  hit(ui,rr,function() if B.sel~=c.id then B.sel=c.id;B.tk=nil;B.stopPick=0;B.takePick=0 end end)
  y=y+rh+4
 end
 -- your portfolio
 local pr={x=r.x+6,y=r.y+r.h-foot+4,w=r.w-12,h=foot-10}
 Skin.Rounded(ui,pr.x,pr.y,pr.w,pr.h,8,{.05,.04,.01},1);ui:drawRectBorder(pr.x,pr.y,pr.w,pr.h,.5,gold[1],gold[2],gold[3])
 local val,pl,day=0,0,0;local parts={}
 for _,c in ipairs(B.state.co or {}) do local own=c.own or 0;if own>0 then local v=own*c.p;val=val+v;pl=pl+v-(c.cost or 0);day=day+own*(c.p-(tonumber(c.pc) or c.p));parts[#parts+1]={v,c.id} end end
 line(ui,T(B,'BankPortfolio','PORTFOLIO')..'  '..money(val),pr.x+10,pr.y+5,pr.w*.62,gold)
 right(ui,T(B,'BankDayChange','Today')..' '..(day>=0 and '+' or '')..money(day),pr.x+pr.w-10,pr.y+5,pr.w*.36,day>=0 and green or red)
 line(ui,T(B,'BankColPL','P/L')..' '..(pl>=0 and '+' or '')..money(pl)..'  '..pctText(val-pl>0 and pl/(val-pl) or 0),pr.x+10,pr.y+8+lh(),pr.w-20,pl>=0 and green or red)
 local by=pr.y+pr.h-12;local bx=pr.x+10;local bw=pr.w-20;Skin.Rounded(ui,bx,by,bw,6,3,{.03,.06,.05},1)
 local pal={gold,blue,green,violet,amber,red,{.5,.9,.9},{.9,.5,.8}}
 for i,pp in ipairs(parts) do local w=val>0 and bw*pp[1]/val or 0;local cc=pal[1+(i-1)-math.floor((i-1)/#pal)*#pal];if w>=1 then ui:drawRect(bx,by,w,6,.95,cc[1],cc[2],cc[3]);bx=bx+w end end
end
-- the strip on top: the SNX 8 index, the live mark, the next tick, and the tape of every company
local function topStrip(B,ui,r,mx,my,t)
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,{.012,.026,.020},1);ui:drawRectBorder(r.x,r.y,r.w,r.h,.35,P.edge[1],P.edge[2],P.edge[3])
 local ix,ch=M.Index(B);local col=ch>=0 and green or red;local x=r.x+12;local cy=r.y+(r.h-lh())/2
 line(ui,T(B,'BankIndex','SNX 8 INDEX'),x,cy,140,P.muted);x=x+math.min(140,width(T(B,'BankIndex','SNX 8 INDEX')))+10
 local iv=string.format('%.2f',ix);line(ui,iv,x,r.y+(r.h-lh(UIFont.Medium))/2,120,P.text,UIFont.Medium);x=x+width(iv,UIFont.Medium)+8
 x=x+chip(ui,x,r.y+(r.h-lh()-6)/2,pctText(ch),col)+10
 spark(ui,{x=x,y=r.y+6,w=90,h=r.h-12},indexLine(B,48),col,.10);x=x+100
 -- live
 local anim=PDA.Animated();local k=anim and (.5+.5*math.sin(t*5)) or 1
 Skin.Rounded(ui,x,cy+2,10,10,5,{1,.25*k+.15,.2},1);B.Glow(ui,x+5,cy+7,12,red,.35*k)
 line(ui,T(B,'BankLive','LIVE'),x+16,cy,60,red);x=x+16+width(T(B,'BankLive','LIVE'))+10
 local m=gameMinute()
 if m then local left=10-(m-math.floor(m/10)*10);line(ui,F(B,'BankNextTick','next tick in %s min',tostring(left)),x,cy,170,P.muted);x=x+math.min(170,width(F(B,'BankNextTick','next tick in %s min','10')))+14 end
 local upN,dnN=0,0;for _,c in ipairs(B.state.co or {}) do if (chg(c))>=0 then upN=upN+1 else dnN=dnN+1 end end
 local ad=F(B,'BankAdvDec','%s up  %s down',tostring(upN),tostring(dnN));line(ui,ad,x,cy,150,P.muted);x=x+math.min(150,width(ad))+14
 -- the tape: every company scrolling left (only whole items inside the strip are drawn)
 local tx0=x;local tx1=r.x+r.w-10;if tx1-tx0<120 then return end
 ui:drawRect(tx0-6,r.y+6,1,r.h-12,.3,P.edge[1],P.edge[2],P.edge[3])
 local items={};local total=0
 for _,c in ipairs(B.state.co or {}) do local s=ticker(c.id)..' '..price(c.p)..' '..pctText(chg(c));local w=width(s)+26;items[#items+1]={s=s,w=w,up=(chg(c))>=0};total=total+w end
 if total<=0 then return end
 local off=anim and mod(t*40,total) or 0;local xx=tx0-off
 for rep=1,3 do for _,it in ipairs(items) do
  if xx>=tx0 and xx+it.w<=tx1 then line(ui,it.s,xx,cy,it.w-10,it.up and green or red);ui:drawRect(xx+it.w-14,cy+lh()/2-1,3,3,.5,P.muted[1],P.muted[2],P.muted[3]) end
  xx=xx+it.w;if xx>tx1 then break end
 end end
end
function M.Market(B,ui,area,mx,my,t,dt)
 bind(B)
 local s=B.state;local c=co(B,B.sel) or co(B,BD.CO_ORDER[1]);if not c then return end;B.sel=c.id
 local gap=10
 local stripH=lh(UIFont.Medium)+14;topStrip(B,ui,{x=area.x,y=area.y,w=area.w,h=stripH},mx,my,t)
 local y0=area.y+stripH+gap;local H=area.y+area.h-y0
 local wide=area.w>=1080;local statsTab=area.h<760
 local lw=wide and clamp(math.floor(area.w*.22),230,330) or 0;local rw=clamp(math.floor(area.w*.25),270,360)
 local cx0=area.x+lw+(wide and gap or 0);local cw=area.w-lw-rw-gap-(wide and gap or 0)
 if wide then watchlist(B,ui,{x=area.x,y=y0,w=lw,h=H},mx,my,t)
 else
  -- narrow: the companies as a row of keys
  local n=#BD.CO_ORDER;local kw=math.floor((cw-(n-1)*4)/n);local kh=lh()+10
  for i,id in ipairs(BD.CO_ORDER) do local cc=co(B,id);local ch=cc and chg(cc)
   seg(B,ui,{x=cx0+(i-1)*(kw+4),y=y0,w=kw,h=kh},ticker(id),B.sel==id,function() B.sel=id;B.tk=nil end,ch>=0 and green or red,mx,my) end
  y0=y0+kh+6;H=area.y+area.h-y0
 end
 -- the centre: the company, its price, the ranges and the chart, and the tabs under it
 local cr={x=cx0,y=y0,w=cw,h=H};panel(ui,cr)
 local x0=cr.x+12;local w0=cr.w-24;local y=cr.y+10
 local Tr=PRPGE_PDATraders;local isz=lh(UIFont.Medium)+lh()+6;if Tr and Tr.TraderIcon then Tr.TraderIcon(ui,c.id,x0,y,isz,1) end
 local nx=x0+isz+10
 line(ui,TC.Business(c.id),nx,y,w0*.5-isz,P.text,UIFont.Medium)
 local bw=chip(ui,nx,y+lh(UIFont.Medium)+4,ticker(c.id),gold,lh()+4);local rb=U.badge(ui,nx+bw+6,y+lh(UIFont.Medium)+4,c)
 local ms,mc=U.moodOf(c);line(ui,ms,nx+bw+rb+14,y+lh(UIFont.Medium)+6,w0*.25,mc)
 local fl,up=flashOf(B,c,t)
 local pc=tonumber(c.pc) or c.p;local dch=c.p-pc;local dpc=pc>0 and dch/pc or 0
 right(ui,price(c.p),x0+w0,y-2,w0*.4,fl>0 and (up and green or red) or (dch>=0 and green or red),UIFont.Large)
 right(ui,(dch>=0 and '+' or '')..price(dch):gsub('%$%-','-$')..'  ('..pctText(dpc)..')  '..T(B,'BankDayChange','Today'),x0+w0,y+lh(UIFont.Large)+2,w0*.5,dch>=0 and green or red)
 y=y+math.max(isz,lh(UIFont.Large)+lh()+4)+12
 -- ranges, chart type, indicators
 B.mrange=B.mrange or '1D';B.mline=B.mline or false;if B.mma==nil then B.mma=true end;if B.mvol==nil then B.mvol=true end
 local rk=lh()+10;local rws={{'LIVE','BankRangeLIVE','LIVE'},{'1D','BankRange1D','1D'},{'1W','BankRange1W','1W'},{'1M','BankRange1M','1M'},{'4M','BankRange4M','4M'}}
 local rx=x0
 for _,rg in ipairs(rws) do local w=math.max(46,width(T(B,rg[2],rg[3]))+18);seg(B,ui,{x=rx,y=y,w=w,h=rk},T(B,rg[2],rg[3]),B.mrange==rg[1],function() B.mrange=rg[1] end,gold,mx,my);rx=rx+w+4 end
 local opts={{'line',T(B,'BankChartLine','LINE')},{'ma',T(B,'BankIndMA','MA 7/25')},{'vol',T(B,'BankVolShort','Vol')}}
 local ox=x0+w0
 for i=#opts,1,-1 do local o=opts[i];local w=width(o[2])+18;ox=ox-w
  local on=(o[1]=='line' and B.mline) or (o[1]=='ma' and B.mma) or (o[1]=='vol' and B.mvol)
  if ox>rx+8 then seg(B,ui,{x=ox,y=y,w=w,h=rk},o[2],on,function() if o[1]=='line' then B.mline=not B.mline elseif o[1]=='ma' then B.mma=not B.mma else B.mvol=not B.mvol end end,blue,mx,my) end
  ox=ox-4
 end
 y=y+rk+10
 local list=build(c,B.mrange);local first=list[1].o;local last=list[#list].c;local rch=first>0 and (last-first)/first or 0
 local tabsH=clamp(math.floor(cr.h*.30),lh()*6,lh()*12)
 local chR={x=x0,y=y,w=w0,h=cr.y+cr.h-y-tabsH-lh()-26}
 chart(B,ui,chR,list,c,mx,my,{line=B.mline,ma=B.mma,vol=B.mvol})
 -- the tabs under the chart (on a short screen the key statistics are one of them; the ticket takes the whole right)
 local ty=chR.y+chR.h+12;local tabs={{'book','BankTabBook','ORDER BOOK'},{'pos','BankTabPositions','POSITIONS'},{'ord','BankTabOrders','ORDERS'},{'trades','BankTabTrades','TRADES'},{'news','BankTabNews','NEWS'}}
 if statsTab then table.insert(tabs,2,{'stats','BankTabStats','STATS'}) elseif B.mtab=='stats' then B.mtab='book' end
 B.mtab=B.mtab or 'book';local tx=x0
 local nOrd=#(s.lim or {});for _,cc in ipairs(s.co or {}) do if cc.o then if cc.o.stop then nOrd=nOrd+1 end;if cc.o.take then nOrd=nOrd+1 end end end
 for _,tb in ipairs(tabs) do
  local lab=T(B,tb[2],tb[3])..((tb[1]=='ord' and nOrd>0) and (' ('..nOrd..')') or '');local w=width(lab)+22
  seg(B,ui,{x=tx,y=ty,w=w,h=lh()+10},lab,B.mtab==tb[1],function() B.mtab=tb[1] end,gold,mx,my);tx=tx+w+4
 end
 right(ui,B.T('BankRange'..B.mrange,B.mrange)..'  '..pctText(rch),x0+w0,ty+5,math.max(40,x0+w0-tx-10),rch>=0 and green or red)
 local br={x=x0,y=ty+lh()+16,w=w0,h=cr.y+cr.h-(ty+lh()+16)-8}
 Skin.Rounded(ui,br.x,br.y,br.w,br.h,8,{.008,.02,.015},1)
 if B.mtab=='book' then book(B,ui,br,c) elseif B.mtab=='pos' then positionsTab(B,ui,br,mx,my) elseif B.mtab=='ord' then ordersTab(B,ui,br,mx,my)
 elseif B.mtab=='stats' then stats(B,ui,br,c,true) elseif B.mtab=='trades' then tradesTab(B,ui,br) else newsTab(B,ui,br) end
 -- the right: the ticket and the key statistics (or the ticket alone on a short screen)
 local rx0=cr.x+cr.w+gap
 if statsTab then ticket(B,ui,{x=rx0,y=y0,w=rw,h=H},c,mx,my,t)
 else local tkH=clamp(math.floor(H*.60),440,H-lh()*10);ticket(B,ui,{x=rx0,y=y0,w=rw,h=tkH},c,mx,my,t);stats(B,ui,{x=rx0,y=y0+tkH+gap,w=rw,h=H-tkH-gap},c) end
end
----------------------------------------------------------------------------
-- 1.0.10 (user): TRANSFER - bank to bank between survivors (multiplayer). Left: the survivors online with an account
-- (only they can be paid). Middle: SEND or REQUEST, the amount, a message, the fee and a confirm step. Right: the
-- requests waiting for you (pay / decline), the ones you sent (cancel) and your transfers. Everything is asked to the
-- server, which checks the accounts, the money and the fee again.
----------------------------------------------------------------------------
local function initials(s)
 local a,b=tostring(s or '?'):match('^(%S)%S*%s+(%S)');if a then return (a..b):upper() end
 return tostring(s or '?'):sub(1,2):upper()
end
local function avatar(ui,cx,cy,d,s,c)
 Skin.Rounded(ui,cx-d/2,cy-d/2,d,d,d/2,dim(c,.25),1);ui:drawRectBorder(cx-d/2,cy-d/2,d,d,.8,c[1],c[2],c[3])
 centre(ui,initials(s),cx,cy-lh()/2,d-4,c)
end
local function masked(no) no=tostring(no or '');local tail=no:sub(-4);return tail~='' and ('SN-**** '..tail) or '' end
-- the fee of a transfer, the way the server takes it (a share of the amount, at least the minimum)
function M.TransferFee(B,n)
 local s=B.state or {};local pct=tonumber(s.xfee) or 0;local mn=tonumber(s.xmin) or 0
 if n<=0 then return 0 end
 local f=math.ceil(n*pct);if f<mn then f=mn end;return f
end
function M.Transfer(B,ui,area,mx,my,t)
 bind(B)
 local s=B.state;B.xf=B.xf or {mode='send',n=0};local xf=B.xf
 B.Sync(false,5)   -- who is online with an account, new requests
 if not s.mp then
  local r={x=area.x+area.w*.2,y=area.y+area.h*.18,w=area.w*.6,h=area.h*.46};panel(ui,r,gold)
  glyph(ui,'Transfer',r.x+r.w/2-24,r.y+24,48,gold)
  centre(ui,T(B,'BankXferTitle','SURVIVOR.NET TRANSFERS'),r.x+r.w/2,r.y+86,r.w-40,gold,UIFont.Medium)
  para(ui,T(B,'BankXferSoloLong','Transfers work on multiplayer servers: send money from your account to another survivor, or ask them for money. Only survivors online with a bank account are listed.'),r.x+30,r.y+96+lh(UIFont.Medium),r.w-60,P.muted)
  return
 end
 local gap=12;local lw=math.floor(area.w*.27);local cw=math.floor(area.w*.37)
 local L={x=area.x,y=area.y,w=lw,h=area.h};local C={x=L.x+lw+gap,y=area.y,w=cw,h=area.h};local R={x=C.x+cw+gap,y=area.y,w=area.x+area.w-(C.x+cw+gap),h=area.h}
 -- the survivors online with an account (recent ones first)
 panel(ui,L);glyph(ui,'Contract',L.x+12,L.y+12,lh()+4,P.accent);line(ui,T(B,'BankXferPeople','SURVIVORS ONLINE'),L.x+20+lh(),L.y+14,L.w-40,P.accent)
 local list=type(s.payees)=='table' and s.payees or {};local recent={};for i,e in ipairs(type(s.recent)=='table' and s.recent or {}) do recent[e.u]=i end
 local rows={};for _,e in ipairs(list) do rows[#rows+1]=e end
 table.sort(rows,function(a,b) local ra,rb=recent[a.u] or 99,recent[b.u] or 99;if ra~=rb then return ra<rb end;return tostring(a.n)<tostring(b.n) end)
 if xf.to then local still=false;for _,e in ipairs(rows) do if e.u==xf.to then still=true;xf.toName=e.n end end;if not still then xf.to=nil;xf.confirm=nil end end
 local y=L.y+22+lh()*2
 if #rows==0 then para(ui,T(B,'BankXferNobody','No other survivor online has a bank account yet. They appear here once they open one.'),L.x+14,y,L.w-28,P.muted)
 else
  local rh=lh()*2+14
  for i,it in ipairs(require('PRPGE_PDAHome').ListView(ui,'bankPayees',rows,L,y,rh+4,L.y+L.h-8)) do
   local e={item=it};local rr={x=L.x+8,y=y+(i-1)*(rh+4),w=L.w-16,h=rh};local on=xf.to==e.item.u;local hov=inside(mx,my,rr);local c=on and gold or P.accent
   Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,8,on and {.10,.08,.02} or hov and P.button or {.014,.03,.024},1);ui:drawRectBorder(rr.x,rr.y,rr.w,rr.h,on and .9 or .3,c[1],c[2],c[3])
   avatar(ui,rr.x+rh/2+2,rr.y+rh/2,rh-12,e.item.n,c)
   local tx=rr.x+rh+8;line(ui,tostring(e.item.n),tx,rr.y+6,rr.w-rh-24,P.text)
   line(ui,masked(e.item.no),tx,rr.y+8+lh(),rr.w-rh-24,P.muted)
   Skin.Rounded(ui,rr.x+rr.w-14,rr.y+8,7,7,3.5,green,1)   -- online
   if recent[e.item.u] then glyph(ui,'Pin',rr.x+rr.w-30,rr.y+rr.h-22,14,gold) end
   local u0,n0=e.item.u,e.item.n
   hit(ui,rr,function() xf.to=u0;xf.toName=n0;xf.confirm=nil end)
  end
 end
 -- the ticket: SEND or REQUEST, the amount, a message, the summary, the key
 panel(ui,C,gold)
 local x0=C.x+16;local w0=C.w-32;y=C.y+12
 local send=xf.mode~='request';local col=send and green or blue
 local sw=math.floor((w0-6)/2)
 seg(B,ui,{x=x0,y=y,w=sw,h=lh()+14},T(B,'BankXferSend','SEND MONEY'),send,function() xf.mode='send';xf.confirm=nil end,green,mx,my)
 seg(B,ui,{x=x0+sw+6,y=y,w=sw,h=lh()+14},T(B,'BankXferAsk','REQUEST MONEY'),not send,function() xf.mode='request';xf.confirm=nil end,blue,mx,my)
 y=y+lh()+26
 -- who
 local who={x=x0,y=y,w=w0,h=lh()*2+16};Skin.Rounded(ui,who.x,who.y,who.w,who.h,8,{.01,.025,.02},1);ui:drawRectBorder(who.x,who.y,who.w,who.h,.5,col[1],col[2],col[3])
 line(ui,send and T(B,'BankXferTo','To') or T(B,'BankXferFrom','From'),who.x+12,who.y+6,who.w*.3,P.muted)
 if xf.to then avatar(ui,who.x+who.w-who.h/2-6,who.y+who.h/2,who.h-12,xf.toName,col);line(ui,tostring(xf.toName or xf.to),who.x+12,who.y+8+lh(),who.w-who.h-30,P.text,UIFont.Medium)
 else line(ui,T(B,'BankXferPick','Pick a survivor on the left'),who.x+12,who.y+8+lh(),who.w-24,P.muted) end
 y=y+who.h+10
 -- how much (never more than the account can pay with the fee, never over the admin's limit)
 local bal=tonumber(s.bal) or 0;local n=math.max(0,math.floor(tonumber(xf.n) or 0))
 local maxN=0;if send then local lo,hi=0,bal;while lo<hi do local mid=math.floor((lo+hi+1)/2);if mid+M.TransferFee(B,mid)<=bal then lo=mid else hi=mid-1 end end;maxN=lo end
 local lim=tonumber(s.xmax) or 0;if lim>0 and n>lim then n=lim end
 xf.n=n
 line(ui,T(B,'BankXferAmount','Amount'),x0,y,w0*.5,P.muted);if lim>0 then right(ui,F(B,'BankXferLimit','Up to %s per transfer',money(lim)),x0+w0,y,w0*.5,P.muted) end
 y=y+lh()+4
 local qh=lh(UIFont.Large)+16;local function setN(v) xf.n=math.max(0,math.floor(v));xf.confirm=nil end
 button(ui,{x=x0,y=y,w=qh,h=qh},'-',function() setN(n-(n>1000 and 100 or n>100 and 10 or 1)) end,col,false,false,mx,my)
 button(ui,{x=x0+w0-qh,y=y,w=qh,h=qh},'+',function() setN(n+(n>=1000 and 100 or n>=100 and 10 or 1)) end,col,false,false,mx,my)
 Skin.Rounded(ui,x0+qh+4,y,w0-2*qh-8,qh,8,{.01,.03,.02},1);centre(ui,money(n),x0+w0/2,y+(qh-lh(UIFont.Large))/2,w0-2*qh-16,n>0 and col or P.muted,UIFont.Large)
 y=y+qh+6
 local quick={{'+10',10},{'+50',50},{'+100',100},{'+500',500},{'+1K',1000},{'+10K',10000}}
 local qw=math.floor((w0-5*4)/6);local qq=lh()+8
 for i,q in ipairs(quick) do local add=q[2];seg(B,ui,{x=x0+(i-1)*(qw+4),y=y,w=qw,h=qq},q[1],false,function() setN(n+add) end,col,mx,my) end
 y=y+qq+4
 local hw=math.floor((w0-4)/2)
 seg(B,ui,{x=x0,y=y,w=send and hw or w0,h=qq},T(B,'BankXferClear','CLEAR'),false,function() setN(0) end,P.muted,mx,my)
 if send then seg(B,ui,{x=x0+hw+4,y=y,w=hw,h=qq},T(B,'BankXferAll','ALL I CAN'),false,function() setN(lim>0 and math.min(lim,maxN) or maxN) end,col,mx,my) end
 y=y+qq+10
 -- a message (optional)
 line(ui,T(B,'BankXferNote','Message (optional)'),x0,y,w0,P.muted);y=y+lh()+4
 local fh=lh()+12;Skin.Rounded(ui,x0-2,y-2,w0+4,fh+4,6,{.01,.03,.02},1);ui:drawRectBorder(x0-2,y-2,w0+4,fh+4,.5,col[1],col[2],col[3])
 local f=U.field('xferNote',120);U.place(f,ui,{x=x0,y=y,w=w0,h=fh});local note=U.fieldText(f)
 y=y+fh+10
 -- the summary
 local fee=send and M.TransferFee(B,n) or 0;local total=n+fee
 local rows2
 if send then rows2={{T(B,'BankXferAmount','Amount'),money(n)},{T(B,'BankFeeWord','Fee'),money(fee)},{T(B,'BankTotal','Total'),money(total)},{T(B,'BankPowerAfter','Balance after'),money(bal-total)}}
 else rows2={{T(B,'BankXferAmount','Amount'),money(n)},{T(B,'BankXferTheyPay','They pay the fee'),money(M.TransferFee(B,n))}} end
 local room=math.floor((C.y+C.h-y-70)/(lh()+3));while #rows2>math.max(1,room) do table.remove(rows2,1) end
 local sr={x=x0,y=y,w=w0,h=#rows2*(lh()+3)+10};Skin.Rounded(ui,sr.x,sr.y,sr.w,sr.h,8,{.01,.025,.02},1)
 for j,rw in ipairs(rows2) do local yy=sr.y+5+(j-1)*(lh()+3);line(ui,rw[1],sr.x+10,yy,sr.w*.55,P.muted);right(ui,rw[2],sr.x+sr.w-10,yy,sr.w*.42,(send and j==#rows2 and bal-total<0) and red or P.text) end
 y=y+sr.h+8
 -- the key: a first click shows what will happen, a second sends it
 local ok=xf.to~=nil and n>0 and (not send or total<=bal)
 local kr={x=x0,y=y,w=w0,h=clamp(C.y+C.h-y-12,40,60)}
 if xf.confirm and t-xf.confirm>4 then xf.confirm=nil end
 local hov=inside(mx,my,kr) and ok;local base=xf.confirm and gold or col
 Skin.Rounded(ui,kr.x,kr.y,kr.w,kr.h,10,ok and (hov and dim(base,.85) or dim(base,.62)) or P.screen,1);ui:drawRectBorder(kr.x,kr.y,kr.w,kr.h,ok and 1 or .3,base[1],base[2],base[3])
 local act=send and F(B,'BankXferSendTo','SEND %s TO %s',money(n),tostring(xf.toName or '')) or F(B,'BankXferAskFrom','ASK %s FOR %s',tostring(xf.toName or ''),money(n))
 local lab=act
 if not xf.to then lab=T(B,'BankXferPick','Pick a survivor on the left') elseif n<=0 then lab=T(B,'BankEnterAmount','Enter an amount')
 elseif not ok then lab=T(B,'BankNoFunds','Not enough money in the bank') elseif xf.confirm then lab=F(B,'BankConfirmOrder','CONFIRM: %s',act) end
 centre(ui,lab,kr.x+kr.w/2,kr.y+(kr.h-lh(UIFont.Medium))/2,kr.w-16,ok and {1,1,1} or P.muted,UIFont.Medium)
 if ok then hit(ui,kr,function()
  if not xf.confirm then xf.confirm=U.now();return end
  xf.confirm=nil;B.Ask(send and 'Send' or 'Request',{to=xf.to,n=n,note=note})
 end) end
 -- requests for you, your requests, your transfers
 local inc=type(s.req)=='table' and s.req or {};local out=type(s.reqOut)=='table' and s.reqOut or {}
 local h1=math.floor(R.h*.40);local h2=math.floor(R.h*.24)
 local R1={x=R.x,y=R.y,w=R.w,h=h1};local R2={x=R.x,y=R1.y+h1+gap,w=R.w,h=h2};local R3={x=R.x,y=R2.y+h2+gap,w=R.w,h=R.y+R.h-(R2.y+h2+gap)}
 panel(ui,R1,#inc>0 and amber or nil);glyph(ui,'Mail',R1.x+12,R1.y+12,lh()+4,#inc>0 and amber or P.accent)
 line(ui,T(B,'BankXferForYou','REQUESTS FOR YOU')..(#inc>0 and ('  ('..#inc..')') or ''),R1.x+20+lh(),R1.y+14,R1.w-40,#inc>0 and amber or P.accent)
 y=R1.y+22+lh()*2
 if #inc==0 then line(ui,T(B,'BankXferNoReq','Nobody is asking you for money.'),R1.x+14,y,R1.w-28,P.muted) end
 local rh=lh()*2+16
 for i,it in ipairs(require('PRPGE_PDAHome').ListView(ui,'bankReqIn',inc,R1,y,rh+4,R1.y+R1.h-8)) do
  local q=it;local rr={x=R1.x+8,y=y+(i-1)*(rh+4),w=R1.w-16,h=rh}
  Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,8,{.014,.03,.024},1);ui:drawRectBorder(rr.x,rr.y,rr.w,rr.h,.35,amber[1],amber[2],amber[3])
  local bw=math.max(width(T(B,'BankXferPay','PAY')),width(T(B,'BankXferDecline','DECLINE')))+18;local bh=lh()+6
  line(ui,tostring(q.fn or q.from)..'  '..money(q.n),rr.x+10,rr.y+5,rr.w-2*bw-30,P.text)
  line(ui,((q.note and q.note~='') and ('"'..q.note..'"  ') or '')..U.ago(q.h),rr.x+10,rr.y+8+lh(),rr.w-2*bw-30,P.muted)
  local need=(tonumber(q.n) or 0)+M.TransferFee(B,tonumber(q.n) or 0);local rid=q.id
  button(ui,{x=rr.x+rr.w-2*bw-12,y=rr.y+(rh-bh)/2,w=bw,h=bh},T(B,'BankXferPay','PAY'),function() B.Ask('PayReq',{rid=rid}) end,green,need>bal,false,mx,my)
  button(ui,{x=rr.x+rr.w-bw-6,y=rr.y+(rh-bh)/2,w=bw,h=bh},T(B,'BankXferDecline','DECLINE'),function() B.Ask('Decline',{rid=rid}) end,red,false,false,mx,my)
 end
 panel(ui,R2);glyph(ui,'Timer',R2.x+12,R2.y+12,lh()+4,P.accent);line(ui,T(B,'BankXferSent','YOUR REQUESTS'),R2.x+20+lh(),R2.y+14,R2.w-40,P.accent)
 y=R2.y+22+lh()*2
 if #out==0 then line(ui,T(B,'BankXferNoSent','You are not waiting for any money.'),R2.x+14,y,R2.w-28,P.muted) end
 local rh2=lh()+12
 for i,it in ipairs(require('PRPGE_PDAHome').ListView(ui,'bankReqOut',out,R2,y,rh2+3,R2.y+R2.h-6)) do
  local q=it;local rr={x=R2.x+8,y=y+(i-1)*(rh2+3),w=R2.w-16,h=rh2};local bw=width(T(B,'BankXferCancel','CANCEL'))+18;local rid,to=q.id,q.to
  line(ui,tostring(q.tn or q.to)..'  '..money(q.n)..'  '..U.ago(q.h),rr.x+6,rr.y+(rh2-lh())/2,rr.w-bw-20,P.text)
  button(ui,{x=rr.x+rr.w-bw,y=rr.y+2,w=bw,h=rh2-4},T(B,'BankXferCancel','CANCEL'),function() B.Ask('Unrequest',{rid=rid,to=to}) end,amber,false,false,mx,my)
 end
 panel(ui,R3);glyph(ui,'Transfer',R3.x+12,R3.y+12,lh()+4,P.accent);line(ui,T(B,'BankXferHistory','YOUR TRANSFERS'),R3.x+20+lh(),R3.y+14,R3.w-40,P.accent)
 local items={};for _,e in ipairs(s.log or {}) do if e.k=='tin' or e.k=='tout' then items[#items+1]=e end end
 y=R3.y+22+lh()*2
 if #items==0 then line(ui,T(B,'BankXferNone','No transfers yet.'),R3.x+14,y,R3.w-28,P.muted) end
 for i,it in ipairs(require('PRPGE_PDAHome').ListView(ui,'bankXfers',items,R3,y,lh()+7,R3.y+R3.h-4)) do
  local q=it;local a=tonumber(q.a) or 0;local e={y=y+(i-1)*(lh()+7)}
  glyph(ui,'Transfer',R3.x+12,e.y+1,lh(),a>=0 and green or amber)
  line(ui,U.logText(q)..'  '..U.ago(q.h),R3.x+18+lh(),e.y,R3.w-lh()-130,P.text)
  right(ui,(a>=0 and '+' or '')..money(a),R3.x+R3.w-12,e.y,110,a>=0 and green or amber)
 end
end
return M
