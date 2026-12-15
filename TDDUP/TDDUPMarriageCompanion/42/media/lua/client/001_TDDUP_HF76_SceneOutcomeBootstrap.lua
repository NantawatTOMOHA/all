-- HF76: register the optional WBP completion adapter explicitly on game start.
-- The previous WBP_Bootstrap lived in a nested client folder and did not execute
-- in B42.21; animations ran but no WBP/scene-hygiene Perform hooks were attached.
-- Do not load WBP_Main here: that would reintroduce its separate legacy context menu.
local TAG = "[TDDUP HF77 SceneOutcomeBootstrap] "
print(TAG .. "file_loaded=true base=HF76 scene outcome registration")
local installed = false
local function register(reason)
    if not ISBaseTimedAction then pcall(require, "TimedActions/ISBaseTimedAction") end
    if not ISBaseTimedAction then
        print(TAG .. "deferred reason=" .. tostring(reason) .. " ISBaseTimedAction=unavailable")
        return false
    end
    local okIntegration, integration = pcall(require, "WolfBondPrivatePlatform/WBP_Integration")
    local okHygiene, hygiene = pcall(require, "WolfBondSceneHygieneBridge/WBSHB_Main")
    if not okIntegration or not okHygiene then
        print(TAG .. "load_failed reason=" .. tostring(reason)
            .. " integration=" .. tostring(okIntegration) .. " err=" .. tostring(okIntegration and "" or integration)
            .. " hygiene=" .. tostring(okHygiene) .. " err=" .. tostring(okHygiene and "" or hygiene))
        return false
    end
    local okRegister, error = pcall(function() integration.TryRegister() end)
    local ready = okRegister and integration.registered == true
    if not installed or not ready then
        print(TAG .. "reason=" .. tostring(reason) .. " adapter=" .. tostring(ready)
            .. " hygiene=" .. tostring(hygiene.registered == true)
            .. " err=" .. tostring(okRegister and "none" or error))
    end
    installed = ready
    return ready
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() register("game_start") end) end
if Events and Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function() register("create_player") end) end
