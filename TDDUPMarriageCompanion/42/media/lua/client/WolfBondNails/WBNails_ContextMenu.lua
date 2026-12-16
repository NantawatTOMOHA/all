require "WolfBondNails/WBNails_Core"
require "TimedActions/ISWolfBondClipNails"
require "TimedActions/ISTimedActionQueue"
require "ISUI/ISInventoryPaneContextMenu"
require "ISUI/ISToolTip"

WolfBondNails.ContextMenu = WolfBondNails.ContextMenu or {}

local function wb_getActualItems(items)
    if ISInventoryPane and ISInventoryPane.getActualItems then
        return ISInventoryPane.getActualItems(items)
    end
    return items
end

local function wb_findTool(items)
    local actual = wb_getActualItems(items)
    if not actual then return nil end
    for _, item in ipairs(actual) do
        if WolfBondNails.isGroomingTool(item) then
            return item
        end
    end
    return nil
end

function WolfBondNails.ContextMenu.inspect(playerObj)
    local text = WolfBondNails.getInspectionText(playerObj)
    WolfBondNails.say(playerObj, text)
end

function WolfBondNails.ContextMenu.clip(playerObj, tool, target)
    if not playerObj or not tool then return end

    if ISInventoryPaneContextMenu and ISInventoryPaneContextMenu.transferIfNeeded then
        ISInventoryPaneContextMenu.transferIfNeeded(playerObj, tool)
    end

    ISTimedActionQueue.add(ISWolfBondClipNails:new(playerObj, tool, target))
end

function WolfBondNails.ContextMenu.onFillInventory(playerNum, context, items)
    local playerObj = getSpecificPlayer(playerNum)
    if not playerObj then return end

    local tool = wb_findTool(items)
    if not tool then return end

    local data = WolfBondNails.updateGrowth(playerObj)
    if not data then return end

    local parent = context:addOption(getText("ContextMenu_WBNails_NailCare"), playerObj, nil)
    parent.itemForTexture = tool

    local subMenu = ISContextMenu:getNew(context)
    context:addSubMenu(parent, subMenu)

    subMenu:addOption(getText("ContextMenu_WBNails_Inspect"), playerObj, WolfBondNails.ContextMenu.inspect)

    local fingerOption = subMenu:addOption(getText("ContextMenu_WBNails_ClipFingernails"), playerObj, WolfBondNails.ContextMenu.clip, tool, "finger")
    fingerOption.itemForTexture = tool
    if data.finger < 5 then
        fingerOption.notAvailable = true
        local tooltip = ISToolTip:new()
        tooltip:initialise()
        tooltip.description = getText("Tooltip_WBNails_FingernailsAlreadyTrimmed")
        fingerOption.toolTip = tooltip
    end

    local toeOption = subMenu:addOption(getText("ContextMenu_WBNails_ClipToenails"), playerObj, WolfBondNails.ContextMenu.clip, tool, "toe")
    toeOption.itemForTexture = tool
    if data.toe < 5 then
        toeOption.notAvailable = true
        local tooltip = ISToolTip:new()
        tooltip:initialise()
        tooltip.description = getText("Tooltip_WBNails_ToenailsAlreadyTrimmed")
        toeOption.toolTip = tooltip
    end
end

Events.OnFillInventoryObjectContextMenu.Add(WolfBondNails.ContextMenu.onFillInventory)
