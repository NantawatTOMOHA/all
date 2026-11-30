require "ProjectALife/Novelty/Core/ALifeNoveltyHub"
require "ProjectALife/Novelty/Mood/ALifeNoveltyMoodData"

ProjectALife = ProjectALife or {}

local Novelty = ProjectALife.Novelty
local World = ProjectALife.NoveltyWorld
local Hub = ProjectALife.NoveltyHub

local Mood = {
    id = "mood",
    recent = {},
    now = "clear",
    metrics = { spoken = 0, silent = 0, noListener = 0, changes = 0, byCondition = {} },
}
ProjectALife.NoveltyMood = Mood
Novelty.register("mood", Mood)

function Mood.num(name) return Novelty.number("mood", name, 0) end

function Mood.slot()
    local slot = Hub.slot("mood")
    if type(slot.said) ~= "table" then slot.said = {} end
    return slot
end

function Mood.reset()
    Mood.recent = {}
    Mood.now = "clear"
    Mood.metrics = { spoken = 0, silent = 0, noListener = 0, changes = 0, byCondition = {} }
end

function Mood.walkNeeded() return false end

function Mood.conditions(weather, hour)
    local set = {}
    local kind = weather ~= nil and weather.kind or "clear"
    if kind == "storm" or kind == "snow" or kind == "rain" or kind == "fog" then set[kind] = true end
    local temp = weather ~= nil and weather.temp or nil
    if temp ~= nil and temp >= Mood.num("hotAbove") then set.hot = true end
    if temp ~= nil and temp <= Mood.num("coldBelow") then set.cold = true end
    if hour >= Mood.num("nightFrom") or hour < 4 then set.night = true end
    if hour >= Mood.num("dawnFrom") and hour < Mood.num("dawnTo") then set.dawn = true end
    return set
end

function Mood.top(set)
    for _, name in ipairs(ProjectALife.NoveltyData.mood.priority) do
        if set[name] then return name end
    end
    return nil
end

function Mood.shelter()
    return Mood.now == "storm" or Mood.now == "rain" or Mood.now == "snow"
end

Mood.spoke = nil

function Mood.once()
    local lab = ProjectALife.Experiments
    return Mood.spoke ~= nil and lab ~= nil and lab.enabled("ghsync2_weather_once") == true
end

function Mood.speak(entry, condition, hours)
    local data = ProjectALife.NoveltyData.mood
    local lines = data.lines[condition]
    if lines == nil then return nil, "no_lines" end
    local bodies = World.bodies(entry, Mood.num("listenTiles"))
    local body
    local once = Mood.once()
    for index = 1, #bodies do
        local pick = bodies[index]
        if World.friendly(pick) and not (once and Mood.spoke[pick.uid] == true) then body = pick break end
    end
    if body == nil then
        Mood.metrics.noListener = Mood.metrics.noListener + 1
        return nil, "no_listener"
    end
    local line = Novelty.pickFresh(lines, World.random, Mood.recent, Mood.num("recent"))
    local text = Novelty.text(line)
    if not World.say(body.shell, text) then return nil, "refused" end
    if Mood.spoke ~= nil then Mood.spoke[body.uid] = true end
    Mood.metrics.spoken = Mood.metrics.spoken + 1
    Mood.metrics.byCondition[condition] = (Mood.metrics.byCondition[condition] or 0) + 1
    return text
end

function Mood.hourly(ctx)
    local set = Mood.conditions(ctx.weather, ctx.hour)
    local top = Mood.top(set)
    local previous = Mood.now
    Mood.now = top or "clear"
    if top == nil then return end
    if top ~= previous then Mood.metrics.changes = Mood.metrics.changes + 1 end
    local slot = Mood.slot()
    local last = tonumber(slot.said[top]) or -1e9
    local fresh = top ~= previous or ctx.hours - last >= Mood.num("repeatHours")
    if not fresh or ctx.hours - last < Mood.num("repeatHours") * 0.5 then
        Mood.metrics.silent = Mood.metrics.silent + 1
        return
    end
    Mood.spoke = {}
    for _, entry in ipairs(ctx.players) do
        if World.random() < Mood.num("chance") then
            local text = Mood.speak(entry, top, ctx.hours)
            if text ~= nil then
                slot.said[top] = ctx.hours
                Hub.touch()
            end
        else
            Mood.metrics.silent = Mood.metrics.silent + 1
        end
    end
    Mood.spoke = nil
end

function Mood.clean()
    local slot = Mood.slot()
    slot.said = {}
    Hub.touch()
    return 0
end

function Mood.admin(action, entry)
    if action == "list" then return true, "Mood now: " .. Mood.now end
    if action == "force" then
        local weather = World.weather()
        local set = Mood.conditions(weather, World.hourOfDay())
        local top = Mood.top(set) or "dawn"
        local text, why = Mood.speak(entry, top, World.hours())
        if text == nil then return false, "Mood " .. top .. " not spoken: " .. tostring(why) end
        return true, "Mood " .. top .. ": " .. text
    end
    return false, "Unknown mood action"
end

function Mood.qa()
    local m = Mood.metrics
    local parts = {}
    for name, count in pairs(m.byCondition) do parts[#parts + 1] = name .. "=" .. count end
    table.sort(parts)
    return "now=" .. Mood.now .. " spoken=" .. m.spoken .. " silent=" .. m.silent .. " noListener=" .. m.noListener
        .. " changes=" .. m.changes .. " {" .. table.concat(parts, ",") .. "}"
end

return Mood
