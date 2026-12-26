require "CamRecorderEscape"
require "ISUI/ISTextBox"
require "ISUI/ISInventoryPane"
require "ISUI/ISInventoryPaneContextMenu"
local function portable(item)
    local kind=item and item.getFullType and item:getFullType()
    return kind=="CamRecorder.VideoCameraPrototype" or kind=="CamRecorder.VideoCameraNormal" or kind=="CamRecorder.VideoCameraVHSPreview" or kind=="CamRecorder.VideoCameraVHSCPreview"
end
local function owned(player,container) return player and container and (container==player:getInventory() or container.isInCharacterInventory and container:isInCharacterInventory(player)) end
local function held(player,item) return player and (player:getPrimaryHandItem()==item or player:getSecondaryHandItem()==item) end
local function install()
    local A=ViewpointInvActions
    if A and not A.camRecorderMovePatched then
        local previous=A.move
        A.move=function(items,dest)
            local player=getSpecificPlayer(0);local remaining={}
            for _,item in ipairs(items) do
                if owned(player,dest) and item:getContainer()==dest and portable(item) and held(player,item) then A.unequip(item)
                else remaining[#remaining+1]=item end
            end
            if #remaining>0 then return previous(remaining,dest) end
        end
        A.camRecorderMovePatched=true
    end
end
local oldMouseUp=ISInventoryPane.onMouseUp
if oldMouseUp and not ISInventoryPane.camRecorderMovePatched then
    function ISInventoryPane:onMouseUp(x,y)
        local player=getSpecificPlayer(self.player or 0)
        if owned(player,self.inventory) and ISMouseDrag and ISMouseDrag.dragging then
            local seen={}
            for _,entry in ipairs(ISMouseDrag.dragging) do
                local item=entry.getFullType and entry or entry.items and entry.items[1]
                if portable(item) and not seen[item] and held(player,item) and item:getContainer()==self.inventory then
                    seen[item]=true;ISInventoryPaneContextMenu.onUnEquip({item},self.player or 0)
                end
            end
        end
        return oldMouseUp(self,x,y)
    end
    ISInventoryPane.camRecorderMovePatched=true
end
Events.OnGameStart.Add(install)
Events.OnTick.Add(function() if ViewpointInvActions and not ViewpointInvActions.camRecorderMovePatched then install() end end)
local function rename(card,playerNum)
    local player=getSpecificPlayer(playerNum);if not player or not player:getInventory():contains(card,true) then return end
    local dialog=ISTextBox:new(0,0,360,150,CamRecorderText("MemoryRename"),card:getName(),nil,function(_,button)
        if button.internal~="OK" or not player:getInventory():contains(card,true) then return end
        local name=tostring(button.parent.entry:getText() or ""):gsub("[%c]",""):gsub("^%s+",""):gsub("%s+$","")
        if name=="" then return end
        if #name>40 then if player.Say then player:Say(CamRecorderText("MemoryRenameLimit")) end;return end
        card:setName(name);card:setCustomName(true);card:syncItemFields()
        PZVideoMemoryItems.data(card).name=name
    end,playerNum)
    dialog:initialise();CamRecorderEscape.attach(dialog,CamRecorderEscape.cancelDialog);dialog:addToUIManager()
end
Events.OnFillInventoryObjectContextMenu.Add(function(playerNum,context,items)
    local seen={}
    for _,entry in ipairs(items) do
        local item=entry.getFullType and entry or entry.items and entry.items[1]
        if PZVideoMemoryItems.isCard(item) and not seen[item] then seen[item]=true;context:addOption(CamRecorderText("MemoryRename"),item,rename,playerNum) end
    end
end)
