-- Project RPG: server-authoritative horde raid status for the movable HUD.
-- No changes to raid spawning, aggro, chance, or cooldown calculations.
local Raid = require('RPG_Shared_HordeRaid')
local Config=require 'RPG_Shared_HUDConfig'
local MODULE = 'RPGSkillTree'
local CMD_STATE = 'HordeHUDState'
local PREF_KEY = 'ProjectRPG_HordeHUD_v1'

local function isMP()
    if type(isServer)=='function' and isServer() then return true end
    return type(isMultiplayer) == 'function' and isMultiplayer()
end

local function snapshot()
    local st = Raid.worldState and Raid.worldState() or nil
    local now = Raid.worldTime and Raid.worldTime() or 0
    if not st then return {ready=true} end
    local start = tonumber(st.startsAt) or 0
    local finish = tonumber(st.endsAt) or 0
    local nextAt = tonumber(st.nextEligibleAt) or 0
    -- Use the server's world clock to avoid showing an expired raid as active
    -- when its update callback has not yet run this minute.
    local active = st.active == true and now < finish
    return {
        active=active, owner=active and st.owner or nil,
        startsAt=start, endsAt=finish, nextEligibleAt=nextAt,
        spawned=tonumber(st.spawned) or 0,
        eligibleKillRolls=tonumber(st.eligibleKillRolls) or 0,
        targetCount=tonumber(st.targetCount) or Raid.TOTAL_ZOMBIES,
    }
end

local function validCoord(n)
    return type(n)=='number' and n==n and n>=0 and n<=10000
end

local function sendSnapshot(player, includePrefs)
    if not player or not sendServerCommand then return end
    local s=snapshot()
    if includePrefs and player.getModData then
        local md=player:getModData()
        local prefs=md and md[PREF_KEY] or nil
        if type(prefs)=='table' then
            s.x=tonumber(prefs.x)
            s.y=tonumber(prefs.y)
            if type(prefs.visible)=='boolean' then s.visible=prefs.visible end
        end
        s.hudPrefs=Config.read('raid',prefs)
        s.hudPrefsRevision=type(prefs)=='table' and (tonumber(prefs.hudPrefsRevision) or 0) or 0
        s.hasPrefs=true
    end
    sendServerCommand(player,MODULE,CMD_STATE,s)
end

local function onCommand(module, command, player, args)
    if not isMP() or module~=MODULE or not player then return end
    if command=='HordeHUDRequest' then
        sendSnapshot(player,true)
    elseif command=='HordeHUDSave' then
        if type(args)~='table' then return end
        -- Accept position-only saves and visibility-only saves, preserving both.
        local savingPosition=(args.x~=nil or args.y~=nil)
        local savingVisibility=(type(args.visible)=='boolean')
        if savingPosition and (not validCoord(args.x) or not validCoord(args.y)) then return end
        local md=player:getModData()
        if not md then return end
        local prefs=md[PREF_KEY]
        if type(prefs)~='table' then prefs={} end
        local savingCosmetics=Config.apply('raid',prefs,args)
        if not savingPosition and not savingVisibility and not savingCosmetics then return end
        if savingPosition then
            prefs.x=math.floor(args.x)
            prefs.y=math.floor(args.y)
        end
        if savingVisibility then prefs.visible=args.visible end
        prefs.hudPrefsRevision=(tonumber(prefs.hudPrefsRevision) or 0)+1
        md[PREF_KEY]=prefs
        if player.transmitModData then player:transmitModData() end
        sendSnapshot(player,true)
    end
end

-- Survivor PDA v0.10.115: the status goes out when it changed (and once a minute as a keep-alive), not every
-- game minute to everyone; a client asking (HordeHUDRequest) always gets it.
local lastSig, lastAll = nil, 0
local function signature(s)
    local keys={}
    for k in pairs(s) do keys[#keys+1]=tostring(k) end
    table.sort(keys)
    local out={}
    for _,k in ipairs(keys) do out[#out+1]=k..'='..tostring(s[k]) end
    return table.concat(out,';')
end
local function onMinute()
    if not isMP() then return end
    local players = getOnlinePlayers and getOnlinePlayers() or nil
    if not players then return end
    local sig=signature(snapshot())
    local nowMs=getTimestampMs and getTimestampMs() or 0
    if sig==lastSig and nowMs-lastAll<60000 then return end
    lastSig,lastAll=sig,nowMs
    for i=0,players:size()-1 do
        sendSnapshot(players:get(i),false)
    end
end

Events.OnClientCommand.Add(onCommand)
Events.EveryOneMinute.Add(onMinute)
return true
