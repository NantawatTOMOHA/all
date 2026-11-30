-- Medic rounds (Injuries; sandbox Injuries_MedicRounds, on by default): a resident with the medic specialty (A-Life's
-- conduct "medic") walks over to whoever at their base needs patching up and treats them from the base's Medical store.
--   Patients: residents of the same base with a wound that needs something (a dressing on a bleeding wound first, then a
--     bullet out, a stitch, a splint, disinfecting, a dressing on the rest), downed ones before anyone (A-Life's lying
--     state; with its wounds off, its short knock-down), and players of the base who asked ("Call the medic" on the right-click
--     menu, or "Medic!" in a conversation with one of their residents). Who is worst goes first (Md.score).
--   The server (MedicServer.lua) picks the patients and writes memory.jimmyMedicJob on the medic (relayed to the machine
--     running them); the NPC's machine walks them there with this file's module (jimmy_medic_rounds) and says when
--     they've arrived ("medicArrived"); the server checks they're close, takes one treatment's supplies from the store and
--     applies it, one treatment every Md.cfg.treatMs, until nothing is left that the store can cover.
--   Under the base alarm a medic only goes to a patient under a roof: outside they wait it out ("medicSkip", alarm).
-- This file: the triage (pure, shared so the server and the tests read the same rules) and the walking module.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Relay"
require "ProjectALifeJimmy/Features/Injuries/Injuries"
local J = ProjectALifeJimmy
local Inj = J.Injuries

local Md = J.Medic or {}
J.Medic = Md
Inj.medic = Md

Md.module = "jimmy_medic_rounds"
Md.cfg = Md.cfg or {}
Md.cfg.reach = 1.8              -- close enough to treat (tiles): the server allows a little more (MedicServer reachTiles)
Md.cfg.treatMs = 4000           -- one treatment takes this long (the arrival is sent again this often while there)
Md.cfg.walkTimeoutMs = 8000     -- one leg of the walk (A-Life's movement is asked again after it)
Md.sent = Md.sent or {}         -- medic uid -> { job, atMs }: the last arrival this machine sent
Md.skipped = Md.skipped or {}   -- medic uid -> job id already reported as waiting out the alarm
Md.said = Md.said or {}         -- medic uid -> job id they've said their line for
Md.metrics = Md.metrics or { walks = 0, arrivals = 0, waits = 0 }

-- (the job field travels to the NPC's machine with our other fields: Services/Relay.lua)
do
    local relay = J.Relay
    if type(relay) == "table" and type(relay.keys) == "table" then
        local listed = false
        for _, key in ipairs(relay.keys) do if key == "jimmyMedicJob" then listed = true end end
        if not listed then relay.keys[#relay.keys + 1] = "jimmyMedicJob" end
    end
end

function Md.on() return J.enabled("injuries") and J.opt("Injuries_MedicRounds", true) == true end

-- A medic at a base: conduct "medic", a resident, not away on a mission nor with a player as A-Life 1.5's companion.
function Md.isMedic(record)
    local m = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    return m ~= nil and m.conduct == "medic" and type(Inj.field(m, "jimmyResident")) == "table" and Inj.field(m, "jimmyMission") == nil
        and record.lifecycle ~= "dead" and not J.alifeCompanion(m)
end

-- ---------------------------------------------------------------- triage
-- Each need: { t = treatment, ref = what it's on (our wound id, A-Life's wound key, a body part index, "down"), score }.
-- Scores: a downed patient first, then a bleeding wound's dressing, a bullet, a stitch, a splint, disinfecting (more for
-- an infected wound), a dressing on a wound that has stopped bleeding; the wound's severity (0-100) orders the same kind.
Md.scores = { revive = 5000, bleed = 1000, removeBullet = 600, stitch = 500, splint = 400, disinfect = 300, infected = 200, bandage = 200 }

local function need(list, t, ref, score) list[#list + 1] = { t = t, ref = ref, score = score } end

-- Our 1.3 wound model (memory.jimmyBody): what each wound needs.
function Md.needs13(body, hours)
    local out = {}
    for _, i in ipairs(type(body) == "table" and type(body.injuries) == "table" and body.injuries or {}) do
        if type(i) == "table" then
            local sev = math.max(0, math.min(100, tonumber(i.severity) or 0))
            for _, id in ipairs(Inj.treatmentOrder) do
                local t = Inj.treatments[id]
                if t.needs(i) then
                    local score
                    if id == "bandage" then score = Inj.bleeding(i, hours) and Md.scores.bleed or Md.scores.bandage
                    elseif id == "disinfect" then score = Md.scores.disinfect + (i.infected and Md.scores.infected or 0)
                    else score = Md.scores[id] end
                    need(out, id, i.id, score + sev)
                end
            end
        end
    end
    return out
end

-- A-Life 1.4's list (memory.injuries, entries { p, k, s, h, b, sp }) with our flags on it (memory.jimmyWoundExtra).
-- Bandage and Splint are A-Life's own dressing (it covers every open wound, or sets every break, at once); Disinfect,
-- Stitch and Remove Bullet ours, per wound.
function Md.needs14(memory, hours)
    local out = {}
    local W = J.Wounds14
    if W == nil then return out end
    local list = type(memory) == "table" and memory.injuries or nil
    local view = W.view(type(list) == "table" and list or {}, hours, memory).injuries
    local dress, splint
    for _, i in ipairs(view) do
        local sev = math.max(0, math.min(100, tonumber(i.severity) or 0))
        for _, id in ipairs(Inj.treatmentOrder) do
            local t = W.treatments[id]
            if t ~= nil and t.needs(i) and not (t.blocked and t.blocked(i)) then
                if id == "bandage" then
                    local score = (i.bleeding and Md.scores.bleed or Md.scores.bandage) + sev
                    if dress == nil or score > dress.score then dress = { t = "bandage", ref = "all", score = score } end
                elseif id == "splint" then
                    local score = Md.scores.splint + sev
                    if splint == nil or score > splint.score then splint = { t = "splint", ref = "all", score = score } end
                elseif id == "disinfect" then need(out, id, i.id, Md.scores.disinfect + (i.infected and Md.scores.infected or 0) + sev)
                else need(out, id, i.id, Md.scores[id] + sev) end
            end
        end
    end
    if dress then out[#out + 1] = dress end
    if splint then out[#out + 1] = splint end
    return out
end

-- A player's body (the game's BodyDamage), each part: { t, ref = part index, score }.
function Md.playerNeeds(player)
    local out = {}
    local _, damage = J.call(player, "getBodyDamage")
    local _, parts = J.call(damage, "getBodyParts")
    local _, size = J.call(parts, "size")
    for n = 0, (tonumber(size) or 0) - 1 do
        local _, bp = J.call(parts, "get", n)
        local _, index = J.call(bp, "getIndex")
        index = tonumber(index) or n
        local function is(method) local _, v = J.call(bp, method) return v == true end
        local function num(method) local _, v = J.call(bp, method) return tonumber(v) or 0 end
        local bandaged, bleeding = is("bandaged"), is("bleeding") or num("getBleedingTime") > 0
        local deep, bullet = is("isDeepWounded"), is("haveBullet")
        local open = deep or bullet or is("scratched") or is("isCut") or is("bitten") or is("isBurnt")
        local sev = math.max(0, math.min(100, 100 - num("getHealth")))
        if bleeding and not bandaged then need(out, "bandage", index, Md.scores.bleed + sev) end
        if bullet then need(out, "removeBullet", index, Md.scores.removeBullet + sev) end
        if deep and not is("stitched") then need(out, "stitch", index, Md.scores.stitch + sev) end
        if num("getFractureTime") > 0 and not is("isSplint") then need(out, "splint", index, Md.scores.splint + sev) end
        if open and not bandaged and num("getAlcoholLevel") <= 0 then
            need(out, "disinfect", index, Md.scores.disinfect + (is("isInfectedWound") and Md.scores.infected or 0) + sev)
        end
        if open and not bandaged and not bleeding then need(out, "bandage", index, Md.scores.bandage + sev) end
    end
    return out
end

-- Worst first; equal scores keep the order they were found in (Kahlua's sort doesn't).
function Md.sorted(needs)
    local list = {}
    for n, x in ipairs(needs or {}) do list[#list + 1] = { t = x.t, ref = x.ref, score = x.score, n = n } end
    table.sort(list, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.n < b.n end)
    return list
end

-- A patient's priority: their worst need, plus a little for each other one (two bleeding wounds before one).
function Md.score(needs)
    local top, count = 0, 0
    for _, x in ipairs(needs or {}) do
        count = count + 1
        if (tonumber(x.score) or 0) > top then top = tonumber(x.score) or 0 end
    end
    if count == 0 then return 0 end
    return top + (count - 1) * 5
end

-- The first need the supplies cover: need, kit (the item types it takes). have(t) -> kit or nil. Needs no kit covers
-- come back as the second list (what to say they're out of).
function Md.pick(needs, have)
    local missing, seen = {}, {}
    for _, x in ipairs(Md.sorted(needs)) do
        local kit = have(x.t)
        if kit ~= nil then return x, kit, missing end
        if not seen[x.t] then seen[x.t] = true missing[#missing + 1] = x.t end
    end
    return nil, nil, missing
end

-- ---------------------------------------------------------------- the walk (the machine running the medic)
local function shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end
Md.shellOf = shellOf

local function send(command, args)
    if J.isMultiplayerClient() then
        local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
        if player ~= nil and type(sendClientCommand) == "function" then sendClientCommand(player, J.MODULE, command, args) end
    elseif J.commands[command] then
        J.commands[command](nil, args)
    end
end
Md.send = send

-- The job on a medic's memory, while it's still current (world hours).
function Md.jobOf(record, hours)
    local job = type(record) == "table" and Inj.field(record.memory, "jimmyMedicJob") or nil
    if type(job) ~= "table" or job.id == nil then return nil end
    if tonumber(job.untilH) ~= nil and (tonumber(hours) or J.worldHours()) > tonumber(job.untilH) then return nil end
    return job
end

-- Where the patient is now: their body on screen (an NPC's shell, a player), else where the job says.
function Md.patientAt(job)
    local target
    if job.kind == "player" then target = J.playerByKey(job.key) else target = shellOf(job.uid) end
    local _, x = J.call(target, "getX")
    local _, y = J.call(target, "getY")
    local _, z = J.call(target, "getZ")
    if tonumber(x) and tonumber(y) then return tonumber(x), tonumber(y), tonumber(z) or 0, target end
    if tonumber(job.x) and tonumber(job.y) then return tonumber(job.x), tonumber(job.y), tonumber(job.z) or 0, nil end
    return nil
end

-- Is this spot under a roof (inside a building)? Unknown counts as not.
function Md.underCover(x, y, z)
    local okCell, cell = pcall(getCell)
    if not okCell or cell == nil then return false end
    local _, sq = J.call(cell, "getGridSquare", math.floor(x), math.floor(y), math.floor(z or 0))
    if sq == nil then return false end
    local _, outside = J.call(sq, "isOutside")
    return outside == false
end

local function alarmed(record, hours)
    local untilH = tonumber(Inj.field(record.memory, "jimmyAlarmUntil"))
    return untilH ~= nil and (tonumber(hours) or J.worldHours()) < untilH
end
Md.alarmed = alarmed

local function say(shell, prefix)
    local speech = ProjectALife and ProjectALife.Speech
    local lines = J.lines(prefix)
    if shell == nil or #lines == 0 or speech == nil or type(speech.say) ~= "function" then return false end
    local ok, r = pcall(ZombRand, #lines)
    return pcall(speech.say, shell, lines[((ok and tonumber(r) or 0) % #lines) + 1], { earshot = 20 })
end

-- One medic's step: nil (nothing to do here), "walk" + target, "wait" (the alarm, patient outside), or "treat".
function Md.step(actor, shell, now, hours)
    if not Md.on() or not Md.isMedic(actor) then return nil end
    local job = Md.jobOf(actor, hours)
    if job == nil then return nil end
    local care = Inj.care
    if care ~= nil and type(care.tending) == "table" and care.tending[actor.uid] ~= nil then return nil end   -- (dressing a call for help first)
    local px, py, pz = Md.patientAt(job)
    if px == nil then return nil end
    if alarmed(actor, hours) and not Md.underCover(px, py, pz) then
        if Md.skipped[actor.uid] ~= job.id then
            Md.skipped[actor.uid] = job.id
            Md.metrics.waits = Md.metrics.waits + 1
            send("medicSkip", { medic = actor.uid, job = job.id, why = "alarm" })
        end
        return "wait"
    end
    local _, sx = J.call(shell, "getX")
    local _, sy = J.call(shell, "getY")
    local _, sz = J.call(shell, "getZ")
    if not (tonumber(sx) and tonumber(sy)) then return nil end
    if J.floorOf(sz) ~= J.floorOf(pz) or (sx - px) ^ 2 + (sy - py) ^ 2 > Md.cfg.reach * Md.cfg.reach then
        return "walk", { x = px, y = py, z = pz }, job
    end
    local sent = Md.sent[actor.uid]
    if sent == nil or sent.job ~= job.id or now - sent.atMs >= Md.cfg.treatMs then
        Md.sent[actor.uid] = { job = job.id, atMs = now }
        Md.metrics.arrivals = Md.metrics.arrivals + 1
        if Md.said[actor.uid] ~= job.id then
            Md.said[actor.uid] = job.id
            say(shell, "IGUI_ALJ_Medic_Treat")
        end
        send("medicArrived", { medic = actor.uid, job = job.id })
    end
    return "treat", nil, job
end

function Md.evaluate(actor, shell, context)
    if type(actor) ~= "table" then return nil end
    local now = (context and context.now) or J.nowMs()
    if Inj.hitLately(actor, now) then return nil end
    local step, target, job = Md.step(actor, shell, now, J.worldHours())
    if step == "walk" and context and type(context.startMovement) == "function" then
        Md.metrics.walks = Md.metrics.walks + 1
        local pace = (job and job.urgent) and "run" or "walk"
        local ok, state = pcall(context.startMovement, actor, shell, target, "medic_rounds", { pace = pace, timeoutMs = Md.cfg.walkTimeoutMs })
        if ok and state ~= nil then return state end
        return nil
    elseif step == "treat" then
        if context and type(context.setActivity) == "function" then pcall(context.setActivity, actor, "idle", "medic_treat") end
        J.call(shell, "setMoving", false)
        local animations = ProjectALife and ProjectALife.Animations
        if animations and type(animations.apply) == "function" then pcall(animations.apply, shell, "heal_bandage") end
        return { kind = "idle", intent = "medic_treat", cooldownUntilMs = now + 1000 }
    end
    return nil
end

-- A-Life runs it (after fighting, with the other upkeep modules).
function Md.ensureModule()
    if Md.registered then return true end
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    if type(registry) ~= "table" or type(registry.register) ~= "function" then return false end
    local ok, done = pcall(J.registerModule, { id = Md.module, kind = "upkeep", priority = 9, defaultEnabled = true,
        label = J.t("IGUI_ALJ_Module_MedicRounds"), summary = J.t("IGUI_ALJ_Module_MedicRoundsHelp"),
        evaluate = function(actor, shell, context) return Md.evaluate(actor, shell, context) end })
    if ok and done == true then Md.registered = true end
    return Md.registered == true
end

-- ---------------------------------------------------------------- "Medic!" in a conversation
Md.talkChoice = { id = "JIMMY_MEDIC", textKey = "IGUI_ALJ_Medic_TalkChoice", words = "medic", topic = "Personal" }

J.addInstaller("injuries", function()
    if not Md.on() then return J.NOTHING_TO_INSTALL end
    Md.talkChoice.text = J.t(Md.talkChoice.textKey)
    J.addTalkChoice("medic_rounds", Md.talkChoice)   -- (its own status line: a missing talk menu never marks Injuries)
    pcall(Md.ensureModule)
end)

Md.nextMs = 0
function Md.onTick(now)
    if type(isServer) == "function" and isServer() then return end
    now = now or J.nowMs()
    if now < Md.nextMs then return end
    Md.nextMs = now + 5000
    if Md.on() then pcall(Md.ensureModule) end
end
if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function() Md.onTick() end)
end

return Md
