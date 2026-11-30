-- Survivor PDA 1.0.12 (user): Bank > FORGE > MARROW WEAVING. A piece of clothing of the inventory (worn or carried) is
-- enhanced +1 .. +10 with money and Evil Marrow, like a weapon at the forge: pick it (left), the stage shows it in the
-- rune circle with its level's colour (the weapon forge's own stage, G.Stage), the right side shows the chances
-- (success, one level down, destroyed), the cost, its protection now and after, and its bonuses (+5 / +7 / +10). WEAVE
-- sends the try to the server (server/PRPGE_BankClothForge.lua decides); the stage builds up before the result shows.
if isServer and isServer() and not (isClient and isClient()) then return {} end
local G=PRPGE_PDAForge;if type(G)~='table' or not G.FX or not G.Stage then return {} end
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local TC=require 'PRPGE_TradersClient'
local B=require 'PRPGE_PDABank'
local C=require 'PRPGE_ClothForgeData'
local U=B.U;local P=PDA.P;local FX=G.FX
local gold,red,green,amber=U.gold,U.red,U.green,U.amber
local line,centre,glyph,hit,inside,width,lh,money,clamp,now,sound=U.line,U.centre,U.glyph,U.hit,U.inside,U.width,U.lh,U.money,U.clamp,U.now,U.sound
local function T(k,fb) return TC.T and TC.T(k,fb) or fb end
local function sub(s,k,v) local i,j=string.find(s,'['..k..']',1,true);if i then return s:sub(1,i-1)..tostring(v)..s:sub(j+1) end;return s end
local MARROW={1,.84,.25}
local W={sel=nil,anim=nil,result=nil,list=nil,listAt=-10,lv={}}
local function cfg() return B.state and type(B.state.cloth)=='table' and B.state.cloth or {} end
local function idOf(it) local ok,id=pcall(function() return it:getID() end);return ok and id or nil end
local function held(it) local a=W.anim;if not a or not it then return nil end;if idOf(it)==a.id then return a end;return nil end
local function levelOf(it)
 local a=held(it);if a then return a.from end
 local id=idOf(it);if id and W.lv[id] then return W.lv[id] end
 return C.Level(it)
end
W.levelOf=levelOf;W.pickText=nil;W.holdText=nil
local function price(lv) return math.floor((C.PRICE[lv] or 0)*(tonumber(cfg().pp) or 100)/100+.5) end
local function marrow(lv) return math.floor((C.MARROW[lv] or 0)*(tonumber(cfg().mp) or 100)/100+.5) end
local function worn(it) local ok,w=pcall(function() return it:isWorn() end);return ok and w==true end
-- the clothing of the main inventory (worn pieces too), read once a second; kept while a try plays
local function clothes()
 local t=now();if W.list and t-W.listAt<1 then return W.list end
 if W.list and (W.anim or W.hold) then return W.list end
 W.listAt=t
 local out={};local p=G.Player();local inv=p and p.getInventory and p:getInventory();local items=inv and inv:getItems()
 if items then for i=0,items:size()-1 do local it=items:get(i);if C.IsCloth(it) then out[#out+1]=it end end end
 table.sort(out,function(a,b) local wa,wb=worn(a),worn(b);if wa~=wb then return wa end;local la,lb=levelOf(a),levelOf(b);if la~=lb then return la>lb end;return tostring(a:getName())<tostring(b:getName()) end)
 W.list=out;return out
end
W.Clothes=clothes
local function marrowHave()
 local t=now();if W.matN and t-(W.matAt or -10)<1 then return W.matN end;W.matAt=t
 local p=G.Player();local inv=p and p.getInventory and p:getInventory();local n=0
 if inv then local ok,c=pcall(function() return inv:getCountType(C.MARROW_ITEM) end);if ok and tonumber(c) then n=tonumber(c) end end
 W.matN=n;return n
end
function W.Busy() return W.anim~=nil or W.hold~=nil end
function W.Frozen() local a=W.anim;if a then return a.bal0-a.price end;return nil end
-- a main stat now and at another level (the levels' share only; the bonuses stay as they are)
local STATS={{'BiteDefense','CF_bite','Bite protection','pct'},{'ScratchDefense','CF_scratch','Scratch protection','pct'},{'BulletDefense','CF_bullet','Bullet protection','pct'},
 {'Insulation','CF_ins','Warmth','frac'},{'Windresistance','CF_wind','Wind protection','frac'},{'WaterResistance','CF_water','Rain protection','frac'}}
local function base(it)
 local okM,m=pcall(function() return it:getModData() end);m=okM and type(m)=='table' and m or {}
 if m.PRPGE_CBase then return m end
 local b={PRPGE_CCov=C.Covers(it)};for _,s in ipairs(C.MAIN) do b['PRPGE_CB_'..s]=C.GetNum(it,'get'..s) end;b.PRPGE_CB_ConditionMax=C.GetNum(it,'getConditionMax')
 return b
end
local function statRows(it,from,to)
 local b=base(it);local out={}
 for _,e in ipairs(STATS) do
  local cur=C.GetNum(it,'get'..e[1]);local a0,a1=C.StatAt(b,e[1],from),C.StatAt(b,e[1],to)
  if cur and a0 and a1 and (cur>0 or a1>a0) then
   local nx=cur+(a1-a0)
   local fmt=e[4]=='pct' and function(v) return tostring(math.floor(v+.5))..' %' end or function(v) return string.format('%.1f',math.floor(v*1000+.5)/10)..' %' end
   out[#out+1]={T(e[2],e[3]),fmt(cur),fmt(math.min(C.TOP[e[1]],nx)),nx>cur+1e-6}
  end
 end
 local cm=C.GetNum(it,'getConditionMax');local c0,c1=C.CondMaxAt(b,from),C.CondMaxAt(b,to)
 if cm and c0 and c1 then out[#out+1]={T('FG_dura','Durability'),tostring(math.floor(cm)),tostring(math.floor(cm+(c1-c0))),c1>c0} end
 return out
end
----------------------------------------------------------------------------
-- WEAVE: the try, the build-up, the result
----------------------------------------------------------------------------
local TICK=.32
local function try(it)
 if W.anim or not it then return end
 local f=levelOf(it);if f>=C.MAX then return end
 local tgt=f+1;local pr=price(tgt)
 if (tonumber(B.state and B.state.bal) or 0)<pr then B.Status(T('BankNoFunds','Not enough money in the bank'),false);sound('Deny');return end
 if marrowHave()<marrow(tgt) then B.Status(T('BankWeaveNoMarrow','Not enough Evil Marrow'),false);sound('Deny');return end
 W.result=nil
 W.anim={t0=now(),dur=C.WeaveDur(tgt),id=idOf(it),tgt=tgt,from=f,price=pr,bal0=tonumber(B.state.bal) or 0,tick=now(),name=it:getName(),tex=G.TexOf(it),have=marrowHave(),rows=statRows(it,f,tgt)}
 G.RpgSound('RPG_EnhanceStart');B.Ask('Weave',{id=idOf(it)})
end
W.Try=try
W.HOLD=1.2
local function update()
 local h=W.hold;if h and now()-h.at>=W.HOLD then W.hold=nil;W.sel=nil;W.list=nil;sound('BatteryDead');sound('Deny') end
 local a=W.anim;if not a then return end
 local t=now();local k=clamp((t-a.t0)/a.dur,0,1)
 local gap=TICK*(1-k*.82);if t-a.tick>=gap and k<1 then a.tick=t;G.RpgSound('RPG_EnhanceTick');W.hitAt=t;W.burst=(W.burst or 0)+4+math.floor(k*14) end
 if a.fail then W.anim=nil;B.Status(T(tostring(a.fail),tostring(a.fail)),false);sound('Deny');return end
 if k>=1 and not a.r and t-a.t0>a.dur+6 then W.anim=nil;B.Status(T('BankFailed','The bank could not do that'),false);return end
 if k<1 or not a.r then return end
 local r=a.r;W.anim=nil;W.result={r=r,at=t,name=a.name,tex=a.tex,from=a.from,tgt=a.tgt}
 W.boom={kind=r.res,at=t};W.hitAt=nil
 if r.res=='success' then W.burst=40+(r.to or 1)*4;W.burstV=3;W.burstC=C.Color(r.to) elseif r.res=='fail' then W.burst=18;W.burstV=1.6;W.burstC={.75,.55,.35} else W.burst=26;W.burstV=2.6;W.burstC={.55,.48,.42};W.burstKind='shard';W.smoke=10 end
 if r.res=='success' then W.lv[r.id]=r.to;G.RpgSound((r.to or 0)>=7 and 'RPG_EnhanceLegendary' or (r.to or 0)>=4 and 'RPG_EnhanceRare' or 'RPG_EnhanceCommon');B.burst(nil,nil,(r.to or 0)>=7 and 60 or 24,'Prestige')
 elseif r.res=='fail' then W.lv[r.id]=r.to;sound('SlotStop');sound('Deny')
 else sound('SlotStop');W.hold={at=t,id=r.id} end
 if not W.hold then W.list=nil end;W.matN=nil
end
----------------------------------------------------------------------------
-- the page
----------------------------------------------------------------------------
function W.Render(ui,area,mx,my,t)
 update()
 W.pickText=T('CF_pick','Pick a piece of clothing');W.holdText=T('CF_hold','The marrow is weaving...')
 local c=cfg()
 local list=clothes()
 local sel=nil;for _,it in ipairs(list) do if idOf(it)==W.sel then sel=it end end
 if not sel and not W.anim and not W.result and list[1] then sel=list[1];W.sel=idOf(sel) end
 local busy=W.anim~=nil
 local lw=math.floor(area.w*.27);local rw=math.floor(area.w*.31);local mw=area.w-lw-rw-24
 local L={x=area.x,y=area.y,w=lw,h=area.h};local M={x=L.x+lw+12,y=area.y,w=mw,h=area.h};local R={x=M.x+mw+12,y=area.y,w=rw,h=area.h}
 -- the clothing
 PDA.Panel(ui,L.x,L.y,L.w,L.h,MARROW)
 line(ui,T('CF_clothes','YOUR CLOTHING'),L.x+12,L.y+10,L.w-24,MARROW,UIFont.Medium)
 local y=L.y+lh(UIFont.Medium)+18;local rh=lh()*2+14
 if #list==0 then U.para(ui,T('CF_none','No clothing in your inventory (clothing in bags does not count).'),L.x+12,y,L.w-24,P.muted) end
 for _,it in ipairs(G.Rows(ui,list,L,y,rh,mx,my)) do   -- 1.0.12: the list scrolls (wheel / keys)
  local id=idOf(it);local rr={x=L.x+8,y=y,w=L.w-16,h=rh};local on=id==W.sel;local f=levelOf(it);local col=C.Color(f)
  Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,8,on and P.buttonHover or inside(mx,my,rr) and P.button or P.screen,1)
  ui:drawRectBorder(rr.x,rr.y,rr.w,rr.h,on and .9 or .3,col[1],col[2],col[3])
  local is=rh-10;local tx=G.TexOf(it);if tx then TC.DrawIcon(ui,tx,rr.x+6,rr.y+5,is) end
  local ha=held(it);line(ui,tostring((ha and ha.name) or it:getName() or ''),rr.x+is+14,rr.y+6,rr.w-is-22,on and P.text or P.accent)
  local s2=(f>0 and C.Tag(f) or T('CF_noweave','not woven'))..(worn(it) and ('   '..T('CF_worn','worn')) or '')
  line(ui,s2,rr.x+is+14,rr.y+8+lh(),rr.w-is-22,f>0 and col or P.muted)
  if not busy then hit(ui,rr,function() if W.sel~=id then W.sel=id;W.result=nil;sound('Tap') end end) end
  y=y+rh+6
 end
 -- the stage (the weapon forge's own)
 PDA.Panel(ui,M.x,M.y,M.w,M.h,MARROW)
 local shown=sel or (W.result and W.result.r.res=='break' and {getTex=function() return W.result.tex end,getModData=function() return {} end,getID=function() return -1 end}) or nil
 G.Stage(ui,{x=M.x+10,y=M.y+lh(UIFont.Large)+20,w=M.w-20,h=M.h-lh(UIFont.Large)*2-48},shown,t,W)
 line(ui,T('FG_tab_weave','MARROW WEAVING'),M.x+16,M.y+10,M.w-32,MARROW,UIFont.Large)
 if W.result then
  local r=W.result.r;local nm=tostring(W.result.name or '')
  local msg=r.res=='success' and sub(sub(T('FG_up','[NAME] is now [L]'),'NAME',nm),'L',C.Tag(r.to))
   or r.res=='fail' and sub(sub(T('FG_down','[NAME] fell to [L]'),'NAME',nm),'L',(r.to or 0)>0 and C.Tag(r.to) or T('CF_noweave','not woven'))
   or sub(T('FG_lost','[NAME] was destroyed'),'NAME',nm)
  local my0=M.y+M.h-lh(UIFont.Medium)-16;if r.perk then my0=my0-lh()-6 end
  centre(ui,msg,M.x+M.w/2,my0,M.w-30,r.res=='success' and MARROW or r.res=='fail' and amber or red,UIFont.Medium)
  if r.perk and C.PERKS[r.perk] then local st=C.PerkStep(r.to) or 1
   centre(ui,sub(T('FG_perk_new','New bonus: [B]'),'B',T('CF_perk_'..r.perk,r.perk)..'  '..C.PerkText(r.perk,st)),M.x+M.w/2,my0+lh(UIFont.Medium)+4,M.w-30,C.Color(r.to)) end
 end
 -- the try: chances, cost, protection now and after, bonuses, WEAVE
 PDA.Panel(ui,R.x,R.y,R.w,R.h,MARROW)
 local x0,w0=R.x+14,R.w-28;y=R.y+12
 if not sel then line(ui,T('CF_pick','Pick a piece of clothing'),x0,y,w0,P.muted,UIFont.Medium);return end
 local f=levelOf(sel)
 if f>=C.MAX then line(ui,T('CF_max','This piece is at its highest level'),x0,y,w0,MARROW,UIFont.Medium);return end
 local tgt=f+1;local col=C.Color(f)
 line(ui,T('CF_weave','WEAVE')..'   '..(f>0 and C.Tag(f) or '-')..'  >  '..C.Tag(tgt),x0,y,w0,col,UIFont.Medium);y=y+lh(UIFont.Medium)+10
 local ps=C.SUCCESS[tgt] or 0;local pb=(c.brk~=false) and (C.BREAK[tgt] or 0) or 0;local pf=math.max(0,1-ps-pb)
 y=FX.chanceRow(ui,x0,y,w0,T('FG_c_success','Success'),ps,green)
 y=FX.chanceRow(ui,x0,y,w0,T('FG_c_fail','Fails (one level down)'),pf,amber)
 if pb>0 then y=FX.chanceRow(ui,x0,y,w0,T('FG_c_break','Destroyed'),pb,red) end
 if pb>0 then local pul=PDA.Animated() and (.6+.4*math.sin(t*5)) or 1;line(ui,T('CF_warn','A failure can DESTROY this piece'),x0,y+2,w0,{1,.35*pul+.2,.3});y=y+lh()+8 end
 y=y+4
 line(ui,T('FG_cost','COST'),x0,y,w0,MARROW);y=y+lh()+4
 local pr,mr=price(tgt),marrow(tgt);local bal=tonumber(B.state and B.state.bal) or 0;local have=marrowHave()
 local hs=held(sel);if hs and hs.have then have=hs.have end
 glyph(ui,'Coin',x0,y,lh(),gold);line(ui,money(pr),x0+lh()+8,y,w0*.6,bal>=pr and P.text or red);y=y+lh()+4
 local bi=lh();if not U.item(ui,C.MARROW_ITEM,x0,y,bi) then glyph(ui,'Forge',x0,y,bi,MARROW) end
 line(ui,T('CF_marrow','Evil Marrow')..'  '..tostring(have)..' / '..tostring(mr),x0+bi+8,y,w0-bi-8,have>=mr and P.text or red);y=y+lh()+10
 local kh=math.max(54,math.floor(R.h*.12));local stop=R.y+R.h-kh-18
 -- the bonuses: BONUSES n / 3, each in its level's colour, the steps to come (the one this try can reach lit)
 do
  local have2=C.Perks(sel);local n=0;for _,m in ipairs(C.PERK_AT) do local k=have2[tostring(m)];if k and C.PERKS[k] and f>=m then n=n+1 end end
  local need=lh()*(#C.PERK_AT+1)+26
  if y+need<=stop then
   y=y+6;local by=y
   Skin.Rounded(ui,x0-6,by,w0+12,need-6,6,{.55,.45,.08},.16);ui:drawRect(x0-6,by,w0+12,1,.5,MARROW[1],MARROW[2],MARROW[3])
   y=y+5;line(ui,T('FG_perks','BONUSES')..'  '..n..' / '..#C.PERK_AT,x0,y,w0,MARROW);y=y+lh()+4
   for i,m in ipairs(C.PERK_AT) do
    local k=have2[tostring(m)]
    if k and C.PERKS[k] then local on=f>=m;local cc=on and C.Color(m) or P.muted
     line(ui,C.Tag(m)..'  '..T('CF_perk_'..k,k),x0,y,w0*.72,cc);local v=C.PerkText(k,i);line(ui,v,x0+w0-width(v),y,w0*.28,on and green or P.muted)
    else
     local nxt=(tgt==m) and not busy;local pul=(nxt and PDA.Animated()) and (.6+.4*math.sin(t*4)) or 1
     local s=sub(T('FG_perk_next','Random bonus at [L]'),'L',C.Tag(m))
     if nxt then glyph(ui,'CZStar',x0,y,lh(),{1,.82*pul,.3});line(ui,s,x0+lh()+6,y,w0-lh()-6,{1,.85*pul+.1,.35}) else line(ui,s,x0,y,w0,P.muted) end
    end
    y=y+lh()+3
   end
  end
 end
 y=y+6
 line(ui,T('FG_stats','STATS'),x0,y,w0,MARROW);y=y+lh()+4
 local rows=(hs and hs.rows) or statRows(sel,f,tgt)
 for _,e in ipairs(rows) do
  if y+lh()>stop then break end
  line(ui,e[1],x0,y,w0*.5,P.text);local v=e[2]..'  >  '..e[3];line(ui,v,x0+w0-width(v),y,w0*.48,e[4] and green or P.muted);y=y+lh()+3
 end
 local can=not busy and bal>=pr and have>=mr
 local okC,CZ=pcall(require,'PRPGE_PDACasino');if not okC then CZ=nil end
 local kr={x=x0,y=R.y+R.h-kh-12,w=w0,h=kh}
 if CZ and CZ.BigKey then CZ.BigKey(ui,kr,busy and T('CF_hold','The marrow is weaving...') or T('CF_weave','WEAVE'),money(pr),can,busy,function() try(sel) end,mx,my,t)
 else U.button(ui,kr,T('CF_weave','WEAVE'),function() try(sel) end,MARROW,not can,false,mx,my) end
end
-- the server's answers: a try's result (kept until the build-up ends), a piece as the server has it
local result=B.HANDLERS.Result
B.HANDLERS.Result=function(a)
 if type(a)=='table' and a.op=='Weave' then
  local g=W.anim;if g then if a.ok then g.r=type(a.info)=='table' and a.info or {} else g.fail=tostring(a.code) end end
  return
 end
 return result(a)
end
B.HANDLERS.ClothItem=function(a)
 if type(a)~='table' or not a.itemId then return end
 local p=G.Player();local inv=p and p.getInventory and p:getInventory();local items=inv and inv:getItems()
 if not items then return end
 for i=0,items:size()-1 do local it=items:get(i);if it and it:getID()==tonumber(a.itemId) then pcall(function()
  if a.gone then if it:isWorn() then p:removeWornItem(it) end;inv:Remove(it);if triggerEvent then triggerEvent('OnClothingUpdated',p) end;return end
  local m=it:getModData();if type(a.md)=='table' then for k,v in pairs(a.md) do m[k]=v end end
  W.lv[it:getID()]=tonumber(m.PRPGEWeave) or 0
  C.Apply(it);C.ForgetCarry(p)
 end);break end end
end
PRPGE_PDAWeave=W
return W
