-- v0.10.20: balanced default template, shared by inventory boxes, editor and SP-point rolls.
local Catalog=require 'RPG_Shared_BoxCatalog'
local Loot=require 'RPG_Shared_RandomboxLoot'
if Catalog._PRPGE_BALANCE_20 then return Catalog._PRPGE_BALANCE_20 end
local B={VERSION=39}   -- 39: the Mythic weapons and gear (mythic2_112); the game's Katana / assault rifles Legendary   -- 38: the ten new Mythic artifacts (mythic_112)   -- 1.0.12: Zombie Blood and Evil Souls in the default box; 36: lower rarity odds (user); 37: Evil Marrow and Evil Bile
local oldDefault=Catalog.defaultBox()
local oldPool=Loot.POOL
-- v0.10.52: tier odds of the NORMAL box (inventory, zombie drops, skill-tree SP box).
local tierWeights={Normal=.8528,Rare=.13,Epic=.015,Legendary=.002,Mythic=.0002}   -- 1.0.12 (user): was 78/18/3/0.8/0.2
-- Rare and Legendary boxes keep the same items with higher tier odds.
B.BOX_TIERS={
 ['RPGSkillTree.Randombox_Normal']=tierWeights,
 ['RPGSkillTree.Randombox_Rare']={Normal=.629,Rare=.30,Epic=.06,Legendary=.01,Mythic=.001},   -- 1.0.12 (user): was 44/40/12/3/1
 ['RPGSkillTree.Randombox_Legendary']={Normal=.445,Rare=.30,Epic=.18,Legendary=.07,Mythic=.005},   -- 1.0.12 (user): was 12/36/30/17/5
}
B.TIER_WEIGHTS=tierWeights
-- 1.0.12 (user): Zombie Blood, the forge's material (the Blood Collector's own drop), in the default box: x1 Rare,
-- x5 Epic, x10 Legendary, x100 Mythic, each a quarter of its rarity's share (the other rewards share the rest)
B.BLOOD_ITEM='RPGSkillTree.Evil_Blood'
B.BLOOD={Rare={n=1,share=.25},Epic={n=5,share=.25},Legendary={n=10,share=.25},Mythic={n=100,share=.25}}
-- 1.0.12 (user): Evil Souls (SOUL MENDING's material, the Soul Collector's own drop) on the same level as the blood:
-- x1 Rare, x5 Epic, x10 Legendary, x100 Mythic, 25 % of each rarity (the other rewards share the remaining half)
B.SOUL_ITEM='RPGSkillTree.Evil_Soul'
B.SOUL={Rare={n=1,share=.25},Epic={n=5,share=.25},Legendary={n=10,share=.25},Mythic={n=100,share=.25}}
-- 1.0.12 (user): the clothing forge's Evil Marrow and Evil Bile like the blood and the souls, 10 % of each rarity each
B.MARROW_ITEM='Base.PRPGE_EvilMarrow';B.BILE_ITEM='Base.PRPGE_EvilBile'
B.MARROW={Rare={n=1,share=.10},Epic={n=5,share=.10},Legendary={n=10,share=.10},Mythic={n=100,share=.10}}
B.BILE={Rare={n=1,share=.10},Epic={n=5,share=.10},Legendary={n=10,share=.10},Mythic={n=100,share=.10}}
function B.ItemOK(mgr,t) if not mgr then return true end;local ok,s=pcall(function() return mgr:FindItem(t) end);return ok and s~=nil end
function B.BloodOK(mgr) if not mgr then return true end;local ok,s=pcall(function() return mgr:FindItem(B.BLOOD_ITEM) end);return ok and s~=nil end
-- Rarity reflects practical combat/survival power in base Zomboid, not the name.
-- Fixed tier budgets: expanding a tier never increases its total probability.
Catalog.MAX_REWARDS=512
local validate=Catalog.validate
Catalog.validate=function(raw)
 local box,err=validate(raw)
 if err=='Box must contain 1-80 rewards' then err='Box must contain 1-512 rewards' end
 return box,err
end
-- Common: everyday supplies, food, basic tools, weak weapons.
local common={
 {'Base.Bandage',12},{'Base.AlcoholBandage',8},{'Base.AlcoholWipes',8},{'Base.Disinfectant',5},
 {'Base.Pills',8},{'Base.PillsVitamins',6},{'Base.Tweezers',3},{'Base.Scissors',3},
 {'Base.DuctTape',8},{'Base.Woodglue',5},{'Base.NailsBox',8},{'Base.ScrewsBox',6},{'Base.Rope',4},
 {'Base.Thread',4},{'Base.Needle',3},{'Base.Twine',4},{'Base.Wire',4},{'Base.SewingKit',2},
 {'Base.TinOpener',3},{'Base.Matches',3},{'Base.Lighter',3},{'Base.Candle',3},{'Base.Battery',4},{'Base.Torch',3},
 {'Base.TinnedBeans',5},{'Base.CannedCorn',5},{'Base.TinnedSoup',4},{'Base.CannedSardines',4},{'Base.CannedTomato',3},
 {'Base.CannedPeas',3},{'Base.TunaTin',4},{'Base.PeanutButter',4},{'Base.OatsRaw',3},{'Base.Crisps',3},{'Base.Chocolate',3},
 {'Base.WaterBottle',5},{'Base.Pop',3},{'Base.Soap2',3},{'Base.Bleach',2},{'Base.Garbagebag',3},{'Base.Sheet',3},
 {'Base.Hammer',3},{'Base.Screwdriver',3},{'Base.Wrench',3},{'Base.Pliers',2},{'Base.Saucepan',2},
 {'Base.KitchenKnife',2},{'Base.Pan',2},{'Base.RollingPin',2},{'Base.Bag_Schoolbag',2},
}
-- Rare: mostly ammunition (one box per reward) and weak weapons, some medicine and tools.
local rare={
 {'Base.Bullets9mmBox',14},{'Base.Bullets45Box',9},{'Base.Bullets38Box',9},{'Base.Bullets44Box',7},
 {'Base.Bullets357Box',7},{'Base.ShotgunShellsBox',14},--[[ v0.10.79: Base.223Box does not exist in Build 42 ]]{'Base.556Box',5},{'Base.308Box',5},{'Base.3030Box',4},
 {'Base.Pistol',3},{'Base.Revolver_Short',3},
 {'Base.Crowbar',3},{'Base.BaseballBat',3},{'Base.Nightstick',3},{'Base.HandAxe',2},{'Base.HuntingKnife',3},
 {'Base.Golfclub',2},{'Base.MetalPipe',2},{'Base.LeadPipe',2},
 {'Base.Antibiotics',3},{'Base.SutureNeedle',3},{'Base.SutureNeedleHolder',2},
 {'Base.PipeWrench',2},{'Base.Saw',2},{'Base.HandTorch',2},{'Base.FishingLine',2},{'Base.FishingRod',2},
 {'Base.TirePump',2},{'Base.LugWrench',2},{'Base.Jack',1},{'Base.WeldingRods',2},
}
-- Epic: good firearms and strong melee, power tools, large bags.
local epic={
 {'Base.Pistol2',4},{'Base.Pistol3',3},{'Base.Revolver',4},{'Base.Revolver_Long',3},{'Base.VarmintRifle',3},
 {'Base.Axe',4},{'Base.WoodAxe',3},{'Base.Machete',3},{'Base.Sledgehammer',3},{'Base.BaseballBat_Nails',3},
 --[[ v0.10.79: Base.PropaneTorch does not exist in Build 42 (BlowTorch stays) ]]{'Base.BlowTorch',3},{'Base.WeldingMask',2},
 {'Base.Bag_ALICEpack',3},{'Base.Bag_BigHikingBag',3},
}
-- Legendary: shotguns and hunting rifles, the military pack.
local legendary={
 {'Base.Shotgun',8},{'Base.DoubleBarrelShotgun',7},{'Base.ShotgunSawnoff',4},{'Base.HuntingRifle',6},
 {'Base.Bag_ALICEpack_Army',3},
}
local candidates={Normal=common,Rare=rare,Epic=epic,Legendary=legendary,Mythic={}}
B.CANDIDATES=candidates   -- Survivor PDA 1.0.5: Guns of Marz may swap the ammo here (PRPGE_GunsOfMarz), then B.UpdatePool
-- Mythic: the katana, military rifles and the top RPG artifacts.
-- All these items and their effects are bundled in this standalone package.
candidates.Mythic={
 -- 1.0.12 (user): the game's Katana and assault rifles are Legendary now; the Mythic weapons are the mod's own (below)
 {'RPGSkillTree.MythicElixir',3},{'RPGSkillTree.HydrationBackpack_Mythic',2},
 {'RPGSkillTree.ScoutArtifact_Mythic',2},
 {'RPGSkillTree.Necklace_of_Memories_Legendary',2},
 {'RPGSkillTree.Necklace_of_Strength_Legendary',2},
 {'RPGSkillTree.LuckyChoker_Legendary',2},
 {'RPGSkillTree.Forest_Earrings_Legendary',2},
 {'RPGSkillTree.Dew_Beaded_Ring_Legendary',2},
 {'RPGSkillTree.Moonlit_Earring_Legendary',2},
 {'RPGSkillTree.Salvation_BraceletRight_Legendary',2},
 -- 1.0.12 (user): the ten new Mythic artifacts (shared/PRPGE_Mythic.lua)
 {'Base.PRPGE_MythicPhoenix',2},{'Base.PRPGE_MythicBloodthirst',2},{'Base.PRPGE_MythicHourglass',2},{'Base.PRPGE_MythicHarvester',2},
 {'Base.PRPGE_MythicMidas',2},{'Base.PRPGE_MythicWraith',2},{'Base.PRPGE_MythicGunslinger',2},{'Base.PRPGE_MythicExecutioner',2},
 {'Base.PRPGE_MythicEmber',2},{'Base.PRPGE_MythicChronos',2},
 -- 1.0.12 (user): the Mythic weapons and gear (shared/PRPGE_Mythic.lua)
 {'Base.PRPGE_MythicSoulreaver',2},{'Base.PRPGE_MythicTitanbreaker',2},{'Base.PRPGE_MythicBloodmoon',2},{'Base.PRPGE_MythicStormcaller',2},{'Base.PRPGE_MythicDragonbreath',2},{'Base.PRPGE_MythicEclipseRifle',2},{'Base.PRPGE_MythicInferno',2},{'Base.PRPGE_MythicPhantom',2},{'Base.PRPGE_MythicLeviathan',2},{'Base.PRPGE_MythicWindrunner',2},
}
local discoveryManager=nil
local discovered=nil
function B.Discover(mgr)
 if not mgr then return {} end
 if discoveryManager==mgr and discovered then return discovered end
 discoveryManager=mgr;discovered={}
 -- Inspect once per initialized registry, never per frame or per box roll.
 local ok,all=pcall(function() return mgr:getAllItems() end)
 if not ok or not all then return discovered end
 local function consider(script)
  local success,id,tier=pcall(function()
   local id=script:getFullName()
   if type(id)~='string' or id:sub(1,5)~='Base.' or script:getExistsAsVanilla()~=true then return end
   if script:getObsolete() or script:isHidden() or not ItemType or not script:isItemType(ItemType.WEAPON) then return end
   local lower=id:lower()
   for _,bad in ipairs({'broken','smashed','debug','barehands','testweapon'}) do if lower:find(bad,1,true) then return end end
   local damage=tonumber(script:getMaxDamage()) or 0
   if script:isRanged() then
    if lower:find('assault',1,true) or lower:find('m16',1,true) or lower:find('m14',1,true) then return id,'Legendary' end   -- 1.0.12: Mythic = the mod's own
    return id,(damage>=2 or lower:find('rifle',1,true) or lower:find('shotgun',1,true) or lower:find('carbine',1,true)) and 'Legendary' or 'Epic'
   end
   if damage<.7 then return end
   if lower:find('katana',1,true) then return id,'Legendary' end   -- 1.0.12: Mythic = the mod's own
   if lower:find('sword',1,true) or damage>=2.5 then return id,'Legendary' end
   return id,(lower:find('machete',1,true) or damage>=1.6) and 'Epic' or damage>=1.1 and 'Rare' or 'Normal'
  end)
  if success and id and tier then discovered[#discovered+1]={id=id,tier=tier} end
 end
 local listOK=pcall(function() for i=0,all:size()-1 do consider(all:get(i)) end end)
 if not listOK then discovered={} end
 B.discoveredWeapons=#discovered
 table.sort(discovered,function(a,b) return a.id<b.id end)
 return discovered
end
function B.Manager()
 local mgr=ScriptManager and ScriptManager.instance or getScriptManager and getScriptManager()
 if mgr and mgr.FindItem then
  local ok,bandage=pcall(function() return mgr:FindItem('Base.Bandage') end)
  if ok and bandage then return mgr end
 end
 return nil
end
function B.Build(vanillaOnly)   -- 1.0.12: vanillaOnly = the old rule (B.LegacyPrint)
 local pool={};local mgr=B.Manager();local selected={};local used={};local count=0
 for _,tier in ipairs(Catalog.TIERS) do
  selected[tier]={}
  for _,entry in ipairs(candidates[tier]) do
   if not used[entry[1]] then selected[tier][#selected[tier]+1]=entry;used[entry[1]]=true;count=count+1 end
  end
 end
 for _,entry in ipairs(B.Discover(mgr)) do
  if not used[entry.id] and count<Catalog.MAX_REWARDS then
   selected[entry.tier][#selected[entry.tier]+1]={entry.id,2};used[entry.id]=true;count=count+1
  end
 end
 for _,tier in ipairs(Catalog.TIERS) do
  local rows={};local sum=0
  for _,entry in ipairs(selected[tier]) do
   local valid=true
   if mgr then
    local ok,script=pcall(function() return mgr:FindItem(entry[1]) end);valid=ok and script~=nil
    if valid and entry[1]:sub(1,5)=='Base.' and script.getExistsAsVanilla then
     local nativeOK,native=pcall(function() return script:getExistsAsVanilla() end);valid=nativeOK and native==true
     if not valid and not vanillaOnly and entry[1]:sub(1,11)=='Base.PRPGE_' then valid=true end   -- 1.0.12: the mod's own items (getExistsAsVanilla = loaded by the base game only)
    end
   end
   if valid then rows[#rows+1]=entry;sum=sum+entry[2] end
  end
  -- No unknown scripted item is introduced into a live initialized template.
  local bl=B.BLOOD[tier];local share=(bl and sum>0 and B.BloodOK(mgr)) and bl.share or 0   -- 1.0.12: Zombie Blood
  local so=B.SOUL[tier];local sshare=(so and sum>0 and B.ItemOK(mgr,B.SOUL_ITEM)) and so.share or 0   -- 1.0.12: Evil Souls
  local mo=B.MARROW[tier];local mshare=(mo and sum>0 and B.ItemOK(mgr,B.MARROW_ITEM)) and mo.share or 0   -- 1.0.12: Evil Marrow
  local bo=B.BILE[tier];local bshare=(bo and sum>0 and B.ItemOK(mgr,B.BILE_ITEM)) and bo.share or 0   -- 1.0.12: Evil Bile
  if sum>0 then
   for _,entry in ipairs(rows) do pool[#pool+1]={type=entry[1],chance=tierWeights[tier]*(1-share-sshare-mshare-bshare)*entry[2]/sum,tier=tier} end
  end
  if share>0 then pool[#pool+1]={type=B.BLOOD_ITEM,n=bl.n>1 and bl.n or nil,chance=tierWeights[tier]*share,tier=tier} end
  if sshare>0 then pool[#pool+1]={type=B.SOUL_ITEM,n=so.n>1 and so.n or nil,chance=tierWeights[tier]*sshare,tier=tier} end
  if mshare>0 then pool[#pool+1]={type=B.MARROW_ITEM,n=mo.n>1 and mo.n or nil,chance=tierWeights[tier]*mshare,tier=tier} end
  if bshare>0 then pool[#pool+1]={type=B.BILE_ITEM,n=bo.n>1 and bo.n or nil,chance=tierWeights[tier]*bshare,tier=tier} end
 end
 local sum=0;for _,row in ipairs(pool) do sum=sum+row.chance end
 if sum>0 then for _,row in ipairs(pool) do row.chance=row.chance/sum end end
 return pool
end
local function fingerprint(rows)
 local parts={}
 for _,r in ipairs(rows or {}) do parts[#parts+1]=r.type..':'..string.format('%.8f',tonumber(r.chance) or 0)..':'..Catalog.rewardTier(r)..(Catalog.Count(r) and (':x'..Catalog.Count(r)) or '') end
 table.sort(parts);return table.concat(parts,'|')
end
local originalFingerprint=fingerprint(oldDefault.rewards)
local oldTier=Loot.getTier
local newTiers={}
function B.UpdatePool()
 local mgr=B.Manager()
 if B._poolReady and B._manager==mgr then return end
 B._manager=mgr;B._poolReady=true
 Loot.POOL=B.Build();newTiers={}
 for _,row in ipairs(Loot.POOL) do if not newTiers[row.type] then newTiers[row.type]=row.tier end end   -- 1.0.12: Zombie Blood is in four tiers (its row says which)
end
Loot.getTier=function(item) return newTiers[item] or oldTier(item) end
B.UpdatePool()
-- 1.0.12 (user): the Mythic rarity holds only Mythic items - the Mythic pool, the mod's Mythic items, the forge materials x100
B.MATERIALS={['RPGSkillTree.Evil_Blood']=true,['RPGSkillTree.Evil_Soul']=true,['Base.PRPGE_EvilMarrow']=true,['Base.PRPGE_EvilBile']=true}
function B.IsMythicItem(t)
 if type(t)~='string' then return false end
 if not B.MYTHIC_OK then B.MYTHIC_OK={};for _,r in ipairs(candidates.Mythic or {}) do B.MYTHIC_OK[r[1]]=true end end
 return B.MYTHIC_OK[t]==true or B.MATERIALS[t]==true or t:find('PRPGE_Mythic',1,true)~=nil or t:find('_Mythic',1,true)~=nil
end
-- a Mythic row of any box that is not a Mythic item becomes Legendary (saved worlds at their next load)
function B.MythicOnly(db)
 local n=0
 for _,box in ipairs(type(db)=='table' and db.boxes or {}) do for _,r in ipairs(box.rewards or {}) do
  if Catalog.rewardTier(r)=='Mythic' and not B.IsMythicItem(r.type) then r.tier='Legendary';n=n+1 end
 end end
 if n>0 and type(db)=='table' then db.revision=(tonumber(db.revision) or 0)+1;print('[Survivor PDA] Mystery Boxes: '..n..' rows moved from Mythic to Legendary') end
 return n
end
-- the Mythic pool's items a box has never offered are added to its Mythic rarity (edited default and custom boxes
-- too; an untouched default box gets the whole new pool by VERSION): they share the box's own Mythic ITEM chance
-- (weights of the pool; the materials and the other rarities keep theirs, so the box's odds per rarity stay), and
-- box.prpgeMythicSeen remembers them - an item an admin took out is never put back
function B.MythicAdd(db)
 local mgr=(ScriptManager and ScriptManager.instance) or (getScriptManager and getScriptManager())
 local function exists(t) if not (mgr and mgr.FindItem) then return true end;local ok,s=pcall(function() return mgr:FindItem(t) end);return ok and s~=nil end
 local added=0
 for _,box in ipairs(type(db)=='table' and db.boxes or {}) do
  local rows=box.rewards or {};local items,has={},{};local sum,wsum=0,0
  for _,r in ipairs(rows) do has[r.type]=true
   if Catalog.rewardTier(r)=='Mythic' and not B.MATERIALS[r.type] then items[#items+1]=r;sum=sum+(tonumber(r.chance) or 0) end end
  box.prpgeMythicSeen=type(box.prpgeMythicSeen)=='table' and box.prpgeMythicSeen or {}
  local seen=box.prpgeMythicSeen
  for t in pairs(has) do if B.IsMythicItem(t) then seen[t]=true end end
  if #items>0 and sum>0 then
   local W={};for _,c in ipairs(candidates.Mythic or {}) do W[c[1]]=tonumber(c[2]) or 1 end
   for _,r in ipairs(items) do wsum=wsum+(W[r.type] or 2) end
   local new={}
   for _,c in ipairs(candidates.Mythic or {}) do local t=c[1]
    if not has[t] and not seen[t] and exists(t) then new[#new+1]={type=t,w=tonumber(c[2]) or 1} end end
   if #new>0 then
    local nw=0;for _,e in ipairs(new) do nw=nw+e.w end
    local k=wsum/(wsum+nw)   -- the old item rows give up this share, the new ones take it by weight
    for _,r in ipairs(items) do r.chance=(tonumber(r.chance) or 0)*k end
    local per=sum/(wsum+nw)
    for _,e in ipairs(new) do rows[#rows+1]={type=e.type,chance=per*e.w,tier='Mythic'};seen[e.type]=true;added=added+1 end
    box.rewards=rows
   end
  end
 end
 if added>0 and type(db)=='table' then db.revision=(tonumber(db.revision) or 0)+1;print('[Survivor PDA] Mystery Boxes: '..added..' new Mythic items added') end
 return added
end
local originalDefault=Catalog.defaultBox
Catalog.defaultBox=function()
 B.UpdatePool()
 local box=originalDefault()
 box.name='Project RPG - Survival Cache'
 return box
end
-- 1.0.12 (player report): the fingerprint of a default box built by the old rule (no Base.PRPGE_* items) after
-- MythicOnly + MythicAdd put the Mythic items in - such a box was never edited by anyone
function B.LegacyPrint()
 local keep=Loot.POOL
 local ok,box=pcall(function() Loot.POOL=B.Build(true);return originalDefault() end)
 Loot.POOL=keep
 if not ok or type(box)~='table' then return nil end
 local tmp={boxes={box},revision=0}
 local p=print;print=function() end
 pcall(B.MythicOnly,tmp);pcall(B.MythicAdd,tmp)
 print=p
 return fingerprint(box.rewards)
end
local originalLoad=Catalog.load
Catalog.load=function()
 -- originalLoad uses the rebalanced Loot.POOL even during its legacy migration.
 B.UpdatePool()
 local db=originalLoad()
 local current=Catalog.defaultBox()
 local currentPrint=fingerprint(current.rewards)
 for _,box in ipairs(db.boxes or {}) do
  if box.id=='default' then
   local prior=fingerprint(box.rewards)
   local auto=db.prpgeBalanceGenerated and prior==db.prpgeBalanceFingerprint
   if (db.prpgeBalanceVersion~=B.VERSION and prior==originalFingerprint) or auto then
    if prior~=currentPrint then box.rewards=current.rewards;db.revision=(tonumber(db.revision) or 0)+1 end
    db.prpgeBalanceGenerated=true;db.prpgeBalanceFingerprint=currentPrint
   elseif prior==currentPrint then
    db.prpgeBalanceGenerated=true;db.prpgeBalanceFingerprint=currentPrint
   elseif B.LegacyPrint and prior==B.LegacyPrint() then   -- 1.0.12: flagged only by the old build rule: repaired
    box.rewards=current.rewards;db.revision=(tonumber(db.revision) or 0)+1
    db.prpgeBalanceGenerated=true;db.prpgeBalanceFingerprint=currentPrint
    print('[Survivor PDA] Mystery Boxes: the default box is automatic again')
   else
    -- Never overwrite a player's/admin's edited default or any custom box.
    db.prpgeBalanceGenerated=false
   end
   db.prpgeBalanceVersion=B.VERSION
   break
  end
 end
 B.MythicOnly(db)   -- 1.0.12 (user): only Mythic items in the Mythic rarity, in every box
 B.MythicAdd(db)    -- 1.0.12 (user): the new Mythic items reach every box with a Mythic rarity
 return db
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() B._poolReady=false;discoveryManager=nil;discovered=nil;B.UpdatePool() end) end
-- v0.10.52: the same rewards with the odds of a box type (Rare/Legendary boxes).
-- Relative odds inside a tier are kept; each tier gets the box's total.
function B.Reweight(rewards,boxType)
 local W=B.BOX_TIERS[boxType]
 if not W or W==tierWeights then return rewards end
 local sums={};for _,r in ipairs(rewards or {}) do local tr=Catalog.rewardTier(r);sums[tr]=(sums[tr] or 0)+(tonumber(r.chance) or 0) end
 local out,total={},0
 for _,r in ipairs(rewards or {}) do
  local tr=Catalog.rewardTier(r);local s=sums[tr] or 0
  local c=s>0 and (tonumber(r.chance) or 0)/s*(W[tr] or 0) or 0
  out[#out+1]={type=r.type,tier=tr,chance=c,n=Catalog.Count(r)};total=total+c
 end
 if total>0 then for _,r in ipairs(out) do r.chance=r.chance/total*100 end end
 return out
end
local originalRoll=Catalog.rollRewardEntry
Catalog.rollRewardEntry=function(id,value,boxType)
 local W=boxType and B.BOX_TIERS[boxType]
 if not W or W==tierWeights then return originalRoll(id,value) end
 local box=Catalog.get(id);if not box then return nil end
 local rows=B.Reweight(box.rewards,boxType)
 local roll=tonumber(value)
 if not roll then roll=ZombRandFloat and ZombRandFloat(0,100) or (ZombRand and ZombRand(100000000)/1000000) or 0 end
 roll=math.max(0,math.min(99.999999999,roll))
 local c=0
 for _,r in ipairs(rows) do c=c+r.chance;if roll<c then return r end end
 return rows[#rows]
end
Catalog._PRPGE_BALANCE_20=B
return B
