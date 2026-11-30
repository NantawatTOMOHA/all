-- Release check 0.8.1: talking to your own residents in A-Life 1.5's talk window (Residents/TalkHooks.lua). The steps are in
-- ReleaseChecks.lua's 0.8.1 block; here are their readings (RCA.gather) and verdicts (RCA.judge), kept apart from the shared
-- files so other 0.8.1 work adds its own beside them.
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/ReleaseChecks"
require "ProjectALifeJimmy/Services/ReleaseCheckAuto"
local J = ProjectALifeJimmy
local RC, RCA = J.ReleaseChecks, J.ReleaseCheckAuto
local V, G, NS = RCA.judge, RCA.gather, RC.NOT_SET_UP

RCA.checks.talk_own_rows = { gather = { "resident_talk" } }
RCA.checks.talk_own_job = { gather = { "resident_talk" } }

-- The rows a resident of yours must not be offered, asked of A-Life's own rule.
RC.talkRows = { "PARTY_JOIN", "TT_JOIN", "ASK_RELATIONS", "ASK_PASSAGE" }

-- One uid of the crew of a base you belong to, from the base data this machine holds (base.crew): the smallest, so the
-- same one every look.
function G.crewUid(player)
    local R, B = J.Residents, J.BaseAreas
    local best
    for id, base in pairs(B.data().bases) do
        if type(base) == "table" and type(base.crew) == "table" and R.isMember(id, player) then
            for uid in pairs(base.crew) do if best == nil or tostring(uid) < best then best = tostring(uid) end end
        end
    end
    return best
end

-- This machine's facts: the first of your residents; for each joining and checkpoint row, whether A-Life's own rule (the
-- offered we wrapped, before our hook) offers it with no record given (the window of a client without one) and whether it
-- still does through our hook; the path of the job answer, and the line built twice and, in single player, asked through
-- A-Life's Talk.respond.
function G.resident_talk(player)
    local A = type(ProjectALife) == "table" and ProjectALife or {}
    local RT = J.ResidentTalk
    local intents = A.TalkIntents
    local original = J.wrapped["resident_talk:ProjectALife.TalkIntents.offered"]
    local out = { version = J.alifeVersion(), trees = type(A.TalkTrees) == "table", uid = G.crewUid(player), hooked = original ~= nil,
        offered = {}, found = 0, proved = 0, wanted = #RC.talkRows,
        respondHooked = J.wrapped["talk:ProjectALife.Talk.respond"] ~= nil, pooled = RT.intentPools.T6_JOB == "Job" }
    if out.uid == nil or type(intents) ~= "table" or type(intents.choiceById) ~= "function" or original == nil then return out end
    for _, id in ipairs(RC.talkRows) do
        local okC, choice = pcall(intents.choiceById, id)
        if okC and type(choice) == "table" then
            out.found = out.found + 1
            local topic = type(intents.groupOf) == "function" and intents.groupOf(choice) or choice.topic
            local view = { uid = out.uid, player = player, topic = topic, stance = "friendly", known = true, party = false }
            local okB, before = pcall(original, choice, view)
            local okO, shown = pcall(intents.offered, choice, view)
            if okO and shown == true then out.offered[#out.offered + 1] = id
            elseif okB and before == true then out.proved = out.proved + 1 end
        end
    end
    local menu = A.TalkMenu
    local okR, record = pcall(type(menu) == "table" and menu.recordFor or function() end, out.uid)
    if okR and type(record) == "table" and RT.residentOf(record) ~= nil then
        out.pool = RT.jobPool(record)
        local keys = {}
        local function jobKey(line)
            if type(line) == "table" and (line.k == "IGUI_ALJ_ResTalk_Join2" or line.k == "IGUI_ALJ_ResTalk_Join3") then line = line.a[1] end
            return type(line) == "table" and line.k or nil
        end
        for i = 1, 2 do keys[i] = jobKey(RT.job(record, player)) end
        out.jobKeys = keys
        local talk = A.Talk
        if not J.isMultiplayer() and type(talk) == "table" and type(talk.respond) == "function" then
            local okB, busy = pcall(type(talk.busy) == "function" and talk.busy or function() return false end, record, J.nowMs())
            if okB and busy then out.busy = true
            else
                local okS, shell = pcall(type(talk.shellFor) == "function" and talk.shellFor or function() end, out.uid)
                local okA, text = pcall(talk.respond, player, { record = record, shell = okS and shell or nil }, "what do you do around here", J.nowMs(), "T6_JOB")
                out.asked = true
                if okA and type(text) == "string" and RT.hasMarker(text) then
                    local line = RT.decode(text)
                    out.askedKey = line ~= nil and jobKey(line) or nil
                end
            end
        end
    end
    return out
end

-- Your own people are not offered the joining and checkpoint rows, whether or not this machine has their record. Counted
-- only where A-Life's own rule offers a row and ours hides it, so a row A-Life hides anyway proves nothing.
function V.talk_own_rows(f)
    local a = f.c.resident_talk or {}
    if not a.trees then return NS, string.format("needs A-Life 1.5 (A-Life %s here): skip this step", tostring(a.version or "?")) end
    if a.uid == nil then return NS, "no resident of yours on this machine's base data: build the test base first" end
    if not a.hooked then return RCA.hard("the talk window's offered rule isn't hooked (resident_talk, TalkIntents.offered)") end
    if #(a.offered or {}) > 0 then
        return false, "still offered for " .. tostring(a.uid) .. " with no record: " .. table.concat(a.offered, ", ")
    end
    if (tonumber(a.found) or 0) < (tonumber(a.wanted) or 0) then
        return NS, string.format("only %d of the %d rows are in this A-Life's talk list", tonumber(a.found) or 0, tonumber(a.wanted) or 0)
    end
    if (tonumber(a.proved) or 0) == 0 then
        return NS, "A-Life's own rule offers none of the rows here (its stance or situation rules hide them): nothing of ours to prove"
    end
    return true, string.format("%d of the %d rows A-Life offers are hidden by ours for %s with no record", a.proved, a.wanted, tostring(a.uid))
end

-- What do you do around here? reaches our answer (the Talk.respond hook and T6_JOB in our pools), gives the job line for
-- their roster job, the same one twice, and in single player is what Talk.respond says.
function V.talk_own_job(f)
    local a = f.c.resident_talk or {}
    if not a.trees then return NS, string.format("needs A-Life 1.5 (A-Life %s here): skip this step", tostring(a.version or "?")) end
    if a.uid == nil then return NS, "no resident of yours on this machine's base data: build the test base first" end
    if not a.respondHooked then return RCA.hard("A-Life's Talk.respond isn't wrapped (J.talkAnswer), so no answer of ours is ever asked") end
    if not a.pooled then return RCA.hard("T6_JOB isn't one of the intents the resident talk answers (RT.intentPools)") end
    if a.jobKeys == nil then return NS, "this machine has no record of your resident (a multiplayer client): ask them in the talk window by eye" end
    local k1, k2 = a.jobKeys[1], a.jobKeys[2]
    local want = "IGUI_ALJ_ResTalk_" .. tostring(a.pool) .. "_"
    if k1 == nil or string.sub(k1, 1, #want) ~= want then
        return false, string.format("the job line is %s, not one of %s", tostring(k1), tostring(a.pool))
    end
    if k1 ~= k2 then return false, string.format("two asks gave %s and %s", tostring(k1), tostring(k2)) end
    if a.busy then return NS, "they are busy (A-Life answers that itself): ask again when they are free" end
    if a.asked and a.askedKey ~= k1 then
        return false, string.format("Talk.respond for T6_JOB gave %s, not our %s", tostring(a.askedKey), k1)
    end
    return true, string.format("%s both times%s, from their job pool %s", k1, a.asked and " and through Talk.respond" or "", tostring(a.pool))
end

return RCA
