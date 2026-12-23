-- WolfBond Family Effects Ledger
-- WolfForge v0.8
--
-- Purpose:
--   Centralize small spouse/family emotional effects so dialogue, concern memory,
--   pregnancy/baby/child care pressure, danger, and comfort can share one capped ledger.
--
-- Safety:
--   No movement, no pathing, no timed actions, no animation ownership, no model/body mutation.

WolfBond = WolfBond or {}
WolfBond.FamilyEffectsLedger = WolfBond.FamilyEffectsLedger or {}

local Ledger = WolfBond.FamilyEffectsLedger
Ledger.version = "v0.8-family-effects-ledger-capped-readonly-aware"

WolfBond.Config = WolfBond.Config or {}
if WolfBond.Config.familyEffectsLedgerEnabled == nil then WolfBond.Config.familyEffectsLedgerEnabled = true end
if WolfBond.Config.familyEffectsLedgerDebug == nil then WolfBond.Config.familyEffectsLedgerDebug = false end
if WolfBond.Config.familyEffectsLedgerContext == nil then WolfBond.Config.familyEffectsLedgerContext = false end -- v1.7b: hidden; use WolfBond Core v1.7b menu
if WolfBond.Config.familyEffectsLedgerStatEffects == nil then WolfBond.Config.familyEffectsLedgerStatEffects = true end

local LEDGER_KEY = "WolfBondFamilyEffectsLedger"

local function log(msg)
    if WolfBond.Config and WolfBond.Config.familyEffectsLedgerDebug == true then
        print("[WolfBondFamilyEffectsLedger] " .. tostring(msg))
    end
end

local function safe(label, fn, fallback)
    local ok, a = pcall(fn)
    if ok then
        if a == nil then return fallback end
        return a
    end
    if WolfBond.Config and WolfBond.Config.familyEffectsLedgerDebug == true then
        print("[WolfBondFamilyEffectsLedger] safe failed " .. tostring(label) .. " err=" .. tostring(a))
    end
    return fallback
end

local function n(value, fallback)
    if type(value) == "number" then return value end
    if type(value) == "string" then
        local ok, result = pcall(function() return tonumber(value) end)
        if ok and result ~= nil then return result end
    end
    return fallback or 0
end

local function clamp(v, lo, hi)
    v = n(v, 0)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function actorName(actor)
    if actor and actor.getDescriptor then
        local d = safe("descriptor", function() return actor:getDescriptor() end, nil)
        if d and d.getForename and d.getSurname then
            local f = safe("forename", function() return d:getForename() end, nil)
            local s = safe("surname", function() return d:getSurname() end, nil)
            local name = tostring(f or "") .. ((s and s ~= "") and (" " .. tostring(s)) or "")
            if name ~= "" then return name end
        end
    end
    return "spouse"
end

local function actorByRole(snapshot, role)
    local b = nil
    if snapshot then
        if role == "spouseA" then b = snapshot.spouseA end
        if role == "spouseB" then b = snapshot.spouseB end
    end
    if not b or not b.key then return nil end
    if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.findCharacterByKey then
        return safe("findCharacterByKey", function() return WolfBond.BondIdentity.findCharacterByKey(b.key) end, nil)
    end
    return nil
end

local function ledger(actor)
    if not actor or not actor.getModData then return nil end
    local md = safe("modData", function() return actor:getModData() end, nil)
    if not md then return nil end
    md[LEDGER_KEY] = md[LEDGER_KEY] or {
        version = Ledger.version,
        familyPressure = 0,
        worry = 0,
        comfort = 0,
        relief = 0,
        protectionDrive = 0,
        ignoredConcern = 0,
        careFatigue = 0,
        lastPrimary = "none",
        lastReason = "none"
    }
    md[LEDGER_KEY].version = Ledger.version
    return md[LEDGER_KEY]
end

local function getStats(actor)
    if not actor or not actor.getStats then return nil end
    return safe("stats", function() return actor:getStats() end, nil)
end

local function statDelta(actor, statName, delta)
    if WolfBond.Config and WolfBond.Config.familyEffectsLedgerStatEffects ~= true then return false end
    if not CharacterStat then return false end
    local enum = CharacterStat[statName]
    if not enum then return false end
    local stats = getStats(actor)
    if not stats or not stats.get or not stats.set then return false end
    local current = n(safe("statGet:" .. tostring(statName), function() return stats:get(enum) end, 0), 0)
    safe("statSet:" .. tostring(statName), function() stats:set(enum, clamp(current + delta, 0, 1)) end, nil)
    return true
end

local function applyToActor(actor, deltas, primary, reason)
    local l = ledger(actor)
    if not l then return false end
    l.familyPressure = clamp(n(l.familyPressure, 0) + n(deltas.familyPressure, 0), 0, 100)
    l.worry = clamp(n(l.worry, 0) + n(deltas.worry, 0), 0, 100)
    l.comfort = clamp(n(l.comfort, 0) + n(deltas.comfort, 0), 0, 100)
    l.relief = clamp(n(l.relief, 0) + n(deltas.relief, 0), 0, 100)
    l.protectionDrive = clamp(n(l.protectionDrive, 0) + n(deltas.protectionDrive, 0), 0, 100)
    l.ignoredConcern = clamp(n(l.ignoredConcern, 0) + n(deltas.ignoredConcern, 0), 0, 100)
    l.careFatigue = clamp(n(l.careFatigue, 0) + n(deltas.careFatigue, 0), 0, 100)
    l.lastPrimary = tostring(primary or "none")
    l.lastReason = tostring(reason or "none")
    l.lastUpdatedHours = safe("worldAge", function() return GameTime:getInstance():getWorldAgeHours() end, 0)

    if n(deltas.stress, 0) ~= 0 then statDelta(actor, "STRESS", n(deltas.stress, 0)) end
    if n(deltas.panic, 0) ~= 0 then statDelta(actor, "PANIC", n(deltas.panic, 0)) end
    if n(deltas.boredom, 0) ~= 0 then statDelta(actor, "BOREDOM", n(deltas.boredom, 0)) end
    if n(deltas.unhappiness, 0) ~= 0 then statDelta(actor, "UNHAPPINESS", n(deltas.unhappiness, 0)) end

    return true
end

local function decayActor(actor)
    local l = ledger(actor)
    if not l then return false end
    l.familyPressure = clamp(n(l.familyPressure, 0) - 0.08, 0, 100)
    l.worry = clamp(n(l.worry, 0) - 0.06, 0, 100)
    l.relief = clamp(n(l.relief, 0) - 0.04, 0, 100)
    l.careFatigue = clamp(n(l.careFatigue, 0) - 0.02, 0, 100)
    l.ignoredConcern = clamp(n(l.ignoredConcern, 0) - 0.03, 0, 100)
    return true
end

local function deltasFor(concern, targetRole, role)
    local primary = tostring(concern and concern.primary or "none")
    local urgency = tostring(concern and concern.urgency or "none")
    local repeatCount = n(concern and concern.repeatCount, 0)
    local isTarget = targetRole == role
    local scale = 1
    if urgency == "critical" then scale = 2.2
    elseif urgency == "urgent" then scale = 1.6
    elseif urgency == "high" then scale = 1.25
    elseif urgency == "low" then scale = 0.6 end
    scale = scale + math.min(repeatCount, 5) * 0.10

    if primary == "danger" then
        return { familyPressure = 1.2 * scale, worry = 1.0 * scale, protectionDrive = 1.4 * scale, stress = 0.004 * scale, panic = 0.04 * scale }
    elseif primary == "medical" then
        if isTarget then return { familyPressure = 0.8 * scale, worry = 0.6 * scale, careFatigue = 0.2 * scale, stress = 0.002 * scale } end
        return { familyPressure = 1.0 * scale, worry = 1.1 * scale, protectionDrive = 0.8 * scale, stress = 0.003 * scale, panic = 0.02 * scale }
    elseif primary == "thirst" or primary == "hunger" or primary == "rest" then
        if isTarget then return { familyPressure = 0.75 * scale, worry = 0.35 * scale, careFatigue = 0.15 * scale, stress = 0.0015 * scale } end
        return { familyPressure = 0.45 * scale, worry = 0.45 * scale, stress = 0.001 * scale }
    elseif primary == "pregnancy" or primary == "baby" or primary == "child" then
        return { familyPressure = 0.9 * scale, worry = 0.7 * scale, careFatigue = 0.35 * scale, protectionDrive = 0.5 * scale, stress = 0.0015 * scale }
    elseif primary == "hygiene" then
        return { familyPressure = 0.35 * scale, worry = 0.2 * scale, stress = 0.0008 * scale }
    elseif primary == "separation" then
        return { familyPressure = 0.6 * scale, worry = 0.75 * scale, protectionDrive = 0.35 * scale, stress = 0.002 * scale }
    elseif primary == "comfort" then
        return { familyPressure = -0.55, worry = -0.55, comfort = 0.9, relief = 0.5, stress = -0.0015, boredom = -0.003, unhappiness = -0.002 }
    end
    return { familyPressure = 0, worry = 0 }
end

function Ledger.Apply(snapshot, concern)
    if WolfBond.Config and WolfBond.Config.familyEffectsLedgerEnabled ~= true then return false, "disabled" end
    if not snapshot or not concern then return false, "missing_data" end
    local targetRole = concern.targetRole
    local primary = concern.primary
    local reason = concern.reason
    local a = actorByRole(snapshot, "spouseA")
    local b = actorByRole(snapshot, "spouseB")
    local did = false
    if a then did = applyToActor(a, deltasFor(concern, targetRole, "spouseA"), primary, reason) or did end
    if b then did = applyToActor(b, deltasFor(concern, targetRole, "spouseB"), primary, reason) or did end
    log("apply primary=" .. tostring(primary) .. " reason=" .. tostring(reason) .. " did=" .. tostring(did))
    return did, "applied"
end

function Ledger.Decay(snapshot)
    local a = actorByRole(snapshot, "spouseA")
    local b = actorByRole(snapshot, "spouseB")
    local did = false
    if a then did = decayActor(a) or did end
    if b then did = decayActor(b) or did end
    return did
end

function Ledger.Print()
    local snapshot = WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.GetSnapshot and WolfBond.FamilyStateHub.GetSnapshot() or nil
    print("===== WolfBond Family Effects Ledger " .. tostring(Ledger.version) .. " =====")
    for _, role in ipairs({"spouseA", "spouseB"}) do
        local actor = actorByRole(snapshot, role)
        local l = ledger(actor)
        if actor and l then
            print(role .. " " .. actorName(actor)
                .. " pressure=" .. tostring(l.familyPressure)
                .. " worry=" .. tostring(l.worry)
                .. " comfort=" .. tostring(l.comfort)
                .. " relief=" .. tostring(l.relief)
                .. " protect=" .. tostring(l.protectionDrive)
                .. " careFatigue=" .. tostring(l.careFatigue)
                .. " ignored=" .. tostring(l.ignoredConcern)
                .. " last=" .. tostring(l.lastPrimary) .. "/" .. tostring(l.lastReason))
        else
            print(role .. ": no actor/ledger")
        end
    end
    print("safety movement=false timedActions=false animations=false modelMutation=false")
    print("===== End WolfBond Family Effects Ledger =====")
end

function Ledger.OnTenMinutes()
    local snapshot = WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.GetSnapshot
        and WolfBond.FamilyStateHub.GetSnapshot() or nil
    if snapshot then Ledger.Decay(snapshot) end
end

function Ledger.OnFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if not (WolfBond.Config and WolfBond.Config.familyEffectsLedgerContext == true) then return end
    if not context or not context.addOption then return end
    if not (WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord and WolfBond.BondIdentity.getActivePairRecord()) then return end
    context:addOption("Print Family Effects", nil, function() Ledger.Print() end)
end

if Events and Events.EveryTenMinutes and not Ledger.onTenMinuteRegistered then
    Events.EveryTenMinutes.Add(Ledger.OnTenMinutes)
    Ledger.onTenMinuteRegistered = true
end

if Events and Events.OnFillWorldObjectContextMenu and not Ledger.onContextRegistered then
    Events.OnFillWorldObjectContextMenu.Add(Ledger.OnFillWorldObjectContextMenu)
    Ledger.onContextRegistered = true
end

print("[WolfBondFamilyEffectsLedger] loaded " .. tostring(Ledger.version) .. " capped shared/individual effects no pathing/no timed actions/no animations/no model mutation")
return Ledger
