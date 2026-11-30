-- Project RPG 1.10.00: conservative, persistent Lua item snapshots.
-- Only pure Lua values enter player ModData; no Java userdata or physical key.
-- Reject unsupported dynamic items rather than silently losing their contents.
local V=require 'RPG_Shared_DimensionalVault'
local C={}
local PROPERTIES={
  {'getCondition','setCondition'},{'getConditionMax','setConditionMax'},
  {'isFavorite','setFavorite'},{'getName','setName'},
  {'getCustomName','setCustomName'},{'getCustomWeight','setCustomWeight'},
  {'getActualWeight','setActualWeight'},{'getWeight','setWeight'},
  {'getUsedDelta','setUsedDelta'},{'getUses','setUses'},
  {'getCurrentAmmoCount','setCurrentAmmoCount'},{'isRoundChambered','setRoundChambered'},
  {'isJammed','setJammed'},{'getHaveBeenRepaired','setHaveBeenRepaired'},
  {'getKeyId','setKeyId'},{'getRemoteControlID','setRemoteControlID'},
  {'getBloodLevel','setBloodLevel'},
  {'getAge','setAge'},{'getLastAged','setLastAged'},
  {'isCooked','setCooked'},{'isBurnt','setBurnt'},{'isFrozen','setFrozen'},
  {'getFreezingTime','setFreezingTime'},{'getCookingTime','setCookingTime'},
  {'getCalories','setCalories'},{'getProteins','setProteins'},
  {'getLipids','setLipids'},{'getCarbohydrates','setCarbohydrates'},
  {'getHungChange','setHungChange'},{'getThirstChange','setThirstChange'},
  {'isTaintedWater','setTaintedWater'},{'getPoisonPower','setPoisonPower'},
  {'getPainReduction','setPainReduction'},{'getStressChange','setStressChange'},
  {'getAlcoholPower','setAlcoholPower'},{'getBoredomChange','setBoredomChange'},
  {'getUnhappyChange','setUnhappyChange'},
  {'getWetCooldown','setWetCooldown'},{'isWet','setWet'},
  {'getWetness','setWetness'},{'getDirtyness','setDirtyness'},
  {'getBrakeForce','setBrakeForce'}, {'getItemCapacity','setItemCapacity'},
  {'getMaxCapacity','setMaxCapacity'}, {'getDurability','setDurability'},
  {'getActivated','setActivated'},
  {'getColorRed','setColorRed'},{'getColorGreen','setColorGreen'},
  {'getColorBlue','setColorBlue'},
}
local function plain(value,seen,depth)
  depth=depth or 0;seen=seen or {}
  local t=type(value)
  if t=='nil' or t=='string' or t=='boolean' then return value,true end
  if t=='number' then return value,V.finite(value) end
  if t~='table' or seen[value] or depth>16 then return nil,false end
  seen[value]=true
  local result={}
  for k,v in pairs(value) do
    if (type(k)~='string' and type(k)~='number') then seen[value]=nil;return nil,false end
    local x,ok=plain(v,seen,depth+1)
    if not ok then seen[value]=nil;return nil,false end
    result[k]=x
  end
  seen[value]=nil
  return result,true
end
local function get(item,method)
  if not item[method] then return nil,false end
  local ok,v=pcall(function() return item[method](item) end)
  return v,ok
end
local function set(item,method,value)
  if not item[method] then return false end
  return pcall(function() item[method](item,value) end)
end
function C.encode(item,depth,visited)
  depth=depth or 0;visited=visited or {}
  if depth>12 or visited[item] or V.isAnchor(item) then return nil,'InvalidItem' end
  visited[item]=true
  local id=item.getID and item:getID()
  if not V.validId(id) then return nil,'InvalidItem' end
  local r={id=id,fullType=item:getFullType(),properties={},contents={},parts={}}
  if type(r.fullType)~='string' then return nil,'InvalidItem' end
  local md=item:getModData()
  local copied,ok=plain(md)
  if not ok then return nil,'UnsafeItem' end
  r.modData=copied
  local w,c=V.measureItem(item)
  if not w then return nil,'InvalidItem' end
  r.weight=w;r.count=c
  for _,pair in ipairs(PROPERTIES) do
    if item[pair[1]] and item[pair[2]] then
      local v,success=get(item,pair[1])
      if success and (type(v)=='number' or type(v)=='string' or type(v)=='boolean') then
        r.properties[pair[2]]=v
      end
    end
  end
  -- Fluid components and arbitrary Java components cannot be represented by
  -- property snapshots. Refuse occupied components (rather than erase fluids).
  if item.getFluidContainer then
    local okFluid,fluid=pcall(function() return item:getFluidContainer() end)
    if okFluid and fluid and fluid.getAmount then
      local okAmount,amount=pcall(function() return fluid:getAmount() end)
      if not okAmount or (amount and amount>0) then return nil,'UnsafeItem' end
    end
  end
  if item.getAllWeaponParts then
    local okParts,parts=pcall(function() return item:getAllWeaponParts() end)
    if okParts and parts and parts.size then
      for i=0,parts:size()-1 do
        local part=parts:get(i)
        local p,reason=C.encode(part,depth+1,visited)
        if not p or not item.setWeaponPart then return nil,reason or 'UnsafeItem' end
        r.parts[#r.parts+1]=p
      end
    end
  end
  local bag=item.getItemContainer and item:getItemContainer()
  if bag then
    local contents=bag:getItems()
    for i=0,contents:size()-1 do
      local entry,reason=C.encode(contents:get(i),depth+1,visited)
      if not entry then return nil,reason end
      r.contents[#r.contents+1]=entry
    end
  end
  visited[item]=nil
  return r
end
-- Build 42 exposes item creation to Lua through instanceItem(). The Java
-- InventoryItemFactory class is not guaranteed to be a Lua global (42.21 SP).
-- Never index that absent global; doing so previously generated an exception
-- whenever the player clicked Deposit, before any inventory mutation.
local function createItem(fullType)
  if instanceItem then
    local ok,item=pcall(instanceItem,fullType)
    if ok and item then return item end
  end
  -- Fallback for older game builds or environments exposing the Java factory.
  if InventoryItemFactory then
    local ok,item=pcall(function() return InventoryItemFactory.CreateItem(fullType) end)
    if ok and item then return item end
  end
  return nil
end
function C.decode(r,depth)
  depth=depth or 0
  if depth>12 or type(r)~='table' or type(r.fullType)~='string' or type(r.properties)~='table'
     or type(r.contents)~='table' or type(r.parts)~='table' or type(r.modData)~='table' then return nil,'LoadFailed' end
  local item=createItem(r.fullType)
  if not item then return nil,'MissingModItem' end
  for name,value in pairs(r.properties) do
    if (type(value)~='number' and type(value)~='string' and type(value)~='boolean') or not set(item,name,value) then
      return nil,'LoadFailed'
    end
  end
  local mod=item:getModData()
  for k in pairs(mod) do mod[k]=nil end
  local copy,valid=plain(r.modData)
  if not valid then return nil,'LoadFailed' end
  for k,v in pairs(copy) do mod[k]=v end
  if #r.parts>0 then
    if not item.setWeaponPart then return nil,'LoadFailed' end
    for _,p in ipairs(r.parts) do
      local part,reason=C.decode(p,depth+1)
      if not part then return nil,reason end
      if not pcall(function() item:setWeaponPart(part) end) then return nil,'LoadFailed' end
    end
  end
  if #r.contents>0 then
    local bag=item.getItemContainer and item:getItemContainer()
    if not bag then return nil,'LoadFailed' end
    for _,child in ipairs(r.contents) do
      local entry,reason=C.decode(child,depth+1)
      if not entry then return nil,reason end
      local addOk=pcall(function() bag:AddItem(entry) end)
      if not addOk then return nil,'LoadFailed' end
    end
  end
  return item
end
-- Dry-run a full rebuild before deleting the original physical item.
function C.verify(item)
  local r,reason=C.encode(item)
  if not r then return nil,reason end
  local clone,err=C.decode(r)
  if not clone then return nil,err end
  local w,c=V.measureItem(clone)
  local ow,oc=V.measureItem(item)
  if not w or not ow or c~=oc or math.abs(w-ow)>0.001 then return nil,'UnsafeItem' end
  return r
end
function C.stats(r)
  local weight,count=0,0
  local function visit(entry)
    if type(entry)~='table' or type(entry.fullType)~='string' then return false end
    local w=entry.weight
    if not V.finite(w) or w<0 then return false end
    weight=weight+w;count=count+1
    for _,part in ipairs(entry.parts or {}) do if not visit(part) then return false end end
    for _,child in ipairs(entry.contents or {}) do if not visit(child) then return false end end
    return true
  end
  if not visit(r) then return nil,nil end
  return weight,count
end
return C
