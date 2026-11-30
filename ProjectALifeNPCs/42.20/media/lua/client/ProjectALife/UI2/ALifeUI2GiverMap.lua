require "ISUI/ISPanel"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Interface/ALifeMapLabels"

ProjectALife = ProjectALife or {}

local G = { rows = {}, metrics = { received = 0, attached = 0, drawn = 0 } }
ProjectALife.UI2GiverMap = G

G.color = { r = 1.0, g = 0.72, b = 0.18 }
G.staleColor = { r = 0.62, g = 0.62, b = 0.62 }

function G.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("dlgtrees_tasks") == true
end

function G.clean(text, limit)
    text = string.gsub(tostring(text or ""), "[<>]", "")
    return string.sub(text, 1, limit or 48)
end

function G.receive(module, command, args)
    if module ~= "ProjectALife" or command ~= "taskGiverMap" or type(args) ~= "table" then return end
    local rows = {}
    for index, row in ipairs(type(args.rows) == "table" and args.rows or {}) do
        if index > 12 then break end
        if type(row) == "table" and tonumber(row.x) ~= nil and tonumber(row.y) ~= nil then
            rows[#rows + 1] = { x = tonumber(row.x), y = tonumber(row.y), stale = row.stale == true,
                name = G.clean(row.name, 32), title = G.clean(row.title, 40),
                label = G.clean(row.name, 32) .. ": " .. G.clean(row.title, 40) }
        end
    end
    G.rows = rows
    G.metrics.received = G.metrics.received + 1
    local labels = ProjectALife.MapLabels
    if labels ~= nil and labels.on() and G.on() then
        local list = {}
        for _, row in ipairs(rows) do
            local lines = { row.title }
            if row.stale then lines[#lines + 1] = "Last seen here" end
            list[#list + 1] = { text = row.name, x = row.x, y = row.y, lines = lines }
        end
        labels.replaceKind("task", list)
        labels.attach()
    end
    G.attach()
end

G.Layer = ISPanel:derive("ALifeGiverMapLayer")

function G.Layer:prerender() end

function G.draw(target, api, w, h)
    if not G.on() or #G.rows == 0 or target == nil then return end
    if ProjectALife.MapLabels ~= nil and ProjectALife.MapLabels.on() then return end
    if api == nil or type(api.worldToUIX) ~= "function" then return end
    if type(target.drawRect) ~= "function" or type(target.drawText) ~= "function" then return end
    w, h = tonumber(w) or 0, tonumber(h) or 0
    for _, row in ipairs(G.rows) do
        local sx, sy = api:worldToUIX(row.x, row.y), api:worldToUIY(row.x, row.y)
        if sx ~= nil and sy ~= nil and sx >= -40 and sy >= -20 and sx <= w + 40 and sy <= h + 20 then
            local c = row.stale and G.staleColor or G.color
            target:drawRect(sx - 5, sy - 5, 10, 10, 0.9, 0, 0, 0)
            target:drawRect(sx - 4, sy - 4, 8, 8, 1.0, c.r, c.g, c.b)
            local label = row.stale and (row.label .. " (last seen)") or row.label
            target:drawText(label, sx + 9, sy - 8, c.r, c.g, c.b, 1, UIFont.Small)
            G.metrics.drawn = G.metrics.drawn + 1
        end
    end
end

function G.Layer:render()
    local map = self.parent
    G.draw(self, map ~= nil and map.mapAPI or nil, self.width, self.height)
end

function G.fixOn()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("mapclick_fix") == true
end

function G.wrap(map)
    if map == nil then return false end
    if map.alifeGiverWrapped == true then return true end
    local base = map.render
    if type(base) ~= "function" then return false end
    map.alifeGiverWrapped = true
    map.render = function(self, ...)
        local result = base(self, ...)
        if G.fixOn() then G.draw(self, self.mapAPI, self.width, self.height) end
        return result
    end
    G.metrics.wrapped = (G.metrics.wrapped or 0) + 1
    return true
end

function G.dropLayer()
    local layer = G.layer
    G.layer = nil
    if layer == nil then return end
    local parent = layer.parent
    if parent ~= nil and type(parent.removeChild) == "function" then parent:removeChild(layer) end
end

function G.attach()
    local map = ISWorldMap_instance
    if G.fixOn() then
        G.dropLayer()
        local wrapped = G.wrap(map)
        if wrapped then G.metrics.attached = G.metrics.attached + 1 end
        return wrapped
    end
    if map == nil or type(map.addChild) ~= "function" then return false end
    if G.layer ~= nil and G.layer.parent == map then return true end
    local layer = G.Layer:new(0, 0, map.width, map.height)
    layer:initialise()
    layer.background = false
    layer:setAnchorRight(true)
    layer:setAnchorBottom(true)
    map:addChild(layer)
    if layer.javaObject ~= nil and type(layer.javaObject.setConsumeMouseEvents) == "function" then layer.javaObject:setConsumeMouseEvents(false) end
    G.layer = layer
    G.metrics.attached = G.metrics.attached + 1
    return true
end

function G.install()
    if G.installed == true then return end
    G.installed = true
    if ISWorldMap ~= nil and type(ISWorldMap.ShowWorldMap) == "function" then
        local show = ISWorldMap.ShowWorldMap
        ISWorldMap.ShowWorldMap = function(...)
            local result = show(...)
            if G.on() then G.attach() end
            return result
        end
    end
    if type(Events) == "table" and Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(G.receive) end
end

G.install()

return G
