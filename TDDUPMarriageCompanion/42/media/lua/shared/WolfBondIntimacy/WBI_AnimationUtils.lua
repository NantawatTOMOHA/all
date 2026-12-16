
require "WolfBondIntimacy/WBI_Config"

local function adultAddonActive()
    if not getActivatedMods then return false end
    local ok, mods = pcall(getActivatedMods)
    if not ok or not mods then return false end
    if mods.contains then
        local okContains, yes = pcall(function() return mods:contains("TDDUPAdultContent") end)
        if okContains then return yes == true end
    end
    return false
end

if adultAddonActive() then
    pcall(require, "WolfBondIntimacy/WBI_Animations")
end

WolfBondIntimacy.AnimationData = WolfBondIntimacy.AnimationData or {}
WolfBondIntimacy.AnimationById = WolfBondIntimacy.AnimationById or {}
WolfBondIntimacy.AnimationUtils = WolfBondIntimacy.AnimationUtils or {}
local Utils = WolfBondIntimacy.AnimationUtils

local function hasTag(tags, tag)
    if not tags then return false end
    for i = 1, #tags do
        if tostring(tags[i]) == tostring(tag) then return true end
    end
    return false
end

function Utils.hasTag(animation, tag)
    return hasTag(animation and animation.tags or nil, tag)
end
Utils.HasTag = Utils.hasTag

local function config()
    return WolfBondIntimacy and WolfBondIntimacy.Config or {}
end

function Utils.getById(id)
    if not id then return nil end
    local real = WolfBondIntimacy.AnimationById and WolfBondIntimacy.AnimationById[tostring(id)] or nil
    if real then return real end
    -- Main-module-only presentation metadata. Never insert into AnimationData:
    -- that list is reserved for fully installed/registered adult media.
    local ok, catalog = pcall(require, "WolfBondIntimacy/WBI_ImpliedCatalog")
    return (ok and catalog and catalog.GetById) and catalog.GetById(id) or nil
end
Utils.GetById = Utils.getById

local function isAvailable(animation, forRandom)
    if not animation then return false end
    if animation.available == false then return false end
    if forRandom == true then
        if config().RandomPlaybackEnabled ~= true then return false end
        if config().RandomRequiresAllowRandom ~= false and animation.allowRandom ~= true then return false end
    else
        if animation.allowDirectPlay == false then return false end
    end
    return true
end

function Utils.getAnimations(actorCount, males, females, tagsToSearch, tagsBlacklist, allTagsRequired, forRandom)
    males = males or -1
    females = females or -1
    tagsToSearch = tagsToSearch or {}
    tagsBlacklist = tagsBlacklist or {}
    if allTagsRequired == nil then allTagsRequired = true end

    local viable = {}
    for i = 1, #(WolfBondIntimacy.AnimationData or {}) do
        local animation = WolfBondIntimacy.AnimationData[i]
        local tags = animation and animation.tags or {}
        local actors = animation and animation.actors or {}
        local canAdd = isAvailable(animation, forRandom == true) and (#actors == actorCount)
        local tagsFound = 0

        if canAdd then
            for _, blacklistedTag in ipairs(tagsBlacklist) do
                if hasTag(tags, blacklistedTag) then canAdd = false; break end
            end
            for _, searchTag in ipairs(tagsToSearch) do
                if hasTag(tags, searchTag) then tagsFound = tagsFound + 1 end
            end
            if allTagsRequired and tagsFound < #tagsToSearch then canAdd = false end
            if not allTagsRequired and #tagsToSearch > 0 and tagsFound == 0 then canAdd = false end

            local maleCount, femaleCount = 0, 0
            for _, actor in ipairs(actors) do
                if actor.gender == "Male" then maleCount = maleCount + 1 end
                if actor.gender == "Female" then femaleCount = femaleCount + 1 end
            end
            if males >= 0 and maleCount ~= males then canAdd = false end
            if females >= 0 and femaleCount ~= females then canAdd = false end
            if canAdd then table.insert(viable, animation) end
        end
    end
    return viable
end
Utils.GetAnimations = Utils.getAnimations

function Utils.getRandomAnimation(actorCount, males, females, tagsToSearch, tagsBlacklist, allTagsRequired)
    local list = Utils.getAnimations(actorCount, males, females, tagsToSearch, tagsBlacklist, allTagsRequired, true)
    if #list <= 0 then return nil end
    if ZombRand then
        local ok, idx = pcall(function() return ZombRand(#list) + 1 end)
        if ok and idx and list[idx] then return list[idx] end
    end
    return list[math.random(1, #list)]
end
Utils.GetRandomAnimation = Utils.getRandomAnimation

function Utils.getAllAnimations()
    return WolfBondIntimacy.AnimationData or {}
end
Utils.GetAllAnimations = Utils.getAllAnimations

function Utils.filter(predicate)
    local out = {}
    for i = 1, #(WolfBondIntimacy.AnimationData or {}) do
        local anim = WolfBondIntimacy.AnimationData[i]
        if type(predicate) ~= "function" or predicate(anim) == true then out[#out + 1] = anim end
    end
    return out
end

function Utils.count()
    return #(WolfBondIntimacy.AnimationData or {})
end

function Utils.randomCount()
    local count = 0
    for i = 1, #(WolfBondIntimacy.AnimationData or {}) do
        if isAvailable(WolfBondIntimacy.AnimationData[i], true) then count = count + 1 end
    end
    return count
end

function Utils.directCount()
    local count = 0
    for i = 1, #(WolfBondIntimacy.AnimationData or {}) do
        if isAvailable(WolfBondIntimacy.AnimationData[i], false) then count = count + 1 end
    end
    return count
end

return Utils
