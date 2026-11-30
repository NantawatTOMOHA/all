require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Anim/ALifeAnimStyle"
require "ProjectALife/Anim/ALifeAnimManifest"

ProjectALife = ProjectALife or {}

local Probe = {
    radius = 14,
    adapters = {},
    metrics = { plays = 0, refused = 0, sets = 0, clears = 0, lastRefusal = "-", lastId = "-" },
}
ProjectALife.AnimProbe = Probe

function Probe.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("anim4_probe") == true
end

function Probe.refuse(reason)
    Probe.metrics.refused = Probe.metrics.refused + 1
    Probe.metrics.lastRefusal = reason
    return false, reason
end

function Probe.origin()
    if type(Probe.adapters.origin) == "function" then return Probe.adapters.origin() end
    if type(getPlayer) ~= "function" then return nil end
    local ok, player = pcall(getPlayer)
    if not ok or player == nil then return nil end
    return player:getX(), player:getY()
end

function Probe.target(uid)
    local watchdog = ProjectALife.Watchdog
    if watchdog == nil or type(watchdog.bindings) ~= "table" then return nil end
    if uid ~= nil then
        local binding = watchdog.bindings[uid]
        return type(binding) == "table" and binding.shell or nil
    end
    local ox, oy = Probe.origin()
    if ox == nil then return nil end
    local best, bestD = nil, Probe.radius * Probe.radius
    for _, binding in pairs(watchdog.bindings) do
        local shell = type(binding) == "table" and binding.shell or nil
        if shell ~= nil then
            local dx, dy = shell:getX() - ox, shell:getY() - oy
            local d = dx * dx + dy * dy
            if d < bestD then best, bestD = shell, d end
        end
    end
    return best
end

function Probe.gates(shell, row, text)
    if row.mask == true and type(shell.SetVariable) == "function" then
        shell:SetVariable("ALifeA4Mask", text)
        shell:SetVariable("ALifeA4Root", text)
    end
    if (row.kind == "loco" or row.kind == "idle") and type(shell.SetVariable) == "function" then
        shell:SetVariable("ALifeA4Gait", text)
    end
end

function Probe.play(id, uid, variant)
    if not Probe.on() then return Probe.refuse("probe_off") end
    local manifest = ProjectALife.AnimManifest
    local row = manifest ~= nil and manifest.row(id) or nil
    if row == nil then return Probe.refuse("unknown_id") end
    if row.kind == "loco" or row.kind == "idle" then return Probe.refuse("not_a_preset") end
    local shell = Probe.target(uid)
    if shell == nil then return Probe.refuse("no_target") end
    Probe.gates(shell, row, "true")
    local style = ProjectALife.AnimStyle
    if style ~= nil then style.override[shell] = tonumber(variant) end
    local ok, reason = ProjectALife.Animations.apply(shell, id, true)
    if style ~= nil then style.override[shell] = nil end
    if not ok then return Probe.refuse(tostring(reason)) end
    Probe.metrics.plays = Probe.metrics.plays + 1
    Probe.metrics.lastId = id
    return true
end

function Probe.set(name, value, uid)
    if not Probe.on() then return Probe.refuse("probe_off") end
    local vars = ProjectALife.AnimVars
    local text = vars ~= nil and vars.valid(name, value) or nil
    if text == nil then return Probe.refuse("invalid_variable") end
    local shell = Probe.target(uid)
    if shell == nil then return Probe.refuse("no_target") end
    if vars.on() then
        vars.set(shell, name, text)
    elseif type(shell.SetVariable) == "function" then
        shell:SetVariable(name, text)
    end
    Probe.metrics.sets = Probe.metrics.sets + 1
    return true
end

function Probe.clear(uid)
    if not Probe.on() then return Probe.refuse("probe_off") end
    local shell = Probe.target(uid)
    if shell == nil then return Probe.refuse("no_target") end
    ProjectALife.Animations.clear(shell)
    local vars = ProjectALife.AnimVars
    if vars ~= nil then vars.clear(shell, vars.dynNames(), true) end
    if type(shell.SetVariable) == "function" then
        shell:SetVariable("ALifeA4Mask", "false")
        shell:SetVariable("ALifeA4Root", "false")
    end
    Probe.metrics.clears = Probe.metrics.clears + 1
    return true
end

function Probe.list(row)
    local manifest = ProjectALife.AnimManifest
    if manifest == nil then return {} end
    if row ~= nil then return manifest.byRow[row] or {} end
    return manifest.order
end

function Probe.qaLine()
    local m = Probe.metrics
    return "[ALIFE-QA] AnimProbe: on=" .. tostring(Probe.on()) .. " plays=" .. m.plays .. " sets=" .. m.sets
        .. " clears=" .. m.clears .. " refused=" .. m.refused .. " lastRefusal=" .. tostring(m.lastRefusal)
        .. " lastId=" .. tostring(m.lastId)
end

return Probe
