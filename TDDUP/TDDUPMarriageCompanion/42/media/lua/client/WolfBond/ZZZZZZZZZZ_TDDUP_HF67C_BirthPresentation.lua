-- WolfForge HF67G3L.5
-- Childbirth sequence owner.
--
-- Sequence:
--   presentation begins
--   -> pain cries / zombie-attracting world sound during labor
--   -> animation completes and releases timed-action ownership
--   -> ONLY THEN run the real birth finalizer / create baby item
--   -> BabyCare naming + pet-name UI becomes eligible afterward
--
-- Pregnancy/birth mechanics remain owned by existing lifecycle actuators.
-- No sit/furniture state, pathing, teleport, model mutation or new combat owner.

local VERSION = "0.3-hf67g3l5-deferred-finalizer-pain-audio"
local ACTION_ANIM = "WolfBondPrivatePlatform.Birth"
local ACTION_TIME = 1200
local installedWBF = false
local installedBirthActuator = false

local ACTIVE_ACTIONS = setmetatable({}, { __mode = "k" })
local PENDING_FINALIZERS = setmetatable({}, { __mode = "k" })
local BIRTH_TICK = 0

local rawTonumber = tonumber
local function numberValue(value, fallback)
    if value == nil then return fallback end
    if type(value) == "number" then return value end
    local ok, result = pcall(function() return value + 0 end)
    if ok and result ~= nil then return result end
    ok, result = pcall(function() return rawTonumber(tostring(value)) end)
    if ok and result ~= nil then return result end
    return fallback
end

local function log(msg)
    print("[TDDUP HF67D BirthPresentation] " .. tostring(msg))
end

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback, b, c end
        return a, b, c
    end
    log("safe failed label=" .. tostring(label) .. " err=" .. tostring(a))
    return fallback
end

local function nowHours()
    if getGameTime then
        local gt = safe("getGameTime", function() return getGameTime() end, nil)
        if gt and gt.getWorldAgeHours then
            return numberValue(safe("getWorldAgeHours", function() return gt:getWorldAgeHours() end, 0), 0) or 0
        end
    end
    return 0
end

local function isFemale(actor)
    if not actor then return false end
    if actor.isFemale then
        local ok, v = pcall(function() return actor:isFemale() end)
        if ok and v ~= nil then return v == true end
    end
    if actor.getDescriptor then
        local d = safe("getDescriptor", function() return actor:getDescriptor() end, nil)
        if d and d.isFemale then
            local ok, v = pcall(function() return d:isFemale() end)
            if ok and v ~= nil then return v == true end
        end
    end
    return false
end

local function actorKey(actor)
    if not actor then return "nil" end
    if actor.getDescriptor then
        local d = safe("getDescriptor", function() return actor:getDescriptor() end, nil)
        if d then
            local first = d.getForename and safe("getForename", function() return d:getForename() end, "") or ""
            local last = d.getSurname and safe("getSurname", function() return d:getSurname() end, "") or ""
            local n = (tostring(first or "") .. " " .. tostring(last or "")):gsub("^%s+",""):gsub("%s+$","")
            if n ~= "" then return n end
        end
    end
    return tostring(actor)
end

local function actorMD(actor)
    if not actor or not actor.getModData then return nil end
    return safe("actor:getModData", function() return actor:getModData() end, nil)
end

local function markPresentation(actor, active, reason)
    local md = actorMD(actor)
    if not md then return end
    md.WolfBondHF67DBirthPresentationActive = active == true
    md.WolfBondHF67DBirthPresentationReason = tostring(reason or "birth")
    md.WolfBondHF67DBirthPresentationVersion = VERSION
    if active == true then
        md.WolfBondHF67DBirthPresentationStartedHour = nowHours()
        md.WolfBondHF67DBirthPresentationComplete = false
        md.WolfBondHF67DBirthPresentationInterrupted = false
    else
        md.WolfBondHF67DBirthPresentationEndedHour = nowHours()
    end
end

local function markFinalizerPending(actor, pending, source)
    local md = actorMD(actor)
    if not md then return end
    md.WolfBondHF67DBirthFinalizerPending = pending == true
    md.WolfBondHF67DBirthFinalizerSource = tostring(source or "birth")
end

local function canQueue(actor, reason, force)
    if not actor or not isFemale(actor) then return false, "carrier_not_confirmed_female" end
    local md = actorMD(actor)
    if not md then return false, "no_moddata" end

    if ACTIVE_ACTIONS[actor] then
        return false, "presentation_already_active"
    end

    local now = nowHours()
    local last = numberValue(md.WolfBondHF67DBirthPresentationHour, -999999) or -999999
    if force ~= true and now - last < 0.20 then
        return false, "already_queued_this_birth_window"
    end

    md.WolfBondHF67DBirthPresentationHour = now
    md.WolfBondHF67DBirthPresentationReason = tostring(reason or "unknown")
    return true
end

local function deliveryQuestStatus(actor)
    local Q = WolfBond and WolfBond.BirthBagQuest or nil
    if Q and type(Q.GetStatus) == "function" then
        return safe("BirthBagQuest.GetStatus", function() return Q.GetStatus(actor, true) end, nil)
    end
    return nil
end

local function markSceneItem(item, sceneId, label)
    if not item or not item.getModData then return end
    local md = safe("scene item moddata", function() return item:getModData() end, nil)
    if md then
        md.WolfBondDeliverySceneDecor = true
        md.WolfBondDeliverySceneId = tostring(sceneId)
        md.WolfBondDeliverySceneLabel = tostring(label or "")
        md.WolfBondDeliverySceneTemporary = true
    end
end

local PROP_LAYOUT = {
    { type="Base.Sheet",        x=0.18, y=0.16, label="clean sheet" },
    { type="Base.RippedSheets", x=0.76, y=0.18, label="clean rags" },
    { type="Base.RippedSheets", x=0.82, y=0.30, label="clean rags" },
    { type="Base.BucketWaterDebug", x=0.74, y=0.74, label="water bucket", fallback="Base.Bucket" },
}

local PREPARED_LAYOUT = {
    { type="Base.WolfBondBirthKit",         x=0.14, y=0.78, label="birth kit" },
    { type="Base.WolfBondReceivingBlanket", x=0.30, y=0.80, label="receiving blanket" },
}

local function addSceneProp(square, spec, sceneId, out)
    if not square or not square.AddWorldInventoryItem then return false end
    local item = safe("AddWorldInventoryItem:" .. tostring(spec.type), function()
        return square:AddWorldInventoryItem(spec.type, spec.x or 0.5, spec.y or 0.5, 0.0, true)
    end, nil)
    if not item then
        item = safe("AddWorldInventoryItem simple:" .. tostring(spec.type), function()
            return square:AddWorldInventoryItem(spec.type, spec.x or 0.5, spec.y or 0.5, 0.0)
        end, nil)
    end
    if not item and spec.fallback then
        item = safe("AddWorldInventoryItem fallback:" .. tostring(spec.fallback), function()
            return square:AddWorldInventoryItem(spec.fallback, spec.x or 0.5, spec.y or 0.5, 0.0)
        end, nil)
    end
    if not item then return false end
    markSceneItem(item, sceneId, spec.label)
    out[#out+1] = item
    return true
end

local function stageDeliveryScene(actor, reason)
    if not actor or not actor.getSquare then return nil, "no_actor_square" end
    local square = safe("actor:getSquare", function() return actor:getSquare() end, nil)
    if not square then return nil, "no_actor_square" end

    local sceneId = "birth:" .. actorKey(actor) .. ":" .. tostring(math.floor(nowHours() * 1000))
    local scene = { id=sceneId, actor=actor, square=square, items={}, reason=tostring(reason or "birth") }
    local added = 0

    for _, spec in ipairs(PROP_LAYOUT) do
        if addSceneProp(square, spec, sceneId, scene.items) then added = added + 1 end
    end

    local status = deliveryQuestStatus(actor)
    scene.questStatus = status
    if status and status.deliveryReady == true then
        for _, spec in ipairs(PREPARED_LAYOUT) do
            if addSceneProp(square, spec, sceneId, scene.items) then added = added + 1 end
        end
    end

    log("delivery scene staged actor=" .. actorKey(actor)
        .. " props=" .. tostring(added)
        .. " birthBagDeliveryReady=" .. tostring(status and status.deliveryReady == true)
        .. " reason=" .. tostring(reason))
    return scene, "staged"
end

local function removeSceneItem(item)
    if not item then return false end
    local md = item.getModData and safe("cleanup item moddata", function() return item:getModData() end, nil) or nil
    if md and md.WolfBondDeliverySceneTemporary ~= true then return false end

    local world = item.getWorldItem and safe("item:getWorldItem", function() return item:getWorldItem() end, nil) or nil
    if world then
        local sq = world.getSquare and safe("world:getSquare", function() return world:getSquare() end, nil) or nil
        if sq then
            local removed = false
            if sq.transmitRemoveItemFromSquare then
                removed = safe("transmitRemoveItemFromSquare", function()
                    sq:transmitRemoveItemFromSquare(world)
                    return true
                end, false) == true
            end
            if not removed and sq.removeWorldObject then
                removed = safe("removeWorldObject", function()
                    sq:removeWorldObject(world)
                    return true
                end, false) == true
            end
            if removed then return true end
        end
    end

    local container = item.getContainer and safe("item:getContainer", function() return item:getContainer() end, nil) or nil
    if container and container.Remove then
        return safe("container:Remove temp delivery prop", function()
            container:Remove(item)
            return true
        end, false) == true
    end
    return false
end

local function cleanupDeliveryScene(scene, why)
    if not scene then return end
    local removed = 0
    for _, item in ipairs(scene.items or {}) do
        if removeSceneItem(item) then removed = removed + 1 end
    end
    log("delivery scene cleaned actor=" .. actorKey(scene.actor)
        .. " removed=" .. tostring(removed)
        .. "/" .. tostring(#(scene.items or {}))
        .. " reason=" .. tostring(why or "complete"))
end

-- Declared by PZ 42.20. Audio voice and AI world noise are separate:
-- addSound() is the zombie-hearing stimulus.
local LABOR_CRIES = {
    { delta=0.12, sound="VoiceFemalePainFromFallHigh", radius=18 },
    { delta=0.29, sound="VoiceFemalePainFromHitBlunt", radius=22 },
    { delta=0.47, sound="VoiceFemalePainMoodle", radius=24 },
    { delta=0.66, sound="VoiceFemalePainFromLacerate", radius=27 },
    { delta=0.84, sound="VoiceFemalePainFromFallHigh", radius=30 },
}

local function emitLaborCry(actor, spec, index)
    if not actor or not spec then return false end

    local played = false
    if actor.playSound then
        played = safe("actor:playSound:" .. tostring(spec.sound), function()
            actor:playSound(spec.sound)
            return true
        end, false) == true
    end

    if not played and actor.getEmitter then
        local emitter = safe("getEmitter", function() return actor:getEmitter() end, nil)
        if emitter and emitter.playSound then
            played = safe("emitter:playSound:" .. tostring(spec.sound), function()
                emitter:playSound(spec.sound)
                return true
            end, false) == true
        end
    end

    local x = numberValue(actor.getX and safe("getX", function() return actor:getX() end, 0) or 0, 0)
    local y = numberValue(actor.getY and safe("getY", function() return actor:getY() end, 0) or 0, 0)
    local z = numberValue(actor.getZ and safe("getZ", function() return actor:getZ() end, 0) or 0, 0)
    local radius = math.max(8, math.floor(numberValue(spec.radius, 20) or 20))

    local worldStimulus = safe("addSound labor cry", function()
        if addSound then
            addSound(actor, x, y, z, radius, radius)
            return true
        end
        return false
    end, false) == true

    local md = actorMD(actor)
    if md then
        md.WolfBondHF67DBirthLastCryIndex = index
        md.WolfBondHF67DBirthLastCrySound = tostring(spec.sound)
        md.WolfBondHF67DBirthLastCryRadius = radius
        md.WolfBondHF67DBirthLastCryHour = nowHours()
    end

    log("labor pain cry actor=" .. actorKey(actor)
        .. " index=" .. tostring(index)
        .. " sound=" .. tostring(spec.sound)
        .. " audible=" .. tostring(played)
        .. " zombieStimulus=" .. tostring(worldStimulus)
        .. " radius=" .. tostring(radius))
    return played or worldStimulus
end

local function getActionDelta(action)
    if action and action.getJobDelta then
        local value = safe("getJobDelta", function() return action:getJobDelta() end, nil)
        value = numberValue(value, nil)
        if value ~= nil then return math.max(0, math.min(1, value)) end
    end
    local cur = numberValue(action and action.currentTime, 0) or 0
    local max = math.max(1, numberValue(action and action.maxTime, ACTION_TIME) or ACTION_TIME)
    return math.max(0, math.min(1, cur / max))
end

local function startPostpartumAfterDeferredBirth(actor, partner, source)
    local G = WolfBond and WolfBond.HF67GFamilyRecovery or nil
    if G and type(G.StartPostpartumAfterBirthPresentation) == "function" then
        safe("StartPostpartumAfterBirthPresentation", function()
            return G.StartPostpartumAfterBirthPresentation(
                actor, partner, source or "hf67g3l5_birth_presentation")
        end, false)
    end
end

local function runDeferredFinalizer(request)
    if not request or type(request.finalizer) ~= "function" then
        return false, "no_finalizer"
    end

    local actor = request.actor
    local okCall, okBirth, result, a, b = pcall(
        request.finalizer,
        actor, request.partner, request.source, request.opts)

    if not okCall then
        markFinalizerPending(actor, false, request.source)
        local md = actorMD(actor)
        if md then md.WolfBondHF67DBirthFinalizerError = tostring(okBirth) end
        log("deferred finalizer errored actor=" .. actorKey(actor)
            .. " error=" .. tostring(okBirth))
        return false, tostring(okBirth)
    end

    if okBirth == true then
        markFinalizerPending(actor, false, request.source)
        local md = actorMD(actor)
        if md then
            md.WolfBondHF67DBirthFinalizerCompleted = true
            md.WolfBondHF67DBirthFinalizerCompletedHour = nowHours()
            md.WolfBondHF67DBirthFinalizerResult = tostring(result)
        end
        startPostpartumAfterDeferredBirth(actor, request.partner, request.source)
        log("deferred finalizer completed actor=" .. actorKey(actor)
            .. " result=" .. tostring(result)
            .. " babyItemAfterAnimation=true")
        return true, result, a, b
    end

    markFinalizerPending(actor, false, request.source)
    local md = actorMD(actor)
    if md then md.WolfBondHF67DBirthFinalizerError = tostring(result) end
    log("deferred finalizer returned false actor=" .. actorKey(actor)
        .. " result=" .. tostring(result))
    return false, result, a, b
end

local BirthAction = nil
local queueBirthPresentation

local function ensureActionClass()
    if BirthAction then return true end
    if not ISBaseTimedAction then pcall(require, "TimedActions/ISBaseTimedAction") end
    if not ISBaseTimedAction or not ISTimedActionQueue then return false end

    ISWolfBondHF67DBirthPresentationAction = ISBaseTimedAction:derive("ISWolfBondHF67DBirthPresentationAction")
    BirthAction = ISWolfBondHF67DBirthPresentationAction

    function BirthAction:isValid()
        return self.character ~= nil and isFemale(self.character)
    end

    function BirthAction:start()
        ACTIVE_ACTIONS[self.character] = self
        markPresentation(self.character, true, self.reason)
        if self.finalizerRequest then
            markFinalizerPending(self.character, true, self.finalizerRequest.source)
        end

        self.scene = stageDeliveryScene(self.character, self.reason)
        self.nextCryIndex = 1

        local ok, err = pcall(function()
            self:setActionAnim(ACTION_ANIM)
        end)
        if not ok then
            log("animation start failed actor=" .. actorKey(self.character) .. " error=" .. tostring(err))
        else
            log("animation started actor=" .. actorKey(self.character)
                .. " actionTime=" .. tostring(self.maxTime)
                .. " deferredBaby=" .. tostring(self.finalizerRequest ~= nil)
                .. " painAudio=true zombieAttraction=true")
        end
    end

    function BirthAction:update()
        local delta = getActionDelta(self)
        while self.nextCryIndex
            and self.nextCryIndex <= #LABOR_CRIES
            and delta >= LABOR_CRIES[self.nextCryIndex].delta do
            emitLaborCry(
                self.character,
                LABOR_CRIES[self.nextCryIndex],
                self.nextCryIndex)
            self.nextCryIndex = self.nextCryIndex + 1
        end
    end

    function BirthAction:stop()
        cleanupDeliveryScene(self.scene, "action_stopped")
        self.scene = nil

        local actor = self.character
        ACTIVE_ACTIONS[actor] = nil
        markPresentation(actor, false, self.reason)

        local md = actorMD(actor)
        if md then
            md.WolfBondHF67DBirthPresentationInterrupted = true
            md.WolfBondHF67DBirthPresentationComplete = false
        end

        -- Do not place a baby from an interrupted visual scene.
        if self.finalizerRequest then
            PENDING_FINALIZERS[actor] = self.finalizerRequest
            markFinalizerPending(actor, true, self.finalizerRequest.source)
            self.finalizerRequest.retryAfterTick = BIRTH_TICK + 45
            log("birth animation interrupted; finalizer held for presentation retry actor="
                .. actorKey(actor))
        end

        ISBaseTimedAction.stop(self)
    end

    function BirthAction:perform()
        cleanupDeliveryScene(self.scene, "action_completed")
        self.scene = nil

        local actor = self.character
        local request = self.finalizerRequest
        ACTIVE_ACTIONS[actor] = nil

        local md = actorMD(actor)
        markPresentation(actor, false, self.reason)
        if md then
            md.WolfBondHF67DBirthPresentationComplete = true
            md.WolfBondHF67DBirthPresentationInterrupted = false
            md.WolfBondHF67DBirthPresentationCompleteHour = nowHours()
        end

        log("animation completed actor=" .. actorKey(actor)
            .. " releasingActionBeforeBaby=true")

        -- Release animation/timed-action ownership FIRST.
        ISBaseTimedAction.perform(self)

        -- Physical baby item, newborn event, naming eligibility and postpartum
        -- all happen after action release.
        if request then
            PENDING_FINALIZERS[actor] = nil
            runDeferredFinalizer(request)
        end
    end

    function BirthAction:new(character, reason, finalizerRequest)
        local o = ISBaseTimedAction.new(self, character)
        o.character = character
        o.reason = tostring(reason or "birth")
        o.finalizerRequest = finalizerRequest
        o.nextCryIndex = 1
        o.maxTime = ACTION_TIME
        o.stopOnWalk = false
        o.stopOnRun = false
        o.stopOnAim = false
        o.caloriesModifier = 4
        return o
    end

    return true
end

queueBirthPresentation = function(actor, reason, finalizerRequest, force)
    if ACTIVE_ACTIONS[actor] then
        local action = ACTIVE_ACTIONS[actor]
        if finalizerRequest and not action.finalizerRequest then
            action.finalizerRequest = finalizerRequest
            PENDING_FINALIZERS[actor] = finalizerRequest
            markFinalizerPending(actor, true, finalizerRequest.source)
            log("attached birth finalizer to active presentation actor="
                .. actorKey(actor))
        end
        return true, "presentation_already_active"
    end

    local ok, why = canQueue(actor, reason, force)
    if not ok then return false, why end
    if not ensureActionClass() then return false, "timed_action_api_unavailable" end

    local action = BirthAction:new(actor, reason, finalizerRequest)
    if finalizerRequest then
        PENDING_FINALIZERS[actor] = finalizerRequest
        markFinalizerPending(actor, true, finalizerRequest.source)
    end

    local okAdd, err = pcall(function() ISTimedActionQueue.add(action) end)
    if not okAdd then
        PENDING_FINALIZERS[actor] = nil
        markFinalizerPending(actor, false, reason)
        log("queue failed actor=" .. actorKey(actor)
            .. " reason=" .. tostring(reason)
            .. " error=" .. tostring(err))
        return false, tostring(err)
    end

    log("queued actor=" .. actorKey(actor)
        .. " reason=" .. tostring(reason)
        .. " finalizerDeferred=" .. tostring(finalizerRequest ~= nil))
    return true, "queued"
end

local function install()
    local WBF = rawget(_G, "WolfBondPregnancyFeatureBridge")
    if type(WBF) == "table"
        and type(WBF.advanceLaborStage) == "function"
        and WBF.__hf67dBirthPresentationWrapped ~= true then

        local old = WBF.advanceLaborStage
        WBF.advanceLaborStage = function(player, reason)
            local a,b,c = old(player, reason)
            local actor = player or (getPlayer and getPlayer() or nil)
            if actor and actor.getModData then
                local md = actor:getModData()
                local st = md and md.WolfBondPregnancyFeatureBridge
                if type(st) == "table"
                    and st.laborPending == true
                    and (numberValue(st.laborStage, 0) or 0) == 3 then
                    queueBirthPresentation(
                        actor,
                        "labor_stage_3:" .. tostring(reason or "advance"),
                        nil,
                        false)
                end
            end
            return a,b,c
        end
        WBF.__hf67dBirthPresentationWrapped = true
        installedWBF = true
        log("wrapped PregnancyFeatureBridge.advanceLaborStage")
    end

    local WB = rawget(_G, "WolfBond")
    local B = WB and WB.FamilyBirthActuator or nil
    if type(B) == "table"
        and type(B.PerformBirth) == "function"
        and B.__hf67dBirthPresentationWrapped ~= true then

        local old = B.PerformBirth
        B.PerformBirth = function(actor, partner, source, opts)
            if not actor then return old(actor, partner, source, opts) end

            local md = actorMD(actor) or {}
            local completeHour = numberValue(
                md.WolfBondHF67DBirthPresentationCompleteHour, -999999) or -999999

            -- Labor-stage presentation may finish before the mechanics request.
            if md.WolfBondHF67DBirthPresentationComplete == true
                and (nowHours() - completeHour) < 0.50
                and ACTIVE_ACTIONS[actor] == nil then
                log("birth finalizer proceeding after already-completed presentation actor="
                    .. actorKey(actor))
                return old(actor, partner, source, opts)
            end

            if PENDING_FINALIZERS[actor] then
                return true, "birth_presentation_pending"
            end

            local request = {
                actor = actor,
                partner = partner,
                source = source,
                opts = opts,
                finalizer = old,
            }

            PENDING_FINALIZERS[actor] = request
            markFinalizerPending(actor, true, source)

            local queued, why = queueBirthPresentation(
                actor,
                "birth_actuator:" .. tostring(source or "unknown"),
                request,
                false)

            if queued then
                return true, (why == "presentation_already_active")
                    and "birth_presentation_pending"
                    or "birth_presentation_queued"
            end

            PENDING_FINALIZERS[actor] = nil
            markFinalizerPending(actor, false, source)
            log("presentation unavailable; falling back to immediate finalizer actor="
                .. actorKey(actor) .. " reason=" .. tostring(why))
            return old(actor, partner, source, opts)
        end

        B.__hf67dBirthPresentationWrapped = true
        installedBirthActuator = true
        log("wrapped FamilyBirthActuator.PerformBirth deferredFinalizer=true")
    end
end

local function retryInterruptedPresentation()
    BIRTH_TICK = BIRTH_TICK + 1
    if (BIRTH_TICK % 15) ~= 0 then return end

    for actor, request in pairs(PENDING_FINALIZERS) do
        if actor and request
            and ACTIVE_ACTIONS[actor] == nil
            and numberValue(request.retryAfterTick, 0) <= BIRTH_TICK then

            local md = actorMD(actor)
            if md and md.WolfBondHF67DBirthPresentationInterrupted == true then
                local ok, why = queueBirthPresentation(
                    actor,
                    "retry_interrupted_birth_presentation",
                    request,
                    true)
                if ok then
                    md.WolfBondHF67DBirthPresentationInterrupted = false
                    log("requeued interrupted birth presentation actor="
                        .. actorKey(actor))
                else
                    request.retryAfterTick = BIRTH_TICK + 90
                    log("retry presentation failed actor=" .. actorKey(actor)
                        .. " reason=" .. tostring(why))
                end
            end
        end
    end
end

install()
if Events and Events.OnGameStart then Events.OnGameStart.Add(install) end
if Events and Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function() install() end) end
if Events and Events.OnTick then Events.OnTick.Add(retryInterruptedPresentation) end

_G.WolfBond_HF67D_PlayBirthPresentation = function(actor)
    actor = actor or (getPlayer and getPlayer() or nil)
    return queueBirthPresentation(actor, "manual_test", nil, true)
end

_G.WolfBond_HF67D_BirthPresentationStatus = function(actor)
    actor = actor or (getPlayer and getPlayer() or nil)
    local md = actorMD(actor) or {}
    local action = actor and ACTIVE_ACTIONS[actor] or nil
    log("STATUS actor=" .. actorKey(actor)
        .. " version=" .. VERSION
        .. " active=" .. tostring(md.WolfBondHF67DBirthPresentationActive == true)
        .. " complete=" .. tostring(md.WolfBondHF67DBirthPresentationComplete == true)
        .. " finalizerPending=" .. tostring(md.WolfBondHF67DBirthFinalizerPending == true)
        .. " action=" .. tostring(action ~= nil)
        .. " cryIndex=" .. tostring(md.WolfBondHF67DBirthLastCryIndex)
        .. " crySound=" .. tostring(md.WolfBondHF67DBirthLastCrySound)
        .. " cryRadius=" .. tostring(md.WolfBondHF67DBirthLastCryRadius)
        .. " babyAfterAnimation=true"
        .. " namingAfterAnimation=true"
        .. " painAudio=true zombieAttraction=true")
    return md
end

_G.WolfBond_HF67D_CleanupDeliveryScene = function()
    log("manual cleanup requested; active action owns temporary delivery props")
    return true
end

print("[TDDUP HF67D BirthPresentation] loaded " .. VERSION
    .. " animation=" .. ACTION_ANIM
    .. " actionTime=" .. tostring(ACTION_TIME)
    .. " deferredBabyUntilPerform=true"
    .. " namingAfterPresentation=true"
    .. " painAudio=true"
    .. " zombieAttraction=true"
    .. " maxCryRadius=30"
    .. " riskySitStates=false")
