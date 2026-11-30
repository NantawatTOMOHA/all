-- Bulk Pallets - faster item transfers (every item, not just pallets).
-- Covers: loot panel / inventory transfers, drag and drop, Transfer All,
-- grabbing items off the floor and dropping items on the floor.
--
-- Each item takes at most Config.FastTransferTicks (default 10, about 5 items
-- a second). Anything vanilla already does faster keeps its vanilla time.
-- Multiplayer: vanilla B42 clients wait for the server to report the transfer
-- time (maxTime = -1), so that value is left alone here; the floor-drop
-- duration is also capped server side in BP_InstantShared.lua.
require "BulkPallets/BP_Config"
require "TimedActions/ISBaseTimedAction"

local BP = BulkPallets

local function cap()
    return tonumber(BP.Config.FastTransferTicks) or 10
end

local function speedUp(o)
    if type(o) ~= "table" then return o end
    local limit = cap()
    if o.maxTime and o.maxTime > limit then
        o.maxTime = limit
    end
    if o.queueList then
        for _, q in ipairs(o.queueList) do
            if q.time and q.time > limit then q.time = limit end
        end
    end
    return o
end

-- NEVER REPLACE A TIMED ACTION'S new(): in multiplayer the game sends an action
-- to the server by reading new()'s parameter names, and a wrapper hides them,
-- so the server rebuilt drops and pick-ups with no player or item in them.
-- The time is capped in adjustMaxTime instead (called when the action starts).
local function wrapTime(cls)
    if not cls then return end
    local orig = cls.adjustMaxTime or ISBaseTimedAction.adjustMaxTime
    cls.adjustMaxTime = function(self, maxTime)
        local t = orig(self, maxTime)
        local limit = cap()
        if type(t) == "number" and t > limit then t = limit end
        speedUp(self)
        return t
    end
end

local function patch()
    if not BP.option("FastTransfers") or BP.fastPatched then return end
    BP.fastPatched = true
    wrapTime(ISInventoryTransferAction)
    wrapTime(ISGrabItemAction)
    -- floor drops: capped in BP_InstantShared.lua (getDuration, both sides)
    -- the transfer action stretches its time by 1.5x in some cases on start
    if ISInventoryTransferAction and type(ISInventoryTransferAction.start) == "function" then
        local orig = ISInventoryTransferAction.start
        ISInventoryTransferAction.start = function(self, ...)
            local r = orig(self, ...)
            local limit = cap()
            if self.maxTime and self.maxTime > limit and self.action then
                self.maxTime = limit
                self.action:setTime(limit)
            end
            return r
        end
    end
    print("[BulkPallets] fast item transfers enabled (" .. cap() .. " ticks per item)")
end

Events.OnGameStart.Add(patch)
