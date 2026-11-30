require "ProjectALife/Factions3/ALifeFactions3Data"
require "ProjectALife/GunLoot/ALifeJs5ZombieData"

ProjectALife = ProjectALife or {}

local Factions3 = {
    adapters = {},
    metrics = { js5Given = 0, js5Fallback = 0, poolsWidened = 0, idsAdded = 0, daysWidened = 0 },
    knownCache = {},
    logged = {},
}
ProjectALife.Factions3 = Factions3

function Factions3.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name) == true
end

function Factions3.logOnce(key, text)
    if Factions3.logged[key] then return end
    Factions3.logged[key] = true
    print("[ALIFE-FACTIONS3] " .. tostring(text))
end

function Factions3.hash(seed, purpose)
    local hash = 0
    local text = tostring(seed or "") .. ":" .. tostring(purpose)
    for index = 1, #text do hash = (hash * 31 + string.byte(text, index)) % 2147483647 end
    return hash % 100
end

function Factions3.scriptKnown(fullType)
    local adapter = Factions3.adapters.known
    if type(adapter) == "function" then return adapter(fullType) == true end
    local cached = Factions3.knownCache[fullType]
    if cached ~= nil then return cached end
    local known = true
    if type(getScriptManager) == "function" then
        local manager = getScriptManager()
        if manager ~= nil and type(manager.FindItem) == "function" then
            local ok, script = pcall(manager.FindItem, manager, fullType)
            known = ok and script ~= nil
        end
    end
    Factions3.knownCache[fullType] = known
    return known
end

function Factions3.optionValue(name)
    local adapter = Factions3.adapters.option
    if type(adapter) == "function" then return adapter(name) end
    local gate = ProjectALife.FeatureGate
    if type(gate) == "table" and type(gate.option) == "function" then return gate.option(name, nil) end
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) == "table" then return vars[name] end
    return nil
end

function Factions3.js5Enabled()
    local options = ProjectALife.Options
    if Factions3.adapters.option == nil and type(options) == "table" and type(options.js5Enabled) == "function" then
        return options.js5Enabled() ~= false, ProjectALife.Factions3Data.js5.options[1]
    end
    for _, name in ipairs(ProjectALife.Factions3Data.js5.options) do
        local value = Factions3.optionValue(name)
        if value == false or value == 0 then return false, name end
    end
    return true, nil
end

function Factions3.js5Available()
    local data = ProjectALife.Factions3Data.js5
    local enabled, name = Factions3.js5Enabled()
    if not enabled then return false, "sandbox:" .. tostring(name) end
    if not Factions3.scriptKnown(data.item) then return false, "item_missing" end
    return true, nil
end

function Factions3.profileBloc(profile)
    local progression = ProjectALife.LoadoutProgression
    if progression ~= nil and type(progression.classify) == "function" then
        local _, bloc = progression.classify(profile)
        return tostring(bloc)
    end
    return ""
end

function Factions3.loadoutPercent(percent, factionId, bloc)
    if not Factions3.on("js5_faction_loadouts") then return percent end
    local rules = ProjectALife.Js5ZombieData.loadouts
    if rules.noBlocs[bloc] == true then return 0 end
    if (rules.eliteBlocs[bloc] == true or rules.eliteFactions[factionId] == true) and percent > rules.eliteCap then
        return rules.eliteCap
    end
    return percent
end

function Factions3.rifleShare(current, profile)
    if not Factions3.on("js5_faction_loadouts") then return nil end
    local rules = ProjectALife.Js5ZombieData.loadouts
    if rules.rifles[current] ~= true then return nil end
    if rules.rifleBlocs[Factions3.profileBloc(profile)] ~= true then return nil end
    return rules.rifleShare
end

function Factions3.stockMagazines(plan, seed)
    if not Factions3.on("js5_faction_loadouts") then return false end
    local rules = ProjectALife.Js5ZombieData.loadouts
    local low, high = rules.mags[1], rules.mags[2]
    local count = low + Factions3.hash(seed, "f3js5mags") % (high - low + 1)
    if type(plan.ammo) ~= "table" then plan.ammo = { primary = 0, secondary = 0 } end
    if type(plan.ammoMode) ~= "table" then plan.ammoMode = {} end
    if plan.ammoMode.primary == "magazines" then
        plan.ammo.primary = count
    else
        plan.ammo.primary = count * rules.magazineRounds
    end
    return true
end

function Factions3.js5Percent(profile)
    local data = ProjectALife.Factions3Data.js5
    local general = type(profile) == "table" and type(profile.general) == "table" and profile.general or {}
    local factionId = tostring(general.faction or "")
    if data.skipFactions[factionId] then return 0 end
    local progression = ProjectALife.LoadoutProgression
    local bloc, tag = nil, ""
    if progression ~= nil and type(progression.classify) == "function" then
        local _, found, second = progression.classify(profile)
        bloc, tag = found, second
    end
    local percent = data.faction[factionId]
    if percent == nil then percent = data.bloc[tostring(bloc)] or 0 end
    local role = tostring(general.role or "")
    if data.role[role] ~= nil then percent = percent * data.role[role] end
    if data.tag[tag] ~= nil then percent = percent * data.tag[tag] end
    percent = Factions3.loadoutPercent(percent, factionId, tostring(bloc))
    if percent < 0 then percent = 0 end
    if percent > data.cap then percent = data.cap end
    return percent
end

function Factions3.dropAttachments(plan, item)
    local fittings = plan.weaponAttachments
    if type(fittings) ~= "table" or fittings[item] == nil then return end
    local copy = {}
    for gun, parts in pairs(fittings) do
        if gun ~= item then copy[gun] = parts end
    end
    plan.weaponAttachments = copy
end

function Factions3.replacement(item)
    local options = ProjectALife.Options
    if Factions3.adapters.option == nil and type(options) == "table" and type(options.weaponFor) == "function" then
        local swapped = options.weaponFor(item)
        if type(swapped) == "string" and swapped ~= item then return swapped end
    end
    return ProjectALife.Factions3Data.js5.fallback
end

function Factions3.fallback(plan)
    local data = ProjectALife.Factions3Data.js5
    local changed = false
    for _, slot in ipairs({ "primary", "secondary" }) do
        if plan.weapons[slot] == data.item then
            local available, reason = Factions3.js5Available()
            if available then return false end
            local pick = Factions3.replacement(data.item)
            if not Factions3.scriptKnown(pick) then pick = nil end
            plan.weapons[slot] = pick
            if pick == nil and type(plan.ammo) == "table" then plan.ammo[slot] = 0 end
            Factions3.dropAttachments(plan, data.item)
            Factions3.metrics.js5Fallback = Factions3.metrics.js5Fallback + 1
            Factions3.logOnce("js5:" .. tostring(reason), "js5_unavailable reason=" .. tostring(reason)
                .. " replaced_with=" .. tostring(pick))
            changed = true
        end
    end
    return changed
end

function Factions3.share(plan, profile, actor)
    if not Factions3.on("factions3_js5") then return false end
    if type(profile) ~= "table" or profile.shippedProgression ~= true then return false end
    local data = ProjectALife.Factions3Data.js5
    local current = plan.weapons.primary
    local share = nil
    if data.replace[current] ~= true then
        share = Factions3.rifleShare(current, profile)
        if share == nil then return false end
    end
    local percent = Factions3.js5Percent(profile)
    if share ~= nil then percent = percent * share end
    if percent <= 0 then return false end
    local seed = plan.appearanceSeed or (type(actor) == "table" and actor.uid) or ""
    if Factions3.hash(seed, "f3js5") >= percent then return false end
    if not Factions3.js5Available() then return false end
    plan.weapons.primary = data.item
    Factions3.dropAttachments(plan, current)
    plan.firearmsAuthored = true
    Factions3.stockMagazines(plan, seed)
    Factions3.metrics.js5Given = Factions3.metrics.js5Given + 1
    return true
end

function Factions3.applyPlan(plan, profile, actor)
    if type(plan) ~= "table" or type(plan.weapons) ~= "table" then return plan end
    Factions3.fallback(plan)
    Factions3.share(plan, profile, actor)
    return plan
end

function Factions3.scale(field)
    if not Factions3.on("factions3_encounters") then return 1 end
    local value = tonumber(ProjectALife.Factions3Data.encounters.scale[field])
    if value == nil or value <= 0 then return 1 end
    return value
end

-- share of each encounter boost kept per Preset_Population (1 Low, 2 Medium, 3 High, 4 Very high)
Factions3.tierFactors = { 0, 0, 1, 1 }
Factions3.tierFields = { interval = true, chance = true }

function Factions3.boostFactor()
    if not Factions3.on("pop_boosts_follow_tier") then return 1 end
    local settings = ProjectALife.Settings
    local current = settings ~= nil and settings.current or nil
    local tier = type(current) == "table" and tonumber(current.presetPopulation) or nil
    if tier == nil or tier ~= tier then return 1 end
    tier = math.max(1, math.min(#Factions3.tierFactors, math.floor(tier)))
    return math.max(0, math.min(1, tonumber(Factions3.tierFactors[tier]) or 1))
end

function Factions3.tierBoost(value)
    value = tonumber(value) or 1
    if value <= 1 then return value end
    return 1 + (value - 1) * Factions3.boostFactor()
end

function Factions3.directorScale(field)
    local value = Factions3.scale(field)
    if Factions3.tierFields[field] == true then return Factions3.tierBoost(value) end
    return value
end

function Factions3.crowdBonus()
    if not Factions3.on("factions3_encounters") then return 0 end
    local bonus = math.floor(tonumber(ProjectALife.Factions3Data.encounters.scale.crowdBonus) or 0)
    if bonus <= 0 then return bonus end
    return math.floor(bonus * Factions3.boostFactor() + 0.5)
end

function Factions3.encounterWeight(id)
    if not Factions3.on("factions3_encounters") then return 1 end
    return tonumber(ProjectALife.Factions3Data.encounters.weights[tostring(id)]) or 1
end

function Factions3.blocOf(faction)
    local relations = type(faction.relations) == "table" and faction.relations or {}
    local bloc = relations.bloc
    if type(bloc) ~= "string" or bloc == "" then
        bloc = ProjectALife.Factions3Data.encounters.blocFallback[tostring(faction.id)]
    end
    return bloc
end

function Factions3.splitPool(pool)
    local list, seen = {}, {}
    for entry in string.gmatch(tostring(pool) .. "|", "(.-)|") do
        entry = string.match(entry, "^%s*(.-)%s*$")
        if entry ~= "" then
            local bare = string.match(entry, "^(.-)@%d+$") or entry
            list[#list + 1] = entry
            seen[bare] = true
        end
    end
    return list, seen
end

function Factions3.widen(faction)
    local spawn = faction.spawn
    if type(spawn) ~= "table" or type(spawn.encounterPool) ~= "string" then return 0 end
    if spawn.visitorOnly == true or spawn.natural == false or spawn.enabled == false
            or (tonumber(spawn.odds) or 0) <= 0 then return 0 end
    local data = ProjectALife.Factions3Data.encounters
    local list, seen = Factions3.splitPool(spawn.encounterPool)
    local added = 0
    local function merge(rule)
        if type(rule) ~= "string" then return end
        for entry in string.gmatch(rule .. "|", "(.-)|") do
            local bare = string.match(entry, "^(.-)@%d+$") or entry
            if entry ~= "" and not seen[bare] and not data.never[bare] then
                list[#list + 1] = entry
                seen[bare] = true
                added = added + 1
            end
        end
    end
    merge(data.blocAdd[tostring(Factions3.blocOf(faction))])
    merge(data.factionAdd[tostring(faction.id)])
    if added > 0 then
        spawn.encounterPool = table.concat(list, "|")
        Factions3.metrics.poolsWidened = Factions3.metrics.poolsWidened + 1
        Factions3.metrics.idsAdded = Factions3.metrics.idsAdded + added
    end
    local last = data.lastDay[tostring(faction.id)]
    if last ~= nil and (tonumber(spawn.lastDay) or 0) < last then
        spawn.lastDay = last
        Factions3.metrics.daysWidened = Factions3.metrics.daysWidened + 1
    end
    return added
end

function Factions3.applyCatalog(loaded)
    if not Factions3.on("factions3_encounters") then return 0 end
    if type(loaded) ~= "table" or type(loaded.factionOrder) ~= "table" then return 0 end
    Factions3.metrics.poolsWidened, Factions3.metrics.idsAdded, Factions3.metrics.daysWidened = 0, 0, 0
    local total = 0
    for _, faction in ipairs(loaded.factionOrder) do
        if type(faction) == "table" then total = total + Factions3.widen(faction) end
    end
    return total
end

function Factions3.markOdds(count, item)
    local list = {}
    for _ = 1, count do list[#list + 1] = item end
    list[#list + 1] = "none"
    return table.concat(list, "|")
end

function Factions3.setFree(set, blocked)
    for _, slot in ipairs(blocked) do
        if set[slot] ~= nil and set[slot] ~= "" then return false end
    end
    return true
end

function Factions3.dress(profile, bloc, scarf)
    local looks = ProjectALife.Factions3Data.looks
    local changed = 0
    local seasons = type(profile.outfitSeason) == "table" and profile.outfitSeason or {}
    local enabled = type(profile.outfitEnabled) == "table" and profile.outfitEnabled or {}
    local scarfCount = looks.scarfOdds[bloc]
    local necklace = looks.necklace[bloc]
    for _, letter in ipairs({ "A", "B", "C", "D", "E", "F" }) do
        local set = profile["outfit" .. letter]
        if type(set) == "table" and enabled[letter] ~= false and looks.seasons[tostring(seasons[letter])]
                and Factions3.setFree(set, looks.blocked) then
            if scarfCount ~= nil then
                set.Scarf = Factions3.markOdds(scarfCount, scarf)
                changed = changed + 1
            end
            if necklace ~= nil and looks.necklaceOdds[bloc] ~= nil then
                set.Necklace = Factions3.markOdds(looks.necklaceOdds[bloc], necklace)
                changed = changed + 1
            end
        end
    end
    return changed
end

function Factions3.applyLooks(loaded)
    if not Factions3.on("factions3_looks") then return 0 end
    if type(loaded) ~= "table" or type(loaded.npcOrder) ~= "table" or type(loaded.factions) ~= "table" then return 0 end
    local looks = ProjectALife.Factions3Data.looks
    local blocs, total, members = {}, 0, 0
    for _, profile in ipairs(loaded.npcOrder) do
        local general = type(profile) == "table" and type(profile.general) == "table" and profile.general or nil
        local faction = general ~= nil and loaded.factions[tostring(general.faction)] or nil
        if faction ~= nil and not looks.skipFactions[tostring(faction.id)] and type(faction.spawn) == "table"
                and faction.spawn.visitorOnly ~= true and (tonumber(faction.spawn.odds) or 0) > 0 then
            local id = tostring(faction.id)
            local bloc = blocs[id]
            if bloc == nil then
                bloc = Factions3.blocOf(faction) or "none"
                blocs[id] = bloc
            end
            if not looks.skipBlocs[bloc] and Factions3.hash(profile.id, "f3look") < looks.memberShare then
                local scarf = looks.scarves[Factions3.hash(id, "f3scarf") % #looks.scarves + 1]
                local count = Factions3.dress(profile, bloc, scarf)
                if count > 0 then
                    total = total + count
                    members = members + 1
                end
            end
        end
    end
    Factions3.metrics.looksSets, Factions3.metrics.looksMembers = total, members
    return total
end

function Factions3.qaLine()
    local m = Factions3.metrics
    return "js5Given=" .. m.js5Given .. " js5Fallback=" .. m.js5Fallback .. " poolsWidened=" .. m.poolsWidened
        .. " idsAdded=" .. m.idsAdded .. " daysWidened=" .. m.daysWidened
        .. " looksSets=" .. tostring(m.looksSets or 0) .. " looksMembers=" .. tostring(m.looksMembers or 0)
end

return Factions3
