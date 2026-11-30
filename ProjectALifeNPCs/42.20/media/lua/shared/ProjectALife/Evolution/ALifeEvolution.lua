require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Evolution/ALifeEvolutionData"
require "ProjectALife/Evolution/ALifeEvolutionTables"
require "ProjectALife/Evolution/ALifeEvolutionPlus"

ProjectALife = ProjectALife or {}

if ProjectALife.Evolution ~= nil then return ProjectALife.Evolution end

local Data = ProjectALife.EvolutionData
local Plus = ProjectALife.EvolutionPlus

local Evolution = {
    adapters = {},
    ops = 0,
    stats = {
        plans = 0, applied = 0, rollovers = 0, finds = 0, cloth = 0, guns = 0, tools = 0, med = 0, food = 0,
        ammoFound = 0, ammoSpent = 0, rounds = 0, resupplied = 0, redressed = 0, events = 0, refused = {},
    },
}
ProjectALife.Evolution = Evolution

local function put(table_, key, value)
    table_[key] = value
    Evolution.ops = Evolution.ops + 1
end

local function hash(text)
    local value = 7
    for index = 1, #text do value = (value * 131 + string.byte(text, index)) % 2147483647 end
    return value
end

function Evolution.unit(seed, tag)
    local value = hash(tostring(seed) .. "|" .. tostring(tag))
    value = (value * 48271) % 2147483647
    value = (value * 48271) % 2147483647
    return value / 2147483647
end

function Evolution.pickIndex(seed, tag, count)
    if count <= 1 then return 1 end
    return math.min(count, math.floor(Evolution.unit(seed, tag) * count) + 1)
end

function Evolution.refuse(reason)
    local refused = Evolution.stats.refused
    refused[reason] = (refused[reason] or 0) + 1
end

function Evolution.on(name)
    local experiments = ProjectALife.Experiments
    if type(experiments) ~= "table" or type(experiments.enabled) ~= "function" then return false end
    if not experiments.enabled("evolution_core") then return false end
    if name == nil or name == "evolution_core" then return true end
    return experiments.enabled(name)
end

function Evolution.dayOf(hours)
    return math.floor((tonumber(hours) or 0) / 24)
end

function Evolution.boundedHas(id, word)
    return string.find("_" .. string.lower(tostring(id or "")) .. "_", "_" .. word .. "_", 1, true) ~= nil
end

Evolution.softWords = { crew = true, workers = true, mc = true, militia = true, law = true, transport = true }

function Evolution.wordArchetype(factionId, soft)
    for _, row in ipairs(Data.factionWords) do
        if (Evolution.softWords[row[1]] == true) == soft and Evolution.boundedHas(factionId, row[1]) then return row[2] end
    end
    return nil
end

function Evolution.blocOf(profileId)
    if type(Evolution.adapters.blocOf) == "function" then return Evolution.adapters.blocOf(profileId) end
    if profileId == nil then return nil end
    local catalog, progression = ProjectALife.Catalog, ProjectALife.LoadoutProgression
    if type(catalog) ~= "table" or type(catalog.npc) ~= "function"
            or type(progression) ~= "table" or type(progression.classify) ~= "function" then return nil end
    local profile = catalog.npc(profileId)
    if type(profile) ~= "table" then return nil end
    local ok, _, bloc = pcall(progression.classify, profile)
    if ok and type(bloc) == "string" then return bloc end
    return nil
end

function Evolution.tablesArchetype(factionId, direct)
    if not Evolution.on("evo2_tables") then return nil end
    if direct then
        local mapped = Data.factionArchetypeV2[tostring(factionId or "")]
        if mapped ~= nil and Data.archetypes[mapped] ~= nil then return mapped end
        return nil
    end
    for _, row in ipairs(Data.wordsV2) do
        if Evolution.boundedHas(factionId, row[1]) then return row[2] end
    end
    return nil
end

function Evolution.classify(factionId, profileId)
    local mapped = Evolution.tablesArchetype(factionId, true)
    if mapped ~= nil then return mapped end
    local explicit = Data.factionArchetype[tostring(factionId or "")]
    if explicit ~= nil then return explicit end
    local strong = Evolution.wordArchetype(factionId, false)
    if strong ~= nil then return strong end
    local extra = Evolution.tablesArchetype(factionId, false)
    if extra ~= nil then return extra end
    local bloc = Evolution.blocOf(profileId)
    local byBloc = bloc ~= nil and Data.blocArchetype[bloc] or nil
    if byBloc ~= nil then return byBloc end
    return Evolution.wordArchetype(factionId, true) or "generic"
end

function Evolution.gunsOfProfile(profileId)
    if type(Evolution.adapters.profileGuns) == "function" then return Evolution.adapters.profileGuns(profileId) end
    local catalog = ProjectALife.Catalog
    if type(catalog) ~= "table" or type(catalog.npc) ~= "function" then return {} end
    local profile = catalog.npc(profileId)
    local weapons = type(profile) == "table" and type(profile.weapons) == "table" and profile.weapons or nil
    local list = {}
    if weapons == nil then return list end
    for _, slot in ipairs({ "primary", "secondary" }) do
        local raw = weapons[slot]
        if type(raw) == "string" then
            for choice in string.gmatch(raw .. "|", "(.-)|") do
                choice = string.match(choice, "^%s*(.-)%s*$")
                if choice ~= "" then list[#list + 1] = choice end
            end
        end
    end
    return list
end

function Evolution.track(evo, cal)
    if Data.calibres[cal] == nil then return false end
    for index = 1, #evo.cal do
        if evo.cal[index] == cal then return true end
    end
    if #evo.cal >= 4 then
        Evolution.refuse("cap_calibres")
        return false
    end
    put(evo.cal, #evo.cal + 1, cal)
    return true
end

function Evolution.stampSeeds(q)
    local members = type(q) == "table" and type(q.members) == "table" and q.members or {}
    for index = 1, #members do
        local member = members[index]
        if type(member) == "table" and member.identitySeed == nil then
            put(member, "identitySeed", tostring(q.id) .. ":member:" .. tostring(index))
        end
    end
end

function Evolution.init(q, today, bornOverride)
    if type(q) ~= "table" then return nil end
    local members = type(q.members) == "table" and q.members or {}
    local first = members[1]
    local founded = tonumber(q.foundedHours)
    local born = bornOverride or (founded ~= nil and Evolution.dayOf(founded) or today)
    if born > today then born = today end
    local evo = {
        v = 1, born = born, last = born, bonus = 0, stage = 0, rev = 1, finds = 0, ev = 0, med = 0, food = 0,
        seed = hash(tostring(q.id or q.name or "?")),
        arch = Evolution.classify(q.factionId, first ~= nil and first.profileId or nil),
        cloth = {}, guns = {}, tools = {}, ammo = {}, cal = {}, gunBy = {}, toolBy = {}, size = #members,
    }
    Evolution.ops = Evolution.ops + 12
    for index = 1, math.min(#members, 4) do
        for _, gun in ipairs(Evolution.gunsOfProfile(members[index].profileId)) do
            local row = Data.guns[gun]
            if row ~= nil then Evolution.track(evo, row.cal) end
        end
    end
    local arch = Data.archetypes[evo.arch]
    if #evo.cal == 0 and arch ~= nil and arch.guns[1] ~= nil then
        local row = Data.guns[arch.guns[1][1]]
        if row ~= nil then Evolution.track(evo, row.cal) end
    end
    for index = 1, #evo.cal do
        local cal = Data.calibres[evo.cal[index]]
        put(evo.ammo, evo.cal[index], math.floor(cal.want * 0.5))
    end
    q.evo = evo
    Evolution.stampSeeds(q)
    Plus.onInit(Evolution, q, evo, today)
    return evo
end

function Evolution.stageAt(evo, day)
    local days = math.max(0, day - evo.born) + math.min(evo.bonus, Data.bonusCap)
    local stage = 0
    for index = 1, #Data.stagePoints do
        if days >= Data.stagePoints[index] then stage = index end
    end
    return stage
end

function Evolution.stageFor(evo, today)
    return Evolution.stageAt(evo, today + (evo.shift or 0))
end

function Evolution.noteStage(q, evo, stage)
    if type(Evolution.adapters.record) == "function" then
        Evolution.adapters.record(q, evo, stage)
        return
    end
    local ledger = ProjectALife.SquadLedger
    if type(ledger) == "table" and type(ledger.record) == "function" and type(q) == "table" then
        ledger.record("evolved", { squad = q.id, stage = stage, arch = evo.arch, finds = evo.finds })
    end
end

function Evolution.refresh(evo, today, q)
    local stage = Evolution.stageFor(evo, today)
    if stage ~= evo.stage then
        put(evo, "stage", stage)
        put(evo, "rev", evo.rev + 1)
        if stage > 0 then Evolution.noteStage(q, evo, stage) end
    end
    return stage
end

function Evolution.ownedCloth(evo, id)
    for index = 1, #evo.cloth do
        if evo.cloth[index] == id then return true end
    end
    return false
end

function Evolution.groupCount(evo, group)
    local count = 0
    for index = 1, #evo.cloth do
        local row = Data.rowIndex[evo.cloth[index]]
        if row ~= nil and row.group == group then count = count + 1 end
    end
    return count
end

function Evolution.ownsGun(evo, id)
    for index = 1, #evo.guns do
        if evo.guns[index] == id then return true end
    end
    return false
end

function Evolution.ownsTool(evo, id)
    for index = 1, #evo.tools do
        if evo.tools[index] == id then return true end
    end
    return false
end

function Evolution.weighted(rows, weightOf, seed, tag)
    local total = 0
    for index = 1, #rows do total = total + weightOf(rows[index]) end
    if total <= 0 then return nil end
    local needle = Evolution.unit(seed, tag) * total
    for index = 1, #rows do
        needle = needle - weightOf(rows[index])
        if needle < 0 then return rows[index] end
    end
    return rows[#rows]
end

function Evolution.noteFind(evo, day, category, detail)
    put(evo, "finds", evo.finds + 1)
    put(evo, "lastFind", tostring(day) .. ":" .. category .. ":" .. tostring(detail))
    Evolution.stats.finds = Evolution.stats.finds + 1
end

function Evolution.findCloth(evo, arch, stage, tag)
    if #evo.cloth >= Data.caps.cloth then
        Evolution.refuse("cap_cloth")
        return false
    end
    local rows = {}
    for _, row in ipairs(Plus.clothRows(evo.arch)) do
        if row.s <= math.max(stage, 1) and not Evolution.ownedCloth(evo, row.id)
                and Evolution.groupCount(evo, row.group) < Data.caps.perGroup then
            rows[#rows + 1] = row
        end
    end
    local season = Plus.on("evo2_season") and Plus.season(nil) or nil
    local weightOf = function(item) return item.w end
    if season ~= nil then
        weightOf = function(item)
            if Plus.rowFit(item, season) == 0 then return item.w * Data.v2.offSeasonWeight end
            return item.w
        end
    end
    local row = Evolution.weighted(rows, weightOf, evo.seed, tag .. ":cloth")
    if row == nil then
        Evolution.refuse("no_candidate_cloth")
        return false
    end
    put(evo.cloth, #evo.cloth + 1, row.id)
    put(evo, "rev", evo.rev + 1)
    Evolution.stats.cloth = Evolution.stats.cloth + 1
    return row.id
end

function Evolution.grantRounds(evo, cal, rounds)
    local row = Data.calibres[cal]
    if row == nil or rounds <= 0 then return 0 end
    local have = tonumber(evo.ammo[cal]) or 0
    local after = math.min(row.cap, have + rounds)
    if after <= have then
        Evolution.refuse("cap_ammo")
        return 0
    end
    put(evo.ammo, cal, after)
    Evolution.stats.ammoFound = Evolution.stats.ammoFound + (after - have)
    return after - have
end

function Evolution.pickupRounds(cal, seed, tag)
    local row = Data.calibres[cal]
    local span = row.pickup[2] - row.pickup[1]
    local rounds = row.pickup[1] + math.floor(Evolution.unit(seed, tag .. ":n") * (span + 1))
    if Evolution.unit(seed, tag .. ":box") < (Data.boxChance or 0) then rounds = rounds * (Data.boxMultiplier or 1) end
    return rounds
end

function Evolution.memberSeed(q, index)
    local member = type(q) == "table" and type(q.members) == "table" and q.members[index] or nil
    if type(member) ~= "table" then return "" end
    return tostring(member.identitySeed or (tostring(q.id) .. ":member:" .. tostring(index)))
end

function Evolution.ownerSeed(q, evo, tag)
    local count = type(q) == "table" and type(q.members) == "table" and #q.members or 0
    if count == 0 then return "" end
    return Evolution.memberSeed(q, Evolution.pickIndex(evo.seed, "owner:" .. tag, count))
end

function Evolution.dropOwned(list, owners, alive)
    local removed = 0
    for index = #list, 1, -1 do
        local owner = owners[index]
        if owner ~= nil and owner ~= "" and alive[owner] ~= true then
            table.remove(list, index)
            table.remove(owners, index)
            Evolution.ops = Evolution.ops + 2
            removed = removed + 1
        end
    end
    return removed
end

function Evolution.prune(q, evo)
    local members = type(q) == "table" and type(q.members) == "table" and q.members or nil
    if members == nil or type(evo) ~= "table" or #members == tonumber(evo.size) then return 0 end
    local alive = {}
    for index = 1, #members do alive[Evolution.memberSeed(q, index)] = true end
    evo.gunBy, evo.toolBy = evo.gunBy or {}, evo.toolBy or {}
    local removed = Evolution.dropOwned(evo.guns, evo.gunBy, alive) + Evolution.dropOwned(evo.tools, evo.toolBy, alive)
    local old = math.max(1, tonumber(evo.size) or #members)
    if #members < old then
        put(evo, "med", math.floor(evo.med * #members / old + 0.5))
        put(evo, "food", math.floor(evo.food * #members / old + 0.5))
    end
    put(evo, "size", #members)
    if removed > 0 then put(evo, "rev", evo.rev + 1) end
    Evolution.stats.pruned = (Evolution.stats.pruned or 0) + removed
    return removed
end

function Evolution.findGun(evo, arch, stage, tag, q)
    local swap = Plus.on("evo2_gunswap")
    if #evo.guns >= Data.caps.guns and not swap then
        Evolution.refuse("cap_guns")
        return false
    end
    local rows = {}
    for _, row in ipairs(arch.guns) do
        if row[3] <= stage and Data.guns[row[1]] ~= nil and not Evolution.ownsGun(evo, row[1]) then rows[#rows + 1] = row end
    end
    local row = Evolution.weighted(rows, function(item) return item[2] end, evo.seed, tag .. ":gun")
    if row == nil then
        Evolution.refuse("no_candidate_gun")
        return false
    end
    if swap then
        local added, reason = Plus.addGun(Evolution, q, evo, row[1], nil, tag)
        if not added then
            Evolution.refuse(reason)
            return false
        end
        Evolution.stats.guns = Evolution.stats.guns + 1
        return row[1]
    end
    local gun = Data.guns[row[1]]
    put(evo.guns, #evo.guns + 1, row[1])
    put(evo.gunBy, #evo.guns, Evolution.ownerSeed(q, evo, tag .. ":gun"))
    put(evo, "rev", evo.rev + 1)
    Evolution.stats.guns = Evolution.stats.guns + 1
    if Evolution.track(evo, gun.cal) then
        Evolution.grantRounds(evo, gun.cal, Evolution.pickupRounds(gun.cal, evo.seed, tag .. ":gunammo"))
    end
    return row[1]
end

function Evolution.findAmmo(evo, tag)
    if #evo.cal == 0 then
        Evolution.refuse("no_tracked_calibre")
        return false
    end
    local cal = evo.cal[Evolution.pickIndex(evo.seed, tag .. ":cal", #evo.cal)]
    local added = Evolution.grantRounds(evo, cal, Evolution.pickupRounds(cal, evo.seed, tag))
    if added <= 0 then return false end
    return cal .. "+" .. tostring(added)
end

function Evolution.findSupply(evo, kind, tag, amount)
    local cap = Data.caps[kind]
    local have = evo[kind]
    if have >= cap then
        Evolution.refuse("cap_" .. kind)
        return false
    end
    put(evo, kind, math.min(cap, have + (amount or 1)))
    Evolution.stats[kind] = Evolution.stats[kind] + 1
    return kind
end

function Evolution.findTool(evo, arch, tag, q)
    local swap = Plus.on("evo2_gunswap")
    if #evo.tools >= Data.caps.tools and not swap then
        Evolution.refuse("cap_tools")
        return false
    end
    local rows = {}
    for _, tool in ipairs(arch.tools) do
        if not Evolution.ownsTool(evo, tool) then rows[#rows + 1] = tool end
    end
    if #rows == 0 then
        Evolution.refuse("no_candidate_tool")
        return false
    end
    local tool = rows[Evolution.pickIndex(evo.seed, tag .. ":tool", #rows)]
    if swap then
        local added, reason = Plus.addTool(Evolution, q, evo, tool, nil, tag)
        if not added then
            Evolution.refuse(reason)
            return false
        end
        Evolution.stats.tools = Evolution.stats.tools + 1
        return tool
    end
    put(evo.tools, #evo.tools + 1, tool)
    put(evo.toolBy, #evo.tools, Evolution.ownerSeed(q, evo, tag .. ":tool"))
    put(evo, "rev", evo.rev + 1)
    Evolution.stats.tools = Evolution.stats.tools + 1
    return tool
end

function Evolution.categoryWeight(evo, arch, stage, event, name, base)
    local weight = base * (arch.bias[name] or 1)
    if event ~= nil and Data.eventBias[event] ~= nil then weight = weight * (Data.eventBias[event][name] or 1) end
    if name == "gun" then weight = weight * (Data.gunStageScale[stage] or 1) end
    if name == "ammo" and #evo.cal == 0 then weight = 0 end
    if name == "cloth" and #evo.cloth >= Data.caps.cloth then weight = 0 end
    if name == "gun" and #evo.guns >= Data.caps.guns and not Plus.on("evo2_gunswap") then weight = 0 end
    if name == "tool" and #evo.tools >= Data.caps.tools and not Plus.on("evo2_gunswap") then weight = 0 end
    if (name == "med" or name == "food") and evo[name] >= Data.caps[name] then weight = 0 end
    return weight
end

function Evolution.roll(q, evo, day, index, stage, event)
    local tag = tostring(day) .. ":" .. tostring(index) .. ":" .. tostring(event or "d") .. ":" .. tostring(evo.ev)
    local chance = event ~= nil and Data.eventChance[event] or Data.findChance
    if Evolution.unit(evo.seed, tag .. ":p") >= chance then return false end
    local arch = Plus.archOf(evo.arch)
    local rows = {}
    for _, row in ipairs(Data.categories) do
        local weight = Evolution.categoryWeight(evo, arch, stage, event, row[1], row[2])
        if weight > 0 then rows[#rows + 1] = { row[1], weight } end
    end
    local pick = Evolution.weighted(rows, function(item) return item[2] end, evo.seed, tag .. ":cat")
    if pick == nil then
        Evolution.refuse("no_category")
        return false
    end
    local name, found = pick[1], false
    if name == "cloth" then found = Evolution.findCloth(evo, arch, stage, tag)
    elseif name == "gun" then found = Evolution.findGun(evo, arch, stage, tag, q)
    elseif name == "ammo" then found = Evolution.findAmmo(evo, tag)
    elseif name == "tool" then found = Evolution.findTool(evo, arch, tag, q)
    else found = Evolution.findSupply(evo, name, tag, event == "scavenge" and 2 or 1) end
    if found == false then return false end
    Evolution.noteFind(evo, day, name, found)
    return true
end

function Evolution.scavenging(q)
    return type(q.task) == "table" and q.task.kind == "scavenge"
end

function Evolution.dayRolls(q, evo, day)
    local stage = Evolution.stageAt(evo, day)
    local rolls = Data.at(Data.rollsPerDay, stage)
    if Evolution.scavenging(q) then rolls = rolls + Data.scavengeRolls end
    put(evo, "ev", evo.ev + 1)
    for index = 1, rolls do Evolution.roll(q, evo, day, index, stage, nil) end
end

function Evolution.step(q, hours, maxDays)
    if type(q) ~= "table" or not Evolution.on() then return 0 end
    local today = Evolution.dayOf(hours)
    local evo = q.evo
    if evo == nil then
        evo = Evolution.init(q, today)
        if evo == nil then return 0 end
    end
    local effective = today + (evo.shift or 0)
    Evolution.prune(q, evo)
    Plus.meet(Evolution, q, tonumber(hours) or 0)
    if evo.last >= effective then return 0 end
    local budget = math.min(maxDays or Data.catchupDays, effective - evo.last)
    local first = evo.last + 1
    for day = first, first + budget - 1 do Evolution.dayRolls(q, evo, day) end
    put(evo, "last", first + budget - 1)
    Plus.daily(Evolution, q, evo, tonumber(hours) or 0)
    Evolution.refresh(evo, today, q)
    Evolution.stats.rollovers = Evolution.stats.rollovers + 1
    return budget
end

function Evolution.ensure(q, hours)
    if type(q) ~= "table" or not Evolution.on() then return nil end
    if q.evo == nil then Evolution.init(q, Evolution.dayOf(hours)) end
    return q.evo
end

function Evolution.onEvent(q, kind, count, hours)
    if type(q) ~= "table" or not Evolution.on() then return 0 end
    local evo = Evolution.ensure(q, hours)
    if evo == nil then return 0 end
    Evolution.prune(q, evo)
    local today = Evolution.dayOf(hours)
    Evolution.stats.events = Evolution.stats.events + 1
    if kind == "scavenge" or kind == "win" then
        local rolls = kind == "scavenge" and math.max(1, math.min(3, math.floor(tonumber(count) or 1))) or 1
        local stage = Evolution.stageFor(evo, today)
        put(evo, "ev", evo.ev + 1)
        local found = 0
        for index = 1, rolls do
            if Evolution.roll(q, evo, today + (evo.shift or 0), 100 + index, stage, kind) then found = found + 1 end
        end
        local bonus = (Data.eventBonus[kind] or 0) * rolls
        put(evo, "bonus", math.min(Data.bonusCap, evo.bonus + bonus))
        Evolution.refresh(evo, today, q)
        return found
    elseif kind == "loss" then
        if Evolution.on("evolution_ammo") then
            for index = 1, #evo.cal do
                local cal = evo.cal[index]
                put(evo.ammo, cal, math.floor((tonumber(evo.ammo[cal]) or 0) * Data.lossKeep))
            end
        end
        return 0
    end
    return 0
end

function Evolution.restock(q, hours)
    if type(q) ~= "table" or not Evolution.on("evolution_resupply") then return 0 end
    local evo = Evolution.ensure(q, hours)
    if evo == nil then return 0 end
    if (tonumber(hours) or 0) - (tonumber(evo.restockAt) or -1000000) < Data.restockHours then
        Evolution.refuse("restock_cooldown")
        return 0
    end
    put(evo, "restockAt", tonumber(hours) or 0)
    local added = 0
    if Evolution.on("evolution_ammo") then
        for index = 1, #evo.cal do
            local cal = evo.cal[index]
            local row = Data.calibres[cal]
            local target = math.floor(row.cap * Data.restockShare)
            local have = tonumber(evo.ammo[cal]) or 0
            if have < target then added = added + Evolution.grantRounds(evo, cal, target - have) end
        end
    end
    if evo.med < 3 then Evolution.findSupply(evo, "med", "restock", 1) end
    if evo.food < 3 then Evolution.findSupply(evo, "food", "restock", 1) end
    Evolution.stats.resupplied = Evolution.stats.resupplied + 1
    return added
end

function Evolution.needsResupply(q, hours)
    if type(q) ~= "table" or type(q.evo) ~= "table" or #q.evo.cal == 0 then return false end
    if not Evolution.on("evolution_resupply") or not Evolution.on("evolution_ammo") then return false end
    if (tonumber(hours) or 0) - (tonumber(q.evo.restockAt) or -1000000) < Data.restockHours then return false end
    local members = math.max(1, type(q.members) == "table" and #q.members or 1)
    return Evolution.ammoTotal(q.evo) < members * Data.lowStashPerMember
end

function Evolution.spend(q, members)
    if type(q) ~= "table" or type(q.evo) ~= "table" or not Evolution.on("evolution_ammo") then return 0 end
    local evo = q.evo
    local spent = 0
    local lo, hi = Data.fightRounds[1], Data.fightRounds[2]
    for index = 1, #evo.cal do
        local cal = evo.cal[index]
        local have = tonumber(evo.ammo[cal]) or 0
        if have > 0 then
            put(evo, "ev", evo.ev + 1)
            local per = lo + math.floor(Evolution.unit(evo.seed, "spend:" .. tostring(evo.ev) .. cal) * (hi - lo + 1))
            local used = math.min(have, per * math.max(1, tonumber(members) or 1))
            put(evo.ammo, cal, have - used)
            spent = spent + used
        end
    end
    Evolution.stats.ammoSpent = Evolution.stats.ammoSpent + spent
    return spent
end

function Evolution.ammoTotal(evo)
    local total = 0
    for index = 1, #evo.cal do total = total + (tonumber(evo.ammo[evo.cal[index]]) or 0) end
    return total
end

function Evolution.powerScale(q)
    if type(q) ~= "table" or type(q.evo) ~= "table" or #q.evo.cal == 0 or not Evolution.on("evolution_ammo") then return 1 end
    local members = math.max(1, type(q.members) == "table" and #q.members or 1)
    local ratio = math.min(1, Evolution.ammoTotal(q.evo) / (members * 6))
    return Data.powerFloor + (1 - Data.powerFloor) * ratio
end

function Evolution.draw(evo, cal, amount)
    if type(evo) ~= "table" or type(evo.ammo) ~= "table" then return 0 end
    local have = tonumber(evo.ammo[cal]) or 0
    local taken = math.min(have, math.max(0, math.floor(tonumber(amount) or 0)))
    if taken > 0 then
        put(evo.ammo, cal, have - taken)
        Evolution.stats.rounds = Evolution.stats.rounds + taken
    end
    return taken
end

function Evolution.groupOf(actor)
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    if memory == nil then return nil end
    local id = memory.groupId or memory.squadId
    local solo = Plus.on("evo2_solo")
    if id == nil and solo then id = memory.outpostSquadId end
    if id == nil then
        if solo then return Plus.soloOf(Evolution, actor) end
        return nil
    end
    local squad
    if type(Evolution.adapters.peek) == "function" then
        squad = Evolution.adapters.peek(id)
    else
        local ledger = ProjectALife.SquadLedger
        squad = type(ledger) == "table" and type(ledger.peek) == "function" and ledger.peek(id) or nil
    end
    if type(squad) == "table" and squad.evo == nil and solo then Plus.lazyInit(squad, Plus.soloWorld()) end
    if type(squad) ~= "table" or type(squad.evo) ~= "table" then
        if solo and type(squad) ~= "table" then return Plus.soloOf(Evolution, actor) end
        return nil
    end
    return squad.evo, squad
end

function Evolution.pinned(actor, profile)
    if type(Evolution.adapters.pinned) == "function" then return Evolution.adapters.pinned(actor, profile) end
    local hydrator = ProjectALife.ProfileHydrator
    if type(hydrator) == "table" and type(hydrator.wardrobePinned) == "function" then
        return hydrator.wardrobePinned(actor) == true
    end
    return false
end

function Evolution.known(itemType)
    if type(Evolution.adapters.known) == "function" then return Evolution.adapters.known(itemType) == true end
    local hydrator = ProjectALife.ProfileHydrator
    if type(hydrator) == "table" and type(hydrator.itemKnown) == "function" then return hydrator.itemKnown(itemType) == true end
    return true
end

function Evolution.collides(list, itemType, skip)
    if type(Evolution.adapters.collides) == "function" then return Evolution.adapters.collides(list, itemType, skip) == true end
    local outfits = ProjectALife.OutfitCollisions
    if type(outfits) ~= "table" or type(outfits.group) ~= "function" or type(outfits.itemCollides) ~= "function" then return false end
    local group = outfits.group()
    if group == nil then return false end
    return outfits.itemCollides(group, itemType, list, skip) == true
end

function Evolution.signatureIndex(list, arch, seed)
    local words = arch.signature
    local function matches(entry)
        local lowered = string.lower(tostring(entry.itemType or ""))
        for index = 1, #words do
            if string.find(lowered, words[index], 1, true) ~= nil then return true end
        end
        return false
    end
    if #words > 0 then
        for _, slot in ipairs(arch.signatureSlots) do
            for index = 1, #list do
                if list[index].slot == slot and matches(list[index]) then return index end
            end
        end
        for index = 1, #list do
            if matches(list[index]) then return index end
        end
    end
    local candidates = {}
    for _, slot in ipairs(arch.signatureSlots) do
        for index = 1, #list do
            if list[index].slot == slot and Data.unkeptSlots[slot] ~= true then candidates[#candidates + 1] = index end
        end
    end
    if #candidates == 0 then
        for index = 1, #list do
            if Data.unkeptSlots[list[index].slot] ~= true then candidates[#candidates + 1] = index end
        end
    end
    if #candidates == 0 then return nil end
    return candidates[Evolution.pickIndex(seed, "keep", #candidates)]
end

function Evolution.slotIndex(list, slot)
    for index = 1, #list do
        if list[index].slot == slot then return index end
    end
    return nil
end

function Evolution.dirtOf(seed, stage, slot)
    local limit = Data.at(Data.dirtMax, stage - 1)
    return math.floor(Evolution.unit(seed, "dirt:" .. tostring(slot)) * limit * 100) / 100
end

function Evolution.dress(entries, evo, seed, stage, info)
    local list = {}
    for index = 1, #entries do list[index] = entries[index] end
    local arch = Plus.archOf(evo.arch)
    local keep = Evolution.signatureIndex(list, arch, seed)
    if keep ~= nil then
        list[keep].evoKeep = true
        info.keep = list[keep].itemType
        info.keepSlot = list[keep].slot
    end
    local limit = #list + Data.maxEntries
    local groups, byGroup = {}, {}
    for index = 1, #evo.cloth do
        local row = Data.rowIndex[evo.cloth[index]]
        if row ~= nil and Plus.rowOn(row) then
            if byGroup[row.group] == nil then
                byGroup[row.group] = {}
                groups[#groups + 1] = row.group
            end
            byGroup[row.group][#byGroup[row.group] + 1] = row
        end
    end
    if Plus.on("evo2_taste") then
        for _, row in ipairs(Plus.foundRows(evo)) do
            if byGroup[row.group] == nil then
                byGroup[row.group] = {}
                groups[#groups + 1] = row.group
            end
            byGroup[row.group][#byGroup[row.group] + 1] = row
        end
    end
    local chance = Data.at(Data.wearChance, stage - 1)
    for _, group in ipairs(groups) do
        if Evolution.unit(seed, "wear:" .. group) < chance then
            local rows = Evolution.seasonRows(byGroup[group], info.season)
            local row = #rows > 0 and Plus.pickRow(Evolution, rows, seed, group) or nil
            if row == nil then Evolution.refuse("off_season") end
            for _, part in ipairs(row ~= nil and row.parts or {}) do
                local slot, item = part[1], part[2]
                local at = Evolution.slotIndex(list, slot)
                local existing = at ~= nil and list[at] or nil
                if existing ~= nil and existing.evoKeep == true then
                    Evolution.refuse("signature_kept")
                elseif existing ~= nil and existing.itemType == item then
                    info.same = (info.same or 0) + 1
                elseif not Evolution.known(item) then
                    Evolution.refuse("unknown_item")
                elseif Evolution.collides(list, item, existing) then
                    Evolution.refuse("collision")
                elseif existing ~= nil then
                    existing.itemType, existing.tint = item, nil
                    existing.evolved, existing.evoDirt = "evo", Evolution.dirtOf(seed, stage, slot)
                    info.changed = info.changed + 1
                elseif #list < limit then
                    list[#list + 1] = { slot = slot, itemType = item, evolved = "evo", evoDirt = Evolution.dirtOf(seed, stage, slot) }
                    info.changed = info.changed + 1
                else
                    Evolution.refuse("cap_entries")
                end
            end
        end
    end
    if info.changed > 0 and type(Evolution.adapters.renderOrder) == "function" then
        Evolution.adapters.renderOrder(list)
    elseif info.changed > 0 then
        local hydrator = ProjectALife.ProfileHydrator
        if type(hydrator) == "table" and type(hydrator.renderOrder) == "function" then hydrator.renderOrder(list) end
    end
    return list
end

function Evolution.seasonRows(rows, season)
    if season == nil then return rows end
    local kept = {}
    for index = 1, #rows do
        if Plus.rowFit(rows[index], season) == 1 then kept[#kept + 1] = rows[index] end
    end
    return kept
end

function Evolution.owner(evo, tag, size)
    return Evolution.pickIndex(evo.seed, "owner:" .. tag, math.max(1, size))
end

function Evolution.tierOf(itemType)
    if type(itemType) ~= "string" or itemType == "" or itemType == "none" then return -1 end
    local gun = Data.guns[itemType]
    if gun ~= nil then return gun.tier end
    return 99
end

function Evolution.gunsAllowed(plan, profile)
    if type(plan.firearmsAuthored) ~= "boolean" or plan.firearmsAuthored then return true end
    if type(profile) ~= "table" or profile.shippedProgression ~= true then return false end
    local progression = ProjectALife.LoadoutProgression
    if type(progression) == "table" and type(progression.noncombat) == "function" and progression.noncombat(profile) == true then
        return false
    end
    return true
end

function Evolution.holds(owners, number, evo, tag, memory, size, index)
    local by = type(owners) == "table" and owners[number] or nil
    if by ~= nil and by ~= "" then return by == tostring(memory.identitySeed or "") end
    return Evolution.owner(evo, tag, size) == index
end

function Evolution.arm(plan, evo, memory, info, gunsOk)
    local size = math.max(1, math.floor(tonumber(memory.groupSize) or 1))
    local index = math.max(1, math.floor(tonumber(memory.groupIndex) or 1))
    local ammoOn = Evolution.on("evolution_ammo")
    if type(plan.weapons) ~= "table" then return end
    for number = 1, #evo.guns do
        local id = evo.guns[number]
        local gun = Data.guns[id]
        if gunsOk and gun ~= nil and Evolution.holds(evo.gunBy, number, evo, "gun" .. tostring(number), memory, size, index)
                and Evolution.known(id) then
            local slot = gun.slot
            if Plus.betterGun(Evolution, evo, gun, id, plan.weapons[slot]) then
                plan.weapons[slot] = id
                plan.ammo = type(plan.ammo) == "table" and plan.ammo or {}
                plan.ammoMode = type(plan.ammoMode) == "table" and plan.ammoMode or {}
                if ammoOn then
                    plan.ammo[slot], plan.ammoMode[slot] = 0, "rounds"
                else
                    plan.ammo[slot], plan.ammoMode[slot] = 1, "magazines"
                end
                plan.firearmsAuthored = true
                info.gun, info.gunSlot = id, slot
                info.changed = info.changed + 1
            end
        end
    end
    for number = 1, #evo.tools do
        local tool = evo.tools[number]
        if Evolution.holds(evo.toolBy, number, evo, "tool" .. tostring(number), memory, size, index) and Evolution.known(tool) then
            local current = plan.weapons.melee
            local currentTier = Data.bareMelee[tostring(current or "")] == true and 0 or (Plus.meleeTier(current) or 2)
            if (Plus.meleeTier(tool) or 0) > currentTier then
                plan.weapons.melee = tool
                info.tool = tool
                info.changed = info.changed + 1
            end
        end
    end
end

function Evolution.carry(plan, evo, memory, info)
    local size = math.max(1, math.floor(tonumber(memory.groupSize) or 1))
    local index = math.max(1, math.floor(tonumber(memory.groupIndex) or 1))
    local counts, order = {}, {}
    for _, kind in ipairs({ "med", "food" }) do
        local list = Plus.supplyList(kind)
        local mine = 0
        for number = 1, evo[kind] do
            if (evo.seed + number) % size + 1 == index and mine < Data.extraCap[kind] then
                mine = mine + 1
                local itemType = list[(evo.seed + number) % #list + 1]
                if counts[itemType] == nil then
                    counts[itemType] = 0
                    order[#order + 1] = itemType
                end
                counts[itemType] = counts[itemType] + 1
            end
        end
    end
    if #order == 0 then
        if Plus.on("evo2_liveloot") then Plus.carryExtra(Evolution, plan, evo, memory, info) end
        return
    end
    local extra = {}
    for _, row in ipairs(type(plan.extraItems) == "table" and plan.extraItems or {}) do extra[#extra + 1] = row end
    for _, itemType in ipairs(order) do
        if Evolution.known(itemType) then extra[#extra + 1] = { itemType = itemType, count = counts[itemType] } end
    end
    plan.extraItems = extra
    info.carried = #order
    if Plus.on("evo2_liveloot") then Plus.carryExtra(Evolution, plan, evo, memory, info) end
end

function Evolution.applyPlan(plan, profile, actor)
    if type(plan) ~= "table" or plan.evo ~= nil or not Evolution.on("evolution_visual") then return plan end
    local evo = Evolution.groupOf(actor)
    if evo == nil or (tonumber(evo.stage) or 0) < 1 then return plan end
    Evolution.stats.plans = Evolution.stats.plans + 1
    if Evolution.pinned(actor, profile) then
        Evolution.refuse("pinned")
        return plan
    end
    local memory = actor.memory
    local seed = tostring(memory.identitySeed or actor.uid or "")
    local info = { stage = evo.stage, arch = evo.arch, rev = evo.rev, changed = 0 }
    if Plus.on("evo2_season") then info.season = Plus.season(actor) end
    if type(plan.clothing) == "table" then plan.clothing = Evolution.dress(plan.clothing, evo, seed, evo.stage, info) end
    Evolution.arm(plan, evo, memory, info, Evolution.gunsAllowed(plan, profile))
    Evolution.carry(plan, evo, memory, info)
    plan.evo = info
    if info.changed > 0 then Evolution.stats.applied = Evolution.stats.applied + 1 end
    return plan
end

function Evolution.each(visit)
    if type(Evolution.adapters.each) == "function" then return Evolution.adapters.each(visit) end
    local ledger = ProjectALife.SquadLedger
    if type(ledger) ~= "table" or type(ledger.eachLive) ~= "function" then return 0 end
    return ledger.eachLive(visit)
end

function Evolution.histogram()
    local counts, groups = {}, 0
    for stage = 0, Data.maxStage do counts[stage] = 0 end
    Evolution.each(function(squad)
        if type(squad.evo) == "table" then
            groups = groups + 1
            local stage = tonumber(squad.evo.stage) or 0
            counts[stage] = (counts[stage] or 0) + 1
        end
    end)
    return counts, groups
end

function Evolution.refusedText()
    local keys = {}
    for key in pairs(Evolution.stats.refused) do keys[#keys + 1] = key end
    table.sort(keys)
    local parts = {}
    for _, key in ipairs(keys) do parts[#parts + 1] = key .. "=" .. tostring(Evolution.stats.refused[key]) end
    if #parts == 0 then return "none" end
    return table.concat(parts, ",")
end

function Evolution.qaLine()
    local counts, groups = Evolution.histogram()
    local stats = Evolution.stats
    local histogram = {}
    for stage = 0, Data.maxStage do histogram[#histogram + 1] = tostring(stage) .. ":" .. tostring(counts[stage] or 0) end
    return "[ALIFE-QA] Evolution: groups=" .. tostring(groups) .. " stages=" .. table.concat(histogram, "/")
        .. " finds=" .. tostring(stats.finds) .. " cloth=" .. tostring(stats.cloth) .. " guns=" .. tostring(stats.guns)
        .. " ammoFound=" .. tostring(stats.ammoFound) .. " ammoSpent=" .. tostring(stats.ammoSpent)
        .. " rounds=" .. tostring(stats.rounds) .. " plans=" .. tostring(stats.plans) .. " applied=" .. tostring(stats.applied)
        .. " armed=" .. tostring(stats.armed or 0) .. " redressed=" .. tostring(stats.redressed) .. " resupplied=" .. tostring(stats.resupplied)
        .. " events=" .. tostring(stats.events) .. " refused{" .. Evolution.refusedText() .. "} evo2{" .. Plus.statsText() .. "}"
end

function Evolution.fightShift(actor)
    return Plus.fightShift(Evolution, actor)
end

function Evolution.scavScale(actor)
    return Plus.scavScale(Evolution, actor)
end

function Evolution.coverScale(actor)
    return Plus.coverScale(Evolution, actor)
end

function Evolution.wantsShift(q)
    return Plus.wantsShift(q)
end

function Evolution.onCreate(squad)
    if type(squad) ~= "table" or squad.evo ~= nil or not Evolution.on("evo2_baseline") then return nil end
    local today = Evolution.dayOf(Plus.soloWorld())
    local founded = tonumber(squad.foundedHours)
    local born = nil
    if founded == nil or founded <= 0 then born = today end
    return Evolution.init(squad, today, born)
end

function Evolution.describePlus(evo)
    local found, carry = {}, {}
    for _, entry in ipairs(evo.found or {}) do found[#found + 1] = tostring(entry.item) end
    for _, entry in ipairs(evo.carry or {}) do carry[#carry + 1] = tostring(entry.item) .. "x" .. tostring(entry.n) end
    local lt = evo.lt or {}
    return " floor=" .. tostring(evo.floor or 0) .. " dry=" .. tostring(evo.dry == true) .. " spent=" .. tostring(evo.spent or 0)
        .. " bags=" .. tostring(evo.bags or 0) .. " found=[" .. table.concat(found, ",") .. "] carry=[" .. table.concat(carry, ",")
        .. "] looted{c=" .. tostring(lt.c or 0) .. ",g=" .. tostring(lt.g or 0) .. ",t=" .. tostring(lt.t or 0) .. ",a=" .. tostring(lt.a or 0)
        .. ",m=" .. tostring(lt.m or 0) .. ",f=" .. tostring(lt.f or 0) .. ",b=" .. tostring(lt.b or 0) .. "}"
end

function Evolution.describe(q)
    local evo = type(q) == "table" and q.evo or nil
    if type(evo) ~= "table" then return "no evolution record" end
    local ammo = {}
    for index = 1, #evo.cal do ammo[#ammo + 1] = evo.cal[index] .. "=" .. tostring(evo.ammo[evo.cal[index]] or 0) end
    return "Evolution " .. tostring(q.id) .. " arch=" .. tostring(evo.arch) .. " stage=" .. tostring(evo.stage)
        .. " born=" .. tostring(evo.born) .. " last=" .. tostring(evo.last) .. " bonus=" .. tostring(evo.bonus)
        .. " rev=" .. tostring(evo.rev) .. " finds=" .. tostring(evo.finds)
        .. " cloth=[" .. table.concat(evo.cloth, ",") .. "] guns=[" .. table.concat(evo.guns, ",")
        .. "] tools=[" .. table.concat(evo.tools, ",") .. "] ammo{" .. table.concat(ammo, ",") .. "}"
        .. " med=" .. tostring(evo.med) .. " food=" .. tostring(evo.food) .. " lastFind=" .. tostring(evo.lastFind or "-")
        .. Evolution.describePlus(evo)
end

function Evolution.fastForward(q, days, hours)
    if type(q) ~= "table" or not Evolution.on() then return 0 end
    local evo = Evolution.ensure(q, hours)
    if evo == nil then return 0 end
    local add = math.max(0, math.min(400, math.floor(tonumber(days) or 0)))
    put(evo, "shift", (evo.shift or 0) + add)
    return Evolution.step(q, hours, add + Data.catchupDays)
end

function Evolution.reset()
    Plus.reset()
    Evolution.ops = 0
    Evolution.stats = {
        plans = 0, applied = 0, rollovers = 0, finds = 0, cloth = 0, guns = 0, tools = 0, med = 0, food = 0,
        ammoFound = 0, ammoSpent = 0, rounds = 0, resupplied = 0, redressed = 0, events = 0, refused = {},
    }
    Evolution.adapters = {}
end

return Evolution
