require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Anim/ALifeAnimStyle"
require "ProjectALife/Anim/ALifeAnimManifest"
require "ProjectALife/Anim/ALifeTalkAnim"
require "ProjectALife/Anim/ALifeAnimDrivers"

ProjectALife = ProjectALife or {}

local Pose = {
    settings = { retryMs = 4000 },
    states = setmetatable({}, { __mode = "k" }),
    adapters = {},
    metrics = { steps = 0, picked = 0, none = 0, released = 0, dropped = 0, busy = 0, dry = 0, applyFailed = 0, vars = 0 },
}
ProjectALife.TalkPose = Pose

function Pose.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("anim4_gesture") == true
end

function Pose.nowMs()
    if type(Pose.adapters.nowMs) == "function" then return tonumber(Pose.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Pose.note(tag)
    Pose.metrics.dry = Pose.metrics.dry + 1
    local drivers = ProjectALife.AnimDrivers
    if drivers ~= nil and type(drivers.note) == "function" then drivers.note("talk", tag) end
end

function Pose.state(shell)
    local st = Pose.states[shell]
    if st == nil then
        st = { held = false, seenAt = 0, done = false, active = nil, session = 0 }
        Pose.states[shell] = st
    end
    return st
end

function Pose.holding(data, now)
    return (tonumber(data.ProjectALifeTalkHoldUntilMs) or 0) > now
end

function Pose.groupOf(data)
    local base = data.ProjectALifeGaitBase
    if type(base) == "string" and base ~= "" then return base end
    local gait = ProjectALife.GaitStyle
    if gait ~= nil and type(gait.kindOf) == "function" then return gait.kindOf(data.ProjectALifeFactionId) end
    return "neutral"
end

function Pose.moodOf(shell, data, now)
    if type(Pose.adapters.mood) == "function" then return Pose.adapters.mood(shell, data, now) end
    local fear = tonumber(data.ProjectALifeFearUntilMs) or 0
    local panic = tonumber(data.PanicUntilMs) or 0
    if fear > now or panic > now then return "nervous" end
    local registry, relations = ProjectALife.ActorRegistry, ProjectALife.Relations
    local uid = data.ProjectALifeUID
    if registry ~= nil and relations ~= nil and type(relations.playerStance) == "function" and type(uid) == "string" then
        local ok, record = pcall(registry.read, uid)
        local memory = ok and type(record) == "table" and record.memory or nil
        if type(memory) == "table" and memory.talkHoldPlayerKey ~= nil then
            local good, stance = pcall(relations.playerStance, record, memory.talkHoldPlayerKey)
            if good then
                if stance == "careful" then return "nervous" end
                if stance == "friendly" then return "friendly" end
            end
        end
    end
    return "neutral"
end

function Pose.eligible(def, dry)
    local anim = ProjectALife.TalkAnim
    local ids = def.rows
    if ids == nil then
        ids = {}
        if def.enter ~= nil then ids[#ids + 1] = def.enter end
        ids[#ids + 1] = def.idle
        if def.exit ~= nil then ids[#ids + 1] = def.exit end
    end
    for index = 1, #ids do
        if not anim.delivers(ids[index], dry) then return false end
    end
    return true
end

function Pose.pick(mood, class, group, uid, dry, salt)
    local anim = ProjectALife.TalkAnim
    local seed = ProjectALife.AnimStyle.seedOf(type(uid) == "string" and uid or "") + (tonumber(salt) or 0) * 101
    if seed % 100 >= anim.settings.poseChance then return nil end
    local total, list = 0, {}
    for index = 1, #anim.order do
        local key = anim.order[index]
        local def = anim.poses[key]
        local classOk = def.class == class or (class == "holstered" and def.class == "none")
        if classOk and (def.only == nil or def.only[group] == true) and Pose.eligible(def, dry) then
            local weight = (def.base or 0) + (def.moods[mood] or 0) + (def.bonusGroups ~= nil and def.bonusGroups[group] or 0)
            if weight > 0 then
                list[#list + 1] = { key = key, weight = weight }
                total = total + weight
            end
        end
    end
    if total <= 0 then return nil end
    local point = math.floor(seed / 100) % total
    for index = 1, #list do
        if point < list[index].weight then return list[index].key end
        point = point - list[index].weight
    end
    return nil
end

function Pose.free(shell)
    local animations = ProjectALife.Animations
    return animations.current[shell] == nil and animations.active[shell] == nil
end

function Pose.stand(shell, data)
    if ProjectALife.Animations.combatHold[shell] == true or ProjectALife.Animations.readyCarry[shell] == true then return false end
    local phase = data.ProjectALifeCombatPhase
    if phase ~= nil and phase ~= "" and phase ~= "idle" and phase ~= "aborted" then return false end
    local moving = false
    pcall(function() moving = shell:isMoving() == true end)
    if moving then return false end
    local mounted = false
    pcall(function() mounted = shell.getVehicle ~= nil and shell:getVehicle() ~= nil end)
    return not mounted
end

function Pose.owns(id)
    local anim = ProjectALife.TalkAnim
    for index = 1, #anim.order do
        local def = anim.poses[anim.order[index]]
        if def.idle == id or def.enter == id or def.exit == id then return true end
    end
    return false
end

function Pose.holds(shell)
    local ps = Pose.states[shell]
    if ps == nil or ps.active == nil or ps.active.idle == nil then return false end
    local animations = ProjectALife.Animations
    local current = animations.current[shell]
    if current == nil then return false end
    return Pose.owns(current) or animations.fallback[shell] == ps.active.idle
end

function Pose.start(shell, key, def, now)
    local animations = ProjectALife.Animations
    local vars = ProjectALife.AnimVars
    if def.var ~= nil then
        vars.set(shell, "ALifeTalkIdle", def.var, { now = now })
        Pose.metrics.vars = Pose.metrics.vars + 1
        return { key = key, var = true }
    end
    local entry = def.enter
    if entry == nil then entry = def.idle end
    local ok, applied = pcall(animations.apply, shell, entry)
    if not (ok and applied == true) then
        Pose.metrics.applyFailed = Pose.metrics.applyFailed + 1
        return nil
    end
    if def.enter ~= nil then animations.fallback[shell] = def.idle end
    return { key = key, idle = def.idle, exit = def.exit }
end

function Pose.release(shell, ps, now)
    local active = ps.active
    ps.active = nil
    Pose.metrics.released = Pose.metrics.released + 1
    local animations = ProjectALife.Animations
    if active.var == true then
        ProjectALife.AnimVars.clear(shell, { "ALifeTalkIdle" })
        return true
    end
    local current = animations.current[shell]
    local ours = current ~= nil and Pose.owns(current)
    if not ours and animations.fallback[shell] ~= active.idle then return false end
    animations.fallback[shell] = nil
    if active.exit ~= nil and Pose.eligible({ idle = active.exit }, false) and current == active.idle then
        local ok, applied = pcall(animations.apply, shell, active.exit)
        if ok and applied == true then return true end
    end
    if ours then animations.clear(shell) end
    return true
end

function Pose.maintain(shell, ps)
    local active = ps.active
    if active == nil or active.var == true then return end
    local animations = ProjectALife.Animations
    local current = animations.current[shell]
    if current ~= nil and (Pose.owns(current) or animations.fallback[shell] == active.idle) then return end
    ps.active = nil
    Pose.metrics.dropped = Pose.metrics.dropped + 1
end

function Pose.attempt(shell, data, ps, now, dry)
    local class = ProjectALife.TalkAnim.classOf(data)
    if class == "melee" then
        ps.done = true
        return false
    end
    if not Pose.stand(shell, data) or not Pose.free(shell) then
        Pose.metrics.busy = Pose.metrics.busy + 1
        return false
    end
    local key = Pose.pick(Pose.moodOf(shell, data, now), class, Pose.groupOf(data), data.ProjectALifeUID, dry, ps.session)
    ps.done = true
    if key == nil then
        Pose.metrics.none = Pose.metrics.none + 1
        return false
    end
    if dry then
        Pose.note("pose:" .. key)
        return false
    end
    local active = Pose.start(shell, key, ProjectALife.TalkAnim.poses[key], now)
    if active == nil then return false end
    ps.active = active
    Pose.metrics.picked = Pose.metrics.picked + 1
    return true
end

function Pose.step(shell, data, st, ctx, now)
    local dry = ctx ~= nil and ctx.dry == true
    if not dry and not Pose.on() then return end
    Pose.metrics.steps = Pose.metrics.steps + 1
    local ps = Pose.states[shell]
    if not Pose.holding(data, now) then
        if ps ~= nil then
            if ps.active ~= nil then Pose.release(shell, ps, now) end
            ps.held, ps.done = false, false
        end
        return
    end
    if ps == nil then ps = Pose.state(shell) end
    if not ps.held then
        ps.held, ps.done, ps.seenAt = true, false, now
        ps.session = ps.session + 1
    end
    if ps.active ~= nil then
        Pose.maintain(shell, ps)
        return
    end
    if ps.done then return end
    if now - ps.seenAt > Pose.settings.retryMs then
        ps.done = true
        return
    end
    Pose.attempt(shell, data, ps, now, dry)
end

function Pose.qaLine()
    local m = Pose.metrics
    return "[ALIFE-QA] TalkPose: steps=" .. m.steps .. " picked=" .. m.picked .. " none=" .. m.none .. " released=" .. m.released
        .. " dropped=" .. m.dropped .. " busy=" .. m.busy .. " vars=" .. m.vars .. " failed=" .. m.applyFailed
end

ProjectALife.AnimDrivers.register("talk", { row = "anim4_gesture", step = Pose.step })

return Pose
