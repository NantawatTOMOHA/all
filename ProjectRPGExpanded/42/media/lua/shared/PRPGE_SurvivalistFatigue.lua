-- Survivalist I/XI v0.10.18: reduce naturally rising FATIGUE, not current fatigue.
-- This must not grant free instantaneous rest when purchased or loaded.
local S=require 'PRPGE_SurvivalistCore'
local V=require 'PRPGE_VanguardCore'
local tracked=require('PRPGE_PlayerTables').New('SurvivalistFatigue.tracked')   -- v0.10.86
local warned=false
local function poll(player)
    if not player or not player.getStats or (player.isDead and player:isDead()) then return end
    if not CharacterStat or not CharacterStat.FATIGUE then return end
    local stats=player:getStats()
    if not stats then return end
    local ok,now=pcall(function() return stats:get(CharacterStat.FATIGUE) end)
    if not ok or type(now)~='number' or now~=now then return end
    local last=tracked[player]
    if last==nil then tracked[player]=now; return end
    local reduction=require('PRPGE_ReworkRuntime').Totals(V.GetNodes(player)).fatigueSave or 0   -- v0.10.89
    if now>last and reduction>0 then
        local delta=now-last
        local target=last+delta*(1-require('PRPGE_Balance').Field(reduction,V.GetNodes(player),'fatigueSave'))
        local low=0
        local high=1
        local okLo,vLo=pcall(function() return CharacterStat.FATIGUE:getMinimumValue() end)
        local okHi,vHi=pcall(function() return CharacterStat.FATIGUE:getMaximumValue() end)
        if okLo and type(vLo)=='number' then low=vLo end
        if okHi and type(vHi)=='number' then high=vHi end
        target=math.max(low,math.min(high,target))
        local success,err=pcall(function() stats:set(CharacterStat.FATIGUE,target) end)
        if success then now=target
        elseif not warned then
            print('[PRPGE Survivalist Fatigue] ERROR '..tostring(err))
            warned=true
        end
    end
    tracked[player]=now
end
local pulses=0
if Events then
    if Events.OnPlayerUpdate then
        require('PRPGE_Tick').AddPlayer(function(player)
            if isMultiplayer and isMultiplayer() then return end
            pulses=pulses+1
            if pulses%10==0 then poll(player) end
        end)
    end
    if Events.OnTick then
        require('PRPGE_Tick').Add(function()
            if not (isServer and isServer()) then return end
            pulses=pulses+1
            if pulses%10~=0 then return end
            if not getOnlinePlayers then return end
            local players=getOnlinePlayers()
            if not players then return end
            for i=0,players:size()-1 do poll(players:get(i)) end
        end)
    end
end
return {Poll=poll}
