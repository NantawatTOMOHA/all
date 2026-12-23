-- WolfBond Spouse Firearm Work Action
-- WolfForge v28ch
--
-- Purpose:
--   Cosmetic/timed-action shell for spouse firearm logistics.
--   Real inventory/firearm mutations stay owned by WolfBond.SpouseFirearmSafety.
--
-- v28ch:
--   * Deterministic magazine-cycle driver: plannedRounds now controls the visible
--     InsertBullets/RemoveBullets loop phase, not only total wait time. A planned
--     30-round magazine should visibly cycle 30 times before the final inventory
--     mutation completes.
--
-- v28cg:
--   * Magazine insert/remove loop duration can be planned from the number of rounds
--     instead of one generic magazine action, so a 30-round magazine gets a longer
--     visual loop before the inventory mutation completes.
--
-- v28cf:
--   * Manual timer lock prevents Reload/InsertBullet anim events from ending the
--     cosmetic action before spouse Reloading skill has a visible effect.
--   * Low Reloading spouses are visibly slower; high Reloading spouses finish faster.
--   * The actual firearm/inventory mutation still happens only on final completion.

require "TimedActions/ISBaseTimedAction"

WolfBond = WolfBond or {}
WolfBond.Config = WolfBond.Config or {}

if WolfBond.Config.spouseFirearmManualReloadTimer == nil then WolfBond.Config.spouseFirearmManualReloadTimer = true end
if WolfBond.Config.spouseFirearmDurationScale == nil then WolfBond.Config.spouseFirearmDurationScale = 1.25 end
if WolfBond.Config.spouseFirearmTicksPerMagazineRound == nil then WolfBond.Config.spouseFirearmTicksPerMagazineRound = 96 end
if WolfBond.Config.spouseFirearmMagazinePrepBaseTicks == nil then WolfBond.Config.spouseFirearmMagazinePrepBaseTicks = 45 end
if WolfBond.Config.spouseFirearmMaxDurationTicks == nil then WolfBond.Config.spouseFirearmMaxDurationTicks = 4200 end
if WolfBond.Config.spouseFirearmDeterministicMagazineCycles == nil then WolfBond.Config.spouseFirearmDeterministicMagazineCycles = true end

WolfBondSpouseFirearmWorkAction = WolfBondSpouseFirearmWorkAction or ISBaseTimedAction:derive("WolfBondSpouseFirearmWorkAction")

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback, b, c end
        return a, b, c
    end
    return fallback
end

local function n(value, fallback)
    if value == nil then return fallback or 0 end
    if type(value) == "number" then return value end
    return tonumber(tostring(value)) or fallback or 0
end

local function clamp(value, low, high)
    value = n(value, low)
    if value < low then return low end
    if value > high then return high end
    return value
end

local function configNumber(key, fallback, low, high)
    local value = fallback
    if WolfBond and WolfBond.Config and WolfBond.Config[key] ~= nil then
        value = tonumber(tostring(WolfBond.Config[key])) or fallback
    end
    if low ~= nil and high ~= nil then
        value = clamp(value, low, high)
    end
    return value
end

local function configBool(key, fallback)
    if WolfBond and WolfBond.Config and WolfBond.Config[key] ~= nil then
        return WolfBond.Config[key] == true
    end
    return fallback == true
end

local function resolveActionAnim(value)
    if value == nil then return nil end
    if CharacterActionAnims and type(value) == "string" and CharacterActionAnims[value] ~= nil then
        return CharacterActionAnims[value]
    end
    return value
end

local function setVar(actor, key, value)
    if not actor or not key then return false end
    if actor.setVariable then
        return safe("setVariable", function() actor:setVariable(tostring(key), value) return true end, false) == true
    end
    if actor.SetVariable then
        return safe("SetVariable", function() actor:SetVariable(tostring(key), value) return true end, false) == true
    end
    return false
end

local function clearVar(actor, key)
    if not actor or not key then return false end
    if actor.clearVariable then
        return safe("clearVariable", function() actor:clearVariable(tostring(key)) return true end, false) == true
    end
    if actor.ClearVariable then
        return safe("ClearVariable", function() actor:ClearVariable(tostring(key)) return true end, false) == true
    end
    return false
end

local function face(actor, target)
    if not actor or not target or not target.getX then return end
    if actor.faceThisObjectAlt then
        safe("faceThisObjectAlt", function() actor:faceThisObjectAlt(target) end, nil)
    elseif actor.faceThisObject then
        safe("faceThisObject", function() actor:faceThisObject(target) end, nil)
    end
end

local function distSq(a, b)
    if not a or not b then return 999999 end
    local ax = safe("a.x", function() return a:getX() end, 0) or 0
    local ay = safe("a.y", function() return a:getY() end, 0) or 0
    local az = safe("a.z", function() return a:getZ() end, 0) or 0
    local bx = safe("b.x", function() return b:getX() end, 0) or 0
    local by = safe("b.y", function() return b:getY() end, 0) or 0
    local bz = safe("b.z", function() return b:getZ() end, 0) or 0
    if math.abs(az - bz) > 0.2 then return 999999 end
    local dx = ax - bx
    local dy = ay - by
    return dx * dx + dy * dy
end

local function reloadLevel(actor)
    return safe("reloadLevel", function()
        if actor and actor.getPerkLevel and Perks and Perks.Reloading then
            return actor:getPerkLevel(Perks.Reloading)
        end
        return 0
    end, 0) or 0
end

local function isReloadSkillStep(step)
    if not step then return false end
    if step.isLoading == true or step.isUnloading == true or step.isRacking == true or step.loadingLoop == true then return true end
    local anim = tostring(step.actionAnim or "")
    return anim == "Reload" or anim == "InsertBullets" or anim == "RemoveBullets"
end

local function reloadSpeed(actor, rack, skillStep)
    if skillStep == false then return 1.0, reloadLevel(actor) end

    local level = reloadLevel(actor)
    -- Deliberately a little wider than vanilla so spouse training is visible.
    -- Vanilla B42 roughly starts near 0.8 and tops around 1.8 for load work.
    local speed
    if rack == true then
        speed = 0.70 + (level * 0.055)
    else
        speed = 0.70 + (level * 0.115)
    end

    -- Mild panic drag if the spouse has moodles. This mirrors vanilla spirit
    -- without allowing panic to make the partner unusably slow.
    local panic = safe("panicLevel", function()
        if actor and actor.getMoodles and MoodleType and MoodleType.PANIC then
            return actor:getMoodles():getMoodleLevel(MoodleType.PANIC)
        end
        return 0
    end, 0) or 0
    if rack ~= true then
        speed = speed - (panic * 0.035)
    end

    if rack == true then
        speed = clamp(speed, 0.55, 1.35)
    else
        speed = clamp(speed, 0.50, 1.95)
    end
    return speed, level
end

local function clearReloadVars(actor)
    clearVar(actor, "isLoading")
    clearVar(actor, "isUnloading")
    clearVar(actor, "isRacking")
    clearVar(actor, "WeaponReloadType")
    clearVar(actor, "RackAiming")
    clearVar(actor, "UpdateLoadBulletsTime")
end

local function computedDuration(character, step)
    step = step or {}
    local skillStep = isReloadSkillStep(step)
    local speed, level = reloadSpeed(character, step.isRacking == true, skillStep)
    local baseDuration = tonumber(step.duration or 75) or 75
    local scale = configNumber("spouseFirearmDurationScale", 1.25, 0.40, 5.00)

    -- Handoffs and carrying should stay responsive; skill should mainly affect
    -- the reload, magazine, unload, and rack portions.
    if skillStep ~= true then
        scale = configNumber("spouseFirearmHandoffDurationScale", 1.00, 0.40, 3.00)
    end

    local duration = math.floor((baseDuration * scale) / math.max(0.1, speed))
    duration = math.max(30, duration)

    -- A single low cap would make the training curve invisible. A loose cap
    -- prevents accidents while still allowing a novice spouse to feel slower.
    local maxDuration = configNumber("spouseFirearmMaxDurationTicks", 2400, 300, 6000)
    duration = math.min(duration, maxDuration)
    return duration, speed, level, baseDuration, scale, skillStep
end

function WolfBondSpouseFirearmWorkAction:isValidStart()
    if not self.character then return false end
    if self.sequence and self.sequence.cancelled == true then return false end
    if self.character.isDead and safe("isDead", function() return self.character:isDead() end, false) == true then return false end
    if self.character.getVehicle and safe("vehicle", function() return self.character:getVehicle() end, nil) ~= nil then return false end
    if self.target and self.maxRange and self.maxRange > 0 then
        if distSq(self.character, self.target) > self.maxRange * self.maxRange then return false end
    end
    return true
end

function WolfBondSpouseFirearmWorkAction:isValid()
    return self:isValidStart()
end

function WolfBondSpouseFirearmWorkAction:waitToStart()
    if self.target then
        face(self.character, self.target)
        if self.character and self.character.shouldBeTurning then
            return safe("shouldBeTurning", function() return self.character:shouldBeTurning() end, false) == true
        end
    end
    return false
end

function WolfBondSpouseFirearmWorkAction:update()
    if self.target and self.faceTarget ~= false then
        face(self.character, self.target)
    end

    if self.manualTimer == true and self.timerCompleteRequested ~= true then
        self.manualElapsed = (self.manualElapsed or 0) + 1
    end

    if self.loadingLoop == true and self.character then
        if self.deterministicBulletCycles == true and (self.plannedRounds or 0) > 0 and self.manualTimer == true then
            -- Drive the vanilla InsertBullets/RemoveBullets track phase from the
            -- planned round count. v28cg stretched one action but let vanilla anim
            -- delta decide loop count, so a 30-round plan could only show ~11 loads.
            local planned = math.max(1, math.floor(tonumber(self.plannedRounds or 1) or 1))
            local total = math.max(planned, tonumber(self.manualMaxTime or 60) or 60)
            local elapsed = math.min(math.max(0, tonumber(self.manualElapsed or 0) or 0), total)
            local cycle = total / planned
            if cycle < 8 then cycle = 8 end
            local loopFloat = elapsed / cycle
            local whole = math.floor(loopFloat)
            local phase = loopFloat - whole
            if phase < 0 then phase = 0 end
            if phase > 0.995 then phase = 0.995 end
            self.updateLoadBulletsTime = phase
            self.visualCyclesCompleted = math.min(planned, whole)
            self.visualCycleTicks = cycle
            setVar(self.character, "UpdateLoadBulletsTime", self.updateLoadBulletsTime)
        else
            local delta = safe("animationTimeDelta", function()
                if self.character.getAnimationTimeDelta then return self.character:getAnimationTimeDelta() end
                return 0.05
            end, 0.05) or 0.05
            local speed = safe("reloadSpeedVar", function()
                if self.character.getVariableFloat then return self.character:getVariableFloat("ReloadSpeed", 1.0) end
                return self.skillSpeed or 1.0
            end, self.skillSpeed or 1.0) or (self.skillSpeed or 1.0)
            self.updateLoadBulletsTime = (self.updateLoadBulletsTime + delta * speed) % 1.0
            setVar(self.character, "UpdateLoadBulletsTime", self.updateLoadBulletsTime)
        end
    end

    if self.manualTimer == true and self.timerCompleteRequested ~= true then
        if self.manualElapsed >= (self.manualMaxTime or 60) then
            if self.loadingLoop == true and self.deterministicBulletCycles == true and (self.plannedRounds or 0) > 0 then
                self.visualCyclesCompleted = math.max(self.visualCyclesCompleted or 0, math.floor(tonumber(self.plannedRounds or 0) or 0))
            end
            self.timerCompleteRequested = true
            safe("manualTimerForceComplete", function() self:forceComplete() end, nil)
            return
        end
    end

    if self.character and self.character.setMetabolicTarget and Metabolics and Metabolics.LightDomestic then
        safe("setMetabolicTarget", function() self.character:setMetabolicTarget(Metabolics.LightDomestic) end, nil)
    end
end

function WolfBondSpouseFirearmWorkAction:start()
    local step = self.step or {}

    face(self.character, self.target)
    clearReloadVars(self.character)

    -- Vanilla reload timed actions own the same variable names; we borrow them
    -- in a contained action and clear them immediately on stop/perform.
    if step.weaponReloadType then
        setVar(self.character, "WeaponReloadType", tostring(step.weaponReloadType))
    elseif self.gun and self.gun.getWeaponReloadType then
        setVar(self.character, "WeaponReloadType", tostring(safe("weaponReloadType", function() return self.gun:getWeaponReloadType() end, "")))
    end

    if step.isLoading == true then setVar(self.character, "isLoading", true) end
    if step.isUnloading == true then setVar(self.character, "isUnloading", true) end
    if step.isRacking == true then setVar(self.character, "isRacking", true) end
    if step.isRacking == true or step.rackAiming ~= nil then setVar(self.character, "RackAiming", step.rackAiming == true) end
    if step.loadingLoop == true then
        self.loadingLoop = true
        self.updateLoadBulletsTime = 0.0
        setVar(self.character, "UpdateLoadBulletsTime", 0.0)
    end

    -- Keep vanilla animation variables informed, but use our manual timer for
    -- the actual cosmetic action length so skill differences remain visible.
    if ISReloadWeaponAction and type(ISReloadWeaponAction.setReloadSpeed) == "function" then
        safe("setReloadSpeed", function() ISReloadWeaponAction.setReloadSpeed(self.character, step.isRacking == true) end, nil)
    end
    if self.loadingLoop == true and self.deterministicBulletCycles == true and (self.plannedRounds or 0) > 0 then
        -- Skill already changes manualMaxTime. Keep the model's phase driver in
        -- charge so ReloadSpeed does not double-count and skip visual cycles.
        setVar(self.character, "ReloadSpeed", 1.0)
    else
        setVar(self.character, "ReloadSpeed", self.skillSpeed or 1.0)
    end

    if step.actionAnim then
        safe("setActionAnim", function() self:setActionAnim(resolveActionAnim(step.actionAnim)) end, nil)
    end

    if step.overrideHandModelsString then
        safe("overrideHandModelsString", function()
            self:setOverrideHandModelsString(step.overrideHandModelsString.primary, step.overrideHandModelsString.secondary, true)
        end, nil)
    elseif step.primaryItem or step.secondaryItem or step.secondaryModel then
        safe("overrideHandModels", function()
            self:setOverrideHandModels(step.primaryItem, step.secondaryItem or step.secondaryModel)
        end, nil)
    elseif step.clearHands == true then
        safe("overrideHandModels.nil", function() self:setOverrideHandModels(nil, nil, true) end, nil)
    end

    if step.reportEvent ~= false and self.character and self.character.reportEvent then
        safe("reportEvent", function() self.character:reportEvent(tostring(step.reportEvent or "EventReloading")) end, nil)
    end

    if step.sound and self.character and self.character.playSound then
        self.soundHandle = safe("playSound", function() return self.character:playSound(tostring(step.sound)) end, nil)
    end

    local md = self.character and self.character.getModData and self.character:getModData() or nil
    if md then
        md.WolfBondLastFirearmWorkAnim = {
            operation = tostring(self.operation or step.operation or "unknown"),
            visual = tostring(step.visual or step.actionAnim or "unknown"),
            index = tonumber(self.index or 1) or 1,
            count = tonumber(self.count or 1) or 1,
            startedAt = getTimestamp and getTimestamp() or nil,
            manualTimer = self.manualTimer == true,
            durationTicks = tonumber(self.manualMaxTime or self.maxTime or 0) or 0,
            plannedRounds = tonumber(step.plannedRounds or 0) or 0,
            deterministicCycles = self.deterministicBulletCycles == true,
            visualCycleTicks = tonumber(self.visualCycleTicks or 0) or 0,
            visualCyclesCompleted = tonumber(self.visualCyclesCompleted or 0) or 0,
            baseDuration = tonumber(self.baseDuration or 0) or 0,
            durationScale = tonumber(self.durationScale or 0) or 0,
            reloadSkillLevel = tonumber(self.skillLevel or 0) or 0,
            reloadSkillSpeed = tonumber(self.skillSpeed or 1.0) or 1.0,
            skillStep = self.skillStep == true,
        }
    end
end

function WolfBondSpouseFirearmWorkAction:stop()
    if self.soundHandle and self.character and self.character.getEmitter then
        local emitter = self.character:getEmitter()
        if emitter and emitter.isPlaying and emitter:isPlaying(self.soundHandle) and self.character.stopOrTriggerSound then
            safe("stopSound", function() self.character:stopOrTriggerSound(self.soundHandle) end, nil)
        end
    end

    clearReloadVars(self.character)

    if self.completed ~= true and self.sequence then
        self.sequence.cancelled = true
        self.sequence.cancelReason = tostring(self.operation or "firearm_work") .. "_stopped"
    end

    if self.completed ~= true and type(self.onCancel) == "function" then
        safe("onCancel", function() self.onCancel(self) end, nil)
    end

    ISBaseTimedAction.stop(self)
end

function WolfBondSpouseFirearmWorkAction:perform()
    self.completed = true

    if self.soundHandle and self.character and self.character.getEmitter then
        local emitter = self.character:getEmitter()
        if emitter and emitter.isPlaying and emitter:isPlaying(self.soundHandle) and self.character.stopOrTriggerSound then
            safe("stopSound.perform", function() self.character:stopOrTriggerSound(self.soundHandle) end, nil)
        end
    end

    clearReloadVars(self.character)

    if self.character and self.character.resetModelNextFrame then
        safe("resetModelNextFrame", function() self.character:resetModelNextFrame() end, nil)
    end

    if self.sequence and self.sequence.cancelled ~= true and type(self.onComplete) == "function" then
        safe("onComplete", function() self.onComplete(self) end, nil)
    end

    local md = self.character and self.character.getModData and self.character:getModData() or nil
    if md and md.WolfBondLastFirearmWorkAnim then
        md.WolfBondLastFirearmWorkAnim.completedAt = getTimestamp and getTimestamp() or nil
        md.WolfBondLastFirearmWorkAnim.completed = true
        md.WolfBondLastFirearmWorkAnim.elapsedTicks = tonumber(self.manualElapsed or 0) or 0
        md.WolfBondLastFirearmWorkAnim.visualCycleTicks = tonumber(self.visualCycleTicks or 0) or 0
        md.WolfBondLastFirearmWorkAnim.visualCyclesCompleted = tonumber(self.visualCyclesCompleted or 0) or 0
        md.WolfBondLastFirearmWorkAnim.deterministicCycles = self.deterministicBulletCycles == true
    end

    ISBaseTimedAction.perform(self)
end

function WolfBondSpouseFirearmWorkAction:getDuration()
    if self.manualTimer == true then return -1 end
    return self.maxTime
end

function WolfBondSpouseFirearmWorkAction:complete()
    return true
end

function WolfBondSpouseFirearmWorkAction:new(character, step, target, sequence)
    local o = ISBaseTimedAction.new(self, character)
    o.character = character
    o.step = step or {}
    o.target = target
    o.sequence = sequence
    o.operation = o.step.operation or (sequence and sequence.operation) or "firearm_work"
    o.index = tonumber(o.step.index or 1) or 1
    o.count = tonumber(o.step.count or 1) or 1
    o.onComplete = o.step.onComplete
    o.onCancel = o.step.onCancel
    o.maxRange = tonumber(o.step.maxRange or 4.75) or 4.75
    o.faceTarget = o.step.faceTarget ~= false
    o.gun = o.step.gun
    o.loadingLoop = o.step.loadingLoop == true
    o.plannedRounds = math.max(0, math.floor(tonumber(o.step.plannedRounds or 0) or 0))
    o.deterministicBulletCycles = o.loadingLoop == true and o.plannedRounds > 0 and configBool("spouseFirearmDeterministicMagazineCycles", true) and o.step.deterministicCycles ~= false
    o.updateLoadBulletsTime = 0.0
    o.visualCycleTicks = 0
    o.visualCyclesCompleted = 0
    o.stopOnWalk = o.step.stopOnWalk ~= false
    o.stopOnRun = o.step.stopOnRun ~= false
    o.stopOnAim = o.step.stopOnAim == true

    local duration, speed, level, baseDuration, scale, skillStep = computedDuration(character, o.step)
    o.skillSpeed = speed
    o.skillLevel = level
    o.baseDuration = baseDuration
    o.durationScale = scale
    o.skillStep = skillStep
    o.manualTimer = (WolfBond.Config.spouseFirearmManualReloadTimer ~= false) and (o.step.manualTimer ~= false)
    o.manualElapsed = 0
    o.manualMaxTime = duration
    if o.deterministicBulletCycles == true and o.plannedRounds > 0 then
        o.visualCycleTicks = duration / o.plannedRounds
    end
    if o.manualTimer == true then
        o.maxTime = -1
    else
        o.maxTime = duration
    end

    o.useProgressBar = o.step.progressBar == true
    o.forceProgressBar = o.step.progressBar == true
    o.caloriesModifier = tonumber(o.step.caloriesModifier or 1) or 1
    return o
end

print("[WolfBondSpouseFirearmWorkAction] loaded v28ch deterministic-magazine-cycles=true visible-round-count=true defaultMagRoundTicks=96 defaultMaxDurationTicks=4200 noFiringAuthority=true")
