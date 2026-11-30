-- Survivor PDA 1.0.12 (user: "VFX effects for the swings and hits of the weapons, custom ones, flashy, with motion ...
-- for the firearms and melee ones ... compatible with Viewpoint 1st and 3rd view"): the Mythic weapons' effects, drawn on
-- the attacker's own game. One 1 x 1 UI layer at the screen corner (it takes no clicks) draws textured quads
-- (media/ui/PRPGE_VFX_*.png, white, tinted) every frame at ANCHORS:
--   self    the survivor's weapon: in the game's view the world point in front of the survivor (isoToScreenX / Y), in
--           Viewpoint's first / third person a fixed place on the screen (the weapon there is at the bottom / centre)
--   zombie  a zombie's chest: in the game's view its world point, in Viewpoint's views the zombie's own screen place
--           (Viewpoint projects IsoZombie getScreenProperX / Y to its camera) lifted toward the eye line, sized by distance
--   world   a world point (game's view only; in Viewpoint's views it falls back to the zombie it came from)
-- Effects: swing (a fast blade trail with a motion trail and sparks off the tip), thrust, shot (muzzle flash, smoke, a
-- bullet streak - only when a round fires), hit flash / cut / ring / lightning and particles of each weapon's kind, and
-- small particles while a Mythic weapon is held (no glow ball: user). Nothing for a push / stomp (the caller checks).
if isServer and isServer() and not (isClient and isClient()) then return {} end
local V={list={},parts={},MAX_PARTS=260,MAX_FX=60,flip=1,seed=1}
V.TEXN={'Slash','Spark','Ring','Flare','Streak','Puff','Bolt'}
V.tex={}
function V.Tex(n)
 local t=V.tex[n]
 if t==nil then t=getTexture and getTexture('media/ui/PRPGE_VFX_'..n..'.png') or false;V.tex[n]=t end
 return t or nil
end
-- each weapon's look: c main colour, w white-ish core colour, sw swing kind, sh shot kind, hi hit kind, au aura kind
V.STYLE={
 soulreaver={c={.35,.72,1},w={.85,.97,1},sw='arc',trail=9,sweep=160,reach=1.5,d=230,hi='spirit',au='wisp'},
 titanbreaker={c={1,.45,.08},w={1,.85,.55},sw='arc',trail=6,sweep=175,reach=1.8,thick=1.6,d=290,hi='quake',au='ember'},
 bloodmoon={c={.85,.04,.06},w={1,.55,.5},sw='arc',trail=8,sweep=150,reach=1.6,thick=1.2,d=250,hi='blood',au='drip'},
 stormcaller={c={.45,.75,1},w={.9,.97,1},sw='thrust',reach=2.2,d=230,hi='storm',au='crackle'},
 soulecho={c={.75,.92,1},w={1,1,1},sw='arc',trail=12,sweep=175,reach=2.1,d=260,ghost=true},
 dragonbreath={c={1,.42,.05},w={1,.9,.45},sh='flame',hi='fire',au='smoke'},
 eclipse={c={.55,.25,1},w={.9,.8,1},sh='beam',hi='void',au='mote'},
 inferno={c={1,.5,.1},w={1,.92,.6},sh='tracer',hi='embers',au='ember'},
 phantom={c={.7,.6,1},w={.95,.92,1},sh='wisp',hi='ghost',au='mist'},
}
local function now() return getTimestampMs and getTimestampMs() or 0 end
-- own Park-Miller numbers (never %: Kahlua's % is wrong for big numbers)
local function rnd()
 local s=V.seed*16807;s=s-math.floor(s/2147483647)*2147483647;if s<=0 then s=s+2147483646 end;V.seed=s
 return s/2147483647
end
local function rr(a,b) return a+(b-a)*rnd() end
----------------------------------------------------------------------------
-- the view: 'iso' (the game's), 'first' / 'third' (Viewpoint; View.next() names the NEXT view: isometric -> first
-- -> third, so next 'third' = first person now, next 'isometric' = third person now)
----------------------------------------------------------------------------
V.viewAt=0;V.view='iso'
function V.Mode()
 local t=now()
 if t-V.viewAt>250 then
  V.viewAt=t;local m='iso'
  local ok,H=pcall(require,'PRPGE_ALifeJobsHUD')
  if ok and type(H)=='table' and H.Viewpoint3D then
   local ok2,is3=pcall(H.Viewpoint3D)
   if ok2 and is3 then
    m='third'
    local vp=rawget(_G,'Viewpoint');local VV=vp and vp.View
    if VV and VV.next then local ok3,n=pcall(VV.next);if ok3 and tostring(n)=='third' then m='first' end end
   end
  end
  V.view=m
 end
 return V.view
end
local function SW() return getCore():getScreenWidth() end
local function SH() return getCore():getScreenHeight() end
-- the game's view: a world point (x,y,z + h floors up) on the screen and the size of one tile there
function V.Screen(x,y,z,h) return isoToScreenX(0,x,y,z+(h or 0)),isoToScreenY(0,x,y,z+(h or 0)) end
function V.TilePx(x,y,z)
 local ax,ay=V.Screen(x,y,z);local bx,by=V.Screen(x+1,y,z)
 local d=math.sqrt((bx-ax)*(bx-ax)+(by-ay)*(by-ay));if d<4 then d=4 end;return d
end
-- the survivor's facing: on the screen (angle) and in the world (fx, fy)
function V.Facing(p)
 local fx,fy=1,0
 local ok,d=pcall(function() return p:getForwardDirection() end)
 if ok and d then fx,fy=d:getX(),d:getY() end
 local x,y,z=p:getX(),p:getY(),p:getZ()
 local ax,ay=V.Screen(x,y,z,.45);local bx,by=V.Screen(x+fx,y+fy,z,.45)
 return math.atan2(by-ay,bx-ax),fx,fy
end
-- Viewpoint's views (its zombie screen place is NOT a projection - Viewpoint replaces it with a cull point): our own
-- camera like Viewpoint's (Zomboid/viewpoint-live.properties: vertical FOV 66 first person / 50 third person, third
-- person camera behind and over the right shoulder). Tiles count as metres; heights in metres above the floor;
-- the camera looks level along the survivor's facing (Viewpoint's camera turns with the body; its pitch is not readable).
V.CAM={first={fov=66,back=-.10,side=0,eye=1.62},third={fov=50,back=1.9,side=.45,eye=1.75}}
V.H3D={self=1.15,zombie=1.25,ground=.05}      -- the weapon, a zombie's chest, the floor
V.SIZE3D=.33
V.WEAP3D={first={d=.5,side=.22,h=1.30},third={d=.15,side=.18,h=1.15}}
function V.Cam(mode,p)
 local c=V.CAM[mode];if not c then return nil end
 local fx,fy=1,0
 local ok,d=pcall(function() return p:getForwardDirection() end);if ok and d then fx,fy=d:getX(),d:getY() end
 local L=math.sqrt(fx*fx+fy*fy);if L<1e-6 then fx,fy,L=1,0,1 end;fx,fy=fx/L,fy/L
 local rx,ry=-fy,fx                       -- the survivor's right (x east, y south)
 local ex,ey=p:getX()-fx*c.back+rx*c.side,p:getY()-fy*c.back+ry*c.side
 local W,Hh=SW(),SH();local f=(Hh/2)/math.tan(math.rad(c.fov)/2)
 return {fx=fx,fy=fy,rx=rx,ry=ry,ex=ex,ey=ey,eh=c.eye,f=f,W=W,H=Hh}
end
-- a world point (x, y, height in metres) -> screen x, y, pixels a metre there; nil behind the camera
function V.Proj(cam,x,y,h)
 local dx,dy=x-cam.ex,y-cam.ey
 local zf=dx*cam.fx+dy*cam.fy;if zf<.25 then return nil end
 local xr=dx*cam.rx+dy*cam.ry
 local s=cam.f/zf
 -- effect sizes: a third of a real metre there (a full metre close up filled the view); places stay exact
 return cam.W/2+xr*s,cam.H/2-(h-cam.eh)*s,math.min(cam.H*.12,s*V.SIZE3D)
end
-- an anchor -> screen x, y, the size of a tile there, and nil when it cannot be placed now
function V.Anchor(a,mode)
 if mode=='iso' then
  if a.k=='self' then
   local p=a.p;local x,y,z=p:getX(),p:getY(),p:getZ();local fx,fy=1,0
   local ok,d=pcall(function() return p:getForwardDirection() end);if ok and d then fx,fy=d:getX(),d:getY() end
   local sx,sy=V.Screen(x+fx*(a.d or 0),y+fy*(a.d or 0),z,a.h or .42);return sx,sy,V.TilePx(x,y,z)
  elseif a.k=='zombie' then
   local o=a.z;local x,y,z=a.x,a.y,a.zz
   if o then local ok=pcall(function() x,y,z=o:getX(),o:getY(),o:getZ() end);if not ok then x,y,z=a.x,a.y,a.zz end end
   local sx,sy=V.Screen(x,y,z,a.h or .42);return sx,sy,V.TilePx(x,y,z)
  else local sx,sy=V.Screen(a.x,a.y,a.zz,a.h or 0);return sx,sy,V.TilePx(a.x,a.y,a.zz) end
 end
 -- Viewpoint's first / third person: the same world points through our camera
 local p=a.p or (getSpecificPlayer and getSpecificPlayer(0));if not p then return nil end
 local cam=V.Cam(mode,p);if not cam then return nil end
 local h=a.h or .42;local hm=(h<=.1) and V.H3D.ground or nil
 if a.k=='self' then
  -- the weapon: in front of the survivor, a little to the right, at the hands
  -- (first person: where the gun shows, low right in the view; the real hands sit below the screen edge)
  local W3=V.WEAP3D[mode];local d=(a.d or .3)+W3.d
  local x,y=p:getX()+cam.fx*d+cam.rx*W3.side,p:getY()+cam.fy*d+cam.ry*W3.side
  return V.Proj(cam,x,y,W3.h+(h-.42)*1.5)
 end
 local x,y=a.x,a.y
 if a.z then pcall(function() x,y=a.z:getX(),a.z:getY() end) end
 return V.Proj(cam,x,y,hm or (V.H3D.zombie+(h-.42)*1.5))
end
----------------------------------------------------------------------------
-- drawing helpers
----------------------------------------------------------------------------
function V.Quad(ui,tex,cx,cy,x0,y0,x1,y1,ang,sq,r,g,b,a)
 if not tex or a<=.01 then return end
 local c,s=math.cos(ang),math.sin(ang);sq=sq or 1
 local function P(x,y) return cx+(x*c-y*s),cy+(x*s+y*c)*sq end
 local ax,ay=P(x0,y0);local bx,by=P(x1,y0);local qx,qy=P(x1,y1);local dx,dy=P(x0,y1)
 ui:drawTextureAllPoint(tex,ax,ay,bx,by,qx,qy,dx,dy,r,g,b,math.min(1,a))
end
local function centred(ui,tex,x,y,size,ang,r,g,b,a,sq) V.Quad(ui,tex,x,y,-size/2,-size/2,size/2,size/2,ang or 0,sq or 1,r,g,b,a) end
function V.Beam(ui,tex,ax,ay,bx,by,wid,r,g,b,a)
 local dx,dy=bx-ax,by-ay;local L=math.sqrt(dx*dx+dy*dy);if L<1 then return end
 V.Quad(ui,tex,ax,ay,0,-wid/2,L,wid/2,math.atan2(dy,dx),1,r,g,b,a)
end
local function add(e) if #V.list<V.MAX_FX then e.t0=now();V.list[#V.list+1]=e end;return e end
local function ZA(z,h) return {k='zombie',z=z,x=z:getX(),y=z:getY(),zz=z:getZ(),h=h or .42} end
-- a particle at an anchor: offsets / speeds in tiles on the screen plane (u right, v up), life in ms
function V.Part(a,o)
 if #V.parts>=V.MAX_PARTS then return end
 o.a=a;o.t0=now();o.u=o.u or 0;o.v=o.v or 0;o.vu=o.vu or 0;o.vv=o.vv or 0
 V.parts[#V.parts+1]=o
end
local function burst(a,n,o)
 for i=1,n do
  local ang=rnd()*6.2832;local sp=rr(o.smin or .8,o.smax or 2.4)
  V.Part(a,{tex=o.tex or 'Spark',c=o.c,w=o.w,size=rr(o.size1 or .10,o.size2 or .22),life=rr(o.l1 or 280,o.l2 or 600),
   vu=math.cos(ang)*sp,vv=math.sin(ang)*sp*(o.flat or .7)+(o.up or 0),g=o.g or 0,grow=o.grow,fade=o.fade})
 end
end
----------------------------------------------------------------------------
-- starters (called by PRPGE_MythicWeapons on the survivor's own game)
----------------------------------------------------------------------------
function V.Swing(p,key)
 local st=V.STYLE[key];if not (st and st.sw) then return end
 V.flip=-V.flip
 if st.sw=='arc' then add({k='arc',p=p,key=key,ang=V.Facing(p),dir=V.flip,d=st.d or 170,tip=false})
 else add({k='thrust',p=p,key=key,ang=V.Facing(p),d=st.d or 170})
  for i=1,7 do V.Part({k='self',p=p,d=rr(.6,1.8),h=.42},{tex='Spark',c=st.c,w=st.w,size=rr(.06,.14),life=rr(150,320),vu=rr(-.8,.8),vv=rr(-.5,.8)}) end
 end
end
-- the Soulreaver's echo slash: a pale afterimage sweeping back the other way, a cut and a flash on each enemy it cuts
function V.Echo(p,targets)
 local st=V.STYLE.soulecho
 add({k='arc',p=p,key='soulecho',ang=V.Facing(p),dir=-V.flip,d=st.d,tip=false})
 for i,z in ipairs(targets or {}) do
  local A=ZA(z)
  add({k='cut',a=A,c=st.c,w=st.w,ang=rr(-.9,.9),size=1.6,d=220})
  add({k='flash',a=A,c={.45,.75,1},w=st.w,size=1.5,d=220})
  for j=1,3 do V.Part(A,{tex='Spark',c={.45,.75,1},w=st.w,size=rr(.08,.16),life=rr(400,700),u=rr(-.3,.3),vv=rr(.4,.9)}) end
 end
end
-- a round really fired? (OnWeaponSwing also runs for a dry click)
function V.HasRound(w)
 local ok,r=pcall(function()
  if w:isJammed() then return false end
  if w:isRoundChambered() then return true end
  return (w:getCurrentAmmoCount() or 0)>0
 end)
 return ok and r==true
end
function V.Shot(p,key,w)
 local st=V.STYLE[key];if not (st and st.sh) then return end
 local long=(key=='eclipse' or key=='inferno' or key=='dragonbreath') and .75 or .5
 local range=14;pcall(function() range=math.min(18,math.max(6,w:getMaxRange())) end)
 local e=add({k='shot',p=p,key=key,long=long,range=range,d=(st.sh=='beam') and 300 or 220})
 V.last=e
 local mz={k='self',p=p,d=long,h=.42}
 for i=1,(st.sh=='flame' and 3 or 2) do V.Part(mz,{tex='Puff',c={.55,.55,.6},size=rr(.25,.4),life=rr(500,900),vu=rr(-.15,.15),vv=rr(.25,.5),grow=1.8,fade=.45}) end
 if st.sh=='flame' then
  for i=1,16 do local d=rr(.3,3.2)
   V.Part({k='self',p=p,d=long+d,h=.42},{tex='Puff',c=(i<=5) and st.w or st.c,size=rr(.25,.5)*(.6+d*.25),life=rr(200,420),u=rr(-.35,.35)*d,vu=rr(-.2,.2),vv=rr(.1,.5),grow=1.6})
  end
 elseif st.sh=='wisp' then
  for i=1,4 do V.Part({k='self',p=p,d=long+rr(.5,4),h=.42},{tex='Puff',c=st.c,size=rr(.15,.28),life=rr(300,600),vv=rr(.1,.3),grow=1.4,fade=.5}) end
 end
end
function V.HitStreak(p,z)
 local e=V.last
 if e and e.p==p and now()-e.t0<220 then e.hit=z end
end
function V.Hit(p,key,z,zapped,boosted)
 local st=V.STYLE[key];local A=ZA(z)
 if boosted then add({k='flash',a=A,c={1,.1,.1},w={1,.7,.7},size=2.4,d=320});add({k='ring',a=A,c={1,.15,.1},size=2.6,d=380}) end
 if not st then return end
 if st.sh then V.HitStreak(p,z) end
 if st.sw=='arc' then add({k='cut',a=A,c=st.c,w=st.w,ang=rr(-.9,.9),size=(key=='titanbreaker') and 2.2 or 1.8,d=200}) end
 local hi=st.hi
 add({k='flash',a=A,c=st.c,w=st.w,size=(hi=='quake' and 3.2) or (hi=='void' and 2.6) or 2.1,d=240})
 if hi=='spirit' then
  add({k='ring',a=A,c=st.c,size=1.8,d=300})
  burst(A,16,{c=st.c,w=st.w,smin=.4,smax=1.6,up=.9,l1=500,l2=900,size1=.12,size2=.24})
  for i=1,4 do V.Part(A,{tex='Puff',c=st.c,size=rr(.25,.4),life=rr(600,900),u=rr(-.3,.3),vv=rr(.4,.8),grow=1.5,fade=.5}) end
 elseif hi=='quake' then
  local G=ZA(z,.02)
  add({k='ring',a=G,c=st.c,size=3.6,d=480,ground=true});add({k='ring',a=G,c=st.w,size=2.2,d=360,ground=true})
  burst(ZA(z,.1),14,{tex='Puff',c={.45,.38,.3},smin=.8,smax=2.2,up=1.6,g=5,size1=.10,size2=.2,l1=450,l2=800})
  burst(A,16,{c=st.c,w=st.w,smin=1.6,smax=3.6,g=3})
 elseif hi=='blood' then
  add({k='ring',a=A,c=st.c,size=1.6,d=260})
  burst(A,26,{c=st.c,smin=.9,smax=3,up=1.3,g=6,size1=.08,size2=.18,l1=400,l2=750})
 elseif hi=='storm' then
  add({k='bolt',from={k='self',p=p,d=.3,h=.42},a=A,c=st.c,w=st.w,d=260})
  for _,o in ipairs(zapped or {}) do add({k='bolt',from=A,a=ZA(o),c=st.c,w=st.w,d=230,thin=true}) end
  burst(A,14,{c=st.w,smin=1.5,smax=3.5,size1=.05,size2=.12,l1=150,l2=350})
 elseif hi=='fire' then
  burst(A,10,{tex='Puff',c=st.c,smin=.3,smax=1,up=.8,size1=.25,size2=.45,l1=300,l2=600,grow=1.5})
  burst(A,8,{c=st.w,smin=1,smax=2.5,g=2})
 elseif hi=='void' then
  add({k='ring',a=A,c=st.c,size=2.4,d=420,shrink=true})
  burst(A,18,{c=st.c,w=st.w,smin=.4,smax=1.8,size1=.08,size2=.18,l1=450,l2=800})
 elseif hi=='embers' then
  burst(A,18,{c=st.c,w=st.w,smin=1.2,smax=3.2,up=.6,g=3,size1=.06,size2=.14})
 elseif hi=='ghost' then
  add({k='ring',a=A,c=st.c,size=1.4,d=300})
  for i=1,3 do V.Part(A,{tex='Puff',c=st.c,size=rr(.3,.45),life=rr(500,800),u=rr(-.2,.2),vv=rr(.3,.6),grow=1.6,fade=.4}) end
 end
end
-- particles while a Mythic weapon is held (one every V.AURA_MS; no glow ball - user)
V.AURA_MS=60;V.auraAt=0
function V.Aura(p,key)
 local st=V.STYLE[key];if not st then return end
 local t=now();if t-V.auraAt<V.AURA_MS then return end;V.auraAt=t
 local au=st.au;local A={k='self',p=p,d=st.sh and .55 or .3,h=rr(.3,.5)}
 if au=='wisp' or au=='mote' then V.Part(A,{tex='Spark',c=st.c,w=st.w,size=rr(.12,.22),life=rr(600,1000),u=rr(-.3,.3),vv=rr(.2,.5)})
 elseif au=='ember' then V.Part(A,{tex='Spark',c=st.c,w=st.w,size=rr(.09,.16),life=rr(400,800),u=rr(-.25,.25),vv=rr(.35,.8)})
 elseif au=='drip' then V.Part(A,{tex='Spark',c=st.c,size=rr(.09,.15),life=rr(450,650),u=rr(-.18,.18),vv=0,g=2.5})
 elseif au=='crackle' then if rnd()<.5 then V.Part(A,{tex='Spark',c=st.w,size=rr(.08,.14),life=rr(90,170),u=rr(-.3,.3),vu=rr(-2,2),vv=rr(-2,2)}) end
 elseif au=='smoke' then if rnd()<.4 then V.Part({k='self',p=p,d=.7,h=.42},{tex='Puff',c={.5,.5,.55},size=rr(.12,.2),life=rr(700,1100),vv=rr(.2,.35),grow=1.8,fade=.3}) end
 elseif au=='mist' then if rnd()<.5 then V.Part(A,{tex='Puff',c=st.c,size=rr(.15,.25),life=rr(700,1000),u=rr(-.25,.25),vv=rr(.05,.15),grow=1.4,fade=.3}) end
 end
end
----------------------------------------------------------------------------
-- drawing
----------------------------------------------------------------------------
local function col(c) return c[1],c[2],c[3] end
-- the blade trail: copies of the crescent behind the moving edge, around the pivot (cx,cy) facing 'base'
local function arcDraw(ui,st,e,t,cx,cy,R,base,sq)
 local sweep=math.rad(st.sweep or 150);local th=st.thick or 1
 local k=math.min(1,t*2.2);k=1-(1-k)*(1-k)                       -- fast out, easing in at the end
 local head=-sweep/2+sweep*k;local n=st.trail or 6;local tex=V.Tex('Slash')
 local fade=t<.45 and 1 or (1-(t-.45)/.55)
 local r,g,b=col(st.c);local wr,wg,wb=col(st.w)
 for i=n,0,-1 do
  local a=base+e.dir*(head-i*sweep/(n*1.25))
  local f=fade*(1-i/(n+1))^1.4
  V.Quad(ui,tex,cx,cy,-R,-R*.5*th,R,0,a,sq,r,g,b,f*(st.ghost and .55 or .8))
  if i==0 then V.Quad(ui,tex,cx,cy,-R*.94,-R*.36*th,R*.94,0,a,sq,wr,wg,wb,fade) end
 end
 -- the tip's sparks: thrown off where the edge is
 if not e.tipAt or now()-e.tipAt>25 then
  e.tipAt=now()
  local a=base+e.dir*head-1.5708
  e.tips=e.tips or {}
  if #e.tips<14 and k<1 then e.tips[#e.tips+1]={x=cx+math.cos(a)*R*.95,y=cy+math.sin(a)*R*.95*sq,t0=now(),vx=rr(-1,1)*R*.6,vy=rr(-1,.3)*R*.6} end
 end
 for _,s in ipairs(e.tips or {}) do
  local q=(now()-s.t0)/260
  if q<1 then centred(ui,V.Tex('Spark'),s.x+s.vx*q,s.y+s.vy*q,R*.12*(1-q*.5),0,wr,wg,wb,(1-q)*.9) end
 end
end
function V.DrawFx(ui,e,t,T,mode)
 local st=V.STYLE[e.key]
 if e.k=='arc' then
  if mode=='iso' then
   local p=e.p;local x,y,z=p:getX(),p:getY(),p:getZ();local cx,cy=V.Screen(x,y,z,.42);local px=V.TilePx(x,y,z)
   arcDraw(ui,st,e,t,cx,cy,px*(st.reach or 1.4),e.ang+1.5708,.55)
  else
   -- first / third person: a slash across the view in front of the survivor
   local W,Hh=SW(),SH();local f=(mode=='first')
   arcDraw(ui,st,e,t,W*.5,Hh*(f and .80 or .66),Hh*(f and .55 or .30),0,f and .42 or .5)
  end
 elseif e.k=='thrust' then
  local ax,ay,px,ex,ey
  if mode=='iso' then
   local p=e.p;local x,y,z=p:getX(),p:getY(),p:getZ();ax,ay=V.Screen(x,y,z,.42);px=V.TilePx(x,y,z)
   local L=px*(st.reach or 2)*(.4+.6*math.min(1,t*3));ex,ey=ax+math.cos(e.ang)*L,ay+math.sin(e.ang)*L
  else
   ax,ay,px=V.Anchor({k='self',p=e.p,d=.2,h=.42},mode)
   local k=.4+.6*math.min(1,t*3);ex,ey=V.Anchor({k='self',p=e.p,d=.2+(st.reach or 2)*k,h=.42},mode)
   if not (ax and ex) then return false end;px=math.min(px,SH()*.08)
  end
  local r,g,b=col(st.c);local wr,wg,wb=col(st.w)
  V.Beam(ui,V.Tex('Streak'),ax,ay,ex,ey,px*.45,r,g,b,(1-t)*.8)
  V.Beam(ui,V.Tex('Streak'),ax,ay,ex,ey,px*.18,wr,wg,wb,(1-t))
  centred(ui,V.Tex('Flare'),ex,ey,px*(.8+.5*t),T*.004,r,g,b,(1-t))
 elseif e.k=='shot' then
  local ax,ay,px=V.Anchor({k='self',p=e.p,d=e.long,h=.42},mode);if not ax then return false end;if mode~='iso' then px=math.min(px,SH()*.06) end
  local bx,by
  if e.hit then local hx,hy=V.Anchor(ZA(e.hit),mode);bx,by=hx,hy end
  if not bx then
   if mode=='iso' then local okA,ang,fx,fy=pcall(V.Facing,e.p);local p=e.p
    bx,by=V.Screen(p:getX()+fx*(e.long+e.range),p:getY()+fy*(e.long+e.range),p:getZ(),.42)
   else bx,by=V.Anchor({k='self',p=e.p,d=e.long+e.range,h=.42},mode) end
  end
  local r,g,b=col(st.c);local wr,wg,wb=col(st.w)
  local fl=1-math.min(1,(T-e.t0)/90)
  if fl>0 then
   local ang=math.atan2(by-ay,bx-ax)
   centred(ui,V.Tex('Spark'),ax,ay,px*1.8,0,r,g,b,fl*.6)
   centred(ui,V.Tex('Flare'),ax,ay,px*(e.key=='dragonbreath' and 2.6 or 1.8),ang,r,g,b,fl)
   centred(ui,V.Tex('Flare'),ax,ay,px*.7,ang+.7,wr,wg,wb,fl)
  end
  local sh=st.sh
  if sh=='beam' then
   V.Beam(ui,V.Tex('Streak'),ax,ay,bx,by,px*.55,r,g,b,(1-t)*.9);V.Beam(ui,V.Tex('Streak'),ax,ay,bx,by,px*.2,wr,wg,wb,(1-t))
  elseif sh=='tracer' or sh=='wisp' then
   local k=math.min(1,t*1.6);local hx,hy=ax+(bx-ax)*k,ay+(by-ay)*k;local k0=math.max(0,k-.35)
   local tx,ty=ax+(bx-ax)*k0,ay+(by-ay)*k0;local a=(sh=='wisp') and .45 or 1
   V.Beam(ui,V.Tex('Streak'),tx,ty,hx,hy,px*.3,r,g,b,(1-t)*a);V.Beam(ui,V.Tex('Streak'),tx,ty,hx,hy,px*.1,wr,wg,wb,(1-t)*a)
  end
 elseif e.k=='flash' or e.k=='ring' or e.k=='cut' then
  local sx,sy,px=V.Anchor(e.a,mode);if not sx then return false end
  local r,g,b=col(e.c)
  if e.k=='flash' then local wr,wg,wb=col(e.w or e.c)
   centred(ui,V.Tex('Spark'),sx,sy,px*e.size*1.6,0,r,g,b,(1-t)*.55)
   centred(ui,V.Tex('Flare'),sx,sy,px*e.size*(.8+.7*t),t*.8,r,g,b,(1-t))
   centred(ui,V.Tex('Flare'),sx,sy,px*e.size*.6,.4-t*.6,wr,wg,wb,(1-t))
  elseif e.k=='ring' then
   local k=e.shrink and (1-t*.85) or (.25+t*.9)
   centred(ui,V.Tex('Ring'),sx,sy,px*e.size*k,0,r,g,b,(1-t)*.9,(e.ground and mode=='iso') and .5 or (e.ground and .35 or .75))
  else
   local wr,wg,wb=col(e.w);local L=px*e.size*(.5+.7*math.min(1,t*3))
   for j=0,1 do local a=e.ang+j*1.9;local dx,dy=math.cos(a)*L/2,math.sin(a)*L/2
    V.Beam(ui,V.Tex('Streak'),sx-dx,sy-dy,sx+dx,sy+dy,px*.32,r,g,b,(1-t))
    V.Beam(ui,V.Tex('Streak'),sx-dx,sy-dy,sx+dx,sy+dy,px*.11,wr,wg,wb,(1-t)) end
  end
 elseif e.k=='bolt' then
  local ax,ay=V.Anchor(e.from,mode);local bx,by,px=V.Anchor(e.a,mode)
  if not (ax and bx) then return false end
  local seg=e.thin and 4 or 6;local jag=px*(e.thin and .25 or .4)
  local step=math.floor((T-e.t0)/40);if e.step~=step then e.step=step;e.pts={} for i=1,seg-1 do e.pts[i]=rr(-1,1) end end
  local dx,dy=bx-ax,by-ay;local L=math.sqrt(dx*dx+dy*dy);if L<1 then return false end
  local nx,ny=-dy/L,dx/L;local lx,ly=ax,ay
  local r,g,b=col(e.c);local wr,wg,wb=col(e.w)
  for i=1,seg do
   local k=i/seg;local o=(i<seg) and e.pts[i]*jag or 0
   local qx,qy=ax+dx*k+nx*o,ay+dy*k+ny*o
   V.Beam(ui,V.Tex('Streak'),lx,ly,qx,qy,px*(e.thin and .25 or .45),r,g,b,(1-t))
   V.Beam(ui,V.Tex('Streak'),lx,ly,qx,qy,px*(e.thin and .08 or .14),wr,wg,wb,(1-t))
   lx,ly=qx,qy
  end
  centred(ui,V.Tex('Flare'),bx,by,px*1.2,T*.01,r,g,b,(1-t))
 end
 return false
end
function V.DrawPart(ui,o,T,mode)
 local t=(T-o.t0)/o.life;if t>=1 then return true end
 local sx,sy,px=V.Anchor(o.a,mode);if not sx then return false end
 local s=(T-o.t0)/1000
 local u=o.u+o.vu*s;local v=o.v+o.vv*s-.5*(o.g or 0)*s*s
 local size=px*o.size*(1+(o.grow or 0)*t)
 local c=o.c;if o.w and t<.3 then c=o.w end
 centred(ui,V.Tex(o.tex),sx+u*px,sy-v*px,size,0,c[1],c[2],c[3],(1-t)*(o.fade or 1))
 return false
end
function V.Draw(ui)
 if #V.list==0 and #V.parts==0 and not V.held then return end
 local mode=V.Mode()
 local T=now()
 if V.held then local p=getSpecificPlayer and getSpecificPlayer(0);if p and not p:isDead() then pcall(V.Aura,p,V.held) end end
 if #V.list>0 then
  local keep={}
  for _,e in ipairs(V.list) do
   local t=(T-e.t0)/e.d
   if t<1 then local ok,done=pcall(V.DrawFx,ui,e,t,T,mode);if ok and not done then keep[#keep+1]=e end end
  end
  V.list=keep
 end
 if #V.parts>0 then
  local keep={}
  for _,o in ipairs(V.parts) do local ok,done=pcall(V.DrawPart,ui,o,T,mode);if ok and not done then keep[#keep+1]=o end end
  V.parts=keep
 end
end
-- the layer: made once at game start, 1 x 1 at the corner, never takes the mouse
function V.Layer()
 if V.ui or not ISUIElement then return V.ui end
 local L=ISUIElement:derive('PRPGE_MythicVFXLayer')
 function L:render() V.Draw(self) end
 function L:onMouseDown() return false end
 function L:onMouseUp() return false end
 local ok,o=pcall(function() local o=ISUIElement.new(L,0,0,1,1);o:initialise();o:addToUIManager();return o end)
 if ok and o then V.ui=o end
 return V.ui
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() pcall(V.Layer) end) end
PRPGE_MythicVFX=V
return V
