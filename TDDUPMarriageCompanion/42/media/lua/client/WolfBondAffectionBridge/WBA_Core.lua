require "WolfBondAffectionBridge/WBA_Config"
pcall(require, "WolfBondAffectionBridge/WBA_Animations")
pcall(require, "TDDUPMoodArc/TDDUP_RelationshipEvents")

local WBA = WolfBondAffectionBridge
WBA.Runtime = WBA.Runtime or {}

local function safe(fn, default, label)
    if type(fn) ~= "function" then return default end
    local ok, result = pcall(fn)
    if ok and result ~= nil then return result end
    if (not ok) and label and WBA.Config.Debug then
        print("[WolfBondAffection] safe-call failed[" .. tostring(label) .. "]: " .. tostring(result))
    end
    return default
end

function WBA.WorldAgeHours()
    return safe(function()
        if getGameTime then return getGameTime():getWorldAgeHours() end
        return 0
    end, 0) or 0
end

function WBA.CharacterId(character)
    if not character then return "unknown" end
    local username = safe(function() if character.getUsername then return character:getUsername() end end, nil)
    if username and tostring(username) ~= "" then return "username:" .. tostring(username) end
    local online = safe(function() if character.getOnlineID then return character:getOnlineID() end end, nil)
    if online ~= nil then return "online:" .. tostring(online) end
    local name = safe(function() if character.getFullName then return character:getFullName() end end, nil)
    if name and tostring(name) ~= "" then return "name:" .. tostring(name) end
    return tostring(character)
end

function WBA.Name(character)
    if not character then return "there" end
    return safe(function()
        if character.getFullName then
            local n = character:getFullName()
            if n and tostring(n) ~= "" then return tostring(n) end
        end
        if character.getUsername then
            local n = character:getUsername()
            if n and tostring(n) ~= "" then return tostring(n) end
        end
        return "love"
    end, "love")
end

local function md(character)
    if not character or not character.getModData then return nil end
    return character:getModData()
end

local function root(character)
    local data = md(character)
    if not data then return nil end
    data.WolfBondAffectionBridge = data.WolfBondAffectionBridge or {}
    return data.WolfBondAffectionBridge
end

function WBA.IsChildOrDescendant(character)
    local data = md(character)
    if not data then return false end
    if data.WolfBondNoAdultContent == true or data.WolfBondDescendant == true then return true end
    local child = data.WolfBondChild
    if type(child) == "table" then return true end
    return false
end

local function getFullType(item)
    return safe(function() if item and item.getFullType then return item:getFullType() end end, "") or ""
end

local babyNeedles = {
    "WolfBondBabyCare.Baby", "WolfBondBabyCare.Baby_",
    "WolfBondBabyCare.Toddler", "WolfBondBabyCare.BabyCarrier",
    "WolfBondBabyCare.BabyInCarrier", "WolfBondBabyCare.Carrier",
    "Babies.Baby", "Babies.Baby_", "Babies.Toddler", "Babies.BabyCarrier",
}

function WBA.IsBabyItem(item)
    local ft = getFullType(item)
    if ft == "" then return false end
    for i=1,#babyNeedles do
        if string.find(ft, babyNeedles[i], 1, true) then return true end
    end
    local low = string.lower(ft)
    return string.find(low, "baby", 1, true) ~= nil and string.find(low, "wolfbondbabycare", 1, true) ~= nil
end

local function scanContainerForBaby(container)
    if not container then return false end
    local items = safe(function() return container:getItems() end, nil)
    if items and items.size and items.get then
        local size = safe(function() return items:size() end, 0) or 0
        for i=0,size-1 do
            local item = safe(function() return items:get(i) end, nil)
            if WBA.IsBabyItem(item) then return true, item end
        end
    end
    return false
end

function WBA.ActorCarriesBaby(character)
    if not character then return false end
    local item = safe(function() if character.getPrimaryHandItem then return character:getPrimaryHandItem() end end, nil)
    if WBA.IsBabyItem(item) then return true, item end
    item = safe(function() if character.getSecondaryHandItem then return character:getSecondaryHandItem() end end, nil)
    if WBA.IsBabyItem(item) then return true, item end

    local worn = safe(function() if character.getWornItems then return character:getWornItems() end end, nil)
    if worn and worn.size and worn.get then
        local size = safe(function() return worn:size() end, 0) or 0
        for i=0,size-1 do
            local wi = safe(function() return worn:get(i) end, nil)
            local item2 = wi
            if wi and wi.getItem then item2 = safe(function() return wi:getItem() end, nil) end
            if WBA.IsBabyItem(item2) then return true, item2 end
        end
    end

    local inv = safe(function() if character.getInventory then return character:getInventory() end end, nil)
    return scanContainerForBaby(inv)
end

function WBA.DistanceSq(a, b)
    if not a or not b or not a.getX or not b.getX then return 999999 end
    local dx = (a:getX() or 0) - (b:getX() or 0)
    local dy = (a:getY() or 0) - (b:getY() or 0)
    return dx*dx + dy*dy
end

local function looksLikeCharacter(obj, player)
    if not obj or obj == player then return false end
    if obj.isZombie and safe(function() return obj:isZombie() end, false) == true then return false end
    if not obj.getModData or not obj.getX or not obj.getY or not obj.isFemale then return false end
    if WBA.IsChildOrDescendant(obj) then return false end
    if obj.getBodyDamage or obj.getStats or obj.getDescriptor or obj.getUsername or obj.isNPC then return true end
    return false
end

function WBA.FindSpouse(player, range)
    if not player or WBA.IsChildOrDescendant(player) then return nil end
    range = range or (WBA.Config.ScanRange or 3.2)
    local maxD2 = range * range
    local best, bestD2 = nil, maxD2

    local function consider(obj)
        if not looksLikeCharacter(obj, player) then return end
        local d2 = WBA.DistanceSq(player, obj)
        if d2 < bestD2 then best, bestD2 = obj, d2 end
    end

    if WolfCompanion and type(WolfCompanion.getInactiveMember) == "function" then
        consider(safe(function() return WolfCompanion.getInactiveMember() end, nil))
    end
    if WolfCompanion and type(WolfCompanion.findNearbyInactiveMember) == "function" then
        consider(safe(function() return WolfCompanion.findNearbyInactiveMember(0) end, nil))
    end
    if WolfCompanion and type(WolfCompanion.members) == "table" then
        for i=1,#WolfCompanion.members do consider(WolfCompanion.members[i]) end
    end
    if getSpecificPlayer then
        for i=0,3 do consider(safe(function() return getSpecificPlayer(i) end, nil)) end
    end

    return best
end

function WBA.Say(actor, text)
    if not actor or not text then return end
    text = tostring(text)
    -- v0.4: Route affection dialogue through WolfBond's paired-dialogue subtitle renderer
    -- when available. Direct actor:Say() can appear over the active player for inactive spouses.
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok, result = pcall(function()
            return WolfBond.PairedDialogue.say(actor, text, nil, { source = "affection.bridge" })
        end)
        if ok and result ~= false then return end
        return
    end
    pcall(function()
        if actor.Say then actor:Say(text) end
    end)
end

local function pick(list)
    if not list or #list == 0 then return "" end
    local idx = 1
    if ZombRand then idx = (ZombRand(#list) or 0) + 1 else idx = math.random(#list) end
    return list[idx] or list[1]
end

function WBA.Format(text, actor, partner)
    text = tostring(text or "")
    return text:gsub("{partner}", WBA.Name(partner)):gsub("{self}", WBA.Name(actor))
end

local AFFECTION_STAGE_ORDER = {
    none = 0, stranger = 1, survivor = 1, acquaintance = 2, friend = 3,
    close_friend = 4, romantic_interest = 5, lover = 6, spouse = 7, estranged = 7,
}

local function normalizeRelationshipStage(stage)
    stage = tostring(stage or "spouse"):lower():gsub("%s+", "_"):gsub("-", "_")
    if stage == "survivor" then return "stranger" end
    if stage == "closefriend" then return "close_friend" end
    if stage == "romantic" or stage == "crush" or stage == "romanticinterest" then return "romantic_interest" end
    if AFFECTION_STAGE_ORDER[stage] ~= nil then return stage end
    return "spouse"
end

function WBA.GetRelationshipStage(actor, partner)
    local M = TDDUP and TDDUP.MoodArc or nil
    if M and type(M.GetPairStage) == "function" then
        local ok, stage = pcall(M.GetPairStage, actor, partner)
        if ok and stage and tostring(stage) ~= "none" then return normalizeRelationshipStage(stage) end
    end
    if M and type(M.GetPairRoot) == "function" then
        local ok, pair = pcall(M.GetPairRoot, actor, partner)
        if ok and pair then
            return normalizeRelationshipStage(pair.relationshipStage or pair.stage or pair.relationship)
        end
    end
    return "spouse"
end

function WBA.RelationshipStageRank(stage)
    local M = TDDUP and TDDUP.MoodArc or nil
    if M and type(M.StageRank) == "function" then
        local ok, rank = pcall(M.StageRank, stage)
        if ok and tonumber(rank) then return tonumber(rank) end
    end
    return tonumber(AFFECTION_STAGE_ORDER[normalizeRelationshipStage(stage)]) or 0
end

WBA.MinimumStageForAffection = WBA.MinimumStageForAffection or {
    reassure = "stranger",
    comfort_hug = "friend",
    hold_hands = "romantic_interest",
    cheek_kiss = "romantic_interest",
}

function WBA.CanDoAffection(actor, partner, kind)
    kind = tostring(kind or "reassure")
    local stage = WBA.GetRelationshipStage(actor, partner)
    local minimum = WBA.MinimumStageForAffection[kind] or "lover"
    if WBA.RelationshipStageRank(stage) < WBA.RelationshipStageRank(minimum) then
        return false, "relationship_stage_below:" .. tostring(minimum), stage, minimum
    end
    return true, "ok", stage, minimum
end

-- HF54 substitutions keep the established lover/spouse writing intact while
-- lower stages use language appropriate to the amount of shared intimacy.
WBA.StageDialogue = WBA.StageDialogue or {
    stranger = {
        reassure = {
            start = { "Keep your head up. We'll get through this.", "Stay with me. We can handle this.", "You're not dealing with this alone." },
            finish = { "One thing at a time.", "We'll manage.", "You're alright. Keep going." },
        },
        prompt = { "You okay?", "Need a minute?", "Hey. Stay with me." },
    },
    acquaintance = {
        reassure = {
            start = { "I'm here. You don't have to handle everything alone.", "Hey. We can get through this.", "Take a second. I've got your back." },
            finish = { "That help?", "We'll figure it out.", "One step at a time." },
        },
        prompt = { "You look like you need a minute.", "Want to talk?", "Hey. I'm here." },
    },
    friend = {
        reassure = {
            start = { "Hey. I've got you. We're getting through this.", "I'm right here. Don't carry all of it alone.", "You know I've got your back." },
            finish = { "We're alright.", "Anytime.", "That's what friends are for." },
        },
        comfort_hug = {
            start = { "Come here. You look like you need a hug.", "Come here a second. I've got you.", "You need a minute? Come here." },
            reply = { "Thanks.", "Yeah. I needed that.", "Okay. Just a second." },
            finish = { "Better?", "Anytime.", "I've got you." },
        },
        prompt = { "You want a hug?", "Come here. You look like you need a minute.", "You don't have to carry that alone." },
    },
    close_friend = {
        reassure = {
            start = { "You know I'm here for you.", "Look at me. I've got you.", "Whatever this is, you don't face it alone." },
            finish = { "I'm not going anywhere.", "Better?", "We've got this." },
        },
        comfort_hug = {
            start = { "Come here. I've got you.", "Let me hold you for a minute.", "Breathe. Come here." },
            reply = { "I needed this.", "Don't let go yet.", "Thank you." },
            finish = { "Anytime.", "I'm right here.", "Better now?" },
        },
        prompt = { "Come here. You look like you need a minute.", "Do you want a hug?", "Hey. Look at me. I'm here." },
    },
    romantic_interest = {
        reassure = {
            start = { "Come here. I'm not going anywhere.", "I'm right here. Let me help.", "Look at me. You're not alone." },
            finish = { "I'm still here.", "We'll be alright.", "One step at a time." },
        },
        comfort_hug = {
            start = { "Come here. I've got you.", "Let me hold you for a minute.", "You look like you need this." },
            reply = { "I needed that.", "Don't let go yet.", "That helps." },
            finish = { "Better now?", "I'm here.", "Anytime." },
        },
        hold_hands = {
            start = { "Give me your hand.", "Stay with me a second.", "Can I hold your hand?" },
            reply = { "Okay.", "Yeah. Don't let go yet.", "That helps." },
            finish = { "That's better.", "Thanks for staying close.", "Okay. I'm better." },
        },
        cheek_kiss = {
            start = { "Come here a second.", "Can I kiss you?", "Just one kiss?" },
            reply = { "Okay... that was nice.", "There you are.", "I didn't hate that." },
            finish = { "Better.", "I liked that.", "Okay. That helped." },
        },
        prompt = { "Come here. You look like you need a minute.", "Want me close?", "Hey. I'm right here." },
    },
}

function WBA.GetDialogueLine(phase, kind, actor, partner)
    phase = tostring(phase or "start")
    kind = tostring(kind or "reassure")
    local stage = WBA.GetRelationshipStage(actor, partner)
    local stageBank = WBA.StageDialogue[stage]
    local list = stageBank and stageBank[kind] and stageBank[kind][phase] or nil
    if type(list) ~= "table" or #list == 0 then
        list = WBA.Dialogue and WBA.Dialogue[phase] and WBA.Dialogue[phase][kind] or nil
    end
    return WBA.Format(pick(list), actor, partner)
end

function WBA.GetPromptLine(actor, partner)
    local stage = WBA.GetRelationshipStage(actor, partner)
    local stageBank = WBA.StageDialogue[stage]
    local list = stageBank and stageBank.prompt or (WBA.Dialogue and WBA.Dialogue.prompt)
    return WBA.Format(pick(list), actor, partner)
end

WBA.Dialogue = WBA.Dialogue or {
    start = {
        cheek_kiss = {
            "Come here a second, {partner}.",
            "Let me kiss you.",
            "I missed your face.",
            "Just one kiss.",
        },
        hold_hands = {
            "Give me your hand.",
            "Stay with me a second.",
            "I need to feel you here.",
            "Let me hold your hand.",
        },
        comfort_hug = {
            "Come here. I've got you.",
            "You look like you need a hug.",
            "Let me hold you for a minute.",
            "Breathe with me, {partner}.",
        },
        reassure = {
            "We're okay, {partner}.",
            "I'm right here.",
            "We'll get through this.",
            "Look at me. You're not alone.",
        },
    },
    reply = {
        cheek_kiss = {
            "Mmm. I needed that.",
            "There you are.",
            "I missed that.",
            "That's better.",
        },
        hold_hands = {
            "Don't let go yet.",
            "That helps.",
            "I'm here.",
            "Okay. Just a second longer.",
        },
        comfort_hug = {
            "Thank you.",
            "I needed this.",
            "Don't let go yet.",
            "I'm okay. I'm with you.",
        },
        reassure = {
            "I know.",
            "I trust you.",
            "Thanks, love.",
            "That helps.",
        },
    },
    finish = {
        cheek_kiss = {
            "I love you, {partner}.",
            "Better.",
            "I needed that.",
            "Always yours.",
        },
        hold_hands = {
            "Okay. I'm better.",
            "Thanks for staying close.",
            "That helped.",
            "I love you.",
        },
        comfort_hug = {
            "I've got you.",
            "Better now?",
            "I love you.",
            "Anytime, {partner}.",
        },
        reassure = {
            "We'll be alright.",
            "I love you.",
            "One step at a time.",
            "I'm not going anywhere.",
        },
    },
    prompt = {
        "Come here. You look like you need a minute.",
        "Do you want a hug?",
        "Give me your hand, love.",
        "You don't have to carry that alone.",
        "Hey. Look at me. I'm here.",
    }
}

local function adjustStress(character, amount)
    local stats = safe(function() if character and character.getStats then return character:getStats() end end, nil)
    if stats and amount ~= 0 then
        safe(function()
            if stats.getStress and stats.setStress then
                local v = tonumber(stats:getStress()) or 0
                stats:setStress(math.max(0, math.min(1, v + amount)))
            end
        end)
        safe(function()
            if amount < 0 and stats.getPanic and stats.setPanic then
                local v = tonumber(stats:getPanic()) or 0
                stats:setPanic(math.max(0, v + (amount * 20)))
            end
        end)
    end
end

local function adjustUnhappiness(character, amount)
    local bd = safe(function() if character and character.getBodyDamage then return character:getBodyDamage() end end, nil)
    if bd and amount ~= 0 then
        safe(function()
            if bd.getUnhappynessLevel and bd.setUnhappynessLevel then
                local v = tonumber(bd:getUnhappynessLevel()) or 0
                bd:setUnhappynessLevel(math.max(0, v + amount))
            end
        end)
    end
end

local function markRelationship(actor, partner, effect, reason)
    local okState, State = pcall(require, "WolfBondRelationship/WBR_State")
    if okState and State then
        pcall(function() State.MarkPositiveInteraction(actor, partner, effect.affinity or 1, reason) end)
        pcall(function() State.MarkPositiveInteraction(partner, actor, effect.affinity or 1, reason) end)
        -- Lower longing a bit for gentle connection without marking full adult intimacy.
        pcall(function()
            local pair = State.GetPair(actor, partner)
            if pair then pair.longing = math.max(0, (tonumber(pair.longing) or 0) - 4) end
            local pair2 = State.GetPair(partner, actor)
            if pair2 then pair2.longing = math.max(0, (tonumber(pair2.longing) or 0) - 4) end
        end)
    end
end

function WBA.ApplyAffectionEffects(actor, partner, kind)
    local e = (WBA.Config.Effects or {})[kind or "reassure"] or (WBA.Config.Effects or {}).reassure or {}
    local now = WBA.WorldAgeHours()
    local untilHour = now + (tonumber(e.desireHours) or 1)
    for _, c in ipairs({actor, partner}) do
        local r = root(c)
        if r then
            r.lastAffectionHour = now
            r.lastAffectionKind = kind
            r.desireBoost = math.max(tonumber(r.desireBoost or 0) or 0, tonumber(e.desire) or 0)
            r.desireBoostUntilHour = math.max(tonumber(r.desireBoostUntilHour or 0) or 0, untilHour)
        end
        adjustStress(c, tonumber(e.stress) or 0)
        adjustUnhappiness(c, tonumber(e.unhappiness) or 0)
    end
    markRelationship(actor, partner, e, "affection_" .. tostring(kind or "unknown"))
    if TDDUP and TDDUP.RelationshipEvents and TDDUP.RelationshipEvents.Emit then
        pcall(TDDUP.RelationshipEvents.Emit, "affection", actor, partner, {
            kind = tostring(kind or "unknown"),
            cooldownKey = tostring(kind or "unknown"),
            reason = "affection_completed",
        })
    end
end

function WBA.InstallScorerPatch()
    if WBA._scorerPatchInstalled then return true end
    local ok, Scorer = pcall(require, "WolfBondRelationship/WBR_Scorer")
    if not ok or not Scorer or type(Scorer.ScoreCharacter) ~= "function" then return false end

    WBA._originalScoreCharacter = WBA._originalScoreCharacter or Scorer.ScoreCharacter
    Scorer.ScoreCharacter = function(character, partner)
        local score = WBA._originalScoreCharacter(character, partner)
        if type(score) == "table" then
            local r = root(character)
            local now = WBA.WorldAgeHours()
            if r and tonumber(r.desireBoostUntilHour or 0) > now then
                local boost = tonumber(r.desireBoost or 0) or 0
                -- HF35: WBR_Scorer consumes score.desire. Older code only wrote score.total,
                -- which made affection look active in diagnostics without changing consent/desire.
                local baseDesire = tonumber(score.desire) or tonumber(score.total) or 0
                score.desire = math.min(100, baseDesire + boost)
                score.total = score.desire
                score.mood = math.min(100, (tonumber(score.mood) or 0) + math.floor(boost * 0.75))
                score.affectionBridgeBoost = boost
            end
        end
        return score
    end

    WBA._scorerPatchInstalled = true
    print("[WolfBondAffection] Relationship scorer patch installed")
    return true
end

function WBA.IsMoodDown(character)
    if not character then return false end
    local stress = safe(function()
        local stats = character.getStats and character:getStats() or nil
        if stats and stats.getStress then return stats:getStress() end
    end, 0) or 0
    if tonumber(stress) and tonumber(stress) > 0.35 then return true end

    local unhappy = safe(function()
        local bd = character.getBodyDamage and character:getBodyDamage() or nil
        if bd and bd.getUnhappynessLevel then return bd:getUnhappynessLevel() end
    end, 0) or 0
    if tonumber(unhappy) and tonumber(unhappy) > 25 then return true end
    return false
end

function WBA.TryPlayAffectionAnimation(actor, partner, kind)
    if WBA.Config.UseAnimations ~= true then return false end
    if (WBA.ActorCarriesBaby(actor) or WBA.ActorCarriesBaby(partner)) and WBA.Config.UseAnimationWhenCarryingBaby ~= true then
        print("[WolfBondAffection] baby present; using non-animated affection")
        return false
    end
    if not WolfBondIntimacy or not WolfBondIntimacy.Client or not WolfBondIntimacy.Client.PlayById then return false end
    if WBA.RegisterAnimations then pcall(WBA.RegisterAnimations) end

    local leadFemale = safe(function() return actor:isFemale() end, false) == true
    local animId = nil
    if kind == "cheek_kiss" then
        animId = leadFemale and "WBA_CheekKiss_Front_FemaleLead" or "WBA_CheekKiss_Front_MaleLead"
    elseif kind == "hold_hands" then
        animId = leadFemale and "WBA_HoldHands_Front_FemaleLead" or "WBA_HoldHands_Front_MaleLead"
    else
        return false
    end

    local completed = false
    local options = {
        keepClothes = true,
        autoUndress = false,
        autoRedress = false,
        enableLegacyFx = false,
        disableWalk = true,
        cancelOnAim = true,
        disableCancel = false,
        affectionScene = true,
        noAdultContent = true,
        noCensor = true,
        censorship = false,
        -- v0.4: default affection debug does not force face-each-other. ZomboDesire
        -- paired safe animations need per-asset role/orientation mapping before production use.
        faceEachOther = false,
        affectionFacingFix = false,
    }
    local callbacks = {
        Perform = function(action)
            if completed then return end
            completed = true
            WBA.ApplyAffectionEffects(actor, partner, kind)
            WBA.Say(partner, WBA.GetDialogueLine("finish", kind, partner, actor))
        end,
        Stop = function(action)
            if completed then return end
            completed = true
            WBA.ApplyAffectionEffects(actor, partner, kind)
        end,
    }

    local actions = WolfBondIntimacy.Client.PlayById({actor, partner}, animId, options, callbacks)
    return actions ~= nil
end


function WBA.DebugPlayAffectionAnimation(actor, partner, kind)
    if not actor or not partner then return false end
    local old = WBA.Config.UseAnimations
    WBA.Config.UseAnimations = true
    local ok, result = pcall(function() return WBA.TryPlayAffectionAnimation(actor, partner, kind or "cheek_kiss") end)
    WBA.Config.UseAnimations = old
    print("[WolfBondAffection] debug raw animation kind=" .. tostring(kind) .. " ok=" .. tostring(ok) .. " result=" .. tostring(result))
    return ok == true and result == true
end

function WBA.DoAffection(actor, partner, kind)
    if not actor or not partner then return false end
    if WBA.IsChildOrDescendant(actor) or WBA.IsChildOrDescendant(partner) then return false end
    kind = kind or "reassure"

    local allowed, reason, stage, minimum = WBA.CanDoAffection(actor, partner, kind)
    if not allowed then
        print("[WolfBondAffection] blocked kind=" .. tostring(kind) .. " stage=" .. tostring(stage)
            .. " minimum=" .. tostring(minimum) .. " reason=" .. tostring(reason))
        return false
    end

    WBA.Say(actor, WBA.GetDialogueLine("start", kind, actor, partner))
    if kind ~= "reassure" then
        WBA.Say(partner, WBA.GetDialogueLine("reply", kind, partner, actor))
    end

    local animated = WBA.TryPlayAffectionAnimation(actor, partner, kind)
    if not animated then
        WBA.ApplyAffectionEffects(actor, partner, kind)
        WBA.Say(partner, WBA.GetDialogueLine("finish", kind, partner, actor))
    end

    return true
end

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function() WBA.InstallScorerPatch() end)
end

if Events and Events.OnGameBoot then
    Events.OnGameBoot.Add(function() WBA.InstallScorerPatch() end)
end

print("[WolfBondAffection] core loaded v0.5-hf54-stage-aware-affection tieredDialogue=true progressiveAffection=true")
return WBA
