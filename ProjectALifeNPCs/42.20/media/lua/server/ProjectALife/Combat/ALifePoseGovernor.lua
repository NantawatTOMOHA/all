ProjectALife = ProjectALife or {}

local Pose = {
    settings = {
        enabled = true,
        checkMs = 250,
        graceMs = 1200,
        shotMs = 3000,
        pulseMs = 4000,
    },
    metrics = { checks = 0, lowered = 0, released = 0, kept = 0, reasons = {} },
}
ProjectALife.PoseGovernor = Pose

function Pose.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Pose.reset()
    Pose.metrics = { checks = 0, lowered = 0, released = 0, kept = 0, reasons = {} }
end

function Pose.dataOf(shell)
    if shell == nil or type(shell.getModData) ~= "function" then return nil end
    if type(shell.hasModData) == "function" and shell:hasModData() ~= true then return nil end
    local data = shell:getModData()
    if type(data) ~= "table" then return nil end
    return data
end

function Pose.readyPose(shell)
    local animations = ProjectALife.Animations
    local current = animations ~= nil and type(animations.current) == "table" and animations.current[shell] or nil
    if type(current) == "string" and string.sub(current, 1, 6) == "ready_" then return current end
    return nil
end

function Pose.raised(shell, data)
    return data.ProjectALifeAimWalk == true or Pose.readyPose(shell) ~= nil
end

function Pose.indoors(shell)
    if type(shell.getCurrentSquare) ~= "function" then return false end
    local square = shell:getCurrentSquare()
    if square == nil or type(square.getBuilding) ~= "function" then return false end
    return square:getBuilding() ~= nil
end

function Pose.recordOf(uid)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(uid) ~= "string" then return nil end
    local look = registry.peek
    if type(look) ~= "function" then look = registry.read end
    if type(look) ~= "function" then return nil end
    return look(uid)
end

function Pose.confrontation(record, now)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil then return nil end
    if type(memory.robbery) == "table" and memory.robbery.phase ~= "execute" then return "holdup" end
    local held = memory.standoff
    if type(held) == "table" and held.phase ~= "done" then
        local standoff = ProjectALife.Standoff
        if standoff == nil or type(standoff.holdsFor) ~= "function" or standoff.holdsFor(memory, held.playerKey, now) == true then
            return "standoff"
        end
    end
    return nil
end

function Pose.phaseOpen(data)
    local phase = tostring(data.ProjectALifeCombatPhase or "idle")
    return phase ~= "idle" and phase ~= "" and phase ~= "aborted"
end

function Pose.phaseLive(data, now)
    if not Pose.phaseOpen(data) then return false end
    return now - (tonumber(data.ProjectALifeCombatPulseMs) or -1e12) < Pose.settings.pulseMs
end

function Pose.reason(shell, data, now, ended)
    local uid = data.ProjectALifeUID
    if Pose.phaseLive(data, now) then return "combat" end
    if now < (tonumber(data.ProjectALifeCqbPoseUntilMs) or 0) then return "cqb" end
    local decisions = ProjectALife.DecisionLoop
    local state = decisions ~= nil and type(decisions.states) == "table" and type(uid) == "string"
        and decisions.states[uid] or nil
    if type(state) == "table" and (state.kind == "combat" or state.kind == "retreat" or state.kind == "recovering") then
        return "fight"
    end
    local perception = ProjectALife.Perception
    local held = perception ~= nil and type(perception.attackers) == "table" and type(uid) == "string"
        and perception.attackers[uid] or nil
    if type(held) == "table" and now < (tonumber(held.untilMs) or 0) then return "attacked" end
    local combat = ProjectALife.Combat
    if ended ~= true then
        if combat ~= nil and type(combat.postureUntilMs) == "table" and now < (tonumber(combat.postureUntilMs[shell]) or 0) then
            return "alert"
        end
        if now - (tonumber(data.ProjectALifeLastShotAtMs) or -1e12) < Pose.settings.shotMs then return "shooting" end
    end
    if now < (tonumber(data.ProjectALifeSuppressUntilMs) or 0) then return "suppress" end
    if data.ProjectALifeManeuverPin ~= nil then return "maneuver" end
    local animations = ProjectALife.Animations
    if animations ~= nil and type(animations.active) == "table" and animations.active[shell] ~= nil then return "animating" end
    return Pose.confrontation(Pose.recordOf(uid), now)
end

function Pose.lower(shell, data, why)
    local combat = ProjectALife.Combat
    if combat ~= nil and type(combat.setAimWalk) == "function" then
        combat.setAimWalk(shell, false, why)
    else
        data.ProjectALifeAimWalk = false
        if type(shell.SetVariable) == "function" then shell:SetVariable("ALifeAimWalk", "false") end
    end
    data.ProjectALifeAimAtX, data.ProjectALifeAimAtY = nil, nil
    if type(shell.isAiming) == "function" and shell:isAiming() == true and type(shell.setIsAiming) == "function" then
        shell:setIsAiming(false)
    end
    local animations = ProjectALife.Animations
    if animations ~= nil and type(animations.clear) == "function" and Pose.readyPose(shell) ~= nil then
        animations.clear(shell)
    end
    if combat ~= nil and type(combat.setPhase) == "function" and Pose.phaseOpen(data) then
        combat.setPhase(shell, "idle", "none", nil)
    end
end

function Pose.tick(shell, now, supplied)
    local settings = Pose.settings
    if settings.enabled ~= true then return false end
    local data = supplied
    if type(data) ~= "table" then data = Pose.dataOf(shell) end
    if data == nil then return false end
    if not Pose.raised(shell, data) then
        data.ProjectALifePoseSinceMs = nil
        return false
    end
    now = tonumber(now) or Pose.now()
    local nextAt = tonumber(data.ProjectALifePoseCheckAtMs)
    if nextAt ~= nil and now < nextAt and now >= nextAt - settings.checkMs then return false end
    data.ProjectALifePoseCheckAtMs = now + settings.checkMs
    Pose.metrics.checks = Pose.metrics.checks + 1
    if not Pose.indoors(shell) then
        data.ProjectALifePoseSinceMs = nil
        return false
    end
    local why = Pose.reason(shell, data, now)
    if why ~= nil then
        data.ProjectALifePoseSinceMs = nil
        Pose.metrics.kept = Pose.metrics.kept + 1
        Pose.metrics.reasons[why] = (Pose.metrics.reasons[why] or 0) + 1
        return false
    end
    local since = tonumber(data.ProjectALifePoseSinceMs)
    if since == nil or now < since then
        data.ProjectALifePoseSinceMs = now
        return false
    end
    if now - since < settings.graceMs then return false end
    data.ProjectALifePoseSinceMs = nil
    Pose.lower(shell, data, "relaxed_indoors")
    Pose.metrics.lowered = Pose.metrics.lowered + 1
    return true
end

function Pose.release(shell)
    local settings = Pose.settings
    if settings.enabled ~= true then return false end
    local data = Pose.dataOf(shell)
    if data == nil or not Pose.raised(shell, data) then return false end
    if Pose.reason(shell, data, Pose.now(), true) ~= nil then return false end
    Pose.lower(shell, data, "confrontation_over")
    Pose.metrics.released = Pose.metrics.released + 1
    return true
end

return Pose
