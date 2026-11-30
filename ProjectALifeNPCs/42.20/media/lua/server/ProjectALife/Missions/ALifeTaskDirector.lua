require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Missions/ALifeTaskRules"
require "ProjectALife/Activities/ALifeActivitySwitch"

ProjectALife = ProjectALife or {}

local Director = {
    lastTickMs = 0,
    retryAt = {},
    claims = {},
    manned = {},
    metrics = { rolls = 0, withTask = 0, offered = 0, accepted = 0, manning = 0, expired = 0, closed = 0,
        giverless = 0, receiverless = 0, hpApplied = 0, hpReverted = 0, refused = {}, kinds = {}, activeGivers = 0, activeReceivers = 0 },
}
ProjectALife.TaskDirector = Director

function Director.rules() return ProjectALife.TaskRules end
function Director.settings() return ProjectALife.TaskRules.defaults end

function Director.mode()
    local experiments = ProjectALife.Experiments
    if experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled("ownerlist_tasks_mode") ~= true then
        return "receivers"
    end
    return Director.rules().mode(Director.settings())
end

function Director.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Director.refuse(reason)
    local refused = Director.metrics.refused
    refused[reason] = (refused[reason] or 0) + 1
    return nil, reason
end

function Director.reset()
    Director.retryAt, Director.claims, Director.manned, Director.lastTickMs = {}, {}, {}, 0
    Director.metrics = { rolls = 0, withTask = 0, offered = 0, accepted = 0, manning = 0, expired = 0, closed = 0,
        giverless = 0, receiverless = 0, hpApplied = 0, hpReverted = 0, refused = {}, kinds = {}, activeGivers = 0, activeReceivers = 0 }
end

function Director.pointOf(shell)
    local point
    pcall(function() point = { x = shell:getX(), y = shell:getY(), z = shell:getZ() } end)
    return point
end

function Director.flat(a, b)
    if a == nil or b == nil then return math.huge end
    local dx, dy = a.x - b.x, a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

function Director.alive(shell)
    if shell == nil then return false end
    local dead = false
    pcall(function() dead = type(shell.isDead) == "function" and shell:isDead() == true end)
    return not dead
end

function Director.write(uid, mutate)
    local actors = ProjectALife.ActorRegistry
    if actors == nil or type(actors.read) ~= "function" or type(actors.update) ~= "function" then return nil, "no_registry" end
    local record = actors.read(uid)
    if type(record) ~= "table" then return nil, "no_actor" end
    return actors.update(uid, record.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        mutate(r.memory)
    end)
end

function Director.nearestPlayer(point)
    local locator = ProjectALife.PlayerLocator
    if locator == nil or type(locator.list) ~= "function" or point == nil then return nil end
    local best, bestD
    for _, player in ipairs(locator.list()) do
        local at = Director.pointOf(player)
        local d = Director.flat(at, point)
        if at ~= nil and (bestD == nil or d < bestD) then best, bestD = player, d end
    end
    return best
end

function Director.score(player)
    local personal = ProjectALife.PersonalRep
    if personal == nil or type(personal.score) ~= "function" then return 0 end
    local ok, value = pcall(personal.score, player)
    if ok and tonumber(value) ~= nil then return tonumber(value) end
    return 0
end

function Director.eligible(record, shell, player, asReceiver)
    if type(record) ~= "table" or record.lifecycle ~= "active" then return false, "not_active" end
    if not Director.alive(shell) then return false, "no_shell" end
    local memory = type(record.memory) == "table" and record.memory or {}
    if memory.companion ~= nil then return false, "companion" end
    local companions = ProjectALife.CompanionRules
    if companions ~= nil and type(companions.devHidden) == "function" and companions.devHidden(record, player) then
        return false, "test_companion"
    end
    if memory.stanceShifts ~= nil or memory.outpostId ~= nil or memory.outpostSquadId ~= nil then return false, "outpost_crew" end
    if memory.encounterKind ~= nil or memory.visit ~= nil or memory.guest ~= nil then return false, "scripted" end
    if memory.taskActivity ~= nil then
        local life = ProjectALife.ActivityLife
        if memory.taskFrom ~= nil or life == nil or life.canPreempt(memory, "man_building") ~= true then return false, "tasked" end
    end
    if memory.taskGiver ~= nil then return false, "giving" end
    if asReceiver and (memory.stance ~= nil or memory.groupId ~= nil) then return false, "has_post" end
    local talk = ProjectALife.Talk
    if talk ~= nil and type(talk.inCombat) == "function" and talk.inCombat(record) then return false, "fighting" end
    local reputation = ProjectALife.Reputation
    if reputation ~= nil and type(reputation.statusFor) == "function" then
        local ok, status = pcall(reputation.statusFor, player, record)
        if ok and status ~= "neutral" and status ~= "friendly" then return false, "status_" .. tostring(status) end
    end
    return true
end

function Director.inBase(point)
    local spawn = ProjectALife.SpawnPolicy
    if spawn == nil then return false end
    local found = false
    if type(spawn.baseAt) == "function" then
        local ok, base = pcall(spawn.baseAt, point, 6)
        found = ok and base ~= nil
    end
    if not found and type(spawn.insidePlayerBuild) == "function" then
        local ok, inside = pcall(spawn.insidePlayerBuild, point)
        found = ok and inside == true
    end
    return found
end

function Director.buildingFor(point)
    local knowledge = ProjectALife.Knowledge
    if knowledge == nil or type(knowledge.buildingNear) ~= "function" then return nil end
    local ok, building = pcall(knowledge.buildingNear, math.floor(point.x), math.floor(point.y), math.floor(point.z or 0),
        Director.settings().searchTiles)
    if ok then return building end
    return nil
end

function Director.reachable(from, post, now)
    local stances = ProjectALife.ModuleStances
    if stances == nil or type(stances.reachableWithoutClimb) ~= "function" then return true end
    return stances.reachableWithoutClimb(from, post, now) == true
end

function Director.findGiver(receiverUid, point, player)
    local watchdog = ProjectALife.Watchdog
    local actors = ProjectALife.ActorRegistry
    if watchdog == nil or type(watchdog.bindings) ~= "table" or actors == nil then return nil end
    local best, bestD, bestShell
    for uid, binding in pairs(watchdog.bindings) do
        if uid ~= receiverUid and type(binding) == "table" then
            local at = Director.pointOf(binding.shell)
            local d = Director.flat(at, point)
            if at ~= nil and d <= Director.settings().giverTiles and (bestD == nil or d < bestD) then
                local record = actors.read(uid)
                if Director.eligible(record, binding.shell, player, false) then best, bestD, bestShell = record, d, binding.shell end
            end
        end
    end
    return best, bestShell
end

function Director.applyHp(shell, grant)
    local sim = ProjectALife.ShellSimulation
    if sim == nil or type(grant) ~= "table" then return false end
    local data
    pcall(function() data = shell:getModData() end)
    local target = Director.rules().poolFor(grant.baseMax, grant.factor)
    if type(data) ~= "table" or target == nil then return false end
    local pool = tonumber(data.ProjectALifeMaximumHealth)
    if pool ~= nil and math.abs(pool - target) < 0.001 then
        data.ProjectALifeTaskGiver = true
        return false
    end
    local before = tonumber(pool) or tonumber(sim.maximumFor(shell)) or grant.baseMax
    local current = tonumber(sim.trueHealth(shell)) or before
    data.ProjectALifeMaximumHealth = target
    pcall(sim.setHealth, shell, math.max(0.01, current * target / math.max(0.01, before)))
    data.ProjectALifeTaskGiver = true
    Director.metrics.hpApplied = Director.metrics.hpApplied + 1
    return true
end

function Director.revertHp(shell, grant)
    local sim = ProjectALife.ShellSimulation
    local data
    pcall(function() data = shell:getModData() end)
    if type(data) ~= "table" then return false end
    data.ProjectALifeTaskGiver = nil
    local base = type(grant) == "table" and tonumber(grant.baseMax) or nil
    local pool = tonumber(data.ProjectALifeMaximumHealth)
    if sim == nil or base == nil or pool == nil or math.abs(pool - base) < 0.001 then return false end
    local current = tonumber(sim.trueHealth(shell)) or pool
    data.ProjectALifeMaximumHealth = base
    pcall(sim.setHealth, shell, math.max(0.01, math.min(base, current * base / pool)))
    Director.metrics.hpReverted = Director.metrics.hpReverted + 1
    return true
end

function Director.claim(post, uid)
    local switch = ProjectALife.ActivitySwitch
    local count = 0
    for _ in pairs(Director.claims) do count = count + 1 end
    if count >= Director.settings().claimCap then Director.claims = {} end
    Director.claims[switch.postKey(post)] = uid
end

function Director.release(uid)
    for key, owner in pairs(Director.claims) do
        if owner == uid then Director.claims[key] = nil end
    end
    Director.manned[uid] = nil
end

function Director.pendingGiver(record, player)
    local roll = type(record.memory) == "table" and record.memory.taskRoll or nil
    if type(roll) == "table" then return roll.has == true and roll.done ~= true end
    return Director.rules().hasTask(record.uid, Director.score(player), Director.settings())
end

function Director.findReceiver(giverUid, point, player, kind, now)
    local watchdog, actors, switch = ProjectALife.Watchdog, ProjectALife.ActorRegistry, ProjectALife.ActivitySwitch
    if watchdog == nil or type(watchdog.bindings) ~= "table" or actors == nil then return nil, "no_registry" end
    local settings = Director.settings()
    local near = {}
    for uid, binding in pairs(watchdog.bindings) do
        if uid ~= giverUid and type(binding) == "table" then
            local at = Director.pointOf(binding.shell)
            local d = Director.flat(at, point)
            if at ~= nil and d <= settings.receiverTiles then near[#near + 1] = { uid = uid, shell = binding.shell, at = at, d = d } end
        end
    end
    table.sort(near, function(a, b) return a.d < b.d end)
    local why, tried = "no_receiver", 0
    for _, row in ipairs(near) do
        if tried >= settings.receiverTries then break end
        local record = actors.read(row.uid)
        local ok, reason = Director.eligible(record, row.shell, player, true)
        if ok and Director.pendingGiver(record, player) then ok, reason = false, "pending_giver" end
        if ok then
            tried = tried + 1
            local building = Director.buildingFor(row.at)
            if building == nil then
                why = "no_building"
            else
                local post, postWhy = switch.manBuilding(record, building, { from = row.at, upper = kind.upper, taken = Director.claimed(),
                    accept = function(candidate)
                        if Director.inBase(candidate) then return false, "in_base" end
                        if not Director.reachable(row.at, candidate, now) then return false, "unreachable" end
                        return true
                    end })
                if post ~= nil then return record, post, row.shell end
                why = postWhy or "no_post"
            end
        else
            why = reason or why
        end
    end
    return nil, why
end

function Director.offerFrom(giver, giverShell, player, now)
    local switch, rules = ProjectALife.ActivitySwitch, Director.rules()
    local kindId, kind = rules.pickKind(giver.uid)
    if kind == nil or kind.act == nil then return Director.refuse("no_kind") end
    local here = Director.pointOf(giverShell)
    if here == nil then return Director.refuse("no_shell") end
    local sim = ProjectALife.ShellSimulation
    local baseMax = sim ~= nil and tonumber(sim.maximumFor(giverShell)) or nil
    if baseMax == nil then return Director.refuse("no_health") end
    local receiver, post = Director.findReceiver(giver.uid, here, player, kind, now)
    if receiver == nil then
        Director.metrics.receiverless = Director.metrics.receiverless + 1
        return Director.refuse(post)
    end
    local task, taskWhy = switch.taskFor(kind.act, post, switch.worldHours() + Director.settings().holdHours)
    if task == nil then return Director.refuse(taskWhy or "task_refused") end
    Director.metrics.offered = Director.metrics.offered + 1
    local written = Director.write(receiver.uid, function(memory)
        memory.taskActivity = task
        memory.taskFrom = giver.uid
        memory.taskKind = kindId
    end)
    if written == nil then return Director.refuse("write_failed") end
    Director.metrics.accepted = Director.metrics.accepted + 1
    Director.metrics.kinds[kindId] = (Director.metrics.kinds[kindId] or 0) + 1
    Director.claim(post, receiver.uid)
    local grant = { receiver = receiver.uid, kind = kindId, untilHours = task.untilHours, baseMax = baseMax,
        factor = Director.settings().giverHpFactor }
    if Director.write(giver.uid, function(memory) memory.taskGiver = grant end) ~= nil then
        Director.applyHp(giverShell, grant)
    end
    return true
end

function Director.offer(record, shell, player, now)
    if Director.mode() == "givers" then return Director.offerFrom(record, shell, player, now) end
    local switch, rules = ProjectALife.ActivitySwitch, Director.rules()
    local kindId, kind = rules.pickKind(record.uid)
    if kind == nil or kind.act == nil then return Director.refuse("no_kind") end
    local here = Director.pointOf(shell)
    if here == nil then return Director.refuse("no_shell") end
    local building = Director.buildingFor(here)
    if building == nil then return Director.refuse("no_building") end
    local post, why = switch.manBuilding(record, building, { from = here, upper = kind.upper, taken = Director.claimed(),
        accept = function(candidate)
            if Director.inBase(candidate) then return false, "in_base" end
            if not Director.reachable(here, candidate, now) then return false, "unreachable" end
            return true
        end })
    if post == nil then return Director.refuse(why or "no_post") end
    local hours = switch.worldHours()
    local task, taskWhy = switch.taskFor(kind.act, post, hours + Director.settings().holdHours)
    if task == nil then return Director.refuse(taskWhy or "task_refused") end

    local giver, giverShell = Director.findGiver(record.uid, here, player)
    if giver == nil then Director.metrics.giverless = Director.metrics.giverless + 1 end
    Director.metrics.offered = Director.metrics.offered + 1
    local sim = ProjectALife.ShellSimulation
    local baseMax = giver ~= nil and sim ~= nil and tonumber(sim.maximumFor(giverShell)) or nil
    local written = Director.write(record.uid, function(memory)
        memory.taskActivity = task
        memory.taskFrom = giver ~= nil and giver.uid or "world"
        memory.taskKind = kindId
    end)
    if written == nil then return Director.refuse("write_failed") end
    Director.metrics.accepted = Director.metrics.accepted + 1
    Director.metrics.kinds[kindId] = (Director.metrics.kinds[kindId] or 0) + 1
    Director.claim(post, record.uid)
    if giver ~= nil and baseMax ~= nil then
        local grant = { receiver = record.uid, kind = kindId, untilHours = task.untilHours, baseMax = baseMax,
            factor = Director.settings().giverHpFactor }
        if Director.write(giver.uid, function(memory) memory.taskGiver = grant end) ~= nil then
            Director.applyHp(giverShell, grant)
        end
    end
    return true
end

function Director.claimed()
    local taken = {}
    for key in pairs(Director.claims) do taken[key] = true end
    return taken
end

function Director.rollFor(record, shell, now)
    local memory = type(record.memory) == "table" and record.memory or {}
    local player = Director.nearestPlayer(Director.pointOf(shell))
    if player == nil then return end
    local ok, why = Director.eligible(record, shell, player, Director.mode() ~= "givers")
    if not ok then
        Director.refuse(why)
        Director.retryAt[record.uid] = now + Director.settings().retryMs * 5
        return
    end
    local rolled = type(memory.taskRoll) == "table" and memory.taskRoll or nil
    if rolled == nil then
        Director.metrics.rolls = Director.metrics.rolls + 1
        local has = Director.rules().hasTask(record.uid, Director.score(player), Director.settings())
        rolled = { has = has, tries = 0 }
        if has then Director.metrics.withTask = Director.metrics.withTask + 1 end
        Director.write(record.uid, function(m) m.taskRoll = rolled end)
    end
    if rolled.has ~= true or rolled.done == true then return end
    rolled = { has = true, tries = (tonumber(rolled.tries) or 0) + 1 }
    local done = Director.offer(record, shell, player, now)
    if done == true then
        rolled.done = true
    elseif rolled.tries >= Director.settings().retries then
        rolled.done = true
        Director.refuse("gave_up")
    else
        Director.retryAt[record.uid] = now + Director.settings().retryMs
    end
    Director.write(record.uid, function(m) m.taskRoll = rolled end)
end

function Director.closeGiver(record, shell, reason)
    local grant = record.memory.taskGiver
    Director.revertHp(shell, grant)
    Director.write(record.uid, function(m) m.taskGiver = nil end)
    Director.metrics.closed = Director.metrics.closed + 1
    Director.refuse("closed_" .. reason)
end

function Director.keepGiver(record, shell, hours)
    local grant = record.memory.taskGiver
    if type(grant) ~= "table" then return false end
    if record.memory.companion ~= nil then return Director.closeGiver(record, shell, "owner_changed") or true end
    if hours >= (tonumber(grant.untilHours) or 0) then return Director.closeGiver(record, shell, "expired") or true end
    local actors = ProjectALife.ActorRegistry
    local receiver = actors ~= nil and actors.read(grant.receiver) or nil
    local task = type(receiver) == "table" and type(receiver.memory) == "table" and receiver.memory.taskActivity or nil
    if receiver == nil or receiver.lifecycle == "dead" or type(task) ~= "table" then
        return Director.closeGiver(record, shell, "receiver_gone") or true
    end
    Director.applyHp(shell, grant)
    Director.metrics.activeGivers = Director.metrics.activeGivers + 1
    return true
end

function Director.keepReceiver(record, shell, hours)
    local task = record.memory.taskActivity
    if hours >= (tonumber(task.untilHours) or 0) then
        Director.write(record.uid, function(m) m.taskActivity, m.taskFrom, m.taskKind = nil, nil, nil end)
        Director.release(record.uid)
        Director.metrics.expired = Director.metrics.expired + 1
        return
    end
    if type(task.spot) == "table" then
        Director.claim(task.spot, record.uid)
        local at = Director.pointOf(shell)
        if Director.manned[record.uid] ~= true and Director.flat(at, task.spot) <= Director.settings().mannedTiles then
            Director.manned[record.uid] = true
            Director.metrics.manning = Director.metrics.manning + 1
        end
    end
    Director.metrics.activeReceivers = Director.metrics.activeReceivers + 1
end

function Director.pruneRetry(now)
    local removed = 0
    local retry = Director.retryAt
    if ProjectALife.Experiments ~= nil and type(ProjectALife.Experiments.enabled) == "function"
            and ProjectALife.Experiments.enabled("perf3_prune") ~= true then return 0 end
    for uid, untilMs in pairs(retry) do
        if untilMs <= now then
            retry[uid] = nil
            removed = removed + 1
        end
    end
    return removed
end

function Director.tick(now)
    now = tonumber(now) or Director.nowMs()
    local settings = Director.settings()
    if now - Director.lastTickMs < settings.tickMs and now >= Director.lastTickMs then return end
    Director.lastTickMs = now
    if now >= (Director.pruneAtMs or 0) then
        Director.pruneAtMs = now + 60000
        Director.pruneRetry(now)
    end
    local speech = ProjectALife.Speech
    if speech ~= nil and type(speech.authoritative) == "function" and not speech.authoritative() then return end
    local watchdog, actors = ProjectALife.Watchdog, ProjectALife.ActorRegistry
    if watchdog == nil or type(watchdog.bindings) ~= "table" or actors == nil then return end
    local hours = ProjectALife.ActivitySwitch.worldHours()
    Director.metrics.activeGivers, Director.metrics.activeReceivers = 0, 0
    local rolled = 0
    for uid, binding in pairs(watchdog.bindings) do
        local record = type(binding) == "table" and actors.read(uid) or nil
        local memory = type(record) == "table" and record.memory or nil
        if type(memory) == "table" and Director.alive(binding.shell) then
            if memory.taskGiver ~= nil then
                Director.keepGiver(record, binding.shell, hours)
            elseif memory.taskActivity ~= nil and memory.taskFrom ~= nil then
                Director.keepReceiver(record, binding.shell, hours)
            elseif rolled < settings.perTick and (Director.retryAt[uid] or 0) <= now
                    and not (type(memory.taskRoll) == "table" and (memory.taskRoll.has ~= true or memory.taskRoll.done == true)) then
                rolled = rolled + 1
                Director.rollFor(record, binding.shell, now)
            end
        end
    end
end

if type(Events) == "table" and Events.OnTick ~= nil then
    local directorTick = function()
        local ok, err = pcall(Director.tick)
        if not ok then
            Director.faults = (Director.faults or 0) + 1
            if Director.faults <= 3 then print("[ALIFE] task director tick failed: " .. string.sub(tostring(err), 1, 160)) end
        end
    end
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeTaskDirector", directorTick, ProjectALife.Experiments ~= nil and ProjectALife.Experiments.enabled("audfix_a15_ticks") == true and { every = 30 } or nil)
    else Events.OnTick.Add(directorTick) end
end

return Director
