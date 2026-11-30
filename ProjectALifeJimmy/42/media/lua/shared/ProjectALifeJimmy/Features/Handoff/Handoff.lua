-- Carry an NPC's in-progress plan across an MP ownership handoff.
-- When a different player's game takes over an NPC, A-Life's client-local brain
-- starts blank. Stances, clue searches, robbery and squad tasks already resume
-- from record.memory; what is lost is Perception.lastKnown (where the target
-- was last seen - so chases end) and the patrol step.
--
-- Owner: after each DecisionLoop.think, write a compact snapshot to
--   memory.jimmyPlan - only when the last-seen target or patrol step changes
--   materially, and at most every 5s. Each write bumps the record revision, so
--   the owner's next executor report carries memory to the server (which
--   persists the registry) and on to other clients. Keep writes rare.
-- New owner: before its first think for an NPC (no local state yet), seed
--   lastKnown and the patrol step from a fresh snapshot. A-Life's own decision
--   code then resumes the chase/search. Nothing else is forced.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Handoff = {
    written = {},   -- uid -> last snapshot we wrote (for change detection)
    writtenAt = {}, -- uid -> ms of last write
    restored = {},  -- uid -> stamp of the snapshot we last restored
    minWriteMs = 5000,
    maxAgeHours = 0.1, -- snapshot freshness in world hours (~15s at 1h days)
    metrics = { written = 0, restored = 0 },
}
J.Handoff = Handoff

local function active()
    return J.isMultiplayerClient() and J.enabled("handoff")
end

local function playerKeyOf(target)
    local speech = ProjectALife.Speech
    if target == nil or speech == nil or type(speech.playerKey) ~= "function" then return nil end
    local ok, key = pcall(speech.playerKey, target)
    return ok and key or nil
end

-- Compact, plain-data snapshot of uid's plan on this client, or nil.
function Handoff.snapshot(uid, now)
    local perception, tactics = ProjectALife.Perception, ProjectALife.SquadTactics
    local plan = {}
    local entry = perception and perception.lastKnown and perception.lastKnown[uid]
    if type(entry) == "table" and entry.x ~= nil and entry.y ~= nil then
        plan.lk = { x = entry.x, y = entry.y, z = entry.z or 0, kind = entry.kind,
            pk = entry.kind == "player" and playerKeyOf(entry.target) or nil,
            age = math.max(0, (tonumber(now) or 0) - (tonumber(entry.atMs) or now)) }
    end
    local step = tactics and tactics.patrolSteps and tactics.patrolSteps[uid]
    if step ~= nil then plan.ps = step end
    if plan.lk == nil and plan.ps == nil then return nil end
    plan.h = J.worldHours()
    return plan
end

local function changed(old, new)
    if old == nil or new == nil then return old ~= new end
    if old.ps ~= new.ps then return true end
    if (old.lk == nil) ~= (new.lk == nil) then return true end
    if old.lk and new.lk then
        if old.lk.kind ~= new.lk.kind or old.lk.pk ~= new.lk.pk then return true end
        local dx, dy = old.lk.x - new.lk.x, old.lk.y - new.lk.y
        if dx * dx + dy * dy > 4 then return true end
    end
    return false
end

function Handoff.write(uid, now)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.updateTransient) ~= "function" then return false end
    if now - (Handoff.writtenAt[uid] or -math.huge) < Handoff.minWriteMs then return false end
    local plan = Handoff.snapshot(uid, now)
    if not changed(Handoff.written[uid], plan) then return false end
    local record = registry.read and registry.read(uid)
    if record == nil or record.lifecycle ~= "active" then return false end
    local ok = registry.updateTransient(uid, record.revision, function(r)
        r.memory = r.memory or {}
        r.memory.jimmyPlan = plan
    end)
    if ok == nil then return false end
    Handoff.written[uid], Handoff.writtenAt[uid] = plan, now
    Handoff.metrics.written = Handoff.metrics.written + 1
    return true
end

-- Seed client-local state from a fresh snapshot, once per snapshot.
function Handoff.restore(uid, now)
    local decisions = ProjectALife.DecisionLoop
    if decisions == nil or type(decisions.states) ~= "table" or decisions.states[uid] ~= nil then return false end
    local registry = ProjectALife.ActorRegistry
    local record = registry and registry.read and registry.read(uid)
    local plan = record and type(record.memory) == "table" and record.memory.jimmyPlan
    if type(plan) ~= "table" or plan.h == nil then return false end
    if Handoff.restored[uid] == plan.h then return false end
    if J.worldHours() - plan.h > Handoff.maxAgeHours then return false end
    Handoff.restored[uid] = plan.h

    local perception, tactics = ProjectALife.Perception, ProjectALife.SquadTactics
    if plan.lk and perception and type(perception.lastKnown) == "table" and perception.lastKnown[uid] == nil then
        local target
        if plan.lk.pk ~= nil and type(getPlayerFromUsername) == "function" then
            pcall(function() target = getPlayerFromUsername(plan.lk.pk) end)
        end
        -- Allow a few seconds for the report/mirror round trip.
        perception.lastKnown[uid] = { x = plan.lk.x, y = plan.lk.y, z = plan.lk.z, kind = plan.lk.kind,
            target = target, atMs = now - (tonumber(plan.lk.age) or 0) - 3000 }
    end
    if plan.ps ~= nil and tactics and type(tactics.patrolSteps) == "table" and tactics.patrolSteps[uid] == nil then
        tactics.patrolSteps[uid] = plan.ps
    end
    Handoff.metrics.restored = Handoff.metrics.restored + 1
    return true
end

J.feature{
    id = "handoff", option = "Handoff_Enabled",
    diag = function(delta, side)
        if side ~= "ai" then return nil end
        return { handoff_written = delta("handoff_written", Handoff.metrics.written),
            handoff_restored = delta("handoff_restored", Handoff.metrics.restored) }
    end,
    install = function()
        J.wrap("handoff", "ProjectALife.DecisionLoop", "think", function(original)
            return function(uid, now, ...)
                if active() and uid ~= nil then pcall(Handoff.restore, uid, tonumber(now) or 0) end
                local a, b, c = original(uid, now, ...)
                if active() and uid ~= nil then pcall(Handoff.write, uid, tonumber(now) or 0) end
                return a, b, c
            end
        end)
    end,
}

return Handoff
