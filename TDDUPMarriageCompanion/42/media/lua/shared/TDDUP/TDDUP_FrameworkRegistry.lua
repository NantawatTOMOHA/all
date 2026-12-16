-- TDDUP Framework Registry
-- Stable TDDUP-owned map over the older WolfBond source modules.
-- TDDUP is canonical. TTDUP remains as a compatibility alias for old handoff docs/saves.

local __legacyTTDUP = rawget(_G, "TTDUP")
TDDUP = TDDUP or __legacyTTDUP or {}
TTDUP = TDDUP
TDDUP.Frameworks = TDDUP.Frameworks or {}

local R = TDDUP.Frameworks
R.VERSION = "1.1.0-streamlined-no-medical"
TDDUPFrameworks = R
TTDUPFrameworks = R

R.order = {
    "statehub",
    "spouse",
    "public_implied",
    "pregnancy",
    "childcare",
    "chatterbox",
    "hygiene",
    "moodles_effects",
    "relationship",
    "body_visual",
    "private",
}

R.definitions = {
    statehub = {
        label = "StateHub Framework",
        owns = "central family snapshot, cross-module signals, status board",
        required = { "WolfBond.FamilyStateHub" },
        optional = { "WolfBond.FamilyStatusBoard" },
        folders = { "WolfBond" },
    },
    spouse = {
        label = "Relationship Pair Framework",
        owns = "pair identity, relationship state, spouse bonding, onboarding and family linkage",
        required = { "WolfBond.BondIdentity", "WolfCompanion" },
        optional = { "TDDUP.MoodArc", "WolfBond.FamilyAwarenessDirector" },
        folders = { "WolfBond", "WolfCompanion" },
    },
    public_implied = {
        label = "Implied Mature Content Framework",
        owns = "public safe overlay, implied scene registry, censor UI bridge",
        required = { "WolfBondIntimacyAssets_B42" },
        optional = { "WolfBondIntimacy" },
        folders = { "WolfBondIntimacyAssets_B42" },
    },
    pregnancy = {
        label = "Pregnancy Framework",
        owns = "period/pregnancy state, pregnancy items, morph bridge, birth handoff",
        required = { "WolfBondPregnancyCore", "WolfBondPregnancyFeatureBridge", "WolfBondPregnancyMorphBridge" },
        folders = { "WolfBondPregnancyCore", "WolfBondPregnancyFeatureBridge", "WolfBondPregnancyMorphBridge" },
    },
    childcare = {
        label = "Child Care Framework",
        owns = "newborn item care, child records, growth, child/adult safety gates",
        required = { "WolfBondBabyCare", "WolfBondChildhood" },
        optional = { "WolfBondChildhood.ChildMorph" },
        folders = { "WolfBondBabyCare", "WolfBondChildhood" },
    },
    chatterbox = {
        label = "Chatterbox Framework",
        owns = "dialogue registry, paired subtitles, category chatter packs",
        required = { "WolfBond.ChatterFramework", "WolfBond.PairedDialogue" },
        optional = { "WolfBond.ChatterTriggers", "WolfBond.FamilyDialoguePack" },
        folders = { "WolfBond" },
    },
    hygiene = {
        label = "Hygiene Framework",
        owns = "body/hand/oral hygiene pressure, nails, hygiene attraction signals",
        required = { "WolfBondHygieneCore" },
        optional = { "WolfBondNails" },
        folders = { "WolfBondHygieneCore", "WolfBondNails" },
    },
    moodles_effects = {
        label = "Moodle and Effects Framework",
        owns = "bond effects, family emotion hub, effects ledger, optional moodle bridges",
        required = { "WolfBond.Effects", "WolfBond.FamilyEmotionHub", "WolfBond.FamilyEffectsLedger" },
        optional = { "MF" },
        folders = { "WolfBond" },
    },
    relationship = {
        label = "Relationship Framework",
        owns = "relationship scoring, context scanner, risk outcomes, provider detection",
        required = { "WolfBondRelationship" },
        optional = { "WolfBondRelationship.Scorer", "WolfBondRelationship.PassiveUpdater" },
        folders = { "WolfBondRelationship" },
    },
    body_visual = {
        label = "Body and Visual Framework",
        owns = "direct per-player pregnancy and child growth morph lanes",
        required = { "WolfBondPregnancyMorphBridge" },
        optional = { "WolfBondChildhood.ChildMorph" },
        folders = { "WolfBondPregnancyMorphBridge", "WolfBondChildhood" },
    },
    private = {
        label = "Private Adult Add-on Framework",
        owns = "optional private runtime, private scene/body bridges, private items and recipes",
        anyOf = { "WolfBondPrivatePlatform", "WolfBondIntimacy", "WolfRasTombPrivatePart" },
        optional = { "WolfBondAnatomyPropBridge", "WolfBondSceneHygieneBridge" },
        folders = { "TDDUPPrivateAdultAddon" },
        optionalFramework = true,
    },
}

local function resolve(path)
    if type(path) ~= "string" or path == "" then return nil end
    local current = _G
    for key in string.gmatch(path, "[^%.]+") do
        if current == nil then return nil end
        local ok, value = pcall(function() return current[key] end)
        if not ok or value == nil then return nil end
        current = value
    end
    return current
end

local function append(out, value)
    out[#out + 1] = tostring(value or "")
end

local function listPresent(paths, outPresent, outMissing)
    local count = 0
    for i = 1, #(paths or {}) do
        local path = paths[i]
        if resolve(path) ~= nil then
            append(outPresent, path)
            count = count + 1
        else
            append(outMissing, path)
        end
    end
    return count
end

function R.Resolve(path)
    return resolve(path)
end

function R.GetDefinition(id)
    return R.definitions and R.definitions[id] or nil
end

function R.GetPrimary(id)
    local def = R.GetDefinition(id)
    if not def then return nil end
    local paths = def.required or def.anyOf or def.optional or {}
    for i = 1, #paths do
        local obj = resolve(paths[i])
        if obj ~= nil then return obj, paths[i] end
    end
    return nil
end

function R.IsReady(id)
    local def = R.GetDefinition(id)
    if not def then return false end

    if def.required and #def.required > 0 then
        for i = 1, #def.required do
            if resolve(def.required[i]) == nil then return false end
        end
        return true
    end

    if def.anyOf and #def.anyOf > 0 then
        for i = 1, #def.anyOf do
            if resolve(def.anyOf[i]) ~= nil then return true end
        end
    end

    return false
end

function R.GetStatus()
    local rows = {}
    for i = 1, #(R.order or {}) do
        local id = R.order[i]
        local def = R.definitions[id]
        if def then
            local present, missing = {}, {}
            local requiredCount = listPresent(def.required, present, missing)
            local anyCount = listPresent(def.anyOf, present, missing)
            local optionalPresent = {}
            listPresent(def.optional, optionalPresent, {})

            rows[#rows + 1] = {
                id = id,
                label = def.label,
                owns = def.owns,
                ready = R.IsReady(id),
                optionalFramework = def.optionalFramework == true,
                requiredPresent = requiredCount,
                anyPresent = anyCount,
                present = present,
                missing = missing,
                optionalPresent = optionalPresent,
                folders = def.folders or {},
            }
        end
    end
    return rows
end

function R.Refresh(reason)
    TDDUP.StateHub = resolve("WolfBond.FamilyStateHub") or TDDUP.StateHub
    TDDUP.Spouse = resolve("WolfBond.BondIdentity") or resolve("TDDUP.MoodArc") or TDDUP.Spouse
    TDDUP.PublicImplied = resolve("WolfBondIntimacyAssets_B42") or TDDUP.PublicImplied
    TDDUP.Pregnancy = resolve("WolfBondPregnancyCore") or TDDUP.Pregnancy
    TDDUP.ChildCare = resolve("WolfBondChildhood") or resolve("WolfBondBabyCare") or TDDUP.ChildCare
    TDDUP.Chatterbox = resolve("WolfBond.ChatterFramework") or TDDUP.Chatterbox
    TDDUP.Hygiene = resolve("WolfBondHygieneCore") or TDDUP.Hygiene
    TDDUP.MoodlesEffects = resolve("WolfBond.FamilyEmotionHub") or resolve("WolfBond.Effects") or TDDUP.MoodlesEffects
    TDDUP.Relationship = resolve("WolfBondRelationship") or TDDUP.Relationship
    TDDUP.VisualMorph = TDDUP.VisualMorph or {}
    TDDUP.VisualMorph.Pregnancy = resolve("WolfBondPregnancyMorphBridge") or TDDUP.VisualMorph.Pregnancy
    TDDUP.VisualMorph.Child = resolve("WolfBondChildhood.ChildMorph") or TDDUP.VisualMorph.Child
    TDDUP.BodyVisual = TDDUP.VisualMorph
    TDDUP.PrivateAdult = resolve("WolfBondPrivatePlatform") or resolve("WolfBondIntimacy") or TDDUP.PrivateAdult

    R.lastStatus = R.GetStatus()
    R.lastRefreshReason = tostring(reason or "manual")
    return R.lastStatus
end

function R.PrintStatus()
    local rows = R.Refresh("PrintStatus")
    print("===== TDDUP Framework Registry " .. tostring(R.VERSION) .. " =====")
    for i = 1, #rows do
        local row = rows[i]
        local state = row.ready and "ready" or (row.optionalFramework and "optional" or "missing")
        local present = table.concat(row.present or {}, ", ")
        local missing = table.concat(row.missing or {}, ", ")
        local optional = table.concat(row.optionalPresent or {}, ", ")
        print(tostring(row.id) .. " [" .. tostring(row.label) .. "] state=" .. state
            .. " present={" .. present .. "} missing={" .. missing .. "} optionalPresent={" .. optional .. "}")
    end
    print("aliases=TDDUP.StateHub, TDDUP.Spouse, TDDUP.Pregnancy, TDDUP.ChildCare, TDDUP.Chatterbox, TDDUP.Hygiene, TDDUP.MoodlesEffects, TDDUP.Relationship, TDDUP.BodyVisual, TDDUP.PrivateAdult")
    print("===== End TDDUP Framework Registry =====")
    return rows
end

function TDDUP_PrintFrameworkStatus()
    return R.PrintStatus()
end

function TTDUP_PrintFrameworkStatus()
    return TDDUP_PrintFrameworkStatus()
end

R.Refresh("moduleLoad")

return R
