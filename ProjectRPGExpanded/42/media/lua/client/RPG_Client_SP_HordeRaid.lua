-- SP: game client owns local kill-counter polling and zombie spawns.
-- MP: no client-side spawning; the server handles kills and all raid state.
local Raid=require('RPG_Shared_HordeRaid')
local lastPlayer,lastKills
local frames=0
local function sp()
    return type(isMultiplayer)=='function' and not isMultiplayer()
end
local function pollKills()
    if not sp() then return end
    frames=frames+1
    if frames%15~=0 then return end
    local player=getPlayer and getPlayer() or nil
    if not player or (player.isDead and player:isDead()) then return end
    if player~=lastPlayer then lastPlayer=player;lastKills=nil end
    if not player.getZombieKills then return end
    local ok,n=pcall(function()return player:getZombieKills() end)
    if not ok or type(n)~='number' then return end
    n=math.max(0,math.floor(n))
    if lastKills==nil or n<lastKills then lastKills=n;return end
    local delta=n-lastKills
    lastKills=n
    if delta>0 then delta=require('PRPGE_KillGuard').Seen(player,delta,'sp_raid') end   -- Survivor PDA 1.0.3: only deaths seen
    if delta>0 then Raid.onKills(player,delta) end
end
local function onMinute()
    if sp() then Raid.update() end
end
if Events and Events.OnTick then require('PRPGE_Tick').Add(pollKills,1,'SPHordeRaid') end
if Events and Events.EveryOneMinute then Events.EveryOneMinute.Add(onMinute) end
return true
