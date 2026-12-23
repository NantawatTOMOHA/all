-- M2.3 canonical child proportions.
-- HF67C/HF67B finalScale owns HEIGHT.
-- This file owns only bone PROPORTIONS.

TDDUPMorphBoneShaper = TDDUPMorphBoneShaper or {}
local S = TDDUPMorphBoneShaper

S.VERSION = "0.5-m2.7-age-weighted-child-shape"
S._pending = S._pending or setmetatable({}, { __mode="k" })
S._tickFn = S._tickFn or nil

-- HF67C1 owns whole-character height. Bone shaping is only relative silhouette.
--
-- M2.4 used one fixed 0.25 blend at every age. That was safe but visually too
-- neutral: the child often read as a uniformly scaled adult.
--
-- M2.7 uses an AGE-WEIGHTED blend. Young children receive a clearly stronger
-- head/limb/torso silhouette; the effect fades continuously toward adult.
-- Height values and HF67C1 finalScale are untouched.

S.SHAPE_MULTIPLIER = tonumber(S.SHAPE_MULTIPLIER) or 1.0

local AGE_STRENGTH = {
    [3]=0.45, [4]=0.44, [5]=0.43, [6]=0.42,
    [7]=0.40, [8]=0.38, [9]=0.36, [10]=0.33,
    [11]=0.30, [12]=0.27, [13]=0.24, [14]=0.20,
    [15]=0.15, [16]=0.10, [17]=0.05, [18]=0.00,
}

local function clamp(v, lo, hi)
    v = tonumber(v) or lo
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function ageStrength(profile)
    local age = math.max(3, math.min(18, math.floor(tonumber(profile and profile.approxAgeYears) or 18)))
    local base = AGE_STRENGTH[age] or 0.0
    return clamp(base * S.SHAPE_MULTIPLIER, 0.0, 1.0), age
end

local function shapedScale(groupIndex, raw, strength)
    raw = tonumber(raw) or 1.0
    strength = tonumber(strength) or 0.0

    -- Children need a more obvious head-to-body cue than M2.4 supplied.
    -- Group 1 is the canonical head group.
    if groupIndex == 1 then
        strength = math.min(0.75, strength * 1.50)
    end

    return 1.0 + ((raw - 1.0) * strength)
end

function S.SetShapeStrength(value)
    -- Compatibility command now acts as a multiplier over the age curve.
    -- 1.0 = M2.7 default age curve, 0.75 = fuller/subtler, 1.25 = stronger.
    S.SHAPE_MULTIPLIER = clamp(value, 0.0, 2.0)
    print("[TDDUPGrowthMorph Bones M2.7] shapeMultiplier="
        .. tostring(S.SHAPE_MULTIPLIER))
    return S.SHAPE_MULTIPLIER
end

function S.GetShapeStrength()
    return S.SHAPE_MULTIPLIER
end

local GROUPS = {
    {6,5},
    {2,3,4},
    {7,8,9},
    {13,14,15},
    {20,21},
    {24,25},
    {10,11,12},
    {16,17,18},
    {22,23},
    {26,27},
}

local PELVIS_BLEND = {
    {ordinal=3, groupIndex=2},
    {ordinal=4, groupIndex=2},
    {ordinal=20, groupIndex=5},
    {ordinal=24, groupIndex=6},
}

local VERIFY_DELAYS = {12,24,45,75,120}

local function fn(name)
    local f = rawget(_G, name)
    return type(f)=="function" and f or nil
end

local function call(name,...)
    local f=fn(name)
    if not f then return false,nil,"missing:"..tostring(name) end
    local ok,a,b,c=pcall(f,...)
    if not ok then return false,nil,tostring(a) end
    return true,a,b,c
end

local function ready()
    local f=fn("TDDUPRenderMorphAvailable")
    if not f then return false end
    local ok,v=pcall(f)
    return ok and v==true
end

local function count(name,actor)
    local ok,v=call(name,actor)
    if not ok then return 0 end
    return tonumber(tostring(v or 0)) or 0
end

local function pelvisScale(profile)
    local idx=tonumber(profile and profile.pelvisIdx) or 3
    if idx==1 then return 0.85 end
    if idx==2 then return 0.93 end
    if idx==4 then return 1.07 end
    if idx==5 then return 1.15 end
    return 1.0
end

local function pendingCount()
    local n=0
    for _ in pairs(S._pending) do n=n+1 end
    return n
end

local function stopIfIdle()
    if pendingCount()~=0 then return end
    if S._tickFn and Events and Events.OnTick then
        pcall(function() Events.OnTick.Remove(S._tickFn) end)
    end
    S._tickFn=nil
end

local function rawApply(actor,profile,reason)
    if not actor or type(profile)~="table" then
        return false,"bad_args"
    end

    if not ready() then
        return false,"render_morph_backend_not_ready"
    end

    -- Bone state only. Height registry is separate.
    call("TDDUPRenderMorphClear",actor)

    local writes=0
    local scales=profile.scales or {}
    local strength, profileAge = ageStrength(profile)

    for gi,ordinals in ipairs(GROUPS) do
        local scale=shapedScale(gi, scales[gi], strength)

        for _,ordinal in ipairs(ordinals) do
            local ok,changed=
                call("TDDUPRenderMorphSetBoneOrdinal",actor,ordinal,scale)

            if ok and changed==true then
                writes=writes+1
            end
        end
    end

    local rawPelvis=pelvisScale(profile)
    local pScale=1.0 + ((rawPelvis - 1.0) * strength)

    if math.abs(pScale-1.0)>0.0001 then
        for _,entry in ipairs(PELVIS_BLEND) do
            local base=shapedScale(entry.groupIndex, scales[entry.groupIndex], strength)

            local ok,changed=
                call(
                    "TDDUPRenderMorphSetBoneOrdinal",
                    actor,
                    entry.ordinal,
                    base*pScale)

            if ok and changed==true then
                writes=writes+1
            end
        end
    end

    call("TDDUPRenderMorphReapply",actor)

    local desired=
        count("TDDUPRenderMorphDesiredBoneCount",actor)

    local applied=
        count("TDDUPRenderMorphLastAppliedBoneCount",actor)

    print("[TDDUPGrowthMorph Bones M2.3] queued"
        .. " actor=" .. tostring(actor)
        .. " profile=" .. tostring(profile.id)
        .. " age=" .. tostring(profile.approxAgeYears)
        .. " writes=" .. tostring(writes)
        .. " desiredBones=" .. tostring(desired)
        .. " appliedBonesNow=" .. tostring(applied)
        .. " heightOwner=HF67C-finalScale"
        .. " uniformLane=false"
        .. " shapeStrength=" .. tostring(strength)
        .. " shapeMultiplier=" .. tostring(S.SHAPE_MULTIPLIER)
        .. " reason=" .. tostring(reason))

    return writes>0,{
        writes=writes,
        desiredBones=desired,
        appliedBones=applied
    }
end

local function ensureVerifier()
    if S._tickFn or not (Events and Events.OnTick) then
        return
    end

    S._tickFn=function()
        local remove={}

        for actor,state in pairs(S._pending) do
            state.ticks=(state.ticks or 1)-1

            if state.ticks<=0 then
                local desired=
                    count("TDDUPRenderMorphDesiredBoneCount",actor)

                local applied=
                    count("TDDUPRenderMorphLastAppliedBoneCount",actor)

                if desired>0 and applied>=desired then
                    print("[TDDUPGrowthMorph Bones M2.3] verified"
                        .. " actor=" .. tostring(actor)
                        .. " profile=" .. tostring(state.profile and state.profile.id)
                        .. " desiredBones=" .. tostring(desired)
                        .. " appliedBones=" .. tostring(applied))

                    remove[#remove+1]=actor

                else
                    state.attempt=(state.attempt or 0)+1

                    if state.attempt>#VERIFY_DELAYS then
                        remove[#remove+1]=actor

                    else
                        if desired<=0 then
                            rawApply(
                                actor,
                                state.profile,
                                "finite_retry_"..tostring(state.attempt))
                        else
                            call("TDDUPRenderMorphReapply",actor)
                        end

                        state.ticks=
                            VERIFY_DELAYS[state.attempt] or 60
                    end
                end
            end
        end

        for _,actor in ipairs(remove) do
            S._pending[actor]=nil
        end

        stopIfIdle()
    end

    Events.OnTick.Add(S._tickFn)
end

function S.Apply(actor,profile,reason)
    local age=
        tonumber(profile and profile.approxAgeYears) or 18

    if age>=18 then
        return S.Clear(actor,reason or "adult")
    end

    local ok,detail=
        rawApply(actor,profile,reason or "apply")

    if ok then
        S._pending[actor]={
            profile=profile,
            attempt=0,
            ticks=VERIFY_DELAYS[1]
        }

        ensureVerifier()
    end

    return ok,detail
end

function S.Clear(actor,reason)
    if not actor then return false,"actor_missing" end

    S._pending[actor]=nil

    if not ready() then
        return false,"render_morph_backend_not_ready"
    end

    local ok,result,why=
        call("TDDUPRenderMorphClear",actor)

    print("[TDDUPGrowthMorph Bones M2.3] clear"
        .. " actor=" .. tostring(actor)
        .. " ok=" .. tostring(ok and result==true)
        .. " heightPreserved=true"
        .. " reason=" .. tostring(reason))

    stopIfIdle()

    return ok and result==true,tostring(why or "")
end

function S.Status(actor)
    return {
        version=S.VERSION,
        ready=ready(),
        desiredBones=
            count("TDDUPRenderMorphDesiredBoneCount",actor),
        appliedBones=
            count("TDDUPRenderMorphLastAppliedBoneCount",actor),
        uniformLane=false,
        heightOwner="HF67C1-finalScale",
        shapeMultiplier=S.SHAPE_MULTIPLIER,
    }
end

print("[TDDUPGrowthMorph Bones M2.3] loaded " .. S.VERSION
    .. " canonicalBones=25"
    .. " failClosed=true"
    .. " uniformLane=false"
    .. " shapeStrength=" .. tostring(strength)
        .. " shapeMultiplier=" .. tostring(S.SHAPE_MULTIPLIER))

return S
