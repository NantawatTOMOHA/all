require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Records/ALifeCoverActData"

ProjectALife = ProjectALife or {}

local Cqb = {
    data = ProjectALife.CoverActData,
    watch = {},
    stair = {},
    target = { x = 0, y = 0, z = 0,
        getX = function(self) return self.x end,
        getY = function(self) return self.y end,
        getZ = function(self) return self.z end },
    metrics = { slices = 0, spaced = 0, overwatch = 0, ordered = 0, stairLegs = 0, stairScans = 0, stairNone = 0 },
}
ProjectALife.CoverActCqb = Cqb

function Cqb.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(name) == true
end

function Cqb.face(shell, x, y, now)
    local guard = ProjectALife.AIFence
    if guard ~= nil and type(guard.faceAimPoint) == "function" and x ~= nil and y ~= nil then
        pcall(guard.faceAimPoint, shell, x, y, now)
    end
end

function Cqb.idle(actor, context, intent, untilMs, now)
    if type(context.setActivity) == "function" then context.setActivity(actor, "idle", intent) end
    return { kind = "idle", intent = intent, cooldownUntilMs = math.min(untilMs, now + 400) }
end

function Cqb.groupOf(actor)
    local fear = ProjectALife.ModuleFear
    local policy = ProjectALife.StancePolicy
    if fear == nil or policy == nil or type(fear.memberClass) ~= "function" then return "default" end
    local ok, class = pcall(fear.memberClass, actor)
    if not ok then return "default" end
    return policy.groupOf(class)
end

function Cqb.searchFits(actor)
    return Cqb.data.search.groups[Cqb.groupOf(actor)] ~= false
end

function Cqb.hired(actor)
    return type(actor.memory) == "table" and actor.memory.companion ~= nil
end

function Cqb.slice(actor, shell, context, plan, now)
    if plan.sliceDone == true or not Cqb.on("coveract_cqb_slice") or Cqb.hired(actor) then return nil end
    local d = Cqb.data.cqb
    if plan.sliceUntil == nil then
        plan.sliceUntil = now + math.min(d.sliceMaxMs, d.sliceMs)
        Cqb.metrics.slices = Cqb.metrics.slices + 1
        context.persistMemory(actor, "cqbPlan", plan)
    end
    if now >= plan.sliceUntil then
        plan.sliceDone = true
        context.persistMemory(actor, "cqbPlan", plan)
        return nil
    end
    Cqb.face(shell, plan.cx, plan.cy, now)
    return Cqb.idle(actor, context, "cqb_slice", plan.sliceUntil, now)
end

function Cqb.spacing(actor, shell, context, plan, target, here, now)
    if not Cqb.on("coveract_cqb_spacing") or Cqb.hired(actor) then return nil end
    local d = Cqb.data.cqb
    local tries = tonumber(plan.spaced) or 0
    if tries >= d.spacingTries then return nil end
    local memory = type(actor.memory) == "table" and actor.memory or nil
    local tactics = ProjectALife.SquadTactics
    if memory == nil or memory.groupId == nil or tactics == nil or type(tactics.livingMembers) ~= "function" then return nil end
    local count, list = tactics.livingMembers(memory.groupId, actor.uid, here.x, here.y, d.spacing + 6)
    local limit = d.spacing * d.spacing
    for index = 1, count do
        local mate = list[index]
        local body = mate.shell
        if tostring(mate.uid) < tostring(actor.uid) and math.floor(body:getZ()) == math.floor(here.z) then
            local mx, my = body:getX(), body:getY()
            local near = (mx - here.x) ^ 2 + (my - here.y) ^ 2 < limit
                or (target ~= nil and (mx - target.x) ^ 2 + (my - target.y) ^ 2 < limit)
            if near then
                plan.spaced = tries + 1
                Cqb.metrics.spaced = Cqb.metrics.spaced + 1
                return Cqb.idle(actor, context, "cqb_space", now + d.spacingHoldMs, now)
            end
        end
    end
    return nil
end

function Cqb.lead(actor, now)
    local perception = ProjectALife.Perception
    if perception == nil or type(perception.lastKnownFor) ~= "function" then return nil end
    local lead = perception.lastKnownFor(actor, now)
    if type(lead) ~= "table" or lead.kind ~= "player" or tonumber(lead.x) == nil or tonumber(lead.y) == nil then return nil end
    if (tonumber(lead.atMs) or now) < now - Cqb.data.search.leadMs then return nil end
    return lead
end

function Cqb.reorder(open, here, lead)
    local bias = Cqb.data.search.biasSelf
    local scored = {}
    for index, room in ipairs(open) do
        local toLead = math.sqrt((room.cx - lead.x) ^ 2 + (room.cy - lead.y) ^ 2)
        local toSelf = math.sqrt((room.cx - here.x) ^ 2 + (room.cy - here.y) ^ 2)
        scored[index] = { room = room, score = toLead + bias * toSelf }
    end
    table.sort(scored, function(a, b)
        if a.score ~= b.score then return a.score < b.score end
        return tostring(a.room.key) < tostring(b.room.key)
    end)
    local out = {}
    for index, row in ipairs(scored) do out[index] = row.room end
    Cqb.metrics.ordered = Cqb.metrics.ordered + 1
    return out
end

function Cqb.stairs(actor, shell, context, here, lead, now)
    local seek = ProjectALife.FloorSeek
    if seek == nil or type(seek.pointFor) ~= "function" or type(context.startMovement) ~= "function" then return nil end
    local uid = actor.uid
    local held = Cqb.stair[uid]
    local levels = math.floor(tonumber(lead.z) or 0) - math.floor(here.z)
    if held == nil or now >= held.untilMs or held.levels ~= levels then
        if not seek.scanAllowed(now) then return nil end
        Cqb.metrics.stairScans = Cqb.metrics.stairScans + 1
        local pseudo = Cqb.target
        pseudo.x, pseudo.y, pseudo.z = lead.x, lead.y, lead.z or 0
        local point = seek.pointFor(shell, pseudo, levels, {})
        held = { levels = levels, point = point, untilMs = now + (point ~= nil and Cqb.data.search.legMs or 4000) }
        Cqb.stair[uid] = held
        if point == nil then Cqb.metrics.stairNone = Cqb.metrics.stairNone + 1 end
    end
    if held.point == nil then return nil end
    pcall(function()
        local traversal = ProjectALife.ObstacleTraversal
        if traversal ~= nil then traversal.openDoorAhead(shell, held.point) end
    end)
    Cqb.metrics.stairLegs = Cqb.metrics.stairLegs + 1
    return context.startMovement(actor, shell, { x = held.point.x, y = held.point.y, z = held.point.z }, "search_stairs",
        { pace = "walk", timeoutMs = Cqb.data.search.legMs })
end

function Cqb.overwatch(Breach, actor, shell, context, here, now)
    if not Cqb.on("coveract_cqb_overwatch") or Cqb.hired(actor) then return nil end
    local d = Cqb.data.cqb
    local memory = type(actor.memory) == "table" and actor.memory or {}
    local group = memory.groupId or actor.uid
    local best, bestD
    for _, claim in pairs(Breach.roomClaims) do
        if claim.uid ~= actor.uid and claim.group == group and claim.x ~= nil and now < (tonumber(claim.untilMs) or 0) then
            local distance = math.sqrt((claim.x - here.x) ^ 2 + (claim.y - here.y) ^ 2)
            if distance <= d.overwatchRange and (bestD == nil or distance < bestD) then best, bestD = claim, distance end
        end
    end
    if best == nil then
        Cqb.watch[actor.uid] = nil
        return nil
    end
    local held = Cqb.watch[actor.uid]
    if held == nil or now - held.lastAt > 5000 then
        held = { since = now }
        Cqb.watch[actor.uid] = held
    end
    held.lastAt = now
    if now - held.since >= d.overwatchMs then return nil end
    Cqb.metrics.overwatch = Cqb.metrics.overwatch + 1
    Cqb.face(shell, best.x, best.y, now)
    return Cqb.idle(actor, context, "cqb_cover", held.since + d.overwatchMs, now)
end

function Cqb.choose(Breach, actor, shell, context, open, here, now)
    local uid = actor.uid
    local lead, upstairs
    if (Cqb.on("coveract_search_order") or Cqb.on("coveract_search_stairs")) and not Cqb.hired(actor) and Cqb.searchFits(actor) then
        lead = Cqb.lead(actor, now)
        if lead ~= nil then
            local levels = math.floor(tonumber(lead.z) or 0) - math.floor(here.z)
            if levels ~= 0 then
                upstairs = Cqb.on("coveract_search_stairs") and math.abs(levels) <= Cqb.data.search.stairLevels
            elseif Cqb.on("coveract_search_order") then
                open = Cqb.reorder(open, here, lead)
            end
        end
    end
    if not upstairs then Cqb.stair[uid] = nil end
    local room = nil
    if not upstairs then room = Breach.pickRoom(open, Breach.roomClaims, uid, now) end
    if room ~= nil then return room, nil end
    if upstairs then
        local moved = Cqb.stairs(actor, shell, context, here, lead, now)
        if moved ~= nil then return nil, moved end
        room = Breach.pickRoom(open, Breach.roomClaims, uid, now)
        if room ~= nil then return room, nil end
    end
    return nil, Cqb.overwatch(Breach, actor, shell, context, here, now)
end

function Cqb.forget(uid)
    Cqb.watch[uid] = nil
    Cqb.stair[uid] = nil
end

function Cqb.qaLine()
    local m = Cqb.metrics
    return "[ALIFE-QA] CoverActCqb: slices=" .. m.slices .. " spaced=" .. m.spaced .. " overwatch=" .. m.overwatch
        .. " ordered=" .. m.ordered .. " stairScans=" .. m.stairScans .. " stairLegs=" .. m.stairLegs .. " stairNone=" .. m.stairNone
end

return Cqb
