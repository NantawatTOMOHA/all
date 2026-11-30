require "ProjectALife/Core/ALifeText"
require "ProjectALife/Companions/ALifeCompanionRules"
require "ProjectALife/Companions/ALifeHireGate"

ProjectALife = ProjectALife or {}

local Client = {
    rows = {},
    target = "all",
    point = nil,
    requestedAtMs = 0,
    rosterGapMs = 10000,
    reachTiles = 4,
    bodyPointTiles = 1.1,
    wrapped = false,
    metrics = { sent = 0, results = 0, refused = 0, wheel = 0 },
}
ProjectALife.CompanionClient = Client

Client.LABELS = {
    follow = "Follow me", follow_close = "Stay close", follow_loose = "Keep your distance", hold = "Hold here",
    hold_there = "Hold there", wait = "Wait here", come = "Come here", go_to = "Go there", regroup = "Regroup",
    cover_me = "Cover me", watch_there = "Watch there", take_cover = "Take cover", retreat = "Fall back",
    melee_only = "Melee only", guns_needed = "Guns when needed", guns_free = "Use guns", guns_people = "Guns on people",
    guns_infected = "Guns on infected", hold_fire = "Hold fire", fire_free = "Fire at will", attack_target = "Attack that",
    stealth_on = "Stay quiet", stealth_off = "Move normally", pickup_on = "Pick up items", pickup_use = "Pick up and use",
    pickup_off = "Leave items", light_on = "Light on", light_off = "Light off", eat_now = "Eat something",
    heal_self = "Patch yourself up", heal_me = "Patch me up", stack_door = "Stack on that door",
    stack_clear = "Stack and clear", clear_building = "Clear that building", breach = "Breach that door",
    dismiss = "Part ways", balanced = "Balanced", careful = "Careful", aggressive = "Aggressive", quiet = "Quiet",
    ride_in = "Get in the car", ride_out = "Get out",
}

Client.WHEEL = {
    { id = "follow" }, { id = "hold" }, { id = "hold_there" }, { id = "come" },
    { menu = "weapons", label = "Weapons", icon = "group_weapons", items = { "guns_needed", "melee_only", "guns_free", "guns_people", "guns_infected", "hold_fire", "fire_free" } },
    { menu = "tactics", label = "Tactics", icon = "group_tactics", items = { "cover_me", "watch_there", "attack_target", "take_cover", "retreat",
        "follow_close", "follow_loose", "regroup", "wait", "go_to", "stealth_on", "stealth_off" } },
    { menu = "items", label = "Items", icon = "group_items", items = { "pickup_on", "pickup_use", "pickup_off", "eat_now", "heal_self", "heal_me", "light_on", "light_off" } },
    { menu = "cqb", label = "Rooms", icon = "group_cqb", items = { "stack_door", "stack_clear", "clear_building", "breach" } },
    { menu = "style", label = "Style", icon = "group_style", presets = { "balanced", "careful", "aggressive", "quiet" }, items = { "dismiss" } },
}

function Client.text(value)
    local text = ProjectALife.Text
    if text ~= nil and type(text.ui) == "function" then
        local ok, out = pcall(text.ui, value)
        if ok and type(out) == "string" then return out end
    end
    return tostring(value)
end

function Client.label(id)
    return Client.text(Client.LABELS[id] or id)
end

Client.ICON_DIR = "media/textures/ProjectALife/Orders/"
Client.icons = {}

function Client.iconFor(id)
    if type(id) ~= "string" or type(getTexture) ~= "function" then return nil end
    local cached = Client.icons[id]
    if cached == nil then
        local ok, texture = pcall(getTexture, Client.ICON_DIR .. id .. ".png")
        cached = ok and texture or false
        Client.icons[id] = cached
    end
    return cached or nil
end

function Client.player()
    if type(getSpecificPlayer) ~= "function" then return nil end
    return getSpecificPlayer(0)
end

function Client.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

Client.COMMANDS = {
    { command = "companionSpawn" }, { command = "companionRecruit" }, { command = "companionDismiss" },
    { command = "companionOrder" }, { command = "companionPreset" }, { command = "companionTeach" },
    { command = "companionRoster" }, { command = "companionSheet" },
}

function Client.known(command)
    for _, row in ipairs(Client.COMMANDS) do
        if row.command == command then return true end
    end
    return false
end

function Client.send(command, args)
    local player = Client.player()
    if player == nil or not Client.known(command) then return false end
    Client.metrics.sent = Client.metrics.sent + 1
    local multiplayer = type(isClient) == "function" and isClient()
    if not multiplayer then
        local server = ProjectALife.Companions
        if server ~= nil and type(server.onClientCommand) == "function" then
            server.onClientCommand("ProjectALife", command, player, args or {})
            return true
        end
    end
    if type(sendClientCommand) ~= "function" then return false end
    sendClientCommand(player, "ProjectALife", command, args or {})
    return true
end

function Client.request(force)
    local now = Client.nowMs()
    if force ~= true and now - Client.requestedAtMs < Client.rosterGapMs then return false end
    Client.requestedAtMs = now
    return Client.send("companionRoster", {})
end

function Client.note(text, good)
    local player = Client.player()
    if player == nil then return end
    local tone = "warn"
    if good then tone = "good" end
    if ProjectALife.Notice ~= nil and ProjectALife.Notice.line("crew", text, tone) then return end
    pcall(function()
        if good then player:setHaloNote(text, 140, 220, 160, 180)
        else player:setHaloNote(text, 235, 150, 90, 220) end
    end)
end

function Client.receive(command, payload)
    payload = type(payload) == "table" and payload or {}
    if command == "companionRoster" then
        Client.rows = type(payload.rows) == "table" and payload.rows or {}
        local known = Client.target == "all"
        for _, row in ipairs(Client.rows) do if row.uid == Client.target then known = true end end
        if not known then Client.target = "all" end
        return true
    end
    if command == "companionResult" then
        Client.metrics.results = Client.metrics.results + 1
        if payload.ok ~= true then
            Client.metrics.refused = Client.metrics.refused + 1
            if payload.reason == "low_rep" then Client.note(Client.text("Needs more reputation"), false)
            else Client.note(Client.text("Companion: ") .. tostring(payload.reason or "refused"), false) end
        elseif payload.action == "order" then
            Client.note(Client.label(payload.order), true)
        elseif payload.action == "recruit" or payload.action == "dismiss" then
            if payload.action == "recruit" and Client.fixOn("companionfix_talk") then Client.note(Client.text("Companion joined"), true) end
            Client.request(true)
        end
        return true
    end
    if command == "companionRemark" then
        Client.lastRemark = payload
        Client.note(Client.nameOf(payload.uid) .. ": " .. tostring(payload.kind), true)
        return true
    end
    if command == "companionDied" then
        Client.note(tostring(payload.name or Client.nameOf(payload.uid)) .. Client.text(" is dead"), false)
        Client.request(true)
        return true
    end
    if command == "companionCallout" then
        Client.note(Client.nameOf(payload.uid) .. ": " .. tostring(payload.text or payload.kind), true)
        return true
    end
    if command == "companionTalk" then
        Client.note(Client.nameOf(payload.uid) .. Client.text(" wants to talk"), true)
        return true
    end
    if command == "companionSheet" then
        if type(Client.sheetReceive) == "function" then Client.sheetReceive(payload) end
        return true
    end
    return false
end

function Client.onServerCommand(module, command, args)
    if module ~= "ProjectALife" or type(command) ~= "string" or string.sub(command, 1, 9) ~= "companion" then return end
    Client.receive(command, args)
end

function Client.nameOf(uid)
    for _, row in ipairs(Client.rows) do
        if row.uid == uid then return tostring(row.name or uid) end
    end
    return tostring(uid or "?")
end

function Client.hasCompanions()
    return #Client.rows > 0
end

function Client.mousePoint(player)
    local point = nil
    pcall(function()
        local z = player:getZ()
        local wx, wy = ISCoordConversion.ToWorld(getMouseXScaled(), getMouseYScaled(), z)
        point = { x = math.floor(wx) + 0.5, y = math.floor(wy) + 0.5, z = math.floor(z) }
    end)
    return point
end

function Client.order(orderId)
    local args = { order = orderId, uid = Client.target }
    local row = ProjectALife.CompanionRules.ORDERS[orderId]
    if row ~= nil and row.point == true then
        local point = Client.point
        if point == nil then
            Client.note(Client.text("Point at a spot first"), false)
            return false
        end
        args.x, args.y, args.z = point.x, point.y, point.z
    end
    return Client.send("companionOrder", args)
end

function Client.preset(presetId)
    return Client.send("companionPreset", { preset = presetId, uid = Client.target })
end

function Client.pick(uid)
    Client.target = uid or "all"
    Client.fillWheel(Client.wheelOwner)
end

function Client.menu()
    if Client.sink ~= nil then return Client.sink end
    return getPlayerRadialMenu(0)
end

function Client.show(menu, owner)
    if type(owner) == "table" and type(owner.display) == "function" then owner:display() end
end

function Client.rideRow()
    local x = ProjectALife.Experiments
    return x ~= nil and type(x.enabled) == "function" and x.enabled("companion_autoboard") == true
end

function Client.rideSlice()
    if not Client.rideRow() then return nil end
    local player = Client.player()
    if player == nil or type(player.getVehicle) ~= "function" then return nil end
    local car = player:getVehicle()
    if car == nil then return nil end
    for _, row in ipairs(Client.rows) do
        if row.riding == true and (Client.target == "all" or Client.target == row.uid) then return "ride_out" end
    end
    return "ride_in"
end

function Client.fillWheel(owner)
    local menu = Client.menu()
    if menu == nil then return false end
    Client.wheelOwner = owner
    menu:clear()
    for _, slot in ipairs(Client.WHEEL) do
        if slot.id ~= nil then
            menu:addSlice(Client.label(slot.id), Client.iconFor(slot.id), Client.order, slot.id)
        else
            menu:addSlice(Client.text(slot.label), Client.iconFor(slot.icon), Client.fillSub, slot.menu)
        end
    end
    local rideId = Client.rideSlice()
    if rideId ~= nil then menu:addSlice(Client.label(rideId), Client.iconFor(rideId), Client.order, rideId) end
    if #Client.rows > 1 then menu:addSlice(Client.text("Who: ") .. Client.targetLabel(), Client.iconFor("who"), Client.fillWho) end
    if type(Client.addSheetSlice) == "function" then Client.addSheetSlice(menu) end
    menu:addSlice(Client.text("Emotes"), Client.iconFor("emotes"), Client.openEmotes)
    Client.show(menu, owner)
    Client.metrics.wheel = Client.metrics.wheel + 1
    return true
end

function Client.targetLabel()
    if Client.target == "all" then return Client.text("Everyone") end
    return Client.nameOf(Client.target)
end

function Client.fillSub(menuId)
    local menu = Client.menu()
    local slot = nil
    for _, row in ipairs(Client.WHEEL) do if row.menu == menuId then slot = row end end
    if menu == nil or slot == nil then return end
    menu:clear()
    for _, presetId in ipairs(slot.presets or {}) do menu:addSlice(Client.label(presetId), Client.iconFor(presetId), Client.preset, presetId) end
    for _, id in ipairs(slot.items or {}) do menu:addSlice(Client.label(id), Client.iconFor(id), Client.order, id) end
    menu:addSlice(Client.text("Back"), Client.iconFor("back"), Client.fillWheel, Client.wheelOwner)
    Client.show(menu, Client.wheelOwner)
end

function Client.fillWho()
    local menu = Client.menu()
    if menu == nil then return end
    menu:clear()
    menu:addSlice(Client.text("Everyone"), Client.iconFor("who"), Client.pick, "all")
    for _, row in ipairs(Client.rows) do menu:addSlice(tostring(row.name or row.uid), Client.iconFor("who"), Client.pick, row.uid) end
    if type(Client.addSheetSlice) == "function" then Client.addSheetSlice(menu) end
    menu:addSlice(Client.text("Back"), Client.iconFor("back"), Client.fillWheel, Client.wheelOwner)
    Client.show(menu, Client.wheelOwner)
end

function Client.openEmotes()
    local wheel = ProjectALife.OrderWheel
    if wheel ~= nil and wheel.active() then wheel.close(true, false) end
    Client.sink = nil
    local player = Client.player()
    if player == nil or type(ISEmoteRadialMenu) ~= "table" or type(ISEmoteRadialMenu.new) ~= "function" or type(Client.vanillaFill) ~= "function" then return false end
    local emotes = ISEmoteRadialMenu:new(player)
    emotes.alifeEmotes = true
    Client.vanillaFill(emotes)
    Client.metrics.emotes = (Client.metrics.emotes or 0) + 1
    return true
end

function Client.wrapWheel()
    if Client.wrapped or type(ISEmoteRadialMenu) ~= "table" or type(ISEmoteRadialMenu.fillMenu) ~= "function" then return false end
    Client.vanillaFill = ISEmoteRadialMenu.fillMenu
    ISEmoteRadialMenu.fillMenu = function(self, submenu)
        if submenu == nil and self ~= nil and self.alifeEmotes ~= true and Client.hasCompanions() then
            local player = Client.player()
            Client.point = player ~= nil and Client.mousePoint(player) or nil
            local wheel = ProjectALife.OrderWheel
            if wheel ~= nil and wheel.usable(self) and wheel.open(self) then return end
            local ok = pcall(Client.fillWheel, self)
            if ok then return end
        end
        return Client.vanillaFill(self, submenu)
    end
    Client.wrapped = true
    return true
end

function Client.uidOf(body)
    if body == nil or type(body.getModData) ~= "function" then return nil, nil end
    local ok, data = pcall(body.getModData, body)
    if not ok or type(data) ~= "table" or type(data.ProjectALifeUID) ~= "string" then return nil, nil end
    return data.ProjectALifeUID, data.ProjectALifeProfileId
end

function Client.bodyNear(square)
    if square == nil or type(getCell) ~= "function" then return nil end
    local cell = getCell()
    local best, bestDistance = nil, 3
    local x, y, z = square:getX(), square:getY(), square:getZ()
    for dx = -1, 1 do
        for dy = -1, 1 do
            local around = cell:getGridSquare(x + dx, y + dy, z)
            local bodies = around ~= nil and around:getMovingObjects() or nil
            for index = 0, (bodies ~= nil and bodies:size() or 0) - 1 do
                local body = bodies:get(index)
                local uid = Client.uidOf(body)
                if uid ~= nil and not body:isDead() then
                    local distance = math.sqrt((body:getX() - x - 0.5) ^ 2 + (body:getY() - y - 0.5) ^ 2)
                    if distance < bestDistance then best, bestDistance = body, distance end
                end
            end
        end
    end
    return best, best ~= nil and bestDistance or nil
end

function Client.fixOn(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function" and experiments.enabled(name) == true
end

function Client.pointFree(bodyDistance)
    return Client.fixOn("companionfix_stack") and (bodyDistance == nil or bodyDistance > Client.bodyPointTiles)
end

function Client.clickedSquare(worldobjects)
    for _, object in ipairs(type(worldobjects) == "table" and worldobjects or {}) do
        if object ~= nil and type(object.getSquare) == "function" then
            local square = object:getSquare()
            if square ~= nil then return square end
        end
    end
    return nil
end

function Client.ours(uid)
    for _, row in ipairs(Client.rows) do if row.uid == uid then return true end end
    return false
end

function Client.canSpawn(player)
    if type(isClient) ~= "function" or not isClient() then return true end
    local ok, level = pcall(function() return player:getAccessLevel() end)
    return ok and string.lower(tostring(level or "")) == "admin"
end

function Client.spawnArianne()
    return Client.send("companionSpawn", { profile = ProjectALife.CompanionRules.ARIANNE.id })
end

function Client.pointOf(square, player)
    if square == nil then return nil end
    return { x = square:getX() + 0.5, y = square:getY() + 0.5, z = square:getZ() }
end

function Client.menuOrder(row)
    Client.point = row.point
    local was = Client.target
    Client.target = row.uid or "all"
    local sent = Client.order(row.id)
    Client.target = was
    return sent
end

function Client.menuPreset(row)
    local was = Client.target
    Client.target = row.uid or "all"
    local sent = Client.preset(row.id)
    Client.target = was
    return sent
end

function Client.submenu(context, parent, title, icon)
    local option = parent:addOption(Client.text(title), nil, nil)
    option.iconTexture = Client.iconFor(icon)
    local sub = nil
    if type(ISContextMenu) == "table" and type(ISContextMenu.getNew) == "function" and type(parent.addSubMenu) == "function" then
        sub = ISContextMenu:getNew(context)
        parent:addSubMenu(option, sub)
    end
    return sub, option
end

function Client.slot(context, worldobjects)
    local builder = ProjectALife.MenuBuilder
    if builder ~= nil and type(builder.slot) == "function" and type(builder.rank) == "function" and type(builder.RANK) == "table" then return builder.slot(context, worldobjects), builder end
    return context, nil
end

function Client.addOrderMenu(context, uid, point, worldobjects, pointFree)
    local rules = ProjectALife.CompanionRules
    local target, builder = Client.slot(context, worldobjects)
    local top, topOption = Client.submenu(target, target, "Companion orders")
    if top == nil then return false end
    if builder ~= nil then builder.rank(target, topOption, builder.RANK.orders) end
    local onBody = uid ~= nil and pointFree ~= true
    local function addOrder(menu, id)
        local row = rules.ORDERS[id]
        if row == nil or id == "dismiss" then return end
        if row.point == true and (point == nil or onBody) then return end
        local who = uid
        if row.point == true and pointFree == true then who = nil end
        local option = menu:addOption(Client.label(id), { id = id, uid = who, point = point }, Client.menuOrder)
        if option ~= nil then option.iconTexture = Client.iconFor(id) end
    end
    for _, slot in ipairs(Client.WHEEL) do
        if slot.id ~= nil then
            addOrder(top, slot.id)
        else
            local sub = Client.submenu(context, top, slot.label, slot.icon)
            if sub ~= nil then
                for _, presetId in ipairs(slot.presets or {}) do
                    local option = sub:addOption(Client.label(presetId), { id = presetId, uid = uid }, Client.menuPreset)
                    if option ~= nil then option.iconTexture = Client.iconFor(presetId) end
                end
                for _, id in ipairs(slot.items or {}) do addOrder(sub, id) end
            end
        end
    end
    if Client.rideRow() then
        addOrder(top, "ride_in")
        addOrder(top, "ride_out")
    end
    return true
end

function Client.rowsAllowed(player)
    local lab = ProjectALife.Experiments
    if lab == nil or type(lab.enabled) ~= "function" or lab.enabled("menu_companion_rows_gated") ~= true then return true end
    local prefs = ProjectALife.MenuPrefs
    return prefs ~= nil and type(prefs.allowed) == "function" and prefs.allowed(player) == true
end

function Client.addSpawnRow(menu, player)
    -- menu group: dev, Diagnostics only
    local prefs = ProjectALife.MenuPrefs
    if prefs ~= nil and type(prefs.menuDevRows) == "function" and not prefs.menuDevRows(player) then return nil end
    if player == nil or not Client.canSpawn(player) or not Client.rowsAllowed(player) then return nil end
    return menu:addOption(Client.text("Spawn companion: Arianne"), nil, Client.spawnArianne)
end

function Client.addOptions(playerNum, context, worldobjects)
    local player = getSpecificPlayer(playerNum)
    if player == nil then return end
    local target, builder = Client.slot(context, worldobjects)
    local square = Client.clickedSquare(worldobjects)
    local prefs = ProjectALife.MenuPrefs
    local plain = prefs ~= nil and type(prefs.zombieClick) == "function" and prefs.zombieClick(worldobjects, square)
    if plain ~= true and (builder == nil or target == context) then Client.addSpawnRow(context, player) end
    local body, bodyDistance = Client.bodyNear(square)
    local clicked = nil
    if body ~= nil then
        local uid, profileId = Client.uidOf(body)
        local near = math.abs(body:getZ() - player:getZ()) <= 0.5
            and (body:getX() - player:getX()) ^ 2 + (body:getY() - player:getY()) ^ 2 <= Client.reachTiles ^ 2
        if near and Client.ours(uid) then
            local option = target:addOption(Client.text("Companion: part ways"), uid, Client.dismiss)
            if builder ~= nil then builder.rank(target, option, builder.RANK.companion) end
            clicked = uid
        elseif near and ProjectALife.CompanionRules.defaultsFor(profileId) ~= nil then
            local gate = ProjectALife.HireGate
            local allowed, _, need = true, 0, 0
            if gate ~= nil then allowed, _, need = gate.check(player, profileId) end
            local option
            if allowed then
                option = target:addOption(Client.text("Companion: come with me"), uid, Client.recruit)
            else
                option = target:addOption(Client.text("Companion: come with me") .. " [" .. gate.tag(need) .. "]", uid, Client.lockedHire)
                local rules = ProjectALife.MenuRules
                if rules ~= nil and type(rules.hint) == "function" then rules.hint(option, Client.text("Needs more reputation") .. " (" .. gate.tag(need) .. ")") else option.notAvailable = true end
            end
            if builder ~= nil then builder.rank(target, option, builder.RANK.companion) end
        elseif Client.ours(uid) then
            clicked = uid
        end
    end
    if clicked ~= nil and type(Client.addSheetOption) == "function" then Client.addSheetOption(target, builder, clicked) end
    if Client.hasCompanions() then
        Client.addOrderMenu(context, clicked, Client.pointOf(square, player), worldobjects, Client.pointFree(bodyDistance))
    end
end

function Client.lockedHire()
    Client.note(Client.text("Needs more reputation"), false)
end

function Client.recruit(uid)
    return Client.send("companionRecruit", { uid = uid })
end

function Client.dismiss(uid)
    return Client.send("companionDismiss", { uid = uid })
end

function Client.fill(playerNum, context, worldobjects, test)
    if test or type(context) ~= "table" or type(context.addOption) ~= "function" then return end
    Client.request(false)
    -- menu group: functional, on by default
    local prefs = ProjectALife.MenuPrefs
    if prefs ~= nil and type(prefs.menuRows) == "function" and not prefs.menuRows() then return end
    if ProjectALife.UiSwitch ~= nil and not ProjectALife.UiSwitch.on("uiCompanionRows") then return end
    local ok = pcall(Client.addOptions, playerNum, context, worldobjects)
    if not ok then Client.metrics.faults = (Client.metrics.faults or 0) + 1 end
end

function Client.onGameStart()
    Client.wrapWheel()
    Client.request(true)
end

function Client.everyTen()
    Client.request(false)
end

if type(Events) == "table" then
    if Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(Client.onServerCommand) end
    if Events.OnFillWorldObjectContextMenu ~= nil then Events.OnFillWorldObjectContextMenu.Add(Client.fill) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Client.onGameStart) end
    if Events.EveryTenMinutes ~= nil then Events.EveryTenMinutes.Add(Client.everyTen) end
end

return Client
