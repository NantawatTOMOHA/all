require "WolfBondIntimacy/WBI_Config"
local Handler = require "WolfBondIntimacy/WBI_AnimationHandler"

WolfBondIntimacy.PrivateScenePresentation = WolfBondIntimacy.PrivateScenePresentation or {}
local P = WolfBondIntimacy.PrivateScenePresentation
P.VERSION = "v1.10d18p5d-scene-presentation-bridge"
P.activeOverlays = P.activeOverlays or {}

local function cfg() return WolfBondIntimacy and WolfBondIntimacy.Config or {} end

local function getActors(action)
    local actors = {}
    if action and action.otherActions and #action.otherActions > 0 then
        for i = 1, #action.otherActions do
            local a = action.otherActions[i]
            if a and a.character then actors[#actors + 1] = a.character end
        end
    elseif action and action.character then
        actors[#actors + 1] = action.character
    end
    return actors
end

local function isLead(action)
    if not action then return false end
    if not action.otherActions or #action.otherActions == 0 then return true end
    return action.otherActions[1] == action
end

local function startOverlay(action)
    if not action or not action.options then return false end
    if action.options.forcePrivacyOverlay ~= true and cfg().PrivateScenePresentationAutoOverlay ~= true then return false end
    local actors = getActors(action)
    local a, b = actors[1], actors[2]
    local token = nil

    -- Preferred: already loaded safe overlay module/session manager.
    if WolfBondIntimacyAssets_B42 and WolfBondIntimacyAssets_B42.requestOverlay then
        local ok, result = pcall(function()
            return WolfBondIntimacyAssets_B42.requestOverlay("private_platform", "WolfBondPrivatePlatform", a, b, {
                priority = 50,
                text = tostring(cfg().ImpliedSceneText or "A private moment passes..."),
            })
        end)
        if ok and result then token = result end
    elseif WolfBondPrivatePlatform and WolfBondPrivatePlatform.beginPrivateOverlay then
        pcall(function() WolfBondPrivatePlatform.beginPrivateOverlay(a, b, { owner = "WolfBondPrivatePlatform", text = tostring(cfg().ImpliedSceneText or "A private moment passes...") }) end)
        token = "WolfBondPrivatePlatform"
    end

    if token then
        P.activeOverlays[tostring(action)] = token
        return true
    end
    return false
end

local function finishOverlay(action)
    if cfg().PrivateScenePresentationReleaseOverlayOnEnd == false then return false end
    local token = P.activeOverlays[tostring(action)]
    P.activeOverlays[tostring(action)] = nil
    if not token then return false end

    if WolfBondIntimacyAssets_B42 and WolfBondIntimacyAssets_B42.releaseOverlay then
        local ok = pcall(function() WolfBondIntimacyAssets_B42.releaseOverlay(token) end)
        if ok then return true end
    end
    if WolfBondPrivatePlatform and WolfBondPrivatePlatform.endPrivateOverlay then
        pcall(function() WolfBondPrivatePlatform.endPrivateOverlay("scene_finished") end)
        return true
    end
    return false
end

function P.Begin(action)
    if cfg().PrivateScenePresentationEnabled == false then return end
    if not isLead(action) then return end
    startOverlay(action)
end

function P.End(action)
    if not isLead(action) then return end
    finishOverlay(action)
end

table.insert(Handler.ActionEvents.Start, function(action) P.Begin(action) end)
table.insert(Handler.ActionEvents.Perform, function(action) P.End(action) end)
table.insert(Handler.ActionEvents.Stop, function(action) P.End(action) end)

print("[WolfBondIntimacyPlatform] private scene presentation bridge loaded " .. tostring(P.VERSION) .. "; overlay auto=" .. tostring(cfg().PrivateScenePresentationAutoOverlay == true))
return P
