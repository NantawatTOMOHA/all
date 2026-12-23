require "TDDUPMarriageCompanion/TDDUPMC_PublicCompanionGuard"

local function boot(reason)
    TDDUPMarriageCompanion.ApplyPublicGuards(reason)
end

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function() boot("OnGameStart") end)
end

if Events and Events.OnCreatePlayer then
    Events.OnCreatePlayer.Add(function() boot("OnCreatePlayer") end)
end

return TDDUPMarriageCompanion
