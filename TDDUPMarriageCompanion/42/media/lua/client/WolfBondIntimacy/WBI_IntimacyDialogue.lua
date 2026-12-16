pcall(require, "TDDUPFamilyControls/TDDUP_FamilyControls_Core")
pcall(require, "WolfBond/WolfBond_PairedDialogue")
pcall(require, "WolfBond/WolfBond_BaylonScarlettPersonaDialogue")

WolfBondIntimacy = WolfBondIntimacy or {}
WolfBondIntimacy.IntimacyDialogue = WolfBondIntimacy.IntimacyDialogue or {}
local D = WolfBondIntimacy.IntimacyDialogue
D.VERSION = "0.1-hf71-persona-scene-dialogue"

local VOCAL = {
    "Nghn...", "Oh God...", "That's it...", "Yes...", "Right there...",
    "Don't stop...", "Closer...", "Give it to me...", "Mm...", "Again...",
}
local RESPONSES = {
    "I've got you.", "I'm right here.", "Like that?", "Yeah...", "Stay close.",
    "Come here.", "Just like that.", "I've got you...",
}
local DESCRIPTORS = {
    "*shudders*", "*shivers*", "*pants softly*", "*breathes heavily*",
    "*breathes shallowly*", "*pupils dilate*", "*breath catches*", "*holds on tighter*",
}

-- For the canonical Baylon/Scarlett pair, preserve individual voices even
-- when animation lead/actor order changes. Never leak these into other pairs.
-- Does not alter the module's presentation-mode or family privacy gates.
local PERSONA_BANKS = {
    baylon = {
        vocal = {"Come closer.", "I've got you.", "Stay with me.", "Right here.", "I want you near."},
        response = {"I'm here.", "Tell me what you need.", "Come here, love.", "I've got all the time you need.", "You can tell me to pause."},
        descriptor = {"*draws closer*", "*breathes slowly*", "*holds on gently*", "*smiles against her cheek*"},
    },
    scarlett = {
        vocal = {"There you are.", "Come here, you.", "Stay close.", "I wanted this moment.", "Mm, don't wander off."},
        response = {"I'm right here.", "You have my attention.", "Is this all right?", "I like being close to you.", "You look far too pleased with yourself."},
        descriptor = {"*laughs softly*", "*draws closer*", "*breath catches*", "*rests against him*"},
    },
}

local function voiceBank(actor, other, group, generic)
    local pd = WolfBond and WolfBond.BaylonScarlettPersonaDialogue
    local persona = pd and type(pd.personaForActor) == "function"
        and pd.personaForActor(actor, other) or nil
    local bank = persona and PERSONA_BANKS[persona] or nil
    return bank and bank[group] or generic
end

local function pick(bank)
    if not bank or #bank == 0 then return "..." end
    if ZombRand then return bank[ZombRand(#bank) + 1] end
    return bank[math.random(#bank)]
end

local function actorsFor(action)
    if action and action.actors and #action.actors >= 2 then return action.actors end
    local out = {}
    for _, other in ipairs((action and action.otherActions) or {}) do
        if other and other.character then out[#out+1] = other.character end
    end
    if #out == 0 and action and action.character then out[1] = action.character end
    return out
end

local function isLead(action)
    if not action then return false end
    if action.actors then return true end
    local list = action.otherActions
    return not list or #list == 0 or list[1] == action
end

local function presentationFor(action)
    if action and action.options and action.options.impliedPresentation == true then return "implied" end
    if TDDUPFamilyControls and TDDUPFamilyControls.GetPresentationMode then
        local ok, mode = pcall(TDDUPFamilyControls.GetPresentationMode)
        if ok and tostring(mode) == "implied" then return "implied" end
    end
    return "onscreen"
end

local function enabled(action)
    local presentation = presentationFor(action)
    if TDDUPFamilyControls and TDDUPFamilyControls.ShouldEmitIntimacyDialogue then
        local ok, yes = pcall(TDDUPFamilyControls.ShouldEmitIntimacyDialogue, presentation)
        return ok and yes == true, presentation
    end
    return true, presentation
end

local function actorName(actor)
    if not actor then return "Partner" end
    local getters = {"getFullName", "getUsername"}
    for _, name in ipairs(getters) do
        if actor[name] then
            local ok, value = pcall(function() return actor[name](actor) end)
            if ok and value and tostring(value) ~= "" and tostring(value) ~= "null" then return tostring(value) end
        end
    end
    if actor.getDescriptor then
        local ok, d = pcall(function() return actor:getDescriptor() end)
        if ok and d and d.getForename then
            local ok2, v = pcall(function() return d:getForename() end)
            if ok2 and v and tostring(v) ~= "" then return tostring(v) end
        end
    end
    return "Partner"
end

local function showImpliedLine(actor, text)
    local API = WolfBondIntimacyAssets_B42
    if API and API.setOverlayText then
        local label = actorName(actor) .. ": " .. tostring(text)
        pcall(API.setOverlayText, "A private moment passes...\n\n" .. label)
        return true
    end
    return false
end

local function say(actor, text, presentation)
    if not actor or not text then return false end
    if presentation == "implied" and showImpliedLine(actor, text) then return true end
    local PD = WolfBond and WolfBond.PairedDialogue or nil
    if PD and PD.say then
        local ok, result = pcall(PD.say, actor, text, nil, {
            immediate = true,
            source = "intimacy.dialogue",
            priority = 95,
        })
        return ok and result ~= false
    end
    if actor.Say then return pcall(function() actor:Say(text) end) end
    return false
end

local function progress(action)
    if action and action.getJobDelta then
        local ok, v = pcall(function() return action:getJobDelta() end)
        if ok and tonumber(v) then return tonumber(v) end
    end
    return 0
end

local function emitStage(action, stage)
    local yes, presentation = enabled(action)
    if not yes then return false end
    local actors = actorsFor(action)
    if #actors < 2 then return false end
    local a, b = actors[1], actors[2]
    if stage == 1 then
        return say(b, pick(voiceBank(b, a, "vocal", VOCAL)), presentation)
    elseif stage == 2 then
        if ZombRand and ZombRand(2) == 0 then return say(a, pick(voiceBank(a, b, "response", RESPONSES)), presentation) end
        return say(a, pick(voiceBank(a, b, "descriptor", DESCRIPTORS)), presentation)
    else
        if ZombRand and ZombRand(2) == 0 then return say(b, pick(voiceBank(b, a, "descriptor", DESCRIPTORS)), presentation) end
        return say(b, pick(voiceBank(b, a, "vocal", VOCAL)), presentation)
    end
end

function D.Start(action)
    if not isLead(action) then return end
    action.__TDDUPIntimacyDialogueStage = 0
end

function D.Update(action)
    if not isLead(action) then return end
    local stage = tonumber(action.__TDDUPIntimacyDialogueStage) or 0
    local p = progress(action)
    local nextStage = stage
    if p >= 0.82 then nextStage = 3
    elseif p >= 0.52 then nextStage = 2
    elseif p >= 0.16 then nextStage = 1 end
    if nextStage > stage then
        for n=stage+1,nextStage do emitStage(action, n) end
        action.__TDDUPIntimacyDialogueStage = nextStage
    end
end

function D.Perform(action)
    if not isLead(action) then return end
    local stage = tonumber(action.__TDDUPIntimacyDialogueStage) or 0
    if stage < 3 then emitStage(action, 3) end
end

function D.Stop(action)
    if not isLead(action) then return end
    if presentationFor(action) == "implied" and WolfBondIntimacyAssets_B42 and WolfBondIntimacyAssets_B42.setOverlayText then
        pcall(WolfBondIntimacyAssets_B42.setOverlayText, "A private moment passes...")
    end
end

local Handler = WolfBondIntimacy.AnimationHandler
if Handler and Handler.ActionEvents then
    table.insert(Handler.ActionEvents.Start, D.Start)
    table.insert(Handler.ActionEvents.Update, D.Update)
    table.insert(Handler.ActionEvents.Perform, D.Perform)
    table.insert(Handler.ActionEvents.Stop, D.Stop)
    D.animationHooks = true
end

print("[TDDUPIntimacyDialogue] loaded " .. tostring(D.VERSION) .. " animationHooks=" .. tostring(D.animationHooks == true))
return D
