require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Combat/ALifeStancePolicy"
require "ProjectALife/Combat/ALifeCombatManeuver"
require "ProjectALife/Experimental/ALifeAnimationLab"

ProjectALife = ProjectALife or {}

local Bound = {
    fights = {},
    byUid = {},
    adapters = {},
    metrics = { rounds = 0, bounds = 0, completed = 0, timeouts = 0, noTile = 0, flips = 0, idleEnds = 0, standWaitMs = 0 },
    wrapped = false,
    reasons = {},
}
ProjectALife.StanceBound = Bound

local Policy = ProjectALife.StancePolicy

function Bound.nowMs()
    if type(Bound.adapters.nowMs) == "function" then return tonumber(Bound.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Bound.reset()
    Bound.fights, Bound.byUid = {}, {}
    Bound.adapters = {}
    for key in pairs(Bound.metrics) do Bound.metrics[key] = 0 end
end

function Bound.enabled()
    local lab = ProjectALife.AnimationLab
    return Policy.on("stance_bound") and lab ~= nil and lab.enabled()
end

function Bound.keyOf(actor)
    local memory = type(actor.memory) == "table" and actor.memory or nil
    if memory ~= nil and type(memory.groupId) == "string" then return memory.groupId end
    return nil
end

function Bound.roleOf(uid, now)
    local row = Bound.byUid[uid]
    if row == nil or not Bound.enabled() then return nil end
    local fight = row.fight
    if not fight.active or now > fight.roundEnds + 2000 then return nil end
    if row.team == fight.turn then return "mover", fight.roundEnds end
    if not fight.everBound then return nil end
    return "overwatch", fight.roundEnds
end

function Bound.roster(fight, man, manFight, now)
    if fight.count == manFight.count and now - fight.rosterAt < 3000 then return end
    fight.rosterAt, fight.count = now, manFight.count
    local uids = {}
    for uid in pairs(manFight.roles) do uids[#uids + 1] = uid end
    table.sort(uids)
    for index = 1, #uids do
        local uid = uids[index]
        local row = Bound.byUid[uid]
        if row == nil or row.fight ~= fight then
            row = { fight = fight }
            Bound.byUid[uid] = row
        end
        row.team = index % 2
        fight.members[uid] = row
    end
end

function Bound.fightFor(actor, target, man, manFight, now)
    local key = Bound.keyOf(actor)
    if key == nil then return nil end
    local fight = Bound.fights[key]
    if fight == nil or fight.target ~= target then
        fight = { target = target, members = {}, count = -1, rosterAt = -1e12, active = false, turn = 0,
            roundStart = 0, roundEnds = 0, lastMs = now, coolUntil = 0, lastBoundAt = -1e12 }
        Bound.fights[key] = fight
    end
    fight.lastMs = now
    Bound.roster(fight, man, manFight, now)
    return fight
end

function Bound.startRound(fight, turn, now)
    local limits = Policy.limits
    fight.active, fight.turn = true, turn
    fight.roundStart, fight.roundEnds = now, now + limits.boundRoundMs
    for _, row in pairs(fight.members) do row.done, row.goal, row.freeAt = nil, nil, nil end
    Bound.metrics.rounds = Bound.metrics.rounds + 1
end

function Bound.endFight(fight, now, why)
    fight.active, fight.everBound = false, false
    fight.coolUntil = now + Policy.limits.boundCooldownMs
    for _, row in pairs(fight.members) do row.done, row.goal, row.freeAt = nil, nil, nil end
    if why == "idle" then Bound.metrics.idleEnds = Bound.metrics.idleEnds + 1 end
end

function Bound.allDone(fight)
    for _, row in pairs(fight.members) do
        if row.team == fight.turn and not row.done then return false end
    end
    return true
end

function Bound.tile(actor, shell, target, weapon, man, now, distance)
    local limits = Policy.limits
    local life = man.life()
    local sx, sy, sz = life.xy(shell)
    local tx, ty, tz = life.xy(target)
    if sx == nil or tx == nil then return nil end
    local dx, dy = tx - sx, ty - sy
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 1 then return nil end
    local want = ProjectALife.Combat.desiredRange(weapon, shell)
    local allies = life.allies(actor, tx, ty)
    local budget = { left = 6 }
    local span = limits.boundTilesMax - limits.boundTilesMin
    local first = limits.boundTilesMin + math.floor(Policy.unit(actor.uid, "bt" .. tostring(math.floor(now / 1000))) * (span + 1))
    local side = Policy.unit(actor.uid, "bs") < 0.5 and 1 or -1
    for _, step in ipairs({ first, limits.boundTilesMin, limits.boundTilesMax }) do
        for _, flip in ipairs({ 1, -1 }) do
            local lateral = 1.2 * side * flip
            local x = sx + dx / length * step - dy / length * lateral
            local y = sy + dy / length * step + dx / length * lateral
            x, y = math.floor(x) + 0.5, math.floor(y) + 0.5
            local remain = math.sqrt((tx - x) ^ 2 + (ty - y) ^ 2)
            if remain >= want + 2 and (x - sx) ^ 2 + (y - sy) ^ 2 >= 4
                    and man.firingTile(actor, shell, target, weapon, sx, sy, sz, tx, ty, tz, x, y, allies, budget) then
                return { x = x, y = y, z = sz }
            end
        end
    end
    return nil
end

function Bound.refuse(reason)
    Bound.reasons[reason] = (Bound.reasons[reason] or 0) + 1
    return nil
end

function Bound.offer(actor, shell, target, weapon, aim, now, distance)
    if not Bound.enabled() or type(aim) ~= "table" or type(actor) ~= "table" then return Bound.refuse("r1") end
    local limits = Policy.limits
    local man = ProjectALife.CombatManeuver
    local group = Policy.groupOf(nil)
    local driver = ProjectALife.StanceDriver
    if driver ~= nil then group = driver.groupFor(actor.uid, now) end
    if not Policy.profile(group).bound then return Bound.refuse("r2") end
    if distance == nil or distance < limits.boundMinRange or distance > limits.boundMaxRange then return Bound.refuse("r3") end
    if not man.shooterOk(actor, shell, target, weapon, now) or ProjectALife.Combat.targetIsGunman(target) ~= true then return Bound.refuse("r4") end
    local manFight = man.fightFor(actor, target, now)
    if manFight == nil or manFight.count < 2 then return Bound.refuse("r5") end
    local fight = Bound.fightFor(actor, target, man, manFight, now)
    if fight == nil then return Bound.refuse("r6") end
    local row = Bound.byUid[actor.uid]
    if row == nil or row.fight ~= fight then return Bound.refuse("r7") end
    if not fight.active then
        if now < fight.coolUntil then return Bound.refuse("r8") end
        Bound.startRound(fight, row.team, now)
    end
    if row.team ~= fight.turn or row.done then return Bound.refuse("r9") end
    local lab = ProjectALife.AnimationLab
    if lab.poseOf(shell) ~= nil then
        row.waitSince = row.waitSince or now
        return nil
    end
    if row.freeAt == nil then
        row.freeAt = now + limits.boundStandMs
        return nil
    end
    if row.waitSince ~= nil then
        Bound.metrics.standWaitMs = Bound.metrics.standWaitMs + (now - row.waitSince)
        row.waitSince = nil
    end
    if now < row.freeAt then return Bound.refuse("r10") end
    local point = Bound.tile(actor, shell, target, weapon, man, now, distance)
    if point == nil then
        row.done = true
        Bound.metrics.noTile = Bound.metrics.noTile + 1
        return nil
    end
    local legMs = 2800
    point.reason = "stance_bound"
    point.pace = "run"
    row.goal, row.startedAt, row.legEndsAt = point, now, now + legMs + 600
    fight.lastBoundAt, fight.everBound = now, true
    Bound.metrics.bounds = Bound.metrics.bounds + 1
    return man.begin(aim, "bound", point, now, 1400, legMs, target)
end

function Bound.moverDone(row, shell, now)
    if row.goal == nil then return false end
    local x, y = shell:getX(), shell:getY()
    if (x - row.goal.x) ^ 2 + (y - row.goal.y) ^ 2 < 1.5 then return true end
    return now >= row.legEndsAt
end

function Bound.alive(shell)
    return shell ~= nil and (type(shell.isDead) ~= "function" or shell:isDead() ~= true)
end

function Bound.sweep(now)
    if now < (Bound.nextAtMs or 0) then return end
    Bound.nextAtMs = now + Policy.limits.sweepMs
    local limits = Policy.limits
    local watchdog = ProjectALife.Watchdog
    for key, fight in pairs(Bound.fights) do
        if now - fight.lastMs > 15000 then
            Bound.endFight(fight, now, "gone")
            Bound.fights[key] = nil
        elseif fight.active and fight.lastBoundAt < fight.roundStart and now - fight.roundStart > limits.boundIdleMs then
            Bound.endFight(fight, now, "idle")
        elseif fight.active then
            local moving = false
            local lab = ProjectALife.AnimationLab
            for uid, row in pairs(fight.members) do
                local binding = row.team == fight.turn and not row.done and watchdog ~= nil and watchdog.bindings ~= nil
                    and watchdog.bindings[uid] or nil
                local shell = binding ~= nil and binding.shell or nil
                if shell ~= nil and row.goal == nil and Bound.alive(shell) then
                    if lab.poseOf(shell) == nil then row.freeAt = row.freeAt or (now + limits.boundStandMs) else row.freeAt = nil end
                end
                if row.team == fight.turn and not row.done and row.goal ~= nil then
                    if not Bound.alive(shell) then
                        row.done = true
                    elseif Bound.moverDone(row, shell, now) then
                        row.done = true
                        if now >= row.legEndsAt then Bound.metrics.timeouts = Bound.metrics.timeouts + 1
                        else Bound.metrics.completed = Bound.metrics.completed + 1 end
                    else
                        moving = true
                    end
                end
            end
            if not moving and (Bound.allDone(fight) or now >= fight.roundEnds) and now >= fight.roundStart + limits.boundSettleMs then
                if fight.lastBoundAt < fight.roundStart then
                    Bound.endFight(fight, now, "idle")
                else
                    Bound.metrics.flips = Bound.metrics.flips + 1
                    Bound.startRound(fight, 1 - fight.turn, now)
                end
            end
        end
    end
end

function Bound.onTick()
    Bound.sweep(Bound.nowMs())
end

function Bound.install()
    local man = ProjectALife.CombatManeuver
    if Bound.wrapped or man == nil or type(man.boundOffer) ~= "function" then return false end
    local original = man.boundOffer
    man.boundOffer = function(actor, shell, target, weapon, aim, now, distance)
        local offer = Bound.offer(actor, shell, target, weapon, aim, now, distance)
        if offer ~= nil then return offer end
        local row = type(actor) == "table" and Bound.byUid[actor.uid] or nil
        if row ~= nil and row.fight.active then return nil end
        return original(actor, shell, target, weapon, aim, now, distance)
    end
    Bound.wrapped = true
    return true
end

function Bound.qaLine()
    local m = Bound.metrics
    return "[ALIFE-QA] StanceBound: rounds=" .. m.rounds .. " bounds=" .. m.bounds .. " completed=" .. m.completed
        .. " timeouts=" .. m.timeouts .. " noTile=" .. m.noTile .. " flips=" .. m.flips .. " idleEnds=" .. m.idleEnds
end

Bound.install()
if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeStanceBound", Bound.onTick) else Events.OnTick.Add(Bound.onTick) end
end

return Bound
