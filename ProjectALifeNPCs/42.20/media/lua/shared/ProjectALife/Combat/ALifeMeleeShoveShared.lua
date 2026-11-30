ProjectALife = ProjectALife or {}

local Shove = ProjectALife.MeleeShove or {}
ProjectALife.MeleeShove = Shove

Shove.settings = Shove.settings or {
    normalStaggerPercent = 100,
    juggernautScale = 0.35,
    windowMs = 1200,
    cooldownMs = 4000,
    damageTakenScale = 1.5,
}
if Shove.installed == nil then Shove.installed = false end
Shove.metrics = Shove.metrics or {}
for _, key in ipairs({ "asked", "staggered", "resisted", "cooling", "knockdownsRefused", "bonusHits",
        "pushed", "applied", "parried" }) do
    if Shove.metrics[key] == nil then Shove.metrics[key] = 0 end
end

function Shove.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Shove.dataOf(shell)
    if shell == nil or type(shell.getModData) ~= "function" then return nil end
    local ok, data = pcall(shell.getModData, shell)
    if ok and type(data) == "table" then return data end
    return nil
end

function Shove.applyRemote(message, now)
    if type(message) ~= "table" or type(message.uid) ~= "string" then return false, "invalid" end
    local executor = ProjectALife.Executor
    local entry = executor ~= nil and type(executor.executed) == "table" and executor.executed[message.uid] or nil
    if entry == nil or entry.shell == nil then return false, "not_executed" end
    if type(executor.entryMatches) ~= "function" or not executor.entryMatches(entry.shell, message.uid, entry) then
        return false, "shell_identity_changed"
    end
    if type(executor.authorityFor) ~= "function" or executor.authorityFor(entry.shell) ~= true then
        return false, "not_owner"
    end
    if tonumber(message.generation) ~= nil and entry.generation ~= tonumber(message.generation) then
        return false, "generation_mismatch"
    end
    local data = Shove.dataOf(entry.shell)
    if data == nil then return false, "no_data" end
    now = tonumber(now) or Shove.now()
    local ms = math.max(0, math.min(5000, tonumber(message.ms) or 0))
    local readyMs = math.max(ms, math.min(30000, tonumber(message.readyMs) or ms))
    data.ProjectALifeJuggOpenUntilMs = now + ms
    data.ProjectALifeJuggShoveReadyAtMs = now + readyMs
    if (tonumber(data.ProjectALifeStaggerUntilMs) or -1e12) < now + ms then data.ProjectALifeStaggerUntilMs = now + ms end
    local animations = ProjectALife.Animations
    if animations ~= nil and type(animations.apply) == "function" then
        local hurt = ProjectALife.HurtAnim
        local okHurt, handled = false, false
        if hurt ~= nil then okHurt, handled = pcall(hurt.react, entry.shell, { dir = "front", stagger = true }) end
        if not (okHurt and handled == true) then pcall(animations.apply, entry.shell, "hit_react") end
    end
    Shove.metrics.applied = Shove.metrics.applied + 1
    return true, "applied"
end

function Shove.onServerCommand(module, command, message)
    if module ~= "ProjectALife" or command ~= "meleeStagger" then return end
    Shove.applyRemote(message)
end

return Shove
