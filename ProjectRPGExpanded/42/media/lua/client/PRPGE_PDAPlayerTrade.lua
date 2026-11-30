-- Survivor PDA 1.0.12 (user): the TRADE page of CONTACTS while a live trade with another survivor runs. Left: what
-- you carry (alike items grouped; click adds one, Shift + click all of them; what cannot be offered is shown with
-- the reason). Middle: YOU GIVE - your offer (click takes one back) and the money box (chips, ALL, 0). Right: YOU GET -
-- the other survivor's offer as they make it. READY under both; any change takes READY off for both; once both are
-- READY the swap plays (your things fly to them, theirs to you) and the server moves them; then TRADE COMPLETE! with
-- what you received. Your inventory is read once a second while the page is open, never each frame.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local Mail=require 'PRPGE_MailClient'
local Faces=require 'PRPGE_ContactPortrait'
local D=require 'PRPGE_PlayerTradeData'
local Q=require 'PRPGE_PlayerTradeClient'
local Cur=require 'PRPGE_Currency'
local V={scanAt=-100,rows={},cash=0,pend={},pendOut={},money=nil,sendAt=nil,SCAN=1}
local P=PDA.P
local gold={1,.83,.40};local red={1,.36,.30};local green={.40,.92,.55};local amber={1,.70,.26}
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function tm() return getTextManager() end
local function ts() return PDA.TextScale and PDA.TextScale() or 1 end
local function width(s,font) return tm():MeasureStringX(font or UIFont.Small,tostring(s))*ts() end
local function lh(font) return tm():MeasureStringY(font or UIFont.Small,'Ag')*ts() end
local T=Q.T
local function inside(x,y,r) return r and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h end
local function line(ui,s,x,y,maxW,c,font,a)
 s=tostring(s);local w=width(s,font);local sc=w>maxW and maxW/math.max(1,w) or 1
 if sc<.85 and maxW>0 then while #s>1 and width(s..'...',font)*.85>maxW do s=s:sub(1,#s-1) end;while #s>1 and s:byte(#s)>=128 and s:byte(#s)<192 do s=s:sub(1,#s-1) end;s=s..'...';w=width(s,font);sc=math.min(1,maxW/math.max(1,w)) end
 ui:drawTextZoomed(s,x,y,sc*ts(),c[1],c[2],c[3],a or 1,font or UIFont.Small);return sc
end
local function centre(ui,s,cx,y,maxW,c,font,a) local w=math.min(width(s,font),maxW);return line(ui,s,cx-w/2,y,maxW,c,font,a) end
local function key(ui,r,label,active,hover,c,disabled)
 c=disabled and P.muted or c or P.accent
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,6,active and P.buttonHover or hover and not disabled and P.button or P.screen,1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,disabled and .2 or active and .95 or hover and .7 or .35,c[1],c[2],c[3])
 if active then ui:drawRect(r.x+4,r.y+r.h-3,r.w-8,2,1,c[1],c[2],c[3]) end
 centre(ui,label,r.x+r.w/2,r.y+(r.h-lh())/2,r.w-8,disabled and P.muted or active and P.text or c,nil,disabled and .5 or 1)
end
local HOME=nil
local function home() if HOME==nil then local ok,H=pcall(require,'PRPGE_PDAHome');HOME=ok and type(H)=='table' and H or false end;return HOME or nil end
local function TC() if not PRPGE_TradersClient then pcall(require,'PRPGE_TradersClient') end;return PRPGE_TradersClient end
local function icon(ui,t,x,y,s,a)
 local C=TC();local tex=C and C.ItemIcon and C.ItemIcon(t)
 if tex then C.DrawIcon(ui,tex,x,y,s,a) else ui:drawRect(x+s*.2,y+s*.2,s*.6,s*.6,.4*(a or 1),P.row[1],P.row[2],P.row[3]) end
end
local function name(d)
 if d.cn or not TC() then return tostring(d.n or d.t or '?') end
 local n=TC().ItemName(d.t);if n=='' then n=tostring(d.n or d.t) end;return n
end
V.Name=name
local function money(n)
 local s=tostring(math.floor(n or 0));local out=s:reverse():gsub('(%d%d%d)','%1,'):reverse();if out:sub(1,1)==',' then out=out:sub(2) end
 return '$'..out
end
V.FmtMoney=money
local function shift() local ok,v=pcall(function() return isShiftKeyDown() end);return ok and v==true end
local function player() return getSpecificPlayer and getSpecificPlayer(0) or nil end
local function animated() return not PDA.Animated or PDA.Animated() end
----------------------------------------------------------------------------
-- What you carry (read once a second).
----------------------------------------------------------------------------
local function offered()
 local s=Q.s;local set={};if not s then return set end
 for _,d in ipairs(s.mine.it) do set[d.id]=true end;return set
end
function V.Scan(force)
 local t=now();if not force and t-V.scanAt<V.SCAN then return V.rows end
 V.scanAt=t;local p=player();if not p then V.rows={};return V.rows end
 for id,at in pairs(V.pend) do if t-at>3 then V.pend[id]=nil end end
 for id,at in pairs(V.pendOut) do if t-at>3 then V.pendOut[id]=nil end end
 local by,pdas=D.Index(p);local off=offered();local groups,list={},{}
 for id,it in pairs(by) do
  if not off[id] and not V.pend[id] then
   local why=D.Why(p,it,pdas)
   if why~='money' then
    local d=D.Desc(it);local k=D.Key(d)..'|'..tostring(why or '')
    local g=groups[k];if not g then g={d=d,ids={},n=0,why=why};groups[k]=g;list[#list+1]=g end
    g.ids[#g.ids+1]=id;g.n=g.n+1
   end
  end
 end
 table.sort(list,function(a,b) if (a.why==nil)~=(b.why==nil) then return a.why==nil end;local na,nb=tostring(a.d.n):lower(),tostring(b.d.n):lower();if na~=nb then return na<nb end;return (a.d.c or 101)<(b.d.c or 101) end)
 V.rows=list;V.cash=Cur.Value(p)
 return list
end
----------------------------------------------------------------------------
-- Drawing pieces.
----------------------------------------------------------------------------
local function lamp(ui,x,y,on,label)
 local c=on and green or P.muted;local s=math.floor(lh()*.7)
 ui:drawRect(x,y+(lh()-s)/2,s,s,on and (.75+.25*math.sin(now()*5)) or .35,c[1],c[2],c[3])
 line(ui,label,x+s+6,y,200,c)
end
local function badge(ui,x,y,txt,c)
 local w=width(txt)+8;ui:drawRect(x-w,y,w,lh()+2,.85,P.screen[1],P.screen[2],P.screen[3]);line(ui,txt,x-w+4,y+1,w,c or P.text)
end
local function tile(ui,r,g,hover,c,a)
 ui:drawRect(r.x,r.y,r.w,r.h,.9,P.well[1],P.well[2],P.well[3])
 ui:drawRectBorder(r.x,r.y,r.w,r.h,hover and .95 or .45,c[1],c[2],c[3])
 local s=math.floor(math.min(r.w,r.h)*.62);icon(ui,g.d.t,r.x+(r.w-s)/2,r.y+(r.h-s)/2-lh()*.15,s,a)
 if g.n>1 then badge(ui,r.x+r.w-2,r.y+2,'x'..g.n,gold) end
 if g.d.f then line(ui,'+'..g.d.f,r.x+4,r.y+2,r.w*.5,amber) end
 if g.d.c then local cc=g.d.c>=60 and green or g.d.c>=25 and amber or red;ui:drawRect(r.x+4,r.y+r.h-6,(r.w-8)*g.d.c/100,3,.9,cc[1],cc[2],cc[3]) end
end
-- a grid of grouped items; fn(g) on a click (nil: read only); returns the hovered group
local function grid(ui,area,id,groups,mx,my,hit,c,fn)
 local cols=math.max(3,math.floor(area.w/math.max(56,lh()*3.4)));local tw=math.floor((area.w-8-(cols-1)*6)/cols)
 local th=tw;local rows={}
 for i,g in ipairs(groups) do local rr=math.floor((i-1)/cols)+1;rows[rr]=rows[rr] or {};rows[rr][#rows[rr]+1]=g end
 local H=home();local shown=H and H.ListView and H.ListView(ui,id,rows,area,area.y,th+6,area.y+area.h) or rows
 local over=nil
 for ri,row in ipairs(shown) do
  local y=area.y+(ri-1)*(th+6);if y+th>area.y+area.h+1 then break end
  for ci,g in ipairs(row) do
   local r={x=area.x+(ci-1)*(tw+6),y=y,w=tw,h=th};local hov=inside(mx,my,r)
   tile(ui,r,g,hov and fn~=nil,c);if hov then over=g end
   if fn then hit(r,function() fn(g) end,id..':'..ci..':'..ri) end
  end
 end
 return over
end
local function why(w) return T('TrdWhy_'..tostring(w),tostring(w)) end
-- 1.0.12: the courier fee as the server sees it (free near each other: the same house or base)
local function sub2(s,k,v) local i,j=string.find(s,'['..k..']',1,true);if i then return s:sub(1,i-1)..tostring(v)..s:sub(j+1) end;return s end
function V.FeeText(f)
 if type(f)~='table' then return nil,nil end
 local d=tonumber(f.d)
 if (tonumber(f.m) or 0)==0 and d then return sub2(T('TrdFeeFree','Close together ([D] tiles): no courier fee'),'D',math.floor(d)),P.phosphor end
 if not d then return T('TrdFeeFar','Courier fee: far away'),amber end
 local s=T('TrdFeeLine','Courier fee [D] tiles away: you pay [MINE], they pay [THEIRS]')
 s=sub2(sub2(sub2(s,'D',math.floor(d)),'MINE',money(tonumber(f.mine) or 0)),'THEIRS',money(tonumber(f.their) or 0))
 -- the rule itself, so nobody has to guess (2026-11-05 report: 'only blind guesses of the courier fee')
 if tonumber(f.b) and tonumber(f.kc) and tonumber(f.p) then
  local h=T('TrdFeeHow','[D] tiles apart (free within [N]): [B] + [K] a kg, x[M], + [P]% of the money sent')
  h=sub2(sub2(sub2(sub2(sub2(sub2(h,'D',math.floor(d)),'N',math.floor(tonumber(f.free) or 0)),'B',money(tonumber(f.b))),'K',money(tonumber(f.kc))),'M',math.floor(tonumber(f.m) or 1)),'P',tonumber(f.p))
  return h,amber
 end
 return s,amber
end
-- the fee each side pays, for the head of its offer panel
function V.FeeHead(f,mine)
 if type(f)~='table' then return nil,nil end
 local d=tonumber(f.d)
 if not d then return T('TrdFeeFar','Courier fee: distance unknown'),amber end
 if (tonumber(f.m) or 0)==0 then return T('TrdFeeNone','No courier fee: close together'),P.phosphor end
 if mine then return sub2(T('TrdFeeMine','Courier fee you pay: [MONEY]'),'MONEY',money(tonumber(f.mine) or 0)),amber end
 return sub2(T('TrdFeeTheirs','Courier fee they pay: [MONEY]'),'MONEY',money(tonumber(f.their) or 0)),amber
end
local function sub(g)
 local out={};if g.n>1 then out[#out+1]='x'..g.n end
 if g.d.c then out[#out+1]=tostring(g.d.c)..'%' end
 if g.d.f then out[#out+1]=T('TrdForged','Forged')..' +'..g.d.f end
 return table.concat(out,'  //  ')
end
local function inventory(ui,area,mx,my,hit,locked)
 PDA.Panel(ui,area.x,area.y,area.w,area.h,P.edge)
 local y=area.y+10
 line(ui,T('TrdYourItems','YOUR ITEMS'),area.x+12,y,area.w-24,P.accent);y=y+lh()+2
 line(ui,T('TrdAddHint','Click: add one  //  Shift + click: all'),area.x+12,y,area.w-24,P.muted);y=y+lh()+8
 local rows=V.Scan(false)
 local rh=math.max(40,math.floor(lh()*2+12));local body={x=area.x+6,y=y,w=area.w-12,h=area.y+area.h-y-8}
 if #rows==0 then line(ui,T('TrdNothing','You carry nothing that can be traded.'),area.x+12,y+6,area.w-24,P.muted);return end
 local H=home();local shown=H and H.ListView and H.ListView(ui,'trade_inv',rows,body,y,rh,body.y+body.h) or rows
 local s=Q.s;local room=(s and s.max or D.MAX_ITEMS)-(s and #s.mine.it or 0)
 for i,g in ipairs(shown) do
  local r={x=body.x+4,y=y+(i-1)*rh,w=body.w-14,h=rh-4};if r.y+r.h>body.y+body.h+1 then break end
  local can=g.why==nil and not locked and room>0;local hov=inside(mx,my,r)
  Skin.Rounded(ui,r.x,r.y,r.w,r.h,5,hov and can and P.buttonHover or P.row,can and 1 or .55)
  local is=r.h-8;icon(ui,g.d.t,r.x+4,r.y+4,is,g.why and .45 or 1)
  local tx=r.x+is+12;local tw=r.w-is-40
  line(ui,tostring(g.d.n or name(g.d)),tx,r.y+4,tw,g.why and P.muted or P.text)   -- your own item: its own name
  local s2=g.why and why(g.why) or sub(g)
  line(ui,s2,tx,r.y+4+lh()+2,tw,g.why and red or P.muted)
  if can then
   centre(ui,'+',r.x+r.w-16,r.y+(r.h-lh(UIFont.Medium))/2,20,hov and gold or P.accent,UIFont.Medium)
   hit(r,function()
    local n=shift() and math.min(#g.ids,room) or 1;local ids={}
    for k=1,n do ids[k]=g.ids[k];V.pend[g.ids[k]]=now() end
    V.scanAt=-100;Q.Put(ids);PDA.Sound('RLChipOn')
   end,'trade_add:'..i)
  end
 end
end
local CHIPS={-1000,-100,-10,-1,0,1,10,100,1000,'all'}
local function moneyBox(ui,r,mx,my,hit,mine,o,locked)
 PDA.Panel(ui,r.x,r.y,r.w,r.h,mine and gold or P.edge)
 local shownM=mine and (V.money or o.m) or o.m
 local y=r.y+8
 line(ui,T('TrdMoney','MONEY'),r.x+12,y,r.w*.4,P.muted)
 if mine then local c=T('TrdCarried','Carried')..': '..money(V.cash);line(ui,c,r.x+r.w-12-math.min(width(c),r.w*.55),y,r.w*.55,P.muted) end
 y=y+lh()+2
 local sc=line(ui,money(shownM or 0),r.x+12,y,r.w-24,(shownM or 0)>0 and gold or P.muted,UIFont.Large);y=y+lh(UIFont.Large)*sc+6
 if not mine then return end
 local kh=math.max(24,lh()+8);local kw=math.floor((r.w-24-4*4)/5)
 for i,v in ipairs(CHIPS) do
  local row=i<=5 and 0 or 1;local col=(i-1)%5
  local kr={x=r.x+12+col*(kw+4),y=y+row*(kh+4),w=kw,h=kh}
  local label=v=='all' and T('TrdAll','ALL') or v==0 and '0' or ((v>0 and '+' or '-')..(math.abs(v)>=1000 and (math.floor(math.abs(v)/1000)..'K') or tostring(math.abs(v))))
  key(ui,kr,label,false,inside(mx,my,kr),v=='all' and gold or (type(v)=='number' and v<0) and red or P.accent,locked)
  if not locked then hit(kr,function()
   local cur=V.money or o.m or 0
   if v=='all' then cur=V.cash elseif v==0 then cur=0 else cur=cur+v end
   V.money=clamp(math.floor(cur),0,math.min(V.cash,D.MONEY_MAX));V.sendAt=now()+.35;V.moneyAt=now()
   PDA.Sound(type(v)=='number' and v<0 and 'RLChipOff' or 'RLChipOn')
  end,'trade_money:'..i) end
 end
end
local function offerPanel(ui,r,mx,my,hit,mine,o,who,locked)
 local c=mine and gold or P.phosphor
 PDA.Panel(ui,r.x,r.y,r.w,r.h,o.r and green or c)
 local y=r.y+10
 line(ui,mine and T('TrdYouGive','YOU GIVE') or T('TrdYouGet','YOU GET'),r.x+12,y,r.w*.5,c,UIFont.Medium)
 local rl=o.r and T('TrdReady','READY') or T('TrdNotReady','NOT READY')
 lamp(ui,r.x+r.w-22-width(rl)-lh()*.7,y+(lh(UIFont.Medium)-lh())/2,o.r,rl)
 y=y+lh(UIFont.Medium)+4
 if not mine then line(ui,who,r.x+12,y,r.w-24,P.muted);y=y+lh()+4 end
 if o.fee then line(ui,o.fee,r.x+12,y,r.w-24,o.feeC or amber);y=y+lh()+4 end
 local kh=math.max(24,lh()+8);local mh=mine and (lh()*2+lh(UIFont.Large)+kh*2+30) or (lh()+lh(UIFont.Large)+22)
 local items=o.it;if mine then local keep={};for _,d in ipairs(items) do if not V.pendOut[d.id] then keep[#keep+1]=d end end;items=keep end
 local groups=D.Group(items)
 local area={x=r.x+10,y=y+2,w=r.w-20,h=r.y+r.h-mh-14-y-lh()-6}
 local over
 if #groups==0 then centre(ui,mine and T('TrdGiveEmpty','Click your items to offer them.') or T('TrdGetEmpty','Nothing offered yet.'),r.x+r.w/2,area.y+area.h/2-lh()/2,r.w-30,P.muted)
 else over=grid(ui,area,mine and 'trade_give' or 'trade_get',groups,mx,my,hit,mine and gold or P.phosphor,(mine and not locked) and function(g)
   local n=shift() and #g.ids or 1;local ids={}
   for k=1,n do ids[k]=g.ids[#g.ids-k+1];V.pendOut[ids[k]]=now() end
   V.scanAt=-100;Q.Take(ids);PDA.Sound('RLChipOff')
  end or nil) end
 local cnt=tostring(#o.it)..' / '..tostring(Q.s and Q.s.max or D.MAX_ITEMS)
 local info=over and (name(over.d)..(sub(over)~='' and ('  //  '..sub(over)) or '')) or (mine and T('TrdTakeHint','Click an item to take it back') or '')
 line(ui,info,r.x+12,r.y+r.h-mh-10-lh(),r.w-30-width(cnt),over and P.text or P.muted)
 line(ui,cnt,r.x+r.w-12-width(cnt),r.y+r.h-mh-10-lh(),width(cnt)+2,P.muted)
 moneyBox(ui,{x=r.x+8,y=r.y+r.h-mh-6,w=r.w-16,h=mh},mx,my,hit,mine,o,locked)
end
----------------------------------------------------------------------------
-- The swap and the end.
----------------------------------------------------------------------------
local function ease(k) return 1-(1-k)^3 end
local function well(ui,r,slot,u,label,c)
 ui:drawRect(r.x,r.y,r.w,r.h,1,P.well[1],P.well[2],P.well[3]);ui:drawRectBorder(r.x,r.y,r.w,r.h,.8,c[1],c[2],c[3])
 local ct=Mail.Contact and u and Mail.Contact(u)
 if u and u~='' then Faces.Place(slot,ui,r.x+1,r.y+1,r.w-2,r.h-2,{u=u,look=ct and ct.look,on=true}) end
 centre(ui,label,r.x+r.w/2,r.y+r.h+6,r.w+40,c)
end
function V.Swap(ui,body,s)
 local t=now();local dur=(s.swap or D.SWAP_MS)/1000;local k=clamp((t-(Q.swapAt or t))/dur,0,1)
 if not animated() then k=1 end
 ui:drawRect(body.x,body.y,body.w,body.h,.94,P.screen[1],P.screen[2],P.screen[3])
 PDA.Panel(ui,body.x,body.y,body.w,body.h,gold)
 local wh=math.floor(math.min(body.h*.38,body.w*.2));local ww=math.floor(wh*.7);local cy=body.y+body.h*.3
 local L={x=body.x+body.w*.12,y=cy-wh/2,w=ww,h=wh};local R={x=body.x+body.w*.88-ww,y=cy-wh/2,w=ww,h=wh}
 local me=player();local mu=me and me.getUsername and tostring(me:getUsername() or '') or ''
 well(ui,L,'trade_me',mu,T('TrdYou','YOU'),gold);well(ui,R,'trade_them',s.other.u,tostring(s.other.n or s.other.u),P.phosphor)
 local x0,x1=L.x+L.w+10,R.x-10;local is=math.floor(math.max(32,wh*.32))
 local function fly(groups,m,dir,c)
  local n=math.min(8,#groups)+(m>0 and 1 or 0)
  for i=1,n do
   local d=(i-1)*.07;local u=clamp((k-.08-d)/.62,0,1)
   if u>0 and u<1 then
    local e=ease(u);local x=dir>0 and (x0+(x1-x0-is)*e) or (x1-is-(x1-x0-is)*e);local y=cy-is/2-math.sin(u*math.pi)*wh*.45*(dir>0 and 1 or -.6)
    for tr=1,4 do local te=ease(clamp(u-tr*.035,0,1));local tx=dir>0 and (x0+(x1-x0-is)*te) or (x1-is-(x1-x0-is)*te);ui:drawRect(tx+is/2-2,y+is/2-2,4,4,.25/tr,c[1],c[2],c[3]) end
    local g=groups[i]
    if g then icon(ui,g.d.t,x,y,is) else centre(ui,money(m),x+is/2,y+is/2-lh(UIFont.Medium)/2,is*3,gold,UIFont.Medium) end
   end
  end
 end
 local gm,gt=D.Group(s.mine.it),D.Group(s.theirs.it)
 fly(gm,s.mine.m,1,gold);fly(gt,s.theirs.m,-1,P.phosphor)
 -- what goes over, under each survivor (also with the PDA animations off)
 local function list_(groups,m,w,c)
  local sz=math.max(28,math.floor(lh()*2));local per=math.max(1,math.floor((w.w+60)/(sz+4)));local x0=w.x+w.w/2-math.min(per,#groups)*(sz+4)/2;local y=w.y+w.h+lh()+14
  for i,g in ipairs(groups) do if i>per*2 then break end;local col=(i-1)%per;local row=math.floor((i-1)/per)
   local rr={x=x0+col*(sz+4),y=y+row*(sz+4),w=sz,h=sz};tile(ui,rr,g,false,c) end
  if m>0 then centre(ui,money(m),w.x+w.w/2,y+(math.min(2,math.ceil(#groups/per)))*(sz+4)+4,w.w+60,gold) end
 end
 list_(gm,s.mine.m,L,gold);list_(gt,s.theirs.m,R,P.phosphor)
 local pulse=.6+.4*math.sin(t*8)
 centre(ui,T('TrdTrading','TRADING...'),body.x+body.w/2,body.y+body.h*.78,body.w-40,gold,UIFont.Large,pulse)
 local bw=body.w*.5;local bx=body.x+(body.w-bw)/2;local by=body.y+body.h*.78+lh(UIFont.Large)+10
 ui:drawRect(bx,by,bw,5,.35,P.row[1],P.row[2],P.row[3]);ui:drawRect(bx,by,bw*k,5,.95,gold[1],gold[2],gold[3])
end
function V.End(ui,body,mx,my,hit)
 local e=Q.last;local t=now();local age=t-e.at
 PDA.Panel(ui,body.x,body.y,body.w,body.h,e.kind=='done' and green or red)
 local cx=body.x+body.w/2;local y=body.y+body.h*.08
 if e.kind=='done' then
  local f=animated() and clamp(age/.4,0,1) or 1
  centre(ui,T('TrdComplete','TRADE COMPLETE!'),cx,y,body.w-40,green,UIFont.Large,f);y=y+lh(UIFont.Large)+6
  centre(ui,T('TrdWith','With')..' '..tostring(e.n or ''),cx,y,body.w-40,P.muted);y=y+lh()+4
  if (tonumber(e.fee) or 0)>0 then centre(ui,sub2(T('TrdFeePaid','Courier fee paid: [MONEY]'),'MONEY',money(e.fee)),cx,y,body.w-40,amber) end;y=y+lh()+10
  local half=math.floor((body.w-60)/2)
  for side=1,2 do
   local got=side==1;local x=body.x+20+(side-1)*(half+20)
   local list_,m=got and e.got or e.gave,got and e.gotM or e.gaveM
   local area={x=x,y=y+lh(UIFont.Medium)+8,w=half,h=body.y+body.h-y-lh(UIFont.Medium)-math.max(40,lh(UIFont.Medium)+16)-50}
   line(ui,got and T('TrdReceived','RECEIVED') or T('TrdGave','GAVE'),x,y,half,got and gold or P.muted,UIFont.Medium)
   local groups=D.Group(list_)
   if m>0 then line(ui,money(m),x+half-width(money(m),UIFont.Medium),y,half*.5,gold,UIFont.Medium) end
   if #groups==0 then line(ui,'-',x,area.y,half,P.muted) else grid(ui,area,got and 'trade_got' or 'trade_gave',groups,mx,my,function() end,got and gold or P.edge,nil) end
  end
  if animated() and age<2.2 then
   for i=1,40 do
    local s=i*1.618;local x=body.x+((s*173)%1)*body.w;local yy=body.y+(((age)*(.45+(i%5)*.12)+(s*.37)%1)%1)*body.h
    local col=i%3==0 and gold or i%3==1 and green or P.text
    ui:drawRect(x+math.sin(age*6+i)*6,yy,4,7,.8*(1-age/2.2),col[1],col[2],col[3])
   end
  end
 else
  centre(ui,T('TrdClosed','TRADE CLOSED'),cx,body.y+body.h*.3,body.w-40,red,UIFont.Large);local yy=body.y+body.h*.3+lh(UIFont.Large)+10
  local w=e.why;local who=tostring(e.by or '')
  local msg=e.mine and T('TrdWhy_youcancel','You cancelled the trade.') or (T('TrdEnd_'..w,'The trade ended.'):gsub('%[NAME%]',function() return who end))
  centre(ui,msg,cx,yy,body.w-40,P.text)
  centre(ui,T('TrdNothingMoved','Nothing changed hands.'),cx,yy+lh()+6,body.w-40,P.muted)
 end
 local kh=math.max(40,lh(UIFont.Medium)+16);local kr={x=cx-110,y=body.y+body.h-kh-16,w=220,h=kh}
 key(ui,kr,T('TrdCloseKey','CLOSE'),false,inside(mx,my,kr),e.kind=='done' and green or P.accent)
 hit(kr,function() Q.CloseEnd();Faces.HideAll() end,'trade_close')
end
----------------------------------------------------------------------------
-- The page.
----------------------------------------------------------------------------
function V.Active() return Q.Active() end
function V.Draw(ui,r,mx,my,hit)
 local s=Q.s;local t=now()
 -- your own offer changed: read the inventory again (not for the other survivor's changes)
 if s and s.rev~=V.rev then
  V.rev=s.rev;local k={};for _,d in ipairs(s.mine and s.mine.it or {}) do k[#k+1]=tostring(d.id) end;k=table.concat(k,',')
  if k~=V.mineKey then V.mineKey=k;V.scanAt=-100 end
 end
 -- money waits for the clicks to stop, then goes to the server
 if V.sendAt and t>=V.sendAt then V.sendAt=nil;Q.Money(V.money or 0) end
 if s and V.money and not V.sendAt and (s.mine.m==V.money or t-(V.moneyAt or 0)>2) then V.money=nil end
 local pad=12;local hh=math.max(64,math.floor(lh(UIFont.Large)+lh()+26))
 local head={x=r.x+pad,y=r.y+pad,w=r.w-pad*2,h=hh}
 PDA.Panel(ui,head.x,head.y,head.w,head.h,gold)
 local other=s and s.other or {}
 local fw=math.floor((hh-12)*.75);local fr={x=head.x+8,y=head.y+6,w=fw,h=hh-12}
 ui:drawRect(fr.x,fr.y,fr.w,fr.h,1,P.well[1],P.well[2],P.well[3])
 if s then local ct=Mail.Contact(other.u);Faces.Place('trade_head',ui,fr.x+1,fr.y+1,fr.w-2,fr.h-2,{u=other.u,look=ct and ct.look,on=true}) end
 local tx=fr.x+fr.w+14
 line(ui,T('TrdTitle','TRADE WITH'),tx,head.y+8,head.w*.4,P.muted)
 line(ui,s and tostring(other.n or other.u) or (Q.last and tostring(Q.last.n or Q.last.by or '') or ''),tx,head.y+10+lh(),head.w*.4,P.text,UIFont.Large)
 local body={x=r.x+pad,y=head.y+head.h+10,w=r.w-pad*2,h=r.y+r.h-pad-(head.y+head.h+10)}
 if not s then
  if Q.last then V.End(ui,body,mx,my,hit) end
  return
 end
 local locked=s.st=='swap'
 -- status and CANCEL
 local kh=math.max(30,lh()+14);local cw=math.max(140,width(T('TrdCancel','CANCEL TRADE'))+30)
 local cr={x=head.x+head.w-cw-12,y=head.y+(head.h-kh)/2,w=cw,h=kh}
 key(ui,cr,T('TrdCancel','CANCEL TRADE'),false,inside(mx,my,cr),red,locked)
 if not locked then hit(cr,function() Q.Cancel() end,'trade_cancel') end
 local st
 if locked then st=T('TrdStSwap','Both are READY: trading...')
 elseif s.mine.r and not s.theirs.r then st=(T('TrdStWaitThem','Waiting for [NAME] to press READY'):gsub('%[NAME%]',function() return tostring(other.n) end))
 elseif s.theirs.r and not s.mine.r then st=(T('TrdStTheyReady','[NAME] is READY: check the offer and press READY'):gsub('%[NAME%]',function() return tostring(other.n) end))
 else st=T('TrdStOpen','Put items and money, then both press READY') end
 local sx=tx+head.w*.42;line(ui,st,sx,head.y+(head.h-lh())/2,cr.x-sx-12,locked and gold or P.text)
 if locked then V.Swap(ui,body,s);return end
 -- the three columns and READY
 local fh=math.max(44,math.floor(lh(UIFont.Medium)+20));local note=lh()+8
 local colH=body.h-fh-note-10
 local iw=math.floor(body.w*.32);local ow=math.floor((body.w-iw-20)/2)
 inventory(ui,{x=body.x,y=body.y,w=iw,h=body.h},mx,my,hit,locked)
 local gx=body.x+iw+10
 local mf,mc=V.FeeHead(s.fee,true);local tf,tc=V.FeeHead(s.fee,false)
 offerPanel(ui,{x=gx,y=body.y,w=ow,h=colH},mx,my,hit,true,{it=s.mine.it,m=s.mine.m,r=s.mine.r,fee=mf,feeC=mc},nil,locked)
 offerPanel(ui,{x=gx+ow+10,y=body.y,w=ow,h=colH},mx,my,hit,false,{it=s.theirs.it,m=s.theirs.m,r=s.theirs.r,fee=tf,feeC=tc},tostring(other.n or other.u),locked)
 local rr={x=gx,y=body.y+colH+8,w=ow*2+10,h=fh}
 local label=s.mine.r and T('TrdUnready','READY - click to change the offer') or T('TrdReadyKey','READY')
 local pulse=s.theirs.r and not s.mine.r
 key(ui,rr,label,s.mine.r,inside(mx,my,rr),s.mine.r and green or pulse and gold or P.accent)
 if pulse then ui:drawRectBorder(rr.x-2,rr.y-2,rr.w+4,rr.h+4,.4+.4*math.sin(t*6),gold[1],gold[2],gold[3]) end
 hit(rr,function() Q.Ready(not s.mine.r) end,'trade_ready')
 local ft,fc=V.FeeText(s.fee)
 local msg=Q.status and t-Q.statusAt<5 and Q.status or ft or T('TrdNote','Any change takes READY off for both survivors.')
 line(ui,msg,gx,rr.y+rr.h+6,rr.w,Q.status and t-Q.statusAt<5 and (Q.statusOk and P.phosphor or red) or fc or P.muted)
end
PRPGE_PDAPlayerTrade=V
return V
