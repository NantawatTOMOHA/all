require "ProjectALife/Compat/ALifeFeatureGate"

ProjectALife = ProjectALife or {}

if ProjectALife.InjuredData ~= nil then return ProjectALife.InjuredData end

local D = {
    row = "injured_rework",
    defaults = {
        Injured_BleedOutHours = { 2, 0.5, 48 },
        Injured_ComfortHours = { 0.5, 0, 6 },
        Injured_SidearmPercent = { 5, 0, 100 },
        Injured_SidearmTiles = { 4, 1, 10 },
        Injured_RewardItemPercent = { 45, 0, 100 },
        Injured_RewardTipPercent = { 30, 0, 100 },
        Injured_SearchItems = { 4, 1, 12 },
        Injured_AidTicks = { 180, 30, 600 },
        Injured_SplintTicks = { 140, 30, 600 },
    },
    dressings = {
        { item = "Base.AlcoholBandage", heal = 0.55 },
        { item = "Base.Bandage", heal = 0.45 },
        { item = "Base.AlcoholRippedSheets", heal = 0.42 },
        { item = "Base.RippedSheets", heal = 0.35 },
    },
    cleaners = { "Base.Disinfectant", "Base.AlcoholWipes" },
    cleanBonus = 0.1,
    splintBonus = 0.1,
    pills = { "Base.Pills", "Base.PillsBeta", "Base.PillsVitamins" },
    pillsHeal = 0.05,
    gapMs = 700,
    mercyDelayMs = 1200,
    acts = { aid = true, splint = true, pills = true, food = true, water = true, story = true, search = true,
        mercy = true, leave = true },
    stories = { zombie = "INJURED_STORY_ZOMBIE", firearm = "INJURED_STORY_GUNS", melee = "INJURED_STORY_MELEE",
        player = "INJURED_STORY_PLAYER", survivor = "INJURED_STORY_SURVIVOR", fire = "INJURED_STORY_FIRE",
        unknown = "INJURED_STORY_UNKNOWN" },
    events = { "INJURED_HELPME", "INJURED_YIELD", "INJURED_CURSE", "INJURED_DESPERATE", "INJURED_THANKS",
        "INJURED_COMFORT", "INJURED_ROBBED", "INJURED_MERCY_ASK", "INJURED_MERCY_SPIT", "INJURED_LEFT",
        "INJURED_REWARD", "INJURED_TIP", "INJURED_STORY_ZOMBIE", "INJURED_STORY_GUNS", "INJURED_STORY_MELEE",
        "INJURED_STORY_PLAYER", "INJURED_STORY_SURVIVOR", "INJURED_STORY_FIRE", "INJURED_STORY_UNKNOWN" },
    markerNames = { attacker = "Who hurt them", camp = "Their camp" },
    reasons = {
        too_far = "Get closer",
        no_kit = "You need a bandage or a clean rag",
        no_splint = "You need a splint",
        no_pills = "You have no painkillers",
        no_food = "You have no food on you",
        no_water = "You have no water on you",
        not_injured = "They are not down anymore",
        given = "You already gave them that",
        told = "They already told you",
        empty = "They have nothing on them",
        not_needed = "Nothing to splint",
        busy = "Give them a moment",
        off = "Not now",
        unavailable = "You can't reach them now",
    },
    results = {
        aid = "You stopped the bleeding",
        splint = "Leg splinted",
        pills = "They swallowed the pills",
        food = "They ate a little",
        water = "They drank a little",
        search = "You took {n} items",
        mercy = "It's over",
    },
}
ProjectALife.InjuredData = D

function D.number(key)
    local row = D.defaults[key]
    if row == nil then return nil end
    local gate = ProjectALife.FeatureGate
    if gate == nil or type(gate.number) ~= "function" then return row[1] end
    return gate.number(key, row[1], row[2], row[3])
end

function D.settings()
    return {
        bleedOutHours = D.number("Injured_BleedOutHours"),
        comfortHours = D.number("Injured_ComfortHours"),
        sidearmPercent = D.number("Injured_SidearmPercent"),
        sidearmTiles = D.number("Injured_SidearmTiles"),
        rewardItemPercent = D.number("Injured_RewardItemPercent"),
        rewardTipPercent = D.number("Injured_RewardTipPercent"),
        searchItems = D.number("Injured_SearchItems"),
        aidTicks = D.number("Injured_AidTicks"),
        splintTicks = D.number("Injured_SplintTicks"),
    }
end

function D.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(D.row) == true
end

function D.firstOf(inventory, list)
    if inventory == nil or type(inventory.getFirstTypeRecurse) ~= "function" then return nil end
    for _, row in ipairs(list) do
        local itemType = type(row) == "table" and row.item or row
        local item = inventory:getFirstTypeRecurse(itemType)
        if item ~= nil then return item, row end
    end
    return nil
end

function D.bleedLeft(sinceHours, nowHours, limitHours, extraHours)
    local since, now = tonumber(sinceHours), tonumber(nowHours)
    if since == nil or now == nil then return nil end
    return (tonumber(limitHours) or 0) + (tonumber(extraHours) or 0) - (now - since)
end

return D
