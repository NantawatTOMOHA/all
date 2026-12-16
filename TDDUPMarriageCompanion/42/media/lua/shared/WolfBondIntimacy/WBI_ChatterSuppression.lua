require "WolfBondIntimacy/WBI_Config"

local Handler = require "WolfBondIntimacy/WBI_AnimationHandler"

WolfBondIntimacy.ChatterSuppression = WolfBondIntimacy.ChatterSuppression or {}
local M = WolfBondIntimacy.ChatterSuppression

M.VERSION = "v1.10d18p5d-private-dialogue-safe-suppression"
M.activeCount = M.activeCount or 0
M.previous = M.previous or nil

local function cfg()
    return WolfBondIntimacy and WolfBondIntimacy.Config or {}
end

local function clearDialogueQueue()
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.clearQueue then
        pcall(function() WolfBond.PairedDialogue.clearQueue() end)
    end
    -- Also clear visible overhead snippets from the custom renderer when present.
    if WolfBond and WolfBond.PairedDialogue and type(WolfBond.PairedDialogue.overhead) == "table" then
        pcall(function() WolfBond.PairedDialogue.overhead = {} end)
    end
end

function M.Begin(action)
    if cfg().SuppressWolfBondChatterDuringScenes ~= true then return end

    M.activeCount = (tonumber(M.activeCount) or 0) + 1
    if M.activeCount > 1 then return end

    M.previous = {
        chatterFrameworkEnabled = WolfBond and WolfBond.Config and WolfBond.Config.chatterFrameworkEnabled,
        pairedDialogueEnabled = WolfBond and WolfBond.Config and WolfBond.Config.pairedDialogueEnabled,
        chatterTriggersEnabled = WolfBond and WolfBond.Config and WolfBond.Config.chatterTriggersEnabled,
    }

    if cfg().ClearWolfBondChatterQueueOnSceneStart ~= false then clearDialogueQueue() end

    WolfBond = WolfBond or {}
    WolfBond.IntimacySceneActive = true
    WolfBond.IntimacySceneMuteChatter = true
    WolfBond.Config = WolfBond.Config or {}
    WolfBond.Config.chatterFrameworkEnabled = false
    if cfg().AllowPrivateSceneDialogueWhileSuppressingChatter ~= true then
        WolfBond.Config.pairedDialogueEnabled = false
    end
    WolfBond.Config.chatterTriggersEnabled = false

    if action and action.character and action.character.getModData then
        action.character:getModData().WolfBondIntimacyChatterMuted = true
    end

    print("[WolfBondIntimacy] WolfBond general chatter muted for animation scene; private scene dialogue allowed=" .. tostring(cfg().AllowPrivateSceneDialogueWhileSuppressingChatter == true))
end

function M.End(action)
    if cfg().SuppressWolfBondChatterDuringScenes ~= true then return end

    M.activeCount = (tonumber(M.activeCount) or 0) - 1
    if M.activeCount > 0 then return end
    M.activeCount = 0

    if cfg().ClearWolfBondChatterQueueOnSceneStart ~= false then clearDialogueQueue() end

    WolfBond = WolfBond or {}
    WolfBond.IntimacySceneActive = false
    WolfBond.IntimacySceneMuteChatter = false
    WolfBond.Config = WolfBond.Config or {}

    if M.previous then
        if M.previous.chatterFrameworkEnabled ~= nil then WolfBond.Config.chatterFrameworkEnabled = M.previous.chatterFrameworkEnabled end
        if M.previous.pairedDialogueEnabled ~= nil then WolfBond.Config.pairedDialogueEnabled = M.previous.pairedDialogueEnabled end
        if M.previous.chatterTriggersEnabled ~= nil then WolfBond.Config.chatterTriggersEnabled = M.previous.chatterTriggersEnabled end
    else
        WolfBond.Config.chatterFrameworkEnabled = true
        WolfBond.Config.pairedDialogueEnabled = true
    end

    M.previous = nil

    if action and action.character and action.character.getModData then
        action.character:getModData().WolfBondIntimacyChatterMuted = nil
    end

    print("[WolfBondIntimacy] WolfBond chatter restored after animation scene.")
end

table.insert(Handler.ActionEvents.Start, function(action) M.Begin(action) end)
table.insert(Handler.ActionEvents.Perform, function(action) M.End(action) end)
table.insert(Handler.ActionEvents.Stop, function(action) M.End(action) end)

return M
