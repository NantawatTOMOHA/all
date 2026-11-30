-- v0.10.18: restrained early rewards; later specialization and mastery retain value.
-- Project RPG Expanded 0.9.9 Shadow skill definitions.
-- All fractions correspond to real intended values used by effect handlers.
local S={}
S.PREFIX='PRPGE_SH_'
S.REWARDS=require('PRPGE_NodeRework').CLASSES.SH
local numerals={'I','II','III','IV','V','VI','VII','VIII','IX','X','XI','XII'}
function S.Has(nodes,index)
  return type(nodes)=='table' and nodes[S.PREFIX..string.format('%02d',index)]==true
end
function S.Totals(nodes)
  local total={}
  for i=1,12 do
    if S.Has(nodes,i) then
      for _,reward in ipairs(S.REWARDS[i]) do
        total[reward.field]=(total[reward.field] or 0)+reward.value
      end
    end
  end
 require('PRPGE_FirstRingCore').AddClassTotals(nodes,'SH',total)
  return total
end
function S.SkillLines(nodes,skill)
  local lines={}
  for i=1,12 do
    if S.Has(nodes,i) then
      for _,reward in ipairs(S.REWARDS[i]) do
        for _,location in ipairs(reward.skills) do
          if location==skill then
            lines[#lines+1]='Shadow '..numerals[i]..'  '..reward.text
            break
          end
        end
      end
    end
  end
  return lines
end
function S.IsShortBlade(weapon)
  if not weapon or not WeaponCategory or not WeaponCategory.SMALL_BLADE then return false end
  if not weapon.isOfWeaponCategory or not weapon.isRanged then return false end
  local ok,result=pcall(function()
    return not weapon:isRanged() and weapon:isOfWeaponCategory(WeaponCategory.SMALL_BLADE)
  end)
  return ok and result==true
end
function S.IsRunning(player)
  if not player or not player.getVehicle or player:getVehicle() then return false end
  local ok,running=pcall(function()
    return (player.IsRunning and player:IsRunning()) or (player.isSprinting and player:isSprinting()) or false
  end)
  return ok and running==true
end
-- Cache immutable calculations; callers receive their own mutable result.
local Cache=require 'PRPGE_NodeCache'
local calculateTotals=S.Totals
S.Totals=function(nodes)
 return Cache.Copy(Cache.Memo(nodes,'totals_Shadow',function() return calculateTotals(nodes) end))
end
return S
