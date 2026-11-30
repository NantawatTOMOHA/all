require "ProjectALife/Talk/ALifeTalkRowHook"
require "ProjectALife/Missions/ALifeTaskBoardData"
require "ProjectALife/Missions/ALifeTaskBoardText"

ProjectALife = ProjectALife or {}

local Rows = { handlers = {}, ids = {}, count = 0 }
ProjectALife.TaskBoardRows = Rows

local Hook = ProjectALife.TalkRowHook
local Data = ProjectALife.TaskBoardData
local Text = ProjectALife.TaskBoardText

Rows.stances = { friendly = true, neutral = true }

Rows.pathPriority = { soft = 10, hard = 11, own = 12 }

Rows.row = "dialogue5_lines"
Rows.requestPaths = {
    { style = "soft", key = "find", answers = "request", priority = 10 },
    { style = "own", key = "have", answers = "request", priority = 11 },
    { style = "hard", key = "risk", answers = "request", priority = 12, tone = "risky", afterWorth = true },
}

function Rows.splitOn()
    local E = ProjectALife.Experiments
    return E ~= nil and type(E.enabled) == "function" and E.enabled(Rows.row) == true
end

function Rows.isRequest(def)
    local soft = type(def) == "table" and type(def.paths) == "table" and def.paths.soft or nil
    if type(soft) ~= "table" or type(soft.steps) ~= "table" or #soft.steps == 0 then return false end
    for _, step in ipairs(soft.steps) do
        if step.k ~= "fetch" then return false end
    end
    return true
end

function Rows.kindOf(taskId)
    if not Rows.splitOn() then return "job" end
    local def = Data.byId ~= nil and Data.byId[taskId] or nil
    return Rows.isRequest(def) and "request" or "job"
end

function Rows.offerIs(facts, kind)
    local offer = type(facts) == "table" and facts.offer or nil
    if offer == nil then return false end
    return Rows.kindOf(offer.task) == kind
end

function Rows.dispatch(name, ...)
    local handler = Rows.handlers[name]
    if type(handler) ~= "function" then return nil end
    return handler(...)
end

function Rows.facts(ctx)
    return Hook.facts(ctx, "taskboard")
end

function Rows.add(def)
    local ok = Hook.register(def)
    if ok then
        Rows.ids[#Rows.ids + 1] = def.id
        Rows.count = Rows.count + 1
    end
    return ok
end

function Rows.askId(taskId)
    return "TB_ASK_" .. string.upper(taskId)
end

function Rows.reportId(taskId)
    return "TB_REPORT_" .. string.upper(taskId)
end

function Rows.register()
    for _, task in ipairs(Data.tasks) do
        local askId = Rows.askId(task.id)
        Rows.add({ id = askId, text = task.ask, impact = task.impact, tab = "Personal", priority = 38, experiment = "tasks30_board",
            group = "TB_WORK", cooldownHours = Data.limits.askCooldownHours, stances = Rows.stances, task = task.id,
            gate = function(ctx)
                local facts = Rows.facts(ctx)
                if facts == nil or facts.askId ~= askId then return false, "no_pick" end
                return true
            end,
            handler = function(...) return Rows.dispatch("ask", ...) end })
        local reportId = Rows.reportId(task.id)
        Rows.add({ id = reportId, text = task.report, impact = "Collect what you were promised", risk = "Do it before the offer lapses",
            tab = "Personal", priority = 4, experiment = "tasks30_board", group = "TB_REPORT", cooldownHours = 0, tone = "important",
            stances = { friendly = true, neutral = true, careful = true }, task = task.id,
            gate = function(ctx)
                local facts = Rows.facts(ctx)
                if facts == nil or facts.reportId ~= reportId then return false, "no_report" end
                return true
            end,
            handler = function(...) return Rows.dispatch("report", ...) end })
    end
    for _, style in ipairs(Data.styles) do
        local copy = Text.paths[style]
        Rows.add({ id = "TB_PATH_" .. string.upper(style), text = copy.text, impact = copy.impact, tab = "Personal", priority = Rows.pathPriority[style],
            experiment = "tasks30_board", group = "TB_PATH", cooldownHours = 0, stances = Rows.stances, style = style,
            tone = style == "hard" and "risky" or nil, answers = "job",
            gate = function(ctx)
                local facts = Rows.facts(ctx)
                if facts == nil or facts.offer == nil or facts.offer.styles[style] ~= true then return false, "no_offer" end
                if not Rows.offerIs(facts, "job") then return false, "request_offer" end
                return true
            end,
            handler = function(...) return Rows.dispatch("path", ...) end })
    end
    Rows.add({ id = "TB_NO", text = Text.paths.no.text, impact = Text.paths.no.impact, tab = "Personal", priority = 14,
        experiment = "tasks30_board", group = "TB_PATH", cooldownHours = 0, stances = Rows.stances, answers = "job",
        gate = function(ctx)
            local facts = Rows.facts(ctx)
            if facts == nil or facts.offer == nil then return false, "no_offer" end
            if not Rows.offerIs(facts, "job") then return false, "request_offer" end
            return true
        end,
        handler = function(...) return Rows.dispatch("decline", ...) end })
    for _, spec in ipairs(Rows.requestPaths) do
        local copy = Text.paths[spec.key]
        Rows.add({ id = "TB_REQ_" .. string.upper(spec.key), text = copy.text, impact = copy.impact, tab = "Personal", priority = spec.priority,
            experiment = "tasks30_board", group = "TB_PATH", cooldownHours = 0, stances = Rows.stances, style = spec.style,
            tone = spec.tone, answers = "request",
            gate = function(ctx)
                local facts = Rows.facts(ctx)
                if facts == nil or facts.offer == nil or facts.offer.styles[spec.style] ~= true then return false, "no_offer" end
                if not Rows.offerIs(facts, "request") then return false, "job_offer" end
                if spec.afterWorth == true and facts.offer.worth ~= true then return false, "not_asked" end
                return true
            end,
            handler = function(...) return Rows.dispatch("path", ...) end })
    end
    Rows.add({ id = "TB_REQ_WORTH", text = Text.paths.worth.text, impact = Text.paths.worth.impact, tab = "Personal", priority = 13,
        experiment = "tasks30_board", group = "TB_WORTH", cooldownHours = 0, stances = Rows.stances, answers = "request",
        gate = function(ctx)
            local facts = Rows.facts(ctx)
            if facts == nil or facts.offer == nil then return false, "no_offer" end
            if not Rows.offerIs(facts, "request") then return false, "job_offer" end
            if facts.offer.worth == true then return false, "asked" end
            return true
        end,
        handler = function(...) return Rows.dispatch("worth", ...) end })
    Rows.add({ id = "TB_REQ_CANT", text = Text.paths.cant.text, impact = Text.paths.cant.impact, tab = "Personal", priority = 14,
        experiment = "tasks30_board", group = "TB_PATH", cooldownHours = 0, stances = Rows.stances, answers = "request",
        gate = function(ctx)
            local facts = Rows.facts(ctx)
            if facts == nil or facts.offer == nil then return false, "no_offer" end
            if not Rows.offerIs(facts, "request") then return false, "job_offer" end
            return true
        end,
        handler = function(...) return Rows.dispatch("decline", ...) end })
    Rows.add({ id = "TB_NUDGE", text = Text.rows.nudge.text, impact = Text.rows.nudge.impact, tab = "Personal", priority = 24,
        experiment = "tasks30_board", group = "TB_NUDGE", cooldownHours = 0.25, stances = { friendly = true, neutral = true, careful = true },
        gate = function(ctx)
            local facts = Rows.facts(ctx)
            if facts == nil or facts.nudge ~= true then return false, "no_job" end
            return true
        end,
        handler = function(...) return Rows.dispatch("nudge", ...) end })
    Rows.add({ id = "TB_QUIT", text = Text.rows.quit.text, impact = Text.rows.quit.impact, tab = "Personal", priority = 26,
        experiment = "tasks30_board", group = "TB_QUIT", cooldownHours = 0, tone = "risky", stances = { friendly = true, neutral = true, careful = true },
        gate = function(ctx)
            local facts = Rows.facts(ctx)
            if facts == nil or facts.nudge ~= true then return false, "no_job" end
            return true
        end,
        handler = function(...) return Rows.dispatch("quit", ...) end })
end

Rows.register()

return Rows
