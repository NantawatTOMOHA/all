-- RPGSkillTree Build 42.21: natural zombie RPG gear guard.
-- Item script ClothingItem IDs intentionally remain vanilla so existing players,
-- saves, meshes, and randombox equipment retain their original visuals.
-- Vanilla zombie outfits use the very same ClothingItem assets; during
-- visual->inventory conversion a collided script mapping may select an RPG item.
-- Resolve those outfit visuals to matching Base script items on normal zombies,
-- before corpse loot is built. Box-awarded player inventory is never touched.
-- Runs in shared to cover SP; MP clients skip and server remains authoritative.

local RPG_ITEMS = {
    ["RPGSkillTree.LuckyChoker_Normal"] = "Necklace_Choker",
    ["RPGSkillTree.LuckyChoker_Rare"] = "Necklace_Choker_Diamond",
    ["RPGSkillTree.LuckyChoker_Legendary"] = "Necklace_Choker_Amber",
    ["RPGSkillTree.ScoutArtifact_Mythic"] = "Necklace_GoldRuby",
    ["RPGSkillTree.Necklace_of_Memories_Normal"] = "Necklace_Crucifix",
    ["RPGSkillTree.Necklace_of_Memories_Rare"] = "Necklace_SilverDiamond",
    ["RPGSkillTree.Necklace_of_Memories_Legendary"] = "Necklace_GoldRuby",
    ["RPGSkillTree.Necklace_of_Strength_Normal"] = "NecklaceLong_Amber",
    ["RPGSkillTree.Necklace_of_Strength_Rare"] = "NecklaceLong_SilverDiamond",
    ["RPGSkillTree.Necklace_of_Strength_Legendary"] = "NecklaceLong_GoldDiamond",
    ["RPGSkillTree.Forest_Earrings_Rare"] = "Earring_LoopLrg_Silver_Both",
    ["RPGSkillTree.Forest_Earrings_Legendary"] = "Earring_LoopLrg_Gold_Both",
    ["RPGSkillTree.Dew_Beaded_Ring_Rare"] = "NoseRing_Silver",
    ["RPGSkillTree.Dew_Beaded_Ring_Legendary"] = "NoseRing_Gold",
    ["RPGSkillTree.HydrationBackpack_Normal"] = "Bag_HydrationBackpack",
    ["RPGSkillTree.HydrationBackpack_Rare"] = "Bag_HydrationBackpack",
    ["RPGSkillTree.HydrationBackpack_Legendary"] = "Bag_HydrationBackpack_Camo",
    ["RPGSkillTree.HydrationBackpack_Mythic"] = "Bag_HydrationBackpack",
    ["RPGSkillTree.Bag_ALICE_BeltSus_Normal"] = "Bag_ALICE_BeltSus_Green",
    ["RPGSkillTree.Bag_ALICE_BeltSus_Rare"] = "Bag_ALICE_BeltSus",
    ["RPGSkillTree.Bag_ALICE_BeltSus_Legendary"] = "Bag_ALICE_BeltSus_Camo",
    ["RPGSkillTree.Gratia_Satchel_Normal"] = "Bag_Satchel_Military",
    ["RPGSkillTree.Gratia_Satchel_Rare"] = "Bag_Satchel_Mail",
    ["RPGSkillTree.Gratia_Satchel_Legendary"] = "Bag_Satchel_Fishing",
    ["RPGSkillTree.Moonlit_Earring_Rare"] = "Earring_LoopSmall_Silver_Top",
    ["RPGSkillTree.Moonlit_Earring_Legendary"] = "Earring_LoopSmall_Gold_Top",
    ["RPGSkillTree.Salvation_BraceletRight_Rare"] = "Bracelet_BangleRightSilver",
    ["RPGSkillTree.Salvation_BraceletLeft_Rare"] = "Bracelet_BangleLeftSilver",
    ["RPGSkillTree.Salvation_BraceletRight_Legendary"] = "Bracelet_BangleRightGold",
    ["RPGSkillTree.Salvation_BraceletLeft_Legendary"] = "Bracelet_BangleLeftGold",
    ["RPGSkillTree.BoneCollectors_Earing"] = "Earring_BoarTusk",
}
local watchedVisuals = {}
for _, visualName in pairs(RPG_ITEMS) do watchedVisuals[visualName] = true end

local baseByVisual = nil
local printedWarning = false
local function baseMapping()
    if baseByVisual then return baseByVisual end
    local found = {}
    local mgr = ScriptManager and ScriptManager.instance
    local all = mgr and mgr.getAllItems and mgr:getAllItems() or nil
    if not all then return nil end -- retry if called before scripts finished loading
    for i = 0, all:size() - 1 do
        local script = all:get(i)
        if script and script.getFullName and script.getClothingItem then
            local fullName = script:getFullName()
            local visual = script:getClothingItem()
            if fullName and string.sub(fullName, 1, 5) == "Base." and
               visual and watchedVisuals[tostring(visual)] then
                found[tostring(visual)] = tostring(fullName)
            end
        end
    end
    baseByVisual = found
    return found
end

local function skipZombie(zombie)
    if not zombie then return true end
    -- Preserve items from a deceased player who later reanimates as a zombie.
    if zombie.isReanimatedPlayer and zombie:isReanimatedPlayer() then return true end
    -- Survivor PDA 1.0.3: an NPC mod's people (Project A-Life, Bandits) keep their clothes and the items they carry
    if require('PRPGE_NPCs').IsNPC(zombie) then return true end
    return false
end

local function replaceOutfitVisuals(zombie)
    if not zombie.getItemVisuals then return end
    local visuals = zombie:getItemVisuals()
    if not visuals or not visuals.size or not visuals.get then return end
    local aliases = baseMapping()
    if not aliases then return end
    for i = visuals:size() - 1, 0, -1 do
        local visual = visuals:get(i)
        if visual then
            local itemType = visual.getItemType and visual:getItemType() or nil
            local visualName = visual.getClothingItemName and visual:getClothingItemName() or nil
            local watched = RPG_ITEMS[tostring(itemType)] or
                            (visualName and watchedVisuals[tostring(visualName)])
            if watched then
                local originalVisual = RPG_ITEMS[tostring(itemType)] or tostring(visualName)
                local baseItem = aliases[originalVisual]
                if baseItem and visual.setItemType then
                    -- Same vanilla visual/model, only the drop item type changes.
                    visual:setItemType(baseItem)
                else
                    -- No safe matching vanilla item: do not allow an RPG box
                    -- reward to materialize as a zombie outfit drop.
                    visuals:remove(i)
                    if not printedWarning then
                        print("[RPG LootGuard] Missing vanilla visual mapping for " .. tostring(originalVisual))
                        printedWarning = true
                    end
                end
            end
        end
    end
end

local function purgeSpawnedInventory(zombie)
    -- Only NPC-zombie inventory, never a player's inventory or corpse.
    if not zombie.getInventory then return end
    local inv = zombie:getInventory()
    if not inv or not inv.getItems then return end
    local invItems = inv:getItems()
    if not invItems then return end
    for i = invItems:size() - 1, 0, -1 do
        local item = invItems:get(i)
        local full = item and item.getFullType and item:getFullType() or nil
        if full and RPG_ITEMS[tostring(full)] then
            local worn = zombie.getWornItems and zombie:getWornItems() or nil
            if worn and worn.remove then worn:remove(item) end
            if inv.Remove then inv:Remove(item) end
        end
    end
end

local function sanitizeZombie(zombie)
    if skipZombie(zombie) then return end
    -- Prevent clothing visual -> RPG fullType conversion when zombie dies.
    replaceOutfitVisuals(zombie)
    purgeSpawnedInventory(zombie)
end

-- OnZombieCreate runs for new spawns, OnZombieDead is a last-chance safeguard.
-- The process is idempotent so either hook may safely run more than once.
local mpClient = (type(isClient) == "function" and isClient()) or false
if not mpClient then
    if Events and Events.OnZombieCreate then Events.OnZombieCreate.Add(sanitizeZombie) end
    if Events and Events.OnZombieDead then Events.OnZombieDead.Add(sanitizeZombie) end
    print("[RPG LootGuard] RPG zombie clothing drop protection enabled")
end
