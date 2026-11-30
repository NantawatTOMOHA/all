require "ProjectALife/Core/ALifeText"
require "ProjectALife/Records/ALifeRepLevels"
require "ProjectALife/Records/ALifeRepIcons"

ProjectALife = ProjectALife or {}

local Levels = ProjectALife.RepLevels
local Icons = ProjectALife.RepIcons
local Progress = { historyMax = 10, history = {}, positions = { "right", "centre", "left" } }
ProjectALife.RepProgress = Progress

function Progress.vars()
    local sandbox = type(SandboxVars) == "table" and SandboxVars.ALife or nil
    if type(sandbox) == "table" then return sandbox end
    return {}
end

function Progress.flag(name, default)
    local value = Progress.vars()[name]
    if value == nil then return default end
    if value == true or value == 1 then return true end
    return false
end

function Progress.hudOn()
    return Progress.flag("Rep_BarHud", true)
end

function Progress.trackingOn()
    return Progress.flag("Reputation_Tracking", true)
end

function Progress.showReasons()
    return Progress.flag("Rep_ShowReasons", true)
end

function Progress.position()
    local value = tonumber(Progress.vars().Rep_HudPosition)
    if value == nil then value = 1 end
    value = math.max(1, math.min(#Progress.positions, math.floor(value)))
    return Progress.positions[value]
end

function Progress.popupSeconds()
    local value = tonumber(Progress.vars().Rep_PopupSeconds)
    if value == nil then value = 5 end
    return math.max(2, math.min(15, math.floor(value)))
end

function Progress.signed(id)
    local index = Levels.indexOf(id)
    if index == nil then return nil end
    return index - Levels.neutralIndex()
end

function Progress.sideOf(level)
    if level > 0 then return 1 end
    if level < 0 then return -1 end
    return 0
end

function Progress.levelText(level)
    if level > 0 then return "+" .. tostring(level) end
    return tostring(level)
end

function Progress.accent(level)
    if level > 0 then return "accent" end
    if level < 0 then return "red" end
    return "hair"
end

function Progress.clamp01(value)
    if value < 0 then return 0 end
    if value > 1 then return 1 end
    return value
end

function Progress.bounds(index)
    local rows = Levels.rows
    local nextRow = rows[index + 1]
    local top = Levels.scoreMax
    if nextRow ~= nil then top = nextRow.min end
    return rows[index].min, top
end

function Progress.fill(level, index, score)
    local rows = Levels.rows
    local low, top = Progress.bounds(index)
    local span = math.max(1, top - low)
    if level > 0 then
        local nextLevel = nil
        if index < #rows then nextLevel = level + 1 end
        return Progress.clamp01((score - low) / span), nextLevel, math.max(0, top - score)
    end
    if level < 0 then
        local nextLevel = nil
        if index > 1 then nextLevel = level - 1 end
        return Progress.clamp01((top - score) / span), nextLevel, math.max(0, score - low)
    end
    local up = rows[index + 1].min
    local down = 1 - low
    if score >= 0 then
        return Progress.clamp01(score / up), 1, math.max(0, up - score)
    end
    return Progress.clamp01(-score / down), -1, math.max(0, score + down)
end

function Progress.slack()
    local value = tonumber(Progress.vars().Reputation_Hysteresis)
    if value == nil then return Levels.hysteresis end
    return math.max(0, math.min(100, math.floor(value)))
end

function Progress.reconcile(score, id)
    local value = tonumber(score)
    if value == nil then return id end
    value = Levels.clamp(value)
    local index = Levels.indexOf(id)
    if index ~= nil then
        local low, high = Levels.rangeOf(index)
        local slack = Progress.slack()
        if type(Levels.promoteNow) == "function" and Levels.promoteNow() then return Levels.at(value, id, slack).id end
        if value >= low - slack and value <= high + slack then return id end
    end
    return Levels.at(value).id
end

function Progress.view(score, id)
    id = Progress.reconcile(score, id)
    local index = Levels.indexOf(id)
    if index == nil then return nil end
    local level = index - Levels.neutralIndex()
    local view = { id = id, index = index, level = level, text = Progress.levelText(level), side = Progress.sideOf(level),
        title = Levels.name(id), accent = Progress.accent(level) }
    local value = tonumber(score)
    if value == nil then return view end
    value = Levels.clamp(value)
    view.score = value
    view.fraction, view.nextLevel, view.remaining = Progress.fill(level, index, value)
    if level == 0 then view.neutralSide = value >= 0 and 1 or -1 end
    return view
end

function Progress.direction(level, delta, scoreAfter)
    local change = tonumber(delta) or 0
    if change == 0 then return "none" end
    if level > 0 then
        if change > 0 then return "forward" end
        return "backward"
    end
    if level < 0 then
        if change < 0 then return "forward" end
        return "backward"
    end
    local after = tonumber(scoreAfter)
    if after == nil then return "none" end
    if math.abs(after) > math.abs(after - change) then return "forward" end
    return "backward"
end

function Progress.arrow(direction)
    if direction == "forward" then return "right" end
    if direction == "backward" then return "left" end
    return nil
end

function Progress.transition(oldLevel, newLevel)
    if oldLevel == nil or newLevel == nil or oldLevel == newLevel then return nil end
    if oldLevel ~= 0 and newLevel ~= 0 and Progress.sideOf(oldLevel) ~= Progress.sideOf(newLevel) then return "cross" end
    if math.abs(newLevel) > math.abs(oldLevel) then return "advance" end
    return "retreat"
end

function Progress.ease(t)
    local x = Progress.clamp01(tonumber(t) or 0)
    return x * x * (3 - 2 * x)
end

function Progress.lerp(from, to, t)
    return from + (to - from) * Progress.ease(t)
end

function Progress.frame(old, new, t)
    if new == nil then return nil, nil end
    if old == nil or old.fraction == nil or new.fraction == nil then return new.fraction, new end
    if old.level == new.level then return Progress.lerp(old.fraction, new.fraction, t), new end
    local kind = Progress.transition(old.level, new.level)
    local edge, start = 1, 0
    if kind == "retreat" then edge, start = 0, 1 end
    if kind == "cross" then edge, start = 0, 0 end
    if t < 0.5 then return Progress.lerp(old.fraction, edge, t * 2), old end
    return Progress.lerp(start, new.fraction, (t - 0.5) * 2), new
end

function Progress.clock()
    if type(getGameTime) ~= "function" then return nil end
    local ok, time = pcall(getGameTime)
    if not ok or time == nil or type(time.getWorldAgeHours) ~= "function" then return nil end
    local hours = tonumber(time:getWorldAgeHours())
    if hours == nil then return nil end
    local whole = math.floor(hours)
    local minutes = math.floor((hours - whole) * 60)
    return { day = math.floor(whole / 24) + 1, hour = whole % 24, minute = minutes }
end

function Progress.clockText(clock)
    if type(clock) ~= "table" then return "" end
    local hour, minute = tostring(clock.hour), tostring(clock.minute)
    if #hour < 2 then hour = "0" .. hour end
    if #minute < 2 then minute = "0" .. minute end
    return ProjectALife.Text.ui("Day {day} {time}", { day = clock.day, time = hour .. ":" .. minute })
end

function Progress.note(delta, cause, levelId, clock)
    local change = tonumber(delta)
    if change == nil or change == 0 then return false end
    local level = Progress.signed(levelId)
    local entry = { delta = change, cause = tostring(cause or ""), level = level, clock = clock }
    Progress.history[#Progress.history + 1] = entry
    while #Progress.history > Progress.historyMax do table.remove(Progress.history, 1) end
    return true
end

function Progress.recent()
    local list = {}
    for index = #Progress.history, 1, -1 do list[#list + 1] = Progress.history[index] end
    return list
end

function Progress.reset()
    Progress.history = {}
end

function Progress.reason(cause)
    return Icons.reasonOf(cause)
end

function Progress.humanReason(cause)
    local reason = Icons.reasonOf(cause)
    if reason == nil then return nil end
    return ProjectALife.Text.ui("You {reason}", { reason = reason })
end

function Progress.headline(delta)
    return ProjectALife.Text.ui("{amount} REPUTATION", { amount = Icons.deltaText(delta) })
end

function Progress.levelHeadline(level)
    return ProjectALife.Text.ui("LEVEL {level}", { level = Progress.levelText(level) })
end

function Progress.toGo(view)
    if view == nil or view.remaining == nil or view.nextLevel == nil then return nil end
    local amount = Icons.deltaText(view.remaining)
    if string.sub(amount, 1, 1) == "+" or string.sub(amount, 1, 1) == "-" then amount = string.sub(amount, 2) end
    return ProjectALife.Text.ui("{amount} to LEVEL {level}", { amount = amount, level = Progress.levelText(view.nextLevel) })
end

return Progress
