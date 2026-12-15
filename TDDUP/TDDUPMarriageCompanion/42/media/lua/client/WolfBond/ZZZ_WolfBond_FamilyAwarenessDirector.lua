-- WolfBond Family Awareness Director
-- WolfForge v0.8 consolidation pass
--
-- Purpose:
--   Turn Family State Hub + Family Care Priority decisions into:
--     * spouse dialogue through the existing subtitle/color-coded renderer
--     * tiny individual/shared emotional effects
--     * switch prompts for critical needs only
--
-- Hard safety rules:
--   * no pathing
--   * no timed actions
--   * no animation ownership
--   * no sit/lie state control
--   * no remote body/model mutation
--   * no forced adult/family scene execution

WolfBond = WolfBond or {}
WolfBond.FamilyAwarenessDirector = WolfBond.FamilyAwarenessDirector or {}

local Director = WolfBond.FamilyAwarenessDirector
Director.version = "v1.0h-family-awareness-managed-wound-monitoring"
Director.tick = Director.tick or 0
Director.lastConcern = Director.lastConcern or nil
Director.promptOpen = Director.promptOpen or false

WolfBond.Config = WolfBond.Config or {}
if WolfBond.Config.familyAwarenessEnabled == nil then WolfBond.Config.familyAwarenessEnabled = true end
if WolfBond.Config.familyAwarenessDebug == nil then WolfBond.Config.familyAwarenessDebug = false end
if WolfBond.Config.familyAwarenessContext == nil then WolfBond.Config.familyAwarenessContext = false end -- v1.7b: hidden; use WolfBond Core v1.7b menu
if WolfBond.Config.familyAwarenessTickInterval == nil then WolfBond.Config.familyAwarenessTickInterval = 900 end
if WolfBond.Config.familyAwarenessDialogueEnabled == nil then WolfBond.Config.familyAwarenessDialogueEnabled = true end
if WolfBond.Config.familyAwarenessDialogueCooldownHours == nil then WolfBond.Config.familyAwarenessDialogueCooldownHours = 0.22 end
if WolfBond.Config.familyAwarenessEffectsEnabled == nil then WolfBond.Config.familyAwarenessEffectsEnabled = true end
-- HF67A: spouse swapping is retired; family awareness may speak/apply effects but never offers control-switch prompts.
WolfBond.Config.familyAwarenessPromptsEnabled = false
if WolfBond.Config.familyAwarenessPromptCooldownHours == nil then WolfBond.Config.familyAwarenessPromptCooldownHours = 0.75 end
if WolfBond.Config.familyAwarenessCriticalPromptsOnly == nil then WolfBond.Config.familyAwarenessCriticalPromptsOnly = true end
if WolfBond.Config.familyAwarenessUseDialoguePack == nil then WolfBond.Config.familyAwarenessUseDialoguePack = true end
if WolfBond.Config.familyAwarenessTrackRepeatNeeds == nil then WolfBond.Config.familyAwarenessTrackRepeatNeeds = true end

local MEMORY_KEY = "WolfBond_FamilyAwarenessDirector_Memory"

local function log(msg)
    if WolfBond.Config and WolfBond.Config.familyAwarenessDebug == true then
        print("[WolfBondFamilyAwareness] " .. tostring(msg))
    end
end

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback end
        return a, b, c
    end
    if WolfBond.Config and WolfBond.Config.familyAwarenessDebug == true then
        print("[WolfBondFamilyAwareness] safe failed " .. tostring(label) .. " err=" .. tostring(a))
    end
    return fallback
end

local function n(value, fallback)
    if type(value) == "number" then return value end
    if type(value) == "string" then
        local ok, result = pcall(function() return tonumber(value) end)
        if ok and result ~= nil then return result end
    end
    return fallback or 0
end

local function clamp(value, lo, hi)
    value = n(value, 0)
    if value < lo then return lo end
    if value > hi then return hi end
    return value
end

local function nowHours()
    if WolfBond and WolfBond.nowHours then return WolfBond.nowHours() end
    if getGameTime then
        local gt = safe("getGameTime", function() return getGameTime() end, nil)
        if gt and gt.getWorldAgeHours then
            return n(safe("worldAgeHours", function() return gt:getWorldAgeHours() end, 0), 0)
        end
    end
    return 0
end

local function memory()
    if ModData and ModData.getOrCreate then
        local data = safe("ModData.getOrCreate", function() return ModData.getOrCreate(MEMORY_KEY) end, nil)
        if type(data) == "table" then return data end
    end
    Director.__memory = Director.__memory or {}
    return Director.__memory
end

local function actorKey(actor)
    if WolfBond and WolfBond.getCharacterKey then
        local key = safe("WolfBond.getCharacterKey", function() return WolfBond.getCharacterKey(actor) end, nil)
        if key then return tostring(key) end
    end
    if actor and actor.getModData then
        local md = safe("getModData", function() return actor:getModData() end, nil)
        if md then
            if md.wolfCompanionId then return tostring(md.wolfCompanionId) end
            if md.WolfCompanionId then return tostring(md.WolfCompanionId) end
        end
    end
    if actor and actor.getFullName then
        local name = safe("getFullName", function() return actor:getFullName() end, nil)
        if name then return "name:" .. tostring(name) end
    end
    return tostring(actor)
end

local function actorName(actor)
    if WolfBond and WolfBond.getDisplayName then
        local name = safe("WolfBond.getDisplayName", function() return WolfBond.getDisplayName(actor) end, nil)
        if name and tostring(name) ~= "" then return tostring(name) end
    end
    if actor and actor.getFullName then
        local name = safe("getFullName", function() return actor:getFullName() end, nil)
        if name and tostring(name) ~= "" then return tostring(name) end
    end
    return "your spouse"
end

local function getSnapshot(source)
    if WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.Update then
        local snapshot = safe("FamilyStateHub.Update", function() return WolfBond.FamilyStateHub.Update(source or "FamilyAwareness") end, nil)
        if snapshot then return snapshot end
    end
    if WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.GetSnapshot then
        return safe("FamilyStateHub.GetSnapshot", function() return WolfBond.FamilyStateHub.GetSnapshot() end, nil)
    end
    return nil
end

local function requirePriorityBridge()
    if not (WolfBond and WolfBond.FamilyCarePriorityBridge) then
        safe("require FamilyCarePriorityBridge", function() require "WolfBond/ZZZ_WolfBond_FamilyCarePriorityBridge" end, nil)
    end
    return WolfBond and WolfBond.FamilyCarePriorityBridge or nil
end


local function requireSkillAdvisor()
    if not (WolfBond and WolfBond.FamilySkillAdvisor) then
        safe("require FamilySkillAdvisor", function() require "WolfBond/ZZZ_WolfBond_FamilySkillAdvisor" end, nil)
    end
    return WolfBond and WolfBond.FamilySkillAdvisor or nil
end

local function requireEffectsLedger()
    if not (WolfBond and WolfBond.FamilyEffectsLedger) then
        safe("require FamilyEffectsLedger", function() require "WolfBond/ZZZ_WolfBond_FamilyEffectsLedger" end, nil)
    end
    return WolfBond and WolfBond.FamilyEffectsLedger or nil
end


local function getDialoguePackLine(snapshot, concern, ctx)
    if WolfBond.Config and WolfBond.Config.familyAwarenessUseDialoguePack ~= true then return nil end
    if WolfBond and WolfBond.FamilyDialoguePack and WolfBond.FamilyDialoguePack.GetLine then
        return safe("FamilyDialoguePack.GetLine", function()
            return WolfBond.FamilyDialoguePack.GetLine(snapshot, concern, ctx or {})
        end, nil)
    end
    return nil
end


local function getActorByKey(key)
    if not key then return nil end
    key = tostring(key)

    if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.findCharacterByKey then
        local actor = safe("BondIdentity.findCharacterByKey", function() return WolfBond.BondIdentity.findCharacterByKey(key) end, nil)
        if actor then return actor end
    end

    if WolfCompanion and type(WolfCompanion.members) == "table" then
        for i = 1, #WolfCompanion.members do
            local member = WolfCompanion.members[i]
            if member and actorKey(member) == key then return member end
        end
    end

    local active = getSpecificPlayer and safe("getSpecificPlayer", function() return getSpecificPlayer(0) end, nil) or nil
    if active and actorKey(active) == key then return active end
    return nil
end

local function getActors(snapshot)
    local a, b = nil, nil
    if snapshot and snapshot.pair then
        a = getActorByKey(snapshot.pair.spouseAKey)
        b = getActorByKey(snapshot.pair.spouseBKey)
    end
    return a, b
end

local function getActorByRole(snapshot, role)
    local a, b = getActors(snapshot)
    if role == "spouseA" then return a end
    if role == "spouseB" then return b end
    return nil
end

local function getBlock(snapshot, role)
    if not snapshot then return nil end
    if role == "spouseA" then return snapshot.spouseA end
    if role == "spouseB" then return snapshot.spouseB end
    return nil
end

local function getRoleForActor(snapshot, actor)
    if not snapshot or not actor then return nil end
    local key = actorKey(actor)
    if snapshot.pair then
        if key == tostring(snapshot.pair.spouseAKey) then return "spouseA" end
        if key == tostring(snapshot.pair.spouseBKey) then return "spouseB" end
    end
    return nil
end

local function otherRole(role)
    if role == "spouseA" then return "spouseB" end
    if role == "spouseB" then return "spouseA" end
    return nil
end

local function getActiveActor()
    if getSpecificPlayer then
        return safe("getSpecificPlayer(0)", function() return getSpecificPlayer(0) end, nil)
    end
    return nil
end

local function sameActor(a, b)
    if not a or not b then return false end
    if a == b then return true end
    return actorKey(a) == actorKey(b)
end

local function getPerkLevel(actor, perkName)
    if not actor or not actor.getPerkLevel or not Perks then return 0 end
    local perk = Perks[perkName]
    if not perk then return 0 end
    return n(safe("getPerkLevel:" .. tostring(perkName), function() return actor:getPerkLevel(perk) end, 0), 0)
end

local function inventoryItems(actor)
    local out = {}
    if not actor or not actor.getInventory then return out end
    local inv = safe("getInventory", function() return actor:getInventory() end, nil)
    if not inv or not inv.getItems then return out end
    local items = safe("getItems", function() return inv:getItems() end, nil)
    if not items or not items.size or not items.get then return out end
    local size = n(safe("items:size", function() return items:size() end, 0), 0)
    for i = 0, size - 1 do
        local item = safe("items:get", function() return items:get(i) end, nil)
        if item then out[#out + 1] = item end
    end
    return out
end

local function lowerItemType(item)
    if not item then return "" end
    if item.getFullType then
        local ft = safe("item:getFullType", function() return item:getFullType() end, nil)
        if ft then return string.lower(tostring(ft)) end
    end
    if item.getType then
        local t = safe("item:getType", function() return item:getType() end, nil)
        if t then return string.lower(tostring(t)) end
    end
    return ""
end

local function hasMedicalItem(actor)
    local items = inventoryItems(actor)
    for i = 1, #items do
        local t = lowerItemType(items[i])
        if string.find(t, "bandage", 1, true)
            or string.find(t, "ripped", 1, true)
            or string.find(t, "suture", 1, true)
            or string.find(t, "disinfect", 1, true)
            or string.find(t, "alcohol", 1, true)
            or string.find(t, "firstaid", 1, true)
            or string.find(t, "splint", 1, true) then
            return true
        end
    end
    return false
end

local function hasFoodItem(actor)
    local items = inventoryItems(actor)
    for i = 1, #items do
        local item = items[i]
        if item then
            if item.IsFood then
                local isFood = safe("item:IsFood", function() return item:IsFood() end, false)
                if isFood == true then return true end
            end
            if item.getHungerChange then
                local h = n(safe("item:getHungerChange", function() return item:getHungerChange() end, 0), 0)
                if h < 0 then return true end
            end
            local t = lowerItemType(item)
            if string.find(t, "food", 1, true) or string.find(t, "soup", 1, true) or string.find(t, "stew", 1, true) or string.find(t, "canned", 1, true) then
                return true
            end
        end
    end
    return false
end

local function hasWaterItem(actor)
    local items = inventoryItems(actor)
    for i = 1, #items do
        local item = items[i]
        if item then
            if item.isWaterSource then
                local ok = safe("item:isWaterSource", function() return item:isWaterSource() end, false)
                if ok == true then return true end
            end
            local t = lowerItemType(item)
            if string.find(t, "water", 1, true) or string.find(t, "bottle", 1, true) or string.find(t, "canteen", 1, true) then
                return true
            end
        end
    end
    return false
end

local function capabilityFor(actor, action)
    if not actor then return 0 end
    local score = 0
    if action == "first_aid" or action == "medical_check" then
        score = score + getPerkLevel(actor, "Doctor") * 0.15
        if hasMedicalItem(actor) then score = score + 1.0 end
    elseif action == "eat_or_cook" then
        score = score + getPerkLevel(actor, "Cooking") * 0.10
        if hasFoodItem(actor) then score = score + 0.85 end
    elseif action == "drink" then
        if hasWaterItem(actor) then score = score + 1.0 end
    elseif action == "baby_care" then
        score = score + 0.5
    elseif action == "child_care" or action == "child_check" then
        score = score + 0.4
    elseif action == "pregnancy_care" or action == "rest_and_check" then
        score = score + 0.25
    end
    return score
end

local function chooseSwitchTarget(snapshot, concern)
    if not snapshot or not concern then return nil, "no_concern" end

    local advisor = requireSkillAdvisor()
    if advisor and advisor.Decide then
        local decision = safe("FamilySkillAdvisor.Decide", function() return advisor.Decide(snapshot, concern) end, nil)
        if decision and decision.actor then
            return decision.actor, "skill_advisor_" .. tostring(decision.reason or "best"), decision.role, decision
        end
    end
    local active = getActiveActor()
    local activeRole = getRoleForActor(snapshot, active)
    local targetRole = concern.targetRole
    local action = tostring(concern.suggestedAction or "")

    local a, b = getActors(snapshot)
    local target = getActorByRole(snapshot, targetRole)

    -- When the action is supply/skill dependent, prefer the spouse who is actually
    -- better suited. This remains advisory only; no timed actions are started.
    if action == "first_aid" or action == "medical_check" or action == "eat_or_cook" or action == "drink" then
        local scoreA = capabilityFor(a, action)
        local scoreB = capabilityFor(b, action)
        local betterRole = nil
        if scoreA > scoreB + 0.25 then betterRole = "spouseA"
        elseif scoreB > scoreA + 0.25 then betterRole = "spouseB" end

        if betterRole then
            local betterActor = getActorByRole(snapshot, betterRole)
            if betterActor then
                return betterActor, "best_suited_" .. tostring(action), betterRole
            end
        end
    end

    if target then
        return target, "target_needs_action", targetRole
    end

    if active then
        return active, "active_fallback", activeRole
    end
    return nil, "no_actor", nil
end

local function lineFor(snapshot, concern, speakerRole, switchTargetRole, switchReason)
    local targetName = concern and concern.targetName or "your spouse"
    local primary = tostring(concern and concern.primary or "none")
    local reason = tostring(concern and concern.reason or "none")
    local tone = tostring(concern and concern.dialogueTone or "neutral")
    local active = getActiveActor()
    local activeRole = getRoleForActor(snapshot, active)
    local targetIsActive = concern and concern.targetRole and concern.targetRole == activeRole

    if primary == "danger" then
        return "Stay sharp. Something's too close."
    elseif primary == "medical" then
        local woundReason = (reason == "bleeding" or reason == "bite_wound" or reason == "current_wound")
        if targetIsActive then
            if woundReason then return "You're hurt. Please check yourself before it gets worse." end
            return "You should check how you're feeling before we push on."
        end
        if reason == "bleeding" then return "I'm bleeding. We need to deal with it now." end
        if reason == "bite_wound" then return "I was bitten. Don't ignore this." end
        if reason == "pain_no_wound" then return "I'm hurting, but I don't see a wound. Let's slow down and monitor it." end
        if reason == "reduced_health_no_wound" then return "I feel run down, but I don't see a wound. Let's keep an eye on it." end
        if reason == "sickness_or_exposure" then return "I don't feel right. I need a medical check, not a panic switch." end
        if reason == "current_wound" then return "I found an injury. We should handle it before it gets worse." end
        return "I need a medical check."
    elseif primary == "thirst" then
        if targetIsActive then return "You're getting badly dehydrated. Drink something." end
        if switchReason and string.find(tostring(switchReason), "best_suited", 1, true) and switchTargetRole ~= concern.targetRole then
            return targetName .. " needs water, and you have the better chance to handle it."
        end
        return "I'm getting dangerously thirsty."
    elseif primary == "hunger" then
        if targetIsActive then return "You need food before you get weaker." end
        if switchReason and string.find(tostring(switchReason), "best_suited", 1, true) and switchTargetRole ~= concern.targetRole then
            return targetName .. " needs food, and you may be better suited to cook or carry supplies."
        end
        return "I'm getting too hungry to ignore."
    elseif primary == "pregnancy" then
        local carrierSpeaking = concern and concern.targetRole and speakerRole == concern.targetRole
        if reason == "labor_pending" then
            return carrierSpeaking and "It's starting. Stay with me." or "I'm right here. Look at me and breathe with me."
        end
        if reason == "birth_handoff_ready" then
            return carrierSpeaking and "Can you take them for a minute? I need to breathe." or "I've got them. You take a minute."
        end
        return carrierSpeaking and "I need to slow down for a bit." or "Slow down. I'll handle the extra weight."
    elseif primary == "baby" then
        local babyName = concern.details and concern.details.babyName
        if reason == "baby_hungry" then return tostring(babyName or "The baby") .. " needs feeding." end
        if reason == "baby_temperature" then return tostring(babyName or "The baby") .. " is not warm enough." end
        if reason == "baby_diaper" then return tostring(babyName or "The baby") .. " needs changing." end
        return tostring(babyName or "The baby") .. " needs us."
    elseif primary == "child" then
        local childName = concern.details and concern.details.childName
        return tostring(childName or "The child") .. " needs attention."
    elseif primary == "rest" then
        if targetIsActive then return "You're exhausted. We should rest before you crash." end
        return "I'm worn down. I need to rest soon."
    elseif primary == "hygiene" then
        if targetIsActive then return "You're covered in too much grime. Clean up when you can." end
        return "I need to clean up. This is getting uncomfortable."
    elseif primary == "separation" then
        return "We're too far apart. I don't like this."
    elseif primary == "comfort" then
        if tone == "warm" then return "For a minute, this almost feels safe." end
        return "I'm glad you're close."
    end

    return nil
end

local function promptTextFor(snapshot, concern, switchActor, switchReason, switchRole)
    -- HF67A: compatibility hook retained, but spouse-control swapping is no longer a WolfBond feature.
    return nil
end

local function canSpeak(key, cooldownHours)
    local mem = memory()
    local now = nowHours()
    local last = n(mem["speak:" .. tostring(key)], -9999)
    if now - last < n(cooldownHours, 0.2) then return false end
    mem["speak:" .. tostring(key)] = now
    return true
end

local function canPrompt(key, cooldownHours)
    local mem = memory()
    local now = nowHours()
    local last = n(mem["prompt:" .. tostring(key)], -9999)
    if now - last < n(cooldownHours, 0.75) then return false end
    mem["prompt:" .. tostring(key)] = now
    return true
end

local function say(actor, text)
    if not actor or not text or text == "" then return false end
    if WolfBond.Config and WolfBond.Config.familyAwarenessDialogueEnabled ~= true then return false end
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok, result = pcall(function()
            return WolfBond.PairedDialogue.say(actor, tostring(text), nil, { source = "family.awareness" })
        end)
        if ok and result ~= false then return true end
        return false
    end
    if actor.Say then
        return safe("actor:Say", function() actor:Say(tostring(text)) return true end, false) == true
    end
    return false
end

local function getStats(actor)
    if not actor or not actor.getStats then return nil end
    return safe("getStats", function() return actor:getStats() end, nil)
end

local function applyStatDelta(actor, delta)
    if not actor or type(delta) ~= "table" then return false end
    if WolfBond.Config and WolfBond.Config.familyAwarenessEffectsEnabled ~= true then return false end
    local stats = getStats(actor)
    local applied = false

    if stats and stats.getStress and stats.setStress and delta.stress then
        safe("setStress", function()
            local old = n(stats:getStress(), 0)
            local nextValue = clamp(old + n(delta.stress, 0), 0.0, 1.0)
            stats:setStress(nextValue)
            applied = true
        end, nil)
    end

    if stats and stats.getPanic and stats.setPanic and delta.panic then
        safe("setPanic", function()
            local old = n(stats:getPanic(), 0)
            local nextValue = clamp(old + n(delta.panic, 0), 0.0, 100.0)
            stats:setPanic(nextValue)
            applied = true
        end, nil)
    end

    if stats and stats.getBoredom and stats.setBoredom and delta.boredom then
        safe("setBoredom", function()
            local old = n(stats:getBoredom(), 0)
            local nextValue = clamp(old + n(delta.boredom, 0), 0.0, 100.0)
            stats:setBoredom(nextValue)
            applied = true
        end, nil)
    end

    if actor.getModData then
        local md = safe("getModData", function() return actor:getModData() end, nil)
        if md then
            md.WolfBondFamilyAwareness = md.WolfBondFamilyAwareness or {}
            md.WolfBondFamilyAwareness.lastEffectPrimary = delta.primary
            md.WolfBondFamilyAwareness.lastEffectHours = nowHours()
            md.WolfBondFamilyAwareness.pressure = clamp(n(md.WolfBondFamilyAwareness.pressure, 0) + n(delta.pressure, 0), 0, 1)
            md.WolfBondFamilyAwareness.comfort = clamp(n(md.WolfBondFamilyAwareness.comfort, 0) + n(delta.comfort, 0), 0, 1)
        end
    end

    return applied
end

local function applyEffects(snapshot, concern)
    if not snapshot or not concern then return false end
    if WolfBond.Config and WolfBond.Config.familyAwarenessEffectsEnabled ~= true then return false end

    local ledger = requireEffectsLedger()
    if ledger and ledger.Apply then
        local ok = safe("FamilyEffectsLedger.Apply", function() return ledger.Apply(snapshot, concern) end, false)
        if ok == true then return true end
    end

    local a, b = getActors(snapshot)
    local primary = tostring(concern.primary or "none")
    local target = getActorByRole(snapshot, concern.targetRole)
    local partner = getActorByRole(snapshot, otherRole(concern.targetRole))
    local did = false

    if primary == "danger" then
        did = applyStatDelta(a, { primary = primary, stress = 0.004, panic = 0.15, pressure = 0.04 }) or did
        did = applyStatDelta(b, { primary = primary, stress = 0.004, panic = 0.15, pressure = 0.04 }) or did
    elseif primary == "medical" then
        did = applyStatDelta(target, { primary = primary, stress = 0.002, pressure = 0.03 }) or did
        did = applyStatDelta(partner, { primary = primary, stress = 0.003, panic = 0.05, pressure = 0.04 }) or did
    elseif primary == "thirst" or primary == "hunger" or primary == "rest" then
        did = applyStatDelta(target, { primary = primary, stress = 0.002, pressure = 0.025 }) or did
        did = applyStatDelta(partner, { primary = primary, stress = 0.001, pressure = 0.015 }) or did
    elseif primary == "pregnancy" or primary == "baby" or primary == "child" then
        did = applyStatDelta(a, { primary = primary, stress = 0.002, pressure = 0.03 }) or did
        did = applyStatDelta(b, { primary = primary, stress = 0.002, pressure = 0.03 }) or did
    elseif primary == "hygiene" then
        did = applyStatDelta(target, { primary = primary, stress = 0.001, pressure = 0.015 }) or did
    elseif primary == "separation" then
        did = applyStatDelta(a, { primary = primary, stress = 0.002, pressure = 0.025 }) or did
        did = applyStatDelta(b, { primary = primary, stress = 0.002, pressure = 0.025 }) or did
    elseif primary == "comfort" then
        did = applyStatDelta(a, { primary = primary, stress = -0.0015, boredom = -0.4, comfort = 0.03, pressure = -0.02 }) or did
        did = applyStatDelta(b, { primary = primary, stress = -0.0015, boredom = -0.4, comfort = 0.03, pressure = -0.02 }) or did
    end

    return did
end

local function showSwitchPrompt(concern, switchActor, text)
    -- HF67A: hard-retired. Never create a modal and never call spouse-control switching APIs.
    Director.promptOpen = false
    return false, "spouse_swapping_retired"
end

local function shouldPrompt(concern)
    -- HF67A: spouse-control prompts are retired globally, including legacy/external concern records.
    return false
end

function Director.Evaluate(source, forcePrompt)
    if WolfBond.Config and WolfBond.Config.familyAwarenessEnabled ~= true then
        return nil, "disabled"
    end

    local snapshot = getSnapshot(source or "FamilyAwareness")
    if not snapshot then return nil, "no_snapshot" end

    local bridge = requirePriorityBridge()
    if not bridge or not bridge.Decide then return nil, "priority_bridge_missing" end

    local concern = bridge.Decide(snapshot)
    if not concern then return nil, "no_concern" end
    Director.lastConcern = concern

    local switchActor, switchReason, switchRole, advisorDecision = chooseSwitchTarget(snapshot, concern)
    concern.switchTargetRole = switchRole
    concern.switchReason = switchReason
    concern.switchTargetName = switchActor and actorName(switchActor) or nil
    concern.skillAdvisor = advisorDecision

    local active = getActiveActor()
    local speakerRole = concern.speakerRole or concern.targetRole or otherRole(switchRole) or "spouseB"
    local speaker = getActorByRole(snapshot, speakerRole) or switchActor or active
    local line = lineFor(snapshot, concern, speakerRole, switchRole, switchReason)

    local keyBase = tostring(snapshot.pair and snapshot.pair.pairId or "pair")
        .. ":" .. tostring(concern.primary)
        .. ":" .. tostring(concern.reason)
        .. ":" .. tostring(concern.targetRole or "pair")

    if WolfBond.Config and WolfBond.Config.familyAwarenessTrackRepeatNeeds == true then
        local suppressMedicalRepeat = false
        if tostring(concern.primary or "") == "medical" then
            local r = tostring(concern.reason or "")
            local d = concern.details or {}
            suppressMedicalRepeat =
                r == "pain_no_wound" or
                r == "reduced_health_no_wound" or
                r == "sickness_or_exposure" or
                r == "managed_wound_followup" or
                r == "managed_wound_monitor" or
                d.promptSuppressed ~= nil
        end

        if suppressMedicalRepeat == true then
            concern.repeatCount = 0
        else
            local mem = memory()
            local repeatKey = "repeat:" .. keyBase
            mem[repeatKey] = n(mem[repeatKey], 0) + 1
            concern.repeatCount = mem[repeatKey]
        end
    end

    local packLine = getDialoguePackLine(snapshot, concern, {
        speakerRole = speakerRole,
        switchTargetRole = switchRole,
        switchReason = switchReason,
        source = source,
    })
    if packLine and packLine ~= "" then
        line = packLine
        concern.dialogueSource = "FamilyDialoguePack"
    else
        concern.dialogueSource = "FamilyAwarenessFallback"
    end

    -- v1.1.24: optional family-awareness comfort/rest chatter is ambient.
    -- Do not reserve its hours-long cooldown or queue it over an occupied
    -- conversation. Medical and urgent family concerns remain eligible.
    local primary = tostring(concern.primary or "")
    local passiveLine = primary == "comfort" or primary == "hygiene"
        or primary == "rest" or primary == "separation"
    local quietReady = true
    if passiveLine and WolfBond and WolfBond.PairedDialogue
        and type(WolfBond.PairedDialogue.isAmbientSpeechReady) == "function" then
        quietReady = WolfBond.PairedDialogue.isAmbientSpeechReady() == true
    end
    if line and quietReady and canSpeak(keyBase,
        WolfBond.Config.familyAwarenessDialogueCooldownHours) then
        local said = say(speaker, line)
        if said then
            local situation = snapshot.situation or {}
            local report = TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
            report("[TDDUP HF94 R5 FamilyAwareness] primary=" .. tostring(primary)
                .. " reason=" .. tostring(concern.reason)
                .. " threatsA=" .. tostring(situation.zombiesNearA)
                .. " threatsB=" .. tostring(situation.zombiesNearB)
                .. " line=" .. tostring(line))
        end
    end

    applyEffects(snapshot, concern)

    local promptShown = false
    local promptReason = "not_eligible"
    if shouldPrompt(concern) == true and switchActor and not sameActor(active, switchActor) then
        local promptKey = keyBase .. ":" .. tostring(switchRole)
        if forcePrompt == true or canPrompt(promptKey, WolfBond.Config.familyAwarenessPromptCooldownHours) then
            local text = promptTextFor(snapshot, concern, switchActor, switchReason, switchRole)
            promptShown, promptReason = showSwitchPrompt(concern, switchActor, text)
        else
            promptReason = "cooldown"
        end
    elseif shouldPrompt(concern) == true and switchActor and sameActor(active, switchActor) then
        promptReason = "already_controlling_best_actor"
    end

    log("source=" .. tostring(source)
        .. " primary=" .. tostring(concern.primary)
        .. " reason=" .. tostring(concern.reason)
        .. " urgency=" .. tostring(concern.urgency)
        .. " switchTarget=" .. tostring(concern.switchTargetName)
        .. " prompt=" .. tostring(promptShown)
        .. " promptReason=" .. tostring(promptReason)
        .. " advisor=" .. tostring(switchReason))

    return concern, "evaluated"
end

function Director.OnTenMinutes()
    if WolfBond.Config and WolfBond.Config.familyAwarenessEnabled ~= true then return end
    Director.Evaluate("EveryTenMinutes", false)
end

function Director.PrintDecision(source)
    local concern, reason = Director.Evaluate(source or "context_print", false)
    print("===== WolfBond Family Awareness " .. tostring(Director.version) .. " =====")
    if not concern then
        print("No awareness decision: " .. tostring(reason))
        print("===== End WolfBond Family Awareness =====")
        return false
    end
    print("primary=" .. tostring(concern.primary)
        .. " reason=" .. tostring(concern.reason)
        .. " urgency=" .. tostring(concern.urgency)
        .. " targetRole=" .. tostring(concern.targetRole)
        .. " targetName=" .. tostring(concern.targetName)
        .. " switchTarget=" .. tostring(concern.switchTargetName)
        .. " switchReason=" .. tostring(concern.switchReason)
        .. " suggestedAction=" .. tostring(concern.suggestedAction)
        .. " repeatCount=" .. tostring(concern.repeatCount)
        .. " dialogueSource=" .. tostring(concern.dialogueSource))
    print("safety movement=false timedActions=false animations=false modelMutation=false")
    print("===== End WolfBond Family Awareness =====")
    return true
end

function Director.PrintMemory()
    local mem = memory()
    print("===== WolfBond Family Awareness Memory " .. tostring(Director.version) .. " =====")
    for k, v in pairs(mem) do
        print(tostring(k) .. "=" .. tostring(v))
    end
    print("===== End WolfBond Family Awareness Memory =====")
    if WolfBond and WolfBond.FamilyDialoguePack and WolfBond.FamilyDialoguePack.PrintMemory then
        WolfBond.FamilyDialoguePack.PrintMemory()
    end
    return true
end

function Director.ClearMemory()
    local mem = memory()
    for k, _ in pairs(mem) do
        mem[k] = nil
    end
    if WolfBond and WolfBond.FamilyDialoguePack then
        WolfBond.FamilyDialoguePack.__memory = {}
    end
    print("[WolfBondFamilyAwareness] memory cleared")
    return true
end

function Director.ForcePrompt(source)
    local concern, reason = Director.Evaluate(source or "context_force_prompt", true)
    print("[WolfBondFamilyAwareness] forcePrompt reason=" .. tostring(reason)
        .. " primary=" .. tostring(concern and concern.primary)
        .. " target=" .. tostring(concern and concern.switchTargetName))
    return concern ~= nil
end

function Director.OnFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if not (WolfBond.Config and WolfBond.Config.familyAwarenessContext == true) then return end
    if not context or not context.addOption then return end
    if not (WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord and WolfBond.BondIdentity.getActivePairRecord()) then return end

    local root = context:addOption("Family Awareness", nil, nil)
    if root and ISContextMenu and ISContextMenu.getNew and context.addSubMenu then
        local sub = ISContextMenu:getNew(context)
        context:addSubMenu(root, sub)
        sub:addOption("Print Awareness Decision", nil, function() Director.PrintDecision("context") end)
        sub:addOption("Evaluate Awareness Now", nil, function() Director.Evaluate("context_evaluate", false) end)
        sub:addOption("Force Critical Switch Prompt", nil, function() Director.ForcePrompt("context_force_prompt") end)
        sub:addOption("Print Awareness Memory", nil, function() Director.PrintMemory() end)
        sub:addOption("Clear Awareness Memory", nil, function() Director.ClearMemory() end)
    else
        context:addOption("Print Family Awareness", nil, function() Director.PrintDecision("context") end)
    end
end

if Events and Events.EveryTenMinutes and not Director.onTenMinuteRegistered then
    Events.EveryTenMinutes.Add(Director.OnTenMinutes)
    Director.onTenMinuteRegistered = true
end

if Events and Events.OnFillWorldObjectContextMenu and not Director.onContextRegistered then
    Events.OnFillWorldObjectContextMenu.Add(Director.OnFillWorldObjectContextMenu)
    Director.onContextRegistered = true
end

print("[WolfBondFamilyAwareness] loaded " .. tostring(Director.version) .. " prompt-only; first-aid prompts require untreated wound; managed/bandaged wounds monitor-only; no pathing/no timed actions/no animations/no model mutation")
return Director
