-- Till Death Do Us Part / WolfBond
-- Phase A v1.1.15: deterministic dialogue + PartnerCare bootstrap.
-- Owns no movement, combat, animation, household targets, or Direct Control.

WolfBond = WolfBond or {}
WolfBond.DialogueBootstrap = WolfBond.DialogueBootstrap or {}
local B = WolfBond.DialogueBootstrap
B.VERSION = "v1.1.15-treat-actor-route"
B.attempts = tonumber(B.attempts) or 0

local function loadDialogue(reason, includeCare)
    B.attempts = B.attempts + 1

    local okOptions, errOptions = pcall(require, "WolfBond/WolfBond_DialogueOptions")
    local okPaired, errPaired = pcall(require, "WolfBond/WolfBond_PairedDialogue")
    local okCare, errCare = true, nil
    if includeCare == true then
        okCare, errCare = pcall(require, "ZZZZZZZZZZZZ_97_WolfBond_PartnerCare")
    end

    local hasOptions = WolfBond and WolfBond.DialogueOptions
        and type(WolfBond.DialogueOptions.getDisplayMode) == "function"
    local hasPaired = WolfBond and WolfBond.PairedDialogue
        and type(WolfBond.PairedDialogue.say) == "function"
        and type(WolfBond.PairedDialogue.sayImmediate) == "function"
        and type(WolfBond.PairedDialogue.addFloatingText) == "function"
    local hasCare = (includeCare ~= true) or (WolfBond and WolfBond.PartnerCare
        and type(WolfBond.PartnerCare.issue) == "function")

    B.loaded = hasOptions and hasPaired
    B.careLoaded = hasCare

    print("[TDDUP DialogueBootstrap " .. B.VERSION .. "]"
        .. " reason=" .. tostring(reason)
        .. " attempt=" .. tostring(B.attempts)
        .. " optionsRequire=" .. tostring(okOptions)
        .. " pairedRequire=" .. tostring(okPaired)
        .. " careRequire=" .. tostring(okCare)
        .. " hasOptions=" .. tostring(hasOptions)
        .. " hasPaired=" .. tostring(hasPaired)
        .. " hasCare=" .. tostring(hasCare)
        .. (okOptions and "" or " optionsErr=" .. tostring(errOptions))
        .. (okPaired and "" or " pairedErr=" .. tostring(errPaired))
        .. (okCare and "" or " careErr=" .. tostring(errCare)))

    return B.loaded and hasCare
end

B.ensure = function(reason)
    return loadDialogue(reason or "ensure", false)
end
B.ensureCare = function(reason)
    return loadDialogue(reason or "ensure_care", true)
end
_G.WolfBondEnsureDialogueRouter = B.ensure
_G.WolfBondEnsurePartnerCareDialogue = B.ensureCare

-- Router first; PartnerCare can load after world/client globals settle.
loadDialogue("client_module_load", false)

if Events and Events.OnGameBoot then
    Events.OnGameBoot.Add(function() loadDialogue("game_boot", false) end)
end

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function() loadDialogue("game_start", true) end)
end

if Events and Events.OnCreatePlayer then
    Events.OnCreatePlayer.Add(function() loadDialogue("create_player", true) end)
end

print("[TDDUP DialogueBootstrap] loaded " .. B.VERSION)
