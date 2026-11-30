-- Display-only localization. Gameplay reward tables stay unchanged.
local L={}
local phrases={
 ["Aiming XP"]="UI_PRPGE_Reward_001",
 ["Ammo Discovery Chance"]="UI_PRPGE_Reward_002",
 ["Axe / Long Blunt Damage"]="UI_PRPGE_Reward_003",
 ["Axe Damage"]="UI_PRPGE_Reward_004",
 ["Axe XP"]="UI_PRPGE_Reward_005",
 ["Bandage Duration"]="UI_PRPGE_Reward_006",
 ["Carpentry XP"]="UI_PRPGE_Reward_007",
 ["Carrying Capacity"]="UI_PRPGE_Reward_008",
 ["Common Loot Chance"]="UI_PRPGE_Reward_009",
 ["Electrical XP"]="UI_PRPGE_Reward_010",
 ["Endurance Regeneration"]="UI_PRPGE_Reward_011",
 ["Engine Repair Effectiveness"]="UI_PRPGE_Reward_012",
 ["Failed Vehicle Installation Damage"]="UI_PRPGE_Reward_013",
 ["Farming XP"]="UI_PRPGE_Reward_014",
 ["Fatigue Accumulation"]="UI_PRPGE_Reward_015",
 ["Firearm Damage"]="UI_PRPGE_Reward_016",
 ["Firearm Discovery Chance"]="UI_PRPGE_Reward_017",
 ["Firearm Reload Time"]="UI_PRPGE_Reward_018",
 ["First Aid XP"]="UI_PRPGE_Reward_019",
 ["Fishing XP"]="UI_PRPGE_Reward_020",
 ["Fitness XP"]="UI_PRPGE_Reward_021",
 ["Food / Medical Loot Chance"]="UI_PRPGE_Reward_022",
 ["Food Sickness Accumulation"]="UI_PRPGE_Reward_023",
 ["Foraging XP"]="UI_PRPGE_Reward_024",
 ["Generator Repair Effectiveness"]="UI_PRPGE_Reward_025",
 ["Health Recovery"]="UI_PRPGE_Reward_026",
 ["Hunger Accumulation"]="UI_PRPGE_Reward_027",
 ["Inventory Transfer Time"]="UI_PRPGE_Reward_028",
 ["Lightfooted XP"]="UI_PRPGE_Reward_029",
 ["Long Blunt Damage"]="UI_PRPGE_Reward_030",
 ["Long Blunt XP"]="UI_PRPGE_Reward_031",
 ["Loot Chance"]="UI_PRPGE_Reward_032",
 ["Maintenance XP"]="UI_PRPGE_Reward_033",
 ["Mechanics XP"]="UI_PRPGE_Reward_034",
 ["Medical Treatment Time"]="UI_PRPGE_Reward_035",
 ["Melee Attack Endurance Cost"]="UI_PRPGE_Reward_036",
 ["Natural Health Recovery"]="UI_PRPGE_Reward_037",
 ["Nimble XP"]="UI_PRPGE_Reward_038",
 ["Pain Accumulation"]="UI_PRPGE_Reward_039",
 ["Panic Accumulation"]="UI_PRPGE_Reward_040",
 ["Reloading XP"]="UI_PRPGE_Reward_041",
 ["Running Endurance Cost"]="UI_PRPGE_Reward_042",
 ["Running Speed"]="UI_PRPGE_Reward_043",
 ["Salvaged Materials"]="UI_PRPGE_Reward_044",
 ["Salvaging Tool Condition Loss"]="UI_PRPGE_Reward_045",
 ["Short Blade Damage"]="UI_PRPGE_Reward_046",
 ["Short Blade Endurance Cost"]="UI_PRPGE_Reward_047",
 ["Short Blade XP"]="UI_PRPGE_Reward_048",
 ["Sneaking XP"]="UI_PRPGE_Reward_049",
 ["Sprinting XP"]="UI_PRPGE_Reward_050",
 ["Strength XP"]="UI_PRPGE_Reward_051",
 ["Stress Accumulation"]="UI_PRPGE_Reward_052",
 ["Structure Durability"]="UI_PRPGE_Reward_053",
 ["Tailoring XP"]="UI_PRPGE_Reward_054",
 ["Technical Crafting Time"]="UI_PRPGE_Reward_055",
 ["Thirst Accumulation"]="UI_PRPGE_Reward_056",
 ["Tracking XP"]="UI_PRPGE_Reward_057",
 ["Trapping XP"]="UI_PRPGE_Reward_058",
 ["Vehicle Maintenance Time"]="UI_PRPGE_Reward_059",
 ["Vehicle Part Repair Effectiveness"]="UI_PRPGE_Reward_060",
 ["Welding XP"]="UI_PRPGE_Reward_061",
 ["Wetness Accumulation"]="UI_PRPGE_Reward_062",
}
phrases["Axe XP"]="UI_PRPGE_Rework_axeXP"
phrases["Long Blunt XP"]="UI_PRPGE_Rework_bluntXP"
phrases["Melee Attack Endurance Cost"]="UI_PRPGE_Rework_swingSave"
phrases["Axe Damage"]="UI_PRPGE_Rework_axeDamage"
phrases["Long Blunt Damage"]="UI_PRPGE_Rework_bluntDamage"
phrases["Endurance Regeneration"]="UI_PRPGE_Rework_regen"
phrases["Carrying Capacity"]="UI_PRPGE_Rework_carry"
phrases["Carrying Capacity"]="UI_PRPGE_Rework_carryMaster"
phrases["Strength XP"]="UI_PRPGE_Rework_strengthXP"
phrases["Fitness XP"]="UI_PRPGE_Rework_fitnessXP"
phrases["Natural Health Recovery"]="UI_PRPGE_Rework_healthRecovery"
phrases["Aiming XP"]="UI_PRPGE_Rework_aimingXP"
phrases["Reloading XP"]="UI_PRPGE_Rework_reloadingXP"
phrases["Nimble XP"]="UI_PRPGE_Rework_nimbleXP"
phrases["Firearm Damage"]="UI_PRPGE_Rework_firearmDamage"
phrases["Panic Accumulation"]="UI_PRPGE_Rework_panicSave"
phrases["Firearm Reload Time"]="UI_PRPGE_Rework_reloadSave"
phrases["Sneaking XP"]="UI_PRPGE_Rework_sneakXP"
phrases["Device Battery Drain"]="UI_PRPGE_Rework_batterySave"   -- v0.10.85
phrases["Short Blade XP"]="UI_PRPGE_Rework_shortBladeXP"
phrases["Short Blunt XP"]="UI_PRPGE_Rework_smallBluntXP"   -- v0.10.98
-- v0.10.99: every skill
phrases["Long Blade XP"]="UI_PRPGE_Rework_longBladeXP"
phrases["Spear XP"]="UI_PRPGE_Rework_spearXP"
phrases["Carving XP"]="UI_PRPGE_Rework_carvingXP"
phrases["Glassmaking XP"]="UI_PRPGE_Rework_glassmakingXP"
phrases["Masonry XP"]="UI_PRPGE_Rework_masonryXP"
phrases["Cooking XP"]="UI_PRPGE_Rework_cookingXP"
phrases["Animal Care XP"]="UI_PRPGE_Rework_husbandryXP"
phrases["Butchering XP"]="UI_PRPGE_Rework_butcheringXP"
phrases["Blacksmithing XP"]="UI_PRPGE_Rework_blacksmithXP"
phrases["Pottery XP"]="UI_PRPGE_Rework_potteryXP"
phrases["Knapping XP"]="UI_PRPGE_Rework_knappingXP"
phrases["Short Blade Damage"]="UI_PRPGE_Rework_shortBladeDamage"
phrases["Short Blade Endurance Cost"]="UI_PRPGE_Rework_shortBladeSwingSave"
phrases["Lightfooted XP"]="UI_PRPGE_Rework_lightfootXP"
phrases["Sprinting XP"]="UI_PRPGE_Rework_sprintingXP"
phrases["Tracking XP"]="UI_PRPGE_Rework_trackingXP"
phrases["Running Speed"]="UI_PRPGE_Rework_runSpeed"
phrases["Running Endurance Cost"]="UI_PRPGE_Rework_runningEnduranceSave"
phrases["First Aid XP"]="UI_PRPGE_Rework_firstAidXP"
phrases["Bandage Duration"]="UI_PRPGE_Rework_bandageDuration"
phrases["Pain Accumulation"]="UI_PRPGE_Rework_painSave"
phrases["Stress Accumulation"]="UI_PRPGE_Rework_stressSave"
phrases["Food Sickness Accumulation"]="UI_PRPGE_Rework_foodSicknessSave"
phrases["Medical Treatment Time"]="UI_PRPGE_Rework_treatmentSpeed"
phrases["Fatigue Accumulation"]="UI_PRPGE_Rework_fatigueSave"
phrases["Foraging XP"]="UI_PRPGE_Rework_foragingXP"
phrases["Fishing XP"]="UI_PRPGE_Rework_fishingXP"
phrases["Trapping XP"]="UI_PRPGE_Rework_trappingXP"
phrases["Farming XP"]="UI_PRPGE_Rework_farmingXP"
phrases["Hunger Accumulation"]="UI_PRPGE_Rework_hungerSave"
phrases["Thirst Accumulation"]="UI_PRPGE_Rework_thirstSave"
phrases["Wetness Accumulation"]="UI_PRPGE_Rework_wetSave"
phrases["Mechanics XP"]="UI_PRPGE_Rework_mechanicsXP"
phrases["Electrical XP"]="UI_PRPGE_Rework_electricalXP"
phrases["Welding XP"]="UI_PRPGE_Rework_weldingXP"
phrases["Carpentry XP"]="UI_PRPGE_Rework_carpentryXP"
phrases["Vehicle Maintenance Time"]="UI_PRPGE_Rework_vehicleTime"
phrases["Vehicle Part Repair Effectiveness"]="UI_PRPGE_Rework_partRepair"
phrases["Engine Repair Effectiveness"]="UI_PRPGE_Rework_engineRepair"
phrases["Generator Repair Effectiveness"]="UI_PRPGE_Rework_generatorRepair"
phrases["Failed Vehicle Installation Damage"]="UI_PRPGE_Rework_failureSave"
phrases["Technical Crafting Time"]="UI_PRPGE_Rework_craftTime"
phrases["Maintenance XP"]="UI_PRPGE_Rework_maintenanceXP"
phrases["Tailoring XP"]="UI_PRPGE_Rework_tailoringXP"
phrases["Inventory Transfer Time"]="UI_PRPGE_Rework_transfer"
phrases["Common Supply Chance per Kill"]="UI_PRPGE_Rework_commonSupply"
phrases["Medical Supply Chance per Kill"]="UI_PRPGE_Rework_medicalSupply"
phrases["Technical Material Chance per Kill"]="UI_PRPGE_Rework_materialSupply"
phrases["Preserved Food Chance per Kill"]="UI_PRPGE_Rework_foodSupply"
phrases["Loose Ammunition Chance per Kill"]="UI_PRPGE_Rework_ammoSupply"
phrases["Serviceable Firearm Chance per Kill"]="UI_PRPGE_Rework_gunSupply"
phrases['Axe / Long Blunt Endurance Cost']='UI_PRPGE_Rework_swingSave'
-- v0.10.89: the node rework's phrases
phrases["Long Blunt Damage"]='UI_PRPGE_Rework_bluntDamage'
phrases["Axe Damage"]='UI_PRPGE_Rework_axeDamage'
phrases["Short Blade Damage"]='UI_PRPGE_Rework_shortBladeDamage'
phrases["Long Blade Damage"]='UI_PRPGE_Rework_longBladeDamage'
phrases["Short Blunt Damage"]='UI_PRPGE_Rework_shortBluntDamage'
phrases["Spear Damage"]='UI_PRPGE_Rework_spearDamage'
phrases["Axe / Long Blunt Endurance Cost"]='UI_PRPGE_Rework_swingSave'
phrases["Blade Endurance Cost"]='UI_PRPGE_Rework_shortBladeSwingSave'
phrases["Pistol & Revolver Damage"]='UI_PRPGE_Rework_pistolDamage'
phrases["Rifle Damage"]='UI_PRPGE_Rework_rifleDamage'
phrases["Precision Rifle Damage"]='UI_PRPGE_Rework_sniperDamage'
phrases["Assault Rifle Damage"]='UI_PRPGE_Rework_assaultDamage'
phrases["Carbine Damage"]='UI_PRPGE_Rework_carbineDamage'
phrases["Shotgun Damage"]='UI_PRPGE_Rework_shotgunDamage'
phrases["Firearm Reload Time"]='UI_PRPGE_Rework_reloadSave'
phrases["Magazine & Ammo Handling Time"]='UI_PRPGE_Rework_magazineTime'
phrases["Loose Ammunition Chance per Kill"]='UI_PRPGE_Rework_ammoSupply'
phrases["Panic Accumulation"]='UI_PRPGE_Rework_panicSave'
phrases["Stress Accumulation"]='UI_PRPGE_Rework_stressSave'
phrases["Pain Accumulation"]='UI_PRPGE_Rework_painSave'
phrases["Food Sickness Accumulation"]='UI_PRPGE_Rework_foodSicknessSave'
phrases["Endurance Regeneration"]='UI_PRPGE_Rework_regen'
phrases["Carrying Capacity"]='UI_PRPGE_Rework_carry'
phrases["Running Speed"]='UI_PRPGE_Rework_runSpeed'
phrases["Running Endurance Cost"]='UI_PRPGE_Rework_runningEnduranceSave'
phrases["Hunger Accumulation"]='UI_PRPGE_Rework_hungerSave'
phrases["Thirst Accumulation"]='UI_PRPGE_Rework_thirstSave'
phrases["Fatigue Accumulation"]='UI_PRPGE_Rework_fatigueSave'
phrases["Wetness Accumulation"]='UI_PRPGE_Rework_wetSave'
phrases["Device Battery Drain"]='UI_PRPGE_Rework_batterySave'
phrases["Generator Fuel Use"]='UI_PRPGE_Rework_genFuelSave'
phrases["Medical Treatment Time"]='UI_PRPGE_Rework_treatmentSpeed'
phrases["Bandage Duration"]='UI_PRPGE_Rework_bandageDuration'
phrases["Natural Health Recovery"]='UI_PRPGE_Rework_healthRecovery'
phrases["Healing When Treating Others"]='UI_PRPGE_Rework_patientCare'
phrases["Extra Medical Item Chance in Medical Containers"]='UI_PRPGE_Rework_medicalFind'
phrases["Foraging Time"]='UI_PRPGE_Rework_forageTime'
phrases["Butchering Time"]='UI_PRPGE_Rework_butcherTime'
phrases["Trap & Fishing Net Time"]='UI_PRPGE_Rework_trapTime'
phrases["Extra Food Chance in Kitchens"]='UI_PRPGE_Rework_foodFind'
phrases["Vehicle Maintenance Time"]='UI_PRPGE_Rework_vehicleTime'
phrases["Vehicle Part Repair Effectiveness"]='UI_PRPGE_Rework_partRepair'
phrases["Engine Repair Effectiveness"]='UI_PRPGE_Rework_engineRepair'
phrases["Generator Repair Effectiveness"]='UI_PRPGE_Rework_generatorRepair'
phrases["Technical Crafting Time"]='UI_PRPGE_Rework_craftTime'
phrases["Failed Vehicle Installation Damage"]='UI_PRPGE_Rework_failureSave'
phrases["Hotwiring Time"]='UI_PRPGE_Rework_hotwireTime'
phrases["Building Time"]='UI_PRPGE_Rework_buildTime'
phrases["Extra Tool & Material Chance in Workshops"]='UI_PRPGE_Rework_toolFind'
phrases["Inventory Transfer Time"]='UI_PRPGE_Rework_transfer'
phrases["Dismantling Time"]='UI_PRPGE_Rework_dismantleTime'
phrases["Extra Material Chance when Dismantling"]='UI_PRPGE_Rework_scrapYield'
phrases["Clothing Repair Time"]='UI_PRPGE_Rework_tailorTime'
phrases["Extra Item Chance in Any Container"]='UI_PRPGE_Rework_lootFind'
phrases["Tree Chopping Time"]='UI_PRPGE_Rework_chopTime'
phrases["Barricading Time"]='UI_PRPGE_Rework_barricadeTime'
phrases["Strength XP"]='UI_PRPGE_Rework_strengthXP'
phrases["Fitness XP"]='UI_PRPGE_Rework_fitnessXP'
phrases["Aiming XP"]='UI_PRPGE_Rework_aimingXP'
phrases["Reloading XP"]='UI_PRPGE_Rework_reloadingXP'
phrases["Nimble XP"]='UI_PRPGE_Rework_nimbleXP'
phrases["Sneaking XP"]='UI_PRPGE_Rework_sneakXP'
phrases["Lightfooted XP"]='UI_PRPGE_Rework_lightfootXP'
phrases["Running XP"]='UI_PRPGE_Rework_sprintingXP'
phrases["Tracking XP"]='UI_PRPGE_Rework_trackingXP'
phrases["Electrical XP"]='UI_PRPGE_Rework_electricalXP'
phrases["Maintenance XP"]='UI_PRPGE_Rework_maintenanceXP'
phrases["First Aid XP"]='UI_PRPGE_Rework_firstAidXP'
phrases["Foraging XP"]='UI_PRPGE_Rework_foragingXP'
phrases["Trapping XP"]='UI_PRPGE_Rework_trappingXP'
phrases["Farming XP"]='UI_PRPGE_Rework_farmingXP'
phrases["Mechanics XP"]='UI_PRPGE_Rework_mechanicsXP'
phrases["Tailoring XP"]='UI_PRPGE_Rework_tailoringXP'
function L.Get(key)
 if key=='BoxCost' then
  local n=require('PRPGE_Settings').Get('BoxSPCost')
  if not require('PRPGE_Settings').Get('BoxSPEnabled') then return getText('UI_PRPGE_ConfigDisabledShort') end
  do local okG,G=pcall(require,'PRPGE_BoxGate');local st=RPG_ClientState and RPG_ClientState.state   -- 1.0.12: a trader unlocked first
   if okG and type(G)=='table' and st and not G.Open(st) then return getText('UI_PRPGE_BoxNeedTraderShort') end end
  return string.format(getText(n==1 and 'UI_PRPGE_BoxPriceOne' or 'UI_PRPGE_BoxPriceMany'),n)
 end
 local full='UI_PRPGE_'..key
 local s=getText(full)
 return s~=full and s or key
end
function L.Class(code) return L.Get('Class_'..code) end
function L.Reward(text)
 if PRPGE_NodePower then text=PRPGE_NodePower.Text(text) end   -- v0.10.87: the real (multiplied) value
 local sign,phrase=string.match(text,'^([%+%-][%d%.]+%%%s*)(.+)$')
 if not phrase then return text end
 local key=phrases[phrase]
 return sign..(key and getText(key) or phrase)
end
function L.NodeTitle(id)
 local key='Tooltip_RPGSkillTree_'..id..'_1'
 return getText(key)
end
function L.NodeLines(id)
 local lines={}
 for i=1,16 do   -- v0.10.98: prestige has up to 10 rewards + its title
  local key='Tooltip_RPGSkillTree_'..id..'_'..i
  local value=getText(key)
  if not value or value==key then break end
  lines[#lines+1]=PRPGE_NodePower and PRPGE_NodePower.Text(value) or value   -- v0.10.87
 end
 return lines
end
return L
