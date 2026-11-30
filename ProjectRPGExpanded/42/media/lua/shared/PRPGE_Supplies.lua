-- Called only by the original authoritative credited-kill path. No client packet,
-- additional kill observer, container reroll or historical kill catch-up.
local Runtime=require 'PRPGE_ReworkRuntime'
local Balance=require 'PRPGE_Balance'
local S={ORDER={'commonSupply','medicalSupply','materialSupply','foodSupply','ammoSupply','gunSupply'}}
S.POOLS={
 commonSupply={'Base.Nails','Base.Screws','Base.Thread','Base.Twine','Base.Wire','Base.RippedSheets'},
 medicalSupply={'Base.Bandage','Base.AlcoholWipes','Base.Bandaid','Base.Disinfectant'},
 materialSupply={'Base.ScrapMetal','Base.ElectronicsScrap','Base.Wire','Base.Screws','Base.Nails'},
 foodSupply={'Base.CannedChili','Base.CannedCorn','Base.CannedPeas','Base.CannedCarrots'},   -- v0.10.89: Base.CannedBeans is not a Build 42 item
 ammoSupply={'Base.Bullets9mm','Base.Bullets38','Base.Bullets45','Base.Bullets44','Base.ShotgunShells'},
 gunSupply={'Base.Pistol','Base.Revolver_Short','Base.Shotgun','Base.DoubleBarrelShotgun'},
}
local registryCache={}
function S.Pool(field)
 local mgr=ScriptManager and ScriptManager.instance or getScriptManager and getScriptManager()
 if not mgr or not mgr.FindItem then return S.POOLS[field] end
 local ready,bandage=pcall(function() return mgr:FindItem('Base.Bandage') end)
 if not ready or not bandage then return {} end
 local cached=registryCache[field]
 if cached and cached.manager==mgr then return cached.items end
 local items={}
 for _,id in ipairs(S.POOLS[field]) do
  local ok,script=pcall(function() return mgr:FindItem(id) end)
  if ok and script then items[#items+1]=id end
 end
 registryCache[field]={manager=mgr,items=items};return items
end
function S.Roll(nodes,value)
 if PRPGE_EnsureBuiltins then PRPGE_EnsureBuiltins() end
 local totals=Runtime.Totals(nodes);local sum=0;local weights={}
 for _,field in ipairs(S.ORDER) do
  weights[field]=Balance.Field(totals[field] or 0,nodes,field);sum=sum+weights[field]
 end
 if sum<=0 then return nil end
 local roll=(value or math.random())*math.max(1,sum)
 for _,field in ipairs(S.ORDER) do roll=roll-weights[field];if roll<0 then return field end end
 return nil
end
function S.Award(player,count)
 if PRPGE_EnsureBuiltins then PRPGE_EnsureBuiltins() end
 if isClient and isClient() then return end
 if not player or player.isDead and player:isDead() then return end
 local nodes=Runtime.Nodes(player);local totals=Runtime.Totals(nodes);local any=false
 for _,field in ipairs(S.ORDER) do if (totals[field] or 0)>0 then any=true;break end end
 if not any then return end
 local inv=player.getInventory and player:getInventory();if not inv then return end
 for i=1,math.min(5000,math.max(0,math.floor(tonumber(count) or 0))) do
  local field=S.Roll(nodes)
  if field then
   local pool=S.Pool(field)
   local itemType=#pool>0 and pool[math.random(#pool)] or nil
   if itemType then
   if isServer and isServer() then
    require('RPG_Server_AmmoDrops').Queue(player,itemType)
   else
   -- Missing/removed vanilla items fail closed; never substitute an OP reward.
   local ok,item=pcall(function() return inv:AddItem(itemType) end)
   if ok and item then
    S.Configure(item,itemType)
   end
   end
   end
  end
 end
end
function S.Configure(item,itemType)
 if not item then return end
 if item.getModData then item:getModData().PRPGE_Supply34=true end
 for _,gun in ipairs(S.POOLS.gunSupply) do if gun==itemType then
  if item.setCondition and item.getConditionMax then item:setCondition(math.max(1,math.floor(item:getConditionMax()*.5))) end
  if item.setCurrentAmmoCount then item:setCurrentAmmoCount(0) end
  if item.setRoundChambered then item:setRoundChambered(false) end
  if item.setContainsClip then item:setContainsClip(false) end
  break
 end end
end
return S
