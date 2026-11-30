require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifePersistence"
require "ProjectALife/Core/ALifeOptions"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeMpGate"
require "ProjectALife/World/ALifeHeliCalm"
require "ProjectALife/World/ALifeHeliOrbit"
require "ProjectALife/World/ALifeHeliOrbitDirector"
require "ProjectALife/World/ALifeHeliArrival"
require "ProjectALife/World/ALifeHeliModels"

ProjectALife = ProjectALife or {}

local Orbit = ProjectALife.HeliOrbit

local Role = {
    adapters = {},
    settings = {
        checkMs = 2000,
        retryMs = 30000,
        parkedDay = 100000,
        introHours = 6,
        fireSpread = 0.7,
        vanillaCircleShare = 0.6,
        flybyCircleShare = 0.4,
        routineChancePct = 100,
        firstWorldHours = 4,
        firstWorldStartHours = 1,
        firstWorldRetryMs = 20000,
        onceCarryDays = 7,
        flybyMinGapHours = 6,
        flybyJitter = 0.5,
        launchGapMs = 90000,
        noiseGapMs = 3500,
        noiseGapHoverMs = 2500,
        noiseVolume = 70,
        noiseRadius = 50,
        vanillaRadius = 500,
        vanillaVolume = 500,
        altBase = 1.25,
        altSpan = 60,
        altMin = 0.6,
        altMax = 1.2,
        phaseMul = { arriving = 0.6, passing = 0.6, leaving = 0.5, orbiting = 1.0, hovering = 1.3 },
    },
    metrics = { checks = 0, taken = 0, released = 0, vanilla = 0, flybys = 0, circles = 0, refused = 0,
        noises = 0, reasons = {} },
    fallback = { owned = false },
    lastLaunchMs = nil,
}
ProjectALife.HeliRole = Role

function Role.reset()
    Role.adapters = {}
    Role.fallback = { owned = false }
    Role.lastLaunchMs = nil
    Role.firstWorldRetryAtMs = 0
    Role.nextCheckAtMs = 0
    Role.metrics = { checks = 0, taken = 0, released = 0, vanilla = 0, flybys = 0, circles = 0, refused = 0,
        noises = 0, reasons = {} }
end

function Role.configure(adapters)
    Role.adapters = type(adapters) == "table" and adapters or {}
    return true
end

function Role.nowMs()
    if type(Role.adapters.nowMs) == "function" then return Role.adapters.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Role.roll()
    if type(Role.adapters.roll) == "function" then return Role.adapters.roll() end
    if type(ZombRandFloat) == "function" then return ZombRandFloat(0, 1) end
    return 0.5
end

function Role.rand(low, high)
    return low + math.floor(Role.roll() * (high - low + 1) * 0.999999)
end

function Role.note(reason)
    local reasons = Role.metrics.reasons
    reason = tostring(reason)
    reasons[reason] = (reasons[reason] or 0) + 1
    return reason
end

function Role.log(text)
    if type(Role.adapters.log) == "function" then return Role.adapters.log(text) end
    print("[ALIFE-HELI-ROLE] " .. tostring(text))
end

function Role.store()
    if type(Role.adapters.store) == "function" then
        local supplied = Role.adapters.store()
        if type(supplied) == "table" then return supplied end
    end
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.bucket) == "function" then
        local value = persistence.bucket("heliRole", { owned = false })
        if type(value) == "table" then return value end
    end
    return Role.fallback
end

function Role.dirty()
    if type(Role.adapters.dirty) == "function" then return Role.adapters.dirty() end
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.touch) == "function" then persistence.touch() end
end

function Role.lab(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled(name) == true
end

function Role.remoteClient()
    if type(Role.adapters.remoteClient) == "function" then return Role.adapters.remoteClient() == true end
    if type(isClient) ~= "function" or isClient() ~= true then return false end
    return not ProjectALife.MpGate.hostRuns()
end

function Role.routineChance()
    if not Role.lab("helipolish_chance") then return 100 end
    local value = Role.settings.routineChancePct
    local vars = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(vars) == "table" and tonumber(vars.Helicopter_RoutineChance) ~= nil then value = vars.Helicopter_RoutineChance end
    value = tonumber(value) or 100
    if value < 0 then return 0 end
    if value > 100 then return 100 end
    return value
end

function Role.routinePasses()
    local chance = Role.routineChance()
    if chance <= 0 then return false end
    if chance >= 100 then return true end
    return Role.roll() * 100 < chance
end

function Role.vanillaOn()
    if not Orbit.sandboxFlag("Helicopter_ReplaceVanilla", true) then return false end
    return Role.allowed()
end

function Role.allowed()
    local settings = ProjectALife.Settings
    if settings ~= nil and type(settings.helicoptersAllowed) == "function" and settings.helicoptersAllowed() ~= true then
        return false
    end
    return true
end

function Role.flybyHours()
    return Orbit.sandboxNumber("Helicopter_FlybyHours", 36, 0, 240) * ProjectALife.Options.heliGapScale()
end

function Role.noiseBase()
    return Orbit.sandboxNumber("Helicopter_NoiseRadius", Role.settings.noiseRadius, 0, 150)
end

function Role.engineOption()
    if type(Role.adapters.engineOption) == "function" then return Role.adapters.engineOption() end
    local value = type(SandboxVars) == "table" and tonumber(SandboxVars.Helicopter) or nil
    return value or 1
end

function Role.clock()
    if type(Role.adapters.clock) == "function" then return Role.adapters.clock() end
    if type(getGameTime) ~= "function" then return nil end
    local time = getGameTime()
    if time == nil or type(time.getHelicopterDay) ~= "function" or type(time.setHelicopterDay) ~= "function" then return nil end
    return { nights = time:getNightsSurvived(), tod = time:getTimeOfDay(), hours = time:getWorldAgeHours(),
        engineDay = time:getHelicopterDay(), engineStart = time:getHelicopterStartHour(),
        engineEnd = time:getHelicopterEndHour(), time = time }
end

function Role.setEngineDay(clock, day)
    if type(clock.setEngineDay) == "function" then return clock.setEngineDay(day) end
    if clock.time ~= nil then clock.time:setHelicopterDay(day) end
end

function Role.window(store)
    store.startHour = Role.rand(9, 19)
    store.endHour = store.startHour + Role.rand(0, 3) + 1
    store.fireHour, store.done = nil, false
end

function Role.takeOver(store, clock)
    store.day, store.startHour, store.endHour = clock.engineDay, clock.engineStart, clock.engineEnd
    store.fireHour, store.done = nil, false
    if clock.engineDay >= Role.settings.parkedDay then
        store.day = clock.nights + Role.rand(1, 5)
        Role.window(store)
    end
    store.owned = true
    Role.metrics.taken = Role.metrics.taken + 1
    Role.dirty()
    Role.log("vanilla helicopter event taken over: day=" .. tostring(store.day) .. " window="
        .. tostring(store.startHour) .. "-" .. tostring(store.endHour))
end

function Role.release(store, clock)
    store.owned = false
    if clock ~= nil and tonumber(store.day) ~= nil then Role.setEngineDay(clock, store.day) end
    Role.metrics.released = Role.metrics.released + 1
    Role.dirty()
    Role.log("vanilla helicopter event handed back to the engine")
end

function Role.reschedule(store, clock, option)
    if option == 3 then store.day = clock.nights + Role.rand(10, 16)
    elseif option == 4 then store.day = clock.nights + Role.rand(6, 10)
    else return false end
    Role.window(store)
    Role.dirty()
    return true
end

function Role.players()
    if type(Role.adapters.players) == "function" then return Role.adapters.players() end
    local locator = ProjectALife.PlayerLocator
    if locator ~= nil and type(locator.list) == "function" then return locator.list() end
    return {}
end

function Role.eligible(player)
    local ok = true
    pcall(function()
        if player:isDead() then ok = false return end
        local hours = type(player.getHoursSurvived) == "function" and tonumber(player:getHoursSurvived()) or nil
        if hours ~= nil and hours < Role.settings.introHours then ok = false end
    end)
    return ok
end

function Role.alive(player)
    local ok = true
    pcall(function() if player:isDead() then ok = false end end)
    return ok
end

function Role.pickPlayer(anyAge)
    local list, pool = Role.players(), {}
    for _, player in ipairs(list) do
        if (anyAge == true and Role.alive(player)) or (anyAge ~= true and Role.eligible(player)) then pool[#pool + 1] = player end
    end
    if #pool == 0 then return nil, #list == 0 and "no_player" or (anyAge == true and "dead" or "intro") end
    return pool[1 + math.floor(Role.roll() * #pool * 0.999999)]
end

function Role.busy()
    local orbit = ProjectALife.HeliOrbitDirector
    if orbit ~= nil and type(orbit.live) == "function" and orbit.live() > 0 then return true end
    local search = ProjectALife.HeliDirector
    if search ~= nil and type(search.activeFlight) == "function" and search.activeFlight() ~= nil then return true end
    local now = Role.nowMs()
    return Role.lastLaunchMs ~= nil and now - Role.lastLaunchMs < Role.settings.launchGapMs
end

function Role.variant()
    local models = ProjectALife.HeliModels
    if models == nil or type(models.get) ~= "function" then return nil end
    local profile = models.get("blackhawk")
    if profile == nil or type(models.usable) ~= "function" or not models.usable(profile) then return nil end
    return "blackhawk"
end

function Role.launch(player, circle, variant, vanilla)
    if type(Role.adapters.launch) == "function" then return Role.adapters.launch(player, circle, variant) end
    local arrival = ProjectALife.HeliArrival
    if arrival == nil or type(arrival.launch) ~= "function" then return false, "heli_arrival_unavailable" end
    local kind = circle and "orbit" or "passby"
    local calm = ProjectALife.HeliCalm
    if kind == "orbit" and calm ~= nil and calm.campHeld(player) then kind = "passby" end
    arrival.vanillaNext = vanilla == true
    local ok, reason = arrival.launch(player, kind, variant, true)
    if not ok and variant ~= nil then
        arrival.vanillaNext = vanilla == true
        ok, reason = arrival.launch(player, kind, nil, true)
    end
    arrival.vanillaNext = nil
    return ok, reason
end

function Role.hoursNow()
    local clock = Role.clock()
    return clock ~= nil and tonumber(clock.hours) or nil
end

function Role.fire(why, circle, preferBlackHawk, anyAge)
    if Role.busy() then return false, Role.note("busy") end
    local calm = ProjectALife.HeliCalm
    if calm ~= nil and calm.off() then return false, Role.note("heli_off") end
    local hours = calm ~= nil and calm.on() and Role.hoursNow() or nil
    if hours ~= nil and calm.blocked(hours) then return false, Role.note("calm_cooldown") end
    if hours ~= nil and why == "flyby" then
        local clock = Role.clock()
        if clock ~= nil and not calm.inWindow(clock.tod) then return false, Role.note("calm_window") end
    end
    local player, absent = Role.pickPlayer(anyAge)
    if player == nil then return false, Role.note(absent) end
    local variant = Role.variant()
    if variant ~= nil and not preferBlackHawk then
        local models = ProjectALife.HeliModels
        local share = models ~= nil and type(models.share) == "function" and models.share() or 30
        if Role.roll() * 100 >= share then variant = nil end
    end
    local ok, reason = Role.launch(player, circle, variant, why == "vanilla")
    if not ok then
        Role.metrics.refused = Role.metrics.refused + 1
        Role.log("launch refused why=" .. tostring(why) .. " reason=" .. tostring(reason))
        return false, Role.note("refused:" .. tostring(reason))
    end
    Role.lastLaunchMs = Role.nowMs()
    if hours ~= nil then calm.mark(hours) end
    if circle then Role.metrics.circles = Role.metrics.circles + 1 end
    Role.log("launched " .. tostring(why) .. " " .. (circle and "circle" or "flyby") .. " variant=" .. tostring(variant or "uh1"))
    return true
end

function Role.carryMissed(store, clock, option)
    if option ~= 2 or not Role.lab("helipolish_once") then return false end
    if tonumber(store.sawDay) == nil or tonumber(store.sawDay) ~= tonumber(store.day) then return false end
    local carried = tonumber(store.carried) or 0
    if carried >= Role.settings.onceCarryDays then return false end
    store.carried = carried + 1
    store.day = clock.nights + 1
    Role.window(store)
    Role.metrics.carried = (Role.metrics.carried or 0) + 1
    Role.dirty()
    Role.log("vanilla helicopter event missed its window, carried to day " .. tostring(store.day) .. " carry=" .. tostring(store.carried))
    return true
end

function Role.vanillaStep(store, clock)
    local option = Role.engineOption()
    if option <= 1 then
        if store.owned == true then Role.release(store, clock) end
        return false
    end
    if store.owned ~= true then Role.takeOver(store, clock) end
    if clock.engineDay ~= Role.settings.parkedDay then Role.setEngineDay(clock, Role.settings.parkedDay) end
    if clock.nights == store.day then store.sawDay = store.day end
    if clock.nights > (tonumber(store.day) or -1) then
        if store.done ~= true and Role.carryMissed(store, clock, option) then return false end
        Role.reschedule(store, clock, option)
        return false
    end
    if clock.nights ~= store.day or store.done == true then return false end
    local from, to = tonumber(store.startHour) or 9, tonumber(store.endHour) or 13
    if clock.tod < from or clock.tod >= to then return false end
    if store.fireHour == nil then
        store.fireHour = from + Role.roll() * (to - from) * Role.settings.fireSpread
        Role.dirty()
    end
    if clock.tod < store.fireHour then return false end
    local ok = Role.fire("vanilla", Role.roll() < Role.settings.vanillaCircleShare, true)
    if ok then
        store.done = true
        Role.metrics.vanilla = Role.metrics.vanilla + 1
        Role.dirty()
        return true
    end
    return false
end

function Role.flybyStep(store, clock)
    local gap = Role.flybyHours()
    if gap <= 0 then
        store.nextFlybyHour = nil
        return false
    end
    if Role.routineChance() <= 0 then return false end
    if store.nextFlybyHour == nil then
        store.nextFlybyHour = clock.hours + math.max(Role.settings.flybyMinGapHours,
            gap * (1 - Role.settings.flybyJitter + Role.roll() * Role.settings.flybyJitter * 2))
        Role.dirty()
        return false
    end
    if clock.hours < store.nextFlybyHour then return false end
    if store.flybyRolled ~= true then
        if not Role.routinePasses() then
            store.nextFlybyHour = clock.hours + math.max(Role.settings.flybyMinGapHours,
                gap * (1 - Role.settings.flybyJitter + Role.roll() * Role.settings.flybyJitter * 2))
            Role.metrics.chanceMiss = (Role.metrics.chanceMiss or 0) + 1
            Role.dirty()
            return false
        end
        store.flybyRolled = true
        Role.dirty()
    end
    local ok = Role.fire("flyby", Role.roll() < Role.settings.flybyCircleShare, false)
    if not ok then return false end
    store.nextFlybyHour = clock.hours + math.max(Role.settings.flybyMinGapHours,
        gap * (1 - Role.settings.flybyJitter + Role.roll() * Role.settings.flybyJitter * 2))
    Role.metrics.flybys = Role.metrics.flybys + 1
    store.flybyRolled = nil
    Role.dirty()
    return true
end

function Role.firstWorldStep(store, clock)
    if not Role.lab("helipolish_firstworld") or Role.remoteClient() then return false end
    local state = store.firstWorld
    local hours = tonumber(clock.hours) or 0
    if type(state) ~= "table" then
        state = {}
        if hours <= Role.settings.firstWorldStartHours then
            state.dueHour = hours + Role.settings.firstWorldHours
        else
            state.done, state.skipped = true, "old_save"
        end
        store.firstWorld = state
        Role.dirty()
        Role.log("first world flyby " .. (state.done == true and "skipped, old save" or "armed for hour " .. tostring(state.dueHour))
            .. " world_hours=" .. string.format("%.2f", hours))
        return false
    end
    if state.done == true or tonumber(state.dueHour) == nil or hours < state.dueHour then return false end
    local calm = ProjectALife.HeliCalm
    if calm ~= nil and calm.anyFlown() then
        state.done, state.skipped = true, "counted"
        Role.dirty()
        Role.log("first world flyby skipped, an earlier helicopter counted as the first world_hours=" .. string.format("%.2f", hours))
        return false
    end
    local now = Role.nowMs()
    if now < (Role.firstWorldRetryAtMs or 0) then return false end
    Role.firstWorldRetryAtMs = now + Role.settings.firstWorldRetryMs
    local ok = Role.fire("firstworld", false, false, true)
    if not ok then
        state.tries = (tonumber(state.tries) or 0) + 1
        return false
    end
    state.done, state.firedHour = true, hours
    Role.log("first world flyby launched world_hours=" .. string.format("%.2f", hours))
    Role.metrics.firstWorld = (Role.metrics.firstWorld or 0) + 1
    Role.dirty()
    return true
end

function Role.parkVanilla(store, clock)
    if Role.engineOption() <= 1 then return false end
    if store.owned ~= true then Role.takeOver(store, clock) end
    if clock.engineDay ~= Role.settings.parkedDay then Role.setEngineDay(clock, Role.settings.parkedDay) end
    return true
end

function Role.check()
    Role.metrics.checks = Role.metrics.checks + 1
    local clock = Role.clock()
    if clock == nil then return false end
    local store = Role.store()
    if Role.lab("heli_off_total") and ProjectALife.HeliCalm ~= nil and ProjectALife.HeliCalm.off() then
        Role.parkVanilla(store, clock)
        return false
    end
    if not Role.allowed() then
        if store.owned == true then Role.release(store, clock) end
        return false
    end
    if ProjectALife.HeliCalm ~= nil and ProjectALife.HeliCalm.off() then return false end
    if Role.firstWorldStep(store, clock) then return true end
    if Role.vanillaOn() then
        if Role.vanillaStep(store, clock) then return true end
    elseif store.owned == true then
        Role.release(store, clock)
    end
    return Role.flybyStep(store, clock)
end

function Role.tick()
    if type(isClient) == "function" and isClient()
            and not ProjectALife.MpGate.hostRuns() then return end
    local now = Role.nowMs()
    if now < (Role.nextCheckAtMs or 0) then return end
    Role.nextCheckAtMs = now + Role.settings.checkMs
    return Role.check()
end

function Role.noiseRadius(flight)
    local base = Role.noiseBase()
    if base <= 0 then return 0 end
    local settings = Role.settings
    local multiplier = settings.phaseMul[tostring(flight.phase)] or 0.6
    local altitude = settings.altBase - (tonumber(flight.heightM) or 18) / settings.altSpan
    altitude = math.max(settings.altMin, math.min(settings.altMax, altitude))
    return math.floor(base * multiplier * altitude + 0.5001)
end

function Role.vanillaDraw(flight)
    if flight.id == nil or not Role.lab("heli_vanilla_draw") then return false end
    if flight.vanillaEvent == true then return true end
    local arrival = ProjectALife.HeliArrival
    if arrival == nil or type(arrival.vanilla) ~= "table" or arrival.vanilla[flight.id] ~= true then return false end
    flight.vanillaEvent = true
    return true
end

function Role.drawNoise(flight, now)
    local settings = Role.settings
    local phase = flight.phase
    local gap = (phase == "orbiting" or phase == "hovering") and settings.noiseGapHoverMs or settings.noiseGapMs
    local last = tonumber(flight.noiseAtMs) or -1e9
    if now - last < gap then return false end
    flight.noiseAtMs = now
    local radius = Role.noiseRadius(flight)
    if radius <= 0 then return false end
    if radius < settings.vanillaRadius then radius = settings.vanillaRadius end
    local volume = math.max(settings.noiseVolume, settings.vanillaVolume)
    Role.metrics.noises = Role.metrics.noises + 1
    Role.metrics.drawNoises = (Role.metrics.drawNoises or 0) + 1
    if type(Role.adapters.noise) == "function" then return Role.adapters.noise(flight.x, flight.y, 0, radius, volume) end
    local support = ProjectALife.Support
    if support ~= nil and type(support.worldNoise) == "function" then
        support.worldNoise(flight.x, flight.y, 0, radius, volume)
        return true
    end
    if type(addSound) == "function" then addSound(nil, math.floor(flight.x), math.floor(flight.y), 0, radius, volume) end
    return true
end

function Role.noiseOn()
    local options = ProjectALife.Options
    return options == nil or type(options.heliAttractZombies) ~= "function" or options.heliAttractZombies() == true
end

function Role.noise(flight, now)
    if type(flight) ~= "table" then return false end
    local phase = flight.phase
    if phase == "done" or phase == "crashing" or phase == "crashed" then return false end
    if (tonumber(flight.damage) or 0) >= 3 then return false end
    if Role.vanillaDraw(flight) then return Role.drawNoise(flight, now) end
    if not Role.noiseOn() then return false end
    local settings = Role.settings
    local gap = (phase == "orbiting" or phase == "hovering") and settings.noiseGapHoverMs or settings.noiseGapMs
    if now - (tonumber(flight.noiseAtMs) or -1e9) < gap then return false end
    flight.noiseAtMs = now
    local radius = Role.noiseRadius(flight)
    if radius <= 0 then return false end
    Role.metrics.noises = Role.metrics.noises + 1
    if type(Role.adapters.noise) == "function" then return Role.adapters.noise(flight.x, flight.y, 0, radius, settings.noiseVolume) end
    local support = ProjectALife.Support
    if support ~= nil and type(support.worldNoise) == "function" then
        support.worldNoise(flight.x, flight.y, 0, radius, settings.noiseVolume)
        return true
    end
    if type(addSound) == "function" then
        addSound(nil, math.floor(flight.x), math.floor(flight.y), 0, radius, settings.noiseVolume)
    end
    return true
end

if Events ~= nil and Events.OnTick ~= nil then
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeHeliRole", Role.tick)
    else Events.OnTick.Add(Role.tick) end
end

return Role
