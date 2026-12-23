require "WolfBondPrivatePlatform/WBP_Config"
local U = require "WolfBondPrivatePlatform/WBP_Utils"
local Registry = require "WolfBondPrivatePlatform/WBP_MatureRegistry"

WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
local WBP = WolfBondPrivatePlatform
local D = {}
D.states = D.states or {}

local fallbackDuring = {
    "Oh God, {partner}...",
    "I missed this.",
    "Right there.",
    "Don't stop.",
    "I like that.",
    "Just like that.",
    "I love you.",
    "I love how you feel.",
    "God, I love you.",
    "I love when you do that.",
    "So good, {partner}.",
    "You drive me wild when you look at me that way.",
    "Stay with me.",
    "I love being close to you.",
    "You're safe with me.",
    "Just us.",
}
local fallbackEnding = {
    "I needed that, {partner}.",
    "Only yours.",
    "You're the best.",
    "I love you.",
    "I missed us.",
    "Always yours.",
    "Hold me a second.",
    "You're my home.",
    "I needed to feel close to you.",
}

local function lines(kind)
    if Registry and Registry.Dialogue and Registry.Dialogue[kind] and #Registry.Dialogue[kind] > 0 then
        return Registry.Dialogue[kind]
    end
    if kind == "ending" then return fallbackEnding end
    return fallbackDuring
end

local function render(template, speaker, partner)
    local text = tostring(template or "")
    text = string.gsub(text, "{partner}", U.actorName(partner, "love"))
    text = string.gsub(text, "{{partner}}", U.actorName(partner, "love"))
    return text
end

local function speakLine(speaker, text)
    if not speaker or text == nil then return false end
    if (WBP.Config.DialogueUsePairedDialogue ~= false)
        and WolfBond and WolfBond.PairedDialogue and type(WolfBond.PairedDialogue.say) == "function" then
        local ok, result = pcall(function() return WolfBond.PairedDialogue.say(speaker, tostring(text), nil) end)
        if ok and result ~= false then return true end
    end
    U.say(speaker, text)
    return true
end

local function pickActorPair(action)
    local actors = U.getActors(action)
    if #actors <= 0 then return nil, nil end
    local a = actors[U.rand(#actors)]
    local b = nil
    for i=1,#actors do if actors[i] ~= a then b = actors[i]; break end end
    return a, b or a
end

function D.Begin(action, bucket)
    if WBP.Config.DialogueEnabled ~= true or WBP.Config.DialogueDuringScenes ~= true then return end
    local key = tostring(action)
    D.states[key] = {
        action = action,
        bucket = bucket,
        nextAt = U.nowMs() + (tonumber(WBP.Config.DialogueFirstLineDelayMs) or U.randomBetween(WBP.Config.DialogueMinIntervalMs, WBP.Config.DialogueMaxIntervalMs)),
    }
end

function D.Update(action, bucket)
    if WBP.Config.DialogueEnabled ~= true or WBP.Config.DialogueDuringScenes ~= true then return end
    local key = tostring(action)
    local state = D.states[key]
    if not state then D.Begin(action, bucket); state = D.states[key] end
    if not state then return end
    local t = U.nowMs()
    if t < (state.nextAt or 0) then return end
    state.nextAt = t + U.randomBetween(WBP.Config.DialogueMinIntervalMs, WBP.Config.DialogueMaxIntervalMs)
    if U.rand(100) > (tonumber(WBP.Config.DialogueChancePercent) or 40) then return end
    local speaker, partner = pickActorPair(action)
    if not speaker then return end
    local pool = lines("during")
    speakLine(speaker, render(pool[U.rand(#pool)], speaker, partner))
end

function D.End(action, bucket)
    local key = tostring(action)
    D.states[key] = nil
    if WBP.Config.DialogueEnabled ~= true or WBP.Config.DialogueEnding ~= true then return end
    if U.rand(100) > 70 then return end
    local speaker, partner = pickActorPair(action)
    if not speaker then return end
    local pool = lines("ending")
    speakLine(speaker, render(pool[U.rand(#pool)], speaker, partner))
end

WBP.Dialogue = D
return D
