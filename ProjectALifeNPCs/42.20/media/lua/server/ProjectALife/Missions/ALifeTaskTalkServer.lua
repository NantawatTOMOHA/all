require "ProjectALife/Talk/ALifeTalkRowHookServer"
require "ProjectALife/Missions/ALifeTaskTalk"
require "ProjectALife/Missions/ALifeTaskDirector"
require "ProjectALife/Activities/ALifeActivitySwitch"
require "ProjectALife/Talk/ALifeTalkOrders"
require "ProjectALife/Core/ALifeHandlers"

ProjectALife = ProjectALife or {}

local Hook = ProjectALife.TalkRowHook
local HS = ProjectALife.TalkRowHookServer
local FS = ProjectALife.FactionTalkServer
local TT = ProjectALife.TaskTalk
local Rules = ProjectALife.TaskRules
local Director = ProjectALife.TaskDirector

local TS = { W = {}, fallback = {}, live = {}, lastTickMs = 0, lastScanMs = 0, scanMs = 30000, tickMs = 4000,
    metrics = { offered = 0, accepted = 0, links = 0, held = 0, rewarded = 0, expired = 0, crewOrders = 0, crewManned = 0,
        items = 0, intel = 0, active = 0, refused = {} } }
ProjectALife.TaskTalkServer = TS

local W = TS.W

function W.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function W.hours()
    return ProjectALife.ActivitySwitch.worldHours()
end

function W.roll(n)
    if n <= 1 then return 0 end
    if type(ZombRand) == "function" then return ZombRand(n) end
    return 0
end

function W.key(player)
    return ProjectALife.Speech.playerKey(player)
end

function W.entry(player)
    local missions = ProjectALife.MissionService
    local entry = missions ~= nil and type(missions.entry) == "function" and missions.entry(player) or nil
    if entry ~= nil then return entry end
    local key = W.key(player)
    if key == nil then return nil end
    TS.fallback[key] = TS.fallback[key] or { events = {}, scenes = {}, missions = {} }
    return TS.fallback[key]
end

function W.event(player, kind, title, text)
    local missions = ProjectALife.MissionService
    local entry = W.entry(player)
    if entry ~= nil and missions ~= nil and type(missions.event) == "function" and entry.events ~= nil then
        missions.event(entry, kind, title, text)
    end
end

function W.pos(thing)
    return thing:getX(), thing:getY(), thing:getZ()
end

function W.playerByKey(key)
    local orders = ProjectALife.TalkOrders
    if orders ~= nil and type(orders.playerByKey) == "function" then return orders.playerByKey(key) end
    return nil
end

function W.players()
    local locator = ProjectALife.PlayerLocator
    if locator == nil or type(locator.list) ~= "function" then return {} end
    return locator.list()
end

function W.building(x, y, z, range)
    local knowledge = ProjectALife.Knowledge
    if knowledge == nil or type(knowledge.buildingNear) ~= "function" then return nil end
    local ok, building = pcall(knowledge.buildingNear, math.floor(x), math.floor(y), math.floor(z), range)
    if ok then return building end
    return nil
end

function W.give(player, list)
    local missions = ProjectALife.MissionService
    if missions == nil or type(missions.give) ~= "function" then return false end
    missions.give(player, list)
    return true
end

function W.deed(record, player)
    local personal = ProjectALife.PersonalRep
    if personal == nil or type(personal.onOpinion) ~= "function" then return false end
    return personal.onOpinion("party_task", record, player) == true
end

function W.intel(player)
    return FS.den(player) ~= nil
end

function W.crew(record, shell)
    return FS.crewOf(record, shell)
end

function W.inBase(point)
    return Director.inBase(point)
end

function W.reachable(from, post)
    return Director.reachable(from, post, 0)
end

function TS.refuse(reason)
    TS.metrics.refused[reason] = (TS.metrics.refused[reason] or 0) + 1
    return nil, reason
end

function TS.reset()
    TS.fallback, TS.live, TS.lastTickMs, TS.lastScanMs = {}, {}, 0, 0
    TS.metrics = { offered = 0, accepted = 0, links = 0, held = 0, rewarded = 0, expired = 0, crewOrders = 0, crewManned = 0,
        items = 0, intel = 0, active = 0, refused = {} }
end

function TS.toast(player, kind, row)
    if row ~= nil then W.event(player, kind, row.title, row.text) end
end

function TS.jobOf(player)
    local entry = W.entry(player)
    local job = entry ~= nil and entry.talk2Task or nil
    if type(job) == "table" then return job end
    return nil
end

function TS.owner(player)
    return "player:" .. tostring(W.key(player))
end

function TS.board()
    local board = ProjectALife.TaskBoard
    local world = board ~= nil and board.world or nil
    if world == nil or type(world.jobCredit) ~= "function" then return nil end
    return world
end

function TS.clear(player, job, why)
    local entry = W.entry(player)
    if entry ~= nil then entry.talk2Task = nil end
    local board = TS.board()
    if board ~= nil and type(job) == "table" then board.dropGiver(job.giver, player) end
    local key = W.key(player)
    if key ~= nil then TS.live[key] = nil end
    Director.release(TS.owner(player))
    if why == "expired" then TS.metrics.expired = TS.metrics.expired + 1 end
    return true
end

function TS.provider(ctx)
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("Quests")) then return nil end
    local player, record, shell = ctx.player, ctx.record, ctx.shell
    if player == nil or shell == nil then return nil end
    local px, py, pz = W.pos(player)
    local facts = { job = TS.jobOf(player), building = W.building(px, py, pz, TT.data.offerSearch) ~= nil, crew = 1, dellOpen = false }
    local entry = W.entry(player)
    facts.dellOpen = entry ~= nil and type(entry.missions) == "table" and entry.missions.left_behind == nil
        and type(entry.scenes) == "table" and entry.scenes.dell == nil
    facts.crew = #W.crew(record, shell)
    return facts
end

Hook.provider("tasks", TS.provider)

function TS.rollReward(kind, tier)
    local row = TT.rewards[kind]
    local out = { items = {}, opinion = row.opinion, deed = row.deed == true, intel = row.intel == true }
    if #row.items > 0 then
        local pick = row.items[W.roll(#row.items) + 1]
        local count = pick[2] + (tier == "high" and row.bonus or 0)
        out.items[1] = { pick[1], count }
    end
    return out
end

function TS.offerPost(record, shell, player, kindRow)
    local switch = ProjectALife.ActivitySwitch
    local px, py, pz = W.pos(player)
    local building = W.building(px, py, pz, TT.data.offerSearch)
    if building == nil then return nil, "no_building" end
    local here = { x = px, y = py, z = pz }
    return switch.manBuilding(record, building, { from = here, upper = kindRow.upper == true, taken = Director.claimed(),
        accept = function(candidate)
            if W.inBase(candidate) then return false, "in_base" end
            return true
        end })
end

function TS.handleOffer(def, record, shell, player, ctx, now)
    local kind = def.kind
    TS.metrics.offered = TS.metrics.offered + 1
    local reward = TS.rollReward(kind, ctx.tier)
    if kind == "left_behind" then
        TS.metrics.links = TS.metrics.links + 1
        FS.bump(record, player, reward.opinion, "They pointed you at work")
        return HS.say(ctx, "T2_TASK_OFFER.link"), "answered"
    end
    local row = Rules.kinds[kind]
    local post, why = TS.offerPost(record, shell, player, row)
    if post == nil then
        TS.refuse(why or "no_post")
        return HS.say(ctx, "T2_TASK_OFFER.none"), "answered"
    end
    local hours = W.hours()
    local entry = W.entry(player)
    if entry == nil then return TS.refuse("no_entry") end
    local job = { kind = kind, giver = record.uid, post = post, state = "active", startHours = hours,
        untilHours = hours + Rules.defaults.holdHours, needHours = TT.data.holdHours, heldHours = 0, lastHours = hours, reward = reward }
    entry.talk2Task = job
    local keeper = TS.board()
    if keeper ~= nil then keeper.keepGiver(record.uid, player, job.untilHours + (tonumber(TT.data.claimHours) or 0)) end
    local key = W.key(player)
    if key ~= nil then TS.live[key] = true end
    Director.claim(post, TS.owner(player))
    TS.metrics.accepted = TS.metrics.accepted + 1
    TS.toast(player, "new", TT.toasts[kind])
    return HS.say(ctx, "T2_TASK_OFFER." .. kind), "answered"
end

function TS.handleReport(def, record, shell, player, ctx, now)
    local job = TS.jobOf(player)
    if job == nil or job.state ~= "done" or job.giver ~= record.uid then return nil end
    local reward = job.reward or {}
    if #(reward.items or {}) > 0 then
        W.give(player, reward.items)
        TS.metrics.items = TS.metrics.items + 1
    end
    local board = TS.board()
    if board ~= nil and board.rowOn("quest_rep_credit") then
        board.jobCredit(record, player, record.factionId, "tt:" .. tostring(job.kind) .. ":" .. tostring(job.startHours), reward.opinion)
    else
        FS.bump(record, player, reward.opinion, "You did the job")
        if reward.deed == true then W.deed(record, player) end
    end
    if reward.intel == true and W.intel(player) then TS.metrics.intel = TS.metrics.intel + 1 end
    TS.clear(player, job, "rewarded")
    TS.metrics.rewarded = TS.metrics.rewarded + 1
    TS.toast(player, "complete", TT.toasts.done)
    return HS.say(ctx, "T2_TASK_DONE.ok"), "answered"
end

function TS.handleCrew(def, record, shell, player, ctx, now)
    local switch = ProjectALife.ActivitySwitch
    local px, py, pz = W.pos(player)
    local building = W.building(px, py, pz, TT.data.offerSearch)
    if building == nil then return HS.say(ctx, "T2_ORD_CREW.no_post"), "answered" end
    local members = W.crew(record, shell)
    if #members < 2 then return HS.say(ctx, "T2_ORD_CREW.alone"), "answered" end
    local taken = Director.claimed()
    local hours = W.hours()
    local manned = 0
    for index, member in ipairs(members) do
        if index > TT.data.crewMax then break end
        local at = { x = member.shell:getX(), y = member.shell:getY(), z = member.shell:getZ() }
        local post = switch.manBuilding(member.record, building, { from = at, taken = taken,
            accept = function(candidate)
                if not W.reachable(at, candidate) then return false, "unreachable" end
                return true
            end })
        local task = post ~= nil and switch.taskFor("man_building", post, hours + TT.data.crewHours) or nil
        if task ~= nil then
            local written = Director.write(member.record.uid, function(memory)
                memory.taskActivity, memory.taskFrom, memory.taskKind = task, "player", "order_guard"
            end)
            if written ~= nil then
                Director.claim(post, member.record.uid)
                taken[switch.postKey(post)] = true
                manned = manned + 1
            end
        end
    end
    if manned == 0 then
        TS.refuse("no_post")
        return HS.say(ctx, "T2_ORD_CREW.no_post"), "answered"
    end
    TS.metrics.crewOrders = TS.metrics.crewOrders + 1
    TS.metrics.crewManned = TS.metrics.crewManned + manned
    return HS.say(ctx, "T2_ORD_CREW.ok"), "answered"
end

TT.handlers.offer = TS.handleOffer
TT.handlers.report = TS.handleReport
TT.handlers.crew = TS.handleCrew

function TS.inside(player, job)
    local x, y, z = W.pos(player)
    local post = job.post
    local dx, dy = x - post.x, y - post.y
    return dx * dx + dy * dy <= TT.data.postRadius * TT.data.postRadius and math.floor(z + 0.01) == math.floor(post.z or 0)
end

function TS.step(player, job, hours)
    if job.state == "done" then
        if hours >= (tonumber(job.claimUntil) or 0) then TS.clear(player, job, "expired") end
        return
    end
    if hours >= job.untilHours then
        TS.clear(player, job, "expired")
        TS.toast(player, "failed", TT.toasts.lapsed)
        return
    end
    local gap = hours - (tonumber(job.lastHours) or hours)
    job.lastHours = hours
    if gap > 0 and gap < 0.2 and TS.inside(player, job) then job.heldHours = (tonumber(job.heldHours) or 0) + gap end
    if (tonumber(job.heldHours) or 0) >= job.needHours then
        job.state, job.claimUntil = "done", hours + TT.data.claimHours
        Director.release(TS.owner(player))
        TS.metrics.held = TS.metrics.held + 1
        TS.toast(player, "update", TT.toasts.held)
    end
end

function TS.scan(now)
    TS.lastScanMs = now
    for _, player in ipairs(W.players()) do
        local key = W.key(player)
        if key ~= nil and TS.jobOf(player) ~= nil then TS.live[key] = true end
    end
end

function TS.tick(now)
    now = tonumber(now) or W.nowMs()
    if not Hook.on() or not ProjectALife.FactionTalk.enabled("talk2_tasks") then return end
    if now - TS.lastScanMs >= TS.scanMs or now < TS.lastScanMs then TS.scan(now) end
    if now - TS.lastTickMs < TS.tickMs and now >= TS.lastTickMs then return end
    TS.lastTickMs = now
    local hours, active = W.hours(), 0
    for key in pairs(TS.live) do
        local player = W.playerByKey(key)
        local job = player ~= nil and TS.jobOf(player) or nil
        if player == nil then
            active = active + 1
        elseif job == nil then
            TS.live[key] = nil
        else
            active = active + 1
            TS.step(player, job, hours)
        end
    end
    TS.metrics.active = active
end

if type(Events) == "table" and Events.OnTick ~= nil then
    local taskTalkTick = function()
        local ok, err = pcall(TS.tick)
        if not ok then
            TS.faults = (TS.faults or 0) + 1
            if TS.faults <= 3 then print("[ALIFE] task talk tick failed: " .. string.sub(tostring(err), 1, 160)) end
        end
    end
    if ProjectALife.Handlers ~= nil then ProjectALife.Handlers.add("OnTick", "ALifeTaskTalk", taskTalkTick)
    else Events.OnTick.Add(taskTalkTick) end
end

return TS
