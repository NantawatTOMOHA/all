-- Glass Greenhouse: what the parts have in common. The roof panel is a solidfloor + BlockRain tile one level up,
-- so the engine should call the square under it indoors; farming on that square is in
-- server/GlassGreenhouse_Farming.lua.

require "Moveables/ISMoveableDefinitions"
require "Moveables/ISMoveableSpriteProps"

GlassGreenhouse = GlassGreenhouse or {}

GlassGreenhouse.ROOF_SHEET = "glassgreenhouse_roof_01"
GlassGreenhouse.GABLE_SHEET = "glassgreenhouse_gable_01"
GlassGreenhouse.VENT_SHEET = "glassgreenhouse_vent_01"
GlassGreenhouse.WINDOW_SHEET = "glassgreenhouse_window_01"
GlassGreenhouse.BED_SHEET = "glassgreenhouse_bed_01"
GlassGreenhouse.DOOR_SHEET = "glassgreenhouse_door_01" -- 0.8.0 wooden door
GlassGreenhouse.RAISED_SHEET = "glassgreenhouse_raised_01" -- 0.8.0 a raised planter side (W, N, E, S)
GlassGreenhouse.BOARD_SHEET = "glassgreenhouse_board_01" -- 0.8.0 a low bed board (W, N, E, S)
GlassGreenhouse.WOODGABLE_SHEET = "glassgreenhouse_woodgable_01" -- 0.8.0 gables of boards
GlassGreenhouse.ROOF_ENTITY = "GlassGreenhouseRoof"

local function startsWith(text, prefix)
    return string.sub(text, 1, #prefix) == prefix
end

function GlassGreenhouse.hasRoof(sq)
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local name = objs:get(i):getSpriteName()
        if name and (startsWith(name, GlassGreenhouse.ROOF_SHEET) or startsWith(name, GlassGreenhouse.VENT_SHEET)) then
            return true
        end
    end
    return false
end

-- 0.7.3 (42.22): glass panels each part's recipe takes, by sheet (painted copies count as their sheet). On 42.22
-- the build records the planks and nails it used but not always the panels, so taking a part down gave no glass;
-- builtFrom adds them back from here when they are missing.
local GLASS_BY_SHEET = {
    ["glassgreenhouse_01"] = 2, ["glassgreenhouse_roof_01"] = 2, ["glassgreenhouse_gable_01"] = 1,
    ["glassgreenhouse_vent_01"] = 2, ["glassgreenhouse_window_01"] = 3, ["glassgreenhouse_plain_01"] = 2,
    ["glassgreenhouse_door_01"] = 1,
}

local function glassOf(object)
    local sheet, _, index = GlassGreenhouse.split(object and object:getSpriteName())
    if not sheet then return 0 end
    if sheet == "glassgreenhouse_01" and index == 3 then return 0 end -- a post is wood only
    return GLASS_BY_SHEET[sheet] or 0
end

-- What a built part was made of: the game records the items its build recipe used on the object ("need:<type>").
-- Parts built before that was recorded give nil.
function GlassGreenhouse.builtFrom(object)
    local ok, made = pcall(function()
        if not (object and object.hasBuildMaterials and object:hasBuildMaterials()) then return nil end
        local out, any = {}, false
        for fullType, count in pairs(object:getBuildMaterials()) do
            local n = math.floor(tonumber(count) or 0)
            if n > 0 then out[fullType] = n; any = true end
        end
        return any and out or nil
    end)
    made = ok and made or nil
    if made and not made["Base.GlassPanel"] then
        local glass = glassOf(object)
        if glass > 0 then made["Base.GlassPanel"] = glass end
    end
    return made
end

function GlassGreenhouse.isOurObject(object)
    local name = object and object:getSpriteName()
    return name ~= nil and startsWith(name, "glassgreenhouse")
end

-- What taking a part down gives back, and whether a sprite is one of our roof parts or bed borders at all.
function GlassGreenhouse.refundOf(sprite)
    if not sprite then return nil end
    if startsWith(sprite, GlassGreenhouse.GABLE_SHEET) or startsWith(sprite, GlassGreenhouse.ROOF_SHEET)
            or startsWith(sprite, GlassGreenhouse.VENT_SHEET) then
        return { panels = 1, planks = 1, nails = 1 }
    end
    if startsWith(sprite, GlassGreenhouse.WOODGABLE_SHEET) then
        return { panels = 0, planks = 1, nails = 1 }
    end
    if startsWith(sprite, GlassGreenhouse.BED_SHEET) then
        return { panels = 0, planks = 1, nails = 1 }
    end
    if startsWith(sprite, GlassGreenhouse.RAISED_SHEET) then
        return { panels = 0, planks = 2, nails = 2 }
    end
    if startsWith(sprite, GlassGreenhouse.BOARD_SHEET) then
        return { panels = 0, planks = 1, nails = 1 }
    end
    return nil
end

-- SpriteConfig OnIsValid of the bed borders: on any square with a floor or ground, over dirt, a furrow or a plant
-- (the border has no collision and leaves digging and planting to vanilla), one border to a square. The 0.7
-- borders only; since 0.8.0 they are out of the build menu (SideOnIsValid is for the pieces that replace them).
function GlassGreenhouse.BedOnIsValid(params)
    local sq = params.square
    if not sq or not sq:getFloor() then return false end
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local name = objs:get(i):getSpriteName()
        if name and startsWith(name, GlassGreenhouse.BED_SHEET) then return false end
    end
    params.testCollisions = false
    return true
end

-- 0.8.0 SpriteConfig OnIsValid of a planter side and a bed board: one piece on one edge of the tile, so several
-- on one square make a corner or a box. Over dirt, a furrow or a plant, like the borders; only the same piece on
-- the same edge (any colour) is refused.
function GlassGreenhouse.SideOnIsValid(params)
    local sq = params.square
    if not sq or not sq:getFloor() then return false end
    local sheet, _, index = GlassGreenhouse.split(params.tileInfo:getSpriteName())
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local other, _, otherIndex = GlassGreenhouse.split(objs:get(i):getSpriteName())
        if other == sheet and otherIndex == index then return false end
    end
    params.testCollisions = false
    return true
end

-- A wall window: 0 west wall closed, 1 open to the west, 4 open to the east; 2 north wall closed, 3 open to the
-- north, 5 open to the south.
local WINDOW_CLOSED = { [1] = 0, [4] = 0, [3] = 2, [5] = 2 }

-- The wall stands on the square's west or north edge. It opens to the side away from the greenhouse: over the
-- square itself when that is outdoors and the far side isn't.
local function opensOverSquare(square, isWest)
    if not square then return false end
    local far = getCell():getGridSquare(square:getX() - (isWest and 1 or 0), square:getY() - (isWest and 0 or 1), square:getZ())
    return square:isOutside() and far ~= nil and not far:isOutside()
end

-- A painted part is a copy on sheet <sheet>_<colour> (glassgreenhouse_roof_01_blue_3): the sheet without the colour,
-- the colour (nil when plain) and the index.
function GlassGreenhouse.split(sprite)
    local sheet, index = string.match(sprite or "", "^(.*)_(%d+)$")
    if not sheet then return nil end
    local base, colour = string.match(sheet, "^(.*_01)_(%a+)$")
    return base or sheet, colour, tonumber(index)
end

function GlassGreenhouse.join(sheet, colour, index)
    return sheet .. (colour and ("_" .. colour) or "") .. "_" .. index
end

-- Returns the sprite a window turns into, and whether that opens it. The square picks the side it opens to. A
-- painted window keeps its colour.
function GlassGreenhouse.ventToggle(sprite, square)
    local sheet, colour, index = GlassGreenhouse.split(sprite)
    if not sheet then return nil end
    if sheet == GlassGreenhouse.WINDOW_SHEET then
        local function to(i) return GlassGreenhouse.join(sheet, colour, i) end
        if WINDOW_CLOSED[index] then return to(WINDOW_CLOSED[index]), false end
        if index == 0 then return to(opensOverSquare(square, true) and 4 or 1), true end
        if index == 2 then return to(opensOverSquare(square, false) and 5 or 3), true end
        return nil
    end
    if sheet == GlassGreenhouse.VENT_SHEET then
        local opens = index % 2 == 0
        return GlassGreenhouse.join(sheet, colour, opens and index + 1 or index - 1), opens
    end
    return nil
end

function GlassGreenhouse.isRoofCursor(cursor)
    local script = cursor.objectInfo and cursor.objectInfo:getScript()
    local name = script and script:getName()
    return name ~= nil and string.find(name, GlassGreenhouse.ROOF_ENTITY, 1, true) ~= nil
end

function GlassGreenhouse.isOurCursor(cursor)
    local script = cursor.objectInfo and cursor.objectInfo:getScript()
    local name = script and script:getName()
    return name ~= nil and string.find(name, "GlassGreenhouse", 1, true) ~= nil
end

function GlassGreenhouse.isVanillaGreenhouse(sq)
    local room = sq:getRoom()
    local def = room and room:getRoomDef()
    local name = def and def:getName()
    return name ~= nil and string.find(string.lower(name), "greenhouse", 1, true) ~= nil
end

-- Flags by name: an enum value this build lacks must not end the list.
local function hasAny(sq, names)
    if not sq then return false end
    local props = sq:getProperties()
    if not props then return false end
    for _, name in ipairs(names) do
        local flag = IsoFlagType[name]
        if flag and props:has(flag) then return true end
    end
    return false
end

local WEST = { "WallW", "WallWTrans", "WallNW", "WallNWTrans", "doorW", "DoorWallW" }
local NORTH = { "WallN", "WallNTrans", "WallNW", "WallNWTrans", "doorN", "DoorWallN" }
local POST = { "WallSE" }

-- A wall or door on one of the four edges of the tile below, or a post on one of its corners.
function GlassGreenhouse.hasSupportBelow(sq)
    local x, y, z = sq:getX(), sq:getY(), sq:getZ() - 1
    local cell = getCell()
    local here = cell:getGridSquare(x, y, z)
    local east = cell:getGridSquare(x + 1, y, z)
    local south = cell:getGridSquare(x, y + 1, z)
    return hasAny(here, WEST) or hasAny(here, NORTH) or hasAny(east, WEST) or hasAny(south, NORTH)
        or hasAny(here, POST) or hasAny(east, POST) or hasAny(south, POST)
        or hasAny(cell:getGridSquare(x + 1, y + 1, z), POST)
end

-- SpriteConfig OnIsValid of the sloped pieces. They have no floor: a slope and a gable share a square, and a piece
-- rests on the walls below or on a roof piece beside it.
function GlassGreenhouse.SlopeOnIsValid(params)
    local sq = params.square
    if not sq or sq:getZ() < 1 or sq:HasStairsBelow() or sq:getFloor() then return false end
    local sprite = params.tileInfo:getSpriteName()
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        if objs:get(i):getSpriteName() == sprite then return false end
    end
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local cell = getCell()
    local beside = false
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
        local other = cell:getGridSquare(x + d[1], y + d[2], z)
        if other and GlassGreenhouse.hasRoof(other) then beside = true end
    end
    if not beside and not GlassGreenhouse.hasSupportBelow(sq) then return false end
    params.testCollisions = false
    return true
end

-- SpriteConfig OnIsValid of the roof. The ground layer is empty, so this only sees the square of the panel.
function GlassGreenhouse.RoofOnIsValid(params)
    local sq = params.square
    if not sq or sq:getZ() < 1 or sq:HasStairsBelow() or sq:getFloor() then return false end
    if not sq:connectedWithFloor() and not GlassGreenhouse.hasSupportBelow(sq) then return false end
    params.testCollisions = false
    return true
end

-- The vanilla disassemble action (ISMoveableSpriteProps:getScrapItemsList) rolls each item of the tile's Material
-- against 10% + 10% per Carpentry level, so a wall usually gave nails at best. Our parts give back everything they
-- were built from. The Material list below stays for parts with nothing recorded.
local vanillaScrapList = ISMoveableSpriteProps.getScrapItemsList
function ISMoveableSpriteProps:getScrapItemsList(character, ...)
    local object = self.object
    local made = GlassGreenhouse.isOurObject(object) and GlassGreenhouse.builtFrom(object)
    if made then
        local items = { usable = {}, unusable = {} }
        for fullType, n in pairs(made) do
            for _ = 1, n do table.insert(items.usable, fullType) end
        end
        return items
    end
    return vanillaScrapList(self, character, ...)
end

-- A bed border is a few planks on the ground: taking it down with the vanilla Disassemble is quick.
local BED_SCRAP_TIME = 30
local vanillaScrapTime = ISMoveableSpriteProps.getScrapActionTime
function ISMoveableSpriteProps:getScrapActionTime(character, ...)
    local name = self.object and self.object:getSpriteName()
    if name and (startsWith(name, GlassGreenhouse.BED_SHEET) or startsWith(name, GlassGreenhouse.RAISED_SHEET)
            or startsWith(name, GlassGreenhouse.BOARD_SHEET)) then
        return BED_SCRAP_TIME
    end
    return vanillaScrapTime(self, character, ...)
end

Events.OnGameBoot.Add(function()
    local definitions = ISMoveableDefinitions and ISMoveableDefinitions:getInstance()
    if not definitions then return end
    definitions.addScrapDefinition("GlassGreenhouse", { "Hammer", "HammerStone" }, {}, Perks.Woodwork, 75, "PZ_Hammer", true)
    definitions.addScrapItem("GlassGreenhouse", "Base.GlassPanel", 1, 100, true)
    definitions.addScrapItem("GlassGreenhouse", "Base.Plank", 1, 100, true)
    definitions.addScrapItem("GlassGreenhouse", "Base.Nails", 1, 100, true)
end)
