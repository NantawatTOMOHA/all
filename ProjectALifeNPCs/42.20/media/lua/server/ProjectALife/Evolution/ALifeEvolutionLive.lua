require "ProjectALife/Evolution/ALifeEvolution"
require "ProjectALife/Core/ALifeLeakSweep"

ProjectALife = ProjectALife or {}

local Live = {
    seen = setmetatable({}, { __mode = "k" }),
    lastRedressMs = -1000000,
    seasonAtMs = -1000000,
    seasonName = nil,
    adapters = {},
    soloPending = 0,
    soloFullEvery = 8,
    metrics = { ticks = 0, topUps = 0, redressFailed = 0, redressBusy = 0, mutateFailed = 0, soloSaved = 0, soloSaveFailed = 0 },
}
ProjectALife.EvolutionLive = Live
if ProjectALife.LeakSweep ~= nil and ProjectALife.Experiments.enabled("audfix_a15_sweep") then ProjectALife.LeakSweep.add(Live, "seen") end

function Live.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Live.worldHours()
    if type(getGameTime) ~= "function" then return 0 end
    local time = getGameTime()
    if time == nil or type(time.getWorldAgeHours) ~= "function" then return 0 end
    return tonumber(time:getWorldAgeHours()) or 0
end

function Live.ask(object, method, ...)
    if object == nil or type(object[method]) ~= "function" then return nil end
    return object[method](object, ...)
end

function Live.mutate(squadId, mutation)
    local evolution = ProjectALife.Evolution
    local peek = evolution ~= nil and evolution.adapters.peek or nil
    if type(peek) == "function" and ProjectALife.SquadLedger.peek ~= peek then
        local held = peek(squadId)
        if held == nil then return false end
        return pcall(mutation, held)
    end
    local ledger = ProjectALife.SquadLedger
    if type(ledger) ~= "table" or type(ledger.peek) ~= "function" or type(ledger.update) ~= "function" then return false end
    local squad = ledger.peek(squadId)
    if squad == nil then return false end
    local updated = ledger.update(squadId, squad.revision, mutation, true)
    if updated ~= true then
        Live.metrics.mutateFailed = Live.metrics.mutateFailed + 1
        return false
    end
    return true
end

function Live.isSolo(squad)
    return type(squad) == "table" and type(squad.id) == "string" and string.sub(squad.id, 1, 5) == "solo:"
end

function Live.copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = Live.copy(item) end
    return result
end

function Live.persistSolo(actor, evo)
    local registry = ProjectALife.ActorRegistry
    if type(actor) ~= "table" or actor.uid == nil or type(registry) ~= "table" or type(registry.update) ~= "function" then
        Live.metrics.soloSaveFailed = Live.metrics.soloSaveFailed + 1
        return false
    end
    local record = type(registry.peek) == "function" and registry.peek(actor.uid) or nil
    if type(record) ~= "table" then
        Live.metrics.soloSaveFailed = Live.metrics.soloSaveFailed + 1
        return false
    end
    local saved = Live.copy(evo)
    local function write(entry)
        entry.memory = type(entry.memory) == "table" and entry.memory or {}
        entry.memory.evo = saved
    end
    Live.soloPending = Live.soloPending + 1
    local updated
    if type(registry.updateTransient) == "function" and Live.soloPending < Live.soloFullEvery then
        updated = registry.updateTransient(actor.uid, record.revision, write)
    else
        updated = registry.update(actor.uid, record.revision, write)
        if updated ~= nil then Live.soloPending = 0 end
    end
    if updated == nil then
        Live.metrics.soloSaveFailed = Live.metrics.soloSaveFailed + 1
        return false
    end
    if type(actor.memory) == "table" then actor.memory.evo = saved end
    Live.metrics.soloSaved = Live.metrics.soloSaved + 1
    return true
end

function Live.edit(squad, mutation, actor)
    if Live.isSolo(squad) then
        local ok = pcall(mutation, squad)
        if ok and actor ~= nil then Live.persistSolo(actor, squad.evo) end
        return ok
    end
    return Live.mutate(squad.id, mutation)
end

function Live.dirty(item, entry)
    local amount = tonumber(entry.evoDirt) or 0
    if amount <= 0 or item == nil then return false end
    local wear = ProjectALife.LootWear
    local get, set
    if wear ~= nil and type(wear.dirtApi) == "function" then get, set = wear.dirtApi(item)
    elseif type(item.setDirtyness) == "function" and type(item.getDirtyness) == "function" then get, set = "getDirtyness", "setDirtyness" end
    if get == nil then return false end
    local target = math.min(100, amount * 100)
    if (tonumber(item[get](item)) or 0) < target then item[set](item, target) end
    return true
end

function Live.firearms(shell)
    local weapons = ProjectALife.Weapons
    local magazines = ProjectALife.MagazineState
    local list = {}
    if type(weapons) ~= "table" or type(magazines) ~= "table" then return list end
    local items = Live.ask(Live.ask(shell, "getInventory"), "getItems")
    local count = items ~= nil and tonumber(Live.ask(items, "size")) or 0
    for index = 0, count - 1 do
        local item = items:get(index)
        if Live.ask(item, "IsWeapon") == true and magazines.maximum(item) > 0 then
            local slot = weapons.slot(item)
            if slot == "primary" or slot == "secondary" then list[#list + 1] = { item = item, slot = slot } end
        end
    end
    return list
end

function Live.load(shell, row, rounds)
    local magazines, weapons = ProjectALife.MagazineState, ProjectALife.Weapons
    local capacity, loaded = magazines.maximum(row.item), magazines.current(row.item)
    local fill = math.min(math.max(0, capacity - loaded), rounds)
    if fill > 0 then
        if magazines.feed(row.item) == "detachable" and type(row.item.setContainsClip) == "function" then
            row.item:setContainsClip(true)
        end
        magazines.setLoaded(row.item, loaded + fill)
    end
    if rounds - fill > 0 then weapons.addReserve(shell, row.slot, rounds - fill) end
    return rounds
end

function Live.flat(ax, ay, bx, by)
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

function Live.atSource(shell, actor, squad)
    if type(Live.adapters.atSource) == "function" then return Live.adapters.atSource(shell, actor, squad) == true end
    if Live.isSolo(squad) then return false end
    local v2 = ProjectALife.EvolutionData.v2
    local memory = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or {}
    if memory.vehicleCrew ~= nil and Live.ask(shell, "getVehicle") ~= nil then return true end
    local sx, sy = Live.ask(shell, "getX"), Live.ask(shell, "getY")
    if sx == nil or sy == nil then return false end
    local graph = ProjectALife.RoadGraph
    local node = type(graph) == "table" and type(graph.nodes) == "table" and squad.homeNodeId ~= nil and graph.nodes[squad.homeNodeId] or nil
    if type(node) == "table" and node.x ~= nil and Live.flat(sx, sy, node.x, node.y) <= v2.sourceRadius then return true end
    local registry = ProjectALife.OutpostRegistry
    if squad.homeOutpostId ~= nil and type(registry) == "table" and type(registry.read) == "function" then
        local site = registry.read(squad.homeOutpostId)
        if type(site) == "table" and site.x ~= nil and Live.flat(sx, sy, site.x, site.y) <= v2.sourceRadius then return true end
    end
    return false
end

function Live.resupplyShell(shell, actor, mode)
    local Evolution = ProjectALife.Evolution
    if Evolution == nil or not Evolution.on("evolution_ammo") then return 0 end
    local evo, squad = Evolution.groupOf(actor)
    local magazines, weapons = ProjectALife.MagazineState, ProjectALife.Weapons
    if evo == nil or #evo.cal == 0 or type(magazines) ~= "table" or type(weapons) ~= "table" then return 0 end
    if Evolution.ammoTotal(evo) <= 0 or magazines.isInfinite(shell) == true then return 0 end
    local Data, Plus = ProjectALife.EvolutionData, ProjectALife.EvolutionPlus
    local gated = mode == "live" and Plus.on("evo2_ammosource")
    local share = 1
    if gated then
        local row = Live.seen[shell]
        local now = Live.nowMs()
        if row ~= nil and now < (row.refillMs or 0) then return 0 end
        if not Live.atSource(shell, actor, squad) then
            Plus.bump("refillRefused")
            return 0
        end
        if row ~= nil then row.refillMs = now + Data.v2.refillGapMs end
        share = Data.v2.refillShare
    end
    local moved = 0
    for _, row in ipairs(Live.firearms(shell)) do
        local cal = weapons.roundKey(row.item)
        local entry = cal ~= nil and Data.calibres[cal] or nil
        if entry ~= nil and (tonumber(evo.ammo[cal]) or 0) > 0 then
            local capacity = magazines.maximum(row.item)
            local have = magazines.current(row.item) + magazines.reserve(shell, row.slot, row.item)
            local need = capacity + entry.want - have
            if gated and need > 0 then need = math.max(1, math.ceil(need * share)) end
            if need > 0 then
                local taken = 0
                Live.edit(squad, function(q) taken = Evolution.draw(q.evo, cal, need) end)
                if taken > 0 then
                    Live.load(shell, row, taken)
                    moved = moved + taken
                    Live.metrics.topUps = Live.metrics.topUps + 1
                    if gated then Plus.bump("refillOk") end
                end
            end
        end
    end
    if moved > 0 then Evolution.stats.resupplied = Evolution.stats.resupplied + 1 end
    return moved
end

function Live.roundsOf(shell)
    local magazines = ProjectALife.MagazineState
    local total, wanted = 0, 0
    for _, row in ipairs(Live.firearms(shell)) do
        total = total + magazines.current(row.item) + magazines.reserve(shell, row.slot, row.item)
        wanted = wanted + 1
    end
    return total, wanted
end

function Live.stashFor(shell, evo)
    local weapons = ProjectALife.Weapons
    local total = 0
    for _, row in ipairs(Live.firearms(shell)) do
        local cal = weapons.roundKey(row.item)
        if cal ~= nil then total = total + (tonumber(evo.ammo[cal]) or 0) end
    end
    return total
end

function Live.trackSpend(shell, evo, row)
    local Plus = ProjectALife.EvolutionPlus
    local total, guns = Live.roundsOf(shell)
    if guns == 0 then return end
    local previous = row.rounds
    row.rounds = total
    if previous ~= nil and total < previous then
        local spent = previous - total
        evo.spent = (tonumber(evo.spent) or 0) + spent
        Plus.bump("liveSpent", spent)
    end
    local low = ProjectALife.EvolutionData.v2.dryRounds
    if total < low * guns and Live.stashFor(shell, evo) <= 0 then
        Plus.markDry(evo, true)
    elseif total >= low * guns * 2 or Live.stashFor(shell, evo) > 0 then
        Plus.markDry(evo, false)
    end
end

function Live.weaponItems(shell)
    local inventory = Live.ask(shell, "getInventory")
    local items = Live.ask(inventory, "getItems")
    local list = {}
    local count = items ~= nil and tonumber(Live.ask(items, "size")) or 0
    for index = 0, count - 1 do
        local item = items:get(index)
        if Live.ask(item, "IsWeapon") == true then list[#list + 1] = item end
    end
    return inventory, list
end

function Live.ensureWeapons(shell, plan, actor)
    local Evolution = ProjectALife.Evolution
    local info = type(plan) == "table" and plan.evo or nil
    if info == nil or info.gun == nil or info.gunSlot == nil then return false end
    local gun = ProjectALife.EvolutionData.guns[info.gun]
    local weapons, magazines = ProjectALife.Weapons, ProjectALife.MagazineState
    if gun == nil or type(weapons) ~= "table" or type(magazines) ~= "table" then return false end
    local record = actor ~= nil and Evolution.groupOf(actor) or nil
    local inventory, list = Live.weaponItems(shell)
    if inventory == nil or type(inventory.AddItem) ~= "function" or type(inventory.Remove) ~= "function" then return false end
    local replaced, occupied = nil, false
    for _, item in ipairs(list) do
        local full = tostring(Live.ask(item, "getFullType"))
        if full == info.gun then return false end
        if weapons.slot(item) == info.gunSlot then
            occupied = true
            local better = Evolution.tierOf(full) < gun.tier
            if not better and record ~= nil then
                better = ProjectALife.EvolutionPlus.betterGun(Evolution, record, gun, info.gun, full)
            end
            if better then replaced = item end
        end
    end
    if occupied and replaced == nil then return false end
    local created = inventory:AddItem(info.gun)
    if created == nil or Live.ask(created, "IsWeapon") ~= true then
        if created ~= nil then inventory:Remove(created) end
        return false
    end
    local oldCal = replaced ~= nil and weapons.roundKey(replaced) or nil
    if replaced ~= nil then inventory:Remove(replaced) end
    local data = Live.ask(created, "getModData")
    if type(data) == "table" then data.ProjectALifeWeaponSlot = info.gunSlot end
    local hydrator = ProjectALife.ProfileHydrator
    if type(hydrator) == "table" and type(hydrator.issueCondition) == "function" and type(plan.drop) == "table" then
        hydrator.issueCondition(created, plan.drop.weaponCondition)
    end
    if Evolution.on("evolution_ammo") then
        local shellData = Live.ask(shell, "getModData")
        if oldCal ~= nil and oldCal ~= weapons.roundKey(created) and type(shellData) == "table" then
            shellData[info.gunSlot == "secondary" and "ProjectALifeSecondaryAmmoUnits" or "ProjectALifePrimaryAmmoUnits"] = 0
        end
        magazines.setLoaded(created, 0)
    else
        magazines.initialize(shell, created, info.gunSlot, 1, "magazines")
    end
    local death = ProjectALife.DeathInventory
    if type(death) == "table" then
        death.clear(shell)
        local _, fresh = Live.weaponItems(shell)
        for _, item in ipairs(fresh) do death.add(shell, item) end
    end
    if info.gunSlot == "primary" then weapons.select(shell, created, "primary") end
    Evolution.stats.armed = (Evolution.stats.armed or 0) + 1
    return true
end

function Live.seasonNow(actor, now)
    local Plus = ProjectALife.EvolutionPlus
    if not Plus.on("evo2_season") then return nil end
    if now - Live.seasonAtMs < 10000 and Live.seasonName ~= nil then return Live.seasonName end
    Live.seasonAtMs = now
    Live.seasonName = Plus.season(actor)
    return Live.seasonName
end

function Live.catchup(actor, squad)
    local Evolution, Plus = ProjectALife.Evolution, ProjectALife.EvolutionPlus
    if not Plus.on("evo2_nearplayer") or Live.isSolo(squad) then return false end
    local Data = ProjectALife.EvolutionData
    local hours = Live.worldHours()
    local record = squad.evo
    if type(record) ~= "table" or hours - (tonumber(record.nearAt) or -1000000) < Data.v2.nearCatchupGapHours then return false end
    local done = Live.mutate(squad.id, function(q)
        Evolution.step(q, hours, Data.catchupDays)
        local evo = q.evo
        if type(evo) ~= "table" then return end
        local today = Evolution.dayOf(hours)
        local stage = Evolution.stageFor(evo, today)
        for index = 1, Data.v2.nearCatchupRolls do
            Evolution.roll(q, evo, today, 400 + index, stage, nil)
        end
        evo.nearAt = hours
        Evolution.refresh(evo, today, q)
    end)
    if done then Plus.bump("catchups") end
    return done
end

function Live.afterHydrate(shell, actor, plan)
    local Evolution = ProjectALife.Evolution
    if Evolution == nil or not Evolution.on() then return false end
    local evo, squad = Evolution.groupOf(actor)
    if evo == nil then return false end
    local now = Live.nowMs()
    Live.seen[shell] = { rev = evo.rev, nextMs = now + ProjectALife.EvolutionData.liveGapMs, season = Live.seasonNow(actor, now) }
    if Evolution.on("evolution_visual") then Live.ensureWeapons(shell, plan, actor) end
    Live.resupplyShell(shell, actor, "hydrate")
    Live.catchup(actor, squad)
    return true
end

function Live.redress(actor, shell, state, now, row, evo)
    local hydrator = ProjectALife.ProfileHydrator
    if type(hydrator) ~= "table" or type(hydrator.plan) ~= "function" or type(hydrator.redress) ~= "function" then return false end
    if now - Live.lastRedressMs < ProjectALife.EvolutionData.liveBudgetMs then return false end
    if hydrator.wardrobeBusy(actor, state, now) then
        Live.metrics.redressBusy = Live.metrics.redressBusy + 1
        return false
    end
    local fence = ProjectALife.AIFence
    if fence ~= nil and type(fence.drivesBody) == "function" and fence.drivesBody(shell) ~= true then return false end
    if hydrator.wardrobeWatched(shell) then return false end
    local ident = hydrator.dressIdent[shell]
    local plan = hydrator.plan(actor)
    if ident == nil or type(plan) ~= "table" or type(plan.clothing) ~= "table" or #plan.clothing == 0 then
        row.rev = evo.rev
        return false
    end
    Live.lastRedressMs = now
    if hydrator.dressList[shell] == hydrator.dressSignature(ident.uid, ident.seed, plan.clothing) then
        row.rev = evo.rev
        return false
    end
    if hydrator.redress(shell, plan.clothing, ident) ~= true then
        Live.metrics.redressFailed = Live.metrics.redressFailed + 1
        row.fails = (row.fails or 0) + 1
        if row.fails >= 3 then
            row.rev, row.fails = evo.rev, 0
        end
        return false
    end
    row.rev = evo.rev
    ProjectALife.Evolution.stats.redressed = ProjectALife.Evolution.stats.redressed + 1
    return true
end

function Live.liveTick(actor, shell, state, now)
    local Evolution = ProjectALife.Evolution
    if Evolution == nil or shell == nil then return false end
    local row = Live.seen[shell]
    if row == nil then return false end
    if now < row.nextMs then return false end
    row.nextMs = now + ProjectALife.EvolutionData.liveGapMs
    if not Evolution.on() then return false end
    Live.metrics.ticks = Live.metrics.ticks + 1
    local evo = Evolution.groupOf(actor)
    if evo == nil then return false end
    local Plus = ProjectALife.EvolutionPlus
    if Plus.on("evo2_ammosource") then Live.trackSpend(shell, evo, row) end
    local fighting = type(state) == "table" and (state.kind == "combat" or state.kind == "retreat")
    if not fighting and Evolution.on("evolution_resupply") then Live.resupplyShell(shell, actor, "live") end
    local season = Live.seasonNow(actor, now)
    if season ~= nil and row.season ~= season then
        row.season = season
        row.rev = -1
    end
    if row.rev ~= evo.rev and Evolution.on("evolution_visual") then
        return Live.redress(actor, shell, state, now, row, evo)
    end
    return false
end

function Live.fastForward(squadId, days)
    local Evolution = ProjectALife.Evolution
    if Evolution == nil then return false, "evolution_missing" end
    local hours = Live.worldHours()
    local steps = 0
    local ok = Live.mutate(squadId, function(q) steps = Evolution.fastForward(q, days, hours) end)
    if not ok then return false, "squad_not_found" end
    return true, steps
end

function Live.describe(squadId)
    local ledger = ProjectALife.SquadLedger
    local squad = type(ledger) == "table" and ledger.peek(squadId) or nil
    if squad == nil then return nil end
    return ProjectALife.Evolution.describe(squad)
end

function Live.describeActor(uid)
    local registry = ProjectALife.ActorRegistry
    local actor = type(registry) == "table" and type(registry.peek) == "function" and registry.peek(uid) or nil
    if type(actor) ~= "table" then return nil end
    local evo, squad = ProjectALife.Evolution.groupOf(actor)
    if evo == nil then return "actor has no evolution record" end
    local text = ProjectALife.Evolution.describe(squad)
    if Live.isSolo(squad) then text = text .. " (solo record)" end
    return text
end

function Live.rebase(squadId)
    local Evolution, Plus = ProjectALife.Evolution, ProjectALife.EvolutionPlus
    local hours = Live.worldHours()
    local result = 0
    local ok = Live.mutate(squadId, function(q)
        local evo = Evolution.ensure(q, hours)
        if evo == nil then return end
        evo.floor, evo.bk = nil, nil
        if Plus.applyBaseline(Evolution, q, evo, Evolution.dayOf(hours)) then result = evo.floor or 0 end
    end)
    if not ok then return false, "squad_not_found" end
    return true, result
end

function Live.testLoot(squadId, spec)
    local Evolution, Plus = ProjectALife.Evolution, ProjectALife.EvolutionPlus
    local hours = Live.worldHours()
    local outcome, why = false, "no_squad"
    local ok = Live.mutate(squadId, function(q)
        local evo = Evolution.ensure(q, hours)
        if evo == nil then return end
        spec.season = spec.season or Plus.season(nil)
        spec.by = spec.by or Evolution.memberSeed(q, 1)
        outcome, why = Plus.absorb(Evolution, q, evo, spec, hours)
    end)
    if not ok then return false, "squad_not_found" end
    return outcome, why
end

function Live.testShare(firstId, secondId)
    local Evolution, Plus = ProjectALife.Evolution, ProjectALife.EvolutionPlus
    local ledger = ProjectALife.SquadLedger
    local a, b = ledger.peek(firstId), ledger.peek(secondId)
    if a == nil or b == nil or a.evo == nil or b.evo == nil then return false, "squad_not_found" end
    local hours = Live.worldHours()
    local moved = Plus.trade(Evolution, a, b, hours)
    if moved == 0 then moved = Plus.trade(Evolution, b, a, hours) end
    ledger.dirty = true
    return true, moved
end

return Live
