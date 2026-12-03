WR = WR or {}

WR.MOD_ID = "WaterRestoration"
WR.MAINTENANCE_DURATION_MULTIPLIER = 1.20
WR.DATA_KEY = "WaterRestorationData"
WR.MANUAL_ITEM = "Base.WaterPlantManual"
WR.TARGET_TOLERANCE = 1

WR.TARGETS = {
    central = { id = "central", kind = "central", x = 8044, y = 15360, z = 0 },
    panel1 = { id = "panel1", kind = "panel", x = 8055, y = 15360, z = 0 },
    panel2 = { id = "panel2", kind = "panel", x = 8063, y = 15360, z = 0 },
    panel3 = { id = "panel3", kind = "panel", x = 8071, y = 15360, z = 0 },
    roundValve1 = { id = "roundValve1", kind = "valve", x = 8065, y = 15326, z = 0 },
    roundValve2 = { id = "roundValve2", kind = "valve", x = 8065, y = 15309, z = 0 },
    roundValve3 = { id = "roundValve3", kind = "valve", x = 8065, y = 15291, z = 0 },
    basinValve1 = { id = "basinValve1", kind = "valve", x = 8039, y = 15302, z = 0 },
    basinValve2 = { id = "basinValve2", kind = "valve", x = 8032, y = 15302, z = 0 },
    basinValve3 = { id = "basinValve3", kind = "valve", x = 8025, y = 15302, z = 0 },
    basinValve4 = { id = "basinValve4", kind = "valve", x = 8018, y = 15302, z = 0 },
}

WR.PANEL_IDS = { "panel1", "panel2", "panel3" }
WR.VALVE_IDS = {
    "roundValve1", "roundValve2", "roundValve3",
    "basinValve1", "basinValve2", "basinValve3", "basinValve4",
}
WR.COMPUTER_IDS = { "central", "panel1", "panel2", "panel3" }

WR.OFFICE_AREA = { minX = 7999, maxX = 8021, minY = 15268, maxY = 15292, minZ = 0, maxZ = 1 }
WR.OFFICE_ROOMS = {
    {0,7999,15268,12,3},
    {0,7999,15271,10,4},
    {0,8000,15275,9,2},
    {0,8014,15268,8,11},
    {1,8014,15268,8,7},
    {1,8014,15275,8,7},
    {0,8014,15283,6,6},
    {1,8014,15288,8,5}
}


WR.OPTION_DEFAULTS = {
    ElectricityLevel = 7,
    MechanicsLevel = 7,
    StrengthLevel = 6,
    WeldingLevel = 4,
    CentralScrap = 10,
    PanelScrap = 10,
    StationScrap = 9,
    ValveBars = 2,
    RequireScrewdriver = true,
    RequirePipeWrench = true,
    RequireTorch = true,
    RequireWeldingMask = true,
    RequireWrench = true,
    TorchUses = 1,
    MaintenanceEnabled = true,
    MaintenanceDays = 21,
    MaintenanceMultiplier = 1.2,
    CentralMaintenanceDays = 0,
    PanelMaintenanceDays = 0,
    ValveMaintenanceDays = 0,
    StationMaintenanceDays = 0,
    MaintenanceScrap = 2,
    StationMaintenanceScrap = 2,
    RequireManual = true,
    IndividualManual = true,
    ManualReadTime = 800,
    LaptopPlantChance = 40,
    LaptopMilitaryChance = 30,
    LaptopSpawnBatteries = 4,
    LaptopBatteryCount = 4,
    LaptopHours = 168,
    LaptopConsumption = 1.0,
    LaptopReplaceCharged = false,
    RequireLaptopPairing = true,
    LaptopChance_military_1424_5376 = -1,
    LaptopChance_military_5510_12413 = -1,
    LaptopChance_military_7218_8289 = -1,
    LaptopChance_military_12425_4179 = -1,
    LaptopChance_military_12664_3933 = -1,
    LaptopChance_military_13392_3935 = -1,
    LaptopChance_military_14499_3958 = -1,
    LaptopChance_military_15269_3725 = -1,
    LaptopChance_military_15529_3834 = -1,
    LaptopChance_military_15568_3576 = -1,
    GeneratorCapacity = 80,
    GeneratorMinimum = 20,
    GeneratorFuelRate = 0.11904761904761904,
    GeneratorWearDays = 42,
    GeneratorWearMultiplier = 1.0,
    GeneratorRepairCondition = 100,
    GeneratorElectricityLevel = 5,
    GeneratorMechanicsLevel = 5,
    GeneratorRepairScrap = 10,
    GeneratorServiceScrap = 2,
    GeneratorRepairBars = 4,
    RequirePower = true,
    RequireRepairSequence = true,
    RepairTimeMultiplier = 1.0,
    MaintenanceTimeMultiplier = 1.0,
    ValveTimeMultiplier = 1.0,
    ActionSounds = true,
    AmbientSounds = true,
    AmbientVolume = 1.0,
    ResultMessages = true,
    MaintenanceWarnings = true
}
function WR.option(name, fallback)
    if fallback == nil then fallback = WR.OPTION_DEFAULTS[name] end
    local ok, value = pcall(function()
        local found = getSandboxOptions():getOptionByName("WaterRestoration." .. name)
        if found then return found:getValue() end
    end)
    if ok and value ~= nil then return value end
    return fallback
end
function WR.manualKnown(player)
    if not WR.option("RequireManual") then return true end
    if not player then return false end
    if player:getModData().WRManualRead == true then return true end
    if not WR.option("IndividualManual") then
        if isClient() then return WR.ClientState and WR.ClientState.manualRead == true end
        return ModData.getOrCreate(WR.DATA_KEY).sharedManualRead == true
    end
    return false
end
function WR.serviceDays(id)
    if not WR.option("MaintenanceEnabled") then return 1000000000 end
    local key = id == "central" and "CentralMaintenanceDays" or
        (id and id:find("Valve") and "ValveMaintenanceDays" or "PanelMaintenanceDays")
    if id == "station" then key = "StationMaintenanceDays" end
    local days = WR.option(key)
    return days > 0 and days or WR.option("MaintenanceDays") * WR.option("MaintenanceMultiplier")
end
function WR.actionTime(command, target, duration)
    local multiplier = 1
    if command:find("repair") then multiplier = WR.option("RepairTimeMultiplier")
    elseif command:find("maintain") or command == "serviceGenerator" then multiplier = WR.option("MaintenanceTimeMultiplier") end
    if target and target.kind == "valve" then multiplier = multiplier * WR.option("ValveTimeMultiplier") end
    return math.max(1, (duration or 1) * multiplier)
end
function WR.playSound(player, name)
    if player and name and WR.option("ActionSounds") then return player:playSound(name) end
end
function WR.requiredTool(name)
    local options = {Screwdriver="RequireScrewdriver",PipeWrench="RequirePipeWrench",BlowTorch="RequireTorch",Wrench="RequireWrench"}
    return not options[name] or WR.option(options[name])
end

function WR.getRequirements()
    return {
        electricity=WR.option("ElectricityLevel"), mechanics=WR.option("MechanicsLevel"),
        strength=WR.option("StrengthLevel"), centralScrap=WR.option("CentralScrap"),
        panelScrap=WR.option("PanelScrap"), stationScrap=WR.option("StationScrap"),
        maintenanceScrap=WR.option("MaintenanceScrap"), maintenanceDays=WR.serviceDays("central"),
    }
end

function WR.findTargetAt(x, y, z)
    local best, bestDistance = nil, math.huge
    for _, target in pairs(WR.TARGETS) do
        if z == target.z then
            local distance = math.abs(x - target.x) + math.abs(y - target.y)
            if distance <= WR.TARGET_TOLERANCE and distance < bestDistance then
                best, bestDistance = target, distance
            end
        end
    end
    return best
end

function WR.isInsideOffice(x, y, z)
    for _, r in ipairs(WR.OFFICE_ROOMS) do
        if z == r[1] and x >= r[2] and y >= r[3] and x < r[2]+r[4] and y < r[3]+r[5] then return true end
    end
    return false
end
function WR.isOfficeSquare(square)
    if not square or not WR.isInsideOffice(square:getX(),square:getY(),square:getZ()) then return false end
    local room=square:getRoom()
    return room ~= nil and room:getName() == "office"
end

print("[WaterRestoration] shared configuration loaded")

-- Use the same explicit item traversal for UI validation and material consumption.
function WR.getElectronicScrap(inventory)
    local result = {}
    local function visit(container)
        local items = container:getItems()
        for i = 0, items:size() - 1 do
            local item = items:get(i)
            if item:getFullType() == "Base.ElectronicsScrap" then
                result[#result + 1] = item
            end
            if instanceof(item, "InventoryContainer") then visit(item:getInventory()) end
        end
    end
    visit(inventory)
    return result
end

function WR.countElectronicScrap(inventory)
    return #WR.getElectronicScrap(inventory)
end

WR.ALL_IDS = { "central", "panel1", "panel2", "panel3", "roundValve1", "roundValve2", "roundValve3", "basinValve1", "basinValve2", "basinValve3", "basinValve4" }
function WR.condition(data, id, day)
    local ready = id == "central" and data.centralRepaired or data.panels[id] or data.valves[id]
    if not ready then return 0 end
    if not data.wasActivated or not WR.option("MaintenanceEnabled") then return 100 end
    local serviced = data.servicedAt and data.servicedAt[id] or day
    return math.max(0, math.min(100, 100 * (1 - (day - serviced) / WR.serviceDays(id))))
end
function WR.nextService(data)
    local oldest = math.huge
    for _, id in ipairs(WR.ALL_IDS) do oldest = math.min(oldest, (data.servicedAt[id] or 0) + WR.serviceDays(id)) end
    return oldest
end
function WR.showResult(player, message, remaining)
    if not player then return end
    local key = "IGUI_WR_Result_" .. message
    if remaining ~= nil then key = "IGUI_WR_Progress_" .. message .. tostring(remaining) end
    if WR.option("ResultMessages") then player:Say(getText(key,math.min(WR.option("GeneratorCapacity"),WR.option("GeneratorMinimum")))) end
    if message == "StationActivated" then WR.playSound(player, "WR_StationFlow") end
    if message == "ValveOpened" or string.sub(message,1,6)=="Valve_" then WR.playSound(player, "WR_ValveFlow") end
    if message == "WaterActivated" then
        if WR.PlantAmbience then WR.PlantAmbience.beginStartup() end
        WR.playSound(player, "WR_WaterReturn")
    end
end

-- Towns and named residential settlements from the installed base-map annotations.
WR.SupplyLocations = {
    {name="West Point", x=11654, y=6864},
    {name="Riverside", x=6450, y=5430},
    {name="Muldraugh", x=10754, y=9926},
    {name="Brandenburg", x=2056, y=6070},
    {name="Ekron", x=634, y=9746},
    {name="Irvington", x=2427, y=14185},
    {name="Echo Creek", x=3589, y=10952},
    {name="Louisville", x=13077, y=2238},
    {name="March Ridge", x=10130, y=12801},
    {name="Fallas Lake", x=7253, y=8279},
    {name="Rosewood", x=8159, y=11661},
    {name="Valley Station", x=13447, y=5278},
    {name="Bright Valley Trailer Park", x=2733, y=6286},
    {name="Coalfield", x=3486, y=8193},
    {name="Dixie Trailer Park", x=11625, y=8830},
    {name="Scenic Grove Trailer Park", x=5381, y=6006},
}

function WR.hasPipeWrench(player)
    return not WR.option("RequirePipeWrench") or (player and player:getInventory():containsTypeRecurse("PipeWrench")) or false
end

function WR.interactionTool(target,command)
    if target and target.kind=="valve" then
        if not WR.requiredTool(command=="maintain" and "BlowTorch" or "PipeWrench") then return nil end return command=="maintain" and "BlowTorch" or "PipeWrench" end
    if command=="repairCentral" or command=="repairPanel" or command=="repairStation"
        or command=="maintain" or command=="maintainStation" then return WR.requiredTool("Screwdriver") and "Screwdriver" or nil end
end

function WR.maintenanceNotice(state)
 if not WR.option("MaintenanceEnabled") or not WR.option("MaintenanceWarnings") or not state.waterActive or not state.wasActivated then return nil end
 return getText("IGUI_WR_MaintenanceDue",math.max(0,math.ceil(state.remainingDays or 0)))
end
