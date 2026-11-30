-- Project RPG 1.10.00 WIP: server-authoritative Mythic Scout Artifact.
-- No client-provided kill messages are trusted. SP uses native kill statistics
-- in the corresponding client watcher, like RPG_Client_SP_RandomboxDrop.
local Scout=require('RPG_Shared_ScoutArtifact')
local isMP=(type(isServer)=='function' and isServer()) or false
local RADAR_POSITION_KEY='ProjectRPG_ScoutRadarPosition_v1'
if not isMP then return true end

local function onZombieDead(zombie)
    if not zombie then return end
    local killer=nil
    if zombie.getAttackedBy then killer=zombie:getAttackedBy() end
    if (not killer or not instanceof or not instanceof(killer,'IsoPlayer')) and zombie.getLastHitBy then
        killer=zombie:getLastHitBy()
    end
    if not killer or not instanceof or not instanceof(killer,'IsoPlayer') then return end
    if killer.isDead and killer:isDead() then return end
    if not require('PRPGE_KillGuard').First(zombie, 'scout') then return end   -- Survivor PDA 1.0.3: one roll per real death
    -- A death event can be delivered twice by other mods: one 5% roll per kill.
    if zombie.getModData then
        local ok,md=pcall(function() return zombie:getModData() end)
        if ok and md then
            if md.ProjectRPGScoutProcessed then return end
            md.ProjectRPGScoutProcessed=true
        end
    end
    if not Scout.isEquipped(killer) or not Scout.roll() then return end
    if sendServerCommand then
        local prefs=killer.getModData and killer:getModData()[RADAR_POSITION_KEY] or nil
        local x,y=nil,nil
        if type(prefs)=='table' then
            x,y=tonumber(prefs.x),tonumber(prefs.y)
        end
        sendServerCommand(killer,Scout.MODULE,'Pulse',{
            radius=Scout.RADIUS,duration=Scout.DURATION_MS,
            radarX=x,radarY=y
        })
    end
end

local function onClientCommand(module,command,player,args)
    if module~=Scout.MODULE or command~='SaveRadarPosition' then return end
    if not player or not player.getModData or type(args)~='table' then return end
    local x,y=tonumber(args.x),tonumber(args.y)
    -- Position only: reject malformed, NaN or out-of-range client values.
    if not x or not y or x~=x or y~=y or x<0 or y<0 or x>65535 or y>65535 then return end
    local md=player:getModData()
    if not md then return end
    md[RADAR_POSITION_KEY]={x=math.floor(x),y=math.floor(y)}
    if player.transmitModData then player:transmitModData() end
end

if Events then
    if Events.OnClientCommand then Events.OnClientCommand.Add(onClientCommand) end
    if Events.OnZombieDead and Events.OnZombieDead.Add then
        Events.OnZombieDead.Add(onZombieDead)
    elseif Events.OnCharacterDeath and Events.OnCharacterDeath.Add then
        Events.OnCharacterDeath.Add(function(chr)
            if chr and instanceof and instanceof(chr,'IsoZombie') then
                onZombieDead(chr)
            end
        end)
    end
end
return true
