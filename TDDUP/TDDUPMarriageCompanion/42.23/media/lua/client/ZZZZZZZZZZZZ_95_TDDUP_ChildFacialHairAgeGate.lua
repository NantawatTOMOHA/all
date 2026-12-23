-- HF67G3I.1 Child Facial Hair Gate
-- Ages 3-13: beard/facial hair is forcibly empty.
-- Age 14+: this module stops clearing it.

TDDUPChildFacialHairGate = TDDUPChildFacialHairGate or {}
local G = TDDUPChildFacialHairGate
G.VERSION = "0.2-hf67g3k1-java-number-safe"
G._lastChild = G._lastChild or nil

local function safe(fn, fallback)
    local ok,a,b,c = pcall(fn)
    if ok then
        if a == nil then return fallback,b,c end
        return a,b,c
    end
    return fallback
end


-- B42/Kahlua Java-number safety: java.lang.Double cannot always be passed
-- directly to Lua tonumber(). Convert through tostring() and protect both steps.
local function num(value, fallback)
    if value == nil then return fallback end
    if type(value) == "number" then return value end
    local okText, text = pcall(tostring, value)
    if not okText or text == nil then return fallback end
    local okNum, n = pcall(tonumber, text)
    if okNum and n ~= nil then return n end
    return fallback
end

local function modData(actor)
    if not actor or not actor.getModData then return nil end
    return safe(function() return actor:getModData() end, nil)
end

local function isChild(actor)
    local m = modData(actor)
    return m and (
        m.WolfBondFamilyRole == "child"
        or m.familyRole == "child"
        or m.WolfBondChildActor == true
        or m.WolfBondDescendant == true
        or m.WolfBondP35JPartyStyleChild == true
        or m.WolfBondChildID ~= nil
        or m.WolfBondChildId ~= nil
        or m.TDDUPHF67GAutoChild == true
    ) or false
end

local function resolveChild()
    if G._lastChild and isChild(G._lastChild) then
        return G._lastChild, "cached"
    end

    if TDDUPMorph and type(TDDUPMorph.GetLastActor) == "function" then
        local actor = safe(function() return TDDUPMorph.GetLastActor() end, nil)
        if isChild(actor) then
            G._lastChild = actor
            return actor, "GrowthMorph.lastActor"
        end
    end

    local C = WolfBondChildhood or {}
    local actor = C.P35JPartyStyleChildCreatorAdoptionProbe
        and C.P35JPartyStyleChildCreatorAdoptionProbe.lastActor or nil
    if isChild(actor) then
        G._lastChild = actor
        return actor, "P35J.lastActor"
    end

    local D = C.P35DChildIsoPlayerLaneShellRetirement
    actor = D and D.activeChildActor or nil
    if isChild(actor) then
        G._lastChild = actor
        return actor, "P35D.activeChildActor"
    end

    return nil, "child_not_found"
end

local function getAge(actor)
    local m = modData(actor) or {}
    local record = m.WolfBondChildhood or m.WolfBondChildRecord or {}
    local age = num(
        record.ageYears
        or record.debugAgeYears
        or record.age
        or m.TDDUPGrowthMorphDebugAge,
        0)

    if WolfBondChildhood
        and WolfBondChildhood.AgeStages
        and type(WolfBondChildhood.AgeStages.GetAgeFromRecord) == "function"
        and type(record) == "table" then

        age = num(safe(function()
            return WolfBondChildhood.AgeStages.GetAgeFromRecord(record)
        end, age), age)
    end

    return math.floor(age), record
end

local function clearBeard(visual)
    if not visual or not visual.setBeardModel then return false end

    local current = nil
    if visual.getBeardModel then
        current = safe(function() return visual:getBeardModel() end, nil)
    end

    -- If getter is unavailable, writing "" is harmless and fail-closed.
    if current == nil or tostring(current) ~= "" then
        safe(function()
            visual:setBeardModel("")
            return true
        end, false)
        return true
    end

    return false
end

function G.Apply(actor, reason)
    actor = actor or select(1, resolveChild())
    if not actor then return false, "child_not_found" end

    local age, record = getAge(actor)
    if age >= 14 then
        return true, "age14plus_not_forced"
    end

    if type(record) == "table" then
        record.childAppearanceLock = record.childAppearanceLock or {}
        record.childAppearanceLock.beardModel = ""
        record.childAppearanceLock.childAgeYears = age
        record.childAppearanceLock.facialHairMinAge = 14
    end

    local changed = false

    if actor.getHumanVisual then
        local hv = safe(function() return actor:getHumanVisual() end, nil)
        changed = clearBeard(hv) or changed
    end

    if actor.getDescriptor then
        local desc = safe(function() return actor:getDescriptor() end, nil)
        local hv = desc and desc.getHumanVisual
            and safe(function() return desc:getHumanVisual() end, nil)
            or nil
        changed = clearBeard(hv) or changed
    end

    if changed and actor.resetModel then
        safe(function()
            actor:resetModel()
            return true
        end, false)
    end

    local m = modData(actor)
    if m then
        m.TDDUPChildFacialHairGateVersion = G.VERSION
        m.TDDUPChildFacialHairMinAge = 14
        m.TDDUPChildFacialHairLastAge = age
        m.TDDUPChildFacialHairLastReason = tostring(reason or "audit")
    end

    if changed then
        print("[TDDUPChildFacialHair] cleared underage facial hair"
            .. " age=" .. tostring(age)
            .. " reason=" .. tostring(reason or "audit"))
    end

    return true, changed and "cleared" or "already_clear"
end

function TDDUP_ChildFacialHair_Status()
    local child, source = resolveChild()
    local age = child and getAge(child) or 0
    print("[TDDUPChildFacialHair] STATUS"
        .. " version=" .. G.VERSION
        .. " child=" .. tostring(child)
        .. " source=" .. tostring(source)
        .. " age=" .. tostring(age)
        .. " facialHairMinAge=14")
    return child
end

local function audit()
    G.Apply(nil, "EveryOneMinute")
end

if Events and Events.EveryOneMinute then Events.EveryOneMinute.Add(audit) end
if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function() G.Apply(nil, "OnGameStart") end)
end

print("[TDDUPChildFacialHair] loaded " .. G.VERSION
    .. " blockedAges=3-13"
    .. " age14plus=not_forced")
