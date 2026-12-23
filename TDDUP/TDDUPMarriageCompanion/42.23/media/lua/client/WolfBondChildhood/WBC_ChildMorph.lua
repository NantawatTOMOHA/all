-- TDDUP HF67 minimal child morph owner.
-- Uses the actor-specific TDDUP Java render bridge; no TrueModelZ/MMZ dependency and no per-frame Lua loop.

pcall(require, "WolfBondChildhood/WBC_Core")
local okPresets, Presets = pcall(require, "WolfBondChildhood/WBC_GrowthPresets")
local okRender, Render = pcall(require, "WolfBond/TDDUP_RenderMorphBridge_HF67")
if not okRender then Render = TDDUPRenderMorphBridge end

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.ChildMorph = WolfBondChildhood.ChildMorph or {}

local C = WolfBondChildhood.ChildMorph
C.VERSION = "0.5-hf67f-java-render-child-growth-verified"
C.Presets = (okPresets and type(Presets) == "table" and Presets) or WolfBondChildhood.GrowthPresets

-- Frozen from the final tested child-growth lane. These are actor-specific bone ordinals consumed by the HF67 Java renderer.
local GROUPS = {
    { 6, 5 },
    { 2, 3, 4 },
    { 7, 8, 9 },
    { 13, 14, 15 },
    { 20, 21 },
    { 24, 25 },
    { 10, 11, 12 },
    { 16, 17, 18 },
    { 22, 23 },
    { 26, 27 },
}

local PELVIS_BLEND = {
    { ordinal = 3, groupIndex = 2 },
    { ordinal = 4, groupIndex = 2 },
    { ordinal = 20, groupIndex = 5 },
    { ordinal = 24, groupIndex = 6 },
}

local function safe(fn, fallback)
    local ok, a = pcall(fn)
    if ok and a ~= nil then return a end
    return fallback
end

local function md(actor)
    if not actor or not actor.getModData then return nil end
    return safe(function() return actor:getModData() end, nil)
end

local function onlineId(actor)
    if not actor or not actor.getOnlineID then return nil end
    local v = safe(function() return actor:getOnlineID() end, nil)
    if v == nil then return nil end
    return tonumber(tostring(v))
end

local function activePlayer()
    local p = nil
    pcall(function() if getSpecificPlayer then p = getSpecificPlayer(0) end end)
    if not p then pcall(function() if getPlayer then p = getPlayer() end end) end
    return p
end

local function isChildActor(actor)
    local m = md(actor)
    if not m then return false end
    if m.WolfBondNoAdultContent == true and m.WolfBondDescendant == true then return true end
    if m.WolfBondFamilyRole == "child" then return true end
    if m.WolfBondChildID ~= nil or m.WolfBondChildId ~= nil then return true end
    if m.WolfBondP35JPartyStyleChild == true then return true end
    local rec = m.WolfBondChildhood
    return type(rec) == "table" and (rec.familyRole == "child" or rec.noAdultContent == true)
end

local function uniqueVisualLane(actor)
    if not actor or not isChildActor(actor) then return false, "not_child_actor" end
    local active = activePlayer()
    if active and actor == active then return false, "active_player_is_not_child_visual_target" end
    -- HF67 uses the actual Java actor object; onlineID uniqueness is no longer required.
    return true, "actor_specific"
end

local function presetForAge(age)
    age = tonumber(age) or 3
    if age < 3 then age = 3 end
    if age > 18 then age = 18 end
    local key = "age" .. tostring(math.floor(age))
    local p = C.Presets and C.Presets.stages and C.Presets.stages[key] or nil
    return p, key
end

local function pelvisScale(stage)
    local idx = tonumber(stage and stage.pelvisIdx) or 3
    if idx == 1 then return 0.85 end
    if idx == 2 then return 0.93 end
    if idx == 4 then return 1.07 end
    if idx == 5 then return 1.15 end
    return 1.0
end

-- HF67F: newly-created party-style child actors can exist for a few render frames
-- before the native animation-player -> actor association is available. Pregnancy
-- actors are already warm when morphed; birthday-created child actors are not.
-- Keep one finite verification hook and remove it as soon as all pending actors
-- have either applied or exhausted their retry budget.
C._verifyPending = C._verifyPending or {}
C._verifyTickFn = C._verifyTickFn or nil
C._suppressVerifySchedule = C._suppressVerifySchedule == true
local VERIFY_DELAYS = { 12, 24, 45, 75, 120, 180 }

local function renderCount(fnName, actor)
    if not Render or type(Render[fnName]) ~= "function" then return 0 end
    local v = safe(function() return Render[fnName](actor) end, 0)
    return tonumber(tostring(v or 0)) or 0
end

local function verifyPendingCount()
    local n = 0
    for _ in pairs(C._verifyPending) do n = n + 1 end
    return n
end

local function stopVerifyHookIfIdle()
    if verifyPendingCount() ~= 0 then return end
    if C._verifyTickFn and Events and Events.OnTick then
        pcall(function() Events.OnTick.Remove(C._verifyTickFn) end)
    end
    C._verifyTickFn = nil
end

local function ensureVerifyHook()
    if C._verifyTickFn or not (Events and Events.OnTick) then return end
    C._verifyTickFn = function()
        local remove = {}
        for actor, state in pairs(C._verifyPending) do
            if not actor or not isChildActor(actor) then
                remove[#remove + 1] = actor
            else
                state.ticks = (state.ticks or 1) - 1
                if state.ticks <= 0 then
                    local desired = renderCount("DesiredBoneCount", actor)
                    local applied = renderCount("LastAppliedBoneCount", actor)
                    if applied > 0 then
                        local m = md(actor)
                        if m and m.WolfBondChildMorph then
                            m.WolfBondChildMorph.verified = true
                            m.WolfBondChildMorph.actualAppliedBones = applied
                            m.WolfBondChildMorph.desiredRenderBones = desired
                        end
                        print("[WolfBondChildMorph HF67F] verified actor=" .. tostring(actor)
                            .. " age=" .. tostring(state.age)
                            .. " desiredBones=" .. tostring(desired)
                            .. " appliedBones=" .. tostring(applied)
                            .. " attempt=" .. tostring(state.attempt or 0))
                        remove[#remove + 1] = actor
                    else
                        state.attempt = (state.attempt or 0) + 1
                        if state.attempt > #VERIFY_DELAYS then
                            print("[WolfBondChildMorph HF67F] verification exhausted actor=" .. tostring(actor)
                                .. " age=" .. tostring(state.age)
                                .. " desiredBones=" .. tostring(desired)
                                .. " appliedBones=" .. tostring(applied))
                            remove[#remove + 1] = actor
                        else
                            -- Reapply the desired actor-specific render profile after the
                            -- child has had additional native render/animation frames.
                            if desired <= 0 then
                                C._suppressVerifySchedule = true
                                pcall(function() C.Apply(actor, state.age or 3, "hf67f_verify_requeue") end)
                                C._suppressVerifySchedule = false
                            elseif Render and Render.Reapply then
                                pcall(function() Render.Reapply(actor) end)
                            end
                            state.ticks = VERIFY_DELAYS[state.attempt] or 60
                            print("[WolfBondChildMorph HF67F] retry actor=" .. tostring(actor)
                                .. " age=" .. tostring(state.age)
                                .. " desiredBones=" .. tostring(desired)
                                .. " appliedBones=" .. tostring(applied)
                                .. " attempt=" .. tostring(state.attempt)
                                .. " nextTicks=" .. tostring(state.ticks))
                        end
                    end
                end
            end
        end
        for _, actor in ipairs(remove) do C._verifyPending[actor] = nil end
        stopVerifyHookIfIdle()
    end
    Events.OnTick.Add(C._verifyTickFn)
end

function C.ScheduleVerify(actor, age, reason)
    if not actor or not isChildActor(actor) then return false end
    C._verifyPending[actor] = {
        age = tonumber(age) or 3,
        reason = tostring(reason or "apply"),
        attempt = 0,
        ticks = VERIFY_DELAYS[1],
    }
    ensureVerifyHook()
    return true
end

function C.Clear(actor)
    local okLane, why = uniqueVisualLane(actor)
    if not okLane then return false, why end
    if not Render or not Render.Clear then return false, "hf67_render_bridge_missing" end
    local ok, reason = Render.Available()
    if not ok then return false, reason end
    return Render.Clear(actor), "cleared"
end

function C.Apply(actor, age, reason)
    local okLane, laneWhy = uniqueVisualLane(actor)
    if not okLane then return false, laneWhy end
    if not Render then return false, "hf67_render_bridge_missing" end
    local providerOk, providerWhy = Render.Available()
    if not providerOk then return false, providerWhy end

    local stage, key = presetForAge(age)
    if not stage then return false, "growth_preset_missing:" .. tostring(key) end

    Render.Clear(actor)
    local scales = stage.scales or {}
    local changed = 0
    for groupIndex, group in ipairs(GROUPS) do
        local scale = tonumber(scales[groupIndex]) or 1.0
        for _, ordinal in ipairs(group) do
            if Render.SetBoneOrdinal(actor, ordinal, scale) then changed = changed + 1 end
        end
    end

    local pScale = pelvisScale(stage)
    if math.abs(pScale - 1.0) > 0.0001 then
        for _, entry in ipairs(PELVIS_BLEND) do
            local base = tonumber(scales[entry.groupIndex]) or 1.0
            if Render.SetBoneOrdinal(actor, entry.ordinal, base * pScale) then changed = changed + 1 end
        end
    end

    local height = tonumber(stage.heightMeters) or 1.70
    local uniform = height / 1.70
    local uniformOk = Render.SetUniform(actor, uniform)
    Render.Reapply(actor) -- binds current AnimationPlayer; bone write occurs after native animation update.

    local m = md(actor)
    if m then
        m.WolfBondChildMorph = {
            version = C.VERSION,
            ageYears = tonumber(stage.approxAgeYears) or tonumber(age) or 3,
            presetId = tostring(stage.id or key),
            heightMeters = height,
            uniformScale = uniform,
            changedBones = changed,
            reason = tostring(reason or "apply"),
            renderProvider = "TDDUP-HF67-Java",
        }
        m.WolfBondChildGrowthApplied = m.WolfBondChildMorph
        m.MMZ_profileId = nil; m.MMZProfileId = nil; m.MMZ_WolfBondChildLock = nil
        m.MMZ_DontSpouseSwitch = nil; m.MMZ_DisableSpouseAutoApply = nil
        m.WolfBondChildMMZProfileId = nil; m.WolfBondP35PChildProfileId = nil
    end

    print("[WolfBondChildMorph HF67F] queued actor=" .. tostring(actor)
        .. " age=" .. tostring(stage.approxAgeYears or age)
        .. " preset=" .. tostring(stage.id or key)
        .. " bones=" .. tostring(changed)
        .. " uniform=" .. tostring(uniform)
        .. " uniformOk=" .. tostring(uniformOk)
        .. " reason=" .. tostring(reason))
    if C._suppressVerifySchedule ~= true then
        C.ScheduleVerify(actor, tonumber(stage.approxAgeYears) or tonumber(age) or 3, reason)
    end
    return changed > 0 and uniformOk == true, stage.id or key
end

function C.ApplyFromRecord(actor, record, reason)
    record = record or (md(actor) and md(actor).WolfBondChildhood) or nil
    local age = record and (record.ageYears or record.debugAgeYears) or nil
    if age == nil and WolfBondChildhood and WolfBondChildhood.CalculateAge and record then
        age = safe(function() return WolfBondChildhood.CalculateAge(record) end, nil)
    end
    return C.Apply(actor, tonumber(age) or 3, reason or "record")
end

function C.RehydrateKnown(reason)
    local seen, applied = {}, 0
    local function add(actor)
        if not actor or seen[actor] or not isChildActor(actor) then return end
        seen[actor] = true
        local ok = C.ApplyFromRecord(actor, nil, reason or "known_rehydrate")
        if ok then applied = applied + 1 end
    end

    if WolfCompanion and type(WolfCompanion.members) == "table" then
        for i = 1, #WolfCompanion.members do add(WolfCompanion.members[i]) end
    end
    if WolfBondChildhood.P35JPartyStyleChildCreatorAdoptionProbe then
        add(WolfBondChildhood.P35JPartyStyleChildCreatorAdoptionProbe.lastActor)
    end
    if WolfBondChildhood.P35D2ForceAdoptWrappedBaby then
        add(WolfBondChildhood.P35D2ForceAdoptWrappedBaby.lastActor)
    end
    return applied
end

local function onGameStart()
    C.RehydrateKnown("game_start")
end

if Events and Events.OnGameStart and C._gameStartHooked ~= true then
    Events.OnGameStart.Add(onGameStart)
    C._gameStartHooked = true
end

function C.ProviderStatus(actor)
    local available, why = false, "hf67_render_bridge_missing"
    local status = nil
    if Render then
        available, why = Render.Available()
        local _, st = Render.Status(actor)
        status = st
    end
    return {
        version=C.VERSION, provider="TDDUP-HF67-Java", providerBootstrap=available,
        modelManager=false, boneRegistry=false, remoteBoneScale=available, remoteUniformScale=available,
        actorSpecific=true,
        desiredRenderBones=Render and Render.DesiredBoneCount and Render.DesiredBoneCount(actor) or 0,
        actualAppliedBones=Render and Render.LastAppliedBoneCount and Render.LastAppliedBoneCount(actor) or 0,
        status=status, reason=why,
    }
end

function WBC_ChildMorph_Apply(actor, age)
    return C.Apply(actor, age or 3, "manual")
end

function WBC_ChildMorph_Status(actor)
    actor = actor
        or (WolfBondChildhood.P35JPartyStyleChildCreatorAdoptionProbe
            and WolfBondChildhood.P35JPartyStyleChildCreatorAdoptionProbe.lastActor)
        or nil
    local m = md(actor)
    local st = m and m.WolfBondChildMorph or nil
    local provider = C.ProviderStatus(actor)
    print("[WolfBondChildMorph HF67F] version=" .. tostring(C.VERSION)
        .. " actor=" .. tostring(actor ~= nil)
        .. " child=" .. tostring(isChildActor(actor))
        .. " age=" .. tostring(st and st.ageYears)
        .. " preset=" .. tostring(st and st.presetId)
        .. " uniform=" .. tostring(st and st.uniformScale)
        .. " provider=" .. tostring(provider.provider)
        .. " available=" .. tostring(provider.providerBootstrap)
        .. " status=" .. tostring(provider.status))
    return st, provider
end

function TDDUP_HF67_ChildMorph_ProviderStatus(actor)
    local st = C.ProviderStatus(actor)
    print("[WolfBondChildMorph HF67F] provider=" .. tostring(st.provider)
        .. " available=" .. tostring(st.providerBootstrap)
        .. " actorSpecific=" .. tostring(st.actorSpecific)
        .. " bone=" .. tostring(st.remoteBoneScale)
        .. " uniform=" .. tostring(st.remoteUniformScale)
        .. " desiredBones=" .. tostring(st.desiredRenderBones)
        .. " appliedBones=" .. tostring(st.actualAppliedBones)
        .. " reason=" .. tostring(st.reason)
        .. " status=" .. tostring(st.status))
    return st
end
TDDUP_HF67F_ChildMorph_ProviderStatus = TDDUP_HF67_ChildMorph_ProviderStatus
TDDUP_HF67F_ChildMorph_Status = WBC_ChildMorph_Status
TDDUP_HF66_ChildMorph_ProviderStatus = TDDUP_HF67_ChildMorph_ProviderStatus
TDDUP_HF65_ChildMorph_ProviderStatus = TDDUP_HF67_ChildMorph_ProviderStatus

print("[WolfBondChildMorph HF67F] loaded " .. tostring(C.VERSION)
    .. " provider=TDDUP-HF67-Java actorSpecific=true presets=WBC_GrowthPresets mmz=false mgt=false onTick=false")
return C
