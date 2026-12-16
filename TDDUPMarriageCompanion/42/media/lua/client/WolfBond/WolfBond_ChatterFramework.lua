require "WolfBond/WolfBond_DialogueExtension"
WolfBond = WolfBond or {}
WolfBond.ChatterFramework = WolfBond.ChatterFramework or {
    loaded = true,
    version = "r14p4-v1.1.26-phrase-anti-repeat",
    categories = {},
    sceneIndex = {}
}
WolfBond.ChatterFramework.loaded = true
WolfBond.ChatterFramework.version = "r14p4-v1.1.26-phrase-anti-repeat"
WolfBond.ChatterFramework.categories = WolfBond.ChatterFramework.categories or {}
WolfBond.ChatterFramework.sceneIndex = WolfBond.ChatterFramework.sceneIndex or {}

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.chatterFrameworkEnabled = WolfBond.Config.chatterFrameworkEnabled ~= false
WolfBond.Config.chatterFrameworkDebug = WolfBond.Config.chatterFrameworkDebug == true
WolfBond.Config.chatterFrameworkContext = WolfBond.Config.chatterFrameworkContext == true
WolfBond.Config.chatterIdeaCooldownMinutes = tonumber(WolfBond.Config.chatterIdeaCooldownMinutes) or 180
WolfBond.Config.chatterGlobalQuietTicks = tonumber(WolfBond.Config.chatterGlobalQuietTicks) or 1200
WolfBond.Config.chatterUrgentSeverity = tonumber(WolfBond.Config.chatterUrgentSeverity) or 4
WolfBond.ChatterFramework.nextAmbientSceneTick = tonumber(WolfBond.ChatterFramework.nextAmbientSceneTick) or 0

require "WolfBond/WolfBond_State"
require "WolfBond/WolfBond_AddressBook"
require "WolfBond/WolfBond_BondIdentity"
require "WolfBond/WolfBond_PairedDialogue"
require "WolfBond/WolfBond_BaylonScarlettPersonaDialogue"

local function log(msg)
    if WolfBond.Config.chatterFrameworkDebug == true then
        print("WolfBond_ChatterFramework: " .. tostring(msg))
    end
end

local function nowHours()
    if WolfBond.nowHours then return WolfBond.nowHours() end
    if GameTime and GameTime.getInstance then
        local ok, gt = pcall(function() return GameTime:getInstance() end)
        if ok and gt and gt.getWorldAgeHours then
            local ok2, h = pcall(function() return gt:getWorldAgeHours() end)
            if ok2 and h then return tonumber(h) or 0 end
        end
    end
    return 0
end

local MEMORY_KEY = "WolfBond_ChatterMemory"

local function getMemory()
    local data = nil
    if ModData and ModData.getOrCreate then
        local ok, result = pcall(function() return ModData.getOrCreate(MEMORY_KEY) end)
        if ok and type(result) == "table" then data = result end
    end
    if not data then
        WolfBond.__ChatterMemoryFallback = WolfBond.__ChatterMemoryFallback or {}
        data = WolfBond.__ChatterMemoryFallback
    end

    data.version = WolfBond.ChatterFramework.version
    data.lastIdeaAt = data.lastIdeaAt or {}
    data.lastCategoryAt = data.lastCategoryAt or {}
    data.lastSceneAt = data.lastSceneAt or {}
    data.recentSceneByBucket = data.recentSceneByBucket or {}
    data.recentSelectionByBucket = data.recentSelectionByBucket or {}
    data.recentOpeningTextByBucket = data.recentOpeningTextByBucket or {}
    data.recentReplyTextByBucket = data.recentReplyTextByBucket or {}
    return data
end

local function transmitMemory()
    if ModData and ModData.transmit then
        pcall(function() ModData.transmit(MEMORY_KEY) end)
    end
end

local function pairId(pairRecord)
    return tostring(pairRecord and pairRecord.pairId or "no_pair")
end

-- HF54 relationship-tier dialogue policy.  Speaker role names such as spouseA/spouseB
-- are presentation roles only; they no longer imply the pair is actually married.
local STAGE_ORDER = {
    none = 0, stranger = 1, survivor = 1, acquaintance = 2, friend = 3,
    close_friend = 4, romantic_interest = 5, lover = 6, spouse = 7, estranged = 7,
}

local function normalizeStage(stage)
    stage = tostring(stage or "none"):lower():gsub("%s+", "_"):gsub("-", "_")
    if stage == "survivor" then return "stranger" end
    if stage == "closefriend" then return "close_friend" end
    if stage == "romantic" or stage == "crush" or stage == "romanticinterest" then return "romantic_interest" end
    if STAGE_ORDER[stage] ~= nil then return stage end
    return "none"
end

local function stageRank(stage)
    if TDDUP and TDDUP.MoodArc and type(TDDUP.MoodArc.StageRank) == "function" then
        local ok, rank = pcall(TDDUP.MoodArc.StageRank, stage)
        if ok and tonumber(rank) then return tonumber(rank) end
    end
    return tonumber(STAGE_ORDER[normalizeStage(stage)]) or 0
end

function WolfBond.ChatterFramework.getRelationshipStage(pairRecord)
    local stage = pairRecord and (pairRecord.relationshipStage or pairRecord.stage or pairRecord.relationship) or nil
    stage = normalizeStage(stage)
    if stage ~= "none" then return stage end
    return "stranger"
end

local function sceneText(scene)
    local out = {}
    for i = 1, #((scene and scene.lines) or {}) do
        local line = scene.lines[i]
        if type(line) == "table" then out[#out + 1] = tostring(line.text or line.template or "") end
    end
    return string.lower(table.concat(out, " "))
end

local function inferredMinimumStage(scene)
    if type(scene) ~= "table" then return "stranger", "default" end
    if scene.minRelationshipStage then return normalizeStage(scene.minRelationshipStage), "explicit" end

    local category = tostring(scene.category or ""):lower()
    local sub = tostring(scene.subcategory or ""):lower()
    local text = sceneText(scene)

    -- Explicit shared marital history must never surface below spouse.
    if sub == "ring_check"
        or text:find(" married", 1, true) or text:find("marriage", 1, true)
        or text:find("wedding", 1, true) or text:find("husband", 1, true)
        or text:find("wife", 1, true) or text:find("till death do us part", 1, true)
    then
        return "spouse", "marital_language"
    end

    -- Pregnancy/private-partner and explicitly partner-only chatter assumes an
    -- established intimate relationship, but not necessarily marriage.
    if category == "pregnancy_support" or scene.adultPartnerOnly == true then
        return "lover", "adult_partner_only"
    end
    if sub == "future_loss_reflection" then
        return "close_friend", "shared_history"
    end

    -- Individual generated scenes are usually one line-pair combination.  Gate
    -- only the romantic variants, leaving neutral variants in the same category
    -- available to lower relationship stages.
    if text:find("i love you", 1, true) or text:find("still love me", 1, true)
        or text:find("always yours", 1, true) or text:find("still choosing you", 1, true)
        or text:find("still mine", 1, true) or text:find("you and you alone", 1, true)
        or text:find("want all of you", 1, true) or text:find("keep my hands to myself", 1, true)
        or text:find("thanks, love", 1, true) or text:find("thank you, love", 1, true)
    then
        return "lover", "intimate_language"
    end
    if text:find("kiss you", 1, true) or text:find("kiss me", 1, true)
        or text:find("could kiss", 1, true) or text:find("kissed", 1, true)
    then
        return "romantic_interest", "romantic_language"
    end

    return "stranger", "neutral"
end

function WolfBond.ChatterFramework.sceneRelationshipEligibility(scene, pairRecord)
    if type(scene) ~= "table" then return false, "missing_scene", "stranger" end
    local eraOk, eraWhy = WolfBond.DialogueExtension.allowed(scene)
    if not eraOk then return false, eraWhy, "stranger" end
    local stage = WolfBond.ChatterFramework.getRelationshipStage(pairRecord)
    local minimum, source = inferredMinimumStage(scene)
    local maximum = scene.maxRelationshipStage and normalizeStage(scene.maxRelationshipStage) or nil
    local rank = stageRank(stage)
    if rank < stageRank(minimum) then
        return false, "relationship_stage_below:" .. tostring(minimum) .. ":" .. tostring(source), stage
    end
    if maximum and rank > stageRank(maximum) then
        return false, "relationship_stage_above:" .. tostring(maximum), stage
    end
    return true, "ok", stage
end

local function cloneLine(line)
    if type(line) ~= "table" then return line end
    local copy = {}
    for k, v in pairs(line) do copy[k] = v end
    return copy
end

local function resolvedSceneForStage(scene, pairRecord)
    if type(scene) ~= "table" then return scene end
    local stage = WolfBond.ChatterFramework.getRelationshipStage(pairRecord)
    local sceneVariant = type(scene.stageVariants) == "table" and scene.stageVariants[stage] or nil
    local needsCopy = type(sceneVariant) == "table"
    for i = 1, #((scene and scene.lines) or {}) do
        local line = scene.lines[i]
        if type(line) == "table" and type(line.stageVariants) == "table" and line.stageVariants[stage] ~= nil then
            needsCopy = true
            break
        end
    end
    if not needsCopy then return scene end

    local copy = {}
    for k, v in pairs(scene) do copy[k] = v end
    copy.lines = {}
    for i = 1, #(scene.lines or {}) do
        local line = cloneLine(scene.lines[i])
        if type(line) == "table" and type(line.stageVariants) == "table" then
            local variant = line.stageVariants[stage]
            if type(variant) == "string" then line.text = variant
            elseif type(variant) == "table" then
                for k, v in pairs(variant) do line[k] = v end
            end
        end
        copy.lines[i] = line
    end
    if type(sceneVariant) == "table" then
        for k, v in pairs(sceneVariant) do
            if k ~= "lines" then copy[k] = v end
        end
        if type(sceneVariant.lines) == "table" then
            for i = 1, #sceneVariant.lines do
                local variant = sceneVariant.lines[i]
                if copy.lines[i] and type(copy.lines[i]) == "table" then
                    if type(variant) == "string" then copy.lines[i].text = variant
                    elseif type(variant) == "table" then
                        for k, v in pairs(variant) do copy.lines[i][k] = v end
                    end
                end
            end
        end
    end
    copy.resolvedRelationshipStage = stage
    return copy
end

function WolfBond.ChatterFramework.registerCategory(category, def)
    if not category then return false end
    local id = tostring(category)
    def = def or {}
    def.id = def.id or id
    def.severityLabels = def.severityLabels or {
        [1] = "ambient",
        [2] = "early_warning",
        [3] = "active_concern",
        [4] = "serious",
        [5] = "critical"
    }
    WolfBond.ChatterFramework.categories[id] = def
    WolfBond.ChatterFramework.sceneIndex[id] = WolfBond.ChatterFramework.sceneIndex[id] or {}
    return true
end

function WolfBond.ChatterFramework.registerDefaultCategories()
    local cats = {
        combat = "combat / threat pressure",
        injury = "injury support",
        survival_need = "hunger, thirst, fatigue, sleep, temperature, safehouse needs",
        hygiene = "blood, dirt, grime, bathing, cleanliness support",
        bathroom = "privacy and bathroom needs",
        bond = "ring, separation, reunion, warmth, trust",
        companion_comfort = "partner comfort/readiness hints without action-layer ownership"
    }

    for id, description in pairs(cats) do
        WolfBond.ChatterFramework.registerCategory(id, { description = description })
    end
end

function WolfBond.ChatterFramework.indexScene(sceneId, scene)
    if not sceneId or type(scene) ~= "table" then return false end

    local category = tostring(scene.category or "uncategorized")
    local subcategory = tostring(scene.subcategory or "general")
    local severity = tonumber(scene.severity) or 1
    if severity < 1 then severity = 1 end
    if severity > 5 then severity = 5 end

    WolfBond.ChatterFramework.registerCategory(category, WolfBond.ChatterFramework.categories[category] or {})
    WolfBond.ChatterFramework.sceneIndex[category] = WolfBond.ChatterFramework.sceneIndex[category] or {}
    WolfBond.ChatterFramework.sceneIndex[category][subcategory] = WolfBond.ChatterFramework.sceneIndex[category][subcategory] or {}
    WolfBond.ChatterFramework.sceneIndex[category][subcategory][severity] = WolfBond.ChatterFramework.sceneIndex[category][subcategory][severity] or {}
    table.insert(WolfBond.ChatterFramework.sceneIndex[category][subcategory][severity], tostring(sceneId))
    return true
end

function WolfBond.ChatterFramework.registerScene(sceneId, scene)
    if not sceneId or type(scene) ~= "table" then return false, "bad_args" end
    scene.id = tostring(sceneId)
    scene.source = scene.source or "WolfBond_ChatterFramework"
    scene.oncePerPair = scene.oncePerPair == true
    scene.cooldownMinutes = tonumber(scene.cooldownMinutes) or 20
    scene.timingMode = scene.timingMode or "fixed"
    scene.lineSpacingTicks = tonumber(scene.lineSpacingTicks) or 210
    scene.startDelayTicks = tonumber(scene.startDelayTicks) or 50
    scene.pauseAfter = tonumber(scene.pauseAfter) or 130
    local inferredMin, inferredSource = inferredMinimumStage(scene)
    scene.resolvedMinRelationshipStage = inferredMin
    scene.relationshipStagePolicySource = inferredSource

    if WolfBond.PairedDialogue and WolfBond.PairedDialogue.registerScene then
        WolfBond.PairedDialogue.registerScene(sceneId, scene)
        WolfBond.ChatterFramework.indexScene(sceneId, scene)
        return true, "registered"
    end

    return false, "paired_dialogue_missing"
end

function WolfBond.ChatterFramework.getActivePair()
    if WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord then
        local ok, pair = pcall(function() return WolfBond.BondIdentity.getActivePairRecord() end)
        if ok then return pair end
    end
    return nil
end

local function sceneIdeas(scene)
    local ideas = {}
    if type(scene) ~= "table" or type(scene.lines) ~= "table" then return ideas end
    for i = 1, #scene.lines do
        local line = scene.lines[i]
        if type(line) == "table" then
            local idea = line.idea or line.lineId
            if idea then ideas[#ideas + 1] = tostring(idea) end
        end
    end
    return ideas
end

function WolfBond.ChatterFramework.wasIdeaRecent(pairRecord, scene, cooldownMinutes)
    if not pairRecord or type(scene) ~= "table" then return false, "no_pair_or_scene" end
    cooldownMinutes = tonumber(cooldownMinutes) or tonumber(scene.ideaCooldownMinutes) or tonumber(WolfBond.Config.chatterIdeaCooldownMinutes) or 25
    if cooldownMinutes <= 0 then return false, "disabled" end

    local memory = getMemory()
    local pid = pairId(pairRecord)
    local now = nowHours()
    local ideas = sceneIdeas(scene)

    for i = 1, #ideas do
        local key = pid .. "::" .. ideas[i]
        local last = tonumber(memory.lastIdeaAt[key])
        if last and (now - last) < (cooldownMinutes / 60.0) then
            return true, "idea_cooldown:" .. ideas[i]
        end
    end

    return false, "ok"
end

function WolfBond.ChatterFramework.markIdeas(pairRecord, scene)
    if not pairRecord or type(scene) ~= "table" then return end
    local memory = getMemory()
    local pid = pairId(pairRecord)
    local now = nowHours()
    local ideas = sceneIdeas(scene)

    for i = 1, #ideas do
        memory.lastIdeaAt[pid .. "::" .. ideas[i]] = now
    end
    if scene.category then
        memory.lastCategoryAt[pid .. "::" .. tostring(scene.category)] = now
    end
    if scene.id then
        memory.lastSceneAt[pid .. "::" .. tostring(scene.id)] = now
    end
    transmitMemory()
end

function WolfBond.ChatterFramework.playScene(sceneId, opts)
    opts = opts or {}
    if WolfBond.Config.chatterFrameworkEnabled ~= true then return false, "disabled" end

    local pairRecord = opts.pairRecord or WolfBond.ChatterFramework.getActivePair()
    if not pairRecord then
        print("WolfBond_ChatterFramework: playScene failed scene=" .. tostring(sceneId) .. " reason=no_active_pair")
        return false, "no_active_pair"
    end

    local scene = WolfBond.PairedDialogue and WolfBond.PairedDialogue.getScene and WolfBond.PairedDialogue.getScene(sceneId) or nil
    if not scene then
        print("WolfBond_ChatterFramework: playScene failed scene=" .. tostring(sceneId) .. " reason=missing_scene")
        return false, "missing_scene"
    end

    local eligible, stageReason, stage = WolfBond.ChatterFramework.sceneRelationshipEligibility(scene, pairRecord)
    if not eligible then
        log("playScene stage-filtered scene=" .. tostring(sceneId) .. " stage=" .. tostring(stage) .. " reason=" .. tostring(stageReason))
        return false, stageReason
    end

    -- R14P4: all ambient chatter shares one presentation lane. This prevents
    -- unrelated categories from queueing back-to-back while another scene or
    -- direct exchange is still being presented. Urgent severity 4/5 material
    -- remains eligible to bypass this ambient quiet gate.
    local pd = WolfBond.PairedDialogue
    local nowTick = tonumber(pd and pd.tick or 0) or 0
    local severity = tonumber(scene.severity) or 1
    local urgentSeverity = tonumber(WolfBond.Config.chatterUrgentSeverity) or 4
    if opts.ignoreGlobalPace ~= true and severity < urgentSeverity then
        if pd and type(pd.isDialogueBusy) == "function" and pd.isDialogueBusy() == true then
            local perf = rawget(_G, "WolfBondPerf")
            if perf and perf.Count then perf.Count("dialogue.ambientBusySkip", 1) end
            return false, "dialogue_busy"
        end
        local quietUntil = tonumber(WolfBond.ChatterFramework.nextAmbientSceneTick) or 0
        if nowTick < quietUntil then
            local perf = rawget(_G, "WolfBondPerf")
            if perf and perf.Count then perf.Count("dialogue.ambientQuietSkip", 1) end
            return false, "global_quiet"
        end
    end

    if opts.ignoreIdeaCooldown ~= true then
        local recent, reason = WolfBond.ChatterFramework.wasIdeaRecent(pairRecord, scene, opts.ideaCooldownMinutes)
        if recent == true then
            print("WolfBond_ChatterFramework: playScene skipped scene=" .. tostring(sceneId) .. " reason=" .. tostring(reason))
            return false, reason
        end
    end

    local resolvedScene = resolvedSceneForStage(scene, pairRecord)
    -- HF71: apply name-matched spouse voice before the existing child-safety
    -- family augmenter. Original scene and scheduling metadata stay untouched.
    if WolfBond.BaylonScarlettPersonaDialogue
        and type(WolfBond.BaylonScarlettPersonaDialogue.transformScene) == "function" then
        local okVoice, voiceScene = pcall(
            WolfBond.BaylonScarlettPersonaDialogue.transformScene,
            resolvedScene, pairRecord)
        if okVoice and type(voiceScene) == "table" then resolvedScene = voiceScene end
    end

    if WolfBond.FamilyDialogueAugmenter
        and type(WolfBond.FamilyDialogueAugmenter.augmentScene) == "function" then

        local okFamily, familyScene, familyReason =
            pcall(WolfBond.FamilyDialogueAugmenter.augmentScene,
                resolvedScene, pairRecord, opts)

        if okFamily and type(familyScene) == "table" then
            resolvedScene = familyScene
        elseif not okFamily then
            print("[TDDUPFamilyChatter] transform failed scene="
                .. tostring(sceneId)
                .. " error=" .. tostring(familyScene))
        end
    end

    local originalScene = scene
    if resolvedScene ~= scene and WolfBond.PairedDialogue and WolfBond.PairedDialogue.scenes then
        WolfBond.PairedDialogue.scenes[tostring(sceneId)] = resolvedScene
    end
    local ok, reason = WolfBond.PairedDialogue.playScene(sceneId, pairRecord, {
        clearExisting = opts.clearExisting == true,
        startDelayTicks = opts.startDelayTicks,
        -- v1.1.24: severe danger/medical/child-safety scenes can retire
        -- pending AMBIENT dialogue; PD preserves manual/intro ownership.
        preemptAmbient = severity >= urgentSeverity
    })
    if resolvedScene ~= originalScene and WolfBond.PairedDialogue and WolfBond.PairedDialogue.scenes then
        WolfBond.PairedDialogue.scenes[tostring(sceneId)] = originalScene
    end

    if ok == true then
        WolfBond.ChatterFramework.markIdeas(pairRecord, scene)
        local perf = rawget(_G, "WolfBondPerf")
        if perf and perf.Count then perf.Count("dialogue.sceneAccepted", 1) end
        local severity = tonumber(scene.severity) or 1
        local urgentSeverity = tonumber(WolfBond.Config.chatterUrgentSeverity) or 4
        if opts.ignoreGlobalPace ~= true and severity < urgentSeverity then
            local pdTick = tonumber(WolfBond.PairedDialogue and WolfBond.PairedDialogue.tick or 0) or 0
            local quiet = tonumber(WolfBond.Config.chatterGlobalQuietTicks) or 1200
            WolfBond.ChatterFramework.nextAmbientSceneTick = math.max(
                tonumber(WolfBond.ChatterFramework.nextAmbientSceneTick) or 0,
                pdTick + quiet
            )
        end
    end

    return ok, reason
end

local function randomIndex(n)
    if n <= 1 then return 1 end
    if ZombRand then
        local ok, value = pcall(function() return ZombRand(n) end)
        if ok and tonumber(value) then return tonumber(value) + 1 end
    end
    return math.random(1, n)
end

local function containsValue(list, value)
    if type(list) ~= "table" then return false end
    value = tostring(value or "")
    for i = 1, #list do
        if tostring(list[i] or "") == value then return true end
    end
    return false
end

local function pushRecent(list, value, limit)
    list = type(list) == "table" and list or {}
    value = tostring(value or "")
    if value == "" then return list end
    local out = { value }
    for i = 1, #list do
        local old = tostring(list[i] or "")
        if old ~= "" and old ~= value then out[#out + 1] = old end
        if #out >= limit then break end
    end
    return out
end

local function sceneById(sceneId)
    return WolfBond.PairedDialogue and WolfBond.PairedDialogue.getScene
        and WolfBond.PairedDialogue.getScene(sceneId) or nil
end

-- Pair variants can register as nine different scene IDs while sharing the
-- SAME three opener sentences. Prevent repeated wording, not just scene IDs.
local function authoredLineText(scene, slot)
    local line = scene and scene.lines and scene.lines[slot] or nil
    if type(line) ~= "table" then return nil end
    local str = tostring(line.text or line.template or ""):lower()
    str = str:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    return str ~= "" and str or nil
end

local function sceneStartsWithPreferredRole(scene, preferredRole)
    if not preferredRole or preferredRole == "" then return true end
    if type(scene) ~= "table" or type(scene.lines) ~= "table" then return false end
    local first = scene.lines[1]
    return type(first) == "table"
        and tostring(first.speaker or "") == tostring(preferredRole)
end


-- HF67G3M29: speakerPattern is author intent, not decoration.
-- Resolve only patterns that can be proven from current actor state. If a pattern
-- cannot be resolved safely, return nil and preserve the historical random order.
local function safeNumberValue(value, fallback)
    if value == nil then return fallback end
    if type(value) == "number" then return value end
    local okDouble, doubleValue = pcall(function()
        if value.doubleValue then return value:doubleValue() end
        return nil
    end)
    if okDouble and doubleValue ~= nil then return doubleValue end
    local okParsed, parsed = pcall(function() return tonumber(tostring(value)) end)
    if okParsed and parsed ~= nil then return parsed end
    return fallback
end

local function pairActor(pairRecord, role)
    if not pairRecord or not WolfBond.PairedDialogue or not WolfBond.PairedDialogue.resolveSpeaker then
        return nil
    end
    local ok, actor = pcall(function()
        local resolved = WolfBond.PairedDialogue.resolveSpeaker(pairRecord, role)
        return resolved
    end)
    if ok then return actor end
    return nil
end

local function sameActor(a, b)
    if a == nil or b == nil then return false end
    if a == b then return true end
    if WolfBond.getCharacterKey then
        local okA, keyA = pcall(function() return WolfBond.getCharacterKey(a) end)
        local okB, keyB = pcall(function() return WolfBond.getCharacterKey(b) end)
        if okA and okB and keyA ~= nil and keyB ~= nil then
            return tostring(keyA) == tostring(keyB)
        end
    end
    return false
end

local function roleForActor(pairRecord, actor)
    if not actor then return nil end
    local a = pairActor(pairRecord, "spouseA")
    if sameActor(actor, a) then return "spouseA" end
    local b = pairActor(pairRecord, "spouseB")
    if sameActor(actor, b) then return "spouseB" end
    return nil
end

local function actorVehicle(actor)
    if not actor then return nil end
    local okIn, inVehicle = pcall(function()
        if actor.isInVehicle then return actor:isInVehicle() == true end
        return nil
    end)
    if okIn and inVehicle == false then return nil end

    local okVehicle, vehicle = pcall(function()
        if actor.getVehicle then return actor:getVehicle() end
        if actor.getCurrentVehicle then return actor:getCurrentVehicle() end
        return nil
    end)
    if okVehicle then return vehicle end
    return nil
end

local function driverRole(pairRecord)
    local a = pairActor(pairRecord, "spouseA")
    local b = pairActor(pairRecord, "spouseB")
    local va = actorVehicle(a)
    local vb = actorVehicle(b)
    local vehicle = va or vb
    if not vehicle then return nil end

    local ok, driver = pcall(function()
        if vehicle.getDriver then return vehicle:getDriver() end
        if vehicle.getCharacter then return vehicle:getCharacter(0) end
        return nil
    end)
    if not ok or not driver then return nil end
    return roleForActor(pairRecord, driver)
end

local function actorModData(actor)
    if not actor or not actor.getModData then return nil end
    local ok, md = pcall(function() return actor:getModData() end)
    if ok and type(md) == "table" then return md end
    return nil
end

local function pregnancyFlags(actor)
    local md = actorModData(actor)
    if not md then return false, false end

    local active, postpartum = false, false
    local sources = {
        md.WolfBondPregnancyState,
        md.WolfBondPregnancyFeatureBridge,
        md.WolfBondPrivatePregnancy,
        md.TDDUPPostpartumRecovery
    }
    for i = 1, #sources do
        local s = sources[i]
        if type(s) == "table" then
            if s.active == true or s.pregnant == true or s.isPregnant == true then active = true end
            if s.postpartum == true or (i == 4 and s.active == true) then postpartum = true end
        end
    end
    return active, postpartum
end

local function pregnantRole(pairRecord)
    local a = pairActor(pairRecord, "spouseA")
    local b = pairActor(pairRecord, "spouseB")
    local pa = select(1, pregnancyFlags(a))
    local pb = select(1, pregnancyFlags(b))
    if pa == true and pb ~= true then return "spouseA" end
    if pb == true and pa ~= true then return "spouseB" end
    return nil
end

local function recoveringRole(pairRecord)
    local a = pairActor(pairRecord, "spouseA")
    local b = pairActor(pairRecord, "spouseB")
    local _, ra = pregnancyFlags(a)
    local _, rb = pregnancyFlags(b)
    if ra == true and rb ~= true then return "spouseA" end
    if rb == true and ra ~= true then return "spouseB" end
    return nil
end

local function bodyDamage(actor)
    if not actor or not actor.getBodyDamage then return nil end
    local ok, bd = pcall(function() return actor:getBodyDamage() end)
    if ok then return bd end
    return nil
end

local function safeBodyValue(actor, methodName, fallback)
    local bd = bodyDamage(actor)
    if not bd then return fallback end
    local fn = bd[methodName]
    if type(fn) ~= "function" then return fallback end
    local ok, value = pcall(fn, bd)
    if not ok then return fallback end
    return safeNumberValue(value, fallback)
end

local function injuryScore(actor)
    if not actor then return -1 end
    local health = safeBodyValue(actor, "getOverallBodyHealth", nil)
    if health == nil then health = safeBodyValue(actor, "getHealth", 100) end
    if health ~= nil and health <= 1 then health = health * 100 end
    local pain = safeBodyValue(actor, "getPainLevel", 0) or 0
    return math.max(0, 100 - (health or 100)) + math.max(0, pain)
end

local function injuredRole(pairRecord)
    local a = pairActor(pairRecord, "spouseA")
    local b = pairActor(pairRecord, "spouseB")
    local sa, sb = injuryScore(a), injuryScore(b)
    if math.abs(sa - sb) < 1 then return nil end
    if sa > sb then return "spouseA" end
    return "spouseB"
end

local function sicknessScore(actor)
    if not actor then return -1 end
    local food = safeBodyValue(actor, "getFoodSicknessLevel", 0) or 0
    local infection = safeBodyValue(actor, "getInfectionLevel", 0) or 0
    local temp = safeBodyValue(actor, "getTemperature", 37) or 37
    return math.max(0, food) + math.max(0, infection)
        + math.max(0, math.abs(temp - 37.0) * 10)
end

local function sickRole(pairRecord)
    local a = pairActor(pairRecord, "spouseA")
    local b = pairActor(pairRecord, "spouseB")
    local sa, sb = sicknessScore(a), sicknessScore(b)
    if math.abs(sa - sb) < 0.5 then return nil end
    if sa > sb then return "spouseA" end
    return "spouseB"
end

local function moodScore(actor)
    if not actor then return -1 end
    local unhappy = safeBodyValue(actor, "getUnhappynessLevel", nil)
    if unhappy == nil then unhappy = safeBodyValue(actor, "getUnhappinessLevel", 0) end
    local stats = nil
    local okStats, st = pcall(function()
        if actor.getStats then return actor:getStats() end
        return nil
    end)
    if okStats then stats = st end
    local stress = 0
    if stats and stats.getStress then
        local okStress, value = pcall(function() return stats:getStress() end)
        if okStress then stress = safeNumberValue(value, 0) or 0 end
    end
    return math.max(0, unhappy or 0) + math.max(0, stress * 100)
end

local function distressedRole(pairRecord)
    local a = pairActor(pairRecord, "spouseA")
    local b = pairActor(pairRecord, "spouseB")
    local sa, sb = moodScore(a), moodScore(b)
    if math.abs(sa - sb) < 1 then return nil end
    if sa > sb then return "spouseA" end
    return "spouseB"
end

local function distanceBetween(a, b)
    if not a or not b then return nil end
    local ok, value = pcall(function()
        local ax = safeNumberValue(a:getX(), 0) or 0
        local ay = safeNumberValue(a:getY(), 0) or 0
        local bx = safeNumberValue(b:getX(), 0) or 0
        local by = safeNumberValue(b:getY(), 0) or 0
        local dx, dy = ax - bx, ay - by
        return math.sqrt(dx * dx + dy * dy)
    end)
    if ok then return value end
    return nil
end

local function caregiverNearerRole(pairRecord)
    if not WolfBond.FamilyDialogueAugmenter
        or type(WolfBond.FamilyDialogueAugmenter.resolveChild) ~= "function" then
        return nil
    end
    local okChild, child = pcall(WolfBond.FamilyDialogueAugmenter.resolveChild)
    if not okChild or not child then return nil end

    local a = pairActor(pairRecord, "spouseA")
    local b = pairActor(pairRecord, "spouseB")
    local da, db = distanceBetween(a, child), distanceBetween(b, child)
    if da == nil or db == nil or math.abs(da - db) < 0.25 then return nil end
    if da < db then return "spouseA" end
    return "spouseB"
end

local function resolveSpeakerPatternRole(pattern, pairRecord)
    pattern = tostring(pattern or "either_spouse")
    if pattern == "" or pattern == "either_spouse" then return nil, "either" end

    if pattern == "driver_starts" then
        return driverRole(pairRecord), "driver"
    elseif pattern == "pregnant_spouse_first" then
        return pregnantRole(pairRecord), "pregnancy"
    elseif pattern == "recovering_spouse_first" then
        return recoveringRole(pairRecord), "postpartum"
    elseif pattern == "injured_spouse_first" then
        return injuredRole(pairRecord), "injury"
    elseif pattern == "sick_spouse_starts" then
        return sickRole(pairRecord), "sickness"
    elseif pattern == "sad_spouse_starts" or pattern == "distressed_spouse_starts" then
        return distressedRole(pairRecord), "distress"
    elseif pattern == "caregiver_or_nearer_spouse_first" then
        return caregiverNearerRole(pairRecord), "child_nearer"
    end

    -- Action-owner patterns such as finder/cook/builder/worker/crafter/searcher
    -- cannot be inferred safely from static actor state. They require a future
    -- event-owner signal; leave them random rather than assigning the wrong spouse.
    return nil, "unsupported:" .. pattern
end

local function preferredRoleForList(list, pairRecord, explicitRole)
    if explicitRole and tostring(explicitRole) ~= "" then
        return tostring(explicitRole), "explicit"
    end
    if type(list) ~= "table" then return nil, "no_list" end

    for i = 1, #list do
        local scene = sceneById(list[i])
        if scene and scene.speakerPattern then
            local role, why = resolveSpeakerPatternRole(scene.speakerPattern, pairRecord)
            if role then
                log("speakerPattern resolved pattern=" .. tostring(scene.speakerPattern)
                    .. " role=" .. tostring(role) .. " reason=" .. tostring(why))
                return role, why
            end
            return nil, why
        end
    end
    return nil, "no_pattern"
end

local function pickSceneId(list, pairRecord, category, subcategory, severity, preferredSpeakerRole)
    if type(list) ~= "table" or #list == 0 then return nil, nil end

    local memory = getMemory()
    local bucket = pairId(pairRecord) .. "::" .. tostring(category or "")
        .. "::" .. tostring(subcategory or "general") .. "::" .. tostring(severity or "any")
    local recentScenes = memory.recentSceneByBucket[bucket] or {}
    local recentSelections = memory.recentSelectionByBucket[bucket] or {}
    local recentOpenings = memory.recentOpeningTextByBucket[bucket] or {}
    local recentReplies = memory.recentReplyTextByBucket[bucket] or {}

    local candidates = {}
    for i = 1, #list do
        local sceneId = tostring(list[i] or "")
        local scene = sceneById(sceneId)
        local selectionValue = scene and scene.selectionValue and tostring(scene.selectionValue) or nil
        local blockedScene = containsValue(recentScenes, sceneId)
        local blockedSelection = selectionValue and containsValue(recentSelections, selectionValue) or false
        local opening = authoredLineText(scene, 1)
        local reply = authoredLineText(scene, 2)
        local repeatedOpening = opening and containsValue(recentOpenings, opening)
        local repeatedReply = reply and containsValue(recentReplies, reply)
        local eligible = scene and WolfBond.ChatterFramework.sceneRelationshipEligibility(scene, pairRecord) or false
        local preferredOk = sceneStartsWithPreferredRole(scene, preferredSpeakerRole)
        if eligible and preferredOk and not blockedScene and not blockedSelection
            and not repeatedOpening and not repeatedReply then
            candidates[#candidates + 1] = sceneId
        end
    end

    -- If a three-line pack exhausts the exact wording choices, first relax
    -- the reply, then the opening; never silence an eligible warning.
    if #candidates == 0 then
        local lastScene = recentScenes[1]
        for i = 1, #list do
            local sceneId = tostring(list[i] or "")
            local scene = sceneById(sceneId)
            local opening = authoredLineText(scene, 1)
            local eligible = scene and WolfBond.ChatterFramework.sceneRelationshipEligibility(scene, pairRecord) or false
            local preferredOk = sceneStartsWithPreferredRole(scene, preferredSpeakerRole)
            if eligible and preferredOk and sceneId ~= tostring(lastScene or "")
                and (not opening or not containsValue(recentOpenings, opening)) then
                candidates[#candidates + 1] = sceneId
            end
        end
    end
    if #candidates == 0 then
        local lastScene = recentScenes[1]
        for i = 1, #list do
            local sceneId = tostring(list[i] or "")
            local scene = sceneById(sceneId)
            local reply = authoredLineText(scene, 2)
            local eligible = scene and WolfBond.ChatterFramework.sceneRelationshipEligibility(scene, pairRecord) or false
            local preferredOk = sceneStartsWithPreferredRole(scene, preferredSpeakerRole)
            if eligible and preferredOk and sceneId ~= tostring(lastScene or "")
                and (not reply or not containsValue(recentReplies, reply)) then
                candidates[#candidates + 1] = sceneId
            end
        end
    end
    -- Preserve the original fallback for small/urgent buckets.
    if #candidates == 0 then
        local lastScene = recentScenes[1]
        for i = 1, #list do
            local sceneId = tostring(list[i] or "")
            local scene = sceneById(sceneId)
            local eligible = scene and WolfBond.ChatterFramework.sceneRelationshipEligibility(scene, pairRecord) or false
            local preferredOk = sceneStartsWithPreferredRole(scene, preferredSpeakerRole)
            if eligible and preferredOk and sceneId ~= tostring(lastScene or "") then candidates[#candidates + 1] = sceneId end
        end
    end
    if #candidates == 0 then
        for i = 1, #list do
            local sceneId = tostring(list[i] or "")
            local scene = sceneById(sceneId)
            local eligible = scene and WolfBond.ChatterFramework.sceneRelationshipEligibility(scene, pairRecord) or false
            local preferredOk = sceneStartsWithPreferredRole(scene, preferredSpeakerRole)
            if eligible and preferredOk then candidates[#candidates + 1] = sceneId end
        end
    end
    if #candidates == 0 then return nil, bucket, "relationship_stage_filtered" end

    return candidates[randomIndex(#candidates)], bucket, "ok"
end

local function markScenePick(pairRecord, sceneId, bucket)
    if not pairRecord or not sceneId or not bucket then return end
    local memory = getMemory()
    memory.recentSceneByBucket[bucket] = pushRecent(
        memory.recentSceneByBucket[bucket], sceneId, 3)

    local scene = sceneById(sceneId)
    if scene and scene.selectionValue then
        memory.recentSelectionByBucket[bucket] = pushRecent(
            memory.recentSelectionByBucket[bucket], scene.selectionValue, 3)
    end
    local opening = authoredLineText(scene, 1)
    local reply = authoredLineText(scene, 2)
    if opening then
        memory.recentOpeningTextByBucket[bucket] = pushRecent(
            memory.recentOpeningTextByBucket[bucket], opening, 2)
    end
    if reply then
        memory.recentReplyTextByBucket[bucket] = pushRecent(
            memory.recentReplyTextByBucket[bucket], reply, 2)
    end
    transmitMemory()
end

function WolfBond.ChatterFramework.findScenes(category, subcategory, severity)
    local cat = tostring(category or "")
    local sub = tostring(subcategory or "general")
    local sev = tonumber(severity) or nil

    local byCat = WolfBond.ChatterFramework.sceneIndex[cat]
    if not byCat then return {} end
    local bySub = byCat[sub]
    if not bySub then return {} end

    local result = {}
    if sev then
        local list = bySub[sev]
        if type(list) == "table" then
            for i = 1, #list do result[#result + 1] = list[i] end
        end
    else
        for _, list in pairs(bySub) do
            if type(list) == "table" then
                for i = 1, #list do result[#result + 1] = list[i] end
            end
        end
    end
    return result
end

function WolfBond.ChatterFramework.playByCategory(category, subcategory, severity, opts)
    opts = opts or {}
    local pairRecord = opts.pairRecord or WolfBond.ChatterFramework.getActivePair()
    local list = WolfBond.ChatterFramework.findScenes(category, subcategory, severity)
    local preferredRole, roleReason = preferredRoleForList(
        list, pairRecord, opts.preferredSpeakerRole)
    local sceneId, bucket, pickReason = pickSceneId(
        list, pairRecord, category, subcategory, severity, preferredRole)
    if not sceneId then
        log("no eligible scene category=" .. tostring(category) .. " subcategory=" .. tostring(subcategory)
            .. " severity=" .. tostring(severity) .. " reason=" .. tostring(pickReason))
        return false, tostring(pickReason or "no_scene")
    end
    opts.pairRecord = pairRecord
    local ok, reason = WolfBond.ChatterFramework.playScene(sceneId, opts)
    if ok == true then markScenePick(pairRecord, sceneId, bucket) end
    return ok, reason
end

function WolfBond.ChatterFramework.printRegistry()
    print("===== WolfBond Chatter Framework Registry =====")
    print("version=" .. tostring(WolfBond.ChatterFramework.version))
    for category, def in pairs(WolfBond.ChatterFramework.categories or {}) do
        print("category=" .. tostring(category) .. " desc=" .. tostring(def and def.description))
        local byCat = WolfBond.ChatterFramework.sceneIndex[category] or {}
        for subcategory, bySeverity in pairs(byCat) do
            for severity, scenes in pairs(bySeverity) do
                print("  subcategory=" .. tostring(subcategory) .. " severity=" .. tostring(severity) .. " scenes=" .. tostring(table.concat(scenes, ", ")))
            end
        end
    end
    print("===== End Chatter Registry =====")
end

-- v30a chatter framework repair:
-- The live v30a file was aborting around the inline debug-scene registration block.
-- Keep the production registry/playback API intact, but remove debug scene registration
-- so chatter packs can load and register their real dialogue scenes.

function WolfBond.ChatterFramework.registerDebugScenes()
    WolfBond.ChatterFramework.debugScenesDisabled = true
    print("WolfBond_ChatterFramework: debug scene registration disabled by v30a repair")
    return false, "debug_scenes_disabled"
end

function WolfBond.ChatterFramework.playDebugCombat()
    return false, "debug_scenes_disabled"
end

function WolfBond.ChatterFramework.playDebugCombatUrgent()
    return false, "debug_scenes_disabled"
end

function WolfBond.ChatterFramework.playDebugInjury()
    return false, "debug_scenes_disabled"
end

function WolfBond.ChatterFramework.playDebugBond()
    return false, "debug_scenes_disabled"
end

function WolfBond.ChatterFramework.playDebugSequence()
    print("WolfBond_ChatterFramework: debug sequence disabled by v30a repair")
    return false, "debug_scenes_disabled"
end

function WolfBond.ChatterFramework.onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    -- Context debug menu intentionally disabled in this repair build.
    -- Production chatter packs do not need this menu.
    return
end

WolfBond.ChatterFramework.registerDefaultCategories()
WolfBond.ChatterFramework.registerDebugScenes()

print("WolfBond_ChatterFramework: LOADED - hf54-relationship-tiering stageFilter=true variants=true preCooldown=true categories=10 debugScenes=disabled")
