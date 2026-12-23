-- TDDUP ZombieBuddy bridge status helper
-- v28hx: checks for the unified melee plus targeted B42.21 Java render bridge.

TDDUPBridgeRequiredWarning = TDDUPBridgeRequiredWarning or {}
TDDUPBridgeRequiredWarning.version = "0.8.26-v28hx-native-survival-clock-bridge-status"
TDDUPBridgeRequiredWarning.warnedConsole = false
TDDUPBridgeRequiredWarning.warnedPlayer = false

local function TDDUPBridgeRequiredWarning_isReady()
    if type(TDDUPCompanionJavaBridgeReady) == "function" then
        local ok, ready = pcall(TDDUPCompanionJavaBridgeReady)
        if ok and ready == true then return true end
    end
    return false
end

local function TDDUPBridgeRequiredWarning_console(reason)
    if TDDUPBridgeRequiredWarning.warnedConsole then return end
    TDDUPBridgeRequiredWarning.warnedConsole = true
    print("[TDDUP] UNIFIED JAVA BRIDGE NOT DETECTED. reason=" .. tostring(reason or "unknown"))
    print("[TDDUP] Launch using RUN_TDDUP.bat (standalone) or RUN_TDDUP_ZOMBIEBUDDY.bat (hosted + TDDUPZBFullBridge), then restart. Do not start both Java agents.")
end

local function TDDUPBridgeRequiredWarning_player()
    if TDDUPBridgeRequiredWarning.warnedPlayer then return end
    if TDDUPBridgeRequiredWarning_isReady() then return end

    local player = nil
    pcall(function()
        if getSpecificPlayer then player = getSpecificPlayer(0) end
        if (not player) and getPlayer then player = getPlayer() end
    end)

    if player and player.Say then
        TDDUPBridgeRequiredWarning.warnedPlayer = true
        pcall(function()
            player:Say("TDDUP Java bridge inactive. Use RUN_TDDUP.bat, or the ZombieBuddy launcher with its bridge mod enabled.")
        end)
    end
end

local function TDDUPBridgeRequiredWarning_start()
    if TDDUPBridgeRequiredWarning_isReady() then
        print("[TDDUP] unified Java bridge detected.")
        return
    end
    TDDUPBridgeRequiredWarning_console("OnGameStart")
end

Events.OnGameStart.Add(TDDUPBridgeRequiredWarning_start)

Events.OnPlayerUpdate.Add(function(player)
    if TDDUPBridgeRequiredWarning.warnedPlayer then return end
    if TDDUPBridgeRequiredWarning_isReady() then return end
    TDDUPBridgeRequiredWarning_console("OnPlayerUpdate")
    TDDUPBridgeRequiredWarning_player()
end)
