
BridgeAnimals = BridgeAnimals or {}

local function modActive(id)
    local on = false
    pcall(function()
        local mods = getActivatedMods()
        if mods == nil then return end
        on = mods:contains(id) == true or mods:contains("\\" .. id) == true
    end)
    return on
end

BridgeAnimals.wanted = modActive("VRaptor") or modActive("WolfPredator")
    or modActive("BlindDog") or modActive("HuntingSkill")

local function addAnimals(out, seen, list)
    if list == nil then return end
    local size = 0
    pcall(function() size = list:size() end)
    if size > 0 then
        for i = 0, size - 1 do
            local a = nil
            pcall(function() a = list:get(i) end)
            if a ~= nil and not seen[a] then
                seen[a] = true
                out[#out + 1] = a
            end
        end
        return
    end
    if type(list.iterator) == "function" then
        pcall(function()
            local it = list:iterator()
            while it:hasNext() do
                local a = it:next()
                if a ~= nil and not seen[a] then
                    seen[a] = true
                    out[#out + 1] = a
                end
            end
        end)
    end
end

function BridgeAnimals.eachAnimal(fn)
    local out, seen = {}, {}
    pcall(function()
        local cell = getCell()
        if cell ~= nil then addAnimals(out, seen, cell:getAnimals()) end
    end)
    pcall(function()
        if DesignationZoneAnimal == nil or DesignationZoneAnimal.getAllZones == nil then return end
        local zones = DesignationZoneAnimal.getAllZones()
        local size = 0
        pcall(function() size = zones:size() end)
        for i = 0, size - 1 do
            local zone = nil
            pcall(function() zone = zones:get(i) end)
            if zone ~= nil then
                local list = nil
                pcall(function()
                    if zone.getAnimalsConnected ~= nil then
                        list = zone:getAnimalsConnected()
                    elseif zone.getAnimals ~= nil then
                        list = zone:getAnimals()
                    end
                end)
                addAnimals(out, seen, list)
            end
        end
    end)
    for i = 1, #out do fn(out[i]) end
end

local function isDead(a)
    local dead = false
    pcall(function() dead = a:isDead() == true end)
    return dead
end

local function companionAnimal(a)
    local cd = false
    pcall(function() cd = a:hasModData() and a:getModData().CompanionDogs ~= nil end)
    return cd
end

local function leashed(a)
    local on = false
    pcall(function() on = a:getData():getAttachedPlayer() ~= nil end)
    return on
end

local function isPredatorDino(a)
    if VDinoSpecies == nil or VDinoSpecies.isDinosaur == nil then return false end
    local isDino = false
    pcall(function() isDino = VDinoSpecies.isDinosaur(a) == true end)
    if not isDino then return false end
    local profile = nil
    pcall(function() profile = VDinoSpecies.get(a) end)
    return profile ~= nil and profile.role == "predator"
end

local function isWolf(a)
    if WolfPredatorAI == nil or WolfPredatorAI.isWolf == nil then return false end
    local wolf = false
    pcall(function() wolf = WolfPredatorAI.isWolf(a) == true end)
    return wolf
end

local BLIND_DOG_TYPES = { blinddogmale = true, blinddogfemale = true, blinddogpup = true }

local function isBlindDog(a)
    local typ = nil
    pcall(function() typ = a:getAnimalType() end)
    return typ ~= nil and BLIND_DOG_TYPES[typ] == true
end

local function isHuntingPredator(a)
    if type(HuntingAnimals) ~= "table" or type(HuntingAnimals.speciesOfType) ~= "function" then return false end
    if type(Hunting) ~= "table" or type(Hunting.species) ~= "function" then return false end
    local typ = nil
    pcall(function() typ = a:getAnimalType() end)
    if typ == nil then return false end
    local id, sp = nil, nil
    pcall(function() id = HuntingAnimals.speciesOfType(typ) end)
    if id == nil then return false end
    pcall(function() sp = Hunting.species(id) end)
    return sp ~= nil and sp.kind == "predator"
end

function BridgeAnimals.hostile(a)
    if a == nil then return false end
    if isDead(a) then return false end
    if companionAnimal(a) or leashed(a) then return false end
    if isPredatorDino(a) then return true end
    if isWolf(a) then return true end
    if isBlindDog(a) then return true end
    if isHuntingPredator(a) then return true end
    return false
end

function BridgeAnimals.attack(a, dmg, attacker)
    if a == nil then return end
    if isClient() then
        local owner = nil
        if BridgeData ~= nil and BridgeData.owner ~= nil then owner = BridgeData.owner() end
        if owner == nil then return end
        local id = nil
        pcall(function() id = a:getOnlineID() end)
        if id == nil then return end
        pcall(function() sendClientCommand(owner, "Bridge", "animalHit", { id = id, dmg = dmg }) end)
        return
    end
    BridgeAnimals.apply(a, dmg, attacker)
end

function BridgeAnimals.apply(a, dmg, attacker)
    if a == nil then return end
    if isDead(a) then return end
    dmg = tonumber(dmg) or 0
    if dmg <= 0 then return end

    local isDino = false
    if VDinoSpecies ~= nil and VDinoSpecies.isDinosaur ~= nil then
        pcall(function() isDino = VDinoSpecies.isDinosaur(a) == true end)
    end
    if isDino and VDinoTargetDamage ~= nil and VDinoTargetDamage.dinosaur ~= nil then
        pcall(function() VDinoTargetDamage.dinosaur(a, dmg, attacker) end)
        return
    end

    pcall(function() a:setAttackedBy(getFakeAttacker()) end)
    pcall(function() a:addBlood(nil, false, false, false) end)
    local hp = 0
    pcall(function() hp = a:getHealth() end)
    pcall(function() a:setHealth(math.max(0, (tonumber(hp) or 0) - dmg)) end)
end
