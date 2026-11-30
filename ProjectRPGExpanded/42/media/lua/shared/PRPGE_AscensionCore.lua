local D=require 'PRPGE_NodeRework'
local A={DEFS={},ORDER={}}
for _,group in ipairs({D.HYBRIDS,D.PRESTIGE}) do for id,def in pairs(group) do A.DEFS[id]=def;A.ORDER[#A.ORDER+1]=id end end
table.sort(A.ORDER)
A.RETIRED={
 ['PRPGE_PP_ST_GS_01']=true,
 ['PRPGE_PP_ST_GS_03']=true,
 ['PRPGE_PP_GS_RC_01']=true,
 ['PRPGE_PP_GS_RC_03']=true,
 ['PRPGE_PP_RC_CM_01']=true,
 ['PRPGE_PP_RC_CM_03']=true,
 ['PRPGE_PP_CM_WM_01']=true,
 ['PRPGE_PP_CM_WM_03']=true,
 ['PRPGE_PP_WM_FE_01']=true,
 ['PRPGE_PP_WM_FE_03']=true,
 ['PRPGE_PP_FE_SW_01']=true,
 ['PRPGE_PP_FE_SW_03']=true,
 ['PRPGE_PP_SW_MR_01']=true,
 ['PRPGE_PP_SW_MR_03']=true,
 ['PRPGE_PP_MR_ST_01']=true,
 ['PRPGE_PP_MR_ST_03']=true,
}

function A.Rank(state) return math.max(0,math.floor(tonumber((state.prestige or {}).rank) or 0)) end
function A.Points(state) return math.max(0,math.floor(tonumber((state.prestige or {}).points) or 0)) end
-- v0.10.92: a prestige profession needs the Masteries of BOTH hybrids next to it and is activated directly
-- (the profession stays, everything else resets); no separate reset and no points.
local function owned(state,id) return ((state.prestige or {}).nodes or {})[id]==true end
function A.Reached(state,id)
 local def=A.DEFS[id];local nodes=state.nodes or {}
 return def~=nil and def.kind=='prestige' and nodes['PRPGE_'..def.left..'_HY_06']==true and nodes['PRPGE_'..def.right..'_HY_06']==true
end
function A.CanBuy(state,id)
 if not require('PRPGE_Settings').Get('PrestigeEnabled') then return false end
 return A.Reached(state,id) and not owned(state,id)
end
-- A prestige point earned before v0.10.92 (its reset was already done): spent on a profession next to a hybrid Mastery.
function A.CanBuyLegacy(state,id)
 if not require('PRPGE_Settings').Get('PrestigeEnabled') then return false end
 local def=A.DEFS[id];local nodes=state.nodes or {}
 return def~=nil and def.kind=='prestige' and A.Points(state)>0 and not owned(state,id)
  and (nodes['PRPGE_'..def.left..'_HY_06']==true or nodes['PRPGE_'..def.right..'_HY_06']==true)
end
-- Something can be activated now (the PDA highlights the prestige key).
function A.HasFinal(state)
 for _,id in ipairs(A.ORDER) do if A.CanBuy(state,id) or A.CanBuyLegacy(state,id) then return true end end
 return false
end
function A.AddClassTotals(nodes,code,total)
 if type(nodes)~='table' then return total end
 for _,id in ipairs(A.ORDER) do
  if nodes[id]==true then for _,r in ipairs(A.DEFS[id].rewards) do
   if r.owner==code then total[r.field]=(total[r.field] or 0)+r.value end
  end end
 end
 return total
end
local Cache=require 'PRPGE_NodeCache'
function A.PermanentBonus(nodes,field)
 local totals=Cache.Memo(nodes,'permanent',function()
  local sums={}
  for _,id in ipairs(A.ORDER) do
   if A.DEFS[id].kind=='prestige' and (nodes or {})[id]==true then
    for _,r in ipairs(A.DEFS[id].rewards) do sums[r.field]=(sums[r.field] or 0)+r.value end
   end
  end
  return sums
 end)
 return totals[field] or 0
end
function A.SkillLines(nodes,skill)
 local L=require 'PRPGE_Localization';local lines={}
 for _,id in ipairs(A.ORDER) do if (nodes or {})[id]==true then
  for _,r in ipairs(A.DEFS[id].rewards) do
   local matches=r.skill==skill
   for _,s in pairs(r.skills or {}) do if s==skill then matches=true end end
   if matches then lines[#lines+1]=L.NodeTitle(id)..'  '..r.text end
  end
 end end
 return lines
end
function A.BenefitLines(id)
 local L=require 'PRPGE_Localization';local fields={};local order={}
 for _,r in ipairs((A.DEFS[id] or {}).rewards or {}) do
  if not fields[r.field] then fields[r.field]={value=0,text=r.text};order[#order+1]=r.field end
  fields[r.field].value=fields[r.field].value+r.value
 end
 local lines={}
 for _,field in ipairs(order) do
  local r=fields[field]
  local line=r.text:gsub('^([%+%-])[%d%.]+%%',function(sign) return sign..string.format('%g',r.value*100)..'%' end)
  lines[#lines+1]=L.Reward(line)
 end
 return lines
end
return A
