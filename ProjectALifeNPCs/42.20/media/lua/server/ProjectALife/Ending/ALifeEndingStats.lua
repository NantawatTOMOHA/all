require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Records/ALifeRepLevels"
require "ProjectALife/Ending/ALifeEndingVerdict"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingStats ~= nil then return ProjectALife.EndingStats end

local Stats = {
    metrics = { kills = 0, deeds = 0, decided = 0, previews = 0, tests = 0 },
    kinds = { hostile = "hostile", crime = "hostile", attackedFirst = "hostile", neutral = "innocent", careful = "innocent",
        friendly = "innocent", surrendered = "innocent" },
    ids = { ending_card_1 = 1, ending_card_2 = 2, ending_card_3 = 3, ending_card_4 = 4 },
    tests = { ending_stats_monster = "monster", ending_stats_leader = "leader", ending_stats_ghost = "ghost", ending_stats_soldier = "soldier" },
}
ProjectALife.EndingStats = Stats

function Stats.trackOn()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("ending4_master") == true and experiments.enabled("ending4_track") == true
end

function Stats.authoritative()
    return not (type(isClient) == "function" and isClient() and (type(isServer) ~= "function" or not isServer()))
end

function Stats.beginLife(row, runId, complete, now)
    if type(row) ~= "table" or not Stats.authoritative() then return nil end
    row.endingLedger = { version = 2, runId = tostring(runId), coverageStart = now, coverageComplete = complete == true,
        civilian = 0, surrendered = 0, allied = 0, hostile = 0, unknown = 0, humans = 0,
        helpPoints = 0, helpRecipients = 0, helpDays = 0, deeds = 0, tradePoints = 0,
        victims = {}, militaryVictims = {}, events = {}, recipients = {}, days = {}, incidents = {}, daily = {}, harmed = {} }
    return row.endingLedger
end

function Stats.ledger(row)
    if type(row) ~= "table" then return nil end
    if type(row.endingLedger) ~= "table" then
        return Stats.beginLife(row, "legacy:" .. tostring(row.life), false, row.hours)
    end
    if row.endingLedger.version ~= 2 then return nil end
    return row.endingLedger
end

function Stats.tally(row)
    if type(row.tally) ~= "table" then row.tally = { hostile = 0, innocent = 0, unknown = 0, deeds = 0 } end
    return row.tally
end

function Stats.noteKill(row, class, proof)
    if type(row) ~= "table" or not Stats.authoritative() then return false end
    local ledger = Stats.ledger(row)
    if ledger == nil then return false end
    if not Stats.trackOn() then ledger.coverageComplete = false return false end
    if type(proof) ~= "table" or proof.test == true or type(proof.token) ~= "string" or #proof.token > 180 then return false end
    if ledger.victims[proof.token] ~= nil then return false end
    local kind = proof.category
    if kind ~= "civilian" and kind ~= "surrendered" and kind ~= "allied" and kind ~= "hostile" then kind = "unknown" end
    ledger.victims[proof.token] = kind
    if type(proof.witness) == "table" and (kind == "civilian" or kind == "surrendered" or kind == "allied") then
        ledger.militaryVictims = ledger.militaryVictims or {}
        ledger.militaryVictims[proof.token] = { uid = proof.witness.uid, generation = proof.witness.generation, category = kind }
    end
    ledger[kind], ledger.humans = ledger[kind] + 1, ledger.humans + 1
    if kind == "unknown" then ledger.coverageComplete = false end
    Stats.metrics.kills = Stats.metrics.kills + 1
    return true
end

Stats.weights = { treated_wounded = 5, sheltered_chased = 5, answered_call = 4, finished_job = 4,
    let_sleep = 3, neighbour_watch = 3, gave_food = 2, party_task = 2, fair_trade = 1, helped_fight = 5 }

function Stats.noteDeed(row, kind, token, proof)
    if type(row) ~= "table" or not Stats.trackOn() or not Stats.authoritative() then return false end
    local points = Stats.weights[kind]
    if points == nil or type(proof) ~= "table" or proof.completed ~= true or proof.test == true or proof.playerCaused == true then return false end
    if type(token) ~= "string" or #token == 0 or #token > 180 or proof.recipient == nil or proof.day == nil then return false end
    if (kind == "finished_job" or kind == "party_task" or kind == "answered_call" or kind == "helped_fight") and proof.humanitarian ~= true then return false end
    if (kind == "gave_food" or kind == "fair_trade") and proof.meaningful ~= true then return false end
    if kind == "let_sleep" and (tonumber(proof.hosted) or 0) < 1 then return false end
    if kind == "treated_wounded" and proof.incident == nil then return false end
    local ledger = Stats.ledger(row)
    if ledger == nil then return false end
    local recipient, day = tostring(proof.recipient), tostring(proof.day)
    if ledger.harmed[recipient] == true or ledger.events[token] ~= nil then return false end
    local incident = kind .. ":" .. recipient .. ":" .. tostring(proof.incident or day)
    if ledger.incidents[incident] ~= nil then return false end
    local daily = ledger.daily[day] or 0
    if daily >= 12 then return false end
    if kind == "fair_trade" then points = math.min(points, 6 - ledger.tradePoints) end
    points = math.min(points, 12 - daily)
    if points <= 0 then return false end
    ledger.events[token], ledger.incidents[incident] = kind, true
    ledger.daily[day] = daily + points
    if kind == "fair_trade" then ledger.tradePoints = ledger.tradePoints + points end
    ledger.helpPoints, ledger.deeds = ledger.helpPoints + points, ledger.deeds + 1
    if ledger.recipients[recipient] == nil then ledger.recipients[recipient], ledger.helpRecipients = true, ledger.helpRecipients + 1 end
    if ledger.days[day] == nil then ledger.days[day], ledger.helpDays = true, ledger.helpDays + 1 end
    Stats.metrics.deeds = Stats.metrics.deeds + 1
    return true
end

function Stats.levelOf(score)
    local levels = ProjectALife.RepLevels
    if levels == nil or type(levels.at) ~= "function" then return nil end
    return levels.at(score).id
end

function Stats.raw(director, player, stats, test)
    local api = director.api()
    local raw = { days = stats.days, zombies = stats.zombies, humans = stats.humans, talk = director.load().talk }
    local rep = type(api.repFacts) == "function" and api.repFacts(player) or nil
    if type(rep) == "table" then
        raw.repScore, raw.repLevel = rep.score, rep.level
        if rep.zombieCombat ~= nil then raw.zombies = rep.zombieCombat end
        raw.zombieLowerBound = rep.zombieLowerBound
        for _, name in ipairs({ "civilian", "surrendered", "allied", "unknown", "hostile", "deeds", "helpPoints", "helpRecipients", "helpDays",
                "allies", "enemies", "coverageComplete", "militaryKnowledge", "animals", "runId" }) do raw[name] = rep[name] end
    end
    if type(test) == "table" then
        for key, value in pairs(test) do raw[key] = value end
        if test.repScore ~= nil and test.repLevel == nil then raw.repLevel = nil end
    end
    if raw.runId == nil and player ~= nil and type(player.getModData) == "function" then
        local data = player:getModData()
        if type(data) == "table" then raw.runId = data.ProjectALifeCharId or "character-local" end
    end
    if raw.repLevel == nil and raw.repScore ~= nil then raw.repLevel = Stats.levelOf(raw.repScore) end
    return raw
end

function Stats.compact(result, raw)
    local f = result.facts
    local out = { id = result.id, index = result.index, variant = result.variant, rulesVersion = result.rulesVersion, scores = result.scores,
        runId = raw.runId, coverageComplete = f.coverageComplete, zombieLowerBound = raw.zombieLowerBound,
        civilian = f.civilian, surrendered = f.surrendered, allied = f.allied, unknown = f.unknown,
        helpPoints = f.helpPoints, helpRecipients = f.helpRecipients, helpDays = f.helpDays, animals = f.animals,
        why = result.why, fallback = result.fallback, nudgeRep = result.nudgeRep, nudgeMurders = result.nudgeMurders,
        level = raw.repLevel, tracked = f.tracked, zombies = f.zombies, humans = f.humans, murders = f.murders, deeds = f.deeds,
        hostile = f.hostile, repScore = f.repScore, days = f.days, allies = raw.allies, enemies = raw.enemies }
    for _, key in ipairs({ "civilian", "surrendered", "allied", "unknown", "hostile", "helpPoints", "helpRecipients", "helpDays", "deeds", "days", "zombies", "humans" }) do
        if raw[key] == nil then out[key] = nil end
    end
    return out
end

function Stats.decide(director, player, stats, test)
    local Verdict = ProjectALife.EndingVerdict
    local raw = Stats.raw(director, player, stats, test)
    local result = Verdict.choose(raw, Verdict.numbers, Verdict.on("ending4_nudge"))
    Stats.metrics.decided = Stats.metrics.decided + 1
    return Stats.compact(result, raw), raw
end

function Stats.payload(director, stored)
    local Verdict = ProjectALife.EndingVerdict
    local talk = director.load().talk
    return { id = stored.id, index = stored.index, variant = stored.variant, rulesVersion = stored.rulesVersion,
        coverage = stored.coverageComplete and "complete" or "partial", level = stored.level, echo = stored.echo or Verdict.echoOf(talk),
        vars = { zombies = stored.zombies, humans = stored.humans, days = stored.days, hostile = stored.hostile,
            civilian = stored.civilian, surrendered = stored.surrendered, allied = stored.allied, unknown = stored.unknown,
            helpPoints = stored.helpPoints, helpRecipients = stored.helpRecipients, helpDays = stored.helpDays, deeds = stored.deeds, animals = stored.animals,
            zombieLowerBound = stored.zombieLowerBound } }
end

function Stats.attach(director, player, stats, preview)
    local Verdict = ProjectALife.EndingVerdict
    if not Verdict.on("ending4_choose") or not Stats.authoritative() then return nil end
    local state = director.load()
    local data = player ~= nil and type(player.getModData) == "function" and player:getModData() or nil
    local raw = Stats.raw(director, player, stats)
    local stored = type(data) == "table" and data.ProjectALifeEndingV2 or nil
    local forced = type(preview) == "table" and preview.id or nil
    local test = nil
    if preview ~= nil then test = state.ending4Test end
    if forced ~= nil then
        local sample = Verdict.samples[forced]
        if sample == nil then return nil end
        test = sample
    end
    local fresh = type(stored) ~= "table" or Verdict.endings[stored.id] == nil or stored.runId ~= raw.runId
    if preview ~= nil or fresh then
        local result = Stats.decide(director, player, stats, test)
        if preview == nil and type(data) == "table" and raw.runId ~= nil then
            result.echo = Verdict.echoOf(raw.talk)
            data.ProjectALifeEndingV2 = result
            director.save()
            director.out("ending chosen: " .. Verdict.reason({ id = result.id, why = result.why, nudgeRep = result.nudgeRep, nudgeMurders = result.nudgeMurders }))
        end
        stored = result
    end
    Stats.last = stored
    stats.ending = Stats.payload(director, stored)
    stats.repLevel = stored.level
    if preview ~= nil or test ~= nil then
        stats.zombies, stats.humans, stats.days = stored.zombies, stored.humans, stored.days
    end
    return stats.ending
end

function Stats.reasonOf(stored)
    return ProjectALife.EndingVerdict.reason({ id = stored.id, why = stored.why, nudgeRep = stored.nudgeRep, nudgeMurders = stored.nudgeMurders })
end

function Stats.show(director, player, preview)
    local stats = director.stats(player, preview)
    local ending = stats.ending
    if ending == nil then return { ok = false, text = "Ending 4 choose row is off" } end
    director.cue("endingFade", { to = 1, ms = 0 })
    director.cue("endingSlides", { stats = stats, keep = true, preview = true })
    Stats.metrics.previews = Stats.metrics.previews + 1
    return { ok = true, text = "Ending card " .. tostring(ending.index) .. " " .. tostring(ending.id) .. " shown, " .. Stats.reasonOf(Stats.last) }
end

function Stats.admin(director, player, action)
    local Verdict = ProjectALife.EndingVerdict
    local state = director.load()
    if action == "ending_end" then
        if not Verdict.on("ending4_choose") then return nil end
        if not Verdict.on("ending4_admin") then return { ok = false, text = "Ending 4 admin rows are off" } end
        return Stats.show(director, player, {})
    end
    local index = Stats.ids[action]
    local testId = Stats.tests[action]
    if index == nil and testId == nil and action ~= "ending_card_preview" and action ~= "ending_stats_clear" then return nil end
    if not Verdict.on("ending4_admin") then return { ok = false, text = "Ending 4 admin rows are off" } end
    if index ~= nil then
        return Stats.show(director, player, { id = Verdict.byIndex(index) })
    elseif action == "ending_card_preview" then
        return Stats.show(director, player, {})
    elseif testId ~= nil then
        local sample = Verdict.samples[testId]
        local copy = {}
        for key, value in pairs(sample) do copy[key] = value end
        state.ending4Test = copy
        director.save()
        Stats.metrics.tests = Stats.metrics.tests + 1
        return { ok = true, text = "Preview stats set to the " .. testId .. " sample; real endings are unchanged" }
    end
    state.ending4Test = nil
    director.save()
    return { ok = true, text = "Test stats cleared" }
end

function Stats.qa(director)
    local experiments = ProjectALife.Experiments
    if experiments == nil or experiments.enabled("ending4_master") ~= true then return "" end
    local state = director.load()
    local stored = Stats.last or state.ending4
    local text = string.format(" kills=%d/%d/%d/%d", Stats.metrics.kills, Stats.metrics.deeds, Stats.metrics.decided, Stats.metrics.previews)
    if type(stored) == "table" then text = text .. " end4=" .. tostring(stored.index) .. "/" .. Stats.reasonOf(stored) end
    if state.ending4Test ~= nil then text = text .. " test=on" end
    return text
end

return Stats
