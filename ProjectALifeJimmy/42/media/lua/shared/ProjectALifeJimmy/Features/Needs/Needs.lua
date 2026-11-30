-- Needs: hunger, thirst, tiredness and stress for NPCs (docs/npc-health-design.md, phase 3).
--   memory.jimmyNeeds = { hunger, thirst, fatigue, stress (0-100), lastHours }   (server-owned:
--   Server.lua; relayed to clients)
--   Effects, on the machine running the NPC (each second): tired NPCs can't sprint (A-Life's own
--   endurance, capped), hungry / thirsty / exhausted / panicked ones aim worse (the shared aim
--   factors), and starving or dehydrated ones slowly lose health.
--   Also: drunk (alcohol handed over), corpse sickness (living near bodies: the machine running
--   the NPC counts bodies around them and reports it, "npcExposure"), the smell, grief (Residents'
--   jimmyGrief), and A-Life's own fear and panic (its shell timers) - moodles only for those two.
--   Moodles for Medical Check (J.moodleProviders) and a hover tag line when a need is pressing.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/AimFactors"
local J = ProjectALifeJimmy

local N = { lastSync = {}, metrics = { starving = 0 } }
J.Needs = N

-- Moodle words by level (value at or above), vanilla-style.
N.levels = {
    hunger = { { 95, "Starving" }, { 80, "Very Hungry" }, { 60, "Hungry" }, { 40, "Peckish" } },
    thirst = { { 95, "Dying of Thirst" }, { 80, "Parched" }, { 60, "Thirsty" }, { 40, "Slightly Thirsty" } },
    fatigue = { { 85, "Exhausted" }, { 70, "Tired" }, { 50, "Drowsy" } },
    stress = { { 90, "Nervous Wreck" }, { 75, "Stressed" }, { 60, "Agitated" }, { 40, "Anxious" } },
    drunk = { { 70, "Very Drunk" }, { 40, "Drunk" }, { 20, "Tipsy" } },
    sickness = { { 75, "Sick" }, { 50, "Nauseous" }, { 25, "Queasy" } },
}
N.icons = { hunger = "Status_Hunger", thirst = "Status_Thirst", fatigue = "Mood_Sleepy", stress = "Mood_Stressed",
    drunk = "Mood_Drunk", sickness = "Mood_Nauseous" }
N.order = { "hunger", "thirst", "fatigue", "stress" }
N.moodleOrder = { "hunger", "thirst", "fatigue", "stress", "drunk", "sickness" }
N.scan = { radius = 3, everyMs = 10000, smellBodies = 3, next = {} }

local function enabled() return J.enabled("needs") end

-- Each moodle can be switched off (sandbox): off, it doesn't grow, show or do anything.
N.options = { hunger = "Needs_Hunger", thirst = "Needs_Thirst", fatigue = "Needs_Fatigue", stress = "Needs_Stress",
    drunk = "Needs_Drunk", sickness = "Needs_CorpseSickness", grief = "Needs_Grief", fear = "Needs_Fear" }
function N.on(kind)
    local option = N.options[kind]
    return option == nil or J.opt(option, true) == true
end

local function dedicatedServer()
    return type(isServer) == "function" and isServer() and not (type(isClient) == "function" and isClient())
end

function N.needs(memory)
    if type(memory) ~= "table" then return nil end
    local value = memory.jimmyNeeds
    if value == nil then
        local relay = J.relayCopy(memory) or nil
        value = relay and relay.jimmyNeeds or nil
    end
    return type(value) == "table" and value or nil
end

-- Someone who isn't one of your residents gets by on their own supplies: their hunger and thirst never act past this
-- (the server keeps them there each game hour; this covers the hour before: a stranger already past it when the update
-- loads, a resident just sent away hungry). Below 95, where it drains health.
N.strangerCap = 90
function N.acting(memory)
    local needs = N.needs(memory)
    if needs == nil then return nil end
    local resident = memory.jimmyResident
    if resident == nil then
        local relay = J.relayCopy(memory) or nil
        resident = relay and relay.jimmyResident or nil
    end
    if type(resident) == "table" then return needs end
    local capped = {}
    for k, v in pairs(needs) do capped[k] = v end
    capped.hunger = math.min(tonumber(capped.hunger) or 0, N.strangerCap)
    capped.thirst = math.min(tonumber(capped.thirst) or 0, N.strangerCap)
    return capped
end

-- A moodle word as shown (translated). Logic keeps the English words; only what's displayed
-- goes through here.
N.wordKeys = {
    ["Starving"] = "IGUI_ALJ_Moodle_Starving",
    ["Very Hungry"] = "IGUI_ALJ_Moodle_VeryHungry",
    ["Hungry"] = "IGUI_ALJ_Moodle_Hungry",
    ["Peckish"] = "IGUI_ALJ_Moodle_Peckish",
    ["Dying of Thirst"] = "IGUI_ALJ_Moodle_DyingofThirst",
    ["Parched"] = "IGUI_ALJ_Moodle_Parched",
    ["Thirsty"] = "IGUI_ALJ_Moodle_Thirsty",
    ["Slightly Thirsty"] = "IGUI_ALJ_Moodle_SlightlyThirsty",
    ["Exhausted"] = "IGUI_ALJ_Moodle_Exhausted",
    ["Tired"] = "IGUI_ALJ_Moodle_Tired",
    ["Drowsy"] = "IGUI_ALJ_Moodle_Drowsy",
    ["Nervous Wreck"] = "IGUI_ALJ_Moodle_NervousWreck",
    ["Stressed"] = "IGUI_ALJ_Moodle_Stressed",
    ["Agitated"] = "IGUI_ALJ_Moodle_Agitated",
    ["Anxious"] = "IGUI_ALJ_Moodle_Anxious",
    ["Very Drunk"] = "IGUI_ALJ_Moodle_VeryDrunk",
    ["Drunk"] = "IGUI_ALJ_Moodle_Drunk",
    ["Tipsy"] = "IGUI_ALJ_Moodle_Tipsy",
    ["Sick"] = "IGUI_ALJ_Moodle_Sick",
    ["Nauseous"] = "IGUI_ALJ_Moodle_Nauseous",
    ["Queasy"] = "IGUI_ALJ_Moodle_Queasy",
    ["Panicked"] = "IGUI_ALJ_Moodle_Panicked",
    ["Scared"] = "IGUI_ALJ_Moodle_Scared",
    ["Depressed"] = "IGUI_ALJ_Moodle_Depressed",
    ["Unhappy"] = "IGUI_ALJ_Moodle_Unhappy",
    ["Sad"] = "IGUI_ALJ_Moodle_Sad",
    ["Noxious Smell"] = "IGUI_ALJ_Moodle_NoxiousSmell",
}
function N.display(word)
    if word == nil then return nil end
    local key = N.wordKeys[word]
    return key and J.t(key) or word
end

-- The word for a need's value, or nil when it isn't worth mentioning.
function N.word(need, value)
    for _, l in ipairs(N.levels[need] or {}) do
        if (tonumber(value) or 0) >= l[1] then return l[2] end
    end
    return nil
end

-- What needs do: aim factor, endurance cap (nil: none), health drain (share of max per game hour).
function N.effects(needs)
    if needs == nil then return 1, nil, 0 end
    local function v(kind) return N.on(kind) and tonumber(needs[kind]) or 0 end
    local h, t, f, s = v("hunger"), v("thirst"), v("fatigue"), v("stress")
    local aim = 1
    if h >= 80 or t >= 80 then aim = aim * 0.9 end
    if f >= 85 then aim = aim * 0.85 end
    if s >= 75 then aim = aim * 0.85 end
    local d, k = v("drunk"), v("sickness")
    if d >= 70 then aim = aim * 0.7 elseif d >= 40 then aim = aim * 0.85 end
    if k >= 70 then aim = aim * 0.8 elseif k >= 40 then aim = aim * 0.9 end
    local cap = f >= 85 and 20 or f >= 70 and 34 or nil
    if k >= 70 and (cap == nil or cap > 34) then cap = 34 end
    local drain = (h >= 95 and 0.02 or 0) + (t >= 95 and 0.03 or 0) + (k >= 90 and 0.01 or 0)
    return math.max(0.5, aim), cap, drain
end

-- The needs costing them health right now, worst first ("thirst", "hunger", "sickness"; the same order as N.causeOf), on
-- the needs as they act (N.acting: a stranger's are capped below the drain). Empty when none does, or with effects off.
function N.drainCauses(needs)
    local out = {}
    if type(needs) ~= "table" or J.opt("Needs_Effects", true) ~= true then return out end
    local function v(kind) return N.on(kind) and tonumber(needs[kind]) or 0 end
    if v("thirst") >= 95 then out[#out + 1] = "thirst" end
    if v("hunger") >= 95 then out[#out + 1] = "hunger" end
    if v("sickness") >= 90 then out[#out + 1] = "sickness" end
    return out
end

-- Medical Check's lines above the wounds (J.healthNotes): health lost with no wound to show for it is named, so a
-- crew that weakens together overnight reads as starving or thirsty, not as a mystery.
N.noteKeys = { thirst = "IGUI_ALJ_Medical_Drain_Thirst", hunger = "IGUI_ALJ_Medical_Drain_Hunger", sickness = "IGUI_ALJ_Medical_Drain_Sickness" }
function N.healthNotes(record)
    if not enabled() then return {} end
    local out = {}
    for _, cause in ipairs(N.drainCauses(N.acting(record and record.memory))) do
        out[#out + 1] = { key = N.noteKeys[cause], color = { 0.95, 0.45, 0.35 } }
    end
    return out
end
J.healthNotes = J.healthNotes or {}
table.insert(J.healthNotes, N.healthNotes)

local function shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

-- What killed them, told to the server before the kill (Services/Deaths.lua): A-Life would name it "zombie". Only a
-- need that's switched on drains (N.effects): one switched off keeps its old value, which isn't the cause.
function N.causeOf(needs)
    local function v(kind) return N.on(kind) and type(needs) == "table" and tonumber(needs[kind]) or 0 end
    if v("thirst") >= 95 then return "thirst" end
    if v("hunger") >= 95 then return "hunger" end
    return "sickness"
end

local function sendCause(uid, cause)
    local args = { uid = uid, cause = cause }
    if J.isMultiplayerClient() then
        local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
        if player ~= nil and type(sendClientCommand) == "function" then sendClientCommand(player, J.MODULE, "npcDeathCause", args) end
    elseif J.commands.npcDeathCause then
        J.commands.npcDeathCause(nil, args)
    end
end

-- One NPC this machine runs.
function N.apply(uid, record, shell, hours)
    local okData, data = J.call(shell, "getModData")
    if not okData or type(data) ~= "table" then return end
    local aim, cap, drain = N.effects(N.acting(record.memory))
    local effects = J.opt("Needs_Effects", true) == true
    J.AimFactors.set(data, "needs", effects and aim or 1)
    if effects and cap ~= nil and (tonumber(data.ProjectALifeEndurance) or 100) > cap then data.ProjectALifeEndurance = cap end
    local last = N.lastSync[uid]
    if not effects or drain <= 0 or last == nil or hours <= last then return end
    local sim = ProjectALife and ProjectALife.ShellSimulation
    local _, health = J.call(shell, "getHealth")
    health = tonumber(health)
    if sim == nil or health == nil or health <= 0 then return end
    local maximum = type(sim.maximumFor) == "function" and tonumber(sim.maximumFor(shell)) or 50
    local after = health - maximum * drain * (hours - last)
    N.metrics.starving = N.metrics.starving + 1
    if after <= 0.01 then
        local cause = N.causeOf(N.acting(record.memory))
        pcall(sendCause, uid, cause)
        pcall(sim.setHealth, shell, 0)
        pcall(function() shell:Kill(shell) end)
        J.log("needs: " .. tostring(uid) .. " died (" .. cause .. ")")
    else
        pcall(sim.setHealth, shell, after)
    end
end

-- Bodies on and around the NPC's square (same floor).
function N.bodiesNear(shell)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    local _, z = J.call(shell, "getZ")
    local okCell, cell = pcall(getCell)
    if not tonumber(x) or not okCell or cell == nil then return 0 end
    local n = 0
    for dx = -N.scan.radius, N.scan.radius do
        for dy = -N.scan.radius, N.scan.radius do
            local _, sq = J.call(cell, "getGridSquare", math.floor(x) + dx, math.floor(y) + dy, math.floor(tonumber(z) or 0))
            local _, bodies = J.call(sq, "getDeadBodys")
            local _, size = J.call(bodies, "size")
            n = n + (tonumber(size) or 0)
        end
    end
    return n
end

local function report(uid, bodies)
    local args = { uid = uid, bodies = bodies }
    if J.isMultiplayerClient() then
        local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
        if player ~= nil and type(sendClientCommand) == "function" then sendClientCommand(player, J.MODULE, "npcExposure", args) end
    elseif J.commands.npcExposure then
        J.commands.npcExposure(nil, args)
    end
end

-- Every scan.everyMs per NPC: enough bodies around to smell? Report it (corpse sickness builds on the server).
function N.exposure(uid, shell, now)
    if not N.on("sickness") or now < (N.scan.next[uid] or 0) then return false end
    N.scan.next[uid] = now + N.scan.everyMs
    local bodies = N.bodiesNear(shell)
    if bodies < N.scan.smellBodies then return false end
    report(uid, bodies)
    return true
end

-- ---------------------------------------------------------------- saying how they feel
-- Now and then (every voice.minMs-maxMs per NPC) an NPC this machine runs says a line for their
-- most pressing moodle - only with a player within earshot, never mid-fight or while held up.
-- Lines: IGUI_ALJ_MoodleLine_<Kind>_1..n. Sandbox Needs_Lines.
N.voice = { earshot = 15, minMs = 180000, maxMs = 420000, firstMinMs = 30000, firstMaxMs = 120000, next = {} }

local function roll(a, b)
    local ok, v = pcall(ZombRand, math.max(1, b - a + 1))
    return a + (ok and tonumber(v) or math.random(0, b - a))
end

-- The most pressing thing to say: line kind (and an argument), or nil.
function N.lineFor(record, hours)
    local memory = type(record) == "table" and record.memory or nil
    local needs = N.needs(memory) or {}
    local function v(kind) return N.on(kind) and tonumber(needs[kind]) or 0 end
    local inf = J.infectionOf(memory)   -- (ours, or A-Life 1.4's own turn time)
    if type(inf) == "table" and J.opt("ZombieBites_Stages", true) == true then
        local at, turn = tonumber(inf.atHours) or 0, tonumber(inf.turnAtHours) or 0
        local p = turn > at and ((hours or J.worldHours()) - at) / (turn - at) or 1
        if p >= 0.6 then return "Delirious" elseif p >= 0.3 then return "Feverish" end
    end
    if v("sickness") >= 75 then return "Sick" end
    if v("hunger") >= 95 then return "Starving" end
    if v("thirst") >= 95 then return "Parched" end
    local body = type(memory) == "table" and (memory.jimmyBody or (J.relayCopy(memory) ~= nil and J.relayCopy(memory).jimmyBody)) or nil
    local pain = 0
    for _, i in ipairs(type(body) == "table" and type(body.injuries) == "table" and body.injuries or {}) do
        if not i.bandaged and not i.splinted then pain = pain + (tonumber(i.severity) or 0) end
    end
    if pain >= 60 then return "Pain" end
    if v("fatigue") >= 85 then return "Exhausted" end
    local grief = type(memory) == "table" and memory.jimmyGrief or nil
    if N.sadness(grief, hours) then return "Grief", grief.name end
    if v("stress") >= 75 then return "Stressed" end
    if v("drunk") >= 40 then return "Drunk" end
    if v("sickness") >= 40 then return "Queasy" end
    if v("hunger") >= 60 then return "Hungry" end
    if v("thirst") >= 60 then return "Thirsty" end
    if v("fatigue") >= 70 then return "Tired" end
    if v("stress") >= 50 then return "Anxious" end
    return nil
end

local function playerNear(shell, radius)
    local _, x = J.call(shell, "getX")
    local _, y = J.call(shell, "getY")
    if not tonumber(x) then return false end
    for i = 0, 3 do
        local p = type(getSpecificPlayer) == "function" and getSpecificPlayer(i) or nil
        local _, px = J.call(p, "getX")
        local _, py = J.call(p, "getY")
        if tonumber(px) and (px - x) ^ 2 + (py - y) ^ 2 <= radius * radius then return true end
    end
    return false
end

function N.speak(uid, record, shell, now, hours)
    if J.opt("Needs_Lines", true) ~= true then return false end
    local due = N.voice.next[uid]
    if due == nil then N.voice.next[uid] = now + roll(N.voice.firstMinMs, N.voice.firstMaxMs) return false end
    if now < due then return false end
    N.voice.next[uid] = now + roll(N.voice.minMs, N.voice.maxMs)
    local memory = type(record.memory) == "table" and record.memory or {}
    if type(memory.jimmySurrender) == "table" then return false end
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and decisions.states[uid] or nil
    if type(state) == "table" and state.kind == "combat" then return false end
    if not playerNear(shell, N.voice.earshot) then return false end
    local kind, arg = N.lineFor(record, hours)
    if kind == nil then return false end
    local lines = J.lines("IGUI_ALJ_MoodleLine_" .. kind)
    if #lines == 0 then return false end
    local text = lines[roll(1, #lines)]
    if arg ~= nil then text = (string.gsub(text, "%%1", tostring(arg))) end
    local speech = ProjectALife and ProjectALife.Speech
    if speech == nil or type(speech.say) ~= "function" then return false end
    pcall(speech.say, shell, text, { earshot = N.voice.earshot })
    return kind
end

function N.sync(hours, now)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil then return end
    hours, now = hours or J.worldHours(), now or J.nowMs()
    local live = {}
    for _, uid in ipairs(J.aiUids()) do
        live[uid] = true
        local record = actors.read(uid)
        local shell = record and shellOf(uid)
        if shell ~= nil then
            pcall(N.apply, uid, record, shell, hours)
            pcall(N.exposure, uid, shell, now)
            pcall(N.speak, uid, record, shell, now, hours)
        end
        N.lastSync[uid] = hours
    end
    for uid in pairs(N.lastSync) do if not live[uid] then N.lastSync[uid], N.scan.next[uid], N.voice.next[uid] = nil, nil, nil end end
end

-- Switched off: take our aim factor back off every NPC this machine runs.
function N.clear()
    for _, uid in ipairs(J.aiUids()) do
        local _, data = J.call(shellOf(uid), "getModData")
        if type(data) == "table" then J.AimFactors.set(data, "needs", 1) end
    end
    N.lastSync = {}
end

local function relayed(memory, key)
    if type(memory) ~= "table" then return nil end
    if memory[key] ~= nil then return memory[key] end
    local relay = J.relayCopy(memory) or nil
    return relay and relay[key] or nil
end

-- A-Life's own fear and panic (timers on the shell, where it runs): "Panicked" | "Scared" | nil.
function N.fear(shell, now)
    if not N.on("fear") then return nil end
    local _, data = J.call(shell, "getModData")
    if type(data) ~= "table" then return nil end
    now = now or J.nowMs()
    if (tonumber(data.ProjectALifePanicUntilMs) or 0) > now then return "Panicked" end
    if (tonumber(data.ProjectALifeFearUntilMs) or 0) > now or (tonumber(data.ProjectALifePinnedUntilMs) or 0) > now then return "Scared" end
    return nil
end

-- Grief (Residents' three days of mourning) as vanilla's unhappiness moodle, fading:
-- Depressed, then Unhappy, then Sad. nil when not grieving (or switched off).
function N.sadness(grief, hours)
    if not N.on("grief") or type(grief) ~= "table" then return nil end
    local left = (tonumber(grief.untilHours) or 0) - (hours or J.worldHours())
    if left <= 0 then return nil end
    if left > 48 then return "Depressed" end
    if left > 24 then return "Unhappy" end
    return "Sad"
end

-- Moodles: { icon, name, bad }.
function N.moodles(record, shell)
    if not enabled() then return {} end
    local memory = record and record.memory
    local needs = N.needs(memory) or {}
    local out = {}
    local fear = N.fear(shell)
    if fear then out[#out + 1] = { icon = fear == "Panicked" and "Mood_Panicked" or "Mood_Scared", name = N.display(fear), bad = true } end
    for _, need in ipairs(N.moodleOrder) do
        local word = N.on(need) and N.word(need, needs[need]) or nil
        if word then
            local icon = N.icons[need]
            if need == "fatigue" and word == "Exhausted" then icon = "Mood_Exhausted" end
            if need == "sickness" and word == "Sick" then icon = "Mood_Ill" end
            out[#out + 1] = { icon = icon, name = N.display(word), bad = true }
        end
    end
    if N.on("sickness") and (tonumber(needs.smellUntilHours) or 0) > J.worldHours() then
        out[#out + 1] = { icon = "Mood_NoxiousSmell", name = N.display("Noxious Smell"), bad = true }
    end
    local sad = N.sadness(relayed(memory, "jimmyGrief"))
    if sad then out[#out + 1] = { icon = "Mood_Sad", name = N.display(sad), bad = true } end
    return out
end
J.moodleProviders = J.moodleProviders or {}
table.insert(J.moodleProviders, N.moodles)

-- Hover tag: only what's pressing.
N.pressing = { hunger = 60, thirst = 60, fatigue = 70, stress = 75, drunk = 40, sickness = 50 }
N.tagColor = { 0.95, 0.75, 0.4 }   -- (one table: the tag rebuilds its lines twice a second)
function N.tagLine(record)
    local needs = enabled() and N.needs(record and record.memory) or nil
    if needs == nil then return nil end
    local words = {}
    for _, need in ipairs(N.moodleOrder) do
        if N.on(need) and (tonumber(needs[need]) or 0) >= N.pressing[need] then
            words[#words + 1] = N.display(N.word(need, needs[need]))
        end
    end
    if #words == 0 then return nil end
    return { text = table.concat(words, ", "), color = N.tagColor }
end
J.tagLines = J.tagLines or {}
table.insert(J.tagLines, N.tagLine)

J.feature{ id = "needs", option = "Needs_Enabled", default = true }

N.nextSyncMs = 0
if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function()
        if dedicatedServer() then return end
        local now = J.nowMs()
        if now < N.nextSyncMs then return end
        N.nextSyncMs = now + 1000
        if enabled() then N.wasOn = true pcall(N.sync, nil, now) elseif N.wasOn then N.wasOn = nil pcall(N.clear) end
    end)
end

return N
