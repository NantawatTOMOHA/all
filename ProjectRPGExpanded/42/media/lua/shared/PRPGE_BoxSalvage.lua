-- One existing catalog roll per credited kill; no extra drop observers.
local B={ROOT='PRPGE_BoxSalvager',FIRST='PRPGE_BoxChance1',SECOND='PRPGE_BoxChance2'}
function B.Bonus(nodes)
 nodes=nodes or {}
 if nodes[B.ROOT]~=true then return 0 end
 local extra=1
 if nodes[B.FIRST]==true then
  extra=extra+.5
  if nodes[B.SECOND]==true then extra=extra+.5 end
 end
 return extra
end
-- v0.10.101: Mystery Boxes drop from kills only for a survivor with this specialization
function B.Owns(nodes) return type(nodes)=='table' and nodes[B.ROOT]==true end
function B.PlayerOwns(player)
 local md=player and player.getModData and player:getModData()
 return B.Owns(md and md.RPGSkillTree and md.RPGSkillTree.nodes)
end
function B.PlayerBonus(player)
 local md=player and player.getModData and player:getModData()
 return B.Bonus(md and md.RPGSkillTree and md.RPGSkillTree.nodes)
end
function B.Multiplier(total,player)
 -- An editor-disabled pool stays disabled; retain custom-box relative odds.
 if total<=0 then return 1 end
 return 1+B.PlayerBonus(player)/total
end
return B
