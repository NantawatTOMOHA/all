-- Corpse service: bodies placed already dead (no zombie, no death to witness),
-- dressed from A-Life's own profile plan. Used by war dead.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local C = {}
J.CorpseService = C

-- A plain corpse placed already dead: no zombie, no death to witness.
function C.plain(square, blood)
    local body
    local ok = pcall(function() body = createRandomDeadBody(square, blood or 6) end)
    if ok and body == nil then pcall(function() body = square:getDeadBody() end) end
    return ok, body
end

-- One NPC profile of factionId from A-Life's catalog.
function C.profileFor(factionId)
    local catalog = ProjectALife and ProjectALife.Catalog
    if catalog == nil or factionId == nil then return nil end
    local choices = {}
    pcall(function()
        for id, profile in pairs((catalog.current and catalog.current.npcs) or {}) do
            local general = profile.general or {}
            if general.faction == factionId then choices[#choices + 1] = id end
        end
    end)
    if #choices == 0 then return nil end
    table.sort(choices)
    return choices[ZombRand(#choices) + 1]
end

-- Dress a corpse from a profile plan (the same plan A-Life uses
-- for living NPCs), put a weapon in its hand and a little haul in its bag.
-- profileId: dress as that exact NPC profile (e.g. the member who died); default: any of the faction's.
function C.dress(body, factionId, seed, profileId)
    local hydrator = ProjectALife and ProjectALife.ProfileHydrator
    profileId = profileId or C.profileFor(factionId)
    if body == nil or hydrator == nil or profileId == nil then return false, "no_profile" end
    local ok, plan = pcall(hydrator.plan, { uid = seed, profileId = profileId, factionId = factionId,
        memory = { identitySeed = seed } })
    if not ok or type(plan) ~= "table" then return false, "no_plan" end
    local wearing = {}
    local dressed = pcall(function()
        -- A corpse saves worn items as references into its container, so worn
        -- clothes must also be in the container; drop the random outfit from both.
        local worn, bag = body:getWornItems(), body:getContainer()
        for i = worn:size() - 1, 0, -1 do
            local old = worn:get(i)
            local item = old and old:getItem()
            if item ~= nil then pcall(function() bag:Remove(item) end) end
        end
        worn:clear()
        for _, entry in ipairs(plan.clothing or {}) do
            local item = instanceItem(entry.itemType)
            if item ~= nil then
                pcall(hydrator.prepareClothing, item, entry, seed)
                local location = item:getBodyLocation()
                if location ~= nil and location ~= "" then
                    bag:AddItem(item)
                    worn:setItem(location, item)
                    wearing[#wearing + 1] = tostring(entry.itemType)
                end
            end
        end
        body:setWornItems(worn)
        local weapon = plan.weapons and (plan.weapons.primary or plan.weapons.melee)
        if weapon ~= nil and weapon ~= "Base.BareHands" then
            local item = instanceItem(weapon)
            if item ~= nil then body:setPrimaryHandItem(item) end
        end
        for _, haul in ipairs({ "Base.TinnedBeans", "Base.WaterBottle", "Base.Bandage" }) do
            if ZombRand(2) == 0 then bag:AddItem(haul) end
        end
    end)
    if not dressed then return false, "dress_failed" end
    J.call(body, "resetModel")
    J.call(body, "invalidateCorpse")
    return true, table.concat(wearing, ", ")
end

return C
