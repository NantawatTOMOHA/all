-- Server covers loaded world storage; client owns carried-food age in MP.
if type(isServer)=='function' and not isServer() then return end
local Frost=require 'RPG_Shared_FrostBackpack'
local ticks=30
local function refresh()
    local players=getOnlinePlayers and getOnlinePlayers() or nil
    if not players then return end
    for i=0,players:size()-1 do
        local ok,err=pcall(Frost.processPlayer,players:get(i))
        if not ok then print('[ProjectRPG FrostBackpack] MP: '..tostring(err)) end
    end
end
require('PRPGE_Tick').Add(function()
    ticks=ticks+1
    if ticks>=150 then ticks=0; refresh() end   -- Survivor PDA 1.0.12: every 150 ticks (was 30)
    Frost.maintain()
end)
