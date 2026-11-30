require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifePersistence"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeMpGate"
require "ProjectALife/World/ALifeHeliCalm"
require "ProjectALife/World/ALifeHeliRole"
require "ProjectALife/World/ALifeHeliArrival"
require "ProjectALife/World/ALifeHeliModels"

ProjectALife = ProjectALife or {}

local Natural = {
    adapters = {},
    data = {
        checkMs = 15000,
        retryMs = 45000,
        firstGapHours = { 0.5, 2 },
        gapHours = { 2.5, 6 },
        perDay = 4,
        windowFrom = 6,
        windowTo = 21,
        circleShare = 0.35,
        metaShare = 0.2,
        metaDay = 1,
        searchShare = 0,
        pool = {
            { id = "news", label = "news", kind = "passby", fromDay = 0, toDay = 14, weight = 3 },
            { id = "police", label = "police", kind = "orbit", fromDay = 0, toDay = 45, weight = 3 },
            { id = "military", label = "military", variant = "blackhawk", kind = "passby", fromDay = 2, toDay = 100000, weight = 4 },
            { id = "military_search", label = "military", variant = "blackhawk", kind = "orbit", fromDay = 8, toDay = 100000, weight = 2 },
            { id = "brigand", label = "brigand", kind = "orbit", fromDay = 7, toDay = 100000, weight = 2 },
        },
    },
    metrics = { checks = 0, launched = 0, refused = 0, capped = 0, meta = 0, reasons = {} },
    fallback = {},
    nextCheckAtMs = 0,
    retryAtMs = 0,
}
ProjectALife.HeliNatural = Natural

function Natural.reset()
    Natural.adapters = {}
    Natural.fallback = {}
    Natural.nextCheckAtMs, Natural.retryAtMs = 0, 0
    Natural.metrics = { checks = 0, launched = 0, refused = 0, capped = 0, meta = 0, reasons = {} }
end

function Natural.configure(adapters)
    Natural.adapters = type(adapters) == "table" and adapters or {}
    return true
end

function Natural.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("helifix4_natural") == true
end

function Natural.metaOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("helifix4_meta") == true
end

function Natural.nowMs()
    return ProjectALife.HeliRole.nowMs()
end

function Natural.log(text)
    if type(Natural.adapters.log) == "function" then return Natural.adapters.log(text) end
    print("[ALIFE-HELI-NATURAL] " .. tostring(text))
end

function Natural.note(reason)
    reason = tostring(reason)
    Natural.metrics.reasons[reason] = (Natural.metrics.reasons[reason] or 0) + 1
    return reason
end

function Natural.store()
    if type(Natural.adapters.store) == "function" then
        local supplied = Natural.adapters.store()
        if type(supplied) == "table" then return supplied end
    end
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.bucket) == "function" then
        local value = persistence.bucket("heliNatural", {})
        if type(value) == "table" then return value end
    end
    return Natural.fallback
end

function Natural.dirty()
    if type(Natural.adapters.dirty) == "function" then return Natural.adapters.dirty() end
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.touch) == "function" then persistence.touch() end
end

function Natural.roll()
    return ProjectALife.HeliRole.roll()
end

function Natural.between(range)
    local low, high = tonumber(range[1]) or 1, tonumber(range[2]) or 1
    return low + (high - low) * Natural.roll()
end

function Natural.cfg(hours)
    local calm = ProjectALife.HeliCalm
    if calm == nil then return Natural.data end
    return calm.natural(Natural.data, hours)
end

function Natural.hoursNow()
    local clock = ProjectALife.HeliRole.clock()
    return clock ~= nil and tonumber(clock.hours) or nil
end

function Natural.fits(entry, day)
    return day >= (tonumber(entry.fromDay) or 0) and day <= (tonumber(entry.toDay) or 100000)
end

function Natural.pick(day, roll)
    local total, rows = 0, {}
    for _, entry in ipairs(Natural.data.pool) do
        local weight = tonumber(entry.weight) or 0
        if weight > 0 and Natural.fits(entry, day) then
            rows[#rows + 1] = entry
            total = total + weight
        end
    end
    if total <= 0 then return nil end
    local at = math.max(0, math.min(0.999999, tonumber(roll) or 0)) * total
    local seen = 0
    for _, entry in ipairs(rows) do
        seen = seen + entry.weight
        if at < seen then return entry end
    end
    return rows[#rows]
end

function Natural.variantFor(entry)
    if entry.variant == nil then return nil end
    return ProjectALife.HeliRole.variant()
end

function Natural.launch(player, entry, why)
    local role, arrival = ProjectALife.HeliRole, ProjectALife.HeliArrival
    if type(Natural.adapters.launch) == "function" then return Natural.adapters.launch(player, entry, why) end
    if arrival == nil or type(arrival.launch) ~= "function" then return false, "heli_arrival_unavailable" end
    local variant = Natural.variantFor(entry)
    local kind = entry.kind == "orbit" and "orbit" or "passby"
    local calm = ProjectALife.HeliCalm
    if kind == "orbit" and calm ~= nil and calm.campHeld(player) then kind = "passby" end
    local ok, reason = arrival.launch(player, kind, variant, true, entry.factionId)
    if not ok and variant ~= nil then ok, reason = arrival.launch(player, kind, nil, true, entry.factionId) end
    if ok then role.lastLaunchMs = Natural.nowMs() end
    return ok, reason
end

function Natural.fire(why, day, player, force)
    local role = ProjectALife.HeliRole
    if role.busy() then return false, Natural.note("busy") end
    local calm = ProjectALife.HeliCalm
    local hours = calm ~= nil and calm.on() and Natural.hoursNow() or nil
    if force ~= true and calm ~= nil and calm.off() then return false, Natural.note("heli_off") end
    if hours ~= nil and force ~= true and calm.blocked(hours) then return false, Natural.note("calm_cooldown") end
    if player == nil then
        local absent
        player, absent = role.pickPlayer()
        if player == nil then return false, Natural.note(absent) end
    end
    local entry = Natural.pick(day, Natural.roll())
    if entry == nil then return false, Natural.note("empty_pool") end
    local ok, reason = Natural.launch(player, entry, why)
    if not ok then
        Natural.metrics.refused = Natural.metrics.refused + 1
        Natural.log("launch refused why=" .. tostring(why) .. " pool=" .. tostring(entry.id) .. " reason=" .. tostring(reason))
        return false, Natural.note("refused:" .. tostring(reason))
    end
    Natural.metrics.launched = Natural.metrics.launched + 1
    if hours ~= nil and force ~= true then calm.mark(hours) end
    Natural.log("launched why=" .. tostring(why) .. " pool=" .. tostring(entry.id) .. " label=" .. tostring(entry.label)
        .. " kind=" .. tostring(entry.kind) .. " variant=" .. tostring(entry.variant or "uh1") .. " day=" .. tostring(day))
    return true, entry
end

function Natural.metaKind(kind, roll)
    if not Natural.metaOn() or kind == nil then return kind end
    if kind == "heli" then return "heli_patrol" end
    if (kind == "gunfire" or kind == "ambience") and (tonumber(roll) or 1) < Natural.data.metaShare then return "heli_patrol" end
    return kind
end

function Natural.metaLaunch(player, admin)
    if not Natural.metaOn() then return false, "meta_off" end
    if not ProjectALife.HeliRole.allowed() then return false, "helicopters_off" end
    if ProjectALife.HeliRole.routineChance() <= 0 then return false, "chance_zero" end
    local clock = ProjectALife.HeliRole.clock()
    local day = clock ~= nil and tonumber(clock.nights) or Natural.data.metaDay
    if clock ~= nil and ProjectALife.Experiments ~= nil then day = ProjectALife.Experiments.worldDay(clock.nights, clock.hours) end
    local ok, why = Natural.fire("meta", day, player, admin == true)
    if not ok then return false, why end
    Natural.metrics.meta = Natural.metrics.meta + 1
    return true, why
end

function Natural.inWindow(clock)
    local tod = tonumber(clock.tod)
    if tod == nil then return true end
    return tod >= Natural.data.windowFrom and tod < Natural.data.windowTo
end

function Natural.check()
    Natural.metrics.checks = Natural.metrics.checks + 1
    if not Natural.on() then return false end
    if ProjectALife.HeliCalm ~= nil and ProjectALife.HeliCalm.off() then return false end
    local role = ProjectALife.HeliRole
    if not role.allowed() then return false end
    if role.routineChance() <= 0 then return false end
    local clock = role.clock()
    if clock == nil then return false end
    local store = Natural.store()
    local day = tonumber(clock.nights) or 0
    if ProjectALife.Experiments ~= nil then day = ProjectALife.Experiments.worldDay(clock.nights, clock.hours) end
    if store.day ~= day then
        store.day, store.count = day, 0
        Natural.dirty()
    end
    local cfg = Natural.cfg(clock.hours)
    local calm = ProjectALife.HeliCalm
    if store.nextHour == nil then
        if calm ~= nil and calm.anyFlown() then
            store.nextHour = calm.lastHour() + Natural.between(cfg.gapHours)
        else
            store.nextHour = clock.hours + Natural.between(cfg.firstGapHours)
            store.firstPending = true
        end
        Natural.dirty()
        return false
    end
    if store.firstPending and calm ~= nil and calm.anyFlown() then
        store.firstPending = nil
        store.nextHour = calm.lastHour() + Natural.between(cfg.gapHours)
        Natural.dirty()
    end
    if clock.hours < store.nextHour then return false end
    if (store.count or 0) >= cfg.perDay then
        Natural.metrics.capped = Natural.metrics.capped + 1
        return false
    end
    if not Natural.inWindow(clock) then return false end
    if store.rolled ~= true then
        if not role.routinePasses() then
            store.nextHour = clock.hours + Natural.between(cfg.gapHours)
            Natural.metrics.chanceMiss = (Natural.metrics.chanceMiss or 0) + 1
            Natural.dirty()
            return false
        end
        store.rolled = true
        Natural.dirty()
    end
    local ok = Natural.fire("natural", day)
    if not ok then
        Natural.nextCheckAtMs = Natural.nowMs() + Natural.data.retryMs
        return false
    end
    store.count = (store.count or 0) + 1
    store.rolled = nil
    store.firstPending = nil
    store.nextHour = clock.hours + Natural.between(cfg.gapHours)
    Natural.dirty()
    return true
end

function Natural.tick()
    if type(isClient) == "function" and isClient()
            and not ProjectALife.MpGate.hostRuns() then return end
    local now = Natural.nowMs()
    if now < Natural.nextCheckAtMs then return end
    Natural.nextCheckAtMs = now + Natural.data.checkMs
    return Natural.check()
end

if Events ~= nil and Events.OnTick ~= nil then
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeHeliNatural", Natural.tick)
    else Events.OnTick.Add(Natural.tick) end
end

return Natural
