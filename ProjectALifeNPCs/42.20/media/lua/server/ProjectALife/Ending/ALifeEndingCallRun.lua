require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Ending/ALifeEndingData"
require "ProjectALife/Ending/ALifeEndingRules"
require "ProjectALife/Ending/ALifeEndingCallData"
require "ProjectALife/Ending/ALifeEndingCall"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingCallRun ~= nil then return ProjectALife.EndingCallRun end

local Run = { metrics = { offers = 0, choices = 0, leaves = 0, refused = 0, reminders = 0, failures = 0, arrivals = 0, warnings = 0, impacts = 0, cuts = 0, resumes = 0 } }
ProjectALife.EndingCallRun = Run

function Run.call(d)
    local state = d.load()
    state.call = ProjectALife.EndingCall.repair(state.call)
    return state.call
end

function Run.nameOf(d, player)
    local api = d.api()
    local name
    if type(api.playerName) == "function" then name = api.playerName(player) end
    if type(name) ~= "string" or name == "" then
        pcall(function() name = player:getDescriptor():getForename() end)
    end
    if type(name) ~= "string" or name == "" then
        pcall(function() name = player:getUsername() end)
    end
    if type(name) ~= "string" or name == "" then name = "survivor" end
    return name
end

function Run.worldFacts(d, player, items, perks)
    local api, data = d.api(), ProjectALife.EndingCallData
    local facts = { rep = 0, mil = nil, companions = 0, items = {}, perks = {} }
    local rep = type(api.repFacts) == "function" and api.repFacts(player) or nil
    if type(rep) == "table" and tonumber(rep.score) ~= nil then facts.rep = tonumber(rep.score) end
    local reputation = ProjectALife.Reputation
    if reputation ~= nil and type(reputation.snapshotFor) == "function" then
        local ok, view = pcall(reputation.snapshotFor, player)
        if ok and type(view) == "table" and type(view.relations) == "table" then
            for _, relation in ipairs(view.relations) do
                for _, id in ipairs(data.facts.milFactions) do
                    if relation.factionId == id then
                        if relation.status == "hostile" then facts.mil = "hostile"
                        elseif relation.status == "friendly" and facts.mil ~= "hostile" then facts.mil = "friendly" end
                    end
                end
            end
        end
    end
    local companions = ProjectALife.Companions
    if companions ~= nil and type(companions.roster) == "function" and type(companions.playerKey) == "function" then
        local ok, list = pcall(companions.roster, companions.playerKey(player))
        if ok and type(list) == "table" then facts.companions = #list end
    end
    for item in pairs(items) do
        local has = false
        pcall(function() has = player:getInventory():containsTypeRecurse((string.gsub(item, "^Base%.", ""))) == true end)
        if has then facts.items[item] = true end
    end
    for perk in pairs(perks) do
        pcall(function() facts.perks[perk] = tonumber(player:getPerkLevel(Perks.FromString(perk))) or 0 end)
    end
    return facts
end

function Run.facts(d, player)
    local api = d.api()
    local items, perks = ProjectALife.EndingCall.wanted()
    if type(api.callFacts) == "function" then
        local facts = api.callFacts(player, items, perks)
        if type(facts) == "table" then return facts end
    end
    return Run.worldFacts(d, player, items, perks)
end

function Run.speaker(key)
    return ProjectALife.EndingCallData.who[key]
end

function Run.airLines(d, who, rawLines, vars, lead)
    local out = {}
    local data = ProjectALife.EndingCallData
    local Call = ProjectALife.EndingCall
    if lead ~= nil then
        out[#out + 1] = { who = "mil", name = vars.name, text = lead, color = data.who.player.color }
    end
    local speaker = data.who[who]
    for _, text in ipairs(rawLines) do
        out[#out + 1] = { who = "mil", name = speaker.name, text = Call.fill(text, vars), color = speaker.color }
    end
    return out
end

function Run.say(d, player, lines)
    local api = d.api()
    if type(api.air) ~= "function" then return false end
    return api.air(lines) == true
end

function Run.card(d, player, id, who, lines, aired)
    local api = d.api()
    local caps = d.hearing(player)
    if caps.receive ~= true or type(api.card) ~= "function" then return false end
    local speaker = Run.speaker(who)
    return api.card(player, { id = id, kind = "call", title = Run.speaker("op").name, name = speaker.name, text = lines[1] ~= nil and lines[1].text or "",
        freq = type(api.frequency) == "function" and api.frequency() or nil, aired = aired and caps.receive == true, transmit = caps.transmit, retune = caps.retune == true })
end

function Run.notice(d, player, id, title, text, ttl)
    local api = d.api()
    if type(api.card) ~= "function" then return false end
    return api.card(player, { id = id, kind = "notice", title = title, text = text, ttl = ttl })
end

function Run.warn(d, player)
    if not ProjectALife.EndingCall.row("endingdlg_warning") then return false end
    local data = ProjectALife.EndingCallData
    local shown = Run.notice(d, player, "ending_call_warning", data.notice.title, data.notice.text, data.numbers.noticeTtlMs)
    if shown then Run.metrics.warnings = Run.metrics.warnings + 1 end
    return shown
end

function Run.impact(d, player, text)
    local data = ProjectALife.EndingCallData
    d.seq = d.seq + 1
    local shown = Run.notice(d, player, "ending_call_impact_" .. tostring(d.seq), data.notice.impactTitle, text, data.notice.impactTtlMs)
    if shown then Run.metrics.impacts = Run.metrics.impacts + 1 end
    return shown
end

function Run.merge(into, from)
    if type(from) ~= "table" then return end
    for key, value in pairs(from) do into[key] = value end
end

function Run.openFlags(d, call)
    local state = d.load()
    call.flags.openChannel = true
    state.openChannel = true
end

function Run.midnight(d, hours)
    local api = d.api()
    local tod = type(api.tod) == "function" and tonumber(api.tod()) or 0
    return hours - tod + 24
end

function Run.offerNode(d, player, now, hours, lead, skipAir)
    local Call, data = ProjectALife.EndingCall, ProjectALife.EndingCallData
    local call = Run.call(d)
    local nodeId = call.node or data.numbers.startNode
    local node = Call.node(nodeId)
    if node == nil or d.ask ~= nil then return false end
    local facts = Run.facts(d, player)
    local options = Call.visible(nodeId, call, facts)
    if #options == 0 then return false end
    local vars = Call.vars(Run.nameOf(d, player))
    local raw = Call.lines(nodeId, call, facts)
    local speaker = Run.speaker(node.who)
    local rows, texts = {}, {}
    for index, option in ipairs(options) do
        rows[index] = { id = option.id, label = Call.fill(option.label, vars), tone = option.tone or "normal" }
    end
    for index, text in ipairs(raw) do texts[index] = Call.fill(text, vars) end
    if not d.offer(player, "call", speaker.name, table.concat(texts, ", "), rows, now, data.numbers.askSeconds) then return false end
    call.node = nodeId
    call.visits[nodeId] = (tonumber(call.visits[nodeId]) or 0) + 1
    d.out("call node " .. tostring(nodeId) .. " options=" .. tostring(#options))
    Run.merge(call.flags, node.set)
    Run.openFlags(d, call)
    if node.cutToday == true and call.cutAt == nil then call.cutAt = Run.midnight(d, hours) end
    if skipAir ~= true then Run.say(d, player, Run.airLines(d, node.who, raw, vars, lead)) end
    Run.metrics.offers = Run.metrics.offers + 1
    d.save()
    return true
end

function Run.startLines(d, player, hours)
    local Call, data = ProjectALife.EndingCall, ProjectALife.EndingCallData
    local call = Run.call(d)
    local facts = Run.facts(d, player)
    local vars = Call.vars(Run.nameOf(d, player))
    local out = {}
    local pre = ProjectALife.EndingData.lines.broadcast
    local speaker = Run.speaker("op")
    if call.flags.returning ~= true then
        for index = 1, 3 do
            out[#out + 1] = { who = "mil", name = ProjectALife.EndingData.who.mil, text = Call.fill(pre[index], vars), color = speaker.color }
        end
    end
    for _, line in ipairs(Run.airLines(d, Call.node(data.numbers.startNode).who, Call.lines(data.numbers.startNode, call, facts), vars, nil)) do
        out[#out + 1] = line
    end
    return out
end

function Run.cut(d, player, hours)
    local data = ProjectALife.EndingCallData
    local Call = ProjectALife.EndingCall
    local call = Run.call(d)
    local vars = Call.vars(Run.nameOf(d, player))
    local lines = Run.airLines(d, "op", data.cut.lines, vars, nil)
    local aired = Run.say(d, player, lines)
    Run.card(d, player, "ending_call_cut", "op", lines, aired)
    d.closeAsk(player, "cut")
    call.cutAt = nil
    call.node = nil
    call.visits, call.asked = {}, {}
    call.flags.returning = true
    call.flags.cutOff = true
    call.coolUntil = hours + data.numbers.cutHoursAfter
    Run.metrics.cuts = Run.metrics.cuts + 1
    Call.emit("cut", { hours = hours })
    d.save()
end

function Run.broadcast(d, player, now, hours)
    local Call, data = ProjectALife.EndingCall, ProjectALife.EndingCallData
    if not Call.treeOn() then return false end
    local call = Run.call(d)
    if call.outcome ~= nil and (data.outcomes[call.outcome].answer == true) then return false end
    if call.cutAt ~= nil and hours >= call.cutAt then Run.cut(d, player, hours) end
    if call.coolUntil ~= nil then
        if hours < call.coolUntil then
            d.airLines(player, "broadcast", d.vars())
            return true
        end
        call.coolUntil = nil
        call.outcome = nil
        d.save()
    end
    local startId = data.numbers.startNode
    if call.node ~= nil and call.node ~= startId then
        local caps = d.hearing(player)
        Run.metrics.resumes = Run.metrics.resumes + 1
        if caps.transmit == true or call.forced == true or d.radioSession == true then Run.offerNode(d, player, now, hours, nil, false) end
        return true
    end
    call.node = nil
    local lines = Run.startLines(d, player, hours)
    local aired, caps, forced = d.airLines(player, "broadcast", d.vars(), lines)
    if forced == true then call.forced = true end
    if caps.transmit == true or forced == true or d.radioSession == true then Run.offerNode(d, player, now, hours, nil, true) end
    return true
end

function Run.quiet(d, player)
    local data = ProjectALife.EndingCallData
    for _, text in ipairs(data.quiet.lines) do
        d.cue("endingSay", { who = "mil", name = data.quiet.name, text = text })
    end
end

function Run.answerCall(d, player, now, hours)
    local Call, data = ProjectALife.EndingCall, ProjectALife.EndingCallData
    if not Call.treeOn() then return false, "tree_off" end
    local call = Run.call(d)
    if call.outcome ~= nil and data.outcomes[call.outcome].answer == true then return false, "done" end
    if call.cutAt ~= nil and hours >= call.cutAt then Run.cut(d, player, hours) end
    if call.coolUntil ~= nil then
        if hours < call.coolUntil then
            Run.quiet(d, player)
            return false, "cooling"
        end
        call.coolUntil = nil
        call.outcome = nil
        d.save()
    end
    if call.node ~= nil and call.node ~= data.numbers.startNode then
        Run.metrics.resumes = Run.metrics.resumes + 1
        return Run.offerNode(d, player, now, hours, nil, false), "resume"
    end
    call.node = nil
    local lines = Run.startLines(d, player, hours)
    if not Run.offerNode(d, player, now, hours, nil, true) then return false, "no_offer" end
    Run.say(d, player, lines)
    for _, line in ipairs(lines) do d.cue("endingSay", { who = "mil", name = line.name, text = line.text }) end
    return true, "start"
end

function Run.winClock(d)
    local api = d.api()
    return type(api.tod) == "function" and tonumber(api.tod()) or 0
end

function Run.winLog(d, player, text)
    local api, rules = d.api(), ProjectALife.EndingRules
    local survived = type(api.survivedHours) == "function" and api.survivedHours(player) or 0
    local win = d.load().callWin
    local forced = type(win) == "table" and win.forced == true and " forced-by-dev(day counter not set)" or ""
    d.out(string.format("call %s day=%d hour=%s%s", text, rules.survivedDays(survived), rules.clock(Run.winClock(d)), forced))
end

function Run.winPlan(d, hours)
    local n = d.numbers()
    local open = hours - Run.winClock(d) + n.callHour
    if open + n.callWindowHours <= hours then open = open + 24 end
    if open < hours then open = hours end
    return open, open + n.callWindowHours
end

function Run.winState(d, hours)
    local state = d.load()
    local win = state.callWin
    if type(win) ~= "table" or type(win.phase) ~= "string" or tonumber(win.openAt) == nil or tonumber(win.endAt) == nil then
        win = { phase = "waiting", n = 0 }
        win.openAt, win.endAt = Run.winPlan(d, hours)
        state.callWin = win
        d.save()
    end
    return win
end

function Run.winOpen(d)
    local win = d.load().callWin
    if type(win) ~= "table" or win.phase ~= "offered" then return false end
    local api = d.api()
    local hours = api.hours()
    if hours >= win.endAt then return false end
    local call = Run.call(d)
    return not (call.coolUntil ~= nil and hours < call.coolUntil)
end

function Run.winHintOnce(d)
    if not d.on("ending_call_fixed_time") then return true end
    local win = d.load().callWin
    if type(win) ~= "table" then return true end
    local key = tostring(win.phase) .. ":" .. tostring(win.n)
    if win.hinted == key then return false end
    win.hinted = key
    return true
end

function Run.winAir(d, player, now, hours)
    d.callDue = true
    if not Run.broadcast(d, player, now, hours) then
        local _, caps, forced = d.airLines(player, "broadcast", d.vars())
        if (caps.transmit == true or forced == true or d.radioSession == true) and d.on("ending_radio") then d.offerAnswer(player, now) end
    end
    d.callDue = false
end

function Run.winClose(d, player, win, hours)
    d.closeAsk(player, "expired")
    d.radioSession = nil
    Run.winLog(d, player, "expired")
    local days = tonumber(d.numbers().callRepeatDays) or 0
    win.hinted = nil
    if days > 0 then
        local step = 24 * days
        local skip = hours >= win.endAt + step and math.floor((hours - win.endAt) / step) or 0
        win.openAt, win.endAt = win.openAt + step * (skip + 1), win.endAt + step * (skip + 1)
        win.phase = "waiting"
    else
        win.phase = "expired"
    end
    d.save()
    return true
end

function Run.winStep(d, player, now, hours)
    local call = Run.call(d)
    if call.cutAt ~= nil and hours >= call.cutAt then Run.cut(d, player, hours) end
    local win = Run.winState(d, hours)
    if win.phase == "waiting" then
        if hours < win.openAt then return false end
        local cooling = call.coolUntil ~= nil and hours < call.coolUntil
        if hours >= win.endAt or (cooling and call.coolUntil >= win.endAt) then return Run.winClose(d, player, win, hours) end
        if cooling then return false end
        win.phase, win.n, win.hinted = "offered", (tonumber(win.n) or 0) + 1, nil
        Run.winLog(d, player, "offered")
        Run.winAir(d, player, now, hours)
        d.save()
    elseif win.phase == "offered" then
        if hours >= win.endAt then return Run.winClose(d, player, win, hours) end
    end
    return true
end

function Run.winForce(d, hours)
    if not d.on("ending_call_fixed_time") then return false end
    local state = d.load()
    local win = state.callWin
    if type(win) == "table" and win.phase == "answered" then return false end
    state.callWin = { phase = "waiting", n = type(win) == "table" and tonumber(win.n) or 0, openAt = hours, endAt = hours + d.numbers().callWindowHours, forced = true }
    return true
end

function Run.winAnswered(d, player, hours)
    if not d.on("ending_call_fixed_time") then return false end
    local state = d.load()
    local win = state.callWin
    if type(win) ~= "table" then
        win = { n = 0, openAt = hours, endAt = hours }
        state.callWin = win
    end
    if win.phase == "answered" then return false end
    win.phase = "answered"
    Run.winLog(d, player, "answered")
    return true
end

function Run.expired(d, hours)
    local Call, data = ProjectALife.EndingCall, ProjectALife.EndingCallData
    if d.on("ending_call_fixed_time") then return false end
    if not Call.treeOn() then return false end
    local state = d.load()
    local call = Run.call(d)
    if state.stage ~= "broadcast" or call.node == nil or call.coolUntil ~= nil then return false end
    local soon = hours + data.numbers.resumeMinutes / 60
    if state.nextAir == nil or state.nextAir > soon then state.nextAir = soon end
    return true
end

function Run.find(nodeId, optionId)
    local node = ProjectALife.EndingCall.node(nodeId)
    if node == nil then return nil end
    for _, option in ipairs(node.opts) do
        if option.id == optionId then return option end
    end
    return nil
end

function Run.choose(d, player, optionId, now, hours)
    local Call = ProjectALife.EndingCall
    local call = Run.call(d)
    local nodeId = call.node
    local option = nodeId ~= nil and Run.find(nodeId, optionId) or nil
    if option == nil then
        Run.metrics.refused = Run.metrics.refused + 1
        return false
    end
    Run.metrics.choices = Run.metrics.choices + 1
    if #call.path >= 40 then table.remove(call.path, 1) end
    call.path[#call.path + 1] = nodeId .. ">" .. optionId
    if option.once == true then call.asked[Call.askedKey(nodeId, optionId)] = true end
    Run.merge(call.flags, option.set)
    local vars = Call.vars(Run.nameOf(d, player))
    local label = Call.fill(option.label, vars)
    if option.impact ~= nil then Run.impact(d, player, Call.fill(option.impact, vars)) end
    if option.leaf ~= nil then return Run.finish(d, player, option.leaf, label, now, hours) end
    call.node = option.to
    d.save()
    if not Run.offerNode(d, player, now, hours, label, false) then call.lead = label end
    return true
end

function Run.finish(d, player, leafId, label, now, hours)
    local Call, data = ProjectALife.EndingCall, ProjectALife.EndingCallData
    local call = Run.call(d)
    local leaf = Call.leaf(leafId)
    local spec = leaf ~= nil and data.outcomes[leaf.outcome] or nil
    if spec == nil then return false end
    local vars = Call.vars(Run.nameOf(d, player))
    local lines = Run.airLines(d, leaf.who, leaf.lines, vars, label)
    local aired = Run.say(d, player, lines)
    Run.metrics.leaves = Run.metrics.leaves + 1
    call.leaf, call.outcome, call.outcomeAt = leafId, leaf.outcome, hours
    Run.merge(call.flags, spec.flags)
    Run.merge(call.flags, leaf.set)
    Run.openFlags(d, call)
    call.reactions = data.reactions[leaf.outcome]
    if type(spec.consequence) == "table" then
        call.consequence = { militaryRep = spec.consequence.militaryRep, outcome = leaf.outcome }
        local api = d.api()
        if type(api.callConsequence) == "function" then api.callConsequence(player, call.consequence) end
    end
    d.load().callOutcome = leaf.outcome
    d.out("call ended leaf=" .. tostring(leafId) .. " outcome=" .. tostring(leaf.outcome))
    Call.emit("outcome", { leaf = leafId, outcome = leaf.outcome, flags = call.flags, hours = hours })
    if spec.cutToday == true then
        call.node = "think"
        if call.cutAt == nil then call.cutAt = Run.midnight(d, hours) end
    end
    local cool = Call.cooldownHours(leaf.outcome)
    if cool ~= nil then
        call.coolUntil = hours + cool
        call.flags.returning = true
        call.node = nil
        call.visits, call.asked = {}, {}
        call.cutAt = nil
    end
    d.save()
    Run.card(d, player, "ending_call_" .. leafId .. "_" .. tostring(math.floor(hours * 100)), leaf.who, lines, aired)
    if spec.answer == true then
        call.node = nil
        call.cutAt = nil
        d.save()
        d.answered(player, now, hours, true)
    end
    return true
end

function Run.timeline(d, player, cardId, row, hours)
    local Call = ProjectALife.EndingCall
    local vars = Call.vars(Run.nameOf(d, player))
    local lines = Run.airLines(d, row.who, row.lines, vars, nil)
    local aired = Run.say(d, player, lines)
    Run.card(d, player, cardId, row.who, lines, aired)
    return aired
end

function Run.remind(d, player, hours)
    local Call, data = ProjectALife.EndingCall, ProjectALife.EndingCallData
    if not Call.row("endingdlg_remind") then return false end
    local state = d.load()
    local landAt = state.landAt
    if landAt == nil or hours > (state.closeAt or landAt + 0.5) then return false end
    if hours < landAt - data.reminders[1].beforeHours then return false end
    local call = Run.call(d)
    local stamp = tostring(math.floor(landAt * 100))
    local pick
    for _, row in ipairs(data.reminders) do
        if hours >= landAt - row.beforeHours then
            local key = row.id .. ":" .. stamp
            if call.reminded[key] ~= true then
                call.reminded[key] = true
                pick = row
            end
        end
    end
    if pick == nil then return false end
    Run.timeline(d, player, "ending_remind_" .. pick.id .. "_" .. stamp, pick, hours)
    Run.metrics.reminders = Run.metrics.reminders + 1
    d.save()
    return true
end

function Run.missed(d, player, hours)
    local Call, data = ProjectALife.EndingCall, ProjectALife.EndingCallData
    if not Call.row("endingdlg_remind") then return false end
    local state = d.load()
    local index = math.min(math.max(tonumber(state.retries) or 1, 1), #data.failure)
    Run.timeline(d, player, "ending_failure_" .. tostring(state.retries or 1), data.failure[index], hours)
    Run.metrics.failures = Run.metrics.failures + 1
    return true
end

function Run.arrival(d, player, kind, pos)
    local Call, data = ProjectALife.EndingCall, ProjectALife.EndingCallData
    if not Call.row("endingdlg_arrival") then return false end
    local state = d.load()
    local call = Run.call(d)
    call.arrived = type(call.arrived) == "table" and call.arrived or {}
    local stamp = tostring(math.floor((state.landAt or 0) * 100))
    local row, key = data.arrival.overhead, "overhead"
    if kind == "landed" then
        local rules = ProjectALife.EndingRules
        local pad = rules.pad()
        local onRoof = pos ~= nil and rules.distance(pos.x, pos.y, pad.x, pad.y) <= 15 and math.abs((tonumber(pos.z) or 0) - pad.z) <= 1.5
        key = onRoof and "onRoof" or "offRoof"
        row = data.arrival[key]
    end
    local mark = kind .. ":" .. stamp
    if call.arrived[mark] == true then return false end
    call.arrived[mark] = true
    Run.timeline(d, player, "ending_arrival_" .. key .. "_" .. stamp, row, state.landAt or 0)
    Run.metrics.arrivals = Run.metrics.arrivals + 1
    d.save()
    return true
end

return Run
