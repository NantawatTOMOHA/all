-- Move watch (diagnostics only, changes no behaviour): NPCs that have
-- somewhere to go but aren't getting there.
-- Every Movement.begin is remembered per NPC (A-Life's move action and its
-- target). While that action is still running, an NPC that hasn't covered a
-- tile in stuckMs, and isn't at its target, is counted stuck once per episode
-- and logged with what it was doing and A-Life's path phase:
--   started   the pathfinder has a path; not moving = running in place / blocked
--   pending   still waiting on a path
--   failed    the shell fell back to idle
--   cancelled the path was dropped but A-Life still thinks it's moving
-- The episode ends as "recovered" (moving again) or with the action's final
-- status (complete / failed / cancelled / ...). Re-issuing a move to the same
-- NPC keeps the stationary timer, so repathing in place still counts. Time spent
-- at a door or window (A-Life's obstacle traversal: unlocking, climbing, picking)
-- isn't stuck, as for Residents' mover; an episode that starts waiting to get in
-- or out at a closed door (one within a tile, and the NPC and its target on
-- different sides of a building's walls) is counted as such too
-- (metrics.atDoor): waiting on a locked door is not a detour problem.
-- A move A-Life turns down (Movement.begin answers nil and a reason) is counted by reason, and for an NPC under a
-- player's order (Friendlies', the Full test's) or a resident (memory.jimmyResident) logged once per reason every
-- refusalLogMs: an order whose walk is refused leaves the NPC to its own routine (0.4.3, the fifth Full test's
-- followers); a resident's refused walks were counted and never logged, so the 2026-10-02 Full test's 41
-- movement_goal_refused named nobody and no goal.
-- Runs where NPC AI runs (MP clients too).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Watch = { moves = {}, sampleMs = 2000, stuckMs = 10000, movedTiles = 1.0, arrivedTiles = 1.5,
    logEveryMs = 10000, nextSampleMs = 0, nextLogMs = 0, refusals = {}, refusalLogMs = 30000,
    metrics = { stuck = 0, recovered = 0, atDoor = 0, recoveredAtDoor = 0, ended = {}, byPhase = {}, byKind = {}, refused = {} } }
J.MoveWatch = Watch

local function xyz(shell)
    local okX, x = J.call(shell, "getX")
    local okY, y = J.call(shell, "getY")
    local okZ, z = J.call(shell, "getZ")
    if okX and okY and tonumber(x) and tonumber(y) then return x, y, okZ and z or 0 end
    return nil
end

local function bump(map, key) key = tostring(key or "?") map[key] = (map[key] or 0) + 1 end

local function stateOf(uid)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and decisions.states[uid]
    if type(state) ~= "table" then return "?", "?" end
    return tostring(state.kind or "?"), tostring(state.intent or "?")
end

local function phaseOf(shell)
    local movement = ProjectALife and ProjectALife.Movement
    if movement == nil or type(movement.pathPhase) ~= "function" then return "?" end
    local ok, phase = pcall(movement.pathPhase, shell)
    return ok and tostring(phase) or "?"
end

local function listOf(specials)   -- (a Java list as a Lua array)
    if type(specials) == "table" and specials.size == nil then return specials end
    local out = {}
    local _, size = J.call(specials, "size")
    for i = 0, (tonumber(size) or 0) - 1 do local _, o = J.call(specials, "get", i) out[#out + 1] = o end
    return out
end

-- Waiting to get in or out at a closed door: the shell and its move target on different sides of a building's walls
-- (getBuilding differs: one in and one out, or two buildings), and a closed door within a tile of where it stands (on its
-- square or a neighbour's: a door on a square's east or south edge belongs to the square beyond it). Any door, window
-- or frame near by was too broad: most tiles along a wall have one, and genuine stuck episodes dropped out.
function Watch.atClosedDoor(x, y, z, tx, ty, tz)
    if tx == nil or ty == nil or type(getCell) ~= "function" then return false end
    local okC, cell = pcall(getCell)
    if not okC or cell == nil then return false end
    local fz = math.floor(tonumber(z) or 0)
    local _, here = J.call(cell, "getGridSquare", math.floor(x), math.floor(y), fz)
    local _, there = J.call(cell, "getGridSquare", math.floor(tx), math.floor(ty), math.floor(tonumber(tz) or fz))
    local okA, a = J.call(here, "getBuilding")
    local okB, b = J.call(there, "getBuilding")
    if not (okA and okB) or a == b then return false end
    for dx = -1, 1 do
        for dy = -1, 1 do
            local _, sq = J.call(cell, "getGridSquare", math.floor(x) + dx, math.floor(y) + dy, fz)
            local _, specials = J.call(sq, "getSpecialObjects")
            for _, obj in ipairs(listOf(specials)) do
                local door = J.isa(obj, "IsoDoor")
                if not door and J.isa(obj, "IsoThumpable") then local _, d = J.call(obj, "isDoor") door = d == true end
                if door then
                    local _, open = J.call(obj, "IsOpen")
                    if open ~= true then return true end
                end
            end
        end
    end
    return false
end

local function note(now, text)
    if now < Watch.nextLogMs then return end
    Watch.nextLogMs = now + Watch.logEveryMs
    J.log("move watch: " .. text)
end

function Watch.track(actor, shell, action, now)
    if type(actor) ~= "table" or actor.uid == nil or type(action) ~= "table" then return end
    local x, y = xyz(shell)
    if x == nil then return end
    local rec = Watch.moves[actor.uid]
    if rec == nil or rec.shell ~= shell then
        rec = { shell = shell, x = x, y = y, atMs = now }
        Watch.moves[actor.uid] = rec
    end
    rec.action = action
end

-- A-Life turned a move down (Movement.begin: nil, reason).
function Watch.refused(actor, target, reason, now)
    if type(actor) ~= "table" or actor.uid == nil then return end
    local key = tostring(reason or "?")
    bump(Watch.metrics.refused, key)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local order = decisions and type(decisions.orders) == "table" and decisions.orders[actor.uid] or nil
    if type(order) ~= "table" or order.source ~= "player" then order = nil end
    local resident = type(actor.memory) == "table" and type(actor.memory.jimmyResident) == "table"
    if order == nil and not resident then return end
    local last = Watch.refusals[actor.uid]
    if last and last.reason == key and now - last.atMs < Watch.refusalLogMs then return end
    Watch.refusals[actor.uid] = { reason = key, atMs = now }
    local tx, ty = type(target) == "table" and tonumber(target.x) or nil, type(target) == "table" and tonumber(target.y) or nil
    local tz = type(target) == "table" and tonumber(target.z) or nil
    local kind, intent = stateOf(actor.uid)
    J.log(string.format("move watch: %s (%s) %s: A-Life turned down a walk to %s (%s); doing %s/%s", tostring(actor.uid),
        J.nameOf(actor, "?"), order and ("under a player's " .. tostring(order.kind) .. " order") or "a resident",
        tx and ty and (math.floor(tx) .. "," .. math.floor(ty) .. "," .. math.floor(tz or 0)) or "?", key, kind, intent))
end

function Watch.sample(now)
    for uid, rec in pairs(Watch.moves) do
        local action = rec.action
        local x, y, z = xyz(rec.shell)
        if x == nil or type(action) ~= "table" or action.status ~= "running" then
            if rec.flaggedAtMs then
                local outcome = type(action) == "table" and tostring(action.status or "?") or "gone"
                bump(Watch.metrics.ended, outcome)
                note(now, string.format("%s move ended (%s) after %ds stuck", uid, outcome,
                    math.floor((now - rec.flaggedAtMs) / 1000 + Watch.stuckMs / 1000)))
            end
            Watch.moves[uid] = nil
        else
            local dx, dy = x - rec.x, y - rec.y
            local traversal = ProjectALife and ProjectALife.ObstacleTraversal
            local busy = traversal and type(traversal.active) == "table" and traversal.active[rec.shell] ~= nil
            if dx * dx + dy * dy >= Watch.movedTiles * Watch.movedTiles then
                if rec.flaggedAtMs then
                    Watch.metrics.recovered = Watch.metrics.recovered + 1
                    if rec.atDoor then Watch.metrics.recoveredAtDoor = (Watch.metrics.recoveredAtDoor or 0) + 1 end
                    note(now, string.format("%s moving again after %ds stuck", uid,
                        math.floor((now - rec.atMs) / 1000)))
                end
                rec.x, rec.y, rec.atMs, rec.flaggedAtMs, rec.atDoor = x, y, now, nil, nil
            elseif busy and rec.flaggedAtMs == nil then
                rec.atMs = now   -- (at a door or window: not stuck while it lasts)
            elseif rec.flaggedAtMs == nil and now - rec.atMs >= Watch.stuckMs then
                local target = type(action.target) == "table" and action.target or nil
                local tx, ty = target and tonumber(target.x), target and tonumber(target.y)
                if ty == nil then tx = nil end
                local far = tx == nil or (tx - x) ^ 2 + (ty - y) ^ 2 > Watch.arrivedTiles ^ 2
                if far then
                    rec.flaggedAtMs = now
                    local kind, intent = stateOf(uid)
                    local phase = phaseOf(rec.shell)
                    Watch.metrics.stuck = Watch.metrics.stuck + 1
                    rec.atDoor = Watch.atClosedDoor(x, y, z, tx, ty, target and target.z) or nil
                    if rec.atDoor then Watch.metrics.atDoor = (Watch.metrics.atDoor or 0) + 1 end
                    bump(Watch.metrics.byPhase, phase)
                    bump(Watch.metrics.byKind, kind)
                    -- who, and (residents) what they're meant to be doing and where their spot is
                    local actors = ProjectALife and ProjectALife.ActorRegistry
                    local record = actors and actors.read(uid)
                    local m = record and type(record.memory) == "table" and record.memory or {}
                    local task = type(m.jimmyTask) == "table" and m.jimmyTask or nil
                    local spot = type(m.garrisonPost) == "table" and m.garrisonPost or nil
                    local extra = task and string.format(", task %s (%s)%s", tostring(task.kind), tostring(task.text),
                        spot and string.format(", spot %d,%d,%d", math.floor(spot.x), math.floor(spot.y), math.floor(tonumber(spot.z) or 0)) or "") or ""
                    note(now, string.format("%s (%s) stuck %ds at %d,%d,%d -> %s (%s tiles away) doing %s/%s, action %s, path %s%s%s",
                        uid, J.nameOf(record, "?"), math.floor((now - rec.atMs) / 1000), math.floor(x), math.floor(y), math.floor(z or 0),
                        tx and (math.floor(tx) .. "," .. math.floor(ty)) or "?",
                        tx and string.format("%.1f", math.sqrt((tx - x) ^ 2 + (ty - y) ^ 2)) or "?",
                        kind, intent, tostring(action.kind or "?"), phase, extra, rec.atDoor and ", waiting at a closed door to get in or out" or ""))
                end
            end
        end
    end
end

J.feature{
    id = "move_watch", option = "Diagnostics_Enabled", default = false,
    diag = function(delta, side)
        if side ~= "ai" then return nil end
        local moving = 0
        for _ in pairs(Watch.moves) do moving = moving + 1 end
        local fields = { moving_npcs = moving,
            move_stuck = delta("move_stuck", Watch.metrics.stuck),
            move_recovered = delta("move_recovered", Watch.metrics.recovered),
            move_stuck_at_door = delta("move_stuck_at_door", Watch.metrics.atDoor or 0) }
        for key, n in pairs(Watch.metrics.byPhase) do
            local d = delta("move_phase." .. key, n)
            if d > 0 then fields["move_stuck_path_" .. key] = d end
        end
        for key, n in pairs(Watch.metrics.byKind) do
            local d = delta("move_kind." .. key, n)
            if d > 0 then fields["move_stuck_doing_" .. key] = d end
        end
        for key, n in pairs(Watch.metrics.ended) do
            local d = delta("move_ended." .. key, n)
            if d > 0 then fields["move_ended_" .. key] = d end
        end
        for key, n in pairs(Watch.metrics.refused) do
            local d = delta("move_refused." .. key, n)
            if d > 0 then fields["move_refused_" .. key] = d end
        end
        return fields
    end,
    install = function()
        J.wrap("move_watch", "ProjectALife.Movement", "begin", function(original)
            return function(actor, shell, target, options, ...)
                local action, reason = original(actor, shell, target, options, ...)
                if action ~= nil and J.enabled("move_watch") then
                    pcall(Watch.track, actor, shell, action, J.nowMs())
                elseif action == nil and J.enabled("move_watch") then
                    pcall(Watch.refused, actor, target, reason, J.nowMs())
                end
                return action, reason
            end
        end)
    end,
}

local function onTick()
    if not J.enabled("move_watch") then return end
    local now = J.nowMs()
    if now < Watch.nextSampleMs then return end
    Watch.nextSampleMs = now + Watch.sampleMs
    local ok, err = pcall(Watch.sample, now)
    if not ok then J.log("move watch failed: " .. tostring(err)) end
end

if Events ~= nil and Events.OnTick then Events.OnTick.Add(onTick) end

return Watch
