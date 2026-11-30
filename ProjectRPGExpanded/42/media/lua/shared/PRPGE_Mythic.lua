-- Survivor PDA 1.0.12 (user: "more mythic items with OP effects like the ones before"): ten Mythic artifacts of the
-- Mystery Boxes, worn like the mod's other jewellery. What each one does (the numbers are in M.V):
--   phoenix      Phoenix Heart Amulet: a blow that takes you below M.V.phoenixAt health leaves you at M.V.phoenixHp with
--                the bleeding stopped and the panic gone; once every M.V.phoenixDays in-game days (server / single player)
--   bloodthirst  Bloodthirst Signet: every zombie kill heals M.V.lifeHp health and gives back M.V.lifeEnd endurance
--   sage         Sage's Hourglass: + M.V.sageXP of the XP of the game's skills (on top of the skill tree's own bonus)
--   harvester    Harvester's Talisman: Evil Blood, Evil Souls, Evil Marrow and Evil Bile drop M.V.harvest x as often
--   midas        Midas Signet: the bodies of your kills carry M.V.midasMoney x their money; traders sell to you for
--                M.V.midasShop of their price
--   wraith       Wraithwalk Shroud: the game's Inconspicuous trait while worn (zombies notice you 20 % later)
--   gunslinger   Gunslinger's Sigil: M.V.gunFree of the shots use no round; reloading M.V.gunReload x as fast
--   executioner  Executioner's Brand: M.V.exec of the swings / shots at zombies are lethal (the game's own hit kills)
--   ember        Ember Heart: the body stays at a comfortable temperature, wet clothes dry M.V.dryMul x as fast, no cold
--   chronos      Chronos Watch: tiredness builds M.V.fatigueGain as fast, sleep rests you M.V.sleepMul x as fast
-- This file: the items, the worn check (cached), and the hooks every side shares (skill XP, material drop chances,
-- reload speed). The kill, health and stat effects are in server/PRPGE_MythicServer.lua (single player too), the swing,
-- shot and look effects in client/PRPGE_MythicClient.lua.
local M={}
M.ITEMS={phoenix='Base.PRPGE_MythicPhoenix',bloodthirst='Base.PRPGE_MythicBloodthirst',sage='Base.PRPGE_MythicHourglass',
 harvester='Base.PRPGE_MythicHarvester',midas='Base.PRPGE_MythicMidas',wraith='Base.PRPGE_MythicWraith',
 gunslinger='Base.PRPGE_MythicGunslinger',executioner='Base.PRPGE_MythicExecutioner',ember='Base.PRPGE_MythicEmber',chronos='Base.PRPGE_MythicChronos'}
M.KEYS={'phoenix','bloodthirst','sage','harvester','midas','wraith','gunslinger','executioner','ember','chronos'}
-- 1.0.12 (mythic2_112): the Mythic weapons and gear; their stats are in their scripts, these three effects are coded:
--   soulreaver (a kill with the katana in the hands: + M.V.reaverEnd endurance, server file), leviathan (worn: carry
--   weight x M.V.leviathanCarry, M.HookCarry), windrunner (worn: sprinting uses M.V.windSprint of the endurance, server file)
M.GEAR={soulreaver='Base.PRPGE_MythicSoulreaver',titanbreaker='Base.PRPGE_MythicTitanbreaker',bloodmoon='Base.PRPGE_MythicBloodmoon',
 stormcaller='Base.PRPGE_MythicStormcaller',dragonbreath='Base.PRPGE_MythicDragonbreath',eclipse='Base.PRPGE_MythicEclipseRifle',
 inferno='Base.PRPGE_MythicInferno',phantom='Base.PRPGE_MythicPhantom',leviathan='Base.PRPGE_MythicLeviathan',windrunner='Base.PRPGE_MythicWindrunner'}
M.ITEMS.leviathan=M.GEAR.leviathan;M.ITEMS.windrunner=M.GEAR.windrunner   -- (worn: the worn check finds them)
M.BY_TYPE={};for k,t in pairs(M.ITEMS) do M.BY_TYPE[t]=k end
-- the Mythic weapon in the hands (its key) or nil
function M.Held(p)
 local ok,w=pcall(function() return p:getPrimaryHandItem() end);if not (ok and w) then return nil end
 local okT,t=pcall(function() return w:getFullType() end);if not okT then return nil end
 for k,ft in pairs(M.GEAR) do if ft==t then return k end end
 return nil
end
M.V={phoenixAt=20,phoenixHp=30,phoenixDays=7,lifeHp=3,lifeEnd=.05,sageXP=.30,harvest=2,midasMoney=1.5,midasShop=.90,
 gunFree=.20,gunReload=1.25,exec=.10,execMul=40,dryMul=3,fatigueGain=.60,sleepMul=2,tempLo=36.6,tempHi=37.4,
 reaverEnd=.05,leviathanCarry=1.15,windSprint=.70}
local function ms() local ok,v=pcall(getTimestampMs);return ok and tonumber(v) or 0 end
-- the Mythic keys a survivor wears (asked again at most every 0.5 s)
local cache=setmetatable({},{__mode='k'})
M.CACHE_MS=500
function M.Worn(p)
 if not p then return {} end
 local c=cache[p];local t=ms()
 if c and t>=c.at and t-c.at<M.CACHE_MS then return c.set end
 local set={}
 local ok,worn=pcall(function() return p:getWornItems() end)
 if ok and worn then pcall(function()
  for i=0,worn:size()-1 do
   local it=worn:getItemByIndex(i);local k=it and M.BY_TYPE[it:getFullType()]
   if k then set[k]=true end
  end
 end) end
 cache[p]={at=t,set=set};return set
end
function M.Has(p,k) return M.Worn(p)[k]==true end
function M.Forget(p) if p then cache[p]=nil end end
-- an in-game hour count (the Phoenix wait)
function M.Hours() local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end);return ok and tonumber(h) or 0 end
----------------------------------------------------------------------------
-- Shared hooks (installed once, again at boot when a module was not loaded yet)
----------------------------------------------------------------------------
-- Sage's Hourglass: the skill XP observer (PRPGE_SkillXP) asks Balance.XP for the rate of each skill; while it looks at
-- a survivor with the hourglass, the rate gets + M.V.sageXP (also when no node gives a rate)
M.cur=nil
function M.HookSage()
 local okB,Bal=pcall(require,'PRPGE_Balance');local okX,X=pcall(require,'PRPGE_SkillXP')
 if not (okB and type(Bal)=='table' and okX and type(X)=='table') or X._PRPGE_MYTH then return false end
 X._PRPGE_MYTH=true
 local xp=Bal.XP
 Bal.XP=function(...) local r=xp(...);if M.cur then r=(tonumber(r) or 0)+M.V.sageXP end;return r end
 for _,name in ipairs({'Poll','PollServer'}) do
  local base=X[name]
  if type(base)=='function' then
   X[name]=function(player,...)
    M.cur=player and M.Has(player,'sage') or nil
    local ok,err=pcall(base,player,...);M.cur=nil
    if not ok then error(err) end
   end
  end
 end
 return true
end
-- Harvester's Talisman: the collector nodes roll ItemFind.boost(EvilChance.getProbability(key), player) - the key is
-- read first (an argument), so the boost knows which item it is for
M.lastKey=nil
M.HARVEST_KEYS={Evil_Blood=true,Evil_Soul=true}
function M.HookHarvest()
 local okE,EC=pcall(require,'RPG_Shared_EvilDropChance');local okF,IF=pcall(require,'RPG_Shared_ItemFindChance')
 if not (okE and type(EC)=='table' and okF and type(IF)=='table') or IF._PRPGE_MYTH then return false end
 IF._PRPGE_MYTH=true
 local gp=EC.getProbability
 EC.getProbability=function(key,...) M.lastKey=key;return gp(key,...) end
 local boost=IF.boost
 IF.boost=function(chance,player,...)
  local key=M.lastKey;M.lastKey=nil
  local c=boost(chance,player,...)
  if key and M.HARVEST_KEYS[key] and player and M.Has(player,'harvester') then c=math.min(1,(tonumber(c) or 0)*M.V.harvest) end
  return c
 end
 return true
end
-- Gunslinger's Sigil: reloading faster (the forge's reload hook multiplies the game's ReloadSpeed by F.ReloadMul)
function M.HookReload()
 local okF,F=pcall(require,'PRPGE_ForgeData')
 if not (okF and type(F)=='table' and type(F.ReloadMul)=='function') or F._PRPGE_MYTH then return false end
 F._PRPGE_MYTH=true
 local rm=F.ReloadMul
 F.ReloadMul=function(p,...) local m=rm(p,...);if p and M.Has(p,'gunslinger') then m=(tonumber(m) or 1)*M.V.gunReload end;return m end
 -- the Executioner's lethal swing raises a weapon's damage for a moment: the forge never reads or writes it meanwhile
 for _,name in ipairs({'Needs','Apply'}) do
  local base=F[name]
  if type(base)=='function' then F[name]=function(item,...) if item and M.Boosted and M.Boosted(item) then return false end;return base(item,...) end end
 end
 return true
end
-- the Leviathan Pack: worn carry weight goes through the clothing forge's CarryMul (client and MP server read it)
function M.HookCarry()
 local okC,CF=pcall(require,'PRPGE_ClothForgeData')
 if not (okC and type(CF)=='table' and type(CF.CarryMul)=='function') or CF._PRPGE_MYTH then return false end
 CF._PRPGE_MYTH=true
 local cm=CF.CarryMul
 CF.CarryMul=function(p,...) local m=tonumber(cm(p,...)) or 1;if p and M.Has(p,'leviathan') then m=m*M.V.leviathanCarry end;return m end
 return true
end
function M.Install() M.HookSage();M.HookHarvest();M.HookReload();M.HookCarry() end
M.Install()
if Events and Events.OnGameBoot then Events.OnGameBoot.Add(M.Install) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(M.Install) end
----------------------------------------------------------------------------
-- 1.0.12 (user: the Inferno still missed in Viewpoint): the game SAVES a weapon's damage, range, hit chance, aiming /
-- reload time, recoil delay and fire rate in the item (HandWeapon.load), so a Mythic weapon made before a change keeps
-- the old values. M.Refresh gives a held Mythic weapon its script values once (md.PRPGE_MythicRev): a forged one
-- (forge or enhance level) keeps its stats and only gets the fire rate and recoil delay (and the forge's saved
-- recoil base), so its forge bonuses stay.
----------------------------------------------------------------------------
M.REV=2
M.WEAPON={}
for k,t in pairs(M.GEAR) do if k~='leviathan' and k~='windrunner' then M.WEAPON[t]=k end end
M.REFRESH={'MinDamage','MaxDamage','MaxRange','MinRangeRanged','HitChance','AimingTime','ReloadTime','MinAngle','RecoilDelay','CyclicRateMultiplier'}
local function fresh(ft)
 local ok,it=pcall(function() return instanceItem(ft) end)
 if ok and it then return it end
 ok,it=pcall(function() return InventoryItemFactory.CreateItem(ft) end)
 if ok and it then return it end
 return nil
end
function M.Refresh(w)
 if not w then return false end
 local okT,ft=pcall(function() return w:getFullType() end);if not (okT and M.WEAPON[ft]) then return false end
 local md=w:getModData();if md.PRPGE_MythicRev==M.REV then return false end
 local f=fresh(ft);if not f then return false end
 local forged=(tonumber(md.PRPGEForge) or 0)>0 or (tonumber(md.RPGEnhanceLevel) or 0)>0
 local list=forged and {'RecoilDelay','CyclicRateMultiplier'} or M.REFRESH
 for _,s in ipairs(list) do
  pcall(function() local v=f['get'..s](f);if v~=nil and w['get'..s](w)~=v then w['set'..s](w,v) end end)
 end
 if forged and md.PRPGE_B_RecoilDelay~=nil then pcall(function() md.PRPGE_B_RecoilDelay=f:getRecoilDelay() end) end
 md.PRPGE_MythicRev=M.REV
 return true
end
----------------------------------------------------------------------------
-- 1.0.12 (user: the katana needs a unique attack): the Soulreaver's ECHO SLASH - M.ECHO.delay s after each real blow
-- lands, a spectral afterimage of the blade slashes again through the enemies in front (M.ECHO.reach tiles, a wide arc,
-- at most M.ECHO.max): each loses M.ECHO.cut of its health (at least M.ECHO.min) and staggers. Like the mod's other
-- bonus damage it never kills inside: a zombie it would kill is left on its last sliver, and the game's next hit kills it
-- and counts the kill the normal way. The survivor's game picks the targets, the server checks and applies (M.EchoHurt).
----------------------------------------------------------------------------
M.ECHO={delay=.20,reach=2.1,cone=.25,max=4,cut=.45,min=.55,gap=.30,check=3.0}
function M.EchoHurt(z)
 if not z then return false end
 local ok=pcall(function()
  if z:isDead() then return end
  local hp=z:getHealth();if not hp or hp<=.01 then return end
  local cut=math.max(M.ECHO.min,hp*M.ECHO.cut)
  if hp-cut<=.01 then z:setHealth(.01) else z:setHealth(hp-cut) end
  pcall(function() z:setStaggerBack(true) end)
 end)
 return ok
end
PRPGE_Mythic=M
return M
