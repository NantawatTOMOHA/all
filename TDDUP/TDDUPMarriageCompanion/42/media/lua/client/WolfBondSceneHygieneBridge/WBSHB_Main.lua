
-- WolfBondSceneHygieneBridge v0.1
-- Scene hygiene/residue bridge for WolfBondIntimacyPlatform.
-- Keeps actual adult scene ownership in WolfBondIntimacy; this only translates scene categories
-- into hygiene flags, optional visual overlays, DirtyHands/HML state, and TABAS-ready cleanup.

WolfBondSceneHygieneBridge = WolfBondSceneHygieneBridge or {}
local M = WolfBondSceneHygieneBridge
local ScenePolicy = nil
pcall(function() ScenePolicy = require "WolfBondPrivatePlatform/WBP_ScenePolicy" end)

M.VERSION = "v0.5-hf78-lean-no-visual-assets"
M.VisualResourcesIncluded = false
M.registered = M.registered or false
M.patchedTABAS = M.patchedTABAS or false
M.appliedScenes = M.appliedScenes or {}

M.Config = M.Config or {
    EnableBodyOverlays = true,
    EnableClothingGrime = true,
    EnableFloorResidue = true,
    EnableWallResidue = false,
    DisableVisualResidueWhenCensored = true,
    DirtyHandsGainLight = 8,
    DirtyHandsGainNormal = 18,
    DirtyHandsGainHeavy = 32,
    HMLOralHygieneAfterOral = 8,
    Debug = false,
}

local function log(msg)
    if M.Config.Debug == true then
        print("[WolfBondSceneHygiene] " .. tostring(msg))
    end
end

local function safe(fn, ...)
    if not fn then return false, nil end
    local ok, result = pcall(fn, ...)
    if ok then return true, result end
    return false, nil
end

-- Kahlua/B42 Java numeric wrappers can fail when passed to tonumber directly.
local rawTonumber = tonumber
local function numberValue(value, fallback)
    if value == nil then return fallback end
    if type(value) == "number" then return value end
    local ok, result = pcall(function() return value + 0 end)
    if ok and result ~= nil then return result end
    ok, result = pcall(function() return rawTonumber(tostring(value)) end)
    if ok and result ~= nil then return result end
    return fallback
end

local function sandboxEnabled(key, fallback)
    local C = TDDUPFamilyControls
    if C and C.IsEnabled then
        local ok, enabled = pcall(function() return C.IsEnabled(key) end)
        if ok and enabled ~= nil then return enabled == true end
    end
    local s = SandboxVars and SandboxVars.TDDUP
    if s and s[key] ~= nil then return s[key] == true end
    return fallback ~= false
end

local function lower(s) return string.lower(tostring(s or "")) end

local function actorKey(actor)
    if not actor then return "nil" end
    local ok, v = safe(function() if actor.getOnlineID then return actor:getOnlineID() end end)
    if ok and v ~= nil then return "online:" .. tostring(v) end
    ok, v = safe(function() if actor.getID then return actor:getID() end end)
    if ok and v ~= nil then return "id:" .. tostring(v) end
    return tostring(actor)
end

local function sceneKey(action)
    local id = action and action.animationData and action.animationData.id or action and action.animation or "unknown"
    local lead = action and action.character and actorKey(action.character) or "none"
    local t = getTimestampMs and getTimestampMs() or (os and os.time and os.time() * 1000 or 0)
    return tostring(id) .. ":" .. tostring(lead) .. ":" .. tostring(math.floor((numberValue(t) or 0) / 1000))
end

local function isLeadAction(action)
    if not action then return false end
    if action.otherActions and #action.otherActions > 0 then return action.otherActions[1] == action end
    return true
end

local function eachSceneActor(action, fn)
    local seen = {}
    local function visit(a)
        local actor = a and a.character
        if not actor then return end
        local key = actorKey(actor)
        if seen[key] then return end
        seen[key] = true
        fn(actor, a)
    end
    if action and action.otherActions and #action.otherActions > 0 then
        for i=1,#action.otherActions do visit(action.otherActions[i]) end
    else
        visit(action)
    end
end

local function getActors(action)
    local actors = {}
    eachSceneActor(action, function(actor) actors[#actors+1] = actor end)
    return actors
end

local function firstFemale(actors)
    for i=1,#actors do
        local a = actors[i]
        local ok, f = safe(function() return a:isFemale() end)
        if ok and f == true then return a end
    end
    return nil
end

local function firstMale(actors)
    for i=1,#actors do
        local a = actors[i]
        local ok, f = safe(function() return a:isFemale() end)
        if not (ok and f == true) then return a end
    end
    return nil
end

local function getDataText(action)
    local data = action and action.animationData or {}
    local parts = {}
    parts[#parts+1] = data.id or ""
    parts[#parts+1] = data.sourceId or ""
    parts[#parts+1] = action and action.animation or ""
    if data.tags then
        for i=1,#data.tags do parts[#parts+1] = data.tags[i] end
    end
    return lower(table.concat(parts, " "))
end

function M.Classify(action)
    local policy = ScenePolicy and ScenePolicy.GetForAction and ScenePolicy.GetForAction(action) or nil
    local text = getDataText(action)
    local c = {
        idText = text,
        category = "contact",
        oral = false,
        internal = false,
        external = false,
        rough = false,
        analLike = false,
        handContact = false,
        overlayZones = {},
        handDirt = M.Config.DirtyHandsGainLight,
        showerNeed = true,
    }

    if policy then
        c.category = policy.route == "oral" and "oral"
            or policy.route == "anal" and "high_hygiene"
            or policy.route == "vaginal" and "internal"
            or policy.route == "manual" and "manual"
            or "contact"
        c.oral = policy.route == "oral"
        c.internal = policy.route == "vaginal" or policy.route == "anal"
        c.external = policy.route == "oral" or policy.route == "manual"
        c.analLike = policy.route == "anal"
        c.handContact = (numberValue(policy.dirtyHands or 0) or 0) > 0
        c.handDirt = numberValue(policy.dirtyHands) or c.handDirt
        c.showerNeed = policy.sceneShower ~= false
        if policy.route == "oral" then
            c.overlayZones = {"Mouth", "Face", "Chest"}
        elseif policy.route == "anal" then
            c.overlayZones = {"Butt", "Thigh", "Legs"}
        elseif policy.route == "vaginal" then
            c.overlayZones = {"Pussy", "Thigh", "Legs", "Chest"}
        elseif policy.route == "manual" then
            c.overlayZones = {"Misc", "Thigh"}
        else
            c.overlayZones = {"Misc"}
        end
        return c
    end

    if string.find(text, "bj", 1, true) or string.find(text, "oral", 1, true) or string.find(text, "fellatio", 1, true) then
        c.category = "oral"
        c.oral = true
        c.external = true
        c.handContact = true
        c.overlayZones = {"Mouth", "Face", "Chest"}
        c.handDirt = M.Config.DirtyHandsGainNormal
    elseif string.find(text, "doggy", 1, true) or string.find(text, "sodomy", 1, true) or string.find(text, "anal", 1, true) then
        c.category = "high_hygiene"
        c.internal = true
        c.analLike = true
        c.handContact = true
        c.overlayZones = {"Butt", "Thigh", "Legs", "Pussy"}
        c.handDirt = M.Config.DirtyHandsGainHeavy
    elseif string.find(text, "missionary", 1, true) or string.find(text, "cowgirl", 1, true) or string.find(text, "side", 1, true) or string.find(text, "tower", 1, true) or string.find(text, "intercourse", 1, true) then
        c.category = "internal"
        c.internal = true
        c.handContact = true
        c.overlayZones = {"Pussy", "Thigh", "Legs", "Chest"}
        c.handDirt = M.Config.DirtyHandsGainNormal
    elseif string.find(text, "masturb", 1, true) or string.find(text, "hand", 1, true) then
        c.category = "manual"
        c.handContact = true
        c.external = true
        c.overlayZones = {"Misc", "Thigh"}
        c.handDirt = M.Config.DirtyHandsGainNormal
    else
        c.overlayZones = {"Misc"}
    end

    if string.find(text, "rough", 1, true) then
        c.rough = true
        c.handDirt = math.max(c.handDirt, M.Config.DirtyHandsGainHeavy)
    end

    return c
end

local function md(actor)
    if actor and actor.getModData then return actor:getModData() end
    return nil
end

local function addDirtyHands(actor, amount)
    if not actor then return end
    amount = numberValue(amount) or 0
    if DirtyHands and DirtyHands.setDirt and DirtyHands.getDirt then
        local current = numberValue(DirtyHands.getDirt(actor)) or 0
        DirtyHands.setDirt(actor, math.min(100, current + amount))
        if DirtyHands.Client and DirtyHands.Client.updateMoodle then
            safe(function() DirtyHands.Client.updateMoodle(actor) end)
        end
    else
        local d = md(actor)
        if d then
            d.WolfBondDirtyHands = math.min(100, numberValue(d.WolfBondDirtyHands or 0) + amount)
            d.WolfBondDirtyHandsFromScene = true
        end
    end
end

local function markOralNeeds(actor)
    local d = md(actor)
    if d then
        d.WolfBondNeedBrushTeeth = true
        d.WolfBondLastOralSceneHour = actor.getHoursSurvived and actor:getHoursSurvived() or nil
    end

    if HML and HML.getPlayerData then
        local ok, data = safe(function() return HML.getPlayerData(actor) end)
        if ok and data then
            local target = numberValue(M.Config.HMLOralHygieneAfterOral) or 8
            data.HML_OralHygiene = math.min(numberValue(data.HML_OralHygiene or 70) or 70, target)
            data.HML_LastBrushHour = -9999
        end
    end
end

local function markActorHygiene(actor, class, context)
    local d = md(actor)
    if not d then return end
    if class.showerNeed then
        d.WolfBondNeedsSceneShower = true
        d.WolfBondNeedsTABASShower = true
        d.WolfBondSceneResidue = true
        d.WolfBondSceneHygieneNeedsTABAS = true
    end
    local risk = context and context.policy and context.policy.hygieneRisk
    local gain = (risk == "none" and 0) or (risk == "low" and 8)
        or (risk == "low_medium" and 12) or (risk == "medium_high" and 28)
        or ((risk == "high" or risk == "high_oral") and 35)
        or (class.analLike and 35 or class.internal and 25 or class.oral and 20 or 10)
    if context and context.condomUsed and context.policy and context.policy.condomReducesHygieneRisk then
        local mult = context.policy.route == "anal" and 0.45 or 0.60
        gain = math.floor(gain * mult)
    end
    d.WolfBondSceneHygieneCategory = class.category
    d.WolfBondSceneHygieneDirty = math.min(100, numberValue(d.WolfBondSceneHygieneDirty, 0) + gain)
    d.WolfBondSceneHygieneOral = class.oral == true or d.WolfBondSceneHygieneOral == true
    d.WolfBondSceneHygieneInternal = class.internal == true or d.WolfBondSceneHygieneInternal == true
    d.WolfBondSceneHygieneAnalLike = class.analLike == true or d.WolfBondSceneHygieneAnalLike == true
    -- DirtyHands is handled by WBP_SceneEffects, once per completed scene.
    if class.oral then markOralNeeds(actor) end
end

local function randIndex(max)
    if not max or max <= 1 then return 1 end
    if ZombRand then
        local ok, v = safe(function() return ZombRand(max) end)
        if ok and numberValue(v) then return numberValue(v) + 1 end
    end
    return math.random(1, max)
end

local function censorshipActive(action)
    if action and action.options and action.options.censorship == true then return true end
    if action and action.options and action.options.censorship == false then return false end
    local C = WolfBondIntimacy and WolfBondIntimacy.Censorship
    -- A temporary privacy card used to narrate an implied scene is not the same
    -- as the player's persistent "hide visual residue" preference.
    return C and C.GetPlayerSetting and C.GetPlayerSetting(nil) == true or false
end

local function visualAllowed(action)
    -- HF78: visual resources removed; do not attempt nonexistent overlays or world sprites.
    if M.VisualResourcesIncluded ~= true then return false end
    -- The main mod can run an implied scene with no optional adult assets.
    -- Never try creating addon wearable items when the addon is absent.
    if getActivatedMods then
        local ok, mods = pcall(getActivatedMods)
        if ok and mods and mods.contains then
            local okActive, active = pcall(function() return mods:contains("TDDUPAdultContent") end)
            if okActive and active ~= true then return false end
        end
    end
    if not sandboxEnabled("PrivateHygieneEffectsEnabled", true) then return false end
    if not sandboxEnabled("SceneVisualEffectsEnabled", true) then return false end
    if WolfBondIntimacy and WolfBondIntimacy.Config and WolfBondIntimacy.Config.SceneDressingEnabled == false then return false end
    if M.Config.DisableVisualResidueWhenCensored and censorshipActive(action) then return false end
    return true
end

local function applyOverlay(actor, zone)
    if not actor or not zone or not sandboxEnabled("SceneBodyOverlaysEnabled", M.Config.EnableBodyOverlays) then return false end
    if WolfBondIntimacy and WolfBondIntimacy.Config and WolfBondIntimacy.Config.LegacyFxApplyOverlay == false then return false end
    local O = WolfBondIntimacy and (WolfBondIntimacy.Overlay or WolfBondIntimacy.OverlayBridge)
    if not O or not O.Apply then
        local ok, module = pcall(require, "WolfBondIntimacy/WBI_OverlayBridge")
        if ok then O = module end
    end
    if not O or not O.Apply then return false end
    local item = "Bukkake_Addon.Bukkake_" .. tostring(zone) .. tostring(randIndex(20))
    local ok, result = safe(function() return O.Apply(actor, item) end)
    return ok and result == true
end

local function applyFloorResidue(action, actor)
    if not actor or not sandboxEnabled("SceneFloorResidueEnabled", M.Config.EnableFloorResidue) then return false end
    if WolfBondIntimacy and WolfBondIntimacy.Config and WolfBondIntimacy.Config.LegacyFxApplyFloorSprite == false then return false end
    local D = WolfBondIntimacy and WolfBondIntimacy.SceneDressing
    if not D then
        local ok, module = pcall(require, "WolfBondIntimacy/WBI_SceneDressing")
        if ok then D = module end
    end
    if not D or not D.PlaceSprite then return false end
    local lead = action and action.otherActions and action.otherActions[1] or action
    local chosen = lead and lead.__TDDUPResidueMarker or nil
    if not chosen then chosen = "cum_floor_large_0" .. tostring(randIndex(4)) end
    return D.PlaceSprite(actor, chosen, { temporary = false, source = "TDDUP_HF74" }) == true
end

local function applyClothingGrime(actor, class, context)
    if not actor or not sandboxEnabled("SceneClothingGrimeEnabled", M.Config.EnableClothingGrime) then return false end
    if not class.showerNeed then return false end
    local worn = actor.getWornItems and actor:getWornItems() or nil
    if not worn or not worn.size or not worn.get then return false end
    local amount = context and context.condomUsed and 2 or 5
    local applied, count = false, 0
    local okSize, size = safe(function() return worn:size() end)
    if not okSize then return false end
    for i=0, math.min(100, numberValue(size, 0))-1 do
        local okW, w = safe(function() return worn:get(i) end)
        local okI, item = safe(function() return w and w.getItem and w:getItem() end)
        if okW and okI and item and item.getDirtyness and item.setDirtyness then
            local okC, category = safe(function() return item:getCategory() end)
            if okC and tostring(category) == "Clothing" then
                local okD, current = safe(function() return item:getDirtyness() end)
                if okD then
                    local okSet = safe(function() item:setDirtyness(math.min(100, numberValue(current, 0) + amount)) end)
                    if okSet then
                        applied = true
                        count = count + 1
                        if count >= 2 then break end
                    end
                end
            end
        end
    end
    -- This is real vanilla clothing dirt, not an invented liquid texture. It
    -- remains on garments until laundry; showering does not wash clothes.
    return applied
end

local function applyVisualResidue(action, class, context)
    local outcome = {overlays = 0, floor = false, reason = "applied"}
    if not visualAllowed(action) then
        outcome.reason = "visual_assets_removed_hf78"
        return outcome
    end
    if context and context.condomUsed then
        outcome.reason = "protection_suppressed"
        return outcome
    end
    if class.category == "contact" then
        outcome.reason = "non_residue_contact"
        return outcome
    end
    local actors = getActors(action)
    local female = firstFemale(actors)
    local male = firstMale(actors)
    local target = female or actors[1]
    local lead = male or actors[1]
    if sandboxEnabled("SceneBodyOverlaysEnabled", M.Config.EnableBodyOverlays) then
        for i=1, math.min(2, #(class.overlayZones or {})) do
            if applyOverlay(target, class.overlayZones[i]) then
                outcome.overlays = outcome.overlays + 1
            end
        end
    end
    if class.external or class.internal or class.analLike then
        outcome.floor = applyFloorResidue(action, lead or target)
    end
    if outcome.overlays == 0 and outcome.floor == false then
        outcome.reason = "asset_or_world_write_unavailable"
    end
    return outcome
end

function M.ApplySceneHygiene(action, context)
    if not action or not isLeadAction(action) then return false end
    if not sandboxEnabled("PrivateHygieneEffectsEnabled", true) then return false end
    local lead = action.otherActions and action.otherActions[1] or action
    if lead.__TDDUPHygieneApplied then return false end
    lead.__TDDUPHygieneApplied = true
    context = type(context) == "table" and context or {}
    local class = M.Classify(action)
    if class.category == "contact" and not context.policy then return false end
    local grime = 0
    eachSceneActor(action, function(actor)
        markActorHygiene(actor, class, context)
        if applyClothingGrime(actor, class, context) then grime = grime + 1 end
    end)
    local residue = applyVisualResidue(action, class, context)
    print("[TDDUP HF76 SceneOutcome] completed=" .. tostring(action.animationData and action.animationData.id or action.animation)
        .. " category=" .. tostring(class.category)
        .. " protected=" .. tostring(context.condomUsed == true)
        .. " bodyOverlays=" .. tostring(residue.overlays)
        .. " floor=" .. tostring(residue.floor)
        .. " grimeActors=" .. tostring(grime)
        .. " visualReason=" .. tostring(residue.reason))
    return true
end

function M.CleanActor(actor, reason)
    local d = md(actor)
    if not d then return false end
    d.WolfBondNeedsSceneShower = nil
    d.WolfBondNeedsTABASShower = nil
    d.WolfBondSceneResidue = nil
    d.WolfBondSceneHygieneDirty = 0
    d.WolfBondSceneHygieneNeedsTABAS = nil
    d.WolfBondSceneHygieneCategory = nil
    d.WolfBondSceneHygieneInternal = nil
    d.WolfBondSceneHygieneAnalLike = nil
    d.WolfBondDirtyHandsFromScene = nil
    d.WolfBondDirtyHands = 0
    d.WolfBondPrivateNeedsCleanup = nil
    d.WolfBondPrivateInternalResidue = 0
    if d.WolfBondPrivate then
        d.WolfBondPrivate.needsSceneShower = nil
        d.WolfBondPrivate.needsTABASCleanup = nil
        d.WolfBondPrivate.sceneHygieneWeight = nil
        -- Tooth brushing remains its own hygiene action.
    end

    local O = WolfBondIntimacy and (WolfBondIntimacy.Overlay or WolfBondIntimacy.OverlayBridge)
    if O and O.ClearMatching then safe(function() O.ClearMatching(actor, "Bukkake_Addon.") end) end

    if DirtyHands and DirtyHands.cleanDirt then safe(function() DirtyHands.cleanDirt(actor, 100) end) end
    log("clean actor=" .. tostring(actor) .. " reason=" .. tostring(reason))
    return true
end

function M.BrushActor(actor, reason)
    local d = md(actor)
    if d then
        d.WolfBondNeedBrushTeeth = nil
        d.WolfBondSceneHygieneOral = nil
    end
    if HML and HML.getPlayerData then
        local ok, data = safe(function() return HML.getPlayerData(actor) end)
        if ok and data then
            data.HML_OralHygiene = math.max(numberValue(data.HML_OralHygiene or 0) or 0, 70)
            data.HML_LastBrushHour = actor and actor.getHoursSurvived and actor:getHoursSurvived() or 0
        end
    end
    log("brush actor=" .. tostring(actor) .. " reason=" .. tostring(reason))
    return true
end

local function patchPerform(globalName, cleanReason)
    local cls = _G[globalName]
    if not cls or cls.WolfBondSceneHygienePatched then return false end
    local old = cls.perform
    if type(old) ~= "function" then return false end
    cls.perform = function(self, ...)
        local result = old(self, ...)
        if self and self.character then M.CleanActor(self.character, cleanReason or globalName) end
        return result
    end
    cls.WolfBondSceneHygienePatched = true
    return true
end

function M.PatchTABAS()
    local patched = false
    patched = patchPerform("TABAS_TakeShower", "TABAS_TakeShower") or patched
    patched = patchPerform("TABAS_TakeBathWashSelf", "TABAS_TakeBathWashSelf") or patched
    patched = patchPerform("TABAS_ImprovedShowerAction", "TABAS_ImprovedShowerAction") or patched
    patched = patchPerform("TABAS_ImprovedTubAction", "TABAS_ImprovedTubAction") or patched
    M.patchedTABAS = M.patchedTABAS or patched
    return patched
end

local function addContextMenu(playerNum, context, worldobjects, test)
    if test then return end
    local D = WolfBondIntimacy and WolfBondIntimacy.SceneDressing
    if D and D.IsResidueObject and D.CleanSquare and type(worldobjects) == "table" then
        local squares = {}
        for i=1,#worldobjects do
            local obj = worldobjects[i]
            local sq = obj and obj.getSquare and obj:getSquare() or nil
            if sq and not squares[sq] then
                squares[sq] = true
                local objects = sq.getObjects and sq:getObjects() or nil
                local okN, n = safe(function() return objects and objects:size() or 0 end)
                if okN then
                    for j=0,numberValue(n,0)-1 do
                        local okO, tile = safe(function() return objects:get(j) end)
                        if okO and D.IsResidueObject(tile) then
                            local actor = getSpecificPlayer and getSpecificPlayer(playerNum) or nil
                            if actor then
                                context:addOption("Clean scene residue", sq, function(square)
                                    D.CleanSquare(square)
                                end)
                            end
                            break
                        end
                    end
                end
            end
        end
    end
    if not (M and M.Config and M.Config.Debug == true) then return end -- debug-only hygiene controls remain hidden
    local player = getSpecificPlayer and getSpecificPlayer(playerNum) or getPlayer and getPlayer() or nil
    if not player then return end
    local d = md(player) or {}
    if not (d.WolfBondNeedsSceneShower or d.WolfBondNeedBrushTeeth or M.Config.Debug == true) then return end

    local root = context:addOption("Hygiene", player, nil)
    local sub = context:getNew(context)
    context:addSubMenu(root, sub)
    if d.WolfBondNeedsSceneShower or M.Config.Debug == true then
        sub:addOption("Clear Scene Hygiene (shower/bath)", player, function(p) M.CleanActor(p, "context") end)
    end
    if d.WolfBondNeedBrushTeeth or M.Config.Debug == true then
        sub:addOption("Clear Brush Teeth Need", player, function(p) M.BrushActor(p, "context") end)
    end
    sub:addOption("Print Hygiene Status", player, function(p)
        local data = md(p) or {}
        print("[WolfBondSceneHygiene] status shower=" .. tostring(data.WolfBondNeedsSceneShower)
            .. " brush=" .. tostring(data.WolfBondNeedBrushTeeth)
            .. " dirty=" .. tostring(data.WolfBondSceneHygieneDirty)
            .. " category=" .. tostring(data.WolfBondSceneHygieneCategory))
    end)
end

function M.RegisterWithWolfBond()
    -- HF74: WBP_SceneEffects calls us exactly once after validated completion.
    -- Do NOT attach to ActionEvents.Perform/Stop: Stop is cancellation, and
    -- multiple paired callbacks otherwise duplicate overlays, grime and dirt.
    if M.registered then return true end
    M.registered = true
    print("[WolfBondSceneHygiene] loaded " .. M.VERSION .. " completionOwner=WBP_SceneEffects")
    return true
end

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function()
        M.RegisterWithWolfBond()
        M.PatchTABAS()
    end)
end

if Events and Events.OnCreatePlayer then
    Events.OnCreatePlayer.Add(function()
        M.PatchTABAS()
    end)
end

if Events and Events.OnFillWorldObjectContextMenu then
    Events.OnFillWorldObjectContextMenu.Add(addContextMenu)
end


-- Try immediately for normal load order.
M.RegisterWithWolfBond()
M.PatchTABAS()

return M
