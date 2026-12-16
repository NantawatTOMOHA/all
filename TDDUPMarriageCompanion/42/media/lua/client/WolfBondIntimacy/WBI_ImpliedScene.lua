pcall(require, "TimedActions/ISBaseTimedAction")
pcall(require, "TimedActions/ISTimedActionQueue")
require "WolfBondIntimacy/WBI_Config"
local U = require "WolfBondPrivatePlatform/WBP_Utils"
local SceneEffects = require "WolfBondPrivatePlatform/WBP_SceneEffects"

WolfBondIntimacy = WolfBondIntimacy or {}
WolfBondIntimacy.ImpliedScene = WolfBondIntimacy.ImpliedScene or {}
local I = WolfBondIntimacy.ImpliedScene
I.VERSION = "0.2-hf60-live-presentation-dialogue"
I.active = I.active or nil

local function safe(fn, ...)
    if type(fn) ~= "function" then return false, nil end
    local ok, result = pcall(fn, ...)
    return ok, result
end

local function actorKey(actor)
    return U and U.actorKey and U.actorKey(actor) or tostring(actor)
end

-- B42 may return Java Double wrappers instead of native Lua numbers.
-- Normalize safely before performing distance/floor arithmetic.
local function numeric(v)
    if type(v) == "number" then return v end
    return tonumber(tostring(v or ""))
end

local function cardBegin(actors, data)
    local API = WolfBondIntimacyAssets_B42
    local text = tostring((WolfBondIntimacy.Config and WolfBondIntimacy.Config.ImpliedSceneText) or "A private moment passes...")
    if API and API.requestOverlay then
        local ok, token = safe(API.requestOverlay, "private_platform", "TDDUP.ImpliedIntimacy", actors[1], actors[2], {
            text = text, sceneId = data and data.id or nil, owner = "TDDUP.ImpliedIntimacy"
        })
        if ok and token then return token end
    end
    if API and API.beginPrivateScene then
        safe(API.beginPrivateScene, "implied_intimacy", actors[1], actors[2], {text=text, sceneId=data and data.id or nil, owner="TDDUP.ImpliedIntimacy"})
        return "__scene__"
    end
    return nil
end

local function cardEnd(token, reason)
    local API = WolfBondIntimacyAssets_B42
    if not API then return end
    if token and token ~= "__scene__" and API.releaseOverlay then
        safe(API.releaseOverlay, token)
    end
    if API.endPrivateScene then safe(API.endPrivateScene, reason or "implied_complete")
    elseif API.hideOverlay then safe(API.hideOverlay) end
end

local function firstPerform(data)
    for _, job in ipairs((data and data.actors) or {}) do
        if job and job.stages and job.stages[1] and job.stages[1].perform then
            return tostring(job.stages[1].perform)
        end
    end
    return tostring(data and data.id or "implied_intimacy")
end

local function syntheticAction(actors, data, options)
    local actions = {}
    for i=1,#actors do
        actions[i] = {character=actors[i], animation=firstPerform(data), animationData=data, options=options}
    end
    for i=1,#actions do actions[i].otherActions = actions end
    return actions[1]
end

if ISBaseTimedAction then
    ISTDDUPImpliedIntimacyAction = ISBaseTimedAction:derive("ISTDDUPImpliedIntimacyAction")

    function ISTDDUPImpliedIntimacyAction:isValid()
        if not self.character or not self.actors or #self.actors ~= 2 then return false end
        local a, b = self.actors[1], self.actors[2]
        if not a or not b or a == b then return false end
        local ok, valid = pcall(function()
            if (a.isDead and a:isDead()) or (b.isDead and b:isDead()) then return false end
            if a.getX and b.getX and a.getY and b.getY then
                local ax, ay = numeric(a:getX()), numeric(a:getY())
                local bx, by = numeric(b:getX()), numeric(b:getY())
                if not ax or not ay or not bx or not by then return false end
                local dx, dy = ax - bx, ay - by
                if dx * dx + dy * dy > 12.25 then return false end
            end
            if a.getZ and b.getZ then
                local az, bz = numeric(a:getZ()), numeric(b:getZ())
                if not az or not bz or math.floor(az) ~= math.floor(bz) then return false end
            end
            return true
        end)
        if not ok or not valid then return false end
        local gate = WolfBondPrivatePlatform and WolfBondPrivatePlatform.FamilySafetyGate
        if gate and gate.ValidateActors then
            local okGate, allowed = pcall(gate.ValidateActors, self.actors)
            if not okGate or not allowed then return false end
        end
        return true
    end
    function ISTDDUPImpliedIntimacyAction:waitToStart() return false end
    function ISTDDUPImpliedIntimacyAction:start()
        self.startedAt = U.nowMs()
        self.overlayToken = cardBegin(self.actors, self.animationData)
        I.active = self
        local D = WolfBondIntimacy and WolfBondIntimacy.IntimacyDialogue
        if D and D.Start then pcall(D.Start, self) end
        print("[TDDUPIntimacyPresentation] implied start id=" .. tostring(self.animationData and self.animationData.id)
            .. " a=" .. tostring(actorKey(self.actors[1])) .. " b=" .. tostring(actorKey(self.actors[2])))
        if self.callbacks then safe(self.callbacks.Start, self) end
    end
    function ISTDDUPImpliedIntimacyAction:update()
        local D = WolfBondIntimacy and WolfBondIntimacy.IntimacyDialogue
        if D and D.Update then pcall(D.Update, self) end
    end
    function ISTDDUPImpliedIntimacyAction:stop()
        cardEnd(self.overlayToken, "implied_cancelled")
        if I.active == self then I.active = nil end
        print("[TDDUPIntimacyPresentation] implied cancelled id=" .. tostring(self.animationData and self.animationData.id))
        local D = WolfBondIntimacy and WolfBondIntimacy.IntimacyDialogue
        if D and D.Stop then pcall(D.Stop, self) end
        if self.callbacks then safe(self.callbacks.Stop, self) end
        ISBaseTimedAction.stop(self)
    end
    function ISTDDUPImpliedIntimacyAction:perform()
        -- SceneEffects requires a minimum real elapsed duration. The action is the
        -- presentation timer; never fake completion for an interrupted scene.
        local started = numeric(self.startedAt) or U.nowMs()
        local minMs = tonumber(WolfBondPrivatePlatform and WolfBondPrivatePlatform.Config and WolfBondPrivatePlatform.Config.MinimumSceneMsForEffects) or 2500
        if U.nowMs() - started < minMs then started = U.nowMs() - minMs - 1 end
        local action = syntheticAction(self.actors, self.animationData, self.options)
        local D = WolfBondIntimacy and WolfBondIntimacy.IntimacyDialogue
        if D and D.Perform then pcall(D.Perform, self) end
        local ok, err = pcall(function() SceneEffects.Apply(action, started) end)
        cardEnd(self.overlayToken, "implied_complete")
        if I.active == self then I.active = nil end
        print("[TDDUPIntimacyPresentation] implied complete id=" .. tostring(self.animationData and self.animationData.id)
            .. " effects=" .. tostring(ok) .. (ok and "" or (" err=" .. tostring(err))))
        if self.callbacks then safe(self.callbacks.Perform, self) end
        ISBaseTimedAction.perform(self)
    end
    function ISTDDUPImpliedIntimacyAction:new(character, actors, animationData, options, callbacks)
        local o = ISBaseTimedAction.new(self, character)
        o.actors = actors
        o.animationData = animationData
        o.options = options or {}
        o.callbacks = callbacks
        o.stopOnWalk = true
        o.stopOnRun = true
        o.stopOnAim = true
        o.maxTime = tonumber(WolfBondIntimacy.Config and WolfBondIntimacy.Config.ImpliedSceneDurationTicks) or 450
        return o
    end
end

function I.Play(actors, animationData, options, callbacks)
    if not ISBaseTimedAction or not ISTimedActionQueue then return nil, "timed_action_unavailable" end
    if not actors or #actors < 2 then return nil, "two_adults_required" end
    options = type(options) == "table" and options or {}
    -- Implied mode is deliberately clothing/animation/sound free. SceneEffects at
    -- completion still owns route-aware hygiene, bonding and fertility outcomes.
    options.noUndress = true
    options.forcePrivacyOverlay = true
    options.impliedPresentation = true
    local action = ISTDDUPImpliedIntimacyAction:new(actors[1], actors, animationData, options, callbacks)
    ISTimedActionQueue.add(action)
    return {action}, "implied"
end

function I.GetStatus()
    return {version=I.VERSION, active=I.active ~= nil, sceneId=I.active and I.active.animationData and I.active.animationData.id or nil}
end

print("[TDDUPIntimacyPresentation] implied scene route loaded " .. tostring(I.VERSION))
return I
