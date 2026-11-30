require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Shells/ALifeAnimations"
require "ProjectALife/Anim/ALifeAnimActs"

ProjectALife = ProjectALife or {}

local Experiments = ProjectALife.Experiments
local Acts = ProjectALife.AnimActs

local Refuel = {
    byQ = setmetatable({}, { __mode = "v" }),
    settings = { reachTiles = 7, fillShare = 0.4, minSplitMs = 4000 },
    metrics = { begun = 0, refused = 0, finished = 0, noBody = 0 },
}
ProjectALife.AnimRefuel = Refuel

function Refuel.reset()
    Refuel.byQ = setmetatable({}, { __mode = "v" })
    Refuel.metrics = { begun = 0, refused = 0, finished = 0, noBody = 0 }
end

function Refuel.shellOf(uid)
    local watchdog = ProjectALife.Watchdog
    local bindings = watchdog ~= nil and type(watchdog.bindings) == "table" and watchdog.bindings or nil
    local binding = bindings ~= nil and bindings[uid] or nil
    return binding ~= nil and binding.shell or nil
end

function Refuel.distance(shell, car)
    local dx, dy = shell:getX() - car:getX(), shell:getY() - car:getY()
    return math.sqrt(dx * dx + dy * dy)
end

function Refuel.pickBody(q, car)
    local uids = type(q) == "table" and q.renderedUids or nil
    if type(uids) ~= "table" then return nil end
    local best, bestDistance
    for index = 1, #uids do
        local shell = Refuel.shellOf(uids[index])
        if shell ~= nil and Acts.state[shell] == nil and not Acts.dead(shell)
                and not (type(shell.getVehicle) == "function" and shell:getVehicle() ~= nil) then
            local gap = Refuel.distance(shell, car)
            if gap <= Refuel.settings.reachTiles and (bestDistance == nil or gap < bestDistance) then
                best, bestDistance = shell, gap
            end
        end
    end
    return best
end

function Refuel.stepsFor(source, ms)
    ms = math.max(Acts.settings.minStepMs, tonumber(ms) or 0)
    if (source == "pump" or source == "siphon") and ms >= Refuel.settings.minSplitMs then
        local fill = math.floor(ms * Refuel.settings.fillShare)
        return { { preset = "refuel_fill", ms = fill }, { preset = "refuel_pour", ms = ms - fill } }
    end
    return { { preset = "refuel_pour", ms = ms } }
end

function Refuel.begin(shell, car, source, ms, alive, owner)
    if shell == nil or car == nil then return false end
    local started, reason = Acts.start(shell, "refuel", {
        steps = Refuel.stepsFor(source, ms), owner = owner, alive = alive,
        faceX = car:getX(), faceY = car:getY(),
    })
    if started ~= true then
        Refuel.metrics.refused = Refuel.metrics.refused + 1
        Refuel.metrics.lastRefusal = reason
        return false
    end
    Refuel.metrics.begun = Refuel.metrics.begun + 1
    return true
end

function Refuel.beginForSquad(q, car, plan, now)
    if type(q) ~= "table" or car == nil or type(plan) ~= "table" or not Experiments.enabled("anim_refuel") then return false end
    local shell = Refuel.pickBody(q, car)
    if shell == nil then
        Refuel.metrics.noBody = Refuel.metrics.noBody + 1
        return false
    end
    local qid = q.id
    local function pending()
        local server = ProjectALife.Cars2Server
        return server ~= nil and type(server.live) == "table" and server.live[qid] ~= nil
    end
    local ms = (tonumber(plan.seconds) or 0) * 1000
    if not Refuel.begin(shell, car, plan.source, ms, pending, "cars2:" .. tostring(qid)) then return false end
    Refuel.byQ[qid] = shell
    return true
end

function Refuel.finishForSquad(q)
    local qid = type(q) == "table" and q.id or nil
    local shell = qid ~= nil and Refuel.byQ[qid] or nil
    if qid ~= nil then Refuel.byQ[qid] = nil end
    if shell == nil then return false end
    Refuel.metrics.finished = Refuel.metrics.finished + 1
    return Acts.stop(shell, "done")
end

return Refuel
