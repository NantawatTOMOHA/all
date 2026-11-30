-- Survivor PDA 1.0.12 (user: real bandit NPCs of our own, no A-Life / Bandits needed, single player and multiplayer).
-- Build 42 has no NPC class a mod can use, so a person is made from one of the game's zombie bodies and everything
-- that makes it a zombie is switched off and replaced:
--  * LOOK (every game, H.Look): a living person's skin and clean clothes (H.Human); the anim variable PRPGEHuman=true makes the zombie states play our own human animation
--    set (media/AnimSets/zombie/*/PRPGE_H_*.xml: the game's own player clips - idle, walk, run, aim, fire, swing);
--    PRPGEArms / PRPGEAim / PRPGEPace pick the node; the weapon is in its hands (a held copy, the real one is in its
--    inventory for the body); the zombie voice is silenced (an empty voice bank) and it never shouts.
--  * NO ZOMBIE LEFT (the game that runs it): useless (no zombie chasing), no teeth (no bites, no infection), pulled out
--    of any zombie state it falls into (lunge, attack, face-target, turnalerted, thump, eating).
--  * BRAIN (H.Think, the game that runs the body: single player, or the multiplayer client that owns it): the nearest
--    survivor is its target; an armed one walks until it sees the target within H.GUN_RANGE, stops, aims and fires
--    every 1.6-2.8 s (the gun's own sound, the game's noise, a hit chance by range); a melee one walks, runs in from
--    H.RUN_AT and swings within H.REACH; both path round walls with the game's own path finder.
--  * DAMAGE: a measured wound on one body part (H.Wound: a bullet / a cut / a bruise, H.DMG - several hits to put a
--    survivor down; user: we must be able to defend ourselves) - in single player at once, in multiplayer the owner asks the server (PRPGEHuman
--    'Shot' / 'Swing'), which checks the body, the range and the rate before it wounds and syncs (sendDamage), and
--    every other game plays the move and the sound ('Fx').
-- People are known by mod data on the server / single player (md.PRPGE_Human) and by network id on clients (the
-- server's 'Humans' list, sent by PRPGE_RaidServer). Everything is in pcall: a missing engine call never breaks a frame.
local H={MODULE='PRPGEHuman',byId={},seen=setmetatable({},{__mode='k'}),mind=setmetatable({},{__mode='k'}),stats={shots=0,hits=0,swings=0,paths=0}}
H.TAG='PRPGE_Human'
H.VOICE='PRPGESilent'
H.NATIVE={lunge=true,['lunge-network']=true,turnalerted=true,['face-target']=true,attack=true,['attack-network']=true,attackvehicle=true,
 ['attackvehicle-network']=true,eatbody=true,thump=true,fakedead=true,['fakedead-attack']=true}
H.GUN_RANGE=16      -- armed people fire from this close while they see the target
H.SIGHT=40          -- they look for a target this far
H.RUN_AT=6          -- melee people jog in only from this close (user: not too fast); farther they walk
H.REACH=1.35        -- a swing reaches this far
H.SHOT_GAP={2400,4000}
H.FIRST_SHOT={1200,2200}   -- the time to aim once they see you
H.SWING_GAP=1900
H.SWING_HIT=420     -- ms from the swing's start to its blow
H.PATH_GAP=2200     -- a new path at most this often
H.SERVER_RANGE=26   -- the server refuses a shot from farther (multiplayer)
H.SERVER_GAP=700    -- nor two from one person within this many ms
H.ENTRY_R=12        -- a way into the survivor's building is looked for this far around the survivor
H.ENTRY_GAP=5000    -- and looked for again this often
H.BASH_GAP=1500     -- a blow on a locked door this often
H.BASH_DMG={45,75}  -- door health a blow takes (a wooden door ~10-15 blows)
H.BASH_MAX=14       -- a door still standing after this many blows gives way
H.OPEN_TRIES=2      -- an 'unlocked' door that does not open after this many tries is beaten down
H.STUCK_MS=2500     -- not moving this long near the way in = act from where it stands
H.CLOSE_PATH=1200   -- a new path this often when the survivor is near (they press the attack)
H.COST={door_open=0,door=2,door_locked=9,window_open=18,window=20,window_locked=22}   -- doors (even a locked one) before any window
H.ENTRY_GIVEUP=6000 -- still outside this long at an open way in: pushed through once, then that way is given up
H.CLIMB_MS=3200     -- a climb through a window is never interrupted for this long
H.THREAT_R=6        -- zombies this close are a danger to a person
H.THREAT_GAP=800    -- looked for this often
H.ZDMG={melee={.35,.6},gun={.6,1.0}}   -- health a blow / a shot takes from a zombie
local function now() return getTimestampMs and getTimestampMs() or 0 end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function mpClient() return isClient and isClient() end
local function mpServer() return isServer and isServer() end
local function md(z) local ok,d=pcall(function() return z:getModData() end);if ok and type(d)=='table' then return d end end
local function rnd(n) if n<=1 then return 0 end;return ZombRand(n) end
local function var(z,k,v) pcall(function() z:setVariable(k,v) end) end
local function T(k,f) local key='UI_PRPGE_'..k;local s=getText and getText(key);if s==nil or s==key then return f end;return s end
----------------------------------------------------------------------------
-- What a person carries: arms 'melee' / 'handgun' / 'rifle', w = the weapon's type, s = its shot sound.
----------------------------------------------------------------------------
H.HANDGUNS={['Base.Pistol']=true,['Base.Revolver']=true,['Base.Pistol2']=true,['Base.Pistol3']=true,['Base.Revolver_Short']=true,['Base.Revolver_Long']=true}
H.JOG_FROM=20       -- far away and not yet seen: they jog in (they come to you), walk the last tiles
function H.Spec(z)
 local d=md(z);if d and type(d[H.TAG])=='table' then return d[H.TAG] end
 local ok,id=pcall(function() return z:getOnlineID() end)
 if ok and id and H.byId[id] then return H.byId[id] end
end
-- the server / single player: a body becomes a person
function H.Make(z,spec)
 local d=md(z);if not d then return false end
 d[H.TAG]={arms=spec.arms,w=spec.w,s=spec.s,two=spec.two}
 pcall(function() z:setUseless(true) end);pcall(function() z:setNoTeeth(true) end)
 pcall(function() z:setReanimate(false) end);pcall(function() z:setFakeDead(false) end);pcall(function() z:setTarget(nil) end)
 pcall(function() z:doShambler() end)   -- a walking person (user: not too fast)
 H.Look(z,d[H.TAG],true)
 return true
end
-- every game: the look (variables are not synced in multiplayer, so each game sets its own; again every few seconds)
function H.Look(z,spec,force)
 local t=now();local s=H.seen[z]
 if s and not force and t-s.at<3000 then return end
 H.seen[z]={at=t}
 pcall(H.Human,z)   -- a living skin, clean clothes
 var(z,'PRPGEHuman',true);var(z,'PRPGEArms',spec.arms or 'melee')
 if not s then var(z,'PRPGEAim',false);var(z,'PRPGEPace','walk');pcall(function() z:clearAttachedItems() end) end
 pcall(function() z:getDescriptor():setVoicePrefix(H.VOICE) end)
 pcall(function() z:setCanShout(false) end)
 pcall(function() z:setUseless(true) end);pcall(function() z:setNoTeeth(true) end)
 if spec.w and not (mpServer() and not single()) then H.Hold(z,spec) end   -- a dedicated server draws nothing
end
-- the weapon stays in the hands (user: their weapon disappeared): checked on every look and given again when the game
-- dropped it; single player / the server use the person's own weapon from its inventory (it stays with the body),
-- a multiplayer client a held copy (zombie inventories are the server's)
function H.Hold(z,spec)
 local cur=nil;pcall(function() cur=z:getPrimaryHandItem() end)
 if cur then local ok,ft=pcall(function() return cur:getFullType() end);if ok and ft==spec.w then return false end end
 local item=nil
 if not mpClient() then pcall(function() item=z:getInventory():getFirstTypeRecurse(spec.w) end) end
 if not item then pcall(function() item=instanceItem(spec.w) end) end
 if not item then return false end
 pcall(function() z:setPrimaryHandItem(item);if spec.two then z:setSecondaryHandItem(item) end end)
 H.stats.held=(H.stats.held or 0)+1
 return true
end
----------------------------------------------------------------------------
-- A living person's skin (user: they came with zombie skin): the game picks a zombie body texture (M_ZedBody0N /
-- F_ZedBody0N by rot stage) unless the visual has its own skin name, so each person gets a living one (MaleBody0N /
-- FemaleBody0N, by its network id: every game shows the same) and the zombie blood, dirt and holes come off the body
-- and the clothes. Once per body on each game (the model is rebuilt then), again only if the game gave it a zombie skin.
----------------------------------------------------------------------------
H.SKINS={m={'MaleBody01','MaleBody02','MaleBody03','MaleBody04','MaleBody05'},f={'FemaleBody01','FemaleBody02','FemaleBody03','FemaleBody04','FemaleBody05'}}
H.skinned=setmetatable({},{__mode='k'})
function H.SkinOf(z)
 local fem=false;pcall(function() fem=z:isFemale()==true end)
 local id=1;pcall(function() id=math.abs(math.floor(tonumber(z:getOnlineID()) or 1)) end)
 local list=fem and H.SKINS.f or H.SKINS.m
 return list[1+(id-math.floor(id/#list)*#list)]
end
function H.Human(z)
 local ok,hv=pcall(function() return z:getHumanVisual() end);if not ok or not hv then return false end
 local want=H.SkinOf(z);local cur=nil;pcall(function() cur=hv:getSkinTexture() end)
 if H.skinned[z]==want and not (type(cur)=='string' and cur:find('Zed',1,true)) then return false end
 H.skinned[z]=want
 pcall(function() hv:setSkinTextureName(want) end)
 pcall(function() hv:removeBlood() end);pcall(function() hv:removeDirt() end)
 pcall(function()
  local iv=z:getItemVisuals()
  for j=0,iv:size()-1 do
   local v=iv:get(j)
   pcall(function() v:removeBlood() end);pcall(function() v:removeDirt() end)
   for k=0,H.HOLES do pcall(function() v:removeHole(k) end) end
  end
 end)
 pcall(function() z:resetModelNextFrame() end)
 H.stats.skins=(H.stats.skins or 0)+1
 return true
end
H.HOLES=40   -- the clothes' blood / hole parts (BloodBodyPartType has fewer; a missing one is skipped)
----------------------------------------------------------------------------
-- Moving, facing, one-shot moves.
----------------------------------------------------------------------------
function H.PathTo(z,x,y,zz)
 local ok=pcall(function()
  local b=z:getPathFindBehavior2();b:cancel();b:reset();z:setPath2(nil);z:setTarget(nil)
  b:pathToLocationF(x,y,zz or 0)
  z:setVariable('bPathfind',true)
  if PathFindState and PathFindState.instance then z:changeState(PathFindState.instance()) end
 end)
 if ok then H.stats.paths=H.stats.paths+1 end
 return ok
end
function H.Stop(z)
 pcall(function() local b=z:getPathFindBehavior2();b:cancel() end)
 pcall(function() z:setMoving(false) end);var(z,'bMoving',false);var(z,'bPathfind',false)
 pcall(function() if ZombieIdleState and ZombieIdleState.instance then z:changeState(ZombieIdleState.instance()) end end)
end
function H.Face(z,p) pcall(function() z:faceLocationF(p:getX(),p:getY()) end) end
function H.Bump(z,name)
 pcall(function() z:setBumpType(name) end);pcall(function() z:setBumpDone(false) end);var(z,'BumpAnimFinished',false)
end
function H.Sound(z,snd)
 if not snd then return end
 local ok=pcall(function() z:getEmitter():playSound(snd) end)
 if not ok then pcall(function() z:playSound(snd) end) end
end
function H.Noise(z) pcall(function() addSound(z,math.floor(z:getX()),math.floor(z:getY()),math.floor(z:getZ()),50,50) end) end
-- out of any zombie state (the game that runs it). Runs EVERY tick for every person (H.Calm): a zombie lunge / attack /
-- bite / eating started between two brain passes is cancelled before its hit frame (user report: one 'bandit'
-- attacked like a zombie, killed in one blow and ate the body).
function H.Settle(z)
 pcall(function() z:setTarget(nil) end)
 local ok,st=pcall(function() return z:getActionStateName() end)
 if ok and st and H.NATIVE[st] then
  pcall(function() z:clearAggroList() end)
  pcall(function() z:setEatBodyTarget(nil,false) end);pcall(function() z:setBodyToEat(nil) end)
  pcall(function() z:setForceEatingAnimation(false) end)
  pcall(function() if ZombieIdleState and ZombieIdleState.instance then z:changeState(ZombieIdleState.instance()) end end)
  H.stats.settled=(H.stats.settled or 0)+1
  return true
 end
 pcall(function() z:setUseless(true) end)
 return false
end
----------------------------------------------------------------------------
-- Wounds (user: never too strong - we must be able to defend ourselves): our own measured wound on one body part,
-- never the weapon's full damage. A shot: a bullet in the part + H.DMG.gun damage; a blade: a cut; a blunt blow: a
-- bruise of H.DMG.melee. Several hits are needed to put a healthy survivor down; bleeding can be bandaged.
----------------------------------------------------------------------------
-- body parts by how often a shot / a blow lands there (indexes of BodyPartType: hands 0-1, forearms 2-3, upper arms 4-5,
-- upper / lower torso 6-7, head 8, neck 9, groin 10, thighs 11-12, shins 13-14, feet 15-16)
H.PARTS={6,6,6,7,7,7,4,5,2,3,11,12,13,14,0,1,10,8,9,15,16}
H.DMG={gun={9,15},melee={5,9}}
H.BLADES={['Base.Machete']=true,['Base.HuntingKnife']=true,['Base.Axe']=true,['Base.KitchenKnife']=true}
function H.Wound(p,spec,kind)
 if not p then return false end
 local part=H.PARTS[1+rnd(#H.PARTS)]
 local r=kind=='gun' and H.DMG.gun or H.DMG.melee;local dmg=r[1]+rnd(r[2]-r[1]+1)
 if part==8 or part==9 then dmg=math.floor(dmg*.8) end   -- head / neck: no instant kills either
 local ok=pcall(function()
  local bp=p:getBodyDamage():getBodyParts():get(part)
  if kind=='gun' then pcall(function() bp:setHaveBullet(true,0) end)
  elseif spec and H.BLADES[spec.w] then pcall(function() bp:setCut(true) end) end
  bp:AddDamage(dmg)
 end)
 H.stats.hits=H.stats.hits+1;H.stats.dmg=dmg
 return ok
end
-- a line under the survivor's feet on their own game
function H.Hurt(p,kind)
 local s=kind=='gun' and T('RaidHaloShot','You were shot!') or T('RaidHaloCut','A bandit hit you!')
 pcall(function() p:setHaloNote(s,1,.25,.25,250) end)
end
----------------------------------------------------------------------------
-- The brain (the game that runs the body).
----------------------------------------------------------------------------
local function players()
 local out={}
 if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then out[1]=p end;return out end
 local ok,list=pcall(getOnlinePlayers)
 if ok and list then for i=0,list:size()-1 do out[#out+1]=list:get(i) end end
 return out
end
function H.Target(z)
 local best,bd
 for _,p in ipairs(players()) do
  local ok,good=pcall(function() return not p:isDead() and math.abs(p:getZ()-z:getZ())<1 end)
  if ok and good then
   local dx,dy=p:getX()-z:getX(),p:getY()-z:getY();local d=dx*dx+dy*dy
   if d<=H.SIGHT*H.SIGHT*4 and (not bd or d<bd) then best,bd=p,d end
  end
 end
 return best,bd and math.sqrt(bd) or nil
end
----------------------------------------------------------------------------
-- Breaking in (user: they come from outside and get into the building we are in with any way they have): when the
-- survivor is inside a building and the person is not, it picks the best way in near the survivor - an open door or
-- window, an unlocked door (opened), a closed window (opened, or smashed when locked), a locked door (beaten down) -
-- walks to the outside of it, opens / breaks it, climbs through a window, then hunts the survivor inside. Barricaded
-- ways are left alone. Multiplayer: the owner asks the server ('Breach'), which checks the person stands at it.
----------------------------------------------------------------------------
local function cell() local ok,c=pcall(getCell);return ok and c or nil end
local function sqAt(x,y,zz) local c=cell();if not c then return nil end;local ok,s=pcall(function() return c:getGridSquare(x,y,zz) end);return ok and s or nil end
local function isA(o,cls) local ok,v=pcall(instanceof,o,cls);return ok and v==true end
local function B(f) local ok,v=pcall(f);return ok and v==true end
function H.KindOf(o)
 if isA(o,'IsoDoor') then return 'door' end
 if isA(o,'IsoWindow') then return 'window' end
 if isA(o,'IsoThumpable') and B(function() return o:isDoor() end) then return 'door' end
end
function H.Indoors(c)
 return B(function() local s=c:getCurrentSquare();return s~=nil and not s:isOutside() and s:getBuilding()~=nil end)
end
function H.Passable(o,kind)
 if kind=='door' then return B(function() return o:IsOpen() end) or B(function() return o:isDestroyed() end) end
 return B(function() return o:IsOpen() end) or B(function() return o:isSmashed() end) or B(function() return o:isGlassRemoved() end) or B(function() return o:isDestroyed() end)
end
-- only methods the class has (a missing Java method logs a stack trace even inside pcall): isLockedByKey is a door's,
-- isPermaLocked a window's
local function locked(o,kind)
 if kind=='window' then return B(function() return o:isLocked() end) or B(function() return o:isPermaLocked() end) end
 return B(function() return o:isLocked() end) or B(function() return o:isLockedByKey() end)
end
-- the outside square in front of a door / window on sq and the inside one (nil = a door between two rooms)
function H.Sides(sq,o)
 local x,y,zz=sq:getX(),sq:getY(),sq:getZ();local north=B(function() return o:getNorth() end)
 local nb=north and sqAt(x,y-1,zz) or sqAt(x-1,y,zz);if not nb then return nil end
 local sOut=B(function() return sq:isOutside() end);local nOut=B(function() return nb:isOutside() end)
 if sOut and not nOut then return sq,nb end
 if nOut and not sOut then return nb,sq end
end
function H.FindEntry(z,p,bad)
 local okB,b=pcall(function() return p:getCurrentSquare():getBuilding() end);if not okB or not b then return nil end
 local px,py=math.floor(p:getX()),math.floor(p:getY());local zx,zy=z:getX(),z:getY()
 local best,bs
 for x=px-H.ENTRY_R,px+H.ENTRY_R do for y=py-H.ENTRY_R,py+H.ENTRY_R do
  local sq=sqAt(x,y,0)
  if sq then
   local okO,objs=pcall(function() return sq:getObjects() end)
   if okO and objs then
    for i=0,objs:size()-1 do
     local o=objs:get(i);local kind=H.KindOf(o)
     if kind and not (bad and bad[o]) and not B(function() return o:isBarricaded() end) then
      local out,inn=H.Sides(sq,o)
      if out and B(function() return inn:getBuilding()==b end) then
       local pass=H.Passable(o,kind);local lk=locked(o,kind)
       local cost=H.COST[kind..(pass and '_open' or (lk and '_locked' or ''))] or 20
       local ox,oy=out:getX()+.5,out:getY()+.5
       local score=math.sqrt((ox-zx)^2+(oy-zy)^2)+.5*math.sqrt((ox-px)^2+(oy-py)^2)+cost
       if not bs or score<bs then bs=score;best={o=o,kind=kind,x=sq:getX(),y=sq:getY(),z=0,ox=ox,oy=oy,ix=inn:getX()+.5,iy=inn:getY()+.5} end
      end
     end
    end
   end
  end
 end end
 if best then H.stats.entries=(H.stats.entries or 0)+1 end
 return best
end
local function stillThere(e)
 local sq=sqAt(e.x,e.y,e.z);if not sq then return false end
 local ok,objs=pcall(function() return sq:getObjects() end);if not ok or not objs then return false end
 for i=0,objs:size()-1 do if objs:get(i)==e.o then return true end end
 return false
end
-- what is done to a door / window (single player and the server)
function H.Apply(z,o,kind,k)
 if k=='open' then
  if kind=='door' then
   pcall(function() if not o:IsOpen() then o:ToggleDoor(z) end end)
   if not B(function() return o:IsOpen() end) and not locked(o,kind) then   -- the game refused a zombie body: open it ourselves
    pcall(function() o:ToggleDoorSilent() end)
    if mpServer() then pcall(function() o:sync() end) end
   end
  else pcall(function() if not o:IsOpen() then o:ToggleWindow(z) end end) end
 elseif k=='smash' then
  pcall(function() o:smashWindow() end);H.Noise(z)
 elseif k=='hit' then
  local snd=nil;pcall(function() snd=o:getThumpSound() end);H.Sound(z,snd or 'ZombieThumpGeneric')
  local amt=H.BASH_DMG[1]+rnd(H.BASH_DMG[2]-H.BASH_DMG[1]+1)
  pcall(function() local h=(tonumber(o:getHealth()) or 0)-amt;if h<=0 then o:destroy() else o:setHealth(h) end end)
  H.Noise(z)
 elseif k=='break' then
  local snd=nil;pcall(function() snd=o:getThumpSound() end);H.Sound(z,snd or 'ZombieThumpGeneric')
  pcall(function() o:destroy() end);H.Noise(z)
 end
 H.stats.breach=(H.stats.breach or 0)+1;H.stats.lastBreach=k
end
function H.Breach(z,e,k)
 if mpClient() then
  local okZ,zid=pcall(function() return z:getOnlineID() end);local me=getSpecificPlayer and getSpecificPlayer(0)
  if okZ and me and sendClientCommand then pcall(sendClientCommand,me,H.MODULE,'Breach',{z=zid,x=e.x,y=e.y,zz=e.z,k=k,kind=e.kind}) end
  if (k=='hit' or k=='break') and e.kind=='door' then local snd=nil;pcall(function() snd=e.o:getThumpSound() end);H.Sound(z,snd or 'ZombieThumpGeneric') end
  return
 end
 H.Apply(z,e.o,e.kind,k)
end
function H.BreakIn(z,spec,p,m,t)
 local e=m.entry
 if e and not stillThere(e) then e=nil end
 if not e or t-(m.entryAt or 0)>=H.ENTRY_GAP then
  m.bad=m.bad or setmetatable({},{__mode='k'})
  local better=H.FindEntry(z,p,m.bad)
  if not e or not better or better.o==e.o or not H.Passable(e.o,e.kind) or H.Passable(better.o,better.kind) then e=better or e end
  m.entry=e;m.entryAt=t
 end
 if not e then return nil end   -- no way in found: go as close as the path finder gets
 if m.workOn~=e.o then m.workOn=e.o;m.tries=0;m.blows=0;m.climbs=0;m.openAt=nil;m.pushed=false end
 var(z,'PRPGEAim',false)
 local d=math.sqrt((e.ox-z:getX())^2+(e.oy-z:getY())^2)
 if d>1.4 and not (d<=3.2 and m.stuck) then   -- (a path near a door often ends a step short: act from there)
  H.Pace(z,m,'walk')
  if t-m.path>=H.PATH_GAP then m.path=t;m.moving=H.PathTo(z,e.ox,e.oy,e.z) end
  return 'entry'
 end
 if m.moving then H.Stop(z);m.moving=false end
 pcall(function() z:faceLocationF(e.ix,e.iy) end)
 m.act=m.act or 0
 if H.Passable(e.o,e.kind) then
  m.openAt=m.openAt or t
  if t-m.openAt>=H.ENTRY_GIVEUP then   -- still outside: through once by hand, then this way is given up
   if not m.pushed then m.pushed=true;m.openAt=t;H.Through(z,e);return 'through' end
   m.bad[e.o]=true;m.entry=nil;m.workOn=nil;return 'giveup'
  end
  if e.kind=='window' and m.climbs<1 then
   if t>=m.act then m.act=t+H.CLIMB_MS;m.climbs=m.climbs+1;m.climbUntil=t+H.CLIMB_MS;pcall(function() z:climbThroughWindow(e.o) end);H.stats.climbs=(H.stats.climbs or 0)+1 end
   return 'climb'
  end
  if t-m.path>=800 then m.path=t;m.moving=H.PathTo(z,e.ix,e.iy,e.z) end   -- through the open door / window
  return 'enter'
 end
 if not locked(e.o,e.kind) and m.tries<H.OPEN_TRIES then
  if t>=m.act then m.act=t+600;m.tries=m.tries+1;H.Breach(z,e,'open') end
  return 'open'
 end
 if t>=m.act then m.act=t+H.BASH_GAP;m.bashAt=t+H.SWING_HIT;H.Bump(z,spec.two and 'PRPGESwing2' or 'PRPGESwing1') end
 if m.bashAt and t>=m.bashAt then
  m.bashAt=nil;m.blows=m.blows+1
  H.Breach(z,e,e.kind=='window' and 'smash' or (m.blows>=H.BASH_MAX and 'break' or 'hit'))
 end
 return e.kind=='window' and 'smash' or 'bash'
end
----------------------------------------------------------------------------
-- Zombies (user: they sense zombies around and defend themselves, but the focus is on you): the nearest real zombie
-- within H.THREAT_R (never one of our people or another mod's NPC). A melee person swings at one in reach while the
-- survivor is not; an armed one shoots one within 4 tiles while it cannot shoot the survivor. A zombie loses health
-- (H.ZDMG) and dies by the person's hand (no survivor gets the kill). Multiplayer: the owner asks the server ('Defend').
----------------------------------------------------------------------------
local NPCS=nil
local function realZombie(o)
 if H.Spec(o) then return false end
 local d=md(o);if d and d.PRPGE_Raider~=nil then return false end
 if NPCS==nil then local ok,N=pcall(require,'PRPGE_NPCs');NPCS=(ok and type(N)=='table' and N.IsNPC) and N or false end
 if NPCS then local ok,v=pcall(NPCS.IsNPC,o);if ok and v then return false end end
 return true
end
H.RealZombie=realZombie
function H.Threat(z,m,t)
 if t-(m.thAt or 0)<H.THREAT_GAP then
  if m.th then local ok,dead=pcall(function() return m.th:isDead() end);if not ok or dead then m.th=nil end end
  if m.th then local ok,dd=pcall(function() return math.sqrt((m.th:getX()-z:getX())^2+(m.th:getY()-z:getY())^2) end);if ok then m.thD=dd end end
  return m.th,m.thD
 end
 m.thAt=t;m.th=nil;m.thD=nil
 local okL,list=pcall(function() return getCell():getZombieList() end);if not okL or not list then return nil end
 local zx,zy,zz=z:getX(),z:getY(),z:getZ();local best,bd;local R2=H.THREAT_R*H.THREAT_R
 for i=0,list:size()-1 do
  local o=list:get(i)
  if o~=z then
   local okD,dd=pcall(function() if o:isDead() or math.abs(o:getZ()-zz)>=1 then return nil end;local dx,dy=o:getX()-zx,o:getY()-zy;return dx*dx+dy*dy end)
   if okD and dd and dd<=R2 and (not bd or dd<bd) and realZombie(o) then best,bd=o,dd end
  end
 end
 if best then m.th=best;m.thD=math.sqrt(bd) end
 return m.th,m.thD
end
function H.HurtZombie(z,spec,o,kind)
 local r=H.ZDMG[kind] or H.ZDMG.melee;local dmg=r[1]+rnd(1001)/1000*(r[2]-r[1])
 pcall(function() o:setAttackedBy(z) end)   -- a person's kill: nobody's kill XP
 pcall(function() local h=(tonumber(o:getHealth()) or 0)-dmg;if h<=0 then o:Kill(z) else o:setHealth(h) end end)
 if kind=='melee' then pcall(function() H.Sound(z,instanceItem(spec.w):getZombieHitSound()) end) end
 H.stats.zhits=(H.stats.zhits or 0)+1
end
function H.HitZombie(z,spec,o,kind)
 if mpClient() then
  local okZ,zid=pcall(function() return z:getOnlineID() end);local okO,oid=pcall(function() return o:getOnlineID() end)
  local me=getSpecificPlayer and getSpecificPlayer(0)
  if okZ and okO and me and sendClientCommand then pcall(sendClientCommand,me,H.MODULE,'Defend',{z=zid,t=oid,k=kind}) end
  return
 end
 H.HurtZombie(z,spec,o,kind)
end
-- returns a state when the person deals with a zombie now, else nil
function H.Defend(z,spec,m,t,p,d,gun,seesP)
 local th,thd=H.Threat(z,m,t);if not th then m.zsaw=nil;return nil end
 -- only a zombie that goes for this person (its target), or one in the way while the person is stuck
 local attacks=B(function() return th:getTarget()==z end)
 if not attacks and not (thd<=1.1 and m.stuck) then m.zsaw=nil;return nil end
 if gun then
  if thd>4 or (p and seesP) then return nil end
  if m.moving then H.Stop(z);m.moving=false end
  H.Face(z,th);var(z,'PRPGEAim',true)
  if not m.zsaw then m.zsaw=true;m.shot=math.max(m.shot,t+600) end
  if t>=m.shot then
   m.shot=t+1400+rnd(1000)
   H.Bump(z,spec.arms=='rifle' and 'PRPGEShootR' or 'PRPGEShootH');H.Sound(z,spec.s);H.Noise(z);H.stats.shots=H.stats.shots+1
   if rnd(100)<65 then H.HitZombie(z,spec,th,'gun') end
  end
  return 'defend'
 end
 if thd>1.7 or (p and d<=H.REACH) then return nil end
 if m.moving then H.Stop(z);m.moving=false end
 H.Face(z,th);var(z,'PRPGEAim',true)
 if t>=m.swing then m.swing=t+H.SWING_GAP;m.zblow=t+H.SWING_HIT;m.zvictim=th;H.Bump(z,spec.two and 'PRPGESwing2' or 'PRPGESwing1');H.stats.swings=H.stats.swings+1 end
 return 'defend'
end
-- a way in the body did not get through on its own (a climb or a door path that failed): put on the inside square
function H.Through(z,e)
 H.Stop(z)
 pcall(function() z:setX(e.ix);z:setY(e.iy);z:setLastX(e.ix);z:setLastY(e.iy);z:setNextX(e.ix);z:setNextY(e.iy) end)
 local sq=sqAt(math.floor(e.ix),math.floor(e.iy),e.z or 0);if sq then pcall(function() z:setCurrent(sq) end) end
 pcall(function() z:setMovingSquareNow() end)
 H.stats.through=(H.stats.through or 0)+1
end
-- the walking speed: a person walks (a slow shambler's speed); a melee one jogs only for the last few tiles
function H.Pace(z,m,pace)
 var(z,'PRPGEPace',pace)
 if m.speed==pace then return end
 m.speed=pace
 pcall(function() if pace=='run' then z:doFastShambler() else z:doShambler() end end)
end
-- a raid gives its people their survivor: they go after that one first
function H.Think(z,spec,t,want)
 local m=H.mind[z];if not m then m={shot=0,swing=0,path=0};H.mind[z]=m end
 H.Settle(z)
 local okS,st=pcall(function() return z:getActionStateName() end)
 if (m.climbUntil and t<m.climbUntil) or (okS and type(st)=='string' and st:find('climb',1,true)) then
  if not (m.climbUntil and t<m.climbUntil) then m.climbUntil=nil end
  return 'climbing'
 end
 -- standing still (a path that ended short of a door): H.BreakIn acts from where it stands
 local zx,zy=z:getX(),z:getY()
 if not m.px or math.abs(zx-m.px)+math.abs(zy-m.py)>.25 then m.px,m.py,m.still=zx,zy,t end
 m.stuck=t-(m.still or t)>=H.STUCK_MS
 if m.zblow and t>=m.zblow then local v=m.zvictim;m.zblow=nil;m.zvictim=nil
  if v then local ok,dd=pcall(function() return not v:isDead() and math.sqrt((v:getX()-zx)^2+(v:getY()-zy)^2) end);if ok and dd and dd<=H.REACH+.5 then H.HitZombie(z,spec,v,'melee') end end
 end
 local p,d=nil,nil
 if want then local ok,alive=pcall(function() return not want:isDead() end);if ok and alive then p=want;local dx,dy=p:getX()-zx,p:getY()-zy;d=math.sqrt(dx*dx+dy*dy) end end
 if not p then p,d=H.Target(z) end
 local gun=spec.arms=='handgun' or spec.arms=='rifle'
 local sees=false
 if p and gun and d<=H.GUN_RANGE then sees=d<=3;if not sees then pcall(function() sees=z:CanSee(p) end) end end
 local dz=H.Defend(z,spec,m,t,p,d,gun,sees);if dz then return dz end
 if not p then if m.moving then H.Stop(z);m.moving=false end;var(z,'PRPGEAim',false);m.sawAt=nil;return 'idle' end
 local outside=H.Indoors(p) and not H.Indoors(z)
 if gun then
  if sees then
   if m.moving then H.Stop(z);m.moving=false end
   H.Face(z,p);var(z,'PRPGEAim',true)
   if not m.sawAt then m.sawAt=t;m.shot=math.max(m.shot,t+H.FIRST_SHOT[1]+rnd(H.FIRST_SHOT[2]-H.FIRST_SHOT[1])) end
   if t>=m.shot then m.shot=t+H.SHOT_GAP[1]+rnd(H.SHOT_GAP[2]-H.SHOT_GAP[1]);H.Fire(z,spec,p,d) end
   return 'aim'
  end
  m.sawAt=nil
  var(z,'PRPGEAim',false);H.Pace(z,m,(d>H.JOG_FROM and not outside) and 'run' or 'walk')
 else
  if d<=H.REACH then
   if m.moving then H.Stop(z);m.moving=false end
   H.Face(z,p);var(z,'PRPGEAim',true)
   if t>=m.swing then m.swing=t+H.SWING_GAP;m.blow=t+H.SWING_HIT;m.victim=p;H.Bump(z,spec.two and 'PRPGESwing2' or 'PRPGESwing1');H.stats.swings=H.stats.swings+1 end
   if m.blow and t>=m.blow then m.blow=nil;H.Strike(z,spec,m.victim) end
   return 'swing'
  end
  var(z,'PRPGEAim',false);H.Pace(z,m,((d<=H.RUN_AT or d>H.JOG_FROM) and not outside) and 'run' or 'walk')
 end
 if m.blow and t>=m.blow then m.blow=nil end
 if outside then local r=H.BreakIn(z,spec,p,m,t);if r then return r end else m.entry=nil end
 -- the assault: closer = a fresh path more often (the survivor moves; they follow room to room)
 local gap=d<=15 and H.CLOSE_PATH or H.PATH_GAP
 if t-m.path>=gap or (m.stuck and t-m.path>=600) then m.path=t;m.moving=H.PathTo(z,p:getX(),p:getY(),p:getZ()) end
 return 'move'
end
local function sneaking(p) local ok,v=pcall(function() return p:isSneaking() end);return ok and v==true end
local function running(p) local ok,v=pcall(function() return p:isRunning() or p:isSprinting() end);return ok and v==true end
local function chance(d,p)
 local D=PRPGE_RaidData or (function() local ok,R=pcall(require,'PRPGE_RaidData');return ok and R or nil end)()
 if D and D.HitChance then return D.HitChance(d,sneaking(p),running(p)) end
 return .3
end
function H.Fire(z,spec,p,d)
 H.Bump(z,spec.arms=='rifle' and 'PRPGEShootR' or 'PRPGEShootH');H.Sound(z,spec.s);H.Noise(z)
 H.stats.shots=H.stats.shots+1
 local hit=ZombRand(1000)/1000<chance(d,p)
 if mpClient() then H.Send('Shot',z,p,hit);return hit end
 if hit then H.Wound(p,spec,'gun');H.Hurt(p,'gun') end
 return hit
end
function H.Strike(z,spec,p)
 if not p then return false end
 local ok,d=pcall(function() local dx,dy=p:getX()-z:getX(),p:getY()-z:getY();return math.sqrt(dx*dx+dy*dy) end)
 if not ok or d>H.REACH+.35 then return false end
 pcall(function() H.Sound(z,instanceItem(spec.w):getZombieHitSound()) end)   -- the weapon's own hit sound
 if mpClient() then H.Send('Swing',z,p,true);return true end
 H.Wound(p,spec,'melee');H.Hurt(p,'melee')
 return true
end
----------------------------------------------------------------------------
-- Multiplayer: the owner asks, the server decides and tells everyone.
----------------------------------------------------------------------------
function H.Send(cmd,z,p,hit)
 local okZ,zid=pcall(function() return z:getOnlineID() end);local okP,pid=pcall(function() return p:getOnlineID() end)
 if not okZ or not okP or not sendClientCommand then return end
 local me=getSpecificPlayer and getSpecificPlayer(0);if not me then return end
 pcall(sendClientCommand,me,H.MODULE,cmd,{z=zid,p=pid,hit=hit==true})
end
-- the server: a person by network id (PRPGE_RaidServer knows its own), a survivor by network id
H.SERVER_FIND=nil   -- function(id) -> zombie, set by PRPGE_RaidServer
local function playerById(id)
 local ok,list=pcall(getOnlinePlayers);if not ok or not list then return nil end
 for i=0,list:size()-1 do local q=list:get(i);local okI,v=pcall(function() return q:getOnlineID() end);if okI and v==id then return q end end
end
H.lastServer=setmetatable({},{__mode='k'})
H.blowsSrv=setmetatable({},{__mode='k'})
function H.OnBreach(sender,args)
 local z=H.SERVER_FIND and H.SERVER_FIND(tonumber(args.z));if not z or not H.Spec(z) then return end
 local x,y,zz=tonumber(args.x),tonumber(args.y),tonumber(args.zz) or 0;if not x or not y then return end
 local okD,d=pcall(function() return math.sqrt((x+.5-z:getX())^2+(y+.5-z:getY())^2) end)
 if not okD or d>3 then return end   -- it must stand at it
 local k=args.k;if k~='open' and k~='hit' and k~='smash' and k~='break' then return end
 if k=='break' then H.blowsSrv[z]=(H.blowsSrv[z] or 0);if H.blowsSrv[z]<H.BASH_MAX-2 then k='hit' end end
 local t=now();if t-(H.lastServer[z] or 0)<H.SERVER_GAP then return end;H.lastServer[z]=t
 local sq=sqAt(x,y,zz);if not sq then return end
 local ok,objs=pcall(function() return sq:getObjects() end);if not ok or not objs then return end
 for i=0,objs:size()-1 do
  local o=objs:get(i);local kind=H.KindOf(o)
  if kind and kind==args.kind and not B(function() return o:isBarricaded() end) then
   if k=='open' and locked(o,kind) then return end
   if k=='smash' and kind~='window' then return end
   if (k=='hit' or k=='break') and kind~='door' then return end
   if k=='hit' then H.blowsSrv[z]=(H.blowsSrv[z] or 0)+1 end
   H.Apply(z,o,kind,k);return
  end
 end
end
function H.OnDefend(sender,args)
 local z=H.SERVER_FIND and H.SERVER_FIND(tonumber(args.z));if not z then return end
 local spec=H.Spec(z);if not spec then return end
 local tid=tonumber(args.t);if not tid then return end
 local okL,list=pcall(function() return getCell():getZombieList() end);if not okL or not list then return end
 local o=nil
 for i=0,list:size()-1 do local q=list:get(i);local ok,v=pcall(function() return q:getOnlineID() end);if ok and v==tid then o=q;break end end
 if not o or o==z or not realZombie(o) then return end
 local kind=args.k=='gun' and 'gun' or 'melee'
 local okD,d=pcall(function() return math.sqrt((o:getX()-z:getX())^2+(o:getY()-z:getY())^2) end)
 if not okD or d>(kind=='gun' and 8 or H.REACH+1) then return end
 local t=now();if t-(H.lastServer[z] or 0)<H.SERVER_GAP then return end;H.lastServer[z]=t
 H.HurtZombie(z,spec,o,kind)
end
function H.OnClient(module,command,sender,args)
 if module==H.MODULE and type(args)=='table' and command=='Breach' then H.OnBreach(sender,args);return end
 if module==H.MODULE and type(args)=='table' and command=='Defend' then H.OnDefend(sender,args);return end
 if module~=H.MODULE or type(args)~='table' or (command~='Shot' and command~='Swing') then return end
 local z=H.SERVER_FIND and H.SERVER_FIND(tonumber(args.z));local p=playerById(tonumber(args.p))
 if not z or not p then return end
 local spec=H.Spec(z);if not spec then return end
 local t=now();if t-(H.lastServer[z] or 0)<H.SERVER_GAP then return end;H.lastServer[z]=t
 local ok,d=pcall(function() local dx,dy=p:getX()-z:getX(),p:getY()-z:getY();return math.sqrt(dx*dx+dy*dy) end)
 if not ok then return end
 local gun=command=='Shot'
 if (gun and d>H.SERVER_RANGE) or (not gun and d>H.REACH+1) then return end
 if args.hit then
  H.Wound(p,spec,gun and 'gun' or 'melee')
  if sendDamage then pcall(sendDamage,p) end
  pcall(sendServerCommand,p,H.MODULE,'Hurt',{k=gun and 'gun' or 'melee'})
 end
 -- everyone else sees and hears it
 local okL,list=pcall(getOnlinePlayers)   -- (2026-11-05) only those near enough to see or hear it
 local okZ,zx,zy=pcall(function() return z:getX(),z:getY() end)
 if okL and list and okZ and zx then for i=0,list:size()-1 do local q=list:get(i)
  if q~=sender then local okQ,qx,qy=pcall(function() return q:getX(),q:getY() end)
   if okQ and qx and (qx-zx)*(qx-zx)+(qy-zy)*(qy-zy)<=H.FX_NEAR*H.FX_NEAR then pcall(sendServerCommand,q,H.MODULE,'Fx',{z=tonumber(args.z),k=command}) end end end end
end
-- a client: the server's list of people, a move another game made, a wound on this survivor
function H.OnServer(module,command,args)
 if module~=H.MODULE or type(args)~='table' then return end
 if command=='Humans' then
  local keep={}
  for _,x in ipairs(args.list or {}) do local id=tonumber(x.i);if id and id>=0 then keep[id]={arms=x.a,w=x.w,s=x.s,two=x.two} end end
  H.byId=keep;H.found=nil
 elseif command=='Fx' then
  for _,e in ipairs(H.Near()) do
   local ok,id=pcall(function() return e.z:getOnlineID() end)
   if ok and id==args.z then
    if args.k=='Shot' then H.Bump(e.z,e.spec.arms=='rifle' and 'PRPGEShootR' or 'PRPGEShootH');H.Sound(e.z,e.spec.s)
    else H.Bump(e.z,e.spec.two and 'PRPGESwing2' or 'PRPGESwing1') end
   end
  end
 elseif command=='Hurt' then local p=getSpecificPlayer and getSpecificPlayer(0);if p then H.Hurt(p,args.k) end end
end
----------------------------------------------------------------------------
-- Every few frames on every game that draws or runs people.
----------------------------------------------------------------------------
-- the people near: single player / server from the raids' own list, a client by the server's ids
H.SOURCE=nil   -- function() -> {{z=zombie,spec=spec,want=player}} (PRPGE_RaidServer, single player)
local function alive(z) local ok,v=pcall(function() return not z:isDead() and z:getCurrentSquare()~=nil end);return ok and v==true end
H.FX_NEAR=120
local NONE={}   -- (2026-11-05) the empty answer is one table, not a new one every tick
function H.Near()
 if H.SOURCE and not mpClient() then local ok,l=pcall(H.SOURCE);if ok and type(l)=='table' then return l end;return NONE end
 local any=false;for _ in pairs(H.byId) do any=true;break end
 if not any then return NONE end
 local t=now()
 if not H.found or t-(H.foundAt or 0)>=2000 then
  H.foundAt=t;H.found={}
  local ok,list=pcall(function() return getCell():getZombieList() end)
  if ok and list then
   for i=0,list:size()-1 do
    local z=list:get(i);local okI,id=pcall(function() return z:getOnlineID() end)
    if okI and id and H.byId[id] and alive(z) then H.found[#H.found+1]={z=z,spec=H.byId[id]} end
   end
  end
 end
 return H.found
end
local function owned(z)
 if single() then return true end
 if mpServer() then return false end
 local ok,remote=pcall(function() return z:isRemoteZombie() end)
 return ok and remote==false
end
-- every tick: no zombie move survives to its hit frame (cheap: a state name read per person)
function H.Calm()
 if mpServer() and not single() then return end
 local list=H.Near();if #list==0 then return end
 for _,e in ipairs(list) do if owned(e.z) and alive(e.z) then H.Settle(e.z) end end
end
function H.Tick()
 if mpServer() and not single() then return end   -- a dedicated server: no look, no brain (the owners run them)
 local list=H.Near();if #list==0 then return end
 local t=now()
 for _,e in ipairs(list) do
  if alive(e.z) then
   H.Look(e.z,e.spec)
   if owned(e.z) then pcall(H.Think,e.z,e.spec,t,e.want) end
  end
 end
end
if Events then
 local okT,Tick=pcall(require,'PRPGE_Tick')
 if okT and type(Tick)=='table' and Tick.Add then Tick.Add(function() local ok,err=pcall(H.Tick);if not ok and not H.err then H.err=true;print('[Survivor PDA] people: '..tostring(err)) end end,3,'People')
  Tick.Add(function() pcall(H.Calm) end,1,'PeopleCalm') end
 if Events.OnClientCommand then Events.OnClientCommand.Add(function(module,command,p,args) if isClient and isClient() then return end;H.OnClient(module,command,p,args) end) end
 if Events.OnServerCommand then Events.OnServerCommand.Add(H.OnServer) end
end
PRPGE_Human=H
return H
