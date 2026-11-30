-- Shared SP/MP artifact values; no observers and no inventory mutation.
local E={}
E.BONUSES = {
    Necklace_of_Memories_Normal = {xpMul=1.05},
    Necklace_of_Memories_Rare = {xpMul=1.15},
    Necklace_of_Memories_Legendary = {xpMul=1.50},
    Necklace_of_Strength_Normal = {carryMul=1.05},
    Necklace_of_Strength_Rare = {carryMul=1.15},
    Necklace_of_Strength_Legendary = {carryMul=1.30},
    Forest_Earrings_Rare = {hungerGainMul=0.97},
    Forest_Earrings_Legendary = {hungerGainMul=0.70},
    Dew_Beaded_Ring_Rare = {thirstGainMul=0.97},
    Dew_Beaded_Ring_Legendary = {thirstGainMul=0.70},
    Moonlit_Earring_Rare = {staminaDrainMul=0.97},
    Moonlit_Earring_Legendary = {staminaDrainMul=0.75},
    Salvation_BraceletLeft_Rare = {painGainMul=0.97},
    Salvation_BraceletRight_Rare = {painGainMul=0.97},
    Salvation_BraceletLeft_Legendary = {painGainMul=0.90},
    Salvation_BraceletRight_Legendary = {painGainMul=0.70},
    BoneCollectors_Earing = {boneDrop=true},
}
E.KEYS={'xpMul','carryMul','hungerGainMul','thirstGainMul','staminaDrainMul','painGainMul','boneDrop'}
function E.Types(player)
 local worn=player and player.getWornItems and player:getWornItems()
 if not worn or not worn.size or not worn.getItemByIndex then return nil end
 local types={}
 for i=0,worn:size()-1 do
  local item=worn:getItemByIndex(i)
  local full=item and item.getFullType and item:getFullType()
  if type(full)=='string' and full:sub(1,13)=='RPGSkillTree.' then
   local id=full:sub(14);if E.BONUSES[id] then types[#types+1]=id end
  end
 end
 table.sort(types);return types
end
function E.Factors(types)
 local result={xpMul=1,carryMul=1,hungerGainMul=1,thirstGainMul=1,staminaDrainMul=1,painGainMul=1,boneDrop=false}
 for _,id in ipairs(types) do
  for key,value in pairs(E.BONUSES[id] or {}) do
   if key=='boneDrop' then result[key]=true
   elseif value<1 then result[key]=math.min(result[key],value)
   else result[key]=math.max(result[key],value) end
  end
 end
 return result
end
function E.Same(a,b)
 if type(a)~='table' then return false end
 for _,key in ipairs(E.KEYS) do if a[key]~=b[key] then return false end end
 return true
end
return E
