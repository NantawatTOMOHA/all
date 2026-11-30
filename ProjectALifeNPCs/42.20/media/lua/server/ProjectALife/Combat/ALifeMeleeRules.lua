require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Records/ALifeFireAvoidData"

ProjectALife = ProjectALife or {}

local Rules = {
    data = ProjectALife.FireAvoidData,
    rush = {},
    metrics = { walked = 0, rushes = 0, backSteps = 0, stayed = 0, gunStayed = 0, startFear = 0 },
}
ProjectALife.MeleeRules = Rules

function Rules.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(name) == true
end

function Rules.unit(uid, salt)
    local text = tostring(uid) .. ":" .. tostring(salt)
    local h = 7
    for index = 1, #text do h = (h * 31 + string.byte(text, index)) % 1000003 end
    return (h % 10000) / 10000
end

function Rules.applies(weapon, target)
    local combat = ProjectALife.Combat
    if combat == nil or weapon == nil or target == nil then return false end
    if combat.isRanged(weapon) or not combat.targetIsHuman(target) or combat.targetIsDown(target) then return false end
    return true
end

function Rules.targetSpeed(st, target, now)
    local combat = ProjectALife.Combat
    local tx, ty = combat.xyOf(target)
    if tx == nil then return nil end
    local d = Rules.data.melee
    if st.at == nil or now < st.at or now - st.at > d.staleMs then
        st.at, st.x, st.y, st.speed = now, tx, ty, nil
        return nil
    end
    local elapsed = now - st.at
    if elapsed < d.sampleMs then return st.speed end
    local measured = math.sqrt((tx - st.x) ^ 2 + (ty - st.y) ^ 2) / (elapsed / 1000)
    if st.speed == nil then st.speed = measured else st.speed = st.speed * 0.5 + measured * 0.5 end
    st.at, st.x, st.y = now, tx, ty
    return st.speed
end

function Rules.pace(actor, shell, weapon, target, distance, pace, now, aim)
    if type(aim) ~= "table" or distance == nil or not Rules.on("fireavoid_melee_pace") then return pace end
    if not Rules.applies(weapon, target) then return pace end
    local d = Rules.data.melee
    local uid = type(actor) == "table" and actor.uid or nil
    local st = aim.melee
    if st == nil then
        st = {}
        aim.melee = st
    end
    local speed = Rules.targetSpeed(st, target, now)
    local rushing = st.rushUntil ~= nil and now < st.rushUntil
    if distance <= d.rushTiles then
        if not rushing then Rules.metrics.rushes = Rules.metrics.rushes + 1 end
        st.rushUntil = now + d.rushHoldMs
        rushing = true
    end
    if rushing then
        if uid ~= nil then Rules.rush[uid] = st.rushUntil end
        return pace
    end
    if speed ~= nil and speed >= d.movingSpeed then
        local combat = ProjectALife.Combat
        local data = combat.dataOf(shell)
        if data ~= nil then
            data.ProjectALifeChaseTempo = nil
            data.ProjectALifeChargeRunUntilMs = nil
        end
        combat.endBurst(shell)
        Rules.metrics.walked = Rules.metrics.walked + 1
        return "walk"
    end
    return pace
end

function Rules.destination(actor, shell, weapon, target, distance, destination, now)
    if type(destination) ~= "table" or distance == nil or not Rules.on("fireavoid_melee_pace") then return destination end
    if not Rules.applies(weapon, target) then return destination end
    local d = Rules.data.melee
    local reach = ProjectALife.MeleeCharge.reachOf(weapon, target)
    if distance > reach + d.stepBand or distance < 0.3 then return destination end
    local held = type(target.getPrimaryHandItem) == "function" and target:getPrimaryHandItem() or nil
    if held == nil or ProjectALife.Combat.isRanged(held) then return destination end
    local uid = type(actor) == "table" and actor.uid or "?"
    local offset = Rules.unit(uid, "step") * d.stepEveryMs
    if (now + offset) % d.stepEveryMs >= d.stepBackMs then return destination end
    local sx, sy = ProjectALife.Combat.xyOf(shell)
    local tx, ty = ProjectALife.Combat.xyOf(target)
    if sx == nil or tx == nil then return destination end
    local length = math.sqrt((sx - tx) ^ 2 + (sy - ty) ^ 2)
    if length < 0.05 then return destination end
    Rules.metrics.backSteps = Rules.metrics.backSteps + 1
    return { x = sx + (sx - tx) / length * d.stepTiles, y = sy + (sy - ty) / length * d.stepTiles, z = destination.z }
end

function Rules.stays(actor, shell, threat, reason, ratio, now)
    if type(actor) ~= "table" or actor.uid == nil or threat == nil or not Rules.on("fireavoid_wounded_stay") then
        return false
    end
    local combat = ProjectALife.Combat
    if combat == nil or combat.peekKind(threat) == "zombie" then return false end
    if type(actor.memory) == "table" and actor.memory.companion ~= nil then return false end
    now = tonumber(now) or 0
    local qa3 = ProjectALife.CombatQa3
    if qa3 ~= nil and qa3.modeOf(actor, now) ~= "fight" then return false end
    local d = Rules.data.wounded
    if d.reasons[reason] == true and (tonumber(ratio) or 1) >= d.minHealth then
        if Rules.unit(actor.uid, "wd" .. math.floor(now / d.bucketMs)) < d.chance then
            Rules.metrics.stayed = Rules.metrics.stayed + 1
            return true, "wounded_stays"
        end
        return false
    end
    if d.gunReasons[reason] == true then
        local until_ = Rules.rush[actor.uid]
        if until_ ~= nil and now < until_ and shell ~= nil and type(shell.getPrimaryHandItem) == "function" then
            local held = shell:getPrimaryHandItem()
            if held ~= nil and not combat.isRanged(held) then
                Rules.metrics.gunStayed = Rules.metrics.gunStayed + 1
                return true, "melee_rush"
            end
        end
    end
    return false
end

function Rules.startFear(day)
    if not Rules.on("fireavoid_fear_start") then return 1 end
    local d = Rules.data.startFear
    day = math.max(0, tonumber(day) or 0)
    Rules.metrics.startFear = Rules.metrics.startFear + 1
    return d.factor + (1 - d.factor) * math.min(1, day / d.rampDays)
end

function Rules.forget(uid)
    Rules.rush[uid] = nil
end

function Rules.qaLine()
    local m = Rules.metrics
    return "MeleeRules: walked=" .. m.walked .. " rushes=" .. m.rushes .. " backSteps=" .. m.backSteps
        .. " stayed=" .. m.stayed .. " gunStayed=" .. m.gunStayed
end

return Rules
