require "ProjectALife/ClearMod/ALifeClearModAvoid"

ProjectALife = ProjectALife or {}

local Core = ProjectALife.ClearMod
local Data = ProjectALife.ClearModData

local Job = {}
ProjectALife.ClearModJob = Job

Job.phaseIndex = { assemble = 1, breach = 2, sweep = 3, confirm = 4, retreat = 5 }

function Job.new(key, actor, info, profile, now)
    return {
        key = key, id = info.id, info = info, profile = profile,
        solo = string.sub(key, 1, 5) == "solo:",
        phase = "assemble", startedAt = now, phaseAt = now, touchedAt = now, nextBeat = 0,
        confirm = 0, roomIndex = 1, roomAt = now, rooms = nil, visited = 0,
        m = {}, mc = 0, emptyBeats = 0,
        arrived = {}, assign = {}, zin = {}, zc = 0, inside = 0, maxInside = 0, claimed = {},
        engaged = {}, stage = nil, stackAsked = false, stackAt = nil,
        strength = 0, near = 0, cx = nil, cy = nil, cz = nil,
        retreatPoint = nil, result = nil, reason = nil,
        progressAt = now, progressSig = nil, progressDist = nil,
    }
end

function Job.cleanup(job)
    if job.stackAsked == true then
        local fn = Core.ad("stackRelease")
        if fn ~= nil then fn(job.key) end
        job.stackAsked = false
    end
    job.m, job.mc = {}, 0
    job.zin, job.zc = {}, 0
    job.assign, job.arrived, job.engaged, job.claimed = {}, {}, {}, {}
end

function Job.setPhase(job, phase, now)
    if job.phase == phase then return end
    job.phase = phase
    job.phaseAt = now
    job.progressAt = now
end

function Job.finish(job, result, reason, now)
    job.result, job.reason = result, reason
    local metrics = Core.metrics
    if result == "cleared" then
        job.phase = "cleared"
        metrics.cleared = metrics.cleared + 1
        local info = job.info
        Core.markCleared(job.id, Core.hours(), info.x, info.y, info.z, job.key)
        Core.count("cleared")
    elseif result == "retreated" then
        job.phase = "retreated"
        metrics.retreated = metrics.retreated + 1
        Core.markRefused(job.id, now)
        Core.count("retreated_" .. tostring(reason))
    else
        job.phase = "failed"
        metrics.failed = metrics.failed + 1
        Core.markRefused(job.id, now)
        Core.count("failed_" .. tostring(reason))
    end
    job.phaseAt = now
    Job.cleanup(job)
end

function Job.inArea(info, x, y, margin)
    return x >= info.x1 - margin and x <= info.x2 + 1 + margin and y >= info.y1 - margin and y <= info.y2 + 1 + margin
end

function Job.sortMembers(job)
    local list = job.m
    for index = 2, job.mc do
        local entry = list[index]
        local at = index - 1
        while at >= 1 and tostring(list[at].uid) > tostring(entry.uid) do
            list[at + 1] = list[at]
            at = at - 1
        end
        list[at + 1] = entry
    end
end

function Job.weight(entry)
    local cfg = Data.clear
    local weight = 1
    if Core.ad("health")(entry.actor, entry.shell) <= cfg.woundedHealth then weight = cfg.woundedWeight end
    if not Core.ad("hasMelee")(entry.shell) then weight = math.min(weight, cfg.noMeleeWeight) end
    return weight
end

function Job.refreshMembers(job)
    local list = Core.ad("members")(job)
    job.m, job.mc = list, #list
    if job.mc > 1 then Job.sortMembers(job) end
    local pos = Core.ad("posOf")
    local sx, sy, sz, count, strength = 0, 0, 0, 0, 0
    for index = 1, job.mc do
        local entry = list[index]
        local x, y, z = pos(entry.shell)
        if x ~= nil then
            sx, sy, sz, count = sx + x, sy + y, sz + z, count + 1
            entry.x, entry.y, entry.z = x, y, z
            strength = strength + Job.weight(entry)
        end
    end
    job.strength = strength
    if count > 0 then job.cx, job.cy, job.cz = sx / count, sy / count, sz / count else job.cx, job.cy, job.cz = nil, nil, nil end
    return count
end

function Job.scan(job, now)
    local cfg = Data.clear
    local info = job.info
    local rows = Core.ad("rows")(now)
    local alive = Core.ad("alive")
    local margin = cfg.entranceTiles
    local horde2 = cfg.hordeRadius * cfg.hordeRadius
    local cx, cy, cz = job.cx, job.cy, job.cz
    local zin, zc, inside, near = job.zin, 0, 0, 0
    for index = 1, #rows do
        local row = rows[index]
        local x, y, z = row.x, row.y, row.z
        if cx ~= nil and math.abs(z - cz) < 1.5 and (x - cx) ^ 2 + (y - cy) ^ 2 <= horde2 then near = near + 1 end
        if Job.inArea(info, x, y, margin) and alive(row.body) then
            zc = zc + 1
            local slot = zin[zc]
            if slot == nil then slot = {} zin[zc] = slot end
            slot.x, slot.y, slot.z, slot.body = x, y, z, row.body
            if Job.inArea(info, x, y, 0) then
                inside = inside + 1
                slot.inside = true
            else
                slot.inside = false
            end
        end
    end
    for index = #zin, zc + 1, -1 do zin[index] = nil end
    job.zc, job.inside, job.near = zc, inside, near
    if inside > job.maxInside then job.maxInside = inside end
end

function Job.hostileInside(job, now)
    local rows = Core.ad("actorRows")(now)
    local hostile = Core.ad("hostile")
    local info = job.info
    local lead = job.m[1]
    if lead == nil then return false end
    for index = 1, #rows do
        local row = rows[index]
        if Job.inArea(info, row.x, row.y, 0) and hostile(lead.actor, row.body) then return true end
    end
    return false
end

function Job.stagePoint(job)
    if job.stage ~= nil then return job.stage end
    local info = job.info
    local lead = job.m[1]
    local point
    if lead ~= nil then point = Core.ad("entrance")(lead.actor, lead.shell, info) end
    if point == nil and job.cx ~= nil then
        local x = math.max(info.x1, math.min(info.x2 + 1, job.cx))
        local y = math.max(info.y1, math.min(info.y2 + 1, job.cy))
        point = { x = x, y = y, z = info.z }
    end
    if point == nil then point = { x = info.x or info.x1, y = info.y or info.y1, z = info.z } end
    job.stage = point
    return point
end

function Job.retreatFrom(job)
    local cfg = Data.clear
    local cx, cy, cz = job.cx, job.cy, job.cz
    if cx == nil then return nil end
    local ax, ay, count = 0, 0, 0
    for index = 1, job.zc do
        local z = job.zin[index]
        if math.abs(z.z - cz) < 1.5 then ax, ay, count = ax + z.x, ay + z.y, count + 1 end
    end
    local dx, dy = 0, 1
    if count > 0 then
        dx, dy = cx - ax / count, cy - ay / count
        local length = math.sqrt(dx * dx + dy * dy)
        if length < 0.1 then dx, dy = 0, 1 else dx, dy = dx / length, dy / length end
    end
    local standable = Core.ad("standable")
    local angles = { 0, 60, -60, 120, -120 }
    for index = 1, #angles do
        local a = math.rad(angles[index])
        local ux, uy = dx * math.cos(a) - dy * math.sin(a), dx * math.sin(a) + dy * math.cos(a)
        local px, py = cx + ux * cfg.hordeRadius, cy + uy * cfg.hordeRadius
        if standable == nil or standable(px, py, cz) then return { x = px, y = py, z = cz } end
    end
    return { x = cx + dx * 6, y = cy + dy * 6, z = cz }
end

function Job.startRetreat(job, reason, now)
    job.retreatPoint = Job.retreatFrom(job)
    job.reason = reason
    Job.setPhase(job, "retreat", now)
    Core.count("retreat_" .. tostring(reason))
end

function Job.assignRoom(job, pair)
    local rooms = job.rooms
    if rooms == nil or #rooms == 0 then
        local info = job.info
        return { x = (info.x1 + info.x2 + 1) / 2, y = (info.y1 + info.y2 + 1) / 2, z = info.z }
    end
    local index = job.roomIndex + (pair - 1)
    if index > #rooms then index = #rooms end
    local room = rooms[index]
    return { x = room.x + 0.5, y = room.y + 0.5, z = room.z or 0 }
end

function Job.pickZombie(job, x, y, z, reach, skipClaimed)
    local best, bestD, bestIndex
    local reach2 = reach * reach
    for index = 1, job.zc do
        local slot = job.zin[index]
        if math.abs(slot.z - z) < Data.clear.floorSlack and (skipClaimed ~= true or job.claimed[index] == nil) then
            local d = (slot.x - x) ^ 2 + (slot.y - y) ^ 2
            if d <= reach2 and (bestD == nil or d < bestD) then best, bestD, bestIndex = slot, d, index end
        end
    end
    return best, bestIndex
end

function Job.assignAll(job, now)
    local cfg = Data.clear
    for index = 1, job.zc do job.claimed[index] = nil end
    local pairIndex = 0
    local primaryOf
    local leadGoalKind
    for index = 1, job.mc do
        local entry = job.m[index]
        local uid = entry.uid
        local slot = job.assign[uid]
        if slot == nil then slot = {} job.assign[uid] = slot end
        if entry.x == nil then
            slot.role, slot.gx = nil, nil
        elseif index % 2 == 1 then
            pairIndex = pairIndex + 1
            primaryOf = entry
            slot.role = "primary"
            slot.pair = pairIndex
            local target, at = Job.pickZombie(job, entry.x, entry.y, entry.z, 999, true)
            if target ~= nil then
                job.claimed[at] = pairIndex
                slot.kind, slot.gx, slot.gy, slot.gz, slot.body = "zombie", target.x, target.y, target.z, target.body
            else
                local room = Job.assignRoom(job, pairIndex)
                slot.kind, slot.gx, slot.gy, slot.gz, slot.body = "room", room.x, room.y, room.z, nil
            end
            if pairIndex == 1 then leadGoalKind = slot.kind end
        else
            slot.role = "cover"
            slot.pair = pairIndex
            local lead = primaryOf
            local leadSlot = lead ~= nil and job.assign[lead.uid] or nil
            if lead == nil or leadSlot == nil or leadSlot.gx == nil or lead.x == nil then
                slot.gx = nil
            else
                local dx, dy = leadSlot.gx - lead.x, leadSlot.gy - lead.y
                local length = math.sqrt(dx * dx + dy * dy)
                if length < 0.1 then dx, dy = 0, 1 else dx, dy = dx / length, dy / length end
                slot.kind, slot.gx, slot.gy, slot.gz, slot.body = "cover", lead.x - dx * cfg.coverGap, lead.y - dy * cfg.coverGap, lead.z, nil
            end
        end
    end
    local lead = job.m[1]
    local leadSlot = lead ~= nil and job.assign[lead.uid] or nil
    if leadSlot ~= nil and leadGoalKind == "room" and lead.x ~= nil and leadSlot.gx ~= nil then
        local d = (leadSlot.gx - lead.x) ^ 2 + (leadSlot.gy - lead.y) ^ 2
        local reached = d <= cfg.sweepReach * cfg.sweepReach and math.abs((leadSlot.gz or lead.z) - lead.z) < 1.5
        if reached or now - job.roomAt > cfg.roomDwellMs + cfg.legMs then
            job.roomIndex = job.roomIndex + 1
            job.visited = job.visited + 1
            job.roomAt = now
            job.progressAt = now
        end
    end
end

function Job.goalDistance(job)
    local total = 0
    for index = 1, job.mc do
        local entry = job.m[index]
        local slot = job.assign[entry.uid]
        if entry.x ~= nil and slot ~= nil and slot.gx ~= nil then
            total = total + math.sqrt((slot.gx - entry.x) ^ 2 + (slot.gy - entry.y) ^ 2)
        end
    end
    return total
end

function Job.neededRooms(job)
    local rooms = job.rooms
    local count = rooms ~= nil and #rooms or 0
    if job.maxInside > 0 then return count end
    return math.min(count, Data.clear.emptySweepRooms)
end

function Job.sweepBeat(job, now)
    local cfg = Data.clear
    Job.assignAll(job, now)
    local needed = Job.neededRooms(job)
    if job.roomIndex > needed and job.zc == 0 then
        job.confirm = 0
        Job.setPhase(job, "confirm", now)
        return
    end
    local distance = Job.goalDistance(job)
    local signature = job.roomIndex * 1000 + (999 - math.min(job.zc, 999))
    if job.progressSig ~= signature or job.progressDist == nil or distance <= job.progressDist - cfg.stuckTiles then
        job.progressSig, job.progressDist, job.progressAt = signature, distance, now
    elseif now - job.progressAt > cfg.stuckMs then
        Job.finish(job, "failed", "cannot_path", now)
    end
end

function Job.breachBeat(job, now)
    local cfg = Data.clear
    local lead = job.m[1]
    if lead == nil then return end
    if not job.stackAsked then
        job.stackAsked = true
        job.stackAt = now
        local asked = false
        if cfg.useStack == true and job.mc >= cfg.stackMinMembers then
            local point = Job.assignRoom(job, 1)
            asked = Core.ad("stack")(lead.actor, lead.shell, point.x, point.y, point.z, now) == true
        end
        if asked then
            Core.metrics.stacks = Core.metrics.stacks + 1
        else
            job.stackAsked = false
            Job.setPhase(job, "sweep", now)
        end
        return
    end
    local running = false
    local check = Core.ad("stackRunning")
    for index = 1, job.mc do
        if check(job.m[index].actor) then running = true break end
    end
    if (not running and now - job.stackAt > 2000) or now - job.stackAt > cfg.stackWaitMs then
        Job.setPhase(job, "sweep", now)
    end
end

function Job.beat(job, now)
    local cfg = Data.clear
    if now < job.nextBeat and job.nextBeat - now <= cfg.beatMs * 4 then return false end
    job.nextBeat = now + cfg.beatMs
    Core.metrics.beats = Core.metrics.beats + 1
    local count = Job.refreshMembers(job)
    if count == 0 then
        job.emptyBeats = job.emptyBeats + 1
        if job.emptyBeats > 30 then Job.finish(job, "failed", "no_members", now) end
        return true
    end
    job.emptyBeats = 0
    if job.rooms == nil then job.rooms = Core.ad("rooms")(job.info) end
    Job.scan(job, now)
    local phase = job.phase
    if phase == "retreat" then
        if now - job.phaseAt > cfg.retreatMs then Job.finish(job, "retreated", job.reason or "horde", now) end
        return true
    end
    if now - job.startedAt > cfg.timeoutMs then
        Job.finish(job, "failed", "timeout", now)
        return true
    end
    if Job.hostileInside(job, now) then
        Job.finish(job, "failed", "occupied", now)
        return true
    end
    if job.strength < cfg.minStrength then
        Job.startRetreat(job, "injured", now)
        return true
    end
    if job.near > job.strength * cfg.retreatRatio then
        Job.startRetreat(job, "horde", now)
        return true
    end
    if phase == "assemble" then
        local stage = Job.stagePoint(job)
        local reach = cfg.stageTiles * cfg.stageTiles
        local all = true
        for index = 1, job.mc do
            local entry = job.m[index]
            local near = entry.x ~= nil and ((entry.x - stage.x) ^ 2 + (entry.y - stage.y) ^ 2 <= reach
                or Job.inArea(job.info, entry.x, entry.y, 0))
            job.arrived[entry.uid] = near or nil
            if not near then all = false end
        end
        if all or now - job.phaseAt > cfg.assembleMs then
            job.roomAt = now
            Job.setPhase(job, "breach", now)
        end
    elseif phase == "breach" then
        Job.breachBeat(job, now)
    elseif phase == "sweep" then
        Job.sweepBeat(job, now)
    elseif phase == "confirm" then
        if job.zc == 0 then
            job.confirm = job.confirm + 1
            if job.confirm >= cfg.confirmBeats then Job.finish(job, "cleared", "clean", now) end
        else
            job.confirm = 0
            Job.setPhase(job, "sweep", now)
        end
    end
    return true
end

function Job.engage(job, actor, shell, x, y, z, now)
    if not Core.on("clearmod_footwork") then return nil end
    local cfg = Data.clear
    local uid = actor.uid
    local entry = job.engaged[uid]
    if entry ~= nil and now < (entry.holdUntil or 0) then return nil end
    local slot = Job.pickZombie(job, x, y, z, cfg.engageTiles, false)
    if slot == nil then return nil end
    if entry == nil then entry = {} job.engaged[uid] = entry end
    if entry.body == slot.body and now - (entry.at or 0) < 15000 then
        entry.n = (entry.n or 0) + 1
    else
        entry.body, entry.n = slot.body, 1
    end
    entry.at = now
    if entry.n > 3 then
        entry.holdUntil = now + 4000
        entry.n = 0
        return nil
    end
    local state = Core.ad("engage")(actor, shell, slot.body, now)
    if state == nil then
        entry.holdUntil = now + 1200
        return nil
    end
    Core.metrics.engages = Core.metrics.engages + 1
    return state
end

function Job.step(job, actor, shell, context, now)
    local cfg = Data.clear
    local phase = job.phase
    if phase == "cleared" or phase == "retreated" or phase == "failed" then return nil end
    local sx, sy, sz = Core.ad("posOf")(shell)
    if sx == nil then return nil end
    local move = Core.ad("moveTo")
    if phase == "retreat" then
        local point = job.retreatPoint
        if point == nil then return nil end
        return move(context, actor, shell, point, "clearmod_retreat",
            { pace = "run", timeoutMs = 8000, tolerance = 1.5, doorsOnly = false, activity = "moving" })
    end
    if phase == "assemble" then
        local stage = Job.stagePoint(job)
        if (sx - stage.x) ^ 2 + (sy - stage.y) ^ 2 <= cfg.stageTiles * cfg.stageTiles or Job.inArea(job.info, sx, sy, 0) then
            job.arrived[actor.uid] = true
            local fight = Job.engage(job, actor, shell, sx, sy, sz, now)
            if fight ~= nil then return fight end
            return { kind = "idle", intent = "clearmod_stage", cooldownUntilMs = now + 400 }
        end
        return move(context, actor, shell, stage, "scavenge",
            { pace = "walk", timeoutMs = cfg.legMs, tolerance = 1.5, activity = "moving" })
    end
    if phase == "breach" then
        local running = Core.ad("stackRunning")(actor)
        local data = type(shell.getModData) == "function" and shell:getModData() or nil
        if running or (type(data) == "table" and data.ProjectALifeStackUntilMs ~= nil) then return nil end
        local fight = Job.engage(job, actor, shell, sx, sy, sz, now)
        if fight ~= nil then return fight end
        return { kind = "idle", intent = "clearmod_stack_wait", cooldownUntilMs = now + 400 }
    end
    local fight = Job.engage(job, actor, shell, sx, sy, sz, now)
    if fight ~= nil then return fight end
    if phase == "confirm" then
        return { kind = "idle", intent = "clearmod_confirm", cooldownUntilMs = now + 400 }
    end
    local slot = job.assign[actor.uid]
    if slot == nil or slot.gx == nil then
        return { kind = "idle", intent = "clearmod_wait", cooldownUntilMs = now + 400 }
    end
    local goal = { x = slot.gx, y = slot.gy, z = slot.gz or sz }
    if slot.role == "cover" and (sx - goal.x) ^ 2 + (sy - goal.y) ^ 2 <= 2.25 then
        return { kind = "idle", intent = "clearmod_cover", cooldownUntilMs = now + 500 }
    end
    return move(context, actor, shell, goal, "clearmod_sweep",
        { pace = "walk", timeoutMs = cfg.legMs, tolerance = slot.role == "cover" and 1.2 or 0.9,
            doorsOnly = true, activity = "moving" })
end

function Job.drive(actor, shell, context)
    if not Core.on("clearmod_core") or not Core.on("clearmod_clear") then return nil end
    local key = Core.keyOf(actor)
    local job = key ~= nil and Core.jobs[key] or nil
    if job == nil then return nil end
    if type(isClient) == "function" and isClient() == true
            and not (ProjectALife.Executor ~= nil and type(ProjectALife.Executor.clientAuthority) == "function"
                and ProjectALife.Executor.clientAuthority()) then return nil end
    local now = tonumber(context.now) or Core.nowMs()
    job.touchedAt = now
    Job.beat(job, now)
    if Core.terminal(job) then return nil end
    return Job.step(job, actor, shell, context, now)
end

function Core.drive(actor, shell, context)
    if Core.jobCount == 0 then return nil end
    return Job.drive(actor, shell, context)
end

function Job.describe(job)
    local info = job.info
    return "job " .. tostring(job.key) .. " building=" .. tostring(job.id) .. " phase=" .. tostring(job.phase)
        .. " members=" .. tostring(job.mc) .. " zombies=" .. tostring(job.zc) .. " inside=" .. tostring(job.inside)
        .. " near=" .. tostring(job.near) .. " strength=" .. string.format("%.1f", job.strength)
        .. " room=" .. tostring(job.roomIndex) .. "/" .. tostring(job.rooms ~= nil and #job.rooms or 0)
        .. " result=" .. tostring(job.result) .. "/" .. tostring(job.reason)
        .. " bounds=" .. tostring(info.x1) .. "," .. tostring(info.y1) .. "," .. tostring(info.x2) .. "," .. tostring(info.y2)
end

return Job
