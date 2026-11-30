-- Discover bags periodically; maintain only known frost bags every tick.
local Frost=require 'RPG_Shared_FrostBackpack'
local ticks=60
local function refresh()
    local count=getNumActivePlayers and getNumActivePlayers() or 1
    for i=0,count-1 do
        local player=getSpecificPlayer and getSpecificPlayer(i)
        if player then
            local ok,err=pcall(Frost.processPlayer,player)
            if not ok then print('[ProjectRPG FrostBackpack] '..tostring(err)) end
        end
    end
end
Events.OnGameStart.Add(function() Frost.clear(); refresh() end)
require('PRPGE_Tick').Add(function()
    ticks=ticks+1
    if ticks>=150 then ticks=0; refresh() end   -- Survivor PDA 1.0.12: every 150 ticks (was 30)
    Frost.maintain()
end)
if Events.OnClothingUpdated then Events.OnClothingUpdated.Add(refresh) end
if Events.OnContainerUpdate then Events.OnContainerUpdate.Add(function() if ticks<75 then ticks=75 end end) end
