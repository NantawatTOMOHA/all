require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Factions/ALifeFollowBData"

ProjectALife = ProjectALife or {}

local FB = { jobs = {}, order = {}, adapters = {}, lastMs = 0, metrics = { ticks = 0, runs = 0, faults = 0 } }
ProjectALife.FollowB = FB

function FB.on(name)
    local experiments = ProjectALife.Experiments
    if experiments == nil or type(experiments.enabled) ~= "function" then return false end
    return experiments.enabled(name) == true
end

function FB.nowMs()
    if type(FB.adapters.nowMs) == "function" then return FB.adapters.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function FB.hours()
    if type(FB.adapters.hours) == "function" then return FB.adapters.hours() end
    if type(getGameTime) ~= "function" then return 0 end
    local time = getGameTime()
    if time == nil or type(time.getWorldAgeHours) ~= "function" then return 0 end
    return tonumber(time:getWorldAgeHours()) or 0
end

function FB.authoritative()
    if type(FB.adapters.authoritative) == "function" then return FB.adapters.authoritative() == true end
    local speech = ProjectALife.Speech
    if speech ~= nil and type(speech.authoritative) == "function" then return speech.authoritative() == true end
    return true
end

function FB.every(name, ms, fn)
    local job = FB.jobs[name]
    if job == nil then
        job = { name = name, nextMs = 0 }
        FB.jobs[name] = job
        FB.order[#FB.order + 1] = job
    end
    job.ms, job.fn = ms, fn
    return job
end

function FB.tick(now)
    now = tonumber(now) or FB.nowMs()
    FB.metrics.ticks = FB.metrics.ticks + 1
    for index = 1, #FB.order do
        local job = FB.order[index]
        if now >= job.nextMs then
            job.nextMs = now + job.ms
            FB.metrics.runs = FB.metrics.runs + 1
            local ok, err = pcall(job.fn, now)
            if not ok then
                FB.metrics.faults = FB.metrics.faults + 1
                if FB.metrics.faults <= 3 then print("[ALIFE] followb " .. job.name .. " failed: " .. string.sub(tostring(err), 1, 160)) end
            end
        end
    end
end

function FB.players()
    local locator = ProjectALife.PlayerLocator
    if locator == nil or type(locator.list) ~= "function" then return {} end
    return locator.list()
end

function FB.xy(thing)
    if thing == nil or type(thing.getX) ~= "function" then return nil end
    return thing:getX(), thing:getY(), thing:getZ()
end

function FB.flat(ax, ay, bx, by)
    if ax == nil or bx == nil then return math.huge end
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

function FB.bindings()
    local watchdog = ProjectALife.Watchdog
    if watchdog == nil or type(watchdog.bindings) ~= "table" then return nil end
    return watchdog.bindings
end

function FB.read(uid)
    local registry = ProjectALife.ActorRegistry
    if registry == nil or type(registry.read) ~= "function" then return nil end
    return registry.read(uid)
end

function FB.write(uid, mutate)
    local talk = ProjectALife.Talk
    if talk ~= nil and type(talk.writeMemory) == "function" then return talk.writeMemory(uid, mutate) end
    return false
end

function FB.install()
    if ProjectALife.Handlers ~= nil and type(ProjectALife.Handlers.add) == "function" then
        ProjectALife.Handlers.add("OnTick", "ALifeFollowB", function() FB.tick() end, { every = 20 })
    end
end

FB.install()

return FB
