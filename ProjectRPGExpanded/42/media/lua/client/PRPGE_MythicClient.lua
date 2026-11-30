-- Survivor PDA 1.0.12: the Mythic artifacts on the survivor's own game (see shared/PRPGE_Mythic.lua):
--   Fx          what the world decided, heard and shown over the head (the Phoenix, a Bloodthirst kill, a free round, an execution)
--   Executioner a lethal swing / shot: for M.V.exec of the swings at zombies the weapon's damage is raised for that one
--               attack, so the game's own hit kills and counts it (never a kill from inside a hit event); no raise with
--               another survivor close (PvP), the weapon's values come back right after (M.Boosted keeps the forge off it)
--   Gunslinger  on a server: a shot seen here (one round less) sometimes gives the round back on this game, which owns
--               the gun in the hands (single player: the server file does it)
--   Shroud      the Inconspicuous trait on this game too (zombies this game moves notice you later)
--   Look        Mythic items saved before 1.0.12 keep their old picture (InventoryItem.load): carried ones get the new one
if isServer and isServer() and not (isClient and isClient()) then return {} end
local M=require 'PRPGE_Mythic'
local C={MODULE='PRPGEMythic'}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function ms() local ok,v=pcall(getTimestampMs);return ok and tonumber(v) or 0 end
local function T(k,fb) local ok,s=pcall(getText,'UI_PRPGE_'..k);if ok and type(s)=='string' and s~='UI_PRPGE_'..k then return s end;return fb end
local function me() return getSpecificPlayer and getSpecificPlayer(0) or nil end
local function sound(n) pcall(function() getSoundManager():playUISound(n) end) end
local function halo(p,s,good) if not (p and HaloTextHelper) then return end
 if good then if not pcall(function() HaloTextHelper.addGoodText(p,s) end) then pcall(function() HaloTextHelper.addText(p,s) end) end
 else pcall(function() HaloTextHelper.addText(p,s) end) end end
C.lastFx={}
function C.Fx(args)
 local p=me();if not p or type(args)~='table' then return end
 local k=args.k;local t=ms()
 if k=='phoenix' then sound('PRPGE_PDA_XPEvent');halo(p,T('MythFxPhoenix','The Phoenix Heart burns - you live!'),true)
 elseif k=='life' then if t-(C.lastFx.life or 0)>1500 then C.lastFx.life=t;halo(p,T('MythFxLife','Bloodthirst'),true) end
 elseif k=='gun' then if t-(C.lastFx.gun or 0)>800 then C.lastFx.gun=t;halo(p,T('MythFxGun','Free round'),true) end
 elseif k=='exec' then if t-(C.lastFx.exec or 0)>400 then C.lastFx.exec=t;halo(p,T('MythFxExec','EXECUTED'),false) end end
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(function(module,command,args)
 if module==C.MODULE and command=='Fx' then C.Fx(args) end
end) end
----------------------------------------------------------------------------
-- The Executioner's lethal attack
----------------------------------------------------------------------------
local boosted=setmetatable({},{__mode='k'});C.nb=0
function M.Boosted(item) return boosted[item]~=nil end
C.EXEC_TICKS=24
local function othersNear(p)
 if single() or not getOnlinePlayers then return false end
 local l=getOnlinePlayers();if not l then return false end
 local x,y=p:getX(),p:getY()
 for i=0,l:size()-1 do local q=l:get(i);if q and q~=p then local dx,dy=q:getX()-x,q:getY()-y;if dx*dx+dy*dy<36 then return true end end end
 return false
end
function C.Restore(w)
 local b=boosted[w];if not b then return end
 boosted[w]=nil;C.nb=math.max(0,C.nb-1)
 pcall(function() w:setMinDamage(b.min);w:setMaxDamage(b.max) end)
end
function C.Swing(p,w)
 if not (p and w and p.isLocalPlayer and p:isLocalPlayer()) or boosted[w] then return end
 if not M.Has(p,'executioner') then return end
 local okW=false;pcall(function() okW=instanceof(w,'HandWeapon') and not w:isBareHands() end);if not okW then return end
 if ZombRand(1000000)>=M.V.exec*1000000 or othersNear(p) then return end
 local okD,mn,mx=pcall(function() return w:getMinDamage(),w:getMaxDamage() end);if not okD or not mn or not mx then return end
 boosted[w]={min=mn,max=mx,left=C.EXEC_TICKS};C.nb=C.nb+1
 pcall(function() w:setMinDamage(mn*M.V.execMul);w:setMaxDamage(mx*M.V.execMul) end)
 C.Fx({k='exec'})
end
function C.Tick()
 local done={}   -- (Kahlua: never remove entries while pairs walks the table)
 for w,b in pairs(boosted) do b.left=b.left-1;if b.left<=0 then done[#done+1]=w end end
 for _,w in ipairs(done) do C.Restore(w) end
end
----------------------------------------------------------------------------
-- The Gunslinger on a server, the Shroud
----------------------------------------------------------------------------
local gunR={}
function C.Gun(p)
 if single() then return end
 local gun=nil;pcall(function() gun=p:getPrimaryHandItem() end)
 local ranged=false;if gun then pcall(function() ranged=instanceof(gun,'HandWeapon') and gun:isRanged() end) end
 if not ranged or not M.Has(p,'gunslinger') then gunR.gun=nil;gunR.ammo=nil;return end
 local n=nil;pcall(function() n=gun:getCurrentAmmoCount() end);n=tonumber(n);if not n then return end
 if gunR.gun==gun and gunR.ammo and n==gunR.ammo-1 and ZombRand(1000000)<M.V.gunFree*1000000 then
  pcall(function() gun:setCurrentAmmoCount(n+1) end);n=n+1
  C.Fx({k='gun'})
 end
 gunR.gun=gun;gunR.ammo=n
end
local mineTrait=false
function C.Wraith(p)
 if single() or not (CharacterTrait and CharacterTrait.INCONSPICUOUS) then return end   -- (single player: the server file)
 local on=M.Has(p,'wraith');local has=false;pcall(function() has=p:hasTrait(CharacterTrait.INCONSPICUOUS) end)
 if on and not has then if pcall(function() p:getCharacterTraits():add(CharacterTrait.INCONSPICUOUS) end) then mineTrait=true end
 elseif not on and has and (mineTrait or p:getModData().PRPGE_WraithTrait==true) then pcall(function() p:getCharacterTraits():remove(CharacterTrait.INCONSPICUOUS) end);mineTrait=false end
end
----------------------------------------------------------------------------
-- Look: the Mythic items made before 1.0.12 get their new pictures (carried ones, bags too)
----------------------------------------------------------------------------
C.LOOK={['RPGSkillTree.ScoutArtifact_Mythic']='PRPGE_MythicScout',['RPGSkillTree.Necklace_of_Memories_Legendary']='PRPGE_MythicMemory',
 ['RPGSkillTree.Necklace_of_Strength_Legendary']='PRPGE_MythicTitan',['RPGSkillTree.LuckyChoker_Legendary']='PRPGE_MythicFortune',
 ['RPGSkillTree.Forest_Earrings_Legendary']='PRPGE_MythicGrove',['RPGSkillTree.Dew_Beaded_Ring_Legendary']='PRPGE_MythicSpring',
 ['RPGSkillTree.Moonlit_Earring_Legendary']='PRPGE_MythicEclipse',['RPGSkillTree.Salvation_BraceletRight_Legendary']='PRPGE_MythicSalvation',
 ['RPGSkillTree.Salvation_BraceletLeft_Legendary']='PRPGE_MythicSalvation',['RPGSkillTree.HydrationBackpack_Mythic']='PRPGE_MythicHydration',
 ['RPGSkillTree.MythicElixir']='PRPGE_MythicElixir'}
C.tex={};C.wait=0;C.idle=0
local function tex(n) if C.tex[n]==nil then local ok,t=pcall(getTexture,'media/textures/Item_'..n..'.png');C.tex[n]=ok and t or false end;return C.tex[n] or nil end
function C.Look(force)
 if not force then if C.wait>0 then C.wait=C.wait-1;return 0 end end
 local n=0
 for i=0,3 do local p=getSpecificPlayer and getSpecificPlayer(i)
  if p then local ok,inv=pcall(function() return p:getInventory() end)
   if ok and inv then for t,icon in pairs(C.LOOK) do
    local tx=tex(icon)
    if tx then local okL,l=pcall(function() return inv:getAllTypeRecurse(t) end)
     if okL and l then for j=0,math.min(l:size(),50)-1 do local it=l:get(j);local okG,cur=pcall(function() return it:getTex() end)
      if not (okG and cur==tx) and pcall(function() it:setTexture(tx) end) then n=n+1 end end end end
   end end
  end
 end
 if n>0 then C.idle=0 else C.idle=math.min(6,C.idle+1) end
 C.wait=math.floor(2^C.idle)-1
 return n
end
----------------------------------------------------------------------------
if Events and Events.OnWeaponSwing then Events.OnWeaponSwing.Add(function(p,w) pcall(C.Swing,p,w) end) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() pcall(C.Look,true) end) end
local okT,Tk=pcall(require,'PRPGE_Tick')
if okT and type(Tk)=='table' and Tk.Add then
 Tk.Add(function() if C.nb>0 then C.Tick() end end,1,'MythicExec')
 Tk.Add(function() local p=me();if p and not p:isDead() then pcall(C.Gun,p) end end,1,'MythicGun')
 Tk.Add(function() local p=me();if p and not p:isDead() then pcall(C.Wraith,p) end end,30,'MythicWraith')
 Tk.Add(function() pcall(C.Look) end,300,'MythicLook')
end
PRPGE_MythicClient=C
return C
