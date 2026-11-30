-- Injuries: NPCs get wounds on body parts, like players (docs/npc-health-design.md, phase 1).
--   memory.jimmyBody = { injuries = { { id, part, kind, severity, atHours, bandaged,
--     splinted, progress } }, nextId }   (server-owned: Server.lua; relayed to clients)
--   Hits: A-Life's Health.onDamage (every weapon, NPC and vehicle hit) and zombie bites
--     (HordeRelations.applyBiteDamage) are reported ("npcInjured") by the machine that saw them.
--   A-Life's own bandaging (Health.heal) reports "npcTreated": bleeding wounds get bandaged.
--   Effects, on the machine running the NPC (each second): a bad leg limps (A-Life's own
--     ProjectALifeWoundLeg), hurt arms aim worse (A-Life's per-NPC aim percent), open wounds
--     bleed health away, and with nothing bleeding health slowly comes back.
--   Residents fighting zombies dress a wound or break off mid-fight (Inj.fight, a wrap of Survival.evaluate).
--   Hover tag: the worst wounds.
--   A-Life has wounds of its own (Health's injury list, ALifeWounds: bleeding, regeneration, limp, arm aim, bandaging
--   and its treat menu): while they run our wound core stands down (Inj.core) - no wounds recorded, no bleeding, regeneration, limp,
--   aim or bleed-out kill, no dressing and tending modules - and what we had written is cleared once
--   (Inj.clearStale; memory.jimmyBody on the server). Kept, as they don't double anything: more dressings in NPC kits,
--   a burn death's cause, residents breaking off from zombies when badly hurt. Medical Check, lodged bullets,
--   disinfecting, stitching, wound infection and the off-screen medic sit on A-Life's own injury list there
--   (Wounds14.lua). A world with A-Life's Combat_Wounds off has no wounds of its own (Health.enabled false), so ours run
--   there (J.alifeWoundsOn).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/AimFactors"
local J = ProjectALifeJimmy

local Inj = { maxInjuries = 8, sentAt = {}, lastSync = {}, metrics = { reported = 0, bled = 0, bledOut = 0, regen = 0 } }
J.Injuries = Inj

-- Per kind: does it bleed, how fast (share of max health per second at severity 100),
-- how long until it clots on its own (game hours; nil: never), how long to heal (game hours at
-- severity 50, bandaged), label.
Inj.kinds = {
    scratch = { bleed = 0.0006, clot = 0.25, heal = 48, label = "scratch" },
    laceration = { bleed = 0.0018, clot = 1.0, heal = 120, label = "laceration" },
    deep = { bleed = 0.0035, heal = 216, label = "deep wound" },
    bite = { bleed = 0.0025, clot = 1.5, heal = 168, label = "bite" },
    bullet = { bleed = 0.0040, heal = 240, label = "bullet wound" },
    bruise = { heal = 72, label = "bruise" },
    fracture = { heal = 960, label = "fracture" },
    burn = { heal = 240, label = "burn", pain = 1.5 },
}
Inj.parts = { head = "head", torso = "torso", arm_l = "left arm", arm_r = "right arm", leg_l = "left leg", leg_r = "right leg" }

-- Translated words; the English in the tables above stays as the fallback and for logs.
Inj.kindKeys = { scratch = "IGUI_ALJ_Injury_Kind_Scratch", laceration = "IGUI_ALJ_Injury_Kind_Laceration",
    deep = "IGUI_ALJ_Injury_Kind_Deep", bite = "IGUI_ALJ_Injury_Kind_Bite", bullet = "IGUI_ALJ_Injury_Kind_Bullet",
    bruise = "IGUI_ALJ_Injury_Kind_Bruise", fracture = "IGUI_ALJ_Injury_Kind_Fracture", burn = "IGUI_ALJ_Injury_Kind_Burn" }
Inj.partKeys = { head = "IGUI_ALJ_Injury_Part_head", torso = "IGUI_ALJ_Injury_Part_torso", arm_l = "IGUI_ALJ_Injury_Part_arm_l",
    arm_r = "IGUI_ALJ_Injury_Part_arm_r", leg_l = "IGUI_ALJ_Injury_Part_leg_l", leg_r = "IGUI_ALJ_Injury_Part_leg_r" }
Inj.treatKeys = { removeBullet = { "IGUI_ALJ_Treat_RemoveBullet", "IGUI_ALJ_Treat_RemoveBullet_Missing" },
    disinfect = { "IGUI_ALJ_Treat_Disinfect", "IGUI_ALJ_Treat_Disinfect_Missing" },
    bandage = { "IGUI_ALJ_Treat_Bandage", "IGUI_ALJ_Treat_Bandage_Missing" },
    stitch = { "IGUI_ALJ_Treat_Stitch", "IGUI_ALJ_Treat_Stitch_Missing" },
    splint = { "IGUI_ALJ_Treat_Splint", "IGUI_ALJ_Treat_Splint_Missing" } }
function Inj.kindLabel(kind)
    local k = Inj.kinds[kind]
    local key = Inj.kindKeys[kind]
    return key and J.t(key) or (k and k.label) or tostring(kind)
end
function Inj.partLabel(part)
    local key = Inj.partKeys[part]
    return key and J.t(key) or Inj.parts[part] or tostring(part)
end
function Inj.treatLabel(id)
    local t, keys = Inj.treatments[id], Inj.treatKeys[id]
    return keys and J.t(keys[1]) or (t and t.label) or tostring(id)
end
function Inj.treatMissing(id)
    local t, keys = Inj.treatments[id], Inj.treatKeys[id]
    return keys and J.t(keys[2]) or (t and t.missing) or nil
end

local function enabled() return J.enabled("injuries") end
-- Our own wounds: on, and A-Life's own not running (J.alifeWoundsOn; its Combat_Wounds off: ours).
function Inj.core() return enabled() and not J.alifeWoundsOn() end
local core = Inj.core

local function dedicatedServer()
    return type(isServer) == "function" and isServer() and not (type(isClient) == "function" and isClient())
end

function Inj.field(memory, key)
    if type(memory) ~= "table" then return nil end
    if memory[key] ~= nil then return memory[key] end
    local relay = J.relayCopy(memory) or nil
    return relay and relay[key] or nil
end

function Inj.body(memory)
    local body = Inj.field(memory, "jimmyBody")
    return type(body) == "table" and type(body.injuries) == "table" and body or nil
end

-- 1-100 (tests pin it with Inj.testRolls).
function Inj.roll100()
    if type(Inj.testRolls) == "table" and #Inj.testRolls > 0 then return table.remove(Inj.testRolls, 1) end
    local ok, v = pcall(ZombRand, 100)
    return (ok and tonumber(v) or math.random(0, 99)) + 1
end

local function pick(weights)
    local r, total = Inj.roll100(), 0
    for _, w in ipairs(weights) do total = total + w[2] end
    local at = r * total / 100
    for _, w in ipairs(weights) do
        at = at - w[2]
        if at <= 0 then return w[1] end
    end
    return weights[#weights][1]
end

local function side() return Inj.roll100() <= 50 and "_l" or "_r" end

-- What hit them: "firearm" | "blade" | "blunt" | "fists", from the attacker's hand.
function Inj.weaponCause(attacker)
    local ok, item = J.call(attacker, "getPrimaryHandItem")
    if not ok or item == nil then return "fists" end
    local _, fullType = J.call(item, "getFullType")
    if fullType == "Base.BareHands" then return "fists" end
    local _, ranged = J.call(item, "isRanged")
    if ranged == true then return "firearm" end
    local _, categories = J.call(item, "getCategories")
    local text = tostring(categories or "")
    if string.find(text, "Blade", 1, true) or string.find(text, "Axe", 1, true) or string.find(text, "Spear", 1, true) then return "blade" end
    if string.find(text, "Blunt", 1, true) then return "blunt" end
    return categories ~= nil and "blunt" or "fists"
end

-- Body part from A-Life's zone ("head" / "torso" / "body" / "limb"); leg is true when A-Life
-- has just marked a leg wound.
function Inj.partFor(zone, leg)
    if zone == "head" then return "head" end
    if zone == "limb" then
        if leg == true or Inj.roll100() <= 50 then return "leg" .. side() end
        return "arm" .. side()
    end
    return "torso"
end

-- The injury a cause leaves on a part: kind, severity.
function Inj.classify(cause, part)
    local limb = string.sub(part, 1, 3) == "arm" or string.sub(part, 1, 3) == "leg"
    local kind, low, high
    if cause == "firearm" then
        kind, low, high = "bullet", 45, 85
    elseif cause == "blade" then
        kind = pick({ { "laceration", 70 }, { "deep", 30 } })
        low, high = kind == "deep" and 45 or 25, kind == "deep" and 75 or 55
    elseif cause == "zombie" then
        kind = pick({ { "scratch", 55 }, { "laceration", 30 }, { "bite", 15 } })
        low, high = kind == "scratch" and 10 or 30, kind == "scratch" and 30 or 60
    elseif cause == "vehicle" then
        kind = limb and pick({ { "fracture", 40 }, { "bruise", 60 } }) or "bruise"
        low, high = 40, 80
    else   -- blunt, fists
        kind = (limb and cause == "blunt") and pick({ { "bruise", 75 }, { "fracture", 25 } }) or "bruise"
        low, high = cause == "fists" and 10 or 25, cause == "fists" and 30 or 60
    end
    local severity = low + math.floor((high - low) * (Inj.roll100() - 1) / 99)
    return kind, severity
end

-- Is this injury bleeding now (at game hour hours)?
function Inj.bleeding(injury, hours)
    local kind = Inj.kinds[injury.kind]
    if kind == nil or kind.bleed == nil or injury.bandaged or injury.stitched then return false end
    if kind.clot ~= nil and (hours or J.worldHours()) >= (tonumber(injury.atHours) or 0) + kind.clot then return false end
    return true
end

-- Pain 0-100: unbandaged wounds hurt more.
function Inj.pain(body)
    local total = 0
    for _, i in ipairs(body and body.injuries or {}) do
        local share = (i.bandaged or i.splinted) and 0.4 or 1
        if i.lodged or i.infected then share = share + 0.5 end
        share = share * ((Inj.kinds[i.kind] and Inj.kinds[i.kind].pain) or 1)
        total = total + (tonumber(i.severity) or 0) * share * (1 - (tonumber(i.progress) or 0))
    end
    return math.min(100, math.floor(total / 2))
end

-- Real seconds a game minute lasts (the world's day length: real minutes a game day); 2.5 at the hour-long day the
-- bleed rates were tuned at.
Inj.tunedMinuteSeconds = 2.5
function Inj.minuteSeconds()
    if type(getGameTime) ~= "function" then return Inj.tunedMinuteSeconds end
    local ok, gt = pcall(getGameTime)
    local okM, minutes = J.call(ok and gt or nil, "getMinutesPerDay")
    minutes = okM and tonumber(minutes) or nil
    if minutes == nil or minutes <= 0 then return Inj.tunedMinuteSeconds end
    return minutes * 60 / 1440
end

-- Bleeding is charged per real second but a wound clots in game hours: on a longer day a clotting wound bled for more
-- real seconds (1.48 times as much at 3.7 s a minute). Its rate is scaled so it loses what it was tuned to lose.
-- Never charged over game time: a sleep or a fast-forward would take hours of bleeding at once.
function Inj.clotScale() return math.min(1, Inj.tunedMinuteSeconds / Inj.minuteSeconds()) end

-- What the wounds do: limp (bool), aim multiplier (0.4-1), bleed rate (share of max health a second).
function Inj.effects(body, hours)
    local limp, arms, bleed = false, 1, 0
    local rate = (tonumber(J.opt("Injuries_BleedRate", 100)) or 100) / 100
    local clot
    for _, i in ipairs(body and body.injuries or {}) do
        local sev = tonumber(i.severity) or 0
        local leg, arm = string.sub(i.part or "", 1, 3) == "leg", string.sub(i.part or "", 1, 3) == "arm"
        if leg and ((i.kind == "fracture" and not i.splinted) or (sev >= 40 and not i.bandaged and not i.stitched and i.kind ~= "bruise" and i.kind ~= "fracture")) then limp = true end
        if arm and i.kind ~= "bruise" and i.kind ~= "scratch" then arms = arms - ((i.kind == "fracture" and not i.splinted) and 0.4 or 0.15) end
        if Inj.bleeding(i, hours) then
            local kind = Inj.kinds[i.kind]
            local scale = 1
            if kind.clot ~= nil then
                clot = clot or Inj.clotScale()
                scale = clot
            end
            bleed = bleed + kind.bleed * sev / 100 * rate * scale
        end
    end
    return limp, math.max(0.4, arms), bleed
end

-- Treatments players can give (Treat.lua menu, Server.lua applies them). kits: any one set of
-- item types will do; keep: types that aren't used up (the needle). A treatment is offered for
-- a wound while needs(injury) is true.
Inj.openKinds = { scratch = true, laceration = true, deep = true, bite = true, bullet = true, burn = true }
Inj.treatments = {
    removeBullet = { label = "Remove Bullet", ticks = 200, sets = { lodged = false, bandaged = false },
        needs = function(i) return i.lodged == true end,
        kits = { { "Base.Tweezers" }, { "Base.SutureNeedleHolder" } }, keep = { ["Base.Tweezers"] = true, ["Base.SutureNeedleHolder"] = true },
        missing = "tweezers or a suture needle holder" },
    disinfect = { label = "Disinfect", ticks = 100, sets = { disinfected = true, infected = false },
        needs = function(i) return Inj.openKinds[i.kind] == true and not i.disinfected end,
        kits = { { "Base.Disinfectant" }, { "Base.AlcoholWipes" } },
        missing = "disinfectant or alcohol wipes" },
    bandage = { label = "Bandage", ticks = 120, field = "bandaged",
        kitSets = { ["Base.AlcoholBandage"] = { disinfected = true, infected = false }, ["Base.AlcoholRippedSheets"] = { disinfected = true, infected = false } },
        needs = function(i) local k = Inj.kinds[i.kind] return k ~= nil and (k.bleed ~= nil or i.kind == "burn") and not i.bandaged and not i.stitched end,
        kits = { { "Base.Bandage" }, { "Base.AlcoholBandage" }, { "Base.RippedSheets" }, { "Base.AlcoholRippedSheets" } },
        missing = "a bandage or ripped sheets" },
    stitch = { label = "Stitch", ticks = 220, field = "stitched",
        needs = function(i) return i.kind == "deep" and not i.stitched end,
        kits = { { "Base.SutureNeedle" }, { "Base.Needle", "Base.Thread" } }, keep = { ["Base.Needle"] = true },
        missing = "a suture needle, or a needle and thread" },
    splint = { label = "Splint", ticks = 180, field = "splinted",
        needs = function(i) return i.kind == "fracture" and not i.splinted end,
        kits = { { "Base.Splint" }, { "Base.Plank", "Base.RippedSheets" } },
        missing = "a splint, or a plank and ripped sheets" },
}
Inj.treatmentOrder = { "removeBullet", "disinfect", "bandage", "stitch", "splint" }

-- What a treatment (with this kit) writes onto the wound.
function Inj.treatmentSets(id, kit)
    local t = Inj.treatments[id]
    if t == nil then return {} end
    local out = {}
    for k, v in pairs(t.sets or {}) do out[k] = v end
    if t.field then out[t.field] = true end
    for k, v in pairs(t.kitSets and kit and t.kitSets[kit[1]] or {}) do out[k] = v end
    return out
end

-- The first kit (list of item types) this inventory holds for a treatment, or nil.
function Inj.kitIn(inventory, treatment)
    local t = Inj.treatments[treatment]
    for _, kit in ipairs(t and t.kits or {}) do
        local all = true
        for _, itemType in ipairs(kit) do
            local _, item = J.call(inventory, "getFirstTypeRecurse", itemType)
            if item == nil then all = false break end
        end
        if all then return kit end
    end
    return nil
end

-- A worded wound: "bullet wound (left leg), bleeding".
function Inj.describe(injury, hours)
    local kind = Inj.kinds[injury.kind]
    local text = J.t("IGUI_ALJ_Injury_Wound", kind and Inj.kindLabel(injury.kind) or tostring(injury.kind), Inj.partLabel(injury.part))
    if Inj.bleeding(injury, hours) then text = text .. J.t("IGUI_ALJ_Injury_AndBleeding")
    elseif injury.stitched then text = text .. J.t("IGUI_ALJ_Injury_AndStitched")
    elseif injury.bandaged then text = text .. J.t("IGUI_ALJ_Injury_AndBandaged") end
    if injury.splinted then text = text .. J.t("IGUI_ALJ_Injury_AndSplinted") end
    if injury.lodged then text = text .. J.t("IGUI_ALJ_Injury_AndBulletIn") end
    if injury.infected then text = text .. J.t("IGUI_ALJ_Injury_AndInfected") end
    return text
end

-- A-Life's medical kit list ({ { itemType, count } }), topped up to Injuries_Bandages dressings.
function Inj.topUpKit(kit)
    local want = math.max(0, math.floor(tonumber(J.opt("Injuries_Bandages", 3)) or 3))
    local have = 0
    for _, entry in ipairs(kit) do
        for _, t in ipairs({ "Base.Bandage", "Base.AlcoholBandage", "Base.RippedSheets", "Base.AlcoholRippedSheets" }) do
            if type(entry) == "table" and entry.itemType == t then have = have + (tonumber(entry.count) or 0) end
        end
    end
    if have < want then kit[#kit + 1] = { itemType = "Base.Bandage", count = want - have } end
    return kit
end

-- ---------------------------------------------------------------- reporting
local function uidOf(shell)
    local ok, data = J.call(shell, "getModData")
    local uid = ok and type(data) == "table" and data.ProjectALifeUID or nil
    return type(uid) == "string" and uid or nil
end

local function send(command, args)
    if J.isMultiplayerClient() then
        local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
        if player ~= nil and type(sendClientCommand) == "function" then sendClientCommand(player, J.MODULE, command, args) end
    elseif J.commands[command] then
        J.commands[command](nil, args)
    end
end

-- Burned to death. A-Life 1.3.14 burns NPCs (Health.burn, ALifeHealth.lua 232-260, which Health.tick calls through the
-- table): its fatal step sets their health to 0 (ShellSimulation.setHealth, through the table) and then kills them in the
-- name of whoever hit them last (Kill(lastAttacker or shell)), so a fire death was mourned as a zombie kill or pinned on
-- the last player who hit them (Grief's grudge). That fatal setHealth, inside burn, sends the cause first, as a
-- bleed-out does before its kill (A-Life names a dead or missing attacker "zombie").
Inj.burning = nil   -- the shell A-Life's burn is working on now
function Inj.burnWrap(original)
    return function(shell, data, now, ...)
        Inj.burning = shell
        local result = original(shell, data, now, ...)
        Inj.burning = nil
        return result
    end
end

function Inj.onSetHealth(shell, value)
    if Inj.burning == nil or shell ~= Inj.burning or (tonumber(value) or 1) > 0 then return false end
    Inj.burning = nil   -- (once)
    local uid = uidOf(shell)
    if uid == nil then return false end
    send("npcDeathCause", { uid = uid, cause = "burned" })
    Inj.metrics.burned = (Inj.metrics.burned or 0) + 1
    local healthSystem = ProjectALife and ProjectALife.Health
    local attacker = healthSystem and type(healthSystem.lastAttacker) == "table" and healthSystem.lastAttacker[shell] or nil
    J.log(string.format("injuries: %s burned to death (A-Life puts it down to: %s)", tostring(uid), Inj.attackerKind(attacker, shell)))
    return true
end

-- Turned by an infection: A-Life's Health.turning kills them the same way, in the name of whoever hit them last, and its
-- fatal setHealth sends the cause first. Reported with this feature off too: the blame hangs on it (Services/NpcHits.lua).
Inj.turning = nil   -- the shell A-Life's turning is working on now
function Inj.turningWrap(original)
    return function(shell, data, ...)
        Inj.turning = shell
        local result = original(shell, data, ...)
        Inj.turning = nil
        return result
    end
end

function Inj.onTurnHealth(shell, value)
    if Inj.turning == nil or shell ~= Inj.turning or (tonumber(value) or 1) > 0 then return false end
    Inj.turning = nil   -- (once)
    local uid = uidOf(shell)
    if uid == nil then return false end
    send("npcDeathCause", { uid = uid, cause = "turned" })
    return true
end

-- A hit on shell: work out the wound and report it.
function Inj.onHit(shell, cause, zone, leg)
    local uid = uidOf(shell)
    if uid == nil then return nil end
    local part = cause == "zombie" and pick({ { "arm" .. side(), 40 }, { "torso", 25 }, { "leg" .. side(), 20 }, { "head", 15 } })
        or Inj.partFor(zone, leg)
    local kind, severity = Inj.classify(cause, part)
    Inj.metrics.reported = Inj.metrics.reported + 1
    send("npcInjured", { uid = uid, part = part, kind = kind, severity = severity, cause = cause })   -- (cause: the wound's source)
    return part, kind, severity
end

-- ---------------------------------------------------------------- effects (machine running the NPC)
local function shellOf(uid)
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[uid] or nil
    return type(binding) == "table" and binding.shell or nil
end

-- Aim: hurt arms (the shared aim-factor service keeps the NPC's own values).
function Inj.applyAim(data, factor) return J.AimFactors.set(data, "injuries", factor) end

local function isNpcShell(object)
    local _, data = J.call(object, "getModData")
    return type(data) == "table" and data.ProjectALifeUID ~= nil
end

-- For the log: every wound, "bite arm_l (zombie) 45 bleeding", "laceration torso (blade) 30 bandaged".
function Inj.woundList(body, hours)
    local out = {}
    for _, i in ipairs(body and body.injuries or {}) do
        local state = Inj.bleeding(i, hours) and " bleeding" or (i.bandaged and " bandaged" or (i.stitched and " stitched" or ""))
        out[#out + 1] = string.format("%s %s (%s) %d%s", tostring(i.kind), tostring(i.part), tostring(i.source or "?"),
            math.floor(tonumber(i.severity) or 0), state)
    end
    return #out > 0 and table.concat(out, ", ") or "none"
end

-- What an attacker was: "player", "npc" (an NPC's shell), "zombie", "vehicle", "none" (nobody, or themselves).
function Inj.attackerKind(attacker, shell)
    if attacker == nil or attacker == shell then return "none" end
    if J.isa(attacker, "IsoPlayer") then return "player" end
    if isNpcShell(attacker) then return "npc" end
    if J.isa(attacker, "IsoZombie") then return "zombie" end
    if J.isa(attacker, "BaseVehicle") then return "vehicle" end
    return "other"
end

-- One NPC: limp, aim, bleeding, regeneration. dt in seconds, hours = game hours now.
function Inj.apply(uid, record, shell, dt, hours)
    local okData, data = J.call(shell, "getModData")
    if not okData or type(data) ~= "table" then return end
    local body = Inj.body(record.memory)
    local effects = J.opt("Injuries_Effects", true) == true
    local limp, aim, bleed = Inj.effects(body, hours)
    -- A-Life only bandages (itself, or its medics) when its own wound count says so: our
    -- bleeding wounds (zombie ones never set it) count too, until they stop.
    if bleed > 0 then
        if (tonumber(data.ProjectALifeWounds) or 0) == 0 then data.ProjectALifeWounds, data.jimmyWounds = 1, true end
    elseif data.jimmyWounds then
        data.jimmyWounds = nil
        if tonumber(data.ProjectALifeWounds) == 1 then data.ProjectALifeWounds = nil end
    end
    if effects and limp then
        data.ProjectALifeWoundLeg, data.jimmyLimp = true, true
    elseif data.jimmyLimp then
        data.jimmyLimp = nil
        if (tonumber(data.ProjectALifeWounds) or 0) == 0 then data.ProjectALifeWoundLeg = nil end
    end
    Inj.applyAim(data, effects and aim or 1)
    local sim = ProjectALife and ProjectALife.ShellSimulation
    local _, health = J.call(shell, "getHealth")
    health = tonumber(health)
    if sim == nil or health == nil or health <= 0 then return end
    local maximum = type(sim.maximumFor) == "function" and tonumber(sim.maximumFor(shell)) or 50
    if bleed > 0 then
        local after = health - maximum * bleed * dt
        Inj.metrics.bled = Inj.metrics.bled + 1
        if after <= 0.01 then
            local healthSystem = ProjectALife.Health
            local attacker = healthSystem and type(healthSystem.lastAttacker) == "table" and healthSystem.lastAttacker[shell] or nil
            -- (before the kill: A-Life names a dead or missing attacker "zombie", so the mourning said zombies)
            pcall(send, "npcDeathCause", { uid = uid, cause = "bled_out" })
            pcall(sim.setHealth, shell, 0)
            pcall(function() shell:Kill(attacker or shell) end)
            Inj.metrics.bledOut = Inj.metrics.bledOut + 1
            J.log(string.format("injuries: %s bled out; wounds: %s; last attacker: %s", tostring(uid), Inj.woundList(body, hours),
                Inj.attackerKind(attacker, shell)))
        else
            pcall(sim.setHealth, shell, after)
        end
    elseif J.opt("Injuries_Regen", true) == true then
        local held = 0
        for _, i in ipairs(body and body.injuries or {}) do held = held + (tonumber(i.severity) or 0) * (1 - (tonumber(i.progress) or 0)) end
        local cap = maximum * math.max(0.3, 1 - held / 300)
        local last = Inj.lastSync[uid]
        local gained = last and math.max(0, hours - last) * maximum / 24 or 0
        if health < cap and gained > 0 then
            pcall(sim.setHealth, shell, math.min(cap, health + gained))
            Inj.metrics.regen = Inj.metrics.regen + 1
        end
    end
end

-- ---------------------------------------------------------------- falls and fire
-- A-Life shields NPCs from fall damage outright (AIFence's fallShield banks their health while the
-- fall animation plays and puts it back). So we watch it too: floors dropped between the start of the
-- fall and landing decide the leg injuries (1: bruise or break, 2: most likely a break, 3+: bad
-- breaks, maybe both legs, and real harm, applied just after A-Life's health restore). On fire
-- (vanilla burning), a burn builds on a random part every couple of seconds. Sandbox
-- Injuries_Falls / Injuries_Burns.
Inj.hazards = { pollMs = 100, landDelayMs = 600, burnEveryMs = 2000, falls = {}, landings = {}, burnAt = {}, nextMs = 0 }

local function report(uid, part, kind, severity, cause)
    Inj.metrics.reported = Inj.metrics.reported + 1
    send("npcInjured", { uid = uid, part = part, kind = kind, severity = severity, cause = cause })
end

local function falling(shell)
    local _, state = J.call(shell, "getActionStateName")
    state = string.lower(tostring(state or ""))
    return state == "falling" or string.sub(state, 1, 8) == "falldown"
end

-- The wounds a fall of `floors` leaves: { { part, kind, severity } }, and the share of max health lost.
function Inj.fallWounds(floors)
    local legs = { "leg_l", "leg_r" }
    local first = legs[(Inj.roll100() % 2) + 1]
    if floors <= 0 then return {}, 0 end
    if floors == 1 then
        if Inj.roll100() <= 40 then return { { first, "fracture", 40 + Inj.roll100() % 21 } }, 0 end
        return { { first, "bruise", 30 + Inj.roll100() % 21 } }, 0
    end
    if floors == 2 then
        if Inj.roll100() <= 70 then return { { first, "fracture", 60 + Inj.roll100() % 21 } }, 0.1 end
        return { { first, "bruise", 60 } }, 0.1
    end
    local out = { { first, "fracture", 85 + Inj.roll100() % 16 } }
    if Inj.roll100() <= 50 then out[#out + 1] = { first == "leg_l" and "leg_r" or "leg_l", "fracture", 70 } end
    return out, math.min(1, 0.3 * (floors - 2))
end

function Inj.watchHazards(now)
    local falls, landings, burnAt = Inj.hazards.falls, Inj.hazards.landings, Inj.hazards.burnAt
    local live = {}
    for _, uid in ipairs(J.aiUids()) do
        live[uid] = true
        local shell = shellOf(uid)
        if shell ~= nil then
            if J.opt("Injuries_Falls", true) == true then
                local _, z = J.call(shell, "getZ")
                z = tonumber(z) or 0
                if falling(shell) then
                    if falls[uid] == nil then falls[uid] = { z = z } end
                elseif falls[uid] ~= nil then
                    local floors = math.floor(falls[uid].z - z + 0.25)
                    falls[uid] = nil
                    if floors >= 1 then landings[uid] = { at = now + Inj.hazards.landDelayMs, floors = floors, shell = shell } end
                end
            end
            if J.opt("Injuries_Burns", true) == true then
                local _, burning = J.call(shell, "isOnFire")
                if burning == true and now >= (burnAt[uid] or 0) then
                    burnAt[uid] = now + Inj.hazards.burnEveryMs
                    local parts = { "head", "torso", "arm_l", "arm_r", "leg_l", "leg_r" }
                    report(uid, parts[(Inj.roll100() % #parts) + 1], "burn", 15 + Inj.roll100() % 11, "fire")
                end
            end
        end
    end
    for uid, l in pairs(landings) do
        if now >= l.at then
            landings[uid] = nil
            if live[uid] then
                local wounds, harm = Inj.fallWounds(l.floors)
                for _, w in ipairs(wounds) do report(uid, w[1], w[2], w[3], "fall") end
                local sim = ProjectALife and ProjectALife.ShellSimulation
                local _, health = J.call(l.shell, "getHealth")
                if harm > 0 and sim and tonumber(health) then
                    local maximum = type(sim.maximumFor) == "function" and tonumber(sim.maximumFor(l.shell)) or 50
                    local after = tonumber(health) - maximum * harm
                    if after <= 0.01 then
                        pcall(sim.setHealth, l.shell, 0)
                        pcall(function() l.shell:Kill(nil) end)
                    else
                        pcall(sim.setHealth, l.shell, after)
                    end
                end
                Inj.metrics.falls = (Inj.metrics.falls or 0) + 1
            end
        end
    end
    for uid in pairs(falls) do if not live[uid] then falls[uid] = nil end end
    for uid in pairs(burnAt) do if not live[uid] then burnAt[uid] = nil end end
end

-- ---------------------------------------------------------------- self-care and calling for help
-- A-Life only dresses wounds when nothing ranks higher, so NPCs under orders (guards, anyone our
-- residents code moves) never did. Here, for every NPC this machine runs that has a bleeding wound
-- and isn't fighting: bandage it with their own kit; without one, call out, and the nearest
-- crewmate or fellow resident with a bandage (a medic first) comes over and does it. A-Life's
-- Health.tick finishes the bandaging (Health.heal), which our hook reports: one wound each time.
Inj.care = { reach = 1.6, helpRadius = 30, callMs = 20000, lonelyCallMs = 45000, tendMs = 30000, bandageMs = 4200, earshot = 20,
    dressings = { "Base.Bandage", "Base.AlcoholBandage", "Base.RippedSheets", "Base.AlcoholRippedSheets" },
    tending = {}, nextCall = {}, pending = {} }

-- The players this machine knows of: online ones (MP), else the local ones.
local function players()
    local out = {}
    local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(online, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, p = J.call(online, "get", i)
        if p ~= nil then out[#out + 1] = p end
    end
    if #out == 0 and type(getSpecificPlayer) == "function" then
        for i = 0, 3 do
            local p = getSpecificPlayer(i)
            if p ~= nil then out[#out + 1] = p end
        end
    end
    return out
end
Inj.players = players

-- Is a player close enough to hear a call (Speech's earshot)?
function Inj.playerInEarshot(x, y)
    for _, p in ipairs(players()) do
        local _, px = J.call(p, "getX")
        local _, py = J.call(p, "getY")
        if tonumber(px) and tonumber(py) and (px - x) ^ 2 + (py - y) ^ 2 <= Inj.care.earshot ^ 2 then return true end
    end
    return false
end

local function inCombat(uid)
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and decisions.states[uid] or nil
    return type(state) == "table" and state.kind == "combat"
end

-- The first dressing in an inventory, or nil.
function Inj.dressingIn(shell)
    local _, inventory = J.call(shell, "getInventory")
    for _, t in ipairs(Inj.care.dressings) do
        local _, item = J.call(inventory, "getFirstTypeRecurse", t)
        if item ~= nil then return item, t end
    end
    return nil
end

-- event: A-Life's speech event the line stands for. Since A-Life 1.4.4 a badly hurt NPC (a fresh hit, health at a
-- quarter, a bleeding bullet or deep wound, a fracture) says only injury events, in A-Life's own words (Speech.say:
-- quietReason "hurt", injuryLine); without one the worst wounded never called for help at all.
local function say(shell, lines, event)
    local speech = ProjectALife and ProjectALife.Speech
    if shell == nil or speech == nil or type(speech.say) ~= "function" then return false end
    local ok, r = pcall(ZombRand, #lines)
    if #lines == 0 then return false end
    return pcall(speech.say, shell, lines[((ok and tonumber(r) or 0) % #lines) + 1], { earshot = 20, event = event })
end
Inj.say = say

-- Start bandaging shell (patient) for durationMs; A-Life's Health.tick finishes it.
function Inj.startBandage(uid, shell, data, now, ownItem)
    local healthSystem = ProjectALife and ProjectALife.Health
    local duration = healthSystem and type(healthSystem.settings) == "table" and tonumber(healthSystem.settings.bandageMs) or Inj.care.bandageMs
    data.ProjectALifeHealToFraction = data.ProjectALifeHealToFraction or 0.65
    data.ProjectALifeHealDoneAtMs = now + duration
    Inj.care.pending[uid] = now + duration + 1500
    if ownItem ~= nil then
        data.ProjectALifeHandsBusyUntilMs = now + duration + 1000
        J.call(shell, "setPrimaryHandItem", ownItem)
        local animations = ProjectALife and ProjectALife.Animations
        if animations and type(animations.apply) == "function" then pcall(animations.apply, shell, "heal_bandage") end
    end
    J.call(shell, "setMoving", false)
end

-- A-Life's wound handling off (Health.enabled false): it never finishes, so we do.
local function finishPending(uid, shell, data, now)
    local due = Inj.care.pending[uid]
    if due == nil or now < due then return end
    Inj.care.pending[uid] = nil
    if data.ProjectALifeHealDoneAtMs ~= nil then
        data.ProjectALifeHealDoneAtMs = nil
        local held = select(2, J.call(shell, "getPrimaryHandItem"))
        local _, heldType = J.call(held, "getFullType")
        for _, t in ipairs(Inj.care.dressings) do
            if heldType == t then
                J.call(shell, "setPrimaryHandItem", nil)
                local _, inventory = J.call(shell, "getInventory")
                J.removeItem(inventory, held)
            end
        end
        local _, d = J.call(shell, "getModData")
        local uidOfShell = type(d) == "table" and d.ProjectALifeUID or uid
        send("npcTreated", { uid = uidOfShell, what = "bandage" })
    end
end

-- Knocked down. A-Life 1.3.14 knocks a badly hurt NPC down for its 10 s bleed-out (Health.onDamage, ALifeHealth.lua
-- 139-150: ProjectALifeDownedUntilMs) and cancels the bandaging under way (it clears HealDoneAtMs, HealToFraction and
-- HandsBusyUntilMs, the fields Inj.startBandage sets). Our pending mark then held off another try for about 5.7 s of
-- those 10 (the dressing no longer finishes, so it no longer ends the bleed-out). Cleared, and a helper whose dressing
-- was cancelled starts again; the one knocked down calls for help rather than dress it themselves, as A-Life's own
-- healing module waits (ALifeModuleHealing.lua 49). They stay down until the bleed-out ends (AIFence.heldDown) and A-Life
-- runs no decision module of theirs meanwhile (DecisionLoop.update returns while Animations.blocksLocomotion), our
-- dressing module included, so Inj.sync makes that call for them (in MP too, where the hit may be the server's and only
-- the knock-down's timers reach the machine running them: ShellSimulation's mirror leaves a dressing there going).
function Inj.downed(data, now)
    local untilMs = type(data) == "table" and tonumber(data.ProjectALifeDownedUntilMs) or nil
    if untilMs == nil then return false end
    local healthSystem = ProjectALife and ProjectALife.Health
    if healthSystem and type(healthSystem.downedHolds) == "function" then
        local ok, holds = pcall(healthSystem.downedHolds, untilMs, now)
        if ok then return holds == true end
    end
    return (tonumber(now) or 0) < untilMs
end

function Inj.onDowned(shell)
    local uid = uidOf(shell)
    if uid == nil then return false end
    local had = Inj.care.pending[uid] ~= nil or (Inj.fight and Inj.fight.dressing[uid] ~= nil)
    Inj.care.pending[uid] = nil
    if Inj.fight then Inj.fight.dressing[uid] = nil end
    for _, t in pairs(Inj.care.tending) do
        if t.patient == uid and t.doneAt ~= nil then t.doneAt, had = nil, true end   -- (their dressing was cancelled too)
    end
    if had then Inj.metrics.downedRetries = (Inj.metrics.downedRetries or 0) + 1 end
    return had
end

-- Someone to come and bandage patient: { uid, shell } or nil.
function Inj.findHelper(patient, record, px, py, live)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local memory = type(record.memory) == "table" and record.memory or {}
    local base = type(memory.jimmyResident) == "table" and memory.jimmyResident.baseId or nil
    local best, bestScore
    for _, uid in ipairs(live) do
        if uid ~= patient and not Inj.care.tending[uid] and not inCombat(uid) then
            local r = actors and actors.read(uid)
            local m = r and r.lifecycle ~= "dead" and type(r.memory) == "table" and r.memory or nil
            local mate = m and m.jimmyMission == nil and ((memory.groupId ~= nil and m.groupId == memory.groupId)
                or (base ~= nil and type(m.jimmyResident) == "table" and m.jimmyResident.baseId == base))
            local shell = mate and shellOf(uid) or nil
            local _, dead = J.call(shell, "isDead")
            if shell ~= nil and dead ~= true and Inj.dressingIn(shell) ~= nil then
                local _, x = J.call(shell, "getX")
                local _, y = J.call(shell, "getY")
                local d2 = tonumber(x) and (x - px) ^ 2 + (y - py) ^ 2 or math.huge
                if d2 <= Inj.care.helpRadius * Inj.care.helpRadius then
                    local score = d2 - (m.conduct == "medic" and 10000 or 0)
                    if bestScore == nil or score < bestScore then best, bestScore = { uid = uid, shell = shell, record = r }, score end
                end
            end
        end
    end
    return best
end

local function release(helper, now)
    local t = Inj.care.tending[helper]
    Inj.care.tending[helper] = nil
    local shell = t and t.shell
    local _, data = J.call(shell, "getModData")
    if type(data) == "table" then data.jimmyTendingUntilMs = nil end
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local order = decisions and type(decisions.orders) == "table" and decisions.orders[helper] or nil
    if type(order) == "table" and order.jimmyTend then decisions.orders[helper] = nil end
end

-- ---------------------------------------------------------------- as A-Life modules
-- Self-care and tending are A-Life decision modules (ModuleRegistry), so they rank in A-Life's own
-- decision loop: after fighting, before standing orders (priority 10) - a guard on a hold order
-- still dresses a wound, and a helper walks over by A-Life's own movement. Players can switch them
-- in A-Life's module settings too. Without the registry (an older A-Life) the old way runs from sync.
Inj.modules = { dress = "jimmy_dress_wounds", tend = "jimmy_tend_wounded" }

function Inj.modulesActive()
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    return type(registry) == "table" and type(registry.modules) == "table" and registry.modules[Inj.modules.dress] ~= nil
end

local function patientOf(t)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local patient = t and actors and actors.read(t.patient)
    local pShell = t and shellOf(t.patient)
    local _, pdata = J.call(pShell, "getModData")
    local body = patient and Inj.body(patient.memory)
    local stillBleeding = false
    for _, i in ipairs(body and body.injuries or {}) do if Inj.bleeding(i) then stillBleeding = true end end
    return pShell, pdata, stillBleeding
end

-- One helper's step: nil (nothing to do), "walk" (target = the patient), or "bandaging".
function Inj.tendStep(helper, now)
    local t = Inj.care.tending[helper]
    if t == nil then return nil end
    local pShell, pdata, stillBleeding = patientOf(t)
    if pShell == nil or type(pdata) ~= "table" or not stillBleeding or now >= t.untilMs or inCombat(helper) then
        release(helper, now)
        return nil
    end
    if t.doneAt then
        if now >= t.doneAt then release(helper, now) return nil end
        return "bandaging"
    end
    local _, hx = J.call(t.shell, "getX")
    local _, hy = J.call(t.shell, "getY")
    local _, px = J.call(pShell, "getX")
    local _, py = J.call(pShell, "getY")
    if not (tonumber(hx) and tonumber(px)) then release(helper, now) return nil end
    if (hx - px) ^ 2 + (hy - py) ^ 2 > Inj.care.reach * Inj.care.reach then
        local _, pz = J.call(pShell, "getZ")
        return "walk", { x = px, y = py, z = tonumber(pz) or 0 }
    end
    local item = Inj.dressingIn(t.shell)
    if item == nil or pdata.ProjectALifeHealDoneAtMs ~= nil then release(helper, now) return nil end
    local _, container = J.call(item, "getContainer")
    J.removeItem(container, item)
    Inj.startBandage(t.patient, pShell, pdata, now, nil)
    local animations = ProjectALife and ProjectALife.Animations
    if animations and type(animations.apply) == "function" then pcall(animations.apply, t.shell, "heal_bandage") end
    J.call(t.shell, "setMoving", false)
    t.doneAt = now + Inj.care.bandageMs
    Inj.metrics.tended = (Inj.metrics.tended or 0) + 1
    return "bandaging"
end

-- Old way (no module registry): walk them over with a follow order.
function Inj.tend(helper, now)
    local step = Inj.tendStep(helper, now)
    local t = Inj.care.tending[helper]
    if step ~= "walk" or t == nil or t.ordered then return end
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local actors = ProjectALife and ProjectALife.ActorRegistry
    local record = actors and actors.read(helper)
    local pShell = shellOf(t.patient)
    if decisions == nil or type(decisions.setOrder) ~= "function" or record == nil or pShell == nil then return end
    local _, hdata = J.call(t.shell, "getModData")
    if type(hdata) == "table" then hdata.jimmyTendingUntilMs = t.untilMs end
    local ledger = ProjectALife.ActionLedger
    if ledger and type(ledger.cancelActor) == "function" then pcall(ledger.cancelActor, helper, record.generation, "jimmy_tend") end   -- (by uid and generation, as A-Life keys them)
    pcall(decisions.setOrder, helper, record.generation, { kind = "follow", player = pShell,
        untilMs = t.untilMs, source = "player", quiet = true, jimmyTend = true })
    local order = type(decisions.orders) == "table" and decisions.orders[helper] or nil
    -- (setOrder keeps only A-Life's own fields; jimmyExact: walk right up to the patient, not A-Life 1.3.14's follow gap
    -- of 1.8 tiles, past bandaging reach: Core's J.exactFollow)
    if type(order) == "table" then order.jimmyTend, order.jimmyExact = true, true end
    t.ordered = true
end

-- One patient: "bandaging" (their own kit), or nil (called for help, or nothing to do).
function Inj.selfCare(uid, record, shell, now, live)
    local okData, data = J.call(shell, "getModData")
    if not okData or type(data) ~= "table" then return nil end
    local body = Inj.body(record.memory)
    local bleeding = false
    for _, i in ipairs(body and body.injuries or {}) do if Inj.bleeding(i) then bleeding = true end end
    if not bleeding or data.ProjectALifeHealDoneAtMs ~= nil or Inj.care.pending[uid] or inCombat(uid) then return nil end
    for _, t in pairs(Inj.care.tending) do if t.patient == uid then return nil end end   -- help is on the way
    local item = Inj.dressingIn(shell)
    if item ~= nil and not Inj.downed(data, now) then   -- (knocked down: they call for help instead)
        Inj.startBandage(uid, shell, data, now, item)
        Inj.metrics.selfBandaged = (Inj.metrics.selfBandaged or 0) + 1
        return "bandaging"
    end
    if now < (Inj.care.nextCall[uid] or 0) then return nil end
    local _, px = J.call(shell, "getX")
    local _, py = J.call(shell, "getY")
    if not tonumber(px) then return nil end
    local helper = Inj.findHelper(uid, record, px, py, live or J.aiUids())
    if helper == nil then
        -- Nobody who could come: they call only when a player can hear them (you can patch them up). Calling out to
        -- nobody read as a bug ("calling for help but there's no other residents alive").
        Inj.care.nextCall[uid] = now + Inj.care.lonelyCallMs
        if Inj.playerInEarshot(px, py) then say(shell, J.lines("IGUI_ALJ_Injury_Call"), "INJURED") end
        return nil
    end
    say(shell, J.lines("IGUI_ALJ_Injury_Call"), "INJURED")
    Inj.care.nextCall[uid] = now + Inj.care.callMs
    Inj.care.tending[helper.uid] = { patient = uid, shell = helper.shell, untilMs = now + Inj.care.tendMs }
    say(helper.shell, J.lines("IGUI_ALJ_Injury_Answer"))
    return nil
end

local function careOn() return core() and J.opt("Injuries_SelfCare", true) == true end

-- ---------------------------------------------------------------- residents in a fight with zombies
-- A-Life never re-decides during a running fight: its loop only asks Survival.evaluate each tick of it (the
-- decision loop's combat state), so no module of ours (dressing a wound) ran, and melee residents never broke off
-- (flee is off for residents, A-Life's Survival.retreat is false; only a ranged NPC withdraws when hurt). So, in
-- that call, for a resident fighting a zombie:
--   dress: a wound bleeding, health at bandageAt of max or less, a dressing on them, no zombie within clearTiles
--     on their floor and none within watchTiles coming at them, none of those about on a player (within
--     onPlayerTiles, its floor: they don't set aside the zombie eating you), no hostile NPC within hostileTiles (nor
--     one that hit them lately): the fight is dropped (the ledger's action cancelled), every zombie within ignoreTiles is
--     set aside for the dressing plus padMs (A-Life starting a fight cancels a dressing), and they dress it from
--     their own kit (A-Life's Health.tick finishes it, at 65 percent of max). A zombie that comes within dropTiles
--     meanwhile ends the setting aside (A-Life may fight it: its own call).
--   break off: a zombie within retreatTiles and health at retreatAt of max or less: "retreat" (A-Life backs them
--     off 12 tiles and lets them come back), at most once per retreatEveryMs so they don't kite.
-- Zombie fights only: raids, sieges and Defenders fights stay A-Life's (and a bullet wound never clots). Everyone
-- else gets A-Life's answer unchanged. The cheap checks come first: the zombie scan only runs when a dressing or a
-- break-off could follow (A-Life asks every think of a fight).
Inj.fight = { bandageAt = 0.5, retreatAt = 0.35, clearTiles = 4, watchTiles = 8, retreatTiles = 4, retreatEveryMs = 30000,
    padMs = 2000, ignoreTiles = 24, hostileTiles = 20, dropTiles = 2, onPlayerTiles = 2, scanCap = 600, lastRetreat = {}, dressing = {} }

-- Zombies (not NPC shells, not dead) within radius of shell: { { obj, d, x, y, floor, same (their floor) } }, or nil.
-- also: one more to count if the scan (scanCap of the cell's list, in no order) missed it: the zombie they're fighting.
function Inj.zombiesAround(shell, radius, also)
    local _, sx = J.call(shell, "getX")
    local _, sy = J.call(shell, "getY")
    local _, sz = J.call(shell, "getZ")
    if not (tonumber(sx) and tonumber(sy)) then return nil end
    local floor = J.floorOf(sz)
    local okCell, cell = pcall(getCell)
    local _, list = J.call(okCell and cell or nil, "getZombieList")
    local _, size = J.call(list, "size")
    local out, seen = {}, also == nil
    local function add(z)
        if z == nil or z == shell or isNpcShell(z) then return end
        local _, dead = J.call(z, "isDead")
        local _, zx = J.call(z, "getX")
        local _, zy = J.call(z, "getY")
        if dead ~= true and tonumber(zx) and tonumber(zy) then
            local d = math.sqrt((zx - sx) ^ 2 + (zy - sy) ^ 2)
            local _, zz = J.call(z, "getZ")
            if d <= radius then out[#out + 1] = { obj = z, d = d, x = zx, y = zy, floor = J.floorOf(zz), same = J.floorOf(zz) == floor } end
        end
    end
    for i = 0, math.min(tonumber(size) or 0, Inj.fight.scanCap) - 1 do
        local _, z = J.call(list, "get", i)
        if z ~= nil and z == also then seen = true end
        add(z)
    end
    if not seen then add(also) end
    return out
end

-- One of zombies (Inj.zombiesAround) on a player: within onPlayerTiles of one, on their floor.
function Inj.onAPlayer(zombies)
    for _, p in ipairs(players()) do
        local _, px = J.call(p, "getX")
        local _, py = J.call(p, "getY")
        local _, pz = J.call(p, "getZ")
        if tonumber(px) and tonumber(py) then
            local floor = J.floorOf(pz)
            for _, z in ipairs(zombies) do
                if z.floor == floor and (z.x - px) ^ 2 + (z.y - py) ^ 2 <= Inj.fight.onPlayerTiles ^ 2 then return true end
            end
        end
    end
    return false
end

-- Hit lately by anything but a zombie (A-Life's Perception.attackers, held 12 s after a player's hit).
function Inj.hitLately(actor, now)
    local perception = ProjectALife and ProjectALife.Perception
    local held = perception and type(perception.attackers) == "table" and perception.attackers[actor.uid] or nil
    return type(held) == "table" and held.kind ~= "zombie" and (tonumber(now) or 0) < (tonumber(held.untilMs) or 0)
end

-- A hostile NPC about: one A-Life sees within hostileTiles (Perception.nearbyActors), or one that hit them lately.
function Inj.hostileNear(actor, shell, now)
    local perception = ProjectALife and ProjectALife.Perception
    if perception == nil then return false end
    local held = type(perception.attackers) == "table" and perception.attackers[actor.uid] or nil
    if type(held) == "table" and held.kind ~= "zombie" and (tonumber(now) or 0) < (tonumber(held.untilMs) or 0) then return true end
    if type(perception.nearbyActors) ~= "function" then return false end
    local ok, found = pcall(perception.nearbyActors, actor, shell, Inj.fight.hostileTiles)
    return ok and type(found) == "table" and #found > 0
end

local function closing(shell, zombie)
    local perception = ProjectALife and ProjectALife.Perception
    if perception == nil or type(perception.closingSpeed) ~= "function" then return false end
    local ok, speed = pcall(perception.closingSpeed, shell, zombie)
    return ok and (tonumber(speed) or 0) > 0
end

local function bleedingNow(record)
    local body = Inj.body(record.memory)
    for _, i in ipairs(body and body.injuries or {}) do if Inj.bleeding(i) then return true end end
    return false
end

-- A resident's fight with a zombie, each tick A-Life asks (Survival.evaluate answered response, ratio): "retreat"
-- and why to break off, or nil to leave A-Life's answer as it is (after starting a dressing, if one fits).
function Inj.fightCare(actor, shell, threat, now, response, ratio)
    if response ~= "fight" or type(actor) ~= "table" or type(actor.memory) ~= "table"
            or type(actor.memory.jimmyResident) ~= "table" or threat == nil then return nil end
    local decisions = ProjectALife and ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and decisions.states[actor.uid] or nil
    if type(state) ~= "table" or state.kind ~= "combat" or state.threat ~= threat then return nil end
    if (state.threatKind ~= nil and state.threatKind ~= "zombie") or isNpcShell(threat) or J.isa(threat, "IsoPlayer") then return nil end
    ratio = tonumber(ratio)
    local okData, data = J.call(shell, "getModData")
    if ratio == nil or not okData or type(data) ~= "table" then return nil end
    local F, uid = Inj.fight, actor.uid
    if ratio > F.bandageAt and ratio > F.retreatAt then return nil end
    local mayRetreat = ratio <= F.retreatAt and now - (F.lastRetreat[uid] or -math.huge) >= F.retreatEveryMs
    local item = careOn() and ratio <= F.bandageAt and data.ProjectALifeHealDoneAtMs == nil and not Inj.care.pending[uid]
        and bleedingNow(actor) and Inj.dressingIn(shell) or nil
    if item == nil and not mayRetreat then return nil end
    local zombies = Inj.zombiesAround(shell, F.ignoreTiles, threat)
    if zombies == nil then return nil end
    local nearest, coming = math.huge, false
    for _, z in ipairs(zombies) do
        if z.same then
            if z.d < nearest then nearest = z.d end
            if z.d <= F.watchTiles and closing(shell, z.obj) then coming = true end
        end
    end
    if item ~= nil and nearest >= F.clearTiles and not coming and not Inj.onAPlayer(zombies)
            and not Inj.hostileNear(actor, shell, now) then
        local ledger = ProjectALife.ActionLedger
        if ledger and type(ledger.cancelActor) == "function" then pcall(ledger.cancelActor, uid, actor.generation, "jimmy_dress_wounds") end
        local healthSystem = ProjectALife.Health
        local duration = healthSystem and type(healthSystem.settings) == "table" and tonumber(healthSystem.settings.bandageMs) or Inj.care.bandageMs
        local perception = ProjectALife.Perception
        local set = {}
        for _, z in ipairs(zombies) do
            if perception and type(perception.ignore) == "function" then pcall(perception.ignore, uid, z.obj, duration + F.padMs) end
            set[#set + 1] = z.obj
        end
        Inj.startBandage(uid, shell, data, now, item)
        F.dressing[uid] = { untilMs = now + duration + F.padMs }
        Inj.metrics.fightDressed = (Inj.metrics.fightDressed or 0) + 1
        J.log(string.format("injuries: %s dresses a wound mid-fight at %d percent (nearest zombie %.1f tiles, %d set aside)",
            J.nameOf(actor, tostring(uid)), math.floor(ratio * 100), nearest, #set))
        return nil
    end
    if mayRetreat and nearest <= F.retreatTiles and not Inj.hostileNear(actor, shell, now) then
        F.lastRetreat[uid] = now
        Inj.metrics.fightRetreats = (Inj.metrics.fightRetreats or 0) + 1
        J.log(string.format("injuries: %s breaks off from a zombie at %d percent (%.1f tiles)", J.nameOf(actor, tostring(uid)),
            math.floor(ratio * 100), nearest))
        return "retreat", "jimmy_low_health"
    end
    return nil
end

-- A dressing started mid-fight is on: they stand still for it (an idle state for the dressing module; their own
-- routine would walk them off meanwhile), else nil.
function Inj.dressingHold(actor, shell, now)
    local d = type(actor) == "table" and Inj.fight.dressing[actor.uid] or nil
    local _, data = J.call(shell, "getModData")
    if d == nil or now >= d.untilMs or type(data) ~= "table" or data.ProjectALifeHealDoneAtMs == nil then return nil end
    return { kind = "idle", intent = "dress_wounds", cooldownUntilMs = math.min(d.untilMs, (tonumber(data.ProjectALifeHealDoneAtMs) or now) + 250) }
end

-- While a mid-fight dressing is on: a zombie within dropTiles of them ends the setting aside (A-Life's own
-- reaction to it takes over, as it would have).
function Inj.watchDressings(now)
    local perception = ProjectALife and ProjectALife.Perception
    for uid, d in pairs(Inj.fight.dressing) do
        local shell = now < d.untilMs and shellOf(uid) or nil
        local close = false
        for _, z in ipairs(shell and Inj.zombiesAround(shell, Inj.fight.dropTiles) or {}) do if z.same then close = true end end
        if shell == nil or close then
            Inj.fight.dressing[uid] = nil
            if close and perception and type(perception.forgetIgnored) == "function" then
                pcall(perception.forgetIgnored, uid)
                Inj.metrics.fightDressingsDropped = (Inj.metrics.fightDressingsDropped or 0) + 1
            end
        end
    end
end

-- Once, the first time our core runs (A-Life's Health switched off). Health.enabled is set from the sandbox when
-- A-Life's settings apply, which may come after our install, so this waits for the tick.
function Inj.ensureModules()
    if Inj.modulesRegistered then return true end
    local ok, done = pcall(Inj.registerModules)
    if ok and done == true then Inj.modulesRegistered = true end
    return Inj.modulesRegistered == true
end

function Inj.registerModules()
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    if type(registry) ~= "table" or type(registry.register) ~= "function" then return false end
    do
        J.registerModule({ id = Inj.modules.dress, kind = "upkeep", priority = 8, defaultEnabled = true,
            label = J.t("IGUI_ALJ_Module_DressWounds"), summary = J.t("IGUI_ALJ_Module_DressWoundsHelp"),
            evaluate = function(actor, shell, context)
                -- (A-Life 1.5's companions: A-Life sees to their wounds and gives their orders, J.alifeCompanion)
                if not careOn() or type(actor) ~= "table" or J.alifeCompanion(actor.memory) then return nil end
                local now = (context and context.now) or J.nowMs()
                -- (a player or an NPC hit them lately: they fight or flee as A-Life has them, never stop to dress it)
                if Inj.hitLately(actor, now) then Inj.metrics.dressRefusedHit = (Inj.metrics.dressRefusedHit or 0) + 1 return nil end
                local hold = Inj.dressingHold(actor, shell, now)
                if hold ~= nil then
                    if context and type(context.setActivity) == "function" then pcall(context.setActivity, actor, "idle", "dress_wounds") end
                    return hold
                end
                if Inj.selfCare(actor.uid, actor, shell, now) ~= "bandaging" then return nil end
                if context and type(context.setActivity) == "function" then pcall(context.setActivity, actor, "idle", "dress_wounds") end
                return { kind = "idle", intent = "dress_wounds", cooldownUntilMs = now + Inj.care.bandageMs }
            end })
    end
    do
        J.registerModule({ id = Inj.modules.tend, kind = "upkeep", priority = 9, defaultEnabled = true,
            label = J.t("IGUI_ALJ_Module_TendWounded"), summary = J.t("IGUI_ALJ_Module_TendWoundedHelp"),
            evaluate = function(actor, shell, context)
                -- (A-Life 1.5's companions: A-Life sees to their wounds and gives their orders, J.alifeCompanion)
                if not careOn() or type(actor) ~= "table" or J.alifeCompanion(actor.memory) then return nil end
                local now = (context and context.now) or J.nowMs()
                local step, target = Inj.tendStep(actor.uid, now)
                if step == "walk" and context and type(context.startMovement) == "function" then
                    local ok, state = pcall(context.startMovement, actor, shell, target, "tend_wounded", { pace = "run", timeoutMs = 6000 })
                    if ok and state ~= nil then return state end
                    return nil
                elseif step == "bandaging" then
                    if context and type(context.setActivity) == "function" then pcall(context.setActivity, actor, "idle", "tend_wounded") end
                    return { kind = "idle", intent = "tend_wounded", cooldownUntilMs = now + 1000 }
                end
                return nil
            end })
    end
    return true
end

function Inj.sync(dt, hours, now)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil then return end
    hours, now = hours or J.worldHours(), now or J.nowMs()
    local live, list = {}, J.aiUids()
    local care = J.opt("Injuries_SelfCare", true) == true
    local viaModules = Inj.modulesActive()
    if not viaModules then pcall(Inj.registerModules) viaModules = Inj.modulesActive() end
    for _, uid in ipairs(list) do
        live[uid] = true
        local record = actors.read(uid)
        local shell = record and shellOf(uid)
        if shell ~= nil then
            pcall(Inj.apply, uid, record, shell, dt or 1, hours)
            local _, data = J.call(shell, "getModData")
            if type(data) == "table" then pcall(finishPending, uid, shell, data, now) end
            -- (knocked down, A-Life runs none of their modules: their call for help is made from here - Inj.onDowned)
            if care and (not viaModules or (type(data) == "table" and Inj.downed(data, now))) then pcall(Inj.selfCare, uid, record, shell, now, list) end
        end
        Inj.lastSync[uid] = hours
    end
    if not viaModules then for helper in pairs(Inj.care.tending) do pcall(Inj.tend, helper, now) end end
    for uid in pairs(Inj.lastSync) do if not live[uid] then Inj.lastSync[uid], Inj.care.nextCall[uid], Inj.care.pending[uid], Inj.fight.lastRetreat[uid] = nil, nil, nil, nil end end
    for helper in pairs(Inj.care.tending) do if not live[helper] then release(helper, now) end end
end

-- Hover tag: the two worst wounds.
Inj.tagColors = { bleeding = { 0.95, 0.3, 0.3 }, hurt = { 1, 0.7, 0.35 } }
function Inj.tagLine(record)
    if not core() or type(record) ~= "table" then return nil end
    local body = Inj.body(record.memory)
    if body == nil or #body.injuries == 0 then return nil end
    local hours = J.worldHours()
    local sorted = {}
    for _, i in ipairs(body.injuries) do sorted[#sorted + 1] = i end
    table.sort(sorted, function(a, b)
        local ab, bb = Inj.bleeding(a, hours), Inj.bleeding(b, hours)
        if ab ~= bb then return ab end
        return (tonumber(a.severity) or 0) > (tonumber(b.severity) or 0)
    end)
    local words, anyBleeding = {}, false
    for n = 1, math.min(2, #sorted) do words[#words + 1] = Inj.describe(sorted[n], hours) end
    for _, i in ipairs(sorted) do if Inj.bleeding(i, hours) then anyBleeding = true end end
    local more = #sorted > 2 and J.t("IGUI_ALJ_Injury_TagMore", #sorted - 2) or ""
    return { text = J.t("IGUI_ALJ_Injury_Tag", table.concat(words, "; ") .. more), color = anyBleeding and Inj.tagColors.bleeding or Inj.tagColors.hurt }
end
J.tagLines = J.tagLines or {}
table.insert(J.tagLines, Inj.tagLine)

J.feature{
    id = "injuries", option = "Injuries_Enabled", default = true,
    diag = function(delta, side)
        if side ~= "ai" then return nil end
        return { injuries_reported = delta("injuries_reported", Inj.metrics.reported), bled_out = delta("bled_out", Inj.metrics.bledOut),
            fight_dressed = delta("fight_dressed", Inj.metrics.fightDressed or 0), fight_retreats = delta("fight_retreats", Inj.metrics.fightRetreats or 0) }
    end,
    install = function()
        -- Health runs wherever a hit is processed (the server too); HordeRelations is client Lua.
        -- A-Life 1.4 passes forgiven, weapon, blocked after now: a blow armour stopped (blocked) leaves no wound.
        J.wrap("injuries", "ProjectALife.Health", "onDamage", function(original)
            return function(attacker, target, zone, remaining, maximum, now, ...)
                local _, _, blocked = ...
                local okData, data = J.call(target, "getModData")
                local legBefore = okData and type(data) == "table" and data.ProjectALifeWoundLeg == true
                local downedBefore = okData and type(data) == "table" and data.ProjectALifeDownedUntilMs ~= nil
                local result = original(attacker, target, zone, remaining, maximum, now, ...)
                if core() and okData and type(data) == "table" and not downedBefore and data.ProjectALifeDownedUntilMs ~= nil then
                    pcall(Inj.onDowned, target)
                end
                if core() and blocked ~= true and (tonumber(remaining) or 0) > 0 then
                    local legNow = okData and type(data) == "table" and data.ProjectALifeWoundLeg == true
                    local cause = J.isa(attacker, "BaseVehicle") and "vehicle" or Inj.weaponCause(attacker)
                    pcall(Inj.onHit, target, cause, zone, legNow and not legBefore)
                end
                return result
            end
        end)
        -- At least Injuries_Bandages dressings in every NPC's kit (A-Life gives most 1-2).
        J.wrap("injuries", "ProjectALife.ProfileHydrator", "medicalKitFor", function(original)
            return function(...)
                local kit = original(...)
                if enabled() and type(kit) == "table" then pcall(Inj.topUpKit, kit) end
                return kit
            end
        end)
        J.wrap("injuries", "ProjectALife.Health", "heal", function(original)
            return function(shell, data, ...)
                local result = original(shell, data, ...)
                local uid = core() and uidOf(shell) or nil
                if uid ~= nil then pcall(send, "npcTreated", { uid = uid, what = "bandage" }) end
                return result
            end
        end)
        -- Wherever A-Life's decision loop runs (the machine running the NPC): the one call a running fight makes.
        J.wrap("injuries", "ProjectALife.Survival", "evaluate", function(original)
            return function(actor, shell, threat, now, ...)
                local response, ratio, reason = original(actor, shell, threat, now, ...)
                if enabled() then
                    local ok, override, why = pcall(Inj.fightCare, actor, shell, threat, tonumber(now) or J.nowMs(), response, ratio)
                    if ok and override == "retreat" then return "retreat", ratio, why end
                end
                return response, ratio, reason
            end
        end)
        -- A-Life 1.3.14's fire damage (wherever Health.tick runs the NPC): a fire death's cause (Inj.burnWrap).
        J.wrap("injuries", "ProjectALife.Health", "burn", Inj.burnWrap)
        J.wrap("injuries", "ProjectALife.Health", "turning", Inj.turningWrap)
        J.wrap("injuries", "ProjectALife.ShellSimulation", "setHealth", function(original)
            return function(shell, value, ...)
                if Inj.burning ~= nil and shell == Inj.burning then pcall(Inj.onSetHealth, shell, value) end
                if Inj.turning ~= nil and shell == Inj.turning then pcall(Inj.onTurnHealth, shell, value) end
                return original(shell, value, ...)
            end
        end)
        -- (Wounds14.lua) our layer on its injury list, and its wound replies and menu for our window.
        if J.Wounds14 then J.Wounds14.install(not dedicatedServer()) end
        if dedicatedServer() then return end
        J.wrap("injuries", "ProjectALife.HordeRelations", "applyBiteDamage", function(original)
            return function(actor, zombie, timestamp, ...)
                -- A-Life 1.4: a bite armour stopped comes back as true, health, "blocked" (no wound); 1.5.2 adds "grazed",
                -- a bite that did no damage.
                local ok, remaining, outcome = original(actor, zombie, timestamp, ...)
                if ok == true and outcome ~= "blocked" and outcome ~= "grazed" and core() and (tonumber(remaining) or 0) > 0 then pcall(Inj.onHit, actor, "zombie") end
                return ok, remaining, outcome
            end
        end)
    end,
}

-- ---------------------------------------------------------------- A-Life 1.4: what we wrote, taken back
-- Our marks on the bodies this machine runs, cleared once each as they're seen (a body loaded later still has them):
-- the limp (A-Life's ProjectALifeWoundLeg, left alone where A-Life's own wounds or limp set it), the wound count that
-- had A-Life bandage, our arm aim factor, a dressing or tending of ours under way. Returns how many bodies were cleared.
function Inj.clearShell(data)
    if type(data) ~= "table" then return false end
    local factors = type(data.jimmyAimFactors) == "table" and data.jimmyAimFactors or nil
    if not (data.jimmyWounds or data.jimmyLimp or data.jimmyTendingUntilMs or (factors and factors.injuries)) then return false end
    if data.jimmyWounds then
        data.jimmyWounds = nil
        if tonumber(data.ProjectALifeWounds) == 1 and type(data.ProjectALifeInjuries) ~= "table" then data.ProjectALifeWounds = nil end
    end
    if data.jimmyLimp then
        data.jimmyLimp = nil
        if data.ProjectALifeInjuryLimp ~= true and (tonumber(data.ProjectALifeWounds) or 0) == 0 then data.ProjectALifeWoundLeg = nil end
    end
    data.jimmyTendingUntilMs = nil
    Inj.applyAim(data, 1)
    return true
end

function Inj.clearStale(now)
    if not Inj.staleReset then
        Inj.staleReset = true
        Inj.care.tending, Inj.care.pending, Inj.care.nextCall, Inj.fight.dressing, Inj.lastSync = {}, {}, {}, {}, {}
        Inj.hazards.falls, Inj.hazards.landings, Inj.hazards.burnAt = {}, {}, {}
    end
    local n = 0
    for _, uid in ipairs(J.aiUids()) do
        local _, data = J.call(shellOf(uid), "getModData")
        if Inj.clearShell(data) then n = n + 1 end
    end
    if n > 0 then
        Inj.metrics.cleared14 = (Inj.metrics.cleared14 or 0) + n
        J.log(string.format("injuries: A-Life 1.4 has its own wounds: our limp, aim and wound marks taken off %d NPC(s)", n))
    end
    return n
end

Inj.nextSyncMs = 0
function Inj.onTick(now)
    if dedicatedServer() then return end
    now = now or J.nowMs()
    if J.alifeWoundsOn() then
        if now >= Inj.nextSyncMs then
            Inj.nextSyncMs = now + 1000
            pcall(Inj.clearStale, now)
        end
        return
    end
    if not enabled() then return end
    Inj.ensureModules()
    if now >= Inj.hazards.nextMs then
        Inj.hazards.nextMs = now + Inj.hazards.pollMs
        pcall(Inj.watchHazards, now)
        if not J.isEmpty(Inj.fight.dressing) then pcall(Inj.watchDressings, now) end
    end
    if now < Inj.nextSyncMs then return end
    Inj.nextSyncMs = now + 1000
    pcall(Inj.sync, 1, nil, now)
end
if Events ~= nil and Events.OnTick then
    Events.OnTick.Add(function() Inj.onTick() end)
end

return Inj
