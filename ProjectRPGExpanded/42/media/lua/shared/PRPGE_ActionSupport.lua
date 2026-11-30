-- B42 actions: duration on both peers; world/item/body mutations only in SP
-- or the authoritative server's completed vanilla action. No reward packets.
local Runtime=require 'PRPGE_ReworkRuntime'
local Balance=require 'PRPGE_Balance'
local Engineer=require 'PRPGE_EngineerCore'
local M={patched={},loadAttempted={},bandages={},bandageSeen={},bandageSerial=0}
local function authority() return not (isClient and isClient()) end
local function actor(a)
 local p=a and (a.character or a.doctor or a.player)
 if type(p)=='number' then return getSpecificPlayer and getSpecificPlayer(p) end
 return p
end
local function nodes(a)
 local p=actor(a)
 if authority() then return Runtime.Nodes(p) end
 return require('PRPGE_VanguardCore').GetNodes(p)
end
local function rate(a,field)
 local n=nodes(a);return Balance.Field(Runtime.Totals(n)[field] or 0,n,field)
end
local function number(obj,method)
 if not obj or not obj[method] then return nil end
 local ok,n=pcall(function() return obj[method](obj) end)
 return ok and type(n)=='number' and n==n and n or nil
end
local function part(a)
 local p=a and (a.part or a.vehiclePart)
 if p and p.getCondition then return p end
 if a and a.vehicle and a.vehicle.getPartById then return a.vehicle:getPartById('Engine') end
end
local function technical(a)
 local recipe=a and (a.recipe or a.craftRecipe)
 if not recipe then return false end
 -- Use canonical skill requirements, never translated recipe names/categories.
 if recipe.getRequiredSkills then
  local ok,skills=pcall(function() return recipe:getRequiredSkills() end)
  if ok and skills and skills.size then for i=0,skills:size()-1 do
   local entry=skills:get(i);local perk=entry and entry.getPerk and entry:getPerk()
   if perk and Perks and (perk==Perks.Electricity or perk==Perks.Mechanics or perk==Perks.MetalWelding or perk==Perks.Woodwork) then return true end
  end end
 end
 -- B42 craft-recipe skill lists can be maps rather than Java lists.
 if recipe.getCategory then
  local ok,c=pcall(function() return recipe:getCategory() end)
  if ok then return ({Electrical=true,Mechanics=true,Metalworking=true,Welding=true,Blacksmith=true,Carpentry=true})[tostring(c)]==true end
 end
 return false
end
local specs={
 ISInstallVehiclePart={time='vehicleTime'},ISUninstallVehiclePart={time='vehicleTime'},
 ISRepairVehiclePartAction={time='vehicleTime',repair='partRepair'},ISFixVehiclePartAction={time='vehicleTime',repair='partRepair'},ISRepairEngine={time='vehicleTime',repair='engineRepair'},
 ISRepairGenerator={repair='generatorRepair',generator=true},ISFixGenerator={repair='generatorRepair',generator=true},
 ISCraftAction={time='craftTime',technical=true},ISHandcraftAction={time='craftTime',technical=true},
 ISInventoryTransferAction={time='transfer'},
 ISApplyBandage={time='treatmentSpeed',bandage=true,patient=true},ISCleanBurn={time='treatmentSpeed',patient=true},
 ISRemoveGlass={time='treatmentSpeed',patient=true},ISStitch={time='treatmentSpeed',patient=true},ISSplint={time='treatmentSpeed',patient=true},ISRemoveBullet={time='treatmentSpeed',patient=true},
 -- v0.10.89: the node rework's actions.
 ISDisinfect={time='treatmentSpeed',patient=true},ISCleanBandage={time='treatmentSpeed'},ISComfreyCataplasm={time='treatmentSpeed',patient=true},
 ISGarlicCataplasm={time='treatmentSpeed',patient=true},ISPlantainCataplasm={time='treatmentSpeed',patient=true},
 ISChopTreeAction={time='chopTime'},ISBarricadeAction={time='barricadeTime'},ISUnbarricadeAction={time='barricadeTime'},
 ISLoadBulletsInMagazine={time='magazineTime'},ISUnloadBulletsFromMagazine={time='magazineTime'},ISInsertMagazine={time='magazineTime'},
 ISEjectMagazine={time='magazineTime'},ISRackFirearm={time='magazineTime'},ISUnloadBulletsFromFirearm={time='magazineTime'},
 ISForageAction={time='forageTime'},ISButcherAnimal={time='butcherTime'},ISRemoveMeatFromAnimal={time='butcherTime'},
 ISCutAnimalOnHook={time='butcherTime'},ISRemoveLeatherFromAnimal={time='butcherTime'},
 ISCheckTrapAction={time='trapTime'},ISCheckFishingNetAction={time='trapTime'},ISPlaceTrap={time='trapTime'},ISRemoveTrapAction={time='trapTime'},
 ISHotwireVehicle={time='hotwireTime'},ISBuildAction={time='buildTime'},ISMultiStageBuild={time='buildTime'},
 ISDismantleAction={time='dismantleTime',yield='scrapYield'},ISMoveablesAction={time='dismantleTime',yield='scrapYield',filter=function(a) return a and a.mode=='scrap' end},
 ISRepairClothing={time='tailorTime'},
}
-- v0.10.89: where the game keeps the new actions (loaded on demand).
local PATHS={ISForageAction='Foraging/ISForageAction',ISButcherAnimal='TimedActions/Animals/ISButcherAnimal',ISRemoveMeatFromAnimal='TimedActions/Animals/ISRemoveMeatFromAnimal',
 ISCutAnimalOnHook='TimedActions/Animals/ISCutAnimalOnHook',ISRemoveLeatherFromAnimal='TimedActions/Animals/ISRemoveLeatherFromAnimal',
 ISCheckTrapAction='Traps/TimedActions/ISCheckTrapAction',ISCheckFishingNetAction='TimedActions/Fishing/TimedActions/ISCheckFishingNetAction',
 ISHotwireVehicle='Vehicles/TimedActions/ISHotwireVehicle',ISBuildAction='BuildingObjects/TimedActions/ISBuildAction',
 ISMultiStageBuild='BuildingObjects/TimedActions/ISMultiStageBuild',ISMoveablesAction='Moveables/ISMoveablesAction'}
M.PATHS=PATHS
-- What dismantling can give back (one extra piece, chance = scrapYield).
M.SCRAP={'Base.Nails','Base.Screws','Base.ScrapMetal','Base.Plank'}
local function giveScrap(a)
 local p=actor(a);if not p or not p.getInventory then return end
 local chance=rate(a,'scrapYield');if chance<=0 then return end
 local r=ZombRandFloat and ZombRandFloat(0,1) or math.random()
 if r>=chance then return end
 local t=M.SCRAP[(ZombRand and ZombRand(#M.SCRAP) or (math.random(#M.SCRAP)-1))+1]
 local inv=p:getInventory();local ok,it=pcall(function() return inv:AddItem(t) end)
 if ok and it and sendAddItemToContainer and isServer and isServer() then pcall(sendAddItemToContainer,inv,it) end
 a._PRPGE_SCRAP89=t
end
-- Treating another survivor heals them a little more (patientCare x 50 health, at most 15).
local function care(a)
 local doc=actor(a);local pat=a and (a.otherPlayer or a.patient)
 if not doc or not pat or pat==doc or a._PRPGE_CARE89 then return end
 local amount=math.min(15,rate(a,'patientCare')*50);if amount<=0 then return end
 local ok=pcall(function() local body=pat:getBodyDamage();if body and body.AddGeneralHealth then body:AddGeneralHealth(amount) end end)
 if ok then a._PRPGE_CARE89=amount end
end
M.Care=care;M.GiveScrap=giveScrap
local function syncObject(obj)
 if not (isServer and isServer()) or not obj then return end
 if obj.getVehicle then
  local v=obj:getVehicle();if v and v.transmitPartCondition then v:transmitPartCondition(obj);return end
 end
 if obj.sync then obj:sync() end
end
local function target(a,spec)
 if spec.bandage then return a.bodyPart end
 if spec.generator then return a.generator or a.gen or a.object end
 return part(a)
end
local function finish(a,spec,before)
 if not authority() or a._PRPGE_ACTION34 or not before then return end
 local obj=target(a,spec)
 if spec.bandage then
  local life=number(obj,'getBandageLife')
  if not obj or not obj.bandaged or not obj:bandaged() or not life or life<=0 or life<=before then return end
  local bonus=rate(a,'bandageDuration')
  if bonus>0 and obj.setBandageLife then
   obj:setBandageLife(life+math.min(10,life*bonus));a._PRPGE_ACTION34=true
   -- The vanilla complete() already synchronizes its body part; send the
   -- final bandage-life update with the same engine body-part sync API.
   local patient=obj.getParentChar and obj:getParentChar() or a.otherPlayer or a.patient or actor(a)
   if isServer and isServer() and patient and patient.getOnlineID and obj.getIndex and sendServerCommand then
    M.bandageSerial=M.bandageSerial+1
    sendServerCommand('PRPGE_NodeRework','BandageLife',{player=patient:getOnlineID(),part=obj:getIndex(),life=obj:getBandageLife(),sequence=M.bandageSerial})
   end
  end
 elseif spec.repair then
  local after=number(obj,'getCondition');local bonus=rate(a,spec.repair)
  if after and after>before and bonus>0 and obj.setCondition then
   local improved=Engineer.BonusCondition(before,after,bonus,100)
   if improved>after then obj:setCondition(improved);syncObject(obj) end
   a._PRPGE_ACTION34=true
  end
 end
end
function M.InstallClass(name,cls)
 if M.patched[name] or type(cls)~='table' then return end
 local spec=specs[name];if not spec then return end
 if spec.time then
  local duration=rawget(cls,'getDuration')
  if type(duration)=='function' then
   cls.getDuration=function(self,...)
    local base=duration(self,...)
    if spec.technical and not technical(self) then return base end
    if spec.filter and not spec.filter(self) then return base end   -- v0.10.89
    return Engineer.ModifiedTime(base,rate(self,spec.time))
   end
  elseif type(cls.new)=='function' then
   local original=cls.new
   cls.new=function(...)
    local a=original(...)
    if a and (not spec.technical or technical(a)) and (not spec.filter or spec.filter(a)) then a.maxTime=Engineer.ModifiedTime(a.maxTime,rate(a,spec.time)) end
    return a
   end
  end
 end
 if spec.repair or spec.bandage or spec.yield or spec.patient then   -- v0.10.89: + yield, patient
  for _,method in ipairs({'complete','perform'}) do
   local original=cls[method]
   if type(original)=='function' then
    cls[method]=function(self,...)
     local before=authority() and number(target(self,spec),spec.bandage and 'getBandageLife' or 'getCondition')
     local a,b,c=original(self,...)
     if spec.repair or spec.bandage then finish(self,spec,before) end
     if authority() and spec.yield and not self._PRPGE_SCRAP89 and (not spec.filter or spec.filter(self)) then giveScrap(self) end
     if authority() and spec.patient then care(self) end
     return a,b,c
    end
   end
  end
 end
 M.patched[name]=true
end
function M.Install()
 for name in pairs(specs) do
  if not _G[name] and not M.loadAttempted[name] then
   M.loadAttempted[name]=true;pcall(require,PATHS[name] or (name=='ISInstallVehiclePart' or name=='ISUninstallVehiclePart' or name=='ISRepairEngine') and 'Vehicles/TimedActions/'..name or name=='ISHandcraftAction' and 'Entity/TimedActions/'..name or 'TimedActions/'..name)
  end
  M.InstallClass(name,_G[name])
 end
 if not VehicleUtils and not M.loadAttempted.VehicleUtils then
  M.loadAttempted.VehicleUtils=true;pcall(require,'Vehicles/VehicleUtils')
 end
 M.InstallVehicleUtils()
 require('PRPGE_ActivityXP').Install()
 require('PRPGE_ProductionXP').Install()
end
function M.InstallVehicleUtils()
 if not authority() or M.vehicleUtils then return end
 local utils=VehicleUtils
 if type(utils)~='table' then return end
 if type(utils.InstallPart)~='function' and type(utils.UninstallPart)~='function' then return end
 local function refund(obj,before,p)
  local after=number(obj,'getCondition')
  if not before or not after or after>=before or not obj.setCondition then return end
  local n=Runtime.Nodes(p);local save=Balance.Field(Runtime.Totals(n).failureSave or 0,n,'failureSave')
  local expected=(before-after)*save;local gain=math.floor(expected)
  if math.random()<expected-gain then gain=gain+1 end
  if gain>0 then
   obj:setCondition(math.min(before,after+gain));syncObject(obj)
   if isServer and isServer() and syncItemFields and not obj.getVehicle then syncItemFields(p,obj) end
  end
 end
 if type(utils.InstallPart)=='function' then
  local original=utils.InstallPart
  utils.InstallPart=function(part,item,p,...)
   local before=number(item,'getCondition');local a,b,c=original(part,item,p,...)
   refund(item,before,p);return a,b,c
  end
 end
 if type(utils.UninstallPart)=='function' then
  local original=utils.UninstallPart
  utils.UninstallPart=function(part,p,...)
   local before=number(part,'getCondition');local a,b,c=original(part,p,...)
   refund(part,before,p);return a,b,c
  end
 end
 M.vehicleUtils=true
end
-- Only server-issued final values are accepted; there is no client-to-server
-- reward/repair endpoint to forge. The vanilla action still owns treatment.
function M.FlushBandages()
 if not (isClient and isClient()) or not next(M.bandages) or not getPlayerByOnlineID then return end
 for key,update in pairs(M.bandages) do
  update.age=update.age+1
  local p=getPlayerByOnlineID(update.player)
  if p and p.isDead and p:isDead() then M.bandages[key]=nil
  else
   local body=p and p.getBodyDamage and p:getBodyDamage();local parts=body and body:getBodyParts()
   if parts and update.part<parts:size() then
    local part=parts:get(update.part)
    if part and part:bandaged() then part:setBandageLife(update.life);M.bandages[key]=nil end
   end
   if update.age>=120 then M.bandages[key]=nil end
  end
 end
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(function(module,command,args)
 if module~='PRPGE_NodeRework' or command~='BandageLife' or not (isClient and isClient()) or type(args)~='table' then return end
 if not getPlayerByOnlineID then return end
 local id=tonumber(args.player);local index=tonumber(args.part);local life=tonumber(args.life)
 local sequence=tonumber(args.sequence)
 if not id or not index or index~=math.floor(index) or index<0 or index>31 or not life or life~=life or life<=0 or life>1000 then return end
 if not sequence or sequence~=sequence or sequence<1 or sequence~=math.floor(sequence) then return end
 local key=id..':'..index
 if sequence<=(M.bandageSeen[key] or 0) then return end
 M.bandageSeen[key]=sequence
 M.bandages[key]={player=id,part=index,life=life,age=0}
 M.FlushBandages()
end) end
M.Install()
if Events and Events.OnGameStart then Events.OnGameStart.Add(M.Install) end
if Events and Events.OnTick then
 local ticks=0
 local function retry()
  ticks=ticks+1
  if ticks%60==0 then M.Install() end
  -- Keep detecting late vanilla action classes; failed requires are attempted
  -- only once, so this is a small table check rather than repeated loading.
 end
 require('PRPGE_Tick').Add(retry,1,'ActionSupport')
end
return M
