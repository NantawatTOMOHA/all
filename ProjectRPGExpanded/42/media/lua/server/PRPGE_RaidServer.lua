-- Survivor PDA 1.0.12 (user): BANDIT ATTACKS, decided on the server (single player: here too). See shared/PRPGE_RaidData.
-- A raid belongs to one survivor (by username, world ModData PRPGE_Raids): 'pending' until its time (a threat mission's
-- answer schedules it with a chance, or the admin panel sends it now), then 'active': a warning mail from the gang, the
-- first wave spawned out of sight near buildings, walking at the survivor (melee bandits rush in at the end), the next
-- wave 45-90 real s after one is down; all waves down = 'beaten' mail, 3 in-game hours or the survivor far away = the
-- bandits leave unseen ('fled' mail), the survivor dead = over. The bandits are Survivor PDA's own people
-- (shared/PRPGE_Human.lua: human look, own brain, fire and swings; the game that runs a body moves it).
if isClient and isClient() then return {} end
if not PRPGE_Wrap then pcall(require,'00_PRPGE_0Builtins') end
local D=require 'PRPGE_RaidData'
local H=require 'PRPGE_Human'
local R={MODULE='PRPGERaid',STORE='PRPGE_Raids',live={},stats={spawned=0}}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function user(p) return p and p.getUsername and tostring(p:getUsername() or '') or '' end
local function ms() return getTimestampMs and getTimestampMs() or 0 end
local function hours() local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end);return ok and tonumber(h) or 0 end
local function rnd(n) if n<=1 then return 0 end;return ZombRand(n) end
local function between(a) return a[1]+rnd(a[2]-a[1]+1) end
local function cfg(k,dv) local ok,v=pcall(function() return require('PRPGE_Settings').Get(k) end);if ok and v~=nil then return v end;return dv end
function R.Data()
 local d=ModData and ModData.getOrCreate and ModData.getOrCreate(R.STORE) or R._mem
 if not d then R._mem={};d=R._mem end
 d.users=d.users or {};d.next=tonumber(d.next) or 1;d.done=d.done or {}
 return d
end
function R.Online()
 local set={}
 if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then set[user(p)]=p end;return set end
 local ok,list=pcall(getOnlinePlayers)
 if ok and list then for i=0,list:size()-1 do local o=list:get(i);local u=user(o);if u~='' then set[u]=o end end end
 return set
end
function R.Stage()
 local ok,F=pcall(require,'PRPGE_DangerForce');if ok and type(F)=='table' and F.stage then local ok2,s=pcall(F.stage);s=ok2 and tonumber(s) or 0;if s>0 then return math.min(5,s) end end
 return 1
end
local function night() local ok,h=pcall(function() return getGameTime():getHour() end);h=ok and tonumber(h) or 12;return h>=20 or h<5 end
local function mail(u,fields)
 local okM,Mail=pcall(require,'PRPGE_MailServer');if not okM or type(Mail)~='table' or not Mail.SystemMail then return end
 fields.sys='Raid';fields.fn='SURVIVOR.NET';pcall(Mail.SystemMail,u,fields)
end
local function tell(p,cmd,args) if not p then return end
 if single() then if triggerEvent then pcall(triggerEvent,'OnServerCommand',R.MODULE,cmd,args) end
 elseif sendServerCommand then pcall(sendServerCommand,p,R.MODULE,cmd,args) end
end
----------------------------------------------------------------------------
-- Scheduling.
----------------------------------------------------------------------------
-- opts: n (1-5 a wave), arms, waves (1-5), delay {a,b} in-game hours (nil = now), night, forced, st (the mission)
function R.Schedule(u,gang,opts)
 if type(u)~='string' or u=='' or not D.GANGS[gang] then return nil end
 opts=opts or {}
 local d=R.Data();local old=d.users[u]
 if old and not opts.forced then   -- one at a time: a mission's gang waits until the raid under way is over (user: no
  d.wait=d.wait or {}                -- bandits came after a raid - the angry answer was dropped while one ran)
  d.wait[u]={gang=gang,opts=opts}
  return d.wait[u]
 end   -- the admin panel's replaces it
 if old then R.Stop(u,true) end
 local g=D.GANGS[gang];local id=d.next;d.next=d.next+1
 local due=hours()+(opts.delay and between(opts.delay) or 0)
 if not opts.forced then due=math.max(due,R.FreeAt(u)) end   -- (user: days must pass between raids)
 local r={id=id,g=gang,n=D.Clamp(opts.n or 3,1,D.MAX_N),arms=opts.arms or g.arms,waves=D.Clamp(opts.waves or 1,1,D.MAX_WAVES),wave=0,
  due=due,state='pending',night=opts.night==true and not opts.forced,forced=opts.forced==true or nil,st=opts.st}
 if r.arms~='melee' and r.arms~='firearm' and r.arms~='mixed' then r.arms=g.arms end
 d.users[u]=r
 return r
end
-- the days between attacks (user): the in-game hour from which this survivor may be attacked again
function R.Cooldown() return math.max(0,tonumber(cfg('BanditRaidCooldownDays',D.COOLDOWN_DAYS)) or D.COOLDOWN_DAYS) end
function R.FreeAt(u) local d=R.Data();local l=d.last and d.last[u];if not l then return 0 end;return l+R.Cooldown()*24 end
-- a raid without a reason (user: very low chance; usually there is a reason): once an in-game day for every survivor
-- online, after the first week, never while a raid is planned, under way or waiting, never in the days between attacks
function R.RandomPct() return math.max(0,tonumber(cfg('BanditRandomRaidChancePercent',D.RANDOM_PCT)) or D.RANDOM_PCT) end
function R.Random(u,p)
 local d=R.Data();d.roll=d.roll or {}
 local now=hours();local day=math.floor(now/24)
 if d.roll[u]==day then return false end
 d.roll[u]=day
 if cfg('BanditRaidsEnabled',true)==false or day<D.RANDOM_FROM_DAY then return false end
 if d.users[u] or (d.wait and d.wait[u]) or now<R.FreeAt(u) then return false end
 local ok,dead=pcall(function() return p:isDead() end);if not ok or dead then return false end
 -- (2026-11-05 MP review) one raid without a reason a day for the WHOLE server: every survivor rolls on their own,
 -- so on a full server two could be hit the same day - never more than one
 if d.randomDay==day then return false end
 local pct=R.RandomPct();if pct<=0 or rnd(10000)>=pct*100 then return false end
 local st=R.Stage()
 local r=R.Schedule(u,'raiders',{n=between(D.RANDOM_N)+(st>=4 and 1 or 0),waves=1,delay=D.RANDOM_DELAY,night=true,random=true})
 if r then r.random=true;d.randomDay=day;R.stats.random=(R.stats.random or 0)+1 end
 return r~=nil
end
-- a threat mission reached the answer that sends a gang (StoryServer hook 'raid')
function R.StoryHook(u,m,step)
 local h=D.HOOKS[tostring(m.st)..':'..tostring(step)];if not h then return end
 if cfg('BanditRaidsEnabled',true)==false then return end
 local chance=math.min(1,h.chance*math.max(0,tonumber(cfg('BanditRaidChancePercent',100)) or 100)/100)
 if (rnd(10000)/10000)>=chance then return end
 local st=R.Stage()
 local n=between(h.n)+(st>=5 and 1 or 0)
 local r=R.Schedule(u,h.gang,{n=n,waves=st>=4 and 2 or 1,delay=h.delay,night=h.night,st=m.st})
 if r and h.redirect then m.redir=h.redirect end
 return r
end
----------------------------------------------------------------------------
-- Spawning: out of sight, outdoors near a building, away from every survivor, never in a safehouse or a walled yard.
----------------------------------------------------------------------------
local function pop() local ok,P=pcall(require,'PRPGE_DangerPopulation');return ok and type(P)=='table' and P or nil end
local function sqAt(x,y) local ok,s=pcall(function() return getCell():getGridSquare(x,y,0) end);return ok and s or nil end
local function nearBuilding(x,y)
 for dx=-6,6,3 do for dy=-6,6,3 do
  local s=sqAt(x+dx,y+dy);if s then local ok,b=pcall(function() return s:getBuilding() end);if ok and b then return true end end
 end end
 return false
end
function R.Spot(p,players)
 local P=pop();local px,py=p:getX(),p:getY();local fx,fy=math.floor(px),math.floor(py)
 local inBase=P and P.Enclosed and P.Enclosed(fx,fy,0,P.BASE) or false
 local best
 for _=1,40 do
  local a=rnd(36000)/36000*6.2831853;local rr=D.RING[1]+rnd(D.RING[2]-D.RING[1]+1)
  local x,y=math.floor(px+math.cos(a)*rr),math.floor(py+math.sin(a)*rr)
  local far=true
  for _,q in ipairs(players) do local dx,dy=x-q:getX(),y-q:getY();if dx*dx+dy*dy<D.MIN_ANY*D.MIN_ANY then far=false end end
  local s=far and sqAt(x,y)
  if s then
   local ok,good=pcall(function()
    if not s:isFree(false) or not s:isOutside() then return false end
    if P and P.Seen and P.Seen(s) then return false end
    if P and P.Safehouse and P.Safehouse(s) then return false end
    if P and P.Enclosed and P.Enclosed(x,y,0) then return false end
    if inBase and P and P.WallBetween and not P.WallBetween(fx,fy,x,y) then return false end
    return true
   end)
   if ok and good then
    if nearBuilding(x,y) then return x,y end
    best=best or {x,y}
   end
  end
 end
 if best then return best[1],best[2] end
end
local function give(z,list) local inv=z:getInventory();for _,t in ipairs(list) do pcall(function() inv:AddItem(t) end) end end
-- the women's outfits the game has (getAllOutfits(true)), read once
R.fem=nil
function R.FemaleChance(outfit)
 if not R.fem then
  R.fem={}
  pcall(function() local l=getAllOutfits(true);for i=0,l:size()-1 do R.fem[tostring(l:get(i))]=true end end)
 end
 return R.fem[outfit] and D.FEMALE or 0
end
function R.SpawnWave(u,r,p)
 local live=R.live[r.id];if not live then live={id=r.id,u=u,zs={},t0=ms(),h0=hours(),killed=0};R.live[r.id]=live end
 local players={};for _,q in pairs(R.Online()) do players[#players+1]=q end
 local x,y=R.Spot(p,players);if not x then return 0 end
 r.wave=r.wave+1;live.gapAt=nil
 local g=D.GANGS[r.g];local arms=D.Arms(r.arms,r.n,rnd)
 -- health of a living person (user: not too strong, we must be able to defend ourselves): the game's zombie health,
 -- a little more at a high danger stage, x the strength setting
 local mult=D.HealthMult(R.Stage(),cfg('BanditRaidStrengthPercent',100))
 local made={}
 for i=1,r.n do
  local outfit=D.Outfit(r.g,arms[i],rnd)
  -- a woman only in an outfit the game has for women (a male-only outfit on a female body = no clothes at all)
  local ok,list=pcall(addZombiesInOutfit,x+rnd(5)-2,y+rnd(5)-2,0,1,outfit,R.FemaleChance(outfit))   -- its gang's look for what it carries
  local z=ok and list and list:size()>0 and list:get(0) or nil
  if z then
   local a=arms[i]
   R.key=(R.key or 0)+1   -- one key per body: a reused object never passes for it
   local md=z:getModData();md[D.TAG]={r=r.id,g=r.g,a=a,w=r.wave,k=R.key}
   pcall(function() z:setHealth(math.max(1,z:getHealth())*mult) end)
   local spec
   if a=='g' then local gun=D.PickGun(rnd);give(z,{gun.w});md[D.TAG].s=gun.snd
    if rnd(100)<D.AMMO_CHANCE then local n=between(D.AMMO_N);local ok=pcall(function() z:getInventory():AddItems(gun.ammo,n) end);if not ok then for _=1,n do give(z,{gun.ammo}) end end end
    spec={arms=H.HANDGUNS[gun.w] and 'handgun' or 'rifle',w=gun.w,s=gun.snd,two=not H.HANDGUNS[gun.w]}
   else local w=D.MELEE[1+rnd(#D.MELEE)];give(z,{w});spec={arms='melee',w=w,two=D.TWO_HANDED[w]==true} end
   give(z,{D.LOOT[1+rnd(#D.LOOT)]})
   H.Make(z,spec)   -- one of our own people: human look, own brain (shared/PRPGE_Human.lua)
   R.Strip(z,spec)  -- nothing the outfit brought: only its own weapon
   live.zs[#live.zs+1]={z=z,a=a,s=md[D.TAG].s,w=r.wave,spec=spec,k=R.key}
   made[#made+1]=z
  end
 end
 R.stats.spawned=R.stats.spawned+#made
 R.Send(p,r,live)
 tell(p,'Note',{k='wave',w=r.wave,n=r.waves,g=r.g})
 return #made
end
-- what the survivor's game needs: the bandits' network ids (a multiplayer client finds them by those), their weapons
function R.Send(p,r,live)
 local list={}
 for _,e in ipairs(live.zs) do local id=-1;pcall(function() id=e.z:getOnlineID() end);list[#list+1]={i=id,a=e.a,s=e.s} end
 live.sentAt=ms()
 tell(p,'Raid',{id=r.id,g=r.g,list=list,wave=r.wave,waves=r.waves})
 R.People()
end
-- the game REUSES zombie objects (IsoZombie.resetForReuse): a dead bandit's object can come back as another zombie
-- elsewhere, alive - the raid saw a bandit still standing and the next wave never came (2026-11-04 report). A bandit is
-- gone once its death was seen (R.OnDead), it is dead or off the map, or its object no longer carries this raid's tag.
local function gone(e,id)
 if e.dead then return true end
 local ok,v=pcall(function()
  if e.z:isDead() or e.z:getCurrentSquare()==nil then return true end
  local t=e.z:getModData()[D.TAG];return type(t)~='table' or (id and t.r~=id) or (e.k and t.k~=e.k)
 end)
 return not ok or v==true
end
R.gone=gone
-- every game learns who is one of our people (multiplayer: by network id; the server's mod data is not sent)
function R.PeopleList()
 local list={}
 for _,live in pairs(R.live) do for _,e in ipairs(live.zs) do
  local ok,dead=pcall(function() return e.z:isDead() end)
  if e.spec and not (ok and dead) and not gone(e,live.id) then local id=-1;pcall(function() id=e.z:getOnlineID() end);if id>=0 then list[#list+1]={i=id,a=e.spec.arms,w=e.spec.w,s=e.spec.s,two=e.spec.two} end end
 end end
 return list
end
-- (2026-11-05 MP review) only to the survivors near a raid (R.NEAR tiles of a bandit): far away the bodies are not
-- loaded and the list only made their games scan zombies; one empty list clears a game that had one
R.NEAR=180
R.sentTo={}
function R.People()
 if single() or not sendServerCommand then return end
 R.peopleAt=ms()
 local list=R.PeopleList();local args={list=list};local none={list={}}
 local spots={}
 for _,live in pairs(R.live) do for _,e in ipairs(live.zs) do if not gone(e,live.id) then
  local ok,x,y=pcall(function() return e.z:getX(),e.z:getY() end);if ok and x then spots[#spots+1]={x,y} end end end end
 local ok,l=pcall(getOnlinePlayers);if not ok or not l then return end
 local n2=R.NEAR*R.NEAR
 for i=0,l:size()-1 do
  local q=l:get(i);local u=user(q);local near=false
  if #list>0 then local okP,qx,qy=pcall(function() return q:getX(),q:getY() end)
   if okP and qx then for _,sp in ipairs(spots) do local dx,dy=qx-sp[1],qy-sp[2];if dx*dx+dy*dy<=n2 then near=true;break end end end end
  if near then pcall(sendServerCommand,q,H.MODULE,'Humans',args);R.sentTo[u]=true
  elseif R.sentTo[u] then pcall(sendServerCommand,q,H.MODULE,'Humans',none);R.sentTo[u]=nil end
 end
end
-- single player: the people and the survivor each one goes after; a server: a person by network id
local NONE={}
H.SOURCE=function()
 local any=false;for _ in pairs(R.live) do any=true;break end   -- (never next(): Kahlua's can miss a filled table)
 if not any then return NONE end   -- no raid: nothing to look at (this runs every tick)
 local out={};local on=R.Online()
 for _,live in pairs(R.live) do local want=on[live.u]
  for _,e in ipairs(live.zs) do if e.spec and not gone(e,live.id) then out[#out+1]={z=e.z,spec=e.spec,want=want} end end
 end
 return out
end
H.SERVER_FIND=function(id)
 if not id then return nil end
 for _,live in pairs(R.live) do for _,e in ipairs(live.zs) do
  local ok,v=pcall(function() return e.z:getOnlineID() end);if ok and v==id and not gone(e,live.id) then return e.z end
 end end
end
----------------------------------------------------------------------------
-- Ending.
----------------------------------------------------------------------------
local function seen(z)
 local P=pop();local ok,v=pcall(function() return P and P.Seen and P.Seen(z:getCurrentSquare()) end);return ok and v==true
end
-- the bandits still standing leave (removed while nobody sees them; seen ones stay as they are)
function R.Clean(live,force)
 for _,e in ipairs(live and live.zs or {}) do
  if not gone(e,live.id) and (force or not seen(e.z)) then pcall(function() e.z:removeFromWorld() end);pcall(function() e.z:removeFromSquare() end) end
 end
end
function R.Finish(u,r,how,silent)
 local d=R.Data();local live=R.live[r.id]
 if how~='beaten' then R.Clean(live,how=='off') end
 R.live[r.id]=nil;d.users[u]=nil
 if how~='off' then d.last=d.last or {};d.last[u]=hours() end
 local w=d.wait and d.wait[u]
 if w then d.wait[u]=nil;local o=w.opts or {};if not o.delay or o.delay[2]<1 then o.delay={1,3} end;R.Schedule(u,w.gang,o) end
 d.done[#d.done+1]={g=r.g,how=how,h=hours()};while #d.done>20 do table.remove(d.done,1) end
 if not silent then
  local f={k=how,g=r.g,n=live and live.killed or 0}
  if how=='beaten' then d.later=d.later or {};d.later[#d.later+1]={u=u,f=f,at=ms()+D.LATE_MAIL_MS}   -- (user: not at once)
  else mail(u,f) end
 end
 local p=R.Online()[u];tell(p,'End',{id=r.id,how=how})
 R.People()   -- the games that had this raid's list forget it
end
function R.Stop(u,silent)
 local r=R.Data().users[u];if not r then return false end
 R.Finish(u,r,'off',true);return true
end
----------------------------------------------------------------------------
-- The tick: start what is due, steer the bandits, waves, endings.
----------------------------------------------------------------------------
function R.Begin(u,r,p)
 r.state='active';r.t0=hours()
 mail(u,{k='warn',g=r.g,n=r.n*r.waves})
 if R.SpawnWave(u,r,p)==0 then r.state='pending';r.due=hours()+.25;r.wave=0;R.live[r.id]=nil end
end
function R.Step(u,r,p)
 local live=R.live[r.id]
 if not live then R.Finish(u,r,'fled',true);return end   -- (a reload: the bandits are not ours any more)
 local alive=0;local t=ms()
 for _,e in ipairs(live.zs) do
  if not gone(e,live.id) then alive=alive+1
  elseif not e.counted then e.counted=true;e.dead=true;e.diedAt=e.diedAt or t;live.killed=live.killed+1 end
  -- the dead object's tags come off a moment later (the body is made by then): a reused object is a plain zombie
  if e.dead and e.bx and not e.bodyDone and t-(e.diedAt or 0)>=1200 then e.bodyDone=true;R.StripBody(e) end
  if e.dead and not e.untagged and t-(e.diedAt or 0)>=2000 then e.untagged=true
   pcall(function() local md=e.z:getModData();local tg=md[D.TAG];if type(tg)=='table' and tg.k==e.k then md[D.TAG]=nil;md[H.TAG]=nil end end)
  end
 end
 if not single() and t-(R.peopleAt or 0)>4000 then R.People() end   -- a game that came near later learns them too
 if p and live.sentAt and t-live.sentAt>5000 then R.Send(p,r,live) end   -- network ids come a moment after the spawn
 if not p then
  live.lost=live.lost or t
  if t-live.lost>120000 then R.Finish(u,r,'fled',true) end
  return
 end
 live.lost=nil
 local ok,dead=pcall(function() return p:isDead() end)
 if ok and dead then R.Finish(u,r,'dead',true);return end
 if alive==0 then
  if r.wave<r.waves then
   if not live.gapAt then live.gapAt=t+between(D.GAP)*1000;tell(p,'Note',{k='gap',w=r.wave,n=r.waves,g=r.g}) end
   if t>=live.gapAt then R.SpawnWave(u,r,p) end
  else R.Finish(u,r,'beaten') end
  return
 end
 if hours()-(r.t0 or hours())>D.HOURS then R.Finish(u,r,'fled') end
end
function R.Tick()
 local d=R.Data();local on=R.Online();local now=hours()
 if d.later and #d.later>0 then
  local t=ms();local keep={}
  for _,x in ipairs(d.later) do if t>=(x.at or 0) then mail(x.u,x.f) else keep[#keep+1]=x end end
  d.later=keep
 end
 for u,p in pairs(on) do pcall(R.Random,u,p) end
 for u,r in pairs(d.users) do
  local p=on[u]
  if r.state=='pending' then
   if p and now>=r.due and (not r.night or night() or now>=r.due+12) then
    local ok,dead=pcall(function() return p:isDead() end)
    if not (ok and dead) then R.Begin(u,r,p) end
   end
  elseif r.state=='active' then R.Step(u,r,p) end
 end
end
-- a game loaded with an attack under way: its bandits are not known any more - it is over, quietly
-- a dead bandit keeps its weapon: the body gets it back when neither the body nor its square has it
function R.OnDead(z)
 if not z or not D.Is(z) then return end
 local spec=H.Spec(z)
 for _,live in pairs(R.live) do for _,e in ipairs(live.zs) do if e.z==z and not e.dead then
  e.dead=true;e.diedAt=ms();pcall(function() e.bx,e.by,e.bz=math.floor(z:getX()),math.floor(z:getY()),math.floor(z:getZ()) end)
 end end end
 if not spec or not spec.w then return end
 R.Strip(z,spec)
 local has=false
 pcall(function() has=z:getInventory():getFirstTypeRecurse(spec.w)~=nil end)
 if not has then pcall(function()
  local wo=z:getCurrentSquare():getWorldObjects()
  for i=0,wo:size()-1 do local it=wo:get(i):getItem();if it and it:getFullType()==spec.w then has=true end end
 end) end
 if not has then pcall(function() z:getInventory():AddItem(spec.w) end);R.stats.kept=(R.stats.kept or 0)+1 end
end
-- only what a bandit should carry (user: melee bandits never have firearms; armed ones only their own gun and its
-- rounds): the game's outfits bring weapons of their own (AttachedWeaponDefinitions: a rifle on a hunter's back, a
-- pistol in a bandit's holster...) and bodies get loot - every other firearm, magazine and round goes.
local function isGun(it) local ok,v=pcall(function() return instanceof(it,'HandWeapon') and it:isRanged() end);return ok and v==true end
local function isAmmo(it,ft)
 local ok,c=pcall(function() return it:getCategory() end)
 if ok and c=='Ammo' then return true end
 return ft:find('Bullets',1,true)~=nil or ft:find('Shells',1,true)~=nil or ft:find('Clip',1,true)~=nil
end
function R.CleanContainer(inv,spec)
 local n=0;if not inv then return 0 end
 local own=nil;if spec.arms~='melee' then for _,g in ipairs(D.GUNS) do if g.w==spec.w then own=g.ammo end end end
 local drop={}
 pcall(function()
  local items=inv:getItems()
  for i=0,items:size()-1 do
   local it=items:get(i);local ok,ft=pcall(function() return it:getFullType() end);ft=ok and ft or ''
   if (isGun(it) and (spec.arms=='melee' or ft~=spec.w)) or (isAmmo(it,ft) and ft~=own) then drop[#drop+1]=it end
  end
 end)
 for _,it in ipairs(drop) do if pcall(function() inv:Remove(it) end) then n=n+1 end end
 return n
end
function R.CleanAttached(att,spec)
 local n=0;if not att then return 0 end
 local drop={}
 pcall(function() for i=0,att:size()-1 do local it=att:getItemByIndex(i);local ok,ft=pcall(function() return it:getFullType() end);if isGun(it) and (spec.arms=='melee' or not ok or ft~=spec.w) then drop[#drop+1]=it end end end)
 for _,it in ipairs(drop) do if pcall(function() att:remove(it) end) then n=n+1 end end
 return n
end
function R.Strip(z,spec)
 local n=0
 pcall(function() z:clearAttachedItems() end)   -- the outfit's own weapons on the back / in holsters
 pcall(function() n=R.CleanContainer(z:getInventory(),spec) end)
 R.stats.stripped=(R.stats.stripped or 0)+n
 return n
end
function R.StripBody(e)
 local n=0
 pcall(function()
  local c=getCell()
  for dx=-1,1 do for dy=-1,1 do
   local sq=c:getGridSquare(e.bx+dx,e.by+dy,e.bz or 0)
   local list=sq and sq:getDeadBodys()
   if list then for i=0,list:size()-1 do
    local b=list:get(i);local md=b:getModData();local tg=md and md[D.TAG]
    if type(tg)=='table' and tg.k==e.k then
     n=n+R.CleanContainer(b:getContainer(),e.spec)
     pcall(function() n=n+R.CleanAttached(b:getAttachedItems(),e.spec) end)
    end
   end end
  end end
 end)
 R.stats.stripped=(R.stats.stripped or 0)+n
 return n
end
function R.Load() local d=R.Data();for u,r in pairs(d.users) do if r.state=='active' and not R.live[r.id] then d.users[u]=nil end end end
----------------------------------------------------------------------------
-- The admin panel (MISSIONS): one survivor only, never everyone.
----------------------------------------------------------------------------
R.ACTIONS={}
function R.ACTIONS.SendRaid(p,tp,args)
 if args.all then return 'RaidPickOne' end
 local gang=D.GANGS[args.gang] and args.gang or 'raiders'
 local arms=args.arms;if arms~='melee' and arms~='firearm' and arms~='mixed' then arms=D.GANGS[gang].arms end
 local r=R.Schedule(user(tp),gang,{n=args.n,arms=arms,waves=args.waves,forced=true})
 if not r then return 'AdminFailed' end
 return nil
end
function R.ACTIONS.EndRaid(p,tp,args)
 if args.all then return 'RaidPickOne' end
 if not R.Stop(user(tp)) then return 'RaidNone' end
 return nil
end
function R.ACTIONS.ForceMission(p,tp,args)
 if args.all then return 'RaidPickOne' end
 local st=tostring(args.st or '');local ok=false;for _,f in ipairs(D.FORCE) do if f.st==st then ok=true end end
 if not ok then return 'AdminFailed' end
 local okS,S=pcall(require,'PRPGE_StoryServer');if not okS or type(S)~='table' or not S.Start then return 'AdminFailed' end
 local u=user(tp);local b=S.Data().users[u]
 for _,m in ipairs(b and b.list or {}) do if m.st==st and m.state=='active' then return 'RaidStoryActive' end end
 local m=S.Start(u,st,nil)
 if not m then return 'MailOff' end
 return nil
end
do
 local okA,Admin=pcall(require,'PRPGE_AdminServer')
 if okA and type(Admin)=='table' and Admin.ACTIONS and not Admin._PRPGE_Raid then
  Admin._PRPGE_Raid=true
  for k,f in pairs(R.ACTIONS) do Admin.ACTIONS[k]=f end
 end
 local okS,S=pcall(require,'PRPGE_StoryServer')
 if okS and type(S)=='table' and S.HOOKS then S.HOOKS.raid=R.StoryHook end
end
if Events then
 local okT,Tick=pcall(require,'PRPGE_Tick')
 if okT and type(Tick)=='table' and Tick.Add then Tick.Add(function() if isClient and isClient() then return end;local ok,err=pcall(R.Tick);if not ok and not R.err then R.err=true;print('[Survivor PDA] bandits: '..tostring(err)) end end,30,'BanditRaids') end
 if Events.OnGameStart then Events.OnGameStart.Add(R.Load) end
 if Events.OnServerStarted then Events.OnServerStarted.Add(R.Load) end
 if Events.OnZombieDead then Events.OnZombieDead.Add(function(z) if isClient and isClient() then return end;pcall(R.OnDead,z) end) end
end
PRPGE_RaidServer=R
return R
