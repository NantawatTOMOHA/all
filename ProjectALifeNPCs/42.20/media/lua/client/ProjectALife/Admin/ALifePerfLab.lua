require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeHandlers"
ProjectALife = ProjectALife or {}

if ProjectALife.PerfLab ~= nil then return ProjectALife.PerfLab end

local Lab = {
    row = "perflab_enabled",
    fileName = "alife_perf_lab.txt",
    marker = "[ALIFE-PERFLAB]",
    adapters = {},
    config = { zombies = 100, npcs = 8, ringMin = 8, ringMax = 25, npcTiles = 5, squadSize = 8, seed = 1109,
        pool = "law", stance = "friendly", mode = "patrol",
        warmupS = 20, windowS = 90, settleS = 5, sceneRadius = 30, healthAbort = 40, dumpRepeats = 2, pauseMaxS = 10,
        pauseGapMs = 5000, checkMs = 250, haloMs = 15000, spawnPerTick = 10, spawnBudgetMs = 4, factionWaitMs = 10000,
        npcWaitMs = 20000, ghost = true, pinTier = true, baseEnd = true, abortKey = 207, topup = true, histMax = 250,
        noiseFloorPct = 2 },
    ladder = { "BASE", "NO_PROFILER", "LEGACY_COMBAT", "NO_FOOTSTEPS", "NO_FENCE_EXTRAS", "NO_DRIVING", "NO_NEW_TICKS",
        "NPC_ONLY", "ALL_OFF_BUT_BODIES" },
    frameEvents = { "OnTick", "OnTickEvenPaused", "OnZombieUpdate", "OnPlayerUpdate", "OnPreUIDraw", "OnPostUIDraw",
        "OnRenderTick", "OnPostRender" },
    keep = { ALifeHandlersClock = true, ALifeSquareLoad = true, ALifeLoadSafe = true, ALifeAIFence = true },
    npcKeep = { ALifeFireManeuver = true, ALifeModuleBreach = true, ALifeFlankPlan = true, ALifePushPlan = true,
        ALifeCompanionCqb = true, ALifeCompanions = true, ALifeStanceBound = true, ALifeStanceDriver = true,
        ALifeCombatKnee = true, ALifeCombatLean = true, ALifeAnimDrivers = true, ALifeAnimationClient = true,
        ALifeNpcFootsteps = true, ALifeSpeech = true, ALifeGossip = true, ALifeCalmNearNpcs = true, ALifeCheckpoints = true,
        ALifeNightKit = true, ALifeTalkInput = true, ALifeTalkPrompt = true, ALifeUI2Answer = true, ALifeUI2TalkUx = true },
    groups = {
        profiler = { label = "profiler, diagnostics and blackbox sampling",
            rows = { "perf12_live_log", "perf14_alloc_attrib", "perf18_spike_trace", "perf18_outpost_probe",
                "perf21_calm_reasons", "zombiedir_probe", "diag2_*", "blackbox2_*", "carsheli_heli_diag", "radio3_diag",
                "audiofix_diag", "outpostdiag_*" },
            handlers = { "ALifeDiag2", "ALifeMemWatch", "ALifeRamGuard", "ALifeZhpProbe", "ALifeOutfitProbe",
                "ALifeCombatRecorderFlush" },
            knobs = { "profiler", "diaggate", "blackbox" } },
        legacy_combat = { label = "zombie fair targeting, far attract, front sight, notice, shove and hit rows",
            rows = { "target_fair", "zfar_attract", "zvn_sight_front", "combat3_notice", "zombieshove_*", "zombiehit_*" } },
        footsteps = { label = "footsteps quiet guard and probes",
            rows = { "footsteps_player_fix", "audiofix_diag" } },
        fence_extras = { label = "fence aim face, sway, jitter and juggernaut walk",
            rows = { "aimjitter_fix", "aimsway_fix", "jitter2_*", "juggfix_walk", "juggfix_anims", "jugg_heavy_anims" },
            unmapped = { "strafe* (no row)", "protectDue (no row, campfire guard)", "calm skips are savings, see group fence_calm" } },
        fence_calm = { label = "fence calm and lod savings (off costs more)",
            rows = { "perf4_fence_calm", "perf13_aifence2", "perf16_aifence_growth", "perf20_body_lod", "perf22_fence_warm" } },
        driving = { label = "cars, virtual traffic and fleet ticks",
            prefixes = { "ALifeCar", "ALifeDriving", "ALifeVehicleArrival", "ALifeVirtualTraffic" },
            raw = { { "OnTick", "DrivingSeats", "tick" }, { "OnZombieUpdate", "DrivingSeats", "guardCollision" },
                { "OnTick", "CarPowerGuard", "tick" } },
            features = { "NpcCars", "DriveBys" },
            unmapped = { "DrivingBrakeRelease.tick, CrashGuard.tick, CarsZombiePose.tick, SirenSequence.onTick (closures from SafeCall.wrap)" } },
        new_ticks = { label = "per-frame handlers added since 1.4.6",
            handlers = { "ALifeActivityLife", "ALifeAnimDrivers", "ALifeAnimationLab", "ALifeAudioWireClient",
                "ALifeClearModSync", "ALifeCombatKnee", "ALifeCombatLean", "ALifeCombatRecorderFlush", "ALifeDiag2",
                "ALifeDiagGate", "ALifeEndingClient", "ALifeEndingDirector", "ALifeFiesta", "ALifeFollowB", "ALifeGmClient",
                "ALifeGmOrders", "ALifeGmPlace", "ALifeGore", "ALifeHeliCombatClient", "ALifeHeliCombatServer",
                "ALifeHeliFarMark", "ALifeHeliNatural", "ALifeHeliRideClient", "ALifeHeliSpotClient",
                "ALifeHitFloorServerTick", "ALifeHitFloorTick", "ALifeMapCompat", "ALifeMemWatch", "ALifeMenuQuiet",
                "ALifeNightLightLoop", "ALifeNoveltyWalk", "ALifeOutfitProbe", "ALifePhonesClient", "ALifeRadioDirector",
                "ALifeRamGuard", "ALifeRappelNet", "ALifeRenderWatch", "ALifeScratchSound", "ALifeSituations",
                "ALifeStanceBound", "ALifeStanceDriver", "ALifeTaskBoard", "ALifeTaskTalk", "ALifeTestCompanions",
                "ALifeTowerWar", "ALifeVisitLeave", "ALifeZhpProbe" },
            patches = { { "CreatorScreen", "stepSeasonalEvents" } },
            unmapped = { "TalkUi.dragSweep (OnPreUIDraw closure from TalkUi.guarded)" } },
        zombie_side = { label = "zombie side handlers (zombies vanilla)",
            handlers = { "ALifeHordeRelations", "ALifeAnimationLab" },
            raw = { { "OnZombieUpdate", "DrivingSeats", "guardCollision" } } },
        runtime = { label = "runtime tick (decisions, offline, watchdog)",
            patches = { { "Runtime", "tick" } } },
    },
    presets = {
        BASE = { groups = {}, label = "as is" },
        NO_PROFILER = { groups = { "profiler" }, label = "profiler, diagnostics, blackbox sampling off" },
        LEGACY_COMBAT = { groups = { "legacy_combat" }, label = "1.4.6 zombie targeting" },
        NO_FOOTSTEPS = { groups = { "footsteps" }, label = "footsteps guard and probes off" },
        NO_FENCE_EXTRAS = { groups = { "fence_extras" }, label = "fence aim and juggernaut extras off" },
        NO_DRIVING = { groups = { "driving" }, label = "driving ticks off" },
        NO_NEW_TICKS = { groups = { "new_ticks" }, label = "handlers new since 1.4.6 off" },
        NPC_ONLY = { groups = { "legacy_combat", "driving", "new_ticks", "zombie_side" }, allBut = "npc", floor = true,
            label = "only NPC bodies, brains and NPC combat ticks; zombies vanilla" },
        ALL_OFF_BUT_BODIES = { groups = { "driving", "runtime", "zombie_side" }, allBut = "bodies", floor = true,
            label = "only the NPC body update" },
        BASE_END = { groups = {}, label = "as is, again (drift)", baseEnd = true },
    },
    manual = {},
    hooked = {},
    run = nil,
    scene = nil,
    lastLine = nil,
    metrics = { runs = 0, aborts = 0, windows = 0, repeats = 0, scenes = 0, cleans = 0, restoreFaults = 0 },
}
ProjectALife.PerfLab = Lab

function Lab.silent() end

function Lab.nowMs()
    if type(Lab.adapters.nowMs) == "function" then return Lab.adapters.nowMs() end
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Lab.num(value, digits)
    if type(value) ~= "number" or value ~= value then return "na" end
    return string.format("%." .. tostring(digits or 1) .. "f", value)
end

function Lab.say(text)
    Lab.lastLine = text
    print(Lab.marker .. " " .. tostring(text))
end

function Lab.rowOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(Lab.row) == true
end

function Lab.side()
    if type(isServer) == "function" and isServer() == true then return "server" end
    if type(isClient) == "function" and isClient() == true then return "mp_client" end
    return "sp"
end

function Lab.player()
    if type(getSpecificPlayer) == "function" then
        local player = getSpecificPlayer(0)
        if player ~= nil then return player end
    end
    if type(getPlayer) == "function" then return getPlayer() end
    return nil
end

function Lab.allowed(player)
    if Lab.side() == "server" or not Lab.rowOn() then return false end
    local prefs = ProjectALife.MenuPrefs
    if prefs == nil or type(prefs.permitted) ~= "function" then return false end
    if prefs.permitted(player) ~= true then return false end
    if type(prefs.allowed) == "function" then
        if prefs.allowed(player) ~= true then return false end
    elseif type(prefs.diagnostics) ~= "function" or prefs.diagnostics() ~= true then
        return false
    end
    if Lab.side() == "mp_client" then return type(prefs.serverAdmin) == "function" and prefs.serverAdmin(player) == true end
    return true
end

function Lab.module(name)
    local value = ProjectALife[name]
    if type(value) == "table" then return value end
    return nil
end

function Lab.fresh()
    return { rows = {}, rowOrder = {}, entries = {}, entryOrder = {}, raw = {}, patches = {}, features = {}, knobs = {},
        featuresOn = nil, counts = { rows = 0, handlers = 0, raw = 0, patches = 0, features = 0, knobs = 0, muted = 0 },
        missing = {} }
end

Lab.saved = Lab.fresh()

function Lab.rowNames(pattern)
    local lab = ProjectALife.Experiments
    local features = lab ~= nil and lab.features or nil
    local out = {}
    if type(features) ~= "table" then return out end
    if string.sub(pattern, -1) == "*" then
        local prefix = string.sub(pattern, 1, -2)
        for name, row in pairs(features) do
            if type(row) == "table" and string.sub(name, 1, #prefix) == prefix then out[#out + 1] = name end
        end
        table.sort(out)
    elseif type(features[pattern]) == "table" then
        out[1] = pattern
    end
    return out
end

function Lab.offRow(id)
    local row = ProjectALife.Experiments.features[id]
    if type(row) ~= "table" then return false end
    local saved = Lab.saved
    if saved.rows[id] == nil then
        saved.rows[id] = { value = row.enabled }
        saved.rowOrder[#saved.rowOrder + 1] = id
        saved.counts.rows = saved.counts.rows + 1
    end
    row.enabled = false
    return true
end

function Lab.silence(entry)
    local saved = Lab.saved
    if saved.entries[entry] ~= nil then return true end
    if entry.original ~= nil or entry.mutedUntil ~= nil then
        saved.counts.muted = saved.counts.muted + 1
        return false
    end
    saved.entries[entry] = { fn = entry.fn, safe = entry.safe }
    saved.entryOrder[#saved.entryOrder + 1] = entry
    saved.counts.handlers = saved.counts.handlers + 1
    entry.fn, entry.safe = Lab.silent, true
    return true
end

function Lab.eachEntry(visit)
    local handlers = ProjectALife.Handlers
    if handlers == nil or type(handlers.events) ~= "table" then return end
    for index = 1, #Lab.frameEvents do
        local slot = handlers.events[Lab.frameEvents[index]]
        if slot ~= nil then
            for at = 1, slot.count do
                local entry = slot.list[at]
                if entry ~= nil then visit(entry) end
            end
        end
    end
end

function Lab.prefixed(name, prefixes)
    for index = 1, #prefixes do
        local prefix = prefixes[index]
        if string.sub(name, 1, #prefix) == prefix then return true end
    end
    return false
end

function Lab.silenceGroup(group)
    local names = {}
    for index = 1, #(group.handlers or {}) do names[group.handlers[index]] = true end
    local prefixes = group.prefixes or {}
    local hit = {}
    Lab.eachEntry(function(entry)
        local name = tostring(entry.name)
        if names[name] == true or Lab.prefixed(name, prefixes) then
            hit[name] = true
            if Lab.keep[name] ~= true then Lab.silence(entry) end
        end
    end)
    for index = 1, #(group.handlers or {}) do
        local name = group.handlers[index]
        if hit[name] ~= true then Lab.saved.missing["handler:" .. name] = true end
    end
end

function Lab.silenceAllBut(kind)
    Lab.eachEntry(function(entry)
        local name = tostring(entry.name)
        if Lab.keep[name] == true then return end
        if kind == "npc" and Lab.npcKeep[name] == true then return end
        Lab.silence(entry)
    end)
end

function Lab.removeRaw(row)
    local event, holder = row[1], Lab.module(row[2])
    local fn = holder ~= nil and holder[row[3]] or nil
    local source = type(Events) == "table" and Events[event] or nil
    local key = event .. ":" .. row[2] .. "." .. row[3]
    local saved = Lab.saved
    if saved.raw[key] ~= nil then return true end
    if type(fn) ~= "function" or source == nil or type(source.Remove) ~= "function" or type(source.Add) ~= "function" then
        saved.missing["raw:" .. key] = true
        return false
    end
    source.Remove(fn)
    saved.raw[key] = { source = source, fn = fn }
    saved.counts.raw = saved.counts.raw + 1
    return true
end

function Lab.patch(row)
    local holder = Lab.module(row[1])
    local key = row[1] .. "." .. row[2]
    local saved = Lab.saved
    if saved.patches[key] ~= nil then return true end
    if holder == nil or type(holder[row[2]]) ~= "function" then
        saved.missing["patch:" .. key] = true
        return false
    end
    saved.patches[key] = { holder = holder, field = row[2], old = holder[row[2]] }
    holder[row[2]] = Lab.silent
    saved.counts.patches = saved.counts.patches + 1
    return true
end

function Lab.featureOff(name)
    local features = Lab.module("Features")
    local saved = Lab.saved
    if features == nil or type(features.on) ~= "function" then
        saved.missing["feature:" .. name] = true
        return false
    end
    if saved.featuresOn == nil then
        local original = features.on
        saved.featuresOn = original
        saved.featuresWrap = function(asked)
            if Lab.saved.features[asked] == true then return false end
            return original(asked)
        end
        features.on = saved.featuresWrap
    end
    if saved.features[name] ~= true then
        saved.features[name] = true
        saved.counts.features = saved.counts.features + 1
    end
    return true
end

function Lab.knobProfiler()
    local probe = Lab.module("Profiler")
    if probe == nil or type(probe.refresh) ~= "function" then return false end
    local stash = probe.reasons
    local keep = { reasons = stash, setForced = probe.setForced, hold = probe.hold, holder = probe }
    probe.reasons = {}
    probe.setForced = function(reason, flag)
        if flag == true then stash[reason] = true else stash[reason] = nil end
        return false
    end
    probe.hold = function(reason, ms)
        if stash[reason] ~= true then stash[reason] = Lab.nowMs() + (tonumber(ms) or 5000) end
        return false
    end
    probe.refresh(Lab.nowMs())
    return keep
end

function Lab.unknobProfiler(keep)
    local probe = keep.holder
    probe.reasons, probe.setForced, probe.hold = keep.reasons, keep.setForced, keep.hold
    probe.refresh(Lab.nowMs())
end

function Lab.knobDiagGate()
    local gate = Lab.module("DiagGate")
    if gate == nil or type(gate.verdict) ~= "function" then return false end
    local keep = { holder = gate, verdict = gate.verdict }
    gate.verdict = function() return false, "perflab" end
    if type(gate.refresh) == "function" then gate.refresh() end
    return keep
end

function Lab.unknobDiagGate(keep)
    keep.holder.verdict = keep.verdict
    if type(keep.holder.refresh) == "function" then keep.holder.refresh() end
end

function Lab.knobBlackbox()
    local box = Lab.module("BlackBox")
    if box == nil then return false end
    local keep = { holder = box, enabled = box.enabled }
    box.enabled = false
    return keep
end

function Lab.unknobBlackbox(keep)
    keep.holder.enabled = keep.enabled
end

Lab.knobs = {
    profiler = { on = "knobProfiler", off = "unknobProfiler" },
    diaggate = { on = "knobDiagGate", off = "unknobDiagGate" },
    blackbox = { on = "knobBlackbox", off = "unknobBlackbox" },
}

function Lab.knob(name)
    local saved = Lab.saved
    if saved.knobs[name] ~= nil then return true end
    local spec = Lab.knobs[name]
    local keep = spec ~= nil and Lab[spec.on]() or false
    if keep == false then
        saved.missing["knob:" .. name] = true
        return false
    end
    saved.knobs[name] = keep
    saved.knobOrder = saved.knobOrder or {}
    saved.knobOrder[#saved.knobOrder + 1] = name
    saved.counts.knobs = saved.counts.knobs + 1
    return true
end

function Lab.applyGroup(name)
    local group = Lab.groups[name]
    if group == nil then
        Lab.saved.missing["group:" .. tostring(name)] = true
        return false
    end
    for index = 1, #(group.rows or {}) do
        local ids = Lab.rowNames(group.rows[index])
        if #ids == 0 then Lab.saved.missing["row:" .. group.rows[index]] = true end
        for at = 1, #ids do Lab.offRow(ids[at]) end
    end
    Lab.silenceGroup(group)
    for index = 1, #(group.raw or {}) do Lab.removeRaw(group.raw[index]) end
    for index = 1, #(group.patches or {}) do Lab.patch(group.patches[index]) end
    for index = 1, #(group.features or {}) do Lab.featureOff(group.features[index]) end
    for index = 1, #(group.knobs or {}) do Lab.knob(group.knobs[index]) end
    return true
end

function Lab.applyPreset(name)
    local preset = Lab.presets[name]
    if preset == nil and string.sub(tostring(name), 1, 6) == "group:" then
        preset = { groups = { string.sub(name, 7) } }
    end
    if preset == nil then return false end
    for index = 1, #preset.groups do Lab.applyGroup(preset.groups[index]) end
    if preset.allBut ~= nil then Lab.silenceAllBut(preset.allBut) end
    return true
end

function Lab.restoreStep(fn, a, b)
    local ok = pcall(fn, a, b)
    if not ok then Lab.metrics.restoreFaults = Lab.metrics.restoreFaults + 1 end
    return ok
end

function Lab.restoreRow(id, row)
    local live = ProjectALife.Experiments.features[id]
    if type(live) == "table" then live.enabled = row.value end
end

function Lab.restoreEntry(entry, keep)
    if entry.fn == Lab.silent then entry.fn, entry.safe = keep.fn, keep.safe end
end

function Lab.restoreRaw(row)
    row.source.Add(row.fn)
end

function Lab.restorePatch(row)
    if row.holder[row.field] == Lab.silent then row.holder[row.field] = row.old end
end

function Lab.restoreFeatures(saved)
    local features = Lab.module("Features")
    if features ~= nil and features.on == saved.featuresWrap then features.on = saved.featuresOn end
end

function Lab.restoreAll()
    local saved = Lab.saved
    Lab.saved = Lab.fresh()
    local order = saved.knobOrder or {}
    for index = #order, 1, -1 do
        local name = order[index]
        Lab.restoreStep(Lab[Lab.knobs[name].off], saved.knobs[name])
    end
    if saved.featuresOn ~= nil then Lab.restoreStep(Lab.restoreFeatures, saved) end
    for _, row in pairs(saved.patches) do Lab.restoreStep(Lab.restorePatch, row) end
    for _, row in pairs(saved.raw) do Lab.restoreStep(Lab.restoreRaw, row) end
    for index = #saved.entryOrder, 1, -1 do
        local entry = saved.entryOrder[index]
        Lab.restoreStep(Lab.restoreEntry, entry, saved.entries[entry])
    end
    for index = #saved.rowOrder, 1, -1 do
        local id = saved.rowOrder[index]
        Lab.restoreStep(Lab.restoreRow, id, saved.rows[id])
    end
    return saved
end

function Lab.reapplyManual()
    for name, on in pairs(Lab.manual) do
        if on == false then Lab.applyGroup(name) end
    end
end

function Lab.toggle(name, on)
    if Lab.groups[name] == nil then return false, "unknown_group" end
    if Lab.run ~= nil then return false, "run_active" end
    if on == nil then on = Lab.manual[name] == false end
    if on == true then Lab.manual[name] = nil else Lab.manual[name] = false end
    Lab.restoreAll()
    Lab.reapplyManual()
    Lab.setHooks()
    Lab.say("group " .. name .. " " .. (on == true and "on" or "off") .. " " .. Lab.appliedText(Lab.saved))
    return true
end

function Lab.manualOff()
    for _, on in pairs(Lab.manual) do
        if on == false then return true end
    end
    return false
end

function Lab.appliedText(saved)
    local c = saved.counts
    local missing = {}
    for key in pairs(saved.missing) do missing[#missing + 1] = key end
    table.sort(missing)
    local text = "rows=" .. c.rows .. " handlers=" .. c.handlers .. " raw=" .. c.raw .. " patches=" .. c.patches
        .. " features=" .. c.features .. " knobs=" .. c.knobs
    if c.muted > 0 then text = text .. " mutedSkipped=" .. c.muted end
    if #missing > 0 then text = text .. " missing=" .. table.concat(missing, ",") end
    return text
end

function Lab.lcg(state)
    local value = (state * 48271 + 12345) % 2147483647
    return value, value / 2147483647
end

function Lab.healthPct(player)
    if player == nil then return 0 end
    if type(player.getBodyDamage) == "function" then
        local body = player:getBodyDamage()
        if body ~= nil and type(body.getOverallBodyHealth) == "function" then
            local value = tonumber(body:getOverallBodyHealth())
            if value ~= nil then return value end
        end
    end
    if type(player.getHealth) == "function" then
        local value = tonumber(player:getHealth())
        if value ~= nil then return value * 100 end
    end
    return 100
end

function Lab.isDead(player)
    return player == nil or (type(player.isDead) == "function" and player:isDead() == true)
end

function Lab.zombieAlive(zombie)
    if zombie == nil then return false end
    local ok, alive = pcall(function() return zombie:isDead() ~= true and zombie:getCurrentSquare() ~= nil end)
    return ok and alive == true
end

function Lab.sceneSpawnOne(scene)
    local cfg = Lab.config
    local state, u1, u2 = scene.lcg, 0, 0
    state, u1 = Lab.lcg(state)
    state, u2 = Lab.lcg(state)
    scene.lcg = state
    scene.attempts = scene.attempts + 1
    local angle = u1 * 6.2831853
    local reach = cfg.ringMin + u2 * (cfg.ringMax - cfg.ringMin)
    local x = math.floor(scene.cx + math.cos(angle) * reach)
    local y = math.floor(scene.cy + math.sin(angle) * reach)
    local cell = type(getCell) == "function" and getCell() or nil
    local square = cell ~= nil and cell:getGridSquare(x, y, scene.z) or nil
    if square == nil then return false end
    if type(square.TreatAsSolidFloor) == "function" and square:TreatAsSolidFloor() ~= true then return false end
    local ok, list = pcall(addZombiesInOutfit, x, y, scene.z, 1, nil, 50)
    if not ok or list == nil or type(list.size) ~= "function" or list:size() < 1 then return false end
    local zombie = list:get(0)
    if zombie == nil then return false end
    pcall(function() zombie:getModData().ALifePerfLab = scene.id end)
    scene.zombies[#scene.zombies + 1] = zombie
    scene.spots[#scene.spots + 1] = x .. "," .. y
    return true
end

function Lab.sceneAlive(scene)
    local alive = 0
    for index = 1, #scene.zombies do
        if Lab.zombieAlive(scene.zombies[index]) then alive = alive + 1 end
    end
    return alive
end

function Lab.sceneZombies(scene, now)
    local cfg = Lab.config
    if type(addZombiesInOutfit) ~= "function" then
        scene.zombieNote = "no_addZombiesInOutfit"
        return true
    end
    local alive = scene.wantAlive
    if alive == nil then alive = #scene.zombies end
    local made, started = 0, Lab.nowMs()
    while alive + made < cfg.zombies and scene.attempts < scene.maxAttempts and made < cfg.spawnPerTick
            and Lab.nowMs() - started < cfg.spawnBudgetMs do
        if Lab.sceneSpawnOne(scene) then made = made + 1 end
    end
    scene.wantAlive = alive + made
    if alive + made >= cfg.zombies or scene.attempts >= scene.maxAttempts then
        if alive + made < cfg.zombies then scene.zombieNote = "placed=" .. tostring(alive + made) .. " attempts=" .. scene.attempts end
        return true
    end
    return false
end

function Lab.console()
    local console = Lab.module("AdminConsole")
    if console == nil or type(console.spawn) ~= "function" then return nil end
    return console
end

function Lab.sceneNpcs(scene, now)
    local cfg = Lab.config
    if cfg.npcs <= 0 then return true end
    local console = Lab.console()
    if console == nil or type(console.allowed) ~= "function" or console.allowed(0) ~= true then
        scene.npcNote = "npc_refused: admin console not allowed (Diagnostics off?)"
        return true
    end
    if scene.factionsAt == nil then
        scene.factionsAt = now
        if type(console.requestFactions) == "function" then console.requestFactions(0, false) end
    end
    local rows = type(console.factions) == "table" and console.factions.rows or nil
    if (type(rows) ~= "table" or #rows == 0) and now - scene.factionsAt < cfg.factionWaitMs then return false end
    if scene.npcSent ~= true then
        scene.npcSent, scene.npcSentAt = true, now
        Lab.sceneSendNpcs(scene, console, cfg.npcs)
    end
    return Lab.npcsSettled(scene, console, now)
end

function Lab.sceneSendNpcs(scene, console, want)
    local cfg, plan = Lab.config, Lab.module("SpawnPlan")
    if plan == nil then
        scene.npcNote = "npc_refused: no SpawnPlan"
        return
    end
    local cap = math.max(1, math.min(cfg.squadSize, tonumber(plan.LIMITS and plan.LIMITS.count) or 8))
    local squads = math.max(1, math.ceil(want / cap))
    local left = want
    for index = 1, squads do
        local count = math.min(cap, left)
        left = left - count
        local angle = (index - 1) * 6.2831853 / squads
        local spec = plan.defaultSpec()
        spec.kind, spec.count, spec.mode, spec.stance = "squad", count, cfg.mode, cfg.stance
        spec.pool, spec.factionId = cfg.pool, nil
        spec.where, spec.x, spec.y, spec.z = "coords", math.floor(scene.cx + math.cos(angle) * cfg.npcTiles),
            math.floor(scene.cy + math.sin(angle) * cfg.npcTiles), scene.z
        spec.seed = cfg.seed + #scene.requests + 1
        local ok, built = pcall(console.spawn, 0, spec)
        if ok and type(built) == "table" and built.ok == true then
            scene.requests[#scene.requests + 1] = built.requestId
        else
            local why = ok and type(built) == "table" and tostring(built.reason or built.text) or tostring(built)
            scene.npcNote = "npc_refused: " .. why
        end
    end
end

function Lab.npcEntry(console, id)
    if type(console.player) ~= "function" then return nil end
    local state = console.player(0)
    local history = type(state) == "table" and state.history or nil
    if type(history) ~= "table" or type(history.byRequest) ~= "table" then return nil end
    return history.byRequest[id]
end

function Lab.npcsSettled(scene, console, now)
    local open = 0
    for index = 1, #scene.requests do
        local entry = Lab.npcEntry(console, scene.requests[index])
        if entry == nil or entry.state == "sent" or entry.state == "scheduled" then open = open + 1 end
    end
    if open == 0 then return true end
    if now - (scene.npcSentAt or now) >= Lab.config.npcWaitMs then
        scene.npcNote = "npc_timeout open=" .. open
        return true
    end
    return false
end

function Lab.sceneStart()
    local player = Lab.player()
    if not Lab.allowed(player) then return false, "not_allowed" end
    if Lab.side() ~= "sp" then return false, "scene_sp_only" end
    if Lab.scene ~= nil and Lab.scene.state ~= "cleaned" then return false, "scene_exists" end
    if player == nil then return false, "no_player" end
    local cfg = Lab.config
    Lab.metrics.scenes = Lab.metrics.scenes + 1
    Lab.scene = { id = "perflab" .. tostring(cfg.seed) .. "_" .. tostring(Lab.metrics.scenes), state = "spawning",
        cx = math.floor(player:getX()), cy = math.floor(player:getY()), z = math.floor(player:getZ()),
        zombies = {}, spots = {}, requests = {}, attempts = 0, maxAttempts = cfg.zombies * 6, lcg = cfg.seed,
        startedAt = Lab.nowMs() }
    Lab.setHooks()
    Lab.say("scene " .. Lab.scene.id .. " spawning " .. cfg.zombies .. " zombies at " .. cfg.ringMin .. "-" .. cfg.ringMax
        .. " tiles and " .. cfg.npcs .. " NPCs, seed " .. cfg.seed)
    return true
end

function Lab.sceneStep(now)
    local scene = Lab.scene
    if scene == nil or scene.state ~= "spawning" then return true end
    local zombiesDone = scene.zombiesDone == true or Lab.sceneZombies(scene, now)
    scene.zombiesDone = zombiesDone
    local npcsDone = scene.npcsDone == true or Lab.sceneNpcs(scene, now)
    scene.npcsDone = npcsDone
    if zombiesDone and npcsDone then
        scene.state = "ready"
        scene.readyAt = now
        Lab.say("scene ready zombies=" .. #scene.zombies .. " npcRequests=" .. #scene.requests .. " "
            .. tostring(scene.zombieNote or "") .. " " .. tostring(scene.npcNote or ""))
        Lab.setHooks()
        return true
    end
    return false
end

function Lab.topup(now)
    local scene = Lab.scene
    if scene == nil or scene.state ~= "ready" or Lab.config.topup ~= true then return end
    if scene.topAt == now then return end
    scene.topAt = now
    scene.wantAlive = Lab.sceneAlive(scene)
    if scene.wantAlive < Lab.config.zombies then
        scene.attempts, scene.maxAttempts = 0, (Lab.config.zombies - scene.wantAlive) * 6
        scene.topping = true
    end
end

function Lab.topupStep(now)
    local scene = Lab.scene
    if scene == nil or scene.topping ~= true then return end
    if Lab.sceneZombies(scene, now) then scene.topping = false end
end

function Lab.clean()
    if Lab.run ~= nil then return false, "run_active" end
    local guard = Lab.module("OrphanGuard")
    local dropped, undone, tagged = 0, 0, 0
    local scene = Lab.scene
    local seen = {}
    if scene ~= nil then
        for index = 1, #scene.zombies do
            local zombie = scene.zombies[index]
            seen[zombie] = true
            if Lab.zombieAlive(zombie) and guard ~= nil and guard.dropBody(zombie) then dropped = dropped + 1 end
        end
        local console = Lab.console()
        local plan = Lab.module("SpawnPlan")
        for index = 1, #scene.requests do
            local entry = console ~= nil and Lab.npcEntry(console, scene.requests[index]) or nil
            if entry ~= nil and plan ~= nil and plan.undoable(entry) and console.undo(0, entry) then undone = undone + 1 end
        end
        scene.state = "cleaned"
    end
    local cell = type(getCell) == "function" and getCell() or nil
    local list = cell ~= nil and cell:getZombieList() or nil
    if list ~= nil and guard ~= nil then
        for index = list:size() - 1, 0, -1 do
            local zombie = list:get(index)
            local ok, tag = pcall(function() return zombie:getModData().ALifePerfLab end)
            if ok and tag ~= nil and seen[zombie] ~= true and guard.dropBody(zombie) then tagged = tagged + 1 end
        end
    end
    Lab.metrics.cleans = Lab.metrics.cleans + 1
    Lab.setHooks()
    Lab.say("clean dropped=" .. dropped .. " leftoverTagged=" .. tagged .. " npcUndo=" .. undone)
    return true, dropped, undone, tagged
end

function Lab.hookOne(name, fn, want)
    if (Lab.hooked[name] == true) == want then return end
    local event = Events[name]
    if event == nil then return end
    local method = event.Remove
    if want then method = event.Add end
    if type(method) ~= "function" then return end
    method(fn)
    Lab.hooked[name] = want
end

function Lab.setHooks()
    if type(Events) ~= "table" then return end
    local running = Lab.run ~= nil
    local spawning = Lab.scene ~= nil and Lab.scene.state == "spawning"
    Lab.hookOne("OnTick", Lab.tick, running or spawning)
    Lab.hookOne("OnKeyPressed", Lab.onKey, running)
    Lab.hookOne("OnPlayerDeath", Lab.onDeath, running or Lab.manualOff())
    Lab.hookOne("OnSave", Lab.onSave, running)
    Lab.hookOne("OnMainMenuEnter", Lab.onMainMenu, running or Lab.manualOff())
end

function Lab.newWindow(preset, now)
    local cfg = Lab.config
    local acc = Lab.run.acc
    if acc == nil then
        acc = { hist = {} }
        Lab.run.acc = acc
    end
    for index = 1, cfg.histMax do acc.hist[index] = 0 end
    acc.n, acc.sum, acc.max, acc.over33, acc.over50, acc.over100, acc.pausedMs = 0, 0, 0, 0, 0, 0, 0
    acc.preset, acc.startMs, acc.dumps = preset, now, Lab.dumpCount()
    return acc
end

function Lab.dumpCount()
    local box = Lab.module("BlackBox")
    local dumps = box ~= nil and type(box.metrics) == "table" and tonumber(box.metrics.dumps) or 0
    return (Lab.dumpSeen or 0) + (dumps or 0)
end

function Lab.noteDump()
    Lab.dumpSeen = (Lab.dumpSeen or 0) + 1
end

function Lab.spyDumps(flag)
    local box = Lab.module("BlackBox")
    if box == nil then return end
    if flag then
        if Lab.spied ~= nil then return end
        local spied = { holder = box, dumpAll = box.dumpAll, saveReport = box.saveReport }
        if type(spied.dumpAll) == "function" then
            box.dumpAll = function(a, b)
                Lab.noteDump()
                return spied.dumpAll(a, b)
            end
        end
        if type(spied.saveReport) == "function" then
            box.saveReport = function(a, b)
                Lab.noteDump()
                return spied.saveReport(a, b)
            end
        end
        spied.wrapAll, spied.wrapSave = box.dumpAll, box.saveReport
        Lab.spied = spied
    elseif Lab.spied ~= nil then
        local spied = Lab.spied
        if box.dumpAll == spied.wrapAll then box.dumpAll = spied.dumpAll end
        if box.saveReport == spied.wrapSave then box.saveReport = spied.saveReport end
        Lab.spied = nil
    end
end

function Lab.sample(now)
    local run = Lab.run
    local last = run.lastMs
    run.lastMs = now
    if last == nil or now < last then return 0 end
    local gap = now - last
    local paused = type(isGamePaused) == "function" and isGamePaused() == true
    local acc = run.phase == "window" and run.acc or nil
    if paused or gap > Lab.config.pauseGapMs then
        if acc ~= nil then acc.pausedMs = acc.pausedMs + gap end
        return 0
    end
    run.phaseMs = run.phaseMs + gap
    if acc ~= nil then
        acc.n, acc.sum = acc.n + 1, acc.sum + gap
        if gap > acc.max then acc.max = gap end
        if gap > 33 then acc.over33 = acc.over33 + 1 end
        if gap > 50 then acc.over50 = acc.over50 + 1 end
        if gap > 100 then acc.over100 = acc.over100 + 1 end
        local bucket = math.floor(gap) + 1
        if bucket > Lab.config.histMax then bucket = Lab.config.histMax end
        acc.hist[bucket] = acc.hist[bucket] + 1
    end
    return gap
end

function Lab.percentile(acc, fraction)
    if acc.n <= 0 then return 0 end
    local want = math.ceil(acc.n * fraction)
    local seen = 0
    for index = 1, Lab.config.histMax do
        seen = seen + acc.hist[index]
        if seen >= want then return index - 1 end
    end
    return Lab.config.histMax - 1
end

function Lab.counts()
    local zombies, npcs = 0, 0
    local cell = type(getCell) == "function" and getCell() or nil
    local list = cell ~= nil and cell:getZombieList() or nil
    if list ~= nil and type(list.size) == "function" then zombies = list:size() end
    local fence = Lab.module("AIFence")
    if fence ~= nil and type(fence.owned) == "table" then
        for _ in pairs(fence.owned) do npcs = npcs + 1 end
    end
    return math.max(0, zombies - npcs), npcs
end

function Lab.tierName()
    local perf = Lab.module("Perf")
    if perf == nil or type(perf.tier) ~= "function" then return "na" end
    local ok, name = pcall(perf.tier)
    return ok and tostring(name) or "na"
end

function Lab.profilerOpen(now)
    local probe = Lab.module("Profiler")
    if probe == nil or probe.on ~= true or type(probe.resetWindow) ~= "function" then return end
    probe.resetWindow(now)
    Lab.run.probeAt = probe.windowAtMs
end

function Lab.profilerRead(now)
    local probe = Lab.module("Profiler")
    local run = Lab.run
    if probe == nil or probe.on ~= true or run.probeAt == nil or probe.windowAtMs ~= run.probeAt then return nil, nil end
    if type(probe.compose) ~= "function" then return nil, nil end
    local summary = probe.compose(now)
    local mod = 0
    for index = 1, #summary.rows do
        local row = summary.rows[index]
        if row.unit == "f" and row.nested ~= true then mod = mod + (tonumber(row.perSec) or 0) end
    end
    local hnd = 0
    for index = 1, #(summary.handlers or {}) do hnd = hnd + (tonumber(summary.handlers[index].perSec) or 0) end
    probe.resetWindow(now)
    run.probeAt = nil
    return mod, hnd
end

function Lab.closeWindow(now)
    local run = Lab.run
    local acc = run.acc
    local okRead, mod, hnd = pcall(Lab.profilerRead, now)
    if not okRead then mod, hnd = nil, nil end
    local zombies, npcs = Lab.counts()
    local result = { preset = acc.preset, n = acc.n, sum = acc.sum, max = acc.max, over33 = acc.over33,
        over50 = acc.over50, over100 = acc.over100, pausedMs = acc.pausedMs, startMs = acc.startMs, endMs = now,
        midAt = (acc.startMs + now) / 2, mod = mod, hnd = hnd, zombies = zombies, npcs = npcs, tier = Lab.tierName(),
        applied = Lab.appliedText(Lab.saved), repeats = run.repeats }
    result.frameMs = acc.n > 0 and acc.sum / acc.n or 0
    result.fpsAvg = result.frameMs > 0 and 1000 / result.frameMs or 0
    result.fpsMin = acc.max > 0 and 1000 / acc.max or 0
    result.p95, result.p99 = Lab.percentile(acc, 0.95), Lab.percentile(acc, 0.99)
    result.dumped = Lab.dumpCount() ~= acc.dumps
    result.pausedOut = acc.pausedMs > Lab.config.pauseMaxS * 1000
    result.valid = acc.n > 0 and not result.dumped and not result.pausedOut
    Lab.metrics.windows = Lab.metrics.windows + 1
    return result
end

function Lab.startRun(list)
    local player = Lab.player()
    if not Lab.allowed(player) then return false, "not_allowed" end
    if Lab.run ~= nil then return false, "run_active" end
    if player == nil then return false, "no_player" end
    local cfg = Lab.config
    local names = {}
    for index = 1, #(list or Lab.ladder) do names[#names + 1] = (list or Lab.ladder)[index] end
    if cfg.baseEnd == true and names[1] == "BASE" then names[#names + 1] = "BASE_END" end
    for index = 1, #names do
        local name = names[index]
        if Lab.presets[name] == nil and not (string.sub(name, 1, 6) == "group:" and Lab.groups[string.sub(name, 7)] ~= nil) then
            return false, "unknown_preset:" .. tostring(name)
        end
    end
    Lab.restoreAll()
    Lab.manual = {}
    Lab.metrics.runs = Lab.metrics.runs + 1
    local now = Lab.nowMs()
    Lab.run = { list = names, index = 0, phase = "scene", phaseMs = 0, results = {}, repeats = 0,
        startedMs = now, cx = player:getX(), cy = player:getY(), checkAt = 0, haloAt = 0, side = Lab.side(),
        diag = Lab.diagText(), build = Lab.buildText() }
    Lab.dumpSeen = 0
    Lab.spyDumps(true)
    local okFreeze, freezeErr = pcall(Lab.freeze, player)
    if not okFreeze then
        Lab.finish("freeze_error: " .. tostring(freezeErr))
        return false, "freeze_error"
    end
    if Lab.scene == nil or Lab.scene.state == "cleaned" then
        if Lab.side() == "sp" then
            local ok, why = Lab.sceneStart()
            if not ok then Lab.run.sceneNote = why end
        else
            Lab.run.sceneNote = "scene_sp_only"
        end
    end
    Lab.setHooks()
    Lab.say("run started: " .. table.concat(names, ",") .. " window " .. cfg.windowS .. " s, warm-up " .. cfg.warmupS
        .. " s, End aborts")
    return true
end

function Lab.freeze(player)
    local run, cfg = Lab.run, Lab.config
    local perf = Lab.module("Perf")
    if cfg.pinTier == true and perf ~= nil and type(perf.pin) == "function" then
        run.pin = { had = true, value = perf.apiPin }
        perf.pin(tonumber(perf.index) or 1)
    end
    local probe = Lab.module("Profiler")
    if probe ~= nil then
        run.probeWindow = probe.windowMs
        probe.windowMs = 1000000000
    end
    if cfg.ghost == true and Lab.side() == "sp" and type(player.setGhostMode) == "function" and type(player.isGhostMode) == "function" then
        run.ghost = { player = player, value = player:isGhostMode() == true }
        player:setGhostMode(true)
    end
end

function Lab.thaw()
    local run = Lab.run
    if run.ghost ~= nil then pcall(run.ghost.player.setGhostMode, run.ghost.player, run.ghost.value) end
    local perf = Lab.module("Perf")
    if run.pin ~= nil and perf ~= nil then perf.apiPin = run.pin.value end
    local probe = Lab.module("Profiler")
    if probe ~= nil and run.probeWindow ~= nil then
        probe.windowMs = run.probeWindow
        if type(probe.resetWindow) == "function" and probe.on == true then probe.resetWindow(Lab.nowMs()) end
    end
end

function Lab.diagText()
    local prefs = Lab.module("MenuPrefs")
    local on = prefs ~= nil and type(prefs.diagnostics) == "function" and prefs.diagnostics() == true
    local probe = Lab.module("Profiler")
    return "diagnostics=" .. tostring(on) .. " profiler=" .. tostring(probe ~= nil and probe.on == true)
end

function Lab.buildText()
    local log = Lab.module("PerfLog")
    if log ~= nil and type(log.buildText) == "function" then
        local ok, text = pcall(log.buildText)
        if ok then return tostring(text) end
    end
    return "unknown"
end

function Lab.enter(phase, now)
    local run = Lab.run
    run.phase, run.phaseMs, run.phaseAt = phase, 0, now
end

function Lab.nextPreset(now)
    local run = Lab.run
    run.index = run.index + 1
    run.repeats = 0
    if run.index > #run.list then return Lab.finish(nil) end
    Lab.beginSettle(now)
end

function Lab.beginSettle(now)
    local run = Lab.run
    Lab.restoreAll()
    Lab.applyPreset(run.list[run.index])
    Lab.topup(now)
    Lab.enter("settle", now)
end

function Lab.beginWindow(now)
    Lab.enter("window", now)
    Lab.newWindow(Lab.run.list[Lab.run.index], now)
    Lab.profilerOpen(now)
end

function Lab.endWindow(now)
    local run = Lab.run
    local result = Lab.closeWindow(now)
    if not result.valid and run.repeats < Lab.config.dumpRepeats then
        run.repeats = run.repeats + 1
        Lab.metrics.repeats = Lab.metrics.repeats + 1
        Lab.say("window " .. result.preset .. " repeated (" .. (result.dumped and "dump" or "pause") .. ")")
        Lab.enter("settle", now)
        return
    end
    run.results[#run.results + 1] = result
    Lab.nextPreset(now)
end

function Lab.safety(now)
    local run = Lab.run
    if now < run.checkAt then return nil end
    run.checkAt = now + Lab.config.checkMs
    local player = Lab.player()
    if Lab.isDead(player) then return "player_dead" end
    local health = Lab.healthPct(player)
    if health < Lab.config.healthAbort then return "health_" .. math.floor(health) end
    local dx, dy = player:getX() - run.cx, player:getY() - run.cy
    local radius = Lab.config.sceneRadius
    if dx * dx + dy * dy > radius * radius then return "left_scene" end
    if run.reghost == true and run.ghost ~= nil then
        run.reghost = nil
        pcall(run.ghost.player.setGhostMode, run.ghost.player, true)
    end
    return nil
end

function Lab.halo(now)
    local run = Lab.run
    if now < run.haloAt then return end
    run.haloAt = now + Lab.config.haloMs
    local name = run.list[run.index] or "warm-up"
    local left = 0
    if run.phase == "window" then left = Lab.config.windowS - run.phaseMs / 1000 end
    local text = "Perf lab: " .. tostring(name) .. " " .. math.max(0, run.index) .. "/" .. #run.list .. " " .. run.phase
        .. (run.phase == "window" and (" " .. math.floor(left) .. " s left") or "") .. ", End aborts"
    local player = Lab.player()
    if player ~= nil and type(player.setHaloNote) == "function" then pcall(player.setHaloNote, player, text, 200, 220, 255, 300) end
end

function Lab.step(now)
    local run = Lab.run
    if run == nil then
        Lab.sceneStep(now)
        return
    end
    Lab.sample(now)
    local why = Lab.safety(now)
    if why ~= nil then return Lab.finish(why) end
    Lab.halo(now)
    local cfg = Lab.config
    if run.phase == "scene" then
        if Lab.sceneStep(now) then Lab.enter("warmup", now) end
    elseif run.phase == "warmup" then
        if run.phaseMs >= cfg.warmupS * 1000 then Lab.nextPreset(now) end
    elseif run.phase == "settle" then
        Lab.topupStep(now)
        if run.phaseMs >= cfg.settleS * 1000 and not (Lab.scene ~= nil and Lab.scene.topping == true) then Lab.beginWindow(now) end
    elseif run.phase == "window" then
        if run.phaseMs >= cfg.windowS * 1000 then Lab.endWindow(now) end
    end
end

function Lab.tick()
    local now = Lab.nowMs()
    local ok, err = pcall(Lab.step, now)
    if not ok then
        if Lab.run ~= nil then
            Lab.finish("error: " .. tostring(err))
        else
            if Lab.scene ~= nil and Lab.scene.state == "spawning" then Lab.scene.state = "failed" end
            Lab.setHooks()
            Lab.say("scene error: " .. tostring(err))
        end
    end
end

function Lab.onKey(key)
    if Lab.run ~= nil and key == Lab.config.abortKey then Lab.finish("abort_key") end
end

function Lab.onDeath(player)
    if Lab.run ~= nil then
        Lab.finish("death")
        return
    end
    Lab.manual = {}
    Lab.restoreAll()
    Lab.setHooks()
end

function Lab.onMainMenu()
    if Lab.run ~= nil then
        Lab.finish("main_menu")
    else
        Lab.manual = {}
        Lab.restoreAll()
    end
    Lab.scene = nil
    Lab.setHooks()
end

function Lab.onSave()
    local run = Lab.run
    if run ~= nil and run.ghost ~= nil then
        pcall(run.ghost.player.setGhostMode, run.ghost.player, run.ghost.value)
        run.reghost = true
    end
end

function Lab.abort(reason)
    if Lab.run == nil then return false end
    Lab.finish(reason or "abort_command")
    return true
end

function Lab.finish(reason)
    local run = Lab.run
    if run == nil then return end
    if reason ~= nil and run.phase == "window" and run.acc ~= nil then
        local okPart, partial = pcall(Lab.closeWindow, Lab.nowMs())
        if okPart and type(partial) == "table" then
            partial.valid, partial.aborted = false, true
            run.results[#run.results + 1] = partial
        end
    end
    Lab.restoreAll()
    pcall(Lab.spyDumps, false)
    pcall(Lab.thaw)
    run.aborted = reason
    run.endedMs = Lab.nowMs()
    if reason ~= nil then Lab.metrics.aborts = Lab.metrics.aborts + 1 end
    Lab.run = nil
    if Lab.scene ~= nil and Lab.scene.state == "spawning" then Lab.scene.state = "stopped" end
    pcall(Lab.setHooks)
    local okRank, ranking = pcall(Lab.rank, run.results)
    if not okRank then ranking = { rows = {}, verdict = "verdict: ranking failed: " .. tostring(ranking) } end
    run.ranking = ranking
    local okText, text = pcall(Lab.report, run, ranking)
    if not okText then text = "# alife_perf_lab v1 report failed: " .. tostring(text) .. "\naborted: " .. tostring(reason) .. "\n" end
    local wrote = Lab.write(text)
    Lab.last = { verdict = ranking.verdict, aborted = reason, windows = #run.results, wrote = wrote }
    Lab.lastRun = run
    Lab.say((reason ~= nil and ("run aborted: " .. reason) or "run done") .. "; " .. ranking.verdict
        .. "; file " .. Lab.fileName .. (wrote and "" or " (write failed)"))
    local player = Lab.player()
    if player ~= nil and type(player.setHaloNote) == "function" then
        pcall(player.setHaloNote, player, "Perf lab " .. (reason ~= nil and "aborted" or "done") .. ": send Zomboid/Lua/" .. Lab.fileName,
            200, 255, 200, 600)
    end
    return run
end

function Lab.baseAt(base0, base1, result)
    if base1 == nil or base1.midAt == base0.midAt then return base0.frameMs, base0.fpsMin, base0.mod end
    local f = (result.midAt - base0.midAt) / (base1.midAt - base0.midAt)
    local frame = base0.frameMs + (base1.frameMs - base0.frameMs) * f
    local low = base0.fpsMin + (base1.fpsMin - base0.fpsMin) * f
    local mod = nil
    if type(base0.mod) == "number" and type(base1.mod) == "number" then mod = base0.mod + (base1.mod - base0.mod) * f end
    return frame, low, mod
end

function Lab.rank(results)
    local base0, base1 = nil, nil
    for index = 1, #results do
        local r = results[index]
        if r.valid and r.preset == "BASE" and base0 == nil then base0 = r end
        if r.valid and r.preset == "BASE_END" then base1 = r end
    end
    local out = { rows = {}, verdict = "verdict: no valid BASE window, nothing ranked", noise = nil }
    if base0 == nil then return out end
    local noise = Lab.config.noiseFloorPct / 100 * base0.frameMs
    out.noise, out.base = noise, base0
    if base1 ~= nil then
        out.drift = "drift: BASE_END " .. Lab.num(base1.frameMs - base0.frameMs, 2) .. " ms/frame vs BASE over "
            .. Lab.num((base1.midAt - base0.midAt) / 60000, 1) .. " min (deltas below are corrected for it)"
    end
    for index = 1, #results do
        local r = results[index]
        if r.valid and r.preset ~= "BASE" and r.preset ~= "BASE_END" then
            local frame, low, mod = Lab.baseAt(base0, base1, r)
            local row = { preset = r.preset, delta = r.frameMs - frame, pct = frame > 0 and (r.frameMs - frame) / frame * 100 or 0,
                dMin = r.fpsMin - low, floor = Lab.presets[r.preset] ~= nil and Lab.presets[r.preset].floor == true }
            if type(mod) == "number" and type(r.mod) == "number" then row.dMod = r.mod - mod end
            out.rows[#out.rows + 1] = row
        end
    end
    table.sort(out.rows, function(a, b)
        if a.delta ~= b.delta then return a.delta < b.delta end
        return a.preset < b.preset
    end)
    local top = {}
    for index = 1, #out.rows do
        local row = out.rows[index]
        if not row.floor and -row.delta > noise and #top < 3 then
            top[#top + 1] = row.preset .. " " .. Lab.num(row.delta, 2) .. " ms/frame (" .. Lab.num(row.pct, 1) .. "%)"
        end
    end
    if #top > 0 then
        out.verdict = "verdict: top culprits " .. table.concat(top, ", ") .. "; noise " .. Lab.num(noise, 2) .. " ms/frame"
    else
        out.verdict = "verdict: no family preset beats the noise band (" .. Lab.num(noise, 2) .. " ms/frame); see the floors"
    end
    return out
end

function Lab.resultLine(r)
    local preset = Lab.presets[r.preset]
    local state = r.valid and "valid" or (r.aborted and "aborted" or (r.dumped and "dump_invalid" or "pause_invalid"))
    return "[" .. tostring(r.preset) .. "] " .. state .. " frames=" .. r.n .. " fpsAvg=" .. Lab.num(r.fpsAvg, 1)
        .. " fpsMin=" .. Lab.num(r.fpsMin, 1) .. " frameMs=" .. Lab.num(r.frameMs, 2) .. " p95=" .. r.p95 .. " p99=" .. r.p99
        .. " gapMax=" .. Lab.num(r.max, 0) .. " over33=" .. r.over33 .. " over50=" .. r.over50 .. " over100=" .. r.over100
        .. " mod=" .. (type(r.mod) == "number" and (Lab.num(r.mod, 1) .. "ms/s(" .. Lab.num(r.mod / 10, 1) .. "%)") or "na")
        .. " hnd=" .. (type(r.hnd) == "number" and Lab.num(r.hnd, 1) or "na") .. " zed=" .. r.zombies .. " npc=" .. r.npcs
        .. " tier=" .. tostring(r.tier) .. " repeats=" .. r.repeats .. " pausedMs=" .. Lab.num(r.pausedMs, 0)
        .. "\n  " .. tostring(preset ~= nil and preset.label or r.preset) .. ": " .. tostring(r.applied)
end

function Lab.report(run, ranking)
    local cfg = Lab.config
    local lines = { "# alife_perf_lab v1 build=" .. tostring(run.build) .. " side=" .. tostring(run.side) .. " " .. tostring(run.diag)
        .. " zombies=" .. cfg.zombies .. " npcs=" .. cfg.npcs .. " ring=" .. cfg.ringMin .. "-" .. cfg.ringMax .. " seed=" .. cfg.seed
        .. " window=" .. cfg.windowS .. "s warmup=" .. cfg.warmupS .. "s settle=" .. cfg.settleS .. "s ghost=" .. tostring(cfg.ghost)
        .. " pinTier=" .. tostring(cfg.pinTier) }
    if run.side ~= "sp" then lines[#lines + 1] = "# mp client: only this client's rows and handlers were switched; the server kept its own" end
    if run.sceneNote ~= nil then lines[#lines + 1] = "# scene: " .. tostring(run.sceneNote) end
    local scene = Lab.scene
    if scene ~= nil then
        lines[#lines + 1] = "# scene " .. tostring(scene.id) .. " zombiesPlaced=" .. #scene.zombies .. " npcRequests=" .. #scene.requests
            .. " " .. tostring(scene.zombieNote or "") .. " " .. tostring(scene.npcNote or "")
    end
    for index = 1, #run.results do lines[#lines + 1] = Lab.resultLine(run.results[index]) end
    lines[#lines + 1] = "== ranking: delta vs BASE (drift-corrected between BASE and BASE_END), negative = cheaper"
    if ranking.drift ~= nil then lines[#lines + 1] = ranking.drift end
    for index = 1, #ranking.rows do
        local row = ranking.rows[index]
        lines[#lines + 1] = index .. ". " .. row.preset .. (row.floor and " (floor)" or "") .. " " .. Lab.num(row.delta, 2) .. " ms/frame ("
            .. Lab.num(row.pct, 1) .. "%) minFps " .. Lab.num(row.dMin, 1) .. " mod " .. (row.dMod ~= nil and (Lab.num(row.dMod, 1) .. " ms/s") or "na")
    end
    lines[#lines + 1] = ranking.verdict
    lines[#lines + 1] = "aborted: " .. tostring(run.aborted or "no")
    lines[#lines + 1] = "restoreFaults: " .. Lab.metrics.restoreFaults
    return table.concat(lines, "\n") .. "\n"
end

function Lab.write(text)
    if type(Lab.adapters.writer) == "function" then return Lab.adapters.writer(Lab.fileName, text) == true end
    if type(getFileWriter) ~= "function" then return false end
    local ok, writer = pcall(getFileWriter, Lab.fileName, true, false)
    if not ok or writer == nil then return false end
    local wrote = pcall(writer.write, writer, text)
    pcall(writer.close, writer)
    return wrote == true
end

function Lab.boxText()
    local run, last = Lab.run, Lab.last
    local m = Lab.metrics
    local text = "runs=" .. m.runs .. " aborts=" .. m.aborts .. " windows=" .. m.windows .. " repeats=" .. m.repeats
        .. " scenes=" .. m.scenes .. " cleans=" .. m.cleans .. " restoreFaults=" .. m.restoreFaults
    if run ~= nil then text = text .. " running=" .. tostring(run.list[run.index] or run.phase) end
    if Lab.manualOff() then text = text .. " manual=" .. Lab.appliedText(Lab.saved) end
    if last ~= nil then text = text .. " last=" .. tostring(last.aborted or "done") .. " " .. tostring(last.verdict) end
    return text
end

function Lab.boxLines(add)
    if Lab.metrics.runs == 0 and Lab.metrics.scenes == 0 and not Lab.manualOff() then return end
    add("perf_lab", Lab.boxText())
end

function Lab.status()
    local run = Lab.run
    if run == nil then return "Perf lab idle; " .. Lab.boxText() end
    return "Perf lab " .. tostring(run.list[run.index] or run.phase) .. " " .. run.index .. "/" .. #run.list .. " " .. run.phase
end

function Lab.configure(values)
    if Lab.run ~= nil or type(values) ~= "table" then return false end
    for key, value in pairs(values) do
        if Lab.config[key] ~= nil and type(Lab.config[key]) == type(value) then Lab.config[key] = value end
    end
    return true
end

function Lab.menuStart()
    local ok, why = Lab.startRun(nil)
    if not ok then Lab.say("start refused: " .. tostring(why)) end
end

function Lab.menuScene()
    local ok, why = Lab.sceneStart()
    if not ok then Lab.say("scene refused: " .. tostring(why)) end
end

function Lab.menuClean()
    local ok, why = Lab.clean()
    if not ok then Lab.say("clean refused: " .. tostring(why)) end
end

function Lab.menuToggle(name)
    local ok, why = Lab.toggle(name, nil)
    if not ok then Lab.say("toggle refused: " .. tostring(why)) end
end

function Lab.menuStatus()
    Lab.say(Lab.status())
end

function Lab.menuOff()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("diag_menu_min") == true
end

function Lab.onMenu(playerNum, context, worldobjects, test)
    if test == true or context == nil or not Lab.rowOn() then return end
    if Lab.menuOff() then return end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum or 0) or nil
    if not Lab.allowed(player) or type(context.addOption) ~= "function" or type(context.getNew) ~= "function" then return end
    local root = context:addOption("A-Life perf lab")
    local menu = context:getNew(context)
    context:addSubMenu(root, menu)
    if Lab.run ~= nil then
        menu:addOption("Abort run (End key)", "abort_menu", Lab.abort)
        menu:addOption("Status", nil, Lab.menuStatus)
        return
    end
    local cfg = Lab.config
    local minutes = math.ceil((cfg.warmupS + (#Lab.ladder + 1) * (cfg.windowS + cfg.settleS)) / 60)
    menu:addOption("Start run (about " .. minutes .. " min)", nil, Lab.menuStart)
    menu:addOption("Spawn scene (" .. cfg.zombies .. " zombies, " .. cfg.npcs .. " NPCs)", nil, Lab.menuScene)
    menu:addOption("Clean scene", nil, Lab.menuClean)
    menu:addOption("Status", nil, Lab.menuStatus)
    local groupRoot = menu:addOption("Switch a group off or on")
    local groups = menu:getNew(menu)
    menu:addSubMenu(groupRoot, groups)
    local names = {}
    for name in pairs(Lab.groups) do names[#names + 1] = name end
    table.sort(names)
    for index = 1, #names do
        local name = names[index]
        groups:addOption(name .. (Lab.manual[name] == false and " (off)" or " (on)"), name, Lab.menuToggle)
    end
end

if type(Events) == "table" and Events.OnFillWorldObjectContextMenu ~= nil and type(Events.OnFillWorldObjectContextMenu.Add) == "function" then
    Events.OnFillWorldObjectContextMenu.Add(Lab.onMenu)
end

return Lab
