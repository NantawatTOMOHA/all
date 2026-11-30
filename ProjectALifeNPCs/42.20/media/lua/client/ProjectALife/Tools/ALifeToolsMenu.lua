require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Tools/ALifeMarks"
require "ProjectALife/Tools/ALifeMarksOverlay"
require "ProjectALife/Tools/ALifeMarksWindow"

ProjectALife = ProjectALife or {}

if ProjectALife.ToolsMenu ~= nil then return ProjectALife.ToolsMenu end

local Tools = {}
ProjectALife.ToolsMenu = Tools

function Tools.say(playerNum, text)
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum or 0) or nil
    if player == nil then return end
    local notice = ProjectALife.Notice
    if notice ~= nil and type(notice.line) == "function" and notice.line("system", text, "info") then return end
    if type(player.Say) == "function" then player:Say(text) end
end

function Tools.square(playerNum, square)
    if square ~= nil then return square end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerNum or 0) or nil
    if player ~= nil and type(player.getCurrentSquare) == "function" then return player:getCurrentSquare() end
    return nil
end

function Tools.group(menu, label)
    local option = menu:addOption(label)
    local submenu = menu:getNew(menu)
    menu:addSubMenu(option, submenu)
    return submenu
end

function Tools.markPoint(playerNum, square, quiet)
    local Text = ProjectALife.Text
    local info = ProjectALife.Marks.describe(Tools.square(playerNum, square))
    if info == nil then
        Tools.say(playerNum, Text.ui("No square to mark"))
        return nil
    end
    local mark = ProjectALife.Marks.addPoint(info)
    if mark == nil then
        Tools.say(playerNum, Text.ui("Too many marks, export and clear some"))
        return nil
    end
    if quiet ~= true then
        Tools.say(playerNum, Text.ui("Marked M{n} at {x},{y},{z}", { n = mark.n, x = mark.x, y = mark.y, z = mark.z }))
    end
    return mark
end

function Tools.copyCoords(playerNum, square)
    local Text = ProjectALife.Text
    local mark = Tools.markPoint(playerNum, square, true)
    if mark == nil then return nil end
    local ok = ProjectALife.Marks.copyCoords(mark)
    if ok then
        Tools.say(playerNum, Text.ui("Copied M{n}: {text}", { n = mark.n, text = ProjectALife.Marks.coordText(mark) }))
    else
        Tools.say(playerNum, Text.ui("Marked M{n}, but the clipboard is not available here", { n = mark.n }))
    end
    return mark
end

function Tools.markCornerA(playerNum, square)
    local Text = ProjectALife.Text
    local info = ProjectALife.Marks.describe(Tools.square(playerNum, square))
    if info == nil then
        Tools.say(playerNum, Text.ui("No square to mark"))
        return nil
    end
    ProjectALife.Marks.cornerA(info)
    Tools.say(playerNum, Text.ui("Corner A at {x},{y},{z}, now pick corner B", { x = info.x, y = info.y, z = info.z }))
    return info
end

function Tools.markCornerB(playerNum, square)
    local Text = ProjectALife.Text
    local info = ProjectALife.Marks.describe(Tools.square(playerNum, square))
    if info == nil then
        Tools.say(playerNum, Text.ui("No square to mark"))
        return nil
    end
    local mark, why = ProjectALife.Marks.cornerB(info)
    if mark == nil then
        if why == "full" then
            Tools.say(playerNum, Text.ui("Too many marks, export and clear some"))
        else
            Tools.say(playerNum, Text.ui("Pick corner A first"))
        end
        return nil
    end
    local w, h = ProjectALife.Marks.areaSize(mark)
    Tools.say(playerNum, Text.ui("Marked M{n}, area {w}x{h}", { n = mark.n, w = w, h = h }))
    return mark
end

function Tools.openList(playerNum)
    return ProjectALife.MarksWindow.open(playerNum)
end

function Tools.lastArea()
    local list = ProjectALife.Marks.items
    for index = #list, 1, -1 do
        if list[index].kind == "area" then return list[index] end
    end
    return nil
end

function Tools.openBuilder(playerNum, square)
    local menu = ProjectALife.BuilderMenu
    if menu == nil then return nil end
    return menu.open(playerNum, Tools.square(playerNum, square))
end

function Tools.captureHere(playerNum, square)
    local window = Tools.openBuilder(playerNum, square)
    if window == nil then
        Tools.say(playerNum, ProjectALife.Text.ui("The builder refused to open"))
        return nil
    end
    local target = Tools.square(playerNum, square)
    if target ~= nil and type(target.getX) == "function" then
        ProjectALife.BuilderSession.setAnchor(window.state, math.floor(target:getX()), math.floor(target:getY()), math.floor(target:getZ()))
    end
    ALifeBuildWindow.setMode(window, "area")
    return window
end

function Tools.captureMark(playerNum, square)
    local mark = Tools.lastArea()
    if mark == nil then return nil end
    local window = Tools.openBuilder(playerNum, square)
    if window == nil then
        Tools.say(playerNum, ProjectALife.Text.ui("The builder refused to open"))
        return nil
    end
    local Session = ProjectALife.BuilderSession
    Session.setArea(window.state, mark.x1, mark.y1, mark.x2, mark.y2)
    Session.setFloors(window.state, mark.z1, mark.z2)
    ALifeBuildWindow.sync(window)
    Tools.say(playerNum, ProjectALife.Text.ui("Builder area set from M{n}", { n = mark.n }))
    return window
end

function Tools.stampHere(playerNum, square)
    if ALifeStampWindow == nil then return nil end
    local window = ALifeStampWindow.open(playerNum, Tools.square(playerNum, square))
    if window == nil then
        Tools.say(playerNum, ProjectALife.Text.ui("The stamp refused to open"))
        return nil
    end
    local target = Tools.square(playerNum, square)
    if target ~= nil and type(target.getX) == "function" then
        ProjectALife.BuilderStampClient.setTarget(window.state, target:getX(), target:getY(), target:getZ())
        ALifeStampWindow.sync(window)
    end
    return window
end

function Tools.addMarks(ctx)
    local Text, Marks = ProjectALife.Text, ProjectALife.Marks
    local menu, playerNum, square = Tools.group(ctx.menu, Text.ui("Marks")), ctx.playerNum, ctx.square
    menu:addOption(Text.ui("Mark here"), playerNum, Tools.markPoint, square)
    menu:addOption(Text.ui("Copy coordinates"), playerNum, Tools.copyCoords, square)
    menu:addOption(Text.ui("Mark area: corner A"), playerNum, Tools.markCornerA, square)
    local cornerB = menu:addOption(Text.ui("Mark area: corner B"), playerNum, Tools.markCornerB, square)
    cornerB.checkMark = Marks.pending ~= nil
    menu:addOption(Text.ui("Marks: open list ({n})", { n = #Marks.items }), playerNum, Tools.openList)
    return menu
end

function Tools.addBuilder(ctx)
    local Text = ProjectALife.Text
    local menu, playerNum, square = Tools.group(ctx.menu, Text.ui("Builder")), ctx.playerNum, ctx.square
    menu:addOption(Text.ui("Builder: open window"), playerNum, Tools.openBuilder, square)
    menu:addOption(Text.ui("Builder: capture area here"), playerNum, Tools.captureHere, square)
    local mark = ProjectALife.Marks.on() and Tools.lastArea() or nil
    if mark ~= nil then
        menu:addOption(Text.ui("Builder: capture marked area M{n}", { n = mark.n }), playerNum, Tools.captureMark, square)
    end
    if ProjectALife.BuilderAccess.switchOn("tools_stamp") and ALifeStampWindow ~= nil then
        menu:addOption(Text.ui("Builder: stamp blueprint here"), playerNum, Tools.stampHere, square)
    end
    return menu
end

function Tools.builderReady()
    local access = ProjectALife.BuilderAccess
    return ProjectALife.BuilderMenu ~= nil and access ~= nil and access.switchOn("tools_builder") and ALifeBuildWindow ~= nil
end

function Tools.add(ctx)
    if type(ctx) ~= "table" or ctx.tools ~= true or ctx.menu == nil then return 0 end
    local added = 0
    if ProjectALife.Marks.on() then
        Tools.addMarks(ctx)
        added = added + 1
    end
    if Tools.builderReady() then
        Tools.addBuilder(ctx)
        added = added + 1
    end
    return added
end

return Tools
