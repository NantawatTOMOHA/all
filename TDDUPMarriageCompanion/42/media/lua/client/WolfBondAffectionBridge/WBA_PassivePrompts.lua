require "WolfBondAffectionBridge/WBA_Core"

local WBA = WolfBondAffectionBridge

local function getPlayerSafe(index)
    return (getSpecificPlayer and getSpecificPlayer(index or 0)) or (getPlayer and getPlayer()) or nil
end

local function root(character)
    if not character or not character.getModData then return nil end
    local md = character:getModData()
    md.WolfBondAffectionBridge = md.WolfBondAffectionBridge or {}
    return md.WolfBondAffectionBridge
end

local function canPrompt(speaker, target)
    if not speaker or not target then return false end
    if WBA.IsChildOrDescendant(speaker) or WBA.IsChildOrDescendant(target) then return false end

    local condition = "connected"
    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.GetPairRoot then
        local pair = TDDUP.MoodArc.GetPairRoot(speaker, target)
        if pair and TDDUP.MoodArc.DetermineRelationshipCondition then
            local ok, value = pcall(TDDUP.MoodArc.DetermineRelationshipCondition, speaker, target, pair)
            if ok and value then condition = tostring(value) end
        elseif pair and pair.relationshipCondition then
            condition = tostring(pair.relationshipCondition)
        end
    end

    -- Relationship strain changes optional social behavior, never survival orders.
    if condition == "estranged" then return false end
    if condition == "distressed" and ZombRand and ZombRand(100) < 70 then return false end

    -- HF52 dialogue ownership: if a manual relationship exchange owns the
    -- channel, defer this prompt without consuming its cooldown.
    if WolfBond and WolfBond.PairedDialogue
        and type(WolfBond.PairedDialogue.isDialogueLeaseActive) == "function"
        and WolfBond.PairedDialogue.isDialogueLeaseActive()
    then
        return false
    end

    -- v1.1.24: a passive affection prompt must never speak over a queued
    -- couple exchange or an already-visible line on any display surface.
    local pd = WolfBond and WolfBond.PairedDialogue or nil
    if pd and type(pd.isAmbientSpeechReady) == "function" then
        local ready = pd.isAmbientSpeechReady()
        if ready ~= true then return false end
    elseif pd and type(pd.isDialogueBusy) == "function" and pd.isDialogueBusy() then
        return false
    end

    local r = root(speaker)
    if not r then return false end
    local now = WBA.WorldAgeHours()
    local nextHour = tonumber(r.nextAffectionPromptHour or 0) or 0
    if now < nextHour then return false end
    if speaker:getModData().WolfBondScene or target:getModData().WolfBondScene then return false end

    local cooldown = tonumber(WBA.Config.PassivePromptCooldownHours) or 4
    if condition == "strained" then cooldown = cooldown * 1.75 end
    if condition == "distressed" then cooldown = cooldown * 2.5 end
    if condition == "secure" then cooldown = cooldown * 0.85 end
    r.nextAffectionPromptHour = now + cooldown
    return true
end

local function promptIfNeeded()
    if not WBA.Config.PassivePromptEnabled then return end
    local player = getPlayerSafe(0)
    if not player then return end
    local partner = WBA.FindSpouse(player, WBA.Config.PromptRange or 5.0)
    if not partner then return end

    -- Either spouse can notice the other is stressed/unhappy. Prompt only; do not
    -- automatically apply effects or force animations.
    if WBA.IsMoodDown(partner) and canPrompt(player, partner) then
        WBA.Say(player, WBA.GetPromptLine(player, partner))
        return
    end
    if WBA.IsMoodDown(player) and canPrompt(partner, player) then
        WBA.Say(partner, WBA.GetPromptLine(partner, player))
        return
    end
end

if Events and Events.EveryTenMinutes then
    Events.EveryTenMinutes.Add(promptIfNeeded)
end

print("[WolfBondAffection] passive prompts loaded v0.4-hf54 stage-aware relationship-condition-aware dialogue-lease-safe")
