require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Phones/ALifePhones"

ProjectALife = ProjectALife or {}

if ProjectALife.PhonesLoot ~= nil then return ProjectALife.PhonesLoot end

local Loot = { metrics = { rolled = 0, given = 0, refused = 0, failed = 0 } }
ProjectALife.PhonesLoot = Loot

-- a plain zombie body may carry one Cell Phone; the gender of the body picks the name list
function Loot.onDead(zombie)
    local phones = ProjectALife.Phones
    if phones == nil or zombie == nil then return false end
    if type(isClient) == "function" and isClient() then return false end
    Loot.metrics.rolled = Loot.metrics.rolled + 1
    if not phones.lootRoll() then return false end
    if not phones.mayCarry(zombie) then
        Loot.metrics.refused = Loot.metrics.refused + 1
        return false
    end
    if type(zombie.getInventory) ~= "function" then return false end
    local inventory = zombie:getInventory()
    local item = inventory ~= nil and inventory:AddItem(ProjectALife.PhonesData.item) or nil
    if item == nil then
        Loot.metrics.failed = Loot.metrics.failed + 1
        return false
    end
    phones.attach(item, phones.newState(phones.isFemale(zombie), false))
    if type(item.syncItemFields) == "function" then item:syncItemFields() end
    Loot.metrics.given = Loot.metrics.given + 1
    return true
end

if type(Events) == "table" and Events.OnZombieDead ~= nil then
    ProjectALife.Handlers.add("OnZombieDead", "ALifePhonesLoot", Loot.onDead)
end

return Loot
