require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Admin/ALifeGmData"
require "ProjectALife/Admin/ALifeGmClient"
require "ProjectALife/Admin/ALifeGmPlan"
require "ProjectALife/Admin/ALifeGmOverlay"
require "ProjectALife/UI2/ALifeUI2GmSpawn"
require "ProjectALife/UI2/ALifeUI2GmStatus"

ProjectALife = ProjectALife or {}

if ProjectALife.GmMenu ~= nil then return ProjectALife.GmMenu end

local Menu = { metrics = { built = 0, rows = 0 } }
ProjectALife.GmMenu = Menu

function Menu.group(menu, label)
    local option = menu:addOption(label)
    local submenu = menu:getNew(menu)
    menu:addSubMenu(option, submenu)
    return submenu
end

function Menu.openSpawn(playerNum, square)
    return ProjectALife.UI2GmSpawn.open(playerNum, square, "spawn")
end

function Menu.pickFaction(playerNum, square)
    return ProjectALife.UI2GmSpawn.open(playerNum, square, "faction")
end

function Menu.openStatus(playerNum)
    return ProjectALife.UI2GmStatus.open(playerNum)
end

function Menu.select(playerNum, shell)
    return ProjectALife.GmClient.select(playerNum, shell)
end

function Menu.deselect(playerNum)
    return ProjectALife.GmClient.deselect(playerNum)
end

function Menu.order(playerNum, kind, square)
    return ProjectALife.GmClient.logOrder(playerNum, kind, square)
end

function Menu.clearAll(playerNum)
    return ProjectALife.GmClient.clearAll(playerNum)
end

function Menu.setExpiry(playerNum, index)
    ProjectALife.GmClient.expiry = index
end

function Menu.setMark(playerNum, id)
    ProjectALife.GmClient.markId = id
end

function Menu.setDir(playerNum, dir)
    ProjectALife.GmClient.dir = dir
end

function Menu.place(playerNum, id, square, length)
    return ProjectALife.GmClient.logPlace(playerNum, id, square, length)
end

function Menu.placeLabel(id)
    local Text = ProjectALife.Text
    if id == "mg_nest" then return Text.ui("Machine gun nest") end
    if id == "sniper_nest" then return Text.ui("Sniper nest") end
    if id == "barricade" then return Text.ui("Barricade line") end
    if id == "checkpoint" then return Text.ui("Checkpoint") end
    return tostring(id)
end

function Menu.dirLabel(dir)
    local Text = ProjectALife.Text
    if dir == "N" then return Text.ui("Facing north") end
    if dir == "E" then return Text.ui("Facing east") end
    if dir == "S" then return Text.ui("Facing south") end
    if dir == "W" then return Text.ui("Facing west") end
    return Text.ui("Facing the other mark")
end

function Menu.expiryLabel(hours)
    local Text = ProjectALife.Text
    if hours == 0 then return Text.ui("Until cancelled") end
    return Text.ui("{n} h", { n = hours })
end

function Menu.addSquad(gm, ctx)
    local Text, client = ProjectALife.Text, ProjectALife.GmClient
    local playerNum, square = ctx.playerNum, ctx.square
    local selected = client.selected
    gm:addOption(Text.ui("GM: show selected squad ({n})", { n = selected.size or 0 }), playerNum, Menu.openStatus)
    gm:addOption(Text.ui("GM: deselect"), playerNum, Menu.deselect)
    gm:addOption(Text.ui("Squad: move here"), playerNum, Menu.order, "move", square)
    gm:addOption(Text.ui("Squad: defend this place"), playerNum, Menu.order, "defend", square)
    gm:addOption(Text.ui("Squad: attack this place"), playerNum, Menu.order, "attack", square)
    gm:addOption(Text.ui("Squad: hold fire"), playerNum, Menu.order, "holdfire", square)
    gm:addOption(Text.ui("Squad: free fire"), playerNum, Menu.order, "freefire", square)
    gm:addOption(Text.ui("Squad: disband orders"), playerNum, Menu.order, "disband", square)
    local lasts = Menu.group(gm, Text.ui("Orders last"))
    for index, hours in ipairs(ProjectALife.GmData.orders.expiryHours) do
        local row = lasts:addOption(Menu.expiryLabel(hours), playerNum, Menu.setExpiry, index)
        row.checkMark = client.expiry == index
    end
end

function Menu.addTarget(gm, ctx)
    local Text, client = ProjectALife.Text, ProjectALife.GmClient
    local marks = client.markRows()
    if #marks == 0 then return nil end
    local target = Menu.group(gm, Text.ui("Target for orders"))
    local tile = target:addOption(Text.ui("The clicked tile"), ctx.playerNum, Menu.setMark, nil)
    tile.checkMark = client.markId == nil
    for _, mark in ipairs(marks) do
        local row = target:addOption(Text.ui("Mark M{n} at {x},{y}", { n = mark.n, x = mark.x, y = mark.y }),
            ctx.playerNum, Menu.setMark, mark.n)
        row.checkMark = client.markId == mark.n
    end
    return target
end

function Menu.addPlace(gm, ctx)
    local Text, client, data = ProjectALife.Text, ProjectALife.GmClient, ProjectALife.GmData
    local playerNum, square = ctx.playerNum, ctx.square
    local place = Menu.group(gm, Text.ui("Place"))
    for _, id in ipairs(data.placeOrder) do
        local def = data.places[id]
        if def.lengths ~= nil then
            local line = Menu.group(place, Menu.placeLabel(id))
            for _, length in ipairs(def.lengths) do
                line:addOption(Text.ui("{n} tiles long", { n = length }), playerNum, Menu.place, id, square, length)
            end
        else
            place:addOption(Menu.placeLabel(id), playerNum, Menu.place, id, square, nil)
        end
    end
    local facing = Menu.group(place, Text.ui("Direction"))
    for _, dir in ipairs(data.dirOrder) do
        local row = facing:addOption(Menu.dirLabel(dir), playerNum, Menu.setDir, dir)
        row.checkMark = client.dir == dir
    end
    if #client.markRows() > 1 then
        local row = facing:addOption(Menu.dirLabel("mark"), playerNum, Menu.setDir, "mark")
        row.checkMark = client.dir == "mark"
    end
    local who = client.placeFaction or (client.selected and client.selected.faction) or data.defaultFaction
    place:addOption(Text.ui("Crew faction: {name}", { name = tostring(who) }), playerNum, Menu.pickFaction, square)
    return place
end

function Menu.add(ctx)
    local client = ProjectALife.GmClient
    if type(ctx) ~= "table" or ctx.tools ~= true or ctx.menu == nil or not client.on() then return 0 end
    local Text = ProjectALife.Text
    local playerNum, square = ctx.playerNum, ctx.square
    local gm = Menu.group(ctx.menu, Text.ui("GM"))
    Menu.metrics.built = Menu.metrics.built + 1
    gm:addOption(Text.ui("Spawn NPCs here..."), playerNum, Menu.openSpawn, square)
    if ctx.shell ~= nil and client.uidOf(ctx.shell) ~= nil then
        gm:addOption(Text.ui("GM: select this squad"), playerNum, Menu.select, ctx.shell)
    end
    if client.selected ~= nil then Menu.addSquad(gm, ctx) end
    Menu.addTarget(gm, ctx)
    gm:addOption(Text.ui("GM: plan ({n})", { n = #ProjectALife.GmPlan.items }), playerNum, Menu.openStatus)
    if client.execOn() then
        gm:addOption(Text.ui("GM: clear all orders"), playerNum, Menu.clearAll)
    end
    if client.placeOn() then Menu.addPlace(gm, ctx) end
    Menu.metrics.rows = Menu.metrics.rows + #(gm.options or {})
    return 1
end

return Menu
