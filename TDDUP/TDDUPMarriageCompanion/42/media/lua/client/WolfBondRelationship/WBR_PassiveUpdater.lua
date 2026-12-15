pcall(require, "WolfBondRelationship/WBR_State")
local WBR = WolfBondRelationship
WBR.PassiveUpdater = WBR.PassiveUpdater or {}
local U = WBR.PassiveUpdater

local tick = 0

local function getPlayerSafe()
    return (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer()) or nil
end

local function dist2(a,b)
    if not a or not b or not a.getX or not b.getX then return nil end
    local dx = a:getX() - b:getX()
    local dy = a:getY() - b:getY()
    return dx * dx + dy * dy
end

function U.UpdatePair(player, partner)
    if not player or not partner then return false end
    if WBR.State and WBR.State.MarkSeen then
        WBR.State.MarkSeen(player, partner)
        WBR.State.MarkSeen(partner, player)
    end
    local d2 = dist2(player, partner)
    local near = d2 ~= nil and d2 <= 25
    if WBR.State and WBR.State.UpdateLonging then
        WBR.State.UpdateLonging(player, partner, near)
        WBR.State.UpdateLonging(partner, player, near)
    end
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.UpdateActivePair then
        pcall(function() TDDUP.MoodArc.UpdateActivePair("relationship_passive_updater") end)
    end
    return true
end

function U.UpdatePlayerOnly()
    local player = getPlayerSafe()
    local spouse = TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.GetActiveSpouse and TDDUP.MoodArc.GetActiveSpouse() or nil
    if player and spouse then return U.UpdatePair(player, spouse) end
    return false
end

function U.Install()
    if U.installed == true then return end
    U.installed = true
    if Events and Events.EveryTenMinutes then
        Events.EveryTenMinutes.Add(U.UpdatePlayerOnly)
    end
    print("[WolfBondRelationship/TDDUPShim] passive updater installed")
end

U.Install()
return U
