BridgeEquipRunningCompat = BridgeEquipRunningCompat or {}

local function log(text)
    if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeEquipRunning] " .. tostring(text)) end
end

local function idMatches(id)
    id = tostring(id):lower()
    if id:sub(1, 1) == "\\" then id = id:sub(2) end
    return id == "equipwhilerunning" or id == "runningactionsmod"
end

local function modActive()
    local on = false
    pcall(function()
        local mods = getActivatedMods()
        if mods == nil then return end
        if type(mods) == "table" and type(mods.contains) ~= "function" then
            for _, value in ipairs(mods) do
                if idMatches(value) then on = true return end
            end
            return
        end
        local n = 0
        pcall(function() n = mods:size() end)
        for i = 0, n - 1 do
            local id = nil
            pcall(function() id = mods:get(i) end)
            if id ~= nil and idMatches(id) then on = true return end
        end
    end)
    return on
end

Events.OnGameStart.Add(function()
    if not modActive() then return end
    if ISInventoryTransferAction == nil or type(BridgeInventory) ~= "table" then return end
    if type(BridgeInventory.wrapTransfer) ~= "function" then return end
    if type(ISInventoryTransferAction.new) == "function" and ISInventoryTransferAction.bridgeWrapper == ISInventoryTransferAction.new then return end
    if ISInventoryTransferAction.bridgeCompatRewrapped then return end
    ISInventoryTransferAction.bridgeCompatRewrapped = true
    BridgeInventory.wrapTransfer()
    log("Equip Items While Running detected: re-wrapped ISInventoryTransferAction.new on top of its fork")
end)
