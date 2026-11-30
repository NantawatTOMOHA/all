ProjectALife = ProjectALife or {}

local Adapter = {}
ProjectALife.ViewpointAdapter = Adapter

function Adapter.cacheOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("viewpoint_adapter_cache") == true
end

function Adapter.active(num)
    if num ~= 0 then return false end
    if type(getNumActivePlayers) == "function" and getNumActivePlayers() > 1 then return false end
    local view = ProjectALife.UI2Viewpoint
    if Adapter.cacheOn() and view ~= nil and type(view.threeD) == "function" then return view.threeD(0) == true end
    if Viewpoint == nil or Viewpoint.View == nil or type(Viewpoint.View.next) ~= "function" then return false end
    local ok, destination = pcall(Viewpoint.View.next)
    if not ok then return false end
    return destination == "third" or destination == "isometric"
end

Adapter.reachTiles = 9

function Adapter.reachRow()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("compat_viewpoint_reach") == true
end

function Adapter.reachSq(num, base)
    if not Adapter.reachRow() or not Adapter.active(num or 0) then return base end
    return math.max(base, Adapter.reachTiles * Adapter.reachTiles)
end

function Adapter.wrapWidth(defaultWidth, e, num)
    if not Adapter.active(num) or type(getPlayerScreenWidth) ~= "function" then return defaultWidth end
    local width = getPlayerScreenWidth(num)
    if type(width) ~= "number" or width <= 0 then return defaultWidth end
    return math.min(defaultWidth, math.max(16, width - e.inner - e.padX - e.pad * 2))
end

function Adapter.hud(e, view)
    e.w = e.wHead
    e.x = math.floor((view.w - e.w) * 0.5)
    e.y = math.max(e.pad, math.floor(view.h * 0.88 - e.h))
    e.tipX, e.tipY = e.x + e.w * 0.5, e.y + e.h
    e.mode = 1
    e.distanceCount = nil
    e.tailVisible = false
end

function Adapter.name(name, width, manager, font)
    if manager:MeasureStringX(font, name) <= width then return name end
    local shown = ""
    for word in string.gmatch(name, "%S+") do
        local candidate = word
        if shown ~= "" then candidate = shown .. " " .. word end
        if manager:MeasureStringX(font, candidate .. "...") > width then break end
        shown = candidate
    end
    return shown .. "..."
end
