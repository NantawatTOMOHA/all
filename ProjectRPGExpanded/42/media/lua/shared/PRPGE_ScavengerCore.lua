-- v0.10.18: restrained early rewards; later specialization and mastery retain value.
-- Project RPG Expanded v0.10.11: Scavenger rewards, one source for effects and UI.
local Balance=require 'PRPGE_Balance'
local C={}
C.PREFIX='PRPGE_SC_'
C.REWARDS=require('PRPGE_NodeRework').CLASSES.SC
local roman={'I','II','III','IV','V','VI','VII','VIII','IX','X','XI','XII'}
function C.Has(nodes,i)
 return type(nodes)=='table' and nodes[C.PREFIX..string.format('%02d',i)]==true
end
function C.Totals(nodes)
 local result={loot=0,transfer=0,trackingXP=0,foodMedicalLoot=0,
              maintenanceXP=0,carry=0,salvage=0,tailoringXP=0,toolSave=0}
 for i=1,12 do
  if C.Has(nodes,i) then
   for _,reward in ipairs(C.REWARDS[i]) do
    result[reward.field]=(result[reward.field] or 0)+reward.value
   end
  end
 end
 require('PRPGE_FirstRingCore').AddClassTotals(nodes,'SC',result)
 return result
end
function C.SkillLines(nodes,skill)
 -- Non-skill Scavenger bonuses live under Tracking as the class information
 -- entry. XP/carry skills additionally appear where they are effective.
 local lines={}
 local mappings={trackingXP='tracking',maintenanceXP='maintenance',tailoringXP='tailoring',carry='strength'}
 for i=1,12 do
  if C.Has(nodes,i) then
   for _,reward in ipairs(C.REWARDS[i]) do
    local associated=mappings[reward.field] or 'tracking'
    if associated==skill then
     lines[#lines+1]='Scavenger '..roman[i]..'  '..reward.text
    end
   end
  end
 end
 return lines
end
function C.PlayerTotals(player)
 local V=require 'PRPGE_VanguardCore'
 return C.Totals(V.GetNodes(player))
end
-- Only pre-approved mundane goods can receive an extra loot roll.
-- The duplicated type MUST already exist in the found container and be
-- voluntarily transferred by the player. No free rare items or guns.
C.COMMON={
 ['Base.Nails']=true,['Base.Screws']=true,['Base.ScrapMetal']=true,
 ['Base.Twine']=true,['Base.Wire']=true,['Base.DuctTape']=true,
 ['Base.RippedSheets']=true,['Base.Thread']=true,['Base.Glue']=true,
 ['Base.Bandage']=true,['Base.AlcoholWipes']=true,
 ['Base.CannedBeans']=true,['Base.CannedCorn']=true,
 ['Base.CannedPeas']=true,['Base.CannedCarrots']=true,
}
C.FOODMED={
 ['Base.Bandage']=true,['Base.RippedSheets']=true,['Base.AlcoholWipes']=true,
 ['Base.CannedBeans']=true,['Base.CannedCorn']=true,
 ['Base.CannedPeas']=true,['Base.CannedCarrots']=true,
}
function C.ChanceForType(totals,itemType)
 if not C.COMMON[itemType] then return 0 end
 local p=totals.loot or 0
 if C.FOODMED[itemType] then p=p+(totals.foodMedicalLoot or 0) end
 return math.min(Balance.LOOT_CAP,math.max(0,p))
end
-- Cache immutable calculations; callers receive their own mutable result.
local Cache=require 'PRPGE_NodeCache'
local calculateTotals=C.Totals
C.Totals=function(nodes)
 return Cache.Copy(Cache.Memo(nodes,'totals_Scavenger',function() return calculateTotals(nodes) end))
end
return C
