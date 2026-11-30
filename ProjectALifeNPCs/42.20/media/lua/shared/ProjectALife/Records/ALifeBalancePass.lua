require "ProjectALife/Records/ALifeBalancePassData"

ProjectALife = ProjectALife or {}

local Pass = {
    classes = {},
    metrics = { twins = 0, reconciled = 0, stances = 0, spawns = 0, floors = 0, classes = 0, capped = 0 },
}
ProjectALife.BalancePass = Pass

function Pass.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled("balance_pass") == true
end

function Pass.data()
    return ProjectALife.BalancePassData
end

function Pass.copyTwin(faction, twin)
    local own = type(faction.relations) == "table" and faction.relations or {}
    faction.relations = own
    local source = type(twin.relations) == "table" and twin.relations or {}
    local changed = 0
    for key, value in pairs(source) do
        local copy = key == "unknown" or string.sub(key, 1, 5) == "bloc_"
            or (string.sub(key, 1, 6) == "alife_" and key ~= faction.id)
        if copy and own[key] == nil then
            own[key] = value
            changed = changed + 1
        end
    end
    return changed
end

function Pass.friendly(word)
    return word == "friendly" or word == "allied"
end

function Pass.reconcile(loaded)
    local layers = ProjectALife.RelationLayers
    if type(layers) ~= "table" or type(layers.towardFaction) ~= "function" then return 0 end
    local skip = Pass.data().reconcileSkip
    local live = {}
    for _, faction in ipairs(loaded.factionOrder) do
        local spawn = type(faction.spawn) == "table" and faction.spawn or {}
        if type(faction.id) == "string" and spawn.visitorOnly ~= true and skip[faction.id] ~= true then
            live[#live + 1] = faction
        end
    end
    local changed = 0
    for i = 1, #live do
        local a = live[i]
        for j = i + 1, #live do
            local b = live[j]
            local ab, ba = layers.towardFaction(a, b), layers.towardFaction(b, a)
            local friend = nil
            if Pass.friendly(ab) and ba == "hostile" then friend = a
            elseif Pass.friendly(ba) and ab == "hostile" then friend = b end
            if friend ~= nil then
                local other = friend == a and b or a
                friend.relations = type(friend.relations) == "table" and friend.relations or {}
                friend.relations[other.id] = "hostile"
                changed = changed + 1
            end
        end
    end
    return changed
end

function Pass.rowFor(rows, day, field)
    local found = nil
    for _, row in ipairs(rows) do
        if day >= row.from and row[field] ~= nil then found = row end
    end
    return found
end

function Pass.lateFloors(loaded)
    local data = Pass.data()
    local rarity = ProjectALife.LootRarity
    local floors, classes = 0, 0
    Pass.classes = {}
    local byFaction = {}
    for _, faction in ipairs(loaded.factionOrder) do
        local spawn = type(faction.spawn) == "table" and faction.spawn or {}
        local relations = type(faction.relations) == "table" and faction.relations or {}
        local first = tonumber(spawn.firstDay) or 0
        local class = rarity ~= nil and rarity.classOfFaction(faction) or "civilian"
        if spawn.visitorOnly ~= true and not data.floorExempt[tostring(relations.player)]
                and data.lateSkipClasses[class] ~= true then
            local floor = Pass.rowFor(data.lateFloors, first, "aiming")
            if floor ~= nil then byFaction[faction.id] = floor end
            local bloc = ProjectALife.FactionSpawnRules.blocOf(faction)
            local lateClass = data.lateBlocs[tostring(bloc)] == true and Pass.rowFor(data.lateClasses, first, "class") or nil
            if lateClass ~= nil and rarity ~= nil and rarity.rank(lateClass.class) > rarity.rank(class) then
                Pass.classes[faction.id] = lateClass.class
                classes = classes + 1
            end
        end
    end
    for _, profile in ipairs(loaded.npcOrder) do
        local general = type(profile.general) == "table" and profile.general or nil
        local floor = general ~= nil and byFaction[tostring(general.faction)] or nil
        if floor ~= nil then
            if (tonumber(general.aiming) or 0) < floor.aiming then general.aiming = floor.aiming; floors = floors + 1 end
            if (tonumber(general.healthHP) or 50) < floor.healthHP then general.healthHP = floor.healthHP; floors = floors + 1 end
        end
    end
    return floors, classes
end

function Pass.applyCatalog(loaded)
    local m = Pass.metrics
    m.twins, m.reconciled, m.stances, m.spawns, m.floors, m.classes = 0, 0, 0, 0, 0, 0
    Pass.classes = {}
    Pass.applied = false
    if not Pass.on() or type(loaded) ~= "table" or type(loaded.factions) ~= "table" or type(loaded.npcOrder) ~= "table" then return 0 end
    local data = Pass.data()
    for id, twinId in pairs(data.twins) do
        local faction, twin = loaded.factions[id], loaded.factions[twinId]
        if type(faction) == "table" and type(twin) == "table" then m.twins = m.twins + Pass.copyTwin(faction, twin) end
    end
    for id, word in pairs(data.stance) do
        local faction = loaded.factions[id]
        if type(faction) == "table" then
            faction.relations = type(faction.relations) == "table" and faction.relations or {}
            if faction.relations.player ~= word then faction.relations.player = word; m.stances = m.stances + 1 end
        end
    end
    for id, values in pairs(data.spawn) do
        local faction = loaded.factions[id]
        if type(faction) == "table" and type(faction.spawn) == "table" and faction.spawn.visitorOnly ~= true then
            for key, value in pairs(values) do faction.spawn[key] = value end
            m.spawns = m.spawns + 1
        end
    end
    m.reconciled = Pass.reconcile(loaded)
    m.floors, m.classes = Pass.lateFloors(loaded)
    Pass.applied = true
    return m.twins + m.reconciled + m.stances + m.spawns + m.floors + m.classes
end

function Pass.classOf(factionId)
    if not Pass.on() then return nil end
    return Pass.classes[tostring(factionId or "")]
end

function Pass.aimFor(aiming, day, factionId)
    aiming = tonumber(aiming)
    if aiming == nil or not Pass.on() then return aiming end
    day = tonumber(day) or 0
    local catalog = ProjectALife.Catalog
    local faction = catalog ~= nil and type(catalog.faction) == "function" and catalog.faction(factionId) or nil
    local word = type(faction) == "table" and type(faction.relations) == "table" and faction.relations.player or nil
    local data = Pass.data()
    if data.aimCapOnly[tostring(word)] ~= true then return aiming end
    for _, row in ipairs(data.aimCaps) do
        if day < row.before then
            if aiming > row.cap then
                Pass.metrics.capped = Pass.metrics.capped + 1
                return row.cap
            end
            return aiming
        end
    end
    return aiming
end

function Pass.stageWeight(class, stage, value)
    if not Pass.on() then return value end
    local row = Pass.data().stageWeights[tonumber(stage) or -1]
    if type(row) ~= "table" or row[tostring(class)] == nil then return value end
    return row[tostring(class)]
end

function Pass.row(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name) == true
end

function Pass.medScale(itemType)
    if not Pass.row("balance_meds") then return 1 end
    local meds = Pass.data().meds
    local kind = tostring(itemType or "")
    if meds.strongItems[kind] == true then return meds.strong end
    if meds.normalItems[kind] == true then return meds.normal end
    return 1
end

function Pass.medCount(itemType, count, unit)
    count = math.max(0, math.floor(tonumber(count) or 0))
    local scale = Pass.medScale(itemType)
    if scale >= 1 or count == 0 then return count end
    unit = math.max(0, math.min(0.999, tonumber(unit) or 0.5))
    Pass.metrics.meds = (Pass.metrics.meds or 0) + 1
    return math.floor(count * scale + unit)
end

function Pass.keepsItem(itemType, key)
    local scale = Pass.medScale(itemType)
    if scale >= 1 then return true end
    local text = tostring(itemType) .. ":" .. tostring(key or "")
    local hash = 0
    for i = 1, #text do hash = (hash * 31 + string.byte(text, i)) % 2147483647 end
    hash = (hash * 48271 + 1) % 2147483647
    hash = (hash * 48271) % 2147483647
    return (hash % 1000) / 1000 < scale
end

function Pass.roundClass(weaponType, ammoKey)
    local rounds = Pass.data().rounds
    return rounds.byWeapon[tostring(weaponType or "")] or rounds.byAmmo[tostring(ammoKey or "")] or rounds.fallback
end

function Pass.looseRounds(weaponType, ammoKey, unit)
    if not Pass.row("loot_loose_rounds") then return 0 end
    if type(ammoKey) ~= "string" or ammoKey == "" or type(weaponType) ~= "string" or weaponType == "" then return 0 end
    local range = Pass.data().rounds.ranges[Pass.roundClass(weaponType, ammoKey)]
    if type(range) ~= "table" then return 0 end
    unit = math.max(0, math.min(0.999, tonumber(unit) or 0.5))
    return range[1] + math.floor(unit * (range[2] - range[1] + 1))
end

function Pass.dropsMagazine(magazineType)
    if not Pass.row("loot_loose_rounds") then return true end
    return Pass.data().rounds.neverMagazines[tostring(magazineType or "")] ~= true
end

function Pass.qaLine()
    local m = Pass.metrics
    return "BalancePass: on=" .. (Pass.on() and "1" or "0") .. " twins=" .. m.twins .. " reconciled=" .. m.reconciled
        .. " stances=" .. m.stances .. " spawns=" .. m.spawns .. " floors=" .. m.floors .. " classes=" .. m.classes
        .. " capped=" .. m.capped
end

return Pass
