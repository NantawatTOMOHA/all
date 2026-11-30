-- Painting the greenhouse with vanilla's paint (a brush and a can): a part turns into its painted copy, the same
-- part with the frame in the paint's colour (sheets <sheet>_<colour>, tools/build_assets.py), the way vanilla paints
-- a plastered wall by swapping its sprite. The game draws walls and floors without an object's own tint, so a
-- swapped sprite is the only colour that shows, in the iso view and in Viewpoint alike.
--
-- Walls, posts, doors and window walls are painted with vanilla's paint cursor; the roof, a level up and out of
-- its reach, from the roof menu (GlassGreenhouse_Menu.lua). ISPaintAction.complete runs on the server in
-- multiplayer and sends the new sprite out.

require "BuildingObjects/ISPaintMenu"
require "BuildingObjects/TimedActions/ISPaintAction"
require "GlassGreenhouse"

GlassGreenhousePaint = {}

-- vanilla's paint item -> the colour suffix of the painted sheets
local COLOURS = {
    PaintBlue = "blue", PaintGreen = "green", PaintLightBrown = "lightbrown", PaintLightBlue = "lightblue",
    PaintBrown = "brown", PaintOrange = "orange", PaintCyan = "cyan", PaintPink = "pink", PaintGrey = "grey",
    PaintTurquoise = "turquoise", PaintPurple = "purple", PaintYellow = "yellow", PaintWhite = "white",
    PaintRed = "red", PaintBlack = "black",
}

-- sheets with painted copies (the old roof windows have none)
local SHEETS = {
    ["glassgreenhouse_01"] = true,
    [GlassGreenhouse.ROOF_SHEET] = true,
    [GlassGreenhouse.GABLE_SHEET] = true,
    [GlassGreenhouse.WINDOW_SHEET] = true,
    ["glassgreenhouse_plain_01"] = true,
    [GlassGreenhouse.DOOR_SHEET] = true,   -- 0.8.0 wooden door
    [GlassGreenhouse.RAISED_SHEET] = true, -- 0.8.0 raised planter sides
    [GlassGreenhouse.BOARD_SHEET] = true,  -- 0.8.0 bed boards
    [GlassGreenhouse.WOODGABLE_SHEET] = true, -- 0.8.0 wooden gables
}

-- a door's closed and open sprites by facing: 4/6 on the west edge, 5/7 on the north edge; the double door's
-- halves the same way at 8-11 and 12-15
local DOOR_CLOSED = { [4] = 4, [5] = 5, [6] = 4, [7] = 5 }
local DOOR_OPEN = { [4] = 6, [5] = 7, [6] = 6, [7] = 7 }
for _, base in ipairs({ 8, 12 }) do
    DOOR_CLOSED[base], DOOR_CLOSED[base + 1], DOOR_CLOSED[base + 2], DOOR_CLOSED[base + 3] = base, base + 1, base, base + 1
    DOOR_OPEN[base], DOOR_OPEN[base + 1], DOOR_OPEN[base + 2], DOOR_OPEN[base + 3] = base + 2, base + 3, base + 2, base + 3
end

local function partOf(obj)
    local sprite = obj and obj:getSprite()
    local sheet, colour, index = GlassGreenhouse.split(sprite and sprite:getName())
    if not sheet or not SHEETS[sheet] then return nil end
    return sheet, colour, index
end

function GlassGreenhousePaint.isPart(obj)
    return partOf(obj) ~= nil
end

-- The sprite name `obj` turns into with `paint`, or nil (not ours, no such paint, or already that colour).
function GlassGreenhousePaint.paintedName(obj, paint)
    local sheet, colour, index = partOf(obj)
    local key = COLOURS[paint]
    if not sheet or not key or key == colour then return nil end
    return GlassGreenhouse.join(sheet, key, index)
end

-- the wooden door's sheet: 0 W, 1 N, 2 W open, 3 N open
local WOOD_CLOSED = { [0] = 0, [1] = 1, [2] = 0, [3] = 1 }
local WOOD_OPEN = { [0] = 2, [1] = 3, [2] = 2, [3] = 3 }

local function doorTables(sheet)
    if sheet == "glassgreenhouse_01" then return DOOR_CLOSED, DOOR_OPEN end
    if sheet == GlassGreenhouse.DOOR_SHEET then return WOOD_CLOSED, WOOD_OPEN end
    return nil
end

local function isDoor(sheet, index)
    local closed = doorTables(sheet)
    return closed ~= nil and closed[index] ~= nil
end

-- A door swaps its sprite between the closed and open ones it keeps: point both at the door's colour.
function GlassGreenhousePaint.fixDoor(obj)
    local sheet, colour, index = partOf(obj)
    if not sheet or not colour or not isDoor(sheet, index) then return end
    local closedOf, openOf = doorTables(sheet)
    local closed = getSprite(GlassGreenhouse.join(sheet, colour, closedOf[index]))
    local open = getSprite(GlassGreenhouse.join(sheet, colour, openOf[index]))
    -- the setters differ between door classes; one missing is fine
    if closed then pcall(function() obj:setClosedSprite(closed) end) end
    if open then pcall(function() obj:setOpenSprite(open) end) end
end

local originalComplete = ISPaintAction.complete

function ISPaintAction:complete()
    if not GlassGreenhousePaint.isPart(self.thumpable) then
        return originalComplete(self)
    end
    local name = GlassGreenhousePaint.paintedName(self.thumpable, self.painting)
    local sprite = name and getSprite(name)
    if not sprite then return false end
    self.thumpable:setSprite(sprite)
    GlassGreenhousePaint.fixDoor(self.thumpable)
    self.thumpable:transmitUpdatedSpriteToClients()
    if (isServer() or not (ISBuildMenu and ISBuildMenu.cheat)) and self.paintPot then
        self.paintPot:UseAndSync()
    end
    return true
end

-- Doors as their squares load, and on clients now and then, since only the door's own sprite is sent out.
local function fixSquare(square)
    if not square then return end
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        GlassGreenhousePaint.fixDoor(objects:get(i))
    end
end

Events.LoadGridsquare.Add(function(square)
    pcall(fixSquare, square)
end)

if not isServer() then
    local lastScan = 0
    Events.OnTick.Add(function()
        local now = getTimestampMs()
        if now - lastScan < 2000 then return end
        lastScan = now
        local player = getPlayer()
        if not player then return end
        pcall(function()
            local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
            for x = px - 10, px + 10 do
                for y = py - 10, py + 10 do
                    fixSquare(getCell():getGridSquare(x, y, pz))
                end
            end
        end)
    end)
end

-- the cursor lives in media/lua/server, which loads after shared: patch it once it is there
local function patchCursor()
    if not ISPaintCursor or ISPaintCursor.glassGreenhousePatched then return end
    ISPaintCursor.glassGreenhousePatched = true
    local originalCanPaint = ISPaintCursor.canPaint
    function ISPaintCursor:canPaint(object)
        if self.action == "paintThump" and GlassGreenhousePaint.isPart(object) then
            if not object:getSquare() or not object:getSquare():isCouldSee(self.player) then return false end
            return self:hasItems() and GlassGreenhousePaint.paintedName(object, self.args.paintType) ~= nil
        end
        return originalCanPaint(self, object)
    end
end

Events.OnGameBoot.Add(patchCursor)
Events.OnGameStart.Add(patchCursor)
