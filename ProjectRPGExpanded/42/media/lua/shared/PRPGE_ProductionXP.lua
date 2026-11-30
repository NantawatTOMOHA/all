-- Observe real B42 results. No network endpoint accepts action/XP claims.
local X=require 'PRPGE_ActivityXP'
local Config=require 'PRPGE_Settings'
local Recipes=require 'PRPGE_ProductionRecipes'
local M={patched={},attempted={}}
local paths={ISHandcraftAction='Entity/TimedActions/',ISCraftAction='TimedActions/',ISChopTreeAction='TimedActions/',
 ISSeedActionNew='Farming/TimedActions/',ISWaterPlantAction='Farming/TimedActions/',ISFertilizeAction='Farming/TimedActions/',
 ISCurePlantAction='Farming/TimedActions/',ISHarvestPlantAction='Farming/TimedActions/',
 ISAddItemInRecipe='TimedActions/',ISPickupFishAction='TimedActions/Fishing/TimedActions/',ISCheckTrapAction='Traps/TimedActions/',ISForageAction='Foraging/'}
local function authority() return not (isClient and isClient()) end
local function call(o,key,...)
 if not o or not o[key] then return nil end
 local ok,a=pcall(o[key],o,...);if ok then return a end
end
local function num(o,key) local n=call(o,key);return type(n)=='number' and n==n and n or 0 end
local function size(list) return num(list,'size') end
local function data(o)
 local md=call(o,'getModData');if not md then return nil end
 if type(md.PRPGEProduction36)~='table' then md.PRPGEProduction36={} end
 return md.PRPGEProduction36
end
local function sync(o,p)
 if not (isServer and isServer()) then return end
 if call(o,'getContainer') and syncItemModData then syncItemModData(p,o)
 elseif o and o.transmitModData then o:transmitModData() end
end
local function once(o,key,p)
 local d=data(o);if not d or d[key] then return false end
 d[key]=true;sync(o,p);return true
end
local function inventory(p) return call(p,'getInventory') end
local function count(inv,kind)
 local items=call(inv,'getItems');local n=0
 for i=0,size(items)-1 do if call(items:get(i),'getFullType')==kind then n=n+1 end end
 return n
end
local function plant(a)
 local system=SFarmingSystem and SFarmingSystem.instance;if not system then return nil end
 if a.sq then return system:getLuaObjectOnSquare(a.sq) end
 if a.plant then return system:getLuaObjectAt(a.plant.x,a.plant.y,a.plant.z) end
end
local function plot(p)
 local obj=call(p,'getObject') or call(p,'getIsoObject')
 return call(obj,'getSquare') or call(p,'getSquare')
end
local function waterUses(item)
 local fluid=call(item,'getFluidContainer')
 if fluid then return num(fluid,'getAmount') end
 return num(item,'getCurrentUsesFloat')
end
local diseases={Aphids='aphidLvl',Slugs='slugsLvl',Flies='fliesLvl',Mildew='mildewLvl'}
local function farmBefore(a)
 local p=plant(a);if not p then return nil end
 local prop=farming_vegetableconf and farming_vegetableconf.props[p.typeOfSeed]
 local produce=prop and prop.vegetableName
 return {p=p,square=plot(p),state=p.state,water=p.waterLvl or 0,needed=p.waterNeeded or 50,
  fertilizer=p.fertilizer or 0,compost=p.compost or 0,health=p.health or 0,growth=p.nbOfGrow or 0,
  nextGrowing=p.nextGrowing,bonusYield=p.bonusYield==true,
  disease=diseases[a.cure] and (p[diseases[a.cure]] or 0) or 0,uses=waterUses(a.item),
  harvest=call(p,'canHarvest')==true,produce=produce,quantity=produce and count(inventory(a.character),produce) or 0,
  seedPresent=a.seed and call(inventory(a.character),'contains',a.seed)==true}
end
local function farmAfter(a,name,s)
 if not s or not s.square then return end
 local p=s.p;local key,reward
 if name=='ISSeedActionNew' then
  if s.state~='plow' or p.state=='plow' or not p.typeOfSeed or not s.seedPresent or call(inventory(a.character),'contains',a.seed)~=false then return end
  key='sow';reward='SowXP'
 elseif name=='ISHarvestPlantAction' then
  if not s.harvest or not s.produce or p.hasVegetable==true or count(inventory(a.character),s.produce)<=s.quantity then return end
  key='harvest';reward='HarvestXP'
 else
  if s.state=='plow' or call(p,'isAlive')~=true then return end
  if name=='ISWaterPlantAction' then
   if s.water>=math.min(70,s.needed) or (p.waterLvl or 0)-s.water<20 or waterUses(a.item)>=s.uses then return end
   key='water';reward='WaterXP'
  elseif name=='ISFertilizeAction' then
   if (p.health or 0)<s.health or p.cursed then return end
   if waterUses(a.item)>=s.uses and call(a.item,'getContainer')~=nil then return end
   if not (s.fertilizer==0 and p.fertilizer==1 or (p.compost or 0)>s.compost) then return end
   local faster=type(s.nextGrowing)=='number' and type(p.nextGrowing)=='number' and p.nextGrowing<s.nextGrowing
   if not (faster or (p.health or 0)>s.health or p.bonusYield==true and not s.bonusYield or (p.compost or 0)>s.compost) then return end
   key='fertilize';reward='FertilizeXP'
  elseif name=='ISCurePlantAction' then
   local field=diseases[a.cure]
   if not field or s.disease<=0 or (p[field] or 0)>=s.disease or waterUses(a.item)>=s.uses then return end
   key='cure'..a.cure;reward='CureCropXP'
  end
 end
 if key then X.Credit(a.character,reward,'Farming') end
end
local function outputs(a)
 if not a.logic or not ArrayList then return nil end
 local items=ArrayList.new()
 local ok=pcall(function() a.logic:getCreatedOutputItems(items) end)
 return ok and items or nil
end
local function ids(items)
 local t={};for i=0,size(items)-1 do local item=items:get(i);t[tostring(call(item,'getID') or item)]=true end;return t
end
local function recipe(a)
 local r=a.craftRecipe or a.recipe
 local name=call(r,'getName') or call(r,'getOriginalname')
 if type(name)~='string' then return nil end
 name=name:gsub('^Base%.','');return Recipes[name],name
end
local function craftCredit(a,old,items)
 local def,name=recipe(a);if not def then return end
 local fresh=false
 for i=0,size(items)-1 do
  local item=items:get(i);local full=call(item,'getFullType') or ''
  if full:sub(1,5)=='Base.' and not old[tostring(call(item,'getID') or item)] then fresh=true;break end
 end
 if not fresh then return end
 if a.logic then
  local consumed=call(call(a.logic,'getRecipeData'),'getAllConsumedItems')
  if size(consumed)==0 then return end
 end
 X.Credit(a.character,def.reward,def.group)
end
local function mealBefore(a)
 return {count=size(call(a.baseItem,'getExtraItems')),source=a.baseItem,
  ingredientContainer=call(a.usedItem,'getContainer'),hunger=math.abs(num(a.usedItem,'getHungChange'))}
end
local function mealAfter(a,s)
 local item=a.baseItem;local n=size(call(item,'getExtraItems'))
 if not s or s.hunger<.02 or n<=s.count or not item or call(item,'isRotten')==true or call(item,'isBurnt')==true then return end
 local eaten=s.hunger-math.abs(num(a.usedItem,'getHungChange'))
 if eaten<.0099 and not (s.ingredientContainer and call(a.usedItem,'getContainer')==nil) then return end
 local d=data(item);if not d then return end
 -- Preserve milestones if a recipe changes the meal object/type.
 local old=call(s.source,'getModData');old=old and old.PRPGEProduction36
 if old then d.meal=d.meal or old.meal;d.hearty=d.hearty or old.hearty end
 if not d.meal then d.meal=true;X.Credit(a.character,'MealXP','Cooking') end
 if n>=3 and not d.hearty then d.hearty=true;X.Credit(a.character,'HeartyMealXP','Cooking') end
 sync(item,a.character)
end
local function useful(def)
 if not def or type(def.categories)~='table' then return false end
 for _,c in ipairs(def.categories) do if c~='Junk' and c~='Trash' and c~='Artifacts' then return true end end
 return false
end
local function forageOnce(p,record)
 -- Native pickup records/icons are Lua tables. Mark that result directly:
 -- no timed expiry and no registry retaining every collected find.
 if type(record)~='table' or record._PRPGE_FORAGE37 then return false end
 record._PRPGE_FORAGE37=true;return true
end
function M.InstallClass(name,cls)
 if not authority() or M.patched[name] or type(cls)~='table' then return end
 local method=name=='ISHandcraftAction' and 'performRecipe' or name=='ISChopTreeAction' and 'animEvent' or name=='ISPickupFishAction' and 'PickupFishUpdate' or 'complete'
 local original=rawget(cls,method);if type(original)~='function' then return end
 if name=='ISWaterPlantAction' and type(cls.new)=='function' then
  local new=cls.new;cls.new=function(...)
   local a=new(...);if authority() and a then a._PRPGE_WATER36=farmBefore(a) end;return a
  end
 end
 cls[method]=function(a,...)
  if not authority() then return original(a,...) end
  local before,old,items,eligible
  if name=='ISChopTreeAction' then before=num(a.tree,'getObjectIndex');eligible=select(1,...)=='ChopTree' and a.axe~=nil
  elseif name=='ISHandcraftAction' then if recipe(a) then old=ids(outputs(a)) end
  elseif name=='ISCraftAction' then if recipe(a) then old=ids(call(a.container,'getItems')) end
  elseif name=='ISPickupFishAction' then before=a.fishInInv==true
  elseif name=='ISAddItemInRecipe' then before=mealBefore(a)
  elseif name=='ISCheckTrapAction' then
   before=STrapSystem and STrapSystem.instance and a.trap and STrapSystem.instance:getLuaObjectAt(a.trap.x,a.trap.y,a.trap.z)
   eligible=before and before.animal and before.animal.type~=nil
  elseif name=='ISForageAction' then
   if not (isServer and isServer()) then before=a.forageIcon;eligible=before and size(before.itemList)>0 and useful(a.itemDef) end
  else before=a._PRPGE_WATER36 or farmBefore(a) end
  local r,b,c=original(a,...)
  if r~=false and not a._PRPGE_PRODUCTION36 then
   if name=='ISChopTreeAction' then
    if eligible and before>=0 and num(a.tree,'getObjectIndex')==-1 and once(a.tree,'felled',a.character) then a._PRPGE_PRODUCTION36=true;X.Credit(a.character,'TreeXP','Survival') end
   elseif name=='ISHandcraftAction' or name=='ISCraftAction' then
    if old then items=name=='ISHandcraftAction' and outputs(a) or call(a.container,'getItems');craftCredit(a,old,items);a._PRPGE_PRODUCTION36=true end
   elseif name=='ISPickupFishAction' then
    if not before and a.fishInInv and a.isFish and num(a.item,'getHungChange')<0 and call(inventory(a.character),'contains',a.item)==true then
     if once(a.item,'caught',a.character) then X.Credit(a.character,'FishXP','Survival') end
     a._PRPGE_PRODUCTION36=true
    end
   elseif name=='ISAddItemInRecipe' then mealAfter(a,before);a._PRPGE_PRODUCTION36=true
   elseif name=='ISCheckTrapAction' then
    if eligible and (not before.animal or not before.animal.type)  then X.Credit(a.character,'TrapXP','Survival') end
    a._PRPGE_PRODUCTION36=true
   elseif name=='ISForageAction' then
    if eligible and forageOnce(a.character,before) then X.Credit(a.character,'ForageXP','Survival') end
    a._PRPGE_PRODUCTION36=true
   else farmAfter(a,name,before);a._PRPGE_PRODUCTION36=true end
  end
  return r,b,c
 end
 M.patched[name]=true
end
function M.InstallForage()
 if not authority() or not (isServer and isServer()) or M.forage or type(forageServer)~='table' or type(forageServer.onPickup)~='function' then return end
 local original=forageServer.onPickup
 forageServer.onPickup=function(p,id,...)
  local user=call(p,'getUsername');local rec=user and forageServer.byId[user] and forageServer.byId[user][id]
  local def=rec and forageSystem and forageSystem.itemDefs[rec.itemType]
  local result=original(p,id,...)
  if result==true and rec and useful(def) and forageOnce(p,rec) then X.Credit(p,'ForageXP','Survival') end
  return result
 end
 M.forage=true
end
function M.Install()
 if not authority() then return end
 for name,path in pairs(paths) do
  if not _G[name] and not M.attempted[name] then M.attempted[name]=true;pcall(require,path..name) end
  M.InstallClass(name,_G[name])
 end
 M.InstallForage()
end
return M
