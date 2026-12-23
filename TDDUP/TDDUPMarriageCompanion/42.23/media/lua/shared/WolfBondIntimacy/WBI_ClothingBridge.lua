require "WolfBondIntimacy/WBI_Config"
pcall(require, "TimedActions/ISBaseTimedAction")
pcall(require, "TimedActions/ISUnequipAction")
pcall(require, "TimedActions/ISWearClothing")
-- Build 42 logs failed requires even inside pcall. These optional globals are
-- checked before use below, so avoid loader noise for paths that may be absent
-- or not available yet during shared Lua initialization.

WolfBondIntimacy = WolfBondIntimacy or {}
WolfBondIntimacy.ClothingBridge = WolfBondIntimacy.ClothingBridge or {}
local M = WolfBondIntimacy.ClothingBridge

M.VERSION = "v1.0-hf60-b42-itembodylocation-sync-transaction"
M.actorStates = M.actorStates or {}

-- HF58: forward-declare the temporary redress watchdog. PrepareImmediate is
-- defined earlier in this module than the watchdog implementation; without this
-- declaration Lua resolves ensureWatchdog as a global nil at runtime.
local ensureWatchdog
local releaseWatchdogIfIdle

local function cfg() return WolfBondIntimacy and WolfBondIntimacy.Config or {} end

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback end
        return a, b, c
    end
    if cfg().AutoUndressDebug == true then
        print("[WolfBondIntimacy] clothing bridge " .. tostring(label) .. " failed: " .. tostring(a))
    end
    return fallback
end

local function log(msg)
    if cfg().AutoUndressDebug == true then print("[WolfBondIntimacy] clothing bridge: " .. tostring(msg)) end
end

local function actorKey(character)
    if not character then return "nil" end
    local v = safe("actor.online", function() if character.getOnlineID then return character:getOnlineID() end end, nil)
    if v ~= nil then return "online:" .. tostring(v) end
    v = safe("actor.id", function() if character.getID then return character:getID() end end, nil)
    if v ~= nil then return "id:" .. tostring(v) end
    return tostring(character)
end

local function isLocalActor(character)
    if not character then return false end

    -- p5g: do not trust getPlayerNum() alone.  WolfCompanion/Marriage spouse actors
    -- can report a player number-like value without having a real local timed-action
    -- queue.  Treat only the real getSpecificPlayer slots or explicit isLocalPlayer()
    -- as local.  Everyone else uses the immediate NPC/spouse clothing path.
    local ok, localPlayer = pcall(function()
        if character.isLocalPlayer then return character:isLocalPlayer() end
        return false
    end)
    if ok and localPlayer == true then return true end

    if getSpecificPlayer then
        for i = 0, 3 do
            local okPlayer, player = pcall(function() return getSpecificPlayer(i) end)
            if okPlayer and player and player == character then return true end
        end
    end
    return false
end

local function playerNum(character)
    if getSpecificPlayer then
        for i = 0, 3 do
            local okPlayer, player = pcall(function() return getSpecificPlayer(i) end)
            if okPlayer and player and player == character then return i end
        end
    end
    return 0
end

local function getFullType(item)
    return safe("item.fullType", function() if item and item.getFullType then return item:getFullType() end end, "") or ""
end

local function getItemId(item)
    return safe("item.id", function() if item and item.getID then return item:getID() end end, nil)
end

local function getBodyLocationRaw(item)
    local v = safe("item.bodyLocation", function() if item and item.getBodyLocation then return item:getBodyLocation() end end, nil)
    if v ~= nil and tostring(v) ~= "" then return v end
    v = safe("item.canBeEquipped", function() if item and item.canBeEquipped then return item:canBeEquipped() end end, nil)
    if v ~= nil and tostring(v) ~= "" then return v end
    return nil
end

local function bodyLocObject(location)
    if not location then return nil end
    if type(location) ~= "string" then return location end
    if ItemBodyLocation and ItemBodyLocation.get and ResourceLocation and ResourceLocation.of then
        local ok, loc = pcall(function() return ItemBodyLocation.get(ResourceLocation.of(location)) end)
        if ok and loc then return loc end
    end
    return nil
end

local function wornContains(character, item)
    if not character or not item or not character.getWornItems then return false end
    local okWorn, worn = pcall(function() return character:getWornItems() end)
    if not okWorn or not worn then return false end
    local size = tonumber(tostring(safe("worn.size.check", function() return worn:size() end, 0) or "0")) or 0
    for i=0,size-1 do
        local wi = safe("worn.get.check", function() return worn:get(i) end, nil)
        local current = wi and wi.getItem and safe("worn.item.check", function() return wi:getItem() end, nil) or wi
        if current == item then return true end
    end
    return false
end

local function removeWornItemSafe(character, item)
    if not character or not item then return false end
    if not wornContains(character, item) then return true end
    if character.removeWornItem then
        local ok = pcall(function() character:removeWornItem(item, false) end)
        if (not ok) then ok = pcall(function() character:removeWornItem(item) end) end
        if ok and not wornContains(character, item) then return true end
    end
    if character.getWornItems then
        local okWorn, worn = pcall(function() return character:getWornItems() end)
        if okWorn and worn and worn.remove then
            local ok = pcall(function() worn:remove(item) end)
            if ok and not wornContains(character, item) then return true end
        end
    end
    return not wornContains(character, item)
end

local function setWornSlotSafe(character, location, item)
    if not character or location == nil or not item then return false end
    if wornContains(character, item) then return true end
    local loc = bodyLocObject(location)
    if not loc then return false end
    if character.setWornItem then
        local ok = pcall(function() character:setWornItem(loc, item) end)
        if ok and wornContains(character, item) then return true end
    end
    if character.getWornItems then
        local okWorn, worn = pcall(function() return character:getWornItems() end)
        if okWorn and worn and worn.setItem then
            local ok = pcall(function() worn:setItem(loc, item) end)
            if ok and wornContains(character, item) then return true end
        end
    end
    return wornContains(character, item)
end

local function isHidden(item)
    return safe("item.hidden", function() if item and item.isHidden then return item:isHidden() end end, false) == true
end

local function isClothingOrBag(item)
    if not item then return false end
    if safe("item.IsClothing", function() if item.IsClothing then return item:IsClothing() end end, false) == true then return true end
    if safe("item.IsInventoryContainer", function() if item.IsInventoryContainer then return item:IsInventoryContainer() end end, false) == true then return true end
    local cat = tostring(safe("item.category", function() if item.getCategory then return item:getCategory() end end, "") or ""):lower()
    return cat == "clothing" or cat == "container"
end

local function isWolfOverlay(item)
    local ft = getFullType(item)
    return string.find(ft, "WolfBondCensor", 1, true) ~= nil
        or string.find(ft, "WolfBondIntimacyOverlay", 1, true) ~= nil
        or string.find(ft, "WolfRasTombPrivatePart.PenisFunctional", 1, true) ~= nil
end

local function shouldKeepByLocation(location)
    local text = tostring(location or ""):lower()
    if text == "" then return false end
    if cfg().AutoUndressKeepJewelry ~= false then
        if string.find(text, "ring", 1, true)
            or string.find(text, "neck", 1, true)
            or string.find(text, "ear", 1, true)
            or string.find(text, "wrist", 1, true) then
            return true
        end
    end
    if cfg().AutoUndressKeepShoes == true then
        if string.find(text, "shoe", 1, true) or string.find(text, "feet", 1, true) then return true end
    end
    return false
end

local function canAutoUndress(item)
    if not item then return false end
    if isHidden(item) then return false end
    if isWolfOverlay(item) then return false end
    if cfg().AutoUndressClothingOnly ~= false and not isClothingOrBag(item) then return false end
    local location = getBodyLocationRaw(item)
    if not location then return false end
    if shouldKeepByLocation(location) then return false end
    local md = item.getModData and item:getModData() or nil
    if md and md.WolfBondSceneFloorSession then return false end
    return true
end

local function getState(character)
    local key = actorKey(character)
    M.actorStates[key] = M.actorStates[key] or { character = character }
    M.actorStates[key].character = character
    return M.actorStates[key]
end

local function clearItemSession(item)
    if item and item.getModData then
        local md = item:getModData()
        md.WolfBondSceneFloorSession = nil
        md.WolfBondSceneOriginalSlot = nil
        md.WolfBondSceneHiddenOnly = nil
    end
end

local function markItemSession(item, sessionId, location, hiddenOnly)
    if item and item.getModData then
        local md = item:getModData()
        md.WolfBondSceneFloorSession = sessionId
        md.WolfBondSceneOriginalSlot = tostring(location or "")
        md.WolfBondSceneHiddenOnly = hiddenOnly == true
    end
end

local function getFloorContainer(character)
    if ISInventoryPage and ISInventoryPage.GetFloorContainer then
        local c = safe("floorContainer", function() return ISInventoryPage.GetFloorContainer(playerNum(character)) end, nil)
        if c then return c end
    end
    return nil
end

local function transferAction(character, item, source, dest, time)
    if not character or not item or not dest then return false end
    source = source or (item.getContainer and item:getContainer() or nil)
    if not source then return false end
    if source == dest then return true end
    if ISInventoryTransferUtil and ISInventoryTransferUtil.newInventoryTransferAction then
        local a = safe("newInventoryTransferAction", function()
            return ISInventoryTransferUtil.newInventoryTransferAction(character, item, source, dest, time or 50)
        end, nil)
        if a and ISTimedActionQueue then ISTimedActionQueue.add(a); return true end
    end
    if ISInventoryTransferAction and ISTimedActionQueue then
        local a = safe("ISInventoryTransferAction", function()
            return ISInventoryTransferAction:new(character, item, source, dest, time or 50)
        end, nil)
        if a then ISTimedActionQueue.add(a); return true end
    end
    return false
end

local function snapshotWorn(character)
    local out = {}
    if not character or not character.getWornItems then return out end
    local wornItems = safe("getWornItems", function() return character:getWornItems() end, nil)
    if not wornItems then return out end
    local size = tonumber(tostring(safe("worn.size", function() return wornItems:size() end, 0) or "0")) or 0
    for i = 0, size - 1 do
        local worn = safe("worn.get", function() return wornItems:get(i) end, nil)
        local item = nil
        if worn and worn.getItem then item = safe("worn.getItem", function() return worn:getItem() end, nil) else item = worn end
        if item and canAutoUndress(item) then
            local wornLocation = safe("worn.getLocation", function()
                if worn and worn.getLocation then return worn:getLocation() end
                return nil
            end, nil)
            out[#out + 1] = {
                item = item,
                itemId = getItemId(item),
                fullType = getFullType(item),
                bodyLocationRaw = wornLocation or getBodyLocationRaw(item),
                index = #out + 1,
                favorite = safe("favorite", function() if item.isFavorite then return item:isFavorite() end end, false) == true,
            }
        end
    end
    return out
end

local function findInventoryItemById(character, id)
    if not character or not id or not character.getInventory then return nil end
    local inv = character:getInventory()
    if not inv then return nil end
    local item = safe("inv.getItemById", function() if inv.getItemById then return inv:getItemById(id) end end, nil)
    if item then return item end
    item = safe("inv.getItemWithID", function() if inv.getItemWithID then return inv:getItemWithID(id) end end, nil)
    return item
end

local function squareData(character)
    local sq = character and character.getCurrentSquare and character:getCurrentSquare() or nil
    if not sq and character and character.getSquare then sq = character:getSquare() end
    if not sq then return nil end
    return { x = sq:getX(), y = sq:getY(), z = sq:getZ() }
end

local function findWorldItemById(itemId, centerData)
    if not itemId or not centerData or not getCell then return nil, nil end
    for dx = -1, 1 do
        for dy = -1, 1 do
            local sq = getCell():getGridSquare(centerData.x + dx, centerData.y + dy, centerData.z)
            if sq then
                local objs = sq:getWorldObjects()
                if objs then
                    for i = 0, objs:size() - 1 do
                        local obj = objs:get(i)
                        local item = obj and obj.getItem and obj:getItem() or nil
                        if item and getItemId(item) == itemId then return obj, item end
                    end
                end
            end
        end
    end
    return nil, nil
end

local function triggerClothingUpdated(character)
    -- B42.20.3 does not expose triggerEvent("OnClothingUpdated", character).
    -- Refresh the inventory/model directly instead of invoking an invalid Java overload.
    if ISInventoryPage then ISInventoryPage.renderDirty = true end
    if character and character.resetModelNextFrame then pcall(function() character:resetModelNextFrame() end)
    elseif character and character.resetModel then pcall(function() character:resetModel() end) end
end

local function actorHasAnySceneItemWorn(character, state)
    if not character or not state or not state.items then return false end
    for i = 1, #state.items do
        local e = state.items[i]
        local loc = bodyLocObject(e.bodyLocationRaw)
        local worn = safe("getWornItem", function() if character.getWornItem then return character:getWornItem(loc) end end, nil)
        if worn and getItemId(worn) == e.itemId then return true end
    end
    return false
end

function M.IsLocalActor(character)
    return isLocalActor(character)
end

function M.ResetActorState(character, reason)
    local state = getState(character)
    if state and state.items then
        for i = 1, #(state.items or {}) do clearItemSession(state.items[i].item) end
    end
    M.actorStates[actorKey(character)] = { character = character, resetReason = reason or "manual" }
    log("reset actor state " .. tostring(actorKey(character)) .. " reason=" .. tostring(reason))
    return true
end

local function resetIfStale(character)
    local state = getState(character)
    if state.active ~= true then return state end
    if state.restoreQueued == true and actorHasAnySceneItemWorn(character, state) then
        M.ResetActorState(character, "stale_already_redressed")
        return getState(character)
    end
    -- If the player manually put clothes back on after a broken restore, allow next scene.
    if actorHasAnySceneItemWorn(character, state) then
        M.ResetActorState(character, "manual_redress_detected")
        return getState(character)
    end
    return state
end

function M.ShouldUndress(options)
    if options and options.keepClothes == true then return false end
    if options and options.autoUndress == false then return false end
    if options and options.autoUndress == true then return true end
    return cfg().AutoUndressForScenes == true
end

function M.ShouldRedress(options)
    if options and options.autoRedress == false then return false end
    return cfg().AutoRedressAfterScenes == true
end

function M.BeginScene(character, options, action)
    if not M.ShouldUndress(options) or not character then return false end
    local state = resetIfStale(character)
    if state.active == true then return true end
    return false
end

function M.QueuePrepare(character, options, action)
    if not M.ShouldUndress(options) or not character or not ISTimedActionQueue or not ISBaseTimedAction then return false end
    local a = M.MakePrepareAction(character, options, action)
    if not a then return false end
    ISTimedActionQueue.add(a)
    return true
end

function M.QueueRestore(character, options)
    if not M.ShouldRedress(options or {}) or not character then return false end
    -- HF60: intimacy clothing no longer enters the timed-action queue. B42.20.3
    -- produced null call-frame failures when the zero-time prepare/redress actions
    -- were inserted around paired actions.
    return M.RestoreImmediate(character, options or {})
end

function M.RestoreNow(character, options)
    return M.QueueRestore(character, options or {})
end

function M.ForceRestore(character)
    return M.QueueRestore(character, { autoRedress = true, forceImmediateRedress = true })
end

function M.RestoreAllActive(options)
    local any = false
    for _, st in pairs(M.actorStates or {}) do
        if st and st.active and st.character then
            if M.RestoreImmediate(st.character, options or { autoRedress = true }) then any = true end
        end
    end
    return any
end

-- --------------------------------------------------------------------------
-- Non-local companion immediate path.
-- We do not queue floor transfers for the spouse/companion because their timed
-- action queue is not always processed like the local player queue. Instead,
-- hide the exact worn item references and restore those exact references later.
-- This fixes: spouse undresses once, fails to redress, then will not undress again.
-- --------------------------------------------------------------------------
function M.PrepareImmediate(character, options, action)
    if not M.ShouldUndress(options) or not character then return false end
    local state = resetIfStale(character)
    if state.active == true then return true end

    local snapshot = snapshotWorn(character)
    local sessionId = "WBScene:" .. tostring(getTimestampMs and getTimestampMs() or os.time()) .. ":" .. actorKey(character)
    state.active = true
    state.restoreQueued = false
    state.sessionId = sessionId
    state.squareData = squareData(character)
    state.items = snapshot
    state.character = character
    state.nonLocalImmediate = not isLocalActor(character)
    state.directImmediate = true
    state.startedMs = tonumber(getTimestampMs and getTimestampMs() or 0) or 0
    state.watchdogAfterMs = state.startedMs + 10000
    state.watchdogHardAfterMs = state.startedMs + 30000
    if character.getModData then
        local okMd, md = pcall(function() return character:getModData() end)
        if okMd and md then md.WolfBondScenePending = true end
    end
    if state.nonLocalImmediate == true and ensureWatchdog then pcall(ensureWatchdog) end

    local removed = {}
    for i = #snapshot, 1, -1 do
        local entry = snapshot[i]
        local item = entry.item
        if item then
            markItemSession(item, sessionId, entry.bodyLocationRaw, true)
            if removeWornItemSafe(character, item) then
                removed[#removed + 1] = entry
                if entry.favorite == true and item.setFavorite then pcall(function() item:setFavorite(false) end) end
            else
                print("[TDDUPIntimacyScene] clothing remove failed actor=" .. tostring(actorKey(character))
                    .. " item=" .. tostring(entry.fullType) .. " location=" .. tostring(entry.bodyLocationRaw))
                -- Transaction rollback: re-wear everything already removed.
                for r = #removed, 1, -1 do
                    local prior = removed[r]
                    setWornSlotSafe(character, prior.bodyLocationRaw, prior.item)
                    clearItemSession(prior.item)
                end
                clearItemSession(item)
                state.active = false
                state.items = nil
                state.sessionId = nil
                state.nonLocalImmediate = false
                state.directImmediate = false
                if character.getModData then
                    local okMd, md = pcall(function() return character:getModData() end)
                    if okMd and md then md.WolfBondScenePending = nil end
                end
                triggerClothingUpdated(character)
                releaseWatchdogIfIdle()
                return false
            end
        end
    end
    triggerClothingUpdated(character)
    print("[TDDUPIntimacyScene] clothing prepared actor=" .. tostring(actorKey(character))
        .. " items=" .. tostring(#snapshot) .. " local=" .. tostring(isLocalActor(character)))
    return true
end

function M.RestoreImmediate(character, options)
    if not character then return false end
    local state = getState(character)
    if not state or state.active ~= true then return false end
    if state.restoreQueued == true then return true end
    state.restoreQueued = true

    local items = state.items or {}
    table.sort(items, function(a, b) return (a.index or 0) < (b.index or 0) end)
    local allRestored = true
    for i = 1, #items do
        local entry = items[i]
        local item = entry.item or findInventoryItemById(character, entry.itemId)
        if not item then
            local _, worldItem = findWorldItemById(entry.itemId, state.squareData)
            item = worldItem
        end
        if item then
            if not setWornSlotSafe(character, entry.bodyLocationRaw, item) then
                allRestored = false
                print("[TDDUPIntimacyScene] clothing restore failed actor=" .. tostring(actorKey(character))
                    .. " item=" .. tostring(entry.fullType) .. " location=" .. tostring(entry.bodyLocationRaw))
            else
                if entry.favorite == true and item.setFavorite then pcall(function() item:setFavorite(true) end) end
                clearItemSession(item)
            end
        else
            allRestored = false
            print("[TDDUPIntimacyScene] clothing restore missing item actor=" .. tostring(actorKey(character))
                .. " item=" .. tostring(entry.fullType))
        end
    end

    state.restoreQueued = false
    if allRestored then
        state.active = false
        state.restored = true
        state.items = nil
        state.sessionId = nil
        state.nonLocalImmediate = false
        state.directImmediate = false
    end
    triggerClothingUpdated(character)
    print("[TDDUPIntimacyScene] clothing restore actor=" .. tostring(actorKey(character))
        .. " success=" .. tostring(allRestored) .. " items=" .. tostring(#items))
    releaseWatchdogIfIdle()
    return allRestored
end

-- --------------------------------------------------------------------------
-- Timed action: local-player TABAS-style unequip/transfer of exact items.
-- --------------------------------------------------------------------------
ISWolfBondSceneUndressQueueAction = ISBaseTimedAction and ISBaseTimedAction:derive("ISWolfBondSceneUndressQueueAction") or nil

if ISWolfBondSceneUndressQueueAction then
function ISWolfBondSceneUndressQueueAction:isValid() return self.character ~= nil end

function ISWolfBondSceneUndressQueueAction:start()
    local character = self.character
    if not isLocalActor(character) and cfg().AutoUndressImmediateForNonLocalActors ~= false then
        M.PrepareImmediate(character, self.options or {}, self.sourceAction)
        self:forceComplete()
        return
    end

    local state = resetIfStale(character)
    if state.active == true then self:forceComplete(); return end

    local snapshot = snapshotWorn(character)
    local sessionId = "WBScene:" .. tostring(getTimestampMs and getTimestampMs() or os.time()) .. ":" .. actorKey(character)
    state.active = true
    state.restoreQueued = false
    state.sessionId = sessionId
    state.squareData = squareData(character)
    state.items = snapshot
    state.character = character
    state.nonLocalImmediate = false

    local floorContainer = cfg().AutoUndressDropClothesToFloor ~= false and getFloorContainer(character) or nil
    self:beginAddingActions()
    local queued = 0
    for i = #snapshot, 1, -1 do
        local entry = snapshot[i]
        local item = entry.item
        if item then
            if entry.favorite == true and item.setFavorite then pcall(function() item:setFavorite(false) end) end
            markItemSession(item, sessionId, entry.bodyLocationRaw, false)
            if character.isEquippedClothing and character:isEquippedClothing(item) and ISUnequipAction then
                ISTimedActionQueue.add(ISUnequipAction:new(character, item, self.unequipTime or 45))
            elseif character.isEquipped and character:isEquipped(item) and ISUnequipAction then
                ISTimedActionQueue.add(ISUnequipAction:new(character, item, self.unequipTime or 45))
            end
            if floorContainer then
                local source = item.getContainer and item:getContainer() or nil
                if source and source ~= floorContainer then
                    transferAction(character, item, source, floorContainer, 25)
                    queued = queued + 1
                end
            end
        end
    end
    self:endAddingActions()
    log("queued local undress actor=" .. tostring(actorKey(character)) .. " items=" .. tostring(#snapshot) .. " transfers=" .. tostring(queued))
    triggerClothingUpdated(character)
    self:forceComplete()
end

function ISWolfBondSceneUndressQueueAction:perform() ISBaseTimedAction.perform(self) end

function ISWolfBondSceneUndressQueueAction:new(character, options, action)
    local o = ISBaseTimedAction.new(self, character)
    o.character = character
    o.options = options or {}
    o.sourceAction = action
    o.maxTime = 0
    o.unequipTime = tonumber(cfg().AutoUndressUnequipTime or 45) or 45
    return o
end
end

function M.MakePrepareAction(character, options, action)
    if not ISWolfBondSceneUndressQueueAction then return nil end
    return ISWolfBondSceneUndressQueueAction:new(character, options or {}, action)
end

-- --------------------------------------------------------------------------
-- Timed action: local-player grab/transfer exact items back and queue wear.
-- --------------------------------------------------------------------------
ISWolfBondSceneRedressQueueAction = ISBaseTimedAction and ISBaseTimedAction:derive("ISWolfBondSceneRedressQueueAction") or nil

if ISWolfBondSceneRedressQueueAction then
function ISWolfBondSceneRedressQueueAction:isValid() return self.character ~= nil end

function ISWolfBondSceneRedressQueueAction:start()
    local character = self.character
    if not isLocalActor(character) then
        M.RestoreImmediate(character, self.options or {})
        self:forceComplete()
        return
    end

    local state = getState(character)
    if not state or state.active ~= true or state.restoreQueued == true then self:forceComplete(); return end
    state.restoreQueued = true

    local inv = character.getInventory and character:getInventory() or nil
    if not inv then self:forceComplete(); return end

    self:beginAddingActions()
    local queued = 0
    local items = state.items or {}
    table.sort(items, function(a, b) return (a.index or 0) < (b.index or 0) end)
    for i = 1, #items do
        local entry = items[i]
        local item = entry.item or findInventoryItemById(character, entry.itemId)
        local worldObj, worldItem = nil, nil
        if not item then
            worldObj, worldItem = findWorldItemById(entry.itemId, state.squareData)
            item = worldItem
        end
        if item then
            local inInv = findInventoryItemById(character, entry.itemId) ~= nil
            if not inInv then
                local source = item.getContainer and item:getContainer() or nil
                if source then
                    transferAction(character, item, source, inv, 25)
                elseif worldObj and ISGrabItemAction then
                    ISTimedActionQueue.add(ISGrabItemAction:new(character, worldObj, 25))
                end
            end
            if ISWearClothing then
                ISTimedActionQueue.add(ISWearClothing:new(character, item))
                queued = queued + 1
            end
            if entry.favorite == true and item.setFavorite then pcall(function() item:setFavorite(true) end) end
            clearItemSession(item)
        end
    end
    self:endAddingActions()

    state.active = false
    state.restored = true
    state.items = nil
    state.sessionId = nil
    state.restoreQueued = false
    state.nonLocalImmediate = false

    log("queued local redress actor=" .. tostring(actorKey(character)) .. " queued=" .. tostring(queued))
    triggerClothingUpdated(character)
    self:forceComplete()
end

function ISWolfBondSceneRedressQueueAction:perform() ISBaseTimedAction.perform(self) end

function ISWolfBondSceneRedressQueueAction:new(character, options)
    local o = ISBaseTimedAction.new(self, character)
    o.character = character
    o.options = options or {}
    o.maxTime = 0
    return o
end
end

function M.MakeRestoreAction(character, options)
    if not ISWolfBondSceneRedressQueueAction then return nil end
    return ISWolfBondSceneRedressQueueAction:new(character, options or {})
end

local function actorStillInScene(character)
    if not character or not character.getModData then return false end
    local ok, md = pcall(function() return character:getModData() end)
    return ok and md and (md.WolfBondScene == true or md.WolfBondScenePending == true)
end

local watchdogRestoreNonLocal

local function hasPendingNonLocal()
    for _, st in pairs(M.actorStates or {}) do
        if st and st.active == true and st.nonLocalImmediate == true
            and st.character and st.restoreQueued ~= true then
            return true
        end
    end
    return false
end

ensureWatchdog = function()
    if M._watchdogHooked == true then return true end
    if not (Events and Events.OnTick and watchdogRestoreNonLocal) then return false end
    Events.OnTick.Add(watchdogRestoreNonLocal)
    M._watchdogHooked = true
    return true
end

releaseWatchdogIfIdle = function()
    if hasPendingNonLocal() then return false end
    if M._watchdogHooked == true and Events and Events.OnTick and Events.OnTick.Remove then
        pcall(function() Events.OnTick.Remove(watchdogRestoreNonLocal) end)
    end
    M._watchdogHooked = false
    return true
end

watchdogRestoreNonLocal = function()
    local now = tonumber(getTimestampMs and getTimestampMs() or 0) or 0
    for _, st in pairs(M.actorStates or {}) do
        if st and st.active == true and st.nonLocalImmediate == true and st.character and st.restoreQueued ~= true then
            local ready = (tonumber(st.watchdogAfterMs or 0) or 0) <= now
            local hardReady = (tonumber(st.watchdogHardAfterMs or 0) or 0) > 0
                and (tonumber(st.watchdogHardAfterMs or 0) or 0) <= now
            if hardReady or (ready and not actorStillInScene(st.character)) then
                M.RestoreImmediate(st.character, { autoRedress = true, watchdog = true, hardTimeout = hardReady })
            end
        end
    end
    releaseWatchdogIfIdle()
end

-- No permanent OnTick registration. It is activated only by immediate non-local undress.

function TDDUP_HF60_ForceRedress()
    local ok = M.RestoreAllActive({ autoRedress = true, forceImmediateRedress = true, manualRecovery = true })
    print("[TDDUP HF60 IntimacyScene] forceRedress=" .. tostring(ok))
    return ok
end

function TDDUP_HF60_IntimacySceneStatus()
    local active, immediate = 0, 0
    for _, st in pairs(M.actorStates or {}) do
        if st and st.active == true then
            active = active + 1
            if st.nonLocalImmediate == true then immediate = immediate + 1 end
        end
    end
    print("[TDDUP HF60 IntimacyScene] clothingVersion=" .. tostring(M.VERSION)
        .. " activeClothingStates=" .. tostring(active)
        .. " nonLocalImmediate=" .. tostring(immediate)
        .. " watchdogHooked=" .. tostring(M._watchdogHooked == true))
    return active
end

function M.PrintStatus() return TDDUP_HF60_IntimacySceneStatus() end
TDDUP_HF58_ForceRedress = TDDUP_HF60_ForceRedress
TDDUP_HF58_IntimacySceneStatus = TDDUP_HF60_IntimacySceneStatus

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function() M.RestoreAllActive({ autoRedress = true }) end)
end

print("[WolfBondIntimacyPlatform] clothing bridge loaded " .. tostring(M.VERSION) .. "; B42 ItemBodyLocation transactions + synchronous paired redress")
return M
