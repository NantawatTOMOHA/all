require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISLabel"
require "ISUI/ISComboBox"
require "ISUI/ISTickBox"
require "RadioCom/ISUIRadio/ISSliderPanel"

local okRender, Render = pcall(require, "WolfBond/TDDUP_RenderMorphBridge_HF67")
if not okRender then Render = TDDUPRenderMorphBridge end

-- WolfBond Pregnancy Morph Bridge
-- HF67 pregnancy morph owner + baked tuned month stages using the actor-specific TDDUP Java renderer
--
-- This bridge deliberately stays outside WolfBondPregnancyCore's core fertility/birth logic.
-- It provides a safe optional morph overlay that pregnancy logic can call when a visual provider is available.
--
-- Major v0.2 changes from v0.1:
--   * Pregnancy morph is treated as an overlay, not a full body preset.
--   * Neutral 1.0 values are NOT written every month unless using explicit reset.
--   * Support bones that can affect butt/hips/back are OFF by default.
--   * Periodic reapply can restore the overlay after legacy body-profile systems reasserts body locks.
--   * Can target active player, inactive spouse/candidate, or all pair candidates.
--   * Month chatter and mood previews remain lightweight and safe.
--
-- Public API:
--   WolfBondPregnancyMorphBridge.startPregnancy(player)
--   WolfBondPregnancyMorphBridge.setMonth(player, month, reason)
--   WolfBondPregnancyMorphBridge.applyCurrent(player, reason)
--   WolfBondPregnancyMorphBridge.advanceMonth(player)
--   WolfBondPregnancyMorphBridge.endPregnancy(player, resetVisual)
--   WolfBondPregnancyMorphBridge.setMonthForAll(month, reason)
--   WolfBondPregnancyMorphBridge.applyCurrentForAll(reason)
--   WolfBondPregnancyMorphBridge.setSupportBonesEnabled(enabled)
--   WolfBondPregnancyMorphBridge.setOverlayLockEnabled(enabled)
--
-- Safety:
--   * Adult-only guard blocks obvious WolfBondChildhood ages under 18.
--   * No hard dependency on legacy body-profile system, WolfCompanion, ChatterFramework, or MoodleFramework.
--   * No external visual provider is required; hook checks fail safely and lifecycle continues when none is active.

WolfBondPregnancyMorphBridge = WolfBondPregnancyMorphBridge or {}
local WBPM = WolfBondPregnancyMorphBridge

-- Runtime cache used by v0.6/v0.7 active-switch recovery. This is only a visual rescue cache;
-- save truth still belongs in player modData / PregnancyCore.
WBPM._recentPregnancyByName = WBPM._recentPregnancyByName or {}

WBPM.VERSION = "hf67b-postpartum-reset-authoritative"
WBPM.MODDATA_KEY = "WolfBondPregnancyMorphBridge"
WBPM.ContextDebugVisible = WBPM.ContextDebugVisible == true

WBPM.SETTINGS = WBPM.SETTINGS or {
    debug = true,

    -- Important:
    -- v0.1 wrote pelvis/spine/back scales every apply. That can make the butt/hips appear to shrink
    -- if legacy body-profile system already set a bigger body. Keep support bones OFF until a specific body preset
    -- is designed for pregnancy.
    applySupportBones = false,

    -- Reapply overlay after body-lock/profile systems run. This is the simplest safe answer to
    -- legacy body-profile system's profile reassert behavior.
    overlayLockEnabled = true,
    overlayReapplyTicks = 1,

    -- v0.6: spouse/body switching can temporarily erase local/global TMZ bone overrides.
    -- Queue a short burst of reapply attempts immediately after active-profile changes instead
    -- of waiting for the slower periodic overlay tick.
    switchBurstEnabled = false,
    switchBurstDelays = { 0, 1, 2, 3, 5, 8, 12, 20, 30, 60, 90 },

    -- v0.7/v0.8: stronger lock. This tries to wrap legacy body-profile system apply/reassert/switch functions
    -- so the pregnancy overlay is re-applied inside the same Lua pipeline instead of waiting
    -- for the next overlay tick. It does not permanently edit saved legacy body-profile system presets.
    hardProfileLockEnabled = false,
    hardProfileLockInstallHooks = false,
    hardProfileLockEveryTickWhenPregnant = false,
    hardProfileLockDebug = false,

    -- HF67 keeps legacy profile-package scanning disabled; the TDDUP Java renderer owns visual morphing.
    hardProfileLockScanPackageLoaded = false,
    hardProfileLockLogPackageCandidates = false,

    -- HF67 targets the actual actor object rather than onlineID; retained only as old-save metadata compatibility.
    inactivePregnancyVisualMode = "actor_specific",

    -- If true, scan IsoPlayer.getPlayers() and getSpecificPlayer slots for active/inactive spouse objects.
    scanAllIsoPlayers = false,

    -- Only one short overhead line is spoken when month changes. Detailed education stays in console.
    speakSupportLine = false,

    -- v0.3: manual stage/slider tests should stay visible and not get overwritten by timeProgression.
    debugMonthOverrideDefault = true,

    -- v0.3: live female shape tuner values. These are deliberately wider than normal pregnancy stages
    -- so you can inspect mesh behavior, then save only the values that look good.
    shapeTunerSupportBonesDefault = false,

    -- v0.4 finding:
    -- DressFront/DressFront02 mostly affect long-dress cloth bottoms, not the body belly.
    -- Keep those as optional dress helpers and use Spine/Spine1 as the live abdomen proxy.
    useDressClothHelpers = false,
    spineBellyProxyCore = true,
}


WBPM.BONES = {
    DressFront   = "Bip01_DressFront",
    DressFront02 = "Bip01_DressFront02",
    DressBack    = "Bip01_DressBack",
    DressBack02  = "Bip01_DressBack02",
    Pelvis       = "Bip01_Pelvis",
    Spine        = "Bip01_Spine",
    Spine1       = "Bip01_Spine1",
}

-- Overlay curve. Month 1 intentionally has no visible growth.
-- Only front/front02 are used by default. Support bones are optional.
WBPM.MONTH_PROFILES = {
    [0] = { label="Not pregnant / reset", front=1.00, front02=1.00, back=1.00, back02=1.00, pelvis=1.00, spine=1.00, spine1=1.00,
            nausea=0, fatigue=0, appetite=0, stress=0, comfort=0, pain=0, bladder=0, note="Visual reset." },

    [1] = { label="Month 1 - hidden early pregnancy", front=1.00, front02=1.00, back=1.00, back02=1.00, pelvis=1.00, spine=1.00, spine1=1.00,
            nausea=1, fatigue=1, appetite=0, stress=1, comfort=1, pain=0, bladder=0, note="Implantation and early hormone shift. Usually no visible belly change." },

    [2] = { label="Month 2 - early symptoms", front=1.00, front02=1.00, back=1.00, back02=1.00, pelvis=1.00, spine=1.00, spine1=1.00,
            nausea=2, fatigue=2, appetite=1, stress=1, comfort=1, pain=0, bladder=0, note="Organ formation accelerates. Nausea/fatigue may be more noticeable than body change." },

    [3] = { label="Month 3 - subtle body change", front=1.00, front02=1.00, back=1.00, back02=1.00, pelvis=1.00, spine=1.03, spine1=1.00,
            nausea=2, fatigue=2, appetite=1, stress=1, comfort=1, pain=0, bladder=1, note="First trimester ending. Keep belly growth minimal; body change should still be subtle." },

    [4] = { label="Month 4 - visible beginning", front=1.00, front02=1.00, back=1.00, back02=1.00, pelvis=1.00, spine=1.08, spine1=1.02,
            nausea=1, fatigue=1, appetite=1, stress=1, comfort=2, pain=0, bladder=1, note="Belly may start showing. This is the first light abdomen-proxy stage." },

    -- v0.5 baked from IngridGirard test tuning log.
    -- DressFront/DressFront02 mostly affect long-dress cloth, so they remain optional helpers.
    -- Spine is the practical abdomen proxy. Spine1 only rises near full term.
    [5] = { label="Month 5 - quickening / tuned", front=1.65, front02=1.15, back=1.05, back02=1.00, pelvis=1.00, spine=1.15, spine1=1.05,
            nausea=1, fatigue=2, appetite=2, stress=1, comfort=2, pain=1, bladder=1, note="Movement may be felt. Tuned visual stage begins with low abdomen proxy growth." },

    [6] = { label="Month 6 - clear pregnancy / tuned", front=1.65, front02=1.15, back=1.05, back02=1.00, pelvis=1.00, spine=1.45, spine1=1.05,
            nausea=1, fatigue=2, appetite=2, stress=2, comfort=2, pain=1, bladder=2, note="Rapid growth. Tuned spine proxy produces a clear but still manageable belly silhouette." },

    [7] = { label="Month 7 - third trimester / tuned", front=1.65, front02=1.15, back=1.05, back02=1.00, pelvis=1.00, spine=1.60, spine1=1.05,
            nausea=1, fatigue=3, appetite=2, stress=2, comfort=3, pain=2, bladder=2, note="Third trimester. Stronger movement, more rest needs, and heavier travel burden." },

    [8] = { label="Month 8 - late pregnancy / tuned", front=1.65, front02=1.15, back=1.05, back02=1.00, pelvis=1.00, spine=1.75, spine1=1.05,
            nausea=1, fatigue=3, appetite=2, stress=3, comfort=3, pain=2, bladder=3, note="Crowding, soreness, swelling risk, and interrupted sleep become more common." },

    [9] = { label="Month 9 - full term / tuned", front=1.65, front02=1.15, back=1.05, back02=1.00, pelvis=1.05, spine=1.95, spine1=1.15,
            nausea=1, fatigue=4, appetite=2, stress=3, comfort=4, pain=3, bladder=3, note="Full-term preparation. Tuned final abdomen proxy stage; birth warning signs, contractions, rest, and safety become central." },
}

WBPM.MONTH_CHATTER = {
    [1] = {
        support = "I know nothing shows yet, but I believe you. We will take this first month carefully.",
        lay = "This first month is mostly invisible: implantation, hormone changes, fatigue, and early nausea can matter more than appearance.",
        medical = "Month one: implantation and early hCG/progesterone changes. Visible abdominal growth should be minimal or absent."
    },
    [2] = {
        support = "If the sickness hits, I will handle food, water, and watch duty. You just tell me what feels safe.",
        lay = "By month two, early organs are forming quickly. Nausea, smell sensitivity, and exhaustion may rise.",
        medical = "Month two: embryonic organogenesis is active. Hydration, caloric intake, and fatigue management matter more than outward size."
    },
    [3] = {
        support = "We are almost through the first trimester. I am proud of you. We will slow down when you need it.",
        lay = "By month three, the first trimester is ending. A tiny bump may begin, but many people still do not show much.",
        medical = "Month three: transition toward fetal stage and placental support. Mild fundal/abdominal change may begin, but large morphing would be unrealistic."
    },
    [4] = {
        support = "I can see it now. Not just the bump - I can see how hard you are trying.",
        lay = "Month four is often when pregnancy starts becoming visible. Nausea may ease and appetite may return.",
        medical = "Month four: second trimester growth. Fundal height begins to rise more clearly; quickening may be approaching."
    },
    [5] = {
        support = "Was that movement? I wish I could carry some of it for you, but I can at least carry the pack.",
        lay = "Month five often brings noticeable movement. The baby grows fast, hearing develops, and the belly becomes easier to see.",
        medical = "Month five: fetal movement becomes more perceptible. Musculoskeletal strain and increased caloric demand should be modeled gently."
    },
    [6] = {
        support = "No long runs unless we have to. We move smart, rest often, and I keep close.",
        lay = "Month six usually means a clear belly, stronger kicks, more hunger, back strain, and harder sleep.",
        medical = "Month six: rapid fetal mass gain and maternal postural load. Consider fatigue, hunger, lumbar strain, and sleep interruption effects."
    },
    [7] = {
        support = "Third trimester. I am not letting you face danger alone. We plan every trip and leave early.",
        lay = "Month seven starts the third trimester. Movement is stronger and rest matters more. Heavy travel should feel harder.",
        medical = "Month seven: third trimester physiology. Viability is higher, but exertion cost, dyspnea, edema risk, and Braxton-Hicks style events can increase."
    },
    [8] = {
        support = "You are carrying our future. I will make the bed, check the doors, and keep the night quiet.",
        lay = "Month eight can mean crowding, aches, swelling, poor sleep, and needing more help with everyday survival.",
        medical = "Month eight: uterine crowding and maternal discomfort. Monitor rest debt, hydration, swelling, panic, and overexertion."
    },
    [9] = {
        support = "We are ready. When it starts, I stay with you. We breathe, we move, and we get through it together.",
        lay = "Month nine is full term. The system should watch for contractions, water breaking, panic, pain, exhaustion, and birth readiness.",
        medical = "Month nine: term pregnancy. Dialogue and effects should distinguish prodromal contractions, active labor cues, rupture of membranes, pain, fatigue, and infection risk."
    },
}

local function log(msg)
    if WBPM.SETTINGS.debug then
        print("[WolfBondPregnancyMorphBridge] " .. tostring(msg))
    end
end

local function say(player, msg)
    if not WBPM.SETTINGS.speakSupportLine then return end
    if not player or not msg then return end
    msg = tostring(msg)
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok, result = pcall(function() return WolfBond.PairedDialogue.say(player, msg, nil) end)
        if ok and result ~= false then return end
    end
    if player.Say then
        pcall(function() player:Say(msg) end)
    end
end

local function getWorldAgeHours()
    if getGameTime then
        local gt = getGameTime()
        if gt and gt.getWorldAgeHours then
            local ok, hours = pcall(function() return gt:getWorldAgeHours() end)
            if ok and hours then return tonumber(hours) or 0 end
        end
    end
    return 0
end

local function clampMonth(month)
    month = tonumber(month) or 0
    month = math.floor(month)
    if month < 0 then month = 0 end
    if month > 9 then month = 9 end
    return month
end

local function playerName(player)
    if not player then return "nil" end
    -- Spouse shells can inherit a generic/local username. Character descriptor names
    -- are the stable identity for WolfBond's fixed married pair.
    if player.getDescriptor then
        local ok, desc = pcall(function() return player:getDescriptor() end)
        if ok and desc and desc.getForename and desc.getSurname then
            local ok2, f, s = pcall(function() return desc:getForename(), desc:getSurname() end)
            local name = ok2 and (tostring(f or "") .. " " .. tostring(s or "")) or ""
            name = name:gsub("^%s+", ""):gsub("%s+$", "")
            if name ~= "" then return name end
        end
    end
    if player.getUsername then
        local ok, v = pcall(function() return player:getUsername() end)
        if ok and v and tostring(v) ~= "" then return tostring(v) end
    end
    return tostring(player)
end

local function getDescriptorProfession(player)
    if not player or not player.getDescriptor then return "" end
    local ok, desc = pcall(function() return player:getDescriptor() end)
    if not ok or not desc then return "" end
    if desc.getProfession then
        local ok2, prof = pcall(function() return desc:getProfession() end)
        if ok2 and prof then return tostring(prof) end
    end
    return ""
end

local function isMedicalProfession(player)
    local prof = string.lower(getDescriptorProfession(player) or "")
    if prof:find("doctor") or prof:find("nurse") or prof:find("medic") or prof:find("physician") or prof:find("surgeon") then
        return true
    end
    return false
end

local function getModData(player)
    if not player or not player.getModData then return nil end
    local md = player:getModData()
    md[WBPM.MODDATA_KEY] = md[WBPM.MODDATA_KEY] or {}
    return md[WBPM.MODDATA_KEY]
end

local function rootModData(player)
    if not player or not player.getModData then return nil end
    return player:getModData()
end

local function playerKey(player)
    if not player then return "nil" end
    if player.getOnlineID then
        local ok, id = pcall(function() return player:getOnlineID() end)
        if ok and id ~= nil then return "online:" .. tostring(id) end
    end
    if player.getPlayerNum then
        local ok, id = pcall(function() return player:getPlayerNum() end)
        if ok and id ~= nil then return "slot:" .. tostring(id) end
    end
    return tostring(player)
end

function WBPM.isAdultAllowed(player)
    if not player or not player.getModData then return true, "no_player_or_moddata" end
    local root = player:getModData()
    local candidates = {
        root.WolfBondAge,
        root.WolfBond_AdultAge,
        root.WolfBondCharacterAge,
        root.WolfBondChildhoodAge,
    }
    if root.WolfBondChildhood and type(root.WolfBondChildhood) == "table" then
        table.insert(candidates, root.WolfBondChildhood.age)
        table.insert(candidates, root.WolfBondChildhood.years)
        table.insert(candidates, root.WolfBondChildhood.currentAge)
    end
    for _, value in ipairs(candidates) do
        local n = tonumber(value)
        if n and n < 18 then
            return false, "age_under_18"
        end
    end
    return true, "ok"
end


-- v0.3 custom stage profiles saved per player. This lets you tune pregnancy stages visually
-- the same way we staged child development: find values that look good, then save those values
-- into month 1-9.
local function copyProfile(src)
    local dst = {}
    if src then
        for k, v in pairs(src) do
            if type(v) == "table" then
                local t = {}
                for k2, v2 in pairs(v) do t[k2] = v2 end
                dst[k] = t
            else
                dst[k] = v
            end
        end
    end
    return dst
end

function WBPM.getCustomProfiles(player)
    if Render and Render.Reapply then Render.Reapply(player) end

    local data = getModData(player)
    if not data then return nil end
    data.customMonthProfiles = data.customMonthProfiles or {}
    return data.customMonthProfiles
end

function WBPM.getProfileForPlayer(player, month)
    month = clampMonth(month)
    local base = WBPM.MONTH_PROFILES[month] or WBPM.MONTH_PROFILES[0]
    local profiles = WBPM.getCustomProfiles(player)
    local custom = profiles and profiles[tostring(month)] or nil
    if not custom then return base end

    local merged = copyProfile(base)
    for k, v in pairs(custom) do
        merged[k] = v
    end
    merged.label = custom.label or ("Custom tuned month " .. tostring(month))
    merged.note = custom.note or ("Custom tuned pregnancy body stage for month " .. tostring(month) .. ".")
    merged.isCustomPregnancyShape = true
    return merged
end

function WBPM.saveCustomProfile(player, month, values, reason)
    player = player or (getPlayer and getPlayer() or nil)
    if not player or not values then return false end
    month = clampMonth(month)
    if month < 1 then month = 1 end

    local profiles = WBPM.getCustomProfiles(player)
    if not profiles then return false end

    local base = WBPM.MONTH_PROFILES[month] or WBPM.MONTH_PROFILES[1]
    local custom = {
        label = "Custom tuned month " .. tostring(month),
        note = "Custom pregnancy shape saved from Marriage Manage tuner.",
        front = tonumber(values.front) or base.front or 1.0,
        front02 = tonumber(values.front02) or base.front02 or 1.0,
        back = tonumber(values.back) or base.back or 1.0,
        back02 = tonumber(values.back02) or base.back02 or 1.0,
        pelvis = tonumber(values.pelvis) or base.pelvis or 1.0,
        spine = tonumber(values.spine) or base.spine or 1.0,
        spine1 = tonumber(values.spine1) or base.spine1 or 1.0,
        customSupportBones = values.customSupportBones == true,
        nausea = base.nausea,
        fatigue = base.fatigue,
        appetite = base.appetite,
        stress = base.stress,
        comfort = base.comfort,
        pain = base.pain,
        bladder = base.bladder,
    }

    profiles[tostring(month)] = custom

    local data = getModData(player)
    if data then
        data.debugMonthOverride = true
        data.debugMonthOverrideReason = tostring(reason or "shapeTunerSave")
        data.active = true
        data.month = month
    end

    log("Saved custom pregnancy shape stage month=" .. tostring(month)
        .. " target=" .. playerName(player)
        .. " front=" .. tostring(custom.front)
        .. " front02=" .. tostring(custom.front02)
        .. " back=" .. tostring(custom.back)
        .. " back02=" .. tostring(custom.back02)
        .. " pelvis=" .. tostring(custom.pelvis)
        .. " spine=" .. tostring(custom.spine)
        .. " spine1=" .. tostring(custom.spine1)
        .. " support=" .. tostring(custom.customSupportBones))
    return true
end

function WBPM.clearCustomProfile(player, month)
    player = player or (getPlayer and getPlayer() or nil)
    month = clampMonth(month)
    local profiles = WBPM.getCustomProfiles(player)
    if profiles then
        profiles[tostring(month)] = nil
        log("Cleared custom pregnancy shape stage month=" .. tostring(month) .. " target=" .. playerName(player))
        return true
    end
    return false
end

function WBPM.clearDebugMonthOverride(player)
    local data = getModData(player)
    if data then
        data.debugMonthOverride = false
        data.debugMonthOverrideReason = nil
        log("Cleared debug month override target=" .. playerName(player))
        return true
    end
    return false
end

function WBPM.setDebugMonthOverride(player, enabled, reason)
    local data = getModData(player)
    if data then
        data.debugMonthOverride = enabled == true
        data.debugMonthOverrideReason = enabled and tostring(reason or "manual") or nil
        log("Debug month override=" .. tostring(data.debugMonthOverride)
            .. " target=" .. playerName(player)
            .. " reason=" .. tostring(data.debugMonthOverrideReason))
        return true
    end
    return false
end

local function isFemaleCharacter(player)
    if not player then return false, "no player" end

    local ok, result = pcall(function()
        if player.isFemale then return player:isFemale() end
        return nil
    end)
    if ok and result ~= nil then
        return result == true, result == true and "female" or "not female"
    end

    local desc = nil
    pcall(function() desc = player:getDescriptor() end)
    if desc then
        local okDesc, descResult = pcall(function()
            if desc.isFemale then return desc:isFemale() end
            return nil
        end)
        if okDesc and descResult ~= nil then
            return descResult == true, descResult == true and "female descriptor" or "not female descriptor"
        end
    end

    -- Pregnancy visuals fail closed: an unknown sex is not a valid carrier.
    return false, "female sex could not be confirmed"
end


local function hasRenderHooks()
    if not Render or not Render.Available then return false, "HF67 render bridge missing" end
    return Render.Available()
end

local function getOrdinal(name, player)
    if not Render or not Render.GetBoneIndex then return -1 end
    return Render.GetBoneIndex(player, name)
end

local function playerHasSkinningBone(player, name)
    local idx = getOrdinal(name, player)
    return idx >= 0 and "yes" or "no"
end

local function isLocalPlayer(player)
    if not player then return false end
    -- In the TDDUP spouse-shell architecture, identity against the active player object is the
    -- safest visual-lane test. Some inactive IsoPlayer-like shells may not expose isLocalPlayer().
    local active = nil
    pcall(function() if getPlayer then active = getPlayer() end end)
    if active then return player == active end
    if player.isLocalPlayer then
        local ok, result = pcall(function() return player:isLocalPlayer() end)
        if ok then return result == true end
    end
    return false
end

local function getOnlineID(player)
    if not player or not player.getOnlineID then return nil end
    local ok, id = pcall(function() return player:getOnlineID() end)
    if ok then return id end
    return nil
end

local function setBoneScaleForPlayerOrLocal(player, boneName, scale, silent)
    if not player or not Render or not Render.SetBone then return false end
    scale = tonumber(scale) or 1.0
    local ok = Render.SetBone(player, boneName, scale)
    if not silent then
        log("HF67 actor bone " .. tostring(boneName) .. " target=" .. playerName(player)
            .. " scale=" .. tostring(scale) .. " queued=" .. tostring(ok))
    end
    return ok
end

local function getSpecificPlayerSafe(i)
    if not getSpecificPlayer then return nil end
    local ok, p = pcall(function() return getSpecificPlayer(i) end)
    if ok then return p end
    return nil
end

local function addUniquePlayer(list, seen, player)
    if not player then return end
    local key = playerKey(player)
    if seen[key] then return end
    seen[key] = true
    list[#list + 1] = player
end

function WBPM.getCandidatePlayers()
    local result = {}
    local seen = {}

    if getPlayer then
        local ok, p = pcall(function() return getPlayer() end)
        if ok then addUniquePlayer(result, seen, p) end
    end

    for i = 0, 3 do
        addUniquePlayer(result, seen, getSpecificPlayerSafe(i))
    end

    -- HF35: the companion roster is the authoritative source for inactive partner actors.
    -- No MarriageModelZ profile census and no generic world/IsoPlayer scan is required.
    if WolfCompanion and type(WolfCompanion.members) == "table" then
        for i = 1, #WolfCompanion.members do
            addUniquePlayer(result, seen, WolfCompanion.members[i])
        end
    end

    return result
end

function WBPM.getInactiveCandidate()
    local all = WBPM.getCandidatePlayers()
    for _, p in ipairs(all) do
        if p and not isLocalPlayer(p) then
            return p
        end
    end
    -- Fallback: if only one candidate exists, return nil. We do not guess.
    return nil
end

local function isPregnancyCoreActive(player)
    local root = rootModData(player)
    if not root then return false, nil, nil end

    local tables = {
        root.WolfBondPregnancyCore,
        root.WolfBondPregnancy,
        root.WolfBondPregnancyState,
        root.WolfBond_PrivatePregnancy,
        root.WolfBondFertility,
    }

    for _, t in ipairs(tables) do
        if type(t) == "table" then
            local pregnant = t.pregnant or t.isPregnant or t.active or t.pregnancyActive
            if pregnant then
                local month = t.month or t.pregnancyMonth or t.stageMonth or t.currentMonth
                local conception = t.conceptionWorldAgeHours or t.conceptionHours or t.startWorldAgeHours
                return true, tonumber(month), tonumber(conception)
            end
        end
    end

    -- Flat keys fallback.
    if root.WolfBondPregnant or root.WolfBondIsPregnant then
        return true, tonumber(root.WolfBondPregnancyMonth), tonumber(root.WolfBondConceptionWorldAgeHours)
    end

    return false, nil, nil
end

function WBPM.syncFromPregnancyCore(player, reason)
    local female, femaleReason = isFemaleCharacter(player)
    if female ~= true then
        local stale = getModData(player)
        local hadPregnancyVisualState = stale and (
            stale.active == true
            or clampMonth(stale.month or 0) > 0
        ) or false

        if stale then
            stale.active = false
            stale.month = 0
            stale.invalidCarrierReason = tostring(femaleReason)
        end

        if hadPregnancyVisualState then
            if Render and Render.Clear then
                pcall(function() Render.Clear(player) end)
            end
            log("cleared stale non-female pregnancy morph target="
                .. playerName(player)
                .. " reason=" .. tostring(femaleReason))
        end
        return false
    end
    local active, month, conception = isPregnancyCoreActive(player)
    local data = getModData(player)
    if not data then return false end

    if not active then
        -- HF67B: authoritative non-pregnant/postpartum state wins over any old
        -- visual cache. Manual debug morphs may remain only while explicitly
        -- flagged; birth clears that flag through endPregnancy().
        if data.active == true and data.debugMonthOverride ~= true then
            data.active = false
            data.month = 0
            WBPM._recentPregnancyByName[playerName(player)] = nil
            if Render and Render.Clear then pcall(function() Render.Clear(player) end) end
            log("Cleared stale pregnancy visual from authoritative inactive state target="
                .. playerName(player) .. " reason=" .. tostring(reason or "sync"))
        end
        return false
    end

    if data.debugMonthOverride == true then
        return false
    end

    if conception and not data.conceptionWorldAgeHours then
        data.conceptionWorldAgeHours = conception
    end

    if month then
        month = clampMonth(month)
        if month < 1 then month = 1 end
        if clampMonth(data.month or 0) ~= month or not data.active then
            data.active = true
            data.month = month
            WBPM.applyProfile(player, month, reason or "syncFromPregnancyCore")
            WBPM.printMonthlyChatter(player, month, reason or "syncFromPregnancyCore")
            return true
        end
    elseif data.conceptionWorldAgeHours then
        return WBPM.updateMonthFromTime(player, false)
    end

    return false
end

function WBPM.printBoneProbe(player)
    local ok, reason = hasRenderHooks()
    log("Version " .. tostring(WBPM.VERSION))
    log("HF67 Java render provider check: " .. tostring(reason))
    if player then
        log("Player found: " .. playerName(player) .. " profession=" .. tostring(getDescriptorProfession(player)) .. " medicalProfession=" .. tostring(isMedicalProfession(player)) .. " onlineID=" .. tostring(getOnlineID(player)) .. " local=" .. tostring(isLocalPlayer(player)))
    end
    for key, name in pairs(WBPM.BONES) do
        log(key .. " -> " .. name .. " | ordinal=" .. tostring(getOrdinal(name, player)) .. " | currentPlayerSkinningBone=" .. tostring(playerHasSkinningBone(player, name)))
    end
    return ok
end

local function applyBoneIfOverlay(player, boneName, scale, changed, reason, silent)
    scale = tonumber(scale) or 1.0

    -- Overlay rule:
    -- Do not write neutral/near-neutral 1.0 values during pregnancy.
    -- This avoids overwriting external body-profile body-lock presets.
    if scale <= 1.0001 then
        return changed
    end

    if setBoneScaleForPlayerOrLocal(player, boneName, scale, silent) then
        changed = changed + 1
    end
    return changed
end

local function writeResetBones(player, silent)
    local changed = 0
    for _, boneName in pairs(WBPM.BONES) do
        if setBoneScaleForPlayerOrLocal(player, boneName, 1.0, silent) then
            changed = changed + 1
        end
    end
    return changed
end

function WBPM.applyProfile(player, month, reason, opts)
    opts = opts or {}
    player = player or (getPlayer and getPlayer() or nil)

    local okAge, ageReason = WBPM.isAdultAllowed(player)
    if not okAge then
        log("Blocked pregnancy morph apply for " .. playerName(player) .. ": " .. tostring(ageReason))
        return false
    end

    month = clampMonth(month)
    if month > 0 then
        local female, femaleReason = isFemaleCharacter(player)
        if female ~= true then
            local stale = getModData(player)
            if stale then
                stale.active = false
                stale.month = 0
                stale.invalidCarrierReason = tostring(femaleReason)
            end
            if Render and Render.Clear then pcall(function() Render.Clear(player) end) end
            log("Blocked pregnancy morph for non-female carrier target=" .. playerName(player) .. " reason=" .. tostring(femaleReason))
            return false
        end
    end

    local ok, hookReason = hasRenderHooks()
    if not ok then
        log("Cannot apply pregnancy morph: " .. tostring(hookReason))
        return false
    end

    local profile = WBPM.getProfileForPlayer(player, month)
    local silent = opts.silent == true

    -- HF67 owns only its own actor-specific render profile, so clearing before each stage is safe
    -- and makes backwards debug jumps (month 9 -> month 3/1) deterministic instead of leaving stale scales.
    if Render and Render.Clear then Render.Clear(player) end
    local changed = 0

    if opts.forceReset == true or month <= 0 then
        changed = writeResetBones(player, silent)
    else
        -- v0.5 core visible pregnancy overlay:
        -- DressFront/DressFront02 were proven to affect long-dress cloth bottoms more than body belly,
        -- so they are optional helpers now. Spine/Spine1 are the main abdomen proxy.
        if WBPM.SETTINGS.useDressClothHelpers or WBPM.SETTINGS.applySupportBones or profile.customSupportBones == true then
            changed = applyBoneIfOverlay(player, WBPM.BONES.DressFront, profile.front, changed, reason, silent)
            changed = applyBoneIfOverlay(player, WBPM.BONES.DressFront02, profile.front02, changed, reason, silent)
        end

        if WBPM.SETTINGS.spineBellyProxyCore ~= false then
            changed = applyBoneIfOverlay(player, WBPM.BONES.Spine, profile.spine, changed, reason, silent)
            changed = applyBoneIfOverlay(player, WBPM.BONES.Spine1, profile.spine1, changed, reason, silent)
        end

        -- Optional support bones. These may affect butt/hip/back silhouette and can fight a body preset,
        -- so default is OFF.
        if WBPM.SETTINGS.applySupportBones or profile.customSupportBones == true then
            changed = applyBoneIfOverlay(player, WBPM.BONES.DressBack, profile.back, changed, reason, silent)
            changed = applyBoneIfOverlay(player, WBPM.BONES.DressBack02, profile.back02, changed, reason, silent)
            changed = applyBoneIfOverlay(player, WBPM.BONES.Pelvis, profile.pelvis, changed, reason, silent)
        end
    end

    local data = getModData(player)
    if data then
        data.active = month > 0
        data.month = month
        data.lastAppliedMonth = month
        data.lastApplyReason = tostring(reason or "manual")
        data.lastAppliedWorldAgeHours = getWorldAgeHours()
        data.lastProfileLabel = profile.label
        data.lastChangedBones = changed
        data.lastApplySucceeded = changed > 0
        data.overlayLockEnabled = WBPM.SETTINGS.overlayLockEnabled
        data.applySupportBones = WBPM.SETTINGS.applySupportBones
        data.symptoms = {
            nausea = profile.nausea,
            fatigue = profile.fatigue,
            appetite = profile.appetite,
            stress = profile.stress,
            comfort = profile.comfort,
            pain = profile.pain,
            bladder = profile.bladder,
        }

        -- v0.6: body switching can produce a fresh active IsoPlayer object with the same visible
        -- spouse identity but without our temporary test modData. Keep a tiny name-keyed rescue cache
        -- so the pregnancy overlay can reattach immediately when the pregnant partner becomes active again.
        local pname = playerName(player)
        if month > 0 then
            WBPM._recentPregnancyByName[pname] = {
                month = month,
                lastReason = tostring(reason or "manual"),
                worldAgeHours = getWorldAgeHours(),
                label = profile.label,
            }
        elseif opts.forceReset == true then
            WBPM._recentPregnancyByName[pname] = nil
        end
    end

    if not silent then
        log("Applied pregnancy month " .. tostring(month) .. " changedBones=" .. tostring(changed)
            .. " target=" .. playerName(player)
            .. " reason=" .. tostring(reason or "manual")
            .. " label=" .. tostring(profile.label)
            .. " supportBones=" .. tostring(WBPM.SETTINGS.applySupportBones))
        log("Profile note: " .. tostring(profile.note))
    end
    return changed > 0
end

function WBPM.getHookStatus()
    return hasRenderHooks()
end

function WBPM.getDebugStatus(player)
    player = player or (getPlayer and getPlayer() or nil)
    local ok, why = hasRenderHooks()
    local data = getModData(player)
    return {
        hooks = ok == true,
        hookReason = why,
        active = data and data.active == true or false,
        month = data and data.month or nil,
        lastAppliedMonth = data and data.lastAppliedMonth or nil,
        lastChangedBones = data and data.lastChangedBones or nil,
        lastApplySucceeded = data and data.lastApplySucceeded == true or false,
        desiredRenderBones = Render and Render.DesiredBoneCount and Render.DesiredBoneCount(player) or 0,
        actualAppliedBones = Render and Render.LastAppliedBoneCount and Render.LastAppliedBoneCount(player) or 0,
        renderStatus = Render and Render.Status and select(2, Render.Status(player)) or nil,
        target = playerName(player),
        localPlayer = isLocalPlayer(player),
        onlineID = getOnlineID(player),
    }
end

function WBPM.applyCurrent(player, reason, opts)
    player = player or (getPlayer and getPlayer() or nil)
    local data = getModData(player)
    local month = 0
    if data then month = clampMonth(data.month or 0) end
    return WBPM.applyProfile(player, month, reason or "applyCurrent", opts)
end

function WBPM.setMonth(player, month, reason, opts)
    opts = opts or {}
    player = player or (getPlayer and getPlayer() or nil)
    local okAge, ageReason = WBPM.isAdultAllowed(player)
    if not okAge then
        log("Blocked setMonth for " .. playerName(player) .. ": " .. tostring(ageReason))
        say(player, "Pregnancy morph blocked: adult-only safety gate.")
        return false
    end

    month = clampMonth(month)
    if month > 0 then
        local female, femaleReason = isFemaleCharacter(player)
        if female ~= true then
            local stale = getModData(player)
            if stale then
                stale.active = false
                stale.month = 0
                stale.invalidCarrierReason = tostring(femaleReason)
            end
            if Render and Render.Clear then pcall(function() Render.Clear(player) end) end
            log("Blocked setMonth for non-female pregnancy carrier target=" .. playerName(player) .. " reason=" .. tostring(femaleReason))
            return false
        end
    end
    local data = getModData(player)
    if data then
        data.active = month > 0
        data.month = month
        if month > 0 and not data.conceptionWorldAgeHours then
            local cfg = WolfBondPrivatePlatform and WolfBondPrivatePlatform.Config or nil
            local durationDays = tonumber(cfg and cfg.PregnancyDurationDays) or 90
            local daysPerMonth = durationDays / 9
            data.conceptionWorldAgeHours = getWorldAgeHours() - math.max(0, month - 1) * daysPerMonth * 24
        end

        -- v0.3: manual stage tests stay visible until cleared, so timeProgression
        -- does not immediately snap a debug month 9 back to month 1.
        local r = tostring(reason or "")
        if opts.debugOverride == true
            or (opts.debugOverride ~= false and (r:find("context") or r:find("manual") or r:find("shapeTuner") or r:find("debug"))) then
            data.debugMonthOverride = true
            data.debugMonthOverrideReason = r ~= "" and r or "manualSetMonth"
        end
    end

    local applied = WBPM.applyProfile(player, month, reason or "setMonth")
    if month > 0 then
        WBPM.printMonthlyChatter(player, month, reason or "setMonth")
    else
        say(player, "Pregnancy visual reset.")
    end
    return applied
end

function WBPM.startPregnancy(player)
    player = player or (getPlayer and getPlayer() or nil)
    local okAge, ageReason = WBPM.isAdultAllowed(player)
    if not okAge then
        log("Blocked startPregnancy for " .. playerName(player) .. ": " .. tostring(ageReason))
        say(player, "Pregnancy start blocked: adult-only safety gate.")
        return false
    end

    local female, femaleReason = isFemaleCharacter(player)
    if female ~= true then
        local stale = getModData(player)
        if stale then
            stale.active = false
            stale.month = 0
            stale.invalidCarrierReason = tostring(femaleReason)
        end
        if Render and Render.Clear then pcall(function() Render.Clear(player) end) end
        log("Blocked startPregnancy for non-female carrier target=" .. playerName(player) .. " reason=" .. tostring(femaleReason))
        return false
    end

    local data = getModData(player)
    if data then
        data.active = true
        data.month = 1
        data.conceptionWorldAgeHours = getWorldAgeHours()
        data.startedBy = "WolfBondPregnancyMorphBridge"
        data.overlayLockEnabled = WBPM.SETTINGS.overlayLockEnabled
    end
    WBPM.applyProfile(player, 1, "startPregnancy")
    WBPM.printMonthlyChatter(player, 1, "startPregnancy")
    return true
end

function WBPM.endPregnancy(player, resetVisual)
    player = player or (getPlayer and getPlayer() or nil)
    local data = getModData(player)
    if data then
        data.active = false
        data.month = 0
        data.debugMonthOverride = false
        data.debugMonthOverrideReason = nil
        data.restoredAfterSwitch = false
        data.lastAppliedMonth = 0
        data.lastProfileLabel = "Postpartum / neutral"
        data.endedWorldAgeHours = getWorldAgeHours()
    end

    -- HF67B: spouse swapping is retired.  The old name-keyed rescue cache could
    -- resurrect month 9 immediately after a successful birth reset.
    if player then
        WBPM._recentPregnancyByName[playerName(player)] = nil
    end

    if Render and Render.Clear then Render.Clear(player) end
    -- Birth/postpartum dialogue is owned by the family/pregnancy feature layer.
    -- Do not speak developer-facing morph status here.
    if resetVisual == true then
        log("Pregnancy morph reset target=" .. playerName(player) .. " cacheCleared=true")
    else
        log("Pregnancy morph ended target=" .. playerName(player) .. " cacheCleared=true")
    end
    return true
end

function WBPM.advanceMonth(player)
    player = player or (getPlayer and getPlayer() or nil)
    local data = getModData(player)
    local current = 0
    if data then current = clampMonth(data.month or 0) end
    local nextMonth = current + 1
    if nextMonth > 9 then nextMonth = 9 end
    return WBPM.setMonth(player, nextMonth, "advanceMonth")
end

function WBPM.updateMonthFromTime(player, forceApply)
    player = player or (getPlayer and getPlayer() or nil)
    local data = getModData(player)
    if not data or not data.active then return false end

    if data.debugMonthOverride == true then
        return false
    end

    if not data.conceptionWorldAgeHours then
        data.conceptionWorldAgeHours = getWorldAgeHours()
    end

    local elapsed = math.max(0, getWorldAgeHours() - (tonumber(data.conceptionWorldAgeHours) or getWorldAgeHours()))
    local cfg = WolfBondPrivatePlatform and WolfBondPrivatePlatform.Config or nil
    local durationDays = tonumber(cfg and cfg.PregnancyDurationDays) or 90
    local daysPerMonth = durationDays / 9
    local computed = math.floor(elapsed / (daysPerMonth * 24)) + 1
    computed = clampMonth(computed)
    if computed < 1 then computed = 1 end

    if forceApply or computed ~= clampMonth(data.month or 0) then
        data.month = computed
        WBPM.applyProfile(player, computed, "timeProgression")
        WBPM.printMonthlyChatter(player, computed, "timeProgression")
        return true
    end

    return false
end

function WBPM.setMonthForAll(month, reason)
    local count = 0
    for _, p in ipairs(WBPM.getCandidatePlayers()) do
        if WBPM.setMonth(p, month, reason or "setMonthForAll", { debugOverride = true }) then
            count = count + 1
        end
    end
    log("setMonthForAll month=" .. tostring(month) .. " appliedCount=" .. tostring(count))
    return count
end

function WBPM.applyCurrentForAll(reason, opts)
    local count = 0
    for _, p in ipairs(WBPM.getCandidatePlayers()) do
        local data = getModData(p)
        if data and data.active then
            if WBPM.applyCurrent(p, reason or "applyCurrentForAll", opts) then
                count = count + 1
            end
        end
    end
    log("applyCurrentForAll appliedCount=" .. tostring(count) .. " reason=" .. tostring(reason))
    return count
end

function WBPM.setSupportBonesEnabled(enabled)
    WBPM.SETTINGS.applySupportBones = enabled == true
    log("Support bones enabled=" .. tostring(WBPM.SETTINGS.applySupportBones))
    return WBPM.SETTINGS.applySupportBones
end

function WBPM.setOverlayLockEnabled(enabled)
    WBPM.SETTINGS.overlayLockEnabled = enabled == true
    log("Overlay lock/reapply enabled=" .. tostring(WBPM.SETTINGS.overlayLockEnabled))
    return WBPM.SETTINGS.overlayLockEnabled
end

function WBPM.getStatusText(player)
    player = player or (getPlayer and getPlayer() or nil)
    local data = getModData(player)
    local month = 0
    if data then month = clampMonth(data.month or 0) end
    local profile = WBPM.getProfileForPlayer(player, month)
    local active = data and data.active or false
    return "target=" .. playerName(player)
        .. " active=" .. tostring(active)
        .. " month=" .. tostring(month)
        .. " label=" .. tostring(profile.label)
        .. " nausea=" .. tostring(profile.nausea)
        .. " fatigue=" .. tostring(profile.fatigue)
        .. " appetite=" .. tostring(profile.appetite)
        .. " stress=" .. tostring(profile.stress)
        .. " comfort=" .. tostring(profile.comfort)
        .. " pain=" .. tostring(profile.pain)
        .. " bladder=" .. tostring(profile.bladder)
end

function WBPM.printStatus(player)
    player = player or (getPlayer and getPlayer() or nil)
    local status = WBPM.getStatusText(player)
    log("Status: " .. status)
    local data = getModData(player)
    if data then
        log("Stored conceptionWorldAgeHours=" .. tostring(data.conceptionWorldAgeHours)
            .. " lastAppliedMonth=" .. tostring(data.lastAppliedMonth)
            .. " lastApplyReason=" .. tostring(data.lastApplyReason)
            .. " overlayLock=" .. tostring(data.overlayLockEnabled)
            .. " supportBones=" .. tostring(data.applySupportBones)
            .. " debugMonthOverride=" .. tostring(data.debugMonthOverride)
            .. " debugReason=" .. tostring(data.debugMonthOverrideReason))
    end
    say(player, "Pregnancy morph status printed to console.")
end

function WBPM.printAllCandidates()
    local all = WBPM.getCandidatePlayers()
    log("Candidate player count=" .. tostring(#all))
    for i, p in ipairs(all) do
        log("Candidate[" .. tostring(i) .. "] name=" .. playerName(p)
            .. " key=" .. playerKey(p)
            .. " local=" .. tostring(isLocalPlayer(p))
            .. " profession=" .. tostring(getDescriptorProfession(p)))
    end
end

function WBPM.printMonthlyChatter(player, month, reason)
    player = player or (getPlayer and getPlayer() or nil)
    month = clampMonth(month)
    if month < 1 then
        log("No monthly chatter for month " .. tostring(month))
        return
    end

    local pack = WBPM.MONTH_CHATTER[month]
    local profile = WBPM.MONTH_PROFILES[month]
    if not pack then return end

    local medical = isMedicalProfession(player)
    log("Chatterbox month=" .. tostring(month) .. " reason=" .. tostring(reason or "manual") .. " target=" .. playerName(player))
    log("[Support] " .. tostring(pack.support))
    log("[Education] " .. tostring(pack.lay))
    if medical then
        log("[MedicalProfession] " .. tostring(pack.medical))
    else
        log("[MedicalProfession hidden unless doctor/nurse] " .. tostring(pack.medical))
    end
    if profile then
        log("[MoodPreview] nausea=" .. tostring(profile.nausea)
            .. " fatigue=" .. tostring(profile.fatigue)
            .. " appetite=" .. tostring(profile.appetite)
            .. " stress=" .. tostring(profile.stress)
            .. " comfort=" .. tostring(profile.comfort)
            .. " pain=" .. tostring(profile.pain)
            .. " bladder=" .. tostring(profile.bladder))
    end

    -- HF67A: spoken pregnancy dialogue is owned by PregnancyFeatureBridge, which
    -- knows the confirmed carrier and partner roles. MorphBridge logs only.
end

-- Lightweight mood preview hook. Real MoodleFramework implementation should live in a separate module
-- once the visual overlay is stable.
function WBPM.getMoodPreview(player)
    local data = getModData(player)
    local month = data and clampMonth(data.month or 0) or 0
    local profile = WBPM.getProfileForPlayer(player, month)
    return {
        month = month,
        label = profile.label,
        nausea = profile.nausea,
        fatigue = profile.fatigue,
        appetite = profile.appetite,
        stress = profile.stress,
        comfort = profile.comfort,
        pain = profile.pain,
        bladder = profile.bladder,
    }
end


-- ---------------------------------------------------------------------------
-- v0.5 Marriage Manage female pregnancy shape tuner
-- ---------------------------------------------------------------------------

WBPM.TUNER_BONES = {
    -- v0.5: DressFront bones tested as long-dress cloth helpers. Keep them available,
    -- but do not apply them unless support/dress helpers are enabled.
    { key = "front",  label = "Dress Cloth Front / DressFront",       bone = "Bip01_DressFront",   min = 0.30, max = 3.00, step = 0.05, def = 1.00, support = true  },
    { key = "front02",label = "Dress Cloth Lower / DressFront02",     bone = "Bip01_DressFront02", min = 0.30, max = 3.00, step = 0.05, def = 1.00, support = true  },

    -- Main pregnancy-body proxy. These expand in all directions, but they are the
    -- first confirmed body-impacting abdomen controls.
    { key = "spine",  label = "Lower Abdomen Proxy / Spine",          bone = "Bip01_Spine",        min = 0.30, max = 4.00, step = 0.05, def = 1.00, support = false },
    { key = "spine1", label = "Upper Abdomen Proxy / Spine1",         bone = "Bip01_Spine1",       min = 0.30, max = 3.50, step = 0.05, def = 1.00, support = false },

    -- Optional balancing/support controls. These are more likely to affect butt/hips/back.
    { key = "pelvis", label = "Pelvis / Hip Support",                 bone = "Bip01_Pelvis",       min = 0.30, max = 3.00, step = 0.05, def = 1.00, support = true  },
    { key = "back",   label = "Dress/Back Counter / DressBack",       bone = "Bip01_DressBack",    min = 0.30, max = 3.00, step = 0.05, def = 1.00, support = true  },
    { key = "back02", label = "Dress/Low Back Counter / DressBack02", bone = "Bip01_DressBack02",  min = 0.30, max = 3.00, step = 0.05, def = 1.00, support = true  },
}

function WBPM.getDefaultTunerValues(month)
    month = clampMonth(month or 1)
    local p = WBPM.MONTH_PROFILES[month] or WBPM.MONTH_PROFILES[1]
    return {
        front = tonumber(p.front) or 1.0,
        front02 = tonumber(p.front02) or 1.0,
        back = tonumber(p.back) or 1.0,
        back02 = tonumber(p.back02) or 1.0,
        pelvis = tonumber(p.pelvis) or 1.0,
        spine = tonumber(p.spine) or 1.0,
        spine1 = tonumber(p.spine1) or 1.0,
        customSupportBones = false,
    }
end

function WBPM.getCurrentTunerValues(player, month)
    month = clampMonth(month or 1)
    local p = WBPM.getProfileForPlayer(player, month)
    return {
        front = tonumber(p.front) or 1.0,
        front02 = tonumber(p.front02) or 1.0,
        back = tonumber(p.back) or 1.0,
        back02 = tonumber(p.back02) or 1.0,
        pelvis = tonumber(p.pelvis) or 1.0,
        spine = tonumber(p.spine) or 1.0,
        spine1 = tonumber(p.spine1) or 1.0,
        customSupportBones = p.customSupportBones == true,
    }
end

function WBPM.applyTunerValues(player, values, reason)
    player = player or (getPlayer and getPlayer() or nil)
    if not player or not values then return false end

    local okHooks, hookReason = hasRenderHooks()
    if not okHooks then
        log("Cannot apply tuner values: " .. tostring(hookReason))
        return false
    end

    local okAge, ageReason = WBPM.isAdultAllowed(player)
    if not okAge then
        log("Blocked tuner apply for " .. playerName(player) .. ": " .. tostring(ageReason))
        return false
    end

    local okFemale, femaleReason = isFemaleCharacter(player)
    if not okFemale then
        log("Blocked tuner apply for " .. playerName(player) .. ": female-only tuner (" .. tostring(femaleReason) .. ")")
        say(player, "Pregnancy shape tuner is female-only.")
        return false
    end

    local applySupport = values.customSupportBones == true
    local changed = 0

    for _, entry in ipairs(WBPM.TUNER_BONES) do
        if (not entry.support) or applySupport then
            local v = tonumber(values[entry.key]) or entry.def or 1.0
            if setBoneScaleForPlayerOrLocal(player, entry.bone, v, true) then
                changed = changed + 1
            end
        end
    end

    log("Applied shape tuner preview changedBones=" .. tostring(changed)
        .. " target=" .. playerName(player)
        .. " reason=" .. tostring(reason or "shapeTunerPreview")
        .. " support=" .. tostring(applySupport)
        .. " front=" .. tostring(values.front)
        .. " front02=" .. tostring(values.front02)
        .. " spine=" .. tostring(values.spine)
        .. " spine1=" .. tostring(values.spine1)
        .. " pelvis=" .. tostring(values.pelvis))
    return changed > 0
end

function WBPM.printCustomStageLine(player, month)
    month = clampMonth(month or 1)
    local values = WBPM.getCurrentTunerValues(player, month)
    log("CUSTOM_STAGE month=" .. tostring(month)
        .. " front=" .. tostring(values.front)
        .. " front02=" .. tostring(values.front02)
        .. " back=" .. tostring(values.back)
        .. " back02=" .. tostring(values.back02)
        .. " pelvis=" .. tostring(values.pelvis)
        .. " spine=" .. tostring(values.spine)
        .. " spine1=" .. tostring(values.spine1)
        .. " support=" .. tostring(values.customSupportBones))
end

WBPM.ShapeTunerPanel = WBPM.ShapeTunerPanel or ISPanel:derive("WBPM.ShapeTunerPanel")

function WBPM.ShapeTunerPanel:new(x, y, w, h, player, targetLabel)
    local o = ISPanel.new(self, x, y, w, h)
    o.player = player
    o.targetLabel = targetLabel or playerName(player)
    o.sliders = {}
    o.month = 4
    o.values = WBPM.getCurrentTunerValues(player, o.month)
    o.moveWithMouse = true
    o.backgroundColor = { r = 0, g = 0, b = 0, a = 0.88 }
    o.borderColor = { r = 0.7, g = 0.7, b = 0.7, a = 1.0 }
    return o
end

function WBPM.ShapeTunerPanel:initialise()
    ISPanel.initialise(self)
end

function WBPM.ShapeTunerPanel:createChildren()
    local x = 16
    local y = 12
    local labelW = 215
    local sliderW = self.width - labelW - 48
    local rowH = 31

    local title = ISLabel:new(x, y, 22, "Marriage Manage - Female Pregnancy Shape Tuner v0.5", 1, 1, 1, 1, UIFont.Medium, true)
    title:initialise()
    self:addChild(title)
    y = y + 28

    local target = ISLabel:new(x, y, 18, "Target: " .. tostring(self.targetLabel), 0.9, 0.9, 0.9, 1, UIFont.Small, false)
    target:initialise()
    self:addChild(target)
    y = y + 24

    local monthLbl = ISLabel:new(x, y + 3, 18, "Stage / Month", 0.85, 0.85, 0.85, 1, UIFont.Small, false)
    monthLbl:initialise()
    self:addChild(monthLbl)

    local combo = ISComboBox:new(x + labelW, y, sliderW, 22, self, WBPM.ShapeTunerPanel.onMonthChange, nil, nil)
    combo:initialise()
    for i = 1, 9 do combo:addOption("Month " .. tostring(i)) end
    combo:setSelected(self.month)
    self:addChild(combo)
    self.monthCombo = combo
    y = y + rowH + 6

    local support = ISTickBox:new(x + labelW, y, 260, 20, "", self, nil)
    support:initialise()
    support:addOption("Apply support bones live/save")
    support.selected[1] = self.values.customSupportBones == true or WBPM.SETTINGS.shapeTunerSupportBonesDefault == true
    self:addChild(support)
    self.supportTick = support
    y = y + rowH

    for _, entry in ipairs(WBPM.TUNER_BONES) do
        local lbl = ISLabel:new(x, y + 4, 18, entry.label, 0.85, 0.85, 0.85, 1, UIFont.Small, false)
        lbl:initialise()
        self:addChild(lbl)

        local slider = ISSliderPanel:new(x + labelW, y, sliderW, 22, self, WBPM.ShapeTunerPanel.onSliderChange, nil)
        slider:initialise()
        slider.tunerKey = entry.key
        slider:setValues(entry.min, entry.max, entry.step, entry.step, true)
        slider:setCurrentValue(tonumber(self.values[entry.key]) or entry.def or 1.0, true)
        slider:setDoButtons(true)
        self:addChild(slider)
        self.sliders[entry.key] = slider

        y = y + rowH
    end

    local btnY = self.height - 96
    local btnW = math.floor((self.width - 48) / 3)

    local applyBtn = ISButton:new(16, btnY, btnW, 26, "Apply Preview", self, WBPM.ShapeTunerPanel.onApplyPreview)
    applyBtn:initialise(); applyBtn:instantiate(); self:addChild(applyBtn)

    local saveBtn = ISButton:new(24 + btnW, btnY, btnW, 26, "Save to Month", self, WBPM.ShapeTunerPanel.onSaveMonth)
    saveBtn:initialise(); saveBtn:instantiate(); self:addChild(saveBtn)

    local printBtn = ISButton:new(32 + btnW * 2, btnY, btnW, 26, "Print Stage", self, WBPM.ShapeTunerPanel.onPrintStage)
    printBtn:initialise(); printBtn:instantiate(); self:addChild(printBtn)

    btnY = btnY + 34

    local loadBtn = ISButton:new(16, btnY, btnW, 26, "Load Month", self, WBPM.ShapeTunerPanel.onLoadMonth)
    loadBtn:initialise(); loadBtn:instantiate(); self:addChild(loadBtn)

    local resetBtn = ISButton:new(24 + btnW, btnY, btnW, 26, "Reset Bones", self, WBPM.ShapeTunerPanel.onResetBones)
    resetBtn:initialise(); resetBtn:instantiate(); self:addChild(resetBtn)

    local closeBtn = ISButton:new(32 + btnW * 2, btnY, btnW, 26, "Close", self, WBPM.ShapeTunerPanel.onClose)
    closeBtn:initialise(); closeBtn:instantiate(); self:addChild(closeBtn)
end

function WBPM.ShapeTunerPanel:isSupportEnabled()
    return self.supportTick and self.supportTick.selected and self.supportTick.selected[1] == true
end

function WBPM.ShapeTunerPanel:readValues()
    local values = {}
    for _, entry in ipairs(WBPM.TUNER_BONES) do
        local sl = self.sliders[entry.key]
        if sl and sl.getCurrentValue then
            values[entry.key] = sl:getCurrentValue()
        elseif sl and sl.currentValue then
            values[entry.key] = sl.currentValue
        else
            values[entry.key] = entry.def or 1.0
        end
    end
    values.customSupportBones = self:isSupportEnabled()
    return values
end

function WBPM.ShapeTunerPanel:loadValues(values)
    values = values or {}
    for _, entry in ipairs(WBPM.TUNER_BONES) do
        local sl = self.sliders[entry.key]
        if sl then
            sl:setCurrentValue(tonumber(values[entry.key]) or entry.def or 1.0, true)
        end
    end
    if self.supportTick then
        self.supportTick.selected[1] = values.customSupportBones == true
    end
end

function WBPM.ShapeTunerPanel:onMonthChange()
    if self.monthCombo and self.monthCombo.selected then
        self.month = clampMonth(self.monthCombo.selected)
        if self.month < 1 then self.month = 1 end
    end
end

function WBPM.ShapeTunerPanel:onSliderChange(newVal, sliderRef)
    if not sliderRef then return end
    self.values = self:readValues()
    WBPM.applyTunerValues(self.player, self.values, "shapeTunerLiveSlider")
end

function WBPM.ShapeTunerPanel:onApplyPreview()
    self.values = self:readValues()
    WBPM.applyTunerValues(self.player, self.values, "shapeTunerApplyPreview")
end

function WBPM.ShapeTunerPanel:onSaveMonth()
    self:onMonthChange()
    self.values = self:readValues()
    if WBPM.saveCustomProfile(self.player, self.month, self.values, "shapeTunerSaveMonth") then
        WBPM.setMonth(self.player, self.month, "shapeTunerSaveMonth", { debugOverride = true })
        say(self.player, "Pregnancy shape saved to month " .. tostring(self.month) .. ".")
    end
end

function WBPM.ShapeTunerPanel:onPrintStage()
    self:onMonthChange()
    self.values = self:readValues()
    WBPM.saveCustomProfile(self.player, self.month, self.values, "shapeTunerPrintTemp")
    WBPM.printCustomStageLine(self.player, self.month)
    say(self.player, "Pregnancy shape stage printed to console.")
end

function WBPM.ShapeTunerPanel:onLoadMonth()
    self:onMonthChange()
    local values = WBPM.getCurrentTunerValues(self.player, self.month)
    self:loadValues(values)
    WBPM.applyTunerValues(self.player, values, "shapeTunerLoadMonth")
end

function WBPM.ShapeTunerPanel:onResetBones()
    writeResetBones(self.player, false)
    self:loadValues(WBPM.getDefaultTunerValues(self.month))
    say(self.player, "Pregnancy tuner bones reset.")
end

function WBPM.ShapeTunerPanel:onClose()
    self:removeFromUIManager()
    WBPM._shapeTunerWindow = nil
end

function WBPM.openShapeTuner(player, targetLabel)
    player = player or (getPlayer and getPlayer() or nil)
    if not player then
        log("Cannot open shape tuner: no target player.")
        return false
    end

    local okFemale, femaleReason = isFemaleCharacter(player)
    if not okFemale then
        log("Cannot open shape tuner for " .. playerName(player) .. ": " .. tostring(femaleReason))
        say(player, "Pregnancy shape tuner is female-only.")
        return false
    end

    local w, h = 660, 455
    local x, y = 120, 90
    if getCore then
        local core = getCore()
        if core then
            x = math.max(20, math.floor((core:getScreenWidth() - w) / 2))
            y = math.max(20, math.floor((core:getScreenHeight() - h) / 2))
        end
    end

    if WBPM._shapeTunerWindow then
        WBPM._shapeTunerWindow:removeFromUIManager()
        WBPM._shapeTunerWindow = nil
    end

    local panel = WBPM.ShapeTunerPanel:new(x, y, w, h, player, targetLabel or playerName(player))
    panel:initialise()
    panel:addToUIManager()
    WBPM._shapeTunerWindow = panel

    log("Opened female pregnancy shape tuner target=" .. playerName(player)
        .. " sexGate=" .. tostring(femaleReason))
    return true
end


local overlayTick = 0
local switchLastSignature = nil
local switchBurstQueue = {}

local function activeSwitchSignature()
    local p = getPlayer and getPlayer() or nil
    if not p then return "no-active-player" end

    local female = "unknown"
    if p.isFemale then
        local ok, result = pcall(function() return p:isFemale() end)
        if ok then female = tostring(result) end
    end

    local roleId = nil
    local root = rootModData(p)
    if root then
        roleId = root.WolfBondRole or root.WolfCompanionRole
    end

    return tostring(playerName(p)) .. "|female=" .. tostring(female) .. "|role=" .. tostring(roleId or "nil")
end

local function restoreRecentPregnancyState(player, reason)
    -- HF67B: legacy spouse/body switching recovery is intentionally retired.
    -- The fixed married-couple model keeps actor identity stable, so pregnancy
    -- visuals may only be rebuilt from authoritative pregnancy state.
    return false
end

local function reapplyPregnancyOverlayNow(reason, silent)
    local applied = 0

    local active = getPlayer and getPlayer() or nil
    if active then
        local female = isFemaleCharacter(active)
        if female == true then
            WBPM.syncFromPregnancyCore(active,
                tostring(reason or "switch") .. "_syncActive")
            restoreRecentPregnancyState(active, reason)
            local data = getModData(active)
            if data and data.active and clampMonth(data.month or 0) > 0 then
                if WBPM.applyCurrent(active,
                    reason or "immediateOverlayReapply",
                    { silent = silent ~= false }) then
                    applied = applied + 1
                end
            end
        else
            local data = getModData(active)
            if data and (data.active == true
                or clampMonth(data.month or 0) > 0) then
                WBPM.syncFromPregnancyCore(active,
                    tostring(reason or "switch") .. "_clearInvalidActive")
            end
        end
    end

    for _, p in ipairs(WBPM.getCandidatePlayers()) do
        if p ~= active then
            local female = isFemaleCharacter(p)
            if female == true then
                WBPM.syncFromPregnancyCore(p,
                    tostring(reason or "switch") .. "_syncCandidate")
                restoreRecentPregnancyState(p, reason)
                local data = getModData(p)
                if data and data.active and clampMonth(data.month or 0) > 0 then
                    if WBPM.applyCurrent(p,
                        reason or "candidateOverlayReapply",
                        { silent = silent ~= false }) then
                        applied = applied + 1
                    end
                end
            else
                local data = getModData(p)
                if data and (data.active == true
                    or clampMonth(data.month or 0) > 0) then
                    WBPM.syncFromPregnancyCore(p,
                        tostring(reason or "switch") .. "_clearInvalidCandidate")
                end
            end
        end
    end

    if applied > 0 and silent == false then
        log("Immediate pregnancy overlay reapply appliedCount=" .. tostring(applied)
            .. " reason=" .. tostring(reason or "manual"))
    end

    return applied
end

-- HF35: legacy body-profile hook bridge retired.
WBPM._hardLockPatched = {}
WBPM._hardLockInstallAttempts = 0

function WBPM.installHardProfileLockHooks(reason)
    return 0
end

function WBPM.setHardProfileLockEnabled(enabled)
    WBPM.SETTINGS.hardProfileLockEnabled = false
    log("MarriageModelZ profile lock remains retired; HF67 uses only the actor-specific TDDUP Java render bridge.")
    return false
end

local function anyPregnancyOverlayActive()
    for _, p in ipairs(WBPM.getCandidatePlayers()) do
        local data = getModData(p)
        if data and data.active and clampMonth(data.month or 0) > 0 then
            return true
        end
    end
    return false
end

function WBPM.queueActiveSwitchOverlayBurst(reason)
    if not WBPM.SETTINGS.switchBurstEnabled then return false end
    switchBurstQueue = {}
    local delays = WBPM.SETTINGS.switchBurstDelays or { 1, 3, 6, 10, 15, 30, 60, 90 }
    for _, d in ipairs(delays) do
        local n = tonumber(d)
        if n and n >= 0 then
            switchBurstQueue[#switchBurstQueue + 1] = { ticks = n, reason = tostring(reason or "activeSwitch") }
        end
    end
    log("Queued active-switch pregnancy overlay burst count=" .. tostring(#switchBurstQueue)
        .. " reason=" .. tostring(reason or "activeSwitch"))
    return true
end

local function processSwitchBurstQueue()
    if #switchBurstQueue <= 0 then return end

    for i = #switchBurstQueue, 1, -1 do
        local item = switchBurstQueue[i]
        item.ticks = (tonumber(item.ticks) or 0) - 1
        if item.ticks <= 0 then
            reapplyPregnancyOverlayNow("activeSwitchBurst_" .. tostring(item.reason or "queued"), true)
            table.remove(switchBurstQueue, i)
        end
    end
end

local function detectActiveSwitch()
    local sig = activeSwitchSignature()
    if not switchLastSignature then
        switchLastSignature = sig
        return false
    end

    if sig ~= switchLastSignature then
        local old = switchLastSignature
        switchLastSignature = sig
        log("Active player/profile signature changed. old=" .. tostring(old) .. " new=" .. tostring(sig))
        reapplyPregnancyOverlayNow("activeSwitchImmediate", true)
        WBPM.queueActiveSwitchOverlayBurst("activeSwitch")
        return true
    end

    return false
end

local function scheduledPregnancyRefresh()
    for _, player in ipairs(WBPM.getCandidatePlayers()) do
        local data = getModData(player)
        if data and data.active then
            WBPM.updateMonthFromTime(player, false)
        end
    end
    if WBPM.SETTINGS.overlayLockEnabled then
        reapplyPregnancyOverlayNow("direct_scheduled_refresh", true)
    end
end

local function addMonthSetSubmenu(parentMenu, rootOption, targetMode, playerIndex, worldObjects)
    local monthMenu = ISContextMenu:getNew(parentMenu)
    parentMenu:addSubMenu(rootOption, monthMenu)
    for month = 0, 9 do
        local m = month
        local profile = WBPM.MONTH_PROFILES[m]
        monthMenu:addOption("Set Month " .. tostring(m) .. " - " .. tostring(profile.label), worldObjects, function()
            if targetMode == "all" then
                WBPM.setMonthForAll(m, "contextMenuAll") -- setMonthForAll marks debug override per-player in v0.3
            elseif targetMode == "inactive" then
                local p = WBPM.getInactiveCandidate()
                if p then WBPM.setMonth(p, m, "contextMenuInactive", { debugOverride = true }) else log("No inactive spouse/candidate found.") end
            else
                WBPM.setMonth(getSpecificPlayerSafe(playerIndex) or (getPlayer and getPlayer() or nil), m, "contextMenuActive", { debugOverride = true })
            end
        end)
    end
end

local function addProfilePrintSubmenu(parentMenu, rootOption, worldObjects)
    local profileMenu = ISContextMenu:getNew(parentMenu)
    parentMenu:addSubMenu(rootOption, profileMenu)
    for month = 0, 9 do
        local m = month
        local p = WBPM.MONTH_PROFILES[m]
        profileMenu:addOption("Print Month " .. tostring(m) .. " profile", worldObjects, function()
            log("Month " .. tostring(m) .. " profile: " .. tostring(p.label)
                .. " front=" .. tostring(p.front)
                .. " front02=" .. tostring(p.front02)
                .. " back=" .. tostring(p.back)
                .. " back02=" .. tostring(p.back02)
                .. " pelvis=" .. tostring(p.pelvis)
                .. " spine=" .. tostring(p.spine)
                .. " spine1=" .. tostring(p.spine1)
                .. " supportBonesCurrently=" .. tostring(WBPM.SETTINGS.applySupportBones)
                .. " note=" .. tostring(p.note))
        end)
    end
end

local function addTargetSubmenu(parentMenu, rootOption, targetMode, playerIndex, worldObjects)
    local menu = ISContextMenu:getNew(parentMenu)
    parentMenu:addSubMenu(rootOption, menu)

    menu:addOption("Print Status", worldObjects, function()
        if targetMode == "all" then
            for _, p in ipairs(WBPM.getCandidatePlayers()) do WBPM.printStatus(p) end
        elseif targetMode == "inactive" then
            local p = WBPM.getInactiveCandidate()
            if p then WBPM.printStatus(p) else log("No inactive spouse/candidate found.") end
        else
            WBPM.printStatus(getSpecificPlayerSafe(playerIndex) or (getPlayer and getPlayer() or nil))
        end
    end)

    menu:addOption("Open Female Shape Tuner", worldObjects, function()
        if targetMode == "inactive" then
            local p = WBPM.getInactiveCandidate()
            if p then WBPM.openShapeTuner(p, "Inactive Spouse/Candidate") else log("No inactive spouse/candidate found.") end
        elseif targetMode == "all" then
            local p = WBPM.getInactiveCandidate() or (getSpecificPlayerSafe(playerIndex) or (getPlayer and getPlayer() or nil))
            if p then WBPM.openShapeTuner(p, "Pair Candidate") else log("No candidate found.") end
        else
            WBPM.openShapeTuner(getSpecificPlayerSafe(playerIndex) or (getPlayer and getPlayer() or nil), "Active Player")
        end
    end)

    menu:addOption("Clear Debug Month Override", worldObjects, function()
        if targetMode == "all" then
            for _, p in ipairs(WBPM.getCandidatePlayers()) do WBPM.clearDebugMonthOverride(p) end
        elseif targetMode == "inactive" then
            local p = WBPM.getInactiveCandidate()
            if p then WBPM.clearDebugMonthOverride(p) else log("No inactive spouse/candidate found.") end
        else
            WBPM.clearDebugMonthOverride(getSpecificPlayerSafe(playerIndex) or (getPlayer and getPlayer() or nil))
        end
    end)

    menu:addOption("Start Pregnancy at Month 1", worldObjects, function()
        if targetMode == "all" then
            for _, p in ipairs(WBPM.getCandidatePlayers()) do WBPM.startPregnancy(p) end
        elseif targetMode == "inactive" then
            local p = WBPM.getInactiveCandidate()
            if p then WBPM.startPregnancy(p) else log("No inactive spouse/candidate found.") end
        else
            WBPM.startPregnancy(getSpecificPlayerSafe(playerIndex) or (getPlayer and getPlayer() or nil))
        end
    end)

    menu:addOption("Advance +1 Month", worldObjects, function()
        if targetMode == "all" then
            for _, p in ipairs(WBPM.getCandidatePlayers()) do WBPM.advanceMonth(p) end
        elseif targetMode == "inactive" then
            local p = WBPM.getInactiveCandidate()
            if p then WBPM.advanceMonth(p) else log("No inactive spouse/candidate found.") end
        else
            WBPM.advanceMonth(getSpecificPlayerSafe(playerIndex) or (getPlayer and getPlayer() or nil))
        end
    end)

    menu:addOption("Apply Current Month Visual", worldObjects, function()
        if targetMode == "all" then
            WBPM.applyCurrentForAll("contextApplyAll")
        elseif targetMode == "inactive" then
            local p = WBPM.getInactiveCandidate()
            if p then WBPM.applyCurrent(p, "contextApplyInactive") else log("No inactive spouse/candidate found.") end
        else
            WBPM.applyCurrent(getSpecificPlayerSafe(playerIndex) or (getPlayer and getPlayer() or nil), "contextApplyActive")
        end
    end)

    local setRoot = menu:addOption("Set Pregnancy Month", worldObjects, nil)
    addMonthSetSubmenu(menu, setRoot, targetMode, playerIndex, worldObjects)

    menu:addOption("Print Current Month Chatter", worldObjects, function()
        local function printFor(p)
            local data = getModData(p)
            local month = data and clampMonth(data.month or 0) or 0
            WBPM.printMonthlyChatter(p, month, "manualChatter")
        end
        if targetMode == "all" then
            for _, p in ipairs(WBPM.getCandidatePlayers()) do printFor(p) end
        elseif targetMode == "inactive" then
            local p = WBPM.getInactiveCandidate()
            if p then printFor(p) else log("No inactive spouse/candidate found.") end
        else
            printFor(getSpecificPlayerSafe(playerIndex) or (getPlayer and getPlayer() or nil))
        end
    end)

    menu:addOption("End Pregnancy - leave visuals alone", worldObjects, function()
        if targetMode == "all" then
            for _, p in ipairs(WBPM.getCandidatePlayers()) do WBPM.endPregnancy(p, false) end
        elseif targetMode == "inactive" then
            local p = WBPM.getInactiveCandidate()
            if p then WBPM.endPregnancy(p, false) else log("No inactive spouse/candidate found.") end
        else
            WBPM.endPregnancy(getSpecificPlayerSafe(playerIndex) or (getPlayer and getPlayer() or nil), false)
        end
    end)

    menu:addOption("Force Reset Overlay Bones to 1.0", worldObjects, function()
        if targetMode == "all" then
            for _, p in ipairs(WBPM.getCandidatePlayers()) do WBPM.endPregnancy(p, true) end
        elseif targetMode == "inactive" then
            local p = WBPM.getInactiveCandidate()
            if p then WBPM.endPregnancy(p, true) else log("No inactive spouse/candidate found.") end
        else
            WBPM.endPregnancy(getSpecificPlayerSafe(playerIndex) or (getPlayer and getPlayer() or nil), true)
        end
    end)
end

local function onFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if not (WBPM and WBPM.ContextDebugVisible == true) then return end -- p5h: hidden; use TDDUP Dev Tools or WolfBond Debug / Archive fallback

    local player = getSpecificPlayerSafe(playerIndex) or (getPlayer and getPlayer() or nil)
    local okHooks, hookReason = hasRenderHooks()

    local rootOption = context:addOption("Pregnancy Morph Debug", worldObjects, nil)
    local subMenu = ISContextMenu:getNew(context)
    context:addSubMenu(rootOption, subMenu)

    subMenu:addOption("Print Candidate Players", worldObjects, function()
        WBPM.printAllCandidates()
    end)

    subMenu:addOption("Print Active Player Bone Probe", worldObjects, function()
        WBPM.printBoneProbe(player)
    end)

    subMenu:addOption("Marriage Manage: Female Shape Tuner - Active", worldObjects, function()
        WBPM.openShapeTuner(player, "Active Player")
    end)

    subMenu:addOption("Marriage Manage: Female Shape Tuner - Inactive Spouse/Candidate", worldObjects, function()
        local p = WBPM.getInactiveCandidate()
        if p then
            WBPM.openShapeTuner(p, "Inactive Spouse/Candidate")
        else
            log("No inactive spouse/candidate found for pregnancy shape tuner.")
        end
    end)

    subMenu:addOption("Clear Debug Month Override - All Candidates", worldObjects, function()
        for _, p in ipairs(WBPM.getCandidatePlayers()) do
            WBPM.clearDebugMonthOverride(p)
        end
    end)

    if not okHooks then
        subMenu:addOption("HF67 Java render provider unavailable: " .. tostring(hookReason), worldObjects, nil)
        return
    end

    local activeRoot = subMenu:addOption("Target Active Player", worldObjects, nil)
    addTargetSubmenu(subMenu, activeRoot, "active", playerIndex, worldObjects)

    local inactiveRoot = subMenu:addOption("Target Inactive Spouse/Candidate", worldObjects, nil)
    addTargetSubmenu(subMenu, inactiveRoot, "inactive", playerIndex, worldObjects)

    local allRoot = subMenu:addOption("Target All Pair Candidates", worldObjects, nil)
    addTargetSubmenu(subMenu, allRoot, "all", playerIndex, worldObjects)

    subMenu:addOption("Overlay Lock/Reapply: " .. tostring(WBPM.SETTINGS.overlayLockEnabled), worldObjects, function()
        WBPM.setOverlayLockEnabled(not WBPM.SETTINGS.overlayLockEnabled)
    end)

    subMenu:addOption("Support Bones: " .. tostring(WBPM.SETTINGS.applySupportBones) .. " (butt/hip/back)", worldObjects, function()
        WBPM.setSupportBonesEnabled(not WBPM.SETTINGS.applySupportBones)
    end)

    local printRoot = subMenu:addOption("Print Month Profiles", worldObjects, nil)
    addProfilePrintSubmenu(subMenu, printRoot, worldObjects)
end

if Events and Events.OnFillWorldObjectContextMenu and WBPM.ContextDebugVisible == true then
    Events.OnFillWorldObjectContextMenu.Add(onFillWorldObjectContextMenu)
end

if Events and Events.EveryOneMinute then Events.EveryOneMinute.Add(scheduledPregnancyRefresh) end


log("Loaded v" .. tostring(WBPM.VERSION)
    .. ". devContextRegistered=" .. tostring(WBPM.ContextDebugVisible == true) .. ". "
    .. "Support bones default=" .. tostring(WBPM.SETTINGS.applySupportBones)
    .. " overlayLock=" .. tostring(WBPM.SETTINGS.overlayLockEnabled)
    .. " provider=TDDUP-HF67-Java actorSpecific=true legacyProfileHooks=false")
