local R={ORDER={},BY_ID=require('PRPGE_NodeRework').RINGS}
for id in pairs(R.BY_ID) do R.ORDER[#R.ORDER+1]=id end
table.sort(R.ORDER)
function R.AddClassTotals(nodes,code,total)
 if type(nodes)~='table' then return total end
 for _,id in ipairs(R.ORDER) do
  local def=R.BY_ID[id]
  if nodes[id]==true then
   for _,r in ipairs(def.rewards) do
    if r.owner==code then total[r.field]=(total[r.field] or 0)+r.value end
   end
  end
 end
 return require('PRPGE_AscensionCore').AddClassTotals(nodes,code,total)
end
-- Legacy additional totals are empty: every circle is already counted once
-- in its owning class. Old adapters can safely keep requesting this table.
function R.Totals(nodes) return {} end
function R.PlayerTotals(player)
 local V=require 'PRPGE_VanguardCore'
 return R.Totals(V.GetNodes(player))
end
function R.SkillLines(nodes,skill)
 local out={}
 if type(nodes)~='table' then return out end
 for _,id in ipairs(R.ORDER) do
  if nodes[id]==true then
   local def=R.BY_ID[id]
   for _,r in ipairs(def.rewards) do
    local matches=r.skill==skill
    for _,s in pairs(r.skills or {}) do if s==skill then matches=true end end
    if matches then out[#out+1]=def.title..'  '..r.text end
   end
  end
 end
 return out
end
-- Cache immutable calculations; callers receive their own mutable result.
local Cache=require 'PRPGE_NodeCache'
local calculateTotals=R.Totals
R.Totals=function(nodes)
 return Cache.Copy(Cache.Memo(nodes,'totals_FirstRing',function() return calculateTotals(nodes) end))
end
return R
