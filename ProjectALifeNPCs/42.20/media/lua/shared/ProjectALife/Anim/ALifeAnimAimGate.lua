require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Gate = {
    row = "animfix_aimwins",
    phases = { aim = true, fire = true, shoot = true, kite = true },
    calm = nil,
    metrics = { checks = 0, aiming = 0, cancelled = 0 },
}
ProjectALife.AnimAimGate = Gate

function Gate.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(Gate.row) == true
end

function Gate.dataOf(shell)
    if shell == nil or type(shell.getModData) ~= "function" then return nil end
    local ok, data = pcall(shell.getModData, shell)
    if ok and type(data) == "table" then return data end
    return nil
end

function Gate.aiming(shell, data)
    if shell == nil then return false end
    if data == nil then data = Gate.dataOf(shell) end
    if data ~= nil then
        if data.ProjectALifeAimWalk == true then return true end
        local phase = data.ProjectALifeCombatPhase
        if type(phase) == "string" and Gate.phases[phase] == true then return true end
    end
    local animations = ProjectALife.Animations
    local hold = animations ~= nil and animations.combatHold or nil
    return type(hold) == "table" and hold[shell] == true
end

function Gate.blocks(shell, data)
    if not Gate.on() then return false end
    Gate.metrics.checks = Gate.metrics.checks + 1
    if not Gate.aiming(shell, data) then return false end
    Gate.metrics.aiming = Gate.metrics.aiming + 1
    return true
end

function Gate.addIds(set, list, classes)
    if type(list) ~= "table" then return end
    for _, value in pairs(list) do
        if type(value) == "string" then
            if string.find(value, "%%s") ~= nil then
                for index = 1, #classes do set[string.format(value, classes[index])] = true end
            else
                set[value] = true
            end
        end
    end
end

function Gate.calmSet()
    if Gate.calm ~= nil then return Gate.calm end
    local set = {}
    local cover = ProjectALife.CoverAnimData
    if type(cover) == "table" then
        Gate.addIds(set, cover.look, type(cover.classes) == "table" and cover.classes or {})
    end
    local hold = ProjectALife.HoldStyleData
    if type(hold) == "table" then Gate.addIds(set, hold.fidget, {}) end
    Gate.calm = set
    return set
end

function Gate.isCalm(id)
    return type(id) == "string" and Gate.calmSet()[id] == true
end

function Gate.cancel(shell)
    if shell == nil or not Gate.on() then return false end
    local animations = ProjectALife.Animations
    if animations == nil then return false end
    local done = false
    local look = ProjectALife.LookAnim
    if look ~= nil and type(look.calmDown) == "function" then done = look.calmDown(shell) == true end
    local current = type(animations.current) == "table" and animations.current[shell] or nil
    if Gate.isCalm(current) and type(animations.clear) == "function" then
        animations.clear(shell)
        done = true
    end
    if done then Gate.metrics.cancelled = Gate.metrics.cancelled + 1 end
    return done
end

function Gate.qaLine()
    local m = Gate.metrics
    return "[ALIFE-QA] AnimAimGate: on=" .. tostring(Gate.on()) .. " checks=" .. m.checks .. " aiming=" .. m.aiming
        .. " cancelled=" .. m.cancelled
end

return Gate
