-- Tower guards hold their post (shared: on the machine running the NPC). A guard posted upstairs (a tower, a roof, an
-- upper floor) ran down the stairs in a raid to shoot from the ground: for a target on another floor A-Life's
-- SquadTactics.combatDestination answers the target's own spot with tactic "cross_floor" (and a ranged fighter's arc,
-- advance and fall-back points carry the target's floor too), Combat.leashedPoint clamps only x and y and keeps that
-- floor, so the clamped point was on the ground within the 6-tile garrison leash and the path went down the stairs.
-- Here, for a resident on their own post (jimmyTargetHold) above the ground floor, standing on the post's floor with a
-- gun in hand, an answer that would take them to another floor becomes a hold: they stay up and fire whenever A-Life's
-- own line check says the shot is there. They still go when the enemy is close (within closeTiles flat: someone at the
-- foot of the stairs) or out of sight (A-Life's last line check not clear for unseenMs: a roofed or walled top it can't
-- shoot from, ALifeLineOfFire's storey rule). Melee guards keep A-Life's way.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local T = R.towerPost or {}
R.towerPost = T
T.closeTiles = 4        -- an enemy this close (flat) on another floor: A-Life's way (down the stairs)
T.unseenMs = 8000       -- A-Life's line check not clear this long: A-Life's way
T.resetMs = 20000       -- asked again after this long: a new engagement (the unseen clock starts over)
T.seen = T.seen or {}   -- uid -> { clearAt, askedAt }
T.metrics = T.metrics or { held = 0, released = 0 }

local function xyz(obj)
    local _, x = J.call(obj, "getX")
    local _, y = J.call(obj, "getY")
    local _, z = J.call(obj, "getZ")
    if tonumber(x) == nil or tonumber(y) == nil then return nil end
    return x, y, tonumber(z) or 0
end

-- Should A-Life's answer (destination, tactic) for this fight be a hold instead? See above. ranged: A-Life's own
-- "is the weapon ranged" for this fight (combatDestination's seventh argument).
function T.holds(actor, shell, target, destination, tactic, ranged, now)
    if ranged ~= true or (destination == nil and tactic ~= "cross_floor") then return false end
    local m = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    if m == nil or m.jimmyTargetHold ~= true or R.residentOf(actor) == nil or R.companionAway(actor) then return false end
    local post = type(m.jimmyTarget) == "table" and m.jimmyTarget or m.garrisonPost   -- (their post: garrisonPost can be a leg on the way)
    if type(post) ~= "table" or tonumber(post.x) == nil then return false end
    local floor = J.floorOf(post.z)
    if floor < 1 then return false end
    local sx, sy, sz = xyz(shell)
    if sx == nil or J.floorOf(sz) ~= floor then return false end
    if tactic ~= "cross_floor" and (type(destination) ~= "table" or J.floorOf(destination.z) == floor) then return false end
    local tx, ty = xyz(target)
    if tx == nil or (tx - sx) ^ 2 + (ty - sy) ^ 2 <= T.closeTiles * T.closeTiles then return false end
    now = tonumber(now) or J.nowMs()
    local uid = actor.uid or ""
    local seen = T.seen[uid]
    if seen == nil or now - seen.askedAt > T.resetMs or now < seen.askedAt then
        seen = { clearAt = now, askedAt = now }
        T.seen[uid] = seen
    end
    seen.askedAt = now
    local _, data = J.call(shell, "getModData")
    if type(data) == "table" and data.ProjectALifeLastLineClear == true then seen.clearAt = now end
    if now - seen.clearAt > T.unseenMs then
        T.metrics.released = T.metrics.released + 1
        return false
    end
    return true
end

function T.install()
    J.wrap("residents", "ProjectALife.SquadTactics", "combatDestination", function(original)
        return function(actor, shell, target, desiredRange, canRun, now, ranged, reach, ...)
            local destination, pace, tactic = original(actor, shell, target, desiredRange, canRun, now, ranged, reach, ...)
            if J.enabled("residents") then
                local ok, hold = pcall(T.holds, actor, shell, target, destination, tactic, ranged, now)
                if ok and hold then
                    T.metrics.held = T.metrics.held + 1
                    return nil, "walk", "hold"
                end
            end
            return destination, pace, tactic
        end
    end)
end

return T
