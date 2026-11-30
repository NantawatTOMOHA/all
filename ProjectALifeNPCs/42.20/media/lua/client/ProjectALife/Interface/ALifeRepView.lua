require "ProjectALife/Core/ALifeText"
require "ProjectALife/Records/ALifeRepLevels"
require "ProjectALife/Records/ALifeRepIcons"
require "ProjectALife/Missions/ALifeTaskRules"
require "ProjectALife/UI2/ALifeUI2RepProgress"
require "ProjectALife/Factions/ALifeFollowBData"

ProjectALife = ProjectALife or {}

local Levels = ProjectALife.RepLevels
local Icons = ProjectALife.RepIcons
local View = { order = { "law", "military", "civilian", "family", "crime" }, maxReasons = 2 }
ProjectALife.RepView = View

View.tones = { friendly = "optSelect", careful = "optImportant", hide = "optRisky", fear = "optRisky", bargain = "optImportant" }

function View.groupText(key, who)
    local vars = { who = who }
    if key == "friendly" then return ProjectALife.Text.ui("Friendly: {who}", vars) end
    if key == "careful" then return ProjectALife.Text.ui("Careful with you: {who}", vars) end
    if key == "hide" then return ProjectALife.Text.ui("Hide from you: {who}", vars) end
    if key == "fear" then return ProjectALife.Text.ui("Afraid of you: {who}", vars) end
    return ProjectALife.Text.ui("Will bargain with you: {who}", vars)
end

function View.blocName(bloc)
    if bloc == "law" then return ProjectALife.Text.ui("Law") end
    if bloc == "military" then return ProjectALife.Text.ui("Military") end
    if bloc == "civilian" then return ProjectALife.Text.ui("Civilians") end
    if bloc == "family" then return ProjectALife.Text.ui("Families") end
    if bloc == "crime" then return ProjectALife.Text.ui("Gangs") end
    return tostring(bloc)
end

function View.unitNote()
    return ProjectALife.Text.ui("Your score runs from {low} to {high}. Every change counts in the same points",
        { low = Icons.signed(Levels.scoreMin), high = Icons.signed(Levels.scoreMax) })
end

function View.posOf(score, x, width)
    local value = Levels.clamp(score)
    return x + math.floor((value - Levels.scoreMin) / (Levels.scoreMax - Levels.scoreMin) * width + 0.5)
end

function View.groupOf(word)
    local cell = Levels.cells[word]
    if cell == nil then return nil end
    if cell.stance == "friendly" then return "friendly" end
    if cell.stance == "careful" then
        if cell.hide == true then return "hide" end
        return "careful"
    end
    if cell.fear == true then return "fear" end
    if cell.bargain == true then return "bargain" end
    return nil
end

function View.points(amount)
    local text = Icons.deltaText(math.abs(tonumber(amount) or 0))
    if string.sub(text, 1, 1) == "+" then text = string.sub(text, 2) end
    return text
end

function View.taskPercent(index)
    local low, high = Levels.rangeOf(index)
    local rules = ProjectALife.TaskRules
    if low == nil or rules == nil or type(rules.chance) ~= "function" then return nil end
    return math.floor(rules.chance((low + high) / 2) * 100 + 0.5)
end

function View.effects(index)
    local row = Levels.rows[index]
    local list = {}
    if row == nil then return list end
    local by = {}
    for _, bloc in ipairs(View.order) do
        local group = View.groupOf(type(row.bloc) == "table" and row.bloc[bloc] or nil)
        if group ~= nil then
            by[group] = by[group] or {}
            by[group][#by[group] + 1] = View.blocName(bloc)
        end
    end
    for _, key in ipairs({ "friendly", "careful", "bargain", "hide", "fear" }) do
        if by[key] ~= nil then
            list[#list + 1] = { tone = View.tones[key], text = View.groupText(key, table.concat(by[key], ", ")) }
        end
    end
    if #list == 0 then list[#list + 1] = { tone = "dim", text = ProjectALife.Text.ui("Nobody treats you differently yet") } end
    for _, line in ipairs(View.blocLines(index)) do list[#list + 1] = line end
    if row.robbery == "bargain" then list[#list + 1] = { tone = "optImportant", text = ProjectALife.Text.ui("Robbery victims hand things over") } end
    local percent = View.taskPercent(index)
    if percent ~= nil then
        if percent < 1 then
            list[#list + 1] = { tone = "dim", text = ProjectALife.Text.ui("Jobs on offer: nobody") }
        else
            list[#list + 1] = { tone = "dim", text = ProjectALife.Text.ui("Jobs on offer: {percent}% of people", { percent = tostring(percent) }) }
        end
    end
    return list
end

function View.blocLines(index)
    local lines = {}
    local experiments = ProjectALife.Experiments
    if experiments == nil or experiments.enabled("followb_stance") ~= true then return lines end
    local store = ProjectALife.StatusStore
    local reputation = store ~= nil and store.reputation or nil
    local blocs = type(reputation) == "table" and reputation.blocs or nil
    local personal = type(reputation) == "table" and reputation.personal or nil
    if type(blocs) ~= "table" or type(personal) ~= "table" or Levels.indexOf(personal.level) ~= index then return lines end
    local names = ProjectALife.FollowBData.stance.names
    for _, entry in ipairs(blocs) do
        local shift = tonumber(entry.shift) or 0
        local name = names[entry.bloc] ~= nil and ProjectALife.Text.ui(names[entry.bloc].text) or tostring(entry.bloc)
        local steps = (shift > 0 and "+" or "") .. tostring(shift)
        if shift > 0 then
            lines[#lines + 1] = { tone = "optSelect", text = ProjectALife.Text.ui("{who} think better of you now, {steps}", { who = name, steps = steps }) }
        elseif shift < 0 then
            lines[#lines + 1] = { tone = "optRisky", text = ProjectALife.Text.ui("{who} think worse of you now, {steps}", { who = name, steps = steps }) }
        end
    end
    return lines
end

function View.known(index, lo, hi)
    if lo ~= nil and index < lo then return false end
    if hi ~= nil and index > hi then return false end
    return true
end

function View.realOn()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled("rep_real_threshold") == true
end

function View.slack()
    local progress = ProjectALife.RepProgress
    if progress ~= nil and type(progress.slack) == "function" then return progress.slack() end
    return Levels.hysteresis
end

function View.slackFor(index, up)
    if type(Levels.promoteNow) == "function" and Levels.promoteNow() then
        local neutral = Levels.neutralIndex()
        if (up and index >= neutral) or (not up and index <= neutral) then return 0 end
    end
    return View.slack()
end

function View.upAt(index)
    local row = Levels.rows[index + 1]
    if row == nil then return nil end
    if View.realOn() then return row.min + View.slackFor(index, true) end
    return row.min
end

function View.downAt(index)
    local row = Levels.rows[index]
    if row == nil then return nil end
    if View.realOn() then return row.min - View.slackFor(index, false) end
    return row.min
end

function View.reach(index, score, lo, hi)
    local rows = Levels.rows
    local value = tonumber(score)
    local up, down = nil, nil
    if value == nil or rows[index] == nil then return nil, nil end
    if rows[index + 1] ~= nil then
        local target = View.upAt(index)
        local vars = { score = Icons.signed(target), left = View.points(math.max(0, target - value)) }
        if View.known(index + 1, lo, hi) then
            vars.name = Levels.name(rows[index + 1].id)
            up = ProjectALife.Text.ui("Up: {name} at {score}, {left} to go", vars)
        else
            up = ProjectALife.Text.ui("Up: a new level at {score}, {left} to go", vars)
        end
    end
    if index > 1 then
        local target = View.downAt(index)
        local vars = { score = Icons.signed(target), left = View.points(math.max(0, value - target + 1)) }
        if View.known(index - 1, lo, hi) then
            vars.name = Levels.name(rows[index - 1].id)
            down = ProjectALife.Text.ui("Down: {name} below {score}, {left} to go", vars)
        else
            down = ProjectALife.Text.ui("Down: a lower level below {score}, {left} to go", vars)
        end
    end
    return up, down
end

function View.history()
    local progress = ProjectALife.RepProgress
    local list = {}
    if progress == nil or type(progress.recent) ~= "function" then return list end
    local show = progress.showReasons()
    for _, entry in ipairs(progress.recent()) do
        local reason = nil
        if show then reason = Icons.reasonOf(entry.cause) end
        if reason == nil then reason = ProjectALife.Text.ui("Reputation changed") end
        list[#list + 1] = { delta = entry.delta, amount = Icons.deltaText(entry.delta), reason = reason, clock = entry.clock }
    end
    return list
end

return View
