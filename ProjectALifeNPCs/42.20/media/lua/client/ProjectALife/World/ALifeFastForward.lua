require "ProjectALife/Compat/ALifeFeatureGate"

ProjectALife = ProjectALife or {}

local Fast = {
    cooldownMs = 1500, lastAt = nil, last = nil,
    triggers = { safehouseKnock = "knock", supportArrival = "support", RaidStart = "raid", RaidWarning = "raid", standoffAsk = "ask" },
    metaKinds = { crash = true },
    metrics = { events = 0, interrupted = 0, skipped = 0 },
}
ProjectALife.FastForward = Fast

function Fast.enabled()
    local gate = ProjectALife.FeatureGate
    if type(gate) == "table" and type(gate.flag) == "function" then return gate.flag("FastForward_Interrupt", true) end
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    return not (type(vars) == "table" and vars.FastForward_Interrupt == false)
end

function Fast.controls()
    if type(UIManager) ~= "table" or type(UIManager.getSpeedControls) ~= "function" then return nil end
    local ok, controls = pcall(UIManager.getSpeedControls)
    if ok and controls ~= nil then return controls end
    return nil
end

function Fast.speed(controls)
    local ok, speed = pcall(controls.getCurrentGameSpeed, controls)
    if ok and type(speed) == "number" then return speed end
    return nil
end

function Fast.asleep()
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil or type(player.isAsleep) ~= "function" then return false end
    local ok, asleep = pcall(player.isAsleep, player)
    return ok and asleep == true
end

function Fast.interrupt(reason)
    Fast.metrics.events = Fast.metrics.events + 1
    if not Fast.enabled() then return false end
    local controls = Fast.controls()
    if controls == nil then return false end
    local speed = Fast.speed(controls)
    if speed == nil or speed <= 1 then return false end
    if Fast.asleep() then return false end
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    if Fast.lastAt ~= nil and now - Fast.lastAt < Fast.cooldownMs then
        Fast.metrics.skipped = Fast.metrics.skipped + 1
        return false
    end
    local ok = pcall(controls.SetCurrentGameSpeed, controls, 1)
    if not ok then return false end
    Fast.lastAt, Fast.last = now, reason
    Fast.metrics.interrupted = Fast.metrics.interrupted + 1
    return true
end

function Fast.onServerCommand(module, command, payload)
    if module ~= "ProjectALife" then return false end
    local reason = Fast.triggers[command]
    if reason == nil and command == "MetaEvent" and type(payload) == "table" and Fast.metaKinds[payload.kind] then reason = "meta" end
    if reason == nil then return false end
    return Fast.interrupt(reason)
end

if type(Events) == "table" and Events.OnServerCommand ~= nil then
    Events.OnServerCommand.Add(Fast.onServerCommand)
end

return Fast
