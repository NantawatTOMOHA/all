-- Survivor PDA 1.0.12 (user): the MARKETPLACE of the PAWN - survivors list their own items for sale to every survivor of the
-- world (shared; server/PRPGE_PawnMarket.lua decides). This file: which carried items can be listed, the item as plain data
-- while it waits off the map (M.Snap: its type, condition, custom name, all of its mod data - forge level, bonuses, the
-- enhancements, any mod's own marks - uses left, ammunition and chambered round, attached weapon parts, food age and
-- cooking, clothing colours, key id) and the same item made again for its buyer (M.Restore: the forge writes its stats from
-- that mod data again), and the card a listing shows (M.Card: name, condition, forge level and bonuses).
local D=require 'PRPGE_PlayerTradeData'
local M={MAX=5,MAX_OFFERS=10,MAX_PRICE=1000000,MAX_SHOWN=300}
local function q(f) local ok,v=pcall(f);return ok and v==true end
local function get(it,m) if not it or not it[m] then return nil end;local ok,v=pcall(function() return it[m](it) end);if ok then return v end;return nil end
-- why an item cannot be listed (nil = it can): worn / in the hands / attached / a bag with things in it / money (the bank
-- is for money) / the only PDA (shared D.Why), a favourite, a container of water or any other fluid (it would be lost)
function M.Why(p,it,pdas)
 local w=D.Why(p,it,pdas);if w then return w end
 if q(function() return it:isFavorite() end) then return 'fav' end
 local fc=get(it,'getFluidContainer');if fc and not q(function() return fc:isEmpty() end) then return 'fluid' end
 return nil
end
-- plain copy of mod data (strings, numbers, booleans; tables 4 deep; at most 400 values)
local function copy(v,depth,budget)
 if type(v)~='table' then return v end
 if depth>4 then return nil end
 local o={}
 for k,x in pairs(v) do
  if budget.n<=0 then break end
  local tk,tx=type(k),type(x)
  if (tk=='string' or tk=='number') and (tx=='string' or tx=='number' or tx=='boolean' or tx=='table') then
   budget.n=budget.n-1;local c=copy(x,depth+1,budget);if c~=nil then o[k]=c end
  end
 end
 return o
end
M.Copy=function(v) return copy(v,1,{n=400}) end
function M.Snap(it)
 local s={t=D.Full(it)};if not s.t then return nil end
 s.c=tonumber(get(it,'getCondition'))
 -- 1.0.12 (user: a forged Katana +6 could not be listed - 'crit'): a weapon's own stat values, put back exactly on the
 -- new one (a forged weapon made again from its script and mod data can land a little off its old values)
 do local ws={};local any=false
  for _,e in ipairs(M.WSET) do local v=tonumber(get(it,e[1]));if v and v==v and v~=math.huge and v~=-math.huge then ws[e[1]]=v;any=true end end
  if any and get(it,'isRanged')~=nil then s.ws=ws end end
 if q(function() return it:isCustomName() end) then s.name=tostring(get(it,'getName') or '') end
 local md=get(it,'getModData');if type(md)=='table' then s.md=M.Copy(md) end
 if q(function() return it:IsDrainable() end) then s.u=tonumber(get(it,'getCurrentUsesFloat')) end
 if get(it,'isRanged')==true then
  s.am=tonumber(get(it,'getCurrentAmmoCount'));s.ch=get(it,'isRoundChambered')==true or nil;s.clip=get(it,'isContainsClip')==true or nil
  local parts=get(it,'getAllWeaponParts')
  if parts and parts.size then local l={};pcall(function() for i=0,parts:size()-1 do local pt=parts:get(i);local ft=pt and D.Full(pt);if ft then l[#l+1]=ft end end end);if #l>0 then s.wp=l end end
 end
 if instanceof and instanceof(it,'Food') then s.age=tonumber(get(it,'getAge'));s.ck=get(it,'isCooked')==true or nil;s.bt=get(it,'isBurnt')==true or nil end
 local v=get(it,'getVisual')
 if v then
  s.vt=tonumber(get(v,'getTextureChoice'));s.vb=tonumber(get(v,'getBaseTexture'))
  local tc=get(v,'getTint');if tc then local r,g,b=tonumber(get(tc,'getRedFloat')),tonumber(get(tc,'getGreenFloat')),tonumber(get(tc,'getBlueFloat'));if r and g and b then s.tint={r,g,b} end end
 end
 local key=tonumber(get(it,'getKeyId'));if key and key~=-1 then s.key=key end
 local rep=tonumber(get(it,'getHaveBeenRepaired'));if rep and rep>0 then s.rep=rep end
 -- clothing: blood, dirt, wetness and the holes (by body part)
 local bl=tonumber(get(it,'getBloodlevel'));if bl and bl>0 then s.bl=bl end
 local dt=tonumber(get(it,'getDirtyness'));if dt and dt>0 then s.dt=dt end
 local wt=tonumber(get(it,'getWetness'));if wt and wt>0 then s.wt=wt end
 if v and BloodBodyPartType and v.getHole then
  local h={};pcall(function() for i=0,BloodBodyPartType.MAX:index()-1 do local part=BloodBodyPartType.FromIndex(i);local x=tonumber(v:getHole(part));if x and x>0 then h[#h+1]=i end end end)
  if #h>0 then s.holes=h end
 end
 -- 1.0.12 (user: a repaired piece keeps its repairs): the patches sewn on, by body part - fabric and the defense they give
 if v and BloodBodyPartType and it.getPatchType and (tonumber(get(it,'getPatchesNumber')) or 0)>0 then
  local ps={};pcall(function() for i=0,BloodBodyPartType.MAX:index()-1 do local pt=it:getPatchType(BloodBodyPartType.FromIndex(i))
   if pt then ps[#ps+1]={i=i,f=tonumber(pt:getFabricType()),b=tonumber(pt:getBiteDefense()),s=tonumber(pt:getScratchDefense())} end end end)
  if #ps>0 then s.patch=ps end
 end
 return s
end
local function make(t)
 if instanceItem then local ok,it=pcall(instanceItem,t);if ok and it then return it end end
 if InventoryItemFactory then local ok,it=pcall(function() return InventoryItemFactory.CreateItem(t) end);if ok and it then return it end end
 return nil
end
local function set(it,m,a,b) if it and it[m] then pcall(function() if b~=nil then it[m](it,a,b) else it[m](it,a) end end) end end
function M.Restore(s)
 if type(s)~='table' or type(s.t)~='string' then return nil end
 local it=make(s.t);if not it then return nil end
 if type(s.md)=='table' then local md=get(it,'getModData');if type(md)=='table' then for k,v in pairs(M.Copy(s.md)) do md[k]=v end end end
 if s.name and s.name~='' then set(it,'setName',s.name);set(it,'setCustomName',true) end
 if s.u then if it.setCurrentUsesFloat then set(it,'setCurrentUsesFloat',s.u) else set(it,'setUsedDelta',s.u) end end
 if type(s.wp)=='table' then for _,pt in ipairs(s.wp) do local part=make(pt);if part then set(it,'attachWeaponPart',part,true) end end end
 if s.am then set(it,'setCurrentAmmoCount',s.am) end
 if s.ch then set(it,'setRoundChambered',true) end
 if s.clip then set(it,'setContainsClip',true) end
 if s.age then set(it,'setAge',s.age) end
 if s.ck then set(it,'setCooked',true) end
 if s.bt then set(it,'setBurnt',true) end
 local v=get(it,'getVisual')
 if v then
  if s.vt then set(v,'setTextureChoice',s.vt) end
  if s.vb then set(v,'setBaseTexture',s.vb) end
  if type(s.tint)=='table' and ImmutableColor then pcall(function() v:setTint(ImmutableColor.new(s.tint[1],s.tint[2],s.tint[3],1)) end) end
 end
 if s.key then set(it,'setKeyId',s.key) end
 if s.rep then set(it,'setHaveBeenRepaired',s.rep) end
 if s.bl then set(it,'setBloodLevel',s.bl) end
 if s.dt then set(it,'setDirtyness',s.dt) end
 if s.wt then set(it,'setWetness',s.wt) end
 if type(s.holes)=='table' and v and BloodBodyPartType then
  for _,i in ipairs(s.holes) do pcall(function() local part=BloodBodyPartType.FromIndex(i);if v.setHole then v:setHole(part) elseif it.addHole then it:addHole(part) end end) end
 end
 -- the patches again: the game keeps no tailoring level to read, so the level that gives the same defense with the same fabric
 -- is found (0 .. 10, both orders of addPatchForSync's numbers); a patch that cannot be made the same is left off (the check refuses)
 if type(s.patch)=='table' and it.addPatchForSync and it.getPatchType and BloodBodyPartType then
  for _,pp in ipairs(s.patch) do pcall(function()
   local part=BloodBodyPartType.FromIndex(pp.i);local done=false
   local function same() local pt=it:getPatchType(part);return pt and tonumber(pt:getFabricType())==pp.f and tonumber(pt:getBiteDefense())==pp.b and tonumber(pt:getScratchDefense())==pp.s end
   for lv=0,10 do if not done then
    pcall(function() it:addPatchForSync(pp.i,lv,pp.f,false) end);if same() then done=true else pcall(function() it:removePatch(part) end) end
    if not done then pcall(function() it:addPatchForSync(pp.i,pp.f,lv,false) end);if same() then done=true else pcall(function() it:removePatch(part) end) end end
   end end
  end) end
 end
 -- a forged weapon (and later forged clothing): its stats from its own mod data again, then its condition
 local okF,FD=pcall(require,'PRPGE_ForgeData')
 if okF and type(FD)=='table' and FD.Apply and type(s.md)=='table' and (tonumber(s.md.PRPGEForge) or 0)>0 then
  -- what the forge wrote on the OLD gun (md.PRPGE_W) is not true of this new one (it starts from the script values,
  -- its parts on again): left there, the forge would take the difference for a gun mod's change and lower the base
  local md=get(it,'getModData');if type(md)=='table' then md.PRPGE_W=nil end
  pcall(FD.Apply,it)
 end
 -- a woven piece of clothing (MARROW WEAVING / BILE STITCHING): its protection, warmth, speed and bonuses from its own mod
 -- data again (the new item starts from the script's values)
 if type(s.md)=='table' and s.md.PRPGE_CBase then
  local okC,CF=pcall(require,'PRPGE_ClothForgeData');if okC and type(CF)=='table' and CF.Apply then pcall(CF.Apply,it) end
 end
 -- the weapon's exact stats again (after the forge: the buyer gets the values the listing shows)
 if type(s.ws)=='table' then for _,e in ipairs(M.WSET) do local v=tonumber(s.ws[e[1]]);if v then set(it,e[2],v) end end end
 if s.c then set(it,'setCondition',math.floor(s.c)) end
 return it
end
-- the kind of an item for the marketplace's filters
local DISPLAY={FirstAid='medical',Medical='medical',Ammo='ammo',Tool='tools',ToolWeapon='tools',Material='materials',Junk='materials',Electronics='materials',Container='bags',Bag='bags',Clothing='clothing',Accessory='clothing',Food='food',Cooking='food',Weapon='weapons',WeaponCrafted='weapons',Explosives='weapons'}
M.CATS={'weapons','clothing','food','medical','tools','ammo','materials','bags','other'}
function M.Cat(it)
 if instanceof then
  if instanceof(it,'HandWeapon') then return 'weapons' end
  if instanceof(it,'Clothing') then return 'clothing' end
  if instanceof(it,'Food') then return 'food' end
  if instanceof(it,'InventoryContainer') then return 'bags' end
 end
 local dc=get(it,'getDisplayCategory');if dc then local c=DISPLAY[tostring(dc)];if c then return c end end
 return 'other'
end
local function r3(v) v=tonumber(v);if not v or v~=v or v==math.huge or v==-math.huge then return nil end;return math.floor(v*1000+.5)/1000 end
-- a weapon's stat getters and setters (M.Snap keeps them, M.Restore puts them back exactly)
M.WSET={{'getMinDamage','setMinDamage'},{'getMaxDamage','setMaxDamage'},{'getCriticalChance','setCriticalChance'},{'getCriticalDamageMultiplier','setCriticalDamageMultiplier'},
 {'getMaxRange','setMaxRange'},{'getBaseSpeed','setBaseSpeed'},{'getMaxHitCount','setMaxHitCount'},{'getMaxAmmo','setMaxAmmo'},{'getHitChance','setHitChance'},
 {'getRecoilDelay','setRecoilDelay'},{'getReloadTime','setReloadTime'},{'getAimingTime','setAimingTime'},{'getMinRange','setMinRange'},{'getMinAngle','setMinAngle'}}
-- the stats a card keeps: {key, getter} (a getter the item does not have is skipped)
M.STATS={
 weapons={{'dmin','getMinDamage'},{'dmax','getMaxDamage'},{'crit','getCriticalChance'},{'critx','getCriticalDamageMultiplier'},{'range','getMaxRange'},
  {'speed','getBaseSpeed'},{'hits','getMaxHitCount'},{'mag','getMaxAmmo'},{'hit','getHitChance'},{'recoil','getRecoilDelay'},{'reload','getReloadTime'},{'aim','getAimingTime'}},
 clothing={{'bite','getBiteDefense'},{'scratch','getScratchDefense'},{'bullet','getBulletDefense'},{'ins','getInsulation'},{'wind','getWindresistance'},
  {'water','getWaterResistance'},{'run','getRunSpeedModifier'},{'combat','getCombatSpeedModifier'},{'holes','getHolesNumber'},{'patches','getPatchesNumber'},{'blood','getBloodlevel'},{'dirt','getDirtyness'},{'wet','getWetness'}},
 bags={{'cap','getCapacity'},{'wr','getWeightReduction'}},
}
-- what a listing shows of its item, with its exact values (made when it is listed; plain data for every PDA)
function M.Card(it,s)
 local d={t=s.t,name=s.name,cat=M.Cat(it)}
 pcall(function() d.n=tostring(it:getDisplayName()) end)
 local c,cm=tonumber(get(it,'getCondition')),tonumber(get(it,'getConditionMax'))
 if c and cm and cm>0 then d.cv=c;d.cm=cm;d.c=math.floor(c/cm*100+.5) end
 if s.u then d.u=math.floor(s.u*100+.5) end
 if s.am then d.am=s.am end
 if s.rep then d.rep=s.rep end
 d.w=r3(get(it,'getActualWeight') or get(it,'getWeight'))
 local md=s.md or {}
 local f=tonumber(md.PRPGEForge);if f and f>0 then d.f=math.floor(f) end
 if type(md.PRPGEForgePerks)=='table' then local pk={};for k,v in pairs(md.PRPGEForgePerks) do if type(v)=='string' then pk[tostring(k)]=v end end;d.pk=pk end
 d.wp=s.wp and #s.wp or nil
 local st={}
 for _,e in ipairs(M.STATS[d.cat] or {}) do local v=r3(get(it,e[2]));if v then st[e[1]]=v end end
 d.st=st
 if d.cat=='food' then
  local age,off,offmax=tonumber(s.age or get(it,'getAge')),tonumber(get(it,'getOffAge')),tonumber(get(it,'getOffAgeMax'))
  if get(it,'isRotten')==true or (age and offmax and offmax>0 and age>=offmax) then d.fresh='rotten' elseif age and off and off>0 and age>=off then d.fresh='stale' elseif off and off>0 and off<1000000 then d.fresh='fresh' end
 end
 return d
end
-- the same item? (a card of the original and one of the item made again for the buyer): every value within 0.01
local function close(a,b) if a==nil and b==nil then return true end;if a==nil or b==nil then return false end;return math.abs(a-b)<=.01*math.max(1,math.abs(a)) end
function M.Same(a,b)
 if type(a)~='table' or type(b)~='table' then return false,'card' end
 for _,k in ipairs({'cv','cm','u','am','f','rep','wp'}) do if not close(tonumber(a[k]),tonumber(b[k])) then return false,k end end
 local sa,sb=a.st or {},b.st or {}
 for k,v in pairs(sa) do if not close(v,sb[k]) then return false,k end end
 for k,v in pairs(sb) do if not close(sa[k],v) then return false,k end end
 return true
end
-- the listing fee (user: by the item's weight): a base plus a price a weight unit, whole dollars
function M.Fee(w,base,kg) w=math.max(0,tonumber(w) or 0);return math.max(0,math.floor((tonumber(base) or 5)+(tonumber(kg) or 10)*w+.5)) end
PRPGE_PawnMarketData=M
return M
