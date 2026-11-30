require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Compat/ALifeFeatureGate"
require "ProjectALife/Behaviours/ALifeModuleRegistry"

ProjectALife = ProjectALife or {}

local Push = {
    settings = {
        minTeam = 2,
        minRange = 5,
        maxRange = 30,
        standoff = 5,
        spacing = 2.0,
        advancePerSec = 1.3,
        setMs = 500,
        planMs = 12000,
        holdAtLineMs = 3000,
        cooldownMs = 25000,
        stalemateMs = 20000,
        contactIdleMs = 30000,
        hurtFloor = 0.4,
        askGapMs = 300,
        memberRadius = 30,
        coverFireMs = 2500,
        retryMs = 2000,
        sweepMs = 1000,
        keepMs = 120000,
    },
    reloadActions = { ISReloadWeaponAction = true, ISInsertMagazine = true, ISEjectMagazine = true,
        ISLoadBulletsInMagazine = true, ISRackFirearm = true, ISUnloadBulletsFromFirearm = true },
    plans = {},
    cooldowns = {},
    contacts = {},
    asked = {},
    adapters = {},
    metrics = { plans = 0, reload = 0, empty = 0, down = 0, stalemate = 0, reached = 0, ended = 0, released = 0,
        coverFire = 0 },
}
ProjectALife.PushPlan = Push

function Push.nowMs()
    if type(Push.adapters.nowMs) == "function" then return tonumber(Push.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Push.enabled()
    local gate = ProjectALife.FeatureGate
    return gate == nil or type(gate.flag) ~= "function" or gate.flag("Combat_SquadPush", true)
end

function Push.reset()
    Push.plans, Push.cooldowns, Push.contacts, Push.asked = {}, {}, {}, {}
    Push.adapters = {}
    for key in pairs(Push.metrics) do Push.metrics[key] = 0 end
end

function Push.groupOf(actor)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    if memory == nil then return nil end
    if type(memory.groupId) == "string" then return memory.groupId end
    return nil
end

function Push.xyz(body)
    if body == nil or type(body.getX) ~= "function" or type(body.getY) ~= "function" or type(body.getZ) ~= "function" then
        return nil
    end
    return tonumber(body:getX()), tonumber(body:getY()), tonumber(body:getZ()) or 0
end

function Push.alive(body)
    return body ~= nil and not (type(body.isDead) == "function" and body:isDead() == true)
end

function Push.currentAction(target)
    if type(Push.adapters.action) == "function" then return Push.adapters.action(target) end
    if target == nil or type(target.getCharacterActions) ~= "function" then return nil end
    local actions = target:getCharacterActions()
    if actions == nil or type(actions.isEmpty) ~= "function" or actions:isEmpty() == true or type(actions.get) ~= "function" then
        return nil
    end
    local action = actions:get(0)
    if action == nil or type(action.getMetaType) ~= "function" then return nil end
    return action:getMetaType()
end

function Push.cue(target)
    if type(Push.adapters.cue) == "function" then return Push.adapters.cue(target) end
    if target == nil then return nil end
    local action = Push.currentAction(target)
    if action ~= nil and Push.reloadActions[tostring(action)] == true then return "reload" end
    if (type(target.isOnFloor) == "function" and target:isOnFloor() == true)
            or (type(target.isKnockedDown) == "function" and target:isKnockedDown() == true) then
        return "down"
    end
    local weapon = type(target.getPrimaryHandItem) == "function" and target:getPrimaryHandItem() or nil
    if weapon ~= nil and type(weapon.isAimedFirearm) == "function" and weapon:isAimedFirearm() == true
            and type(weapon.getCurrentAmmoCount) == "function" and (tonumber(weapon:getCurrentAmmoCount()) or 1) <= 0
            and not (type(weapon.isRoundChambered) == "function" and weapon:isRoundChambered() == true) then
        return "empty"
    end
    return nil
end

function Push.members(groupId, x, y)
    if type(Push.adapters.members) == "function" then return Push.adapters.members(groupId, x, y) or {} end
    local tactics = ProjectALife.SquadTactics
    if tactics == nil or type(tactics.livingMembers) ~= "function" then return {} end
    local _, list = tactics.livingMembers(groupId, nil, x, y, Push.settings.memberRadius)
    return list or {}
end

function Push.engagedOn(uid, target)
    if type(Push.adapters.engagedOn) == "function" then return Push.adapters.engagedOn(uid, target) == true end
    local perception = ProjectALife.Perception
    local engaged = perception ~= nil and type(perception.engagements) == "table" and perception.engagements[uid] or nil
    return type(engaged) == "table" and engaged.target == target
end

function Push.ranged(shell)
    if type(Push.adapters.ranged) == "function" then return Push.adapters.ranged(shell) == true end
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.weaponFor) ~= "function" or type(combat.isRanged) ~= "function" then return false end
    local weapon = combat.weaponFor(shell)
    return weapon ~= nil and combat.isRanged(weapon) == true
end

function Push.healthShare(shell)
    if type(Push.adapters.health) == "function" then return tonumber(Push.adapters.health(shell)) or 1 end
    local simulation = ProjectALife.ShellSimulation
    if simulation == nil or type(simulation.trueHealth) ~= "function" or type(simulation.maximumFor) ~= "function" then
        return 1
    end
    local ok, share = pcall(function() return simulation.trueHealth(shell) / math.max(0.01, simulation.maximumFor(shell)) end)
    return ok and tonumber(share) or 1
end

function Push.standable(x, y, z)
    if type(Push.adapters.standable) == "function" then return Push.adapters.standable(x, y, z) == true end
    local flank = ProjectALife.FlankPlan
    if flank ~= nil and type(flank.standable) == "function" then return flank.standable(x, y, z) end
    return true
end

function Push.isPerson(target)
    if type(Push.adapters.isPerson) == "function" then return Push.adapters.isPerson(target) == true end
    local combat = ProjectALife.Combat
    return combat ~= nil and type(combat.kindOf) == "function" and combat.kindOf(target) ~= "zombie"
end

function Push.coverFire(member, target, now)
    if type(Push.adapters.coverFire) == "function" then return Push.adapters.coverFire(member, target, now) == true end
    local gunner = ProjectALife.ModuleGunner
    local x, y, z = Push.xyz(target)
    if gunner == nil or type(gunner.order) ~= "function" or x == nil then return false end
    local ok, ordered = pcall(gunner.order, member.actor, member.shell, { x = x, y = y, z = z }, now,
        { support = true, durationMs = Push.settings.coverFireMs })
    return ok and ordered == true
end

function Push.callout(member, cue)
    if type(Push.adapters.callout) == "function" then return Push.adapters.callout(member, cue) end
    local speech = ProjectALife.Speech
    if speech == nil or type(speech.sayLine) ~= "function" then return false end
    local line = cue == "reload" and "He's reloading, push now"
        or cue == "empty" and "He's dry, move up"
        or cue == "down" and "He's down, go go"
        or "On me, move up together"
    pcall(speech.sayLine, member.shell, line, "directed")
    return true
end

function Push.leaveOthers(groupId, members)
    local flank = ProjectALife.FlankPlan
    if flank ~= nil and type(flank.finish) == "function" and type(flank.plans) == "table" and flank.plans[groupId] ~= nil then
        flank.finish(groupId, "push", Push.nowMs())
    end
    if flank ~= nil and type(flank.cooldowns) == "table" then
        flank.cooldowns[groupId] = math.max(tonumber(flank.cooldowns[groupId]) or 0, Push.nowMs() + Push.settings.planMs)
    end
    local maneuver = ProjectALife.FireManeuver
    if maneuver ~= nil and type(maneuver.clear) == "function" and type(maneuver.states) == "table" then
        for _, member in ipairs(members) do
            if maneuver.states[member.shell] ~= nil then pcall(maneuver.clear, member.shell, "push") end
        end
    end
end

function Push.leashed(member)
    if type(Push.adapters.leashed) == "function" then return Push.adapters.leashed(member) == true end
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.leashFor) ~= "function" then return false end
    local anchor = combat.leashFor(member.actor)
    return anchor ~= nil
end

function Push.stacked(member, now)
    if type(Push.adapters.stacked) == "function" then return Push.adapters.stacked(member, now) == true end
    local combat = ProjectALife.Combat
    return combat ~= nil and type(combat.stackHeld) == "function" and combat.stackHeld(member.shell, now) == true
end

function Push.free(member, now)
    if type(Push.adapters.free) == "function" then return Push.adapters.free(member, now) == true end
    local combat = ProjectALife.Combat
    return combat == nil or type(combat.squadFree) ~= "function" or combat.squadFree(member.actor, now) == true
end

function Push.team(groupId, target, tx, ty, now)
    local team = {}
    for _, member in ipairs(Push.members(groupId, tx, ty)) do
        if member ~= nil and member.shell ~= nil and Push.alive(member.shell) and Push.engagedOn(member.uid, target)
                and Push.ranged(member.shell) and Push.healthShare(member.shell) >= Push.settings.hurtFloor
                and not Push.leashed(member) and not Push.stacked(member, now)
                and Push.free(member, now) then
            local x, y, z = Push.xyz(member.shell)
            if x ~= nil then
                team[#team + 1] = { uid = member.uid, actor = member.actor, shell = member.shell, x = x, y = y, z = z }
            end
        end
    end
    table.sort(team, function(a, b) return tostring(a.uid) < tostring(b.uid) end)
    return team
end

function Push.contactAge(groupId, target, now)
    local entry = Push.contacts[groupId]
    if entry == nil or entry.target ~= target or now - entry.lastMs > Push.settings.contactIdleMs then
        entry = { target = target, sinceMs = now, lastMs = now }
        Push.contacts[groupId] = entry
    end
    entry.lastMs = now
    return now - entry.sinceMs
end

function Push.start(groupId, target, team, cue, now)
    local s = Push.settings
    local tx, ty, tz = Push.xyz(target)
    local cx, cy = 0, 0
    for _, member in ipairs(team) do cx, cy = cx + member.x, cy + member.y end
    cx, cy = cx / #team, cy / #team
    local ax, ay = tx - cx, ty - cy
    local length = math.sqrt(ax * ax + ay * ay)
    if length < s.minRange or length > s.maxRange then return nil end
    ax, ay = ax / length, ay / length
    local lx, ly = -ay, ax
    table.sort(team, function(a, b)
        local sa = (a.x - cx) * lx + (a.y - cy) * ly
        local sb = (b.x - cx) * lx + (b.y - cy) * ly
        if sa ~= sb then return sa < sb end
        return tostring(a.uid) < tostring(b.uid)
    end)
    local plan = { group = groupId, target = target, cue = cue, startedAtMs = now, goAtMs = now + s.setMs,
        untilMs = now + s.planMs, cx = cx, cy = cy, z = tz, ax = ax, ay = ay, lx = lx, ly = ly,
        travel = math.max(0, length - s.standoff), members = {}, count = #team }
    for index, member in ipairs(team) do
        plan.members[member.uid] = { slot = index, shell = member.shell }
    end
    Push.plans[groupId] = plan
    Push.metrics.plans = Push.metrics.plans + 1
    Push.metrics[cue] = (Push.metrics[cue] or 0) + 1
    Push.leaveOthers(groupId, team)
    Push.callout(team[1], cue)
    return plan
end

function Push.slotPoint(plan, slot, now)
    local s = Push.settings
    local moving = math.max(0, now - plan.goAtMs) / 1000 * s.advancePerSec
    local along = math.min(plan.travel, moving)
    local offset = (slot - (plan.count + 1) / 2) * s.spacing
    local bx, by = plan.cx + plan.ax * along, plan.cy + plan.ay * along
    for _, share in ipairs({ 1, 0.5, 0 }) do
        local x, y = bx + plan.lx * offset * share, by + plan.ly * offset * share
        if Push.standable(x, y, plan.z) then return { x = x, y = y, z = plan.z }, along >= plan.travel end
    end
    return { x = bx, y = by, z = plan.z }, along >= plan.travel
end

function Push.finish(groupId, reason, now)
    local plan = Push.plans[groupId]
    if plan == nil then return false end
    Push.plans[groupId] = nil
    Push.cooldowns[groupId] = now + Push.settings.cooldownMs
    Push.metrics.ended = Push.metrics.ended + 1
    if reason == "reached" then Push.metrics.reached = Push.metrics.reached + 1 end
    return true
end

function Push.maybeStart(actor, groupId, target, now)
    local s = Push.settings
    if now < (Push.cooldowns[groupId] or 0) or now < (Push.asked[groupId] or 0) then return nil end
    Push.asked[groupId] = now + s.askGapMs
    local age = Push.contactAge(groupId, target, now)
    local cue = Push.cue(target)
    if cue == nil and age >= s.stalemateMs then cue = "stalemate" end
    if cue == nil then return nil end
    local tx, ty = Push.xyz(target)
    if tx == nil then return nil end
    local team = Push.team(groupId, target, tx, ty, now)
    local plan
    if #team >= s.minTeam then plan = Push.start(groupId, target, team, cue, now) end
    if plan == nil then Push.asked[groupId] = now + s.retryMs end
    return plan
end

function Push.allowed(actor)
    local registry = ProjectALife.ModuleRegistry
    return registry == nil or type(registry.allows) ~= "function" or registry.allows(actor, "squadPush") == true
end

function Push.slotFor(actor, shell, target, now)
    if type(actor) ~= "table" or target == nil or not Push.enabled() then return nil end
    local groupId = Push.groupOf(actor)
    if groupId == nil then return nil end
    now = tonumber(now) or Push.nowMs()
    local plan = Push.plans[groupId]
    if plan ~= nil then
        local member = plan.members[actor.uid] ~= nil
        if now >= plan.untilMs or not Push.alive(plan.target) then
            Push.finish(groupId, "over", now)
            plan = nil
        elseif member and plan.target ~= target then
            Push.finish(groupId, "target_changed", now)
            plan = nil
        elseif not member and plan.target ~= target then
            return nil
        end
    end
    if not Push.isPerson(target) or not Push.allowed(actor) then return nil end
    if plan == nil then plan = Push.maybeStart(actor, groupId, target, now) end
    if plan == nil then return nil end
    local member = plan.members[actor.uid]
    if member == nil then return nil end
    if Push.healthShare(shell) < Push.settings.hurtFloor then
        plan.members[actor.uid] = nil
        Push.metrics.released = Push.metrics.released + 1
        return nil
    end
    if now < plan.goAtMs then return { hold = true, cue = plan.cue } end
    local point, reached = Push.slotPoint(plan, member.slot, now)
    if reached then
        plan.reachedAtMs = plan.reachedAtMs or now
        if now - plan.reachedAtMs >= Push.settings.holdAtLineMs then
            Push.finish(groupId, "reached", now)
            return nil
        end
    end
    return { point = point, pace = "walk", cue = plan.cue, reached = reached }
end

function Push.release(actor, reason)
    local groupId = Push.groupOf(actor)
    local plan = groupId ~= nil and Push.plans[groupId] or nil
    if plan == nil or plan.members[actor.uid] == nil then return false end
    plan.members[actor.uid] = nil
    Push.metrics.released = Push.metrics.released + 1
    return true
end

function Push.active(actor)
    local groupId = Push.groupOf(actor)
    local plan = groupId ~= nil and Push.plans[groupId] or nil
    if plan == nil or plan.members[actor.uid] == nil then return false end
    local now = Push.nowMs()
    if now >= plan.untilMs or not Push.alive(plan.target) then
        Push.finish(groupId, "over", now)
        return false
    end
    return true
end

function Push.anyMemberAlive(plan)
    for _, member in pairs(plan.members) do
        if member.shell ~= nil and Push.alive(member.shell) then return true end
    end
    return false
end

function Push.sweep(now)
    now = tonumber(now) or Push.nowMs()
    if now < (Push.sweepAtMs or 0) then return 0 end
    Push.sweepAtMs = now + Push.settings.sweepMs
    local keep = Push.settings.keepMs
    local work = 0
    for groupId, plan in pairs(Push.plans) do
        work = work + 1
        if now >= plan.untilMs or not Push.alive(plan.target) or not Push.anyMemberAlive(plan) then
            Push.finish(groupId, "over", now)
        end
    end
    for groupId, untilMs in pairs(Push.cooldowns) do
        if now >= untilMs + keep then Push.cooldowns[groupId] = nil end
    end
    for groupId, untilMs in pairs(Push.asked) do
        if now >= untilMs + keep then Push.asked[groupId] = nil end
    end
    for groupId, entry in pairs(Push.contacts) do
        if now - entry.lastMs > keep then Push.contacts[groupId] = nil end
    end
    return work
end

function Push.onTick()
    Push.sweep(Push.nowMs())
end

function Push.coverFireFor(actor, shell, target, now)
    local groupId = Push.groupOf(actor)
    local plan = groupId ~= nil and Push.plans[groupId] or nil
    local member = plan ~= nil and plan.members[actor.uid] or nil
    if member == nil or now < (member.coverFireAtMs or 0) then return false end
    member.coverFireAtMs = now + Push.settings.coverFireMs
    if Push.coverFire({ actor = actor, shell = shell }, target, now) then
        Push.metrics.coverFire = Push.metrics.coverFire + 1
        return true
    end
    return false
end

function Push.qaLine()
    local m = Push.metrics
    local live = 0
    for _ in pairs(Push.plans) do live = live + 1 end
    return "[ALIFE-QA] PushPlan: plans=" .. m.plans .. " live=" .. live .. " reload=" .. m.reload .. " empty=" .. m.empty
        .. " down=" .. m.down .. " stalemate=" .. m.stalemate .. " reached=" .. m.reached .. " released=" .. m.released
        .. " coverFire=" .. m.coverFire
end

ProjectALife.ModuleRegistry.register({
    id = "squadPush",
    kind = "craft",
    label = "Squad push",
    summary = "When the enemy reloads or goes down, the squad re-aims and advances together in a line, shooting.",
    defaultEnabled = true,
    evaluate = function() return nil end,
})

if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifePushPlan", Push.onTick) else Events.OnTick.Add(Push.onTick) end
end

return Push
