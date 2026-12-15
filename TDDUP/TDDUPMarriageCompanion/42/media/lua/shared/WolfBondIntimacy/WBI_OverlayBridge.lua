require "WolfBondIntimacy/WBI_Config"
WolfBondIntimacy.Overlay = WolfBondIntimacy.Overlay or {}

local function scriptItemExists(fullType)
    if not fullType then return false end

    -- Avoid calling instanceItem() on invalid/old-B41 script items. In B42 this can
    -- throw a Java NPE and spam the console even when wrapped in pcall.
    local ok, result = pcall(function()
        if ScriptManager and ScriptManager.instance and ScriptManager.instance.FindItem then
            return ScriptManager.instance:FindItem(fullType)
        end
        return nil
    end)
    if ok and result then return true end

    ok, result = pcall(function()
        if ScriptManager and ScriptManager.instance and ScriptManager.instance.getItem then
            return ScriptManager.instance:getItem(fullType)
        end
        return nil
    end)
    if ok and result then return true end

    return false
end

function WolfBondIntimacy.Overlay.Apply(player, fullType)
    if not player or not fullType then return false end

    if not scriptItemExists(fullType) then
        print("[WolfBondIntimacy] overlay item unavailable before instanceItem: " .. tostring(fullType))
        return false
    end

    local ok, item = pcall(function() return instanceItem(fullType) end)
    if not ok or not item then
        print("[WolfBondIntimacy] overlay item failed: " .. tostring(fullType))
        return false
    end

    local bodyLocation = nil
    if item.getBodyLocation then
        local okBody, body = pcall(function() return item:getBodyLocation() end)
        if okBody then bodyLocation = body end
    end
    if not bodyLocation then
        print("[WolfBondIntimacy] overlay item has no body location: " .. tostring(fullType))
        return false
    end

    local okWear = pcall(function() player:setWornItem(bodyLocation, item) end)
    return okWear == true
end

function WolfBondIntimacy.Overlay.ClearMatching(player, prefix)
    if not player or not player.getWornItems then return end
    prefix = prefix or "Bukkake_Addon."
    local worn = player:getWornItems()
    if not worn then return end
    for i = worn:size() - 1, 0, -1 do
        local wornItem = worn:get(i)
        local item = wornItem and wornItem:getItem()
        if item and item.getFullType and string.find(item:getFullType(), prefix, 1, true) then
            local bodyLocation = nil
            if item.getBodyLocation then
                local okBody, body = pcall(function() return item:getBodyLocation() end)
                if okBody then bodyLocation = body end
            end
            if bodyLocation then
                pcall(function() player:setWornItem(bodyLocation, nil) end)
            end
        end
    end
end

return WolfBondIntimacy.Overlay
