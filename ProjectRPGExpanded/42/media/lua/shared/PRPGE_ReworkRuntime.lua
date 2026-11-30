-- One immutable reward aggregate per membership revision, shared by all modes.
local D=require 'PRPGE_NodeRework'
local Cache=require 'PRPGE_NodeCache'
local M={}
function M.Nodes(player)
 local md=player and player.getModData and player:getModData()
 return md and md.RPGSkillTree and md.RPGSkillTree.nodes or {}
end
-- Survivor PDA 1.0.4: M.TotalsShared = the cached totals themselves (read only!), for per-frame readers; M.Totals a copy.
function M.TotalsShared(nodes)
 return (Cache.Memo(nodes,'rework34',function()
  local totals={}
  local function add(rows) for _,r in ipairs(rows) do totals[r.field]=(totals[r.field] or 0)+r.value end end
  for code,stages in pairs(D.CLASSES) do for i,rows in pairs(stages) do
   if (nodes or {})[string.format('PRPGE_%s_%02d',code,i)]==true then add(rows) end
  end end
  for _,group in ipairs({D.RINGS,D.HYBRIDS,D.PRESTIGE}) do for id,def in pairs(group) do
   if (nodes or {})[id]==true then add(def.rewards) end
  end end
  return totals
 end))
end
function M.Totals(nodes) return Cache.Copy(M.TotalsShared(nodes)) end
return M
