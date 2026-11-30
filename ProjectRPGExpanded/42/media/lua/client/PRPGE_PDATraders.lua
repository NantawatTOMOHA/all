local Words=require 'PRPGE_Words'   -- 1.0.1: Chinese line breaks
-- v0.10.57/58: PDA "Traders" tab. Left: the eight SURVIVOR.NET traders and their
-- businesses (locked until the trader node is bought; this version activates the
-- medic). Right: the trader's channel - her 3D portrait (head and shoulders, always
-- the same look, alive with idle animations and gestures while she talks), the
-- relationship meter (-100..100, centred), what she says, your money and the in-game
-- countdowns, then SHOP (5 items, restock every 3 days), WANTED (5 items she buys)
-- and JOBS (her board of 3 jobs, one replaced each day; ask for extra work).
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local TD=require 'PRPGE_TradersData'
local TC=require 'PRPGE_TradersClient'
local Faces=require 'PRPGE_ContactPortrait'
local Portrait=require 'PRPGE_Portrait'   -- v0.10.102: the camera link above the model
local V={state={sel=nil,page='shop'}}
local P=PDA.P
local amber={1,.70,.26};local red={1,.36,.30};local gold={1,.83,.40};local green={.40,.92,.55}
-- Vanilla character screen: face close-up zoom 14 / y -0.85, full body -3 / 0. Head and
-- shoulders sits between them.
-- v0.10.60: head and upper body only (vanilla make-up screen: face 20 / -0.87).
V.FRAME={zoom=12,yOffset=-.76,ext=true}
local T=TC.T
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
-- 1.0.8: the server is asked once when the page opens, then every 15 s while it stays open (it was every 3-4 s)
local pageSeen,pageAsked,invDirty={},{},false
if Events and Events.OnRefreshInventoryWindowContainers then Events.OnRefreshInventoryWindowContainers.Add(function(_,reason) if reason=='end' then invDirty=true end end) end
if Events and Events.OnContainerUpdate then Events.OnContainerUpdate.Add(function() invDirty=true end) end
local carried,carriedAt=nil,-100
local function pageSync(key,ask)
 local t=now();local last=pageSeen[key];pageSeen[key]=t;local since=t-(pageAsked[key] or -100)
 if t-carriedAt>=1 then   -- the carried weight changes with every item picked up or dropped (bags included)
  carriedAt=t;local ok,w=pcall(function() return getSpecificPlayer(0):getInventory():getCapacityWeight() end)
  if ok and w then if carried and math.abs(w-carried)>.001 then invDirty=true end;carried=w end
 end
 if not last or t-last>.5 or since>=15 or (invDirty and since>=3) then invDirty=false;pageAsked[key]=t;ask() end   -- the inventory changed: within 3 s
end
local function tm() return getTextManager() end
local function ts() return PDA.TextScale and PDA.TextScale() or 1 end
local function width(s,font) return tm():MeasureStringX(font or UIFont.Small,tostring(s))*ts() end
local function lh(font) return tm():MeasureStringY(font or UIFont.Small,'Ag')*ts() end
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
local function inside(x,y,r) return r and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h end
-- Words wrapped to a width, at most maxLines (the last one ends with ... when cut).
local function wrap(s,maxW,font,maxLines)
 local out,cur={}, ''
 local ws,js=Words.Split(s)
 for i,word in ipairs(ws) do
  local cand=cur=='' and word or cur..js[i]
  if cur~='' and width(cand,font)>maxW then out[#out+1]=cur;cur=word else cur=cand end
 end
 if cur~='' then out[#out+1]=cur end
 if maxLines and #out>maxLines then
  while #out>maxLines do table.remove(out) end
  out[maxLines]=out[maxLines]..'...'
 end
 return out
end
V.Wrap=wrap
local function para(ui,s,x,y,maxW,c,font,maxLines,a)
 for _,ln in ipairs(wrap(s,maxW,font,maxLines)) do line(ui,ln,x,y,maxW,c,font,a);y=y+lh(font)+2 end
 return y
end
local icons={}
local function glyph(ui,name,x,y,s,c,a)
 if icons[name]==nil then icons[name]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..name..'.png') or false end
 if icons[name] then ui:drawTextureScaled(icons[name],x,y,s,s,a or 1,c[1],c[2],c[3]) end
end
local nodeIcons={}
local function traderIcon(ui,id,x,y,s,a)
 if nodeIcons[id]==nil then nodeIcons[id]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_Trader_'..tostring(id)..'.png') or false end
 if nodeIcons[id] then ui:drawTextureScaled(nodeIcons[id],x,y,s,s,a or 1,1,1,1) end
end
V.TraderIcon=traderIcon
local function key(ui,r,label,active,hover,c,disabled)
 c=disabled and P.muted or c or P.accent
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,6,active and P.buttonHover or hover and not disabled and P.button or P.screen,1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,disabled and .2 or active and .95 or hover and .7 or .35,c[1],c[2],c[3])
 if active then ui:drawRect(r.x+4,r.y+r.h-3,r.w-8,2,1,c[1],c[2],c[3]) end
 centre(ui,label,r.x+r.w/2,r.y+(r.h-lh())/2,r.w-10,disabled and P.muted or active and P.text or c,nil,disabled and .5 or 1)
end
local function hit(ui,r,fn,id) ui._trHits[#ui._trHits+1]={r=r,fn=fn,id=id} end
-- 1.0.8: more copies carried than needed: the survivor picks which ones in a popup (PRPGE_PDAPicker)
local Pick=require 'PRPGE_PDAPicker'
local function giveChosen(page,asked,need,send)
 local p=getSpecificPlayer and getSpecificPlayer(0);local rows=Pick.Scan(p,asked)
 if #rows>need then Pick.Open{page=page,asked=asked,need=need,onPick=send} else send(nil) end
end
local function color(id) local ok,M=pcall(require,'PRPGE_EffectsModel');return ok and M.COLORS and M.COLORS[id] or P.accent end
local function pct(v) v=math.floor((v or 0)*100+.5);return (v>0 and '+' or '')..v..'%' end
----------------------------------------------------------------------------
-- The portrait: persistent, idle animations, gestures while she talks.
----------------------------------------------------------------------------
local TURN={'S','SW','S','SE','S'}
-- v0.10.100: until her 3D model is on screen, the camera link "connects": static, a rolling bar, tearing
-- lines, scanlines and her name; the model then comes in through fading interference (PRPGE_Portrait).
V.LINK_TIME=1.1   -- v0.10.101..v0.10.107: how long the link takes to clear after the tab opens (PRPGE_Portrait.LINK)
function V.Connecting(ui,id,r)
 local anim=PDA.Animated();local t=anim and now() or 1.3;local c=P.phosphor
 ui:drawRect(r.x,r.y,r.w,r.h,1,.02,.05,.04)
 local f=anim and math.floor(t*24) or 7
 local bw=math.max(3,math.floor(r.w/48));local bh=math.max(2,math.floor(r.h/64))
 for i=1,90 do
  local s=(i*7919+f*104729)%100003
  local x=r.x+(s%997)/997*(r.w-bw*3);local y=r.y+((s*31)%991)/991*(r.h-bh)
  ui:drawRect(x,y,bw*(1+s%3),bh,.06+(s%13)/13*.22,c[1],c[2],c[3])
 end
 local k=(t*.6)%1;ui:drawRect(r.x,r.y+k*(r.h-8),r.w,math.max(6,r.h*.06),.10,c[1],c[2],c[3])
 for i=0,4 do
  local yy=r.y+((i*.23+t*1.7)%1)*(r.h-2);local sh=(anim and math.floor(t*14+i)%5==0) and 8 or 0
  ui:drawRect(r.x+sh,yy,r.w-sh,1+i%2,.22,.85,.95,.88)
 end
 for yy=r.y,r.y+r.h-1,3 do ui:drawRect(r.x,yy,r.w,1,.10,0,0,0) end
 local name=TC.TraderName and TC.TraderName(id) or tostring(id)
 local cy=r.y+r.h/2
 centre(ui,(T('TrCamConnecting','CONNECTING TO [NAME]...'):gsub('%[NAME%]',name)),r.x+r.w/2,cy-lh()-2,r.w-16,P.accent)
 if not anim or math.floor(t*2)%2==0 then centre(ui,T('TrCamSignal','WEAK SIGNAL'),r.x+r.w/2,cy+4,r.w-16,amber) end
 -- signal bars, climbing while it connects
 local n=anim and (math.floor(t*3)%4)+1 or 2;local bx=r.x+r.w/2-22;local by=cy+lh()*2+22   -- v0.10.101: under WEAK SIGNAL
 for i=1,4 do local hh=4+i*4;ui:drawRect(bx+(i-1)*11,by-hh,8,hh,i<=n and .9 or .25,c[1],c[2],c[3]) end
end
function V.Portrait(ui,id,r)
 if Pick.open and Pick.open.page=='traders' then return false end   -- 1.0.8: the picker is in front
 local t=TD.Get(id)
 -- v0.10.101: the tab just opened (not drawn for a moment): the camera link connects from now
 -- v0.10.103: ...from the moment the page is on screen (after the PDA's loading transition)
 local t0=now();local ready=not PDA.ContentReady or PDA.ContentReady(ui)
 if not ready or not V._seenAt or t0-V._seenAt>.4 then V._openAt=t0 end;V._seenAt=t0
 if not ready then Faces.Place('trader:'..id,ui,r.x,r.y,r.w,r.h,{u=nil,look=t.look,on=true},nil,V.FRAME);return true end
 local live=t0-(V._openAt or -100)<V.LINK_TIME
 local label=(T('TrCamConnecting','CONNECTING TO [NAME]...'):gsub('%[NAME%]',TC.TraderName and TC.TraderName(id) or tostring(id)))
 -- v0.10.103: the picture shakes a little while the signal is unstable (the model and the feed together)
 local dx,dy=0,0;if PDA.Animated() and Portrait.LinkShake then dx,dy=Portrait.LinkShake(t0-V._openAt,t0) end
 local shown=Faces.Place('trader:'..id,ui,r.x+dx,r.y+dy,r.w,r.h,{u=nil,look=t.look,on=true},nil,V.FRAME)
 local e=Faces.pool['trader:'..id];local m=e and e.m
 -- v0.10.102: the feed is drawn above the model by its own element (the PDA draws nothing under it)
 local linked=Portrait.PlaceLink(m,ui,r.x+dx,r.y+dy,r.w,r.h,{at=V._openAt,label=label,scale=ts()})
 if live and linked then shown=true end   -- no trader icon while the link connects
 -- Talking: she turns a little to one side and the other while the line is new.
 local l=TC.lines[id]
 if m and IsoDirections and l then
  local k=now()-(l.at or 0);local step=k<2.4 and (math.floor(k/.6)%#TURN)+1 or 1
  local dir=IsoDirections[TURN[step]]
  if dir and m._prpgeTurn~=step then m._prpgeTurn=step;pcall(function() m:setDirection(dir) end) end
 end
 return shown
end
----------------------------------------------------------------------------
-- Relationship meter (-100..100, 0 in the middle).
----------------------------------------------------------------------------
function V.Meter(ui,x,y,w,rep,tier)
 local h=10;local mid=x+w/2
 ui:drawRect(x,y,w,h,1,P.well[1],P.well[2],P.well[3])
 for _,t in ipairs(TD.TIERS) do if t.min>TD.REL_MIN then local tx=x+w*(t.min-TD.REL_MIN)/(TD.REL_MAX-TD.REL_MIN);ui:drawRect(tx,y,1,h,.5,P.muted[1],P.muted[2],P.muted[3]) end end
 local v=math.max(TD.REL_MIN,math.min(TD.REL_MAX,rep or 0));local fx=x+w*(v-TD.REL_MIN)/(TD.REL_MAX-TD.REL_MIN)
 local c=v>=0 and green or red
 if fx>=mid then ui:drawRect(mid,y+1,fx-mid,h-2,1,c[1],c[2],c[3]) else ui:drawRect(fx,y+1,mid-fx,h-2,1,c[1],c[2],c[3]) end
 ui:drawRect(mid-1,y-3,2,h+6,1,P.text[1],P.text[2],P.text[3])
 Skin.Rounded(ui,fx-5,y-4,10,h+8,3,c,1)
 line(ui,tostring(TD.REL_MIN),x,y+h+3,40,P.muted,nil,.8);local mx=tostring(TD.REL_MAX)
 line(ui,'+'..mx,x+w-width('+'..mx),y+h+3,40,P.muted,nil,.8)
 local s=TC.TierName(tier)..'  '..(v>0 and '+' or '')..v
 centre(ui,s,mid,y-lh()-6,w,c)
 return y+h+lh()+6
end
----------------------------------------------------------------------------
-- Pages.
----------------------------------------------------------------------------
local function grid(area,count)
 -- v0.10.60: as many columns as fit (cards at least 130 wide), rows sized to the zone.
 local gap=8;local cols=math.max(1,math.min(count,math.floor((area.w-gap)/(130+gap))));local rows=math.ceil(count/cols)
 local cw=math.floor((area.w-gap*(cols+1))/cols);local ch=math.floor((area.h-gap*(rows+1))/math.max(1,rows))
 local out={}
 for i=1,count do local c=(i-1)%cols;local r=math.floor((i-1)/cols);out[i]={x=area.x+gap+c*(cw+gap),y=area.y+gap+r*(ch+gap),w=cw,h=ch} end
 return out
end
-- Card: icon, name (1-2 lines), then the lower part (price, info, keys) that the page
-- draws from the bottom; the icon shrinks or goes when the card is short.
local function itemCard(ui,r,item,accent,lower)
 -- v0.10.62: icon 28-110 px by card size; icon, name, price and stock form one block
 -- centred above the keys (no void on large cards, never a tiny icon on small ones).
 -- Returns where the price goes.
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,P.row,.85);ui:drawRectBorder(r.x,r.y,r.w,r.h,.35,accent[1],accent[2],accent[3])
 local tex=TC.ItemIcon(item);local name=TC.ItemName(item)
 local midH=lh(UIFont.Medium)+lh()+10
 local top,bottom=r.y+8,r.y+r.h-(lh()+20)-4;local room=bottom-top
 local lines=wrap(name,r.w-14,nil,2);local nh=#lines*(lh()+1)
 local s=math.floor(math.min(110,r.w*.55,room-nh-12-midH))
 if s>=28 then
  local y=top+math.max(0,(room-(s+12+nh+midH))/2)
  -- v0.10.78: no dark box behind the item icon (transparent, like the icon itself)
  if tex then TC.DrawIcon(ui,tex,r.x+(r.w-s)/2,y+4,s) end   -- v0.10.79: crisp
  y=y+s+12
  for _,ln in ipairs(lines) do centre(ui,ln,r.x+r.w/2,y,r.w-12,P.text);y=y+lh()+1 end
  return y
 end
 -- Short card: the icon (28 px at least) beside the name.
 s=math.max(28,math.min(48,room-midH-4));lines=wrap(name,r.w-s-26,nil,2);nh=#lines*(lh()+1)
 local rowH=math.max(s+8,nh);local y=top+math.max(0,(room-rowH-midH)/2)
 -- v0.10.78: no dark box behind the item icon
 if tex then TC.DrawIcon(ui,tex,r.x+12,y+4,s) end   -- v0.10.79: crisp
 local ty=y+(s+8-nh)/2
 for _,ln in ipairs(lines) do line(ui,ln,r.x+s+24,ty,r.w-s-30,P.text);ty=ty+lh()+1 end
 return y+rowH+4
end
-- A countdown line on top of a page (like the job board).
local function cycleLine(ui,area,label,left,every,c)
 local y=area.y+6
 line(ui,label..' '..TC.Duration(TC.Left(left)),area.x+12,y,area.w*.5,c)
 if every then local s=T(label==T('TrSellsIn','New items in') and 'TrShopCycle' or 'TrWantedCycle','Changes every')..' '..TC.Duration(every);line(ui,s,area.x+area.w-12-math.min(width(s),area.w*.45),y,area.w*.45,P.muted,nil,.85) end
 return {x=area.x,y=y+lh()+6,w=area.w,h=area.y+area.h-(y+lh()+6)}
end
local function shopPage(ui,area,e,mx,my)
 if #e.sells==0 then para(ui,T('TrShopEmpty','Nothing for sale.'),area.x+14,area.y+12,area.w-28,P.muted);return end
 local money=TC.Money(e.id)   -- 1.0.9: in her currency
 area=cycleLine(ui,area,T('TrSellsIn','New items in'),e.sellsIn or e.restockIn,e.sellsEvery,amber)
 -- v0.10.88: an active discount voucher: every price of this shop is lower until it ends.
 if e.voucher then
  local left=TC.Left(e.voucher.left)
  if left<=0 then TC.Sync()   -- ended: the server sends her normal prices back
  else
   local bh=math.floor(lh()+14);local br={x=area.x+8,y=area.y,w=area.w-16,h=bh}
   local g=PDA.Animated() and (.5+.5*math.sin(now()*3)) or .6
   for k=4,1,-1 do ui:drawRectBorder(br.x-k,br.y-k,br.w+2*k,br.h+2*k,(.06+.22*g)*(5-k)/4,gold[1],gold[2],gold[3]) end
   Skin.Rounded(ui,br.x,br.y,br.w,br.h,5,{.30,.20,.04},1)
   if PDA.Animated() then local sx=br.x+((now()*.35)%1)*br.w;ui:drawRect(math.max(br.x,sx-30),br.y+1,math.min(30,sx-br.x),br.h-2,.12,1,.9,.6) end
   local vt=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_InfoVoucher.png');if vt then ui:drawTextureScaled(vt,br.x+8,br.y+4,bh-8,bh-8,1,gold[1],gold[2],gold[3]) end
   local pct=math.floor((tonumber(e.voucher.pct) or 0)*100+.5)
   local txt=T('TrVoucherActive','DISCOUNT ACTIVE')..'  -'..pct..'%'
   local lt=T('TrVoucherLeft','Ends in')..' '..TC.Duration(left);local lw=width(lt)
   line(ui,txt,br.x+bh+4,br.y+(bh-lh())/2,br.w-bh-lw-24,{1,.92,.6})
   line(ui,lt,br.x+br.w-lw-10,br.y+(bh-lh())/2,lw,gold)
   area={x=area.x,y=br.y+bh+8,w=area.w,h=area.h-bh-8}
  end
 end
 for i,r in ipairs(grid(area,#e.sells)) do
  local o=e.sells[i];local y=itemCard(ui,r,o.item,gold,lh(UIFont.Medium)+lh()*2+30)
  if o.deal then
   local tag=(o.voucher and T('TrVoucherTag','VOUCHER') or T('TrDeal','DEAL'))..' -'..math.floor(o.deal*100+.5)..'%';local tw=width(tag)+14   -- v0.10.88
   Skin.Rounded(ui,r.x+6,r.y+6,tw,lh()+6,4,{.55,.36,.06},1);line(ui,tag,r.x+13,r.y+9,tw-10,{1,.92,.6})
  end
  local yb=r.y+r.h-(lh()+12)-8
  local price=TC.Dollars(o.price);centre(ui,price,r.x+r.w/2,y+2,r.w-12,money>=o.price and gold or red,UIFont.Medium)
  local info=o.left>0 and (T('TrStock','In stock')..': '..o.left) or T('TrSoldOut','Sold out')
  if o.base and o.base~=o.price and o.left>0 then info=info..'  /  '..T('TrBase','Base')..' '..TC.Dollars(o.base) end
  centre(ui,info,r.x+r.w/2,y+6+lh(UIFont.Medium),r.w-12,o.left>0 and P.muted or red,nil,.85)
  local kr={x=r.x+8,y=yb,w=r.w-16,h=lh()+12};local off=o.left<=0 or money<o.price or e.closed
  key(ui,kr,o.left<=0 and T('TrSoldOut','Sold out') or T('TrBuy','BUY'),false,inside(mx,my,kr),gold,off)
  if not off then hit(ui,kr,function() TC.Ask('Buy',{tr=e.id,i=o.i,qty=1}) end,'buy:'..o.i) end
 end
end
local function wantedPage(ui,area,e,mx,my)
 if #e.buys==0 then para(ui,T('TrWantedEmpty','Nothing wanted.'),area.x+14,area.y+12,area.w-28,P.muted);return end
 area=cycleLine(ui,area,T('TrBuysIn','New requests in'),e.buysIn or e.restockIn,e.buysEvery,amber)
 for i,r in ipairs(grid(area,#e.buys)) do
  local o=e.buys[i];local y=itemCard(ui,r,o.item,P.accent,lh(UIFont.Medium)+lh()*2+30)
  local kh=lh()+12;local yb=r.y+r.h-kh-8
  centre(ui,T('TrPays','Pays')..' '..TC.Dollars(o.price),r.x+r.w/2,y+2,r.w-12,gold,UIFont.Medium)
  centre(ui,T('TrWants','Wants')..' '..o.left..'  /  '..T('TrYouHave','You have')..' '..(o.have or 0),r.x+r.w/2,y+6+lh(UIFont.Medium),r.w-12,(o.have or 0)>0 and P.phosphor or P.muted,nil,.85)
  local n=math.min(o.have or 0,o.left);local half=math.floor((r.w-20)/2)
  local k1={x=r.x+8,y=yb,w=half,h=kh};local k2={x=r.x+12+half,y=yb,w=half,h=kh}
  key(ui,k1,(o.left or 0)<=0 and T('TrWantFull','NOT NEEDED NOW') or T('TrSell','SELL'),false,inside(mx,my,k1),P.accent,n<1 or e.closed)   -- 1.0.8: a filled want says so
  key(ui,k2,T('TrSellAll','ALL')..(n>1 and ' '..n or ''),false,inside(mx,my,k2),P.accent,n<2 or e.closed)
  if n>=1 and not e.closed then hit(ui,k1,function() giveChosen('traders',o.item,1,function(ids) TC.Ask('Sell',{tr=e.id,i=o.i,qty=ids and #ids or 1,ids=ids}) end) end,'sell:'..o.i) end
  if n>=2 and not e.closed then hit(ui,k2,function() TC.Ask('Sell',{tr=e.id,i=o.i,qty=n}) end,'sellall:'..o.i) end
 end
end
local function rewardText(r)
 r=r or {};local parts={}
 if (r.money or 0)>0 then parts[#parts+1]=TC.Dollars(r.money) end
 if (r.xp or 0)>0 then parts[#parts+1]=tostring(r.xp)..' XP' end
 if (r.sp or 0)>0 then parts[#parts+1]='+'..tostring(r.sp)..' '..T('TrSP','SP') end
 if (r.rep or 0)>0 then parts[#parts+1]='+'..tostring(r.rep)..' '..T('TrRelShort','relationship') end
 return table.concat(parts,'  /  ')
end
V.RewardText=rewardText
local KIND={kill='Kills',deliver='Parcel',craft='Layout',survive='Heart',scout='Radar',recover='Pin'}   -- 1.0.11: scout / recover
V.KindIcon=function(m) return KIND[m.kind] or 'Contract' end
local function jobsPage(ui,area,e,mx,my)
 local st=TC.state;local act=#(st and st.active or {})
 -- Header: next job, operations, extra work.
 local y=area.y+6
 local nx=T('TrNextJob','Next job in')..' '..TC.Duration(TC.Left(e.rotateIn))
 line(ui,nx,area.x+12,y,area.w*.45,amber)
 local op=T('TrActive','Operations')..' '..act..' / '..TD.MAX_ACTIVE;line(ui,op,area.x+area.w-12-width(op),y,area.w*.3,act>=TD.MAX_ACTIVE and red or P.muted)
 y=y+lh()+8
 local board=e.board or {};local cols=area.w>=700 and 3 or 1
 local gap=8;local cw=math.floor((area.w-gap*(cols+1))/cols);local kh=lh()+12
 local ch=cols==3 and math.floor(area.y+area.h-y-kh-24) or math.floor((area.y+area.h-y-kh-24-gap*2)/3)
 for i=1,TD.BOARD do
  local c=(i-1)%cols;local rr=math.floor((i-1)/cols)
  local r={x=area.x+gap+c*(cw+gap),y=y+rr*(ch+gap),w=cw,h=ch}
  local m=board[i]
  if m then
   Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,P.row,.85);ui:drawRectBorder(r.x,r.y,r.w,r.h,.45,amber[1],amber[2],amber[3])
   local s=lh()+10;glyph(ui,V.KindIcon(m),r.x+10,r.y+10,s,amber)
   local yy=r.y+10
   for _,ln in ipairs(wrap(TC.MissionTitle(m),r.w-s-28,UIFont.Medium,2)) do line(ui,ln,r.x+s+18,yy,r.w-s-28,amber,UIFont.Medium);yy=yy+lh(UIFont.Medium)+1 end
   yy=math.max(yy,r.y+10+s)+6
   local story=TC.MissionStory(m)
   -- v0.10.69: delivery / craft jobs keep a line for what counts at hand-in.
   local items=m.kind=='deliver' or m.kind=='craft' or m.kind=='recover'
   local bottom=r.y+r.h-kh-lh()*(items and 4 or 2)-(items and 36 or 28)   -- v0.10.78: two lines for the hand-in rule
   local maxL=math.floor((bottom-yy)/(lh()+2))
   if story~='' and maxL>=1 then yy=para(ui,'"'..story..'"',r.x+12,yy,r.w-24,P.muted,nil,maxL,.95) end
   yy=math.max(yy+4,bottom)
   -- v0.10.61: the wanted item's icon before the objective.
   local itex=(m.kind=='deliver' or m.kind=='craft' or m.kind=='recover') and m.item and TC.ItemIcon(m.item) or nil
   if itex then TC.DrawIcon(ui,itex,r.x+12,yy-2,lh()+4);line(ui,TC.MissionGoal(m),r.x+lh()+20,yy,r.w-lh()-32,P.text)
   else line(ui,TC.MissionGoal(m),r.x+12,yy,r.w-24,P.text) end
   yy=yy+lh()+4
   line(ui,rewardText(m.reward),r.x+12,yy,r.w-24,gold,nil,.9)
   if items then yy=yy+lh()+4;para(ui,T('TrHandInRule','In your inventory; not favourites or equipped; supplies at 95%% or more.'),r.x+12,yy,r.w-24,P.muted,nil,2,.85) end
   local half=math.floor((r.w-28)/2)
   local ka={x=r.x+10,y=r.y+r.h-kh-10,w=half,h=kh};local kd={x=r.x+18+half,y=ka.y,w=half,h=kh}
   key(ui,ka,T('ContactAccept','ACCEPT'),false,inside(mx,my,ka),P.accent,act>=TD.MAX_ACTIVE)
   key(ui,kd,T('ContactDecline','DECLINE'),false,inside(mx,my,kd),red)
   if act<TD.MAX_ACTIVE then hit(ui,ka,function() TC.Ask('Accept',{mid=m.mid}) end,'accept:'..m.mid) end
   hit(ui,kd,function() TC.Ask('Decline',{mid=m.mid}) end,'decline:'..m.mid)
  else
   Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,P.screen,.6);ui:drawRectBorder(r.x,r.y,r.w,r.h,.22,P.muted[1],P.muted[2],P.muted[3])
   glyph(ui,'Timer',r.x+r.w/2-14,r.y+r.h/2-34,28,P.muted,.7)
   centre(ui,T('TrSlotEmpty','Empty slot'),r.x+r.w/2,r.y+r.h/2,r.w-16,P.muted)
   centre(ui,T('TrNextJob','Next job in')..' '..TC.Duration(TC.Left(e.rotateIn)),r.x+r.w/2,r.y+r.h/2+lh()+4,r.w-16,P.muted,nil,.85)
  end
 end
 -- Extra work.
 local by=area.y+area.h-kh-8;local bw=math.min(320,area.w*.45)
 local br={x=area.x+12,y=by,w=bw,h=kh};local wait=TC.Left(e.extraIn);local full=#board>=TD.BOARD
 local tier=TD.TIERS[e.tier or 3]
 key(ui,br,wait>0 and (T('TrExtraIn','Ask again in')..' '..TC.Duration(wait)) or T('TrAskExtra','ASK FOR EXTRA WORK'),false,inside(mx,my,br),amber,wait>0 or full or e.closed)
 if wait<=0 and not full and not e.closed then hit(ui,br,function() TC.Ask('Extra',{tr=e.id}) end,'extra') end
 -- v0.10.64: only when her board is full (no "she says yes about N%").
 if full then line(ui,T('TrBoardFullHint','Her board is full.'),br.x+br.w+12,by+(kh-lh())/2,area.w-bw-40,P.muted) end
end
----------------------------------------------------------------------------
-- Trader channel.
----------------------------------------------------------------------------
local function drawLocked(ui,pane,id,e)
 local t=TD.Get(id);local cx=pane.x+pane.w/2;local cy=pane.y+pane.h*.30
 traderIcon(ui,id,cx-64,cy-64,128,.55);glyph(ui,'Lock',cx+28,cy+28,40,amber)
 local y=cy+82
 centre(ui,t.name,cx,y,pane.w-40,P.text,UIFont.Large);y=y+lh(UIFont.Large)+4
 centre(ui,TC.Business(id),cx,y,pane.w-40,color(id));y=y+lh()+12
 local s
 if not (e and e.unlocked) then
  local a,b=t.mix and t.mix:match('PRPGE_R1_(%u+)_(%u+)_01')
  s=(T('TrLockedInfo','Unlock in the skill tree: the trader node after [CLASS].'):gsub('%[CLASS%]',TC.ClassName(a or id)..' + '..TC.ClassName(b or id)))
 else s=T('TrSoonInfo','This trader is off the network for now.') end
 for _,ln in ipairs(wrap(s,pane.w-80)) do centre(ui,ln,cx,y,pane.w-80,P.muted);y=y+lh()+3 end
end
local function drawTrader(ui,pane,id,e,mx,my)
 local t=TD.Get(id);local c=color(id);local tier=e.tier or 3;local info=TD.TIERS[tier]
 -- Header: portrait and identity.
 local hh=math.floor(math.max(lh()*9+40,math.min(pane.h*.44,300)))
 local fw=math.floor(math.min(240,pane.w*.27));local face={x=pane.x+12,y=pane.y+12,w=fw,h=hh-12}
 Skin.Rounded(ui,face.x-2,face.y-2,face.w+4,face.h+4,8,c,.9)
 ui:drawRect(face.x,face.y,face.w,face.h,1,P.well[1],P.well[2],P.well[3])
 local ph=face.h-lh()-10
 if not V.Portrait(ui,id,{x=face.x+1,y=face.y+1,w=face.w-2,h=ph-2}) then traderIcon(ui,id,face.x+fw/2-56,face.y+ph/2-56,112,.9) end
 ui:drawRect(face.x,face.y+ph,face.w,face.h-ph,.92,P.panel[1],P.panel[2],P.panel[3])
 centre(ui,TC.Business(id),face.x+fw/2,face.y+ph+4,fw-10,c)
 local tx=face.x+fw+16;local tw=pane.x+pane.w-12-tx;local y=pane.y+12
 traderIcon(ui,id,tx,y,lh(UIFont.Large)+6)
 line(ui,t.name,tx+lh(UIFont.Large)+14,y+2,tw-lh(UIFont.Large)-14,P.text,UIFont.Large);y=y+lh(UIFont.Large)+10
 para(ui,T('TrRole_'..id,TC.ClassName(id)),tx,y,tw,c,nil,2);y=y+lh()+lh()+14   -- v0.10.78: wraps, never shrinks
 y=V.Meter(ui,tx,y,tw,e.rep,tier)
 -- What the level means.
 local fx={}
 if info.price==nil then fx[#fx+1]=T('TrClosedShort','She will not trade with you')
 else
  if info.price~=0 then fx[#fx+1]=T('TrPrices','Prices')..' '..pct(info.price) end
  if info.pay~=0 then fx[#fx+1]=T('TrPayShort','Pays')..' '..pct(info.pay) end
  -- v0.10.64: no "Extra work N%" here (more trust, more work: it goes without saying).
 end
 line(ui,table.concat(fx,'   /   '),tx,y,tw,info.price==nil and red or P.muted,nil,.9);y=y+lh()+8
 -- What she says (typed out), and TALK.
 local l=TC.Line(id);local text=l and l.text or ''
 local shown=PDA.Animated() and math.min(#text,math.floor((now()-(l and l.at or 0))*55)) or #text
 local bubble={x=tx,y=y,w=tw,h=face.y+face.h-y}
 Skin.Rounded(ui,bubble.x,bubble.y,bubble.w,bubble.h,8,P.row,.9);ui:drawRect(bubble.x,bubble.y,3,bubble.h,1,c[1],c[2],c[3])
 local kw=math.min(130,tw*.25);local kr={x=bubble.x+bubble.w-kw-8,y=bubble.y+bubble.h-lh()-20,w=kw,h=lh()+12}
 local maxL=math.max(1,math.floor((bubble.h-16)/(lh()+2)))
 para(ui,'"'..PDA.Cut(text,shown)..'"',bubble.x+14,bubble.y+8,bubble.w-kw-34,P.text,nil,maxL)
 key(ui,kr,T('TrTalk','TALK'),false,inside(mx,my,kr),c)
 hit(ui,kr,function() TC.Speak(id,e.closed and 'Closed' or 'Talk',e.band);TC.Ask('Talk',{tr=id}) end,'talk')
 -- Money and countdowns.
 local ry=pane.y+hh+6
 local money=T('TrMoney','Your money')..': '..TC.Dollars(TC.Money(id))..(TC.CurrencyName(id) and (' ('..TC.CurrencyName(id)..')') or '')   -- 1.0.9
 local rs=T('TrSellsIn','New items in')..' '..TC.Duration(TC.Left(e.sellsIn or e.restockIn))..'   '..T('TrBuysIn','New requests in')..' '..TC.Duration(TC.Left(e.buysIn or e.restockIn))
 local nj=T('TrNextJob','Next job in')..' '..TC.Duration(TC.Left(e.rotateIn))
 -- v0.10.78: one row when everything fits at full size, else the countdowns get their own row.
 local mw,rw,nw=width(money,UIFont.Medium),width(rs),width(nj);local room=pane.w-32;local extra=0
 line(ui,money,pane.x+16,ry,room*.5,gold,UIFont.Medium)
 if mw+rw+nw+48<=room then
  line(ui,rs,pane.x+16+mw+24,ry+3,rw,P.muted);line(ui,nj,pane.x+pane.w-16-nw,ry+3,nw,amber)
 else
  local nx=math.max(pane.x+16+math.min(mw,room*.5)+16,pane.x+pane.w-16-nw);line(ui,nj,nx,ry+3,pane.x+pane.w-16-nx,amber)
  extra=lh()+4;line(ui,rs,pane.x+16,ry+lh(UIFont.Medium)+4,room,P.muted)
 end
 -- Page keys.
 local ky=ry+lh(UIFont.Medium)+8+extra;local kh=math.max(28,lh()+12);local pw=math.floor((pane.w-24-16)/3)
 local pages={{'shop',T('TrShop','SHOP')},{'wanted',T('TrWanted','WANTED')},{'jobs',T('TrJobs','JOBS')..(#(e.board or {})>0 and ' ('..#e.board..')' or '')}}
 for i,pg in ipairs(pages) do
  local r={x=pane.x+12+(i-1)*(pw+8),y=ky,w=pw,h=kh}
  key(ui,r,pg[2],V.state.page==pg[1],inside(mx,my,r),pg[1]=='jobs' and amber or nil)
  hit(ui,r,function()
   if V.state.page~=pg[1] then
    V.state.page=pg[1]
    if pg[1]=='jobs' then TC.Speak(id,#(e.board or {})>0 and 'JobOffer' or 'NoJob',e.band) end
   end
  end,'page:'..pg[1])
 end
 local area={x=pane.x+4,y=ky+kh+4,w=pane.w-8,h=pane.y+pane.h-(ky+kh+4)-4}
 if V.state.page=='shop' then shopPage(ui,area,e,mx,my)
 elseif V.state.page=='wanted' then wantedPage(ui,area,e,mx,my)
 else jobsPage(ui,area,e,mx,my) end
 -- v0.10.62: closed to you - the shop / wanted page is dimmed, crossed out and stamped.
 if e.closed and V.state.page~='jobs' then V.ClosedStamp(ui,area,e) end
end
-- A closed shop: dark veil, two red strokes across, a CLOSED stamp with the reason (and when
-- she opens again after a temporary shut) and a reminder that her jobs are still open.
function V.ClosedStamp(ui,area,e)
 ui:drawRect(area.x,area.y,area.w,area.h,.62,P.screen[1],P.screen[2],P.screen[3])
 local n=math.floor(math.max(area.w,area.h)/3)
 for k=0,n do local f=k/n
  ui:drawRect(area.x+area.w*f-3,area.y+area.h*f-3,7,7,.55,red[1],red[2],red[3])
  ui:drawRect(area.x+area.w*(1-f)-3,area.y+area.h*f-3,7,7,.55,red[1],red[2],red[3])
 end
 local title=T('TrClosedStamp','CLOSED');local sw=math.min(area.w-40,math.max(300,width(title,UIFont.Large)+80));local sh=lh(UIFont.Large)+lh()*3+44
 local sx,sy=area.x+(area.w-sw)/2,area.y+(area.h-sh)/2
 Skin.Rounded(ui,sx,sy,sw,sh,8,{.16,.03,.03},.96)
 ui:drawRectBorder(sx,sy,sw,sh,1,red[1],red[2],red[3]);ui:drawRectBorder(sx+3,sy+3,sw-6,sh-6,.7,red[1],red[2],red[3])
 local y=sy+12;centre(ui,title,sx+sw/2,y,sw-20,red,UIFont.Large);y=y+lh(UIFont.Large)+8
 local why=e.shutIn and (T('TrClosedFor','She has shut her shop to you for now. Back in')..' '..TC.Duration(TC.Left(e.shutIn))) or T('TrClosedInfo','She refuses to trade with you. Earn back her trust.')
 for _,ln in ipairs(wrap(why,sw-30,nil,2)) do centre(ui,ln,sx+sw/2,y,sw-24,e.shutIn and amber or P.text);y=y+lh()+3 end
 centre(ui,T('TrClosedJobs','Her jobs are still open.'),sx+sw/2,y+4,sw-24,P.phosphor,nil,.9)
end
function V.Render(ui)
 ui._trHits={};ui._lists={};pageSync('traders',function() TC.Sync(true) end)
 local mx,my=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
 local r={x=14,y=76,w=ui.width-28,h=ui.height-90}
 PDA.Panel(ui,r.x,r.y,r.w,r.h,P.edge)
 local lw=math.min(290,math.floor(r.w*.24))
 local left={x=r.x+10,y=r.y+10,w=lw,h=r.h-20}
 PDA.Panel(ui,left.x,left.y,left.w,left.h,P.edge)
 line(ui,T('TrRoster','SURVIVOR.NET TRADERS'),left.x+12,left.y+10,left.w-24,P.accent)
 local y=left.y+18+lh();local avail=left.h-(y-left.y)-8;local full=math.floor(lh()*3+14)
 -- v0.10.78: rows as tall as their three lines; if eight do not fit, two-line rows (the shop name is in the pane).
 local compact=full*#TD.ORDER>avail
 local rh=compact and math.max(math.floor(lh()*2+12),math.floor(avail/#TD.ORDER)) or math.max(full,math.floor(avail/#TD.ORDER))
 if not V.state.sel then for _,id in ipairs(TD.ORDER) do local e=TC.Trader(id);if e and e.unlocked and e.active then V.state.sel=id;break end end end
 V.state.sel=V.state.sel or 'MD'
 for _,id in ipairs(TD.ORDER) do
  local e=TC.Trader(id);local t=TD.Get(id);local rr={x=left.x+6,y=y,w=left.w-12,h=rh-4}
  local sel=V.state.sel==id;local hov=inside(mx,my,rr);local open=e and e.unlocked and t.active
  ui:drawRect(rr.x,rr.y,rr.w,rr.h,sel and .9 or hov and .7 or .45,sel and P.buttonHover[1] or P.row[1],sel and P.buttonHover[2] or P.row[2],sel and P.buttonHover[3] or P.row[3])
  local c=color(id);if sel then ui:drawRect(rr.x,rr.y,3,rr.h,1,c[1],c[2],c[3]) end
  local s=rr.h-6;traderIcon(ui,id,rr.x+4,rr.y+3,s,open and 1 or .38)
  if not open then glyph(ui,'Lock',rr.x+s-10,rr.y+s-12,16,amber) end
  local tx=rr.x+s+10;local tw=rr.w-s-14
  line(ui,t.name,tx,rr.y+3,tw,open and P.text or P.muted)
  if not compact then line(ui,TC.Business(id),tx,rr.y+5+lh(),tw,open and c or P.muted,nil,.8) end
  local status=not (e and e.unlocked) and T('TrLockedTag','LOCKED') or not t.active and T('TrSoonTag','COMING SOON') or (TC.TierName(e.tier)..'  '..((e.rep or 0)>0 and '+' or '')..(e.rep or 0))
  line(ui,status,tx,compact and rr.y+5+lh() or rr.y+7+2*lh(),tw,not (e and e.unlocked) and amber or not t.active and P.muted or ((e.rep or 0)<0 and red or gold),nil,.8)
  hit(ui,rr,function() if V.state.sel~=id then V.state.sel=id;if open then TC.Speak(id,e.closed and 'Closed' or 'Greet',e.band) end end end,'trader:'..id)
  y=y+rh
 end
 local pane={x=left.x+left.w+10,y=left.y,w=r.x+r.w-10-(left.x+left.w+10),h=left.h}
 PDA.Panel(ui,pane.x,pane.y,pane.w,pane.h,P.edge)
 local id=V.state.sel;local e=TC.Trader(id)
 if not TC.state then line(ui,T('MailConnecting','Connecting to SURVIVOR.NET...'),pane.x+16,pane.y+16,pane.w-32,P.muted)
 elseif e and e.unlocked and TD.Active(id) then drawTrader(ui,pane,id,e,mx,my)
 else drawLocked(ui,pane,id,e) end
 if TC.status and now()-TC.statusAt<4 then
  local s=TC.status;local w=math.min(width(s)+30,pane.w-40)
  Skin.Rounded(ui,pane.x+(pane.w-w)/2,pane.y+pane.h-lh()-22,w,lh()+14,6,P.screen,.95)
  centre(ui,s,pane.x+pane.w/2,pane.y+pane.h-lh()-15,pane.w-60,TC.statusOk and P.phosphor or red)
 end
end
function V.Click(ui,x,y)
 for _,h in ipairs(ui._trHits or {}) do
  if inside(x,y,h.r) then PDA.Sound('Key');pcall(h.fn,ui);return true end
 end
 return false
end
-- 1.0.8: the picker popup over the page; while it is open only its keys answer
local pickIcons={}
local pickCtx={P=P,line=line,key=key,lh=lh,inside=inside,red=red,skin=Skin,
 width=function(s,font) return tm():MeasureStringX(font or UIFont.Small,tostring(s))*ts() end,
 glyph=function(ui,name,x,y,s,c,a) if pickIcons[name]==nil then pickIcons[name]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..name..'.png') or false end;local tex=pickIcons[name];if tex then ui:drawTextureScaled(tex,x,y,s,s,a or 1,c[1],c[2],c[3]) end end,
 icon=function(ui,full,x,y,s) local tex=TC.ItemIcon(full);if tex then TC.DrawIcon(ui,tex,x,y,s) end end,
 panel=function(ui,x,y,w,h) Skin.Rounded(ui,x,y,w,h,8,P.screen,.98);PDA.Panel(ui,x,y,w,h,P.edge) end}
local baseRender=V.Render
function V.Render(ui)
 baseRender(ui)
 local o=Pick.open;if not o or o.page~='traders' then return end
 ui._trHits={}
 local mx,my=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
 Pick.Draw(ui,{x=14,y=76,w=ui.width-28,h=ui.height-90},mx,my,pickCtx,function(r,fn,id) hit(ui,r,fn,id) end)
end
PRPGE_PDATraders=V
return V
