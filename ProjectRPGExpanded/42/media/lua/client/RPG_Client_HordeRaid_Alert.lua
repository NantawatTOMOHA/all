-- Horde raid alerts; localized on each recipient's client.
if Events and Events.OnServerCommand then
    Events.OnServerCommand.Add(function(module,command,args)
        if module~='RPGSkillTree' or command~='HordeRaidAlert' then return end
        local player=(getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer())
        if not player or not player.Say or not getText then return end
        local phase=args and args.phase
        if phase=='start' then
            player:Say(getText('UI_RPG_HordeRaid_Start'))
        elseif phase=='end' then
            player:Say(getText('UI_RPG_HordeRaid_End'))
        end
    end)
end
return true
