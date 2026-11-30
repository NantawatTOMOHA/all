require "ProjectALife/Compat/ALifeCompatRegistry"
ProjectALife = ProjectALife or {}

local Registry = ProjectALife.CompatRegistry
if ProjectALife.RVInteriorAdapter ~= nil then return ProjectALife.RVInteriorAdapter end
local Adapter = { installed = false, modId = "PROJECTRVInterior42", file = "alife_excluded_regions.txt",
    region = { id = "rv_interior", x1 = 22272, y1 = 11776, x2 = 25087, y2 = 12799 }, extra = {} }
Adapter.regions = { Adapter.region }
ProjectALife.RVInteriorAdapter = Adapter

function Adapter.inside(x, y)
    if x == nil or y == nil then return false end
    for index = 1, #Adapter.regions do
        local r = Adapter.regions[index]
        if x >= r.x1 and x < r.x2 + 1 and y >= r.y1 and y < r.y2 + 1 then return true end
    end
    return false
end

function Adapter.parse(line, index)
    local a, b, c, d = string.match(tostring(line), "^%s*(%-?%d+)[%s,;]+(%-?%d+)[%s,;]+(%-?%d+)[%s,;]+(%-?%d+)")
    if a == nil then return nil end
    local x1, y1, x2, y2 = tonumber(a), tonumber(b), tonumber(c), tonumber(d)
    if x1 > x2 then x1, x2 = x2, x1 end
    if y1 > y2 then y1, y2 = y2, y1 end
    return { id = "excluded_" .. tostring(index), x1 = x1, y1 = y1, x2 = x2, y2 = y2 }
end

function Adapter.readExtra()
    local list = {}
    local experiments = ProjectALife.Experiments
    if experiments == nil or experiments.enabled("compat_rv_regions") ~= true or type(getFileReader) ~= "function" then return list end
    local ok, reader = pcall(getFileReader, Adapter.file, false)
    if not ok or reader == nil then return list end
    while #list < 32 do
        local readOk, line = pcall(reader.readLine, reader)
        if not readOk or line == nil then break end
        local region = Adapter.parse(line, #list + 1)
        if region ~= nil then list[#list + 1] = region end
    end
    pcall(reader.close, reader)
    return list
end

function Adapter.anchor(player)
    local x, y = Registry.ask(player, "getX"), Registry.ask(player, "getY")
    if not Adapter.inside(x, y) then return nil end
    local playerData = Registry.ask(player, "getModData")
    local id = type(playerData) == "table" and playerData.projectRV_playerId or nil
    if id == nil or type(ModData) ~= "table" or type(ModData.exists) ~= "function"
            or type(ModData.get) ~= "function" then return nil end
    local exists, present = pcall(ModData.exists, "modPROJECTRVInterior")
    if not exists or not present then return nil end
    local ok, data = pcall(ModData.get, "modPROJECTRVInterior")
    if not ok or type(data) ~= "table" then return nil end
    local entry = type(data.Players) == "table" and data.Players[id] or nil
    local parked = type(entry) == "table" and entry.VehicleId and type(data.Vehicles) == "table"
        and data.Vehicles[entry.VehicleId] or nil
    if type(parked) ~= "table" or tonumber(parked.x) == nil or tonumber(parked.y) == nil then return nil end
    return { x = tonumber(parked.x), y = tonumber(parked.y), z = tonumber(parked.z) or 0 }
end

function Adapter.active()
    local compat = ProjectALife.ModCompat
    return compat ~= nil and type(compat.isActive) == "function" and compat.isActive(Adapter.modId)
end

function Adapter.detect()
    local policy, locator = ProjectALife.SpawnPolicy, ProjectALife.PlayerLocator
    return type(policy) == "table" and type(policy.excludedRegions) == "table"
        and type(locator) == "table" and type(locator.anchors) == "table"
end

function Adapter.install()
    if Adapter.installed then return true end
    if not Adapter.active() or not Adapter.detect() then return false end
    local policy, locator = ProjectALife.SpawnPolicy, ProjectALife.PlayerLocator
    Adapter.policy, Adapter.locator = policy, locator
    table.insert(policy.excludedRegions, Adapter.region)
    Adapter.extra = Adapter.readExtra()
    for _, region in ipairs(Adapter.extra) do
        table.insert(policy.excludedRegions, region)
        Adapter.regions[#Adapter.regions + 1] = region
    end
    table.insert(locator.anchors, Adapter.anchor)
    Adapter.installed = true
    return true
end

function Adapter.undo()
    local rows = { { Adapter.policy, "excludedRegions", Adapter.region }, { Adapter.locator, "anchors", Adapter.anchor } }
    for _, region in ipairs(Adapter.extra) do rows[#rows + 1] = { Adapter.policy, "excludedRegions", region } end
    for _, row in ipairs(rows) do
        local list = row[1] and row[1][row[2]]
        for index = #(list or {}), 1, -1 do if list[index] == row[3] then table.remove(list, index) end end
    end
    Adapter.extra = {}
    Adapter.regions = { Adapter.region }
    Adapter.installed = false
end

Registry.register({ id = "RVInterior", mods = { "PROJECTRVInterior42" }, phase = "server",
    detect = Adapter.detect, apply = Adapter.install, undo = Adapter.undo })

return Adapter
