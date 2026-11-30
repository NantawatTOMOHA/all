-- Promotion trigger: an NPC starts fighting a player.
-- Hits, kills, talk and robberies are caught on the server (Promotion.lua).
-- A fight the NPCs start, where the player never lands a hit, is only visible
-- where the NPC's AI runs: DecisionLoop state kind "combat", threatKind "player".
-- That machine reports it once per NPC: a command to the server in MP, the
-- "npcEngagedPlayer" event in single player. Promotion.lua does the promoting.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local Engagement = { reported = {}, metrics = { reported = 0 } }
J.Engagement = Engagement

local function enabled()
    return J.enabled("promotion_engaged") and J.opt("Promote_OnFight", true) == true
end

function Engagement.check(uid)
    if uid == nil or Engagement.reported[uid] or not enabled() then return false end
    local decisions = ProjectALife.DecisionLoop
    local state = decisions and type(decisions.states) == "table" and decisions.states[uid]
    if type(state) ~= "table" or state.kind ~= "combat" or state.threatKind ~= "player" then return false end
    Engagement.reported[uid] = true
    Engagement.metrics.reported = Engagement.metrics.reported + 1
    local who = J.playerKey(state.threat)
    if J.isMultiplayerClient() then
        if type(sendClientCommand) == "function" then
            sendClientCommand(J.MODULE, "engaged", { uid = uid, player = who })
        end
    else
        local registry = ProjectALife.ActorRegistry
        local record = registry and registry.read and registry.read(uid)
        if record ~= nil then J.emit("npcEngagedPlayer", record, state.threat or who) end
    end
    return true
end

J.feature{
    id = "promotion_engaged", option = "Promote_Enabled",
    install = function()
        J.wrap("promotion_engaged", "ProjectALife.DecisionLoop", "think", function(original)
            return function(uid, ...)
                local a, b, c = original(uid, ...)
                pcall(Engagement.check, uid)
                return a, b, c
            end
        end)
    end,
}

return Engagement
