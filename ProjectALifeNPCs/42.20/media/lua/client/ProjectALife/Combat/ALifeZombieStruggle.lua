require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Anim/ALifeAnim3"
require "ProjectALife/Combat/ALifeHordeRelations"
require "ProjectALife/Core/ALifeLeakSweep"

ProjectALife = ProjectALife or {}

local Struggle = {
    data = { bump = "ALifeZombieMiss", cooldownMs = 2500, reachSquared = 12.25 },
    last = setmetatable({}, { __mode = "k" }),
    installed = false,
}
ProjectALife.ZombieStruggle = Struggle
if ProjectALife.LeakSweep ~= nil then ProjectALife.LeakSweep.add(Struggle, "last") end

function Struggle.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Struggle.play(zombie, bite, now)
    local metrics = ProjectALife.Anim3.metrics
    local horde = ProjectALife.HordeRelations
    if zombie == nil or bite == nil or bite.actor == nil or bite.escapeTest == true
            or not ProjectALife.Anim3.on("anim3_zombie_struggle") then
        return false
    end
    now = now or Struggle.now()
    local last = Struggle.last[zombie]
    if last ~= nil and now - last < Struggle.data.cooldownMs then
        metrics.strugglesSkipped = metrics.strugglesSkipped + 1
        return false
    end
    if zombie:isDead() or not horde.bitePlaying(zombie) then
        metrics.strugglesSkipped = metrics.strugglesSkipped + 1
        return false
    end
    local dx, dy = zombie:getX() - bite.actor:getX(), zombie:getY() - bite.actor:getY()
    if dx * dx + dy * dy > Struggle.data.reachSquared then
        metrics.strugglesSkipped = metrics.strugglesSkipped + 1
        return false
    end
    Struggle.last[zombie] = now
    zombie:setBumpFall(false)
    zombie:setVariable("BumpFall", false)
    zombie:setBumpType(Struggle.data.bump)
    zombie:setBumpDone(false)
    zombie:setVariable("BumpDone", false)
    zombie:setVariable("BumpAnimFinished", false)
    metrics.struggles = metrics.struggles + 1
    return true
end

function Struggle.install()
    local horde = ProjectALife.HordeRelations
    if Struggle.installed or horde == nil or type(horde.landBite) ~= "function" then return false end
    local original = horde.landBite
    Struggle.original = original
    horde.landBite = function(zombie, bite, now)
        local landed = original(zombie, bite, now)
        if landed ~= true then pcall(Struggle.play, zombie, bite, now) end
        return landed
    end
    Struggle.installed = true
    return true
end

Struggle.install()

return Struggle
