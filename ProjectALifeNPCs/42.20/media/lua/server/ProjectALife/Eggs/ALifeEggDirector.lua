require "ProjectALife/Eggs/ALifeEggRegistry"
require "ProjectALife/Eggs/ALifeEggIndex"
require "ProjectALife/Eggs/ALifeEggRules"
require "ProjectALife/Eggs/ALifeEggBehaviour"
require "ProjectALife/Eggs/ALifeEggWorld"

ProjectALife = ProjectALife or {}

local Eggs = {
    settings = {
        rollMinutes = { [1] = 180, [2] = 90, [3] = 45 },
        chancePercent = { [1] = 25, [2] = 40, [3] = 60 },
        hardCooldownHours = 3,
        retryHours = 0.25,
        maxAlive = 1,
        maxAliveMp = 2,
        scanMs = 2000,
        stepMs = 1500,
        siteTries = 12,
        keepOutTiles = 40,
        spawnTimeoutMs = 60000,
    },
    options = { enabled = true, frequency = 2, allowMythic = true, debugHints = false },
    overrides = {},
    adapters = nil,
    state = nil,
    session = {},
    recent = {},
    live = {},
    nextRoll = {},
    recovered = false,
    nextScanMs = 0,
    metrics = { ticks = 0, idle = 0, rolls = 0, rollMiss = 0, spawned = 0, refused = 0, despawned = 0, capHold = 0,
        coolHold = 0, admin = 0, recovered = 0, loot = 0, saveFailed = 0, last = "none", refusedBy = {}, despawnBy = {} },
}
ProjectALife.EasterEggs = Eggs

function Eggs.reset()
    Eggs.state, Eggs.session, Eggs.recent, Eggs.live, Eggs.nextRoll = nil, {}, {}, {}, {}
    Eggs.recovered, Eggs.nextScanMs, Eggs.adapters = false, 0, nil
    Eggs.metrics = { ticks = 0, idle = 0, rolls = 0, rollMiss = 0, spawned = 0, refused = 0, despawned = 0, capHold = 0,
        coolHold = 0, admin = 0, recovered = 0, loot = 0, saveFailed = 0, last = "none", refusedBy = {}, despawnBy = {} }
    ProjectALife.EggBehaviour.reset()
end

function Eggs.devHints()
    local dev = ProjectALife.DevMode
    return type(dev) ~= "table" or type(dev.sandboxOn) ~= "function" or dev.sandboxOn() == true
end

function Eggs.configure(options)
    options = type(options) == "table" and options or {}
    local frequency = math.floor(tonumber(options.frequency) or 2)
    Eggs.options = {
        enabled = options.enabled ~= false,
        frequency = math.max(0, math.min(3, frequency)),
        allowMythic = options.allowMythic ~= false,
        debugHints = options.debugHints == true,
    }
    Eggs.overrides = type(options.adapters) == "table" and options.adapters or {}
    Eggs.adapters = nil
    if type(options.settings) == "table" then
        for key, value in pairs(options.settings) do Eggs.settings[key] = value end
    end
    return true
end

function Eggs.api()
    if Eggs.adapters == nil then
        local merged = ProjectALife.EggWorld.adapters()
        for key, value in pairs(Eggs.overrides) do merged[key] = value end
        Eggs.adapters = merged
    end
    return Eggs.adapters
end

function Eggs.active()
    return Eggs.options.enabled == true and Eggs.options.frequency > 0
end

function Eggs.out(text)
    local api = Eggs.api()
    if type(api.log) == "function" then api.log("[ALIFE-EGG] " .. text) return end
    print("[ALIFE-EGG] " .. text)
end

function Eggs.refuse(why)
    Eggs.metrics.refused = Eggs.metrics.refused + 1
    Eggs.metrics.last = tostring(why)
    Eggs.metrics.refusedBy[why] = (Eggs.metrics.refusedBy[why] or 0) + 1
    return false, why
end

function Eggs.load()
    if Eggs.state ~= nil then return Eggs.state end
    local saved = Eggs.api().load()
    local state = type(saved) == "table" and saved or {}
    if type(state.seen) ~= "table" then state.seen = {} end
    Eggs.state = state
    return state
end

function Eggs.save()
    local ok = Eggs.api().save(Eggs.load())
    if ok ~= true then Eggs.metrics.saveFailed = Eggs.metrics.saveFailed + 1 end
    return ok == true
end

function Eggs.recover()
    Eggs.recovered = true
    local state = Eggs.load()
    if type(state.live) ~= "table" then return false end
    local live = state.live
    state.live = nil
    local removed = Eggs.api().cleanup(live)
    Eggs.metrics.recovered = Eggs.metrics.recovered + 1
    Eggs.save()
    Eggs.out("recovered leftovers of " .. tostring(live.id) .. " props=" .. tostring(removed))
    return true
end

function Eggs.cap()
    if Eggs.api().isMultiplayer() == true then return Eggs.settings.maxAliveMp end
    return Eggs.settings.maxAlive
end

function Eggs.cooldownLeft(hours)
    local state = Eggs.load()
    local last = math.max(tonumber(state.lastEndHours) or -1e9, tonumber(state.lastSpawnHours) or -1e9)
    return math.max(0, last + Eggs.settings.hardCooldownHours - hours)
end

function Eggs.intervalHours()
    return (Eggs.settings.rollMinutes[Eggs.options.frequency] or 90) / 60
end

function Eggs.findSite(entry, def)
    local api = Eggs.api()
    local last = "no_site"
    for try = 1, Eggs.settings.siteTries do
        local point = api.sitePoint(entry, def, try)
        if type(point) == "table" then
            local facts = api.siteFacts(entry, def, point, Eggs.settings.keepOutTiles)
            local why = ProjectALife.EggRules.siteFail(def, entry, point, facts)
            if why == nil then return point end
            last = why
        end
    end
    return nil, last
end

function Eggs.plainProps(handles)
    local rows = {}
    for _, handle in ipairs(handles or {}) do
        rows[#rows + 1] = { item = handle.item, x = handle.x, y = handle.y, z = handle.z }
    end
    return rows
end

function Eggs.attempt(entry, def, hours, now, admin)
    local api = Eggs.api()
    local point, why = Eggs.findSite(entry, def)
    if point == nil then return Eggs.refuse("site_" .. tostring(why)) end
    if def.vehicle ~= nil then
        local vehicle, vwhy = api.placeVehicle(point, def)
        if vehicle == nil then return Eggs.refuse(tostring(vwhy or "vehicle_refused")) end
    end
    local handles = api.placeProps(point, def)
    local inst = { def = def, id = def.id, key = entry.key, anchor = point, bornMs = now, askedMs = now,
        bornHours = hours, uids = {}, ready = false, props = handles, nextStepMs = 0, lastShotMs = now,
        admin = admin == true, slots = {}, machine = nil }
    Eggs.live[#Eggs.live + 1] = inst
    local state = Eggs.load()
    state.live = { id = def.id, uids = {}, props = Eggs.plainProps(handles) }
    local ok, spawnWhy = api.spawnActors(entry, point, def, hours, function(result) Eggs.onSpawned(inst, result, hours) end)
    if not ok then
        inst.dead = true
        for index = #Eggs.live, 1, -1 do
            if Eggs.live[index] == inst then table.remove(Eggs.live, index) end
        end
        api.removeProps(handles)
        state.live = nil
        return Eggs.refuse("spawn_" .. tostring(spawnWhy))
    end
    state.lastSpawnHours = hours
    if admin ~= true then
        local row = state.seen[def.id]
        if type(row) ~= "table" then row = { count = 0 } state.seen[def.id] = row end
        row.count = (tonumber(row.count) or 0) + 1
        row.lastHours = hours
        Eggs.session[def.id] = true
        ProjectALife.EggRules.remember(Eggs.recent, def.id)
    end
    Eggs.save()
    Eggs.metrics.spawned = Eggs.metrics.spawned + 1
    Eggs.metrics.last = def.id
    Eggs.out("spawn id=" .. def.id .. " player=" .. tostring(entry.key) .. " at=" .. tostring(point.x) .. "," .. tostring(point.y)
        .. " admin=" .. tostring(admin == true))
    if Eggs.options.debugHints == true and Eggs.devHints() then api.halo(entry, "egg: " .. def.title) end
    return true, inst
end

function Eggs.onSpawned(inst, result, hours)
    local api = Eggs.api()
    if inst.dead == true then
        if type(result) == "table" and type(result.uids) == "table" then api.retire(result.uids, "egg_late") end
        return false
    end
    if type(result) ~= "table" or result.ok ~= true or type(result.uids) ~= "table" or #result.uids == 0 then
        Eggs.despawn(inst, "spawn_failed", hours)
        return false
    end
    inst.uids, inst.ready = result.uids, true
    inst.machine = ProjectALife.EggBehaviour.start(inst.def, api.nowMs())
    inst.slots = ProjectALife.EggRules.slots(inst.def, inst.anchor)
    local state = Eggs.load()
    if type(state.live) == "table" then
        state.live.uids = inst.uids
        Eggs.save()
    end
    Eggs.out("actors id=" .. inst.id .. " count=" .. tostring(#inst.uids))
    return true
end

function Eggs.entryOf(key)
    for _, entry in ipairs(Eggs.api().players()) do
        if entry.key == key then return entry end
    end
    return nil
end

function Eggs.despawn(inst, reason, hours)
    if inst.dead == true then return false end
    inst.dead = true
    local api = Eggs.api()
    if #inst.uids > 0 then api.retire(inst.uids, "egg_" .. tostring(reason)) end
    api.removeProps(inst.props)
    for index = #Eggs.live, 1, -1 do
        if Eggs.live[index] == inst then table.remove(Eggs.live, index) end
    end
    local state = Eggs.load()
    state.live = nil
    state.lastEndHours = tonumber(hours) or api.hours()
    Eggs.save()
    Eggs.metrics.despawned = Eggs.metrics.despawned + 1
    Eggs.metrics.despawnBy[reason] = (Eggs.metrics.despawnBy[reason] or 0) + 1
    Eggs.out("despawn id=" .. inst.id .. " reason=" .. tostring(reason))
    return true
end

function Eggs.nearest(entry, positions)
    local best, bestRow
    for _, row in ipairs(positions) do
        if row.alive then
            local dx, dy = row.x - entry.x, row.y - entry.y
            local distance = math.sqrt(dx * dx + dy * dy)
            if best == nil or distance < best then best, bestRow = distance, row end
        end
    end
    return best, bestRow
end

function Eggs.step(inst, now, hours)
    if inst.dead == true or now < inst.nextStepMs then return 0 end
    inst.nextStepMs = now + Eggs.settings.stepMs
    local api, def = Eggs.api(), inst.def
    if not inst.ready then
        if now - inst.askedMs > Eggs.settings.spawnTimeoutMs then Eggs.despawn(inst, "spawn_timeout", hours) end
        return 1
    end
    if (hours - inst.bornHours) * 60 >= def.lifetimeMinutes then
        Eggs.despawn(inst, "lifetime", hours)
        return 1
    end
    local entry = Eggs.entryOf(inst.key)
    if entry == nil then
        Eggs.despawn(inst, "player_gone", hours)
        return 1
    end
    local positions = api.positions(inst.uids)
    local alive = 0
    for _, row in ipairs(positions) do
        if row.alive then alive = alive + 1 end
    end
    if alive == 0 then
        Eggs.despawn(inst, "all_gone", hours)
        return 1
    end
    local distance, nearestRow = Eggs.nearest(entry, positions)
    if distance ~= nil and distance > def.farTiles then
        Eggs.despawn(inst, "far", hours)
        return 1
    end
    local shot, shotAt = api.shotNear(entry, inst.anchor, inst.lastShotMs)
    if shot then inst.lastShotMs = shotAt end
    local facts = { playerDist = distance, shot = shot == true, lost = alive < #inst.uids,
        talkOpen = api.talkOpen(inst.uids) == true, seen = api.seen(entry, positions) == true }
    local plan = ProjectALife.EggBehaviour.step(inst.machine, def, facts, now)
    if plan.entered and plan.say ~= nil and nearestRow ~= nil then
        local text = ProjectALife.EggBehaviour.line(def, plan.say, api.random())
        if text ~= nil then api.say(entry, nearestRow.uid, text) end
    end
    if plan.entered and plan.loot and nearestRow ~= nil then
        local handles = api.placeLoot({ x = nearestRow.x, y = nearestRow.y, z = nearestRow.z }, def)
        Eggs.metrics.loot = Eggs.metrics.loot + #handles
    end
    if plan.act == "vanish" then
        Eggs.despawn(inst, "vanish", hours)
        return 1
    end
    for index, row in ipairs(positions) do
        if row.alive then
            api.act(row.uid, plan.act, { now = now, at = row, player = entry, anchor = inst.anchor,
                slot = inst.slots[index] or inst.slots[1], entered = plan.entered, gap = plan.gap, radius = plan.radius })
            if plan.entered and plan.gesture ~= nil then api.act(row.uid, "gesture", { id = plan.gesture, now = now }) end
        end
    end
    return 1
end

function Eggs.roll(entry, hours, now)
    local api = Eggs.api()
    local settings = Eggs.settings
    Eggs.metrics.rolls = Eggs.metrics.rolls + 1
    Eggs.nextRoll[entry.key] = hours + Eggs.intervalHours()
    local chance = settings.chancePercent[Eggs.options.frequency] or 40
    if api.random() * 100 >= chance then
        Eggs.metrics.rollMiss = Eggs.metrics.rollMiss + 1
        return false, "chance"
    end
    local unsafe = api.safety(entry, settings.keepOutTiles)
    if unsafe ~= nil then
        Eggs.nextRoll[entry.key] = hours + settings.retryHours
        return Eggs.refuse("safety_" .. tostring(unsafe))
    end
    local rules = ProjectALife.EggRules
    local ctx = api.context(entry, hours)
    local pool = rules.eligible(ProjectALife.EggRegistry.list(), ctx, Eggs.load().seen, Eggs.session, hours,
        { frequency = Eggs.options.frequency, allowMythic = Eggs.options.allowMythic })
    local def = rules.pick(pool, Eggs.recent, api.random(), { frequency = Eggs.options.frequency, allowMythic = Eggs.options.allowMythic })
    if def == nil then
        Eggs.nextRoll[entry.key] = hours + settings.retryHours
        return Eggs.refuse("no_candidate")
    end
    return Eggs.attempt(entry, def, hours, now, false)
end

function Eggs.tick(now, hours)
    if not Eggs.recovered then Eggs.recover() end
    if not Eggs.active() then
        if #Eggs.live > 0 then
            for index = #Eggs.live, 1, -1 do Eggs.despawn(Eggs.live[index], "disabled", hours) end
        end
        Eggs.metrics.idle = Eggs.metrics.idle + 1
        return 0
    end
    Eggs.metrics.ticks = Eggs.metrics.ticks + 1
    local api = Eggs.api()
    now = tonumber(now) or api.nowMs()
    hours = tonumber(hours) or api.hours()
    local work = 0
    for index = #Eggs.live, 1, -1 do
        local inst = Eggs.live[index]
        if inst ~= nil then work = work + Eggs.step(inst, now, hours) end
    end
    if now < Eggs.nextScanMs then return work end
    Eggs.nextScanMs = now + Eggs.settings.scanMs
    if #Eggs.live >= Eggs.cap() then
        Eggs.metrics.capHold = Eggs.metrics.capHold + 1
        return work
    end
    if Eggs.cooldownLeft(hours) > 0 then
        Eggs.metrics.coolHold = Eggs.metrics.coolHold + 1
        return work
    end
    for _, entry in ipairs(api.players()) do
        local due = Eggs.nextRoll[entry.key]
        if due == nil then
            Eggs.nextRoll[entry.key] = hours + Eggs.intervalHours() * (0.25 + 0.75 * api.random())
        elseif hours >= due then
            Eggs.roll(entry, hours, now)
            return work + 1
        end
    end
    return work
end

function Eggs.adminSpawn(player, id)
    local api = Eggs.api()
    Eggs.metrics.admin = Eggs.metrics.admin + 1
    local entry = api.entryFor(player)
    if entry == nil then return false, "no_player" end
    if #Eggs.live >= Eggs.cap() then return false, "egg_alive" end
    if not Eggs.recovered then Eggs.recover() end
    local def
    if type(id) == "string" and id ~= "" then
        def = ProjectALife.EggRegistry.get(id)
        if def == nil then return false, "unknown_egg" end
    else
        def = ProjectALife.EggRules.pick(ProjectALife.EggRegistry.list(), {}, api.random(), { frequency = 2, allowMythic = true })
        if def == nil then return false, "no_eggs" end
    end
    local ok, result = Eggs.attempt(entry, def, api.hours(), api.nowMs(), true)
    if ok then return true, def.id end
    return false, result
end

function Eggs.adminRemove()
    local count = 0
    local hours = Eggs.api().hours()
    for index = #Eggs.live, 1, -1 do
        if Eggs.despawn(Eggs.live[index], "admin", hours) then count = count + 1 end
    end
    return count
end

function Eggs.listSeen()
    local state = Eggs.load()
    local lines = {}
    for _, id in ipairs(ProjectALife.EggRegistry.ids()) do
        local row = state.seen[id]
        local count = type(row) == "table" and tonumber(row.count) or 0
        lines[#lines + 1] = id .. " seen=" .. tostring(count)
            .. (type(row) == "table" and row.lastHours ~= nil and (" lastDay=" .. tostring(math.floor(row.lastHours / 24))) or "")
    end
    return lines
end

function Eggs.clearSeen()
    local state = Eggs.load()
    local count = 0
    for _ in pairs(state.seen) do count = count + 1 end
    state.seen, state.lastEndHours, state.lastSpawnHours = {}, nil, nil
    Eggs.session, Eggs.recent = {}, {}
    Eggs.save()
    Eggs.out("memory cleared rows=" .. tostring(count))
    return count
end

function Eggs.countText(map)
    local keys = {}
    for key in pairs(map) do keys[#keys + 1] = key end
    table.sort(keys)
    local parts = {}
    for _, key in ipairs(keys) do parts[#parts + 1] = key .. "=" .. tostring(map[key]) end
    return #parts == 0 and "-" or table.concat(parts, ",")
end

function Eggs.qaLine()
    local m = Eggs.metrics
    local seen = 0
    if Eggs.state ~= nil then
        for _ in pairs(Eggs.state.seen) do seen = seen + 1 end
    end
    return "Eggs: enabled=" .. tostring(Eggs.options.enabled) .. " freq=" .. tostring(Eggs.options.frequency)
        .. " mythic=" .. tostring(Eggs.options.allowMythic) .. " eggs=" .. tostring(#ProjectALife.EggRegistry.order)
        .. " rolls=" .. tostring(m.rolls) .. " miss=" .. tostring(m.rollMiss) .. " spawned=" .. tostring(m.spawned)
        .. " refused=" .. tostring(m.refused) .. " despawned=" .. tostring(m.despawned) .. " alive=" .. tostring(#Eggs.live)
        .. " seen=" .. tostring(seen) .. " admin=" .. tostring(m.admin) .. " loot=" .. tostring(m.loot)
        .. " idle=" .. tostring(m.idle) .. " last=" .. tostring(m.last)
        .. " refusedBy=" .. Eggs.countText(m.refusedBy) .. " despawnBy=" .. Eggs.countText(m.despawnBy)
end

return Eggs
