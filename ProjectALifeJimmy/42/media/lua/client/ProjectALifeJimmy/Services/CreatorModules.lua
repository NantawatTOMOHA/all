-- Our behaviour modules in A-Life's Faction & NPC Creator: each gets an Inherit / On / Off card next
-- to A-Life's own (CreatorScreen.memberModules, saved as the faction's habits.<id> and applied
-- to its members' moduleOverrides when they spawn). Off for a faction means its people never do it.
-- Labels are translated when added (the Creator reads them when it builds a window).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local C = {}
J.CreatorModules = C

-- { module id, label key, A-Life group (orders | reaction | craft | upkeep | outlaw) }
C.cards = {
    { "jimmy_captive", "IGUI_ALJ_Module_Captive", "reaction" },
    { "jimmy_dress_wounds", "IGUI_ALJ_Module_DressWounds", "upkeep" },
    { "jimmy_tend_wounded", "IGUI_ALJ_Module_TendWounded", "upkeep" },
    { "jimmy_rest_at_post", "IGUI_ALJ_Module_RestAtPost", "upkeep" },
    { "jimmy_resident_day", "IGUI_ALJ_Module_ResidentDay", "upkeep" },
    { "jimmy_resident_post", "IGUI_ALJ_Module_ResidentPost", "upkeep" },
    { "jimmy_keep_distance", "IGUI_ALJ_Module_KeepDistance", "reaction" },
    { "jimmy_hold_for_help", "IGUI_ALJ_Module_HoldForHelp", "reaction" },
    { "jimmy_keep_out", "IGUI_ALJ_Module_KeepOut", "upkeep" },
    { "jimmy_marked_out", "IGUI_ALJ_Module_MarkedOut", "upkeep" },
}

function C.add()
    local creator = ProjectALife and ProjectALife.CreatorScreen
    local list = creator and type(creator.memberModules) == "table" and creator.memberModules or nil
    if list == nil then return 0 end
    local have, added = {}, 0
    for _, spec in ipairs(list) do if type(spec) == "table" then have[spec[2]] = true end end
    for _, card in ipairs(C.cards) do
        if not have[card[1]] then
            list[#list + 1] = { J.t(card[2]), card[1], card[3] }
            added = added + 1
        end
    end
    return added
end

if Events ~= nil and Events.OnGameStart then Events.OnGameStart.Add(function() pcall(C.add) end) end
if Events ~= nil and Events.OnGameBoot then Events.OnGameBoot.Add(function() pcall(C.add) end) end

return C
