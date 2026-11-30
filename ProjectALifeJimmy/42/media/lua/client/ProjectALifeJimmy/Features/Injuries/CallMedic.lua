-- "Call the medic" on the right-click menu: shown to a player with a wound that needs treating who has a base. The
-- server finds a medic of theirs close enough and sends them over (MedicServer.lua "medicCall", which answers with a
-- notice: on the way, no medic near, or not hurt).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Features/Injuries/Medic"
local J = ProjectALifeJimmy
local Md = J.Medic

local C = {}
Md.call = C

-- Should this player see the entry? Hurt (something a medic treats), and a member of a base.
function C.offered(player)
    if not Md.on() or player == nil or #Md.playerNeeds(player) == 0 then return false end
    local B = J.BaseAreas
    if B == nil or type(B.basesFor) ~= "function" then return false end
    local who = B.who(player)
    return #B.basesFor(who.key, who.faction, false) > 0
end

function C.fill(playerNum, context)
    local player = getSpecificPlayer(playerNum)
    if not C.offered(player) then return end
    context:addOption(J.t("ContextMenu_ALJ_Medic_Call"), player, function(p) J.Menu.run(p, "medicCall", {}) end)
end

if Events ~= nil and Events.OnFillWorldObjectContextMenu then
    Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldObjects, test)
        if test then return end
        pcall(C.fill, playerNum, context)
    end)
end

return C
