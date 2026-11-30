-- Survivor PDA 1.0.12: forged weapons keep their stats forever (user: "no matter if we close the server, exit and come
-- back"). The game saves a weapon's damage, reach, durability and its name, but NOT its extra hit (max hit count), and
-- another mod may reset the stats: a forged weapon is written again from its saved levels (shared/PRPGE_ForgeData
-- F.Needs / F.Apply) when the game starts, when a survivor is made, when it is equipped and every few seconds for the
-- weapons a survivor carries (K.BATCH survivors per pass on a busy server). Only weapons whose stats differ are written. Clients and single player look after their
-- own survivors; a multiplayer server after every survivor online (its own copy of their weapons).
local FD=require 'PRPGE_ForgeData'
local K={}
-- a weapon with no mod data is never forged: asked without making it one (getModData would create it)
local function forged(item)
 local ok,h=pcall(function() return item:hasModData() end)
 if ok and h==false then return false end
 return FD.Level(item)>0 or FD.Old(item)
end
local function fix(item)
 if item and FD.NotWeapon and FD.NotWeapon(item) then FD.Unforge(item);return 0 end   -- 1.0.12: Martial Arts V3's fists: set back to plain
 if item and forged(item) and FD.IsWeapon(item) and FD.Needs(item) then FD.Apply(item);return 1 end
 return 0
end
K.Forged=forged
function K.Player(p)
 if not p then return 0 end
 local n=0
 local okH,h1=pcall(function() return p:getPrimaryHandItem() end);if okH then n=n+fix(h1) end
 local okS,h2=pcall(function() return p:getSecondaryHandItem() end);if okS and h2~=h1 then n=n+fix(h2) end
 local ok,items=pcall(function() return p:getInventory():getItems() end)
 if ok and items then for i=0,items:size()-1 do local it=items:get(i)
  if it~=h1 and it~=h2 and instanceof and instanceof(it,'HandWeapon') then n=n+fix(it)
  elseif instanceof and instanceof(it,'InventoryContainer') then   -- (review) weapons in the bags carried too
   local okB,bag=pcall(function() return it:getInventory():getItems() end)
   if okB and bag then for j=0,bag:size()-1 do local w=bag:get(j);if instanceof(w,'HandWeapon') then n=n+fix(w) end end end
  end
 end end
 return n
end
-- the survivors this side looks after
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
-- every survivor at once (game start), or K.BATCH of them per pass, in turn (a full server is covered in a few passes)
K.BATCH=4;K.at=0
K.CLIENT_EVERY=16   -- passes (a client checks its own survivor about every 20 s; equipping and game start at once)
function K.All(all)
 if not all and not (isServer and isServer()) then K.cn=(K.cn or 0)+1;if K.cn<K.CLIENT_EVERY then return 0 end;K.cn=0 end
 local list=K.Players();local n=0;local cnt=#list
 if all or cnt<=K.BATCH then for _,p in ipairs(list) do n=n+K.Player(p) end;return n end
 for _=1,K.BATCH do K.at=K.at+1;if K.at>cnt then K.at=1 end;n=n+K.Player(list[K.at]) end
 return n
end
K.EVERY=75   -- ticks (about 1.25 s; with K.BATCH, 32 survivors in 10 s)
if not PRPGE_ForgeKeep then
 local function safe(fn,...) local ok,r=pcall(fn,...);return r end
 if Events and Events.OnGameStart then Events.OnGameStart.Add(function() safe(K.All,true) end) end
 if Events and Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function(_,p) safe(K.Player,p) end) end
 if Events and Events.OnEquipPrimary then Events.OnEquipPrimary.Add(function(_,item) safe(fix,item) end) end
 if Events and Events.OnEquipSecondary then Events.OnEquipSecondary.Add(function(_,item) safe(fix,item) end) end
 local okT,Tick=pcall(require,'PRPGE_Tick')
 if okT and type(Tick)=='table' and Tick.Add then Tick.Add(function() K.All() end,K.EVERY,'ForgeKeep') end
end
-- 1.0.12: Complete Vanilla Firearms Expansion resets its guns on equip and every game minute: the forged values go back
-- right after it (these handlers are added at game start, after its own, so they run after it)
K.Fix=fix
function K.Hands(p)
 if not p then return 0 end
 local n=0
 local okH,h1=pcall(function() return p:getPrimaryHandItem() end);if okH then n=n+fix(h1) end
 local okS,h2=pcall(function() return p:getSecondaryHandItem() end);if okS and h2~=h1 then n=n+fix(h2) end
 return n
end
function K.AfterCvfe()
 if K.cvfeHooked or not FD.CvfeOn() then return false end
 K.cvfeHooked=true
 local function safe(fn,...) pcall(fn,...) end
 if Events and Events.EveryOneMinute then Events.EveryOneMinute.Add(function() for _,p in ipairs(K.Players()) do safe(K.Hands,p) end end) end
 if Events and Events.OnEquipPrimary then Events.OnEquipPrimary.Add(function(_,item) safe(fix,item) end) end
 return true
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() pcall(K.AfterCvfe) end) end
if Events and Events.OnServerStarted then Events.OnServerStarted.Add(function() pcall(K.AfterCvfe) end) end
PRPGE_ForgeKeep=K
return K
