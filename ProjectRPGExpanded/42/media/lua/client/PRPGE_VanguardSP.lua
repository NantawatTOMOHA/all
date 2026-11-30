local E=require 'PRPGE_VanguardEffects'
local function isOwnLocalPlayer(p) return p and p.isLocalPlayer and p:isLocalPlayer() end
local function singleplayer() return not (isMultiplayer and isMultiplayer()) end
local tickCount=0
local healthCounter=0
if Events then
    -- Perk XP can be awarded without Events.AddXP in Build 42 weapon combat.
    -- Sample actual accumulated XP instead; never register an AddXP handler here.
    require('PRPGE_Tick').AddPlayer(function(player)
        if isOwnLocalPlayer(player) then
            tickCount=tickCount+1
            if tickCount%6==0 then require('PRPGE_SkillXP').Poll(player) end
        end
        if singleplayer() then
            E.TickPlayer(player)
            if isOwnLocalPlayer(player) then
                healthCounter=healthCounter+1
                if healthCounter%60==0 then E.HealthPlayer(player) end
            end
        end
    end)
    Events.OnWeaponHitXp.Add(function(...) if singleplayer() then E.OnWeaponHitXP(...) end end)
    Events.OnWeaponSwing.Add(function(...) if singleplayer() then E.OnWeaponSwing(...) end end)
end
print('[PRPGE v0.9.7] Real-XP observer installed; Axe/Long Blunt/Strength/Fitness XP logged on first 12 bonuses')
