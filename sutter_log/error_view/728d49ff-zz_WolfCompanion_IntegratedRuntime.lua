-- TDDUP HF24 WolfCompanion integrated late runtime
-- HF24 mechanical consolidation: original auto-load chunks are wrapped independently
-- so top-level locals/returns remain isolated while execution order is preserved.
-- Do not split this file back into Z/ZZZ hotfix filenames.

-- ===== BEGIN ABSORBED SOURCE 004: ZZZZZ_WC_FrameworkBridge.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- TDDUPMarriageCompanion -> TDDUPCompanionCombatCore adoption bridge
        -- Keeps TDDUP spouse creation/identity as the source of truth, then hands the live IsoPlayer shell to the NPC framework.
        -- 0.1.18 adds legacy-save protection: restored pre-framework spouses are not auto-converted until the player approves them.
        
        WolfCompanion = WolfCompanion or {}
        WolfCompanion.FrameworkBridge = WolfCompanion.FrameworkBridge or {}
        
        local Bridge = WolfCompanion.FrameworkBridge
        
        Bridge.loaded = true
        Bridge.version = "0.1.18-legacy-migration-prompt"
        Bridge.pending = Bridge.pending or {}
        Bridge.legacyCandidates = Bridge.legacyCandidates or {}
        Bridge.tick = Bridge.tick or 0
        Bridge.debug = Bridge.debug or false
        Bridge.migrationStoreKey = "WolfCompanion_FrameworkAdoptionMigration"
        
        local function log(msg)
            if Bridge.debug == true or (WolfCompanion and WolfCompanion.debug == true) then
                print("WolfCompanion_FrameworkBridge: " .. tostring(msg))
            end
        end
        
        local function safe(label, fn)
            local ok, a, b, c = pcall(fn)
            if not ok then
                print("WolfCompanion_FrameworkBridge ERROR [" .. tostring(label) .. "]: " .. tostring(a))
                return false, nil
            end
            return true, a, b, c
        end
        
        function Bridge.frameworkAvailable()
            return TDDUPCompanionCore ~= nil and type(TDDUPCompanionCore.AdoptIsoPlayer) == "function"
        end
        
        function Bridge.frameworkOwnsBody(character)
            if not character or not character.getModData then return false end
            local md = character:getModData()
            return md ~= nil and (
                md.wolfCompanionFrameworkAdopted == true
                or md.wolfCompanionFrameworkActor == true
                or md.TDDUP_AdoptedExternalSpouse == true
                or md.TDDUP_FrameworkOwnsAI == true
            )
        end
        
        local function memberId(character)
            if not character or not character.getModData then return tostring(character) end
            local md = character:getModData()
            if md then
                return tostring(md.wolfCompanionId or md.TDDUP_UUID or md.tddupCompanionId or character)
            end
            return tostring(character)
        end
        
        Bridge.memberId = memberId
        
        local function normalizeOrder(order)
            order = tostring(order or "follow"):lower()
            if order == "guardposition" or order == "guard_position" or order == "guard" then return "guard" end
            if order == "stayhere" or order == "hold" or order == "stop" then return "stay" end
            if order == "relax" then return "stay" end -- legacy save migration
            if order == "stay" then return "stay" end
            return "follow"
        end
        
        Bridge.normalizeOrder = normalizeOrder
        
        local function inferOrder(character, fallback)
            local md = character and character.getModData and character:getModData() or nil
            if not md then return normalizeOrder(fallback or "follow") end
        
            if md.wolfCompanionRelaxActive == true or md.wolfCompanionCommand == "relax" then return "stay" end -- legacy save migration
            if md.wolfCompanionGuardPositionActive == true or md.wolfCompanionCommand == "guardposition" then return "guard" end
            if md.wolfCompanionStayMode == true or md.wolfCompanionCommand == "stay" then return "stay" end
            if md.wolfCompanionCommand == "follow" or md.roamFollow ~= nil then return "follow" end
        
            return normalizeOrder(fallback or md.wolfCompanionFrameworkRequestedOrder or "follow")
        end
        
        Bridge.inferOrder = inferOrder
        
        function Bridge.getMigrationStore()
            if not ModData or not ModData.getOrCreate then
                Bridge._fallbackMigrationStore = Bridge._fallbackMigrationStore or {
                    approvedIds = {},
                    declinedIds = {},
                    promptCount = 0,
                    version = Bridge.version
                }
                return Bridge._fallbackMigrationStore
            end
        
            local data = ModData.getOrCreate(Bridge.migrationStoreKey)
            data.version = data.version or Bridge.version
            data.approvedIds = data.approvedIds or {}
            data.declinedIds = data.declinedIds or {}
            data.promptCount = tonumber(data.promptCount or 0) or 0
            return data
        end
        
        function Bridge.transmitMigrationStore()
            if ModData and ModData.transmit then
                pcall(function() ModData.transmit(Bridge.migrationStoreKey) end)
            end
        end
        
        function Bridge.isAdoptableSpouse(character)
            if not character or not character.getModData then return false end
            if WolfCompanion.isActiveLocalPlayer and WolfCompanion.isActiveLocalPlayer(character) == true then return false end
        
            local md = character:getModData()
            if not md then return false end
            if md.wolfCompanionOriginalPlayer == true then return false end
            if md.wolfCompanionMember ~= true and md.wolfCompanionId == nil then return false end
            if md.wolfCompanionVanillaDeathSuspected == true then return false end
            return true
        end
        
        function Bridge.isMigrationApproved(character)
            if not Bridge.isAdoptableSpouse(character) then return false end
        
            local md = character:getModData()
            if md.wolfCompanionFrameworkMigrationApproved == true then return true end
            if md.wolfCompanionFrameworkAdopted == true then return true end
            if md.TDDUP_AdoptedExternalSpouse == true then return true end
            if md.TDDUP_FrameworkOwnsAI == true then return true end
        
            local id = memberId(character)
            local store = Bridge.getMigrationStore()
            if store and store.approvedIds and store.approvedIds[id] == true then
                md.wolfCompanionFrameworkMigrationApproved = true
                return true
            end
        
            return false
        end
        
        function Bridge.isMigrationDeclined(character)
            if not Bridge.isAdoptableSpouse(character) then return false end
            local md = character:getModData()
            if md.wolfCompanionFrameworkMigrationDeclined == true then return true end
        
            local store = Bridge.getMigrationStore()
            local id = memberId(character)
            return store and store.declinedIds and store.declinedIds[id] == true
        end
        
        function Bridge.approveLegacyAdoption(character, source)
            if not Bridge.isAdoptableSpouse(character) then return false end
            local md = character:getModData()
            local id = memberId(character)
            local store = Bridge.getMigrationStore()
        
            md.wolfCompanionFrameworkMigrationApproved = true
            md.wolfCompanionFrameworkMigrationDeclined = false
            md.wolfCompanionFrameworkMigrationSource = tostring(source or "legacy_prompt")
            md.wolfCompanionFrameworkRequestedOrder = inferOrder(character, "follow")
        
            if store then
                store.approvedIds = store.approvedIds or {}
                store.declinedIds = store.declinedIds or {}
                store.approvedIds[id] = true
                store.declinedIds[id] = nil
                store.selectedId = id
                store.lastApprovedId = id
                store.lastApprovedSource = tostring(source or "legacy_prompt")
                store.version = Bridge.version
            end
        
            Bridge.transmitMigrationStore()
            return true
        end
        
        function Bridge.declineLegacyAdoption(character, source)
            if not Bridge.isAdoptableSpouse(character) then return false end
            local md = character:getModData()
            local id = memberId(character)
            local store = Bridge.getMigrationStore()
        
            md.wolfCompanionFrameworkMigrationDeclined = true
            md.wolfCompanionFrameworkMigrationApproved = false
            md.wolfCompanionFrameworkMigrationSource = tostring(source or "legacy_prompt_declined")
        
            if store then
                store.approvedIds = store.approvedIds or {}
                store.declinedIds = store.declinedIds or {}
                store.declinedIds[id] = true
                store.approvedIds[id] = nil
                store.lastDeclinedId = id
                store.lastDeclinedSource = tostring(source or "legacy_prompt_declined")
                store.version = Bridge.version
            end
        
            Bridge.transmitMigrationStore()
            return true
        end
        
        function Bridge.shouldAutoAdopt(character, source)
            if not Bridge.isAdoptableSpouse(character) then return false end
        
            local src = tostring(source or "")
            if src:find("onCompanionCreated", 1, true) then return true end
            if src == "creator_accept" or src == "radio_onboarding" or src == "intro_onboarding" then return true end
        
            return Bridge.isMigrationApproved(character)
        end
        
        function Bridge.queueLegacyMigrationCandidate(character, source, order)
            if not Bridge.isAdoptableSpouse(character) then return false end
            if Bridge.isMigrationApproved(character) then return false end
            if Bridge.isMigrationDeclined(character) then return false end
        
            local id = memberId(character)
            Bridge.legacyCandidates[id] = {
                character = character,
                source = tostring(source or "legacy_detected"),
                order = normalizeOrder(order or inferOrder(character, "follow")),
                lastSeenTick = Bridge.tick or 0
            }
        
            local md = character:getModData()
            md.wolfCompanionFrameworkLegacyCandidate = true
            md.wolfCompanionFrameworkPendingAdopt = false
            md.wolfCompanionFrameworkRequestedOrder = Bridge.legacyCandidates[id].order
            md.wolfCompanionFrameworkLastBridgeSource = tostring(source or "legacy_detected")
        
            log("queued legacy spouse for migration prompt: " .. tostring(id) .. " source=" .. tostring(source))
            return true
        end
        
        function Bridge.getLegacyCandidates()
            local out = {}
        
            if WolfCompanion and type(WolfCompanion.members) == "table" then
                for i = 1, #WolfCompanion.members do
                    local member = WolfCompanion.members[i]
                    if Bridge.isAdoptableSpouse(member)
                        and not Bridge.isMigrationApproved(member)
                        and not Bridge.isMigrationDeclined(member) then
                        Bridge.queueLegacyMigrationCandidate(member, "getLegacyCandidates", inferOrder(member, "follow"))
                    end
                end
            end
        
            for id, data in pairs(Bridge.legacyCandidates) do
                local chr = data and data.character or nil
                if Bridge.isAdoptableSpouse(chr)
                    and not Bridge.isMigrationApproved(chr)
                    and not Bridge.isMigrationDeclined(chr) then
                    table.insert(out, {
                        id = id,
                        character = chr,
                        source = data.source or "legacy",
                        order = data.order or inferOrder(chr, "follow")
                    })
                else
                    Bridge.legacyCandidates[id] = nil
                end
            end
        
            table.sort(out, function(a, b)
                return tostring(a.id or "") < tostring(b.id or "")
            end)
        
            return out
        end
        
        function Bridge.markPending(character, source, order)
            if not character then return end
            local key = memberId(character)
            Bridge.pending[key] = {
                character = character,
                source = tostring(source or "pending"),
                order = normalizeOrder(order or inferOrder(character, "follow")),
                attempts = 0
            }
        
            local md = character.getModData and character:getModData() or nil
            if md then
                md.wolfCompanionFrameworkPendingAdopt = true
                md.wolfCompanionFrameworkRequestedOrder = Bridge.pending[key].order
                md.wolfCompanionFrameworkLastBridgeSource = tostring(source or "pending")
            end
        end
        
        function Bridge.adopt(character, source, order)
            if not Bridge.isAdoptableSpouse(character) then return false, "not_adoptable" end
        
            if not Bridge.shouldAutoAdopt(character, source) then
                Bridge.queueLegacyMigrationCandidate(character, source or "adopt_blocked_until_prompt", order or inferOrder(character, "follow"))
                return false, "legacy_migration_prompt_required"
            end
        
            local requestedOrder = normalizeOrder(order or inferOrder(character, "follow"))
            local md = character:getModData()
            md.wolfCompanionFrameworkRequestedOrder = requestedOrder
            md.wolfCompanionFrameworkLastBridgeSource = tostring(source or "adopt")
        
            if not Bridge.frameworkAvailable() then
                Bridge.markPending(character, source or "framework_not_loaded", requestedOrder)
                return false, "framework_not_loaded"
            end
        
            local ok, result, reason = safe("AdoptIsoPlayer", function()
                return TDDUPCompanionCore.AdoptIsoPlayer(0, character, source or "TDDUPMarriageCompanion", {
                    order = requestedOrder,
                    source = source or "TDDUPMarriageCompanion",
                    weaponMode = "melee",
                    skipAutoEquip = false,
                    legacyMigration = md.wolfCompanionFrameworkMigrationApproved == true
                })
            end)
        
            if ok and result ~= false then
                md.wolfCompanionFrameworkPendingAdopt = false
                md.wolfCompanionFrameworkLegacyCandidate = false
                md.wolfCompanionFrameworkAdopted = true
                md.wolfCompanionFrameworkActor = true
                md.wolfCompanionFrameworkLastAdoptResult = tostring(reason or "adopted")
                Bridge.pending[memberId(character)] = nil
                Bridge.legacyCandidates[memberId(character)] = nil
                log("adopted " .. tostring(memberId(character)) .. " order=" .. tostring(requestedOrder))
                return true, reason or "adopted"
            end
        
            md.wolfCompanionFrameworkLastAdoptResult = tostring(reason or result or "failed")
            Bridge.markPending(character, source or "adopt_failed", requestedOrder)
            return false, reason or "adopt_failed"
        end
        
        function Bridge.notifyCommand(character, order, source)
            if not Bridge.isAdoptableSpouse(character) then return false end
            local requestedOrder = normalizeOrder(order or inferOrder(character, "follow"))
            local md = character:getModData()
            md.wolfCompanionFrameworkRequestedOrder = requestedOrder
            md.wolfCompanionFrameworkLastCommandSource = tostring(source or "command")
        
            if not Bridge.shouldAutoAdopt(character, "command:" .. tostring(source or requestedOrder)) then
                Bridge.queueLegacyMigrationCandidate(character, "command_waiting_for_legacy_prompt:" .. tostring(source or requestedOrder), requestedOrder)
                return false
            end
        
            if not Bridge.frameworkAvailable() then
                Bridge.markPending(character, "command:" .. tostring(source or requestedOrder), requestedOrder)
                return false
            end
        
            if TDDUPCompanionCore.state and TDDUPCompanionCore.state.npc == character then
                safe("SetMode", function() TDDUPCompanionCore.SetMode(0, requestedOrder) end)
                return true
            end
        
            return Bridge.adopt(character, "command:" .. tostring(source or requestedOrder), requestedOrder)
        end
        
        function Bridge.scanMembers(source)
            if not WolfCompanion or type(WolfCompanion.members) ~= "table" then return end
            for i = 1, #WolfCompanion.members do
                local member = WolfCompanion.members[i]
                if Bridge.isAdoptableSpouse(member) then
                    local md = member:getModData()
                    if md and md.wolfCompanionFrameworkAdopted ~= true then
                        if Bridge.shouldAutoAdopt(member, source or "scan") then
                            Bridge.adopt(member, source or "scan", inferOrder(member, "follow"))
                        else
                            Bridge.queueLegacyMigrationCandidate(member, source or "scan", inferOrder(member, "follow"))
                        end
                    elseif md then
                        local order = inferOrder(member, md.wolfCompanionFrameworkRequestedOrder or "follow")
                        if order ~= md.wolfCompanionFrameworkRequestedOrder then
                            Bridge.notifyCommand(member, order, "scan_order_change")
                        end
                    end
                end
            end
        end
        
        function Bridge.onPulse()
        
            for key, data in pairs(Bridge.pending) do
                if data and data.character and Bridge.isAdoptableSpouse(data.character) then
                    data.attempts = (tonumber(data.attempts or 0) or 0) + 1
                    if Bridge.shouldAutoAdopt(data.character, data.source or "pending_retry") then
                        Bridge.adopt(data.character, data.source or "pending_retry", data.order or inferOrder(data.character, "follow"))
                    else
                        Bridge.queueLegacyMigrationCandidate(data.character, data.source or "pending_waiting_for_prompt", data.order or inferOrder(data.character, "follow"))
                        Bridge.pending[key] = nil
                    end
                else
                    Bridge.pending[key] = nil
                end
            end
        
            Bridge.scanMembers("periodic_minute")
        end
        
        -- Wrap core registration so restored and newly-created spouses are seen by the bridge.
        -- Restored pre-framework spouses are queued for the migration prompt instead of being adopted silently.
        if WolfCompanion and type(WolfCompanion.registerMember) == "function" and Bridge.registerWrapped ~= true then
            local previousRegisterMember = WolfCompanion.registerMember
            WolfCompanion.registerMember = function(character, ...)
                local result = previousRegisterMember(character, ...)
                if Bridge.isAdoptableSpouse(character) then
                    if Bridge.shouldAutoAdopt(character, "registerMember") then
                        Bridge.adopt(character, "registerMember", inferOrder(character, "follow"))
                    else
                        Bridge.queueLegacyMigrationCandidate(character, "registerMember", inferOrder(character, "follow"))
                    end
                end
                return result
            end
            Bridge.registerWrapped = true
        end
        
        -- Wrap TDDUP creator hook without blocking WolfBond intro/radio onboarding hooks.
        -- Newly-created spouses are adopted automatically; legacy restored spouses are handled by the migration prompt.
        if WolfCompanion and Bridge.creatorHookWrapped ~= true then
            local previousOnCompanionCreated = WolfCompanion.onCompanionCreated
            WolfCompanion.onCompanionCreated = function(member, id, source)
                if previousOnCompanionCreated then
                    pcall(function() previousOnCompanionCreated(member, id, source) end)
                end
                Bridge.approveLegacyAdoption(member, "new_spouse_created:" .. tostring(source or "unknown"))
                Bridge.adopt(member, "onCompanionCreated:" .. tostring(source or "unknown"), inferOrder(member, "follow"))
            end
            Bridge.creatorHookWrapped = true
        end
        
        local function wrapCommand(name, order)
            if not WolfCompanion or type(WolfCompanion[name]) ~= "function" then return end
            local marker = "_frameworkBridgeWrapped_" .. tostring(name)
            if Bridge[marker] == true then return end
        
            local previous = WolfCompanion[name]
            WolfCompanion[name] = function(character, ...)
                local a, b, c, d = previous(character, ...)
                Bridge.notifyCommand(character, order, name)
                return a, b, c, d
            end
        
            Bridge[marker] = true
        end
        
        wrapCommand("commandFollow", "follow")
        wrapCommand("commandStay", "stay")
        wrapCommand("commandGuardPosition", "guard")
        
        if Events and Events.EveryOneMinute and Bridge.minuteHooked ~= true then
            Events.EveryOneMinute.Add(Bridge.onPulse)
            Bridge.minuteHooked = true
        end
        
        if Events and Events.OnGameStart and Bridge.gameStartHooked ~= true then
            Events.OnGameStart.Add(function()
                Bridge.scanMembers("OnGameStart")
            end)
            Bridge.gameStartHooked = true
        end
        
        log("loaded " .. tostring(Bridge.version))
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 004: ZZZZZ_WC_FrameworkBridge.lua =====

-- ===== BEGIN ABSORBED SOURCE 006: ZZZZZZZ_WolfCompanion_CommandWheel.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- TDDUP spouse command wheel
        -- 0.1.24: lives under the vanilla Emote long-hold radial, not right-click context.
        -- Orders only set intent flags; framework owns body/path/combat.
        
        pcall(require, "ISUI/ISRadialMenu")
        pcall(require, "ISUI/ISEmoteRadialMenu")
        
        WolfCompanion = WolfCompanion or {}
        WolfCompanion.CommandWheel = WolfCompanion.CommandWheel or {}
        WolfCompanion.CommandWheel.version = "0.1.36br-v28eg-flat-command-wheel-identity-quarantine"
        
        local Wheel = WolfCompanion.CommandWheel
        
        Wheel.voice = Wheel.voice or {
            whisper = {
                label = "Whisper",
                range = 5,
                soundRadius = 5,
                volume = 1,
                suffix = "near",
            },
            talk = {
                label = "Talk",
                range = 14,
                soundRadius = 14,
                volume = 4,
                suffix = "nearby",
            },
            yell = {
                label = "Yell",
                range = 35,
                soundRadius = 35,
                volume = 12,
                suffix = "long range",
            },
        }
        
        Wheel.localGearRange = 5
        
        local ICON_PATHS = {
            main = "media/ui/TDDUPCommandWheel/TDDUP_UI_Main.png",
            follow = "media/ui/TDDUPCommandWheel/TDDUP_UI_Follow.png",
            hold = "media/ui/TDDUPCommandWheel/TDDUP_UI_Stay.png",
            status = "media/ui/TDDUPCommandWheel/TDDUP_UI_Status.png",
            gear = "media/ui/TDDUPCommandWheel/TDDUP_UI_Inventory.png",
            production = "media/ui/TDDUPCommandWheel/TDDUP_UI_Production.png",
            relationship = "media/ui/TDDUPCommandWheel/TDDUP_UI_Relationship.png",
            affection = "media/ui/TDDUPCommandWheel/TDDUP_UI_Affection.png",
            kiss = "media/ui/TDDUPCommandWheel/TDDUP_UI_Kiss.png",
            holdHands = "media/ui/TDDUPCommandWheel/TDDUP_UI_HoldHands.png",
            hug = "media/ui/TDDUPCommandWheel/TDDUP_UI_Hug.png",
            reassure = "media/ui/TDDUPCommandWheel/TDDUP_UI_Reassure.png",
            whisper = "media/ui/TDDUPCommandWheel/TDDUP_UI_Whisper.png",
            talk = "media/ui/TDDUPCommandWheel/TDDUP_UI_Talk.png",
            yell = "media/ui/TDDUPCommandWheel/TDDUP_UI_Yell.png",
            emptyHands = "media/ui/TDDUPCommandWheel/TDDUP_UI_EmptyHands.png",
            switchSpouse = "media/ui/TDDUPCommandWheel/TDDUP_UI_SwitchSpouse.png",
            switchBack = "media/ui/TDDUPCommandWheel/TDDUP_UI_SwitchBack.png",
            household = "media/ui/TDDUPCommandWheel/TDDUP_UI_Household.png",
            treat = "media/ui/TDDUPCommandWheel/TDDUP_UI_Treat.png",
            weapon = "media/ui/TDDUPCommandWheel/TDDUP_UI_Melee.png",
            back = "media/ui/emotes/back.png",
        }
        
        local function icon(name)
            if getTexture and ICON_PATHS[name] then
                local ok, tex = pcall(function() return getTexture(ICON_PATHS[name]) end)
                if ok then return tex end
            end
            return nil
        end
        
        local function safe(label, fn, fallback)
            local ok, result = pcall(fn)
            if not ok then
                if WolfCompanion and WolfCompanion.log then
                    WolfCompanion.log("CommandWheel safe failed " .. tostring(label) .. ": " .. tostring(result))
                else
                    print("[TDDUP CommandWheel] safe failed " .. tostring(label) .. ": " .. tostring(result))
                end
                return fallback
            end
            return result
        end
        
        
        local function commandSurfaceMode()
            if WolfBond and WolfBond.DialogueOptions and type(WolfBond.DialogueOptions.getCommandUIMode) == "function" then
                local ok, mode = pcall(function() return WolfBond.DialogueOptions.getCommandUIMode() end)
                if ok and (mode == "radial" or mode == "context" or mode == "both") then return mode end
            end
        
            WolfCompanion = WolfCompanion or {}
            WolfCompanion.Config = WolfCompanion.Config or {}
            local cfgMode = WolfCompanion.Config.spouseCommandUIMode
            if cfgMode == "radial" or cfgMode == "context" or cfgMode == "both" then return cfgMode end
        
            if WolfCompanion.Config.disableRadialSpouseCommands == true or WolfCompanion.Config.enableRadialSpouseCommands == false then
                if WolfCompanion.Config.enableContextSpouseCommands == true or WolfCompanion.Config.contextCommandMenuEnabled == true then
                    return "context"
                end
                return "radial" -- hard guard: never allow both surfaces off
            end
            if WolfCompanion.Config.enableContextSpouseCommands == true or WolfCompanion.Config.contextCommandMenuEnabled == true then
                return "both"
            end
        
            if SandboxVars then
                local sv = SandboxVars.MarriageCompanion or SandboxVars.TDDUP or SandboxVars.TDDUPMarriageCompanion or SandboxVars.TillDeathDoUsPart or SandboxVars.WolfBond
                local v = sv and (sv.SpouseCommandUIMode or sv.CommandUIMode or sv.SpouseCommandsMode) or nil
                if v == 1 or v == "1" or v == "radial" then return "radial" end
                if v == 2 or v == "2" or v == "context" then return "context" end
                if v == 3 or v == "3" or v == "both" then return "both" end
                if sv and (sv.EnableContextSpouseCommands == true or sv.EnableContextSpouseCommands == "true" or sv.EnableContextSpouseCommands == 1) then return "both" end
            end
        
            return "radial"
        end
        
        local function radialCommandsEnabled()
            local mode = commandSurfaceMode()
            return mode == "radial" or mode == "both"
        end
        
        
        local function chooseLine(list, fallback)
            if type(list) ~= "table" or #list == 0 then return tostring(fallback or "") end
            local idx = 1
            if ZombRand then
                local ok, value = pcall(function() return ZombRand(#list) end)
                if ok and tonumber(value) then idx = tonumber(value) + 1 end
            else
                idx = math.random(1, #list)
            end
            return tostring(list[idx] or fallback or "")
        end
        
        local function renderDialogueFor(speaker, text)
            text = tostring(text or "")
            local rendered = text
            if WolfBond and WolfBond.PetNames and type(WolfBond.PetNames.renderForCharacter) == "function" then
                local ok, value = pcall(function() return WolfBond.PetNames.renderForCharacter(speaker, rendered) end)
                if ok and value then return tostring(value) end
            end
            if WolfBond and WolfBond.BondIdentity and WolfBond.AddressBook and WolfBond.AddressBook.render then
                local ok, value = pcall(function()
                    local pair = WolfBond.BondIdentity.getActivePairRecord()
                    local identity = WolfBond.BondIdentity.getIdentity and WolfBond.BondIdentity.getIdentity(speaker) or nil
                    local role = identity and identity.role or "spouseA"
                    if pair then return WolfBond.AddressBook.render(pair, role, rendered) end
                    return nil
                end)
                if ok and value then return tostring(value) end
            end
            rendered = rendered:gsub("%{partner_[%w_]+%}", "spouse")
            rendered = rendered:gsub("%{spouse_[%w_]+%}", "spouse")
            rendered = rendered:gsub("%{partner%}", "spouse")
            rendered = rendered:gsub("%{spouse%}", "spouse")
            return rendered
        end
        
        local function getPlayerObj(playerNum)
            return (getSpecificPlayer and getSpecificPlayer(playerNum or 0)) or (getPlayer and getPlayer()) or nil
        end
        
        local function getName(character)
            if WolfCompanion and WolfCompanion.getFullName then
                local name = safe("getFullName", function() return WolfCompanion.getFullName(character) end, nil)
                if name and tostring(name) ~= "" then return tostring(name) end
            end
            if character and character.getDescriptor then
                local desc = safe("getDescriptor", function() return character:getDescriptor() end, nil)
                if desc then
                    local first = desc.getForename and safe("getForename", function() return desc:getForename() end, nil) or nil
                    local last = desc.getSurname and safe("getSurname", function() return desc:getSurname() end, nil) or nil
                    local full = tostring(first or "") .. ((first and last) and " " or "") .. tostring(last or "")
                    if full ~= "" then return full end
                end
            end
            return "Spouse"
        end
        
        local function distSq(a, b)
            if not a or not b or not a.getX or not b.getX then return 999999999 end
            local ax, ay, az = a:getX(), a:getY(), a:getZ()
            local bx, by, bz = b:getX(), b:getY(), b:getZ()
            if az ~= bz then return 999999999 end
            local dx = ax - bx
            local dy = ay - by
            return dx * dx + dy * dy
        end
        
        local function looksUsableCharacter(character, playerObj)
            if not character or character == playerObj then return false end
            if not character.getX or not character.getY or not character.getZ then return false end
        
            local sameOnline = false
            safe("sameOnline", function()
                if character.getOnlineID and playerObj and playerObj.getOnlineID then
                    local a = character:getOnlineID()
                    local b = playerObj:getOnlineID()
                    sameOnline = a ~= nil and b ~= nil and a == b
                end
            end, nil)
            if sameOnline == true then return false end
        
            local md = nil
            safe("candidate.modData", function()
                if character.getModData then md = character:getModData() end
            end, nil)
            if md and (md.wolfCompanionOriginalPlayer == true
                    or md.tddupCompanionOriginalPlayer == true
                    or tostring(md.wolfCompanionId or "") == "wolfcompanion_original_player") then
                return false
            end
        
            if character.isDead and safe("isDead", function() return character:isDead() end, false) == true then return false end
            return true
        end
        
        local function markCandidate(candidates, seen, character)
            if not character then return end
            local key = tostring(character)
            if seen[key] then return end
            seen[key] = true
            table.insert(candidates, character)
        end
        
        local function collectCandidates(playerObj, playerNum)
            local candidates = {}
            local seen = {}
        
            if TDDUPCompanionCore and TDDUPCompanionCore.state then
                markCandidate(candidates, seen, TDDUPCompanionCore.state.npc)
            end
            if WolfCompanion and type(WolfCompanion.getInactiveMember) == "function" then
                markCandidate(candidates, seen, safe("getInactiveMember", function() return WolfCompanion.getInactiveMember() end, nil))
            end
            if WolfCompanion and type(WolfCompanion.members) == "table" then
                for i = 1, #WolfCompanion.members do
                    markCandidate(candidates, seen, WolfCompanion.members[i])
                end
            end
            if WolfCompanion and type(WolfCompanion.findNearbyInactiveMember) == "function" then
                markCandidate(candidates, seen, safe("findNearbyInactiveMember", function() return WolfCompanion.findNearbyInactiveMember(playerNum or 0) end, nil))
            end
        
            local filtered = {}
            for i = 1, #candidates do
                local member = candidates[i]
                if looksUsableCharacter(member, playerObj) then
                    table.insert(filtered, member)
                end
            end
            return filtered
        end
        
        local function findSpouseInRange(playerNum, range, preferred)
            local playerObj = getPlayerObj(playerNum)
            if not playerObj then return nil end
        
            local maxD = tonumber(range or 5) or 5
            local maxD2 = maxD * maxD
            local best, bestD2 = nil, maxD2
        
            if looksUsableCharacter(preferred, playerObj) then
                local d2 = distSq(playerObj, preferred)
                if d2 <= maxD2 then return preferred, d2 end
            end
        
            local candidates = collectCandidates(playerObj, playerNum)
            for i = 1, #candidates do
                local member = candidates[i]
                local d2 = distSq(playerObj, member)
                if d2 <= bestD2 then
                    best = member
                    bestD2 = d2
                end
            end
        
            return best, bestD2
        end
        
        local function speak(playerObj, text)
            if not playerObj or not text then return end
            local rendered = renderDialogueFor(playerObj, text)
            safe("playerSubtitle", function()
                if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
                    WolfBond.PairedDialogue.say(playerObj, rendered, nil)
                else
                    print("[TDDUP CommandWheel][voice] " .. rendered)
                end
            end)
        end
        
        local function emitVoice(playerObj, mode, phrase)
            if not playerObj then return end
        
            local cfg = Wheel.voice[mode or "talk"] or Wheel.voice.talk
            local radius = tonumber(cfg.soundRadius or cfg.range or 10) or 10
            local volume = tonumber(cfg.volume or radius) or radius
        
            -- Make the command physically audible to zombies at the chosen range.
            if addSound and playerObj.getX then
                safe("addSound." .. tostring(mode), function()
                    addSound(playerObj, playerObj:getX(), playerObj:getY(), playerObj:getZ(), radius, volume)
                end)
            end
        
            -- Yell gets the vanilla callout bark too; whisper/talk stay as spoken text only.
            if mode == "yell" and playerObj.Callout then
                safe("Callout.yell", function() playerObj:Callout(false) end)
            end
        
            speak(playerObj, phrase)
        end
        
        local COMMAND_LINES = {
            follow = {
                whisper = {
                    "Stay close, {partner_affectionate}.",
                    "Keep with me, {partner}.",
                    "Right beside me, {partner_playful}.",
                    "Come on, {partner}; quiet and close.",
                },
                talk = {
                    "Follow me, {partner}.",
                    "With me, {partner_affectionate}.",
                    "Come on, {partner_playful}; this way.",
                    "Stay on me, {partner_combat_warning}.",
                },
                yell = {
                    "Follow me, {partner_combat_warning}!",
                    "Over here, {partner}!",
                    "With me, {partner_survival_need}!",
                    "Move to me, {partner_combat_warning}!",
                },
            },
            hold = {
                whisper = {
                    "Hold here, {partner}.",
                    "Guard this spot, {partner_combat_warning}.",
                    "Stay tucked in here, {partner_affectionate}.",
                    "Keep this position, {partner}.",
                },
                talk = {
                    "Hold this position, {partner}.",
                    "Guard here, {partner_combat_warning}.",
                    "Watch this spot, {partner}.",
                    "Settle here and cover us, {partner}.",
                },
                yell = {
                    "Hold that position, {partner_combat_warning}!",
                    "Guard there, {partner}!",
                    "Keep that spot, {partner_survival_need}!",
                    "Stay there and cover yourself, {partner_combat_warning}!",
                },
            },
        }
        
        local function commandPhrase(command, mode)
            local byCommand = COMMAND_LINES[command]
            if byCommand then
                return chooseLine(byCommand[mode or "talk"] or byCommand.talk, "Over here, {partner}.")
            end
            return chooseLine({
                "Over here, {partner}.",
                "Listen up, {partner}.",
                "Stay with me, {partner_affectionate}.",
            }, "Over here, {partner}.")
        end
        
        local function issueCommand(data, command)
            data = data or {}
            local playerNum = data.playerNum or 0
            local playerObj = getPlayerObj(playerNum)
            local mode = data.voice or "talk"
            local cfg = Wheel.voice[mode] or Wheel.voice.talk
            local member = findSpouseInRange(playerNum, cfg.range or 14, data.member)
        
            if not member then
                speak(playerObj, "They can't hear me from here.")
                return
            end
        
            local phrase = commandPhrase(command, mode)
            emitVoice(playerObj, mode, phrase)
        
            if command == "follow" then
                if WolfCompanion.commandFollow then WolfCompanion.commandFollow(member) end
            elseif command == "hold" then
                if WolfCompanion.commandGuardPosition then
                    WolfCompanion.commandGuardPosition(member)
                elseif WolfCompanion.commandStay then
                    WolfCompanion.commandStay(member)
                end
            end
        end
        
        
        -- v28dd: follow-distance command functions removed; spacing is source-owned.
        
        function Wheel.openCommands(data, voice)
            data = data or {}
            data.voice = voice or data.voice or "talk"
            local playerNum = data.playerNum or 0
        
            local menu = getPlayerRadialMenu and getPlayerRadialMenu(playerNum) or nil
            if not menu then return end
        
            menu:clear()
        
            local cfg = Wheel.voice[data.voice] or Wheel.voice.talk
            local member = findSpouseInRange(playerNum, cfg.range or 14, data.member)
            local spouseName = member and getName(member) or "Spouse"
        
            menu:addSlice("Follow\n" .. spouseName, icon("follow"), issueCommand, data, "follow")
            menu:addSlice("Hold / Guard\nPosition", icon("hold"), issueCommand, data, "hold")
            menu:addSlice("How Are\nYou?", icon("status"), function(statusData) return Wheel.issueFlatStatus and Wheel.issueFlatStatus(statusData) end, data)
            menu:addSlice("Back\nVoice", icon("back"), Wheel.openVoiceSelect, playerNum, data.member)
            menu:addSlice("Close", nil, function() end)
        
            displayRadial(menu, playerNum)
        end
        
        function Wheel.openVoiceSelect(playerNum, member)
            playerNum = playerNum or 0
        
            local menu = getPlayerRadialMenu and getPlayerRadialMenu(playerNum) or nil
            if not menu then return end
        
            menu:clear()
        
            local data = { playerNum = playerNum, member = member }
        
            menu:addSlice("Whisper\n5 tiles", icon("whisper"), Wheel.openCommands, data, "whisper")
            menu:addSlice("Talk\n14 tiles", icon("talk"), Wheel.openCommands, data, "talk")
            menu:addSlice("Yell\n35 tiles", icon("yell"), Wheel.openCommands, data, "yell")
            menu:addSlice("Inventory\nGear", icon("gear"), openGear, data)
            menu:addSlice("Close", nil, function() end)
        
            displayRadial(menu, playerNum)
        end
        
        -- Backward-compatible entry point. Context no longer exposes it, but other modules may call it.
        function Wheel.open(playerNum, member)
            return Wheel.openVoiceSelect(playerNum or 0, member)
        end
        
        function WolfCompanion.openCommandWheel(playerNum, member)
            return Wheel.openVoiceSelect(playerNum or 0, member)
        end
        
        function WolfCompanion.openCommandVoiceWheel(playerNum, member)
            return Wheel.openVoiceSelect(playerNum or 0, member)
        end
        
        function Wheel.patchEmoteRadial()
            if Wheel.emotePatched == true then return true end
            if not ISEmoteRadialMenu or type(ISEmoteRadialMenu.fillMenu) ~= "function" then return false end
        
            Wheel._vanillaEmoteFillMenu = ISEmoteRadialMenu.fillMenu
        
            ISEmoteRadialMenu.fillMenu = function(self, submenu)
                Wheel._vanillaEmoteFillMenu(self, submenu)
        
                -- Add only to the root Emote radial. Submenus are kept vanilla until
                -- the player selects Spouse Commands.
                if submenu ~= nil then return end
        
                local playerNum = self and self.playerNum or 0
                local menu = getPlayerRadialMenu and getPlayerRadialMenu(playerNum) or nil
                if not menu then return end
                if radialCommandsEnabled() ~= true then return end
        
                menu:addSlice("Spouse\nCommands", icon("main"), Wheel.openVoiceSelect, playerNum)
            end
        
            Wheel.emotePatched = true
            return true
        end
        
        Wheel.patchEmoteRadial()
        
        if Events and Events.OnGameStart then
            Events.OnGameStart.Add(function()
                Wheel.patchEmoteRadial()
            end)
        end
        
        print("[TDDUP CommandWheel] loaded " .. tostring(Wheel.version) .. " spouse command surfaces=" .. tostring(commandSurfaceMode()) .. " radialEnabled=" .. tostring(radialCommandsEnabled()) .. " severeNeedReportProctor=true followDistanceUiRemoved=true directControlPrep=true makeFoodRetired=true utilityActionCommandsRetired=true flatPatchExpected=true legacyVoiceIconsNeutralized=true")
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 006: ZZZZZZZ_WolfCompanion_CommandWheel.lua =====

-- ===== BEGIN ABSORBED SOURCE 007: ZZZZZZZZ_WolfCompanion_BringMeAlong.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- TDDUP emergency spouse bailout / compatibility bring-along
        -- Explicit player-triggered relocation only. This is not a passive catch-up system.
        
        pcall(require, "ISUI/ISToolTip")
        pcall(require, "WolfBond/WolfBond_PairedDialogue")
        
        WolfCompanion = WolfCompanion or {}
        WolfCompanion.BringMeAlong = WolfCompanion.BringMeAlong or {}
        WolfCompanion.BringMeAlong.version = "0.1.36an-v28eg-original-player-quarantine"
        
        local Bring = WolfCompanion.BringMeAlong
        
        local PLAYER_LINES = {
            "Hey {partner_affectionate}, come here.",
            "Hey {partner_affectionate}, come here.",
            "{partner_affectionate}, stay with me.",
            "Can you come over here, {partner}?",
            "Come on, {partner_vow}, I need you with me.",
            "This way, {partner_affectionate}.",
            "Stay close, {partner}.",
            "Come with me, {partner_playful}.",
            "Over here, {partner_affectionate}.",
        }
        
        local SPOUSE_LINES = {
            "Coming.",
            "I'm coming.",
            "Right behind you.",
            "On my way, {partner_affectionate}.",
            "I'm with you.",
            "Okay, hold on.",
            "I'm here, {partner}.",
            "Don't leave without me.",
            "Coming, {partner_affectionate}.",
        }
        
        local function sandboxTable()
            if not SandboxVars then return nil end
            return SandboxVars.TDDUP
                or SandboxVars.TDDUPMarriageCompanion
                or SandboxVars.TillDeathDoUsPart
                or SandboxVars.WolfBond
        end
        
        function Bring.isEnabled()
            -- v1.1.9 Phase A: Sandbox is authoritative. The legacy clientOverride
            -- field is compatibility-only and must not override the save.
            Bring.clientOverrideEnabled = nil

            local sv = sandboxTable()
            local value = nil
            if sv then
                value = sv.EnableBringMeAlong
                if value == nil then value = sv.BringMeAlongEnabled end
                if value == nil then value = sv.CompatibilityBringMeAlong end
            end
            if value == nil and SandboxVars then
                value = SandboxVars.TDDUPEnableBringMeAlong or SandboxVars.TDDUPBringMeAlongEnabled
            end
            if value == false or value == 2 or tostring(value):lower() == "false" or tostring(value):lower() == "off" then
                return false
            end
            return true
        end
        
        local function tooltip(option, text)
            if not option or not text then return end
            option.toolTip = ISToolTip:new()
            option.toolTip:initialise()
            option.toolTip.description = tostring(text)
        end
        
        local function choose(list)
            if not list or #list == 0 then return "" end
            local index = 1
            pcall(function()
                if ZombRand then index = (ZombRand(#list) or 0) + 1 else index = math.random(#list) end
            end)
            if index < 1 or index > #list then index = 1 end
            return list[index]
        end
        
        local function renderFor(speaker, template)
            local line = tostring(template or "")
            if WolfBond and WolfBond.PetNames and type(WolfBond.PetNames.renderForCharacter) == "function" then
                local ok, rendered = pcall(function()
                    return WolfBond.PetNames.renderForCharacter(speaker, line)
                end)
                if ok and rendered and tostring(rendered) ~= "" then
                    return tostring(rendered)
                end
            end
            return (line
                :gsub("%{partner_[%w_]+%}", "spouse")
                :gsub("%{spouse_[%w_]+%}", "spouse")
                :gsub("%{partner%}", "spouse")
                :gsub("%{spouse%}", "spouse"))
        end
        
        local function speak(speaker, template)
            if not speaker or not template then return false end
            local line = renderFor(speaker, template)
            if WolfBond and WolfBond.PairedDialogue and type(WolfBond.PairedDialogue.say) == "function" then
                local ok, result = pcall(function()
                    return WolfBond.PairedDialogue.say(speaker, line, nil, { source = "companion.emergency_follow" })
                end)
                if ok and result ~= false then return true end
                return false
            end
            if speaker.Say then
                local ok = pcall(function() speaker:Say(line) end)
                if ok then return true end
            end
            if speaker.say then
                local ok = pcall(function() speaker:say(line) end)
                if ok then return true end
            end
            print("[TDDUP EmergencyFollow] " .. tostring(line))
            return false
        end
        
        local function isSameCharacter(a, b)
            if not a or not b then return false end
            if a == b then return true end
            local ax, bx = nil, nil
            pcall(function() if a.getOnlineID then ax = a:getOnlineID() end end)
            pcall(function() if b.getOnlineID then bx = b:getOnlineID() end end)
            return ax ~= nil and bx ~= nil and ax == bx
        end
        
        local function isValidSpouseCandidate(player, member)
            if not member or isSameCharacter(player, member) then return false end
            local md = nil
            pcall(function() if member.getModData then md = member:getModData() end end)
            if not md then return false end
        
            -- v28eg: never bind manual bring/visibility rescue to the original player shell.
            if md.wolfCompanionOriginalPlayer == true
                    or md.tddupCompanionOriginalPlayer == true
                    or tostring(md.wolfCompanionId or "") == "wolfcompanion_original_player" then
                return false
            end
        
            if md.wolfCompanionFrameworkAdopted == true
                    or md.TDDUP_AdoptedExternalSpouse == true
                    or md.TDDUP_IsPartnerNPC == true
                    or md.TDDUP_CompanionActor == true
                    or (md.wolfCompanionId ~= nil and tostring(md.wolfCompanionId) ~= "wolfcompanion_original_player")
                    or md.TDDUP_BrainId ~= nil
                    or md.tddupCompanionId ~= nil then
                return true
            end
            return false
        end
        
        function Bring.findKnownSpouse(playerIndex)
            local player = getSpecificPlayer and getSpecificPlayer(playerIndex) or nil
            if not player and getPlayer then pcall(function() player = getPlayer() end) end
        
            local npc = nil
            pcall(function()
                if TDDUPCompanionCore and TDDUPCompanionCore.state then
                    npc = TDDUPCompanionCore.state.npc
                end
            end)
            if isValidSpouseCandidate(player, npc) then return npc end
        
            if WolfCompanion and WolfCompanion.members then
                for i = 1, #WolfCompanion.members do
                    local member = WolfCompanion.members[i]
                    if isValidSpouseCandidate(player, member) then
                        return member
                    end
                end
            end
        
            return nil
        end
        
        local function squareUsable(sq)
            if not sq then return false end
            local blocked = false
            pcall(function()
                if sq.isSolid and sq:isSolid() then blocked = true end
                if sq.isSolidTrans and sq:isSolidTrans() then blocked = true end
                if sq.Is and (sq:Is("water") or sq:Is("solidfloor") == false) then
                    -- Do not rely on this path exclusively; some floors do not expose Is().
                end
            end)
            if blocked then return false end
            return true
        end
        
        local function findBringSquare(player)
            if not player or not player.getSquare or not player:getSquare() then return nil end
            local baseSq = player:getSquare()
        
            local sq = nil
            pcall(function()
                if AdjacentFreeTileFinder and AdjacentFreeTileFinder.FindClosest then
                    sq = AdjacentFreeTileFinder.FindClosest(baseSq, player)
                end
            end)
            if squareUsable(sq) then return sq end
        
            local cell = getCell and getCell() or nil
            if not cell then return baseSq end
        
            local bx, by, bz = baseSq:getX(), baseSq:getY(), baseSq:getZ()
            local offsets = {
                {1,0},{-1,0},{0,1},{0,-1},
                {1,1},{1,-1},{-1,1},{-1,-1},
                {2,0},{-2,0},{0,2},{0,-2},
                {2,1},{2,-1},{-2,1},{-2,-1},
                {1,2},{-1,2},{1,-2},{-1,-2},
            }
        
            for _, o in ipairs(offsets) do
                local testSq = nil
                pcall(function() testSq = cell:getGridSquare(bx + o[1], by + o[2], bz) end)
                if squareUsable(testSq) then
                    local blockedToBase = false
                    pcall(function()
                        if testSq.isBlockedTo and testSq:isBlockedTo(baseSq) then blockedToBase = true end
                    end)
                    if not blockedToBase then return testSq end
                end
            end
        
            return baseSq
        end
        
        local function clearRelaxOrPathState(member)
            local md = member and member.getModData and member:getModData() or nil
            if md then
                md.wolfCompanionFrameworkRequestedOrder = "follow"
                md.wolfCompanionCommand = "follow"
                local tickValue = 0
                pcall(function()
                    if TDDUPCompanionCore and TDDUPCompanionCore.state then
                        tickValue = tonumber(TDDUPCompanionCore.state.tick or 0) or 0
                    elseif getTimestampMs then
                        tickValue = getTimestampMs()
                    end
                end)
                md.TDDUP_BringMeAlongLastTick = tickValue
                md.TDDUP_BringMeAlongUsed = true
                md.TDDUP_RelaxHoldUntilTick = nil
                md.TDDUP_RelaxFurnitureSnap = nil
            end
        
            pcall(function()
                if TDDUPCompanionCore and TDDUPCompanionCore.state then
                    TDDUPCompanionCore.state.npc = member
                    local brain = TDDUPCompanionCore.state.brain
                    if brain then
                        brain.order = "follow"
                        brain.requestedOrder = "follow"
                        brain.currentTask = nil
                        brain.relaxStatus = "bring-me-along"
                        brain.path = nil
                        brain.pathTarget = nil
                    end
                end
            end)
        end
        
        local function moveMemberToSquare(member, sq)
            if not member or not sq then return false end
        
            local x, y, z = sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ()
            local ok = pcall(function()
                if member.setNoClip then member:setNoClip(true) end
                if member.setCollidable then member:setCollidable(false) end
                if member.setBlockMovement then member:setBlockMovement(false) end
                if member.setIgnoreMovement then member:setIgnoreMovement(false) end
                if member.setInvisible then member:setInvisible(false) end
                if member.setGhostMode then member:setGhostMode(false) end
                if member.setAlpha then member:setAlpha(1.0) end
        
                if member.removeFromSquare then member:removeFromSquare() end
                if member.setX then member:setX(x) end
                if member.setLastX then member:setLastX(x) end
                if member.setY then member:setY(y) end
                if member.setLastY then member:setLastY(y) end
                if member.setZ then member:setZ(z) end
                if member.setLastZ then member:setLastZ(z) end
                if member.setLx then member:setLx(x) end
                if member.setLy then member:setLy(y) end
                if member.setLz then member:setLz(z) end
                if sq.AddMovingObject then sq:AddMovingObject(member) end
                if member.setCurrent then member:setCurrent(sq) end
                if member.setSquare then member:setSquare(sq) end
                if member.setCurrentSquare then member:setCurrentSquare(sq) end
                if member.setCurrentSquareFromPosition then member:setCurrentSquareFromPosition(x, y, z) end
                if member.ensureOnTile then member:ensureOnTile() end
                if member.setMovingSquareNow then member:setMovingSquareNow() end
                if member.addToWorld then member:addToWorld() end
        
                if member.setNoClip then member:setNoClip(false) end
                if member.setCollidable then member:setCollidable(true) end
                if member.setBlockMovement then member:setBlockMovement(false) end
                if member.setIgnoreMovement then member:setIgnoreMovement(false) end
            end)
        
            if not ok then return false end
            pcall(function()
                if member.setSneaking then member:setSneaking(false) end
                if member.setCrawling then member:setCrawling(false) end
                if member.setRunning then member:setRunning(false) end
                if member.setSprinting then member:setSprinting(false) end
            end)
            pcall(function() if member.faceThisObject then member:faceThisObject(getPlayer()) end end)
            return true
        end
        
        function Bring.perform(playerIndex, member)
            if Bring.isEnabled() ~= true then return false, "disabled" end
        
            local player = getSpecificPlayer and getSpecificPlayer(playerIndex) or nil
            if not player and getPlayer then pcall(function() player = getPlayer() end) end
            if not player then return false, "missing_player" end
        
            if not member or not isValidSpouseCandidate(player, member) then
                member = Bring.findKnownSpouse(playerIndex)
            end
            if not member then
                speak(player, "I can't find them right now.")
                return false, "missing_spouse"
            end
        
            local sq = findBringSquare(player)
            if not sq then
                speak(player, "I can't find a safe spot for you yet.")
                return false, "missing_square"
            end
        
            speak(player, choose(PLAYER_LINES))
        
            local moved = moveMemberToSquare(member, sq)
            if moved then
                clearRelaxOrPathState(member)
                pcall(function() if member.faceThisObject then member:faceThisObject(player) end end)
                pcall(function()
                    local md = member.getModData and member:getModData() or nil
                    if md then
                        md.TDDUP_BringMeAlongDeliveredTick = getTimestampMs and getTimestampMs() or nil
                        md.TDDUP_BringMeAlongDeliveredReason = "manual-bring-v28bv"
                    end
                end)
                speak(member, choose(SPOUSE_LINES))
                return true, "moved"
            end
        
            speak(member, "I'm trying, {partner_affectionate}.")
            return false, "move_failed"
        end
        
        function Bring.addContextOption(sub, member, playerIndex, opts)
            opts = opts or {}
            if not sub or not member then return nil end
        
            local option = sub:addOption("Bring me along?", { playerIndex = playerIndex, member = member }, function(data)
                if data then Bring.perform(data.playerIndex or 0, data.member) end
            end)
        
            if not option then return nil end
        
            if Bring.isEnabled() ~= true then
                option.notAvailable = true
                tooltip(option, "Disabled in Till Death Do Us Part Sandbox compatibility options.")
                return option
            end
        
            if opts.farOnly == true then
                tooltip(option, "Emergency compatibility rescue for RV Interiors, Zeds Space, vehicle-roof, or map-teleport mods. This is a manual bring-along, not passive catch-up.")
            else
                tooltip(option, "Emergency unstuck/compatibility rescue. Use when furniture, fences, RV interiors, roof vehicles, or teleport mods leave your spouse behind.")
            end
        
            return option
        end
        
        print("[TDDUP EmergencyFollow] loaded " .. tostring(Bring.version) .. " manual spouse compatibility bailout; RV/interior delivery enabled; no passive catch-up")
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 007: ZZZZZZZZ_WolfCompanion_BringMeAlong.lua =====

-- ===== BEGIN ABSORBED SOURCE 008: ZZZZZZZZZZ_WC_BringMeAlongFix.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- TDDUP 0.1.36an Bring Me Along / RV interior delivery visibility repair
        -- Workshop-safe Lua hotfix.  This does not change combat ownership and does not add Java files.
        --
        -- Problem addressed:
        -- A spouse left in an unloaded/remote safe-house chunk can sometimes remain logically present
        -- but visually absent after the player returns.  The existing "Bring me along?" command relocated
        -- the IsoPlayer shell, but did not always clear scene-cull / alpha-target / stale hidden-body
        -- render flags left by proxy/parking/render-bridge paths.  Reloading the save rebuilds the model,
        -- which is why users reported that a game reload brought the spouse back.
        
        WolfCompanion = WolfCompanion or {}
        WolfCompanion.VisibilityRepair = WolfCompanion.VisibilityRepair or {}
        
        local Repair = WolfCompanion.VisibilityRepair
        Repair.version = "0.1.36ar-HF67G3M51P3-passive-wake-preserve-order"
        Repair._installed = Repair._installed or false
        Repair._lastPassiveTick = Repair._lastPassiveTick or -9999
        Repair._lastRepairLogTick = Repair._lastRepairLogTick or -9999
        Repair._active = Repair._active or { member = nil, untilTick = -9999, reason = nil, strongRetries = 0, nextStrongTick = -9999, preserveOrder = false }
        if Repair._active.preserveOrder == nil then Repair._active.preserveOrder = false end
        Repair._lastNearbyHiddenBackupTick = Repair._lastNearbyHiddenBackupTick or -9999
        Repair._proximity = Repair._proximity or {
            wasFar = false,
            farSinceMs = nil,
            lastMoveCheckMs = -999999,
            lastRepairMs = -999999,
            lastBucket = nil
        }
        Repair.proximityFarTiles = Repair.proximityFarTiles or 45
        Repair.proximityNearTiles = Repair.proximityNearTiles or 22
        Repair.proximityMinimumAwayMs = Repair.proximityMinimumAwayMs or 30000
        Repair.proximityCooldownMs = Repair.proximityCooldownMs or 60000
        Repair.proximityMoveThrottleMs = Repair.proximityMoveThrottleMs or 2000
        Repair.proximityBucketTiles = Repair.proximityBucketTiles or 6
        
        local function log(msg)
            print("[TDDUP VisibilityRepair " .. tostring(Repair.version) .. "] " .. tostring(msg))
        end
        
        local function attachTooltip(option, text)
            if not option or not text then return end
            pcall(require, "ISUI/ISToolTip")
            if ISToolTip then
                option.toolTip = ISToolTip:new()
                option.toolTip:initialise()
                option.toolTip.description = tostring(text)
            end
        end
        
        local function tickNow()
            local t = 0
            pcall(function()
                if TDDUPCompanionCore and TDDUPCompanionCore.state and TDDUPCompanionCore.state.tick ~= nil then
                    t = tonumber(TDDUPCompanionCore.state.tick or 0) or 0
                elseif getTimestampMs then
                    t = math.floor((tonumber(getTimestampMs()) or 0) / 50)
                end
            end)
            return t
        end
        
        local function playerSafe(playerIndex)
            local p = nil
            pcall(function()
                if getSpecificPlayer then p = getSpecificPlayer(playerIndex or 0) end
            end)
            if not p then pcall(function() if getPlayer then p = getPlayer() end end) end
            return p
        end
        
        local function rvCoord(character)
            local x, y = nil, nil
            pcall(function()
                if character and character.getX then x = tonumber(character:getX()) end
                if character and character.getY then y = tonumber(character:getY()) end
            end)
            return x, y
        end
        
        local function isProjectRVInteriorCoord(character)
            local x, y = rvCoord(character)
            return x ~= nil and y ~= nil and x > 22500 and y > 12000
        end
        
        local function isProjectRVInteriorContext(player, member)
            if isProjectRVInteriorCoord(player) or isProjectRVInteriorCoord(member) then return true end
        
            local active = false
            pcall(function()
                if ModData and ModData.getOrCreate and player and player.getModData then
                    local md = player:getModData()
                    local pid = md and md.projectRV_playerId
                    if pid then
                        local rv = ModData.getOrCreate("modPROJECTRVInterior")
                        if rv and rv.Players and rv.Players[pid] and rv.Players[pid].ActualRoom ~= nil then
                            active = true
                        end
                    end
                end
            end)
            return active == true
        end
        
        local function modDataOf(character)
            local md = nil
            pcall(function()
                if character and character.getModData then md = character:getModData() end
            end)
            return md
        end
        
        local function sameCharacter(a, b)
            if not a or not b then return false end
            if a == b then return true end
            local ax, bx = nil, nil
            pcall(function() if a.getOnlineID then ax = a:getOnlineID() end end)
            pcall(function() if b.getOnlineID then bx = b:getOnlineID() end end)
            return ax ~= nil and bx ~= nil and ax == bx
        end
        
        local function isSpouseCandidate(player, member)
            if not member or sameCharacter(player, member) then return false end
            local md = modDataOf(member)
            if not md then return false end
        
            -- v28eg: the original player corpse/shell is not a spouse visibility target.
            if md.wolfCompanionOriginalPlayer == true
                    or md.tddupCompanionOriginalPlayer == true
                    or tostring(md.wolfCompanionId or "") == "wolfcompanion_original_player" then
                return false
            end
        
            return md.wolfCompanionFrameworkAdopted == true
                or md.TDDUP_AdoptedExternalSpouse == true
                or md.TDDUP_IsPartnerNPC == true
                or md.TDDUP_CompanionActor == true
                or (md.wolfCompanionId ~= nil and tostring(md.wolfCompanionId) ~= "wolfcompanion_original_player")
                or md.TDDUP_BrainId ~= nil
                or md.tddupCompanionId ~= nil
        end
        
        local function findKnownSpouse(playerIndex)
            local player = playerSafe(playerIndex or 0)
        
            local npc = nil
            pcall(function()
                if TDDUPCompanionCore and TDDUPCompanionCore.state then
                    npc = TDDUPCompanionCore.state.npc
                end
            end)
            if isSpouseCandidate(player, npc) then return npc end
        
            if WolfCompanion and WolfCompanion.BringMeAlong and type(WolfCompanion.BringMeAlong.findKnownSpouse) == "function" then
                local ok, found = pcall(function() return WolfCompanion.BringMeAlong.findKnownSpouse(playerIndex or 0) end)
                if ok and isSpouseCandidate(player, found) then return found end
            end
        
            if WolfCompanion and WolfCompanion.members then
                for i = 1, #WolfCompanion.members do
                    local member = WolfCompanion.members[i]
                    if isSpouseCandidate(player, member) then return member end
                end
            end
        
            return nil
        end
        
        local function safeBool(character, method, value)
            if not character or not method then return false end
            local fn = character[method]
            if type(fn) ~= "function" then return false end
            local ok = pcall(function() fn(character, value == true) end)
            return ok == true
        end
        
        local function safeNumber(character, method, value)
            if not character or not method then return false end
            local fn = character[method]
            if type(fn) ~= "function" then return false end
            local ok = pcall(function() fn(character, value) end)
            return ok == true
        end
        
        local function safeNoArg(character, method)
            if not character or not method then return false end
            local fn = character[method]
            if type(fn) ~= "function" then return false end
            local ok = pcall(function() fn(character) end)
            return ok == true
        end
        
        local function safeVariable(character, key, value)
            if not character or not key then return false end
            if type(character.setVariable) ~= "function" then return false end
            local ok = pcall(function() character:setVariable(key, value) end)
            return ok == true
        end
        
        local function safeClearVariable(character, key)
            if not character or not key then return false end
            if type(character.clearVariable) ~= "function" then return false end
            local ok = pcall(function() character:clearVariable(key) end)
            return ok == true
        end
        
        local function safeNoArgAny(character, methods)
            if not character or not methods then return 0 end
            local count = 0
            for _, method in ipairs(methods) do
                if safeNoArg(character, method) then count = count + 1 end
            end
            return count
        end
        
        local function safeBoolAny(character, method, value)
            if not character or not method then return false end
            local fn = character[method]
            if type(fn) ~= "function" then return false end
            local ok = pcall(function() fn(character, value == true) end)
            return ok == true
        end
        
        local function modelLooksDetached(member)
            if not member then return false end
            local detached = false
            pcall(function()
                if member.hasActiveModel and member:hasActiveModel() == false then detached = true end
            end)
            pcall(function()
                if member.isAddedToModelManager and member:isAddedToModelManager() == false then detached = true end
            end)
            return detached == true
        end
        
        local function currentSquare(character)
            local sq = nil
            pcall(function()
                if character and character.getSquare then sq = character:getSquare() end
            end)
            if not sq then
                pcall(function()
                    if character and character.getCurrentSquare then sq = character:getCurrentSquare() end
                end)
            end
            return sq
        end
        
        local function squareUsable(sq)
            if not sq then return false end
            local blocked = false
            pcall(function()
                if sq.isSolid and sq:isSolid() then blocked = true end
                if sq.isSolidTrans and sq:isSolidTrans() then blocked = true end
            end)
            return blocked ~= true
        end
        
        local function safeSquareNearPlayer(player)
            if not player or not player.getSquare then return nil end
            local baseSq = nil
            pcall(function() baseSq = player:getSquare() end)
            if not baseSq then return nil end
        
            local sq = nil
            pcall(function()
                if AdjacentFreeTileFinder and AdjacentFreeTileFinder.FindClosest then
                    sq = AdjacentFreeTileFinder.FindClosest(baseSq, player)
                end
            end)
            if squareUsable(sq) then return sq end
        
            local cell = getCell and getCell() or nil
            if not cell then return baseSq end
        
            local bx, by, bz = baseSq:getX(), baseSq:getY(), baseSq:getZ()
            local offsets = {
                {1,0},{-1,0},{0,1},{0,-1},
                {1,1},{1,-1},{-1,1},{-1,-1},
                {2,0},{-2,0},{0,2},{0,-2},
                {2,1},{2,-1},{-2,1},{-2,-1},
                {1,2},{-1,2},{1,-2},{-1,-2},
            }
        
            for _, o in ipairs(offsets) do
                local testSq = nil
                pcall(function() testSq = cell:getGridSquare(bx + o[1], by + o[2], bz) end)
                if squareUsable(testSq) then
                    local blockedToBase = false
                    pcall(function()
                        if testSq.isBlockedTo and testSq:isBlockedTo(baseSq) then blockedToBase = true end
                    end)
                    if not blockedToBase then return testSq end
                end
            end
        
            return baseSq
        end
        
        local function distanceSq2(a, b)
            if not a or not b then return 999999 end
            local ax, ay, bx, by = nil, nil, nil, nil
            pcall(function() ax, ay = a:getX(), a:getY() end)
            pcall(function() bx, by = b:getX(), b:getY() end)
            if not ax or not ay or not bx or not by then return 999999 end
            local dx, dy = ax - bx, ay - by
            return dx * dx + dy * dy
        end
        
        local function clearStaleHiddenState(member, aggressive)
            local md = modDataOf(member)
            local t = tickNow()
        
            if md then
                md.TDDUP_BringVisibilityRepairTick = t
                md.TDDUP_BringVisibilityRepairVersion = Repair.version
        
                -- Clear legacy render/parking hints left by pre-v1.1 saves.
                md.TDDUP_CorpseProxyHiddenBody = false
                md.TDDUP_CorpseProxyHiddenTick = nil
                md.TDDUP_RenderHidden = false
                md.TDDUP_RenderSuppressed = false
            end
        
            pcall(function()
                if TDDUPCompanionCore and TDDUPCompanionCore.state
                        and TDDUPCompanionCore.state.npc == member then
                    local st = TDDUPCompanionCore.state
                    st.liveBodyParkX = nil
                    st.liveBodyParkY = nil
                    st.liveBodyParkZ = nil
                    st.stuckRescueLastNudgeTick = t
        
                    -- Aggressive mode is reserved for "Bring me along?" because that
                    -- command is already a rescue/rebind action. Passive proximity
                    -- refresh does not rewrite Stay/Guard.
                    if aggressive ~= false then
                        st.usePathActions = true
                        st.protect = true
                        st.stuckRescueTicks = 0
                        if st.brain then
                            st.brain.currentTask = nil
                            st.brain.path = nil
                            st.brain.pathTarget = nil
                            st.brain.requestedOrder = "follow"
                            if st.brain.order == nil then
                                st.brain.order = "follow"
                            end
                        end
                    end
                end
            end)
        
            safeVariable(member, "TDDUP_CorpseProxyHiddenBody", false)
            safeVariable(member, "TDDUP_CorpseProxyHiddenTick", "")
            safeVariable(member, "TDDUP_RenderHidden", false)
            safeVariable(member, "TDDUP_RenderRepairTick", tostring(t))
            safeVariable(member, "TDDUP_CompanionActor", true)
        end
        
        local function restoreVisibleFlags(member)
            if not member then return false end
        
            safeBool(member, "setInvisible", false)
            -- Some B42 builds expose setInvisible(boolean, forced); the single-arg call above is safest,
            -- but we also try the plain method through pcall again because invisible companion reports
            -- are usually stale render flags rather than intended gameplay state.
            pcall(function() if member.setInvisible then member:setInvisible(false) end end)
        
            safeBool(member, "setSceneCulled", false)
            safeBool(member, "setGhostMode", false)
            safeBool(member, "setIgnoreMovement", false)
            safeBool(member, "setNoClip", false)
            safeBool(member, "setBlockMovement", false)
            safeBool(member, "setVisibleToNPCs", true)
            pcall(function() if member.setCollidable then member:setCollidable(true) end end)
        
            safeNumber(member, "setAlphaAndTarget", 1.0)
            safeNumber(member, "setTargetAlpha", 1.0)
            safeNumber(member, "setAlpha", 1.0)
        
            -- Clear animation/render variables that can be left behind by parking/proxy/vehicle/RV transitions.
            safeVariable(member, "TDDUP_CorpseProxyHiddenBody", false)
            safeVariable(member, "TDDUP_RenderHidden", false)
            safeVariable(member, "TDDUP_RenderSuppressed", false)
            safeVariable(member, "Invisible", false)
            safeVariable(member, "bInvisible", false)
            safeVariable(member, "SceneCulled", false)
            safeClearVariable(member, "TDDUP_CorpseProxyHiddenTick")
        
            -- Rebuild/rebind visual state if the methods exist in the current B42 patch.
            safeNoArgAny(member, {
                "onWornItemsChanged",
                "resetEquippedHandsModels",
                "resetBeardAndHair",
                "checkUpdateModelTextures",
                "postUpdateModelTextures",
                "resetModelNextFrame",
                "resetModel",
            })
        
            return true
        end
        
        
        local function attachWorldForRender(member, sq, reason)
            if not member then return false, "missing_member" end
            sq = sq or currentSquare(member)
        
            if TDDUPCompanionCore and type(TDDUPCompanionCore.attachNpcToWorldForRender) == "function" then
                local ok, resultA, resultB = pcall(function()
                    return TDDUPCompanionCore.attachNpcToWorldForRender(member, sq, reason or "visibility-repair")
                end)
                if ok then return resultA == true, tostring(resultB or resultA) end
            end
        
            local okAny = false
            local cell = nil
            pcall(function() if member.getCell then cell = member:getCell() end end)
            if not cell then pcall(function() if getCell then cell = getCell() end end) end
        
            pcall(function() if cell and cell.getRemoveList and cell:getRemoveList() then cell:getRemoveList():remove(member) end end)
            pcall(function() if cell and cell.addMovingObject then cell:addMovingObject(member); okAny = true end end)
            pcall(function()
                if cell and cell.getObjectList and cell.getAddList then
                    local objects = cell:getObjectList()
                    local adds = cell:getAddList()
                    local inObjects = objects and objects:contains(member)
                    local inAdds = adds and adds:contains(member)
                    if adds and not inObjects and not inAdds then adds:add(member); okAny = true end
                end
            end)
            pcall(function() if cell and cell.addToProcessIsoObject then cell:addToProcessIsoObject(member); okAny = true end end)
        
            if sq then
                pcall(function() if sq.AddMovingObject then sq:AddMovingObject(member); okAny = true end end)
                pcall(function()
                    if sq.getMovingObjects and sq:getMovingObjects() and not sq:getMovingObjects():contains(member) then
                        sq:getMovingObjects():add(member)
                        okAny = true
                    end
                end)
            end
        
            pcall(function() if member.addToWorld then member:addToWorld(); okAny = true end end)
            pcall(function() if member.ensureOnTile then member:ensureOnTile() end end)
            pcall(function() if member.setMovingSquareNow then member:setMovingSquareNow() end end)
            pcall(function() if member.updateLightInfo then member:updateLightInfo() end end)
            pcall(function() if member.resetModelNextFrame then member:resetModelNextFrame() end end)
        
            local md = modDataOf(member)
            if md then
                md.TDDUP_VisibilityWorldAttachTick = tickNow()
                md.TDDUP_VisibilityWorldAttachReason = tostring(reason or "visibility-repair")
            end
        
            return okAny == true, okAny and "attached" or "attach_attempted"
        end
        
        
        local function softRVVisibilityRestore(member, player, reason)
            if not member then return false, "missing_member" end
            clearStaleHiddenState(member, false)
            restoreVisibleFlags(member)
            attachWorldForRender(member, currentSquare(member), tostring(reason or "rv-interior") .. ":soft")
            pcall(function()
                if player and member.faceThisObject then member:faceThisObject(player) end
            end)
            pcall(function()
                local md = member.getModData and member:getModData() or nil
                if md then
                    md.TDDUP_RVSafeVisibilityRestoreTick = tickNow()
                    md.TDDUP_RVSafeVisibilityRestoreReason = tostring(reason or "rv-interior")
                end
            end)
            return true, "rv_soft_visibility_restore"
        end
        
        local function hardRebindToSquare(member, sq)
            if not member or not sq then return false end
        
            local x, y, z = nil, nil, nil
            pcall(function()
                x = sq:getX() + 0.5
                y = sq:getY() + 0.5
                z = sq:getZ()
            end)
            if not x or not y then return false end
            z = z or 0
        
            local ok = pcall(function()
                if member.setNoClip then member:setNoClip(true) end
                if member.setCollidable then member:setCollidable(false) end
        
                if member.removeFromSquare then member:removeFromSquare() end
                if member.setX then member:setX(x) end
                if member.setLastX then member:setLastX(x) end
                if member.setY then member:setY(y) end
                if member.setLastY then member:setLastY(y) end
                if member.setZ then member:setZ(z) end
                if member.setLastZ then member:setLastZ(z) end
                if member.setLx then member:setLx(x) end
                if member.setLy then member:setLy(y) end
                if member.setLz then member:setLz(z) end
        
                if sq.AddMovingObject then sq:AddMovingObject(member) end
                if member.setCurrent then member:setCurrent(sq) end
                if member.setSquare then member:setSquare(sq) end
                if member.setCurrentSquare then member:setCurrentSquare(sq) end
                if member.setCurrentSquareFromPosition then member:setCurrentSquareFromPosition(x, y, z) end
                attachWorldForRender(member, sq, "hard-rebind-to-square")
                if member.ensureOnTile then member:ensureOnTile() end
                if member.setMovingSquareNow then member:setMovingSquareNow() end
                if member.addToWorld then member:addToWorld() end
        
                if member.setNoClip then member:setNoClip(false) end
                if member.setCollidable then member:setCollidable(true) end
            end)
        
            return ok == true
        end
        
        local function strongModelRehydrate(member, sq, reason)
            if not member then return false end
        
            sq = sq or currentSquare(member)
            if squareUsable(sq) then
                pcall(function()
                    if member.removeFromSquare then member:removeFromSquare() end
                    if sq.AddMovingObject then sq:AddMovingObject(member) end
                    if member.setCurrent then member:setCurrent(sq) end
                    if member.setSquare then member:setSquare(sq) end
                    if member.setCurrentSquare then member:setCurrentSquare(sq) end
                    if member.setCurrentSquareFromPosition then
                        local x, y, z = nil, nil, nil
                        pcall(function() x, y, z = member:getX(), member:getY(), member:getZ() end)
                        if x and y then member:setCurrentSquareFromPosition(x, y, z or 0) end
                    end
                end)
                attachWorldForRender(member, sq, tostring(reason or "strong-model-rehydrate") .. ":square")
            end
        
            restoreVisibleFlags(member)
            attachWorldForRender(member, sq, tostring(reason or "strong-model-rehydrate") .. ":post-visible")
        
            pcall(function() if member.ensureOnTile then member:ensureOnTile() end end)
            pcall(function() if member.setMovingSquareNow then member:setMovingSquareNow() end end)
            pcall(function() if member.addToWorld then member:addToWorld() end end)
            pcall(function() if member.updateLightInfo then member:updateLightInfo() end end)
            pcall(function() if member.forceAwake then member:forceAwake() end end)
        
            local md = modDataOf(member)
            if md then
                md.TDDUP_VisibilityStrongRehydrateTick = tickNow()
                md.TDDUP_VisibilityStrongRehydrateReason = tostring(reason or "unknown")
            end
        
            return true
        end
        
        local function rvBringRebindNearPlayer(member, player, reason)
            if not member or not player then return false, "missing_actor" end
            local sq = safeSquareNearPlayer(player)
            if not sq then
                pcall(function() if player.getSquare then sq = player:getSquare() end end)
            end
            if not sq then
                softRVVisibilityRestore(member, player, tostring(reason or "rv-bring") .. ":no-square")
                return false, "missing_square"
            end
        
            clearStaleHiddenState(member, true)
            local moved = hardRebindToSquare(member, sq)
            if moved then
                strongModelRehydrate(member, sq, tostring(reason or "rv-bring") .. ":rv-rebind")
                restoreVisibleFlags(member)
                pcall(function()
                    if member.setSneaking then member:setSneaking(false) end
                    if member.setCrawling then member:setCrawling(false) end
                    if member.setRunning then member:setRunning(false) end
                    if member.setSprinting then member:setSprinting(false) end
                    if player and member.faceThisObject then member:faceThisObject(player) end
                end)
                pcall(function()
                    local md = member.getModData and member:getModData() or nil
                    if md then
                        md.TDDUP_RVInteriorDeliveredTick = tickNow()
                        md.TDDUP_RVInteriorDeliveredReason = tostring(reason or "rv-bring")
                    end
                end)
                return true, "rv_rebound_near_player"
            end
        
            softRVVisibilityRestore(member, player, tostring(reason or "rv-bring") .. ":rebind-failed")
            return false, "rv_rebind_failed"
        end
        
        local function needsVisualRepair(member)
            if not member then return false end
        
            local hidden = false
            pcall(function()
                if member.isInvisible and member:isInvisible() == true then hidden = true end
            end)
            pcall(function()
                if member.isSceneCulled and member:isSceneCulled() == true then hidden = true end
            end)
            pcall(function()
                if member.getAlpha and tonumber(member:getAlpha() or 1.0) < 0.50 then hidden = true end
            end)
            pcall(function()
                if member.getTargetAlpha and tonumber(member:getTargetAlpha() or 1.0) < 0.50 then hidden = true end
            end)
            pcall(function()
                if member.getVariableBoolean and member:getVariableBoolean("TDDUP_CorpseProxyHiddenBody") == true then hidden = true end
            end)
            if modelLooksDetached(member) then hidden = true end
            if not currentSquare(member) then hidden = true end
        
            local md = modDataOf(member)
            if md and (md.TDDUP_CorpseProxyHiddenBody == true or md.TDDUP_RenderHidden == true or md.TDDUP_RenderSuppressed == true) then
                hidden = true
            end
        
            return hidden == true
        end
        
        function Repair.force(member, player, reason, relocateNearPlayer)
            if not member then return false, "missing_member" end
        
            player = player or playerSafe(0)
            if isProjectRVInteriorContext(player, member) then
                if relocateNearPlayer == true then
                    return rvBringRebindNearPlayer(member, player, tostring(reason or "force") .. ":rv-interior")
                end
                return softRVVisibilityRestore(member, player, tostring(reason or "force") .. ":rv-interior")
            end
        
            clearStaleHiddenState(member, true)
        
            if relocateNearPlayer == true and player then
                local sq = safeSquareNearPlayer(player)
                if sq then
                    hardRebindToSquare(member, sq)
                end
            else
                local sq = currentSquare(member)
                if squareUsable(sq) then
                    pcall(function()
                        if sq.AddMovingObject then sq:AddMovingObject(member) end
                        if member.setCurrent then member:setCurrent(sq) end
                        if member.setSquare then member:setSquare(sq) end
                    end)
                end
            end
        
            strongModelRehydrate(member, currentSquare(member), tostring(reason or "manual") .. ":force")
        
            pcall(function()
                if player and member.faceThisObject then member:faceThisObject(player) end
            end)
        
            local t = tickNow()
            Repair._active.member = member
            Repair._active.untilTick = t + 360
            Repair._active.reason = tostring(reason or "manual")
            Repair._active.strongRetries = 18
            Repair._active.nextStrongTick = t + 2
            Repair._active.preserveOrder = false

            if Repair.ensureActiveTick then Repair.ensureActiveTick() end
        
            if t - tonumber(Repair._lastRepairLogTick or -9999) > 120 then
                Repair._lastRepairLogTick = t
                log("visibility repair applied reason=" .. tostring(reason or "manual")
                    .. " relocate=" .. tostring(relocateNearPlayer == true))
            end
        
            return true, "repaired"
        end
        
        
        -- HF67G3M51P3: passive Stay/Relax wake rehydrate.
        -- Preserves current order and location.  This is intentionally different
        -- from Repair.force(), whose aggressive mode is for Bring Me Along.
        function Repair.rehydrateInPlacePreserveOrder(member, player, reason)
            if not member then return false, "missing_member" end

            player = player or playerSafe(0)
            if isProjectRVInteriorContext(player, member) then
                return softRVVisibilityRestore(
                    member,
                    player,
                    tostring(reason or "passive-wake") .. ":rv-interior"
                )
            end

            clearStaleHiddenState(member, false)

            local sq = currentSquare(member)
            if squareUsable(sq) then
                pcall(function()
                    if sq.AddMovingObject then sq:AddMovingObject(member) end
                    if member.setCurrent then member:setCurrent(sq) end
                    if member.setSquare then member:setSquare(sq) end
                end)
            end

            strongModelRehydrate(
                member,
                sq,
                tostring(reason or "passive-wake") .. ":in-place"
            )

            pcall(function()
                if player and member.faceThisObject then member:faceThisObject(player) end
            end)

            local t = tickNow()
            Repair._active.member = member
            Repair._active.untilTick = t + 180
            Repair._active.reason = tostring(reason or "passive-wake")
            Repair._active.strongRetries = 8
            Repair._active.nextStrongTick = t + 2
            Repair._active.preserveOrder = true

            if Repair.ensureActiveTick then Repair.ensureActiveTick() end

            if t - tonumber(Repair._lastRepairLogTick or -9999) > 30 then
                Repair._lastRepairLogTick = t
                log("passive wake visibility rehydrate applied reason="
                    .. tostring(reason or "passive-wake")
                    .. " relocate=false preserveOrder=true")
            end

            return true, "rehydrated_in_place"
        end

        function Repair.refreshVisibleOnly(member, player, reason)
            if not member then return false, "missing_member" end
            player = player or playerSafe(0)
            if isProjectRVInteriorContext(player, member) then
                return softRVVisibilityRestore(member, player, tostring(reason or "refresh") .. ":rv-interior")
            end
        
            clearStaleHiddenState(member, false)
            if needsVisualRepair(member) then
                strongModelRehydrate(member, currentSquare(member), tostring(reason or "proximity") .. ":refresh")
            else
                restoreVisibleFlags(member)
            end
        
            pcall(function()
                if player and member.faceThisObject then member:faceThisObject(player) end
            end)
        
            local t = tickNow()
            if t - tonumber(Repair._lastRepairLogTick or -9999) > 120 then
                Repair._lastRepairLogTick = t
                log("visibility refresh applied reason=" .. tostring(reason or "proximity")
                    .. " relocate=false")
            end
        
            return true, "refreshed"
        end
        
        local nearbyHiddenBackupTick
        
        local function activeMaintenanceTick()
            local t = tickNow()
        
            -- Keep render flags alive for a few seconds after manual relocation/rebind.
            -- This is intentionally tiny: one cached spouse reference, no zombie scan, no pathing, no square search.
            if Repair._active.member and t <= tonumber(Repair._active.untilTick or -9999) then
                if Repair._active.member then
                    local activePlayer = playerSafe(0)
                    if isProjectRVInteriorContext(activePlayer, Repair._active.member) then
                        softRVVisibilityRestore(Repair._active.member, activePlayer, tostring(Repair._active.reason or "active") .. ":rv-active")
                        Repair._active.strongRetries = 0
                    else
                        clearStaleHiddenState(
                            Repair._active.member,
                            Repair._active.preserveOrder ~= true
                        )
                        restoreVisibleFlags(Repair._active.member)
                    end
        
                    if not isProjectRVInteriorContext(activePlayer, Repair._active.member)
                            and tonumber(Repair._active.strongRetries or 0) > 0
                            and t >= tonumber(Repair._active.nextStrongTick or -9999) then
                        Repair._active.strongRetries = tonumber(Repair._active.strongRetries or 0) - 1
                        Repair._active.nextStrongTick = t + 15
                        strongModelRehydrate(Repair._active.member, currentSquare(Repair._active.member),
                            tostring(Repair._active.reason or "active") .. ":delayed-retry")
                    end
                end
            elseif Repair._active.member then
                Repair._active.member = nil
                Repair._active.strongRetries = 0
                Repair._active.preserveOrder = false
            end
        
            -- HF12: no automatic nearby-hidden/model-rehydrate pulse during ordinary play.
            -- The unregistered spouse shell can legitimately report as detached from ModelManager,
            -- so treating that state as damage caused periodic strongModelRehydrate calls.
            -- Explicit Bring Me Along / RV / manual repair still use the existing repair functions.
        end
        
        nearbyHiddenBackupTick = function()
            -- Very low-frequency backup for cases where OnPlayerMove did not fire after a load.
            local player = playerSafe(0)
            local spouse = findKnownSpouse(0)
            if not player or not spouse then return end
            if isProjectRVInteriorContext(player, spouse) then return end
            if distanceSq2(player, spouse) > (64 * 64) then return end
        
            if needsVisualRepair(spouse) then
                Repair.refreshVisibleOnly(spouse, player, "backup-nearby-hidden-state")
            end
        end
        
        local function nowMs()
            local ms = 0
            pcall(function()
                if getTimestampMs then ms = tonumber(getTimestampMs()) or 0 end
            end)
            if ms <= 0 then
                ms = tickNow() * 50
            end
            return ms
        end
        
        local function bucketKeyFor(player)
            if not player then return nil end
            local x, y, z = nil, nil, 0
            pcall(function()
                x = tonumber(player:getX())
                y = tonumber(player:getY())
                z = tonumber(player:getZ()) or 0
            end)
            if not x or not y then return nil end
            local size = tonumber(Repair.proximityBucketTiles or 6) or 6
            if size < 1 then size = 1 end
            return tostring(math.floor(x / size)) .. ":" .. tostring(math.floor(y / size)) .. ":" .. tostring(math.floor(z))
        end
        
        local function proximityRefreshCheck(player, reason)
            local ms = nowMs()
            if ms - tonumber(Repair._proximity.lastMoveCheckMs or -999999) < tonumber(Repair.proximityMoveThrottleMs or 2000) then
                return
            end
            Repair._proximity.lastMoveCheckMs = ms
        
            player = player or playerSafe(0)
            if not player then return end
        
            local bucket = bucketKeyFor(player)
            if bucket and Repair._proximity.lastBucket == bucket then
                return
            end
            Repair._proximity.lastBucket = bucket
        
            local spouse = findKnownSpouse(0)
            if not spouse then return end
            if isProjectRVInteriorContext(player, spouse) then return end
        
            local d2 = distanceSq2(player, spouse)
            local far = tonumber(Repair.proximityFarTiles or 45) or 45
            local near = tonumber(Repair.proximityNearTiles or 22) or 22
            local far2 = far * far
            local near2 = near * near
        
            if d2 > far2 then
                if Repair._proximity.wasFar ~= true then
                    Repair._proximity.wasFar = true
                    Repair._proximity.farSinceMs = ms
                end
                return
            end
        
            if d2 <= near2 and Repair._proximity.wasFar == true then
                local farSince = tonumber(Repair._proximity.farSinceMs or ms) or ms
                local awayMs = ms - farSince
                local cooldownMs = ms - tonumber(Repair._proximity.lastRepairMs or -999999)
        
                Repair._proximity.wasFar = false
                Repair._proximity.farSinceMs = nil
        
                if awayMs < tonumber(Repair.proximityMinimumAwayMs or 30000) then return end
                if cooldownMs < tonumber(Repair.proximityCooldownMs or 60000) then return end
        
                Repair._proximity.lastRepairMs = ms
        
                -- This deliberately does not relocate the spouse and does not change orders.  It only
                -- forces the same render/alpha/cull repair that a save reload would naturally rebuild.
                Repair.refreshVisibleOnly(spouse, player, tostring(reason or "proximity-return")
                    .. " awayMs=" .. tostring(math.floor(awayMs)))
            end
        end
        
        local function installBringWrapper()
            if Repair._installed == true then return true end
            if not WolfCompanion or not WolfCompanion.BringMeAlong or type(WolfCompanion.BringMeAlong.perform) ~= "function" then
                return false
            end
        
            local Bring = WolfCompanion.BringMeAlong
            local oldPerform = Bring.perform
        
            Bring.perform = function(playerIndex, member)
                local ok, status = oldPerform(playerIndex, member)
        
                local player = playerSafe(playerIndex or 0)
                local spouse = member
                if not spouse or not isSpouseCandidate(player, spouse) then
                    spouse = findKnownSpouse(playerIndex or 0)
                end
        
                if spouse then
                    -- After Bring Me Along, always do a full render rebind.  The old command moved the
                    -- logical shell but could leave it scene-culled/alpha-hidden until save reload.
                    Repair.force(spouse, player, "bring-me-along:" .. tostring(status or ok), true)
                end
        
                return ok, status
            end
        
            if type(Bring.addContextOption) == "function" and Bring._v28bsVisibilityMenuWrapped ~= true then
                local oldAddContextOption = Bring.addContextOption
                Bring.addContextOption = function(sub, member, playerIndex, opts)
                    local option = oldAddContextOption(sub, member, playerIndex, opts)
                    if sub and member and isSpouseCandidate(playerSafe(playerIndex or 0), member)
                             then
                        local repairOption = sub:addOption("Repair spouse visibility now", { playerIndex = playerIndex or 0, member = member }, function(data)
                            local player = playerSafe(data and data.playerIndex or 0)
                            local spouse = data and data.member or nil
                            if spouse then
                                Repair.force(spouse, player, "manual-visibility-context", true)
                            end
                        end)
                        attachTooltip(repairOption, "For invisible spouses after long-distance travel, RV interiors, map teleports, or streamed chunks. Rebinds the existing spouse model near you without changing medical/relax/combat ownership.")
                    end
                    return option
                end
                Bring._v28bsVisibilityMenuWrapped = true
            end
        
            Repair._installed = true
            log("installed; wraps Bring me along and uses distance/model rehydrate visibility refresh")
            return true
        end
        
        if WolfCompanion and WolfCompanion.BringMeAlong then
            installBringWrapper()
        end
        
        if Events and Events.OnGameStart then
            Events.OnGameStart.Add(function()
                installBringWrapper()
            end)
        end
        
        -- HF12: automatic OnPlayerMove proximity rehydrate and EveryTenMinutes hidden-body
        -- repair are intentionally disabled.  Visibility repair is now explicit/event-driven only.
        Repair._moveHooked = false
        Repair._backupHooked = false
        
        Repair._tickFn = Repair._tickFn or function()
            if Repair._installed ~= true then installBringWrapper() end
            if Repair._active.member then
                activeMaintenanceTick()
            else
                if Events and Events.OnTick and Events.OnTick.Remove and Repair._tickHooked == true then
                    pcall(function() Events.OnTick.Remove(Repair._tickFn) end)
                end
                Repair._tickHooked = false
            end
        end

        function Repair.ensureActiveTick()
            if Repair._tickHooked == true then return true end
            if not (Events and Events.OnTick) then return false end
            Events.OnTick.Add(Repair._tickFn)
            Repair._tickHooked = true
            return true
        end
        
        log("loaded manualOnly=true automaticNearbyRepair=false automaticProximityRepair=false"
            .. " explicitBringRepair=true rvRepair=true delayedExplicitRetries=true renderWorldAttach=true")
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 008: ZZZZZZZZZZ_WC_BringMeAlongFix.lua =====

-- ===== BEGIN ABSORBED SOURCE 009: ZZZZZZZZZZZ_TDDUP_SpouseSnapshot.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- TDDUP Spouse Continuity Snapshot v28ef
        -- Saves a lightweight companion continuity record on save/autosave so users who
        -- temporarily disable the unified mod have an extra restore/audit source when
        -- they re-enable it. This does not spawn duplicates and does not own medical,
        -- relax, drag, proxy, or combat systems.
        TDDUPSpouseContinuitySnapshot = TDDUPSpouseContinuitySnapshot or {}
        local S = TDDUPSpouseContinuitySnapshot
        S.version = "0.1.36am-v28ef-spouse-continuity-active-player-guard"
        S.storeKey = "TDDUP_SpouseContinuitySnapshot_v1"
        S._lastLogTick = S._lastLogTick or -9999
        
        local function log(msg)
            print("[TDDUPSpouseContinuitySnapshot] " .. tostring(msg))
        end
        
        local function tickNow()
            local t = 0
            pcall(function()
                if TDDUPCompanionCore and TDDUPCompanionCore.state and TDDUPCompanionCore.state.tick ~= nil then
                    t = tonumber(TDDUPCompanionCore.state.tick or 0) or 0
                elseif getTimestampMs then
                    t = math.floor((tonumber(getTimestampMs()) or 0) / 50)
                end
            end)
            return t
        end
        
        local function store()
            if not ModData or not ModData.getOrCreate then return nil end
            local ok, data = pcall(function() return ModData.getOrCreate(S.storeKey) end)
            if not ok or type(data) ~= "table" then return nil end
            data.version = S.version
            data.snapshots = data.snapshots or {}
            return data
        end
        
        local function getMd(character)
            local md = nil
            pcall(function()
                if character and character.getModData then md = character:getModData() end
            end)
            return md
        end
        
        local function isActiveLocalPlayer(character)
            if not character then return false end
            local active = false
            pcall(function()
                if character.isLocalPlayer and character:isLocalPlayer() == true then active = true end
                if not active and getSpecificPlayer then
                    for i = 0, 3 do
                        local p = getSpecificPlayer(i)
                        if p and p == character then active = true; return end
                    end
                end
                if not active and getPlayer then
                    local p = getPlayer()
                    if p and p == character then active = true end
                end
            end)
            return active == true
        end
        
        local function isSpouseCandidate(character)
            if not character then return false end
            if isActiveLocalPlayer(character) == true then return false end
        
            local md = getMd(character)
            if not md then return false end
        
            local wcId = md.wolfCompanionId ~= nil and tostring(md.wolfCompanionId) or nil
            if md.wolfCompanionOriginalPlayer == true or wcId == "wolfcompanion_original_player" then
                return false
            end
        
            return md.wolfCompanionFrameworkAdopted == true
                or md.TDDUP_AdoptedExternalSpouse == true
                or md.TDDUP_IsPartnerNPC == true
                or md.TDDUP_CompanionActor == true
                or md.TDDUP_BrainId ~= nil
                or md.tddupCompanionId ~= nil
                or (wcId ~= nil and wcId ~= "wolfcompanion_original_player")
        end
        
        local function findSpouse()
            local npc = nil
            pcall(function()
                if TDDUPCompanionCore and TDDUPCompanionCore.state then
                    npc = TDDUPCompanionCore.state.npc
                end
            end)
            if isSpouseCandidate(npc) then return npc end
        
            if WolfCompanion and WolfCompanion.members then
                for i = 1, #WolfCompanion.members do
                    local m = WolfCompanion.members[i]
                    if isSpouseCandidate(m) then return m end
                end
            end
            return nil
        end
        
        local function descSnapshot(character)
            local out = {}
            pcall(function()
                local d = character and character.getDescriptor and character:getDescriptor() or nil
                if d then
                    if d.getForename then out.forename = d:getForename() end
                    if d.getSurname then out.surname = d:getSurname() end
                    if d.getProfession then out.profession = tostring(d:getProfession()) end
                    if d.getVoicePrefix then out.voicePrefix = tostring(d:getVoicePrefix()) end
                    if d.getVoiceType then out.voiceType = tostring(d:getVoiceType()) end
                    if d.getVoicePitch then out.voicePitch = tostring(d:getVoicePitch()) end
                end
            end)
            return out
        end
        
        local function positionSnapshot(character)
            local out = {}
            pcall(function()
                out.x = character:getX()
                out.y = character:getY()
                out.z = character:getZ()
                if character.getDir then out.dir = tostring(character:getDir()) end
            end)
            return out
        end
        
        local function brainSnapshot()
            local out = {}
            pcall(function()
                local st = TDDUPCompanionCore and TDDUPCompanionCore.state or nil
                local brain = st and st.brain or nil
                if brain then
                    out.order = tostring(brain.order or "")
                    out.requestedOrder = tostring(brain.requestedOrder or "")
                    out.lifeState = tostring(brain.lifeState or "")
                    out.lastAction = tostring(brain.lastAction or "")
                    out.relaxStatus = tostring(brain.relaxStatus or "")
                    out.needs = {}
                    if type(brain.needs) == "table" then
                        for k, v in pairs(brain.needs) do
                            if type(v) == "number" or type(v) == "string" or type(v) == "boolean" then
                                out.needs[tostring(k)] = v
                            end
                        end
                    end
                    out.shadowSurvival = {}
                    if type(brain.shadowSurvival) == "table" then
                        for k, v in pairs(brain.shadowSurvival) do
                            if type(v) == "number" or type(v) == "string" or type(v) == "boolean" then
                                out.shadowSurvival[tostring(k)] = v
                            end
                        end
                    end
                end
            end)
            return out
        end
        
        local function skillSnapshot(character)
            local out = {}
            local perkNames = {
                "Fitness","Strength","Sprinting","Lightfoot","Nimble","Sneak",
                "Axe","Blunt","SmallBlunt","LongBlade","SmallBlade","Spear","Maintenance",
                "Woodwork","Cooking","Farming","Doctor","Electricity","MetalWelding","Mechanics",
                "Tailoring","Aiming","Reloading","Fishing","Trapping","PlantScavenging",
                "Masonry","Pottery","Carving","Husbandry","Tracking","Blacksmith","Butchering","Glassmaking"
            }
            for _, name in ipairs(perkNames) do
                pcall(function()
                    if Perks and Perks[name] and character and character.getPerkLevel then
                        out[name] = tonumber(character:getPerkLevel(Perks[name]) or 0) or 0
                    end
                end)
            end
            return out
        end
        
        local function inventorySnapshot(character)
            local counts = {}
            pcall(function()
                local inv = character and character.getInventory and character:getInventory() or nil
                local items = inv and inv.getItems and inv:getItems() or nil
                if items then
                    for i = 0, items:size() - 1 do
                        local item = items:get(i)
                        if item then
                            local ft = nil
                            pcall(function()
                                if item.getFullType then ft = item:getFullType() end
                            end)
                            ft = ft or tostring(item)
                            counts[ft] = (counts[ft] or 0) + 1
                        end
                    end
                end
            end)
            return counts
        end
        
        local function wornSnapshot(character)
            local out = {}
            pcall(function()
                local worn = character and character.getWornItems and character:getWornItems() or nil
                if worn then
                    for i = 0, worn:size() - 1 do
                        local wi = worn:get(i)
                        local loc, ft = nil, nil
                        pcall(function() if wi and wi.getLocation then loc = tostring(wi:getLocation()) end end)
                        pcall(function()
                            local item = wi and wi.getItem and wi:getItem() or nil
                            if item and item.getFullType then ft = item:getFullType() end
                        end)
                        if loc or ft then table.insert(out, { location = loc or "", fullType = ft or "" }) end
                    end
                end
            end)
            return out
        end
        
        local function modDataSnapshot(character)
            local out = {}
            local md = getMd(character)
            if md then
                local allow = {
                    "wolfCompanionId","tddupCompanionId","TDDUP_BrainId",
                    "wolfCompanionFrameworkAdopted","TDDUP_AdoptedExternalSpouse",
                    "WolfBondSpouseId","WolfBondRelationshipId",
                    "TDDUP_LastNeedIntakeSource","TDDUP_LastNeedIntakeItem",
                    "TDDUP_LastVehicleStanceResetReason"
                }
                for _, key in ipairs(allow) do
                    local v = md[key]
                    if type(v) == "string" or type(v) == "number" or type(v) == "boolean" then
                        out[key] = v
                    end
                end
            end
            return out
        end
        
        function S.capture(reason)
            local data = store()
            if not data then return false, "no_moddata" end
        
            local spouse = findSpouse()
            if not spouse then return false, "no_spouse" end
        
            local md = getMd(spouse) or {}
            local id = tostring(md.wolfCompanionId or md.tddupCompanionId or md.TDDUP_BrainId or "spouse")
            local now = tickNow()
            local snap = {
                version = S.version,
                reason = tostring(reason or "manual"),
                tick = now,
                world = tostring(getWorld and getWorld() and getWorld():getWorld() or ""),
                gameMode = tostring(getWorld and getWorld() and getWorld():getGameMode() or ""),
                id = id,
                descriptor = descSnapshot(spouse),
                position = positionSnapshot(spouse),
                brain = brainSnapshot(),
                skills = skillSnapshot(spouse),
                inventoryCounts = inventorySnapshot(spouse),
                wornItems = wornSnapshot(spouse),
                modData = modDataSnapshot(spouse),
            }
        
            data.latest = snap
            data.snapshots[id] = snap
            data.lastId = id
        
            -- The existing WolfCompanion roster save is still the authoritative binary
            -- IsoPlayer save. Force it here too so appearance, inventory, XP, and skills
            -- are captured when the user autosaves before disabling the mod.
            pcall(function()
                if WolfCompanion and type(WolfCompanion.saveMemberToDisk) == "function" then
                    WolfCompanion.saveMemberToDisk(spouse)
                end
            end)
        
            pcall(function() if ModData and ModData.transmit then ModData.transmit(S.storeKey) end end)
        
            if now - tonumber(S._lastLogTick or -9999) > 900 or tostring(reason) == "OnSave" then
                S._lastLogTick = now
                log("saved snapshot reason=" .. tostring(reason or "manual")
                    .. " id=" .. tostring(id)
                    .. " inventoryTypes=" .. tostring((function(t) local c=0; for _ in pairs(t or {}) do c=c+1 end; return c end)(snap.inventoryCounts))
                    .. " worn=" .. tostring(#(snap.wornItems or {})))
            end
        
            return true, "saved"
        end
        
        function S.printLatest()
            local data = store()
            local latest = data and data.latest or nil
            if not latest then
                log("no latest spouse continuity snapshot")
                return
            end
            log("latest id=" .. tostring(latest.id)
                .. " reason=" .. tostring(latest.reason)
                .. " pos=" .. tostring(latest.position and latest.position.x) .. ","
                .. tostring(latest.position and latest.position.y) .. ","
                .. tostring(latest.position and latest.position.z))
        end
        
        if Events and Events.OnSave and S._saveHooked ~= true then
            Events.OnSave.Add(function() S.capture("OnSave") end)
            S._saveHooked = true
        end
        
        if Events and Events.EveryTenMinutes and S._tenMinuteHooked ~= true then
            Events.EveryTenMinutes.Add(function() S.capture("EveryTenMinutes") end)
            S._tenMinuteHooked = true
        end
        
        if Events and Events.OnGameStart and S._gameStartHooked ~= true then
            Events.OnGameStart.Add(function() S.capture("OnGameStart") end)
            S._gameStartHooked = true
        end
        
        log("loaded " .. S.version .. " autosaveSnapshot=true rosterBinarySaveAlso=true restoreAuditRecord=true")
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 009: ZZZZZZZZZZZ_TDDUP_SpouseSnapshot.lua =====

-- ===== BEGIN ABSORBED SOURCE 012: ZZZZZZZZZZZZZZZZZ_TDDUP_FlatWheel.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- TDDUP flat spouse command wheel
        -- v28dd: stability hotfix; safe spouse lookup, direct inventory opener, no firearm/follow-distance UI.
        
        
        WolfCompanion = WolfCompanion or {}
        WolfCompanion.CommandWheel = WolfCompanion.CommandWheel or {}
        
        local Wheel = WolfCompanion.CommandWheel
        Wheel.flatVersion = "0.1.36bv-v1.1.2-reciprocal-passive-orders"
        
        local TALK_RANGE = 14.0
        local YELL_RANGE = 26.0
        local GEAR_RANGE = 5.0
        local NEED_RADIO_LINE = "We need working radios from this far away."
        
        local ICON_PATHS = {
            talk = "media/ui/TDDUPCommandWheel/TDDUP_UI_Talk.png",
            whisper = "media/ui/TDDUPCommandWheel/TDDUP_UI_Whisper.png",
            yell = "media/ui/TDDUPCommandWheel/TDDUP_UI_Yell.png",
            main = "media/ui/TDDUPCommandWheel/TDDUP_UI_Main.png",
            follow = "media/ui/TDDUPCommandWheel/TDDUP_UI_Follow.png",
            hold = "media/ui/TDDUPCommandWheel/TDDUP_UI_Stay.png",
            status = "media/ui/TDDUPCommandWheel/TDDUP_UI_Status.png",
            gear = "media/ui/TDDUPCommandWheel/TDDUP_UI_Inventory.png",
            production = "media/ui/TDDUPCommandWheel/TDDUP_UI_Production.png",
            relationship = "media/ui/TDDUPCommandWheel/TDDUP_UI_Relationship.png",
            affection = "media/ui/TDDUPCommandWheel/TDDUP_UI_Affection.png",
            kiss = "media/ui/TDDUPCommandWheel/TDDUP_UI_Kiss.png",
            holdHands = "media/ui/TDDUPCommandWheel/TDDUP_UI_HoldHands.png",
            hug = "media/ui/TDDUPCommandWheel/TDDUP_UI_Hug.png",
            reassure = "media/ui/TDDUPCommandWheel/TDDUP_UI_Reassure.png",
            emptyHands = "media/ui/TDDUPCommandWheel/TDDUP_UI_EmptyHands.png",
            switchSpouse = "media/ui/TDDUPCommandWheel/TDDUP_UI_SwitchSpouse.png",
            switchBack = "media/ui/TDDUPCommandWheel/TDDUP_UI_SwitchBack.png",
            household = "media/ui/TDDUPCommandWheel/TDDUP_UI_Household.png",
            farm = "media/ui/TDDUPCommandWheel/TDDUP_UI_Farm.png",
            treat = "media/ui/TDDUPCommandWheel/TDDUP_UI_Treat.png",
            weapon = "media/ui/TDDUPCommandWheel/TDDUP_UI_Melee.png",
            close_doors = "media/ui/TDDUPCommandWheel/TDDUP_CMD_close_doors.png",
            close_windows = "media/ui/TDDUPCommandWheel/TDDUP_CMD_close_windows.png",
            draw_curtains = "media/ui/TDDUPCommandWheel/TDDUP_CMD_draw_curtains.png",
            open_curtains = "media/ui/TDDUPCommandWheel/TDDUP_CMD_open_curtains.png",
            wash = "media/ui/TDDUPCommandWheel/TDDUP_CMD_wash.png",
            watch_tv = "media/ui/TDDUPCommandWheel/TDDUP_CMD_watch_tv.png",
            listen_radio = "media/ui/TDDUPCommandWheel/TDDUP_CMD_listen_radio.png",
            lights_on = "media/ui/TDDUPCommandWheel/TDDUP_CMD_lights_on.png",
            lights_off = "media/ui/TDDUPCommandWheel/TDDUP_CMD_lights_off.png",
            electronics_off = "media/ui/TDDUPCommandWheel/TDDUP_CMD_electronics_off.png",
            laundry = "media/ui/TDDUPCommandWheel/TDDUP_CMD_laundry.png",
            farm_animals_simple = "media/ui/TDDUPCommandWheel/TDDUP_CMD_farm_animals_simple.png",
            farm_crops_simple = "media/ui/TDDUPCommandWheel/TDDUP_CMD_farm_crops_simple.png",
            farm_water_simple = "media/ui/TDDUPCommandWheel/TDDUP_CMD_farm_water_simple.png",
            farm_harvest = "media/ui/TDDUPCommandWheel/TDDUP_CMD_farm_harvest.png",
            farm_feed_simple = "media/ui/TDDUPCommandWheel/TDDUP_CMD_farm_feed_simple.png",
            farm_troughs_simple = "media/ui/TDDUPCommandWheel/TDDUP_CMD_farm_troughs_simple.png",
            farm_pet = "media/ui/TDDUPCommandWheel/TDDUP_CMD_farm_pet.png",
            farm_eggs = "media/ui/TDDUPCommandWheel/TDDUP_CMD_farm_eggs.png",
            farm_milk = "media/ui/TDDUPCommandWheel/TDDUP_CMD_farm_milk.png",
            farm_maintain_simple = "media/ui/TDDUPCommandWheel/TDDUP_CMD_farm_maintain_simple.png",
            farm_maintain = "media/ui/TDDUPCommandWheel/TDDUP_CMD_farm_maintain.png",
            farm_stop = "media/ui/TDDUPCommandWheel/TDDUP_CMD_farm_stop.png",
        }
        
        local function safe(label, fn, fallback)
            local ok, result = pcall(fn)
            if ok then return result end
            if WolfCompanion and WolfCompanion.log then
                WolfCompanion.log("flat wheel safe failed " .. tostring(label) .. ": " .. tostring(result))
            end
            return fallback
        end
        
        local function icon(name)
            if getTexture and ICON_PATHS[name] then
                local ok, tex = pcall(function() return getTexture(ICON_PATHS[name]) end)
                if ok then return tex end
            end
            return nil
        end
        
        local function normalizePlayerNum(playerNum)
            local n = tonumber(playerNum) or 0
            if n < 0 or n > 3 then n = 0 end
            return n
        end
        
        local function playerObj(playerNum)
            playerNum = normalizePlayerNum(playerNum)
            local p = nil
            if getSpecificPlayer then
                local ok, result = pcall(function() return getSpecificPlayer(playerNum) end)
                if ok then p = result end
            end
            if not p and getPlayer then
                local ok, result = pcall(function() return getPlayer() end)
                if ok then p = result end
            end
            return p
        end
        
        local function sayActor(actor, text, key)
            if not actor or not text then return end
            local line = tostring(text or "")
            if WolfBond and WolfBond.PetNames and WolfBond.PetNames.renderForCharacter then
                line = safe("petName.render", function() return WolfBond.PetNames.renderForCharacter(actor, line) end, line)
            end
            if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
                local rendered = safe("pairedDialogue.say", function()
                    return WolfBond.PairedDialogue.say(actor, line, nil, {
                        immediate = true,
                        source = "companion.flat_command",
                        priority = 90,
                    })
                end, false)
                if rendered ~= false then return end
                return
            end
            if WolfCompanion and WolfCompanion.sayDialogue then
                safe("sayDialogue", function()
                    WolfCompanion.sayDialogue(actor, "flatCommand." .. tostring(key or "line"), line, { cooldownKey = "flatCommand." .. tostring(key or "line"), cooldownTicks = 15 })
                end, nil)
            elseif actor.Say then
                safe("actor.Say", function() actor:Say(line) end, nil)
            end
        end
        
        local function sayPlayer(player, text)
            if not player or not text then return end
            if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
                local ok = safe("pairedDialogue.sayPlayer", function()
                    local result = WolfBond.PairedDialogue.say(player, tostring(text or ""), "player", {
                        immediate = true,
                        source = "companion.player_command",
                        priority = 90,
                    })
                    return result ~= false
                end, false)
                if ok == true then return end
                return
            end
            if player.Say then
                safe("player.Say", function() player:Say(tostring(text or "")) end, nil)
            elseif WolfCompanion and WolfCompanion.log then
                WolfCompanion.log(tostring(text or ""))
            end
        end
        
        local function centerRadial(menu, playerNum)
            if not menu then return end
            playerNum = playerNum or 0
            local x = getPlayerScreenLeft(playerNum)
            local y = getPlayerScreenTop(playerNum)
            local w = getPlayerScreenWidth(playerNum)
            local h = getPlayerScreenHeight(playerNum)
            x = x + w / 2
            y = y + h / 2
            menu:setX(x - menu:getWidth() / 2)
            menu:setY(y - menu:getHeight() / 2)
        end
        
        local function displayRadial(menu, playerNum)
            if not menu then return end
            centerRadial(menu, playerNum or 0)
            menu:addToUIManager()
            if JoypadState and JoypadState.players and JoypadState.players[(playerNum or 0) + 1] then
                menu:setHideWhenButtonReleased(Joypad.DPadDown)
                setJoypadFocus(playerNum or 0, menu)
                local p = playerObj(playerNum or 0)
                if p and p.setJoypadIgnoreAimUntilCentered then
                    p:setJoypadIgnoreAimUntilCentered(true)
                end
            end
        end
        
        local function commandSurfaceMode()
            if WolfBond and WolfBond.DialogueOptions and type(WolfBond.DialogueOptions.getCommandUIMode) == "function" then
                local ok, mode = pcall(function() return WolfBond.DialogueOptions.getCommandUIMode() end)
                if ok and (mode == "radial" or mode == "context" or mode == "both") then return mode end
            end
            local cfg = WolfCompanion and WolfCompanion.Config and WolfCompanion.Config.spouseCommandUIMode or nil
            if cfg == "radial" or cfg == "context" or cfg == "both" then return cfg end
            local sv = SandboxVars and (SandboxVars.MarriageCompanion or SandboxVars.TDDUP or SandboxVars.TDDUPMarriageCompanion or SandboxVars.TillDeathDoUsPart or SandboxVars.WolfBond) or nil
            local raw = sv and (sv.SpouseCommandUIMode or sv.CommandUIMode or sv.CommandUI) or nil
            local s = string.lower(tostring(raw or ""))
            s = s:gsub("%s+", "")
            if raw == 2 or raw == "2" or s == "context" or s == "rightclick" or s == "contextonly" then return "context" end
            if raw == 3 or raw == "3" or s == "both" then return "both" end
            return "radial"
        end
        
        local function radialCommandsEnabled()
            local mode = commandSurfaceMode()
            return mode == "radial" or mode == "both"
        end
        
        local function contextCommandsEnabled()
            local mode = commandSurfaceMode()
            return mode == "context" or mode == "both"
        end
        
        local function mdOf(member)
            if member and member.getModData then
                local ok, md = pcall(function() return member:getModData() end)
                if ok then return md end
            end
            return nil
        end
        
        local function knownSpouse(playerNum)
            local npc = nil
            safe("core.state.npc", function()
                if TDDUPCompanionCore and TDDUPCompanionCore.state then npc = TDDUPCompanionCore.state.npc end
            end, nil)
            if npc then return npc end

            local D = WolfBond and WolfBond.DirectControl or nil
            if D and D.bondedSpouse then
                local player = playerObj(normalizePlayerNum(playerNum or 0))
                if D.bondedSpouse ~= player then return D.bondedSpouse end
            end

            if WolfCompanion and WolfCompanion.BringMeAlong
                and type(WolfCompanion.BringMeAlong.findKnownSpouse) == "function" then
                npc = safe("bring.findKnownSpouse", function()
                    return WolfCompanion.BringMeAlong.findKnownSpouse(playerNum or 0)
                end, nil)
                if npc then return npc end
            end
            return nil
        end
        
        local function distSq(a, b)
            if not a or not b or not a.getX or not b.getX then return nil end
            local ax, ay, az = a:getX(), a:getY(), a:getZ()
            local bx, by, bz = b:getX(), b:getY(), b:getZ()
            if math.floor(tonumber(az or 0) or 0) ~= math.floor(tonumber(bz or 0) or 0) then return 9999999 end
            local dx, dy = ax - bx, ay - by
            return dx * dx + dy * dy
        end
        
        local function distanceTiles(a, b)
            local d2 = distSq(a, b)
            if not d2 then return 99999 end
            return math.sqrt(d2)
        end
        
        local function commandVoiceProfile(distance)
            distance = tonumber(distance) or 99999
            if distance <= 3.0 then
                return { mode = "quiet", radius = 4, volume = 5 }
            elseif distance <= 8.0 then
                return { mode = "talk", radius = 10, volume = 10 }
            elseif distance <= TALK_RANGE then
                return { mode = "raised", radius = 18, volume = 18 }
            elseif distance <= YELL_RANGE then
                return { mode = "yell", radius = 30, volume = 30 }
            end
            return { mode = "radio-required", radius = 0, volume = 0 }
        end
        
        local function applyCommandVoiceSound(player, member, reach, distance, command)
            if not player or not member then return end
            reach = tostring(reach or "")
            if reach == "radio_ready" or reach == "radio_link" then
                return
            end
        
            local profile = commandVoiceProfile(distance)
            if not profile or tonumber(profile.radius or 0) <= 0 then return end
        
            local md = mdOf(member)
            if md then
                md.TDDUPLastCommandVoiceMode = tostring(profile.mode)
                md.TDDUPLastCommandVoiceRadius = tonumber(profile.radius) or 0
                md.TDDUPLastCommandVoiceCommand = tostring(command or "")
            end
        
            if addSound then
                safe("commandVoice.addSound", function()
                    addSound(player, player:getX(), player:getY(), player:getZ(), math.floor(profile.radius), math.floor(profile.volume or profile.radius))
                end, nil)
            end
        end
        
        local function itemFullType(item)
            return safe("itemFullType", function()
                if item and item.getFullType then return item:getFullType() end
                if item and item.getType then return item:getType() end
            end, "")
        end
        
        local function itemCategory(item)
            return tostring(safe("itemCategory", function()
                if item and item.getCategory then return item:getCategory() end
            end, ""))
        end
        
        local function isFirearmItem(item)
            local full = string.lower(tostring(itemFullType(item) or ""))
            local cat = string.lower(itemCategory(item))
            if cat:find("firearm", 1, true) then return true end
            return full:find("firearm", 1, true)
                or full:find("pistol", 1, true)
                or full:find("revolver", 1, true)
                or full:find("rifle", 1, true)
                or full:find("shotgun", 1, true)
                or full:find("carbine", 1, true)
                or full:find("assault", 1, true)
        end
        
        local function looksMeleeWeapon(item)
            if not item or isFirearmItem(item) then return false end
            local cat = string.lower(itemCategory(item))
            if cat == "weapon" or cat:find("weapon", 1, true) then return true end
            local swing = safe("swingAnim", function() if item.getSwingAnim then return item:getSwingAnim() end end, nil)
            if swing and tostring(swing) ~= "" then return true end
            local maxDamage = tonumber(safe("maxDamage", function() if item.getMaxDamage then return item:getMaxDamage() end end, 0)) or 0
            return maxDamage > 0
        end
        
        function Wheel.spouseHasMeleeReady(member)
            if not member then return false end
            local p = safe("primary", function() if member.getPrimaryHandItem then return member:getPrimaryHandItem() end end, nil)
            local s = safe("secondary", function() if member.getSecondaryHandItem then return member:getSecondaryHandItem() end end, nil)
            return looksMeleeWeapon(p) or looksMeleeWeapon(s)
        end
        
        function Wheel.spouseHasMeleeInInventory(member)
            if not member or not member.getInventory then return false end
            local inv = safe("inventory", function() return member:getInventory() end, nil)
            local items = inv and inv.getItems and safe("inventoryItems", function() return inv:getItems() end, nil) or nil
            if not items or not items.size then return false end
            for i = 0, items:size() - 1 do
                local item = items:get(i)
                if looksMeleeWeapon(item) then return true end
            end
            return false
        end
        
        local function findSpouse(playerNum, maxRange, explicit, allowKnown)
            local player = playerObj(normalizePlayerNum(playerNum or 0))

            local function acceptable(member)
                if not member or member == player then return false end

                local D = WolfBond and WolfBond.DirectControl or nil
                if D and D.bondedSpouse and member == D.bondedSpouse then return true end

                local Q = WolfCompanion and WolfCompanion.PlayerIdentityQuarantine or nil
                if Q and type(Q.isForbiddenSpouseTarget) == "function" then
                    local ok, forbidden = pcall(Q.isForbiddenSpouseTarget, member, player)
                    if ok and forbidden == true then return false end
                end
                return true
            end

            if acceptable(explicit) then return explicit end
            local member = nil
            if Wheel and type(Wheel.findSpouseInRange) == "function" then
                member = Wheel.findSpouseInRange(playerNum or 0, maxRange or TALK_RANGE, nil)
                if acceptable(member) then return member end
            end
            if WolfCompanion and type(WolfCompanion.findNearbyInactiveMember) == "function" then
                -- v28dd: this legacy helper takes player index, not range. Passing 14 here
                -- caused getSpecificPlayer(14) and crashed the radial on B42.
                member = safe("findNearbyInactiveMember", function()
                    return WolfCompanion.findNearbyInactiveMember(normalizePlayerNum(playerNum or 0))
                end, nil)
                if acceptable(member) then return member end
            end
            if allowKnown == true then
                member = knownSpouse(playerNum or 0)
                if acceptable(member) then return member end
            end
            return nil
        end
        
        local function radiosReady(player, member)
            if WolfBond and WolfBond.RadioComms and type(WolfBond.RadioComms.radiosReady) == "function" then
                local ok, ready, reason = pcall(function() return WolfBond.RadioComms.radiosReady(player, member) end)
                if ok then return ready == true, reason end
            end
            return false, "no_radio_bridge"
        end
        
        local function radioLinkActive(player, member)
            if WolfBond and WolfBond.RadioComms and type(WolfBond.RadioComms.chatterLinkActive) == "function" then
                local ok, active = pcall(function() return WolfBond.RadioComms.chatterLinkActive(player, member) end)
                if ok then return active == true end
            end
            return false
        end
        
        local function commandReach(player, member, closeOnly)
            if not player or not member then return false, "no_pair" end
            local d = distanceTiles(player, member)
            if closeOnly == true then
                if d <= GEAR_RANGE then return true, "near", d end
                return false, "too_far_close", d
            end
        
            if d <= TALK_RANGE then return true, "voice", d end
        
            -- Radios prevent shouting when distance is beyond normal speaking range.
            if radioLinkActive(player, member) then return true, "radio_link", d end
            local ready, reason = radiosReady(player, member)
            if ready == true then return true, "radio_ready", d end
        
            -- No radio: allow a yelled command inside the practical hearing range and
            -- create a real world sound radius based on the spouse distance.
            if d <= YELL_RANGE then return true, "voice", d end
        
            return false, reason or "too_far", d
        end
        
        local function tellNeedRadio(player)
            sayPlayer(player, NEED_RADIO_LINE)
        end

        local function tellSpouseUnavailable(player)
            sayPlayer(player, "I can't find my spouse right now.")
        end
        
        local function clearRelaxLike(md)
            md.wolfCompanionRelaxActive = false
            md.wolfCompanionRelax = nil
            md.wolfCompanionRelaxHeldStay = nil
            md.wolfCompanionRelaxAnchorBuilding = nil
            md.wolfCompanionRelaxDefenseTicks = nil
            md.wolfCompanionRelaxThreat = nil
            md.wolfCompanionRelaxNeed = nil
            md.wolfCompanionRelaxPhase = nil
            md.TDDUP_RelaxExternalHold = false
            md.TDDUP_RelaxExternalHoldTick = nil
            md.TDDUPRelaxBridgeSuppressTick = nil
            md.TDDUPRelaxNeutralSelfCareTick = nil
        end
        
        local function clearHoldLike(md)
            md.wolfCompanionStayMode = false
            md.wolfCompanionStayHoldTicks = 0
            md.wolfCompanionGuardPositionActive = false
            md.wolfCompanionGuardPosition = nil
        end
        
        function Wheel.sanitizeSavedCommandState(member, desired)
            local md = mdOf(member)
            if not md then return end
            desired = tostring(desired or "")
            if desired == "follow" then
                clearRelaxLike(md)
                clearHoldLike(md)
                md.wolfCompanionCommand = "follow"
                md.TDDUPCommandUiLastExplicitOrder = "follow"
            elseif desired == "hold" then
                clearRelaxLike(md)
                md.wolfCompanionRelaxActive = false
                md.TDDUPCommandUiLastExplicitOrder = "hold"
            elseif desired == "relax" then
                -- v1.1 streamline: Relax no longer exists. Treat any legacy caller
                -- exactly like Stay so old saves/scripts cannot revive the old state machine.
                clearRelaxLike(md)
                md.roamFollow = nil
                md.wolfCompanionCommand = "stay"
                md.wolfCompanionStayMode = true
                md.wolfCompanionStayHoldTicks = math.max(tonumber(md.wolfCompanionStayHoldTicks) or 0, 240)
                md.wolfCompanionGuardPositionActive = false
                md.wolfCompanionGuardPosition = nil
                md.TDDUPCommandUiLastExplicitOrder = "hold"
            else
                local cmd = tostring(md.wolfCompanionCommand or "")
                if cmd == "follow" or md.roamFollow ~= nil then
                    clearRelaxLike(md)
                    clearHoldLike(md)
                elseif cmd == "guardposition" or cmd == "stay" or md.wolfCompanionStayMode == true or md.wolfCompanionGuardPositionActive == true then
                    clearRelaxLike(md)
                elseif cmd == "relax" or md.wolfCompanionRelaxActive == true then
                    clearRelaxLike(md)
                    md.roamFollow = nil
                    md.wolfCompanionCommand = "stay"
                    md.wolfCompanionStayMode = true
                    md.wolfCompanionStayHoldTicks = math.max(tonumber(md.wolfCompanionStayHoldTicks) or 0, 240)
                    md.wolfCompanionGuardPositionActive = false
                    md.wolfCompanionGuardPosition = nil
                    md.TDDUPCommandUiLastExplicitOrder = "hold"
                end
            end
            md.TDDUPCommandUiStateMigratedVersion = tostring(Wheel.flatVersion)
        end
        
        function Wheel.getSpouseOrderState(member)
            local md = mdOf(member)
            if not md then return "unknown" end
            Wheel.sanitizeSavedCommandState(member, nil)
            if md.wolfCompanionGuardPositionActive == true then return "hold" end
            if md.wolfCompanionStayMode == true then return "hold" end
            if tostring(md.wolfCompanionCommand or "") == "guardposition" or tostring(md.wolfCompanionCommand or "") == "stay" then return "hold" end
            if tostring(md.wolfCompanionCommand or "") == "follow" or md.roamFollow ~= nil then return "follow" end
            return "unknown"
        end
        
        function Wheel.spouseHasHeldItem(member)
            if not member then return false end
            local p = safe("primary", function() if member.getPrimaryHandItem then return member:getPrimaryHandItem() end end, nil)
            local s = safe("secondary", function() if member.getSecondaryHandItem then return member:getSecondaryHandItem() end end, nil)
            return p ~= nil or s ~= nil
        end
        
        -- v28dd: follow-distance UI removed. Movement spacing is source-owned.
        
        function Wheel.issueEmptyHands(data)
            data = data or {}
            local playerNum = normalizePlayerNum(data.playerNum or data.playerIndex or 0)
            local player = playerObj(playerNum)
            local member = findSpouse(playerNum, TALK_RANGE, data.member, true)
            if not member then tellSpouseUnavailable(player); return false, "spouse_unresolved" end
            local okReach, reach, distance = commandReach(player, member, false)
            if not okReach then tellNeedRadio(player); return false end
            applyCommandVoiceSound(player, member, reach, distance, "empty_hands")
            if not Wheel.spouseHasHeldItem(member) then
                sayPlayer(player, "Their hands are already clear.")
                return false
            end
            if TDDUPCompanionCore and type(TDDUPCompanionCore.UnequipSpouseHeldItems) == "function" then
                return TDDUPCompanionCore.UnequipSpouseHeldItems(playerNum, member)
            end
            safe("clearPrimary", function() if member.setPrimaryHandItem then member:setPrimaryHandItem(nil) end end, nil)
            safe("clearSecondary", function() if member.setSecondaryHandItem then member:setSecondaryHandItem(nil) end end, nil)
            safe("resetModel", function() if member.resetModel then member:resetModel() end end, nil)
            sayPlayer(player, "Spouse cleared their hands.")
            return true
        end
        
        function Wheel.issueEquipMelee(data)
            data = data or {}
            local playerNum = normalizePlayerNum(data.playerNum or data.playerIndex or 0)
            local player = playerObj(playerNum)
            local member = findSpouse(playerNum, TALK_RANGE, data.member, true)
            if not member then tellSpouseUnavailable(player); return false, "spouse_unresolved" end
            local okReach, reach, distance = commandReach(player, member, false)
            if not okReach then tellNeedRadio(player); return false end
            applyCommandVoiceSound(player, member, reach, distance, "equip_melee")
        
            if Wheel.spouseHasMeleeReady(member) then
                sayPlayer(player, "They already have a melee weapon ready.")
                return false
            end
            if not Wheel.spouseHasMeleeInInventory(member) then
                sayPlayer(player, "They don't have a melee weapon to equip.")
                return false
            end
        
            if TDDUPCompanionCore and type(TDDUPCompanionCore.EquipBestWeapon) == "function" then
                return TDDUPCompanionCore.EquipBestWeapon(playerNum, "melee")
            end
            sayPlayer(player, "I can't equip their melee weapon right now.")
            return false
        end
        
        function Wheel.issueFlatStatus(data)
            data = data or {}
            local playerNum = normalizePlayerNum(data.playerNum or data.playerIndex or 0)
            local player = playerObj(playerNum)
            local member = findSpouse(playerNum, TALK_RANGE, data.member, true)
            if not member then tellSpouseUnavailable(player); return false, "spouse_unresolved" end
            local okReach, reach, distance = commandReach(player, member, false)
            if not okReach then tellNeedRadio(player); return false end
            applyCommandVoiceSound(player, member, reach, distance, "status")
            if reach == "radio_ready" or reach == "radio_link" then
                if WolfBond and WolfBond.RadioComms and type(WolfBond.RadioComms.issue) == "function" then
                    return WolfBond.RadioComms.issue(playerNum, "status")
                end
            end

            local md = mdOf(member) or {}
            local reply = "I'm here."
            if md.wolfCompanionGuardPositionActive == true or tostring(md.wolfCompanionCommand or "") == "guardposition"
                or md.wolfCompanionStayMode == true or tostring(md.wolfCompanionCommand or "") == "stay"
            then
                reply = "I'm holding position."
            elseif tostring(md.wolfCompanionCommand or "") == "follow" or md.roamFollow ~= nil then
                reply = "I'm with you."
            end

            -- HF52: one owner for the full manual exchange. This prevents the
            -- player question, spouse answer, passive affection and family scenes
            -- from rendering on top of one another. Existing queued scenes pause.
            local PD = WolfBond and WolfBond.PairedDialogue or nil
            local owner = "manual.relationship_status"
            if PD and type(PD.acquireDialogueLease) == "function" and type(PD.say) == "function" then
                local leased = PD.acquireDialogueLease(owner, 420)
                if leased ~= true then return false, "dialogue_busy" end

                local q1 = PD.say(player, "How are you holding up?", nil, {
                    priority = 100,
                    source = owner .. ".player",
                    leaseOwner = owner,
                })
                local q2 = PD.say(member, reply, nil, {
                    priority = 100,
                    source = owner .. ".spouse",
                    leaseOwner = owner,
                    deferTicks = 90,
                    releaseLeaseAfter = true,
                    releaseLeaseGraceTicks = 35,
                })
                if q1 == false or q2 == false then
                    PD.releaseDialogueLease(owner, 0)
                    return false, "dialogue_queue_failed"
                end
                return true, "serialized_relationship_status"
            end

            -- Compatibility fallback only if the paired-dialogue service failed to load.
            sayPlayer(player, "How are you holding up?")
            sayActor(member, reply, "status")
            return true, "fallback_unserialized"
        end
        
        local function issueDirectOrder(playerNum, member, command)
            if not member then return false end
            Wheel.sanitizeSavedCommandState(member, command)
            if command == "follow" then
                if WolfCompanion and WolfCompanion.commandFollow then WolfCompanion.commandFollow(member); return true end
            elseif command == "hold" then
                if WolfCompanion and WolfCompanion.commandGuardPosition then WolfCompanion.commandGuardPosition(member); return true end
                if WolfCompanion and WolfCompanion.commandStay then WolfCompanion.commandStay(member); return true end
            end
            return false
        end
        
        local HOUSEHOLD_COMMANDS = {
            { id = "close_doors",   label = "Close Doors" },
            { id = "close_windows", label = "Close Windows" },
            { id = "draw_curtains", label = "Draw Curtains" },
            { id = "open_curtains", label = "Open Curtains" },
            { id = "wash",          label = "Wash" },
            { id = "watch_tv",        label = "Watch TV" },
            { id = "listen_radio",    label = "Listen to Radio" },
            { id = "lights_on",       label = "Turn On All Lights" },
            { id = "lights_off",      label = "Turn Off All Lights" },
            { id = "electronics_off", label = "Turn Off Electronics" },
            { id = "laundry",         label = "Do Laundry" },
        }

        -- Farm orders live in their own wheel/context branch; keep IDs unchanged.
        local FARM_COMMANDS = {
            { id = "farm_animals_simple",label = "Farm: Tend Animals (Simplified)" },
            { id = "farm_crops_simple",  label = "Farm: Tend Crops (Simplified)" },
            { id = "farm_water_simple",  label = "Farm: Water Crops (Simplified)" },
            { id = "farm_harvest",       label = "Farm: Harvest Nearby Crops" },
            { id = "farm_feed_simple",   label = "Farm: Refill Feed (Simplified)" },
            { id = "farm_troughs_simple",label = "Farm: Refill Water (Simplified)" },
            { id = "farm_pet",           label = "Farm: Pet Nearby Animals" },
            { id = "farm_eggs",          label = "Farm: Gather Nearby Eggs" },
            { id = "farm_milk",          label = "Farm: Milk Nearby Animals" },
            { id = "farm_maintain_simple",label = "Farm: Stay & Maintain (Simplified)" },
            { id = "farm_maintain",      label = "Farm: Stay & Collect (No Auto-Supplies)" },
            { id = "farm_stop",       label = "Farm: Stop Duties" },
        }

        local function issueHouseholdCommand(data, command)
            data = data or {}
            local playerNum = normalizePlayerNum(data.playerNum or data.playerIndex or 0)
            local player = playerObj(playerNum)
            local isFarm = string.sub(tostring(command or ""), 1, 5) == "farm_"
            local taskName = isFarm and "farm" or "household"
            local member = findSpouse(playerNum, GEAR_RANGE, data.member, true)
            if not member then
                sayPlayer(player, "I need to be closer to give that " .. taskName .. " command.")
                return false, "spouse_not_in_household_range"
            end

            -- Household/farm jobs are local physical work, never radio/yell orders.
            local okReach, reach, distance = commandReach(player, member, true)
            if not okReach then
                sayPlayer(player, "I need to be closer to give that " .. taskName .. " command.")
                return false, "household_requires_local_spouse"
            end
            applyCommandVoiceSound(player, member, reach, distance, "household")

            if isFarm then
                if TDDUPFarmCommands and type(TDDUPFarmCommands.issue)=="function" then
                    local ok, result, why = pcall(TDDUPFarmCommands.issue,member,command)
                    if not ok then
                        print("[TDDUP Farm UI] issue failed command="..tostring(command).." err="..tostring(result))
                        return false,"farm_issue_error"
                    end
                    return result,why
                end
                sayPlayer(player,"The farm commands module is unavailable.")
                return false,"farm_module_unavailable"
            end
            if TDDUPHousehold and type(TDDUPHousehold.issue) == "function" then
                local ok, result, reason = pcall(TDDUPHousehold.issue, member, command, playerNum)
                if not ok then
                    print("[TDDUP Household UI] issue error command=" .. tostring(command) .. " err=" .. tostring(result))
                    return false, "household_issue_error"
                end
                return result, reason
            end
            if TDDUPRelaxation and type(TDDUPRelaxation.issueHouseholdCommand) == "function" then
                local ok, result, reason = pcall(TDDUPRelaxation.issueHouseholdCommand, member, command, playerNum)
                if not ok then
                    print("[TDDUP Household UI] compat issue error command=" .. tostring(command) .. " err=" .. tostring(result))
                    return false, "household_issue_error"
                end
                return result, reason
            end

            sayPlayer(player, "The household command module is not available.")
            return false, "household_module_unavailable"
        end

        local function openHouseholdWheel(data)
            data = data or {}
            local playerNum = normalizePlayerNum(data.playerNum or data.playerIndex or 0)
            local menu = getPlayerRadialMenu and getPlayerRadialMenu(playerNum) or nil
            if not menu then return false end
            local member = findSpouse(playerNum, GEAR_RANGE, data.member, true)
            if not member then
                sayPlayer(playerObj(playerNum), "I need to be closer to give a household command.")
                return false
            end
            data.member = member
            menu:clear()
            for _, entry in ipairs(HOUSEHOLD_COMMANDS) do
                menu:addSlice(entry.label, icon(entry.id) or icon("household"), function(cbData)
                    return issueHouseholdCommand(cbData or data, entry.id)
                end, data)
            end
            menu:addSlice("Back", nil, function()
                Wheel.openFlatCommands(data)
            end)
            displayRadial(menu, playerNum)
            return true
        end

        -- Farm has a separate entry on the main wheel; both lists continue to use
        -- the same existing local-range command dispatcher (and farm module API).
        local function openFarmWheel(data)
            data = data or {}
            local playerNum = normalizePlayerNum(data.playerNum or data.playerIndex or 0)
            local menu = getPlayerRadialMenu and getPlayerRadialMenu(playerNum) or nil
            if not menu then return false end
            local member = findSpouse(playerNum, GEAR_RANGE, data.member, true)
            if not member then
                sayPlayer(playerObj(playerNum), "I need to be closer to give a farm command.")
                return false
            end
            data.member = member
            menu:clear()
            for _, entry in ipairs(FARM_COMMANDS) do
                menu:addSlice(entry.label, icon(entry.id) or icon("farm"), function(cbData)
                    return issueHouseholdCommand(cbData or data, entry.id)
                end, data)
            end
            menu:addSlice("Back", nil, function()
                Wheel.openFlatCommands(data)
            end)
            displayRadial(menu, playerNum)
            return true
        end

        Wheel.openHousehold = openHouseholdWheel
        Wheel.openFarm = openFarmWheel
        Wheel.issueHouseholdCommand = issueHouseholdCommand

        local function relationshipStage(player, member)
            local M = TDDUP and TDDUP.MoodArc or nil
            if not M or not player or not member then return "spouse", "secure" end
            local pair = M.GetPairRoot and M.GetPairRoot(player, member) or nil
            local stage = pair and M.DetermineStage and M.DetermineStage(player, member, pair) or (pair and pair.stage or "spouse")
            local condition = pair and M.UpdateRelationshipCondition
                and M.UpdateRelationshipCondition(player, member, pair)
                or (pair and pair.relationshipCondition or "secure")
            return tostring(stage or "spouse"), tostring(condition or "secure")
        end

        local function relationshipStageAtLeast(stage, minimum)
            local M = TDDUP and TDDUP.MoodArc or nil
            if M and type(M.IsStageAtLeast) == "function" then
                local ok, result = pcall(M.IsStageAtLeast, stage, minimum)
                if ok then return result == true end
            end
            local ranks = { stranger = 1, survivor = 1, acquaintance = 2, friend = 3, close_friend = 4, romantic_interest = 5, lover = 6, spouse = 7, estranged = 7 }
            return (tonumber(ranks[tostring(stage)]) or 0) >= (tonumber(ranks[tostring(minimum)]) or 0)
        end

        local RELATIONSHIP_TALK_LINES = {
            stranger = {
                secure = "We're doing alright. I think we can work together.",
                connected = "I'm starting to trust how we work together.",
                strained = "We're still figuring each other out. Let's keep things clear between us.",
                distressed = "This is getting tense. We should clear the air before it gets worse.",
                estranged = "We're barely connected right now. Let's not make this harder than it has to be.",
            },
            acquaintance = {
                secure = "We're getting along. I think we're learning each other pretty well.",
                connected = "I'm starting to feel like I can count on you.",
                strained = "We're still getting to know each other. Maybe we should clear the air.",
                distressed = "Something between us feels off. I'd rather talk about it than let it build.",
                estranged = "We've gotten pretty distant. I don't know you well enough to guess why.",
            },
            friend = {
                secure = "We're good. I'm glad we're in this together.",
                connected = "I trust you. It feels like we're actually becoming a team.",
                strained = "Things have been rough. I don't want that getting between us.",
                distressed = "We're friends, and this feels bad enough that we should talk about it.",
                estranged = "I miss when being around each other felt easier. I don't want to lose the friendship.",
            },
            close_friend = {
                secure = "We're good. You know I trust you more than almost anyone.",
                connected = "I feel close to you. Even now, that matters a lot to me.",
                strained = "We've been off lately. We're too close to pretend I don't notice.",
                distressed = "Something's hurting between us. I want us to actually deal with it.",
                estranged = "I hate how far apart we feel. You matter too much to me for this to stay unspoken.",
            },
            romantic_interest = {
                secure = "Whatever this is between us... I like where it's going.",
                connected = "I feel close to you, and I think there's something more growing here.",
                strained = "There's something between us, but lately it feels tangled. I want to understand it.",
                distressed = "I care about where this is going, and right now it feels like we're pulling apart.",
                estranged = "I thought something was growing between us. I don't want to pretend the distance doesn't hurt.",
            },
            lover = {
                secure = "We're good. I feel safe with what we have.",
                connected = "We're together, and I still feel like we're choosing each other.",
                strained = "We've been off lately. I want us to fix that.",
                distressed = "We're hurting right now. I need us to look after what we have.",
                estranged = "I love you, but we're emotionally far apart right now. I don't want to leave it there.",
            },
            spouse = {
                secure = "We're okay. I feel better when we're together.",
                connected = "We're okay. I still feel like we're facing this together.",
                strained = "We've had a rough stretch. I still want us to work through it.",
                distressed = "I'm carrying a lot right now. I need us to look after each other.",
                estranged = "Things between us hurt right now. I don't want to pretend they don't.",
            },
        }

        local function relationshipTalkLine(stage, condition)
            stage = tostring(stage or "stranger")
            condition = tostring(condition or "secure")
            local bank = RELATIONSHIP_TALK_LINES[stage] or RELATIONSHIP_TALK_LINES.stranger
            return bank[condition] or bank.secure
        end

        local function relationshipSpeak(character, key, fallback, source)
            if not character then return false, "missing_character" end
            source = tostring(source or key or "manual.relationship")

            if WolfCompanion and type(WolfCompanion.sayDialogue) == "function" then
                local ok, result = pcall(WolfCompanion.sayDialogue, character, key, fallback, {
                    cooldownKey = key,
                    cooldownTicks = 120,
                })
                if ok and result == true then return true, "wolfcompanion_dialogue" end
                if not ok then
                    print("[TDDUPRelationshipWheel] sayDialogue failed source=" .. source .. " reason=" .. tostring(result))
                end
            end

            if WolfBond and WolfBond.PairedDialogue and type(WolfBond.PairedDialogue.say) == "function" then
                local ok, result, reason = pcall(WolfBond.PairedDialogue.say, character, fallback, nil, {
                    priority = 90,
                    source = source,
                })
                if ok and result ~= false then return true, tostring(reason or "paired_dialogue") end
                if not ok then
                    print("[TDDUPRelationshipWheel] PairedDialogue failed source=" .. source .. " reason=" .. tostring(result))
                end
                return false, tostring(reason or result or "paired_dialogue_rejected")
            end
            return false, "dialogue_service_unavailable"
        end

        local function relationshipAction(data, action)
            data = data or {}
            local playerNum = normalizePlayerNum(data.playerNum or data.playerIndex or 0)
            local player = playerObj(playerNum)
            local member = findSpouse(playerNum, TALK_RANGE, data.member, true)
            if not player or not member then
                tellSpouseUnavailable(player)
                return false
            end

            local stage, condition = relationshipStage(player, member)
            print("[TDDUPRelationshipWheel] action=" .. tostring(action)
                .. " stage=" .. tostring(stage) .. " condition=" .. tostring(condition))
            if action == "talk" then
                local spoke, why = relationshipSpeak(member, "relationship_checkin_" .. tostring(stage) .. "_" .. tostring(condition),
                    relationshipTalkLine(stage, condition), "manual.relationship.talk")
                if spoke and TDDUPRelationshipEvents and type(TDDUPRelationshipEvents.Emit) == "function" then
                    pcall(TDDUPRelationshipEvents.Emit, "social_checkin", player, member, { detail = condition })
                end
                print("[TDDUPRelationshipWheel] action=talk result=" .. tostring(spoke) .. " reason=" .. tostring(why))
                return spoke, why
            elseif action == "bond" then
                local marriageStatus = WolfBond and WolfBond.MarriageProgression
                    and type(WolfBond.MarriageProgression.GetStatus) == "function"
                    and WolfBond.MarriageProgression.GetStatus(player, member) or nil
                local labels = {
                    spouse = "We're married",
                    lover = marriageStatus and marriageStatus.engaged == true and "We're engaged" or "We're together",
                    romantic_interest = "There's something growing between us",
                    close_friend = "We're very close",
                    friend = "We're friends",
                    acquaintance = "We're still getting to know each other",
                    survivor = "We're surviving together",
                    stranger = "We barely know each other",
                    estranged = "We're estranged",
                }
                local matureMoods = {
                    secure = "and I feel secure with you.",
                    connected = "and I still feel connected to you.",
                    strained = "but things feel strained.",
                    distressed = "and we're under real strain right now.",
                    estranged = "but we're emotionally far apart right now.",
                }
                local earlyMoods = {
                    secure = "and things between us feel steady.",
                    connected = "and we're starting to trust each other.",
                    strained = "but things between us feel tense.",
                    distressed = "and we're having a hard time getting along right now.",
                    estranged = "and there isn't much connection between us right now.",
                }
                local moods = relationshipStageAtLeast(stage, "romantic_interest") and matureMoods or earlyMoods
                local spoke, why = relationshipSpeak(member, "relationship_bond_" .. tostring(stage) .. "_" .. tostring(condition),
                    tostring(labels[stage] or "We're connected") .. ", " .. tostring(moods[condition] or moods.secure),
                    "manual.relationship.bond")
                print("[TDDUPRelationshipWheel] action=bond result=" .. tostring(spoke) .. " reason=" .. tostring(why))
                return spoke, why
            elseif action == "propose_marriage" then
                local MP = WolfBond and WolfBond.MarriageProgression or nil
                if not MP or type(MP.Propose) ~= "function" then return false, "marriage_progression_unavailable" end
                local ok, why = MP.Propose(player, member)
                if ok ~= true then
                    if tostring(why) == "ring_required" then
                        sayPlayer(player, "I need a ring before I ask.")
                    elseif tostring(why) == "proposal_cooldown" then
                        sayPlayer(player, "I should give this some time before asking again.")
                    elseif not tostring(why):find("proposal_declined", 1, true) then
                        sayPlayer(player, "I can't propose right now.")
                    end
                end
                print("[TDDUPRelationshipWheel] action=propose_marriage result=" .. tostring(ok) .. " reason=" .. tostring(why))
                return ok, why
            elseif action == "exchange_vows" then
                local MP = WolfBond and WolfBond.MarriageProgression or nil
                if not MP or type(MP.ExchangeVows) ~= "function" then return false, "marriage_progression_unavailable" end
                local ok, why = MP.ExchangeVows(player, member)
                if ok ~= true then
                    if tostring(why) == "second_ring_required" then
                        sayPlayer(player, "We need another ring before we exchange vows.")
                    elseif tostring(why) == "engagement_ring_missing" then
                        sayPlayer(player, "We need the engagement ring before we exchange vows.")
                    else
                        sayPlayer(player, "We can't exchange vows right now.")
                    end
                end
                print("[TDDUPRelationshipWheel] action=exchange_vows result=" .. tostring(ok) .. " reason=" .. tostring(why))
                return ok, why
            end

            local WBA = WolfBondAffectionBridge
            if not WBA or type(WBA.DoAffection) ~= "function" then
                relationshipSpeak(member, "relationship_affection_unavailable",
                    "I want to be close. Give me a moment.")
                return false
            end

            local function runAffection(kind)
                local ok, result = pcall(WBA.DoAffection, player, member, kind)
                if not ok then
                    print("[TDDUPRelationshipWheel] affection failed kind=" .. tostring(kind) .. " reason=" .. tostring(result))
                    return false, tostring(result)
                end
                print("[TDDUPRelationshipWheel] affection kind=" .. tostring(kind) .. " result=" .. tostring(result))
                return result == true, result == true and "affection_started" or "affection_rejected"
            end

            if action == "kiss" then
                if not relationshipStageAtLeast(stage, "romantic_interest") then
                    relationshipSpeak(member, "relationship_kiss_not_ready",
                        "I'm not ready for that kind of affection yet.", "manual.relationship.kiss_not_ready")
                    return false, "relationship_stage_not_ready"
                end
                return runAffection("cheek_kiss")
            elseif action == "hug" then
                if not relationshipStageAtLeast(stage, "friend") then
                    relationshipSpeak(member, "relationship_hug_not_ready",
                        "Let's get to know each other a little better first.", "manual.relationship.hug_not_ready")
                    return false, "relationship_stage_not_ready"
                end
                return runAffection("comfort_hug")
            elseif action == "hold_hands" then
                if not relationshipStageAtLeast(stage, "romantic_interest") then
                    relationshipSpeak(member, "relationship_hands_not_ready",
                        "I'm not ready for that kind of closeness yet.", "manual.relationship.hands_not_ready")
                    return false, "relationship_stage_not_ready"
                end
                return runAffection("hold_hands")
            elseif action == "reassure" then
                return runAffection("reassure")
            end
            return false, "unknown_relationship_action"
        end

        -- HF57: the optional AdultContent pack used an older B42 emote-menu
        -- registration path which no longer renders beside the flat TDDUP command
        -- slices.  Discover its actual runtime menu API at the moment the player
        -- opens Relationship instead of depending on that dead root slice.
        local function adultIntimacyMenu()
            local WBP = WolfBondPrivatePlatform
            local M = WBP and WBP.IntimacyContextMenu or nil

            if not M then
                -- Safe optional dependency: this succeeds only when the separate
                -- TDDUPAdultContent mod is enabled.  Core never owns its assets.
                pcall(require, "WolfBondPrivatePlatform/WBP_IntimacyContextMenu")
                WBP = WolfBondPrivatePlatform
                M = WBP and WBP.IntimacyContextMenu or nil
            end

            if not M or (type(M.OpenDesireWheel) ~= "function" and type(M.OpenIntimacyWheel) ~= "function") then
                return nil, "adult_content_intimacy_api_missing"
            end

            local cfg = WBP and WBP.Config or nil
            if cfg and cfg.PublicFamilyFriendlyMode == true then
                return nil, "family_friendly_mode"
            end
            if cfg and cfg.EnablePrivateIntimacyInteractionWheel == false then
                return nil, "adult_interaction_wheel_disabled"
            end
            return M, "ready"
        end

        local function openAdultIntimacy(data)
            data = data or {}
            local playerNum = normalizePlayerNum(data.playerNum or data.playerIndex or 0)
            local player = playerObj(playerNum)
            local member = findSpouse(playerNum, TALK_RANGE, data.member, true)
            if not player or not member then
                tellSpouseUnavailable(player)
                return false, "partner_not_available"
            end

            local stage = relationshipStage(player, member)
            if not relationshipStageAtLeast(stage, "lover") then
                relationshipSpeak(member, "relationship_intimacy_not_ready",
                    "I'm not ready for that kind of intimacy yet.", "manual.relationship.intimacy_not_ready")
                return false, "relationship_stage_not_ready"
            end

            local M, why = adultIntimacyMenu()
            if not M then
                print("[TDDUPIntimacyUI] unavailable reason=" .. tostring(why))
                return false, why
            end

            -- HF58: affection already lives in Relationship. Skip the legacy
            -- Intimate -> Desire nesting and enter the adult scene categories directly.
            local opener = type(M.OpenDesireWheel) == "function" and M.OpenDesireWheel or M.OpenIntimacyWheel
            local ok, result = pcall(opener, playerNum)
            if not ok then
                print("[TDDUPIntimacyUI] open failed reason=" .. tostring(result))
                return false, tostring(result)
            end
            print("[TDDUPIntimacyUI] opened stage=" .. tostring(stage)
                .. " adultContent=" .. tostring(TDDUPAdultContent and TDDUPAdultContent.Installed == true))
            return result ~= false, result == false and "adult_menu_rejected" or "opened"
        end

        local function openRelationshipWheel(data)
            data = data or {}
            local playerNum = normalizePlayerNum(data.playerNum or data.playerIndex or 0)
            local menu = getPlayerRadialMenu and getPlayerRadialMenu(playerNum) or nil
            if not menu then return false end
            local member = findSpouse(playerNum, TALK_RANGE, data.member, true)
            if not member then
                tellSpouseUnavailable(playerObj(playerNum))
                return false
            end
            data.member = member
            menu:clear()
            -- HF53: use single-argument closures for relationship slices. This
            -- avoids callback-argument drift between B42 radial implementations
            -- while retaining the canonical data/member object.
            menu:addSlice("Talk", icon("talk"), function(cbData) return relationshipAction(cbData or data, "talk") end, data)
            menu:addSlice("Reassure", icon("reassure"), function(cbData) return relationshipAction(cbData or data, "reassure") end, data)

            local stage = relationshipStage(playerObj(playerNum), member)
            if relationshipStageAtLeast(stage, "friend") then
                menu:addSlice("Comfort\nHug", icon("hug"), function(cbData) return relationshipAction(cbData or data, "hug") end, data)
            end
            if relationshipStageAtLeast(stage, "romantic_interest") then
                menu:addSlice("Hold\nHands", icon("holdHands"), function(cbData) return relationshipAction(cbData or data, "hold_hands") end, data)
                menu:addSlice("Kiss", icon("kiss"), function(cbData) return relationshipAction(cbData or data, "kiss") end, data)
            end
            local intimacyMenu = adultIntimacyMenu()
            if relationshipStageAtLeast(stage, "lover") and intimacyMenu then
                menu:addSlice("Intimacy", icon("affection"), function(cbData) return openAdultIntimacy(cbData or data) end, data)
            end
            if stage == "lover" and WolfBond and WolfBond.MarriageProgression
                and type(WolfBond.MarriageProgression.GetStatus) == "function"
            then
                local marriageStatus = WolfBond.MarriageProgression.GetStatus(playerObj(playerNum), member)
                if marriageStatus and marriageStatus.engaged == true then
                    menu:addSlice("Exchange\nVows", icon("relationship"), function(cbData) return relationshipAction(cbData or data, "exchange_vows") end, data)
                else
                    menu:addSlice("Propose\nMarriage", icon("relationship"), function(cbData) return relationshipAction(cbData or data, "propose_marriage") end, data)
                end
            end
            menu:addSlice("Our\nBond", icon("relationship"), function(cbData) return relationshipAction(cbData or data, "bond") end, data)
            menu:addSlice("Back", nil, function()
                Wheel.openFlatCommands(data)
            end)
            displayRadial(menu, playerNum)
            return true
        end

        Wheel.openRelationship = openRelationshipWheel
        Wheel.issueRelationshipAction = relationshipAction
        Wheel.openAdultIntimacy = openAdultIntimacy

        function TDDUP_HF58_IntimacyUIStatus(playerNum)
            playerNum = normalizePlayerNum(playerNum or 0)
            local player = playerObj(playerNum)
            local member = findSpouse(playerNum, TALK_RANGE, nil, true)
            local stage, condition = relationshipStage(player, member)
            local M, why = adultIntimacyMenu()
            local eligible = member ~= nil and relationshipStageAtLeast(stage, "lover")
            local visible = eligible and M ~= nil
            print("[TDDUP HF58 IntimacyUI]"
                .. " adultContentInstalled=" .. tostring(TDDUPAdultContent and TDDUPAdultContent.Installed == true)
                .. " intimacyAPI=" .. tostring(M ~= nil)
                .. " apiReason=" .. tostring(why)
                .. " partner=" .. tostring(member and getName(member) or "none")
                .. " stage=" .. tostring(stage)
                .. " condition=" .. tostring(condition)
                .. " loverPlus=" .. tostring(eligible)
                .. " relationshipSliceVisible=" .. tostring(visible) .. " flattened=true")
            return visible
        end

        -- Backward-compatible diagnostic alias.
        TDDUP_HF57_IntimacyUIStatus = TDDUP_HF58_IntimacyUIStatus

        local function hf92VehicleActor(player, member)
            local D = WolfBond and WolfBond.DirectControl
            local C = TDDUPCompanionCore
            if D and D.active == true then
                local ps = WolfBond.PassivePartner and WolfBond.PassivePartner.state
                member = (ps and ps.actor) or D.originalPlayer
            else
                member = (C and C.state and C.state.npc) or member
            end
            if not member or member == player then return nil end
            return member
        end
        local function hf92VehicleOptions(player, member)
            local actor = hf92VehicleActor(player, member)
            if not actor or not player then return nil end
            local ok, same, inCar = pcall(function()
                local pv = player:getVehicle()
                local av = actor:getVehicle()
                return pv ~= nil and pv == av, pv ~= nil
            end)
            if not ok or not inCar then return nil end
            return same and "seated" or "outside"
        end
        local function issueFlatCommand(data, command)
            data = data or {}
            local playerNum = normalizePlayerNum(data.playerNum or data.playerIndex or 0)
            local player = playerObj(playerNum)
        
            if command == "vehicle_exit" or command == "vehicle_switch" or command == "vehicle_board" then
                local C = TDDUPCompanionCore
                local actor = hf92VehicleActor(player, data.member)
                if not C or not C.vehicleCommand then return false end
                local ok, message = C.vehicleCommand(actor, player, command)
                sayPlayer(player, message or "Vehicle order unavailable.")
                return ok, message
            end
            if command == "control_spouse" then
                local fn=rawget(_G,"WolfBondSwitchToSpouse")
                if type(fn)~="function" then
                    print("[WolfBond DirectControl R13X2] wheel switch function missing")
                    return false,"direct_control_missing"
                end
                return fn()
            elseif command == "switch_back" then
                local fn=rawget(_G,"WolfBondSwitchBack")
                if type(fn)~="function" then return false,"direct_control_missing" end
                return fn()
            elseif command == "passive_follow" or command == "passive_hold" then
                local fn=rawget(_G,"WolfBondSetPassivePartnerOrder")
                if type(fn)~="function" then return false,"passive_partner_order_missing" end
                local order = command == "passive_hold" and "stay" or "follow"
                return fn(order)
            elseif command == "relationship" then
                return openRelationshipWheel(data)
            elseif command == "household" then
                return openHouseholdWheel(data)
            elseif command == "farm" then
                return openFarmWheel(data)
            elseif command == "treat_player" then
                -- Phase A v1.1.15: Treat must not depend on passive client-file
                -- ordering.  Load PartnerCare + dialogue surfaces at command time.
                local bootstrapOk, bootstrapWhy = true, "existing"
                if type(_G.WolfBondEnsurePartnerCareDialogue) == "function" then
                    local okBoot, result = pcall(function()
                        return _G.WolfBondEnsurePartnerCareDialogue("command.treat_player")
                    end)
                    bootstrapOk = okBoot and result ~= false
                    bootstrapWhy = okBoot and tostring(result) or tostring(result)
                else
                    local okOptions = pcall(require, "WolfBond/WolfBond_DialogueOptions")
                    local okPaired = pcall(require, "WolfBond/WolfBond_PairedDialogue")
                    local okCare = pcall(require, "ZZZZZZZZZZZZ_97_WolfBond_PartnerCare")
                    bootstrapOk = okOptions and okPaired and okCare
                    bootstrapWhy = "direct_require"
                end
                print("[TDDUP TreatBootstrap v1.1.15]"
                    .. " ok=" .. tostring(bootstrapOk)
                    .. " reason=" .. tostring(bootstrapWhy)
                    .. " hasPaired=" .. tostring(WolfBond and WolfBond.PairedDialogue ~= nil)
                    .. " hasCare=" .. tostring(WolfBond and WolfBond.PartnerCare ~= nil))

                local member = findSpouse(playerNum, TALK_RANGE, data.member, true)
                if not member then tellSpouseUnavailable(player); return false, "spouse_unresolved" end
                local okReach, reach, distance = commandReach(player, member, false)
                if not okReach or reach == "radio_ready" or reach == "radio_link" then
                    sayPlayer(player, "I need you here to help with my injuries.")
                    return false, "spouse_not_physically_near"
                end
                applyCommandVoiceSound(player, member, reach, distance, "treat_player")
                local care = WolfBond and WolfBond.PartnerCare or nil
                if care and type(care.issue) == "function" then
                    return care.issue(member, player)
                end
                local fn = rawget(_G, "WolfBondTreatPlayer")
                if type(fn) == "function" then
                    return fn(member, player)
                end
                sayPlayer(player, "I can't start first aid right now.")
                return false, "partner_care_missing"
            elseif command == "inventory" then
                local member = findSpouse(playerNum, GEAR_RANGE, data.member, true)
                if not member then tellSpouseUnavailable(player); return false, "spouse_unresolved" end
                local okReach, reach, distance = commandReach(player, member, true)
                if not okReach then
                    sayPlayer(player, "I need to be closer to open their inventory.")
                    return false
                end
                applyCommandVoiceSound(player, member, reach, distance, "inventory")
                if Wheel and type(Wheel.openGear) == "function" then
                    return Wheel.openGear({ playerNum = playerNum, member = member })
                end
                if TDDUPCompanionCore and type(TDDUPCompanionCore.OpenSpouseInventory) == "function" then
                    return TDDUPCompanionCore.OpenSpouseInventory(playerNum, member)
                end
                sayPlayer(player, "The inventory window is not available.")
                return false
            elseif command == "status" then
                return Wheel.issueFlatStatus(data)
            end
        
            local member = findSpouse(playerNum, TALK_RANGE, data.member, true)
            if not member then tellSpouseUnavailable(player); return false, "spouse_unresolved" end
        
            local okReach, reach, distance = commandReach(player, member, false)
            if not okReach then tellNeedRadio(player); return false end
            applyCommandVoiceSound(player, member, reach, distance, command)
        
            if reach == "radio_ready" or reach == "radio_link" then
                if WolfBond and WolfBond.RadioComms and type(WolfBond.RadioComms.issue) == "function" then
                    return WolfBond.RadioComms.issue(playerNum, command)
                end
            end
        
            return issueDirectOrder(playerNum, member, command)
        end
        
        function Wheel.issueCompatibilityCare(data, action)
            data = data or {}
            local playerNum = normalizePlayerNum(data.playerNum or data.playerIndex or 0)
            local player = playerObj(playerNum)
            local C = TDDUPCompat
            if not player or not C then return false, "Compatibility Suite unavailable" end
            local spouse = data.member or (C.getPartner and C.getPartner(player))
            if not spouse or not C.getPartner or C.getPartner(player) ~= spouse then
                return false, "Bonded spouse unavailable"
            end
            local fn = (action == "bathroom") and C.requestBathroom
                or ((action == "rest") and C.requestRest or nil)
            if type(fn) ~= "function" then return false, "Compatibility care adapter unavailable" end
            local ok, started, reason = pcall(fn, player, spouse)
            if not ok then started, reason = false, started end
            if started ~= true and C.msg then C.msg(player, reason or "Could not start care action") end
            return started, reason
        end

        function Wheel.openCompatibilityCare(data)
            data = data or {}
            local playerNum = normalizePlayerNum(data.playerNum or data.playerIndex or 0)
            local menu = getPlayerRadialMenu and getPlayerRadialMenu(playerNum) or nil
            if not menu then return end
            menu:clear()
            menu:addSlice("Use\nBathroom", icon("household"), Wheel.issueCompatibilityCare, data, "bathroom")
            menu:addSlice("Rest\nNearby", icon("hold"), Wheel.issueCompatibilityCare, data, "rest")
            menu:addSlice("Back", icon("back"), Wheel.openFlatCommands, data)
            menu:addSlice("Close", nil, function() end)
            displayRadial(menu, playerNum)
        end

        function Wheel.addFlatContextOptions(menu, member, playerIndex)
            if not menu or not member then return false end
            if contextCommandsEnabled() ~= true then return false end
            if WolfBond and WolfBond.DirectControl and WolfBond.DirectControl.active == true then
                local data = { playerNum = playerIndex or 0, playerIndex = playerIndex or 0, member = member }
                local mode = hf92VehicleOptions(playerObj(playerIndex or 0), member)
                if mode == "seated" then
                    menu:addOption("Exit vehicle", data, issueFlatCommand, "vehicle_exit")
                    menu:addOption("Switch seats", data, issueFlatCommand, "vehicle_switch")
                elseif mode == "outside" then menu:addOption("Board vehicle", data, issueFlatCommand, "vehicle_board") end
                menu:addOption("Player follow", data, issueFlatCommand, "passive_follow")
                menu:addOption("Player stay", data, issueFlatCommand, "passive_hold")
                menu:addOption("Switch back", data, issueFlatCommand, "switch_back")
                return true
            end
            Wheel.sanitizeSavedCommandState(member, nil)

            local state = Wheel.getSpouseOrderState(member)
            local data = { playerNum = playerIndex or 0, playerIndex = playerIndex or 0, member = member }
        
            -- v1.1.1 recovery: Follow is always visible.  A saved order can say
            -- "follow" even when movement ownership was interrupted, so this is also
            -- the player's explicit re-arm command.
            local mode = hf92VehicleOptions(playerObj(playerIndex or 0), member)
            if mode == "seated" then
                menu:addOption("Exit vehicle", data, issueFlatCommand, "vehicle_exit")
                menu:addOption("Switch seats", data, issueFlatCommand, "vehicle_switch")
            elseif mode == "outside" then menu:addOption("Board vehicle", data, issueFlatCommand, "vehicle_board") end
            menu:addOption("Follow me", data, issueFlatCommand, "follow")
            if state ~= "hold" then
                menu:addOption("Stay here", data, issueFlatCommand, "hold")
            end
            local householdOption = menu:addOption("Household...", data, issueFlatCommand, "household")
            if ISContextMenu and type(ISContextMenu.getNew) == "function" and menu.addSubMenu then
                local householdMenu = ISContextMenu:getNew(menu)
                if householdMenu then
                    menu:addSubMenu(householdOption, householdMenu)
                    for _, entry in ipairs(HOUSEHOLD_COMMANDS) do
                        householdMenu:addOption(entry.label, data, issueHouseholdCommand, entry.id)
                    end
                end
            end
        
            local farmOption = menu:addOption("Farm...", data, issueFlatCommand, "farm")
            if ISContextMenu and type(ISContextMenu.getNew) == "function" and menu.addSubMenu then
                local farmMenu = ISContextMenu:getNew(menu)
                if farmMenu then
                    menu:addSubMenu(farmOption, farmMenu)
                    for _, entry in ipairs(FARM_COMMANDS) do
                        farmMenu:addOption(entry.label, data, issueHouseholdCommand, entry.id)
                    end
                end
            end

            menu:addOption("How are you?", data, issueFlatCommand, "status")
            menu:addOption("Treat my injuries", data, issueFlatCommand, "treat_player")
            menu:addOption("Relationship...", data, issueFlatCommand, "relationship")
            menu:addOption("Open inventory", data, issueFlatCommand, "inventory")
            menu:addOption("Switch to Spouse", data, issueFlatCommand, "control_spouse")
            if TDDUPCompat and type(TDDUPCompat.requestBathroom) == "function"
                and type(TDDUPCompat.requestRest) == "function" then
                local careOption = menu:addOption("Personal care...", nil, nil)
                if ISContextMenu and type(ISContextMenu.getNew) == "function" and menu.addSubMenu then
                    local careMenu = ISContextMenu:getNew(menu)
                    if careMenu then
                        menu:addSubMenu(careOption, careMenu)
                        careMenu:addOption("Use bathroom (Nature's Call; flush after)", data, Wheel.issueCompatibilityCare, "bathroom")
                        careMenu:addOption("Rest nearby (CoolSit)", data, Wheel.issueCompatibilityCare, "rest")
                    end
                end
            end

            -- Follow-distance actions removed in v28dd.
        
        
            return true
        end
        
        function Wheel.addFlatRadialSlices(menu, data, includeClose)
            if not menu then return false end
            data = data or {}
            local mode = hf92VehicleOptions(playerObj(normalizePlayerNum(data.playerNum or data.playerIndex or 0)), data.member)
            if mode == "seated" then
                menu:addSlice("Exit\nVehicle", icon("hold"), issueFlatCommand, data, "vehicle_exit")
                menu:addSlice("Switch\nSeats", icon("switchBack"), issueFlatCommand, data, "vehicle_switch")
            elseif mode == "outside" then
                menu:addSlice("Board\nVehicle", icon("follow"), issueFlatCommand, data, "vehicle_board")
            end

            if WolfBond and WolfBond.DirectControl and WolfBond.DirectControl.active == true then
                -- While directly controlling the spouse, the same command wheel
                -- controls the temporarily inactive original player.  Always expose
                -- both commands so either one can also be used as an explicit re-arm.
                menu:addSlice("Player\nFollow", icon("follow"), issueFlatCommand, data, "passive_follow")
                menu:addSlice("Player\nStay", icon("hold"), issueFlatCommand, data, "passive_hold")
                menu:addSlice("Switch\nBack", icon("switchBack"), issueFlatCommand, data, "switch_back")
                if includeClose == true then
                    menu:addSlice("Close", nil, function() end)
                end
                return true
            end
            local playerNum = normalizePlayerNum(data.playerNum or data.playerIndex or 0)
            local member = findSpouse(playerNum, TALK_RANGE, data.member, true)
            if member then Wheel.sanitizeSavedCommandState(member, nil) end
            data.member = member or data.member
        
            local state = Wheel.getSpouseOrderState(member)
            -- v1.1.1 recovery: never hide Follow just because the saved state says follow.
            menu:addSlice("Spouse\nFollow", icon("follow"), issueFlatCommand, data, "follow")
            if state ~= "hold" then
                menu:addSlice("Stay\nHere", icon("hold"), issueFlatCommand, data, "hold")
            end
            menu:addSlice("Household", icon("household"), issueFlatCommand, data, "household")
            menu:addSlice("Farm", icon("farm"), issueFlatCommand, data, "farm")
        
            menu:addSlice("How Are\nYou?", icon("status"), issueFlatCommand, data, "status")
            menu:addSlice("Treat\nMe", icon("treat"), issueFlatCommand, data, "treat_player")
            menu:addSlice("Relationship", icon("relationship"), issueFlatCommand, data, "relationship")
            menu:addSlice("Inventory", icon("gear"), issueFlatCommand, data, "inventory")
            menu:addSlice("Switch to\nSpouse", icon("switchSpouse"), issueFlatCommand, data, "control_spouse")
            if TDDUPCompat and type(TDDUPCompat.requestBathroom) == "function"
                and type(TDDUPCompat.requestRest) == "function" then
                menu:addSlice("Personal\nCare", icon("household"), Wheel.openCompatibilityCare, data)
            end

            -- Follow-distance radial slices removed in v28dd.
        
        
            if includeClose == true then
                menu:addSlice("Close", nil, function() end)
            end
            return true
        end
        
        function Wheel.openFlatCommands(data)
            data = data or {}
            local playerNum = normalizePlayerNum(data.playerNum or data.playerIndex or 0)
            local menu = getPlayerRadialMenu and getPlayerRadialMenu(playerNum) or nil
            if not menu then return end
            menu:clear()
            Wheel.addFlatRadialSlices(menu, data, true)
            displayRadial(menu, playerNum)
        end
        
        -- Backward-compatible entry points: old voice/command openers now open the one-level flat command wheel.
        Wheel.openVoiceSelect = function(playerNum, member)
            return Wheel.openFlatCommands({ playerNum = playerNum or 0, member = member })
        end
        Wheel.openCommands = function(data, voice)
            data = data or {}
            return Wheel.openFlatCommands(data)
        end
        Wheel.open = function(playerNum, member)
            return Wheel.openFlatCommands({ playerNum = playerNum or 0, member = member })
        end
        WolfCompanion.openCommandWheel = function(playerNum, member)
            return Wheel.openFlatCommands({ playerNum = playerNum or 0, member = member })
        end
        WolfCompanion.openCommandVoiceWheel = WolfCompanion.openCommandWheel
        
        local function patchRootEmoteRadial()
            if not ISEmoteRadialMenu then pcall(require, "ISUI/ISEmoteRadialMenu") end
            if not ISEmoteRadialMenu or type(ISEmoteRadialMenu.fillMenu) ~= "function" then return false end
        
            local vanilla = Wheel._flatVanillaEmoteFillMenu or Wheel._vanillaEmoteFillMenu or ISEmoteRadialMenu.fillMenu
            Wheel._flatVanillaEmoteFillMenu = vanilla
        
            ISEmoteRadialMenu.fillMenu = function(self, submenu)
                Wheel._flatVanillaEmoteFillMenu(self, submenu)
                if submenu ~= nil then return end
                if radialCommandsEnabled() ~= true then return end
        
                local playerNum = normalizePlayerNum(self and self.playerNum or 0)
                local menu = getPlayerRadialMenu and getPlayerRadialMenu(playerNum) or nil
                if not menu then return end
                Wheel.addFlatRadialSlices(menu, { playerNum = playerNum }, false)
            end
        
            Wheel.emotePatched = true
            Wheel.flatRootPatched = true
            return true
        end
        
        local migrateTicksLeft = 240
        local migrateTickHooked = false
        local function migrateKnownSpouseState()
            if migrateTicksLeft <= 0 then
                if migrateTickHooked and Events and Events.OnTick and Events.OnTick.Remove then
                    pcall(function() Events.OnTick.Remove(migrateKnownSpouseState) end)
                end
                migrateTickHooked = false
                return
            end
            migrateTicksLeft = migrateTicksLeft - 1
            local member = knownSpouse(0)
            if member then Wheel.sanitizeSavedCommandState(member, nil) end
        end

        local function ensureMigrationTick()
            if migrateTickHooked or not (Events and Events.OnTick) then return end
            Events.OnTick.Add(migrateKnownSpouseState)
            migrateTickHooked = true
        end
        
        patchRootEmoteRadial()
        if Events then
            if Events.OnGameStart then
                Events.OnGameStart.Add(function()
                    patchRootEmoteRadial()
                    migrateTicksLeft = 240
                    migrateKnownSpouseState()
                    ensureMigrationTick()
                end)
            end
            if Events.OnCreatePlayer then
                Events.OnCreatePlayer.Add(function()
                    migrateTicksLeft = 240
                    migrateKnownSpouseState()
                    ensureMigrationTick()
                end)
            end
            ensureMigrationTick()
        end
        
        print("[TDDUP FlatCommandWheel] loaded " .. tostring(Wheel.flatVersion) .. " noSubWheels=true stateAware=true noVoiceLayers=true noFirearmUi=true autoVoiceRadius=true radioBypassPreventsYelling=true howAreYou=true emptyHandsIcon=true equipMelee=true followDistanceUiRemoved=true staleStateMigration=true safePlayerIndex=true directInventoryFallback=true radialMeleeClearsRangedIntent=true")
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 012: ZZZZZZZZZZZZZZZZZ_TDDUP_FlatWheel.lua =====

-- ===== BEGIN ABSORBED SOURCE 013: ZZZZZZZZZZZZZZZZZ_TDDUP_PlayerQuarantine.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- TDDUP Player Identity Quarantine
        -- WolfForge v28eg
        --
        -- Purpose:
        --   The framework tags the real player as wolfcompanion_original_player.
        --   After player death/respawn, the old player IsoPlayer shell/corpse can remain
        --   in WolfCompanion.members and can be discovered by rescue/visibility systems.
        --   This additive guard prevents that original-player shell from ever being
        --   selected as the spouse.
        
        TDDUPCompanionCore = TDDUPCompanionCore or {}
        WolfCompanion = WolfCompanion or {}
        WolfCompanion.PlayerIdentityQuarantine = WolfCompanion.PlayerIdentityQuarantine or {}
        
        local Q = WolfCompanion.PlayerIdentityQuarantine
        Q.version = "0.1.36bt-r14p9f-singleplayer-identity-guard"
        Q._logged = Q._logged == true
        Q._lastPruneTick = tonumber(Q._lastPruneTick or -999999) or -999999
        
        local function safe(label, fn, fallback)
            local ok, a, b, c = pcall(fn)
            if ok then
                if a == nil then return fallback end
                return a, b, c
            end
            return fallback
        end
        
        local function log(msg)
            print("[TDDUPIdentityQuarantine] " .. tostring(msg))
        end

        local function perfCount(name, n)
            local perf = rawget(_G, "WolfBondPerf")
            if perf and perf.Count then
                perf.Count(name, n or 1)
            end
        end
        
        local function activePlayer(index)
            return safe("activePlayer", function()
                if getSpecificPlayer then return getSpecificPlayer(index or 0) end
                if getPlayer then return getPlayer() end
                return nil
            end, nil)
        end

        local function directControl()
            return WolfBond and WolfBond.DirectControl or nil
        end
        
        local function isActiveLocalPlayer(ch)
            if not ch then return false end
            return safe("isActiveLocalPlayer", function()
                if ch.isLocalPlayer and ch:isLocalPlayer() == true then return true end
                if getSpecificPlayer then
                    for i = 0, 3 do
                        local p = getSpecificPlayer(i)
                        if p and p == ch then return true end
                    end
                end
                if getPlayer then
                    local p = getPlayer()
                    if p and p == ch then return true end
                end
                return false
            end, false) == true
        end
        
        local function identityMultiplayerActive()
            local active = false
            pcall(function()
                if type(isClient) == "function" and isClient() == true then active = true end
                if type(isServer) == "function" and isServer() == true then active = true end
            end)
            return active
        end

        local function sameCharacter(a, b)
            if not a or not b then return false end
            if a == b then return true end

            -- R14P9A2: DirectControl is single-player only, and the audit proved that
            -- distinct IsoPlayers can both report online ID 0 in single-player.
            -- Therefore online IDs are identity evidence only when an actual MP
            -- client/server session is active.  In single-player, object identity
            -- above is authoritative and matching numeric IDs are ignored.
            local ax = safe("a.online", function() if a.getOnlineID then return a:getOnlineID() end end, nil)
            local bx = safe("b.online", function() if b.getOnlineID then return b:getOnlineID() end end, nil)
            local an = tonumber(ax)
            local bn = tonumber(bx)

            if identityMultiplayerActive() == true
                and an ~= nil and bn ~= nil
                and an >= 0 and bn >= 0 then
                return an == bn
            end

            if ax ~= nil and bx ~= nil and tostring(ax) == tostring(bx) then
                perfCount("identityQuarantine.offlineIdCollisionIgnored", 1)
                perfCount("identityQuarantine.singlePlayerIdCollisionIgnored", 1)
            end
            return false
        end

        local function sameDirectControlledSpouse(ch)
            local D = directControl()
            return D and D.active == true and D.controlledSpouse
                and sameCharacter(ch, D.controlledSpouse) == true
        end
        
        local function mdOf(ch)
            return safe("modData", function()
                if ch and ch.getModData then return ch:getModData() end
                return nil
            end, nil)
        end


        -- R14P9A diagnostic-only identity audit.
        -- These helpers DO NOT decide ownership and DO NOT mutate actors. They only
        -- explain the existing quarantine decisions when an invalid Core NPC is found.
        local function diagToken(value)
            local s = string.lower(tostring(value or "unknown"))
            s = string.gsub(s, "[^%w_]+", "_")
            if s == "" then s = "unknown" end
            return s
        end

        local function diagOnlineId(ch)
            return safe("diag.onlineId", function()
                if ch and ch.getOnlineID then return ch:getOnlineID() end
                return nil
            end, nil)
        end

        local function diagName(ch)
            if not ch then return "nil" end
            local name = safe("diag.displayName", function()
                if ch.getDisplayName then return ch:getDisplayName() end
                return nil
            end, nil)
            if name == nil or tostring(name) == "" then
                name = safe("diag.username", function()
                    if ch.getUsername then return ch:getUsername() end
                    return nil
                end, nil)
            end
            return tostring(name or "?")
        end

        local function diagIdentityRelation(a, b)
            if not a or not b then return "missing_actor" end
            if a == b then return "object_identity" end
            local ax = diagOnlineId(a)
            local bx = diagOnlineId(b)
            local an = tonumber(ax)
            local bn = tonumber(bx)
            if identityMultiplayerActive() == true
                and an ~= nil and bn ~= nil
                and an >= 0 and bn >= 0 and an == bn then
                return "valid_online_id_match"
            end
            if ax ~= nil and bx ~= nil and tostring(ax) == tostring(bx) then
                if identityMultiplayerActive() == true then
                    return "multiplayer_online_id_collision"
                end
                return "singleplayer_id_collision_ignored"
            end
            return "different_actor"
        end

        local function diagPartnerMarker(md)
            if not md then return "no_moddata" end
            if md.TDDUP_IsPartnerNPC == true then return "TDDUP_IsPartnerNPC" end
            if md.TDDUP_CompanionActor == true then return "TDDUP_CompanionActor" end
            if md.TDDUP_AdoptedExternalSpouse == true then return "TDDUP_AdoptedExternalSpouse" end
            if md.wolfCompanionFrameworkAdopted == true then return "wolfCompanionFrameworkAdopted" end
            if md.tddupCompanionMember == true then return "tddupCompanionMember" end
            if md.TDDUP_BrainId ~= nil then return "TDDUP_BrainId" end
            if md.tddupCompanionId ~= nil then return "tddupCompanionId" end
            if md.wolfCompanionMember == true
                and tostring(md.wolfCompanionId or "") ~= "wolfcompanion_original_player" then
                return "wolfCompanionMember"
            end
            if md.wolfCompanionId ~= nil
                and tostring(md.wolfCompanionId) ~= "wolfcompanion_original_player" then
                return "wolfCompanionId"
            end
            return "no_partner_markers"
        end

        local function diagForbiddenReason(ch, player)
            if not ch then return "nil_actor" end
            if sameDirectControlledSpouse(ch) == true then return "direct_controlled_allowed" end
            player = player or activePlayer(0)

            local relation = diagIdentityRelation(ch, player)
            if relation == "object_identity" then return "same_character_object" end
            if relation == "valid_online_id_match" then return "same_character_online_id" end
            if isActiveLocalPlayer(ch) == true then return "active_local_player" end
            if Q.isOriginalPlayerShell and Q.isOriginalPlayerShell(ch) == true then
                return "original_player_shell"
            end
            return "not_forbidden"
        end

        local function diagValidityReason(ch, player)
            if not ch then return "nil_actor" end
            local forbidden = diagForbiddenReason(ch, player)
            if forbidden ~= "not_forbidden" and forbidden ~= "direct_controlled_allowed" then
                return "forbidden_" .. forbidden
            end
            local md = mdOf(ch)
            local marker = diagPartnerMarker(md)
            if marker == "no_moddata" or marker == "no_partner_markers" then
                return marker
            end
            return "valid_" .. marker
        end

        local function diagActorSnapshot(label, ch, player)
            if not ch then return tostring(label) .. "={nil}" end
            local md = mdOf(ch)
            local original = md and (
                md.wolfCompanionOriginalPlayer == true
                or md.tddupCompanionOriginalPlayer == true
                or tostring(md.wolfCompanionId or "") == "wolfcompanion_original_player"
                or md.TDDUP_OriginalPlayerShell == true
            ) or false
            return tostring(label)
                .. "={name=" .. tostring(diagName(ch))
                .. ",obj=" .. tostring(ch)
                .. ",online=" .. tostring(diagOnlineId(ch))
                .. ",local=" .. tostring(isActiveLocalPlayer(ch) == true)
                .. ",relationToPlayer=" .. tostring(diagIdentityRelation(ch, player))
                .. ",forbidden=" .. tostring(diagForbiddenReason(ch, player))
                .. ",validity=" .. tostring(diagValidityReason(ch, player))
                .. ",marker=" .. tostring(diagPartnerMarker(md))
                .. ",original=" .. tostring(original)
                .. "}"
        end

        local function diagReject(source, ch, player, explicitReason)
            local reason = explicitReason or diagValidityReason(ch, player)
            perfCount("identityQuarantine.replacementReject", 1)
            perfCount("identityQuarantine.replacementReject.source." .. diagToken(source), 1)
            perfCount("identityQuarantine.replacementReject.reason." .. diagToken(reason), 1)
            log("R14P9A replacement rejected"
                .. " source=" .. tostring(source)
                .. " reason=" .. tostring(reason)
                .. " " .. diagActorSnapshot("candidate", ch, player))
        end

        local function diagAccept(source, ch, player)
            perfCount("identityQuarantine.replacementAccept", 1)
            perfCount("identityQuarantine.replacementAccept.source." .. diagToken(source), 1)
            log("R14P9A replacement accepted"
                .. " source=" .. tostring(source)
                .. " " .. diagActorSnapshot("candidate", ch, player))
        end
        
        function Q.isOriginalPlayerShell(ch)
            local md = mdOf(ch)
            if not md then return false end
            return md.wolfCompanionOriginalPlayer == true
                or md.tddupCompanionOriginalPlayer == true
                or tostring(md.wolfCompanionId or "") == "wolfcompanion_original_player"
        end
        
        function Q.isForbiddenSpouseTarget(ch, player)
            if not ch then return true end

            -- R13X2: during deliberate direct control the bonded spouse is expected
            -- to be the active local player. Do not quarantine that exact actor.
            if sameDirectControlledSpouse(ch) == true then return false end

            player = player or activePlayer(0)
            if sameCharacter(ch, player) then return true end
            if isActiveLocalPlayer(ch) == true then return true end
            if Q.isOriginalPlayerShell(ch) == true then return true end
            return false
        end
        
        function Q.isValidSpouseTarget(ch, player)
            if Q.isForbiddenSpouseTarget(ch, player) == true then return false end
            local md = mdOf(ch)
            if not md then return false end
            return md.TDDUP_IsPartnerNPC == true
                or md.TDDUP_CompanionActor == true
                or md.TDDUP_AdoptedExternalSpouse == true
                or md.wolfCompanionFrameworkAdopted == true
                or md.tddupCompanionMember == true
                or md.TDDUP_BrainId ~= nil
                or md.tddupCompanionId ~= nil
                or (md.wolfCompanionMember == true and tostring(md.wolfCompanionId or "") ~= "wolfcompanion_original_player")
                or (md.wolfCompanionId ~= nil and tostring(md.wolfCompanionId) ~= "wolfcompanion_original_player")
        end
        
        local function candidateDead(ch)
            if not ch then return true end
            local dead = false
            safe("candidateDead", function()
                if ch.isDead and ch:isDead() == true then dead = true end
            end, nil)
            return dead
        end

        local function findReplacementPartner(player)
            local D = directControl()

            -- R14P7 recovery v2 behavior is preserved byte-for-byte in decision order.
            -- R14P9A only records why candidates are rejected/accepted.
            if D and D.bondedSpouse then
                local bonded = D.bondedSpouse
                if sameCharacter(bonded, player) ~= true
                    and candidateDead(bonded) ~= true then
                    if Q.isValidSpouseTarget(bonded, player) == true then
                        diagAccept("direct_bonded_spouse", bonded, player)
                        return bonded, "direct_bonded_spouse"
                    end

                    local md = mdOf(bonded)
                    if md then
                        -- Existing R14P7 authoritative marker repair; behavior unchanged.
                        md.TDDUP_IsPartnerNPC = true
                        md.TDDUP_CompanionActor = true
                        md.wolfCompanionMember = true
                        md.tddupCompanionMember = true
                    end
                    if type(Q.repairDirectControlIdentity) == "function" then
                        pcall(Q.repairDirectControlIdentity,
                            bonded,
                            "replacement-authoritative-bonded")
                    end
                    if Q.isValidSpouseTarget(bonded, player) == true then
                        diagAccept("direct_bonded_spouse_repaired", bonded, player)
                        return bonded, "direct_bonded_spouse_repaired"
                    end
                    diagReject("direct_bonded_spouse_after_repair", bonded, player)
                else
                    if sameCharacter(bonded, player) == true then
                        diagReject("direct_bonded_spouse", bonded, player, "same_character")
                    elseif candidateDead(bonded) == true then
                        diagReject("direct_bonded_spouse", bonded, player, "dead")
                    end
                end
            else
                perfCount("identityQuarantine.replacementMissing.directBondedSpouse", 1)
                log("R14P9A replacement source missing source=direct_bonded_spouse")
            end

            if WolfCompanion and type(WolfCompanion.members) == "table" then
                for i = 1, #WolfCompanion.members do
                    local member = WolfCompanion.members[i]
                    if member and sameCharacter(member, player) ~= true
                        and candidateDead(member) ~= true
                        and Q.isValidSpouseTarget(member, player) == true then
                        diagAccept("wolfcompanion_roster", member, player)
                        return member, "wolfcompanion_roster"
                    end
                    if member then
                        if sameCharacter(member, player) == true then
                            diagReject("wolfcompanion_roster_" .. tostring(i), member, player, "same_character")
                        elseif candidateDead(member) == true then
                            diagReject("wolfcompanion_roster_" .. tostring(i), member, player, "dead")
                        else
                            diagReject("wolfcompanion_roster_" .. tostring(i), member, player)
                        end
                    end
                end
            else
                perfCount("identityQuarantine.replacementMissing.roster", 1)
                log("R14P9A replacement source missing source=wolfcompanion_roster")
            end

            -- Existing R14P7 non-spawning IsoPlayer-lane recovery; behavior unchanged.
            local found = nil
            pcall(function()
                if IsoPlayer and IsoPlayer.getPlayers then
                    local players = IsoPlayer.getPlayers()
                    if players and players.size then
                        for i = 0, players:size() - 1 do
                            local candidate = players:get(i)
                            if candidate and sameCharacter(candidate, player) ~= true
                                and candidateDead(candidate) ~= true
                                and Q.isValidSpouseTarget(candidate, player) == true then
                                found = candidate
                                break
                            end
                            if candidate then
                                if sameCharacter(candidate, player) == true then
                                    diagReject("iso_player_lane_" .. tostring(i), candidate, player, "same_character")
                                elseif candidateDead(candidate) == true then
                                    diagReject("iso_player_lane_" .. tostring(i), candidate, player, "dead")
                                else
                                    diagReject("iso_player_lane_" .. tostring(i), candidate, player)
                                end
                            end
                        end
                    end
                end
            end)
            if found then
                diagAccept("iso_player_lane", found, player)
                return found, "iso_player_lane"
            end

            perfCount("identityQuarantine.replacementSearchNone", 1)
            return nil, "none"
        end

        function Q.seedCurrentPlayer()
            local D = directControl()
            local p = nil

            -- R13X2: while Xiao is deliberately local, Baylon remains the canonical
            -- original-player identity. Never stamp the controlled spouse with the
            -- original-player marker.
            if D and D.active == true and D.originalPlayer then
                p = D.originalPlayer
            else
                p = activePlayer(0)
            end

            local md = mdOf(p)
            if md then
                md.wolfCompanionOriginalPlayer = true
                md.tddupCompanionOriginalPlayer = true
                md.wolfCompanionMember = true
                md.wolfCompanionId = "wolfcompanion_original_player"
                md.TDDUP_OriginalPlayerShell = true
            end
        end
        
        local function stablePartnerId(md)
            if not md then return nil end
            local candidates = {
                md.tddupCompanionId,
                md.TDDUP_UUID,
                md.TDDUP_SourceCompanionId,
            }
            for _, value in ipairs(candidates) do
                local s = tostring(value or "")
                if s ~= "" and s ~= "wolfcompanion_original_player"
                    and not string.find(s, "TDDUPBrain_", 1, true) then
                    return s
                end
            end
            return nil
        end

        local function looksLikePartnerDespitePollution(ch)
            local md = mdOf(ch)
            if not md then return false end
            local stable = stablePartnerId(md)
            return md.TDDUP_IsPartnerNPC == true
                or md.TDDUP_CompanionActor == true
                or md.TDDUP_AdoptedExternalSpouse == true
                or md.wolfCompanionFrameworkAdopted == true
                or md.tddupCompanionMember == true
                or md.TDDUP_BrainId ~= nil
                or stable ~= nil
        end

        local function ensureMemberInRoster(ch)
            if not ch then return end
            WolfCompanion.members = WolfCompanion.members or {}
            for i = 1, #WolfCompanion.members do
                if sameCharacter(WolfCompanion.members[i], ch) then return end
            end
            table.insert(WolfCompanion.members, ch)
        end

        function Q.repairDirectControlIdentity(ch, reason)
            if not ch or looksLikePartnerDespitePollution(ch) ~= true then
                return false, "not_partner"
            end

            local md = mdOf(ch)
            if not md then return false, "no_moddata" end

            local stable = stablePartnerId(md)
            local polluted = md.wolfCompanionOriginalPlayer == true
                or md.tddupCompanionOriginalPlayer == true
                or tostring(md.wolfCompanionId or "") == "wolfcompanion_original_player"
                or md.TDDUP_OriginalPlayerShell == true

            if polluted ~= true and tostring(md.wolfCompanionId or "") ~= "" then
                ensureMemberInRoster(ch)
                return true, "already_clean"
            end

            md.wolfCompanionOriginalPlayer = false
            md.tddupCompanionOriginalPlayer = false
            md.TDDUP_OriginalPlayerShell = false
            md.wolfCompanionMember = true
            md.tddupCompanionMember = true
            md.TDDUP_IsPartnerNPC = true
            md.TDDUP_CompanionActor = true

            if stable then
                md.wolfCompanionId = stable
            elseif tostring(md.wolfCompanionId or "") == "wolfcompanion_original_player" then
                md.wolfCompanionId = "wolfcompanion_member_1"
            end

            if md.tddupCompanionId == nil and md.wolfCompanionId ~= nil then
                md.tddupCompanionId = tostring(md.wolfCompanionId)
            end
            if md.TDDUP_UUID == nil and md.tddupCompanionId ~= nil then
                md.TDDUP_UUID = tostring(md.tddupCompanionId)
            end

            ensureMemberInRoster(ch)

            if TDDUPCompanionCore and TDDUPCompanionCore.state then
                TDDUPCompanionCore.state.npc = ch
                TDDUPCompanionCore.state.npcId = md.TDDUP_UUID or md.tddupCompanionId or md.wolfCompanionId
                pcall(function()
                    if ch.getSquare then TDDUPCompanionCore.state.npcSquare = ch:getSquare() end
                end)
            end

            local D = directControl()
            if D then D.bondedSpouse = ch end

            log("repaired direct-control spouse identity"
                .. " reason=" .. tostring(reason or "unknown")
                .. " id=" .. tostring(md.wolfCompanionId)
                .. " stable=" .. tostring(stable))
            return true, "repaired"
        end

        function Q.repairAnyPartnerIdentity(reason)
            local active = activePlayer(0)
            local candidates, seen = {}, {}

            local function add(ch)
                if not ch or sameCharacter(ch, active) then return end
                local key = tostring(ch)
                if seen[key] then return end
                seen[key] = true
                table.insert(candidates, ch)
            end

            if TDDUPCompanionCore and TDDUPCompanionCore.state then
                add(TDDUPCompanionCore.state.npc)
            end

            if WolfCompanion and type(WolfCompanion.members) == "table" then
                for i = 1, #WolfCompanion.members do add(WolfCompanion.members[i]) end
            end

            pcall(function()
                if IsoPlayer and IsoPlayer.getPlayers then
                    local players = IsoPlayer.getPlayers()
                    if players and players.size then
                        for i = 0, players:size() - 1 do add(players:get(i)) end
                    end
                end
            end)

            for _, ch in ipairs(candidates) do
                if looksLikePartnerDespitePollution(ch) == true then
                    local md = mdOf(ch)
                    local polluted = md and (
                        md.wolfCompanionOriginalPlayer == true
                        or md.tddupCompanionOriginalPlayer == true
                        or tostring(md.wolfCompanionId or "") == "wolfcompanion_original_player"
                        or md.TDDUP_OriginalPlayerShell == true
                    )
                    if polluted then
                        return Q.repairDirectControlIdentity(ch, reason or "scan")
                    end
                end
            end
            return false, "no_polluted_partner_found"
        end

        function Q.quarantineRoster(reason)
            -- Heal saves that were exposed to R13X before running destructive pruning.
            Q.repairAnyPartnerIdentity("pre-quarantine:" .. tostring(reason or "unknown"))
            Q.seedCurrentPlayer()
        
            local removed = 0
            local p = activePlayer(0)
        
            safe("clearCoreNpc", function()
                if TDDUPCompanionCore and TDDUPCompanionCore.state then
                    local state = TDDUPCompanionCore.state
                    local npc = state.npc
                    if npc and sameDirectControlledSpouse(npc) ~= true
                        and Q.isForbiddenSpouseTarget(npc, p) == true then
                        perfCount("identityQuarantine.invalidCoreNpc", 1)
                        local invalidReason = diagForbiddenReason(npc, p)
                        perfCount("identityQuarantine.invalidReason." .. diagToken(invalidReason), 1)
                        log("R14P9A invalid core npc detected"
                            .. " invalidReason=" .. tostring(invalidReason)
                            .. " quarantineReason=" .. tostring(reason or "unknown")
                            .. " " .. diagActorSnapshot("coreNpc", npc, p)
                            .. " " .. diagActorSnapshot("player", p, p))
                        local directDiag = directControl()
                        if directDiag and directDiag.bondedSpouse then
                            log("R14P9A bonded spouse snapshot"
                                .. " active=" .. tostring(directDiag.active == true)
                                .. " " .. diagActorSnapshot("bondedSpouse", directDiag.bondedSpouse, p))
                        else
                            log("R14P9A bonded spouse snapshot active="
                                .. tostring(directDiag and directDiag.active == true)
                                .. " bondedSpouse=nil")
                        end

                        -- R14P6: a direct-control/local-player round trip can leave
                        -- CompanionCore pointing at the original player shell even
                        -- though the bonded spouse is still valid. The old R13X2
                        -- quarantine treated that as a destructive clear, producing
                        -- WORLD_NO_COMPANION until a command manually rebound Xiao.
                        -- Prefer a known valid bonded spouse before clearing anything.
                        local replacement, source = findReplacementPartner(p)
                        if replacement then
                            Q.repairDirectControlIdentity(
                                replacement,
                                "quarantine-core-rebind:" .. tostring(reason or "unknown")
                            )

                            state.npc = replacement
                            local md = mdOf(replacement)
                            if md then
                                state.npcId = md.TDDUP_UUID
                                    or md.tddupCompanionId
                                    or md.wolfCompanionId
                            end
                            pcall(function()
                                if replacement.getSquare then
                                    state.npcSquare = replacement:getSquare()
                                end
                            end)

                            -- If Follow owned the spouse when the stale pointer was
                            -- detected, cancel only the stale Follow path lease and
                            -- retarget the current local player. Do not disturb
                            -- Stay/Guard/Relax or timed-action ownership.
                            local brain = state.brain
                            local order = string.lower(tostring(brain and brain.order or ""))
                            if brain and (order == "follow" or order == "") then
                                brain.order = "follow"
                                brain.requestedOrder = "follow"
                                brain.targetPlayer = p
                                brain.targetZombie = nil
                                brain.currentTask = nil
                                local P = TDDUPCompanionCore.Private
                                if P and type(P.resetFollowPathLease) == "function" then
                                    pcall(P.resetFollowPathLease,
                                        replacement,
                                        "identity-quarantine-core-rebind",
                                        true)
                                else
                                    brain.path = nil
                                    brain.pathTarget = nil
                                end
                            end

                            perfCount("identityQuarantine.coreRebind", 1)
                            log("rebound invalid core npc to bonded spouse"
                                .. " source=" .. tostring(source)
                                .. " order=" .. tostring(order)
                                .. " reason=" .. tostring(reason or "unknown"))
                        else
                            state.npc = nil
                            state.npcSquare = nil
                            state.npcId = nil
                            perfCount("identityQuarantine.coreClear", 1)
                            removed = removed + 1
                            log("cleared invalid core npc no replacement"
                                .. " reason=" .. tostring(reason or "unknown")
                                .. " invalidReason=" .. tostring(invalidReason))
                        end
                    end
                end
            end, nil)
        
            safe("pruneMembers", function()
                if WolfCompanion and type(WolfCompanion.members) == "table" then
                    for i = #WolfCompanion.members, 1, -1 do
                        local m = WolfCompanion.members[i]
                        if m and Q.isOriginalPlayerShell(m) == true and isActiveLocalPlayer(m) ~= true then
                            table.remove(WolfCompanion.members, i)
                            perfCount("identityQuarantine.memberPrune", 1)
                            removed = removed + 1
                        end
                    end
                    if WolfCompanion.selected and tonumber(WolfCompanion.selected) and tonumber(WolfCompanion.selected) > #WolfCompanion.members then
                        WolfCompanion.selected = #WolfCompanion.members > 0 and 1 or nil
                    end
                end
            end, nil)
        
            if removed > 0 then
                log("quarantined original-player spouse target(s)=" .. tostring(removed) .. " reason=" .. tostring(reason or "unknown"))
            end
        
            return removed
        end
        
        local function wrapCoreResolvers()
            if not WolfCompanion or Q._coreWrapped == true then return end
        
            if type(WolfCompanion.isInactiveCompanionMember) == "function" then
                local oldIsInactive = WolfCompanion.isInactiveCompanionMember
                WolfCompanion.isInactiveCompanionMember = function(character)
                    if Q.isForbiddenSpouseTarget(character, activePlayer(0)) == true then return false end
                    return oldIsInactive(character) == true
                end
            end
        
            if type(WolfCompanion.getInactiveMember) == "function" then
                local oldGetInactive = WolfCompanion.getInactiveMember
                WolfCompanion.getInactiveMember = function(...)
                    local member, idx = oldGetInactive(...)
                    if Q.isValidSpouseTarget(member, activePlayer(0)) == true then return member, idx end
        
                    if type(WolfCompanion.members) == "table" then
                        for i = 1, #WolfCompanion.members do
                            local m = WolfCompanion.members[i]
                            if Q.isValidSpouseTarget(m, activePlayer(0)) == true then return m, i end
                        end
                    end
                    return nil, nil
                end
            end
        
            Q._coreWrapped = true
        end
        
        local function wrapBringMeAlong()
            if not WolfCompanion or not WolfCompanion.BringMeAlong or Q._bringWrapped == true then return end
            local Bring = WolfCompanion.BringMeAlong
        
            if type(Bring.findKnownSpouse) == "function" then
                local oldFind = Bring.findKnownSpouse
                Bring.findKnownSpouse = function(playerIndex)
                    Q.quarantineRoster("bring-find")
                    local player = activePlayer(playerIndex or 0)
                    local found = safe("oldBringFind", function() return oldFind(playerIndex or 0) end, nil)
                    if Q.isValidSpouseTarget(found, player) == true then return found end
        
                    local stateNpc = safe("stateNpc", function()
                        if TDDUPCompanionCore and TDDUPCompanionCore.state then return TDDUPCompanionCore.state.npc end
                        return nil
                    end, nil)
                    if Q.isValidSpouseTarget(stateNpc, player) == true then return stateNpc end
        
                    if type(WolfCompanion.members) == "table" then
                        for i = 1, #WolfCompanion.members do
                            local m = WolfCompanion.members[i]
                            if Q.isValidSpouseTarget(m, player) == true then return m end
                        end
                    end
                    return nil
                end
            end
        
            if type(Bring.perform) == "function" then
                local oldPerform = Bring.perform
                Bring.perform = function(playerIndex, member)
                    if Q.isForbiddenSpouseTarget(member, activePlayer(playerIndex or 0)) == true then
                        member = nil
                    end
                    return oldPerform(playerIndex, member)
                end
            end
        
            if type(Bring.addContextOption) == "function" then
                local oldAddContextOption = Bring.addContextOption
                Bring.addContextOption = function(sub, member, playerIndex, opts)
                    if Q.isForbiddenSpouseTarget(member, activePlayer(playerIndex or 0)) == true then
                        return nil
                    end
                    return oldAddContextOption(sub, member, playerIndex, opts)
                end
            end
        
            Q._bringWrapped = true
        end
        
        function Q.install(reason)
            wrapCoreResolvers()
            wrapBringMeAlong()
            Q.quarantineRoster(reason or "install")
        end
        
        if Events and Events.OnGameStart then
            Events.OnGameStart.Add(function()
                Q.install("game-start")
            end)
        end
        
        if Events and Events.OnCreatePlayer then
            Events.OnCreatePlayer.Add(function()
                Q.install("create-player")
            end)
        end
        
        if Events and Events.OnPlayerDeath then
            Events.OnPlayerDeath.Add(function(player)
                local md = mdOf(player)
                if md then
                    md.TDDUP_OriginalPlayerCorpseQuarantined = true
                    md.TDDUP_OriginalPlayerCorpseQuarantineVersion = Q.version
                end
                Q.quarantineRoster("player-death")
            end)
        end
        
        if Events and Events.EveryTenMinutes and Q._coarseHooked ~= true then
            Events.EveryTenMinutes.Add(function() Q.install("periodic") end)
            Q._coarseHooked = true
        end
        
        Q.install("load")
        log("loaded " .. tostring(Q.version) .. " activePlayerForbidden=true originalPlayerCorpseForbidden=true bringMeAlongWrapped=true rosterPrune=true directControlAware=true saveRepair=true")
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 013: ZZZZZZZZZZZZZZZZZ_TDDUP_PlayerQuarantine.lua =====

-- ===== BEGIN ABSORBED SOURCE 014: ZZZZZZZZZZZZZZZZZZ_TDDUP_UILayout.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- TDDUP UI Layout Manager
        -- WolfForge v28dd
        --
        -- Shared save/load/reset helpers for TDDUP custom UI windows.
        -- Window controls now live inside each window's own gear/toolbox panel, not in world context menus.
        
        TDDUPUILayout = TDDUPUILayout or {}
        local UI = TDDUPUILayout
        
        UI.version = "v28hs-inventory-window-layout"
        UI._memory = UI._memory or { textScale = 1.0, windows = {}, windowPrefs = {} }
        
        local function safe(fn, fallback)
            local ok, a, b, c = pcall(fn)
            if ok then
                if a == nil then return fallback end
                return a, b, c
            end
            return fallback
        end
        
        local function clamp(v, lo, hi)
            v = tonumber(v) or lo
            if v < lo then return lo end
            if v > hi then return hi end
            return v
        end
        
        local function store()
            local data = nil
            safe(function()
                if ModData and ModData.getOrCreate then
                    -- Keep the old key so existing v28db window positions migrate forward.
                    data = ModData.getOrCreate("TDDUPUILayout_v28db")
                end
            end, nil)
            if not data then data = UI._memory end
            data.windows = data.windows or {}
            data.windowPrefs = data.windowPrefs or {}
            data.textScale = clamp(data.textScale or UI._memory.textScale or 1.0, 0.75, 1.75)
            UI._memory = data
            return data
        end
        
        local function screenClamp(x, y, w, h)
            w = math.max(360, tonumber(w or 800) or 800)
            h = math.max(260, tonumber(h or 540) or 540)
            local sw, sh = 1920, 1080
            safe(function()
                if getCore then
                    sw = getCore():getScreenWidth()
                    sh = getCore():getScreenHeight()
                end
            end, nil)
            x = clamp(x or 80, 0, math.max(0, sw - 80))
            y = clamp(y or 80, 0, math.max(0, sh - 80))
            if x + w > sw then x = math.max(0, sw - w) end
            if y + h > sh then y = math.max(0, sh - h) end
            return math.floor(x), math.floor(y), math.floor(w), math.floor(h)
        end
        
        function UI.getTextScale(defaultValue)
            local data = store()
            return clamp(data.textScale or defaultValue or 1.0, 0.75, 1.75)
        end
        
        function UI.setTextScale(value, reason)
            local data = store()
            data.textScale = clamp(value or 1.0, 0.75, 1.75)
            UI._memory.textScale = data.textScale
            safe(function() if ModData and ModData.transmit then ModData.transmit("TDDUPUILayout_v28db") end end, nil)
            print("[TDDUPUILayout] textScale=" .. tostring(data.textScale) .. " reason=" .. tostring(reason or "set"))
            return data.textScale
        end
        
        function UI.bumpTextScale(delta, reason)
            return UI.setTextScale(UI.getTextScale(1.0) + (tonumber(delta) or 0), reason or "bump")
        end
        
        function UI.getWindowPrefs(key)
            local data = store()
            key = tostring(key or "default")
            data.windowPrefs[key] = data.windowPrefs[key] or {}
            return data.windowPrefs[key]
        end
        
        function UI.getWindowPref(key, prefKey, defaultValue)
            local prefs = UI.getWindowPrefs(key)
            local v = prefs[tostring(prefKey or "")]
            if v == nil then return defaultValue end
            return v
        end
        
        function UI.setWindowPref(key, prefKey, value, reason)
            local prefs = UI.getWindowPrefs(key)
            prefs[tostring(prefKey or "")] = value
            safe(function() if ModData and ModData.transmit then ModData.transmit("TDDUPUILayout_v28db") end end, nil)
            print("[TDDUPUILayout] pref window=" .. tostring(key or "") .. " key=" .. tostring(prefKey or "") .. " value=" .. tostring(value) .. " reason=" .. tostring(reason or "set"))
            return value
        end
        
        function UI.getWindowTextScale(key, defaultValue)
            local raw = UI.getWindowPref(key, "textScale", nil)
            if raw ~= nil then return clamp(raw, 0.75, 1.75) end
            return UI.getTextScale(defaultValue or 1.0)
        end
        
        function UI.setWindowTextScale(key, value, reason)
            return UI.setWindowPref(key, "textScale", clamp(value, 0.75, 1.75), reason or "window-text-scale")
        end
        
        function UI.getUIFont(size, windowKey)
            local s = windowKey and UI.getWindowTextScale(windowKey, 1.0) or UI.getTextScale(1.0)
            size = tostring(size or "small"):lower()
            if s >= 1.28 then
                if size == "tiny" or size == "small" then return UIFont.Medium end
                return UIFont.Large
            elseif s >= 1.08 then
                if size == "tiny" then return UIFont.Small end
                if size == "small" then return UIFont.Medium end
                return UIFont.Large
            elseif s <= 0.86 then
                return UIFont.Small
            end
            if size == "large" then return UIFont.Large end
            if size == "medium" then return UIFont.Medium end
            return UIFont.Small
        end
        
        function UI.scaled(value, minValue, windowKey)
            local scale = windowKey and UI.getWindowTextScale(windowKey, 1.0) or UI.getTextScale(1.0)
            local v = math.floor((tonumber(value) or 0) * scale)
            if minValue then v = math.max(tonumber(minValue) or 0, v) end
            return v
        end
        
        function UI.captureWindow(key, win)
            key = tostring(key or "")
            if key == "" or not win then return false end
            local data = store()
            local x = safe(function() return win:getX() end, win.x or 80)
            local y = safe(function() return win:getY() end, win.y or 80)
            local w = safe(function() return win:getWidth() end, win.width or 800)
            local h = safe(function() return win:getHeight() end, win.height or 540)
            x, y, w, h = screenClamp(x, y, w, h)
            data.windows[key] = { x = x, y = y, w = w, h = h }
            return true
        end
        
        function UI.getWindowBounds(key, defaultX, defaultY, defaultW, defaultH)
            local data = store()
            local b = data.windows and data.windows[tostring(key or "")] or nil
            if b then
                return screenClamp(b.x, b.y, b.w, b.h)
            end
            return screenClamp(defaultX, defaultY, defaultW, defaultH)
        end
        
        function UI.applyWindowBounds(key, win)
            if not win then return false end
            local x, y, w, h = UI.getWindowBounds(key, win.x, win.y, win.width, win.height)
            safe(function() if win.setX then win:setX(x) else win.x = x end end, nil)
            safe(function() if win.setY then win:setY(y) else win.y = y end end, nil)
            safe(function() if win.setWidth then win:setWidth(w) else win.width = w end end, nil)
            safe(function() if win.setHeight then win:setHeight(h) else win.height = h end end, nil)
            safe(function() if win.layoutControls then win:layoutControls(true) end end, nil)
            return true
        end
        
        function UI.attachWindow(key, win)
            if not win then return false end
            win.TDDUPUILayoutKey = tostring(key or "")
            safe(function() if win.setResizable then win:setResizable(true) end end, nil)
            UI.applyWindowBounds(key, win)
            UI.captureWindow(key, win)
            return true
        end
        
        function UI.resetWindow(key, reason)
            local data = store()
            key = tostring(key or "")
            if key == "" then return false end
            data.windows[key] = nil
            data.windowPrefs[key] = nil
            safe(function() if ModData and ModData.transmit then ModData.transmit("TDDUPUILayout_v28db") end end, nil)
            print("[TDDUPUILayout] reset window=" .. key .. " reason=" .. tostring(reason or "manual"))
            return true
        end
        
        function UI.saveAll(reason)
            safe(function()
                if TDDUPCompanionCore and TDDUPCompanionCore._inventoryWindow then
                    UI.captureWindow("inventory", TDDUPCompanionCore._inventoryWindow)
                end
            end, nil)
            safe(function() if ModData and ModData.transmit then ModData.transmit("TDDUPUILayout_v28db") end end, nil)
            print("[TDDUPUILayout] saved reason=" .. tostring(reason or "manual"))
            return true
        end
        
        function UI.loadAll(reason)
            safe(function()
                if TDDUPCompanionCore and TDDUPCompanionCore._inventoryWindow then
                    UI.applyWindowBounds("inventory", TDDUPCompanionCore._inventoryWindow)
                end
            end, nil)
            print("[TDDUPUILayout] loaded reason=" .. tostring(reason or "manual"))
            return true
        end
        
        function UI.resetAll(reason)
            local data = store()
            data.windows = {}
            data.windowPrefs = {}
            data.textScale = 1.0
            UI._memory = data
            safe(function() if ModData and ModData.transmit then ModData.transmit("TDDUPUILayout_v28db") end end, nil)
            print("[TDDUPUILayout] reset reason=" .. tostring(reason or "manual"))
            return true
        end
        
        if Events and Events.OnGameStart and UI._gameStartHooked ~= true then
            Events.OnGameStart.Add(function() store() end)
            UI._gameStartHooked = true
        end
        
        print("[TDDUPUILayout] loaded " .. tostring(UI.version)
            .. " inventoryToolbox=true perWindowTextScale=true perWindowPrefs=true contextOptionsRemoved=true noGameplayOwnership=true")
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 014: ZZZZZZZZZZZZZZZZZZ_TDDUP_UILayout.lua =====


-- ===== HF53 RELATIONSHIP WHEEL / DIALOGUE ROUTING DIAGNOSTIC =====
function TDDUP_HF53_RelationshipWheelStatus()
    local W = WolfCompanion and WolfCompanion.CommandWheel or nil
    local PD = WolfBond and WolfBond.PairedDialogue or nil
    local directCount = PD and PD.directQueue and #PD.directQueue or 0
    local sceneCount = PD and PD.queue and #PD.queue or 0
    local lease = PD and PD.getDialogueLeaseOwner and PD.getDialogueLeaseOwner() or nil
    print("[TDDUP HF53] relationshipWheel=" .. tostring(W and type(W.openRelationship) == "function")
        .. " relationshipAction=" .. tostring(W and type(W.issueRelationshipAction) == "function")
        .. " pairedSay=" .. tostring(PD and type(PD.say) == "function")
        .. " surfaceWrapperOpts=true"
        .. " leaseOwner=" .. tostring(lease or "none")
        .. " directQueue=" .. tostring(directCount)
        .. " sceneQueue=" .. tostring(sceneCount))
    return true
end
