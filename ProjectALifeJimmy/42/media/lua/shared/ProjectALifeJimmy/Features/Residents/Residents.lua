-- Residents (shared): a crew that lives at a player base.
-- The server side (server/.../Residents/Server.lua) recruits them: their own records
-- are retagged as the garrison of a hidden A-Life outpost site at the base, so A-Life
-- keeps them at their guard posts, saves them, and counts them for sieges - but never
-- builds there (see the preset below) and never spawns anyone else there.
-- Here, on whichever machine runs their AI: a resident is never hostile to a player
-- who manages their base (the owner, their vanilla faction, the creator), and always
-- fights raiders - A-Life's raid parties, anyone hostile to every player, anyone with a
-- grudge against the base's owner or creator - whatever the factions' relations say
-- (and they fight back). They may use any gun they carry (A-Life 1.3.14 bars guns for NPCs whose profile lists none).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
local J = ProjectALifeJimmy

local R = { PRESET = "jimmy_player_base", metrics = { spared = 0, raiders = 0, ownRefused = 0 },
    raids = { raid = true, fullscale_raid = true } }
J.Residents = R

-- A-Life preset for base sites. Registered in byId only, so random proposals never
-- pick it. "clearing" with no plan, squads, zombie clearing, trip line or life
-- clamp; crew = true keeps Homes, Expeditions, Growth and Sieges away from it.
R.preset = {
    id = R.PRESET, label = "Player base", class = "clearing",
    garrison = { min = 0, max = 16, crew = true },
    stance = "garrison", holdPosts = true, hostileToPlayers = false, awareness = 1,
}

-- Debug > Spawn recruits: the group sizes it offers (the client's menu) and takes (the server's command, at most the largest).
R.debugRecruitSizes = { 1, 3, 5 }

-- Module switches for residents: no boarding up (fortify), no sweeping rooms indoors
-- (cqbsweep, which pulls them off their posts), no running away (flee), no walking off
-- to investigate noises (investigate: they left their posts whenever you fought nearby,
-- then got stuck finding the way back). They still fight whatever they see.
-- No holding up their own players either (robbery): a profile copied from a faction whose people rob (A-Life 1.4.2's
-- The Tithe authors habits.robbery on) carried "on" into memory.moduleOverrides, and A-Life's forced robbery skips
-- every stance check (ModuleRobbery.forced / eligible), so a base's own crew held up its player.
R.overrides = { fortify = "off", cqbsweep = "off", flee = "off", investigate = "off",
    regroup = "off", groupMarch = "off", patrolRest = "off",   -- they pulled residents off their spots (Mover.lua)
    robbery = "off" }

-- A-Life 1.4 adds these to every profile (BehaviorProfiles universal overlays). Off for residents there: fear (a
-- civilian crew runs from zombies as a group; flee is off for the same reason), gunFear (backs away from a raised gun,
-- the owner's included), zombieAvoid (steers clear of zombies and leaves them be: residents clear their base), plan,
-- activity and home (a squad's goal, work trip or haven elsewhere). Not warning: its "off" is "shoot without a warning".
R.overrides14 = { fear = "off", gunFear = "off", zombieAvoid = "off", plan = "off", activity = "off", home = "off" }

-- Every switch a resident gets here: ours, and A-Life's own new ones.
function R.baseOverrides()
    local out = {}
    for key, value in pairs(R.overrides) do out[key] = value end
    for key, value in pairs(R.overrides14) do out[key] = value end
    return out
end

-- Specialties: A-Life's primary conducts (memory.conduct). Each switches one doctrine on
-- (only its holder may use it); residents can train towards one (server/.../Manage.lua).
R.specialties = { "leader", "medic", "sniper", "ambusher", "stealth" }
R.specialtyKeys = { leader = "IGUI_ALJ_Residents_SpecialtyLeader", medic = "IGUI_ALJ_Residents_SpecialtyMedic", sniper = "IGUI_ALJ_Residents_SpecialtySniper", ambusher = "IGUI_ALJ_Residents_SpecialtyAmbusher", stealth = "IGUI_ALJ_Residents_SpecialtyStealth", gunner = "IGUI_ALJ_Residents_SpecialtyGunner", radioman = "IGUI_ALJ_Residents_SpecialtyRadioman" }
-- Names in the player's language (translated when read).
R.specialtyNames = setmetatable({}, { __index = function(_, id)
    local key = R.specialtyKeys[id]
    return key and J.t(key) or nil
end })

-- What each one does, in our words (from A-Life's modules): a short tag for the menu and a
-- longer note for its tooltip.
-- (keys: translated where they are shown)
R.specialtyInfo = {
    leader = { short = "IGUI_ALJ_Residents_SpecialtyShortLeader", help = "IGUI_ALJ_Residents_SpecialtyHelpLeader" },
    medic = { short = "IGUI_ALJ_Residents_SpecialtyShortMedic", help = "IGUI_ALJ_Residents_SpecialtyHelpMedic" },
    sniper = { short = "IGUI_ALJ_Residents_SpecialtyShortSniper", help = "IGUI_ALJ_Residents_SpecialtyHelpSniper" },
    ambusher = { short = "IGUI_ALJ_Residents_SpecialtyShortAmbusher", help = "IGUI_ALJ_Residents_SpecialtyHelpAmbusher" },
    stealth = { short = "IGUI_ALJ_Residents_SpecialtyShortStealth", help = "IGUI_ALJ_Residents_SpecialtyHelpStealth" },
}

function R.isSpecialty(id)
    for _, s in ipairs(R.specialties) do if s == id then return true end end
    return false
end

-- A specialty's name and A-Life's own one-line summary (if loaded here).
function R.specialtyLabel(id)
    if id == nil then return J.t("IGUI_ALJ_Residents_SpecialtyNone") end
    return R.specialtyNames[id] or tostring(id)
end

function R.specialtySummary(id)
    local registry = ProjectALife and ProjectALife.ModuleRegistry
    local module = registry and type(registry.modules) == "table" and registry.modules[id] or nil
    return type(module) == "table" and module.summary or nil
end

-- The switches a resident needs: ours, plus their specialty on (A-Life does this at spawn
-- for natural squads; a trained resident needs it here).
function R.overridesFor(record)
    local out = R.baseOverrides()
    local conduct = type(record.memory) == "table" and record.memory.conduct or nil
    if type(conduct) == "string" then out[conduct] = "on" end
    return out
end

-- In MP, A-Life only syncs certain memory fields to the machine running an NPC, and
-- moduleOverrides isn't one of them: that machine applies the switches itself.
function R.applyOverrides()
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if actors == nil or type(actors.read) ~= "function" then return 0 end
    local n = 0
    for _, uid in ipairs(J.aiUids()) do
        local record = actors.read(uid)
        if R.residentOf(record) then
            local current = type(record.memory.moduleOverrides) == "table" and record.memory.moduleOverrides or {}
            local wanted = R.overridesFor(record)
            local missing = false
            for key, value in pairs(wanted) do if current[key] ~= value then missing = true end end
            if missing and type(actors.update) == "function" then
                actors.update(uid, record.revision, function(r)
                    r.memory.moduleOverrides = type(r.memory.moduleOverrides) == "table" and r.memory.moduleOverrides or {}
                    for key, value in pairs(wanted) do r.memory.moduleOverrides[key] = value end
                end)
                n = n + 1
            end
        end
    end
    return n
end

function R.registerPreset()
    local presets = ProjectALife and ProjectALife.OutpostPresets
    if presets == nil or type(presets.byId) ~= "table" then return false end
    presets.byId[R.PRESET] = presets.byId[R.PRESET] or R.preset
    return true
end

function R.isBaseSite(site)
    return type(site) == "table" and site.presetId == R.PRESET
end

-- One of the factions our residents join (Adopt.lua): jimmy_pp_<player> or jimmy_pf_<vanilla faction>.
function R.ourFaction(id)
    local text = type(id) == "string" and string.sub(id, 1, 9) or nil
    return text == "jimmy_pp_" or text == "jimmy_pf_"
end

-- A-Life's stance of faction `source` toward ours, where nothing in its relations names ours, its bloc or "unknown":
-- A-Life's legacy rule answers hostile unless both are peaceable, so Riverside, the police, firefighters and other
-- factions with no rule of their own were hostile to every base's people while ours (neutral to the unknown) held fire;
-- they drew on residents first and the whole crew answered. Neutral instead. An explicit row (a raider faction's
-- hostility to civilians) still holds.
function R.legacyTowardOurs(word, layer, target)
    if layer == "legacy" and word == "hostile" and type(target) == "table" and R.ourFaction(target.id) then return "neutral", "jimmy_neutral" end
    return word, layer
end

-- Is record a's faction hostile to record b's by the factions' own rules (A-Life's RelationLayers, with
-- R.legacyTowardOurs), leaving out anything personal (a grudge, provocation)? false when either can't be read.
function R.factionsHostile(a, b)
    local catalog = ProjectALife and ProjectALife.Catalog
    local layers = ProjectALife and ProjectALife.RelationLayers
    if type(a) ~= "table" or type(b) ~= "table" or a.factionId == nil or b.factionId == nil or a.factionId == b.factionId then return false end
    if catalog == nil or type(catalog.faction) ~= "function" or layers == nil or type(layers.towardFaction) ~= "function" then return false end
    local okA, fa = pcall(catalog.faction, a.factionId)
    local okB, fb = pcall(catalog.faction, b.factionId)
    if not (okA and okB) or type(fa) ~= "table" or type(fb) ~= "table" then return false end
    local ok, word = pcall(layers.towardFaction, fa, fb)
    return ok and word == "hostile"
end

-- A visitor the base welcomes (BaseAlarm, Defenders' near_base): a visiting trader, or someone friendly or allied with a
-- base member present, so long as nobody present is someone they're hostile to (A-Life's hostileToPlayer: a grudge, a
-- bad name) and their faction isn't hostile to the base's people by its own rules (a raider faction a player is friendly
-- with still fights residents). members: the base's players here; resident: one of its people (nil: not asked).
function R.welcomeVisitor(record, members, resident)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or {}
    local rel = ProjectALife and ProjectALife.Relations
    if rel == nil then return memory.jimmyTrader ~= nil end
    if type(rel.hostileToPlayer) == "function" then
        for _, p in ipairs(members or {}) do
            local ok, hostile = pcall(rel.hostileToPlayer, record, p)
            if ok and hostile == true then return false end
        end
    end
    if resident ~= nil and R.factionsHostile(record, resident) then return false end
    if memory.jimmyTrader ~= nil then return true end
    if type(rel.playerStance) ~= "function" then return false end
    for _, p in ipairs(members or {}) do
        local ok, stance = pcall(rel.playerStance, record, p)
        if ok and (stance == "friendly" or stance == "allied") then return true end
    end
    return false
end

function R.residentOf(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    return memory and type(memory.jimmyResident) == "table" and memory.jimmyResident or nil
end

-- Away with a player as A-Life 1.5's companion (J.alifeCompanion; Residents/CompanionAway.lua): still a resident (their
-- bed, their row on the roster, My people), but A-Life walks, feeds and orders them, so nothing of ours posts, walks,
-- wakes, alarms or tasks them until they're home. (memory.companion is one of A-Life's protected fields: it reaches the
-- machine running them in MP.)
function R.companionAway(record)
    return type(record) == "table" and J.alifeCompanion(record.memory)
end

-- A list of records without those away as companions (R.companionAway).
function R.notAway(records)
    local out = {}
    for _, record in ipairs(type(records) == "table" and records or {}) do
        if not R.companionAway(record) then out[#out + 1] = record end
    end
    return out
end

-- A resident trader's role (jimmyResident.trader = { archetype, factionId, since }: a visiting trader who agreed to stay,
-- Residents/TraderShop.lua), while Traders_CanStay is on; nil for anyone else, and for everyone with it off (then they're
-- an ordinary resident).
function R.traderOf(record)
    local resident = R.residentOf(record)
    local trader = resident and resident.trader or nil
    if type(trader) ~= "table" or not J.enabled("resident_traders") then return nil end
    return trader
end

-- A resident's block of their day that's still on (memory.jimmyDay = { act, spot, untilH, since, n, last }: the server
-- writes it - a clock watch's sleep window, Residents/Shifts.lua - and the relay carries it to the NPC's machine), or nil.
-- World hours: game time is the same on every machine.
function R.liveDay(record, hours)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    local day = memory and memory.jimmyDay
    if type(day) ~= "table" or (tonumber(hours) or J.worldHours()) >= (tonumber(day.untilH) or 0) then return nil end
    if J.alifeCompanion(memory) then return nil end   -- (away with a player: no block of their day, R.companionAway)
    return day
end

-- The shift mode at a base (docs/schedule.md §4.1, revision 4): the base's own choice (base.shiftMode, 1 tiredness or 2 the
-- schedule, set from the Schedule tab through Manage.setShiftMode), else the world's default, sandbox Residents_ShiftMode
-- (2, the schedule, for a new world; a world saved before the option's default changed keeps its stored value). With no
-- base (nothing to ask: the Debug menu, the sandbox check) it is the world default.
function R.shiftMode(base)
    local own = type(base) == "table" and tonumber(base.shiftMode) or nil
    if own == 1 or own == 2 then return own end
    return tonumber(J.opt("Residents_ShiftMode", 2)) == 1 and 1 or 2
end

-- The schedule is on at this base (its mode is 2, under the Residents_Shifts master switch; Shifts.lua, Roster.lua).
-- Shared: the NPC's machine asks too. R.clockWatches is the old name. R.scheduleAnywhere: the master switch alone, for a
-- reader with no base at hand that only needs to know whether any base could be on the schedule (the salute).
function R.scheduleOn(base) return J.opt("Residents_Shifts", true) == true and R.shiftMode(base) == 2 end
function R.clockWatches(base) return R.scheduleOn(base) end
function R.scheduleAnywhere() return J.opt("Residents_Shifts", true) == true end

-- The base of a resident's record (or a mission snapshot: anything with a memory), or nil.
function R.baseOf(record)
    local res = R.residentOf(record)
    return res ~= nil and J.BaseAreas ~= nil and type(J.BaseAreas.base) == "function" and J.BaseAreas.base(res.baseId) or nil
end

-- The day plan is on (sandbox Residents_DayPlan, off by default): the day module (Residents/DayActs.lua) plays a
-- resident's block of their day with our own acts. Off, everything is Phase 1's (a sleeper sits in A-Life's pose).
-- Shared: the NPC's machine asks.
function R.dayPlanOn() return J.opt("Residents_DayPlan", false) == true end

-- A dedicated server (not single player, not a hosting client): the one place a bed tile's sprite grid can't be read
-- (R.bedPlaces counts tiles by groups there).
function R.dedicatedServer()
    return type(isServer) == "function" and isServer() == true and not (type(isClient) == "function" and isClient() == true)
end

-- What a tile must be called to count as a bed (its CustomName, lower case): the one list the bed count (Residents/Server.lua,
-- R.bedPlaces) and the acts' furniture finder (Services/Acts.lua) both read.
-- B42's camping tiles (newtiledefinitions): sleeping bags are "Sleeping Bag" / "Plaid Sleeping Bag" / ... (camping_02), tents
-- "Tent" (camping_01, camping_03_24-35, camping_04), lean-to, tarp and hide shelters "Shelter" (camping_03_0-11, 40-43).
R.bedWords = { "bed", "mattress", "sleeping bag", "cot", "futon", "hammock", "tent", "shelter" }
-- A tent or a shelter sleeps one, however many tiles it takes: a big tent (camping_04, a 2 x 4 grid) has a single bed tile,
-- which its grid alone would make a quarter of a place.
R.campWords = { "tent", "shelter" }

-- Sleeping in beds (sandbox Residents_Beds, on by default): a sleep block lies in the resident's own bed
-- (jimmyResident.bed, BedAssign.lua) with the bed chain, or sits down and dozes where there's no bed for them - with the day
-- plan on or off: the day module plays every sleep block then, not only the day plan's. Off, a sleeper with the day plan
-- off sits in A-Life's pose (Phase 1), and the day plan's sleep is the floor doze.
function R.bedsOn() return J.opt("Residents_Beds", true) == true end

-- Work you can see (sandbox Residents_WorkActs, on by default; docs/jobs-plan.md): a Work shift's block plays its job's
-- act at the work, with the day plan on or off (the server writes it: Residents/WorkActs.lua with the plan off,
-- DayPlan.lua with it on). Off, workers stand by the store as before.
function R.workActsOn() return J.opt("Residents_WorkActs", true) == true end
-- Jobs with a tool need one from a Tools store (Residents_JobTools; Tools.lua).
function R.jobToolsOn() return J.opt("Residents_JobTools", true) == true end

-- A work block that Residents/WorkActs.lua keeps while work you can see is on (the other writers leave it alone).
function R.workBlock(day) return type(day) == "table" and day.act == "work" and R.workActsOn() end

-- The block of their day the day module plays (DayActs.lua): any live block with the day plan on; with it off, a live
-- sleep block while Residents_Beds is on, and a work block while Residents_WorkActs is. nil otherwise (then Phase 1: the
-- mover sits a sleeper down).
function R.dayBlock(record, hours)
    local day = R.liveDay(record, hours)
    if day == nil then return nil end
    if R.dayPlanOn() or (day.act == "sleep" and R.bedsOn()) or (day.act == "work" and R.workActsOn()) then return day end
    return nil
end

-- How a sleeper's body is, as the machine running them reports it (memory.jimmySleepPose, written by the day module,
-- DayActs.lua D.pose; a client key of the relay): "asleep" (lying asleep in bed), "dozing" (sat down, head down),
-- "lying" (getting into bed, lying awake), "rising" (waking, getting up), or nil (none of those: standing, walking there,
-- sitting down, A-Life's own sitting pose).
R.sleepPoses = { asleep = true, dozing = true, lying = true, rising = true }
function R.sleepPose(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    local pose = memory and memory.jimmySleepPose
    return R.sleepPoses[pose] and pose or nil
end

-- Really asleep: a live sleep block and asleep in bed or dozing by their machine's report, or off screen (stored: the
-- block is all there is of them, and Needs rests them by it). Someone in a sleep block who is still walking to bed,
-- sitting, or getting up is awake.
function R.reallyAsleep(record, hours)
    local day = R.liveDay(record, hours)
    if day == nil or day.act ~= "sleep" then return false end
    if type(record) == "table" and record.lifecycle ~= nil and record.lifecycle ~= "active" then return true end
    local pose = R.sleepPose(record)
    return pose == "asleep" or pose == "dozing"
end

-- The base alarm (sandbox Residents_BaseAlarm, on by default; server/.../Residents/BaseAlarm.lua writes it). Shared: the
-- NPC's machine asks.
function R.baseAlarmOn() return J.opt("Residents_BaseAlarm", true) == true end

-- The base alarm is on for them (memory.jimmyAlarmUntil, world hours, still ahead): the server writes it for everyone at
-- home when a real threat gathers (Residents/BaseAlarm.lua BA.tick), the relay carries it, and until it passes nobody
-- off a post sleeps, eats, sits, trains or works (DayActs.lua, Mover.lua, Manage.lua). World hours: game time is the same
-- on every machine. Shared: the NPC's machine asks.
function R.alarmed(record, hours)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    local untilH = memory and tonumber(memory.jimmyAlarmUntil) or nil
    return untilH ~= nil and (tonumber(hours) or J.worldHours()) < untilH and not J.alifeCompanion(memory)
end

-- The alarm on the NPC's machine: after it ends they stand down for standDownHours (nobody sits straight back down or
-- goes to bed: the mover's sit, Mover.lua M.alarmed); their shared lead to the muster point is put in A-Life's
-- Perception.lastKnown every leadEveryMs (R.shareLead); off a post their combat leash is at least leashTiles round it.
R.alarm = { standDownHours = 5 / 60, leadEveryMs = 5000, leashTiles = 20, sharedAt = {}, metrics = { shared = 0, leashed = 0 } }

-- The alarm, or its stand-down after it ended (world hours).
function R.alarmUp(record, hours)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    local untilH = memory and tonumber(memory.jimmyAlarmUntil) or nil
    return untilH ~= nil and (tonumber(hours) or J.worldHours()) < untilH + R.alarm.standDownHours and not J.alifeCompanion(memory)
end

-- Their lead from the alarm (memory.jimmyAlarmLead = { x, y, z, untilH }: the muster point, or the noise they heard),
-- while it lasts, else nil.
function R.alarmLead(record, hours)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    local lead = memory and memory.jimmyAlarmLead
    if type(lead) ~= "table" or tonumber(lead.x) == nil or tonumber(lead.y) == nil or J.alifeCompanion(memory) then return nil end
    if (tonumber(hours) or J.worldHours()) >= (tonumber(lead.untilH) or 0) then return nil end
    return lead
end

-- On the machine running them: their alarm lead as A-Life's own shared lead (Perception.lastKnown, shared = true, kind
-- "actor"), so A-Life's search walks them there (DecisionLoop's last-known search) and lets a far zombie go for it.
-- Not for a guard on a post, nor someone following a player, nor over a lead of their own (what they saw beats what they
-- were told); renewed every R.alarm.leadEveryMs (A-Life forgets a lead after 12 s). Returns true when it was set.
function R.shareLead(actor, now)
    local m = type(actor) == "table" and type(actor.memory) == "table" and actor.memory or nil
    if m == nil or actor.uid == nil or R.residentOf(actor) == nil or m.jimmyTargetHold == true or type(m.jimmyOrder) == "table" then return false end
    local lead = R.alarmLead(actor)
    local perception = ProjectALife and ProjectALife.Perception
    if lead == nil or perception == nil or type(perception.lastKnown) ~= "table" then return false end
    now = now or J.nowMs()
    local current = perception.lastKnown[actor.uid]
    if type(current) == "table" and current.shared ~= true then return false end
    if type(current) == "table" and now - (R.alarm.sharedAt[actor.uid] or -math.huge) < R.alarm.leadEveryMs then return false end
    perception.lastKnown[actor.uid] = { x = lead.x, y = lead.y, z = tonumber(lead.z) or 0, kind = "actor", atMs = now, shared = true }
    R.alarm.sharedAt[actor.uid] = now
    R.alarm.metrics.shared = R.alarm.metrics.shared + 1
    return true
end

-- One of our residents' profile copies (<jimmy_pf_ or jimmy_pp_ faction>_<uid>, Adopt.lua)?
function R.isProfileCopy(id) return type(id) == "string" and string.sub(id, 1, 7) == "jimmy_p" end

-- Armour they came in. A-Life's LootRarity.sanitizePlan (1.4.6 on) runs on every spawn and swaps heavy and medium armour
-- (army helmet, bullet vests) for a lighter piece, or drops it, for anyone outside its military and elite factions. A
-- resident's faction is their base's (jimmy_pp_* / jimmy_pf_*), so a soldier taken in wearing a bullet vest came back
-- from every put-away in a hunting vest. For a resident, one out on a mission, or anyone on a resident's profile copy
-- (a mission's party member met on the way: A-Life renders them from their squad, without our memory fields), the plan
-- keeps the clothes it had, and the armour its condition (the pass caps drop.armorCondition, applied to every piece as
-- they spawn, at its civilian range: the vest would come back worn down each time); the rest (weapons) stands.
function R.keepsArmour(actor)
    if type(actor) ~= "table" then return false end
    local why = J.oursToRun(actor)
    return why == "resident" or why == "mission" or R.isProfileCopy(actor.profileId)
end

-- The plan's clothes as they are now, each table entry copied (A-Life rewrites a swapped entry's itemType in place).
function R.copyClothing(list)
    if type(list) ~= "table" then return nil end
    local out = {}
    for i, entry in ipairs(list) do
        if type(entry) == "table" then
            local c = {}
            for k, v in pairs(entry) do c[k] = v end
            out[i] = c
        else
            out[i] = entry
        end
    end
    return out
end

-- Any of these clothes armour by A-Life's tiers (drop.heavyWorn: the pass sets it from what's left on them; nothing in
-- A-Life 1.5.0 reads it yet)?
function R.armourWorn(list, rarity)
    if type(rarity) ~= "table" or type(rarity.armorTier) ~= "function" then return nil end
    for _, entry in ipairs(list) do
        local kind = type(entry) == "table" and entry.itemType or entry
        local ok, tier = pcall(rarity.armorTier, kind)
        if ok and tier ~= nil then return true end
    end
    return false
end

R.armour = { kept = 0, onBody = 0 }

-- At death A-Life takes every armour piece of its authored clothing off a guarded body (the rarity pass sets drop.class,
-- so theirs is guarded) bar a rare roll: the vest they wore for weeks would almost never stay on them. Before its death
-- drops (Clothes.lua's wrap of DeathDrops.process), their armour stops being its authored clothing, as store clothes do,
-- and is marked ours. Returns how many.
function R.keepArmourOnDeath(shell, actor)
    if not R.keepsArmour(actor) then return 0 end
    local rarity = ProjectALife and ProjectALife.LootRarity
    if type(rarity) ~= "table" or type(rarity.armorTier) ~= "function" then return 0 end
    local _, inventory = J.call(shell, "getInventory")
    local okItems, items = J.call(inventory, "getItems")
    local _, size = J.call(okItems and items or nil, "size")
    local n = 0
    for i = 0, (tonumber(size) or 0) - 1 do
        local item = items:get(i)
        local _, data = J.call(item, "getModData")
        if type(data) == "table" and data.ProjectALifeAuthoredClothing == true then
            local _, kind = J.call(item, "getFullType")
            local ok, tier = pcall(rarity.armorTier, kind)
            if ok and tier ~= nil then
                data.ProjectALifeAuthoredClothing = nil
                data.jimmyKeptArmour = true
                n = n + 1
            end
        end
    end
    R.armour.onBody = R.armour.onBody + n
    return n
end
function R.sanitizeWrap(original)
    return function(plan, profile, actor, ...)
        local worn, condition = nil, nil
        if type(plan) == "table" and J.enabled("residents") and R.keepsArmour(actor) then
            worn = R.copyClothing(plan.clothing)
            condition = type(plan.drop) == "table" and plan.drop.armorCondition or nil
        end
        local out = original(plan, profile, actor, ...)
        if worn ~= nil and type(out) == "table" then
            out.clothing = worn
            if type(out.drop) == "table" then
                local heavy = R.armourWorn(worn, ProjectALife and ProjectALife.LootRarity)
                if heavy ~= nil then out.drop.heavyWorn = heavy end
                out.drop.armorCondition = condition
            end
            R.armour.kept = R.armour.kept + 1
        end
        return out
    end
end

-- Is this player one of the base's people (may manage it)?
function R.isMember(baseId, player)
    local B = J.BaseAreas
    local base = B and B.base(baseId)
    if base == nil or player == nil then return false end
    local key = J.playerKey(player)
    if key ~= nil and (base.createdBy == key or (base.ownerKind == "player" and base.owner == key)) then return true end
    if not J.isMultiplayer() then return true end
    local faction = B.factionName(player)
    return base.ownerKind == "faction" and faction ~= nil and base.owner == faction
end

-- One of this player's own people: a resident of a base they belong to, or of their own faction (J.isOwnPerson).
function R.ownTo(record, player)
    if type(record) ~= "table" or player == nil then return false end
    local resident = R.residentOf(record)
    if resident ~= nil and R.isMember(resident.baseId, player) then return true end
    return J.isOwnPerson(record, player) == true
end

-- A-Life's robbery crew ({ members = { { record }, ... } }) with one of this player's own people in it.
function R.crewOwnTo(crew, player)
    if type(crew) ~= "table" or type(crew.members) ~= "table" then return false end
    for _, member in ipairs(crew.members) do
        if type(member) == "table" and R.ownTo(member.record, player) then return true end
    end
    return false
end

-- Worn out (A-Life 1.4's endurance on the shell, ProjectALifeEndurance of ProjectALifeEnduranceMaximum, read where the
-- shell is): at or under R.spentShare of it. A shell with no reading isn't.
R.spentShare = 0.25
function R.spent(shell)
    local _, data = J.call(shell, "getModData")
    if type(data) ~= "table" then return false end
    local value = tonumber(data.ProjectALifeEndurance)
    if value == nil then return false end
    local maximum = math.max(1, tonumber(data.ProjectALifeEnduranceMaximum) or 100)
    return value <= maximum * R.spentShare
end

R.inviteChoice = { id = "JIMMY_INVITE", textKey = "IGUI_ALJ_Residents_InviteChoice",
    words = "come live at our base", topic = "Personal" }

-- One of an A-Life outpost's garrison (memory.outpostId with no outpostSquadId, or its "outpost:<id>" encounter: how
-- A-Life's own OutpostDirector and OutpostGossip tell a garrison from a squad it sends out)? A hostile outpost marks its
-- garrison hostileOverride (OutpostDirector: site.hostileToPlayers), so hostileOverride alone isn't a raider.
function R.garrison(memory)
    if type(memory) ~= "table" then return false end
    if memory.outpostId ~= nil and memory.outpostSquadId == nil then return true end
    return memory.outpostSquadId == nil and type(memory.encounter) == "string" and string.sub(memory.encounter, 1, 8) == "outpost:"
end

-- Is this NPC out to get the base's people? (record: A-Life actor; base: our base) A raid party, a grudge against its
-- owner or creator, or hostileOverride - except on an outpost's garrison, which holds its own post (R.garrison).
function R.raider(record, base)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil or R.residentOf(record) ~= nil then return false end
    if R.raids[memory.encounter] or (memory.hostileOverride == true and not R.garrison(memory)) then return true end
    local grudges = memory.hostileToPlayerKeys
    if type(grudges) ~= "table" or base == nil then return false end
    return (base.createdBy ~= nil and grudges[base.createdBy] == true)
        or (base.ownerKind == "player" and base.owner ~= nil and grudges[base.owner] == true)
end

-- How a resident gets into a building of their own base: A-Life picks the cheapest opening
-- (open door 0, closed door 2, window 6, locked door 14), so with the doors locked they chose
-- windows - which a garrison may not climb at its own base - and stalled, over and over.
-- For residents: doors only (not barricaded ones), and a locked door costs a closed one
-- (they have the keys; Protection lets them unlock and relocks it).
function R.residentOpenings(original, building, x, y, z, actor, doorsOnly, ...)
    local resident = R.residentOf(actor)
    local B = J.BaseAreas
    if resident == nil or B == nil or doorsOnly == true then return original(building, x, y, z, actor, doorsOnly, ...) end
    local doors = original(building, x, y, z, actor, true, ...)
    local first = type(doors) == "table" and doors[1] or nil
    local here = first and B.baseAt(first.x, first.y, 2) or nil
    if here == nil or here.id ~= resident.baseId then return original(building, x, y, z, actor, doorsOnly, ...) end
    local entrances = ProjectALife and ProjectALife.Entrances
    local cost = entrances and type(entrances.cost) == "table" and entrances.cost or {}
    for _, opening in ipairs(doors) do
        if cost.lockedDoor ~= nil and opening.cost == cost.lockedDoor then opening.cost = cost.closedDoor or 2 end
    end
    R.metrics.doorsOnly = (R.metrics.doorsOnly or 0) + 1
    return doors
end

-- ---------------------------------------------------------------- the combat leash, for a zombie on your people
-- A-Life keeps a garrison's fighting within 6 tiles of their spot (Combat.leashFor) and holds a melee fighter still at
-- the edge: in the 2026-09-28 full test a guard with a melee weapon stood 3 tiles short of the zombie eating you. For
-- a resident with a melee weapon in hand whose target (A-Life's engagement) is a zombie on one of the base's people
-- (within leash.onMemberTiles of them, their floor) and within leash.reach of their spot: the same spot, reaching to
-- that zombie plus leash.pad. Ranged residents keep A-Life's leash (they shoot from inside it), and so does anyone
-- without a weapon in hand (bare hands, a torch, a bandage: only a HandWeapon has isRanged, so those read as melee).
R.leash = { onMemberTiles = 2, reach = 20, pad = 1.5, widened = 0, logMs = 60000 }

local function players()
    local out = {}
    local online = type(getOnlinePlayers) == "function" and getOnlinePlayers() or nil
    local _, size = J.call(online, "size")
    for i = 0, (tonumber(size) or 0) - 1 do
        local _, p = J.call(online, "get", i)
        if p ~= nil then out[#out + 1] = p end
    end
    for i = 0, 3 do
        local p = type(getSpecificPlayer) == "function" and getSpecificPlayer(i) or nil
        if p ~= nil then out[#out + 1] = p end
    end
    return out
end

-- One of the base's people within tiles of (x, y) on floor z, or nil.
function R.memberNear(baseId, x, y, z, tiles)
    for _, p in ipairs(players()) do
        local _, px = J.call(p, "getX")
        local _, py = J.call(p, "getY")
        local _, pz = J.call(p, "getZ")
        if tonumber(px) and tonumber(py) and J.floorOf(pz) == J.floorOf(z) and (px - x) ^ 2 + (py - y) ^ 2 <= tiles * tiles
                and R.isMember(baseId, p) then
            return p
        end
    end
    return nil
end

-- The leash A-Life gave actor (anchor, leash): a longer one when it fits the rule above, else nil. Under the base alarm,
-- off a post, with a muster point (jimmyAlarmLead: a fight, a shot, raiders, a noise): at least R.alarm.leashTiles round
-- it - the second result, the anchor to use instead. An alarm with no muster point (zombies at the base, or someone told
-- to stay home) widens nothing: 20 tiles round their own spot took them past the fence into the crowd that raised it.
function R.leashFor(actor, anchor, leash)
    local resident = R.residentOf(actor)
    local ax, ay = J.xy(anchor)
    if resident == nil or ax == nil or tonumber(leash) == nil or R.companionAway(actor) then return nil end
    local m = type(actor.memory) == "table" and actor.memory or {}
    if m.jimmyTargetHold ~= true and R.alarmed(actor) then
        local lead = R.alarmLead(actor)
        if lead ~= nil then
            R.alarm.metrics.leashed = R.alarm.metrics.leashed + 1
            return math.max(tonumber(leash), R.alarm.leashTiles), { x = lead.x, y = lead.y, z = tonumber(lead.z) or 0 }
        end
    end
    return R.zombieLeash(actor, resident, ax, ay, leash)
end

-- The zombie-on-your-people rule above, or nil.
function R.zombieLeash(actor, resident, ax, ay, leash)
    local perception = ProjectALife and ProjectALife.Perception
    local held = perception and type(perception.engagements) == "table" and perception.engagements[actor.uid] or nil
    local zombie = type(held) == "table" and held.kind == "zombie" and held.target or nil
    local watchdog = ProjectALife and ProjectALife.Watchdog
    local binding = watchdog and type(watchdog.bindings) == "table" and watchdog.bindings[actor.uid] or nil
    local shell = type(binding) == "table" and binding.shell or nil
    if zombie == nil or shell == nil then return nil end
    local _, item = J.call(shell, "getPrimaryHandItem")
    local _, ranged = J.call(item, "isRanged")
    local _, fullType = J.call(item, "getFullType")
    if item == nil or not J.isa(item, "HandWeapon") or ranged == true or fullType == "Base.BareHands" then return nil end
    local _, dead = J.call(zombie, "isDead")
    local _, zx = J.call(zombie, "getX")
    local _, zy = J.call(zombie, "getY")
    local _, zz = J.call(zombie, "getZ")
    if dead == true or not (tonumber(zx) and tonumber(zy)) then return nil end
    local d = math.sqrt((zx - ax) ^ 2 + (zy - ay) ^ 2)
    if d > R.leash.reach or R.memberNear(resident.baseId, zx, zy, zz, R.leash.onMemberTiles) == nil then return nil end
    return math.max(tonumber(leash), d + R.leash.pad)
end

-- Once a minute (real): how often A-Life held a fighter still at a leash's edge here (Combat.metrics.leashHolds), and
-- how often ours reached further. Only when something changed.
function R.leashReport(now)
    local combat = ProjectALife and ProjectALife.Combat
    local holds = combat and type(combat.metrics) == "table" and tonumber(combat.metrics.leashHolds) or nil
    if holds == nil or now < (R.leash.nextLogMs or 0) then return false end
    R.leash.nextLogMs = now + R.leash.logMs
    local lastHolds, lastWidened = R.leash.lastHolds, R.leash.lastWidened or 0
    R.leash.lastHolds, R.leash.lastWidened = holds, R.leash.widened
    if lastHolds == nil or (holds == lastHolds and R.leash.widened == lastWidened) then return false end
    J.log(string.format("residents: combat leash - A-Life held a fighter still at its edge %d time(s) this minute (%d in all); a resident's reached further %d time(s)",
        holds - lastHolds, holds, R.leash.widened - lastWidened))
    return true
end

-- "hostile" when one side is a resident and the other a raider of their base, else nil.
function R.raidStance(source, target)
    local B = J.BaseAreas
    if B == nil then return nil end
    for _, pair in ipairs({ { source, target }, { target, source } }) do
        local resident = R.residentOf(pair[1])
        if resident ~= nil and R.raider(pair[2], B.base(resident.baseId)) then return "hostile" end
    end
    return nil
end

function R.robberyEligibleWrap(original)
    return function(crew, player, ...)
        if J.enabled("residents") and player ~= nil and R.crewOwnTo(crew, player) then
            R.metrics.ownRefused = R.metrics.ownRefused + 1
            return false, "own_people"
        end
        return original(crew, player, ...)
    end
end

function R.robberyStartWrap(original)
    return function(crew, player, ...)
        if J.enabled("residents") and player ~= nil and R.crewOwnTo(crew, player) then
            R.metrics.ownRefused = R.metrics.ownRefused + 1
            return nil
        end
        return original(crew, player, ...)
    end
end

function R.turnGroupWrap(original)
    return function(actor, shell, player, ...)
        if J.enabled("residents") and player ~= nil and R.ownTo(actor, player) then
            R.metrics.ownRefused = R.metrics.ownRefused + 1
            return false
        end
        return original(actor, shell, player, ...)
    end
end

-- Not a checkpoint crew. A-Life 1.4.4 makes anyone with an outpost id or a garrison post hostile to every player as their
-- baseline (Checkpoints.hostileGuard, its "Hostile military checkpoints" option, asked by Relations.baselineStance and
-- playerStance). Residents carry both (R.retag), so everyone but their base's own people (spared by the hostileToPlayer
-- wrap) would have been shot on sight. They keep their faction's stance, as before 1.4.4.
function R.hostileGuardWrap(original)
    return function(actor, ...)
        if J.enabled("residents") and R.residentOf(actor) ~= nil then return false end
        return original(actor, ...)
    end
end

-- A hostile faction standing older than this stops turning a base's residents on a visitor (game hours).
R.feudHours = 24

-- The player's row with this NPC's faction in A-Life's reputation store (synced to clients), or nil.
function R.reputationRow(key, factionId)
    local reputation = ProjectALife and ProjectALife.Reputation
    if key == nil or factionId == nil or type(reputation) ~= "table" or reputation.TAG == nil or ModData == nil then return nil end
    local store = reputation.storage or ModData.getOrCreate(reputation.TAG)
    local rows = type(store) == "table" and type(store.players) == "table" and store.players[key] or nil
    local row = type(rows) == "table" and rows[factionId] or nil
    return type(row) == "table" and row or nil
end

-- Is this hostile row an old feud, not a fight now? A-Life's "provoked" rows forget themselves.
function R.oldFeud(row)
    return row ~= nil and row.cause ~= "provoked" and J.worldHours() - (tonumber(row.atHours) or 0) > R.feudHours
end

-- A base's people answer for the base, not for a faction's long memory: a visitor's old hostile standing reads as no
-- standing, so the people of one base can go to another's. A wrap of the status, not of hostileToPlayer: a grudge against
-- the player, a hostile faction's switch and hostileOverride all still decide.
function R.recordedStatusWrap(original)
    return function(player, actor, ...)
        local status = original(player, actor, ...)
        if status ~= "hostile" or not J.enabled("residents") or type(player) == "string" then return status end
        local resident = R.residentOf(actor)
        if resident == nil or R.isMember(resident.baseId, player) then return status end
        if not R.oldFeud(R.reputationRow(J.playerKey(player), actor.factionId)) then return status end
        R.metrics.visitors = (R.metrics.visitors or 0) + 1
        return nil
    end
end

-- A-Life 1.4.4's sniper awareness: an NPC in earshot of a player's gunshot runs for cover or away (or closes in) for up
-- to 20 s, dropping what they were doing; with a long gun, from 4 tiles on. Nothing exempts the shooter's own side, so a
-- rifle fired at the base's zombies sent its residents off their posts. Not for their own people's shots; anyone else's
-- still count. The shooter is looked up once per shot (weak keys: A-Life drops its shots).
R.shooters = setmetatable({}, { __mode = "k" })
function R.shooterOf(shot)
    local known = R.shooters[shot]
    if known == nil then
        known = false
        if shot.sourceUid == nil and shot.playerKey ~= nil then known = J.playerByKey(shot.playerKey) or false end
        R.shooters[shot] = known
    end
    return known or nil
end

function R.sniperCueWrap(original)
    return function(record, shell, shot, ...)
        if J.enabled("residents") and type(shot) == "table" then
            local resident = R.residentOf(record)
            local shooter = resident ~= nil and R.shooterOf(shot) or nil
            if shooter ~= nil and R.isMember(resident.baseId, shooter) then
                R.metrics.ownShots = (R.metrics.ownShots or 0) + 1
                return nil
            end
        end
        return original(record, shell, shot, ...)
    end
end

J.feature{
    id = "residents", option = "Residents_Enabled", default = true,
    diag = function(delta, side)
        if side == "world" then   -- (R.server: the server side's counters, server/.../Residents/Server.lua)
            local s = type(R.server) == "table" and R.server or nil
            if s == nil then return nil end
            local w = type(R.shifts) == "table" and type(R.shifts.metrics) == "table" and R.shifts.metrics or {}   -- (clock watches)
            local dp = type(R.dayPlan) == "table" and type(R.dayPlan.metrics) == "table" and R.dayPlan.metrics or {}   -- (the day plan)
            local ba = type(R.baseAlarm) == "table" and type(R.baseAlarm.metrics) == "table" and R.baseAlarm.metrics or {}   -- (the base alarm)
            local mg = type(R.manage) == "table" and type(R.manage.metrics) == "table" and R.manage.metrics or {}   -- (rounds topped up from the stores)
            local lo = type(R.lost) == "table" and type(R.lost.metrics) == "table" and R.lost.metrics or {}   -- (lost residents, Lost.lua)
            return { residents_woke_home = delta("residents_woke_home", s.wokeHome), residents_arrived = delta("residents_arrived", s.arrived),
                residents_moved_out = delta("residents_moved_out", s.movedOut), residents_wake_nudged = delta("residents_wake_nudged", s.wakeNudged),
                residents_wake_holds = delta("residents_wake_holds", s.wakeHolds or 0),   -- (held stored while seen: R.keptHold)
                residents_wake_holds_placed = delta("residents_wake_holds_placed", s.wakeHoldsPlaced or 0),
                residents_names_synced = delta("residents_names_synced", s.namesSynced or 0),   -- (A-Life 1.4: R.syncNames)
                residents_names_creator = delta("residents_names_creator", s.namesCreator or 0),   -- (of those, a preset's name: J.creatorName)
                residents_watch_calls = delta("residents_watch_calls", w.calls or 0), residents_handovers = delta("residents_handovers", w.handovers or 0),
                residents_no_relief = delta("residents_no_relief", w.noRelief or 0), residents_day_blocks = delta("residents_day_blocks", dp.written or 0),
                residents_alarms = delta("residents_alarms", ba.alarms or 0), residents_alarm_leads = delta("residents_alarm_leads", ba.leads or 0),
                residents_alarm_heard = delta("residents_alarm_heard", ba.heard or 0),
                residents_topped_up = delta("residents_topped_up", mg.toppedUp or 0), residents_topped_rounds = delta("residents_topped_rounds", mg.toppedRounds or 0),
                residents_lost_noticed = delta("residents_lost_noticed", lo.noticed or 0), residents_lost_brought = delta("residents_lost_brought", lo.brought or 0),
                residents_lost_forced = delta("residents_lost_forced", lo.forced or 0), residents_lost_failed = delta("residents_lost_failed", lo.failed or 0) }
        end
        if side ~= "ai" then return nil end
        -- (the mover's door-first routes: searches, legs walked, no way by a door, too far to search, A-Life's own walks
        -- given a leg instead of their target)
        local mm = type(R.mover) == "table" and type(R.mover.metrics) == "table" and R.mover.metrics or {}
        local qm = type(R.quietSleep) == "table" and type(R.quietSleep.metrics) == "table" and R.quietSleep.metrics or {}
        local nl = type(R.nightLights) == "table" and type(R.nightLights.metrics) == "table" and R.nightLights.metrics or {}
        local km = type(R.kit) == "table" and type(R.kit.metrics) == "table" and R.kit.metrics or {}   -- (the kit reports, Kit.lua)
        local tm = type(R.towerShot) == "table" and type(R.towerShot.metrics) == "table" and R.towerShot.metrics or {}   -- (TowerShot.lua)
        return { residents_kit_written = delta("residents_kit_written", km.written or 0), residents_spared = delta("residents_spared", R.metrics.spared), residents_own_refused = delta("residents_own_refused", R.metrics.ownRefused), residents_raiders = delta("residents_raiders", R.metrics.raiders),
            residents_routes = delta("residents_routes", mm.routes or 0), residents_route_legs = delta("residents_route_legs", mm.legs or 0),
            residents_route_none = delta("residents_route_none", mm.noRoute or 0), residents_route_capped = delta("residents_route_capped", mm.routeCapped or 0),
            residents_alife_legs = delta("residents_alife_legs", mm.alifeLegs or 0),
            -- (another floor: stair plans made, residents sent indoors to wait with no way to their spot's floor, and going
            -- down with the upper floor's search unable to tell: the landing itself as the leg)
            residents_stair_plans = delta("residents_stair_plans", mm.stairPlans or 0), residents_sheltered = delta("residents_sheltered", mm.sheltered or 0),
            residents_landing_legs = delta("residents_landing_legs", mm.landingLegs or 0),
            -- (walks of the post module A-Life refused: Mover.lua M.refused)
            residents_refused = delta("residents_refused", mm.refused or 0),
            -- (asleep at home: threats passed over, close ones that woke them, fear modules muted - QuietSleep.lua)
            residents_sleep_passed = delta("residents_sleep_passed", qm.passed or 0), residents_sleep_woke = delta("residents_sleep_woke", qm.woke or 0),
            residents_sleep_muted = delta("residents_sleep_muted", qm.muted or 0),
            -- (sleepers kept quiet: ambient lines, scene places, 1.4 chatter - QuietSleep.lua; flashlights taken off and put
            -- back - NightLights.lua)
            residents_sleep_hushed = delta("residents_sleep_hushed", qm.hushed or 0),
            residents_lights_off = delta("residents_lights_off", nl.off or 0), residents_lights_back = delta("residents_lights_back", nl.back or 0),
            -- (upper-post guards: lines down opened through a window or an open edge, and refused for want of one)
            residents_tower_lines = delta("residents_tower_lines", tm.opened or 0), residents_tower_refused = delta("residents_tower_refused", tm.refused or 0) }
    end,
    install = function()
        R.registerPreset()
        if R.clothes ~= nil then R.clothes.install() end   -- (store clothes stay on the body: Clothes.lua)
        if R.quietSleep ~= nil then R.quietSleep.install() end   -- (asleep at home, A-Life's senses and fears wait: QuietSleep.lua)
        J.wrap("residents", "ProjectALife.Entrances", "openings", function(original)
            return function(building, x, y, z, actor, doorsOnly, ...)
                if not J.enabled("residents") then return original(building, x, y, z, actor, doorsOnly, ...) end
                local ok, result = pcall(R.residentOpenings, original, building, x, y, z, actor, doorsOnly, ...)
                if ok then return result end
                return original(building, x, y, z, actor, doorsOnly, ...)
            end
        end)
        -- "Come live at our base" in A-Life's conversation window (the server answers it).
        R.inviteChoice.text = J.t(R.inviteChoice.textKey)   -- in this player's language (install runs at game start)
        J.addTalkChoice("residents", R.inviteChoice)
        -- Never hostile to their own base's people. A wrap, not A-Life's hostility slot: A-Life checks a
        -- faction's recorded status (a "provoked" mark lasts 24 game hours) before it asks the slot, so in
        -- 0.3.0 the slot let a base's own crew open fire on its players after one stray hit.
        J.wrap("residents", "ProjectALife.Reputation", "recordedStatus", R.recordedStatusWrap)
        J.wrap("residents", "ProjectALife.Relations", "hostileToPlayer", function(original)
            return function(actor, player, ...)
                if J.enabled("residents") and player ~= nil then
                    local resident = R.residentOf(actor)
                    if resident ~= nil and R.isMember(resident.baseId, player) then
                        R.metrics.spared = R.metrics.spared + 1
                        return false
                    end
                end
                return original(actor, player, ...)
            end
        end)
        -- Never held up by your own people, nor turned on by them as a group (A-Life's careful turn after a robbery gone
        -- wrong or a warning ignored): their base's patience (Server.lua R.onHarmed) and Friendly fire's one-person turn
        -- are how they fall out with you. Wraps, as A-Life forces a robbery past Relations for a crew switched to it.
        -- (A-Life 1.4.4 and later, server side: both are server Lua)
        if J.resolve("ProjectALife.Checkpoints") ~= nil then
            J.wrap("residents", "ProjectALife.Checkpoints", "hostileGuard", R.hostileGuardWrap)
        end
        if J.resolve("ProjectALife.SniperAwareness") ~= nil then
            J.wrap("residents", "ProjectALife.SniperAwareness", "cueFor", R.sniperCueWrap)
        end
        J.wrap("residents", "ProjectALife.ModuleRobbery", "eligible", R.robberyEligibleWrap)
        J.wrap("residents", "ProjectALife.ModuleRobbery", "start", R.robberyStartWrap)
        J.wrap("residents", "ProjectALife.ModuleCareful", "turnGroup", R.turnGroupWrap)
        -- How they feel about you: people living at your base are at least friendly
        -- (unless they hold a grudge, and then they've left).
        J.wrap("residents", "ProjectALife.Relations", "playerStance", function(original)
            return function(actor, player, ...)
                local stance = original(actor, player, ...)
                if not J.enabled("residents") or player == nil then return stance end
                local resident = R.residentOf(actor)
                if resident ~= nil and R.isMember(resident.baseId, player) and stance ~= "friendly" and stance ~= "allied" then
                    R.metrics.spared = R.metrics.spared + 1
                    return "friendly"
                end
                return stance
            end
        end)
        -- Their guns are yours to give (the Weapons store, gifts), whatever their profile issued. A-Life 1.3.14 bars guns
        -- for anyone whose profile lists none (the plan's firearmsAuthored, stamped on the shell as they spawn), and
        -- their profile copy can't say otherwise: A-Life reads it from the copy's weapon lists only, which A.freeze
        -- writes "none" for a gunless profile (or one whose day-based loadout issued no gun yet). The copy counts too:
        -- a mission's party met out there is rendered by A-Life from its squad, without our memory fields.
        J.wrap("residents", "ProjectALife.ProfileHydrator", "plan", function(original)
            return function(actor, ...)
                local plan, why = original(actor, ...)
                if type(plan) == "table" and J.enabled("residents") and type(actor) == "table"
                        and (R.residentOf(actor) ~= nil or R.isProfileCopy(actor.profileId)) then
                    plan.firearmsAuthored = true
                end
                -- (clothes given from the base's Clothing store: Clothes.lua)
                if type(plan) == "table" and J.enabled("residents") and R.clothes ~= nil then
                    local ok, dressed = pcall(R.clothes.applyPlan, actor, plan)
                    if ok and type(dressed) == "table" then plan = dressed end
                end
                return plan, why
            end
        end)
        -- ... and the armour they came in (R.sanitizeWrap; A-Life 1.4.6 on).
        if type(J.resolve("ProjectALife.LootRarity.sanitizePlan")) == "function" then
            J.wrap("residents", "ProjectALife.LootRarity", "sanitizePlan", R.sanitizeWrap)
        end
        J.wrap("residents", "ProjectALife.Combat", "leashFor", function(original)
            return function(actor, ...)
                local anchor, leash = original(actor, ...)
                if anchor ~= nil and J.enabled("residents") then
                    local ok, wider, around = pcall(R.leashFor, actor, anchor, leash)
                    if ok and wider ~= nil and wider > (tonumber(leash) or 0) then
                        R.leash.widened = R.leash.widened + 1
                        return around or anchor, wider
                    end
                end
                return anchor, leash
            end
        end)
        -- A guard posted upstairs stays up and shoots (TowerPost.lua); at a safe base nobody sweeps rooms gun up (SafeBase.lua,
        -- A-Life 1.4).
        if R.towerPost ~= nil then R.towerPost.install() end
        -- ... and gets a line out of a window or an open edge to targets below (TowerShot.lua: until A-Life ships its own).
        if R.towerShot ~= nil then R.towerShot.install() end
        if R.calm ~= nil then R.calm.install() end
        -- No gun raised at the base's own people for their footsteps, nor held on them a second (FriendlyAim.lua, A-Life 1.4).
        if R.friendlyAim ~= nil then R.friendlyAim.install() end
        -- At home, at ease: no sneaking, no hunting lost targets past the fence, no chasing their own noises or clues, no
        -- first-days panic (HomeCalm.lua, A-Life 1.4.5).
        if R.homeCalm ~= nil then R.homeCalm.install() end
        -- At home with nothing sending them out, they fight from inside the base: every combat walk kept within its bounds
        -- (BaseEdge.lua).
        if R.baseEdge ~= nil then R.baseEdge.install() end
        -- Factions with no rule toward ours aren't hostile to them (R.legacyTowardOurs).
        if J.resolve("ProjectALife.RelationLayers") ~= nil then
            J.wrap("residents", "ProjectALife.RelationLayers", "towardFaction", function(original)
                return function(source, target, ...)
                    local word, layer = original(source, target, ...)
                    if not J.enabled("residents") then return word, layer end
                    return R.legacyTowardOurs(word, layer, target)
                end
            end)
        end
        -- Before A-Life's own checks, so it holds with warfare off or friendly factions too.
        J.wrap("residents", "ProjectALife.Relations", "status", function(original)
            return function(source, target, ...)
                if J.enabled("residents") and source ~= nil and target ~= nil then
                    local ok, stance = pcall(R.raidStance, source, target)
                    if ok and stance ~= nil then
                        R.metrics.raiders = R.metrics.raiders + 1
                        return stance
                    end
                end
                return original(source, target, ...)
            end
        end)
    end,
}

if Events ~= nil and Events.EveryOneMinute then
    Events.EveryOneMinute.Add(function()
        if J.enabled("residents") then
            pcall(R.applyOverrides)
            if R.quietSleep ~= nil then pcall(R.quietSleep.install) end
            if R.friendlyAim ~= nil then pcall(R.friendlyAim.install) end
            if R.homeCalm ~= nil then pcall(R.homeCalm.install) end
            if R.baseEdge ~= nil then pcall(R.baseEdge.install) end
            if R.towerShot ~= nil then pcall(R.towerShot.install) end
            pcall(R.leashReport, J.nowMs())
            if R.homeCalm ~= nil and R.homeCalm.report ~= nil then pcall(R.homeCalm.report, J.nowMs()) end
            if R.baseEdge ~= nil then pcall(R.baseEdge.report, J.nowMs()) end
        end
    end)
end

return R
