-- Medic rounds (server, or single player): who each medic goes to, and the treatment when they get there (shared
-- Medic.lua has the rules and the walk).
--   Every MS.cfg.scanMs: for each base with a medic on screen, its patients (residents with a need, players who called
--     and still have one, the downed first) are scored (Md.score) and each free medic is given the worst one within
--     MS.cfg.radius tiles that no other medic has and whose needs the base's Medical store can cover (memory.jimmyMedicJob,
--     relayed; MS.jobs is the server's own copy, what an arrival is checked against). A patient the store can't help is
--     left, and the base's players near the medic are told what's missing (once per MS.cfg.outNoticeMs per base).
--   "medicArrived" { medic, job }: the medic's machine says they're there. Checked: the job is that medic's, they're within
--     MS.cfg.reachTiles of the patient, at most one treatment per MS.cfg.gapMs. Then the worst need the store covers is
--     treated and its supplies taken out of the store (S.useItem: a sip of disinfectant, one use of thread, else the item):
--       our 1.3 wounds: the treatment's flags on that wound (Inj.treatmentSets, as a player's treatment writes them);
--       A-Life 1.4: Bandage is its own dressing (Health.heal on the body it binds, at its kit's heal fraction, handed to the
--         client running them: Health.syncOwner), Splint its own (Wounds.splint, applied and kept); Disinfect, Stitch and
--         Remove Bullet ours (Server14's flags, a stitch closing the wound); someone lying downed is helped up the way its
--         first aid does it (Injury.recover at its aid fraction), unless its own rescue is already on them;
--       a player: the body part treated the way the game's own treatment does it, synced (syncBodyPart).
--     Nothing left to do (or nothing the store covers): the job ends.
--   "medicSkip" { medic, job, why = "alarm" }: the patient is outside during the base alarm; they wait MS.cfg.skipMs.
--   "medicCall": a player asks for the medic (right-click, or "Medic!" in a conversation: MS.call).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Injuries/Injuries"
require "ProjectALifeJimmy/Features/Injuries/Medic"
require "ProjectALifeJimmy/Features/Injuries/Wounds14"
require "ProjectALifeJimmy/Features/Injuries/Server"
require "ProjectALifeJimmy/Features/Injuries/Server14"
local J = ProjectALifeJimmy
local Inj = J.Injuries
local Md = J.Medic
local W = J.Wounds14

local MS = Inj.medicServer or {}
Inj.medicServer = MS
MS.cfg = { scanMs = 3000, radius = 40, reachTiles = 3.5, jobMs = 120000, callMs = 300000, skipMs = 60000,
    outNoticeMs = 600000, gapMs = 3000, noticeTiles = 30, splintFactor = 2, stitchLevel = 3, alcohol = 4 }
MS.jobs = MS.jobs or {}         -- medic uid -> { id, kind, uid | key, baseId, untilMs }
MS.calls = MS.calls or {}       -- player key -> { untilMs, bases = { [baseId] = true } }
MS.deferred = MS.deferred or {} -- "npc:<uid>" / "player:<key>" -> ms until a medic may go to them again
MS.lastTreat = MS.lastTreat or {}
MS.outSaid = MS.outSaid or {}   -- baseId -> ms of the last "out of" notice
MS.nextId, MS.nextMs = MS.nextId or 0, 0
MS.metrics = MS.metrics or { jobs = 0, treated = 0, players = 0, revived = 0, outOf = 0, refused = 0 }

local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function B() return J.BaseAreas end

local function ref(job) return job.kind == "player" and ("player:" .. tostring(job.key)) or ("npc:" .. tostring(job.uid)) end

function MS.roll(a, b)
    local ok, v = pcall(ZombRandFloat, a, b)
    return ok and tonumber(v) or (a + (b - a) * math.random())
end

-- Where someone is: their body (an NPC's shell, a player), else the record's position. x, y, z or nil.
function MS.posOf(uid, record)
    local shell = Md.shellOf(uid)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    if tonumber(x) and tonumber(y) then return tonumber(x), tonumber(y), tonumber(z) or 0 end
    local px, py = J.xy(type(record) == "table" and record.worldPosition or nil)
    if px == nil then return nil end
    return px, py, tonumber(record.worldPosition.z) or 0
end

function MS.playerPos(player)
    local _, x = J.call(player, "getX")
    local _, y = J.call(player, "getY")
    local _, z = J.call(player, "getZ")
    if not (tonumber(x) and tonumber(y)) then return nil end
    return tonumber(x), tonumber(y), tonumber(z) or 0
end

local function d2(ax, ay, bx, by) return (ax - bx) ^ 2 + (ay - by) ^ 2 end

-- ---------------------------------------------------------------- the Medical store
-- A store tile's containers (the game's objects on that square), or nil when the square isn't loaded.
function MS.tileContainers(x, y, z)
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return nil end
    local _, square = J.call(cell, "getGridSquare", x, y, z or 0)
    if square == nil then return nil end
    local out = {}
    local _, objects = J.call(square, "getObjects")
    local _, size = J.call(objects, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, object = J.call(objects, "get", i)
        local _, count = J.call(object, "getContainerCount")
        for c = 0, (tonumber(count) or 0) - 1 do
            local _, inventory = J.call(object, "getContainerByIndex", c)
            if inventory ~= nil then out[#out + 1] = inventory end
        end
    end
    return out
end

-- The base's Medical store containers: list, and whether it has a Medical store marked at all.
function MS.storeOf(base)
    local tiles = B() and B().storesOf(base, "medical") or {}
    local out = {}
    for _, st in ipairs(tiles) do
        for _, inv in ipairs(MS.tileContainers(st.x, st.y, st.z) or {}) do out[#out + 1] = inv end
    end
    return out, #tiles > 0
end

function MS.findType(invs, itemType)
    for _, inv in ipairs(invs) do
        local _, item = J.call(inv, "getFirstTypeRecurse", itemType)
        if item ~= nil then return item, inv end
    end
    return nil
end

-- The kits a treatment takes for this kind of patient: "npc14" (A-Life 1.4's wounds), else ours (1.3, players).
-- Helping someone up who's lying downed takes a dressing, as A-Life's own first aid does.
function MS.kitsFor(t, kind)
    if t == "revive" then t = "bandage" end
    local def = (kind == "npc14" and W ~= nil) and W.treatments[t] or Inj.treatments[t]
    return def and def.kits or {}, def and def.keep or {}
end

-- The first kit the store holds for t: kit (item types), items ({ item, inv, type }), keep.
function MS.kitFrom(invs, t, kind)
    local kits, keep = MS.kitsFor(t, kind)
    for _, kit in ipairs(kits) do
        local items, all = {}, true
        for _, itemType in ipairs(kit) do
            local item, inv = MS.findType(invs, itemType)
            if item == nil then all = false break end
            items[#items + 1] = { item = item, inv = inv, type = itemType }
        end
        if all then return kit, items, keep end
    end
    return nil
end

function MS.consume(items, keep)
    local S = Inj.server
    for _, e in ipairs(items or {}) do
        if not (keep and keep[e.type]) and S ~= nil then S.useItem(e.item, e.type, e.inv) end
    end
end

-- ---------------------------------------------------------------- patients
-- A-Life 1.4's downed state on someone's body (lying, its own rescue not on them): the body's data, or nil.
function MS.downed14(uid, record)
    local rules = ProjectALife and ProjectALife.InjuryRules
    local m = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    local stored = type(m.injury) == "table" and m.injury.s or nil
    if stored ~= "down" or type(rules) ~= "table" or type(rules.holds) ~= "function" then return nil end
    local _, data = J.call(Md.shellOf(uid), "getModData")
    if type(data) ~= "table" or not rules.holds(data.ProjectALifeInjured) or data.ProjectALifeInjured == "healing" then return nil end
    local rescue = ProjectALife.InjuryRescue
    if type(rescue) == "table" and type(rescue.active) == "table" and rescue.active[uid] ~= nil then return nil end
    return data
end

-- What an NPC patient needs (and the kind of kits it takes): needs, kind.
function MS.npcNeeds(record, hours)
    local m = type(record.memory) == "table" and record.memory or {}
    local needs, kind
    if W ~= nil and W.on() then needs, kind = Md.needs14(m, hours), "npc14"
    elseif Inj.core() then needs, kind = Md.needs13(Inj.body(m), hours), "npc13"
    else return {}, "none" end
    if kind == "npc14" and MS.downed14(record.uid, record) then
        needs[#needs + 1] = { t = "revive", ref = "down", score = Md.scores.revive }
    elseif kind == "npc13" and #needs > 0 then
        local _, data = J.call(Md.shellOf(record.uid), "getModData")
        if type(data) == "table" and Inj.downed(data, J.nowMs()) then
            for _, x in ipairs(needs) do x.score = x.score + Md.scores.revive end   -- (knocked down: before anyone else)
        end
    end
    return needs, kind
end

function MS.needsOf(job, record, hours)
    if job.kind == "player" then
        local player = J.playerByKey(job.key)
        return player and Md.playerNeeds(player) or {}, "player", player
    end
    if record == nil or record.lifecycle == "dead" then return {}, "none" end
    local needs, kind = MS.npcNeeds(record, hours)
    return needs, kind
end

-- Could this store do anything for these needs? (have(t) for Md.pick)
function MS.haveFn(invs, kind)
    return function(t) return (MS.kitFrom(invs, t, kind)) end
end

-- ---------------------------------------------------------------- telling people
-- The base's players near a spot (members, online): MS.cfg.noticeTiles.
function MS.membersNear(base, x, y)
    local out = {}
    for _, p in ipairs(Inj.players()) do
        local who = B().who(p)
        local px, py = MS.playerPos(p)
        if B().canManage(base, who.key, who.faction, false) and px ~= nil and (x == nil or d2(px, py, x, y) <= MS.cfg.noticeTiles ^ 2) then
            out[#out + 1] = p
        end
    end
    return out
end

-- The medic is out of what a patient needs: the base's players near them are told (once a while per base), and a
-- player who called is always told.
function MS.outOf(base, medic, missing, player, now)
    if #missing == 0 then return false end
    local t = missing[1] == "revive" and "bandage" or missing[1]
    local keys = Inj.treatKeys[t]
    local what = keys and J.keyed(keys[2]) or tostring(t)
    local name = J.nameOf(medic, J.t("IGUI_ALJ_Common_Someone"))
    MS.metrics.outOf = MS.metrics.outOf + 1
    if player ~= nil then J.notice(player, "IGUI_ALJ_Medic_OutOf", name, what) end
    if now - (MS.outSaid[base.id] or -math.huge) < MS.cfg.outNoticeMs then return true end
    MS.outSaid[base.id] = now
    local x, y = MS.posOf(medic.uid, medic)
    for _, p in ipairs(MS.membersNear(base, x, y)) do
        if p ~= player then J.notice(p, "IGUI_ALJ_Medic_OutOf", name, what) end
    end
    return true
end

-- No Medical store marked at the base: the same, said once a while (a player who called is always told).
function MS.noStore(base, medic, player, now)
    local name = J.nameOf(medic, J.t("IGUI_ALJ_Common_Someone"))
    if player ~= nil then J.notice(player, "IGUI_ALJ_Medic_NoStore", name) end
    if now - (MS.outSaid[base.id] or -math.huge) < MS.cfg.outNoticeMs then return true end
    MS.outSaid[base.id] = now
    local x, y = MS.posOf(medic.uid, medic)
    for _, p in ipairs(MS.membersNear(base, x, y)) do
        if p ~= player then J.notice(p, "IGUI_ALJ_Medic_NoStore", name) end
    end
    return true
end

-- ---------------------------------------------------------------- jobs
function MS.writeJob(medicUid, job)
    local reg = actors()
    local record = reg and reg.read(medicUid)
    if record == nil then return false end
    return reg.update(medicUid, record.revision, function(x)
        x.memory = type(x.memory) == "table" and x.memory or {}
        x.memory.jimmyMedicJob = job
    end) ~= nil
end

function MS.clear(medicUid)
    local had = MS.jobs[medicUid] ~= nil
    MS.jobs[medicUid] = nil
    local reg = actors()
    local record = reg and reg.read(medicUid)
    if record ~= nil and type(record.memory) == "table" and record.memory.jimmyMedicJob ~= nil then MS.writeJob(medicUid, nil) end
    return had
end

-- World hours a job lasts, for the medic's machine (its clock isn't the server's).
local function untilHours(hours, ms)
    local minuteSeconds = Inj.minuteSeconds and Inj.minuteSeconds() or 2.5
    return hours + (ms / 1000) / math.max(0.1, minuteSeconds) / 60
end

function MS.assign(medic, patient, hours, now)
    MS.nextId = MS.nextId + 1
    local job = { id = MS.nextId, kind = patient.kind, uid = patient.uid, key = patient.key, baseId = patient.baseId,
        untilMs = now + MS.cfg.jobMs }
    MS.jobs[medic.uid] = job
    MS.metrics.jobs = MS.metrics.jobs + 1
    return MS.writeJob(medic.uid, { id = job.id, kind = job.kind, uid = job.uid, key = job.key,
        x = patient.x, y = patient.y, z = patient.z, untilH = untilHours(hours, MS.cfg.jobMs), urgent = patient.score >= Md.scores.bleed or nil })
end

-- Everyone at the bases with a medic on screen: { [baseId] = { medics = { record }, patients = { ... } } }.
function MS.gather(hours, now)
    local reg = actors()
    local byBase = {}
    if reg == nil or type(reg.each) ~= "function" then return byBase end
    local medics, residents = {}, {}
    pcall(reg.each, function(record)
        if type(record) ~= "table" or type(record.memory) ~= "table" or record.lifecycle ~= "active" then return end
        local resident = record.memory.jimmyResident
        if type(resident) ~= "table" or resident.baseId == nil then return end
        if J.alifeCompanion(record.memory) then return end   -- (with a player as A-Life 1.5's companion: A-Life heals them)
        residents[#residents + 1] = record.uid
        if Md.isMedic(record) then medics[#medics + 1] = record.uid end
    end)
    for _, uid in ipairs(medics) do
        local record = reg.read(uid)
        local baseId = record and record.memory.jimmyResident.baseId
        if baseId ~= nil and B().base(baseId) ~= nil then
            byBase[baseId] = byBase[baseId] or { medics = {}, patients = {} }
            table.insert(byBase[baseId].medics, record)
        end
    end
    for _, uid in ipairs(residents) do
        local record = reg.read(uid)
        local baseId = record and record.memory.jimmyResident.baseId
        local here = baseId and byBase[baseId]
        if here and (now >= (MS.deferred["npc:" .. uid] or 0)) then
            local needs, kind = MS.npcNeeds(record, hours)
            local x, y, z = MS.posOf(uid, record)
            if #needs > 0 and x ~= nil then
                here.patients[#here.patients + 1] = { kind = "npc", uid = uid, record = record, needs = needs, needKind = kind,
                    score = Md.score(needs), x = x, y = y, z = z, baseId = baseId }
            end
        end
    end
    for key, call in pairs(MS.calls) do
        local player = J.playerByKey(key)
        local needs = (player and now < call.untilMs) and Md.playerNeeds(player) or {}
        if #needs == 0 then MS.calls[key] = nil
        elseif now >= (MS.deferred["player:" .. key] or 0) then
            local x, y, z = MS.playerPos(player)
            for baseId in pairs(call.bases or {}) do
                local here = byBase[baseId]
                if here and x ~= nil then
                    here.patients[#here.patients + 1] = { kind = "player", key = key, player = player, needs = needs, needKind = "player",
                        score = Md.score(needs), x = x, y = y, z = z, baseId = baseId }
                end
            end
        end
    end
    return byBase
end

-- Is the medic's job still worth keeping? (the patient still there, still needing something, not timed out)
function MS.current(medic, here, now)
    local job = MS.jobs[medic.uid]
    if job == nil then return nil end
    if now >= job.untilMs then return nil end
    for _, p in ipairs(here.patients) do
        if p.kind == job.kind and p.uid == job.uid and p.key == job.key then return job, p end
    end
    return nil
end

function MS.scan(hours, now)
    hours, now = hours or J.worldHours(), now or J.nowMs()
    for uid, untilMs in pairs(MS.deferred) do if now >= untilMs then MS.deferred[uid] = nil end end
    local byBase = MS.gather(hours, now)
    local busy = {}
    for medicUid in pairs(MS.jobs) do
        local reg = actors()
        local record = reg and reg.read(medicUid)
        local baseId = record and Md.isMedic(record) and record.lifecycle == "active" and record.memory.jimmyResident.baseId or nil
        local here = baseId and byBase[baseId]
        local job = here and MS.current(record, here, now) or nil
        if job == nil then MS.clear(medicUid) else busy[ref(job)] = true end
    end
    local assigned = 0
    for baseId, here in pairs(byBase) do
        local base = B().base(baseId)
        local invs, marked = MS.storeOf(base)
        table.sort(here.patients, function(a, b)
            if a.score ~= b.score then return a.score > b.score end
            return tostring(a.uid or a.key) < tostring(b.uid or b.key)
        end)
        for _, medic in ipairs(here.medics) do
            if MS.jobs[medic.uid] == nil then
                local mx, my = MS.posOf(medic.uid, medic)
                for _, p in ipairs(here.patients) do
                    local key = ref(p)
                    if not busy[key] and now >= (MS.deferred[key] or 0) and p.uid ~= medic.uid and mx ~= nil
                            and d2(mx, my, p.x, p.y) <= MS.cfg.radius ^ 2 then
                        local x, _, missing = Md.pick(p.needs, MS.haveFn(invs, p.needKind))
                        if x ~= nil then
                            busy[key] = true
                            if MS.assign(medic, p, hours, now) then assigned = assigned + 1 end
                            break
                        elseif not marked then
                            MS.noStore(base, medic, p.kind == "player" and p.player or nil, now)
                            if p.kind == "player" then MS.calls[p.key] = nil end
                            MS.deferred[key] = now + MS.cfg.skipMs
                        else
                            MS.outOf(base, medic, missing, p.kind == "player" and p.player or nil, now)
                            if p.kind == "player" then MS.calls[p.key] = nil end
                            MS.deferred[key] = now + MS.cfg.skipMs
                        end
                    end
                end
            end
        end
    end
    return assigned
end

-- ---------------------------------------------------------------- treating
-- A-Life 1.4: the body it binds, its data and its list (refreshed from the record on a server).
local function body14(uid)
    local shell = Md.shellOf(uid)
    local _, data = J.call(shell, "getModData")
    local health = ProjectALife and ProjectALife.Health
    if type(data) ~= "table" or type(health) ~= "table" then return nil end
    if type(health.refreshInjuries) == "function" then pcall(health.refreshInjuries, data) end
    local list = type(health.injuriesOf) == "function" and health.injuriesOf(shell, data) or nil
    return shell, data, list, health
end

-- A dressing's heal fraction, as A-Life's own treatment gives it (Health.treatKits), else its default.
function MS.healFraction(itemType)
    local health = ProjectALife and ProjectALife.Health
    for _, kit in ipairs(health and type(health.treatKits) == "table" and health.treatKits or {}) do
        if type(kit) == "table" and kit.item == itemType and tonumber(kit.fraction) then return tonumber(kit.fraction) end
    end
    return 0.65
end

-- Off screen (no body bound here): the stored list's flags, as the off-screen medic does it (S14.medicTreats).
local function storedFlags(uid, fn)
    local reg = actors()
    local record = reg and reg.read(uid)
    if record == nil then return false end
    return reg.update(uid, record.revision, function(x)
        if type(x.memory) == "table" and type(x.memory.injuries) == "table" then fn(x.memory.injuries) end
    end) ~= nil
end

MS.apply14 = {
    bandage = function(uid, _, kit)
        local shell, data, list, health = body14(uid)
        if shell ~= nil and type(health.heal) == "function" then
            data.ProjectALifeHealToFraction = MS.healFraction(kit[1])
            pcall(health.heal, shell, data)
            if type(health.syncOwner) == "function" then pcall(health.syncOwner, shell) end
            return true
        end
        local Wd = ProjectALife and ProjectALife.Wounds
        return storedFlags(uid, function(l) if Wd and type(Wd.bandage) == "function" then Wd.bandage(l) end end)
    end,
    splint = function(uid)
        local Wd = ProjectALife and ProjectALife.Wounds
        if Wd == nil or type(Wd.splint) ~= "function" then return false end
        local shell, data, list, health = body14(uid)
        if shell ~= nil and type(list) == "table" then
            Wd.splint(list)
            if type(health.applyInjuries) == "function" and type(health.worldHours) == "function" then pcall(health.applyInjuries, data, list, health.worldHours()) end
            if type(health.persistInjuries) == "function" then pcall(health.persistInjuries, data) end
            if type(health.syncOwner) == "function" then pcall(health.syncOwner, shell) end
            return true
        end
        return storedFlags(uid, function(l) Wd.splint(l) end)
    end,
    revive = function(uid)
        local injury, rules = ProjectALife and ProjectALife.Injury, ProjectALife and ProjectALife.InjuryRules
        local shell = Md.shellOf(uid)
        local reg = actors()
        local data = MS.downed14(uid, reg and reg.read(uid))
        if data == nil or type(injury) ~= "table" or type(injury.recover) ~= "function" then return false end
        local settings = type(rules) == "table" and type(rules.settings) == "function" and rules.settings() or {}
        local ok = pcall(injury.recover, shell, data, J.nowMs(), "aided", tonumber(settings.aidFraction) or 0.45, true)
        if not ok then return false end
        local health = ProjectALife.Health
        local current = reg.read(uid)
        local stored = current and type(current.memory) == "table" and current.memory.injury or nil
        if type(health) == "table" and type(health.syncOwner) == "function" then pcall(health.syncOwner, shell, stored or false) end
        if type(injury.say) == "function" then pcall(injury.say, shell, data, "INJURED_UP", nil) end
        MS.metrics.revived = MS.metrics.revived + 1
        return true
    end,
}

function MS.treatNpc(uid, kind, x, kit)
    if kind == "npc13" then
        local S = Inj.server
        S.pending[#S.pending + 1] = { uid = uid, set = { id = x.ref, sets = Inj.treatmentSets(x.t, kit) } }
        return true
    end
    local fn = MS.apply14[x.t]
    if fn ~= nil then return fn(uid, x, kit) == true end
    local S14 = W and W.server
    if S14 == nil then return false end
    local sets = W.sets[x.t] or {}
    S14.queue(uid, x.ref, function(flags) for k, v in pairs(sets) do flags[k] = v or nil end end)
    if x.t == "stitch" then pcall(S14.close, uid, x.ref) end
    return true
end

local function syncPart(bp, flags)
    if type(syncBodyPart) == "function" then pcall(syncBodyPart, bp, flags) end
end

-- A player's body part treated as the game's own treatment does it (the flags are its sync masks).
MS.applyPlayer = {
    bandage = function(player, bp, index, items)
        local _, damage = J.call(player, "getBodyDamage")
        local item = items[1] and items[1].item
        local _, power = J.call(item, "getBandagePower")
        local _, alcoholic = J.call(item, "isAlcoholic")
        local life = MS.roll((MS.cfg.stitchLevel + 1) * 0.5, MS.cfg.stitchLevel + 1) + (tonumber(power) or 0)
        J.call(damage, "SetBandaged", index, true, life, alcoholic == true, items[1].type)
        syncPart(bp, 0xc001966b8e)
    end,
    disinfect = function(_, bp)
        local _, level = J.call(bp, "getAlcoholLevel")
        J.call(bp, "setAlcoholLevel", (tonumber(level) or 0) + MS.cfg.alcohol)
        syncPart(bp, 0x00608200)
    end,
    stitch = function(_, bp)
        J.call(bp, "setStitched", true)
        J.call(bp, "setStitchTime", ((1 + MS.cfg.stitchLevel) / 2) * MS.roll(2, 5))
        syncPart(bp, 0x00570188)
    end,
    splint = function(_, bp, _, items)
        J.call(bp, "setSplint", true, MS.cfg.splintFactor)
        J.call(bp, "setSplintItem", items[1] and items[1].type or "Base.Splint")
        syncPart(bp, 0x430000000)
    end,
    removeBullet = function(_, bp)
        J.call(bp, "setHaveBullet", false, MS.cfg.stitchLevel)
        syncPart(bp, 0x40460108)
    end,
}

function MS.treatPlayer(player, x, items)
    local fn = MS.applyPlayer[x.t]
    local _, damage = J.call(player, "getBodyDamage")
    local _, parts = J.call(damage, "getBodyParts")
    local _, size = J.call(parts, "size")
    for n = 0, (tonumber(size) or 0) - 1 do
        local _, bp = J.call(parts, "get", n)
        local _, index = J.call(bp, "getIndex")
        if (tonumber(index) or n) == x.ref and fn ~= nil then
            fn(player, bp, tonumber(index) or n, items)
            MS.metrics.players = MS.metrics.players + 1
            return true
        end
    end
    return false
end

-- The medic is at the patient: one treatment. Returns what was done (a treatment id), or nil and why.
function MS.arrive(args, now, hours)
    if not Md.on() or type(args) ~= "table" or type(args.medic) ~= "string" then return nil, "off" end
    now, hours = now or J.nowMs(), hours or J.worldHours()
    local job = MS.jobs[args.medic]
    if job == nil or job.id ~= tonumber(args.job) then return nil, "no_job" end
    if now - (MS.lastTreat[args.medic] or -math.huge) < MS.cfg.gapMs then return nil, "busy" end
    local reg = actors()
    local medic = reg and reg.read(args.medic)
    if medic == nil or not Md.isMedic(medic) then MS.clear(args.medic) return nil, "no_medic" end
    local patient = job.kind == "npc" and reg.read(job.uid) or nil
    local needs, kind, player = MS.needsOf(job, patient, hours)
    local mx, my = MS.posOf(args.medic, medic)
    local px, py
    if job.kind == "player" then px, py = MS.playerPos(player) elseif patient ~= nil then px, py = MS.posOf(job.uid, patient) end
    if mx == nil or px == nil then MS.clear(args.medic) return nil, "gone" end
    if d2(mx, my, px, py) > MS.cfg.reachTiles ^ 2 then MS.metrics.refused = MS.metrics.refused + 1 return nil, "too_far" end
    local base = B().base(job.baseId)
    local invs = MS.storeOf(base)
    local x, kit, missing = Md.pick(needs, MS.haveFn(invs, kind))
    if x == nil then
        if #needs > 0 and base ~= nil then MS.outOf(base, medic, missing, player, now) end
        if player ~= nil and #needs == 0 then J.notice(player, "IGUI_ALJ_Medic_Done", J.nameOf(medic, J.t("IGUI_ALJ_Common_Someone"))) end
        if player ~= nil then MS.calls[job.key] = nil end
        MS.clear(args.medic)
        return nil, #needs > 0 and "out_of" or "done"
    end
    local _, items, keep = MS.kitFrom(invs, x.t, kind)
    local ok
    if job.kind == "player" then ok = MS.treatPlayer(player, x, items or {}) else ok = MS.treatNpc(job.uid, kind, x, kit) end
    if not ok then MS.clear(args.medic) return nil, "failed" end
    MS.consume(items, keep)
    MS.lastTreat[args.medic] = now
    MS.metrics.treated = MS.metrics.treated + 1
    job.untilMs = now + MS.cfg.jobMs
    if player ~= nil then
        local keys = Inj.treatKeys[x.t]
        J.notice(player, "IGUI_ALJ_Medic_Treated", J.nameOf(medic, J.t("IGUI_ALJ_Common_Someone")), keys and J.keyed(keys[1]) or x.t)
    end
    J.log(string.format("medic: %s %s %s (%s)", tostring(args.medic), tostring(x.t), tostring(job.uid or job.key), tostring(kind)))
    return x.t
end

function MS.skip(args, now)
    if type(args) ~= "table" or type(args.medic) ~= "string" then return false end
    local job = MS.jobs[args.medic]
    if job == nil or job.id ~= tonumber(args.job) then return false end
    MS.deferred[ref(job)] = (now or J.nowMs()) + MS.cfg.skipMs
    MS.clear(args.medic)
    return true
end

-- ---------------------------------------------------------------- calling the medic
-- A player asks for the medic. Returns a text key and its arguments (the answer), and true when one is coming.
function MS.call(player, now)
    now = now or J.nowMs()
    if not Md.on() or player == nil then return "IGUI_ALJ_Medic_Off", {} end
    if #Md.playerNeeds(player) == 0 then return "IGUI_ALJ_Medic_NotHurt", {} end
    local who = B().who(player)
    local bases = {}
    for id, base in pairs(B().data().bases) do
        if B().canManage(base, who.key, who.faction, false) then bases[id] = true end
    end
    local reg = actors()
    local px, py = MS.playerPos(player)
    local best, bestD
    if reg ~= nil and type(reg.each) == "function" then
        pcall(reg.each, function(record)
            if type(record) == "table" and record.lifecycle == "active" and Md.isMedic(record) and bases[record.memory.jimmyResident.baseId] then
                local x, y = MS.posOf(record.uid, record)
                local d = (x ~= nil and px ~= nil) and d2(x, y, px, py) or math.huge
                if d <= MS.cfg.radius ^ 2 and (bestD == nil or d < bestD) then best, bestD = record, d end
            end
        end)
    end
    if best == nil then return "IGUI_ALJ_Medic_NoMedic", {} end
    local key = J.playerKey(player)
    MS.calls[key] = { untilMs = now + MS.cfg.callMs, bases = bases }
    MS.deferred["player:" .. tostring(key)] = nil
    MS.nextMs = 0
    return "IGUI_ALJ_Medic_Coming", { J.nameOf(best, J.t("IGUI_ALJ_Common_Someone")) }, true
end

J.command("medicArrived", function(_, args) MS.arrive(args) end)
J.command("medicSkip", function(_, args) MS.skip(args) end)
J.command("medicCall", function(player, args)
    local key, a = MS.call(player)
    J.notice(player, key, unpack(a))
end)

-- Does this NPC live at one of this player's bases?
function MS.residentOf(record, player)
    local resident = type(record) == "table" and Inj.field(record.memory, "jimmyResident") or nil
    local base = type(resident) == "table" and B().base(resident.baseId) or nil
    if base == nil then return false end
    local who = B().who(player)
    return B().canManage(base, who.key, who.faction, false)
end

-- "Medic!" said to one of your residents: they call the medic (or come themselves, being one).
J.addInstaller("injuries", function()
    J.talkAnswer("injuries_medic", 19, function(ctx)
        if ctx.choiceIntent ~= Md.talkChoice.id or not J.isAuthority() or ctx.record == nil or ctx.player == nil then return nil end
        if not MS.residentOf(ctx.record, ctx.player) then return nil end   -- (anyone else: A-Life answers)
        local key, a, coming = MS.call(ctx.player)
        if coming and Md.isMedic(ctx.record) then return J.t("IGUI_ALJ_Medic_TalkOnIt"), "answered" end
        local talk = { IGUI_ALJ_Medic_Coming = "IGUI_ALJ_Medic_TalkComing", IGUI_ALJ_Medic_NoMedic = "IGUI_ALJ_Medic_TalkNoMedic",
            IGUI_ALJ_Medic_NotHurt = "IGUI_ALJ_Medic_TalkNotHurt", IGUI_ALJ_Medic_Off = "IGUI_ALJ_Medic_TalkNoMedic" }
        return J.t(talk[key] or "IGUI_ALJ_Medic_TalkNoMedic", unpack(a)), "answered"
    end)
end)

function MS.onTick(now)
    if not J.isAuthority() then return end
    now = now or J.nowMs()
    if now < MS.nextMs then return end
    MS.nextMs = now + MS.cfg.scanMs
    if not Md.on() then
        for uid in pairs(MS.jobs) do MS.clear(uid) end
        return
    end
    local ok, err = pcall(MS.scan, nil, now)
    if not ok then J.log("medic rounds failed: " .. tostring(err)) end
end
if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function() MS.onTick() end)
end

return MS
