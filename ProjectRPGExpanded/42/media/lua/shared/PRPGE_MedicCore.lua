-- v0.10.18: restrained early rewards; later specialization and mastery retain value.
-- Project RPG Expanded v0.10.0: Medic. Canonical effect definitions and UI lines.
-- Every fraction is a real gameplay coefficient, not an XP level or trait point.
local M={}
M.PREFIX='PRPGE_MD_'
M.REWARDS=require('PRPGE_NodeRework').CLASSES.MD
local roman={'I','II','III','IV','V','VI','VII','VIII','IX','X','XI','XII'}
function M.Has(nodes,i)
 return type(nodes)=='table' and nodes[M.PREFIX..string.format('%02d',i)]==true
end
function M.Totals(nodes)
 local result={firstAidXP=0,painSave=0,bandageDuration=0,healthRecovery=0,
               stressSave=0,foodSicknessSave=0,treatmentSpeed=0,panicSave=0}
 for i=1,12 do
  if M.Has(nodes,i) then
   for _,r in ipairs(M.REWARDS[i]) do
    result[r.field]=(result[r.field] or 0)+r.value
   end
  end
 end
 require('PRPGE_FirstRingCore').AddClassTotals(nodes,'MD',result)
 return result
end
function M.SkillLines(nodes,skill)
 if skill~='firstaid' then return {} end
 local lines={}
 for i=1,12 do
  if M.Has(nodes,i) then
   for _,r in ipairs(M.REWARDS[i]) do
    lines[#lines+1]='Medic '..roman[i]..'  '..r.text
   end
  end
 end
 return lines
end
function M.GetPlayerTotals(player)
 local V=require 'PRPGE_VanguardCore'
 return M.Totals(V.GetNodes(player))
end
-- Cache immutable calculations; callers receive their own mutable result.
local Cache=require 'PRPGE_NodeCache'
local calculateTotals=M.Totals
M.Totals=function(nodes)
 return Cache.Copy(Cache.Memo(nodes,'totals_Medic',function() return calculateTotals(nodes) end))
end
return M
