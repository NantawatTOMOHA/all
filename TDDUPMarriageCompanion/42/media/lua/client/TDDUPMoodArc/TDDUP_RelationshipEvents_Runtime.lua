pcall(require, "TDDUPMoodArc/TDDUP_RelationshipEvents")

local function d2(a, b)
    if not a or not b or not a.getX or not b.getX then return 999999 end
    local ok, ax, ay, az, bx, by, bz = pcall(function()
        return a:getX(), a:getY(), a:getZ(), b:getX(), b:getY(), b:getZ()
    end)
    if not ok or az ~= bz then return 999999 end
    local dx, dy = ax - bx, ay - by
    return dx * dx + dy * dy
end

local function onZombieDead(zombie)
    if not zombie or not TDDUP or not TDDUP.RelationshipEvents then return end
    local M = TDDUP.MoodArc
    if not M or not M.GetActiveSpouse then return end

    local spouse = nil
    local player = (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer()) or nil
    pcall(function() spouse = M.GetActiveSpouse() end)
    if not player or not spouse then return end

    local attacker = nil
    pcall(function()
        if zombie.getAttackedBy then attacker = zombie:getAttackedBy() end
    end)
    if attacker ~= spouse then return end

    -- Count as protective combat only when the killed zombie was close enough to
    -- the player to plausibly be part of their immediate danger.
    if d2(zombie, player) > 16 then return end

    pcall(TDDUP.RelationshipEvents.Emit, "combat_protection", spouse, player, {
        proximityTiles = math.sqrt(d2(zombie, player))
    })
end

if Events and Events.OnZombieDead then
    Events.OnZombieDead.Add(onZombieDead)
end

print("[TDDUPRelationshipEvents] client protection bridge loaded OnZombieDead="
    .. tostring(Events and Events.OnZombieDead ~= nil))
