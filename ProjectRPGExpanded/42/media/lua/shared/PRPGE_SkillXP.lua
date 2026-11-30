-- Vanilla skill XP belongs to the owning local character in SP and MP.
-- A single observer prevents one class's bonus from becoming another's base XP.
local Runtime=require 'PRPGE_ReworkRuntime'
local Balance=require 'PRPGE_Balance'
local V=require 'PRPGE_VanguardCore'
local X={}
local samples=require('PRPGE_PlayerTables').New('SkillXP.samples')   -- v0.10.86
X.SPECS={Axe='axeXP',Blunt='bluntXP',Strength='strengthXP',Fitness='fitnessXP',
 Aiming='aimingXP',Reloading='reloadingXP',Nimble='nimbleXP',Sneak='sneakXP',
 SmallBlade='shortBladeXP',SmallBlunt='smallBluntXP',Lightfoot='lightfootXP',Sprinting='sprintingXP',Tracking='trackingXP',
 Doctor='firstAidXP',PlantScavenging='foragingXP',Fishing='fishingXP',Trapping='trappingXP',Farming='farmingXP',
 Mechanics='mechanicsXP',Electricity='electricalXP',MetalWelding='weldingXP',Woodwork='carpentryXP',
 Maintenance='maintenanceXP',Tailoring='tailoringXP',
 LongBlade='longBladeXP',Spear='spearXP',Carving='carvingXP',Glassmaking='glassmakingXP',Masonry='masonryXP',Cooking='cookingXP',Husbandry='husbandryXP',Butchering='butcheringXP',Blacksmith='blacksmithXP',Pottery='potteryXP',FlintKnapping='knappingXP'}   -- v0.10.99: every skill
function X.Poll(player)
 if not player or not player.isLocalPlayer or not player:isLocalPlayer() or not Perks then return end
 if isServer and isServer() then return end
 if X.serverOn and isClient and isClient() then return end   -- 1.0.12 review: the server gives the bonus
 if player.isDead and player:isDead() then samples[player]=nil;return end
 local xp=player.getXp and player:getXp()
 if not xp or not xp.getXP or not xp.AddXPNoMultiplier then return end
 local nodes=V.GetNodes(player);local totals=Runtime.Totals(nodes)
 local old=samples[player] or {};samples[player]=old
 for name,field in pairs(X.SPECS) do
  local perk=Perks[name]
  if perk then
   local ok,now=pcall(function() return xp:getXP(perk) end)
   if ok and type(now)=='number' and now==now then
    local previous=old[name];local rate=Balance.XP(totals[field] or 0,nodes,field)
    if previous and now>previous and now-previous<=500 and rate>0 and player:getPerkLevel(perk)<10 then
     local amount=(now-previous)*rate
     local good=pcall(function() xp:AddXPNoMultiplier(perk,amount) end)
     if good then local read,after=pcall(function() return xp:getXP(perk) end);now=read and after or now+amount end
    end
    old[name]=now
   end
  end
 end
end
-- 1.0.12 review: the multiplayer server's observer (same rule, its own copy of the survivors, addXpNoMultiplier)
local srv=require('PRPGE_PlayerTables').New('SkillXP.server')
local told=require('PRPGE_PlayerTables').New('SkillXP.told')
function X.PollServer(player)
 if not (player and Perks and addXpNoMultiplier) then return end
 if player.isDead and player:isDead() then srv[player]=nil;return end
 local xp=player.getXp and player:getXp();if not (xp and xp.getXP) then return end
 local nodes=V.GetNodes(player);local totals=Runtime.Totals(nodes)
 local old=srv[player] or {};srv[player]=old
 for name,field in pairs(X.SPECS) do
  local perk=Perks[name]
  if perk then
   local ok,now=pcall(function() return xp:getXP(perk) end)
   if ok and type(now)=='number' and now==now then
    local previous=old[name];local rate=Balance.XP(totals[field] or 0,nodes,field)
    if previous and now>previous and now-previous<=500 and rate>0 and player:getPerkLevel(perk)<10 then
     local amount=(now-previous)*rate
     if pcall(addXpNoMultiplier,player,perk,amount) then now=now+amount end
    end
    old[name]=now
   end
  end
 end
end
function X.ServerTick()
 if not (isServer and isServer()) or not getOnlinePlayers then return end
 local l=getOnlinePlayers();if not l then return end
 for i=0,l:size()-1 do local p=l:get(i)
  if p then
   if not told[p] and sendServerCommand then told[p]=true;pcall(sendServerCommand,p,'PRPGESkillXP','Server',{}) end
   local ok,err=pcall(X.PollServer,p);if not ok then print('[Survivor PDA] server skill XP: '..tostring(err)) end
  end
 end
end
if isServer and isServer() then local okT,Tk=pcall(require,'PRPGE_Tick');if okT and type(Tk)=='table' and Tk.Add then Tk.Add(X.ServerTick,60,'SkillXPServer') end end
if Events and Events.OnServerCommand and not (isServer and isServer()) then
 Events.OnServerCommand.Add(function(m,c) if m=='PRPGESkillXP' and c=='Server' then X.serverOn=true end end)
end
return X
