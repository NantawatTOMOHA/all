-- Roof parts are out of reach of the vanilla destroy and disassemble cursors from the ground, so the client asks for
-- it here: take a part down, or open and close a roof window.

if isClient() then return end

require "GlassGreenhouse"

local REACH = 4 -- tiles; the client's action walks next to the square first

local function findPart(player, args)
    local sq = getCell():getGridSquare(args.x, args.y, args.z)
    if not sq then return nil end
    local dx, dy = sq:getX() - player:getX(), sq:getY() - player:getY()
    if dx * dx + dy * dy > REACH * REACH then return nil end
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local object = objs:get(i)
        if object:getSpriteName() == args.sprite then return object, sq end
    end
    return nil
end

local function give(player, fullType, count)
    local inventory = player:getInventory()
    for _ = 1, count do
        local item = inventory:AddItem(fullType)
        if item then sendAddItemToContainer(inventory, item) end
    end
end

Events.OnClientCommand.Add(function(module, command, player, args)
    if module ~= "GlassGreenhouse" then return end
    local object, sq = findPart(player, args)
    if not object then return end
    if command == "remove" then
        local refund = GlassGreenhouse.refundOf(args.sprite)
        if not refund then return end
        -- what the part was built from; parts with nothing recorded give the fixed refund
        local made = GlassGreenhouse.builtFrom(object)
        sq:transmitRemoveItemFromSquare(object)
        sq:RemoveTileObject(object)
        if made then
            for fullType, n in pairs(made) do give(player, fullType, n) end
        else
            give(player, "Base.GlassPanel", refund.panels)
            give(player, "Base.Plank", refund.planks)
            give(player, "Base.Nails", refund.nails)
        end
    elseif command == "toggle" then
        local other = GlassGreenhouse.ventToggle(args.sprite, sq)
        if not other then return end
        object:setSprite(getSprite(other))
        object:transmitUpdatedSpriteToClients()
    end
end)
