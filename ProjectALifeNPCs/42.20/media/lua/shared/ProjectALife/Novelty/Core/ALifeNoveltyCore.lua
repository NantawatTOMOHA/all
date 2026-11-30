require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeText"

ProjectALife = ProjectALife or {}

if ProjectALife.Novelty ~= nil then return ProjectALife.Novelty end

local Novelty = {
    order = { "notes", "rumors", "memorials", "mood", "lost", "board" },
    rows = {
        notes = "novelty_notes", rumors = "novelty_rumors", memorials = "novelty_memorials",
        mood = "novelty_mood", lost = "novelty_lost", board = "novelty_board",
    },
    modules = {},
    cardCommand = "noveltyCard",
    boardCommand = "noveltyBoard",
}
ProjectALife.Novelty = Novelty
ProjectALife.NoveltyData = ProjectALife.NoveltyData or {}

function Novelty.enabled(id)
    local experiments = ProjectALife.Experiments
    local row = Novelty.rows[id]
    return experiments ~= nil and row ~= nil and experiments.enabled(row) == true
end

function Novelty.register(id, module)
    Novelty.modules[id] = module
    return module
end

function Novelty.data(id)
    return ProjectALife.NoveltyData[id] or {}
end

function Novelty.number(id, name, fallback)
    local numbers = Novelty.data(id).numbers
    local value = type(numbers) == "table" and tonumber(numbers[name]) or nil
    if value == nil then return fallback end
    return value
end

function Novelty.text(template, vars)
    return ProjectALife.Text.forPlayer(template, vars)
end

function Novelty.dirCode(dx, dy)
    local ax, ay = math.abs(dx), math.abs(dy)
    if ax < 0.5 and ay < 0.5 then return nil end
    local ns = dy < 0 and "n" or "s"
    local ew = dx > 0 and "e" or "w"
    if ay <= ax * 0.4142 then return ew end
    if ax <= ay * 0.4142 then return ns end
    return ns .. ew
end

function Novelty.dirWord(code)
    local Text = ProjectALife.Text
    if code == "n" then return Text.ui("north") end
    if code == "ne" then return Text.ui("north-east") end
    if code == "e" then return Text.ui("east") end
    if code == "se" then return Text.ui("south-east") end
    if code == "s" then return Text.ui("south") end
    if code == "sw" then return Text.ui("south-west") end
    if code == "w" then return Text.ui("west") end
    if code == "nw" then return Text.ui("north-west") end
    return Text.ui("around here")
end

function Novelty.round(distance)
    if distance < 10 then return math.floor(distance + 0.5) end
    if distance < 100 then return math.floor(distance / 10 + 0.5) * 10 end
    return math.floor(distance / 50 + 0.5) * 50
end

function Novelty.where(tx, ty, px, py)
    local dx, dy = tx - px, ty - py
    local distance = math.sqrt(dx * dx + dy * dy)
    if distance < 6 then return ProjectALife.Text.ui("right where you stand"), distance end
    local word = Novelty.dirWord(Novelty.dirCode(dx, dy))
    return ProjectALife.Text.ui("about {dist} steps {dir} of here", { dist = Novelty.round(distance), dir = word }), distance
end

function Novelty.place(x, y)
    local regions = ProjectALife.TownRegions
    if regions == nil or type(regions.distanceToTown) ~= "function" then return nil end
    local distance, town = regions.distanceToTown({ x = x, y = y })
    if distance == nil or town == nil then return nil end
    if distance <= 0 then return ProjectALife.Text.ui("in {town}", { town = town.label }), town.label end
    if distance <= 600 then return ProjectALife.Text.ui("near {town}", { town = town.label }), town.label end
    return nil, town.label
end

function Novelty.contains(list, value)
    for index = 1, #list do
        if list[index] == value then return true end
    end
    return false
end

function Novelty.remember(recent, value, keep)
    recent[#recent + 1] = value
    while #recent > keep do table.remove(recent, 1) end
end

function Novelty.pickFresh(list, rand, recent, keep)
    local count = #list
    if count == 0 then return nil end
    local start = math.floor(rand() * count) + 1
    if start > count then start = count end
    recent = recent or {}
    for step = 0, count - 1 do
        local index = (start - 1 + step) % count + 1
        if not Novelty.contains(recent, list[index]) then
            Novelty.remember(recent, list[index], keep or 3)
            return list[index], index
        end
    end
    Novelty.remember(recent, list[start], keep or 3)
    return list[start], start
end

function Novelty.distance(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

function Novelty.plain(value, depth)
    local kind = type(value)
    if kind == "string" or kind == "number" or kind == "boolean" then return value end
    if kind ~= "table" or (depth or 0) > 6 then return nil end
    local copy = {}
    for key, inner in pairs(value) do
        local keyKind = type(key)
        if keyKind == "string" or keyKind == "number" then
            local clean = Novelty.plain(inner, (depth or 0) + 1)
            if clean ~= nil then copy[key] = clean end
        end
    end
    return copy
end

function Novelty.count(list)
    local total = 0
    for _ in pairs(list or {}) do total = total + 1 end
    return total
end

function Novelty.tidy(text)
    if type(text) ~= "string" then return text end
    text = string.gsub(text, "%s+$", "")
    while string.sub(text, -1) == "." and string.sub(text, -2) ~= ".." do
        text = string.sub(text, 1, -2)
    end
    return text
end

function Novelty.card(kind, title, text, extra)
    local payload = { kind = kind, title = title, text = text }
    if type(extra) == "table" then
        for key, value in pairs(extra) do payload[key] = value end
    end
    return payload
end

return Novelty
