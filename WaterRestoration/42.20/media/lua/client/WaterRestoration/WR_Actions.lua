require "WaterRestoration/WR_InteractionAction"
require "TimedActions/ISWearClothing"
require "TimedActions/ISTimedActionQueue"
require "TimedActions/ISEquipWeaponAction"
require "TimedActions/ISInventoryTransferUtil"

function WR.queueInteraction(character,target,command,duration)
    local blocked=WR.Power.block(command,target,WR.ClientState or {})
    if blocked then WR.showResult(character,blocked);return false end
    if not WR.canMaterials(character,target,command) then
        if WR.option("ResultMessages") then character:Say(WR.requirementsText(character,target,command)) end;return false
    end
    local toolType=WR.interactionTool(target,command)
    local tool
    if toolType then
        tool=WR.isValveRepair(target,command) and WR.weldingTools(character) or character:getInventory():getFirstTypeRecurse(toolType)
        if not tool then WR.showResult(character,toolType=="PipeWrench" and "NeedPipeWrench" or "NeedScrewdriver");return false end
        if tool:getContainer()~=character:getInventory() then
            ISTimedActionQueue.add(ISInventoryTransferUtil.newInventoryTransferAction(character,tool,tool:getContainer(),character:getInventory()))
        end
        if character:getPrimaryHandItem()~=tool then
            ISTimedActionQueue.add(ISEquipWeaponAction:new(character,tool,25,true,false))
        end
    end
    if WR.isValveRepair(target,command) and WR.option("RequireWeldingMask") then
        local _,mask=WR.weldingTools(character)
        if mask:getContainer()~=character:getInventory() then
            ISTimedActionQueue.add(ISInventoryTransferUtil.newInventoryTransferAction(character,mask,mask:getContainer(),character:getInventory()))
        end
        if character:getWornItem(mask:getBodyLocation())~=mask then ISTimedActionQueue.add(ISWearClothing:new(character,mask)) end
    end
    local action=WR_InteractionAction:new(character,target,command,(((WR.ClientState or {}).revisions or {})[target.id] or 0))
    action.tool=tool
    ISTimedActionQueue.add(action)
    return true
end

WR_ReadManualAction = ISBaseTimedAction:derive("WR_ReadManualAction")

function WR_ReadManualAction:isValid()
    return self.character and self.item and self.character:getInventory():contains(self.item)
end

function WR_ReadManualAction:start()
    self.item:setJobType(getText("ContextMenu_Read") .. " " .. self.item:getName())
    self.item:setJobDelta(0)
    self:setAnimVariable("ReadType", "book")
    self:setOverrideHandModels(nil, self.item)
    self:setActionAnim(CharacterActionAnims.Read)
    self.character:setReading(true)
    self.character:reportEvent("EventRead")
    WR.playSound(self.character, "OpenBook")
end

function WR_ReadManualAction:update()
    self.item:setJobDelta(self:getJobDelta())
end

function WR_ReadManualAction:stop()
    self.character:setReading(false)
    WR.playSound(self.character, "CloseBook")
    if self.item then self.item:setJobDelta(0) end
    ISBaseTimedAction.stop(self)
end

function WR_ReadManualAction:perform()
    self.character:setReading(false)
    WR.playSound(self.character, "CloseBook")
    self.item:setJobDelta(0)
    if isClient() then
        sendClientCommand("WR", "readManual", {})
    elseif WR.Server and WR.Server.handleCommand then
        WR.Server.handleCommand("readManual", self.character, {})
    end
    ISBaseTimedAction.perform(self)
end

function WR_ReadManualAction:new(character, item)
    local o = ISBaseTimedAction.new(self, character)
    o.character = character
    o.item = item
    o.stopOnWalk = true
    o.stopOnRun = true
    o.maxTime = WR.option("ManualReadTime")
    return o
end
