require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Records/ALifeDifficultyPreset"
require "ProjectALife/Records/ALifePresetValues"

ProjectALife = ProjectALife or {}

local Start = ProjectALife.StartApply or {}
ProjectALife.StartApply = Start

Start.TAG = "ProjectALifeStart"
Start.freshHours = 24
Start.metrics = Start.metrics or { staged = 0, kept = 0, started = 0, verified = 0, rewritten = 0, legacy = 0,
    reapplied = 0, sent = 0, refused = 0, failed = 0 }

function Start.lab(name)
    local x = ProjectALife.Experiments
    return x ~= nil and type(x.enabled) == "function" and x.enabled(name) == true
end

function Start.cardsOn()
    return Start.lab("startmenu_selector") or Start.lab("startpick_cards")
end

function Start.serverContext()
    if type(isServer) == "function" and isServer() == true then return true end
    if type(isClient) == "function" and isClient() == true then return true end
    if type(isCoopHost) == "function" then
        local ok, host = pcall(isCoopHost)
        if ok and host == true then return true end
    end
    return false
end

function Start.defaultTier()
    if Start.lab("startart_server_defaults") and Start.serverContext() then return 2 end
    return ProjectALife.DifficultyPreset.defaultTier or 2
end

function Start.tier(value, fallback)
    local number = tonumber(value)
    if number == nil or number ~= number then return fallback end
    return math.max(1, math.min(4, math.floor(number)))
end

function Start.copy(source)
    local out = {}
    if type(source) == "table" then
        for key, value in pairs(source) do out[key] = value end
    end
    return out
end

function Start.vars()
    if type(SandboxVars) ~= "table" then return nil end
    if type(SandboxVars.ALife) ~= "table" then return nil end
    return SandboxVars.ALife
end

function Start.options()
    if type(getSandboxOptions) ~= "function" then return nil end
    local options = getSandboxOptions()
    if options == nil or type(options.getOptionByName) ~= "function" then return nil end
    return options
end

function Start.engineSource()
    local source = {}
    local options = Start.options()
    if options ~= nil and type(options.getNumOptions) == "function" and type(options.getOptionByIndex) == "function" then
        for index = 0, options:getNumOptions() - 1 do
            local option = options:getOptionByIndex(index)
            local name = option:getName()
            if string.sub(name, 1, 6) == "ALife." then source[string.sub(name, 7)] = option:getValue() end
        end
    end
    return source
end

function Start.liveSource()
    local vars = Start.vars()
    if vars ~= nil then return Start.copy(vars) end
    return Start.engineSource()
end

function Start.compute(source, difficulty, population)
    local values = ProjectALife.PresetValues
    local d, p = Start.tier(difficulty, Start.defaultTier()), Start.tier(population, 3)
    local base = Start.copy(source)
    local first = values.reapply(base, "Preset_Population", p)
    for key, value in pairs(first) do base[key] = value end
    local out = values.reapply(base, "Preset_Difficulty", d)
    out.Preset_Difficulty, out.Preset_Population, out.Preset_World = d, p, 4
    return out
end

function Start.same(a, b)
    if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 1e-6 end
    return a == b
end

function Start.mismatch(values, source, only)
    local list = {}
    for key, value in pairs(values) do
        if only == nil or only[key] == true then
            if not Start.same(source[key], value) then list[#list + 1] = key end
        end
    end
    table.sort(list)
    return list
end

function Start.setOption(options, key, value)
    local option = options:getOptionByName("ALife." .. key)
    if option == nil then return false end
    local kind = option:getType()
    if kind == "enum" or kind == "boolean" then option:setValue(value)
    else option:parse(tostring(value)) end
    return true
end

function Start.write(values)
    local options, vars = Start.options(), Start.vars()
    local engine, total = 0, 0
    for key, value in pairs(values) do
        total = total + 1
        if options ~= nil and Start.setOption(options, key, value) then engine = engine + 1 end
        if vars ~= nil then vars[key] = value end
    end
    if engine > 0 and type(options.toLua) == "function" then options:toLua() end
    return total, engine
end

function Start.store()
    if type(ModData) ~= "table" or type(ModData.getOrCreate) ~= "function" then return nil end
    return ModData.getOrCreate(Start.TAG)
end

function Start.hours()
    if type(getGameTime) ~= "function" then return nil end
    local time = getGameTime()
    if time == nil or type(time.getWorldAgeHours) ~= "function" then return nil end
    return tonumber(time:getWorldAgeHours())
end

function Start.fresh()
    local hours = Start.hours()
    return hours ~= nil and hours < Start.freshHours
end

Start.priorTags = { "ProjectALife.Squads.v1", "ProjectALife.Outposts.v1", "ProjectALife.World.v1" }

function Start.filled(data)
    for _, value in pairs(data) do
        if type(value) == "table" then
            for _ in pairs(value) do return true end
        end
    end
    return false
end

-- A-Life stores left by an earlier install on this save
function Start.priorData()
    if type(ModData) ~= "table" or type(ModData.get) ~= "function" then return false end
    for _, tag in ipairs(Start.priorTags) do
        local data = nil
        if type(ModData.exists) ~= "function" or ModData.exists(tag) == true then data = ModData.get(tag) end
        if type(data) == "table" and Start.filled(data) then return true end
    end
    return false
end

function Start.stampInstall(store)
    if store == nil or store.installHours ~= nil then return false end
    if Start.fresh() or Start.priorData() then return false end
    local hours = Start.hours()
    if hours == nil then return false end
    store.freshInstall = true
    store.installHours = hours
    Start.clockMemo = nil
    Start.log("installed on an existing save at hour " .. tostring(math.floor(hours)))
    return true
end

function Start.alifeOffset()
    if not Start.lab("alife_clock_existing") then return nil end
    local memo = Start.clockMemo
    if memo == nil then
        local store = Start.store()
        if store == nil then return nil end
        memo = false
        if store.freshInstall == true and tonumber(store.installHours) ~= nil then memo = tonumber(store.installHours) end
        Start.clockMemo = memo
    end
    if memo == false then return nil end
    return memo
end

-- world hours since A-Life arrived on this save (world age when it came with the save)
function Start.alifeHours(hours)
    local value = tonumber(hours) or 0
    local offset = Start.alifeOffset()
    if offset == nil or offset <= 0 then return value end
    return math.max(0, value - offset)
end

function Start.playerSpot()
    if type(getSpecificPlayer) ~= "function" then return nil end
    local player = getSpecificPlayer(0)
    if player == nil or type(player.getX) ~= "function" then return nil end
    return math.floor(player:getX()), math.floor(player:getY())
end

function Start.isClientOnly()
    return type(isClient) == "function" and isClient() == true
end

function Start.inGame()
    local main = type(MainScreen) == "table" and MainScreen.instance or nil
    if main ~= nil and main.inGame == true then return true end
    return type(getPlayer) == "function" and getPlayer() ~= nil
end

function Start.gameMode()
    if type(getWorld) ~= "function" then return "?" end
    local world = getWorld()
    if world == nil or type(world.getGameMode) ~= "function" then return "?" end
    return tostring(world:getGameMode())
end

function Start.summary(source)
    local settings = ProjectALife.Settings
    local row = {}
    if settings ~= nil and type(settings.read) == "function" then
        local ok, current = pcall(settings.read, source, true)
        if ok and type(current) == "table" then
            row.difficulty, row.population = current.presetDifficulty, current.presetPopulation
            row.damage, row.health = current.npcDamagePercent, current.npcHealthPercent
            row.raidDay, row.hostile = current.raidMinDay, current.maximumHostileActors
            row.census, row.outposts = current.censusSize, current.outpostsMaxSites
            row.squads = current.offlineSquadCap
        end
    end
    if row.difficulty == nil and type(source) == "table" then
        row.difficulty, row.population = Start.tier(source.Preset_Difficulty, Start.defaultTier()), Start.tier(source.Preset_Population, 3)
        row.damage, row.health = tonumber(source.Combat_DamagePercent), tonumber(source.NpcHealth_Percent)
        row.raidDay, row.hostile = tonumber(source.Raid_MinDay), tonumber(source.Population_HostileCeiling)
        row.census, row.outposts = tonumber(source.Census_Size), tonumber(source.Outposts_MaxSites)
        row.squads = tonumber(source.Offline_SquadCap)
    end
    return row
end

function Start.numbers(row)
    return "dmg=" .. tostring(row.damage) .. " hp=" .. tostring(row.health) .. " raidDay=" .. tostring(row.raidDay)
        .. " hostile=" .. tostring(row.hostile) .. " census=" .. tostring(row.census)
        .. " outposts=" .. tostring(row.outposts) .. " squads=" .. tostring(row.squads)
end

function Start.spotText(record)
    local spawn = type(record) == "table" and record.spawn or nil
    if type(spawn) ~= "table" then return "?" end
    if spawn.x ~= nil and spawn.y ~= nil then return tostring(spawn.x) .. "," .. tostring(spawn.y) end
    return tostring(spawn.name or "?")
end

function Start.log(text)
    if type(print) == "function" then print("[ALIFE-START] " .. text) end
end

function Start.line(record, row)
    return "applied mode=" .. tostring(record.mode) .. " diff=" .. tostring(row.difficulty) .. " pop=" .. tostring(row.population)
        .. " spawn=" .. Start.spotText(record) .. " source=" .. tostring(record.source) .. " " .. Start.numbers(row)
end

function Start.picksOf(picks)
    picks = type(picks) == "table" and picks or {}
    return { difficulty = Start.tier(picks.difficulty, Start.defaultTier()), population = Start.tier(picks.population, 3), keep = picks.keep == true,
        tiersOnly = picks.tiersOnly == true }
end

function Start.spawnOf(spawn)
    if type(spawn) == "string" then return { name = spawn } end
    if type(spawn) ~= "table" then return nil end
    return { name = spawn.name, x = tonumber(spawn.x), y = tonumber(spawn.y) }
end

function Start.stage(mode, picks, spawn)
    local pick = Start.picksOf(picks)
    local record = { mode = tostring(mode), difficulty = pick.difficulty, population = pick.population,
        spawn = Start.spawnOf(spawn), source = "cards", enforce = "full" }
    if pick.keep then
        record.enforce, record.source = "none", "kept"
        Start.metrics.kept = Start.metrics.kept + 1
    elseif pick.tiersOnly then
        record.enforce = "tiers"
    else
        record.values = Start.compute(Start.engineSource(), pick.difficulty, pick.population)
        local ok, total, engine = pcall(Start.write, record.values)
        if not ok then
            Start.metrics.failed = Start.metrics.failed + 1
            Start.log("write failed: " .. tostring(total))
            record.enforce = "full"
        else
            record.written, record.engine = total, engine
        end
    end
    Start.pending = record
    Start.metrics.staged = Start.metrics.staged + 1
    Start.log("picked mode=" .. record.mode .. " diff=" .. (pick.keep and "kept" or tostring(pick.difficulty))
        .. " pop=" .. (pick.keep and "kept" or tostring(pick.population)) .. " spawn=" .. Start.spotText(record)
        .. " enforce=" .. record.enforce)
    return record
end

function Start.send(args)
    if type(sendClientCommand) ~= "function" or type(getSpecificPlayer) ~= "function" then return false, "no_channel" end
    local player = getSpecificPlayer(0)
    if player == nil then return false, "no_player" end
    sendClientCommand(player, "ProjectALife", "adminStartApply", args)
    Start.metrics.sent = Start.metrics.sent + 1
    return true
end

function Start.run(mode, picks, spawn, opts)
    if not Start.lab("startapply_core") then return nil, "off" end
    opts = type(opts) == "table" and opts or {}
    local pick = Start.picksOf(picks)
    if opts.phase == "stage" or (opts.phase == nil and not Start.inGame()) then
        return Start.stage(mode, pick, spawn)
    end
    if Start.isClientOnly() then
        local ok, reason = Start.send({ action = "apply", difficulty = pick.difficulty, population = pick.population })
        return ok and { sent = true } or nil, reason
    end
    return Start.applyNow(mode, pick, spawn, opts.source or "run")
end

function Start.mark(record, row, source)
    local store = Start.store()
    if store == nil then return false end
    store.applied = true
    store.mode, store.source = tostring(record.mode), tostring(source or record.source)
    store.difficulty, store.population = row.difficulty, row.population
    store.enforce = record.enforce
    store.spawn = Start.spotText(record)
    store.hours = Start.hours()
    return true
end

function Start.refreshLive()
    local settings, runtime = ProjectALife.Settings, ProjectALife.Runtime
    if settings == nil or type(runtime) ~= "table" or runtime.started ~= true then return false end
    local ok, value = pcall(settings.read, nil)
    if not ok then
        Start.metrics.failed = Start.metrics.failed + 1
        return false
    end
    local census = ProjectALife.WorldPressure
    if type(census) == "table" and type(census.configureCensus) == "function" then pcall(census.configureCensus, value) end
    if type(settings.refreshLive) == "function" then pcall(settings.refreshLive) end
    return true
end

function Start.applyNow(mode, pick, spawn, source)
    if pick.keep then
        Start.metrics.refused = Start.metrics.refused + 1
        return nil, "kept"
    end
    local record = { mode = tostring(mode or Start.gameMode()), difficulty = pick.difficulty, population = pick.population,
        spawn = Start.spawnOf(spawn), source = source, enforce = "full" }
    record.values = Start.compute(Start.liveSource(), pick.difficulty, pick.population)
    local ok, total = pcall(Start.write, record.values)
    if not ok then
        Start.metrics.failed = Start.metrics.failed + 1
        return nil, "write_failed"
    end
    local x, y = Start.playerSpot()
    if x ~= nil and record.spawn == nil then record.spawn = { x = x, y = y } end
    Start.refreshLive()
    local row = Start.summary(Start.liveSource())
    Start.mark(record, row, source)
    Start.last = { record = record, row = row }
    Start.metrics.reapplied = Start.metrics.reapplied + 1
    Start.log(Start.line(record, row) .. " keys=" .. tostring(total))
    return record
end

function Start.enforce(record)
    local source = Start.liveSource()
    local only = nil
    if record.enforce == "tiers" then only = { Preset_Difficulty = true, Preset_Population = true } end
    local values = record.values
    if values == nil then values = Start.compute(source, record.difficulty, record.population) end
    local bad = Start.mismatch(values, source, only)
    if #bad == 0 then
        Start.metrics.verified = Start.metrics.verified + 1
        return 0
    end
    local fix = {}
    for index = 1, #bad do fix[bad[index]] = values[bad[index]] end
    local ok = pcall(Start.write, fix)
    if not ok then
        Start.metrics.failed = Start.metrics.failed + 1
        return -1
    end
    Start.metrics.rewritten = Start.metrics.rewritten + #bad
    return #bad
end

function Start.onStart()
    if not Start.lab("startapply_core") then return nil end
    local store = Start.store()
    local pending = Start.pending
    Start.pending = nil
    if store ~= nil and store.applied == true then
        local row = Start.summary(Start.liveSource())
        Start.last = { record = { mode = store.mode, spawn = { name = store.spawn }, source = "save" }, row = row }
        Start.log("save already applied mode=" .. tostring(store.mode) .. " source=" .. tostring(store.source) .. " " .. Start.numbers(row))
        return "saved"
    end
    if pending == nil and Start.fresh() and not Start.cardsOn() and Start.lab("startapply_all_modes")
            and not Start.isClientOnly() and Start.gameMode() ~= "Sandbox" then
        local applied = Start.applyNow(Start.gameMode(), Start.picksOf(nil), nil, "default")
        if applied ~= nil then return "default" end
    end
    local record, source, fixed = pending, "existing", 0
    if record ~= nil and Start.fresh() then
        source = record.source
        if record.enforce ~= "none" then fixed = Start.enforce(record) end
    else
        record = { mode = Start.gameMode(), source = "existing", enforce = "none" }
        Start.metrics.legacy = Start.metrics.legacy + 1
    end
    local x, y = Start.playerSpot()
    if x ~= nil then record.spawn = { name = record.spawn and record.spawn.name or nil, x = x, y = y } end
    local row = Start.summary(Start.liveSource())
    record.source = source
    if source == "existing" then Start.stampInstall(store) end
    Start.mark(record, row, source)
    Start.last = { record = record, row = row, rewritten = fixed }
    Start.metrics.started = Start.metrics.started + 1
    Start.log(Start.line(record, row) .. " rewritten=" .. tostring(fixed))
    Start.announce(record, row)
    return source
end

function Start.names(row)
    local data = ProjectALife.UI2StartPickData
    local d, p = tostring(row.difficulty), tostring(row.population)
    if data ~= nil and type(data.difficultyCards) == "function" then
        local diff, pop = data.difficultyCards()[tonumber(row.difficulty) or 0], data.populationCards()[tonumber(row.population) or 0]
        if diff ~= nil then d = diff.name end
        if pop ~= nil then p = pop.name end
    end
    return d, p
end

function Start.toast(record, row)
    local sink = ProjectALife.UI2Notify
    if sink == nil or type(sink.push) ~= "function" then return false end
    if type(sink.ready) == "function" and sink.ready() ~= true then return false end
    local Text = ProjectALife.Text
    local d, p = Start.names(row)
    local lab = ProjectALife.Experiments
    if lab ~= nil and type(lab.enabled) == "function" and lab.enabled("toast_plain_text") == true then
        local plain = Text.ui("NPCs deal {damage}% damage, up to {hostile} can be hostile, about {census} survivors in the world",
            { damage = tostring(row.damage), hostile = tostring(row.hostile), census = tostring(row.census) })
        return sink.push({ cat = "system", icon = "info", tone = "info", label = Text.ui("A-LIFE SETTINGS"),
            title = Text.ui("{difficulty} difficulty, {population} population", { difficulty = d, population = p }),
            text = plain, key = "startapply", ttl = 9000 })
    end
    local title = Text.ui("Start settings applied")
    local text = Text.ui("{difficulty} difficulty, {population} population", { difficulty = d, population = p })
    local detail = Text.ui("NPC damage {damage}%, up to {hostile} hostile NPCs, survivor pool {census}",
        { damage = tostring(row.damage), hostile = tostring(row.hostile), census = tostring(row.census) })
    return sink.push({ cat = "system", icon = "info", tone = "info", title = title, text = text .. ". " .. detail, key = "startapply", ttl = 9000 })
end

function Start.announce(record, row)
    if not Start.lab("startapply_summary") or Start.isClientOnly() then return false end
    if record.source ~= "cards" and record.source ~= "kept" then return false end
    if Start.toast(record, row) then return true end
    Start.waiting = { record = record, row = row, tries = 0 }
    if type(Events) == "table" and Events.EveryOneMinute ~= nil and not Start.listening then
        Start.listening = true
        Events.EveryOneMinute.Add(Start.retry)
    end
    return false
end

function Start.retry()
    local wait = Start.waiting
    if wait == nil then return end
    wait.tries = wait.tries + 1
    if Start.toast(wait.record, wait.row) or wait.tries >= 12 then
        Start.waiting = nil
        Start.listening = false
        if type(Events) == "table" and Events.EveryOneMinute ~= nil and type(Events.EveryOneMinute.Remove) == "function" then
            Events.EveryOneMinute.Remove(Start.retry)
        end
    end
end

function Start.qaLine()
    local last, m = Start.last, Start.metrics
    local head = "[ALIFE-QA] StartApply: "
    local tail = " staged=" .. m.staged .. " kept=" .. m.kept .. " started=" .. m.started .. " verified=" .. m.verified
        .. " rewritten=" .. m.rewritten .. " legacy=" .. m.legacy .. " reapplied=" .. m.reapplied .. " sent=" .. m.sent
        .. " refused=" .. m.refused .. " failed=" .. m.failed
    if last == nil then return head .. "applied=false" .. tail end
    local record = last.record or {}
    return head .. "applied=true mode=" .. tostring(record.mode) .. " source=" .. tostring(record.source)
        .. " diff=" .. tostring(last.row.difficulty) .. " pop=" .. tostring(last.row.population)
        .. " spawn=" .. Start.spotText(record) .. " " .. Start.numbers(last.row) .. tail
end

return Start
