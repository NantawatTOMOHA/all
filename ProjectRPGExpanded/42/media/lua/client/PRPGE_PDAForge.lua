-- Survivor PDA 1.0.12: Bank > FORGE (user: "a place to use our hard earned money to enhance our weapons, like Black
-- Desert"). Pick a weapon of the inventory; the stage shows it in its rune circle with its forge level; the right side
-- shows the chances (success, one level down, destroyed), the cost (money + Zombie Blood) and the stats now and after.
-- ENHANCE sends the try to the server (server/PRPGE_BankForge.lua decides it) and the stage builds up - the runes spin
-- faster, the charge closes, the weapon trembles - before it shows what happened: success, failure or the weapon
-- destroyed. The balance shows the price only (not the result) until then.
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local TC=require 'PRPGE_TradersClient'
local B=require 'PRPGE_PDABank'
local FD=require 'PRPGE_ForgeData'
local U=B.U
local P=PDA.P
local G={sel=nil,anim=nil,result=nil,list=nil,listAt=-10,lv={}}
local gold,red,green,amber=U.gold,U.red,U.green,U.amber
local line,centre,glyph,hit,inside,width,lh,money,clamp,now,sound=U.line,U.centre,U.glyph,U.hit,U.inside,U.width,U.lh,U.money,U.clamp,U.now,U.sound
local function T(k,fb) return TC.T and TC.T(k,fb) or fb end
local function sub(s,k,v) local i,j=string.find(s,'['..k..']',1,true);if i then return s:sub(1,i-1)..tostring(v)..s:sub(j+1) end;return s end
local function rpgSound(name) local ok,Au=pcall(require,'RPG_Client_ModAudio');if ok and type(Au)=='table' and Au.play then pcall(Au.play,name) end end
local function poly(ui,x1,y1,x2,y2,x3,y3,x4,y4,c,a) if ui.drawPolygon then ui:drawPolygon(nil,x1,y1,x2,y2,x3,y3,x4,y4,c[1],c[2],c[3],a or 1) end end
local function player() return getSpecificPlayer and getSpecificPlayer(0) or nil end
-- user: the level changes only when the result shows (the server changed it at once): during a try the page keeps
-- the weapon as it was - its level, name, stats and the Zombie Blood carried
local function held(it) local a=G.anim;if not a or not it or not it.getID then return nil end;local ok,id=pcall(function() return it:getID() end);if ok and id==a.id then return a end;return nil end
local function forgeOf(it) local a=held(it);if a then return math.max(0,math.floor(tonumber(a.from) or 0)) end;local ok,md=pcall(function() return it:getModData() end);local f=ok and md and tonumber(md.PRPGEForge) or 0;local id=it.getID and it:getID();if id and G.lv[id] then f=G.lv[id] end;return math.max(0,math.floor(f)) end
local function rpgOf(it) local ok,md=pcall(function() return it:getModData() end);return math.max(0,math.floor(ok and md and tonumber(md.RPGEnhanceLevel) or 0)) end
local function texOf(it) local ok,tx=pcall(function() return it:getTex() end);if ok and tx then return tx end;local okF,ft=pcall(function() return it:getFullType() end);return okF and TC.ItemIcon and TC.ItemIcon(ft) or nil end
local function num(it,m) if not it or not it[m] then return nil end;local ok,v=pcall(function() return it[m](it) end);return ok and tonumber(v) or nil end
local function cfg() return B.state and type(B.state.forge)=='table' and B.state.forge or {} end
local function price(lv) return math.floor((FD.PRICE[lv] or 0)*(tonumber(cfg().pp) or 100)/100+.5) end
local function blood(lv) return math.floor((FD.BLOOD[lv] or 0)*(tonumber(cfg().bp) or 100)/100+.5) end
-- the weapons of the main inventory (bags do not count: the forge takes what you carry at hand), read twice a second
local function weapons()
 local t=now();if G.list and t-G.listAt<1 then return G.list end
 -- user: the weapon stays on the page through the try and its destruction (the server removed it at once): the list
 -- is kept until the result has played
 if G.list and (G.anim or G.hold) then return G.list end
 G.listAt=t
 local out={};local p=player();local inv=p and p.getInventory and p:getInventory()
 local items=inv and inv:getItems()
 local prim=p and p.getPrimaryHandItem and p:getPrimaryHandItem()
 if items then for i=0,items:size()-1 do local it=items:get(i);if FD.IsWeapon(it) then out[#out+1]=it end end end
 table.sort(out,function(a,b) local ea,eb=a==prim,b==prim;if ea~=eb then return ea end;local fa,fb=forgeOf(a),forgeOf(b);if fa~=fb then return fa>fb end;return tostring(a:getName())<tostring(b:getName()) end)
 G.list=out;G.prim=prim;return out
end
-- the Zombie Blood carried (main inventory, as the forge takes it): the game counts it (fast even with thousands),
-- read once a second (user: the page lost smoothness with a lot of it)
local function bloodHave()
 local t=now();if G.bloodN and t-(G.bloodAt or -10)<1 then return G.bloodN end;G.bloodAt=t
 local p=player();local inv=p and p.getInventory and p:getInventory();local n=0
 if inv then local ok,c=pcall(function() return inv:getCountType(FD.BLOOD_ITEM) end);if ok and tonumber(c) then n=tonumber(c) end end
 G.bloodN=n;return n
end
function G.Frozen() local a=G.anim;if a then return a.bal0-a.price end
 for _,mod in ipairs({PRPGE_PDASoulMend,PRPGE_PDAWeave,PRPGE_PDAStitch}) do if mod and mod.Frozen then local v=mod.Frozen();if v then return v end end end
 return nil
end
----------------------------------------------------------------------------
-- the stage: the rune circle, the weapon in its glow, the build-up and the result
----------------------------------------------------------------------------
----------------------------------------------------------------------------
-- the effects (user: "more dynamic, glow, shake, flashy"): textures of light tinted with the forge level's colour
-- (shared ui/PRPGE_Forge_*.png), sparks and embers that live a moment, a hammer flash on every tick of a try, the
-- stage shaking harder and harder, lightning at the end, then a burst (success), a jolt (failure) or shards and smoke
-- (destroyed). Nothing moves when the PDA's animations are off.
----------------------------------------------------------------------------
local FXTEX={}
local function fxtex(n)
 if FXTEX[n]==nil then local ok,tx=pcall(getTexture,'media/ui/RPGSkillTreeExpanded/PRPGE_Forge_'..n..'.png');FXTEX[n]=ok and tx or false end
 return FXTEX[n] or nil
end
local function light(ui,n,cx,cy,s,a,c)
 local tx=fxtex(n);if not tx or a<=0.005 or s<1 then return false end
 ui:drawTextureScaled(tx,cx-s/2,cy-s/2,s,s,math.min(1,a),c[1],c[2],c[3]);return true
end
-- the effects' own random numbers (Park-Miller with floor: never % on big numbers)
local seed=271828
local function rnd() seed=seed*16807;seed=seed-math.floor(seed/2147483647)*2147483647;return seed/2147483647 end
G.parts={};G.MAXP=160
local function emit(n,o)
 for _=1,n do
  if #G.parts>=G.MAXP then return end
  local ang=(o.ang or 0)+(o.spread or math.pi*2)*(rnd()-.5);local sp=(o.v or 120)*(.35+rnd()*.9)
  G.parts[#G.parts+1]={x=(o.x or 0)+(rnd()-.5)*(o.jx or 0),y=(o.y or 0)+(rnd()-.5)*(o.jy or 0),vx=math.cos(ang)*sp,vy=math.sin(ang)*sp,
   g=o.g or 260,life=(o.life or .7)*(.6+rnd()*.8),t=0,s=(o.s or 10)*(.6+rnd()*.8),c=o.c or gold,kind=o.kind or 'spark',grow=o.grow or 0}
 end
end
local function stepParts(dt)
 local keep={}
 for _,p in ipairs(G.parts) do
  p.t=p.t+dt
  if p.t<p.life then p.vy=p.vy+p.g*dt;p.x=p.x+p.vx*dt;p.y=p.y+p.vy*dt;p.vx=p.vx*(1-math.min(.9,dt*1.2));keep[#keep+1]=p end
 end
 G.parts=keep
end
local function drawParts(ui,cx,cy)
 for _,p in ipairs(G.parts) do
  local f=p.t/p.life;local a=(1-f)
  if p.kind=='smoke' then light(ui,'Smoke',cx+p.x,cy+p.y,p.s*(1+f*p.grow),a*.55,p.c)
  elseif p.kind=='shard' then local w=p.s*(1-f*.4);poly(ui,cx+p.x-w,cy+p.y,cx+p.x,cy+p.y-w*.8,cx+p.x+w*.7,cy+p.y,cx+p.x,cy+p.y+w,p.c,a)
  else
   if not light(ui,'Spark',cx+p.x,cy+p.y,p.s,a,p.c) then ui:drawRect(cx+p.x-1,cy+p.y-1,3,3,a,p.c[1],p.c[2],p.c[3]) end
   -- a streak behind a fast spark
   local sp=math.sqrt(p.vx*p.vx+p.vy*p.vy)
   if p.kind=='spark' and sp>90 then local k=.022;poly(ui,cx+p.x-1,cy+p.y,cx+p.x+1,cy+p.y,cx+p.x-p.vx*k+1,cy+p.y-p.vy*k,cx+p.x-p.vx*k-1,cy+p.y-p.vy*k,p.c,a*.5) end
  end
 end
end
local function mix(c,w,f) return {c[1]+(w[1]-c[1])*f,c[2]+(w[2]-c[2])*f,c[3]+(w[3]-c[3])*f} end
local WHITE={1,1,1};local HOT={1,.86,.55}
local function ring(ui,cx,cy,r1,r2,f,c,a)
 local seg=48;f=clamp(f,0,1);local n=math.floor(seg*f+.999)
 for i=0,n-1 do local a0=-math.pi/2+i/seg*math.pi*2;local a1=-math.pi/2+math.min(f,(i+1)/seg)*math.pi*2
  poly(ui,cx+math.cos(a0)*r1,cy+math.sin(a0)*r1,cx+math.cos(a0)*r2,cy+math.sin(a0)*r2,cx+math.cos(a1)*r2,cy+math.sin(a1)*r2,cx+math.cos(a1)*r1,cy+math.sin(a1)*r1,c,a) end
end
-- a jagged bolt from (x1,y1) to (x2,y2)
local function bolt(ui,x1,y1,x2,y2,c,a,w)
 local n=6;local px,py=x1,y1;local dx,dy=x2-x1,y2-y1;local len=math.sqrt(dx*dx+dy*dy);if len<1 then return end
 local nx,ny=-dy/len,dx/len
 for i=1,n do
  local f=i/n;local off=(i<n) and (rnd()-.5)*len*.22 or 0
  local qx,qy=x1+dx*f+nx*off,y1+dy*f+ny*off
  poly(ui,px-nx*w,py-ny*w,px+nx*w,py+ny*w,qx+nx*w,qy+ny*w,qx-nx*w,qy-ny*w,c,a)
  px,py=qx,qy
 end
end
-- the weapon on the stage, big (user: the icon was too small): a whole-number scale of its own size so it stays
-- crisp, as big as the box allows (TC.DrawIcon stops at 2x for lists; the stage is the one place it fills)
local function bigIcon(ui,tx,x,y,box,a)
 local w,h=32,32;if TC.IconSize then local okS,iw,ih=pcall(TC.IconSize,tx);if okS and tonumber(iw) and tonumber(ih) and iw>0 and ih>0 then w,h=iw,ih end end
 local m=math.max(w,h);local k=box>=m and math.floor(box/m) or box/m
 local dw,dh=math.floor(w*k),math.floor(h*k)
 ui:drawTextureScaled(tx,math.floor(x+(box-dw)/2),math.floor(y+(box-dh)/2),dw,dh,a or 1,1,1,1)
end
local function stage(ui,r,it,t,S)
 S=S or G   -- 1.0.12: the state of the tab drawing it (the weapon forge, MARROW WEAVING)
 local anim=PDA.Animated()
 local dt=clamp(S.lastFx and t-S.lastFx or 0,0,.1);S.lastFx=t
 local cx,cy=r.x+r.w/2,r.y+r.h/2;local R=math.floor(math.min(r.w,r.h)/2)-14
 local f=it and (S.levelOf or forgeOf)(it) or 0;local col=FD.Color(f)
 local a=S.anim;local k=0;if a then k=clamp((t-a.t0)/a.dur,0,1) end
 local res=S.result;local rk=res and clamp((t-res.at)/1.2,0,1) or 0;local kind=res and res.r.res
 local boom=S.boom;local bk=boom and clamp((t-boom.at)/.9,0,1) or 1
 local hk=S.hitAt and clamp((t-S.hitAt)/.16,0,1) or 1   -- the hammer flash of the last tick
 -- the shake: growing during a try, a jolt at a failure, a quake at a destruction
 local sh=0
 if anim then
  if a then sh=k*k*7+(1-hk)*3 end
  if boom and bk<1 then sh=sh+(boom.kind=='break' and 16 or boom.kind=='fail' and 9 or 5)*(1-bk)^2 end
 end
 local ox,oy=0,0;if sh>0 then ox=math.sin(t*67)*sh;oy=math.cos(t*53)*sh*.8 end
 local sx,sy=cx+ox,cy+oy
 -- the colour heats up to white during a try
 local hot=a and mix(col,HOT,k*.75) or col
 -- the floor and the rune ring (faster and faster during a try)
 Skin.Rounded(ui,sx-R,sy-R,2*R,2*R,R,{.035,.025,.045},1)
 light(ui,'Glow',sx,sy,R*2.3,(f>0 and .20 or .10)+(a and k*.18 or 0)+(boom and (1-bk)*.45 or 0),hot)
 ring(ui,sx,sy,R*.90,R*.97,1,mix({.30,.24,.12},hot,a and k*.6 or 0),1)
 local spin=(anim and t*.25 or 0)+(a and (k*k*k)*20 or 0)
 for i=0,23 do local a0=spin+i*math.pi/12;local a1=a0+.09;local r1,r2=R*.78,R*.88
  local lit=a and (math.floor(i+k*60)%3==0) or (i%3==0)
  poly(ui,sx+math.cos(a0)*r1,sy+math.sin(a0)*r1,sx+math.cos(a0)*r2,sy+math.sin(a0)*r2,sx+math.cos(a1)*r2,sy+math.sin(a1)*r2,sx+math.cos(a1)*r1,sy+math.sin(a1)*r1,lit and hot or {.35,.30,.22},lit and .95 or .5) end
 -- a second ring of runes turning the other way, lit by the charge
 if a or f>0 then
  local spin2=-(anim and t*.4 or 0)-(a and (k*k)*14 or 0)
  for i=0,15 do local a0=spin2+i*math.pi/8;local a1=a0+.05;local r1,r2=R*.66,R*.70
   poly(ui,sx+math.cos(a0)*r1,sy+math.sin(a0)*r1,sx+math.cos(a0)*r2,sy+math.sin(a0)*r2,sx+math.cos(a1)*r2,sy+math.sin(a1)*r2,sx+math.cos(a1)*r1,sy+math.sin(a1)*r1,hot,.35+(a and k*.6 or .15)) end
 end
 -- the charge closing around the circle, with a bright head
 if a then
  ring(ui,sx,sy,R*.97,R*1.04,k,mix({1,.78,.30},WHITE,k*.5),.95)
  local ha=-math.pi/2+k*math.pi*2;light(ui,'Spark',sx+math.cos(ha)*R*1.005,sy+math.sin(ha)*R*1.005,R*.32,1,WHITE)
 end
 -- the aura of the weapon: breathing glow, a turning star of light from level IV, brighter and faster during a try
 local pul=anim and (.5+.5*math.sin(t*(a and (3+k*16) or 2.2))) or .6
 local auraA=math.min(.72,(f>0 and .42 or .18)+(a and k*.25 or 0)+.10*pul)
 light(ui,'Glow',sx,sy,R*(1.25+.10*pul+(a and k*.45 or 0)),auraA,hot)
 if (f>=4 or (a and k>.25)) then
  local fl=fxtex('Flare')
  if fl then local s=R*(1.5+(a and k*.9 or 0)+.12*pul);local fa=(f>=4 and .20 or 0)+(a and k*.28 or 0)
   ui:drawTextureScaled(fl,sx-s/2,sy-s/2,s,s,math.min(1,fa),hot[1],hot[2],hot[3]) end
 end
 -- the hammer flash of each tick
 if a and hk<1 then light(ui,'Glow',sx,sy,R*(.9+.5*hk),(1-hk)*.5,WHITE);light(ui,'Ring',sx,sy,R*(.7+hk*1.1),(1-hk)*.8,HOT) end
 -- lightning at the end of a try
 if anim and a and k>.72 and rnd()<.55+k*.4 then
  for _=1,(k>.9 and 3 or 1) do local ang=rnd()*math.pi*2;bolt(ui,sx+math.cos(ang)*R*.95,sy+math.sin(ang)*R*.95,sx+(rnd()-.5)*R*.2,sy+(rnd()-.5)*R*.2,mix(hot,WHITE,.6),.75,1.4) end
 end
 -- the particles: embers rising all the time (more with the level and during a try), the bursts the ticks and the
 -- result asked for
 if anim then
  local rate=(f>0 and (1+f*.6) or .5)+(a and k*30 or 0)
  S.emb=(S.emb or 0)+rate*dt
  while S.emb>=1 do S.emb=S.emb-1;emit(1,{x=(rnd()-.5)*R*1.2,y=R*.35,jx=0,jy=R*.4,ang=-math.pi/2,spread=.9,v=40+(a and k*120 or 0),g=-30,life=1.4,s=R*.07,c=mix(hot,{1,.55,.2},.5),kind='ember'}) end
  if (S.burst or 0)>0 then
   local n=S.burst;S.burst=0
   emit(n,{x=0,y=0,jx=R*.3,jy=R*.3,v=R*(S.burstV or 2.2),g=R*1.8,life=.75,s=R*.09,c=S.burstC or HOT,kind=S.burstKind or 'spark'})
   S.burstV=nil;S.burstC=nil;S.burstKind=nil
  end
  if (S.smoke or 0)>0 then local n=S.smoke;S.smoke=0;emit(n,{x=0,y=0,jx=R*.4,jy=R*.3,ang=-math.pi/2,spread=2.2,v=R*.5,g=-R*.3,life=1.6,s=R*.7,c={.16,.12,.12},kind='smoke',grow=1.4}) end
  stepParts(dt)
 else G.parts={} end
 drawParts(ui,sx,sy)
 -- the weapon: floating, trembling at the end of a try; a destroyed one breaks
 local is=math.floor(R*.80)   -- user: big but not too big (1.05 R was too much), inside the inner rune ring
 if it or (res and kind=='break') then
  local tx=it and texOf(it) or (res and res.tex);local bob=anim and math.sin(t*1.8)*R*.025 or 0
  local tox,toy=0,bob
  if a and k>.45 and anim then local q=(k-.45)*16;tox=math.sin(t*71)*q;toy=bob+math.cos(t*59)*q end
  if res and kind=='break' then
   if rk<.18 and tx then bigIcon(ui,tx,sx-is/2,sy-is/2,is,1-rk*5.5) end
  elseif tx then
   -- a bright copy behind the icon during the flash (the weapon glows white-hot)
   bigIcon(ui,tx,sx-is/2+tox,sy-is/2+toy,is)
   if a and hk<1 then bigIcon(ui,tx,sx-is/2+tox,sy-is/2+toy,is,(1-hk)*.55) end
  end
  -- the level tag: pops in on a success
  if f>0 and not (res and kind=='break') then
   local s=FD.Tag(f);local font=UIFont.Large
   local z=1;if res and kind=='success' and anim then z=1+.9*(1-math.min(1,rk*2.2))^2 end
   local tw=width(s,font)*z;local th=lh(font)*z;local ty=sy+is/2+2
   if z>1.01 and ui.drawTextZoomed then
    light(ui,'Glow',sx,ty+th/2,tw*2.2,.5*(z-1),col)
    ui:drawTextZoomed(s,sx-tw/2,ty,z,col[1],col[2],col[3],1,font)
   else light(ui,'Glow',sx,ty+lh(font)/2,width(s,font)*2.4,.30,{0,0,0});light(ui,'Glow',sx,ty+lh(font)/2,width(s,font)*2,.25,col);centre(ui,s,sx+1,ty+1,R,{0,0,0},font);centre(ui,s,sx,ty,R,col,font) end
  end
 else centre(ui,S.pickText or T('FG_pick','Pick a weapon'),cx,cy-lh(UIFont.Medium)/2,R*1.6,P.muted,UIFont.Medium) end
 -- the result: a flash, a shockwave, rays, its word
 if res then
  local c=kind=='success' and gold or kind=='fail' and amber or red
  if rk<1 then Skin.Rounded(ui,sx-R,sy-R,2*R,2*R,R,kind=='success' and WHITE or c,(kind=='success' and .55 or .35)*(1-rk)^2) end
  light(ui,'Ring',sx,sy,R*(.6+rk*2.2),(1-rk)*.9,c)
  if kind=='success' then
   light(ui,'Ring',sx,sy,R*(.4+rk*1.5),(1-rk)*.6,WHITE)
   local fl=fxtex('Flare');if fl then local s=R*(2.4-rk*.6);ui:drawTextureScaled(fl,sx-s/2,sy-s/2,s,s,.8*(1-rk*.6),c[1],c[2],c[3]) end
   for i=0,15 do local ang=i*math.pi/8+t*.5;local r1,r2=R*.45,R*(1.05+.35*rk)
    poly(ui,sx+math.cos(ang)*r1,sy+math.sin(ang)*r1,sx+math.cos(ang)*r2,sy+math.sin(ang)*r2,sx+math.cos(ang+.05)*r2,sy+math.sin(ang+.05)*r2,sx+math.cos(ang+.05)*r1,sy+math.sin(ang+.05)*r1,gold,.45*(1-rk*.6)) end
  elseif kind=='break' then light(ui,'Glow',sx,sy,R*2.4,.5*(1-rk),red) end
  local word=kind=='success' and T('FG_success','SUCCESS') or kind=='fail' and T('FG_fail','FAILED') or T('FG_break','DESTROYED')
  local bw=math.min(r.w-20,width(word,UIFont.Large)+60);local bh=lh(UIFont.Large)+16;local by=cy-R-6
  light(ui,'Glow',cx,by+bh/2,bw*1.4,.35*(1-rk*.5),c)
  Skin.Rounded(ui,cx-bw/2,by,bw,bh,10,{.06,.02,.02},.92);ui:drawRectBorder(cx-bw/2,by,bw,bh,1,c[1],c[2],c[3])
  centre(ui,word,cx,by+8,bw-16,c,UIFont.Large)
 elseif a then centre(ui,(S.holdText or T('FG_hold','The forge is working...')),cx,cy+R*1.04+6,R*2,mix({1,.86,.45},WHITE,k*.5),UIFont.Medium) end
end
----------------------------------------------------------------------------
-- ENHANCE: the try, the build-up, the result
----------------------------------------------------------------------------
local TICK=.32
local function try(it)
 if G.anim or not it then return end
 local f=forgeOf(it);if f>=FD.MAX then return end
 local tgt=f+1;local pr=price(tgt)
 if (tonumber(B.state and B.state.bal) or 0)<pr then B.Status(T('BankNoFunds','Not enough money in the bank'),false);sound('Deny');return end
 if bloodHave()<blood(tgt) then B.Status(T('BankForgeNoBlood','Not enough Zombie Blood'),false);sound('Deny');return end
 G.result=nil
 G.anim={t0=now(),dur=2.4+.18*tgt,id=it:getID(),tgt=tgt,from=f,price=pr,bal0=tonumber(B.state.bal) or 0,tick=now(),ticks=0,name=it:getName(),tex=texOf(it),
  dmg=num(it,'getMaxDamage'),cmax=num(it,'getConditionMax'),have=bloodHave()}   -- (dur is the build-up's length)
 rpgSound('RPG_EnhanceStart');B.Ask('Forge',{id=it:getID()})
end
G.HOLD=1.2   -- seconds a destroyed weapon stays (shattering) before it leaves the page with the sad sound
local function update()
 local h=G.hold;if h and now()-h.at>=G.HOLD then G.hold=nil;G.sel=nil;G.list=nil;sound('BatteryDead');sound('Deny') end
 local a=G.anim;if not a then return end
 local t=now();local k=clamp((t-a.t0)/a.dur,0,1)
 -- the ticks come closer and closer
 local gap=TICK*(1-k*.82);if t-a.tick>=gap and k<1 then a.tick=t;rpgSound('RPG_EnhanceTick');G.hitAt=t;G.burst=(G.burst or 0)+4+math.floor(k*14) end   -- a hammer flash and sparks
 if a.fail then G.anim=nil;B.Status(T(tostring(a.fail),tostring(a.fail)),false);sound('Deny');return end
 if k>=1 and not a.r and t-a.t0>a.dur+6 then G.anim=nil;B.Status(T('BankFailed','The bank could not do that'),false);return end
 if k<1 or not a.r then return end
 -- the moment: what the server decided
 local r=a.r;G.anim=nil;G.result={r=r,at=t,name=a.name,tex=a.tex,from=a.from,tgt=a.tgt}
 G.boom={kind=r.res,at=t};G.hitAt=nil
 if r.res=='success' then G.burst=40+r.to*4;G.burstV=3;G.burstC=FD.Color(r.to) elseif r.res=='fail' then G.burst=18;G.burstV=1.6;G.burstC={.75,.55,.35} else G.burst=26;G.burstV=2.6;G.burstC={.55,.48,.42};G.burstKind='shard';G.smoke=10 end
 if r.res=='success' then G.lv[r.id]=r.to;rpgSound(r.to>=7 and 'RPG_EnhanceLegendary' or r.to>=4 and 'RPG_EnhanceRare' or 'RPG_EnhanceCommon');B.burst(nil,nil,r.to>=7 and 60 or 24,'Prestige')
 elseif r.res=='fail' then G.lv[r.id]=r.to;sound('SlotStop');sound('Deny')
 else sound('SlotStop');G.hold={at=t,id=r.id} end   -- destroyed: it shatters first; it leaves the page after G.HOLD
 if not G.hold then G.list=nil end;G.bloodN=nil
end
----------------------------------------------------------------------------
-- the page
----------------------------------------------------------------------------
local function chanceRow(ui,x,y,w,label,p,c)
 local h=lh()+8
 Skin.Rounded(ui,x,y,w,h,5,{.03,.05,.04},1)
 Skin.Rounded(ui,x,y,math.max(4,w*clamp(p,0,1)),h,5,{c[1]*.35,c[2]*.35,c[3]*.35},1)
 line(ui,label,x+8,y+4,w*.66,{1,1,1})
 local s=string.format('%d %%',math.floor(p*100+.5));line(ui,s,x+w-8-width(s),y+4,70,c)
 return y+h+5
end
-- 1.0.12 (user): the forge has two tabs - BLOOD ENHANCEMENT (the levels) and SOUL MENDING (repair and bonus rerolls with
-- the Evil Souls); a tab cannot change while its work plays
G.tab=G.tab or 'enhance'
G.TABS={{id='enhance',key='FG_tab_enhance',fb='BLOOD ENHANCEMENT',icon='Forge',col={1,.72,.25}},{id='mend',key='FG_tab_mend',fb='SOUL MENDING',icon='Heart',col={.55,.80,1}},{id='weave',key='FG_tab_weave',fb='MARROW WEAVING',icon='Forge',col={1,.84,.25}},{id='stitch',key='FG_tab_stitch',fb='BILE STITCHING',icon='Heart',col={.50,.95,.35}}}
-- 1.0.12 (user): MARROW WEAVING / BILE STITCHING = the clothing forge (client/PRPGE_PDAWeave.lua, PRPGE_PDAStitch.lua;
-- PRPGE_PDAForgeSoon.lua stays the page when they cannot load)
-- 1.0.12: SOUL MENDING switched off on this world: only BLOOD ENHANCEMENT
function G.MendOn() local Bk=PRPGE_PDABank;if Bk and Bk.Part then return Bk.Part('mend') end;return true end
function G.ClothOn() local c=B.state and type(B.state.cloth)=='table' and B.state.cloth or nil;return not (c and c.on==false) end
function G.TabsShown() local out={};for _,tb in ipairs(G.TABS) do if (tb.id~='mend' or G.MendOn()) and ((tb.id~='weave' and tb.id~='stitch') or G.ClothOn()) then out[#out+1]=tb end end;return out end
local function tabs(ui,area,mx,my,t)
 local SM=PRPGE_PDASoulMend;local busy=G.anim~=nil or G.hold~=nil or (SM and SM.Busy and SM.Busy())
 for _,mod in ipairs({PRPGE_PDAWeave,PRPGE_PDAStitch}) do if mod and mod.Busy and mod.Busy() then busy=true end end
 local shown=G.TabsShown();local nt=math.max(1,#shown)
 local th=lh(UIFont.Medium)+16;local tw=math.min(330,math.floor((area.w-12*(nt-1))/nt));local x=area.x
 for _,tb in ipairs(shown) do
  local r={x=x,y=area.y,w=tw,h=th};local on=G.tab==tb.id;local hov=inside(mx,my,r) and not on and not busy;local c=tb.col
  Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,on and {c[1]*.30,c[2]*.30,c[3]*.30} or hov and {c[1]*.18,c[2]*.18,c[3]*.18} or {.05,.04,.04},1)
  ui:drawRectBorder(r.x,r.y,r.w,r.h,on and 1 or hov and .7 or .35,c[1],c[2],c[3])
  if on then ui:drawRect(r.x+6,r.y+r.h-3,r.w-12,3,1,c[1],c[2],c[3]) end
  local gs=lh();glyph(ui,tb.icon,r.x+12,r.y+(th-gs)/2,gs,on and c or P.muted)
  local nm=T(tb.key,tb.fb);local tf=width(nm,UIFont.Medium)<=r.w-gs-32 and UIFont.Medium or UIFont.Small   -- four tabs: a smaller font when it does not fit
  line(ui,nm,r.x+gs+22,r.y+(th-lh(tf))/2,r.w-gs-32,on and c or P.muted,tf)
  if not on and not busy then local id=tb.id;hit(ui,r,function() G.tab=id;sound('Tap') end) end
  x=x+tw+12
 end
 return {x=area.x,y=area.y+th+6,w=area.w,h=area.h-th-6}
end
function G.Render(ui,area,mx,my,t)
 update()
 local c=cfg()
 if c.on==false then centre(ui,T('BankForgeOff','The forge is closed on this server'),area.x+area.w/2,area.y+area.h/2,area.w-40,P.muted,UIFont.Medium);return end
 if G.tab=='mend' and not G.MendOn() then G.tab='enhance' end
 if (G.tab=='weave' or G.tab=='stitch') and not G.ClothOn() then G.tab='enhance' end
 area=tabs(ui,area,mx,my,t)
 local SM=PRPGE_PDASoulMend
 if G.tab=='mend' and SM and SM.Render then return SM.Render(ui,area,mx,my,t) end
 if G.tab=='weave' and PRPGE_PDAWeave and PRPGE_PDAWeave.Render then return PRPGE_PDAWeave.Render(ui,area,mx,my,t) end
 if G.tab=='stitch' and PRPGE_PDAStitch and PRPGE_PDAStitch.Render then return PRPGE_PDAStitch.Render(ui,area,mx,my,t) end
 local FS=PRPGE_PDAForgeSoon;if FS and FS.IsSoon and FS.IsSoon(G.tab) then return FS.Render(ui,area,mx,my,t,G.tab) end
 local list=weapons()
 local sel=nil;for _,it in ipairs(list) do if it:getID()==G.sel then sel=it end end
 if not sel and not G.anim and not G.result and list[1] then sel=list[1];G.sel=sel:getID() end
 local busy=G.anim~=nil
 local lw=math.floor(area.w*.27);local rw=math.floor(area.w*.31);local mw=area.w-lw-rw-24
 local L={x=area.x,y=area.y,w=lw,h=area.h};local M={x=L.x+lw+12,y=area.y,w=mw,h=area.h};local R={x=M.x+mw+12,y=area.y,w=rw,h=area.h}
 -- the weapons
 PDA.Panel(ui,L.x,L.y,L.w,L.h,gold)
 line(ui,T('FG_weapons','YOUR WEAPONS'),L.x+12,L.y+10,L.w-24,gold,UIFont.Medium)
 local y=L.y+lh(UIFont.Medium)+18;local rh=lh()*2+14
 if #list==0 then U.para(ui,T('FG_none','No weapon in your inventory (weapons in bags do not count).'),L.x+12,y,L.w-24,P.muted) end
 for _,it in ipairs(G.Rows(ui,list,L,y,rh,mx,my)) do   -- 1.0.12: the list scrolls (wheel / keys)
  local rr={x=L.x+8,y=y,w=L.w-16,h=rh};local on=it:getID()==G.sel;local f=forgeOf(it);local col=FD.Color(f)
  Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,8,on and P.buttonHover or inside(mx,my,rr) and P.button or P.screen,1)
  ui:drawRectBorder(rr.x,rr.y,rr.w,rr.h,on and .9 or .3,col[1],col[2],col[3])
  local is=rh-10;local tx=texOf(it);if tx then TC.DrawIcon(ui,tx,rr.x+6,rr.y+5,is) end
  local ha=held(it);local n=tostring((ha and ha.name) or it:getName() or '');line(ui,n,rr.x+is+14,rr.y+6,rr.w-is-22,on and P.text or P.accent)
  local s2=(f>0 and (FD.Tag(f)) or T('FG_noforge','not forged'))..((it==G.prim) and ('   '..T('FG_equip','in hand')) or '')
  line(ui,s2,rr.x+is+14,rr.y+8+lh(),rr.w-is-22,f>0 and col or P.muted)
  if not busy then local id=it:getID();hit(ui,rr,function() if G.sel~=id then G.sel=id;G.result=nil;sound('Tap') end end) end
  y=y+rh+6
 end
 -- the stage
 PDA.Panel(ui,M.x,M.y,M.w,M.h,gold)
 stage(ui,{x=M.x+10,y=M.y+lh(UIFont.Large)+20,w=M.w-20,h=M.h-lh(UIFont.Large)*2-48},sel or (G.result and G.result.r.res=='break' and {getTex=function() return G.result.tex end,getModData=function() return {} end,getID=function() return -1 end}) or nil,t)
 line(ui,T('FG_title','THE FORGE'),M.x+16,M.y+10,M.w-32,gold,UIFont.Large)
 if G.result then
  local r=G.result.r;local nm=tostring(G.result.name or '')
  local msg=r.res=='success' and sub(sub(T('FG_up','[NAME] is now [L]'),'NAME',nm),'L',FD.Tag(r.to))
   or r.res=='fail' and sub(sub(T('FG_down','[NAME] fell to [L]'),'NAME',nm),'L',r.to>0 and (FD.Tag(r.to)) or T('FG_noforge','not forged'))
   or sub(T('FG_lost','[NAME] was destroyed'),'NAME',nm)
  local my0=M.y+M.h-lh(UIFont.Medium)-16;if r.perk then my0=my0-lh()-6 end
  centre(ui,msg,M.x+M.w/2,my0,M.w-30,r.res=='success' and gold or r.res=='fail' and amber or red,UIFont.Medium)
  if r.perk and FD.PERKS[r.perk] then local st=FD.PerkStep(r.to) or 1   -- a new firearm bonus came with this level
   centre(ui,sub(T('FG_perk_new','New bonus: [B]'),'B',T('FG_perk_'..r.perk,r.perk)..'  '..FD.PerkText(r.perk,st)),M.x+M.w/2,my0+lh(UIFont.Medium)+4,M.w-30,FD.Color(r.to)) end
 end
 -- the try: chances, cost, stats, ENHANCE
 PDA.Panel(ui,R.x,R.y,R.w,R.h,gold)
 local x0,w0=R.x+14,R.w-28;y=R.y+12
 if not sel then line(ui,T('FG_pick','Pick a weapon'),x0,y,w0,P.muted,UIFont.Medium);return end
 local f=forgeOf(sel)
 if f>=FD.MAX then line(ui,T('FG_max','This weapon is at its highest forge level'),x0,y,w0,gold,UIFont.Medium);return end
 local tgt=f+1;local col=FD.Color(f)   -- user: the next level's colour only with a success
 line(ui,T('FG_enhance','ENHANCE')..'   '..(f>0 and (FD.Tag(f)) or '-')..'  >  '..FD.Tag(tgt),x0,y,w0,col,UIFont.Medium);y=y+lh(UIFont.Medium)+10
 local ps=FD.SUCCESS[tgt] or 0;local pb=(c.brk~=false) and (FD.BREAK[tgt] or 0) or 0;local pf=math.max(0,1-ps-pb)
 y=chanceRow(ui,x0,y,w0,T('FG_c_success','Success'),ps,green)
 y=chanceRow(ui,x0,y,w0,T('FG_c_fail','Fails (one level down)'),pf,amber)
 if pb>0 then y=chanceRow(ui,x0,y,w0,T('FG_c_break','Destroyed'),pb,red) end
 if pb>0 then local pul=PDA.Animated() and (.6+.4*math.sin(t*5)) or 1;line(ui,T('FG_warn','A failure can DESTROY this weapon'),x0,y+2,w0,{1,.35*pul+.2,.3});y=y+lh()+8 end
 y=y+4
 line(ui,T('FG_cost','COST'),x0,y,w0,gold);y=y+lh()+4
 local pr,bl=price(tgt),blood(tgt);local bal=tonumber(B.state and B.state.bal) or 0;local have=bloodHave()
 local hs=held(sel);if hs and hs.have then have=hs.have end   -- the blood the try took shows with the result
 glyph(ui,'Coin',x0,y,lh(),gold);line(ui,money(pr),x0+lh()+8,y,w0*.6,bal>=pr and P.text or red);y=y+lh()+4
 local bi=lh();if not U.item(ui,FD.BLOOD_ITEM,x0,y,bi) then glyph(ui,'Heart',x0,y,bi,red) end
 line(ui,T('FG_blood','Zombie Blood')..'  '..tostring(have)..' / '..tostring(bl),x0+bi+8,y,w0-bi-8,have>=bl and P.text or red);y=y+lh()+10
 line(ui,T('FG_stats','STATS'),x0,y,w0,gold);y=y+lh()+4
 local dmg=num(sel,'getMaxDamage');local dur=num(sel,'getConditionMax')
 if hs then dmg=hs.dmg or dmg;dur=hs.cmax or dur end
 if dmg then line(ui,T('FG_dmg','Damage')..'  '..string.format('%.2f',dmg)..'  >  '..string.format('%.2f',dmg*(FD.DMG[tgt] or 1)),x0,y,w0,P.text);y=y+lh()+3 end
 if dur then line(ui,T('FG_dura','Durability')..'  '..tostring(math.floor(dur))..'  >  '..tostring(math.floor(dur*(FD.DURA[tgt] or 1)+.5)),x0,y,w0,P.text);y=y+lh()+3 end
 local kh=math.max(54,math.floor(R.h*.12));local can=not busy and bal>=pr and have>=bl   -- (1.0.12: room for the BONUSES under the tabs)
 -- the weapon's extra bonuses (user: in the forge's stats too, apart from the main ones like on the tooltip): its own
 -- tinted part - BONUSES n / 3, each bonus in its level's colour with its value (dim while the weapon is under it), the
 -- steps still to come, the one this try can reach lit up
 do
  local stop=R.y+R.h-kh-18;local have2=FD.Perks(sel);local fl=forgeOf(sel)
  local n=0;for _,m in ipairs(FD.PERK_AT) do local k=have2[tostring(m)];if k and FD.PERKS[k] and fl>=m then n=n+1 end end
  local need=lh()*(#FD.PERK_AT+1)+26
  if y+need<=stop then
   y=y+6;local by=y
   Skin.Rounded(ui,x0-6,by,w0+12,need-6,6,{.55,.40,.08},.16);ui:drawRect(x0-6,by,w0+12,1,.5,gold[1],gold[2],gold[3])
   y=y+5;line(ui,T('FG_perks','BONUSES')..'  '..n..' / '..#FD.PERK_AT,x0,y,w0,gold);y=y+lh()+4
   for i,m in ipairs(FD.PERK_AT) do
    local k=have2[tostring(m)]
    if k and FD.PERKS[k] then local on=fl>=m;local c=on and FD.Color(m) or P.muted
     line(ui,FD.Tag(m)..'  '..T('FG_perk_'..k,k),x0,y,w0*.72,c);local v=FD.PerkText(k,i);line(ui,v,x0+w0-width(v),y,w0*.28,on and green or P.muted)
    else
     local nxt=(tgt==m) and not busy;local pul=(nxt and PDA.Animated()) and (.6+.4*math.sin(t*4)) or 1
     local s=sub(T('FG_perk_next','Random bonus at [L]'),'L',FD.Tag(m))
     if nxt then glyph(ui,'CZStar',x0,y,lh(),{1,.82*pul,.3});line(ui,s,x0+lh()+6,y,w0-lh()-6,{1,.85*pul+.1,.35}) else line(ui,s,x0,y,w0,P.muted) end
    end
    y=y+lh()+3
   end
  end
 end
 local okC,CZ=pcall(require,'PRPGE_PDACasino');if not okC then CZ=nil end
 local kr={x=x0,y=R.y+R.h-kh-12,w=w0,h=kh}
 if CZ and CZ.BigKey then CZ.BigKey(ui,kr,busy and T('FG_hold','The forge is working...') or T('FG_enhance','ENHANCE'),money(pr),can,busy,function() try(sel) end,mx,my,t)
 else U.button(ui,kr,T('FG_enhance','ENHANCE'),function() try(sel) end,gold,not can,false,mx,my) end
end
-- the server's answers: the result of a try (kept until the build-up ends), a weapon's new forge level
local result=B.HANDLERS.Result
B.HANDLERS.Result=function(a)
 if type(a)=='table' and a.op=='Forge' then
  local g=G.anim;if g then if a.ok then g.r=type(a.info)=='table' and a.info or {} else g.fail=tostring(a.code) end end
  return
 end
 return result(a)
end
B.HANDLERS.ForgeItem=function(a)
 if type(a)~='table' or not a.itemId then return end
 G.lv[tonumber(a.itemId)]=tonumber(a.forge) or 0
 local p=player();local inv=p and p.getInventory and p:getInventory();local items=inv and inv:getItems()
 if items then for i=0,items:size()-1 do local it=items:get(i);if it and it:getID()==tonumber(a.itemId) then pcall(function()
  local md=it:getModData();md.PRPGEForge=tonumber(a.forge) or 0
  if type(a.base)=='table' then for k,v in pairs(a.base) do if type(v)=='number' then md[k]=v end end end
  -- a bonus that changed (SOUL MENDING reroll): its old stat goes back to the weapon's own first
  if type(a.perks)=='table' and type(md.PRPGEForgePerks)=='table' then
   for at,was in pairs(md.PRPGEForgePerks) do local pw=FD.PERKS[was]
    if pw and was~='range' and a.perks[at]~=was then local b=md['PRPGE_B_'..pw.stat];if type(b)=='number' and it['set'..pw.stat] then pcall(function() it['set'..pw.stat](it,b) end) end end
   end
  end
  if type(a.perks)=='table' then md.PRPGEForgePerks=a.perks end
  -- (review) the server already scaled sharpness / head condition: the client takes its factor (no second scaling)
  if tonumber(a.duraF) then md.PRPGE_DuraF=tonumber(a.duraF) end;if tonumber(a.cond) then md.PRPGE_Cond=tonumber(a.cond) end
  if a.fix==1 then md.PRPGE_BaseFix=1 end;if tonumber(a.bmax) then md.RPG_BaseMaxDamage=tonumber(a.bmax) end
  if type(a.base)=='table' then for k,v in pairs(a.base) do if type(v)=='number' then md[k]=v end end end
  -- (gun mods) the server's bases of the shared gun stats, and no record of an older write: what the server ordered is
  -- never taken for another mod's change
  for _,f in ipairs({'RPG_BaseMinDamage','RPG_BaseMaxRange','RPG_BaseMaxHitCount'}) do if type(a.sb)=='table' and tonumber(a.sb[f]) then md[f]=tonumber(a.sb[f]) end end
  md.PRPGE_W=nil
  if md.RPGEnhanceBaseSaved then FD.Apply(it) end   -- the owner's copy right away (the weapon in hand too, no re-equip)
 end) end end end
end
G.LevelShown=forgeOf   -- what the page shows (tests)
-- 1.0.12 (user: only 9 weapons / pieces showed, no way to see the rest): the item list of every forge tab scrolls - the
-- mouse wheel over it (PRPGE_PDAHome ListView, the Dossier's own lists) or the up / down keys under it with the rows
-- shown out of all. Returns the items to draw from y down; rh = one row (rows are rh + 6 apart).
local function chevron(ui,cx,cy,up,c)
 for i=0,4 do local w=2+i*2;local yy=up and (cy-2+i) or (cy+2-i);ui:drawRect(cx-w/2,yy,w,1,1,c[1],c[2],c[3]) end
end
function G.Rows(ui,list,L,y,rh,mx,my)
 local id='forge_'..tostring(G.tab or 'enhance')
 local step=rh+6;local bottom=L.y+L.h-8
 local cap=math.max(1,math.floor((bottom-y+6)/step))
 local okH,H=pcall(require,'PRPGE_PDAHome')
 do local drop={};for k in pairs(ui._lists or {}) do if k~=id and tostring(k):sub(1,6)=='forge_' then drop[#drop+1]=k end end
  for _,k in ipairs(drop) do ui._lists[k]=nil end end   -- another tab's list takes no wheel (copied first: Kahlua)
 if #list<=cap or not (okH and type(H)=='table' and H.ListView) then
  if okH and type(H)=='table' then ui._lists=ui._lists or {};ui._lists[id]=nil end
  local out={};for i=1,math.min(#list,cap) do out[i]=list[i] end;return out
 end
 local kh=lh()+12;bottom=bottom-kh-6
 local vis=H.ListView(ui,id,list,{x=L.x,y=L.y,w=L.w,h=L.h},y,step,bottom+6)
 local off=(ui._listScroll and ui._listScroll[id]) or 0;local n=#vis;local maxOff=math.max(0,#list-n)
 local ky=L.y+L.h-8-kh;local kw=math.floor((L.w-16-8)/3)
 local up={x=L.x+8,y=ky,w=kw,h=kh};local dn={x=L.x+L.w-8-kw,y=ky,w=kw,h=kh}
 local function key(r,isUp,can)
  local col=can and P.accent or P.muted
  Skin.Rounded(ui,r.x,r.y,r.w,r.h,6,(can and inside(mx,my,r)) and P.buttonHover or P.button,can and 1 or .5)
  ui:drawRectBorder(r.x,r.y,r.w,r.h,can and .6 or .2,col[1],col[2],col[3])
  chevron(ui,r.x+r.w/2,r.y+r.h/2,isUp,col)
  if can then hit(ui,r,function() ui._listScroll[id]=clamp(off+(isUp and -n or n),0,maxOff);sound('Tap') end) end
 end
 key(up,true,off>0);key(dn,false,off<maxOff)
 centre(ui,tostring(off+1)..'-'..tostring(off+n)..' / '..tostring(#list),L.x+L.w/2,ky+(kh-lh())/2,L.w-2*kw-30,P.muted)
 return vis
end
-- 1.0.12: what the SOUL MENDING tab draws with (the same stage effects, list and helpers)
G.FX={light=light,ring=ring,poly=poly,bigIcon=bigIcon,emit=emit,stepParts=stepParts,drawParts=drawParts,bolt=bolt,rnd=rnd,mix=mix,fxtex=fxtex,chanceRow=chanceRow}
G.Weapons=weapons;G.TexOf=texOf;G.Num=num;G.Player=player;G.RpgSound=rpgSound
G.Stage=stage   -- 1.0.12: MARROW WEAVING draws the same stage with its own state
PRPGE_PDAForge=G
pcall(require,'PRPGE_PDASoulMend')   -- the SOUL MENDING tab
pcall(require,'PRPGE_PDAForgeSoon')   -- the clothing tabs' fallback page
pcall(require,'PRPGE_PDAWeave')   -- MARROW WEAVING
pcall(require,'PRPGE_PDAStitch')   -- BILE STITCHING
PRPGE_PDAForge=G
return G
