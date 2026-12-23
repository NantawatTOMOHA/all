-- WolfBond Cosmetic Animation Timed Action
-- WolfForge v1.10d18o
--
-- Purpose:
--   One small, safe timed-action shell for WolfBond care animations.
--
-- Safety contract:
--   * Cosmetic only. No damage, no medical effect, no item transfer.
--   * Does not clear queues.
--   * Does not touch seating / furniture states.
--   * Stops on walk/run/aim by default.
--   * Caller owns any real gameplay effect after the action succeeds.

require "TimedActions/ISBaseTimedAction"

WolfBondCosmeticAnimAction = WolfBondCosmeticAnimAction or ISBaseTimedAction:derive("WolfBondCosmeticAnimAction")

local function wbca_safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback end
        return a, b, c
    end
    return fallback
end

local function wbca_setVar(actor, key, value)
    if not actor or not key then return false end
    if actor.setVariable then
        return wbca_safe("setVariable", function() actor:setVariable(tostring(key), value) return true end, false) == true
    end
    if actor.SetVariable then
        return wbca_safe("SetVariable", function() actor:SetVariable(tostring(key), value) return true end, false) == true
    end
    return false
end

local function wbca_clearVar(actor, key)
    if not actor or not key then return false end
    if actor.clearVariable then
        return wbca_safe("clearVariable", function() actor:clearVariable(tostring(key)) return true end, false) == true
    end
    if actor.ClearVariable then
        return wbca_safe("ClearVariable", function() actor:ClearVariable(tostring(key)) return true end, false) == true
    end
    return false
end

local function wbca_resolveActionAnim(value)
    if value == nil then return nil end
    if CharacterActionAnims and type(value) == "string" and CharacterActionAnims[value] ~= nil then
        return CharacterActionAnims[value]
    end
    return value
end

local function wbca_face(actor, target)
    if not actor or not target or not target.getX then return end
    if actor.faceThisObjectAlt then
        wbca_safe("faceThisObjectAlt", function() actor:faceThisObjectAlt(target) end, nil)
    elseif actor.faceThisObject then
        wbca_safe("faceThisObject", function() actor:faceThisObject(target) end, nil)
    end
end

function WolfBondCosmeticAnimAction:isValidStart()
    if not self.character then return false end
    if self.character.isDead and wbca_safe("isDead", function() return self.character:isDead() end, false) == true then return false end
    if self.character.getVehicle and wbca_safe("vehicle", function() return self.character:getVehicle() end, nil) ~= nil then return false end
    return true
end

function WolfBondCosmeticAnimAction:isValid()
    if not self.character then return false end
    if self.character.isDead and wbca_safe("isDead2", function() return self.character:isDead() end, false) == true then return false end
    if self.spec and self.spec.stopIfTargetMissing == true and self.target == nil then return false end
    return true
end

function WolfBondCosmeticAnimAction:waitToStart()
    if self.target then
        wbca_face(self.character, self.target)
        if self.character.shouldBeTurning then
            return wbca_safe("shouldBeTurning", function() return self.character:shouldBeTurning() end, false) == true
        end
    end
    return false
end

function WolfBondCosmeticAnimAction:update()
    if self.target and self.spec and self.spec.faceTarget ~= false then
        wbca_face(self.character, self.target)
    end

    if self.spec and self.spec.metabolic and Metabolics and Metabolics[self.spec.metabolic] and self.character.setMetabolicTarget then
        wbca_safe("setMetabolicTarget", function() self.character:setMetabolicTarget(Metabolics[self.spec.metabolic]) end, nil)
    elseif Metabolics and Metabolics.LightDomestic and self.character.setMetabolicTarget then
        wbca_safe("setMetabolicTarget.default", function() self.character:setMetabolicTarget(Metabolics.LightDomestic) end, nil)
    end
end

function WolfBondCosmeticAnimAction:start()
    local spec = self.spec or {}

    if self.action and self.action.setUseProgressBar and spec.progressBar ~= true then
        wbca_safe("setUseProgressBar.false", function() self.action:setUseProgressBar(false) end, nil)
    end

    if spec.animVariables then
        for k, v in pairs(spec.animVariables) do
            wbca_setVar(self.character, k, v)
        end
    end

    if spec.actionAnim then
        local anim = wbca_resolveActionAnim(spec.actionAnim)
        wbca_safe("setActionAnim", function() self:setActionAnim(anim) end, nil)
    end

    if spec.overrideHandModelsString then
        local p = spec.overrideHandModelsString.primary
        local s = spec.overrideHandModelsString.secondary
        wbca_safe("overrideHandModelsString", function() self:setOverrideHandModelsString(p, s, true) end, nil)
    elseif spec.clearHands ~= false then
        wbca_safe("overrideHandModels.nil", function() self:setOverrideHandModels(nil, nil, true) end, nil)
    end

    if spec.reportEvent and self.character.reportEvent then
        wbca_safe("reportEvent", function() self.character:reportEvent(tostring(spec.reportEvent)) end, nil)
    end

    if spec.sound and self.character.playSound then
        self.wolfBondSound = wbca_safe("playSound", function() return self.character:playSound(tostring(spec.sound)) end, nil)
    end

    local md = self.character.getModData and self.character:getModData() or nil
    if md then
        md.WolfBondLastCosmeticAnim = {
            id = tostring(spec.id or "unknown"),
            family = tostring(spec.family or "unknown"),
            startedAt = getTimestamp and getTimestamp() or nil,
        }
    end
end

function WolfBondCosmeticAnimAction:stop()
    if self.wolfBondSound and self.character and self.character.getEmitter then
        local emitter = self.character:getEmitter()
        if emitter and emitter.isPlaying and emitter:isPlaying(self.wolfBondSound) and self.character.stopOrTriggerSound then
            wbca_safe("stopSound", function() self.character:stopOrTriggerSound(self.wolfBondSound) end, nil)
        end
    end

    if self.spec and self.spec.clearVariablesOnStop then
        for _, key in ipairs(self.spec.clearVariablesOnStop) do
            wbca_clearVar(self.character, key)
        end
    end

    ISBaseTimedAction.stop(self)
end

function WolfBondCosmeticAnimAction:perform()
    if self.wolfBondSound and self.character and self.character.getEmitter then
        local emitter = self.character:getEmitter()
        if emitter and emitter.isPlaying and emitter:isPlaying(self.wolfBondSound) and self.character.stopOrTriggerSound then
            wbca_safe("stopSound.perform", function() self.character:stopOrTriggerSound(self.wolfBondSound) end, nil)
        end
    end

    if self.spec and self.spec.clearVariablesOnStop then
        for _, key in ipairs(self.spec.clearVariablesOnStop) do
            wbca_clearVar(self.character, key)
        end
    end

    if self.character and self.character.resetModelNextFrame then
        wbca_safe("resetModelNextFrame", function() self.character:resetModelNextFrame() end, nil)
    end

    ISBaseTimedAction.perform(self)
end

function WolfBondCosmeticAnimAction:complete()
    return true
end

function WolfBondCosmeticAnimAction:new(character, spec, target, opts)
    local o = ISBaseTimedAction.new(self, character)
    o.character = character
    o.spec = spec or {}
    o.target = target
    o.opts = opts or {}
    o.maxTime = tonumber(o.spec.duration) or 90
    o.stopOnWalk = o.spec.stopOnWalk ~= false
    o.stopOnRun = o.spec.stopOnRun ~= false
    o.stopOnAim = o.spec.stopOnAim ~= false
    o.caloriesModifier = tonumber(o.spec.caloriesModifier) or 1
    o.forceProgressBar = o.spec.progressBar == true
    return o
end
