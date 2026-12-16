require "WolfBondRelationship/WBR_Config"
require "WolfBondRelationship/WBR_State"
require "WolfBondRelationship/WBR_AnimationTaxonomy"

local WBR = WolfBondRelationship
local State = WBR.State
local Scorer = require "WolfBondRelationship/WBR_Scorer"
local Scanner = require "WolfBondRelationship/WBR_ContextScanner"
local Taxonomy = require "WolfBondRelationship/WBR_AnimationTaxonomy"
local Readiness = require "WolfBondRelationship/WBR_IntimacyReadiness"

WBR.Gatekeeper = WBR.Gatekeeper or {}
local Gate = WBR.Gatekeeper

local function safe(fn, default)
    local ok, result = pcall(fn)
    if ok and result ~= nil then return result end
    return default
end

local function say(character, text)
    if not character then
        print("[WolfBondRelationship] " .. tostring(text))
        return
    end
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok, result = pcall(function()
            return WolfBond.PairedDialogue.say(character, tostring(text), nil, {
                immediate = true,
                source = "relationship.gatekeeper",
                priority = 95,
            })
        end)
        if ok and result ~= false then return end
        return
    end
    if character.Say then
        safe(function() character:Say(tostring(text)) end, nil)
    else
        print("[WolfBondRelationship] " .. tostring(text))
    end
end

local function addReason(list, reason)
    table.insert(list, tostring(reason))
end

function Gate.CheckHardDenials(actor, ctx, taxonomy, role)
    local reasons = {}
    if not actor or not ctx then
        addReason(reasons, "missing_actor")
        return reasons
    end

    if Scanner.HasHardPersonalSoilage(ctx) then addReason(reasons, role .. "_soiled") end
    if ctx.bodyGrime >= WBR.Config.Hygiene.HardDenyBodyGrime then addReason(reasons, role .. "_heavy_grime") end
    if ctx.zombieHands >= WBR.Config.Hygiene.HardDenyZombieHandDirt then addReason(reasons, role .. "_unsafe_hands") end
    if ctx.hasSepsis then addReason(reasons, role .. "_sepsis") end

    local cat = taxonomy and taxonomy.category or "Unknown"

    if cat == "ContactHeavy" then
        if ctx.oralHygiene < WBR.Config.Hygiene.ContactHardDenyOralHygieneBelow then addReason(reasons, role .. "_oral_hygiene") end
        if ctx.lastBrushHours > WBR.Config.Hygiene.ContactHardDenyLastBrushHoursAbove then addReason(reasons, role .. "_not_brushed") end
        if ctx.dirtyHands >= WBR.Config.Hygiene.ContactHardDenyHandDirt then addReason(reasons, role .. "_dirty_hands") end
        if ctx.bodyGrime >= WBR.Config.Hygiene.ContactHardDenyBodyGrime then addReason(reasons, role .. "_body_grime") end
    elseif cat == "RearRoute" then
        if ctx.anySoilage then addReason(reasons, role .. "_soilage_rear_route") end
        if ctx.bodyGrime >= WBR.Config.Hygiene.RearRouteHardDenyBodyGrime then addReason(reasons, role .. "_grime_rear_route") end
        if ctx.dirtyHands >= WBR.Config.Hygiene.RearRouteHardDenyHandDirt then addReason(reasons, role .. "_hands_rear_route") end
        if ctx.hasUTI then addReason(reasons, role .. "_active_uti") end
        if ctx.redDays and (ctx.redDays.leak == true or ctx.redDays.phase == "redPhase") then addReason(reasons, role .. "_red_days_rear_route") end
    elseif cat == "RoughInternal" then
        if ctx.redDays and ctx.redDays.leak == true then addReason(reasons, role .. "_red_days_leak") end
    end

    return reasons
end

function Gate.Evaluate(initiator, receiver, animationData, options)
    local taxonomy = Taxonomy.Get(animationData)
    local result = {
        allowed = true,
        hardDenied = false,
        taxonomy = taxonomy,
        reasons = {},
        chance = 0,
    }

    if not initiator or not receiver then
        result.allowed = false
        result.hardDenied = true
        addReason(result.reasons, "missing_pair")
        return result
    end

    if taxonomy.category == "SoloPrivate" then
        result.allowed = true
        result.chance = 100
        return result
    end

    local stage, pair = "survivor", nil
    if WBR.GetRelationshipStage then stage, pair = WBR.GetRelationshipStage(initiator, receiver) end
    result.relationshipStage = stage
    result.relationshipPair = pair
    local minimumStage = tostring(WBR.Config.MinimumIntimacyStage or "lover")
    if not (WBR.StageAtLeast and WBR.StageAtLeast(stage, minimumStage)) then
        result.allowed = false
        result.hardDenied = true
        addReason(result.reasons, "relationship_below_" .. minimumStage)
        return result
    end

    local relationshipCondition = pair and tostring(pair.relationshipCondition or "") or ""
    if relationshipCondition == "estranged" then
        result.allowed = false
        result.hardDenied = true
        addReason(result.reasons, "relationship_estranged")
        return result
    end

    local initCtx = Scanner.Scan(initiator)
    local recvCtx = Scanner.Scan(receiver)
    result.initiatorContext = initCtx
    result.receiverContext = recvCtx

    local hard1 = Gate.CheckHardDenials(initiator, initCtx, taxonomy, "initiator")
    local hard2 = Gate.CheckHardDenials(receiver, recvCtx, taxonomy, "receiver")
    for _, r in ipairs(hard1) do addReason(result.reasons, r) end
    for _, r in ipairs(hard2) do addReason(result.reasons, r) end

    -- HF79: persistent individual recovery and readiness; the partner who is
    -- exhausted/recovering owns the denial, not a generic failed consent roll.
    local ready1 = Readiness.Check(initiator, initCtx, animationData, "initiator")
    local ready2 = Readiness.Check(receiver, recvCtx, animationData, "receiver")
    if ready1 then addReason(result.reasons, ready1) end
    if ready2 then addReason(result.reasons, ready2) end
    if #result.reasons > 0 then
        result.allowed = false
        result.hardDenied = true
        return result
    end

    local consent = Scorer.ConsentChance(initiator, receiver, options or {})
    result.consent = consent
    result.chance = consent.chance or 0

    local receiverScore = consent.target
    local initiatorScore = consent.initiator
    local affinity = receiverScore and receiverScore.affinity or WBR.Config.StartingAffinity
    local receiverDesire = receiverScore and receiverScore.total or 0
    local initiatorDesire = initiatorScore and initiatorScore.total or 0
    local gap = math.max(0, initiatorDesire - receiverDesire)
    result.desireGap = gap

    if receiverDesire < taxonomy.minReceiverDesire then
        result.allowed = false
        addReason(result.reasons, "receiver_desire_below_" .. tostring(taxonomy.category))
    end

    if affinity < taxonomy.minAffinity then
        result.allowed = false
        addReason(result.reasons, "affinity_below_" .. tostring(taxonomy.category))
    end

    if gap > WBR.Config.AnimationGate.DesireGapStrong and (taxonomy.category == "RoughInternal" or taxonomy.category == "RearRoute" or taxonomy.category == "ContactHeavy") then
        result.allowed = false
        addReason(result.reasons, "desire_gap_too_high")
    elseif gap > WBR.Config.AnimationGate.DesireGapModerate then
        result.chance = math.max(0, result.chance - 20)
        addReason(result.reasons, "desire_gap_penalty")
    elseif gap > WBR.Config.AnimationGate.DesireGapNoPenalty then
        result.chance = math.max(0, result.chance - 8)
        addReason(result.reasons, "minor_desire_gap")
    end

    -- Arousal raises/lower willingness slightly; never bypasses hard denials.
    if Readiness.IsSexual(animationData) then
        result.chance = math.max(0, math.min(100,
            result.chance + Readiness.ChanceModifier(receiver)))
    end
    if result.chance < taxonomy.minChance then
        result.allowed = false
        addReason(result.reasons, "chance_below_category_minimum")
    end

    return result
end

function Gate.RollConsent(initiator, receiver, animationData, options)
    local eval = Gate.Evaluate(initiator, receiver, animationData, options)
    if not eval.allowed then
        eval.roll = nil
        eval.consentGranted = false
        return eval
    end

    local roll = ZombRand and ZombRand(100) or math.random(0, 99)
    eval.roll = roll
    eval.consentGranted = roll < eval.chance
    if not eval.consentGranted then
        addReason(eval.reasons, "consent_roll_failed")
    end
    return eval
end

local function actorsPair(actors)
    if not actors or #actors < 2 then return nil, nil end
    return actors[1], actors[2]
end

local function animationLayerUnavailable(Main)
    if WolfBondIntimacy and type(WolfBondIntimacy.GetStatus) == "function" then
        local ok, status = pcall(WolfBondIntimacy.GetStatus)
        if ok and type(status) == "table" then
            if status.apiOnly == true or status.animationEnabled == false then return true end
        end
    end
    if Main and Main.AnimationUtils and type(Main.AnimationUtils.count) == "function" then
        local ok, n = pcall(Main.AnimationUtils.count)
        if ok and tonumber(n) == 0 then return true end
    end
    return false
end


local function playApprovedWithPresentation(Main, actors, data, options, callbacks)
    -- HF75: a Mod Options switch made during gameplay can disagree with the
    -- flags applied at startup. Reconcile before dispatching to either route.
    if TDDUPFamilyControls and TDDUPFamilyControls.SyncPresentationForPlayback then
        local okSync, err = pcall(TDDUPFamilyControls.SyncPresentationForPlayback, "WBR_approved_scene")
        if not okSync then print("[TDDUP HF75 PresentationSync] failed " .. tostring(err)) end
    end
    local presentation = "onscreen"
    if TDDUPFamilyControls and TDDUPFamilyControls.GetPresentationMode then
        local okMode, mode = pcall(TDDUPFamilyControls.GetPresentationMode)
        if okMode and tostring(mode) == "implied" then presentation = "implied" end
    end
    print("[TDDUPIntimacyPresentation] resolved mode=" .. tostring(presentation)
        .. " scene=" .. tostring(data and data.id or "unknown")
        .. " sandbox=" .. tostring(TDDUPFamilyControls and TDDUPFamilyControls.GetSandboxPresentationMode and TDDUPFamilyControls.GetSandboxPresentationMode() or "unknown")
        .. " savedOverride=" .. tostring(TDDUPFamilyControls and TDDUPFamilyControls.GetPresentationOverride and TDDUPFamilyControls.GetPresentationOverride() or "unknown")
        .. " liveOverride=" .. tostring(TDDUPFamilyControls and TDDUPFamilyControls.GetLivePresentationOverride and TDDUPFamilyControls.GetLivePresentationOverride() or "nil"))
    if not (Main.HasAdultAssets and Main.HasAdultAssets()) or data.impliedOnly == true then
        presentation = "implied"
    end
    if presentation == "implied" then
        -- Shared gate has already rolled consent. The core performs an additional
        -- actor/baby check before starting the timed implied privacy card.
        if Main.PlayImpliedApproved then
            return Main.PlayImpliedApproved(actors, data, options, callbacks)
        end
        return nil, "implied_presentation_unavailable"
    end
    return Main.AnimationHandler.Play(nil, actors, data, options, callbacks)
end

-- HF67G3M46 / B42.21:
-- A rejected or otherwise nil-returning intimacy choice launched from the
-- spouse radial can leave IsoPlayer JoypadButtonsActive=false even while the
-- active input mode remains KEYBOARD. Raw E still reaches Lua, but B42 no
-- longer translates it into Interact. The proven recovery is to restore this
-- flag after the radial callback has fully returned.
--
-- Keep this narrowly scoped to WBP context-menu intimacy calls that returned
-- nil/false. No global input watchdog and no direct context-action injection.
Gate.inputRecoveryQueue = Gate.inputRecoveryQueue or {}
Gate.inputRecoveryTickHooked = Gate.inputRecoveryTickHooked == true

local function isLocalKeyboardActor(actors)
    local player = getPlayer and safe(function() return getPlayer() end, nil) or nil
    if not player or not actors then return nil end

    local found = false
    for i = 1, #actors do
        if actors[i] == player then
            found = true
            break
        end
    end
    if not found then return nil end

    local mode = safe(function() return player:getInputMode() end, nil)
    if tostring(mode) ~= "KEYBOARD" then return nil end
    return player
end

local function removeInputRecoveryTickIfIdle()
    if #Gate.inputRecoveryQueue == 0
        and Gate.inputRecoveryTickHooked
        and Events
        and Events.OnTick
        and Gate.inputRecoveryTick then
        Events.OnTick.Remove(Gate.inputRecoveryTick)
        Gate.inputRecoveryTickHooked = false
    end
end

Gate.inputRecoveryTick = Gate.inputRecoveryTick or function()
    for i = #Gate.inputRecoveryQueue, 1, -1 do
        local job = Gate.inputRecoveryQueue[i]
        job.ticks = (job.ticks or 1) - 1

        if job.ticks <= 0 then
            local player = isLocalKeyboardActor(job.actors)
            if player then
                local active = safe(function() return player:isJoypadButtonsActive() end, nil)
                if active == false then
                    local ok = pcall(function()
                        player:setJoypadButtonsActive(true)
                    end)
                    if ok then
                        WBR.DebugPrint("HF67G3M46 restored Interact translation after "
                            .. tostring(job.reason or "intimacy_context_nil"))
                    end
                end
            end
            table.remove(Gate.inputRecoveryQueue, i)
        end
    end

    removeInputRecoveryTickIfIdle()
end

function Gate.ScheduleContextInputRecovery(actors, reason, delayTicks)
    if not isLocalKeyboardActor(actors) then return false, "not_local_keyboard_actor" end

    Gate.inputRecoveryQueue[#Gate.inputRecoveryQueue + 1] = {
        actors = actors,
        ticks = math.max(1, tonumber(delayTicks) or 2),
        reason = reason,
    }

    if not Gate.inputRecoveryTickHooked and Events and Events.OnTick then
        Events.OnTick.Add(Gate.inputRecoveryTick)
        Gate.inputRecoveryTickHooked = true
    end
    return true
end

local function scheduleInputRecoveryIfNeeded(actors, options, result, reason)
    if result ~= nil and result ~= false then return end
    if type(options) ~= "table" or options.WBP_contextMenu ~= true then return end
    Gate.ScheduleContextInputRecovery(actors, reason, 2)
end

function Gate.InstallPlaybackHooks()
    if Gate.playbackHooked then return true end
    local ok, Main = pcall(require, "WolfBondIntimacy/WBI_Main")
    if not ok or not Main or not Main.PlayById or not Main.AnimationUtils or not Main.AnimationHandler then
        print("[WolfBondRelationship] WolfBondIntimacy client not ready; gatekeeper playback hooks skipped.")
        return false
    end

    Gate.originalPlayById = Main.PlayById
    Gate.originalPlayRandom = Main.PlayRandom

    function Main.PlayById(actors, animationId, options, callbacks)
        options = options or {}
        if (options.WBR_skipGate == true and options.WBR_devBypassGate == true and options.WBP_contextMenu ~= true) or not actors or #actors < 2 then
            return Gate.originalPlayById(actors, animationId, options, callbacks)
        end

        local data = Main.AnimationUtils.getById(animationId)
        if not data then return Gate.originalPlayById(actors, animationId, options, callbacks) end

        local initiator, receiver = actorsPair(actors)
        local eval = Gate.RollConsent(initiator, receiver, data, options)
        options.WBR_gate = eval

        if not eval.consentGranted then
            if Readiness.IsSexual(data) then
                local line, reason = Readiness.RefusalDialogue(eval)
                local speaker = tostring(reason or ""):find("^initiator_") and initiator or receiver
                Readiness.OnRefusal(initiator, receiver, eval)
                say(speaker, line)
            else
                State.MarkConsentRefused(receiver, initiator, true)
                say(receiver, "Not now.")
            end
            WBR.DebugPrint("Gate denied " .. tostring(animationId) .. ": " .. table.concat(eval.reasons, ","))
            scheduleInputRecoveryIfNeeded(actors, options, nil, "PlayById:" .. tostring(animationId))
            return nil
        end

        local r1, r2, r3, r4 = playApprovedWithPresentation(Main, actors, data, options, callbacks)
        scheduleInputRecoveryIfNeeded(actors, options, r1, "PlayById:" .. tostring(animationId))
        return r1, r2, r3, r4
    end

    function Main.PlayRandom(actors, tags, options, callbacks)
        options = options or {}
        if TDDUPFamilyControls and TDDUPFamilyControls.SyncPresentationForPlayback then
            local okSync, err = pcall(TDDUPFamilyControls.SyncPresentationForPlayback, "WBR_PlayRandom")
            if not okSync then print("[TDDUP HF75 PresentationSync] failed " .. tostring(err)) end
        end
        if (options.WBR_skipGate == true and options.WBR_devBypassGate == true and options.WBP_contextMenu ~= true) or not actors or #actors < 2 then
            return Gate.originalPlayRandom(actors, tags, options, callbacks)
        end

        if animationLayerUnavailable(Main) then
            WBR.DebugPrint("PlayRandom skipped: animation layer has no active candidates.")
            return nil
        end

        local males, females = 0, 0
        for i = 1, #actors do
            if actors[i]:isFemale() then females = females + 1 else males = males + 1 end
        end

        local attempts = 8
        local sawCandidate = false
        local lastEvaluation = nil
        for _ = 1, attempts do
            local data = Main.AnimationUtils.getRandomAnimation(#actors, males, females, tags or {}, {"Fear","Coercive","Zombie","Bandit"}, true)
            if not data then break end
            sawCandidate = true
            local initiator, receiver = actorsPair(actors)
            local eval = Gate.RollConsent(initiator, receiver, data, options)
            lastEvaluation = eval
            -- A physiological denial cannot be rerolled by selecting another
            -- animation; this is one invitation, not eight attempts at consent.
            if eval.hardDenied and eval.reasons and (
                tostring(eval.reasons[1] or ""):find("_recovery") or
                tostring(eval.reasons[1] or ""):find("_rest_needed") or
                tostring(eval.reasons[1] or ""):find("_too_") or
                tostring(eval.reasons[1] or ""):find("_needs_")) then
                break
            end
            if eval.consentGranted then
                options.WBR_gate = eval
                local r1, r2, r3, r4 = playApprovedWithPresentation(Main, actors, data, options, callbacks)
                scheduleInputRecoveryIfNeeded(actors, options, r1, "PlayRandom")
                return r1, r2, r3, r4
            end
        end

        if not sawCandidate then
            WBR.DebugPrint("PlayRandom skipped: random selector returned no available animation data.")
            return nil
        end

        local initiator, receiver = actorsPair(actors)
        local line, reason = Readiness.RefusalDialogue(lastEvaluation)
        local speaker = tostring(reason or ""):find("^initiator_") and initiator or receiver
        if receiver and initiator then Readiness.OnRefusal(initiator, receiver, lastEvaluation) end
        say(speaker or initiator, line)
        scheduleInputRecoveryIfNeeded(actors, options, nil, "PlayRandom")
        return nil
    end

    Gate.playbackHooked = true
    print("[WolfBondRelationship] HF67G3M46 gatekeeper playback hooks installed loverPlus=true presentation=onscreen_or_implied rejectedContextInputRecovery=true successfulSceneCompletionRecovery=true")
    return true
end

local function installGatekeeper()
    local ok = pcall(Gate.InstallPlaybackHooks)
    return ok
end
pcall(installGatekeeper)
if Events and Events.OnGameBoot then Events.OnGameBoot.Add(installGatekeeper) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(installGatekeeper) end

return Gate
