ProjectALife = ProjectALife or {}
if ProjectALife.DrivingProbe then return ProjectALife.DrivingProbe end

local Probe = { version = "0.4.0", canDrive = false, scanLimit = 256, radius = 20 }
ProjectALife.DrivingProbe = Probe

function Probe.read(object, name)
    local ok, value = pcall(function()
        if object == nil or type(object[name]) ~= "function" then return nil end
        return object[name](object)
    end)
    if not ok then return nil end
    return value
end

function Probe.enabled()
    local options = type(SandboxVars)=="table" and SandboxVars.ALifeDriving or nil
    if options and options.Enabled~=nil then return options.Enabled==true end
    local legacy = type(SandboxVars)=="table" and SandboxVars.ALifeDrivingLab or nil
    if legacy then return legacy.EnableProbe==true end
    return true
end

function Probe.admin(player)
    if player == nil then return false end
    local networked = (type(isClient) == "function" and isClient())
        or (type(isServer) == "function" and isServer())
    if not networked then return true end
    return string.lower(tostring(Probe.read(player, "getAccessLevel"))) == "admin"
end

function Probe.nearest(list, player, npcOnly)
    local px, py, pz = Probe.read(player, "getX"), Probe.read(player, "getY"), Probe.read(player, "getZ")
    if type(px) ~= "number" or type(py) ~= "number" or type(pz) ~= "number" then return nil, false end
    local count = Probe.read(list, "size")
    if type(count) ~= "number" then return nil, false end
    local iterator = Probe.read(list, "iterator")
    if iterator == nil and type(list.get) ~= "function" then return nil, false end
    local selected, distance = nil, Probe.radius * Probe.radius
    for index = 0, math.min(count, Probe.scanLimit) - 1 do
        local ok, candidate
        if iterator ~= nil then
            if Probe.read(iterator, "hasNext") ~= true then break end
            candidate = Probe.read(iterator, "next")
            ok = candidate ~= nil
        else
            ok, candidate = pcall(function() return list:get(index) end)
        end
        if ok and candidate ~= nil then
            local data = npcOnly and Probe.read(candidate, "getModData") or nil
            local eligible = not npcOnly or (type(data) == "table" and data.ProjectALifeOwned == true
                and type(data.ProjectALifeUID) == "string" and Probe.read(candidate, "isDead") == false)
            if eligible then
                local x, y, z = Probe.read(candidate, "getX"), Probe.read(candidate, "getY"), Probe.read(candidate, "getZ")
                if type(x) == "number" and type(y) == "number" and type(z) == "number" and math.abs(z - pz) < 0.5 then
                    local d = (x - px) * (x - px) + (y - py) * (y - py)
                    if d < distance then selected, distance = candidate, d end
                end
            end
        end
    end
    return selected, count > Probe.scanLimit
end

function Probe.inspect(player)
    local report = { version = Probe.version, canDrive = false, gate = "inspection_only_use_demo_menu" }
    if not Probe.admin(player) then report.gate = "admin_required" return report end
    if not Probe.enabled() then report.gate = "probe_disabled" return report end
    report.mode = (type(isServer) == "function" and isServer()) and "server"
        or ((type(isClient) == "function" and isClient()) and "client" or "single_player")
    local core = type(getCore) == "function" and getCore() or nil
    report.game = tostring(Probe.read(core, "getVersionNumber") or "unknown")
    local cell = type(getCell) == "function" and getCell() or nil
    local vehicle, vehicleCap = Probe.nearest(Probe.read(cell, "getVehicles"), player, false)
    local npc, npcCap = Probe.nearest(Probe.read(cell, "getZombieList"), player, true)
    report.scanCapped = vehicleCap or npcCap
    report.vehicleFound = vehicle ~= nil
    report.npcFound = npc ~= nil
    if vehicle then
        report.vehicleId = tonumber(Probe.read(vehicle, "getId")) or -1
        report.speed = tonumber(Probe.read(vehicle, "getCurrentSpeedKmHour")) or 0
        report.engineRunning = Probe.read(vehicle, "isEngineRunning") == true
        report.driverPresent = Probe.read(vehicle, "getDriver") ~= nil
        report.localPhysics = Probe.read(vehicle, "isLocalPhysicSim") == true
        report.authorization = tostring(Probe.read(vehicle, "getAuthorizationDescription") or "unavailable")
        report.controllerExposed = Probe.read(vehicle, "getController") ~= nil
        report.controlsExposed = false
    end
    if npc then
        local data = Probe.read(npc, "getModData")
        report.npcUid = data.ProjectALifeUID
        report.npcGeneration = tonumber(data.ProjectALifeGeneration) or -1
        report.npcMoodles = Probe.read(npc, "getMoodles") ~= nil
        report.npcSeated = Probe.read(npc, "getVehicle") ~= nil
        local owner = Probe.read(npc, "getOwnerPlayer")
        report.npcOwnerId = owner and tonumber(Probe.read(owner, "getOnlineID")) or -1
    end
    return report
end

function Probe.summary(report)
    local keys = { "version", "game", "mode", "gate", "canDrive", "vehicleFound", "vehicleId",
        "speed", "engineRunning", "driverPresent", "localPhysics", "authorization", "controllerExposed",
        "controlsExposed", "npcFound", "npcUid", "npcGeneration", "npcMoodles", "npcSeated", "npcOwnerId", "scanCapped" }
    local parts = {}
    for _, key in ipairs(keys) do
        if report[key] ~= nil then
            local value = string.sub(tostring(report[key]), 1, 160):gsub("[%c]", " ")
            parts[#parts + 1] = key .. "=" .. value
        end
    end
    return table.concat(parts, " | ")
end

function Probe.start()
    return false, "inspection_only_use_demo_menu"
end

return Probe
