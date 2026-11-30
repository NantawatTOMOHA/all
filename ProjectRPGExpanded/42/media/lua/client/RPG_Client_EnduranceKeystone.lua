-- Selected-node-only native stat owner. Existing paths stay intact without it.
-- At most four consumption samples per real second, never per rendered frame.
local K=require 'RPG_Shared_EnduranceKeystone'
local Watcher={}
local owner=nil
local lastEndurance,lastThirst,nextSample,session
local serial,generation,ticks=0,0,0
local pending={}
local function now()
    if getTimestampMs then return getTimestampMs()/1000 end
    if getTimeInMillis then return getTimeInMillis()/1000 end
    return ticks/60
end
local function multiplayer()
    return (isClient and isClient()) or (isMultiplayer and isMultiplayer()) or false
end
local function playerState(player)
    if multiplayer() then return RPG_ClientState and RPG_ClientState.state end
    local md=player and player.getModData and player:getModData()
    return (md and md.RPGSkillTree) or (RPG_ClientState and RPG_ClientState.state)
end
local function read(player,key)
    local enum=CharacterStat and CharacterStat[key]
    local stats=player and player.getStats and player:getStats()
    if not enum or not stats then return nil end
    local ok,value=pcall(function() return stats:get(enum) end)
    if ok and K.finite(value) then return value,stats,enum end
    return nil
end
local function write(stats,enum,value)
    local lo=enum.getMinimumValue and enum:getMinimumValue() or 0
    local hi=enum.getMaximumValue and enum:getMaximumValue() or 1
    value=K.clamp(value,lo,hi)
    if pcall(function() stats:set(enum,value) end) then return value end
    return nil
end
local function clear()
    owner=nil;lastEndurance=nil;lastThirst=nil;nextSample=nil;session=nil;pending={}
end
function Watcher.poll()
    ticks=ticks+1
    local player=(getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer())
    local st=playerState(player)
    if not player or not st or not K.active(st.nodes) or (player.isDead and player:isDead()) then clear();return end
    local time=now()
    if owner~=player then
        clear();owner=player;generation=generation+1
        session=string.format('%.0f-%d',time*1000,generation)
        lastEndurance=read(player,'ENDURANCE')
        if multiplayer() then lastThirst=read(player,'THIRST') end
        nextSample=time+K.INTERVAL
        return -- never treat login, unlock or a new character's snapshot as a cost
    end
    if nextSample and time<nextSample then return end
    nextSample=time+K.INTERVAL
    for sequence,record in pairs(pending) do
        if time-record.time>5 then pending[sequence]=nil end
    end
    local factors=st.factors or {}
    local value,stats,enum=read(player,'ENDURANCE')
    if value~=nil then
        if lastEndurance~=nil then
            local before=lastEndurance
            local change=value-before
            if change<0 then
                local adjusted,cost=K.drain(before,value,factors.staminaDrain)
                if cost>0 and not multiplayer() and K.roll(st.nodes) then adjusted=before end
                local applied=write(stats,enum,adjusted)
                lastEndurance=applied or value
                if applied and cost>0 and multiplayer() and sendClientCommand then
                    serial=serial+1
                    pending[serial]={cost=math.max(0,before-applied),time=time,player=player}
                    sendClientCommand(player,K.MODULE,'EnduranceAttempt',{
                        sequence=serial,session=session,before=before,after=value})
                end
            elseif change>0 then
                local regen=K.factor(factors.staminaRegen,1,0.10,10)
                lastEndurance=write(stats,enum,before+change*regen) or value
            else lastEndurance=value end
        else lastEndurance=value end
    end
    -- SP already has a single native thirst watcher. In MP only the active
    -- final node hands that stat over here, with the FULL final factor.
    if multiplayer() then
        local thirst,thirstStats,thirstEnum=read(player,'THIRST')
        if thirst~=nil then
            if lastThirst~=nil and thirst>lastThirst then
                local factor=K.factor(factors.thirstGain,1,0.05,5)
                lastThirst=write(thirstStats,thirstEnum,lastThirst+(thirst-lastThirst)*factor) or thirst
            else lastThirst=thirst end -- drinking decreases thirst without a penalty
        end
    end
end
function Watcher.result(args)
    if not multiplayer() or type(args)~='table' or args.session~=session
        or not K.finite(args.sequence) or not K.finite(args.refund) or args.refund<=0 or args.won~=true then
        if type(args)=='table' and args.session==session and K.finite(args.sequence) then pending[args.sequence]=nil end
        return false
    end
    local record=pending[args.sequence]
    pending[args.sequence]=nil -- an acknowledgement can never be applied twice
    if not record or record.player~=owner or now()-record.time>5 then return false end
    local st=playerState(owner)
    if not st or not K.active(st.nodes) or (owner.isDead and owner:isDead()) then return false end
    local value,stats,enum=read(owner,'ENDURANCE')
    if value==nil then return false end
    -- Server authorization cancels exactly what this sample charged. Using
    -- the cached local cost also handles an equipment change while in flight.
    local refund=record.cost
    local applied=write(stats,enum,value+refund)
    if not applied then return false end
    -- Shift the sample baseline by only our actual refund. Native consumption
    -- or recovery since the last sample is still detected on the next poll.
    if lastEndurance~=nil then lastEndurance=K.clamp(lastEndurance+applied-value,0,1) end
    return true
end
require('PRPGE_Tick').Add(Watcher.poll,1,'EnduranceKeystone')
Events.OnServerCommand.Add(function(module,command,args)
    if module==K.MODULE and command=='EnduranceResult' then Watcher.result(args) end
end)
Events.OnGameStart.Add(clear)
if Events.OnCreatePlayer then Events.OnCreatePlayer.Add(clear) end
return Watcher
