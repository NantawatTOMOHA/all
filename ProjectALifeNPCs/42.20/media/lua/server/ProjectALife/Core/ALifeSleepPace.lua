ProjectALife = ProjectALife or {}

if ProjectALife.SleepPace ~= nil then return ProjectALife.SleepPace end

-- Work that the engine fires every game minute (the checkpoint flush, the live settings read) runs on a real-time
-- floor while every player sleeps: a game minute is then about 50 ms and the flush used to run 20 times a real
-- second. Awake nothing changes. A skipped minute loses nothing:
-- the next one writes the newer state, and saving still flushes everything.
local Pace = {
    settings = { minuteGapMs = 2000 },
    lastMinuteMs = nil,
    adapters = {},
    metrics = { minutesRan = 0, minutesDeferred = 0 },
}
ProjectALife.SleepPace = Pace

function Pace.on(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Pace.minuteDue(now)
    if not Pace.on("sleep_pace") or not Pace.everyoneAsleep() then return true end
    now = tonumber(now)
    if now == nil then return true end
    local last = Pace.lastMinuteMs
    if last ~= nil and now >= last and now - last < Pace.settings.minuteGapMs then
        Pace.metrics.minutesDeferred = Pace.metrics.minutesDeferred + 1
        return false
    end
    Pace.lastMinuteMs = now
    Pace.metrics.minutesRan = Pace.metrics.minutesRan + 1
    return true
end

-- Rolls that are due every so many game minutes (outpost rolls, encounter rolls, raid checks) are checked on real-time
-- ticks. Scheduling the next one from "now" drops whatever came due between ticks, and while players sleep one tick
-- spans 20 to 40 game minutes, so the faster sleep runs the fewer rolls a game hour gets. The next due time is taken
-- from the previous due time instead, so a roll that was owed runs on the next tick, one per tick; more than
-- carryMax intervals behind (a load, a long pause) starts over from now as before. Only while every player sleeps:
-- awake the schedule is the same as before. Rolls due more often than a sleeping tick still get one per tick.
Pace.settings.carryMax = 4
Pace.settings.asleepCheckMs = 1000

-- True while every connected player sleeps (single player: the one player). Read at most once a real second.
function Pace.everyoneAsleep()
    if type(Pace.adapters) == "table" and type(Pace.adapters.everyoneAsleep) == "function" then return Pace.adapters.everyoneAsleep() == true end
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    if Pace.asleepAt ~= nil and now >= Pace.asleepAt and now - Pace.asleepAt < Pace.settings.asleepCheckMs then return Pace.asleepNow == true end
    local asleep, seen = true, 0
    pcall(function()
        if type(isServer) == "function" and isServer() then
            local list = getOnlinePlayers()
            for i = 0, list:size() - 1 do
                seen = seen + 1
                if not list:get(i):isAsleep() then asleep = false end
            end
        else
            for i = 0, 3 do
                local player = getSpecificPlayer(i)
                if player ~= nil then
                    seen = seen + 1
                    if not player:isAsleep() then asleep = false end
                end
            end
        end
    end)
    Pace.asleepAt, Pace.asleepNow = now, asleep and seen > 0
    return Pace.asleepNow
end

function Pace.nextDue(previousDue, hours, gapHours)
    hours, gapHours = tonumber(hours), tonumber(gapHours)
    if hours == nil or gapHours == nil or gapHours <= 0 then return hours end
    local fresh = hours + gapHours
    if not Pace.on("sleep_pace") or not Pace.everyoneAsleep() then return fresh end
    local due = tonumber(previousDue)
    if due == nil or due <= 0 or hours < due or hours - due >= gapHours * Pace.settings.carryMax then return fresh end
    Pace.metrics.carried = (Pace.metrics.carried or 0) + (hours - due >= gapHours and 1 or 0)
    return due + gapHours
end

return Pace
