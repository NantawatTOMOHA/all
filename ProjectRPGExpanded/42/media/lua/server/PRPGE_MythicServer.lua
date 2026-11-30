-- Survivor PDA 1.0.12: the Mythic artifacts' effects the world decides (single player and the multiplayer server; the
-- game loads this file on multiplayer clients too, so it returns there). See shared/PRPGE_Mythic.lua for the list.
-- kills (once per real death, PRPGE_KillGuard): Midas money in the body, Harvester's extra drop-event rolls,
--   Bloodthirst health + endurance
-- every few ticks: the Phoenix (health), Chronos (fatigue, sleep), Ember (temperature, wetness, colds), the Shroud's trait,
--   the Gunslinger's free rounds (a shot seen as one round less)
-- traders: the Midas price while the survivor asks
if isClient and isClient() then return {} end
local M=require 'PRPGE_Mythic'
local S={MODULE='PRPGEMythic'}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function roll(p) if p<=0 then return false end;if p>=1 then return true end;local r=ZombRandFloat and ZombRandFloat(0,1) or ZombRand(1000000)/1000000;return r<p end
local function players()
 local t={}
 if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then t[1]=p end
 elseif getOnlinePlayers then local l=getOnlinePlayers();if l then for i=0,l:size()-1 do t[#t+1]=l:get(i) end end end
 return t
end
local function alive(p) return p and not (p.isDead and p:isDead()) end
-- a short message to the survivor's own game (sound, halo text, flash): single player calls the client directly
function S.Tell(p,what,args)
 args=args or {};args.k=what
 if single() then if PRPGE_MythicClient and PRPGE_MythicClient.Fx then pcall(PRPGE_MythicClient.Fx,args) end
 elseif sendServerCommand then pcall(sendServerCommand,p,S.MODULE,'Fx',args) end
end
local function stat(p,id)
 local st=p.getStats and p:getStats();if not (st and CharacterStat and CharacterStat[id]) then return nil end
 local ok,v=pcall(function() return st:get(CharacterStat[id]) end);return ok and tonumber(v) or nil,st
end
local function setStat(st,id,v) pcall(function() st:set(CharacterStat[id],v) end) end
----------------------------------------------------------------------------
-- Kills
----------------------------------------------------------------------------
local function count(inv,t) local ok,l=pcall(function() return inv:getAllTypeRecurse(t) end);return ok and l and l:size() or 0 end
local function add(inv,t,n) local got=0;for _=1,n do local ok,it=pcall(function() return inv:AddItem(t) end);if ok and it then got=got+1 end end;return got end
S.stats={money=0,harvest=0,life=0}
function S.Kill(zombie,killer)
 local w=M.Worn(killer)
 if M.Held(killer)=='soulreaver' then   -- the Soulreaver Katana: the kill gives endurance back
  local e,st=stat(killer,'ENDURANCE');if e and st then setStat(st,'ENDURANCE',math.min(1,e+M.V.reaverEnd)) end
  S.stats.reaver=(S.stats.reaver or 0)+1
 end
 if not (w.midas or w.harvester or w.bloodthirst) then return end
 local inv=zombie.getInventory and zombie:getInventory()
 if inv and w.midas then
  local m=M.V.midasMoney-1
  local cash,bundles=count(inv,'Base.Money'),count(inv,'Base.MoneyBundle')
  local a,b=math.floor(cash*m+.5),math.floor(bundles*m+.5)
  if a>0 then S.stats.money=S.stats.money+add(inv,'Base.Money',a) end
  if b>0 then S.stats.money=S.stats.money+add(inv,'Base.MoneyBundle',b)*100 end
 end
 if inv and w.harvester then
  -- the drop events (Evil Blood / Souls / Marrow / Bile into the body): one more roll each = twice as often
  local okE,E=pcall(require,'PRPGE_DropEventsServer')
  if okE and type(E)=='table' and E.Value and E.ITEM then
   for _,k in ipairs({'blood','soul','marrow','bile'}) do
    local v=tonumber(E.Value(k)) or 0
    for _=2,M.V.harvest do if roll(v) then S.stats.harvest=S.stats.harvest+add(inv,E.ITEM[k],1) end end
   end
  end
 end
 if w.bloodthirst then
  local bd=killer.getBodyDamage and killer:getBodyDamage()
  if bd then pcall(function() if bd:getHealth()<100 then bd:AddGeneralHealth(M.V.lifeHp) end end) end
  local e,st=stat(killer,'ENDURANCE');if e and st then setStat(st,'ENDURANCE',math.min(1,e+M.V.lifeEnd)) end
  S.stats.life=S.stats.life+1
  S.Tell(killer,'life',{})
 end
end
local function onZombieDead(zombie)
 if not zombie then return end
 local okX,KX=pcall(require,'PRPGE_KillXP');local killer=nil
 if okX and type(KX)=='table' and KX.Killer then killer=KX.Killer(zombie)
 else pcall(function() killer=zombie:getAttackedBy() end);if killer and not (instanceof and instanceof(killer,'IsoPlayer')) then killer=nil end end
 if not alive(killer) then return end
 local w=M.Worn(killer);if not (w.midas or w.harvester or w.bloodthirst or M.Held(killer)=='soulreaver') then return end
 local okN,N=pcall(require,'PRPGE_NPCs');if okN and type(N)=='table' and N.IsNPC and N.IsNPC(zombie) then return end
 local okK,K=pcall(require,'PRPGE_KillGuard');if okK and type(K)=='table' and K.First and not K.First(zombie,'mythic') then return end
 S.Kill(zombie,killer)
end
if Events and Events.OnZombieDead then Events.OnZombieDead.Add(onZombieDead) end
----------------------------------------------------------------------------
-- The Phoenix (every 2 ticks: a blow can come any time)
----------------------------------------------------------------------------
S.PHOENIX_KEY='PRPGE_PhoenixAt'
function S.PhoenixReady(p)
 local md=p:getModData();local at=tonumber(md and md[S.PHOENIX_KEY])
 return not at or M.Hours()-at>=M.V.phoenixDays*24 or M.Hours()<at
end
function S.Phoenix(p)
 if not M.Has(p,'phoenix') then return false end
 local bd=p.getBodyDamage and p:getBodyDamage();if not bd then return false end
 local ok,hp=pcall(function() return bd:getHealth() end);if not ok or not hp or hp<=0 or hp>=M.V.phoenixAt then return false end
 if not S.PhoenixReady(p) then return false end
 p:getModData()[S.PHOENIX_KEY]=M.Hours()
 pcall(function() bd:AddGeneralHealth(M.V.phoenixHp-hp) end)
 pcall(function()
  local parts=bd:getBodyParts()
  for i=0,parts:size()-1 do local bp=parts:get(i);if bp:getBleedingTime()>0 then bp:setBleedingTime(0) end end
 end)
 local _,st=stat(p,'PANIC');if st then setStat(st,'PANIC',0) end
 if p.transmitModData then pcall(function() p:transmitModData() end) end
 S.Tell(p,'phoenix',{})
 print('[Survivor PDA] the Phoenix Heart saved '..tostring(p:getUsername()))
 return true
end
----------------------------------------------------------------------------
-- Chronos, Ember, the Shroud, the Gunslinger (every 10 ticks)
----------------------------------------------------------------------------
local last=setmetatable({},{__mode='k'})
local function rec(p) local r=last[p];if not r then r={};last[p]=r end;return r end
function S.Chronos(p,r)
 local f,st=stat(p,'FATIGUE');if not f then return end
 if r.fat then
  local asleep=false;pcall(function() asleep=p:isAsleep() end)
  local d=f-r.fat
  if d>0 and not asleep then f=r.fat+d*M.V.fatigueGain;setStat(st,'FATIGUE',f)
  elseif d<0 and asleep then f=math.max(0,r.fat+d*M.V.sleepMul);setStat(st,'FATIGUE',f) end
 end
 r.fat=f
end
function S.Ember(p,r)
 local t,st=stat(p,'TEMPERATURE')
 if t and st then
  if t<M.V.tempLo then setStat(st,'TEMPERATURE',M.V.tempLo) elseif t>M.V.tempHi then setStat(st,'TEMPERATURE',M.V.tempHi) end
 end
 local w,st2=stat(p,'WETNESS')
 if w and st2 then
  if r.wet and w<r.wet then w=math.max(0,r.wet+(w-r.wet)*M.V.dryMul);setStat(st2,'WETNESS',w) end
  r.wet=w
 end
 local bd=p.getBodyDamage and p:getBodyDamage()
 if bd then pcall(function() if not bd:isHasACold() and bd:getCatchACold()>0 then bd:setCatchACold(0) end end) end
end
-- (user: a Mythic weapon broke in 3 hits) a Mythic weapon in the hands and the Windrunner Boots are kept at full condition
function S.Mend(p)
 local function full(it)
  if not it then return false end
  local ch=false
  pcall(function() if it:getCondition()<it:getConditionMax() then it:setCondition(it:getConditionMax());ch=true end end)
  pcall(function() if it:hasHeadCondition() and it:getHeadCondition()<it:getHeadConditionMax() then it:setHeadCondition(it:getHeadConditionMax());ch=true end end)
  return ch
 end
 if M.Held(p) then
  local ok,w=pcall(function() return p:getPrimaryHandItem() end)
  local fixed=ok and w and M.Refresh and M.Refresh(w)   -- (old saved stats -> today's, once)
  -- (GaelGunStore report) a gun is never synced whole: that resets its rounds / chamber / magazine on the survivor's
  -- game; the client mends and refreshes its own copy (PRPGE_MythicWeapons W.Mend)
  local gun=false;pcall(function() gun=w and w:isRanged() end)
  if ok and w and (full(w) or fixed) and not single() and not gun and syncHandWeaponFields then pcall(syncHandWeaponFields,p,w) end
 end
 if M.Has(p,'windrunner') then
  local ok,worn=pcall(function() return p:getWornItems() end)
  if ok and worn then for i=0,worn:size()-1 do local it=worn:getItemByIndex(i);if it and it:getFullType()==M.GEAR.windrunner and full(it) and not single() and syncItemFields then pcall(syncItemFields,p,it) end end end
 end
end
-- the Windrunner Boots: endurance lost while sprinting is M.V.windSprint of what the game took
function S.Wind(p,r)
 local e,st=stat(p,'ENDURANCE');if not e then return end
 local sprint=false;pcall(function() sprint=p:isSprinting() end)
 if sprint and r.endw and e<r.endw then e=r.endw-(r.endw-e)*M.V.windSprint;setStat(st,'ENDURANCE',e) end
 r.endw=e
end
-- the Shroud: the game's Inconspicuous trait while worn; the mark says the trait is ours (taken off again)
S.WRAITH_KEY='PRPGE_WraithTrait'
function S.Wraith(p,on)
 if not (CharacterTrait and CharacterTrait.INCONSPICUOUS) then return end
 local md=p:getModData();local ours=md[S.WRAITH_KEY]==true
 local has=false;pcall(function() has=p:hasTrait(CharacterTrait.INCONSPICUOUS) end)
 if on and not has then
  if pcall(function() p:getCharacterTraits():add(CharacterTrait.INCONSPICUOUS) end) then md[S.WRAITH_KEY]=true end
 elseif not on and ours then
  if has then pcall(function() p:getCharacterTraits():remove(CharacterTrait.INCONSPICUOUS) end) end
  md[S.WRAITH_KEY]=nil
 end
end
-- the Gunslinger: the round count of the gun in the hands one less after a shot = sometimes given back
function S.Gun(p,r)
 if not M.Has(p,'gunslinger') then r.gun=nil;r.ammo=nil;return end
 local gun=nil;pcall(function() gun=p:getPrimaryHandItem() end)
 local ranged=false;if gun then pcall(function() ranged=instanceof(gun,'HandWeapon') and gun:isRanged() end) end
 if not ranged then r.gun=nil;r.ammo=nil;return end
 local n=nil;pcall(function() n=gun:getCurrentAmmoCount() end);n=tonumber(n)
 if not n then return end
 if r.gun==gun and r.ammo and n==r.ammo-1 and roll(M.V.gunFree) then
  pcall(function() gun:setCurrentAmmoCount(n+1) end);n=n+1
  if not single() and syncHandWeaponFields then pcall(syncHandWeaponFields,p,gun) end
  S.Tell(p,'gun',{})
 end
 r.gun=gun;r.ammo=n
end
function S.Pass()
 for _,p in ipairs(players()) do
  if alive(p) then
   local w=M.Worn(p);local r=rec(p)
   if w.chronos then pcall(S.Chronos,p,r) else r.fat=nil end
   if w.ember then pcall(S.Ember,p,r) else r.wet=nil end
   if w.windrunner then pcall(S.Wind,p,r) else r.endw=nil end
   pcall(S.Mend,p)
   pcall(S.Wraith,p,w.wraith==true)
  end
 end
end
function S.Quick() for _,p in ipairs(players()) do if alive(p) then pcall(S.Phoenix,p) end end end
local okT,Tk=pcall(require,'PRPGE_Tick')
-- the Gunslinger every tick (automatic fire: one round a check), single player only (multiplayer: the survivor's own game)
function S.GunTick() if not single() then return end;local p=getSpecificPlayer and getSpecificPlayer(0);if alive(p) and M.Has(p,'gunslinger') then pcall(S.Gun,p,rec(p)) end end
if okT and type(Tk)=='table' and Tk.Add then Tk.Add(S.Quick,2,'MythicPhoenix');Tk.Add(S.Pass,10,'Mythic');Tk.Add(S.GunTick,1,'MythicGunSP') end
----------------------------------------------------------------------------
-- Traders: the Midas price for the survivor who asks (the shop list and a purchase)
----------------------------------------------------------------------------
function S.HookTraders()
 local okT,T=pcall(require,'PRPGE_TradersServer')
 if not (okT and type(T)=='table' and type(T.ShopPrice)=='function') or T._PRPGE_MYTH then return false end
 T._PRPGE_MYTH=true
 local who=nil
 local sp=T.ShopPrice
 T.ShopPrice=function(...)
  local price,pct,kind=sp(...)
  if who and M.Has(who,'midas') and tonumber(price) then price=math.max(1,math.floor(price*M.V.midasShop+.5)) end
  return price,pct,kind
 end
 for _,name in ipairs({'Handle','Snapshot'}) do
  local base=T[name]
  if type(base)=='function' then
   T[name]=function(p,...) local before=who;who=p;local ok,a,b,c=pcall(base,p,...);who=before
    if not ok then error(a) end;return a,b,c end
  end
 end
 return true
end
S.HookTraders()
if Events and Events.OnGameBoot then Events.OnGameBoot.Add(S.HookTraders) end
if Events and Events.OnServerStarted then Events.OnServerStarted.Add(S.HookTraders) end
----------------------------------------------------------------------------
-- The Soulreaver's echo slash on a server: the survivor's game names the zombies (online ids); the server checks the
-- katana is in the hands, one echo each M.ECHO.gap s, the zombies close (M.ECHO.check tiles) and not NPCs, then cuts
----------------------------------------------------------------------------
S.echoAt={}
function S.Echo(p,args)
 if not (p and alive(p)) or M.Held(p)~='soulreaver' then return 0 end
 local u=p.getUsername and p:getUsername() or 'p';local t=getTimestampMs and getTimestampMs() or 0
 if S.echoAt[u] and t-S.echoAt[u]<M.ECHO.gap*1000 then return 0 end;S.echoAt[u]=t
 local want={};local n=0
 for _,id in ipairs(type(args)=='table' and type(args.ids)=='table' and args.ids or {}) do if n<M.ECHO.max and tonumber(id) then want[tonumber(id)]=true;n=n+1 end end
 if n==0 then return 0 end
 local ok,list=pcall(function() return getCell():getZombieList() end);if not (ok and list) then return 0 end
 local okN,N=pcall(require,'PRPGE_NPCs')
 local px,py=p:getX(),p:getY();local r2=M.ECHO.check*M.ECHO.check;local done=0
 for i=0,list:size()-1 do local z=list:get(i)
  local okI,id=pcall(function() return z:getOnlineID() end)
  if okI and want[id] then
   local dx,dy=z:getX()-px,z:getY()-py
   local npc=okN and type(N)=='table' and N.IsNPC and N.IsNPC(z)
   if dx*dx+dy*dy<=r2 and not npc and M.EchoHurt(z) then done=done+1;want[id]=nil end
  end
 end
 return done
end
if Events and Events.OnClientCommand then Events.OnClientCommand.Add(function(module,command,p,args)
 if module==S.MODULE and command=='Echo' then pcall(S.Echo,p,args) end
end) end
PRPGE_MythicServer=S
return S
