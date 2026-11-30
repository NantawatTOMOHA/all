-- An A-Life older than we support (Core J.alifeMin): a notice once a game, as it starts, saying which is installed and
-- which we need. Nothing is switched off; features whose A-Life hooks are missing say so in the status panel as ever.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local V = { shown = false }
J.AlifeVersion = V

-- The notice's text, or nil when A-Life is new enough (or its version can't be read).
function V.text()
    local old, have = J.alifeTooOld()
    if not old then return nil end
    return J.t("IGUI_ALJ_AlifeTooOld", tostring(have), J.alifeMin)
end

function V.show()
    if V.shown then return false end
    local text = V.text()
    if text == nil then return false end
    V.shown = true
    J.log(string.format("A-Life %s is older than %s, the oldest this build supports", tostring(J.alifeVersion()), J.alifeMin))
    if ISModalDialog == nil or type(getCore) ~= "function" then return true end
    local core = getCore()
    local dialog = ISModalDialog:new(core:getScreenWidth() / 2 - 200, core:getScreenHeight() / 2 - 70, 400, 140, text, false, nil, nil)
    dialog:initialise()
    dialog:addToUIManager()
    return true
end

if Events ~= nil and Events.OnGameStart then
    Events.OnGameStart.Add(function() pcall(V.show) end)
end

return V
