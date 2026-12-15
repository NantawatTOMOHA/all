-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.IntroScene = WolfBond.IntroScene or {
    loaded = true,
    version = "hf91-new-save-hour-and-bridge-retry",
    tick = 0,
    pendingNewSaveCreator = false
}

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.newSaveSpouseOnboarding = WolfBond.Config.newSaveSpouseOnboarding ~= false
WolfBond.Config.newSaveOnboardingMaxWorldAgeHours = WolfBond.Config.newSaveOnboardingMaxWorldAgeHours or 3.0
WolfBond.Config.newSaveOnboardingOpenDelayTicks = WolfBond.Config.newSaveOnboardingOpenDelayTicks or 120
WolfBond.Config.newSaveIntroDialogue = WolfBond.Config.newSaveIntroDialogue ~= false
WolfBond.Config.newSaveIntroSetFollow = WolfBond.Config.newSaveIntroSetFollow ~= false
WolfBond.Config.newSaveIntroFollowHandoffDelayTicks = WolfBond.Config.newSaveIntroFollowHandoffDelayTicks or 120
WolfBond.Config.newSaveIntroFollowHandoffConfirmDelayTicks = WolfBond.Config.newSaveIntroFollowHandoffConfirmDelayTicks or 80
-- HF91: retry a transiently absent Java/Kahlua readiness global during initial
-- onboarding only. Never bypass the Java bridge gate or auto-open on old saves.
WolfBond.Config.newSaveBridgeRetryIntervalTicks = WolfBond.Config.newSaveBridgeRetryIntervalTicks or 120
WolfBond.Config.newSaveBridgeRetryMaxAttempts = WolfBond.Config.newSaveBridgeRetryMaxAttempts or 20
WolfBond.Config.newSaveOnboardingRequiresNewGameEvent = WolfBond.Config.newSaveOnboardingRequiresNewGameEvent == true -- v28ez default false: allow rescue if missing IntroScene on a fresh save

require "WolfBond/WolfBond_State"
require "WolfBond/WolfBond_AddressBook"
require "WolfBond/WolfBond_BondIdentity"
require "WolfBond/WolfBond_PairedDialogue"

local STORE_KEY = "WolfBond_Onboarding"

local function getStore()
    local data = nil
    if ModData and ModData.getOrCreate then
        local ok, result = pcall(function() return ModData.getOrCreate(STORE_KEY) end)
        if ok and type(result) == "table" then data = result end
    end
    if not data then
        WolfBond.__OnboardingStoreFallback = WolfBond.__OnboardingStoreFallback or {}
        data = WolfBond.__OnboardingStoreFallback
    end

    data.version = WolfBond.IntroScene.version
    data.status = data.status or "new"
    return data
end

local function transmitStore()
    if ModData and ModData.transmit then
        pcall(function() ModData.transmit(STORE_KEY) end)
    end
end

local function worldAgeHours()
    return WolfBond.nowHours and WolfBond.nowHours() or 0
end

local function hasActivePair()
    if not WolfBond.BondIdentity or not WolfBond.BondIdentity.getActivePairRecord then return false end
    local pair = WolfBond.BondIdentity.getActivePairRecord()
    return pair ~= nil
end

local function createdCompanionCount()
    if WolfCompanion and WolfCompanion.countCreatedCompanions then
        local ok, count = pcall(function() return WolfCompanion.countCreatedCompanions() end)
        if ok and tonumber(count) then return tonumber(count) end
    end
    return 0
end

-- Steam v1.1.40: central gate for optional family commentary.
-- The intro's saved "complete" flag is written only after the five-line
-- paired scene finishes and its follow handoff has been processed.
-- Pair proximity and the speech queues must also be clear; there is no
-- fallback to a solo player remark when no spouse is present.
function WolfBond.IntroScene.canBeginFamilyCommentary()
    local store = getStore()
    local status = tostring(store.status or "new")
    if WolfBond.IntroScene.pendingOpenTicks
        or WolfBond.IntroScene.pendingNewSaveCreator == true
        or WolfBond.IntroScene.pendingFollowHandoff
        or WolfBond.IntroScene.pendingFollowConfirm
        or status == "scheduled" or status == "awaiting_creator"
        or status == "intro_active" then
        return false, "opening_conversation_pending:" .. status
    end
    if store.complete == true and tonumber(store.completedAtHours) then
        -- Allow the last opening line and follower transition to clear first.
        local elapsedMinutes = (worldAgeHours() - tonumber(store.completedAtHours)) * 60
        if elapsedMinutes < 5 then return false, "opening_conversation_cooldown" end
    end

    local bond = WolfBond and WolfBond.BondIdentity
    local pd = WolfBond and WolfBond.PairedDialogue
    if not (bond and bond.getActivePairRecord and pd and pd.resolveSpeaker) then
        return false, "pair_system_unavailable"
    end
    local okPair, pair = pcall(bond.getActivePairRecord)
    if not okPair or not pair then return false, "no_bonded_spouse" end
    local okA, spouseA = pcall(pd.resolveSpeaker, pair, "spouseA")
    local okB, spouseB = pcall(pd.resolveSpeaker, pair, "spouseB")
    if not okA or not okB or not spouseA or not spouseB or spouseA == spouseB then
        return false, "both_spouses_not_loaded"
    end
    if spouseA.isDead then
        local ok, dead = pcall(function() return spouseA:isDead() end)
        if ok and dead == true then return false, "spouse_unavailable" end
    end
    if spouseB.isDead then
        local ok, dead = pcall(function() return spouseB:isDead() end)
        if ok and dead == true then return false, "spouse_unavailable" end
    end
    if pd.isPassiveOrderSpeechSuspended and pd.isPassiveOrderSpeechSuspended() then
        return false, "spouse_speech_suspended"
    end
    if pd.isSceneProximityOk then
        local ok, close, reason = pcall(pd.isSceneProximityOk, pair)
        if not ok or close ~= true then return false, "spouse_not_nearby:" .. tostring(reason) end
    end
    if type(pd.queue) == "table" and #pd.queue > 0 then return false, "scene_busy" end
    if type(pd.directQueue) == "table" and #pd.directQueue > 0 then return false, "direct_speech_busy" end
    return true, pair
end

-- The B42 world-age clock is offset from the sandbox starting hour; PZ
-- considers 07:00 the day boundary. A 05:00 start must NOT appear to be
-- an old save just because the raw getWorldAgeHours() is offset.
-- NightsSurvived + the selected starting hour is used only for the initial
-- onboarding window; persistent worldAgeHours remains our timestamp.
local function newSaveElapsedHours()
    local gt = getGameTime and getGameTime() or nil
    if gt and gt.getNightsSurvived and gt.getTimeOfDay and gt.getStartTimeOfDay then
        local ok, nights, now, startHour = pcall(function()
            return gt:getNightsSurvived(), gt:getTimeOfDay(), gt:getStartTimeOfDay()
        end)
        nights, now, startHour = tonumber(nights), tonumber(now), tonumber(startHour)
        if ok and nights and now and startHour then
            if nights > 0 then return math.huge, "nights_survived_" .. tostring(nights) end
            local elapsed = (now - startHour + 24) % 24
            return elapsed, "clock_since_sandbox_start"
        end
    end
    return worldAgeHours(), "fallback_world_age"
end

function WolfBond.IntroScene.isEligibleForNewSaveOnboarding()
    if WolfBond.Config.newSaveSpouseOnboarding ~= true then return false, "disabled" end
    if WolfBondFamilyStart
    and WolfBondFamilyStart.ShouldSuppressLegacyOnLoadSpousePrompt
    and WolfBondFamilyStart.ShouldSuppressLegacyOnLoadSpousePrompt() then
        return false, "family_start_sandbox_suppressed_legacy_spouse_prompt"
    end
    local store = getStore()

    if store.complete == true then return false, "complete" end
    if store.cancelled == true then return false, "cancelled" end
    if store.status == "awaiting_creator" or store.status == "intro_active" then return false, store.status end
    if WolfBond.Config.newSaveOnboardingRequiresNewGameEvent ~= false and store.newGameEventSeen ~= true then
        return false, "not_new_game_event_existing_save_should_use_radio"
    end
    if hasActivePair() then return false, "active_pair_exists" end
    if createdCompanionCount() > 0 then return false, "created_companion_exists" end

    local elapsed, ageMethod = newSaveElapsedHours()
    if elapsed > (WolfBond.Config.newSaveOnboardingMaxWorldAgeHours or 3.0) then
        return false, "save_not_new_elapsed_" .. tostring(elapsed) .. "_method_" .. tostring(ageMethod)
    end

    local player = getSpecificPlayer and getSpecificPlayer(0) or getPlayer()
    if not player then return false, "no_player" end

    return true, "eligible:" .. tostring(ageMethod) .. ":" .. tostring(elapsed)
end

local function javaRenderBridgeReady()
    if type(TDDUPCompanionJavaBridgeReady) ~= "function" then
        return false, "ready_function_missing"
    end
    local ok, ready = pcall(TDDUPCompanionJavaBridgeReady)
    if not ok then return false, "ready_check_error:" .. tostring(ready) end
    if ready ~= true then return false, "bridge_not_ready" end
    return true, "ready"
end

local function recordBridgeBlockedOnboarding(reason)
    local store = getStore()
    store.status = "waiting_for_java_bridge"
    store.bridgeBlockedAtHours = worldAgeHours()
    store.bridgeBlockedReason = tostring(reason or "bridge_missing")
    store.scheduledAtHours = nil
    store.creatorOpenedAtHours = nil
    WolfBond.IntroScene.pendingOpenTicks = nil
    WolfBond.IntroScene.pendingNewSaveCreator = false
    -- Never retry infinitely, and do not create a spouse with no render bridge.
    WolfBond.IntroScene.pendingBridgeRetryTicks = tonumber(WolfBond.Config.newSaveBridgeRetryIntervalTicks) or 120
    WolfBond.IntroScene.bridgeRetryAttempts = (WolfBond.IntroScene.bridgeRetryAttempts or 0)
    WolfBond.IntroScene.ensureTick()
    transmitStore()
end

function WolfBond.IntroScene.scheduleNewSaveCreator()
    -- Eligibility must be checked BEFORE the bridge: existing saves or a
    -- created pair must never be rewritten to waiting_for_java_bridge.
    local eligible, eligibilityReason = WolfBond.IntroScene.isEligibleForNewSaveOnboarding()
    if not eligible then
        print("WolfBond_IntroScene: new-save onboarding skipped - " .. tostring(eligibilityReason))
        return false, eligibilityReason
    end

    local bridgeOK, bridgeReason = javaRenderBridgeReady()
    if bridgeOK ~= true then
        recordBridgeBlockedOnboarding(bridgeReason)
        if (WolfBond.IntroScene.bridgeRetryAttempts or 0) == 0 then
            print("WolfBond_IntroScene HF91: waiting for Java bridge reason=" .. tostring(bridgeReason)
                .. " eligible=" .. tostring(eligibilityReason)
                .. " retryInterval=" .. tostring(WolfBond.IntroScene.pendingBridgeRetryTicks)
                .. " maxAttempts=" .. tostring(WolfBond.Config.newSaveBridgeRetryMaxAttempts))
        end
        return false, "java_bridge_waiting"
    end

    local store = getStore()
    store.status = "scheduled"
    store.scheduledAtHours = worldAgeHours()
    store.openDelayTicks = WolfBond.Config.newSaveOnboardingOpenDelayTicks or 120
    store.scheduledBy = "HF91_eligible_and_java_bridge_ready"
    store.bridgeBlockedReason = nil
    WolfBond.IntroScene.pendingBridgeRetryTicks = nil
    WolfBond.IntroScene.bridgeRetryAttempts = 0
    WolfBond.IntroScene.pendingOpenTicks = store.openDelayTicks
    WolfBond.IntroScene.ensureTick()
    transmitStore()

    print("WolfBond_IntroScene HF91: spouse creator scheduled delay=" .. tostring(store.openDelayTicks)
        .. " eligible=" .. tostring(eligibilityReason))
    return true, "scheduled"
end

function WolfBond.IntroScene.openNewSaveCreator()
    local store = getStore()
    if store.status ~= "scheduled" then return false, "not_scheduled" end

    local bridgeOK, bridgeReason = javaRenderBridgeReady()
    if bridgeOK ~= true then
        recordBridgeBlockedOnboarding(bridgeReason)
        print("WolfBond_IntroScene HF91: bridge lost before creator open; waiting reason="
            .. tostring(bridgeReason))
        return false, "java_bridge_waiting"
    end

    if not WolfCompanion or not WolfCompanion.openRecruitCreator then
        print("WolfBond_IntroScene: creator open failed - WolfCompanion.openRecruitCreator missing")
        return false, "creator_missing"
    end

    store.status = "awaiting_creator"
    store.creatorOpenedAtHours = worldAgeHours()
    WolfBond.IntroScene.pendingNewSaveCreator = true
    transmitStore()

    print("WolfBond_IntroScene: opening new-save spouse creator")
    WolfCompanion.openRecruitCreator()
    return true, "opened"
end


local function characterName(character)
    if not character then return "nil" end
    if WolfBond and WolfBond.characterName then
        local ok, name = pcall(function() return WolfBond.characterName(character) end)
        if ok and name then return tostring(name) end
    end
    if character.getDescriptor then
        local ok, desc = pcall(function() return character:getDescriptor() end)
        if ok and desc then
            local forename = desc.getForename and desc:getForename() or ""
            local surname = desc.getSurname and desc:getSurname() or ""
            local full = tostring(forename) .. " " .. tostring(surname)
            full = full:gsub("^%s+", ""):gsub("%s+$", "")
            if full ~= "" then return full end
        end
    end
    return tostring(character)
end

local function distanceBetween(a, b)
    if not a or not b or not a.getX or not b.getX then return nil end
    local dx = (a:getX() or 0) - (b:getX() or 0)
    local dy = (a:getY() or 0) - (b:getY() or 0)
    return math.sqrt(dx * dx + dy * dy)
end

function WolfBond.IntroScene.ensureTick()
    if WolfBond.IntroScene.tickRegistered == true then return true end
    if not (Events and Events.OnTick) then return false end
    Events.OnTick.Add(WolfBond.IntroScene.onTick)
    WolfBond.IntroScene.tickRegistered = true
    return true
end

function WolfBond.IntroScene.releaseTickIfIdle()
    if WolfBond.IntroScene.pendingOpenTicks
        or WolfBond.IntroScene.pendingBridgeRetryTicks
        or WolfBond.IntroScene.pendingFollowHandoff
        or WolfBond.IntroScene.pendingFollowConfirm then
        return false
    end
    if WolfBond.IntroScene.tickRegistered == true
        and Events and Events.OnTick and Events.OnTick.Remove then
        pcall(function() Events.OnTick.Remove(WolfBond.IntroScene.onTick) end)
    end
    WolfBond.IntroScene.tickRegistered = false
    return true
end

function WolfBond.IntroScene.scheduleFollowHandoff(spouse, pairRecord, delayTicks, reason)
    if not spouse then
        print("WolfBond_IntroScene: follow handoff skipped - missing spouse")
        return false
    end

    WolfBond.IntroScene.pendingFollowHandoff = {
        ticks = tonumber(delayTicks) or tonumber(WolfBond.Config.newSaveIntroFollowHandoffDelayTicks) or 120,
        spouse = spouse,
        pairRecord = pairRecord,
        reason = reason or "scheduled",
        confirmTicks = tonumber(WolfBond.Config.newSaveIntroFollowHandoffConfirmDelayTicks) or 80
    }
    WolfBond.IntroScene.ensureTick()

    print("WolfBond_IntroScene: follow handoff scheduled reason="
        .. tostring(reason or "scheduled")
        .. " delay=" .. tostring(WolfBond.IntroScene.pendingFollowHandoff.ticks)
        .. " spouse=" .. tostring(characterName(spouse)))

    return true
end

function WolfBond.IntroScene.runFollowHandoff(spouse, pairRecord, reason)
    if not spouse then
        print("WolfBond_IntroScene: follow handoff failed - missing spouse")
        return false
    end

    local leader = getSpecificPlayer and getSpecificPlayer(0) or getPlayer()
    local beforeDist = distanceBetween(spouse, leader)

    if WolfCompanion and WolfCompanion.commandFollow and WolfBond.Config.newSaveIntroSetFollow == true then
        pcall(function() WolfCompanion.commandFollow(spouse) end)
    end

    local md = spouse.getModData and spouse:getModData() or nil
    local cmd = md and md.wolfCompanionCommand or "unknown"

    print("WolfBond_IntroScene: follow handoff fired reason="
        .. tostring(reason or "intro_complete")
        .. " spouse=" .. tostring(characterName(spouse))
        .. " command=" .. tostring(cmd)
        .. " dist=" .. tostring(beforeDist))

    return true
end

function WolfBond.IntroScene.confirmFollowHandoff(spouse, pairRecord)
    if not spouse then return false end
    local leader = getSpecificPlayer and getSpecificPlayer(0) or getPlayer()
    local dist = distanceBetween(spouse, leader)
    local md = spouse.getModData and spouse:getModData() or nil
    local cmd = md and md.wolfCompanionCommand or "unknown"

    if WolfCompanion and WolfCompanion.commandFollow and WolfBond.Config.newSaveIntroSetFollow == true and cmd ~= "follow" then
        pcall(function() WolfCompanion.commandFollow(spouse) end)
        md = spouse.getModData and spouse:getModData() or md
        cmd = md and md.wolfCompanionCommand or cmd
    end

    print("WolfBond_IntroScene: follow handoff confirmed spouse="
        .. tostring(characterName(spouse))
        .. " command=" .. tostring(cmd)
        .. " dist=" .. tostring(dist))

    return true
end

function WolfBond.IntroScene.applyOpeningWarmth(player, spouse, pairRecord)
    for _, character in ipairs({ player, spouse }) do
        local state = WolfBond.ensureState and WolfBond.ensureState(character) or nil
        if state then
            state.reunionMemory = {
                active = true,
                source = "new_save_spouse_onboarding",
                pairId = pairRecord and pairRecord.pairId or nil,
                worldAgeHours = worldAgeHours(),
                tone = "already_together_survival_vow"
            }
            state.effects = state.effects or {}
            state.effects.openingWarmthPulse = 0.20
            state.effects.lastOpeningWarmthHours = worldAgeHours()
        end
    end
end

function WolfBond.IntroScene.startNewSaveIntro(player, spouse, pairRecord)
    if not player or not spouse or not pairRecord then return false, "missing_scene_input" end

    local store = getStore()
    store.status = "intro_active"
    store.activePairId = pairRecord.pairId
    store.introStartedAtHours = worldAgeHours()
    store.dialogueFramework = "WolfBond_PairedDialogue"
    transmitStore()

    WolfBond.IntroScene.applyOpeningWarmth(player, spouse, pairRecord)

    if WolfBond.Config.newSaveIntroDialogue ~= true then
        WolfBond.IntroScene.completeIntro(spouse, pairRecord)
        return true, "intro_started_no_dialogue"
    end

    local ok, reason = false, "paired_dialogue_missing"
    local pd = WolfBond and WolfBond.PairedDialogue or nil
    print("WolfBond_IntroScene: paired dialogue check table=" .. tostring(pd ~= nil)
        .. " playScene=" .. tostring(pd and pd.playScene ~= nil)
        .. " queueScene=" .. tostring(pd and pd.queueScene ~= nil))

    local playFn = nil
    if pd and pd.playScene then playFn = pd.playScene end
    if not playFn and pd and pd.queueScene then playFn = pd.queueScene end

    if playFn then
        ok, reason = playFn("new_save_outbreak_intro", pairRecord, {
            clearExisting = true,
            startDelayTicks = 80
        })
    end

    if not ok then
        print("WolfBond_IntroScene: paired dialogue failed/skipped - " .. tostring(reason) .. "; completing intro")
        WolfBond.IntroScene.completeIntro(spouse, pairRecord)
        return false, reason
    end

    print("WolfBond_IntroScene: new-save spouse intro queued through paired dialogue for pair " .. tostring(pairRecord.pairId))
    return true, "intro_started"
end

function WolfBond.IntroScene.completeIntro(spouse, pairRecord)
    local store = getStore()
    store.status = "complete"
    store.complete = true
    store.completedAtHours = worldAgeHours()
    store.activePairId = pairRecord and pairRecord.pairId or store.activePairId
    transmitStore()

    if spouse and WolfCompanion and WolfCompanion.commandFollow and WolfBond.Config.newSaveIntroSetFollow == true then
        WolfBond.IntroScene.runFollowHandoff(spouse, pairRecord, "completeIntro")
    end

    if WolfBond.BondIdentity and WolfBond.BondIdentity.refreshPairSignals then
        pcall(function() WolfBond.BondIdentity.refreshPairSignals(pairRecord, nil, nil, "new_save_intro_complete") end)
    end

    print("WolfBond_IntroScene: new-save spouse intro complete")
end

function WolfBond.IntroScene.onPairedSceneComplete(sceneId, pairRecord)
    if tostring(sceneId) ~= "new_save_outbreak_intro" then return end
    local spouse = nil
    if pairRecord and WolfBond.BondIdentity and WolfBond.BondIdentity.findCharacterByKey then
        spouse = WolfBond.BondIdentity.findCharacterByKey(pairRecord.spouseBKey)
    end

    -- v25d1a: restore the older, better-feeling post-dialogue beat before
    -- the Follow handoff. The dialogue scene completes, the couple has a short
    -- pause, then the leader does the vanilla come-here emote through
    -- WolfCompanion.commandFollow.
    WolfBond.IntroScene.scheduleFollowHandoff(
        spouse,
        pairRecord,
        WolfBond.Config.newSaveIntroFollowHandoffDelayTicks or 120,
        "paired_scene_complete"
    )
end

local function finalizeCreatedSpouseVisibility(member, player)
    if not member or not player then return false, "missing_actor" end

    if WolfCompanion and type(WolfCompanion.initVisual) == "function" then
        pcall(function() WolfCompanion.initVisual(member) end)
    end

    local repair = WolfCompanion and WolfCompanion.VisibilityRepair or nil
    if repair and type(repair.force) == "function" then
        local ok, result, why = pcall(function()
            return repair.force(member, player, "new_save_spouse_post_create", false)
        end)
        if ok then
            print("WolfBond_IntroScene: post-create visibility finalize result="
                .. tostring(result) .. " reason=" .. tostring(why) .. " relocate=false")
            return result == true, why
        end
        print("WolfBond_IntroScene: post-create visibility finalize error=" .. tostring(result))
        return false, tostring(result)
    end

    print("WolfBond_IntroScene: post-create visibility finalize skipped - VisibilityRepair missing")
    return false, "visibility_repair_missing"
end

function WolfBond.IntroScene.onCompanionCreated(member, id, source)
    if WolfBond.IntroScene.pendingNewSaveCreator ~= true then return end

    local store = getStore()
    if store.status ~= "awaiting_creator" then return end

    local player = getSpecificPlayer and getSpecificPlayer(0) or getPlayer()
    if not player or not member then return end

    local pairRecord, reason = WolfBond.BondIdentity.bindPair(player, member, "new_save_onboarding")
    if not pairRecord then
        print("WolfBond_IntroScene: new-save bind failed - " .. tostring(reason))
        store.status = "failed"
        store.failedReason = tostring(reason)
        transmitStore()
        return
    end

    WolfBond.IntroScene.pendingNewSaveCreator = false
    finalizeCreatedSpouseVisibility(member, player)
    WolfBond.IntroScene.startNewSaveIntro(player, member, pairRecord)
end

function WolfBond.IntroScene.onCompanionCreatorCancelled(source)
    local store = getStore()
    if store.status == "awaiting_creator" then
        store.status = "cancelled"
        store.cancelled = true
        store.cancelledBy = source or "creator_cancel"
        store.cancelledAtHours = worldAgeHours()
        WolfBond.IntroScene.pendingNewSaveCreator = false
        transmitStore()
        print("WolfBond_IntroScene: new-save spouse onboarding cancelled")
    end
end

function WolfBond.IntroScene.onTick()
    if WolfBond.IntroScene.pendingBridgeRetryTicks then
        WolfBond.IntroScene.pendingBridgeRetryTicks = WolfBond.IntroScene.pendingBridgeRetryTicks - 1
        if WolfBond.IntroScene.pendingBridgeRetryTicks <= 0 then
            WolfBond.IntroScene.pendingBridgeRetryTicks = nil
            local maxAttempts = tonumber(WolfBond.Config.newSaveBridgeRetryMaxAttempts) or 20
            local attempts = (WolfBond.IntroScene.bridgeRetryAttempts or 0) + 1
            WolfBond.IntroScene.bridgeRetryAttempts = attempts
            local store = getStore()
            -- Always repeat eligibility checks: a player may create or cancel
            -- a spouse manually while the bridge is loading.
            local eligible, why = WolfBond.IntroScene.isEligibleForNewSaveOnboarding()
            if not eligible then
                print("WolfBond_IntroScene HF91: bridge wait abandoned - " .. tostring(why))
                store.status = "new"
                transmitStore()
            else
                local ready, bridgeReason = javaRenderBridgeReady()
                if ready == true then
                    print("WolfBond_IntroScene HF91: Java bridge became ready attempt=" .. tostring(attempts))
                    WolfBond.IntroScene.scheduleNewSaveCreator()
                elseif attempts >= maxAttempts then
                    store.status = "bridge_unavailable"
                    store.bridgeBlockedReason = tostring(bridgeReason)
                    transmitStore()
                    print("WolfBond_IntroScene HF91: bridge did not become ready; creator NOT opened after "
                        .. tostring(attempts) .. " attempts reason=" .. tostring(bridgeReason)
                        .. " - check BAT/Java host and restart")
                else
                    WolfBond.IntroScene.pendingBridgeRetryTicks = tonumber(WolfBond.Config.newSaveBridgeRetryIntervalTicks) or 120
                    if attempts == 1 or attempts % 5 == 0 then
                        print("WolfBond_IntroScene HF91: Java bridge still absent attempt=" .. tostring(attempts)
                            .. " reason=" .. tostring(bridgeReason))
                    end
                end
            end
        end
    end
    if WolfBond.IntroScene.pendingOpenTicks then
        WolfBond.IntroScene.pendingOpenTicks = WolfBond.IntroScene.pendingOpenTicks - 1
        if WolfBond.IntroScene.pendingOpenTicks <= 0 then
            WolfBond.IntroScene.pendingOpenTicks = nil
            WolfBond.IntroScene.openNewSaveCreator()
        end
    end

    local handoff = WolfBond.IntroScene.pendingFollowHandoff
    if handoff then
        handoff.ticks = (tonumber(handoff.ticks) or 0) - 1
        if handoff.ticks <= 0 then
            WolfBond.IntroScene.pendingFollowHandoff = nil
            WolfBond.IntroScene.completeIntro(handoff.spouse, handoff.pairRecord)
            if handoff.confirmTicks and tonumber(handoff.confirmTicks) and tonumber(handoff.confirmTicks) > 0 then
                WolfBond.IntroScene.pendingFollowConfirm = {
                    ticks = tonumber(handoff.confirmTicks),
                    spouse = handoff.spouse,
                    pairRecord = handoff.pairRecord
                }
            end
        end
    end

    local confirm = WolfBond.IntroScene.pendingFollowConfirm
    if confirm then
        confirm.ticks = (tonumber(confirm.ticks) or 0) - 1
        if confirm.ticks <= 0 then
            WolfBond.IntroScene.pendingFollowConfirm = nil
            WolfBond.IntroScene.confirmFollowHandoff(confirm.spouse, confirm.pairRecord)
        end
    end
    WolfBond.IntroScene.releaseTickIfIdle()
end

function WolfBond.IntroScene.onNewGame(player, square)
    local store = getStore()
    store.newGameEventSeen = true
    store.newGameEventAtHours = worldAgeHours()
    store.newGameEventSource = "Events.OnNewGame"
    transmitStore()
    print("WolfBond_IntroScene: OnNewGame marker set for automatic spouse onboarding")
end

function WolfBond.IntroScene.onGameStart()
    if WolfBond.StartSetup and WolfBond.StartSetup.trySandboxSetup then
        pcall(function() WolfBond.StartSetup.trySandboxSetup("IntroScene.OnGameStart.precheck") end)
    end
    WolfBond.IntroScene.scheduleNewSaveCreator()
end

-- Register with the companion creator without taking ownership of it.
WolfCompanion = WolfCompanion or {}
if not WolfBond.IntroScene.creatorHookRegistered then
    local previousOnCompanionCreated = WolfCompanion.onCompanionCreated
    WolfCompanion.onCompanionCreated = function(member, id, source)
        if previousOnCompanionCreated then
            pcall(function() previousOnCompanionCreated(member, id, source) end)
        end
        WolfBond.IntroScene.onCompanionCreated(member, id, source)
    end

    local previousOnCompanionCreatorCancelled = WolfCompanion.onCompanionCreatorCancelled
    WolfCompanion.onCompanionCreatorCancelled = function(source)
        if previousOnCompanionCreatorCancelled then
            pcall(function() previousOnCompanionCreatorCancelled(source) end)
        end
        WolfBond.IntroScene.onCompanionCreatorCancelled(source)
    end

    WolfBond.IntroScene.creatorHookRegistered = true
end

if Events and Events.OnNewGame and not WolfBond.IntroScene.newGameRegistered then
    Events.OnNewGame.Add(WolfBond.IntroScene.onNewGame)
    WolfBond.IntroScene.newGameRegistered = true
end

if Events and Events.OnGameStart and not WolfBond.IntroScene.gameStartRegistered then
    Events.OnGameStart.Add(WolfBond.IntroScene.onGameStart)
    WolfBond.IntroScene.gameStartRegistered = true
end

