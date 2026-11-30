require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Rope = {
    adapters = {},
    data = {
        releaseMs = 450,
        deployMs = 1000,
        settleMs = 800,
        retractMs = 900,
        tickMs = 50,
        whipPower = 1.7,
        swayHz = 2.6,
        swayLag = 0.4,
        swayFrom = 0.35,
        swayThreshold = 0.3,
        minSegments = 3,
        throwMs = 1500,
        throwVar = "ALifeRopeThrow",
        descendVar = "ALifeRappel",
    },
    letters = { "S", "L", "R" },
    states = {},
    metrics = { deployed = 0, retracted = 0, instant = 0, cleared = 0, toggles = 0, ticks = 0, thrown = 0 },
}
ProjectALife.HeliRope = Rope

function Rope.reset()
    Rope.adapters = {}
    Rope.states = {}
    Rope.metrics = { deployed = 0, retracted = 0, instant = 0, cleared = 0, toggles = 0, ticks = 0, thrown = 0 }
end

function Rope.now()
    if type(Rope.adapters.now) == "function" then return Rope.adapters.now() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Rope.ropesOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("helirope_ropes") == true
end

function Rope.throwOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("helirope_throw") == true
end

function Rope.names(set)
    if set.names ~= nil then return set.names end
    local names = {}
    for code = 1, #Rope.letters do
        local row = {}
        for level = 1, set.count do row[level] = string.format("%s%02d", Rope.letters[code], level) end
        names[code] = row
    end
    set.names = names
    return names
end

function Rope.takes(profile)
    return profile ~= nil and type(profile.ropeSet) == "table" and Rope.ropesOn()
end

function Rope.target(set, flight)
    local metres = type(flight) == "table" and tonumber(flight.heightM) or nil
    if metres == nil or metres ~= metres then return set.count end
    local n = math.floor(metres + 0.5)
    if n < Rope.data.minSegments then n = Rope.data.minSegments end
    if n > set.count then n = set.count end
    return n
end

function Rope.newState(car, part, set)
    return { car = car, part = part, set = set, phase = "idle", t0 = 0, n = 0, shown = 0, from = 0, nextTick = 0, vis = {} }
end

function Rope.put(state, level, code)
    local old = state.vis[level] or 0
    if old == code then return false end
    local names = Rope.names(state.set)
    local part = state.part
    if old > 0 then part:setModelVisible(names[old][level], false) end
    if code > 0 then part:setModelVisible(names[code][level], true) end
    state.vis[level] = code
    Rope.metrics.toggles = Rope.metrics.toggles + 1
    return true
end

function Rope.blank(state)
    local names = Rope.names(state.set)
    for code = 1, #names do
        for level = 1, state.set.count do state.part:setModelVisible(names[code][level], false) end
    end
end

function Rope.hideAll(state)
    local changed = false
    for level = 1, state.set.count do
        if Rope.put(state, level, 0) then changed = true end
    end
    state.shown = 0
    return changed
end

function Rope.sway(state, level, t, amp)
    if amp <= 0 or level <= state.n * Rope.data.swayFrom then return 1 end
    local wave = math.sin(t * 0.001 * Rope.data.swayHz * 6.2831853 - level * Rope.data.swayLag) * amp
    if wave > Rope.data.swayThreshold then return 2 end
    if wave < -Rope.data.swayThreshold then return 3 end
    return 1
end

function Rope.paint(state, shown, t, amp)
    local changed = false
    for level = 1, state.set.count do
        local code = 0
        if level <= shown then code = Rope.sway(state, level, t, amp) end
        if Rope.put(state, level, code) then changed = true end
    end
    state.shown = shown
    return changed
end

function Rope.frame(state, now)
    local data = Rope.data
    local t = now - state.t0
    if state.phase == "deploy" then
        if not Rope.throwOn() then
            Rope.paint(state, state.n, t, 0)
            state.phase = "hold"
            return true
        end
        local u = (t - data.releaseMs) / data.deployMs
        if u <= 0 then return false end
        if u > 1 then u = 1 end
        local shown = math.ceil(state.n * u ^ data.whipPower)
        local amp = 1
        if u >= 1 then
            amp = 1 - (t - data.releaseMs - data.deployMs) / data.settleMs
            if amp < 0 then amp = 0 end
        end
        Rope.paint(state, shown, t, amp)
        if amp <= 0 and shown >= state.n then state.phase = "hold" end
        return true
    end
    if state.phase == "retract" then
        local u = t / data.retractMs
        if not Rope.throwOn() or u >= 1 then
            Rope.hideAll(state)
            state.phase = "idle"
            return true
        end
        Rope.paint(state, math.floor(state.from * (1 - u)), t, 0)
        return true
    end
    return false
end

function Rope.drive(car, key, profile, on, flight, instant)
    local set = profile.ropeSet
    local state = Rope.states[key]
    if state == nil or state.car ~= car then
        local part = car:getPartById(set.part)
        if part == nil or type(part.setModelVisible) ~= "function" then return nil end
        state = Rope.newState(car, part, set)
        if ProjectALife.Anim3 ~= nil then ProjectALife.Anim3.ladderHide(car, profile) end
        if ProjectALife.Driveby2 ~= nil and ProjectALife.Driveby2.on("driveby2_heli_fresh") then Rope.blank(state) end
        Rope.states[key] = state
    end
    if instant == true then
        Rope.metrics.instant = Rope.metrics.instant + 1
        state.phase = "idle"
        return Rope.hideAll(state)
    end
    local now = Rope.now()
    if on then
        if state.phase == "idle" or state.phase == "retract" then
            if state.phase == "retract" then state.t0 = now - Rope.data.releaseMs else state.t0 = now end
            state.n = Rope.target(set, flight)
            state.phase = "deploy"
            state.nextTick = 0
            Rope.metrics.deployed = Rope.metrics.deployed + 1
        end
    elseif state.phase == "deploy" or state.phase == "hold" then
        state.phase = "retract"
        state.t0 = now
        state.from = state.shown
        state.nextTick = 0
        Rope.metrics.retracted = Rope.metrics.retracted + 1
    end
    if state.phase == "idle" or state.phase == "hold" then return false end
    if now < state.nextTick then return false end
    state.nextTick = now + Rope.data.tickMs
    Rope.metrics.ticks = Rope.metrics.ticks + 1
    return Rope.frame(state, now)
end

function Rope.clear(car, key)
    local state = Rope.states[key]
    if state == nil then return false end
    Rope.states[key] = nil
    if state.car ~= car then return false end
    Rope.metrics.cleared = Rope.metrics.cleared + 1
    return Rope.hideAll(state)
end

function Rope.forget(key)
    Rope.states[key] = nil
end

function Rope.live()
    local count = 0
    for _, state in pairs(Rope.states) do
        if state.phase ~= "idle" then count = count + 1 end
    end
    return count
end

function Rope.qa()
    local m = Rope.metrics
    return "rope qa: deployed=" .. m.deployed .. " retracted=" .. m.retracted .. " instant=" .. m.instant
        .. " cleared=" .. m.cleared .. " thrown=" .. m.thrown .. " toggles=" .. m.toggles .. " ticks=" .. m.ticks
        .. " live=" .. Rope.live()
end

function Rope.noteThrow()
    Rope.metrics.thrown = Rope.metrics.thrown + 1
end

return Rope
