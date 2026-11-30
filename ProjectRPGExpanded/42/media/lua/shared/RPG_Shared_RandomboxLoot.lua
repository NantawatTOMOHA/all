-- RPG Skill Tree unified random-box rewards (B42.21).
-- The original published three-stage percentages were rounded:
-- Normal: 5 x 19011 vs 4943 chance to upgrade to Rare (total 99998)
-- Rare:   9 x 10571 vs 4863 chance to upgrade to Legendary (total 100002)
-- Legendary: 10 equally likely items (including Bone Collector's Earring).
-- Combine the old zombie drop source mix (2%, 0.1%, 0.01%) and the
-- two conditional box-upgrade stages; no intermediate box is spawned.
local Loot = {}
local NORMAL = {
    "RPGSkillTree.HydrationBackpack_Normal",
    "RPGSkillTree.Bag_ALICE_BeltSus_Normal",
    "RPGSkillTree.Gratia_Satchel_Normal",
    "RPGSkillTree.Necklace_of_Strength_Normal",
    "RPGSkillTree.Necklace_of_Memories_Normal",
    "RPGSkillTree.LuckyChoker_Normal",
    "RPGSkillTree.SkeletonKey_Normal",
}
local RARE = {
    "RPGSkillTree.HydrationBackpack_Rare",
    "RPGSkillTree.Bag_ALICE_BeltSus_Rare",
    "RPGSkillTree.Gratia_Satchel_Rare",
    "RPGSkillTree.Necklace_of_Strength_Rare",
    "RPGSkillTree.Necklace_of_Memories_Rare",
    "RPGSkillTree.Dew_Beaded_Ring_Rare",
    "RPGSkillTree.Forest_Earrings_Rare",
    "RPGSkillTree.Salvation_BraceletLeft_Rare",
    "RPGSkillTree.Moonlit_Earring_Rare",
    "RPGSkillTree.LuckyChoker_Rare",
}
local LEGENDARY = {
    "RPGSkillTree.HydrationBackpack_Legendary",
    "RPGSkillTree.Bag_ALICE_BeltSus_Legendary",
    "RPGSkillTree.Gratia_Satchel_Legendary",
    "RPGSkillTree.Necklace_of_Strength_Legendary",
    "RPGSkillTree.Necklace_of_Memories_Legendary",
    "RPGSkillTree.Dew_Beaded_Ring_Legendary",
    "RPGSkillTree.Forest_Earrings_Legendary",
    "RPGSkillTree.Salvation_BraceletLeft_Legendary",
    "RPGSkillTree.Moonlit_Earring_Legendary",
    "RPGSkillTree.BoneCollectors_Earing",
    "RPGSkillTree.LuckyChoker_Legendary",
}

-- Include BOTH paths from the old system:
--   (1) zombie -> Normal/Rare/Legendary box: 2% / 0.1% / 0.01%
--   (2) opening a Normal box can upgrade to Rare; Rare can upgrade to Legendary.
-- Weight the sources by their original per-kill probability (200:10:1),
-- then flatten the conditional box-upgrade odds into equipment rewards.
-- The published 19.011/4.943 and 10.571/4.863 percentages are rounded,
-- so normalize each conditional table to avoid losing probability mass.
local originalBoxWeight = 200 + 10 + 1
local sourceNormal = 200 / originalBoxWeight
local sourceRare = 10 / originalBoxWeight
local sourceLegendary = 1 / originalBoxWeight

-- The old 5/9/10 equipment distribution defines rarity totals. Adding a new
-- reward to each rarity must NOT change the overall tier probabilities.
local originalNormalCount, originalRareCount = 5, 9
local normalTotal = originalNormalCount * 19011 + 4943
local rareTotal = originalRareCount * 10571 + 4863
local normalEquipTotal = originalNormalCount * 19011 / normalTotal
local normalToRare = 4943 / normalTotal
local rareEquipTotal = originalRareCount * 10571 / rareTotal
local rareToLegendary = 4863 / rareTotal

-- For every unified box: choose the same final outcome distribution as a
-- RANDOM drop from the old three box tiers, including intermediate upgrades.
local reachedRare = sourceNormal * normalToRare + sourceRare
local reachedLegendary = reachedRare * rareToLegendary + sourceLegendary
local normalChance = sourceNormal * normalEquipTotal / #NORMAL
local rareChance = reachedRare * rareEquipTotal / #RARE
local legendaryChance = reachedLegendary / #LEGENDARY

Loot.POOL = {}
local function addAll(items, chance)
    for _, fullType in ipairs(items) do
        Loot.POOL[#Loot.POOL + 1] = { type = fullType, chance = chance }
    end
end
addAll(NORMAL, normalChance)
addAll(RARE, rareChance)
addAll(LEGENDARY, legendaryChance)

-- Mythic rewards (each exactly 0.03% per original random-box opening).
-- Keep the Elixir's previous rate; scale all non-mythic prizes proportionally.
Loot.MYTHIC_CHANCE = 0.0003  -- retained for compatibility with earlier WIP helpers
Loot.MYTHIC_TYPE = 'RPGSkillTree.MythicElixir'
Loot.FROST_BACKPACK_TYPE = 'RPGSkillTree.HydrationBackpack_Mythic'
Loot.FROST_BACKPACK_CHANCE = 0.0003
Loot.SCOUT_ARTIFACT_TYPE = 'RPGSkillTree.ScoutArtifact_Mythic'
Loot.SCOUT_ARTIFACT_CHANCE = 0.0003
local mythicTotal=Loot.MYTHIC_CHANCE+Loot.FROST_BACKPACK_CHANCE+Loot.SCOUT_ARTIFACT_CHANCE
local equipmentTotal=0
for _,entry in ipairs(Loot.POOL) do equipmentTotal=equipmentTotal+entry.chance end
for _,entry in ipairs(Loot.POOL) do
    entry.chance=entry.chance*(1-mythicTotal)/equipmentTotal
end
Loot.POOL[#Loot.POOL+1]={type=Loot.MYTHIC_TYPE,chance=Loot.MYTHIC_CHANCE}
Loot.POOL[#Loot.POOL+1]={type=Loot.FROST_BACKPACK_TYPE,chance=Loot.FROST_BACKPACK_CHANCE}
Loot.POOL[#Loot.POOL+1]={type=Loot.SCOUT_ARTIFACT_TYPE,chance=Loot.SCOUT_ARTIFACT_CHANCE}

-- Bone Collector's Earring has a legacy ID without a rarity suffix.
-- Keep one shared classification for server announcements and both client windows.
function Loot.getTier(fullType)
    if fullType == Loot.MYTHIC_TYPE or fullType == Loot.FROST_BACKPACK_TYPE or fullType==Loot.SCOUT_ARTIFACT_TYPE
       or (type(fullType)=="string" and string.find(fullType,"_Mythic",1,true)) then return "Mythic" end
    if fullType == "RPGSkillTree.BoneCollectors_Earing" then return "Legendary" end
    if type(fullType) ~= "string" then return "Normal" end
    if string.find(fullType, "_Legendary", 1, true) then return "Legendary" end
    if string.find(fullType, "_Rare", 1, true) then return "Rare" end
    return "Normal"
end

-- Used for the cinematic's visual candidates (never for the real reward roll).
function Loot.getPreviewItems()
    local result = {}
    for _, entry in ipairs(Loot.POOL) do result[#result + 1] = entry.type end
    return result
end

local function random01()
    if ZombRandFloat then return ZombRandFloat(0.0, 1.0) end
    if ZombRand then return ZombRand(100000000) / 100000000.0 end
    return math.random()
end

-- One roll in [0,1) always returns exactly one of the equipment items.
-- Optional fixed value is used by deterministic tests.
function Loot.roll(value)
    local r = tonumber(value)
    if r == nil then r = random01() end
    if r < 0 then r = 0 end
    if r >= 1 then r = 0.999999999999 end
    local cumulative = 0
    for _, entry in ipairs(Loot.POOL) do
        cumulative = cumulative + entry.chance
        if r < cumulative then return entry.type end
    end
    return Loot.POOL[#Loot.POOL].type
end

return Loot
