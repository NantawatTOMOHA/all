require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Wheel = { row = "ui_wheelpages" }
ProjectALife.WheelPages = Wheel

function Wheel.active()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled(Wheel.row) == true
end

function Wheel.pages(count, capacity)
    count, capacity = tonumber(count) or 0, math.max(1, math.floor(tonumber(capacity) or 1))
    return math.max(1, math.ceil(count / capacity))
end

function Wheel.clamp(page, pages)
    page = math.floor(tonumber(page) or 1)
    pages = math.max(1, math.floor(tonumber(pages) or 1))
    if page < 1 then return 1 end
    if page > pages then return pages end
    return page
end

function Wheel.target(page, pages, delta)
    delta = tonumber(delta) or 0
    local step = 0
    if delta > 0 then step = 1 elseif delta < 0 then step = -1 end
    return Wheel.clamp(Wheel.clamp(page, pages) + step, pages)
end

return Wheel
