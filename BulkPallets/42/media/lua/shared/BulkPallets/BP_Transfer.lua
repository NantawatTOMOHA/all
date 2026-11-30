-- Bulk Pallets - rules for moving items in/out of pallets through the normal
-- inventory UI (loot panel, proximity inventory, drag and drop, Transfer All).
-- Loaded on client and server: Build 42 validates transfers on both sides.
require "BulkPallets/BP_Core"

local BP = BulkPallets
local Core = BP.Core

-- Something moved in or out of a pallet container: update its stack visual.
function BP.onPalletChanged(c)
    local obj = Core.palletOf(c)
    if not obj then return end
    local sq = obj:getSquare()
    if not sq then return end
    if not isClient() and BP.Server then
        BP.Server.refresh(obj)
    elseif isClient() then
        local p = getPlayer()
        if p then sendClientCommand(p, BP.MODULE, "refresh", { x = sq:getX(), y = sq:getY(), z = sq:getZ() }) end
    end
end

local function patchTransfer()
    if BP.transferPatched or not ISInventoryTransferAction then return end
    BP.transferPatched = true
    local T = ISInventoryTransferAction

    local origValid = T.isValid
    T.isValid = function(self, ...)
        -- a barrel can't leave the pallet while it still holds liquid
        local src = self.srcContainer
        if Core.isPalletContainer(src) and self.item and BP.Config.FluidInBarrels then
            local m = Core.materialForType(self.item:getFullType())
            if m and m.mix then
                local obj = Core.palletOf(src)
                if obj and not Core.barrelFree(obj, self.item) then return false end
            end
        end
        local dest = self.destContainer
        if Core.isPalletContainer(dest) then
            Core.init()
            if not Core.canAccept(dest, self.item) then return false end
            if origValid(self, ...) then return true end
            -- vanilla refuses anything past the 100-weight container cap;
            -- pallets are limited by item count (checked above) instead
            local src = self.srcContainer
            return src ~= nil and src.contains ~= nil and src:contains(self.item)
        end
        return origValid(self, ...)
    end

    local function after(self)
        if Core.isPalletContainer(self.srcContainer) and self.item and self.item.getContainer
            and self.item:getContainer() ~= self.srcContainer then
            Core.unlabelBarrel(self.item)
        end
        if Core.isPalletContainer(self.srcContainer) then BP.onPalletChanged(self.srcContainer) end
        if Core.isPalletContainer(self.destContainer) then BP.onPalletChanged(self.destContainer) end
    end
    for _, name in ipairs({ "perform", "complete" }) do
        local orig = T[name]
        if type(orig) == "function" then
            T[name] = function(self, ...)
                local r = orig(self, ...)
                after(self)
                return r
            end
        end
    end
    Core.log("inventory transfer rules installed")
end

Events.OnGameStart.Add(patchTransfer)
if Events.OnServerStarted then Events.OnServerStarted.Add(patchTransfer) end
