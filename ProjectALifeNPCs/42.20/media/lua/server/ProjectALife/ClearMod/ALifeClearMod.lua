require "ProjectALife/ClearMod/ALifeClearModData"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Compat/ALifeFeatureGate"

ProjectALife = ProjectALife or {}

local Data = ProjectALife.ClearModData
local Gate = ProjectALife.FeatureGate

local Core = {
    KEY = "ProjectALife.ClearMod",
    groupProfiles = {},
    jobs = {},
    jobCount = 0,
    refused = {},
    refusedCount = 0,
    seen = {},
    seenCount = 0,
    waits = {},
    waitCount = 0,
    gunMemo = {},
    gunMemoCount = 0,
    adapters = {},
    defaults = {},
    memoryStore = nil,
    metrics = {},
}
ProjectALife.ClearMod = Core

function Core.freshMetrics()
    return {
        requested = 0, released = 0, started = 0, cleared = 0, retreated = 0, failed = 0, refused = 0,
        reasons = {}, plans = 0, detours = 0, waits = 0, squeezes = 0, swats = 0, gunHeld = 0,
        gunCornered = 0, engages = 0, stacks = 0, offline = 0, preferred = 0, skipped = 0, beats = 0,
    }
end
Core.metrics = Core.freshMetrics()

function Core.reset()
    Core.groupProfiles, Core.jobs, Core.jobCount = {}, {}, 0
    Core.refused, Core.refusedCount = {}, 0
    Core.seen, Core.seenCount = {}, 0
    Core.waits, Core.waitCount = {}, 0
    Core.gunMemo, Core.gunMemoCount = {}, 0
    Core.memoryStore = nil
    Core.metrics = Core.freshMetrics()
    local avoid = ProjectALife.ClearModAvoid
    if avoid ~= nil and type(avoid.reset) == "function" then avoid.reset() end
end

function Core.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name) == true
end

function Core.ad(name)
    return Core.adapters[name] or Core.defaults[name]
end

function Core.nowMs()
    local fn = Core.adapters.nowMs
    if fn ~= nil then return fn() end
    return Gate.nowMs()
end

function Core.hours()
    local fn = Core.adapters.hours
    if fn ~= nil then return fn() end
    return Gate.worldHours()
end

function Core.count(reason)
    local reasons = Core.metrics.reasons
    reasons[reason] = (reasons[reason] or 0) + 1
end

function Core.refuse(reason)
    Core.metrics.refused = Core.metrics.refused + 1
    Core.count(reason)
    return false, reason
end

function Core.keyOf(actor)
    if type(actor) ~= "table" then return nil end
    local memory = actor.memory
    if type(memory) == "table" and memory.groupId ~= nil then return tostring(memory.groupId) end
    if actor.uid == nil then return nil end
    return "solo:" .. tostring(actor.uid)
end

function Core.store()
    if Core.memoryStore ~= nil then return Core.memoryStore end
    local data
    local fn = Core.adapters.store
    if fn ~= nil then
        data = fn()
    elseif type(ModData) == "table" and type(ModData.getOrCreate) == "function" then
        data = ModData.getOrCreate(Core.KEY)
    end
    if type(data) ~= "table" then data = {} end
    data.cleared = type(data.cleared) == "table" and data.cleared or {}
    data.profiles = type(data.profiles) == "table" and data.profiles or {}
    data.nodes = type(data.nodes) == "table" and data.nodes or {}
    Core.memoryStore = data
    Core.groupProfiles = data.profiles
    return data
end

function Core.onInit()
    Core.memoryStore = nil
    Core.jobs, Core.jobCount = {}, 0
    Core.refused, Core.refusedCount = {}, 0
    Core.seen, Core.seenCount = {}, 0
    Core.waits, Core.waitCount = {}, 0
    Core.store()
end

function Core.profileName(actor)
    if type(actor) ~= "table" then return "off" end
    local memory = actor.memory
    local name
    if type(memory) == "table" then
        name = memory.clearProfile
        if name == nil and memory.groupId ~= nil then name = Core.groupProfiles[tostring(memory.groupId)] end
    end
    if name == nil then
        local key = Core.keyOf(actor)
        if key ~= nil then name = Core.groupProfiles[key] end
    end
    if name == nil and actor.factionId ~= nil then name = Data.factions[actor.factionId] end
    if type(name) ~= "string" or Data.profiles[name] == nil then return "off" end
    return name
end

function Core.profile(actor)
    if not Core.on("clearmod_core") then return nil end
    local name = Core.profileName(actor)
    if name == "off" then return nil end
    return Data.profiles[name], name
end

function Core.noteSeen(key, now)
    if key == nil then return end
    if Core.seen[key] == nil then
        if Core.seenCount >= 128 then Core.seen, Core.seenCount = {}, 0 end
        Core.seenCount = Core.seenCount + 1
    end
    Core.seen[key] = now
end

function Core.writeMemory(actor, name)
    local fn = Core.adapters.writeMemory
    if fn ~= nil then return fn(actor, name) end
    local registry = ProjectALife.ActorRegistry
    if type(actor) ~= "table" then return false end
    if type(actor.memory) ~= "table" then actor.memory = {} end
    actor.memory.clearProfile = name
    if registry == nil or type(registry.peek) ~= "function" or type(registry.updateTransient) ~= "function" then return true end
    local current = registry.peek(actor.uid)
    if current == nil then return true end
    registry.updateTransient(current.uid, current.revision, function(record)
        record.memory = record.memory or {}
        record.memory.clearProfile = name
    end, true)
    return true
end

function Core.setGroupProfile(groupId, name)
    if type(groupId) ~= "string" or groupId == "" then return false, "bad_group" end
    if name ~= nil and Data.profiles[name] == nil then return false, "bad_profile" end
    Core.store()
    if name == nil or name == "off" then
        Core.groupProfiles[groupId] = nil
    else
        Core.groupProfiles[groupId] = name
    end
    local members = Core.ad("members")
    if members ~= nil then
        local list = members({ key = groupId })
        for index = 1, #list do
            local entry = list[index]
            if entry.actor ~= nil then Core.writeMemory(entry.actor, (name ~= "off") and name or nil) end
        end
    end
    if name == nil or name == "off" then Core.release(groupId, "profile_off") end
    return true
end

function Core.isCleared(id, hours)
    if id == nil then return false end
    local rec = Core.store().cleared[id]
    if type(rec) ~= "table" then return false end
    hours = tonumber(hours) or Core.hours()
    return hours - (tonumber(rec.h) or -1e9) <= Data.clear.clearedHours
end

function Core.markCleared(id, hours, x, y, z, groupKey)
    if id == nil then return false end
    local cleared = Core.store().cleared
    local count, oldest, oldestAt = 0, nil, 1e18
    for key, rec in pairs(cleared) do
        count = count + 1
        local at = type(rec) == "table" and tonumber(rec.h) or -1e18
        if at < oldestAt then oldest, oldestAt = key, at end
    end
    if cleared[id] == nil and count >= Data.clear.clearedCap and oldest ~= nil then cleared[oldest] = nil end
    cleared[id] = { h = tonumber(hours) or 0, x = x, y = y, z = z, g = groupKey }
    return true
end

function Core.refusedNow(id, now)
    local untilMs = Core.refused[id]
    if untilMs == nil then return false end
    now = tonumber(now) or Core.nowMs()
    if now >= untilMs or untilMs - now > Data.clear.refuseMs * 2 then
        Core.refused[id] = nil
        Core.refusedCount = Core.refusedCount - 1
        return false
    end
    return true
end

function Core.markRefused(id, now)
    if id == nil then return end
    if Core.refused[id] == nil then
        if Core.refusedCount >= 96 then Core.refused, Core.refusedCount = {}, 0 end
        Core.refusedCount = Core.refusedCount + 1
    end
    Core.refused[id] = (tonumber(now) or Core.nowMs()) + Data.clear.refuseMs
end

function Core.terminal(job)
    local phase = job.phase
    return phase == "cleared" or phase == "retreated" or phase == "failed"
end

function Core.activeJob(actor)
    local key = Core.keyOf(actor)
    local job = key ~= nil and Core.jobs[key] or nil
    if job == nil or Core.terminal(job) then return nil end
    return job
end

function Core.fighting(job, actor)
    local phase = job.phase
    if phase == "retreat" then return false end
    if phase == "assemble" then
        return actor ~= nil and job.arrived[actor.uid] == true
    end
    return true
end

function Core.prune(now)
    local limit = Data.clear.jobIdleMs
    for key, job in pairs(Core.jobs) do
        if now - (job.touchedAt or 0) > limit or now < (job.touchedAt or 0) - limit then
            Core.drop(key, job)
        end
    end
end

function Core.drop(key, job)
    if Core.jobs[key] == nil then return end
    Core.jobs[key] = nil
    Core.jobCount = Core.jobCount - 1
    local job_ = ProjectALife.ClearModJob
    if job_ ~= nil and type(job_.cleanup) == "function" then job_.cleanup(job) end
end

function Core.request(group, target, profile)
    local key, actor
    if type(group) == "string" then
        key = group
    elseif type(group) == "table" then
        actor = group
        key = Core.keyOf(group)
    end
    if key == nil then return Core.refuse("no_group") end
    Core.metrics.requested = Core.metrics.requested + 1
    if not Core.on("clearmod_core") or not Core.on("clearmod_clear") then return Core.refuse("rows_off") end
    local name = profile
    if name == nil then
        if actor ~= nil then name = Core.profileName(actor) else name = Core.groupProfiles[key] end
    end
    if name == nil or name == "off" then return Core.refuse("profile_off") end
    local def = Data.profiles[name]
    if def == nil then return Core.refuse("bad_profile") end
    if def.clear ~= true then return Core.refuse("profile_no_clear") end
    local describe = Core.ad("describe")
    local info = describe ~= nil and describe(target) or nil
    if type(info) ~= "table" or info.id == nil then return Core.refuse("no_building") end
    local now = Core.nowMs()
    local existing = Core.jobs[key]
    if existing ~= nil then
        if not Core.terminal(existing) then
            if existing.id == info.id then
                existing.touchedAt = now
                return true, existing
            end
            return Core.refuse("busy")
        end
        Core.drop(key, existing)
    end
    if Core.isCleared(info.id) then
        Core.metrics.skipped = Core.metrics.skipped + 1
        return true, nil, "already_cleared"
    end
    if Core.refusedNow(info.id, now) then return Core.refuse("recently_refused") end
    if Core.jobCount >= Data.clear.maxJobs then
        Core.prune(now)
        if Core.jobCount >= Data.clear.maxJobs then return Core.refuse("max_jobs") end
    end
    local job = ProjectALife.ClearModJob.new(key, actor, info, name, now)
    Core.jobs[key] = job
    Core.jobCount = Core.jobCount + 1
    Core.noteSeen(key, now)
    return true, job
end

function Core.release(group, reason)
    local key
    if type(group) == "string" then key = group elseif type(group) == "table" then key = Core.keyOf(group) end
    local job = key ~= nil and Core.jobs[key] or nil
    if job == nil then return false end
    Core.metrics.released = Core.metrics.released + 1
    if reason ~= nil then Core.count("release_" .. tostring(reason)) end
    Core.drop(key, job)
    return true
end

function Core.onApproach(actor, shell, context, buildingId, interior)
    if buildingId == nil or not Core.on("clearmod_core") or not Core.on("clearmod_clear") then return nil end
    local profile = Core.profile(actor)
    local key = Core.keyOf(actor)
    local job = key ~= nil and Core.jobs[key] or nil
    if job == nil and (profile == nil or profile.clear ~= true) then return nil end
    local now = Core.nowMs()
    if Core.refusedNow(buildingId, now) then return "skip" end
    if job ~= nil and job.id == buildingId then
        if job.phase == "cleared" then return nil end
        if job.phase == "retreated" or job.phase == "failed" then return "skip" end
        return "hold", { kind = "idle", intent = "clearmod_wait", cooldownUntilMs = now + 400 }
    end
    if Core.isCleared(buildingId) or type(interior) ~= "table" then return nil end
    local ok, made = Core.request(actor, { buildingId = buildingId, x = interior.x, y = interior.y, z = interior.z })
    if ok and made ~= nil then
        return "hold", { kind = "idle", intent = "clearmod_wait", cooldownUntilMs = now + 400 }
    end
    return nil
end

function Core.avoids(actor, id)
    if id == nil or Core.profile(actor) == nil then return false end
    return Core.refusedNow(id, Core.nowMs())
end

function Core.preferred(actor, shell, done, radius)
    if not Core.on("clearmod_clear") or Core.profile(actor) == nil then return nil end
    local pos = Core.ad("posOf")
    local sx, sy, sz = pos(shell)
    if sx == nil then return nil end
    local hours, now = Core.hours(), Core.nowMs()
    local limit = math.min(tonumber(radius) or Data.clear.preferRadius, Data.clear.preferRadius)
    limit = limit * limit
    local bestId, bestD, bx, by, bz
    for id, rec in pairs(Core.store().cleared) do
        if type(rec) == "table" and (type(done) ~= "table" or done[id] ~= true)
                and hours - (tonumber(rec.h) or -1e9) <= Data.clear.clearedHours
                and rec.x ~= nil and rec.y ~= nil and math.abs((tonumber(rec.z) or sz) - sz) < 1.5
                and not Core.refusedNow(id, now) then
            local d = (rec.x - sx) ^ 2 + (rec.y - sy) ^ 2
            if d <= limit and (bestD == nil or d < bestD) then bestId, bestD, bx, by, bz = id, d, rec.x, rec.y, rec.z end
        end
    end
    if bestId == nil then return nil end
    local square = Core.ad("square")(bx, by, bz)
    if square == nil then return nil end
    Core.metrics.preferred = Core.metrics.preferred + 1
    return bestId, square
end

function Core.zombieMode(actor)
    local profile = Core.profile(actor)
    local job = Core.activeJob(actor)
    if profile == nil and job == nil then return nil end
    if job ~= nil and Core.on("clearmod_clear") and Core.on("clearmod_footwork") and Core.fighting(job, actor) then
        return "fight"
    end
    if job ~= nil and job.phase == "retreat" then return "avoid" end
    if profile ~= nil and profile.travel == true and Core.on("clearmod_avoid") then return "avoid" end
    return nil
end

function Core.stance(actor, facts, choice, reason, shell, threat)
    if choice ~= "bypass" or reason ~= "zombie_avoid_mode" or type(facts) ~= "table" or facts.routeBlocked ~= true then
        return choice, reason
    end
    if not Core.on("clearmod_footwork") or Core.profile(actor) == nil then return choice, reason end
    local pos = Core.ad("posOf")
    local sx, sy, sz = pos(shell)
    local tx, ty, tz = pos(threat)
    if sx == nil or tx == nil or math.abs((sz or 0) - (tz or 0)) >= 0.5 then return choice, reason end
    local contact = Data.travel.contactTiles
    if (tx - sx) ^ 2 + (ty - sy) ^ 2 > contact * contact then return choice, reason end
    Core.metrics.swats = Core.metrics.swats + 1
    return "commit", "clearmod_swat"
end

function Core.gunVerdict(actor, shell, target, facts, now)
    if not Core.on("clearmod_footwork") then return nil end
    local profile = Core.profile(actor)
    if profile == nil or profile.silent ~= true then return nil end
    if not Core.ad("isZombie")(target) then return nil end
    now = tonumber(now) or Core.nowMs()
    local uid = actor.uid
    local memo = uid ~= nil and Core.gunMemo[uid] or nil
    if memo ~= nil and memo.target == target and now >= memo.atMs and now - memo.atMs < Data.travel.gunMemoMs then
        return memo.verdict, memo.why
    end
    local verdict, why
    if not Core.ad("hasMelee")(shell) then
        verdict, why = nil, nil
    else
        local near = Core.ad("contactCount")(shell, now)
        local job = Core.activeJob(actor)
        local limit = (job ~= nil and job.phase ~= "retreat") and Data.clear.corneredGuns or Data.travel.corneredGuns
        if limit > 0 and near >= limit then
            Core.metrics.gunCornered = Core.metrics.gunCornered + 1
            verdict, why = true, "clearmod_cornered"
        elseif near >= 1 and Core.ad("health")(actor, shell) <= Data.clear.woundedHealth then
            Core.metrics.gunCornered = Core.metrics.gunCornered + 1
            verdict, why = true, "clearmod_low_health"
        else
            Core.metrics.gunHeld = Core.metrics.gunHeld + 1
            verdict, why = false, "clearmod_silent"
        end
    end
    if uid ~= nil then
        if memo == nil then
            if Core.gunMemoCount >= 96 then Core.gunMemo, Core.gunMemoCount = {}, 0 end
            memo = {}
            Core.gunMemo[uid] = memo
            Core.gunMemoCount = Core.gunMemoCount + 1
        end
        memo.target, memo.atMs, memo.verdict, memo.why = target, now, verdict, why
    end
    return verdict, why
end

function Core.routeVerdict(actor, shell, goal, now)
    local avoid = ProjectALife.ClearModAvoid
    if avoid == nil or type(avoid.verdict) ~= "function" then return nil end
    return avoid.verdict(actor, shell, goal, now)
end

function Core.offlineMark(record, houses, hours)
    if type(record) ~= "table" or not Core.on("clearmod_core") or not Core.on("clearmod_clear") then return false end
    local name = record.clearProfile
    if name == nil and record.id ~= nil then name = Core.groupProfiles[tostring(record.id)] end
    if name == nil and record.factionId ~= nil then name = Data.factions[record.factionId] end
    local def = type(name) == "string" and Data.profiles[name] or nil
    if def == nil or def.clear ~= true then return false end
    local count = math.max(0, math.floor(tonumber(houses) or 0))
    if count < 1 then return false end
    record.clearedHouses = (tonumber(record.clearedHouses) or 0) + count
    record.clearedAtHours = tonumber(hours) or 0
    if record.nodeId ~= nil then
        local nodes = Core.store().nodes
        local total = 0
        for _ in pairs(nodes) do total = total + 1 end
        if nodes[record.nodeId] == nil and total >= Data.clear.clearedCap then Core.store().nodes = {} nodes = Core.store().nodes end
        nodes[record.nodeId] = tonumber(hours) or 0
    end
    Core.metrics.offline = Core.metrics.offline + 1
    return true
end

function Core.countClearing()
    local total = 0
    for _, job in pairs(Core.jobs) do
        if not Core.terminal(job) then total = total + 1 end
    end
    return total
end

function Core.qaLine()
    local metrics = Core.metrics
    local now = Core.nowMs()
    local groups, walking = 0, 0
    for _, at in pairs(Core.seen) do
        if now - at <= 60000 then groups = groups + 1 end
    end
    for _, at in pairs(Core.waits) do
        if type(at) == "table" and now - (at.at or 0) <= 10000 then walking = walking + 1 end
    end
    local parts = {}
    for reason, count in pairs(metrics.reasons) do parts[#parts + 1] = reason .. "=" .. tostring(count) end
    table.sort(parts)
    return "[ALIFE-QA] ClearMod: groups=" .. groups .. " walking=" .. walking
        .. " clearing=" .. Core.countClearing() .. " cleared=" .. metrics.cleared
        .. " retreated=" .. metrics.retreated .. " failed=" .. metrics.failed
        .. " refused=" .. metrics.refused .. "{" .. table.concat(parts, ",") .. "}"
        .. " plans=" .. metrics.plans .. " detours=" .. metrics.detours .. " waits=" .. metrics.waits
        .. " swats=" .. metrics.swats .. " gunHeld=" .. metrics.gunHeld .. " engages=" .. metrics.engages
        .. " offline=" .. metrics.offline .. " preferred=" .. metrics.preferred
end

if type(Events) == "table" and Events.OnInitGlobalModData ~= nil and type(Events.OnInitGlobalModData.Add) == "function" then
    Events.OnInitGlobalModData.Add(Core.onInit)
end

return Core
