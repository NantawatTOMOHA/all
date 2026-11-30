-- Survivor PDA 1.0.12: the FORGE of the SURVIVOR.NET bank (Bank > FORGE), shared rules. A weapon of the inventory
-- is enhanced with money from the account and Zombie Blood: forge levels I to X (stored on the weapon as
-- PRPGEForge), a bonus on top of the weapon's own +level (the RPG enhancement, RPGEnhanceLevel - both are kept).
-- Every try is harder and dearer than the last; a failure takes the weapon one level down, and from V on a failure
-- can DESTROY the weapon (user: +5 10 %, +6 20 %, +7 30 % ...). The server decides every try
-- (server/PRPGE_BankForge.lua); the page (client/PRPGE_PDAForge.lua) only shows it.
local F={}
F.MAX=10
-- the chance of each try by the level it aims at: success, destroyed (the rest: one level down)
F.SUCCESS={.95,.90,.80,.70,.60,.50,.40,.30,.20,.12}
F.BREAK={[5]=.10,[6]=.20,[7]=.30,[8]=.40,[9]=.50,[10]=.60}
-- what a try costs (the admins scale both: BankForgePricePercent, BankForgeBloodPercent)
F.PRICE={250,500,1000,2000,3500,6000,10000,16000,25000,40000}
F.BLOOD={2,3,5,8,10,15,20,25,30,40}
F.BLOOD_ITEM='RPGSkillTree.Evil_Blood'
-- what each forge level adds (multiplied together, then on top of the RPG +level)
F.DMG={1.04,1.04,1.05,1.05,1.06,1.07,1.08,1.09,1.10,1.12}
F.DURA={1.03,1.03,1.03,1.03,1.04,1.04,1.04,1.05,1.05,1.06}
F.RANGE={[5]=1.03,[10]=1.05}
F.HIT={[10]=1}
F.ROMAN={'I','II','III','IV','V','VI','VII','VIII','IX','X'}
-- the colour of a forge level (the glow of the weapon): white, blue, purple, gold, red
function F.Color(f)
 f=tonumber(f) or 0
 if f>=10 then return {1,.30,.25} elseif f>=7 then return {1,.78,.25} elseif f>=4 then return {.72,.42,1} elseif f>=1 then return {.40,.70,1} end
 return {.85,.85,.85}
end
-- the RPG enhancement table (the author's RPG_Server_WeaponEnhance, levels 1-30): the forge keeps it in the stats
F.RPG={[1]={dmg=1.03},[2]={dura=1.03},[3]={dmg=1.03},[4]={dura=1.03},[5]={range=1.05},
 [6]={dmg=1.03},[7]={dura=1.03},[8]={dmg=1.03},[9]={dura=1.03},[10]={range=1.10,maxHit=1},
 [11]={dmg=1.03},[12]={dura=1.03},[13]={dmg=1.03},[14]={dura=1.03},[15]={range=1.05},
 [16]={dmg=1.03},[17]={dura=1.03},[18]={dmg=1.03},[19]={dura=1.03},[20]={range=1.10,maxHit=1},
 [21]={dmg=1.03},[22]={dura=1.03},[23]={dmg=1.03},[24]={dura=1.03},[25]={range=1.05},
 [26]={dmg=1.03},[27]={dura=1.03},[28]={dmg=1.03},[29]={dura=1.03},[30]={range=1.15,maxHit=1}}
function F.Bonus(rpg,forge)
 local b={dmg=1,dura=1,range=1,maxHit=0}
 rpg=0   -- 1.0.12 (user): only the forge upgrades weapons - the author's Blood Imbuement level no longer counts
forge=math.max(0,math.min(F.MAX,math.floor(tonumber(forge) or 0)))
 for i=1,rpg do local e=F.RPG[i];if e then b.dmg=b.dmg*(e.dmg or 1);b.dura=b.dura*(e.dura or 1);b.range=b.range*(e.range or 1);b.maxHit=b.maxHit+(e.maxHit or 0) end end
 for i=1,forge do b.dmg=b.dmg*F.DMG[i];b.dura=b.dura*F.DURA[i];b.range=b.range*(F.RANGE[i] or 1);b.maxHit=b.maxHit+(F.HIT[i] or 0) end
 return b
end
-- 1.0.12 (user): a weapon gets one random bonus (from its kind's pool: firearm or melee) when it first reaches +5, +7 and +10 - each a different one, stronger
-- at a higher step; it stays with the weapon (md.PRPGEForgePerks {['5']=key,...}) and works while the weapon is at that
-- level or above (a failure under it pauses it, the same bonus comes back with the level). v = by step (+5, +7, +10);
-- mul: the stat x (1 + sign x v), add: the stat + v. 'cap' only for guns loaded without a magazine.
F.PERK_AT={5,7,10}
-- each kind of weapon its own pool (user): firearms and melee weapons
F.POOL={gun={'reload','recoil','hit','crit','range','jam','cap'},melee={'speed','crit','critdmg','stamina','knock','sturdy'}}
F.PERK_ORDER={'reload','recoil','hit','crit','range','jam','cap','speed','critdmg','stamina','knock','sturdy'}   -- every bonus (their saved bases)
F.PERKS={
 reload={stat='ReloadTime',mode='mul',sign=-1,v={.12,.18,.25},int=true,min=1},
 recoil={stat='RecoilDelay',mode='mul',sign=-1,v={.12,.18,.25},int=true,min=1},
 hit={stat='HitChance',mode='add',v={5,8,12},int=true,max=100},
 crit={stat='CriticalChance',mode='add',v={5,8,12},max=100},
 range={stat='MaxRange',mode='mul',sign=1,v={.06,.10,.15}},
 jam={stat='JamGunChance',mode='mul',sign=-1,v={.35,.50,.70},min=0},
 cap={stat='MaxAmmo',mode='add',v={1,2,3},int=true},
 -- melee
 speed={stat='BaseSpeed',mode='mul',sign=1,v={.06,.10,.15}},
 critdmg={stat='CriticalDamageMultiplier',mode='mul',sign=1,v={.15,.25,.40}},
 stamina={stat='EnduranceMod',mode='mul',sign=-1,v={.15,.25,.35},min=0},
 knock={stat='PushBackMod',mode='mul',sign=1,v={.15,.25,.40}},   -- (review) KnockdownMod is read by nothing in B42.21
 sturdy={stat='ConditionLowerChance',mode='mul',sign=1,v={.25,.40,.60},int=true},
}
function F.SharpMul(item)
 if not (item and item.hasSharpness and item.getSharpnessMultiplier) then return 1 end
 local ok,h=pcall(function() return item:hasSharpness() end);if not (ok and h==true) then return 1 end
 local ok2,m=pcall(function() return item:getSharpnessMultiplier() end);if ok2 and type(m)=='number' and m>.01 then return m end;return 1
end
function F.Sharp(item)
 if not (item and item.hasSharpness and item.getSharpness) then return 1 end
 local ok,h=pcall(function() return item:hasSharpness() end);if not (ok and h==true) then return 1 end
 local ok2,s=pcall(function() return item:getSharpness() end);if ok2 and type(s)=='number' and s>.01 then return s end;return 1
end
-- a stat as the weapon holds it (the getter's value without the sharpness the game multiplies in)
function F.Raw(item,stat)
 if not item or not item['get'..stat] then return nil end
 local ok,v=pcall(function() return item['get'..stat](item) end);if not (ok and type(v)=='number') then return nil end
 if stat=='MaxDamage' then local okm,mn=pcall(function() return item:getMinDamage() end);if okm and type(mn)=='number' then return mn+(v-mn)/F.SharpMul(item) end
 elseif stat=='CriticalChance' then return v/F.Sharp(item)
 elseif stat=='CriticalDamageMultiplier' then return v/F.SharpMul(item) end
 return v
end
function F.IsRanged(item) local ok,r=pcall(function() return item:isRanged() end);return ok and r==true end
local function getN(item,m) if not item or not item[m] then return nil end;local ok,v=pcall(function() return item[m](item) end);if ok and type(v)=='number' then return v end;return nil end
function F.PoolOf(item) return F.IsRanged(item) and F.POOL.gun or F.POOL.melee end
local function inPool(item,key) for _,k in ipairs(F.PoolOf(item)) do if k==key then return true end end;return false end
-- whether a bonus can work on this weapon (its kind's pool, its stat exists and means something)
function F.PerkFits(item,key)
 local p=F.PERKS[key];if not p or not inPool(item,key) then return false end
 local v=getN(item,'get'..p.stat);if v==nil then return false end
 if key=='jam' and v<=0 then return false end
 -- (gun mods) Brita's guns roll their jams from their own table, not from the weapon's jam chance: the bonus would do nothing
 if key=='jam' and type(BritaB42MaintenanceData)=='table' then local okT,ft=pcall(function() return item:getFullType() end);if okT and BritaB42MaintenanceData[ft] then return false end end
 if (key=='reload' or key=='recoil') and v<=1 then return false end
 if (key=='speed' or key=='critdmg' or key=='stamina' or key=='knock' or key=='sturdy') and v<=0 then return false end
 if key=='cap' then local ok,mt=pcall(function() return item:getMagazineType() end);if ok and mt~=nil and tostring(mt)~='' then return false end;if v<=0 then return false end end
 return true
end
function F.Perks(item) local ok,md=pcall(function() return item:getModData() end);if not ok or type(md)~='table' or type(md.PRPGEForgePerks)~='table' then return {} end;return md.PRPGEForgePerks end
-- the bonus rolled for a new step (r: 0..1); nil when none fits
function F.RollPerk(item,r)
 local have=F.Perks(item);local used={};for _,k in pairs(have) do used[k]=true end
 local list={};for _,k in ipairs(F.PoolOf(item)) do if not used[k] and F.PerkFits(item,k) then list[#list+1]=k end end
 if #list==0 then return nil end
 return list[math.min(#list,math.floor((tonumber(r) or 0)*#list)+1)]
end
function F.PerkStep(lv) for i,m in ipairs(F.PERK_AT) do if m==lv then return i end end;return nil end
-- the active bonuses: list of {key,step,at}
function F.ActivePerks(item,forge)
 local out={};local have=F.Perks(item);forge=tonumber(forge) or F.Level(item)
 for i,m in ipairs(F.PERK_AT) do local k=have[tostring(m)];if k and F.PERKS[k] and forge>=m then out[#out+1]={key=k,step=i,at=m} end end
 return out
end
-- how a bonus reads: -12% / +5
function F.PerkText(key,step)
 local p=F.PERKS[key];if not p then return '' end;local v=p.v[step] or 0
 if p.mode=='add' then return '+'..(p.int and math.floor(v) or v) end
 local pc=math.floor(v*100+.5);return (p.sign<0 and '-' or '+')..pc..'%'
end
-- the forge level as the player reads it: +1 ... +10 (user: "Fire Axe +2")
function F.Tag(f) f=math.floor(tonumber(f) or 0);if f<=0 then return '' end;return '+'..f end
-- the weapon's name: its own name and the forge level (Fire Axe +3); with the RPG +level as well: Fire Axe +3 [+1]
function F.Name(orig,rpg,forge)
 local s=tostring(orig or '');rpg=0;forge=math.floor(tonumber(forge) or 0)
 if forge>0 then s=s..' '..F.Tag(math.min(F.MAX,forge));if rpg>0 then s=s..' [+'..rpg..']' end
 elseif rpg>0 then s=s..' +'..rpg end
 return s
end
-- a name without the levels written by the forge or by the RPG enhancement (older 1.0.12 builds wrote [I] ... [X])
function F.Strip(n)
 n=tostring(n or '')
 for _=1,3 do n=n:gsub('%s%[[IVX]+%]$',''):gsub('%s%[%+%d+%]$',''):gsub('%s%+%d+$','') end
 return n
end
-- 1.0.12 (user: a forged Mythic weapon was named 'Base...' at +2): with no translation and no DisplayName the game
-- names an item after its type (Translator.getItemNameFromFullType -> Item.getDisplayName -> getFullName); such a
-- name is never kept as the weapon's own: the translated name, the script's name, else the type part alone
function F.TypeLike(n,item)
 if type(n)~='string' or n=='' then return true end
 local ok,ft=pcall(function() return item:getFullType() end)
 if ok and type(ft)=='string' and n==ft then return true end
 return n:find('^[%w_]+%.[%w_]+$')~=nil
end
function F.OwnName(item)
 local n=F.Strip(item.getName and item:getName() or '')
 if not F.TypeLike(n,item) then return n end
 local ok,ft=pcall(function() return item:getFullType() end)
 if ok and type(ft)=='string' then
  if getItemNameFromFullType then local o,t=pcall(getItemNameFromFullType,ft);if o and not F.TypeLike(t,item) then return t end end
  local o2,t2=pcall(function() return item:getScriptItem():getDisplayName() end);if o2 and not F.TypeLike(t2,item) then return t2 end
  local short=ft:match('%.([%w_]+)$');if short then return (short:gsub('^PRPGE_','')) end
 end
 return n
end
----------------------------------------------------------------------------
-- the stats: base (saved once, the RPG enhancement's own fields) x the RPG +level x the forge level. Shared: the
-- server writes them at every try, and both sides write them again after a load (the game does not save every field
-- of a weapon - the extra hit is lost - and another mod may reset them): F.Needs tells whether they differ.
----------------------------------------------------------------------------
local function getNum(item,m) if not item[m] then return nil end;local ok,v=pcall(function() return item[m](item) end);if ok and type(v)=='number' then return v end;return nil end
local function setNum(item,m,v) if item[m] and type(v)=='number' then pcall(function() item[m](item,v) end) end end
F.GetNum=getNum
local function saveBase(item,md)
 if md.RPGEnhanceBaseSaved then return end
 md.RPG_BaseMinDamage=getNum(item,'getMinDamage');md.RPG_BaseMaxDamage=F.Raw(item,'MaxDamage')   -- (review) without the sharpness
 md.RPG_BaseConditionMax=getNum(item,'getConditionMax');md.RPG_BaseMaxRange=getNum(item,'getMaxRange')
 md.RPG_BaseWeaponLength=getNum(item,'getWeaponLength');md.RPG_BaseMaxHitCount=getNum(item,'getMaxHitCount')
 md.RPG_BaseSharpness=getNum(item,'getSharpness') or getNum(item,'getSharpnessMod');md.RPG_BaseHeadCondition=getNum(item,'getHeadCondition')
 md.RPGEnhanceBaseSaved=true
 md.PRPGE_BaseType=F.FullType(item)   -- 1.0.12: the type these bases belong to
end
-- the bonuses a weapon has, by key: {step, on} (on: its level is at that step or above)
function F.PerkPlan(md)
 local out={};local have=type(md.PRPGEForgePerks)=='table' and md.PRPGEForgePerks or nil;if not have then return out end
 local forge=math.floor(tonumber(md.PRPGEForge) or 0)
 for i,m in ipairs(F.PERK_AT) do local k=have[tostring(m)];if k and F.PERKS[k] then out[k]={step=i,on=forge>=m} end end
 return out
end
function F.RangeMul(md) local a=F.PerkPlan(md).range;if a and a.on then return 1+F.PERKS.range.v[a.step] end;return 1 end
-- what a bonus's stat should be (from its own base, saved the first time: nothing else changes these stats)
function F.PerkValue(md,k,a)
 local p=F.PERKS[k];local base=md['PRPGE_B_'..p.stat];if type(base)~='number' then return nil end
 local v=base
 if a.on then if p.mode=='add' then v=base+p.v[a.step] else v=base*(1+p.sign*p.v[a.step]) end end
 if p.min then v=math.max(p.min,v) end;if p.max then v=math.min(p.max,v) end
 if p.int then v=math.floor(v+.5) end
 return v
end
function F.ApplyPerks(item,md)
 for k,a in pairs(F.PerkPlan(md)) do
  if k~='range' then
   local p=F.PERKS[k];local bk='PRPGE_B_'..p.stat
   if md[bk]==nil then md[bk]=F.Raw(item,p.stat) end
   local v=F.PerkValue(md,k,a)
   if v~=nil then setNum(item,'set'..p.stat,v)
    if k=='cap' then local c=getNum(item,'getCurrentAmmoCount');if c and c>v then setNum(item,'setCurrentAmmoCount',v) end end end
  end
 end
end
function F.Level(item)
 local ok,md=pcall(function() return item:getModData() end);if not ok or type(md)~='table' then return 0 end
 return math.max(0,math.min(F.MAX,math.floor(tonumber(md.PRPGEForge) or 0)))
end
function F.CondMax(md,b) return math.max(1,math.min(127,math.floor(md.RPG_BaseConditionMax*b.dura+.5))) end
function F.ScriptNum(item,m) local ok,v=pcall(function() local s=item:getScriptItem();return s and s[m] and s[m](s) end);if ok and type(v)=='number' then return v end end
-- the condition after a load: clamped to the script's max although the weapon had more (forged)
function F.CondBack(item,md)
 local saved=tonumber(md.PRPGE_Cond);if not saved then return false end
 local c=getNum(item,'getCondition');local sc=F.ScriptNum(item,'getConditionMax')
 return c~=nil and sc~=nil and saved>sc and c>=sc and saved>c
end
-- weapons forged before the review: a max damage base taken with a dull blade goes back to the weapon's own
function F.FixBase(item,md)
 if md.PRPGE_BaseFix==1 then return end;md.PRPGE_BaseFix=1
 local sm=F.ScriptNum(item,'getMaxDamage');local b=tonumber(md.RPG_BaseMaxDamage)
 if sm and b and F.SharpMul(item)~=1 and b<sm*.999 then md.RPG_BaseMaxDamage=sm end
end
-- (gun mods) a gun shares these stats with its parts and with other mods: what the forge wrote is kept (md.PRPGE_W); a
-- value changed since by something else (a scope attached or taken off, a gun mod's fire mode / ammunition) is theirs and
-- goes into the base - the forge level multiplies the rest, and never takes a part's bonus away. whole = the other mod
-- wrote the plain value itself (Gunworks after its reset: those stats, by name): it becomes the base as it is.
-- Melee weapons keep the plain rule (written back): a melee mod's strike changes them for a moment only.
local function off(a,b) return a and b and math.abs(a-b)>.0005*math.max(1,math.abs(b)) end
F.Off=off
F.SHARED={{s='MinDamage',b='RPG_BaseMinDamage',k='dmg'},{s='MaxDamage',b='RPG_BaseMaxDamage',k='dmg'},
 {s='MaxRange',b='RPG_BaseMaxRange',k='range'},{s='MaxHitCount',b='RPG_BaseMaxHitCount',k='hit'}}
local function shared(md,b)
 local out={}
 for _,t in ipairs(F.SHARED) do
  local m=t.k=='dmg' and b.dmg or (t.k=='range' and b.range*F.RangeMul(md) or nil)
  out[#out+1]={s=t.s,b=t.b,mul=m,add=t.k=='hit' and b.maxHit or nil}
 end
 for k,a in pairs(F.PerkPlan(md)) do if k~='range' then local p=F.PERKS[k]
  local mul,add=nil,nil
  if a.on then if p.mode=='add' then add=p.v[a.step] else mul=1+p.sign*p.v[a.step] end end
  out[#out+1]={s=p.stat,b='PRPGE_B_'..p.stat,mul=mul or (not add and 1 or nil),add=add}
 end end
 return out
end
-- the stats something else changed since the forge wrote them (nil when none / not a gun / nothing written yet)
function F.Moved(item,md)
 if not F.IsRanged(item) or type(md.PRPGE_W)~='table' then return nil end
 local b=F.Bonus(md.RPGEnhanceLevel,md.PRPGEForge);local out=nil
 for _,t in ipairs(shared(md,b)) do local w=tonumber(md.PRPGE_W[t.s]);local base=tonumber(md[t.b])
  if w and base then local cur=F.Raw(item,t.s);if cur and off(cur,w) then out=out or {};out[#out+1]={t=t,cur=cur,w=w,base=base} end end end
 return out
end
function F.Adopt(item,md,whole)
 local list=F.Moved(item,md);if not list then return false end
 for _,x in ipairs(list) do local t=x.t
  if type(whole)=='table' and whole[t.s] then md[t.b]=x.cur
  elseif t.add then md[t.b]=x.base+(x.cur-x.w)
  else md[t.b]=x.base+(x.cur-x.w)/(t.mul or 1) end
 end
 return true
end
function F.Record(item,md)
 if not F.IsRanged(item) then return end
 local b=F.Bonus(md.RPGEnhanceLevel,md.PRPGEForge);local W={}
 for _,t in ipairs(shared(md,b)) do W[t.s]=F.Raw(item,t.s) end
 md.PRPGE_W=W
end
-- a melee mod's strike in progress (Senator's Martial Arms keeps the weapon's own values aside meanwhile)
function F.Busy(md) return md.SWMAOriginalStats~=nil end
function F.Apply(item,whole)
 local md=item and item:getModData();if not md then return end
 F.Rebase(item,md)   -- 1.0.12: a gun swapped for another type (folding stock, bayonet, underbarrel)
 saveBase(item,md);F.FixBase(item,md)
 if whole==nil and F.IsRanged(item) then whole=F.CvfeWhole(item) end   -- 1.0.12: Complete Vanilla Firearms Expansion's reset
 if whole==nil and F._gw and F.IsRanged(item) and F.GunworksGun(md) then whole=F.GunworksAll() end   -- 1.0.12: its reset at load
 if md.RPGEnhanceBaseSaved then F.Adopt(item,md,whole) end
 -- 1.0.12 (user): a weapon imbued before (the author's +level) goes back to its base x the forge level; the old level is kept aside
 if (tonumber(md.RPGEnhanceLevel) or 0)>0 then md.PRPGE_OldRPG=md.RPGEnhanceLevel;md.RPGEnhanceLevel=0 end
 local b=F.Bonus(md.RPGEnhanceLevel,md.PRPGEForge)
 if md.RPG_BaseMinDamage then setNum(item,'setMinDamage',md.RPG_BaseMinDamage*b.dmg) end
 if md.RPG_BaseMaxDamage then setNum(item,'setMaxDamage',md.RPG_BaseMaxDamage*b.dmg) end
 if md.RPG_BaseConditionMax then
  local cm=F.CondMax(md,b);setNum(item,'setConditionMax',cm)
  local c=getNum(item,'getCondition');if c and c>cm then setNum(item,'setCondition',cm) end
  if F.CondBack(item,md) then setNum(item,'setCondition',math.min(cm,math.floor(tonumber(md.PRPGE_Cond)))) end
  md.PRPGE_Cond=getNum(item,'getCondition')
  -- sharpness and head condition wear like the condition: never set back to the saved values (every load re-applied
  -- them - a free sharpening); only a new forge level scales what the blade has now (md.PRPGE_DuraF: the factor of the
  -- last write; weapons forged before simply start from here)
  local last=tonumber(md.PRPGE_DuraF)
  if last and last>0 and math.abs(last-b.dura)>1e-6 then
   local r=b.dura/last
   local sm=item.setSharpness and 'Sharpness' or 'SharpnessMod'
   local sh=getNum(item,'get'..sm);if sh then setNum(item,'set'..sm,math.max(0,math.min(1,sh*r))) end
   local hc=getNum(item,'getHeadCondition');if hc then setNum(item,'setHeadCondition',math.max(0,hc*r)) end
  end
  md.PRPGE_DuraF=b.dura
 end
 if md.RPG_BaseMaxRange then setNum(item,'setMaxRange',md.RPG_BaseMaxRange*b.range*F.RangeMul(md)) end
 local okR,ranged=pcall(function() return item:isRanged() end)
 if not (okR and ranged) and md.RPG_BaseWeaponLength then setNum(item,'setWeaponLength',md.RPG_BaseWeaponLength*b.range) end
 if md.RPG_BaseMaxHitCount then setNum(item,'setMaxHitCount',(md.RPG_BaseMaxHitCount or 1)+b.maxHit) end
 if type(md.RPGOriginalName)~='string' or md.RPGOriginalName=='' or F.TypeLike(md.RPGOriginalName,item) then md.RPGOriginalName=F.OwnName(item) end
 F.TakeName(item,md)   -- 1.0.12: a name another mod gave it since (Guns of Tien's sawn-off guns)
 if item.setName then pcall(function() item:setName(F.Name(md.RPGOriginalName,md.RPGEnhanceLevel,md.PRPGEForge)) end) end
 if type(md.PRPGEForgePerks)=='table' then F.ApplyPerks(item,md) end   -- the bonuses (firearm or melee)
 F.Record(item,md)
end
-- 1.0.12 (Guns of Tien): a gun mod names a gun after its state (a sawn-off stock or barrel; a type swap brings the new
-- type's name): a name that is neither the forge's nor named after the type is the weapon's own name from now on
function F.TakeName(item,md)
 if type(md.RPGOriginalName)~='string' or not item.getName then return false end
 local ok,cur=pcall(function() return item:getName() end);if not (ok and type(cur)=='string') then return false end
 if cur==F.Name(md.RPGOriginalName,md.RPGEnhanceLevel,md.PRPGEForge) then return false end
 local s=F.Strip(cur);if s=='' or s==md.RPGOriginalName or F.TypeLike(s,item) then return false end
 md.RPGOriginalName=s;return true
end
-- a forged weapon whose stats or name are not what its levels give (after a load, or reset by something else)
function F.Old(item) local ok,md=pcall(function() return item:getModData() end);return ok and type(md)=='table' and (tonumber(md.RPGEnhanceLevel) or 0)>0 end
function F.Needs(item)
 if not item or (F.Level(item)<=0 and not F.Old(item)) then return false end
 if F.Old(item) then return true end
 local md=item:getModData();if not md.RPGEnhanceBaseSaved then return true end
 if md.PRPGE_BaseType~=nil and F.FullType(item)~=nil and md.PRPGE_BaseType~=F.FullType(item) then return true end   -- 1.0.12: swapped type
 if F.Busy(md) then return false end   -- written again once the strike is over
 local b=F.Bonus(md.RPGEnhanceLevel,md.PRPGEForge)
 if md.PRPGE_BaseFix~=1 then return true end
 if F.Moved(item,md) then return true end   -- (gun mods) a part or another mod changed a stat: taken into the base
 if md.RPG_BaseMaxDamage and off(F.Raw(item,'MaxDamage'),md.RPG_BaseMaxDamage*b.dmg) then return true end
 if md.RPG_BaseConditionMax and F.CondBack(item,md) then return true end
 if md.RPG_BaseConditionMax then md.PRPGE_Cond=getNum(item,'getCondition') end   -- the condition it wears down to
 if md.RPG_BaseMaxRange and off(getNum(item,'getMaxRange'),md.RPG_BaseMaxRange*b.range*F.RangeMul(md)) then return true end
 if type(md.PRPGEForgePerks)=='table' then for k,a in pairs(F.PerkPlan(md)) do if k~='range' then local p=F.PERKS[k];local want=F.PerkValue(md,k,a)
  if want~=nil and off(F.Raw(item,p.stat),want) then return true end end end end
 if md.RPG_BaseMaxHitCount and off(getNum(item,'getMaxHitCount'),md.RPG_BaseMaxHitCount+b.maxHit) then return true end
 if md.RPG_BaseConditionMax and off(getNum(item,'getConditionMax'),F.CondMax(md,b)) then return true end
 if F.TypeLike(md.RPGOriginalName,item) and not F.TypeLike(F.OwnName(item),item) then return true end   -- named after its type: named again
 if type(md.RPGOriginalName)=='string' and item.getName then local ok,n=pcall(function() return item:getName() end);if ok and n~=F.Name(md.RPGOriginalName,md.RPGEnhanceLevel,md.PRPGEForge) then return true end end
 return false
end
-- which weapons the forge takes (the RPG enhancement's own rule): any melee weapon; firearms of the game or of the mod
-- that use ammunition
function F.IsWeapon(item)
 if not item or not instanceof or not instanceof(item,'HandWeapon') then return false end
 if F.NotWeapon(item) then return false end   -- 1.0.12: Martial Arts V3's fists stand-in, the bare hands
 local okR,ranged=pcall(function() return item:isRanged() end)
 if not (okR and ranged) then return true end
 -- (gun mods) the guns of every mod (Brita's, Escape From Zomboid, Xanny Arms ...): their stats are kept with their
 -- parts and their own systems (F.Adopt); launchers / rockets / grenades / flares are not weapons the forge works on
 local okA,ammo=pcall(function() return item:getAmmoType() end);if not okA or ammo==nil then return false end
 local key=type(ammo)=='string' and ammo or nil
 if not key then local okK,k=pcall(function() return ammo:getItemKey() end);if okK and k~=nil then key=tostring(k) end end
 if not key then key=tostring(ammo) end
 local l=key:lower();if l=='' or l=='none' or l=='null' or l=='base.none' or l=='base.null' then return false end
 return not F.Explosive(l) or F.Forged(item)   -- one forged before (a Brita launcher) is still looked after
end
F.BLAST={'rocket','grenade','40he','40inc','flare','_he_','he_round','launcher','missile','mortar','40mm'}   -- 1.0.12: 40 mm grenade rounds (Guns of Marz M79 / M203)
function F.Explosive(l) for _,w in ipairs(F.BLAST) do if l:find(w,1,true) then return true end end;return false end
-- (gun mods) Gunworks (Escape From Zomboid's framework) rebuilds a gun's stats from its script on every equip, part,
-- fire mode or cartridge change: right after that the forge bonus goes back on, the stats it rebuilt taken as plain
function F.GunworksRestored(SF,w)
 local set={}
 for _,layer in ipairs(SF.ModifierLayers or {}) do
  local okA,app=pcall(function() return not layer.isApplicable or layer.isApplicable(w) end)
  if okA and app and type(layer.restoreStats)=='table' then for n in pairs(layer.restoreStats) do set[n]=true end end
 end
 return set
end
-- 1.0.12 (Guns of Marz review): Gunworks also resets a gun at load WITHOUT its restore handlers (Ammo.RestoreOnLoad:
-- the plain script value of damage, range, crits...); taken as a change of the gun's own it lowered the saved base at
-- every load. On a gun Gunworks looks after, every stat any of its layers rebuilds is plain (whole).
function F.FullType(item) local ok,t=pcall(function() return item:getFullType() end);if ok and t~=nil then return tostring(t) end end
-- 1.0.12 (user: Martial Arts - V3, its attacks were listed as weapons): items that are no real weapon - its one hidden
-- fists weapon (renamed after each fighting style, its strikes written by the mod) and the game's bare hands. Never
-- forged; one forged before is set back to plain once (F.Unforge: bonus stats, condition, extra hit, name, forge data)
F.NOT_WEAPON={['SenatorMartialArts.BoxingHands']=true,['Base.BareHands']=true}
function F.NotWeapon(item) local ft=F.FullType(item);return ft~=nil and F.NOT_WEAPON[ft]==true end
F.UNFORGE_KEYS={'PRPGEForge','PRPGEForgePerks','RPGEnhanceBaseSaved','RPGOriginalName','PRPGE_OldRPG','RPGEnhanceLevel','PRPGE_BaseType'}
function F.Unforge(item)
 local okH,h=pcall(function() return item:hasModData() end);if not (okH and h) then return false end
 local md=item:getModData();if type(md)~='table' then return false end
 if md.PRPGEForge==nil and md.PRPGEForgePerks==nil and md.RPGEnhanceBaseSaved==nil and md.RPGOriginalName==nil then return false end
 for _,k in ipairs(F.PERK_ORDER) do local p=F.PERKS[k];local b=md['PRPGE_B_'..p.stat];if type(b)=='number' then setNum(item,'set'..p.stat,b) end end
 if type(md.RPG_BaseConditionMax)=='number' then setNum(item,'setConditionMax',md.RPG_BaseConditionMax)
  local c=getNum(item,'getCondition');if c and c>md.RPG_BaseConditionMax then setNum(item,'setCondition',md.RPG_BaseConditionMax) end end
 if type(md.RPG_BaseMaxHitCount)=='number' then setNum(item,'setMaxHitCount',md.RPG_BaseMaxHitCount) end
 if item.getName and item.setName then local okN,n=pcall(function() return item:getName() end)
  if okN and type(n)=='string' then local s=F.Strip(n);if s~=n and s~='' then pcall(function() item:setName(s) end) end end end
 for _,k in ipairs(F.UNFORGE_KEYS) do md[k]=nil end
 for _,k in ipairs(F.BASEKEYS) do md[k]=nil end
 local drop={};for k in pairs(md) do if type(k)=='string' and k:sub(1,8)=='PRPGE_B_' then drop[#drop+1]=k end end
 for _,k in ipairs(drop) do md[k]=nil end
 return true
end
-- 1.0.12: a gun mod that swaps a weapon for another type copies its mod data (Complete Vanilla Firearms Expansion's folding
-- stocks / bayonets / alt modes, Guns of Marz's underbarrel): the bases of the old type are dropped and read again from
-- the new item (its own plain stats); the forge level and bonuses stay. A weapon forged before (no type kept) adopts its own.
F.BASEKEYS={'RPG_BaseMinDamage','RPG_BaseMaxDamage','RPG_BaseConditionMax','RPG_BaseMaxRange','RPG_BaseWeaponLength','RPG_BaseMaxHitCount',
 'RPG_BaseSharpness','RPG_BaseHeadCondition','PRPGE_W','PRPGE_BaseFix','PRPGE_DuraF','PRPGE_Cond'}
function F.Rebase(item,md)
 if not md.RPGEnhanceBaseSaved then return false end
 local ft=F.FullType(item);if ft==nil then return false end
 if md.PRPGE_BaseType==nil then md.PRPGE_BaseType=ft;return false end
 if md.PRPGE_BaseType==ft then return false end
 for _,k in ipairs(F.BASEKEYS) do md[k]=nil end
 local drop={};for k in pairs(md) do if type(k)=='string' and k:sub(1,8)=='PRPGE_B_' then drop[#drop+1]=k end end
 for _,k in ipairs(drop) do md[k]=nil end
 md.RPGEnhanceBaseSaved=nil;md.PRPGE_BaseType=nil
 return true
end
-- 1.0.12: Complete Vanilla Firearms Expansion (ExtendedVanillaWeapons) writes its guns' plain values back from a fresh copy
-- (+ their parts) on equip and every game minute (VFE_RecoilDelayFix syncWeapon): those stats are plain (whole)
F.CVFE_STATS={MinDamage=true,MaxDamage=true,MaxRange=true,HitChance=true,CriticalChance=true,RecoilDelay=true,ReloadTime=true,
 AimingTime=true,JamGunChance=true,MaxAmmo=true}
function F.CvfeOn()
 if F._cvfe==nil then local ok,C=pcall(require,'PRPGE_Compat');F._cvfe=ok and type(C)=='table' and C.Active~=nil and C.Active('ExtendedVanillaWeapons')==true end
 return F._cvfe
end
function F.CvfeManaged(item)
 if not F.CvfeOn() then return false end
 local M=rawget(_G,'VFExpansion');if type(M)~='table' then return false end
 if not F._cvfeSet then
  local set={};local n=0
  for _,pack in pairs(type(M.WEAPONS)=='table' and M.WEAPONS or {}) do if type(pack)=='table' then for _,id in ipairs(pack) do set['Base.'..tostring(id)]=true;n=n+1 end end end
  if n==0 then return false end
  F._cvfeSet=set
 end
 local ft=F.FullType(item);return ft~=nil and F._cvfeSet[ft]==true
end
function F.CvfeWhole(item) if F.CvfeManaged(item) then return F.CVFE_STATS end end
function F.GunworksGun(md)
 return type(md)=='table' and (md.AmmoList~=nil or md.ActiveAmmoProfile~=nil or md.GW_AmmoProfileEverActive~=nil
  or md.GW_CustomStatsAttachmentEverActive~=nil or md.GW_StatsRevision~=nil or md.MagazineType~=nil)
end
function F.GunworksAll()
 local ok,SF=pcall(require,'WeaponSystems/Utils/StatsFactory');if not (ok and type(SF)=='table') then return nil end
 local set=nil
 for _,layer in ipairs(SF.ModifierLayers or {}) do
  if type(layer.restoreStats)=='table' then for n in pairs(layer.restoreStats) do set=set or {};set[n]=true end end
 end
 return set
end
function F.OnGunworks(SF,w)
 if not w then return end
 local okH,h=pcall(function() return w:hasModData() end);if not (okH and h) then return end
 local md=w:getModData();if (tonumber(md.PRPGEForge) or 0)<=0 or not md.RPGEnhanceBaseSaved then return end
 F.Apply(w,F.GunworksRestored(SF,w))
end
function F.HookGunworks()
 if F._gw then return true end
 local okC,C=pcall(require,'PRPGE_Compat');if not (okC and type(C)=='table' and C.Active and C.Active('SWMG')) then return false end
 local ok,SF=pcall(require,'WeaponSystems/Utils/StatsFactory');if not (ok and type(SF)=='table' and SF.RegisterRestoreHandler) then return false end
 F._gw=true
 SF.RegisterRestoreHandler('SurvivorPDAForge',function(w) local okR,err=pcall(F.OnGunworks,SF,w);if not okR and not F._gwe then F._gwe=true;print('[Survivor PDA] forge with Gunworks: '..tostring(err)) end end)
 return true
end
PRPGE_ForgeData=F
-- (review) the 'reload' bonus: ReloadTime is read by nothing in B42.21 - the reload speed is the character's ReloadSpeed
-- variable (ISReloadWeaponAction.setReloadSpeed / getReloadTime): it is raised while the gun in the hands has the bonus
function F.ReloadMul(p)
 local ok,gun=pcall(function() return p:getPrimaryHandItem() end);if not (ok and gun) then return 1 end
 local okH,has=pcall(function() return gun:hasModData() end);if not (okH and has) then return 1 end
 local md=gun:getModData();if type(md.PRPGEForgePerks)~='table' then return 1 end
 local a=F.PerkPlan(md).reload;if not (a and a.on) then return 1 end
 return 1/(1-F.PERKS.reload.v[a.step])
end
-- a firearm (HandWeapon and ranged): its rounds, chamber and magazine belong to the survivor's game - never sent whole
function F.IsGun(it)
 if not it then return false end
 local ok,r=pcall(function() return instanceof(it,'HandWeapon') and it:isRanged() end)
 return ok and r==true
end
function F.HookReload()
 local R=ISReloadWeaponAction;if type(R)~='table' or R._PRPGE_FORGE or type(R.setReloadSpeed)~='function' then return end
 R._PRPGE_FORGE=true;local base=R.setReloadSpeed
 R.setReloadSpeed=function(character,rack,...)
  local r=base(character,rack,...)
  local m=F.ReloadMul(character)
  if m~=1 then pcall(function() character:setVariable('ReloadSpeed',character:getVariableFloat('ReloadSpeed',1.0)*m) end) end
  return r
 end
end
F.HookReload()
if Events and Events.OnGameBoot then Events.OnGameBoot.Add(F.HookReload) end
-- (gun mods) Xanny Arms turns the game's guns into its own (a new item: the forge level would be lost): a forged gun is
-- kept as it is, like Xanny Arms keeps a gun with parts on
function F.Forged(item)
 local okH,h=pcall(function() return item:hasModData() end);if not (okH and h) then return false end
 local md=item:getModData();return (tonumber(md.PRPGEForge) or 0)>0 or type(md.PRPGEForgePerks)=='table'
end
function F.HookXanny()
 local R=XannyArmsReplacement;if type(R)~='table' or type(R.convertItem)~='function' or R._PRPGE_FORGE then return R and R._PRPGE_FORGE or false end
 R._PRPGE_FORGE=true;local base=R.convertItem
 R.convertItem=function(item,...) if item and F.Forged(item) then return nil end;return base(item,...) end
 return true
end
function F.HookMods() pcall(F.HookGunworks);pcall(F.HookXanny) end
F.HookMods()
if Events and Events.OnGameBoot then Events.OnGameBoot.Add(F.HookMods) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(F.HookMods) end
return F
