ProjectALife = ProjectALife or {}

local Data = {
    delayMs = 400,
    maxWidth = 320,
    growPx = 22,
    sideReachPx = 170,
    keyPrefix = "IGUI_ALifeHint_",
}
ProjectALife.CreatorHintData = Data

Data.controls = {
    { "statEntries.healthHP", "healthHP", grow = true, kind = "hp" },
    { "statEntries.strength", "strength", grow = true },
    { "statEntries.endurance", "endurance", grow = true },
    { "statEntries.awareness", "awareness", grow = true },
    { "statEntries.aiming", "aiming", grow = true },
    { "statEntries.aimPlayerPercent", "aimPlayerPercent", grow = true },
    { "statEntries.aimZombiePercent", "aimZombiePercent", grow = true },
    { "damageOutput", "damageOutput", side = true },
    { "damageReduction", "damageReduction", side = true },
    { "dropWeaponChance", "dropWeaponChance", grow = true },
    { "dropArmorChance", "dropArmorChance", grow = true },
    { "dropWeaponCondition", "dropWeaponCondition", grow = true },
    { "armorCondition", "armorCondition", grow = true },
    { "supportPolicy", "supportPolicy", grow = true },
    { "supportType", "supportType", grow = true },
    { "supportHeli", "supportHeli", grow = true },
    { "profileName", "profileName", side = true },
    { "profileGender", "profileGender", side = true },
    { "profileNameMode", "profileNameMode", side = true },
    { "profileFixedName", "profileFixedName" },
    { "profileRole", "profileRole", grow = true },
    { "profileNpcClass", "profileNpcClass", grow = true },
    { "profileSpawnWeight", "profileSpawnWeight", grow = true },
    { "profileTags", "profileTags", side = true },
    { "profileNotes", "profileNotes", side = true },
    { "profileBehaviorProfile", "profileBehaviorProfile", side = true },
    { "profilePrimaryBehavior", "profilePrimaryBehavior", side = true },
    { "profileCombatReady", "profileCombatReady", side = true },
    { "profileVoice", "profileVoice", side = true },
    { "profileVoiceEvent", "profileVoiceEvent", side = true },
    { "infiniteAmmo", "infiniteAmmo" },
    { "dropAmmo", "dropAmmo" },
    { "primaryMagazines", "primaryMagazines", side = true },
    { "secondaryMagazines", "secondaryMagazines", side = true },
    { "magazineDropChance", "magazineDropChance", side = true },
    { "factionEnabled", "factionEnabled" },
    { "factionVisitorOnly", "factionVisitorOnly" },
    { "factionPlayerRelation", "factionPlayerRelation", side = true },
    { "factionChance", "factionChance", side = true },
    { "factionDayStart", "factionDays", side = true },
    { "factionDayEnd", "factionDays" },
    { "factionHours", "factionHours", side = true },
    { "factionPartyMode", "factionPartyMode" },
    { "factionLoneWeight", "factionPartyWeight", side = true },
    { "factionPartyGroupWeight", "factionPartyWeight", side = true },
    { "factionAllTowns", "factionAllTowns" },
}

Data.hp = {
    fallbackStandard = 50,
    bands = {
        { id = "veryLight", max = 0.70, role = "textDim" },
        { id = "light", max = 0.95, role = "textDim" },
        { id = "standard", max = 1.15, role = "text" },
        { id = "tough", max = 1.60, role = "accent" },
        { id = "tank", max = 2.80, role = "important" },
        { id = "boss", max = nil, role = "important" },
    },
    hitClasses = { "rifle", "pistol" },
    fallbackShots = { rifle = 3.5, pistol = 4.5 },
    fallbackTaken = 1.3,
    toughness = { per = 6, min = 0.5, max = 3 },
    ratingCap = { 1, 20 },
    fallbackCompanion = 2.5,
}

function Data.key(id)
    return Data.keyPrefix .. id
end

function Data.tierKey(id)
    return Data.keyPrefix .. "tier_" .. id
end

function Data.lineKey(id)
    return Data.keyPrefix .. "tierLine_" .. id
end

return Data
