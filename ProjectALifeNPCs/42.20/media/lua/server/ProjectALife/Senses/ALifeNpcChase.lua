require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Chase = {
    data = {
        engageTiles = 12,
        contactTiles = 4,
        approachTiles = 30,
        approachMin = 0.5,
        awayDot = 0.35,
        defendTiles = 24,
        leashTiles = 20,
        noClosingMs = 6000,
        closeGain = 0.6,
        movedTiles = 2,
        growTiles = 3,
        resetGapMs = 3000,
        dropIgnoreMs = 6000,
        nearIgnoreMs = 3000,
        companionLeashTiles = 16,
        companionIgnoreMs = 4000,
        barkGapMs = 20000,
        sweepAt = 96,
        sweepAgeMs = 60000,
    },
    pursuit = {},
    pursuitCount = 0,
    recent = {},
    barkAt = {},
    barkCount = 0,
    metrics = {
        pursuitStarted = 0, pursuitDropped = 0, farZombieIgnored = 0, released = 0,
        barksHeld = 0, barksPlayed = 0, droppedBy = {},
    },
}
ProjectALife.NpcChase = Chase

function Chase.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(name) == true
end

function Chase.active()
    return Chase.on("nchase_threat") or Chase.on("nchase_leash") or Chase.on("nchase_companion")
end

function Chase.xy(body)
    if body == nil or type(body.getX) ~= "function" or type(body.getY) ~= "function" then return nil end
    return body:getX(), body:getY()
end

function Chase.away(shell, zombie)
    if type(zombie.isMoving) ~= "function" or zombie:isMoving() ~= true
            or type(zombie.getForwardDirection) ~= "function" then return false end
    local zx, zy = Chase.xy(zombie)
    local sx, sy = Chase.xy(shell)
    if zx == nil or sx == nil then return false end
    local forward = zombie:getForwardDirection()
    if forward == nil then return false end
    local dx, dy = zx - sx, zy - sy
    local span = math.sqrt(dx * dx + dy * dy)
    if span < 0.01 then return false end
    return (forward:getX() * dx + forward:getY() * dy) / span > Chase.data.awayDot
end

function Chase.approaching(shell, zombie)
    local perception = ProjectALife.Perception
    if perception == nil or type(perception.closingSpeed) ~= "function" then return false end
    local ok, speed = pcall(perception.closingSpeed, shell, zombie)
    return ok and (tonumber(speed) or 0) >= Chase.data.approachMin
end

function Chase.hunter(actor, shell, dist)
    local perception = ProjectALife.Perception
    local clear = ProjectALife.ClearMod
    if perception == nil or clear == nil or type(clear.profile) ~= "function" then return false end
    local profile = clear.profile(actor)
    if type(profile) ~= "table" or profile.clear ~= true then return false end
    local data = perception.dataOf(shell)
    local class = type(data) == "table" and data.ProjectALifeWeaponClass or nil
    if class ~= "rifle" and class ~= "handgun" then return false end
    return dist <= (tonumber(perception.zombieReach(shell)) or 0)
end

function Chase.sweep(now)
    for uid, entry in pairs(Chase.pursuit) do
        if now - entry.seenMs > Chase.data.sweepAgeMs then
            Chase.pursuit[uid] = nil
            Chase.pursuitCount = Chase.pursuitCount - 1
        end
    end
    for uid, at in pairs(Chase.barkAt) do
        if now - at > Chase.data.barkGapMs * 3 then
            Chase.barkAt[uid] = nil
            Chase.barkCount = Chase.barkCount - 1
        end
    end
end

function Chase.forget(uid)
    Chase.recent[uid] = nil
    if Chase.pursuit[uid] ~= nil then
        Chase.pursuit[uid] = nil
        Chase.pursuitCount = Chase.pursuitCount - 1
    end
    if Chase.barkAt[uid] ~= nil then
        Chase.barkAt[uid] = nil
        Chase.barkCount = Chase.barkCount - 1
    end
end

function Chase.track(uid, zombie, dist, nx, ny, now)
    local data = Chase.data
    local entry = Chase.pursuit[uid]
    if entry == nil or entry.zombie ~= zombie or now - entry.seenMs > data.resetGapMs then
        if entry == nil then
            Chase.pursuitCount = Chase.pursuitCount + 1
            if Chase.pursuitCount > data.sweepAt then Chase.sweep(now) end
        end
        entry = { zombie = zombie, startX = nx, startY = ny, startD = dist, bestD = dist,
            bestAtMs = now, bestX = nx, bestY = ny, seenMs = now }
        Chase.pursuit[uid] = entry
        Chase.metrics.pursuitStarted = Chase.metrics.pursuitStarted + 1
        return entry
    end
    entry.seenMs = now
    if dist < entry.bestD - data.closeGain then
        entry.bestD, entry.bestAtMs, entry.bestX, entry.bestY = dist, now, nx, ny
    end
    return entry
end

function Chase.leashed(entry, dist, nx, ny, now)
    local data = Chase.data
    if nx == nil then return nil end
    if (nx - entry.startX) ^ 2 + (ny - entry.startY) ^ 2 > data.leashTiles ^ 2 then return "leash" end
    local movedBest = math.sqrt((nx - entry.bestX) ^ 2 + (ny - entry.bestY) ^ 2)
    if movedBest < data.movedTiles then return nil end
    if dist >= entry.bestD + data.growTiles then return "moving_away" end
    if now - entry.bestAtMs >= data.noClosingMs then
        return "no_closing"
    end
    return nil
end

function Chase.nonThreat(actor, shell, zombie, dist, now)
    local data = Chase.data
    if Chase.approaching(shell, zombie) then
        if dist <= data.approachTiles then return nil end
        return "far"
    end
    local focus = ProjectALife.ZombieFocus
    if focus ~= nil and dist <= data.defendTiles and focus.targetsFriend(actor, shell, zombie, now) then return nil end
    if Chase.hunter(actor, shell, dist) then return nil end
    if Chase.away(shell, zombie) then return "moving_away" end
    local perception = ProjectALife.Perception
    if perception ~= nil and dist > (tonumber(perception.zombieReach(shell)) or 0) then return "far" end
    return "role"
end

function Chase.drop(uid, zombie, why, holdMs, now)
    local m = Chase.metrics
    m.pursuitDropped = m.pursuitDropped + 1
    m.droppedBy[why] = (m.droppedBy[why] or 0) + 1
    if why == "far" or why == "role" then m.farZombieIgnored = m.farZombieIgnored + 1 end
    Chase.recent[uid] = { zombie = zombie, untilMs = now + holdMs }
    if Chase.pursuit[uid] ~= nil then
        Chase.pursuit[uid] = nil
        Chase.pursuitCount = Chase.pursuitCount - 1
    end
    return false, holdMs
end

function Chase.judgeCompanion(actor, shell, zombie, dist, now)
    if not Chase.on("nchase_companion") or dist <= Chase.data.contactTiles then return nil end
    local companions = ProjectALife.Companions
    local owner = companions ~= nil and type(companions.ownerOf) == "function" and companions.ownerOf(actor) or nil
    local ox, oy = Chase.xy(owner)
    local nx, ny = Chase.xy(shell)
    if ox == nil or nx == nil then return nil end
    if (nx - ox) ^ 2 + (ny - oy) ^ 2 <= Chase.data.companionLeashTiles ^ 2 then return nil end
    return Chase.drop(actor.uid, zombie, "companion_leash", Chase.data.companionIgnoreMs, now)
end

function Chase.judge(actor, shell, zombie, flat, now)
    if type(actor) ~= "table" or actor.uid == nil or shell == nil or zombie == nil then return nil end
    now = tonumber(now) or 0
    local data = Chase.data
    local dist = math.sqrt(math.max(0, tonumber(flat) or 0))
    local companions = ProjectALife.Companions
    if companions ~= nil and type(companions.owns) == "function" and companions.owns(actor) == true then
        return Chase.judgeCompanion(actor, shell, zombie, dist, now)
    end
    local threatOn, leashOn = Chase.on("nchase_threat"), Chase.on("nchase_leash")
    if not threatOn and not leashOn then return nil end
    local nx, ny = Chase.xy(shell)
    local entry = Chase.track(actor.uid, zombie, dist, nx, ny, now)
    if dist <= data.contactTiles then return nil end
    local perception = ProjectALife.Perception
    local held = perception ~= nil and type(perception.attackers) == "table" and perception.attackers[actor.uid] or nil
    if type(held) == "table" and held.attacker == zombie then return nil end
    local focus = ProjectALife.ZombieFocus
    if focus ~= nil and type(focus.atHome) == "function" and focus.atHome(actor, zombie) then return nil end
    if leashOn then
        local why = Chase.leashed(entry, dist, nx, ny, now)
        if why ~= nil then
            return Chase.drop(actor.uid, zombie, why, dist <= data.engageTiles and data.nearIgnoreMs or data.dropIgnoreMs, now)
        end
    end
    if threatOn and dist > data.engageTiles then
        local why = Chase.nonThreat(actor, shell, zombie, dist, now)
        if why ~= nil then return Chase.drop(actor.uid, zombie, why, data.dropIgnoreMs, now) end
    end
    return nil
end

function Chase.released(uid, zombie, now)
    local entry = Chase.recent[uid]
    if entry == nil or entry.zombie ~= zombie then return false end
    if (tonumber(now) or 0) >= entry.untilMs then
        Chase.recent[uid] = nil
        return false
    end
    Chase.metrics.released = Chase.metrics.released + 1
    return true
end

function Chase.barkOk(uid, kind, now)
    if kind ~= "zombie" or type(uid) ~= "string" or not Chase.on("nchase_bark") then return true end
    now = tonumber(now) or 0
    local last = Chase.barkAt[uid]
    if last ~= nil and now - last < Chase.data.barkGapMs then
        Chase.metrics.barksHeld = Chase.metrics.barksHeld + 1
        return false
    end
    if last == nil then Chase.barkCount = Chase.barkCount + 1 end
    Chase.barkAt[uid] = now
    Chase.metrics.barksPlayed = Chase.metrics.barksPlayed + 1
    if Chase.barkCount > Chase.data.sweepAt then Chase.sweep(now) end
    return true
end

function Chase.qaLine()
    local m = Chase.metrics
    local parts = {}
    for reason, count in pairs(m.droppedBy) do parts[#parts + 1] = reason .. ":" .. count end
    table.sort(parts)
    return "NpcChase: threat=" .. tostring(Chase.on("nchase_threat")) .. " leash=" .. tostring(Chase.on("nchase_leash"))
        .. " companion=" .. tostring(Chase.on("nchase_companion")) .. " bark=" .. tostring(Chase.on("nchase_bark"))
        .. " pursuitStarted=" .. m.pursuitStarted .. " pursuitDropped=" .. m.pursuitDropped
        .. " droppedBy=" .. table.concat(parts, ",") .. " farZombieIgnored=" .. m.farZombieIgnored
        .. " released=" .. m.released .. " barksHeld=" .. m.barksHeld
end

return Chase
