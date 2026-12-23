-- HF67G3G migration guard: integrated into TDDUPMarriageCompanion.
local function _TDDUPIntegratedModActive(id)
    if not getActivatedMods then return false end
    local ok, mods = pcall(getActivatedMods)
    if not ok or not mods or not mods.contains then return false end
    local okHas, has = pcall(function() return mods:contains(id) end)
    return okHas and has == true
end
if _TDDUPIntegratedModActive("TDDUPGrowthMorph") then
    print("[TDDUP HF67G3G] standalone TDDUPGrowthMorph is still enabled; "
        .. "integrated GrowthMorph client owner will defer to standalone for this run. "
        .. "Disable/delete the standalone module before release use.")
    return
end

local ok, Morph = pcall(require, "TDDUPGrowthMorph/TDDUPMorph_API")
if not ok then
    print("[TDDUPGrowthMorph] boot failed " .. tostring(Morph))
    return
end

local HANDOFF_VERSION = "0.2.7-m2.7-hf67c1-age-weighted-proportions"
local legacy = {
    installed = false,
    childMorph = nil,
    childMorphApply = nil,
    childMorphApplyFromRecord = nil,
    childMorphClear = nil,
    g3ApplyVerified = nil,
    g3ApplyUniform = nil,
}

local function safe(fn, fallback)
    local okCall, a, b, c = pcall(fn)
    if okCall then
        if a ~= nil then return a, b, c end
        return fallback, b, c
    end
    return fallback, tostring(a)
end

local function modData(actor)
    if not actor or not actor.getModData then return nil end
    return safe(function() return actor:getModData() end, nil)
end

local function actorAge(actor, record)
    local age = record and (record.ageYears or record.debugAgeYears) or nil
    local md = modData(actor)
    local rec = md and md.WolfBondChildhood or nil
    if age == nil and rec then
        age = rec.ageYears or rec.debugAgeYears
    end
    if age == nil and WolfBondChildhood and type(WolfBondChildhood.CalculateAge) == "function" and rec then
        age = safe(function() return WolfBondChildhood.CalculateAge(rec) end, nil)
    end
    age = math.floor(tonumber(age) or 3)
    if age < 3 then age = 3 end
    if age > 18 then age = 18 end
    return age
end

local function actorName(actor)
    if not actor then return "nil" end
    return safe(function()
        local f = actor:getFullName()
        if f and f ~= "" then return tostring(f) end
        return tostring(actor:getUsername() or "child")
    end, tostring(actor))
end

local function clearLegacyRenderState(actor, reason)
    if not actor then return false, "actor_missing" end

    -- Stop the old finite verifier before it can re-assert the HF67F bone profile.
    local C = legacy.childMorph or (WolfBondChildhood and WolfBondChildhood.ChildMorph) or nil
    if C then
        if C._verifyTickFn and Events and Events.OnTick then
            pcall(function() Events.OnTick.Remove(C._verifyTickFn) end)
            C._verifyTickFn = nil
        end
        C._verifyPending = {}
    end

    local callOk, cleared, why = true, true, "no_legacy_clear"
    if type(legacy.childMorphClear) == "function" then
        callOk, cleared, why = pcall(legacy.childMorphClear, actor)
        if not callOk then
            why = tostring(cleared)
            cleared = false
        end
    else
        -- Direct bridge fallback only if the old ChildMorph clear function was
        -- not captured. This clears stale bone/uniform state, not new height.
        local R = rawget(_G, "TDDUPRenderMorphClear")
        if type(R) == "function" then
            local okR, result = pcall(R, actor)
            callOk = okR
            cleared = okR and result == true
            why = okR and "direct_render_morph_clear" or tostring(result)
        end
    end

    local md = modData(actor)
    if md then
        md.TDDUPHF67G3UniformChild = nil
        md.TDDUPHF67G3CMorphOwner = "TDDUPGrowthMorph"
        md.TDDUPHF67G3CMorphVersion = HANDOFF_VERSION
        md.TDDUPGrowthMorphLegacyCleared = true
    end

    print("[TDDUPGrowthMorph] legacy visual owner cleared"
        .. " actor=" .. actorName(actor)
        .. " callOk=" .. tostring(callOk)
        .. " cleared=" .. tostring(cleared)
        .. " why=" .. tostring(why)
        .. " reason=" .. tostring(reason))

    return callOk and cleared == true, why
end

local function delegateGrowth(actor, age, reason)
    if not actor then return false, "actor_missing" end
    age = actorAge(actor, { ageYears = age })

    local backendReady, backendId = Morph.IsBackendAvailable()

    if backendReady ~= true
            or tostring(backendId) ~= "TDDUPModelBridge" then

        print("[TDDUPGrowthMorph] FAIL-CLOSED backend not ready"
            .. " actor=" .. actorName(actor)
            .. " age=" .. tostring(age)
            .. " backend=" .. tostring(backendId)
            .. " reason=" .. tostring(reason)
            .. " legacyVisualPreserved=true")

        if type(legacy.childMorphApply) == "function" then
            local okLegacy, result, why =
                pcall(
                    legacy.childMorphApply,
                    actor,
                    age,
                    tostring(reason or "delegate")
                        .. "_backend_not_ready")

            if okLegacy then
                return result == true, why
            end
        end

        return false, "height_backend_not_ready"
    end

    -- Only remove legacy visual ownership after Java height is confirmed live.
    clearLegacyRenderState(actor, reason or "delegate")

    local okApply, detail = Morph.ApplyGrowthAge(actor, age)
    local provider = Morph.GetActiveProvider(actor)
    local status = Morph.GetStatus(actor)

    local md = modData(actor)
    if md then
        md.TDDUPMorphHandoff = {
            version = HANDOFF_VERSION,
            ageYears = age,
            provider = tostring(provider),
            reason = tostring(reason or "delegate"),
            applied = okApply == true,
        }
    end

    print("[TDDUPGrowthMorph] legacy->provider handoff"
        .. " actor=" .. actorName(actor)
        .. " age=" .. tostring(age)
        .. " provider=" .. tostring(provider)
        .. " ok=" .. tostring(okApply)
        .. " providerStatus=" .. tostring(status and status.providerStatus)
        .. " reason=" .. tostring(reason))

    return okApply == true, okApply and "tddup_growthmorph_hf67b_height_queued" or tostring(detail)
end

local function installLegacyHandoff()
    if legacy.installed then return true end

    local C = WolfBondChildhood and WolfBondChildhood.ChildMorph or nil
    if not C or type(C.Apply) ~= "function" then
        return false
    end

    legacy.childMorph = C
    legacy.childMorphApply = C.Apply
    legacy.childMorphApplyFromRecord = C.ApplyFromRecord
    legacy.childMorphClear = C.Clear

    C._TDDUPGrowthMorphLegacyApply = legacy.childMorphApply
    C._TDDUPGrowthMorphLegacyClear = legacy.childMorphClear

    C.Apply = function(actor, age, reason)
        return delegateGrowth(actor, age or actorAge(actor), reason or "legacy_ChildMorph.Apply")
    end

    C.ApplyFromRecord = function(actor, record, reason)
        return delegateGrowth(actor, actorAge(actor, record), reason or "legacy_ChildMorph.ApplyFromRecord")
    end

    C.Clear = function(actor)
        clearLegacyRenderState(actor, "legacy_ChildMorph.Clear")
        return Morph.ClearGrowthProfile(actor)
    end

    -- Old provider diagnostics must not pretend 25 HF67 bones still own visuals.
    C.ProviderStatus = function(actor)
        local s = Morph.GetStatus(actor)
        return {
            provider = s and s.provider or "fallback",
            backend = "TDDUPGrowthMorph",
            desiredRenderBones = 0,
            actualAppliedBones = 0,
            boneProfile = false,
            heightOnly = true,
            providerStatus = s and s.providerStatus or nil,
        }
    end

    C.VERSION = "0.9-m2.1-growthmorph-delegate"
    C.__TDDUPGrowthMorphInstalled = true

    local G = WolfBond and WolfBond.HF67G3Child or nil
    if G then
        legacy.g3ApplyVerified = G.ApplyVerifiedChildGrowth
        legacy.g3ApplyUniform = G.ApplyUniformChildScale

        G.ApplyVerifiedChildGrowth = function(actor, age, reason)
            return delegateGrowth(actor, age or actorAge(actor), reason or "HF67G3.ApplyVerifiedChildGrowth")
        end

        -- Compatibility name retained because HF67G1 direct child creation calls it.
        G.ApplyUniformChildScale = function(actor, age, reason)
            return delegateGrowth(actor, age or actorAge(actor), reason or "HF67G3.ApplyUniformChildScale")
        end
    end

    legacy.installed = true
    print("[TDDUPGrowthMorph] AUTO HANDOFF installed"
        .. " version=" .. HANDOFF_VERSION
        .. " ChildMorph.Apply=delegated"
        .. " HF67G3=" .. tostring(G ~= nil)
        .. " legacyBoneOwner=false"
        .. " javaFinalScaleOwner=true")
    return true
end

local function knownChildren()
    local out, seen = {}, {}
    local function add(actor)
        if actor and not seen[actor] then
            seen[actor] = true
            out[#out + 1] = actor
        end
    end

    -- Highest-confidence source: the actor that most recently completed
    -- a successful GrowthMorph apply in this Lua environment.
    if Morph and type(Morph.GetLastActor) == "function" then
        add(Morph.GetLastActor())
    end

    local C = WolfBondChildhood or {}
    add(C.P35JPartyStyleChildCreatorAdoptionProbe and C.P35JPartyStyleChildCreatorAdoptionProbe.lastActor)
    add(C.P35D2ForceAdoptWrappedBaby and C.P35D2ForceAdoptWrappedBaby.lastActor)
    add(C.HF67GFamilyRecovery and C.HF67GFamilyRecovery.lastActor)

    -- Transitional save recovery only. Never enumerate IsoPlayer.players directly.
    if WolfCompanion and type(WolfCompanion.members) == "table" then
        for i = 1, #WolfCompanion.members do
            local actor = WolfCompanion.members[i]
            local md = modData(actor)
            if md and (
                md.WolfBondFamilyRole == "child"
                or md.WolfBondChildID ~= nil
                or md.WolfBondChildId ~= nil
                or md.WolfBondP35JPartyStyleChild == true
            ) then
                add(actor)
            end
        end
    end

    return out
end

local function isLiveChildCandidate(actor)
    if not actor or not actor.getModData then return false end
    local md = modData(actor)
    if not md then return false end

    local child =
        md.WolfBondFamilyRole == "child"
        or md.familyRole == "child"
        or md.WolfBondChildActor == true
        or md.WolfBondDescendant == true
        or md.WolfBondP35JPartyStyleChild == true
        or md.WolfBondChildID ~= nil
        or md.WolfBondChildId ~= nil
        or md.TDDUPHF67GAutoChild == true

    if not child then return false end

    -- A removed/recycled actor should not win only because a stale Lua pointer remains.
    if actor.getSquare then
        local okSq, sq = pcall(function() return actor:getSquare() end)
        if okSq and sq == nil then
            return false
        end
    end

    return true
end

local function resolveLiveChild()
    -- First prefer the actor that actually completed a successful GrowthMorph apply.
    if Morph and type(Morph.GetLastActor) == "function" then
        local actor = Morph.GetLastActor()
        if isLiveChildCandidate(actor) then
            return actor, "GrowthMorph.lastActor"
        end
    end

    local C = WolfBondChildhood or {}
    local probes = {
        { C.P35JPartyStyleChildCreatorAdoptionProbe and C.P35JPartyStyleChildCreatorAdoptionProbe.lastActor, "P35J.lastActor" },
        { C.P35D2ForceAdoptWrappedBaby and C.P35D2ForceAdoptWrappedBaby.lastActor, "P35D2.lastActor" },
        { C.P35DChildIsoPlayerLaneShellRetirement and C.P35DChildIsoPlayerLaneShellRetirement.activeChildActor, "P35D.activeChildActor" },
        { C.HF67GFamilyRecovery and C.HF67GFamilyRecovery.lastActor, "HF67GFamilyRecovery.lastActor" },
    }

    for _, row in ipairs(probes) do
        if isLiveChildCandidate(row[1]) then
            return row[1], row[2]
        end
    end

    -- Safe B42 local-slot scan only; never enumerate IsoPlayer.players.
    if getSpecificPlayer then
        for i = 0, 3 do
            local okP, actor = pcall(function() return getSpecificPlayer(i) end)
            if okP and isLiveChildCandidate(actor) then
                return actor, "getSpecificPlayer." .. tostring(i)
            end
        end
    end

    if WolfCompanion and type(WolfCompanion.members) == "table" then
        for i = 1, #WolfCompanion.members do
            local actor = WolfCompanion.members[i]
            if isLiveChildCandidate(actor) then
                return actor, "WolfCompanion.members." .. tostring(i)
            end
        end
    end

    return nil, "no_live_child_candidate"
end

function TDDUP_Morph_ResolveChild()
    local actor, source = resolveLiveChild()
    print("[TDDUPGrowthMorph] RESOLVE CHILD"
        .. " actor=" .. tostring(actor)
        .. " source=" .. tostring(source))
    return actor, source
end

local lifecycleRawSetChildAge = nil

local function updateExistingChildAgeRecord(actor, age, query)
    if not actor then return false, "actor_missing", nil end

    local amd = modData(actor)
    if not amd then return false, "actor_moddata_missing", nil end

    local record = nil
    local profile = nil
    local recordSource = nil

    -- Prefer the child's own live record. This is the record GrowthMorph and
    -- childhood communication already read from after P35J/P35L creation.
    if type(amd.WolfBondChildhood) == "table" then
        record = amd.WolfBondChildhood
        recordSource = "actor.WolfBondChildhood"
    elseif type(amd.WolfBondChildRecord) == "table" then
        record = amd.WolfBondChildRecord
        recordSource = "actor.WolfBondChildRecord"
    end

    -- Best-effort sync to the persistent child-profile item if one can still
    -- be found. Failure here must not re-enter newborn conversion.
    local D = TDDUP and TDDUP.HF67LifecycleDebug or nil
    local carrier = nil
    if D and type(D.ResolveCarrier) == "function" then
        local okCarrier, resolved =
            pcall(function() return D.ResolveCarrier(query) end)
        if okCarrier then carrier = resolved end
    end

    local childId =
        amd.WolfBondChildID
        or amd.WolfBondChildId
        or (record and record.childId)

    if carrier
        and childId
        and WolfBondChildhood
        and type(WolfBondChildhood.FindChildProfileById) == "function" then

        local okFind, foundProfile, foundRecord =
            pcall(function()
                return WolfBondChildhood.FindChildProfileById(carrier, childId)
            end)

        if okFind and foundRecord then
            profile = foundProfile
            record = foundRecord
            recordSource = "FindChildProfileById"
        end
    end

    if type(record) ~= "table" then
        -- We still have a valid live child actor, so do not call the newborn
        -- creation route. Store a minimal child age record on the actor.
        record = {
            childId = childId,
            name = actorName(actor),
            convertedToProfile = true,
        }
        recordSource = "actor_minimal_recovery_record"
    end

    age = math.max(3, math.min(18, math.floor(tonumber(age) or 3)))

    record.debugAgeYears = age
    record.ageYears = age
    record.debugAgeSource = "tdddup_growthmorph_m26_existing_child"

    if WolfBondChildhood and type(WolfBondChildhood.UpdateRecordAging) == "function" then
        pcall(function() WolfBondChildhood.UpdateRecordAging(record) end)
    end

    if WolfBondChildhood
        and WolfBondChildhood.AgeStages
        and type(WolfBondChildhood.AgeStages.ApplyToRecord) == "function" then
        pcall(function() WolfBondChildhood.AgeStages.ApplyToRecord(record) end)
    end

    if profile and profile.setName then
        pcall(function()
            profile:setName(
                tostring(record.name or actorName(actor) or "Child")
                .. " - "
                .. tostring(record.stage or ("age" .. tostring(age))))
        end)
    end

    -- Keep the live actor authoritative for childhood systems.
    amd.WolfBondChildhood = record
    amd.WolfBondChildRecord = record
    if record.childId ~= nil then
        amd.WolfBondChildID = record.childId
        amd.WolfBondChildId = record.childId
    end
    amd.WolfBondFamilyRole = "child"
    amd.WolfBondDescendant = true
    amd.WolfBondNoAdultContent = true
    amd.TDDUPGrowthMorphDebugAge = age
    amd.TDDUPGrowthMorphDebugAgeSource = HANDOFF_VERSION

    return true, recordSource, record
end

local function installLifecycleAgeBridge()
    local D = TDDUP and TDDUP.HF67LifecycleDebug or nil
    if not D or type(D.SetChildAge) ~= "function" then return false end
    if D.__TDDUPGrowthMorphM26Wrapped == true then return true end

    -- If M2.5 already wrapped this function in the same Lua environment,
    -- recover the original raw lifecycle function rather than stacking wrappers.
    if D.__TDDUPGrowthMorphM25Wrapped == true and lifecycleRawSetChildAge == nil then
        -- We cannot recover M2.5's local upvalue, so use the current function only
        -- as the no-live-child fallback. Existing child ages bypass it entirely.
        lifecycleRawSetChildAge = D.SetChildAge
    else
        lifecycleRawSetChildAge = D.SetChildAge
    end

    D.SetChildAge = function(age, query)
        age = math.max(3, math.min(18, math.floor(tonumber(age) or 3)))

        -- M2.6 FIX:
        -- If a real child actor already exists, NEVER call the newborn birthday
        -- route first. M2.5 did that and the old lifecycle code failed with
        -- no_family_newborn_for_birthday even while GrowthMorph knew the child.
        local actor, source = resolveLiveChild()

        if actor then
            local recordOk, recordSource, record =
                updateExistingChildAgeRecord(actor, age, query)

            local morphOk, morphWhy =
                delegateGrowth(
                    actor,
                    age,
                    "hf67_lifecycle_debug_m26_existing_child_direct")

            local adultSummary = nil
            if age >= 18
                and record
                and WolfBondChildhood
                and WolfBondChildhood.AdultHandoff
                and type(WolfBondChildhood.AdultHandoff.BuildSummary) == "function" then
                local okSummary, summary =
                    pcall(function()
                        return WolfBondChildhood.AdultHandoff.BuildSummary(record)
                    end)
                if okSummary then adultSummary = summary end
            end

            local result = {
                age = age,
                stage = record and record.stage or ("age" .. tostring(age)),
                actor = actor,
                actorSource = source,
                record = record,
                recordSource = recordSource,
                recordOk = recordOk == true,
                morphOk = morphOk == true,
                morphWhy = morphWhy,
                adultSummary = adultSummary,
                existingChildDirect = true,
            }

            print("[TDDUPGrowthMorph] LIFECYCLE AGE DIRECT"
                .. " age=" .. tostring(age)
                .. " actor=" .. tostring(actor)
                .. " source=" .. tostring(source)
                .. " recordOk=" .. tostring(recordOk)
                .. " recordSource=" .. tostring(recordSource)
                .. " stage=" .. tostring(result.stage)
                .. " morphOk=" .. tostring(morphOk)
                .. " newbornRoute=false")

            return recordOk == true and morphOk == true, result
        end

        -- No child actor exists yet: only then is the legacy newborn conversion
        -- path appropriate.
        local okRaw, result =
            lifecycleRawSetChildAge(age, query)

        print("[TDDUPGrowthMorph] LIFECYCLE AGE NEWBORN FALLBACK"
            .. " age=" .. tostring(age)
            .. " rawOk=" .. tostring(okRaw)
            .. " result=" .. tostring(result)
            .. " liveChild=false")

        return okRaw, result
    end

    D.__TDDUPGrowthMorphM25Wrapped = nil
    D.__TDDUPGrowthMorphM26Wrapped = true

    print("[TDDUPGrowthMorph] lifecycle SetChildAge direct-existing-child bridge installed"
        .. " version=" .. HANDOFF_VERSION
        .. " existingChildBypassesNewborn=true")
    return true
end

local function handoffExisting(reason)
    installLegacyHandoff()
    local n = 0
    for _, actor in ipairs(knownChildren()) do
        local okApply = delegateGrowth(actor, actorAge(actor), reason or "existing_child_handoff")
        if okApply then n = n + 1 end
    end
    if n > 0 then
        print("[TDDUPGrowthMorph] existing child handoff count=" .. tostring(n)
            .. " reason=" .. tostring(reason))
    end
    return n
end

-- Finite boot/hydration scan only. This is NOT a render-scale maintenance tick;
-- HF67B Java owns finalScale every render pass after registration.
local scanTicks = 0
local scanHook = nil
local function startFiniteHandoffScan()
    if scanHook or not (Events and Events.OnTick) then return end
    scanHook = function()
        scanTicks = scanTicks + 1
        if scanTicks % 30 ~= 0 then return end

        installLegacyHandoff()
        installLifecycleAgeBridge()
        handoffExisting("finite_boot_scan_" .. tostring(scanTicks))

        if scanTicks >= 600 then
            Events.OnTick.Remove(scanHook)
            scanHook = nil
            print("[TDDUPGrowthMorph] finite handoff scan complete"
                .. " ticks=" .. tostring(scanTicks)
                .. " javaRenderPersistence=true")
        end
    end
    Events.OnTick.Add(scanHook)
end

function TDDUP_Morph_TestAge3(actor)
    if not legacy.installed then installLegacyHandoff() end
    if not actor then
        local kids = knownChildren()
        actor = kids[1]
    end
    if not actor then
        print("[TDDUPGrowthMorph] TEST AGE3 no child actor resolved")
        return false
    end
    return delegateGrowth(actor, 3, "console_test_age3")
end

function TDDUP_Morph_TestNormal(actor)
    if not legacy.installed then installLegacyHandoff() end
    if not actor then
        local kids = knownChildren()
        actor = kids[1]
    end
    if not actor then
        print("[TDDUPGrowthMorph] TEST NORMAL no child actor resolved")
        return false
    end
    clearLegacyRenderState(actor, "console_test_normal")
    return Morph.ClearGrowthProfile(actor)
end


function TDDUP_Morph_ProportionsOff(actor)
    if not actor then
        local kids=knownChildren()
        actor=kids[1]
    end

    if not actor then
        return false,"no_child"
    end

    local ok,detail=
        Morph.SetProportionsEnabled(actor,false)

    print("[TDDUPGrowthMorph] PROPORTIONS OFF"
        .. " actor=" .. tostring(actor)
        .. " ok=" .. tostring(ok)
        .. " heightPreserved=true")

    return ok,detail
end

function TDDUP_Morph_ProportionsOn(actor)
    if not actor then
        local kids=knownChildren()
        actor=kids[1]
    end

    if not actor then
        return false,"no_child"
    end

    local ok,detail=
        Morph.SetProportionsEnabled(actor,true)

    print("[TDDUPGrowthMorph] PROPORTIONS ON"
        .. " actor=" .. tostring(actor)
        .. " ok=" .. tostring(ok)
        .. " heightPreserved=true")

    return ok,detail
end

function TDDUP_Morph_TestAge(actor, age)
    -- Friendly forms:
    --   TDDUP_Morph_TestAge(7)
    --   TDDUP_Morph_TestAge(nil, 7)
    --   TDDUP_Morph_TestAge(actor, 7)
    if age == nil and (type(actor) == "number" or type(actor) == "string") then
        age = tonumber(actor)
        actor = nil
    end

    if not actor then
        actor = select(1, resolveLiveChild())
    end

    if not actor then
        print("[TDDUPGrowthMorph] TEST AGE no live child actor resolved"
            .. " requestedAge=" .. tostring(age))
        return false, "no_live_child_actor"
    end

    age = math.max(3, math.min(18, math.floor(tonumber(age) or 3)))

    print("[TDDUPGrowthMorph] TEST AGE resolved"
        .. " actor=" .. tostring(actor)
        .. " requestedAge=" .. tostring(age))

    return delegateGrowth(
        actor,
        age,
        "console_test_age_" .. tostring(age))
end

function TDDUP_Morph_SetShapeStrength(value, actor)
    local Shaper = TDDUPMorphBoneShaper
    if not Shaper or type(Shaper.SetShapeStrength) ~= "function" then
        print("[TDDUPGrowthMorph] SHAPE STRENGTH unavailable")
        return false
    end

    local strength = Shaper.SetShapeStrength(value)

    if not actor then
        local kids = knownChildren()
        actor = kids[1]
    end

    if actor then
        Morph.SetProportionsEnabled(actor, true)
    end

    print("[TDDUPGrowthMorph] SHAPE STRENGTH applied"
        .. " value=" .. tostring(strength)
        .. " actor=" .. tostring(actor)
        .. " heightUnchanged=true")

    return true, strength
end

function TDDUP_Morph_Status(actor)
    if not actor then
        local kids = knownChildren()
        actor = kids[1]
    end
    local s = Morph.GetStatus(actor)
    print("[TDDUPGrowthMorph] STATUS"
        .. " version=" .. tostring(s.version)
        .. " handoffVersion=" .. HANDOFF_VERSION
        .. " handoffInstalled=" .. tostring(legacy.installed)
        .. " actor=" .. tostring(actor)
        .. " provider=" .. tostring(s.provider)
        .. " profile=" .. tostring(s.profileId)
        .. " age=" .. tostring(s.ageYears)
        .. " providerStatus=" .. tostring(s.providerStatus))
    return s
end

local function boot()
    installLegacyHandoff()
    installLifecycleAgeBridge()
    handoffExisting("OnGameStart")
    startFiniteHandoffScan()
end

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(boot)
end

-- Client files load after the MarriageCompanion child modules in the intended
-- Workshop stack, so install immediately too.
installLegacyHandoff()
installLifecycleAgeBridge()
startFiniteHandoffScan()

print("[TDDUPGrowthMorph] loaded " .. tostring(Morph.VERSION)
    .. " milestone=height-only-finalscale-java"
    .. " boneProportions=true"
    .. " autoChildHandoff=true")

print("[TDDUPGrowthMorph] M2.1 javaRenderPersistence=true"
    .. " luaReapplyTick=false"
    .. " legacyChildMorphDelegated=true"
    .. " failClosed=true"
    .. " ageHeight=true"
    .. " ageProportions=true")
