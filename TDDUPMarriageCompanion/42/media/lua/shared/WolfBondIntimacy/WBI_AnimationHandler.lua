pcall(require, "TimedActions/ISBaseTimedAction")
require "WolfBondIntimacy/WBI_Config"
local ClothingBridge = require "WolfBondIntimacy/WBI_ClothingBridge"
local FamilySafetyGate = require "WolfBondIntimacy/WBI_FamilySafetyGate"

local Handler = { EventMarkerModules = {}, ActionEvents = { Perform = {}, WaitToStart = {}, Start = {}, Stop = {}, Update = {} } }
WolfBondIntimacy.AnimationHandler = Handler
Handler.enabled = true

if not ISBaseTimedAction then
    Handler.enabled = false
    Handler.disabledReason = "ISBaseTimedAction unavailable"
    function Handler.Play(...) print("[WolfBondIntimacy] animation handler unavailable: ISBaseTimedAction missing") return nil end
    
function Handler.RegisterAnimation(data)
    if WolfBondIntimacy and WolfBondIntimacy.RegisterAnimation then return WolfBondIntimacy.RegisterAnimation(data) end
    return false
end
Handler.RegisterAction = Handler.RegisterAnimation
Handler.register = Handler.RegisterAnimation
Handler.play = Handler.Play
Handler.begin = Handler.Play
function Handler.Start(...) return Handler.Play(...) end
function Handler.Stop(...) return nil end
function Handler.Cancel(...) return nil end
function Handler.IsRunning(...) return false end
function Handler.GetState() return Handler.enabled and "ready" or "disabled" end
function Handler.GetReason() return Handler.disabledReason end
Handler.stop = Handler.Stop
Handler.cancel = Handler.Cancel
Handler.isRunning = Handler.IsRunning

return Handler
end

-- HF58 forward declaration: Handler.Play logs actor keys before the helper's
-- implementation later in this file.
local safeActorKey

local function safeCall(fn, ...)
    if type(fn) ~= "function" then
        if WolfBondIntimacy and WolfBondIntimacy.Config and WolfBondIntimacy.Config.Debug == true and fn ~= nil then
            print("[WolfBondIntimacy] skipped non-function callback: " .. tostring(fn))
        end
        return
    end
    local ok, err = pcall(fn, ...)
    if not ok then print("[WolfBondIntimacy] callback error: " .. tostring(err)) end
end

ISWolfBondAnimationAction = ISBaseTimedAction:derive("ISWolfBondAnimationAction")

function Handler.Play(worldobjects, actors, animationData, options, callbacks)
    if not actors or #actors < 1 or not animationData then return nil end
    options = options or {}

    if WolfBondIntimacy and WolfBondIntimacy.IsEnabled and not WolfBondIntimacy.IsEnabled() then
        return nil
    end
    if WolfBondIntimacy and WolfBondIntimacy.Config then
        if WolfBondIntimacy.Config.AnimationEnabled == false or WolfBondIntimacy.Config.DirectPlaybackEnabled == false then
            return nil
        end
    end
    if animationData.available == false or animationData.allowDirectPlay == false then
        if not options or options.forceAllowAnimation ~= true then return nil end
    end

    -- HF80: one readiness/consent gate at the actual queue boundary.
    -- This also covers integrations that call Handler.Play directly instead
    -- of WBI_Main.PlayById. On failure, do not undress or queue either actor.
    local okR, Readiness = pcall(require, "WolfBondRelationship/WBR_IntimacyReadiness")
    local okPolicy, Policy = pcall(require, "WolfBondPrivatePlatform/WBP_ScenePolicy")
    local explicit = okPolicy and Policy and Policy.Get and Policy.Get(animationData.id) or nil
    if explicit and (not okR or not Readiness or not Readiness.IsSexual) then
        print("[TDDUP HF81 Readiness] denied readiness_module_unavailable scene="
            .. tostring(animationData.id) .. " detail=" .. tostring(Readiness))
        return nil
    end
    if okR and Readiness and Readiness.IsSexual(animationData) then
        local function deny(eval)
            local reasons = eval and eval.reasons or {"gate_unavailable"}
            local reason = tostring(reasons[1] or "consent_denied")
            local initiator, receiver = actors[1], actors[2]
            local speaker = string.find(reason, "^initiator_") and initiator or receiver
            local line = Readiness.RefusalDialogue(eval)
            if Readiness.OnRefusal then pcall(Readiness.OnRefusal, initiator, receiver, eval) end
            if speaker and line then
                local didSay = false
                if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
                    local ok, result = pcall(WolfBond.PairedDialogue.say, speaker, line, nil,
                        { immediate=true, source="relationship.readiness", priority=95 })
                    didSay = ok and result ~= false
                end
                if not didSay and speaker.Say then pcall(function() speaker:Say(line) end) end
            end
            print("[TDDUP HF81 Readiness] denied scene=" .. tostring(animationData.id)
                .. " reason=" .. reason)
        end
        if #actors ~= 2 or actors[1] == actors[2] then
            print("[TDDUP HF81 Readiness] denied invalid_actor_pair")
            return nil
        end
        local eval = options.WBR_gate
        if not (eval and eval.consentGranted == true) then
            local okG, Gate = pcall(require, "WolfBondRelationship/WBR_Gatekeeper")
            if not okG or not Gate or not Gate.RollConsent then
                print("[TDDUP HF81 Readiness] denied gate_unavailable=" .. tostring(Gate))
                return nil
            end
            eval = Gate.RollConsent(actors[1], actors[2], animationData, options)
        end
        if not eval or eval.consentGranted ~= true then
            deny(eval)
            return nil
        end
        -- A prior consent result is not permission to ignore physical limits
        -- if an API caller reused the options table after a previous scene.
        local okS, Scanner = pcall(require, "WolfBondRelationship/WBR_ContextScanner")
        if not okS or not Scanner or not Scanner.Scan then
            print("[TDDUP HF81 Readiness] denied scanner_unavailable")
            return nil
        end
        local scan1, scan2 = Scanner.Scan(actors[1]), Scanner.Scan(actors[2])
        local reason1 = Readiness.Check(actors[1], scan1, animationData, "initiator")
        local reason2 = Readiness.Check(actors[2], scan2, animationData, "receiver")
        if reason1 or reason2 then
            deny({ reasons={reason1 or reason2} })
            return nil
        end
        local status1 = Readiness.GetStatus and Readiness.GetStatus(actors[1]) or nil
        local status2 = Readiness.GetStatus and Readiness.GetStatus(actors[2]) or nil
        print("[TDDUP HF81 Readiness] approved scene=" .. tostring(animationData.id)
            .. " firstRest=" .. tostring(status1 and status1.restHours or "?")
            .. " secondRest=" .. tostring(status2 and status2.restHours or "?")
            .. " firstFatigue=" .. tostring(scan1 and scan1.fatigue or "?")
            .. " secondFatigue=" .. tostring(scan2 and scan2.fatigue or "?")
            .. " firstStress=" .. tostring(scan1 and scan1.stress or "?")
            .. " secondStress=" .. tostring(scan2 and scan2.stress or "?"))
    end

    -- v0.1r: hard safety gate. Do not allow intimacy scene ownership while
    -- either participant is holding/wearing/carrying a BabyCare baby or baby carrier.
    if FamilySafetyGate and FamilySafetyGate.ValidateActors then
        local ok, block = FamilySafetyGate.ValidateActors(actors)
        if not ok then
            if FamilySafetyGate.ReportBlocked then FamilySafetyGate.ReportBlocked(block) end
            return nil
        end
    end
    local disableWalk = options.disableWalk
    if disableWalk == nil then disableWalk = true end

    if not disableWalk and luautils and luautils.walkAdj then
        for _, actor in ipairs(actors) do
            if actor ~= actors[1] and not luautils.walkAdj(actor, actors[1]:getSquare(), true) then return nil end
        end
    end

    local x, y, z = actors[1]:getX(), actors[1]:getY(), actors[1]:getZ()
    local facing = actors[1]:getDir()
    local actions, jobs = {}, {}
    for _, job in ipairs(animationData.actors or {}) do table.insert(jobs, job) end

    for _, actor in ipairs(actors) do
        local isFemale = actor:isFemale()
        local job = nil
        for i = #jobs, 1, -1 do
            local canUse = true
            if isFemale and jobs[i].gender == "Male" then canUse = false end
            if (not isFemale) and jobs[i].gender == "Female" then canUse = false end
            if canUse then job = table.remove(jobs, i); break end
        end
        if job and job.stages and job.stages[1] then
            local stage = job.stages[1]
            local action = ISWolfBondAnimationAction:new(actor, stage.perform, stage.duration)
            action.originalPosition = { x = actor:getX(), y = actor:getY(), z = actor:getZ() }
            action.position = { x = x, y = y, z = z }
            action.facing = #actors > 1 and facing or nil
            action.callbacks = callbacks
            action.otherActions = #actors > 1 and actions or nil
            action.animationData = animationData
            action.options = options
            action.waitingStarted = false
            -- v0.1m: aiming should always be able to cancel the scene unless
            -- a caller explicitly opts out with allowAimDuringScene=true.
            action.stopOnAim = true
            action.stopOnRun = true
            action.stopOnWalk = true
            if options.disableCancel == true then
                action.stopOnRun = false
                action.stopOnWalk = false
                action.stopOnAim = options.allowAimDuringScene == true and false or true
            end
            if options.cancelOnAim == false then action.stopOnAim = false end
            table.insert(actions, action)
        end
    end

    -- HF60: one synchronous clothing transaction owns both actors. B42.20.3
    -- cannot safely sandwich zero-time clothing timed actions around this paired
    -- action queue; doing so produced null call-frame errors.
    local shouldUndress = ClothingBridge and ClothingBridge.ShouldUndress
        and ClothingBridge.ShouldUndress(options) == true

    if #actions ~= #actors then
        print("[TDDUPIntimacyScene] scene rejected actor-job mismatch actors=" .. tostring(#actors)
            .. " actions=" .. tostring(#actions) .. " animation=" .. tostring(animationData.id or animationData.name))
        return nil
    end

    -- HF81: a per-queue, shared completion record. The optional WBP client
    -- adapter has repeatedly reported registered without delivering its
    -- Perform callback in B42.21. Keep this on the real action objects instead.
    Handler.__HF81Sequence = (Handler.__HF81Sequence or 0) + 1
    local scene = {
        id = tostring(animationData.id or animationData.name or 'unknown'),
        serial = Handler.__HF81Sequence,
        actors = actors,
        startedAt = nil,
        resolved = false,
        cancelled = false,
    }
    for i = 1, #actions do actions[i].__TDDUPHF81Scene = scene end

    if shouldUndress then
        for i = 1, #actions do
            local action = actions[i]
            local okPrep, prepared = pcall(ClothingBridge.PrepareImmediate, action.character, options, action)
            if not okPrep or prepared ~= true then
                print("[TDDUPIntimacyScene] preparation failed actor=" .. tostring(safeActorKey(action.character))
                    .. " reason=" .. tostring(okPrep and "prepare_rejected" or prepared))
                if ClothingBridge.RestoreAllActive then
                    pcall(function() ClothingBridge.RestoreAllActive({ autoRedress=true, forceImmediateRedress=true, launchRollback=true }) end)
                end
                return nil
            end
            action.__wolfBondPreQueuedUndress = true
            print("[TDDUPIntimacyScene] prepared actor=" .. tostring(safeActorKey(action.character)) .. " mode=immediate")
        end
    end

    for i = 1, #actions do
        local action = actions[i]
        if disableWalk and ISTimedActionQueue and ISTimedActionQueue.clear then
            pcall(function() ISTimedActionQueue.clear(action.character) end)
        end
        local okAdd, err = pcall(function() ISTimedActionQueue.add(action) end)
        if not okAdd then
            print("[TDDUPIntimacyScene] animation queue failed actor=" .. tostring(safeActorKey(action.character))
                .. " error=" .. tostring(err))
            if ClothingBridge and ClothingBridge.RestoreAllActive then
                pcall(function() ClothingBridge.RestoreAllActive({autoRedress=true, forceImmediateRedress=true, queueRollback=true}) end)
            end
            return nil
        end
    end
    print("[TDDUPIntimacyScene] queued actions=" .. tostring(#actions)
        .. " animation=" .. tostring(animationData and (animationData.id or animationData.name) or "unknown"))
    return actions
end

function ISWolfBondAnimationAction:isValid()
    return self.character ~= nil
end

function ISWolfBondAnimationAction:waitToStart()
    local continueWaiting = self.character and self.character.shouldBeTurning and self.character:shouldBeTurning() or false
    if self.otherActions and #self.otherActions > 1 then
        for i=1,#self.otherActions do
            local otherAction = self.otherActions[i]
            if otherAction.character ~= self.character then
                if self.character.faceThisObject then self.character:faceThisObject(otherAction.character) end
                if otherAction.waitingStarted == false or (otherAction.character.shouldBeTurning and otherAction.character:shouldBeTurning()) then continueWaiting = true end
            end
        end
    end
    if self.callbacks then safeCall(self.callbacks.WaitToStart, self) end
    for i=1,#Handler.ActionEvents.WaitToStart do safeCall(Handler.ActionEvents.WaitToStart[i], self) end
    self.waitingStarted = true
    return continueWaiting
end


local function getSceneActions(action)
    local result = {}
    if action and action.otherActions and #action.otherActions > 0 then
        for i = 1, #action.otherActions do
            if action.otherActions[i] then result[#result + 1] = action.otherActions[i] end
        end
    elseif action then
        result[1] = action
    end
    return result
end

safeActorKey = function(actor)
    if not actor then return "nil" end
    local ok, v = pcall(function()
        if actor.getOnlineID then return actor:getOnlineID() end
        return nil
    end)
    if ok and v ~= nil then return "online:" .. tostring(v) end
    ok, v = pcall(function()
        if actor.getID then return actor:getID() end
        return nil
    end)
    if ok and v ~= nil then return "id:" .. tostring(v) end
    return tostring(actor)
end

-- v0.1o: paired-scene clothing ownership guard.
-- Earlier builds let each timed action undress/redress only its own actor. In B42
-- one side of a paired timed action can start/stop earlier than the other, so the
-- inactive spouse could miss either undress or redress. Always process every
-- action.character in the paired action list; ClothingBridge itself is idempotent.
local function beginClothingForAllSceneActors(action)
    if not ClothingBridge or not ClothingBridge.BeginScene then return end
    local seen = {}
    local actions = getSceneActions(action)
    for i = 1, #actions do
        local a = actions[i]
        local actor = a and a.character
        if actor then
            local key = safeActorKey(actor)
            if not seen[key] then
                seen[key] = true
                pcall(function() ClothingBridge.BeginScene(actor, action.options or a.options, action) end)
            end
        end
    end
end

local function restoreClothingForAllSceneActors(action)
    if not ClothingBridge then return end
    local seen = {}
    local actions = getSceneActions(action)
    for i = 1, #actions do
        local a = actions[i]
        local actor = a and a.character
        if actor then
            local key = safeActorKey(actor)
            if not seen[key] then
                seen[key] = true
                if ClothingBridge.RestoreImmediate then
                    pcall(function() ClothingBridge.RestoreImmediate(actor, action.options or a.options or {}) end)
                elseif ClothingBridge.RestoreNow then
                    pcall(function() ClothingBridge.RestoreNow(actor, action.options or a.options or {}) end)
                end
            end
        end
    end
end

local function sceneClockMs()
    local ok, U = pcall(require, "WolfBondPrivatePlatform/WBP_Utils")
    if ok and U and U.nowMs then return U.nowMs() end
    if getTimestampMs then
        local yes, ms = pcall(getTimestampMs)
        if yes and ms then return tonumber(tostring(ms)) or 0 end
    end
    return os and os.time and os.time() * 1000 or 0
end

function ISWolfBondAnimationAction:start()
    local scene = self.__TDDUPHF81Scene
    if scene and scene.startedAt == nil then scene.startedAt = sceneClockMs() end
    if self.__wolfBondPreQueuedUndress ~= true then beginClothingForAllSceneActors(self) end
    print("[TDDUPIntimacyScene] start actor=" .. tostring(safeActorKey(self.character)) .. " anim=" .. tostring(self.animation))
    if self.callbacks then safeCall(self.callbacks.Start, self) end
    for i=1,#Handler.ActionEvents.Start do safeCall(Handler.ActionEvents.Start[i], self) end
    self.maxTime = self.duration
    if self.action and self.action.setTime then self.action:setTime(self.maxTime) end
    local okAnim, animErr = pcall(function() self:setActionAnim(self.animation) end)
    if not okAnim then
        print("[TDDUPIntimacyScene] animation start failed actor=" .. tostring(safeActorKey(self.character))
            .. " anim=" .. tostring(self.animation) .. " error=" .. tostring(animErr))
        restoreClothingForAllSceneActors(self)
        self:forceStop()
        return
    end
    local md = self.character:getModData()
    md.WolfBondScenePending = nil
    md.WolfBondScene = true
end

local function isCharacterAiming(character)
    if not character then return false end
    local checks = { "isAiming", "isAimingAtFloor", "isAimAtFloor", "isDoShove" }
    for i=1,#checks do
        local name = checks[i]
        if character[name] then
            local ok, value = pcall(function() return character[name](character) end)
            if ok and value == true then return true end
        end
    end
    return false
end

function ISWolfBondAnimationAction:update()
    if (not self.options or self.options.cancelOnAim ~= false) and isCharacterAiming(self.character) then
        self:forceStop()
        return
    end
    if WolfBondIntimacy.Config.LockPositionDuringScenes and self.position then
        if self.facing and self.character.setDir then self.character:setDir(self.facing) end
        if self.character.setX then self.character:setX(self.position.x) end
        if self.character.setY then self.character:setY(self.position.y) end
        if self.character.setZ then self.character:setZ(self.position.z) end
    end
    if self.callbacks then safeCall(self.callbacks.Update, self) end
    for i=1,#Handler.ActionEvents.Update do safeCall(Handler.ActionEvents.Update[i], self) end
    if self.otherActions and ISTimedActionQueue and ISTimedActionQueue.hasAction then
        for i=1,#self.otherActions do
            local otherAction = self.otherActions[i]
            if otherAction.character ~= self.character and not ISTimedActionQueue.hasAction(otherAction) then self:forceStop() end
        end
    end
end

local function restorePosition(action)
    if WolfBondIntimacy.Config.RestoreOriginalPosition and action.originalPosition then
        if action.character.setX then action.character:setX(action.originalPosition.x) end
        if action.character.setY then action.character:setY(action.originalPosition.y) end
        if action.character.setZ then action.character:setZ(action.originalPosition.z) end
    end
end


-- HF67G3M51P2: M46 covered rejected/nil radial choices.  A successful B42.21
-- context-menu scene can leave the same JoypadButtonsActive translation flag
-- false after the timed action finishes.  Defer the identical narrow recovery
-- for the LOCAL keyboard actor until scene cleanup has returned.
local function scheduleCompletedContextInputRecovery(action, phase)
    if not action or not action.character then return end
    if type(action.options) ~= "table" or action.options.WBP_contextMenu ~= true then return end

    local player = getPlayer and getPlayer() or nil
    if not player or action.character ~= player then return end

    local mode = nil
    pcall(function() mode = player:getInputMode() end)
    if tostring(mode) ~= "KEYBOARD" then return end

    local okGate, Gatekeeper = pcall(require, "WolfBondRelationship/WBR_Gatekeeper")
    if okGate and Gatekeeper and type(Gatekeeper.ScheduleContextInputRecovery) == "function" then
        Gatekeeper.ScheduleContextInputRecovery(
            { player },
            "scene_" .. tostring(phase or "complete") .. ":" .. tostring(action.animation or "unknown"),
            2
        )
    end
end

-- HF81 direct Perform bridge: outcome first, optional scene effects second.
-- Failures in a cosmetic/hygiene provider must never silently erase the
-- completed-scene refractory ledger, and cancelled scenes do not resolve.
local function resolveHF81Scene(action)
    local scene = action and action.__TDDUPHF81Scene
    if not scene then return false end
    local sceneId = tostring(scene.id)
    local okP, Policy = pcall(require, "WolfBondPrivatePlatform/WBP_ScenePolicy")
    local policy = okP and Policy and Policy.Get and Policy.Get(sceneId) or nil
    if not policy or (policy.route ~= 'vaginal' and policy.route ~= 'anal'
        and policy.route ~= 'oral' and policy.route ~= 'manual') then
        print('[TDDUP HF81 Readiness] outcome_skipped scene=' .. sceneId .. ' reason=nonsexual_or_unmapped')
        return false
    end
    local actions = getSceneActions(action)
    local lead = actions[1] or action
    local actors = scene.actors or {}
    if #actors ~= 2 then
        print('[TDDUP HF81 Readiness] outcome_failed scene=' .. sceneId .. ' reason=actor_count_' .. tostring(#actors))
        return false
    end
    local okR, Readiness = pcall(require, 'WolfBondRelationship/WBR_IntimacyReadiness')
    if not okR or not Readiness or not Readiness.OnCompleted then
        print('[TDDUP HF81 Readiness] outcome_failed scene=' .. sceneId .. ' reason=readiness_require ' .. tostring(Readiness))
        return false
    end
    local token = 'HF81:scene:' .. tostring(scene.serial) .. ':' .. tostring(lead)
    local okOutcome, outcome = pcall(Readiness.OnCompleted, actors, policy, token)
    if not okOutcome or not outcome then
        print('[TDDUP HF81 Readiness] outcome_failed scene=' .. sceneId .. ' error=' .. tostring(outcome))
        return false
    end
    -- The optional adapter may still fire. Reuse the recorded outcome; do not
    -- independently reroll, grant a second benefit, or consume more protection.
    lead.__TDDUPHF81Outcome = outcome
    print('[TDDUP HF81 Readiness] direct_completed scene=' .. sceneId
        .. ' maleClimax=' .. tostring(outcome.maleClimax)
        .. ' femaleClimax=' .. tostring(outcome.femaleClimax)
        .. ' route=' .. tostring(outcome.route))

    local okE, Effects = pcall(require, 'WolfBondPrivatePlatform/WBP_SceneEffects')
    if okE and Effects and Effects.Apply then
        local startedAt = scene.startedAt or sceneClockMs() - 3000
        local okApplied, err = pcall(Effects.Apply, action, startedAt)
        if not okApplied then
            print('[TDDUP HF81 Readiness] effects_error scene=' .. sceneId .. ' error=' .. tostring(err))
        else
            print('[TDDUP HF81 Readiness] effects_checked scene=' .. sceneId
                .. ' applied=' .. tostring(lead.__TDDUPHF81EffectsFinished == true))
        end
    else
        print('[TDDUP HF81 Readiness] effects_unavailable scene=' .. sceneId
            .. ' err=' .. tostring(Effects))
    end
    if lead.__TDDUPHF81MoodAttempted ~= true then
        -- The physiology ledger is already durable; retain MoodArc rewards if
        -- an optional bucket or hygiene path skipped the legacy effects adapter.
        local okG, G = pcall(require, 'TDDUPMoodArc/TDDUP_RelationshipGameplayBridge')
        if okG and G and G.OnIntimateSceneCompleted then
            lead.__TDDUPHF81MoodAttempted = true
            local okM, granted, reason = pcall(G.OnIntimateSceneCompleted, actors, policy, 'direct:' .. sceneId, outcome, true)
            print('[TDDUP HF81 Readiness] direct_relationship_result=' .. tostring(okM and granted == true)
                .. ' reason=' .. tostring(okM and reason or granted))
        else
            print('[TDDUP HF81 Readiness] relationship_bridge_unavailable=' .. tostring(G))
        end
    end
    return true
end

function ISWolfBondAnimationAction:perform()
    print("[TDDUPIntimacyScene] perform actor=" .. tostring(safeActorKey(self.character)) .. " anim=" .. tostring(self.animation))
    local scene = self.__TDDUPHF81Scene
    local firstCompletion = scene and scene.resolved ~= true and scene.cancelled ~= true
    if firstCompletion then scene.resolved = true end
    if self.otherActions then
        for i=1,#self.otherActions do if self.otherActions[i].character ~= self.character then self.otherActions[i]:forceComplete() end end
    end
    restorePosition(self)
    self.character:getModData().WolfBondScene = nil
    self.character:getModData().WolfBondScenePending = nil

    -- v0.1q: restore clothing before ActionEvents.Perform. Chatter restoration is
    -- one of those ActionEvents; if chatter resumes while clothing is still delayed,
    -- no-underwear triggers can inspect an empty worn-items list and error.
    restoreClothingForAllSceneActors(self)

    if firstCompletion then
        local ok, result = pcall(resolveHF81Scene, self)
        if not ok then print('[TDDUP HF81 Readiness] direct_bridge_error=' .. tostring(result)) end
    end

    if self.callbacks then safeCall(self.callbacks.Perform, self) end
    for i=1,#Handler.ActionEvents.Perform do safeCall(Handler.ActionEvents.Perform[i], self) end
    ISBaseTimedAction.perform(self)
    scheduleCompletedContextInputRecovery(self, "perform")
end

function ISWolfBondAnimationAction:stop()
    print("[TDDUPIntimacyScene] stop actor=" .. tostring(safeActorKey(self.character)) .. " anim=" .. tostring(self.animation))
    local scene = self.__TDDUPHF81Scene
    if scene and scene.resolved ~= true then scene.cancelled = true end
    if self.otherActions then
        for i=1,#self.otherActions do if self.otherActions[i].character ~= self.character then self.otherActions[i]:forceStop() end end
    end
    self.character:getModData().WolfBondScene = nil
    self.character:getModData().WolfBondScenePending = nil

    -- v0.1q: restore clothing before ActionEvents.Stop for the same chatter-safe reason.
    restoreClothingForAllSceneActors(self)

    if self.callbacks then safeCall(self.callbacks.Stop, self) end
    for i=1,#Handler.ActionEvents.Stop do safeCall(Handler.ActionEvents.Stop[i], self) end
    ISBaseTimedAction.stop(self)
    scheduleCompletedContextInputRecovery(self, "stop")
end

function ISWolfBondAnimationAction:animEvent(event, parameter)
    if not event then return end
    local C = WolfBondIntimacy and WolfBondIntimacy.Censorship
    if C and C.ShouldMuteAnimationEvent and C.ShouldMuteAnimationEvent(event) then return end
    if Handler.EventMarkerModules[event] == nil then
        local ok, module = pcall(require, "WolfBondIntimacy/AnimationEvents/" .. tostring(event))
        if ok and module then Handler.EventMarkerModules[event] = module else Handler.EventMarkerModules[event] = false end
    end
    if Handler.EventMarkerModules[event] then safeCall(Handler.EventMarkerModules[event], self, parameter) end
end

function ISWolfBondAnimationAction:new(character, animation, duration)
    local o = {
        character = character,
        animation = animation,
        overrideAnimation = true,
        blockMovementEtc = true,
        stopOnWalk = true,
        stopOnRun = true,
        stopOnAim = true,
        ignoreHandsWounds = true,
        maxTime = -1,
        duration = duration or WolfBondIntimacy.Config.DefaultDuration,
        ended = false,
    }
    setmetatable(o, self)
    self.__index = self
    return o
end


function Handler.RegisterAnimation(data)
    if WolfBondIntimacy and WolfBondIntimacy.RegisterAnimation then return WolfBondIntimacy.RegisterAnimation(data) end
    return false
end
Handler.RegisterAction = Handler.RegisterAnimation
Handler.register = Handler.RegisterAnimation
Handler.play = Handler.Play
Handler.begin = Handler.Play
function Handler.Start(...) return Handler.Play(...) end
function Handler.Stop(...) return nil end
function Handler.Cancel(...) return nil end
function Handler.IsRunning(...) return false end
function Handler.GetState() return Handler.enabled and "ready" or "disabled" end
function Handler.GetReason() return Handler.disabledReason end
Handler.stop = Handler.Stop
Handler.cancel = Handler.Cancel
Handler.isRunning = Handler.IsRunning

return Handler
