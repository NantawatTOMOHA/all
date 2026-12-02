






ViewpointInteractIcons = {}
local I = ViewpointInteractIcons

local KEY, PADLOCK, DIGITAL = "Base.Key1", "Base.Padlock", "Base.CombinationPadlock"
local GLASS, SHOVEL, TORCH, BLEACH = "Base.BrokenGlass", "Base.Shovel", "Base.BlowTorch", "Base.Bleach"
local DROP, GREY_DROP = "Item_WaterDrop", "Item_Waterdrop_Grey"
local INFO = "media/ui/inventoryPanes/Button_Info.png"



local BY_HANDLER = {
    ISWorldObjectContextMenu = {
        onLockDoor = KEY, onUnLockDoor = KEY,
        onPutPadlock = PADLOCK, onRemovePadlock = PADLOCK,
        onPutDigitalPadlock = DIGITAL, onRemoveDigitalPadlock = DIGITAL,
        onSmashWindow = GLASS, onRemoveBrokenGlass = GLASS, onPickupBrokenGlass = GLASS,
        onUnbarricade = "Base.Hammer", onUnbarricadeMetal = TORCH, onUnbarricadeMetalBar = TORCH,
        onDrink = DROP, onFluidTransfer = DROP, onAddFluidFromItem = DROP, onFluidEmpty = GREY_DROP,
        onTakeWater = "Base.WaterBottle", onWashYourself = "Base.Soap2", onWashClothing = "Base.Soap2",
        onFluidInfo = INFO, onCheckStats = INFO, onInfoGenerator = INFO,
        onMedicalCheck = "Base.Bandage", onTakeGenerator = "Base.Generator",
        onRemoveFire = "Base.Extinguisher", onCleanBlood = BLEACH, onCleanGraffiti = BLEACH,
        onRakeDung = "Base.Rake", onDigGraves = SHOVEL, onFillGrave = SHOVEL, onBuryCorpse = SHOVEL,
        onBurnCorpse = "Base.Lighter",
    },

    ISVehicleMenu = { onEnter = "media/ui/vehicles/vehicle_changeseats.png" },
}


local MALE, FEMALE = "inventorymale", "inventoryfemale"

local function isTexture(t)
    return t ~= nil and instanceof(t, "Texture")
end


local function texture(name)
    if name:find(".", 1, true) and not name:find("/", 1, true) then
        local script = getItem(name)
        return script and script:getNormalTexture()
    end
    return getTexture(name)
end


local function handler(a)
    if a.fn == ISContextMenu.onGetUpAndThen and a.args then return a.args[2] end
    return a.fn
end

local function byHandler(f)
    if not f then return nil end
    for tableName, names in pairs(BY_HANDLER) do
        local t = _G[tableName]
        if t then
            for name, picture in pairs(names) do
                if t[name] == f then return texture(picture) end
            end
        end
    end
    return nil
end


local function handedItem(a)
    local args = a.args or {}
    for i = 1, a.n or 0 do
        if instanceof(args[i], "InventoryItem") then return args[i]:getTex() end
    end
    return nil
end



function I.of(a, thing)
    if isTexture(a.icon) then return a.icon end
    local item = handedItem(a)
    if isTexture(item) then return item end
    local done = byHandler(handler(a))
    if isTexture(done) then return done end
    if isTexture(a.under) then return a.under end
    if isTexture(thing) then return thing end
    return nil
end



function I.thing(object)
    if not object then return nil end
    if instanceof(object, "IsoAnimal") then return object:getInventoryIconTexture() end
    if instanceof(object, "IsoDeadBody") or instanceof(object, "IsoGameCharacter") then
        return ContainerButtonIcons and ContainerButtonIcons[object:isFemale() and FEMALE or MALE]
    end
    local name = object:getSprite() and object:getSprite():getName()
    local picture = name and getTexture(name)
    return picture and picture:splitIcon() or nil
end


function I.ground(sq)
    local floor = sq and sq:getFloor()
    return floor and I.thing(floor) or ContainerButtonIcons and ContainerButtonIcons.floor
end
