-- WolfForge HF67B
-- Postpartum / newborn / child production bridge.
-- Targeted repair only: no spouse movement, combat, Relax, vehicle, or animation ownership.

WolfBond = WolfBond or {}
WolfBond.HF67BPostpartumChild = WolfBond.HF67BPostpartumChild or {}
local B = WolfBond.HF67BPostpartumChild

B.VERSION = "0.3-hf67f-child-birthday-consume-carrier"
B.pending = B.pending or nil
B._installed = B._installed == true
B._preferredBaby = nil
B._lastStartReason = B._lastStartReason or nil

local function log(s)
    print("[TDDUP HF67F FamilyBridge] " .. tostring(s))
end

local function safe(label, fn, fallback)
    local ok,a,b,c,d = pcall(fn)
    if ok then
        if a == nil then return fallback,b,c,d end
        return a,b,c,d
    end
    log("safe failed label=" .. tostring(label) .. " err=" .. tostring(a))
    return fallback
end

local rawTonumber = tonumber
local function numberValue(value, fallback)
    if value == nil then return fallback end
    if type(value) == "number" then return value end
    -- Build 42.20 may expose Java Double/Integer values that Kahlua tonumber()
    -- tries to cast to String and crashes. Arithmetic coercion safely unwraps them.
    local ok, result = pcall(function() return value + 0 end)
    if ok and result ~= nil then return result end
    ok, result = pcall(function() return rawTonumber(tostring(value)) end)
    if ok and result ~= nil then return result end
    return fallback
end

local function nowHours()
    if getGameTime then
        local gt = safe("getGameTime", function() return getGameTime() end, nil)
        if gt and gt.getWorldAgeHours then
            return numberValue(safe("getWorldAgeHours", function() return gt:getWorldAgeHours() end, 0), 0) or 0
        end
    end
    return 0
end

local function actorName(a)
    if not a then return "nil" end
    local R = WolfBond and WolfBond.FamilyLifecycleRegistry or nil
    if R and R.ActorName then
        local n = safe("R.ActorName", function() return R.ActorName(a) end, nil)
        if n and tostring(n) ~= "" then return tostring(n) end
    end
    if a.getDescriptor then
        local d = safe("getDescriptor", function() return a:getDescriptor() end, nil)
        if d then
            local f = d.getForename and safe("getForename", function() return d:getForename() end, nil) or nil
            local l = d.getSurname and safe("getSurname", function() return d:getSurname() end, nil) or nil
            local n = tostring(f or "") .. ((l and tostring(l) ~= "") and (" " .. tostring(l)) or "")
            n = n:gsub("^%s+",""):gsub("%s+$","")
            if n ~= "" then return n end
        end
    end
    return tostring(a)
end

local function say(actor, text)
    if not actor or not text then return false end
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok,r = pcall(function()
            return WolfBond.PairedDialogue.say(actor, tostring(text), nil, { source = "family.postpartum_child" })
        end)
        if ok and r ~= false then return true end
        return false
    end
    if actor.Say then return safe("actor:Say.fallback-no-router", function() actor:Say(tostring(text)); return true end, false) == true end
    return false
end

local function registry()
    return WolfBond and WolfBond.FamilyLifecycleRegistry or nil
end

local function handoff()
    return WolfBondChildhood and WolfBondChildhood.BabyToChildHandoff or nil
end

local function actuator()
    return WolfBond and WolfBond.FamilyNewbornChildActuator or nil
end

local function p35l()
    return WolfBondChildhood and WolfBondChildhood.P35LPartyChildOnlyBirthdayBaseline or nil
end

local function p35j()
    return WolfBondChildhood and WolfBondChildhood.P35JPartyStyleChildCreatorAdoptionProbe or nil
end

local function familyActors()
    local R = registry()
    if R and R.GetFamilyActors then
        local a = safe("GetFamilyActors", function() return R.GetFamilyActors() end, {})
        if type(a) == "table" then return a end
    end
    local p = getPlayer and getPlayer() or nil
    if p then return {{actor=p, role="player"}} end
    return {}
end

local function inventoryItems(actor)
    local out = {}
    if not actor or not actor.getInventory then return out end
    local inv = safe("getInventory", function() return actor:getInventory() end, nil)
    local items = inv and inv.getItems and safe("getItems", function() return inv:getItems() end, nil) or nil
    if not items then return out end
    local n = numberValue(safe("size", function() return items:size() end, 0), 0) or 0
    for i=0,n-1 do
        local item = safe("getItem", function() return items:get(i) end, nil)
        if item then out[#out+1] = item end
    end
    return out
end

local function fullType(item)
    if item and item.getFullType then
        return tostring(safe("getFullType", function() return item:getFullType() end, "") or "")
    end
    return ""
end

local function looksWrappedBaby(item)
    if not item then return false end
    local ft = string.lower(fullType(item))
    if ft:find("babywrapped",1,true) or ft:find("wrappedbaby",1,true) then return true end
    local md = item.getModData and safe("item:getModData", function() return item:getModData() end, nil) or nil
    if type(md) == "table" then
        if md.WolfBondBabyWrapped == true or md.WolfBondBaby == true or md.WolfBondNewborn == true then return true end
        if type(md.WolfBondBabyCare) == "table" and (md.WolfBondBabyCare.isBaby == true or md.WolfBondBabyCare.retiredByChildhood == true) then return true end
        if type(md.WolfBondChildhood) == "table" and (md.WolfBondChildhood.physicalBabyRetired == true or md.WolfBondChildhood.convertedToProfile == true) then
            return ft:find("baby",1,true) ~= nil
        end
    end
    return false
end

local function containsItem(actor, wanted)
    if not actor or not wanted then return false end
    for _,it in ipairs(inventoryItems(actor)) do
        if it == wanted then return true end
    end
    return false
end

local function ownerOf(item)
    for _,rec in ipairs(familyActors()) do
        if containsItem(rec.actor, item) then return rec.actor,rec end
    end
    return nil,nil
end

local function babyName(item)
    if WolfBondBabyCare and WolfBondBabyCare.GetBabyDisplayName then
        local n = safe("GetBabyDisplayName", function() return WolfBondBabyCare.GetBabyDisplayName(item) end, nil)
        if n and tostring(n) ~= "" and tostring(n) ~= "Baby" then return tostring(n) end
    end
    if WolfBondChildhood and WolfBondChildhood.GetRecord then
        local r = safe("GetRecord", function() return WolfBondChildhood.GetRecord(item) end, nil)
        if r and r.name and tostring(r.name) ~= "" then return tostring(r.name) end
    end
    return "Child"
end

local function itemMD(item)
    if item and item.getModData then return safe("itemMD", function() return item:getModData() end, nil) end
    return nil
end

local function lifecycleCarrierForBaby(item, fallbackOwner)
    local R=registry()
    if not R then return fallbackOwner end
    local childId=nil
    if WolfBondChildhood and WolfBondChildhood.GetRecord then
        local rec=safe("GetRecordForCarrierResolve",function() return WolfBondChildhood.GetRecord(item) end,nil)
        if rec and rec.childId then childId=tostring(rec.childId) end
    end
    local imd=itemMD(item)
    if not childId and imd and type(imd.WolfBondFamilyLifecycle)=="table" and imd.WolfBondFamilyLifecycle.childId then
        childId=tostring(imd.WolfBondFamilyLifecycle.childId)
    end

    local birthCandidate=nil
    for _,entry in ipairs(familyActors()) do
        local actor=entry.actor
        local life=actor and R.Ensure and safe("R.EnsureCarrierResolve",function() return R.Ensure(actor) end,nil) or nil
        if life then
            if childId and life.childId and tostring(life.childId)==childId then return actor end
            if life.birthCompleted==true and life.babyCreated==true and life.childActorCreated~=true then
                birthCandidate=birthCandidate or actor
            end
        end
    end
    return birthCandidate or fallbackOwner
end

local function consumeConvertedBaby(item)
    if not item then return false,"missing_baby_item" end

    -- Clear either spouse's hand reference before removing the exact physical
    -- newborn carrier item. The child actor now owns the lifecycle identity.
    for _,rec in ipairs(familyActors()) do
        local actor=rec.actor
        if actor and actor.removeFromHands then
            safe("removeBabyFromHands", function() actor:removeFromHands(item) end, nil)
        else
            if actor and actor.getPrimaryHandItem and actor.setPrimaryHandItem then
                local primary=safe("getPrimaryHandItem",function() return actor:getPrimaryHandItem() end,nil)
                if primary==item then safe("clearPrimaryBaby",function() actor:setPrimaryHandItem(nil) end,nil) end
            end
            if actor and actor.getSecondaryHandItem and actor.setSecondaryHandItem then
                local secondary=safe("getSecondaryHandItem",function() return actor:getSecondaryHandItem() end,nil)
                if secondary==item then safe("clearSecondaryBaby",function() actor:setSecondaryHandItem(nil) end,nil) end
            end
        end
    end

    local container = item.getContainer and safe("baby:getContainer", function() return item:getContainer() end, nil) or nil
    if container and container.Remove then
        local ok=safe("babyContainer:Remove", function() container:Remove(item); return true end, false)
        if ok==true then return true,"consumed_after_child_actor_created" end
    end
    return false,"baby_container_remove_failed"
end

local rawBirthdayAnchor

local function childActorNewSince(oldActor)
    local J = p35j()
    local a = J and J.lastActor or nil
    if not a or a == oldActor or not a.getModData then return nil end
    local md = safe("childMD", function() return a:getModData() end, nil)
    if md and md.WolfBondP35JPartyStyleChild == true then return a end
    return nil
end

local function existingProfile(carrier, life)
    if not carrier or not life or not life.childId then return nil,nil end
    if WolfBondChildhood and WolfBondChildhood.FindChildProfileById then
        return safe("FindChildProfileById", function()
            return WolfBondChildhood.FindChildProfileById(carrier, life.childId)
        end, nil)
    end
    return nil,nil
end

local function linkActorToRecord(carrier, actor, profile, record, source)
    if not carrier or not actor or not record then return false,"missing_link_input" end
    local R = registry()
    local life = R and R.Ensure and safe("R.Ensure", function() return R.Ensure(carrier) end, nil) or nil
    local realId = tostring(record.childId or (life and life.childId) or "")
    if realId == "" then return false,"missing_child_id" end

    local amd = safe("actor:getModData", function() return actor:getModData() end, nil)
    if not amd then return false,"child_actor_moddata_missing" end
    local tempId = tostring(amd.WolfBondChildID or amd.WolfBondChildId or "")

    -- HF67G3K migration clue: preserve the temporary P35J id before canonical
    -- family-profile relink. Future retention saves use only realId.
    if tempId ~= "" and tempId ~= realId then
        record.childActorLegacyTempId = record.childActorLegacyTempId or tempId
    end

    amd.WolfBondP35JPartyStyleChild = true
    amd.WolfBondFamilyRole = "child"
    amd.familyRole = "child"
    amd.WolfBondChildActor = true
    amd.WolfBondChildID = realId
    amd.WolfBondChildId = realId
    amd.childId = realId
    amd.WolfBondChildhood = record
    amd.WolfBondHF67BProductionChild = true
    amd.WolfBondHF67BSource = tostring(source or "hf67b")
    amd.WolfBondNoAdultContent = true
    amd.WolfBondChildSafetyCensor = true
    amd.WolfBondNoCombat = true
    amd.WolfBondNoAnimationOwnership = true
    amd.WolfBondNoAutonomy = true

    record.childActorCreated = true
    record.pendingControllableCharacter = false
    record.profileOnly = false
    record.actorLayer = "p35j_party_style_child"
    record.childActorRoute = "hf67b_p35l_party_creator"
    record.childActorOnlineId = actor.getOnlineID and tostring(safe("getOnlineID", function() return actor:getOnlineID() end, "nil")) or "nil"
    record.childActorCreatedWorldAgeHours = record.childActorCreatedWorldAgeHours or nowHours()
    record.childPresentationShell = record.childPresentationShell or {}
    record.childPresentationShell.desired = false
    record.childPresentationShell.autoRelink = false

    if life then
        life.currentPhase = "child"
        life.childId = realId
        life.childProfileCreated = true
        life.childActorCreated = true
        life.pendingChildActor = false
        life.childActorRoute = "hf67b_p35l_party_creator"
        life.childActorCreatedWorldAgeHours = life.childActorCreatedWorldAgeHours or nowHours()
    end

    if profile and profile.getModData then
        local pmd = safe("profile:getModData", function() return profile:getModData() end, nil)
        if pmd then
            pmd.WolfBondFamilyLifecycle = pmd.WolfBondFamilyLifecycle or {}
            pmd.WolfBondFamilyLifecycle.childId = realId
            pmd.WolfBondFamilyLifecycle.currentPhase = "child"
            pmd.WolfBondFamilyLifecycle.childProfileCreated = true
            pmd.WolfBondFamilyLifecycle.childActorCreated = true
            pmd.WolfBondFamilyLifecycle.source = "hf67b_party_child_finalize"
        end
    end

    WolfBondChildhood.ChildActorLane = WolfBondChildhood.ChildActorLane or {}
    WolfBondChildhood.ChildActorLane.activeChildren = WolfBondChildhood.ChildActorLane.activeChildren or {}
    WolfBondChildhood.activeChildren = WolfBondChildhood.activeChildren or {}
    WolfBondChildhood.childActors = WolfBondChildhood.childActors or {}

    if tempId ~= "" and tempId ~= realId then
        WolfBondChildhood.ChildActorLane.activeChildren[tempId] = nil
        WolfBondChildhood.activeChildren[tempId] = nil
        WolfBondChildhood.childActors[tempId] = nil
    end
    WolfBondChildhood.ChildActorLane.activeChildren[realId] = {
        actor=actor, source="hf67b_p35l_party_creator", noShellFallback=true,
        childIsoPlayerLane=true, p35jPartyStyle=true,
    }
    WolfBondChildhood.activeChildren[realId] = actor
    WolfBondChildhood.childActors[realId] = actor

    local J = p35j()
    if J then J.lastActor=actor; J.lastChildId=realId end
    local D2 = WolfBondChildhood and WolfBondChildhood.P35D2ForceAdoptWrappedBaby or nil
    if D2 then D2.lastActor=actor; D2.lastChildId=realId end

    -- G3K is loaded later in Lua load order but is present by the time family
    -- gameplay finalizes a child. Capture immediately under canonical realId.
    if TDDUPChildRetention
        and type(TDDUPChildRetention.CaptureLive) == "function" then
        safe("G3K.CaptureLive", function()
            return TDDUPChildRetention.CaptureLive(
                actor,"hf67b_canonical_link")
        end, nil)
    end

    if R and R.AppendEvent then
        safe("AppendEvent", function()
            return R.AppendEvent(carrier, "child_actor_created", realId .. " source=hf67b_party_creator")
        end, nil)
    end
    return true,realId
end

function B.FinalizePending(source)
    local p = B.pending
    if not p then return false,"no_pending_birthday" end
    local J = p35j()
    if J and J.creationOpen == true then return false,"creator_open" end

    local actor = childActorNewSince(p.previousActor)
    if not actor then
        -- Creator closed without a new child: treat as a user cancellation and defer,
        -- never fall through to the old profile-only auto conversion.
        local md = itemMD(p.baby)
        if md then md.WolfBondHF67BBirthdayDeferredUntilHours = nowHours() + 6 end
        B.pending = nil
        log("birthday creator closed without child; deferred carrier=" .. actorName(p.carrier))
        return false,"creator_cancelled_deferred"
    end

    local L = p35l()
    if L and L.AuditPartyChild then
        local audit = safe("P35L.AuditPartyChild", function() return L.AuditPartyChild() end, nil)
        if not audit or audit.ok ~= true then
            if J and J.CleanupChild then safe("J.CleanupChild", function() return J.CleanupChild() end, nil) end
            B.pending = nil
            log("birthday child audit failed; actor removed instead of accepting conflict")
            return false,"party_child_audit_failed"
        end
    end

    local bmdPending=itemMD(p.baby)
    if bmdPending then bmdPending.TDDUPHF67GChildSpawnPending=nil end

    local R = registry()
    local life = R and R.Ensure and safe("R.Ensure", function() return R.Ensure(p.carrier) end, nil) or nil
    local profile,record = existingProfile(p.carrier, life)

    if not profile or not record then
        local N = actuator()
        if not N or not N.TryConvertActor then
            if J and J.CleanupChild then safe("J.CleanupChild", function() return J.CleanupChild() end, nil) end
            B.pending=nil
            return false,"newborn_child_actuator_missing"
        end
        local ok,result,pr,rec = safe("N.TryConvertActor", function()
            return N.TryConvertActor(p.carrier, "hf67b_party_child_finalize", 3)
        end, false)
        if ok ~= true or not pr or not rec then
            if J and J.CleanupChild then safe("J.CleanupChild", function() return J.CleanupChild() end, nil) end
            B.pending=nil
            log("profile conversion failed result=" .. tostring(result))
            return false,"profile_conversion_failed:" .. tostring(result)
        end
        profile,record = pr,rec
    end

    local linked,why = linkActorToRecord(p.carrier, actor, profile, record, source or "hf67b_finalize")
    if not linked then
        B.pending=nil
        return false,why
    end

    local growthOK=false
    if L and L.PostCreatorAuditAndGrowth then
        local gr = safe("P35L.PostCreatorAuditAndGrowth", function()
            return L.PostCreatorAuditAndGrowth(3, p.hair or "Messy")
        end, nil)
        growthOK = type(gr) == "table" and gr.ok == true
    end

    local partner = R and R.GetPartnerFor and safe("R.GetPartnerFor", function() return R.GetPartnerFor(p.carrier) end, nil) or nil
    local name = tostring(record.name or p.name or "kiddo")
    say(p.carrier, "Look at you, " .. name .. ". Three years already.")
    if partner then say(partner, "Come here, kiddo. Let me look at you.") end

    local bmd=itemMD(p.baby)
    if bmd then
        bmd.WolfBondHF67BBirthdayCompleted=true
        bmd.WolfBondHF67BBirthdayPending=nil
        bmd.WolfBondHF67FConsumedIntoChildActor=true
    end
    local babyConsumed,consumeWhy=consumeConvertedBaby(p.baby)
    B.pending=nil
    log("child birthday finalized carrier=" .. actorName(p.carrier)
        .. " child=" .. tostring(name)
        .. " childId=" .. tostring(why)
        .. " growth=" .. tostring(growthOK)
        .. " babyConsumed=" .. tostring(babyConsumed)
        .. " consumeWhy=" .. tostring(consumeWhy))
    return true,babyConsumed and "child_actor_created_baby_consumed" or "child_actor_created_baby_consume_failed"
end

rawBirthdayAnchor = function(carrier, life)
    local H=handoff()
    if not carrier then return nil end
    local preferred=nil

    -- The newborn may be in either parent's hands/inventory. Match it back to the
    -- pregnancy lifecycle childId instead of assuming the mother still carries it.
    for _,familyEntry in ipairs(familyActors()) do
        for _,item in ipairs(inventoryItems(familyEntry.actor)) do
            if looksWrappedBaby(item) then
                local md=itemMD(item) or {}
                local rec=WolfBondChildhood and WolfBondChildhood.GetRecord and safe("GetRecord", function() return WolfBondChildhood.GetRecord(item) end, nil) or nil
                local id=rec and rec.childId or (md.WolfBondFamilyLifecycle and md.WolfBondFamilyLifecycle.childId)
                if not life or not life.childId or not id or tostring(id)==tostring(life.childId) then
                    local ready=false
                    if H and H.GetReadyInfo then
                        ready = safe("H.GetReadyInfo", function() return H.GetReadyInfo(item) end, false) == true
                    end
                    if ready or (rec and (numberValue(rec.ageYears or rec.debugAgeYears, 0) or 0) >= 3) or (life and life.childProfileCreated==true) then
                        preferred=item
                        break
                    end
                end
            end
        end
        if preferred then break end
    end
    return preferred
end

function B.StartBirthday(carrier, baby, source, requestedName, requestedHair)
    if not carrier or not baby then return false,"missing_carrier_or_baby" end
    if B.pending then return false,"birthday_already_pending" end

    -- HF67G1: force-load the direct child runtime if autoload order missed it.
    local G = WolfBond and WolfBond.HF67GFamilyRecovery or nil
    if (not G or type(G.CreateAge3) ~= "function") and require then
        pcall(function() require("ZZZZZZZZ_TDDUP_HF67G1_AutoChildPostpartum") end)
        G = WolfBond and WolfBond.HF67GFamilyRecovery or nil
    end
    local directMode = G and type(G.CreateAge3) == "function"
    if not directMode then
        return false,"hf67g1_direct_child_runtime_missing"
    end

    local J=p35j()
    if not J then return false,"child_actor_lock_lane_missing" end

    local md=itemMD(baby)
    if md and directMode then
        -- Hold profile-only conversion until the real child actor exists.
        md.TDDUPHF67GChildSpawnPending=true
        md.TDDUPHF67GChildSpawnPendingSource=tostring(source or "family_age_up")
    end

    local H = handoff()
    if H and H.GetReadyInfo and H.MarkAgeReady then
        local ready = safe("H.GetReadyInfo", function() return H.GetReadyInfo(baby) end, false) == true
        if not ready and H.IsNewbornBabyItem and safe("H.IsNewbornBabyItem", function() return H.IsNewbornBabyItem(baby) end, false) == true then
            local marked, markWhy = safe("H.MarkAgeReady", function()
                return H.MarkAgeReady(carrier, baby, 3, { source=tostring(source or "hf67g1_birthday") })
            end, false)
            if marked ~= true then
                if md then md.TDDUPHF67GChildSpawnPending=nil end
                return false,"mark_age_ready_failed:" .. tostring(markWhy)
            end
        end
    end

    if md then
        local defer=numberValue(md.WolfBondHF67BBirthdayDeferredUntilHours or 0, 0) or 0
        if defer > nowHours() then
            md.TDDUPHF67GChildSpawnPending=nil
            return false,"birthday_deferred"
        end
        md.WolfBondHF67BBirthdayPending=true
    end

    local name=tostring(requestedName or babyName(baby) or "Child")
    if name == "" then name = "Child" end
    local hair="Short"
    B._preferredBaby=baby
    local previous=J.lastActor

    local result=safe("HF67G1.CreateAge3", function()
        return G.CreateAge3(carrier, baby, name, source or "family_age_up")
    end,nil)
    B._preferredBaby=nil

    if not result or result.ok ~= true then
        if md then
            md.WolfBondHF67BBirthdayPending=nil
            md.TDDUPHF67GChildSpawnPending=nil
        end
        log("automatic child creation failed carrier=" .. actorName(carrier)
            .. " mode=hf67g1_direct_no_ui"
            .. " reason=" .. tostring(result and result.why or "unknown"))
        return false,tostring(result and result.why or "child_creation_failed")
    end

    B.pending={
        carrier=carrier, baby=baby, name=name, hair=hair, previousActor=previous,
        startedHours=nowHours(), source=tostring(source or "age_ready"),
        directNoUI=true,
    }
    if B.ArmFinalizePoll then B.ArmFinalizePoll() end
    log("automatic child creation started carrier=" .. actorName(carrier) .. " child=" .. tostring(name)
        .. " mode=hf67g1_direct_no_ui"
        .. " source=" .. tostring(source or "age_ready"))
    return true,"auto_child_created_pending_finalize"
end

function B.StartBirthdayForItem(baby, source, requestedName, requestedHair)
    if not baby then return false,"missing_baby" end
    local owner = ownerOf(baby)
    if not owner then return false,"baby_not_in_bonded_family_inventory" end
    -- The hand/inventory holder can be either spouse. Aging must stay attached to
    -- the pregnancy/newborn lifecycle carrier, not whichever parent is holding the baby.
    local carrier = lifecycleCarrierForBaby(baby, owner)
    return B.StartBirthday(carrier, baby, source or "family_item", requestedName, requestedHair)
end

function B.StartFirstFamilyBirthday(source, requestedName, requestedHair)
    local R = registry()
    for _,rec in ipairs(familyActors()) do
        local carrier = rec.actor
        local life = R and R.Ensure and safe("R.Ensure", function() return R.Ensure(carrier) end, nil) or nil
        for _,item in ipairs(inventoryItems(carrier)) do
            if looksWrappedBaby(item) then
                -- A previous profile-only Age 3 action may already have marked the
                -- physical baby converted.  That is still a valid recovery anchor
                -- until a real guarded child actor exists.
                if not life or life.childActorCreated ~= true then
                    return B.StartBirthdayForItem(item, source or "first_family_baby", requestedName, requestedHair)
                end
            end
        end
    end
    return false,"no_family_newborn_for_birthday"
end

function B.ScanReady(source)
    if B.pending then return B.FinalizePending(source or "pending_scan") end

    local R,H=registry(),handoff()
    if not R or not H then return false,"family_lifecycle_or_handoff_missing" end
    for _,rec in ipairs(familyActors()) do
        local carrier=rec.actor
        local life=R.Ensure and safe("R.Ensure", function() return R.Ensure(carrier) end,nil) or nil
        if life and life.birthCompleted==true and life.babyCreated==true and life.childActorCreated~=true then
            local baby=rawBirthdayAnchor(carrier,life)
            if baby then
                local md=itemMD(baby) or {}
                local defer=numberValue(md.WolfBondHF67BBirthdayDeferredUntilHours or 0, 0) or 0
                if defer <= nowHours() then
                    return B.StartBirthday(carrier,baby,source or "age_ready_scan")
                end
                return false,"birthday_deferred"
            end
        end
    end
    return false,"no_age_ready_family_newborn"
end

function B.ArmFinalizePoll()
    if not (Events and Events.OnTick) or B._pendingTick then return false end
    local settleTicks = 0
    B._pendingTick = function()
        if not B.pending then
            if Events and Events.OnTick and B._pendingTick then Events.OnTick.Remove(B._pendingTick) end
            B._pendingTick = nil
            return
        end
        local J = p35j()
        if J and J.creationOpen == true then
            settleTicks = 0
            return
        end
        -- Let the accepted party-style child enter the world/render census before
        -- P35L performs its unique-lane audit.
        settleTicks = settleTicks + 1
        if settleTicks < 30 then return end
        if Events and Events.OnTick and B._pendingTick then Events.OnTick.Remove(B._pendingTick) end
        B._pendingTick = nil
        B.FinalizePending("creator_tick_finalize")
    end
    Events.OnTick.Add(B._pendingTick)
    return true
end

local function patchP35LFamilyInventory()
    local L=p35l()
    if not L or L._hf67bFamilyInventoryWrapped==true then return false end
    L._hf67bOriginalFindWrappedBaby=L.FindWrappedBaby
    L.FindWrappedBaby=function()
        local found={}
        if B._preferredBaby and looksWrappedBaby(B._preferredBaby) then
            found[1]=B._preferredBaby
        else
            for _,rec in ipairs(familyActors()) do
                for _,item in ipairs(inventoryItems(rec.actor)) do
                    if looksWrappedBaby(item) then found[#found+1]=item end
                end
            end
        end
        local r={
            version=B.VERSION, source="hf67d_family_find_wrapped_baby",
            ok=#found>0, foundCount=tostring(#found),
            firstType=found[1] and fullType(found[1]) or "nil",
            firstName=found[1] and babyName(found[1]) or "nil",
            why=(#found>0) and "wrapped_baby_found_in_bonded_family_inventory" or "no_wrapped_baby_in_bonded_family_inventory",
            verdict=(#found>0) and "hf67d_family_baby_ready_for_party_creator" or "hf67d_family_baby_missing"
        }
        L.lastReport=r
        return r,found
    end
    L._hf67bFamilyInventoryWrapped=true
    return true
end

local function patchNewbornAutoTransition()
    local N=actuator()
    if not N or N._hf67bBirthdayUpdateWrapped==true or not N.Update then return false end
    N._hf67bOriginalUpdate=N.Update
    N.Update=function(source)
        local started,why=B.ScanReady("NewbornChildActuator:"..tostring(source or "update"))
        if started==true or why~="no_age_ready_family_newborn" then
            return started,why
        end
        return N._hf67bOriginalUpdate(source)
    end
    N._hf67bBirthdayUpdateWrapped=true
    return true
end

local function patchLifecyclePreservation()
    local R=registry()
    if not R or R._hf67bChildActorPreserveWrapped==true or not R.Ensure then return false end
    local orig=R.Ensure
    R._hf67bOriginalEnsure=orig
    R.Ensure=function(actor)
        local d=actor and actor.getModData and safe("actor:getModData",function() return actor:getModData() end,nil) or nil
        local before=d and d.WolfBondFamilyLifecycle and d.WolfBondFamilyLifecycle.childActorCreated==true
        local life=orig(actor)
        if life and before then life.childActorCreated=true end
        return life
    end
    R._hf67bChildActorPreserveWrapped=true
    return true
end

function B.Install(reason)
    local a=patchP35LFamilyInventory()
    local b=patchNewbornAutoTransition()
    local c=patchLifecyclePreservation()
    if a or b or c then
        log("installed reason="..tostring(reason or "load")
            .." familyInventory="..tostring(a)
            .." birthdayUpdate="..tostring(b)
            .." lifecyclePreserve="..tostring(c))
    end
    B._installed = (p35l() ~= nil and actuator() ~= nil and registry() ~= nil)
    return B._installed
end

function B.Status()
    B.Install("status")
    local p=B.pending
    log("status installed="..tostring(B._installed)
        .." pending="..tostring(p~=nil)
        .." carrier="..tostring(p and actorName(p.carrier) or "nil")
        .." child="..tostring(p and p.name or "nil"))
    return B._installed,p
end

_G.WolfBond_HF67B_ChildBirthdayScan=function() B.Install("console_scan"); return B.ScanReady("console_scan") end
_G.WolfBond_HF67B_ChildBirthdayStatus=function() return B.Status() end
_G.WolfBond_HF67D_ChildBirthdayScan=_G.WolfBond_HF67B_ChildBirthdayScan
_G.WolfBond_HF67D_ChildBirthdayStatus=_G.WolfBond_HF67B_ChildBirthdayStatus
_G.WolfBond_HF67F_ChildBirthdayScan=_G.WolfBond_HF67B_ChildBirthdayScan
_G.WolfBond_HF67F_ChildBirthdayStatus=_G.WolfBond_HF67B_ChildBirthdayStatus

B.Install("module_load")
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() B.Install("OnGameStart") end) end

log("loaded "..B.VERSION.." safeChildRoute=P35L/P35J familyInventory=true directD2=false")
