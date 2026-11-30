require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Compat/ALifeFeatureGate"

ProjectALife = ProjectALife or {}

local Flank = {
    settings = {
        minRange = 6,
        maxRange = 34,
        stalemateMs = 3500,
        contactIdleMs = 30000,
        planMs = 18000,
        cooldownMs = 20000,
        failCooldownMs = 8000,
        angles = { 90, 70, 110, 55 },
        radiusMin = 7,
        radiusMax = 22,
        rangeShare = 0.95,
        arrive = 1.3,
        minTeam = 2,
        sightChecks = 8,
        supportMs = 4500,
        supportMembers = 2,
        healthFloor = 0.5,
        memberRadius = 30,
        sweepMs = 250,
        keepMs = 120000,
    },
    plans = {},
    contacts = {},
    cooldowns = {},
    adapters = {},
    metrics = { plans = 0, arrived = 0, aborted = 0, timedOut = 0, support = 0, noPoint = 0, offers = 0 },
}
ProjectALife.FlankPlan = Flank

function Flank.nowMs()
    if type(Flank.adapters.nowMs) == "function" then return tonumber(Flank.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Flank.enabled()
    local gate = ProjectALife.FeatureGate
    return gate == nil or type(gate.flag) ~= "function" or gate.flag("Combat_Flanking", true)
end

function Flank.reset()
    Flank.plans, Flank.contacts, Flank.cooldowns = {}, {}, {}
    Flank.adapters = {}
    for key in pairs(Flank.metrics) do Flank.metrics[key] = 0 end
end

function Flank.groupOf(actor)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    if memory == nil then return nil end
    if type(memory.groupId) == "string" then return memory.groupId end
    return nil
end

function Flank.xyz(body)
    if body == nil or type(body.getX) ~= "function" or type(body.getY) ~= "function" or type(body.getZ) ~= "function" then
        return nil
    end
    return tonumber(body:getX()), tonumber(body:getY()), tonumber(body:getZ()) or 0
end

function Flank.alive(body)
    if body == nil then return false end
    if type(body.isDead) == "function" and body:isDead() == true then return false end
    return true
end

function Flank.members(groupId, x, y)
    if type(Flank.adapters.members) == "function" then return Flank.adapters.members(groupId, x, y) or {} end
    local tactics = ProjectALife.SquadTactics
    if tactics == nil or type(tactics.livingMembers) ~= "function" then return {} end
    local _, list = tactics.livingMembers(groupId, nil, x, y, Flank.settings.memberRadius)
    return list or {}
end

function Flank.engagedOn(uid, target)
    if type(Flank.adapters.engagedOn) == "function" then return Flank.adapters.engagedOn(uid, target) == true end
    local perception = ProjectALife.Perception
    local engaged = perception ~= nil and type(perception.engagements) == "table" and perception.engagements[uid] or nil
    return type(engaged) == "table" and engaged.target == target
end

function Flank.ranged(shell)
    if type(Flank.adapters.ranged) == "function" then return Flank.adapters.ranged(shell) == true end
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.weaponFor) ~= "function" or type(combat.isRanged) ~= "function" then return false end
    local weapon = combat.weaponFor(shell)
    return weapon ~= nil and combat.isRanged(weapon) == true and (type(combat.currentAmmo) ~= "function"
        or (tonumber(combat.currentAmmo(weapon)) or 0) > 0)
end

function Flank.healthShare(shell)
    if type(Flank.adapters.health) == "function" then return tonumber(Flank.adapters.health(shell)) or 1 end
    local simulation = ProjectALife.ShellSimulation
    if simulation == nil or type(simulation.trueHealth) ~= "function" or type(simulation.maximumFor) ~= "function" then
        return 1
    end
    local ok, share = pcall(function() return simulation.trueHealth(shell) / math.max(0.01, simulation.maximumFor(shell)) end)
    return ok and tonumber(share) or 1
end

function Flank.standable(x, y, z)
    if type(Flank.adapters.standable) == "function" then return Flank.adapters.standable(x, y, z) == true end
    if type(getCell) ~= "function" then return false end
    local cell = getCell()
    if cell == nil or type(cell.getGridSquare) ~= "function" then return false end
    local square = cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0))
    if square == nil then return false end
    if type(square.TreatAsSolidFloor) == "function" and square:TreatAsSolidFloor() ~= true then return false end
    if type(square.isSolid) == "function" and square:isSolid() == true then return false end
    if type(square.isSolidTrans) == "function" and square:isSolidTrans() == true then return false end
    if type(square.isFree) == "function" and square:isFree(false) ~= true then return false end
    local traversal = ProjectALife.ObstacleTraversal
    if traversal ~= nil and type(traversal.landingWater) == "function" and traversal.landingWater(square) then return false end
    return true
end

function Flank.sees(x1, y1, z1, x2, y2, z2)
    if type(Flank.adapters.sees) == "function" then return Flank.adapters.sees(x1, y1, z1, x2, y2, z2) == true end
    local sight = ProjectALife.Sight
    if sight == nil or type(sight.between) ~= "function" or type(sight.hides) ~= "function" then return false end
    local answer = sight.between(x1, y1, z1, x2, y2, z2)
    return answer ~= nil and sight.hides(answer) ~= true
end

function Flank.desiredRange(shell)
    if type(Flank.adapters.desiredRange) == "function" then return tonumber(Flank.adapters.desiredRange(shell)) or 10 end
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.desiredRange) ~= "function" or type(combat.weaponFor) ~= "function" then return 10 end
    local ok, range = pcall(combat.desiredRange, combat.weaponFor(shell), shell)
    return ok and tonumber(range) or 10
end

function Flank.isPerson(target)
    if type(Flank.adapters.isPerson) == "function" then return Flank.adapters.isPerson(target) == true end
    local combat = ProjectALife.Combat
    return combat ~= nil and type(combat.kindOf) == "function" and combat.kindOf(target) ~= "zombie"
end

function Flank.support(member, target, now, durationMs)
    if type(Flank.adapters.support) == "function" then return Flank.adapters.support(member, target, now, durationMs) == true end
    local gunner = ProjectALife.ModuleGunner
    if gunner == nil or type(gunner.order) ~= "function" then return false end
    local ok, ordered = pcall(gunner.order, member.actor, member.shell, target, now,
        { support = true, durationMs = durationMs })
    return ok and ordered == true
end

function Flank.allows(actor)
    if type(Flank.adapters.allows) == "function" then return Flank.adapters.allows(actor) == true end
    local registry = ProjectALife.ModuleRegistry
    return registry == nil or type(registry.allows) ~= "function" or registry.allows(actor, "flanking") == true
end

function Flank.conductOf(actor)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    return memory ~= nil and memory.conduct or nil
end

function Flank.rotate(dx, dy, degrees)
    local angle = math.rad(degrees)
    local c, s = math.cos(angle), math.sin(angle)
    return dx * c - dy * s, dx * s + dy * c
end

function Flank.free(member, now)
    if type(Flank.adapters.free) == "function" then return Flank.adapters.free(member, now) == true end
    local combat = ProjectALife.Combat
    return combat == nil or type(combat.squadFree) ~= "function" or combat.squadFree(member.actor, now) == true
end

function Flank.sameLevel(z1, z2)
    return math.abs((tonumber(z1) or 0) - (tonumber(z2) or 0)) < 0.4
end

function Flank.team(groupId, target, tx, ty, now, tz)
    local team = {}
    for _, member in ipairs(Flank.members(groupId, tx, ty)) do
        if member ~= nil and member.shell ~= nil and Flank.alive(member.shell)
                and Flank.engagedOn(member.uid, target) and Flank.ranged(member.shell) and Flank.free(member, now) then
            local x, y, z = Flank.xyz(member.shell)
            if x ~= nil and (tz == nil or Flank.sameLevel(z, tz)) then
                team[#team + 1] = { uid = member.uid, actor = member.actor, shell = member.shell, x = x, y = y, z = z }
            end
        end
    end
    table.sort(team, function(a, b) return tostring(a.uid) < tostring(b.uid) end)
    return team
end

function Flank.pinned(member, now)
    if type(Flank.adapters.pinned) == "function" then return Flank.adapters.pinned(member, now) == true end
    local suppression = ProjectALife.Suppression
    return suppression ~= nil and type(suppression.pinned) == "function" and suppression.pinned(member.shell, now) == true
end

function Flank.accepts(member, point, target)
    if type(Flank.adapters.accepts) == "function" then return Flank.adapters.accepts(member, point) == true end
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.positionOfferAllowed) ~= "function" then return true end
    local weapon = type(combat.weaponFor) == "function" and combat.weaponFor(member.shell) or nil
    local ok, allowed = pcall(combat.positionOfferAllowed, member.actor, member.shell, point,
        { ranged = true, weapon = weapon, target = target })
    return ok and allowed == true
end

function Flank.flankable(member, now)
    local conduct = Flank.conductOf(member.actor)
    if conduct == "sniper" or conduct == "leader" or conduct == "gunner" or conduct == "medic" then return false end
    if member.actor ~= nil and not Flank.allows(member.actor) then return false end
    if Flank.pinned(member, now) then return false end
    return Flank.healthShare(member.shell) >= Flank.settings.healthFloor
end

function Flank.pointFor(team, flanker, target, tx, ty, tz)
    local s = Flank.settings
    local bx, by, count = 0, 0, 0
    for _, member in ipairs(team) do
        if member.uid ~= flanker.uid then bx, by, count = bx + member.x, by + member.y, count + 1 end
    end
    if count == 0 then return nil end
    bx, by = bx / count, by / count
    local ax, ay = bx - tx, by - ty
    local length = math.sqrt(ax * ax + ay * ay)
    if length < 0.5 then return nil end
    ax, ay = ax / length, ay / length
    local cross = ax * (flanker.y - ty) - ay * (flanker.x - tx)
    local first = cross >= 0 and 1 or -1
    local desired = Flank.desiredRange(flanker.shell)
    local radius = math.max(s.radiusMin, math.min(s.radiusMax, desired * s.rangeShare))
    local checks = 0
    for _, side in ipairs({ first, -first }) do
        for _, degrees in ipairs(s.angles) do
            local dx, dy = Flank.rotate(ax, ay, side * degrees)
            local x, y = tx + dx * radius, ty + dy * radius
            if Flank.standable(x, y, tz) and checks < s.sightChecks then
                checks = checks + 1
                if Flank.sees(x, y, tz, tx, ty, tz) then
                    return { x = math.floor(x) + 0.5, y = math.floor(y) + 0.5, z = math.floor(tz or 0),
                        side = side, degrees = degrees, radius = radius }
                end
            end
        end
    end
    return nil
end

function Flank.chooseFlanker(team, target, tx, ty, tz, now)
    local best, bestPoint, bestScore
    for _, member in ipairs(team) do
        if Flank.flankable(member, now) then
            local point = Flank.pointFor(team, member, target, tx, ty, tz)
            if point ~= nil and Flank.accepts(member, point, target) then
                local score = math.sqrt((member.x - point.x) ^ 2 + (member.y - point.y) ^ 2)
                if bestScore == nil or score < bestScore then best, bestPoint, bestScore = member, point, score end
            end
        end
    end
    return best, bestPoint
end

function Flank.contactAge(groupId, target, now)
    local row = Flank.contacts[groupId]
    if row == nil then
        row = {}
        Flank.contacts[groupId] = row
    end
    local entry = row[target]
    if entry == nil or now - entry.lastMs > Flank.settings.contactIdleMs then
        entry = { sinceMs = now, lastMs = now }
        row[target] = entry
    end
    entry.lastMs = now
    return now - entry.sinceMs
end

function Flank.busy(groupId)
    return groupId ~= nil and Flank.plans[groupId] ~= nil
end

function Flank.isFlanker(actor)
    local group = Flank.groupOf(actor)
    local plan = group ~= nil and Flank.plans[group] or nil
    return plan ~= nil and plan.flankerUid == actor.uid
end

function Flank.finish(groupId, reason, now)
    local plan = Flank.plans[groupId]
    if plan == nil then return false end
    Flank.plans[groupId] = nil
    local s = Flank.settings
    Flank.cooldowns[groupId] = now + (reason == "arrived" and s.cooldownMs or s.failCooldownMs)
    if reason == "arrived" then
        Flank.metrics.arrived = Flank.metrics.arrived + 1
    elseif reason == "timeout" then
        Flank.metrics.timedOut = Flank.metrics.timedOut + 1
    else
        Flank.metrics.aborted = Flank.metrics.aborted + 1
    end
    return true
end

function Flank.arrived(plan, shell)
    local x, y, z = Flank.xyz(shell)
    if x == nil then return false end
    local gap = math.sqrt((x - plan.point.x) ^ 2 + (y - plan.point.y) ^ 2)
    return gap <= Flank.settings.arrive and Flank.sameLevel(z, plan.point.z)
end

function Flank.offerFor(plan, shell)
    local x, y = Flank.xyz(shell)
    if x == nil then return nil end
    local gap = math.sqrt((x - plan.point.x) ^ 2 + (y - plan.point.y) ^ 2)
    if Flank.arrived(plan, shell) then return nil end
    Flank.metrics.offers = Flank.metrics.offers + 1
    return { x = plan.point.x, y = plan.point.y, z = plan.point.z, reason = "flank_move",
        pace = gap > 5 and "run" or "walk", holdMs = 6000,
        legMs = math.floor(math.min(15000, math.max(3000, gap * 450 + 1500))), flank = true }
end

function Flank.supportBase(plan, now)
    local s = Flank.settings
    if now < (plan.supportAtMs or 0) then return 0 end
    plan.supportAtMs = now + s.supportMs
    local ordered = 0
    for _, member in ipairs(plan.base or {}) do
        if ordered >= s.supportMembers then break end
        if member.shell ~= nil and Flank.alive(member.shell) and not Flank.pinned(member, now)
                and Flank.support(member, plan.target, now, s.supportMs) then
            ordered = ordered + 1
        end
    end
    Flank.metrics.support = Flank.metrics.support + ordered
    return ordered
end

function Flank.offer(actor, shell, context)
    if type(actor) ~= "table" or type(context) ~= "table" or context.ranged ~= true then return nil end
    local target = context.target
    if target == nil or not Flank.enabled() or not Flank.isPerson(target) then return nil end
    if context.hurt == true or context.reloading == true then return nil end
    local groupId = Flank.groupOf(actor)
    if groupId == nil then return nil end
    local now = tonumber(context.now) or Flank.nowMs()
    local plan = Flank.plans[groupId]
    if plan ~= nil then
        if now >= plan.untilMs then
            Flank.finish(groupId, "timeout", now)
            return nil
        end
        if plan.flankerUid ~= actor.uid then return nil end
        if plan.target ~= target then
            Flank.finish(groupId, "target_changed", now)
            return nil
        end
        if context.suppressed == true or context.lowAmmo == true then
            Flank.finish(groupId, "pinned", now)
            return nil
        end
        local offer = Flank.offerFor(plan, shell)
        if offer == nil then Flank.finish(groupId, "arrived", now) end
        return offer
    end
    if now < (Flank.cooldowns[groupId] or 0) then return nil end
    local distance = tonumber(context.distance) or 0
    local s = Flank.settings
    if distance < s.minRange or distance > s.maxRange then return nil end
    local gate = s.stalemateMs
    if ProjectALife.CombatAlive ~= nil then gate = ProjectALife.CombatAlive.flankStalemate(gate, groupId, target) end
    if Flank.contactAge(groupId, target, now) < gate then return nil end
    local tx, ty, tz = Flank.xyz(target)
    if tx == nil then return nil end
    local team = Flank.team(groupId, target, tx, ty, now, tz)
    if #team < s.minTeam then return nil end
    local flanker, point = Flank.chooseFlanker(team, target, tx, ty, tz, now)
    if flanker == nil then
        Flank.metrics.noPoint = Flank.metrics.noPoint + 1
        Flank.cooldowns[groupId] = now + s.failCooldownMs
        return nil
    end
    local base = {}
    for _, member in ipairs(team) do
        if member.uid ~= flanker.uid then base[#base + 1] = member end
    end
    plan = { group = groupId, target = target, flankerUid = flanker.uid, flankerShell = flanker.shell,
        point = point, base = base, startedAtMs = now, untilMs = now + s.planMs, supportAtMs = now }
    Flank.plans[groupId] = plan
    Flank.metrics.plans = Flank.metrics.plans + 1
    Flank.supportBase(plan, now)
    if flanker.uid ~= actor.uid then return nil end
    return Flank.offerFor(plan, shell)
end

function Flank.sweep(now)
    now = tonumber(now) or Flank.nowMs()
    if now < (Flank.sweepAtMs or 0) then return 0 end
    Flank.sweepAtMs = now + Flank.settings.sweepMs
    local work = 0
    for groupId, plan in pairs(Flank.plans) do
        work = work + 1
        if now >= plan.untilMs then
            Flank.finish(groupId, "timeout", now)
        elseif not Flank.alive(plan.target) or not Flank.alive(plan.flankerShell) then
            Flank.finish(groupId, "lost", now)
        else
            if Flank.arrived(plan, plan.flankerShell) then
                Flank.finish(groupId, "arrived", now)
            else
                Flank.supportBase(plan, now)
            end
        end
    end
    local keep = Flank.settings.keepMs
    for groupId, untilMs in pairs(Flank.cooldowns) do
        if now >= untilMs + keep then Flank.cooldowns[groupId] = nil end
    end
    for groupId, row in pairs(Flank.contacts) do
        local live = false
        for target, entry in pairs(row) do
            if now - entry.lastMs > keep then row[target] = nil else live = true end
        end
        if not live then Flank.contacts[groupId] = nil end
    end
    return work
end

function Flank.forget(actor)
    local groupId = Flank.groupOf(actor)
    local plan = groupId ~= nil and Flank.plans[groupId] or nil
    if plan ~= nil and plan.flankerUid == actor.uid then Flank.finish(groupId, "forget", Flank.nowMs()) end
end

function Flank.qaLine()
    local m = Flank.metrics
    local live = 0
    for _ in pairs(Flank.plans) do live = live + 1 end
    return "[ALIFE-QA] FlankPlan: plans=" .. m.plans .. " live=" .. live .. " arrived=" .. m.arrived
        .. " timedOut=" .. m.timedOut .. " aborted=" .. m.aborted .. " noPoint=" .. m.noPoint
        .. " support=" .. m.support .. " offers=" .. m.offers
end

function Flank.onTick()
    Flank.sweep(Flank.nowMs())
end

if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeFlankPlan", Flank.onTick) else Events.OnTick.Add(Flank.onTick) end
end

return Flank
