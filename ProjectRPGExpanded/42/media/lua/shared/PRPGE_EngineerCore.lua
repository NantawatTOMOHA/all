-- v0.10.18: restrained early rewards; later specialization and mastery retain value.
-- Project RPG Expanded v0.10.12: Engineer's canonical rewards and gameplay calculations.
-- Single source for server/client totals, short node tooltips and Skills panel.
local E={PREFIX='PRPGE_EN_'}
E.REWARDS=require('PRPGE_NodeRework').CLASSES.EN
local numerals={'I','II','III','IV','V','VI','VII','VIII','IX','X','XI','XII'}
function E.Has(nodes,i)
 return type(nodes)=='table' and nodes[E.PREFIX..string.format('%02d',i)]==true
end
function E.Totals(nodes)
 local t={mechanicsXP=0,electricalXP=0,vehicleTime=0,weldingXP=0,partRepair=0,
          engineRepair=0,structureHP=0,carpentryXP=0,generatorRepair=0,
          failureSave=0,craftTime=0}
 for i=1,12 do
  if E.Has(nodes,i) then
   for _,b in ipairs(E.REWARDS[i]) do t[b.field]=(t[b.field] or 0)+b.value end
  end
 end
 require('PRPGE_FirstRingCore').AddClassTotals(nodes,'EN',t)
 return t
end
function E.PlayerTotals(player)
 local V=require 'PRPGE_VanguardCore'
 return E.Totals(V.GetNodes(player))
end
function E.SkillLines(nodes,skill)
 local out={}
 for i=1,12 do
  if E.Has(nodes,i) then
   for _,b in ipairs(E.REWARDS[i]) do
    if b.skill==skill then out[#out+1]='Engineer '..numerals[i]..'  '..b.text end
   end
  end
 end
 return out
end
-- Return exactly a bounded expected-percentage uplift to a positive *observed*
-- successful vanilla condition repair. Stochastic rounding prevents low integer
-- repairs from always losing fractions, without exceeding the condition cap.
function E.BonusCondition(old,new,rate,cap,rand)
 old=tonumber(old);new=tonumber(new);rate=tonumber(rate) or 0
 if not old or not new or new<=old or rate<=0 then return new end
 cap=tonumber(cap) or 100
 local expected=(new-old)*math.min(.75,math.max(0,rate))
 local whole=math.floor(expected)
 local fractional=expected-whole
 if fractional>0 and ((rand or math.random)() < fractional) then whole=whole+1 end
 return math.min(cap,new+whole)
end
function E.ModifiedTime(t,rate)
 t=tonumber(t)
 if not t or t<=1 or t<0 then return t end
 return math.max(1,math.floor(t*(1-math.min(.75,math.max(0,tonumber(rate) or 0)))+0.5))
end
-- Cache immutable calculations; callers receive their own mutable result.
local Cache=require 'PRPGE_NodeCache'
local calculateTotals=E.Totals
E.Totals=function(nodes)
 return Cache.Copy(Cache.Memo(nodes,'totals_Engineer',function() return calculateTotals(nodes) end))
end
return E
