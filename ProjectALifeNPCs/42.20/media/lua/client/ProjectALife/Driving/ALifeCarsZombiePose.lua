require "ProjectALife/Core/ALifeSafeCall"
ProjectALife = ProjectALife or {}

local P = {
    settings = { holdMs = 3000, tickMs = 250, scanMs = 2000, rowMs = 1000, prefix = "ALifeCar" },
    marked = setmetatable({}, { __mode = "k" }),
    metrics = { marked = 0, scanned = 0, resets = 0, knockFixes = 0 },
    tickAt = -1e12, scanAt = -1e12, rowAt = -1e12, rowOn = false,
}
ProjectALife.CarsZombiePose = P

function P.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function P.enabled(now)
    now = now or P.now()
    if now - P.rowAt >= P.settings.rowMs or now < P.rowAt then
        P.rowAt = now
        local e = ProjectALife.Experiments
        P.rowOn = e ~= nil and type(e.enabled) == "function" and e.enabled("cars4_zombie_pose_reset") == true
    end
    return P.rowOn
end

function P.note(zombie, kind, now)
    if zombie == nil or not P.enabled(now) then return end
    P.marked[zombie] = { at = now or P.now(), kind = kind }
    P.metrics.marked = P.metrics.marked + 1
end

function P.carBump(zombie)
    if type(zombie.getBumpType) ~= "function" then return false end
    local bump = zombie:getBumpType()
    return type(bump) == "string" and string.sub(bump, 1, #P.settings.prefix) == P.settings.prefix
end

function P.standingKnock(zombie)
    if type(zombie.isKnockedDown) ~= "function" or type(zombie.isOnFloor) ~= "function" then return false end
    return zombie:isKnockedDown() == true and zombie:isOnFloor() ~= true
end

function P.stagger(zombie)
    return type(zombie.isStaggerBack) == "function" and zombie:isStaggerBack() == true
end

function P.local_(zombie)
    if type(zombie.isRemoteZombie) == "function" and zombie:isRemoteZombie() == true then return false end
    return true
end

function P.reset(zombie, kind)
    if type(zombie.setBumpType) == "function" then zombie:setBumpType("") end
    if type(zombie.setBumpDone) == "function" then zombie:setBumpDone(true) end
    if type(zombie.setVariable) == "function" then
        zombie:setVariable("BumpDone", true)
        zombie:setVariable("BumpAnimFinished", true)
    end
    if type(zombie.setStaggerBack) == "function" then zombie:setStaggerBack(false) end
    if type(zombie.setHitReaction) == "function" then zombie:setHitReaction("") end
    if kind == "knock" and P.local_(zombie) and P.standingKnock(zombie) and type(zombie.setKnockedDown) == "function" then
        zombie:setKnockedDown(false)
        P.metrics.knockFixes = P.metrics.knockFixes + 1
    end
    P.metrics.resets = P.metrics.resets + 1
end

function P.held(zombie, kind)
    if P.carBump(zombie) or P.stagger(zombie) then return true end
    return kind == "knock" and P.standingKnock(zombie)
end

function P.busy(zombie, now)
    local attack = ProjectALife.ZombieCarAttack
    local strike = attack ~= nil and type(attack.strikes) == "table" and attack.strikes[zombie] or nil
    return strike ~= nil and type(strike.startMs) == "number" and now - strike.startMs < P.settings.holdMs
end

function P.scan(now)
    if type(getCell) ~= "function" then return end
    local cell = getCell()
    local list = cell ~= nil and type(cell.getZombieList) == "function" and cell:getZombieList() or nil
    if list == nil then return end
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        if z ~= nil and P.marked[z] == nil and P.carBump(z) then
            P.marked[z] = { at = now, kind = "scan" }
            P.metrics.scanned = P.metrics.scanned + 1
        end
    end
end

function P.tick()
    local now = P.now()
    if now - P.tickAt < P.settings.tickMs and now >= P.tickAt then return end
    P.tickAt = now
    if not P.enabled(now) then return end
    if now - P.scanAt >= P.settings.scanMs or now < P.scanAt then
        P.scanAt = now
        P.scan(now)
    end
    local done = nil
    for zombie, rec in pairs(P.marked) do
        local dead = type(zombie.isDead) == "function" and zombie:isDead() == true
        if dead or now < rec.at then
            done = done or {}
            done[#done + 1] = zombie
        elseif now - rec.at >= P.settings.holdMs and not P.busy(zombie, now) then
            if P.held(zombie, rec.kind) then P.reset(zombie, rec.kind) end
            done = done or {}
            done[#done + 1] = zombie
        end
    end
    if done ~= nil then
        for i = 1, #done do P.marked[done[i]] = nil end
    end
end

function P.install()
    if P.installed then return end
    local attack = ProjectALife.ZombieCarAttack
    if attack ~= nil and type(attack.began) == "function" then
        local began = attack.began
        attack.began = function(zombie, car, actor, member, now)
            began(zombie, car, actor, member, now)
            P.note(zombie, "car", now)
        end
    end
    local plough = ProjectALife.CarPlough
    if plough ~= nil and type(plough.strike) == "function" then
        local strike = plough.strike
        plough.strike = function(zombie, kmh, driver, now)
            local hit = strike(zombie, kmh, driver, now)
            if hit then P.note(zombie, "knock", now) end
            return hit
        end
    end
    P.installed = true
end

function P.qaLine()
    local m = P.metrics
    return string.format("[ALIFE-QA] CarsZombiePose: row=%s marked=%d scanned=%d resets=%d knockFixes=%d",
        tostring(P.enabled()), m.marked, m.scanned, m.resets, m.knockFixes)
end

if Events ~= nil then
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(P.install) end
    if Events.OnTick ~= nil then Events.OnTick.Add(ProjectALife.SafeCall ~= nil and ProjectALife.SafeCall.wrap("tick:P.tick", P.tick) or P.tick) end
end

return P
