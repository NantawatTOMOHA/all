-- TDDUP HF67G3K Child Retention
--
-- Missing architecture repaired:
--   live child IsoPlayer -> OnSave actor:save(canonical childId path)
--   OnGameStart -> IsoPlayer.new(...) -> actor:load(canonical path)
--   relink all current child owners to the restored actor
--
-- Important:
--   * child is NOT registered in WolfCompanion.members
--   * no spouse/combat ownership
--   * no teleport or setX/setY/setCurrentSquare repair
--   * M5.2 remains locomotion owner
--   * GrowthMorph M2.7 remains body/age owner
--
-- Old-save migration:
-- if the persistent child profile exists but no canonical G3K actor save exists,
-- rebuild one child actor from the profile, relink it, and immediately establish
-- the canonical actor save for future reloads.

TDDUPChildRetention = TDDUPChildRetention or {}
local R = TDDUPChildRetention

R.VERSION = "0.1.6-hf67g3m23-new-game-carrier-guard"
R.STORE_KEY = "TDDUP_ChildRetention"
R.SCHEMA = 1
R._ticks = tonumber(R._ticks) or 0
R._restoreDone = R._restoreDone == true
R._restoreInstalled = R._restoreInstalled == true
R._lastActor = R._lastActor or nil
R._lastResult = R._lastResult or "not_run"

local function safe(label, fn, fallback)
    local ok,a,b,c = pcall(fn)
    if ok then
        if a == nil then return fallback,b,c end
        return a,b,c
    end
    print("[TDDUPChildRetention] safe failed label="
        .. tostring(label) .. " error=" .. tostring(a))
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

local function actorMD(actor)
    if not actor or not actor.getModData then return nil end
    return safe("actor:getModData",
        function() return actor:getModData() end, nil)
end

local function isChild(actor)
    local m = actorMD(actor)
    if not m then return false end
    return m.WolfBondFamilyRole == "child"
        or m.familyRole == "child"
        or m.WolfBondChildActor == true
        or m.WolfBondDescendant == true
        or m.WolfBondP35JPartyStyleChild == true
        or m.WolfBondChildID ~= nil
        or m.WolfBondChildId ~= nil
        or m.TDDUPHF67GAutoChild == true
end

local function actorName(actor)
    if not actor then return "nil" end
    if actor.getDescriptor then
        local d = safe("getDescriptor",
            function() return actor:getDescriptor() end, nil)
        if d then
            local f = d.getForename
                and safe("getForename", function() return d:getForename() end, "")
                or ""
            local s = d.getSurname
                and safe("getSurname", function() return d:getSurname() end, "")
                or ""
            f = tostring(f or "")
            s = tostring(s or "")
            if f ~= "" or s ~= "" then
                return (f .. ((f ~= "" and s ~= "") and " " or "") .. s)
            end
        end
    end
    return tostring(actor)
end

local function getStore()
    if not ModData or not ModData.getOrCreate then
        return nil
    end
    local data = ModData.getOrCreate(R.STORE_KEY)
    data.schema = R.SCHEMA
    data.version = R.VERSION
    data.child = data.child or {}
    return data
end

local function transmit()
    if ModData and ModData.transmit then
        safe("ModData.transmit", function()
            ModData.transmit(R.STORE_KEY)
            return true
        end, false)
    end
end

local function saveDir()
    if not Core or not Core.getMyDocumentFolder
        or not getWorld or not getFileSeparator then
        return nil
    end

    return safe("saveDir", function()
        return Core.getMyDocumentFolder()
            .. getFileSeparator()
            .. "Saves"
            .. getFileSeparator()
            .. tostring(getWorld():getGameMode())
            .. getFileSeparator()
            .. getWorld():getWorld()
            .. getFileSeparator()
    end, nil)
end

local function sanitizeId(value)
    local s = tostring(value or "child")
    s = s:gsub("[^%w%-%_]", "_")
    if s == "" then s = "child" end
    return s
end

local function saveKey(childId)
    return "tddup_child_actor_" .. sanitizeId(childId)
end

local function savePath(childId)
    local dir = saveDir()
    if not dir then return nil end
    return dir .. saveKey(childId)
end

local function p35j()
    return WolfBondChildhood
        and WolfBondChildhood.P35JPartyStyleChildCreatorAdoptionProbe
        or nil
end

local function p35d()
    return WolfBondChildhood
        and WolfBondChildhood.P35DChildIsoPlayerLaneShellRetirement
        or nil
end

local function p35d2()
    return WolfBondChildhood
        and WolfBondChildhood.P35D2ForceAdoptWrappedBaby
        or nil
end

local function knownLiveChild()
    if R._lastActor and isChild(R._lastActor) then
        return R._lastActor, "retention.cached"
    end

    if TDDUPMorph and type(TDDUPMorph.GetLastActor) == "function" then
        local a = safe("TDDUPMorph.GetLastActor",
            function() return TDDUPMorph.GetLastActor() end, nil)
        if isChild(a) then
            R._lastActor = a
            return a, "GrowthMorph.lastActor"
        end
    end

    local J = p35j()
    if J and isChild(J.lastActor) then
        R._lastActor = J.lastActor
        return J.lastActor, "P35J.lastActor"
    end

    local D = p35d()
    if D and isChild(D.activeChildActor) then
        R._lastActor = D.activeChildActor
        return D.activeChildActor, "P35D.activeChildActor"
    end

    local D2 = p35d2()
    if D2 and isChild(D2.lastActor) then
        R._lastActor = D2.lastActor
        return D2.lastActor, "P35D2.lastActor"
    end

    local G = WolfBond and WolfBond.HF67GFamilyRecovery or nil
    if G and isChild(G.lastActor) then
        R._lastActor = G.lastActor
        return G.lastActor, "HF67GFamilyRecovery.lastActor"
    end

    -- HF67G3M0 removed several legacy discovery/relink layers.  The live child
    -- IsoPlayer can still exist while all of the old owner pointers are nil.
    -- Recover only from the explicit child lane tables and the four supported
    -- specific-player slots; do not scan the world, squares, or WolfCompanion.
    local C = WolfBondChildhood or {}
    local lane = C.ChildActorLane
    if lane and type(lane.activeChildren) == "table" then
        for key, entry in pairs(lane.activeChildren) do
            local a = type(entry) == "table" and entry.actor or entry
            if isChild(a) then
                R._lastActor = a
                return a, "ChildActorLane.activeChildren." .. tostring(key)
            end
        end
    end
    if type(C.activeChildren) == "table" then
        for key, a in pairs(C.activeChildren) do
            if isChild(a) then
                R._lastActor = a
                return a, "WolfBondChildhood.activeChildren." .. tostring(key)
            end
        end
    end
    if type(C.childActors) == "table" then
        for key, a in pairs(C.childActors) do
            if isChild(a) then
                R._lastActor = a
                return a, "WolfBondChildhood.childActors." .. tostring(key)
            end
        end
    end

    if getSpecificPlayer then
        for i=0,3 do
            local a = safe("getSpecificPlayer[" .. tostring(i) .. "]",
                function() return getSpecificPlayer(i) end, nil)
            if isChild(a) then
                R._lastActor = a
                return a, "getSpecificPlayer." .. tostring(i)
            end
        end
    end

    return nil, "none"
end

local function resolveCarrier()
    -- M0.23: resolve from known live character actors before consulting the
    -- legacy LifecycleDebug resolver.  On a fresh world that resolver can see
    -- non-character moving objects during startup and its FamilyRuntime
    -- ResolveActor path probes getModData(), producing "no getModData" errors.
    local candidates = {}
    local function addCandidate(a)
        if a and actorMD(a) then
            candidates[#candidates+1] = a
        end
    end

    if getSpecificPlayer then
        local p = safe("getSpecificPlayer0",
            function() return getSpecificPlayer(0) end, nil)
        addCandidate(p)
    elseif getPlayer then
        local p = safe("getPlayer", getPlayer, nil)
        addCandidate(p)
    end

    if WolfCompanion and type(WolfCompanion.members) == "table" then
        for i=1,#WolfCompanion.members do
            addCandidate(WolfCompanion.members[i])
        end
    end

    for _,a in ipairs(candidates) do
        local female = nil
        if a.isFemale then
            female = safe("isFemale", function() return a:isFemale() end, nil)
        end
        if female == true then
            return a, "female_family_actor"
        end
    end

    if candidates[1] then
        return candidates[1], "family_fallback"
    end

    -- Fallback only when no validated live family actor exists.
    local D = TDDUP and TDDUP.HF67LifecycleDebug or nil
    if D and type(D.ResolveCarrier) == "function" then
        local a = safe("HF67LifecycleDebug.ResolveCarrier",
            function() return D.ResolveCarrier("auto") end, nil)
        if a and actorMD(a) then
            return a, "HF67LifecycleDebug"
        end
    end

    return nil, "none"
end

local function recordOfActor(actor)
    local m = actorMD(actor)
    if not m then return nil end
    if type(m.WolfBondChildhood) == "table" then
        return m.WolfBondChildhood
    end
    if type(m.WolfBondChildRecord) == "table" then
        return m.WolfBondChildRecord
    end
    return nil
end

local function recoverRecordFromActor(actor)
    local existing = recordOfActor(actor)
    if type(existing) == "table" then return existing, "actor_moddata" end

    local m = actorMD(actor)
    if not m then return nil, "actor_moddata_missing" end
    local childId = tostring(m.WolfBondChildID or m.WolfBondChildId or m.childId or "")
    if childId == "" then return nil, "child_id_missing" end

    -- Prefer an existing canonical record table if M0 merely severed the actor link.
    local tables = {}
    local function addRecordTable(t)
        if type(t) == "table" then tables[#tables+1] = t end
    end
    addRecordTable(WolfBondChildhood and WolfBondChildhood.ChildRecords or nil)
    addRecordTable(WolfBondChildhood and WolfBondChildhood.ChildProfiles or nil)
    addRecordTable(WolfBondChildhood and WolfBondChildhood.Children or nil)
    addRecordTable(WolfBond and WolfBond.ChildRecords or nil)
    addRecordTable(WolfBond and WolfBond.ChildProfiles or nil)
    addRecordTable(WolfBond and WolfBond.Children or nil)
    for _, t in ipairs(tables) do
        if type(t) == "table" and type(t[childId]) == "table" then
            m.WolfBondChildhood = t[childId]
            m.WolfBondChildRecord = t[childId]
            return t[childId], "canonical_table"
        end
    end

    -- Last-resort migration for an already-live child whose profile linkage was
    -- removed by the M0 consolidation.  Rebuild only identity/age fields that
    -- are present on the actor; do not synthesize parentage, skills, or history.
    local female = false
    if actor.isFemale then
        female = safe("child:isFemale", function() return actor:isFemale() end, false) == true
    end
    local age = num(m.WolfBondAgeYears or m.ageYears, 3) or 3
    local record = {
        childId = childId,
        name = actorName(actor),
        displayName = actorName(actor),
        ageYears = age,
        stage = tostring(m.WolfBondChildStage or m.stage or "toddler"),
        gender = female and "female" or "male",
        childActorCreated = true,
        profileOnly = false,
        recoveredFromLiveActor = true,
        recoveredBy = R.VERSION,
    }

    m.WolfBondChildhood = record
    m.WolfBondChildRecord = record
    m.WolfBondChildProfile = record

    WolfBondChildhood = WolfBondChildhood or {}
    WolfBondChildhood.ChildRecords = WolfBondChildhood.ChildRecords or {}
    WolfBondChildhood.ChildProfiles = WolfBondChildhood.ChildProfiles or {}
    WolfBondChildhood.Children = WolfBondChildhood.Children or {}
    WolfBondChildhood.ChildRecords[childId] = record
    WolfBondChildhood.ChildProfiles[childId] = record
    WolfBondChildhood.Children[childId] = record

    WolfBond = WolfBond or {}
    WolfBond.ChildRecords = WolfBond.ChildRecords or {}
    WolfBond.ChildProfiles = WolfBond.ChildProfiles or {}
    WolfBond.Children = WolfBond.Children or {}
    WolfBond.ChildRecords[childId] = record
    WolfBond.ChildProfiles[childId] = record
    WolfBond.Children[childId] = record

    print("[TDDUPChildRetention] recovered minimal live-child record"
        .. " childId=" .. tostring(childId)
        .. " name=" .. tostring(record.name)
        .. " age=" .. tostring(age)
        .. " source=actor_moddata_only")

    return record, "actor_moddata_migration"
end

local function updateRecordAging(record)
    if type(record) ~= "table" then return end
    if WolfBondChildhood
        and type(WolfBondChildhood.UpdateRecordAging) == "function" then
        safe("UpdateRecordAging", function()
            WolfBondChildhood.UpdateRecordAging(record)
            return true
        end, false)
    end
end

local function profileFromCarrier(carrier, childId)
    if not carrier or not childId or childId == "" then
        return nil,nil
    end
    if WolfBondChildhood
        and type(WolfBondChildhood.FindChildProfileById) == "function" then
        local profile,record = safe("FindChildProfileById", function()
            return WolfBondChildhood.FindChildProfileById(carrier, childId)
        end, nil)
        if record then
            updateRecordAging(record)
            return profile,record
        end
    end
    return nil,nil
end

local function inventoryItems(actor)
    local out = {}
    if not actor or not actor.getInventory then return out end
    local inv = safe("getInventory", function() return actor:getInventory() end, nil)
    local items = inv and inv.getItems
        and safe("getItems", function() return inv:getItems() end, nil)
        or nil
    if not items or not items.size or not items.get then return out end
    local n = num(safe("items:size",
        function() return items:size() end, 0),0)
    for i=0,n-1 do
        local item = safe("items:get", function() return items:get(i) end, nil)
        if item then out[#out+1] = item end
    end
    return out
end

local function scanProfile(actor)
    if not actor or not WolfBondChildhood then return nil,nil end
    for _,item in ipairs(inventoryItems(actor)) do
        local record = nil
        if type(WolfBondChildhood.GetRecord) == "function" then
            record = safe("GetRecord", function()
                return WolfBondChildhood.GetRecord(item)
            end, nil)
        end
        if type(record) == "table" and record.childId then
            local role = type(WolfBondChildhood.GetItemRole) == "function"
                and safe("GetItemRole", function()
                    return WolfBondChildhood.GetItemRole(item)
                end, nil)
                or nil
            if role == "child_profile_marker"
                or role == "retired_baby_carrier"
                or record.childActorCreated == true
                or num(record.ageYears,0) >= 3 then
                updateRecordAging(record)
                return item,record
            end
        end
    end
    return nil,nil
end

local function persistentProfile()
    local store = getStore()
    local storedId = store and store.child
        and tostring(store.child.childId or "")
        or ""

    local carrier,carrierSource = resolveCarrier()
    if carrier then
        local life = actorMD(carrier)
        life = life and life.WolfBondFamilyLifecycle or nil
        local lifeId = life and tostring(life.childId or "") or ""

        for _,id in ipairs({ storedId, lifeId }) do
            if id ~= "" then
                local profile,record = profileFromCarrier(carrier,id)
                if record then
                    return profile,record,carrier,
                        "carrier_profile:" .. tostring(carrierSource)
                end
            end
        end

        local profile,record = scanProfile(carrier)
        if record then
            return profile,record,carrier,
                "carrier_inventory_scan:" .. tostring(carrierSource)
        end
    end

    local p = getSpecificPlayer
        and safe("player0", function() return getSpecificPlayer(0) end, nil)
        or nil
    if p and p ~= carrier then
        local profile,record = scanProfile(p)
        if record then
            return profile,record,p,"player_inventory_scan"
        end
    end

    if WolfCompanion and type(WolfCompanion.members) == "table" then
        for i=1,#WolfCompanion.members do
            local a = WolfCompanion.members[i]
            if a and a ~= carrier and a ~= p and not isChild(a) then
                local profile,record = scanProfile(a)
                if record then
                    return profile,record,a,
                        "companion_inventory_scan." .. tostring(i)
                end
            end
        end
    end

    return nil,nil,carrier,"profile_not_found"
end


local function genericChildName(value)
    local s = tostring(value or ""):gsub("^%s+",""):gsub("%s+$",""):lower()
    if s == "" then return true end
    if s == "baby" or s == "child" or s == "kid"
        or s == "kiddo" or s == "toddler" or s == "newborn"
        or s == "infant" then
        return true
    end
    return s:match("^baby%s") ~= nil or s:match("^child%s") ~= nil
end

local function actorIdentity(actor)
    local first,last = "",""
    if actor and actor.getDescriptor then
        local d = safe("identity:getDescriptor",
            function() return actor:getDescriptor() end,nil)
        if d then
            if d.getForename then
                first = tostring(safe("identity:getForename",
                    function() return d:getForename() end,"") or "")
            end
            if d.getSurname then
                last = tostring(safe("identity:getSurname",
                    function() return d:getSurname() end,"") or "")
            end
        end
    end
    first = first:gsub("^%s+",""):gsub("%s+$","")
    last = last:gsub("^%s+",""):gsub("%s+$","")
    if genericChildName(first) then first = "" end

    local full = first
    if first ~= "" and last ~= "" then full = first .. " " .. last end
    if full == "" then
        local candidate = actorName(actor)
        if not genericChildName(candidate) then full = tostring(candidate or "") end
    end
    return first, last, full
end

local function syncCanonicalIdentity(actor, record, reason)
    if not actor or type(record) ~= "table" then
        return false, "missing_actor_or_record"
    end

    local first,last,full = actorIdentity(actor)
    if first == "" and genericChildName(full) then
        return false, "live_actor_name_generic"
    end
    if first == "" and full == "" then
        return false, "live_actor_name_missing"
    end

    local portraitName = first ~= "" and first or full
    record.name = portraitName
    record.displayName = portraitName
    record.firstName = portraitName
    record.childName = portraitName
    if last ~= "" then record.surname = last end
    record.identityNamesVersion = "hf67g3m13-live-actor-authoritative"
    record.identitySyncReason = tostring(reason or "relink")

    local m = actorMD(actor)
    if m then
        m.WolfBondChildName = portraitName
        m.WolfBondChildDisplayName = portraitName
        m.WolfBondChildPresentationName = portraitName
        m.WolfBondP35JName = portraitName
    end

    print("[TDDUPChildRetention] identity sync"
        .. " actor=" .. tostring(full ~= "" and full or portraitName)
        .. " portrait=" .. tostring(portraitName)
        .. " replacedGenericProfile=true"
        .. " reason=" .. tostring(reason or "relink"))
    return true, portraitName
end

local function recordAge(record)
    updateRecordAging(record)
    local age = num(
        record and (
            record.debugAgeYears
            or record.ageYears
            or record.age
        ),
        0)
    return math.floor(age)
end

local function canonicalChildId(actor, record)
    if record and record.childId then
        return tostring(record.childId)
    end
    local m = actorMD(actor) or {}
    local id = m.WolfBondChildID
        or m.WolfBondChildId
        or m.childId
    if id then return tostring(id) end
    return nil
end

local function setRuntimeSafety(actor)
    if not actor then return end
    if actor.setNPC then
        safe("setNPC(true)",
            function() actor:setNPC(true) return true end, false)
    elseif actor.setNpc then
        safe("setNpc(true)",
            function() actor:setNpc(true) return true end, false)
    end
    if actor.setSceneCulled then
        safe("setSceneCulled(false)",
            function() actor:setSceneCulled(false) return true end, false)
    end
    if actor.setBlockMovement then
        safe("setBlockMovement(false)",
            function() actor:setBlockMovement(false) return true end, false)
    end
    if actor.setIgnoreMovement then
        safe("setIgnoreMovement(false)",
            function() actor:setIgnoreMovement(false) return true end, false)
    end
    if actor.setNoClip then
        safe("setNoClip(false)",
            function() actor:setNoClip(false) return true end, false)
    end
    if actor.setRunning then
        safe("setRunning(false)",
            function() actor:setRunning(false) return true end, false)
    end
    if actor.setSprinting then
        safe("setSprinting(false)",
            function() actor:setSprinting(false) return true end, false)
    end

    local inputBlock = rawget(_G,"TDDUPChildInputBlock")
    if type(inputBlock) == "function" then
        safe("TDDUPChildInputBlock", function()
            return inputBlock(actor,true)
        end, false)
    end
end

-- Forward declaration: relink() runs before the helper's source definition.
-- Without this local, the earlier call resolves as a global nil.
local ensureWorldAttached

local function relink(actor, record, source)
    if not actor or type(record) ~= "table" then
        return false,"missing_actor_or_record"
    end

    local realId = tostring(record.childId or "")
    if realId == "" then return false,"missing_child_id" end

    local m = actorMD(actor)
    if not m then return false,"actor_moddata_missing" end

    local oldId = tostring(
        m.WolfBondChildID
        or m.WolfBondChildId
        or m.childId
        or ""
    )

    m.WolfBondP35JPartyStyleChild = true
    m.WolfBondFamilyRole = "child"
    m.familyRole = "child"
    m.WolfBondChildActor = true
    m.WolfBondChildLane = true
    m.WolfBondChildIsoPlayerLane = true
    m.WolfBondChildID = realId
    m.WolfBondChildId = realId
    m.childId = realId
    m.WolfBondChildhood = record
    m.WolfBondChildRecord = record
    m.WolfBondNoAdultContent = true
    m.WolfBondChildSafetyCensor = true
    m.WolfBondNoCombat = true
    m.WolfBondNoCompanionRegistration = true
    m.WolfBondNoSpouseRegistration = true
    m.WolfCompanionIgnore = true
    m.TDDUPChildRetentionVersion = R.VERSION
    m.TDDUPChildRetentionSource = tostring(source or "relink")

    record.childActorCreated = true
    record.pendingControllableCharacter = false
    record.profileOnly = false
    record.childActorRetentionVersion = R.VERSION
    record.childActorRetentionSource = tostring(source or "relink")
    record.childActorSaveKey = saveKey(realId)

    -- The live actor is authoritative for an already-named child.  M0-era
    -- profiles may still carry "Baby"/"Child"; repair that before portrait,
    -- family dialogue and retention consumers see the record.
    syncCanonicalIdentity(actor, record, source)

    WolfBondChildhood = WolfBondChildhood or {}
    WolfBondChildhood.ChildActorLane =
        WolfBondChildhood.ChildActorLane or {}
    WolfBondChildhood.ChildActorLane.activeChildren =
        WolfBondChildhood.ChildActorLane.activeChildren or {}
    WolfBondChildhood.activeChildren =
        WolfBondChildhood.activeChildren or {}
    WolfBondChildhood.childActors =
        WolfBondChildhood.childActors or {}

    if oldId ~= "" and oldId ~= realId then
        WolfBondChildhood.ChildActorLane.activeChildren[oldId] = nil
        WolfBondChildhood.activeChildren[oldId] = nil
        WolfBondChildhood.childActors[oldId] = nil
    end

    WolfBondChildhood.ChildActorLane.activeChildren[realId] = {
        actor = actor,
        source = tostring(source or "hf67g3k"),
        noShellFallback = true,
        childIsoPlayerLane = true,
        p35jPartyStyle = true,
        retainedActor = true,
    }
    WolfBondChildhood.activeChildren[realId] = actor
    WolfBondChildhood.childActors[realId] = actor

    local J = p35j()
    if J then
        J.lastActor = actor
        J.lastChildId = realId
    end

    local D = p35d()
    if D then
        D.activeChildActor = actor
        D.activeChildQuery = realId
    end

    local D2 = p35d2()
    if D2 then
        D2.lastActor = actor
        D2.lastChildId = realId
    end

    if WolfBond and WolfBond.HF67GFamilyRecovery then
        WolfBond.HF67GFamilyRecovery.lastActor = actor
    end

    if TDDUPMorph then
        TDDUPMorph._lastActor = actor
    end

    if TDDUPChildHousehold and TDDUPChildHousehold.state then
        TDDUPChildHousehold.state.lastChild = actor
    end

    if TDDUPChildFacialHairGate then
        TDDUPChildFacialHairGate._lastChild = actor
    end

    if WolfBond and WolfBond.FamilyDialogueAugmenter then
        WolfBond.FamilyDialogueAugmenter._lastChild = actor
    end

    R._lastActor = actor

    -- Restore the same world-update attachment used by the original P35D1
    -- child actor lane.  This does NOT use IsoPlayer.setLocalPlayer(), does
    -- NOT touch IsoPlayer.players, and therefore does not reopen the old
    -- mirrored-local-controls/splitscreen lane.
    local attached, attachWhy = ensureWorldAttached(
        actor, source or "relink", nil, nil, nil)
    print("[TDDUPChildRetention] world attach"
        .. " ok=" .. tostring(attached)
        .. " result=" .. tostring(attachWhy)
        .. " actor=" .. actorName(actor)
        .. " reason=" .. tostring(source or "relink"))

    setRuntimeSafety(actor)
    return true,realId
end

local function postRestore(actor, record, source)
    if not actor or type(record) ~= "table" then return end

    local age = math.max(3,math.min(18,recordAge(record)))

    -- The outfit owner survived M0 intact; only its live-actor handoff was lost.
    -- Preserve player-managed clothes when present and otherwise apply defaults once.
    if WolfBondChildhood
        and type(WolfBondChildhood.DressChildPresentationShell) == "function" then
        local ok, why = safe("DressChildPresentationShell", function()
            return WolfBondChildhood.DressChildPresentationShell(actor, record, {
                reason = "hf67g3m12_" .. tostring(source),
                force = false,
                forceDefault = false,
            })
        end, false)
        print("[TDDUPChildRetention] live outfit handoff"
            .. " ok=" .. tostring(ok)
            .. " result=" .. tostring(why)
            .. " actor=" .. actorName(actor))
    end

    if WolfBondChildhood
        and WolfBondChildhood.ChildMorph
        and type(WolfBondChildhood.ChildMorph.Apply) == "function" then
        safe("ChildMorph.Apply", function()
            return WolfBondChildhood.ChildMorph.Apply(
                actor,age,"hf67g3k_" .. tostring(source))
        end, false)
    end

    if TDDUPChildFacialHairGate
        and type(TDDUPChildFacialHairGate.Apply) == "function" then
        safe("FacialHairGate.Apply", function()
            return TDDUPChildFacialHairGate.Apply(
                actor,"hf67g3k_" .. tostring(source))
        end, false)
    end

    if TDDUPChildHousehold then
        if type(TDDUPChildHousehold.ApplyCarryCapacity) == "function" then
            safe("ApplyCarryCapacity", function()
                return TDDUPChildHousehold.ApplyCarryCapacity(actor)
            end, false)
        end
        if type(TDDUPChildHousehold.SyncNeeds) == "function" then
            safe("SyncNeeds", function()
                return TDDUPChildHousehold.SyncNeeds(
                    actor,"hf67g3k_" .. tostring(source))
            end, false)
        end
    end

    -- M5.2 remains the sole locomotion owner.  Restore the saved child command
    -- after relinking; absence of an explicit "stay" marker means normal spouse follow.
    local m = actorMD(actor)
    local shouldFollow = not (m and tostring(m.TDDUPHF67G3FollowMode or "") == "stay")
    local owner = WolfBond and WolfBond.HF67G3Child or nil
    if owner and type(owner.SetFollow) == "function" then
        local ok, why = safe("HF67G3.SetFollow restore", function()
            return owner.SetFollow(actor, shouldFollow)
        end, false)
        print("[TDDUPChildRetention] follow handoff"
            .. " mode=" .. (shouldFollow and "spouse" or "stay")
            .. " ok=" .. tostring(ok)
            .. " result=" .. tostring(why)
            .. " actor=" .. actorName(actor))
    end
end

function R.CaptureLive(actor, reason)
    actor = actor or select(1,knownLiveChild())
    if not actor or not isChild(actor) then
        return false,"live_child_missing"
    end

    local record = recordOfActor(actor)
    local profile = nil
    local carrier = nil

    if type(record) ~= "table" or not record.childId then
        profile,record,carrier = persistentProfile()
    end

    if type(record) ~= "table" then
        return false,"persistent_record_missing"
    end

    local childId = canonicalChildId(actor,record)
    if not childId or childId == "" then
        return false,"canonical_child_id_missing"
    end

    -- Relink before saving so the actor file contains the canonical childId
    -- rather than the old temporary P35J creation id.
    relink(actor,record,"capture:" .. tostring(reason or "manual"))

    local path = savePath(childId)
    if not path then return false,"save_path_missing" end

    local saved = safe("actor:save", function()
        actor:save(path)
        return true
    end, false)

    if saved ~= true then
        return false,"actor_save_failed"
    end

    local data = getStore()
    if not data then return false,"retention_moddata_missing" end

    data.child = data.child or {}
    local c = data.child
    c.schema = R.SCHEMA
    c.version = R.VERSION
    c.childId = childId
    c.saveKey = saveKey(childId)
    c.actorSaved = true
    local _,_,liveFullName = actorIdentity(actor)
    c.name = tostring(
        (not genericChildName(record.displayName) and record.displayName)
        or (not genericChildName(record.name) and record.name)
        or liveFullName
        or actorName(actor)
        or "Child"
    )
    c.gender = tostring(record.gender or "")
    c.ageYears = recordAge(record)
    c.x = actor.getX
        and num(safe("getX",function() return actor:getX() end,0),0)
        or 0
    c.y = actor.getY
        and num(safe("getY",function() return actor:getY() end,0),0)
        or 0
    c.z = actor.getZ
        and num(safe("getZ",function() return actor:getZ() end,0),0)
        or 0
    c.lastSaveReason = tostring(reason or "manual")
    c.lastSaveWorldAgeHours =
        getGameTime and getGameTime().getWorldAgeHours
        and num(safe("worldAgeHours",
            function() return getGameTime():getWorldAgeHours() end,0),0)
        or 0

    record.childActorSaveKey = c.saveKey
    record.childActorRetentionVersion = R.VERSION
    record.childActorRetentionSaved = true
    record.childActorRetentionLastSaveReason = c.lastSaveReason

    transmit()

    R._lastActor = actor
    R._lastResult = "saved:" .. tostring(reason or "manual")

    print("[TDDUPChildRetention] saved child"
        .. " childId=" .. tostring(childId)
        .. " name=" .. tostring(c.name)
        .. " age=" .. tostring(c.ageYears)
        .. " key=" .. tostring(c.saveKey)
        .. " reason=" .. tostring(c.lastSaveReason))

    return true,childId
end

local function splitName(name)
    local text = tostring(name or "Child")
    local first,last = text:match("^%s*(%S+)%s+(.+)%s*$")
    if not first then return text,"" end
    return first,last
end

local function makeDescriptor(record)
    if not SurvivorDesc or not SurvivorDesc.new then return nil end
    local desc = safe("SurvivorDesc.new",
        function() return SurvivorDesc.new() end, nil)
    if not desc then return nil end

    local first,last = splitName(
        record.displayName or record.name or "Child")

    if desc.setForename then
        safe("desc:setForename",
            function() desc:setForename(first) return true end, false)
    end
    if desc.setSurname then
        safe("desc:setSurname",
            function() desc:setSurname(last) return true end, false)
    end

    local gender = tostring(record.gender or ""):lower()
    if desc.setFemale then
        safe("desc:setFemale", function()
            desc:setFemale(gender == "girl"
                or gender == "female"
                or gender == "f")
            return true
        end, false)
    end

    local lock = record.childAppearanceLock or {}
    local inherited = record.inherited or {}
    local hair = tostring(
        lock.hairModel
        or inherited.startingHair
        or "Short")

    local hv = desc.getHumanVisual
        and safe("desc:getHumanVisual",
            function() return desc:getHumanVisual() end,nil)
        or nil
    if hv then
        if hv.setHairModel then
            safe("descHV:setHairModel", function()
                hv:setHairModel(hair)
                return true
            end, false)
        end
        if hv.setBeardModel then
            safe("descHV:setBeardModel", function()
                hv:setBeardModel("")
                return true
            end, false)
        end
        if hv.setBodyHairIndex then
            safe("descHV:setBodyHairIndex", function()
                hv:setBodyHairIndex(0)
                return true
            end, false)
        end
    end

    return desc
end

local function spawnPosition(stored)
    local p = getSpecificPlayer
        and safe("getSpecificPlayer0",
            function() return getSpecificPlayer(0) end,nil)
        or (getPlayer and safe("getPlayer",getPlayer,nil) or nil)

    if stored
        and num(stored.x,nil)
        and num(stored.y,nil)
        and num(stored.z,nil) then
        return math.floor(num(stored.x,0)),
            math.floor(num(stored.y,0)),
            math.floor(num(stored.z,0))
    end

    if p then
        return math.floor((p:getX() or 0)+1),
            math.floor(p:getY() or 0),
            math.floor(p:getZ() or 0)
    end

    return nil,nil,nil
end

local function createShell(desc,x,y,z)
    if not IsoPlayer or not IsoPlayer.new then return nil end
    local cell = getWorld and getWorld()
        and getWorld():getCell()
        or (getCell and getCell() or nil)
    if not cell then return nil end

    return safe("IsoPlayer.new", function()
        return IsoPlayer.new(cell,desc,x,y,z)
    end,nil)
end


-- HF67G3M18:
-- P35D1's proven child-lane creator does two things after IsoPlayer.new that
-- the retention restore path lost during consolidation: it assigns the
-- grid-square and calls addToWorld().  A restored actor can still render via
-- the unregistered-IsoPlayer render port without being present in the cell's
-- moving-object update list; in that state native pathing accepts requests but
-- never advances them.  Re-establish the world-update lane without registering
-- the child as a local/splitscreen player.
local function squareContainsActor(square, actor)
    if not square or not actor or not square.getMovingObjects then
        return false, "moving_objects_unavailable"
    end
    local list = safe("square:getMovingObjects",
        function() return square:getMovingObjects() end, nil)
    if not list then return false, "moving_objects_missing" end

    local size = safe("movingObjects:size",
        function() return list:size() end, nil)
    size = tonumber(size)
    if not size then return false, "moving_objects_size_unavailable" end

    for i=0,size-1 do
        local entry = safe("movingObjects:get",
            function() return list:get(i) end, nil)
        if entry == actor then return true, "present" end
    end
    return false, "not_present"
end

ensureWorldAttached = function(actor, reason, fallbackX, fallbackY, fallbackZ)
    if not actor then return false, "actor_missing" end

    local cell = getWorld and getWorld()
        and getWorld():getCell()
        or (getCell and getCell() or nil)
    if not cell or not cell.getGridSquare then
        return false, "cell_missing"
    end

    local ax = actor.getX and num(safe("actor:getX",
        function() return actor:getX() end, fallbackX), fallbackX) or fallbackX
    local ay = actor.getY and num(safe("actor:getY",
        function() return actor:getY() end, fallbackY), fallbackY) or fallbackY
    local az = actor.getZ and num(safe("actor:getZ",
        function() return actor:getZ() end, fallbackZ), fallbackZ) or fallbackZ

    if ax == nil or ay == nil or az == nil then
        return false, "actor_position_missing"
    end

    local gx,gy,gz = math.floor(ax),math.floor(ay),math.floor(az)
    local square = safe("cell:getGridSquare",
        function() return cell:getGridSquare(gx,gy,gz) end, nil)
    if not square then
        return false, "grid_square_missing:" .. tostring(gx) .. ","
            .. tostring(gy) .. "," .. tostring(gz)
    end

    local present = squareContainsActor(square, actor)
    if present == true then
        return true, "already_world_attached"
    end

    -- Match the retained P35D1 lane creator exactly: setSquare then addToWorld.
    if actor.setSquare then
        safe("actor:setSquare", function()
            actor:setSquare(square)
            return true
        end, false)
    elseif actor.setCurrentSquare then
        safe("actor:setCurrentSquare", function()
            actor:setCurrentSquare(square)
            return true
        end, false)
    end

    if not actor.addToWorld then
        return false, "addToWorld_unavailable"
    end

    local added = safe("actor:addToWorld", function()
        actor:addToWorld()
        return true
    end, false)
    if added ~= true then
        return false, "addToWorld_failed"
    end

    local nowPresent, membership = squareContainsActor(square, actor)
    if nowPresent ~= true then
        -- addToWorld returning cleanly is still meaningful even if this build
        -- does not expose the moving-object list through Kahlua.
        if membership == "moving_objects_unavailable"
            or membership == "moving_objects_missing"
            or membership == "moving_objects_size_unavailable" then
            return true, "addToWorld_ok_membership_unobservable"
        end
        return false, "addToWorld_not_in_square_list:" .. tostring(membership)
    end

    return true, "world_attached"
end

local function cleanupFailedShell(actor)
    if not actor then return end
    if actor.removeFromWorld then
        safe("removeFromWorld",
            function() actor:removeFromWorld() return true end,false)
    end
    if actor.removeFromSquare then
        safe("removeFromSquare",
            function() actor:removeFromSquare() return true end,false)
    end
end

local function restoreFromActorSave(record, stored)
    if type(record) ~= "table"
        or not stored
        or stored.actorSaved ~= true then
        return nil,"canonical_actor_save_not_recorded"
    end

    local childId = tostring(record.childId or stored.childId or "")
    if childId == "" then return nil,"child_id_missing" end

    local desc = makeDescriptor(record)
    if not desc then return nil,"descriptor_failed" end

    local x,y,z = spawnPosition(stored)
    if not x then return nil,"spawn_position_missing" end

    local actor = createShell(desc,x,y,z)
    if not actor then return nil,"restore_shell_failed" end

    local path = savePath(childId)
    local loaded = safe("actor:load", function()
        actor:load(path)
        return true
    end,false)

    if loaded ~= true then
        cleanupFailedShell(actor)
        return nil,"actor_load_failed"
    end

    local ok,why = relink(actor,record,"actor_save_restore")
    if ok ~= true then
        cleanupFailedShell(actor)
        return nil,"relink_failed:" .. tostring(why)
    end

    postRestore(actor,record,"actor_save_restore")
    return actor,"actor_save_restore"
end

local function reconstructFromProfile(record)
    if type(record) ~= "table" then
        return nil,"record_missing"
    end

    local age = recordAge(record)
    if age < 3 and record.childActorCreated ~= true then
        return nil,"child_not_actor_age"
    end

    local desc = makeDescriptor(record)
    if not desc then return nil,"descriptor_failed" end

    local x,y,z = spawnPosition(nil)
    if not x then return nil,"spawn_position_missing" end

    local actor = createShell(desc,x,y,z)
    if not actor then return nil,"reconstruction_shell_failed" end

    local J = p35j()
    local hair = tostring(
        (record.childAppearanceLock
            and record.childAppearanceLock.hairModel)
        or (record.inherited
            and record.inherited.startingHair)
        or "Short")

    if J and type(J.ApplyChildLocksToActor) == "function" then
        J.pendingName = tostring(
            record.displayName or record.name or "Child")
        J.pendingHair = hair
        J.pendingGender = tostring(record.gender or "baby")

        local result = safe("ApplyChildLocksToActor", function()
            return J.ApplyChildLocksToActor(
                actor,J.pendingName,J.pendingHair)
        end,nil)

        if not result or result.ok ~= true then
            cleanupFailedShell(actor)
            return nil,"child_lock_failed"
        end
    end

    local ok,why = relink(actor,record,
        "profile_reconstruction_fallback")
    if ok ~= true then
        cleanupFailedShell(actor)
        return nil,"relink_failed:" .. tostring(why)
    end

    -- Default outfit only if a usable outfit owner exists. Player-managed
    -- clothing cannot be recovered if the pre-G3K actor file was already lost.
    if WolfBondChildhood
        and type(WolfBondChildhood.DressChildPresentationShell)
            == "function" then
        safe("DressChildPresentationShell", function()
            return WolfBondChildhood.DressChildPresentationShell(
                actor,record,{
                    reason="hf67g3k_profile_reconstruction",
                    force=false,
                })
        end,false)
    end

    postRestore(actor,record,"profile_reconstruction_fallback")
    return actor,"profile_reconstruction_fallback"
end

function R.RestoreNow(reason)
    local live,liveSource = knownLiveChild()
    if live then
        local record,recordSource = recoverRecordFromActor(live)
        if type(record) ~= "table" then
            local _,persistent = persistentProfile()
            record = persistent
            recordSource = record and "persistent_profile" or recordSource
        end
        if type(record) == "table" then
            relink(live,record,"adopt_live_on_start")
            postRestore(live,record,"adopt_live_on_start")
            R.CaptureLive(live,"adopt_live_on_start")
        end
        R._restoreDone = true
        R._lastResult = "adopted_existing:" .. tostring(liveSource)
        print("[TDDUPChildRetention] existing live child adopted"
            .. " source=" .. tostring(liveSource)
            .. " recordSource=" .. tostring(recordSource)
            .. " actor=" .. actorName(live))
        return true,live,R._lastResult
    end

    local profile,record,carrier,profileSource =
        persistentProfile()

    if type(record) ~= "table" then
        R._lastResult = "profile_not_found"
        return false,nil,"profile_not_found"
    end

    local age = recordAge(record)
    if age < 3 and record.childActorCreated ~= true then
        R._lastResult = "profile_is_pre_child_actor_age"
        return false,nil,R._lastResult
    end

    local data = getStore()
    local stored = data and data.child or nil
    local childId = tostring(record.childId or "")
    local storedId = stored and tostring(stored.childId or "") or ""

    local actor,source = nil,nil
    if stored and stored.actorSaved == true
        and storedId ~= ""
        and storedId == childId then
        actor,source = restoreFromActorSave(record,stored)
    end

    if not actor then
        actor,source = reconstructFromProfile(record)
    end

    if not actor then
        R._lastResult = tostring(source or "restore_failed")
        print("[TDDUPChildRetention] restore failed"
            .. " result=" .. tostring(R._lastResult)
            .. " profileSource=" .. tostring(profileSource))
        return false,nil,R._lastResult
    end

    R._restoreDone = true
    R._lastActor = actor
    R._lastResult = tostring(source)

    -- Establish/refresh canonical save immediately. This is the migration
    -- boundary that makes subsequent mod updates/reloads exact.
    R.CaptureLive(actor,"post_restore_" .. tostring(source))

    print("[TDDUPChildRetention] restored child"
        .. " source=" .. tostring(source)
        .. " childId=" .. tostring(childId)
        .. " name=" .. actorName(actor)
        .. " age=" .. tostring(age)
        .. " profileSource=" .. tostring(profileSource)
        .. " noCompanionRegistration=true")

    return true,actor,source
end

function R.OnSave()
    local actor = select(1,knownLiveChild())
    if actor then
        local ok,why = R.CaptureLive(actor,"Events.OnSave")
        print("[TDDUPChildRetention] OnSave capture ok="
            .. tostring(ok) .. " result=" .. tostring(why))
    end
end

function R.OnTick()
    R._ticks = R._ticks + 1

    if R._restoreDone ~= true then
        if R._ticks >= 30 and (R._ticks % 30) == 0 then
            local ok,actor,why = R.RestoreNow("startup_retry")
            if ok == true then
                R._restoreDone = true
            elseif R._ticks >= 1800 then
                R._restoreDone = true
                print("[TDDUPChildRetention] startup restore window closed"
                    .. " result=" .. tostring(why)
                    .. " child may not exist yet")
            end
        end
    end

    -- Newly created children are captured once their real persistent record
    -- has replaced the temporary P35J ID. This avoids waiting for a manual
    -- save before canonical persistence exists.
    if (R._ticks % 120) == 0 then
        local actor = select(1,knownLiveChild())
        if actor then
            local record = recordOfActor(actor)
            local childId = canonicalChildId(actor,record)
            local data = getStore()
            local storedId = data and data.child
                and tostring(data.child.childId or "")
                or ""
            if type(record) == "table"
                and childId
                and childId ~= ""
                and tostring(record.childId or "") == childId
                and storedId ~= childId then
                R.CaptureLive(actor,"canonical_id_discovered")
            end
        end
    end
end

function TDDUP_ChildRetention_Status()
    local live,liveSource = knownLiveChild()
    local profile,record,carrier,profileSource = persistentProfile()
    local data = getStore()
    local c = data and data.child or {}

    print("[TDDUPChildRetention] STATUS"
        .. " version=" .. R.VERSION
        .. " live=" .. tostring(live ~= nil)
        .. " liveSource=" .. tostring(liveSource)
        .. " liveName=" .. tostring(live and actorName(live) or "nil")
        .. " profile=" .. tostring(record ~= nil)
        .. " profileSource=" .. tostring(profileSource)
        .. " childId=" .. tostring(
            record and record.childId or c.childId or "nil")
        .. " age=" .. tostring(record and recordAge(record) or "nil")
        .. " actorSaved=" .. tostring(c.actorSaved == true)
        .. " saveKey=" .. tostring(c.saveKey)
        .. " lastSaveReason=" .. tostring(c.lastSaveReason)
        .. " restoreDone=" .. tostring(R._restoreDone)
        .. " lastResult=" .. tostring(R._lastResult)
        .. " spouseRegistry=false")

    return {
        live=live,
        liveSource=liveSource,
        record=record,
        profile=profile,
        carrier=carrier,
        stored=c,
        lastResult=R._lastResult,
    }
end

function TDDUP_ChildRetention_SaveNow()
    return R.CaptureLive(nil,"console")
end

function TDDUP_ChildRetention_RestoreNow()
    R._restoreDone = false
    return R.RestoreNow("console")
end

if Events and Events.OnSave then
    Events.OnSave.Add(R.OnSave)
end

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function()
        R._ticks = 0
        R._restoreDone = false
        R._lastActor = nil
        R._lastResult = "startup_waiting"
        print("[TDDUPChildRetention] startup restore armed")
    end)
end

if Events and Events.OnTick then
    Events.OnTick.Add(R.OnTick)
end

print("[TDDUPChildRetention] loaded " .. R.VERSION
    .. " actorSave=true"
    .. " actorLoad=true"
    .. " profileFallback=true"
    .. " canonicalChildId=true"
    .. " spouseRegistry=false"
    .. " combatRegistration=false"
    .. " teleport=false"
    .. " liveLaneRediscovery=true"
    .. " outfitHandoff=true"
    .. " followHandoff=M5")

return R
