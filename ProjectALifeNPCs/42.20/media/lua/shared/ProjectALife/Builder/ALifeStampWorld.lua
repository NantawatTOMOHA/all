require "ProjectALife/Builder/ALifeStampPlan"
require "ProjectALife/Core/ALifeFloorGuard"

ProjectALife = ProjectALife or {}

local World = {
    terrainSheets = { "blends_natural_", "blends_street_", "floors_exterior_natural_", "floors_exterior_street_" },
    builtPrefixes = { "carpentry_", "crafted_", "constructedobjects_" },
    plantPrefixes = { "vegetation_" },
    edgeFlags = {
        { "WallNW", "NW" },
        { "WallN", "N" }, { "WallNTrans", "N" }, { "DoorWallN", "N" }, { "doorN", "N" },
        { "windowN", "N" }, { "WindowN", "N" },
        { "WallW", "W" }, { "WallWTrans", "W" }, { "DoorWallW", "W" }, { "doorW", "W" },
        { "windowW", "W" }, { "WindowW", "W" },
    },
    northClasses = { "IsoDoor", "IsoWindow", "IsoWindowFrame" },
    kinds = {
        { "IsoWorldInventoryObject", "item" }, { "IsoTree", "tree" }, { "IsoThumpable", "built" },
        { "IsoDoor", "door" }, { "IsoWindowFrame", "windowframe" }, { "IsoWindow", "window" },
        { "IsoLightSwitch", "light" }, { "IsoGenerator", "special" }, { "IsoWaveSignal", "special" },
        { "IsoStove", "special" }, { "IsoMannequin", "special" }, { "IsoCurtain", "special" },
        { "IsoBarricade", "special" }, { "IsoClothingDryer", "special" }, { "IsoClothingWasher", "special" },
        { "IsoCombinationWasherDryer", "special" }, { "IsoFireplace", "special" }, { "IsoBarbecue", "special" },
        { "IsoJukebox", "special" },
    },
    removable = { plain = true, door = true, window = true, windowframe = true, light = true },
    unsupportedTypes = { "curtainN", "curtainS", "curtainE", "curtainW", "jukebox", "radio" },
    stairPattern = "^stairs([BMT])([NW])$",
    knownCache = {},
}
ProjectALife.BuilderWorld = World

function World.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function World.is(object, class)
    return object ~= nil and type(instanceof) == "function" and instanceof(object, class) == true
end

function World.cell()
    if type(getCell) ~= "function" then return nil end
    return getCell()
end

function World.square(x, y, z)
    local cell = World.cell()
    if cell == nil or type(cell.getGridSquare) ~= "function" then return nil end
    return cell:getGridSquare(x, y, z)
end

function World.loaded(x, y, z)
    local cell = World.cell()
    if cell == nil then return false end
    if type(cell.getChunkForGridSquare) == "function" then
        local ok, chunk = pcall(cell.getChunkForGridSquare, cell, x, y, z)
        if ok then return chunk ~= nil end
    end
    return World.square(x, y, 0) ~= nil or World.square(x, y, z) ~= nil
end

function World.startsAny(text, prefixes)
    return ProjectALife.BuilderPlan.startsAny(text, prefixes)
end

function World.natural(name)
    return World.startsAny(name, World.terrainSheets)
end

function World.spriteName(object)
    local sprite = type(object.getSprite) == "function" and object:getSprite() or nil
    local name = nil
    if sprite ~= nil and type(sprite.getName) == "function" then name = sprite:getName() end
    if (name == nil or name == "") and type(object.getSpriteName) == "function" then name = object:getSpriteName() end
    if name == "" then return nil end
    return name
end

function World.edgeFromProps(props)
    if props ~= nil and type(props.has) == "function" and IsoFlagType ~= nil then
        for index = 1, #World.edgeFlags do
            local pair = World.edgeFlags[index]
            local flag = IsoFlagType[pair[1]]
            if flag ~= nil and props:has(flag) then return pair[2] end
        end
    end
    return nil
end

function World.edgeOf(object)
    local props = type(object.getProperties) == "function" and object:getProperties() or nil
    local edge = World.edgeFromProps(props)
    if edge ~= nil then return edge end
    if type(object.getNorth) == "function" then
        for index = 1, #World.northClasses do
            if World.is(object, World.northClasses[index]) then
                if object:getNorth() then return "N" end
                return "W"
            end
        end
    end
    return nil
end

function World.known(name)
    local cached = World.knownCache[name]
    if cached ~= nil then return cached end
    if type(getSpriteManager) ~= "function" then return true end
    local ok, manager = pcall(getSpriteManager, "default")
    if not ok or manager == nil or type(manager.getNamedMap) ~= "function" then return true end
    local good, map = pcall(manager.getNamedMap, manager)
    if not good or map == nil or type(map.containsKey) ~= "function" then return true end
    local found = map:containsKey(name) == true
    World.knownCache[name] = found
    return found
end

function World.sprite(name)
    if type(getSprite) ~= "function" then return nil end
    return getSprite(name)
end

function World.props(name)
    local sprite = World.sprite(name)
    if sprite == nil or type(sprite.getProperties) ~= "function" then return nil, nil end
    return sprite:getProperties(), sprite
end

function World.hasFlag(props, name)
    if props == nil or IsoFlagType == nil or IsoFlagType[name] == nil then return false end
    return props:has(IsoFlagType[name]) == true
end

function World.spriteType(sprite)
    if sprite == nil or type(sprite.getType) ~= "function" then return nil end
    return sprite:getType()
end

function World.typeIs(kind, name)
    return kind ~= nil and IsoObjectType ~= nil and IsoObjectType[name] ~= nil and kind == IsoObjectType[name]
end

function World.classify(name)
    local ok, info = pcall(World.classifyUnsafe, name)
    if ok then return info end
    return { class = "plain" }
end

function World.classifyUnsafe(name)
    local props, sprite = World.props(name)
    if props == nil then return { class = "plain" } end
    local kind = World.spriteType(sprite)
    if World.typeIs(kind, "doorN") then return { class = "door", north = true } end
    if World.typeIs(kind, "doorW") then return { class = "door", north = false } end
    if World.hasFlag(props, "windowN") then return { class = "window", north = true } end
    if World.hasFlag(props, "windowW") then return { class = "window", north = false } end
    if World.hasFlag(props, "WindowN") then return { class = "windowframe", north = true } end
    if World.hasFlag(props, "WindowW") then return { class = "windowframe", north = false } end
    if World.typeIs(kind, "lightswitch") then return { class = "light" } end
    for index = 1, #World.unsupportedTypes do
        if World.typeIs(kind, World.unsupportedTypes[index]) then
            return { class = "unsupported", note = World.unsupportedTypes[index] }
        end
    end
    if kind ~= nil and string.match(tostring(kind), World.stairPattern) ~= nil then return { class = "plain", stairs = true } end
    return { class = "plain" }
end

function World.facing(name)
    local props = World.props(name)
    if props == nil or type(props.get) ~= "function" then return nil end
    local ok, value = pcall(props.get, props, "Facing")
    if not ok or type(value) ~= "string" or value == "" then return nil end
    return value
end

function World.spriteEdge(name)
    local props, sprite = World.props(name)
    if props == nil then return nil end
    local edge = World.edgeFromProps(props)
    if edge ~= nil then return edge end
    local kind = World.spriteType(sprite)
    if World.typeIs(kind, "doorN") then return "N" end
    if World.typeIs(kind, "doorW") then return "W" end
    return nil
end

function World.swap(name, edge)
    local sheet, number = string.match(name, "^(.*)_(%d+)$")
    if sheet == nil then return nil end
    local index = tonumber(number)
    local other = index + 1
    if index % 2 == 1 then other = index - 1 end
    local candidate = sheet .. "_" .. string.format("%d", other)
    if not World.known(candidate) then return nil end
    local own = World.spriteEdge(name)
    local wanted = World.spriteEdge(candidate)
    if own == nil or wanted ~= edge or own == wanted then return nil end
    local left, right = World.classify(name), World.classify(candidate)
    if left == nil or right == nil or left.class ~= right.class then return nil end
    return candidate
end

function World.safehouse(square)
    if type(SafeHouse) ~= "table" or type(SafeHouse.getSafeHouse) ~= "function" then return false end
    local ok, house = pcall(SafeHouse.getSafeHouse, square)
    return ok and house ~= nil
end

function World.kindOf(object)
    for index = 1, #World.kinds do
        local pair = World.kinds[index]
        if World.is(object, pair[1]) then return pair[2] end
    end
    return "plain"
end

function World.holds(object)
    if type(object.getContainerCount) ~= "function" then return false end
    local count = object:getContainerCount()
    for index = 0, count - 1 do
        local container = object:getContainerByIndex(index)
        local items = container ~= nil and type(container.getItems) == "function" and container:getItems() or nil
        if items ~= nil and items:size() > 0 then return true end
    end
    return false
end

function World.isNature(object, name, kind)
    if kind ~= "plain" or name == nil then return false end
    if World.startsAny(name, World.plantPrefixes) then return true end
    local props = type(object.getProperties) == "function" and object:getProperties() or nil
    return World.hasFlag(props, "vegitation")
end

function World.describe(object, floor)
    local name = World.spriteName(object)
    local kind = World.kindOf(object)
    local desc = { sprite = name, kind = kind, handle = object, floor = object == floor }
    desc.built = kind == "built" or World.startsAny(name, World.builtPrefixes)
    if desc.floor then
        desc.removable = false
        return desc
    end
    desc.edge = World.edgeOf(object)
    desc.nature = World.isNature(object, name, kind)
    desc.holds = World.holds(object)
    desc.removable = World.removable[kind] == true and not desc.holds and kind ~= "built"
    return desc
end

function World.read(x, y, z)
    if not World.loaded(x, y, z) then return nil end
    local square = World.square(x, y, z)
    if square == nil then return { exists = false, objects = {} } end
    local state = { exists = true, square = square, objects = {}, safehouse = World.safehouse(square), items = false }
    local objects = square:getObjects()
    local floor = square:getFloor()
    for index = 0, objects:size() - 1 do
        local object = objects:get(index)
        if object ~= nil then
            if World.is(object, "IsoWorldInventoryObject") then
                state.items = true
            else
                state.objects[#state.objects + 1] = World.describe(object, floor)
            end
        end
    end
    return state
end

function World.ensure(state, item)
    if state.exists and state.square ~= nil then return state.square end
    local cell = World.cell()
    if cell == nil or type(cell.getOrCreateGridSquare) ~= "function" then return nil end
    local square = cell:getOrCreateGridSquare(item.x, item.y, item.z)
    if square == nil then return nil end
    state.square, state.exists = square, true
    return square
end

function World.build(square, class, name, north, container)
    local cell = square:getCell()
    if class == "door" then return IsoDoor.new(cell, square, name, north == true) end
    local sprite = World.sprite(name)
    if class == "window" then return IsoWindow.new(cell, square, sprite, north == true) end
    if class == "windowframe" then return IsoWindowFrame.new(cell, square, sprite, north == true) end
    if class == "light" then return IsoLightSwitch.new(cell, square, sprite, square:getRoomID()) end
    local object = IsoObject.new(cell, square, name)
    if container and type(object.getContainerCount) == "function" and object:getContainerCount() == 0
            and type(object.createContainersFromSpriteProperties) == "function" then
        object:createContainersFromSpriteProperties()
    end
    return object
end

function World.serving()
    return type(isServer) == "function" and isServer() == true
end

function World.insert(square, object, class)
    if class == "door" or class == "window" then
        square:AddSpecialObject(object)
        if World.serving() then object:transmitCompleteItemToClients() end
    else
        square:transmitAddObjectToSquare(object, -1)
    end
end

function World.entry(kind, item, a, b)
    local parts = { kind, string.format("%d", item.x), string.format("%d", item.y), string.format("%d", item.z),
        tostring(item.sprite), tostring(a or "-"), tostring(b or "-") }
    return table.concat(parts, "|")
end

function World.floor(square, sprite)
    return ProjectALife.FloorGuard.add(square, sprite, true)
end

function World.placeFloor(state, item)
    local square = World.ensure(state, item)
    if square == nil then return nil, "the square could not be created" end
    local old = square:getFloor()
    local oldName = "-"
    if old ~= nil then oldName = World.spriteName(old) or "-" end
    local made, why = World.floor(square, item.sprite)
    if made == nil then
        if why == "multi_tile" then return nil, "a multi-tile object stands on the square (floor guard)" end
        return nil, "the game returned no floor"
    end
    for index = 1, #state.objects do
        if state.objects[index].floor then state.objects[index].gone = true end
    end
    return World.entry("f", item, oldName)
end

function World.addObject(state, item)
    local square = World.ensure(state, item)
    if square == nil then return nil, "the square could not be created" end
    local object = World.build(square, item.class, item.sprite, item.north, item.container)
    if object == nil then return nil, "the game could not build it" end
    World.insert(square, object, item.class)
    return World.entry("a", item, item.class, item.edge)
end

function World.remove(state, item, desc)
    local square = state.square
    if square == nil or desc.handle == nil then return nil, "nothing to remove" end
    local edge = desc.edge
    if desc.kind == "windowframe" or desc.kind == "window" or desc.kind == "door" then edge = edge or "W" end
    local entry = World.entry("d", { x = item.x, y = item.y, z = item.z, sprite = desc.sprite }, desc.kind, edge)
    square:transmitRemoveItemFromSquare(desc.handle)
    desc.gone = true
    return entry
end

function World.findObject(square, name)
    local objects = square:getObjects()
    for index = objects:size() - 1, 0, -1 do
        local object = objects:get(index)
        if object ~= nil and World.spriteName(object) == name and not World.is(object, "IsoWorldInventoryObject") then
            return object
        end
    end
    return nil
end

function World.undo(state, part)
    local square = state.square
    if part.kind == "a" then
        if square == nil then return "missing" end
        local object = World.findObject(square, part.sprite)
        if object == nil then return "missing" end
        square:transmitRemoveItemFromSquare(object)
        return "done"
    end
    if part.kind == "f" then
        if square == nil then return "missing" end
        local floor = square:getFloor()
        if floor == nil or World.spriteName(floor) ~= part.sprite then return "missing" end
        if part.extra == nil or part.extra == "-" then
            square:transmitRemoveItemFromSquare(floor)
        else
            World.floor(square, part.extra)
        end
        return "done"
    end
    if part.kind == "d" then
        local item = { x = part.x, y = part.y, z = part.z }
        square = World.ensure(state, item)
        if square == nil then return "failed", "the square could not be created" end
        local north = part.edge == "N"
        local object = World.build(square, part.extra or "plain", part.sprite, north, false)
        if object == nil then return "failed", "the game could not rebuild it" end
        World.insert(square, object, part.extra)
        return "done"
    end
    return "failed", "unknown journal entry"
end

return World
