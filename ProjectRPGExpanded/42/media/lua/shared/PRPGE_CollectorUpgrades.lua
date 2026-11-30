-- Extend the original synchronous getProbability -> boost call pair.
-- Original APIs keep numeric returns; the original handlers still roll once.
local U={}
local Evil=require 'RPG_Shared_EvilDropChance'
local Find=require 'RPG_Shared_ItemFindChance'
local defs={Evil_Blood={'BloodCollector','Blood',1},Evil_Soul={'SoulCollector','Soul',.1},
 Evil_Sacrifice={'SacrificeCollector','Sacrifice',.025}}
function U.Percent(key,nodes)
 local base=Evil.getPercent(key);local d=defs[key];nodes=nodes or {}
 if not d or base<=0 or nodes[d[1]]~=true then return base end
 if nodes['PRPGE_'..d[2]..'Chance1']==true then
  base=base+d[3]
  if nodes['PRPGE_'..d[2]..'Chance2']==true then base=base+d[3] end
 end
 return math.min(100,base)
end
if not Evil._PRPGE_UPGRADES_26 then
 local probability=Evil.getProbability;local boost=Find.boost
 local pendingKey,pendingValue
 Evil.getProbability=function(key,player)
  pendingKey=nil;pendingValue=nil
  if player then
   local md=player.getModData and player:getModData();return U.Percent(key,md and md.RPGSkillTree and md.RPGSkillTree.nodes)/100
  end
  local value=probability(key)
  -- All four supplied native call sites immediately pass this to Find.boost,
  -- which supplies the actual player; there is no event, yield or second roll.
  pendingKey=key;pendingValue=value;return value
 end
 Find.boost=function(chance,player)
  local key,value=pendingKey,pendingValue;pendingKey=nil;pendingValue=nil
  if key and chance==value and defs[key] then
   local md=player and player.getModData and player:getModData()
   chance=U.Percent(key,md and md.RPGSkillTree and md.RPGSkillTree.nodes)/100
  end
  return boost(chance,player)
 end
 Evil._PRPGE_UPGRADES_26=true
end
return U
