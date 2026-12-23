require "WolfBond/WolfBond_DialogueExtension"
-- TDDUP HF24 WolfBond integrated family/parenthood late runtime
-- HF24 mechanical consolidation: original auto-load chunks are wrapped independently
-- so top-level locals/returns remain isolated while execution order is preserved.
-- Do not split this file back into Z/ZZZ hotfix filenames.

-- HF67G3M0 production consolidation.
-- Steam baseline + proven parenthood additions.
--
-- Retired from this absorbed runtime:
--   * P14-P19 child presentation/control/proximity experiments
--   * P20-P27 old child dialogue/needs/care-ledger experiments
--   * P29B/P29C/P29D generic child-lane hotfix chain
--
-- Their production replacements now live in the explicit HF67G3 modules:
--   IntegratedGrowthMorph M2.7
--   IntegratedChildLocomotion M5.2
--   ChildHouseholdNeeds / FamilyAwareChatter / UnifiedChildContextMenu
--   ChildIdentityNames / ChildRetention
--
-- Lifecycle/birth/newborn-profile ownership, spouse pet names, pregnancy
-- support, family emotion/threat/aftermath, animation architecture, context
-- policy and spouse radial integration remain intact.

-- ===== BEGIN ABSORBED SOURCE 001: ZZZZ_00_WolfBond_FamilyLifecycleRegistry.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond Family Lifecycle Registry
        -- WolfForge p7: persistent glue for Family State Hub lifecycle actuators.
        --
        -- This module is not a second "brain." It stores one audit trail and one
        -- lifecycle record per parent actor so Hub-read actuator modules can make
        -- one-time handoffs without duplicating births, babies, or morph resets.
        --
        -- Safety:
        --   * no movement ownership
        --   * no animation ownership
        --   * no child actor spawn
        --   * no direct adult/child relationship unlocks
        --   * stores state only on actor/item modData
        
        WolfBond = WolfBond or {}
        WolfBond.FamilyLifecycleRegistry = WolfBond.FamilyLifecycleRegistry or {}
        
        local R = WolfBond.FamilyLifecycleRegistry
        R.version = "v1_10d18p7d-pregnancy-loop-control-tools"
        
        WolfBond.Config = WolfBond.Config or {}
        WolfBond.Config.familyLifecycleActuatorsEnabled = WolfBond.Config.familyLifecycleActuatorsEnabled ~= false
        WolfBond.Config.familyLifecycleTickInterval = WolfBond.Config.familyLifecycleTickInterval or 300
        WolfBond.Config.familyLifecycleDebug = WolfBond.Config.familyLifecycleDebug == true
        WolfBond.Config.familyLifecycleContext = WolfBond.Config.familyLifecycleContext ~= false
        WolfBond.Config.familyLifecycleStrictBirthLock = WolfBond.Config.familyLifecycleStrictBirthLock ~= false
        WolfBond.Config.familyLifecycleRetainDebugSmokeButton = false
        WolfBond.Config.familyLifecycleMorphSyncEnabled = WolfBond.Config.familyLifecycleMorphSyncEnabled ~= false
        WolfBond.Config.familyLifecycleBirthActuatorEnabled = WolfBond.Config.familyLifecycleBirthActuatorEnabled ~= false
        WolfBond.Config.familyLifecyclePrivateBirthGuardEnabled = WolfBond.Config.familyLifecyclePrivateBirthGuardEnabled ~= false
        WolfBond.Config.familyLifecycleAutoBirthFromHub = false -- HF56: explicit labor completion owns birth
        WolfBond.Config.familyLifecycleAutoCreateNewborn = WolfBond.Config.familyLifecycleAutoCreateNewborn ~= false
        WolfBond.Config.familyLifecycleChildActorEnabled = false
        WolfBond.Config.familyLifecycleRequirePregnancyCarrier = WolfBond.Config.familyLifecycleRequirePregnancyCarrier ~= false
        -- HF67A invariant: pregnancy carriers are female-only; legacy male-pregnancy debug override is retired.
        WolfBond.Config.familyLifecycleAllowMalePregnancyDebug = false
        
        local function log(msg)
            if WolfBond.Config and WolfBond.Config.familyLifecycleDebug == true then
                print("[WolfBondFamilyLifecycleRegistry] " .. tostring(msg))
            end
        end
        
        function R.Safe(label, fn, fallback)
            local ok, a, b, c = pcall(fn)
            if ok then
                if a == nil then return fallback end
                return a, b, c
            end
            if WolfBond.Config and WolfBond.Config.familyLifecycleDebug == true then
                print("[WolfBondFamilyLifecycleRegistry] safe failed " .. tostring(label) .. " err=" .. tostring(a))
            end
            return fallback
        end
        
        function R.Number(value, fallback)
            if type(value) == "number" then return value end
            if type(value) == "string" then
                local n = tonumber(value)
                if n ~= nil then return n end
                local first = value:match("[-+]?%d+%.?%d*")
                if first then
                    local parsed = tonumber(first)
                    if parsed ~= nil then return parsed end
                end
                return fallback
            end
            local ok, text = pcall(function() return tostring(value) end)
            if ok and type(text) == "string" then
                local first = text:match("[-+]?%d+%.?%d*")
                if first then
                    local parsed = tonumber(first)
                    if parsed ~= nil then return parsed end
                end
            end
            return fallback
        end
        
        function R.NowHours()
            if getGameTime then
                local gt = getGameTime()
                if gt and gt.getWorldAgeHours then
                    return R.Safe("worldAgeHours", function() return gt:getWorldAgeHours() end, 0) or 0
                end
            end
            if getGametimeTimestamp then
                return (R.Safe("getGametimeTimestamp", function() return getGametimeTimestamp() end, 0) or 0) / 3600.0
            end
            return 0
        end
        
        function R.ModData(actor)
            if not actor then return nil end
            if WolfBond and WolfBond.getModData then
                return WolfBond.getModData(actor)
            end
            if actor.getModData then
                return R.Safe("actor:getModData", function() return actor:getModData() end, nil)
            end
            return nil
        end
        
        function R.ItemModData(item)
            if item and item.getModData then
                return R.Safe("item:getModData", function() return item:getModData() end, nil)
            end
            return nil
        end
        
        function R.ActorName(actor)
            if WolfBond and WolfBond.getDisplayName then return WolfBond.getDisplayName(actor) end
            if actor and actor.getFullName then
                local name = R.Safe("getFullName", function() return actor:getFullName() end, nil)
                if name and tostring(name) ~= "" then return tostring(name) end
            end
            if actor and actor.getUsername then
                local name = R.Safe("getUsername", function() return actor:getUsername() end, nil)
                if name and tostring(name) ~= "" then return tostring(name) end
            end
            return tostring(actor or "Unknown")
        end
        
        function R.ActorDescriptor(actor)
            if not actor then return nil end
            if actor.getDescriptor then
                return R.Safe("actor:getDescriptor", function() return actor:getDescriptor() end, nil)
            end
            return nil
        end
        
        function R.ActorIsFemale(actor)
            if not actor then return nil end
        
            if actor.isFemale then
                local v = R.Safe("actor:isFemale", function() return actor:isFemale() end, nil)
                if v ~= nil then return v == true end
            end
        
            local desc = R.ActorDescriptor(actor)
            if desc and desc.isFemale then
                local v = R.Safe("desc:isFemale", function() return desc:isFemale() end, nil)
                if v ~= nil then return v == true end
            end
        
            local d = R.ModData(actor) or {}
            local fields = {
                d.sex,
                d.gender,
                d.Gender,
                d.WolfBondSex,
                d.WolfBondGender,
                d.WolfBondBodySex,
                d.WolfBondBiologicalSex,
                d.wolfBondSex,
                d.wolfBondGender,
            }
        
            for _, raw in ipairs(fields) do
                if raw ~= nil then
                    local s = string.lower(tostring(raw))
                    if s == "female" or s == "f" or s == "woman" or s == "wife" then return true end
                    if s == "male" or s == "m" or s == "man" or s == "husband" then return false end
                end
            end
        
            return nil
        end
        
        function R.ActorCanCarryPregnancy(actor)
            if not actor then return false, "no actor" end
            local female = R.ActorIsFemale(actor)
            if female == true then return true, "female" end
            if female == false then return false, "actor is not female/pregnancy-carrier eligible" end
            return false, "could not confirm female pregnancy-carrier eligibility"
        end

        function R.ClearInvalidPregnancyState(actor, source)
            local d = R.ModData(actor)
            if not d then return false end
        
            local reason = tostring(source or "invalid_pregnancy_actor")
            local life = d.WolfBondFamilyLifecycle
            if life then
                life.laborPending = false
                life.lastPregnancyStage = "none"
                life.lastPregnancyProgress = 0
                life.lastPregnancyMonth = nil
                life.pregnancySource = reason
                if life.babyCreated == true then
                    life.currentPhase = "newborn"
                else
                    life.currentPhase = "none"
                    life.birthCompleted = false
                    life.birthLock = false
                end
                life.invalidPregnancyCleared = true
                life.invalidPregnancyClearSource = reason
            end
        
            local core = d.WolfBondPregnancyState
            if core then
                core.active = false
                core.inLabor = false
                core.postpartum = false
                core.progress = 0
                core.trimester = nil
                core.source = reason
            end
        
            local private = d.WolfBondPrivatePregnancy
            if private then
                private.pregnant = false
                private.stage = "none"
                private.birthPending = false
                private.birthNeedsBabyCareHandoff = false
                private.source = reason
            end
        
            local feature = d.WolfBondPregnancyFeatureBridge
            if feature then
                feature.pregnant = false
                feature.progress01 = 0
                feature.month = nil
                feature.stage = "none"
                feature.laborPending = false
                feature.babyCareHandoffReady = false
                feature.postpartum = false
                feature.birthCompleted = false
                feature.source = reason
            end
        
            R.AppendEvent(actor, "invalid_pregnancy_actor_cleared", reason)
            return true
        end
        
        function R.ActorKey(actor)
            if WolfBond and WolfBond.getCharacterKey then return tostring(WolfBond.getCharacterKey(actor)) end
            local d = R.ModData(actor) or {}
            if d.wolfCompanionId then return tostring(d.wolfCompanionId) end
            if d.WolfCompanionId then return tostring(d.WolfCompanionId) end
            if d.WolfBondCharacterKey then return tostring(d.WolfBondCharacterKey) end
            return "name:" .. tostring(R.ActorName(actor))
        end
        
        function R.MakeId(prefix, actor)
            local h = math.floor((R.NowHours() or 0) * 100)
            local r = 0
            if ZombRand then r = ZombRand(999999) else r = math.random(0, 999999) end
            return tostring(prefix or "life") .. ":" .. tostring(R.ActorKey(actor)) .. ":" .. tostring(h) .. ":" .. tostring(r)
        end
        
        function R.GetActivePairActors()
            local pair, spouseA, spouseB = nil, nil, nil
            if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord then
                pair = R.Safe("BondIdentity.getActivePairRecord", function() return WolfBond.BondIdentity.getActivePairRecord() end, nil)
                if pair and WolfBond.BondIdentity.findCharacterByKey then
                    spouseA = R.Safe("BondIdentity.findSpouseA", function() return WolfBond.BondIdentity.findCharacterByKey(pair.spouseAKey) end, nil)
                    spouseB = R.Safe("BondIdentity.findSpouseB", function() return WolfBond.BondIdentity.findCharacterByKey(pair.spouseBKey) end, nil)
                end
            end
        
            if not spouseA and getPlayer then
                spouseA = R.Safe("getPlayer", function() return getPlayer() end, nil)
            end
        
            if not spouseB and WolfCompanion and WolfCompanion.getInactiveMember then
                spouseB = R.Safe("WolfCompanion.getInactiveMember", function() return WolfCompanion.getInactiveMember() end, nil)
            end
        
            return pair, spouseA, spouseB
        end
        
        function R.GetFamilyActors()
            local pair, spouseA, spouseB = R.GetActivePairActors()
            local out = {}
            if spouseA then table.insert(out, { actor = spouseA, role = "spouseA", partner = spouseB, pair = pair }) end
            if spouseB and spouseB ~= spouseA then table.insert(out, { actor = spouseB, role = "spouseB", partner = spouseA, pair = pair }) end
            return out, pair
        end
        
        function R.GetPartnerFor(actor)
            local actors = R.GetFamilyActors()
            local key = R.ActorKey(actor)
            for _, rec in ipairs(actors) do
                if rec.actor == actor or R.ActorKey(rec.actor) == key then
                    return rec.partner
                end
            end
            return nil
        end
        
        function R.GetActorHubSnapshot(actor)
            if not actor then return nil end
            local snap = nil
            if WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.GetActorSnapshot then
                snap = R.Safe("FamilyStateHub.GetActorSnapshot", function() return WolfBond.FamilyStateHub.GetActorSnapshot(actor) end, nil)
            end
            if snap and snap.self then return snap.self, snap end
        
            local d = R.ModData(actor) or {}
            snap = d.WolfBondFamilySnapshot
            if snap and snap.self then return snap.self, snap end
        
            local signals = d.WolfBondFamilySignals
            if signals then
                return {
                    key = signals.selfKey or R.ActorKey(actor),
                    name = signals.selfName or R.ActorName(actor),
                    pregnancy = {
                        active = signals.pregnant == true,
                        month = signals.pregnancyMonth,
                        stage = signals.pregnancyStage,
                        postpartum = signals.postpartum == true,
                    },
                    baby = {
                        hasBaby = signals.hasBaby == true,
                        count = R.Number(signals.babyCount, 0) or 0,
                    },
                    child = {
                        count = R.Number(signals.childCount, 0) or 0,
                    },
                }, nil
            end
            return nil, nil
        end
        
        function R.Ensure(actor)
            local d = R.ModData(actor)
            if not d then return nil end
            d.WolfBondFamilyLifecycle = d.WolfBondFamilyLifecycle or {}
            local life = d.WolfBondFamilyLifecycle
            life.version = R.version
            life.parentKey = life.parentKey or R.ActorKey(actor)
            life.parentName = life.parentName or R.ActorName(actor)
            life.currentPhase = life.currentPhase or "none"
            life.birthCompleted = life.birthCompleted == true
            life.babyCreated = life.babyCreated == true
            life.childProfileCreated = life.childProfileCreated == true
            life.childActorCreated = life.childActorCreated == true
            life.adultHandoffCompleted = life.adultHandoffCompleted == true
            life.lastUpdatedWorldAgeHours = R.NowHours()
            life.events = life.events or {}
            return life
        end
        
        function R.AppendEvent(actor, eventKey, details)
            local life = R.Ensure(actor)
            if not life then return false end
            life.events = life.events or {}
            local e = {
                hour = R.NowHours(),
                event = tostring(eventKey or "event"),
                details = tostring(details or ""),
            }
            table.insert(life.events, e)
            while #life.events > 40 do table.remove(life.events, 1) end
            life.lastEvent = e.event
            life.lastEventDetails = e.details
            life.lastEventHour = e.hour
            log(tostring(R.ActorName(actor)) .. " " .. tostring(e.event) .. " " .. tostring(e.details))
            return true
        end
        
        function R.SyncPregnancyFromHub(actor, block)
            block = block or R.GetActorHubSnapshot(actor)
            local preg = block and block.pregnancy or nil
            if not preg then return nil end
        
            local active = preg.active == true
            local labor = preg.laborPending == true or tostring(preg.stage or "") == "labor"
            local postpartum = preg.postpartum == true
            local birthCompleted = preg.birthCompleted == true
            local month = R.Number(preg.month, nil)
            local progress = R.Number(preg.progress01, nil)
        
            if active or labor or postpartum or birthCompleted then
                local eligible, why = R.ActorCanCarryPregnancy(actor)
                if eligible ~= true then
                    R.ClearInvalidPregnancyState(actor, tostring(preg.source or "hub") .. ":" .. tostring(why))
                    return R.Ensure(actor)
                end
        
                local life = R.Ensure(actor)
                if not life then return nil end
                if not life.pregnancyId then
                    life.pregnancyId = R.MakeId("preg", actor)
                    R.AppendEvent(actor, "pregnancy_detected", tostring(preg.source or "hub"))
                end
                if life.birthCompleted == true and life.babyCreated == true and WolfBond.Config.familyLifecycleStrictBirthLock == true then
                    life.currentPhase = "newborn"
                    life.laborPending = false
                    life.lastPregnancyStage = "newborn"
                    life.lastPregnancyProgress = 1.0
                else
                    life.currentPhase = labor and "labor" or postpartum and "postpartum" or birthCompleted and "postpartum" or "pregnant"
                    life.laborPending = labor == true
                    life.lastPregnancyStage = preg.stage or life.lastPregnancyStage
                    life.lastPregnancyProgress = progress or life.lastPregnancyProgress
                end
                life.pregnancySource = preg.source or life.pregnancySource
                life.lastPregnancyMonth = month or life.lastPregnancyMonth
                if birthCompleted then life.birthCompleted = true end
                life.lastPregnancySyncHour = R.NowHours()
                return life
            end
        
            return R.Ensure(actor)
        end
        
        function R.GetFullType(item)
            if not item then return "" end
            if item.getFullType then
                local ft = R.Safe("item:getFullType", function() return item:getFullType() end, nil)
                if ft then return tostring(ft) end
            end
            return tostring(item)
        end
        
        
        function R.IsLifecycleBabyItem(item)
            if not item then return false end
        
            local md = R.ItemModData(item) or {}
            local fullType = R.GetFullType(item)
        
            -- p7b: BabyCare identity is authoritative.  p7a accidentally rejected
            -- newborn items after WolfBondChildhood stamped them role=child/pendingActor,
            -- which made the registry think "birth completed, but zero babies" and the
            -- 300-frame birth actuator retried until a litter was created.
            if md.WolfBondBabyCare and md.WolfBondBabyCare.isBaby == true then return true end
            if md.WolfBondBaby == true then return true end
        
            if WolfBondBabyCare and WolfBondBabyCare.IsBabyItem then
                local ok = R.Safe("BabyCare.IsBabyItem", function() return WolfBondBabyCare.IsBabyItem(item) end, false)
                if ok == true then return true end
            end
        
            if fullType == "WolfBond.BabyWrapped" or fullType:find("Baby_", 1, true) or fullType:find("BabyWrapped", 1, true) then
                return true
            end
        
            if WolfBondBabyCare and WolfBondBabyCare.IsCarrierItem then
                local ok = R.Safe("BabyCare.IsCarrierItem", function() return WolfBondBabyCare.IsCarrierItem(item) end, false)
                if ok == true and md.WolfBondBabyCare then return true end
            end
        
            -- Only reject childhood-marked items when they are clearly not a BabyCare
            -- newborn anymore.  Age 0-2 remains newborn/baby-care inventory gameplay.
            if md.WolfBondChildhood then
                local rec = md.WolfBondChildhood
                local age = R.Number(rec.age or rec.ageYears, 0) or 0
                if age >= 3 then return false end
            end
        
            return false
        end
        
        function R.FindBabyItems(actor)
            local out = {}
            local inv = actor and actor.getInventory and R.Safe("actor:getInventory", function() return actor:getInventory() end, nil) or nil
            local items = inv and inv.getItems and R.Safe("inv:getItems", function() return inv:getItems() end, nil) or nil
            if not items then return out end
        
            local size = R.Safe("items:size", function() return items:size() end, 0) or 0
            for i = 0, size - 1 do
                local item = R.Safe("items:get", function() return items:get(i) end, nil)
                if R.IsLifecycleBabyItem(item) then
                    table.insert(out, item)
                end
            end
            return out
        end
        
        function R.CountBabyItems(actor)
            local items = R.FindBabyItems(actor)
            return #items, items
        end
        
        
        function R.MarkBabyItem(actor, baby, source)
            if not baby then return false end
            local life = R.Ensure(actor)
            local imd = R.ItemModData(baby)
            if not life or not imd then return false end
        
            if not life.pregnancyId then life.pregnancyId = R.MakeId("preg", actor) end
            if not life.childId then life.childId = R.MakeId("child", actor) end
        
            imd.WolfBondFamilyLifecycle = imd.WolfBondFamilyLifecycle or {}
            imd.WolfBondFamilyLifecycle.version = R.version
            imd.WolfBondFamilyLifecycle.pregnancyId = life.pregnancyId
            imd.WolfBondFamilyLifecycle.childId = life.childId
            imd.WolfBondFamilyLifecycle.parentKey = R.ActorKey(actor)
            imd.WolfBondFamilyLifecycle.parentName = R.ActorName(actor)
            imd.WolfBondFamilyLifecycle.birthCompleted = true
            imd.WolfBondFamilyLifecycle.babyCreated = true
            imd.WolfBondFamilyLifecycle.source = tostring(source or "family_lifecycle")
        
            if imd.WolfBondBabyCare then
                imd.WolfBondBabyCare.lifecyclePregnancyId = life.pregnancyId
                imd.WolfBondBabyCare.lifecycleChildId = life.childId
                imd.WolfBondBabyCare.lifecycleParentKey = R.ActorKey(actor)
                imd.WolfBondBabyCare.lifecycleSource = tostring(source or "family_lifecycle")
                imd.WolfBondBabyCare.childId = imd.WolfBondBabyCare.childId or life.childId
                imd.WolfBondBabyCare.isBaby = imd.WolfBondBabyCare.isBaby ~= false
            end
        
            local ft = R.GetFullType(baby)
            life.babyItemFullType = ft
            life.babyItemName = tostring((baby.getName and R.Safe("baby:getName", function() return baby:getName() end, nil)) or ft or "baby")
            life.babyItemMarkedWorldAgeHours = R.NowHours()
            return true
        end
        
        
        function R.MarkBirthCompleted(actor, baby, source)
            local life = R.Ensure(actor)
            if not life then return nil end
        
            if not life.pregnancyId then life.pregnancyId = R.MakeId("preg", actor) end
            if not life.childId then life.childId = R.MakeId("child", actor) end
        
            local count, items = R.CountBabyItems(actor)
            if not baby and count > 0 then baby = items and items[1] or nil end
        
            life.birthCompleted = true
            life.babyCreated = (baby ~= nil) or (count > 0) or life.babyCreated == true
            life.currentPhase = life.babyCreated and "newborn" or "postpartum"
            life.birthCompletedWorldAgeHours = life.birthCompletedWorldAgeHours or R.NowHours()
            if life.babyCreated then
                life.babyCreatedWorldAgeHours = life.babyCreatedWorldAgeHours or R.NowHours()
            end
            life.lastBirthSource = tostring(source or "unknown")
            life.laborPending = false
            life.lastPregnancyStage = life.babyCreated and "newborn" or "postpartum"
            life.lastPregnancyProgress = 1.0
            life.childActorCreated = false
            life.birthLock = true
            life.birthLockSource = tostring(source or "unknown")
            life.existingBabyCount = math.max(R.Number(life.existingBabyCount, 0) or 0, count or 0)
        
            if baby then R.MarkBabyItem(actor, baby, source) end
        
            -- p7b: immediately clear all known labor/retry flags whenever a birth is
            -- finalized, even when BabyCare was unavailable.  That prevents a tick-loop
            -- from treating the same delivery as a new handoff every 300 frames.
            R.SetPregnancyPostpartum(actor, source or "birth_completed")
        
            R.AppendEvent(actor, life.babyCreated and "newborn_created" or "birth_completed", tostring(source or "unknown"))
            return life
        end
        
        
        function R.ConfirmExistingBaby(actor, source)
            local count, items = R.CountBabyItems(actor)
            local first = items and items[1] or nil
            if count <= 0 and not first then
                local life = R.Ensure(actor)
                if life and life.birthCompleted == true and life.babyCreated == true then
                    life.currentPhase = "newborn"
                    life.birthLock = true
                    return true, 0
                end
                return nil
            end
        
            local life = R.MarkBirthCompleted(actor, first, source or "existing_baby_detected")
            if life then
                life.babyCreated = true
                life.currentPhase = "newborn"
                life.existingBabyCount = count
                life.birthLock = true
            end
            return first, count
        end
        
        function R.SetPregnancyPostpartum(actor, source)
            local d = R.ModData(actor)
            if not d then return end
        
        
            local life = d.WolfBondFamilyLifecycle
            if life then
                life.laborPending = false
                life.lastPregnancyStage = life.babyCreated and "newborn" or "postpartum"
                life.lastPregnancyProgress = 1.0
                life.currentPhase = life.babyCreated and "newborn" or "postpartum"
                life.birthCompleted = life.birthCompleted == true
                if life.birthCompleted == true then life.birthLock = true end
            end
        
            d.WolfBondPregnancyState = d.WolfBondPregnancyState or {}
            local core = d.WolfBondPregnancyState
            core.active = false
            core.inLabor = false
            core.postpartum = true
            core.lastBirthWorldAgeHours = core.lastBirthWorldAgeHours or R.NowHours()
            core.lastBirthSucceeded = true
        
            local private = d.WolfBondPrivatePregnancy
            if private then
                private.pregnant = false
                private.stage = "born"
                private.birthPending = false
                private.birthNeedsBabyCareHandoff = false
                private.birthHour = private.birthHour or R.NowHours()
            end
        
            local feature = d.WolfBondPregnancyFeatureBridge
            if feature then
                feature.pregnant = false
                feature.laborPending = false
                feature.postpartum = true
                feature.birthCompleted = true
                feature.babyCareHandoffReady = false
            end
        
            d.WolfBondLactationState = d.WolfBondLactationState or {}
            local lact = d.WolfBondLactationState
            lact.active = true
            lact.postpartum = true
            lact.startedWorldAgeHours = lact.startedWorldAgeHours or R.NowHours()
            lact.lastBirthWorldAgeHours = lact.lastBirthWorldAgeHours or R.NowHours()
            lact.capacityUnits = lact.capacityUnits or 5.0
            lact.bottleUnits = lact.bottleUnits or 1.0
            lact.milkAmount = math.max(R.Number(lact.milkAmount, 0) or 0, 1.5)
            lact.multiplier = math.max(R.Number(lact.multiplier, 0) or 0, 0.35)
            lact.expiresAtWorldAgeHours = math.max(R.Number(lact.expiresAtWorldAgeHours, 0) or 0, R.NowHours() + 240)
            lact.source = tostring(source or "FamilyLifecyclePostpartum")
        end
        
        function R.PrintActorLifecycle(actor)
            local life = R.Ensure(actor)
            if not life then
                print("[WolfBondFamilyLifecycleRegistry] no lifecycle for actor")
                return false
            end
            local babyCount = R.CountBabyItems(actor)
            print("===== WolfBond Family Lifecycle " .. tostring(R.version) .. " =====")
            print("actor=" .. tostring(R.ActorName(actor)) .. " key=" .. tostring(R.ActorKey(actor)))
            print("phase=" .. tostring(life.currentPhase)
                .. " pregnancyId=" .. tostring(life.pregnancyId)
                .. " childId=" .. tostring(life.childId))
            print("pregnancy source=" .. tostring(life.pregnancySource)
                .. " month=" .. tostring(life.lastPregnancyMonth)
                .. " progress=" .. tostring(life.lastPregnancyProgress)
                .. " stage=" .. tostring(life.lastPregnancyStage)
                .. " labor=" .. tostring(life.laborPending))
            print("birthCompleted=" .. tostring(life.birthCompleted)
                .. " babyCreated=" .. tostring(life.babyCreated)
                .. " babyItems=" .. tostring(babyCount)
                .. " childProfileCreated=" .. tostring(life.childProfileCreated)
                .. " childActorCreated=" .. tostring(life.childActorCreated))
            print("lastEvent=" .. tostring(life.lastEvent) .. " details=" .. tostring(life.lastEventDetails))
            if life.events then
                local start = math.max(1, #life.events - 4)
                for i = start, #life.events do
                    local e = life.events[i]
                    if e then print("event[" .. tostring(i) .. "] h=" .. tostring(e.hour) .. " " .. tostring(e.event) .. " " .. tostring(e.details)) end
                end
            end
            print("===== End WolfBond Family Lifecycle =====")
            return true
        end
        
        function R.PrintFamilyLifecycle()
            local actors = R.GetFamilyActors()
            if #actors == 0 then
                print("[WolfBondFamilyLifecycleRegistry] no family actors found")
                return false
            end
            for _, rec in ipairs(actors) do
                R.PrintActorLifecycle(rec.actor)
            end
            return true
        end
        
        print("[WolfBondFamilyLifecycleRegistry] loaded " .. tostring(R.version) .. " childActor=false")
        return R
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 001: ZZZZ_00_WolfBond_FamilyLifecycleRegistry.lua =====
-- ===== BEGIN ABSORBED SOURCE 002: ZZZZ_10_WolfBond_FamilyPregnancyMorphActuator.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond Family Pregnancy Morph Actuator
        -- WolfForge p7: routes Family State Hub pregnancy month into existing
        -- WolfBondPregnancyMorphBridge without duplicating morph logic.
        
        WolfBond = WolfBond or {}
        WolfBond.FamilyPregnancyMorphActuator = WolfBond.FamilyPregnancyMorphActuator or {}
        
        local M = WolfBond.FamilyPregnancyMorphActuator
        M.version = "v1_10d18p7d-hf64-verified-pregnancy-morph-control"
        
        local function R()
            return WolfBond and WolfBond.FamilyLifecycleRegistry or nil
        end
        
        local function log(msg)
            if WolfBond.Config and WolfBond.Config.familyLifecycleDebug == true then
                print("[WolfBondFamilyPregnancyMorphActuator] " .. tostring(msg))
            end
        end
        
        local function bridge()
            return rawget(_G, "WolfBondPregnancyMorphBridge")
        end
        
        local function morphData(actor)
            local reg = R()
            local d = reg and reg.ModData(actor) or nil
            if not d then return nil end
            return d.WolfBondPregnancyMorphBridge or d.WolfBondPregnancyMorph
        end
        
        function M.ResetActor(actor, reason)
            local reg = R()
            local b = bridge()
            if not reg or not b or not b.endPregnancy then return false, "morph bridge unavailable" end
        
            local md = morphData(actor) or {}
            local active = md.active == true or (reg.Number(md.month, 0) or 0) > 0
            if not active then return false, "morph already inactive" end
        
            local ok = reg.Safe("PregnancyMorphBridge.endPregnancy", function()
                return b.endPregnancy(actor, true)
            end, false)
            if ok then
                local life = reg.Ensure(actor)
                if life then
                    life.morphResetAfterBirth = true
                    life.lastMorphResetSource = tostring(reason or "family_lifecycle")
                end
                reg.AppendEvent(actor, "pregnancy_morph_reset", tostring(reason or "family_lifecycle"))
            end
            return ok == true, ok == true and "reset" or "reset failed"
        end
        
        function M.SyncActor(actor, block)
            local reg = R()
            if not reg then return false, "registry missing" end
            if not (WolfBond.Config and WolfBond.Config.familyLifecycleMorphSyncEnabled == true) then return false, "disabled" end
        
            block = block or reg.GetActorHubSnapshot(actor)
            local preg = block and block.pregnancy or nil
            if not preg then return false, "no pregnancy block" end
        
            local b = bridge()
            if not b then return false, "morph bridge not loaded" end
        
            local month = reg.Number(preg.month, nil)
            local active = preg.active == true
            local labor = preg.laborPending == true or tostring(preg.stage or "") == "labor"
            local postpartum = preg.postpartum == true or preg.birthCompleted == true
            local source = "family_lifecycle_hub"
        
            if active or labor or postpartum then
                local eligible, why = reg.ActorCanCarryPregnancy(actor)
                if eligible ~= true then
                    if b.endPregnancy then
                        reg.Safe("PregnancyMorphBridge.endPregnancy.invalidCarrier", function() return b.endPregnancy(actor, true) end, false)
                    end
                    reg.ClearInvalidPregnancyState(actor, "morph_blocked_invalid_carrier:" .. tostring(why))
                    reg.AppendEvent(actor, "pregnancy_morph_blocked", tostring(why))
                    return false, "invalid pregnancy carrier: " .. tostring(why)
                end
            end
        
            local life = reg.SyncPregnancyFromHub(actor, block)
        
            if active or labor then
                if not month or month < 1 then
                    local progress = reg.Number(preg.progress01, 0) or 0
                    if progress > 0 then
                        month = math.floor(progress * 9) + 1
                        if month < 1 then month = 1 end
                        if month > 9 then month = 9 end
                    else
                        month = 1
                    end
                end
        
                local md = morphData(actor) or {}
                local current = reg.Number(md.month, 0) or 0
                if md.active ~= true and b.startPregnancy then
                    reg.Safe("PregnancyMorphBridge.startPregnancy", function() return b.startPregnancy(actor) end, false)
                    current = 1
                end
        
                if b.setMonth and current ~= month then
                    local ok = reg.Safe("PregnancyMorphBridge.setMonth", function()
                        return b.setMonth(actor, month, source, { debugOverride = false })
                    end, false)
                    if ok then
                        if life then
                            life.lastMorphMonth = month
                            life.lastMorphSyncHour = reg.NowHours()
                        end
                        reg.AppendEvent(actor, "pregnancy_morph_month", "month=" .. tostring(month))
                        return true, "month synced"
                    end
                    return false, "setMonth failed"
                elseif b.applyCurrent and md.active == true then
                    -- HF64: metadata equality is not proof that the live model still has the overlay.
                    -- Reapply and report the actual bridge result so debug month jumps cannot
                    -- claim visual success merely because the saved morph month already matches.
                    local applied = reg.Safe("PregnancyMorphBridge.applyCurrent", function()
                        return b.applyCurrent(actor, source .. "_verify", { silent = false })
                    end, false)
                    if life then life.lastMorphSyncHour = reg.NowHours() end
                    if applied == true then
                        reg.AppendEvent(actor, "pregnancy_morph_reapplied", "month=" .. tostring(month))
                        return true, "month verified/reapplied"
                    end
                    return false, "applyCurrent failed"
                end
        
                return true, "active"
            end
        
            if postpartum or (life and life.birthCompleted == true) then
                return M.ResetActor(actor, "postpartum_or_birth_complete")
            end
        
            return false, "not pregnant"
        end
        
        print("[WolfBondFamilyPregnancyMorphActuator] loaded " .. tostring(M.version))
        return M
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 002: ZZZZ_10_WolfBond_FamilyPregnancyMorphActuator.lua =====
-- ===== BEGIN ABSORBED SOURCE 003: ZZZZ_20_WolfBond_FamilyBirthActuator.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond Family Birth Actuator
        -- WolfForge p7: controlled one-time pregnancy -> newborn handoff.
        --
        -- This reads Family State Hub snapshots and wraps known birth entry points to
        -- avoid duplicate newborns. It does not own pregnancy simulation. It only
        -- finalizes a birth when existing systems say labor/birth handoff is due.
        
        WolfBond = WolfBond or {}
        WolfBond.FamilyBirthActuator = WolfBond.FamilyBirthActuator or {}
        
        local B = WolfBond.FamilyBirthActuator
        B.version = "v1_10d18p7d-pregnancy-loop-birth-control"
        
        local function R()
            return WolfBond and WolfBond.FamilyLifecycleRegistry or nil
        end
        
        local function Morph()
            return WolfBond and WolfBond.FamilyPregnancyMorphActuator or nil
        end
        
        local function log(msg)
            if WolfBond.Config and WolfBond.Config.familyLifecycleDebug == true then
                print("[WolfBondFamilyBirthActuator] " .. tostring(msg))
            end
        end
        
        function B.ConfirmLactation(actor, source)
            local reg = R()
            if not reg then return false end
        
            if WolfBondPrivatePlatform and WolfBondPrivatePlatform.Lactation and WolfBondPrivatePlatform.Lactation.OnBirth then
                reg.Safe("PrivatePlatform.Lactation.OnBirth", function()
                    return WolfBondPrivatePlatform.Lactation.OnBirth(actor, { source = tostring(source or "FamilyBirthActuator") })
                end, nil)
            else
                reg.SetPregnancyPostpartum(actor, source or "FamilyBirthActuator")
            end
            return true
        end
        
        
        function B.CreateNewbornOnce(actor, partner, opts)
            local reg = R()
            if not reg then return false, "registry missing" end
            opts = opts or {}
        
            local eligible, why = reg.ActorCanCarryPregnancy(actor)
            if eligible ~= true then
                reg.ClearInvalidPregnancyState(actor, "create_newborn_blocked_invalid_carrier:" .. tostring(why))
                local m = Morph()
                if m and m.ResetActor then m.ResetActor(actor, "invalid_carrier_birth_block") end
                return false, "invalid pregnancy carrier: " .. tostring(why)
            end
        
            local life = reg.Ensure(actor)
            local existingCount, existingItems = reg.CountBabyItems(actor)
        
            -- p7b: birth lock is authoritative.  If a previous handoff already returned
            -- a baby or the inventory already contains a BabyCare newborn, never create
            -- another newborn unless an explicit forceDuplicate flag is passed.
            if opts.forceDuplicate ~= true then
                if existingCount > 0 then
                    local first = existingItems and existingItems[1] or nil
                    reg.SetPregnancyPostpartum(actor, opts.source or "existing_baby_birth_guard")
                    reg.MarkBirthCompleted(actor, first, opts.source or "existing_baby_birth_guard")
                    B.ConfirmLactation(actor, opts.source or "existing_baby_birth_guard")
                    local m = Morph()
                    if m and m.ResetActor then m.ResetActor(actor, "existing_baby_birth_guard") end
                    return true, first
                end
        
                if life and life.birthCompleted == true and life.babyCreated == true then
                    reg.SetPregnancyPostpartum(actor, opts.source or "birth_lock_already_completed")
                    return true, "birth already completed"
                end
            end
        
            if WolfBondBabyCare and WolfBondBabyCare.CreateNewborn and WolfBond.Config.familyLifecycleAutoCreateNewborn == true then
                local baby = reg.Safe("BabyCare.CreateNewborn", function()
                    return WolfBondBabyCare.CreateNewborn(actor, partner, {
                        source = opts.source or "family_lifecycle_birth",
                        childId = opts.childId or (life and life.childId or nil),
                        name = opts.name,
                        gender = opts.gender,
                        promptName = opts.promptName ~= false,
                    })
                end, nil)
        
                if baby then
                    reg.MarkBirthCompleted(actor, baby, opts.source or "family_lifecycle_birth")
                    B.ConfirmLactation(actor, opts.source or "family_lifecycle_birth")
                    local m = Morph()
                    if m and m.ResetActor then m.ResetActor(actor, "newborn_created") end
                    return true, baby
                end
            end
        
            -- Mark birth completed once even when BabyCare is unavailable so the same
            -- birth cannot loop forever.  A future manual recovery path can add a baby
            -- explicitly, but production ticks should not keep birthing.
            reg.MarkBirthCompleted(actor, nil, opts.source or "birth_without_babycare")
            B.ConfirmLactation(actor, opts.source or "birth_without_babycare")
            return false, "BabyCare unavailable"
        end
        
        function B.PerformBirth(actor, partner, source, opts)
            local reg = R()
            if not reg then return false, "registry missing" end
            if not actor then return false, "no actor" end
            if not (WolfBond.Config and WolfBond.Config.familyLifecycleBirthActuatorEnabled == true) then return false, "disabled" end
        
            opts = opts or {}
            opts.source = source or opts.source or "family_birth_actuator"
        
            local eligible, why = reg.ActorCanCarryPregnancy(actor)
            if eligible ~= true then
                reg.ClearInvalidPregnancyState(actor, "perform_birth_blocked_invalid_carrier:" .. tostring(why))
                local m = Morph()
                if m and m.ResetActor then m.ResetActor(actor, "invalid_carrier_birth_block") end
                return false, "invalid pregnancy carrier: " .. tostring(why)
            end
        
            local life = reg.SyncPregnancyFromHub(actor) or reg.Ensure(actor)
            local existingCount, existingItems = reg.CountBabyItems(actor)
        
            if opts.forceDuplicate ~= true then
                if existingCount > 0 then
                    local first = existingItems and existingItems[1] or nil
                    reg.SetPregnancyPostpartum(actor, opts.source or "perform_birth_existing_baby_guard")
                    reg.MarkBirthCompleted(actor, first, opts.source or "perform_birth_existing_baby_guard")
                    B.ConfirmLactation(actor, opts.source or "perform_birth_existing_baby_guard")
                    local m = Morph()
                    if m and m.ResetActor then m.ResetActor(actor, "perform_birth_existing_baby_guard") end
                    return true, first
                end
        
                if life and life.birthCompleted == true and life.babyCreated == true then
                    reg.SetPregnancyPostpartum(actor, opts.source or "perform_birth_lock_already_completed")
                    return true, "already completed"
                end
            end
        
            if not partner then partner = reg.GetPartnerFor(actor) end
        
            -- Prefer the PregnancyCore birth finalizer because it already knows how to
            -- mark core pregnancy inactive/postpartum and start lactation. The wrapper
            -- installed below prevents duplicate newborns if an existing baby is present.
            if WolfBondPregnancyCore and WolfBondPregnancyCore.TriggerBirth and opts.skipCore ~= true then
                local ok, result = reg.Safe("PregnancyCore.TriggerBirth", function()
                    return WolfBondPregnancyCore.TriggerBirth(actor, partner, {
                        source = opts.source,
                        childId = life and life.childId or nil,
                        name = opts.name,
                        gender = opts.gender,
                    })
                end, false)
        
                if ok == true then
                    local baby = nil
                    local count, items = reg.CountBabyItems(actor)
                    if count > 0 then baby = items[1] end
                    if not baby and type(result) ~= "boolean" and result ~= "birth already completed" then
                        baby = result
                    end
                    reg.MarkBirthCompleted(actor, baby, opts.source)
                    B.ConfirmLactation(actor, opts.source)
                    local m = Morph()
                    if m and m.ResetActor then m.ResetActor(actor, "birth_completed") end
                    return true, result
                end
                -- If Core exists but could not create a newborn because BabyCare was not ready,
                -- fall through to the direct one-shot BabyCare path.
            end
        
            return B.CreateNewbornOnce(actor, partner, opts)
        end
        
        
        function B.SyncActor(actor, block)
            local reg = R()
            if not reg then return false, "registry missing" end
            if not (WolfBond.Config and WolfBond.Config.familyLifecycleBirthActuatorEnabled == true) then return false, "disabled" end
        
            block = block or reg.GetActorHubSnapshot(actor)
            local preg = block and block.pregnancy or nil
            if not preg then return false, "no pregnancy block" end
        
            local activeLike = preg.active == true or preg.laborPending == true or preg.babyCareHandoffReady == true
                or preg.postpartum == true or preg.birthCompleted == true or tostring(preg.stage or "") == "labor"
        
            if activeLike then
                local eligible, why = reg.ActorCanCarryPregnancy(actor)
                if eligible ~= true then
                    reg.ClearInvalidPregnancyState(actor, "birth_sync_blocked_invalid_carrier:" .. tostring(why))
                    local m = Morph()
                    if m and m.ResetActor then m.ResetActor(actor, "invalid_carrier_birth_sync") end
                    return false, "invalid pregnancy carrier: " .. tostring(why)
                end
            end
        
            local life = reg.SyncPregnancyFromHub(actor, block)
            local babyCount, babyItems = reg.CountBabyItems(actor)
        
            if babyCount > 0 then
                reg.ConfirmExistingBaby(actor, "hub_existing_baby_confirmed")
                return true, "existing baby confirmed"
            end
        
            if life and life.birthCompleted == true and life.babyCreated == true then
                reg.SetPregnancyPostpartum(actor, "hub_birth_lock_no_retry")
                return true, "birth lock active"
            end
        
            local ready = preg.laborPending == true
                or preg.babyCareHandoffReady == true
                or tostring(preg.stage or "") == "labor"
        
            -- p7b: only recover a missing-baby birth once.  Do not repeatedly retry an
            -- already-completed lifecycle unless no birth lock exists at all.
            local birthDoneNoBaby = (preg.birthCompleted == true or preg.postpartum == true)
                and babyCount <= 0
                and not (life and life.birthCompleted == true and life.birthLock == true)
        
            if (ready or birthDoneNoBaby) and WolfBond.Config.familyLifecycleAutoBirthFromHub == true then
                local reason = ready and "hub_labor_or_handoff_ready" or "hub_birth_done_missing_baby_once"
                return B.PerformBirth(actor, reg.GetPartnerFor(actor), reason, { source = reason })
            end
        
            return false, "not ready"
        end
        
        function B.InstallCoreTriggerBirthGuard()
            local reg = R()
            if not reg then return false end
            if not WolfBondPregnancyCore or not WolfBondPregnancyCore.TriggerBirth then return false end
            if WolfBondPregnancyCore._WolfBondFamilyLifecycleTriggerBirthWrapped == true then return true end
        
            local original = WolfBondPregnancyCore.TriggerBirth
            WolfBondPregnancyCore._WolfBondFamilyLifecycleOriginalTriggerBirth = original
            WolfBondPregnancyCore.TriggerBirth = function(actor, father, opts)
                opts = opts or {}
                local reg2 = R()
                if not reg2 then return original(actor, father, opts) end
        
                local eligible, why = reg2.ActorCanCarryPregnancy(actor)
                if eligible ~= true and opts.forceDuplicate ~= true then
                    reg2.ClearInvalidPregnancyState(actor, "core_trigger_blocked_invalid_carrier:" .. tostring(why))
                    local m = Morph()
                    if m and m.ResetActor then m.ResetActor(actor, "invalid_carrier_core_trigger") end
                    return false, "invalid pregnancy carrier: " .. tostring(why)
                end
        
                local life = reg2.Ensure(actor)
                if life and life.birthCompleted == true and life.babyCreated == true and opts.forceDuplicate ~= true then
                    local first = reg2.ConfirmExistingBaby(actor, "core_trigger_guard_already_completed")
                    return true, first or "birth already completed"
                end
        
                local existingCount, existingItems = reg2.CountBabyItems(actor)
                if existingCount > 0 and opts.forceDuplicate ~= true then
                    local first = existingItems and existingItems[1] or nil
                    reg2.SetPregnancyPostpartum(actor, opts.source or "core_trigger_existing_baby_guard")
                    reg2.MarkBirthCompleted(actor, first, opts.source or "core_trigger_existing_baby_guard")
                    B.ConfirmLactation(actor, opts.source or "core_trigger_existing_baby_guard")
                    local m = Morph()
                    if m and m.ResetActor then m.ResetActor(actor, "core_trigger_existing_baby_guard") end
                    return true, first or "existing baby"
                end
        
                local ok, result = original(actor, father, opts)
                if ok == true then
                    local count, items = reg2.CountBabyItems(actor)
                    local baby = count > 0 and items[1] or nil
                    if not baby and type(result) ~= "boolean" and result ~= "birth already completed" then
                        baby = result
                    end
                    reg2.MarkBirthCompleted(actor, baby, opts.source or "PregnancyCore.TriggerBirth")
                    B.ConfirmLactation(actor, opts.source or "PregnancyCore.TriggerBirth")
                    local m = Morph()
                    if m and m.ResetActor then m.ResetActor(actor, "core_trigger_birth") end
                end
                return ok, result
            end
        
            WolfBondPregnancyCore._WolfBondFamilyLifecycleTriggerBirthWrapped = true
            print("[WolfBondFamilyBirthActuator] wrapped WolfBondPregnancyCore.TriggerBirth duplicate guard")
            return true
        end
        
        function B.InstallPrivatePlatformBirthGuard()
            local reg = R()
            if not reg then return false end
            if not (WolfBond.Config and WolfBond.Config.familyLifecyclePrivateBirthGuardEnabled == true) then return false end
            if not WolfBondPrivatePlatform or not WolfBondPrivatePlatform.Fertility or not WolfBondPrivatePlatform.Fertility.GiveBirth then return false end
            local F = WolfBondPrivatePlatform.Fertility
            if F._WolfBondFamilyLifecycleGiveBirthWrapped == true then return true end
        
            local original = F.GiveBirth
            F._WolfBondFamilyLifecycleOriginalGiveBirth = original
            F.GiveBirth = function(actor)
                local reg2 = R()
                if not reg2 then return original(actor) end
        
                local d = reg2.ModData(actor) or {}
                local p = d.WolfBondPrivatePregnancy
                if not p or p.pregnant ~= true then
                    return original(actor)
                end
        
                local eligible, why = reg2.ActorCanCarryPregnancy(actor)
                if eligible ~= true then
                    reg2.ClearInvalidPregnancyState(actor, "private_platform_birth_blocked_invalid_carrier:" .. tostring(why))
                    return false, "invalid pregnancy carrier: " .. tostring(why)
                end
        
                local life = reg2.Ensure(actor)
                local existingCount = reg2.CountBabyItems(actor)
                if existingCount > 0 or (life and life.birthCompleted == true and life.babyCreated == true) then
                    reg2.SetPregnancyPostpartum(actor, "private_platform_existing_baby_guard")
                    reg2.ConfirmExistingBaby(actor, "private_platform_existing_baby_guard")
                    B.ConfirmLactation(actor, "private_platform_existing_baby_guard")
                    return true
                end
        
                -- Replacement path: do not let the old PrivatePlatform code add a raw
                -- baby and then call PregnancyCore for a second baby. Use one unified
                -- handoff through PregnancyCore/BabyCare.
                p.pregnant = false
                p.birthHour = reg2.NowHours()
                p.stage = "born"
                p.birthPending = false
                p.birthNeedsBabyCareHandoff = false
        
                local ok, result = B.PerformBirth(actor, reg2.GetPartnerFor(actor), "private_platform_due_birth", { source = "private_platform_due_birth" })
                if ok then
                    reg2.AppendEvent(actor, "private_platform_birth_guarded", "single newborn handoff")
                    print("[WolfBondFamilyBirthActuator] PrivatePlatform birth routed through single newborn handoff")
                    return true
                end
        
                -- If the safe path cannot create a newborn, preserve the pregnancy
                -- state as handoff-pending instead of losing it.
                p.pregnant = false
                p.stage = "born"
                p.birthNeedsBabyCareHandoff = true
                reg2.MarkBirthCompleted(actor, nil, "private_platform_due_birth_pending_babycare")
                return true
            end
        
            F._WolfBondFamilyLifecycleGiveBirthWrapped = true
            print("[WolfBondFamilyBirthActuator] wrapped WolfBondPrivatePlatform.Fertility.GiveBirth duplicate guard")
            return true
        end
        
        function B.InstallGuards()
            local core = B.InstallCoreTriggerBirthGuard()
            local priv = B.InstallPrivatePlatformBirthGuard()
            return core or priv
        end
        
        print("[WolfBondFamilyBirthActuator] loaded " .. tostring(B.version))
        return B
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 003: ZZZZ_20_WolfBond_FamilyBirthActuator.lua =====
-- ===== BEGIN ABSORBED SOURCE 004: ZZZZ_30_WolfBond_FamilyPregnancyLoopTools.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond Family Pregnancy Loop Tools
        -- p7d: console-safe controls for pregnancy loop validation.
        --
        -- This module is intentionally not a world-context debug spam menu.  It exposes
        -- direct Lua console helpers so testing can target the correct carrier, speed
        -- pregnancy progression, force labor, trigger the p7 birth actuator once, and
        -- clean bad test states without waiting on random insemination chance.
        --
        -- Safety:
        --   * honors p7c pregnancy-carrier eligibility guard
        --   * does not spawn child IsoPlayers
        --   * does not bypass p7b one-newborn birth lock
        --   * does not own animations/pathing/combat
        --   * no right-click one-button smoke test
        
        WolfBond = WolfBond or {}
        WolfBond.FamilyPregnancyLoopTools = WolfBond.FamilyPregnancyLoopTools or {}
        
        local T = WolfBond.FamilyPregnancyLoopTools
        T.version = "v1_10d18p7d-hf64-java-actor-morph-verified"
        
        WolfBond.Config = WolfBond.Config or {}
        WolfBond.Config.familyPregnancyLoopToolsEnabled = WolfBond.Config.familyPregnancyLoopToolsEnabled ~= false
        WolfBond.Config.familyPregnancyLoopContextMenu = false
        
        local function R()
            return WolfBond and WolfBond.FamilyLifecycleRegistry or nil
        end
        
        local function B()
            return WolfBond and WolfBond.FamilyBirthActuator or nil
        end
        
        local function M()
            return WolfBond and WolfBond.FamilyPregnancyMorphActuator or nil
        end
        
        local function println(msg)
            print("[WolfBondPregnancyLoopTools] " .. tostring(msg))
        end
        
        local function safe(label, fn, fallback)
            local ok, a, b, c = pcall(fn)
            if ok then
                if a == nil then return fallback end
                return a, b, c
            end
            println("safe failed " .. tostring(label) .. " err=" .. tostring(a))
            return fallback
        end
        
        local function lower(s)
            return string.lower(tostring(s or ""))
        end
        
        local function clamp(n, lo, hi)
            n = tonumber(n) or lo
            if n < lo then return lo end
            if n > hi then return hi end
            return n
        end
        
        local function nowHours()
            local reg = R()
            if reg and reg.NowHours then return reg.NowHours() end
            if getGameTime then
                local gt = getGameTime()
                if gt and gt.getWorldAgeHours then
                    return safe("getWorldAgeHours", function() return gt:getWorldAgeHours() end, 0) or 0
                end
            end
            return 0
        end
        
        function T.GetActors()
            local reg = R()
            if reg and reg.GetFamilyActors then
                local list = reg.GetFamilyActors()
                if type(list) == "table" and #list > 0 then return list end
            end
        
            local out = {}
            if getPlayer then
                local p = getPlayer()
                if p then table.insert(out, { actor = p, role = "player", partner = nil }) end
            end
            return out
        end
        
        function T.ActorName(actor)
            local reg = R()
            if reg and reg.ActorName then return tostring(reg.ActorName(actor)) end
            if actor and actor.getDescriptor then
                local desc = safe("actor:getDescriptor", function() return actor:getDescriptor() end, nil)
                if desc then
                    local fn = desc.getForename and safe("desc:getForename", function() return desc:getForename() end, nil) or nil
                    local ln = desc.getSurname and safe("desc:getSurname", function() return desc:getSurname() end, nil) or nil
                    if fn or ln then return tostring(fn or "") .. " " .. tostring(ln or "") end
                end
            end
            return tostring(actor)
        end
        
        local function directActor(query)
            if query == nil then return nil end
            local ok = pcall(function()
                if not query.getModData then error("no getModData") end
                query:getModData()
            end)
            if ok then return query end
            return nil
        end

        function T.ResolveActor(query)
            local reg = R()
            local direct = directActor(query)
            if direct then return direct end

            local actors = T.GetActors()
            if query == nil or query == "" then
                -- Prefer a valid pregnancy carrier, then the first family actor.
                for _, rec in ipairs(actors) do
                    local ok = T.CanCarry(rec.actor)
                    if ok == true then return rec.actor end
                end
                return actors[1] and actors[1].actor or (getPlayer and getPlayer() or nil)
            end
        
            if type(query) == "number" then
                return actors[query] and actors[query].actor or nil
            end
        
            local q = lower(query)
            if q == "player" and getPlayer then return getPlayer() end
            if q == "spousea" or q == "a" or q == "1" then return actors[1] and actors[1].actor or nil end
            if q == "spouseb" or q == "b" or q == "2" then return actors[2] and actors[2].actor or nil end
        
            for _, rec in ipairs(actors) do
                local n = lower(T.ActorName(rec.actor))
                if string.find(n, q, 1, true) then return rec.actor end
            end
        
            return nil
        end
        
        function T.ResolvePartner(actor, query)
            if query ~= nil and query ~= "" then return T.ResolveActor(query) end
            local reg = R()
            if reg and reg.GetPartnerFor then return reg.GetPartnerFor(actor) end
            local actors = T.GetActors()
            for _, rec in ipairs(actors) do
                if rec.actor == actor then return rec.partner end
            end
            return nil
        end
        
        function T.CanCarry(actor)
            local reg = R()
            if reg and reg.ActorCanCarryPregnancy then
                return reg.ActorCanCarryPregnancy(actor)
            end
            return false, "registry missing"
        end
        
        function T.PrintCandidates()
            local reg = R()
            println("===== Pregnancy Loop Candidates " .. tostring(T.version) .. " =====")
            local actors = T.GetActors()
            if #actors == 0 then
                println("no family actors found")
                return false
            end
        
            for i, rec in ipairs(actors) do
                local actor = rec.actor
                local name = T.ActorName(actor)
                local female = reg and reg.ActorIsFemale and reg.ActorIsFemale(actor) or nil
                local eligible, why = T.CanCarry(actor)
        
                local md = actor and actor.getModData and actor:getModData() or {}
                println("[" .. tostring(i) .. "] role=" .. tostring(rec.role)
                    .. " name=" .. tostring(name)
                    .. " female=" .. tostring(female)
                    .. " carrier=" .. tostring(eligible)
                    .. " reason=" .. tostring(why)
                    .. " explicitCarrier=" .. tostring(md and (md.WolfBondPregnancyCarrier or md.WolfBondCanCarryPregnancy)))
            end
            return true
        end
        
        function T.SetCarrier(query, enabled)
            local actor = T.ResolveActor(query)
            if not actor then
                println("SetCarrier failed: actor not found query=" .. tostring(query))
                return false, "actor not found"
            end

            local eligible, why = T.CanCarry(actor)
            if eligible ~= true then
                println("SetCarrier blocked for " .. tostring(T.ActorName(actor)) .. " reason=" .. tostring(why))
                return false, why or "female carrier required"
            end

            local d = actor:getModData()
            enabled = enabled ~= false
            d.WolfBondPregnancyCarrier = enabled
            d.WolfBondCanCarryPregnancy = enabled
            d.WolfBondAllowPregnancyCarrier = enabled
            d.WolfBondCarrierSetByP7D = enabled and T.version or nil

            println("female carrier flag " .. tostring(enabled) .. " for " .. tostring(T.ActorName(actor)))
            return true, actor
        end

        function T.ClearCarrier(query)
            local actor = T.ResolveActor(query)
            if not actor then return false, "actor not found" end
            local d = actor:getModData()
            d.WolfBondPregnancyCarrier = nil
            d.WolfBondCanCarryPregnancy = nil
            d.WolfBondAllowPregnancyCarrier = nil
            d.WolfBondCarrierSetByP7D = nil
            println("carrier flag cleared for " .. tostring(T.ActorName(actor)))
            return true, actor
        end
        
        function T.Status(query)
            local reg = R()
            local actor = T.ResolveActor(query)
            if not actor then
                println("Status failed: actor not found query=" .. tostring(query))
                T.PrintCandidates()
                return false, "actor not found"
            end
        
            println("status target=" .. tostring(T.ActorName(actor)))
            if reg and reg.PrintActorLifecycle then reg.PrintActorLifecycle(actor) end
        
            if WolfBondPregnancyCore and WolfBondPregnancyCore.UnifiedState and WolfBondPregnancyCore.UnifiedState.Get then
                local u = WolfBondPregnancyCore.UnifiedState.Get(actor)
                if u then
                    println("unified pregnant=" .. tostring(u.active)
                        .. " source=" .. tostring(u.source)
                        .. " stage=" .. tostring(u.stage)
                        .. " month=" .. tostring(u.month)
                        .. " progress=" .. tostring(u.progress01)
                        .. " labor=" .. tostring(u.laborPending)
                        .. " postpartum=" .. tostring(u.postpartum)
                        .. " birthCompleted=" .. tostring(u.birthCompleted))
                end
            end
        
            local regBabyCount = nil
            if reg and reg.CountBabyItems then
                regBabyCount = reg.CountBabyItems(actor)
                println("babyItems=" .. tostring(regBabyCount))
            end
            return true, actor
        end
        
        function T.Sync(actor, source)
            local reg = R()
            local morph = M()
            if WolfBondPregnancyCore and WolfBondPregnancyCore.UnifiedState and WolfBondPregnancyCore.UnifiedState.Write then
                safe("UnifiedState.Write", function() return WolfBondPregnancyCore.UnifiedState.Write(actor) end, nil)
            end
            if WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.Update then
                safe("FamilyStateHub.Update", function() return WolfBond.FamilyStateHub.Update("PregnancyLoopTools:" .. tostring(source or "sync")) end, nil)
            end
            local block = reg and reg.GetActorHubSnapshot and reg.GetActorHubSnapshot(actor) or nil
            if reg and reg.SyncPregnancyFromHub then safe("Registry.SyncPregnancyFromHub", function() return reg.SyncPregnancyFromHub(actor, block) end, nil) end
            local morphOk, morphWhy = false, "morph_actuator_missing"
            if morph and morph.SyncActor then
                morphOk, morphWhy = safe("Morph.SyncActor", function() return morph.SyncActor(actor, block) end, false)
            end
            return true, { block = block, morphOk = morphOk == true, morphWhy = morphWhy }
        end
        
        function T.ForceMonth(query, month, fatherQuery)
            if not (WolfBond.Config and WolfBond.Config.familyPregnancyLoopToolsEnabled == true) then
                return false, "pregnancy loop tools disabled"
            end
        
            local reg = R()
            local actor = T.ResolveActor(query)
            if not actor then
                println("ForceMonth failed: actor not found query=" .. tostring(query))
                T.PrintCandidates()
                return false, "actor not found"
            end
        
            local eligible, why = T.CanCarry(actor)
            if eligible ~= true then
                println("ForceMonth blocked: " .. tostring(T.ActorName(actor)) .. " is not a valid carrier. reason=" .. tostring(why))
                println("Use WolfBond_PregnancyLoop_Candidates() and select/flag the correct carrier, e.g. WolfBond_PregnancyLoop_SetCarrier(\"Brook\", true)")
                return false, "invalid carrier: " .. tostring(why)
            end
        
            local life = reg and reg.Ensure and reg.Ensure(actor) or nil
            if life and life.babyCreated == true then
                println("ForceMonth blocked: target already has registered newborn. Use ResetPregnancyOnly only if this is a throwaway/debug save.")
                return false, "existing newborn registered"
            end
        
            month = clamp(month or 1, 1, 9)
            local progress = clamp((month - 1) / 8.0, 0.01, 0.99)
            local trimester = month >= 7 and 3 or month >= 4 and 2 or 1
            local pregnancyCfg = WolfBondPrivatePlatform and WolfBondPrivatePlatform.Config or nil
            local gestation = math.max(9 * 24, tonumber(pregnancyCfg and pregnancyCfg.PregnancyGestationHours)
                or ((tonumber(pregnancyCfg and pregnancyCfg.PregnancyDurationDays) or 90) * 24))
            local start = nowHours() - (progress * gestation)
            local father = T.ResolvePartner(actor, fatherQuery)
        
            if WolfBondPregnancyCore and WolfBondPregnancyCore.ForcePregnancy then
                safe("PregnancyCore.ForcePregnancy", function()
                    return WolfBondPregnancyCore.ForcePregnancy(actor, {
                        source = "p7d_loop_force_month",
                        startedWorldAgeHours = start,
                        gestationHours = gestation,
                        progress = progress,
                        trimester = trimester
                    })
                end, nil)
            end
        
            local d = actor:getModData()
            d.WolfBondPregnancyFeatureBridge = d.WolfBondPregnancyFeatureBridge or {}
            local f = d.WolfBondPregnancyFeatureBridge
            f.pregnant = true
            f.progress01 = progress
            f.month = month
            f.stage = "trimester_" .. tostring(trimester)
            f.laborPending = false
            f.babyCareHandoffReady = false
            f.postpartum = false
            f.birthCompleted = false
            f.source = "p7d_loop_force_month"
        
            d.WolfBondPrivatePregnancy = d.WolfBondPrivatePregnancy or {}
            local priv = d.WolfBondPrivatePregnancy
            priv.pregnant = true
            priv.stage = f.stage
            priv.conceptionHour = start
            priv.gestationHours = gestation
            priv.pregnancyDurationDays = gestation / 24
            priv.pregnancyClockVersion = "hf56-single-clock-v1"
            priv.dueHour = start + gestation
            priv.birthPending = false
            priv.birthNeedsBabyCareHandoff = false
            priv.source = "p7d_loop_force_month_hf64"
        
            if life then
                life.birthCompleted = false
                life.babyCreated = false
                life.birthLock = false
                life.currentPhase = "pregnant"
                life.laborPending = false
                life.childId = nil
                life.babyItemFullType = nil
                life.babyItemName = nil
                life.lastPregnancyMonth = month
                life.lastPregnancyProgress = progress
                life.lastPregnancyStage = f.stage
                life.pregnancySource = "p7d_loop_force_month"
            end
        
            local syncOk, syncInfo = T.Sync(actor, "force_month_" .. tostring(month))
            local morphOk = syncInfo and syncInfo.morphOk == true or false
            local morphWhy = syncInfo and syncInfo.morphWhy or "sync_report_missing"
            local directMorph = false
            local directWhy = "not_needed"

            -- HF64 debug contract: a forced pregnancy month must verify the visual lane.
            -- If the family-hub actuator could not apply it, call the same pregnancy
            -- morph bridge directly for this debug-only stage jump.
            if not morphOk then
                local bridge = WolfBondPregnancyMorphBridge
                if bridge and bridge.setMonth then
                    local okCall, applied = pcall(function()
                        return bridge.setMonth(actor, month, "hf64_force_month_debug", { debugOverride = true })
                    end)
                    directMorph = okCall and applied == true
                    directWhy = okCall and (directMorph and "direct_bridge_applied" or "direct_bridge_no_bone_change")
                        or ("direct_bridge_error:" .. tostring(applied))
                    if directMorph then
                        morphOk = true
                        morphWhy = directWhy
                    end
                else
                    directWhy = "direct_bridge_missing"
                end
            end

            local report = {
                month = month,
                progress = progress,
                stateChanged = true,
                syncOk = syncOk == true,
                morphOk = morphOk,
                morphWhy = morphWhy,
                directMorph = directMorph,
                directWhy = directWhy,
                visibleExpected = month >= 4,
                obviousExpected = month >= 6,
            }
            println("forced pregnancy month=" .. tostring(month)
                .. " progress=" .. tostring(progress)
                .. " carrier=" .. tostring(T.ActorName(actor))
                .. " father=" .. tostring(T.ActorName(father))
                .. " morph=" .. tostring(report.morphOk)
                .. " morphWhy=" .. tostring(report.morphWhy)
                .. " direct=" .. tostring(report.directMorph)
                .. " directWhy=" .. tostring(report.directWhy))
            return true, actor, report
        end
        
        function T.AdvanceDays(query, days)
            local actor = T.ResolveActor(query)
            if not actor then return false, "actor not found" end
            days = tonumber(days) or 1
            local hours = days * 24
            if WolfBondPregnancyCore and WolfBondPregnancyCore.Advance then
                local ok, msg = safe("PregnancyCore.Advance", function() return WolfBondPregnancyCore.Advance(actor, hours) end, false)
                println("advance days=" .. tostring(days) .. " result=" .. tostring(ok) .. " " .. tostring(msg))
            end
        
            local s = WolfBondPregnancyCore and WolfBondPregnancyCore.GetState and WolfBondPregnancyCore.GetState(actor) or nil
            if s and s.active == true then
                local progress = clamp(s.progress or 0.01, 0.01, 1.0)
                local month = clamp(math.floor(progress * 8.0 + 1.0 + 0.5), 1, 9)
                local trimester = s.trimester or (month >= 7 and 3 or month >= 4 and 2 or 1)
                local d = actor:getModData()
                d.WolfBondPregnancyFeatureBridge = d.WolfBondPregnancyFeatureBridge or {}
                local f = d.WolfBondPregnancyFeatureBridge
                f.pregnant = progress < 1.0
                f.progress01 = progress
                f.month = month
                f.stage = progress >= 1.0 and "labor" or ("trimester_" .. tostring(trimester))
                f.laborPending = progress >= 1.0
                f.babyCareHandoffReady = false -- HF63: labor is not birth/newborn handoff readiness
                f.postpartum = false
                f.birthCompleted = false
                f.source = "p7d_loop_advance_days"
            end
        
            T.Sync(actor, "advance_days")
            return T.Status(actor)
        end
        
        function T.ForceLabor(query, fatherQuery)
            local reg = R()
            local actor = T.ResolveActor(query)
            if not actor then return false, "actor not found" end
            local eligible, why = T.CanCarry(actor)
            if eligible ~= true then
                println("ForceLabor blocked: " .. tostring(T.ActorName(actor)) .. " reason=" .. tostring(why))
                return false, "invalid carrier: " .. tostring(why)
            end
        
            local life = reg and reg.Ensure and reg.Ensure(actor) or nil
            if life and life.babyCreated == true then
                println("ForceLabor blocked: existing newborn registered; birth lock remains active.")
                return false, "existing newborn registered"
            end
        
            local d = actor:getModData()
            d.WolfBondPregnancyState = d.WolfBondPregnancyState or {}
            local s = d.WolfBondPregnancyState
            s.active = true
            s.progress = 1.0
            s.trimester = 3
            s.inLabor = true
            s.postpartum = false
            s.source = "p7d_loop_force_labor"
        
            d.WolfBondPregnancyFeatureBridge = d.WolfBondPregnancyFeatureBridge or {}
            local f = d.WolfBondPregnancyFeatureBridge
            f.pregnant = true
            f.progress01 = 1.0
            f.month = 9
            f.stage = "labor"
            f.laborPending = true
            f.babyCareHandoffReady = false -- HF63: newborn handoff begins only after birth actuator completes
            f.postpartum = false
            f.birthCompleted = false
            f.source = "p7d_loop_force_labor"
        
            d.WolfBondPrivatePregnancy = d.WolfBondPrivatePregnancy or {}
            local p = d.WolfBondPrivatePregnancy
            p.pregnant = true
            p.stage = "labor"
            p.birthPending = true
            p.birthNeedsBabyCareHandoff = false -- HF63: labor itself does not own BabyCare handoff
            p.source = "p7d_loop_force_labor"
        
            if life then
                life.currentPhase = "labor"
                life.laborPending = true
                life.lastPregnancyStage = "labor"
                life.lastPregnancyProgress = 1.0
                life.lastPregnancyMonth = 9
                life.pregnancySource = "p7d_loop_force_labor"
                life.birthCompleted = false
                life.birthLock = false
            end
        
            T.Sync(actor, "force_labor")
            println("forced labor carrier=" .. tostring(T.ActorName(actor)) .. " father=" .. tostring(T.ActorName(T.ResolvePartner(actor, fatherQuery))))
            return true, actor
        end
        
        function T.Birth(query, fatherQuery)
            local reg = R()
            local birth = B()
            local actor = T.ResolveActor(query)
            if not actor then return false, "actor not found" end
            if birth and birth.InstallGuards then birth.InstallGuards() end
        
            local eligible, why = T.CanCarry(actor)
            if eligible ~= true then
                println("Birth blocked: " .. tostring(T.ActorName(actor)) .. " reason=" .. tostring(why))
                return false, "invalid carrier: " .. tostring(why)
            end
        
            local before = 0
            if reg and reg.CountBabyItems then before = reg.CountBabyItems(actor) end
            println("babies before birth=" .. tostring(before))
        
            if before and before > 0 then
                if reg and reg.ConfirmExistingBaby then reg.ConfirmExistingBaby(actor, "p7d_loop_existing_baby_before_birth") end
                println("birth skipped: existing baby detected for " .. tostring(T.ActorName(actor)))
                return true, "existing baby"
            end
        
            local father = T.ResolvePartner(actor, fatherQuery)
            local ok, result = false, "birth actuator missing"
            if birth and birth.PerformBirth then
                ok, result = birth.PerformBirth(actor, father, "p7d_loop_birth", {
                    source = "p7d_loop_birth",
                    promptName = true
                })
            end
        
            local after = 0
            if reg and reg.CountBabyItems then after = reg.CountBabyItems(actor) end
            println("birth result ok=" .. tostring(ok) .. " result=" .. tostring(result))
            println("babies after birth=" .. tostring(after))
        
            T.Sync(actor, "birth")
            T.Status(actor)
            return ok, result
        end
        
        function T.ResetPregnancyOnly(query)
            local reg = R()
            local actor = T.ResolveActor(query)
            if not actor then return false, "actor not found" end
            if reg and reg.ClearInvalidPregnancyState then
                reg.ClearInvalidPregnancyState(actor, "p7d_loop_manual_reset_pregnancy_only")
            else
                local d = actor:getModData()
                d.WolfBondPregnancyState = nil
                d.WolfBondPregnancyFeatureBridge = nil
                d.WolfBondPrivatePregnancy = nil
            end
            local m = M()
            if m and m.ResetActor then safe("Morph.ResetActor", function() return m.ResetActor(actor, "p7d_loop_manual_reset") end, nil) end
            println("pregnancy state reset for " .. tostring(T.ActorName(actor)) .. " (baby items are not deleted)")
            return true, actor
        end
        
        function T.Help()
            println("===== p7d pregnancy loop console helpers =====")
            println("WolfBond_PregnancyLoop_Candidates()")
            println("WolfBond_PregnancyLoop_SetCarrier(\"Brook\", true)       -- only if descriptor/gender detection needs help")
            println("WolfBond_PregnancyLoop_ClearCarrier(\"Brook\")")
            println("WolfBond_PregnancyLoop_ForceMonth(\"Brook\", 8)")
            println("WolfBond_PregnancyLoop_AdvanceDays(\"Brook\", 5)")
            println("WolfBond_PregnancyLoop_ForceLabor(\"Brook\")")
            println("WolfBond_PregnancyLoop_Birth(\"Brook\")")
            println("WolfBond_PregnancyLoop_Status(\"Brook\")")
            println("WolfBond_PregnancyLoop_ResetPregnancyOnly(\"Brook\")      -- does not delete baby items")
            return true
        end
        
        -- Friendly global aliases for the in-game Lua console.
        function WolfBond_PregnancyLoop_Help() return T.Help() end
        function WolfBond_PregnancyLoop_Candidates() return T.PrintCandidates() end
        function WolfBond_PregnancyLoop_SetCarrier(query, enabled) return T.SetCarrier(query, enabled) end
        function WolfBond_PregnancyLoop_ClearCarrier(query) return T.ClearCarrier(query) end
        function WolfBond_PregnancyLoop_Status(query) return T.Status(query) end
        function WolfBond_PregnancyLoop_ForceMonth(query, month, fatherQuery) return T.ForceMonth(query, month, fatherQuery) end
        function WolfBond_PregnancyLoop_AdvanceDays(query, days) return T.AdvanceDays(query, days) end
        function WolfBond_PregnancyLoop_ForceLabor(query, fatherQuery) return T.ForceLabor(query, fatherQuery) end
        function WolfBond_PregnancyLoop_Birth(query, fatherQuery) return T.Birth(query, fatherQuery) end
        function WolfBond_PregnancyLoop_ResetPregnancyOnly(query) return T.ResetPregnancyOnly(query) end
        
        -- Short aliases.
        WBPL_Help = WolfBond_PregnancyLoop_Help
        WBPL_Candidates = WolfBond_PregnancyLoop_Candidates
        WBPL_SetCarrier = WolfBond_PregnancyLoop_SetCarrier
        WBPL_ClearCarrier = WolfBond_PregnancyLoop_ClearCarrier
        WBPL_Status = WolfBond_PregnancyLoop_Status
        WBPL_ForceMonth = WolfBond_PregnancyLoop_ForceMonth
        WBPL_AdvanceDays = WolfBond_PregnancyLoop_AdvanceDays
        WBPL_ForceLabor = WolfBond_PregnancyLoop_ForceLabor
        WBPL_Birth = WolfBond_PregnancyLoop_Birth
        WBPL_ResetPregnancyOnly = WolfBond_PregnancyLoop_ResetPregnancyOnly
        
        println("loaded " .. tostring(T.version) .. " console helpers; run WolfBond_PregnancyLoop_Help()")
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 004: ZZZZ_30_WolfBond_FamilyPregnancyLoopTools.lua =====
-- ===== BEGIN ABSORBED SOURCE 005: ZZZZ_40_WolfBond_FamilyNewbornChildActuator.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond Family Newborn -> Child Profile Actuator
        -- WolfForge p8: bridges BabyCare newborn item -> WolfBondChildhood age-3 profile.
        --
        -- This is an actuator layer, not a second lifecycle brain.  It reads the p7
        -- Family Lifecycle Registry and calls WolfBondChildhood.ConvertBabyToChildProfile
        -- once per child when a newborn has been explicitly marked age-ready.
        --
        -- Safety:
        --   * no child IsoPlayer
        --   * no child actor spawn
        --   * no movement/pathing
        --   * no animation ownership
        --   * no combat
        --   * no automatic aging unless MarkReady has been called
        
        pcall(require, "WolfBondChildhood/WBC_BabyToChildHandoff")
        pcall(require, "WolfBondChildhood/WBC_DevelopmentProfile")
        
        WolfBond = WolfBond or {}
        WolfBond.FamilyNewbornChildActuator = WolfBond.FamilyNewbornChildActuator or {}
        
        local N = WolfBond.FamilyNewbornChildActuator
        N.version = "v1_10d18p8-newborn-to-child-profile-actuator"
        N.tick = N.tick or 0
        
        WolfBond.Config = WolfBond.Config or {}
        WolfBond.Config.familyNewbornChildActuatorEnabled = WolfBond.Config.familyNewbornChildActuatorEnabled ~= false
        WolfBond.Config.familyNewbornChildAutoConvertReady = WolfBond.Config.familyNewbornChildAutoConvertReady ~= false
        WolfBond.Config.familyNewbornChildTickInterval = WolfBond.Config.familyNewbornChildTickInterval or 300
        WolfBond.Config.familyNewbornChildDebug = WolfBond.Config.familyNewbornChildDebug == true
        WolfBond.Config.familyNewbornChildContext = WolfBond.Config.familyNewbornChildContext == true
        
        local function R()
            return WolfBond and WolfBond.FamilyLifecycleRegistry or nil
        end
        
        local function H()
            return WolfBondChildhood and WolfBondChildhood.BabyToChildHandoff or nil
        end
        
        local function log(msg)
            if WolfBond.Config and WolfBond.Config.familyNewbornChildDebug == true then
                print("[WolfBondFamilyNewbornChildActuator] " .. tostring(msg))
            end
        end
        
        local function println(msg)
            print("[WolfBondNewbornChildTools] " .. tostring(msg))
        end
        
        local function safe(label, fn, fallback)
            local ok, a, b, c = pcall(fn)
            if ok then
                if a == nil then return fallback end
                return a, b, c
            end
            print("[WolfBondFamilyNewbornChildActuator] safe failed " .. tostring(label) .. " err=" .. tostring(a))
            return fallback
        end
        
        local function lower(s)
            return string.lower(tostring(s or ""))
        end
        
        local function clampAge(age)
            age = tonumber(age) or 3
            if age < 3 then age = 3 end
            if age > 17 then age = 17 end
            return math.floor(age)
        end
        
        local function nowHours()
            local reg = R()
            if reg and reg.NowHours then return reg.NowHours() end
            if getGameTime then
                local gt = getGameTime()
                if gt and gt.getWorldAgeHours then
                    return safe("getWorldAgeHours", function() return gt:getWorldAgeHours() end, 0) or 0
                end
            end
            return 0
        end
        
        local function getModDataSafe(obj)
            if not obj or not obj.getModData then return nil end
            return safe("obj:getModData", function() return obj:getModData() end, nil)
        end
        
        function N.ActorName(actor)
            local reg = R()
            if reg and reg.ActorName then return tostring(reg.ActorName(actor)) end
            if actor and actor.getDescriptor then
                local desc = safe("actor:getDescriptor", function() return actor:getDescriptor() end, nil)
                if desc then
                    local fn = desc.getForename and safe("desc:getForename", function() return desc:getForename() end, nil) or nil
                    local ln = desc.getSurname and safe("desc:getSurname", function() return desc:getSurname() end, nil) or nil
                    local combined = tostring(fn or "") .. ((ln and tostring(ln) ~= "") and (" " .. tostring(ln)) or "")
                    combined = combined:gsub("^%s+", ""):gsub("%s+$", "")
                    if combined ~= "" then return combined end
                end
            end
            return tostring(actor)
        end
        
        function N.GetActors()
            local reg = R()
            if reg and reg.GetFamilyActors then
                local list = reg.GetFamilyActors()
                if type(list) == "table" and #list > 0 then return list end
            end
        
            local out = {}
            if getPlayer then
                local p = getPlayer()
                if p then table.insert(out, { actor = p, role = "player", partner = nil }) end
            end
            return out
        end
        
        function N.ResolveActor(query)
            if type(query) == "table" and query.getModData then return query end
        
            local actors = N.GetActors()
            if query == nil or query == "" then
                return actors[1] and actors[1].actor or (getPlayer and getPlayer() or nil)
            end
        
            if type(query) == "number" then
                return actors[query] and actors[query].actor or nil
            end
        
            local q = lower(query)
            if q == "player" and getPlayer then return getPlayer() end
            if q == "spousea" or q == "a" or q == "1" then return actors[1] and actors[1].actor or nil end
            if q == "spouseb" or q == "b" or q == "2" then return actors[2] and actors[2].actor or nil end
        
            for _, rec in ipairs(actors) do
                local n = lower(N.ActorName(rec.actor))
                if string.find(n, q, 1, true) then return rec.actor end
            end
        
            return nil
        end
        
        function N.ResolvePartner(actor)
            local reg = R()
            if reg and reg.GetPartnerFor then return reg.GetPartnerFor(actor) end
            for _, rec in ipairs(N.GetActors()) do
                if rec.actor == actor then return rec.partner end
            end
            return nil
        end
        
        local function preserveChildPhase(reg, actor)
            if not reg or not actor or not reg.Ensure then return nil end
            local life = reg.Ensure(actor)
            if life and life.childProfileCreated == true then
                life.currentPhase = "child"
                life.laborPending = false
                life.lastPregnancyStage = "child"
                life.lastPregnancyProgress = 1.0
                life.childActorCreated = life.childActorCreated == true
                life.pendingChildActor = life.childActorCreated ~= true
                life.birthLock = true
            end
            return life
        end
        
        function N.PatchRegistryBabyCounter()
            local reg = R()
            if not reg or reg._p8NewbornChildCounterPatch == true then return false end
            if not reg.IsLifecycleBabyItem then return false end
        
            local original = reg.IsLifecycleBabyItem
            reg.IsLifecycleBabyItem = function(item)
                local handoff = H()
                if handoff and handoff.IsRetiredBabyCarrier and handoff.IsRetiredBabyCarrier(item) == true then
                    return false
                end
        
                local md = getModDataSafe(item)
                if md then
                    if md.WolfBondChildhoodRecordRole == "retired_baby_carrier" then return false end
                    if md.WolfBondChildhoodRetiredBabyCarrier == true then return false end
                    if md.WolfBondBabyCare and md.WolfBondBabyCare.retiredByChildhood == true then return false end
                    local rec = md.WolfBondChildhood
                    if rec then
                        if rec.physicalBabyRetired == true or rec.convertedToProfile == true or rec.childProfileCreated == true then return false end
                        if (tonumber(rec.ageYears or rec.debugAgeYears) or 0) >= 3 then return false end
                    end
                end
        
                return original(item)
            end
        
            if reg.SetPregnancyPostpartum and not reg._p8SetPregnancyPostpartumWrapped then
                local originalSetPregnancyPostpartum = reg.SetPregnancyPostpartum
                reg._p8OriginalSetPregnancyPostpartum = originalSetPregnancyPostpartum
                reg.SetPregnancyPostpartum = function(actor, source)
                    local result = originalSetPregnancyPostpartum(actor, source)
                    preserveChildPhase(reg, actor)
                    return result
                end
                reg._p8SetPregnancyPostpartumWrapped = true
            end
        
            if reg.SyncPregnancyFromHub and not reg._p8SyncPregnancyFromHubWrapped then
                local originalSyncPregnancyFromHub = reg.SyncPregnancyFromHub
                reg._p8OriginalSyncPregnancyFromHub = originalSyncPregnancyFromHub
                reg.SyncPregnancyFromHub = function(actor, block)
                    local life = originalSyncPregnancyFromHub(actor, block)
                    preserveChildPhase(reg, actor)
                    return life
                end
                reg._p8SyncPregnancyFromHubWrapped = true
            end
        
            if reg.ConfirmExistingBaby and not reg._p8ConfirmExistingBabyWrapped then
                local originalConfirmExistingBaby = reg.ConfirmExistingBaby
                reg._p8OriginalConfirmExistingBaby = originalConfirmExistingBaby
                reg.ConfirmExistingBaby = function(actor, source)
                    local existingLife = reg.Ensure and reg.Ensure(actor) or nil
                    if existingLife and existingLife.childProfileCreated == true then
                        preserveChildPhase(reg, actor)
                        local count = reg.CountBabyItems and reg.CountBabyItems(actor) or 0
                        return true, count
                    end
                    local a, b = originalConfirmExistingBaby(actor, source)
                    preserveChildPhase(reg, actor)
                    return a, b
                end
                reg._p8ConfirmExistingBabyWrapped = true
            end
        
            reg._p8NewbornChildCounterPatch = true
            log("patched lifecycle registry for retired age-3 carriers and child phase preservation")
            return true
        end
        
        local function getFirstNewborn(actor)
            local handoff = H()
            if not handoff then return nil, "handoff missing" end
        
            local babies = handoff.FindNewborns(actor)
            if not babies or #babies <= 0 then return nil, "no newborn items" end
            return babies[1], babies
        end
        
        local function getFirstReadyNewborn(actor)
            local handoff = H()
            if not handoff then return nil, "handoff missing" end
        
            local babies = handoff.FindAgeReadyNewborns(actor)
            if not babies or #babies <= 0 then return nil, "no age-ready newborn items" end
            return babies[1], babies
        end
        
        function N.MarkLifecycleChildProfile(actor, profile, record, source)
            local reg = R()
            if not reg then return false, "registry missing" end
            local life = reg.Ensure and reg.Ensure(actor) or nil
            if not life then return false, "lifecycle missing" end
        
            if record and record.childId then life.childId = record.childId end
            if not life.childId and profile and WolfBondChildhood and WolfBondChildhood.GetRecord then
                local prec = WolfBondChildhood.GetRecord(profile)
                if prec and prec.childId then life.childId = prec.childId end
            end
        
            life.currentPhase = "child"
            life.birthCompleted = true
            life.babyCreated = true
            life.childProfileCreated = true
            life.childProfileCreatedWorldAgeHours = life.childProfileCreatedWorldAgeHours or nowHours()
            life.childActorCreated = false
            life.pendingChildActor = false
            life.newbornChildHandoffVersion = N.version
            life.newbornChildHandoffSource = tostring(source or "p8_newborn_child_handoff")
            life.lastUpdatedWorldAgeHours = nowHours()
        
            if profile then
                local pmd = getModDataSafe(profile)
                if pmd then
                    pmd.WolfBondFamilyLifecycle = pmd.WolfBondFamilyLifecycle or {}
                    pmd.WolfBondFamilyLifecycle.childId = life.childId
                    pmd.WolfBondFamilyLifecycle.childProfileCreated = true
                    pmd.WolfBondFamilyLifecycle.childActorCreated = false
                    pmd.WolfBondFamilyLifecycle.currentPhase = "child"
                    pmd.WolfBondFamilyLifecycle.version = N.version
                end
            end
        
            if reg.AppendEvent then
                reg.AppendEvent(actor, "child_profile_created", tostring(life.childId or "unknown") .. " source=" .. tostring(source or "p8"))
            end
            return true, life
        end
        
        function N.TryConvertActor(actor, source, forcedAge)
            if not (WolfBond.Config and WolfBond.Config.familyNewbornChildActuatorEnabled == true) then
                return false, "disabled"
            end
        
            N.PatchRegistryBabyCounter()
        
            local reg = R()
            local handoff = H()
            if not reg then return false, "registry missing" end
            if not handoff then return false, "handoff missing" end
            if not actor then return false, "missing actor" end
        
            local life = reg.Ensure and reg.Ensure(actor) or nil
            if not life then return false, "lifecycle missing" end
            if life.childProfileCreated == true then
                life.currentPhase = life.currentPhase == "newborn" and "child" or life.currentPhase
                life.childActorCreated = life.childActorCreated == true
                return false, "already has child profile"
            end
        
            local baby, babies = getFirstReadyNewborn(actor)
            local count = 0
            if reg.CountBabyItems then
                count = reg.CountBabyItems(actor) or 0
            end
            if count <= 0 and not baby then
                return false, "no registered newborn"
            end
        
            if not (life.birthCompleted == true and life.babyCreated == true) then
                return false, "birth not finalized"
            end
        
            if not baby then
                return false, "newborn not age-ready"
            end
        
            local ready, targetAge = handoff.GetReadyInfo(baby)
            forcedAge = clampAge(forcedAge or targetAge or 3)
        
            local partner = N.ResolvePartner(actor)
            local profile, record, result = handoff.ConvertBabyToChildProfile(actor, baby, forcedAge, {
                source = tostring(source or "p8_newborn_child_actuator"),
                partner = partner,
                life = life,
            })
        
            if not profile then
                return false, result or "conversion failed"
            end
        
            N.MarkLifecycleChildProfile(actor, profile, record, source or "p8_newborn_child_actuator")
            N.PatchRegistryBabyCounter()
            return true, result or "converted", profile, record
        end
        
        function N.Update(source)
            if not (WolfBond.Config and WolfBond.Config.familyNewbornChildActuatorEnabled == true) then return false, "disabled" end
            if not (WolfBond.Config and WolfBond.Config.familyNewbornChildAutoConvertReady == true) then return false, "auto convert disabled" end
        
            N.PatchRegistryBabyCounter()
        
            local reg = R()
            if not reg then return false, "registry missing" end
            if WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.Update then
                safe("FamilyStateHub.Update", function() return WolfBond.FamilyStateHub.Update("NewbornChildActuator:" .. tostring(source or "update")) end, nil)
            end
        
            local actors = reg.GetFamilyActors and reg.GetFamilyActors() or N.GetActors()
            if not actors or #actors <= 0 then return false, "no family actors" end
        
            local converted = 0
            local checked = 0
            for _, rec in ipairs(actors) do
                local actor = rec.actor
                checked = checked + 1
                if reg.ConfirmExistingBaby then
                    safe("Registry.ConfirmExistingBaby", function() return reg.ConfirmExistingBaby(actor, "p8_newborn_child_update") end, nil)
                end
                local ok, result = N.TryConvertActor(actor, source or "tick", nil)
                if ok == true then
                    converted = converted + 1
                    log("converted actor=" .. tostring(N.ActorName(actor)) .. " result=" .. tostring(result))
                end
            end
        
            return converted > 0, "checked=" .. tostring(checked) .. " converted=" .. tostring(converted)
        end
        
        function N.OnMinute()
            if not (WolfBond.Config and WolfBond.Config.familyNewbornChildActuatorEnabled == true) then return end
            N.Update("EveryOneMinute")
        end
        
        function N.Install()
            N.PatchRegistryBabyCounter()
            if Events and Events.EveryOneMinute and not N._minuteInstalled then
                N._minuteInstalled = true
                Events.EveryOneMinute.Add(N.OnMinute)
                log("EveryOneMinute installed")
            end
        end
        
        function N.PrintCandidates()
            println("===== Newborn -> Child Profile Candidates " .. tostring(N.version) .. " =====")
            local actors = N.GetActors()
            if #actors == 0 then
                println("no family actors found")
                return false
            end
        
            local reg = R()
            local handoff = H()
            for i, rec in ipairs(actors) do
                local actor = rec.actor
                local babyCount = reg and reg.CountBabyItems and reg.CountBabyItems(actor) or 0
                local newborns = handoff and handoff.FindNewborns and handoff.FindNewborns(actor) or {}
                local ready = handoff and handoff.FindAgeReadyNewborns and handoff.FindAgeReadyNewborns(actor) or {}
                local life = reg and reg.Ensure and reg.Ensure(actor) or nil
                println("[" .. tostring(i) .. "] role=" .. tostring(rec.role)
                    .. " name=" .. tostring(N.ActorName(actor))
                    .. " phase=" .. tostring(life and life.currentPhase)
                    .. " birthCompleted=" .. tostring(life and life.birthCompleted)
                    .. " babyCreated=" .. tostring(life and life.babyCreated)
                    .. " babyItems=" .. tostring(babyCount)
                    .. " newborns=" .. tostring(#newborns)
                    .. " ready=" .. tostring(#ready)
                    .. " childProfileCreated=" .. tostring(life and life.childProfileCreated)
                    .. " childActorCreated=" .. tostring(life and life.childActorCreated))
            end
            return true
        end
        
        function N.Status(query)
            local actor = N.ResolveActor(query)
            if not actor then
                println("Status failed: actor not found query=" .. tostring(query))
                N.PrintCandidates()
                return false, "actor not found"
            end
        
            N.PatchRegistryBabyCounter()
        
            local reg = R()
            local handoff = H()
            println("status target=" .. tostring(N.ActorName(actor)))
        
            if reg and reg.PrintActorLifecycle then reg.PrintActorLifecycle(actor) end
        
            local newborns = handoff and handoff.FindNewborns and handoff.FindNewborns(actor) or {}
            local ready = handoff and handoff.FindAgeReadyNewborns and handoff.FindAgeReadyNewborns(actor) or {}
            println("newbornItems=" .. tostring(#newborns) .. " ageReadyNewborns=" .. tostring(#ready))
        
            for i, item in ipairs(newborns) do
                local md = getModDataSafe(item) or {}
                local rec = WolfBondChildhood and WolfBondChildhood.GetRecord and WolfBondChildhood.GetRecord(item) or nil
                local rdy, age = handoff.GetReadyInfo(item)
                println("newborn[" .. tostring(i) .. "] type=" .. tostring(handoff.GetFullType(item))
                    .. " ready=" .. tostring(rdy)
                    .. " targetAge=" .. tostring(age)
                    .. " role=" .. tostring(md.WolfBondChildhoodRecordRole)
                    .. " childId=" .. tostring(rec and rec.childId)
                    .. " ageYears=" .. tostring(rec and rec.ageYears)
                    .. " convertedToProfile=" .. tostring(rec and rec.convertedToProfile))
            end
        
            local life = reg and reg.Ensure and reg.Ensure(actor) or nil
            if life and life.childId and WolfBondChildhood and WolfBondChildhood.FindChildProfileById then
                local profile, rec = WolfBondChildhood.FindChildProfileById(actor, life.childId)
                println("childProfile childId=" .. tostring(life.childId)
                    .. " exists=" .. tostring(profile ~= nil)
                    .. " ageYears=" .. tostring(rec and rec.ageYears)
                    .. " stage=" .. tostring(rec and rec.stage)
                    .. " childActorCreated=" .. tostring(rec and rec.childActorCreated))
                if rec and WolfBondChildhood.GetDevelopmentProfileSummary then
                    println(tostring(WolfBondChildhood.GetDevelopmentProfileSummary(rec)))
                end
            end
        
            return true, actor
        end
        
        function N.MarkReady(query, ageYears)
            local actor = N.ResolveActor(query)
            if not actor then
                println("MarkReady failed: actor not found query=" .. tostring(query))
                N.PrintCandidates()
                return false, "actor not found"
            end
        
            N.PatchRegistryBabyCounter()
        
            local reg = R()
            local handoff = H()
            if not handoff then return false, "handoff missing" end
        
            if reg and reg.ConfirmExistingBaby then
                safe("Registry.ConfirmExistingBaby", function() return reg.ConfirmExistingBaby(actor, "p8_mark_ready") end, nil)
            end
        
            local baby = getFirstNewborn(actor)
            if not baby then
                println("MarkReady failed: no active newborn item found for " .. tostring(N.ActorName(actor)))
                return false, "no newborn"
            end
        
            ageYears = clampAge(ageYears or 3)
            local ok, result = handoff.MarkAgeReady(actor, baby, ageYears, { source = "p8_manual_mark_ready" })
            println("mark ready target=" .. tostring(N.ActorName(actor)) .. " ok=" .. tostring(ok) .. " targetAge=" .. tostring(ageYears) .. " result=" .. tostring(result))
            N.Status(actor)
            return ok, result
        end
        
        function N.Convert(query, ageYears)
            local actor = N.ResolveActor(query)
            if not actor then
                println("Convert failed: actor not found query=" .. tostring(query))
                N.PrintCandidates()
                return false, "actor not found"
            end
        
            ageYears = clampAge(ageYears or 3)
        
            -- Convert is still explicit/manual.  If the newborn was not marked ready,
            -- this call marks it ready first so a one-line console test is possible.
            local handoff = H()
            local baby = getFirstReadyNewborn(actor)
            if not baby and handoff then
                local first = getFirstNewborn(actor)
                if first then
                    handoff.MarkAgeReady(actor, first, ageYears, { source = "p8_manual_convert_autoready" })
                end
            end
        
            local ok, result, profile, record = N.TryConvertActor(actor, "p8_manual_convert", ageYears)
            println("convert target=" .. tostring(N.ActorName(actor)) .. " ok=" .. tostring(ok) .. " result=" .. tostring(result)
                .. " childId=" .. tostring(record and record.childId)
                .. " profile=" .. tostring(profile ~= nil))
            N.Status(actor)
            return ok, result, profile, record
        end
        
        function N.Help()
            println("===== p8 newborn -> child profile console helpers =====")
            println("WolfBond_NewbornChild_Candidates()")
            println("WolfBond_NewbornChild_Status(\"Brook\")")
            println("WolfBond_NewbornChild_MarkReady(\"Brook\", 3)   -- marks the single newborn age-ready")
            println("WolfBond_NewbornChild_Convert(\"Brook\", 3)     -- creates/reuses one child profile; no actor spawn")
            println("WolfBond_NewbornChild_Update()                 -- runs age-ready actuator pass")
            println("Expected after conversion: phase=child, childProfileCreated=true, childActorCreated=false")
            return true
        end
        
        -- Friendly global aliases for the in-game Lua console.
        function WolfBond_NewbornChild_Help() return N.Help() end
        function WolfBond_NewbornChild_Candidates() return N.PrintCandidates() end
        function WolfBond_NewbornChild_Status(query) return N.Status(query) end
        function WolfBond_NewbornChild_MarkReady(query, ageYears) return N.MarkReady(query, ageYears) end
        function WolfBond_NewbornChild_Convert(query, ageYears) return N.Convert(query, ageYears) end
        function WolfBond_NewbornChild_Update() return N.Update("manual_update") end
        
        -- Short aliases.
        WBNC_Help = WolfBond_NewbornChild_Help
        WBNC_Candidates = WolfBond_NewbornChild_Candidates
        WBNC_Status = WolfBond_NewbornChild_Status
        WBNC_MarkReady = WolfBond_NewbornChild_MarkReady
        WBNC_Convert = WolfBond_NewbornChild_Convert
        WBNC_Update = WolfBond_NewbornChild_Update
        
        N.Install()
        
        print("[WolfBondFamilyNewbornChildActuator] loaded " .. tostring(N.version) .. " childActor=false autoOnlyWhenReady=true")
        return N
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 005: ZZZZ_40_WolfBond_FamilyNewbornChildActuator.lua =====
-- ===== BEGIN ABSORBED SOURCE 031: ZZZZ_99_WolfBond_FamilyLifecycleActuatorBoot.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond Family Lifecycle Actuator Boot
        -- p7 additive coordinator around the existing read-only Family State Hub.
        
        WolfBond = WolfBond or {}
        WolfBond.FamilyLifecycleActuators = WolfBond.FamilyLifecycleActuators or {}
        
        local A = WolfBond.FamilyLifecycleActuators
        A.version = "v1_10d18p7d-family-state-hub-pregnancy-loop-complete"
        A.tick = A.tick or 0
        
        local function R()
            return WolfBond and WolfBond.FamilyLifecycleRegistry or nil
        end
        
        local function Morph()
            return WolfBond and WolfBond.FamilyPregnancyMorphActuator or nil
        end
        
        local function Birth()
            return WolfBond and WolfBond.FamilyBirthActuator or nil
        end
        
        local function log(msg)
            if WolfBond.Config and WolfBond.Config.familyLifecycleDebug == true then
                print("[WolfBondFamilyLifecycleActuators] " .. tostring(msg))
            end
        end
        
        function A.Update(source)
            if not (WolfBond.Config and WolfBond.Config.familyLifecycleActuatorsEnabled == true) then return false, "disabled" end
        
            local reg = R()
            if not reg then return false, "registry missing" end
        
            local birth = Birth()
            if birth and birth.InstallGuards then birth.InstallGuards() end
        
            if WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.Update then
                reg.Safe("FamilyStateHub.Update", function() return WolfBond.FamilyStateHub.Update("LifecycleActuators:" .. tostring(source or "update")) end, nil)
            end
        
            local actors = reg.GetFamilyActors()
            if #actors == 0 then return false, "no family actors" end
        
            local morph = Morph()
            for _, rec in ipairs(actors) do
                local actor = rec.actor
                local block = reg.GetActorHubSnapshot(actor)
                if block then
                    reg.SyncPregnancyFromHub(actor, block)
                    if morph and morph.SyncActor then morph.SyncActor(actor, block) end
                    if birth and birth.SyncActor then birth.SyncActor(actor, block) end
                end
            end
        
            log("updated source=" .. tostring(source or "update") .. " actors=" .. tostring(#actors))
            return true, "updated"
        end
        
        function A.OnTick()
            if not (WolfBond.Config and WolfBond.Config.familyLifecycleActuatorsEnabled == true) then return end
            A.tick = (A.tick or 0) + 1
            if A.tick < (WolfBond.Config.familyLifecycleTickInterval or 300) then return end
            A.tick = 0
            A.Update("OnTick")
        end
        
        function A.OnGameStart()
            A.tick = 0
            A.Update("OnGameStart")
        end
        
        if Events and Events.EveryOneMinute and not A._onTickRegistered then
            Events.EveryOneMinute.Add(A.OnTick)
            A._onTickRegistered = true
        end
        
        if Events and Events.OnGameStart and not A._onGameStartRegistered then
            Events.OnGameStart.Add(A.OnGameStart)
            A._onGameStartRegistered = true
        end
        
        print("[WolfBondFamilyLifecycleActuators] loaded " .. tostring(A.version) .. " childActor=false autoBirth=" .. tostring(WolfBond.Config.familyLifecycleAutoBirthFromHub))
        return A
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 031: ZZZZ_99_WolfBond_FamilyLifecycleActuatorBoot.lua =====
-- ===== BEGIN ABSORBED SOURCE 032: ZZZZ_WolfBond_PetNames.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- TDDUP / WolfBond pet-name dialogue resolver
        -- 0.1.31: five-slot editor for both directions. Stores names in the active
        -- WolfBond pair addressBook so chatter, command wheel, and need dialogue share one vocabulary.
        
        pcall(require, "ISUI/ISCollapsableWindow")
        pcall(require, "ISUI/ISTextEntryBox")
        pcall(require, "ISUI/ISButton")
        pcall(require, "WolfBond/WolfBond_BondIdentity")
        pcall(require, "WolfBond/WolfBond_AddressBook")
        pcall(require, "WolfBond/WolfBond_PairedDialogue")
        
        WolfBond = WolfBond or {}
        WolfBond.PetNames = WolfBond.PetNames or {}
        WolfBond.PetNames.version = "v1.1.16-phaseB-sandbox-precedence-role-stable-addresses"
        
        local PetNames = WolfBond.PetNames
        PetNames.clientOverrideSlots = PetNames.clientOverrideSlots or {}
        local MAX_NAMES = 5
        
        local PRESETS = {
            -- v28bi: pet names are sandbox-only. Built-in presets intentionally do not
            -- inject love/baby/sugar/sweet pea/etc. into dialogue.
            tender = { label = "Sandbox names only", toSpouse = {}, toPlayer = {} },
            southern = { label = "Sandbox names only", toSpouse = {}, toPlayer = {} },
            playful = { label = "Sandbox names only", toSpouse = {}, toPlayer = {} },
            simple = { label = "First names only", toSpouse = {}, toPlayer = {} },
            reset = { label = "First names only", toSpouse = {}, toPlayer = {} },
        }
        
        local function safe(label, fn, fallback)
            local ok, result = pcall(fn)
            if ok then return result end
            print("[WolfBondPetNames] " .. tostring(label) .. " failed: " .. tostring(result))
            return fallback
        end
        
        local function firstName(fullName)
            fullName = tostring(fullName or "spouse")
            local first = fullName:match("^%s*([^%s]+)")
            if first and first ~= "" then return first end
            return fullName
        end
        
        local function trim(value)
            value = tostring(value or "")
            value = value:gsub("[\r\n\t]", " ")
            value = value:gsub("^%s+", ""):gsub("%s+$", "")
            value = value:gsub("%s%s+", " ")
            return value
        end
        
        local function copyList(list, maxCount)
            local out = {}
            local limit = maxCount or MAX_NAMES
            if type(list) == "table" then
                for i = 1, #list do
                    local value = trim(list[i])
                    if value ~= "" then
                        out[#out + 1] = value
                        if #out >= limit then break end
                    end
                end
            end
            return out
        end
        
        local function splitNames(text)
            local out = {}
            text = tostring(text or "")
            for part in text:gmatch("[^,]+") do
                local value = trim(part)
                if value ~= "" then
                    out[#out + 1] = value
                    if #out >= MAX_NAMES then break end
                end
            end
            return out
        end
        
        local function padFive(list)
            local out = copyList(list, MAX_NAMES)
            while #out < MAX_NAMES do out[#out + 1] = "" end
            return out
        end
        
        local function choose(list, fallback)
            if type(list) ~= "table" or #list == 0 then return tostring(fallback or "spouse") end
            local idx = 1
            if ZombRand then
                local ok, value = pcall(function() return ZombRand(#list) end)
                if ok and type(value) == "number" then idx = math.floor(value) + 1 end
            else
                idx = math.random(1, #list)
            end
            if idx < 1 then idx = 1 end
            if idx > #list then idx = #list end
            return tostring(list[idx] or fallback or "spouse")
        end
        
        local function getPlayerObj(playerIndex)
            return (getSpecificPlayer and getSpecificPlayer(playerIndex or 0)) or (getPlayer and getPlayer()) or nil
        end
        
        local function getCharacterKey(character)
            if WolfBond and WolfBond.getCharacterKey then
                return safe("getCharacterKey", function() return WolfBond.getCharacterKey(character) end, nil)
            end
            if character and character.getUsername then
                local v = safe("getUsername", function() return character:getUsername() end, nil)
                if v then return tostring(v) end
            end
            if character and character.getDescriptor then
                local d = safe("getDescriptor", function() return character:getDescriptor() end, nil)
                if d and d.getForename and d.getSurname then
                    return tostring(safe("forename", function() return d:getForename() end, "") or "") .. "|" .. tostring(safe("surname", function() return d:getSurname() end, "") or "")
                end
            end
            return nil
        end
        
        local function getDisplayName(character)
            if WolfBond and WolfBond.getDisplayName then
                return safe("getDisplayName", function() return WolfBond.getDisplayName(character) end, "spouse")
            end
            if character and character.getFullName then
                local v = safe("getFullName", function() return character:getFullName() end, nil)
                if v and tostring(v) ~= "" then return tostring(v) end
            end
            if character and character.getDescriptor then
                local d = safe("getDescriptor", function() return character:getDescriptor() end, nil)
                if d then
                    local f = d.getForename and safe("forename", function() return d:getForename() end, nil) or nil
                    local l = d.getSurname and safe("surname", function() return d:getSurname() end, nil) or nil
                    local full = tostring(f or "") .. ((f and l) and " " or "") .. tostring(l or "")
                    if full ~= "" then return full end
                end
            end
            return "spouse"
        end
        
        local function roleForCharacter(pairRecord, character)
            if not pairRecord or not character then return nil end
            if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getIdentity then
                local identity = safe("getIdentity", function() return WolfBond.BondIdentity.getIdentity(character) end, nil)
                if identity and tostring(identity.pairId or "") == tostring(pairRecord.pairId or "") and identity.role then
                    return tostring(identity.role)
                end
            end
            local key = getCharacterKey(character)
            if key and tostring(key) == tostring(pairRecord.spouseAKey) then return "spouseA" end
            if key and tostring(key) == tostring(pairRecord.spouseBKey) then return "spouseB" end
            return nil
        end
        
        local function oppositeRole(role)
            if role == "spouseB" or role == "B" then return "spouseA" end
            return "spouseB"
        end
        
        
        local function sandboxTable()
            if not SandboxVars then return nil end
            return SandboxVars.TDDUP
                or SandboxVars.TDDUPMarriageCompanion
                or SandboxVars.TillDeathDoUsPart
                or SandboxVars.WolfBond
        end
        
        local function sandboxBool(value, fallback)
            if value == nil then return fallback end
            if value == true or value == 1 or value == "1" then return true end
            if value == false or value == 0 or value == "0" then return false end
            local s = string.lower(tostring(value or ""))
            if s == "true" or s == "yes" or s == "on" or s == "enabled" then return true end
            if s == "false" or s == "no" or s == "off" or s == "disabled" then return false end
            return fallback
        end
        
        local function sandboxForceCapitalization()
            -- v28bk: capitalization is not user-configurable anymore.
            -- Lowercase pet names are always title-cased at sentence starts while saved slot text remains unchanged.
            return true
        end
        
        local function isLegacyDefaultPetNameText(value)
            -- v28bg: earlier sandbox defaults used a comma string and Build 42 could keep
            -- a broken startup value such as '"love'. Treat those legacy defaults as blank.
            local raw = tostring(value or "")
            local compact = string.lower(raw)
            compact = compact:gsub("[\"']", "")
            compact = compact:gsub("%s+", "")
            if compact == "" or compact == "nil" then return true end
            if raw:sub(1, 1) == "\"" and compact:find("^love") then return true end
            if compact == "love,mylove,sweetheart,darling,honey" then return true end
            return false
        end
        
        local function sandboxNameText(key)
            local sv = sandboxTable()
            local value = sv and sv[key] or nil
            if value == nil and SandboxVars then value = SandboxVars["TDDUP" .. tostring(key)] end
            value = tostring(value or "")
            if isLegacyDefaultPetNameText(value) then return "" end
            value = value:gsub("[\r\n\t]", " ")
            value = value:gsub('^%s*"', ""):gsub('"%s*$', "")
            value = value:gsub("^%s+", ""):gsub("%s+$", "")
            if value == "" or value == "nil" then return "" end
            return value
        end
        
        local function sandboxSlotText(key)
            key = tostring(key or "")
            if PetNames.clientOverrideSlots and PetNames.clientOverrideSlots[key] ~= nil then
                local override = tostring(PetNames.clientOverrideSlots[key] or "")
                override = override:gsub("[\r\n\t]", " ")
                override = override:gsub('^%s*"', ""):gsub('"%s*$', "")
                override = override:gsub("^%s+", ""):gsub("%s+$", "")
                if override == "nil" then override = "" end
                return override
            end
            local sv = sandboxTable()
            local value = sv and sv[key] or nil
            if value == nil and SandboxVars then value = SandboxVars["TDDUP" .. tostring(key)] end
            value = tostring(value or "")
            if isLegacyDefaultPetNameText(value) then return "" end
            value = value:gsub("[\r\n\t]", " ")
            value = value:gsub('^%s*"', ""):gsub('"%s*$', "")
            value = value:gsub("^%s+", ""):gsub("%s+$", "")
            if value == "" or value == "nil" then return "" end
            return value
        end
        
        local function sandboxSlotNames(prefix)
            local out = {}
            for i = 1, MAX_NAMES do
                local value = trim(sandboxSlotText(tostring(prefix) .. tostring(i)))
                if value ~= "" then
                    out[#out + 1] = value
                end
            end
            return out
        end
        
        local function nonEmptyNames(list)
            local out = {}
            if type(list) == "table" then
                for i = 1, #list do
                    local value = trim(list[i])
                    if value ~= "" then out[#out + 1] = value end
                end
            end
            return out
        end
        
        local function sandboxDefaultsForRole(pairRecord, speakerRole)
            -- Direct Control swaps player 0 to the spouse. Anchor address
            -- directions to the original player, not the active local slot.
            local playerObj = getPlayerObj(0)
            local dc = WolfBond and WolfBond.DirectControl or nil
            if dc and dc.active == true and dc.originalPlayer then
                playerObj = dc.originalPlayer
            end
            local playerRole = pairRecord and roleForCharacter(pairRecord, playerObj) or "spouseA"
            local playerSpeaking = tostring(speakerRole or "") == tostring(playerRole or "")
        
            -- v28bh: launch-time pet names are exposed as ten readable Sandbox fields:
            --   PlayerToSpousePetName1..5 = names the player may call the spouse.
            --   SpouseToPlayerPetName1..5 = names the spouse may call the player.
            local list = sandboxSlotNames(playerSpeaking and "PlayerToSpousePetName" or "SpouseToPlayerPetName")
            if #list > 0 then return nonEmptyNames(list) end
        
            -- Backward compatibility only: old comma-string fields are still read if a
            -- save/server already used them. Broken legacy defaults such as '"love' are
            -- sanitized to blank by sandboxNameText().
            local legacyKey = playerSpeaking and "PlayerToSpousePetNames" or "SpouseToPlayerPetNames"
            list = splitNames(sandboxNameText(legacyKey))
            return nonEmptyNames(list)
        end
        
        local function escapePattern(text)
            text = tostring(text or "")
            return (text:gsub("([^%w])", "%%%1"))
        end
        
        local function capitalizeFirstLetter(text)
            text = tostring(text or "")
            return (text:gsub("(%a)", function(c) return string.upper(c) end, 1))
        end
        
        local function uniqueNames(list)
            local out, seen = {}, {}
            if type(list) == "table" then
                for i = 1, #list do
                    local value = trim(list[i])
                    local key = string.lower(value)
                    if value ~= "" and seen[key] ~= true then
                        seen[key] = true
                        out[#out + 1] = value
                    end
                end
            end
            table.sort(out, function(a, b) return #a > #b end)
            return out
        end
        
        local function getPairForCharacter(character)
            if WolfBond and WolfBond.BondIdentity then
                local identity = WolfBond.BondIdentity.getIdentity and safe("identity", function() return WolfBond.BondIdentity.getIdentity(character) end, nil) or nil
                if identity and identity.pairId and WolfBond.BondIdentity.findPairRecord then
                    local pair = safe("findPairRecord", function() return WolfBond.BondIdentity.findPairRecord(identity.pairId) end, nil)
                    if pair then return pair end
                end
                if WolfBond.BondIdentity.getActivePairRecord then
                    local pair = safe("activePair", function() return WolfBond.BondIdentity.getActivePairRecord() end, nil)
                    if pair then return pair end
                end
            end
            return nil
        end
        
        local function ensureBook(pairRecord)
            if not pairRecord then return nil end
            if WolfBond and WolfBond.AddressBook and WolfBond.AddressBook.ensureForPair then
                return safe("ensureAddressBook", function() return WolfBond.AddressBook.ensureForPair(pairRecord) end, nil)
            end
            pairRecord.addressBook = pairRecord.addressBook or {}
            pairRecord.addressBook.spouseA = pairRecord.addressBook.spouseA or {}
            pairRecord.addressBook.spouseB = pairRecord.addressBook.spouseB or {}
            return pairRecord.addressBook
        end
        
        local function getEntry(pairRecord, speakerRole)
            local book = ensureBook(pairRecord)
            if not book then return nil end
            if speakerRole == "spouseB" or speakerRole == "B" then
                book.spouseB = book.spouseB or {}
                return book.spouseB
            end
            book.spouseA = book.spouseA or {}
            return book.spouseA
        end
        
        local function effectiveNames(pairRecord, speakerRole)
            local entry = getEntry(pairRecord, speakerRole)
            if type(entry) ~= "table" then return padFive({}) end

            -- Phase B: live Sandbox/Phase-A slots outrank cached old pair names.
            local configured = sandboxDefaultsForRole(pairRecord, speakerRole)
            if #configured > 0 then
                -- Active-pair mirror, preserving the historical userPetNames on disk.
                entry.activeConfiguredPetNames = copyList(configured)
                return padFive(configured)
            end
            entry.activeConfiguredPetNames = nil

            local custom = copyList(entry.userPetNames or entry.customPetNames or {})
            if #custom > 0 then return padFive(custom) end
            -- No hidden legacy hardcoded pet-name presets.
            return padFive({ entry.targetFirstName or "spouse" })
        end

        local function normalizeEntryAfterEdit(pairRecord, speakerRole)
            if WolfBond and WolfBond.AddressBook and WolfBond.AddressBook.ensureForPair then
                safe("normalizeAddressBook", function() WolfBond.AddressBook.ensureForPair(pairRecord) end)
            end
            local entry = getEntry(pairRecord, speakerRole)
            if type(entry) ~= "table" then return end
            local names = copyList(entry.userPetNames or entry.customPetNames)
            if #names > 0 then
                entry.userPetNames = names
                entry.customPetNames = names
                entry.partnerNames = copyList(names)
                entry.defaultCategory = "user_custom"
                entry.pools = entry.pools or {}
                entry.pools.user_custom = copyList(names)
            else
                entry.userPetNames = nil
                entry.customPetNames = nil
                entry.defaultCategory = nil
            end
        end
        
        function PetNames.getNames(pairRecord, speakerRole)
            local entry = getEntry(pairRecord, speakerRole)
            if not entry then return {} end
            -- Editor/status should show the same names dialogue actually uses.
            local configured = sandboxDefaultsForRole(pairRecord, speakerRole)
            if #configured > 0 then return copyList(configured) end
            return copyList(entry.userPetNames or entry.customPetNames or {})
        end

        function PetNames.getConfiguredNames(pairRecord, speakerRole)
            return copyList(sandboxDefaultsForRole(pairRecord, speakerRole))
        end

        function PetNames.getEffectiveFiveNames(pairRecord, speakerRole)
            return effectiveNames(pairRecord, speakerRole)
        end
        
        function PetNames.setNames(pairRecord, speakerRole, names, source)
            if not pairRecord then return false, "missing_pair" end
            local entry = getEntry(pairRecord, speakerRole)
            if not entry then return false, "missing_entry" end
            local list = copyList(names, MAX_NAMES)
            if #list > 0 then
                entry.userPetNames = list
                entry.customPetNames = list
            else
                entry.userPetNames = nil
                entry.customPetNames = nil
            end
            normalizeEntryAfterEdit(pairRecord, speakerRole)
            pairRecord.petNamesUpdatedBy = source or "context"
            pairRecord.petNamesUpdatedAtHours = WolfBond and WolfBond.nowHours and WolfBond.nowHours() or nil
            if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.transmitStore then
                safe("transmitStore", function() WolfBond.BondIdentity.transmitStore() end)
            end
            return true
        end
        
        function PetNames.choosePartnerAddress(pairRecord, speakerRole, category)
            -- v28bc audit: all pet-name/address tokens now resolve through the five-name
            -- table for the speaker direction. Category-specific address-book pools are
            -- intentionally not used here, so chatter cannot pull surprise pet names from
            -- older large pools.
            local list = nonEmptyNames(effectiveNames(pairRecord, speakerRole))
            if #list > 0 then return choose(list, firstName((speakerRole == "spouseB" or speakerRole == "B") and pairRecord.spouseAName or pairRecord.spouseBName)) end
            if pairRecord then
                if speakerRole == "spouseB" or speakerRole == "B" then return firstName(pairRecord.spouseAName) end
                return firstName(pairRecord.spouseBName)
            end
            return "spouse"
        end
        
        function PetNames.capitalizePetNameSentenceHeads(line, names)
            line = tostring(line or "")
            if sandboxForceCapitalization() ~= true then return line end
            local candidates = uniqueNames(names or {})
            if #candidates <= 0 then return line end
        
            for i = 1, #candidates do
                local name = candidates[i]
                local lowerName = string.lower(name)
                local first = string.sub(name, 1, 1)
                if first and first ~= "" and string.lower(first) == first and string.upper(first) ~= first then
                    local cap = capitalizeFirstLetter(name)
                    local esc = escapePattern(name)
        
                    -- Start of line, allowing leading quotes/spaces.
                    line = line:gsub("^(%s*[\"'%(%[]*)(" .. esc .. ")([%s,%.%!%?%:%;%)]?)", function(prefix, matched, suffix)
                        if string.lower(matched) == lowerName then return prefix .. cap .. suffix end
                        return prefix .. matched .. suffix
                    end, 1)
        
                    -- Start after a sentence break.
                    line = line:gsub("([%.%!%?]%s+[\"'%(%[]*)(" .. esc .. ")([%s,%.%!%?%:%;%)]?)", function(prefix, matched, suffix)
                        if string.lower(matched) == lowerName then return prefix .. cap .. suffix end
                        return prefix .. matched .. suffix
                    end)
                end
            end
            return line
        end
        
        local function firstNamesFor(pairRecord, speakerRole)
            if not pairRecord then return "", "spouse" end
            if speakerRole == "spouseB" or speakerRole == "B" then
                return firstName(pairRecord.spouseBName), firstName(pairRecord.spouseAName)
            end
            return firstName(pairRecord.spouseAName), firstName(pairRecord.spouseBName)
        end
        
        function PetNames.render(pairRecord, speakerRole, template)
            local line = tostring(template or "")
            local speakerName, partnerName = firstNamesFor(pairRecord, speakerRole)
            local used = {}
        
            local function tokenAddress(category)
                local value = PetNames.choosePartnerAddress(pairRecord, speakerRole, category)
                used[#used + 1] = value
                return value
            end
        
            line = line:gsub("%{partner_([%w_]+)%}", function(category)
                return tokenAddress(category)
            end)
            line = line:gsub("%{spouse_([%w_]+)%}", function(category)
                return tokenAddress(category)
            end)
        
            local partner = tokenAddress("casual")
            line = line:gsub("%{partner%}", partner)
            line = line:gsub("%{spouse%}", partner)
            line = line:gsub("%{partnerFirst%}", partnerName or partner)
            line = line:gsub("%{spouseFirst%}", partnerName or partner)
            line = line:gsub("%{me%}", speakerName or "")
        
            local allNames = nonEmptyNames(effectiveNames(pairRecord, speakerRole))
            for i = 1, #used do allNames[#allNames + 1] = used[i] end
            return PetNames.capitalizePetNameSentenceHeads(line, allNames)
        end
        
        function PetNames.renderForCharacter(speaker, template)
            local pair = getPairForCharacter(speaker)
            if not pair then
                local line = tostring(template or "")
                line = line:gsub("%{partner_[%w_]+%}", "spouse")
                line = line:gsub("%{spouse_[%w_]+%}", "spouse")
                line = line:gsub("%{partner%}", "spouse")
                line = line:gsub("%{spouse%}", "spouse")
                return line
            end
            local role = roleForCharacter(pair, speaker) or "spouseA"
            return PetNames.render(pair, role, template)
        end
        
        -- Phase B direct-speech preparation. Only the existing paired-dialogue
        -- gateway calls this for ordinary command/household/care acknowledgements.
        -- No AI ticks, no new chatter scheduler, and no changes to dialogue surfaces.
        local PHASE_B_DIRECT_SOURCES = {
            ["household.command"] = true,
            ["partnercare.command"] = true,
            ["companion.flat_command"] = true,
            ["companion.player_command"] = true,
            ["companion.order"] = true,
        }

        local function phaseBHasCustomNames(pairRecord, speakerRole)
            if #sandboxDefaultsForRole(pairRecord, speakerRole) > 0 then return true end
            local entry = getEntry(pairRecord, speakerRole)
            return entry and #nonEmptyNames(entry.userPetNames or entry.customPetNames or {}) > 0
        end

        function PetNames.prepareDirectLine(speaker, template, source)
            local line = tostring(template or "")
            if line == "" then return line end

            local pair = getPairForCharacter(speaker)
            local role = pair and roleForCharacter(pair, speaker) or nil
            if not role then
                -- Never guess spouseA for an unrecognized actor. Fail without
                -- a pet name rather than putting the wrong partner's nickname
                -- in a partially initialized scene or Direct Control handoff.
                line = line:gsub(",%s*%{partner_[%w_]+%}", "")
                line = line:gsub(",%s*%{spouse_[%w_]+%}", "")
                line = line:gsub(",%s*%{partner%}", "")
                line = line:gsub(",%s*%{spouse%}", "")
                line = line:gsub("%{partner_[%w_]+%}", "")
                line = line:gsub("%{spouse_[%w_]+%}", "")
                line = line:gsub("%{partner%}", "")
                line = line:gsub("%{spouse%}", "")
                line = line:gsub("%s+([%.%!%?])", "%1")
                return line
            end

            local alreadyAddressed = line:find("%{partner[%w_]*%}")
                or line:find("%{spouse[%w_]*%}")
            local eligible = PHASE_B_DIRECT_SOURCES[tostring(source or "")] == true
            if eligible and not alreadyAddressed and phaseBHasCustomNames(pair, role)
                and #line >= 10 and #line <= 145 and not line:find("\n", 1, true) then
                -- Natural, restrained use. Most dialogue remains unchanged; about
                -- 35% of short domestic/command acknowledgements receive an address.
                local roll = nil
                if ZombRand then
                    local ok, v = pcall(ZombRand, 100)
                    if ok then roll = tonumber(v) end
                end
                if roll == nil then roll = math.random(0, 99) end
                if roll < 35 then
                    local punctuation = line:match("([.!?])$")
                    if punctuation then
                        line = line:sub(1, -2) .. ", {partner_affectionate}" .. punctuation
                    end
                end
            end
            return PetNames.render(pair, role, line)
        end

        local function speak(character, template)
            if not character or not template then return end
            local line = PetNames.renderForCharacter(character, template)
            if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
                safe("subtitle", function() WolfBond.PairedDialogue.say(character, line, nil) end)
            else
                print("[WolfBondPetNames] " .. tostring(line))
            end
        end
        
        local function speakerRoleForDirection(pairRecord, playerObj, direction)
            local playerRole = roleForCharacter(pairRecord, playerObj) or "spouseA"
            if direction == "spouseToPlayer" then return oppositeRole(playerRole) end
            return playerRole
        end
        
        local function directionLabels(pairRecord, playerObj, member)
            local playerName = firstName(getDisplayName(playerObj))
            local spouseName = firstName(getDisplayName(member))
            return "What " .. tostring(playerName or "you") .. " call " .. tostring(spouseName or "spouse"),
                   "What " .. tostring(spouseName or "spouse") .. " calls " .. tostring(playerName or "you")
        end
        
        WolfBondPetNamesWindow = ISCollapsableWindow:derive("WolfBondPetNamesWindow")
        
        function WolfBondPetNamesWindow:prerender()
            ISCollapsableWindow.prerender(self)
            self:drawText("Pet Names / Dialogue Names", 16, 26, 1, 1, 1, 1, UIFont.Medium)
            self:drawText("Edit up to five names per direction. Blank slots are ignored.", 16, 48, 0.85, 0.85, 0.85, 1, UIFont.Small)
            self:drawText(self.leftTitle or "You call spouse", 16, 76, 1, 0.9, 0.65, 1, UIFont.Small)
            self:drawText(self.rightTitle or "Spouse calls you", 310, 76, 1, 0.9, 0.65, 1, UIFont.Small)
            for i = 1, MAX_NAMES do
                local y = 98 + ((i - 1) * 32)
                self:drawText(tostring(i) .. ".", 16, y + 5, 0.75, 0.75, 0.75, 1, UIFont.Small)
                self:drawText(tostring(i) .. ".", 310, y + 5, 0.75, 0.75, 0.75, 1, UIFont.Small)
            end
        end
        
        function WolfBondPetNamesWindow:createChildren()
            ISCollapsableWindow.createChildren(self)
        
            self.leftEntries = {}
            self.rightEntries = {}
        
            local leftNames = padFive(self.leftNames or {})
            local rightNames = padFive(self.rightNames or {})
        
            for i = 1, MAX_NAMES do
                local y = 98 + ((i - 1) * 32)
        
                local left = ISTextEntryBox:new(leftNames[i] or "", 38, y, 244, 24)
                left:initialise()
                left:instantiate()
                left:setMaxLines(1)
                left:setMaxTextLength(40)
                self:addChild(left)
                self.leftEntries[i] = left
        
                local right = ISTextEntryBox:new(rightNames[i] or "", 332, y, 244, 24)
                right:initialise()
                right:instantiate()
                right:setMaxLines(1)
                right:setMaxTextLength(40)
                self:addChild(right)
                self.rightEntries[i] = right
            end
        
            self.saveButton = ISButton:new(16, self.height - 42, 110, 28, "Save", self, WolfBondPetNamesWindow.onSave)
            self.saveButton:initialise()
            self.saveButton:instantiate()
            self:addChild(self.saveButton)
        
            self.defaultsButton = ISButton:new(138, self.height - 42, 150, 28, "Use Defaults", self, WolfBondPetNamesWindow.onDefaults)
            self.defaultsButton:initialise()
            self.defaultsButton:instantiate()
            self:addChild(self.defaultsButton)
        
            self.previewButton = ISButton:new(300, self.height - 42, 110, 28, "Preview", self, WolfBondPetNamesWindow.onPreview)
            self.previewButton:initialise()
            self.previewButton:instantiate()
            self:addChild(self.previewButton)
        
            self.cancelButton = ISButton:new(self.width - 126, self.height - 42, 110, 28, "Close", self, WolfBondPetNamesWindow.onClose)
            self.cancelButton:initialise()
            self.cancelButton:instantiate()
            self:addChild(self.cancelButton)
        end
        
        function WolfBondPetNamesWindow:collect(entries)
            local out = {}
            if type(entries) == "table" then
                for i = 1, MAX_NAMES do
                    local entry = entries[i]
                    local text = ""
                    if entry and entry.getText then
                        text = safe("entryText", function() return entry:getText() end, "") or ""
                    end
                    text = trim(text)
                    if text ~= "" then out[#out + 1] = text end
                end
            end
            return out
        end
        
        function WolfBondPetNamesWindow:onSave()
            local pair = self.pairRecord
            if not pair then return end
            PetNames.setNames(pair, self.playerRole or "spouseA", self:collect(self.leftEntries), "five_slot_editor")
            PetNames.setNames(pair, self.spouseRole or "spouseB", self:collect(self.rightEntries), "five_slot_editor")
            if self.member then speak(self.member, "Okay, {partner_affectionate}. The names sound like us now.") end
            self:removeFromUIManager()
            PetNames._window = nil
        end
        
        function WolfBondPetNamesWindow:onDefaults()
            local pair = self.pairRecord
            if not pair then return end
            local leftRole = self.playerRole or "spouseA"
            local rightRole = self.spouseRole or "spouseB"
            local oldLeft = PetNames.getNames(pair, leftRole)
            local oldRight = PetNames.getNames(pair, rightRole)
        
            -- v28bg: defaults are intentionally blank. Blank slots mean "use the spouse/player
            -- first name" at dialogue render time; the editor should not write a pet name for it.
            for i = 1, MAX_NAMES do
                if self.leftEntries[i] and self.leftEntries[i].setText then self.leftEntries[i]:setText("") end
                if self.rightEntries[i] and self.rightEntries[i].setText then self.rightEntries[i]:setText("") end
            end
        end
        
        function WolfBondPetNamesWindow:onPreview()
            local pair = self.pairRecord
            if not pair then return end
            local oldLeft = PetNames.getNames(pair, self.playerRole or "spouseA")
            local oldRight = PetNames.getNames(pair, self.spouseRole or "spouseB")
            PetNames.setNames(pair, self.playerRole or "spouseA", self:collect(self.leftEntries), "preview_temp")
            PetNames.setNames(pair, self.spouseRole or "spouseB", self:collect(self.rightEntries), "preview_temp")
            local playerObj = getPlayerObj(self.playerIndex or 0)
            speak(playerObj, "How are you holding up, {partner_affectionate}?")
            if self.member then speak(self.member, "I'm here with you, {partner_vow}. That helps.") end
            PetNames.setNames(pair, self.playerRole or "spouseA", oldLeft, "preview_restore")
            PetNames.setNames(pair, self.spouseRole or "spouseB", oldRight, "preview_restore")
        end
        
        function WolfBondPetNamesWindow:onClose()
            self:removeFromUIManager()
            PetNames._window = nil
        end
        
        function WolfBondPetNamesWindow:new(x, y, width, height, data)
            local o = ISCollapsableWindow.new(self, x, y, width, height)
            data = data or {}
            o.playerIndex = data.playerIndex or 0
            o.member = data.member
            o.pairRecord = data.pairRecord
            o.playerRole = data.playerRole
            o.spouseRole = data.spouseRole
            o.leftNames = data.leftNames or {}
            o.rightNames = data.rightNames or {}
            o.leftTitle = data.leftTitle
            o.rightTitle = data.rightTitle
            o.title = "Dialogue Names (blank = first names)"
            o.resizable = false
            return o
        end
        
        function PetNames.openEditor(data)
            data = data or {}
            local playerIndex = data.playerIndex or 0
            local playerObj = getPlayerObj(playerIndex)
            local pair = getPairForCharacter(playerObj or data.member)
            if not pair then return end
        
            local playerRole = roleForCharacter(pair, playerObj) or "spouseA"
            local spouseRole = oppositeRole(playerRole)
            local leftTitle, rightTitle = directionLabels(pair, playerObj, data.member)
        
            local x, y = 100, 100
            pcall(function()
                x = math.max(20, math.floor((getCore():getScreenWidth() - 600) / 2))
                y = math.max(20, math.floor((getCore():getScreenHeight() - 330) / 2))
            end)
        
            if PetNames._window and PetNames._window.removeFromUIManager then
                safe("closeOldWindow", function() PetNames._window:removeFromUIManager() end)
            end
        
            local win = WolfBondPetNamesWindow:new(x, y, 600, 330, {
                playerIndex = playerIndex,
                member = data.member,
                pairRecord = pair,
                playerRole = playerRole,
                spouseRole = spouseRole,
                leftNames = PetNames.getNames(pair, playerRole),
                rightNames = PetNames.getNames(pair, spouseRole),
                leftTitle = leftTitle,
                rightTitle = rightTitle,
            })
            win:initialise()
            win:instantiate()
            win:addToUIManager()
            win:setVisible(true)
            win:bringToTop()
            PetNames._window = win
        end
        
        -- Backward-compatible wrapper. Old callers now open the five-slot editor.
        function PetNames.openPrompt(data, direction)
            PetNames.openEditor(data)
        end
        
        function PetNames.applyPreset(data, presetKey)
            data = data or {}
            local playerIndex = data.playerIndex or 0
            local playerObj = getPlayerObj(playerIndex)
            local pair = getPairForCharacter(playerObj or data.member)
            if not pair then return end
        
            local playerRole = roleForCharacter(pair, playerObj) or "spouseA"
            local spouseRole = oppositeRole(playerRole)
            local preset = PRESETS[presetKey]
            if not preset then return end
        
            local toSpouse = preset.toSpouse or {}
            local toPlayer = preset.toPlayer or {}
            if presetKey == "simple" then
                if playerRole == "spouseB" then
                    toSpouse = { firstName(pair.spouseAName) }
                    toPlayer = { firstName(pair.spouseBName) }
                else
                    toSpouse = { firstName(pair.spouseBName) }
                    toPlayer = { firstName(pair.spouseAName) }
                end
            elseif presetKey == "reset" then
                toSpouse = {}
                toPlayer = {}
            end
        
            PetNames.setNames(pair, playerRole, toSpouse, "context_preset_" .. tostring(presetKey))
            PetNames.setNames(pair, spouseRole, toPlayer, "context_preset_" .. tostring(presetKey))
        
            if data.member then
                speak(data.member, "That works, {partner_affectionate}. The way we talk should sound like us.")
            end
            speak(playerObj, "New pet names set, {partner_affectionate}.")
        end
        
        function PetNames.resetDefaults(data)
            PetNames.applyPreset(data, "reset")
        end
        
        function PetNames.preview(data)
            data = data or {}
            local playerObj = getPlayerObj(data.playerIndex or 0)
            local member = data.member
            speak(playerObj, "How are you holding up, {partner_affectionate}?")
            if member then
                speak(member, "I'm here with you, {partner_vow}. That helps.")
            end
        end
        
        function PetNames.addContextOptions(sub, member, playerIndex)
            -- v28bi: no in-game pet-name editor or presets. Pet names are a launch-time
            -- Sandbox/server choice only. Blank fields use spouse/player first names.
            return nil
        end
        
        print("[WolfBondPetNames] loaded " .. tostring(PetNames.version) .. " sandboxFiveSpouseFivePlayer=true contextEditor=false blankSlotsUseFirstNames=true noHardcodedLoveFallback=true sentenceCapitalizationAlwaysOn=true")
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 032: ZZZZ_WolfBond_PetNames.lua =====
-- ===== BEGIN ABSORBED SOURCE 033: ZZZZ_WolfBond_PregnancySupportAdvisor.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond Pregnancy Support Advisor
        -- WolfForge v1.0
        --
        -- Purpose:
        --   Read the Family State Hub pregnancy/postpartum/lactation signals and turn them
        --   into spouse-aware support advice, dialogue details, tiny effects pressure, and
        --   switch-prompt recommendations.
        --
        -- Safety:
        --   Advisory/prompt/effects only.
        --   No pathing, no timed actions, no animation ownership, no pregnancy/birth mutation,
        --   no baby handoff mutation, no model/body mutation.
        
        WolfBond = WolfBond or {}
        WolfBond.PregnancySupportAdvisor = WolfBond.PregnancySupportAdvisor or {}
        
        local Advisor = WolfBond.PregnancySupportAdvisor
        Advisor.version = "v1.0c-pregnancy-support-dialogue-speaker-fix-prompt-effects-only"
        
        WolfBond.Config = WolfBond.Config or {}
        if WolfBond.Config.pregnancySupportAdvisorEnabled == nil then WolfBond.Config.pregnancySupportAdvisorEnabled = true end
        if WolfBond.Config.pregnancySupportAdvisorDebug == nil then WolfBond.Config.pregnancySupportAdvisorDebug = false end
        if WolfBond.Config.pregnancySupportAdvisorContext == nil then WolfBond.Config.pregnancySupportAdvisorContext = false end -- v1.7b: hidden; use WolfBond Core v1.7b menu
        if WolfBond.Config.pregnancySupportAdvisorDecoratePriority == nil then WolfBond.Config.pregnancySupportAdvisorDecoratePriority = true end
        if WolfBond.Config.pregnancySupportAdvisorDecorateSkillAdvisor == nil then WolfBond.Config.pregnancySupportAdvisorDecorateSkillAdvisor = true end
        if WolfBond.Config.pregnancySupportAdvisorApplyEffects == nil then WolfBond.Config.pregnancySupportAdvisorApplyEffects = true end
        
        local SUPPORT_FULLTYPES = {
            prenatal = {
                "Base.WolfBondPrenatalVitamins",
            },
            hydration = {
                "Base.WolfBondElectrolyteDrink",
            },
            snack = {
                "Base.WolfBondPregnancySnackPack",
            },
            comfort = {
                "Base.WolfBondPregnancySupportPillow",
            },
            birth = {
                "Base.WolfBondBirthKit",
                "Base.WolfBondCleanTowels",
                "Base.WolfBondReceivingBlanket",
            },
            postpartum = {
                "Base.WolfBondPostpartumRecoveryPack",
            },
            newborn = {
                "Base.WolfBondNewbornCareRecord",
                "Base.WolfBondReceivingBlanket",
            },
        }
        
        local SUPPORT_KEYWORDS = {
            prenatal = { "prenatal", "vitamin" },
            hydration = { "electrolyte", "water", "drink", "canteen", "bottle" },
            snack = { "pregnancy snack", "snack", "food", "soup", "stew", "bread", "canned" },
            comfort = { "support pillow", "pillow" },
            birth = { "birth kit", "clean towel", "towel", "receiving blanket", "blanket" },
            postpartum = { "postpartum", "recovery pack" },
            newborn = { "newborn", "receiving blanket", "baby bottle", "formula", "diaper" },
        }
        
        local function log(msg)
            if WolfBond.Config and WolfBond.Config.pregnancySupportAdvisorDebug == true then
                print("[WolfBondPregnancySupport] " .. tostring(msg))
            end
        end
        
        local function safe(label, fn, fallback)
            local ok, a, b, c = pcall(fn)
            if ok then
                if a == nil then return fallback end
                return a, b, c
            end
            if WolfBond.Config and WolfBond.Config.pregnancySupportAdvisorDebug == true then
                print("[WolfBondPregnancySupport] safe failed " .. tostring(label) .. " err=" .. tostring(a))
            end
            return fallback
        end
        
        local function n(value, fallback)
            if type(value) == "number" then return value end
            if type(value) == "string" then
                local ok, result = pcall(function() return tonumber(value) end)
                if ok and result ~= nil then return result end
            end
            local ok, text = pcall(function() return tostring(value) end)
            if ok and type(text) == "string" then
                local first = text:match("[-+]?%d+%.?%d*")
                if first then
                    local parsed = tonumber(first)
                    if parsed ~= nil then return parsed end
                end
            end
            return fallback or 0
        end
        
        local function clamp(v, lo, hi)
            v = n(v, 0)
            if v < lo then return lo end
            if v > hi then return hi end
            return v
        end
        
        local function rank(urgency)
            if urgency == "critical" then return 5 end
            if urgency == "urgent" then return 4 end
            if urgency == "high" then return 3 end
            if urgency == "medium" then return 2 end
            if urgency == "low" then return 1 end
            return 0
        end
        
        local function block(snapshot, role)
            if not snapshot then return nil end
            if role == "spouseA" then return snapshot.spouseA end
            if role == "spouseB" then return snapshot.spouseB end
            return nil
        end
        
        local function otherRole(role)
            if role == "spouseA" then return "spouseB" end
            if role == "spouseB" then return "spouseA" end
            return nil
        end
        
        local function actorNameFromBlock(b, fallback)
            return tostring((b and b.name) or fallback or "spouse")
        end
        
        local function actorKey(actor)
            if not actor then return nil end
            if actor.getOnlineID then
                local id = safe("getOnlineID", function() return actor:getOnlineID() end, nil)
                if id ~= nil then return "online:" .. tostring(id) end
            end
            if actor.getUsername then
                local u = safe("getUsername", function() return actor:getUsername() end, nil)
                if u and tostring(u) ~= "" then return "user:" .. tostring(u) end
            end
            if actor.getDescriptor then
                local d = safe("descriptor", function() return actor:getDescriptor() end, nil)
                if d then
                    local f = safe("forename", function() return d:getForename() end, "")
                    local s = safe("surname", function() return d:getSurname() end, "")
                    return "name:" .. tostring(f) .. ":" .. tostring(s)
                end
            end
            return tostring(actor)
        end
        
        local function getActorByKey(key)
            if not key then return nil end
            key = tostring(key)
            if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.findCharacterByKey then
                local actor = safe("BondIdentity.findCharacterByKey", function() return WolfBond.BondIdentity.findCharacterByKey(key) end, nil)
                if actor then return actor end
            end
            if WolfCompanion and type(WolfCompanion.members) == "table" then
                for i = 1, #WolfCompanion.members do
                    local member = WolfCompanion.members[i]
                    if member and actorKey(member) == key then return member end
                end
            end
            local active = getSpecificPlayer and safe("getSpecificPlayer", function() return getSpecificPlayer(0) end, nil) or nil
            if active and actorKey(active) == key then return active end
            return nil
        end
        
        local function actorByRole(snapshot, role)
            if not snapshot or not snapshot.pair then return nil end
            if role == "spouseA" then return getActorByKey(snapshot.pair.spouseAKey) end
            if role == "spouseB" then return getActorByKey(snapshot.pair.spouseBKey) end
            return nil
        end
        
        local function isFemalePregnancyCarrier(actor)
            if not actor then return false end
            if actor.isFemale then
                local ok = safe("pregnancy advisor actor:isFemale", function() return actor:isFemale() end, nil)
                if ok ~= nil then return ok == true end
            end
            if actor.getDescriptor then
                local desc = safe("pregnancy advisor descriptor", function() return actor:getDescriptor() end, nil)
                if desc and desc.isFemale then
                    local ok = safe("pregnancy advisor descriptor:isFemale", function() return desc:isFemale() end, nil)
                    if ok ~= nil then return ok == true end
                end
            end
            return false
        end
        
        local function itemFullType(item)
            if not item then return "" end
            if item.getFullType then
                local ft = safe("item.getFullType", function() return item:getFullType() end, nil)
                if ft then return tostring(ft) end
            end
            if item.getType then
                local t = safe("item.getType", function() return item:getType() end, nil)
                if t then return tostring(t) end
            end
            return tostring(item)
        end
        
        local function itemDisplayName(item)
            if not item then return "" end
            if item.getDisplayName then
                local nme = safe("item.getDisplayName", function() return item:getDisplayName() end, nil)
                if nme then return tostring(nme) end
            end
            return itemFullType(item)
        end
        
        local function inventoryItems(actor)
            local result = {}
            if not actor or not actor.getInventory then return result end
            local inv = safe("getInventory", function() return actor:getInventory() end, nil)
            if not inv or not inv.getItems then return result end
            local items = safe("getItems", function() return inv:getItems() end, nil)
            if not items then return result end
            local size = safe("items:size", function() return items:size() end, 0) or 0
            for i = 0, n(size, 0) - 1 do
                local item = safe("items:get", function() return items:get(i) end, nil)
                if item then result[#result + 1] = item end
            end
            return result
        end
        
        local function hasSupportItem(actor, kind)
            local exact = SUPPORT_FULLTYPES[kind] or {}
            local words = SUPPORT_KEYWORDS[kind] or {}
            local items = inventoryItems(actor)
            for i = 1, #items do
                local item = items[i]
                local ft = itemFullType(item)
                local lower = string.lower(ft .. " " .. itemDisplayName(item))
                for j = 1, #exact do
                    if ft == exact[j] then return true, itemDisplayName(item), ft end
                end
                for j = 1, #words do
                    if string.find(lower, string.lower(words[j]), 1, true) then
                        return true, itemDisplayName(item), ft
                    end
                end
            end
            return false, nil, nil
        end
        
        local function supportInventory(actor)
            local result = {}
            for kind, _ in pairs(SUPPORT_FULLTYPES) do
                local has, name, fullType = hasSupportItem(actor, kind)
                result[kind] = has == true
                if has then
                    result[kind .. "Item"] = name
                    result[kind .. "FullType"] = fullType
                end
            end
            return result
        end
        
        local function addNeed(list, need)
            for i = 1, #list do if list[i] == need then return end end
            list[#list + 1] = need
        end
        
        local function estimateAction(snapshot, role, b, partnerBlock, invSelf, invPartner)
            local p = b and b.pregnancy or {}
            local h = b and b.health or {}
            local needs = {}
            local urgency = "low"
            local action = "pregnancy_check"
            local reason = "prenatal_support"
            local tone = "gentle"
        
            if p.laborPending == true then
                urgency = "critical"
                action = "pregnancy_labor_support"
                reason = "labor_pending"
                tone = "urgent"
                addNeed(needs, "safety")
                addNeed(needs, "birth_kit")
                addNeed(needs, "clean_towels")
                addNeed(needs, "baby_blanket")
            elseif p.babyCareHandoffReady == true then
                urgency = "urgent"
                action = "newborn_handoff_support"
                reason = "birth_handoff_ready"
                tone = "urgent"
                addNeed(needs, "newborn_supplies")
                addNeed(needs, "baby_care")
            elseif p.postpartum == true or p.birthCompleted == true then
                urgency = (n(p.postpartumDay, 0) <= 2 or (h.needsRest == true)) and "high" or "medium"
                action = "postpartum_recovery_support"
                reason = "postpartum_recovery"
                tone = "gentle"
                addNeed(needs, "rest")
                addNeed(needs, "water")
                addNeed(needs, "food")
                addNeed(needs, "postpartum_pack")
            elseif p.active == true then
                local tri = n(p.trimester, 0)
                local month = n(p.month, 0)
                if tri >= 3 or month >= 7 or tostring(p.stage or "") == "trimester_3" then
                    urgency = (h.needsRest == true or n(h.fatigue, 0) >= 0.7) and "high" or "medium"
                    action = "late_pregnancy_support"
                    reason = "late_pregnancy_support"
                    tone = "gentle"
                    addNeed(needs, "rest")
                    addNeed(needs, "birth_kit")
                    addNeed(needs, "clean_towels")
                    addNeed(needs, "baby_blanket")
                elseif tri == 2 or month >= 4 then
                    urgency = "medium"
                    action = "mid_pregnancy_support"
                    reason = "mid_pregnancy_support"
                    tone = "warm"
                    addNeed(needs, "prenatal_vitamins")
                    addNeed(needs, "hydration")
                    addNeed(needs, "snack")
                else
                    urgency = "low"
                    action = "early_pregnancy_support"
                    reason = "early_pregnancy_support"
                    tone = "warm"
                    addNeed(needs, "prenatal_vitamins")
                    addNeed(needs, "hydration")
                end
            elseif p.lactationActive == true then
                urgency = "low"
                action = "lactation_support"
                reason = "lactation_support"
                tone = "gentle"
                addNeed(needs, "water")
                addNeed(needs, "food")
            end
        
            if n(h.thirst, 0) >= 0.45 then
                addNeed(needs, "water")
                if rank(urgency) < 3 then urgency = "medium" end
            end
            if n(h.hunger, 0) >= 0.45 then
                addNeed(needs, "food")
                if rank(urgency) < 3 then urgency = "medium" end
            end
            if p.lastSymptom and tostring(p.lastSymptom) ~= "" then
                addNeed(needs, "symptom_check")
            end
            if p.currentCraving and tostring(p.currentCraving) ~= "" then
                addNeed(needs, "craving")
            end
            if n(p.prenatalCareScore, 0) > 0 and n(p.prenatalCareScore, 0) < 45 and p.active == true then
                addNeed(needs, "prenatal_followup")
                if rank(urgency) < 2 then urgency = "medium" end
            end
        
            local missing = {}
            local present = {}
            local supportMap = {
                prenatal_vitamins = "prenatal",
                hydration = "hydration",
                snack = "snack",
                water = "hydration",
                food = "snack",
                rest = "comfort",
                birth_kit = "birth",
                clean_towels = "birth",
                baby_blanket = "birth",
                newborn_supplies = "newborn",
                baby_care = "newborn",
                postpartum_pack = "postpartum",
            }
        
            for i = 1, #needs do
                local need = needs[i]
                local kind = supportMap[need]
                if kind then
                    local selfHas = invSelf and invSelf[kind] == true
                    local partnerHas = invPartner and invPartner[kind] == true
                    if selfHas or partnerHas then present[#present + 1] = need else missing[#missing + 1] = need end
                end
            end
        
            return action, reason, urgency, tone, needs, present, missing
        end
        
        local function chooseController(snapshot, pregnantRole, action, urgency, needs, invSelf, invPartner)
            local partnerRole = otherRole(pregnantRole)
            local pregnantActor = actorByRole(snapshot, pregnantRole)
            local partnerActor = actorByRole(snapshot, partnerRole)
        
            if action == "pregnancy_labor_support" or action == "newborn_handoff_support" then
                return partnerActor and partnerRole or pregnantRole, partnerActor or pregnantActor, "partner_stays_with_carrier"
            end
        
            -- If the support need is mainly supply-based and the partner carries the supplies,
            -- recommend controlling the partner to give/provide items instead of making the
            -- pregnant/postpartum spouse act.
            local supplyNeeds = {
                prenatal_vitamins = "prenatal",
                hydration = "hydration",
                snack = "snack",
                water = "hydration",
                food = "snack",
                birth_kit = "birth",
                clean_towels = "birth",
                baby_blanket = "birth",
                newborn_supplies = "newborn",
                postpartum_pack = "postpartum",
            }
            local partnerSupplyHits = 0
            local selfSupplyHits = 0
            for i = 1, #(needs or {}) do
                local kind = supplyNeeds[needs[i]]
                if kind then
                    if invPartner and invPartner[kind] == true then partnerSupplyHits = partnerSupplyHits + 1 end
                    if invSelf and invSelf[kind] == true then selfSupplyHits = selfSupplyHits + 1 end
                end
            end
        
            if partnerActor and partnerSupplyHits > selfSupplyHits then
                return partnerRole, partnerActor, "partner_has_pregnancy_supplies"
            end
        
            return partnerActor and partnerRole or pregnantRole, partnerActor or pregnantActor, "partner_supports_carrier"
        end
        
        local function concernFromRecord(record)
            if not record then return nil end
            return {
                version = Advisor.version,
                primary = "pregnancy",
                reason = record.reason,
                urgency = record.urgency,
                targetRole = record.pregnantRole,
                -- v1.0c: if the partner is the recommended support controller, let the partner
                -- speak as themself instead of routing the line through the pregnant spouse or
                -- a generic "Partner:" fallback label.
                speakerRole = ((record.recommendedControllerRole == record.partnerRole) and record.partnerRole) or record.pregnantRole,
                suggestedAction = record.action,
                suggestedBehavior = "dialogue_only",
                promptEligible = false,
                sharedEffect = "pregnancy_support",
                dialogueTone = record.tone or "gentle",
                details = {
                    pregnancySupport = record,
                    stage = record.stage,
                    month = record.month,
                    trimester = record.trimester,
                    postpartumDay = record.postpartumDay,
                    lastSymptom = record.lastSymptom,
                    currentCraving = record.currentCraving,
                    needs = record.needs,
                    missing = record.missing,
                    present = record.present,
                    recommendedControllerRole = record.recommendedControllerRole,
                    recommendedControllerName = record.recommendedControllerName,
                    recommendedReason = record.recommendedReason,
                    dialogueSpeakerRole = ((record.recommendedControllerRole == record.partnerRole) and record.partnerRole) or record.pregnantRole,
                    partnerRole = record.partnerRole,
                    partnerName = record.partnerName
                },
                movementAllowed = false,
                traversalCatchupMayStillRunForFollowFormation = true,
                timedActionsAllowed = false,
                animationAllowed = false,
                modelMutationAllowed = false,
                readOnly = true
            }
        end
        
        local function evaluateOne(snapshot, role)
            local b = block(snapshot, role)
            if not b then return nil end
            local p = b.pregnancy or {}
            if not (p.active == true or p.postpartum == true or p.laborPending == true or p.babyCareHandoffReady == true or p.birthCompleted == true or p.lactationActive == true) then
                return nil
            end
        
            local partnerRole = otherRole(role)
            local partnerBlock = block(snapshot, partnerRole)
            local actor = actorByRole(snapshot, role)
            local partnerActor = actorByRole(snapshot, partnerRole)
            -- HF67A invariant: pregnancy/postpartum/lactation state is only valid on a confirmed female carrier.
            if isFemalePregnancyCarrier(actor) ~= true then
                return nil
            end
            local invSelf = supportInventory(actor)
            local invPartner = supportInventory(partnerActor)
        
            local action, reason, urgency, tone, needs, present, missing = estimateAction(snapshot, role, b, partnerBlock, invSelf, invPartner)
            local controllerRole, controllerActor, controllerReason = chooseController(snapshot, role, action, urgency, needs, invSelf, invPartner)
        
            local rec = {
                pregnantRole = role,
                pregnantName = actorNameFromBlock(b, role),
                partnerRole = partnerRole,
                partnerName = actorNameFromBlock(partnerBlock, partnerRole or "partner"),
                action = action,
                reason = reason,
                urgency = urgency,
                tone = tone,
                stage = p.stage,
                month = p.month,
                trimester = p.trimester,
                progress01 = p.progress01,
                postpartum = p.postpartum == true,
                postpartumDay = p.postpartumDay,
                laborPending = p.laborPending == true,
                babyCareHandoffReady = p.babyCareHandoffReady == true,
                birthCompleted = p.birthCompleted == true,
                lactationActive = p.lactationActive == true,
                lactationLevel = p.lactationLevel,
                prenatalCareScore = p.prenatalCareScore,
                lastSymptom = p.lastSymptom,
                currentCraving = p.currentCraving,
                needs = needs,
                present = present,
                missing = missing,
                pregnantSupplies = invSelf,
                partnerSupplies = invPartner,
                recommendedControllerRole = controllerRole,
                recommendedControllerName = actorNameFromBlock(block(snapshot, controllerRole), controllerRole),
                recommendedReason = controllerReason,
                recommendedActor = controllerActor,
                promptOnly = true,
                movementAllowed = false,
                timedActionsAllowed = false,
                animationAllowed = false,
                modelMutationAllowed = false
            }
            rec.concern = concernFromRecord(rec)
            return rec
        end
        
        function Advisor.Evaluate(snapshot)
            if WolfBond.Config and WolfBond.Config.pregnancySupportAdvisorEnabled ~= true then return nil, "disabled" end
            snapshot = snapshot or (WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.GetSnapshot and WolfBond.FamilyStateHub.GetSnapshot()) or nil
            if not snapshot then return nil, "missing_snapshot" end
        
            local records = {}
            local a = evaluateOne(snapshot, "spouseA")
            local b = evaluateOne(snapshot, "spouseB")
            if a then records[#records + 1] = a end
            if b then records[#records + 1] = b end
        
            local best = nil
            for i = 1, #records do
                if not best or rank(records[i].urgency) > rank(best.urgency) then best = records[i] end
            end
        
            local result = {
                version = Advisor.version,
                records = records,
                primary = best,
                hasPregnancySupportNeed = best ~= nil,
                promptOnly = true,
                movementAllowed = false,
                traversalCatchupMayStillRunForFollowFormation = true,
                timedActionsAllowed = false,
                animationAllowed = false,
                pregnancyMutationAllowed = false,
                birthMutationAllowed = false,
                babyMutationAllowed = false,
                modelMutationAllowed = false
            }
        
            Advisor.lastDecision = result
            return result, "ok"
        end
        
        function Advisor.GetConcern(snapshot)
            local result = Advisor.Evaluate(snapshot)
            if result and result.primary then return result.primary.concern end
            return nil
        end
        
        local function shouldReplaceConcern(existing, pregnancyConcern)
            if not pregnancyConcern then return false end
            if not existing then return true end
            local ep = tostring(existing.primary or "none")
            if ep == "danger" then return false end
            if ep == "medical" and rank(existing.urgency) >= 4 then return false end
            if ep == "pregnancy" then return true end
            return rank(pregnancyConcern.urgency) > rank(existing.urgency)
        end
        
        function Advisor.DecorateConcern(snapshot, concern)
            if WolfBond.Config and WolfBond.Config.pregnancySupportAdvisorEnabled ~= true then return concern end
            local result = Advisor.Evaluate(snapshot)
            if not result or not result.primary then return concern end
            local pc = result.primary.concern
            if shouldReplaceConcern(concern, pc) then
                log("pregnancy support concern promoted reason=" .. tostring(pc.reason) .. " urgency=" .. tostring(pc.urgency))
                return pc
            end
            if concern and concern.primary == "pregnancy" then
                concern.details = concern.details or {}
                concern.details.pregnancySupport = result.primary
                concern.details.recommendedControllerRole = result.primary.recommendedControllerRole
                concern.details.recommendedControllerName = result.primary.recommendedControllerName
                concern.details.recommendedReason = result.primary.recommendedReason
            end
            return concern
        end
        
        function Advisor.SkillDecision(snapshot, concern)
            if not concern or tostring(concern.primary or "") ~= "pregnancy" then return nil end
            local result = Advisor.Evaluate(snapshot)
            if not result or not result.primary then return nil end
            local rec = result.primary
            if not rec.recommendedActor then return nil end
        
            return {
                version = Advisor.version,
                role = rec.recommendedControllerRole,
                actor = rec.recommendedActor,
                name = rec.recommendedControllerName,
                score = rank(rec.urgency) + 2,
                otherRole = otherRole(rec.recommendedControllerRole),
                otherScore = 0,
                margin = 2,
                reason = rec.recommendedReason or "pregnancy_support",
                reasons = rec.needs or {},
                roleHint = "pregnancy_support",
                action = rec.action,
                primary = "pregnancy",
                promptOnly = true,
                movementAllowed = false,
                timedActionsAllowed = false,
                animationAllowed = false,
                modelMutationAllowed = false
            }
        end
        
        function Advisor.GetDialogueLine(snapshot, concern)
            if not concern or tostring(concern.primary or "") ~= "pregnancy" then return nil end
            local support = concern.details and concern.details.pregnancySupport
            if not support then
                local result = Advisor.Evaluate(snapshot)
                support = result and result.primary or nil
            end
            if not support then return nil end

            local speakerRole = tostring(concern.speakerRole or (concern.details and concern.details.dialogueSpeakerRole) or support.recommendedControllerRole or support.pregnantRole or "")
            local reason = tostring(support.reason or concern.reason or "")
            local partnerSpeaking = (speakerRole ~= "" and speakerRole == tostring(support.partnerRole or ""))

            if partnerSpeaking then
                if reason == "labor_pending" then
                    return "I'm right here. Look at me and breathe with me."
                elseif reason == "birth_handoff_ready" then
                    return "I've got them. You take a minute."
                elseif reason == "postpartum_recovery" then
                    return "You rest. I've got the baby."
                elseif reason == "late_pregnancy_support" then
                    return "I'm staying close. Give me the heavy stuff."
                elseif reason == "mid_pregnancy_support" then
                    return "Sit when you need to. I'll handle the extra weight."
                elseif reason == "early_pregnancy_support" then
                    return "Take it easy today. I'm right here."
                elseif reason == "lactation_support" then
                    return "You feed them. I'll make sure you eat and drink too."
                end
                return "I'm here. Tell me what you need."
            end

            if reason == "labor_pending" then
                return "It's starting. Stay with me."
            elseif reason == "birth_handoff_ready" then
                return "Can you take them for a minute? I need to breathe."
            elseif reason == "postpartum_recovery" then
                return "I'm still sore. Stay close, okay?"
            elseif reason == "late_pregnancy_support" then
                return "I'm slowing down. Stay close."
            elseif reason == "mid_pregnancy_support" then
                return "I'm okay. I just need to pace myself."
            elseif reason == "early_pregnancy_support" then
                return "I feel off. Can we take it easy today?"
            elseif reason == "lactation_support" then
                return "I'm thirsty again. Can you get me some water?"
            end
            return "Stay close to me for a minute."
        end

        function Advisor.Print()
            local result, reason = Advisor.Evaluate()
            print("===== WolfBond Pregnancy Support Advisor " .. tostring(Advisor.version) .. " =====")
            if not result then
                print("No pregnancy support result: " .. tostring(reason))
            elseif not result.primary then
                print("No pregnancy/postpartum/lactation support need detected.")
            else
                for i = 1, #(result.records or {}) do
                    local r = result.records[i]
                    print(tostring(r.pregnantName)
                        .. " action=" .. tostring(r.action)
                        .. " reason=" .. tostring(r.reason)
                        .. " urgency=" .. tostring(r.urgency)
                        .. " stage=" .. tostring(r.stage)
                        .. " trimester=" .. tostring(r.trimester)
                        .. " month=" .. tostring(r.month)
                        .. " postpartumDay=" .. tostring(r.postpartumDay)
                        .. " controller=" .. tostring(r.recommendedControllerName)
                        .. " controllerReason=" .. tostring(r.recommendedReason))
                    print("  needs=" .. table.concat(r.needs or {}, ",")
                        .. " present=" .. table.concat(r.present or {}, ",")
                        .. " missing=" .. table.concat(r.missing or {}, ","))
                    print("  symptoms last=" .. tostring(r.lastSymptom)
                        .. " craving=" .. tostring(r.currentCraving)
                        .. " prenatalScore=" .. tostring(r.prenatalCareScore)
                        .. " lactation=" .. tostring(r.lactationActive) .. "/" .. tostring(r.lactationLevel))
                end
                print("primary=" .. tostring(result.primary.pregnantName)
                    .. " action=" .. tostring(result.primary.action)
                    .. " urgency=" .. tostring(result.primary.urgency)
                    .. " recommendedController=" .. tostring(result.primary.recommendedControllerName))
            end
            print("safety movement=false timedActions=false animations=false pregnancyMutation=false birthMutation=false babyMutation=false modelMutation=false")
            print("===== End WolfBond Pregnancy Support Advisor =====")
            return true
        end
        
        function Advisor.TrySpeak()
            local snapshot = WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.GetSnapshot and WolfBond.FamilyStateHub.GetSnapshot() or nil
            local result = Advisor.Evaluate(snapshot)
            local rec = result and result.primary or nil
            if not rec then
                print("[WolfBondPregnancySupport] no pregnancy support line to speak")
                return false
            end
            local speakerRole = rec.concern and rec.concern.speakerRole or rec.recommendedControllerRole or rec.pregnantRole
            local actor = actorByRole(snapshot, speakerRole) or rec.recommendedActor or actorByRole(snapshot, rec.pregnantRole)
            local line = Advisor.GetDialogueLine(snapshot, rec.concern)
            if actor and line and WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
                local said = WolfBond.PairedDialogue.say(actor, line, nil, { source = "family.pregnancy_support" })
                if said ~= false then
                    print("[WolfBondPregnancySupport] spoke line reason=" .. tostring(rec.reason) .. " speakerRole=" .. tostring(speakerRole))
                    return true
                end
                return false
            elseif actor and line and actor.Say then
                actor:Say(line)
                print("[WolfBondPregnancySupport] spoke fallback line reason=" .. tostring(rec.reason))
                return true
            end
            print("[WolfBondPregnancySupport] could not speak line")
            return false
        end
        
        function Advisor.ApplySupportEffects()
            if WolfBond.Config and WolfBond.Config.pregnancySupportAdvisorApplyEffects ~= true then return false, "disabled" end
            local snapshot = WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.GetSnapshot and WolfBond.FamilyStateHub.GetSnapshot() or nil
            local result = Advisor.Evaluate(snapshot)
            local rec = result and result.primary or nil
            if not rec or not rec.concern then return false, "no_concern" end
            if WolfBond and WolfBond.FamilyEffectsLedger and WolfBond.FamilyEffectsLedger.Apply then
                return WolfBond.FamilyEffectsLedger.Apply(snapshot, rec.concern)
            end
            return false, "ledger_missing"
        end
        
        function Advisor.OnFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
            if test then return end
            if not (WolfBond.Config and WolfBond.Config.pregnancySupportAdvisorContext == true) then return end
            if not context or not context.addOption then return end
            if not (WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord and WolfBond.BondIdentity.getActivePairRecord()) then return end
        
            local parent = context:addOption("Pregnancy Support", nil, nil)
            if context.getNew then
                local sub = context:getNew(context)
                context:addSubMenu(parent, sub)
                sub:addOption("Print Pregnancy Support Plan", nil, function() Advisor.Print() end)
                sub:addOption("Speak Pregnancy Support Line", nil, function() Advisor.TrySpeak() end)
                sub:addOption("Apply Pregnancy Support Effects", nil, function() Advisor.ApplySupportEffects() end)
            else
                context:addOption("Print Pregnancy Support Plan", nil, function() Advisor.Print() end)
                context:addOption("Speak Pregnancy Support Line", nil, function() Advisor.TrySpeak() end)
            end
        end
        
        local function installPriorityDecorator()
            if not (WolfBond.Config and WolfBond.Config.pregnancySupportAdvisorDecoratePriority == true) then return end
            local bridge = WolfBond and WolfBond.FamilyCarePriorityBridge
            if not bridge or not bridge.Decide or bridge.__pregnancySupportDecorated then return end
            local oldDecide = bridge.Decide
            bridge.Decide = function(snapshot)
                local concern = oldDecide(snapshot)
                return Advisor.DecorateConcern(snapshot, concern)
            end
            bridge.__pregnancySupportDecorated = true
            print("[WolfBondPregnancySupport] decorated FamilyCarePriorityBridge with pregnancy support advisor")
        end
        
        local function installSkillDecorator()
            if not (WolfBond.Config and WolfBond.Config.pregnancySupportAdvisorDecorateSkillAdvisor == true) then return end
            local skill = WolfBond and WolfBond.FamilySkillAdvisor
            if not skill or not skill.Decide or skill.__pregnancySupportDecorated then return end
            local oldDecide = skill.Decide
            skill.Decide = function(snapshot, concern)
                if concern and tostring(concern.primary or "") == "pregnancy" then
                    local supportDecision = Advisor.SkillDecision(snapshot, concern)
                    if supportDecision then return supportDecision, "pregnancy_support" end
                end
                return oldDecide(snapshot, concern)
            end
            skill.__pregnancySupportDecorated = true
            print("[WolfBondPregnancySupport] decorated FamilySkillAdvisor with pregnancy support controller choice")
        end
        
        local function installDialogueDecorator()
            local pack = WolfBond and WolfBond.FamilyDialoguePack
            if not pack or not pack.GetLine or pack.__pregnancySupportDecorated then return end
            local oldGetLine = pack.GetLine
            pack.GetLine = function(snapshot, concern, ctx)
                if concern and tostring(concern.primary or "") == "pregnancy" then
                    local line = Advisor.GetDialogueLine(snapshot, concern)
                    if line then return line end
                end
                return oldGetLine(snapshot, concern, ctx)
            end
            pack.__pregnancySupportDecorated = true
            print("[WolfBondPregnancySupport] decorated FamilyDialoguePack with pregnancy support lines")
        end
        
        function Advisor.OnGameStart()
            installPriorityDecorator()
            installSkillDecorator()
            installDialogueDecorator()
        end
        
        if Events and Events.OnGameStart and not Advisor.onGameStartRegistered then
            Events.OnGameStart.Add(Advisor.OnGameStart)
            Advisor.onGameStartRegistered = true
        end
        
        if Events and Events.OnFillWorldObjectContextMenu and not Advisor.onContextRegistered then
            -- HF41 retired hidden pregnancy-support debug context hook
            Advisor.onContextRegistered = true
        end
        
        -- Also attempt immediately for load orders where all family modules are already present.
        Advisor.OnGameStart()
        
        print("[WolfBondPregnancySupport] loaded " .. tostring(Advisor.version) .. " prompt/effects/dialogue only; no pathing/no timed actions/no animations/no pregnancy-birth-baby mutation/no model mutation")
        return Advisor
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 033: ZZZZ_WolfBond_PregnancySupportAdvisor.lua =====
-- ===== BEGIN ABSORBED SOURCE 041: ZZZZZZZ_WolfBond_v1_4_FamilyStatusBoard.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond Family Status / Needs Board
        -- WolfForge v1.4
        --
        -- Purpose:
        --   Read-only overview for the consolidated family systems:
        --     * spouse state
        --     * pregnancy/postpartum support
        --     * managed/untreated wounds
        --     * baby/child care pressure
        --     * supply readiness
        --     * current care priority and switch recommendation
        --
        -- Safety:
        --   No pathing, no timed actions, no animations, no pregnancy/birth/baby mutation,
        --   no body/model mutation. Traversal catch-up is not touched.
        
        WolfBond = WolfBond or {}
        WolfBond.FamilyStatusBoard = WolfBond.FamilyStatusBoard or {}
        
        local Board = WolfBond.FamilyStatusBoard
        Board.version = "v1.8-menu-item-recipe-distribution-polish-readonly"
        
        WolfBond.Config = WolfBond.Config or {}
        if WolfBond.Config.familyStatusBoardContext == nil then WolfBond.Config.familyStatusBoardContext = false end -- v1.7b: hidden; use WolfBond Core v1.7b menu
        if WolfBond.Config.familyStatusBoardDebug == nil then WolfBond.Config.familyStatusBoardDebug = false end
        
        local function log(msg)
            if WolfBond.Config and WolfBond.Config.familyStatusBoardDebug == true then
                print("[WolfBondFamilyStatusBoard] " .. tostring(msg))
            end
        end
        
        local function safe(label, fn, fallback)
            local ok, a, b, c = pcall(fn)
            if ok then
                if a == nil then return fallback end
                return a, b, c
            end
            print("[WolfBondFamilyStatusBoard] safe failed " .. tostring(label) .. " err=" .. tostring(a))
            return fallback
        end
        
        local function n(value, fallback)
            if type(value) == "number" then return value end
            if type(value) == "string" then
                local ok, result = pcall(function() return tonumber(value) end)
                if ok and result ~= nil then return result end
            end
            return fallback or 0
        end
        
        local function scoreText(value)
            if value == true then return "yes" end
            if value == false or value == nil then return "0" end
            return tostring(n(value, 0))
        end
        
        
        local function yn(value)
            if value == true then return "yes" end
            return "no"
        end
        
        local function short(value, fallback)
            if value == nil then return fallback or "none" end
            local s = tostring(value)
            if s == "" then return fallback or "none" end
            return s
        end
        
        local function pct(value)
            value = n(value, 0)
            if value <= 1 then return tostring(math.floor(value * 100 + 0.5)) .. "%" end
            return tostring(math.floor(value + 0.5))
        end
        
        local function needLabel(value)
            value = n(value, 0)
            if value >= 0.75 then return "CRITICAL" end
            if value >= 0.45 then return "watch" end
            if value > 0 then return "notice" end
            return "ok"
        end
        
        local function concat(list, sep)
            if type(list) ~= "table" then return "" end
            local out = {}
            for i = 1, #list do
                if list[i] ~= nil and tostring(list[i]) ~= "" then out[#out + 1] = tostring(list[i]) end
            end
            if #out == 0 then return "" end
            return table.concat(out, sep or ", ")
        end
        
        local function block(snapshot, role)
            if not snapshot then return nil end
            if role == "spouseA" then return snapshot.spouseA end
            if role == "spouseB" then return snapshot.spouseB end
            return nil
        end
        
        local function roleRecord(roles, role)
            if not roles then return nil end
            if role == "spouseA" then return roles.spouseA end
            if role == "spouseB" then return roles.spouseB end
            return nil
        end
        
        local function describeMedical(b)
            if not b then return "unknown" end
            local h = b.health or {}
            if h.hasCurrentWound == true or n(h.currentWounds, 0) > 0 then
                return "UNTREATED wound=" .. tostring(n(h.currentWounds, 0)) .. " bleeding=" .. tostring(n(h.bleedingParts, 0)) .. " bite=" .. tostring(n(h.bittenParts, 0))
            end
            if h.hasWoundFollowup == true or n(h.woundFollowupParts, 0) > 0 then
                return "follow-up dressing=" .. tostring(n(h.woundFollowupParts, 0)) .. " source=" .. short(h.woundCareSource, "unknown")
            end
            if h.hasManagedWound == true or n(h.managedWoundParts, 0) > 0 then
                return "managed/bandaged=" .. tostring(n(h.managedWoundParts, 0)) .. " source=" .. short(h.woundCareSource, "unknown")
            end
            if n(h.overallHealth, 100) < 70 then return "low health " .. pct(h.overallHealth) end
            if n(h.pain, 0) > 0.55 then return "pain watch " .. pct(h.pain) end
            if n(h.sickness, 0) > 0.45 then return "sickness watch " .. pct(h.sickness) end
            if n(h.respiratoryExposure, 0) >= 35 then return "respiratory exposure " .. tostring(n(h.respiratoryExposure, 0)) end
            if n(h.giSymptomLevel, 0) >= 35 then return "GI symptoms " .. tostring(n(h.giSymptomLevel, 0)) end
            return "ok"
        end
        
        local function describePregnancy(b)
            if not b then return "none" end
            local p = b.pregnancy or {}
            if p.laborPending == true then return "labor/support needed" end
            if p.postpartum == true then return "postpartum day " .. tostring(n(p.postpartumDay, 0)) end
            if p.active == true then
                return "pregnant " .. short(p.stage, "active") .. " month=" .. tostring(n(p.month, 0)) .. " trimester=" .. tostring(n(p.trimester, 0))
            end
            return "none"
        end
        
        local function describeBaby(b)
            if not b then return "none" end
            local baby = b.baby or {}
            if n(baby.count, 0) <= 0 then return "none" end
            local parts = {
                "count=" .. tostring(n(baby.count, 0)),
                "hungry=" .. tostring(n(baby.hungryCount, 0)),
                "diaper=" .. tostring(n(baby.diaperNeedCount, 0)),
                "temp=" .. tostring(n(baby.temperatureNeedCount, 0)),
                "crying=" .. tostring(n(baby.cryingCount, 0))
            }
            if baby.worstCryingReason then parts[#parts + 1] = "reason=" .. tostring(baby.worstCryingReason) end
            return concat(parts, " ")
        end
        
        local function describeChild(b)
            if not b then return "none" end
            local child = b.child or {}
            if n(child.count, 0) <= 0 then return "none" end
            local parts = {
                "count=" .. tostring(n(child.count, 0)),
                "youngest=" .. short(child.youngestStage, "?"),
                "stress=" .. tostring(n(child.highestStress, 0)),
                "comfort=" .. tostring(n(child.highestComfort, 0))
            }
            if child.latestName then parts[#parts + 1] = "name=" .. tostring(child.latestName) end
            return concat(parts, " ")
        end
        
        local function describeNeeds(b)
            if not b then return "unknown" end
            local needs = b.needs or {}
            return "medical=" .. needLabel(needs.medical)
                .. " hunger=" .. pct(needs.hunger)
                .. " thirst=" .. pct(needs.thirst)
                .. " rest=" .. needLabel(needs.rest)
                .. " hygiene=" .. needLabel(needs.hygiene)
                .. " family=" .. needLabel(needs.familyCare)
        end
        
        local function describeRole(rec)
            if not rec then return "unknown" end
            local role = short(rec.primaryRole, "none")
            local reasons = concat(rec.reasons or {}, ",")
            if reasons ~= "" then role = role .. " (" .. reasons .. ")" end
            return role
        end
        
        local function describeSupplies(rec)
            if not rec or not rec.scores then return "unknown" end
            local s = rec.scores
            return "med=" .. scoreText(s.medicalSupplies)
                .. " food=" .. scoreText(s.foodSupplies)
                .. " water=" .. scoreText(s.waterSupplies)
                .. " baby=" .. scoreText(s.babySupplies)
                .. " weapons=" .. scoreText(s.weaponCount)
                .. " doctor=" .. scoreText(s.doctor)
                .. " cooking=" .. scoreText(s.cooking)
        end
        
        local function getSnapshot(refresh)
            local hub = WolfBond and WolfBond.FamilyStateHub
            if not hub then return nil, "missing_family_state_hub" end
            if refresh and hub.Update then
                local snap, reason = safe("FamilyStateHub.Update", function() return hub.Update("FamilyStatusBoard") end, nil)
                if snap then return snap, "updated" end
                return nil, reason or "update_failed"
            end
            if hub.GetSnapshot then
                local snap = safe("FamilyStateHub.GetSnapshot", function() return hub.GetSnapshot() end, nil)
                if snap then return snap, "cached" end
            end
            if hub.Update then
                local snap, reason = safe("FamilyStateHub.UpdateFallback", function() return hub.Update("FamilyStatusBoardFallback") end, nil)
                if snap then return snap, "updated" end
                return nil, reason or "update_failed"
            end
            return nil, "no_snapshot_api"
        end
        
        function Board.Build(refresh)
            local snapshot, reason = getSnapshot(refresh == true)
            if not snapshot then
                return nil, reason or "missing_snapshot"
            end
        
            local concern = nil
            if WolfBond and WolfBond.FamilyCarePriorityBridge and WolfBond.FamilyCarePriorityBridge.Decide then
                concern = safe("FamilyCarePriorityBridge.Decide", function() return WolfBond.FamilyCarePriorityBridge.Decide(snapshot) end, nil)
            end
        
            local roles = nil
            if WolfBond and WolfBond.FamilyRoleAdvisor and WolfBond.FamilyRoleAdvisor.Decide then
                roles = safe("FamilyRoleAdvisor.Decide", function() return WolfBond.FamilyRoleAdvisor.Decide(snapshot) end, nil)
            end
        
            local skill = nil
            if concern and WolfBond and WolfBond.FamilySkillAdvisor and WolfBond.FamilySkillAdvisor.Decide then
                skill = safe("FamilySkillAdvisor.Decide", function() return WolfBond.FamilySkillAdvisor.Decide(snapshot, concern) end, nil)
            end
        
            local pregnancy = nil
            if WolfBond and WolfBond.PregnancySupportAdvisor and WolfBond.PregnancySupportAdvisor.Evaluate then
                pregnancy = safe("PregnancySupportAdvisor.Evaluate", function() return WolfBond.PregnancySupportAdvisor.Evaluate(snapshot) end, nil)
            end
        
            local board = {
                version = Board.version,
                snapshot = snapshot,
                concern = concern,
                roles = roles,
                skill = skill,
                pregnancy = pregnancy,
                promptOnly = true,
                movementAllowed = false,
                traversalCatchupMayStillRunForFollowFormation = true,
                timedActionsAllowed = false,
                animationAllowed = false,
                pregnancyMutationAllowed = false,
                birthMutationAllowed = false,
                babyMutationAllowed = false,
                modelMutationAllowed = false
            }
        
            Board.lastBoard = board
            return board, "ok"
        end
        
        local function printPair(board)
            local snapshot = board.snapshot or {}
            local pair = snapshot.pair or {}
            local sit = snapshot.situation or {}
            print("Pair: " .. short(pair.spouseAName, "Spouse A") .. " + " .. short(pair.spouseBName, "Spouse B")
                .. " | distance=" .. tostring(n(pair.distance, 0))
                .. " band=" .. short(pair.proximityBand, "unknown")
                .. " sameRoom=" .. yn(pair.sameRoom)
                .. " sameBuilding=" .. yn(pair.sameBuilding))
            print("Environment: rain=" .. yn(sit.raining)
                .. " tempC=" .. tostring(n(sit.temperatureC, 0))
                .. " dark=" .. yn(sit.dark)
                .. " breachDanger=" .. yn(sit.breachDanger)
                .. " environmentStress=" .. tostring(n(sit.environmentStress, 0)))
        end
        
        local function printActorLine(snapshot, roles, role)
            local b = block(snapshot, role)
            local r = roleRecord(roles, role)
            if not b then
                print(role .. ": unavailable")
                return
            end
            print(short(b.name, role) .. " [" .. role .. "]")
            print("  needs: " .. describeNeeds(b))
            print("  medical: " .. describeMedical(b))
            print("  pregnancy: " .. describePregnancy(b))
            print("  baby: " .. describeBaby(b))
            print("  child: " .. describeChild(b))
            print("  role: " .. describeRole(r))
            print("  supplies: " .. describeSupplies(r))
        end
        
        local function printConcern(board)
            local c = board.concern or {}
            print("Current concern: primary=" .. short(c.primary, "none")
                .. " reason=" .. short(c.reason, "none")
                .. " urgency=" .. short(c.urgency, "none")
                .. " target=" .. short(c.targetRole, "none")
                .. " action=" .. short(c.suggestedAction, "notice")
                .. " behavior=" .. short(c.suggestedBehavior, "dialogue_only")
                .. " promptEligible=" .. yn(c.promptEligible))
            local skill = board.skill or {}
            if skill and skill.name then
                print("Switch advisor: controller=" .. tostring(skill.name)
                    .. " role=" .. short(skill.role, "none")
                    .. " action=" .. short(skill.action, "none")
                    .. " reason=" .. short(skill.reason, "none")
                    .. " score=" .. tostring(n(skill.score, 0))
                    .. " margin=" .. tostring(n(skill.margin, 0)))
                local reasons = concat(skill.reasons or {}, ",")
                if reasons ~= "" then print("  advisor reasons: " .. reasons) end
            else
                print("Switch advisor: no switch recommended / no actionable concern")
            end
        end
        
        local function actorNameFromRole(snapshot, role, fallback)
            local b = block(snapshot, role)
            if b and b.name then return tostring(b.name) end
            return fallback or "spouse"
        end
        
        local function printPregnancySupport(board)
            local p = board.pregnancy
            if not p or not p.primary then
                print("Pregnancy support: none active")
                return
            end
            local rec = p.primary
            local role = rec.role or (board.concern and board.concern.targetRole) or (board.skill and board.skill.role) or "unknown"
            local actor = rec.name or rec.controllerName or (board.skill and board.skill.name) or actorNameFromRole(board.snapshot, role, "spouse")
            print("Pregnancy support: role=" .. short(role, "unknown")
                .. " actor=" .. short(actor, "spouse")
                .. " action=" .. short(rec.action, "support")
                .. " urgency=" .. short(rec.urgency, "none")
                .. " needs=" .. concat(rec.needs or {}, ","))
            if rec.controllerName then
                print("  recommended controller=" .. tostring(rec.controllerName)
                    .. " reason=" .. short(rec.controllerReason, "support"))
            end
        end
        
        function Board.PrintBoard(refresh)
            local board, reason = Board.Build(refresh == true)
            print("===== WolfBond Family Status / Needs Board " .. tostring(Board.version) .. " =====")
            if not board then
                print("No board: " .. tostring(reason))
                print("===== End WolfBond Family Status / Needs Board =====")
                return false
            end
            printPair(board)
            printActorLine(board.snapshot, board.roles, "spouseA")
            printActorLine(board.snapshot, board.roles, "spouseB")
            local fam = board.snapshot.family or {}
            print("Family totals: care=" .. needLabel(fam.careNeed)
                .. " medical=" .. needLabel(fam.medicalNeed)
                .. " hygiene=" .. needLabel(fam.hygieneNeed)
                .. " rest=" .. needLabel(fam.restNeed)
                .. " protection=" .. needLabel(fam.protectionNeed)
                .. " babies=" .. tostring(n(fam.babyCount, 0))
                .. " children=" .. tostring(n(fam.childCount, 0))
                .. " recommendation=" .. short(fam.relaxRecommendation, "hold"))
            printConcern(board)
            printPregnancySupport(board)
            print("Safety: promptOnly=true movement=false timedActions=false animations=false pregnancyMutation=false birthMutation=false babyMutation=false modelMutation=false traversalCatchupPreserved=true")
            print("===== End WolfBond Family Status / Needs Board =====")
            return true
        end
        
        function Board.PrintRecommendation(refresh)
            local board, reason = Board.Build(refresh == true)
            print("===== WolfBond Family Current Recommendation " .. tostring(Board.version) .. " =====")
            if not board then
                print("No recommendation: " .. tostring(reason))
                print("===== End WolfBond Family Current Recommendation =====")
                return false
            end
            printConcern(board)
            local fam = board.snapshot and board.snapshot.family or {}
            print("Family recommendation=" .. short(fam.relaxRecommendation, "hold")
                .. " care=" .. needLabel(fam.careNeed)
                .. " medical=" .. needLabel(fam.medicalNeed)
                .. " rest=" .. needLabel(fam.restNeed)
                .. " hygiene=" .. needLabel(fam.hygieneNeed)
                .. " protection=" .. needLabel(fam.protectionNeed))
            print("===== End WolfBond Family Current Recommendation =====")
            return true
        end
        
        function Board.PrintSupplyReadiness(refresh)
            local board, reason = Board.Build(refresh == true)
            print("===== WolfBond Family Supply Readiness " .. tostring(Board.version) .. " =====")
            if not board then
                print("No supply board: " .. tostring(reason))
                print("===== End WolfBond Family Supply Readiness =====")
                return false
            end
            local roles = board.roles or {}
            local a = roleRecord(roles, "spouseA")
            local b = roleRecord(roles, "spouseB")
            print(short((board.snapshot.spouseA or {}).name, "Spouse A") .. ": " .. describeSupplies(a))
            print(short((board.snapshot.spouseB or {}).name, "Spouse B") .. ": " .. describeSupplies(b))
            print("Note: this is read-only. It does not move supplies or equip items.")
            print("===== End WolfBond Family Supply Readiness =====")
            return true
        end
        
        function Board.PrintSafetyFlags()
            print("===== WolfBond Family Status Board Safety Flags " .. tostring(Board.version) .. " =====")
            print("pathing=false")
            print("timedActions=false")
            print("animations=false")
            print("pregnancyMutation=false")
            print("birthMutation=false")
            print("babyMutation=false")
            print("modelMutation=false")
            print("traversalCatchupPreserved=true")
            print("safehouseWeaponRulesUntouched=true")
            print("===== End WolfBond Family Status Board Safety Flags =====")
            return true
        end
        
        
        local function methodBool(obj, methodName)
            if not obj or not methodName then return false end
            local fn = obj[methodName]
            if type(fn) ~= "function" then return false end
            local ok, result = pcall(function() return fn(obj) end)
            if ok and result == true then return true end
            return false
        end
        
        local function scanInventoryForBabies(container, out, seen, depth)
            out = out or {}
            seen = seen or {}
            depth = depth or 0
            if depth > 4 or not container or seen[container] then return out end
            seen[container] = true
            if not container.getItems then return out end
            local items = container:getItems()
            if not items then return out end
            for i = 0, items:size() - 1 do
                local item = items:get(i)
                if item then
                    local isBaby = false
                    if WolfBondBabyCare and WolfBondBabyCare.IsBabyOrCarrier then
                        local ok, result = pcall(function() return WolfBondBabyCare.IsBabyOrCarrier(item) end)
                        isBaby = ok and result == true
                    end
                    if isBaby then out[#out + 1] = item end
                    local isContainerItem = false
                    if item.IsInventoryContainer then
                        local ok, result = pcall(function() return item:IsInventoryContainer() end)
                        isContainerItem = ok and result == true
                    elseif item.isInventoryContainer then
                        local ok, result = pcall(function() return item:isInventoryContainer() end)
                        isContainerItem = ok and result == true
                    end
                    if isContainerItem and item.getInventory then
                        local child = item:getInventory()
                        if child then scanInventoryForBabies(child, out, seen, depth + 1) end
                    end
                end
            end
            return out
        end
        
        function Board.PrintBabyAlarmRemovalStatus()
            print("===== WolfBond Clean Baby Object Status " .. tostring(Board.version) .. " =====")
            if not (WolfBondBabyCare and WolfBondBabyCare.IsBabyOrCarrier) then
                print("BabyCare API unavailable; cannot scan baby items.")
                print("===== End WolfBond Clean Baby Object Status =====")
                return false
            end
            local player = getPlayer and getPlayer() or nil
            if not player or not player.getInventory then
                print("No player inventory available.")
                print("===== End WolfBond Clean Baby Object Status =====")
                return false
            end
            local babies = scanInventoryForBabies(player:getInventory(), {}, {}, 0)
            local alarmSet = 0
            local ringing = 0
            local legacyMethods = 0
            local alarmSuppressedFlag = 0
            print("babyItems=" .. tostring(#babies))
            for i = 1, #babies do
                local item = babies[i]
                local fullType = item.getFullType and item:getFullType() or "unknown"
                local name = item.getDisplayName and item:getDisplayName() or fullType
                local md = item.getModData and item:getModData() or {}
                local hasMethods = (type(item.setAlarmSet) == "function") or (type(item.setRinging) == "function") or (type(item.stopRinging) == "function")
                local isSet = methodBool(item, "isAlarmSet") or methodBool(item, "isAlarm")
                local isRing = methodBool(item, "isRinging")
                if hasMethods then legacyMethods = legacyMethods + 1 end
                if isSet then alarmSet = alarmSet + 1 end
                if isRing then ringing = ringing + 1 end
                if md and (md.WolfBondBabyCareAlarmDisabled == true or md.alarmDisabledByWolfBond == true) then alarmSuppressedFlag = alarmSuppressedFlag + 1 end
                if i <= 20 then
                    print("baby[" .. tostring(i) .. "] name=" .. tostring(name)
                        .. " type=" .. tostring(fullType)
                        .. " alarmSet=" .. yn(isSet)
                        .. " ringing=" .. yn(isRing)
                        .. " alarmClassMethods=" .. yn(hasMethods)
                        .. " alarmSuppressedFlag=" .. yn(md and (md.WolfBondBabyCareAlarmDisabled == true or md.alarmDisabledByWolfBond == true)))
                end
            end
            print("summary alarmSet=" .. tostring(alarmSet)
                .. " ringing=" .. tostring(ringing)
                .. " alarmClassMethods=" .. tostring(legacyMethods)
                .. " alarmSuppressedFlag=" .. tostring(alarmSuppressedFlag))
            local cfg = WolfBondBabyCare and WolfBondBabyCare.Config or {}
            print("crySoundName=" .. tostring(cfg.crySoundName or "WolfBondBabyCry")
                .. " fallback=" .. tostring(cfg.crySoundFallbackName or "Cry")
                .. " cooldownSeconds=" .. tostring(cfg.crySoundCooldownSeconds or 55)
                .. " soundSource=lua_emitter_not_alarm_clock")
            if alarmSet > 0 or ringing > 0 then
                print("status=watch : a baby item still exposes active alarm state; this should not happen for new v1.6c normal baby objects.")
            else
                print("status=ok : no active alarm state detected. New baby objects should also report alarmClassMethods=0. Crying uses Lua sound events, not alarms.")
            end
            print("Safety: read-only report; no pathing/no timed actions/no animations/no baby-state mutation/no model mutation.")
            print("===== End WolfBond Clean Baby Object Status =====")
            return true
        end
        
        
        
        function Board.PrintNoProviderFamilyItemStatus()
            print("===== WolfBond No-Provider Family Item Stand-ins " .. tostring(Board.version) .. " =====")
            local required = {
                "WolfBond.BabyWrapped",
                "WolfBond.BottleMilk",
                "WolfBond.BottleEmpty",
                "WolfBond.Formula",
                "WolfBond.Diaper",
                "WolfBond.DiaperPack",
                "WolfBond.BabyFoodJar",
                "WolfBond.ChildProfile",
                "WolfBond.PlushToy",
                "WolfBond.DrawingSupplies",
                "WolfBond.ToyMedicalKit",
                "WolfBond.BuildingBlocks",
                "WolfBond.ToyCar",
                "WolfBond.DollFigure",
                "WolfBond.BallToy",
                "WolfBond.PictureBook",
                "WolfBond.ToyTools",
            }
            local missing = 0
            for _, fullType in ipairs(required) do
                local ok = false
                if ScriptManager and ScriptManager.instance and ScriptManager.instance.FindItem then
                    local found = ScriptManager.instance:FindItem(fullType)
                    ok = found ~= nil
                end
                if not ok then missing = missing + 1 end
                print(tostring(fullType) .. "=" .. (ok and "ok" or "missing"))
            end
            print("delayed=WolfBond.BabyCarrierEmpty,WolfBond.BabyCarrierFilled reason=carrier mechanics disabled")
            print("mechanics=BabyCare recognizes WolfBond.BabyWrapped; FamilyProvide recognizes WolfBond bottles/food/diapers; GearCare/SupplyIntake classify baby/child supplies")
            print("Safety: read-only report; no pathing/no timed actions/no animations/no baby-state mutation/no model mutation.")
            print("===== End WolfBond No-Provider Family Item Stand-ins =====")
            return missing == 0
        end
        
        
        function Board.AddV17aFamilyItemTestKit()
            local player = getPlayer and getPlayer() or nil
            if WolfBondBabyCare and WolfBondBabyCare.DebugSpawner and WolfBondBabyCare.DebugSpawner.AddV17aFamilyItemTestKit then
                return WolfBondBabyCare.DebugSpawner.AddV17aFamilyItemTestKit(player)
            end
            print("[WolfBondFamilyStatusBoard] v1.7a item test unavailable: WolfBondBabyCare.DebugSpawner missing")
            return false
        end
        
        function Board.AddV17aBabyCareItemTestKit()
            local player = getPlayer and getPlayer() or nil
            if WolfBondBabyCare and WolfBondBabyCare.DebugSpawner and WolfBondBabyCare.DebugSpawner.AddV17aBabyCareItemTestKit then
                return WolfBondBabyCare.DebugSpawner.AddV17aBabyCareItemTestKit(player)
            end
            print("[WolfBondFamilyStatusBoard] v1.7a baby-care item test unavailable: WolfBondBabyCare.DebugSpawner missing")
            return false
        end
        
        function Board.AddV17aChildItemTestKit()
            local player = getPlayer and getPlayer() or nil
            if WolfBondBabyCare and WolfBondBabyCare.DebugSpawner and WolfBondBabyCare.DebugSpawner.AddV17aChildItemTestKit then
                return WolfBondBabyCare.DebugSpawner.AddV17aChildItemTestKit(player)
            end
            print("[WolfBondFamilyStatusBoard] v1.7a child item test unavailable: WolfBondBabyCare.DebugSpawner missing")
            return false
        end
        
        function Board.PrintV17aDebugMenuAudit()
            print("===== WolfBond v1.7a Debug / Context Menu Audit =====")
            print("currentTestRoot=WolfBond Family Status Board -> Debug Details -> Current v1.7a Tests")
            print("currentTestName=Add v1.7a Family Item Test Kit")
            print("currentTestItems=WolfBond.BabyWrapped,BottleMilk,BottleEmpty,Formula,Diaper,DiaperPack,BabyFoodJar,ChildProfile,PlushToy,DrawingSupplies,ToyMedicalKit,BuildingBlocks,ToyCar,DollFigure,BallToy,PictureBook,ToyTools")
            print("hiddenContextRoot=WolfBondBabyCare.DebugSpawner.ContextEnabled=false")
            print("hiddenLegacyRoot=legacy build-test roots pruned; use TDDUP Dev Tools for active testing")
            print("doNotUse=WolfBondBabyCare.Baby_01/Baby_02/etc for release save testing; use WolfBond.BabyWrapped")
            print("standardForFutureBuilds=Active testing lives in TDDUP Dev Tools; Family Status Board remains status/read-only.")
            print("Safety: audit is print-only.")
            print("===== End WolfBond v1.7a Debug / Context Menu Audit =====")
            return true
        end
        
        function Board.OnFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
            if test then return end
            if not (WolfBond.Config and WolfBond.Config.familyStatusBoardContext == true) then return end
            if not context or not context.addOption then return end
            if not (WolfBond and WolfBond.FamilyStateHub) then return end
        
            local root = context:addOption("Family Status Board", nil, nil)
            if root and ISContextMenu and ISContextMenu.getNew and context.addSubMenu then
                local sub = ISContextMenu:getNew(context)
                context:addSubMenu(root, sub)
                sub:addOption("Print Family Status / Needs Board", nil, function() Board.PrintBoard(true) end)
                sub:addOption("Print Current Recommendation", nil, function() Board.PrintRecommendation(true) end)
                sub:addOption("Print Supply Readiness", nil, function() Board.PrintSupplyReadiness(true) end)
        
                sub:addOption("Print Safety Flags", nil, function() Board.PrintSafetyFlags() end)
                sub:addOption("Print Clean Baby Object / Cry Audio Status", nil, function() Board.PrintBabyAlarmRemovalStatus() end)
                sub:addOption("Refresh Board Cache", nil, function()
                    local _, reason = Board.Build(true)
                    print("[WolfBondFamilyStatusBoard] refresh=" .. tostring(reason))
                end)
            else
                context:addOption("Print Family Status Board", nil, function() Board.PrintBoard(true) end)
            end
        end
        
        if Events and Events.OnFillWorldObjectContextMenu and not Board.onContextRegistered then
            -- HF41 retired hidden family-status-board debug context hook
            Board.onContextRegistered = true
        end
        
        print("[WolfBondFamilyStatusBoard] loaded " .. tostring(Board.version) .. " status board; active testing moved to TDDUP Dev Tools; no pathing/no timed actions/no animations/no pregnancy-birth-baby mutation/no model mutation")
        return Board
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 041: ZZZZZZZ_WolfBond_v1_4_FamilyStatusBoard.lua =====
-- ===== BEGIN ABSORBED SOURCE 042: ZZZZZZZZ_WolfBond_v1_9_FamilyEmotionHub.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond Family Emotion Hub
        -- WolfForge v1.9 Emotional Bond Signal Layer
        --
        -- Purpose:
        --   Translate the already-stable Family State Hub facts into one shared
        --   couple-level emotional state for dialogue, effects, and future personality work.
        --
        -- Safety:
        --   Read/advisory only. No pathing, no timed actions, no animations, no pregnancy,
        --   birth, baby, item, body, or model mutation.
        
        WolfBond = WolfBond or {}
        WolfBond.FamilyEmotionHub = WolfBond.FamilyEmotionHub or {}
        WolfBond.Config = WolfBond.Config or {}
        
        local Hub = WolfBond.FamilyEmotionHub
        Hub.version = "v1.9-emotional-bond-signal-layer"
        Hub.tick = Hub.tick or 0
        Hub.lastState = Hub.lastState or nil
        
        if WolfBond.Config.familyEmotionHubEnabled == nil then WolfBond.Config.familyEmotionHubEnabled = true end
        if WolfBond.Config.familyEmotionHubDebug == nil then WolfBond.Config.familyEmotionHubDebug = false end
        if WolfBond.Config.familyEmotionHubTickInterval == nil then WolfBond.Config.familyEmotionHubTickInterval = 1200 end
        if WolfBond.Config.familyEmotionHubDialogueEnabled == nil then WolfBond.Config.familyEmotionHubDialogueEnabled = true end
        if WolfBond.Config.familyEmotionHubPatchDialoguePack == nil then WolfBond.Config.familyEmotionHubPatchDialoguePack = true end
        
        local MEMORY_KEY = "WolfBond_FamilyEmotionHub_v1_9"
        
        local function log(msg)
            if WolfBond.Config and WolfBond.Config.familyEmotionHubDebug == true then
                print("[WolfBondFamilyEmotionHub] " .. tostring(msg))
            end
        end
        
        local function safe(label, fn, fallback)
            local ok, a, b, c = pcall(fn)
            if ok then
                if a == nil then return fallback end
                return a, b, c
            end
            if WolfBond.Config and WolfBond.Config.familyEmotionHubDebug == true then
                print("[WolfBondFamilyEmotionHub] safe failed " .. tostring(label) .. " err=" .. tostring(a))
            end
            return fallback
        end
        
        local function n(value, fallback)
            if type(value) == "number" then return value end
            if type(value) == "string" then
                local parsed = tonumber(value)
                if parsed ~= nil then return parsed end
                local first = value:match("[-+]?%d+%.?%d*")
                if first then
                    parsed = tonumber(first)
                    if parsed ~= nil then return parsed end
                end
            end
            local ok, text = pcall(function() return tostring(value) end)
            if ok and type(text) == "string" then
                local first = text:match("[-+]?%d+%.?%d*")
                if first then
                    local parsed = tonumber(first)
                    if parsed ~= nil then return parsed end
                end
            end
            return fallback or 0
        end
        
        local function clamp(v, lo, hi)
            v = n(v, 0)
            if v < lo then return lo end
            if v > hi then return hi end
            return v
        end
        
        local function round1(v)
            return math.floor(n(v, 0) * 10 + 0.5) / 10
        end
        
        local function normalizeScore(v, fallback)
            v = n(v, fallback or 0)
            if v <= 1 and v >= -1 then return clamp(v * 100, 0, 100) end
            return clamp(v, 0, 100)
        end
        
        local function memory()
            if ModData and ModData.getOrCreate then
                local data = safe("ModData.getOrCreate", function() return ModData.getOrCreate(MEMORY_KEY) end, nil)
                if type(data) == "table" then return data end
            end
            Hub.__memory = Hub.__memory or {}
            return Hub.__memory
        end
        
        local function nowHours()
            if WolfBond and WolfBond.nowHours then return WolfBond.nowHours() end
            if getGameTime then
                local gt = safe("getGameTime", function() return getGameTime() end, nil)
                if gt and gt.getWorldAgeHours then
                    return n(safe("getWorldAgeHours", function() return gt:getWorldAgeHours() end, 0), 0)
                end
            end
            return os and os.time and (os.time() / 3600) or 0
        end
        
        local EMOTION_KEYS = {
            "love",
            "trust",
            "stress",
            "fear",
            "desire",
            "comfort",
            "resentment",
            "protectiveness",
            "family_security",
            "separation_distress",
        }
        
        local BASELINE = {
            love = 55,
            trust = 55,
            stress = 12,
            fear = 8,
            desire = 35,
            comfort = 45,
            resentment = 0,
            protectiveness = 35,
            family_security = 40,
            separation_distress = 0,
        }
        
        local function copyBaseline()
            local t = {}
            for _, k in ipairs(EMOTION_KEYS) do t[k] = BASELINE[k] or 0 end
            return t
        end
        
        local function add(target, signals, label, source, deltas, meta)
            if type(deltas) ~= "table" then return end
            local changed = false
            for k, v in pairs(deltas) do
                if target[k] ~= nil and n(v, 0) ~= 0 then
                    target[k] = clamp(n(target[k], 0) + n(v, 0), 0, 100)
                    changed = true
                end
            end
            if changed then
                signals[#signals + 1] = {
                    label = tostring(label or "signal"),
                    source = tostring(source or "unknown"),
                    deltas = deltas,
                    meta = meta or {},
                }
            end
        end
        
        local function blockName(block)
            if not block then return "spouse" end
            return tostring(block.name or block.role or "spouse")
        end
        
        local function relationshipAverage(snapshot, field, fallback)
            local total, count = 0, 0
            for _, role in ipairs({"spouseA", "spouseB"}) do
                local b = snapshot and snapshot[role]
                local r = b and b.relationship
                if r and r[field] ~= nil then
                    total = total + normalizeScore(r[field], fallback or 0)
                    count = count + 1
                end
            end
            if count == 0 then return fallback or 0 end
            return total / count
        end
        
        local function scanBlock(target, signals, snapshot, block)
            if not block then return end
            local name = blockName(block)
            local needs = block.needs or {}
            local pregnancy = block.pregnancy or {}
            local baby = block.baby or {}
            local child = block.child or {}
            local health = block.health or {}
            local hygiene = block.hygiene or {}
        
            local med = n(needs.medical, 0)
            if med > 0.05 then
                add(target, signals, "medical pressure", "health", {
                    stress = med * 14,
                    fear = med * 12,
                    protectiveness = med * 15,
                    comfort = -med * 6,
                }, { actor = name, need = med })
            end
        
            local rest = n(needs.rest, 0)
            if rest > 0.05 then
                add(target, signals, "exhaustion", "health", {
                    stress = rest * 12,
                    comfort = -rest * 10,
                    resentment = rest * 2,
                }, { actor = name, need = rest })
            end
        
            local hunger = n(needs.hunger, 0)
            local thirst = n(needs.thirst, 0)
            if hunger > 0.5 or thirst > 0.5 then
                local pressure = math.max(hunger, thirst)
                add(target, signals, "basic needs pressure", "health", {
                    stress = pressure * 8,
                    fear = pressure * 3,
                    comfort = -pressure * 4,
                }, { actor = name, hunger = hunger, thirst = thirst })
            end
        
            local hygieneNeed = n(needs.hygiene, 0)
            if hygieneNeed > 0.05 or hygiene.needsHygiene == true then
                add(target, signals, "hygiene discomfort", "hygiene", {
                    stress = 6,
                    comfort = -12,
                    desire = -10,
                }, { actor = name })
            end
        
            if pregnancy.active == true then
                local late = (tostring(pregnancy.stage or ""):find("late") ~= nil) or n(pregnancy.month, 0) >= 7
                add(target, signals, "pregnancy support", "pregnancy", {
                    protectiveness = late and 18 or 12,
                    family_security = 8,
                    comfort = 8,
                    stress = late and 8 or 4,
                    trust = 4,
                }, { actor = name, stage = pregnancy.stage or pregnancy.month or "pregnancy" })
            end
        
            if pregnancy.postpartum == true then
                add(target, signals, "postpartum recovery", "pregnancy", {
                    protectiveness = 16,
                    comfort = 9,
                    family_security = 10,
                    stress = 6,
                    trust = 4,
                }, { actor = name })
            end
        
            local babyCount = n(baby.count, 0)
            local babyNeed = n(baby.careNeed, 0)
            if babyCount > 0 or baby.hasBaby == true then
                add(target, signals, "baby bond", "babycare", {
                    family_security = 12 + math.min(babyCount, 3) * 3,
                    protectiveness = 10,
                    love = 6,
                    stress = babyNeed * 16,
                    comfort = babyNeed > 0.45 and -6 or 5,
                }, { actor = name, count = babyCount, need = babyNeed })
            end
        
            local childCount = n(child.count, 0)
            local childNeed = n(child.careNeed, 0)
            if childCount > 0 then
                add(target, signals, "child bond", "childhood", {
                    family_security = 10 + math.min(childCount, 3) * 3,
                    love = 5,
                    protectiveness = 7,
                    stress = childNeed * 10,
                    comfort = childNeed > 0.45 and -4 or 4,
                }, { actor = name, count = childCount, need = childNeed })
            end
        
            if health.managedWound == true or health.state == "secured_recovering" then
                add(target, signals, "managed wound reassurance", "health", {
                    trust = 6,
                    comfort = 5,
                    fear = -3,
                }, { actor = name })
            end
        end
        
        local function deriveTarget(snapshot)
            local target = copyBaseline()
            local signals = {}
        
            if not snapshot then
                return target, signals
            end
        
            local pair = snapshot.pair or {}
            local situation = snapshot.situation or {}
            local family = snapshot.family or {}
        
            local affinity = relationshipAverage(snapshot, "affinity", 50)
            local desire = relationshipAverage(snapshot, "desireScore", 35)
            local longing = relationshipAverage(snapshot, "longing", 0)
        
            add(target, signals, "relationship affinity", "relationship", {
                love = (affinity - 50) * 0.28,
                trust = (affinity - 50) * 0.20,
                comfort = (affinity - 50) * 0.16,
            }, { affinity = round1(affinity) })
        
            add(target, signals, "relationship desire", "relationship", {
                desire = (desire - 35) * 0.35,
            }, { desire = round1(desire) })
        
            if longing > 15 then
                add(target, signals, "longing", "relationship", {
                    desire = longing * 0.16,
                    separation_distress = longing * 0.10,
                }, { longing = round1(longing) })
            end
        
            local band = tostring(pair.proximityBand or "unknown")
            if band == "close" then
                add(target, signals, "close proximity", "proximity", {
                    comfort = 16,
                    trust = 7,
                    love = 5,
                    separation_distress = -12,
                    fear = -4,
                }, { band = band, distance = pair.distance })
            elseif band == "near" then
                add(target, signals, "near proximity", "proximity", {
                    comfort = 8,
                    trust = 4,
                    separation_distress = -6,
                }, { band = band, distance = pair.distance })
            elseif band == "spaced" then
                add(target, signals, "spaced apart", "proximity", {
                    stress = 4,
                    separation_distress = 12,
                    comfort = -4,
                }, { band = band, distance = pair.distance })
            elseif band == "separated" then
                add(target, signals, "separated", "proximity", {
                    stress = 12,
                    fear = 6,
                    separation_distress = 28,
                    comfort = -12,
                    desire = 5,
                }, { band = band, distance = pair.distance })
            end
        
            if situation.breachDanger == true then
                add(target, signals, "zombie breach danger", "environment", {
                    fear = 30,
                    stress = 24,
                    protectiveness = 22,
                    comfort = -18,
                    family_security = -18,
                }, { zombiesA = situation.zombiesNearA, zombiesB = situation.zombiesNearB })
            end
        
            if situation.exposedWeather == true then
                add(target, signals, "weather exposure", "environment", {
                    stress = 8,
                    comfort = -10,
                    family_security = -4,
                }, { raining = situation.raining, cold = situation.cold, hot = situation.hot })
            elseif situation.raining == true then
                add(target, signals, "rain while sheltered", "environment", {
                    comfort = 4,
                    love = 2,
                }, { raining = true })
            end
        
            if situation.dark == true then
                add(target, signals, "darkness", "environment", {
                    fear = 4,
                    stress = 3,
                    protectiveness = 3,
                }, { dark = true })
            end
        
            if n(situation.environmentStress, 0) > 0 then
                local s = n(situation.environmentStress, 0)
                add(target, signals, "environment stress", "environment", {
                    stress = s * 10,
                    fear = s * 8,
                    comfort = -s * 6,
                }, { stress = round1(s) })
            end
        
            if family.hasPregnancy == true then
                add(target, signals, "family pregnancy context", "family", {
                    family_security = 8,
                    protectiveness = 8,
                    love = 4,
                }, {})
            end
        
            if n(family.babyCount, 0) > 0 then
                add(target, signals, "family baby context", "family", {
                    family_security = 10,
                    love = 5,
                    protectiveness = 8,
                }, { count = family.babyCount })
            end
        
            if n(family.childCount, 0) > 0 then
                add(target, signals, "family child context", "family", {
                    family_security = 8,
                    love = 4,
                    comfort = 3,
                }, { count = family.childCount })
            end
        
            if n(family.medicalNeed, 0) > 0.45 then
                local m = n(family.medicalNeed, 0)
                add(target, signals, "family medical pressure", "family", {
                    fear = m * 14,
                    protectiveness = m * 12,
                    stress = m * 10,
                }, { need = m })
            end
        
            if n(family.careNeed, 0) > 0.45 then
                local c = n(family.careNeed, 0)
                add(target, signals, "family care pressure", "family", {
                    stress = c * 10,
                    family_security = -c * 8,
                    protectiveness = c * 8,
                }, { need = c })
            end
        
            scanBlock(target, signals, snapshot, snapshot.spouseA)
            scanBlock(target, signals, snapshot, snapshot.spouseB)
        
            for _, k in ipairs(EMOTION_KEYS) do
                target[k] = clamp(round1(target[k]), 0, 100)
            end
        
            return target, signals
        end
        
        local function blend(prev, target)
            local out = {}
            prev = type(prev) == "table" and prev or {}
            for _, k in ipairs(EMOTION_KEYS) do
                local p = n(prev[k], BASELINE[k] or 0)
                local t = n(target[k], BASELINE[k] or 0)
                out[k] = clamp(round1((p * 0.70) + (t * 0.30)), 0, 100)
            end
            return out
        end
        
        local function pushRecent(mem, signals, state)
            mem.recentSignals = type(mem.recentSignals) == "table" and mem.recentSignals or {}
            local now = nowHours()
            for _, s in ipairs(signals or {}) do
                local line = {
                    t = round1(now),
                    label = s.label,
                    source = s.source,
                    actor = s.meta and s.meta.actor or nil,
                    state = {
                        stress = state.stress,
                        fear = state.fear,
                        comfort = state.comfort,
                        trust = state.trust,
                        desire = state.desire,
                        family_security = state.family_security,
                    },
                }
                table.insert(mem.recentSignals, 1, line)
            end
            while #mem.recentSignals > 18 do table.remove(mem.recentSignals) end
        end
        
        function Hub.BuildState(source, snapshot)
            if WolfBond.Config and WolfBond.Config.familyEmotionHubEnabled ~= true then return nil, "disabled" end
        
            snapshot = snapshot or (WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.GetSnapshot and WolfBond.FamilyStateHub.GetSnapshot()) or nil
            if not snapshot and WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.Update then
                snapshot = WolfBond.FamilyStateHub.Update("FamilyEmotionHub:" .. tostring(source or "build"))
            end
            if not snapshot then return nil, "no_snapshot" end
        
            local mem = memory()
            local target, signals = deriveTarget(snapshot)
            local state = blend(mem.state, target)
        
            local emotion = {
                version = Hub.version,
                source = tostring(source or "BuildState"),
                updatedHours = nowHours(),
                pairId = snapshot.pair and snapshot.pair.pairId or nil,
                pairBand = snapshot.pair and snapshot.pair.proximityBand or "unknown",
                pairDistance = snapshot.pair and snapshot.pair.distance or nil,
                state = state,
                target = target,
                signalCount = #signals,
                safety = {
                    pathing = false,
                    timedActions = false,
                    animations = false,
                    forcedIntimacy = false,
                    pregnancyMutation = false,
                    babyMutation = false,
                    modelMutation = false,
                },
            }
        
            mem.state = state
            mem.target = target
            mem.lastEmotion = emotion
            mem.lastUpdatedHours = emotion.updatedHours
            pushRecent(mem, signals, state)
        
            Hub.lastState = emotion
        
            if snapshot.spouseA then snapshot.spouseA.emotion = state end
            if snapshot.spouseB then snapshot.spouseB.emotion = state end
            snapshot.emotion = emotion
        
            log("built source=" .. tostring(source) .. " stress=" .. tostring(state.stress) .. " comfort=" .. tostring(state.comfort) .. " trust=" .. tostring(state.trust) .. " signals=" .. tostring(#signals))
            return emotion, "updated"
        end
        
        function Hub.GetState(refresh, snapshot)
            if refresh == true or not Hub.lastState then
                return Hub.BuildState(refresh == true and "GetStateRefresh" or "GetState", snapshot)
            end
            return Hub.lastState, "cached"
        end
        
        function Hub.RecordConcern(snapshot, concern)
            local emotion = Hub.BuildState("RecordConcern:" .. tostring(concern and concern.primary or "none"), snapshot)
            local mem = memory()
            mem.recentConcerns = type(mem.recentConcerns) == "table" and mem.recentConcerns or {}
            table.insert(mem.recentConcerns, 1, {
                t = round1(nowHours()),
                primary = concern and concern.primary or "none",
                reason = concern and concern.reason or "none",
                targetRole = concern and concern.targetRole or "pair",
                state = emotion and emotion.state or nil,
            })
            while #mem.recentConcerns > 12 do table.remove(mem.recentConcerns) end
            return emotion
        end
        
        -- v1.1.29: stable-category shuffle bag; persists with the existing Emotion Hub ModData.
        -- Old per-reason round-robin indexes restarted a three-line pool when the
        -- concern reason changed, making the same opening appear disproportionately.
        local function choose(key, lines)
            if type(lines) ~= "table" or #lines == 0 then return nil end
            local mem = memory()
            mem.dialogueBagsV2 = type(mem.dialogueBagsV2) == "table" and mem.dialogueBagsV2 or {}
            local bag = mem.dialogueBagsV2[key]
            if type(bag) ~= "table" or n(bag.size, 0) ~= #lines then
                bag = { size = #lines, remaining = {}, lastIndex = 0 }
                mem.dialogueBagsV2[key] = bag
            end
            if type(bag.remaining) ~= "table" then bag.remaining = {} end

            -- Validate stored indexes, including migration from an earlier pool size.
            local good = true
            for i = 1, #bag.remaining do
                local index = tonumber(bag.remaining[i])
                if not index or index < 1 or index > #lines or index ~= math.floor(index) then
                    good = false
                    break
                end
            end
            if not good then bag.remaining = {} end

            if #bag.remaining == 0 then
                local order = {}
                for i = 1, #lines do order[i] = i end
                for i = #order, 2, -1 do
                    -- PZ Build 42's Kahlua environment does not expose math.random.
                    -- ZombRand(max) returns an integer in [0, max-1].  If it is
                    -- unavailable during startup, keep a valid deterministic order
                    -- rather than throwing from the Family Awareness ten-minute tick.
                    local j = i
                    if ZombRand then
                        local ok, roll = pcall(function() return ZombRand(i) end)
                        if ok and type(roll) == "number" then
                            local candidate = math.floor(roll) + 1
                            if candidate >= 1 and candidate <= i then j = candidate end
                        end
                    end
                    order[i], order[j] = order[j], order[i]
                end
                -- No back-to-back repeat when the shuffle bag refills.
                if #order > 1 and order[1] == n(bag.lastIndex, 0) then
                    order[1], order[2] = order[2], order[1]
                end
                bag.remaining = order
            end

            local index = table.remove(bag.remaining, 1)
            bag.lastIndex = index
            return lines[index]
        end

        local function emotionalTone(state)
            if not state then return "steady" end
            if n(state.fear, 0) >= 60 or n(state.stress, 0) >= 65 then return "afraid" end
            if n(state.separation_distress, 0) >= 50 then return "separated" end
            if n(state.family_security, 0) >= 65 and n(state.comfort, 0) >= 55 then return "secure" end
            if n(state.protectiveness, 0) >= 65 then return "protective" end
            if n(state.desire, 0) >= 55 and n(state.comfort, 0) >= 45 then return "warm" end
            if n(state.comfort, 0) <= 30 then return "strained" end
            return "steady"
        end
        
        function Hub.GetDialogueLine(snapshot, concern, ctx)
            if WolfBond.Config and WolfBond.Config.familyEmotionHubDialogueEnabled ~= true then return nil end
            if not concern then return nil end
        
            local emotion = Hub.RecordConcern(snapshot, concern)
            local state = emotion and emotion.state or nil
            if not state then return nil end
        
            local primary = tostring(concern.primary or "none")
            local reason = tostring(concern.reason or "default")
            local tone = emotionalTone(state)
            local targetName = tostring(concern.targetName or concern.switchTargetName or "you")
            -- Keys follow actual dialogue *pools*, not a changing reason string.
            -- Emotional comfort here is not a diagnosis of a troubled relationship.
            local poolKey = nil
            local pool = nil

            if primary == "danger" or (snapshot and snapshot.situation and snapshot.situation.breachDanger == true) then
                poolKey = "danger"
                pool = {
                    "Eyes up. Something's too close for comfort.",
                    "Keep that side covered. I'm watching the other.",
                    "We've got company. Pick your footing before you swing.",
                    "I don't like that noise. Stay sharp.",
                    "We can deal with this, but not if we get careless.",
                    "There. Movement. Tell me you've seen it too.",
                }
            elseif primary == "pregnancy" or (snapshot and snapshot.family and snapshot.family.hasPregnancy == true and (primary == "comfort" or primary == "rest" or primary == "hunger" or primary == "thirst")) then
                poolKey = "pregnancy"
                pool = {
                    "I could use a slower minute. No heroics required.",
                    "Can we take this one thing at a time? My body's got opinions.",
                    "I know what I need to do. Just give me room to do it.",
                    "I'd rather rest now than pretend I'm fine and pay for it later.",
                    "Keep the supplies close. I don't want to have to hunt for them.",
                    "A little patience would be nice. Mine is currently in short supply.",
                }
            elseif primary == "baby" then
                if n(state.stress, 0) >= 55 then
                    poolKey = "baby:stressed"
                    pool = {
                        "Let's check the baby first. Then we can both breathe.",
                        "I hear it. I'm on it. Can you get the supplies?",
                        "One job each. That's how we keep this from becoming chaos.",
                        "I know we're tired. The baby still needs a calm pair of hands.",
                        "Something's bothering the little one. Let's figure out what.",
                        "Could you take the next step? I need a second to think.",
                    }
                else
                    poolKey = "baby:steady"
                    pool = {
                        "The little one seems settled. I'll keep an eye out.",
                        "We're getting better at this, aren't we?",
                        "I checked the baby. Let's make sure we have what we need.",
                        "That quiet moment? I'm enjoying it while it lasts.",
                        "You handle the supplies; I'll keep watch here.",
                        "Well, that was almost a peaceful minute. Almost.",
                    }
                end
            elseif primary == "child" then
                poolKey = "child"
                pool = {
                    "Let's hear what the kid needs before we decide.",
                    "They notice more than we think. I'll keep my voice down.",
                    "I can handle this part. You see to the other one.",
                    "We need a plan they can understand, not a lecture.",
                    "If they're worried, let's give them something practical to hold on to.",
                    "I'll check on them. You finish what you're doing.",
                }
            elseif primary == "medical" then
                if reason == "managed_wound_monitor" or reason == "managed_wound_followup" then
                    poolKey = "medical:followup"
                    pool = {
                        "It's been treated. Let's see how it's holding up.",
                        "I'm not ignoring the wound. I'm keeping track of it.",
                        "Check it again when we have a moment. No guessing.",
                        "The worst part's handled for now. That doesn't mean we rush.",
                        "I can manage a little discomfort. I won't hide a change.",
                        "If it starts getting worse, I'll tell you. Promise.",
                    }
                else
                    poolKey = "medical:attention"
                    pool = {
                        "Let's look at the injury before we decide what to do.",
                        "Don't rush the check. I want to know what we're dealing with.",
                        "That looks painful. Tell me where it hurts.",
                        "We need a clean plan, not a dramatic one.",
                        "I can be brave after we find the bandages.",
                        "Hold still a second. I'm trying to see the damage.",
                    }
                end
            elseif primary == "hygiene" then
                poolKey = "hygiene"
                pool = {
                    "I need to clean up. I can feel the grime.",
                    "Give me a minute and a bit of privacy, please.",
                    "I'm officially tired of smelling like the apocalypse.",
                    "If there's clean water, I'm claiming some of it.",
                    "I feel like I've brought half the road home with me.",
                    "Can we sort out washing up when it's safe?",
                }
            elseif primary == "separation" or tone == "separated" then
                poolKey = "separation"
                pool = {
                    "Hey, where'd you go? I lost sight of you.",
                    "Give me a shout so I know which way you went.",
                    "That distance makes it harder to watch your back.",
                    "I don't need you underfoot. I do need to know you're safe.",
                    "Next time we split up, let's agree where to meet.",
                    "I'm checking our bearings. Let's not lose each other out here.",
                }
            elseif primary == "comfort" then
                if tone == "secure" then
                    poolKey = "comfort:secure"
                    pool = {
                        "This quiet feels earned. Let's enjoy it while it lasts.",
                        "We're safe for the moment. I'm calling that a win.",
                        "Funny what starts to feel like home, isn't it?",
                        "I can hear myself think again. It's almost suspicious.",
                        "You've done enough for a minute. Sit if you want.",
                        "The place is holding together. So are we.",
                    }
                elseif tone == "warm" then
                    poolKey = "comfort:warm"
                    pool = {
                        "I like this. Just us and a little breathing room.",
                        "You've got that look again. What are you plotting?",
                        "Well, look at us, stealing a decent moment.",
                        "I could get used to afternoons that don't try to kill us.",
                        "There's something nice about sharing the ordinary bits.",
                        "Come tell me what you're thinking. I'm curious.",
                    }
                else
                    -- Low comfort can come from fear, exhaustion or physical needs.
                    -- Do not treat it as proof the spouses need to 'reset' their bond.
                    poolKey = "comfort:unsettled"
                    pool = {
                        "It's been a rough stretch. I could use a quiet minute.",
                        "We don't have to solve everything this second.",
                        "I need to get my bearings. Give me a moment.",
                        "I'm a little worn thin. I'll tell you if I need help.",
                        "Could we take a breather before the next job?",
                        "I know we're both tired. Let's handle what's in front of us.",
                    }
                end
            end

            if not pool then return nil end
            return choose(poolKey, pool)
        end
        
        function Hub.PrintState(refresh)
            local emotion, reason = Hub.GetState(refresh == true)
            print("===== WolfBond Emotion Core " .. tostring(Hub.version) .. " =====")
            if not emotion or not emotion.state then
                print("No emotional state: " .. tostring(reason))
                print("===== End WolfBond Emotion Core =====")
                return
            end
            local s = emotion.state
            print("source=" .. tostring(emotion.source)
                .. " pair=" .. tostring(emotion.pairBand)
                .. " distance=" .. tostring(emotion.pairDistance)
                .. " signals=" .. tostring(emotion.signalCount))
            print("love=" .. tostring(s.love)
                .. " trust=" .. tostring(s.trust)
                .. " stress=" .. tostring(s.stress)
                .. " fear=" .. tostring(s.fear)
                .. " desire=" .. tostring(s.desire))
            print("comfort=" .. tostring(s.comfort)
                .. " resentment=" .. tostring(s.resentment)
                .. " protectiveness=" .. tostring(s.protectiveness)
                .. " family_security=" .. tostring(s.family_security)
                .. " separation_distress=" .. tostring(s.separation_distress))
            print("tone=" .. tostring(emotionalTone(s)))
            print("safety pathing=false timedActions=false animations=false forcedIntimacy=false pregnancyMutation=false babyMutation=false modelMutation=false")
            print("===== End WolfBond Emotion Core =====")
        end
        
        function Hub.PrintRecentSignals()
            local mem = memory()
            print("===== WolfBond Emotion Recent Signals " .. tostring(Hub.version) .. " =====")
            if type(mem.recentSignals) ~= "table" or #mem.recentSignals == 0 then
                print("No recent emotional signals yet. Run Print Emotional Bond State or let Family Awareness tick.")
            else
                for i = 1, math.min(#mem.recentSignals, 12) do
                    local s = mem.recentSignals[i]
                    local st = s.state or {}
                    print("#" .. tostring(i)
                        .. " t=" .. tostring(s.t)
                        .. " source=" .. tostring(s.source)
                        .. " label=" .. tostring(s.label)
                        .. " actor=" .. tostring(s.actor or "pair")
                        .. " stress=" .. tostring(st.stress)
                        .. " fear=" .. tostring(st.fear)
                        .. " comfort=" .. tostring(st.comfort)
                        .. " trust=" .. tostring(st.trust)
                        .. " desire=" .. tostring(st.desire)
                        .. " family_security=" .. tostring(st.family_security))
                end
            end
            print("===== End WolfBond Emotion Recent Signals =====")
        end
        
        function Hub.RunSmokeTest()
            print("===== WolfBond v1.9 Emotion Readiness Check =====")
            local snapshot = WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.GetSnapshot and WolfBond.FamilyStateHub.GetSnapshot() or nil
            if not snapshot and WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.Update then
                snapshot = WolfBond.FamilyStateHub.Update("EmotionReadinessCheck")
            end
            if not snapshot then
                print("snapshot=missing")
            else
                print("snapshot=ok pairBand=" .. tostring(snapshot.pair and snapshot.pair.proximityBand) .. " familyCare=" .. tostring(snapshot.family and snapshot.family.careNeed))
            end
            local emotion = Hub.BuildState("ReadinessCheck", snapshot)
            print("emotion=" .. tostring(emotion ~= nil))
            if emotion and emotion.state then
                print("state love=" .. tostring(emotion.state.love) .. " trust=" .. tostring(emotion.state.trust) .. " stress=" .. tostring(emotion.state.stress) .. " comfort=" .. tostring(emotion.state.comfort))
            end
            local line = Hub.GetDialogueLine(snapshot, { primary = "comfort", reason = "safe_together", targetRole = "pair" }, { source = "ReadinessCheck" })
            print("sampleDialogue=" .. tostring(line or "none"))
            print("mutations pathing=false timedActions=false animations=false pregnancy=false baby=false model=false")
            print("===== End WolfBond v1.9 Emotion Readiness Check =====")
        end
        
        function Hub.OnTick()
            if WolfBond.Config and WolfBond.Config.familyEmotionHubEnabled ~= true then return end
            Hub.BuildState("EveryTenMinutes")
        end
        
        local function patchDialoguePack()
            if WolfBond.Config and WolfBond.Config.familyEmotionHubPatchDialoguePack ~= true then return end
            local pack = WolfBond and WolfBond.FamilyDialoguePack or nil
            if not pack or type(pack.GetLine) ~= "function" or pack.__WolfBondEmotionHubPatched == true then return end
        
            pack.__WolfBondEmotionHubPatched = true
            pack.__WolfBondEmotionHubOriginalGetLine = pack.GetLine
        
            pack.GetLine = function(snapshot, concern, ctx)
                local emotional = nil
                if WolfBond and WolfBond.FamilyEmotionHub and WolfBond.FamilyEmotionHub.GetDialogueLine then
                    emotional = safe("EmotionHub.GetDialogueLine", function()
                        return WolfBond.FamilyEmotionHub.GetDialogueLine(snapshot, concern, ctx or {})
                    end, nil)
                end
                if emotional and emotional ~= "" then return emotional end
                return pack.__WolfBondEmotionHubOriginalGetLine(snapshot, concern, ctx)
            end
        
            print("[WolfBondFamilyEmotionHub] patched FamilyDialoguePack.GetLine with v1.9 emotional context")
        end
        
        if Events and Events.EveryTenMinutes and not Hub.onTickRegistered then
            Events.EveryTenMinutes.Add(Hub.OnTick)
            Hub.onTickRegistered = true
        end
        
        -- Most files in this folder are loaded before this v1.9 file, so this normally patches immediately.
        -- The OnGameStart fallback is harmless if the dialogue pack loaded later for any reason.
        patchDialoguePack()
        if Events and Events.OnGameStart and not Hub.onGameStartRegistered then
            Events.OnGameStart.Add(patchDialoguePack)
            Hub.onGameStartRegistered = true
        end
        
        print("[WolfBondFamilyEmotionHub] loaded " .. tostring(Hub.version) .. " read-only; dialogue context patched; no pathing/no timed actions/no animations/no forced intimacy/no pregnancy-birth-baby mutation/no model mutation")
        return Hub
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 042: ZZZZZZZZ_WolfBond_v1_9_FamilyEmotionHub.lua =====
-- ===== BEGIN ABSORBED SOURCE 043: ZZZZZZZZZ_WolfBond_v1_10_FamilyThreatAwareness.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond Family Threat Awareness
        -- WolfForge v1.10b Threat Memory / Silent Count Bubble
        --
        -- Purpose:
        --   Convert nearby zombie perception into short spouse callouts:
        --   "I see a few close, northwest." / "I hear a bunch nearby."
        --
        -- Safety:
        --   Dialogue/perception/emotion-signal only. No movement, pathing, attacks,
        --   timed actions, animations, weapon changes, vehicle logic, or object activation.
        
        WolfBond = WolfBond or {}
        WolfBond.FamilyThreatAwareness = WolfBond.FamilyThreatAwareness or {}
        WolfBond.Config = WolfBond.Config or {}
        
        local Threat = WolfBond.FamilyThreatAwareness
        Threat.version = "v1.10d-HF94-R13-grounded-callouts"
        Threat.tick = Threat.tick or 0
        Threat.lastState = Threat.lastState or nil
        Threat.lastCalloutTick = Threat.lastCalloutTick or -999999
        Threat.lastSignature = Threat.lastSignature or nil
        Threat.lastSeverity = Threat.lastSeverity or 0
        Threat.debugLines = Threat.debugLines or false
        Threat.memory = Threat.memory or {
            initialized = false,
            known = {},
            recentEntries = {},
            lastCount = 0,
            currentCount = 0,
            newSinceLastCallout = 0,
            lastNewDirection = "none",
            clearStartTick = nil,
            clearAnnounced = false,
        }
        
        if WolfBond.Config.threatCalloutsEnabled == nil then WolfBond.Config.threatCalloutsEnabled = true end
        if WolfBond.Config.threatCalloutsDebug == nil then WolfBond.Config.threatCalloutsDebug = false end
        if WolfBond.Config.threatCalloutScanIntervalTicks == nil then WolfBond.Config.threatCalloutScanIntervalTicks = 90 end
        if WolfBond.Config.threatCalloutCooldownTicks == nil then WolfBond.Config.threatCalloutCooldownTicks = 1500 end
        if WolfBond.Config.threatCalloutUrgentCooldownTicks == nil then WolfBond.Config.threatCalloutUrgentCooldownTicks = 420 end
        if WolfBond.Config.threatCalloutMaxRadius == nil then WolfBond.Config.threatCalloutMaxRadius = 30 end
        if WolfBond.Config.threatCalloutFallbackSquareScanRadius == nil then WolfBond.Config.threatCalloutFallbackSquareScanRadius = 22 end
        if WolfBond.Config.threatMemoryEnabled == nil then WolfBond.Config.threatMemoryEnabled = true end
        if WolfBond.Config.threatMemoryRadius == nil then WolfBond.Config.threatMemoryRadius = 30 end
        if WolfBond.Config.threatMemoryClearGraceTicks == nil then WolfBond.Config.threatMemoryClearGraceTicks = 600 end
        if WolfBond.Config.threatMemoryNewEntryCooldownTicks == nil then WolfBond.Config.threatMemoryNewEntryCooldownTicks = 240 end
        
        local function log(msg)
            if WolfBond.Config and WolfBond.Config.threatCalloutsDebug == true then
                print("[WolfBondFamilyThreatAwareness] " .. tostring(msg))
            end
        end
        
        local function safe(label, fn, fallback)
            local ok, a, b, c = pcall(fn)
            if ok then
                if a == nil then return fallback end
                return a, b, c
            end
            if WolfBond.Config and WolfBond.Config.threatCalloutsDebug == true then
                print("[WolfBondFamilyThreatAwareness] safe failed " .. tostring(label) .. " err=" .. tostring(a))
            end
            return fallback
        end
        
        local function n(value, fallback)
            local v = tonumber(value)
            if v ~= nil then return v end
            return fallback or 0
        end
        
        local function clamp(v, lo, hi)
            v = n(v, 0)
            if v < lo then return lo end
            if v > hi then return hi end
            return v
        end
        
        local function dist2(ax, ay, bx, by)
            local dx = n(bx, 0) - n(ax, 0)
            local dy = n(by, 0) - n(ay, 0)
            return dx * dx + dy * dy, dx, dy
        end
        
        local function getActivePlayer()
            if getSpecificPlayer then
                local p = safe("getSpecificPlayer", function() return getSpecificPlayer(0) end, nil)
                if p then return p end
            end
            if getPlayer then
                return safe("getPlayer", function() return getPlayer() end, nil)
            end
            return nil
        end
        
        local function getXY(obj)
            if not obj then return nil end
            local x = obj.getX and safe("getX", function() return obj:getX() end, nil) or nil
            local y = obj.getY and safe("getY", function() return obj:getY() end, nil) or nil
            local z = obj.getZ and safe("getZ", function() return obj:getZ() end, 0) or 0
            if x == nil or y == nil then return nil end
            return n(x, 0), n(y, 0), n(z, 0)
        end
        
        local function sameCharacter(a, b)
            if not a or not b then return false end
            if a == b then return true end
            if WolfBond and WolfBond.getCharacterKey then
                local ak = safe("keyA", function() return WolfBond.getCharacterKey(a) end, nil)
                local bk = safe("keyB", function() return WolfBond.getCharacterKey(b) end, nil)
                if ak ~= nil and bk ~= nil and tostring(ak) == tostring(bk) then return true end
            end
            return false
        end
        
        local function resolvePair()
            if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord then
                return safe("getActivePairRecord", function() return WolfBond.BondIdentity.getActivePairRecord() end, nil)
            end
            return nil
        end
        
        local function resolveSpeaker()
            local pair = resolvePair()
            local active = getActivePlayer()
            local a, roleA = nil, "spouseA"
            local b, roleB = nil, "spouseB"
        
            if pair and WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.resolveSpeaker then
                a, roleA = safe("resolveSpeakerA", function()
                    return WolfBond.PairedDialogue.resolveSpeaker(pair, "spouseA")
                end, nil)
                b, roleB = safe("resolveSpeakerB", function()
                    return WolfBond.PairedDialogue.resolveSpeaker(pair, "spouseB")
                end, nil)
            elseif active then
                a, roleA = active, "spouseA"
            end
        
            if active and b and not sameCharacter(active, b) then return b, roleB or "spouseB", pair end
            if active and a and not sameCharacter(active, a) then return a, roleA or "spouseA", pair end
            if b then return b, roleB or "spouseB", pair end
            if a then return a, roleA or "spouseA", pair end
            return active, "spouseA", pair
        end
        
        local function canSee(observer, target)
            if not observer or not target then return false end
            if observer.CanSee then
                local v = safe("CanSee", function() return observer:CanSee(target) end, false)
                if v == true then return true end
            end
            if observer.canSee then
                local v = safe("canSee", function() return observer:canSee(target) end, false)
                if v == true then return true end
            end
            -- Conservative fallback: if very close, treat as seen rather than "heard".
            local ox, oy, oz = getXY(observer)
            local tx, ty, tz = getXY(target)
            if ox and tx and oz == tz then
                local d2 = dist2(ox, oy, tx, ty)
                if d2 <= 9 then return true end
            end
            return false
        end
        
        local function isZombieObject(obj)
            if not obj then return false end
            if IsoZombie and instanceof then
                local ok, result = pcall(function() return instanceof(obj, "IsoZombie") end)
                if ok and result == true then return true end
            end
            if obj.isZombie then
                local v = safe("isZombie", function() return obj:isZombie() end, false)
                if v == true then return true end
            end
            local s = tostring(obj)
            if s and s:find("IsoZombie") then return true end
            return false
        end
        
        local function isZombieValid(z)
            -- Crawlers still matter; only dead, dragged or protected actors are excluded.
            return WolfBond.DialogueExtension.isThreatActor(z)
        end
        
        local function zombieKey(z, x, y, zz)
            if z then
                if z.getOnlineID then
                    local id = safe("zombie.getOnlineID", function() return z:getOnlineID() end, nil)
                    if id ~= nil and tostring(id) ~= "-1" then return "oid:" .. tostring(id) end
                end
                if z.getID then
                    local id = safe("zombie.getID", function() return z:getID() end, nil)
                    if id ~= nil and tostring(id) ~= "-1" then return "id:" .. tostring(id) end
                end
                local s = tostring(z)
                if s and s ~= "" then return "obj:" .. s end
            end
            return "pos:" .. tostring(math.floor(n(x, 0) * 2)) .. ":" .. tostring(math.floor(n(y, 0) * 2)) .. ":" .. tostring(math.floor(n(zz, 0)))
        end
        
        local function threatCenter(player, speaker)
            local px, py, pz = getXY(player)
            if not px then return nil end
            local sx, sy, sz = getXY(speaker)
            if sx and math.floor(n(sz, pz)) == math.floor(n(pz, 0)) then
                return (px + sx) / 2, (py + sy) / 2, pz, px, py, sx, sy
            end
            return px, py, pz, px, py, nil, nil
        end
        
        local function bubbleDistance2(cx, cy, px, py, sx, sy, zx, zy)
            local d2Center, dxCenter, dyCenter = dist2(cx, cy, zx, zy)
            local bestD2, bestDx, bestDy = d2Center, dxCenter, dyCenter
            if px and py then
                local d2p, dxp, dyp = dist2(px, py, zx, zy)
                if d2p < bestD2 then bestD2, bestDx, bestDy = d2p, dxp, dyp end
            end
            if sx and sy then
                local d2s, dxs, dys = dist2(sx, sy, zx, zy)
                if d2s < bestD2 then bestD2, bestDx, bestDy = d2s, dxs, dys end
            end
            return bestD2, bestDx, bestDy
        end
        
        local function collectFromZombieList(player, maxRadius)
            local cell = getCell and safe("getCell", function() return getCell() end, nil) or nil
            if not cell or not cell.getZombieList then return nil end
            local list = safe("getZombieList", function() return cell:getZombieList() end, nil)
            if not list then return nil end
        
            local px, py, pz = getXY(player)
            if not px then return {} end
            local maxD2 = maxRadius * maxRadius
            local out = {}
        
            local size = 0
            if list.size then size = n(safe("zombieList.size", function() return list:size() end, 0), 0) end
            if size <= 0 then return out end
        
            for i = 0, size - 1 do
                local z = safe("zombieList.get", function() return list:get(i) end, nil)
                if z and isZombieValid(z) then
                    local zx, zy, zz = getXY(z)
                    if zx and math.floor(n(zz, 0)) == math.floor(n(pz, 0)) then
                        local d2v, dx, dy = dist2(px, py, zx, zy)
                        if d2v <= maxD2 then
                            out[#out + 1] = { zombie = z, x = zx, y = zy, z = zz, dist2 = d2v, dx = dx, dy = dy }
                        end
                    end
                end
            end
            return out
        end
        
        local function collectFromSquares(player, maxRadius)
            local cell = getCell and safe("getCell", function() return getCell() end, nil) or nil
            if not cell or not cell.getGridSquare then return {} end
            local px, py, pz = getXY(player)
            if not px then return {} end
        
            local out = {}
            local r = math.floor(math.min(maxRadius, n(WolfBond.Config.threatCalloutFallbackSquareScanRadius, 22)))
            local maxD2 = maxRadius * maxRadius
        
            for ix = math.floor(px - r), math.floor(px + r) do
                for iy = math.floor(py - r), math.floor(py + r) do
                    local d2square = dist2(px, py, ix + 0.5, iy + 0.5)
                    if d2square <= maxD2 then
                        local sq = safe("getGridSquare", function() return cell:getGridSquare(ix, iy, math.floor(pz or 0)) end, nil)
                        if sq and sq.getMovingObjects then
                            local mov = safe("getMovingObjects", function() return sq:getMovingObjects() end, nil)
                            if mov and mov.size then
                                local size = n(safe("movingObjects.size", function() return mov:size() end, 0), 0)
                                for i = 0, size - 1 do
                                    local obj = safe("movingObjects.get", function() return mov:get(i) end, nil)
                                    if obj and isZombieObject(obj) and isZombieValid(obj) then
                                        local zx, zy, zz = getXY(obj)
                                        if zx then
                                            local d2v, dx, dy = dist2(px, py, zx, zy)
                                            if d2v <= maxD2 then
                                                out[#out + 1] = { zombie = obj, x = zx, y = zy, z = zz, dist2 = d2v, dx = dx, dy = dy }
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
            return out
        end
        
        local function collectThreats(player, maxRadius)
            local threats = collectFromZombieList(player, maxRadius)
            if threats ~= nil then return threats end
            return collectFromSquares(player, maxRadius)
        end
        
        local function collectThreatsBubble(player, speaker, maxRadius)
            maxRadius = n(maxRadius, 30)
            local cx, cy, cz, px, py, sx, sy = threatCenter(player, speaker)
            if not cx then return {}, nil end
        
            local cell = getCell and safe("getCell", function() return getCell() end, nil) or nil
            local maxD2 = maxRadius * maxRadius
            local out = {}
        
            if cell and cell.getZombieList then
                local list = safe("getZombieList", function() return cell:getZombieList() end, nil)
                if list and list.size then
                    local size = n(safe("zombieList.size", function() return list:size() end, 0), 0)
                    for i = 0, size - 1 do
                        local z = safe("zombieList.get", function() return list:get(i) end, nil)
                        if z and isZombieValid(z) then
                            local zx, zy, zz = getXY(z)
                            if zx and math.floor(n(zz, 0)) == math.floor(n(cz, 0)) then
                                local d2v, dx, dy = bubbleDistance2(cx, cy, px, py, sx, sy, zx, zy)
                                if d2v <= maxD2 then
                                    out[#out + 1] = {
                                        zombie = z, x = zx, y = zy, z = zz,
                                        dist2 = d2v, dx = dx, dy = dy,
                                        centerDx = zx - cx, centerDy = zy - cy,
                                        key = zombieKey(z, zx, zy, zz),
                                    }
                                end
                            end
                        end
                    end
                    return out, { cx = cx, cy = cy, cz = cz, px = px, py = py, sx = sx, sy = sy }
                end
            end
        
            -- Fallback: keep the proven v1.10 square scan around the active player.
            local fallback = collectThreats(player, maxRadius) or {}
            for _, rec in ipairs(fallback) do
                rec.key = rec.key or zombieKey(rec.zombie, rec.x, rec.y, rec.z)
                rec.centerDx = n(rec.x, cx) - cx
                rec.centerDy = n(rec.y, cy) - cy
            end
            return fallback, { cx = cx, cy = cy, cz = cz, px = px, py = py, sx = sx, sy = sy }
        end
        
        local function countPhrase(count)
            count = n(count, 0)
            if count <= 1 then return "one" end
            if count == 2 then return "a couple" end
            if count <= 5 then return "a few" end
            if count <= 10 then return "a bunch" end
            return "a horde"
        end
        
        local function rangePhrase(minDist)
            minDist = math.sqrt(n(minDist, 9999))
            if minDist <= 2.15 then return "next to us", "next_to_us" end
            if minDist <= 6.5 then return "close", "close" end
            if minDist <= 14.5 then return "nearby", "nearby" end
            return "over there", "over_there"
        end
        
        local function directionPhrase(dx, dy)
            dx = n(dx, 0)
            dy = n(dy, 0)
            local ax = math.abs(dx)
            local ay = math.abs(dy)
            if ax < 1.25 and ay < 1.25 then return nil, "center" end
        
            local ns = nil
            local ew = nil
            if ay > 1.25 then ns = dy < 0 and "north" or "south" end
            if ax > 1.25 then ew = dx > 0 and "east" or "west" end
        
            if ns and ew then
                if ns == "north" and ew == "east" then return "northeast", "northeast" end
                if ns == "north" and ew == "west" then return "northwest", "northwest" end
                if ns == "south" and ew == "east" then return "southeast", "southeast" end
                return "southwest", "southwest"
            end
            if ns then return ns, ns end
            if ew then return ew, ew end
            return nil, "center"
        end
        
        local function severityFor(count, rangeKey)
            count = n(count, 0)
            local severity = 1
            if count >= 11 then severity = 5
            elseif count >= 6 then severity = 4
            elseif count >= 3 then severity = 3
            elseif count >= 2 then severity = 2
            else severity = 1 end
        
            if rangeKey == "next_to_us" then severity = math.max(severity, 5)
            elseif rangeKey == "close" then severity = math.max(severity, math.min(5, severity + 1)) end
            return severity
        end
        
        -- R13: use approximate range and bearing, never counts or guessed scenery.
        local function spokenBearing(rec, center)
            if not rec then return nil end
            local dx = n(rec.centerDx, rec.dx or 0)
            local dy = n(rec.centerDy, rec.dy or 0)
            if center and rec.x and rec.y then
                dx = rec.x - center.cx
                dy = rec.y - center.cy
            end
            local ax, ay = math.abs(dx), math.abs(dy)
            if ax < 1.25 and ay < 1.25 then return nil end
            local ns = dy < 0 and "north" or "south"
            local ew = dx < 0 and "west" or "east"
            if ax > ay * 2.414 then return ew end
            if ay > ax * 2.414 then return ns end
            return ns .. ew
        end

        local function bearingSuffix(direction)
            if not direction then return "" end
            return " to the " .. direction
        end

        local function buildLine(state)
            if not state or n(state.count, 0) <= 0 then return nil end
            local suffix = bearingSuffix(state.spokenDirection)
            if state.rangeKey == "next_to_us" then
                return suffix ~= "" and ("Watch out! Just" .. suffix .. "!") or "Watch out! Right here!"
            elseif state.rangeKey == "close" then
                return "Careful. Something close" .. suffix .. "."
            elseif state.rangeKey == "nearby" then
                return "We've got company nearby" .. suffix .. "."
            end
            if suffix ~= "" then return "Something further out" .. suffix .. "." end
            return "Something further out."
        end

        local function pushThreatEntry(kind, line, state, extra)
            local mem = Threat.memory or {}
            mem.recentEntries = type(mem.recentEntries) == "table" and mem.recentEntries or {}
            local entry = {
                tick = n(Threat.tick, 0),
                kind = tostring(kind or "event"),
                line = line,
                count = state and state.count or 0,
                direction = state and state.directionKey or "none",
                range = state and state.rangeKey or "none",
                severity = state and state.severity or 0,
                extra = extra or {},
            }
            table.insert(mem.recentEntries, 1, entry)
            while #mem.recentEntries > 20 do table.remove(mem.recentEntries) end
            Threat.memory = mem
        end
        
        local function buildNewEntryLine(event)
            if not event or n(event.newCount, 0) <= 0 then return nil end
            return "More movement" .. bearingSuffix(event.spokenDirection) .. "."
        end

        local function updateThreatMemory(state, all, center)
            local mem = Threat.memory or {}
            mem.known = type(mem.known) == "table" and mem.known or {}
            mem.recentEntries = type(mem.recentEntries) == "table" and mem.recentEntries or {}
        
            local tick = n(Threat.tick, 0)
            local current = {}
            local newEntries = {}
            local newDx, newDy = 0, 0
        
            for _, rec in ipairs(all or {}) do
                local key = rec.key or zombieKey(rec.zombie, rec.x, rec.y, rec.z)
                current[key] = true
                if not mem.known[key] then
                    newEntries[#newEntries + 1] = rec
                    newDx = newDx + n(rec.centerDx, rec.dx or 0)
                    newDy = newDy + n(rec.centerDy, rec.dy or 0)
                end
            end
        
            local prevCount = n(mem.currentCount, 0)
            local currentCount = #(all or {})
            local wasInitialized = mem.initialized == true
        
            mem.known = current
            mem.lastCount = prevCount
            mem.currentCount = currentCount
            mem.initialized = true
        
            state.memory = {
                radius = n(WolfBond.Config.threatMemoryRadius, 30),
                previousCount = prevCount,
                currentCount = currentCount,
                newCount = #newEntries,
                initializedBeforeScan = wasInitialized,
                clearGraceActive = false,
            }
        
            if currentCount > 0 then
                mem.clearStartTick = nil
                mem.clearAnnounced = false
            end
        
            if wasInitialized and #newEntries > 0 then
                local directionText, directionKey = directionPhrase(newDx / math.max(1, #newEntries), newDy / math.max(1, #newEntries))
                local nearestNew = newEntries[1]
                for _, rec in ipairs(newEntries) do
                    if rec.dist2 < nearestNew.dist2 then nearestNew = rec end
                end
                local event = {
                    spokenDirection = spokenBearing(nearestNew, center),
                    newCount = #newEntries,
                    currentCount = currentCount,
                    previousCount = prevCount,
                    directionPhrase = directionText,
                    directionKey = directionKey,
                }
                state.memory.newCount = event.newCount
                state.memory.directionKey = event.directionKey
                state.memory.directionPhrase = event.directionPhrase
                state.memoryLine = buildNewEntryLine(event)
                state.calloutKind = "new_entry"
                state.signature = "new|" .. tostring(event.newCount) .. "|" .. tostring(event.directionKey) .. "|" .. tostring(currentCount)
                mem.newSinceLastCallout = n(mem.newSinceLastCallout, 0) + event.newCount
                mem.lastNewDirection = event.directionKey or "none"
                pushThreatEntry("new_entry", state.memoryLine, state, event)
            elseif not wasInitialized and currentCount > 0 then
                state.calloutKind = "initial"
                state.memory.newCount = currentCount
                pushThreatEntry("initial", state.line, state, { currentCount = currentCount })
            else
                state.calloutKind = "tracked_silent"
            end
        
            Threat.memory = mem
            return state.memory
        end
        
        local function updateClearMemory(state)
            local mem = Threat.memory or {}
            mem.known = {}
            local tick = n(Threat.tick, 0)
            local prevCount = n(mem.currentCount, 0)
            local grace = n(WolfBond.Config.threatMemoryClearGraceTicks, 600)
        
            if prevCount > 0 and not mem.clearStartTick then
                mem.clearStartTick = tick
                mem.clearAnnounced = false
            end
        
            mem.lastCount = prevCount
            mem.currentCount = 0
        
            local elapsed = mem.clearStartTick and (tick - n(mem.clearStartTick, tick)) or 0
            state.memory = {
                radius = n(WolfBond.Config.threatMemoryRadius, 30),
                previousCount = prevCount,
                currentCount = 0,
                newCount = 0,
                clearGraceActive = mem.clearStartTick ~= nil and mem.clearAnnounced ~= true,
                clearGraceElapsed = elapsed,
                clearGraceTicks = grace,
            }
        
            if mem.clearStartTick and mem.clearAnnounced ~= true and elapsed >= grace then
                state.line = "Seems quieter now."
                state.signature = "clear_alone_now"
                state.calloutKind = "clear"
                mem.clearAnnounced = true
                mem.newSinceLastCallout = 0
                mem.lastNewDirection = "none"
                pushThreatEntry("clear", state.line, state, { previousCount = prevCount, elapsed = elapsed })
            end
        
            Threat.memory = mem
            return state.memory
        end
        
        function Threat.Scan()
            local player = getActivePlayer()
            if not player then return nil, "no_player" end
        
            local px, py, pz = getXY(player)
            if not px then return nil, "no_player_position" end
        
            local speaker, role, pair = resolveSpeaker()
            local maxRadius = n(WolfBond.Config.threatMemoryRadius, n(WolfBond.Config.threatCalloutMaxRadius, 30))
            local all, center = collectThreatsBubble(player, speaker, maxRadius)
        
            if not all or #all == 0 then
                local clear = {
                    version = Threat.version,
                    count = 0,
                    totalNearby = 0,
                    seenCount = 0,
                    sense = "none",
                    line = nil,
                    signature = "clear",
                    severity = 0,
                    calloutKind = "clear_tracking",
                    safety = {
                        pathing = false,
                        attacks = false,
                        timedActions = false,
                        animations = false,
                        vehicle = false,
                        objectInteraction = false,
                    },
                }
                updateClearMemory(clear)
                Threat.lastState = clear
                return clear, "clear"
            end
        
            local seen = {}
            for _, rec in ipairs(all) do
                if canSee(speaker or player, rec.zombie) or canSee(player, rec.zombie) then
                    seen[#seen + 1] = rec
                end
            end
        
            local chosen = (#seen > 0) and seen or all
            local sensePhrase = (#seen > 0) and "I see" or "I hear"
        
            -- v1.10b counts the whole observable 30-square bubble, not only the visible subset.
            local count = #all
            local minDist2 = 999999
            local nearestContact = nil
            local sumX, sumY = 0, 0
            for _, rec in ipairs(all) do
                if rec.dist2 < minDist2 then minDist2 = rec.dist2; nearestContact = rec end
                sumX = sumX + n(rec.x, px)
                sumY = sumY + n(rec.y, py)
            end
            local cx = sumX / math.max(1, count)
            local cy = sumY / math.max(1, count)
            local baseX = center and center.cx or px
            local baseY = center and center.cy or py
            local _, dx, dy = dist2(baseX, baseY, cx, cy)
        
            local rangeText, rangeKey = rangePhrase(minDist2)
            local directionText, directionKey = directionPhrase(dx, dy)
            local cPhrase = countPhrase(count)
            local sev = severityFor(count, rangeKey)
        
            local state = {
                version = Threat.version,
                count = count,
                totalNearby = #all,
                seenCount = #seen,
                sensePhrase = sensePhrase,
                countPhrase = cPhrase,
                rangePhrase = rangeText,
                rangeKey = rangeKey,
                directionPhrase = directionText,
                directionKey = directionKey,
                spokenDirection = spokenBearing(nearestContact, center),
                minDistance = math.floor(math.sqrt(minDist2) * 10 + 0.5) / 10,
                centroidDx = math.floor(dx * 10 + 0.5) / 10,
                centroidDy = math.floor(dy * 10 + 0.5) / 10,
                severity = sev,
                speakerRole = role or "spouseA",
                speakerName = speaker and WolfBond and WolfBond.getDisplayName and WolfBond.getDisplayName(speaker) or "spouse",
                line = nil,
                signature = table.concat({sensePhrase, cPhrase, rangeKey, directionKey}, "|"),
                safety = {
                    pathing = false,
                    attacks = false,
                    timedActions = false,
                    animations = false,
                    vehicle = false,
                    objectInteraction = false,
                },
            }
            state.line = buildLine(state)
            updateThreatMemory(state, all, center)
        
            -- For tracked groups, stay quiet until something new enters the bubble.
            if state.calloutKind == "new_entry" and state.memoryLine then
                state.line = state.memoryLine
            elseif state.calloutKind == "tracked_silent" then
                state.line = nil
            end
        
            Threat.lastState = state
            return state, "threat"
        end
        
        local function maybeRecordEmotion(state)
            if not state or n(state.count, 0) <= 0 then return end
            if WolfBond and WolfBond.FamilyEmotionHub and WolfBond.FamilyEmotionHub.RecordConcern then
                local snapshot = nil
                if WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.GetSnapshot then
                    snapshot = WolfBond.FamilyStateHub.GetSnapshot()
                end
                safe("EmotionHub.RecordConcern", function()
                    return WolfBond.FamilyEmotionHub.RecordConcern(snapshot, {
                        primary = "danger",
                        reason = "threat_callout_" .. tostring(state.rangeKey or "nearby"),
                        targetRole = "pair",
                        threat = {
                            count = state.count,
                            countPhrase = state.countPhrase,
                            range = state.rangeKey,
                            direction = state.directionKey,
                            sense = state.sensePhrase,
                            severity = state.severity,
                        }
                    })
                end, nil)
            end
        
            -- Lightweight immediate overlay for the current cached emotional state.
            if WolfBond and WolfBond.FamilyEmotionHub and WolfBond.FamilyEmotionHub.lastState and WolfBond.FamilyEmotionHub.lastState.state then
                local s = WolfBond.FamilyEmotionHub.lastState.state
                local sev = n(state.severity, 1)
                s.fear = clamp(n(s.fear, 0) + sev * 2.0, 0, 100)
                s.stress = clamp(n(s.stress, 0) + sev * 1.5, 0, 100)
                s.protectiveness = clamp(n(s.protectiveness, 0) + sev * 1.7, 0, 100)
                s.family_security = clamp(n(s.family_security, 0) - sev * 1.3, 0, 100)
                WolfBond.FamilyEmotionHub.lastThreatAwareness = {
                    version = Threat.version,
                    count = state.count,
                    countPhrase = state.countPhrase,
                    range = state.rangeKey,
                    direction = state.directionKey,
                    severity = state.severity,
                    line = state.line,
                }
            end
        end
        
        local function shouldCallout(state)
            if not state or not state.line then return false, "no_line" end
            local tick = n(Threat.tick, 0)
            local since = tick - n(Threat.lastCalloutTick, -999999)
            local cooldown = n(WolfBond.Config.threatCalloutCooldownTicks, 1500)
            local urgentCooldown = n(WolfBond.Config.threatCalloutUrgentCooldownTicks, 420)
            local newEntryCooldown = n(WolfBond.Config.threatMemoryNewEntryCooldownTicks, 240)
        
            if state.calloutKind == "clear" then
                if since >= urgentCooldown then return true, "clear_grace_elapsed" end
                return false, "clear_cooldown"
            end
        
            if n(state.count, 0) <= 0 then return false, "no_threat" end
        
            if state.calloutKind == "new_entry" then
                if since >= newEntryCooldown then return true, "new_entry" end
                return false, "new_entry_cooldown"
            end
        
            if state.calloutKind == "initial" then
                if since >= math.min(cooldown, 900) then return true, "initial" end
                return false, "initial_cooldown"
            end
        
            -- v1.10b suppresses repeated callouts for the same tracked group.
            -- The count is maintained silently until a new zombie enters or the area clears.
            return false, "tracked_silent"
        end
        
        function Threat.SayCallout(state, force)
            state = state or Threat.lastState
            if not state or not state.line then return false, "no_line" end
            -- Threat scanning may run alone, but conversational callouts must
            -- not interrupt spouse onboarding or turn into solo monologues.
            local gate = WolfBond and WolfBond.IntroScene
            if not (gate and gate.canBeginFamilyCommentary) then return false, "opening_gate_unavailable" end
            local ready, gateReason = gate.canBeginFamilyCommentary()
            if ready ~= true then return false, gateReason end
            local ok, reason = true, "forced"
            if force ~= true then
                ok, reason = shouldCallout(state)
                if not ok then return false, reason end
            end
        
            local speaker, role = resolveSpeaker()
            if not speaker then return false, "no_speaker" end
        
            local said = false
            local displayReason = "none"
            if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
                said, displayReason = safe("PairedDialogue.say", function()
                    return WolfBond.PairedDialogue.say(speaker, state.line, role or state.speakerRole or "spouseB")
                end, false)
            end
            if said ~= true
                and not (WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say)
                and speaker.Say then
                said = safe("speaker.Say.fallback-no-router", function() speaker:Say(state.line); return true end, false)
                displayReason = "speaker_say_fallback_no_router"
            end
        
            Threat.lastCalloutTick = n(Threat.tick, 0)
            Threat.lastSignature = state.signature
            Threat.lastSeverity = n(state.severity, 0)
            maybeRecordEmotion(state)
        
            if WolfBond.Config.threatCalloutsDebug == true or Threat.debugLines == true then
                print("[WolfBondFamilyThreatAwareness] callout line=" .. tostring(state.line)
                    .. " said=" .. tostring(said)
                    .. " display=" .. tostring(displayReason)
                    .. " reason=" .. tostring(reason))
            end
            return said == true, displayReason
        end
        
        function Threat.OnTick()
            if WolfBond.Config and WolfBond.Config.threatCalloutsEnabled ~= true then return end
            local state = Threat.Scan()
            if state and state.line then
                Threat.SayCallout(state, false)
            elseif state and n(state.count, 0) > 0 then
                -- tracked silently
            else
                Threat.lastSignature = "clear"
                Threat.lastSeverity = 0
            end
        end
        
        function Threat.PrintState()
            local state, reason = Threat.Scan()
            print("===== WolfBond Threat Callouts " .. tostring(Threat.version) .. " =====")
            if not state then
                print("state=missing reason=" .. tostring(reason))
                print("===== End WolfBond Threat Callouts =====")
                return
            end
            print("reason=" .. tostring(reason)
                .. " count=" .. tostring(state.count)
                .. " totalNearby=" .. tostring(state.totalNearby)
                .. " seen=" .. tostring(state.seenCount)
                .. " sense=" .. tostring(state.sensePhrase)
                .. " countPhrase=" .. tostring(state.countPhrase)
                .. " range=" .. tostring(state.rangeKey)
                .. " direction=" .. tostring(state.directionKey)
                .. " severity=" .. tostring(state.severity)
                .. " minDistance=" .. tostring(state.minDistance)
                .. " kind=" .. tostring(state.calloutKind))
            print("line=" .. tostring(state.line or "none"))
            local mem = Threat.memory or {}
            local sm = state.memory or {}
            print("memory radius=" .. tostring(sm.radius or WolfBond.Config.threatMemoryRadius)
                .. " currentCount=" .. tostring(sm.currentCount or mem.currentCount or 0)
                .. " previousCount=" .. tostring(sm.previousCount or mem.lastCount or 0)
                .. " newCount=" .. tostring(sm.newCount or 0)
                .. " newSinceLastCallout=" .. tostring(mem.newSinceLastCallout or 0)
                .. " lastNewDirection=" .. tostring(mem.lastNewDirection or "none")
                .. " clearGraceActive=" .. tostring(sm.clearGraceActive == true)
                .. " clearGraceElapsed=" .. tostring(sm.clearGraceElapsed or 0))
            print("lastSignature=" .. tostring(Threat.lastSignature)
                .. " lastSeverity=" .. tostring(Threat.lastSeverity)
                .. " cooldownTicks=" .. tostring(WolfBond.Config.threatCalloutCooldownTicks)
                .. " urgentCooldownTicks=" .. tostring(WolfBond.Config.threatCalloutUrgentCooldownTicks)
                .. " newEntryCooldownTicks=" .. tostring(WolfBond.Config.threatMemoryNewEntryCooldownTicks))
            print("safety pathing=false attacks=false timedActions=false animations=false vehicles=false objectInteraction=false")
            print("===== End WolfBond Threat Callouts =====")
        end
        
        function Threat.PrintMemoryState()
            local state, reason = Threat.Scan()
            local mem = Threat.memory or {}
            print("===== WolfBond Threat Memory " .. tostring(Threat.version) .. " =====")
            print("reason=" .. tostring(reason)
                .. " radius=" .. tostring(WolfBond.Config.threatMemoryRadius)
                .. " currentCount=" .. tostring(mem.currentCount or 0)
                .. " previousCount=" .. tostring(mem.lastCount or 0)
                .. " newSinceLastCallout=" .. tostring(mem.newSinceLastCallout or 0)
                .. " lastNewDirection=" .. tostring(mem.lastNewDirection or "none")
                .. " clearStartTick=" .. tostring(mem.clearStartTick or "nil")
                .. " clearAnnounced=" .. tostring(mem.clearAnnounced == true))
            print("line=" .. tostring(state and state.line or "none")
                .. " kind=" .. tostring(state and state.calloutKind or "none"))
            print("knownCount=" .. tostring(mem.currentCount or 0)
                .. " recentEntries=" .. tostring(type(mem.recentEntries) == "table" and #mem.recentEntries or 0))
            print("===== End WolfBond Threat Memory =====")
        end
        
        function Threat.PrintRecentThreatEntries()
            local mem = Threat.memory or {}
            print("===== WolfBond Threat Memory Recent Entries " .. tostring(Threat.version) .. " =====")
            if type(mem.recentEntries) ~= "table" or #mem.recentEntries == 0 then
                print("No threat memory entries yet.")
            else
                for i = 1, math.min(#mem.recentEntries, 12) do
                    local e = mem.recentEntries[i]
                    print("#" .. tostring(i)
                        .. " tick=" .. tostring(e.tick)
                        .. " kind=" .. tostring(e.kind)
                        .. " count=" .. tostring(e.count)
                        .. " direction=" .. tostring(e.direction)
                        .. " range=" .. tostring(e.range)
                        .. " severity=" .. tostring(e.severity)
                        .. " line=" .. tostring(e.line or "none"))
                end
            end
            print("===== End WolfBond Threat Memory Recent Entries =====")
        end
        
        function Threat.RunSmokeTest()
            print("===== WolfBond v1.10b Threat Memory Readiness Check =====")
            local samples = {
                { count = 1, countPhrase = "one", rangePhrase = "next to us", rangeKey = "next_to_us", directionPhrase = "northwest", directionKey = "northwest", sensePhrase = "I see", severity = 5 },
                { count = 2, countPhrase = "a couple", rangePhrase = "close", rangeKey = "close", directionPhrase = "east", directionKey = "east", sensePhrase = "I see", severity = 3 },
                { count = 4, countPhrase = "a few", rangePhrase = "nearby", rangeKey = "nearby", directionPhrase = "south", directionKey = "south", sensePhrase = "I hear", severity = 3 },
                { count = 8, countPhrase = "a bunch", rangePhrase = "over there", rangeKey = "over_there", directionPhrase = "southwest", directionKey = "southwest", sensePhrase = "I see", severity = 4 },
                { count = 14, countPhrase = "a horde", rangePhrase = "nearby", rangeKey = "nearby", directionPhrase = "north", directionKey = "north", sensePhrase = "I hear", severity = 5 },
            }
            for i, sample in ipairs(samples) do
                sample.line = buildLine(sample)
                print("#" .. tostring(i) .. " initial=" .. tostring(sample.line))
            end
        
            local entrySamples = {
                { newCount = 1, currentCount = 3, directionPhrase = "north", directionKey = "north" },
                { newCount = 3, currentCount = 6, directionPhrase = "west", directionKey = "west" },
                { newCount = 6, currentCount = 13, directionPhrase = "southeast", directionKey = "southeast" },
            }
            for i, sample in ipairs(entrySamples) do
                print("#new" .. tostring(i) .. " " .. tostring(buildNewEntryLine(sample)))
            end
            print("#clear I think we're alone now.")
        
            local real = Threat.Scan()
            print("realScanCount=" .. tostring(real and real.count or "nil")
                .. " realLine=" .. tostring(real and real.line or "none")
                .. " memoryCurrent=" .. tostring(Threat.memory and Threat.memory.currentCount or 0))
            print("mutations pathing=false attacks=false timedActions=false animations=false vehicle=false objectInteraction=false")
            print("===== End WolfBond v1.10b Threat Memory Readiness Check =====")
        end
        
        Threat.RunMemorySmokeTest = Threat.RunSmokeTest
        
        function Threat.ToggleDebugLines()
            Threat.debugLines = not Threat.debugLines
            WolfBond.Config.threatCalloutsDebug = Threat.debugLines
            print("[WolfBondFamilyThreatAwareness] debugLines=" .. tostring(Threat.debugLines))
        end
        
        if Events and Events.EveryOneMinute and not Threat.onTickRegistered then
            Events.EveryOneMinute.Add(Threat.OnTick)
            Threat.onTickRegistered = true
        end
        
        print("[WolfBondFamilyThreatAwareness] loaded " .. tostring(Threat.version) .. " perception/dialogue/emotion-signal plus silent 30-square count memory; no pathing/no attacks/no timed actions/no animations/no vehicles/no object interaction")
        return Threat
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 043: ZZZZZZZZZ_WolfBond_v1_10_FamilyThreatAwareness.lua =====
-- ===== BEGIN ABSORBED SOURCE 044: ZZZZZZZZZ_WolfBond_v1_10c_FamilyAftermath.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond Post-Combat Aftermath / Spawn-Local Neighbor Memory
        -- WolfForge v1.10c
        --
        -- Scope:
        --   Threat/emotion/dialogue aftermath only.
        --   Spawn-local neighbor recognition is limited to the initial spawn area
        --   and temporary mood/emotion signals. No lasting relationship model.
        
        WolfBond = WolfBond or {}
        WolfBond.FamilyAftermath = WolfBond.FamilyAftermath or {}
        WolfBond.Config = WolfBond.Config or {}
        
        local After = WolfBond.FamilyAftermath
        After.version = "v1.10e-neighborhood-intro-spouse-gate"
        After.tick = After.tick or 0
        After.lastState = After.lastState or nil
        
        if WolfBond.Config.aftermathEnabled == nil then WolfBond.Config.aftermathEnabled = true end
        if WolfBond.Config.aftermathDebug == nil then WolfBond.Config.aftermathDebug = false end
        if WolfBond.Config.aftermathScanIntervalTicks == nil then WolfBond.Config.aftermathScanIntervalTicks = 180 end
        if WolfBond.Config.aftermathRadius == nil then WolfBond.Config.aftermathRadius = 30 end
        if WolfBond.Config.aftermathClearGraceTicks == nil then WolfBond.Config.aftermathClearGraceTicks = 720 end
        if WolfBond.Config.aftermathLineCooldownTicks == nil then WolfBond.Config.aftermathLineCooldownTicks = 1500 end
        if WolfBond.Config.aftermathNeighborEnabled == nil then WolfBond.Config.aftermathNeighborEnabled = true end
        if WolfBond.Config.aftermathNeighborSpawnRadius == nil then WolfBond.Config.aftermathNeighborSpawnRadius = 200 end
        if WolfBond.Config.aftermathNeighborHomeChance == nil then WolfBond.Config.aftermathNeighborHomeChance = 80 end
        if WolfBond.Config.aftermathNeighborMaxProfiles == nil then WolfBond.Config.aftermathNeighborMaxProfiles = 36 end
        if WolfBond.Config.aftermathNeighborAssignChance == nil then WolfBond.Config.aftermathNeighborAssignChance = 18 end
        if WolfBond.Config.aftermathStatEffects == nil then WolfBond.Config.aftermathStatEffects = true end
        -- These time gates are IN-GAME MINUTES. The observer runs every ten minutes,
        -- not every engine tick. The original tick cooldown never advanced.
        if WolfBond.Config.aftermathNeighborCooldownMinutes == nil then WolfBond.Config.aftermathNeighborCooldownMinutes = 30 end
        if WolfBond.Config.aftermathGeneralCooldownMinutes == nil then WolfBond.Config.aftermathGeneralCooldownMinutes = 40 end
        if WolfBond.Config.aftermathClearGraceMinutes == nil then WolfBond.Config.aftermathClearGraceMinutes = 10 end
        if WolfBond.Config.aftermathLocalConversationCooldownMinutes == nil then WolfBond.Config.aftermathLocalConversationCooldownMinutes = 120 end
        
        local MEMORY_KEY = "WolfBond_Aftermath_v1_10c"
        
        local function safe(label, fn, fallback)
            local ok, a, b, c = pcall(fn)
            if ok then
                if a == nil then return fallback end
                return a, b, c
            end
            if WolfBond.Config and WolfBond.Config.aftermathDebug == true then
                print("[WolfBondFamilyAftermath] safe failed " .. tostring(label) .. " err=" .. tostring(a))
            end
            return fallback
        end
        
        local function log(msg)
            if WolfBond.Config and WolfBond.Config.aftermathDebug == true then
                print("[WolfBondFamilyAftermath] " .. tostring(msg))
            end
        end
        
        local function n(v, fallback)
            local x = tonumber(v)
            if x ~= nil then return x end
            return fallback or 0
        end
        
        local function clamp(v, lo, hi)
            v = n(v, 0)
            if v < lo then return lo end
            if v > hi then return hi end
            return v
        end
        
        local function memory()
            if ModData and ModData.getOrCreate then
                local data = safe("ModData.getOrCreate", function() return ModData.getOrCreate(MEMORY_KEY) end, nil)
                if type(data) == "table" then return data end
            end
            After.__memory = After.__memory or {}
            return After.__memory
        end
        
        local function getActivePlayer()
            if getSpecificPlayer then
                local p = safe("getSpecificPlayer", function() return getSpecificPlayer(0) end, nil)
                if p then return p end
            end
            if getPlayer then return safe("getPlayer", function() return getPlayer() end, nil) end
            return nil
        end
        
        local function getXY(obj)
            if not obj then return nil end
            local x = obj.getX and safe("getX", function() return obj:getX() end, nil) or nil
            local y = obj.getY and safe("getY", function() return obj:getY() end, nil) or nil
            local z = obj.getZ and safe("getZ", function() return obj:getZ() end, 0) or 0
            if x == nil or y == nil then return nil end
            return n(x, 0), n(y, 0), n(z, 0)
        end
        
        local function dist2(ax, ay, bx, by)
            local dx = n(bx, 0) - n(ax, 0)
            local dy = n(by, 0) - n(ay, 0)
            return dx * dx + dy * dy
        end
        
        local function sameCharacter(a, b)
            if not a or not b then return false end
            if a == b then return true end
            if a.getOnlineID and b.getOnlineID then
                local aid = safe("aOnline", function() return a:getOnlineID() end, nil)
                local bid = safe("bOnline", function() return b:getOnlineID() end, nil)
                if aid ~= nil and bid ~= nil and aid == bid then return true end
            end
            return false
        end
        
        local function resolvePair()
            if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord then
                return safe("getActivePairRecord", function() return WolfBond.BondIdentity.getActivePairRecord() end, nil)
            end
            return nil
        end
        
        local function resolveSpeaker()
            local pair = resolvePair()
            local active = getActivePlayer()
            local a, roleA = nil, "spouseA"
            local b, roleB = nil, "spouseB"
        
            if pair and WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.resolveSpeaker then
                a, roleA = safe("resolveSpeakerA", function() return WolfBond.PairedDialogue.resolveSpeaker(pair, "spouseA") end, nil)
                b, roleB = safe("resolveSpeakerB", function() return WolfBond.PairedDialogue.resolveSpeaker(pair, "spouseB") end, nil)
            elseif active then
                a, roleA = active, "spouseA"
            end
        
            if active and b and not sameCharacter(active, b) then return b, roleB or "spouseB", pair end
            if active and a and not sameCharacter(active, a) then return a, roleA or "spouseA", pair end
            if b then return b, roleB or "spouseB", pair end
            if a then return a, roleA or "spouseA", pair end
            return active, "spouseA", pair
        end
        
        local function say(line, reason)
            if not line or line == "" then return false end
            local speaker, role = resolveSpeaker()
            if not speaker then return false end
        
            local said = false
            if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
                said = safe("PairedDialogue.say", function()
                    return WolfBond.PairedDialogue.say(speaker, line, role or "spouseB")
                end, false)
            end
            if said ~= true
                and not (WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say)
                and speaker.Say then
                said = safe("speaker.Say.fallback-no-router", function() speaker:Say(line); return true end, false)
            end
        
            if WolfBond.Config and WolfBond.Config.aftermathDebug == true then
                print("[WolfBondFamilyAftermath] say reason=" .. tostring(reason) .. " line=" .. tostring(line) .. " said=" .. tostring(said))
            end
            return said == true
        end
        
        local function randomPick(list)
            if type(list) ~= "table" or #list == 0 then return nil end
            return list[ZombRand and (ZombRand(#list) + 1) or math.random(1, #list)]
        end
        
        local FIRST = {
            "Martha", "Earl", "Nadine", "Victor", "June", "Henry", "Clara", "Frank",
            "Louise", "Walter", "Ellen", "George", "Doris", "Ray", "Beatrice", "Sam",
            "Linda", "Harold", "Joanne", "Arthur", "Ruth", "Glen", "Mabel", "Calvin",
        }
        local LAST = {
            "Keller", "Hargrove", "Miller", "Dawson", "Bennett", "Rhodes", "Ellis",
            "Porter", "Hale", "Whitaker", "Carter", "Mason", "Reed", "Palmer",
            "Bowman", "Wallace", "Foster", "Graves", "Sutton", "Hayes",
        }
        local MEMORY = {
            "used to wave when we passed the house",
            "always kept the porch light on",
            "helped shovel driveways after the last bad snow",
            "had that old dog outside every morning",
            "brought food around when the power first went out",
            "was always working in the yard",
            "used to complain about the mailbox",
            "watched the whole street from the front window",
            "gave everybody more tomatoes than they could eat",
            "was quiet, but always kind",
        }
        
        local function roll(percent)
            percent = clamp(percent, 0, 100)
            if ZombRand then return ZombRand(100) < percent end
            return math.random(0, 99) < percent
        end
        
        local function getCellSafe()
            if getCell then return safe("getCell", function() return getCell() end, nil) end
            return nil
        end
        
        local function squareAt(cell, x, y, z)
            if not cell or not cell.getGridSquare then return nil end
            return safe("getGridSquare", function() return cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z or 0)) end, nil)
        end
        
        local function buildingKey(building, x, y, z)
            if not building then return nil end
            if building.getID then
                local id = safe("building.getID", function() return building:getID() end, nil)
                if id ~= nil then return "b:" .. tostring(id) end
            end
            return "bptr:" .. tostring(building) .. ":" .. tostring(math.floor(x or 0)) .. ":" .. tostring(math.floor(y or 0)) .. ":" .. tostring(math.floor(z or 0))
        end
        
        local function createProfile(homeKey)
            local first = randomPick(FIRST) or "Neighbor"
            local last = randomPick(LAST) or "Downstreet"
            local style = randomPick({"kind", "quiet", "familiar", "helpful", "awkward", "ordinary"}) or "familiar"
            return {
                id = tostring(homeKey or "home") .. ":" .. tostring(first) .. ":" .. tostring(last),
                name = tostring(first) .. " " .. tostring(last),
                first = tostring(first),
                last = tostring(last),
                homeId = tostring(homeKey or "home"),
                memory = randomPick(MEMORY) or "lived nearby",
                style = style,
                seen = false,
                killed = false,
                recalled = false,
            }
        end
        
        -- Keep one immutable spawn origin per save. Rescanning must never erase
        -- identities assigned to zombies or quietly move the 200-tile area.
        function After.ScanSpawnNeighbors(force)
            if WolfBond.Config and WolfBond.Config.aftermathNeighborEnabled ~= true then return false, "disabled" end
            local mem = memory()
            local already = type(mem.profileOrder) == "table" and #mem.profileOrder > 0
            if mem.spawnScanned == true and already and force ~= true then return false, "already_scanned" end

            local player = getActivePlayer()
            local x, y, z = getXY(player)
            if not x then return false, "no_player" end
            if mem.spawnX == nil or mem.spawnY == nil then
                mem.spawnX, mem.spawnY, mem.spawnZ = x, y, z
            end
            local px, py, pz = n(mem.spawnX, x), n(mem.spawnY, y), n(mem.spawnZ, z)
            mem.profiles = type(mem.profiles) == "table" and mem.profiles or {}
            mem.profileOrder = type(mem.profileOrder) == "table" and mem.profileOrder or {}
            mem.usedProfiles = type(mem.usedProfiles) == "table" and mem.usedProfiles or {}
            mem.seenHomeKeys = type(mem.seenHomeKeys) == "table" and mem.seenHomeKeys or {}
            -- Migrate home keys from v1.10c profiles so a 200-tile rescan
            -- does not generate second identities for houses already named.
            for _, existingId in ipairs(mem.profileOrder) do
                local oldProfile = mem.profiles[existingId]
                if oldProfile and oldProfile.homeId then
                    mem.seenHomeKeys[tostring(oldProfile.homeId)] = true
                end
            end
            mem.version = After.version

            local cell = getCellSafe()
            if not cell then return false, "no_cell" end
            local radius = n(WolfBond.Config.aftermathNeighborSpawnRadius, 200)
            local step = 6  -- A 12-tile grid skipped many small residential houses.
            local discovered = 0
            local maxProfiles = n(WolfBond.Config.aftermathNeighborMaxProfiles, 36)
            for sx = math.floor(px - radius), math.floor(px + radius), step do
                for sy = math.floor(py - radius), math.floor(py + radius), step do
                    if #mem.profileOrder >= maxProfiles then break end
                    if dist2(px, py, sx, sy) <= radius * radius then
                        local sq = squareAt(cell, sx, sy, pz)
                        local building = sq and sq.getBuilding and safe("getBuilding", function() return sq:getBuilding() end, nil) or nil
                        local key = buildingKey(building, sx, sy, pz)
                        if key and not mem.seenHomeKeys[key] then
                            mem.seenHomeKeys[key] = true
                            discovered = discovered + 1
                            -- Always retain at least one found home; otherwise a
                            -- single loaded house can roll out and never generate
                            -- any identity despite repeated scans.
                            if #mem.profileOrder == 0 or roll(n(WolfBond.Config.aftermathNeighborHomeChance, 80)) then
                                local p = createProfile(key)
                                if mem.profiles[p.id] then p.id = p.id .. ":" .. tostring(#mem.profileOrder + 1) end
                                mem.profiles[p.id] = p
                                mem.profileOrder[#mem.profileOrder + 1] = p.id
                            end
                        end
                    end
                end
            end
            -- Don't permanently mark an empty scan as complete: chunks may not
            -- have been loaded when OnGameStart first invoked this function.
            mem.spawnScanned = #mem.profileOrder > 0
            mem.spawnScanAttempts = n(mem.spawnScanAttempts, 0) + 1
            print("[WolfBondFamilyAftermath] spawn-local neighbor scan v1.10d radius=" .. tostring(radius)
                .. " newlyDiscoveredHomes=" .. tostring(discovered)
                .. " profiles=" .. tostring(#mem.profileOrder)
                .. " retryable=" .. tostring(mem.spawnScanned ~= true)
                .. " origin=" .. tostring(px) .. "," .. tostring(py))
            return true, mem.spawnScanned and "scanned" or "empty_retryable"
        end

        local function withinSpawnLocal(x, y)
            local mem = memory()
            if not mem.spawnX or not x then return false end
            local r = n(WolfBond.Config.aftermathNeighborSpawnRadius, 200)
            return dist2(mem.spawnX, mem.spawnY, x, y) <= r * r
        end
        
        local function getModDataSafe(obj)
            if obj and obj.getModData then return safe("getModData", function() return obj:getModData() end, nil) end
            return nil
        end
        
        local function unusedProfile()
            local mem = memory()
            if type(mem.profiles) ~= "table" or type(mem.profileOrder) ~= "table" then return nil end
            mem.usedProfiles = type(mem.usedProfiles) == "table" and mem.usedProfiles or {}
            for _, id in ipairs(mem.profileOrder) do
                if not mem.usedProfiles[id] and mem.profiles[id] then return mem.profiles[id] end
            end
            return nil
        end
        
        local function assignNeighbor(obj, reason)
            if WolfBond.Config and WolfBond.Config.aftermathNeighborEnabled ~= true then return nil end
            if not obj then return nil end
            local x, y = getXY(obj)
            if not withinSpawnLocal(x, y) then return nil end
        
            local md = getModDataSafe(obj)
            if md and md.WolfBondNeighborProfileId then
                local mem = memory()
                return mem.profiles and mem.profiles[md.WolfBondNeighborProfileId] or nil
            end
        
            if reason ~= "body" and not roll(n(WolfBond.Config.aftermathNeighborAssignChance, 18)) then return nil end
        
            local profile = unusedProfile()
            if not profile then return nil end
        
            local mem = memory()
            mem.usedProfiles = type(mem.usedProfiles) == "table" and mem.usedProfiles or {}
            mem.usedProfiles[profile.id] = true
        
            if md then
                md.WolfBondNeighborProfileId = profile.id
                md.WolfBondNeighborName = profile.name
            end
            return profile
        end
        
        local function objectKey(obj, prefix)
            if not obj then return tostring(prefix) .. ":nil" end
            if obj.getOnlineID then
                local id = safe("onlineID", function() return obj:getOnlineID() end, nil)
                if id ~= nil and tostring(id) ~= "-1" then return tostring(prefix) .. ":online:" .. tostring(id) end
            end
            if obj.getID then
                local id = safe("id", function() return obj:getID() end, nil)
                if id ~= nil then return tostring(prefix) .. ":id:" .. tostring(id) end
            end
            local x, y, z = getXY(obj)
            return tostring(prefix) .. ":" .. tostring(math.floor(n(x, 0))) .. ":" .. tostring(math.floor(n(y, 0))) .. ":" .. tostring(math.floor(n(z, 0))) .. ":" .. tostring(obj)
        end
        
        local function isZombie(obj)
            if not obj then return false end
            if IsoZombie and instanceof then
                local ok = safe("instanceofIsoZombie", function() return instanceof(obj, "IsoZombie") end, false)
                if ok == true then return true end
            end
            local cls = tostring(obj.getClass and safe("getClass", function() return obj:getClass() end, "") or "")
            if cls:find("IsoZombie") or cls:find("Zombie") then return true end
            if obj.isZombie then
                local ok = safe("isZombie", function() return obj:isZombie() end, false)
                if ok == true then return true end
            end
            return false
        end
        
        local function isDeadBody(obj)
            if not obj then return false end
            local cls = tostring(obj.getClass and safe("getClass", function() return obj:getClass() end, "") or "")
            if cls:find("IsoDeadBody") or cls:find("DeadBody") then return true end
            local name = tostring(obj.getObjectName and safe("getObjectName", function() return obj:getObjectName() end, "") or "")
            if name:lower():find("dead") and name:lower():find("body") then return true end
            return false
        end
        
        local function collectLivingZombies(player, radius)
            local out = {}
            local px, py, pz = getXY(player)
            if not px then return out end
            local r2 = radius * radius
        
            local cell = getCellSafe()
            local list = cell and cell.getZombieList and safe("getZombieList", function() return cell:getZombieList() end, nil) or nil
            if list and list.size and list.get then
                local size = n(safe("zombieList.size", function() return list:size() end, 0), 0)
                for i = 0, size - 1 do
                    local z = safe("zombieList.get", function() return list:get(i) end, nil)
                    local x, y, zz = getXY(z)
                    if x and math.floor(zz) == math.floor(pz) and dist2(px, py, x, y) <= r2 and WolfBond.DialogueExtension.isThreatActor(z) then
                        out[#out + 1] = z
                    end
                end
            end
            return out
        end
        
        local function squareObjects(sq)
            local lists = {}
            if not sq then return lists end
            for _, method in ipairs({"getStaticMovingObjects", "getMovingObjects", "getObjects"}) do
                if sq[method] then
                    local list = safe(method, function() return sq[method](sq) end, nil)
                    if list and list.size and list.get then lists[#lists + 1] = list end
                end
            end
            return lists
        end
        
        local function collectDeadBodies(player, radius)
            local out = {}
            local px, py, pz = getXY(player)
            if not px then return out end
            local cell = getCellSafe()
            if not cell then return out end
            local r = math.floor(radius)
            local r2 = radius * radius
            local seen = {}
        
            for x = math.floor(px - r), math.floor(px + r) do
                for y = math.floor(py - r), math.floor(py + r) do
                    if dist2(px, py, x, y) <= r2 then
                        local sq = squareAt(cell, x, y, pz)
                        if sq then
                            local direct = nil
                            if sq.getDeadBodys then direct = safe("getDeadBodys", function() return sq:getDeadBodys() end, nil) end
                            if not direct and sq.getDeadBodies then direct = safe("getDeadBodies", function() return sq:getDeadBodies() end, nil) end
                            if direct and direct.size and direct.get then
                                for i = 0, direct:size() - 1 do
                                    local b = direct:get(i)
                                    local key = objectKey(b, "body")
                                    if not seen[key] then seen[key] = true; out[#out + 1] = b end
                                end
                            end
                            for _, list in ipairs(squareObjects(sq)) do
                                local size = n(safe("objectList.size", function() return list:size() end, 0), 0)
                                for i = 0, size - 1 do
                                    local obj = safe("objectList.get", function() return list:get(i) end, nil)
                                    if isDeadBody(obj) then
                                        local key = objectKey(obj, "body")
                                        if not seen[key] then seen[key] = true; out[#out + 1] = obj end
                                    end
                                end
                            end
                        end
                    end
                end
            end
            return out
        end
        
        local function phraseDeadCount(count)
            count = n(count, 0)
            if count <= 0 then return "none" end
            if count == 1 then return "one body" end
            if count == 2 then return "a couple bodies" end
            if count <= 5 then return "a few bodies" end
            if count <= 10 then return "a lot of bodies" end
            return "too many bodies"
        end
        
        local function lineForAftermath(kills, bodies)
            if kills >= 11 or bodies >= 11 then
                return randomPick({
                    "That was too many.",
                    "I don't want to get used to that.",
                    "We cut through a whole crowd.",
                })
            elseif kills >= 6 or bodies >= 6 then
                return randomPick({
                    "That was a lot of bodies.",
                    "My hands are still shaking.",
                    "I hate how quiet it gets after.",
                })
            elseif kills >= 2 or bodies >= 2 then
                return randomPick({
                    "We didn't have a choice.",
                    "Just breathe. It's over for now.",
                    "I can still feel my heart going.",
                })
            elseif kills == 1 or bodies == 1 then
                return randomPick({
                    "One more down.",
                    "I hate this, but we're still here.",
                    "Breathe. Just breathe.",
                })
            end
            return nil
        end
        
        local function lineForNeighborSeen(profile)
            if not profile then return nil end
            return randomPick({
                "Wait... is that " .. profile.name .. "?",
                "No. I know " .. profile.first .. ".",
                "That's " .. profile.name .. " from around here.",
            })
        end
        
        local function lineForNeighborKilled(profile)
            if not profile then return nil end
            return randomPick({
                "That was " .. profile.name .. ".",
                profile.first .. " lived down the street.",
                "I hate this. I knew " .. profile.first .. ".",
            })
        end
        
        local function lineForNeighborMemory(profile)
            if not profile then return nil end
            return randomPick({
                profile.first .. " " .. tostring(profile.memory or "lived nearby") .. ".",
                "I remember " .. profile.first .. ". " .. tostring(profile.memory or "They lived nearby") .. ".",
                "They were just a neighbor. " .. profile.first .. " " .. tostring(profile.memory or "was always there") .. ".",
            })
        end
        
        local function applyMoodImpact(kind, scale)
            if WolfBond.Config and WolfBond.Config.aftermathStatEffects ~= true then return false end
            if not CharacterStat then return false end
            scale = n(scale, 1)
            local targets = {}
            local p = getActivePlayer()
            local s = resolveSpeaker()
            if p then targets[#targets + 1] = p end
            if s and not sameCharacter(p, s) then targets[#targets + 1] = s end
        
            local deltas = {}
            if kind == "neighbor_seen" then
                deltas = { STRESS = 0.004 * scale, PANIC = 0.015 * scale, UNHAPPINESS = 0.006 * scale }
            elseif kind == "neighbor_killed" then
                deltas = { STRESS = 0.006 * scale, PANIC = 0.012 * scale, UNHAPPINESS = 0.012 * scale }
            elseif kind == "aftermath" then
                deltas = { STRESS = 0.003 * scale, PANIC = -0.005 * scale, UNHAPPINESS = 0.004 * scale }
            else
                deltas = { STRESS = 0.002 * scale }
            end
        
            local applied = false
            for _, actor in ipairs(targets) do
                local stats = actor and actor.getStats and safe("getStats", function() return actor:getStats() end, nil) or nil
                if stats and stats.get and stats.set then
                    for statName, delta in pairs(deltas) do
                        local enum = CharacterStat[statName]
                        if enum then
                            local current = n(safe("statGet:" .. statName, function() return stats:get(enum) end, 0), 0)
                            safe("statSet:" .. statName, function() stats:set(enum, clamp(current + delta, 0, 1)) end, nil)
                            applied = true
                        end
                    end
                end
            end
            return applied
        end
        
        local function recordEmotion(primary, reason, profile)
            if WolfBond and WolfBond.FamilyEmotionHub and WolfBond.FamilyEmotionHub.RecordConcern then
                local snapshot = nil
                if WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.GetSnapshot then snapshot = WolfBond.FamilyStateHub.GetSnapshot() end
                safe("EmotionHub.RecordConcern", function()
                    return WolfBond.FamilyEmotionHub.RecordConcern(snapshot, {
                        primary = primary or "danger",
                        reason = reason or "post_combat_aftermath",
                        targetRole = "pair",
                        aftermath = {
                            profile = profile and profile.name or nil,
                            temporary = true,
                            lastingRelationshipModel = false,
                        }
                    })
                end, nil)
            end
        end
        
        local function pushRecent(kind, line, extra)
            local mem = memory()
            mem.recentAftermath = type(mem.recentAftermath) == "table" and mem.recentAftermath or {}
            table.insert(mem.recentAftermath, 1, {
                tick = n(After.tick, 0),
                kind = kind,
                line = line,
                extra = extra or {},
            })
            while #mem.recentAftermath > 16 do table.remove(mem.recentAftermath) end
        end
        
        local function clockMinutes()
            -- World age survives reloads; fallback remains monotonic in tests.
            if getGameTime then
                local t = safe("getGameTime", function() return getGameTime() end, nil)
                if t and t.getWorldAgeHours then
                    local hours = safe("worldAgeHours", function() return t:getWorldAgeHours() end, nil)
                    if tonumber(hours) then return tonumber(hours) * 60 end
                end
            end
            return n(After.tick, 0) * 10
        end

        local function pairNearbyInSpawnArea()
            local pd = WolfBond and WolfBond.PairedDialogue
            local gate = WolfBond and WolfBond.IntroScene
            if not (gate and gate.canBeginFamilyCommentary) then return nil, "opening_gate_unavailable" end
            local ready, pair = gate.canBeginFamilyCommentary()
            if ready ~= true then return nil, pair end
            if not pd or not pd.playScene or not pd.registerScene then return nil, "pair_dialogue_unavailable" end
            -- Both actors, not merely the current player, must remain within
            -- the original spawn-local boundary for neighborhood dialogue.
            for _, role in ipairs({"spouseA", "spouseB"}) do
                local actor = pd.resolveSpeaker and select(1, pd.resolveSpeaker(pair, role)) or nil
                local x, y = getXY(actor)
                if not x or not withinSpawnLocal(x, y) then return nil, "outside_spawn_area:" .. role end
            end
            return pair, "ok"
        end

        local function sceneFor(kind, profile, firstLine)
            local opening = "spouseB"
            local responder = "spouseA"
            local _, preferredRole = resolveSpeaker()
            if preferredRole == "spouseA" then opening, responder = "spouseA", "spouseB" end
            local lines = {{ speaker = opening, text = firstLine }}
            local early = kind == "local_outbreak" and WolfBond.DialogueExtension.neighborhood() or nil
            if early then
                lines = {{speaker=opening,text=early[1]}, {speaker=responder,text=early[2]}, {speaker=opening,text=early[3]}}
            elseif kind == "neighbor_seen" then
                lines[#lines + 1] = {speaker = responder, text = "I remember " .. profile.first .. ". " .. tostring(profile.memory) .. "."}
                lines[#lines + 1] = {speaker = opening, text = "We shouldn't get any closer. Not like this."}
            elseif kind == "neighbor_killed" then
                lines[#lines + 1] = {speaker = responder, text = "They used to live near us. I still can't believe this happened."}
                lines[#lines + 1] = {speaker = opening, text = "We did what we had to. I wish it were different."}
            elseif kind == "neighbor_memory" then
                lines[#lines + 1] = {speaker = responder, text = "I remember. It's hard to believe this was our neighborhood."}
            elseif kind == "local_outbreak" then
                lines[#lines + 1] = {speaker = responder, text = "It doesn't feel like the place we came from anymore."}
                lines[#lines + 1] = {speaker = opening, text = "But I remember what it was. I'm glad you're here."}
            end
            return { source = "TDDUP_SpawnNeighborhood", timingMode = "fixed", lineSpacingTicks = 390,
                startDelayTicks = 40, pauseAfter = 120, severity = 1, lines = lines,
                extensionContext = early ~= nil }
        end

        local function maybeSay(line, kind, _legacyCooldownTicks, profile)
            if not line then return false, "no_line" end
            if WolfBond.DialogueExtension.restrictLegacy() then
                -- Do not fabricate a destroyed neighborhood or assign a death
                -- narrative to BTF's living civilian population.
                if profile then return false, "extension_neighbor_memory_held" end
                if kind == "local_outbreak" then
                    local early = WolfBond.DialogueExtension.neighborhood()
                    if early then line=early[1] end
                end
            end
            -- All family aftermath speech, including generic post-combat lines,
            -- needs a real spouse and must yield to the opening dialogue.
            -- Never fall back to the active player speaking to themselves.
            local gate = WolfBond and WolfBond.IntroScene
            if not (gate and gate.canBeginFamilyCommentary) then return false, "opening_gate_unavailable" end
            local ready, reason = gate.canBeginFamilyCommentary()
            if ready ~= true then return false, reason end
            local mem = memory()
            local minutes = clockMinutes()
            local last = n(mem.lastAftermathLineMinute, -999999)
            local cd = n(WolfBond.Config.aftermathGeneralCooldownMinutes, 40)
            if kind == "neighbor_seen" or kind == "neighbor_killed" or kind == "neighbor_memory" then
                cd = n(WolfBond.Config.aftermathNeighborCooldownMinutes, 30)
            elseif kind == "local_outbreak" then
                cd = n(WolfBond.Config.aftermathLocalConversationCooldownMinutes, 120)
            end
            if minutes - last < cd then return false, "cooldown" end
            if kind == "local_outbreak" and minutes - n(mem.lastLocalConversationMinute, -999999) < cd then
                return false, "local_cooldown"
            end

            local said, why = false, "not_started"
            if profile or kind == "local_outbreak" then
                local pair, reason = pairNearbyInSpawnArea()
                if not pair then return false, reason end
                local pd = WolfBond.PairedDialogue
                local sceneId = "wolfbond_spawn_" .. tostring(kind) .. "_" .. tostring(profile and profile.id or "local")
                pd.registerScene(sceneId, sceneFor(kind, profile, line))
                local ok, result = safe("spawn_neighbor_pair_scene", function()
                    return pd.playScene(sceneId, pair, {startDelayTicks=40, clearExisting=false})
                end, false)
                said, why = ok == true, tostring(result)
            else
                said = say(line, kind)
                why = said and "direct" or "speech_not_accepted"
            end
            if said then
                mem.lastAftermathLineMinute = minutes
                mem.lastAftermathLineTick = n(After.tick, 0) -- diagnostics only, not a time gate
                if kind == "local_outbreak" then mem.lastLocalConversationMinute = minutes end
                pushRecent(kind, line, {profile = profile and profile.name or nil, result=why})
                log("accepted kind=" .. tostring(kind) .. " result=" .. tostring(why))
            else
                log("deferred kind=" .. tostring(kind) .. " reason=" .. tostring(why))
            end
            return said, why
        end

        local function inspectLivingNeighbors(zombies)
            local mem = memory()
            mem.seenNamed = type(mem.seenNamed) == "table" and mem.seenNamed or {}
            for _, z in ipairs(zombies or {}) do
                local profile = nil
                if not WolfBond.DialogueExtension.restrictLegacy() and not WolfBond.DialogueExtension.excludeFromMemories(z) then
                    profile=assignNeighbor(z, "zombie")
                end
                if profile and profile.seen ~= true then
                    local line = lineForNeighborSeen(profile)
                    if maybeSay(line, "neighbor_seen", 900, profile) then
                        profile.seen = true
                        mem.seenNamed[profile.id] = true
                        applyMoodImpact("neighbor_seen", 1.2)
                        recordEmotion("danger", "recognized_neighbor_seen", profile)
                        return profile
                    end
                end
            end
            return nil
        end
        
        local function inspectDeadNeighbors(newBodies, nearbyBodies)
            local mem = memory()
            mem.killedNamed = type(mem.killedNamed) == "table" and mem.killedNamed or {}
            local candidates, keys = {}, {}
            for _, body in ipairs(newBodies or {}) do
                local key = objectKey(body, "body")
                keys[key] = true
                candidates[#candidates + 1] = body
            end
            -- Retry previously linked corpses after a busy dialogue queue.
            -- Do not invent identities for every old corpse in the world.
            for _, body in ipairs(nearbyBodies or {}) do
                local md = getModDataSafe(body)
                local key = objectKey(body, "body")
                if md and md.WolfBondNeighborProfileId and not keys[key] then
                    candidates[#candidates + 1] = body
                end
            end
            for _, body in ipairs(candidates) do
                local profile = nil
                if not WolfBond.DialogueExtension.restrictLegacy() and not WolfBond.DialogueExtension.excludeFromMemories(body) then
                    profile=assignNeighbor(body, "body")
                end
                if profile and profile.killed ~= true then
                    local line = lineForNeighborKilled(profile)
                    if maybeSay(line, "neighbor_killed", 900, profile) then
                        profile.killed = true
                        mem.killedNamed[profile.id] = true
                        mem.lastKilledProfileId = profile.id
                        applyMoodImpact("neighbor_killed", 1.4)
                        recordEmotion("danger", "recognized_neighbor_killed", profile)
                        return profile
                    end
                end
            end
            return nil
        end
        
        function After.Scan()
            if WolfBond.Config and WolfBond.Config.aftermathEnabled ~= true then return nil, "disabled" end
            local player = getActivePlayer()
            local px, py = getXY(player)
            if not px then return nil, "no_player" end
        
            local mem = memory()
            if mem.spawnScanned ~= true then
                local now = clockMinutes()
                if mem.lastSpawnScanMinute == nil or now - n(mem.lastSpawnScanMinute, now) >= 60 then
                    mem.lastSpawnScanMinute = now
                    After.ScanSpawnNeighbors(false)
                end
            elseif withinSpawnLocal(px, py) and type(mem.profileOrder) == "table"
                and #mem.profileOrder < n(WolfBond.Config.aftermathNeighborMaxProfiles, 36) then
                -- Discover newly streamed homes as the couple explores inside
                -- the ORIGINAL 200-tile footprint, never moving its origin.
                local lastX, lastY = mem.lastNeighborDiscoveryX, mem.lastNeighborDiscoveryY
                local moved = lastX == nil or lastY == nil or dist2(lastX, lastY, px, py) >= 40 * 40
                local minutes = clockMinutes()
                if moved and (mem.lastNeighborDiscoveryMinute == nil
                    or minutes - n(mem.lastNeighborDiscoveryMinute, minutes) >= 30) then
                    mem.lastNeighborDiscoveryX, mem.lastNeighborDiscoveryY = px, py
                    mem.lastNeighborDiscoveryMinute = minutes
                    After.ScanSpawnNeighbors(true)
                end
            end
        
            local radius = n(WolfBond.Config.aftermathRadius, 30)
            local zombies = collectLivingZombies(player, radius)
            local bodies = collectDeadBodies(player, radius)
        
            mem.knownBodies = type(mem.knownBodies) == "table" and mem.knownBodies or {}
            local currentBodies = {}
            local newBodies = {}
            for _, body in ipairs(bodies) do
                local key = objectKey(body, "body")
                currentBodies[key] = true
                if mem.bodyPrimed ~= true then
                    -- First scan primes existing corpses so old bodies do not count as fresh kills.
                elseif not mem.knownBodies[key] then
                    newBodies[#newBodies + 1] = body
                end
            end
            mem.bodyPrimed = true
            mem.knownBodies = currentBodies
        
            local livingCount = #zombies
            local bodyCount = #bodies
            local newBodyCount = #newBodies
            local previousLiving = n(mem.lastLivingCount, 0)
            local wasInDanger = mem.inThreat == true or previousLiving > 0
        
            if livingCount > 0 then
                mem.inThreat = true
                mem.clearStartTick = nil
                mem.clearStartMinute = nil
                inspectLivingNeighbors(zombies)
            else
                if mem.inThreat == true and not mem.clearStartTick then
                    mem.clearStartTick = n(After.tick, 0)
                    mem.clearStartMinute = clockMinutes()
                end
            end
        
            if newBodyCount > 0 then
                mem.recentKillCount = n(mem.recentKillCount, 0) + newBodyCount
            end
            if newBodyCount > 0 or bodyCount > 0 then
                inspectDeadNeighbors(newBodies, bodies)
            end
        
            local clearElapsed = mem.clearStartMinute and (clockMinutes() - n(mem.clearStartMinute, clockMinutes())) or 0
            if livingCount == 0 and wasInDanger and clearElapsed >= n(WolfBond.Config.aftermathClearGraceMinutes, 10) then
                local recentKills = n(mem.recentKillCount, 0)
                local line = nil
        
                local profile = nil
                if mem.lastKilledProfileId and mem.profiles then profile = mem.profiles[mem.lastKilledProfileId] end
        
                if profile and profile.recalled ~= true then
                    line = lineForNeighborMemory(profile)
                    if maybeSay(line, "neighbor_memory", 1200, profile) then
                        profile.recalled = true
                        applyMoodImpact("neighbor_killed", 0.8)
                        recordEmotion("danger", "recognized_neighbor_memory", profile)
                    end
                elseif recentKills > 0 or bodyCount > 0 then
                    line = lineForAftermath(recentKills, bodyCount)
                    if maybeSay(line, "post_combat_aftermath", n(WolfBond.Config.aftermathLineCooldownTicks, 1500)) then
                        applyMoodImpact("aftermath", math.max(1, math.min(3, recentKills / 3)))
                        recordEmotion("danger", "post_combat_aftermath", nil)
                    end
                end
        
                if TDDUP and TDDUP.RelationshipEvents and TDDUP.RelationshipEvents.Emit then
                    local partner = select(1, resolveSpeaker())
                    if player and partner and not sameCharacter(player, partner) then
                        local intensity = 1 + math.min(1, math.max(0, recentKills) / 8)
                        pcall(TDDUP.RelationshipEvents.Emit, "danger_survived", player, partner, {
                            cooldownKey = "post_combat_clear",
                            reason = "post_combat_aftermath",
                            detail = "kills=" .. tostring(recentKills) .. ",bodies=" .. tostring(bodyCount),
                            scale = intensity,
                        })
                    end
                end

                mem.inThreat = false
                mem.recentKillCount = 0
                mem.clearStartTick = nil
                mem.clearStartMinute = nil
            end

            -- If an earlier partner conversation was busy or out of range,
            -- try the unspoken aftermath memory on a later safe scan.
            if livingCount == 0 and mem.lastKilledProfileId and mem.profiles then
                local recalledProfile = mem.profiles[mem.lastKilledProfileId]
                if recalledProfile and recalledProfile.recalled ~= true then
                    local recallLine = lineForNeighborMemory(recalledProfile)
                    if maybeSay(recallLine, "neighbor_memory", 1200, recalledProfile) then
                        recalledProfile.recalled = true
                        applyMoodImpact("neighbor_killed", 0.8)
                        recordEmotion("danger", "recognized_neighbor_memory", recalledProfile)
                    end
                end
            end

            -- Local flavor is specifically about the old neighborhood, not
            -- global outbreak chatter. Only begin after at least 20 minutes
            -- in-game and never while there are nearby living zombies.
            if livingCount == 0 and withinSpawnLocal(px, py)
                and clockMinutes() - n(mem.spawnFirstChatEligibleMinute, clockMinutes()) >= 0 then
                if mem.spawnFirstChatEligibleMinute == nil then
                    mem.spawnFirstChatEligibleMinute = clockMinutes() + 20
                elseif clockMinutes() >= mem.spawnFirstChatEligibleMinute
                    and clockMinutes() - n(mem.lastLocalConversationMinute, -999999)
                        >= n(WolfBond.Config.aftermathLocalConversationCooldownMinutes, 120)
                    and roll(20) then
                    local localLine = randomPick({
                        "Remember how everyone used to wave around here?",
                        "I keep looking at these houses like somebody's going to open the door.",
                        "This street used to sound different before the outbreak.",
                    })
                    maybeSay(localLine, "local_outbreak", nil, nil)
                end
            end

            mem.lastLivingCount = livingCount
            mem.lastBodyCount = bodyCount
        
            local state = {
                version = After.version,
                radius = radius,
                livingCount = livingCount,
                bodyCount = bodyCount,
                newBodyCount = newBodyCount,
                recentKillCount = n(mem.recentKillCount, 0),
                inThreat = mem.inThreat == true,
                clearGraceActive = mem.clearStartTick ~= nil,
                clearGraceElapsed = clearElapsed,
                spawnNeighborProfiles = type(mem.profileOrder) == "table" and #mem.profileOrder or 0,
                safety = {
                    pathing = false,
                    attacks = false,
                    timedActions = false,
                    animations = false,
                    vehicle = false,
                    objectInteraction = false,
                    inventoryMutation = false,
                    relationshipModel = false,
                },
            }
        
            After.lastState = state
            return state, "ok"
        end
        
        function After.OnTick()
            if WolfBond.Config and WolfBond.Config.aftermathEnabled ~= true then return end
            After.tick = n(After.tick, 0) + 1 -- one observation every ten in-game minutes
            After.Scan()
        end
        
        function After.PrintState()
            local state = After.lastState or After.Scan()
            local mem = memory()
            print("===== WolfBond Aftermath / Neighbor Memory " .. tostring(After.version) .. " =====")
            if not state then print("state=missing") else
                print("radius=" .. tostring(state.radius)
                    .. " livingCount=" .. tostring(state.livingCount)
                    .. " bodyCount=" .. tostring(state.bodyCount)
                    .. " newBodyCount=" .. tostring(state.newBodyCount)
                    .. " recentKillCount=" .. tostring(state.recentKillCount))
                print("inThreat=" .. tostring(state.inThreat)
                    .. " clearGraceActive=" .. tostring(state.clearGraceActive)
                    .. " clearGraceElapsedMinutes=" .. tostring(state.clearGraceElapsed)
                    .. " spawnNeighborProfiles=" .. tostring(state.spawnNeighborProfiles))
            end
            print("spawnOrigin=" .. tostring(mem.spawnX) .. "," .. tostring(mem.spawnY)
                .. " radius=" .. tostring(WolfBond.Config and WolfBond.Config.aftermathNeighborSpawnRadius)
                .. " worldMinutes=" .. tostring(math.floor(clockMinutes()))
                .. " spawnScanned=" .. tostring(mem.spawnScanned)
                .. " scanAttempts=" .. tostring(mem.spawnScanAttempts)
                .. " lastDialogueMinute=" .. tostring(mem.lastAftermathLineMinute))
            print("safety pathing=false attacks=false timedActions=false animations=false vehicle=false objectInteraction=false inventoryMutation=false relationshipModel=false")
            print("===== End WolfBond Aftermath / Neighbor Memory =====")
        end
        
        function After.PrintRecent()
            local mem = memory()
            print("===== WolfBond Aftermath Recent Entries " .. tostring(After.version) .. " =====")
            if type(mem.recentAftermath) ~= "table" or #mem.recentAftermath == 0 then
                print("No recent aftermath entries.")
            else
                for i = 1, math.min(#mem.recentAftermath, 12) do
                    local e = mem.recentAftermath[i]
                    print("#" .. tostring(i) .. " tick=" .. tostring(e.tick) .. " kind=" .. tostring(e.kind) .. " line=" .. tostring(e.line))
                end
            end
            print("===== End WolfBond Aftermath Recent Entries =====")
        end
        
        function After.PrintNeighborProfiles()
            local mem = memory()
            print("===== WolfBond Spawn-Local Neighbor Profiles " .. tostring(After.version) .. " =====")
            print("scope=initial_spawn_only radius=" .. tostring(WolfBond.Config and WolfBond.Config.aftermathNeighborSpawnRadius)
                .. " no_inventory_mutation=true no_lasting_relationship_model=true")
            if type(mem.profileOrder) ~= "table" or #mem.profileOrder == 0 then
                print("No profiles generated yet. Use Rescan Spawn-Local Neighbors if this was loaded after spawn.")
            else
                for i = 1, math.min(#mem.profileOrder, 20) do
                    local p = mem.profiles and mem.profiles[mem.profileOrder[i]]
                    if p then
                        print("#" .. tostring(i) .. " " .. tostring(p.name)
                            .. " home=" .. tostring(p.homeId)
                            .. " seen=" .. tostring(p.seen)
                            .. " killed=" .. tostring(p.killed)
                            .. " memory=" .. tostring(p.memory))
                    end
                end
                if #mem.profileOrder > 20 then print("... " .. tostring(#mem.profileOrder - 20) .. " more profiles hidden") end
            end
            print("===== End WolfBond Spawn-Local Neighbor Profiles =====")
        end
        
        function After.RunSmokeTest()
            print("===== WolfBond v1.10c Aftermath Readiness Check =====")
            local scan, reason = After.Scan()
            print("scan=" .. tostring(scan ~= nil) .. " reason=" .. tostring(reason))
            After.PrintState()
            print("sampleAftermath=" .. tostring(lineForAftermath(4, 4)))
            local p = createProfile("smoke_home")
            print("sampleNeighborSeen=" .. tostring(lineForNeighborSeen(p)))
            print("sampleNeighborKilled=" .. tostring(lineForNeighborKilled(p)))
            print("sampleNeighborMemory=" .. tostring(lineForNeighborMemory(p)))
            print("mutations pathing=false attacks=false timedActions=false animations=false vehicle=false objectInteraction=false inventoryMutation=false relationshipModel=false")
            print("===== End WolfBond v1.10c Aftermath Readiness Check =====")
        end
        
        function After.ToggleDebug()
            WolfBond.Config.aftermathDebug = not (WolfBond.Config and WolfBond.Config.aftermathDebug == true)
            print("[WolfBondFamilyAftermath] debug=" .. tostring(WolfBond.Config.aftermathDebug))
            return WolfBond.Config.aftermathDebug
        end
        
        if Events and Events.EveryTenMinutes and not After.onTickRegistered then
            Events.EveryTenMinutes.Add(After.OnTick)
            After.onTickRegistered = true
        end
        
        if Events and Events.OnGameStart and not After.onGameStartRegistered then
            Events.OnGameStart.Add(function() After.ScanSpawnNeighbors(false) end)
            After.onGameStartRegistered = true
        end
        
        print("[WolfBondFamilyAftermath] loaded " .. tostring(After.version) .. " intro-gated paired neighborhood dialogue, no solo threat remarks, game-minute cooldown, retryable recognition; no inventory mutation/no pathing/no attacks/no timed actions/no animations")
        return After
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 044: ZZZZZZZZZ_WolfBond_v1_10c_FamilyAftermath.lua =====
-- ===== BEGIN ABSORBED SOURCE 053: ZZZZZZZZZZZZ_WolfBond_v1_10d18o_AnimationArchitecture.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond Animation Architecture
        -- WolfForge v1.10d18o
        --
        -- Registry + safe runner for vanilla animation "intents".
        --
        -- This file does not auto-trigger care behavior. Other WolfBond modules call:
        --     WolfBond.Animation.request(actor, "baby.change_diaper", target, opts)
        --
        -- The architecture separates:
        --   intent id -> visual spec -> safe execution path
        --
        -- Modes:
        --   timedAction : cosmetic ISBaseTimedAction wrapper using vanilla actionAnim names.
        --   ext         : vanilla idle/ext gesture using Ext variable + EventDoExt.
        --   emote       : vanilla playEmote, for command-like gestures only.
        --   none        : registered placeholder; intentionally silent.
        
        pcall(require, "TimedActions/WolfBond_CosmeticAnimAction")
        
        WolfBond = WolfBond or {}
        WolfBond.Animation = WolfBond.Animation or {}
        WolfBond.Config = WolfBond.Config or {}
        
        local A = WolfBond.Animation
        A.version = "v1.10d18o-animation-architecture-scaffold"
        A.registry = A.registry or {}
        A.stats = A.stats or {
            requested = 0,
            played = 0,
            skipped = 0,
            failed = 0,
            last = "none",
        }
        A.debug = A.debug or false
        
        WolfBond.Config.animationArchitectureEnabled = WolfBond.Config.animationArchitectureEnabled ~= false
        WolfBond.Config.animationArchitectureDebug = WolfBond.Config.animationArchitectureDebug == true
        WolfBond.Config.animationArchitectureAllowActivePlayerDefault = WolfBond.Config.animationArchitectureAllowActivePlayerDefault == true
        WolfBond.Config.animationArchitectureBlockWhenTimedActions = WolfBond.Config.animationArchitectureBlockWhenTimedActions ~= false
        WolfBond.Config.animationArchitectureMinGapTicks = WolfBond.Config.animationArchitectureMinGapTicks or 45
        
        local function log(msg)
            if A.debug == true or WolfBond.Config.animationArchitectureDebug == true then
                print("[WolfBondAnimation] " .. tostring(msg))
            end
        end
        
        local function safe(label, fn, fallback)
            local ok, a, b, c = pcall(fn)
            if ok then
                if a == nil then return fallback end
                return a, b, c
            end
            log("safe failed " .. tostring(label) .. " err=" .. tostring(a))
            return fallback
        end
        
        local function n(v, fallback)
            v = tonumber(v)
            if v == nil then return fallback end
            return v
        end
        
        local function tickNow()
            if getTimestampMs then
                return math.floor((getTimestampMs() or 0) / 50)
            end
            if getGametimeTimestamp then
                return math.floor((getGametimeTimestamp() or 0) * 20)
            end
            return 0
        end
        
        local function lower(v)
            if v == nil then return "" end
            return string.lower(tostring(v))
        end
        
        local function isDead(actor)
            if not actor then return true end
            local actorMd = actor.getModData and safe("actor.modData", function() return actor:getModData() end, nil) or nil
            if actorMd and actorMd.wolfCompanionMember == true then
                -- HF62: spouse IsoPlayer health/death flags are engine-shell state,
                -- not family lifecycle authority; spouse shell lifecycle owns it.
                return false
            end
            if actor.isDead and safe("actor.isDead", function() return actor:isDead() end, false) == true then return true end
            if actor.getHealth and (n(safe("actor.health", function() return actor:getHealth() end, 1), 1) <= 0) then return true end
            return false
        end
        
        local function getActivePlayer()
            if getSpecificPlayer then
                local p = safe("getSpecificPlayer0", function() return getSpecificPlayer(0) end, nil)
                if p then return p end
            end
            if getPlayer then return safe("getPlayer", function() return getPlayer() end, nil) end
            return nil
        end
        
        local function distSq(a, b)
            if not a or not b or not a.getX or not b.getX then return nil end
            local ax = n(safe("a.x", function() return a:getX() end, 0), 0)
            local ay = n(safe("a.y", function() return a:getY() end, 0), 0)
            local bx = n(safe("b.x", function() return b:getX() end, ax), ax)
            local by = n(safe("b.y", function() return b:getY() end, ay), ay)
            local dx = ax - bx
            local dy = ay - by
            return dx * dx + dy * dy
        end
        
        local function sameZ(a, b)
            if not a or not b or not a.getZ or not b.getZ then return true end
            local az = safe("a.z", function() return a:getZ() end, nil)
            local bz = safe("b.z", function() return b:getZ() end, nil)
            if az == nil or bz == nil then return true end
            return math.floor(n(az, 0)) == math.floor(n(bz, 0))
        end
        
        local function hasTimedActions(actor)
            if not actor then return false end
            if actor.hasTimedActions then
                return safe("hasTimedActions", function() return actor:hasTimedActions() end, false) == true
            end
            return false
        end
        
        local function setVar(actor, key, value)
            if not actor or not key then return false end
            if actor.setVariable then
                return safe("setVariable", function() actor:setVariable(tostring(key), value) return true end, false) == true
            end
            if actor.SetVariable then
                return safe("SetVariable", function() actor:SetVariable(tostring(key), value) return true end, false) == true
            end
            return false
        end
        
        local function faceTarget(actor, target)
            if not actor or not target or not target.getX then return end
            if actor.faceThisObjectAlt then
                safe("faceThisObjectAlt", function() actor:faceThisObjectAlt(target) end, nil)
            elseif actor.faceThisObject then
                safe("faceThisObject", function() actor:faceThisObject(target) end, nil)
            end
        end
        
        function A.registerIntent(id, spec)
            if not id or id == "" or type(spec) ~= "table" then return false end
            spec.id = tostring(id)
            A.registry[tostring(id)] = spec
            return true
        end
        
        function A.getIntent(id)
            return A.registry[tostring(id or "")]
        end
        
        local function gate(actor, spec, target, opts)
            if WolfBond.Config.animationArchitectureEnabled ~= true then return false, "disabled" end
            if not actor then return false, "no_actor" end
            if isDead(actor) then return false, "actor_dead" end
            if actor.getVehicle and safe("actor.vehicle", function() return actor:getVehicle() end, nil) ~= nil then return false, "actor_vehicle" end
        
            local active = getActivePlayer()
            local allowActive = opts.allowActivePlayer == true or spec.allowActivePlayer == true or WolfBond.Config.animationArchitectureAllowActivePlayerDefault == true
            if actor == active and allowActive ~= true then
                return false, "active_player_blocked"
            end
        
            if WolfBond.Config.animationArchitectureBlockWhenTimedActions == true and opts.force ~= true and spec.allowStack ~= true and hasTimedActions(actor) then
                return false, "actor_has_timed_actions"
            end
        
            if target and target.getX and sameZ(actor, target) ~= true then
                return false, "target_wrong_z"
            end
        
            local maxRange = n(opts.maxRange or spec.maxRange, nil)
            if maxRange and target and target.getX then
                local d2 = distSq(actor, target)
                if d2 and d2 > maxRange * maxRange then
                    return false, "target_too_far"
                end
            end
        
            local md = actor.getModData and actor:getModData() or nil
            if md then
                local nowTick = tickNow()
                local key = "WolfBondAnimGap_" .. tostring(spec.family or spec.id or "default")
                local last = n(md[key], -999999)
                local gap = n(opts.minGapTicks or spec.minGapTicks or WolfBond.Config.animationArchitectureMinGapTicks, 45)
                if opts.force ~= true and gap > 0 and (nowTick - last) < gap then
                    return false, "cooldown"
                end
                md[key] = nowTick
            end
        
            return true, "ok"
        end
        
        local function playExt(actor, spec, target, opts)
            if not actor or not actor.reportEvent then return false, "ext_no_reportEvent" end
            faceTarget(actor, target)
            setVar(actor, "Ext", tostring(spec.ext or "TiredStretch"))
            safe("EventDoExt", function() actor:reportEvent("EventDoExt") end, nil)
            return true, "ext:" .. tostring(spec.ext)
        end
        
        local function playEmote(actor, spec, target, opts)
            if not actor or not actor.playEmote then return false, "emote_unavailable" end
            faceTarget(actor, target)
            local emote = tostring(spec.emote or "")
            if emote == "" or emote == "none" then return false, "emote_none" end
            local ok = safe("playEmote", function() actor:playEmote(emote) return true end, false)
            if ok == true then return true, "emote:" .. emote end
            return false, "emote_failed"
        end
        
        local function playTimedAction(actor, spec, target, opts)
            if not ISTimedActionQueue or not ISTimedActionQueue.add then return false, "queue_unavailable" end
            if not WolfBondCosmeticAnimAction then return false, "action_class_missing" end
            local queued = safe("queue.WolfBondCosmeticAnimAction", function()
                ISTimedActionQueue.add(WolfBondCosmeticAnimAction:new(actor, spec, target, opts))
                return true
            end, false)
            if queued == true then return true, "timedAction:" .. tostring(spec.actionAnim) end
            return false, "queue_failed"
        end
        
        function A.request(actor, intentId, target, opts)
            opts = opts or {}
            A.stats.requested = (A.stats.requested or 0) + 1
        
            local spec = A.getIntent(intentId)
            if not spec then
                A.stats.skipped = (A.stats.skipped or 0) + 1
                A.stats.last = "missing_intent:" .. tostring(intentId)
                log(A.stats.last)
                return false, A.stats.last
            end
        
            local allowed, reason = gate(actor, spec, target, opts)
            if allowed ~= true then
                A.stats.skipped = (A.stats.skipped or 0) + 1
                A.stats.last = "skip:" .. tostring(intentId) .. ":" .. tostring(reason)
                log(A.stats.last)
                return false, A.stats.last
            end
        
            local mode = tostring(opts.mode or spec.mode or "timedAction")
            local ok, result
            if mode == "ext" then
                ok, result = playExt(actor, spec, target, opts)
            elseif mode == "emote" then
                ok, result = playEmote(actor, spec, target, opts)
            elseif mode == "none" then
                ok, result = true, "none"
            else
                ok, result = playTimedAction(actor, spec, target, opts)
            end
        
            if ok == true then
                A.stats.played = (A.stats.played or 0) + 1
                A.stats.last = "ok:" .. tostring(intentId) .. ":" .. tostring(result)
                log(A.stats.last)
                return true, A.stats.last
            end
        
            A.stats.failed = (A.stats.failed or 0) + 1
            A.stats.last = "failed:" .. tostring(intentId) .. ":" .. tostring(result)
            log(A.stats.last)
            return false, A.stats.last
        end
        
        function A.requestForInactiveSpouse(intentId, target, opts)
            opts = opts or {}
            local active = getActivePlayer()
            local spouse = nil
        
            if WolfCompanion and WolfCompanion.getInactiveMember then
                spouse = safe("WolfCompanion.getInactiveMember", function() return WolfCompanion.getInactiveMember() end, nil)
            end
            if not spouse and WolfCompanion and WolfCompanion.members then
                for i = 1, #WolfCompanion.members do
                    local m = WolfCompanion.members[i]
                    if m and m ~= active and isDead(m) ~= true then spouse = m break end
                end
            end
        
            if not spouse then return false, "no_inactive_spouse" end
            return A.request(spouse, intentId, target or active, opts)
        end
        
        function A.PrintState()
            print("===== WolfBond Animation Architecture " .. tostring(A.version) .. " =====")
            print("enabled=" .. tostring(WolfBond.Config.animationArchitectureEnabled)
                .. " debug=" .. tostring(WolfBond.Config.animationArchitectureDebug)
                .. " intents=" .. tostring(A.countIntents and A.countIntents() or "?"))
            print("requested=" .. tostring(A.stats.requested)
                .. " played=" .. tostring(A.stats.played)
                .. " skipped=" .. tostring(A.stats.skipped)
                .. " failed=" .. tostring(A.stats.failed)
                .. " last=" .. tostring(A.stats.last))
            for id, spec in pairs(A.registry or {}) do
                print("intent=" .. tostring(id)
                    .. " mode=" .. tostring(spec.mode)
                    .. " family=" .. tostring(spec.family)
                    .. " anim=" .. tostring(spec.actionAnim or spec.ext or spec.emote or "none")
                    .. " note=" .. tostring(spec.note or ""))
            end
            print("===== End WolfBond Animation Architecture =====")
        end
        
        function A.countIntents()
            local c = 0
            for _ in pairs(A.registry or {}) do c = c + 1 end
            return c
        end
        
        -- Convenience globals for console testing.
        WolfBond_RequestAnimation = function(actor, intentId, target, opts)
            return WolfBond.Animation.request(actor, intentId, target, opts)
        end
        
        WolfBond_RequestSpouseAnimation = function(intentId, target, opts)
            return WolfBond.Animation.requestForInactiveSpouse(intentId, target, opts)
        end
        
        WolfBond_PrintAnimationArchitecture = function()
            return WolfBond.Animation.PrintState()
        end
        
        --------------------------------------------------
        -- VANILLA-FIRST INTENT REGISTRY
        --------------------------------------------------
        
        -- Spouse/partner care.
        A.registerIntent("spouse.feed_offer", {
            mode = "timedAction",
            family = "feed",
            actionAnim = "AnimalLure",
            duration = 75,
            maxRange = 2.0,
            metabolic = "LightDomestic",
            note = "Vanilla offering/reaching gesture. Caller handles real food transfer/eat action.",
        })
        
        A.registerIntent("spouse.feed_close_low", {
            mode = "timedAction",
            family = "feed",
            actionAnim = "AnimalLureLow",
            duration = 80,
            maxRange = 2.0,
            metabolic = "LightDomestic",
            note = "Lower offering gesture; useful if target is seated/low.",
        })
        
        A.registerIntent("spouse.give_pills", {
            mode = "timedAction",
            family = "medicine",
            actionAnim = "TakePills",
            duration = 70,
            maxRange = 2.0,
            metabolic = "LightDomestic",
            note = "Looks like medication handling. Real item/effect must be owned by caller.",
        })
        
        -- Baby care using vanilla assets only.
        A.registerIntent("baby.feed_bottle_vanilla", {
            mode = "timedAction",
            family = "baby_feed",
            actionAnim = "AnimalLureLow",
            duration = 115,
            maxRange = 2.2,
            metabolic = "LightDomestic",
            note = "Vanilla fallback for bottle/food offering. Prefer BabyCare custom FeedBaby only in a separate optional provider.",
        })
        
        A.registerIntent("baby.feed_spoon_vanilla", {
            mode = "timedAction",
            family = "baby_feed",
            actionAnim = "LootLow",
            animVariables = { LootPosition = "Low" },
            clearVariablesOnStop = { "LootPosition" },
            duration = 120,
            maxRange = 2.2,
            metabolic = "LightDomestic",
            note = "Vanilla low handling loop for spoon/jar feeding.",
        })
        
        A.registerIntent("baby.change_diaper", {
            mode = "timedAction",
            family = "baby_diaper",
            actionAnim = "LootLow",
            animVariables = { LootPosition = "Low" },
            clearVariablesOnStop = { "LootPosition" },
            duration = 125,
            maxRange = 2.2,
            metabolic = "LightDomestic",
            note = "Safe low-object handling. Caller calls WolfBondBabyCare.MarkChanged after success.",
        })
        
        A.registerIntent("baby.clean_wipes", {
            mode = "timedAction",
            family = "baby_clean",
            actionAnim = "ScrubClothWithSoap",
            duration = 105,
            maxRange = 2.2,
            metabolic = "LightDomestic",
            note = "Vanilla cloth-scrub action; good for wipes/diaper cleanup.",
        })
        
        A.registerIntent("baby.bathe_sink_safe", {
            mode = "timedAction",
            family = "baby_clean",
            actionAnim = "WashFace",
            duration = 105,
            maxRange = 2.2,
            metabolic = "LightDomestic",
            note = "Very safe wash gesture. Does not call risky bathing/seating states.",
        })
        
        -- Medical/treatment.
        A.registerIntent("medical.check_partner", {
            mode = "timedAction",
            family = "medical",
            actionAnim = "MedicalCheck",
            duration = 95,
            maxRange = 2.0,
            metabolic = "LightDomestic",
            note = "Closest vanilla partner-treatment visual. Existing health-panel direct-open remains separate.",
        })
        
        A.registerIntent("medical.treat_upper_safe", {
            mode = "timedAction",
            family = "medical",
            actionAnim = "MedicalCheck",
            duration = 110,
            maxRange = 2.0,
            metabolic = "LightDomestic",
            note = "Safe partner upper-body treatment placeholder. Avoids self-bandage body ownership.",
        })
        
        A.registerIntent("medical.treat_lower_safe", {
            mode = "timedAction",
            family = "medical",
            actionAnim = "LootLow",
            animVariables = { LootPosition = "Low" },
            clearVariablesOnStop = { "LootPosition" },
            duration = 115,
            maxRange = 2.0,
            metabolic = "LightDomestic",
            note = "Safe partner lower-body treatment placeholder.",
        })
        
        A.registerIntent("medical.self_bandage_upper_visual", {
            mode = "timedAction",
            family = "medical_selfstyle",
            actionAnim = "Bandage",
            animVariables = { BandageType = "UpperBody" },
            clearVariablesOnStop = { "BandageType" },
            duration = 95,
            maxRange = 2.0,
            metabolic = "LightDomestic",
            note = "Experimental-looking self-bandage visual; do not use for partner treatment until tested.",
        })
        
        A.registerIntent("medical.self_bandage_lower_visual", {
            mode = "timedAction",
            family = "medical_selfstyle",
            actionAnim = "Bandage",
            animVariables = { BandageType = "LowerBody" },
            clearVariablesOnStop = { "BandageType" },
            duration = 95,
            maxRange = 2.0,
            metabolic = "LightDomestic",
            note = "Experimental-looking self-bandage visual; do not use for partner treatment until tested.",
        })
        
        -- Hygiene / bathing-ish vanilla visuals.
        A.registerIntent("hygiene.wash_face", {
            mode = "timedAction",
            family = "hygiene",
            actionAnim = "WashFace",
            duration = 85,
            maxRange = 2.0,
            metabolic = "LightDomestic",
            note = "Safe hygiene gesture.",
        })
        
        A.registerIntent("hygiene.scrub_cloth", {
            mode = "timedAction",
            family = "hygiene",
            actionAnim = "ScrubClothWithSoap",
            duration = 105,
            maxRange = 2.0,
            metabolic = "LightDomestic",
            note = "Safe laundry/wipes/sponge-bath gesture.",
        })
        
        A.registerIntent("hygiene.shave_or_groom", {
            mode = "timedAction",
            family = "hygiene",
            actionAnim = "Shave",
            duration = 90,
            maxRange = 2.0,
            metabolic = "LightDomestic",
            note = "Can be reused for cosmetic grooming/makeup prep if face-facing looks acceptable.",
        })
        
        -- Aches / stretching / idle body-language.
        A.registerIntent("comfort.stretch_tired", {
            mode = "ext",
            family = "comfort",
            ext = "TiredStretch",
            maxRange = 8.0,
            note = "Vanilla Ext idle stretch. No timed action queue.",
        })
        
        A.registerIntent("comfort.rub_left_arm", {
            mode = "ext",
            family = "comfort",
            ext = "WipeArmL",
            maxRange = 8.0,
            note = "Vanilla Ext arm rub/wipe. Good for muscle soreness.",
        })
        
        A.registerIntent("comfort.rub_right_arm", {
            mode = "ext",
            family = "comfort",
            ext = "WipeArmR",
            maxRange = 8.0,
            note = "Vanilla Ext arm rub/wipe. Good for muscle soreness.",
        })
        
        A.registerIntent("comfort.pain_torso", {
            mode = "ext",
            family = "comfort",
            ext = "PainTorso",
            maxRange = 8.0,
            note = "Pain body-language only.",
        })
        
        A.registerIntent("comfort.pain_leg_l", {
            mode = "ext",
            family = "comfort",
            ext = "PainLegL",
            maxRange = 8.0,
            note = "Pain body-language only.",
        })
        
        A.registerIntent("comfort.pain_leg_r", {
            mode = "ext",
            family = "comfort",
            ext = "PainLegR",
            maxRange = 8.0,
            note = "Pain body-language only.",
        })
        
        -- Communication gestures kept separate from care mechanics.
        A.registerIntent("gesture.thumbs_up", {
            mode = "emote",
            family = "gesture",
            emote = "thumbsup",
            maxRange = 8.0,
            note = "Positive acknowledgement.",
        })
        
        A.registerIntent("gesture.thank_you", {
            mode = "emote",
            family = "gesture",
            emote = "thankyou",
            maxRange = 8.0,
            note = "After care acknowledgement.",
        })
        
        log("loaded " .. tostring(A.version) .. " intents=" .. tostring(A.countIntents()))
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 053: ZZZZZZZZZZZZ_WolfBond_v1_10d18o_AnimationArchitecture.lua =====
-- ===== BEGIN ABSORBED SOURCE 055: ZZZZZZZZZZZZZ_WolfBond_v1_10d18p5c_ContextSurfacePolicy.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond v1.10d18p5c Context Surface Policy
        -- Keeps normal right-click gameplay clean. If TDDUP Dev Tools is loaded, that
        -- add-on owns the visible debug root; otherwise WolfBond Debug / Archive remains
        -- the fallback archive root.
        
        WolfBond = WolfBond or {}
        WolfBond.ContextSurfacePolicy = WolfBond.ContextSurfacePolicy or {}
        local P = WolfBond.ContextSurfacePolicy
        P.version = "v1.10d18p5h-ttdup-dev-tools-context-policy"
        
        local function apply()
            WolfBond.Config = WolfBond.Config or {}
            WolfBond.Config.familyAwarenessContext = false
            WolfBond.Config.familyEffectsLedgerContext = false
            WolfBond.Config.familySkillAdvisorContext = false
            WolfBond.Config.familyRoleAdvisorContext = false
            WolfBond.Config.pregnancySupportAdvisorContext = false
            WolfBond.Config.familyStatusBoardContext = false
            WolfBond.Config.integratedSmokeTestsContext = false
        
            if WolfBondRelationship and WolfBondRelationship.Config then
                WolfBondRelationship.Config.EnableDebugContextMenu = false
            end
        
            if WolfBondPrivatePlatform and WolfBondPrivatePlatform.Config then
                WolfBondPrivatePlatform.Config.EnablePrivateIntimacyContextMenu = false
                WolfBondPrivatePlatform.Config.PrivateIntimacyContextSurface = "debug_or_wheel"
                WolfBondPrivatePlatform.Config.EnablePrivateIntimacyInteractionWheel = true
                WolfBondPrivatePlatform.Config.DebugMenuEnabled = false
            end
        
            if WolfBondAffectionBridge and WolfBondAffectionBridge.Config then
                WolfBondAffectionBridge.Config.ContextMenuEnabled = false
            end
        
            if WolfBondPregnancyFeatureBridge and WolfBondPregnancyFeatureBridge.SETTINGS then
                WolfBondPregnancyFeatureBridge.SETTINGS.debugMenuVisible = false
            end
        
            if WolfBondPregnancyMorphBridge then
                WolfBondPregnancyMorphBridge.ContextDebugVisible = false
            end
        
            if WolfBondHygieneCore then
                WolfBondHygieneCore.Config = WolfBondHygieneCore.Config or {}
                WolfBondHygieneCore.Config.WorldContextEnabled = false
            end
        
            if WolfBondWellnessCore then
                WolfBondWellnessCore.Config = WolfBondWellnessCore.Config or {}
                WolfBondWellnessCore.Config.WorldContextEnabled = false
            end
        
            if WolfBondChildhood and WolfBondChildhood.Client then
                WolfBondChildhood.Client.ContextEnabled = false
                WolfBondChildhood.Client.WorldDebugContextEnabled = false
                WolfBondChildhood.Client.InventoryDebugContextEnabled = false
            end
        
            if WolfBondBabyCare and WolfBondBabyCare.DebugSpawner then
                WolfBondBabyCare.DebugSpawner.ContextEnabled = false
            end
        
            if WolfBondIntimacy then
                WolfBondIntimacy.CensorshipContextVisible = false
            end
        
            P.applied = true
        end
        
        function P.Apply()
            return apply()
        end
        
        apply()
        if Events and Events.OnGameStart and P.onGameStartRegistered ~= true then
            Events.OnGameStart.Add(apply)
            P.onGameStartRegistered = true
        end
        
        print("[WolfBondContextSurfacePolicy] loaded " .. tostring(P.version) .. "; TDDUP Dev Tools owns categorized testing when loaded; standalone debug roots hidden")
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 055: ZZZZZZZZZZZZZ_WolfBond_v1_10d18p5c_ContextSurfacePolicy.lua =====
-- ===== BEGIN ABSORBED SOURCE 057: ZZZZZZZZZZZZZZ_WolfBond_v1_10d18p5e_SpouseRadialIntegration.lua =====
do
    local function __tdd_up_absorbed_chunk()
        -- WolfBond v1.10d18p5e Spouse Long-Hold Radial Integration
        -- Adds a single "Spouse" slice to the vanilla Emote/Shout long-hold radial.
        -- It does not replace vanilla input handlers and does not create mouse panels.
        
        WolfBond = WolfBond or {}
        WolfBond.SpouseRadialIntegration = WolfBond.SpouseRadialIntegration or {}
        local M = WolfBond.SpouseRadialIntegration
        M.version = "v1.10d18p5e-spouse-emote-radial-slice"
        
        local function install()
            if M.installed == true then return true end
            if not ISEmoteRadialMenu then
                pcall(require, "ISUI/ISEmoteRadialMenu")
            end
            if not ISEmoteRadialMenu then return false end
        
            if ISEmoteRadialMenu.init then
                pcall(function() ISEmoteRadialMenu:init() end)
            end
            ISEmoteRadialMenu.menu = ISEmoteRadialMenu.menu or ISEmoteRadialMenu.defaultMenu or {}
            ISEmoteRadialMenu.icons = ISEmoteRadialMenu.icons or {}
        
            if getTexture then
                ISEmoteRadialMenu.icons["wolfbond_spouse"] = getTexture("media/ui/emotes/heart.png")
            end
        
            ISEmoteRadialMenu.menu["wolfbond_spouse"] = {
                name = "Spouse",
            }
        
            if not M.originalEmote and type(ISEmoteRadialMenu.emote) == "function" then
                M.originalEmote = ISEmoteRadialMenu.emote
                ISEmoteRadialMenu.emote = function(self, emote)
                    if emote == "wolfbond_spouse" then
                        if WolfBondPrivatePlatform and WolfBondPrivatePlatform.InteractionWheel and WolfBondPrivatePlatform.InteractionWheel.Open then
                            return WolfBondPrivatePlatform.InteractionWheel.Open(self and self.playerNum or 0)
                        end
                        if WolfBond_ShowSpouseInteractionWheel then
                            return WolfBond_ShowSpouseInteractionWheel(self and self.playerNum or 0)
                        end
                        print("[WolfBondSpouseRadialIntegration] spouse wheel unavailable")
                        return
                    end
                    return M.originalEmote(self, emote)
                end
            end
        
            M.installed = true
            print("[WolfBondSpouseRadialIntegration] loaded " .. tostring(M.version) .. "; vanilla emote long-hold gains Spouse slice")
            return true
        end
        
        install()
        if Events and Events.OnGameStart then Events.OnGameStart.Add(install) end
        if Events and Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function() install() end) end
        
        return M
    end
    __tdd_up_absorbed_chunk()
end
-- ===== END ABSORBED SOURCE 057: ZZZZZZZZZZZZZZ_WolfBond_v1_10d18p5e_SpouseRadialIntegration.lua =====

-- ===== HF24 ABSORBED LATE BRIDGE: ZZZZ_TDDUP_FamilyControls_Apply.lua =====
do
    local function __tdd_up_late_family_bridge()
        -- Late client-side bridge retry.
        -- Keeps this module safe if FamilyCore or PrivateAdultAddon load after the shared file.
        
        pcall(require, "TDDUPFamilyControls/TDDUP_FamilyControls_Core")
        
        if TDDUPFamilyControls and TDDUPFamilyControls.ApplyAll then
            TDDUPFamilyControls.ApplyAll("late_client_load")
        end
        
        print("[TDDUPFamilyControls] late bridge loaded; console: TDDUP_FamilyControls_Status(), TDDUP_FamilyControls_MoodAudit()")
    end
    __tdd_up_late_family_bridge()
end


-- ===== HF24 ABSORBED LATE BRIDGE: ZZZZZZ_TDDUP_ParenthoodBridge_Reinforcer.lua =====
do
    local function __tdd_up_late_family_bridge()
        -- TDDUP Parenthood Bridge Patch
        -- WolfForge v0.1
        --
        -- Purpose:
        --   Reinforce the safest documented Parenthood handoff:
        --     TDDUPPrivateAdultAddon -> PregnancyCore/FeatureBridge -> FamilyStateHub
        --     -> FamilyLifecycleBirthActuator -> BabyCare/newborn -> lactation.
        --
        -- Safety:
        --   * Does not start private scenes.
        --   * Does not own animations.
        --   * Does not create adult runtime assets.
        --   * Does not replace FamilyCore or PrivateAdultAddon modules.
        --   * Only retries bridge guard installation and exposes diagnostics.
        
        TDDUPParenthoodBridge = TDDUPParenthoodBridge or TTDUPParenthoodBridge or {}
        TTDUPParenthoodBridge = TDDUPParenthoodBridge
        local Bridge = TDDUPParenthoodBridge
        
        Bridge.VERSION = "v0.4-hf24-integrated-parenthood-bridge"
        Bridge.expectedFamilyCore = "integrated into TDDUPMarriageCompanion HF24"
        Bridge.expectedPrivateAddon = "integrated private runtime in TDDUPMarriageCompanion HF24"
        Bridge.tick = Bridge.tick or 0
        Bridge.installAttempts = Bridge.installAttempts or 0
        Bridge.lastInstallReason = Bridge.lastInstallReason or "not_started"
        Bridge.lastInstallResult = Bridge.lastInstallResult or "not_started"
        Bridge.debug = Bridge.debug == true
        
        local function log(msg, force)
            if force == true or Bridge.debug == true then
                print("[TDDUPParenthoodBridgePatch] " .. tostring(msg))
            end
        end
        
        local function safe(label, fn, fallback)
            local ok, a, b, c = pcall(fn)
            if ok then
                if a == nil then return fallback end
                return a, b, c
            end
            log("safe failed " .. tostring(label) .. " err=" .. tostring(a), false)
            return fallback
        end
        
        local function requireOptional(path)
            if not path then return nil end
            local ok, result = pcall(require, path)
            if ok then return result end
            return nil
        end
        
        local function md(actor)
            if actor and actor.getModData then
                return safe("actor:getModData", function() return actor:getModData() end, nil)
            end
            return nil
        end
        
        local function actorName(actor)
            if not actor then return "nil" end
            if actor.getFullName then
                local name = safe("actor:getFullName", function() return actor:getFullName() end, nil)
                if name and tostring(name) ~= "" then return tostring(name) end
            end
            if actor.getUsername then
                local name = safe("actor:getUsername", function() return actor:getUsername() end, nil)
                if name and tostring(name) ~= "" then return tostring(name) end
            end
            return tostring(actor)
        end
        
        local function hasFunction(root, fnName)
            return type(root) == "table" and type(root[fnName]) == "function"
        end
        
        function Bridge.RequireModules()
            -- These are optional, cached requires.  Missing modules never hard-crash
            -- this bridge; the Status output will show what failed to load.
            requireOptional("WolfBondPregnancyCore/WBPregnancyCore")
            requireOptional("WolfBondPregnancyCore/WBPregnancyUnifiedState")
        
        
            requireOptional("WolfBondPrivatePlatform/WBP_Lactation")
            requireOptional("WolfBondPrivatePlatform/WBP_Fertility")
            requireOptional("WolfBondPrivatePlatform/WBP_FamilySafety")
            return true
        end
        
        function Bridge.ApplySafeDefaults()
            WolfBond = WolfBond or {}
            WolfBond.Config = WolfBond.Config or {}
        
            -- Preserve explicit false values where the user/dev intentionally disabled a lane.
            if WolfBond.Config.familyLifecycleActuatorsEnabled ~= false then WolfBond.Config.familyLifecycleActuatorsEnabled = true end
            if WolfBond.Config.familyLifecycleBirthActuatorEnabled ~= false then WolfBond.Config.familyLifecycleBirthActuatorEnabled = true end
            if WolfBond.Config.familyLifecyclePrivateBirthGuardEnabled ~= false then WolfBond.Config.familyLifecyclePrivateBirthGuardEnabled = true end
            WolfBond.Config.familyLifecycleAutoBirthFromHub = false -- HF56: do not auto-birth from hub laborPending
            if WolfBond.Config.familyLifecycleAutoCreateNewborn ~= false then WolfBond.Config.familyLifecycleAutoCreateNewborn = true end
            if WolfBond.Config.familyLifecycleStrictBirthLock ~= false then WolfBond.Config.familyLifecycleStrictBirthLock = true end
        
            -- Keep child actor spawning disabled in this bridge layer.  FamilyCore owns
            -- profile/item-based child progression; this patch should never make actors.
            WolfBond.Config.familyLifecycleChildActorEnabled = false
            return true
        end
        
        function Bridge.Install(reason)
            Bridge.installAttempts = (Bridge.installAttempts or 0) + 1
            Bridge.lastInstallReason = tostring(reason or "manual")
        
            Bridge.RequireModules()
            Bridge.ApplySafeDefaults()
        
            local coreGuard = false
            local privateGuard = false
            local lifecycleUpdated = false
        
            if WolfBond and WolfBond.FamilyBirthActuator and WolfBond.FamilyBirthActuator.InstallGuards then
                safe("FamilyBirthActuator.InstallGuards", function()
                    return WolfBond.FamilyBirthActuator.InstallGuards()
                end, false)
            end
        
            if WolfBondPregnancyCore and WolfBondPregnancyCore._WolfBondFamilyLifecycleTriggerBirthWrapped == true then
                coreGuard = true
            end
        
            if WolfBondPrivatePlatform
                and WolfBondPrivatePlatform.Fertility
                and WolfBondPrivatePlatform.Fertility._WolfBondFamilyLifecycleGiveBirthWrapped == true then
                privateGuard = true
            end
        
            if WolfBond and WolfBond.FamilyLifecycleActuators and WolfBond.FamilyLifecycleActuators.Update then
                lifecycleUpdated = safe("FamilyLifecycleActuators.Update", function()
                    return WolfBond.FamilyLifecycleActuators.Update("TDDUPParenthoodBridgePatch:" .. tostring(reason or "manual"))
                end, false) == true
            elseif WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.Update then
                lifecycleUpdated = safe("FamilyStateHub.Update", function()
                    return WolfBond.FamilyStateHub.Update("TDDUPParenthoodBridgePatch:" .. tostring(reason or "manual"))
                end, false) ~= false
            end
        
            Bridge.coreBirthGuardInstalled = coreGuard
            Bridge.privateBirthGuardInstalled = privateGuard
            Bridge.lifecycleUpdated = lifecycleUpdated
            Bridge.fullyInstalled = coreGuard == true and privateGuard == true
            Bridge.lastInstallResult = "coreGuard=" .. tostring(coreGuard)
                .. " privateGuard=" .. tostring(privateGuard)
                .. " lifecycleUpdated=" .. tostring(lifecycleUpdated)
        
            if Bridge.fullyInstalled == true and Bridge._announced ~= true then
                Bridge._announced = true
                log("installed " .. tostring(Bridge.VERSION) .. " " .. tostring(Bridge.lastInstallResult), true)
            end
        
            return Bridge.fullyInstalled, Bridge.lastInstallResult
        end
        
        function Bridge.SyncActor(actor, reason)
            Bridge.Install(reason or "SyncActor")
            actor = actor or (getPlayer and getPlayer() or nil)
            if not actor then return false, "no actor" end
        
            local fertility = WolfBondPrivatePlatform and WolfBondPrivatePlatform.Fertility or nil
            if fertility and fertility.UpdateActor then
                safe("PrivatePlatform.Fertility.UpdateActor", function() return fertility.UpdateActor(actor) end, nil)
            end
        
            if WolfBondPregnancyCore and WolfBondPregnancyCore.WriteUnifiedState then
                safe("PregnancyCore.WriteUnifiedState", function() return WolfBondPregnancyCore.WriteUnifiedState(actor) end, nil)
            end
        
            if WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.Update then
                safe("FamilyStateHub.Update", function() return WolfBond.FamilyStateHub.Update("TDDUPParenthoodBridgePatch.SyncActor") end, nil)
            end
        
            if WolfBond and WolfBond.FamilyLifecycleActuators and WolfBond.FamilyLifecycleActuators.Update then
                safe("FamilyLifecycleActuators.Update", function() return WolfBond.FamilyLifecycleActuators.Update("TDDUPParenthoodBridgePatch.SyncActor") end, nil)
            end
        
            return true, "synced " .. tostring(actorName(actor))
        end
        
        function Bridge.GetActorPregnancy(actor)
            actor = actor or (getPlayer and getPlayer() or nil)
            if not actor then return nil end
        
            if WolfBondPregnancyCore and WolfBondPregnancyCore.WriteUnifiedState then
                local unified = safe("PregnancyCore.WriteUnifiedState", function() return WolfBondPregnancyCore.WriteUnifiedState(actor) end, nil)
                if unified then return unified end
            elseif WolfBondPregnancyCore and WolfBondPregnancyCore.GetUnifiedState then
                local unified = safe("PregnancyCore.GetUnifiedState", function() return WolfBondPregnancyCore.GetUnifiedState(actor) end, nil)
                if unified then return unified end
            end
        
            local data = md(actor)
            if not data then return nil end
            return data.WolfBondPregnancyUnifiedState
                or data.WolfBondPregnancyFeatureBridge
                or data.WolfBondPrivatePregnancy
                or data.WolfBondPregnancyState
        end
        
        function Bridge.Status(actor, printToConsole)
            Bridge.RequireModules()
            actor = actor or (getPlayer and getPlayer() or nil)
        
            local status = {
                version = Bridge.VERSION,
                expectedFamilyCore = Bridge.expectedFamilyCore,
                expectedPrivateAddon = Bridge.expectedPrivateAddon,
                installAttempts = Bridge.installAttempts or 0,
                lastInstallReason = Bridge.lastInstallReason,
                lastInstallResult = Bridge.lastInstallResult,
        
                familyRegistry = WolfBond and WolfBond.FamilyLifecycleRegistry and WolfBond.FamilyLifecycleRegistry.version or "missing",
                familyBirthActuator = WolfBond and WolfBond.FamilyBirthActuator and WolfBond.FamilyBirthActuator.version or "missing",
                familyLifecycleActuators = WolfBond and WolfBond.FamilyLifecycleActuators and WolfBond.FamilyLifecycleActuators.version or "missing",
                familyStateHub = WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.version or "missing",
        
                pregnancyCore = WolfBondPregnancyCore and WolfBondPregnancyCore.VERSION or "missing",
                pregnancyUnified = WolfBondPregnancyCore and WolfBondPregnancyCore.UnifiedState and WolfBondPregnancyCore.UnifiedState.version or "missing",
                pregnancyFeatureBridge = WolfBondPregnancyFeatureBridge and WolfBondPregnancyFeatureBridge.VERSION or "not_loaded",
        
                privatePlatform = WolfBondPrivatePlatform and (WolfBondPrivatePlatform.VERSION or "present") or "missing",
                fertility = WolfBondPrivatePlatform and WolfBondPrivatePlatform.Fertility and WolfBondPrivatePlatform.Fertility.VERSION or "missing",
                lactation = WolfBondPrivatePlatform and WolfBondPrivatePlatform.Lactation and WolfBondPrivatePlatform.Lactation.version or "missing",
        
                coreBirthGuardInstalled = WolfBondPregnancyCore and WolfBondPregnancyCore._WolfBondFamilyLifecycleTriggerBirthWrapped == true,
                privateBirthGuardInstalled = WolfBondPrivatePlatform
                    and WolfBondPrivatePlatform.Fertility
                    and WolfBondPrivatePlatform.Fertility._WolfBondFamilyLifecycleGiveBirthWrapped == true,
        
                actor = actorName(actor),
                pregnancy = Bridge.GetActorPregnancy(actor),
            }
        
            if printToConsole == true then
                print("===== TDDUP Parenthood Bridge Status " .. tostring(Bridge.VERSION) .. " =====")
                print("FamilyRegistry=" .. tostring(status.familyRegistry))
                print("FamilyBirthActuator=" .. tostring(status.familyBirthActuator))
                print("LifecycleActuators=" .. tostring(status.familyLifecycleActuators))
                print("FamilyStateHub=" .. tostring(status.familyStateHub))
                print("PregnancyCore=" .. tostring(status.pregnancyCore))
                print("PregnancyUnified=" .. tostring(status.pregnancyUnified))
                print("PrivatePlatform=" .. tostring(status.privatePlatform))
                print("Fertility=" .. tostring(status.fertility))
                print("Lactation=" .. tostring(status.lactation))
                print("CoreBirthGuardInstalled=" .. tostring(status.coreBirthGuardInstalled))
                print("PrivateBirthGuardInstalled=" .. tostring(status.privateBirthGuardInstalled))
                print("Actor=" .. tostring(status.actor))
                local p = status.pregnancy or {}
                if type(p) == "table" then
                    print("Pregnancy active=" .. tostring(p.active or p.pregnant)
                        .. " stage=" .. tostring(p.stage)
                        .. " progress01=" .. tostring(p.progress01 or p.progress)
                        .. " laborPending=" .. tostring(p.laborPending)
                        .. " postpartum=" .. tostring(p.postpartum)
                        .. " birthCompleted=" .. tostring(p.birthCompleted))
                else
                    print("Pregnancy=" .. tostring(p))
                end
            end
        
            return status
        end
        
        function TDDUP_ParenthoodBridge_Install()
            return Bridge.Install("console")
        end
        
        function TDDUP_ParenthoodBridge_Status()
            return Bridge.Status(getPlayer and getPlayer() or nil, true)
        end
        
        function TDDUP_ParenthoodBridge_Sync()
            return Bridge.SyncActor(getPlayer and getPlayer() or nil, "console")
        end
        
        -- Legacy console aliases from the temporary TTDUP naming pass.
        function TTDUP_ParenthoodBridge_Install()
            return TDDUP_ParenthoodBridge_Install()
        end
        
        function TTDUP_ParenthoodBridge_Status()
            return TDDUP_ParenthoodBridge_Status()
        end
        
        function TTDUP_ParenthoodBridge_Sync()
            return TDDUP_ParenthoodBridge_Sync()
        end
        
        function Bridge.OnGameStart()
            Bridge.Install("OnGameStart")
        end
        
        function Bridge.OnMinute()
            if Bridge.fullyInstalled == true or (Bridge.installAttempts or 0) >= 5 then
                if Events and Events.EveryOneMinute and Events.EveryOneMinute.Remove and Bridge._minuteRegistered == true then
                    pcall(function() Events.EveryOneMinute.Remove(Bridge.OnMinute) end)
                end
                Bridge._minuteRegistered = false
                return
            end
            Bridge.Install("EveryOneMinuteRetry")
        end

        if Events and Events.OnGameStart and Bridge._onGameStartRegistered ~= true then
            Events.OnGameStart.Add(Bridge.OnGameStart)
            Bridge._onGameStartRegistered = true
        end
        
        if Events and Events.EveryOneMinute and Bridge._minuteRegistered ~= true then
            Events.EveryOneMinute.Add(Bridge.OnMinute)
            Bridge._minuteRegistered = true
        end
        
        Bridge.Install("LuaLoad")
        
        print("[TDDUPParenthoodBridgePatch] loaded " .. tostring(Bridge.VERSION))
        return Bridge
    end
    __tdd_up_late_family_bridge()
end
