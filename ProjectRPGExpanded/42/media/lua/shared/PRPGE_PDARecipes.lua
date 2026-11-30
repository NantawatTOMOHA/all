-- v0.10.56: crafting a Survivor PDA (recipe PRPGE_MakeSurvivorPDA: 3 electronics scrap,
-- 1 battery, any screwdriver kept). The battery used goes inside the new PDA: the PDA
-- starts with that battery's charge (a working battery, ready to use).
local Mode=require 'PRPGE_PDAMode'
PRPGE_Recipes=PRPGE_Recipes or {}
local function list(data,method)
 local ok,l=pcall(function() return data[method](data) end)
 if ok and l and l.size then return l end
end
function PRPGE_Recipes.OnCreatePDA(craftRecipeData,character)
 if not craftRecipeData then return end
 local charge
 for _,m in ipairs({'getAllConsumedItems','getAllInputItems'}) do
  local l=list(craftRecipeData,m)
  if l then
   for i=0,l:size()-1 do
    local it=l:get(i)
    local ok,t=pcall(function() return it:getFullType() end)
    if ok and t==Mode.BATTERY_TYPE then
     local ok2,c=pcall(function() return it:getCurrentUsesFloat() end)
     if ok2 and tonumber(c) then charge=math.max(charge or 0,tonumber(c)) end
    end
   end
  end
  if charge then break end
 end
 local out=list(craftRecipeData,'getAllCreatedItems')
 if not out then return end
 for i=0,out:size()-1 do
  local it=out:get(i)
  if Mode.IsPDA(it) then
   -- Unknown charge (engine without the consumed list): the battery counts as full.
   Mode.SetCharge(it,charge or 1,true)
   if syncItemFields and character then pcall(syncItemFields,character,it) end
  end
 end
end
return PRPGE_Recipes
