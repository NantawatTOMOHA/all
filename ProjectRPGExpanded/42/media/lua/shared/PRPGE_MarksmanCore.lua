-- v0.10.18: restrained early rewards; later specialization and mastery retain value.
-- Project RPG Expanded v0.10.1: Marksman canonical gameplay and tooltip values.
local M={PREFIX='PRPGE_MK_',REWARDS={}}
M.REWARDS=require('PRPGE_NodeRework').CLASSES.MK
local numerals={'I','II','III','IV','V','VI','VII','VIII','IX','X','XI','XII'}
function M.Has(nodes,i)
 return type(nodes)=='table' and nodes[M.PREFIX..string.format('%02d',i)]==true
end
function M.Totals(nodes)
 local total={aimingXP=0,reloadingXP=0,panicSave=0,firearmDamage=0,nimbleXP=0,reloadSave=0}
 for i=1,12 do
  if M.Has(nodes,i) then
   for _,reward in ipairs(M.REWARDS[i]) do
    total[reward.field]=(total[reward.field] or 0)+reward.value
   end
  end
 end
 require('PRPGE_FirstRingCore').AddClassTotals(nodes,'MK',total)
 return total
end
function M.SkillLines(nodes,skill)
 local lines={}
 for i=1,12 do
  if M.Has(nodes,i) then
   for _,reward in ipairs(M.REWARDS[i]) do
    for _,which in ipairs(reward.skills) do
     if which==skill then
      lines[#lines+1]='Marksman '..numerals[i]..'  '..reward.text
      break
     end
    end
   end
  end
 end
 return lines
end
function M.IsFirearm(weapon)
 if not weapon or not weapon.isRanged then return false end
 local ok,ranged=pcall(function() return weapon:isRanged() end)
 if not ok or not ranged then return false end
 -- Avoid extending future crossbows or other ranged non-firearms.
 if not weapon.getAmmoType or not weapon.getMagazineType then return false end
 local good,ammo,mag=pcall(function() return weapon:getAmmoType(),weapon:getMagazineType() end)
 return good and (ammo~=nil or mag~=nil)
end
-- Cache immutable calculations; callers receive their own mutable result.
local Cache=require 'PRPGE_NodeCache'
local calculateTotals=M.Totals
M.Totals=function(nodes)
 return Cache.Copy(Cache.Memo(nodes,'totals_Marksman',function() return calculateTotals(nodes) end))
end
return M
