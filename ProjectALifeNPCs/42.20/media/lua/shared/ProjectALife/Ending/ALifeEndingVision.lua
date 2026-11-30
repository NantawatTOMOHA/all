require "ProjectALife/Ending/ALifeEndingData"
require "ProjectALife/Ending/ALifeEndingRules"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingVision ~= nil then return ProjectALife.EndingVision end

local Vision = { saved = nil, adapters = {}, metrics = { on = 0, off = 0, last = "none" } }
ProjectALife.EndingVision = Vision

Vision.ghost = { get = "isGhostMode", set = "setGhostMode" }
Vision.legacy = { get = "isWearingNightVisionGoggles", set = "setWearingNightVisionGoggles" }

function Vision.useNew()
    return ProjectALife.EndingRules.on("helienter3_vision")
end

function Vision.read(player, name)
    if type(player[name]) ~= "function" then return false end
    return player[name](player) == true
end

function Vision.write(player, name, value)
    if type(player[name]) ~= "function" then return false end
    player[name](player, value == true)
    return true
end

function Vision.manager()
    if type(Vision.adapters.climate) == "function" then return Vision.adapters.climate() end
    if type(getClimateManager) ~= "function" then return nil end
    return getClimateManager()
end

function Vision.floats(manager)
    local out = {}
    if manager == nil or type(manager.getFloatMax) ~= "function" then return out end
    local wanted = ProjectALife.EndingData.nh.vision
    for index = 0, manager:getFloatMax() - 1 do
        local entry = manager:getClimateFloat(index)
        local name = entry ~= nil and entry:getName() or nil
        if name ~= nil and wanted[name] ~= nil then out[#out + 1] = { entry = entry, want = wanted[name] } end
    end
    return out
end

function Vision.active()
    return Vision.saved ~= nil
end

function Vision.on(player)
    if player == nil then return false end
    if Vision.saved == nil then
        local saved = { new = Vision.useNew(), flags = {}, climate = {} }
        saved.flags[#saved.flags + 1] = { spec = Vision.ghost, was = Vision.read(player, Vision.ghost.get) }
        if saved.new then
            for _, row in ipairs(Vision.floats(Vision.manager())) do
                saved.climate[#saved.climate + 1] = { entry = row.entry, was = row.entry:isEnableAdmin(), value = row.entry:getAdminValue() }
                row.entry:setEnableAdmin(true)
                row.entry:setAdminValue(row.want)
            end
        else
            saved.flags[#saved.flags + 1] = { spec = Vision.legacy, was = Vision.read(player, Vision.legacy.get) }
        end
        Vision.saved = saved
    end
    for _, flag in ipairs(Vision.saved.flags) do Vision.write(player, flag.spec.set, true) end
    Vision.metrics.on = Vision.metrics.on + 1
    Vision.metrics.last = "on"
    return true
end

function Vision.off(player)
    local saved = Vision.saved
    if saved == nil then return false end
    Vision.saved = nil
    for _, row in ipairs(saved.climate) do
        row.entry:setAdminValue(row.value)
        row.entry:setEnableAdmin(row.was == true)
    end
    if player ~= nil then
        for _, flag in ipairs(saved.flags) do Vision.write(player, flag.spec.set, flag.was == true) end
    end
    Vision.metrics.off = Vision.metrics.off + 1
    Vision.metrics.last = "off"
    return true
end

function Vision.clear(player)
    Vision.saved = nil
    for _, row in ipairs(Vision.floats(Vision.manager())) do row.entry:setEnableAdmin(false) end
    if player == nil then return false end
    Vision.write(player, Vision.ghost.set, false)
    Vision.write(player, Vision.legacy.set, false)
    Vision.metrics.last = "clear"
    return true
end

function Vision.qa()
    return string.format(" vision=%s %d/%d", Vision.saved ~= nil and "on" or "off", Vision.metrics.on, Vision.metrics.off)
end

return Vision
