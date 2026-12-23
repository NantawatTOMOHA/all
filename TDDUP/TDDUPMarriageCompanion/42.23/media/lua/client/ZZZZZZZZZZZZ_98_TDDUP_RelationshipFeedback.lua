-- TDDUP B42.21 / v1.1.28 - relationship-change feedback
-- Presentation ONLY. No score calculation, stage writes, dialogue, movement,
-- animation, medical actions or relationship consequence changes.
-- A localized, mouse-passive +/- label follows the inactive spouse.
-- Observes successful MoodArc AddPairSignal writes and the *actual* before/after.
TDDUP = TDDUP or {}
TDDUP.RelationshipFeedback = TDDUP.RelationshipFeedback or {}
local F = TDDUP.RelationshipFeedback
F.version = "v1.1.28-read-only-feedback"
F.enabled = F.enabled ~= false
F.tick = F.tick or 0
F.pending = nil
F.active = nil
F.lastShowTick = -100000
F.lastOutcome = F.lastOutcome or "none"
F.shownCount = F.shownCount or 0
F.suppressedCount = F.suppressedCount or 0

-- Only completed, explicit couple interactions are visualized. In particular:
-- - near_partner, separated, ambient desire drift and relationship presets NEVER
--   generate a social +/- float.
-- - a conversation alone never earns points; only an actual ledger change can.
local EVENT_SKIP = {
    separation_sustained=true, reunion=true, rings_together=true,
    danger_survived=true, combat_protection=true,
}
local AXIS_DIRECTION = {
    trust=1, affection=1, friendship=1, romance=1,
    comfort=1, security=1, gratitude=1,
    caregiverBond=1, recoveryComfort=1, intimacyComfort=1,
    survivalReliance=1, protectiveness=1,
    resentment=-1, familyStress=-1, jealousy=-1,
}
-- Longing, desire, attraction, grief and fear are not simple "good/bad"
-- relationship metrics. We do not label those as social successes or failures.

local function safe(fn, fallback)
    local ok, val = pcall(fn)
    if ok and val ~= nil then return val end
    return fallback
end

local function pairActors()
    local bi = WolfBond and WolfBond.BondIdentity or nil
    local pd = WolfBond and WolfBond.PairedDialogue or nil
    if not bi or not pd or type(bi.getActivePairRecord) ~= "function"
        or type(pd.resolveSpeaker) ~= "function" then return nil, nil end
    local pair = safe(function() return bi.getActivePairRecord() end, nil)
    if not pair then return nil, nil end
    local a = safe(function() return pd.resolveSpeaker(pair, "spouseA") end, nil)
    local b = safe(function() return pd.resolveSpeaker(pair, "spouseB") end, nil)
    if a and b and a ~= b then return a, b end
    return nil, nil
end

local function isActiveSpousePair(actor, partner)
    if not actor or not partner or actor == partner then return false, nil end
    local a, b = pairActors()
    if not a or not b then return false, nil end
    if not ((actor == a and partner == b) or (actor == b and partner == a)) then
        return false, nil
    end
    local player = getPlayer and safe(function() return getPlayer() end, nil) or nil
    if not player or (player ~= a and player ~= b) then return false, nil end
    local target = (player == a) and b or a
    return true, target
end

local function interactionKey(reason, source)
    reason, source = tostring(reason or ""), tostring(source or "")
    local event = reason:match("^relationship_event:([^:]+)")
    if source == "TDDUPRelationshipEvents" then
        if not event or EVENT_SKIP[event] then return nil end
        return "event:" .. event
    end
    if source == "WolfBondRelationshipShim" then
        if reason == "relationship_seen" or reason == "first_seen" or reason == "" then return nil end
        return "relationship:" .. reason
    end
    if source == "TDDUPRelationshipGameplay" then
        if reason == "trait_recognition" or reason == "trait_admiration"
            or reason == "trait_support" or reason == "intimate_scene_fallback" then
            return "gameplay:" .. reason
        end
    end
    return nil
end

local function removePanel()
    local panel = F.panel
    F.panel = nil
    if not panel then return end
    pcall(function()
        if panel.setVisible then panel:setVisible(false) end
        if panel.removeFromUIManager then panel:removeFromUIManager() end
    end)
end

local function actorScreen(actor, rise)
    if not actor then return nil end
    local x = safe(function() return actor:getX() end, nil)
    local y = safe(function() return actor:getY() end, nil)
    local z = safe(function() return actor:getZ() end, 0)
    if type(x) ~= "number" or type(y) ~= "number"
        or not isoToScreenX or not isoToScreenY then return nil end
    local sx = safe(function() return isoToScreenX(0, x, y, z or 0) end, nil)
    local sy = safe(function() return isoToScreenY(0, x, y, z or 0) end, nil)
    if type(sx) ~= "number" or type(sy) ~= "number" then return nil end
    sx = sx - (tonumber(getPlayerScreenLeft and safe(function()
        return getPlayerScreenLeft(0)
    end, 0) or 0) or 0)
    sy = sy - (tonumber(getPlayerScreenTop and safe(function()
        return getPlayerScreenTop(0)
    end, 0) or 0) or 0)
    local zoom = tonumber(getCore and safe(function() return getCore():getZoom(0) end, 1) or 1) or 1
    if zoom <= 0 then zoom = 1 end
    return sx + (18 / zoom), sy - ((188 + rise) / zoom)
end

local function ensurePanel()
    if F.panel then return F.panel end
    if not ISPanel then pcall(require, "ISUI/ISPanel") end
    if not ISPanel then return nil end
    if not TDDUPRelationshipFeedbackPanel then
        TDDUPRelationshipFeedbackPanel = ISPanel:derive("TDDUPRelationshipFeedbackPanel")
        function TDDUPRelationshipFeedbackPanel:new(x, y)
            local p = ISPanel:new(x, y, 68, 38)
            setmetatable(p, self)
            self.__index = self
            p.background = false
            p.moveWithMouse = false
            return p
        end
        function TDDUPRelationshipFeedbackPanel:initialise()
            ISPanel.initialise(self)
        end
        function TDDUPRelationshipFeedbackPanel:prerender()
            ISPanel.prerender(self)
            local a = F.active
            if not a then return end
            local age = F.tick - a.start
            if age < 0 or age >= 104 then return end
            local alpha = math.min(1, (104-age)/36)
            local label = a.label
            local c = a.positive and {0.36, 0.96, 0.60} or {1.0, 0.39, 0.40}
            local font = UIFont and (UIFont.Medium or UIFont.Small) or nil
            local centerX = math.floor(self:getWidth()/2)
            local posY = 4
            -- Text only, no background, just like the fixed floating dialogue.
            self:drawTextCentre(label, centerX-1, posY, 0,0,0, alpha*0.9, font)
            self:drawTextCentre(label, centerX+1, posY, 0,0,0, alpha*0.9, font)
            self:drawTextCentre(label, centerX, posY-1, 0,0,0, alpha*0.9, font)
            self:drawTextCentre(label, centerX, posY+1, 0,0,0, alpha*0.9, font)
            self:drawTextCentre(label, centerX, posY, c[1],c[2],c[3], alpha, font)
        end
        function TDDUPRelationshipFeedbackPanel:onMouseDown(x,y) return false end
        function TDDUPRelationshipFeedbackPanel:onRightMouseDown(x,y) return false end
        function TDDUPRelationshipFeedbackPanel:onMouseUp(x,y) return false end
        function TDDUPRelationshipFeedbackPanel:onRightMouseUp(x,y) return false end
        function TDDUPRelationshipFeedbackPanel:onMouseMove(dx,dy) return false end
        function TDDUPRelationshipFeedbackPanel:onMouseWheel(d) return false end
    end
    local panel = TDDUPRelationshipFeedbackPanel:new(-100, -100)
    local ok = pcall(function()
        panel:initialise()
        if panel.instantiate then panel:instantiate() end
        if panel.setConsumeMouseEvents then panel:setConsumeMouseEvents(false) end
        panel:addToUIManager()
    end)
    if not ok then
        pcall(function() panel:removeFromUIManager() end)
        return nil
    end
    F.panel = panel
    return panel
end

local function showScore(score, actor, reason, force)
    score = tonumber(score) or 0
    local magnitude = math.abs(score)
    if magnitude < 0.08 then return false, "no_actual_effect" end
    if not F.enabled then return false, "disabled" end
    -- 2s visual throttle, except the debug preview.
    if not force and F.tick - F.lastShowTick < 120 then
        F.suppressedCount = F.suppressedCount + 1
        return false, "visual_throttle"
    end
    local positive = score > 0
    -- The threshold is aggregate actual score movement in BOTH directions.
    -- Ordinary affection/check-in => one sign; major event or major penalty => two.
    local severe = magnitude >= 12
    local label = (positive and "+" or "-") .. (severe and (positive and "+" or "-") or "")
    F.active = {start=F.tick, actor=actor, positive=positive, label=label, score=score}
    F.lastShowTick = F.tick
    F.shownCount = F.shownCount + 1
    F.lastOutcome = label .. " reason=" .. tostring(reason or "interaction")
        .. " actualDelta=" .. tostring(math.floor(magnitude*100 + 0.5)/100)
    ensurePanel()
    return true, label
end

local function recordActualSignal(character, partner, axis, before, after, reason, source)
    if not F.enabled then return end
    local polarity = AXIS_DIRECTION[tostring(axis or "")]
    if not polarity then return end
    local key = interactionKey(reason, source)
    if not key then return end
    local allowed, target = isActiveSpousePair(character, partner)
    if not allowed or not target then return end
    local amount = (tonumber(after) or 0) - (tonumber(before) or 0)
    if math.abs(amount) <= 0.00001 then return end
    local effect = amount * polarity
    if F.pending and (F.pending.key ~= key or F.tick - F.pending.lastTick > 20) then
        local p = F.pending
        F.pending = nil
        showScore(p.score, p.actor, p.key, false)
    end
    if not F.pending then
        F.pending = {key=key, score=0, actor=target, lastTick=F.tick}
    end
    F.pending.score = F.pending.score + effect
    F.pending.lastTick = F.tick
end

local function installObserver()
    local mood = TDDUP and TDDUP.MoodArc or nil
    if not mood or type(mood.AddPairSignal) ~= "function" then return false end
    if mood.AddPairSignal == F.wrapper then return true end
    if F.wrapper and F.rawAddPair and mood.AddPairSignal ~= F.rawAddPair then
        -- Another mod changed ledger ownership; do not stack unknown wrappers.
        return false
    end
    local original = mood.AddPairSignal
    F.rawAddPair = original
    F.wrapper = function(character, partner, axis, amount, reason, source)
        -- Observing is protected. The original scoring function retains its
        -- original arguments, return values, and error behavior.
        local before = nil
        if F.enabled and interactionKey(reason, source) then
            before = safe(function()
                local pair = mood.GetPairRoot(character, partner)
                if not pair or not pair.axes then return nil end
                local value = pair.axes[axis]
                return tonumber(value)
            end, nil)
        end
        local ok, result = original(character, partner, axis, amount, reason, source)
        if ok == true and before ~= nil then
            pcall(recordActualSignal, character, partner, axis, before, result, reason, source)
        end
        return ok, result
    end
    mood.AddPairSignal = F.wrapper
    return true
end

local function onTick()
    F.tick = F.tick + 1
    if not F.wrapper or (TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.AddPairSignal ~= F.wrapper) then
        if F.tick % 180 == 0 then pcall(installObserver) end
    end
    if F.pending and F.tick - F.pending.lastTick >= 10 then
        local p = F.pending
        F.pending = nil
        showScore(p.score, p.actor, p.key, false)
    end
    local active = F.active
    if not active then return end
    local age = F.tick - active.start
    if age >= 104 or not F.enabled then
        F.active = nil
        removePanel()
        return
    end
    local panel = F.panel or ensurePanel()
    if not panel then return end
    local x, y = actorScreen(active.actor, math.min(26, age * 0.28))
    if not x or not y then
        if panel.setVisible then panel:setVisible(false) end
        return
    end
    local w = 68
    pcall(function()
        panel:setX(math.floor(x - w/2))
        panel:setY(math.floor(y))
        if panel.setVisible then panel:setVisible(true) end
    end)
end

function F.Enable(value)
    F.enabled = value ~= false
    if not F.enabled then
        F.pending, F.active = nil, nil
        removePanel()
    end
    return F.enabled
end
function F.Preview(positive, severe)
    local a, b = pairActors()
    local player = getPlayer and safe(function() return getPlayer() end, nil) or nil
    if not a or not b or (player ~= a and player ~= b) then
        return false, "no_active_couple"
    end
    local actor = (player == a) and b or a
    return showScore((positive == false and -1 or 1) * (severe == true and 16 or 2),
        actor, "visual_preview_only", true)
end
function F.Status()
    return {
        version=F.version, enabled=F.enabled,
        observerInstalled=TDDUP and TDDUP.MoodArc
            and TDDUP.MoodArc.AddPairSignal == F.wrapper or false,
        pending=F.pending and F.pending.key or "none",
        active=F.active and F.active.label or "none",
        shownCount=F.shownCount, suppressedCount=F.suppressedCount,
        lastOutcome=F.lastOutcome
    }
end
function TDDUPRelationshipFeedback_Status()
    local s = F.Status()
    print("[TDDUP RelationshipFeedback " .. F.version .. "]"
        .. " enabled=" .. tostring(s.enabled)
        .. " installed=" .. tostring(s.observerInstalled)
        .. " active=" .. tostring(s.active)
        .. " shown=" .. tostring(s.shownCount)
        .. " suppressed=" .. tostring(s.suppressedCount)
        .. " last=" .. tostring(s.lastOutcome))
    return s
end
function TDDUPRelationshipFeedback_Enable(value)
    return F.Enable(value)
end
function TDDUPRelationshipFeedback_Preview(positive, severe)
    return F.Preview(positive, severe)
end

pcall(installObserver)
if Events and Events.OnTick and not F.__tickRegistered then
    Events.OnTick.Add(onTick)
    F.__tickRegistered = true
end
if Events and Events.OnGameStart and not F.__gameRegistered then
    Events.OnGameStart.Add(function() pcall(installObserver) end)
    F.__gameRegistered = true
end
print("[TDDUP RelationshipFeedback " .. F.version
    .. "] loaded readOnly=true completedInteractionsOnly=true mousePassive=true")
