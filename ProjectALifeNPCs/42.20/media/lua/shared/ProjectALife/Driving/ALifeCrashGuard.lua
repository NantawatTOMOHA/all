require "ProjectALife/Core/ALifeSafeCall"
require "ProjectALife/Driving/ALifeVehicleList"

ProjectALife = ProjectALife or {}
if ProjectALife.CrashGuard then return ProjectALife.CrashGuard end

local Guard = {
    optionName = "PlayerDamageFromCrash",
    dataKey = "ProjectALifeCrashGuard",
    scanMs = 1000,
    graceMs = 4000,
    holding = false,
    started = false,
    nextAt = 0,
    lastSeen = 0,
    loggedFailure = false,
    adapters = {},
    metrics = { armed = 0, released = 0, recovered = 0, failed = 0, alreadyOff = 0, scans = 0 },
}
ProjectALife.CrashGuard = Guard

function Guard.now()
    if type(Guard.adapters.now) == "function" then return Guard.adapters.now() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Guard.log(line)
    if type(Guard.adapters.log) == "function" then return Guard.adapters.log(line) end
    print("[ALIFE-CRASHGUARD] " .. tostring(line))
end

function Guard.option()
    if type(Guard.adapters.option) == "function" then return Guard.adapters.option() end
    if type(getSandboxOptions) ~= "function" then return nil end
    local options = getSandboxOptions()
    if options == nil or type(options.getOptionByName) ~= "function" then return nil end
    local option = options:getOptionByName(Guard.optionName)
    if option == nil or type(option.getValue) ~= "function" or type(option.setValue) ~= "function" then return nil end
    return option
end

function Guard.store()
    if type(Guard.adapters.store) == "function" then return Guard.adapters.store() end
    if type(ModData) ~= "table" or type(ModData.getOrCreate) ~= "function" then return nil end
    return ModData.getOrCreate(Guard.dataKey)
end

function Guard.client()
    if type(Guard.adapters.client) == "function" then return Guard.adapters.client() end
    return type(isClient) == "function" and isClient() == true
end

function Guard.fail(reason)
    Guard.metrics.failed = Guard.metrics.failed + 1
    if not Guard.loggedFailure then
        Guard.loggedFailure = true
        Guard.log("cannot hold " .. Guard.optionName .. " off (" .. tostring(reason) .. "): a crash with an NPC seated can end the game")
    end
    return false
end

function Guard.arm(why)
    if Guard.client() then return true end
    Guard.lastSeen = Guard.now()
    if Guard.holding then return true end
    local option = Guard.option()
    if option == nil then return Guard.fail("option missing") end
    local current = option:getValue()
    if current == false then
        Guard.metrics.alreadyOff = Guard.metrics.alreadyOff + 1
        return true
    end
    if current ~= true then return Guard.fail("option unreadable") end
    local store = Guard.store()
    if store ~= nil then store.held = true end
    option:setValue(false)
    if option:getValue() ~= false then
        if store ~= nil then store.held = nil end
        return Guard.fail("option refused the write")
    end
    Guard.holding = true
    Guard.metrics.armed = Guard.metrics.armed + 1
    Guard.log("crash damage to seated riders held off (" .. tostring(why) .. ")")
    return true
end

function Guard.restore(kind)
    local option = Guard.option()
    if option == nil then return false end
    option:setValue(true)
    if option:getValue() ~= true then return false end
    local store = Guard.store()
    if store ~= nil then store.held = nil end
    Guard.holding = false
    Guard.metrics[kind] = Guard.metrics[kind] + 1
    Guard.log("crash damage to riders restored (" .. kind .. ")")
    return true
end

function Guard.vehicles()
    if type(Guard.adapters.vehicles) == "function" then return Guard.adapters.vehicles() end
    if type(getCell) ~= "function" then return nil end
    local cell = getCell()
    if cell == nil or type(cell.getVehicles) ~= "function" then return nil end
    return cell:getVehicles()
end

function Guard.isPlayer(character)
    if type(Guard.adapters.isPlayer) == "function" then return Guard.adapters.isPlayer(character) end
    return type(instanceof) == "function" and instanceof(character, "IsoPlayer") == true
end

function Guard.seated(vehicle)
    if vehicle == nil or type(vehicle.getMaxPassengers) ~= "function" or type(vehicle.getCharacter) ~= "function" then return false end
    for seat = 0, vehicle:getMaxPassengers() - 1 do
        local character = vehicle:getCharacter(seat)
        if character ~= nil and not Guard.isPlayer(character) then return true end
    end
    return false
end

function Guard.visit(vehicle)
    if not Guard.found and Guard.seated(vehicle) then Guard.found = true end
end

function Guard.occupied()
    local list = Guard.vehicles()
    local walker = ProjectALife.VehicleList
    if list == nil or walker == nil then return false end
    Guard.found = false
    walker.eachIn(list, Guard.visit)
    return Guard.found == true
end

function Guard.tick()
    local now = Guard.now()
    if now < Guard.nextAt then return end
    Guard.nextAt = now + Guard.scanMs
    if not Guard.started then
        Guard.started = true
        local store = Guard.store()
        if store ~= nil and store.held == true and not Guard.holding and not Guard.client() then Guard.restore("recovered") end
    end
    if not Guard.holding then return end
    Guard.metrics.scans = Guard.metrics.scans + 1
    if Guard.occupied() then
        Guard.lastSeen = now
    elseif now - Guard.lastSeen >= Guard.graceMs then
        Guard.restore("released")
    end
end

if Events ~= nil and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
    Events.OnTick.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:Guard.tick", Guard.tick) or Guard.tick)
end

return Guard
