-- Survivor PDA 1.0.12 (user): Bank > PAWN > MARKETPLACE - survivors sell their own items to each other (open with the
-- pawn shop, all weekend). Laid out like a real market: a search bar, category chips and sorting over a table of
-- listings (item, condition, forge level, seller, price); a click opens the item's card on the right with its EXACT values
-- (condition as numbers, forge level and bonuses, every weapon / clothing / bag stat, uses, freshness, weight) - the
-- server lists an item only when the copy made for its buyer has the same values. BUY, or MAKE AN OFFER with a keypad
-- (typed numbers work too): the money is held until the seller answers. MY LISTINGS (at most 5): the offers of each with
-- ACCEPT / REFUSE, TAKE BACK. SELL AN ITEM: the inventory as a table (search, categories), the item's card, the price
-- (keypad or typed), the listing fee by weight. The server decides (server/PRPGE_PawnMarket.lua). Its mails (sys
-- 'PawnMarket') are written here too, and an offer's mail carries ACCEPT / REFUSE.
if isServer and isServer() and not (isClient and isClient()) then return {} end
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local TC=require 'PRPGE_TradersClient'
local B=require 'PRPGE_PDABank'
local M=require 'PRPGE_PawnMarketData'
local D=require 'PRPGE_PlayerTradeData'
local U=B.U;local P=PDA.P
local gold,red,green,amber=U.gold,U.red,U.green,U.amber
local line,right,centre,glyph,hit,inside,width,lh,money,clamp,now,sound=U.line,U.right,U.centre,U.glyph,U.hit,U.inside,U.width,U.lh,U.money,U.clamp,U.now,U.sound
local function T(k,fb) return TC.T and TC.T(k,fb) or fb end
local function sub(s,k,v) local i,j=string.find(s,'['..k..']',1,true);if i then return s:sub(1,i-1)..tostring(v)..s:sub(j+1) end;return s end
local okF,FD=pcall(require,'PRPGE_ForgeData');if not okF or type(FD)~='table' then FD=nil end
local K={mode='browse',page=1,sel=nil,lsel=nil,offering=false,cat='all',sort='new',items=nil,itemsAt=-10,busy=nil,card=nil}
local function st() return B.state and type(B.state.market)=='table' and B.state.market or {list={},max=M.MAX} end
local function player() return getSpecificPlayer and getSpecificPlayer(0) or nil end
local function digits(s) s=tostring(s or ''):gsub('[^0-9]','');local n=tonumber(s);if not n then return nil end;return math.floor(n) end
local CATCOL={weapons={1,.55,.40},clothing={.75,.60,1},food={.55,.90,.45},medical={1,.45,.50},tools={.95,.80,.35},ammo={.85,.75,.55},materials={.65,.75,.80},bags={.85,.65,.45},other={.70,.70,.75}}
-- the name a listing shows: the seller's own name for it, else the item's name in the reader's language
function K.Name(d) if type(d)~='table' then return '?' end;if d.name and d.name~='' then return d.name end;return TC.ItemName and TC.ItemName(d.t) or tostring(d.t) end
local function tag(d) if FD and d and d.f and d.f>0 then return FD.Tag(d.f),FD.Color(d.f) end end
-- the name with its forge level, once (a forged weapon's own name already ends with it)
function K.Full(d,tg) local n=K.Name(d);if tg and not string.find(n,tg,1,true) then n=n..'  '..tg end;return n end
local function catName(c) return T('MK_cat_'..tostring(c),tostring(c)) end
local function num(v) v=tonumber(v);if not v then return '-' end;if math.abs(v-math.floor(v))<.001 then return tostring(math.floor(v)) end;return string.format('%.2f',v) end
local function ask(cmd,args) K.busy=now();sound('Key');B.Ask(cmd,args) end
K.Ask=ask
----------------------------------------------------------------------------
-- small pieces: a chip, a condition bar, the keypad
----------------------------------------------------------------------------
local function chip(ui,r,label,on,fn,mx,my,c)
 c=c or gold
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,r.h/2,on and {c[1]*.25,c[2]*.25,c[3]*.25} or inside(mx,my,r) and P.button or P.screen,1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,on and .95 or .35,c[1],c[2],c[3])
 centre(ui,label,r.x+r.w/2,r.y+(r.h-lh())/2,r.w-8,on and c or P.accent)
 hit(ui,r,fn)
end
local function condBar(ui,x,y,w,h,pct)
 pct=tonumber(pct);Skin.Rounded(ui,x,y,w,h,h/2,{.06,.06,.08},1)
 if not pct then return end
 local f=clamp(pct/100,0,1);local c=f>.6 and green or f>.3 and amber or red
 if f>0 then Skin.Rounded(ui,x,y,math.max(h,w*f),h,h/2,c,1) end
end
-- the keypad of an amount (the bank's way): digits, 00 / 000, back, clear, +100 / +1000; the field above takes typing too
-- the room the keypad needs: the field and four rows of keys a line high at least
function K.PadH() return (lh(UIFont.Medium)+14)+4*(lh(UIFont.Medium)+10)+25 end
function K.Pad(ui,r,fieldId,mx,my)
 local f=U.field(fieldId,9);local fh=lh(UIFont.Medium)+14
 U.place(f,ui,{x=r.x,y=r.y,w=r.w,h=fh})
 local s=tostring(U.fieldText(f) or ''):gsub('[^0-9]','')
 local rows={{'7','8','9','<'},{'4','5','6','C'},{'1','2','3','00'},{'0','000','+100','+1000'}}
 local gap=5;local kh=math.floor((r.h-fh-gap*5)/4);local kw=math.floor((r.w-gap*3)/4)
 for i,row in ipairs(rows) do for j,k in ipairs(row) do
  local kr={x=r.x+(j-1)*(kw+gap),y=r.y+fh+gap+(i-1)*(kh+gap),w=kw,h=kh};local c=(k=='<' or k=='C') and amber or (k:sub(1,1)=='+') and green or gold
  Skin.Rounded(ui,kr.x,kr.y,kr.w,kr.h,6,inside(mx,my,kr) and P.button or {.04,.045,.06},1);ui:drawRectBorder(kr.x,kr.y,kr.w,kr.h,.45,c[1],c[2],c[3])
  centre(ui,k,kr.x+kr.w/2,kr.y+(kr.h-lh(UIFont.Medium))/2,kr.w-4,c,UIFont.Medium)
  hit(ui,kr,function()
   local v=s
   if k=='<' then v=v:sub(1,-2) elseif k=='C' then v=''
   elseif k:sub(1,1)=='+' then v=tostring((tonumber(v) or 0)+tonumber(k:sub(2)))
   else v=v..k end
   v=v:gsub('^0+','');if #v>7 then v=v:sub(1,7) end
   U.setFieldText(f,v);sound('Tap')
  end)
 end end
 return digits(s)
end
----------------------------------------------------------------------------
-- the item's card: name, forge level, condition (exact), its stats, bonuses
----------------------------------------------------------------------------
local STATROWS={
 weapons={{'dmin','MK_s_dmg'},{'crit','MK_s_crit'},{'critx','MK_s_critx'},{'range','MK_s_range'},{'speed','MK_s_speed'},{'hits','MK_s_hits'},{'mag','MK_s_mag'},{'hit','MK_s_hit'},{'recoil','MK_s_recoil'},{'reload','MK_s_reload'},{'aim','MK_s_aim'}},
 clothing={{'bite','MK_s_bite'},{'scratch','MK_s_scratch'},{'bullet','MK_s_bullet'},{'ins','MK_s_ins'},{'wind','MK_s_wind'},{'water','MK_s_water'},{'run','MK_s_run'},{'combat','MK_s_combat'},{'holes','MK_s_holes'},{'blood','MK_s_blood'},{'dirt','MK_s_dirt'},{'wet','MK_s_wet'}},
 bags={{'cap','MK_s_cap'},{'wr','MK_s_wr'}},
}
local STATFB={MK_s_dmg='Damage',MK_s_crit='Critical chance',MK_s_critx='Critical damage',MK_s_range='Reach',MK_s_speed='Swing speed',MK_s_hits='Targets per swing',MK_s_mag='Magazine',MK_s_hit='Hit chance',
 MK_s_recoil='Recoil delay',MK_s_reload='Reload time',MK_s_aim='Aiming time',MK_s_bite='Bite protection',MK_s_scratch='Scratch protection',MK_s_bullet='Bullet protection',MK_s_ins='Insulation',
 MK_s_wind='Wind resistance',MK_s_water='Water resistance',MK_s_run='Run speed',MK_s_combat='Combat speed',MK_s_holes='Holes',MK_s_blood='Blood',MK_s_dirt='Dirt',MK_s_wet='Wetness',MK_s_cap='Capacity',MK_s_wr='Weight reduction'}
local function statLines(d)
 local out={};local s=d.st or {}
 for _,e in ipairs(STATROWS[d.cat] or {}) do
  local v=s[e[1]]
  if e[1]=='dmin' then if s.dmin or s.dmax then out[#out+1]={T(e[2],STATFB[e[2]]),num(s.dmin)..' - '..num(s.dmax)} end
  elseif v~=nil and not ((e[1]=='holes' or e[1]=='blood' or e[1]=='dirt' or e[1]=='wet') and v==0) then out[#out+1]={T(e[2],STATFB[e[2]]),num(v)} end
 end
 if d.u then out[#out+1]={T('MK_s_uses','Uses left'),d.u..'%'} end
 if d.am then out[#out+1]={T('MK_s_ammo','Loaded'),tostring(d.am)} end
 if d.wp then out[#out+1]={T('MK_s_parts','Attachments'),tostring(d.wp)} end
 if d.fresh then out[#out+1]={T('MK_s_fresh','Freshness'),T('MK_fresh_'..d.fresh,d.fresh)} end
 if d.rep then out[#out+1]={T('MK_s_rep','Times repaired'),tostring(d.rep)} end
 if d.w then out[#out+1]={T('MK_s_weight','Weight'),num(d.w)} end
 return out
end
function K.Card(ui,r,d,seller)
 local x0,w0=r.x+12,r.w-24;local y=r.y+10
 local is=math.floor(math.min(84,r.w*.24,math.max(28,r.h-24)));local tg,tc=tag(d);local cc=CATCOL[d.cat] or gold
 Skin.Rounded(ui,x0,y,is,is,8,{.03,.035,.05},1);ui:drawRectBorder(x0,y,is,is,.6,(tc or cc)[1],(tc or cc)[2],(tc or cc)[3])
 if not U.item(ui,d.t,x0+6,y+6,is-12) then glyph(ui,'Parcel',x0+6,y+6,is-12,cc) end
 local tx=x0+is+12;local tw=w0-is-12
 line(ui,K.Name(d),tx,y+2,tw,tc or P.text,UIFont.Medium)
 local ly=y+lh(UIFont.Medium)+6
 if tg then line(ui,T('MK_forged','FORGED')..'  '..tg,tx,ly,tw,tc);ly=ly+lh()+3 end
 line(ui,catName(d.cat or 'other'),tx,ly,tw,cc);ly=ly+lh()+3
 if seller then line(ui,sub(T('MK_seller','Seller: [NAME]'),'NAME',seller),tx,ly,tw,P.muted) end
 y=y+is+10
 -- the condition, as the numbers the item has
 if d.cv and d.cm and y+lh()+16<=r.y+r.h then
  line(ui,sub(sub(T('MK_condv','Condition [V] / [M]'),'V',num(d.cv)),'M',num(d.cm)),x0,y,w0*.6,P.text);right(ui,(d.c or 0)..'%',x0+w0,y,w0*.3,P.muted)
  y=y+lh()+3;condBar(ui,x0,y,w0,8,d.c);y=y+14
 end
 -- its stats, two columns
 local ls=statLines(d);local cw=math.floor((w0-12)/2);local rowH=lh()+5
 for i,e in ipairs(ls) do
  if y+rowH>r.y+r.h-4 then break end
  local col=(i-1)-math.floor((i-1)/2)*2;local cx=x0+col*(cw+12)
  line(ui,e[1],cx,y,cw*.62,P.muted);right(ui,e[2],cx+cw,y,cw*.38,P.text)
  if col==1 or i==#ls then y=y+rowH end
 end
 -- its forge bonuses (weapons now; forged clothing's bonuses will join here)
 if FD and type(d.pk)=='table' and y+lh()*2<r.y+r.h then
  y=y+4;line(ui,T('MK_s_bonus','BONUSES'),x0,y,w0,tc or gold);y=y+lh()+3
  for _,m in ipairs(FD.PERK_AT or {5,7,10}) do local k=d.pk[tostring(m)]
   if k and y+lh()<r.y+r.h then local txt=FD.Tag(m)..'  '..T('FG_perk_'..k,k);local ok,v=pcall(FD.PerkText,k,FD.PerkStep and FD.PerkStep(m) or 1)
    line(ui,txt,x0,y,w0*.65,P.text);if ok and v then right(ui,tostring(v),x0+w0,y,w0*.33,green) end;y=y+lh()+3 end
  end
 end
 return y
end
----------------------------------------------------------------------------
-- the table: a header row, rows, pages
----------------------------------------------------------------------------
local COLS={{'MK_col_item','ITEM',.44},{'MK_col_cond','CONDITION',.18},{'MK_col_forge','FORGE',.09},{'MK_col_seller','SELLER',.15},{'MK_col_price','PRICE',.14}}
local function header(ui,r,cols)
 local x=r.x+8
 for _,c in ipairs(cols) do local w=r.w*c[3];line(ui,T(c[1],c[2]),x,r.y+4,w-6,P.muted);x=x+w end
 ui:drawRect(r.x+6,r.y+lh()+8,r.w-12,1,.4,gold[1],gold[2],gold[3])
 return r.y+lh()+12
end
local function pager(ui,r,total,mx,my)
 if total<=1 then return end
 local kh=lh()+10;local kw=kh*2;local by=r.y+r.h-kh-6
 U.button(ui,{x=r.x+10,y=by,w=kw,h=kh},'<',function() K.page=K.page-1;sound('Tap') end,gold,K.page<=1,false,mx,my)
 U.button(ui,{x=r.x+r.w-10-kw,y=by,w=kw,h=kh},'>',function() K.page=K.page+1;sound('Tap') end,gold,K.page>=total,false,mx,my)
 centre(ui,sub(sub(T('PW_page','Page [P] / [N]'),'P',K.page),'N',total),r.x+r.w/2,by+5,r.w-kw*2-40,P.muted)
end
local function rowsOf(ui,r,list,draw,mx,my)
 local y=header(ui,r,list.cols);local rh=lh()*2+12;local per=math.max(1,math.floor((r.y+r.h-y-(lh()+20))/(rh+4)))
 local np=math.max(1,math.ceil(#list/per));K.page=clamp(K.page,1,np)
 if #list==0 then U.para(ui,list.empty,r.x+14,y+8,r.w-28,P.muted) end
 for i=(K.page-1)*per+1,math.min(#list,K.page*per) do draw(list[i],{x=r.x+6,y=y,w=r.w-12,h=rh});y=y+rh+4 end
 pager(ui,r,np,mx,my)
end
-- the search field and the category chips (and the sort chips)
local function toolbar(ui,r,mx,my,sorts)
 local y=r.y;local fh=lh()+12
 line(ui,T('MK_search','SEARCH'),r.x+4,y+6,120,P.muted)
 local sx=r.x+math.min(120,width(T('MK_search','SEARCH'))+14);local sw=math.floor(r.w*.34)
 local f=U.field('mkSearch',30);U.place(f,ui,{x=sx,y=y,w=sw,h=fh})
 local q=string.lower(tostring(U.fieldText(f) or ''))
 if sorts then
  local x=r.x+r.w
  for i=#sorts,1,-1 do local s=sorts[i];local lab=T(s[2],s[3]);local w=math.floor(width(lab)+26);x=x-w;local id=s[1]
   chip(ui,{x=x,y=y,w=w,h=fh},lab,K.sort==id,function() if K.sort~=id then K.sort=id;K.page=1;sound('Tap') end end,mx,my);x=x-6 end
 end
 y=y+fh+8
 local x=r.x;local ch=lh()+10
 for _,c in ipairs({'all','weapons','clothing','food','medical','tools','ammo','materials','bags','other'}) do
  local lab=catName(c);local w=math.floor(width(lab)+24)
  if x+w>r.x+r.w then x=r.x;y=y+ch+6 end
  local id=c;chip(ui,{x=x,y=y,w=w,h=ch},lab,K.cat==id,function() if K.cat~=id then K.cat=id;K.page=1;sound('Tap') end end,mx,my,CATCOL[c] or gold)
  x=x+w+6
 end
 return y+ch+8,q
end
local function match(d,q) if K.cat~='all' and (d.cat or 'other')~=K.cat then return false end;if q~='' and not string.find(string.lower(K.Name(d)),q,1,true) then return false end;return true end
----------------------------------------------------------------------------
-- MARKET: every listing; BUY / MAKE AN OFFER / WITHDRAW
----------------------------------------------------------------------------
local function market(ui,r,mx,my)
 local y,q=toolbar(ui,r,mx,my,{{'new','MK_sort_new','NEWEST'},{'lo','MK_sort_lo','CHEAPEST'},{'hi','MK_sort_hi','DEAREST'},{'forge','MK_sort_forge','FORGE LEVEL'}})
 local s=st();local list={cols=COLS,empty=T('MK_nofound','Nothing matches. Try another search or category.')}
 for _,e in ipairs(s.list or {}) do if match(e.d or {},q) then list[#list+1]=e end end
 if K.sort=='lo' then table.sort(list,function(a,b) return a.p<b.p end) elseif K.sort=='hi' then table.sort(list,function(a,b) return a.p>b.p end)
 elseif K.sort=='forge' then table.sort(list,function(a,b) local fa,fb=(a.d and a.d.f) or 0,(b.d and b.d.f) or 0;if fa~=fb then return fa>fb end;return a.p>b.p end) end
 local lw=math.floor(r.w*.60);local L={x=r.x,y=y,w=lw,h=r.y+r.h-y};local R={x=r.x+lw+10,y=y,w=r.w-lw-10,h=r.y+r.h-y}
 PDA.Panel(ui,L.x,L.y,L.w,L.h,gold)
 local selE=nil;for _,e in ipairs(s.list or {}) do if e.id==K.lsel then selE=e end end
 rowsOf(ui,L,list,function(e,rr)
  local on=e.id==K.lsel;local d=e.d or {};local tg,tc=tag(d);local cc=CATCOL[d.cat] or gold
  Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,6,on and P.buttonHover or inside(mx,my,rr) and P.button or P.screen,1)
  ui:drawRect(rr.x+1,rr.y+4,3,rr.h-8,1,cc[1],cc[2],cc[3]);if on then ui:drawRectBorder(rr.x,rr.y,rr.w,rr.h,.9,gold[1],gold[2],gold[3]) end
  local is=rr.h-10;if not U.item(ui,d.t,rr.x+10,rr.y+5,is) then glyph(ui,'Parcel',rr.x+10,rr.y+5,is,cc) end
  local x=rr.x+8;local c1=rr.w*COLS[1][3];local nx=rr.x+is+18
  line(ui,K.Full(d,tg),nx,rr.y+5,c1-(nx-rr.x)-4,tc or P.text)
  line(ui,catName(d.cat or 'other')..(e.mine and ('   '..T('MK_yours','your listing')) or '')..(e.no and e.no>0 and ('   '..sub(T('MK_offers_n','[N] offers'),'N',e.no)) or ''),nx,rr.y+9+lh(),c1-(nx-rr.x)-4,e.mine and green or P.muted)
  x=x+c1
  local c2=rr.w*COLS[2][3];if d.c then condBar(ui,x,rr.y+rr.h/2-3,c2*.55,7,d.c);line(ui,d.c..'%',x+c2*.6,rr.y+(rr.h-lh())/2,c2*.4,P.text) else line(ui,'-',x,rr.y+(rr.h-lh())/2,c2,P.muted) end
  x=x+c2;local c3=rr.w*COLS[3][3];line(ui,tg or '-',x,rr.y+(rr.h-lh())/2,c3,tc or P.muted)
  x=x+c3;local c4=rr.w*COLS[4][3];line(ui,tostring(e.s or '?'),x,rr.y+(rr.h-lh())/2,c4-6,P.accent)
  x=x+c4;right(ui,money(e.p),rr.x+rr.w-10,rr.y+5,rr.w*COLS[5][3],gold,UIFont.Medium)
  if e.my then right(ui,sub(T('MK_your_offer','your offer [P]'),'P',money(e.my)),rr.x+rr.w-10,rr.y+9+lh(),rr.w*COLS[5][3]+40,amber) end
  local id=e.id;hit(ui,rr,function() if K.lsel~=id then K.lsel=id;K.offering=false;U.setFieldText(U.field('mkOffer',9),'');sound('Tap') end end)
 end,mx,my)
 -- the card and what can be done
 PDA.Panel(ui,R.x,R.y,R.w,R.h,gold)
 if not selE then U.para(ui,T('MK_pick_listing','Pick a listing to see the item: its condition, forge level and every value it has. You get it exactly like this.'),R.x+14,R.y+14,R.w-28,P.muted);return end
 local bal=tonumber(B.state and B.state.bal) or 0;local x0,w0=R.x+12,R.w-24
 local actH=K.offering and math.floor(math.min(R.h*.78,lh()+6+K.PadH()+lh()+16+22)) or math.floor(lh(UIFont.Large)+lh()*2+64)
 K.Card(ui,{x=R.x,y=R.y,w=R.w,h=R.h-actH},selE.d or {},selE.mine and T('MK_yours','your listing') or selE.s)
 local ay=R.y+R.h-actH;ui:drawRect(R.x+8,ay,R.w-16,1,.35,gold[1],gold[2],gold[3]);ay=ay+8
 if selE.mine then
  line(ui,T('MK_price_is','PRICE'),x0,ay,w0*.4,P.muted);right(ui,money(selE.p),x0+w0,ay-4,w0*.6,gold,UIFont.Large);ay=ay+lh(UIFont.Large)+8
  U.button(ui,{x=x0,y=ay,w=w0,h=lh()+14},T('MK_to_mine','SEE IT IN MY LISTINGS'),function() K.mode='mine';K.page=1;sound('Tap') end,gold,false,false,mx,my);return
 end
 if not K.offering then
  line(ui,T('MK_price_is','PRICE'),x0,ay,w0*.4,P.muted);right(ui,money(selE.p),x0+w0,ay-4,w0*.6,gold,UIFont.Large);ay=ay+lh(UIFont.Large)+8
  local half=math.floor((w0-8)/2);local kh=math.max(lh()+18,math.floor(R.y+R.h-ay-12))
  U.button(ui,{x=x0,y=ay,w=half,h=kh},T('MK_buy','BUY')..'  '..money(selE.p),function() ask('MkBuy',{id=selE.id}) end,green,bal<selE.p or K.busy~=nil,false,mx,my)
  if selE.my then U.button(ui,{x=x0+half+8,y=ay,w=half,h=kh},T('MK_withdraw','WITHDRAW')..'  '..money(selE.my),function() ask('MkWithdraw',{id=selE.id}) end,amber,K.busy~=nil,false,mx,my)
  else U.button(ui,{x=x0+half+8,y=ay,w=half,h=kh},T('MK_make_offer','MAKE AN OFFER'),function() K.offering=true;U.setFieldText(U.field('mkOffer',9),'');sound('Tap') end,gold,K.busy~=nil,false,mx,my) end
 else
  line(ui,sub(T('MK_offer_under','Your offer (under [P])'),'P',money(selE.p)),x0,ay,w0,gold);ay=ay+lh()+6
  local sh=lh()+16;local pr={x=x0,y=ay,w=w0,h=R.y+R.h-ay-sh-18}
  local amt=K.Pad(ui,pr,'mkOffer',mx,my)
  local can=amt and amt>0 and amt<selE.p and amt<=bal and not K.busy
  local half=math.floor((w0-8)/2);local by=R.y+R.h-sh-10
  U.button(ui,{x=x0,y=by,w=half,h=sh},T('MK_send','SEND')..(amt and ('  '..money(amt)) or ''),function() ask('MkOffer',{id=selE.id,price=amt});K.offering=false end,gold,not can,false,mx,my)
  U.button(ui,{x=x0+half+8,y=by,w=half,h=sh},T('MK_cancel','CANCEL'),function() K.offering=false;sound('Tap') end,red,false,false,mx,my)
 end
end
----------------------------------------------------------------------------
-- MY LISTINGS: each listing, its offers with ACCEPT / REFUSE, TAKE BACK
----------------------------------------------------------------------------
local function mine(ui,r,mx,my,open)
 local s=st();local list={cols={{'MK_col_item','ITEM',.50},{'MK_col_cond','CONDITION',.20},{'MK_col_offers','OFFERS',.14},{'MK_col_price','PRICE',.16}},
  empty=T('MK_mine_empty','You have no listings. SELL AN ITEM puts one of your items on the marketplace.')}
 for _,e in ipairs(s.list or {}) do if e.mine then list[#list+1]=e end end
 local lw=math.floor(r.w*.56);local L={x=r.x,y=r.y,w=lw,h=r.h};local R={x=r.x+lw+10,y=r.y,w=r.w-lw-10,h=r.h}
 PDA.Panel(ui,L.x,L.y,L.w,L.h,gold)
 local selE=nil;for _,e in ipairs(list) do if e.id==K.lsel then selE=e end end
 if not selE and list[1] then selE=list[1];K.lsel=selE.id end
 rowsOf(ui,L,list,function(e,rr)
  local on=selE and e.id==selE.id;local d=e.d or {};local tg,tc=tag(d)
  Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,6,on and P.buttonHover or inside(mx,my,rr) and P.button or P.screen,1)
  if on then ui:drawRectBorder(rr.x,rr.y,rr.w,rr.h,.9,gold[1],gold[2],gold[3]) end
  local is=rr.h-10;if not U.item(ui,d.t,rr.x+8,rr.y+5,is) then glyph(ui,'Parcel',rr.x+8,rr.y+5,is,gold) end
  local c1=rr.w*.50;local nx=rr.x+is+16
  line(ui,K.Full(d,tg),nx,rr.y+5,c1-(nx-rr.x),tc or P.text);line(ui,catName(d.cat or 'other'),nx,rr.y+9+lh(),c1-(nx-rr.x),P.muted)
  local x=rr.x+8+c1;local c2=rr.w*.20;if d.c then condBar(ui,x,rr.y+rr.h/2-3,c2*.55,7,d.c);line(ui,d.c..'%',x+c2*.6,rr.y+(rr.h-lh())/2,c2*.4,P.text) end
  x=x+c2;line(ui,tostring(e.no or 0),x,rr.y+(rr.h-lh())/2,rr.w*.14,(e.no or 0)>0 and amber or P.muted)
  right(ui,money(e.p),rr.x+rr.w-10,rr.y+(rr.h-lh(UIFont.Medium))/2,rr.w*.16,gold,UIFont.Medium)
  local id=e.id;hit(ui,rr,function() K.lsel=id;sound('Tap') end)
 end,mx,my)
 PDA.Panel(ui,R.x,R.y,R.w,R.h,gold)
 if not selE then return end
 local x0,w0=R.x+12,R.w-24
 local oh=lh()+14;local offers=selE.o or {}
 local actH=math.floor(math.min(R.h*.5,lh()*2+30+(math.max(1,#offers))*(oh+4)+oh+12))
 K.Card(ui,{x=R.x,y=R.y,w=R.w,h=R.h-actH},selE.d or {},nil)
 local y=R.y+R.h-actH;ui:drawRect(R.x+8,y,R.w-16,1,.35,gold[1],gold[2],gold[3]);y=y+8
 line(ui,T('MK_offers','OFFERS'),x0,y,w0*.5,gold);right(ui,money(selE.p),x0+w0,y,w0*.5,gold);y=y+lh()+6
 if #offers==0 then line(ui,T('MK_no_offers','No offers yet'),x0,y,w0,P.muted);y=y+oh+4 end
 for _,o in ipairs(offers) do
  if y+oh>R.y+R.h-oh-16 then break end
  Skin.Rounded(ui,x0,y,w0,oh,6,{.03,.035,.05},1)
  line(ui,sub(sub(T('MK_offer_line','[NAME] offers [P]'),'NAME',tostring(o.un or '?')),'P',money(o.p)),x0+8,y+7,w0*.5,P.text)
  local bw=math.floor(math.min(w0*.22,width(T('MK_refuse','REFUSE'))+24))
  if not K.busy then
   U.button(ui,{x=x0+w0-bw*2-10,y=y+2,w=bw,h=oh-4},T('MK_accept','ACCEPT'),function() ask('MkAnswer',{id=selE.id,oid=o.oid,yes=true}) end,green,not open,false,mx,my)
   U.button(ui,{x=x0+w0-bw-4,y=y+2,w=bw,h=oh-4},T('MK_refuse','REFUSE'),function() ask('MkAnswer',{id=selE.id,oid=o.oid,yes=false}) end,red,false,false,mx,my)
  end
  y=y+oh+4
 end
 if not K.busy then U.button(ui,{x=x0,y=R.y+R.h-oh-10,w=w0,h=oh},T('MK_takeback','TAKE BACK'),function() ask('MkCancel',{id=selE.id}) end,amber,false,false,mx,my) end
end
----------------------------------------------------------------------------
-- SELL AN ITEM: the inventory (and bags) as a table, the card, the price, the fee
----------------------------------------------------------------------------
local WHY={worn='MkWhy_worn',hands='MkWhy_hands',attached='MkWhy_attached',full='MkWhy_full',money='MkWhy_money',pda='MkWhy_pda',fav='MkWhy_fav',fluid='MkWhy_fluid'}
local function items()
 local t=now();if K.items and t-K.itemsAt<1 then return K.items end;K.itemsAt=t
 local p=player();local out={};if not p then K.items=out;return out end
 local all={};local pdas=0
 D.Walk(p,function(it) all[#all+1]=it;if D.PDA[D.Full(it)] then pdas=pdas+1 end end)
 local by={}
 for _,it in ipairs(all) do
  local why=M.Why(p,it,pdas);local d=D.Desc(it);local k=D.Key(d)..'|'..tostring(why or '')
  local e=by[k]
  if not e then
   e={d=d,ids={},why=why,it=it,cat=M.Cat(it)}
   local ok,w=pcall(function() return it:getActualWeight() end);e.w=ok and tonumber(w) or nil
   by[k]=e;out[#out+1]=e
  end
  e.ids[#e.ids+1]=d.id
 end
 table.sort(out,function(a,b) if (a.why==nil)~=(b.why==nil) then return a.why==nil end;local fa,fb=a.d.f or 0,b.d.f or 0;if fa~=fb then return fa>fb end;return tostring(a.d.n)<tostring(b.d.n) end)
 K.items=out;return out
end
K.Items=items
local function sell(ui,r,mx,my,open)
 local y,q=toolbar(ui,r,mx,my,nil)
 local s=st();local n=0;for _,e in ipairs(s.list or {}) do if e.mine then n=n+1 end end
 local list={cols={{'MK_col_item','ITEM',.52},{'MK_col_cond','CONDITION',.20},{'MK_col_forge','FORGE',.12},{'MK_col_weight','WEIGHT',.16}},empty=T('MK_noitems','You carry nothing to list.')}
 for _,e in ipairs(items()) do
  local ok=(K.cat=='all' or e.cat==K.cat) and (q=='' or string.find(string.lower(tostring(e.d.n or e.d.t)),q,1,true))
  if ok then list[#list+1]=e end
 end
 local lw=math.floor(r.w*.56);local L={x=r.x,y=y,w=lw,h=r.y+r.h-y};local R={x=r.x+lw+10,y=y,w=r.w-lw-10,h=r.y+r.h-y}
 PDA.Panel(ui,L.x,L.y,L.w,L.h,gold)
 local selE=nil;for _,e in ipairs(items()) do if e.ids[1]==K.sel then selE=e end end
 rowsOf(ui,L,list,function(e,rr)
  local on=K.sel==e.ids[1];local d=e.d;local f=d.f;local tg,tc=nil,nil;if FD and f then tg,tc=FD.Tag(f),FD.Color(f) end
  local cc=CATCOL[e.cat] or gold
  Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,6,on and P.buttonHover or (not e.why and inside(mx,my,rr)) and P.button or P.screen,1)
  ui:drawRect(rr.x+1,rr.y+4,3,rr.h-8,e.why and .3 or 1,cc[1],cc[2],cc[3]);if on then ui:drawRectBorder(rr.x,rr.y,rr.w,rr.h,.9,gold[1],gold[2],gold[3]) end
  local is=rr.h-10;if not U.item(ui,d.t,rr.x+10,rr.y+5,is,e.why and .4 or 1) then glyph(ui,'Parcel',rr.x+10,rr.y+5,is,cc) end
  local c1=rr.w*.52;local nx=rr.x+is+18
  line(ui,tostring(d.n or d.t)..(#e.ids>1 and ('   x'..#e.ids) or ''),nx,rr.y+5,c1-(nx-rr.x),e.why and P.muted or (tc or P.text))
  line(ui,e.why and T(WHY[e.why] or 'MkWhy_worn',e.why) or catName(e.cat),nx,rr.y+9+lh(),c1-(nx-rr.x),e.why and amber or P.muted)
  local x=rr.x+8+c1;local c2=rr.w*.20
  if d.c then condBar(ui,x,rr.y+rr.h/2-3,c2*.55,7,d.c);line(ui,d.c..'%',x+c2*.6,rr.y+(rr.h-lh())/2,c2*.4,P.text) else line(ui,'-',x,rr.y+(rr.h-lh())/2,c2,P.muted) end
  x=x+c2;line(ui,tg or '-',x,rr.y+(rr.h-lh())/2,rr.w*.12,tc or P.muted)
  right(ui,num(e.w),rr.x+rr.w-10,rr.y+(rr.h-lh())/2,rr.w*.16,P.accent)
  if not e.why then local id=e.ids[1];hit(ui,rr,function() if K.sel~=id then K.sel=id;U.setFieldText(U.field('mkPrice',9),'');sound('Tap') end end) end
 end,mx,my)
 PDA.Panel(ui,R.x,R.y,R.w,R.h,gold)
 local x0,w0=R.x+12,R.w-24
 if not selE then
  line(ui,sub(sub(T('MK_slots','Your listings: [N] / [M]'),'N',n),'M',s.max or M.MAX),x0,R.y+12,w0,n>=(s.max or M.MAX) and red or P.muted)
  U.para(ui,T('MK_pick','Pick an item of yours on the left, then set its price.'),x0,R.y+lh()+24,w0,P.muted);return
 end
 if not K.card or K.card.id~=K.sel then local ok,card=pcall(function() return M.Card(selE.it,M.Snap(selE.it) or {t=selE.d.t}) end);K.card={id=K.sel,d=ok and card or {t=selE.d.t}} end
 local d=K.card.d
 local actH=math.floor(math.min(R.h*.80,lh()*2+16+K.PadH()+lh()+16+20))
 K.Card(ui,{x=R.x,y=R.y,w=R.w,h=R.h-actH},d,nil)
 local ay=R.y+R.h-actH;ui:drawRect(R.x+8,ay,R.w-16,1,.35,gold[1],gold[2],gold[3]);ay=ay+6
 local fee=M.Fee(d.w,s.fb,s.fk);local bal=tonumber(B.state and B.state.bal) or 0
 line(ui,sub(sub(T('MK_fee','Listing fee: [F] (weight [W])'),'F',money(fee)),'W',num(d.w)),x0,ay,w0*.7,bal>=fee and amber or red)
 right(ui,sub(sub(T('MK_slots','Your listings: [N] / [M]'),'N',n),'M',s.max or M.MAX),x0+w0,ay,w0*.3,n>=(s.max or M.MAX) and red or P.muted);ay=ay+lh()+4
 line(ui,T('MK_price','Your price ($)'),x0,ay,w0,gold);ay=ay+lh()+4
 local kh=lh()+16;local padH=R.y+R.h-ay-kh-14
 local price=K.Pad(ui,{x=x0,y=ay,w=w0,h=padH},'mkPrice',mx,my)
 local can=open and price and price>0 and price<=M.MAX_PRICE and n<(s.max or M.MAX) and bal>=fee and not K.busy
 local function go() ask('MkList',{id=selE.ids[1],price=price});K.sel=nil;K.items=nil;K.card=nil end
 U.button(ui,{x=x0,y=R.y+R.h-kh-8,w=w0,h=kh},T('MK_list','LIST FOR SALE')..(price and ('  '..money(price)) or '')..(fee>0 and ('   (-'..money(fee)..')') or ''),go,gold,not can,false,mx,my)
end
----------------------------------------------------------------------------
function K.Render(ui,area,mx,my,t,open)
 if K.busy and now()-K.busy>6 then K.busy=nil end
 local s=st();local n=0;for _,e in ipairs(s.list or {}) do if e.mine then n=n+1 end end
 local kh=lh(UIFont.Medium)+12;local x=area.x
 local views={{'browse',T('MK_market','MARKET'),'Chart'},{'mine',sub(sub(T('MK_mine','MY LISTINGS [N]/[M]'),'N',n),'M',s.max or M.MAX),'Contract'},{'sell',T('MK_sell','SELL AN ITEM'),'Parcel'}}
 for _,v in ipairs(views) do
  local w=math.floor(width(v[2],UIFont.Medium)+lh()+40);local on=K.mode==v[1];local r={x=x,y=area.y,w=w,h=kh}
  Skin.Rounded(ui,r.x,r.y,r.w,r.h,6,on and P.buttonHover or inside(mx,my,r) and P.button or P.screen,1)
  ui:drawRectBorder(r.x,r.y,r.w,r.h,on and .95 or .35,gold[1],gold[2],gold[3])
  glyph(ui,v[3],r.x+10,r.y+(kh-lh())/2,lh(),on and gold or P.muted)
  line(ui,v[2],r.x+lh()+18,r.y+(kh-lh(UIFont.Medium))/2,w-lh()-24,on and gold or P.accent,UIFont.Medium)
  local id=v[1];hit(ui,r,function() if K.mode~=id then K.mode=id;K.page=1;K.offering=false;sound('Tap') end end)
  x=x+w+8
 end
 if s.wait then right(ui,sub(T('MK_waiting','[N] items are on their way to you'),'N',s.wait),area.x+area.w,area.y+6,area.w-(x-area.x)-10,green) end
 local r={x=area.x,y=area.y+kh+10,w=area.w,h=area.h-kh-10}
 if not open then
  PDA.Panel(ui,r.x,r.y,r.w,r.h,gold)
  centre(ui,T('MK_closed','The marketplace opens with the pawn shop: all weekend, day and night. Unsold listings come back to their sellers when it closes.'),r.x+r.w/2,r.y+r.h/2-lh(),r.w-40,P.muted,UIFont.Medium)
  return
 end
 if K.mode=='mine' then mine(ui,r,mx,my,open) elseif K.mode=='sell' then sell(ui,r,mx,my,open) else market(ui,r,mx,my) end
end
-- the server's answers
local OKTXT={MkList='MK_ok_list',MkBuy='MK_ok_buy',MkOffer='MK_ok_offer',MkWithdraw='MK_ok_withdraw',MkCancel='MK_ok_cancel',MkAnswer='MK_ok_answer'}
local OKFB={MkList='Listed on the marketplace',MkBuy='Bought: the item is in your inventory',MkOffer='Counter offer sent: the money is held until the seller answers',MkWithdraw='Your offer is withdrawn: the money is back',MkCancel='Listing taken back: the item is in your inventory',MkAnswer='Answer sent'}
local result=B.HANDLERS.Result
B.HANDLERS.Result=function(a)
 if type(a)=='table' and type(a.op)=='string' and OKTXT[a.op] then
  K.busy=nil;K.items=nil
  if a.ok then B.Status(T(OKTXT[a.op],OKFB[a.op]),true);if a.op=='MkBuy' or (a.op=='MkAnswer' and type(a.info)=='table' and a.info.yes) then sound('TradeSell');sound('BankCoin') else sound('MailSent') end
   if a.op=='MkBuy' or a.op=='MkCancel' then K.lsel=nil end
  else B.Status(T(tostring(a.code),tostring(a.code)),false);sound('Deny') end
  return
 end
 return result(a)
end
----------------------------------------------------------------------------
-- the marketplace's mails (sys 'PawnMarket'): k offer / refused / accepted / withdrawn / sold / lost / gone / expired / expiredo
----------------------------------------------------------------------------
local MAILFB={
 offer={'Counter offer for [ITEM]','[NAME] offers [P] for your [ITEM] (listed at [L]). The money is held until you answer: ACCEPT or REFUSE here, or in Bank > PAWN > MARKETPLACE > MY LISTINGS.'},
 refused={'Counter offer refused: [ITEM]','[NAME] refused your offer of [P] for [ITEM]. Your money is back in your bank account.'},
 accepted={'Counter offer accepted: [ITEM]','[NAME] accepted your offer of [P] for [ITEM]. The item is yours: it is in your inventory.'},
 withdrawn={'Counter offer withdrawn: [ITEM]','[NAME] withdrew the offer of [P] for your [ITEM].'},
 sold={'Sold: [ITEM]','[NAME] bought your [ITEM] for [L]. The money is in your bank account.'},
 lost={'Sold to someone else: [ITEM]','[ITEM] was sold to another survivor. Your offer of [P] is back in your bank account.'},
 gone={'Listing withdrawn: [ITEM]','The seller took [ITEM] back. Your offer of [P] is back in your bank account.'},
 expired={'Not sold this weekend: [ITEM]','The weekend is over and nobody bought your [ITEM]: it is back in your inventory. List it again next weekend if you like.'},
 expiredo={'Offer returned: [ITEM]','The weekend is over before your offer of [P] for [ITEM] was answered. The money is back in your bank account.'},
}
function K.MailText(m,part)
 local k=MAILFB[m.k] and m.k or 'sold'
 local s=T('MKM_'..k..'_'..part,MAILFB[k][part=='S' and 1 or 2])
 local d=type(m.card)=='table' and m.card or {t=''}
 s=sub(sub(sub(sub(s,'ITEM',K.Name(d)),'NAME',tostring(m.who or '?')),'P',money(tonumber(m.offer) or 0)),'L',money(tonumber(m.price) or 0))
 return s
end
-- an offer's mail: ACCEPT / REFUSE while the offer still waits (the server checks again)
function K.MailKeys(m,list)
 if type(m)~='table' or m.sys~='PawnMarket' or m.k~='offer' or not m.oid then return end
 local s=B.state and B.state.market
 if type(s)=='table' and type(s.list)=='table' then
  local open=false;for _,e in ipairs(s.list) do if e.mine and e.id==m.lid then for _,o in ipairs(e.o or {}) do if o.oid==m.oid then open=true end end end end
  if not open then return end
 elseif B.Sync then pcall(B.Sync,true) end
 list[#list+1]={T('MK_accept','ACCEPT'),function() B.Ask('MkAnswer',{id=m.lid,oid=m.oid,yes=true}) end,c=green,id='mkaccept'}
 list[#list+1]={T('MK_refuse','REFUSE'),function() B.Ask('MkAnswer',{id=m.lid,oid=m.oid,yes=false}) end,c=red,id='mkrefuse'}
end
do
 local okM,Mail=pcall(require,'PRPGE_MailClient')
 if okM and type(Mail)=='table' and not Mail._prpgeMarket then
  Mail._prpgeMarket=true
  local s0,b0,f0,g0=Mail.Subject,Mail.Body,Mail.From,Mail.Glyph
  Mail.Subject=function(m) if type(m)=='table' and m.sys=='PawnMarket' then return K.MailText(m,'S') end;return s0(m) end
  Mail.Body=function(m) if type(m)=='table' and m.sys=='PawnMarket' then return K.MailText(m,'B') end;return b0(m) end
  Mail.From=function(m) if type(m)=='table' and m.sys=='PawnMarket' then return T('MK_from','PAWN MARKETPLACE') end;return f0(m) end
  if g0 then Mail.Glyph=function(m) if type(m)=='table' and m.sys=='PawnMarket' then return 'Pawn' end;return g0(m) end end
 end
end
PRPGE_PDAMarket=K
return K
