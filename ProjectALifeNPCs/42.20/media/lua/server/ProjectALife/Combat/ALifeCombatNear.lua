require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Near = {
    data = {
        nearTiles = 2.6,
        farTargetTiles = 5.0,
        nearScanMs = 600,
        nearHoldMs = 3000,
        backTiles = 3.2,
        backMinTiles = 1.3,
        backStep = 2.2,
        backGapMs = 2400,
        backLegMs = 1100,
        backSettleGain = 1.4,
        backWindowMs = 12000,
        backMax = 3,
        backCrowd = 3,
        backFacing = 0.2,
        rallyMinTiles = 2.5,
        rallyMaxTiles = 30,
        rallyKeepTiles = 3,
        rallyAhead = 0.2,
        traceMs = 2500,
        traceKeep = 200,
    },
    last = {},
    lastCount = 0,
    m = { near = 0, nearScans = 0, back = 0, backCapped = 0, backCrowd = 0, backNoPoint = 0, backSkipped = 0,
        rally = 0, rallyNone = 0 },
}
ProjectALife.CombatNear = Near

function Near.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(name) == true
end

function Near.note(uid, kind, now)
    if uid == nil then return end
    local last = Near.last
    if last[uid] == nil then
        if Near.lastCount >= Near.data.traceKeep then Near.last, Near.lastCount = {}, 0 end
        Near.lastCount = Near.lastCount + 1
    end
    Near.last[uid] = { kind = kind, atMs = now }
end

function Near.traceTag(uid, now)
    local hit = Near.last[uid]
    if hit == nil or now - hit.atMs > Near.data.traceMs then return nil end
    return hit.kind
end

function Near.zombieKind(body)
    local combat = ProjectALife.Combat
    return combat ~= nil and combat.kindOf(body) == "zombie"
end

function Near.closer(actor, shell, target, distance, aim, now)
    if not Near.on("combat9_near") then return nil end
    local data = Near.data
    if type(aim) ~= "table" or distance == nil or distance <= data.farTargetTiles then return nil end
    if now < (aim.c9NearAtMs or 0) or now < (aim.c9NearHoldMs or 0) then return nil end
    aim.c9NearAtMs = now + data.nearScanMs
    local combat = ProjectALife.Combat
    if combat == nil or not Near.zombieKind(target) then return nil end
    Near.m.nearScans = Near.m.nearScans + 1
    local list = combat.footZombies(shell, data.nearTiles)
    local best, bestDistance
    for index = 1, #list do
        local row = list[index]
        if row.body ~= target and (bestDistance == nil or row.distance < bestDistance) then
            best, bestDistance = row.body, row.distance
        end
    end
    if best == nil then return nil end
    aim.c9NearHoldMs = now + data.nearHoldMs
    Near.m.near = Near.m.near + 1
    Near.note(actor.uid, "near", now)
    return best
end

function Near.backReach(target)
    local combat = ProjectALife.Combat
    if combat ~= nil and type(combat.zombieKiteReach) == "function" then
        return combat.zombieKiteReach(target, Near.data.backTiles)
    end
    return Near.data.backTiles
end

function Near.back(actor, shell, target, weapon, aim, now, distance)
    if not Near.on("combat9_back") then return nil end
    local doctrine = ProjectALife.JuggernautDoctrine
    if doctrine ~= nil and doctrine.holdsGround(shell) then return doctrine.refuse("back_step") end
    local data = Near.data
    local reach = Near.backReach(target)
    if type(aim) ~= "table" or distance == nil or distance > reach + 1 then return nil end
    if now < (aim.c9BackAtMs or 0) then return nil end
    local combat = ProjectALife.Combat
    if combat == nil or not Near.zombieKind(target) then return nil end
    if combat.targetIsDown(target) then return nil end
    local flow = ProjectALife.CombatFlow
    local hold = ProjectALife.HoldAngle
    local d = shell:getModData()
    if combat.stackHeld(shell, now) or combat.pushActive(actor) or combat.limping(shell) == true
            or (hold ~= nil and (tonumber(hold.live) or 0) ~= 0) or combat.holdsPost(d)
            or (flow ~= nil and type(flow.lowPose) == "function" and flow.lowPose(shell, actor.uid, now)) then
        Near.m.backSkipped = Near.m.backSkipped + 1
        return nil
    end
    local list = combat.footZombies(shell, reach)
    local nearest
    for index = 1, #list do
        local row = list[index]
        if row.distance >= data.backMinTiles and (nearest == nil or row.distance < nearest.distance) then nearest = row end
    end
    if nearest == nil or nearest.facing < data.backFacing then return nil end
    for index = 1, #list do
        if list[index].distance < data.backMinTiles then return nil end
    end
    if #list >= data.backCrowd then
        Near.m.backCrowd = Near.m.backCrowd + 1
        return nil
    end
    if aim.c9WinAtMs == nil or now - aim.c9WinAtMs >= data.backWindowMs then aim.c9WinAtMs, aim.c9WinCount = now, 0 end
    if aim.c9WinCount >= data.backMax then
        Near.m.backCapped = Near.m.backCapped + 1
        return nil
    end
    local point = combat.backStepPoint(shell, nearest.body, data.backStep)
    if point ~= nil then point = combat.leashOffer(actor, point) end
    if point == nil then
        aim.c9BackAtMs = now + data.backGapMs
        Near.m.backNoPoint = Near.m.backNoPoint + 1
        return nil
    end
    aim.c9WinCount = aim.c9WinCount + 1
    aim.c9BackAtMs = now + data.backGapMs
    Near.m.back = Near.m.back + 1
    Near.note(actor.uid, "back", now)
    local endurance = ProjectALife.Endurance
    local sprint = endurance ~= nil and endurance.canSprint(actor, shell, now) == true
    return { x = point.x, y = point.y, z = point.z, pace = sprint and "run" or "walk",
        legMs = data.backLegMs, settle = distance + data.backSettleGain }
end

function Near.contactFire(shell, aim, now, distance)
    if not Near.on("pbfire_contact_fire") or type(aim) ~= "table" then return false end
    if aim.pbShoveAt ~= nil and now - aim.pbShoveAt < 4000 and (tonumber(aim.lifeShots) or 0) <= (aim.pbShoveShots or 0) then
        return true
    end
    local combat = ProjectALife.Combat
    if combat == nil or type(combat.footZombies) ~= "function" then return false end
    return #combat.footZombies(shell, 1.6) >= 2
end

function Near.noteShove(aim, now, deadline)
    if not Near.on("pbfire_contact_fire") or type(aim) ~= "table" then return deadline end
    aim.pbShoveAt, aim.pbShoveShots = now, tonumber(aim.lifeShots) or 0
    return math.min(deadline, now + 350)
end

function Near.actorOf(shell)
    local ok, modData = pcall(shell.getModData, shell)
    local uid = ok and type(modData) == "table" and modData.ProjectALifeUID or nil
    local registry = ProjectALife.ActorRegistry
    if type(uid) ~= "string" or registry == nil then return nil end
    return (registry.peek or registry.read)(uid)
end

function Near.rally(shell, threat)
    if not Near.on("combat9_rally") then return nil end
    local now = type(getTimestampMs) == "function" and getTimestampMs() or 0
    local combat, tactics = ProjectALife.Combat, ProjectALife.SquadTactics
    if combat == nil or tactics == nil or shell == nil or threat == nil or not Near.zombieKind(threat) then return nil end
    local actor = Near.actorOf(shell)
    local memory = actor ~= nil and actor.memory or nil
    if type(memory) ~= "table" or memory.groupId == nil then return nil end
    local sx, sy, sz = combat.xyzOf(shell)
    local tx, ty = combat.xyOf(threat)
    if sx == nil or tx == nil then return nil end
    local data = Near.data
    local ax, ay = sx - tx, sy - ty
    local length = math.sqrt(ax * ax + ay * ay)
    if length < 0.1 then return nil end
    ax, ay = ax / length, ay / length
    local _, mates = tactics.livingMembers(memory.groupId, actor.uid, sx, sy, data.rallyMaxTiles)
    local best, bestDistance
    for index = 1, #mates do
        local mate = mates[index].shell
        local mx, my, mz = combat.xyzOf(mate)
        if mx ~= nil and math.abs((mz or 0) - (sz or 0)) < 1 then
            local dx, dy = mx - sx, my - sy
            local span = math.sqrt(dx * dx + dy * dy)
            if span >= data.rallyMinTiles and (dx * ax + dy * ay) / span >= data.rallyAhead
                    and (bestDistance == nil or span < bestDistance) then
                best, bestDistance = { x = mx, y = my, z = sz, span = span, dx = dx, dy = dy }, span
            end
        end
    end
    if best == nil then
        Near.m.rallyNone = Near.m.rallyNone + 1
        return nil
    end
    local keep = math.min(data.rallyKeepTiles, best.span * 0.5)
    local x, y = best.x - best.dx / best.span * keep, best.y - best.dy / best.span * keep
    Near.m.rally = Near.m.rally + 1
    Near.note(actor.uid, "rally", now)
    return { x = x, y = y, z = sz }
end

function Near.qaLine()
    local m = Near.m
    return "CombatNear: near=" .. tostring(Near.on("combat9_near")) .. " back=" .. tostring(Near.on("combat9_back"))
        .. " rally=" .. tostring(Near.on("combat9_rally")) .. " retargets=" .. m.near .. " scans=" .. m.nearScans
        .. " backSteps=" .. m.back .. " capped=" .. m.backCapped .. " crowd=" .. m.backCrowd .. " noPoint=" .. m.backNoPoint
        .. " skipped=" .. m.backSkipped .. " rallies=" .. m.rally .. " rallyNone=" .. m.rallyNone
end

return Near
