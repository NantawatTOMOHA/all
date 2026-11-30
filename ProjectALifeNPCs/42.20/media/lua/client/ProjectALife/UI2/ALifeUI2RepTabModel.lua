require "ProjectALife/Core/ALifeText"
require "ProjectALife/Records/ALifeRepLevels"
require "ProjectALife/Records/ALifeRepIcons"
require "ProjectALife/UI2/ALifeUI2RepProgress"
require "ProjectALife/Interface/ALifeRepView"

ProjectALife = ProjectALife or {}

local M = { settings = { revealLocked = false, logRows = 12 }, cache = nil }
ProjectALife.RepTabModel = M

function M.clockOf(hours)
    local value = tonumber(hours)
    if value == nil or value < 0 then return nil end
    local whole = math.floor(value)
    local minute = math.floor((value - whole) * 60 + 0.5)
    if minute > 59 then minute = 59 end
    return { day = math.floor(whole / 24) + 1, hour = whole % 24, minute = minute }
end

function M.when(hours)
    local clock = M.clockOf(hours)
    if clock == nil then return "" end
    return ProjectALife.RepProgress.clockText(clock)
end

function M.normal(status)
    local value = string.lower(tostring(status or ""))
    if value == "allied" then return "friendly" end
    if value == "suspicious" then return "careful" end
    if value == "friendly" or value == "careful" or value == "hostile" then return value end
    return "neutral"
end

function M.selfTag(tag)
    if tag == nil then return false end
    tag = tostring(tag)
    return tag == "defence" or tag == "robber" or tag == "opened" or string.sub(tag, 1, 10) == "aggressor_"
end

function M.selfDefence(cause, tag)
    cause = tostring(cause or "")
    if cause == "hit_defence" or cause == "kill_robber" or cause == "kill_attackedFirst" or cause == "kill_defence" then return true end
    return string.sub(cause, 1, 5) == "kill_" and M.selfTag(tag)
end

function M.phrases()
    if M.cache ~= nil then return M.cache end
    M.cache = {
        kill_hostile = ProjectALife.Text.ui("Killed someone hostile to you"),
        kill_crime = ProjectALife.Text.ui("Killed a raider or gang member"),
        kill_neutral = ProjectALife.Text.ui("Killed someone who meant no harm"),
        kill_careful = ProjectALife.Text.ui("Killed someone who kept their distance"),
        kill_friendly = ProjectALife.Text.ui("Killed a friend"),
        kill_surrendered = ProjectALife.Text.ui("Shot someone who had given up"),
        kill_attackedFirst = ProjectALife.Text.ui("Killed someone who went for you first"),
        kill_defence = ProjectALife.Text.ui("Killed someone who went for you first"),
        kill_unknown = ProjectALife.Text.ui("Killed a survivor"),
        kill_robber = ProjectALife.Text.ui("Stopped a hold-up"),
        hit_defence = ProjectALife.Text.ui("Fought off someone who went for you first"),
        door_rude = ProjectALife.Text.ui("Slammed the door on a visitor"),
        deed_let_in = ProjectALife.Text.ui("Let a visitor in"),
        deed_let_sleep = ProjectALife.Text.ui("Gave a guest a roof for the night"),
        deed_treated_wounded = ProjectALife.Text.ui("Patched up a wounded survivor"),
        deed_sheltered_chased = ProjectALife.Text.ui("Sheltered someone being chased"),
        deed_neighbour_watch = ProjectALife.Text.ui("Watched out for a neighbour"),
        deed_gave_food = ProjectALife.Text.ui("Shared food at the door"),
        deed_kind_word = ProjectALife.Text.ui("Had a kind word at the door"),
        deed_fair_trade = ProjectALife.Text.ui("Traded fairly"),
        deed_census_answer = ProjectALife.Text.ui("Answered the census"),
        deed_finished_job = ProjectALife.Text.ui("Finished a job for someone"),
        deed_answered_call = ProjectALife.Text.ui("Answered a call for help"),
        deed_helped_fight = ProjectALife.Text.ui("Fought beside a survivor"),
        deed_walk = ProjectALife.Text.ui("Walked the road with a survivor"),
        deed_party_task = ProjectALife.Text.ui("Came through for the group"),
        deed_robbery = ProjectALife.Text.ui("Robbed a survivor"),
        deed_betrayal = ProjectALife.Text.ui("Broke a deal"),
        deed_party_desert = ProjectALife.Text.ui("Left the group behind"),
        deed_party_fail = ProjectALife.Text.ui("Let the group down"),
        deed_threat_failed = ProjectALife.Text.ui("Made an empty threat"),
        saved = ProjectALife.Text.ui("Helped an injured survivor"),
        helped = ProjectALife.Text.ui("Helped a survivor"),
        robbed = ProjectALife.Text.ui("Robbed a survivor"),
        betrayed = ProjectALife.Text.ui("Broke a deal"),
        interrogated = ProjectALife.Text.ui("Roughed up an injured survivor"),
    }
    return M.cache
end

function M.phrase(cause, tag)
    cause = tostring(cause or "")
    if string.sub(cause, 1, 5) == "kill_" and cause ~= "kill_robber" and M.selfTag(tag) then return ProjectALife.Text.ui("Killed someone who went for you first") end
    return M.phrases()[cause] or ProjectALife.Text.ui("Reputation changed")
end

function M.relationText(cause)
    if cause == "attack" then return ProjectALife.Text.ui("Turned on you: you attacked one of them") end
    if cause == "wound" then return ProjectALife.Text.ui("Turned on you: you hurt one of them") end
    if cause == "kill" then return ProjectALife.Text.ui("Turned on you: you killed one of them") end
    if cause == "provoked" then return ProjectALife.Text.ui("Turned on you: you pushed them too far") end
    return ProjectALife.Text.ui("Turned on you")
end

function M.costly(cause)
    return cause == "kill_neutral" or cause == "kill_careful" or cause == "kill_friendly" or cause == "kill_surrendered"
end

function M.tagNote(entry)
    local cause, tag = tostring(entry.c or ""), entry.t
    if M.selfDefence(cause, tag) then return ProjectALife.Text.ui("Self-defence, no faction change"), "optCyan" end
    if cause == "kill_hostile" or cause == "kill_crime" then return ProjectALife.Text.ui("They were hostile, no faction change"), "optCyan" end
    if tag == "limit" then return ProjectALife.Text.ui("Daily limit for this deed"), "faint" end
    if entry.cap == true then return ProjectALife.Text.ui("Daily gain cap reached"), "faint" end
    if M.costly(cause) then return ProjectALife.Text.ui("Their people may turn on you"), "red" end
    return nil, nil
end

function M.amount(delta)
    local value = tonumber(delta) or 0
    if value == 0 then return ProjectALife.Text.ui("no change"), "faint" end
    if value > 0 then return ProjectALife.RepIcons.deltaText(value), "optCyan" end
    return ProjectALife.RepIcons.deltaText(value), "red"
end

function M.joinNote(faction, note)
    if faction ~= nil and faction ~= "" and note ~= nil then return faction .. " - " .. note end
    if faction ~= nil and faction ~= "" then return faction end
    return note
end

function M.logRow(entry, reasons)
    local amount, amountTone = M.amount(entry.d)
    local row = { at = tonumber(entry.h) or -1, delta = tonumber(entry.d) or 0, amount = amount, amountTone = amountTone, cause = tostring(entry.c or "") }
    row.when = M.when(entry.h)
    row.self = M.selfDefence(entry.c, entry.t)
    local faction = entry.fn ~= nil and tostring(entry.fn) or nil
    if reasons then
        row.text = M.phrase(entry.c, entry.t)
        local note, tone = M.tagNote(entry)
        row.note, row.noteTone = M.joinNote(faction, note), tone or "dim"
    else
        row.text = ProjectALife.Text.ui("Reputation changed")
        row.note, row.noteTone = faction, "dim"
    end
    return row
end

function M.relationRow(relation, reasons)
    local at = tonumber(relation.atHours)
    if at == nil or at <= 0 or M.normal(relation.status) ~= "hostile" then return nil end
    local row = { at = at, when = M.when(at), amount = ProjectALife.Text.ui("Hostile"), amountTone = "red", relation = true }
    row.text = reasons and M.relationText(relation.cause) or ProjectALife.Text.ui("Reputation changed")
    row.note, row.noteTone = tostring(relation.factionName or relation.factionId or ""), "dim"
    return row
end

function M.byTimeDesc(a, b)
    if a.at ~= b.at then return a.at > b.at end
    return (a.seq or 0) > (b.seq or 0)
end

function M.logRows(rep, history, reasons)
    local rows = {}
    local personal = type(rep) == "table" and rep.personal or nil
    if type(personal) == "table" and type(personal.log) == "table" then
        for index, entry in ipairs(personal.log) do
            if type(entry) == "table" and entry.c ~= nil then
                local row = M.logRow(entry, reasons)
                row.seq = index
                rows[#rows + 1] = row
            end
        end
        for _, relation in ipairs(type(rep.relations) == "table" and rep.relations or {}) do
            local row = type(relation) == "table" and M.relationRow(relation, reasons) or nil
            if row ~= nil then
                row.seq = 0
                rows[#rows + 1] = row
            end
        end
        table.sort(rows, M.byTimeDesc)
        while #rows > M.settings.logRows do table.remove(rows) end
        return rows, true
    end
    local Icons, Progress = ProjectALife.RepIcons, ProjectALife.RepProgress
    for _, entry in ipairs(history or {}) do
        local reason = nil
        if reasons then reason = Icons.reasonOf(entry.cause) end
        local amount, tone = M.amount(entry.delta)
        rows[#rows + 1] = { at = -1, delta = tonumber(entry.delta) or 0, when = Progress.clockText(entry.clock), amount = amount, amountTone = tone,
            text = reason ~= nil and M.phrase(entry.cause) or ProjectALife.Text.ui("Reputation changed"), cause = tostring(entry.cause or "") }
    end
    return rows, false
end

function M.statusWord(status)
    status = M.normal(status)
    if status == "hostile" then return ProjectALife.Text.ui("Hostile") end
    if status == "careful" then return ProjectALife.Text.ui("Careful") end
    if status == "friendly" then return ProjectALife.Text.ui("Friendly") end
    return ProjectALife.Text.ui("Neutral")
end

function M.factionRows(rep, reasons)
    local byId, list = {}, {}
    local personal = type(rep) == "table" and rep.personal or nil
    local function slot(id, name)
        local row = byId[id]
        if row == nil then
            row = { id = id, name = tostring(name or id), status = "neutral", net = 0, count = 0, lastAt = -1, changed = false }
            byId[id] = row
            list[#list + 1] = row
        end
        return row
    end
    for _, fac in ipairs(type(personal) == "table" and type(personal.factions) == "table" and personal.factions or {}) do
        if type(fac) == "table" and type(fac.id) == "string" then
            local row = slot(fac.id, fac.name)
            row.status = M.normal(fac.status)
            row.net = tonumber(fac.n) or 0
            row.count = tonumber(fac.k) or 0
            local at, seen = tonumber(fac.at), tonumber(fac.s)
            if at ~= nil and fac.c ~= nil then
                row.lastAt = at
                row.last = reasons and M.phrase(fac.c, fac.t) or ProjectALife.Text.ui("Reputation changed")
            elseif seen ~= nil then
                row.lastAt = seen
                row.last = ProjectALife.Text.ui("You have met them")
            end
            row.seen = seen
        end
    end
    for _, relation in ipairs(type(rep) == "table" and type(rep.relations) == "table" and rep.relations or {}) do
        local id = type(relation) == "table" and (relation.factionId or relation.factionName) or nil
        if id ~= nil and type(relation.status) == "string" and relation.status ~= "" then
            local row = slot(tostring(id), relation.factionName)
            if relation.factionName ~= nil then row.name = tostring(relation.factionName) end
            row.status = M.normal(relation.status)
            row.changed = row.status == "hostile"
            local at = tonumber(relation.atHours) or 0
            if at >= row.lastAt or row.last == nil then
                row.lastAt = at
                row.last = reasons and M.relationText(relation.cause) or ProjectALife.Text.ui("Reputation changed")
            end
        end
    end
    for _, row in ipairs(list) do
        row.touched = row.changed or (row.count or 0) > 0
        row.word = M.statusWord(row.status)
        row.trend = row.net > 0 and 1 or (row.net < 0 and -1 or 0)
        row.netText = row.net ~= 0 and ProjectALife.RepIcons.deltaText(row.net) or ""
        row.when = row.lastAt > 0 and M.when(row.lastAt) or ""
        if row.last == nil then row.last = ProjectALife.Text.ui("You have met them") end
    end
    table.sort(list, M.factionOrder)
    return list
end

function M.factionOrder(a, b)
    if a.changed ~= b.changed then return a.changed end
    if a.touched ~= b.touched then return a.touched end
    local ta = math.max(a.lastAt or -1, a.seen or -1)
    local tb = math.max(b.lastAt or -1, b.seen or -1)
    if ta ~= tb then return ta > tb end
    if math.abs(a.net) ~= math.abs(b.net) then return math.abs(a.net) > math.abs(b.net) end
    return a.name < b.name
end

function M.reach(rep, current)
    local personal = type(rep) == "table" and rep.personal or nil
    local low = type(personal) == "table" and personal.reachedMin or nil
    local high = type(personal) == "table" and personal.reachedMax or nil
    return ProjectALife.RepIcons.reach(low, high, current)
end

function M.levelInfo(index, current, rep, scoreShown)
    local Levels, Icons, View = ProjectALife.RepLevels, ProjectALife.RepIcons, ProjectALife.RepView
    local row = Levels.rows[index]
    if row == nil then return nil end
    local lo, hi = M.reach(rep, current)
    local known = M.settings.revealLocked == true or (index >= lo and index <= hi)
    local info = { index = index, id = row.id, current = index == current, known = known }
    if scoreShown ~= false then info.range = Icons.rangeText(index) end
    if not known then
        info.name = ProjectALife.Text.ui("Unknown level")
        info.hint = ProjectALife.Text.ui("Reach it once to see how people treat you")
        return info
    end
    info.name = Levels.name(row.id)
    if row.blurb ~= nil then info.blurb = ProjectALife.Text.ui(row.blurb) end
    info.effects = View.effects(index)
    return info
end

function M.rules()
    return {
        { tone = "optCyan", text = ProjectALife.Text.ui("Defending yourself never costs reputation") },
        { tone = "text", text = ProjectALife.Text.ui("Self-defence: they shot first, went for you or robbed you") },
        { tone = "amber", text = ProjectALife.Text.ui("Once their hands are up, hurting them counts against you") },
        { tone = "red", text = ProjectALife.Text.ui("Killing the harmless costs a lot and angers their people") },
        { tone = "optCyan", text = ProjectALife.Text.ui("Helping raises it: shelter, food, healing, finished jobs") },
        { tone = "dim", text = ProjectALife.Text.ui("Gains are capped per day. Each deed counts a few times a day") },
        { tone = "dim", text = ProjectALife.Text.ui("Over time it drifts back to zero, but not at the worst levels") },
    }
end

function M.reset()
    M.cache = nil
end

return M
