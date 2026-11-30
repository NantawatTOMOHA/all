-- Survivor PDA 1.0.12 (user, after testing: "the weapons have to sound like their weapon plus their own sound ... the
-- effects are not visible ... the sledgehammer has to make them fly in the direction of the hit like a super attack"):
-- the Mythic weapons on the attacker's own game. The game plays the weapon's own swing / hit / shot sound; here each
-- Mythic weapon adds (no own sounds since the second test: they sounded odd and played on an empty gun)
-- a coloured light burst where it hits (an IsoLightSource for a moment), and its strike:
--   Titanbreaker   the zombie is knocked down and LAUNCHED W.LAUNCH tiles along the hit (stops at a wall)
--   Dragonbreath   every zombie hit is knocked down
--   Stormcaller    a bright lightning flash, the zombies around the one hit (W.ZAP tiles) stagger
--   Bloodmoon      blood bursts on the floor
-- and every Mythic weapon / boot keeps its condition (W.Mend, also on the server file's pass).
if isServer and isServer() and not (isClient and isClient()) then return {} end
local M=require 'PRPGE_Mythic'
local W={LAUNCH=3.2,LAUNCH_TICKS=14,ZAP=2.5,LIGHT_TICKS=12}
W.FX={
 soulreaver={c={.45,.80,1},r=5},
 titanbreaker={c={1,.50,.10},r=6,launch=true},
 bloodmoon={c={1,.08,.08},r=5,blood=true},
 stormcaller={c={.65,.85,1},r=8,zap=true},
 dragonbreath={c={1,.45,.08},r=6,down=true},
 eclipse={c={.65,.35,1},r=5},
 inferno={c={1,.55,.15},r=4},
 phantom={c={.75,.65,1},r=3},
}
local function mine(p) return p and p.isLocalPlayer and p:isLocalPlayer() end
-- light bursts
W.lights={}
local lightOk=true
function W.Light(x,y,z,c,r)
 if not lightOk then return end
 local ok,ls=pcall(function()
  local l=IsoLightSource.new(math.floor(x),math.floor(y),math.floor(z),c[1],c[2],c[3],r)
  getCell():addLamppost(l);return l end)
 if ok and ls then W.lights[#W.lights+1]={l=ls,left=W.LIGHT_TICKS} else lightOk=false end
end
-- launched zombies
W.flying={}
function W.Launch(p,z)
 local dx,dy=z:getX()-p:getX(),z:getY()-p:getY();local d=math.sqrt(dx*dx+dy*dy)
 if d<.01 then return end
 pcall(function() z:knockDown(true) end);pcall(function() z:setKnockedDown(true) end)
 W.flying[#W.flying+1]={z=z,dx=dx/d,dy=dy/d,left=W.LAUNCH_TICKS,step=W.LAUNCH/W.LAUNCH_TICKS}
end
local function fly(f)
 local z=f.z;if not z or (z.isDead and z:isDead() and f.left<W.LAUNCH_TICKS-4) then return false end
 local cell=getCell();local zz=math.floor(z:getZ())
 local cur=cell:getGridSquare(math.floor(z:getX()),math.floor(z:getY()),zz)
 local nx,ny=z:getX()+f.dx*f.step,z:getY()+f.dy*f.step
 local nsq=cell:getGridSquare(math.floor(nx),math.floor(ny),zz)
 if not (cur and nsq) then return false end
 if cur~=nsq and (cur:isBlockedTo(nsq) or not nsq:isFree(false)) then return false end
 z:setX(nx);z:setY(ny)
 return true
end
function W.Tick()
 if #W.lights>0 then
  local keep={}
  for _,e in ipairs(W.lights) do e.left=e.left-1;if e.left<=0 then pcall(function() getCell():removeLamppost(e.l) end) else keep[#keep+1]=e end end
  W.lights=keep
 end
 if W.pend then pcall(W.PendTick) end
 if #W.flying>0 then
  local keep={}
  for _,f in ipairs(W.flying) do f.left=f.left-1;local ok,go=pcall(fly,f);if ok and go and f.left>0 then keep[#keep+1]=f end end
  W.flying=keep
 end
end
function W.Busy() return #W.lights>0 or #W.flying>0 or W.pend~=nil end
-- NPCs (A-Life, Bandits, companions) are zombie bodies: the effects touch zombies and ENEMIES (hostile bandits, hostile
-- A-Life people: N.Kind 'bandit'), never a friendly NPC (N.Kind 'npc') - user: only zombies, bandits, enemies in general
function W.Friend(z,p)
 local okN,N=pcall(require,'PRPGE_NPCs')
 if okN and type(N)=='table' and N.Kind then local ok,k=pcall(N.Kind,z,p);return ok and k=='npc' end
 return false
end
-- the attack
-- a push (shove) or a stomp is not a weapon attack: no effect at all (user: "no flash for pushing a zombie")
function W.Shove(p)
 local function ask(m) local ok,r=pcall(function() return p[m](p) end);return ok and r==true end
 return ask('isDoShove') or ask('isDoStomp') or ask('isShoveStompAnim') or ask('isPerformingShoveAnimation') or ask('isPerformingStompAnimation')
end
local okV,VX=pcall(require,'PRPGE_MythicVFX');if not (okV and type(VX)=='table' and VX.Swing) then VX=nil end
W.VFX=VX
-- the weapons' own sounds (mythic/make_mythic_sounds2.py), played ON TOP of the game's sound of the weapon: the swing as
-- the swing starts (never for a push), the shot only when a round fires, the hit on the zombie (one each W.HIT_GAP ms).
-- The Phantom's silenced shot is its gun sound itself (its script SwingSound), so it has no shot layer here.
W.SND={
 soulreaver={sw='PRPGE_Myth_SoulreaverSwing',hit='PRPGE_Myth_SoulreaverHit'},
 titanbreaker={sw='PRPGE_Myth_TitanbreakerSwing',hit='PRPGE_Myth_TitanbreakerHit'},
 bloodmoon={sw='PRPGE_Myth_BloodmoonSwing',hit='PRPGE_Myth_BloodmoonHit'},
 stormcaller={sw='PRPGE_Myth_StormcallerSwing',hit='PRPGE_Myth_StormcallerHit'},
 dragonbreath={sh='PRPGE_Myth_DragonbreathShoot',hit='PRPGE_Myth_DragonbreathHit'},
 eclipse={sh='PRPGE_Myth_EclipseRifleShoot',hit='PRPGE_Myth_EclipseRifleHit'},
 inferno={sh='PRPGE_Myth_InfernoShoot',hit='PRPGE_Myth_InfernoHit'},
 phantom={hit='PRPGE_Myth_PhantomHit'},
}
W.HIT_GAP=70;W.hitAt=0
function W.Play(obj,name)
 if not (obj and name) then return end
 if not pcall(function() obj:getEmitter():playSound(name) end) then pcall(function() getSoundManager():PlayWorldSound(name,obj:getCurrentSquare(),0,20,1.0,false) end) end
end
local function nowMs() return getTimestampMs and getTimestampMs() or 0 end
-- the Titanbreaker's blow throws every enemy zombie in its zone (user: all of them, not only the one hit), once a swing
W.QUAKE_R=2.3;W.QUAKE_MAX=10;W.quakeAt=0
function W.Quake(p,z)
 local t=nowMs();if t-W.quakeAt<350 then return end;W.quakeAt=t
 local ok,list=pcall(function() return getCell():getZombieList() end);if not (ok and list) then return end
 local px,py=p:getX(),p:getY();local fx,fy=1,0
 local okD,d=pcall(function() return p:getForwardDirection() end);if okD and d then fx,fy=d:getX(),d:getY() end
 local n=0;local r2=W.QUAKE_R*W.QUAKE_R
 for i=0,list:size()-1 do local o=list:get(i)
  if o and o~=z and not W.Friend(o,p) then
   local dx,dy=o:getX()-px,o:getY()-py;local dd=dx*dx+dy*dy
   local dead=false;pcall(function() dead=o:isDead() end)
   if not dead and dd<=r2 and dd>.01 and (dx*fx+dy*fy)/math.sqrt(dd)>-.2 then W.Launch(p,o);n=n+1;if n>=W.QUAKE_MAX then break end end
  end
 end
 return n
end
-- a melee swing lands part way into the animation: the slash and the whoosh start W.LEAD before the impact, and the
-- hit sound plays AT the impact when an enemy is in the blade's reach (the hit event can come later - user: the hit
-- sounded after the zombie was down). The impact time is learned from the hits of each weapon (W.imp), from these first.
W.IMP={soulreaver=.26,titanbreaker=.42,bloodmoon=.32,stormcaller=.28};W.imp={};W.LEAD=.10
function W.Reach(p,w)
 local r=1.3;pcall(function() r=w:getMaxRange() end);r=(r or 1.3)+.45
 local ok,list=pcall(function() return getCell():getZombieList() end);if not (ok and list) then return nil end
 local px,py=p:getX(),p:getY();local fx,fy=1,0
 local okD,d=pcall(function() return p:getForwardDirection() end);if okD and d then fx,fy=d:getX(),d:getY() end
 local best,bd=nil,r*r
 for i=0,list:size()-1 do local o=list:get(i)
  if o and not W.Friend(o,p) then
   local dx,dy=o:getX()-px,o:getY()-py;local dd=dx*dx+dy*dy
   local dead=false;pcall(function() dead=o:isDead() end)
   if not dead and dd<bd and dd>.0001 and (dx*fx+dy*fy)/math.sqrt(dd)>.5 then best,bd=o,dd end
  end
 end
 return best
end
function W.PendTick()
 local e=W.pend;local t=nowMs()
 if not e.lead and t>=e.at-W.LEAD*1000 then e.lead=true;W.Play(e.p,W.SND[e.k] and W.SND[e.k].sw);if VX then pcall(VX.Swing,e.p,e.k) end end
 if not e.checked and t>=e.at and not W.SeenImpact then   -- (no impact event in this game: the learned time)
  e.checked=true
  if not e.sounded then local z=W.Reach(e.p,e.w);if z then e.sounded=true;W.hitAt=t;W.Play(z,W.SND[e.k] and W.SND[e.k].hit) end end
 end
 if e.k=='soulreaver' and not e.echoed and t>=(e.impact or e.at)+M.ECHO.delay*1000 then e.echoed=true;pcall(W.Echo,e.p,e.w) end
 if t>e.at+1500 then W.pend=nil end
end
-- the Soulreaver's echo slash (shared/PRPGE_Mythic M.ECHO): enemy zombies in a wide arc in front (never an NPC: their
-- mods run their health); single player cuts here, a server is asked (it checks and cuts; this game cuts its copy too)
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
function W.Echo(p,w)
 local ok,list=pcall(function() return getCell():getZombieList() end);if not (ok and list) then return 0 end
 local px,py=p:getX(),p:getY();local fx,fy=1,0
 local okD,d=pcall(function() return p:getForwardDirection() end);if okD and d then fx,fy=d:getX(),d:getY() end
 local okN,N=pcall(require,'PRPGE_NPCs')
 local r2=M.ECHO.reach*M.ECHO.reach;local hit,ids={},{}
 for i=0,list:size()-1 do local o=list:get(i)
  if o and #hit<M.ECHO.max then
   local dx,dy=o:getX()-px,o:getY()-py;local dd=dx*dx+dy*dy
   local dead=false;pcall(function() dead=o:isDead() or (o:getHealth() or 1)<=0 end)   -- (a zombie the blow killed: no echo on it)
   local npc=okN and type(N)=='table' and N.IsNPC and N.IsNPC(o)
   if not dead and not npc and dd<=r2 and dd>.0001 and (dx*fx+dy*fy)/math.sqrt(dd)>M.ECHO.cone then
    hit[#hit+1]=o;local okI,id=pcall(function() return o:getOnlineID() end);if okI and id then ids[#ids+1]=id end
   end
  end
 end
 W.Play(p,'PRPGE_Myth_SoulreaverEcho')
 if VX and VX.Echo then pcall(VX.Echo,p,hit) end
 for _,z in ipairs(hit) do M.EchoHurt(z) end
 -- (user: a hit sound came late after the zombie had died) the echo plays only its own sound, no second hit sound
 if not single() and #ids>0 and sendClientCommand then pcall(sendClientCommand,p,'PRPGEMythic','Echo',{ids=ids}) end
 return #hit
end
function W.Swing(p,w)
 if not mine(p) then return end
 local k=M.Held(p);if not (k and W.FX[k]) then return end
 if W.Shove(p) then return end
 local ranged=false;pcall(function() ranged=w and w:isRanged() end)
 if ranged then
  if VX and VX.HasRound(w) then W.Play(p,W.SND[k] and W.SND[k].sh);pcall(VX.Shot,p,k,w) end   -- a dry click: nothing
 else
  local t=nowMs();W.pend={p=p,k=k,w=w,t0=t,at=t+1000*(W.imp[k] or W.IMP[k] or .3)}
 end
end
-- 1.0.12 (user: the katana's splatter sounded after the zombie was down, multiplayer): an MP client does not run the
-- zombie's Hit at the impact - CombatManager.attackCollisionCheck sends the hit to the server and OnHitZombie comes back
-- with its answer (on a kill: the zombie is already falling). OnWeaponSwingHitPoint is fired at the impact itself
-- (single player and MP clients), so the hit sound and the hit flash play there; OnHitZombie keeps the rest.
function W.Impact(p,w)
 if not mine(p) then return end
 W.SeenImpact=true
 local k=M.Held(p);if not (k and W.FX[k]) then return end
 local ranged=false;pcall(function() ranged=w and w:isRanged() end);if ranged then return end
 if W.Shove(p) then return end
 local t=nowMs();local e=W.pend
 if not (e and e.p==p and t-e.t0<1500) or e.impact then return end
 e.impact=t;e.checked=true
 local dt=(t-e.t0)/1000;if dt>.08 and dt<1 then W.imp[k]=W.imp[k] and (W.imp[k]*.7+dt*.3) or dt end
 if not e.lead then e.lead=true;W.Play(p,W.SND[k] and W.SND[k].sw);if VX then pcall(VX.Swing,p,k) end end
 local z=W.Reach(p,w)
 if z and not e.sounded then e.sounded=true;W.hitAt=t;W.Play(z,W.SND[k] and W.SND[k].hit);e.vfx=true;if VX then pcall(VX.Hit,p,k,z,{},false) end end
end
function W.Hit(z,p,part,weapon)
 if not (z and mine(p)) then return end
 if W.Shove(p) then return end
 if W.Friend(z,p) then return end
 -- the Executioner's Brand: a lethal attack shows (a red burst)
 local boosted=false
 if M.Has(p,'executioner') and M.Boosted then local okW,hw=pcall(function() return p:getPrimaryHandItem() end);if okW and hw and M.Boosted(hw) then boosted=true;W.Light(z:getX(),z:getY(),z:getZ(),{1,.1,.1},5) end end
 local k=M.Held(p);local fx=k and W.FX[k]
 if not fx then if boosted and VX then pcall(VX.Hit,p,nil,z,nil,true) end;return end
 W.Light(z:getX(),z:getY(),z:getZ(),fx.c,fx.r)
 if fx.launch then W.Launch(p,z);W.Quake(p,z) end
 if fx.down then pcall(function() z:knockDown(true) end) end
 if fx.blood then pcall(function() z:splatBloodFloorBig() end) end
 local zapped={}
 if fx.zap then
  local ok,list=pcall(function() return getCell():getZombieList() end)
  if ok and list then
   local x,y=z:getX(),z:getY();local r2=W.ZAP*W.ZAP;local n=0
   for i=0,list:size()-1 do local o=list:get(i)
    if o and o~=z and not W.Friend(o,p) then local dx,dy=o:getX()-x,o:getY()-y   -- 1.0.12 (user): never a friendly NPC
     if dx*dx+dy*dy<=r2 then pcall(function() o:setStaggerBack(true) end);zapped[#zapped+1]=o;n=n+1;if n>=6 then break end end end
   end
  end
 end
 local t=nowMs();local e=W.pend
 if e and e.p==p and t-e.t0<1500 then
  -- a melee hit: learn when this weapon lands, start the slash now if it was not yet, one hit sound a swing
  if not e.impact then   -- the impact event did not come: this hit is the impact (single player without it)
   local dt=(t-e.t0)/1000;if dt>.08 and dt<1 then W.imp[k]=W.imp[k] and (W.imp[k]*.7+dt*.3) or dt end
   if not e.lead then e.lead=true;W.Play(p,W.SND[k] and W.SND[k].sw);if VX then pcall(VX.Swing,p,k) end end
   if not e.sounded then e.sounded=true;W.hitAt=t;W.Play(z,W.SND[k] and W.SND[k].hit) end
  end
  e.checked=true
 elseif not W.SeenImpact and t-W.hitAt>=W.HIT_GAP then W.hitAt=t;W.Play(z,W.SND[k] and W.SND[k].hit) end
 if VX and not (e and e.p==p and e.vfx and #zapped==0 and not boosted) then pcall(VX.Hit,p,k,z,zapped,boosted) end
end
-- Mythic items keep their condition (weapon in the hands, boots worn)
function W.Mend(p)
 local function full(it)
  if not it then return end
  pcall(function() if it:getCondition()<it:getConditionMax() then it:setCondition(it:getConditionMax()) end end)
  pcall(function() if it:hasHeadCondition() and it:getHeadCondition()<it:getHeadConditionMax() then it:setHeadCondition(it:getHeadConditionMax()) end end)
  pcall(function() if it:getSharpness()<1 then it:setSharpness(1) end end)
 end
 if M.Held(p) then local ok,w=pcall(function() return p:getPrimaryHandItem() end);if ok then full(w);if M.Refresh then pcall(M.Refresh,w) end end end
 if M.Has(p,'windrunner') then
  local ok,worn=pcall(function() return p:getWornItems() end)
  if ok and worn then for i=0,worn:size()-1 do local it=worn:getItemByIndex(i);if it and it:getFullType()==M.GEAR.windrunner then full(it) end end end
 end
end
if Events then
 if Events.OnWeaponSwing then Events.OnWeaponSwing.Add(function(p,w) pcall(W.Swing,p,w) end) end
 if Events.OnHitZombie then Events.OnHitZombie.Add(function(z,p,part,w) pcall(W.Hit,z,p,part,w) end) end
 if Events.OnWeaponSwingHitPoint then Events.OnWeaponSwingHitPoint.Add(function(p,w) pcall(W.Impact,p,w) end) end   -- 1.0.12: the impact itself
end
local okT,Tk=pcall(require,'PRPGE_Tick')
if okT and type(Tk)=='table' and Tk.Add then
 Tk.Add(function() if W.Busy() then W.Tick() end end,1,'MythicWeaponFx')
 Tk.Add(function() local p=getSpecificPlayer and getSpecificPlayer(0);if p and not p:isDead() then pcall(W.Mend,p)
  if VX then local k=M.Held(p);VX.held=(k and VX.STYLE[k]) and k or nil end end end,30,'MythicMend')   -- the aura of a held Mythic weapon
end
M.Weapons=W
PRPGE_MythicWeapons=W
return W
