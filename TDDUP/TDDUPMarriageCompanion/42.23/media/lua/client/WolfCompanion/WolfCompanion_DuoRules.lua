-- Framework-ready passive duo helpers.
-- This file intentionally does not own traversal, pathing, melee, firearm,
-- or simulated combat. It only exposes pair lookup/range helpers used by
-- relationship, survival, and injury-state modules.

WolfCompanion = WolfCompanion or {}

WolfCompanion.Duo = WolfCompanion.Duo or {}
WolfCompanion.Duo.traversalSyncRange = WolfCompanion.Duo.traversalSyncRange or 2.75

function WolfCompanion.getDuo()
    local leader = getSpecificPlayer and getSpecificPlayer(0) or nil
    local follower = nil

    if WolfCompanion.members then
        for i = 1, #WolfCompanion.members do
            local member = WolfCompanion.members[i]
            if member and member ~= leader and WolfCompanion.isValidCharacter and WolfCompanion.isValidCharacter(member) then
                follower = member
                break
            end
        end
    end

    return leader, follower
end

function WolfCompanion.isFollowerCloseForDuo(range)
    local leader, follower = WolfCompanion.getDuo()
    if not leader or not follower then return false end
    if WolfCompanion.sameZ and not WolfCompanion.sameZ(leader, follower) then return false end
    if WolfCompanion.distance then
        return WolfCompanion.distance(leader, follower) <= (range or WolfCompanion.Duo.traversalSyncRange or 2.75)
    end
    return false
end

function WolfCompanion.updateDuoTick()
    -- Reserved as passive compatibility hook only.
end

