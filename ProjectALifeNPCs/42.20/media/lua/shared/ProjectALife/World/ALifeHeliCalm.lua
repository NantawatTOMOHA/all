require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeOptions"

ProjectALife = ProjectALife or {}

local Calm = {
    adapters = {},
    data = {
        firstGapHours = { 2, 3 },
        gapHours = { 6, 12 },
        perDay = 2,
        schedule = {
            { fromDay = 0, perDay = 2 },
            { fromDay = 4, everyDays = 2 },
            { fromDay = 8, everyDays = 3 },
            { fromDay = 15, everyDays = 4 },
            { fromDay = 30, everyDays = 5 },
            { fromDay = 60, everyDays = 6 },
        },
        cooldownHours = 3,
        windowFrom = 6,
        windowTo = 21,
        musicPerDay = 1,
        musicGapDays = 0,
        campGapHours = 6,
        campRadius = 120,
        campKeep = 8,
    },
    fallback = {},
}
ProjectALife.HeliCalm = Calm

function Calm.reset()
    Calm.adapters = {}
    Calm.fallback = {}
end

function Calm.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled("helifreq_calm") == true
end

function Calm.store()
    if type(Calm.adapters.store) == "function" then
        local supplied = Calm.adapters.store()
        if type(supplied) == "table" then return supplied end
    end
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.bucket) == "function" then
        local value = persistence.bucket("heliCalm", {})
        if type(value) == "table" then return value end
    end
    return Calm.fallback
end

function Calm.dirty()
    if type(Calm.adapters.dirty) == "function" then return Calm.adapters.dirty() end
    local persistence = ProjectALife.Persistence
    if persistence ~= nil and type(persistence.touch) == "function" then persistence.touch() end
end

function Calm.off()
    local options = ProjectALife.Options
    return options ~= nil and type(options.heliOff) == "function" and options.heliOff() == true
end

function Calm.scale()
    local options = ProjectALife.Options
    if options == nil or type(options.heliGapScale) ~= "function" then return 1 end
    local scale = tonumber(options.heliGapScale())
    if scale == nil or scale <= 0 then return 1 end
    return scale
end

function Calm.tierGap(day)
    local pick = Calm.data.schedule[1]
    day = tonumber(day) or 0
    for _, tier in ipairs(Calm.data.schedule) do
        if day >= tier.fromDay then pick = tier end
    end
    local scale = Calm.scale()
    if pick.everyDays ~= nil then return 24 * pick.everyDays * scale end
    return 24 * scale / pick.perDay
end

function Calm.natural(base, hours)
    local scale = Calm.scale()
    if not Calm.on() then
        local first, gap = base.firstGapHours, base.gapHours
        return {
            firstGapHours = { first[1], first[2] },
            gapHours = { gap[1] * scale, gap[2] * scale },
            perDay = math.max(1, math.floor(base.perDay / scale + 0.5)),
        }
    end
    local source = Calm.data
    local floor = Calm.tierGap(math.floor((tonumber(hours) or 0) / 24))
    local first, gap = source.firstGapHours, source.gapHours
    return {
        firstGapHours = { first[1], first[2] },
        gapHours = { math.max(gap[1] * scale, floor), math.max(gap[2] * scale, floor) },
        perDay = math.max(1, math.ceil(24 / floor - 0.0001)),
    }
end

function Calm.inWindow(tod)
    tod = tonumber(tod)
    if tod == nil or not Calm.on() then return true end
    return tod >= Calm.data.windowFrom and tod < Calm.data.windowTo
end

function Calm.dayCount(hours)
    local store = Calm.store()
    if store.dayNo ~= math.floor((tonumber(hours) or 0) / 24) then return 0 end
    return tonumber(store.dayCount) or 0
end

function Calm.blocked(hours, ignoreCap)
    if not Calm.on() then return false end
    hours = tonumber(hours) or 0
    local last = tonumber(Calm.store().lastHour)
    if last ~= nil and hours >= last and hours - last < Calm.data.cooldownHours then return true end
    if ignoreCap == true then return false end
    return last ~= nil and hours >= last and hours - last < Calm.tierGap(math.floor(hours / 24))
end

function Calm.mark(hours)
    local store = Calm.store()
    hours = tonumber(hours) or 0
    local day = math.floor(hours / 24)
    if store.dayNo ~= day then store.dayNo, store.dayCount = day, 0 end
    store.dayCount = (tonumber(store.dayCount) or 0) + 1
    store.lastHour = hours
    store.count = (tonumber(store.count) or 0) + 1
    Calm.dirty()
end

function Calm.lastHour()
    return tonumber(Calm.store().lastHour)
end

function Calm.anyFlown()
    return Calm.on() and Calm.lastHour() ~= nil
end

function Calm.dayNow()
    if type(Calm.adapters.day) == "function" then return Calm.adapters.day() end
    local day, hours = 0, 0
    if type(getGameTime) == "function" then
        pcall(function() day = getGameTime():getNightsSurvived() end)
        pcall(function() hours = getGameTime():getWorldAgeHours() end)
    end
    if ProjectALife.Experiments == nil then return math.floor(tonumber(day) or 0) end
    return ProjectALife.Experiments.worldDay(day, hours)
end

function Calm.hoursNow()
    if type(Calm.adapters.hours) == "function" then return tonumber(Calm.adapters.hours()) or 0 end
    local hours = 0
    if type(getGameTime) == "function" then
        pcall(function() hours = getGameTime():getWorldAgeHours() end)
    end
    return tonumber(hours) or 0
end

function Calm.campOn()
    local lab = ProjectALife.Experiments
    if lab == nil or lab.enabled("heli_orbit_cap") ~= true then return false end
    local options = ProjectALife.Options
    return options ~= nil and type(options.heliOrbitCapS) == "function" and options.heliOrbitCapS() > 0
end

function Calm.campBlocked(x, y, hours)
    if not Calm.campOn() then return false end
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return false end
    hours = tonumber(hours) or Calm.hoursNow()
    local rows = Calm.store().camp
    if type(rows) ~= "table" then return false end
    local gap, radius = Calm.data.campGapHours, Calm.data.campRadius
    for _, row in ipairs(rows) do
        local age = hours - (tonumber(row.h) or -1e9)
        if age >= 0 and age < gap then
            local dx, dy = x - (tonumber(row.x) or 0), y - (tonumber(row.y) or 0)
            if dx * dx + dy * dy <= radius * radius then return true end
        end
    end
    return false
end

function Calm.campHeld(player)
    if player == nil or not Calm.campOn() then return false end
    local x, y
    pcall(function() x, y = player:getX(), player:getY() end)
    return Calm.campBlocked(x, y)
end

function Calm.campMark(x, y, hours)
    if not Calm.campOn() then return false end
    x, y = tonumber(x), tonumber(y)
    if x == nil or y == nil then return false end
    hours = tonumber(hours) or Calm.hoursNow()
    local store = Calm.store()
    local kept = {}
    if type(store.camp) == "table" then
        for _, row in ipairs(store.camp) do
            local age = hours - (tonumber(row.h) or -1e9)
            if age >= 0 and age < Calm.data.campGapHours and #kept < Calm.data.campKeep then kept[#kept + 1] = row end
        end
    end
    kept[#kept + 1] = { x = math.floor(x), y = math.floor(y), h = hours }
    store.camp = kept
    Calm.dirty()
    return true
end

function Calm.musicAllowed(key)
    if not Calm.on() then return true end
    key = tostring(key or "world")
    local book = Calm.store().music
    if type(book) ~= "table" then return true end
    local row = book[key]
    if type(row) ~= "table" then return true end
    local since = Calm.dayNow() - (tonumber(row.day) or -1e9)
    if since < 0 or since >= (tonumber(Calm.data.musicGapDays) or 1) then return true end
    return (tonumber(row.count) or 0) < Calm.data.musicPerDay
end

function Calm.musicUsed(key)
    if not Calm.on() then return end
    key = tostring(key or "world")
    local store = Calm.store()
    if type(store.music) ~= "table" then store.music = {} end
    local day = Calm.dayNow()
    local row = store.music[key]
    if type(row) ~= "table" or row.day ~= day then
        row = { day = day, count = 0 }
        store.music[key] = row
    end
    row.count = row.count + 1
    Calm.dirty()
end

return Calm
