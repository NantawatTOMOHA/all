-- TDDUP v1.1.34: v1.1.27 care voice banks + B42-safe shuffle.
-- New lines draw on the user's Baylon / Scarlett personality reference.
-- No health mutations, timed-action ownership, movement or animation logic here.
-- All statements remain conditional on the existing PartnerCare outcome.
WolfBond = WolfBond or {}
WolfBond.CareDialogueContent = WolfBond.CareDialogueContent or {}
local D = WolfBond.CareDialogueContent
pcall(require, "WolfBond/WolfBond_BaylonScarlettPersonaDialogue")
D.VERSION = "v1.1.27-personality-guided"
D.banks = {
    spouseB = {
        start = {
            "Come here, {partner_soft}. Let me see what happened.",
            "Hold still a second. I'm not letting a little stubbornness win.",
            "Okay, show me. And don't give me the heroic version.",
            "That look says something hurts. Let me check.",
            "Sit with me for a minute. We'll figure out what needs doing.",
            "My turn to fuss over you, {partner_soft}. Show me where.",
        },
        complete = {
            "There. That looks better. Tell me if it starts hurting again.",
            "Okay. I like you in one piece. Let's keep it that way.",
            "Done for now. No celebrating by getting hurt twice.",
            "I've dealt with what I could see. How do you feel?",
            "Look at that. Teamwork, and nobody had to be dramatic. Much.",
            "All right, {partner_soft}. Easy movements until you're sure.",
        },
        healthy = {
            "I don't see anything that needs treating. That's a good thing.",
            "Hmm. No wound I can find. Are you just asking for attention?",
            "You're all right from what I can tell. Still, take a minute.",
            "Good news: nothing here needs a bandage.",
            "I checked. Nothing obvious. Tell me if that changes.",
            "You're safe for the moment, {partner_soft}. Don't argue with me about resting.",
        },
        partial = {
            "That's as much as I can do right now. I'm not calling you fine.",
            "I've helped where I can. We still need to keep an eye on it.",
            "Okay, we did something useful. Not the same as being healed.",
            "I wish I could fix the rest. For now, we go carefully.",
            "I can't make it disappear, {partner_soft}. I can stay and help.",
            "That's all this kit will let me do. No heroic sprinting, please.",
        },
        supplies = {
            "I need proper first aid supplies before I can do much more.",
            "Well, I'd love to fix that, but I'm missing the useful bits.",
            "We need medical supplies. Improvising has limits.",
            "I can keep you company. I can't invent a bandage.",
            "Next supply run, medical stuff goes on the list.",
            "Not enough here to treat it, {partner_soft}. Let's find what we need.",
        },
        cancel = {
            "Okay, stopping. Tell me when you're ready again.",
            "All right, hands off. You can ask me to try later.",
            "I hear you. We'll leave it for now.",
            "Fine, we'll stop. The concern is not going anywhere.",
            "I'll back off. Come get me if you need help.",
            "Stopping, {partner_soft}. Just don't hide it if it gets worse.",
        },
        threat = {
            "Not while those things are this close. Move first.",
            "Nope. This is not a safe place to play doctor.",
            "We need breathing room before I look at anything.",
            "I see the danger. We get clear, then I help.",
            "First we stay alive, then we deal with the injury.",
            "Not here, {partner_soft}. Somewhere safe.",
        },
        guard = {
            "I've hit my limit with this for now. We should reassess later.",
            "I'm stopping before I make the same step worse.",
            "No more guessing. We need a better plan.",
            "This isn't getting further with what we've got.",
            "I'll check again when we can do it properly.",
            "Enough for now, {partner_soft}. Let's not rush this.",
        },
        finished = {
            "That's what I could manage. Let's be careful.",
            "All right. We should keep an eye on you.",
            "I've done my part for now. Your job is not making it worse.",
            "Okay. Let me know if anything changes.",
            "I wish I could do more, but I can at least stay close.",
            "That's where we're at for now, {partner_soft}.",
        },
    },
    spouseA = {
        start = {
            "Let me have a look. One thing at a time.",
            "Tell me what hurts. Skip the brave face.",
            "Hold on. We'll see what we can actually treat.",
            "Come here, {partner_soft}. We do this carefully.",
            "All right. Let's get a clear look before making a move.",
            "Sit a second. I'll check, then we'll decide.",
        },
        complete = {
            "There. That should help. Tell me if it changes.",
            "That's what I could treat. Let's keep you out of trouble.",
            "All right, we're done for now. Easy does it.",
            "Looks better from here. How's the pain?",
            "Good. Now let's not test the bandage with a sprint.",
            "I think we've handled what's in front of us. Rest if you need it.",
        },
        healthy = {
            "I don't see an injury that needs treatment.",
            "Looks clear from here. Still want a minute to rest?",
            "Nothing obvious to patch up. That's the kind of news I like.",
            "I checked. No treatment needed right now.",
            "You seem okay, {partner_soft}. Tell me if that changes.",
            "No wound I can work on. We'll keep watching.",
        },
        partial = {
            "That's all I can do with what we have.",
            "I handled what I could. The rest still needs attention.",
            "We made progress. Don't mistake that for a clean bill of health.",
            "I can't fix everything here. We'll make a better plan.",
            "I've done the useful part. We still take it slowly.",
            "It's not perfect, {partner_soft}. But you're not doing this alone.",
        },
        supplies = {
            "We're short on supplies. I won't pretend otherwise.",
            "I need first aid materials before I can work on that.",
            "No good treatment without the right gear.",
            "We need a proper kit. I'll remember that.",
            "I'd rather wait for supplies than make a mess of this.",
            "We can't patch this with confidence, {partner_soft}. Find supplies first.",
        },
        cancel = {
            "Understood. We'll stop here.",
            "All right. Tell me if you want help later.",
            "Stopping now. We can try again when you're ready.",
            "Okay, no pressure. You know where I am.",
            "Done for the moment. Keep me posted.",
            "I'll leave it, {partner_soft}. Just be straight with me if it worsens.",
        },
        threat = {
            "Danger's too close. We move before treating anything.",
            "Not safe here. We need room.",
            "First get clear of the threat. Then I can help.",
            "I won't have us standing still out in the open.",
            "We can treat the wound when we're somewhere safe.",
            "Move, {partner_soft}. I'll look at you when we're clear.",
        },
        guard = {
            "I've reached the limit of what I can do right now.",
            "Not repeating the same failed treatment. We reassess.",
            "That's enough attempts. We'll need another approach.",
            "I'd rather stop than make things worse.",
            "We need more information before another try.",
            "No more guessing, {partner_soft}. We'll come back to it.",
        },
        finished = {
            "That's what I could do for now.",
            "All right. Stay aware of how you feel.",
            "We've handled what we can. Don't overdo it.",
            "I'm here if you need another look.",
            "I won't call it perfect. But we've made a start.",
            "That's the state of things, {partner_soft}. We'll work from here.",
        },
    },
}
local sessionMemory = {}

local function getMemory(character)
    local md = nil
    if character and character.getModData then
        local ok, value = pcall(function() return character:getModData() end)
        if ok and type(value) == "table" then md = value end
    end
    if md then
        if type(md.WolfBondCareLineMemory) ~= "table" then
            md.WolfBondCareLineMemory = {}
        end
        return md.WolfBondCareLineMemory
    end
    return sessionMemory
end

local fallbackRandomSeed = 97
local function pickIndex(n)
    if n <= 1 then return 1 end
    if type(ZombRand) == "function" then
        local ok, result = pcall(function() return ZombRand(n) end)
        if ok and type(result) == "number" and result >= 0 and result < n then
            return math.floor(result) + 1
        end
    end
    -- Kahlua on B42.21 may not expose math.random.
    fallbackRandomSeed = (fallbackRandomSeed * 16807) % 2147483647
    return math.floor(fallbackRandomSeed % n) + 1
end

-- Shuffle bag per doctor and category, preventing repeats across saves.
-- Rebuilt safely if a content update changes the category length.
function D.pick(character, category, role)
    role = role == "spouseA" and "spouseA" or "spouseB"
    -- HF71: The original care banks describe Baylon (A voice) and Scarlett
    -- (B voice), but their live speaker roles may reverse under direct control.
    -- Remap only for the EXACT named spouse pair; keep public/generic behavior.
    local persona = WolfBond and WolfBond.BaylonScarlettPersonaDialogue
    local bond = WolfBond and WolfBond.BondIdentity
    local pd = WolfBond and WolfBond.PairedDialogue
    local cf = WolfBond and WolfBond.ChatterFramework
    if persona and type(persona.resolvePair) == "function"
        and bond and type(bond.getActivePairRecord) == "function"
        and pd and type(pd.resolveSpeaker) == "function" then
        local okPair, pair = pcall(bond.getActivePairRecord)
        local stageOk, stage = pcall(function()
            return cf and cf.getRelationshipStage and cf.getRelationshipStage(pair)
        end)
        if okPair and pair and stageOk and stage == "spouse" then
            local okRoles, voices = pcall(persona.resolvePair, pair)
            local okSpeaker, speaker = pcall(pd.resolveSpeaker, pair, role)
            if okRoles and type(voices) == "table"
                and okSpeaker and speaker == character then
                if voices[role] == "baylon" then role = "spouseA" end
                if voices[role] == "scarlett" then role = "spouseB" end
            end
        end
    end
    local bank = D.banks[role] or D.banks.spouseB
    local lines = bank and bank[category] or nil
    if type(lines) ~= "table" or #lines == 0 then return nil end
    local memory = getMemory(character)
    local key = role .. ":" .. tostring(category)
    local state = memory[key]
    if type(state) ~= "table" then
        state = { bag = {}, last = 0, size = #lines }
        memory[key] = state
    end
    if type(state.bag) ~= "table" or state.size ~= #lines then
        state.bag, state.last, state.size = {}, 0, #lines
    end
    if #state.bag == 0 then
        for i = 1, #lines do state.bag[i] = i end
        for i = #state.bag, 2, -1 do
            local j = pickIndex(i)
            state.bag[i], state.bag[j] = state.bag[j], state.bag[i]
        end
        if #state.bag > 1 and state.bag[#state.bag] == state.last then
            state.bag[#state.bag], state.bag[1] = state.bag[1], state.bag[#state.bag]
        end
    end
    local n = table.remove(state.bag)
    state.last = n
    return lines[n]
end

return D
