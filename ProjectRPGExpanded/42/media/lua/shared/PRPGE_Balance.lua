-- One budget for ordinary contributions and a separate permanent budget.
local B={RUN_SPEED_CAP=.08,RUN_ENDURANCE_CAP=.35,XP_CAP=.30,FIREARM_DAMAGE_CAP=.40,MELEE_DAMAGE_CAP=.40,HEALING_CAP=.50,CARRY_CAP=.60,REGEN_CAP=.50,LOOT_CAP=.15,AMMO_CAP=.06,GUN_CAP=.02}
B.CAPS={reloadSave=.45,swingSave=.45,shortBladeSwingSave=.40,treatmentSpeed=.45,
 craftTime=.45,vehicleTime=.45,transfer=.45,partRepair=.45,engineRepair=.45,generatorRepair=.45,
 failureSave=.25,bandageDuration=.45,fatigueSave=.35,hungerSave=.35,thirstSave=.35,
 wetSave=.35,panicSave=.50,batterySave=.35,painSave=.45,stressSave=.40,foodSicknessSave=.35,
 commonSupply=.08,medicalSupply=.08,materialSupply=.10,foodSupply=.08,ammoSupply=.08,gunSupply=.0015}
-- v0.10.89: the node rework's fields (times: a reduction; finds and yields: a chance).
B.CAPS.magazineTime=.50
B.CAPS.forageTime=.50
B.CAPS.butcherTime=.50
B.CAPS.trapTime=.50
B.CAPS.hotwireTime=.50
B.CAPS.buildTime=.50
B.CAPS.dismantleTime=.50
B.CAPS.tailorTime=.50
B.CAPS.chopTime=.50
B.CAPS.barricadeTime=.50
B.CAPS.genFuelSave=.45;B.CAPS.patientCare=.45;B.CAPS.scrapYield=.50
B.CAPS.medicalFind=.25;B.CAPS.foodFind=.25;B.CAPS.toolFind=.25;B.CAPS.lootFind=.20
function B.PermanentCap(field)
 if field=='axeDamage' or field=='bluntDamage' or field=='firearmDamage' or field=='carry' then return .60 end
 if field:sub(-6)=='Damage' then return .60 end   -- v0.10.89: every weapon family
 if field:sub(-4)=='Find' then return .06 end
 if field=='runSpeed' then return .06 end
 if field=='gunSupply' then return .0005 end
 if field:sub(-6)=='Supply' then return .04 end
 return .30
end
function B.Limited(value,nodes,key,field)
 local A=require 'PRPGE_AscensionCore';local extra=0
 if type(field)=='table' then for _,f in ipairs(field) do extra=extra+A.PermanentBonus(nodes,f) end
 else extra=A.PermanentBonus(nodes,field or '') end
 return math.min(B[key] or 0,math.max(0,(tonumber(value) or 0)-extra))+math.min(B.PermanentCap(type(field)=='string' and field or ''),extra)
end
function B.Field(value,nodes,field)
 local extra=require('PRPGE_AscensionCore').PermanentBonus(nodes,field)
 return math.min(B.CAPS[field] or .50,math.max(0,(tonumber(value) or 0)-extra))+math.min(B.PermanentCap(field),extra)
end
function B.XP(value,nodes,field) return B.Limited(value,nodes,'XP_CAP',field) end
return B
