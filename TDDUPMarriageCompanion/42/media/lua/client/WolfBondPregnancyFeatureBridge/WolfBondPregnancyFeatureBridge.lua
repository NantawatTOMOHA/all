require "ISUI/ISContextMenu"
require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISTimedActionQueue"


-- WolfBond Pregnancy Feature Bridge
-- v1.1 complete pregnancy gameplay arc + BabyCare birth handoff: testing, progression, care, symptoms, birth prep, labor, postpartum, and Dev Tools handoff
--
-- Purpose:
--   This bridge deliberately avoids the cosmetic morph lock problem.
--   It keeps pregnancy gameplay moving forward: month progression, spouse support,
--   month education, doctor/nurse variants, mild effects, and birth-preview hooks.
--
-- Public API:
--   WolfBondPregnancyFeatureBridge.startPregnancy(player, reason)
--   WolfBondPregnancyFeatureBridge.endPregnancy(player, reason)
--   WolfBondPregnancyFeatureBridge.setMonth(player, month, reason)
--   WolfBondPregnancyFeatureBridge.advanceMonth(player, reason)
--   WolfBondPregnancyFeatureBridge.clearDebugMonthOverride(player)
--   WolfBondPregnancyFeatureBridge.printStatus(player, reason)
--   WolfBondPregnancyFeatureBridge.triggerLaborPreview(player, reason)
--   WolfBondPregnancyFeatureBridge.completeBirthPreview(player, reason)
--   WolfBondPregnancyFeatureBridge.usePregnancyTestAtToilet(player, toiletObject, testItem)
--   WolfBondPregnancyFeatureBridge.reactToPregnancyTestResult(player, result, days, note, reason)
--
-- Safety:
--   * Adult-only guard blocks obvious WolfBondChildhood/WolfBond age values under 18.
--   * No hard dependency on PregnancyCore, BabyCare, ChatterFramework, MoodleFramework, direct visual morph service, or TrueModelZ.
--   * Effects are intentionally mild; this is a game/simulation layer, not medical advice.
--   * BabyCare handoff is wired safely: if WolfBondBabyCare.CreateNewborn exists, complete birth creates one BabyCare newborn item and marks it for naming.

local _hf56WBP = nil
pcall(function() _hf56WBP = require "WolfBondPrivatePlatform/WBP_Config" end)
local _hf56PregnancyConfig = (_hf56WBP and _hf56WBP.Config) or (WolfBondPrivatePlatform and WolfBondPrivatePlatform.Config) or {}
local _hf56DurationDays = math.max(9, tonumber(_hf56PregnancyConfig.PregnancyDurationDays) or 90)
local _hf56DaysPerMonth = _hf56DurationDays / 9

WolfBondPregnancyFeatureBridge = WolfBondPregnancyFeatureBridge or {}
local WBF = WolfBondPregnancyFeatureBridge

WBF.VERSION = "1.4a-hf67a-female-carrier-dialogue-owner"
WBF.MODDATA_KEY = "WolfBondPregnancyFeatureBridge"

WBF.PRENATAL_VITAMINS_FULLTYPE = "Base.WolfBondPrenatalVitamins"
WBF.PREGNANCY_SNACK_FULLTYPE = "Base.WolfBondPregnancySnackPack"
WBF.ELECTROLYTE_DRINK_FULLTYPE = "Base.WolfBondElectrolyteDrink"
WBF.PREGNANCY_SUPPORT_PILLOW_FULLTYPE = "Base.WolfBondPregnancySupportPillow"
WBF.BIRTH_KIT_FULLTYPE = "Base.WolfBondBirthKit"
WBF.CLEAN_TOWELS_FULLTYPE = "Base.WolfBondCleanTowels"
WBF.RECEIVING_BLANKET_FULLTYPE = "Base.WolfBondReceivingBlanket"
WBF.POSTPARTUM_RECOVERY_PACK_FULLTYPE = "Base.WolfBondPostpartumRecoveryPack"
WBF.NEWBORN_CARE_RECORD_FULLTYPE = "Base.WolfBondNewbornCareRecord"

WBF.SETTINGS = WBF.SETTINGS or {
    debug = true,
    autoProgressionEnabled = true,
    durationDays = _hf56DurationDays,
    daysPerMonth = _hf56DaysPerMonth,
    updateEveryTenMinutes = true,
    overheadDialogue = true,
    spouseDialogue = true,
    educationalConsoleText = true,
    mildStatEffects = true,
    statusCardInConsole = true,
    debugMenuVisible = false, -- p5h: hidden; use TDDUP Dev Tools or WolfBond Debug / Archive fallback
    adultOnly = true,

    pregnancyTestEnabled = true,
    pregnancyTestRequiresToilet = true,
    pregnancyTestDetectAfterDays = 7,
    pregnancyTestFaintPositiveBeforeDays = 14,
    pregnancyTestTime = 220,
    pregnancyTestConsumeOnUse = true,
    pregnancyTestPharmacyLoot = true,
    pregnancyTestInventoryDebugFallback = true,
    pregnancyTestPartnerReaction = true,
    pregnancyTestPartnerEffects = true,
    pregnancyTestMedicalDialogue = true,

    -- Chatterbox-style delivery. This does not require the full ChatterFramework;
    -- it attempts a safe adapter if present and always falls back to formatted overhead Say() lines.
    chatterboxStyleDialogue = true,
    chatterboxNativeAdapter = true,
    chatterboxFallbackSay = true,
    chatterboxPrefixLines = true,
    chatterboxDebug = false,

    -- Early/mid/late pregnancy symptom layer. These are mild survival-flavor prompts first;
    -- real MoodleFramework icons should remain a separate integration step.
    symptomSystemEnabled = true,
    symptomAutoPrompts = true,
    symptomCheckGapHours = 6,
    symptomAutoChancePercent = 18,
    symptomPartnerResponse = true,
    symptomEffects = true,
    symptomConsoleEducation = true,

    -- Daily prenatal care routine. This is gameplay-flavor support, not medical advice.
    prenatalCareEnabled = true,
    prenatalVitaminEnabled = true,
    prenatalVitaminTime = 100,
    prenatalVitaminOncePerHours = 20,
    prenatalVitaminPartnerDialogue = true,
    prenatalVitaminEffects = true,
    prenatalCareCheckEnabled = true,
    prenatalCareCheckEffects = true,
    prenatalCareCheckDialogue = true,
    prenatalCareAutoCheck = false,
    prenatalCareAutoCheckGapHours = 24,

    -- Cravings/hydration support. This is deliberately light-touch:
    -- spouse dialogue + simple inventory items + modData tracking, no pathing or automatic looting.
    cravingCareEnabled = true,
    cravingAutoPrompts = true,
    cravingAutoChancePercent = 14,
    cravingCheckGapHours = 8,
    cravingEffects = true,
    cravingSnackEnabled = true,
    hydrationCareEnabled = true,
    hydrationDrinkEnabled = true,

    -- Rest/strain care. This is a gameplay support routine for late pregnancy:
    -- short rest checks, reduced exertion flavor, spouse reassurance, and mild stat recovery.
    restCareEnabled = true,
    restCareAutoPrompts = true,
    restCareAutoChancePercent = 12,
    restCareCheckGapHours = 8,
    restCareEffects = true,
    restCareSupportPillowEnabled = true,

    -- Do not auto-complete birth. Month 9 sets labor-ready state; birth remains manual/debug until BabyCare wiring.
    autoLaborAtDueDate = true,
    autoCompleteBirth = false,

    -- Keep chatter from becoming spammy.
    minDialogueGapHours = 12,
}

local function log(msg)
    print("[WolfBondPregnancyFeatureBridge] " .. tostring(msg))
end

local function clamp(n, lo, hi)
    n = tonumber(n) or lo
    if n < lo then return lo end
    if n > hi then return hi end
    return n
end

local function round2(n)
    n = tonumber(n) or 0
    return math.floor(n * 100 + 0.5) / 100
end

local function safeCall(label, fn)
    local ok, result = pcall(fn)
    if not ok then
        log("safeCall failed " .. tostring(label) .. " err=" .. tostring(result))
        return nil
    end
    return result
end

local function nowHours()
    if GameTime and GameTime.getInstance then
        local gt = GameTime:getInstance()
        if gt and gt.getWorldAgeHours then
            return tonumber(gt:getWorldAgeHours()) or 0
        end
    end
    return 0
end

local function getPlayerName(player)
    if not player then return "nil" end

    -- v1.1d: prefer the character descriptor name over getUsername().
    -- Build 42 local switched spouses may report a generic username such as "Bob"
    -- even when the spouse descriptor/UI name is Jackson Baumgardner.
    local forename = safeCall("getForename", function()
        if player.getDescriptor and player:getDescriptor() and player:getDescriptor().getForename then
            return player:getDescriptor():getForename()
        end
        return nil
    end)
    local surname = safeCall("getSurname", function()
        if player.getDescriptor and player:getDescriptor() and player:getDescriptor().getSurname then
            return player:getDescriptor():getSurname()
        end
        return nil
    end)
    local full = tostring(forename or "") .. " " .. tostring(surname or "")
    full = string.gsub(full, "^%s+", "")
    full = string.gsub(full, "%s+$", "")
    if full ~= "" then return full end

    local username = safeCall("getUsername", function()
        if player.getUsername then return player:getUsername() end
        return nil
    end)
    if username and username ~= "" then return tostring(username) end

    return tostring(player)
end

local function say(player, text)
    if not WBF.SETTINGS.overheadDialogue then return end
    if not player or not text or text == "" then return end
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok, result = safeCall("WolfBond.PairedDialogue.say", function()
            return WolfBond.PairedDialogue.say(player, text, nil)
        end)
        if ok and result ~= false then return end
    end
    safeCall("Say", function()
        if player.Say then player:Say(text) end
    end)
end

-- ---------------------------------------------------------------------------
-- Chatterbox-style dialogue adapter
-- ---------------------------------------------------------------------------
-- The user's WolfBond stack already has a paired/chatterbox renderer in some builds.
-- Because those internal APIs have changed across test branches, this bridge uses a
-- very defensive adapter: try common public names, then fall back to clear role-tagged
-- overhead Say() lines. No hard dependency and no hard crash if the chatter module is absent.
WBF.CHATTERBOX_HISTORY = WBF.CHATTERBOX_HISTORY or {}

local function roleName(player, fallback)
    local n = getPlayerName(player)
    if n and n ~= "nil" and n ~= "" then return n end
    return fallback or "Partner"
end

local function resolveRoleForCharacter(character, fallbackRole)
    if character and WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.resolveRoleForCharacter then
        local role = safeCall("PregnancyFeatureBridge.resolveRoleForCharacter", function()
            return WolfBond.PairedDialogue.resolveRoleForCharacter(character, fallbackRole)
        end)
        if role and role ~= "" then return tostring(role) end
    end
    return fallbackRole
end

local getLikelySpouse -- v1.2a forward declaration: resolveSpouseForDialogue is defined before getLikelySpouse below

local function resolveSpouseForDialogue(player, spouse)
    -- v1.1d: always prefer the active WolfBond pair. If an older call already
    -- passed a spouse from getSpecificPlayer() and it is not the active bonded partner,
    -- correct it before building the chatter scene.
    local bonded = getLikelySpouse(player)
    if bonded then return bonded end

    if spouse then return spouse end
    if not player then return nil end

    if getSpecificPlayer then
        for i = 0, 3 do
            local p = safeCall("getSpecificPlayer spouse scan " .. tostring(i), function() return getSpecificPlayer(i) end)
            if p and p ~= player then return p end
        end
    end

    if IsoPlayer and IsoPlayer.getPlayers then
        local players = safeCall("IsoPlayer.getPlayers spouse scan", function() return IsoPlayer.getPlayers() end)
        if players and players.size and players.get then
            for i = 0, players:size() - 1 do
                local p = players:get(i)
                if p and p ~= player then return p end
            end
        end
    end

    return nil
end

local function buildChatterScene(category, key, player, spouse, playerLine, spouseLine, meta)
    meta = meta or {}
    spouse = resolveSpouseForDialogue(player, spouse)
    -- Role safety: partner-authored lines must never fall back onto the carrier.
    if not spouse then spouseLine = nil end
    local playerRole = resolveRoleForCharacter(player, "spouseA")
    local spouseRole = resolveRoleForCharacter(spouse, "spouseB")
    return {
        source = "WolfBondPregnancyFeatureBridge",
        version = WBF.VERSION,
        category = tostring(category or "pregnancy"),
        key = tostring(key or "event"),
        scene = tostring(category or "pregnancy") .. "." .. tostring(key or "event"),
        speakerA = player,
        speakerB = spouse,
        player = player,
        spouse = spouse,
        subject = player,
        partner = spouse,
        playerName = roleName(player, "Me"),
        spouseName = roleName(spouse, "Partner"),
        playerLine = playerLine,
        spouseLine = spouseLine,
        lines = {
            { role = playerRole, speaker = playerRole, actor = player, text = playerLine },
            { role = spouseRole, speaker = spouseRole, actor = spouse, text = spouseLine },
        },
        meta = meta,
        worldAgeHours = nowHours(),
    }
end

local function tryWolfBondPairedDialogue(scene)
    if not WBF.SETTINGS.chatterboxNativeAdapter then return false end
    if not (WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say) then return false end

    local delivered = false

    if scene.player and scene.playerLine and scene.playerLine ~= "" then
        local role = resolveRoleForCharacter(scene.player, "spouseA")
        local ok, result = pcall(function() return WolfBond.PairedDialogue.say(scene.player, scene.playerLine, role) end)
        if ok and result ~= false then delivered = true end
    end

    if scene.spouse and scene.spouseLine and scene.spouseLine ~= "" then
        local role = resolveRoleForCharacter(scene.spouse, "spouseB")
        local ok, result = pcall(function() return WolfBond.PairedDialogue.say(scene.spouse, scene.spouseLine, role) end)
        if ok and result ~= false then delivered = true end
    end

    return delivered
end

local function tryNativeChatterbox(scene)
    if not WBF.SETTINGS.chatterboxNativeAdapter then return false end

    local adapters = {
        { name = "WolfBond.PairedDialogue", obj = WolfBond and WolfBond.PairedDialogue or nil },
        { name = "WolfBond.ChatterFramework", obj = WolfBond and WolfBond.ChatterFramework or nil },
        { name = "WolfBond_PairedDialogue", obj = rawget(_G, "WolfBond_PairedDialogue") },
        { name = "WolfBond_ChatterFramework", obj = rawget(_G, "WolfBond_ChatterFramework") },
        { name = "WolfBondChatterFramework", obj = rawget(_G, "WolfBondChatterFramework") },
        { name = "WolfBondChatterbox", obj = rawget(_G, "WolfBondChatterbox") },
    }

    local function tryCall(label, fn, ...)
        if type(fn) ~= "function" then return false end
        local ok, result = pcall(fn, ...)
        if ok then
            if WBF.SETTINGS.chatterboxDebug then
                log("Native chatterbox adapter accepted " .. tostring(label) .. " result=" .. tostring(result))
            end
            return true
        end
        if WBF.SETTINGS.chatterboxDebug then
            log("Native chatterbox adapter failed " .. tostring(label) .. " err=" .. tostring(result))
        end
        return false
    end

    local names = {
        "queueScene", "QueueScene", "playScene", "PlayScene",
        "queue", "Queue", "play", "Play",
        "emit", "Emit", "trigger", "Trigger",
        "show", "Show", "sayPair", "SayPair",
    }

    for _, adapter in ipairs(adapters) do
        local obj = adapter.obj
        if type(obj) == "table" then
            for _, name in ipairs(names) do
                local fn = obj[name]
                if type(fn) == "function" then
                    if tryCall(adapter.name .. "." .. name .. "(scene)", fn, scene) then return true end
                    if tryCall(adapter.name .. "." .. name .. "(obj,scene)", fn, obj, scene) then return true end
                    if tryCall(adapter.name .. "." .. name .. "(category,key,scene)", fn, scene.category, scene.key, scene) then return true end
                end
            end
        end
    end

    return false
end

function WBF.emitPairedDialogue(category, key, player, spouse, playerLine, spouseLine, meta)
    -- v0.6 compatibility repair:
    -- Older feature calls used WBF.emitPairedDialogue(player, spouse, { category=..., key=..., playerLine=..., spouseLine=... }).
    -- The original v0.4/v0.5 adapter expected WBF.emitPairedDialogue(category, key, player, spouse, playerLine, spouseLine, meta).
    -- Accept both forms so logs no longer show category=IsoPlayer{...}.
    if type(player) == "table" and player.category then
        local data = player
        local actualPlayer = category
        local actualSpouse = key
        category = data.category or "pregnancy"
        key = data.key or data.reason or "event"
        player = actualPlayer
        spouse = actualSpouse
        playerLine = data.playerLine or data.selfLine or data.line
        spouseLine = data.spouseLine or data.partnerLine
        meta = data
    end

    local scene = buildChatterScene(category, key, player, spouse, playerLine, spouseLine, meta)
    table.insert(WBF.CHATTERBOX_HISTORY, scene)
    if #WBF.CHATTERBOX_HISTORY > 20 then
        table.remove(WBF.CHATTERBOX_HISTORY, 1)
    end

    local deliveredNative = tryWolfBondPairedDialogue(scene) or tryNativeChatterbox(scene)

    -- Fallback intentionally looks like a tiny chatterbox transcript rather than bare one-off speech.
    if not deliveredNative and WBF.SETTINGS.chatterboxFallbackSay then
        local prefix = WBF.SETTINGS.chatterboxPrefixLines
        if playerLine and playerLine ~= "" then
            local text = playerLine
            if prefix then text = "[WB Pregnancy] " .. tostring(scene.playerName) .. ": " .. text end
            say(player, text)
        end
        if spouse and spouseLine and spouseLine ~= "" then
            local text = spouseLine
            if prefix then text = "[WB Pregnancy] " .. tostring(scene.spouseName) .. ": " .. text end
            say(spouse, text)
        end
    end

    log("Chatterbox scene category=" .. tostring(scene.category)
        .. " key=" .. tostring(scene.key)
        .. " native=" .. tostring(deliveredNative)
        .. " player=" .. tostring(scene.playerName)
        .. " spouse=" .. tostring(scene.spouseName))
    return true
end

function WBF.printChatterboxStatus()
    log("---- Chatterbox Adapter Status ----")
    local names = { "WolfBond_PairedDialogue", "WolfBond_ChatterFramework", "WolfBondChatterFramework", "WolfBondChatterbox" }
    for _, name in ipairs(names) do
        local obj = rawget(_G, name)
        log(name .. "=" .. tostring(type(obj)))
        if type(obj) == "table" then
            local keys = {}
            for k, v in pairs(obj) do
                if type(v) == "function" then table.insert(keys, tostring(k)) end
            end
            table.sort(keys)
            log(name .. " functions=" .. table.concat(keys, ","))
        end
    end
    log("historyCount=" .. tostring(#(WBF.CHATTERBOX_HISTORY or {})))
    log("----------------------------------")
end

local function getModData(player)
    if not player or not player.getModData then return nil end
    local md = player:getModData()
    if not md then return nil end
    md[WBF.MODDATA_KEY] = md[WBF.MODDATA_KEY] or {}
    return md[WBF.MODDATA_KEY]
end

local function getRootModData(player)
    if not player or not player.getModData then return nil end
    return player:getModData()
end

local function getProfession(player)
    local prof = safeCall("profession", function()
        if player and player.getDescriptor and player:getDescriptor() and player:getDescriptor().getProfession then
            return player:getDescriptor():getProfession()
        end
        return nil
    end)
    prof = tostring(prof or ""):lower()
    if prof == "" then return "unknown" end
    return prof
end

local function hasMedicalProfession(player)
    local prof = getProfession(player)
    if string.find(prof, "doctor", 1, true) then return true, prof end
    if string.find(prof, "nurse", 1, true) then return true, prof end
    if string.find(prof, "medic", 1, true) then return true, prof end
    if string.find(prof, "paramedic", 1, true) then return true, prof end
    return false, prof
end

local function getAge(player)
    local md = getRootModData(player)
    if not md then return nil end

    local candidates = {
        "WolfBondAge",
        "wolfBondAge",
        "WB_Age",
        "age",
        "Age",
        "WolfBondChildAge",
        "WolfBondChildhoodAge",
    }

    for _, key in ipairs(candidates) do
        local v = tonumber(md[key])
        if v then return v, key end
    end

    if type(md.WolfBondChildhood) == "table" then
        local v = tonumber(md.WolfBondChildhood.age or md.WolfBondChildhood.Age or md.WolfBondChildhood.years)
        if v then return v, "WolfBondChildhood" end
    end

    if type(md.WolfBond) == "table" then
        local v = tonumber(md.WolfBond.age or md.WolfBond.Age or md.WolfBond.years)
        if v then return v, "WolfBond" end
    end

    return nil, nil
end

local function isAdult(player)
    if not WBF.SETTINGS.adultOnly then return true end
    local age, key = getAge(player)
    if age and age < 18 then
        log("adult guard blocked pregnancy for " .. getPlayerName(player) .. " age=" .. tostring(age) .. " source=" .. tostring(key))
        return false
    end
    return true
end

local function isPregnancyCarrierFemale(player)
    if not player then return false, "no player" end
    if player.isFemale then
        local ok, value = pcall(function() return player:isFemale() end)
        if ok and value ~= nil then
            return value == true, value == true and "female" or "not female"
        end
    end
    if player.getDescriptor then
        local ok, desc = pcall(function() return player:getDescriptor() end)
        if ok and desc and desc.isFemale then
            local ok2, value = pcall(function() return desc:isFemale() end)
            if ok2 and value ~= nil then
                return value == true, value == true and "female descriptor" or "not female descriptor"
            end
        end
    end
    return false, "female sex could not be confirmed"
end

local function clearInvalidPregnancyFeatureState(player, reason)
    local s = getModData(player)
    if not s then return false end
    s.pregnant = false
    s.laborPending = false
    s.laborStage = 0
    s.postpartum = false
    s.birthCompleted = false
    s.babyCareHandoffReady = false
    s.progress01 = 0
    s.month = nil
    s.stage = "none"
    s.source = "female_only_guard:" .. tostring(reason or "feature")
    return true
end

local function getSpecificPlayers()
    local list = {}

    if getSpecificPlayer then
        for i = 0, 3 do
            local p = safeCall("getSpecificPlayer" .. tostring(i), function() return getSpecificPlayer(i) end)
            if p then table.insert(list, p) end
        end
    end

    if IsoPlayer and IsoPlayer.getPlayers then
        local players = safeCall("IsoPlayer.getPlayers", function() return IsoPlayer.getPlayers() end)
        if players and players.size then
            for i = 0, players:size() - 1 do
                local p = players:get(i)
                if p then
                    local exists = false
                    for _, q in ipairs(list) do
                        if q == p then exists = true break end
                    end
                    if not exists then table.insert(list, p) end
                end
            end
        end
    end

    return list
end

local function getFirstPlayer()
    if getSpecificPlayer then
        local p = safeCall("getSpecificPlayer0", function() return getSpecificPlayer(0) end)
        if p then return p end
    end
    local list = getSpecificPlayers()
    return list[1]
end

local function sameCharacter(a, b)
    if not a or not b then return false end
    if a == b then return true end

    if WolfBond and WolfBond.getCharacterKey then
        local ak = safeCall("WolfBond.getCharacterKey(a)", function() return WolfBond.getCharacterKey(a) end)
        local bk = safeCall("WolfBond.getCharacterKey(b)", function() return WolfBond.getCharacterKey(b) end)
        if ak ~= nil and bk ~= nil and tostring(ak) == tostring(bk) then return true end
    end

    local an = getPlayerName(a)
    local bn = getPlayerName(b)
    if an and bn and an ~= "" and bn ~= "" and an == bn then return true end

    return false
end

local function getBondIdentityPairActors()
    if not (WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord and WolfBond.BondIdentity.findCharacterByKey) then
        return nil, nil, nil
    end

    local pair = safeCall("BondIdentity.getActivePairRecord", function()
        return WolfBond.BondIdentity.getActivePairRecord()
    end)
    if not pair then return nil, nil, nil end

    local a = nil
    local b = nil
    if pair.spouseAKey ~= nil then
        a = safeCall("BondIdentity.findCharacterByKey(A)", function()
            return WolfBond.BondIdentity.findCharacterByKey(pair.spouseAKey)
        end)
    end
    if pair.spouseBKey ~= nil then
        b = safeCall("BondIdentity.findCharacterByKey(B)", function()
            return WolfBond.BondIdentity.findCharacterByKey(pair.spouseBKey)
        end)
    end

    return pair, a, b
end

getLikelySpouse = function(player)
    -- v1.2a: forward-declared so postpartum dialogue resolver can call this safely.
    -- v1.1d: the pregnancy feature bridge must use the WolfBond spouse pair first.
    -- Falling back directly to getSpecificPlayer() can grab a generic local player
    -- named "Bob" after spouse switching.
    local pair, a, b = getBondIdentityPairActors()
    if pair then
        if player then
            if sameCharacter(player, a) and b then return b end
            if sameCharacter(player, b) and a then return a end
        end
        if a and b then
            if player and a ~= player then return a end
            return b or a
        end
    end

    local players = getSpecificPlayers()
    for _, p in ipairs(players) do
        if p and p ~= player then
            return p
        end
    end
    return nil
end

WBF.MONTH_INFO = {
    [1] = {
        title = "Month 1: very early pregnancy",
        simple = "Most visible changes are tiny this early. Fatigue, appetite swings, and uncertainty are more believable than a visible belly.",
        support = {
            "One day at a time. I'm right here.",
            "You don't have to prove anything today. Give me the heavy stuff.",
            "Eat something, then sit with me a while. The rest can wait.",
        },
        education = "Development note: the pregnancy is just beginning. Early cells are organizing rapidly, and the body's hormone changes may be felt before anything shows outwardly.",
        medical = "Clinical note: early pregnancy is often symptom-led rather than visually obvious. Hydration, nutrition, rest, and watching for severe pain or bleeding matter most.",
        effectLabel = "Subtle fatigue / emotional awareness",
        effects = { fatigue = 0.01, stress = 0.005, hunger = 0.005, thirst = 0.005, unhappiness = 0.0 },
    },
    [2] = {
        title = "Month 2: early embryo development",
        simple = "Nausea, smell sensitivity, fatigue, and food preferences can become stronger.",
        support = {
            "If that smell is turning your stomach, leave it. I'll find you something plain.",
            "Sit down for a minute. The work will still be there.",
            "Tell me what you think you can keep down. I'll look for it.",
        },
        education = "Development note: early brain, spine, heart, facial structures, and limb buds are forming during the first trimester.",
        medical = "Clinical note: nausea and fatigue fit this stage. Prioritize fluids and small meals; severe dehydration-like symptoms would be concerning in real care.",
        effectLabel = "Nausea risk / fatigue / thirst",
        effects = { fatigue = 0.015, stress = 0.005, hunger = 0.01, thirst = 0.015, unhappiness = 0.005 },
    },
    [3] = {
        title = "Month 3: embryo-to-fetus transition",
        simple = "The pregnancy may still not show much, but exhaustion and appetite changes can be very real.",
        support = {
            "I know you're tired. You don't have to hide it from me.",
            "Sit for a minute. I'll watch the door.",
            "Slow is fine. We'll move when you're ready.",
        },
        education = "Development note: by the end of the first trimester, major body systems are developing and the fetus has clearer limbs and facial features.",
        medical = "Clinical note: this is a rapid organ-development window. In real care, prenatal monitoring would focus on health, nutrition, and avoiding infection or injury.",
        effectLabel = "Fatigue / appetite swings",
        effects = { fatigue = 0.02, stress = 0.006, hunger = 0.012, thirst = 0.012, unhappiness = 0.005 },
    },
    [4] = {
        title = "Month 4: early second trimester",
        simple = "Energy may improve a little, but strain, hunger, and body changes start becoming more noticeable.",
        support = {
            "You're not slowing me down. We move at your pace.",
            "Let me go first. Save your strength.",
            "We're stopping early tonight. I want you rested.",
        },
        education = "Development note: bones continue to develop and movements become more coordinated, even if movement is not always felt yet.",
        medical = "Clinical note: second trimester often shifts from nausea toward growth demands, musculoskeletal strain, and higher calorie/fluid needs.",
        effectLabel = "Hunger / mild strain",
        effects = { fatigue = 0.015, stress = 0.004, hunger = 0.018, thirst = 0.012, unhappiness = 0.003 },
    },
    [5] = {
        title = "Month 5: movement and growth",
        simple = "Movement may become more noticeable. Hunger, rest needs, and back/abdomen strain increase.",
        support = {
            "Was that them? ...Hey, little one. We're still here.",
            "I kept extra food back for you.",
            "Come here. Lean on me if you need to.",
        },
        education = "Development note: around the middle of pregnancy, movement may be felt and the fetus is sleeping, waking, and growing steadily.",
        medical = "Clinical note: monitor fatigue, hydration, muscle strain, and stress. In game terms, long runs and heavy loads should feel costlier now.",
        effectLabel = "Movement awareness / back strain / hunger",
        effects = { fatigue = 0.02, stress = 0.004, hunger = 0.025, thirst = 0.015, unhappiness = 0.003 },
    },
    [6] = {
        title = "Month 6: stronger growth demands",
        simple = "The body works harder. Long travel, heavy gear, and missed meals should matter more.",
        support = {
            "We stop before you're exhausted, not after.",
            "I'm keeping an eye on the water. You drink first.",
            "Give me the heavy bag today.",
        },
        education = "Development note: lungs and reflexes continue developing, movement becomes stronger, and growth demands increase.",
        medical = "Clinical note: this stage fits rising exertion cost, hydration pressure, and more frequent rest checks. Severe symptoms would be a real-care warning.",
        effectLabel = "Higher fatigue / hydration pressure",
        effects = { fatigue = 0.025, stress = 0.006, hunger = 0.028, thirst = 0.02, unhappiness = 0.004 },
    },
    [7] = {
        title = "Month 7: third trimester begins",
        simple = "Third-trimester survival should feel heavier: more fatigue, more rest, more protective partner behavior.",
        support = {
            "I'm staying close from here on.",
            "You sit. I'll clear the room.",
            "No heroics. I want both of us home tonight.",
        },
        education = "Development note: the fetus gains weight, brain and lung development continue, and the body begins preparing for the final stretch.",
        medical = "Clinical note: late pregnancy increases the importance of rest, avoiding falls, and watching for pain, bleeding, fever, or severe weakness.",
        effectLabel = "Late-pregnancy fatigue / fall caution",
        effects = { fatigue = 0.03, stress = 0.006, hunger = 0.03, thirst = 0.02, unhappiness = 0.005 },
    },
    [8] = {
        title = "Month 8: late pregnancy",
        simple = "Rest and safety dominate. Sleep disruption, soreness, and protective spouse dialogue should be common.",
        support = {
            "We're close now. I'm not going far.",
            "Safe room first. Everything else can wait.",
            "I know you're tired. Come sit with me.",
        },
        education = "Development note: the fetus continues gaining weight and maturing. The final weeks are about growth, positioning, and readiness.",
        medical = "Clinical note: exertion tolerance should be lower. Real-world red flags would need care; in game, treat them as rest/protection triggers.",
        effectLabel = "Soreness / sleep disruption / protection",
        effects = { fatigue = 0.035, stress = 0.008, hunger = 0.032, thirst = 0.022, unhappiness = 0.006 },
    },
    [9] = {
        title = "Month 9: full term / labor-ready",
        simple = "The pregnancy is at the final stage. Movement, travel, combat, and stress should all be treated carefully.",
        support = {
            "Everything's close. I'm right here.",
            "Hey. Look at me. Breathe with me.",
            "Nothing out there matters more than getting you through this safe.",
        },
        education = "Development note: the fetus continues final weight gain and preparation for delivery. Labor can begin near the end of this stage.",
        medical = "Clinical note: late-term status should trigger rest priority, protection, clean shelter, supplies, and labor-watch dialogue.",
        effectLabel = "Labor-ready / heavy fatigue / high support need",
        effects = { fatigue = 0.04, stress = 0.01, hunger = 0.035, thirst = 0.025, unhappiness = 0.006 },
    },
}

local function getState(player)
    local s = getModData(player)
    if not s then return nil end
    s.version = WBF.VERSION
    return s
end

local function currentMonthFromTime(state)
    if not state then return 1 end
    if state.debugMonthOverride and state.month then
        return clamp(tonumber(state.month) or 1, 1, 9)
    end
    local conception = tonumber(state.conceptionWorldAgeHours) or nowHours()
    local days = math.max(0, (nowHours() - conception) / 24.0)
    local month = math.floor(days / (tonumber(state.daysPerMonth) or WBF.SETTINGS.daysPerMonth)) + 1
    return clamp(month, 1, 9)
end

local function getPregnancyDays(state)
    if not state then return 0 end
    local conception = tonumber(state.conceptionWorldAgeHours) or nowHours()
    return math.max(0, (nowHours() - conception) / 24.0)
end

local function setStatsDelta(player, deltas)
    if not WBF.SETTINGS.mildStatEffects then return end
    if not player or not deltas then return end

    local stats = safeCall("getStats", function()
        if player.getStats then return player:getStats() end
        return nil
    end)

    if stats then
        if deltas.fatigue and stats.getFatigue and stats.setFatigue then
            safeCall("fatigue", function()
                stats:setFatigue(clamp((tonumber(stats:getFatigue()) or 0) + deltas.fatigue, 0, 1))
            end)
        end

        if deltas.stress and stats.getStress and stats.setStress then
            safeCall("stress", function()
                stats:setStress(clamp((tonumber(stats:getStress()) or 0) + deltas.stress, 0, 1))
            end)
        end

        if deltas.hunger and stats.getHunger and stats.setHunger then
            safeCall("hunger", function()
                stats:setHunger(clamp((tonumber(stats:getHunger()) or 0) + deltas.hunger, 0, 1))
            end)
        end

        if deltas.thirst and stats.getThirst and stats.setThirst then
            safeCall("thirst", function()
                stats:setThirst(clamp((tonumber(stats:getThirst()) or 0) + deltas.thirst, 0, 1))
            end)
        end
    end

    local bd = safeCall("getBodyDamage", function()
        if player.getBodyDamage then return player:getBodyDamage() end
        return nil
    end)

    if bd and deltas.unhappiness and bd.getUnhappynessLevel and bd.setUnhappynessLevel then
        safeCall("unhappiness", function()
            local current = tonumber(bd:getUnhappynessLevel()) or 0
            bd:setUnhappynessLevel(clamp(current + (deltas.unhappiness * 100.0), 0, 100))
        end)
    end
end

local function choose(tbl)
    if type(tbl) ~= "table" or #tbl == 0 then return nil end
    local idx = ZombRand and (ZombRand(#tbl) + 1) or math.random(1, #tbl)
    return tbl[idx]
end

local function printMonthEducation(player, month, reason)
    local info = WBF.MONTH_INFO[month]
    if not info then return end
    local medical, prof = hasMedicalProfession(player)

    log("Month education target=" .. getPlayerName(player) .. " month=" .. tostring(month) .. " reason=" .. tostring(reason))
    log(info.title)
    log("Simple: " .. tostring(info.simple))
    log("Education: " .. tostring(info.education))

    if medical then
        log("Medical profession variant (" .. tostring(prof) .. "): " .. tostring(info.medical))
    end
end

local function spouseSupport(player, month, reason)
    local info = WBF.MONTH_INFO[month]
    if not info then return end

    local state = getState(player)
    if not state then return end

    local now = nowHours()
    local last = tonumber(state.lastDialogueWorldAgeHours) or -999999
    if now - last < WBF.SETTINGS.minDialogueGapHours and reason ~= "debug" and reason ~= "monthChange" then
        return
    end
    state.lastDialogueWorldAgeHours = now

    local line = choose(info.support) or "I am here with you."
    local spouse = getLikelySpouse(player)

    if not spouse then
        log("Support dialogue skipped: partner actor unresolved carrier=" .. getPlayerName(player) .. " month=" .. tostring(month))
        return
    end

    if WBF.emitPairedDialogue then
        WBF.emitPairedDialogue("pregnancy_month_support", "month_" .. tostring(month), player, spouse, nil, line, {
            month = month,
            reason = tostring(reason or "support"),
            title = info.title,
        })
    elseif WBF.SETTINGS.spouseDialogue then
        say(spouse, line)
    end

    log("Support dialogue month=" .. tostring(month) .. " speaker=" .. getPlayerName(spouse) .. " carrier=" .. getPlayerName(player) .. " line=" .. tostring(line))
end

local function storePreviewMoodles(player, month)
    local s = getState(player)
    local info = WBF.MONTH_INFO[month]
    if not s or not info then return end

    local e = info.effects or {}
    s.previewMoodles = s.previewMoodles or {}
    s.previewMoodles.month = month
    s.previewMoodles.label = info.effectLabel
    s.previewMoodles.fatigue = round2((e.fatigue or 0) * 100)
    s.previewMoodles.hunger = round2((e.hunger or 0) * 100)
    s.previewMoodles.thirst = round2((e.thirst or 0) * 100)
    s.previewMoodles.stress = round2((e.stress or 0) * 100)
    s.previewMoodles.unhappiness = round2((e.unhappiness or 0) * 100)
end

local function announceMonth(player, month, reason)
    local info = WBF.MONTH_INFO[month]
    if not info then return end

    log("MONTH CHANGE target=" .. getPlayerName(player) .. " month=" .. tostring(month) .. " title=" .. tostring(info.title) .. " reason=" .. tostring(reason))
    if WBF.SETTINGS.educationalConsoleText then
        printMonthEducation(player, month, reason)
    end

    spouseSupport(player, month, "monthChange")
    storePreviewMoodles(player, month)
end

local function applyMonthlyEffectsIfNeeded(player, month, reason)
    local s = getState(player)
    if not s then return end
    if s.lastEffectMonth == month and reason ~= "debugForceEffects" then return end
    s.lastEffectMonth = month

    local info = WBF.MONTH_INFO[month]
    if not info then return end
    setStatsDelta(player, info.effects)
    storePreviewMoodles(player, month)
    log("Applied mild pregnancy effect month=" .. tostring(month) .. " target=" .. getPlayerName(player) .. " label=" .. tostring(info.effectLabel))
end

function WBF.startPregnancy(player, reason)
    player = player or getFirstPlayer()
    if not player then
        log("startPregnancy failed: no player")
        return false
    end
    if not isAdult(player) then
        log("startPregnancy blocked by adult-only safety gate target=" .. getPlayerName(player))
        return false
    end
    local female, femaleReason = isPregnancyCarrierFemale(player)
    if female ~= true then
        clearInvalidPregnancyFeatureState(player, "startPregnancy")
        log("startPregnancy blocked: female-only carrier target=" .. getPlayerName(player) .. " reason=" .. tostring(femaleReason))
        return false
    end

    local s = getState(player)
    if not s then return false end

    s.pregnant = true
    s.conceptionWorldAgeHours = nowHours()
    s.durationDays = WBF.SETTINGS.durationDays
    s.daysPerMonth = WBF.SETTINGS.daysPerMonth
    s.month = 1
    s.lastAnnouncedMonth = 0
    s.lastEffectMonth = 0
    s.debugMonthOverride = false
    s.laborPending = false
    s.birthCompleted = false
    s.startedReason = tostring(reason or "manual")
    s.lastDialogueWorldAgeHours = -999999

    log("Started pregnancy target=" .. getPlayerName(player) .. " reason=" .. tostring(reason or "manual"))
    WBF.updatePlayer(player, "startPregnancy")
    return true
end

function WBF.endPregnancy(player, reason)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s then return false end

    s.pregnant = false
    s.laborPending = false
    s.debugMonthOverride = false
    s.endedReason = tostring(reason or "manual")
    s.endedWorldAgeHours = nowHours()

    log("Ended pregnancy target=" .. getPlayerName(player) .. " reason=" .. tostring(reason or "manual"))
    log("Pregnancy state cleared target=" .. getPlayerName(player))
    return true
end

function WBF.setMonth(player, month, reason)
    player = player or getFirstPlayer()
    if not player then return false end
    if not isAdult(player) then return false end
    local female, femaleReason = isPregnancyCarrierFemale(player)
    if female ~= true then
        clearInvalidPregnancyFeatureState(player, "setMonth")
        log("setMonth blocked: female-only carrier target=" .. getPlayerName(player) .. " reason=" .. tostring(femaleReason))
        return false
    end
    local s = getState(player)
    if not s then return false end

    if not s.pregnant then
        WBF.startPregnancy(player, "setMonthAutoStart")
        s = getState(player)
    end

    month = clamp(tonumber(month) or 1, 1, 9)
    s.month = month
    s.debugMonthOverride = true
    s.lastAnnouncedMonth = 0
    log("Set pregnancy month target=" .. getPlayerName(player) .. " month=" .. tostring(month) .. " reason=" .. tostring(reason or "manual") .. " debugOverride=true")
    WBF.updatePlayer(player, "debug")
    return true
end

function WBF.advanceMonth(player, reason)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s or not s.pregnant then
        return WBF.setMonth(player, 1, reason or "advanceAutoStart")
    end
    local month = clamp((tonumber(s.month) or currentMonthFromTime(s)) + 1, 1, 9)
    return WBF.setMonth(player, month, reason or "advance")
end

function WBF.clearDebugMonthOverride(player)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s then return false end
    s.debugMonthOverride = false
    log("Cleared debug month override target=" .. getPlayerName(player))
    WBF.updatePlayer(player, "clearDebugOverride")
    return true
end

function WBF.triggerLaborPreview(player, reason)
    player = player or getFirstPlayer()
    local female, femaleReason = isPregnancyCarrierFemale(player)
    if female ~= true then
        clearInvalidPregnancyFeatureState(player, "triggerLaborPreview")
        log("triggerLaborPreview blocked: female-only carrier target=" .. getPlayerName(player) .. " reason=" .. tostring(femaleReason))
        return false
    end
    local s = getState(player)
    if not s then return false end

    if not s.pregnant then
        log("triggerLaborPreview ignored: not pregnant target=" .. getPlayerName(player))
        return false
    end

    s.month = 9
    local reasonText = string.lower(tostring(reason or "manual"))
    s.debugMonthOverride = string.find(reasonText, "debug", 1, true) ~= nil or string.find(reasonText, "preview", 1, true) ~= nil
    s.laborPending = true
    s.laborWorldAgeHours = nowHours()
    s.lastAnnouncedMonth = 0

    log("Labor preview started target=" .. getPlayerName(player) .. " reason=" .. tostring(reason or "manual"))
    say(player, "Okay... I think this is it. Stay with me.")
    spouseSupport(player, 9, "laborPreview")
    WBF.printStatus(player, "laborPreview")
    return true
end

function WBF.completeBirthPreview(player, reason)
    player = player or getFirstPlayer()
    local female, femaleReason = isPregnancyCarrierFemale(player)
    if female ~= true then
        clearInvalidPregnancyFeatureState(player, "completeBirthPreview")
        log("completeBirthPreview blocked: female-only carrier target=" .. getPlayerName(player) .. " reason=" .. tostring(femaleReason))
        return false
    end
    local s = getState(player)
    if not s then return false end

    if not s.pregnant and not s.laborPending then
        log("completeBirthPreview ignored: no pregnancy/labor target=" .. getPlayerName(player))
        return false
    end

    s.pregnant = false
    s.laborPending = false
    s.birthCompleted = true
    s.birthWorldAgeHours = nowHours()
    s.postpartum = true
    s.postpartumDay = 0
    s.birthReason = tostring(reason or "manualPreview")

    log("Birth preview completed target=" .. getPlayerName(player) .. " reason=" .. tostring(reason or "manualPreview"))
    log("BabyCare integration note: no automatic baby item/spawn called yet. This is intentionally a safe preview endpoint.")
    say(player, "They\'re here... stay close to me.")
    return true
end

function WBF.updatePlayer(player, reason)
    if not player then return false end
    local female, femaleReason = isPregnancyCarrierFemale(player)
    if female ~= true then
        clearInvalidPregnancyFeatureState(player, "updatePlayer")
        return false
    end
    local s = getState(player)
    if not s or not s.pregnant then return false end

    local month = currentMonthFromTime(s)
    s.month = month

    local days = getPregnancyDays(s)
    s.pregnancyDays = round2(days)
    s.progress01 = clamp(days / (tonumber(s.durationDays) or WBF.SETTINGS.durationDays), 0, 1)

    if s.lastAnnouncedMonth ~= month then
        s.lastAnnouncedMonth = month
        announceMonth(player, month, reason or "update")
    end

    applyMonthlyEffectsIfNeeded(player, month, reason or "update")

    if WBF.SETTINGS.symptomSystemEnabled and WBF.maybeTriggerSymptom then
        WBF.maybeTriggerSymptom(player, month, "auto")
    end

    if WBF.SETTINGS.cravingCareEnabled and WBF.maybeTriggerCraving then
        WBF.maybeTriggerCraving(player, month, "auto")
    end

    if WBF.SETTINGS.restCareEnabled and WBF.maybeTriggerRestCare then
        WBF.maybeTriggerRestCare(player, month, "auto")
    end

    if WBF.SETTINGS.autoLaborAtDueDate and not s.laborPending and days >= (tonumber(s.durationDays) or WBF.SETTINGS.durationDays) then
        log("Auto due-date reached; handing to labor gameplay target=" .. getPlayerName(player) .. " days=" .. tostring(round2(days)))
        if WBF.startLabor then
            WBF.startLabor(player, "auto_due_date")
        else
            s.laborPending = true
            s.laborWorldAgeHours = nowHours()
            say(player, "I think labor is starting.")
        end
    end

    return true
end

function WBF.updateAll(reason)
    local players = getSpecificPlayers()
    if #players == 0 then
        local p = getFirstPlayer()
        if p then players = { p } end
    end

    for _, p in ipairs(players) do
        WBF.updatePlayer(p, reason or "updateAll")
    end
end

function WBF.printStatus(player, reason)
    player = player or getFirstPlayer()
    if not player then
        log("Status failed: no player")
        return false
    end

    local s = getState(player)
    if not s then return false end

    log("---- Pregnancy Status Card ----")
    log("target=" .. getPlayerName(player) .. " reason=" .. tostring(reason or "manual"))
    log("pregnant=" .. tostring(s.pregnant) .. " month=" .. tostring(s.month or 0) .. " debugOverride=" .. tostring(s.debugMonthOverride))
    log("days=" .. tostring(s.pregnancyDays or round2(getPregnancyDays(s))) .. " progress01=" .. tostring(s.progress01 or 0))
    log("laborPending=" .. tostring(s.laborPending) .. " birthCompleted=" .. tostring(s.birthCompleted) .. " postpartum=" .. tostring(s.postpartum))
    if s.previewMoodles then
        log("previewMoodles label=" .. tostring(s.previewMoodles.label)
            .. " fatigue=" .. tostring(s.previewMoodles.fatigue)
            .. " hunger=" .. tostring(s.previewMoodles.hunger)
            .. " thirst=" .. tostring(s.previewMoodles.thirst)
            .. " stress=" .. tostring(s.previewMoodles.stress)
            .. " unhappiness=" .. tostring(s.previewMoodles.unhappiness))
    end
    local med, prof = hasMedicalProfession(player)
    log("profession=" .. tostring(prof) .. " medicalVariant=" .. tostring(med))
    log("--------------------------------")
    return true
end

function WBF.printCurrentEducation(player)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s then return false end
    local month = tonumber(s.month) or currentMonthFromTime(s)
    printMonthEducation(player, month, "manual")
    return true
end

function WBF.forceSupportDialogue(player)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s then return false end
    local month = tonumber(s.month) or currentMonthFromTime(s)
    s.lastDialogueWorldAgeHours = -999999
    spouseSupport(player, month, "debug")
    return true
end

function WBF.forceMildEffects(player)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s then return false end
    local month = tonumber(s.month) or currentMonthFromTime(s)
    s.lastEffectMonth = 0
    applyMonthlyEffectsIfNeeded(player, month, "debugForceEffects")
    return true
end


-- ---------------------------------------------------------------------------
-- Pregnancy test item + toilet confirmation interaction
-- ---------------------------------------------------------------------------
WBF.PREGNANCY_TEST_ITEM = "WolfBondPregnancyTest"
WBF.PREGNANCY_TEST_FULLTYPE = "Base.WolfBondPregnancyTest"
WBF.PREGNANCY_TEST_POSITIVE_FULLTYPE = "Base.WolfBondPregnancyTestPositive"
WBF.PREGNANCY_TEST_NEGATIVE_FULLTYPE = "Base.WolfBondPregnancyTestNegative"
WBF.PREGNANCY_TEST_INCONCLUSIVE_FULLTYPE = "Base.WolfBondPregnancyTestInconclusive"

local function isFemaleCharacter(player)
    if not player then return false end
    local result = safeCall("isFemale", function()
        if player.isFemale then return player:isFemale() end
        if player.getDescriptor and player:getDescriptor() and player:getDescriptor().isFemale then
            return player:getDescriptor():isFemale()
        end
        return false
    end)
    return result == true
end

local function getInventory(player)
    if not player or not player.getInventory then return nil end
    return player:getInventory()
end

local function findPregnancyTestItem(player)
    local inv = getInventory(player)
    if not inv then return nil end

    local item = safeCall("FindAndReturn full", function()
        if inv.FindAndReturn then return inv:FindAndReturn(WBF.PREGNANCY_TEST_FULLTYPE) end
        return nil
    end)
    if item then return item end

    return safeCall("FindAndReturn short", function()
        if inv.FindAndReturn then return inv:FindAndReturn(WBF.PREGNANCY_TEST_ITEM) end
        return nil
    end)
end

local function removeItemFromInventory(player, item)
    if not player or not item then return false end
    local inv = getInventory(player)
    if not inv then return false end

    safeCall("removeFromHands", function()
        if player.removeFromHands then player:removeFromHands(item) end
    end)

    safeCall("Remove pregnancy test", function()
        if item.getContainer and item:getContainer() then
            item:getContainer():Remove(item)
        elseif inv.Remove then
            inv:Remove(item)
        end
    end)

    safeCall("sendRemoveItemFromContainer", function()
        if sendRemoveItemFromContainer then sendRemoveItemFromContainer(inv, item) end
    end)

    return true
end

local function addResultItem(player, fullType, result, note)
    local inv = getInventory(player)
    if not inv then return nil end

    local item = safeCall("AddItem result test", function()
        if inv.AddItem then return inv:AddItem(fullType) end
        return nil
    end)

    if item and item.getModData then
        local md = item:getModData()
        md.WolfBondPregnancyTestResult = tostring(result or "unknown")
        md.WolfBondPregnancyTestNote = tostring(note or "")
        md.WolfBondPregnancyTestWorldAgeHours = nowHours()
        md.WolfBondPregnancyTestedBy = getPlayerName(player)
    end

    safeCall("sendAddItemToContainer", function()
        if item and sendAddItemToContainer then sendAddItemToContainer(inv, item) end
    end)

    return item
end

-- ---------------------------------------------------------------------------
-- v0.5: Prenatal care routine and vitamins.
-- ---------------------------------------------------------------------------

local function findPrenatalVitaminItem(player)
    local inv = getInventory(player)
    if not inv then return nil end

    local names = {
        WBF.PRENATAL_VITAMINS_FULLTYPE,
        "WolfBondPrenatalVitamins",
        "Base.PillsVitamins",
        "PillsVitamins",
    }

    for _, name in ipairs(names) do
        local item = safeCall("FindAndReturn", function()
            if inv.FindAndReturn then return inv:FindAndReturn(name) end
            return nil
        end)
        if item then return item end
    end

    return nil
end

local function addInventoryItem(player, fullType)
    local inv = getInventory(player)
    if inv and inv.AddItem then
        return safeCall("AddItem:" .. tostring(fullType), function()
            return inv:AddItem(fullType)
        end)
    end
    return nil
end

local function findItemByNames(player, names)
    local inv = getInventory(player)
    if not inv then return nil end
    for _, name in ipairs(names or {}) do
        local item = safeCall("FindAndReturn:" .. tostring(name), function()
            if inv.FindAndReturn then return inv:FindAndReturn(name) end
            return nil
        end)
        if item then return item end
    end
    return nil
end

function findPregnancySnackItem(player)
    return findItemByNames(player, {
        WBF.PREGNANCY_SNACK_FULLTYPE,
        "WolfBondPregnancySnackPack",
        "Base.Crisps",
        "Base.Crackers",
        "Base.GranolaBar",
        "Base.Cereal",
        "Base.Chocolate",
    })
end

function findElectrolyteDrinkItem(player)
    return findItemByNames(player, {
        WBF.ELECTROLYTE_DRINK_FULLTYPE,
        "WolfBondElectrolyteDrink",
        "Base.WaterBottleFull",
        "Base.Pop",
        "Base.JuiceBox",
    })
end

local 
function findSupportPillowItem(player)
    return findItemByNames(player, {
        WBF.PREGNANCY_SUPPORT_PILLOW_FULLTYPE,
        "WolfBondPregnancySupportPillow",
        "Base.Pillow",
        "Base.Cushion",
    })
end

function getCareProfileForMonth(month)
    month = clamp(month or 1, 1, 9)

    local profiles = {
        [1] = {
            label = "early uncertainty",
            selfLine = "I feel off. Can we take it easy today?",
            partnerLine = "Yeah. Easy day. Eat something, drink, and stay close to me.",
            medicalLine = "Early pregnancy care: hydration, nutrition, fatigue tracking, and watching for concerning symptoms.",
            effects = { stress = -0.002, thirst = -0.002, unhappiness = -0.001 },
        },
        [2] = {
            label = "nausea and smell sensitivity",
            selfLine = "That smell is making me sick. I need something plain.",
            partnerLine = "I've got the ugly chores. You find something you can stomach.",
            medicalLine = "First-trimester nausea support: small meals, hydration, and avoiding strong triggers.",
            effects = { stress = -0.003, thirst = -0.003, hunger = -0.002, unhappiness = -0.001 },
        },
        [3] = {
            label = "fatigue and appetite swings",
            selfLine = "I'm more tired than I thought. I need to slow down.",
            partnerLine = "Then we stop early. I'd rather have you rested than stubborn.",
            medicalLine = "Fatigue management: shorter exertion windows, safer rest breaks, and steady intake.",
            effects = { fatigue = -0.003, stress = -0.003, hunger = -0.002, unhappiness = -0.001 },
        },
        [4] = {
            label = "second-trimester growth support",
            selfLine = "I can keep moving, but I need the lighter bag.",
            partnerLine = "Give me the heavy one. Keep what you need close.",
            medicalLine = "Second-trimester support: growth demands rise; hydration, calories, and fall avoidance matter.",
            effects = { fatigue = -0.003, stress = -0.002, hunger = -0.003, thirst = -0.002 },
        },
        [5] = {
            label = "movement and back strain",
            selfLine = "My back's starting to complain. I need to sit a minute.",
            partnerLine = "Take the chair. I'll make sure the room's clear.",
            medicalLine = "Mid-pregnancy support: musculoskeletal strain, movement awareness, and safer pacing.",
            effects = { fatigue = -0.004, stress = -0.003, unhappiness = -0.002 },
        },
        [6] = {
            label = "hydration and rest pressure",
            selfLine = "Remind me to drink before I forget again.",
            partnerLine = "Drink first. Then we can decide if this trip is worth it.",
            medicalLine = "Higher growth demand: hydration and rest checks should become routine.",
            effects = { fatigue = -0.004, stress = -0.002, hunger = -0.002, thirst = -0.004 },
        },
        [7] = {
            label = "third-trimester caution",
            selfLine = "No rushing me today. I need the safer route.",
            partnerLine = "I'm staying close. You take the safe path and the first break.",
            medicalLine = "Third trimester: fall prevention, rest priority, and monitoring pain or bleeding flags.",
            effects = { fatigue = -0.005, stress = -0.004, unhappiness = -0.002 },
        },
        [8] = {
            label = "late pregnancy shelter priority",
            selfLine = "I want somewhere clean and quiet tonight. I don't want to push farther.",
            partnerLine = "I'll make the room safe. You get comfortable.",
            medicalLine = "Late pregnancy: clean shelter, rest, hydration, and reduced exertion are priority.",
            effects = { fatigue = -0.006, stress = -0.004, thirst = -0.002, unhappiness = -0.003 },
        },
        [9] = {
            label = "labor watch readiness",
            selfLine = "I want everything close now. I don't want us searching when it starts.",
            partnerLine = "The doors are checked. The bag is here. I'm not leaving you.",
            medicalLine = "Labor watch: clean area, water, towels, rest, and clear emergency priorities.",
            effects = { fatigue = -0.006, stress = -0.005, thirst = -0.003, unhappiness = -0.003 },
        },
    }

    return profiles[month] or profiles[1]
end

local function canUsePrenatalCare(player)
    if not player then return false, "missing player" end
    if WBF.SETTINGS.adultOnly and not isAdult(player) then
        return false, "safety gate blocked this character"
    end
    if not isFemaleCharacter(player) then
        return false, "not useful for this character"
    end
    return true, nil
end

function WBF.takePrenatalVitamin(player, item, reason)
    player = player or getFirstPlayer()
    if not player or not WBF.SETTINGS.prenatalVitaminEnabled then return false end

    local ok, why = canUsePrenatalCare(player)
    if not ok then
        log("Prenatal care action blocked target=" .. getPlayerName(player) .. " reason=" .. tostring(why or "not useful"))
        return false
    end

    item = item or findPrenatalVitaminItem(player)
    if not item then
        say(player, "I need prenatal vitamins first.")
        return false
    end

    local s = getState(player)
    if not s then return false end

    local hour = nowHours()
    local last = tonumber(s.prenatalVitaminLastHour) or -999999
    local gap = tonumber(WBF.SETTINGS.prenatalVitaminOncePerHours) or 20
    if hour - last < gap then
        local left = math.max(0, gap - (hour - last))
        say(player, "I already took one today.")
        log("Prenatal vitamin skipped target=" .. getPlayerName(player) .. " hoursUntilNext=" .. tostring(round2(left)))
        return false
    end

    removeItemFromInventory(player, item)

    s.prenatalVitaminLastHour = hour
    s.prenatalVitaminsTaken = (tonumber(s.prenatalVitaminsTaken) or 0) + 1
    s.prenatalCareScore = (tonumber(s.prenatalCareScore) or 0) + 1
    s.lastPrenatalCareReason = tostring(reason or "contextVitamin")
    s.lastPrenatalCareWorldAgeHours = hour

    local month = clamp(tonumber(s.month) or currentMonthFromTime(s), 1, 9)
    local profile = getCareProfileForMonth(month)

    if WBF.SETTINGS.prenatalVitaminEffects then
        setStatsDelta(player, { stress = -0.004, unhappiness = -0.002, thirst = -0.002 })
    end

    WBF.emitPairedDialogue(player, getLikelySpouse(player), {
        category = "pregnancy_prenatal_care",
        key = "vitamin_month_" .. tostring(month),
        reason = tostring(reason or "vitamin"),
        playerLine = "I took the prenatal vitamins.",
        spouseLine = "Good. I will help keep the routine steady.",
        medicalLine = profile.medicalLine,
    })

    log("Prenatal vitamin taken target=" .. getPlayerName(player)
        .. " month=" .. tostring(month)
        .. " count=" .. tostring(s.prenatalVitaminsTaken)
        .. " careScore=" .. tostring(s.prenatalCareScore)
        .. " reason=" .. tostring(reason))

    return true
end

function WBF.runPrenatalCareCheck(player, reason)
    player = player or getFirstPlayer()
    if not player or not WBF.SETTINGS.prenatalCareCheckEnabled then return false end

    local ok, why = canUsePrenatalCare(player)
    if not ok then
        log("Prenatal care action blocked target=" .. getPlayerName(player) .. " reason=" .. tostring(why or "not useful"))
        return false
    end

    local s = getState(player)
    if not s then return false end

    local month = clamp(tonumber(s.month) or currentMonthFromTime(s), 1, 9)
    local profile = getCareProfileForMonth(month)
    local spouse = getLikelySpouse(player)

    s.prenatalCareChecks = (tonumber(s.prenatalCareChecks) or 0) + 1
    s.lastPrenatalCareCheckHour = nowHours()
    s.lastPrenatalCareLabel = profile.label
    s.lastPrenatalCareReason = tostring(reason or "contextCareCheck")

    if WBF.SETTINGS.prenatalCareCheckEffects then
        setStatsDelta(player, profile.effects)
    end

    WBF.emitPairedDialogue(player, spouse, {
        category = "pregnancy_prenatal_care",
        key = "care_check_month_" .. tostring(month),
        reason = tostring(reason or "careCheck"),
        playerLine = profile.selfLine,
        spouseLine = profile.partnerLine,
        medicalLine = profile.medicalLine,
    })

    log("Prenatal care check target=" .. getPlayerName(player)
        .. " month=" .. tostring(month)
        .. " label=" .. tostring(profile.label)
        .. " checks=" .. tostring(s.prenatalCareChecks)
        .. " reason=" .. tostring(reason))

    return true
end

function WBF.printPrenatalCareStatus(player)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s then return false end

    log("---- Prenatal Care Status ----")
    log("target=" .. getPlayerName(player)
        .. " pregnant=" .. tostring(s.pregnant)
        .. " month=" .. tostring(s.month)
        .. " vitaminsTaken=" .. tostring(s.prenatalVitaminsTaken)
        .. " careChecks=" .. tostring(s.prenatalCareChecks)
        .. " careScore=" .. tostring(s.prenatalCareScore))
    log("lastVitaminHour=" .. tostring(s.prenatalVitaminLastHour)
        .. " lastCareCheckHour=" .. tostring(s.lastPrenatalCareCheckHour)
        .. " lastCareLabel=" .. tostring(s.lastPrenatalCareLabel)
        .. " lastCareReason=" .. tostring(s.lastPrenatalCareReason))
    log("--------------------------------")
    return true
end

function WBF.giveDebugPrenatalVitamins(player)
    player = player or getFirstPlayer()
    if not player then return false end
    local item = addInventoryItem(player, WBF.PRENATAL_VITAMINS_FULLTYPE)
    if item then
        log("Debug prenatal vitamins added target=" .. getPlayerName(player))
        log("Debug gave prenatal vitamins target=" .. getPlayerName(player))
        return true
    end
    log("Debug failed to add prenatal vitamins target=" .. getPlayerName(player))
    return false
end


-- ---------------------------------------------------------------------------
-- Cravings + hydration support
-- ---------------------------------------------------------------------------
WBF.CRAVING_PROFILES = WBF.CRAVING_PROFILES or {
    salty = {
        label = "salty / bland food",
        selfLine = "Something salty or plain actually sounds possible right now.",
        spouseLine = "Then we keep crackers, chips, or anything bland on the short list.",
        medicalLine = "Craving pattern: salty/bland tolerated foods can be practical during nausea, but hydration still matters.",
        effects = { hunger = -0.01, stress = -0.003, unhappiness = -0.002 },
    },
    sweet = {
        label = "sweet food",
        selfLine = "I keep thinking about something sweet.",
        spouseLine = "If we find chocolate, fruit, or anything sweet, it goes in your bag first.",
        medicalLine = "Craving pattern: sweet preference noted. In survival terms, tolerated calories are useful, but avoid replacing water.",
        effects = { hunger = -0.008, stress = -0.003, unhappiness = -0.003 },
    },
    fruit = {
        label = "fruit / fresh food",
        selfLine = "Fresh fruit sounds better than anything else.",
        spouseLine = "Canned, dried, fresh, whatever we find. I will check every kitchen.",
        medicalLine = "Craving pattern: fruit preference may overlap with fluid and micronutrient needs in this simplified system.",
        effects = { hunger = -0.008, thirst = -0.004, stress = -0.002 },
    },
    protein = {
        label = "protein / filling food",
        selfLine = "I need something filling. Not just junk.",
        spouseLine = "Then we look for beans, canned meat, eggs, peanut butter, anything with substance.",
        medicalLine = "Craving pattern: protein focus. Growth demands make calorie/protein planning more important as pregnancy advances.",
        effects = { hunger = -0.014, fatigue = -0.004, stress = -0.002 },
    },
    comfort = {
        label = "comfort food",
        selfLine = "I know it is silly, but I want something familiar.",
        spouseLine = "It is not silly. Comfort counts too.",
        medicalLine = "Craving pattern: comfort food request. Emotional regulation and appetite tolerance both matter.",
        effects = { hunger = -0.006, stress = -0.006, unhappiness = -0.006 },
    },
}

local function pickCravingKey(month)
    local keys = { "salty", "sweet", "fruit", "protein", "comfort" }
    if month <= 2 then keys = { "salty", "fruit", "comfort" } end
    if month >= 5 then keys = { "fruit", "protein", "comfort", "salty" } end
    return keys[ZombRand(#keys) + 1] or "salty"
end

function WBF.triggerCraving(player, cravingKey, reason)
    player = player or getFirstPlayer()
    if not player or not WBF.SETTINGS.cravingCareEnabled then return false end
    local ok, why = canUsePrenatalCare(player)
    if not ok then
        log("Pregnancy care action blocked target=" .. getPlayerName(player) .. " reason=" .. tostring(why or "not useful"))
        return false
    end
    local s = getState(player)
    if not s or not s.pregnant then
        log("Craving action ignored: no active pregnancy target=" .. getPlayerName(player))
        return false
    end

    local month = clamp(tonumber(s.month) or currentMonthFromTime(s), 1, 9)
    cravingKey = cravingKey or pickCravingKey(month)
    local profile = WBF.CRAVING_PROFILES[cravingKey] or WBF.CRAVING_PROFILES.salty
    local hour = nowHours()

    s.currentCravingKey = cravingKey
    s.currentCravingLabel = profile.label
    s.currentCravingMonth = month
    s.currentCravingReason = tostring(reason or "context")
    s.currentCravingHour = hour
    s.cravingsTriggered = (tonumber(s.cravingsTriggered) or 0) + 1
    s.lastCravingSatisfied = false

    WBF.emitPairedDialogue(player, getLikelySpouse(player), {
        category = "pregnancy_craving",
        key = tostring(cravingKey),
        reason = tostring(reason or "craving"),
        playerLine = profile.selfLine,
        spouseLine = profile.spouseLine,
        medicalLine = profile.medicalLine,
    })

    log("Craving triggered target=" .. getPlayerName(player)
        .. " month=" .. tostring(month)
        .. " key=" .. tostring(cravingKey)
        .. " label=" .. tostring(profile.label)
        .. " reason=" .. tostring(reason))

    return true
end

function WBF.maybeTriggerCraving(player, month, reason)
    if not WBF.SETTINGS.cravingAutoPrompts then return false end
    local s = getState(player)
    if not s or not s.pregnant then return false end
    local hour = nowHours()
    local last = tonumber(s.lastAutoCravingHour) or -999999
    local gap = tonumber(WBF.SETTINGS.cravingCheckGapHours) or 8
    if hour - last < gap then return false end
    s.lastAutoCravingHour = hour
    local chance = tonumber(WBF.SETTINGS.cravingAutoChancePercent) or 14
    if ZombRand(100) >= chance then return false end
    return WBF.triggerCraving(player, nil, reason or "auto")
end

function WBF.satisfyCurrentCraving(player, item, reason)
    player = player or getFirstPlayer()
    if not player or not WBF.SETTINGS.cravingCareEnabled then return false end
    local ok, why = canUsePrenatalCare(player)
    if not ok then
        log("Pregnancy care action blocked target=" .. getPlayerName(player) .. " reason=" .. tostring(why or "not useful"))
        return false
    end
    local s = getState(player)
    if not s or not s.pregnant then
        log("Craving satisfy ignored: no active pregnancy target=" .. getPlayerName(player))
        return false
    end

    local cravingKey = tostring(s.currentCravingKey or "")
    if cravingKey == "" then
        say(player, "I do not have a specific craving right now.")
        return false
    end

    item = item or findPregnancySnackItem(player)
    if not item then
        say(player, "I need something snackable first.")
        return false
    end

    removeItemFromInventory(player, item)

    local profile = WBF.CRAVING_PROFILES[cravingKey] or WBF.CRAVING_PROFILES.salty
    s.lastCravingSatisfied = true
    s.lastCravingSatisfiedHour = nowHours()
    s.cravingsSatisfied = (tonumber(s.cravingsSatisfied) or 0) + 1
    s.prenatalCareScore = (tonumber(s.prenatalCareScore) or 0) + 1

    if WBF.SETTINGS.cravingEffects then
        setStatsDelta(player, profile.effects)
    end

    WBF.emitPairedDialogue(player, getLikelySpouse(player), {
        category = "pregnancy_craving",
        key = "satisfied_" .. tostring(cravingKey),
        reason = tostring(reason or "satisfyCraving"),
        playerLine = "That helped more than I expected.",
        spouseLine = "Then we remember that. I will keep looking for what stays down.",
        medicalLine = "Craving satisfied. Tracking tolerated foods is useful in this simplified survival model.",
    })

    log("Craving satisfied target=" .. getPlayerName(player)
        .. " key=" .. tostring(cravingKey)
        .. " item=" .. tostring(item and item.getFullType and item:getFullType() or item)
        .. " satisfiedCount=" .. tostring(s.cravingsSatisfied)
        .. " careScore=" .. tostring(s.prenatalCareScore)
        .. " reason=" .. tostring(reason))

    return true
end

function WBF.runHydrationCare(player, item, reason)
    player = player or getFirstPlayer()
    if not player or not WBF.SETTINGS.hydrationCareEnabled then return false end
    local ok, why = canUsePrenatalCare(player)
    if not ok then
        log("Pregnancy care action blocked target=" .. getPlayerName(player) .. " reason=" .. tostring(why or "not useful"))
        return false
    end
    local s = getState(player)
    if not s or not s.pregnant then
        log("Hydration care ignored: no active pregnancy target=" .. getPlayerName(player))
        return false
    end

    item = item or findElectrolyteDrinkItem(player)
    if item then
        removeItemFromInventory(player, item)
    end

    s.hydrationChecks = (tonumber(s.hydrationChecks) or 0) + 1
    s.lastHydrationCareHour = nowHours()
    s.lastHydrationCareReason = tostring(reason or "contextHydration")
    s.prenatalCareScore = (tonumber(s.prenatalCareScore) or 0) + 1

    if WBF.SETTINGS.cravingEffects then
        setStatsDelta(player, { thirst = -0.018, stress = -0.003, fatigue = -0.002 })
    end

    local usedText = item and "I drank something and slowed down for a minute." or "I slowed down and focused on water."
    WBF.emitPairedDialogue(player, getLikelySpouse(player), {
        category = "pregnancy_hydration",
        key = "hydration_check",
        reason = tostring(reason or "hydration"),
        playerLine = usedText,
        spouseLine = "Good. Small steady checks beat waiting until you crash.",
        medicalLine = "Hydration check recorded. In real care, severe vomiting/dehydration would need medical attention.",
    })

    log("Hydration care target=" .. getPlayerName(player)
        .. " checks=" .. tostring(s.hydrationChecks)
        .. " usedItem=" .. tostring(item ~= nil)
        .. " careScore=" .. tostring(s.prenatalCareScore)
        .. " reason=" .. tostring(reason))

    return true
end

function WBF.printCravingStatus(player)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s then return false end
    log("---- Craving / Hydration Status ----")
    log("target=" .. getPlayerName(player)
        .. " pregnant=" .. tostring(s.pregnant)
        .. " month=" .. tostring(s.month)
        .. " cravingKey=" .. tostring(s.currentCravingKey)
        .. " cravingLabel=" .. tostring(s.currentCravingLabel)
        .. " triggered=" .. tostring(s.cravingsTriggered)
        .. " satisfied=" .. tostring(s.cravingsSatisfied)
        .. " lastSatisfied=" .. tostring(s.lastCravingSatisfied))
    log("hydrationChecks=" .. tostring(s.hydrationChecks)
        .. " careScore=" .. tostring(s.prenatalCareScore)
        .. " lastHydrationHour=" .. tostring(s.lastHydrationCareHour))
    log("------------------------------------")
    return true
end

function WBF.giveDebugPregnancySnackPack(player)
    player = player or getFirstPlayer()
    if not player then return false end
    local item = addInventoryItem(player, WBF.PREGNANCY_SNACK_FULLTYPE)
    if item then
        log("Debug pregnancy snack pack added target=" .. getPlayerName(player))
        log("Debug gave pregnancy snack pack target=" .. getPlayerName(player))
        return true
    end
    log("Debug failed to add pregnancy snack pack target=" .. getPlayerName(player))
    return false
end

function WBF.giveDebugElectrolyteDrink(player)
    player = player or getFirstPlayer()
    if not player then return false end
    local item = addInventoryItem(player, WBF.ELECTROLYTE_DRINK_FULLTYPE)
    if item then
        log("Debug electrolyte drink added target=" .. getPlayerName(player))
        log("Debug gave electrolyte drink target=" .. getPlayerName(player))
        return true
    end
    log("Debug failed to add electrolyte drink target=" .. getPlayerName(player))
    return false
end


-- ---------------------------------------------------------------------------
-- Rest + strain care support
-- ---------------------------------------------------------------------------
WBF.REST_PROFILES = WBF.REST_PROFILES or {
    [1] = {
        label = "early rest check",
        selfLine = "I should not ignore the tired feeling just because it is early.",
        spouseLine = "Then we keep the day smaller. Rest counts as planning.",
        medicalLine = "Early-pregnancy rest support: fatigue can be significant even before visible changes.",
        effects = { fatigue = -0.006, stress = -0.003, unhappiness = -0.001 },
    },
    [2] = {
        label = "nausea-safe rest",
        selfLine = "A quiet sit-down might keep the nausea from getting worse.",
        spouseLine = "I will keep smells and noise away from you for a bit.",
        medicalLine = "First-trimester support: quiet rest, small sips, and reduced triggers are practical symptom care.",
        effects = { fatigue = -0.007, stress = -0.003, thirst = -0.002, unhappiness = -0.001 },
    },
    [3] = {
        label = "fatigue pacing",
        selfLine = "I need a real break before I push past the warning signs.",
        spouseLine = "We pause now. You do not have to earn rest.",
        medicalLine = "Fatigue pacing: shorter work blocks and planned rest reduce overexertion risk.",
        effects = { fatigue = -0.009, stress = -0.004, unhappiness = -0.001 },
    },
    [4] = {
        label = "lighter-load rest",
        selfLine = "This is a good point to take weight off my feet.",
        spouseLine = "Put the bag down. I can carry more for a while.",
        medicalLine = "Second-trimester care: load reduction, hydration, and rest breaks help with musculoskeletal strain.",
        effects = { fatigue = -0.010, stress = -0.004, unhappiness = -0.002 },
    },
    [5] = {
        label = "back strain rest",
        selfLine = "My back is starting to complain. I should sit before it gets worse.",
        spouseLine = "Chair, bed, floor, whatever is safest. I will watch the door.",
        medicalLine = "Mid-pregnancy strain support: back discomfort and posture fatigue benefit from safe rest intervals.",
        effects = { fatigue = -0.012, stress = -0.004, unhappiness = -0.003 },
    },
    [6] = {
        label = "rest and hydration pressure",
        selfLine = "I need water and a rest break before we decide anything else.",
        spouseLine = "Agreed. We reset first, then move.",
        medicalLine = "Pregnancy care: hydration and rest become more important as growth demand rises.",
        effects = { fatigue = -0.013, stress = -0.004, thirst = -0.004, unhappiness = -0.002 },
    },
    [7] = {
        label = "third-trimester strain guard",
        selfLine = "No sudden moves. I need a safer pace.",
        spouseLine = "I will take point. You pick the pace and I match it.",
        medicalLine = "Third-trimester support: fall prevention, slow transitions, and frequent rest are priority.",
        effects = { fatigue = -0.015, stress = -0.005, unhappiness = -0.003 },
    },
    [8] = {
        label = "late-pregnancy rest priority",
        selfLine = "I need to stop and get comfortable before my body forces the issue.",
        spouseLine = "You rest. I will handle the room and supplies.",
        medicalLine = "Late-pregnancy care: rest positioning, hydration, and safe shelter take priority over travel.",
        effects = { fatigue = -0.018, stress = -0.006, thirst = -0.003, unhappiness = -0.004 },
    },
    [9] = {
        label = "labor-watch rest",
        selfLine = "I need a stable place to sit, breathe, and pay attention to changes.",
        spouseLine = "I am not leaving your side. We keep the space calm and ready.",
        medicalLine = "Labor-watch support: rest, fluids, clean shelter, supplies, and monitoring contraction pattern or warning signs.",
        effects = { fatigue = -0.020, stress = -0.007, thirst = -0.003, unhappiness = -0.004 },
    },
}

local function getRestProfileForMonth(month)
    month = clamp(month or 1, 1, 9)
    return WBF.REST_PROFILES[month] or WBF.REST_PROFILES[1]
end

function WBF.runRestCare(player, item, reason)
    player = player or getFirstPlayer()
    if not player or not WBF.SETTINGS.restCareEnabled then return false end

    local ok, why = canUsePrenatalCare(player)
    if not ok then
        log("Prenatal care action blocked target=" .. getPlayerName(player) .. " reason=" .. tostring(why or "not useful"))
        return false
    end

    local s = getState(player)
    if not s or not s.pregnant then
        log("Rest care ignored: no active pregnancy target=" .. getPlayerName(player))
        return false
    end

    local month = clamp(tonumber(s.month) or currentMonthFromTime(s), 1, 9)
    local profile = getRestProfileForMonth(month)
    item = item or findSupportPillowItem(player)
    local usedPillow = item ~= nil

    -- Do not consume regular pillows/cushions. The custom support pillow is treated as reusable too.
    s.restCareSessions = (tonumber(s.restCareSessions) or 0) + 1
    s.lastRestCareHour = nowHours()
    s.lastRestCareLabel = profile.label
    s.lastRestCareMonth = month
    s.lastRestCareUsedPillow = usedPillow
    s.lastRestCareReason = tostring(reason or "contextRestCare")
    s.prenatalCareScore = (tonumber(s.prenatalCareScore) or 0) + 1

    if WBF.SETTINGS.restCareEffects and profile.effects then
        setStatsDelta(player, profile.effects)
    end

    local playerLine = profile.selfLine
    if usedPillow then
        playerLine = playerLine .. " The support pillow helps a little."
    end

    WBF.emitPairedDialogue(player, getLikelySpouse(player), {
        category = "pregnancy_rest_care",
        key = "rest_care_month_" .. tostring(month),
        reason = tostring(reason or "restCare"),
        playerLine = playerLine,
        spouseLine = profile.spouseLine,
        medicalLine = profile.medicalLine,
        month = month,
    })

    log("Rest care target=" .. getPlayerName(player)
        .. " month=" .. tostring(month)
        .. " label=" .. tostring(profile.label)
        .. " usedPillow=" .. tostring(usedPillow)
        .. " sessions=" .. tostring(s.restCareSessions)
        .. " careScore=" .. tostring(s.prenatalCareScore)
        .. " reason=" .. tostring(reason))

    return true
end

function WBF.maybeTriggerRestCare(player, month, reason)
    if not WBF.SETTINGS.restCareEnabled or not WBF.SETTINGS.restCareAutoPrompts then return false end
    player = player or getFirstPlayer()
    if not player then return false end
    local s = getState(player)
    if not s or not s.pregnant then return false end

    local now = nowHours()
    local last = tonumber(s.lastRestCareHour) or -999999
    local gap = tonumber(WBF.SETTINGS.restCareCheckGapHours) or 8
    if now - last < gap then return false end

    local chance = tonumber(WBF.SETTINGS.restCareAutoChancePercent) or 12
    -- Later months get more rest-care chances.
    local monthBonus = math.max(0, (tonumber(month) or 1) - 4) * 3
    local roll = ZombRand and ZombRand(100) or math.random(0, 99)
    if roll >= (chance + monthBonus) then return false end

    return WBF.runRestCare(player, nil, reason or "autoRestCare")
end

function WBF.printRestCareStatus(player)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s then return false end
    log("---- Rest / Strain Care Status ----")
    log("target=" .. getPlayerName(player)
        .. " pregnant=" .. tostring(s.pregnant)
        .. " month=" .. tostring(s.month)
        .. " restSessions=" .. tostring(s.restCareSessions)
        .. " lastRestLabel=" .. tostring(s.lastRestCareLabel)
        .. " lastRestMonth=" .. tostring(s.lastRestCareMonth))
    log("lastRestHour=" .. tostring(s.lastRestCareHour)
        .. " usedPillow=" .. tostring(s.lastRestCareUsedPillow)
        .. " careScore=" .. tostring(s.prenatalCareScore)
        .. " reason=" .. tostring(s.lastRestCareReason))
    log("-----------------------------------")
    return true
end

function WBF.giveDebugSupportPillow(player)
    player = player or getFirstPlayer()
    if not player then return false end
    local item = addInventoryItem(player, WBF.PREGNANCY_SUPPORT_PILLOW_FULLTYPE)
    if item then
        log("Debug pregnancy support pillow added target=" .. getPlayerName(player))
        log("Debug gave pregnancy support pillow target=" .. getPlayerName(player))
        return true
    end
    log("Debug failed to add pregnancy support pillow target=" .. getPlayerName(player))
    return false
end


local function getObjectPropertyLower(obj, propName)
    if not obj or not obj.getProperties then return "" end
    local props = obj:getProperties()
    if not props then return "" end
    local value = nil
    safeCall("object property " .. tostring(propName), function()
        if props.has and props:has(propName) and props.get then
            value = props:get(propName)
        end
    end)
    return tostring(value or ""):lower()
end

local function getSpriteNameLower(obj)
    if not obj or not obj.getSprite then return "" end
    local sprite = obj:getSprite()
    if not sprite or not sprite.getName then return "" end
    local name = safeCall("spriteName", function() return sprite:getName() end)
    return tostring(name or ""):lower()
end

local function isToiletObject(obj)
    if not obj then return false end

    local customName = getObjectPropertyLower(obj, "CustomName")
    local groupName = getObjectPropertyLower(obj, "GroupName")
    local spriteName = getSpriteNameLower(obj)

    if customName:find("toilet", 1, true) then return true end
    if groupName:find("toilet", 1, true) then return true end

    -- Fallback for tile sets whose movable name is not populated.
    -- This is intentionally conservative: bathrooms fixtures contain many sinks,
    -- so the custom name path above is preferred whenever available.
    if spriteName:find("toilet", 1, true) then return true end

    return false
end

local function findToiletInWorldObjects(worldobjects)
    if not worldobjects then return nil end
    for _, obj in ipairs(worldobjects) do
        if isToiletObject(obj) then return obj end

        local square = nil
        safeCall("worldobject square", function()
            if obj and obj.getSquare then square = obj:getSquare() end
        end)

        if square and square.getObjects then
            local objects = square:getObjects()
            if objects then
                for i = 0, objects:size() - 1 do
                    local candidate = objects:get(i)
                    if isToiletObject(candidate) then return candidate end
                end
            end
        end
    end
    return nil
end

local function detectPregnancyForTest(player)
    local s = getState(player)
    if s and s.pregnant then
        local days = getPregnancyDays(s)
        if days < (tonumber(WBF.SETTINGS.pregnancyTestDetectAfterDays) or 7) then
            return "inconclusive", days, "Pregnancy state exists, but it is too early for a reliable home test."
        end
        if days < (tonumber(WBF.SETTINGS.pregnancyTestFaintPositiveBeforeDays) or 14) then
            return "positive", days, "Faint positive."
        end
        return "positive", days, "Positive."
    end

    local coreResult = safeCall("external pregnancy core probe", function()
        if WolfBondPregnancyCore then
            if WolfBondPregnancyCore.isPregnant then
                return WolfBondPregnancyCore.isPregnant(player)
            elseif WolfBondPregnancyCore.IsPregnant then
                return WolfBondPregnancyCore.IsPregnant(player)
            elseif WolfBondPregnancyCore.getState then
                local cs = WolfBondPregnancyCore.getState(player)
                if type(cs) == "table" then return cs.pregnant or cs.isPregnant end
            end
        end
        return nil
    end)

    if coreResult == true then
        return "positive", 999, "Positive from external pregnancy core."
    end

    local root = getRootModData(player)
    if type(root) == "table" then
        local keys = {
            "WolfBondPregnancyCore",
            "WolfBondPregnancy",
            "WolfBond_PrivatePregnancy",
            "Pregnancy",
        }
        for _, key in ipairs(keys) do
            local t = root[key]
            if type(t) == "table" and (t.pregnant == true or t.isPregnant == true) then
                return "positive", tonumber(t.pregnancyDays or t.days or 999) or 999, "Positive from saved pregnancy marker: " .. key
            end
        end
    end

    return "negative", 0, "No pregnancy marker found."
end


WBF.TEST_RESULT_DIALOGUE = WBF.TEST_RESULT_DIALOGUE or {
    positive = {
        player = {
            "The test is positive.",
            "I think it is real. I am pregnant.",
            "It is positive. We need to start planning.",
        },
        spouse = {
            "Then we protect you both. I am right here.",
            "We will take this one day at a time. You are not alone.",
            "Okay. Food, water, rest, safety. We will make room for this.",
        },
        medical = {
            "Positive home test. I should track timing, symptoms, hydration, and rest.",
            "Likely positive hCG marker. I should avoid unnecessary strain and monitor symptoms.",
        },
    },
    negative = {
        player = {
            "The test is negative.",
            "It says negative.",
            "No positive line. Not this time.",
        },
        spouse = {
            "Whatever it says, I am still with you.",
            "We are okay. We will keep taking care of each other.",
            "Come here. That answer does not change us.",
        },
        medical = {
            "Negative result. If symptoms continue, retesting later would make sense.",
            "Negative home test. Timing can matter; a repeat test may be useful if signs persist.",
        },
    },
    inconclusive = {
        player = {
            "The result is too faint to trust yet.",
            "I cannot tell. We should test again later.",
            "It is not clear. I need a few more days.",
        },
        spouse = {
            "Then we wait and test again. I will be here either way.",
            "Do not carry that worry alone. We will check again soon.",
            "A few more days. We will keep things calm until we know.",
        },
        medical = {
            "Inconclusive result. It may be too early for a reliable home test.",
            "Faint or unclear line. Retesting after more time would reduce uncertainty.",
        },
    },
}

local function applyTestResultEffects(player, spouse, result)
    if not WBF.SETTINGS.pregnancyTestPartnerEffects then return end

    if result == "positive" then
        -- Relief/bonding, but keep it mild because apocalypse pregnancy is both happy and stressful.
        setStatsDelta(player, { stress = -0.015, unhappiness = -0.004 })
        if spouse then setStatsDelta(spouse, { stress = -0.01, unhappiness = -0.003 }) end
    elseif result == "negative" then
        setStatsDelta(player, { stress = 0.006, unhappiness = 0.003 })
        if spouse then setStatsDelta(spouse, { stress = 0.003, unhappiness = 0.001 }) end
    elseif result == "inconclusive" then
        setStatsDelta(player, { stress = 0.012, unhappiness = 0.004 })
        if spouse then setStatsDelta(spouse, { stress = 0.006, unhappiness = 0.002 }) end
    end
end

function WBF.reactToPregnancyTestResult(player, result, days, note, reason)
    player = player or getFirstPlayer()
    if not player then return false end
    result = tostring(result or "negative")
    local pack = WBF.TEST_RESULT_DIALOGUE[result] or WBF.TEST_RESULT_DIALOGUE.negative
    local spouse = getLikelySpouse(player)
    local medical = hasMedicalProfession(player)

    local playerLine = choose(pack.player)
    if WBF.SETTINGS.pregnancyTestMedicalDialogue and medical and pack.medical then
        playerLine = choose(pack.medical) or playerLine
    end

    local spouseLine = nil
    if WBF.SETTINGS.pregnancyTestPartnerReaction and WBF.SETTINGS.spouseDialogue and spouse then
        spouseLine = choose(pack.spouse) or "I am here with you."
    end

    if WBF.emitPairedDialogue then
        WBF.emitPairedDialogue("pregnancy_test_result", result, player, spouse, playerLine, spouseLine, {
            result = result,
            days = round2(days or 0),
            note = tostring(note or ""),
            reason = tostring(reason or "test"),
            medicalVariant = medical == true,
        })
    else
        say(player, playerLine)
        if spouseLine then say(spouse, spouseLine) end
    end

    applyTestResultEffects(player, spouse, result)

    local s = getState(player)
    if s then
        s.lastPregnancyTestReactionWorldAgeHours = nowHours()
        s.lastPregnancyTestReactionResult = result
        s.lastPregnancyTestReactionReason = tostring(reason or "test")
    end

    log("Pregnancy test reaction result=" .. tostring(result)
        .. " target=" .. getPlayerName(player)
        .. " spouse=" .. getPlayerName(spouse)
        .. " days=" .. tostring(round2(days or 0))
        .. " note=" .. tostring(note)
        .. " reason=" .. tostring(reason or "test"))

    return true
end

function WBF.printLastPregnancyTest(player)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s then return false end

    log("Last pregnancy test target=" .. getPlayerName(player)
        .. " result=" .. tostring(s.lastPregnancyTestResult)
        .. " days=" .. tostring(s.lastPregnancyTestDays)
        .. " note=" .. tostring(s.lastPregnancyTestNote)
        .. " testHour=" .. tostring(s.lastPregnancyTestWorldAgeHours)
        .. " reactionHour=" .. tostring(s.lastPregnancyTestReactionWorldAgeHours))
    return true
end

function WBF.forcePregnancyTestReaction(player, result)
    player = player or getFirstPlayer()
    result = tostring(result or "positive")
    return WBF.reactToPregnancyTestResult(player, result, 0, "Forced debug pregnancy test reaction.", "debug")
end


-- ---------------------------------------------------------------------------
-- Pregnancy symptom + spouse care prompts
-- ---------------------------------------------------------------------------
WBF.SYMPTOM_EVENTS = WBF.SYMPTOM_EVENTS or {
    nausea = {
        minMonth = 1,
        maxMonth = 4,
        label = "Nausea / smell sensitivity",
        player = {
            "That smell just hit me all at once.",
            "I need a minute. My stomach turned.",
            "Food sounds good and terrible at the same time.",
        },
        spouse = {
            "Small sips first. I will find something plain.",
            "Sit down for a second. I will keep watch.",
            "No rushing. We can wait this out.",
        },
        medical = {
            "Nausea spike. Fluids and small portions are the priority.",
            "Likely first-trimester nausea pattern. Hydration matters more than forcing a full meal.",
        },
        effects = { stress = 0.006, hunger = 0.006, thirst = 0.01, unhappiness = 0.003 },
    },
    craving = {
        minMonth = 2,
        maxMonth = 9,
        label = "Craving / food focus",
        player = {
            "I cannot stop thinking about something salty.",
            "If we find anything sweet, I might cry.",
            "My appetite just changed its mind again.",
        },
        spouse = {
            "Then food goes on the priority list.",
            "I will check every kitchen we pass.",
            "Tell me what sounds possible. I will look.",
        },
        medical = {
            "Appetite shift noted. Calories, fluids, and tolerated foods are useful survival data.",
            "Cravings are not a prescription, but tracking what stays down is practical.",
        },
        effects = { hunger = 0.014, stress = 0.002 },
    },
    fatigue = {
        minMonth = 1,
        maxMonth = 9,
        label = "Pregnancy fatigue",
        player = {
            "I am more tired than I should be.",
            "My legs feel heavy today.",
            "I need to slow down before I crash.",
        },
        spouse = {
            "Then we slow down before your body makes the decision for us.",
            "I will carry more. You keep your strength.",
            "We stop early. No argument.",
        },
        medical = {
            "Fatigue is expected, but overexertion is a risk multiplier.",
            "Energy conservation is the treatment plan today.",
        },
        effects = { fatigue = 0.018, stress = 0.003 },
    },
    back_strain = {
        minMonth = 4,
        maxMonth = 9,
        label = "Back / abdomen strain",
        player = {
            "My back is pulling again.",
            "The weight is sitting low today.",
            "I need to stretch before we keep moving.",
        },
        spouse = {
            "Lean on me. We are not sprinting anywhere.",
            "Drop the heavy bag. I have it.",
            "We find a chair, a bed, anything. Rest first.",
        },
        medical = {
            "Musculoskeletal strain increasing. Load reduction and rest are appropriate.",
            "Late-pregnancy posture strain noted. Avoid falls and sudden movement.",
        },
        effects = { fatigue = 0.014, stress = 0.006, unhappiness = 0.004 },
    },
    movement = {
        minMonth = 5,
        maxMonth = 9,
        label = "Fetal movement awareness",
        player = {
            "I felt movement.",
            "The baby is awake.",
            "That was a strong kick.",
        },
        spouse = {
            "Hey little one. Stay safe in there.",
            "That sound in your voice is everything.",
            "One more reason we make it through today.",
        },
        medical = {
            "Movement felt. Pattern awareness is useful, but this is still a survival approximation.",
            "Fetal movement noted. Calm, hydration, and rest remain priorities.",
        },
        effects = { stress = -0.004, unhappiness = -0.002 },
    },
    sleep_trouble = {
        minMonth = 6,
        maxMonth = 9,
        label = "Sleep disruption",
        player = {
            "I could barely get comfortable.",
            "I woke up every hour.",
            "Sleep is not simple anymore.",
        },
        spouse = {
            "We will make the bed safer and warmer tonight.",
            "You take the better side. I will keep watch.",
            "If you wake up, wake me too.",
        },
        medical = {
            "Sleep disruption is common late. Recovery time should be protected.",
            "Poor sleep increases stress and fatigue; schedule rest before travel.",
        },
        effects = { fatigue = 0.018, stress = 0.006, unhappiness = 0.003 },
    },
    labor_watch = {
        minMonth = 9,
        maxMonth = 9,
        label = "Labor watch",
        player = {
            "That tightening felt different.",
            "I do not want to be far from shelter.",
            "We need to keep supplies close.",
        },
        spouse = {
            "Then we stay near shelter. I am not leaving your side.",
            "Clean water, towels, food, safe room. I will check it all.",
            "You say stop, we stop.",
        },
        medical = {
            "Late-term tightening. Track timing, hydration, pain, and safety.",
            "Labor watch condition. Prioritize clean shelter and immediate support.",
        },
        effects = { stress = 0.012, fatigue = 0.012, thirst = 0.006 },
    },
}

local function availableSymptomsForMonth(month)
    local out = {}
    for key, event in pairs(WBF.SYMPTOM_EVENTS) do
        local minM = tonumber(event.minMonth) or 1
        local maxM = tonumber(event.maxMonth) or 9
        if month >= minM and month <= maxM then
            table.insert(out, key)
        end
    end
    table.sort(out)
    return out
end

function WBF.triggerSymptom(player, symptomKey, reason)
    player = player or getFirstPlayer()
    if not player then return false end
    local s = getState(player)
    if not s or not s.pregnant then
        log("triggerSymptom ignored: target is not pregnant name=" .. getPlayerName(player))
        return false
    end

    local month = currentMonthFromTime(s)
    symptomKey = tostring(symptomKey or "")
    local event = WBF.SYMPTOM_EVENTS[symptomKey]
    if not event then
        local list = availableSymptomsForMonth(month)
        if #list == 0 then return false end
        symptomKey = choose(list)
        event = WBF.SYMPTOM_EVENTS[symptomKey]
    end
    if not event then return false end

    local playerLine = choose(event.player)
    local medical = hasMedicalProfession(player)
    if WBF.SETTINGS.symptomConsoleEducation and medical and event.medical then
        playerLine = choose(event.medical) or playerLine
    end

    local spouse = getLikelySpouse(player)
    local spouseLine = nil
    if WBF.SETTINGS.symptomPartnerResponse and spouse then
        spouseLine = choose(event.spouse)
    end

    if WBF.emitPairedDialogue then
        WBF.emitPairedDialogue("pregnancy_symptom", symptomKey, player, spouse, playerLine, spouseLine, {
            month = month,
            label = event.label,
            reason = tostring(reason or "manual"),
        })
    else
        say(player, playerLine)
        if spouseLine then say(spouse, spouseLine) end
    end

    if WBF.SETTINGS.symptomEffects and event.effects then
        setStatsDelta(player, event.effects)
    end

    s.lastSymptomKey = symptomKey
    s.lastSymptomLabel = event.label
    s.lastSymptomMonth = month
    s.lastSymptomWorldAgeHours = nowHours()
    s.lastSymptomReason = tostring(reason or "manual")

    log("Symptom event target=" .. getPlayerName(player)
        .. " month=" .. tostring(month)
        .. " key=" .. tostring(symptomKey)
        .. " label=" .. tostring(event.label)
        .. " reason=" .. tostring(reason or "manual"))
    return true
end

function WBF.maybeTriggerSymptom(player, month, reason)
    if not WBF.SETTINGS.symptomSystemEnabled or not WBF.SETTINGS.symptomAutoPrompts then return false end
    player = player or getFirstPlayer()
    if not player then return false end
    local s = getState(player)
    if not s or not s.pregnant then return false end

    local now = nowHours()
    local last = tonumber(s.lastSymptomWorldAgeHours) or -999999
    local gap = tonumber(WBF.SETTINGS.symptomCheckGapHours) or 6
    if now - last < gap then return false end

    local chance = tonumber(WBF.SETTINGS.symptomAutoChancePercent) or 18
    local roll = ZombRand and ZombRand(100) or math.random(0, 99)
    if roll >= chance then return false end

    return WBF.triggerSymptom(player, nil, reason or "auto")
end

function WBF.printLastSymptom(player)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s then return false end
    log("Last symptom target=" .. getPlayerName(player)
        .. " key=" .. tostring(s.lastSymptomKey)
        .. " label=" .. tostring(s.lastSymptomLabel)
        .. " month=" .. tostring(s.lastSymptomMonth)
        .. " hour=" .. tostring(s.lastSymptomWorldAgeHours)
        .. " reason=" .. tostring(s.lastSymptomReason))
    return true
end




function WBF.usePregnancyTestAtToilet(player, toiletObject, testItem)
    player = player or getFirstPlayer()
    if not player then return false end

    testItem = testItem or findPregnancyTestItem(player)
    if not testItem then
        say(player, "I need a pregnancy test first.")
        return false
    end

    if WBF.SETTINGS.adultOnly and not isAdult(player) then
        log("Pregnancy test blocked by safety gate target=" .. getPlayerName(player))
        return false
    end

    if not isFemaleCharacter(player) then
        say(player, "This test is not useful for me.")
        return false
    end

    if WBF.SETTINGS.pregnancyTestRequiresToilet and not isToiletObject(toiletObject) then
        say(player, "I need to use this at a toilet.")
        return false
    end

    local result, days, note = detectPregnancyForTest(player)
    local resultItemType = WBF.PREGNANCY_TEST_NEGATIVE_FULLTYPE
    if result == "positive" then
        resultItemType = WBF.PREGNANCY_TEST_POSITIVE_FULLTYPE
    elseif result == "inconclusive" then
        resultItemType = WBF.PREGNANCY_TEST_INCONCLUSIVE_FULLTYPE
    end

    if WBF.SETTINGS.pregnancyTestConsumeOnUse then
        removeItemFromInventory(player, testItem)
        addResultItem(player, resultItemType, result, note)
    end

    local s = getState(player)
    if s then
        s.lastPregnancyTestResult = result
        s.lastPregnancyTestWorldAgeHours = nowHours()
        s.lastPregnancyTestDays = round2(days or 0)
        s.lastPregnancyTestNote = note
    end

    log("Pregnancy test used target=" .. getPlayerName(player)
        .. " result=" .. tostring(result)
        .. " days=" .. tostring(round2(days or 0))
        .. " note=" .. tostring(note))

    WBF.reactToPregnancyTestResult(player, result, days, note, "toiletTest")

    return true
end

WolfBondPregnancyTestAction = ISBaseTimedAction:derive("WolfBondPregnancyTestAction")

function WolfBondPregnancyTestAction:isValid()
    if not self.character or not self.testItem or not self.character.getInventory then return false end
    local inv = self.character:getInventory()
    if not inv then return false end
    if isClient() and self.testItem.getID and inv.containsID then
        return inv:containsID(self.testItem:getID())
    end
    if inv.contains then
        return inv:contains(self.testItem)
    end
    return true
end

function WolfBondPregnancyTestAction:waitToStart()
    if self.toiletObject and self.character and self.character.faceThisObject then
        self.character:faceThisObject(self.toiletObject)
        return self.character:shouldBeTurning()
    end
    return false
end

function WolfBondPregnancyTestAction:update()
    if self.testItem and self.testItem.setJobDelta then
        self.testItem:setJobDelta(self:getJobDelta())
    end
    if self.character and self.character.setMetabolicTarget and Metabolics then
        self.character:setMetabolicTarget(Metabolics.LightWork)
    end
end

function WolfBondPregnancyTestAction:start()
    if isClient() and self.testItem and self.testItem.getID then
        self.testItem = self.character:getInventory():getItemById(self.testItem:getID())
    end
    if self.testItem and self.testItem.setJobType then
        self.testItem:setJobType("Taking pregnancy test")
        self.testItem:setJobDelta(0.0)
    end
    say(self.character, "I need a moment.")
end

function WolfBondPregnancyTestAction:stop()
    if self.testItem and self.testItem.setJobDelta then
        self.testItem:setJobDelta(0.0)
    end
    ISBaseTimedAction.stop(self)
end

function WolfBondPregnancyTestAction:perform()
    if self.testItem and self.testItem.setJobDelta then
        self.testItem:setJobDelta(0.0)
    end
    WBF.usePregnancyTestAtToilet(self.character, self.toiletObject, self.testItem)
    ISBaseTimedAction.perform(self)
end

function WolfBondPregnancyTestAction:new(character, toiletObject, testItem)
    local o = ISBaseTimedAction.new(self, character)
    o.character = character
    o.toiletObject = toiletObject
    o.testItem = testItem
    o.maxTime = tonumber(WBF.SETTINGS.pregnancyTestTime) or 220
    o.stopOnWalk = true
    o.stopOnRun = true
    o.stopOnAim = true
    return o
end

function WBF.queuePregnancyTestAtToilet(player, toiletObject)
    player = player or getFirstPlayer()
    if not player then return false end
    local item = findPregnancyTestItem(player)
    if not item then
        say(player, "I need a pregnancy test first.")
        return false
    end

    if not isFemaleCharacter(player) then
        say(player, "This test is not useful for me.")
        return false
    end

    if WBF.SETTINGS.pregnancyTestRequiresToilet and not isToiletObject(toiletObject) then
        say(player, "I need a toilet for this.")
        return false
    end

    if toiletObject and toiletObject.getSquare and luautils and luautils.walkAdj then
        local square = toiletObject:getSquare()
        if square and not luautils.walkAdj(player, square) then
            return false
        end
    end

    ISTimedActionQueue.add(WolfBondPregnancyTestAction:new(player, toiletObject, item))
    return true
end

function WBF.giveDebugPregnancyTest(player)
    player = player or getFirstPlayer()
    local inv = getInventory(player)
    if not inv then return false end
    local item = safeCall("give debug pregnancy test", function() return inv:AddItem(WBF.PREGNANCY_TEST_FULLTYPE) end)
    if item then
        log("Gave pregnancy test to " .. getPlayerName(player))
        log("Debug pregnancy test added target=" .. getPlayerName(player))
        return true
    end
    log("Failed to give pregnancy test. Is the item script loaded?")
    return false
end



-- ---------------------------------------------------------------------------
-- v1.0 completion layer: birth prep, labor, postpartum, Dev Tools handoff
-- ---------------------------------------------------------------------------
-- This section deliberately stays gameplay/simulation focused. It does not attempt
-- risky animation ownership, cosmetic body locking, or automatic BabyCare spawning.
-- It records a clean handoff flag and provides a manual/debug BabyCare handoff probe.

WBF.SETTINGS.birthPrepEnabled = true
WBF.SETTINGS.birthPrepAutoPrompts = true
WBF.SETTINGS.birthPrepAutoChancePercent = 10
WBF.SETTINGS.birthPrepCheckGapHours = 12
WBF.SETTINGS.birthPrepEffects = true

WBF.SETTINGS.laborCareEnabled = true
WBF.SETTINGS.laborCareEffects = true
WBF.SETTINGS.laborAutoSupportPrompts = true
WBF.SETTINGS.laborSupportGapHours = 2

WBF.SETTINGS.postpartumCareEnabled = true
WBF.SETTINGS.postpartumCareEffects = true
WBF.SETTINGS.postpartumAutoPrompts = true
WBF.SETTINGS.postpartumCareGapHours = 8
WBF.SETTINGS.postpartumDaysTracked = 42

WBF.SETTINGS.babyCareHandoffEnabled = true
WBF.SETTINGS.babyCareAutoCall = true -- v1.1 confirmed WolfBondBabyCare.CreateNewborn(parent, partner, opts)
WBF.SETTINGS.babyCarePromptNaming = true
WBF.SETTINGS.babyCarePreventDuplicateNewborn = true
WBF.SETTINGS.moodleSnapshotEnabled = true

WBF.BIRTH_PREP_PROFILES = {
    [7] = {
        label = "early birth-prep talk",
        selfLine = "Can we start keeping the birth things together? I don't want to hunt for them later.",
        spouseLine = "I'll keep the bag packed and close. You won't have to go looking for anything.",
        medicalLine = "Birth preparation: sterile/clean supplies, hydration, rest plan, and emergency red-flag awareness.",
        effects = { stress = -0.003, unhappiness = -0.001 },
    },
    [8] = {
        label = "birth bag ready",
        selfLine = "I want the birth bag where we can reach it without thinking.",
        spouseLine = "I checked it twice. Towels, blanket, water, food. It's all here.",
        medicalLine = "Late pregnancy prep: birth kit, clean textiles, hydration support, postpartum supplies, and transport/emergency planning.",
        effects = { stress = -0.004, unhappiness = -0.002, thirst = -0.001 },
    },
    [9] = {
        label = "full-term readiness",
        selfLine = "Everything needs to stay close now. I don't want us searching when labor starts.",
        spouseLine = "It's ready. When it starts, you look at me and breathe. I'll handle the rest.",
        medicalLine = "Full-term readiness: monitor contraction pattern, fluid loss, bleeding, fever, severe pain, and postpartum recovery needs.",
        effects = { stress = -0.005, unhappiness = -0.002 },
    },
}

WBF.LABOR_STAGES = {
    [1] = {
        label = "early labor watch",
        selfLine = "Okay... that one was different. I think this might be it.",
        spouseLine = "I'm here. Give me your hand. We'll take them one at a time.",
        medicalLine = "Early labor support: hydration, rest between waves, pattern timing, and watching for warning signs.",
        effects = { stress = -0.003, thirst = -0.002, fatigue = 0.004 },
    },
    [2] = {
        label = "active labor support",
        selfLine = "That one's stronger. Keep talking to me.",
        spouseLine = "Look at me. Breathe with me. I'm not going anywhere.",
        medicalLine = "Active labor support: steady breathing, position changes, hydration, warmth, clean setup, and continuous observation.",
        effects = { stress = -0.004, thirst = 0.003, fatigue = 0.008 },
    },
    [3] = {
        label = "delivery support",
        selfLine = "Don't move. I need you right here.",
        spouseLine = "Right here. I've got you. Stay with me.",
        medicalLine = "Delivery support: clean hands/supplies, warmth, newborn warmth/drying, and postpartum bleeding/condition watch.",
        effects = { stress = -0.005, thirst = 0.004, fatigue = 0.012 },
    },
}

WBF.POSTPARTUM_PROFILES = {
    [1] = {
        label = "first day recovery",
        selfLine = "I'm exhausted. Can you take over for a minute?",
        spouseLine = "I've got the baby. You drink something and close your eyes.",
        medicalLine = "Postpartum day one: monitor bleeding, hydration, fever, dizziness, severe pain, and rest needs.",
        effects = { stress = -0.004, thirst = -0.004, hunger = -0.002, unhappiness = -0.002, fatigue = -0.006 },
    },
    [7] = {
        label = "first week recovery",
        selfLine = "I'm better, but I still run out of steam fast.",
        spouseLine = "Small steps. I'll cover the heavy stuff and make sure you eat.",
        medicalLine = "First postpartum week: rest, nutrition, bleeding trend, infection signs, mood, sleep, and support assessment.",
        effects = { stress = -0.003, thirst = -0.003, hunger = -0.002, unhappiness = -0.002, fatigue = -0.004 },
    },
    [14] = {
        label = "two-week adjustment",
        selfLine = "I'm starting to feel like myself again. Just... not all the way yet.",
        spouseLine = "Then we keep taking it slow. There's nothing you need to prove.",
        medicalLine = "Two-week postpartum support: mood check, sleep debt, recovery progression, and continued nutrition/hydration.",
        effects = { stress = -0.003, unhappiness = -0.002, fatigue = -0.003 },
    },
    [42] = {
        label = "six-week recovery milestone",
        selfLine = "Six weeks. Feels like forever and no time at all.",
        spouseLine = "Yeah. We did. Come here.",
        medicalLine = "Six-week recovery milestone: general recovery review, lingering pain, bleeding, mood, fatigue, and ongoing support.",
        effects = { stress = -0.004, unhappiness = -0.003, fatigue = -0.002 },
    },
}

local function findBirthKitItem(player)
    return findItemByNames(player, {
        WBF.BIRTH_KIT_FULLTYPE,
        "WolfBondBirthKit",
        "Base.FirstAidKit",
        "Base.Bandaid",
        "Base.AlcoholWipes",
    })
end

local function findCleanTowelsItem(player)
    return findItemByNames(player, {
        WBF.CLEAN_TOWELS_FULLTYPE,
        "WolfBondCleanTowels",
        "Base.BathTowel",
        "Base.DishCloth",
        "Base.Sheet",
        "Base.RippedSheets",
    })
end

local function findReceivingBlanketItem(player)
    return findItemByNames(player, {
        WBF.RECEIVING_BLANKET_FULLTYPE,
        "WolfBondReceivingBlanket",
        "Base.Sheet",
        "Base.Pillow",
        "Base.RippedSheets",
    })
end

local function findPostpartumPackItem(player)
    return findItemByNames(player, {
        WBF.POSTPARTUM_RECOVERY_PACK_FULLTYPE,
        "WolfBondPostpartumRecoveryPack",
        "Base.Bandage",
        "Base.AlcoholWipes",
        "Base.Bandaid",
    })
end

local function getBirthPrepProfile(month)
    month = clamp(month or 1, 1, 9)
    if month >= 9 then return WBF.BIRTH_PREP_PROFILES[9] end
    if month >= 8 then return WBF.BIRTH_PREP_PROFILES[8] end
    return WBF.BIRTH_PREP_PROFILES[7]
end

local function getPostpartumDay(player)
    local s = getState(player)
    if not s then return 0 end
    if not s.postpartumStartWorldAgeHours then
        s.postpartumStartWorldAgeHours = s.birthWorldAgeHours or nowHours()
    end
    local day = math.floor(math.max(0, (nowHours() - (tonumber(s.postpartumStartWorldAgeHours) or nowHours())) / 24.0)) + 1
    if s.debugPostpartumDayOverride then
        day = tonumber(s.postpartumDay) or day
    end
    return clamp(day, 1, tonumber(WBF.SETTINGS.postpartumDaysTracked) or 42)
end

local function getPostpartumProfile(day)
    day = tonumber(day) or 1
    if day >= 42 then return WBF.POSTPARTUM_PROFILES[42] end
    if day >= 14 then return WBF.POSTPARTUM_PROFILES[14] end
    if day >= 7 then return WBF.POSTPARTUM_PROFILES[7] end
    return WBF.POSTPARTUM_PROFILES[1]
end

function WBF.giveAllDebugPregnancyItems(player)
    player = player or getFirstPlayer()
    if not player then return false end
    local list = {
        WBF.PRENATAL_VITAMINS_FULLTYPE,
        WBF.PREGNANCY_SNACK_FULLTYPE,
        WBF.ELECTROLYTE_DRINK_FULLTYPE,
        WBF.PREGNANCY_SUPPORT_PILLOW_FULLTYPE,
        "Base.WolfBondPregnancyTest",
        WBF.BIRTH_KIT_FULLTYPE,
        WBF.CLEAN_TOWELS_FULLTYPE,
        WBF.RECEIVING_BLANKET_FULLTYPE,
        WBF.POSTPARTUM_RECOVERY_PACK_FULLTYPE,
        WBF.NEWBORN_CARE_RECORD_FULLTYPE,
    }
    local added = 0
    for _, fullType in ipairs(list) do
        if addInventoryItem(player, fullType) then added = added + 1 end
    end
    log("Debug pregnancy supplies added target=" .. getPlayerName(player) .. " count=" .. tostring(added))
    log("Debug gave all pregnancy items target=" .. getPlayerName(player) .. " added=" .. tostring(added))
    return added > 0
end

function WBF.runBirthPrepCheck(player, reason)
    player = player or getFirstPlayer()
    if not player or not WBF.SETTINGS.birthPrepEnabled then return false end

    local ok, why = canUsePrenatalCare(player)
    if not ok then
        log("Prenatal care action blocked target=" .. getPlayerName(player) .. " reason=" .. tostring(why or "not useful"))
        return false
    end

    local s = getState(player)
    if not s or not s.pregnant then
        log("runBirthPrepCheck ignored: no active pregnancy target=" .. getPlayerName(player))
        return false
    end

    local month = clamp(tonumber(s.month) or currentMonthFromTime(s), 1, 9)
    local profile = getBirthPrepProfile(month)

    -- HF67D: the Birth Bag quest is the authoritative late-pregnancy prep scan.
    -- It searches both spouses and nested bags. Fall back to the original local
    -- carrier-only checks only if the late quest layer is unavailable.
    local questStatus = nil
    local quest = WolfBond and WolfBond.BirthBagQuest or nil
    if quest and type(quest.GetStatus) == "function" then
        local okQuest, q = pcall(function() return quest.GetStatus(player, true) end)
        if okQuest and type(q) == "table" then questStatus = q end
    end

    local hasKit = questStatus and questStatus.birthKit or (findBirthKitItem(player) ~= nil)
    local hasTowels = questStatus and questStatus.cleanTextiles or (findCleanTowelsItem(player) ~= nil)
    local hasBlanket = questStatus and questStatus.receivingBlanket or (findReceivingBlanketItem(player) ~= nil)
    local hasPostpartum = questStatus and questStatus.postpartumPack or (findPostpartumPackItem(player) ~= nil)
    local hasSheet = questStatus and questStatus.cleanSheet or false
    local hasWater = questStatus and questStatus.cleanWater or false

    s.birthPrepChecks = (tonumber(s.birthPrepChecks) or 0) + 1
    if questStatus then
        s.birthPrepReady = questStatus.deliveryReady == true
    else
        s.birthPrepReady = hasKit and hasTowels and hasBlanket and hasPostpartum
    end
    s.birthPrepLastHour = nowHours()
    s.birthPrepLastMonth = month
    s.birthPrepHasKit = hasKit
    s.birthPrepHasTowels = hasTowels
    s.birthPrepHasBlanket = hasBlanket
    s.birthPrepHasPostpartumPack = hasPostpartum
    s.birthPrepHasSheet = hasSheet
    s.birthPrepHasCleanWater = hasWater
    if questStatus then
        s.birthBagDeliveryReady = questStatus.deliveryReady == true
        s.birthBagNewbornReady = questStatus.newbornReady == true
        s.birthBagFullyReady = questStatus.fullyReady == true
        s.birthPrepHasDiapers = (questStatus.diapers or 0) >= 3
        s.birthPrepHasFeedingBackup = questStatus.feedingBackup == true
    end
    s.birthPrepLastReason = tostring(reason or "manual")
    s.prenatalCareScore = (tonumber(s.prenatalCareScore) or 0) + 1

    if WBF.SETTINGS.birthPrepEffects and profile.effects then
        setStatsDelta(player, profile.effects)
    end

    local missing = {}
    if not hasKit then table.insert(missing, "birth kit") end
    if questStatus and not hasSheet then table.insert(missing, "clean sheet") end
    if not hasTowels then table.insert(missing, "clean towels or rags") end
    if questStatus and not hasWater then table.insert(missing, "clean water") end
    if not hasBlanket then table.insert(missing, "receiving blanket") end
    if not hasPostpartum then table.insert(missing, "postpartum pack") end

    local playerLine = profile.selfLine
    if #missing > 0 then
        -- Exact missing items belong in the console/state record, not character speech.
        playerLine = playerLine .. " We are still missing a few things."
        log("Birth prep missing target=" .. getPlayerName(player) .. " items=" .. table.concat(missing, ", "))
    else
        playerLine = playerLine .. " Okay. The bag is ready."
    end

    WBF.emitPairedDialogue(player, getLikelySpouse(player), {
        category = "pregnancy_birth_prep",
        key = "birth_prep_month_" .. tostring(month),
        reason = tostring(reason or "birthPrep"),
        playerLine = playerLine,
        spouseLine = profile.spouseLine,
        medicalLine = profile.medicalLine,
        month = month,
        ready = s.birthPrepReady,
    })

    log("Birth prep target=" .. getPlayerName(player)
        .. " month=" .. tostring(month)
        .. " ready=" .. tostring(s.birthPrepReady)
        .. " kit=" .. tostring(hasKit)
        .. " towels=" .. tostring(hasTowels)
        .. " blanket=" .. tostring(hasBlanket)
        .. " postpartum=" .. tostring(hasPostpartum)
        .. " sheet=" .. tostring(hasSheet)
        .. " cleanWater=" .. tostring(hasWater)
        .. " quest=" .. tostring(questStatus ~= nil)
        .. " reason=" .. tostring(reason))
    return true
end

function WBF.maybeRunBirthPrepCheck(player, month, reason)
    if not WBF.SETTINGS.birthPrepEnabled or not WBF.SETTINGS.birthPrepAutoPrompts then return false end
    player = player or getFirstPlayer()
    if not player then return false end
    local s = getState(player)
    if not s or not s.pregnant then return false end
    month = tonumber(month) or currentMonthFromTime(s)
    if month < 7 then return false end
    local now = nowHours()
    local last = tonumber(s.birthPrepLastHour) or -999999
    if now - last < (tonumber(WBF.SETTINGS.birthPrepCheckGapHours) or 12) then return false end
    local chance = tonumber(WBF.SETTINGS.birthPrepAutoChancePercent) or 10
    local roll = ZombRand and ZombRand(100) or math.random(0, 99)
    if roll >= (chance + ((month - 7) * 5)) then return false end
    return WBF.runBirthPrepCheck(player, reason or "autoBirthPrep")
end

function WBF.printBirthPrepStatus(player)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s then return false end
    log("---- Birth Prep Status ----")
    log("target=" .. getPlayerName(player)
        .. " pregnant=" .. tostring(s.pregnant)
        .. " month=" .. tostring(s.month)
        .. " ready=" .. tostring(s.birthPrepReady)
        .. " checks=" .. tostring(s.birthPrepChecks))
    log("kit=" .. tostring(s.birthPrepHasKit)
        .. " towels=" .. tostring(s.birthPrepHasTowels)
        .. " blanket=" .. tostring(s.birthPrepHasBlanket)
        .. " postpartumPack=" .. tostring(s.birthPrepHasPostpartumPack)
        .. " lastHour=" .. tostring(s.birthPrepLastHour))
    log("---------------------------")
    return true
end

function WBF.startLabor(player, reason)
    player = player or getFirstPlayer()
    if not player or not WBF.SETTINGS.laborCareEnabled then return false end
    local female, femaleReason = isPregnancyCarrierFemale(player)
    if female ~= true then
        clearInvalidPregnancyFeatureState(player, "startLabor")
        log("startLabor blocked: female-only carrier target=" .. getPlayerName(player) .. " reason=" .. tostring(femaleReason))
        return false
    end
    local s = getState(player)
    if not s or not s.pregnant then
        log("startLabor ignored: no active pregnancy target=" .. getPlayerName(player))
        return false
    end

    s.month = 9
    local _hf56LaborReason = string.lower(tostring(reason or "manual"))
    s.debugMonthOverride = string.find(_hf56LaborReason, "debug", 1, true) ~= nil
        or string.find(_hf56LaborReason, "preview", 1, true) ~= nil
    s.laborPending = true
    s.laborStage = 1
    s.laborWorldAgeHours = nowHours()
    s.laborStartedReason = tostring(reason or "manual")
    s.lastLaborSupportHour = -999999
    s.lastAnnouncedMonth = 9

    local profile = WBF.LABOR_STAGES[1]
    WBF.emitPairedDialogue(player, getLikelySpouse(player), {
        category = "pregnancy_labor",
        key = "labor_stage_1",
        reason = tostring(reason or "startLabor"),
        playerLine = profile.selfLine,
        spouseLine = profile.spouseLine,
        medicalLine = profile.medicalLine,
        laborStage = 1,
    })

    log("Labor started target=" .. getPlayerName(player) .. " reason=" .. tostring(reason))
    return true
end

-- Keep the older public API name, but route it into the completed labor-stage system.
function WBF.triggerLaborPreview(player, reason)
    return WBF.startLabor(player, reason or "laborPreview")
end

function WBF.runLaborSupport(player, reason)
    player = player or getFirstPlayer()
    if not player or not WBF.SETTINGS.laborCareEnabled then return false end
    local female = isPregnancyCarrierFemale(player)
    if female ~= true then
        clearInvalidPregnancyFeatureState(player, "runLaborSupport")
        return false
    end
    local s = getState(player)
    if not s or not s.laborPending then
        log("runLaborSupport ignored: no active labor target=" .. getPlayerName(player))
        return false
    end

    local stage = clamp(tonumber(s.laborStage) or 1, 1, 3)
    local profile = WBF.LABOR_STAGES[stage] or WBF.LABOR_STAGES[1]

    s.laborSupportSessions = (tonumber(s.laborSupportSessions) or 0) + 1
    s.lastLaborSupportHour = nowHours()
    s.lastLaborSupportStage = stage
    s.lastLaborSupportReason = tostring(reason or "manual")
    s.birthPrepReadyAtLabor = tostring(s.birthPrepReady)

    if WBF.SETTINGS.laborCareEffects and profile.effects then
        setStatsDelta(player, profile.effects)
    end

    WBF.emitPairedDialogue(player, getLikelySpouse(player), {
        category = "pregnancy_labor",
        key = "labor_support_stage_" .. tostring(stage),
        reason = tostring(reason or "laborSupport"),
        playerLine = profile.selfLine,
        spouseLine = profile.spouseLine,
        medicalLine = profile.medicalLine,
        laborStage = stage,
    })

    log("Labor support target=" .. getPlayerName(player)
        .. " stage=" .. tostring(stage)
        .. " sessions=" .. tostring(s.laborSupportSessions)
        .. " reason=" .. tostring(reason))
    return true
end

function WBF.advanceLaborStage(player, reason)
    player = player or getFirstPlayer()
    if not player then return false end
    local female, femaleReason = isPregnancyCarrierFemale(player)
    if female ~= true then
        clearInvalidPregnancyFeatureState(player, "advanceLaborStage")
        log("advanceLaborStage blocked: female-only carrier target=" .. getPlayerName(player) .. " reason=" .. tostring(femaleReason))
        return false
    end
    local s = getState(player)
    if not s or not s.laborPending then
        return WBF.startLabor(player, reason or "advanceAutoStart")
    end

    local stage = clamp((tonumber(s.laborStage) or 1) + 1, 1, 3)
    if tonumber(s.laborStage) and tonumber(s.laborStage) >= 3 then
        return WBF.completeBirthPreview(player, reason or "advanceCompleteBirth")
    end

    s.laborStage = stage
    log("Advanced labor stage target=" .. getPlayerName(player) .. " stage=" .. tostring(stage) .. " reason=" .. tostring(reason))
    return WBF.runLaborSupport(player, reason or "advanceLaborStage")
end

function WBF.tryBabyCareHandoff(player, reason, force)
    player = player or getFirstPlayer()
    if not player or not WBF.SETTINGS.babyCareHandoffEnabled then return false end
    local female, femaleReason = isPregnancyCarrierFemale(player)
    if female ~= true then
        clearInvalidPregnancyFeatureState(player, "tryBabyCareHandoff")
        log("BabyCare birth handoff blocked: female-only carrier target=" .. getPlayerName(player) .. " reason=" .. tostring(femaleReason))
        return false
    end
    local s = getState(player)
    if not s then return false end

    s.babyCareHandoffReady = true
    s.babyCareHandoffLastReason = tostring(reason or "manual")
    s.babyCareHandoffLastHour = nowHours()

    if WBF.SETTINGS.babyCarePreventDuplicateNewborn ~= false and s.babyCareNewbornCreated == true and force ~= true then
        log("BabyCare handoff skipped duplicate target=" .. getPlayerName(player)
            .. " api=" .. tostring(s.babyCareHandoffApi)
            .. " newborn=" .. tostring(s.babyCareNewbornName)
            .. " fullType=" .. tostring(s.babyCareNewbornFullType)
            .. " reason=" .. tostring(reason))
        return true
    end

    -- Soft-load BabyCare API if the mod is active. This is intentionally protected so
    -- PregnancyFeatureBridge still works without BabyCare installed/enabled.
    if not rawget(_G, "WolfBondBabyCare") then
        pcall(require, "WolfBondBabyCare/WBB_API")
    end

    local babyCare = rawget(_G, "WolfBondBabyCare")
    if type(babyCare) ~= "table" then
        log("BabyCare handoff flag set, but WolfBondBabyCare global is missing. Safe fallback only.")
        return false
    end

    local partner = getLikelySpouse(player)
    local opts = {
        source = "WolfBondPregnancyFeatureBridge",
        reason = tostring(reason or "manual"),
        birthWorldAgeHours = s.birthWorldAgeHours or nowHours(),
        postpartum = s.postpartum == true,
        parentA = getPlayerName(player),
        parentB = partner and getPlayerName(partner) or nil,
        promptName = WBF.SETTINGS.babyCarePromptNaming ~= false,
        name = s.preferredBabyName or "Baby",
        nameConfirmed = false,
    }

    local apiName = nil
    local baby = nil
    local ok = false

    if type(babyCare.CreateNewborn) == "function" then
        apiName = "WolfBondBabyCare.CreateNewborn"
        ok, baby = pcall(function()
            return babyCare.CreateNewborn(player, partner, opts)
        end)
    elseif type(babyCare.OnBeingFemaleBirth) == "function" then
        apiName = "WolfBondBabyCare.OnBeingFemaleBirth"
        ok, baby = pcall(function()
            return babyCare.OnBeingFemaleBirth(player, partner, opts)
        end)
    else
        -- Legacy/future fallbacks. These are called without colon/self to avoid
        -- accidentally shifting arguments for dot-defined APIs.
        local legacy = {
            { name = "WolfBondBabyCare.onBirth", fn = "onBirth" },
            { name = "WolfBondBabyCare.handleBirth", fn = "handleBirth" },
            { name = "WolfBondBabyCare.createNewbornFor", fn = "createNewbornFor" },
            { name = "WolfBondBabyCare.spawnNewbornFor", fn = "spawnNewbornFor" },
        }

        for _, c in ipairs(legacy) do
            if type(babyCare[c.fn]) == "function" then
                apiName = c.name
                ok, baby = pcall(function()
                    return babyCare[c.fn](player, partner, opts)
                end)
                break
            end
        end
    end

    if not apiName then
        log("BabyCare handoff flag set, but no supported BabyCare API function was found.")
        return false
    end

    if not ok then
        local err = tostring(baby)
        s.babyCareHandoffCalled = false
        s.babyCareHandoffApi = apiName
        s.babyCareHandoffError = err
        log("BabyCare handoff failed api=" .. tostring(apiName) .. " err=" .. tostring(err))
        return false
    end

    if not baby then
        s.babyCareHandoffCalled = false
        s.babyCareHandoffApi = apiName
        s.babyCareHandoffError = "api_returned_nil"
        log("BabyCare handoff returned nil api=" .. tostring(apiName))
        return false
    end

    local fullType = nil
    if baby.getFullType then
        local okFt, ft = pcall(function() return baby:getFullType() end)
        if okFt then fullType = ft end
    end

    local babyName = "Baby"
    if baby.getName then
        local okName, nm = pcall(function() return baby:getName() end)
        if okName and nm and tostring(nm) ~= "" then babyName = tostring(nm) end
    elseif baby.getDisplayName then
        local okName, nm = pcall(function() return baby:getDisplayName() end)
        if okName and nm and tostring(nm) ~= "" then babyName = tostring(nm) end
    end

    local babyState = nil
    if type(babyCare.GetBabyState) == "function" then
        local okState, st = pcall(function() return babyCare.GetBabyState(baby) end)
        if okState then babyState = st end
    end
    if not babyState and baby.getModData then
        local okMd, md = pcall(function() return baby:getModData() end)
        if okMd and md then babyState = md.WolfBondBabyCare end
    end

    s.babyCareHandoffCalled = true
    s.babyCareHandoffApi = apiName
    s.babyCareHandoffError = nil
    s.babyCareNewbornCreated = true
    s.babyCareNewbornFullType = tostring(fullType or "unknown")
    s.babyCareNewbornName = babyName
    s.babyCareNewbornGender = babyState and babyState.gender or nil
    s.babyCareNewbornNeedsNaming = babyState and babyState.needsNaming == true or nil
    s.babyCareNewbornCreatedHour = nowHours()

    WBF.emitPairedDialogue(player, partner, {
        category = "pregnancy_birth",
        key = "babycare_handoff_created",
        reason = tostring(reason or "babyCareHandoff"),
        playerLine = "They're here... God. Keep them warm for me.",
        spouseLine = "I've got them. You stay right there and breathe.",
        medicalLine = "Newborn handoff complete: warmth, feeding interval, diapering, hygiene, and parent recovery monitoring are now active.",
    })

    log("BabyCare newborn created target=" .. getPlayerName(player)
        .. " api=" .. tostring(apiName)
        .. " fullType=" .. tostring(s.babyCareNewbornFullType)
        .. " name=" .. tostring(s.babyCareNewbornName)
        .. " gender=" .. tostring(s.babyCareNewbornGender)
        .. " needsNaming=" .. tostring(s.babyCareNewbornNeedsNaming)
        .. " reason=" .. tostring(reason))
    return true
end

function WBF.forceBabyCareHandoff(player, reason)
    return WBF.tryBabyCareHandoff(player, reason or "forceBabyCareHandoff", true)
end

function WBF.printBabyCareHandoffStatus(player)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s then return false end
    log("---- BabyCare Handoff Status ----")
    log("target=" .. getPlayerName(player)
        .. " ready=" .. tostring(s.babyCareHandoffReady)
        .. " called=" .. tostring(s.babyCareHandoffCalled)
        .. " api=" .. tostring(s.babyCareHandoffApi)
        .. " error=" .. tostring(s.babyCareHandoffError))
    log("newbornCreated=" .. tostring(s.babyCareNewbornCreated)
        .. " fullType=" .. tostring(s.babyCareNewbornFullType)
        .. " name=" .. tostring(s.babyCareNewbornName)
        .. " gender=" .. tostring(s.babyCareNewbornGender)
        .. " needsNaming=" .. tostring(s.babyCareNewbornNeedsNaming))
    log("---------------------------------")
    return true
end

-- Override v0.7 preview completion with a fuller postpartum endpoint.
function WBF.completeBirthPreview(player, reason)
    player = player or getFirstPlayer()
    local female, femaleReason = isPregnancyCarrierFemale(player)
    if female ~= true then
        clearInvalidPregnancyFeatureState(player, "completeBirthPreview")
        log("completeBirthPreview blocked: female-only carrier target=" .. getPlayerName(player) .. " reason=" .. tostring(femaleReason))
        return false
    end
    local s = getState(player)
    if not s then return false end

    if not s.pregnant and not s.laborPending then
        log("completeBirthPreview ignored: no pregnancy/labor target=" .. getPlayerName(player))
        return false
    end

    local hasKit = findBirthKitItem(player) ~= nil
    local hasTowels = findCleanTowelsItem(player) ~= nil
    local hasBlanket = findReceivingBlanketItem(player) ~= nil
    local hasPostpartum = findPostpartumPackItem(player) ~= nil

    -- HF56: a completed labor stage hands birth to exactly one owner.  The FamilyBirthActuator
    -- already wraps PregnancyCore/BabyCare with duplicate guards, so use it when available.
    local birthActuatorSucceeded = false
    local birthActuatorResult = nil
    local birthActuator = WolfBond and WolfBond.FamilyBirthActuator or nil
    if birthActuator and type(birthActuator.PerformBirth) == "function" then
        local okCall, okBirth, result = pcall(function()
            return birthActuator.PerformBirth(player, getLikelySpouse(player),
                "pregnancy_feature_labor_complete", { source="pregnancy_feature_labor_complete" })
        end)
        birthActuatorSucceeded = okCall and okBirth == true
        birthActuatorResult = result
        if not birthActuatorSucceeded then
            log("FamilyBirthActuator completion failed target=" .. getPlayerName(player)
                .. " result=" .. tostring(result) .. " pcall=" .. tostring(okCall))
        end
    end

    s.pregnant = false
    s.laborPending = false
    s.laborStage = 0
    s.debugMonthOverride = false
    s.birthCompleted = true
    s.birthWorldAgeHours = nowHours()
    s.postpartum = true
    s.postpartumStartWorldAgeHours = nowHours()
    s.postpartumDay = 1
    s.birthReason = tostring(reason or "manualPreview")
    s.birthSuppliesHadKit = hasKit
    s.birthSuppliesHadTowels = hasTowels
    s.birthSuppliesHadBlanket = hasBlanket
    s.birthSuppliesHadPostpartumPack = hasPostpartum
    s.babyCareHandoffReady = not birthActuatorSucceeded
    if birthActuatorSucceeded then
        s.babyCareHandoffCalled = true
        s.babyCareHandoffApi = "WolfBond.FamilyBirthActuator.PerformBirth"
        s.babyCareHandoffError = nil
        s.birthActuatorResult = tostring(birthActuatorResult or "completed")
    end
    s.newbornCareRecordCreated = addInventoryItem(player, WBF.NEWBORN_CARE_RECORD_FULLTYPE) ~= nil

    setStatsDelta(player, { fatigue = 0.03, thirst = 0.01, hunger = 0.006, stress = -0.006, unhappiness = -0.004 })

    WBF.emitPairedDialogue(player, getLikelySpouse(player), {
        category = "pregnancy_birth",
        key = "birth_complete",
        reason = tostring(reason or "completeBirth"),
        playerLine = "They're here... I need a minute. Just stay close.",
        spouseLine = "Hey. Look at me. I've got you both. You rest.",
        medicalLine = "Immediate postpartum watch: warmth, hydration, bleeding trend, dizziness, fever, pain, and newborn warmth.",
    })

    log("Birth completed target=" .. getPlayerName(player)
        .. " reason=" .. tostring(reason or "manualPreview")
        .. " kit=" .. tostring(hasKit)
        .. " towels=" .. tostring(hasTowels)
        .. " blanket=" .. tostring(hasBlanket)
        .. " postpartumPack=" .. tostring(hasPostpartum)
        .. " newbornRecord=" .. tostring(s.newbornCareRecordCreated))

    if WBF.SETTINGS.babyCareAutoCall and not birthActuatorSucceeded then
        -- Compatibility fallback only when the authoritative actuator is unavailable/failed.
        s.babyCareAutoCallAttempted = true
        WBF.tryBabyCareHandoff(player, reason or "birthCompleteFallback")
    end

    return true
end

function WBF.runPostpartumCare(player, reason)
    player = player or getFirstPlayer()
    if not player or not WBF.SETTINGS.postpartumCareEnabled then return false end
    local female, femaleReason = isPregnancyCarrierFemale(player)
    if female ~= true then
        clearInvalidPregnancyFeatureState(player, "runPostpartumCare")
        log("runPostpartumCare blocked: female-only carrier target=" .. getPlayerName(player) .. " reason=" .. tostring(femaleReason))
        return false
    end
    local s = getState(player)
    if not s or not s.postpartum then
        log("runPostpartumCare ignored: no postpartum state target=" .. getPlayerName(player))
        return false
    end

    local day = getPostpartumDay(player)
    local profile = getPostpartumProfile(day)
    local hasPack = findPostpartumPackItem(player) ~= nil

    s.postpartumDay = day
    s.postpartumCareSessions = (tonumber(s.postpartumCareSessions) or 0) + 1
    s.lastPostpartumCareHour = nowHours()
    s.lastPostpartumCareDay = day
    s.lastPostpartumCareLabel = profile.label
    s.lastPostpartumCareHadPack = hasPack
    s.lastPostpartumCareReason = tostring(reason or "manual")

    if WBF.SETTINGS.postpartumCareEffects and profile.effects then
        setStatsDelta(player, profile.effects)
    end

    local line = profile.selfLine
    if hasPack then
        line = line .. " I'm glad we kept those recovery supplies."
    end

    WBF.emitPairedDialogue(player, getLikelySpouse(player), {
        category = "pregnancy_postpartum",
        key = "postpartum_day_" .. tostring(day),
        reason = tostring(reason or "postpartumCare"),
        playerLine = line,
        spouseLine = profile.spouseLine,
        medicalLine = profile.medicalLine,
        postpartumDay = day,
    })

    log("Postpartum care target=" .. getPlayerName(player)
        .. " day=" .. tostring(day)
        .. " label=" .. tostring(profile.label)
        .. " hadPack=" .. tostring(hasPack)
        .. " sessions=" .. tostring(s.postpartumCareSessions)
        .. " reason=" .. tostring(reason))
    return true
end

function WBF.maybeRunPostpartumCare(player, reason)
    if not WBF.SETTINGS.postpartumCareEnabled or not WBF.SETTINGS.postpartumAutoPrompts then return false end
    player = player or getFirstPlayer()
    if not player then return false end
    local s = getState(player)
    if not s or not s.postpartum then return false end
    local now = nowHours()
    local last = tonumber(s.lastPostpartumCareHour) or -999999
    if now - last < (tonumber(WBF.SETTINGS.postpartumCareGapHours) or 8) then return false end
    local roll = ZombRand and ZombRand(100) or math.random(0, 99)
    local day = getPostpartumDay(player)
    local chance = day <= 7 and 25 or 10
    if roll >= chance then return false end
    return WBF.runPostpartumCare(player, reason or "autoPostpartumCare")
end

function WBF.advancePostpartumDay(player, days, reason)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s then return false end
    if not s.postpartum then
        s.postpartum = true
        s.postpartumStartWorldAgeHours = nowHours()
    end
    days = tonumber(days) or 1
    s.debugPostpartumDayOverride = true
    s.postpartumDay = clamp((tonumber(s.postpartumDay) or getPostpartumDay(player)) + days, 1, tonumber(WBF.SETTINGS.postpartumDaysTracked) or 42)
    log("Advanced postpartum day target=" .. getPlayerName(player) .. " day=" .. tostring(s.postpartumDay) .. " reason=" .. tostring(reason))
    return WBF.runPostpartumCare(player, reason or "advancePostpartumDay")
end

function WBF.printPostpartumStatus(player)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s then return false end
    log("---- Postpartum Status ----")
    log("target=" .. getPlayerName(player)
        .. " postpartum=" .. tostring(s.postpartum)
        .. " day=" .. tostring(s.postpartumDay or getPostpartumDay(player))
        .. " birthCompleted=" .. tostring(s.birthCompleted)
        .. " careSessions=" .. tostring(s.postpartumCareSessions))
    log("lastCareHour=" .. tostring(s.lastPostpartumCareHour)
        .. " label=" .. tostring(s.lastPostpartumCareLabel)
        .. " hadPack=" .. tostring(s.lastPostpartumCareHadPack)
        .. " babyCareReady=" .. tostring(s.babyCareHandoffReady)
        .. " babyCareCalled=" .. tostring(s.babyCareHandoffCalled))
    log("---------------------------")
    return true
end

function WBF.exportMoodleSnapshot(player, reason)
    player = player or getFirstPlayer()
    if not player or not WBF.SETTINGS.moodleSnapshotEnabled then return false end
    local s = getState(player)
    if not s then return false end

    local month = tonumber(s.month) or currentMonthFromTime(s)
    local snapshot = {
        version = WBF.VERSION,
        reason = tostring(reason or "manual"),
        pregnant = s.pregnant == true,
        month = month,
        laborPending = s.laborPending == true,
        laborStage = tonumber(s.laborStage) or 0,
        postpartum = s.postpartum == true,
        postpartumDay = s.postpartumDay or 0,
        prenatalCareScore = tonumber(s.prenatalCareScore) or 0,
        craving = s.currentCravingKey,
        symptom = s.lastSymptomKey,
        restCare = s.lastRestCareLabel,
        birthPrepReady = s.birthPrepReady == true,
        recommendedMoodles = {},
    }

    if s.pregnant then
        table.insert(snapshot.recommendedMoodles, "Pregnant_Month_" .. tostring(month))
        if month <= 3 then table.insert(snapshot.recommendedMoodles, "NauseaRisk") end
        if month >= 5 then table.insert(snapshot.recommendedMoodles, "FatigueRisk") end
        if month >= 7 then table.insert(snapshot.recommendedMoodles, "StrainRisk") end
        if s.laborPending then table.insert(snapshot.recommendedMoodles, "LaborReady") end
    elseif s.postpartum then
        table.insert(snapshot.recommendedMoodles, "PostpartumRecovery")
    end

    s.moodleSnapshot = snapshot
    log("Moodle snapshot target=" .. getPlayerName(player)
        .. " pregnant=" .. tostring(snapshot.pregnant)
        .. " month=" .. tostring(snapshot.month)
        .. " labor=" .. tostring(snapshot.laborPending)
        .. " postpartum=" .. tostring(snapshot.postpartum)
        .. " recommended=" .. table.concat(snapshot.recommendedMoodles, ","))
    return true
end

function WBF.printFullStatus(player, reason)
    player = player or getFirstPlayer()
    if not player then return false end
    WBF.printStatus(player, reason or "fullStatus")
    WBF.printPrenatalCareStatus(player)
    WBF.printCravingStatus(player)
    WBF.printRestCareStatus(player)
    WBF.printBirthPrepStatus(player)
    WBF.printPostpartumStatus(player)
    if WBF.printBabyCareHandoffStatus then WBF.printBabyCareHandoffStatus(player) end
    WBF.exportMoodleSnapshot(player, reason or "fullStatus")
    return true
end

function WBF.runFullModuleSmokeTest(player)
    player = player or getFirstPlayer()
    if not player then return false end
    log("---- Full Pregnancy Module Readiness Check START ----")
    WBF.giveAllDebugPregnancyItems(player)
    WBF.startPregnancy(player, "smokeTest")
    WBF.setMonth(player, 5, "smokeTest")
    WBF.forceSupportDialogue(player)
    WBF.triggerSymptom(player, "fatigue", "smokeTest")
    WBF.takePrenatalVitamin(player, nil, "smokeTest")
    WBF.runPrenatalCareCheck(player, "smokeTest")
    WBF.triggerCraving(player, "comfort", "smokeTest")
    WBF.satisfyCurrentCraving(player, nil, "smokeTest")
    WBF.runHydrationCare(player, nil, "smokeTest")
    WBF.runRestCare(player, nil, "smokeTest")
    WBF.setMonth(player, 9, "smokeTest")
    WBF.runBirthPrepCheck(player, "smokeTest")
    WBF.startLabor(player, "smokeTest")
    WBF.runLaborSupport(player, "smokeTest")
    WBF.exportMoodleSnapshot(player, "smokeTest")
    WBF.printFullStatus(player, "smokeTest")
    log("---- Full Pregnancy Module Readiness Check END ----")
    return true
end

function WBF.resetPregnancyFeatureData(player, reason)
    player = player or getFirstPlayer()
    local s = getState(player)
    if not s then return false end
    local keys = {}
    for k, _ in pairs(s) do
        table.insert(keys, k)
    end
    for _, k in ipairs(keys) do
        s[k] = nil
    end
    s.version = WBF.VERSION
    s.resetReason = tostring(reason or "manual")
    s.resetWorldAgeHours = nowHours()
    log("Pregnancy feature data reset target=" .. getPlayerName(player))
    log("Reset pregnancy feature data target=" .. getPlayerName(player) .. " reason=" .. tostring(reason))
    return true
end

local WBF_UPDATE_PLAYER_V07 = WBF.updatePlayer
function WBF.updatePlayer(player, reason)
    local result = false
    if WBF_UPDATE_PLAYER_V07 then
        result = WBF_UPDATE_PLAYER_V07(player, reason)
    end

    local s = getState(player)
    if not s then return result end

    if s.pregnant then
        local month = tonumber(s.month) or currentMonthFromTime(s)
        if WBF.maybeRunBirthPrepCheck then
            WBF.maybeRunBirthPrepCheck(player, month, reason or "update")
        end
        if s.laborPending and WBF.SETTINGS.laborAutoSupportPrompts then
            local now = nowHours()
            local last = tonumber(s.lastLaborSupportHour) or -999999
            if now - last >= (tonumber(WBF.SETTINGS.laborSupportGapHours) or 2) then
                local roll = ZombRand and ZombRand(100) or math.random(0, 99)
                if roll < 25 then
                    WBF.runLaborSupport(player, reason or "autoLaborSupport")
                end
            end
        end
    elseif s.postpartum then
        WBF.maybeRunPostpartumCare(player, reason or "update")
    end

    return result
end


local function addSubMenu(context, title)
    local opt = context:addOption(title, nil, nil)
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(opt, sub)
    return sub
end

local function addPlayerTargetMenu(root, label, player)
    local sub = addSubMenu(root, label .. " (" .. getPlayerName(player) .. ")")

    local debugMenu = addSubMenu(sub, "Developer Console")
    debugMenu:addOption("Print FULL Pregnancy Status", player, function(p) WBF.printFullStatus(p, "debugConsole") end)
    debugMenu:addOption("One-Click Full Module Readiness Check", player, function(p) WBF.runFullModuleSmokeTest(p) end)
    debugMenu:addOption("Give ALL Pregnancy Items", player, function(p) WBF.giveAllDebugPregnancyItems(p) end)
    debugMenu:addOption("Export Moodle Snapshot", player, function(p) WBF.exportMoodleSnapshot(p, "debugConsole") end)
    debugMenu:addOption("Try BabyCare Handoff Probe", player, function(p) WBF.tryBabyCareHandoff(p, "debugConsole") end)
    debugMenu:addOption("Force BabyCare Newborn Creation", player, function(p) WBF.forceBabyCareHandoff(p, "debugConsoleForce") end)
    debugMenu:addOption("Print BabyCare Handoff Status", player, function(p) WBF.printBabyCareHandoffStatus(p) end)
    debugMenu:addOption("Reset Pregnancy Feature Data", player, function(p) WBF.resetPregnancyFeatureData(p, "debugConsole") end)

    sub:addOption("Print Pregnancy Status", player, function(p) WBF.printStatus(p, "context") end)
    sub:addOption("Start Pregnancy", player, function(p) WBF.startPregnancy(p, "context") end)
    sub:addOption("Advance +1 Month", player, function(p) WBF.advanceMonth(p, "context") end)

    local monthMenu = addSubMenu(sub, "Set Month")
    for m = 1, 9 do
        monthMenu:addOption("Month " .. tostring(m), player, function(p, month) WBF.setMonth(p, month, "context") end, m)
    end

    sub:addOption("Clear Debug Month Override", player, function(p) WBF.clearDebugMonthOverride(p) end)
    sub:addOption("Print Current Education Text", player, function(p) WBF.printCurrentEducation(p) end)
    sub:addOption("Force Spouse Support Line", player, function(p) WBF.forceSupportDialogue(p) end)
    sub:addOption("Force Mild Monthly Effects", player, function(p) WBF.forceMildEffects(p) end)

    local testReactionMenu = addSubMenu(sub, "Pregnancy Test Reactions")
    testReactionMenu:addOption("Print Last Test Result", player, function(p) WBF.printLastPregnancyTest(p) end)
    testReactionMenu:addOption("Force Positive Reaction", player, function(p) WBF.forcePregnancyTestReaction(p, "positive") end)
    testReactionMenu:addOption("Force Negative Reaction", player, function(p) WBF.forcePregnancyTestReaction(p, "negative") end)
    testReactionMenu:addOption("Force Inconclusive Reaction", player, function(p) WBF.forcePregnancyTestReaction(p, "inconclusive") end)

    local symptomMenu = addSubMenu(sub, "Pregnancy Symptoms / Care Prompts")
    symptomMenu:addOption("Random Symptom / Care Prompt", player, function(p) WBF.triggerSymptom(p, nil, "debugRandom") end)
    symptomMenu:addOption("Nausea / Smell Sensitivity", player, function(p) WBF.triggerSymptom(p, "nausea", "debug") end)
    symptomMenu:addOption("Craving / Food Focus", player, function(p) WBF.triggerSymptom(p, "craving", "debug") end)
    symptomMenu:addOption("Fatigue", player, function(p) WBF.triggerSymptom(p, "fatigue", "debug") end)
    symptomMenu:addOption("Back / Abdomen Strain", player, function(p) WBF.triggerSymptom(p, "back_strain", "debug") end)
    symptomMenu:addOption("Baby Movement", player, function(p) WBF.triggerSymptom(p, "movement", "debug") end)
    symptomMenu:addOption("Sleep Trouble", player, function(p) WBF.triggerSymptom(p, "sleep_trouble", "debug") end)
    symptomMenu:addOption("Labor Watch", player, function(p) WBF.triggerSymptom(p, "labor_watch", "debug") end)
    symptomMenu:addOption("Print Last Symptom", player, function(p) WBF.printLastSymptom(p) end)

    local prenatalMenu = addSubMenu(sub, "Prenatal Care Routine")
    prenatalMenu:addOption("Take Prenatal Vitamin", player, function(p) WBF.takePrenatalVitamin(p, nil, "context") end)
    prenatalMenu:addOption("Run Daily Care Check", player, function(p) WBF.runPrenatalCareCheck(p, "context") end)
    prenatalMenu:addOption("Print Prenatal Care Status", player, function(p) WBF.printPrenatalCareStatus(p) end)
    prenatalMenu:addOption("Debug: Give Prenatal Vitamins", player, function(p) WBF.giveDebugPrenatalVitamins(p) end)

    local cravingMenu = addSubMenu(sub, "Cravings / Hydration Care")
    cravingMenu:addOption("Trigger Random Craving", player, function(p) WBF.triggerCraving(p, nil, "debugRandom") end)
    cravingMenu:addOption("Trigger Salty/Bland Craving", player, function(p) WBF.triggerCraving(p, "salty", "debug") end)
    cravingMenu:addOption("Trigger Sweet Craving", player, function(p) WBF.triggerCraving(p, "sweet", "debug") end)
    cravingMenu:addOption("Trigger Fruit/Fresh Craving", player, function(p) WBF.triggerCraving(p, "fruit", "debug") end)
    cravingMenu:addOption("Trigger Protein/Filling Craving", player, function(p) WBF.triggerCraving(p, "protein", "debug") end)
    cravingMenu:addOption("Trigger Comfort Food Craving", player, function(p) WBF.triggerCraving(p, "comfort", "debug") end)
    cravingMenu:addOption("Satisfy Current Craving From Inventory", player, function(p) WBF.satisfyCurrentCraving(p, nil, "context") end)
    cravingMenu:addOption("Run Hydration Care", player, function(p) WBF.runHydrationCare(p, nil, "context") end)
    cravingMenu:addOption("Print Craving / Hydration Status", player, function(p) WBF.printCravingStatus(p) end)
    cravingMenu:addOption("Debug: Give Pregnancy Snack Pack", player, function(p) WBF.giveDebugPregnancySnackPack(p) end)
    cravingMenu:addOption("Debug: Give Electrolyte Drink", player, function(p) WBF.giveDebugElectrolyteDrink(p) end)

    local restMenu = addSubMenu(sub, "Rest / Strain Care")
    restMenu:addOption("Run Rest / Strain Care", player, function(p) WBF.runRestCare(p, nil, "context") end)
    restMenu:addOption("Print Rest / Strain Care Status", player, function(p) WBF.printRestCareStatus(p) end)
    restMenu:addOption("Debug: Give Pregnancy Support Pillow", player, function(p) WBF.giveDebugSupportPillow(p) end)

    local birthMenu = addSubMenu(sub, "Birth Prep / Labor / Postpartum")
    birthMenu:addOption("Run Birth Prep Check", player, function(p) WBF.runBirthPrepCheck(p, "context") end)
    birthMenu:addOption("Print Birth Prep Status", player, function(p) WBF.printBirthPrepStatus(p) end)
    birthMenu:addOption("Start Labor", player, function(p) WBF.startLabor(p, "context") end)
    birthMenu:addOption("Run Labor Support", player, function(p) WBF.runLaborSupport(p, "context") end)
    birthMenu:addOption("Advance Labor Stage", player, function(p) WBF.advanceLaborStage(p, "context") end)
    birthMenu:addOption("Complete Birth + Start Postpartum", player, function(p) WBF.completeBirthPreview(p, "context") end)
    birthMenu:addOption("Run Postpartum Care", player, function(p) WBF.runPostpartumCare(p, "context") end)
    birthMenu:addOption("Advance Postpartum +1 Day", player, function(p) WBF.advancePostpartumDay(p, 1, "context") end)
    birthMenu:addOption("Print Postpartum Status", player, function(p) WBF.printPostpartumStatus(p) end)
    birthMenu:addOption("Try BabyCare Handoff Probe", player, function(p) WBF.tryBabyCareHandoff(p, "context") end)
    birthMenu:addOption("Force BabyCare Newborn Creation", player, function(p) WBF.forceBabyCareHandoff(p, "contextForce") end)
    birthMenu:addOption("Print BabyCare Handoff Status", player, function(p) WBF.printBabyCareHandoffStatus(p) end)
    birthMenu:addOption("Debug: Give All Birth/Postpartum Supplies", player, function(p) WBF.giveAllDebugPregnancyItems(p) end)

    sub:addOption("Print Chatterbox Adapter Status", nil, function() WBF.printChatterboxStatus() end)

    sub:addOption("Trigger Labor Preview", player, function(p) WBF.triggerLaborPreview(p, "context") end)
    sub:addOption("Complete Birth Preview", player, function(p) WBF.completeBirthPreview(p, "context") end)
    sub:addOption("End/Clear Pregnancy", player, function(p) WBF.endPregnancy(p, "context") end)
end

function WBF.onFillWorldObjectContextMenu(playerIndex, context, worldobjects, test)
    if test or not WBF.SETTINGS.debugMenuVisible then return end

    local root = addSubMenu(context, "WolfBond Pregnancy Features v1.1")
    local active = nil
    if getSpecificPlayer then
        active = safeCall("contextPlayer", function() return getSpecificPlayer(playerIndex or 0) end)
    end
    active = active or getFirstPlayer()

    if active then
        addPlayerTargetMenu(root, "Active Player", active)
    end

    local toiletObject = findToiletInWorldObjects(worldobjects)
    if WBF.SETTINGS.pregnancyTestEnabled and active and toiletObject then
        local testItem = findPregnancyTestItem(active)
        if testItem then
            root:addOption("Use Pregnancy Test at Toilet", active, function(p, toilet)
                WBF.queuePregnancyTestAtToilet(p, toilet)
            end, toiletObject)
        end
    end

    local players = getSpecificPlayers()
    for _, p in ipairs(players) do
        if p and p ~= active then
            addPlayerTargetMenu(root, "Other Player", p)
        end
    end

    if WBF.SETTINGS.pregnancyTestInventoryDebugFallback and active then
        root:addOption("Debug: Give Pregnancy Test", active, function(p) WBF.giveDebugPregnancyTest(p) end)
    end

    root:addOption("Update All Pregnancy States", nil, function() WBF.updateAll("contextUpdateAll") end)
    root:addOption("Print All Candidate Players", nil, function()
        local ps = getSpecificPlayers()
        log("Candidate players count=" .. tostring(#ps))
        for i, p in ipairs(ps) do
            local s = getState(p)
            log("candidate " .. tostring(i) .. " name=" .. getPlayerName(p) .. " pregnant=" .. tostring(s and s.pregnant) .. " month=" .. tostring(s and s.month))
        end
    end)
end

function WBF.onEveryTenMinutes()
    if not WBF.SETTINGS.autoProgressionEnabled then return end
    WBF.updateAll("EveryTenMinutes")
end

function WBF.onGameStart()
    log("Loaded v" .. tostring(WBF.VERSION) .. " gameplay-first. World debug context hidden by p5h; use TDDUP Dev Tools or WolfBond Debug / Archive fallback")
end

local function hookEvent(name, fn)
    if Events and Events[name] and Events[name].Add then
        Events[name].Add(fn)
        return true
    end
    log("Event missing: " .. tostring(name))
    return false
end

hookEvent("OnGameStart", WBF.onGameStart)
hookEvent("OnFillWorldObjectContextMenu", WBF.onFillWorldObjectContextMenu)

-- B42/PZ commonly exposes EveryTenMinutes. If absent, this module still works through debug/manual calls.
hookEvent("EveryTenMinutes", WBF.onEveryTenMinutes)

log("module loaded v" .. tostring(WBF.VERSION))
