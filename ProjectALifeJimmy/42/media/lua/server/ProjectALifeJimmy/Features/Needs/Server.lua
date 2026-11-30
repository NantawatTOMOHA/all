-- Needs (server): every game hour, for NPCs that are on screen or live at a player base.
--   On screen: hunger +2.5, thirst +3.5, tiredness +3 an hour (scaled by Needs_Rate); stress
--     eases 8 an hour. First seen: a little of each (varies by NPC).
--   Residents: while their base has food (not base.hungry, which Residents' stores set), they eat there; they drink there
--     either way (water isn't a store: a base out of food isn't out of water). Meals keep up with Needs_Rate (S.feedScale). Tiredness (docs/schedule.md §2.10): in a block of their day (memory.jimmyDay: a sleep window,
--     a nap, relaxing, a meal, smoking, reading, exercise) they rest by it (S.dayRest), and reading and exercise ease
--     stress (S.dayStress) - not a task block (day.at == "task": a meal on a post, S11), which rests nothing itself.
--     Outside a block it goes by jimmyResident.now, what Residents' schedule says they are on this shift:
--       rostered (now set): no night rest - their Sleep shift is their rest, whatever the clock says - and the off-duty
--         rest (8 an hour) only in a Free shift off a post; a 16 h guard ends the day near 50, a night worker where
--         a day worker does;
--       a tiredness world (now nil): the flat night rest 22-06 (12 an hour off screen, 6 on, on a post too: a pinned
--         post never rotates there) and the off-duty rest when not guarding and with no job.
--     Sitting at 70+ on a post halves the growth either way. A hungry base means hunger climbs.
--   Weakening (S.weakening): a resident whose needs start costing them health (N.drainCauses) gets one News line at their
--     base and a log line ("residentWeakening"); needs.weak holds the cause until it stops, so it's once an episode.
--     With Residents' day plan on (S4) they eat its meals instead: "residentActivity" { uid, act = "meal", hours } when
--     a meal block ran out takes S.dayMeal off hunger and thirst and stamps needs.lastMealH; the flat meal is skipped
--     only while they're on screen and their last meal is under S.mealFloorHours old (off screen, or a meal missed,
--     the flat meal again). A smoke block that ran out ("residentActivity" act "smoke") eases stress S.smokeCalm once.
--   Off screen (not residents): they fend for themselves; needs settle, then the record is dropped.
--   Stress: wounds ("npcWounded" from Injuries), a crewmate dying (Revenge.onActorDied), being held
--     up (jimmySurrender). Queued and written on the next tick, never inside A-Life's own updates.
--   Food and drink handed over ("npcGiven" from HandGifts) feed them; alcohol calms them (and gets
--     them drunk, wearing off 15 an hour).
--   Caffeine (sandbox Needs_Caffeine): coffee, tea, Vitamins (the caffeine pills), coffee beans or a cola handed over
--     ("npcGiven" with its caffeine) or taken by a resident on watch from a base store ("residentCaffeine" from
--     Residents' Stores.lua) takes tiredness off (S.caffeine), less with every dose still in them (needs.caffeine, which
--     wears off), half of it coming back as they wear off (needs.crash), and a lot of it makes them jittery (stress):
--     it buys a watch, not a night's sleep.
--   Grieving (Residents' jimmyGrief): stress stays at least 40.
--   "npcExposure" { uid, bodies }: 3+ bodies around them (checked every 10 s where they run):
--     corpse sickness +0.08 a body (up to 15), the smell for a little while; sickness eases 8 an hour.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Needs/Needs"
local J = ProjectALifeJimmy
local N = J.Needs

local S = { rates = { hunger = 2.5, thirst = 3.5, fatigue = 3, stress = -8 }, baseMeal = 6, nightRest = 12, fendRest = 10, strangerCap = N.strangerCap,
    soberRate = 15, recoverRate = 8, offDutyRest = 8, perBody = 0.08, maxBodies = 15, smellHours = 0.25, nearTiles = 60,
    pending = {}, metrics = { ticked = 0, fed = 0, rations = 0 } }
-- What a drink or a meal does (a gift, or their own rations).
S.drink, S.meal = 50, 40
-- Their own food and water (the user, 2026-09-30: "just give them some food and water so they don't die"): anyone who
-- isn't one of your residents carries rations (memory.jimmyRations, rationStart of each) and has one when hungry or
-- thirsty (eatAt), as a gift feeds them; away from you they fend for themselves and restock. Once they run out they get
-- hungry and thirsty around you, never past strangerCap (it doesn't hurt them), and gifts are welcome. A water source
-- nearby to refill from is for later (docs/tuning.md, Open).
S.rationStart, S.eatAt = { water = 2, food = 2 }, 60
N.server = S

local function enabled() return J.enabled("needs") end
local function actors() return ProjectALife and ProjectALife.ActorRegistry end
local function clamp(v) return math.max(0, math.min(100, v)) end

function S.night(hour) return hour ~= nil and (hour >= 22 or hour < 6) end

-- Tiredness each block of their day takes off an hour (Residents' memory.jimmyDay: sleep, and with the day plan relaxing,
-- which only holds them where they are: +3 growth, -3; reading a little; exercise tires, +3 on top of the growth; a meal
-- and smoking nothing: the growth alone). A task block (day.at == "task") isn't a block here: the flat rules apply.
S.dayRest = { sleep = 12, relax = 3, read = 1, exercise = -3 }
S.taskAt = "task"
-- Stress each block eases an hour, on top of the 8 it eases anyway (reading, exercise).
S.dayStress = { read = 5, exercise = 8 }
-- The day plan's meal (both, at the block's end), a smoke's calm (once), and how old a meal can be before the flat meal
-- comes back (a meal missed, or the plan's meals not reaching them, never starves anyone).
S.dayMeal, S.smokeCalm, S.mealFloorHours = 35, 10, 8

-- Caffeine: tiredness one dose takes off, by what it was (GiftWorth.caffeine). Every dose adds jitter.perDose to
-- needs.caffeine (0-100, wearing off jitter.wearOff an hour), and a dose works by (1 - caffeine / 100), never under
-- jitter.least: the fourth cup in a row does a fifth of the first. crashShare of what it took off comes back as it wears
-- off (needs.crash, crashRate an hour), so they still need their sleep; at stressAt or more they get jittery (+stress).
S.caffeine = { coffee = 30, tea = 15, pills = 20, beans = 10, cola = 8 }
S.jitter = { perDose = 25, wearOff = 5, least = 0.2, crashShare = 0.5, crashRate = 6, stressAt = 50, stress = 10 }

function S.caffeineOn() return J.opt("Needs_Caffeine", true) == true and N.on("fatigue") end

-- One dose of key into needs (in place). Returns the tiredness it took off (0: none, or switched off).
function S.dose(needs, key)
    local amount = S.caffeine[key]
    if amount == nil or not S.caffeineOn() or type(needs) ~= "table" then return 0 end
    local jt = S.jitter
    local debt = tonumber(needs.caffeine) or 0
    local before = tonumber(needs.fatigue) or 0
    needs.fatigue = clamp(before - amount * math.max(jt.least, 1 - debt / 100))
    local took = before - needs.fatigue
    needs.crash = (tonumber(needs.crash) or 0) + took * jt.crashShare
    needs.caffeine = clamp(debt + jt.perDose)
    if needs.caffeine >= jt.stressAt then needs.stress = clamp((tonumber(needs.stress) or 0) + jt.stress) end
    return took
end

-- An hour of it wearing off (in place): the jitter fades, and what it borrowed comes back as tiredness.
function S.wearOff(needs, dt)
    local caffeine, crash = tonumber(needs.caffeine), tonumber(needs.crash)
    if caffeine ~= nil then
        needs.caffeine = clamp(caffeine - S.jitter.wearOff * dt)
        if needs.caffeine <= 0 then needs.caffeine = nil end
    end
    if crash ~= nil then
        local back = math.min(crash, S.jitter.crashRate * dt)
        needs.fatigue = clamp((tonumber(needs.fatigue) or 0) + (N.on("fatigue") and back or 0))
        needs.crash = crash - back > 0.01 and crash - back or nil
    end
end

-- Their block of the day that's still on (memory.jimmyDay, written by Residents), or nil. Read from memory as Needs
-- reads jimmyTargetHold: features don't call each other.
function S.liveDay(memory, hours)
    local day = type(memory) == "table" and memory.jimmyDay or nil
    if type(day) ~= "table" or (tonumber(hours) or 0) >= (tonumber(day.untilH) or 0) then return nil end
    return day
end

local function hourNow()
    local okTime, gameTime = pcall(getGameTime)
    local _, hour = J.call(okTime and gameTime or nil, "getHour")
    return tonumber(hour)
end

-- The day plan's meals stand in for the flat meal: the plan on (Residents' sandbox option: reading it isn't calling that
-- feature), on screen, and a meal of its within S.mealFloorHours.
function S.planMeals(needs, onScreen, hours)
    if not onScreen or J.opt("Residents_DayPlan", false) ~= true then return false end
    local last = tonumber(needs.lastMealH)
    return last ~= nil and (tonumber(hours) or 0) - last < S.mealFloorHours
end

-- Meals (the flat one, the day plan's) keep pace with Needs_Rate above 100 percent: growth scales with it, so a fixed meal
-- fell behind (at 200 percent thirst climbed 1 an hour even at a base with food) and a whole crew reached 95 together and
-- lost health with no wound to show. Below 100 percent meals stay as they are (they already outpace the growth).
function S.feedScale()
    return math.max(1, (tonumber(J.opt("Needs_Rate", 100)) or 100) / 100)
end

-- A fresh set for someone first seen.
function S.seed(uid, hours)
    return { hunger = math.floor(J.hash01(tostring(uid) .. ":h") * 35), thirst = math.floor(J.hash01(tostring(uid) .. ":t") * 35),
        fatigue = math.floor(J.hash01(tostring(uid) .. ":f") * 40), stress = 0, lastHours = hours }
end

-- Advance one record's needs to game hour hours (in place). Returns the needs, or nil to drop them.
function S.advance(record, needs, hours, hour)
    local drained = N.drainCauses(needs)   -- (what cost them health over the hour now ending, before this hour's meal)
    local dt = math.max(0, hours - (tonumber(needs.lastHours) or hours))
    needs.lastHours = hours
    local rate = math.max(0, (tonumber(J.opt("Needs_Rate", 100)) or 100) / 100)
    local memory = record.memory
    local resident = type(memory.jimmyResident) == "table" and memory.jimmyResident or nil
    local onScreen = record.lifecycle == "active"
    needs.drunk = clamp((needs.drunk or 0) - S.soberRate * dt)
    needs.sickness = clamp((needs.sickness or 0) - S.recoverRate * dt)
    S.wearOff(needs, dt)
    if resident == nil and not onScreen then
        memory.jimmyRations = nil   -- (restocked while they fend for themselves: full again the next time they're near you)
        for _, need in ipairs({ "hunger", "thirst", "fatigue" }) do needs[need] = clamp((needs[need] or 0) - S.fendRest * dt) end
        needs.stress = clamp((needs.stress or 0) + S.rates.stress * dt)
        if needs.hunger <= 5 and needs.thirst <= 5 and needs.fatigue <= 5 and needs.stress <= 5 and needs.drunk <= 5
                and needs.sickness <= 5 then return nil end
        return needs
    end
    for _, need in ipairs({ "hunger", "thirst", "fatigue" }) do needs[need] = clamp((needs[need] or 0) + S.rates[need] * rate * dt) end
    needs.stress = clamp((needs.stress or 0) + S.rates.stress * dt)
    -- Anyone who isn't one of your residents gets by on their own supplies: hungry and thirsty around you (it shows, and
    -- food and water are welcome), never to the point it hurts (95: N.effects). A friendly stranger kept near a player -
    -- following, or told to wait (the "stop" gesture, 6 hours) - died of thirst, and a bottle of water only bought them
    -- half a day (a Steam report, 2026-09-30: "they stay to dead ... i gave npc a bottle of water but she still dead thirst").
    if resident == nil then
        local r = memory.jimmyRations
        if type(r) ~= "table" then
            r = { water = S.rationStart.water, food = S.rationStart.food }
            memory.jimmyRations = r
        end
        if needs.thirst >= S.eatAt and (tonumber(r.water) or 0) > 0 then
            needs.thirst, r.water = clamp(needs.thirst - S.drink), r.water - 1
            S.metrics.rations = S.metrics.rations + 1
        end
        if needs.hunger >= S.eatAt and (tonumber(r.food) or 0) > 0 then
            needs.hunger, r.food = clamp(needs.hunger - S.meal), r.food - 1
            S.metrics.rations = S.metrics.rations + 1
        end
        needs.hunger, needs.thirst = math.min(needs.hunger, S.strangerCap), math.min(needs.thirst, S.strangerCap)
    end
    if resident ~= nil then
        local bases = J.BaseAreas and J.BaseAreas.data().bases or {}
        local base = bases[resident.baseId]
        if base ~= nil and not S.planMeals(needs, onScreen, hours) then
            local meal = S.baseMeal * S.feedScale() * dt
            if base.hungry ~= true then
                needs.hunger = clamp(needs.hunger - meal)
                S.metrics.fed = S.metrics.fed + 1
            end
            needs.thirst = clamp(needs.thirst - meal)   -- (water at the base whether or not the food has run out)
        end
        local guarding = memory.jimmyTargetHold == true
        local rest = J.restFactor(resident)   -- (beds a comfort: their own bed rests them better, none worse; J.bedRest)
        local now = type(resident.now) == "string" and resident.now or nil   -- (the schedule: what they are on this shift; nil in a tiredness world)
        local day = S.liveDay(memory, hours)
        if day ~= nil and day.at ~= S.taskAt then
            -- a block of their day (a sleep window, a nap, a free act) replaces the flat night and off-duty rest
            local dayRest = S.dayRest[day.act] or 0
            needs.fatigue = clamp(needs.fatigue - dayRest * (dayRest > 0 and rest or 1) * dt)
            needs.stress = clamp(needs.stress - (S.dayStress[day.act] or 0) * dt)
        elseif now ~= nil then
            -- rostered: no night rest (a night worker would never tire, a day sleeper would rest twice); the off-duty
            -- break only in a Free shift off a post (a guard relieved early counts as Free)
            if now == "free" and not guarding then needs.fatigue = clamp(needs.fatigue - S.offDutyRest * rest * dt) end
        else
            -- a tiredness world: night rest for everyone, a guard too (a pinned post never rotates there, and a crew with
            -- no spare resident has nobody to relieve a guard, so they'd climb to 100 and stay)
            if S.night(hour) and not onScreen then needs.fatigue = clamp(needs.fatigue - S.nightRest * rest * dt) end
            if S.night(hour) and onScreen then needs.fatigue = clamp(needs.fatigue - S.nightRest * rest * dt / 2) end
            if not guarding and resident.job == nil then
                needs.fatigue = clamp(needs.fatigue - S.offDutyRest * rest * dt)    -- off duty: a proper break
            end
        end
        if guarding and needs.fatigue >= 70 then
            needs.fatigue = clamp(needs.fatigue - S.rates.fatigue * rate * dt / 2)   -- sitting at the post
        end
    end
    if type(memory.jimmySurrender) == "table" then needs.stress = math.max(needs.stress, 70) end
    if N.sadness(memory.jimmyGrief, hours) then needs.stress = math.max(needs.stress, 40) end
    for kind in pairs(N.options) do if needs[kind] ~= nil and not N.on(kind) then needs[kind] = 0 end end
    S.weakening(record, needs, drained)
    return needs
end

-- Needs starting to cost a resident health: needs.weak is set to the worst cause, and one News line and a log line are
-- readied for them (S.pendingWeak, moved to S.weakened by S.tick only once A-Life's update has gone through, and sent
-- after it); cleared once nothing drains, so the next time is a new episode. drained: what drained over the hour just
-- ended (a meal this tick can bring them back under 95, but the health is gone all the same). Only someone on screen
-- (A-Life lifecycle "active": a loaded body, where Needs takes the health, N.apply): one stored away loses none, and is
-- told about once they're back and still losing it. Strangers never get there (N.acting caps them below it).
S.weakened, S.pendingWeak = {}, {}
function S.weakening(record, needs, drained)
    local memory = record.memory
    local resident = type(memory) == "table" and type(memory.jimmyResident) == "table" and memory.jimmyResident or nil
    local causes = resident and N.drainCauses(needs) or {}
    if resident and #causes == 0 and type(drained) == "table" then causes = drained end
    if #causes == 0 then needs.weak = nil return nil end
    if needs.weak ~= nil or record.lifecycle ~= "active" then return nil end
    needs.weak = causes[1]
    S.pendingWeak[record.uid] = { uid = record.uid, baseId = resident.baseId, cause = causes[1],
        hunger = math.floor(tonumber(needs.hunger) or 0), thirst = math.floor(tonumber(needs.thirst) or 0),
        sickness = math.floor(tonumber(needs.sickness) or 0) }
    return causes[1]
end

-- The episodes queued by this tick: logged and told to Residents (its News), outside A-Life's update.
function S.tellWeakened()
    local list = S.weakened
    S.weakened = {}
    local reg = actors()
    for _, w in ipairs(list) do
        local record = reg and reg.read(w.uid) or nil
        local bases = J.BaseAreas and J.BaseAreas.data().bases or {}
        local base = w.baseId and bases[w.baseId] or nil
        J.log(string.format("needs: %s at %s is losing health to %s (hunger %d, thirst %d, sickness %d%s)", J.nameOf(record, tostring(w.uid)),
            tostring(base and base.name or w.baseId), w.cause, w.hunger, w.thirst, w.sickness,
            base and base.hungry == true and ", the base is out of food" or ""))
        J.emit("residentWeakening", { uid = w.uid, baseId = w.baseId, cause = w.cause })
    end
    return #list
end

-- Every NPC worth tracking, one game hour on.
function S.tick(hours, hour)
    local reg = actors()
    if reg == nil or type(reg.each) ~= "function" then return 0 end
    hours, hour = hours or J.worldHours(), hour or hourNow()
    local todo, dropped = {}, {}
    reg.each(function(record)
        if type(record) ~= "table" or type(record.memory) ~= "table" or record.lifecycle == "dead" then return end
        -- (A-Life 1.5 feeds and rests its companions itself: none of ours on them, and any we had go)
        if J.alifeCompanion(record.memory) then
            if record.memory.jimmyNeeds ~= nil then dropped[#dropped + 1] = record.uid end
        elseif record.lifecycle == "active" or type(record.memory.jimmyResident) == "table" or type(record.memory.jimmyNeeds) == "table" then
            todo[#todo + 1] = record.uid
        end
    end)
    for _, uid in ipairs(dropped) do
        local record = reg.read(uid)
        if record ~= nil then reg.update(uid, record.revision, function(x) x.memory.jimmyNeeds = nil end) end
    end
    for _, uid in ipairs(todo) do
        local record = reg.read(uid)
        if record ~= nil then
            S.pendingWeak[uid] = nil
            local written = reg.update(uid, record.revision, function(x)
                local needs = type(x.memory.jimmyNeeds) == "table" and x.memory.jimmyNeeds or S.seed(uid, hours)
                x.memory.jimmyNeeds = S.advance(x, needs, hours, hour)
            end)
            -- (told only once the write holds: a refused one keeps no needs.weak, and the next tick tries again)
            if written ~= nil and written ~= false and S.pendingWeak[uid] ~= nil then S.weakened[#S.weakened + 1] = S.pendingWeak[uid] end
            S.pendingWeak[uid] = nil
        end
    end
    S.metrics.ticked = S.metrics.ticked + #todo
    S.tellWeakened()
    return #todo
end

-- Queue a change: { uid = , stress = +n, hunger = -n, ... } or { groupId = , stress = +n }.
function S.queue(change) if enabled() and type(change) == "table" then S.pending[#S.pending + 1] = change end end

function S.flush(hours)
    local reg = actors()
    if reg == nil or #S.pending == 0 then return 0 end
    hours = hours or J.worldHours()
    local queue = S.pending
    S.pending = {}
    local uids = {}
    for _, change in ipairs(queue) do
        if change.groupId ~= nil and type(reg.each) == "function" then
            reg.each(function(r)
                if type(r) == "table" and type(r.memory) == "table" and r.memory.groupId == change.groupId and r.uid ~= change.except
                        and r.lifecycle ~= "dead" then
                    uids[#uids + 1] = { uid = r.uid, change = change }
                end
            end)
        elseif change.uid ~= nil then
            uids[#uids + 1] = { uid = change.uid, change = change }
        end
    end
    for _, item in ipairs(uids) do
        local record = reg.read(item.uid)
        if record ~= nil and record.lifecycle ~= "dead" and not J.alifeCompanion(record.memory) then
            reg.update(item.uid, record.revision, function(x)
                local needs = type(x.memory.jimmyNeeds) == "table" and x.memory.jimmyNeeds or S.seed(item.uid, hours)
                for _, need in ipairs(N.moodleOrder) do
                    if tonumber(item.change[need]) then needs[need] = clamp((needs[need] or 0) + item.change[need]) end
                end
                if item.change.smell then needs.smellUntilHours = hours + S.smellHours end
                if item.change.dose ~= nil then S.dose(needs, item.change.dose) end
                if tonumber(item.change.mealAt) then needs.lastMealH = math.max(tonumber(needs.lastMealH) or 0, item.change.mealAt) end
                x.memory.jimmyNeeds = needs
            end)
        end
    end
    return #uids
end

-- What a handed-over item does: hunger / thirst / stress changes.
function S.giftEffect(kind, fullType)
    local t = string.lower(tostring(fullType or ""))
    if kind == "vice" then
        local alcohol = not (string.find(t, "cigar", 1, true) or string.find(t, "tobacco", 1, true))
        return { stress = -25, thirst = string.find(t, "beer", 1, true) and -15 or nil, drunk = alcohol and 35 or nil }
    end
    if kind ~= "food" then return nil end
    if string.find(t, "water", 1, true) or string.find(t, "pop", 1, true) or string.find(t, "juice", 1, true)
            or string.find(t, "soda", 1, true) or string.find(t, "milk", 1, true) then
        return { thirst = -S.drink }
    end
    return { hunger = -S.meal }
end

-- Bodies around an NPC (reported by the machine running it).
function S.exposure(player, args)
    if not enabled() or type(args) ~= "table" or type(args.uid) ~= "string" then return nil, "off" end
    local reg = actors()
    local record = reg and reg.read(args.uid)
    if record == nil or record.lifecycle == "dead" then return nil, "no_npc" end
    if player ~= nil and J.isMultiplayer() then
        local x, y = J.xy(record.worldPosition)
        local _, px = J.call(player, "getX")
        local _, py = J.call(player, "getY")
        if x == nil or tonumber(px) == nil or (x - px) ^ 2 + (y - py) ^ 2 > S.nearTiles * S.nearTiles then return nil, "too_far" end
    end
    local bodies = math.max(0, math.min(S.maxBodies, math.floor(tonumber(args.bodies) or 0)))
    S.queue({ uid = args.uid, sickness = bodies * S.perBody, smell = true })
    return true
end
J.command("npcExposure", function(player, args) S.exposure(player, args) end)

J.on("npcWounded", function(e)
    if type(e) == "table" then S.queue({ uid = e.uid, stress = math.floor((tonumber(e.severity) or 30) / 3) }) end
end)
J.on("npcGiven", function(e)
    local effect = type(e) == "table" and S.giftEffect(e.kind, e.fullType) or nil
    if effect then effect.uid = e.uid S.queue(effect) end
    if type(e) == "table" and e.caffeine ~= nil and S.caffeine[e.caffeine] ~= nil then S.queue({ uid = e.uid, dose = e.caffeine }) end
end)

-- A resident on watch took a dose from a base store (Residents' Stores.lua S.caffeinate).
J.on("residentCaffeine", function(e)
    if type(e) == "table" and e.uid ~= nil and S.caffeine[e.caffeine] ~= nil then S.queue({ uid = e.uid, dose = e.caffeine }) end
end)

-- Residents' day plan (DayPlan.lua): a meal or a smoke block ran out (not cut short). Queued, as every change: written on
-- the next flush with A-Life's revision check.
J.on("residentActivity", function(e)
    if type(e) ~= "table" or e.uid == nil then return end
    if e.act == "meal" then
        local meal = S.dayMeal * S.feedScale()
        S.queue({ uid = e.uid, hunger = -meal, thirst = -meal, mealAt = tonumber(e.hours) or J.worldHours() })
    elseif e.act == "smoke" then
        S.queue({ uid = e.uid, stress = -S.smokeCalm })
    end
end)

J.on("actorDied", function(e)
    local actor = e and e.actor
    local group = type(actor) == "table" and type(actor.memory) == "table" and actor.memory.groupId or nil
    if group ~= nil then S.queue({ groupId = group, except = actor.uid, stress = 25 }) end
end)

S.nextMs = 0
if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        if not J.isAuthority() or not enabled() then return end
        local now = J.nowMs()
        if now < S.nextMs then return end
        S.nextMs = now + 1000
        pcall(S.flush)
    end)
end
if Events ~= nil and Events.EveryHours then
    Events.EveryHours.Add(function()
        if not J.isAuthority() or not enabled() then return end
        pcall(S.tick)
    end)
end

return S
