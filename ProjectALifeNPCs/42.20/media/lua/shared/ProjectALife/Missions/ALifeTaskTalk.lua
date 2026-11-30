require "ProjectALife/Talk/ALifeTalkRowHook"
require "ProjectALife/Missions/ALifeTaskRules"

ProjectALife = ProjectALife or {}

local Hook = ProjectALife.TalkRowHook
local Rules = ProjectALife.TaskRules

local TT = {}
ProjectALife.TaskTalk = TT

TT.data = {
    holdHours = 0.5, claimHours = 12, postRadius = 3, offerSearch = 14,
    crewMax = 4, crewHours = 3,
    markerRange = 30, markerRefreshMs = 750,
}

TT.rewards = {
    man_building = { items = { { "Base.Bandage", 2 }, { "Base.TinnedBeans", 2 }, { "Base.Bullets9mm", 6 }, { "Base.Matches", 2 } }, bonus = 1,
        opinion = 3, deed = true, intel = false },
    lookout = { items = { { "Base.Battery", 1 }, { "Base.Chocolate", 2 }, { "Base.Disinfectant", 1 }, { "Base.Screwdriver", 1 } }, bonus = 1,
        opinion = 4, deed = true, intel = true },
    left_behind = { items = {}, bonus = 0, opinion = 1, deed = false, intel = false },
}

TT.toasts = {
    man_building = { title = "Watch duty", text = "Hold the post for a while" },
    lookout = { title = "Lookout", text = "Watch from up high for a while" },
    held = { title = "Post held", text = "Report back to the one who asked" },
    lapsed = { title = "Job lapsed", text = "You missed the window" },
    done = { title = "Job done", text = "Task complete" },
}

function TT.kindRow(kind)
    return Rules ~= nil and Rules.kinds[kind] or nil
end

TT.workRows = {
    { id = "TK_WORK_MAN", kind = "man_building", priority = 30, tier = "mid", text = "Got a building that needs watching?",
        impact = "Pays for a few hours at a window", risk = "They need to know you" },
    { id = "TK_WORK_LOOKOUT", kind = "lookout", priority = 32, tier = "high", text = "Need a lookout up high?",
        impact = "Pays for watching from upstairs", risk = "Needs a good name around here" },
    { id = "TK_WORK_LINK", kind = "left_behind", priority = 34, tier = "mid", text = "Any other work going around?",
        impact = "Points you at a paying job", risk = "They need to know you" },
}

TT.tierRank = { low = 0, mid = 1, high = 2 }

function TT.workGate(row)
    return function(ctx)
        local record = ctx.record
        local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
        if memory == nil or memory.taskGiver == nil then return false, "not_giver" end
        if (TT.tierRank[ctx.tier] or 0) < TT.tierRank[row.tier] then return false, "tier" end
        local checks = ctx.facts.tasks
        if checks == nil then checks = Hook.facts(ctx, "tasks") end
        if checks == nil then return false, "no_facts" end
        if checks.job ~= nil then return false, "has_job" end
        if row.kind == "left_behind" and checks.dellOpen ~= true then return false, "no_link" end
        if row.kind ~= "left_behind" and not checks.building then return false, "no_building" end
        return true
    end
end

TT.reportRow = { id = "TK_JOB_REPORT", priority = 5, text = "The job's done, I held it", impact = "Collect what you were promised", risk = "Do it before the offer lapses" }

TT.crewRow = { id = "TK_ORD_CREW", priority = 20, text = "Everyone take a window and watch", impact = "The whole crew mans the building for three hours",
    risk = "They need to trust you" }

function TT.register()
    for _, row in ipairs(TT.workRows) do
        local def = { id = row.id, text = row.text, impact = row.impact, risk = row.risk, tab = "Personal", priority = row.priority,
            experiment = "talk2_tasks", group = "TK_WORK", cooldownHours = Rules.defaults.offerHours, kind = row.kind,
            need = { kind = "rep", min = 1 }, stances = { friendly = true, neutral = true },
            gate = TT.workGate(row), handler = function(...) return TT.handleOffer(...) end }
        Hook.register(def)
    end
    local report = TT.reportRow
    Hook.register({ id = report.id, text = report.text, impact = report.impact, risk = report.risk, tab = "Personal", priority = report.priority,
        experiment = "talk2_tasks", group = "TK_REPORT", cooldownHours = 0, stances = { friendly = true, neutral = true, careful = true },
        tone = "important",
        gate = function(ctx)
            local checks = Hook.facts(ctx, "tasks")
            if checks == nil or checks.job == nil then return false, "no_job" end
            if checks.job.state ~= "done" or checks.job.giver ~= ctx.record.uid then return false, "not_done" end
            return true
        end,
        handler = function(...) return TT.handleReport(...) end })
    local crew = TT.crewRow
    Hook.register({ id = crew.id, text = crew.text, impact = crew.impact, risk = crew.risk, tab = "Orders", priority = crew.priority,
        experiment = "talk2_tasks", group = "TK_CREW", cooldownHours = 0, need = { kind = "rep", min = 2 }, crewOnly = true,
        stances = { friendly = true, neutral = true }, tone = "important",
        gate = function(ctx)
            local checks = Hook.facts(ctx, "tasks")
            if checks == nil or checks.crew < 2 or not checks.building then return false, "no_crew" end
            return true
        end,
        handler = function(...) return TT.handleCrew(...) end })
end

TT.handlers = {}

function TT.handleOffer(...)
    local handler = TT.handlers.offer
    if type(handler) ~= "function" then return nil end
    return handler(...)
end

function TT.handleReport(...)
    local handler = TT.handlers.report
    if type(handler) ~= "function" then return nil end
    return handler(...)
end

function TT.handleCrew(...)
    local handler = TT.handlers.crew
    if type(handler) ~= "function" then return nil end
    return handler(...)
end

TT.register()

return TT
