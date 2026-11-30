-- RPG Skill Tree - SP XP Watcher, B42.21
-- Runs in the CLIENT in-game OnTick context (not lua/server).
-- Sends no network packets. SP uses the existing direct command router;
-- MP continues using server-owned zombie-death events.
local TICK_INTERVAL = 15
local frames = 0
local lastPlayer = nil
local lastKills = nil
local warnedNoGetter = false
local started = false
local tickConfirmed = false

local function isSP()
    -- Build 42's documented global is isMultiplayer(), not isSinglePlayer().
    return isMultiplayer ~= nil and not isMultiplayer()
end

local function poll()
    if not tickConfirmed then
        tickConfirmed = true
        local mode = isMultiplayer and tostring(isMultiplayer()) or 'unavailable'
        print('[RPG XP][SP] OnTick fired; isMultiplayer=' .. mode)
    end
    if not isSP() then return end
    frames = frames + 1
    if frames % TICK_INTERVAL ~= 0 then return end

    local player = (getPlayer and getPlayer()) or nil
    if not player then return end
    if player ~= lastPlayer then
        lastPlayer = player
        lastKills = nil
        started = false
    end
    local ok, raw = pcall(function() return player:getZombieKills() end)
    local kills = ok and tonumber(raw) or nil
    if kills == nil then
        if not warnedNoGetter then
            print('[RPG XP][SP] ERROR reading zombie kills: ' .. tostring(raw))
            warnedNoGetter = true
        end
        return
    end
    kills = math.max(0, math.floor(kills))

    if not started then
        print(string.format('[RPG XP][SP] client watcher active, recorded kills=%d', kills))
        started = true
    end
    if lastKills ~= nil and kills == lastKills then return end

    -- Allow retries if the server-side SP dispatcher has not loaded yet.
    if type(RPG_SP_DispatchCommand) ~= 'function' then
        if not warnedNoGetter then
            print('[RPG XP][SP] Waiting for RPG_SP_DispatchCommand')
            warnedNoGetter = true
        end
        return
    end
    local okDispatch, sent = pcall(RPG_SP_DispatchCommand, player, 'SPKillCounterUpdate', {})
    if not okDispatch then
        print('[RPG XP][SP] ERROR dispatch: ' .. tostring(sent))
        return
    end
    if sent == true then lastKills = kills end
end

if Events and Events.OnTick then
    require('PRPGE_Tick').Add(poll,1,'SPXP')
    print('[RPG XP][SP] client OnTick watcher registered')
else
    print('[RPG XP][SP] ERROR: Events.OnTick unavailable in client')
end
return true
