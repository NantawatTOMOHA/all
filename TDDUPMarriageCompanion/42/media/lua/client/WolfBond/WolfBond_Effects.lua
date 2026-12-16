-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.Effects = WolfBond.Effects or {}
WolfBond.Effects.loaded = true
WolfBond.Effects.version = "v29-hf67g3m39-audible-reunion-gate"
WolfBond.Effects.tick = WolfBond.Effects.tick or 0

WolfBond.Config = WolfBond.Config or {}

-- v28 is the first branch that turns passive WolfBond state into tiny gameplay
-- consequences.  Defaults are deliberately gentle and reversible.
if WolfBond.Config.bondEffectsEnabled == nil then WolfBond.Config.bondEffectsEnabled = true end
if WolfBond.Config.bondEffectsContext == nil then WolfBond.Config.bondEffectsContext = true end
if WolfBond.Config.bondEffectsDebug == nil then WolfBond.Config.bondEffectsDebug = false end
if WolfBond.Config.bondEffectsTickInterval == nil then WolfBond.Config.bondEffectsTickInterval = 900 end
if WolfBond.Config.bondEffectsApplyStress == nil then WolfBond.Config.bondEffectsApplyStress = true end
if WolfBond.Config.bondEffectsApplyPanic == nil then WolfBond.Config.bondEffectsApplyPanic = true end
if WolfBond.Config.bondEffectsApplyMood == nil then WolfBond.Config.bondEffectsApplyMood = true end
if WolfBond.Config.bondEffectsSeparationPenalties == nil then WolfBond.Config.bondEffectsSeparationPenalties = true end
if WolfBond.Config.bondEffectsComfortRelief == nil then WolfBond.Config.bondEffectsComfortRelief = true end
if WolfBond.Config.bondEffectsDialogueEnabled == nil then WolfBond.Config.bondEffectsDialogueEnabled = true end

require "WolfBond/WolfBond_State"
require "WolfBond/WolfBond_Conditions"
require "WolfBond/WolfBond_BondIdentity"

local function log(msg)
    if WolfBond.Config.bondEffectsDebug == true then
        print("WolfBond_Effects: " .. tostring(msg))
    end
end

local function safe(label, fn)
    local ok, a, b, c, d = pcall(fn)
    if not ok then
        print("WolfBond_Effects ERROR [" .. tostring(label) .. "]: " .. tostring(a))
        return false, nil
    end
    return true, a, b, c, d
end

local function clamp(value, low, high)
    value = tonumber(value) or 0
    if value < low then return low end
    if value > high then return high end
    return value
end

local function round3(value)
    if WolfBond.round3 then return WolfBond.round3(value) end
    value = tonumber(value) or 0
    return math.floor(value * 1000 + 0.5) / 1000
end

local function nowHours()
    if WolfBond.nowHours then return WolfBond.nowHours() end
    return 0
end

local function say(character, text)
    if not character or not text then return false end
    text = tostring(text)
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok, result = pcall(function()
            return WolfBond.PairedDialogue.say(character, text, nil, { source = "wolfbond.effects" })
        end)
        if ok and result ~= false then return true end
        return false
    end
    if character.Say then
        local ok = pcall(function() character:Say(text) end)
        return ok == true
    end
    return false
end

local function getActivePair()
    if not WolfBond.BondIdentity or not WolfBond.BondIdentity.getActivePairRecord then
        return nil, nil, nil, nil
    end

    local pair = nil
    local pairId = nil
    local ok = pcall(function()
        pair, pairId = WolfBond.BondIdentity.getActivePairRecord()
    end)
    if not ok or not pair then return nil, nil, nil, nil end

    local a = nil
    local b = nil
    if WolfBond.BondIdentity.findCharacterByKey then
        pcall(function() a = WolfBond.BondIdentity.findCharacterByKey(pair.spouseAKey) end)
        pcall(function() b = WolfBond.BondIdentity.findCharacterByKey(pair.spouseBKey) end)
    end

    return pair, pairId, a, b
end

local function getState(character)
    if not character or not WolfBond.ensureState then return nil end
    return WolfBond.ensureState(character)
end

local function getBond(character)
    local st = getState(character)
    if not st then return nil end
    st.bondEffects = st.bondEffects or {}
    return st.bond or {}, st
end

local function getWIFEffects(st)
    if not st then return {} end
    if type(st.effects) == "table" then return st.effects end
    return {}
end

local function partnerInjuryFromBond(bond)
    return tonumber(bond.partnerInjuryLevel) or 0
end

local function isCharacterUsable(character)
    if not character then return false end
    if WolfCompanion and WolfCompanion.isValidCharacter then
        local ok, result = pcall(function() return WolfCompanion.isValidCharacter(character) end)
        if ok and result == false then return false end
    end
    return true
end

local function getStats(character)
    if not character or not character.getStats then return nil end
    local ok, stats = safe("getStats", function() return character:getStats() end)
    if ok then return stats end
    return nil
end

local function getBodyDamage(character)
    if not character or not character.getBodyDamage then return nil end
    local ok, bd = safe("getBodyDamage", function() return character:getBodyDamage() end)
    if ok then return bd end
    return nil
end

local function adjustStats(character, delta)
    delta = delta or {}
    local applied = {
        stress = 0,
        panic = 0,
        boredom = 0,
        unhappiness = 0
    }

    local stats = getStats(character)
    if stats then
        if WolfBond.Config.bondEffectsApplyStress == true and (tonumber(delta.stress) or 0) ~= 0 and stats.getStress and stats.setStress then
            safe("setStress", function()
                local old = tonumber(stats:getStress()) or 0
                local nextValue = clamp(old + (tonumber(delta.stress) or 0), 0.0, 1.0)
                stats:setStress(nextValue)
                applied.stress = nextValue - old
            end)
        end

        if WolfBond.Config.bondEffectsApplyPanic == true and (tonumber(delta.panic) or 0) ~= 0 and stats.getPanic and stats.setPanic then
            safe("setPanic", function()
                local old = tonumber(stats:getPanic()) or 0
                local nextValue = clamp(old + (tonumber(delta.panic) or 0), 0.0, 100.0)
                stats:setPanic(nextValue)
                applied.panic = nextValue - old
            end)
        end

        if WolfBond.Config.bondEffectsApplyMood == true and (tonumber(delta.boredom) or 0) ~= 0 and stats.getBoredom and stats.setBoredom then
            safe("setBoredom", function()
                local old = tonumber(stats:getBoredom()) or 0
                local nextValue = clamp(old + (tonumber(delta.boredom) or 0), 0.0, 100.0)
                stats:setBoredom(nextValue)
                applied.boredom = nextValue - old
            end)
        end
    end

    if WolfBond.Config.bondEffectsApplyMood == true then
        local bd = getBodyDamage(character)
        if bd then
            if (tonumber(delta.unhappiness) or 0) ~= 0 then
                if bd.getUnhappynessLevel and bd.setUnhappynessLevel then
                    safe("setUnhappynessLevel", function()
                        local old = tonumber(bd:getUnhappynessLevel()) or 0
                        local nextValue = clamp(old + (tonumber(delta.unhappiness) or 0), 0.0, 100.0)
                        bd:setUnhappynessLevel(nextValue)
                        applied.unhappiness = nextValue - old
                    end)
                elseif bd.getUnhappinessLevel and bd.setUnhappinessLevel then
                    safe("setUnhappinessLevel", function()
                        local old = tonumber(bd:getUnhappinessLevel()) or 0
                        local nextValue = clamp(old + (tonumber(delta.unhappiness) or 0), 0.0, 100.0)
                        bd:setUnhappinessLevel(nextValue)
                        applied.unhappiness = nextValue - old
                    end)
                end
            end

            if (tonumber(delta.boredom) or 0) ~= 0 and applied.boredom == 0 and bd.getBoredomLevel and bd.setBoredomLevel then
                safe("setBoredomLevel", function()
                    local old = tonumber(bd:getBoredomLevel()) or 0
                    local nextValue = clamp(old + (tonumber(delta.boredom) or 0), 0.0, 100.0)
                    bd:setBoredomLevel(nextValue)
                    applied.boredom = nextValue - old
                end)
            end
        end
    end

    return applied
end

local function computeDelta(character, partner)
    local bond, st = getBond(character)
    if not bond then return nil end

    local wif = getWIFEffects(st)

    local warmth = clamp(tonumber(bond.warmth) or 0, 0, 100)
    local comfort = clamp(tonumber(bond.comfort) or 0, 0, 100)
    local affection = clamp(tonumber(bond.affection) or 0, 0, 100)
    local sep = clamp(tonumber(bond.separationStress) or 0, 0, 100)
    local panicBond = clamp(tonumber(bond.panicBond) or 0, 0, 100)
    local stressBond = clamp(tonumber(bond.stressBond) or 0, 0, 100)
    local protection = clamp(tonumber(bond.protectionDrive) or 0, 0, 100)
    local ringComfort = clamp(tonumber(bond.ringComfort) or 0, 0, 100)
    local reunion = clamp(tonumber(bond.reunionPulse) or 0, 0, 100)
    local sharedExhaustion = clamp(tonumber(bond.sharedExhaustion) or 0, 0, 100)
    local distance = tonumber(bond.distance) or 999
    local partnerInjury = partnerInjuryFromBond(bond)

    -- Provider modifiers are emotional multipliers only.  They do not duplicate
    -- pregnancy, lactation, hunger, arousal, birth, hygiene, or family-care mechanics.
    local pregnancySupport = clamp(tonumber(wif.pregnancySupportNeed) or 0, 0, 1)
    local familyCare = clamp(tonumber(wif.familyCareNeed) or 0, 0, 1)
    local familyProtect = clamp(tonumber(wif.familyProtectionDrive) or 0, 0, 1)
    local providerSep = clamp(tonumber(wif.separationStress) or 0, 0, 1)
    local providerComfort = clamp(tonumber(wif.comfortRelief) or 0, 0, 1)
    local hygieneNeed = clamp(tonumber(wif.cleanlinessSupportNeed) or 0, 0, 1)
    local cycleComfort = clamp(tonumber(wif.cycleComfortNeed) or 0, 0, 1)

    local vulnerabilityMultiplier = 1.0 + pregnancySupport * 0.35 + familyCare * 0.25
    local comfortMultiplier = 1.0 + pregnancySupport * 0.20 + providerComfort * 0.30
    local protectionMultiplier = 1.0 + familyProtect * 0.40

    local closeComfort = math.max(warmth, comfort, ringComfort, affection) / 100.0
    if distance > 10 then closeComfort = closeComfort * 0.35 end

    local separationPressure = math.max(sep / 100.0, providerSep)
    local injuryPressure = clamp(partnerInjury / 5.0, 0, 1)
    local protectionPressure = math.max(protection / 100.0, injuryPressure * protectionMultiplier)
    local reunionRelief = reunion / 100.0

    local stressDelta = 0
    local panicDelta = 0
    local unhappyDelta = 0
    local boredomDelta = 0

    if WolfBond.Config.bondEffectsComfortRelief == true then
        stressDelta = stressDelta - (0.00055 * closeComfort * comfortMultiplier)
        panicDelta = panicDelta - (0.055 * closeComfort * comfortMultiplier)
        unhappyDelta = unhappyDelta - (0.030 * closeComfort)
        boredomDelta = boredomDelta - (0.020 * closeComfort)

        if ringComfort >= 60 and distance <= 8 then
            stressDelta = stressDelta - 0.00020
            unhappyDelta = unhappyDelta - 0.020
        end

        if reunionRelief > 0 then
            stressDelta = stressDelta - (0.00100 * reunionRelief)
            panicDelta = panicDelta - (0.150 * reunionRelief)
            unhappyDelta = unhappyDelta - (0.080 * reunionRelief)
        end
    end

    if WolfBond.Config.bondEffectsSeparationPenalties == true then
        if separationPressure > 0.10 then
            stressDelta = stressDelta + (0.00075 * separationPressure * vulnerabilityMultiplier)
            unhappyDelta = unhappyDelta + (0.035 * separationPressure * vulnerabilityMultiplier)
        end

        if separationPressure > 0.35 or distance >= 35 then
            panicDelta = panicDelta + (0.090 * separationPressure * vulnerabilityMultiplier)
        end

        if separationPressure > 0.65 or distance >= 60 then
            unhappyDelta = unhappyDelta + (0.045 * separationPressure * vulnerabilityMultiplier)
        end
    end

    if injuryPressure > 0 then
        stressDelta = stressDelta + (0.00090 * injuryPressure * vulnerabilityMultiplier)
        panicDelta = panicDelta + (0.100 * injuryPressure * vulnerabilityMultiplier)
        unhappyDelta = unhappyDelta + (0.035 * injuryPressure)
    end

    if protectionPressure > 0.45 then
        panicDelta = panicDelta + (0.040 * protectionPressure)
    end

    if stressBond >= 35 then
        stressDelta = stressDelta + 0.00020 * (stressBond / 100.0)
    end

    if panicBond >= 35 then
        panicDelta = panicDelta + 0.035 * (panicBond / 100.0)
    end

    if sharedExhaustion >= 60 and distance > 12 then
        stressDelta = stressDelta + 0.00020 * (sharedExhaustion / 100.0)
        unhappyDelta = unhappyDelta + 0.015 * (sharedExhaustion / 100.0)
    elseif sharedExhaustion >= 60 and distance <= 4 then
        -- Being exhausted together is still hard, but it should feel less lonely.
        stressDelta = stressDelta - 0.00010
    end

    if hygieneNeed > 0.45 or cycleComfort > 0.45 then
        -- Provider discomfort should color the bond emotionally, but not replace
        -- external hygiene/cycle systems.
        stressDelta = stressDelta + 0.00015 * math.max(hygieneNeed, cycleComfort)
        unhappyDelta = unhappyDelta + 0.015 * math.max(hygieneNeed, cycleComfort)
    end

    -- Absolute safety caps per effect tick. This keeps the branch reversible and
    -- avoids stacking hard with vanilla moodle systems or provider mods.
    stressDelta = clamp(stressDelta, -0.0018, 0.0018)
    panicDelta = clamp(panicDelta, -0.25, 0.25)
    unhappyDelta = clamp(unhappyDelta, -0.12, 0.12)
    boredomDelta = clamp(boredomDelta, -0.08, 0.08)

    return {
        stress = stressDelta,
        panic = panicDelta,
        unhappiness = unhappyDelta,
        boredom = boredomDelta,
        reason = {
            closeComfort = round3(closeComfort),
            separationPressure = round3(separationPressure),
            injuryPressure = round3(injuryPressure),
            protectionPressure = round3(protectionPressure),
            reunionRelief = round3(reunionRelief),
            pregnancySupport = round3(pregnancySupport),
            familyCare = round3(familyCare),
            providerComfort = round3(providerComfort)
        }
    }, st
end

local function writeEffectSnapshot(character, delta, applied, source)
    local bond, st = getBond(character)
    if not st then return end

    st.bondEffects = st.bondEffects or {}
    st.bondEffects.version = WolfBond.Effects.version
    st.bondEffects.enabled = WolfBond.Config.bondEffectsEnabled == true
    st.bondEffects.source = tostring(source or "tick")
    st.bondEffects.lastAppliedHours = nowHours()
    st.bondEffects.characterKey = WolfBond.getCharacterKey and WolfBond.getCharacterKey(character) or nil
    st.bondEffects.characterName = WolfBond.getDisplayName and WolfBond.getDisplayName(character) or nil
    st.bondEffects.delta = {
        stress = round3(delta and delta.stress or 0),
        panic = round3(delta and delta.panic or 0),
        unhappiness = round3(delta and delta.unhappiness or 0),
        boredom = round3(delta and delta.boredom or 0)
    }
    st.bondEffects.applied = {
        stress = round3(applied and applied.stress or 0),
        panic = round3(applied and applied.panic or 0),
        unhappiness = round3(applied and applied.unhappiness or 0),
        boredom = round3(applied and applied.boredom or 0)
    }
    st.bondEffects.reason = delta and delta.reason or {}

    local md = WolfBond.getModData and WolfBond.getModData(character) or nil
    if md then
        md.WolfBondEffects = st.bondEffects
    end
end

local function playBondDialogueOnce(pair, code, category, subcategory, severity, cooldownHours, preferredSpeakerRole)
    if WolfBond.Config.bondEffectsDialogueEnabled ~= true then return false, "dialogue_disabled" end
    if not pair or not pair.pairId then return false, "no_pair" end
    if not WolfBond.ChatterFramework or not WolfBond.ChatterFramework.playByCategory then return false, "framework_missing" end

    WolfBond.Effects.dialogueMemory = WolfBond.Effects.dialogueMemory or {}
    local key = tostring(pair.pairId) .. "::" .. tostring(code)
    local now = nowHours()
    local last = tonumber(WolfBond.Effects.dialogueMemory[key]) or -9999
    cooldownHours = tonumber(cooldownHours) or 4

    if (now - last) < cooldownHours then
        return false, "cooldown"
    end

    local ok, reason = WolfBond.ChatterFramework.playByCategory(category, subcategory, severity, {
        pairRecord = pair,
        ideaCooldownMinutes = math.max(60, cooldownHours * 60),
        startDelayTicks = 45,
        preferredSpeakerRole = preferredSpeakerRole
    })

    if ok == true then
        WolfBond.Effects.dialogueMemory[key] = now
    end

    return ok, reason
end

local function strongerBondRole(bondA, bondB, key)
    local a = tonumber(bondA and bondA[key]) or 0
    local b = tonumber(bondB and bondB[key]) or 0
    if math.abs(a - b) < 0.01 then return nil end
    return a > b and "spouseA" or "spouseB"
end

local function maybePlayEventDialogue(pair, spouseA, spouseB)
    if WolfBond.Config.bondEffectsDialogueEnabled ~= true then return end

    local bondA = getBond(spouseA)
    local bondB = getBond(spouseB)
    if not bondA or not bondB then return end

    local maxSep = math.max(tonumber(bondA.separationStress) or 0, tonumber(bondB.separationStress) or 0)
    local maxReunion = math.max(tonumber(bondA.reunionPulse) or 0, tonumber(bondB.reunionPulse) or 0)
    local maxProtect = math.max(tonumber(bondA.protectionDrive) or 0, tonumber(bondB.protectionDrive) or 0)
    local ringComfort = math.max(tonumber(bondA.ringComfort) or 0, tonumber(bondB.ringComfort) or 0)
    local distance = math.max(tonumber(bondA.distance) or 0, tonumber(bondB.distance) or 0)

    -- HF67G3M39: reunion is a face-to-face event, not a remote emotional pulse.
    -- The state may retain reunionPulse briefly after partners move apart again,
    -- so require current close-range evidence before speaking it.
    if maxReunion >= 8 and distance <= 3.5 then
        playBondDialogueOnce(pair, "reunion_pulse", "bond", "long_separation_reunion", 4, 5,
            strongerBondRole(bondA, bondB, "reunionPulse"))
        return
    end

    -- Separation pressure remains an emotional state only while the pair is
    -- actually apart.  Do not turn it into telepathic paired dialogue.
    if maxSep >= 18 or distance >= 25 then
        return
    end

    if maxProtect >= 30 then
        playBondDialogueOnce(pair, "partner_injury_protection", "injury", "serious_injury", 4, 4)
        return
    end

    if ringComfort >= 70 then
        playBondDialogueOnce(pair, "ring_comfort", "bond", "ring_check", 1, 24)
        return
    end
end

function WolfBond.Effects.applyForCharacter(character, partner, source)
    if WolfBond.Config.bondEffectsEnabled ~= true then
        writeEffectSnapshot(character, nil, nil, source or "disabled")
        return false, "disabled"
    end

    if not isCharacterUsable(character) then return false, "invalid_character" end

    local delta, st = computeDelta(character, partner)
    if not delta then return false, "no_delta" end

    local applied = adjustStats(character, delta)
    writeEffectSnapshot(character, delta, applied, source or "apply")

    log("applied " .. tostring(WolfBond.getDisplayName and WolfBond.getDisplayName(character) or character)
        .. " stress=" .. tostring(round3(applied.stress))
        .. " panic=" .. tostring(round3(applied.panic))
        .. " unhappy=" .. tostring(round3(applied.unhappiness))
        .. " boredom=" .. tostring(round3(applied.boredom)))

    return true, "applied"
end

function WolfBond.Effects.applyPair(source)
    if WolfBond.Config.bondEffectsEnabled ~= true then return false, "disabled" end

    local pair, pairId, spouseA, spouseB = getActivePair()
    if not pair or not spouseA or not spouseB then return false, "no_active_pair" end

    -- Refresh passive state first.  This does not change movement/combat/animations.
    if WolfBond.State and WolfBond.State.evaluatePair then
        pcall(function() WolfBond.State.evaluatePair("Effects:" .. tostring(source or "tick")) end)
    end

    if WolfBond.WIFIntegration and WolfBond.WIFIntegration.consume then
        pcall(function() WolfBond.WIFIntegration.consume(spouseA, "Effects:" .. tostring(source or "tick")) end)
        pcall(function() WolfBond.WIFIntegration.consume(spouseB, "Effects:" .. tostring(source or "tick")) end)
    end

    WolfBond.Effects.applyForCharacter(spouseA, spouseB, source or "pair")
    WolfBond.Effects.applyForCharacter(spouseB, spouseA, source or "pair")

    maybePlayEventDialogue(pair, spouseA, spouseB)

    return true, "applied_pair"
end

function WolfBond.Effects.onTenMinutes()
    WolfBond.Effects.applyPair("EveryTenMinutes")
end

function WolfBond.Effects.onGameStart()
    WolfBond.Effects.tick = 0
    WolfBond.Effects.applyPair("OnGameStart")
end

local function lineFor(character, label)
    local bond, st = getBond(character)
    local eff = st and st.bondEffects or {}
    local delta = eff.delta or {}
    local applied = eff.applied or {}
    local reason = eff.reason or {}

    print(label .. " " .. tostring(WolfBond.getDisplayName and WolfBond.getDisplayName(character) or character)
        .. " enabled=" .. tostring(eff.enabled)
        .. " deltaStress=" .. tostring(delta.stress)
        .. " appliedStress=" .. tostring(applied.stress)
        .. " deltaPanic=" .. tostring(delta.panic)
        .. " appliedPanic=" .. tostring(applied.panic)
        .. " deltaUnhappy=" .. tostring(delta.unhappiness)
        .. " appliedUnhappy=" .. tostring(applied.unhappiness)
        .. " deltaBoredom=" .. tostring(delta.boredom)
        .. " appliedBoredom=" .. tostring(applied.boredom)
        .. " comfort=" .. tostring(reason.closeComfort)
        .. " separation=" .. tostring(reason.separationPressure)
        .. " injury=" .. tostring(reason.injuryPressure)
        .. " reunion=" .. tostring(reason.reunionRelief))
end

function WolfBond.Effects.printStatus(source)
    local pair, pairId, spouseA, spouseB = getActivePair()
    print("===== WolfBond Emotional Effects v28 =====")
    print("source=" .. tostring(source or "manual")
        .. " enabled=" .. tostring(WolfBond.Config.bondEffectsEnabled)
        .. " separationPenalties=" .. tostring(WolfBond.Config.bondEffectsSeparationPenalties)
        .. " comfortRelief=" .. tostring(WolfBond.Config.bondEffectsComfortRelief)
        .. " dialogue=" .. tostring(WolfBond.Config.bondEffectsDialogueEnabled)
        .. " tickInterval=" .. tostring(WolfBond.Config.bondEffectsTickInterval))
    if not pair then
        print("No active bonded pair.")
        print("===== End WolfBond Emotional Effects =====")
        return
    end
    print("pairId=" .. tostring(pair.pairId or pairId))
    if spouseA then lineFor(spouseA, "SpouseA") end
    if spouseB then lineFor(spouseB, "SpouseB") end
    print("Caps per tick: stress +/-0.0018, panic +/-0.25, unhappiness +/-0.12, boredom +/-0.08")
    print("No movement, combat, Relax, animation, hunger, thirst, pregnancy, birth, lactation, or hygiene actions are owned here.")
    print("===== End WolfBond Emotional Effects =====")
end

function WolfBond.Effects.toggleEnabled()
    WolfBond.Config.bondEffectsEnabled = not (WolfBond.Config.bondEffectsEnabled == true)
    print("WolfBond_Effects: enabled=" .. tostring(WolfBond.Config.bondEffectsEnabled))
    return WolfBond.Config.bondEffectsEnabled
end

function WolfBond.Effects.toggleSeparationPenalties()
    WolfBond.Config.bondEffectsSeparationPenalties = not (WolfBond.Config.bondEffectsSeparationPenalties == true)
    print("WolfBond_Effects: separationPenalties=" .. tostring(WolfBond.Config.bondEffectsSeparationPenalties))
    return WolfBond.Config.bondEffectsSeparationPenalties
end

function WolfBond.Effects.onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if WolfBond.Config.bondEffectsContext ~= true then return end
    if not context or not context.addOption then return end

    local pair = nil
    if WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord then
        pcall(function() pair = WolfBond.BondIdentity.getActivePairRecord() end)
    end
    if not pair then return end

    local player = getSpecificPlayer and getSpecificPlayer(playerIndex) or getPlayer()
    local root = context:addOption("Relationship Effects", nil, nil)

    if root and ISContextMenu and ISContextMenu.getNew and context.addSubMenu then
        local sub = ISContextMenu:getNew(context)
        context:addSubMenu(root, sub)

        sub:addOption("Print Emotional Effects Status", nil, function()
            WolfBond.Effects.printStatus("context_print")
        end)

        sub:addOption("Apply Emotional Effects Tick Now", nil, function()
            local ok, reason = WolfBond.Effects.applyPair("context_apply_now")
            WolfBond.Effects.printStatus("context_apply_now")
            say(player, ok and "WolfBond: effects tick applied." or ("WolfBond: effects not applied: " .. tostring(reason)))
        end)

        sub:addOption("Toggle Emotional Effects: " .. tostring(WolfBond.Config.bondEffectsEnabled == true), nil, function()
            local enabled = WolfBond.Effects.toggleEnabled()
            say(player, "WolfBond effects enabled: " .. tostring(enabled))
        end)

        sub:addOption("Toggle Separation Penalties: " .. tostring(WolfBond.Config.bondEffectsSeparationPenalties == true), nil, function()
            local enabled = WolfBond.Effects.toggleSeparationPenalties()
            say(player, "WolfBond separation penalties: " .. tostring(enabled))
        end)
    else
        context:addOption("Relationship Effects: Print Status", nil, function()
            WolfBond.Effects.printStatus("context_print")
        end)
        context:addOption("Relationship Effects: Apply Tick Now", nil, function()
            WolfBond.Effects.applyPair("context_apply_now")
            WolfBond.Effects.printStatus("context_apply_now")
        end)
    end
end

if Events and Events.EveryTenMinutes and not WolfBond.Effects.onTickRegistered then
    Events.EveryTenMinutes.Add(WolfBond.Effects.onTenMinutes)
    WolfBond.Effects.onTickRegistered = true
end

if Events and Events.OnGameStart and not WolfBond.Effects.onGameStartRegistered then
    Events.OnGameStart.Add(WolfBond.Effects.onGameStart)
    WolfBond.Effects.onGameStartRegistered = true
end

if Events and Events.OnFillWorldObjectContextMenu and not WolfBond.Effects.onContextRegistered then
    -- polished: debug/test context menu registration removed
    WolfBond.Effects.onContextRegistered = true
end

print("WolfBond_Effects: ready - gentle stress/panic/mood effects enabled")
