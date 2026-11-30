require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Admin/ALifeGmData"
require "ProjectALife/Admin/ALifeGmPlan"
require "ProjectALife/Admin/ALifeDebugSpawner"

ProjectALife = ProjectALife or {}

if ProjectALife.GmClient ~= nil then return ProjectALife.GmClient end

local Client = {
    selected = nil,
    orders = {},
    places = {},
    pending = {},
    seen = {},
    markers = {},
    expiry = 2,
    dir = "N",
    markId = nil,
    placeFaction = nil,
    nextRefreshMs = 0,
    listeners = {},
    registered = false,
    metrics = { sent = 0, received = 0, spawned = 0, selected = 0, orders = 0, refused = 0, places = 0 },
}
ProjectALife.GmClient = Client

function Client.on()
    return ProjectALife.Experiments.enabled("gmtools")
end

function Client.placeOn()
    return Client.on() and ProjectALife.Experiments.enabled("gmtools_place")
end

function Client.execOn()
    return Client.on() and ProjectALife.Experiments.enabled("gmtools_execute")
end

function Client.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Client.player(playerNum)
    return type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum or 0) or nil
end

function Client.say(playerNum, text)
    local player = Client.player(playerNum)
    if player == nil then return end
    local notice = ProjectALife.Notice
    if notice ~= nil and type(notice.line) == "function" and notice.line("system", text, "info") then return end
    if type(player.Say) == "function" then player:Say(text) end
end

Client.writes = { gmOrder = true, gmCancel = true, gmClear = true, gmPlace = true, gmPlaceRemove = true }

function Client.send(playerNum, command, args)
    if Client.writes[command] == true and not Client.execOn() then
        Client.metrics.blocked = (Client.metrics.blocked or 0) + 1
        return false
    end
    local player = Client.player(playerNum)
    if player == nil or type(sendClientCommand) ~= "function" then return false end
    sendClientCommand(player, "ProjectALife", command, args or {})
    Client.metrics.sent = Client.metrics.sent + 1
    return true
end

function Client.watch(fn)
    if type(fn) == "function" then Client.listeners[#Client.listeners + 1] = fn end
end

function Client.changed()
    for index = 1, #Client.listeners do Client.listeners[index](Client) end
end

function Client.position(square)
    if square == nil then return nil end
    if type(square) == "table" and tonumber(square.x) ~= nil and tonumber(square.y) ~= nil then
        return { x = math.floor(tonumber(square.x)), y = math.floor(tonumber(square.y)), z = math.floor(tonumber(square.z) or 0) }
    end
    if type(square.getX) ~= "function" then return nil end
    local ok, x, y, z = pcall(function() return square:getX(), square:getY(), square:getZ() end)
    if not ok or type(x) ~= "number" then return nil end
    return { x = math.floor(x), y = math.floor(y), z = math.floor(z or 0) }
end

function Client.markRows()
    local marks = ProjectALife.Marks
    if marks == nil or type(marks.on) ~= "function" or not marks.on() then return {} end
    local list = marks.items
    if type(list) ~= "table" then list = marks.list end
    if type(list) == "function" then list = list() end
    if type(list) ~= "table" then return {} end
    local rows = {}
    for index = #list, 1, -1 do
        local mark = list[index]
        if type(mark) == "table" and #rows < 8 then
            local x, y, z = tonumber(mark.x), tonumber(mark.y), tonumber(mark.z) or 0
            if mark.kind == "area" and tonumber(mark.x1) ~= nil then
                x = math.floor((mark.x1 + mark.x2) / 2)
                y = math.floor((mark.y1 + mark.y2) / 2)
                z = tonumber(mark.z1) or z
            end
            if x ~= nil and y ~= nil then rows[#rows + 1] = { n = mark.n, x = math.floor(x), y = math.floor(y), z = math.floor(z) } end
        end
    end
    return rows
end

function Client.markTarget()
    if Client.markId == nil then return nil end
    for _, row in ipairs(Client.markRows()) do
        if row.n == Client.markId then return row end
    end
    return nil
end

function Client.target(square)
    local mark = Client.markTarget()
    if mark ~= nil then return { x = mark.x, y = mark.y, z = mark.z }, mark end
    return Client.position(square), nil
end

function Client.uidOf(shell)
    if shell == nil or type(shell.getModData) ~= "function" then return nil end
    local ok, data = pcall(function() return shell:getModData() end)
    if ok and type(data) == "table" and data.ProjectALifeOwned == true and type(data.ProjectALifeUID) == "string" then
        return data.ProjectALifeUID
    end
    return nil
end

function Client.select(playerNum, shell)
    local uid = Client.uidOf(shell)
    if uid == nil then
        Client.say(playerNum, ProjectALife.Text.ui("That is not an A-Life NPC"))
        return false
    end
    return Client.send(playerNum, "gmSelect", { uid = uid })
end

function Client.show(playerNum)
    if Client.selected == nil then return false end
    return Client.send(playerNum, "gmShow", { groupId = Client.selected.id })
end

function Client.deselect(playerNum)
    Client.selected = nil
    Client.clearMarkers()
    Client.changed()
    Client.say(playerNum, ProjectALife.Text.ui("Squad deselected"))
end

function Client.hours()
    return ProjectALife.GmData.orders.expiryHours[Client.expiry] or ProjectALife.GmData.orders.defaultHours
end

function Client.factionName(id)
    local console = ProjectALife.AdminConsole
    local rows = console ~= nil and console.factions ~= nil and console.factions.rows or {}
    for _, row in ipairs(rows) do
        if row.id == id then return tostring(row.name) end
    end
    return tostring(id)
end

function Client.centre(members)
    local sx, sy, n = 0, 0, 0
    for _, member in ipairs(members or {}) do
        sx, sy, n = sx + member.x, sy + member.y, n + 1
    end
    if n == 0 then return nil, nil end
    return math.floor(sx / n), math.floor(sy / n)
end

function Client.logged(playerNum, index)
    local Plan = ProjectALife.GmPlan
    Client.say(playerNum, ProjectALife.Text.ui("Logged {label}, nothing was executed", { label = Plan.label(index) }))
end

function Client.logRefused(playerNum, why)
    local Text = ProjectALife.Text
    if why == "full" then
        Client.say(playerNum, Text.ui("The plan is full, delete some entries"))
    else
        Client.say(playerNum, Text.ui("Could not log that"))
    end
end

function Client.logOrder(playerNum, kind, square)
    local Text = ProjectALife.Text
    local selected = Client.selected
    if selected == nil then
        Client.say(playerNum, Text.ui("Select a squad first"))
        return nil
    end
    local target, mark = Client.target(square)
    if target == nil then
        Client.say(playerNum, Text.ui("No tile to send them to"))
        return nil
    end
    local cx, cy = Client.centre(selected.members)
    local entry, index = ProjectALife.GmPlan.add({ type = "order", orderKind = kind, x = target.x, y = target.y, z = target.z,
        markId = mark and mark.n or nil, hours = Client.hours(), squadId = selected.id, squadShort = selected.short or Client.shortId(selected.id),
        squadName = selected.name or selected.faction, squadSize = selected.size or 0, squadFaction = selected.faction,
        squadX = cx, squadY = cy, note = "" })
    if entry == nil then
        Client.logRefused(playerNum, index)
        return nil
    end
    Client.logged(playerNum, index)
    return entry
end

function Client.cardinal(fromX, fromY, toX, toY)
    local dx, dy = toX - fromX, toY - fromY
    if math.abs(dx) >= math.abs(dy) then return dx >= 0 and "E" or "W" end
    return dy >= 0 and "S" or "N"
end

function Client.logSpawn(playerNum, target, mark, spec, factionName)
    local entry, index = ProjectALife.GmPlan.add({ type = "spawn", x = target.x, y = target.y, z = target.z,
        markId = mark and mark.n or nil, faction = spec.factionId, factionName = factionName, count = spec.count,
        role = spec.role, stance = spec.stance, behaviour = spec.behaviour, note = "" })
    if entry == nil then
        Client.logRefused(playerNum, index)
        return nil
    end
    Client.logged(playerNum, index)
    return entry
end

function Client.logPlace(playerNum, id, square, length)
    local target, mark = Client.target(square)
    if target == nil then
        Client.say(playerNum, ProjectALife.Text.ui("No tile to build on"))
        return nil
    end
    local dir = Client.dir
    if dir == "mark" then
        local facing = Client.faceMark()
        dir = facing ~= nil and Client.cardinal(target.x, target.y, facing.x, facing.y) or "N"
    end
    local who = Client.placeFaction or (Client.selected and Client.selected.faction) or ProjectALife.GmData.defaultFaction
    local entry, index = ProjectALife.GmPlan.add({ type = "place", preset = id, dir = dir, x = target.x, y = target.y, z = target.z,
        markId = mark and mark.n or nil, faction = who, factionName = Client.factionName(who), length = length, note = "" })
    if entry == nil then
        Client.logRefused(playerNum, index)
        return nil
    end
    Client.logged(playerNum, index)
    return entry
end

function Client.sendOrder(playerNum, entry)
    local kind = entry.orderKind
    if kind == "disband" then return Client.send(playerNum, "gmCancel", { groupId = entry.squadId }) end
    return Client.send(playerNum, "gmOrder", { groupId = entry.squadId, kind = kind, x = entry.x, y = entry.y, z = entry.z,
        hours = entry.hours })
end

function Client.sendPlace(playerNum, entry)
    return Client.send(playerNum, "gmPlace", { id = entry.preset, x = entry.x, y = entry.y, z = entry.z, dir = entry.dir,
        length = entry.length, factionId = entry.faction })
end

function Client.runEntry(playerNum, index)
    local Text = ProjectALife.Text
    if not Client.execOn() then
        Client.say(playerNum, Text.ui("Running is off. Turn on the row gmtools_execute to run entries"))
        return false, "execute_off"
    end
    local entry = ProjectALife.GmPlan.items[index]
    if entry == nil then return false, "missing" end
    local sent = false
    if entry.type == "spawn" then
        local window = ProjectALife.UI2GmSpawn
        sent = window ~= nil and window.runEntry(playerNum, entry) == true
    elseif entry.type == "order" then
        local known = false
        for _, kind in ipairs(ProjectALife.GmData.orders.kinds) do if kind == entry.orderKind then known = true end end
        if entry.orderKind == "disband" then known = true end
        if not known then
            Client.say(playerNum, Text.ui("{label} cannot be run yet, it stays a note", { label = ProjectALife.GmPlan.label(index) }))
            return false, "not_built"
        end
        sent = Client.sendOrder(playerNum, entry)
    elseif entry.type == "place" then
        sent = Client.sendPlace(playerNum, entry)
    end
    if sent then
        entry.runs = (entry.runs or 0) + 1
        Client.metrics.run = (Client.metrics.run or 0) + 1
        Client.say(playerNum, Text.ui("Running {label}", { label = ProjectALife.GmPlan.label(index) }))
    end
    return sent == true
end

function Client.runAll(playerNum)
    if not Client.execOn() then
        Client.say(playerNum, ProjectALife.Text.ui("Running is off. Turn on the row gmtools_execute to run entries"))
        return 0
    end
    local count = 0
    for index = 1, #ProjectALife.GmPlan.items do
        if Client.runEntry(playerNum, index) then count = count + 1 end
    end
    return count
end

function Client.cancel(playerNum, groupId)
    return Client.send(playerNum, "gmCancel", { groupId = groupId or (Client.selected and Client.selected.id) })
end

function Client.clearAll(playerNum)
    return Client.send(playerNum, "gmClear", {})
end

function Client.clearPlaces(playerNum)
    return Client.send(playerNum, "gmPlaceRemove", { all = true })
end

function Client.removePlace(playerNum, key)
    return Client.send(playerNum, "gmPlaceRemove", { key = key })
end

function Client.refresh(playerNum)
    return Client.send(playerNum, "gmList", {})
end

function Client.faceMark()
    for _, row in ipairs(Client.markRows()) do
        if row.n ~= Client.markId then return row end
    end
    return nil
end

function Client.clearMarkers()
    local list = Client.markers
    Client.markers = {}
    for index = 1, #list do
        local marker = list[index]
        if marker ~= nil and type(marker.remove) == "function" then pcall(marker.remove, marker) end
    end
end

function Client.mark(points)
    Client.clearMarkers()
    local markers = type(getWorldMarkers) == "function" and getWorldMarkers() or nil
    local cell = type(getCell) == "function" and getCell() or nil
    if markers == nil or cell == nil or type(markers.addGridSquareMarker) ~= "function" then return 0 end
    local shown = 0
    for _, point in ipairs(points) do
        local square = cell:getGridSquare(point.x, point.y, point.z)
        if square ~= nil then
            local made = nil
            local color = point.color
            pcall(function() made = markers:addGridSquareMarker(square, color[1], color[2], color[3], true, 0.6) end)
            if made ~= nil then
                if type(made.setScaleCircleTexture) == "function" then pcall(made.setScaleCircleTexture, made, true) end
                Client.markers[#Client.markers + 1] = made
                shown = shown + 1
            end
        end
    end
    return shown
end

function Client.drawn()
    local points = {}
    local selected = Client.selected
    if selected ~= nil then
        for _, member in ipairs(selected.members or {}) do
            points[#points + 1] = { x = member.x, y = member.y, z = member.z, color = { 0.36, 0.88, 0.93 } }
        end
        local order = selected.order
        if order ~= nil then points[#points + 1] = { x = order.x, y = order.y, z = order.z, color = { 1, 0.85, 0.33 } } end
    end
    Client.mark(points)
end

function Client.problem(reason)
    local Text = ProjectALife.Text
    if reason == "admin_required" then return Text.ui("Admin only") end
    if reason == "gm_off" then return Text.ui("GM tools are off") end
    if reason == "gm_execute_off" then return Text.ui("Running is off. Turn on the row gmtools_execute") end
    if reason == "gm_no_squad" then return Text.ui("That NPC has no squad") end
    if reason == "gm_group_gone" then return Text.ui("That squad is gone") end
    if reason == "gm_orders_full" then return Text.ui("Too many orders, cancel one first") end
    if reason == "gm_places_full" then return Text.ui("Too many placed emplacements, remove one first") end
    if reason == "gm_place_blocked" then return Text.ui("No room there, the ground is blocked") end
    if reason == "gm_target_invalid" then return Text.ui("That tile is not valid") end
    if reason == "gm_no_order" then return Text.ui("That squad has no order") end
    return Text.ui("Refused: {why}", { why = tostring(reason) })
end

function Client.kindLabel(kind)
    local Text = ProjectALife.Text
    if kind == "move" then return Text.ui("move") end
    if kind == "defend" then return Text.ui("defend") end
    if kind == "attack" then return Text.ui("attack") end
    if kind == "holdfire" then return Text.ui("hold fire") end
    if kind == "freefire" then return Text.ui("free fire") end
    if kind == "disband" then return Text.ui("disband") end
    return tostring(kind)
end

function Client.shortId(groupId)
    local text = string.gsub(tostring(groupId or ""), "[^%w]", "")
    if #text > 6 then text = string.sub(text, #text - 5) end
    return text
end

function Client.onSpawnResult(args)
    local Text = ProjectALife.Text
    local requestId = tostring(args.requestId or "")
    local entry = Client.pending[requestId]
    if entry == nil then return false end
    Client.pending[requestId] = nil
    if args.ok ~= true then return true end
    Client.metrics.spawned = Client.metrics.spawned + 1
    if type(args.groupId) == "string" then
        Client.selected = { id = args.groupId, faction = entry.factionId, name = entry.name, size = entry.count, members = {} }
        Client.say(entry.playerNum, Text.ui("Squad {id} spawned, {n} x {name}. Selected",
            { id = Client.shortId(args.groupId), n = entry.count, name = tostring(entry.name or entry.factionId) }))
        Client.changed()
        Client.show(entry.playerNum)
    end
    return true
end

function Client.receive(module, command, args)
    if module ~= "ProjectALife" or type(command) ~= "string" then return false end
    args = type(args) == "table" and args or {}
    local Text = ProjectALife.Text
    if command == "adminSpawnResult" then return Client.onSpawnResult(args) end
    if string.sub(command, 1, 2) ~= "gm" then return false end
    local key = command .. ":" .. tostring(args.seq)
    if args.seq ~= nil and Client.seen[key] then return true end
    if args.seq ~= nil then Client.seen = { [key] = true } end
    Client.metrics.received = Client.metrics.received + 1
    local playerNum = 0
    if command == "gmSelectResult" then
        if args.ok == true and type(args.group) == "table" then
            local group = args.group
            Client.selected = { id = group.id, faction = group.faction, name = group.name, size = group.size,
                short = group.short, active = group.active, members = group.members or {}, order = group.order }
            if args.select == true then
                Client.metrics.selected = Client.metrics.selected + 1
                Client.say(playerNum, Text.ui("Squad {id} selected, {n} x {name}",
                    { id = group.short, n = group.size, name = tostring(group.name) }))
            end
            Client.drawn()
        elseif args.select == true then
            Client.say(playerNum, Client.problem(args.reason))
        elseif args.reason == "gm_no_squad" then
            Client.selected = nil
            Client.clearMarkers()
        end
        Client.changed()
    elseif command == "gmOrderResult" then
        if args.ok == true and args.order ~= nil then
            Client.metrics.orders = Client.metrics.orders + 1
            Client.say(playerNum, Text.ui("Squad {id}: {kind} at {x},{y}",
                { id = args.order.short, kind = Client.kindLabel(args.order.kind), x = args.order.x, y = args.order.y }))
        elseif args.ok == true and args.all == true then
            Client.say(playerNum, Text.ui("All GM orders cleared"))
        elseif args.ok == true then
            Client.say(playerNum, Text.ui("Order cancelled"))
        else
            Client.metrics.refused = Client.metrics.refused + 1
            Client.say(playerNum, Client.problem(args.reason))
        end
        Client.refresh(playerNum)
        Client.show(playerNum)
    elseif command == "gmListResult" then
        Client.orders = args.orders or {}
        Client.places = args.places or {}
        Client.changed()
    elseif command == "gmPlaceResult" then
        if args.ok == true and args.place ~= nil then
            Client.metrics.places = Client.metrics.places + 1
            Client.say(playerNum, Text.ui("Placing {what}, {n} props", { what = tostring(args.place.label), n = args.place.pending + args.place.props }))
        elseif args.ok == true then
            Client.say(playerNum, Text.ui("Emplacements removed"))
        else
            Client.say(playerNum, Client.problem(args.reason))
        end
        Client.refresh(playerNum)
    end
    return true
end

function Client.tick()
    if not Client.on() then return end
    local status = ProjectALife.UI2GmStatus
    local open = status ~= nil and status.window ~= nil
    if Client.selected == nil and not open then return end
    local now = Client.nowMs()
    if now < Client.nextRefreshMs then return end
    Client.nextRefreshMs = now + ProjectALife.GmData.timing.refreshMs
    if open then Client.refresh(0) end
    if Client.selected ~= nil then Client.show(0) end
end

function Client.register()
    if Client.registered or type(Events) ~= "table" then return false end
    Client.registered = true
    if Events.OnServerCommand ~= nil and type(Events.OnServerCommand.Add) == "function" then
        Events.OnServerCommand.Add(Client.receive)
    end
    if Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
        if ProjectALife.Handlers ~= nil then
            ProjectALife.Handlers.add("OnTick", "ALifeGmClient", Client.tick, { every = 30 })
        else
            Events.OnTick.Add(Client.tick)
        end
    end
    local previous = ProjectALife.DebugClientReceive
    if type(previous) == "function" and ProjectALife.GmWrapped ~= true then
        ProjectALife.GmWrapped = true
        ProjectALife.DebugClientReceive = function(module, command, args)
            if command == "adminSpawnResult" then Client.receive(module, command, args) end
            return previous(module, command, args)
        end
    end
    return true
end

Client.register()

return Client
