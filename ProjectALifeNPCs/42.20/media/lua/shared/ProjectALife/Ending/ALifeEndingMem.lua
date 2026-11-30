require "ProjectALife/Ending/ALifeEndingData"
require "ProjectALife/Ending/ALifeEndingRules"
require "ProjectALife/Ending/ALifeEndingVision"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingMem ~= nil then return ProjectALife.EndingMem end

local Mem = { adapters = {}, metrics = { enters = 0, safe = 0, last = "none" } }
ProjectALife.EndingMem = Mem

Mem.jvm = { free = "getFreeMemory", total = "getTotalMemory", max = "getMaxMemory" }

function Mem.mb(value)
    if type(value) ~= "number" then return nil end
    if value > 10000000 then return value / 1048576 end
    return value
end

function Mem.core()
    if type(Mem.adapters.core) == "function" then return Mem.adapters.core() end
    if type(getCore) ~= "function" then return nil end
    return getCore()
end

function Mem.read(core, name)
    if core == nil or type(core[name]) ~= "function" then return nil end
    local ok, value = pcall(core[name], core)
    if not ok then return nil end
    return Mem.mb(value)
end

function Mem.probe()
    local out = {}
    if type(collectgarbage) == "function" then
        local ok, kb = pcall(collectgarbage, "count")
        if ok and type(kb) == "number" then out.heap = kb / 1024 end
    end
    local core = Mem.core()
    out.free = Mem.read(core, Mem.jvm.free)
    out.total = Mem.read(core, Mem.jvm.total)
    out.max = Mem.read(core, Mem.jvm.max)
    return out
end

function Mem.pressure(probe)
    local limits = ProjectALife.EndingData.nh.mem
    if probe == nil then return false, "none" end
    if probe.free ~= nil and probe.free < limits.freeMb then return true, "free" end
    if probe.heap ~= nil and probe.max ~= nil and probe.max > 0 and probe.heap > probe.max * limits.heapShare then return true, "heap" end
    if probe.heap ~= nil and probe.heap > limits.heapMb then return true, "heap" end
    return false, "ok"
end

function Mem.text(probe)
    local function f(value) return value ~= nil and string.format("%.0f", value) or "n/a" end
    return string.format("heapMb=%s freeMb=%s totalMb=%s maxMb=%s", f(probe.heap), f(probe.free), f(probe.total), f(probe.max))
end

function Mem.enter(player, out)
    local rules = ProjectALife.EndingRules
    local vision = ProjectALife.EndingVision
    if not rules.on("heli_enter_safe") then
        vision.on(player)
        return false
    end
    local probe = Mem.probe()
    local low, why = Mem.pressure(probe)
    Mem.metrics.enters = Mem.metrics.enters + 1
    Mem.metrics.last = why
    if type(out) == "function" then out("[ALIFE-HELI] enter mem=" .. Mem.text(probe) .. " pressure=" .. why .. " vision=" .. (low and "skipped" or "on")) end
    if low then
        Mem.metrics.safe = Mem.metrics.safe + 1
        return true
    end
    vision.on(player)
    return false
end

function Mem.qa()
    return string.format(" mem=%d/%d %s", Mem.metrics.safe, Mem.metrics.enters, Mem.metrics.last)
end

return Mem
