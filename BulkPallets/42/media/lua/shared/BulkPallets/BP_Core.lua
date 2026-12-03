-- Bulk Pallets - shared helpers (loaded on client, server and single player)
require "BulkPallets/BP_Config"

local BP = BulkPallets
local Cfg = BP.Config
local Core = {}
BP.Core = Core

Core.byId = {}
for _, m in ipairs(BP.Materials) do Core.byId[m.id] = m end
Core.byItem = nil

function Core.log(msg)
    print("[BulkPallets] " .. tostring(msg))
end

function Core.debug(msg)
    if Cfg.Debug then Core.log(msg) end
end

-- Resolve which configured item types exist in this game version. Lazy so it
-- runs after scripts are loaded.
function Core.init()
    if Core.byItem then return end
    Core.byItem = {}
    local sm = getScriptManager and getScriptManager()
    for _, m in ipairs(BP.Materials) do
        m.valid = {}
        for _, ft in ipairs(m.items) do
            local si = (not m.anyType) and sm and sm:FindItem(ft) or nil
            if si or m.anyType then
                Core.byItem[ft] = m
                table.insert(m.valid, ft)
            else
                Core.log("item type not found, skipped: " .. ft .. " (" .. m.id .. ")")
            end
        end
    end
end

function Core.materialForType(ft)
    Core.init()
    return ft and Core.byItem[ft] or nil
end

-- NOTE: no pcall-based probing anywhere in this mod. With the debugger's
-- "Break On Error" enabled, even caught errors stop the game, so every call
-- below is either known to exist or checked with `obj.method` first.

local function scriptItem(ft)
    if not ft then return nil end
    local sm = getScriptManager()
    return sm and sm:FindItem(ft) or nil
end

function Core.itemName(ft)
    local m = ft and Core.byItem and Core.byItem[ft]
    if m and m.labels and m.labels[ft] then return m.labels[ft] end
    local si = scriptItem(ft)
    if si and si.getDisplayName then
        local name = si:getDisplayName()
        if name then return name end
    end
    return ft or "items"
end

function Core.itemWeight(ft)
    local m = ft and Core.byItem and Core.byItem[ft]
    if m and m.weight then return m.weight end
    local si = scriptItem(ft)
    if si and si.getActualWeight then
        local w = si:getActualWeight()
        if w and w > 0 then return w end
    end
    return 1
end

-- ------------------------------------------------------------------ pallets

local function spriteOf(obj)
    if not obj.getSprite then return nil end
    return obj:getSprite()
end

-- A tile property. Build 42.21 reads them with get(); older builds used Val().
function Core.prop(sprite, key)
    local props = sprite and sprite.getProperties and sprite:getProperties() or nil
    if not props then return nil end
    local v = nil
    if props.get then
        local ok, r = pcall(function() return props:get(key) end)
        if ok then v = r end
    end
    if v == nil and props.Val then
        local ok, r = pcall(function() return props:Val(key) end)
        if ok then v = r end
    end
    if type(v) ~= "string" then return nil end
    return v
end

function Core.isPalletObject(obj)
    if not obj or not instanceof(obj, "IsoObject") then return false end
    if instanceof(obj, "IsoMovingObject") or instanceof(obj, "IsoWorldInventoryObject") then return false end
    local s = spriteOf(obj)
    if not s then return false end
    local name = s:getName()
    if name and Cfg.PalletSprites[name] then return true end
    if Cfg.MatchPalletByName then
        if Core.prop(s, "CustomName") == "Pallet" then return true end
    end
    return false
end

local function modData(obj)
    if not obj or not obj.hasModData or not obj:hasModData() then return nil end
    return obj:getModData()
end

-- Current-format state, or nil.
function Core.getState(obj)
    local md = modData(obj)
    if md and md.BP_mat then return md end
    return nil
end

function Core.isLegacy(obj)
    local md = modData(obj)
    return md ~= nil and md.BulkPalletsType ~= nil
end

function Core.count(obj)
    local md = modData(obj)
    if not md then return 0 end
    if md.BP_mat then return tonumber(md.BP_count) or 0 end
    if md.BulkPalletsType then return tonumber(md.BulkPalletsCount) or 0 end
    return 0
end

function Core.hasLoad(obj)
    if Core.count(obj) > 0 then return true end
    local c = Core.containerOf(obj)
    return Core.isPalletContainer(c) and not c:getItems():isEmpty()
end

function Core.findPallet(square)
    if not square then return nil end
    local objects = square:getObjects()
    local fallback = nil
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if Core.getState(o) or Core.isLegacy(o) or Core.isPalletContainer(Core.containerOf(o)) then return o end
        if not fallback and Core.isPalletObject(o) then fallback = o end
    end
    return fallback
end

-- ------------------------------------------------------------------ containers
-- From 0.6.0 the load is stored as real items in a container on the pallet, so
-- it shows up in the loot / proximity panels. modData (BP_mat/BP_type/BP_count)
-- is a mirror of the contents that every client receives, used for visuals.

Core.CONTAINER_TYPE = "bulkpallet"

function Core.isPalletContainer(c)
    return c ~= nil and c.getType ~= nil and c:getType() == Core.CONTAINER_TYPE
end

function Core.palletOf(c)
    if not Core.isPalletContainer(c) then return nil end
    return c:getParent()
end

function Core.containerOf(obj)
    if not obj or not obj.getContainer then return nil end
    return obj:getContainer()
end

-- Returns fullType, count of the stored material, and total item count.
-- For mixed materials (barrels) the count covers every type of that material
-- and `code` is the sorted colour string, e.g. "DMOO".
function Core.contents(c)
    if not c then return nil, 0, 0, nil end
    local items = c:getItems()
    local ft, mat, n, letters = nil, nil, 0, {}
    for i = 0, items:size() - 1 do
        local t = items:get(i):getFullType()
        local m = Core.materialForType(t)
        if m then
            if not ft then ft, mat = t, m end
            if t == ft or ((mat.mix or mat.mixed) and m == mat) then
                n = n + 1
                if mat.mix and mat.codes and mat.codes[t] then table.insert(letters, mat.codes[t]) end
            end
        end
    end
    local code = nil
    if mat and mat.mix and #letters > 0 then
        table.sort(letters)
        code = table.concat(letters)
    end
    return ft, n, items:size(), code
end

-- Does item type `t` belong on a pallet currently holding `ft`?
function Core.sameLoad(ft, t)
    if not ft or ft == t then return true end
    local a, b = Core.materialForType(ft), Core.materialForType(t)
    return a ~= nil and a == b and (a.mix == true or a.mixed == true)
end

-- Can `item` go into pallet container `c`? One item type per pallet, capped by count.
function Core.canAccept(c, item)
    if not item then return false end
    local ft = item:getFullType()
    local mat = Core.materialForType(ft)
    if not mat or mat.retired then return false end
    local items = c:getItems()
    local n = 0
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if it ~= item then
            if not Core.sameLoad(it:getFullType(), ft) then return false end
            n = n + 1
        end
    end
    return n < mat.capacity
end

function Core.title(obj)
    local md = Core.getState(obj)
    local count = Core.count(obj)
    if md and count > 0 then
        local m = Core.byId[md.BP_mat]
        if m then return string.format("Pallet - %s %d/%d", m.name, count, m.capacity) end
    end
    return "Pallet"
end

function Core.iconFor(obj)
    local md = Core.getState(obj)
    if md and Core.count(obj) > 0 and md.BP_mat then
        local m = Core.byId[md.BP_mat]
        if m and m.mix and md.BP_code then return string.format(Cfg.Icon, "_Barrel_" .. md.BP_code) end
        return string.format(Cfg.Icon, "_" .. (m and Core.textureSet(m, md.BP_type) or md.BP_mat))
    end
    return string.format(Cfg.Icon, "")
end

-- Texture set for a material, per item type when the material has variants.
function Core.textureSet(m, ft)
    if m.variants and ft and m.variants[ft] then return m.variants[ft] end
    return m.id
end

-- ------------------------------------------------------------------ barrel liquid
-- From 1.2 every barrel keeps its own liquid. Each of the four spots on a
-- barrel pallet (1 back, 2 right, 3 left, 4 front) gets an invisible object on
-- the pallet's square that carries that barrel's liquid container, so each
-- barrel can hold a different fluid. The barrel item remembers its spot in
-- its mod data (BP_slot); the pallet mirrors the layout in md.BP_slots, a
-- 4-letter code with "x" for an empty spot (e.g. "OxDM").

Core.SLOT_NAMES = { "Back", "Right", "Left", "Front" }
Core.BARREL_COLOURS = { M = "Grey", O = "Orange", D = "Dark Green", L = "Light Green" }

function Core.fluidOf(obj)
    if not obj or not obj.getFluidContainer then return nil end
    return obj:getFluidContainer()
end

function Core.fluidAmount(obj)
    local fc = Core.fluidOf(obj)
    return fc and fc:getAmount() or 0
end

-- An open-top metal drum standing in the world (a rain collector).
function Core.isOpenDrum(o)
    if not Cfg.OpenDrums or not o or not o.getSprite then return false end
    if instanceof(o, "IsoWorldInventoryObject") or instanceof(o, "IsoMovingObject") then return false end
    local s = o:getSprite()
    local name = s and s:getName() or nil
    return name ~= nil and Cfg.OpenDrumTiles[name] ~= nil
end

-- A barrel tile standing in the world (not on a pallet). Open-top drums
-- count too: they keep their water on the same kind of companion object.
function Core.isLooseBarrel(o, open)
    if open == nil then open = Core.isOpenDrum(o) end
    if open then return true end
    if not Cfg.LooseBarrelsHoldLiquid or not o or not o.getSprite then return false end
    if instanceof(o, "IsoWorldInventoryObject") or instanceof(o, "IsoMovingObject") then return false end
    if Core.isBarrelSlotObject(o) or Core.isPalletObject(o) then return false end
    local s = o:getSprite()
    if not s then return false end
    local name = s:getName()
    if name and Cfg.LooseBarrelTiles[name] then return true end
    -- other tiles (e.g. from map mods) that pick up as one of the barrel items;
    -- burn barrels are fireplaces and never count
    if instanceof(o, "IsoFireplace") then return false end
    local item = Core.prop(s, "CustomItem")
    return item ~= nil and Cfg.LooseBarrelItems[item] == true
end

-- Vanilla barrels are already game entities, so their liquid lives on an
-- invisible companion object on the same square (like the pallet barrels).
function Core.looseCompanion(barrel)
    local sq = barrel and barrel:getSquare()
    if not sq then return nil end
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        local md = modData(o)
        if md and md.BP_looseBarrel then return o end
    end
    return nil
end

function Core.looseFluid(barrel)
    return Core.fluidOf(Core.looseCompanion(barrel))
end

function Core.isBarrelSlotObject(o)
    local md = modData(o)
    return md ~= nil and md.BP_barrelSlot ~= nil
end

-- slot number -> liquid-holding object, for the pallet's square
function Core.slotObjects(obj)
    local out = {}
    local sq = obj and obj:getSquare()
    if not sq then return out end
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        local md = modData(o)
        local s = md and tonumber(md.BP_barrelSlot)
        if s and not out[s] then out[s] = o end
    end
    return out
end

function Core.slotFluid(obj, slot)
    return Core.fluidOf(Core.slotObjects(obj)[slot])
end

function Core.slotAmount(obj, slot)
    local fc = Core.slotFluid(obj, slot)
    return fc and fc:getAmount() or 0
end

function Core.itemSlot(item)
    if not item or not item.getModData then return nil end
    return tonumber(item:getModData().BP_slot)
end

-- May this barrel item leave its pallet? Only when its own barrel is empty.
-- Unknown spot (a client that hasn't got the server's mod data) = let the
-- server decide.
function Core.barrelFree(obj, item)
    local slot = Core.barrelSlotOf(obj, item)
    if not slot then return true end
    return Core.slotAmount(obj, slot) <= 0.001
end

-- Which spot is this barrel in? The server mirrors item id -> spot on the
-- pallet (md.BP_slotIds) so clients know it too; the item's own mod data is
-- the server-side source.
function Core.barrelSlotOf(obj, item)
    if not item then return nil end
    local md = obj and modData(obj)
    if md and type(md.BP_slotIds) == "table" and item.getID then
        local s = tonumber(md.BP_slotIds[tostring(item:getID())])
        if s then return s end
    end
    return Core.itemSlot(item)
end

function Core.barrelFluid(obj, item)
    local slot = Core.barrelSlotOf(obj, item)
    return slot and Core.slotFluid(obj, slot) or nil, slot
end

-- Barrels on a pallet show their liquid in their name, e.g.
-- "Orange Barrel [Water 150 / 200 L]". The original name is kept in the
-- item's mod data and restored when the barrel leaves the pallet.
function Core.labelBarrel(obj, item)
    if not item or not item.setName or not item.getName then return end
    local fc = Core.barrelFluid(obj, item)
    if not fc then return end
    local md = item:getModData()
    md.BP_baseName = md.BP_baseName or item:getName()
    local want = md.BP_baseName .. " [" .. Core.liquidText(fc) .. "]"
    if item:getName() ~= want then item:setName(want) end
end

function Core.unlabelBarrel(item)
    if not item or not item.setName or not item.hasModData or not item:hasModData() then return end
    local md = item:getModData()
    if md.BP_baseName then
        item:setName(md.BP_baseName)
        md.BP_baseName = nil
    end
end

-- Weight the pallet is rated for with its current load (full count x item
-- weight), shown in the loot panel instead of the game's container cap.
function Core.weightCapacity(c)
    local ft = Core.contents(c)
    local m = Core.materialForType(ft)
    if not m then return nil end
    return math.ceil(m.capacity * Core.itemWeight(ft) - 0.0001)
end

-- Short description of the liquid in a spot, e.g. "Water 120 / 200 L".
function Core.liquidText(fc)
    if not fc then return "no liquid container" end
    local amt, cap = fc:getAmount(), fc:getCapacity()
    if amt <= 0.001 then return string.format("empty (%.0f L)", cap) end
    local name = "Liquid"
    if fc.getUiName then
        local n = fc:getUiName()
        if n then name = (tostring(n):gsub("%s*%b()$", "")) end
    end
    return string.format("%s %.0f / %.0f L", name, amt, cap)
end

function Core.stageFor(count, capacity)
    count = tonumber(count) or 0
    if count <= 0 then return 0 end
    if count >= capacity then return 4 end
    if capacity <= 1 then return 4 end
    return 1 + math.floor(3 * (count - 1) / (capacity - 1))
end

-- Overlay texture the object should currently show (nil = empty pallet).
function Core.overlayFor(obj)
    local md = modData(obj)
    if not md then return nil end
    local matId, count, cap
    if md.BP_mat then
        local m = Core.byId[md.BP_mat]
        if not m then return nil end
        if m.mix then
            if (tonumber(md.BP_count) or 0) <= 0 then return nil end
            local code = md.BP_slots
            if not code or #code ~= 4 or code == "xxxx" then
                if not md.BP_code then return nil end
                code = string.sub(md.BP_code .. "xxxx", 1, 4) -- before spots were assigned
            end
            return string.format(Cfg.MixTexture, code)
        end
        if m.perCount then
            local n = math.min(tonumber(md.BP_count) or 0, m.capacity)
            if n <= 0 then return nil end
            return string.format(Cfg.CountTexture, m.id, n)
        end
        matId, count, cap = Core.textureSet(m, md.BP_type), tonumber(md.BP_count) or 0, m.capacity
    elseif md.BulkPalletsType == "Plank" then -- 0.4.x save data, shown until migrated
        matId, count, cap = "Plank", tonumber(md.BulkPalletsCount) or 0, 100
    else
        return nil
    end
    local stage = Core.stageFor(count, cap)
    if stage == 0 then return nil end
    return string.format(Cfg.Texture, matId, stage)
end

local function currentOverlay(obj)
    if not obj.getOverlaySprite then return nil end
    local s = obj:getOverlaySprite()
    return s and s:getName() or nil
end

-- Make the object's overlay match its stored state. Overlays are applied
-- locally on every machine from the synced mod data (sync command +
-- LoadGridsquare), so nothing needs to be transmitted here.
function Core.applyVisual(obj)
    if not obj then return end
    local want = Core.overlayFor(obj)
    local cur = currentOverlay(obj)
    if cur == want then return end
    if not want then
        -- only clear overlays we own; never touch vanilla overlays
        if not cur or not string.find(cur, "BulkPallets", 1, true) then return end
    end
    obj:setOverlaySprite(want)
    local sq = obj:getSquare()
    if sq then sq:RecalcAllWithNeighbours(true) end
    Core.debug("overlay -> " .. tostring(want))
end

-- ------------------------------------------------------------------ player items

-- Heavy items (large stones) are only ever carried in both hands, so for
-- those "in your hands" is the normal place to take them from.
function Core.isHeavy(item)
    if not item then return false end
    if isForceDropHeavyItem then return isForceDropHeavyItem(item) == true end
    local m = Core.materialForType(item:getFullType())
    return m ~= nil and m.heavy == true
end

local function isFree(player, item)
    if item.isFavorite and item:isFavorite() then return false end
    if player:isEquipped(item) and not Core.isHeavy(item) then return false end
    if item.getAttachedSlot then
        local slot = item:getAttachedSlot()
        if slot and slot > -1 then return false end
    end
    return true
end

-- Items of `ft` the player can hand over: main inventory plus worn/held bags.
-- Skips favourited, equipped and hotbar items.
function Core.collectItems(player, ft, limit)
    local out = {}
    local function scan(container, depth)
        local items = container:getItems()
        for i = items:size() - 1, 0, -1 do
            if limit and #out >= limit then return end
            local it = items:get(i)
            if it:getFullType() == ft then
                if isFree(player, it) then table.insert(out, it) end
            elseif depth == 0 and it:IsInventoryContainer() then
                if player:isEquipped(it) then scan(it:getInventory(), 1) end
            end
        end
    end
    scan(player:getInventory(), 0)
    return out
end

function Core.countItems(player, ft)
    return #Core.collectItems(player, ft, nil)
end

return Core
