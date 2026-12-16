require "WolfBondNails/WBNails_Core"
require "ISUI/ISInventoryPaneContextMenu"

WolfBondNails.ClothingGuard = WolfBondNails.ClothingGuard or {}
WolfBondNails.ClothingGuard.removing = false

function WolfBondNails.ClothingGuard.blockMessage(playerObj)
    WolfBondNails.say(playerObj, getText("IGUI_WBNails_GlovesBlocked"))
end

function WolfBondNails.ClothingGuard.removeBlockedGloves(playerObj)
    if not playerObj or WolfBondNails.ClothingGuard.removing then return end

    local gloves = WolfBondNails.getHandsItem(playerObj)
    if not gloves then return end
    if not WolfBondNails.shouldBlockGloves(playerObj, gloves) then return end

    WolfBondNails.ClothingGuard.removing = true
    playerObj:removeWornItem(gloves, false)
    if syncVisuals then syncVisuals(playerObj) end
    triggerEvent("OnClothingUpdated", playerObj)
    WolfBondNails.ClothingGuard.blockMessage(playerObj)
    WolfBondNails.ClothingGuard.removing = false
end

function WolfBondNails.ClothingGuard.onClothingUpdated(playerObj)
    WolfBondNails.ClothingGuard.removeBlockedGloves(playerObj)
end

Events.OnClothingUpdated.Add(WolfBondNails.ClothingGuard.onClothingUpdated)

-- Prevent glove equip from the normal inventory wear path.
if ISInventoryPaneContextMenu and ISInventoryPaneContextMenu.wearItem and not WolfBondNails.ClothingGuard._patchedWearItem then
    WolfBondNails.ClothingGuard._patchedWearItem = true
    WolfBondNails.ClothingGuard._originalWearItem = ISInventoryPaneContextMenu.wearItem

    ISInventoryPaneContextMenu.wearItem = function(item, playerNum)
        local playerObj = getSpecificPlayer(playerNum)
        if playerObj and item and WolfBondNails.shouldBlockGloves(playerObj, item) then
            WolfBondNails.ClothingGuard.blockMessage(playerObj)
            return
        end
        return WolfBondNails.ClothingGuard._originalWearItem(item, playerNum)
    end
end

function WolfBondNails.ClothingGuard.everyTenMinutes()
    WolfBondNails.forEachLocalPlayer(function(playerObj)
        WolfBondNails.ClothingGuard.removeBlockedGloves(playerObj)
    end)
end

Events.EveryTenMinutes.Add(WolfBondNails.ClothingGuard.everyTenMinutes)
