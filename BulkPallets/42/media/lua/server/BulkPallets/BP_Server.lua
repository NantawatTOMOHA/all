-- Bulk Pallets - authoritative logic.
-- Dedicated server: runs here, clients ask via sendClientCommand.
-- Single player: the client calls BulkPallets.Server.* directly.
require "BulkPallets/BP_Core"

if isClient() then return end

local BP = BulkPallets
local Core = BP.Core
local Cfg = BP.Config
local Server = {}
BP.Server = Server

local DATA_VERSION = 6 -- bump when the storage format changes

local function notify(player, text)
    if isServer() then
        sendServerCommand(player, BP.MODULE, "say", { text = text })
    else
        player:Say(text)
    end
end

local function refreshUI()
    if not isServer() and ISInventoryPage and ISInventoryPage.dirtyUI then
        ISInventoryPage.dirtyUI()
    end
end

local function createItem(ft)
    if not Core.materialForType(ft) then return nil end
    if instanceItem then return instanceItem(ft) end
    if InventoryItemFactory and InventoryItemFactory.CreateItem then return InventoryItemFactory.CreateItem(ft) end
    return nil
end

local function moveItem(item, from, to)
    from:Remove(item)
    if isServer() then sendRemoveItemFromContainer(from, item) end
    to:AddItem(item)
    if isServer() then sendAddItemToContainer(to, item) end
end

-- ------------------------------------------------------------------ registry
-- Squares holding pallet containers that the sweep keeps in sync.
local known = {}
local function remember(obj)
    local sq = obj:getSquare()
    if sq then known[sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ()] = { sq:getX(), sq:getY(), sq:getZ() } end
end

-- ------------------------------------------------------------------ container setup

-- Give the pallet its container (or convert an older one). Returns the container.
function Server.ensureContainer(obj)
    local c = Core.containerOf(obj)
    if c then
        if not Core.isPalletContainer(c) then
            -- 0.4.x/0.5.x pallets carry a leftover "crate" container; take it over
            local md = obj:getModData()
            if md.BulkPalletsType or md.BP_mat or md.BP_v or c:getItems():isEmpty() then
                c:setType(Core.CONTAINER_TYPE)
            else
                return nil -- someone else's container, leave it alone
            end
        end
    else
        c = ItemContainer.new(Core.CONTAINER_TYPE, obj:getSquare(), obj)
        obj:setContainer(c)
    end
    c:setExplored(true)
    remember(obj)
    return c
end

-- ------------------------------------------------------------------ barrel liquid
-- One liquid container per barrel (see BP_Core): an invisible object per
-- occupied spot carries a FluidContainer entity. Barrel items remember their
-- spot in item mod data (BP_slot).
local Fluid = {}
Server.Fluid = Fluid
local fluidWarned = false

local function warn(msg)
    if not fluidWarned then
        fluidWarned = true
        Core.log(msg)
    end
end

local function slotScript(slot)
    local sm = getScriptManager()
    if sm and sm.getGameEntityScript then return sm:getGameEntityScript("Base.BulkPallets_PalletBarrel" .. slot) end
    return nil
end

local function createSlotObject(obj, slot)
    local sq = obj:getSquare()
    local scr = slotScript(slot)
    if not sq or not scr or not IsoObject or not IsoObject.new or not GameEntityFactory or not GameEntityFactory.CreateIsoObjectEntity then
        warn("per-barrel liquid unavailable: entity script, IsoObject.new or GameEntityFactory missing")
        return nil
    end
    -- "" is the game's empty sprite: nothing is drawn, nothing is blocked
    local o = IsoObject.new(getCell(), sq, "")
    o:getModData().BP_barrelSlot = slot
    GameEntityFactory.CreateIsoObjectEntity(o, scr, true)
    local fc = Core.fluidOf(o)
    if not fc then
        warn("per-barrel liquid container could not be created")
        return nil
    end
    local litres = tonumber(Cfg.BarrelLitres) or 200
    if fc.setCapacity and fc.getCapacity and math.abs(fc:getCapacity() - litres) > 0.001 then fc:setCapacity(litres) end
    if sq.AddTileObject then sq:AddTileObject(o) else sq:AddSpecialObject(o) end
    if isServer() then o:transmitCompleteItemToClients() end
    Core.debug("barrel liquid container added, spot " .. slot)
    return o
end

local function removeSlotObject(o)
    local sq = o:getSquare()
    if sq then sq:transmitRemoveItemFromSquare(o) end
end

-- Remove the (now empty) 1.0.x shared container from the pallet, if the game
-- exposes a way to do that; otherwise it just stays empty.
local function dropShared(obj)
    local fc = Core.fluidOf(obj)
    if not fc or fc:getAmount() > 0.001 then return end
    if not (ComponentType and ComponentType.FluidContainer and obj.getComponent and obj.removeComponent) then return end
    local comp = obj:getComponent(ComponentType.FluidContainer)
    if comp then
        obj:removeComponent(comp)
        if isServer() then obj:transmitCompleteItemToClients() end
        Core.log("removed the old shared barrel liquid container")
    end
end

-- Loose barrels in the world get a liquid container on an invisible
-- companion object (the barrel itself is already a game entity and can't
-- take a second one). Open-top drums get a bigger one that collects rain.
local openDrums = {} -- "x,y,z" -> {x,y,z}, for the rain/sprite check

local function makeCompanion(sq, open)
    local sm = getScriptManager()
    local name = open and "Base.BulkPallets_OpenDrumWater" or "Base.BulkPallets_Barrel"
    local scr = sm and sm.getGameEntityScript and sm:getGameEntityScript(name) or nil
    if not sq or not scr or not IsoObject or not IsoObject.new or not GameEntityFactory or not GameEntityFactory.CreateIsoObjectEntity then
        warn("barrel liquid unavailable: entity script " .. name .. ", IsoObject.new or GameEntityFactory missing")
        return nil
    end
    -- An IsoThumpable, like a placed rain collector, so plumbing mods that look
    -- for collectors (LG Extended Plumbing, vanilla sink plumbing) see it too.
    -- It has no sprite, blocks nothing and can't be thumped or dismantled.
    local c = nil
    if Cfg.ThumpableCompanions and IsoThumpable and IsoThumpable.new then
        local ok, t = pcall(IsoThumpable.new, getCell(), sq, "", false, {})
        if not ok or not t then
            Cfg.ThumpableCompanions = false
            Core.log("barrel liquid: IsoThumpable unavailable, using plain objects (" .. tostring(t) .. ")")
        end
        if ok and t then
            c = t
            for _, call in ipairs({
                function() c:setIsThumpable(false) end,
                function() c:setBlockAllTheSquare(false) end,
                function() c:setCanPassThrough(true) end,
                function() c:setIsDismantable(false) end,
                function() c:setCanBarricade(false) end,
                function() c:setIsContainer(false) end,
            }) do pcall(call) end
        end
    end
    if not c then c = IsoObject.new(getCell(), sq, "") end
    local md = c:getModData()
    md.BP_looseBarrel = true
    if open then md.BP_openDrum = true end
    GameEntityFactory.CreateIsoObjectEntity(c, scr, true)
    local fc = Core.fluidOf(c)
    if not fc then
        warn("barrel liquid container could not be created")
        return nil
    end
    local litres = open and (tonumber(Cfg.OpenDrumLitres) or 800) or (tonumber(Cfg.LooseBarrelLitres) or 800)
    if fc.setCapacity and fc.getCapacity and math.abs(fc:getCapacity() - litres) > 0.001 then fc:setCapacity(litres) end
    if sq.AddTileObject then sq:AddTileObject(c) else sq:AddSpecialObject(c) end
    if isServer() then c:transmitCompleteItemToClients() end
    return c
end

local function rememberDrum(sq)
    openDrums[sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ()] = { sq:getX(), sq:getY(), sq:getZ() }
end

-- Multiplayer: the companion has no sprite and clients never get it, so the
-- server copies the barrel's liquid onto the barrel's own modData (which does
-- reach every client) and does every pour / fill / empty itself.
local function fluidTypeName(fc)
    local f = fc and fc.getPrimaryFluid and fc:getPrimaryFluid() or nil
    local t = f and f.getFluidType and f:getFluidType() or nil
    return t and tostring(t) or nil
end

function Fluid.mirror(barrel, comp)
    if not barrel or not barrel.getModData then return end
    comp = comp or Core.looseCompanion(barrel)
    local fc = Core.fluidOf(comp)
    if not fc then return end
    local md = barrel:getModData()
    local amt = math.floor(fc:getAmount() * 100 + 0.5) / 100
    local cap = fc:getCapacity()
    local text = Core.liquidText(fc)
    local ft = amt > 0.001 and fluidTypeName(fc) or nil
    if md.BP_liqA == amt and md.BP_liqC == cap and md.BP_liqText == text and md.BP_liqT == ft then return end
    md.BP_liqA, md.BP_liqC, md.BP_liqText, md.BP_liqT = amt, cap, text, ft
    if isServer() and barrel.transmitModData then barrel:transmitModData() end
end

-- A companion had to be made again (it went missing): put back what the
-- barrel's modData says was in it.
local function restoreLiquid(barrel, comp)
    local md = barrel:getModData()
    local amt, ft = tonumber(md.BP_liqA), md.BP_liqT
    local fc = Core.fluidOf(comp)
    if not fc or not amt or amt <= 0.001 or not ft or not FluidType or not fc.addFluid then return end
    local ok, t = pcall(function() return FluidType[ft] end)
    if not ok or not t then return end
    fc:addFluid(t, math.min(amt, fc:getCapacity()))
    if isServer() then comp:sync() end
    Core.log("barrel liquid restored: " .. amt .. " L " .. ft)
end

local looseKnown = {} -- "x,y,z" -> {x,y,z}: loose barrels the sweep keeps mirrored

local function canThump(comp)
    return Cfg.ThumpableCompanions and IsoThumpable ~= nil and not instanceof(comp, "IsoThumpable")
end

function Fluid.looseBarrel(o, prechecked, open, comp)
    if not prechecked then
        if not Core.isLooseBarrel(o) then return nil end
        open = Core.isOpenDrum(o)
        comp = Core.looseCompanion(o)
    end

    local sq = o:getSquare()
    if sq then
        looseKnown[sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ()] =
            { sq:getX(), sq:getY(), sq:getZ() }
    end
    if comp then
        local md = comp:getModData()
        if (open and not md.BP_openDrum) or canThump(comp) then
            -- an older companion: an open drum that got the small barrel container,
            -- or a plain object that plumbing mods can't see. Swap in a new one and
            -- keep the liquid.
            local new = makeCompanion(sq, open or md.BP_openDrum == true)
            if new and (instanceof(new, "IsoThumpable") or (open and not md.BP_openDrum)) then
                local from, to = Core.fluidOf(comp), Core.fluidOf(new)
                if from and to and from:getAmount() > 0.001 and FluidContainer and FluidContainer.Transfer then
                    FluidContainer.Transfer(from, to, math.min(from:getAmount(), to:getCapacity()))
                    if isServer() then new:sync() end
                end
                removeSlotObject(comp)
                comp, md = new, new:getModData()
                Core.debug("barrel liquid container replaced")
            elseif new then
                removeSlotObject(new)
            end
        end
        if not open and not md.BP_openDrum then
            -- closed barrels hold LooseBarrelLitres (raised to 800 L in 1.4.0)
            local fc = Core.fluidOf(comp)
            local litres = tonumber(Cfg.LooseBarrelLitres) or 800
            if fc and fc.setCapacity and fc:getCapacity() < litres - 0.001 then
                fc:setCapacity(litres)
                if isServer() then comp:sync() end
            end
        end
        if open and sq then rememberDrum(sq) end
        Fluid.mirror(o, comp)
        return comp
    end
    local made = makeCompanion(sq, open)
    if not made then return end
    if open and sq then rememberDrum(sq) end
    restoreLiquid(o, made)
    Fluid.mirror(o, made)
    return made
end

-- Keep every loaded barrel's shown amount current, whatever changed it
-- (plumbing mods drawing on it, sinks, rain).
function Fluid.sweepLoose()
    local cell = getCell()
    if not cell then return end
    for key, p in pairs(looseKnown) do
        local sq = cell:getGridSquare(p[1], p[2], p[3])
        local barrel = nil
        if sq then
            local objects = sq:getObjects()
            for i = 0, objects:size() - 1 do
                local o = objects:get(i)
                if Core.isLooseBarrel(o) then barrel = o break end
            end
        end
        if barrel then Fluid.mirror(barrel) else looseKnown[key] = nil end
    end
end

-- Open drums: show the "water inside" tile while they hold water, and top
-- them up with rain ourselves only if the game isn't filling them.
local function setDrumTile(o, name)
    if not name or not getSprite or not getSprite(name) then return end
    local s = o:getSprite()
    if s and s:getName() == name then return end
    o:setSprite(getSprite(name))
    if isServer() and o.transmitUpdatedSpriteToClients then o:transmitUpdatedSpriteToClients() end
    local sq = o:getSquare()
    if sq then sq:RecalcAllWithNeighbours(true) end
end

local function checkDrums(tenMinutes)
    local cell = getCell()
    if not cell then return end
    local raining = RainManager and RainManager.isRaining and RainManager.isRaining()
    local intensity = 1
    if raining and RainManager.getRainIntensity then intensity = RainManager.getRainIntensity() or 1 end
    for key, p in pairs(openDrums) do
        local sq = cell:getGridSquare(p[1], p[2], p[3])
        local drum, comp = nil, nil
        if sq then
            local objects = sq:getObjects()
            for i = 0, objects:size() - 1 do
                local o = objects:get(i)
                if Core.isOpenDrum(o) then drum = o end
                local md = o.hasModData and o:hasModData() and o:getModData() or nil
                if md and md.BP_openDrum then comp = o end
            end
        end
        if not drum or not comp then
            if not sq then openDrums[key] = nil end -- unloaded; picked up again on load
            if sq and not drum then openDrums[key] = nil end
        else
            local fc = Core.fluidOf(comp)
            if fc then
                local amt = fc:getAmount()
                local md = comp:getModData()
                if tenMinutes then
                    if raining and sq:isOutside() and amt < fc:getCapacity() - 0.001 then
                        -- the game fills rain collectors itself; only step in
                        -- if this drum didn't gain anything since last check
                        local last = tonumber(md.BP_lastRain)
                        if last and amt <= last + 0.001 and FluidType and FluidType.TaintedWater and fc.addFluid then
                            local add = math.min((tonumber(Cfg.OpenDrumBackupRain) or 5) * intensity, fc:getCapacity() - amt)
                            if add > 0.001 then
                                fc:addFluid(FluidType.TaintedWater, add)
                                if isServer() then comp:sync() end
                                amt = fc:getAmount()
                            end
                        end
                        md.BP_lastRain = amt
                    else
                        md.BP_lastRain = nil
                    end
                end
                local t = Cfg.OpenDrumTiles[drum:getSprite():getName()]
                if t then setDrumTile(drum, amt > 0.5 and t.wet or t.dry) end
                Fluid.mirror(drum, comp)
            end
        end
    end
end
Fluid.checkDrums = checkDrums

-- Drop an empty companion whose barrel is gone (picked up).
function Fluid.tidyLoose(sq, barrel, comp, prechecked)
    if not prechecked then
        local objects = sq:getObjects()
        barrel, comp = false, nil

        for i = 0, objects:size() - 1 do
            local o = objects:get(i)

            if Core.isLooseBarrel(o) then
                barrel = true
            end

            local md = o.hasModData and o:hasModData() and o:getModData() or nil
            if md and md.BP_looseBarrel then
                comp = o
            end
        end
    end

    if comp and not barrel and Core.fluidAmount(comp) <= 0.001 then
        removeSlotObject(comp)
    end
end

-- Pour liquid from the 1.0.x shared pallet container into the barrels.
local function migrateShared(obj, objs)
    local fc = Core.fluidOf(obj)
    if not fc or fc:getAmount() <= 0.001 then return end
    if not (FluidContainer and FluidContainer.Transfer) then return end
    for s = 1, 4 do
        local dst = Core.fluidOf(objs[s])
        if dst and fc:getAmount() > 0.001 then
            local room = dst:getCapacity() - dst:getAmount()
            if room > 0.001 then
                FluidContainer.Transfer(fc, dst, math.min(room, fc:getAmount()))
                if isServer() then objs[s]:sync() end
            end
        end
    end
    if isServer() then obj:sync() end
    Core.log(string.format("moved shared barrel liquid into the barrels (%.1f L left over)", fc:getAmount()))
    dropShared(obj)
end

-- Give every barrel a spot, make sure each occupied spot has its liquid
-- container and drop containers of spots that are empty and dry.
-- Returns the 4-letter layout code (or nil when there are no barrels).
function Fluid.sync(obj, c, mat)
    local objs = Core.slotObjects(obj)
    local barrels = {}
    if mat and mat.mix and c then
        local items = c:getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if Core.materialForType(it:getFullType()) == mat then table.insert(barrels, it) end
        end
    end
    local taken, layout = {}, { "x", "x", "x", "x" }
    local loose = {}
    for _, it in ipairs(barrels) do
        local slot = Core.itemSlot(it)
        if slot and slot >= 1 and slot <= 4 and not taken[slot] then
            taken[slot] = it
        else
            table.insert(loose, it)
        end
    end
    for _, it in ipairs(loose) do
        -- prefer a spot whose liquid is still waiting for a barrel
        local pick = nil
        for s = 1, 4 do
            if not taken[s] and Core.fluidOf(objs[s]) and Core.fluidOf(objs[s]):getAmount() > 0.001 then pick = s; break end
        end
        if not pick then
            for s = 1, 4 do if not taken[s] then pick = s; break end end
        end
        if not pick then break end
        taken[pick] = it
        it:getModData().BP_slot = pick
    end
    local ids = {}
    for s = 1, 4 do
        local it = taken[s]
        if it then
            if it.getID then ids[tostring(it:getID())] = s end
            layout[s] = (mat.codes and mat.codes[it:getFullType()]) or "M"
            if Cfg.FluidInBarrels and not objs[s] then objs[s] = createSlotObject(obj, s) end
        elseif objs[s] and Core.fluidAmount(objs[s]) <= 0.001 then
            removeSlotObject(objs[s])
            objs[s] = nil
        end
    end
    migrateShared(obj, objs)
    if #barrels == 0 then return nil, nil end
    return table.concat(layout), ids
end

-- Recompute the mirror from the real contents, update the look, tell clients.
function Server.refresh(obj, force)
    local c = Core.containerOf(obj)
    local md = obj:getModData()
    local ft, n, code = nil, 0, nil
    if Core.isPalletContainer(c) then
        local _
        ft, n, _, code = Core.contents(c)
    end
    local mat = Core.materialForType(ft)
    local newMat = (n > 0 and mat) and mat.id or nil
    local newFt = (n > 0) and ft or nil
    local newN = (n > 0) and n or nil
    local newCode = (n > 0) and code or nil
    local newSlots, newIds = nil, nil
    local hasSlots = false
    for _ in pairs(Core.slotObjects(obj)) do hasSlots = true end
    if (mat and mat.mix) or md.BP_slots or hasSlots or Core.fluidAmount(obj) > 0.001 then
        newSlots, newIds = Fluid.sync(obj, c, (n > 0) and mat or nil)
    end
    local idKey = ""
    if newIds then
        local keys = {}
        for k, v in pairs(newIds) do table.insert(keys, k .. "=" .. v) end
        table.sort(keys)
        idKey = table.concat(keys, ",")
    end
    local idsChanged = (md.BP_slotKey or "") ~= idKey
    md.BP_slotIds, md.BP_slotKey = newIds, (idKey ~= "" and idKey or nil)
    local changed = force or idsChanged or md.BP_mat ~= newMat or md.BP_type ~= newFt or md.BP_count ~= newN or md.BP_code ~= newCode or md.BP_slots ~= newSlots
    md.BP_mat, md.BP_type, md.BP_count, md.BP_code, md.BP_slots = newMat, newFt, newN, newCode, newSlots
    Core.applyVisual(obj)
    if changed and isServer() then
        obj:transmitModData()
        local sq = obj:getSquare()
        sendServerCommand(BP.MODULE, "sync", {
            x = sq:getX(), y = sq:getY(), z = sq:getZ(),
            mat = md.BP_mat, ft = md.BP_type, count = md.BP_count, code = md.BP_code, slots = md.BP_slots, slotIds = md.BP_slotIds, container = Core.isPalletContainer(c),
        })
    end
    return changed
end

-- Bring any older save format up to date. Safe to call repeatedly.
function Server.migrate(obj)
    local md = obj:getModData()
    if md.BP_v == DATA_VERSION then return end
    local legacyPlank = md.BulkPalletsType == "Plank"
    local counter = tonumber(md.BP_count) or 0
    local counterType = md.BP_type
    local c = Server.ensureContainer(obj)
    if not c then return end
    -- 0.5.x stored a number instead of items: turn it back into items
    if not legacyPlank and counter > 0 and counterType then
        local _, have = Core.contents(c)
        for _ = 1, counter - have do
            local it = createItem(counterType)
            if not it then break end
            c:AddItem(it)
            if isServer() then sendAddItemToContainer(c, it) end
        end
        Core.log("migrated 0.5 pallet: " .. counter .. " x " .. counterType)
    end
    if legacyPlank then Core.log("migrated 0.4 pallet") end
    md.BulkPalletsType, md.BulkPalletsStage, md.BulkPalletsCount = nil, nil, nil
    md.BulkPalletsVersion, md.BulkPalletsVisualVersion, md.BulkPalletsContainerConfigured = nil, nil, nil
    md.BP_v = DATA_VERSION
    Server.refresh(obj, true)
end

-- Called for every pallet-looking object when its square loads / is placed.
function Server.prepare(obj)
    if not obj then return end
    local isOurs = Core.getState(obj) or Core.isLegacy(obj) or Core.isPalletContainer(Core.containerOf(obj))
    if not isOurs and not (Cfg.ContainerOnAllPallets and Core.isPalletObject(obj)) then return end
    Server.migrate(obj)
    if Core.isPalletContainer(Core.containerOf(obj)) then remember(obj) end
end

-- ------------------------------------------------------------------ player actions

function Server.add(player, obj, args)
    local ft = args.ft
    local mat = Core.materialForType(ft)
    if not mat or mat.retired then return notify(player, "That can't be stacked on a pallet.") end
    local c = Server.ensureContainer(obj)
    if not c then return notify(player, "Something else is stored here.") end
    local curFt, count, total = Core.contents(c)
    if total > count or not Core.sameLoad(curFt, ft) then
        return notify(player, "This pallet already holds " .. Core.itemName(curFt) .. ".")
    end
    local room = mat.capacity - count
    if room <= 0 then return notify(player, "The pallet is full.") end
    local want = math.min(math.max(1, math.floor(tonumber(args.n) or 1)), room)
    local items = Core.collectItems(player, ft, want)
    if #items == 0 then return notify(player, "You don't have any " .. Core.itemName(ft) .. ".") end
    local handsChanged = false
    for _, it in ipairs(items) do
        if player:isEquipped(it) then
            -- a heavy item (large stone) comes straight out of the hands
            if player:getPrimaryHandItem() == it then player:setPrimaryHandItem(nil) end
            if player:getSecondaryHandItem() == it then player:setSecondaryHandItem(nil) end
            handsChanged = true
        end
        moveItem(it, it:getContainer(), c)
    end
    if handsChanged and isServer() and sendEquip then sendEquip(player) end
    Server.refresh(obj)
    refreshUI()
end

function Server.take(player, obj, args)
    local c = Core.containerOf(obj)
    local ft, count = nil, 0
    if Core.isPalletContainer(c) then ft, count = Core.contents(c) end
    if count <= 0 then return notify(player, "The pallet is empty.") end
    local n = math.min(math.max(1, math.floor(tonumber(args.n) or 1)), count)
    local mat = Core.materialForType(ft)
    local mixFluid = mat and mat.mix and Cfg.FluidInBarrels
    if mixFluid then
        Server.refresh(obj) -- make sure every barrel has its spot
        local free = 0
        local all = c:getItems()
        for i = 0, all:size() - 1 do
            if Core.barrelFree(obj, all:get(i)) then free = free + 1 end
        end
        if free <= 0 then return notify(player, "I need to empty the barrels first.") end
        n = math.min(n, free)
    end
    local heavy = mat and mat.heavy
    if heavy then
        -- carried in both hands like vanilla heavy items: one at a time
        local p1, p2 = player:getPrimaryHandItem(), player:getSecondaryHandItem()
        if (p1 and Core.isHeavy(p1)) or (p2 and Core.isHeavy(p2)) then
            return notify(player, "My hands are full.")
        end
        n = 1
    end
    if args.fit and not heavy then
        local free = player:getMaxWeight() - player:getInventory():getCapacityWeight()
        n = math.min(n, math.floor(free / Core.itemWeight(ft)))
        if n <= 0 then return notify(player, "You can't carry any more.") end
    end
    local inv = player:getInventory()
    local items = c:getItems()
    local moved = 0
    for i = items:size() - 1, 0, -1 do
        if moved >= n then break end
        local it = items:get(i)
        local t = it:getFullType()
        if ((args.ft and t == args.ft) or (not args.ft and Core.sameLoad(ft, t))) and (not mixFluid or Core.barrelFree(obj, it)) then
            moveItem(it, c, inv)
            Core.unlabelBarrel(it)
            if heavy then
                player:setPrimaryHandItem(it)
                player:setSecondaryHandItem(it)
                if isServer() and sendEquip then sendEquip(player) end
            end
            moved = moved + 1
        end
    end
    Server.refresh(obj)
    refreshUI()
end

-- Pour liquid between a can on the pallet and a container the player
-- carries (the game's own liquid window only works on carried items).
local function findItem(container, id)
    if not container or not id then return nil end
    local items = container:getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if it.getID and it:getID() == id then return it end
    end
    return nil
end

function Server.pour(player, obj, args)
    local c = Core.containerOf(obj)
    if not Core.isPalletContainer(c) then return end
    local inv = player:getInventory()
    local function resolve(ref)
        if type(ref) ~= "table" then return nil end
        return findItem(ref.kind == "pallet" and c or inv, tonumber(ref.id))
    end
    local src, dst = resolve(args.src), resolve(args.dst)
    local sfc = src and src.getFluidContainer and src:getFluidContainer()
    local dfc = dst and dst.getFluidContainer and dst:getFluidContainer()
    if not sfc or not dfc then return notify(player, "I can't pour that.") end
    if FluidContainer and FluidContainer.CanTransfer and not FluidContainer.CanTransfer(sfc, dfc) then
        return notify(player, "Those liquids don't mix.")
    end
    local amt = math.min(tonumber(args.amount) or sfc:getAmount(), sfc:getAmount(), dfc:getCapacity() - dfc:getAmount())
    if amt <= 0.001 then return end
    FluidContainer.Transfer(sfc, dfc, amt)
    if isServer() then
        if src.syncItemFields then src:syncItemFields() end
        if dst.syncItemFields then dst:syncItemFields() end
    end
    refreshUI()
end

-- Pour a carried container into a loose barrel, fill one from it, or empty
-- the barrel. Runs on the server (multiplayer) or locally (single player).
function Server.barrelLiquid(player, args, command)
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
    local sq = x and y and z and getCell():getGridSquare(x, y, z) or nil
    if not sq then return end
    local barrel = nil
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if Core.isLooseBarrel(o) then barrel = o end
    end
    if not barrel then return notify(player, "There's no barrel there.") end
    local dx, dy = player:getX() - (x + 0.5), player:getY() - (y + 0.5)
    if math.abs(player:getZ() - z) > 0.6 or (dx * dx + dy * dy) > Cfg.MaxUseDistance * Cfg.MaxUseDistance then
        return notify(player, "I need to be next to the barrel.")
    end
    Fluid.looseBarrel(barrel)
    local comp = Core.looseCompanion(barrel)
    local bfc = Core.fluidOf(comp)
    if not bfc then return notify(player, "This barrel can't hold liquid right now.") end
    local item = nil
    if command == "bempty" then
        if bfc.Empty then bfc:Empty()
        elseif bfc.removeFluid then bfc:removeFluid(bfc:getAmount()) end
    else
        local inv = player:getInventory()
        local id = tonumber(args.id)
        item = findItem(inv, id)
        if not item and id and inv.getItemWithIDRecursiv then
            -- a container inside a bag
            local ok, r = pcall(function() return inv:getItemWithIDRecursiv(id) end)
            if ok then item = r end
        end
        local ifc = item and item.getFluidContainer and item:getFluidContainer() or nil
        if not ifc then return notify(player, "I can't pour that.") end
        local from, to = ifc, bfc
        if command == "bfill" then from, to = bfc, ifc end
        if FluidContainer.CanTransfer and not FluidContainer.CanTransfer(from, to) then
            return notify(player, "Those liquids don't mix.")
        end
        local amt = math.min(tonumber(args.amount) or from:getAmount(), from:getAmount(), to:getCapacity() - to:getAmount())
        if amt <= 0.001 then return end
        FluidContainer.Transfer(from, to, amt)
        if isServer() then
            if item.syncItemFields then item:syncItemFields() end
            if sendItemStats then pcall(sendItemStats, item) end
        end
    end
    if isServer() then comp:sync() end
    Fluid.mirror(barrel, comp)
    refreshUI()
end

local function locate(player, args, quiet)
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
    if not x or not y or not z then return nil end
    local sq = getCell():getGridSquare(x, y, z)
    if not sq then return nil end
    if player then
        local dx = player:getX() - (x + 0.5)
        local dy = player:getY() - (y + 0.5)
        if math.abs(player:getZ() - z) > 0.6 or (dx * dx + dy * dy) > Cfg.MaxUseDistance * Cfg.MaxUseDistance then
            if not quiet then notify(player, "I need to be next to the pallet.") end
            return nil
        end
    end
    local obj = Core.findPallet(sq)
    if not obj and not quiet then notify(player, "There's no pallet there.") end
    return obj
end

function Server.handle(player, command, args)
    if not player or type(args) ~= "table" then return end
    Core.init()
    if command == "refresh" or command == "init" then
        local obj = locate(nil, args, true)
        if obj then
            Server.migrate(obj)
            Server.ensureContainer(obj)
            Server.refresh(obj, command == "init")
        end
        return
    end
    if command == "bpour" or command == "bfill" or command == "bempty" then
        return Server.barrelLiquid(player, args, command)
    end
    if command == "barrel" then
        -- a loose barrel whose liquid container is missing (placed before
        -- the mod, or a tile that loaded before we saw it)
        local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
        local sq = x and y and z and getCell():getGridSquare(x, y, z) or nil
        if not sq then return end
        local objects = sq:getObjects()
        for i = 0, objects:size() - 1 do
            local o = objects:get(i)
            if Core.isLooseBarrel(o) then Fluid.looseBarrel(o) end
        end
        return
    end
    local obj = locate(player, args)
    if not obj then return end
    Server.migrate(obj)
    if command == "add" then
        Server.add(player, obj, args)
    elseif command == "take" then
        Server.take(player, obj, args)
    elseif command == "pour" then
        Server.pour(player, obj, args)
    end
end

-- ------------------------------------------------------------------ events

Events.OnClientCommand.Add(function(module, command, player, args)
    if module ~= BP.MODULE then return end
    local ok, err = pcall(Server.handle, player, command, args)
    if not ok then Core.log("command '" .. tostring(command) .. "' failed: " .. tostring(err)) end
end)

Events.LoadGridsquare.Add(function(sq)
    if not sq then return end
    local objects = sq:getObjects()
    if not objects then return end
    local objectCount = objects:size()
    if objectCount <= 0 then return end

    local needsLoose = Cfg.LooseBarrelsHoldLiquid or Cfg.OpenDrums
    local barrels = nil -- allocate only on squares that actually contain a loose barrel
    local looseCompanion = nil

    -- Pass 1: inspect each square object once. Reuse the one ModData read instead of
    -- calling Core.getState/Core.isLegacy (which each read ModData again).
    for i = 0, objectCount - 1 do
        local o = objects:get(i)
        if o then
            local pallet = Core.isPalletObject(o)
            local md = nil
            if needsLoose or not pallet then
                md = o.hasModData and o:hasModData() and o:getModData() or nil
            end

            -- Discover an existing loose-barrel companion only when that feature is enabled.
            if needsLoose and md and md.BP_looseBarrel then
                looseCompanion = o
            end

            -- Preserve pallet initialization, including legacy and already-initialized objects.
            if pallet or (md and (md.BP_mat or md.BulkPalletsType ~= nil)) then
                Core.init()
                Server.prepare(o)

            elseif needsLoose then
                local open = Core.isOpenDrum(o)
                if open or (Cfg.LooseBarrelsHoldLiquid and Core.isLooseBarrel(o, open)) then
                    if barrels == nil then barrels = {} end
                    barrels[#barrels + 1] = { object = o, open = open }
                end
            end
        end
    end

    local barrelCount = barrels and #barrels or 0
    if barrelCount > 0 then
        -- Pass 2: process barrels using the discovered companion.
        local comp = looseCompanion
        for i = 1, barrelCount do
            local entry = barrels[i]
            comp = Fluid.looseBarrel(entry.object, true, entry.open, comp) or comp
        end
    end

    -- No barrel or companion means there is nothing to tidy on this square.
    if needsLoose and (barrelCount > 0 or looseCompanion ~= nil) then
        Fluid.tidyLoose(sq, barrelCount > 0, looseCompanion, true)
    end
end)

if Events.OnObjectAdded then
    Events.OnObjectAdded.Add(function(obj)
        if obj and Core.isPalletObject(obj) then
            Core.init()
            Server.prepare(obj)
        elseif obj and Core.isLooseBarrel(obj) then
            Fluid.looseBarrel(obj)
        end
    end)
end

Events.EveryTenMinutes.Add(function()
    if Cfg.OpenDrums then checkDrums(true) end
end)

-- Items moved through the loot window don't go through our commands; this
-- sweep keeps the visible stack in step with the real contents.
local minutes = 0
Events.EveryOneMinute.Add(function()
    minutes = minutes + 1
    if minutes < Cfg.SweepEveryMinutes then return end
    minutes = 0
    local cell = getCell()
    if not cell then return end
    if Cfg.OpenDrums then checkDrums(false) end
    Fluid.sweepLoose()
    for key, p in pairs(known) do
        local sq = cell:getGridSquare(p[1], p[2], p[3])
        local obj = sq and Core.findPallet(sq) or nil
        if obj and Core.isPalletContainer(Core.containerOf(obj)) then
            Server.refresh(obj)
        else
            known[key] = nil
        end
    end
end)

Core.log("v" .. BP.VERSION .. " server logic loaded")
