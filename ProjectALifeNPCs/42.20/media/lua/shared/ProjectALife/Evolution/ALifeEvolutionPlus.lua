require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Evolution/ALifeEvolutionData"
require "ProjectALife/Evolution/ALifeEvolutionTables"

ProjectALife = ProjectALife or {}

if ProjectALife.EvolutionPlus ~= nil then return ProjectALife.EvolutionPlus end

local Data = ProjectALife.EvolutionData

local Plus = { adapters = {}, nodes = {}, solo = {}, soloCount = 0, stats = {} }
ProjectALife.EvolutionPlus = Plus

function Plus.bump(key, amount)
    Plus.stats[key] = (Plus.stats[key] or 0) + (amount or 1)
end

function Plus.reset()
    Plus.stats, Plus.nodes, Plus.solo, Plus.soloCount, Plus.adapters = {}, {}, {}, 0, {}
end

function Plus.on(name)
    local evolution = ProjectALife.Evolution
    if evolution ~= nil and type(evolution.on) == "function" then return evolution.on(name) end
    local experiments = ProjectALife.Experiments
    if type(experiments) ~= "table" or type(experiments.enabled) ~= "function" then return false end
    return experiments.enabled(name) == true
end

function Plus.adapter(name)
    local evolution = ProjectALife.Evolution
    local fromEvolution = evolution ~= nil and evolution.adapters or nil
    if type(fromEvolution) == "table" and type(fromEvolution[name]) == "function" then return fromEvolution[name] end
    if type(Plus.adapters[name]) == "function" then return Plus.adapters[name] end
    return nil
end

function Plus.archOf(key)
    local arch = Data.archetypes[key]
    if Plus.on("evo2_tables") then return Data.views[key] or arch or Data.archetypes.generic end
    if arch == nil or arch.v2 == true then return Data.archetypes.generic end
    return arch
end

function Plus.clothRows(key)
    if Plus.on("evo2_tables") then
        local view = Data.views[key]
        if view ~= nil then return view.cloth end
        return Data.rowsByArch[key] or {}
    end
    local arch = Data.archetypes[key]
    if arch == nil or arch.v2 == true then return Data.rowsByArch.generic or {} end
    return Data.rowsByArch[key] or {}
end

function Plus.rowOn(row)
    return row.x2 ~= true or Plus.on("evo2_tables")
end

function Plus.meleeTier(id)
    local tier = Data.melee[id]
    if tier == nil and Plus.on("evo2_tables") then tier = Data.meleeV2[id] end
    return tier
end

function Plus.supplyList(kind)
    local base = Data.supplies[kind]
    if not Plus.on("evo2_tables") then return base end
    Data.supplyAll = Data.supplyAll or {}
    local list = Data.supplyAll[kind]
    if list == nil then
        list = {}
        for index = 1, #base do list[#list + 1] = base[index] end
        for _, id in ipairs(Data.extraSupplies[kind] or {}) do list[#list + 1] = id end
        Data.supplyAll[kind] = list
    end
    return list
end

function Plus.season(actor)
    local override = Plus.adapter("season")
    if override ~= nil then return override(actor) end
    local hydrator = ProjectALife.ProfileHydrator
    if type(hydrator) == "table" and type(hydrator.wardrobeSeason) == "function" then
        local season = hydrator.wardrobeSeason(type(actor) == "table" and actor or {}, nil)
        if type(season) == "string" then return season end
    end
    local seasons = ProjectALife.Seasons
    if type(seasons) == "table" and type(seasons.wardrobe) == "function" then
        local season = seasons.wardrobe()
        if type(season) == "string" then return season end
    end
    return nil
end

function Plus.wordFit(itemId, season)
    local text = tostring(itemId)
    local list = nil
    if season == "summer" then list = Data.coldWords elseif season == "winter" then list = Data.hotWords end
    if list == nil then return 1 end
    for index = 1, #list do
        if string.find(text, list[index], 1, true) ~= nil then return 0 end
    end
    return 1
end

function Plus.seasonFit(itemId, season)
    if season == nil then return 1 end
    local override = Plus.adapter("seasonFit")
    if override ~= nil then return override(itemId, season) end
    local master = ProjectALife.ClothingMaster
    if type(master) == "table" and type(master.get) == "function" then
        local item = master.get(itemId)
        if item ~= nil then
            local score = type(master.score) == "function" and master.score(itemId, season) or nil
            if score ~= nil and score <= 0 then return 0 end
            local mode = item.mode
            if mode == "winterOnly" and season ~= "winter" then return 0 end
            if mode == "warmOnly" and (season == "winter" or season == "autumn") then return 0 end
            if mode == "coolOnly" and season == "summer" then return 0 end
            return 1
        end
    end
    return Plus.wordFit(itemId, season)
end

function Plus.rowFit(row, season)
    if season == nil then return 1 end
    for _, part in ipairs(row.parts) do
        if Plus.seasonFit(part[2], season) == 0 then return 0 end
    end
    return 1
end

function Plus.slotOf(itemId, location)
    local override = Plus.adapter("slotOf")
    if override ~= nil then return override(itemId, location) end
    if type(location) ~= "string" or location == "" then
        local master = ProjectALife.ClothingMaster
        local item = type(master) == "table" and type(master.get) == "function" and master.get(itemId) or nil
        location = item ~= nil and item.location or nil
    end
    if type(location) ~= "string" then return nil end
    location = string.lower(location)
    location = (string.gsub(location, "^base:", ""))
    return Data.slotOfLocation[location]
end

function Plus.itemFacts(itemId)
    local override = Plus.adapter("itemFacts")
    if override ~= nil then return override(itemId) end
    local master = ProjectALife.ClothingMaster
    local item = type(master) == "table" and type(master.get) == "function" and master.get(itemId) or nil
    if item == nil then
        local modLoot = ProjectALife.ModLoot
        if modLoot ~= nil and type(modLoot.clothFacts) == "function" then
            local modWarm, modArmour = modLoot.clothFacts(itemId)
            if modWarm ~= nil then return modWarm, modArmour end
        end
        return 0, 0
    end
    local warm = tonumber(item.insulation) or 0
    local armour = ((tonumber(item.bite) or 0) + (tonumber(item.scratch) or 0) + (tonumber(item.bullet) or 0)) / 200
    return warm, math.min(1, armour)
end

function Plus.ownsItem(evo, itemId)
    for _, entry in ipairs(evo.found or {}) do
        if entry.item == itemId then return true end
    end
    for index = 1, #evo.cloth do
        local row = Data.rowIndex[evo.cloth[index]]
        if row ~= nil then
            for _, part in ipairs(row.parts) do
                if part[2] == itemId then return true end
            end
        end
    end
    return false
end

function Plus.coversSlot(evo, slot)
    for _, entry in ipairs(evo.found or {}) do
        if entry.slot == slot then return true end
    end
    for index = 1, #evo.cloth do
        local row = Data.rowIndex[evo.cloth[index]]
        if row ~= nil and row.group == slot then return true end
    end
    return false
end

function Plus.tasteScore(evo, itemId, season, location)
    local slot = Plus.slotOf(itemId, location)
    if slot == nil or Data.takeSlots[slot] ~= true then return 0, nil end
    if Plus.ownsItem(evo, itemId) then return 0, slot end
    local v2 = Data.v2
    local table_ = Data.taste[evo.arch] or Data.taste.generic
    local warm, armour = Plus.itemFacts(itemId)
    local score = 20 + (table_[slot] or 0)
    local cold = season == "winter" or season == "autumn"
    local warmSlot = Data.warmSlots[slot]
    if warmSlot ~= nil and cold then score = score + 30 * warmSlot * math.min(1, warm / 0.5) end
    local armourSlot = Data.protectiveSlots[slot]
    if armourSlot ~= nil then
        score = score + 28 * armourSlot * armour * (0.4 + 0.6 * math.min(1, (tonumber(evo.stage) or 0) / 4))
    end
    if not Plus.coversSlot(evo, slot) then score = score + 15 end
    if Plus.seasonFit(itemId, season) == 0 then score = score * v2.offSeasonWeight end
    return score, slot
end

function Plus.wants(evo, itemId, season, location)
    local score, slot = Plus.tasteScore(evo, itemId, season, location)
    return score >= Data.v2.takeScore, score, slot
end

function Plus.addFound(evo, slot, itemId, score)
    evo.found = evo.found or {}
    local list = evo.found
    if Plus.ownsItem(evo, itemId) then return false, "dup" end
    local entry = { slot = slot, item = itemId, v = math.floor(score) }
    if #list >= Data.v2.foundCap then
        local worst, worstScore = nil, math.huge
        for index = 1, #list do
            if (list[index].v or 0) < worstScore then worst, worstScore = index, list[index].v or 0 end
        end
        if worst == nil or entry.v <= worstScore + 5 then return false, "cap_found" end
        list[worst] = entry
    else
        list[#list + 1] = entry
    end
    evo.rev = (evo.rev or 1) + 1
    return true, "ok"
end

function Plus.foundRows(evo)
    local rows = {}
    for _, entry in ipairs(evo.found or {}) do
        if type(entry) == "table" and type(entry.slot) == "string" and type(entry.item) == "string" then
            rows[#rows + 1] = { group = entry.slot, parts = { { entry.slot, entry.item } }, w = 1, s = 0, id = "found:" .. entry.item, found = true }
        end
    end
    return rows
end

function Plus.pickRow(evolution, rows, seed, group)
    local foundRows = nil
    for index = 1, #rows do
        if rows[index].found == true then
            foundRows = foundRows or {}
            foundRows[#foundRows + 1] = rows[index]
        end
    end
    if foundRows ~= nil and evolution.unit(seed, "taken:" .. group) < 0.75 then
        return foundRows[evolution.pickIndex(seed, "pickf:" .. group, #foundRows)]
    end
    return rows[evolution.pickIndex(seed, "pick:" .. group, #rows)]
end

function Plus.gunScore(evo, id)
    local gun = Data.guns[id]
    if gun == nil then return -1 end
    local score = gun.tier * Data.v2.gunScoreTier
    if (tonumber(evo.ammo[gun.cal]) or 0) > 0 then score = score + Data.v2.gunScoreAmmo end
    return score
end

function Plus.calibreUsed(evo, cal)
    for index = 1, #evo.guns do
        local gun = Data.guns[evo.guns[index]]
        if gun ~= nil and gun.cal == cal then return true end
    end
    for _, base in ipairs(evo.bc or {}) do
        if base == cal then return true end
    end
    return false
end

function Plus.ensureBase(evo)
    if evo.bc ~= nil then return end
    evo.bc = {}
    for index = 1, #evo.cal do
        local cal = evo.cal[index]
        local explained = false
        for number = 1, #evo.guns do
            local gun = Data.guns[evo.guns[number]]
            if gun ~= nil and gun.cal == cal then explained = true end
        end
        if not explained then evo.bc[#evo.bc + 1] = cal end
    end
end

function Plus.pruneCalibres(evo)
    if not Plus.on("evo2_gunswap") then return 0 end
    Plus.ensureBase(evo)
    local removed = 0
    for index = #evo.cal, 1, -1 do
        local cal = evo.cal[index]
        if not Plus.calibreUsed(evo, cal) then
            table.remove(evo.cal, index)
            evo.ammo[cal] = nil
            removed = removed + 1
        end
    end
    if removed > 0 then
        Plus.bump("calDropped", removed)
        evo.rev = (evo.rev or 1) + 1
    end
    return removed
end

function Plus.addGun(evolution, q, evo, id, by, tag)
    local gun = Data.guns[id]
    if gun == nil then return false, "unknown_gun" end
    if evolution.ownsGun(evo, id) then return false, "dup" end
    local at = #evo.guns + 1
    if #evo.guns >= Data.caps.guns then
        if not Plus.on("evo2_gunswap") then return false, "cap_guns" end
        local worst, worstScore = nil, math.huge
        for index = 1, #evo.guns do
            local score = Plus.gunScore(evo, evo.guns[index])
            if score < worstScore then worst, worstScore = index, score end
        end
        if worst == nil or Plus.gunScore(evo, id) < worstScore + Data.v2.swapMargin then
            Plus.bump("gunDiscard")
            return false, "cap_guns_worse"
        end
        at = worst
        Plus.bump("gunSwaps")
    end
    local previous, previousBy = evo.guns[at], evo.gunBy[at]
    evo.guns[at] = id
    evo.gunBy[at] = by or evolution.ownerSeed(q, evo, tag .. ":gun")
    local tracked = evolution.track(evo, gun.cal)
    if not tracked and Plus.pruneCalibres(evo) > 0 then tracked = evolution.track(evo, gun.cal) end
    if not tracked then
        evo.guns[at], evo.gunBy[at] = previous, previousBy
        return false, "cap_calibres"
    end
    evo.rev = (evo.rev or 1) + 1
    evolution.grantRounds(evo, gun.cal, evolution.pickupRounds(gun.cal, evo.seed, tag .. ":gunammo"))
    Plus.pruneCalibres(evo)
    return true, "ok"
end

function Plus.addTool(evolution, q, evo, id, by, tag)
    local tier = Plus.meleeTier(id)
    if tier == nil then return false, "unknown_tool" end
    if evolution.ownsTool(evo, id) then return false, "dup" end
    local at = #evo.tools + 1
    if #evo.tools >= Data.caps.tools then
        local worst, worstTier = nil, math.huge
        for index = 1, #evo.tools do
            local held = Plus.meleeTier(evo.tools[index]) or 0
            if held < worstTier then worst, worstTier = index, held end
        end
        if worst == nil or tier <= worstTier then return false, "cap_tools_worse" end
        at = worst
    end
    evo.tools[at] = id
    evo.toolBy[at] = by or evolution.ownerSeed(q, evo, tag .. ":tool")
    evo.rev = (evo.rev or 1) + 1
    return true, "ok"
end

function Plus.betterGun(evolution, evo, gun, id, currentId)
    local currentTier = evolution.tierOf(currentId)
    if gun.tier > currentTier then return true end
    if gun.tier < currentTier or not Plus.on("evo2_gunswap") then return false end
    local current = Data.guns[currentId]
    if current == nil or current.cal == gun.cal or currentId == id then return false end
    for index = 1, #evo.cal do
        if evo.cal[index] == gun.cal then
            return evolution.unit(evo.seed, "swap:" .. id) < 0.5
        end
    end
    return false
end

function Plus.calOfAmmoItem(itemId)
    for cal, row in pairs(Data.calibres) do
        if row.loose == itemId or row.box == itemId then return cal end
    end
    return nil
end

function Plus.looted(evo)
    evo.lt = evo.lt or { c = 0, g = 0, t = 0, a = 0, m = 0, f = 0, b = 0 }
    return evo.lt
end

function Plus.addCarry(evo, itemId, kind, by)
    evo.carry = evo.carry or {}
    local capKind = Data.extraCap[kind] or 2
    local count = 0
    for _, entry in ipairs(evo.carry) do
        if entry.kind == kind then count = count + 1 end
        if entry.item == itemId and entry.by == by then
            entry.n = math.min(3, (entry.n or 1) + 1)
            return true
        end
    end
    if count >= capKind + (evo.bags or 0) or #evo.carry >= 8 then return false, "cap_carry" end
    evo.carry[#evo.carry + 1] = { item = itemId, kind = kind, n = 1, by = by }
    evo.rev = (evo.rev or 1) + 1
    return true
end

function Plus.carryExtra(evolution, plan, evo, memory, info)
    if type(evo.carry) ~= "table" or #evo.carry == 0 then return end
    local me = tostring(memory.identitySeed or "")
    local extra = {}
    for _, row in ipairs(type(plan.extraItems) == "table" and plan.extraItems or {}) do extra[#extra + 1] = row end
    local added = 0
    for _, entry in ipairs(evo.carry) do
        local mine = entry.by == nil or entry.by == "" or entry.by == me
        if mine and evolution.known(entry.item) then
            extra[#extra + 1] = { itemType = entry.item, count = math.max(1, math.min(3, tonumber(entry.n) or 1)) }
            added = added + 1
        end
    end
    if added > 0 then
        plan.extraItems = extra
        info.carried = (info.carried or 0) + added
    end
end

function Plus.takeSupply(evo, spec)
    local kind = spec.kind
    local ok, reason = Plus.addCarry(evo, spec.item, kind, spec.by)
    return ok == true, reason or "ok"
end

function Plus.absorb(evolution, q, evo, spec, hours)
    local kind = spec.kind
    local lt = Plus.looted(evo)
    local ok, reason = false, "unknown_kind"
    if kind == "cloth" then
        local season = spec.season
        local wanted, score, slot = Plus.wants(evo, spec.item, season, spec.location)
        if Plus.ownsItem(evo, spec.item) then
            ok, reason = false, "dup"
        elseif slot == nil then
            ok, reason = false, "no_slot"
        elseif not wanted and spec.force ~= true then
            ok, reason = false, "not_wanted"
        else
            ok, reason = Plus.addFound(evo, slot, spec.item, score)
        end
        if ok then lt.c = lt.c + 1 end
    elseif kind == "gun" then
        ok, reason = Plus.addGun(evolution, q, evo, spec.item, spec.by, "loot:" .. tostring(evo.finds))
        if ok then lt.g = lt.g + 1 end
    elseif kind == "tool" then
        ok, reason = Plus.addTool(evolution, q, evo, spec.item, spec.by, "loot:" .. tostring(evo.finds))
        if ok then lt.t = lt.t + 1 end
    elseif kind == "ammo" then
        local rounds = math.max(0, math.floor(tonumber(spec.rounds) or 0))
        lt.a = lt.a + rounds
        ok, reason = rounds > 0, rounds > 0 and "ok" or "no_rounds"
    elseif kind == "med" or kind == "food" then
        ok, reason = Plus.takeSupply(evo, spec)
        if ok then
            if kind == "med" then lt.m = lt.m + 1 else lt.f = lt.f + 1 end
        end
    elseif kind == "bag" then
        if (evo.bags or 0) < Data.v2.bagCap then
            evo.bags = (evo.bags or 0) + 1
            lt.b = lt.b + 1
            ok, reason = true, "ok"
        else
            ok, reason = false, "cap_bags"
        end
    end
    if ok then
        Plus.bump("lootEvents")
        Plus.bump("loot_" .. kind)
        local room = Data.v2.lootBonusCap - (tonumber(evo.lb) or 0)
        if room > 0 then
            local add = math.min(Data.v2.lootStageBonus, room)
            evo.lb = (tonumber(evo.lb) or 0) + add
            evo.bonus = math.min(Data.bonusCap, (tonumber(evo.bonus) or 0) + add)
        end
        evolution.refresh(evo, evolution.dayOf(hours), q)
    else
        Plus.bump("lootRefused")
        evolution.refuse("loot_" .. tostring(reason))
    end
    return ok, reason
end

function Plus.floorStage(today)
    local stage = 0
    for index = 1, #Data.v2.baselineDays do
        if today >= Data.v2.baselineDays[index] then stage = index end
    end
    return math.min(stage, Data.v2.baselineCap)
end

function Plus.rollStage(index)
    for stage = 1, #Data.v2.baselineRolls do
        if index <= Data.v2.baselineRolls[stage] then return stage end
    end
    return #Data.v2.baselineRolls
end

function Plus.applyBaseline(evolution, q, evo, today)
    if not Plus.on("evo2_baseline") then return false end
    local stage = Plus.floorStage(today)
    if stage <= (tonumber(evo.floor) or 0) then return false end
    local need = Data.stagePoints[stage]
    local shift = tonumber(evo.shift) or 0
    local have = (today + shift) - evo.born + math.min(evo.bonus, Data.bonusCap)
    if have < need then
        shift = shift + (need - have)
        evo.shift = shift
    end
    local target = Data.v2.baselineRolls[stage]
    if evo.bk == nil and (tonumber(evo.finds) or 0) > 0 then
        evo.bk = target
    end
    local from = (tonumber(evo.bk) or 0) + 1
    for index = from, target do
        evolution.roll(q, evo, 0, 300 + index, Plus.rollStage(index), nil)
    end
    evo.bk = math.max(tonumber(evo.bk) or 0, target)
    evo.floor = stage
    evo.last = math.max(evo.last, today + shift)
    evolution.refresh(evo, today, q)
    Plus.bump("baselines")
    return true
end

function Plus.onInit(evolution, q, evo, today)
    if Plus.on("evo2_gunswap") then Plus.ensureBase(evo) end
    if Plus.on("evo2_baseline") then Plus.applyBaseline(evolution, q, evo, today) end
end

function Plus.daily(evolution, q, evo, hours)
    if Plus.on("evo2_gunswap") then Plus.pruneCalibres(evo) end
    if Plus.on("evo2_baseline") and (tonumber(evo.floor) or 0) < Plus.floorStage(evolution.dayOf(hours)) then
        Plus.applyBaseline(evolution, q, evo, evolution.dayOf(hours))
    end
end

function Plus.lazyInit(squad, hours)
    local evolution = ProjectALife.Evolution
    if evolution == nil or type(squad) ~= "table" or squad.evo ~= nil or not evolution.on() then return nil end
    local evo = evolution.ensure(squad, hours)
    local ledger = ProjectALife.SquadLedger
    if type(ledger) == "table" then ledger.dirty = true end
    return evo
end

function Plus.soloSeed(actor)
    local memory = type(actor.memory) == "table" and actor.memory or {}
    return tostring(memory.identitySeed or actor.uid or "?")
end

function Plus.soloWorld()
    local override = Plus.adapter("worldHours")
    if override ~= nil then return override() end
    if type(getGameTime) ~= "function" then return 0 end
    local time = getGameTime()
    if time == nil or type(time.getWorldAgeHours) ~= "function" then return 0 end
    return tonumber(time:getWorldAgeHours()) or 0
end

function Plus.soloOf(evolution, actor)
    if type(actor) ~= "table" or not Plus.on("evo2_solo") then return nil end
    local memory = type(actor.memory) == "table" and actor.memory or nil
    if memory == nil then return nil end
    local hours = Plus.soloWorld()
    local today = evolution.dayOf(hours)
    local stored = memory.evo
    if type(stored) == "table" then
        local q = { id = "solo:" .. tostring(actor.uid), members = { { identitySeed = Plus.soloSeed(actor), profileId = actor.profileId } }, evo = stored }
        if Plus.on("evo2_baseline") and (tonumber(stored.floor) or 0) < Plus.floorStage(today) then
            Plus.applyBaseline(evolution, q, stored, today)
        end
        return stored, q
    end
    local key = tostring(actor.uid or Plus.soloSeed(actor))
    local cached = Plus.solo[key]
    if cached ~= nil and cached.day == today then return cached.evo, cached.q end
    local q = { id = "solo:" .. key, factionId = actor.factionId, members = { { identitySeed = Plus.soloSeed(actor), profileId = actor.profileId } }, foundedHours = hours }
    local evo = evolution.init(q, today)
    if evo == nil then return nil end
    evo.solo = true
    if Plus.soloCount >= Data.v2.soloCache then Plus.solo, Plus.soloCount = {}, 0 end
    if Plus.solo[key] == nil then Plus.soloCount = Plus.soloCount + 1 end
    Plus.solo[key] = { day = today, evo = evo, q = q }
    Plus.bump("soloMade")
    return evo, q
end

function Plus.behaviour(evo)
    local spec = Data.behaviour[evo.arch] or Data.behaviour.generic
    local scale = Data.behaviourStageScale[tonumber(evo.stage) or 0] or 0
    return spec, scale
end

function Plus.fightShift(evolution, actor)
    if not Plus.on("evo2_behaviour") then return 0 end
    local evo = evolution.groupOf(actor)
    if evo == nil then return 0 end
    local spec, scale = Plus.behaviour(evo)
    local shift = spec.bold * scale
    if evo.dry == true and Plus.on("evo2_ammosource") then shift = shift - 0.2 * (spec.dry or 1) end
    local limit = Data.v2.maxFightShift
    return math.max(-limit, math.min(limit, shift))
end

function Plus.scavScale(evolution, actor)
    if not Plus.on("evo2_behaviour") then return 1 end
    local evo = evolution.groupOf(actor)
    if evo == nil then return 1 end
    local spec, scale = Plus.behaviour(evo)
    return 1 - spec.scav * scale
end

function Plus.coverScale(evolution, actor)
    if not Plus.on("evo2_behaviour") then return 1 end
    local evo = evolution.groupOf(actor)
    if evo == nil or (tonumber(evo.stage) or 0) < 4 then return 1 end
    local spec, scale = Plus.behaviour(evo)
    return 1 - 0.5 * spec.cover * scale
end

function Plus.wantsShift(q)
    if not Plus.on("evo2_behaviour") or type(q) ~= "table" or type(q.evo) ~= "table" then return 0 end
    local spec, scale = Plus.behaviour(q.evo)
    return (spec.patrol + 0.5 * spec.scav) * scale
end

function Plus.markDry(evo, dry)
    if dry == true then
        if evo.dry ~= true then Plus.bump("dryMarks") end
        evo.dry = true
    elseif evo.dry == true then
        evo.dry = nil
    end
end

function Plus.friendly(a, b)
    local override = Plus.adapter("friendly")
    if override ~= nil then return override(a, b) == true end
    if a.factionId ~= nil and a.factionId == b.factionId then return true end
    local catalog, rules = ProjectALife.Catalog, ProjectALife.FactionSpawnRules
    if type(catalog) ~= "table" or type(catalog.faction) ~= "function" or type(rules) ~= "table" or type(rules.blocOf) ~= "function" then
        return false
    end
    local fa, fb = catalog.faction(a.factionId), catalog.faction(b.factionId)
    if type(fa) ~= "table" or type(fb) ~= "table" then return false end
    if type(rules.hostile) == "function" and (rules.hostile(fa) == true or rules.hostile(fb) == true) then return false end
    local ba, bb = rules.blocOf(fa), rules.blocOf(fb)
    return ba ~= nil and ba == bb and Data.v2.friendBlocs[ba] ~= nil
end

function Plus.squadOf(id)
    local override = Plus.adapter("peek")
    if override ~= nil then return override(id) end
    local ledger = ProjectALife.SquadLedger
    if type(ledger) == "table" and type(ledger.peek) == "function" then return ledger.peek(id) end
    return nil
end

function Plus.trade(evolution, from, to, hours)
    local fe, te = from.evo, to.evo
    if type(fe) ~= "table" or type(te) ~= "table" then return 0 end
    local v2 = Data.v2
    local moved = 0
    local fm = math.max(1, #from.members)
    local tm = math.max(1, #to.members)
    for index = 1, #fe.cal do
        local cal = fe.cal[index]
        local row = Data.calibres[cal]
        local tracked = false
        for number = 1, #te.cal do
            if te.cal[number] == cal then tracked = true end
        end
        if row ~= nil and tracked then
            local keep = math.floor(row.want * fm * v2.shareKeepAmmo)
            local surplus = (tonumber(fe.ammo[cal]) or 0) - keep
            local lack = math.floor(row.want * tm * 0.5) - (tonumber(te.ammo[cal]) or 0)
            local give = math.min(surplus, lack, v2.shareAmmoMax)
            if give > 0 then
                local taken = evolution.draw(fe, cal, give)
                evolution.stats.rounds = evolution.stats.rounds - taken
                local added = evolution.grantRounds(te, cal, taken)
                evolution.stats.ammoFound = evolution.stats.ammoFound - added
                moved = moved + added
                Plus.bump("shareAmmo", added)
            end
        end
    end
    for _, kind in ipairs({ "med", "food" }) do
        local surplus = (tonumber(fe[kind]) or 0) - v2.shareKeepSupply * fm
        local lack = 2 - (tonumber(te[kind]) or 0)
        local give = math.min(surplus, lack, v2.shareSupplyMax)
        if give > 0 and (tonumber(te[kind]) or 0) + give <= Data.caps[kind] then
            fe[kind] = fe[kind] - give
            te[kind] = te[kind] + give
            moved = moved + give
            Plus.bump("shareSupply", give)
        end
    end
    if moved > 0 then
        fe.shareAt, te.shareAt = hours, hours
        fe.rev, te.rev = (fe.rev or 1) + 1, (te.rev or 1) + 1
        Plus.bump("shares")
    end
    return moved
end

function Plus.meet(evolution, q, hours)
    if not Plus.on("evo2_sharing") or type(q) ~= "table" or type(q.evo) ~= "table" then return 0 end
    local node = q.nodeId
    if node == nil or q.state == "wiped" then return 0 end
    local slots = Plus.nodes[node]
    if slots == nil then
        slots = {}
        Plus.nodes[node] = slots
    end
    local fresh = Data.v2.nodeFreshHours
    local total = 0
    local mine = nil
    for index = #slots, 1, -1 do
        local slot = slots[index]
        if hours - slot.h > fresh then
            table.remove(slots, index)
        elseif slot.id == q.id then
            mine = slot
        else
            local other = Plus.squadOf(slot.id)
            if type(other) == "table" and type(other.evo) == "table" and other.nodeId == node and other.state ~= "wiped"
                    and hours - (tonumber(q.evo.shareAt) or -1000) >= Data.v2.shareHours
                    and hours - (tonumber(other.evo.shareAt) or -1000) >= Data.v2.shareHours
                    and Plus.friendly(q, other) then
                local gave = Plus.trade(evolution, q, other, hours)
                if gave == 0 then gave = Plus.trade(evolution, other, q, hours) end
                total = total + gave
            end
        end
    end
    if mine ~= nil then
        mine.h = hours
    elseif #slots < Data.v2.nodeSlots then
        slots[#slots + 1] = { id = q.id, h = hours }
    end
    return total
end

function Plus.statsText()
    local keys = {}
    for key in pairs(Plus.stats) do keys[#keys + 1] = key end
    table.sort(keys)
    local parts = {}
    for _, key in ipairs(keys) do parts[#parts + 1] = key .. "=" .. tostring(Plus.stats[key]) end
    if #parts == 0 then return "none" end
    return table.concat(parts, ",")
end

return Plus
