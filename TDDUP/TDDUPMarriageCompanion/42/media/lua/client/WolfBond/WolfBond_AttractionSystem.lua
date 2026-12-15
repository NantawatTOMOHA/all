-- TDDUP HF35 Attraction + Makeup system.
-- Uses vanilla applied makeup visuals and relationship state; no custom body framework.

pcall(require, "WolfBondRelationship/WBR_ContextScanner")
pcall(require, "WolfBondRelationship/WBR_Scorer")
pcall(require, "TDDUPMoodArc/TDDUP_MoodArc_Core")

WolfBond = WolfBond or {}
WolfBond.AttractionSystem = WolfBond.AttractionSystem or {}
WolfBond.HygieneAttractionItems = WolfBond.AttractionSystem -- compatibility alias

local A = WolfBond.AttractionSystem
A.VERSION = "0.2-hf35-direct-attraction-makeup"
A.PROXIMITY_RANGE = 8.0
A.PULSE_HOURS = 1.0
A.lastPulseHour = A.lastPulseHour or -999999
A.stats = A.stats or { pulses=0, makeupSeen=0, scentUses=0, oralUses=0 }

local function safe(fn, fallback)
    local ok, a = pcall(fn)
    if ok and a ~= nil then return a end
    return fallback
end

local function clamp(v, lo, hi)
    v = tonumber(v) or 0; lo = tonumber(lo) or 0; hi = tonumber(hi) or 100
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function nowHours()
    local gt = safe(function() return getGameTime() end, nil)
    if gt and gt.getWorldAgeHours then
        return tonumber(tostring(safe(function() return gt:getWorldAgeHours() end, 0))) or 0
    end
    return 0
end

local function modData(actor)
    return actor and actor.getModData and safe(function() return actor:getModData() end, nil) or nil
end

local function state(actor)
    local md = modData(actor)
    if not md then return nil end
    md.WolfBondHygieneAttraction = md.WolfBondHygieneAttraction or {}
    return md.WolfBondHygieneAttraction
end

local function lower(v) return string.lower(tostring(v or "")) end
local function contains(text, token) return string.find(lower(text), lower(token), 1, true) ~= nil end

local function itemText(item)
    if not item then return "" end
    local parts = {}
    local function add(v) if v and tostring(v) ~= "" then parts[#parts+1] = tostring(v) end end
    add(safe(function() return item.getFullType and item:getFullType() end, nil))
    add(safe(function() return item.getType and item:getType() end, nil))
    add(safe(function() return item.getName and item:getName() end, nil))
    add(safe(function() return item.getDisplayCategory and item:getDisplayCategory() end, nil))
    add(safe(function() return item.getMakeUpType and item:getMakeUpType() end, nil))
    return lower(table.concat(parts, " "))
end

local function classifyUtilityItem(item)
    local t = itemText(item)
    if contains(t, "wolfbondmouthwash") or contains(t, "mouthwash") then return "mouthwash" end
    if contains(t, "dentalfloss") or contains(t, "dental floss") or contains(t, "floss") then return "floss" end
    if contains(t, "perfume") then return "perfume" end
    if contains(t, "cologne") then return "cologne" end
    return nil
end

local function looksLikeAppliedMakeupVisual(v)
    if not v then return false end
    local text = table.concat({
        tostring(safe(function() return v.getItemType and v:getItemType() end, "") or ""),
        tostring(safe(function() return v.getClothingItemName and v:getClothingItemName() end, "") or ""),
        tostring(safe(function() return v.getTextureChoice and v:getTextureChoice() end, "") or ""),
    }, " ")
    text = lower(text)
    return contains(text, "makeup")
        or contains(text, "make_up")
        or contains(text, "eyeshadow")
        or contains(text, "eye_shadow")
        or contains(text, "lipstick")
        or contains(text, "lips")
        or contains(text, "foundation")
end

function A.GetAppliedMakeupCount(actor)
    if not actor then return 0 end
    local count = 0

    -- Primary path: makeup is a HumanVisual body visual, not necessarily a WornItem.
    local hv = safe(function() return actor.getHumanVisual and actor:getHumanVisual() end, nil)
    local visuals = hv and safe(function() return hv.getBodyVisuals and hv:getBodyVisuals() end, nil) or nil
    if visuals and visuals.size and visuals.get then
        local n = tonumber(tostring(safe(function() return visuals:size() end, 0))) or 0
        for i = 0, n - 1 do
            local v = safe(function() return visuals:get(i) end, nil)
            if looksLikeAppliedMakeupVisual(v) then count = count + 1 end
        end
    end

    -- Compatibility fallback only when HumanVisual did not expose makeup.
    -- This avoids double-counting the same cosmetic if a framework mirrors it as a WornItem.
    if count == 0 then
        local worn = safe(function() return actor.getWornItems and actor:getWornItems() end, nil)
        if worn and worn.size and worn.get then
            local n = tonumber(tostring(safe(function() return worn:size() end, 0))) or 0
            for i = 0, n - 1 do
                local wi = safe(function() return worn:get(i) end, nil)
                local item = wi and wi.getItem and safe(function() return wi:getItem() end, wi) or wi
                if looksLikeAppliedMakeupVisual(item) or contains(itemText(item), "makeup") then
                    count = count + 1
                end
            end
        end
    end

    return math.min(count, 3)
end

function A.GetMakeupBonus(actor)
    local count = A.GetAppliedMakeupCount(actor)
    if count > 0 then A.stats.makeupSeen = (A.stats.makeupSeen or 0) + 1 end
    return clamp(count * 2.0, 0, 6)
end

function A.GetScentBonus(actor)
    local st = state(actor)
    if not st then return 0 end
    if tonumber(st.scentExpires or 0) <= nowHours() then return 0 end
    return clamp(tonumber(st.scentBonus) or 0, 0, 8)
end

function A.GetOralBonus(actor)
    local st = state(actor)
    if not st then return 0 end
    if tonumber(st.oralBonusExpires or 0) <= nowHours() then return 0 end
    return clamp((tonumber(st.oralMouthwashBonus) or 0) + (tonumber(st.oralFlossBonus) or 0), 0, 10)
end

local function distance(a, b)
    if not a or not b or not a.getX or not b.getX then return 9999 end
    local ax = tonumber(tostring(safe(function() return a:getX() end, 0))) or 0
    local ay = tonumber(tostring(safe(function() return a:getY() end, 0))) or 0
    local bx = tonumber(tostring(safe(function() return b:getX() end, 0))) or 0
    local by = tonumber(tostring(safe(function() return b:getY() end, 0))) or 0
    local az = tonumber(tostring(safe(function() return a:getZ() end, 0))) or 0
    local bz = tonumber(tostring(safe(function() return b:getZ() end, 0))) or 0
    if math.abs(az - bz) > 0.1 then return 9999 end
    local dx, dy = ax-bx, ay-by
    return math.sqrt(dx*dx + dy*dy)
end

function A.GetPresentationBonus(actor, observer)
    if not actor then return 0 end
    if observer and distance(actor, observer) > A.PROXIMITY_RANGE then return 0 end
    return clamp(A.GetMakeupBonus(actor) + A.GetScentBonus(actor), 0, 14)
end

local function scannerContext(actor)
    local S = WolfBondRelationship and WolfBondRelationship.ContextScanner or nil
    if S and S.Scan then return safe(function() return S.Scan(actor) end, nil) end
    return nil
end

function A.GetHygieneAttractionDelta(actor)
    local ctx = scannerContext(actor)
    if not ctx then return 0 end
    local body = tonumber(ctx.bodyHygieneScore) or 70
    local oral = tonumber(ctx.oralHygieneScore) or 70
    local avg = ((body * 0.65) + (oral * 0.35))
    if avg >= 85 then return 0.50 end
    if avg >= 70 then return 0 end
    if avg >= 50 then return -0.25 end
    if avg >= 30 then return -0.60 end
    return -1.00
end

local function characterKey(actor)
    if not actor then return nil end
    if WolfBond and WolfBond.getCharacterKey then
        local k = safe(function() return WolfBond.getCharacterKey(actor) end, nil)
        if k ~= nil then return tostring(k) end
    end
    local md = modData(actor)
    if md then
        local k = md.wolfCompanionId or md.TDDUPMoodArcCharacterId or md.characterId
        if k ~= nil then return tostring(k) end
    end
    return tostring(actor)
end

local function findKnownActorByKey(key)
    key = key and tostring(key) or nil
    if not key then return nil end
    local function match(actor)
        return actor and tostring(characterKey(actor) or "") == key
    end

    local p = safe(function()
        return (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer()) or nil
    end, nil)
    if match(p) then return p end

    if getNumActivePlayers and getSpecificPlayer then
        local n = tonumber(safe(function() return getNumActivePlayers() end, 0)) or 0
        for i=0,n-1 do
            local actor = safe(function() return getSpecificPlayer(i) end, nil)
            if match(actor) then return actor end
        end
    end

    if WolfCompanion and type(WolfCompanion.members) == "table" then
        for i=1,#WolfCompanion.members do
            local actor = WolfCompanion.members[i]
            if match(actor) then return actor end
        end
    end
    return nil
end

local function activePair()
    local M = TDDUP and TDDUP.MoodArc or nil
    if not M then return nil, nil, nil end
    local player = safe(function()
        return (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer()) or nil
    end, nil)
    if not player then return nil, nil, nil end

    local pair = M.GetActivePairRecordFlexible
        and safe(function() return select(1, M.GetActivePairRecordFlexible()) end, nil) or nil
    if pair then
        local pk = characterKey(player)
        local partnerKey = nil
        if tostring(pair.spouseAKey or "") == tostring(pk or "") then
            partnerKey = pair.spouseBKey
        elseif tostring(pair.spouseBKey or "") == tostring(pk or "") then
            partnerKey = pair.spouseAKey
        else
            -- Social-pair modData is a safe fallback when legacy pair keys differ.
            local pmd = modData(player)
            partnerKey = pmd and pmd.TDDUPMoodArcPartnerKey or pair.spouseBKey
        end
        local partner = findKnownActorByKey(partnerKey)
        if partner then return player, partner, pair end
    end

    -- Compatibility fallback for pre-MoodArc married saves only.
    local partner = M.GetActiveSpouse and safe(function() return M.GetActiveSpouse() end, nil) or nil
    return player, partner, pair
end

local function addPairSignal(from, toward, axis, amount, reason)
    local M = TDDUP and TDDUP.MoodArc or nil
    if not M or not M.AddPairSignal or amount == 0 then return false end
    return safe(function()
        return M.AddPairSignal(from, toward, axis, amount, reason, "TDDUPAttraction")
    end, false)
end

local function stageOf(a, b)
    local M = TDDUP and TDDUP.MoodArc or nil
    if not M then return "none" end
    return tostring(safe(function() return M.GetPairStage(a, b) end, "none") or "none")
end

function A.Pulse()
    local M = TDDUP and TDDUP.MoodArc or nil
    if not M or not M.DesireAttractionEnabled or M.DesireAttractionEnabled() ~= true then
        return false, "disabled"
    end

    local now = nowHours()
    if now - (tonumber(A.lastPulseHour) or -999999) < A.PULSE_HOURS then
        return false, "cooldown"
    end

    local player, partner = activePair()
    if not player or not partner then return false, "missing_pair" end
    if distance(player, partner) > A.PROXIMITY_RANGE then return false, "not_near" end

    A.lastPulseHour = now

    local function one(observer, presented)
        local presentation = A.GetPresentationBonus(presented, observer)
        local hygieneDelta = A.GetHygieneAttractionDelta(presented)
        local presentationDelta = presentation > 0 and (presentation / 14.0) * 1.25 or 0
        local attractionDelta = clamp(presentationDelta + hygieneDelta, -1.0, 1.75)

        if math.abs(attractionDelta) >= 0.01 then
            addPairSignal(observer, presented, "attraction", attractionDelta, "appearance_hygiene_proximity")
        end

        local stage = stageOf(observer, presented)
        if presentation > 0 and (stage == "romantic_interest" or stage == "lover" or stage == "spouse") then
            local desireDelta = clamp((presentation / 14.0) * 0.60, 0, 0.60)
            addPairSignal(observer, presented, "desire", desireDelta, "partner_presentation")
        end
        return attractionDelta, presentation
    end

    local pAttr, partnerPresentation = one(player, partner)
    local sAttr, playerPresentation = one(partner, player)
    A.stats.pulses = (A.stats.pulses or 0) + 1

    if TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.GameplayBridge
        and TDDUP.MoodArc.GameplayBridge.EvaluateProgress then
        -- Pair axes are symmetric. Evaluate once so one hourly attraction pulse
        -- cannot promote through multiple relationship tiers in a single pass.
        pcall(function() TDDUP.MoodArc.GameplayBridge.EvaluateProgress(player, partner, "attraction_pulse") end)
    end

    return true, {
        playerAttractionDelta = pAttr,
        partnerAttractionDelta = sAttr,
        playerPresentation = playerPresentation,
        partnerPresentation = partnerPresentation,
    }
end

-- Correct the old scorer semantics: the observer's desire is influenced by the PARTNER'S
-- presentation, not by adding a dead score.total field to the presented actor.
local function patchScorer()
    local Scorer = WolfBondRelationship and WolfBondRelationship.Scorer or nil
    if not Scorer or not Scorer.ScoreCharacter or Scorer._hf35AttractionPatched then return false end
    local original = Scorer.ScoreCharacter
    Scorer.ScoreCharacter = function(character, partner)
        local score = original(character, partner)
        if not score then return score end
        local presentation = partner and A.GetPresentationBonus(partner, character) or 0
        score.presentationAttractionBonus = presentation
        score.desireBeforePresentation = tonumber(score.desire) or 0
        score.desire = clamp(score.desireBeforePresentation + (presentation * 0.65), 0, 100)
        score.total = score.desire -- compatibility for old diagnostics only
        if WolfBondRelationship.State and WolfBondRelationship.State.StoreScore then
            pcall(function() WolfBondRelationship.State.StoreScore(character, score) end)
        end
        return score
    end
    Scorer._hf35AttractionPatched = true
    return true
end

-- Add oral/scent/makeup information to context diagnostics without changing base hygiene twice.
local function patchScanner()
    local Scanner = WolfBondRelationship and WolfBondRelationship.ContextScanner or nil
    if not Scanner or not Scanner.Scan or Scanner._hf35AttractionPatched then return false end
    local original = Scanner.Scan
    Scanner.Scan = function(character)
        local ctx = original(character)
        if not ctx then return ctx end
        ctx.wolfBondItemOralBonus = A.GetOralBonus(character)
        ctx.wolfBondItemScentBonus = A.GetScentBonus(character)
        ctx.wolfBondAppliedMakeupCount = A.GetAppliedMakeupCount(character)
        ctx.wolfBondMakeupBonus = A.GetMakeupBonus(character)
        -- Mouthwash/floss improve oral presentation once; cosmetics remain attraction-only.
        ctx.oralHygieneScore = clamp((tonumber(ctx.oralHygieneScore) or 70) + ctx.wolfBondItemOralBonus, 0, 100)
        ctx.hygieneScore = clamp(((tonumber(ctx.bodyHygieneScore) or 70)
            + (tonumber(ctx.handHygieneScore) or 70)
            + ctx.oralHygieneScore) / 3, 0, 100)
        return ctx
    end
    Scanner._hf35AttractionPatched = true
    return true
end

local function consumeUse(item)
    if not item then return end
    if item.Use then pcall(function() item:Use() end); return end
    if item.getUsedDelta and item.getUseDelta and item.setUsedDelta then
        pcall(function()
            item:setUsedDelta(math.max(0, item:getUsedDelta() - item:getUseDelta()))
        end)
    end
end

function A.UseUtilityItem(actor, item)
    local kind = classifyUtilityItem(item)
    if not kind then return false, "unsupported" end
    local st = state(actor)
    if not st then return false, "missing_state" end
    local now = nowHours()

    if kind == "mouthwash" then
        local day = math.floor(now / 24)
        if tonumber(st.lastMouthwashDay) == day then return false, "already_today" end
        st.lastMouthwashDay = day
        st.oralMouthwashBonus = 6
        st.oralBonusExpires = math.max(tonumber(st.oralBonusExpires) or 0, now + 24)
        A.stats.oralUses = (A.stats.oralUses or 0) + 1
    elseif kind == "floss" then
        local day = math.floor(now / 24)
        if tonumber(st.lastFlossDay) == day then return false, "already_today" end
        st.lastFlossDay = day
        st.oralFlossBonus = 4
        st.oralBonusExpires = math.max(tonumber(st.oralBonusExpires) or 0, now + 24)
        A.stats.oralUses = (A.stats.oralUses or 0) + 1
    else
        st.scentBonus = 8
        st.scentKind = kind
        st.scentExpires = now + 8
        A.stats.scentUses = (A.stats.scentUses or 0) + 1
    end
    consumeUse(item)
    if actor.transmitModData then pcall(function() actor:transmitModData() end) end
    return true, kind
end

local function normalizeItems(items)
    local out, seen = {}, {}
    for _, entry in ipairs(items or {}) do
        local item = entry
        if entry and entry.item then item = entry.item end
        if entry and entry.items then
            for _, it in ipairs(entry.items) do
                if it and not seen[it] then seen[it]=true; out[#out+1]=it end
            end
            item = nil
        end
        if item and not seen[item] then seen[item]=true; out[#out+1]=item end
    end
    return out
end

function A.OnFillInventoryObjectContextMenu(playerIndex, context, items)
    if not context or not items then return end
    local actor = safe(function() return getSpecificPlayer and getSpecificPlayer(playerIndex or 0) end, nil)
        or safe(function() return getPlayer and getPlayer() end, nil)
    if not actor then return end

    local supported = {}
    for _, item in ipairs(normalizeItems(items)) do
        local kind = classifyUtilityItem(item)
        if kind then supported[#supported+1] = {item=item, kind=kind} end
    end
    if #supported == 0 then return end

    local root = context:addOption("TDDUP: Hygiene / Attraction")
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(root, sub)

    for _, e in ipairs(supported) do
        local label = e.kind == "mouthwash" and "Use Mouthwash"
            or e.kind == "floss" and "Use Dental Floss"
            or e.kind == "perfume" and "Apply Perfume"
            or "Apply Cologne"
        sub:addOption(label, e.item, function(it) A.UseUtilityItem(actor, it) end)
    end
end

-- HF35 deliberately does not mutate MakeUpDefinitions.
-- Vanilla Make Up actions own the visual; TDDUP only observes the applied HumanVisual.

function A.Status()
    patchScanner()
    patchScorer()
    local player, partner = activePair()
    local stage = player and partner and stageOf(player, partner) or "none"
    local M = TDDUP and TDDUP.MoodArc or nil
    local pair = player and partner and M and M.GetPairRoot and M.GetPairRoot(player, partner) or nil
    local score = player and partner and WolfBondRelationship and WolfBondRelationship.Scorer
        and safe(function() return WolfBondRelationship.Scorer.ScoreCharacter(player, partner) end, nil) or nil

    print("[TDDUP Attraction]"
        .. " version=" .. tostring(A.VERSION)
        .. " stage=" .. tostring(stage)
        .. " playerMakeupCount=" .. tostring(A.GetAppliedMakeupCount(player))
        .. " playerMakeupBonus=" .. tostring(A.GetMakeupBonus(player))
        .. " playerScent=" .. tostring(A.GetScentBonus(player))
        .. " partnerMakeupCount=" .. tostring(A.GetAppliedMakeupCount(partner))
        .. " partnerMakeupBonus=" .. tostring(A.GetMakeupBonus(partner))
        .. " partnerScent=" .. tostring(A.GetScentBonus(partner))
        .. " pairAttraction=" .. tostring(pair and pair.axes and pair.axes.attraction)
        .. " pairDesire=" .. tostring(pair and pair.axes and pair.axes.desire)
        .. " scorerDesireBeforePresentation=" .. tostring(score and score.desireBeforePresentation)
        .. " scorerDesire=" .. tostring(score and score.desire)
        .. " scorerPresentationBonus=" .. tostring(score and score.presentationAttractionBonus)
        .. " pulses=" .. tostring(A.stats.pulses))
    return true
end

local function onGameStart()
    patchScanner()
    patchScorer()
end

if Events and Events.OnGameStart then Events.OnGameStart.Add(onGameStart) end
if Events and Events.EveryTenMinutes then Events.EveryTenMinutes.Add(A.Pulse) end
if Events and Events.OnFillInventoryObjectContextMenu then
    Events.OnFillInventoryObjectContextMenu.Add(A.OnFillInventoryObjectContextMenu)
end

patchScanner()
patchScorer()

TDDUP_Attraction_Status = A.Status
WolfBond_PrintHygieneAttractionItemState = A.Status

print("[TDDUP Attraction] loaded " .. tostring(A.VERSION)
    .. " vanillaMakeupVisualDetection=true scorerDesirePatched=true moodArcAttractionPulse=true"
    .. " customMakeupKit=false mmz=false onTick=false")
return A
