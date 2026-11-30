require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Actions = {
    list = {},
    index = {},
    maxFavourites = 8,
    maxResults = 40,
    metrics = { registered = 0, rejected = 0, searches = 0 },
}
ProjectALife.AdminActions = Actions

Actions.TABS = {
    { id = "overview", title = "HOME", order = 5, tip = "Status, quick actions, recent spawns" },
    { id = "spawn", title = "SPAWN", order = 10, tip = "Full spawn form" },
    { id = "world", title = "WORLD", order = 30, tip = "Raids, support, visits, outposts" },
    { id = "more", title = "MORE", order = 90, tip = "Census, reputation, logs, options, tools" },
    { id = "population", title = "NPCS", order = 20, group = "more", tip = "Census, squads, nearest NPCs" },
    { id = "cars", title = "CARS", order = 25, group = "more", tip = "Spawn NPC cars, send them, watch them" },
    { id = "reputation", title = "REPUTATION", order = 40, group = "more", tip = "Yours and per faction" },
    { id = "diagnostics", title = "DIAGNOSTICS", order = 50, group = "more", tip = "Health, bug-report dumps, errors, logs" },
    { id = "settings", title = "OPTIONS", order = 60, group = "more", tip = "Every sandbox option, read only" },
    { id = "cleanup", title = "CLEANUP", order = 70, group = "more", tip = "Scan and remove leftovers" },
    { id = "tools", title = "TOOLS", order = 80, group = "more", tip = "Test events, spawn stages, base visits, logging" },
}

Actions.RISK = {
    safe = "Safe. Reads state or changes only your screen.",
    caution = "Changes the live world. Can be undone or wears off.",
    danger = "Destructive. Asks first.",
}

Actions.RISK_ORDER = { safe = 1, caution = 2, danger = 3 }

Actions.SCOPES = {
    server = "Runs on the server. Needs an admin in multiplayer.",
    client = "Runs on this computer. Needs the Diagnostics option.",
}

local function ok(value) return type(value) == "string" and value ~= "" end

function Actions.tab(id)
    for _, row in ipairs(Actions.TABS) do
        if row.id == id then return row end
    end
    return nil
end

function Actions.register(spec)
    if type(spec) ~= "table" or not ok(spec.id) or not ok(spec.label) or not ok(spec.tip)
            or Actions.tab(spec.tab) == nil or Actions.RISK[spec.risk] == nil
            or Actions.SCOPES[spec.scope] == nil then
        Actions.metrics.rejected = Actions.metrics.rejected + 1
        return false, "action_invalid"
    end
    if spec.scope == "server" and not ok(spec.command) then
        Actions.metrics.rejected = Actions.metrics.rejected + 1
        return false, "action_command_missing"
    end
    if spec.scope == "client" and not ok(spec.client) then
        Actions.metrics.rejected = Actions.metrics.rejected + 1
        return false, "action_handler_missing"
    end
    local existing = Actions.index[spec.id]
    if existing ~= nil then
        for position, row in ipairs(Actions.list) do
            if row == existing then Actions.list[position] = spec end
        end
    else
        Actions.list[#Actions.list + 1] = spec
        Actions.metrics.registered = Actions.metrics.registered + 1
    end
    Actions.index[spec.id] = spec
    return true
end

function Actions.get(id)
    return Actions.index[id]
end

function Actions.forTab(tabId)
    local rows = {}
    for _, spec in ipairs(Actions.list) do
        if spec.tab == tabId then rows[#rows + 1] = spec end
    end
    return rows
end

function Actions.words(query)
    local words = {}
    for word in string.gmatch(string.lower(tostring(query or "")), "[^%s]+") do
        words[#words + 1] = word
    end
    return words
end

function Actions.haystack(spec)
    local tab = Actions.tab(spec.tab)
    return string.lower(table.concat({ spec.id, spec.label, spec.tip, spec.keywords or "",
        tab and (tab.title .. " " .. tab.id) or "", spec.risk }, " "))
end

function Actions.match(spec, query)
    local words = Actions.words(query)
    if #words == 0 then return true end
    local text = Actions.haystack(spec)
    for _, word in ipairs(words) do
        if string.find(text, word, 1, true) == nil then return false end
    end
    return true
end

function Actions.search(query, limit)
    Actions.metrics.searches = Actions.metrics.searches + 1
    local found = {}
    local cap = math.floor(tonumber(limit) or Actions.maxResults)
    for _, spec in ipairs(Actions.list) do
        if Actions.match(spec, query) then
            found[#found + 1] = spec
            if #found >= cap then break end
        end
    end
    return found
end

function Actions.access(context)
    context = type(context) == "table" and context or {}
    local client = context.isClient == true
    if not client then
        return { role = "SP", ok = true, text = "SP" }
    end
    if context.isAdmin == true then
        if context.isCoopHost == true then return { role = "HOST", ok = true, text = "HOST" } end
        return { role = "ADMIN", ok = true, text = "ADMIN" }
    end
    return { role = "NONE", ok = false, text = "NO ACCESS" }
end

function Actions.allowed(spec, context)
    local access = Actions.access(context)
    if not access.ok then return false, "admin_required" end
    if type(spec) == "table" and spec.scope == "client" and context ~= nil
            and context.diagnostics ~= true then
        return false, "diagnostics_disabled"
    end
    return true
end

function Actions.tooltip(spec, context)
    if type(spec) ~= "table" then return "" end
    local lines = { spec.label .. "  -  " .. spec.tip }
    local scope = spec.scope == "server" and "SERVER" or "THIS PC"
    lines[#lines + 1] = "Risk: " .. string.upper(tostring(spec.risk)) .. (ok(spec.confirm) and ", asks first" or "") .. "  /  " .. scope
    if ok(spec.riskNote) then lines[#lines + 1] = spec.riskNote end
    if context ~= nil then
        local access = Actions.access(context)
        lines[#lines + 1] = "You are: " .. access.text
    end
    return table.concat(lines, "\n")
end

function Actions.normalizeFavourites(list)
    local result, seen = {}, {}
    for _, id in ipairs(type(list) == "table" and list or {}) do
        if type(id) == "string" and Actions.index[id] ~= nil and not seen[id] then
            seen[id] = true
            result[#result + 1] = id
            if #result >= Actions.maxFavourites then break end
        end
    end
    return result
end

function Actions.isFavourite(list, id)
    for _, value in ipairs(type(list) == "table" and list or {}) do
        if value == id then return true end
    end
    return false
end

function Actions.toggleFavourite(list, id)
    if Actions.index[id] == nil then return list, false, "unknown_action" end
    local result, removed = {}, false
    for _, value in ipairs(type(list) == "table" and list or {}) do
        if value == id then removed = true else result[#result + 1] = value end
    end
    if removed then return result, true, "unpinned" end
    if #result >= Actions.maxFavourites then return result, false, "toolbar_full" end
    result[#result + 1] = id
    return result, true, "pinned"
end

function Actions.encodeFavourites(list)
    local lines = {}
    for _, id in ipairs(Actions.normalizeFavourites(list)) do lines[#lines + 1] = "fav = " .. id end
    return table.concat(lines, "\n")
end

function Actions.decodeFavourites(text)
    local ids = {}
    for line in string.gmatch(tostring(text or "") .. "\n", "([^\n]*)\n") do
        local id = string.match(line, "^%s*fav%s*=%s*([%w_%.%-:]+)%s*$")
        if id ~= nil then ids[#ids + 1] = id end
    end
    return Actions.normalizeFavourites(ids)
end

local function add(tab, id, label, tip, risk, scope, extra)
    local spec = { id = id, tab = tab, label = label, tip = tip, risk = risk, scope = scope }
    for key, value in pairs(extra or {}) do spec[key] = value end
    local registered, reason = Actions.register(spec)
    if not registered then error("admin action " .. tostring(id) .. ": " .. tostring(reason)) end
    return spec
end
Actions.add = add

add("spawn", "spawn.go", "Spawn", "Send the form",
    "caution", "client", { client = "spawnNow", keywords = "create npc squad deploy go",
        riskNote = "Adds NPCs or objects to the live world. Use Undo last batch to remove exactly what it made." })
add("spawn", "spawn.preview", "Preview", "Check roster and square",
    "safe", "client", { client = "spawnPreview", keywords = "check roster square refusal" })
add("spawn", "spawn.undoLast", "Undo last spawn", "Remove the last batch",
    "caution", "client", { client = "spawnUndoLast", keywords = "despawn remove last batch",
        riskNote = "Removes only that batch. NPCs that were killed or already looted are gone either way." })
add("spawn", "spawn.undoAll", "Undo all my spawns", "Remove everything you spawned",
    "danger", "client", { client = "spawnUndoAll", confirm = "Remove every NPC and object you spawned from this console?",
        keywords = "despawn undo all mine clean" })
local presetRisk, presetNote = "safe", nil
if ProjectALife.Experiments ~= nil and ProjectALife.Experiments.enabled("audfix_a12_preset_risk") == true then
    presetRisk = "caution"
    presetNote = "Adds NPCs to the live world. Use Undo last batch to remove exactly what it made."
end
add("spawn", "spawn.preset.test_squad", "Test squad", "3 hostile soldiers ahead",
    presetRisk, "client", { client = "spawnPreset:test_squad", keywords = "quick preset hostile military ahead", riskNote = presetNote })
add("spawn", "spawn.preset.medic", "Friendly medic", "One medic at your position",
    presetRisk, "client", { client = "spawnPreset:medic", keywords = "quick preset friendly medic here", riskNote = presetNote })
add("spawn", "spawn.preset.raid", "Raid preset", "Full raid on you",
    presetRisk, "client", { client = "spawnPreset:raid", keywords = "quick preset raid attack", riskNote = presetNote })
add("spawn", "spawn.preset.visitor", "Visitor preset", "Visitor at your base",
    presetRisk, "client", { client = "spawnPreset:visitor", keywords = "quick preset visitor knock door", riskNote = presetNote })
add("spawn", "spawn.classic", "Classic spawner", "The old spawn window",
    "safe", "client", { client = "openClassic", keywords = "old legacy debug panel" })

add("population", "pop.refresh", "Refresh census", "Reload NPC counts",
    "safe", "server", { command = "adminSnapshot", args = { sections = "population" }, keywords = "census squads hydrate hold" })
add("population", "pop.report", "Nearest NPCs", "The 64 closest, with state",
    "safe", "server", { command = "debugActors", args = {}, keywords = "nearest actors inspector endurance" })
add("population", "pop.map", "Squad map", "Squads on the world map",
    "safe", "client", { client = "openSquadMap", keywords = "markers world map squads" })
add("population", "pop.arrows", "Encounter arrows", "Arrows to live encounters",
    "safe", "client", { client = "toggleArrows", keywords = "compass encounters markers" })
add("population", "pop.status", "Runtime status", "Open the status window",
    "safe", "client", { client = "openStatus", keywords = "health runtime window" })
add("population", "pop.doctor", "Why no NPCs?", "Check what blocks spawns",
    "safe", "client", { client = "doctorRun", keywords = "missing empty none diagnose spawn gate settings mods" })
add("population", "pop.census", "Town census", "Dump town survivors to the log",
    "safe", "server", { command = "debugTownCensus", args = {}, keywords = "towns log dump" })
add("population", "pop.nospawn", "No-spawn zone", "20-tile circle here, saved",
    "caution", "server", { command = "debugAddNoSpawnZone", args = { radius = 20 }, keywords = "protect zone natural spawns",
        riskNote = "The circle is saved with the world and only Clear no-spawn areas removes it." })
add("population", "pop.nospawn.clear", "Clear no-spawn zones", "Remove every circle",
    "caution", "server", { command = "debugClearNoSpawnZones", args = {}, confirm = "Clear every protected no-spawn area?",
        keywords = "protect zone remove" })
add("population", "pop.remove15", "Remove NPCs, 15 tiles", "Despawn all within 15",
    "danger", "client", { client = "purgeRadius:15", confirm = "Remove every A-Life NPC within 15 tiles of you?",
        keywords = "purge despawn kill clean" })
add("population", "pop.remove40", "Remove NPCs, 40 tiles", "Despawn all within 40",
    "danger", "client", { client = "purgeRadius:40", confirm = "Remove every A-Life NPC within 40 tiles of you?",
        keywords = "purge despawn kill clean" })
add("population", "pop.remove100", "Remove NPCs, 100 tiles", "Despawn all within 100",
    "danger", "client", { client = "purgeRadius:100", confirm = "Remove every A-Life NPC within 100 tiles of you?",
        keywords = "purge despawn kill clean" })
add("population", "pop.removeAll", "Remove all NPCs", "Whole world, saved squads too",
    "danger", "server", { command = "debugPurgeActors", args = {}, confirm = "Remove EVERY A-Life NPC in the world? Saved squads are lost too.",
        riskNote = "Wipes the whole population including saved squads. Natural spawns refill it slowly.",
        keywords = "purge despawn everything wipe" })
add("population", "pop.removeSquads", "Delete all squads", "Every squad and member",
    "danger", "server", { command = "debugSquadDelete", args = { all = true }, confirm = "Delete EVERY squad on the map?",
        riskNote = "Wipes every offline and online squad. This cannot be undone.", keywords = "squads delete wipe ledger" })

add("world", "world.raid", "Force raid", "Full raid on you now",
    "caution", "server", { command = "raidStart", args = {}, keywords = "attack raid waves siege",
        riskNote = "Hostile crews will attack you and your base. Armed NPCs can kill you." })
add("world", "world.support", "Call support", "Nearest NPC calls backup",
    "caution", "server", { command = "debugForceSupport", args = {}, keywords = "reinforcements backup radio raid",
        riskNote = "Reinforcements arrive by ground or helicopter and may be hostile." })
add("world", "world.car.driveby", "Drive-by", "A car shoots past you",
    "caution", "server", { command = "debugEncounterNow", args = { encounterId = "drive_by" },
        keywords = "car vehicle drive by shooting road encounter test",
        riskNote = "A hostile car crew drives past and shoots. Needs a loaded road near you; the refusal is shown if there is none." })
add("world", "world.car.driveby.test", "Drive-by: test run now", "Fixed run, prints pass or fail",
    "caution", "server", { command = "debugEncounterNow", args = { encounterId = "drive_by", qa = true },
        keywords = "car vehicle drive by shooting test qa verify rounds animation pass fail",
        riskNote = "A hostile car crew drives past and fires real rounds, then a pass or fail line says what happened. Needs a loaded road near you." })
add("world", "world.car.selftest", "Cars: capability self-test", "Traveler car, pass or fail per step",
    "caution", "server", { command = "debugEncounterNow", args = { encounterId = "traveler", selftest = true },
        keywords = "car vehicle traveler self test qa verify spawn fuel refuel board resume arrive pass fail",
        riskNote = "A traveler car with a crew and a low tank appears on a road near you. A pass or fail line per step is printed to the console and spoken by you. Needs a loaded road near you; the test can take 15 minutes." })
add("world", "world.car.seedsquads", "Seed vehicle squads now", "Offline car squads placed mid-route",
    "caution", "server", { command = "debugEncounterNow", args = { encounterId = "cars_start_seed" },
        keywords = "car vehicle squad convoy offline travel seed start traffic road",
        riskNote = "Places up to the start count of offline vehicle squads already on roads, far from every player. Nothing appears near you; they show up when they drive into your area." })
add("world", "world.car.pullup", "Car pull-up", "A car stops short of you",
    "caution", "server", { command = "debugEncounterNow", args = { encounterId = "pull_up" },
        keywords = "car vehicle pull up stop crew road encounter test",
        riskNote = "A car brakes near you and its crew gets out. Hostile crews fight." })
add("world", "world.heli.drop", "Helicopter drop-off", "Squad ropes down next to you",
    "caution", "server", { command = "debugEncounterNow", args = { encounterId = "heli_drop" },
        keywords = "helicopter heli drop off rappel backup squad encounter test",
        riskNote = "A helicopter hovers near you and puts a hostile squad on the ground." })
add("world", "world.heli2.drop", "Black Hawk drop-off", "Squad ropes down next to you",
    "caution", "server", { command = "debugEncounterNow", args = { encounterId = "heli2_drop" },
        keywords = "helicopter2 black hawk blackhawk drop off rope ropes backup squad encounter test",
        riskNote = "A Black Hawk hovers near you and puts a hostile squad on the ground." })
add("world", "world.support.car", "Backup call: car", "Backup car arrives",
    "caution", "server", { command = "debugForceSupport", args = { delivery = "ground" },
        keywords = "backup reinforcements car ground support call",
        riskNote = "Reinforcements arrive by car and are hostile to you. Works without a nearby NPC." })
add("world", "world.support.heli", "Backup call: helicopter", "Backup helicopter arrives",
    "caution", "server", { command = "debugForceSupport", args = { delivery = "heli" },
        keywords = "backup reinforcements helicopter heli support call",
        riskNote = "Reinforcements arrive by helicopter and are hostile to you. Works without a nearby NPC." })
add("world", "world.meta.gunfire", "Distant gunfire", "Ambient shots",
    "safe", "client", { client = "meta:gunfire", keywords = "ambient sound event" })
add("world", "world.meta.heli", "Helicopter flyover", "Ambient flyover",
    "safe", "client", { client = "meta:heli", keywords = "ambient sound event aircraft" })
add("world", "world.meta.heli_patrol", "Helicopter patrol", "Real flyover or circle",
    "caution", "client", { client = "meta:heli_patrol", keywords = "helicopter heli patrol flyover meta event aircraft",
        riskNote = "A helicopter crew flies in from the horizon over your area and may circle." })
add("world", "world.meta.searchlight", "Searchlight heli", "Searchlight flight",
    "caution", "client", { client = "meta:searchlight", keywords = "helicopter flight light",
        riskNote = "A helicopter circles the area for a few minutes and attracts zombies." })
add("world", "world.meta.ambience", "Random ambience", "Siren, scream or radio",
    "safe", "client", { client = "meta:ambience", keywords = "ambient sound event" })
add("world", "world.meta.crash", "Car crash", "Crash scene with survivors",
    "caution", "client", { client = "meta:crash", keywords = "vehicle accident scene event",
        riskNote = "Creates a crash scene with NPCs. Undo with Remove NPCs within 40 tiles." })
add("world", "world.meta.opener", "Start opener", "Replay the intro sounds",
    "safe", "client", { client = "meta:opener", keywords = "ambient sound event start intro siren crash jet helicopter scream tortured" })
add("world", "world.meta.trainer", "Meta sound: play trainer test", "Rare cue, 42 tiles away",
    "safe", "client", { client = "meta:trainer", keywords = "meta sound meme trainer rare ambient test" })
add("world", "world.meta.military", "Military convoy", "Ambient convoy event",
    "safe", "client", { client = "meta:military", keywords = "ambient convoy event" })
add("world", "world.silence", "Silence audio", "Stop stuck sounds",
    "safe", "client", { client = "silenceAudio", keywords = "stuck helicopter sound stop" })
add("world", "world.heli.orbit", "Helicopter circle", "Circles your position",
    "caution", "client", { client = "meta:heli_orbit", keywords = "helicopter heli circle orbit aircraft test",
        riskNote = "A helicopter circles you until it is removed or its time runs out." })
add("world", "world.heli.pass", "Helicopter pass", "Flies past once",
    "caution", "client", { client = "meta:heli_pass", keywords = "helicopter heli flyover pass by meta event",
        riskNote = "A helicopter crosses the area once; the rotor is loud enough to be heard." })
add("world", "world.heli.orbit.stop", "Remove helicopters", "Stop circling helicopters",
    "safe", "client", { client = "meta:heli_orbit_stop", keywords = "helicopter heli remove delete stop orbit" })
add("world", "world.heli2.orbit", "Black Hawk: circle me", "Black Hawk circles your position",
    "caution", "client", { client = "meta:heli2_orbit", keywords = "helicopter2 black hawk blackhawk circle orbit aircraft gunner test",
        riskNote = "A Black Hawk with door gunners circles you until it is removed. Its gunners fire only if the crew is hostile to you." })
add("world", "world.heli2.pass", "Black Hawk: fly past", "Black Hawk flies past once",
    "caution", "client", { client = "meta:heli2_pass", keywords = "helicopter2 black hawk blackhawk flyover pass by aircraft gunner test",
        riskNote = "A Black Hawk with door gunners crosses the area once. Its gunners fire only if the crew is hostile to you." })
add("world", "world.heli2.stop", "Black Hawk: remove", "Remove Black Hawks",
    "safe", "client", { client = "meta:heli2_stop", keywords = "helicopter2 black hawk blackhawk remove delete stop leave" })
add("world", "world.outpost.lights", "Relight outpost", "Fires, lamps, generators",
    "safe", "server", { command = "debugOutpostLights", args = { action = "relight" }, keywords = "fire lamp light generator camp checkpoint compound" })
add("world", "world.outpost.delete", "Delete outpost", "Nearest one, with its crew",
    "danger", "client", { client = "deleteOutpost", confirm = "Delete the nearest outpost and everyone staffing it?",
        keywords = "remove camp checkpoint compound" })
add("world", "world.visit.trigger", "Trigger visit", "Safehouse event now",
    "caution", "client", { client = "visitTrigger", keywords = "safehouse visitor knock event base" })
add("world", "world.visit.mark", "Mark test base", "Use this building",
    "caution", "server", { command = "debugSafehouse", args = { action = "mark" }, keywords = "safehouse base mark" })
add("world", "world.visit.state", "Base state", "Show director state",
    "safe", "server", { command = "debugSafehouse", args = { action = "state" }, keywords = "safehouse base state" })
add("world", "world.visit.tick", "Force visit tick", "Skip cooldowns once",
    "caution", "server", { command = "debugSafehouse", args = { action = "tick" }, keywords = "safehouse director pacing" })
add("world", "world.visit.diag", "Base diagnostics", "Write the report file",
    "safe", "server", { command = "debugSafehouse", args = { action = "diagnostics" }, keywords = "safehouse report dump" })
add("world", "world.whiz.test", "Whiz: play test cue", "Random whiz, crack or ricochet",
    "safe", "client", { client = "whizTest", keywords = "whiz crack ricochet bullet flyby sound test near miss" })
add("world", "world.visit.clear", "Unmark test base", "Clear the mark",
    "safe", "server", { command = "debugSafehouse", args = { action = "clear" }, keywords = "safehouse base unmark" })
add("world", "world.pickedover.mark", "Mark picked over", "Level 3, applied now",
    "caution", "server", { command = "debugPickedOver", args = { action = "mark", level = 3 }, keywords = "loot looted building",
        riskNote = "Doors, windows, blood and corpses already placed stay. Loot is thinned the next time containers are filled." })
add("world", "world.pickedover.info", "Picked-over level", "This building",
    "safe", "server", { command = "debugPickedOver", args = { action = "info" }, keywords = "loot looted building" })
add("world", "world.pickedover.clear", "Clear picked over", "This building",
    "caution", "server", { command = "debugPickedOver", args = { action = "clear" }, keywords = "loot looted building unmark" })
add("world", "world.raidvoice.info", "Raid voice: stage", "Your megaphone stage",
    "safe", "server", { command = "debugRaidVoice", args = { action = "info" }, keywords = "raid voice megaphone line stage" })
add("world", "world.raidvoice.reset", "Raid voice: reset", "Next raid plays line 1",
    "caution", "server", { command = "debugRaidVoice", args = { action = "reset" }, keywords = "raid voice megaphone line stage",
        riskNote = "Sets your raid voice stage to 0. It is saved with the world." })
for _, line in ipairs({ 2, 3, 5 }) do
    add("world", "world.raidvoice.next" .. tostring(line), "Raid voice: next is line " .. tostring(line),
        "Sets your stage to " .. tostring(line - 1), "caution", "server",
        { command = "debugRaidVoice", args = { action = "set", stage = line - 1 }, keywords = "raid voice megaphone line stage",
            riskNote = "Changes which megaphone line your next full-scale raid plays. It is saved with the world." })
end
add("world", "world.funnel.reset", "Spawn stage: real day", "Clear the preview",
    "safe", "server", { command = "adminFunnel", args = { reset = true }, keywords = "stage day time skip" })
for stage = 0, 7 do
    add("world", "world.funnel." .. tostring(stage), "Spawn stage " .. tostring(stage),
        "Preview stage " .. tostring(stage) .. " spawns",
        "caution", "server", { command = "adminFunnel", args = { stage = stage }, keywords = "time skip day stage preview funnel",
            riskNote = "Changes what natural spawns look like until you reset or reload. The game clock and saves are untouched." })
end

add("reputation", "rep.view", "Refresh reputation", "Read it from the server",
    "safe", "server", { command = "adminRepView", args = {}, keywords = "score level standing factions" })
for _, delta in ipairs({ -50, -10, -5, -1, 1, 5, 10, 50 }) do
    local word = delta > 0 and "Reputation +" or "Reputation -"
    add("reputation", "rep.adjust." .. (delta > 0 and "p" or "m") .. tostring(math.abs(delta)),
        word .. tostring(math.abs(delta)), "Change your score by " .. tostring(delta), "caution", "server",
        { command = "debugRepAdjust", args = { delta = delta }, keywords = "score level standing karma",
            riskNote = "Changes how every NPC treats you. It is saved with the world." })
end

add("diagnostics", "diag.refresh", "Refresh diagnostics", "Modules, perf, errors",
    "safe", "server", { command = "adminSnapshot", args = { sections = "diagnostics" }, keywords = "modules perf errors" })
add("diagnostics", "diag.health", "Health check", "Actors, errors, warnings",
    "safe", "server", { command = "debugDiagnostics", args = {}, keywords = "health faults check" })
add("diagnostics", "diag.blackbox", "Blackbox dump", "For bug reports",
    "safe", "server", { command = "debugBlackbox", args = {}, keywords = "export bug report recorder log",
        riskNote = "Large log write. Do it once per bug report, not repeatedly." })
add("diagnostics", "diag.blackbox.combat", "Blackbox: combat snapshot", "Per NPC state, why chain, trace tail",
    "safe", "server", { command = "debugBlackbox", args = { combat = true }, keywords = "combat snapshot blackbox trace verdict export bug report",
        riskNote = "Writes alife_combat_snapshot.txt. Press it right after the test" })
add("diagnostics", "diag.qa", "QA dump", "Modules and counters",
    "safe", "server", { command = "debugModuleQA", args = {}, keywords = "export bug report modules counters log" })
add("diagnostics", "diag.perf", "Performance report", "Frame cost and settings to console.txt",
    "safe", "client", { client = "perfReport", keywords = "performance perf fps frame lag stutter profiler cost send console",
        riskNote = "Writes one block to console.txt and times the game for two minutes. Press again for the full numbers." })
add("diagnostics", "diag.copy", "Copy report", "This tab to the clipboard",
    "safe", "client", { client = "copyReport", keywords = "clipboard text export" })
add("diagnostics", "diag.repair", "Repair runtime", "Fix invalid state",
    "danger", "server", { command = "debugRepair", args = {}, confirm = "Repair invalid runtime state now? Broken actors may be removed.",
        riskNote = "May remove actors whose records are inconsistent. Run the health check first.",
        keywords = "fix health repair state" })
add("diagnostics", "diag.off", "Diagnostics off", "Hide all admin tools",
    "caution", "client", { client = "diagnosticsOff", confirm = "Turn Diagnostics off? This console and the right-click tools will close.",
        keywords = "disable hide tools" })
add("diagnostics", "diag.footwork.on", "Footwork: force on", "All melee NPCs, test only",
    "caution", "server", { command = "debugModuleQA", args = { footworkForce = "all" }, keywords = "melee footwork facing backpedal strafe force test faction" })
add("diagnostics", "diag.footwork.off", "Footwork: profiles", "Back to profile rules",
    "safe", "server", { command = "debugModuleQA", args = { footworkForce = "off" }, keywords = "melee footwork facing force off" })
add("diagnostics", "diag.aitrace.off", "AI trace off", "Stop the AI log lines",
    "safe", "server", { command = "adminLog", args = { aiTrace = false }, keywords = "log spam ai trace verbosity console server" })
add("diagnostics", "diag.aitrace.on", "AI trace on", "Fills the log fast",
    "caution", "server", { command = "adminLog", args = { aiTrace = true }, keywords = "log ai trace verbosity console server",
        riskNote = "Large log output while NPCs are active. Turn it off when you are done." })
add("diagnostics", "diag.rows", "Diagnostics: all off/on", "Trace, recorder and diag rows together",
    "safe", "server", { command = "debugDiagRows", args = { mode = "toggle" }, keywords = "diagnostic rows trace recorder blackbox combat stance radio helicopter off on" })
add("diagnostics", "diag.recorder", "Flight recorder", "Toggle on or off",
    "safe", "client", { client = "toggleRecorder", keywords = "blackbox recorder log" })
add("diagnostics", "diag.verbosity", "Log detail", "Quiet, normal, verbose",
    "safe", "client", { client = "cycleVerbosity", keywords = "logging log detail print" })

add("settings", "settings.copy", "Copy changed options", "Non-default ones only",
    "safe", "client", { client = "copySettings", keywords = "clipboard export changed non default" })
add("settings", "settings.refresh", "Refresh options", "Re-read live values",
    "safe", "client", { client = "refreshSettings", keywords = "sandbox options values preset" })

add("cleanup", "cleanup.open", "Open Cleanup", "Scan and remove leftovers",
    "caution", "client", { client = "cleanupOpen", keywords = "clean leftovers scan orphan",
        riskNote = "The cleanup window can remove NPCs and objects. It asks before it deletes anything." })

add("cars", "cars.spawn", "Spawn car with crew", "Arrives on a road near you",
    "caution", "client", { client = "carSpawn", section = "spawn", keywords = "car vehicle crew arrive by car npc drive new",
        riskNote = "Adds an NPC car and its crew to the live world. Remove them with Remove NPCs." })
add("cars", "cars.toMe", "Drive to my position", "Selected car comes to you",
    "caution", "client", { client = "carToMe", section = "send", keywords = "car vehicle drive here come to me npc" })
add("cars", "cars.toSpot", "Drive to clicked spot", "Then right-click the ground",
    "caution", "client", { client = "carToSpot", section = "send", keywords = "car vehicle drive here click pick spot npc",
        riskNote = "Press it, then right-click a square: the A-Life menu shows Send the car here." })
add("cars", "cars.loop", "Patrol road loop", "One lap on roads around it",
    "caution", "client", { client = "carLoop", section = "send", keywords = "car vehicle patrol loop lap route roads npc" })
add("cars", "cars.stop", "Stop and idle", "Brake, crew stays seated",
    "safe", "client", { client = "carStop", section = "send", keywords = "car vehicle stop brake idle halt npc" })
add("cars", "cars.park", "Park here", "Stop, then the crew gets out",
    "caution", "client", { client = "carPark", section = "send", keywords = "car vehicle park get out crew npc" })
add("cars", "cars.away", "Drive away", "Leave along a road",
    "caution", "client", { client = "carAway", section = "send", keywords = "car vehicle drive off leave away npc",
        riskNote = "The car picks a road away from where it stands and the crew drives off." })
add("cars", "cars.next", "Next car", "Pick another NPC car",
    "safe", "client", { client = "carNext", section = "status", keywords = "car vehicle select choose cycle npc" })
add("cars", "cars.log", "Write status to log", "One [ALifeDrivingDemo] line",
    "safe", "client", { client = "carLog", section = "status", keywords = "car vehicle status log console paste debug" })
add("cars", "cars.copy", "Copy driving log", "Last log lines to clipboard",
    "safe", "client", { client = "carCopy", section = "status", keywords = "car vehicle driving log clipboard copy" })
add("cars", "cars.dump", "Write car dump now", "Every car to alife_cars_dump.txt",
    "safe", "client", { client = "carDump", section = "status", keywords = "car vehicle dump snapshot file log anomaly Car_DumpLog" })
add("cars", "cars.scripted.0", "Scripted drive: off", "Real wheels only",
    "safe", "client", { client = "carScripted:0", section = "switches", keywords = "car vehicle scripted drive fallback option Car_ScriptedDrive",
        riskNote = "Lasts until the game restarts. Set the sandbox option to keep it." })
add("cars", "cars.scripted.1", "Scripted drive: auto", "Used only if wheels fail",
    "safe", "client", { client = "carScripted:1", section = "switches", keywords = "car vehicle scripted drive fallback option Car_ScriptedDrive",
        riskNote = "Lasts until the game restarts. Set the sandbox option to keep it." })
add("cars", "cars.scripted.2", "Scripted drive: always", "Always move the car by steps",
    "caution", "client", { client = "carScripted:2", section = "switches", keywords = "car vehicle scripted drive fallback option Car_ScriptedDrive",
        riskNote = "The car is moved along its route by position steps, not by the wheels. Lasts until the game restarts." })
add("cars", "cars.driveoff.on", "NPC drive-off: on", "Crews may leave by car",
    "safe", "client", { client = "carDriveOff:on", section = "switches", keywords = "car vehicle drive off leave option Car_DriveOff",
        riskNote = "Lasts until the game restarts. Set the sandbox option to keep it." })
add("cars", "cars.driveoff.off", "NPC drive-off: off", "Crews never drive away",
    "safe", "client", { client = "carDriveOff:off", section = "switches", keywords = "car vehicle drive off leave option Car_DriveOff",
        riskNote = "Lasts until the game restarts. Set the sandbox option to keep it." })
add("cars", "cars.detail", "Log detail", "Quiet, normal, verbose",
    "safe", "client", { client = "cycleVerbosity", section = "switches", keywords = "car vehicle verbose log detail console" })

Actions.CAR_SECTIONS = {
    { id = "spawn", title = "NEW CAR" },
    { id = "send", title = "SEND IT" },
    { id = "status", title = "STATUS" },
    { id = "switches", title = "SWITCHES" },
}

add("overview", "overview.quickSpawn", "Quick spawn", "A faction or a random pool",
    "safe", "client", { client = "quickSpawn", keywords = "spawn quick fast random any faction hostile careful neutral" })

Actions.TOOL_SECTIONS = {
    { id = "ambient", title = "AMBIENT EVENTS" },
    { id = "funnel", title = "SPAWN STAGE PREVIEW" },
    { id = "building", title = "PICKED-OVER BUILDINGS" },
    { id = "safehouse", title = "BASE VISITS" },
    { id = "logging", title = "LOGGING AND TESTS" },
}
Actions.TOOLS = {
    ["world.meta.gunfire"] = "ambient", ["world.meta.heli"] = "ambient", ["world.meta.searchlight"] = "ambient",
    ["world.meta.ambience"] = "ambient", ["world.meta.crash"] = "ambient", ["world.meta.opener"] = "ambient",
    ["world.meta.military"] = "ambient",
    ["world.funnel.reset"] = "funnel",
    ["world.pickedover.mark"] = "building", ["world.pickedover.info"] = "building", ["world.pickedover.clear"] = "building",
    ["world.heli.orbit"] = "ambient", ["world.heli.pass"] = "ambient", ["world.heli.orbit.stop"] = "ambient",
    ["world.heli2.orbit"] = "ambient", ["world.heli2.pass"] = "ambient", ["world.heli2.stop"] = "ambient",
    ["world.visit.state"] = "safehouse", ["world.visit.tick"] = "safehouse", ["world.visit.diag"] = "safehouse",
    ["pop.census"] = "logging", ["diag.footwork.on"] = "logging", ["diag.footwork.off"] = "logging",
    ["diag.aitrace.off"] = "logging", ["diag.aitrace.on"] = "logging", ["diag.recorder"] = "logging",
    ["diag.verbosity"] = "logging", ["world.whiz.test"] = "logging",
}
for stage = 0, 7 do Actions.TOOLS["world.funnel." .. tostring(stage)] = "funnel" end
for id, section in pairs(Actions.TOOLS) do
    local spec = Actions.index[id]
    if spec ~= nil then spec.tab, spec.section = "tools", section end
end

return Actions
