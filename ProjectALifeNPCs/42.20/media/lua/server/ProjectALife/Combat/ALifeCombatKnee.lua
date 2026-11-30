require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeCombatPack"
require "ProjectALife/Combat/ALifeCoverAct"
require "ProjectALife/Combat/ALifeCombatLean"

ProjectALife = ProjectALife or {}

local Knee = {
    states = setmetatable({}, { __mode = "k" }),
    nextAtMs = 0,
    sweepId = 0,
    settings = { sweepMs = 250, enterMs = 600, exitMs = 500, settlePostMs = 1200, settleOpenMs = 2500,
        postMinTiles = 6, openMinTiles = 12, maxTiles = 60, closeTiles = 4, turnCos = 0.7, stillTiles = 0.05,
        retryMs = 1500, coolMs = 2000, budget = 6, rackPauseMs = 1600 },
    postConducts = { sniper = true, overwatch = true, ambusher = true },
    metrics = { sweeps = 0, started = 0, holds = 0, shots = 0, exits = 0, aborted = 0, byClass = {}, refusals = {}, exitsBy = {},
        paused = 0, resumed = 0 },
}
ProjectALife.CombatKnee = Knee

function Knee.on()
    local pack = ProjectALife.CombatPack
    return pack ~= nil and pack.assets() and pack.on("animlean_knee")
end

function Knee.active(shell)
    local st = shell ~= nil and Knee.states[shell] or nil
    return st ~= nil and st.phase ~= nil
end

function Knee.post(data)
    return Knee.postConducts[data.ProjectALifeConduct] == true or data.ProjectALifeViewpoint == true
end

function Knee.idOf(st, phase)
    return ProjectALife.CombatPack.kneeId(st.klass, phase)
end

function Knee.readyPreset(shell)
    local st = shell ~= nil and Knee.states[shell] or nil
    if st == nil or (st.phase ~= "enter" and st.phase ~= "hold") or not Knee.on() then return nil end
    return Knee.idOf(st, "hold")
end

function Knee.shotPreset(shell)
    local st = shell ~= nil and Knee.states[shell] or nil
    if st == nil or (st.phase ~= "enter" and st.phase ~= "hold") or not Knee.on() then return nil end
    Knee.metrics.shots = Knee.metrics.shots + 1
    return Knee.idOf(st, "shot")
end

function Knee.blocked(shell, data, st, now)
    if type(shell.isDead) == "function" and shell:isDead() then return "dead" end
    if type(shell.getVehicle) == "function" and shell:getVehicle() ~= nil then return "vehicle" end
    local animations = ProjectALife.Animations
    if animations.bodyDown(shell) then return "down" end
    if animations.dragLocked(shell) then return "dragging" end
    local traversal = ProjectALife.ObstacleTraversal
    if traversal ~= nil and type(traversal.inClip) == "function" and traversal.inClip(shell) then return "climbing" end
    if data.ProjectALifeInjured ~= nil or (tonumber(data.ProjectALifeDownedUntilMs) or 0) > now then return "injured" end
    if (tonumber(data.ProjectALifeTalkHoldUntilMs) or 0) > now then return "talk" end
    if ProjectALife.CombatLean.heavy(data) then return "heavy" end
    if (type(shell.isMoving) == "function" and shell:isMoving() == true) or data.ProjectALifePathActive == true
            or data.ProjectALifeAimWalk == true then
        return "moving"
    end
    local phase = tostring(data.ProjectALifeCombatPhase or "")
    if ProjectALife.CombatLean.busyPhases[phase] == true then return "busy" end
    if ProjectALife.CombatLean.readyPhases[phase] ~= true then return "phase" end
    if ProjectALife.CombatLean.klassOf(data) == nil then return "weapon" end
    local pose = ProjectALife.CoverAct.stanceOf(shell)
    if pose == "prone" or pose == "crawl" then return "prone" end
    return nil
end

function Knee.track(st, shell, now)
    local x, y = shell:getX(), shell:getY()
    if st.lx == nil or math.abs(x - st.lx) > Knee.settings.stillTiles or math.abs(y - st.ly) > Knee.settings.stillTiles then
        st.lx, st.ly, st.stillSince = x, y, now
    end
end

function Knee.bearing(shell, target)
    if target == nil or type(target.getX) ~= "function" then return nil end
    return ProjectALife.CombatLean.unit(target:getX() - shell:getX(), target:getY() - shell:getY())
end

function Knee.readyFor(shell, st)
    local preset = ProjectALife.CombatLean.readyFor(shell, st.target)
    local pack = ProjectALife.CombatPack
    if preset ~= nil and (pack.isKnee(preset) or pack.isLean(preset)) then return nil end
    return preset
end

function Knee.settle(shell, st)
    local animations = ProjectALife.Animations
    local pack = ProjectALife.CombatPack
    if animations.fallback[shell] ~= nil and pack.isKnee(animations.fallback[shell]) then animations.fallback[shell] = nil end
    if not pack.isKnee(animations.current[shell]) then return false end
    local ready = Knee.readyFor(shell, st)
    if ready ~= nil and animations.apply(shell, ready) == true then return true end
    return animations.clear(shell)
end

function Knee.cool(st, now)
    st.phase, st.pausedSince = nil, nil
    st.nextAtMs = now + Knee.settings.coolMs
end

function Knee.abort(shell, st, reason, now)
    Knee.metrics.aborted = Knee.metrics.aborted + 1
    ProjectALife.CombatLean.count(Knee.metrics.exitsBy, reason)
    Knee.cool(st, now)
    Knee.settle(shell, st)
end

function Knee.exit(shell, st, reason, now)
    local animations = ProjectALife.Animations
    Knee.metrics.exits = Knee.metrics.exits + 1
    ProjectALife.CombatLean.count(Knee.metrics.exitsBy, reason)
    st.phase = "exit"
    st.untilMs = now + Knee.settings.exitMs
    if animations.apply(shell, Knee.idOf(st, "exit")) == true then
        if st.klass == "handgun" then
            animations.fallback[shell] = "knee_handgun_base"
        else
            animations.fallback[shell] = Knee.readyFor(shell, st)
        end
        return true
    end
    Knee.cool(st, now)
    Knee.settle(shell, st)
    return false
end

function Knee.racking(data, st, reason)
    if not ProjectALife.CombatPack.on("kneefix_rack_hold") then return false end
    local phase = data.ProjectALifeCombatPhase
    if reason == "busy" then return phase == "cycle_action" end
    return reason == "phase" and phase == "approach" and st.pausedSince ~= nil
end

function Knee.pause(shell, st, now)
    if st.pausedSince == nil then
        st.pausedSince = now
        Knee.metrics.paused = Knee.metrics.paused + 1
    elseif now - st.pausedSince > Knee.settings.rackPauseMs then
        return Knee.abort(shell, st, "busy", now)
    end
    return false
end

function Knee.resume(shell, st, now)
    if st.phase == "enter" then Knee.metrics.holds = Knee.metrics.holds + 1 end
    st.phase, st.pausedSince = "hold", nil
    if ProjectALife.Animations.apply(shell, Knee.idOf(st, "hold")) ~= true then return "apply" end
    ProjectALife.Animations.fallback[shell] = Knee.idOf(st, "hold")
    Knee.metrics.resumed = Knee.metrics.resumed + 1
    return nil
end

function Knee.start(uid, shell, data, st, now)
    local target, kind = ProjectALife.CombatLean.engagement(uid)
    if target == nil or kind == "zombie" or kind == "animal" then return "no_target" end
    local fx, fy, distance = Knee.bearing(shell, target)
    if fx == nil then return "no_target" end
    local settings = Knee.settings
    local post = Knee.post(data)
    if distance < (post and settings.postMinTiles or settings.openMinTiles) or distance > settings.maxTiles then return "range" end
    if now - (st.stillSince or now) < (post and settings.settlePostMs or settings.settleOpenMs) then return "settling" end
    st.klass, st.target, st.fx, st.fy = ProjectALife.CombatLean.klassOf(data), target, fx, fy
    local animations = ProjectALife.Animations
    if animations.apply(shell, Knee.idOf(st, "enter")) ~= true then return "apply" end
    animations.fallback[shell] = Knee.idOf(st, "hold")
    st.phase, st.pausedSince = "enter", nil
    st.untilMs = now + settings.enterMs
    Knee.metrics.started = Knee.metrics.started + 1
    ProjectALife.CombatLean.count(Knee.metrics.byClass, st.klass)
    return nil
end

function Knee.live(shell, data, st, now)
    local animations = ProjectALife.Animations
    local reason = Knee.blocked(shell, data, st, now)
    if reason ~= nil and Knee.racking(data, st, reason) then return Knee.pause(shell, st, now) end
    if reason == nil and st.pausedSince ~= nil then reason = Knee.resume(shell, st, now) end
    if reason == nil and not ProjectALife.CombatPack.isKnee(animations.current[shell]) then reason = "replaced" end
    local target = ProjectALife.CombatLean.engagement(st.uid)
    if reason == nil and (target == nil or target ~= st.target) then reason = "target" end
    if reason == nil then
        local fx, fy, distance = Knee.bearing(shell, target)
        if fx == nil or fx * st.fx + fy * st.fy < Knee.settings.turnCos then
            reason = "turn"
        elseif distance < Knee.settings.closeTiles then
            reason = "close"
        end
    end
    if reason ~= nil then
        if reason == "target" or reason == "phase" or reason == "turn" or reason == "close" then return Knee.exit(shell, st, reason, now) end
        return Knee.abort(shell, st, reason, now)
    end
    if st.phase == "enter" and now >= st.untilMs then
        if animations.apply(shell, Knee.idOf(st, "hold")) ~= true then return Knee.abort(shell, st, "apply", now) end
        st.phase = "hold"
        Knee.metrics.holds = Knee.metrics.holds + 1
        return true
    end
    return false
end

function Knee.step(uid, shell, data, st, now, budget)
    Knee.track(st, shell, now)
    if st.phase == "enter" or st.phase == "hold" then return Knee.live(shell, data, st, now) end
    local animations = ProjectALife.Animations
    local pack = ProjectALife.CombatPack
    if st.phase == "exit" then
        if now < st.untilMs then return false end
        Knee.cool(st, now)
        Knee.settle(shell, st)
        return true
    end
    if pack.isKnee(animations.current[shell]) then Knee.settle(shell, st) end
    local held = data.ProjectALifeHeldBump
    if type(held) == "string" and string.sub(held, 1, 19) == "ALifeStationaryKnee" and not pack.isKnee(animations.current[shell]) then
        data.ProjectALifeHeldBump = nil
    end
    if now < (st.nextAtMs or 0) or budget.left <= 0 then return false end
    local reason = Knee.blocked(shell, data, st, now)
    if reason == nil and ProjectALife.CombatLean.active(shell) then reason = "leaning" end
    if reason == nil then
        budget.left = budget.left - 1
        reason = Knee.start(uid, shell, data, st, now)
    end
    if reason ~= nil then
        ProjectALife.CombatLean.count(Knee.metrics.refusals, reason)
        if reason ~= "settling" then st.nextAtMs = now + Knee.settings.retryMs end
        return false
    end
    return true
end

function Knee.forget(shell)
    local st = Knee.states[shell]
    Knee.states[shell] = nil
    if st ~= nil and st.phase ~= nil then pcall(Knee.settle, shell, st) end
end

function Knee.sweep(now)
    local lean = ProjectALife.CombatLean
    now = tonumber(now) or lean.nowMs()
    if now < Knee.nextAtMs then return 0 end
    Knee.nextAtMs = now + Knee.settings.sweepMs
    if not Knee.on() then
        for shell in pairs(Knee.states) do Knee.forget(shell) end
        return 0
    end
    local watchdog = ProjectALife.Watchdog
    if watchdog == nil or type(watchdog.bindings) ~= "table" then return 0 end
    Knee.sweepId = Knee.sweepId + 1
    local id, work = Knee.sweepId, 0
    local budget = { left = Knee.settings.budget }
    for uid, binding in pairs(watchdog.bindings) do
        local shell = type(binding) == "table" and binding.shell or nil
        local data = shell ~= nil and lean.dataOf(shell) or nil
        if data ~= nil and lean.drives(shell) then
            local st = Knee.states[shell]
            local phase = data.ProjectALifeCombatPhase
            local engaged = phase ~= nil and phase ~= "idle" and phase ~= "aborted" and phase ~= ""
            if st ~= nil and st.uid ~= uid then
                Knee.forget(shell)
                st = nil
            end
            if st ~= nil or engaged then
                if st == nil then
                    st = { uid = uid, nextAtMs = 0 }
                    Knee.states[shell] = st
                end
                st.seen = id
                work = work + 1
                local ok, err = pcall(Knee.step, uid, shell, data, st, now, budget)
                if not ok then
                    Knee.metrics.faults = (Knee.metrics.faults or 0) + 1
                    Knee.lastFault = tostring(err)
                end
                if st.phase == nil and not engaged and now >= (st.nextAtMs or 0) then Knee.states[shell] = nil end
            end
        end
    end
    for shell, st in pairs(Knee.states) do
        if st.seen ~= id then Knee.forget(shell) end
    end
    Knee.metrics.sweeps = Knee.metrics.sweeps + 1
    return work
end

function Knee.onTick()
    Knee.sweep(ProjectALife.CombatLean.nowMs())
end

function Knee.reset()
    Knee.states = setmetatable({}, { __mode = "k" })
    Knee.nextAtMs, Knee.sweepId = 0, 0
    for key, value in pairs(Knee.metrics) do
        if type(value) == "table" then Knee.metrics[key] = {} else Knee.metrics[key] = 0 end
    end
end

function Knee.qaLine()
    local m = Knee.metrics
    local flat = ProjectALife.CombatLean.flat
    return "[ALIFE-QA] CombatKnee: started=" .. m.started .. " holds=" .. m.holds .. " shots=" .. m.shots
        .. " exits=" .. m.exits .. " aborted=" .. m.aborted .. " byClass=" .. flat(m.byClass)
        .. " refused=" .. flat(m.refusals) .. " exitBy=" .. flat(m.exitsBy) .. " paused=" .. m.paused .. " resumed=" .. m.resumed
end

if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeCombatKnee", Knee.onTick) else Events.OnTick.Add(Knee.onTick) end
end

return Knee
