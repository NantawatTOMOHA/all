require "WolfBondIntimacy/WBI_Config"
local Handler = require "WolfBondIntimacy/WBI_AnimationHandler"

WolfBondIntimacy.Censorship = WolfBondIntimacy.Censorship or {}
local M = WolfBondIntimacy.Censorship

M.VERSION = "v0.4c-hf67c-static-full-viewport-censor"
M.activeCount = tonumber(M.activeCount) or 0
M.activeActors = M.activeActors or {}

local function cfg()
    return WolfBondIntimacy and WolfBondIntimacy.Config or {}
end

local function safe(fn, ...)
    if not fn then return false, nil end
    local ok, result = pcall(fn, ...)
    if ok then return true, result end
    if cfg().CensorshipDebug == true then
        print("[WolfBondIntimacy] censorship safe call failed: " .. tostring(result))
    end
    return false, nil
end

local function log(msg)
    if cfg().CensorshipDebug == true then
        print("[WolfBondIntimacy] censorship: " .. tostring(msg))
    end
end

local function say(actor, text)
    if not actor or not text or text == "" then return false end
    text = tostring(text)
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok, result = pcall(function() return WolfBond.PairedDialogue.say(actor, text, nil) end)
        if ok and result ~= false then return true end
    end
    if actor.Say then
        local ok = pcall(function() actor:Say(text) end)
        return ok == true
    end
    return false
end

local function nowMs()
    if getTimestampMs then
        local ok, value = pcall(getTimestampMs)
        if ok and tonumber(value) then return tonumber(value) end
    end
    if getTimestamp then
        local ok, value = pcall(getTimestamp)
        if ok and tonumber(value) then return tonumber(value) * 1000 end
    end
    if os and os.time then return os.time() * 1000 end
    return 0
end

local function minHoldMs()
    local seconds = tonumber(cfg().CensorshipMinimumSeconds or 9) or 9
    if seconds < 2 then seconds = 2 end
    return seconds * 1000
end

local function getLocalPlayer()
    if getPlayer then
        local ok, p = safe(getPlayer)
        if ok and p then return p end
    end
    return nil
end

local function getStatePlayer(player)
    return player or getLocalPlayer()
end

function M.GetPlayerSetting(player)
    player = getStatePlayer(player)
    if player and player.getModData then
        local md = player:getModData()
        if md.WolfBondIntimacyCensorshipEnabled ~= nil then
            return md.WolfBondIntimacyCensorshipEnabled == true
        end
    end
    return cfg().CensorshipDefaultEnabled == true
end

function M.SetEnabled(player, enabled)
    player = getStatePlayer(player)
    if player and player.getModData then
        player:getModData().WolfBondIntimacyCensorshipEnabled = enabled == true
    end
    log("set enabled=" .. tostring(enabled == true))
end

function M.Toggle(player)
    local nextValue = not M.GetPlayerSetting(player)
    M.SetEnabled(player, nextValue)
    say(player, nextValue and "WolfBond privacy overlay ON" or "WolfBond privacy overlay OFF")
    return nextValue
end

function M.IsEnabledForAction(action)
    if action and action.options then
        if action.options.censorship == false then return false end
        if action.options.censorship == true then return true end
    end
    return M.GetPlayerSetting(nil)
end

function M.HoldOverlay(ms)
    ms = tonumber(ms) or minHoldMs()
    local target = nowMs() + ms
    if target > (tonumber(M.censorUntilMs) or 0) then
        M.censorUntilMs = target
    end
end

function M.IsOverlayActive()
    if (tonumber(M.activeCount) or 0) > 0 then return true end
    return tonumber(M.censorUntilMs or 0) > nowMs()
end

function M.RegisterActor(character)
    if character then M.activeActors[character] = true end
end

function M.UnregisterActor(character)
    if character then M.activeActors[character] = nil end
end

-- UI privacy only. Wearable/body-location censor items are intentionally not applied.
function M.ApplyOverlay(character)
    if character and character.getModData then
        character:getModData().WolfBondIntimacyCensored = nil
    end
    return false
end

function M.ClearOverlay(character)
    if character and character.getModData then
        character:getModData().WolfBondIntimacyCensored = nil
    end
    return true
end

function M.Begin(action)
    if not M.IsEnabledForAction(action) then return end
    M.activeCount = (tonumber(M.activeCount) or 0) + 1
    M.HoldOverlay(minHoldMs())
    M.EnsurePanel()
    if action and action.character then
        M.RegisterActor(action.character)
        M.ApplyOverlay(action.character)
    end
    log("scene begin activeCount=" .. tostring(M.activeCount))
end

function M.End(action)
    if (tonumber(M.activeCount) or 0) > 0 then M.activeCount = M.activeCount - 1 else M.activeCount = 0 end
    if action and action.character then
        M.ClearOverlay(action.character)
        M.UnregisterActor(action.character)
    end
    M.HoldOverlay(minHoldMs())
    log("scene end activeCount=" .. tostring(M.activeCount))
end

function M.ClearAllLocal()
    local p = getLocalPlayer()
    if p then M.ClearOverlay(p) end
    M.activeActors = {}
    M.activeCount = 0
    M.censorUntilMs = 0
    M.DestroyPanel()
end

function M.IsSoundMuted()
    return cfg().CensorshipMuteSounds == true and M.GetPlayerSetting(nil) == true
end

function M.PlaySound(character, soundName)
    if cfg().SoundEventsEnabled == false or M.IsSoundMuted() then return nil end
    if character and character.playSound and soundName then
        local ok, result = safe(function() return character:playSound(soundName) end)
        if ok then return result end
    end
    return nil
end

local mutedEventPrefixes = { "SFX", "Female", "Male" }
local mutedEventExact = {
    Shlick = true,
    Slap = true,
    Oral = true,
    BreathF = true,
}

function M.ShouldMuteAnimationEvent(event)
    if cfg().SoundEventsEnabled == false then return true end
    if not M.IsSoundMuted() then return false end
    event = tostring(event or "")
    if mutedEventExact[event] == true then return true end
    for i = 1, #mutedEventPrefixes do
        if string.sub(event, 1, string.len(mutedEventPrefixes[i])) == mutedEventPrefixes[i] then return true end
    end
    return false
end

local function onFillWorldObjectContextMenu(playerNum, context, worldobjects, test)
    if test == true or cfg().CensorshipContextMenu ~= true or not context then return end
    local player = nil
    if getSpecificPlayer then
        local ok, p = safe(function() return getSpecificPlayer(playerNum) end)
        if ok then player = p end
    end
    player = player or getLocalPlayer()
    if not player then return end

    local root = context:addOption("Privacy Overlay", worldobjects, nil)
    local submenu = ISContextMenu and ISContextMenu:getNew(context) or nil
    if submenu and context.addSubMenu then
        context:addSubMenu(root, submenu)
        local enabled = M.GetPlayerSetting(player)
        submenu:addOption(enabled and "Overlay: ON (turn OFF)" or "Overlay: OFF (turn ON)", player, function(p) M.Toggle(p) end)
        submenu:addOption("Test Overlay", player, function(p)
            M.SetEnabled(p, true)
            M.activeCount = math.max(1, tonumber(M.activeCount) or 0)
            M.HoldOverlay(10000)
            M.EnsurePanel()
            M.RegisterActor(p)
        end)
        submenu:addOption("Clear Overlay", player, function(p) M.ClearAllLocal() end)
    else
        context:addOption("Toggle Privacy Overlay", player, function(p) M.Toggle(p) end)
    end
end

local function ensurePanelClass()
    if ISWolfBondCensorPanel then return true end
    if not ISPanel then
        -- Build 42 can warn if ISPanel is required too early from shared Lua.
        -- Try only when the UI layer is actually needed.
        pcall(require, "ISUI/ISPanel")
    end
    if not ISPanel then return false end
    ISWolfBondCensorPanel = ISPanel:derive("ISWolfBondCensorPanel")

    function ISWolfBondCensorPanel:drawPrivacyCard(x, y, w, h)
        -- HF67C: use a full screen-space viewport.  Never size censorship from
        -- actor/world zoom or a fractional center card.
        self:drawRect(x, y, w, h, 1.0, 0.0, 0.0, 0.0)
        self:drawRectBorder(x, y, w, h, 0.95, 1.0, 1.0, 1.0)
        if cfg().CensorshipScreenLabel ~= false and getTextManager then
            pcall(function()
                getTextManager():DrawStringCentre(UIFont.Large, x + w / 2, y + h * 0.48, "[PRIVATE]", 1, 1, 1, 1)
                getTextManager():DrawStringCentre(UIFont.Small, x + w / 2, y + h * 0.56, "WolfBond", 1, 1, 1, 0.85)
            end)
        end
    end

    function ISWolfBondCensorPanel:render()
        if cfg().CensorshipScreenFallback ~= true or not M.IsOverlayActive() then return end
        local pn = 0
        local sx = getPlayerScreenLeft and getPlayerScreenLeft(pn) or 0
        local sy = getPlayerScreenTop and getPlayerScreenTop(pn) or 0
        local sw = getPlayerScreenWidth and getPlayerScreenWidth(pn) or (getCore and getCore():getScreenWidth() or 1280)
        local sh = getPlayerScreenHeight and getPlayerScreenHeight(pn) or (getCore and getCore():getScreenHeight() or 720)
        self:drawPrivacyCard(sx, sy, sw, sh)
    end

    -- p2: never let this emergency fallback consume world mouse input.
    function ISWolfBondCensorPanel:isMouseOver() return false end
    function ISWolfBondCensorPanel:onMouseDown(...) return false end
    function ISWolfBondCensorPanel:onMouseUp(...) return false end
    function ISWolfBondCensorPanel:onMouseUpOutside(...) return false end
    function ISWolfBondCensorPanel:onRightMouseDown(...) return false end
    function ISWolfBondCensorPanel:onRightMouseUp(...) return false end
    function ISWolfBondCensorPanel:onMouseMove(...) return false end
    function ISWolfBondCensorPanel:onMouseMoveOutside(...) return false end

    function ISWolfBondCensorPanel:new()
        local w = getCore and getCore():getScreenWidth() or 1920
        local h = getCore and getCore():getScreenHeight() or 1080
        local o = ISPanel.new(self, 0, 0, w, h)
        o.background = false
        o.borderColor = { r=0, g=0, b=0, a=0 }
        o.backgroundColor = { r=0, g=0, b=0, a=0 }
        o.moveWithMouse = false
        return o
    end
    return true
end

function M.DestroyPanel()
    if M.panel then
        pcall(function()
            if M.panel.setVisible then M.panel:setVisible(false) end
            if M.panel.removeFromUIManager then M.panel:removeFromUIManager() end
        end)
        M.panel = nil
    end
end

function M.EnsurePanel()
    -- p2: do not create the transparent fallback ISPanel at world start.
    -- It is opt-in and only exists while the censor is actually active.
    if cfg().CensorshipScreenFallback ~= true or not M.IsOverlayActive() then
        M.DestroyPanel()
        return nil
    end
    if not ensurePanelClass() then return nil end
    if M.panel then
        if getCore then
            if M.panel.setWidth then M.panel:setWidth(getCore():getScreenWidth()) end
            if M.panel.setHeight then M.panel:setHeight(getCore():getScreenHeight()) end
        end
        if M.panel.setVisible then M.panel:setVisible(true) end
        if M.panel.bringToTop then M.panel:bringToTop() end
        return M.panel
    end
    local panel = ISWolfBondCensorPanel:new()
    if panel.initialise then panel:initialise() end
    if panel.addToUIManager then panel:addToUIManager() end
    if panel.setVisible then panel:setVisible(true) end
    M.panel = panel
    return panel
end

function M.DrawImmediate()
    if cfg().CensorshipPostUIDraw ~= true or cfg().CensorshipScreenFallback ~= true then
        M.DestroyPanel()
        return
    end
    if not M.IsOverlayActive() then
        M.DestroyPanel()
        return
    end
    M.EnsurePanel()
end

if Handler and Handler.ActionEvents then
    table.insert(Handler.ActionEvents.Start, function(action) M.Begin(action) end)
    table.insert(Handler.ActionEvents.Perform, function(action) M.End(action) end)
    table.insert(Handler.ActionEvents.Stop, function(action) M.End(action) end)
end

if Events and Events.OnFillWorldObjectContextMenu then Events.OnFillWorldObjectContextMenu.Add(onFillWorldObjectContextMenu) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() M.ClearAllLocal() end) end
if Events and Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function() M.ClearAllLocal() end) end
if Events and Events.OnPostUIDraw then Events.OnPostUIDraw.Add(function() M.DrawImmediate() end) end

function M.IsAllowed() return true end
function M.IsBlocked() return false end
function M.FilterText(text) return text end
function M.FilterScene(action) return not M.IsEnabledForAction(action) end

print("[WolfBondIntimacyPlatform] censor input guard loaded v1.10d18p3-hf67c; static full-viewport screen-space privacy")
return M
