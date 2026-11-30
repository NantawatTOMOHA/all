require "ProjectALife/Ending/ALifeEndingData"
require "ProjectALife/Ending/ALifeEndingRules"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingTalk ~= nil then return ProjectALife.EndingTalk end

local Talk = { metrics = { started = 0, asked = 0, answered = 0, silent = 0, finished = 0, retries = 0, limit = 0 } }
ProjectALife.EndingTalk = Talk

function Talk.script()
    return ProjectALife.EndingData.talk
end

function Talk.optionOf(beat, id)
    for _, option in ipairs(beat.options) do
        if option.id == id then return option end
    end
    if beat.silent ~= nil and beat.silent.id == id then return beat.silent end
    return nil
end

function Talk.beatOf(id)
    for index, beat in ipairs(Talk.script().beats) do
        if beat.id == id then return beat, index end
    end
    return nil
end

function Talk.rows(state)
    local rows = {}
    local saved = type(state) == "table" and state.talk or nil
    if type(saved) ~= "table" then return rows end
    for _, beat in ipairs(Talk.script().beats) do
        local option = saved[beat.id] ~= nil and Talk.optionOf(beat, saved[beat.id]) or nil
        if option ~= nil and option.label ~= nil then rows[#rows + 1] = { key = beat.row, value = option.label } end
    end
    return rows
end

function Talk.options(beat)
    local rows = {}
    for index, option in ipairs(beat.options) do
        if index > 4 then break end
        rows[index] = { id = option.id, label = option.label, tone = index == 1 and "important" or "normal" }
    end
    return rows
end

function Talk.start(director, now)
    local cut = director.cut
    if cut == nil then return nil end
    cut.talk = { phase = "intro", startedMs = now, waitUntil = now, beat = 1, offered = false, answer = nil, tries = 0 }
    Talk.metrics.started = Talk.metrics.started + 1
    director.load().talk = director.load().talk or {}
    return cut.talk
end

function Talk.say(director, text, t, now)
    director.pilotSay(text)
    t.waitUntil = now + ProjectALife.EndingData.n2.subtitleMs + ProjectALife.EndingData.n2.talkGapMs
end

function Talk.finish(director, flight, why)
    local cut = director.cut
    if cut ~= nil and cut.talk ~= nil then cut.talk.phase = "done" end
    flight.talkDone = true
    if type(director.beginClose) == "function" then director.beginClose(flight) end
    Talk.metrics.finished = Talk.metrics.finished + 1
    if why == "limit" then Talk.metrics.limit = Talk.metrics.limit + 1 end
end

function Talk.take(director, beat, optionId, now)
    local cut = director.cut
    local t = cut ~= nil and cut.talk or nil
    if t == nil then return false end
    local option = Talk.optionOf(beat, optionId)
    if option == nil then return false end
    t.answer = optionId
    if option.label ~= nil then director.load().talk[beat.id] = optionId end
    if option.label ~= nil then Talk.metrics.answered = Talk.metrics.answered + 1 else Talk.metrics.silent = Talk.metrics.silent + 1 end
    director.save()
    director.pilotSay(option.reply)
    t.phase = "reply"
    t.waitUntil = now + ProjectALife.EndingData.n2.subtitleMs + ProjectALife.EndingData.n2.talkGapMs
    return true
end

function Talk.onChoice(director, optionId, now)
    local cut = director.cut
    local t = cut ~= nil and cut.talk or nil
    if t == nil or t.phase ~= "ask" then return false end
    local beat = Talk.script().beats[t.beat]
    if beat == nil then return false end
    return Talk.take(director, beat, optionId, now)
end

function Talk.step(director, flight, player, now)
    local cut = director.cut
    if cut == nil then return false end
    local t = cut.talk or Talk.start(director, now)
    if t == nil or t.phase == "done" then return false end
    local n2 = ProjectALife.EndingData.n2
    if now - t.startedMs > n2.talkMaxSeconds * 1000 then
        director.closeAsk(player, "timeout")
        Talk.finish(director, flight, "limit")
        return true
    end
    if now < t.waitUntil then return true end
    local script = Talk.script()
    if t.phase == "intro" then
        Talk.say(director, script.intro, t, now)
        t.phase = "ask"
    elseif t.phase == "ask" then
        local beat = script.beats[t.beat]
        if t.offered ~= true then
            if director.ask == nil and director.offer(player, "talk", ProjectALife.EndingData.who.pilot, beat.ask, Talk.options(beat), now, n2.talkAskSeconds) then
                t.offered = true
                Talk.metrics.asked = Talk.metrics.asked + 1
            else
                t.tries = t.tries + 1
                Talk.metrics.retries = Talk.metrics.retries + 1
                if t.tries > 40 then Talk.take(director, beat, beat.silent.id, now) end
            end
        elseif director.ask == nil and t.answer == nil then
            Talk.take(director, beat, beat.silent.id, now)
        end
    elseif t.phase == "reply" then
        t.beat = t.beat + 1
        t.offered, t.answer, t.tries = false, nil, 0
        if script.beats[t.beat] == nil then
            t.phase = "outro"
        else
            t.phase = "ask"
        end
    elseif t.phase == "outro" then
        Talk.say(director, script.outro, t, now)
        t.phase = "last"
    elseif t.phase == "last" then
        Talk.finish(director, flight, "done")
    end
    return true
end

return Talk
