-- v0.10.18: restrained early rewards; later specialization and mastery retain value.
-- Project RPG Expanded v0.10.13: Tactician reward definitions.
-- Skill tooltips and gameplay read from these same values.
local Balance=require 'PRPGE_Balance'
local T={PREFIX='PRPGE_TC_'}
T.REWARDS=require('PRPGE_NodeRework').CLASSES.TC
local romans={'I','II','III','IV','V','VI','VII','VIII','IX','X','XI','XII'}
function T.Has(nodes,index)
 return type(nodes)=='table' and nodes[T.PREFIX..string.format('%02d',index)]==true
end
function T.Totals(nodes)
 local total={trackingXP=0,reloadingXP=0,aimingXP=0,nimbleXP=0,
              electricalXP=0,maintenanceXP=0,mechanicsXP=0,
              ammoChance=0,gunChance=0,panicSave=0,firearmDamage=0,batterySave=0}   -- v0.10.85: device battery life
 for i=1,12 do
  if T.Has(nodes,i) then
   for _,bonus in ipairs(T.REWARDS[i]) do
    total[bonus.field]=(total[bonus.field] or 0)+bonus.value
   end
  end
 end

 require('PRPGE_FirstRingCore').AddClassTotals(nodes,'TC',total)
 -- Absolute class limits are important: no +30% chance to discover ammo.
 total.ammoChance=math.min(Balance.AMMO_CAP,total.ammoChance)
 total.gunChance=math.min(Balance.GUN_CAP,total.gunChance)
 return total
end
function T.PlayerTotals(player)
 local V=require 'PRPGE_VanguardCore'
 return T.Totals(V.GetNodes(player))
end
function T.SkillLines(nodes,skill)
 local lines={}
 for i=1,12 do
  if T.Has(nodes,i) then
   for _,bonus in ipairs(T.REWARDS[i]) do
    if bonus.skill==skill then
     lines[#lines+1]='Tactician '..romans[i]..'  '..bonus.text
    end
   end
  end
 end
 return lines
end
-- Only loose rounds, not entire crates of ammo, are possible bonus items.
-- Player must actually obtain one matching round or ammo box from world loot.
T.AMMO={
 ['Base.Bullets9mm']='Base.Bullets9mm',
 ['Base.Bullets9mmBox']='Base.Bullets9mm',
 ['Base.Bullets45']='Base.Bullets45',
 ['Base.Bullets45Box']='Base.Bullets45',
 ['Base.Bullets44']='Base.Bullets44',
 ['Base.Bullets44Box']='Base.Bullets44',
 ['Base.Bullets38']='Base.Bullets38',
 ['Base.Bullets38Box']='Base.Bullets38',
 ['Base.Bullets357']='Base.Bullets357',
 ['Base.Bullets357Box']='Base.Bullets357',
 ['Base.ShotgunShells']='Base.ShotgunShells',
 ['Base.ShotgunShellsBox']='Base.ShotgunShells',
 ['Base.556Bullets']='Base.556Bullets',
 ['Base.556Box']='Base.556Bullets',
 ['Base.308Bullets']='Base.308Bullets',
 ['Base.308Box']='Base.308Bullets',
 ['Base.3030Bullets']='Base.3030Bullets',
 ['Base.3030Box']='Base.3030Bullets',
}
-- Avoid copying rare military / automatic guns. Firearm duplication, if any,
-- preserves at most the looted item's physical condition after spawning.
T.COMMON_GUNS={
 ['Base.Pistol']=true,['Base.Pistol2']=true,['Base.Pistol3']=true,
 ['Base.Revolver_Short']=true,['Base.Revolver']=true,
 ['Base.Revolver_Long']=true,['Base.VarmintRifle']=true,
 ['Base.HuntingRifle']=true,['Base.Shotgun']=true,
 ['Base.DoubleBarrelShotgun']=true,
}
function T.RewardFor(itemType,totals,kind)
 if kind=='ammo' then
  return T.AMMO[itemType],math.min(Balance.AMMO_CAP,totals.ammoChance or 0)
 elseif kind=='gun' and T.COMMON_GUNS[itemType] then
  return itemType,math.min(Balance.GUN_CAP,totals.gunChance or 0)
 end
 return nil,0
end
-- Cache immutable calculations; callers receive their own mutable result.
local Cache=require 'PRPGE_NodeCache'
local calculateTotals=T.Totals
T.Totals=function(nodes)
 return Cache.Copy(Cache.Memo(nodes,'totals_Tactician',function() return calculateTotals(nodes) end))
end
return T
