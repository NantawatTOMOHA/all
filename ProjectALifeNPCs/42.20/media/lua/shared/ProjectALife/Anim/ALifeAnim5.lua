require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Shells/ALifeAIFence"

ProjectALife = ProjectALife or {}

local Animations = ProjectALife.Animations
local Experiments = ProjectALife.Experiments

local Anim5 = {
    settings = { baitEvery = 3, pillsEvery = 3, baitMs = 5200 },
    catches = setmetatable({}, { __mode = "k" }),
    heals = setmetatable({}, { __mode = "k" }),
    lookCache = {},
    labOwned = {},
    rootedOwned = {},
    metrics = { pills = 0, bait = 0 },
}
ProjectALife.Anim5 = Anim5

Anim5.presetRows = {
    { id = "take_pills", bumpType = "ALifeTakePills", hidden = true, idle = true, handsFree = true,
        timeoutMs = 3800, prop = "Base.Pills", hand = "primary" },
    { id = "light_fire", bumpType = "ALifeLightFire", hidden = true, looped = true, idle = true, handsFree = true,
        timeoutMs = 12000 },
    { id = "fill_pot", bumpType = "ALifeFillPot", hidden = true, looped = true, idle = true, handsFree = true,
        timeoutMs = 12000, prop = "Base.Pot", hand = "primary" },
    { id = "craft_tie", bumpType = "ALifeCraftTie", hidden = true, looped = true, idle = true, handsFree = true,
        timeoutMs = 12000, prop = "Base.Rope", hand = "primary" },
    { id = "saw_small", bumpType = "ALifeSawSmall", hidden = true, looped = true, idle = true, handsFree = true,
        timeoutMs = 12000, prop = "Base.Saw", hand = "primary" },
    { id = "hammer_low", bumpType = "ALifeHammerLow", hidden = true, looped = true, idle = true, handsFree = true,
        timeoutMs = 12000, prop = "Base.Hammer", hand = "primary" },
    { id = "fish_bait", bumpType = "ALifeFishingBait", hidden = true, held = true, idle = true, handsFree = true,
        timeoutMs = 5200, prop = "Base.FishingRod", hand = "both" },
}

for index = 1, #Anim5.presetRows do
    local row = Anim5.presetRows[index]
    if Animations.presetOf(row.id) == nil then Animations.registerPreset(row) end
end
local baitPreset = Animations.presetOf("fish_bait")
if baitPreset ~= nil then baitPreset.fishing = true end

Anim5.rowOf = {
    take_pills = "anim5_pills", fish_bait = "anim5_fish_bait", light_fire = "anim5_camp_looks",
    fill_pot = "anim5_camp_looks", craft_tie = "anim5_camp_looks", saw_small = "anim5_camp_looks",
    hammer_low = "anim5_camp_looks",
}

Anim5.farmBase = { bumpType = "ALifeFarmTend" }
Anim5.variantRows = { eat = "anim5_eat_variants", drink = "anim5_eat_variants", farm_tend = "anim5_dig" }
Anim5.variants = {
    eat = {
        { bumpType = "ALifeEatCan", prop = "Base.TinnedBeans" },
        { bumpType = "ALifeEatBowl", prop = "Base.Bowl" },
        { bumpType = "ALifeEatPlate", prop = "Base.Plate" },
        { bumpType = "ALifeEatPizza", prop = "Base.Pizza" },
    },
    drink = {
        { bumpType = "ALifeDrinkPop", prop = "Base.Pop" },
        { bumpType = "ALifeDrinkBowl", prop = "Base.Bowl" },
    },
    farm_tend = {
        { bumpType = "ALifeDigShovel", prop = "Base.Shovel", hand = "both" },
    },
}

Anim5.chores = {
    firewood = { "light_fire" },
    water = { "fill_pot" },
    crate = { "craft_tie", "saw_small", "hammer_low" },
}

Anim5.labActions = {
    reload_shotgun = "reload", reload_shotgun_loop = "reload_loop", rack_shotgun = "rack", cycle_shotgun_aim = "rack",
    bite_react_firearm = "hurt", pain_head = "hurt",
    draw_holster_reach = "draw_reach", draw_belt_right_reach = "draw_reach", draw_belt_left_reach = "draw_reach",
    draw_holster = "draw", draw_belt_right = "draw", draw_belt_left = "draw",
}

function Anim5.has(list, entry)
    for index = 1, #list do
        if list[index] == entry then return true end
    end
    return false
end

function Anim5.syncVariants()
    for id, extra in pairs(Anim5.variants) do
        local preset = Animations.presetOf(id)
        if preset ~= nil then
            local on = Experiments.enabled(Anim5.variantRows[id])
            if id == "farm_tend" then
                if on and preset.variants == nil then
                    local list = { Anim5.farmBase }
                    for index = 1, #extra do list[#list + 1] = extra[index] end
                    preset.variants = list
                elseif not on and preset.variants ~= nil and preset.variants[1] == Anim5.farmBase then
                    preset.variants = nil
                end
            elseif type(preset.variants) == "table" then
                local list = preset.variants
                for index = #list, 1, -1 do
                    if not on and Anim5.has(extra, list[index]) then table.remove(list, index) end
                end
                if on then
                    for index = 1, #extra do
                        if not Anim5.has(list, extra[index]) then list[#list + 1] = extra[index] end
                    end
                end
            end
        end
    end
end

function Anim5.syncLab()
    local lab = ProjectALife.AnimationLab
    if lab == nil or type(lab.actions) ~= "table" then return end
    local on = Experiments.enabled("anim5_lab_actions")
    for id, action in pairs(Anim5.labActions) do
        if on then
            if lab.actions[id] == nil then
                lab.actions[id] = action
                Anim5.labOwned[id] = true
            end
        elseif Anim5.labOwned[id] == true then
            lab.actions[id] = nil
            Anim5.labOwned[id] = nil
        end
    end
end

function Anim5.syncRooted()
    local fence = ProjectALife.AIFence
    local rooted = fence ~= nil and type(fence.crowd) == "table" and fence.crowd.rootedPoses or nil
    if type(rooted) ~= "table" then return end
    for id, row in pairs(Anim5.rowOf) do
        if Experiments.enabled(row) then
            if rooted[id] ~= true then
                rooted[id] = true
                Anim5.rootedOwned[id] = true
            end
        elseif Anim5.rootedOwned[id] == true then
            rooted[id] = nil
            Anim5.rootedOwned[id] = nil
        end
    end
end

function Anim5.sync()
    Anim5.syncVariants()
    Anim5.syncLab()
    Anim5.syncRooted()
end

function Anim5.looks(kind, base)
    if type(base) ~= "table" or not Experiments.enabled("anim5_camp_looks") then return base end
    local extra = Anim5.chores[kind]
    if extra == nil then return base end
    local cached = Anim5.lookCache[kind]
    if cached ~= nil and cached.base == base then return cached.list end
    local list = {}
    for index = 1, #base do list[#list + 1] = base[index] end
    for index = 1, #extra do
        if Animations.supports(extra[index]) then list[#list + 1] = extra[index] end
    end
    Anim5.lookCache[kind] = { base = base, list = list }
    return list
end

function Anim5.baitNext(shell)
    if shell == nil or not Experiments.enabled("anim5_fish_bait") or not Animations.supports("fish_bait") then return false end
    local count = (Anim5.catches[shell] or 0) + 1
    Anim5.catches[shell] = count
    if count % Anim5.settings.baitEvery ~= 0 then return false end
    Anim5.metrics.bait = Anim5.metrics.bait + 1
    return true
end

function Anim5.hasPills(shell)
    if type(shell.getInventory) ~= "function" then return false end
    local ok, found = pcall(function()
        local inventory = shell:getInventory()
        return inventory ~= nil and inventory:getFirstTypeRecurse("Base.Pills") ~= nil
    end)
    return ok and found == true
end

function Anim5.healPose(data, shell, base)
    if shell == nil or type(data) ~= "table" or not Experiments.enabled("anim5_pills") then return base end
    if not Animations.supports("take_pills") or not Anim5.hasPills(shell) then return base end
    local count = (Anim5.heals[shell] or 0) + 1
    Anim5.heals[shell] = count
    if count % Anim5.settings.pillsEvery ~= 0 then return base end
    Anim5.metrics.pills = Anim5.metrics.pills + 1
    return "take_pills"
end

function Anim5.qaLine()
    local m = Anim5.metrics
    return " anim5=pills:" .. m.pills .. "/bait:" .. m.bait
end

function Anim5.reset()
    Anim5.catches = setmetatable({}, { __mode = "k" })
    Anim5.heals = setmetatable({}, { __mode = "k" })
    Anim5.lookCache = {}
    Anim5.metrics = { pills = 0, bait = 0 }
end

Anim5.sync()

return Anim5
