require "WolfBond/WolfBond_DialogueExtension"
-- TDDUP HF24 Mood Arc integrated client runtime
-- HF24 mechanical consolidation: original auto-load chunks are wrapped independently
-- so top-level locals/returns remain isolated while execution order is preserved.
-- Do not split this file back into Z/ZZZ hotfix filenames.

-- ===== BEGIN ABSORBED SOURCE 001: TDDUP_MoodArc_Client.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- TDDUP Mood Arc client loader
        pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_Core")
        pcall(require, "WolfBondRelationship/WBR_State")
        pcall(require, "WolfBondRelationship/WBR_Scorer")
        pcall(require, "WolfBondRelationship/WBR_PassiveUpdater")
        pcall(require, "WolfBondHygieneCore/WBHygieneCore")
        pcall(require, "WolfBondWellnessCore/WBWellnessCore")
        
        TDDUP = TDDUP or {}
        TDDUP.MoodArc = TDDUP.MoodArc or {}
        local M = TDDUP.MoodArc
        
        local tick = 0
        
        local function onGameStart()
            if M and M.UpdateActivePair then
                pcall(function() M.UpdateActivePair("game_start") end)
            end
        end
        
        local function onEveryTenMinutes()
            if M and M.UpdateActivePair then
                pcall(function() M.UpdateActivePair("every_ten_minutes") end)
            end
        end
        
        if Events and Events.OnGameStart and not M.__gameStartRegistered then
            Events.OnGameStart.Add(onGameStart)
            M.__gameStartRegistered = true
        end
        
        if Events and Events.EveryTenMinutes and not M.__everyTenRegistered then
            Events.EveryTenMinutes.Add(onEveryTenMinutes)
            M.__everyTenRegistered = true
        end
        
        print("[TDDUPMoodArc] client loaded; console: TDDUP_MoodArc_Status(), TDDUP_MoodArc_DebugAdd(axis, amount, reason)")
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 001: TDDUP_MoodArc_Client.lua =====

-- ===== BEGIN ABSORBED SOURCE 002: TDDUP_MoodArc_DialogueTiers.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- TDDUP Mood Arc - tier-aware dialogue scene registry
        -- Uses WolfBond.PairedDialogue only; no direct actor:Say() and no custom floating text ownership.
        
        pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_Core")
        pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_StageHelpers")
        pcall(require, "WolfBond/WolfBond_PairedDialogue")
        pcall(require, "WolfBond/WolfBond_AddressBook")
        
        TDDUP = TDDUP or {}
        TDDUP.MoodArc = TDDUP.MoodArc or {}
        TDDUP.MoodArc.DialogueTiers = TDDUP.MoodArc.DialogueTiers or {}
        
        local M = TDDUP.MoodArc
        local D = M.DialogueTiers
        D.VERSION = "0.2-tier-dialogue-surface-safe"
        D.registered = false
        
        local function line(speaker, id, text, pause)
            return { speaker = speaker, lineId = id, idea = id, text = text, pauseAfter = pause or 60 }
        end
        
        local START_LINES = {
            stranger = {
                line("spouseA", "start_stranger_01", "You heard the same signal?", 55),
                line("spouseB", "start_stranger_02", "I heard a person who sounded alive. That is enough for now.", 65),
                line("spouseA", "start_stranger_03", "We watch each other until we know better.", 60),
                line("spouseB", "start_stranger_04", "Fair. I can work with honest caution.", 70),
            },
            acquaintance = {
                line("spouseA", "start_acquaintance_01", "I know your face. I did not expect to see it out here.", 65),
                line("spouseB", "start_acquaintance_02", "Same. The world got small fast.", 60),
                line("spouseA", "start_acquaintance_03", "Then let us not waste the chance.", 60),
                line("spouseB", "start_acquaintance_04", "Agreed. We move careful.", 65),
            },
            friend = {
                line("spouseA", "start_friend_01", "I was hoping you made it.", 60),
                line("spouseB", "start_friend_02", "I kept thinking the same thing. Find a familiar face. Keep moving.", 70),
                line("spouseA", "start_friend_03", "You found one.", 55),
                line("spouseB", "start_friend_04", "Then we keep each other alive.", 65),
            },
            close_friend = {
                line("spouseA", "start_close_friend_01", "You came back.", 60),
                line("spouseB", "start_close_friend_02", "Of course I did. You are not doing this alone.", 70),
                line("spouseA", "start_close_friend_03", "I needed to hear that.", 60),
                line("spouseB", "start_close_friend_04", "Then hear it twice. I am staying.", 70),
            },
            romantic_interest = {
                line("spouseA", "start_romantic_interest_01", "I was not sure you would want me here.", 70),
                line("spouseB", "start_romantic_interest_02", "I did. I just did not know how to say it before everything fell apart.", 80),
                line("spouseA", "start_romantic_interest_03", "Then say less. Stay close.", 65),
                line("spouseB", "start_romantic_interest_04", "Close I can do.", 70),
            },
            lover = {
                line("spouseA", "start_lover_01", "I thought I lost you.", 60),
                line("spouseB", "start_lover_02", "I am here, {partner}. Breathe.", 70),
                line("spouseA", "start_lover_03", "Do not disappear on me again.", 65),
                line("spouseB", "start_lover_04", "Not while I can still find my way back to you.", 80),
            },
            spouse = {
                line("spouseA", "start_spouse_01", "{partner}, they are everywhere now.", 55),
                line("spouseB", "start_spouse_02", "Then we stop pretending this is temporary.", 65),
                line("spouseA", "start_spouse_03", "Together?", 55),
                line("spouseB", "start_spouse_04", "Till death do us part, {partner_vow}.", 75),
            },
        }
        
        local RADIO_LINES = {
            stranger = {
                line("spouseA", "radio_stranger_01", "This is an open channel. Identify yourself.", 60),
                line("spouseB", "radio_stranger_02", "Someone alive. Someone who does not want to be alone out here.", 75),
                line("spouseA", "radio_stranger_03", "That does not make us friends.", 55),
                line("spouseB", "radio_stranger_04", "No. It makes us two people with a better chance together.", 75),
            },
            acquaintance = {
                line("spouseA", "radio_acquaintance_01", "I recognize that voice.", 60),
                line("spouseB", "radio_acquaintance_02", "I was hoping you would. I am close.", 65),
                line("spouseA", "radio_acquaintance_03", "Come in slow. No surprises.", 60),
                line("spouseB", "radio_acquaintance_04", "No surprises. Just me.", 65),
            },
            friend = {
                line("spouseA", "radio_friend_01", "Say that again.", 55),
                line("spouseB", "radio_friend_02", "It is me. I found your frequency.", 70),
                line("spouseA", "radio_friend_03", "I thought you were gone.", 65),
                line("spouseB", "radio_friend_04", "Not gone. Just late.", 65),
            },
            close_friend = {
                line("spouseA", "radio_close_friend_01", "Where are you?", 50),
                line("spouseB", "radio_close_friend_02", "Close enough to hear you panic over the static.", 70),
                line("spouseA", "radio_close_friend_03", "I am not panicking.", 55),
                line("spouseB", "radio_close_friend_04", "Good. Save it until I get there.", 70),
            },
            romantic_interest = {
                line("spouseA", "radio_romantic_interest_01", "I kept your channel open.", 65),
                line("spouseB", "radio_romantic_interest_02", "I kept hoping you would.", 75),
                line("spouseA", "radio_romantic_interest_03", "Get here safe.", 60),
                line("spouseB", "radio_romantic_interest_04", "That sounds almost like you care.", 70),
            },
            lover = {
                line("spouseA", "radio_lover_01", "{partner}?", 55),
                line("spouseB", "radio_lover_02", "I hear you. I am coming to you.", 75),
                line("spouseA", "radio_lover_03", "I need to see you breathe.", 65),
                line("spouseB", "radio_lover_04", "You will. Keep the light on.", 75),
            },
            spouse = {
                line("spouseA", "radio_spouse_01", "{partner}?", 55),
                line("spouseB", "radio_spouse_02", "I heard you. I have been looking all over for you.", 75),
                line("spouseA", "radio_spouse_03", "Then stay close when you get here.", 65),
                line("spouseB", "radio_spouse_04", "Till the end, {partner_vow}.", 70),
            },
        }
        
        local ARRIVAL = {
            stranger={"Hello. I'm glad we could meet.","Me too. Let's get acquainted."},
            acquaintance={"Good to see you in person.","You too. Let's stick together for now."},
            friend={"There you are. Good to see you.","Good to see you too, my friend."},
            close_friend={"There you are. I missed you.","I'm here now. Let's go together."},
            romantic_interest={"I'm glad you came.","I wouldn't have missed seeing you."},
            lover={"It's good to see you, {partner}.","I'm glad I'm here with you."},
            spouse={"There you are, {partner}.","I'm here now. Together, as always."},
        }
        -- Acknowledgment has already happened before the editor. These are the
        -- remaining rendezvous lines; they work in functioning towns and after collapse.
        local REMOTE_MEETING = {
            stranger={"I'd like to meet somewhere we can talk.","All right. I'm nearby.","I'll be here. Come over when you can.","On my way. See you in a moment."},
            acquaintance={"I thought I recognized your voice.","It's me. I'm not far from you.","Let's catch up in person.","Sure. I'll come over."},
            friend={"It's good to hear from you again.","Good to hear you too. Can we meet?","Yes. I'll wait for you.","I'll be there shortly."},
            close_friend={"I've missed hearing your voice.","I've missed yours too. I'm close.","Come find me when you can.","On my way."},
            romantic_interest={"I'm glad I reached you.","I was hoping you'd call.","Would you like to meet?","I'd like that. See you soon."},
            lover={"{partner}, I'd like to see you.","Me too. I'm nearby.","I'll wait here for you.","Coming now, {partner}."},
            spouse={"{partner}, let's meet up.","Of course. I'm close by.","I'll look out for you.","See you in a moment, {partner}."},
        }
        function D.RemoteLines(stage, playerName, partnerName)
            local result={}
            for i,text in ipairs(REMOTE_MEETING[stage] or REMOTE_MEETING.stranger) do
                local incoming=i%2==0
                local name=incoming and playerName or partnerName
                text=text:gsub("{partner}",function() return name end)
                result[#result+1]={incoming=incoming,text=text}
            end
            return result
        end
        local function registerOne(id, source, stage, lines)
            if not WolfBond or not WolfBond.PairedDialogue or not WolfBond.PairedDialogue.registerScene then return false end
            WolfBond.PairedDialogue.registerScene(id, {
                category = "relationship_arc",
                subcategory = id,
                severity = 3,
                source = source,
                oncePerPair = true,
                cooldownMinutes = 999999,
                adultPartnerOnly = false,
                familyCareAllowed = true,
                timingMode = "fixed",
                startDelayTicks = 80,
                lineSpacingTicks = 220,
                pauseAfter = 160,
                relationshipStage = stage,
                lines = lines
            })
            return true
        end
        
        function D.Register()
            if not WolfBond or not WolfBond.PairedDialogue or not WolfBond.PairedDialogue.registerScene then return false, "paired_dialogue_missing" end
            for stage, lines in pairs(START_LINES) do
                registerOne("TDDUP_moodarc_start_" .. tostring(stage), "TDDUPMoodArcStart", stage, lines)
            end
            for stage, lines in pairs(RADIO_LINES) do
                registerOne("TDDUP_moodarc_radio_" .. tostring(stage), "TDDUPMoodArcRadio", stage, lines)
            end
            for stage, texts in pairs(ARRIVAL) do
                registerOne("TDDUP_moodarc_arrival_"..stage,"TDDUPMoodArcArrival",stage,{
                    line("spouseA","arrival_"..stage.."_01",texts[1],65),
                    line("spouseB","arrival_"..stage.."_02",texts[2],70),
                })
            end
            D.registered = true
            print("[TDDUPMoodArcDialogue] registered tier scenes v0.2 start+radio surfaceSafe=true")
            return true, "registered"
        end
        
        function D.SceneId(kind, stage)
            stage = M.NormalizeStage and M.NormalizeStage(stage) or tostring(stage or "stranger")
            if stage == "none" then stage = "stranger" end
            if kind == "radio" then return "TDDUP_moodarc_radio_" .. stage end
            if kind == "arrival" then return "TDDUP_moodarc_arrival_" .. stage end
            return "TDDUP_moodarc_start_" .. stage
        end
        
        function D.Play(kind, stage, pairRecord, opts)
            opts = opts or {}
            D.Register()
            local pd = WolfBond and WolfBond.PairedDialogue or nil
            local play = pd and (pd.playScene or pd.queueScene) or nil
            if not play then return false, "paired_dialogue_missing" end
            return play(D.SceneId(kind, stage), pairRecord, {
                clearExisting = opts.clearExisting ~= false,
                startDelayTicks = opts.startDelayTicks or 90,
                allowDuringReading = opts.allowDuringReading == true
            })
        end
        
        D.Register()
        if Events and Events.OnGameStart and not D.__gameStartRegistered then
            Events.OnGameStart.Add(function() pcall(D.Register) end)
            D.__gameStartRegistered = true
        end
        
        return D
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 002: TDDUP_MoodArc_DialogueTiers.lua =====

-- ===== BEGIN ABSORBED SOURCE 003: TDDUP_MoodArc_ModOptions.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- TDDUP Mood Arc Mod Options
        -- v0.2f: labels mirror HF22 sandbox naming; safe to load after HF22.
        
        TDDUP = TDDUP or {}
        TDDUP.MoodArc = TDDUP.MoodArc or {}
        local G = TDDUP.MoodArc.StartRadioGate
        if not G then return end
        
        G.ModOptions = G.ModOptions or {}
        local O = G.ModOptions
        if O.__installed == true then return end
        O.__installed = true
        O.version = "0.3-hf23-integrated-relationship-options"
        
        
        local function text(key, fallback)
            if getText then
                local ok, value = pcall(getText, key)
                if ok and value and value ~= key and value ~= ("!" .. key) then
                    return value
                end
            end
            return fallback
        end
        
        
        local START_LABELS = {
            "No, start alone",
            "Yes, as strangers",
            "Yes, as acquaintances",
            "Yes, as friends",
            "Yes, as close friends",
            "Yes, as romantic interests",
            "Yes, as lovers",
            "Yes, as spouses"
        }
        
        local RADIO_LABELS = {
            "No radio contact",
            "Stranger",
            "Acquaintance",
            "Friend",
            "Close friend",
            "Romantic interest",
            "Lover",
            "Spouse"
        }
        
        local PET_LABELS = {
            "Lover and spouse",
            "Spouse only"
        }
        
        local BOOL_LABELS = { text("IGUI_TDDUPMoodArc_UseSandbox", "Use Sandbox default"), text("IGUI_TDDUPMoodArc_Enabled", "Enabled"), text("IGUI_TDDUPMoodArc_Disabled", "Disabled") }
        
        local function selectedToBoolMode(v)
            v = tonumber(v) or 1
            if v == 2 then return "enabled" end
            if v == 3 then return "disabled" end
            return "default"
        end
        
        local function boolModeToSelected(mode)
            if mode == "enabled" then return 2 end
            if mode == "disabled" then return 3 end
            return 1
        end
        
        local function splitPipe(line)
            local out = {}
            for part in string.gmatch(tostring(line or "") .. "|", "([^|]*)|") do
                out[#out + 1] = part
            end
            return out
        end
        
        function O.ReadSaved()
            if O._savedRead == true then return end
            O._savedRead = true
            if not getFileReader then return end
        
            local ids = {
                RelationshipStartMode = true,
                RadioRelationshipMode = true,
                RelationshipStartDialogueEnabled = true,
                RelationshipRadioEnabled = true,
                RelationshipRequireRadioItem = true,
                PetNamesUnlockStage = true,
            }
        
            for _, filename in ipairs({ "ModOptions.ini", "modOptions.ini", "modoptions.ini" }) do
                local reader = nil
                local ok = pcall(function() reader = getFileReader(filename, true) end)
                if ok and reader then
                    while true do
                        local line = nil
                        local okLine = pcall(function() line = reader:readLine() end)
                        if not okLine or line == nil then break end
                        local p = splitPipe(line)
                        if (p[1] == "combobox" or p[1] == "checkbox") and (p[2] == "TDDUPMoodArc" or p[2] == "TDDUP") and ids[tostring(p[3] or "")] then
                            local id = tostring(p[3])
                            if id == "RelationshipStartMode" or id == "RadioRelationshipMode" or id == "PetNamesUnlockStage" then
                                G.clientOverrides[id] = tonumber(p[4]) or p[4]
                            else
                                G.clientOverrides[id] = selectedToBoolMode(p[4])
                            end
                        end
                    end
                    pcall(function() reader:close() end)
                end
            end
        end
        
        local function addCombo(opts, id, label, tooltip, labels, getter)
            local combo = opts:addComboBox(id, label, tooltip)
            for i = 1, #labels do combo:addItem(labels[i], i == 1) end
            local current = G.clientOverrides[id] or getter()
            combo:setValue(tonumber(current) or 1)
            combo.onChange = function(self)
                G.clientOverrides[id] = tonumber(self:getValue()) or 1
                if G.PrintStatus then G.PrintStatus() end
            end
            combo.onChangeApply = combo.onChange
        end
        
        local function addBoolCombo(opts, id, label, tooltip)
            local combo = opts:addComboBox(id, label, tooltip)
            for i = 1, #BOOL_LABELS do combo:addItem(BOOL_LABELS[i], i == 1) end
            combo:setValue(boolModeToSelected(G.clientOverrides[id]))
            combo.onChange = function(self)
                G.clientOverrides[id] = selectedToBoolMode(self:getValue())
                if G.PrintStatus then G.PrintStatus() end
            end
            combo.onChangeApply = combo.onChange
        end
        
        function O.Register()
            if O.registered == true then return true end
            if not PZAPI or not PZAPI.ModOptions or not PZAPI.ModOptions.create then return false end
            O.ReadSaved()
        
            local opts = PZAPI.ModOptions:create("TDDUPMoodArc", text("IGUI_TDDUPMoodArc_Title", "Marriage Companion - Relationship Arc"))
            if not opts then return false end
        
            opts:addTitle(text("IGUI_TDDUPMoodArc_Heading", "Starting relationship and radio contact"))
            opts:addDescription(text("IGUI_TDDUPMoodArc_Description", "Use Begin with someone for new saves. Radio contact is available at any save age when you have no companion."))
        
            addCombo(opts, "RelationshipStartMode", text("IGUI_TDDUPMoodArc_BeginWithSomeone", "Begin with someone"), "Choose whether a new save begins alone or begins with a companion at a selected relationship stage.", START_LABELS, function()
                local s = G.GetSandbox and G.GetSandbox() or {}
                return tonumber(s.RelationshipStartMode) or 8
            end)
        
            addCombo(opts, "RadioRelationshipMode", text("IGUI_TDDUPMoodArc_RadioRelationship", "Radio contact relationship"), "Default relationship for radio contact. Choose another relationship in the radio menu.", RADIO_LABELS, function()
                local s = G.GetSandbox and G.GetSandbox() or {}
                return tonumber(s.RadioRelationshipMode) or 2
            end)
        
            addBoolCombo(opts, "RelationshipStartDialogueEnabled", text("IGUI_TDDUPMoodArc_StartRadioDialogue", "Start and radio dialogue"), "Use the tier-aware dialogue scenes.")
            addBoolCombo(opts, "RelationshipRadioEnabled", text("IGUI_TDDUPMoodArc_RadioContactPath", "Radio contact path"), "Allow radio recruitment when no companion is present.")
            addBoolCombo(opts, "RelationshipRequireRadioItem", text("IGUI_TDDUPMoodArc_RadioRequiresRadio", "Radio contact requires a radio"), "Require a radio, walkie-talkie, transceiver, or ham radio item.")
        
            addCombo(opts, "PetNamesUnlockStage", text("IGUI_TDDUPMoodArc_PetNamesUnlock", "Pet names become available at"), "Control when custom relationship and pet names can be used in dialogue.", PET_LABELS, function()
                local s = G.GetSandbox and G.GetSandbox() or {}
                return tonumber(s.PetNamesUnlockStage) or 1
            end)
        
            O.registered = true
            O.options = opts
            return true
        end
        
        O.ReadSaved()
        pcall(O.Register)
        if Events and Events.OnGameBoot then Events.OnGameBoot.Add(function() pcall(O.Register) end) end
        if Events and Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function() pcall(O.Register) end) end
        if Events and Events.OnGameStart then Events.OnGameStart.Add(function() pcall(O.Register) end) end
        
        print("[TDDUPMoodArcOptions] loaded " .. tostring(O.version))
        return O
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 003: TDDUP_MoodArc_ModOptions.lua =====

-- ===== BEGIN ABSORBED SOURCE 004: TDDUP_MoodArc_StartRadioGate.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- TDDUP Mood Arc - start relationship and radio-contact gate
        -- v0.2f readable-sandbox-proven-tdddup-namespace-hf22
        --
        -- Owns only gating, relationship-stage metadata, and dialogue dispatch.
        -- It does not spawn characters directly, does not path, and does not own animations.
        
        pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_Core")
        pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_StageHelpers")
        pcall(require, "WolfBond/WolfBond_State")
        pcall(require, "WolfBond/WolfBond_BondIdentity")
        pcall(require, "WolfBond/WolfBond_AddressBook")
        pcall(require, "WolfBond/WolfBond_PairedDialogue")
        
        TDDUP = TDDUP or {}
        TDDUP.MoodArc = TDDUP.MoodArc or {}
        TDDUP.MoodArc.StartRadioGate = TDDUP.MoodArc.StartRadioGate or {}
        WolfBondFamilyStart = WolfBondFamilyStart or {}
        
        local M = TDDUP.MoodArc
        local G = M.StartRadioGate
        
        G.VERSION = "0.5-hf94r12-desktop-radio-spouse-gate"
        G.pending = G.pending or nil
        G.tick = tonumber(G.tick) or 0
        G.status = G.status or {}
        
        local STORE_KEY = "TDDUPMoodArc_StartRadioGate"
        local SOCIAL_STORE_KEY = "TDDUPMoodArc_SocialPairs"
        
        local ENUM_TO_STAGE = {
            [1] = "none",
            [2] = "stranger",
            [3] = "acquaintance",
            [4] = "friend",
            [5] = "close_friend",
            [6] = "romantic_interest",
            [7] = "lover",
            [8] = "spouse"
        }
        
        local function safe(label, fn, fallback)
            local ok, a, b, c = pcall(fn)
            if ok then
                if a == nil then return fallback, b, c end
                return a, b, c
            end
            print("[TDDUPMoodArcStartGate] " .. tostring(label) .. " failed: " .. tostring(a))
            return fallback
        end
        
        local function nowHours()
            if getGameTime then return safe("hours", function() return getGameTime():getWorldAgeHours() end, 0) or 0 end
            return 0
        end
        
        local function getStore()
            local data = nil
            if ModData and ModData.getOrCreate then
                data = safe("ModData.getOrCreate", function() return ModData.getOrCreate(STORE_KEY) end, nil)
            end
            if type(data) ~= "table" then
                G.__storeFallback = G.__storeFallback or {}
                data = G.__storeFallback
            end
            data.version = G.VERSION
            data.status = data.status or "new"
            return data
        end
        
        local function getSocialStore()
            local data = nil
            if ModData and ModData.getOrCreate then
                data = safe("ModData.getOrCreate.social", function() return ModData.getOrCreate(SOCIAL_STORE_KEY) end, nil)
            end
            if type(data) ~= "table" then
                G.__socialFallback = G.__socialFallback or {}
                data = G.__socialFallback
            end
            data.version = G.VERSION
            data.nextPair = tonumber(data.nextPair) or 1
            data.pairs = data.pairs or {}
            return data
        end
        
        local function transmit(key)
            if ModData and ModData.transmit then pcall(function() ModData.transmit(key or STORE_KEY) end) end
        end
        
        local function getPlayer0()
            return (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer()) or nil
        end
        
        local function hasActivePair()
            if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord then
                local pair = safe("activePair", function() return WolfBond.BondIdentity.getActivePairRecord() end, nil)
                return pair ~= nil
            end
            return false
        end
        
        local function companionCount()
            if WolfCompanion and WolfCompanion.countCreatedCompanions then
                local count = safe("companionCount", function() return WolfCompanion.countCreatedCompanions() end, 0)
                return tonumber(count) or 0
            end
            return 0
        end
        
        local function characterName(character)
            if WolfBond and WolfBond.getDisplayName then
                local name = safe("displayName", function() return WolfBond.getDisplayName(character) end, nil)
                if name and tostring(name) ~= "" then return tostring(name) end
            end
            if M and M.Name then return M.Name(character) end
            return tostring(character or "Unknown")
        end
        
        local function firstName(character)
            local n = characterName(character)
            return tostring(n or "there"):match("^(%S+)") or tostring(n or "there")
        end
        
        local function characterKey(character)
            if WolfBond and WolfBond.getCharacterKey then
                local key = safe("characterKey", function() return WolfBond.getCharacterKey(character) end, nil)
                if key then return tostring(key) end
            end
            if M and M.CharacterId then return M.CharacterId(character) end
            return tostring(character or "unknown")
        end
        
        local function enumStage(value, defaultStage)
            if type(value) == "string" and not tonumber(value) then
                return M.NormalizeStage and M.NormalizeStage(value) or value
            end
            local n = tonumber(value)
            if n then return ENUM_TO_STAGE[math.floor(n)] or defaultStage or "none" end
            return defaultStage or "none"
        end
        
        function G.GetSandbox()
            SandboxVars = SandboxVars or {}
            SandboxVars.TDDUP = SandboxVars.TDDUP or {}
            SandboxVars.TDDUPMoodArc = SandboxVars.TDDUPMoodArc or {}

            local active = SandboxVars.TDDUP
            local arc = SandboxVars.TDDUPMoodArc

            local function carry(name, defaultValue)
                -- HF28: visible Sandbox options live in TDDUP.* on the proven
                -- MarriageCompanion page. TDDUP is canonical; TDDUPMoodArc is
                -- retained as a compatibility mirror for older saves/builds.
                if active[name] == nil and arc[name] ~= nil then
                    active[name] = arc[name]
                end
                if active[name] == nil then
                    active[name] = defaultValue
                end
                arc[name] = active[name]
            end

            carry("RelationshipStartMode", 8)
            carry("RadioRelationshipMode", 2)
            carry("RelationshipStartDialogueEnabled", true)
            carry("RelationshipRadioEnabled", true)
            carry("RelationshipRequireRadioItem", true)
            carry("PetNamesUnlockStage", 1)

            return active
        end
        
        G.clientOverrides = G.clientOverrides or {}
        
        local function modeOverride(name)
            local v = G.clientOverrides and G.clientOverrides[name]
            if v == nil or v == "default" then return nil end
            return v
        end
        
        function G.GetStartStage()
            local ov = modeOverride("RelationshipStartMode")
            if ov then return enumStage(ov, "spouse") end
            local sv = G.GetSandbox()
            return enumStage(sv.RelationshipStartMode, "spouse")
        end
        
        function G.GetRadioStage()
            local ov = modeOverride("RadioRelationshipMode")
            if ov then return enumStage(ov, "stranger") end
            local sv = G.GetSandbox()
            return enumStage(sv.RadioRelationshipMode, "stranger")
        end
        
        function G.StartDialogueEnabled()
            local sv = G.GetSandbox()
            local ov = modeOverride("RelationshipStartDialogueEnabled")
            if ov == "enabled" then return true end
            if ov == "disabled" then return false end
            return sv.RelationshipStartDialogueEnabled ~= false
        end
        
        function G.RadioEnabled()
            local sv = G.GetSandbox()
            local ov = modeOverride("RelationshipRadioEnabled")
            if ov == "enabled" then return true end
            if ov == "disabled" then return false end
            return sv.RelationshipRadioEnabled ~= false
        end
        
        function G.RequireRadioItem()
            local sv = G.GetSandbox()
            local ov = modeOverride("RelationshipRequireRadioItem")
            if ov == "enabled" then return true end
            if ov == "disabled" then return false end
            return sv.RelationshipRequireRadioItem ~= false
        end
        
        function M.GetPetNameUnlockStage()
            local sv = G.GetSandbox()
            local v = tonumber(sv.PetNamesUnlockStage) or 1
            if v == 2 then return "spouse" end
            return "lover"
        end
        
        function WolfBondFamilyStart.ShouldSuppressLegacyOnLoadSpousePrompt()
            -- HF22 IntroScene checks this. We preserve the legacy spouse start if the
            -- relationship start mode is Spouse. Every other start mode is owned here.
            local stage = G.GetStartStage()
            return stage ~= "spouse"
        end
        
        local function newSaveEligible()
            if G.newGameSeen ~= true then return false, "existing_save_use_radio" end
            if hasActivePair() then return false, "active_pair_exists" end
            if companionCount() > 0 then return false, "created_companion_exists" end
            local player = getPlayer0()
            if not player then return false, "no_player" end
            return true, "eligible"
        end
        
        local function makeSocialPairRecord(player, partner, stage, source)
            local social = getSocialStore()
            local pairId = "tddp_moodarc_pair_" .. tostring(social.nextPair or 1)
            social.nextPair = (tonumber(social.nextPair) or 1) + 1
        
            local record = {
                version = G.VERSION,
                pairId = pairId,
                spouseAKey = characterKey(player),
                spouseBKey = characterKey(partner),
                spouseAName = characterName(player),
                spouseBName = characterName(partner),
                relationship = stage,
                relationshipStage = stage,
                stage = stage,
                adultPartnerLane = true,
                familyCareLane = false,
                establishedBy = source or "mood_arc_social_pair",
                establishedAtHours = nowHours(),
                noWeddingBands = stage ~= "spouse",
                safetyPolicyVersion = "relationship_arc_adult_partner_lane_v1"
            }
        
            if WolfBond and WolfBond.AddressBook and WolfBond.AddressBook.defaultAddressBookForPair then
                record.addressBook = safe("defaultAddressBook", function() return WolfBond.AddressBook.defaultAddressBookForPair(record) end, nil)
            end
        
            social.pairs[pairId] = record
            social.activePairId = pairId
            transmit(SOCIAL_STORE_KEY)
        
            local function writeMd(c, role, partnerKey, partnerName)
                if not c or not c.getModData then return end
                local md = c:getModData()
                md.TDDUPMoodArcPairId = pairId
                md.TDDUPMoodArcRelationshipStage = stage
                md.TDDUPMoodArcRelationshipRole = role
                md.TDDUPMoodArcPartnerKey = partnerKey
                md.TDDUPMoodArcPartnerName = partnerName
            end
            writeMd(player, "spouseA", record.spouseBKey, record.spouseBName)
            writeMd(partner, "spouseB", record.spouseAKey, record.spouseAName)
            return record
        end
        
        function M.GetSocialPairRecord(pairId)
            local s = getSocialStore()
            pairId = pairId or s.activePairId
            if not pairId then return nil end
            return s.pairs[tostring(pairId)]
        end
        
        function M.GetActivePairRecordFlexible()
            if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord then
                local pair = safe("activeWolfBondPair", function() return WolfBond.BondIdentity.getActivePairRecord() end, nil)
                if pair then return pair, "wolfbond" end
            end
            local pair = M.GetSocialPairRecord and M.GetSocialPairRecord() or nil
            if pair then return pair, "moodarc_social" end
            return nil, "none"
        end
        
        function M.FindPairForCharactersFlexible(a, b)
            local pair = M.GetActivePairRecordFlexible()
            if not pair then return nil end
            local ak, bk = characterKey(a), characterKey(b)
            if (pair.spouseAKey == ak and pair.spouseBKey == bk) or (pair.spouseAKey == bk and pair.spouseBKey == ak) then
                return pair
            end
            return nil
        end
        
        local function applyStage(player, member, stage, pairRecord, source)
            stage = M.NormalizeStage(stage)
            if stage == "none" then stage = "stranger" end
        
            M.ApplyRelationshipStageBothWays(player, member, stage, source or "relationship_start")
            if pairRecord then
                pairRecord.relationshipStage = stage
                pairRecord.stage = stage
                pairRecord.relationship = stage
                if pairRecord.addressBook == nil and WolfBond and WolfBond.AddressBook and WolfBond.AddressBook.defaultAddressBookForPair then
                    pairRecord.addressBook = safe("addressBook", function() return WolfBond.AddressBook.defaultAddressBookForPair(pairRecord) end, nil)
                end
            end
        
            local md = member and member.getModData and member:getModData() or nil
            if md then
                md.TDDUPMoodArcRelationshipStage = stage
                md.TDDUPMoodArcJoinedBy = source
                md.TDDUPMoodArcJoinedAtHours = nowHours()
            end
            return pairRecord
        end
        
        local function bindForStage(player, member, stage, source)
            stage = M.NormalizeStage(stage)
            if stage == "spouse" and WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.bindPair then
                local pair, reason = safe("bindPair", function() return WolfBond.BondIdentity.bindPair(player, member, source or "mood_arc_spouse") end, nil)
                if pair then
                    applyStage(player, member, stage, pair, source)
                    return pair, "wolfbond_spouse"
                end
                print("[TDDUPMoodArcStartGate] spouse bind failed reason=" .. tostring(reason) .. "; falling back to social stage")
            end
            local pair = makeSocialPairRecord(player, member, stage, source or "mood_arc_social")
            applyStage(player, member, stage, pair, source)
            return pair, "moodarc_social"
        end
        
        local function playTierScene(kind, stage, pair)
            if G.StartDialogueEnabled() ~= true then return false, "dialogue_disabled" end
            if M.DialogueTiers and M.DialogueTiers.Play then
                return M.DialogueTiers.Play(kind, stage, pair, { clearExisting = true, startDelayTicks = 90 })
            end
            return false, "dialogue_tiers_missing"
        end
        
        local function commandFollow(member)
            if member and WolfCompanion and WolfCompanion.commandFollow then
                pcall(function() WolfCompanion.commandFollow(member) end)
            end
        end


        function G.FinalizeCreatedCompanionVisibility(member, player, kind, stage)
            if not member then return false, "missing_member" end
            player = player or getPlayer0()

            if WolfCompanion and WolfCompanion.initVisual then
                pcall(function() WolfCompanion.initVisual(member) end)
            end

            local repair = WolfCompanion and WolfCompanion.VisibilityRepair or nil
            if repair and type(repair.force) == "function" then
                local ok, a, b = pcall(function()
                    return repair.force(
                        member,
                        player,
                        "mood_arc_" .. tostring(kind or "start") .. "_post_create_" .. tostring(stage or "unknown"),
                        kind ~= "radio"
                    )
                end)
                if ok then
                    print("[TDDUPMoodArcStartGate] post-create visibility finalize kind=" .. tostring(kind)
                        .. " stage=" .. tostring(stage)
                        .. " result=" .. tostring(a)
                        .. " reason=" .. tostring(b))
                    return a ~= false, b or "repair_force"
                end
                print("[TDDUPMoodArcStartGate] post-create visibility repair threw error=" .. tostring(a))
                return false, "repair_error"
            end

            print("[TDDUPMoodArcStartGate] post-create visibility repair unavailable; initVisual only")
            return false, "visibility_repair_missing"
        end
        
        function G.ScheduleStartCreator()
            local stage = G.GetStartStage()
            if stage == "none" or stage == "spouse" then return false, "not_custom_start_stage_" .. tostring(stage) end
            local ok, reason = newSaveEligible()
            if not ok then return false, reason end
            local store = getStore()
            if store.startComplete == true or store.status == "awaiting_start_creator" or store.status == "scheduled_start_creator" then
                return false, store.status
            end
            store.status = "scheduled_start_creator"
            store.startStage = stage
            store.scheduledAtHours = nowHours()
            store.openDelayTicks = 120
            store.startSource = "sandbox_relationship_start"
            G.pending = { kind = "start", stage = stage, ticks = store.openDelayTicks }
            G.EnsurePendingTick()
            transmit(STORE_KEY)
            print("[TDDUPMoodArcStartGate] scheduled start creator stage=" .. tostring(stage) .. " delay=" .. tostring(store.openDelayTicks))
            return true, "scheduled"
        end
        
        function G.OpenCreator(kind, stage)
            local store = getStore()
            if not WolfCompanion or not WolfCompanion.openRecruitCreator then
                G.pending = nil
                store.status = "failed"
                store.failedReason = "creator_missing"
                transmit(STORE_KEY)
                print("[TDDUPMoodArcStartGate] creator open failed - WolfCompanion.openRecruitCreator missing")
                return false, "creator_missing"
            end
            kind = kind or (G.pending and G.pending.kind) or "start"
            stage = M.NormalizeStage(stage or (G.pending and G.pending.stage) or G.GetStartStage())
            if stage == "none" then stage = "stranger" end
        
            G.pending = { kind = kind, stage = stage, awaiting = true }
            store.status = "awaiting_" .. tostring(kind) .. "_creator"
            store.awaitingStage = stage
            store.creatorOpenedAtHours = nowHours()
            transmit(STORE_KEY)
        
            print("[TDDUPMoodArcStartGate] opening creator kind=" .. tostring(kind) .. " stage=" .. tostring(stage))
            local opened, result = pcall(WolfCompanion.openRecruitCreator)
            if not opened or result == false then
                G.pending = nil
                store.status = "failed"
                store.failedReason = "creator_open_failed"
                transmit(STORE_KEY)
                print("[TDDUPMoodArcStartGate] creator open failed: " .. tostring(result))
                return false, store.failedReason
            end
            return true, "opened"
        end
        
        -- The one-time spouse call belongs to the save, not a radio item or Lua session.
        function G.SpouseContactUsed()
            local store = getStore()
            if store.spouseContactUsed == true then return true end
            local used = store.lastStage == "spouse" and (store.startComplete == true or store.radioComplete == true)
            local function containsSpouse(records)
                if type(records) ~= "table" then return false end
                for _, pair in pairs(records) do
                    if type(pair) == "table" and (pair.relationship == "spouse" or pair.relationshipStage == "spouse" or pair.stage == "spouse" or pair.marriedAtHours ~= nil) then return true end
                end
                return false
            end
            if not used then
                local bi = WolfBond and WolfBond.BondIdentity
                local history = bi and bi.getStore and safe("radio_marriage_history", bi.getStore, nil)
                used = type(history) == "table" and containsSpouse(history.pairs)
            end
            if not used then used = containsSpouse(getSocialStore().pairs) end
            if used then store.spouseContactUsed = true; transmit(STORE_KEY); return true end
            return false
        end

        function G.OnCompanionCreated(member, id, source)
            if not G.pending or G.pending.awaiting ~= true then return end
            local kind = G.pending.kind or "start"
            local stage = M.NormalizeStage(G.pending.stage or "stranger")
            local player = getPlayer0()
            if not player or not member then return end
        
            local pair, pairKind = bindForStage(player, member, stage, "mood_arc_" .. tostring(kind))
            commandFollow(member)
            G.FinalizeCreatedCompanionVisibility(member, player, kind, stage)
        
            local store = getStore()
            store.status = tostring(kind) .. "_complete"
            store.lastKind = kind
            store.lastStage = stage
            store.lastPairId = pair and pair.pairId or nil
            store.completedAtHours = nowHours()
            if stage == "spouse" then store.spouseContactUsed = true end
            if kind == "start" then store.startComplete = true end
            if kind == "radio" then store.radioComplete = true end
            transmit(STORE_KEY)
        
            local distant = kind == "radio" and G.pending.radioArrival == true
            G.pending = nil
            if distant then
                G.arrival={player=player,member=member,stage=stage,pair=pair,remaining=1200}
                print("[TDDUP HF94 R10 RadioArrival] companion spawned; following to meeting")
                if G.StartDialogueEnabled() and pair then G.EnsurePendingTick() else G.arrival=nil end
            else
                playTierScene(kind == "radio" and "arrival" or "start", stage, pair)
            end
        
            print("[TDDUPMoodArcStartGate] companion linked kind=" .. tostring(kind)
                .. " stage=" .. tostring(stage)
                .. " pairKind=" .. tostring(pairKind)
                .. " id=" .. tostring(id)
                .. " source=" .. tostring(source))
        end
        
        function G.OnCreatorCancelled(source)
            if not G.pending or G.pending.awaiting ~= true then return end
            local kind = G.pending.kind or "start"
            local store = getStore()
            store.status = tostring(kind) .. "_cancelled"
            store.cancelledBy = source or "creator_cancel"
            store.cancelledAtHours = nowHours()
            G.pending = nil
            transmit(STORE_KEY)
            print("[TDDUPMoodArcStartGate] creator cancelled kind=" .. tostring(kind))
        end
        
        
        function G.InstallBondStageWrapper()
            if not WolfBond or not WolfBond.BondIdentity or type(WolfBond.BondIdentity.bindPair) ~= "function" then
                return false, "bindPair_missing"
            end
            if WolfBond.BondIdentity.__TDDUPMoodArcBindPairWrapped == true then return true, "already_wrapped" end
            local rawBindPair = WolfBond.BondIdentity.bindPair
            WolfBond.BondIdentity.bindPair = function(spouseA, spouseB, source)
                local pair, reason = rawBindPair(spouseA, spouseB, source)
                if pair then
                    pcall(function() applyStage(spouseA, spouseB, "spouse", pair, source or "wolfbond_bind_pair") end)
                end
                return pair, reason
            end
            WolfBond.BondIdentity.__TDDUPMoodArcBindPairWrapped = true
            print("[TDDUPMoodArcStartGate] WolfBond bindPair stage wrapper installed")
            return true, "installed"
        end
        
        G.InstallBondStageWrapper()
        
        -- Radio support -------------------------------------------------------------
        
        local function fullTypeOf(item)
            if not item then return "" end
            if item.getFullType then
                local v = safe("fullType", function() return item:getFullType() end, nil)
                if v then return tostring(v) end
            end
            if item.getType then
                local v = safe("type", function() return item:getType() end, nil)
                if v then return tostring(v) end
            end
            return tostring(item)
        end
        
        local function itemNameOf(item)
            if not item then return "" end
            if item.getDisplayName then
                local v = safe("displayName", function() return item:getDisplayName() end, nil)
                if v then return tostring(v) end
            end
            if item.getName then
                local v = safe("name", function() return item:getName() end, nil)
                if v then return tostring(v) end
            end
            return fullTypeOf(item)
        end
        
        local function isRadioItem(item)
            if not item then return false end
            -- Recognize radio subclasses independently of localized item names.
            if instanceof and safe("radio_class", function() return instanceof(item, "Radio") end, false)==true then return true end
            local full = string.lower(fullTypeOf(item))
            local name = string.lower(itemNameOf(item))
            return full:find("radio", 1, true) ~= nil
                or full:find("walkie", 1, true) ~= nil
                or full:find("transceiver", 1, true) ~= nil
                or full:find("hamradio", 1, true) ~= nil
                or name:find("radio", 1, true) ~= nil
                or name:find("walkie", 1, true) ~= nil
                or name:find("transceiver", 1, true) ~= nil
                or name:find("ham radio", 1, true) ~= nil
        end
        
        local function scanInventory(inv, depth, seen)
            if not inv or depth > 4 then return nil end
            seen = seen or {}
            local items = inv.getItems and safe("items", function() return inv:getItems() end, nil) or nil
            if not items or not items.size then return nil end
            -- Java collection sizes are already numeric. safe() returns multiple values;
            -- passing them straight into tonumber can select its string/base overload.
            local size = safe("items.size", function() return items:size() end, 0)
            if type(size) ~= "number" then size = 0 end
            for i = 0, size - 1 do
                local item = safe("items.get", function() return items:get(i) end, nil)
                if item and not seen[item] then
                    seen[item] = true
                    if isRadioItem(item) then return item end
                    local nested = item.getInventory and safe("nestedInventory", function() return item:getInventory() end, nil) or nil
                    local found = scanInventory(nested, depth + 1, seen)
                    if found then return found end
                end
            end
            return nil
        end
        
        -- Placed radios are IsoWaveSignal/IsoRadio objects, not inventory items.
        -- Keep vanilla reception/power behavior unchanged; recruitment is a scripted contact.
        local function placedRadioDevice(object)
            if not object then return false end
            local ok, result = pcall(function()
                if instanceof and instanceof(object, "IsoTelevision") then return false end
                local device = object.getDeviceData and object:getDeviceData() or nil
                if device then
                    local isTV = device.getIsTelevision and device:getIsTelevision()
                    if isTV == true then return false end
                    if instanceof and instanceof(object, "IsoRadio") then return true end
                    if isTV == false then return true end
                    if device.isTelevision and device:isTelevision() == false then return true end
                end
                -- A radio dropped onto the floor is an IsoWorldInventoryObject.
                if object.getItem then
                    local item = object:getItem()
                    return item and isRadioItem(item) or false
                end
                return false
            end)
            return ok and result == true
        end
        local function squareNear(player, sq)
            if not player or not sq then return false end
            local ok, result = pcall(function()
                local dx, dy = sq:getX()+0.5-player:getX(), sq:getY()+0.5-player:getY()
                return sq:getZ() == player:getZ() and dx*dx+dy*dy <= 9
            end)
            return ok and result == true
        end
        local function placedRadioNear(player, object)
            if not placedRadioDevice(object) then return false end
            local sq = safe("placed_radio_square", function() return object:getSquare() end, nil)
            if not squareNear(player, sq) then return false end
            -- Removed world objects can retain their old square; verify membership when possible.
            local ok, attached = pcall(function()
                local checked = false
                for _, method in ipairs({"getObjects", "getWorldObjects"}) do
                    if sq[method] then
                        local list = sq[method](sq)
                        if list and list.size and list.get then
                            checked = true
                            for i=0,list:size()-1 do if list:get(i)==object then return true end end
                        end
                    end
                end
                return not checked
            end)
            return ok and attached == true
        end
        local function radioOnSquare(player,sq)
            if not squareNear(player,sq) then return nil end
            local ok, found = pcall(function()
                for _,method in ipairs({"getObjects","getWorldObjects"}) do
                    if sq[method] then
                        local list=sq[method](sq)
                        if list and list.size and list.get then
                            for i=0,list:size()-1 do
                                local obj=list:get(i)
                                if placedRadioDevice(obj) then return obj end
                            end
                        end
                    end
                end
            end)
            return ok and found or nil
        end
        function G.FindPlacedRadio(player,worldObjects)
            if not player then return nil end
            if type(worldObjects)=="table" then
                for _,obj in ipairs(worldObjects) do
                    if placedRadioNear(player,obj) then return obj end
                    local sq=safe("clicked_radio_square",function() return obj:getSquare() end,nil)
                    local radio=radioOnSquare(player,sq)
                    if radio then return radio end
                end
            end
            -- Bounded fallback covers a radio whose tile object was not passed by the context hook.
            local ok,found=pcall(function()
                local cell=getCell(); local x,y,z=math.floor(player:getX()),math.floor(player:getY()),math.floor(player:getZ())
                for dx=-3,3 do for dy=-3,3 do
                    local radio=radioOnSquare(player,cell:getGridSquare(x+dx,y+dy,z))
                    if radio then return radio end
                end end
            end)
            return ok and found or nil
        end
        function G.FindRadio(player, placed)
            if G.RequireRadioItem() ~= true then return true end
            if placed then return placedRadioNear(player,placed) and placed or nil end
            if not player then return nil end
            -- Equipped radios are normally in the root inventory; check explicitly too.
            local primary=player.getPrimaryHandItem and safe("radio_primary",function() return player:getPrimaryHandItem() end,nil)
            if primary and isRadioItem(primary) then return primary end
            local secondary=player.getSecondaryHandItem and safe("radio_secondary",function() return player:getSecondaryHandItem() end,nil)
            if secondary and isRadioItem(secondary) then return secondary end
            local inv=player.getInventory and safe("radio_inventory",function() return player:getInventory() end,nil)
            return scanInventory(inv, 0, {}) or G.FindPlacedRadio(player)
        end
        
        local function sayRadio(player, text, direction)
            text = "[Radio" .. (direction and (" "..direction) or "") .. "] " .. tostring(text or "")
            print("[TDDUPMoodArcRadio] " .. text)
            -- Remote speech has no IsoPlayer yet: never pass the local actor as the speaker.
            if direction=="Incoming" then
                local profile=G.pending and G.pending.profile
                local name=profile and profile.name or "Radio contact"
                local pd=WolfBond and WolfBond.PairedDialogue
                if pd and type(pd.sayRemoteRadio)=="function" then
                    local ok,said=pcall(pd.sayRemoteRadio,name,text)
                    if ok and said==true then return true end
                end
                -- Last resort: a distinctly named message, not a local portrait line.
                if player and player.Say then return pcall(function() player:Say(name..": "..text) end) end
                return false
            end
            if player and WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
                local ok, said = pcall(function() return WolfBond.PairedDialogue.say(player, text, "spouseA", {immediate=true,source="radio.recruitment"}) end)
                if ok and said == true then return true end
            end
            if player and player.Say then return pcall(function() player:Say(text) end) end
            return false
        end
        
        local function playerSafeForRadio(player)
            if not player then return false, "no_player" end
            if player.isDead and safe("dead", function() return player:isDead() end, false) == true then return false, "player_dead" end
            if player.isAsleep and safe("asleep", function() return player:isAsleep() end, false) == true then return false, "player_asleep" end
            if player.getVehicle and safe("vehicle", function() return player:getVehicle() end, nil) then return false, "player_in_vehicle" end
            return true, "safe"
        end
        
        function G.CanStartRadio(player, requestedStage, placed)
            player = player or getPlayer0()
            if G.RadioEnabled() ~= true then return false, "radio_disabled" end
            local stage = requestedStage and M.NormalizeStage(requestedStage) or G.GetRadioStage()
            if stage == "none" then stage = "stranger" end
            if stage == "spouse" and G.SpouseContactUsed() then
                if requestedStage then return false,"spouse_contact_used" end
                stage="stranger" -- keep the default quick action usable after the spouse option is locked
            end
            if hasActivePair() then return false, "active_pair_exists" end
            if companionCount() > 0 then return false, "created_companion_exists" end
            if G.pending then return false, "already_pending" end
            if WolfCompanionCharacterCreation and WolfCompanionCharacterCreation.instance then
                return false, "creator_already_open"
            end
            local intro = WolfBond and WolfBond.IntroScene
            if intro and (intro.pendingNewSaveCreator or intro.pendingOpenTicks or intro.pendingBridgeRetryTicks) then
                return false, "initial_creator_pending"
            end
            -- The disk roster may contain a companion whose actor is not currently loaded.
            if WolfCompanion and WolfCompanion.getRosterData then
                local roster = safe("radio_roster", WolfCompanion.getRosterData, nil)
                if type(roster) == "table" and type(roster.members) == "table" and #roster.members > 0 then
                    return false, "saved_companion_exists"
                end
            end
            local radio = G.FindRadio(player,placed)
            if G.RequireRadioItem() == true and not radio then return false, "no_radio" end
            local safeOk, safeReason = playerSafeForRadio(player)
            if not safeOk then return false, safeReason end
            return true, "ok", stage, radio
        end
        
        function G.StartRadio(stage,placed)
            local player = getPlayer0()
            local ok, reason, resolvedStage = G.CanStartRadio(player,stage,placed)
            if not ok then
                if reason == "start_relationship_selected" then
                    sayRadio(player, "The line is quiet. You already have someone with you.")
                elseif reason == "no_radio" then
                    sayRadio(player, "Need a carried radio or a nearby desktop radio.")
                elseif reason == "spouse_contact_used" then
                    sayRadio(player, "Spouse contact has already been used in this save.")
                else
                    sayRadio(player, "Static. Try again later.")
                end
                return false, reason
            end
            stage = M.NormalizeStage(stage or resolvedStage or G.GetRadioStage())
            if stage == "none" then stage = resolvedStage or "stranger" end
            local valid = false
            for i = 2, 8 do if stage == ENUM_TO_STAGE[i] then valid = true end end
            if not valid then return false, "invalid_relationship" end
        
            local store = getStore()
            store.status = "scheduled_radio_creator"
            store.radioStage = stage
            store.radioScheduledAtHours = nowHours()
            store.openDelayTicks = 180
            G.pending = { kind = "radio", stage = stage, ticks = store.openDelayTicks, placed = placed }
            local tickOK, registered = pcall(G.EnsurePendingTick)
            if not tickOK or registered ~= true then
                G.pending = nil
                store.status = "failed"
                store.failedReason = "radio_tick_registration_failed"
                transmit(STORE_KEY)
                print("[TDDUPMoodArcRadio] unable to register recruitment countdown")
                return false, store.failedReason
            end
            store.failedReason = nil
            transmit(STORE_KEY)
        
            if M.StageRank(stage) >= M.StageRank("lover") then
                sayRadio(player, "Can you hear me? Are you nearby?", "Outgoing")
            elseif M.StageRank(stage) >= M.StageRank("friend") then
                sayRadio(player, "Are you on this frequency?", "Outgoing")
            else
                sayRadio(player, WolfBond.DialogueExtension.radioText("This channel is open. If you are alive, answer."))
            end
        
            print("[TDDUPMoodArcRadio] scheduled stage=" .. tostring(stage) .. " delay=" .. tostring(store.openDelayTicks))
            return true, "scheduled"
        end
        
        G.radioMenuReasons = {
            no_radio="Carry a radio or walkie-talkie, or stand near a desktop radio.",
            spouse_contact_used="Spouse contact has already been used in this save.",
            radio_disabled="Radio recruitment is disabled in Sandbox or Mod Options.",
            active_pair_exists="You already have an established partner.",
            created_companion_exists="You already have a companion.",
            saved_companion_exists="A companion is already recorded in this save.",
            already_pending="A radio call or companion arrival is already pending.",
            creator_already_open="Finish or cancel the companion creator first.",
            initial_creator_pending="The starting companion creator is pending.",
            player_in_vehicle="Exit the vehicle before making a recruitment call.",
            player_asleep="You must be awake to call.", player_dead="The player is dead.",
            no_player="No active player.", eligibility_error="Recruitment check failed; see console."
        }
        function G.RadioMenuLog(message)
            local out=TDDUP.Console and TDDUP.Console.originalPrint or print
            out("[TDDUP HF94 R12 RadioMenu] "..tostring(message))
        end
        function G.RadioMenuEligibility(player,origin,placed)
            local ran,ok,reason,stage,radio=pcall(G.CanStartRadio,player,nil,placed)
            if not ran then
                G.RadioMenuLog("eligibility error: "..tostring(ok))
                ok,reason,stage,radio=false,"eligibility_error",nil,nil
            end
            local key=tostring(ok)..":"..tostring(reason)..":"..tostring(stage)
            G.radioMenuLast=G.radioMenuLast or {}
            if G.radioMenuLast[origin]~=key then
                G.radioMenuLast[origin]=key
                G.RadioMenuLog("context="..origin.." available="..tostring(ok).." reason="..tostring(reason).." stage="..tostring(stage))
            end
            return ok,reason,stage,radio
        end
        function G.AddRadioMenu(player,context,origin,placed)
            if not player or not context or not context.addOption then return end
            local ok,reason,stage=G.RadioMenuEligibility(player,origin,placed)
            if not ok then
                -- Do not clutter every world click once a real companion exists, or when disabled.
                -- Inventory radio clicks still explain why recruitment is unavailable.
                if origin=="world" and (reason=="active_pair_exists" or reason=="created_companion_exists"
                    or reason=="saved_companion_exists" or reason=="radio_disabled") then return end
                local explanation=G.radioMenuReasons[reason] or tostring(reason)
                local option=context:addOption("Radio contact unavailable: "..explanation,nil,nil)
                if option then option.notAvailable=true end
                return
            end
            local label="Scan frequencies for "..tostring(M.StageLabel(stage) or stage)
            context:addOption(label,nil,function() G.StartRadio(stage,placed) end)
            if ISContextMenu and ISContextMenu.getNew and context.addSubMenu then
                local option=context:addOption("Establish radio contact...",nil,nil)
                local sub=ISContextMenu:getNew(context)
                if option and sub then
                    context:addSubMenu(option,sub)
                    for i=2,8 do
                        local choice=ENUM_TO_STAGE[i]
                        local label="Contact: "..tostring(M.StageLabel(choice) or choice)
                        if choice=="spouse" and G.SpouseContactUsed() then
                            local blocked=sub:addOption(label.." (already used)",nil,nil)
                            if blocked then blocked.notAvailable=true end
                        else
                            sub:addOption(label,nil,function() G.StartRadio(choice,placed) end)
                        end
                    end
                end
            end
        end
        function G.OnFillWorldObjectContextMenu(playerIndex,context,worldObjects,test)
            if test or (playerIndex and playerIndex~=0) then return end
            local player=(getSpecificPlayer and getSpecificPlayer(0)) or getPlayer0()
            local placed=G.FindPlacedRadio(player,worldObjects)
            G.AddRadioMenu(player,context,placed and "desktop" or "world",placed)
        end
        function G.OnFillInventoryObjectContextMenu(playerIndex,context,items)
            if playerIndex and playerIndex~=0 then return end
            if type(items)~="table" then return end
            -- Vanilla selection can contain InventoryItems or grouped item stacks.
            for _,entry in ipairs(items) do
                local list=type(entry)=="table" and entry.items or nil
                if type(list)=="table" then
                    for _,item in ipairs(list) do
                        if isRadioItem(item) then G.AddRadioMenu(getPlayer0(),context,"inventory"); return end
                    end
                elseif isRadioItem(entry) then G.AddRadioMenu(getPlayer0(),context,"inventory"); return end
            end
        end
        function TDDUP_RadioMenu_Status()
            local ok,reason,stage,radio=G.RadioMenuEligibility(getPlayer0(),"diagnostic")
            G.RadioMenuLog("manual available="..tostring(ok).." reason="..tostring(reason).." radio="..tostring(radio and (radio==true and "not_required" or (placedRadioDevice(radio) and "desktop" or fullTypeOf(radio))) or "none").." spouseUsed="..tostring(G.SpouseContactUsed()).." pending="..tostring(G.pending and G.pending.kind or "none"))
            return ok,reason,stage
        end
        
        -- Radio arrival: a descriptor draft is not a live actor. Never spawn then hide/teleport it.
        -- Same-floor cardinal search using the core's collision edge checks; bounded to 12 tiles.
        local function radioProbe(fn, fallback)
            local ok,v=pcall(fn); if ok and v~=nil then return v end; return fallback
        end
        function G.FindArrivalSquare(player)
            local base=player:getSquare()
            local cell=getCell()
            if not base or not cell then return nil end
            local bx,by,bz=base:getX(),base:getY(),base:getZ()
            local edge=TDDUPCompanionCore and TDDUPCompanionCore.Private and TDDUPCompanionCore.Private.supportEdgeBlocked
            if type(edge)~="function" then return nil end
            local function usable(sq)
                if not sq then return false end
                if radioProbe(function() return sq:TreatAsSolidFloor() end,false)~=true then return false end
                if radioProbe(function() return sq:isSolid() end,true) or radioProbe(function() return sq:isSolidTrans() end,true) then return false end
                if IsoFlagType and radioProbe(function() return sq:has(IsoFlagType.water) end,false) then return false end
                if radioProbe(function() return sq:getMovingObjects():size() end,1)>0 then return false end
                -- B42's native square footprint test; getVehicles() returns a HashSet.
                -- If this mandatory check is unavailable, fail closed, without invoking a nil method.
                if not sq.isVehicleIntersecting then return false end
                if radioProbe(function() return sq:isVehicleIntersecting() end,true)~=false then return false end
                if sq.getVehicleContainer and radioProbe(function() return sq:getVehicleContainer() end,nil) then return false end
                return true
            end
            local q={{sq=base,x=bx,y=by,d=0}}; local head=1
            local seen={[bx..":"..by]=true}; local best,bestScore=nil,-1
            local offsets={{1,0},{-1,0},{0,1},{0,-1}}
            while head<=#q and head<=625 do
                local node=q[head]; head=head+1
                local distance=math.sqrt((node.x-bx)^2+(node.y-by)^2)
                if distance>=3 and distance<=12 then
                    local unseen=radioProbe(function() return node.sq:isCanSee(0) end,true)==false
                    local score=(distance>=8 and 100 or 0)+(unseen and 30 or 0)+distance
                    -- Avoid spawning beside any moving actor, including a zombie behind a corner.
                    local clear=true
                    for dx=-1,1 do for dy=-1,1 do
                        local nearby=cell:getGridSquare(node.x+dx,node.y+dy,bz)
                        if not nearby or radioProbe(function() return nearby:getMovingObjects():size() end,1)>0 then clear=false end
                    end end
                    if clear and score>bestScore then best,bestScore=node.sq,score end
                end
                if node.d<16 then
                    for _,off in ipairs(offsets) do
                        local x,y=node.x+off[1],node.y+off[2]; local key=x..":"..y
                        if not seen[key] and math.abs(x-bx)<=12 and math.abs(y-by)<=12 then
                            local sq=cell:getGridSquare(x,y,bz)
                            if usable(sq) and not edge(node.sq,sq) then
                                seen[key]=true; q[#q+1]={sq=sq,x=x,y=y,d=node.d+1}
                            end
                        end
                    end
                end
            end
            return best
        end
        function G.StageRadioProfile(ui)
            local p=G.pending
            if not p or p.kind~="radio" or p.awaiting~=true then return false,"not_radio" end
            local player=getPlayer0()
            if not player then return false,"no_player" end
            local ok,draft=pcall(function()
                ui:initPlayerDesc()
                local desc=MainScreen.instance.desc
                assert(desc and desc~=player:getDescriptor(),"missing or shared descriptor")
                local traits={}
                for _,v in pairs(ui.charCreationProfession.listboxTraitSelected.items) do traits[#traits+1]=v.item:getType() end
                local name=tostring(desc:getForename())
                local lines=M.DialogueTiers.RemoteLines(p.stage,firstName(player),name)
                return {descriptor=desc,traits=traits,owner=player,world=getWorld():getWorld(),lines=lines,index=1,tries=0,name=name}
            end)
            if not ok then print("[TDDUP HF94 R10 RadioArrival] profile failed: "..tostring(draft)); return false,"profile_failed" end
            local registered, result=pcall(G.EnsurePendingTick)
            if not registered or result~=true then return false,"tick_missing" end
            p.profile=draft; p.awaiting=false; p.ticks=60
            if not G.StartDialogueEnabled() then draft.index=#draft.lines+1 end
            local store=getStore(); store.status="radio_meeting_pending"; transmit(STORE_KEY)
            print("[TDDUP HF94 R10 RadioArrival] profile staged; no actor spawned")
            return true
        end
        local function endRadio(reason,player)
            G.pending=nil
            local store=getStore(); store.status="failed"; store.failedReason=reason; transmit(STORE_KEY)
            print("[TDDUP HF94 R10 RadioArrival] ended reason="..tostring(reason))
            if player then sayRadio(player,"Let's try meeting again when the way is clear.","Incoming") end
        end
        local function spawnRadio(p,player,sq)
            local world=getWorld(); local old={}
            local captured=pcall(function()
                local list=world:getLuaTraits()
                for i=0,list:size()-1 do old[#old+1]=list:get(i) end
            end)
            if not captured then endRadio("trait_snapshot_failed",player); return end
            local oldDesc=radioProbe(function() return world:getLuaPlayerDesc() end,nil) or player:getDescriptor()
            local function traits(values)
                world:getLuaTraits():clear()
                for _,v in ipairs(values) do world:addLuaTrait(v) end
            end
            p.awaiting=true; p.radioArrival=true; p.ticks=nil
            local ok,member=pcall(function()
                world:setLuaPlayerDesc(p.profile.descriptor); traits(p.profile.traits)
                print("[TDDUP HF94 R10 RadioArrival] spawn at "..sq:getX()..","..sq:getY()..","..sq:getZ())
                return WolfCompanion.spawnRecruitDescriptor(p.profile.descriptor,sq:getX(),sq:getY(),sq:getZ(),"radio_arrival")
            end)
            local restored,err=pcall(function() world:setLuaPlayerDesc(oldDesc); traits(old) end)
            if not restored then print("[TDDUP HF94 R10 RadioArrival] metadata restore failed: "..tostring(err)) end
            if not ok or not member then
                if companionCount()>0 or #WolfCompanion.getRosterData().members>0 then
                    G.pending=nil; print("[TDDUP HF94 R10 RadioArrival] partial creation; duplicate prevented")
                else endRadio("spawn_failed:"..tostring(member),player) end
            elseif G.pending==p then
                -- Creation hook is expected to consume pending. Do not spawn twice if a hook failed.
                G.pending=nil; print("[TDDUP HF94 R10 RadioArrival] creation hook did not consume draft")
            end
        end
        local function radioProfileTick(p)
            local draft=p.profile; local player=getPlayer0()
            if player~=draft.owner or getWorld():getWorld()~=draft.world or not player then endRadio("world_changed"); return end
            if player:isDead() or hasActivePair() or companionCount()>0 or #WolfCompanion.getRosterData().members>0 or (p.stage=="spouse" and G.SpouseContactUsed()) then endRadio("no_longer_eligible"); return end
            if not playerSafeForRadio(player) then
                draft.tries=draft.tries+1; if draft.tries>=20 then endRadio("player_unavailable",player) else p.ticks=90 end; return
            end
            if draft.index<=#draft.lines then
                local line=draft.lines[draft.index]
                sayRadio(player,line.text,line.incoming and "Incoming" or "Outgoing")
                draft.index=draft.index+1; p.ticks=240; return
            end
            local sq=radioProbe(function() return G.FindArrivalSquare(player) end,nil)
            if not sq then
                if not draft.warned then sayRadio(player,"I can't find a clear way to you. Can you move somewhere accessible?","Incoming"); draft.warned=true end
                draft.tries=draft.tries+1
                if draft.tries>=20 then endRadio("no_safe_arrival_square",player) else p.ticks=90 end
                return
            end
            spawnRadio(p,player,sq)
        end
        local function arrivalTick()
            local a=G.arrival; if not a then return end
            a.remaining=a.remaining-1
            if a.remaining<=0 or getPlayer0()~=a.player or radioProbe(function() return a.member:isDead() end,true) then G.arrival=nil; return end
            if a.remaining%30~=0 then return end
            local dx,dy=a.member:getX()-a.player:getX(),a.member:getY()-a.player:getY()
            if a.member:getZ()==a.player:getZ() and dx*dx+dy*dy<=9 then
                local ok,played=pcall(function() return M.DialogueTiers.Play("arrival",a.stage,a.pair,{clearExisting=false,startDelayTicks=30}) end)
                if ok and played then G.arrival=nil; print("[TDDUP HF94 R10 RadioArrival] reunion dialogue queued") end
            end
        end
        function G.OnTick()
            if G.pending and G.pending.profile then
                local p=G.pending
                if p.ticks then p.ticks=p.ticks-1; if p.ticks<=0 then
                    local ok,err=pcall(radioProfileTick,p)
                    if not ok then endRadio("arrival_error:"..tostring(err),getPlayer0()) end
                end end
            else
            if G.pending and G.pending.ticks then
                G.pending.ticks = (tonumber(G.pending.ticks) or 0) - 1
                if G.pending.ticks <= 0 then
                    local kind, stage, placed = G.pending.kind, G.pending.stage, G.pending.placed
                    G.pending.ticks = nil
                    if kind == "radio" then
                        G.pending = nil
                        local ok, reason = G.CanStartRadio(getPlayer0(),stage,placed)
                        if ok then
                            sayRadio(getPlayer0(), "I hear you. I'm nearby. Let's meet.", "Incoming")
                            G.OpenCreator(kind, stage)
                        else
                            local store = getStore()
                            store.status = "failed"
                            store.failedReason = reason
                            transmit(STORE_KEY)
                            print("[TDDUPMoodArcRadio] contact cancelled: " .. tostring(reason))
                        end
                    else
                        G.OpenCreator(kind, stage)
                    end
                end
            end
            end
            if G.arrival then
                local ok,err=pcall(arrivalTick)
                if not ok then G.arrival=nil; print("[TDDUP HF94 R10 RadioArrival] reunion watcher stopped: "..tostring(err)) end
            end
            if not (G.pending and G.pending.ticks) and not G.arrival and G.__tickRegistered == true
                and Events and Events.OnTick and Events.OnTick.Remove then
                pcall(function() Events.OnTick.Remove(G.OnTick) end)
                G.__tickRegistered = false
            end
        end

        function G.EnsurePendingTick()
            if G.__tickRegistered == true then return true end
            if not (Events and Events.OnTick) then return false end
            Events.OnTick.Add(G.OnTick)
            G.__tickRegistered = true
            return true
        end
        
        if Events and Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function()
            -- Menu entry ends the current world session; no in-memory countdown or
            -- creator draft should block a fresh save. Never clear the persisted roster.
            G.pending=nil
            G.arrival=nil
            G.radioMenuLast={}
            if G.__tickRegistered and Events.OnTick and Events.OnTick.Remove then
                pcall(function() Events.OnTick.Remove(G.OnTick) end)
                G.__tickRegistered=false
            end
        end) end
        function G.OnGameStart()
            G.GetSandbox()
            G.ScheduleStartCreator()
            G.newGameSeen = false
            G.radioMenuLast={}
            G.RadioMenuLog("READY worldContext="..tostring(G.__worldContextRegistered==true).." inventoryContext="..tostring(G.__inventoryContextRegistered==true))
            G.RadioMenuEligibility(getPlayer0(),"game_start")
        end
        if Events and Events.OnNewGame and not G.__newGameRegistered then
            Events.OnNewGame.Add(function() G.newGameSeen = true end)
            G.__newGameRegistered = true
        end
        
        function G.PrintStatus()
            local store = getStore()
            local player = getPlayer0()
            local canRadio, radioReason, radioStage = G.CanStartRadio(player)
            local pair, pairSource = M.GetActivePairRecordFlexible and M.GetActivePairRecordFlexible() or nil, "none"
            if type(pair) == "table" then
                local _, source = M.GetActivePairRecordFlexible()
                pairSource = source
            end
            print("[TDDUPMoodArcStartGate] version=" .. tostring(G.VERSION)
                .. " startStage=" .. tostring(G.GetStartStage())
                .. " radioStage=" .. tostring(G.GetRadioStage())
                .. " radioEnabled=" .. tostring(G.RadioEnabled())
                .. " canRadio=" .. tostring(canRadio)
                .. " radioReason=" .. tostring(radioReason)
                .. " storeStatus=" .. tostring(store.status)
                .. " pairSource=" .. tostring(pairSource)
                .. " petNamesUnlock=" .. tostring(M.GetPetNameUnlockStage()))
            if pair then
                print("[TDDUPMoodArcStartGate] pair=" .. tostring(pair.pairId)
                    .. " stage=" .. tostring(pair.relationshipStage or pair.stage or pair.relationship)
                    .. " A=" .. tostring(pair.spouseAName)
                    .. " B=" .. tostring(pair.spouseBName))
            end
            return {
                version = G.VERSION,
                startStage = G.GetStartStage(),
                radioStage = G.GetRadioStage(),
                canRadio = canRadio,
                radioReason = radioReason,
                storeStatus = store.status,
                pair = pair
            }
        end
        
        function TDDUP_MoodArc_StartGate_Status()
            return G.PrintStatus()
        end


        function TDDUP_MoodArc_SpawnVisibility_Status()
            local member = nil
            if WolfCompanion and type(WolfCompanion.members) == "table" then
                for i = #WolfCompanion.members, 1, -1 do
                    local candidate = WolfCompanion.members[i]
                    if candidate and candidate.getModData then
                        local md = candidate:getModData()
                        if md and md.wolfCompanionOriginalPlayer ~= true then
                            member = candidate
                            break
                        end
                    end
                end
            end

            if not member then
                print("[TDDUPMoodArcSpawnVisibility] member=false")
                return { member = false }
            end

            local md = member:getModData()
            local invisible, culled, alpha, targetAlpha, activeModel, addedModel, square = nil, nil, nil, nil, nil, nil, nil
            pcall(function() if member.isInvisible then invisible = member:isInvisible() end end)
            pcall(function() if member.isSceneCulled then culled = member:isSceneCulled() end end)
            pcall(function() if member.getAlpha then alpha = member:getAlpha() end end)
            pcall(function() if member.getTargetAlpha then targetAlpha = member:getTargetAlpha() end end)
            pcall(function() if member.hasActiveModel then activeModel = member:hasActiveModel() end end)
            pcall(function() if member.isAddedToModelManager then addedModel = member:isAddedToModelManager() end end)
            pcall(function()
                local sq = member.getSquare and member:getSquare() or nil
                if sq then square = tostring(sq:getX()) .. "," .. tostring(sq:getY()) .. "," .. tostring(sq:getZ()) end
            end)

            local stage = md and (md.TDDUPMoodArcRelationshipStage or md.relationshipStage) or nil
            print("[TDDUPMoodArcSpawnVisibility] member=true"
                .. " stage=" .. tostring(stage)
                .. " invisible=" .. tostring(invisible)
                .. " sceneCulled=" .. tostring(culled)
                .. " alpha=" .. tostring(alpha)
                .. " targetAlpha=" .. tostring(targetAlpha)
                .. " activeModel=" .. tostring(activeModel)
                .. " addedToModelManager=" .. tostring(addedModel)
                .. " square=" .. tostring(square)
                .. " frameworkAdopted=" .. tostring(md and md.wolfCompanionFrameworkAdopted == true))
            return {
                member = true,
                stage = stage,
                invisible = invisible,
                sceneCulled = culled,
                alpha = alpha,
                targetAlpha = targetAlpha,
                activeModel = activeModel,
                addedToModelManager = addedModel,
                square = square,
                frameworkAdopted = md and md.wolfCompanionFrameworkAdopted == true or false
            }
        end
        
        function TDDUP_RelationshipRadio_Call(stage)
            return G.StartRadio(stage)
        end
        
        function TDDUP_MoodArc_SetStage(stage)
            local player = getPlayer0()
            local partner = M.GetActiveSpouse and M.GetActiveSpouse() or nil
            if not player or not partner then
                print("[TDDUPMoodArcStartGate] SetStage failed missing active player/partner")
                return false
            end
            M.ApplyRelationshipStageBothWays(player, partner, stage, "console_set_stage")
            local pair = M.GetActivePairRecordFlexible and M.GetActivePairRecordFlexible() or nil
            if pair then
                pair.relationshipStage = M.NormalizeStage(stage)
                pair.stage = pair.relationshipStage
                pair.relationship = pair.relationshipStage
            end
            print("[TDDUPMoodArcStartGate] stage set " .. tostring(stage))
            return true
        end
        
        -- Register with the companion creator without taking ownership of it.
        WolfCompanion = WolfCompanion or {}
        if not G.creatorHookRegistered then
            local previousCreated = WolfCompanion.onCompanionCreated
            WolfCompanion.onCompanionCreated = function(member, id, source)
                if previousCreated then pcall(function() previousCreated(member, id, source) end) end
                G.OnCompanionCreated(member, id, source)
            end
        
            local previousCancelled = WolfCompanion.onCompanionCreatorCancelled
            WolfCompanion.onCompanionCreatorCancelled = function(source)
                if previousCancelled then pcall(function() previousCancelled(source) end) end
                G.OnCreatorCancelled(source)
            end
        
            G.creatorHookRegistered = true
        end
        
        if Events and Events.OnGameStart and not G.__gameStartRegistered then
            Events.OnGameStart.Add(G.OnGameStart)
            G.__gameStartRegistered = true
        end
        if Events and Events.OnFillWorldObjectContextMenu and not G.__worldContextRegistered then
            Events.OnFillWorldObjectContextMenu.Add(G.OnFillWorldObjectContextMenu)
            G.__worldContextRegistered = true
        end
        
        if Events and Events.OnFillInventoryObjectContextMenu and not G.__inventoryContextRegistered then
            Events.OnFillInventoryObjectContextMenu.Add(G.OnFillInventoryObjectContextMenu)
            G.__inventoryContextRegistered=true
        end
        G.RadioMenuLog("loaded "..G.VERSION.." worldContext="..tostring(G.__worldContextRegistered==true).." inventoryContext="..tostring(G.__inventoryContextRegistered==true))
        return G
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 004: TDDUP_MoodArc_StartRadioGate.lua =====

-- ===== BEGIN ABSORBED SOURCE 005: ZZZZ_TDDUP_MoodArc_PetNameGate.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- TDDUP Mood Arc - relationship-gated pet names
        -- Pet names stay first-name-only until Lover/Spouse (or Spouse-only, by sandbox).
        
        pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_Core")
        pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_StageHelpers")
        pcall(require, "WolfBond/WolfBond_PairedDialogue")
        pcall(require, "WolfBond/WolfBond_AddressBook")
        
        TDDUP = TDDUP or {}
        TDDUP.MoodArc = TDDUP.MoodArc or {}
        TDDUP.MoodArc.PetNameGate = TDDUP.MoodArc.PetNameGate or {}
        
        local M = TDDUP.MoodArc
        local P = M.PetNameGate
        P.VERSION = "0.2-lover-spouse-pet-name-gate"
        
        local function safe(label, fn, fallback)
            local ok, a, b, c = pcall(fn)
            if ok then
                if a == nil then return fallback, b, c end
                return a, b, c
            end
            print("[TDDUPMoodArcPetNames] " .. tostring(label) .. " failed: " .. tostring(a))
            return fallback
        end
        
        local function firstName(name)
            name = tostring(name or "there")
            return name:match("^(%S+)") or name
        end
        
        local function partnerFirstFromPair(pairRecord, speakerRole)
            if not pairRecord then return "there" end
            if speakerRole == "spouseB" or speakerRole == "B" then return firstName(pairRecord.spouseAName) end
            return firstName(pairRecord.spouseBName)
        end
        
        local function getStage(pairRecord)
            if pairRecord and (pairRecord.relationshipStage or pairRecord.stage or pairRecord.relationship) then
                return M.NormalizeStage(pairRecord.relationshipStage or pairRecord.stage or pairRecord.relationship)
            end
            local player = (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer()) or nil
            local spouse = M.GetActiveSpouse and M.GetActiveSpouse() or nil
            if player and spouse and M.GetPairStage then
                local s = M.GetPairStage(player, spouse)
                if s and s ~= "none" then return s end
            end
            return "none"
        end
        
        function P.PetNamesAllowed(pairRecord)
            local stage = getStage(pairRecord)
            local min = M.GetPetNameUnlockStage and M.GetPetNameUnlockStage() or "lover"
            return M.IsStageAtLeast and M.IsStageAtLeast(stage, min), stage, min
        end
        
        local function currentPairFor(member)
            if M.GetActivePairRecordFlexible then
                local pair = M.GetActivePairRecordFlexible()
                if pair then return pair end
            end
            if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord then
                return safe("activePair", function() return WolfBond.BondIdentity.getActivePairRecord() end, nil)
            end
            return nil
        end
        
        function P.OpenEditor(pairRecord, member, playerIndex)
            pairRecord = pairRecord or currentPairFor(member)
            if not pairRecord then
                print("[TDDUPMoodArcPetNames] editor unavailable: missing relationship pair")
                return false, "missing_pair"
            end
        
            local allowed, stage, min = P.PetNamesAllowed(pairRecord)
            if not allowed then
                print("[TDDUPMoodArcPetNames] pet names locked stage=" .. tostring(stage) .. " minimum=" .. tostring(min))
                return false, "locked"
            end
        
            if not WolfBondPetNamesWindow or not WolfBond or not WolfBond.PetNames then
                print("[TDDUPMoodArcPetNames] editor unavailable: WolfBondPetNamesWindow missing")
                return false, "editor_missing"
            end
        
            local playerObj = (getSpecificPlayer and getSpecificPlayer(playerIndex or 0)) or (getPlayer and getPlayer()) or nil
            local playerRole = "spouseA"
            if playerObj and WolfBond and WolfBond.getCharacterKey then
                local key = safe("playerKey", function() return WolfBond.getCharacterKey(playerObj) end, nil)
                if key and tostring(key) == tostring(pairRecord.spouseBKey) then playerRole = "spouseB" end
            end
            local spouseRole = playerRole == "spouseA" and "spouseB" or "spouseA"
        
            local function titleFor(role)
                local speaker = role == "spouseB" and firstName(pairRecord.spouseBName) or firstName(pairRecord.spouseAName)
                local target = role == "spouseB" and firstName(pairRecord.spouseAName) or firstName(pairRecord.spouseBName)
                return tostring(speaker) .. " calls " .. tostring(target)
            end
        
            local x, y = 100, 100
            pcall(function()
                x = math.max(20, math.floor((getCore():getScreenWidth() - 600) / 2))
                y = math.max(20, math.floor((getCore():getScreenHeight() - 330) / 2))
            end)
        
            if WolfBond.PetNames._window and WolfBond.PetNames._window.removeFromUIManager then
                pcall(function() WolfBond.PetNames._window:removeFromUIManager() end)
            end
        
            local win = WolfBondPetNamesWindow:new(x, y, 600, 330, {
                playerIndex = playerIndex or 0,
                member = member,
                pairRecord = pairRecord,
                playerRole = playerRole,
                spouseRole = spouseRole,
                leftNames = WolfBond.PetNames.getNames and WolfBond.PetNames.getNames(pairRecord, playerRole) or {},
                rightNames = WolfBond.PetNames.getNames and WolfBond.PetNames.getNames(pairRecord, spouseRole) or {},
                leftTitle = titleFor(playerRole),
                rightTitle = titleFor(spouseRole)
            })
            win:initialise()
            win:instantiate()
            win:addToUIManager()
            win:setVisible(true)
            win:bringToTop()
            WolfBond.PetNames._window = win
            return true, "opened"
        end
        
        function P.Install()
            if not WolfBond or not WolfBond.PetNames then return false, "pet_names_missing" end
            local PN = WolfBond.PetNames
        
            if PN.choosePartnerAddress and PN.__TDDUPMoodArcGateWrapped ~= true then
                local rawChoose = PN.choosePartnerAddress
                PN.choosePartnerAddress = function(pairRecord, speakerRole, category)
                    local allowed = P.PetNamesAllowed(pairRecord)
                    if allowed ~= true then return partnerFirstFromPair(pairRecord, speakerRole) end
                    return rawChoose(pairRecord, speakerRole, category)
                end
                PN.__TDDUPMoodArcGateWrapped = true
            end
        
            PN.addContextOptions = function(sub, member, playerIndex)
                if not sub or not sub.addOption then return nil end
                local pair = currentPairFor(member)
                local allowed, stage, min = P.PetNamesAllowed(pair)
                if allowed then
                    sub:addOption("Edit relationship names", { pair = pair, member = member, playerIndex = playerIndex or 0 }, function(data)
                        P.OpenEditor(data and data.pair, data and data.member, data and data.playerIndex or playerIndex)
                    end)
                else
                    local opt = sub:addOption("Pet names unlock at " .. tostring(M.StageLabel(min)), nil, function() end)
                    if opt then opt.notAvailable = true end
                end
            end
        
            print("[TDDUPMoodArcPetNames] installed " .. tostring(P.VERSION) .. " minimum=" .. tostring(M.GetPetNameUnlockStage and M.GetPetNameUnlockStage() or "lover"))
            return true, "installed"
        end
        
        function TDDUP_MoodArc_PetNames_Status()
            local pair = currentPairFor()
            local allowed, stage, min = P.PetNamesAllowed(pair)
            print("[TDDUPMoodArcPetNames] allowed=" .. tostring(allowed)
                .. " stage=" .. tostring(stage)
                .. " minimum=" .. tostring(min)
                .. " pair=" .. tostring(pair and pair.pairId))
            return { allowed = allowed, stage = stage, minimum = min, pair = pair }
        end
        
        P.Install()
        if Events and Events.OnGameStart and not P.__gameStartRegistered then
            Events.OnGameStart.Add(function() pcall(P.Install) end)
            P.__gameStartRegistered = true
        end
        
        return P
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 005: ZZZZ_TDDUP_MoodArc_PetNameGate.lua =====

-- ===== BEGIN ABSORBED SOURCE 006: ZZZZZZ_TDDUP_MoodArc_ThreatDialogueSurfaceHotfix.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- TDDUP MoodArc v0.2c Threat Dialogue Surface Hotfix
        -- Purpose:
        --   FamilyCore threat/direction callouts must use the selected TDDUP dialogue
        --   surface and must not fall back to vanilla actor:Say() unless the player has
        --   explicitly selected Floating mode through the PairedDialogue system.
        --
        -- Safety:
        --   UI/dialogue only. No pathing, combat, animation, timed-action, inventory,
        --   model, or order ownership.
        
        TDDUP = TDDUP or {}
        TDDUP.MoodArc = TDDUP.MoodArc or {}
        TDDUP.MoodArc.ThreatDialogueSurfaceHotfix = TDDUP.MoodArc.ThreatDialogueSurfaceHotfix or {}
        local Hotfix = TDDUP.MoodArc.ThreatDialogueSurfaceHotfix
        Hotfix.version = "0.2c-relationship-options-threat-surface-lock"
        Hotfix.debug = false
        
        local function safe(label, fn, fallback)
            local ok, a, b, c = pcall(fn)
            if ok then
                if a == nil then return fallback, b, c end
                return a, b, c
            end
            if Hotfix.debug == true then
                print("[TDDUPMoodArcThreatSurface] " .. tostring(label) .. " failed: " .. tostring(a))
            end
            return fallback
        end
        
        local function n(value, fallback)
            local v = tonumber(value)
            if v ~= nil then return v end
            return fallback or 0
        end
        
        local function normalizeMode(mode)
            mode = string.lower(tostring(mode or ""))
            if mode == "portrait" or mode == "portraits" or mode == "facechat" or mode == "face_chat" or mode == "3" then return "portrait" end
            if mode == "subtitle" or mode == "subtitles" or mode == "rail" or mode == "chatterbox" or mode == "2" then return "subtitle" end
            if mode == "floating" or mode == "float" or mode == "overhead" or mode == "say" or mode == "1" then return "floating" end
            return nil
        end
        
        local function selectedMode()
            if TDDUP and TDDUP.DialogueSurfaceGuard and type(TDDUP.DialogueSurfaceGuard.getSelectedMode) == "function" then
                local mode = safe("DialogueSurfaceGuard.getSelectedMode", function() return TDDUP.DialogueSurfaceGuard.getSelectedMode() end, nil)
                mode = normalizeMode(mode)
                if mode then return mode end
            end
            if WolfBond and WolfBond.DialogueOptions and type(WolfBond.DialogueOptions.getDisplayMode) == "function" then
                local mode = safe("DialogueOptions.getDisplayMode", function() return WolfBond.DialogueOptions.getDisplayMode() end, nil)
                mode = normalizeMode(mode)
                if mode then return mode end
            end
            if WolfBond and WolfBond.PairedDialogue and type(WolfBond.PairedDialogue.getSurfaceMode) == "function" then
                local mode = safe("PairedDialogue.getSurfaceMode", function() return WolfBond.PairedDialogue.getSurfaceMode() end, nil)
                mode = normalizeMode(mode)
                if mode then return mode end
            end
            if WolfBond and WolfBond.Config then
                local mode = normalizeMode(WolfBond.Config.pairedDialogueDisplayMode)
                if mode then return mode end
            end
            return "portrait"
        end
        
        local function getActivePlayerSafe()
            if getSpecificPlayer then
                local p = safe("getSpecificPlayer", function() return getSpecificPlayer(0) end, nil)
                if p then return p end
            end
            if getPlayer then
                return safe("getPlayer", function() return getPlayer() end, nil)
            end
            return nil
        end
        
        local function sameCharacter(a, b)
            if not a or not b then return false end
            if a == b then return true end
            if WolfBond and type(WolfBond.sameCharacter) == "function" then
                local ok = safe("WolfBond.sameCharacter", function() return WolfBond.sameCharacter(a, b) end, false)
                if ok == true then return true end
            end
            local aid = a.getOnlineID and safe("a.getOnlineID", function() return a:getOnlineID() end, nil) or nil
            local bid = b.getOnlineID and safe("b.getOnlineID", function() return b:getOnlineID() end, nil) or nil
            if aid ~= nil and bid ~= nil and tostring(aid) == tostring(bid) then return true end
            return tostring(a) == tostring(b)
        end
        
        local function resolveThreatSpeaker(preferredRole)
            preferredRole = tostring(preferredRole or "spouseB")
            local active = getActivePlayerSafe()
            local PD = WolfBond and WolfBond.PairedDialogue or nil
            local pair = nil
        
            if WolfBond and WolfBond.BondIdentity and type(WolfBond.BondIdentity.getActivePairRecord) == "function" then
                pair = safe("BondIdentity.getActivePairRecord", function() return WolfBond.BondIdentity.getActivePairRecord() end, nil)
            end
        
            if pair and PD and type(PD.resolveSpeaker) == "function" then
                for _, role in ipairs({ preferredRole, "spouseB", "spouseA" }) do
                    local speaker = safe("PairedDialogue.resolveSpeaker." .. tostring(role), function() return PD.resolveSpeaker(pair, role) end, nil)
                    if speaker and not sameCharacter(speaker, active) then return speaker, role, pair end
                end
                local speaker = safe("PairedDialogue.resolveSpeaker.preferredAny", function() return PD.resolveSpeaker(pair, preferredRole) end, nil)
                if speaker then return speaker, preferredRole, pair end
            end
        
            -- Do not make threat callouts look like the player is speaking if spouse
            -- resolution is unavailable. The line can be skipped and retried later.
            return nil, preferredRole, pair
        end
        
        local function shouldCallout(Threat, state, force)
            if force == true then return true, "forced" end
            if not state or not state.line then return false, "no_line" end
        
            local tick = n(Threat.tick, 0)
            local since = tick - n(Threat.lastCalloutTick, -999999)
            local cfg = WolfBond and WolfBond.Config or {}
            local cooldown = n(cfg.threatCalloutCooldownTicks, 1500)
            local urgentCooldown = n(cfg.threatCalloutUrgentCooldownTicks, 420)
            local newEntryCooldown = n(cfg.threatMemoryNewEntryCooldownTicks, 240)
        
            if state.calloutKind == "clear" then
                if since >= urgentCooldown then return true, "clear_grace_elapsed" end
                return false, "clear_cooldown"
            end
        
            if n(state.count, 0) <= 0 then return false, "no_threat" end
        
            if state.calloutKind == "new_entry" then
                if since >= newEntryCooldown then return true, "new_entry" end
                return false, "new_entry_cooldown"
            end
        
            if state.calloutKind == "initial" then
                if since >= math.min(cooldown, 900) then return true, "initial" end
                return false, "initial_cooldown"
            end
        
            return false, "tracked_silent"
        end
        
        local function recordThreatEmotion(state)
            if not state or n(state.count, 0) <= 0 then return end
            if not (WolfBond and WolfBond.FamilyEmotionHub and type(WolfBond.FamilyEmotionHub.RecordConcern) == "function") then return end
            local snapshot = nil
            if WolfBond.FamilyStateHub and type(WolfBond.FamilyStateHub.GetSnapshot) == "function" then
                snapshot = safe("FamilyStateHub.GetSnapshot", function() return WolfBond.FamilyStateHub.GetSnapshot() end, nil)
            end
            safe("FamilyEmotionHub.RecordConcern", function()
                return WolfBond.FamilyEmotionHub.RecordConcern(snapshot, {
                    primary = "danger",
                    reason = "threat_callout_" .. tostring(state.rangeKey or "nearby"),
                    targetRole = "pair",
                    threat = {
                        count = state.count,
                        countPhrase = state.countPhrase,
                        range = state.rangeKey,
                        direction = state.directionKey,
                        sense = state.sensePhrase,
                        severity = state.severity,
                    }
                })
            end, nil)
        end
        
        function Hotfix.install()
            if not (WolfBond and WolfBond.FamilyThreatAwareness) then return false, "threat_module_missing" end
            local Threat = WolfBond.FamilyThreatAwareness
            if Threat.__TDDUPMoodArcThreatSurfaceHotfix == Hotfix.version then return true, "already_installed" end
        
            Threat.__TDDUPMoodArcThreatSurfaceRawSayCallout = Threat.SayCallout
        
            Threat.SayCallout = function(state, force)
                state = state or Threat.lastState
                if not state or not state.line then return false, "no_line" end
        
                local ok, reason = shouldCallout(Threat, state, force)
                if not ok then return false, reason end
        
                local mode = selectedMode()
                local PD = WolfBond and WolfBond.PairedDialogue or nil
                if mode ~= "floating" and PD then
                    PD.overhead = {}
                    if WolfBond and WolfBond.Config then
                        WolfBond.Config.pairedDialogueUseCustomForActive = false
                        WolfBond.Config.pairedDialogueDisplayMode = mode
                    end
                end
        
                local speaker, role = resolveThreatSpeaker(state.speakerRole or "spouseB")
                if not speaker then return false, "spouse_speaker_unresolved_no_player_say_fallback" end
                if not (PD and type(PD.say) == "function") then return false, "paired_dialogue_missing_no_player_say_fallback" end
        
                local said, displayReason = safe("PairedDialogue.say.threat", function()
                    return PD.say(speaker, tostring(state.line), role or "spouseB")
                end, false)
        
                if said ~= true then
                    return false, tostring(displayReason or "paired_dialogue_failed_no_player_say_fallback")
                end
        
                local report = TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
                report("[TDDUP HF94 R5 DirectionalThreat] kind=" .. tostring(state.calloutKind)
                    .. " count=" .. tostring(state.count) .. " line=" .. tostring(state.line))
                Threat.lastCalloutTick = n(Threat.tick, 0)
                Threat.lastSignature = state.signature
                Threat.lastSeverity = n(state.severity, 0)
                recordThreatEmotion(state)
        
                if WolfBond and WolfBond.Config and (WolfBond.Config.threatCalloutsDebug == true or Threat.debugLines == true) then
                    print("[TDDUPMoodArcThreatSurface] callout line=" .. tostring(state.line)
                        .. " mode=" .. tostring(mode)
                        .. " role=" .. tostring(role)
                        .. " display=" .. tostring(displayReason)
                        .. " reason=" .. tostring(reason))
                end
                return true, tostring(displayReason or "paired_dialogue")
            end
        
            Threat.__TDDUPMoodArcThreatSurfaceHotfix = Hotfix.version
            print("[TDDUPMoodArcThreatSurface] installed " .. tostring(Hotfix.version)
                .. " threatVersion=" .. tostring(Threat.version)
                .. " mode=" .. tostring(selectedMode()))
            return true, "installed"
        end
        
        function TDDUP_MoodArc_ThreatSurface_Status()
            local ok, reason = Hotfix.install()
            local mode = selectedMode()
            local installed = WolfBond and WolfBond.FamilyThreatAwareness and WolfBond.FamilyThreatAwareness.__TDDUPMoodArcThreatSurfaceHotfix or "false"
            local pdVersion = WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.version or "missing"
            print("[TDDUPMoodArcThreatSurfaceStatus]"
                .. " ok=" .. tostring(ok)
                .. " reason=" .. tostring(reason)
                .. " version=" .. tostring(installed)
                .. " mode=" .. tostring(mode)
                .. " pairedVersion=" .. tostring(pdVersion))
        end
        
        local function installLater()
            Hotfix.install()
        end
        
        if Events then
            if Events.OnGameBoot then Events.OnGameBoot.Add(installLater) end
            if Events.OnGameStart then Events.OnGameStart.Add(installLater) end
            if Events.OnCreatePlayer then Events.OnCreatePlayer.Add(installLater) end
        end
        
        installLater()
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 006: ZZZZZZ_TDDUP_MoodArc_ThreatDialogueSurfaceHotfix.lua =====

