-- WolfForge HF67G2
-- Automatic age-3 child creation + pregnancy/postpartum recovery.
-- Family presentation/mechanics only. No spouse switching, pathing, combat or adult-content dependency.

WolfBond = WolfBond or {}
WolfBond.HF67GFamilyRecovery = WolfBond.HF67GFamilyRecovery or {}
local G = WolfBond.HF67GFamilyRecovery

G.VERSION = "0.4-hf67g3m32-health-window-consolidation"
G.CHILD_HAIR = "Short"
G._installed = G._installed == true
G._contextInstalled = G._contextInstalled == true
G._eventsInstalled = G._eventsInstalled == true
G._lastPregnancyPulse = G._lastPregnancyPulse or {}

local rawTonumber = tonumber
local function numberValue(v, fallback)
    if v == nil then return fallback end
    if type(v) == "number" then return v end
    local ok, n = pcall(function() return v + 0 end)
    if ok and n ~= nil then return n end
    ok, n = pcall(function() return rawTonumber(tostring(v)) end)
    if ok and n ~= nil then return n end
    return fallback
end

local function safe(label, fn, fallback)
    local ok, a, b, c, d = pcall(fn)
    if ok then
        if a == nil then return fallback, b, c, d end
        return a, b, c, d
    end
    print("[TDDUP HF67G2] safe failed label=" .. tostring(label) .. " err=" .. tostring(a))
    return fallback
end

local function log(msg)
    print("[TDDUP HF67G2] " .. tostring(msg))
end

local function nowHours()
    local gt = getGameTime and safe("getGameTime", function() return getGameTime() end, nil) or nil
    if gt and gt.getWorldAgeHours then
        return numberValue(safe("worldAgeHours", function() return gt:getWorldAgeHours() end, 0), 0) or 0
    end
    return 0
end

local function isFemale(actor)
    if not actor then return false end
    if actor.isFemale then
        local ok, v = pcall(function() return actor:isFemale() end)
        if ok and v ~= nil then return v == true end
    end
    local d = actor.getDescriptor and safe("actor:getDescriptor", function() return actor:getDescriptor() end, nil) or nil
    if d and d.isFemale then
        local ok, v = pcall(function() return d:isFemale() end)
        if ok and v ~= nil then return v == true end
    end
    return false
end

local function actorName(actor)
    if not actor then return "Family" end
    local d = actor.getDescriptor and safe("actor:getDescriptor", function() return actor:getDescriptor() end, nil) or nil
    if d then
        local f = d.getForename and safe("desc:getForename", function() return d:getForename() end, "") or ""
        local l = d.getSurname and safe("desc:getSurname", function() return d:getSurname() end, "") or ""
        local n = (tostring(f or "") .. " " .. tostring(l or "")):gsub("^%s+",""):gsub("%s+$","")
        if n ~= "" then return n end
    end
    if actor.getUsername then
        local n = safe("actor:getUsername", function() return actor:getUsername() end, nil)
        if n and tostring(n) ~= "" then return tostring(n) end
    end
    return tostring(actor)
end

local function familyActors()
    local out, seen = {}, {}
    local function add(a)
        if a and not seen[a] then
            seen[a] = true
            out[#out+1] = a
        end
    end

    local R = WolfBond and WolfBond.FamilyLifecycleRegistry or nil
    if R and R.GetFamilyActors then
        local rows = safe("FamilyLifecycleRegistry.GetFamilyActors", function() return R.GetFamilyActors() end, {})
        if type(rows) == "table" then
            for _, row in ipairs(rows) do
                add(row.actor)
                add(row.partner)
            end
        end
    end

    if getPlayer then add(safe("getPlayer", function() return getPlayer() end, nil)) end
    if WolfCompanion and type(WolfCompanion.getCompanion) == "function" then
        add(safe("WolfCompanion.getCompanion", function() return WolfCompanion.getCompanion() end, nil))
    end
    if WolfCompanion and WolfCompanion.Companion then add(WolfCompanion.Companion) end
    return out
end

local function partnerFor(actor)
    local R = WolfBond and WolfBond.FamilyLifecycleRegistry or nil
    if R and R.GetPartnerFor then
        local p = safe("FamilyLifecycleRegistry.GetPartnerFor", function() return R.GetPartnerFor(actor) end, nil)
        if p then return p end
    end
    for _, a in ipairs(familyActors()) do
        if a ~= actor then return a end
    end
    return nil
end

local function say(actor, text)
    if not actor or not text then return end
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok, result = pcall(function()
            return WolfBond.PairedDialogue.say(actor, tostring(text), nil, { source = "family.auto_postpartum" })
        end)
        if ok and result ~= false then return end
        return
    end
    if actor.Say then pcall(function() actor:Say(tostring(text)) end) end
end

local function halo(text)
    local p = getPlayer and safe("getPlayer", function() return getPlayer() end, nil) or nil
    if p and HaloTextHelper and HaloTextHelper.addText then
        safe("HaloTextHelper.addText", function()
            HaloTextHelper.addText(p, tostring(text))
            return true
        end, false)
    end
end

-- ---------------------------------------------------------------------------
-- Automatic child creation: no character-creator UI.
-- ---------------------------------------------------------------------------

local function p35j()
    return WolfBondChildhood and WolfBondChildhood.P35JPartyStyleChildCreatorAdoptionProbe or nil
end

local function p35l()
    return WolfBondChildhood and WolfBondChildhood.P35LPartyChildOnlyBirthdayBaseline or nil
end

local function babyCare()
    return rawget(_G, "WolfBondBabyCare")
end

local function itemRecord(item)
    if item and WolfBondChildhood and WolfBondChildhood.GetRecord then
        return safe("WolfBondChildhood.GetRecord", function() return WolfBondChildhood.GetRecord(item) end, nil)
    end
    return nil
end

local function babyGender(item)
    local rec = itemRecord(item)
    local g = rec and tostring(rec.gender or "") or ""
    if g == "" then
        local BC = babyCare()
        if BC and type(BC.GetBabyGender) == "function" then
            g = tostring(safe("BabyCare.GetBabyGender", function() return BC.GetBabyGender(item) end, "") or "")
        end
    end
    g = string.lower(g)
    if g == "female" then g = "girl" end
    if g == "male" then g = "boy" end
    if g ~= "girl" and g ~= "boy" then
        g = (ZombRand and ZombRand(2) == 0) and "girl" or "boy"
    end
    return g
end

local function parentVisual(actor)
    if not actor then return nil end
    local hv = actor.getHumanVisual and safe("actor:getHumanVisual", function() return actor:getHumanVisual() end, nil) or nil
    if not hv then
        local d = actor.getDescriptor and safe("parent:getDescriptor", function() return actor:getDescriptor() end, nil) or nil
        hv = d and d.getHumanVisual and safe("parentDesc:getHumanVisual", function() return d:getHumanVisual() end, nil) or nil
    end
    if not hv then return nil end
    return {
        actor = actor,
        name = actorName(actor),
        skinColor = hv.getSkinColor and safe("getSkinColor", function() return hv:getSkinColor() end, nil) or nil,
        skinTexture = hv.getSkinTextureIndex and numberValue(safe("getSkinTextureIndex", function() return hv:getSkinTextureIndex() end, nil), nil) or nil,
        hairColor = hv.getHairColor and safe("getHairColor", function() return hv:getHairColor() end, nil) or nil,
    }
end

local function chooseParentVisuals()
    local rows = {}
    for _, actor in ipairs(familyActors()) do
        local v = parentVisual(actor)
        if v then rows[#rows+1] = v end
        if #rows >= 2 then break end
    end
    if #rows == 0 then return nil, nil end
    if #rows == 1 then return rows[1], rows[1] end
    local skin = (ZombRand and ZombRand(2) == 0) and rows[1] or rows[2]
    local hair = (ZombRand and ZombRand(2) == 0) and rows[1] or rows[2]
    return skin, hair
end

local function splitName(name, fallbackSurname)
    name = tostring(name or "Child"):gsub("^%s+",""):gsub("%s+$","")
    if name == "" then name = "Child" end
    local first, last = name:match("^(%S+)%s*(.-)$")
    first = first or "Child"
    last = tostring(last or ""):gsub("^%s+",""):gsub("%s+$","")
    if last == "" then last = tostring(fallbackSurname or "") end
    if last == "" then last = "Family" end
    return first, last
end

local function surnameOf(actor)
    local d = actor and actor.getDescriptor and safe("surname:getDescriptor", function() return actor:getDescriptor() end, nil) or nil
    if d and d.getSurname then
        local s = safe("surname:getSurname", function() return d:getSurname() end, "")
        if s and tostring(s) ~= "" then return tostring(s) end
    end
    return ""
end

local function applyAppearanceToHV(hv, skin, hair)
    if not hv then return end
    if skin then
        if skin.skinColor and hv.setSkinColor then safe("child:setSkinColor", function() hv:setSkinColor(skin.skinColor) end, nil) end
        if skin.skinTexture ~= nil and hv.setSkinTextureIndex then
            safe("child:setSkinTextureIndex", function() hv:setSkinTextureIndex(math.floor(skin.skinTexture)) end, nil)
        end
    end
    if hair and hair.hairColor then
        if hv.setHairColor then safe("child:setHairColor", function() hv:setHairColor(hair.hairColor) end, nil) end
        if hv.setNaturalHairColor then safe("child:setNaturalHairColor", function() hv:setNaturalHairColor(hair.hairColor) end, nil) end
    end
    if hv.setHairModel then safe("child:setHairModelShort", function() hv:setHairModel(G.CHILD_HAIR) end, nil) end
    if hv.setBeardModel then
        safe("child:setBeardEmpty", function() hv:setBeardModel("") end, nil)
    end
    if hv.setBodyHairIndex then safe("child:setBodyHairIndex0", function() hv:setBodyHairIndex(0) end, nil) end
end

local function makeChildDescriptor(name, gender, skin, hair)
    if not SurvivorDesc or not SurvivorDesc.new then return nil, "SurvivorDesc unavailable" end
    local desc = safe("SurvivorDesc.new", function() return SurvivorDesc.new() end, nil)
    if not desc then return nil, "SurvivorDesc.new returned nil" end

    local adults = familyActors()
    local fallbackSurname = adults[1] and surnameOf(adults[1]) or ""
    local first, last = splitName(name, fallbackSurname)
    if desc.setForename then safe("desc:setForename", function() desc:setForename(first) end, nil) end
    if desc.setSurname then safe("desc:setSurname", function() desc:setSurname(last) end, nil) end
    if desc.setFemale then safe("desc:setFemale", function() desc:setFemale(gender == "girl") end, nil) end

    local hv = desc.getHumanVisual and safe("desc:getHumanVisual", function() return desc:getHumanVisual() end, nil) or nil
    applyAppearanceToHV(hv, skin, hair)
    return desc, "ok"
end

local function spawnCell()
    if getCell then
        local c = safe("getCell", function() return getCell() end, nil)
        if c then return c end
    end
    local w = getWorld and safe("getWorld", function() return getWorld() end, nil) or nil
    return w and w.getCell and safe("world:getCell", function() return w:getCell() end, nil) or nil
end

local function spawnPosition()
    local p = getPlayer and safe("getPlayer", function() return getPlayer() end, nil) or nil
    if not p then return nil end
    local x = numberValue(p.getX and safe("player:getX", function() return p:getX() end, nil) or nil, nil)
    local y = numberValue(p.getY and safe("player:getY", function() return p:getY() end, nil) or nil, nil)
    local z = numberValue(p.getZ and safe("player:getZ", function() return p:getZ() end, 0) or 0, 0)
    if x == nil or y == nil then return nil end
    return math.floor(x + 1), math.floor(y), math.floor(z or 0)
end

local function saveDir()
    if Core and Core.getMyDocumentFolder and getWorld and getFileSeparator then
        local ok, dir = pcall(function()
            return Core.getMyDocumentFolder() .. getFileSeparator() .. "Saves" .. getFileSeparator()
                .. tostring(getWorld():getGameMode()) .. getFileSeparator() .. getWorld():getWorld() .. getFileSeparator()
        end)
        if ok then return dir end
    end
    return nil
end

local function autoCreateAge3(name, explicitBaby, explicitCarrier)
    local L, J = p35l(), p35j()
    if not L or not J or type(J.ApplyChildLocksToActor) ~= "function" then
        return { ok=false, why="child_actor_lane_unavailable", source="hf67g_auto_child" }
    end

    local report, found = nil, nil
    local familyBridge = WolfBond and WolfBond.HF67BPostpartumChild or nil
    local baby = explicitBaby or (familyBridge and familyBridge._preferredBaby or nil)
    if not baby and type(L.FindWrappedBaby) == "function" then
        report, found = L.FindWrappedBaby()
        baby = type(found) == "table" and found[1] or nil
    end
    if not baby then
        return { ok=false, why="wrapped_baby_missing", source="hf67g_auto_child" }
    end

    local gender = babyGender(baby)
    local skinParent, hairParent = chooseParentVisuals()
    local desc, why = makeChildDescriptor(name, gender, skinParent, hairParent)
    if not desc then return { ok=false, why=why, source="hf67g_auto_child" } end

    local cell = spawnCell()
    local x, y, z = spawnPosition()
    if not cell or not x then
        return { ok=false, why="spawn_primitives_missing", source="hf67g_auto_child" }
    end
    if not IsoPlayer or not IsoPlayer.new then
        return { ok=false, why="IsoPlayer.new unavailable", source="hf67g_auto_child" }
    end

    local actor = safe("IsoPlayer.new auto child", function()
        return IsoPlayer.new(cell, desc, x, y, z)
    end, nil)
    if not actor then
        return { ok=false, why="IsoPlayer.new returned nil", source="hf67g_auto_child" }
    end

    if actor.setSceneCulled then safe("child:setSceneCulled", function() actor:setSceneCulled(false) end, nil) end
    if actor.setNPC then safe("child:setNPC", function() actor:setNPC(true) end, nil) end
    if actor.setBlockMovement then safe("child:setBlockMovement", function() actor:setBlockMovement(true) end, nil) end
    if actor.setDir and IsoDirections then safe("child:setDir", function() actor:setDir(IsoDirections.SE) end, nil) end

    J.pendingGender = gender
    J.pendingHair = G.CHILD_HAIR
    J.pendingName = name
    local locks = J.ApplyChildLocksToActor(actor, name, G.CHILD_HAIR)
    if not locks or locks.ok ~= true then
        if actor.removeFromWorld then safe("remove failed child", function() actor:removeFromWorld() end, nil) end
        if actor.removeFromSquare then safe("remove failed child square", function() actor:removeFromSquare() end, nil) end
        return { ok=false, why=tostring(locks and locks.why or "child_lock_failed"), source="hf67g_auto_child" }
    end

    applyAppearanceToHV(actor.getHumanVisual and safe("actor:getHumanVisual", function() return actor:getHumanVisual() end, nil) or nil, skinParent, hairParent)
    local ad = actor.getDescriptor and safe("actor:getDescriptor", function() return actor:getDescriptor() end, nil) or nil
    applyAppearanceToHV(ad and ad.getHumanVisual and safe("actorDesc:getHumanVisual", function() return ad:getHumanVisual() end, nil) or nil, skinParent, hairParent)
    if actor.resetModelNextFrame then safe("child:resetModelNextFrame", function() actor:resetModelNextFrame() end, nil) end

    local rec = itemRecord(baby)
    if rec then
        rec.gender = gender
        rec.inherited = rec.inherited or {}
        rec.inherited.skinSource = skinParent and skinParent.name or rec.inherited.skinSource
        rec.inherited.hairSource = hairParent and hairParent.name or rec.inherited.hairSource
        rec.inherited.skinTextureIndex = skinParent and skinParent.skinTexture or rec.inherited.skinTextureIndex
        rec.inherited.skinColor = skinParent and tostring(skinParent.skinColor or "") or rec.inherited.skinColor
        rec.inherited.hairColor = hairParent and tostring(hairParent.hairColor or "") or rec.inherited.hairColor
        rec.inherited.startingHair = G.CHILD_HAIR
        rec.childAppearanceSource = "hf67g_parent_inheritance_at_age3"
        rec.creatorTraitsUsed = false
        rec.traitsDevelopThroughGameplay = true
    end

    local md = actor.getModData and safe("child:getModData", function() return actor:getModData() end, nil) or nil
    if md then
        -- P35J's child-lock routine keeps its legacy "party style" marker for the
        -- existing audit/morph lane.  Record the real production route separately.
        md.WolfBondP35JCreationRoute = "hf67g_direct_survivordesc_no_creator_ui"
        md.WolfBondChildActorPolicy = "hf67g_direct_child_then_existing_child_locks"
        md.WolfBondChildTraitsFromCreator = false
        md.WolfBondChildTraitsDevelopThroughGameplay = true
        md.TDDUPHF67GAutoChild = true
        md.TDDUPHF67GSkinParent = skinParent and skinParent.name or "unknown"
        md.TDDUPHF67GHairParent = hairParent and hairParent.name or "unknown"
        md.TDDUPHF67GStartingHair = G.CHILD_HAIR
        md.TDDUPHF67GCreatorUIUsed = false
    end

    -- Restore the live profile handoff removed during the M0 parenthood
    -- consolidation.  Use the wrapped baby's existing persistent record only;
    -- do not create a second child profile or register the child as a companion.
    if rec and md then
        local oldId = tostring(md.WolfBondChildID or md.WolfBondChildId or md.childId or "")
        local childId = tostring(rec.childId or J.lastChildId or oldId or "")
        md.WolfBondChildhood = rec
        md.WolfBondChildRecord = rec
        md.WolfBondChildProfile = rec
        if childId ~= "" then
            md.WolfBondChildID = childId
            md.WolfBondChildId = childId
            md.childId = childId

            WolfBondChildhood = WolfBondChildhood or {}
            WolfBondChildhood.ChildActorLane = WolfBondChildhood.ChildActorLane or {}
            WolfBondChildhood.ChildActorLane.activeChildren =
                WolfBondChildhood.ChildActorLane.activeChildren or {}
            WolfBondChildhood.activeChildren = WolfBondChildhood.activeChildren or {}
            WolfBondChildhood.childActors = WolfBondChildhood.childActors or {}

            if oldId ~= "" and oldId ~= childId then
                WolfBondChildhood.ChildActorLane.activeChildren[oldId] = nil
                WolfBondChildhood.activeChildren[oldId] = nil
                WolfBondChildhood.childActors[oldId] = nil
            end

            WolfBondChildhood.ChildActorLane.activeChildren[childId] = {
                actor = actor,
                record = rec,
                source = "hf67g3m12_direct_child_handoff",
                noShellFallback = true,
                childIsoPlayerLane = true,
            }
            WolfBondChildhood.activeChildren[childId] = actor
            WolfBondChildhood.childActors[childId] = actor
            J.lastChildId = childId

            local D = WolfBondChildhood.P35DChildIsoPlayerLaneShellRetirement
            if D then
                D.activeChildActor = actor
                D.activeChildQuery = childId
            end
        end
    end

    local dir = saveDir()
    if dir and actor.save then
        safe("child:save", function()
            actor:save(dir .. "tddup_child_hf67g_" .. tostring(J.lastChildId or "child"))
            return true
        end, false)
    end

    if J.QueueAudit then safe("J.QueueAudit", function() return J.QueueAudit(20) end, nil) end
    G.lastActor = actor

    if WolfBondChildhood
        and type(WolfBondChildhood.DressChildPresentationShell) == "function" then
        local ok, why = safe("DressChildPresentationShell live child", function()
            return WolfBondChildhood.DressChildPresentationShell(actor, rec or {}, {
                reason = "hf67g3m12_direct_child_created",
                force = false,
                forceDefault = false,
            })
        end, false)
        log("live child outfit handoff ok=" .. tostring(ok)
            .. " result=" .. tostring(why))
    end

    local retention = rawget(_G, "TDDUPChildRetention")
    if retention and type(retention.CaptureLive) == "function" then
        local ok, why = safe("ChildRetention.CaptureLive", function()
            return retention.CaptureLive(actor, "hf67g3m12_direct_child_created")
        end, false)
        log("live child retention handoff ok=" .. tostring(ok)
            .. " result=" .. tostring(why))
    end

    local childOwner = WolfBond and WolfBond.HF67G3Child or nil
    if childOwner then
        if type(childOwner.ApplyUniformChildScale) == "function" then
            safe("HF67G3.ApplyUniformChildScale", function()
                return childOwner.ApplyUniformChildScale(actor, 3, "hf67g_direct_child_created")
            end, nil)
        end
        if type(childOwner.SetFollow) == "function" then
            safe("HF67G3.SetFollow", function() return childOwner.SetFollow(actor, true) end, nil)
        end
    end

    log("auto child created name=" .. tostring(name)
        .. " gender=" .. tostring(gender)
        .. " hair=Short"
        .. " skinParent=" .. tostring(skinParent and skinParent.name or "unknown")
        .. " hairParent=" .. tostring(hairParent and hairParent.name or "unknown")
        .. " creatorUI=false")
    return {
        ok=true,
        source="hf67g_auto_child",
        why="automatic_child_actor_created",
        autoCreated=true,
        createdThroughPartyStyleUI=false,
        creatorOpened=false,
        actor=actor,
        pendingGender=gender,
        pendingHair=G.CHILD_HAIR,
        skinParent=skinParent and skinParent.name or "unknown",
        hairParent=hairParent and hairParent.name or "unknown",
    }
end

function G.CreateAge3(carrier, baby, name, source)
    if not baby then
        return { ok=false, why="wrapped_baby_missing", source="hf67g1_auto_child" }
    end
    local result = autoCreateAge3(name or "Child", baby, carrier)
    if type(result) == "table" then
        result.requestSource = tostring(source or "family_age_up")
        result.directNoUI = true
    end
    return result
end

local function installAutoChild()
    local L = p35l()
    if not L or L.__hf67gAutoChildInstalled == true then return false end
    L._hf67gOriginalStartBirthdayFromWrappedBaby = L.StartBirthdayFromWrappedBaby
    L.StartBirthdayFromWrappedBaby = function(name, hair)
        name = tostring(name or L.pendingName or "Child")
        L.pendingName = name
        L.pendingHair = G.CHILD_HAIR
        local B = WolfBond and WolfBond.HF67BPostpartumChild or nil
        local baby = B and B._preferredBaby or nil
        local r = G.CreateAge3(nil, baby, name, "p35l_compat_wrapper")
        L.lastReport = r
        return r
    end
    L.__hf67gAutoChildInstalled = true

    local B = WolfBond and WolfBond.HF67BPostpartumChild or nil
    if B and B.StartBirthday and B.__hf67gShortHairWrapped ~= true then
        local old = B.StartBirthday
        B.StartBirthday = function(carrier, baby, source, requestedName, requestedHair)
            return old(carrier, baby, source, requestedName, G.CHILD_HAIR)
        end
        B.__hf67gShortHairWrapped = true
    end

    log("automatic age-3 child creation installed creatorUI=false inheritedAppearance=true traitsFromGameplay=true")
    return true
end

-- ---------------------------------------------------------------------------
-- Pregnancy discomfort + postpartum recovery.
-- ---------------------------------------------------------------------------

local function featureState(actor)
    local md = actor and actor.getModData and safe("actor:getModData", function() return actor:getModData() end, nil) or nil
    return md and md.WolfBondPregnancyFeatureBridge or nil
end

local function prepStatus(actor)
    local Q = WolfBond and WolfBond.BirthBagQuest or nil
    if Q and type(Q.GetStatus) == "function" then
        return safe("BirthBagQuest.GetStatus", function() return Q.GetStatus(actor, true) end, nil)
    end
    return nil
end

local function stats(actor)
    return actor and actor.getStats and safe("actor:getStats", function() return actor:getStats() end, nil) or nil
end

local function bodyDamage(actor)
    return actor and actor.getBodyDamage and safe("actor:getBodyDamage", function() return actor:getBodyDamage() end, nil) or nil
end

local function bodyPart(actor, enum)
    local bd = bodyDamage(actor)
    if bd and enum and bd.getBodyPart then
        return safe("getBodyPart", function() return bd:getBodyPart(enum) end, nil)
    end
    return nil
end

local function setPartPain(actor, enum, amount)
    local bp = bodyPart(actor, enum)
    if bp and bp.setAdditionalPain then
        safe("bodyPart:setAdditionalPain", function() bp:setAdditionalPain(math.max(0, amount or 0)) end, nil)
        return true
    end
    return false
end

local function addStress(actor, delta)
    local s = stats(actor)
    if s and s.getStress and s.setStress then
        safe("stats:setStress", function()
            local cur = numberValue(s:getStress(), 0) or 0
            s:setStress(math.max(0, math.min(1, cur + delta)))
        end, nil)
    end
end

local function setFatigueFloor(actor, floor)
    local s = stats(actor)
    if s and s.getFatigue and s.setFatigue then
        safe("stats:setFatigue", function()
            local cur = numberValue(s:getFatigue(), 0) or 0
            if cur < floor then s:setFatigue(math.min(1, floor)) end
        end, nil)
    end
end

local function addUnhappiness(actor, delta)
    local bd = bodyDamage(actor)
    if bd and bd.getUnhappynessLevel and bd.setUnhappynessLevel then
        safe("bodyDamage:setUnhappiness", function()
            local cur = numberValue(bd:getUnhappynessLevel(), 0) or 0
            bd:setUnhappynessLevel(math.max(0, math.min(100, cur + delta)))
        end, nil)
    end
end

local function pregnancyPulse(actor)
    local st = featureState(actor)
    if not st or st.pregnant ~= true or not isFemale(actor) then return end
    local month = math.floor(numberValue(st.month, 1) or 1)
    if month < 1 then month = 1 elseif month > 9 then month = 9 end

    local key = tostring(actor)
    local now = nowHours()
    local last = numberValue(G._lastPregnancyPulse[key], -999999) or -999999
    if now - last < 6 then return end
    G._lastPregnancyPulse[key] = now

    local prep = prepStatus(actor)
    local readiness = prep and numberValue(prep.maternalPreparedness or prep.preparedness, 0) or 0
    readiness = math.max(0, math.min(1, readiness or 0))

    -- The comfort items matter before the formal late-pregnancy checklist begins.
    -- A complete late-pregnancy bag adds further mitigation, but never erases the
    -- physical cost of pregnancy entirely.
    local comfortReady = 0
    if prep and prep.supportPillow then comfortReady = comfortReady + 1 end
    if prep and prep.electrolyte then comfortReady = comfortReady + 1 end
    if prep and prep.snackPack then comfortReady = comfortReady + 1 end
    local comfort = comfortReady / 3
    local reduction = 0.35 * comfort
    if month >= 7 then reduction = reduction + (0.25 * readiness) end
    reduction = math.max(0, math.min(0.60, reduction))
    local mitigation = 1.0 - reduction

    local basePain = ({1,2,3,4,5,7,9,11,14})[month] or 1
    local pain = basePain * mitigation

    if BodyPartType and BodyPartType.Torso_Lower then
        setPartPain(actor, BodyPartType.Torso_Lower, pain)
    end

    local fatigueFloor = math.min(0.48, 0.06 + (month * 0.035 * mitigation))
    setFatigueFloor(actor, fatigueFloor)
    addStress(actor, (0.002 + month * 0.0015) * mitigation)

    local md = actor:getModData()
    md.TDDUPPregnancyDiscomfort = {
        version=G.VERSION, month=month, preparedness=readiness,
        comfortPreparedness=comfort, mitigation=mitigation,
        lowerTorsoPain=pain, updatedHours=now,
    }
end

local function postpartumState(actor, create)
    if not actor or not actor.getModData then return nil end
    local md = safe("postpartum:getModData", function() return actor:getModData() end, nil)
    if not md then return nil end
    if create and type(md.TDDUPPostpartumRecovery) ~= "table" then md.TDDUPPostpartumRecovery = {} end
    return md.TDDUPPostpartumRecovery
end

local function recordPostpartumInjury(actor, state)
    -- v1.1 streamlined: postpartum recovery remains, but it no longer registers
    -- with a spouse medical ledger.
    if state then
        state.injuryRecorded = true
        state.medicalInjuryId = nil
    end
end

local function updatePostpartumLedgerCare(actor, state, due)
    -- Compatibility no-op: custom medical ledger removed.
end

local function dressingInterval(state, now)
    local age = math.max(0, now - (state.startedHours or now))
    if age < 24 then return 6 end
    if age < 72 then return 8 end
    return 12
end

local function startPostpartum(actor, partner, prep, source)
    if not actor or not isFemale(actor) then return false end
    local state = postpartumState(actor, true)
    local now = nowHours()
    if state.active == true and now - numberValue(state.startedHours, now) < 12 then return true end

    local readiness = prep and numberValue(prep.maternalPreparedness or prep.preparedness, 0) or 0
    readiness = math.max(0, math.min(1, readiness or 0))
    local severity = 1.0 - 0.45 * readiness
    local recoveryHours = 132 - (48 * readiness) -- 5.5 days unprepared -> 3.5 days fully prepared.

    state.version = G.VERSION
    state.active = true
    state.startedHours = now
    state.source = tostring(source or "birth")
    state.preparedness = readiness
    state.severity = severity
    state.recoveryHours = recoveryHours
    state.recoveryEndsHours = now + recoveryHours
    state.lastPulseHours = now - 6
    state.lastDressingHours = now
    state.nextDressingDueHours = now + ((prep and prep.postpartumPack) and 8 or 5)
    state.dressingChanges = 0
    state.careDue = false
    state.lochiaActive = true
    state.perinealTraumaActive = true
    state.injuryRecorded = false
    state.recovered = false
    state.partnerName = partner and actorName(partner) or nil

    if BodyPartType and BodyPartType.Torso_Lower then setPartPain(actor, BodyPartType.Torso_Lower, 0) end
    if BodyPartType and BodyPartType.Groin then setPartPain(actor, BodyPartType.Groin, 34 * severity) end
    setFatigueFloor(actor, 0.38 + 0.20 * severity)
    addStress(actor, 0.025 * severity)
    addUnhappiness(actor, 2.0 * severity)
    recordPostpartumInjury(actor, state)
    updatePostpartumLedgerCare(actor, state, false)

    say(actor, "I need to sit down. Everything hurts.")
    if partner then say(partner, "Sit. I've got the baby and the rest of it.") end
    halo("Postpartum recovery has begun.")

    log("postpartum started actor=" .. actorName(actor)
        .. " preparedness=" .. tostring(readiness)
        .. " recoveryHours=" .. tostring(recoveryHours)
        .. " dressingDueIn=" .. tostring(state.nextDressingDueHours - now)
)
    return true
end

function G.StartPostpartumAfterBirthPresentation(actor, partner, source)
    if not actor or not isFemale(actor) then return false, "invalid_carrier" end
    local prep = prepStatus(actor)
    return startPostpartum(
        actor,
        partner or partnerFor(actor),
        prep,
        source or "birth_presentation_complete")
end

local function archivePostpartumInjury(actor, state)
    -- Compatibility no-op: custom medical ledger removed.
end

local function postpartumPulse(actor)
    local state = postpartumState(actor, false)
    if not state or state.active ~= true then return end
    local now = nowHours()
    local age = math.max(0, now - numberValue(state.startedHours, now))
    local recoveryHours = math.max(24, numberValue(state.recoveryHours, 120) or 120)

    if age >= recoveryHours then
        state.active = false
        state.recovered = true
        state.lochiaActive = false
        state.perinealTraumaActive = false
        state.recoveredHours = now
        if BodyPartType and BodyPartType.Groin then setPartPain(actor, BodyPartType.Groin, 0) end
        archivePostpartumInjury(actor, state)
        say(actor, "I'm finally starting to feel steady again.")
        halo(actorName(actor) .. " is through the worst of postpartum recovery.")
        log("postpartum recovery complete actor=" .. actorName(actor) .. " hours=" .. tostring(age))
        return
    end

    local last = numberValue(state.lastPulseHours, -999999) or -999999
    if now - last < 6 then
        state.careDue = now >= numberValue(state.nextDressingDueHours, now + 1)
        updatePostpartumLedgerCare(actor, state, state.careDue)
        return
    end
    state.lastPulseHours = now

    local progress = math.max(0, math.min(1, age / recoveryHours))
    local remaining = 1 - progress
    local severity = numberValue(state.severity, 1) or 1
    state.careDue = now >= numberValue(state.nextDressingDueHours, now + 1)
    updatePostpartumLedgerCare(actor, state, state.careDue)

    local pain = (6 + 30 * remaining) * severity
    if state.careDue then pain = pain + 5 end
    if BodyPartType and BodyPartType.Groin then setPartPain(actor, BodyPartType.Groin, pain) end

    local fatigueFloor = math.max(0.16, (0.22 + 0.40 * remaining) * severity)
    setFatigueFloor(actor, fatigueFloor)
    if state.careDue then
        addStress(actor, 0.018 * severity)
        addUnhappiness(actor, 1.0 * severity)
    else
        addStress(actor, 0.004 * severity)
    end
end

local function fullType(item)
    return item and item.getFullType and tostring(safe("item:getFullType", function() return item:getFullType() end, "") or "") or ""
end

local function walkInventory(inv, out, seen, depth)
    if not inv or depth > 7 then return end
    local list = inv.getItems and safe("inventory:getItems", function() return inv:getItems() end, nil) or nil
    if not list then return end
    local n = numberValue(safe("items:size", function() return list:size() end, 0), 0) or 0
    for i=0,n-1 do
        local item = safe("items:get", function() return list:get(i) end, nil)
        if item and not seen[item] then
            seen[item] = true
            out[#out+1] = item
            local nested = item.getInventory and safe("item:getInventory", function() return item:getInventory() end, nil) or nil
            if nested then walkInventory(nested, out, seen, depth+1) end
        end
    end
end

local function allFamilyItems()
    local out, seen = {}, {}
    for _, a in ipairs(familyActors()) do
        local inv = a.getInventory and safe("actor:getInventory", function() return a:getInventory() end, nil) or nil
        if inv then walkInventory(inv, out, seen, 0) end
    end
    return out
end

local function matchesType(ft, names)
    for _, n in ipairs(names) do
        if ft == n or ft == "Base."..n or ft:sub(-(#n+1)) == "."..n then return true end
    end
    return false
end

local function removeItem(item)
    local c = item and item.getContainer and safe("item:getContainer", function() return item:getContainer() end, nil) or nil
    if c and c.Remove then
        return safe("container:Remove", function() c:Remove(item); return true end, false) == true
    end
    return false
end

local function consumeDressing()
    for _, item in ipairs(allFamilyItems()) do
        local ft = fullType(item)
        if matchesType(ft, {"WolfBondPostpartumRecoveryPack"}) then
            local md = item.getModData and safe("pack:getModData", function() return item:getModData() end, nil) or nil
            if md then
                local uses = math.floor(numberValue(md.TDDUPPostpartumDressingUses, 12) or 12)
                uses = uses - 1
                md.TDDUPPostpartumDressingUses = uses
                if uses <= 0 then removeItem(item) end
                return true, "postpartum_recovery_pack", math.max(0, uses)
            end
        end
    end
    for _, item in ipairs(allFamilyItems()) do
        local ft = fullType(item)
        if matchesType(ft, {"Bandage","RippedSheets","AlcoholRippedSheets","Bandaid"}) then
            removeItem(item)
            return true, ft, 0
        end
    end
    return false, "no_clean_dressing", 0
end

function G.ChangePostpartumDressing(actor)
    actor = actor or select(1, (function()
        for _, a in ipairs(familyActors()) do
            local s = postpartumState(a, false)
            if s and s.active == true then return a end
        end
        return nil
    end)())
    if not actor then return false, "no_active_postpartum_recovery" end
    local state = postpartumState(actor, false)
    if not state or state.active ~= true then return false, "not_postpartum" end

    local ok, supply, remaining = consumeDressing()
    if not ok then
        halo("A clean postpartum dressing is needed.")
        local partner = partnerFor(actor)
        if partner then say(partner, "We're out of clean dressings. I'll find something clean.") end
        return false, supply
    end

    local now = nowHours()
    state.dressingChanges = (numberValue(state.dressingChanges, 0) or 0) + 1
    state.lastDressingHours = now
    state.nextDressingDueHours = now + dressingInterval(state, now)
    state.careDue = false
    state.lastDressingSupply = tostring(supply)
    updatePostpartumLedgerCare(actor, state, false)
    if BodyPartType and BodyPartType.Groin then
        local age = math.max(0, now - numberValue(state.startedHours, now))
        local progress = math.min(1, age / math.max(24, numberValue(state.recoveryHours, 120) or 120))
        setPartPain(actor, BodyPartType.Groin, math.max(4, 18 * (1-progress) * (state.severity or 1)))
    end
    addStress(actor, -0.035)
    addUnhappiness(actor, -2.0)
    say(actor, "That's better. I needed that.")
    local partner = partnerFor(actor)
    if partner then say(partner, "Good. Now sit down before you wear yourself out.") end
    log("postpartum dressing changed actor=" .. actorName(actor)
        .. " supply=" .. tostring(supply)
        .. " packUses=" .. tostring(remaining)
        .. " nextDueHours=" .. tostring(state.nextDressingDueHours))
    return true, supply
end

function G.PostpartumStatus(actor)
    if not actor then
        for _, a in ipairs(familyActors()) do
            local s = postpartumState(a, false)
            if s and s.active == true then actor = a; break end
        end
    end
    local s = actor and postpartumState(actor, false) or nil
    if not s then return nil end
    s.actorName = actorName(actor)
    s.nowHours = nowHours()
    s.hoursSinceBirth = s.nowHours - numberValue(s.startedHours, s.nowHours)
    s.hoursRemaining = math.max(0, numberValue(s.recoveryEndsHours, s.nowHours) - s.nowHours)
    s.dressingDue = s.nowHours >= numberValue(s.nextDressingDueHours, s.nowHours + 1)
    return s
end


local function installBirthWrapper()
    local B = WolfBond and WolfBond.FamilyBirthActuator or nil
    if not B or type(B.PerformBirth) ~= "function" or B.__hf67gPostpartumWrapped == true then return false end
    local old = B.PerformBirth
    B.PerformBirth = function(actor, partner, source, opts)
        local prep = actor and prepStatus(actor) or nil
        local ok, result, a, b = old(actor, partner, source, opts)

        local birthPending = false
        if actor and actor.getModData then
            local amd = actor:getModData()
            birthPending = amd and (
                amd.WolfBondHF67DBirthPresentationActive == true
                or amd.WolfBondHF67DBirthFinalizerPending == true
            ) or false
        end

        if ok == true and actor and isFemale(actor) and birthPending ~= true then
            startPostpartum(actor, partner or partnerFor(actor), prep, source or "birth_actuator")
        elseif ok == true and birthPending == true then
            log("postpartum deferred until birth presentation completes actor="
                .. actorName(actor))
        end
        return ok, result, a, b
    end
    B.__hf67gPostpartumWrapped = true
    log("postpartum birth wrapper installed")
    return true
end

local function update()
    installAutoChild()
    installBirthWrapper()
    for _, actor in ipairs(familyActors()) do
        pregnancyPulse(actor)
        postpartumPulse(actor)
    end
end

function G.Install(reason)
    local a = installAutoChild()
    local b = installBirthWrapper()
    -- HF67G3M32: postpartum status/care is presented in the unified
    -- Spouse Health window. Do not register a second world-context submenu.
    G._contextInstalled = false
    G._installed = (p35l() ~= nil and p35j() ~= nil)
    if a or b then log("installed reason=" .. tostring(reason or "load") .. " autoChild=" .. tostring(a) .. " postpartum=" .. tostring(b)) end
    return G._installed
end

_G.TDDUP_HF67G2_AgeNewbornToChild = function()
    local B = WolfBond and WolfBond.HF67BPostpartumChild or nil
    if B and B.StartFirstFamilyBirthday then
        return B.StartFirstFamilyBirthday("hf67g2_direct_helper", "Child", G.CHILD_HAIR)
    end
    return false, "family_birthday_bridge_missing"
end
_G.TDDUP_HF67G1_AgeNewbornToChild = _G.TDDUP_HF67G2_AgeNewbornToChild
_G.TDDUP_HF67G_AgeNewbornToChild = _G.TDDUP_HF67G2_AgeNewbornToChild
_G.TDDUP_HF67G_RUNTIME_LOADED = G.VERSION

_G.TDDUP_HF67G_ChildStatus = function()
    local J = p35j()
    return J and J.Status and J.Status() or nil
end
_G.TDDUP_HF67G_PostpartumStatus = function()
    local s = G.PostpartumStatus()
    if s then
        log("postpartum status actor=" .. tostring(s.actorName)
            .. " active=" .. tostring(s.active)
            .. " hoursSinceBirth=" .. tostring(s.hoursSinceBirth)
            .. " hoursRemaining=" .. tostring(s.hoursRemaining)
            .. " dressingDue=" .. tostring(s.dressingDue)
            .. " preparedness=" .. tostring(s.preparedness))
    end
    return s
end
_G.TDDUP_HF67G_ChangePostpartumDressing = function() return G.ChangePostpartumDressing() end

G.Install("module_load")
if not G._eventsInstalled then
    if Events and Events.OnGameStart then Events.OnGameStart.Add(function() G.Install("OnGameStart"); update() end) end
    if Events and Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function() G.Install("OnCreatePlayer") end) end
    if Events and Events.EveryTenMinutes then Events.EveryTenMinutes.Add(update) end
    G._eventsInstalled = true
end

print("[TDDUP HF67G2] loaded " .. G.VERSION
    .. " childCreatorUI=false childHair=Short parentSkin50=true parentHairColor50=true"
    .. " childhoodTraits=gameplay postpartumRecovery=true postpartumDressingCare=true pregnancyDiscomfort=true"
    .. " postpartumContext=false spouseHealthIntegration=true")
