-- v0.10.89: class finds in containers. When a container fills with its loot (Events.OnFillContainer; the
-- server in multiplayer, the game in single player), the nearest survivor within F.RADIUS tiles who owns a
-- find node may find one extra item of her kind in it:
--   medicalFind (Medic): medicine cabinets, pharmacies, clinics, hospitals
--   foodFind (Survivalist): fridges, freezers and kitchens
--   toolFind (Engineer): garages, workshops, sheds, tool and hardware stores, tool boxes
--   lootFind (Scavenger): any container
-- One roll per kind (chance = the node total, capped by PRPGE_Balance), at most one extra item per kind.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local Balance=require 'PRPGE_Balance'
local Runtime=require 'PRPGE_ReworkRuntime'
local F={RADIUS=40}
F.POOLS={
 medicalFind={'Base.Bandage','Base.AlcoholWipes','Base.Disinfectant','Base.Pills','Base.PillsBeta','Base.Antibiotics','Base.SutureNeedle','Base.Tweezers','Base.Bandaid','Base.CottonBalls'},
 foodFind={'Base.CannedChili','Base.CannedBolognese','Base.CannedCornedBeef','Base.CannedCorn','Base.CannedPeas','Base.CannedCarrots','Base.TunaTin','Base.Crackers','Base.Peanuts','Base.Rice'},
 toolFind={'Base.Screwdriver','Base.Hammer','Base.Wrench','Base.Pliers','Base.DuctTape','Base.Glue','Base.Screws','Base.Nails','Base.ElectronicsScrap','Base.ScrapMetal'},
 lootFind={'Base.Battery','Base.Matches','Base.Lighter','Base.Thread','Base.Twine','Base.Needle','Base.RippedSheets','Base.Candle','Base.Wire','Base.DuctTape'},
}
F.ORDER={'medicalFind','foodFind','toolFind','lootFind'}
local function has(s,words) for _,w in ipairs(words) do if s:find(w,1,true) then return true end end;return false end
-- Which kinds a container counts for.
function F.Kinds(room,ctype)
 room=tostring(room or ''):lower();ctype=tostring(ctype or ''):lower()
 local k={lootFind=true}
 if ctype=='medicine' or has(room,{'pharmac','medic','hospital','clinic'}) then k.medicalFind=true end
 if ctype=='fridge' or ctype=='freezer' or has(room,{'kitchen','grocer','pantry'}) then k.foodFind=true end
 if ctype=='toolbox' or has(room,{'garage','mechanic','workshop','tool','shed','hardware','warehouse','storageunit','construction'}) then k.toolFind=true end
 return k
end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function players()
 local out={}
 if isServer and isServer() and getOnlinePlayers then
  local l=getOnlinePlayers();for i=0,l:size()-1 do out[#out+1]=l:get(i) end
 elseif getSpecificPlayer then
  for n=0,3 do local p=getSpecificPlayer(n);if p then out[#out+1]=p end end
 end
 return out
end
-- a real container (ItemContainer): the event also brings loot tables (ItemPickerContainer), which have no square
local function isContainer(container)
 if container==nil then return false end
 if instanceof then local ok,r=pcall(instanceof,container,'ItemContainer');if ok then return r==true end end
 return true
end
F.IsContainer=isContainer
local function square(container)
 local ok,sq=pcall(function() local par=container:getParent();return par and par:getSquare() end)
 if ok and sq then return sq end
 ok,sq=pcall(function() return container:getSourceGrid() end)
 if ok then return sq end
end
-- The nearest living survivor within the radius (same floor or one off).
function F.Nearest(sq)
 if not sq then return nil end
 local x,y,z=sq:getX(),sq:getY(),sq:getZ();local best,bd=nil,F.RADIUS*F.RADIUS
 for _,p in ipairs(players()) do
  local ok,dead=pcall(function() return p:isDead() end)
  if not (ok and dead) then
   local dx,dy=p:getX()-x,p:getY()-y
   local d=dx*dx+dy*dy
   if d<=bd and math.abs((p:getZ() or 0)-z)<=1 then best,bd=p,d end
  end
 end
 return best
end
local function roll() return ZombRandFloat and ZombRandFloat(0,1) or (ZombRand and ZombRand(1000000)/1000000) or math.random() end
local function pick(list) local n=#list;if n==0 then return nil end;return list[(ZombRand and ZombRand(n) or (math.random(n)-1))+1] end
-- Returns the items added (for tests); never raises.
function F.Fill(room,ctype,container,player,rolls)
 if not isContainer(container) then return {} end
 local p=player or F.Nearest(square(container));if not p then return {} end
 local nodes=Runtime.Nodes(p);local totals=Runtime.Totals(nodes);local added={}
 for _,field in ipairs(F.ORDER) do
  local chance=Balance.Field(totals[field] or 0,nodes,field)
  if chance>0 and F.Kinds(room,ctype)[field] and (rolls and rolls[field] or roll())<chance then
   local t=pick(F.POOLS[field])
   local ok,it=pcall(function() return container:AddItem(t) end)
   if ok and it then added[#added+1]=t end
  end
 end
 return added
end
if Events and Events.OnFillContainer and Events.OnFillContainer.Add then
 Events.OnFillContainer.Add(function(room,ctype,container)
  if not single() and not (isServer and isServer()) then return end   -- the server decides in multiplayer
  if not isContainer(container) then return end   -- a loot table being rolled, not a container
  pcall(F.Fill,room,ctype,container)
 end)
end
PRPGE_ContainerFinds=F
return F
