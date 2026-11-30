require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Wear = {
    settings = {
        brokenPercent = 40,
        nearMinPercent = 5,
        nearMaxPercent = 15,
        bloodMin = 0.4,
        bloodMax = 1.0,
        dirtMin = 0.3,
        dirtMax = 0.9,
    },
    encounter = "fullscale_raid",
    metrics = { bodies = 0, items = 0, broken = 0, near = 0 },
    adapters = {},
}
ProjectALife.RaidWear = Wear

function Wear.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("juggfix_raidwear") == true
end

function Wear.roll(span)
    span = math.max(1, math.floor(tonumber(span) or 1))
    if type(Wear.adapters.roll) == "function" then return Wear.adapters.roll(span) end
    if type(ZombRand) == "function" then return ZombRand(span) end
    return 0
end

function Wear.target(actor, shell)
    local memory = type(actor) == "table" and actor.memory or nil
    if type(memory) == "table" and (memory.encounter == Wear.encounter or memory.juggernaut == true) then return true end
    if shell == nil or type(shell.hasModData) ~= "function" or shell:hasModData() ~= true then return false end
    local data = shell:getModData()
    return type(data) == "table" and data.ProjectALifeJuggernaut == true
end

function Wear.isClothing(item)
    if item == nil then return false end
    if type(Wear.adapters.isClothing) == "function" then return Wear.adapters.isClothing(item) == true end
    return type(instanceof) == "function" and instanceof(item, "Clothing") == true
end

function Wear.conditionFor(maximum, brokenRoll, nearRoll)
    local s = Wear.settings
    maximum = math.max(1, math.floor(tonumber(maximum) or 1))
    if (tonumber(brokenRoll) or Wear.roll(100)) < (tonumber(s.brokenPercent) or 40) then return 0 end
    local low = math.max(0, tonumber(s.nearMinPercent) or 5)
    local high = math.max(low, tonumber(s.nearMaxPercent) or low)
    local percent = low + (tonumber(nearRoll) or Wear.roll(math.floor(high - low) + 1))
    return math.max(1, math.min(maximum, math.floor(maximum * math.min(high, percent) / 100 + 0.5)))
end

function Wear.span(low, high)
    low, high = tonumber(low) or 0, tonumber(high) or 0
    if high <= low then return low end
    return low + Wear.roll(math.floor((high - low) * 100) + 1) / 100
end

function Wear.engineScale()
    local lab = ProjectALife.Experiments
    if lab ~= nil and type(lab.enabled) == "function" and lab.enabled("audloot_dirt_scale") == true then return 100 end
    return 1
end

function Wear.wearItem(item)
    if not Wear.isClothing(item) or type(item.setCondition) ~= "function" or type(item.getConditionMax) ~= "function" then
        return false
    end
    if type(item.getModData) == "function" then
        local data = item:getModData()
        if type(data) == "table" then
            if data.ProjectALifeRaidWorn == true then return false end
            data.ProjectALifeRaidWorn = true
        end
    end
    local target = Wear.conditionFor(item:getConditionMax())
    item:setCondition(target)
    local scale = Wear.engineScale()
    if type(item.setBloodLevel) == "function" then item:setBloodLevel(Wear.span(Wear.settings.bloodMin, Wear.settings.bloodMax) * scale) end
    if type(item.setDirtiness) == "function" then item:setDirtiness(Wear.span(Wear.settings.dirtMin, Wear.settings.dirtMax) * scale) end
    Wear.metrics.items = Wear.metrics.items + 1
    if target <= 0 then Wear.metrics.broken = Wear.metrics.broken + 1 else Wear.metrics.near = Wear.metrics.near + 1 end
    return true
end

function Wear.eachIn(list, callback)
    if list == nil or type(list.size) ~= "function" or type(list.get) ~= "function" then return end
    local snapshot, total = {}, list:size()
    for index = 0, total - 1 do
        local entry = list:get(index)
        if entry ~= nil and type(entry.getItem) == "function" and type(entry.getFullType) ~= "function" then
            entry = entry:getItem()
        end
        snapshot[#snapshot + 1] = entry
    end
    for index = 1, #snapshot do callback(snapshot[index]) end
end

function Wear.apply(shell, actor)
    if not Wear.on() or shell == nil or not Wear.target(actor, shell) then return 0 end
    local count, seen = 0, {}
    local function visit(item)
        if item ~= nil and seen[item] ~= true then
            seen[item] = true
            local ok, worn = pcall(Wear.wearItem, item)
            if ok and worn then count = count + 1 end
        end
    end
    if type(shell.getWornItems) == "function" then Wear.eachIn(shell:getWornItems(), visit) end
    if type(shell.getInventory) == "function" then
        local inventory = shell:getInventory()
        if inventory ~= nil and type(inventory.getItems) == "function" then Wear.eachIn(inventory:getItems(), visit) end
    end
    if count > 0 then Wear.metrics.bodies = Wear.metrics.bodies + 1 end
    return count
end

return Wear
