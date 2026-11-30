require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Ending/ALifeEndingData"
require "ProjectALife/Ending/ALifeEndingRules"
require "ProjectALife/Ending/ALifeEndingFlight"
require "ProjectALife/Ending/ALifeEndingRig"
require "ProjectALife/Ending/ALifeEndingFire"
require "ProjectALife/Ending/ALifeEndingTalk"
require "ProjectALife/Ending/ALifeEndingBattle"
require "ProjectALife/Ending/ALifeEndingSeats"
require "ProjectALife/Ending/ALifeEndingStats"
require "ProjectALife/Ending/ALifeEndingFive"
require "ProjectALife/Ending/ALifeEndingEnter"
require "ProjectALife/Ending/ALifeEndingVision"
require "ProjectALife/Ending/ALifeEndingCallRun"
require "ProjectALife/Ending/ALifeEndingMem"

ProjectALife = ProjectALife or {}

local Director = {
    overrides = {},
    adapters = nil,
    state = nil,
    flight = nil,
    cut = nil,
    ask = nil,
    seq = 0,
    timers = {},
    shown = false,
    nextOfferMs = 0,
    metrics = { ticks = 0, airs = 0, flybys = 0, asks = 0, answers = 0, refused = 0, landed = 0, boarded = 0, cuts = 0,
        flames = 0, smokes = 0, fights = 0, zombies = 0, corpses = 0, missed = 0, finished = 0, cards = 0, hints = 0, forced = 0, last = "none" },
}
ProjectALife.EndingDirector = Director

function Director.reset()
    Director.state, Director.flight, Director.cut, Director.ask = nil, nil, nil, nil
    Director.timers, Director.shown, Director.nextOfferMs, Director.seq = {}, false, 0, 0
    Director.padCued, Director.padWaitMs, Director.forceCard = false, 0, false
    Director.rig, Director.burned, Director.rigBusy = nil, nil, false
    Director.battles, Director.seated, Director.crew = nil, false, nil
    Director.walk, Director.taskKey, Director.taskSyncMs = nil, nil, 0
    Director.guard, Director.doorsOpen, Director.enterAtMs, Director.guardNextMs, Director.groundPos = nil, nil, nil, 0, nil
    Director.manual, Director.manualSeat, Director.manualTry = false, nil, 0
    Director.occ, Director.seatMoves = nil, 0
    Director.holdNextMs = 0
    Director.radioSession = nil
    Director.callDue = nil
    Director.adapters, Director.overrides = nil, {}
    Director.metrics = { ticks = 0, airs = 0, flybys = 0, asks = 0, answers = 0, refused = 0, landed = 0, boarded = 0, cuts = 0,
        flames = 0, smokes = 0, fights = 0, zombies = 0, corpses = 0, missed = 0, finished = 0, cards = 0, hints = 0, forced = 0, last = "none" }
    Director.lastHear, Director.lastAired = nil, nil
end

function Director.configure(options)
    options = type(options) == "table" and options or {}
    Director.overrides = type(options.adapters) == "table" and options.adapters or {}
    Director.adapters = nil
    return true
end

function Director.api()
    if Director.adapters == nil then
        local merged = {}
        local world = ProjectALife.EndingWorld
        if world ~= nil then
            for key, value in pairs(world.adapters()) do merged[key] = value end
        end
        for key, value in pairs(Director.overrides) do merged[key] = value end
        Director.adapters = merged
    end
    return Director.adapters
end

function Director.on(name) return ProjectALife.EndingRules.on(name) end

function Director.numbers() return ProjectALife.EndingData.numbers end

function Director.altitude(name, fallback)
    local orbit = ProjectALife.HeliOrbit
    local lifted = nil
    if orbit ~= nil and type(orbit.altitudeFor) == "function" then lifted = orbit.altitudeFor(name) end
    if lifted ~= nil and lifted > fallback then return lifted end
    return fallback
end

function Director.heliLog(text)
    local api = Director.api()
    if type(api.log) == "function" then api.log(text) return end
    print(text)
end

function Director.out(text)
    local api = Director.api()
    if type(api.log) == "function" then api.log("[ALIFE-ENDING] " .. text) return end
    print("[ALIFE-ENDING] " .. text)
end

function Director.refuse(reason)
    Director.metrics.refused = Director.metrics.refused + 1
    Director.metrics.last = tostring(reason)
    return false, reason
end

function Director.load()
    if Director.state ~= nil then return Director.state end
    local saved = Director.api().load()
    local state = type(saved) == "table" and saved or {}
    if type(state.stage) ~= "string" then state.stage = "idle" end
    Director.state = state
    return state
end

function Director.save()
    local api = Director.api()
    if type(api.save) ~= "function" then return false end
    return api.save(Director.load()) == true
end

function Director.stage(name)
    local state = Director.load()
    state.stage = name
    if name ~= "broadcast" then Director.radioSession = nil end
    Director.save()
    Director.out("stage " .. name)
end

function Director.quiet()
    if not Director.on("ending_radio") then return false end
    local stage = Director.load().stage
    return stage ~= "idle" and stage ~= "done"
end

function Director.cutsceneQuiet(event)
    if type(event) ~= "table" or not Director.on("ending_heli_view") then return false end
    if Director.cut == nil or Director.load().stage ~= "cutscene" then return false end
    if string.find(tostring(event.reason), "shell_missing", 1, true) == nil then return false end
    Director.metrics.quietLoss = (Director.metrics.quietLoss or 0) + 1
    return true
end

function Director.later(nowMs, delayMs, fn)
    Director.timers[#Director.timers + 1] = { at = nowMs + delayMs, fn = fn }
end

function Director.runTimers(nowMs)
    local due = {}
    for index = #Director.timers, 1, -1 do
        if Director.timers[index].at <= nowMs then
            due[#due + 1] = Director.timers[index]
            table.remove(Director.timers, index)
        end
    end
    local guarded = ProjectALife.Experiments ~= nil and ProjectALife.Experiments.enabled("audfix_a15_timers") == true
    for index = #due, 1, -1 do
        if guarded then
            local ok, err = pcall(due[index].fn)
            if not ok then Director.out("timer failed: " .. string.sub(tostring(err), 1, 120)) end
        else
            due[index].fn()
        end
    end
end

function Director.cue(command, payload)
    local api = Director.api()
    if command == "endingFade" and type(payload) == "table" then Director.fadeNote(payload.to) end
    if type(api.command) == "function" then api.command(command, payload) end
end

function Director.fadeNote(to)
    local api, enter = Director.api(), ProjectALife.EndingEnter
    if Director.guard == nil then Director.guard = enter.newGuard() end
    enter.noteFade(Director.guard, to, type(api.nowMs) == "function" and api.nowMs() or 0)
end

function Director.pilotSay(text)
    local api, crew = Director.api(), Director.crew
    local anchored = crew ~= nil and crew.pilot.id ~= nil and (crew.pilot.status == "seated" or crew.pilot.status == "prop")
    Director.cue("endingSay", { who = "pilot", name = ProjectALife.EndingData.who.pilot, text = text, anchored = anchored or nil })
    if anchored and type(api.crewSay) == "function" then api.crewSay(crew.pilot.id, text) end
end

function Director.hearing(player)
    local api = Director.api()
    if type(api.hearing) ~= "function" then return { receive = false, transmit = false } end
    local caps = api.hearing(player)
    if type(caps) ~= "table" then return { receive = false, transmit = false } end
    if caps.transmit == true and not Director.answerReady(player) then
        local copy = {}
        for key, value in pairs(caps) do copy[key] = value end
        copy.transmit, copy.reason = false, "answer_radio"
        return copy
    end
    return caps
end

function Director.answerReady(player)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("ending_radio_required") ~= true then return true end
    local api = Director.api()
    if type(api.answerRadio) ~= "function" then return true end
    return api.answerRadio(player) == true
end

Director.answerRetryMinutes = 3

function Director.answerRetry(hours)
    local state = Director.load()
    local soon = (tonumber(hours) or 0) + Director.answerRetryMinutes / 60
    if state.nextAir == nil or state.nextAir > soon then state.nextAir = soon end
    Director.save()
end

function Director.answerAsk(kind)
    local state = Director.load()
    return state.stage == "broadcast" and (kind == "answer" or kind == "call")
end

function Director.begin(hours)
    local state = Director.load()
    if state.stage ~= "idle" then return false end
    state.startedAt, state.airs, state.nextAir, state.nextFlyby = hours, 0, hours, hours + 0.2
    Director.stage("broadcast")
    return true
end

function Director.airLines(player, kind, vars, override)
    local api = Director.api()
    local data, rules = ProjectALife.EndingData, ProjectALife.EndingRules
    local lines = override or rules.lines(kind, vars)
    local aired = type(api.air) == "function" and api.air(lines) == true
    local caps = Director.hearing(player)
    Director.metrics.airs = Director.metrics.airs + 1
    local state = Director.load()
    state.airs = (state.airs or 0) + 1
    local forced = kind == "broadcast" and Director.forceCard == true and Director.on("crashfix_ending_card")
    if kind == "broadcast" then Director.forceCard = false end
    Director.lastHear, Director.lastAired = caps.reason, aired
    local due = kind ~= "broadcast" or forced or Director.callDue == true or (state.airs - 1) % Director.numbers().cardEveryAirs == 0
    if (caps.receive == true or forced) and type(api.card) == "function" and due then
        api.card(player, { id = "ending_" .. kind, kind = "call", title = data.who.mil, name = lines[1].name, text = lines[1].text,
            freq = type(api.frequency) == "function" and api.frequency() or nil, aired = aired and caps.receive == true, transmit = caps.transmit, retune = caps.retune == true })
        Director.metrics.cards = Director.metrics.cards + 1
        if forced then Director.metrics.forced = Director.metrics.forced + 1 end
    elseif caps.receive ~= true and kind == "broadcast" and due and Director.on("crashfix_ending_card") then
        Director.hint(player, caps)
    end
    if caps.reason == "answer_radio" and kind == "broadcast" and due and not forced then Director.hint(player, caps) end
    return aired, caps, forced
end

function Director.hint(player, caps)
    local api = Director.api()
    if type(api.card) ~= "function" then return false end
    if not ProjectALife.EndingCallRun.winHintOnce(Director) then return false end
    Director.metrics.hints = Director.metrics.hints + 1
    return api.card(player, { id = "ending_hint", kind = "hint", ending = true, reason = tostring(caps.reason or "no_radio"),
        freq = type(api.frequency) == "function" and api.frequency() or nil })
end

function Director.offer(player, kind, name, text, options, now, seconds)
    local api = Director.api()
    if Director.ask ~= nil or type(api.ask) ~= "function" then return false end
    Director.seq = Director.seq + 1
    seconds = seconds or Director.numbers().askSeconds
    local ask = { id = "RADIO#ending#" .. tostring(Director.seq), kind = kind, byId = {}, expiresMs = now + seconds * 1000, radio = Director.radioSession == true }
    local rows = {}
    for index, option in ipairs(options) do
        rows[index] = { id = option.id, label = option.label, tone = option.tone or "normal" }
        ask.byId[option.id] = true
    end
    local payload = { id = ask.id, uid = "ending", name = name, kind = "callout", text = text, options = rows, seconds = seconds,
        autoOpen = (Director.radioSession == true or Director.followOpen == true) or nil }
    local sent = api.ask(player, payload)
    if sent ~= true then
        Director.out("answer strip not sent kind=" .. tostring(kind))
        return false
    end
    ask.payload = payload
    Director.out("answer strip sent kind=" .. tostring(kind) .. " id=" .. ask.id .. " open=" .. tostring(payload.autoOpen == true))
    Director.ask = ask
    Director.metrics.asks = Director.metrics.asks + 1
    return true
end

function Director.closeAsk(player, reason)
    local ask = Director.ask
    Director.ask = nil
    if ask == nil then return end
    local api = Director.api()
    if type(api.closeAsk) == "function" then api.closeAsk(player, ask.id, reason or "done") end
end

function Director.owns(id)
    return type(id) == "string" and string.sub(id, 1, 13) == "RADIO#ending#"
end

function Director.onAnswer(player, args)
    local ask = Director.ask
    if ask == nil or type(args) ~= "table" or args.id ~= ask.id then
        Director.out("answer option refused reason=stale_ask")
        return Director.refuse("stale_ask")
    end
    if ask.byId[args.option] ~= true then
        Director.out("answer option refused reason=bad_option")
        return Director.refuse("bad_option")
    end
    Director.out("answer option chosen kind=" .. tostring(ask.kind) .. " option=" .. tostring(args.option))
    local api = Director.api()
    local kind = ask.kind
    if Director.answerAsk(kind) and ask.radio ~= true and not Director.answerReady(player) then
        Director.ask = nil
        if type(api.closeAsk) == "function" then api.closeAsk(player, ask.id, "refused") end
        Director.hint(player, { reason = "answer_radio" })
        Director.answerRetry(api.hours())
        return Director.refuse("answer_radio")
    end
    if Director.answerAsk(kind) and ask.radio ~= true and Director.on("audtalk_ending_session") then Director.radioSession = true end
    Director.ask = nil
    if type(api.closeAsk) == "function" then api.closeAsk(player, ask.id, "answered") end
    Director.metrics.answers = Director.metrics.answers + 1
    Director.followOpen = true
    local first, second = Director.choose(player, kind, args.option, api.nowMs(), api.hours())
    Director.followOpen = nil
    return first, second
end

function Director.offerAnswer(player, now)
    local data = ProjectALife.EndingData
    return Director.offer(player, "answer", data.who.mil, data.lines.broadcast[1],
        { { id = "answer", label = data.options.answer, tone = "important" } }, now)
end

function Director.callWaiting()
    if not Director.on("ending_radio_answer") or not Director.on("ending_radio") then return false end
    if not (Director.load().stage == "broadcast" and Director.allowed()) then return false end
    if Director.on("ending_call_fixed_time") then return ProjectALife.EndingCallRun.winOpen(Director) end
    return true
end

function Director.answerFail(reason)
    Director.out("answer refused reason=" .. tostring(reason))
    return Director.refuse(reason)
end

function Director.answerCall(player)
    Director.out("answer requested stage=" .. tostring(Director.load().stage) .. " ask=" .. tostring(Director.ask ~= nil))
    if not Director.callWaiting() then return Director.answerFail("call_not_waiting") end
    local api = Director.api()
    if Director.ask ~= nil then
        local held = Director.ask
        if held.payload == nil or type(api.ask) ~= "function" then return true, "open" end
        if Director.answerReady(player) then
            Director.radioSession, held.radio = true, true
        end
        held.payload.autoOpen = true
        held.expiresMs = api.nowMs() + (tonumber(held.payload.seconds) or 10) * 1000
        local sent = api.ask(player, held.payload)
        Director.out("answer strip re-sent id=" .. tostring(held.id) .. " ok=" .. tostring(sent == true))
        return true, "open"
    end
    if not Director.answerReady(player) then
        Director.hint(player, { reason = "answer_radio" })
        return Director.answerFail("answer_radio")
    end
    local now, hours = api.nowMs(), api.hours()
    Director.radioSession = true
    local run = ProjectALife.EndingCallRun
    local opened, why = run.answerCall(Director, player, now, hours)
    if opened ~= true and why == "tree_off" then
        opened, why = Director.offerAnswer(player, now), "plain"
    end
    if opened ~= true then
        Director.radioSession = nil
        return Director.answerFail(why or "no_offer")
    end
    Director.metrics.radioCalls = (Director.metrics.radioCalls or 0) + 1
    Director.out("call tree opened via=" .. tostring(why))
    Director.save()
    return true, why
end

function Director.stepBroadcast(player, now, hours)
    local state, n = Director.load(), Director.numbers()
    if Director.on("ending_call_fixed_time") then
        ProjectALife.EndingCallRun.winStep(Director, player, now, hours)
    elseif hours >= state.nextAir then
        state.nextAir = hours + n.airEveryMinutes / 60
        if not ProjectALife.EndingCallRun.broadcast(Director, player, now, hours) then
            local aired, caps, forced = Director.airLines(player, "broadcast", Director.vars())
            if (caps.transmit == true or forced == true or Director.radioSession == true) and Director.on("ending_radio") then Director.offerAnswer(player, now) end
        end
        Director.save()
    end
    if Director.on("ending_flybys") and hours >= (state.nextFlyby or 0) then
        state.nextFlyby = hours + n.flybyEveryMinutes / 60
        local api = Director.api()
        if type(api.flybyLive) == "function" and api.flybyLive() < n.flybyMaxLive and type(api.flyby) == "function"
                and api.flyby(player) == true then
            Director.metrics.flybys = Director.metrics.flybys + 1
        end
    end
end

function Director.airReport()
    local lines = {}
    lines[1] = "Day 365 jump, the broadcast card is on screen"
    if Director.lastAired == true then
        lines[#lines + 1] = "aired on the Field Band"
    else
        lines[#lines + 1] = "not aired on the Field Band (channel busy or not loaded), card only"
    end
    lines[#lines + 1] = "radio: " .. tostring(Director.lastHear or "unknown")
    if Director.lastHear ~= "ok" then lines[#lines + 1] = "a player needs a powered radio set to the Field Band to hear it" end
    return table.concat(lines, ", ")
end

function Director.vars()
    local landHour = Director.numbers().landHour
    local rules = ProjectALife.EndingRules
    return rules.vars(landHour)
end

function Director.answered(player, now, hours, quiet)
    local state, api, n = Director.load(), Director.api(), Director.numbers()
    local rules = ProjectALife.EndingRules
    Director.closeAsk(player, "answered")
    state.answeredAt = hours
    state.landAt = rules.landAt(hours, api.tod(), n.leadDays, n.landHour)
    state.closeAt = state.landAt + n.stayMinutes / 60
    state.retries = 0
    ProjectALife.EndingCallRun.winAnswered(Director, player, hours)
    Director.stage("extraction")
    if quiet ~= true then Director.airLines(player, "reply", Director.vars()) end
    ProjectALife.EndingCallRun.warn(Director, player)
    Director.mark(player, true)
    Director.touchMission(player)
    Director.trackTask(player)
    return true
end

function Director.mark(player, on)
    local api = Director.api()
    local pad = ProjectALife.EndingRules.pad()
    if type(api.card) ~= "function" then return false end
    if on then
        return api.card(player, { id = "ending_zone", kind = "mark", x = pad.x, y = pad.y, name = "Extraction zone" })
    end
    return api.card(player, { id = "ending_zone", kind = "drop" })
end

function Director.touchMission(player)
    local api = Director.api()
    if type(api.missionSync) == "function" then api.missionSync(player) end
end

function Director.padSpec()
    local pad = ProjectALife.EndingRules.pad()
    local land = ProjectALife.EndingRules.landing(pad)
    return { x = land.x, y = land.y, z = pad.z, heading = land.heading, heightM = land.heightM, liftM = land.liftM }
end

function Director.spec()
    local data, rules = ProjectALife.EndingData, ProjectALife.EndingRules
    local regions = ProjectALife.TownRegions
    local n = data.numbers
    local spec
    if rules.legsOn(data) then
        local legs, segs, flown = rules.legs(data, regions)
        local cities = {}
        for index, leg in ipairs(legs) do cities[index] = leg.label end
        local last = legs[#legs]
        spec = { pad = Director.padSpec(), points = { legs[1].from, last.to }, lens = { 0, flown }, total = flown, flown = flown, legs = legs, segs = segs,
            durationMs = n.cutSeconds * 1000, cruiseM = Director.altitude("endingCruiseM", n.cruiseHeightM), cities = cities, talk = Director.on("ending2_talk") }
    else
        local points = rules.route(data, regions)
        local lens, total = rules.lengths(points)
        local flown = rules.flown(total, n.cutSeconds)
        local cities = rules.cities(points, lens, regions, 100, flown)
        table.insert(cities, 1, data.startLabel)
        spec = { pad = Director.padSpec(), points = points, lens = lens, total = total, flown = flown, durationMs = n.cutSeconds * 1000,
            cruiseM = Director.altitude("endingCruiseM", n.cruiseHeightM), cities = cities, talk = Director.on("ending2_talk") }
    end
    if Director.on("helienter2_fly") then
        spec.cruiseM = data.nh.simple.cruiseM
        if Director.on("ending_heli_view") then spec.cruiseM = math.min(spec.cruiseM, data.nh.view.cruiseM) end
    end
    if Director.on("helienter3_speed") then spec.liftMs = data.nh.simple.liftMs end
    if spec.pad.heightM > spec.cruiseM and Director.on("ending2_pad") then
        spec.liftTo = spec.pad.heightM + data.n2.liftAbove
        spec.descendRate = (spec.liftTo - spec.cruiseM) / data.n2.descentSeconds
    end
    return spec
end

function Director.padWork(player, px, py)
    local state, api, n = Director.load(), Director.api(), Director.numbers()
    if state.padBuilt ~= nil or type(api.buildPad) ~= "function" then return end
    local pad = ProjectALife.EndingRules.pad()
    if ProjectALife.EndingRules.distance(px, py, pad.x, pad.y) > n.padBuildRange then return end
    if pad.real == true and Director.on("ending2_pad") then
        local ready = type(api.squareReady) ~= "function" or api.squareReady(pad.x, pad.y, pad.z) == true
        if ready then
            state.padBuilt = true
            Director.save()
            Director.out("real helipad found in the map, nothing built")
            return
        end
        if not Director.on("ending2_pad_fallback") then
            state.padTries = (state.padTries or 0) + 1
            if state.padTries >= n.padTries then
                state.padBuilt = false
                Director.save()
                Director.out("pad skipped, the real helipad squares are not loaded")
            end
            return
        end
    end
    if not Director.on("crashfix_pad_build") then
        state.padBuilt = false
        Director.save()
        Director.out("pad skipped, the pad switch is off")
        return
    end
    local now = api.nowMs()
    if now < (Director.padWaitMs or 0) then return end
    Director.padWaitMs = now + n.padRetryMs
    state.padTries = (state.padTries or 0) + 1
    if api.buildPad(pad) == true then
        state.padBuilt = true
        Director.save()
        Director.out("pad built")
    elseif state.padTries >= n.padTries then
        state.padBuilt = false
        Director.save()
        Director.out("pad skipped, no roof squares to build on")
    end
end

function Director.spawnHeli(player, hours, instant)
    local api, n = Director.api(), Director.numbers()
    if Director.flight ~= nil or type(api.startFlight) ~= "function" then return false end
    local spec = Director.spec()
    local pad = spec.pad
    local approachM = Director.altitude("endingApproachM", n.approachHeightM)
    if Director.on("ending2_pad") and pad.heightM > approachM then approachM = pad.heightM + Director.altitude("endingApproachAbove", ProjectALife.EndingData.n2.approachAbove) end
    local flight = api.startFlight({ id = "ending_heli", pad = pad, approachTiles = n.approachTiles, approachHeightM = approachM,
        instant = instant == true })
    if flight == nil then return Director.refuse("no_heli") end
    ProjectALife.EndingFlight.arm(flight, spec)
    if Director.on("helienter_keepnear") then flight.lostGraceMs = ProjectALife.EndingData.nh.keepNear.lostGraceMs end
    if instant == true then
        flight.x, flight.y, flight.heightM, flight.phase = pad.x, pad.y, pad.heightM, "landed"
        flight.heading = pad.heading or flight.heading
    end
    flight.hp = nil
    Director.flight = flight
    Director.doorsOpen = nil
    Director.load().leaveAt = ProjectALife.EndingRules.leaveAt(Director.load(), hours)
    Director.out("heli started instant=" .. tostring(instant == true))
    if instant ~= true then ProjectALife.EndingCallRun.arrival(Director, player, "overhead", nil) end
    return true
end

function Director.heliGone()
    local api = Director.api()
    if Director.flight == nil then return true end
    if type(api.flightLive) == "function" and api.flightLive("ending_heli") == true then return false end
    Director.flight = nil
    return true
end

function Director.missed(player, hours)
    local state, n = Director.load(), Director.numbers()
    state.landAt = ProjectALife.EndingRules.nextTry(state.landAt, n.leadDays)
    state.closeAt = state.landAt + n.stayMinutes / 60
    state.retries = (state.retries or 0) + 1
    Director.metrics.missed = Director.metrics.missed + 1
    Director.save()
    if not ProjectALife.EndingCallRun.missed(Director, player, hours) then Director.airLines(player, "missed", Director.vars()) end
    Director.touchMission(player)
end

function Director.stepExtraction(player, now, hours, pos)
    local state, n = Director.load(), Director.numbers()
    local rules = ProjectALife.EndingRules
    local pad = rules.pad()
    Director.padWork(player, pos.x, pos.y)
    ProjectALife.EndingCallRun.remind(Director, player, hours)
    if Director.flight ~= nil then Director.heliGone() end
    if Director.flight ~= nil and Director.manualEntry(player, now, hours) then return end
    if Director.flight ~= nil then
        local flight = Director.flight
        if flight.phase == "landed" and flight.landedCounted ~= true then
            flight.landedCounted = true
            ProjectALife.EndingCallRun.arrival(Director, player, "landed", pos)
            Director.metrics.landed = Director.metrics.landed + 1
            state.leaveAt = rules.leaveAt(state, hours)
            Director.save()
        end
        if flight.phase == "landed" and hours >= (state.leaveAt or hours + 1) then
            flight.leave = true
            Director.closeAsk(player, "left")
        elseif rules.boardable(pos, pad, n, flight.phase == "landed") and Director.ask == nil and now >= Director.nextOfferMs then
            local data = ProjectALife.EndingData
            Director.nextOfferMs = now + n.reofferSeconds * 1000
            Director.offer(player, "board", data.who.pilot, data.lines.pilot.board,
                { { id = "board", label = data.options.board, tone = "important" }, { id = "stay", label = data.options.stay } }, now)
        end
        return
    end
    if rules.windowOpen(state, hours) then
        if hours >= state.closeAt then
            Director.missed(player, hours)
        elseif rules.distance(pos.x, pos.y, pad.x, pad.y) <= n.spawnRange then
            Director.spawnHeli(player, hours, false)
        end
    end
end

function Director.board(player, now, hours)
    Director.occRelease()
    if Director.on("ending2_rig") then return Director.boardRig(player, now, hours) end
    local api, n = Director.api(), Director.numbers()
    local data = ProjectALife.EndingData
    Director.load().boarded = true
    Director.stage("boarded")
    Director.metrics.boarded = Director.metrics.boarded + 1
    Director.cue("endingFade", { to = 1, ms = n.fadeMs })
    Director.later(now, n.fadeMs, function()
        if type(api.hidePlayer) == "function" then api.hidePlayer(player, true) end
        local pad = ProjectALife.EndingRules.pad()
        if type(api.placePlayer) == "function" then api.placePlayer(player, pad.x, pad.y, pad.z) end
        Director.cue("endingFade", { to = 0, ms = n.fadeMs })
        Director.pilotSay(data.lines.pilot.board)
    end)
    Director.later(now, n.fadeMs * 2 + 1200, function() Director.pilotAsk(player, api.nowMs()) end)
    Director.closeAsk(player, "answered")
end

function Director.rigPlace(player, flight, now)
    local api, rig = Director.api(), ProjectALife.EndingRig
    local data = ProjectALife.EndingData
    if type(api.placeRig) ~= "function" or player == nil or flight == nil then return false end
    Director.rig = rig.new()
    local fps = type(api.fps) == "function" and api.fps() or nil
    local x, y, z = rig.step(Director.rig, flight, now, data.numbers, data.n2, fps)
    api.placeRig(player, x, y, z)
    if type(api.settleRig) == "function" then api.settleRig(player) end
    return true
end

function Director.rigJump(player, flight, now)
    local api, n2 = Director.api(), ProjectALife.EndingData.n2
    Director.rig = nil
    Director.cue("endingFade", { to = 1, ms = n2.takeFadeMs })
    Director.later(now, n2.takeFadeMs + 100, function()
        if Director.cut == nil or Director.flight ~= flight then return end
        Director.rigPlace(player, flight, api.nowMs())
        flight.takeoff = true
        Director.later(api.nowMs(), n2.takeHoldMs, function()
            Director.cue("endingFade", { to = 0, ms = n2.takeInMs })
        end)
    end)
end

function Director.boardRig(player, now, hours)
    local n = Director.numbers()
    Director.load().boarded = true
    Director.stage("boarded")
    Director.metrics.boarded = Director.metrics.boarded + 1
    if Director.on("ending5_board") and Director.walkBegin(player, now) then
        Director.closeAsk(player, "answered")
        return
    end
    Director.boardFade(player, now, n.fadeMs, false)
end

function Director.walkBegin(player, now)
    local api, five = Director.api(), ProjectALife.EndingFive
    local flight = Director.flight
    if flight == nil or flight.phase ~= "landed" or type(api.walkTo) ~= "function" then return false end
    local pos = api.position(player)
    local pad = ProjectALife.EndingRules.pad()
    if pos == nil or math.abs((tonumber(pos.z) or 0) - pad.z) > 1.5 then return false end
    local x, y = five.doorPoint(flight)
    Director.walk = { x = x, y = y, z = pad.z, startMs = now, nextMs = now, issued = false }
    five.metrics.walks = five.metrics.walks + 1
    Director.out(string.format("boarding: walking to the door at %.1f,%.1f", x, y))
    return true
end

function Director.walkStep(player, now)
    local walk, api, five = Director.walk, Director.api(), ProjectALife.EndingFive
    local n5 = ProjectALife.EndingData.n5
    if walk == nil or now < walk.nextMs then return end
    walk.nextMs = now + n5.walkPollMs
    if not walk.issued then
        walk.issued = true
        if api.walkTo(player, walk.x, walk.y, walk.z) ~= true then return Director.walkEnd(player, now, "no_walk") end
    end
    local pos = api.position(player)
    local near = pos ~= nil and ProjectALife.EndingRules.distance(pos.x, pos.y, walk.x, walk.y) <= n5.walkReach
    if near then
        five.metrics.arrived = five.metrics.arrived + 1
        return Director.walkEnd(player, now, "arrived")
    end
    if now - walk.startMs >= n5.walkMaxMs then
        five.metrics.timeouts = five.metrics.timeouts + 1
        return Director.walkEnd(player, now, "timeout")
    end
end

function Director.walkEnd(player, now, why)
    local api, n5 = Director.api(), ProjectALife.EndingData.n5
    Director.walk = nil
    if type(api.walkStop) == "function" then api.walkStop(player) end
    ProjectALife.EndingFive.metrics.last = "walk " .. tostring(why)
    Director.out("boarding: " .. tostring(why))
    Director.boardFade(player, now, n5.walkFadeMs, why == "arrived")
end

function Director.boardFade(player, now, fadeMs, keepPos)
    local api = Director.api()
    local data = ProjectALife.EndingData
    Director.cue("endingFade", { to = 1, ms = fadeMs })
    Director.closeAsk(player, "answered")
    Director.later(now, fadeMs, function()
        local pad = ProjectALife.EndingRules.pad()
        if type(api.hidePlayer) == "function" then api.hidePlayer(player, true) end
        if type(api.lockPlayer) == "function" then api.lockPlayer(player, true) end
        if not keepPos and type(api.placePlayer) == "function" then api.placePlayer(player, pad.x, pad.y, pad.z) end
        if Director.seat(player) then Director.reveal(player) end
        if Director.on("ending2_bars") then Director.cue("endingBars", { on = true, ms = data.n2.barInMs }) end
        Director.rigBusy = true
        local wait = data.n2.rigReadyMs
        if Director.crew ~= nil and data.n3.seatWaitMs > wait then wait = data.n3.seatWaitMs end
        Director.waitRig(player, api.nowMs() + wait)
    end)
end

function Director.reveal(player)
    local api = Director.api()
    if Director.crew ~= nil and type(api.showPlayer) == "function" then return api.showPlayer(player) end
    if type(api.hidePlayer) == "function" then api.hidePlayer(player, false) end
    return true
end

function Director.crewCtx(player, now)
    local api = Director.api()
    return { api = api, flight = Director.flight, player = player, now = now or api.nowMs() }
end

function Director.seatBegin(player)
    local seats, api = ProjectALife.EndingSeats, Director.api()
    Director.crew = seats.new(api.nowMs())
    local ctx = Director.crewCtx(player)
    seats.begin(Director.crew, ctx)
    Director.crewEvents(player, seats.step(Director.crew, ctx))
    return Director.seated
end

function Director.crewEvents(player, events)
    for _, name in ipairs(events) do
        if name == "player_seated" then
            Director.seated = true
            Director.reveal(player)
        elseif name == "player_refused" or name == "player_lost" or name == "player_unseated" then
            Director.seated = false
            if name ~= "player_unseated" then Director.seatFallback(player, name) end
        elseif name == "camera_bad" then
            Director.seatFallback(player, name)
        end
    end
end

function Director.seatFallback(player, why)
    local api, seats = Director.api(), ProjectALife.EndingSeats
    local flight = Director.flight
    seats.fallback(Director.crew, Director.crewCtx(player), why)
    if type(api.unseatPlayer) == "function" then api.unseatPlayer(player, flight) end
    Director.seated = false
    if type(api.hidePlayer) == "function" then api.hidePlayer(player, true) end
    if Director.cut ~= nil and flight ~= nil and Director.on("ending2_rig") and type(api.placeRig) == "function" then
        Director.rigJump(player, flight, api.nowMs())
    end
end

function Director.crewStep(player, now)
    local seats = ProjectALife.EndingSeats
    if Director.crew == nil or Director.flight == nil then return end
    local ctx = Director.crewCtx(player, now)
    Director.crewEvents(player, seats.step(Director.crew, ctx))
    local uid = Director.crew ~= nil and Director.crew.pilot.uid or nil
    if uid ~= nil and Director.load().crewUid ~= uid then
        Director.load().crewUid = uid
        Director.save()
    end
end

function Director.crewRelease(player, why)
    local seats, api = ProjectALife.EndingSeats, Director.api()
    local crew = Director.crew
    local ctx = Director.crewCtx(player)
    if crew == nil and (seats == nil or player == nil or not Director.on("ending3_seat")) then return false end
    seats.release(crew, ctx)
    local state = Director.load()
    if state.crewUid ~= nil then
        if type(api.crewRetireUid) == "function" then api.crewRetireUid(state.crewUid) end
        state.crewUid = nil
        Director.save()
    end
    if crew ~= nil then Director.out("seats released (" .. tostring(why) .. ") " .. seats.qa(crew)) end
    Director.crew, Director.seated = nil, false
    return true
end

function Director.beginClose(flight)
    local n2, n3 = ProjectALife.EndingData.n2, ProjectALife.EndingData.n3
    if Director.crew == nil or not Director.seated then return false end
    flight.closeMs = n3.closeHoldMs
    Director.cue("endingBars", { on = false, ms = n2.barOutMs })
    Director.cue("endingFade", { to = 1, ms = n2.endFadeMs })
    return true
end

function Director.seat(player)
    local api = Director.api()
    Director.seated = false
    if Director.on("ending3_seat") and ProjectALife.EndingSeats ~= nil then return Director.seatBegin(player) end
    if not Director.on("ending2_seat") or type(api.seatPlayer) ~= "function" then return false end
    Director.seated = api.seatPlayer(player, Director.flight, ProjectALife.EndingData.n2.seat) == true
    Director.out("seat " .. (Director.seated and "taken" or "refused, the body stays hidden"))
    return Director.seated
end

function Director.waitRig(player, untilMs)
    local api, data = Director.api(), ProjectALife.EndingData
    local now = api.nowMs()
    local ready = true
    local pad = ProjectALife.EndingRules.pad()
    if type(api.squareReady) == "function" then ready = api.squareReady(pad.x, pad.y, pad.z) == true end
    if Director.crew ~= nil then
        Director.crewStep(player, now)
        if Director.crew ~= nil and not ProjectALife.EndingSeats.settled(Director.crew) then ready = false end
    end
    if not ready and now < untilMs then
        Director.later(now, data.n2.rigPollMs, function() Director.waitRig(player, untilMs) end)
        return false
    end
    Director.rigBusy = false
    Director.cue("endingFade", { to = 0, ms = Director.numbers().fadeMs })
    Director.pilotSay(data.lines.pilot.board)
    Director.later(now, Director.numbers().fadeMs + 1200, function() Director.pilotAsk(player, api.nowMs()) end)
    return true
end

function Director.pilotAsk(player, now)
    local data = ProjectALife.EndingData
    if Director.load().stage ~= "boarded" or Director.flight == nil then return false end
    Director.load().waiting = nil
    Director.offer(player, "pilot", data.who.pilot, data.lines.pilot.ready,
        { { id = "yes", label = data.options.yes, tone = "important" }, { id = "no", label = data.options.no } }, now)
    return true
end

function Director.choose(player, kind, option, now, hours)
    local state, n = Director.load(), Director.numbers()
    local data = ProjectALife.EndingData
    if kind == "call" and state.stage == "broadcast" then
        return ProjectALife.EndingCallRun.choose(Director, player, option, now, hours)
    elseif kind == "answer" and option == "answer" and state.stage == "broadcast" then
        return Director.answered(player, now, hours)
    elseif kind == "board" and option == "board" and state.stage == "extraction" and Director.flight ~= nil then
        Director.board(player, now, hours)
        return true
    elseif kind == "pilot" and state.stage == "boarded" then
        if option == "yes" then return Director.takeoff(player, now) end
        state.waiting = hours + n.waitMoreMinutes / 60
        Director.save()
        Director.pilotSay(ProjectALife.EndingRules.fill(data.lines.pilot.waiting, { minutes = n.waitMoreMinutes }))
        Director.offer(player, "again", data.who.pilot, ProjectALife.EndingRules.fill(data.lines.pilot.waiting, { minutes = n.waitMoreMinutes }),
            { { id = "again", label = data.options.again, tone = "important" } }, now)
        return true
    elseif kind == "again" and state.stage == "boarded" then
        return Director.takeoff(player, now)
    elseif kind == "talk" and state.stage == "cutscene" and ProjectALife.EndingTalk ~= nil then
        return ProjectALife.EndingTalk.onChoice(Director, option, now)
    end
    return false
end

function Director.stepBoarded(player, now, hours)
    local state = Director.load()
    if Director.manual and Director.flight ~= nil then
        local api = Director.api()
        if type(api.playerVehicle) == "function" and api.playerVehicle(player) == nil then return Director.manualLeft(player) end
    end
    if Director.flight == nil or Director.heliGone() then
        Director.eject(player)
        Director.stage("extraction")
        state.boarded = nil
        Director.walk = nil
        return
    end
    if Director.walk ~= nil then return end
    if state.waiting ~= nil then
        if hours >= state.waiting then
            state.waiting = nil
            Director.closeAsk(player, "timeout")
            Director.pilotAsk(player, now)
        elseif Director.ask == nil and now >= Director.nextOfferMs then
            local data, n = ProjectALife.EndingData, Director.numbers()
            Director.nextOfferMs = now + n.reofferSeconds * 1000
            Director.offer(player, "again", data.who.pilot, data.options.again,
                { { id = "again", label = data.options.again, tone = "important" } }, now)
        end
    elseif Director.ask == nil and now >= Director.nextOfferMs and Director.flight.phase == "landed" then
        Director.nextOfferMs = now + Director.numbers().reofferSeconds * 1000
        Director.pilotAsk(player, now)
    end
end

function Director.eject(player)
    local api = Director.api()
    Director.unlock(player)
    Director.rig, Director.rigBusy = nil, false
    if Director.on("ending2_rig") then
        local pad = ProjectALife.EndingRules.pad()
        if type(api.placePlayer) == "function" then api.placePlayer(player, pad.x, pad.y, pad.z) end
        Director.cue("endingBars", { on = false, ms = 0 })
        Director.cue("endingFade", { to = 0, ms = 0 })
    end
end

function Director.takeoff(player, now)
    local api, n = Director.api(), Director.numbers()
    local data = ProjectALife.EndingData
    if not Director.on("ending_cutscene") then return Director.refuse("cutscene_off") end
    local flight = Director.flight
    if flight == nil then return Director.refuse("no_heli") end
    local state = Director.load()
    state.waiting = nil
    Director.stage("cutscene")
    Director.closeAsk(player, "answered")
    Director.pilotSay(data.lines.pilot.go)
    if Director.manual and type(api.lockSeats) == "function" then api.lockSeats(flight, true)
    elseif type(api.lockPlayer) == "function" then api.lockPlayer(player, true) end
    local spec = flight.ending
    Director.cut = { startedMs = now, started = false, nextFxMs = now, nextFightMs = now + 3000, nextSoundMs = now, flames = {}, smokes = {},
        zombies = 0, corpses = 0, fights = 0, cities = spec.cities, km = (spec.flown or spec.total) / 1000 }
    state.cities, state.km = #spec.cities, (spec.flown or spec.total) / 1000
    local rigged = Director.on("ending2_rig") and type(api.placeRig) == "function" and not Director.seated
    local viewRig = Director.manual == true and Director.on("ending_heli_view") and Director.on("ending2_rig") and type(api.placeRig) == "function"
    local hand = viewRig or (Director.seated and not Director.manual and Director.on("ending5_hybrid") and Director.on("ending2_rig") and type(api.placeRig) == "function")
    Director.save()
    if hand then
        Director.handOff(player, flight, now)
        rigged = true
    elseif rigged then
        Director.rigJump(player, flight, now)
    else
        flight.takeoff = true
    end
    Director.metrics.cuts = Director.metrics.cuts + 1
    if not rigged and not Director.manual then Director.cue("endingFade", { to = 1, ms = 600 }) end
    if Director.on("ending2_bars") and (not Director.manual or viewRig) then Director.cue("endingBars", { on = true, ms = ProjectALife.EndingData.n2.barInMs }) end
    Director.cue("endingHush", { on = true })
    Director.cue("endingInterior", { on = true })
    return true
end

function Director.handOff(player, flight, now)
    local api, n2 = Director.api(), ProjectALife.EndingData.n2
    Director.cue("endingFade", { to = 1, ms = n2.takeFadeMs })
    Director.later(now, n2.takeFadeMs + 60, function()
        if Director.cut == nil or Director.flight ~= flight then return end
        if Director.manual == true then
            Director.manualRelease(player)
            if type(api.hidePlayer) == "function" then api.hidePlayer(player, true) end
            if type(api.lockPlayer) == "function" then api.lockPlayer(player, true) end
        else
            Director.seatLeave(player, flight)
        end
        Director.rigPlace(player, flight, api.nowMs())
        flight.takeoff = true
        Director.later(api.nowMs(), n2.takeHoldMs, function()
            Director.cue("endingFade", { to = 0, ms = n2.takeInMs })
        end)
    end)
end

function Director.seatLeave(player, flight)
    local api, seats = Director.api(), ProjectALife.EndingSeats
    seats.leave(Director.crew, Director.crewCtx(player), "take off")
    ProjectALife.EndingFive.metrics.handoffs = ProjectALife.EndingFive.metrics.handoffs + 1
    if type(api.unseatPlayer) == "function" then api.unseatPlayer(player, flight) end
    Director.seated = false
    if type(api.hidePlayer) == "function" then api.hidePlayer(player, true) end
end

function Director.followRig(flight, player, now)
    local api, data = Director.api(), ProjectALife.EndingData
    if type(api.placeRig) ~= "function" or player == nil then return false end
    if Director.rig == nil or Director.rig.view == true then return false end
    local fps = type(api.fps) == "function" and api.fps() or nil
    local x, y, z = ProjectALife.EndingRig.step(Director.rig, flight, now, data.numbers, data.n2, fps)
    return api.placeRig(player, x, y, z)
end

function Director.seatView(flight)
    local view = Director.rig
    if view == nil then view = {} Director.rig = view end
    local shift = ProjectALife.EndingRules.shiftFor(flight, Director.numbers())
    if not ProjectALife.EndingData.n3.viewShift then shift = 0 end
    view.x, view.y, view.view = flight.x + shift, flight.y + shift, true
    return view
end

function Director.follow(flight, player, now)
    local api, n = Director.api(), Director.numbers()
    if Director.seated then return Director.seatView(flight) end
    if Director.on("ending2_rig") and type(api.placeRig) == "function" then return Director.followRig(flight, player, now) end
    if type(api.placePlayer) ~= "function" or player == nil then return end
    local shift = ProjectALife.EndingRules.shiftFor(flight, n)
    api.placePlayer(player, flight.x + shift, flight.y + shift, 0)
end

function Director.fxRoom(cut, now, fx)
    local rules = ProjectALife.EndingRules
    rules.prune(cut.flames, now, fx.ttlMs)
    rules.prune(cut.smokes, now, fx.ttlMs)
end

function Director.fxBig(flight, now)
    local cut, api = Director.cut, Director.api()
    local fx = ProjectALife.EndingRules.fx()
    if fx ~= ProjectALife.EndingData.fxBig then fx = ProjectALife.EndingFive.fireFx(fx, type(api.fps) == "function" and api.fps() or nil) end
    local spent = ProjectALife.EndingFire.step(cut, flight, now, api, fx, flight.ending.pad, Director.view(flight))
    Director.metrics.flames = ProjectALife.EndingFire.metrics.lit
    Director.metrics.smokes = ProjectALife.EndingFire.metrics.smoked
    Director.burned = cut.tracked
    return spent
end

function Director.fxStep(flight, now)
    local cut, api = Director.cut, Director.api()
    if cut ~= nil and Director.on("ending_fire") and Director.on("ending2_fire") and ProjectALife.EndingFire ~= nil then
        return Director.fxBig(flight, now)
    end
    local fx = ProjectALife.EndingData.fx
    local rules = ProjectALife.EndingRules
    if cut == nil or now < cut.nextFxMs or not Director.on("ending_fire") then return end
    cut.nextFxMs = now + fx.everyMs
    Director.fxRoom(cut, now, fx)
    local pad = flight.ending.pad
    if rules.distance(flight.x, flight.y, pad.x, pad.y) < fx.safeRadius then return end
    local flameRoom = fx.realFire == true and rules.room(#cut.flames, fx.flamesMax, fx.perStep) or 0
    local smokeRoom = rules.room(#cut.smokes, fx.smokeMax, fx.perStep)
    local spots = rules.candidates(flight.x, flight.y, flight.heading, fx, api.random, fx.tries)
    for _, spot in ipairs(spots) do
        if flameRoom <= 0 and smokeRoom <= 0 then break end
        local square = type(api.topSquare) == "function" and api.topSquare(spot.x, spot.y, fx.topLevel) or nil
        if square ~= nil then
            if flameRoom > 0 and api.burn(square, "fire", fx) == true then
                cut.flames[#cut.flames + 1] = { at = now }
                flameRoom = flameRoom - 1
                Director.metrics.flames = Director.metrics.flames + 1
            elseif smokeRoom > 0 and api.burn(square, "smoke", fx) == true then
                cut.smokes[#cut.smokes + 1] = { at = now }
                smokeRoom = smokeRoom - 1
                Director.metrics.smokes = Director.metrics.smokes + 1
            end
        end
    end
end

function Director.fightStep(flight, now)
    local cut, api = Director.cut, Director.api()
    local fx = ProjectALife.EndingRules.fx()
    if cut == nil or now < cut.nextFightMs or not Director.on("ending_fights") or type(api.fight) ~= "function" then return end
    cut.nextFightMs = now + fx.fightEveryMs
    local spec = { ahead = fx.fightAhead, side = fx.fightSide, stride = 1 }
    local spot = ProjectALife.EndingRules.candidates(flight.x + math.cos(flight.heading) * fx.fightAhead * 0.5,
        flight.y + math.sin(flight.heading) * fx.fightAhead * 0.5, flight.heading, spec, api.random, 1)[1]
    local zombies = math.min(fx.zombiesPerFight, fx.zombiesCap - cut.zombies)
    local corpses = math.min(fx.corpsesPerFight, fx.corpsesCap - cut.corpses)
    if zombies <= 0 and corpses <= 0 then return end
    local made, bodies = api.fight(spot.x, spot.y, zombies, corpses, fx)
    cut.zombies, cut.corpses = cut.zombies + (made or 0), cut.corpses + (bodies or 0)
    cut.fights = cut.fights + 1
    Director.metrics.fights = Director.metrics.fights + 1
    Director.metrics.zombies = Director.metrics.zombies + (made or 0)
    Director.metrics.corpses = Director.metrics.corpses + (bodies or 0)
end

function Director.soundStep(flight, now)
    local cut = Director.cut
    local fx = ProjectALife.EndingRules.fx()
    if cut == nil or now < cut.nextSoundMs or not Director.on("ending_audio") then return end
    local api = Director.api()
    cut.nextSoundMs = now + fx.soundEveryMs * (0.6 + api.random() * 0.8)
    local cues = api.random() < 0.3 and fx.gunCues or fx.cues
    local name = cues[math.floor(api.random() * #cues) % #cues + 1]
    local distance = 40 + api.random() * 50
    local angle = api.random() * math.pi * 2
    Director.cue("endingCue", { name = name, x = flight.x + math.cos(angle) * distance, y = flight.y + math.sin(angle) * distance, z = 0 })
end

function Director.onStep(flight, now, phase)
    if flight == nil or flight.kind ~= "ending" then return end
    local state = Director.load()
    local api = Director.api()
    if state.stage ~= "cutscene" or Director.cut == nil then return end
    local player = api.player()
    if flight.phase == "cutscene" and Director.cut.started ~= true then
        Director.cut.started = true
        Director.cut.cutStartMs = now
        Director.cut.burstUntil = now + ProjectALife.EndingData.fxBig.burstMs
        Director.cue("endingMusic", { on = true })
        Director.cue("endingFade", { to = 0, ms = 1500 })
    end
    if phase == "done" then
        Director.finishCut(player, now)
        return
    end
    Director.drain(flight, player, now)
    Director.follow(flight, player, now)
    if Director.crew ~= nil then Director.crewStep(player, now) end
    if flight.phase == "cutscene" then
        Director.pace(flight, now)
        Director.battle(flight, now)
    end
    if flight.phase == "talk" and Director.on("ending2_talk") and ProjectALife.EndingTalk ~= nil then
        Director.fxStep(flight, now)
        Director.soundStep(flight, now)
        ProjectALife.EndingTalk.step(Director, flight, player, now)
    end
    if flight.phase == "cutscene" then
        Director.fxStep(flight, now)
        Director.fightStep(flight, now)
        Director.soundStep(flight, now)
    end
end

function Director.view(flight)
    local rig = Director.rig
    if rig ~= nil and rig.x ~= nil then return rig end
    return flight
end

function Director.drain(flight, player, now)
    local events = flight.events
    if events ~= nil and #events > 0 then
        flight.events = {}
        local n2, cut = ProjectALife.EndingData.n2, Director.cut
        for index = 1, #events do
            local name = events[index]
            if name == "out" then
                Director.cue("endingFade", { to = 1, ms = n2.cutOutMs })
            elseif name == "jump" then
                Director.rig = nil
                if not Director.seated then Director.rigPlace(player, flight, now) end
                if Director.crew ~= nil then ProjectALife.EndingSeats.cut(Director.crew, now) end
                cut.burstUntil = now + ProjectALife.EndingData.fxBig.burstMs
                if cut.fire ~= nil then cut.fire.queue, cut.fire.head, cut.fire.cur = {}, 1, nil end
                Director.metrics.legs = (Director.metrics.legs or 0) + 1
            elseif name == "in" then
                Director.cue("endingFade", { to = 0, ms = n2.cutInMs })
            end
        end
    end
    if flight.cutStage == 2 then
        local api = Director.api()
        local px, py = Director.loadPoint(flight)
        flight.holdBlack = type(api.squareReady) == "function" and px ~= nil and api.squareReady(px, py, 0) ~= true
    end
end

function Director.loadPoint(flight)
    if Director.seated then return flight.x, flight.y end
    local rig = Director.rig
    if rig ~= nil and rig.x ~= nil then return rig.x, rig.y end
    return nil
end

function Director.pace(flight, now)
    local api, n2, cut = Director.api(), ProjectALife.EndingData.n2, Director.cut
    local px, py = Director.loadPoint(flight)
    if not Director.on("ending2_pace") or type(api.squareReady) ~= "function" or px == nil then
        flight.pace = 1
        return
    end
    if now < (cut.nextPaceMs or 0) then return end
    cut.nextPaceMs = now + n2.paceEveryMs
    local cosH, sinH = math.cos(flight.heading), math.sin(flight.heading)
    local ready = api.squareReady(px, py, 0) == true
        and api.squareReady(px + cosH * n2.paceLook, py + sinH * n2.paceLook, 0) == true
    local pace = flight.pace or 1
    if ready then
        pace = math.min(1, pace + 0.25)
        cut.paceLowAt = nil
    else
        pace = math.max(n2.paceMin, pace * 0.6)
        cut.paceLowAt = cut.paceLowAt or now
        cut.slowed = (cut.slowed or 0) + 1
        if now - cut.paceLowAt > n2.paceStallMs then pace = 1 end
    end
    flight.pace = pace
end

function Director.battleCfg()
    local data = ProjectALife.EndingData
    if Director.on("ending5_battle") then return data.battleFive end
    return data.battle
end

function Director.battle(flight, now)
    local cut, api = Director.cut, Director.api()
    local battle = ProjectALife.EndingBattle
    if battle == nil or not Director.on("ending2_battle") or (flight.speed or 0) < 1 or Director.rig == nil then return end
    battle.step(cut, Director.view(flight), flight.heading, flight.leg or 1, now, api, Director.battleCfg(), ProjectALife.EndingRules.fx())
    Director.battles = cut.battle
end

function Director.stats(player, preview)
    local api, state = Director.api(), Director.load()
    local rules = ProjectALife.EndingRules
    local stats = { days = rules.survivedDays(api.survivedHours(player)), cities = state.cities, km = state.km }
    if Director.on("ending2_talk") and ProjectALife.EndingTalk ~= nil then stats.talk = ProjectALife.EndingTalk.rows(state) end
    if type(api.counts) == "function" then
        local zombies, humans = api.counts(player)
        stats.zombies, stats.humans = zombies, humans
    end
    ProjectALife.EndingStats.attach(Director, player, stats, preview)
    return stats
end

function Director.finishCut(player, now)
    local state = Director.load()
    local cut = Director.cut
    Director.cut = nil
    if Director.manual then
        local pad = ProjectALife.EndingRules.pad()
        Director.manualRelease(player)
        local api = Director.api()
        if type(api.placePlayer) == "function" then api.placePlayer(player, pad.x, pad.y, pad.z) end
    end
    if Director.crew ~= nil then
        local pad = ProjectALife.EndingRules.pad()
        local api = Director.api()
        Director.crewRelease(player, "flight over")
        if type(api.placePlayer) == "function" then api.placePlayer(player, pad.x, pad.y, pad.z) end
    end
    Director.metrics.finished = Director.metrics.finished + 1
    Director.cue("endingMusic", { on = false })
    Director.cue("endingInterior", { on = false })
    Director.cue("endingHush", { on = false })
    state.finishedAt = now
    Director.stage("ending")
    Director.shown = false
    if Director.on("ending2_bars") and Director.on("ending_slides") then
        local n2 = ProjectALife.EndingData.n2
        Director.shown = true
        Director.cue("endingBars", { on = false, ms = n2.barOutMs })
        Director.cue("endingFade", { to = 1, ms = n2.endFadeMs })
        Director.later(now, n2.endFadeMs + 200, function()
            Director.shown = false
            Director.showEnding(player)
        end)
        return cut
    end
    Director.showEnding(player)
    return cut
end

function Director.showEnding(player)
    if Director.shown == true then return false end
    if not Director.on("ending_slides") then
        Director.shown = true
        return Director.finish(player, "skip")
    end
    Director.shown = true
    Director.cue("endingFade", { to = 1, ms = 0 })
    Director.cue("endingSlides", { stats = Director.stats(player), keep = Director.numbers().keepPlaying == true })
    return true
end

function Director.unlock(player)
    local api = Director.api()
    if Director.manual then Director.manualRelease(player) end
    ProjectALife.EndingVision.off(player)
    Director.occRelease()
    Director.crewRelease(player, "unlock")
    if Director.seated and type(api.unseatPlayer) == "function" then api.unseatPlayer(player, Director.flight) end
    Director.seated = false
    if type(api.lockPlayer) == "function" then api.lockPlayer(player, false) end
    if type(api.hidePlayer) == "function" then api.hidePlayer(player, false) end
end

function Director.finish(player, choice)
    local api = Director.api()
    Director.unlock(player)
    local pad = ProjectALife.EndingRules.pad()
    if type(api.placePlayer) == "function" then api.placePlayer(player, pad.x, pad.y, pad.z) end
    Director.cue("endingBars", { on = false, ms = 0 })
    Director.cue("endingFade", { to = 0, ms = 600 })
    Director.cue("endingHush", { on = false })
    Director.load().choice = choice
    Director.stage("done")
    Director.mark(player, false)
    Director.touchMission(player)
    Director.shown = false
    return true
end

function Director.onChoice(player, choice)
    if Director.load().stage ~= "ending" then return false end
    return Director.finish(player, choice == "keep" and "keep" or "menu")
end

function Director.doorSync(force)
    if not Director.on("helienter_unlock") then return false end
    local api, state, enter = Director.api(), Director.load(), ProjectALife.EndingEnter
    local flight = Director.flight
    if flight == nil then
        Director.doorsOpen = nil
        return false
    end
    if type(api.heliDoors) ~= "function" then return false end
    local open = enter.doorsOpen(state.stage, flight.phase, flight.leave == true)
    if Director.doorsOpen == open and force ~= true then return false end
    if api.heliDoors(flight, open) ~= true then return false end
    Director.doorsOpen = open
    if open then enter.metrics.opened = enter.metrics.opened + 1 else enter.metrics.closed = enter.metrics.closed + 1 end
    Director.out("heli doors " .. (open and "unlocked" or "locked"))
    return true
end

function Director.enterInfo(player)
    local api, rules = Director.api(), ProjectALife.EndingRules
    local flight = Director.flight
    local info = Director.taskInfo(player)
    local pos = type(api.position) == "function" and api.position(player) or nil
    info.flightPhase = flight ~= nil and flight.phase or nil
    info.leaving = flight ~= nil and flight.leave == true
    info.boardable = pos ~= nil and rules.boardable(pos, rules.pad(), Director.numbers(), flight ~= nil and flight.phase == "landed") == true
    return info
end

function Director.enterRequest(player)
    if not Director.on("helienter_route") then return false, "row_off" end
    if not Director.allowed() then return false, "not_allowed" end
    local api, enter = Director.api(), ProjectALife.EndingEnter
    local now = api.nowMs()
    if now < (Director.enterAtMs or 0) then return false, "debounce" end
    Director.enterAtMs = now + ProjectALife.EndingData.nh.requestGapMs
    local info = Director.enterInfo(player)
    local phase = enter.phase(info)
    enter.metrics.last = phase
    if phase == "open" and Director.on("helienter2_simple") then return true, "manual" end
    if phase == "open" and Director.walk == nil then
        Director.closeAsk(player, "answered")
        Director.board(player, now, api.hours())
        enter.metrics.routed = enter.metrics.routed + 1
        Director.out("vanilla enter routed to the boarding")
        return true, "board"
    end
    if phase == "inside" then return true, "inside" end
    local text = enter.hint(phase, info)
    if text ~= nil then
        enter.metrics.hints = enter.metrics.hints + 1
        Director.cue("endingHint", { text = text, phase = phase })
    end
    return false, phase
end

function Director.guardSample(player, flight)
    local api, state, enter = Director.api(), Director.load(), ProjectALife.EndingEnter
    local car = type(api.playerVehicle) == "function" and api.playerVehicle(player) or nil
    local vehicle = "none"
    if car ~= nil and enter.isAircraft(car) then vehicle = enter.isEnding(car) and "ending" or "other" end
    local sample = { vehicle = vehicle, stage = state.stage, crew = Director.crew ~= nil, seated = Director.seated == true,
        rig = Director.rig ~= nil, busy = Director.rigBusy == true, walking = Director.walk ~= nil,
        expectView = Director.on("ending2_rig") and type(api.placeRig) == "function", flight = flight ~= nil,
        flightLive = flight ~= nil and (type(api.flightLive) ~= "function" or api.flightLive("ending_heli") == true),
        phase = flight ~= nil and flight.phase or nil, squareOk = true, manual = Director.manual == true,
        entryOpen = Director.on("helienter2_simple") and flight ~= nil and flight.phase == "landed" and flight.leave ~= true }
    if flight ~= nil and flight.x ~= nil then sample.pos = { x = flight.x, y = flight.y, h = flight.heightM } end
    if flight ~= nil and type(api.squareReady) == "function" then
        local px, py = Director.loadPoint(flight)
        if px ~= nil then sample.squareOk = api.squareReady(px, py, 0) == true end
    end
    return sample, car
end

function Director.guardStep(player, now)
    if not Director.on("helienter_guard") then return false end
    if now < (Director.guardNextMs or 0) then return false end
    local api, enter = Director.api(), ProjectALife.EndingEnter
    local cfg = ProjectALife.EndingData.nh.guard
    Director.guardNextMs = now + cfg.everyMs
    if Director.guard == nil then Director.guard = enter.newGuard() end
    local sample, car = Director.guardSample(player, Director.flight)
    if sample.vehicle == "none" and car == nil and sample.stage ~= "boarded" and sample.stage ~= "cutscene" and type(api.position) == "function" then
        local pos = api.position(player)
        if pos ~= nil then Director.groundPos = { x = pos.x, y = pos.y, z = pos.z } end
    end
    local reason, kind = enter.guardStep(Director.guard, sample, now, cfg)
    if reason == nil then return false end
    enter.metrics.guards = enter.metrics.guards + 1
    enter.metrics.guard = reason
    Director.out("view guard: " .. reason .. " (" .. kind .. "), restoring")
    if kind == "soft" then
        Director.cue("endingFade", { to = 0, ms = 300 })
        if type(api.settleRig) == "function" then api.settleRig(player) end
        return true
    end
    return Director.abortView(player, now, reason, car)
end

function Director.abortView(player, now, reason, car)
    local api, state = Director.api(), Director.load()
    local rules, n = ProjectALife.EndingRules, Director.numbers()
    local stage = state.stage
    local pad = rules.pad()
    Director.walk = nil
    if type(api.walkStop) == "function" then api.walkStop(player) end
    Director.timers = {}
    Director.crewRelease(player, "view guard")
    Director.unlock(player)
    if car ~= nil and type(api.exitVehicle) == "function" then api.exitVehicle(player, car) end
    Director.rig, Director.rigBusy, Director.cut = nil, false, nil
    local hours = api.hours()
    if stage == "cutscene" and Director.flight ~= nil and type(api.stopFlight) == "function" then api.stopFlight("ending_heli") end
    if stage == "cutscene" then
        Director.flight = nil
        state.guardAborts = (state.guardAborts or 0) + 1
    elseif Director.flight ~= nil and Director.heliGone() then
        Director.flight = nil
    end
    Director.closeAsk(player, "answered")
    Director.cue("endingBars", { on = false, ms = 0 })
    Director.cue("endingFade", { to = 0, ms = 300 })
    Director.cue("endingHush", { on = false })
    Director.cue("endingMusic", { on = false })
    Director.cue("endingInterior", { on = false })
    local ground = Director.groundPos
    if (stage == "cutscene" or stage == "boarded") and type(api.placePlayer) == "function" then
        local ax, ay, az = rules.spot(pad, "arrive")
        api.placePlayer(player, ax, ay, az)
    elseif ground ~= nil and car ~= nil and type(api.placePlayer) == "function" then
        api.placePlayer(player, ground.x, ground.y, ground.z)
    end
    if type(api.settleRig) == "function" then api.settleRig(player) end
    if stage == "cutscene" and (state.guardAborts or 0) >= ProjectALife.EndingData.nh.guard.abortsBeforeEnding then
        Director.out("view guard: " .. tostring(state.guardAborts) .. " aborted flights, the ending screen follows")
        state.finishedAt = now
        Director.stage("ending")
        Director.shown = false
        return true
    end
    if stage == "boarded" or stage == "cutscene" then
        state.boarded, state.waiting = nil, nil
        if stage == "cutscene" or Director.flight == nil then
            state.landAt, state.closeAt, state.leaveAt = hours, hours + n.stayMinutes / 60, nil
            state.retries = 0
        end
        Director.stage("extraction")
    end
    Director.doorsOpen = nil
    Director.touchMission(player)
    Director.trackTask(player)
    return true
end

function Director.manualEntry(player, now, hours)
    if not Director.on("helienter2_simple") then return false end
    local api, enter = Director.api(), ProjectALife.EndingEnter
    local flight = Director.flight
    if flight.phase ~= "landed" or flight.leave == true or type(api.playerVehicle) ~= "function" then return false end
    local car = api.playerVehicle(player)
    if car == nil or not enter.isEnding(car) then return false end
    local seat = type(car.getSeat) == "function" and tonumber(car:getSeat(player)) or nil
    if seat ~= nil and Director.on("helienter3_seats") and enter.blockedSeat(seat) then return Director.movePassenger(player, car, flight) end
    Director.boardManual(player, now, hours, car)
    return true
end

function Director.boardManual(player, now, hours, car)
    local api, n = Director.api(), Director.numbers()
    local data = ProjectALife.EndingData
    Director.load().boarded = true
    Director.manual, Director.seated, Director.manualTry, Director.seatMoves = true, true, 0, 0
    Director.manualSeat = type(car.getSeat) == "function" and tonumber(car:getSeat(player)) or nil
    Director.stage("boarded")
    Director.metrics.boarded = Director.metrics.boarded + 1
    Director.closeAsk(player, "answered")
    ProjectALife.EndingMem.enter(player, Director.heliLog)
    Director.pilotSay(data.lines.pilot.board)
    Director.later(now, n.fadeMs + 1200, function() Director.pilotAsk(player, api.nowMs()) end)
    Director.out("player entered the helicopter by hand, seat " .. tostring(Director.manualSeat))
    return true
end

function Director.manualRelease(player)
    if Director.manual ~= true then return false end
    local api = Director.api()
    Director.manual, Director.seated, Director.manualSeat, Director.manualTry = false, false, nil, 0
    ProjectALife.EndingVision.off(player)
    if type(api.lockSeats) == "function" then api.lockSeats(Director.flight, false) end
    local car = type(api.playerVehicle) == "function" and api.playerVehicle(player) or nil
    if car ~= nil and type(api.exitVehicle) == "function" then api.exitVehicle(player, car) end
    return true
end

function Director.manualLeft(player)
    local state = Director.load()
    Director.manualRelease(player)
    state.boarded, state.waiting = nil, nil
    Director.closeAsk(player, "left")
    Director.stage("extraction")
    return true
end

function Director.manualKeep(player, now)
    if Director.manual ~= true or Director.load().stage ~= "cutscene" then return false end
    local api = Director.api()
    local car = type(api.playerVehicle) == "function" and api.playerVehicle(player) or nil
    if car ~= nil then
        Director.manualTry = 0
        return false
    end
    local flight = Director.flight
    if flight == nil or type(api.seatPlayer) ~= "function" or Director.manualTry >= ProjectALife.EndingData.nh.simple.reseatMax then return false end
    Director.manualTry = Director.manualTry + 1
    api.seatPlayer(player, flight, Director.manualSeat or ProjectALife.EndingData.n2.seat, Director.manualTry)
    return true
end

function Director.movePassenger(player, car, flight)
    local api, enter = Director.api(), ProjectALife.EndingEnter
    Director.seatMoves = (Director.seatMoves or 0) + 1
    if type(api.exitVehicle) == "function" then api.exitVehicle(player, car) end
    local seat = enter.freeSeat(car)
    if seat == nil or Director.seatMoves > ProjectALife.EndingData.nh.seats.moveMax or type(api.seatPlayer) ~= "function" then return true end
    api.seatPlayer(player, flight, seat, Director.seatMoves)
    Director.out("front seat refused, moved to seat " .. tostring(seat))
    return true
end

function Director.occStep(player, now)
    if not Director.on("helienter3_seats") then return false end
    local api, flight, occ = Director.api(), Director.flight, Director.occ
    local stage = Director.load().stage
    if flight == nil or flight.leave == true or (stage ~= "extraction" and stage ~= "boarded" and stage ~= "cutscene") then
        if occ ~= nil then Director.occRelease() end
        return false
    end
    if type(api.crewSpawn) ~= "function" or type(api.crewBody) ~= "function" or type(api.seatNpc) ~= "function" then return false end
    local seats = ProjectALife.EndingData.nh.seats
    if occ == nil then
        if flight.phase ~= "landed" or stage ~= "extraction" then return false end
        occ = { startMs = now, rows = {} }
        local stay = Director.on("heliend_crew_stay")
        for index, seat in ipairs(seats.occupied) do
            if stay and type(api.seatTaken) == "function" and api.seatTaken(flight, seat) == true then
                occ.rows[index] = { seat = seat, status = "taken", tries = 0 }
            else
                local id = api.crewSpawn({ now = now + index, seat = seat, flight = flight })
                occ.rows[index] = { seat = seat, id = id, status = id ~= nil and "wait" or "gone", tries = 0 }
            end
        end
        Director.occ = occ
        Director.out("front seats: crew requested for " .. tostring(#seats.occupied) .. " seats")
    end
    if Director.on("heliend_crew_stay") then return Director.occSeat(occ, flight, api, seats, now) end
    for _, row in ipairs(occ.rows) do
        if row.status == "wait" then
            local body = api.crewBody(row.id)
            if body ~= nil and row.tries < seats.crewTries then
                row.tries = row.tries + 1
                if api.seatNpc(body, flight, row.seat, row.tries) == true then
                    row.status, row.body = "seated", body
                end
            elseif body ~= nil or now - occ.startMs > seats.crewWaitMs then
                row.status = "gone"
            end
        end
    end
    return true
end

Director.crewPermanent = { seat_taken = true, seat_missing = true, in_other_vehicle = true, no_vehicle = true }

function Director.occSeat(occ, flight, api, seats, now)
    for _, row in ipairs(occ.rows) do
        if row.status == "wait" then
            local body = api.crewBody(row.id)
            if body ~= nil then
                local ok, why = false, nil
                while not ok and row.tries < math.min(2, seats.crewTries) do
                    row.tries = row.tries + 1
                    ok, why = api.seatNpc(body, flight, row.seat, row.tries)
                    if Director.crewPermanent[tostring(why)] then break end
                end
                if ok == true then
                    row.status, row.body = "seated", body
                else
                    Director.crewDrop(row, api, "seat refused (" .. tostring(why) .. ")")
                end
            elseif now - occ.startMs > seats.crewWaitMs then
                Director.crewDrop(row, api, "no body after " .. tostring(seats.crewWaitMs) .. " ms")
            end
        end
    end
    return true
end

function Director.crewDrop(row, api, why)
    row.status = "gone"
    if row.id ~= nil and row.retired ~= true and type(api.crewRetire) == "function" then
        api.crewRetire(row.id)
        row.retired = true
    end
    Director.metrics.crewDropped = (Director.metrics.crewDropped or 0) + 1
    Director.out("front seat " .. tostring(row.seat) .. ": " .. tostring(why) .. ", crewman removed")
end

function Director.occRelease()
    local occ, api = Director.occ, Director.api()
    if occ == nil then return false end
    Director.occ = nil
    for _, row in ipairs(occ.rows) do
        if row.status == "seated" and row.body ~= nil and type(api.unseatNpc) == "function" then api.unseatNpc(row.body, Director.flight, row.seat) end
        if row.id ~= nil and type(api.crewRetire) == "function" then api.crewRetire(row.id) end
    end
    return true
end

function Director.crewHold(player, now)
    if not Director.on("helisq_crew_hold") or now < (Director.holdNextMs or 0) then return false end
    local flight = Director.flight
    if flight == nil then return false end
    local api, n3 = Director.api(), ProjectALife.EndingData.n3
    Director.holdNextMs = now + n3.holdEveryMs
    local airborne = flight.phase ~= "landed"
    if Director.occ ~= nil then
        for _, row in ipairs(Director.occ.rows) do Director.holdRow(row, flight, airborne, api, n3) end
    end
    if Director.crew ~= nil and Director.load().stage == "cutscene" then Director.holdPilot(player, now) end
    return true
end

function Director.holdRow(row, flight, airborne, api, n3)
    if row.status == "gone" then
        if row.id ~= nil and row.retired ~= true and type(api.crewRetire) == "function" then
            api.crewRetire(row.id)
            row.retired = true
            Director.out("front seat " .. tostring(row.seat) .. ": crewman without a seat removed")
        end
        return
    end
    if row.status ~= "seated" or row.body == nil or type(api.seatIndex) ~= "function" then return end
    if api.seatIndex(row.body, flight) == row.seat then return end
    row.lost = (row.lost or 0) + 1
    if row.lost <= n3.reseatMax and api.seatNpc(row.body, flight, row.seat, row.lost) == true then
        Director.out("front seat " .. tostring(row.seat) .. ": crewman seated again (" .. row.lost .. ")")
        return
    end
    if airborne or row.lost > n3.reseatMax or Director.on("heliend_crew_stay") then
        row.status = "gone"
        Director.holdRow(row, flight, airborne, api, n3)
    end
end

function Director.holdPilot(player, now)
    local crew = Director.crew
    local p = crew.pilot
    if p.status == "seated" or p.status == "want" then ProjectALife.EndingSeats.pilotStep(crew, Director.crewCtx(player, now)) end
    if p.status == "failed" and p.id ~= nil and p.retired ~= true then
        local api = Director.api()
        if type(api.crewRetire) == "function" then api.crewRetire(p.id) end
        p.retired, p.status = true, "gone"
        Director.out("pilot has no seat for the flight, removed")
    end
end

function Director.allowed()
    local rules = ProjectALife.EndingRules
    local compat = ProjectALife.MapCompat
    if compat ~= nil and compat.blocks("ending") then return false end
    return rules.on("ending_master") and rules.allowed(rules.environment())
end

function Director.tick()
    if not Director.allowed() then return end
    local api = Director.api()
    Director.metrics.ticks = Director.metrics.ticks + 1
    Director.step(api.nowMs(), api.hours())
end

function Director.step(now, hours)
    local api = Director.api()
    local state = Director.load()
    local player = api.player()
    if player == nil or api.alive(player) ~= true then
        if player ~= nil and Director.crew ~= nil then Director.crewRelease(player, "player down") end
        if Director.manual then Director.manualRelease(player) end
        return
    end
    Director.runTimers(now)
    if Director.walk ~= nil then Director.walkStep(player, now) end
    Director.taskSync(player, now)
    Director.manualKeep(player, now)
    Director.guardStep(player, now)
    Director.doorSync()
    Director.occStep(player, now)
    Director.crewHold(player, now)
    if Director.crew ~= nil then
        if Director.flight == nil or (type(api.flightLive) == "function" and api.flightLive("ending_heli") ~= true) then
            Director.crewRelease(player, "heli gone")
        elseif state.stage == "boarded" then
            Director.crewStep(player, now)
        end
    end
    local pos = api.position(player)
    if pos == nil then return end
    local stage = state.stage
    if state.padBuilt == true and Director.padCued ~= true then
        Director.padCued = true
        local pad = ProjectALife.EndingRules.pad()
        Director.cue("endingPad", { x = pad.x, y = pad.y, z = pad.z, on = true })
    end
    if Director.ask ~= nil and now > Director.ask.expiresMs + 1500 then
        if Director.ask.kind == "call" then ProjectALife.EndingCallRun.expired(Director, hours) end
        Director.closeAsk(player, "timeout")
    end
    if Director.burned ~= nil and Director.cut == nil and ProjectALife.EndingFire ~= nil then
        ProjectALife.EndingFire.putOut(Director.burned, api, ProjectALife.EndingRules.fx())
        if #Director.burned == 0 then Director.burned = nil end
    end
    if Director.battles ~= nil and Director.cut == nil and ProjectALife.EndingBattle ~= nil then
        ProjectALife.EndingBattle.cleanup(Director.battles, api, ProjectALife.EndingData.battle)
        if #Director.battles.groups == 0 then Director.battles = nil end
    end
    if stage == "idle" then
        if ProjectALife.EndingRules.due(api.survivedHours(player), Director.numbers().day) and Director.begin(hours) then
            Director.stepBroadcast(player, now, hours)
        end
    elseif stage == "broadcast" then Director.stepBroadcast(player, now, hours)
    elseif stage == "extraction" then Director.stepExtraction(player, now, hours, pos)
    elseif stage == "boarded" then Director.stepBoarded(player, now, hours)
    elseif stage == "ending" then
        if Director.shown ~= true then
            Director.unlock(player)
            Director.showEnding(player)
        end
    elseif stage == "cutscene" and Director.cut == nil then
        Director.stage("ending")
    end
end

function Director.recover()
    local state = Director.load()
    Director.flight, Director.cut, Director.ask, Director.shown, Director.timers = nil, nil, nil, false, {}
    local api = Director.api()
    local player = api.player()
    if state.stage == "boarded" or state.stage == "cutscene" then
        if player ~= nil then ProjectALife.EndingVision.clear(player) end
        if player ~= nil then Director.eject(player) end
        Director.stage(state.stage == "cutscene" and "ending" or "extraction")
        state.boarded = nil
    end
    if player ~= nil and type(api.restoreFlags) == "function" then api.restoreFlags(player, true) end
    return state.stage
end

function Director.journalOn()
    if not Director.on("ending_extraction") then return false end
    local stage = Director.load().stage
    if Director.on("ending5_task") then
        return stage == "broadcast" or stage == "extraction" or stage == "boarded" or stage == "cutscene" or stage == "ending"
    end
    return stage == "extraction" or stage == "boarded"
end

function Director.taskInfo(player)
    local api, state = Director.api(), Director.load()
    local rules = ProjectALife.EndingRules
    local pad = rules.pad()
    local pos = type(api.position) == "function" and api.position(player) or nil
    local dist = pos ~= nil and rules.distance(pos.x, pos.y, pad.x, pad.y) or 0
    local hours = type(api.hours) == "function" and api.hours() or 0
    return { stage = state.stage, asked = Director.ask ~= nil or (Director.metrics.asks or 0) > 0, dist = dist, z = pos ~= nil and pos.z or 0,
        padZ = pad.z, boardRadius = Director.numbers().boardRadius, landAt = state.landAt,
        closeAt = state.closeAt, leaveAt = state.leaveAt, hours = hours }
end

function Director.decorate5(player, out)
    local mission = ProjectALife.EndingFive.task(Director.taskInfo(player))
    out.missions[mission.id] = mission
    return true
end

function Director.trackTask(player)
    local api = Director.api()
    if not Director.on("ending5_track") or type(api.missionTrack) ~= "function" then return false end
    local done = api.missionTrack(player, ProjectALife.EndingData.n5.trackId) == true
    if done then ProjectALife.EndingFive.metrics.tracked = ProjectALife.EndingFive.metrics.tracked + 1 end
    return done
end

function Director.taskSync(player, now)
    if not Director.on("ending5_task") or not Director.journalOn() or now < (Director.taskSyncMs or 0) then return false end
    Director.taskSyncMs = now + ProjectALife.EndingData.n5.taskSyncMs
    local info = Director.taskInfo(player)
    local key = tostring(info.stage) .. ":" .. tostring(ProjectALife.EndingFive.taskAt(info)) .. ":" .. tostring(math.floor(info.dist / 10))
        .. ":" .. tostring(info.landAt) .. ":" .. tostring(info.leaveAt)
    if key == Director.taskKey then return false end
    Director.taskKey = key
    ProjectALife.EndingFive.metrics.syncs = ProjectALife.EndingFive.metrics.syncs + 1
    Director.touchMission(player)
    return true
end

function Director.decorate(player, out)
    if not Director.journalOn() or type(out) ~= "table" or type(out.missions) ~= "table" then return false end
    if Director.on("ending5_task") then return Director.decorate5(player, out) end
    local state, data, rules = Director.load(), ProjectALife.EndingData, ProjectALife.EndingRules
    local pad = rules.pad()
    local vars = Director.vars()
    local at = state.stage == "boarded" and 2 or 1
    local stages = {}
    for index, text in ipairs(data.task.stages) do
        stages[index] = { text = rules.fill(text, vars), detail = "", done = index < at, current = index == at }
    end
    out.missions.ending_extraction = { id = "ending_extraction", title = data.task.title, subtitle = data.task.subtitle, summary = rules.fill(data.task.summary, vars),
        state = "active", stage = at, stages = stages, target = { x = pad.x, y = pad.y } }
    return true
end

function Director.digest(player)
    if not Director.journalOn() then return "" end
    local state = Director.load()
    return "|e" .. tostring(state.stage) .. ":" .. tostring(state.landAt) .. ":" .. tostring(state.retries) .. (Director.on("ending5_task") and (":" .. tostring(Director.taskKey)) or "")
end

function Director.qaLine()
    local state, m = Director.load(), Director.metrics
    return string.format("EndingDirector stage=%s landAt=%s retries=%s airs=%d nextAir=%s cards=%d hints=%d forced=%d hear=%s aired=%s flybys=%d asks=%d answers=%d landed=%d boarded=%d cuts=%d flames=%d smokes=%d fights=%d zombies=%d corpses=%d missed=%d refused=%d pad=%s padTries=%s last=%s",
        tostring(state.stage), tostring(state.landAt), tostring(state.retries), m.airs, tostring(state.nextAir), m.cards, m.hints, m.forced,
        tostring(Director.lastHear), tostring(Director.lastAired), m.flybys, m.asks, m.answers, m.landed, m.boarded,
        m.cuts, m.flames, m.smokes, m.fights, m.zombies, m.corpses, m.missed, m.refused, tostring(state.padBuilt), tostring(state.padTries), tostring(m.last)) .. Director.qaExtra()
end

function Director.landQa()
    local flight = Director.flight
    if flight == nil then return "" end
    local land = ProjectALife.EndingRules.landing(ProjectALife.EndingRules.pad())
    return string.format(" land=%.2f,%.2f,%.3f hdg=%.2f lift=%.3f now=%.2f,%.2f,%.3f:%s", land.x, land.y, land.heightM / 2.44949, land.heading,
        land.liftM, flight.x or 0, flight.y or 0, (flight.heightM or 0) / 2.44949, tostring(flight.phase))
end

function Director.fiveQa()
    local five, state = ProjectALife.EndingFive, Director.load()
    local client = ProjectALife.EndingClient
    local cut = Director.cut
    local text = five.qa()
    local at, player = "-", Director.api().player()
    if Director.journalOn() and player ~= nil then at = five.taskAt(Director.taskInfo(player)) end
    text = text .. string.format(" task=%s/%d journal=%s music=%s", tostring(at), #ProjectALife.EndingData.task5.stages,
        tostring(Director.journalOn()), client ~= nil and tostring(client.musicPath or "idle") or "none")
    if cut ~= nil and cut.fire ~= nil then
        text = text .. string.format(" fire5=%d/%d cap=%s", #cut.flames, #cut.smokes, tostring(cut.fire.cap))
    end
    if state.stage == "extraction" and ProjectALife.EndingData.n5 ~= nil then text = text .. " walk=" .. tostring(Director.walk ~= nil) end
    return text
end

function Director.qaExtra()
    local rig, fire, talk = ProjectALife.EndingRig, ProjectALife.EndingFire, ProjectALife.EndingTalk
    local out = {}
    out[#out + 1] = Director.landQa()
    if rig ~= nil then out[#out + 1] = string.format(" rig=%d/%d/%d", rig.metrics.steps, rig.metrics.snaps, rig.metrics.hitches) end
    if fire ~= nil then out[#out + 1] = string.format(" fire=%d/%d/%d/%d", fire.metrics.chunks, fire.metrics.probes, fire.metrics.lit, fire.metrics.putOut) end
    if ProjectALife.EndingSeats ~= nil then out[#out + 1] = ProjectALife.EndingSeats.qa(Director.crew) end
    local battle = ProjectALife.EndingBattle
    if battle ~= nil then out[#out + 1] = string.format(" battle=%d/%d/%d/%d", battle.metrics.battles, battle.metrics.groups, battle.metrics.npcs, battle.metrics.retired) end
    if talk ~= nil then out[#out + 1] = string.format(" talk=%d/%d/%d", talk.metrics.asked, talk.metrics.answered, talk.metrics.silent) end
    out[#out + 1] = ProjectALife.EndingStats.qa(Director)
    out[#out + 1] = Director.fiveQa()
    out[#out + 1] = ProjectALife.EndingEnter.qa()
    out[#out + 1] = ProjectALife.EndingVision.qa()
    out[#out + 1] = ProjectALife.EndingMem.qa()
    return table.concat(out)
end

function Director.admin(player, action)
    local api = Director.api()
    if not Director.on("ending_admin") then return { ok = false, text = "Ending admin rows are off" } end
    local now, hours = api.nowMs(), api.hours()
    local state = Director.load()
    local pad = ProjectALife.EndingRules.pad()
    local card = ProjectALife.EndingStats.admin(Director, player, action)
    if card ~= nil then return card end
    if action == "ending_qa" then return { ok = true, text = Director.qaLine() }
    elseif action == "ending_reset" then
        Director.unlock(player)
        if Director.flight ~= nil and type(api.stopFlight) == "function" then api.stopFlight("ending_heli") end
        for key in pairs(state) do state[key] = nil end
        state.stage = "idle"
        Director.flight, Director.cut, Director.ask, Director.shown, Director.timers = nil, nil, nil, false, {}
        Director.save()
        Director.mark(player, false)
        Director.cue("endingFade", { to = 0, ms = 0 })
        Director.cue("endingHush", { on = false })
        Director.cue("endingMusic", { on = false })
        Director.cue("endingInterior", { on = false })
        Director.touchMission(player)
        return { ok = true, text = "Ending reset to idle" }
    elseif action == "ending_day365" then
        if state.stage ~= "idle" then return { ok = false, text = "Ending is already at stage " .. tostring(state.stage) } end
        Director.begin(hours)
        ProjectALife.EndingCallRun.winForce(Director, hours)
        Director.forceCard = true
        return { ok = true, text = "Day 365 reached, the broadcast starts on the next tick and its card shows even without a radio" }
    elseif action == "ending_jump" then
        if state.stage == "idle" then Director.begin(hours) end
        if state.stage ~= "broadcast" then return { ok = false, text = "Ending is already at stage " .. tostring(state.stage) } end
        state.nextAir = hours
        ProjectALife.EndingCallRun.winForce(Director, hours)
        Director.forceCard = true
        Director.lastAired, Director.lastHear = nil, nil
        Director.stepBroadcast(player, now, hours)
        return { ok = true, text = Director.airReport() }
    elseif action == "ending_skip" then
        if state.stage == "idle" then Director.begin(hours) end
        if state.stage == "broadcast" then Director.answered(player, now, hours) end
        if state.stage ~= "extraction" then return { ok = false, text = "Skip needs the broadcast or extraction stage, now " .. tostring(state.stage) } end
        if type(api.placePlayer) == "function" then
            local ax, ay, az = ProjectALife.EndingRules.spot(pad, "arrive")
            api.placePlayer(player, ax, ay, az)
        end
        state.landAt, state.closeAt, state.padBuilt, state.padTries = hours, hours + Director.numbers().stayMinutes / 60, nil, nil
        Director.save()
        Director.touchMission(player)
        return { ok = true, text = "Skipped ahead: the pad is built and the helicopter lands as the roof loads, then the boarding prompt shows" }
    elseif action == "ending_broadcast" then
        if state.stage == "idle" then Director.begin(hours) end
        state.nextAir = hours
        state.nextFlyby = hours
        ProjectALife.EndingCallRun.winForce(Director, hours)
        Director.forceCard = true
        Director.save()
        return { ok = true, text = "Broadcast forced for the next tick, stage " .. tostring(state.stage) .. ", its card shows even without a radio" }
    elseif action == "ending_answer" then
        if state.stage == "idle" then Director.begin(hours) end
        if state.stage ~= "broadcast" then return { ok = false, text = "Answer needs the broadcast stage, now " .. tostring(state.stage) } end
        Director.answered(player, now, hours)
        return { ok = true, text = "Answered, landing at hour " .. tostring(state.landAt) }
    elseif action == "ending_goto" then
        if type(api.placePlayer) == "function" then
            local vx, vy, vz = ProjectALife.EndingRules.spot(pad, "visit")
            api.placePlayer(player, vx, vy, vz)
        end
        return { ok = true, text = "Moved next to the " .. tostring(pad.label) }
    elseif action == "ending_heli" then
        if state.stage == "idle" then Director.begin(hours) end
        if state.stage == "broadcast" then Director.answered(player, now, hours) end
        if type(api.placePlayer) == "function" then
            local vx, vy, vz = ProjectALife.EndingRules.spot(pad, "visit")
            api.placePlayer(player, vx, vy, vz)
        end
        state.landAt, state.closeAt, state.padBuilt = hours, hours + Director.numbers().stayMinutes / 60, nil
        Director.save()
        Director.padWaitMs = 0
        Director.padWork(player, pad.x, pad.y)
        local ok = Director.spawnHeli(player, hours, false)
        return { ok = ok == true, text = ok and "Helicopter coming in" or "Helicopter refused: " .. tostring(Director.metrics.last) }
    elseif action == "ending_cutscene" then
        if state.stage == "idle" then Director.begin(hours) end
        if state.stage == "broadcast" then Director.answered(player, now, hours) end
        if type(api.placePlayer) == "function" then api.placePlayer(player, pad.x, pad.y, pad.z) end
        state.padBuilt = nil
        Director.padWaitMs = 0
        Director.padWork(player, pad.x, pad.y)
        if Director.flight == nil and not Director.spawnHeli(player, hours, true) then
            return { ok = false, text = "Helicopter refused: " .. tostring(Director.metrics.last) }
        end
        Director.flight.phase = "landed"
        local land = ProjectALife.EndingRules.landing(pad)
        Director.flight.x, Director.flight.y, Director.flight.heightM = land.x, land.y, land.heightM
        Director.flight.heading = land.heading
        state.stage = "boarded"
        Director.save()
        if type(api.hidePlayer) == "function" then api.hidePlayer(player, true) end
        Director.takeoff(player, now)
        return { ok = true, text = "Cutscene running" }
    elseif action == "ending_end" then
        state.stage = "ending"
        Director.shown = false
        Director.save()
        Director.showEnding(player)
        return { ok = true, text = "Ending screen shown" }
    end
    return { ok = false, text = "Unknown ending action " .. tostring(action) }
end

return Director
