require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Shells/ALifeAIFence"
require "ProjectALife/Anim/ALifeAnimVars"
require "ProjectALife/Anim/ALifeAnimStyle"
require "ProjectALife/Anim/ALifeAnimManifest"

ProjectALife = ProjectALife or {}

local Drivers = {
    regs = {},
    order = {},
    list = {},
    listCount = 0,
    cursor = 1,
    rebuildAtMs = 0,
    nextAtMs = 0,
    qaAtMs = 0,
    settings = { sweepMs = 250, budget = 8, rebuildMs = 2000, qaEveryMs = 60000 },
    states = setmetatable({}, { __mode = "k" }),
    ctx = { dry = false },
    adapters = {},
    metrics = { sweeps = 0, steps = 0, npcs = 0, skipped = 0, faults = 0, idle = 0, rebuilds = 0, wouldPlay = 0,
        lastFault = "-" },
    would = {},
}
ProjectALife.AnimDrivers = Drivers

function Drivers.nowMs()
    if type(Drivers.adapters.nowMs) == "function" then return tonumber(Drivers.adapters.nowMs()) or 0 end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Drivers.drives(shell)
    if type(Drivers.adapters.drives) == "function" then return Drivers.adapters.drives(shell) == true end
    local fence = ProjectALife.AIFence
    return fence ~= nil and type(fence.drivesBody) == "function" and fence.drivesBody(shell) == true
end

function Drivers.register(name, def)
    if type(name) ~= "string" or type(def) ~= "table" or type(def.step) ~= "function" or type(def.row) ~= "string" then
        return false
    end
    if Drivers.regs[name] ~= nil then return false end
    Drivers.regs[name] = { name = name, row = def.row, step = def.step }
    Drivers.order[#Drivers.order + 1] = name
    return true
end

function Drivers.note(name, tag)
    local key = name .. ":" .. tag
    Drivers.would[key] = (Drivers.would[key] or 0) + 1
    Drivers.metrics.wouldPlay = Drivers.metrics.wouldPlay + 1
end

function Drivers.rebuild(now)
    local watchdog = ProjectALife.Watchdog
    local count = 0
    if watchdog ~= nil and type(watchdog.bindings) == "table" then
        for uid in pairs(watchdog.bindings) do
            count = count + 1
            Drivers.list[count] = uid
        end
    end
    for index = count + 1, Drivers.listCount do Drivers.list[index] = nil end
    Drivers.listCount = count
    if Drivers.cursor > count then Drivers.cursor = 1 end
    Drivers.rebuildAtMs = now + Drivers.settings.rebuildMs
    Drivers.metrics.rebuilds = Drivers.metrics.rebuilds + 1
end

function Drivers.active(row, dry)
    if dry then return true end
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(row) == true
end

function Drivers.step(uid, binding, now, dry)
    local shell = type(binding) == "table" and binding.shell or nil
    if shell == nil or not Drivers.drives(shell) then
        Drivers.metrics.skipped = Drivers.metrics.skipped + 1
        return false
    end
    local dataOk, data = pcall(shell.getModData, shell)
    if not dataOk or type(data) ~= "table" then return false end
    local st = Drivers.states[shell]
    if st == nil then
        st = { uid = uid }
        Drivers.states[shell] = st
    end
    local ctx = Drivers.ctx
    ctx.uid, ctx.shell, ctx.data, ctx.now, ctx.dry = uid, shell, data, now, dry
    ctx.phase = data.ProjectALifeCombatPhase
    for index = 1, #Drivers.order do
        local reg = Drivers.regs[Drivers.order[index]]
        if Drivers.active(reg.row, dry) then
            local ok, err = pcall(reg.step, shell, data, st, ctx, now)
            if not ok then
                Drivers.metrics.faults = Drivers.metrics.faults + 1
                Drivers.metrics.lastFault = string.sub(tostring(err), 1, 120)
            end
            Drivers.metrics.steps = Drivers.metrics.steps + 1
        end
    end
    ctx.shell, ctx.data = nil, nil
    return true
end

function Drivers.sweep(now)
    now = tonumber(now) or Drivers.nowMs()
    if now < Drivers.nextAtMs then return 0 end
    Drivers.nextAtMs = now + Drivers.settings.sweepMs
    local vars = ProjectALife.AnimVars
    local on = vars ~= nil and vars.on() == true
    local dry = vars ~= nil and vars.dry() == true
    if not on and not dry then
        Drivers.metrics.idle = Drivers.metrics.idle + 1
        return 0
    end
    if on then vars.sweep(now) end
    local perf = ProjectALife.Perf
    if perf ~= nil and (perf.level or 0) > 0 and perf.pause("animSweep") then return 0 end
    if now >= Drivers.rebuildAtMs then Drivers.rebuild(now) end
    local watchdog = ProjectALife.Watchdog
    if watchdog == nil or type(watchdog.bindings) ~= "table" or Drivers.listCount == 0 or #Drivers.order == 0 then
        return 0
    end
    Drivers.metrics.sweeps = Drivers.metrics.sweeps + 1
    local work, tries = 0, 0
    local budget = Drivers.settings.budget
    local useDry = dry and not on
    while work < budget and tries < Drivers.listCount do
        tries = tries + 1
        local uid = Drivers.list[Drivers.cursor]
        Drivers.cursor = Drivers.cursor + 1
        if Drivers.cursor > Drivers.listCount then Drivers.cursor = 1 end
        local binding = uid ~= nil and watchdog.bindings[uid] or nil
        if binding ~= nil and Drivers.step(uid, binding, now, useDry) then
            work = work + 1
            Drivers.metrics.npcs = Drivers.metrics.npcs + 1
        end
    end
    if dry and now >= Drivers.qaAtMs then
        Drivers.qaAtMs = now + Drivers.settings.qaEveryMs
        if type(print) == "function" then print(Drivers.qaLine()) end
    end
    return work
end

function Drivers.flat(map)
    local parts = {}
    for key, value in pairs(map) do parts[#parts + 1] = key .. "=" .. value end
    table.sort(parts)
    if #parts == 0 then return "-" end
    return table.concat(parts, ",")
end

function Drivers.qaLine()
    local m = Drivers.metrics
    local vars = ProjectALife.AnimVars
    return "[ALIFE-QA] AnimDrivers: sweeps=" .. m.sweeps .. " npcs=" .. m.npcs .. " steps=" .. m.steps
        .. " skipped=" .. m.skipped .. " idle=" .. m.idle .. " faults=" .. m.faults .. " wouldPlay=" .. m.wouldPlay
        .. " would=" .. Drivers.flat(Drivers.would) .. " writes=" .. tostring(vars ~= nil and vars.metrics.writes or 0)
        .. " dryWrites=" .. tostring(vars ~= nil and vars.metrics.dryWrites or 0)
        .. " lastFault=" .. tostring(m.lastFault)
end

function Drivers.onTick()
    Drivers.sweep(Drivers.nowMs())
end

function Drivers.reset()
    Drivers.states = setmetatable({}, { __mode = "k" })
    Drivers.list, Drivers.listCount, Drivers.cursor = {}, 0, 1
    Drivers.nextAtMs, Drivers.rebuildAtMs, Drivers.qaAtMs = 0, 0, 0
    Drivers.would = {}
end

Drivers.register("core", { row = "anim4_core", step = function(shell, data, st, ctx, now)
    local style = ProjectALife.AnimStyle
    if style == nil then return end
    if ctx.dry == true then
        local uid = data.ProjectALifeUID
        Drivers.note("core", "style" .. tostring(style.index(shell, type(uid) == "string" and uid or nil)))
        return
    end
    style.stamp(shell, data)
end })

if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
    if ProjectALife.Handlers ~= nil then
        ProjectALife.Handlers.add("OnTick", "ALifeAnimDrivers", Drivers.onTick)
    else
        Events.OnTick.Add(Drivers.onTick)
    end
end

return Drivers
