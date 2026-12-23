-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.WIFIntegration = WolfBond.WIFIntegration or {
    loaded = true,
    version = "v25c-wif-bond-identity-consumer",
    tick = 0
}

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.consumeWIFSignals = WolfBond.Config.consumeWIFSignals ~= false
WolfBond.Config.wifScanTicks = WolfBond.Config.wifScanTicks or 180
WolfBond.Config.wifDebug = WolfBond.Config.wifDebug == true

require "WolfBond/WolfBond_State"
require "WolfBond/WolfBond_Conditions"
require "WolfBond/WolfBond_BondIdentity"

local function log(msg)
    if WolfBond.Config.wifDebug == true then
        print("WolfBond_WIFIntegration: " .. tostring(msg))
    end
end

local function addHint(hints, code, text, weight)
    if not code then return end
    table.insert(hints, {
        code = tostring(code),
        text = tostring(text or code),
        weight = WolfBond.clamp01(weight or 0.5)
    })
end

function WolfBond.WIFIntegration.computeEffects(inputs, conditions)
    conditions = conditions or WolfBond.Conditions.fromWIFInputs(inputs)

    local comfort = inputs and inputs.comfort or {}
    local pc = inputs and inputs.partnerComfort or {}
    local family = inputs and inputs.familyCare or {}
    local pregnancy = inputs and inputs.pregnancy or {}
    local cycle = inputs and inputs.cycle or {}
    local sep = inputs and inputs.separation or {}

    local effects = {
        version = WolfBond.WIFIntegration.version,
        hasWIF = type(inputs) == "table",
        timeHours = WolfBond.nowHours(),

        -- Passive, WolfBond-facing values only. No moodles/stats/actions are changed.
        warmth = 0,
        comfortRelief = 0,
        separationStress = 0,
        pregnancySupportNeed = 0,
        lactationComfortNeed = 0,
        familyCareNeed = 0,
        familyProtectionDrive = 0,
        familySafehouseNeed = 0,
        cleanlinessSupportNeed = 0,
        cycleComfortNeed = 0,

        readinessAllowed = false,
        readinessBlocked = false,
        readinessBlockReason = nil,
        actionLayerAllowed = false,

        dialogueHints = {},
        flags = {
            passiveOnly = true,
            noAnimation = true,
            noAction = true,
            noMoodleMutation = true,
            familyLaneNeverIntimacy = true
        }
    }

    if type(inputs) ~= "table" then
        effects.readinessBlockReason = "no_wif_inputs"
        addHint(effects.dialogueHints, "wif_absent", "WIF signals are not active.", 0.2)
        return effects
    end

    local baseComfort = math.max(WolfBond.clamp01(comfort.score or 0), WolfBond.clamp01(pc.finalComfort or 0))
    effects.warmth = WolfBond.round3(WolfBond.clamp01((comfort.warmthBonus or 0) + baseComfort * 0.08))
    effects.comfortRelief = WolfBond.round3(WolfBond.clamp01((comfort.stressRelief or 0) + baseComfort * 0.06))

    effects.separationStress = WolfBond.round3(WolfBond.clamp01(conditions.separationStress or 0))
    effects.pregnancySupportNeed = WolfBond.round3(WolfBond.clamp01(conditions.pregnancySupportNeed or 0))
    effects.lactationComfortNeed = WolfBond.round3(WolfBond.clamp01(conditions.lactationComfortNeed or 0))

    effects.familyCareNeed = WolfBond.round3(WolfBond.clamp01(conditions.familyCareNeed or family.careNeed or 0))
    effects.familyProtectionDrive = WolfBond.round3(WolfBond.clamp01((family.protectionDriveBonus or 0) + (conditions.familyProtectionNeed or 0)))
    effects.familySafehouseNeed = WolfBond.round3(WolfBond.clamp01(family.safehouseNeed or 0))
    effects.cleanlinessSupportNeed = WolfBond.round3(WolfBond.clamp01((cycle.hygieneSupportNeed or 0) + ((cycle.hygieneNeed and 0.10) or 0)))
    effects.cycleComfortNeed = WolfBond.round3(WolfBond.clamp01(cycle.comfortSupportNeed or cycle.discomfort or 0))

    effects.readinessAllowed = pc.readinessAllowed and true or false
    effects.readinessBlocked = pc.known and not effects.readinessAllowed
    effects.readinessBlockReason = pc.blockReason

    if conditions.pregnancyActive then
        addHint(effects.dialogueHints, "pregnancy_support", "Pregnancy support should bias rest, food, safety, and proximity.", 0.85)
    end

    if conditions.familyCareActive then
        addHint(effects.dialogueHints, "family_care_priority", "Family care is active; protection and supplies take priority.", 0.95)
    end

    if conditions.hygieneNeed then
        addHint(effects.dialogueHints, "hygiene_support", "Cleanliness/hygiene support is needed before comfort can improve.", 0.70)
    end

    if effects.separationStress > 0.20 then
        addHint(effects.dialogueHints, "separation_stress", "Partner distance is producing separation pressure.", effects.separationStress)
    end

    if effects.readinessBlocked and effects.readinessBlockReason then
        addHint(effects.dialogueHints, "readiness_blocked_" .. tostring(effects.readinessBlockReason), "Comfort readiness is blocked: " .. tostring(effects.readinessBlockReason), 0.60)
    elseif effects.readinessAllowed then
        addHint(effects.dialogueHints, "comfort_ready", "Adult partner comfort conditions are acceptable.", 0.45)
    end

    -- Family care always keeps action layer off. Future action modules must explicitly re-check this.
    effects.actionLayerAllowed = false

    return effects
end

function WolfBond.WIFIntegration.consume(character, source)
    if WolfBond.Config.consumeWIFSignals ~= true then return nil end
    if not character then return nil end

    -- v25c1: if an explicit WolfBond spouse pair exists, mirror that identity into
    -- WIF's passive partner override before reading WIF inputs. This does not
    -- start actions, animations, moodles, stats, or commands.
    if WolfBond.BondIdentity and WolfBond.BondIdentity.refreshForCharacter and not (WolfBond.BondIdentity.inWIFRefresh == true) then
        WolfBond.BondIdentity.refreshForCharacter(character, source or "WIFIntegration.consume")
    end

    local state = WolfBond.ensureState(character)
    if not state then return nil end

    local inputs = WolfBond.getWIFInputs(character)
    local conditions = WolfBond.Conditions.update(character, inputs)
    local effects = WolfBond.WIFIntegration.computeEffects(inputs, conditions)

    state.wif = {
        active = type(inputs) == "table",
        source = source or "scan",
        inputVersion = inputs and inputs.version or nil,
        lastReadHours = WolfBond.nowHours(),
        characterKey = WolfBond.getCharacterKey(character),
        characterName = WolfBond.getDisplayName(character)
    }

    state.effects = effects
    state.dialogueHints = effects.dialogueHints
    state.policy = {
        familyLaneNeverIntimacy = true,
        lastReadinessAllowed = effects.readinessAllowed,
        lastReadinessBlockReason = effects.readinessBlockReason,
        actionLayerAllowed = false
    }

    -- Compatibility mirror for easy inspection in console.
    local md = WolfBond.getModData(character)
    if md then
        md.WolfBondWIFConsumer = {
            version = WolfBond.WIFIntegration.version,
            active = state.wif.active,
            lastReadHours = state.wif.lastReadHours,
            effects = effects
        }
    end

    log("consumed WIF for " .. tostring(state.wif.characterName) .. " active=" .. tostring(state.wif.active))
    return effects
end

function WolfBond.WIFIntegration.scanAll(source)
    local players = WolfBond.getLocalPlayers()
    for _, character in ipairs(players) do
        WolfBond.WIFIntegration.consume(character, source or "scanAll")
    end
end

-- Hook used by WIF_Bridge_WolfBond if WIF is installed.
function WolfBond.onWIFEvent(player, eventName, signal)
    local state = WolfBond.ensureState(player)
    if state then
        state.lastWIFEvent = {
            eventName = tostring(eventName),
            source = signal and signal.source or nil,
            timeHours = WolfBond.nowHours()
        }
    end
    return WolfBond.WIFIntegration.consume(player, "WIFEvent:" .. tostring(eventName))
end

-- Future hook. Current WIF writes inputs into modData first, so this is optional.
function WolfBond.onWIFBondInputs(player, inputs)
    local md = WolfBond.getModData(player)
    if md then
        md.WolfBondMatureSignals = md.WolfBondMatureSignals or {}
        md.WolfBondMatureSignals.currentWIFBondInputs = inputs
    end

    -- v25c1: WIF aggregate writes can be triggered by BondIdentity.refreshPairSignals.
    -- Avoid recursive refresh/consume loops while still accepting the modData mirror.
    if WolfBond.BondIdentity and WolfBond.BondIdentity.inWIFRefresh == true then
        return nil
    end

    return WolfBond.WIFIntegration.consume(player, "WIFBondInputs")
end

function WolfBond.WIFIntegration.onMinute()
    WolfBond.WIFIntegration.scanAll("EveryOneMinute")
end

function WolfBond.WIFIntegration.onGameStart()
    WolfBond.WIFIntegration.scanAll("OnGameStart")
end

if Events and Events.EveryOneMinute and not WolfBond.WIFIntegration.onMinuteRegistered then
    Events.EveryOneMinute.Add(WolfBond.WIFIntegration.onMinute)
    WolfBond.WIFIntegration.onMinuteRegistered = true
end

if Events and Events.OnGameStart and not WolfBond.WIFIntegration.onGameStartRegistered then
    Events.OnGameStart.Add(WolfBond.WIFIntegration.onGameStart)
    WolfBond.WIFIntegration.onGameStartRegistered = true
end
