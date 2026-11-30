-- Right click on the square under a roof part: take it down (needs a hammer), paint it, or open and close a roof
-- window. The same goes for parts on the player's own level. Isometric No More opens no menu for a target on
-- another level, so looking up at a part and right clicking is handled here.

require "TimedActions/ISBaseTimedAction"
require "BuildingObjects/ISPaintMenu"
require "BuildingObjects/TimedActions/ISPaintAction"
require "GlassGreenhouse"
require "GlassGreenhouse_Paint"

local WORK_TIME = 100
local BED_TIME = 30 -- a bed border is a few planks on the ground
local ARM_REACH = 2.5 -- tiles; the server allows a little more

GlassGreenhouseAction = ISBaseTimedAction:derive("GlassGreenhouseAction")

function GlassGreenhouseAction:isValid()
    return self.square:getObjects():indexOf(self.object) >= 0
end

function GlassGreenhouseAction:start()
    self:setActionAnim("RemoveBarricade")
end

function GlassGreenhouseAction:perform()
    sendClientCommand(self.character, "GlassGreenhouse", self.command, {
        x = self.square:getX(), y = self.square:getY(), z = self.square:getZ(), sprite = self.object:getSpriteName(),
    })
    ISBaseTimedAction.perform(self)
end

function GlassGreenhouseAction:new(character, square, object, command, time)
    local o = ISBaseTimedAction.new(self, character)
    o.square = square
    o.object = object
    o.command = command
    o.maxTime = time
    o.stopOnWalk = true
    o.stopOnRun = true
    return o
end

local function act(player, square, object, command, time)
    local playerObj = getSpecificPlayer(player)
    -- within arm's reach nobody walks, whichever side of the wall they are on
    local dx, dy = square:getX() + 0.5 - playerObj:getX(), square:getY() + 0.5 - playerObj:getY()
    if dx * dx + dy * dy > ARM_REACH * ARM_REACH then
        local ground = getCell():getGridSquare(square:getX(), square:getY(), math.floor(playerObj:getZ()))
        if not (ground and luautils.walkAdj(playerObj, ground, true)) then return end
    end
    ISTimedActionQueue.add(GlassGreenhouseAction:new(playerObj, square, object, command, time))
end

-- Painting a roof part: vanilla's paint action, which GlassGreenhouse_Paint.lua turns into the painted copy.
local function paint(player, square, object, paintType)
    local playerObj = getSpecificPlayer(player)
    local inv = playerObj:getInventory()
    local brush = inv:getFirstTagRecurse(ItemTag.PAINTBRUSH)
    local can = inv:getFirstTypeRecurse(paintType)
    if not brush or not can then return end
    ISWorldObjectContextMenu.transferIfNeeded(playerObj, brush)
    ISWorldObjectContextMenu.transferIfNeeded(playerObj, can)
    local dx, dy = square:getX() + 0.5 - playerObj:getX(), square:getY() + 0.5 - playerObj:getY()
    if dx * dx + dy * dy > ARM_REACH * ARM_REACH then
        local ground = getCell():getGridSquare(square:getX(), square:getY(), math.floor(playerObj:getZ()))
        if not (ground and luautils.walkAdj(playerObj, ground, true)) then return end
    end
    ISTimedActionQueue.add(ISPaintAction:new(playerObj, object, can, paintType))
end

local function addPaintOption(player, context, square, object, label)
    local inv = getSpecificPlayer(player):getInventory()
    local option = context:addOption(getText(label or "ContextMenu_GlassGreenhouse_Paint"))
    local sub = ISContextMenu:getNew(context)
    local any = false
    if inv:containsTagRecurse(ItemTag.PAINTBRUSH) then
        for _, entry in ipairs(ISPaintMenu.PaintMenuItems) do
            if inv:getFirstTypeRecurse(entry.paint) and GlassGreenhousePaint.paintedName(object, entry.paint) then
                sub:addOption(getText(entry.text), player, paint, square, object, entry.paint)
                any = true
            end
        end
    end
    if any then
        context:addSubMenu(option, sub)
    else
        option.notAvailable = true
        -- Viewpoint's interaction menu shows no tooltips: the reason goes into the line too, when it is short
        local why = getText("ContextMenu_GlassGreenhouse_NeedPaint")
        if string.len(why) <= 60 then option.name = option.name .. " (" .. why .. ")" end
        local tooltip = ISWorldObjectContextMenu.addToolTip()
        tooltip.description = why
        option.toolTip = tooltip
    end
end

local function addOptions(player, context, square)
    if not square then return end
    local objs = square:getObjects()
    for i = 0, objs:size() - 1 do
        local object = objs:get(i)
        local sprite = object:getSpriteName()
        local other, opens = GlassGreenhouse.ventToggle(sprite)
        if other then
            context:addOption(getText(opens and "ContextMenu_GlassGreenhouse_Open" or "ContextMenu_GlassGreenhouse_Close"),
                player, act, square, object, "toggle", 20)
        end
        if GlassGreenhouse.refundOf(sprite) and GlassGreenhousePaint.isPart(object) then
            addPaintOption(player, context, square, object)
        end
        if GlassGreenhouse.refundOf(sprite) then
            local bed = string.find(sprite, GlassGreenhouse.BED_SHEET, 1, true) == 1
                or string.find(sprite, GlassGreenhouse.RAISED_SHEET, 1, true) == 1
                or string.find(sprite, GlassGreenhouse.BOARD_SHEET, 1, true) == 1
            local option = context:addOption(getText(bed and "ContextMenu_GlassGreenhouse_RemoveBed"
                or "ContextMenu_GlassGreenhouse_Remove"), player, act, square, object, "remove", bed and BED_TIME or WORK_TIME)
            if not getSpecificPlayer(player):getInventory():containsTagRecurse(ItemTag.HAMMER) then
                option.notAvailable = true
                local tooltip = ISWorldObjectContextMenu.addToolTip()
                tooltip.description = getText("ContextMenu_GlassGreenhouse_NeedHammer")
                option.toolTip = tooltip
            end
        end
    end
end

local function key(square) return square:getX() .. "," .. square:getY() .. "," .. square:getZ() end

-- 0.7.3: walls, doors, window walls and posts in the 3D view. Vanilla paints them through its paint cursor, which
-- works only in the iso view; in 3D the menu gets "Paint wall" / "Paint door" for the ONE part at the crosshair: the
-- part whose edge is nearest to where the aim ray hits. In the iso view nothing is added (vanilla's cursor is there).
local WEST = { "WallW", "WallWTrans", "WallNW", "WallNWTrans", "doorW", "DoorWallW", "attachedW" }
local NORTH = { "WallN", "WallNTrans", "WallNW", "WallNWTrans", "doorN", "DoorWallN", "attachedN" }
local PICK = 0.6 -- tiles from the hit to the part's edge

local function hasProp(props, names)
    for _, name in ipairs(names) do
        if props:has(name) then return true end
    end
    return false
end

-- distance from (px, py) to the segment (ax, ay) - (bx, by)
local function toSegment(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local len2 = dx * dx + dy * dy
    local t = len2 > 0 and math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / len2)) or 0
    local cx, cy = ax + dx * t - px, ay + dy * t - py
    return math.sqrt(cx * cx + cy * cy)
end

-- how far a wall-like part on `square` is from the point; nil if it is no wall, door, window wall or post
local function edgeDistance(object, square, px, py)
    local sprite = object:getSprite()
    local props = sprite and sprite:getProperties()
    if not props then return nil end
    local x, y = square:getX(), square:getY()
    local best
    if hasProp(props, WEST) then best = toSegment(px, py, x, y, x, y + 1) end
    if hasProp(props, NORTH) then
        local d = toSegment(px, py, x, y, x + 1, y)
        best = best and math.min(best, d) or d
    end
    if not best and props:has("WallSE") then
        -- a post stands on the square's south-east corner
        best = toSegment(px, py, x + 1, y + 1, x + 1, y + 1)
    end
    return best
end

local function wallLabel(object)
    local props = object:getSprite() and object:getSprite():getProperties()
    local name = props and props:get("CustomName")
    if name == "Door" then return "ContextMenu_GlassGreenhouse_PaintDoor" end
    if name == "Post" then return "ContextMenu_GlassGreenhouse_PaintPost" end
    return "ContextMenu_GlassGreenhouse_PaintWall"
end

local function partOnEdge(square, names)
    if not square then return nil end
    local objs = square:getObjects()
    for i = 0, objs:size() - 1 do
        local object = objs:get(i)
        if GlassGreenhousePaint.isPart(object) and not GlassGreenhouse.refundOf(object:getSpriteName()) then
            local props = object:getSprite() and object:getSprite():getProperties()
            if props and hasProp(props, names) then return object end
        end
    end
    return nil
end

-- The aim ray goes through glass, so its hit is often the ground outside or the roof. Walk the ray back to the
-- viewer (the point on it level with the player) and take the FIRST of our walls it crosses between there and the
-- hit: crossing x = X is the west edge of column X, crossing y = Y the north edge of row Y.
local function wallOnRay(player, hx, hy, hz, dx, dy, du)
    local flat = dx * dx + dy * dy
    if flat < 1e-6 then return nil end
    local back = ((hx - player:getX()) * dx + (hy - player:getY()) * dy) / flat
    if back <= 0 then return nil end
    local ex, ey, ez = hx - dx * back, hy - dy * back, hz - du * back
    local len = back + 0.1 -- a little past the hit, for a wall face it struck
    local hits = {}
    local function cross(eAxis, dAxis, isWest)
        if math.abs(dAxis) < 1e-6 then return end
        local first, last = eAxis, eAxis + dAxis * len
        local step = dAxis > 0 and 1 or -1
        local k = dAxis > 0 and math.floor(first) + 1 or math.ceil(first) - 1
        while (step > 0 and k <= last) or (step < 0 and k >= last) do
            local t = (k - eAxis) / dAxis
            local x, y, z = ex + dx * t, ey + dy * t, ez + du * t
            local sx, sy = isWest and k or math.floor(x), isWest and math.floor(y) or k
            local square = getCell():getGridSquare(sx, sy, math.floor(z + 0.001))
            local part = partOnEdge(square, isWest and WEST or NORTH)
            if part then table.insert(hits, { t = t, part = part, square = square }) end
            k = k + step
        end
    end
    cross(ex, dx, true)
    cross(ey, dy, false)
    table.sort(hits, function(a, b) return a.t < b.t end)
    if hits[1] then return hits[1].part, hits[1].square end
    return nil
end

local paintLogged = 0
local function paintDiag(fmt, ...)
    if paintLogged >= 30 then return end
    paintLogged = paintLogged + 1
    print("[GlassGreenhouse] paint aim: " .. string.format(fmt, ...))
end

local function wallAtAim()
    if not GlassGreenhouse.aimHit then return nil end
    local hx, hy, hz, dx, dy, du = GlassGreenhouse.aimHit()
    local player = getSpecificPlayer(0)
    if not hx then return nil end
    paintDiag("hit %.2f %.2f %.2f dir %.2f %.2f %.2f player %.2f %.2f %.2f", hx, hy, hz, dx or 0, dy or 0, du or 0,
        player and player:getX() or 0, player and player:getY() or 0, player and player:getZ() or 0)
    if player and du then
        local part, square = wallOnRay(player, hx, hy, hz, dx, dy, du)
        if part then
            paintDiag("on the ray: %s at %d %d %d", tostring(part:getSpriteName()), square:getX(), square:getY(), square:getZ())
            return part, square
        end
    end
    -- posts, and a ray that misses every edge: the part nearest to the hit
    local px, py = hx - (dx or 0) * 0.02, hy - (dy or 0) * 0.02
    local z = math.floor(hz + 0.001)
    local cell = getCell()
    local pick, pickSquare, pickD
    for sx = math.floor(px) - 1, math.floor(px) + 1 do
        for sy = math.floor(py) - 1, math.floor(py) + 1 do
            local square = cell:getGridSquare(sx, sy, z)
            if square then
                local objs = square:getObjects()
                for i = 0, objs:size() - 1 do
                    local object = objs:get(i)
                    if GlassGreenhousePaint.isPart(object) and not GlassGreenhouse.refundOf(object:getSpriteName()) then
                        local d = edgeDistance(object, square, px, py)
                        if d and d <= PICK and (not pickD or d < pickD) then
                            pick, pickSquare, pickD = object, square, d
                        end
                    end
                end
            end
        end
    end
    paintDiag("nearest to the hit: %s", pick and tostring(pick:getSpriteName()) or "none")
    return pick, pickSquare
end

local function addWallPaint(player, context, pick, pickSquare)
    if not pick then pick, pickSquare = wallAtAim() end
    if pick then addPaintOption(player, context, pickSquare, pick, wallLabel(pick)) end
    return pick ~= nil
end

local function hasPartsOn(square)
    if not square then return false end
    local objs = square:getObjects()
    for i = 0, objs:size() - 1 do
        if GlassGreenhouse.refundOf(objs:get(i):getSpriteName()) then return true end
    end
    return false
end

-- The clicked objects can come from several squares (the 3D view hands over everything around the aim, and some
-- cursors do too). Parts on those squares get their options once each; of the roof above them only ONE square does:
-- where the aim meets the level above, else the one over the clicked square nearest the player. Before, every square
-- added the roof over it, and the menu filled with the same "take down" / "paint" lines.
-- Viewpoint 0.1.7's interaction menu: whenever the crosshair settles on a thing, Viewpoint builds the game's context
-- menu for that ONE object (ViewpointInteract.harvest(player, object), worldobjects = { object }) and shows its lines.
-- That happens again and again while looking around, so here only the looked-at object gets its lines: no aim search,
-- no roof over it. Our walls, doors and posts get "Paint wall/door/post"; roof parts, gables, vents and beds their
-- usual lines.
local lookAt = nil

local function lookAtOptions(player, context, object)
    local square = object.getSquare and object:getSquare()
    local sprite = object.getSpriteName and object:getSpriteName()
    if not (square and sprite) then return end
    if GlassGreenhouse.refundOf(sprite) then
        local other, opens = GlassGreenhouse.ventToggle(sprite)
        if other then
            context:addOption(getText(opens and "ContextMenu_GlassGreenhouse_Open" or "ContextMenu_GlassGreenhouse_Close"),
                player, act, square, object, "toggle", 20)
        end
        if GlassGreenhousePaint.isPart(object) then addPaintOption(player, context, square, object) end
        local bed = string.find(sprite, GlassGreenhouse.BED_SHEET, 1, true) == 1
            or string.find(sprite, GlassGreenhouse.RAISED_SHEET, 1, true) == 1
            or string.find(sprite, GlassGreenhouse.BOARD_SHEET, 1, true) == 1
        local option = context:addOption(getText(bed and "ContextMenu_GlassGreenhouse_RemoveBed"
            or "ContextMenu_GlassGreenhouse_Remove"), player, act, square, object, "remove", bed and BED_TIME or WORK_TIME)
        if not getSpecificPlayer(player):getInventory():containsTagRecurse(ItemTag.HAMMER) then
            option.notAvailable = true
            option.name = option.name .. " (" .. getText("ContextMenu_GlassGreenhouse_NeedHammer") .. ")"
        end
    elseif GlassGreenhousePaint.isPart(object) then
        addPaintOption(player, context, square, object, wallLabel(object))
    end
end

local function installLookAt()
    local interact = ViewpointInteract
    if not (type(interact) == "table" and interact.harvest) or interact.glassGreenhouseWrapped then return end
    interact.glassGreenhouseWrapped = true
    local vanillaHarvest = interact.harvest
    function interact.harvest(player, object, ...)
        lookAt = object
        local ok, result = pcall(vanillaHarvest, player, object, ...)
        lookAt = nil
        if not ok then error(result) end
        return result
    end
end
Events.OnGameStart.Add(installLookAt)

Events.OnFillWorldObjectContextMenu.Add(function(player, context, worldobjects, test)
    if test then return end
    if lookAt then
        lookAtOptions(player, context, lookAt)
        return
    end
    local playerObj = getSpecificPlayer(player)
    local onWall = addWallPaint(player, context)
    local seen, nearest, best = {}, nil, nil
    for _, object in ipairs(worldobjects or {}) do
        local square = object.getSquare and object:getSquare()
        if square and not seen[key(square)] then
            seen[key(square)] = true
            addOptions(player, context, square)
            if playerObj then
                local dx, dy = square:getX() + 0.5 - playerObj:getX(), square:getY() + 0.5 - playerObj:getY()
                local d = dx * dx + dy * dy
                if not best or d < best then nearest, best = square, d end
            end
        end
    end
    -- looking at a wall: that wall is what the player means, not the roof over the clicked squares
    if not nearest or onWall then return end
    local z = nearest:getZ() + 1
    local above
    if GlassGreenhouse.rayOnLevel and playerObj then
        local x, y = GlassGreenhouse.rayOnLevel(playerObj, z)
        above = x and getCell():getGridSquare(math.floor(x), math.floor(y), z)
        if not hasPartsOn(above) then above = nil end
    end
    above = above or getCell():getGridSquare(nearest:getX(), nearest:getY(), z)
    if above and not seen[key(above)] then addOptions(player, context, above) end
end)

local CLICK_MS = 400 -- longer presses are not clicks
local WAIT_TICKS = 4 -- a menu from the game or Isometric No More gets the first chance
local wasDown, downAt, waiting, leased = false, 0, nil, false

local function hasParts(square)
    if not square then return false end
    local objs = square:getObjects()
    for i = 0, objs:size() - 1 do
        if GlassGreenhouse.refundOf(objs:get(i):getSpriteName()) then return true end
    end
    return false
end

-- The parts where the aim meets the level above; without a hit (glass against the sky) the ones around the player.
local function partsAbove(player)
    local cell = getCell()
    local z = math.floor(player:getZ()) + 1
    if GlassGreenhouse.rayOnLevel then
        local x, y = GlassGreenhouse.rayOnLevel(player, z)
        local square = x and cell:getGridSquare(math.floor(x), math.floor(y), z)
        if hasParts(square) then return { square } end
    end
    -- one square only: straight above the player, else the nearest around (a menu per square repeated every line)
    local px, py = math.floor(player:getX()), math.floor(player:getY())
    local best, bestD = nil, nil
    for dx = -1, 1 do
        for dy = -1, 1 do
            local square = cell:getGridSquare(px + dx, py + dy, z)
            local d = dx * dx + dy * dy
            if hasParts(square) and (not bestD or d < bestD) then best, bestD = square, d end
        end
    end
    return best and { best } or {}
end

local function openMenu(player)
    local native = INMNative
    if not (native and native.active and native.active() and native.setCursorFree) then return end
    local wall, wallSquare = wallAtAim()
    local squares = wall and {} or partsAbove(player)
    if #squares == 0 and not wall then return end
    local free = native.cursorFree()
    local x, y = getMouseX(), getMouseY()
    if not free then
        x, y = getCore():getScreenWidth() / 2, getCore():getScreenHeight() / 2
        if not native.setCursorFree(true) then return end
        leased = true
    end
    local playerNum = player:getPlayerNum()
    local context = ISContextMenu.get(playerNum, x, y)
    if wall then addWallPaint(playerNum, context, wall, wallSquare) end
    for _, square in ipairs(squares) do addOptions(playerNum, context, square) end
end

-- With the 3D view's mouse captured the game's own mouse state stays up; Isometric No More reads the button itself.
local function rightDown()
    local native = INMNative
    if native and native.buttonDown then return native.buttonDown(10001) == true end
    return Mouse.isRightDown()
end

-- A right click that belongs to a window: Viewpoint UI's screen (inventory, build, crafting) is open, or the free
-- cursor is over a visible window. Its own menu is for that window, not for the greenhouse.
local function clickOnWindow()
    local hub = ViewpointUI and ViewpointUI.Hub
    local ok, open = pcall(function() return hub and hub.isOpen and hub.isOpen() == true end)
    if ok and open then return true end
    local native = INMNative
    local free = native and native.cursorFree and native.cursorFree()
    if not free then return false end
    local over = false
    pcall(function()
        local all = UIManager.getUI()
        for i = 0, all:size() - 1 do
            local element = all:get(i)
            if element:isVisible() and element:isMouseOver() then
                over = true
                return
            end
        end
    end)
    return over
end

local function menuVisible()
    local menu = getPlayerContextMenu(0)
    return menu and menu:isAnyVisible()
end

Events.OnTick.Add(function()
    if not INMNative then return end -- Viewpoint 0.1.7 has its own interaction menu (see installLookAt)
    local player = getSpecificPlayer(0)
    if not player or player:isDead() then return end
    if leased and not menuVisible() then
        leased = false
        if INMNative and INMNative.setCursorFree then INMNative.setCursorFree(false) end
    end
    local down = rightDown()
    if down and not wasDown then downAt = getTimestampMs() end
    if wasDown and not down and getTimestampMs() - downAt < CLICK_MS
            and not getCell():getDrag(0) and not menuVisible() and not clickOnWindow() then
        waiting = WAIT_TICKS
    end
    wasDown = down
    if waiting then
        waiting = waiting - 1
        if menuVisible() then
            waiting = nil
        elseif waiting <= 0 then
            waiting = nil
            openMenu(player)
        end
    end
end)
