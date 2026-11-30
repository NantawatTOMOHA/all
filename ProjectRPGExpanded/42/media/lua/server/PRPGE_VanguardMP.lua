-- Project RPG Expanded v0.9 multiplayer combat and healing authority.
-- The client-side XP hook is separate because AddXP is a client event in B42.
local E=require 'PRPGE_VanguardEffects'
local function mp() return isServer and isServer() end
local function eachPlayer(fn)
    if not getOnlinePlayers then return end
    local players=getOnlinePlayers()
    if not players then return end
    for i=0,players:size()-1 do
        local p=players:get(i)
        if p then fn(p) end
    end
end
if Events then
    Events.OnWeaponHitXp.Add(function(...) if mp() then E.OnWeaponHitXP(...) end end)
    Events.OnWeaponSwing.Add(function(...) if mp() then E.OnWeaponSwing(...) end end)
    require('PRPGE_Tick').Add(function() if mp() then eachPlayer(E.TickPlayer) end end,1,'VanguardMP')
    require('PRPGE_Tick').Add(function() if mp() then eachPlayer(E.HealthPlayer) end end,60,'VanguardHealthMP')   -- 1.0.12 review: as often as single player
end
print('[PRPGE v0.9] Multiplayer combat callbacks installed; in-game verification required')
