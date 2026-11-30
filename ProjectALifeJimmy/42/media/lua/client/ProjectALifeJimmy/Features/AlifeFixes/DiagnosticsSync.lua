-- A-Life fix: its "Diagnostics" switch (a menu preference kept in your Zomboid
-- folder) reaches the spawn service only when your character is created. In single
-- player that can happen before the service has loaded, so the menu says it's on but
-- spawning is refused with "diagnostics_disabled" until you toggle it. Send it again
-- once the world has started, and (single player) whenever the service has forgotten.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Sync = { sent = 0 }
J.DiagnosticsSync = Sync

local function wanted()
    local prefs = ProjectALife and ProjectALife.MenuPrefs
    return prefs ~= nil and type(prefs.diagnostics) == "function" and prefs.diagnostics() == true
end

function Sync.apply(force)
    local rules = ProjectALife and ProjectALife.MenuRules
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil or rules == nil or type(rules.apply) ~= "function" or not wanted() then return false end
    if not force then
        -- Single player: only when the service says it's off. (MP can't ask; it re-sends at start.)
        local service = ProjectALife.DebugService
        if J.isMultiplayerClient() or service == nil or type(service.diagnosticsAllowed) ~= "function" then return false end
        local ok, allowed = pcall(service.diagnosticsAllowed, player)
        if not ok or allowed == true then return false end
    end
    local ok = pcall(rules.apply, player)
    if ok then
        Sync.sent = Sync.sent + 1
        J.log("re-sent A-Life's Diagnostics switch to its spawn service")
    end
    return ok
end

if Events ~= nil then
    if Events.OnGameStart then Events.OnGameStart.Add(function() pcall(Sync.apply, true) end) end
    if Events.EveryOneMinute then Events.EveryOneMinute.Add(function() pcall(Sync.apply, false) end) end
end

return Sync
