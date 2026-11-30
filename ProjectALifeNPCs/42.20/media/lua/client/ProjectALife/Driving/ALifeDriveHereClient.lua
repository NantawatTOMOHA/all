require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalkUi"
require "ProjectALife/Driving/ALifeDriveHere"
require "ProjectALife/Driving/ALifeCarsTool"
require "ProjectALife/Driving/ALifeDrivingFleetClient"

ProjectALife = ProjectALife or {}

local Here = ProjectALife.DriveHere
local Text = ProjectALife.Text
local Client = {
    markers = {},
    icons = {},
    iconDir = "media/textures/ProjectALife/Orders/",
    serviceGapMs = 250,
    viewGapMs = 1000,
    clearAfterMs = 4000,
    serviceAt = 0,
    viewAt = 0,
    metrics = { menus = 0, clicks = 0, faults = 0, markers = 0 },
    colors = {
        road = { 0.25, 0.9, 0.35 }, paved = { 0.4, 0.85, 0.5 }, ground = { 0.95, 0.8, 0.25 },
        blocked = { 0.95, 0.25, 0.2 }, unloaded = { 0.95, 0.25, 0.2 }, target = { 0.3, 0.6, 1.0 },
    },
}
ProjectALife.DriveHereClient = Client

function Client.icon(id)
    if type(getTexture) ~= "function" then return nil end
    local cached = Client.icons[id]
    if cached == nil then
        local ok, texture = pcall(getTexture, Client.iconDir .. id .. ".png")
        cached = ok and texture or false
        Client.icons[id] = cached
    end
    return cached or nil
end

function Client.reasonText(reason)
    if reason == "too_close" then return Text.ui("That spot is too close for the car to drive to.") end
    if reason == "too_far" then return Text.ui("That spot is too far away.") end
    if reason == "unloaded" then return Text.ui("That spot is not loaded yet.") end
    if reason == "indoors" then return Text.ui("A car cannot drive indoors.") end
    if reason == "no_room" then return Text.ui("There is no clear room for the car near that spot.") end
    if reason == "busy" then return Text.ui("The car is busy. Wait for it, or stop it first.") end
    if reason == "admin" then return Text.ui("Only an admin can drive NPC cars.") end
    if reason == "switched_off" then return Text.ui("Drive here is switched off in the sandbox options.") end
    if reason == "player_mode" then return Text.ui("A player drives this car.") end
    if reason == "not_loaded" then return Text.ui("The car is not loaded.") end
    if reason == "lab_off" or reason == "mp_off" then return Text.ui("NPC driving is not enabled for this session.") end
    if reason == "no_car" then return Text.ui("There is no NPC car with a crew near you.") end
    if reason == "not_armed" then return Text.ui("Press Drive to clicked spot on the Cars page first.") end
    if reason == "crew_out" then return Text.ui("The crew is already outside the car.") end
    if reason == "no_road" then return Text.ui("No road was found around the car.") end
    if reason == "no_escape_road" or reason == "drive_off_unavailable" then return Text.ui("The car found no road to leave on.") end
    return Text.ui("The car cannot go there: {why}", { why = tostring(reason) })
end

function Client.note(text, good)
    local player = getSpecificPlayer and getSpecificPlayer(0) or nil
    if player == nil then return end
    local tone = "warn"
    if good then tone = "good" end
    if ProjectALife.Notice ~= nil and ProjectALife.Notice.line("car", text, tone) then return end
    pcall(function()
        if good then player:setHaloNote(text, 140, 220, 160, 180)
        else player:setHaloNote(text, 235, 150, 90, 220) end
    end)
end

function Client.clearMarkers()
    local list = Client.markers
    Client.markers = {}
    for index = 1, #list do
        local marker = list[index]
        if marker ~= nil and type(marker.remove) == "function" then pcall(marker.remove, marker) end
    end
end

function Client.mark(points, z)
    Client.clearMarkers()
    local markers = type(getWorldMarkers) == "function" and getWorldMarkers() or nil
    local cell = type(getCell) == "function" and getCell() or nil
    if markers == nil or cell == nil or type(markers.addGridSquareMarker) ~= "function" then return 0 end
    local shown = 0
    for index = 1, math.min(#points, Here.settings.maxSamples + 1) do
        local point = points[index]
        local square = cell:getGridSquare(math.floor(point.x), math.floor(point.y), z)
        if square ~= nil then
            local color = Client.colors[point.kind] or Client.colors.ground
            local made = nil
            pcall(function() made = markers:addGridSquareMarker(square, color[1], color[2], color[3], true, 0.6) end)
            if made ~= nil then
                if type(made.setScaleCircleTexture) == "function" then pcall(made.setScaleCircleTexture, made, true) end
                Client.markers[#Client.markers + 1] = made
                shown = shown + 1
            end
        end
    end
    Client.metrics.markers = shown
    return shown
end

function Client.planned(s, order)
    local path = s.detourPoints
    if type(path) ~= "table" or #path < 2 then return nil end
    local points, first = {}, math.max(1, tonumber(s.detourIndex) or 1)
    local scene = Here.scene(s.vehicle)
    local step = math.max(6, math.ceil((#path - first) / Here.settings.maxSamples))
    for index = first, #path, step do
        local p = path[index]
        if #points >= Here.settings.maxSamples then break end
        points[#points + 1] = { x = p.x, y = p.y, kind = Here.kind(scene, p.x, p.y) }
    end
    points[#points + 1] = { x = order.x, y = order.y, kind = "target" }
    return points
end

function Client.view(client, now)
    local best = nil
    for id, order in pairs(client.driveHere or {}) do
        if best == nil or order.at > best.order.at then best = { id = id, order = order } end
    end
    if best == nil then
        if Client.shownUntil ~= nil and now >= Client.shownUntil then
            Client.clearMarkers()
            Client.shownUntil = nil
        end
        return
    end
    local s = client.sessions[best.id]
    local car = getVehicleById(best.id)
    if car == nil then Client.clearMarkers() return end
    local points = s ~= nil and Client.planned(s, best.order) or nil
    if points == nil then
        local preview = Here.preview(car, best.order)
        points = preview.points
        points[#points + 1] = { x = best.order.x, y = best.order.y, kind = "target" }
    end
    Client.mark(points, math.floor(car:getZ() + 0.0001))
    Client.shownUntil = now + Client.clearAfterMs
end

function Client.tick()
    local client = ProjectALife.DrivingDemoClient
    if client == nil or type(getTimestampMs) ~= "function" then return end
    local now = getTimestampMs()
    if now < Client.serviceAt then return end
    Client.serviceAt = now + Client.serviceGapMs
    local ok, ran = pcall(Here.service, client, now)
    if not ok then
        Client.metrics.faults = Client.metrics.faults + 1
        return
    end
    if ran > 0 or Client.shownUntil ~= nil then
        if now >= Client.viewAt then
            Client.viewAt = now + Client.viewGapMs
            local shown = pcall(Client.view, client, now)
            if not shown then Client.metrics.faults = Client.metrics.faults + 1 end
        end
    end
end

function Client.go(row)
    Client.metrics.clicks = Client.metrics.clicks + 1
    local player = getSpecificPlayer(0)
    local client = ProjectALife.DrivingDemoClient
    if player == nil or client == nil then return false end
    local ok, result, detail = pcall(Here.order, player, client, row.id, row.target)
    if not ok then
        Here.log("car=" .. tostring(row.id) .. " order failed: " .. tostring(result))
        Client.note(Text.ui("The car cannot go there."), false)
        return false
    end
    if result ~= true then
        Client.note(Client.reasonText(detail), false)
        return false
    end
    Client.note(Text.ui("{name} is driving there", { name = row.name }), true)
    Client.view(client, getTimestampMs())
    return true
end

function Client.pickGo(row)
    Client.metrics.clicks = Client.metrics.clicks + 1
    local ok, result, why = pcall(ProjectALife.CarsTool.pickSquare, row.playerNum, row.square)
    if not ok then
        Client.note(Text.ui("The car cannot go there."), false)
        return false
    end
    if result ~= true then
        Client.note(Client.reasonText(why), false)
        return false
    end
    Client.note(Text.ui("{name} is driving there", { name = why.name }), true)
    return true
end

function Client.addPick(playerNum, context, worldobjects, square)
    local builder = ProjectALife.MenuBuilder
    local target = builder ~= nil and type(builder.slot) == "function" and builder.slot(context, worldobjects) or context
    local option = target:addOption(Text.ui("Send the car here"), { playerNum = playerNum, square = square }, Client.pickGo)
    if option == nil then return nil end
    option.iconTexture = Client.icon("go_to")
    if builder ~= nil and type(builder.rank) == "function" and type(builder.RANK) == "table" then builder.rank(target, option, builder.RANK.drive) end
    return option
end

function Client.stop(row)
    local client = ProjectALife.DrivingDemoClient
    if client == nil then return false end
    Here.stop(client, row.id)
    Client.note(Text.ui("{name} is stopping", { name = row.name }), true)
    return true
end

function Client.tooltip(option, text)
    if text == nil or ISToolTip == nil or type(ISToolTip.new) ~= "function" then return option end
    local tip = ISToolTip:new()
    if type(tip.initialise) == "function" then tip:initialise() end
    if type(tip.setVisible) == "function" then tip:setVisible(false) end
    tip.description = text
    option.toolTip = tip
    return option
end

function Client.summary(car, target, scene)
    local preview = Here.preview(car, target, scene)
    local text = Text.ui("{tiles} tiles away, {pct} percent of the straight line is road or pavement. The car plans its own route and stops if it is blocked.",
        { tiles = math.floor(preview.tiles + 0.5), pct = preview.roadPercent })
    if preview.counts.blocked > 0 or preview.counts.unloaded > 0 then
        text = text .. " " .. Text.ui("The straight line crosses {n} blocked or unloaded spots.", { n = preview.counts.blocked + preview.counts.unloaded })
    end
    return text
end

function Client.rowFor(entry, target)
    return { id = entry.id, name = entry.name, target = target }
end

function Client.clickedSquare(worldobjects)
    local builder = ProjectALife.MenuBuilder
    if builder ~= nil and type(builder.clickedSquare) == "function" then return builder.clickedSquare(worldobjects) end
    for _, object in ipairs(type(worldobjects) == "table" and worldobjects or {}) do
        local ok, square = pcall(function() return object:getSquare() end)
        if ok and square ~= nil then return square end
    end
    return nil
end

function Client.label(entry, many)
    local name = entry.name
    if entry.companion then name = name .. " " .. Text.ui("(companion)") end
    if many then return Text.ui("Drive here: {name}", { name = name }) end
    return Text.ui("Drive here")
end

function Client.addEntry(menu, entry, many, point)
    local row = Client.rowFor(entry, point)
    if entry.ordered and entry.state ~= "ready" and entry.state ~= "outside" then
        local stop = menu:addOption(Text.ui("Stop {name}", { name = entry.name }), row, Client.stop)
        if stop ~= nil then stop.iconTexture = Client.icon("hold") end
        return stop
    end
    local option = menu:addOption(Client.label(entry, many), row, Client.go)
    if option == nil then return nil end
    option.iconTexture = Client.icon("go_to")
    if entry.state ~= "ready" and entry.state ~= "outside" then
        option.notAvailable = true
        Client.tooltip(option, Client.reasonText("busy"))
        return option
    end
    local target, reason, scene = Here.target(entry.car, point.x, point.y)
    if target == nil then
        option.notAvailable = true
        Client.tooltip(option, Client.reasonText(reason))
        return option
    end
    row.target = target
    Client.tooltip(option, Client.summary(entry.car, target, scene))
    return option
end

function Client.submenu(context, title, worldobjects)
    local builder = ProjectALife.MenuBuilder
    local target = builder ~= nil and type(builder.slot) == "function" and builder.slot(context, worldobjects) or context
    local option = target:addOption(title, nil, nil)
    option.iconTexture = Client.icon("go_to")
    if builder ~= nil and type(builder.rank) == "function" and type(builder.RANK) == "table" then builder.rank(target, option, builder.RANK.drive) end
    if type(ISContextMenu) ~= "table" or type(ISContextMenu.getNew) ~= "function" or type(target.addSubMenu) ~= "function" then return nil end
    local sub = ISContextMenu:getNew(target)
    target:addSubMenu(option, sub)
    return sub
end

function Client.addOptions(playerNum, context, worldobjects)
    if playerNum ~= 0 then return false end
    local player = getSpecificPlayer(playerNum)
    local client = ProjectALife.DrivingDemoClient
    if player == nil or client == nil then return false end
    if Here.gate(player) ~= nil then return false end
    if player:getVehicle() ~= nil then return false end
    local square = Client.clickedSquare(worldobjects)
    if square == nil then return false end
    if ProjectALife.CarsTool.armed(playerNum) then Client.addPick(playerNum, context, worldobjects, square) end
    local entries = Here.candidates(player, client)
    if #entries == 0 then return false end
    local point = { x = square:getX() + 0.5, y = square:getY() + 0.5, z = square:getZ() }
    Client.metrics.menus = Client.metrics.menus + 1
    if #entries == 1 then
        local builder = ProjectALife.MenuBuilder
        local target = builder ~= nil and type(builder.slot) == "function" and builder.slot(context, worldobjects) or context
        local option = Client.addEntry(target, entries[1], false, point)
        if builder ~= nil and option ~= nil and type(builder.rank) == "function" and type(builder.RANK) == "table" then builder.rank(target, option, builder.RANK.drive) end
        return true
    end
    local sub = Client.submenu(context, Text.ui("Drive here..."), worldobjects)
    if sub == nil then return false end
    for _, entry in ipairs(entries) do Client.addEntry(sub, entry, true, point) end
    return true
end

function Client.fill(playerNum, context, worldobjects, test)
    if test or type(context) ~= "table" or type(context.addOption) ~= "function" then return end
    -- menu group: dev, Diagnostics only
    local prefs = ProjectALife.MenuPrefs
    if prefs ~= nil and type(prefs.menuDevRows) == "function" and not prefs.menuDevRows() then return end
    local ok = pcall(Client.addOptions, playerNum, context, worldobjects)
    if not ok then Client.metrics.faults = Client.metrics.faults + 1 end
end

Here.onHalt = function(id, why)
    Client.note(Text.ui("The car stopped: {why}", { why = why }), false)
end

Here.onRefuse = nil

if type(Events) == "table" then
    if Events.OnFillWorldObjectContextMenu ~= nil and type(Events.OnFillWorldObjectContextMenu.Add) == "function" then
        Events.OnFillWorldObjectContextMenu.Add(ProjectALife.TalkUi.guarded(Client.fill))
    end
end

return Client
