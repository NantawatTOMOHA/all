-- Survivor PDA 1.0.12: woven clothing keeps its stats forever. The game saves a piece of clothing's dirt, blood, wetness
-- and patches but NOT its protection, warmth, resistances or speed (Clothing.save): a woven piece is written again from
-- its mod data (shared/PRPGE_ClothForgeData C.Needs / C.Apply) when the game starts, when a survivor is made, when the
-- clothing changes and every few seconds for the pieces a survivor wears and carries (K.BATCH survivors per pass on a
-- busy server). Only pieces whose stats differ are written. Clients and single player look after their own survivors;
-- a multiplayer server after every survivor online (its own copy of their clothing).
local C=require 'PRPGE_ClothForgeData'
local K={}
-- a piece with no mod data was never woven: asked without making it one (getModData would create it)
local function woven(it)
 local ok,h=pcall(function() return it:hasModData() end)
 if ok and h==false then return false end
 local okM,m=pcall(function() return it:getModData() end)
 return okM and type(m)=='table' and m.PRPGE_CBase==true
end
local function fix(it)
 if it and C.IsCloth(it) and woven(it) and C.Needs(it) then C.Apply(it);return 1 end
 return 0
end
K.Woven=woven;K.Fix=fix
function K.Player(p)
 if not p then return 0 end
 local n=0
 local ok,items=pcall(function() return p:getInventory():getItems() end)
 if ok and items then for i=0,items:size()-1 do local it=items:get(i)
  if C.IsCloth(it) then n=n+fix(it)
  elseif instanceof and instanceof(it,'InventoryContainer') then
   local okB,bag=pcall(function() return it:getInventory():getItems() end)
   if okB and bag then for j=0,bag:size()-1 do local w=bag:get(j);if C.IsCloth(w) then n=n+fix(w) end end end
  end
 end end
 if n>0 then C.ForgetCarry(p) end
 return n
end
function K.Players()
 local out={}
 if isServer and isServer() then
  local ops=getOnlinePlayers and getOnlinePlayers()
  if ops then for i=0,ops:size()-1 do out[#out+1]=ops:get(i) end end
  return out
 end
 if getSpecificPlayer then for i=0,3 do local p=getSpecificPlayer(i);if p then out[#out+1]=p end end end
 return out
end
K.BATCH=4;K.at=0;K.CLIENT_EVERY=16
function K.All(all)
 if not all and not (isServer and isServer()) then K.cn=(K.cn or 0)+1;if K.cn<K.CLIENT_EVERY then return 0 end;K.cn=0 end
 local list=K.Players();local n=0;local cnt=#list
 if all or cnt<=K.BATCH then for _,p in ipairs(list) do n=n+K.Player(p) end;return n end
 for _=1,K.BATCH do K.at=K.at+1;if K.at>cnt then K.at=1 end;n=n+K.Player(list[K.at]) end
 return n
end
K.EVERY=75
if not PRPGE_ClothKeep then
 local function safe(fn,...) local ok,r=pcall(fn,...);return r end
 if Events and Events.OnGameStart then Events.OnGameStart.Add(function() safe(K.All,true) end) end
 if Events and Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function(_,p) safe(K.Player,p) end) end
 if Events and Events.OnClothingUpdated then Events.OnClothingUpdated.Add(function(p) if p then C.ForgetCarry(p);safe(K.Player,p) end end) end
 local okT,Tick=pcall(require,'PRPGE_Tick')
 if okT and type(Tick)=='table' and Tick.Add then Tick.Add(function() K.All() end,K.EVERY,'ClothKeep') end
end
PRPGE_ClothKeep=K
return K
