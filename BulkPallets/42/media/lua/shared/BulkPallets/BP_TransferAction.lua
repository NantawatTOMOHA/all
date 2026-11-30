-- Bulk Pallets - short "loading" action, one per item. The action provides the
-- walk, facing, animation and the progress bar over the player's head.
-- Loading or unloading several items queues one of these per item, so
-- stopping part way keeps every item already moved.
--
-- Build 42 runs timed actions on the server too: the server rebuilds this
-- action from its fields and calls complete() when it finishes, which is
-- where the item is moved (single player calls complete() locally). That is
-- why this file lives in shared/: the server has to know the action.
require "TimedActions/ISBaseTimedAction"
require "BulkPallets/BP_Core"

BulkPallets_TransferAction = ISBaseTimedAction:derive("BulkPallets_TransferAction")
local Action = BulkPallets_TransferAction

-- Is there still something for this trip to move? Checked before each item,
-- so the rest of the queue ends quietly once the pallet is full or empty, the
-- player runs out of the item, or (for "As Many As I Can Carry") is full.
function Action:isValid()
    local Core = BulkPallets.Core
    if self.square == nil or self.command == "bnoop" then return false end
    if self.command == "bpour" or self.command == "bfill" or self.command == "bempty" then
        local objects = self.square:getObjects()
        for i = 0, objects:size() - 1 do
            if Core.isLooseBarrel(objects:get(i)) then return true end
        end
        return false
    end
    local obj = Core.findPallet(self.square)
    if not obj then return false end
    local a = self.args or {}
    if self.command == "add" then
        if not a.ft or Core.countItems(self.character, a.ft) <= 0 then return false end
        local mat = Core.materialForType(a.ft)
        if mat and Core.count(obj) >= mat.capacity then return false end
        return true
    elseif self.command == "take" then
        local c = Core.containerOf(obj)
        if Core.isPalletContainer(c) then
            if c:getItems():isEmpty() then return false end
        elseif Core.count(obj) <= 0 then
            return false
        end
        if a.fit then
            local md = Core.getState(obj)
            local ft = a.ft or (md and md.BP_type)
            local inv = self.character:getInventory()
            if ft and inv:getCapacityWeight() + Core.itemWeight(ft) > self.character:getMaxWeight() then
                return false
            end
        end
        return true
    end
    return true
end

function Action:waitToStart()
    self.character:faceLocation(self.square:getX(), self.square:getY())
    return self.character:shouldBeTurning()
end

function Action:update()
    self.character:faceLocation(self.square:getX(), self.square:getY())
end

function Action:start()
    self:setActionAnim("Loot")
    self.character:SetVariable("LootPosition", "Low")
end

function Action:stop()
    ISBaseTimedAction.stop(self)
end

function Action:perform()
    -- removes the action from the queue and starts the next one
    ISBaseTimedAction.perform(self)
end

-- Runs on the server (multiplayer) or locally (single player).
function Action:complete()
    local BP = BulkPallets
    if BP.Server and BP.Server.handle then
        local ok, err = pcall(BP.Server.handle, self.character, self.command, self.args)
        if not ok then BP.Core.log("action '" .. tostring(self.command) .. "' failed: " .. tostring(err)) end
    end
    return true
end

function Action:getDuration()
    if self.character:isTimedActionInstant() then return 1 end
    return self.duration or 20
end

function Action:new(character, square, command, args, duration)
    local o = ISBaseTimedAction.new(self, character)
    o.character = character
    o.square = square
    o.command = command
    o.args = args
    o.duration = duration
    o.maxTime = o:getDuration()
    o.stopOnWalk = true
    o.stopOnRun = true
    return o
end
