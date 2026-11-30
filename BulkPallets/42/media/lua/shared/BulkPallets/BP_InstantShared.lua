-- Bulk Pallets - faster floor drops, server side too (ISDropWorldItemAction
-- lives in shared, so the server uses the same duration).
require "BulkPallets/BP_Config"
require "TimedActions/ISBaseTimedAction"

local function patch()
    local Cfg = BulkPallets.Config
    if not BulkPallets.option("FastTransfers") or BulkPallets.dropPatched then return end
    if not ISDropWorldItemAction or type(ISDropWorldItemAction.getDuration) ~= "function" then return end
    BulkPallets.dropPatched = true
    local orig = ISDropWorldItemAction.getDuration
    ISDropWorldItemAction.getDuration = function(self, ...)
        local limit = tonumber(Cfg.FastTransferTicks) or 10
        -- In multiplayer the server can rebuild this action before it has the
        -- player (character is nil). Vanilla's own timing would throw there, so
        -- answer with our time and leave the rest of the action to vanilla.
        if not self or not self.character or not self.item then return limit end
        local ok, t = pcall(orig, self, ...)
        if not ok then return limit end
        if t and t > limit then return limit end
        return t
    end
end

Events.OnGameStart.Add(patch)
if Events.OnServerStarted then Events.OnServerStarted.Add(patch) end

-- Liquid transfers (pouring between containers, filling/emptying barrels) run
-- FluidTransferSpeed times faster than vanilla. Patched on client and server:
-- in multiplayer the server builds the same timed action.
-- NEVER REPLACE A TIMED ACTION'S new(): in multiplayer the game sends an action
-- to the server by reading new()'s parameter names, so a wrapper with
-- different names (or "...") makes the server rebuild it with nothing in it.
-- The time is changed in adjustMaxTime instead, which every action calls when
-- it starts, on the client and the server alike.
local function wrapFluid(cls, key)
    if not cls or BulkPallets[key] then return end
    BulkPallets[key] = true
    local orig = cls.adjustMaxTime or ISBaseTimedAction.adjustMaxTime
    cls.adjustMaxTime = function(self, maxTime)
        local t = orig(self, maxTime)
        local speed = tonumber(BulkPallets.option("FluidTransferSpeed")) or 1
        if speed > 1 and type(t) == "number" and t > 1 then
            t = math.max(1, math.floor(t / speed + 0.5))
        end
        return t
    end
end

local function patchFluid()
    wrapFluid(ISFluidTransferAction, "fluidTransferPatched")
    wrapFluid(ISFluidEmptyAction, "fluidEmptyPatched")
end

Events.OnGameStart.Add(patchFluid)
if Events.OnServerStarted then Events.OnServerStarted.Add(patchFluid) end
