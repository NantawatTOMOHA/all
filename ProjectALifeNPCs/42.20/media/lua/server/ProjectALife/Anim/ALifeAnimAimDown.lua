require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeAnimActs"

ProjectALife = ProjectALife or {}

local Experiments = ProjectALife.Experiments

local Down = {
    state = setmetatable({}, { __mode = "k" }),
    settings = { deepTiles = 1.1, deepHold = 0.3, midTiles = 3.2, floorGap = 0.6, stepMs = 220, staleMs = 2500 },
    metrics = { served = 0, stepped = 0, shots = 0, refused = 0 },
}
ProjectALife.AnimAimDown = Down

Down.presets = {
    handgun = { mid = "ready_down_mid_handgun", deep = "ready_down_deep_handgun", shot = "shot_down_handgun" },
    rifle = { mid = "ready_down_mid_rifle", deep = "ready_down_deep_rifle", shot = "shot_down_rifle" },
}

function Down.reset()
    Down.state = setmetatable({}, { __mode = "k" })
    Down.metrics = { served = 0, stepped = 0, shots = 0, refused = 0 }
end

function Down.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Down.classOf(shell)
    local combat = ProjectALife.Combat
    if combat ~= nil and type(combat.variable) == "function" and tostring(combat.variable(shell, "ALifeWeaponClass")) == "handgun" then
        return "handgun"
    end
    return "rifle"
end

function Down.isDown(target)
    local combat = ProjectALife.Combat
    if combat ~= nil and type(combat.targetIsDown) == "function" and combat.targetIsDown(target) == true then return true end
    local extra = ProjectALife.Anim4
    return extra ~= nil and extra.lying(target) == true
end

function Down.pitchFor(shell, target, previous)
    if shell == nil or target == nil or not Experiments.enabled("anim_aim_down") then return nil end
    if type(shell.getX) ~= "function" or type(target.getX) ~= "function" then return nil end
    if not Down.isDown(target) then return nil end
    local settings = Down.settings
    if math.abs(shell:getZ() - target:getZ()) > settings.floorGap then return nil end
    local dx, dy = target:getX() - shell:getX(), target:getY() - shell:getY()
    local distance = math.sqrt(dx * dx + dy * dy)
    local deep = settings.deepTiles
    if previous == "deep" then deep = deep + settings.deepHold end
    if distance <= deep then return "deep" end
    local mid = settings.midTiles
    local extra = ProjectALife.Anim4
    if extra ~= nil then mid = extra.midLimit(mid, previous) end
    if distance <= mid then return "mid" end
    return nil
end

function Down.presetFor(shell, weapon, target)
    if shell == nil or target == nil then return nil end
    local now = Down.now()
    local state = Down.state[shell]
    if state ~= nil and now - state.seenMs > Down.settings.staleMs then
        state = nil
        Down.state[shell] = nil
    end
    local want = Down.pitchFor(shell, target, state ~= nil and state.pose or nil)
    local rows = Down.presets[Down.classOf(shell)]
    if want == nil then
        if state == nil or state.pose == nil then return nil end
        if state.pose == "deep" then
            state.pose, state.stepUntilMs, state.seenMs = "mid", now + Down.settings.stepMs, now
            Down.metrics.stepped = Down.metrics.stepped + 1
            return rows.mid
        end
        if now < (state.stepUntilMs or 0) then
            state.seenMs = now
            return rows.mid
        end
        Down.state[shell] = nil
        return nil
    end
    if state == nil then
        state = { pose = "mid", stepUntilMs = now + Down.settings.stepMs, seenMs = now }
        Down.state[shell] = state
        Down.metrics.stepped = Down.metrics.stepped + 1
    end
    state.seenMs = now
    if want == "deep" and state.pose == "mid" and now >= (state.stepUntilMs or 0) then
        state.pose = "deep"
    elseif want == "mid" and state.pose == "deep" then
        state.pose, state.stepUntilMs = "mid", now + Down.settings.stepMs
    end
    Down.metrics.served = Down.metrics.served + 1
    return rows[state.pose]
end

function Down.shotPresetFor(shell, target)
    if shell == nil or target == nil then return nil end
    local state = Down.state[shell]
    if state == nil or state.pose == nil then return nil end
    if Down.pitchFor(shell, target, state.pose) == nil then return nil end
    local dx, dy = target:getX() - shell:getX(), target:getY() - shell:getY()
    local reach = Down.settings.midTiles + (state.pose == "mid" and Down.settings.deepHold or 0)
    if dx * dx + dy * dy > reach * reach then return nil end
    Down.metrics.shots = Down.metrics.shots + 1
    return Down.presets[Down.classOf(shell)].shot
end

function Down.forget(shell)
    if shell ~= nil then Down.state[shell] = nil end
end

return Down
