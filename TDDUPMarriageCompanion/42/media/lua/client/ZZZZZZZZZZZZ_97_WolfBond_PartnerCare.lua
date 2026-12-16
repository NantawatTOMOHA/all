-- Till Death Do Us Part / WolfBond
-- v1.1.15 Partner Care / actor-owned floating dialogue
-- One-shot spouse -> player vanilla first-aid assistant.
-- IMPORTANT: this is not the removed custom medical/health framework.  It reads
-- the player's vanilla BodyDamage and queues vanilla first-aid timed actions.

pcall(require, "TimedActions/ISBaseTimedAction")
pcall(require, "TimedActions/ISInventoryTransferAction")
pcall(require, "TimedActions/ISApplyBandage")
pcall(require, "TimedActions/ISDisinfect")
pcall(require, "TimedActions/ISStitch")
pcall(require, "TimedActions/ISRemoveGlass")
pcall(require, "TimedActions/ISRemoveBullet")
pcall(require, "TimedActions/ISSplint")
pcall(require, "TimedActions/ISCleanBurn")

-- Phase A v1.1.15: Treat dialogue owns a deterministic route to the selected
-- dialogue surface.  Do not depend on passive file-load order for these modules.
pcall(require, "WolfBond/WolfBond_DialogueOptions")
pcall(require, "WolfBond/WolfBond_PairedDialogue")
pcall(require, "WolfBond/WolfBond_CareDialogueContent")

WolfBond = WolfBond or {}
WolfBond.PartnerCare = WolfBond.PartnerCare or {}
local C = WolfBond.PartnerCare

C.VERSION = "v1.1.27-personality-care-dialogue"
C.state = C.state or {
    active = false,
    doctor = nil,
    patient = nil,
    stage = "idle",
    steps = 0,
    treated = 0,
    lastTick = 0,
    lastPathTick = -9999,
    lastSignature = nil,
    repeatCount = 0,
    disabled = {},
    lastReason = nil,
}

local function safe(label, fn, fallback)
    local ok, value = pcall(fn)
    if ok then return value end
    print("[WolfBond PartnerCare " .. C.VERSION .. "] " .. tostring(label) .. " failed: " .. tostring(value))
    return fallback
end

local function num(v, d)
    v = tonumber(v)
    if v == nil then return d or 0 end
    return v
end

local function core()
    return rawget(_G, "TDDUPCompanionCore")
end

local function coreState()
    local K = core()
    return K and K.state or nil
end

local function corePrivate()
    local K = core()
    return K and K.Private or nil
end

local function actorName(ch)
    if not ch then return "none" end
    return safe("actorName", function()
        local d = ch:getDescriptor()
        if d and d.getForename then return tostring(d:getForename()) end
        return tostring(ch:getUsername())
    end, "partner")
end

local function floatingModeSelected()
    if WolfBond and WolfBond.DialogueOptions and type(WolfBond.DialogueOptions.getDisplayMode) == "function" then
        local mode = safe("DialogueOptions.getDisplayMode", function()
            return WolfBond.DialogueOptions.getDisplayMode()
        end, nil)
        if mode ~= nil then
            mode = string.lower(tostring(mode))
            return mode == "floating" or mode == "float" or mode == "overhead" or mode == "say"
        end
    end

    local sv = SandboxVars
    if type(sv) == "table" then
        local ids = { "TDDUP", "MarriageCompanion", "TDDUPMarriageCompanion", "WolfBond" }
        for i = 1, #ids do
            local t = sv[ids[i]]
            if type(t) == "table" and t.DialogueDisplayMode ~= nil then
                local value = t.DialogueDisplayMode
                if tonumber(value) == 1 then return true end
                local text = string.lower(tostring(value))
                if text == "floating" or text == "float" or text == "overhead" or text == "say" then
                    return true
                end
                return false
            end
        end
    end
    return false
end

local function floatingSayFallback(character, text, reason)
    if not floatingModeSelected() or not character then
        return false
    end

    local active = nil
    if getPlayer then
        active = safe("getPlayer.active", function() return getPlayer() end, nil)
    end

    -- v1.1.14: never native-Say an inactive spouse. B42 visually re-homes that
    -- bubble to player 0. If the router exists, ask its anchored overhead helper
    -- to preserve the real speaker body instead.
    if active and character ~= active then
        local PD = WolfBond and WolfBond.PairedDialogue or nil
        if PD and type(PD.addFloatingText) == "function" then
            local role = nil
            if type(PD.resolveRoleForCharacter) == "function" then
                role = safe("PairedDialogue.resolveRoleForCharacter.fallback", function()
                    return PD.resolveRoleForCharacter(character, nil)
                end, nil)
            end
            local anchored = safe("PairedDialogue.addFloatingText.fallback", function()
                local ok, why = PD.addFloatingText(character, tostring(text), role, { forceFloating = true })
                return { ok = ok, why = why }
            end, nil)
            if anchored and anchored.ok ~= false then
                print("[TDDUP FloatSurface v1.1.15] fallbackAnchored source=partnercare.command reason="
                    .. tostring(reason) .. " role=" .. tostring(role))
                return true
            end
        end
        print("[TDDUP FloatSurface v1.1.15] inactiveSayBlocked source=partnercare.command reason="
            .. tostring(reason))
        return false
    end

    if not character.Say then return false end
    return safe("Say.floating-active-only-fallback", function()
        character:Say(tostring(text))
        print("[TDDUP FloatSurface v1.1.15] fallbackActiveSay source=partnercare.command reason="
            .. tostring(reason))
        return true
    end, false) == true
end

local function ensureDialogueRouter(reason)
    local PD = WolfBond and WolfBond.PairedDialogue or nil
    if PD and type(PD.say) == "function" then return PD, "already_loaded" end

    if type(_G.WolfBondEnsureDialogueRouter) == "function" then
        safe("dialogue bootstrap", function()
            _G.WolfBondEnsureDialogueRouter(reason or "partnercare")
        end, nil)
    else
        safe("require DialogueOptions", function() require "WolfBond/WolfBond_DialogueOptions" end, nil)
        safe("require PairedDialogue", function() require "WolfBond/WolfBond_PairedDialogue" end, nil)
    end

    PD = WolfBond and WolfBond.PairedDialogue or nil
    if PD and type(PD.say) == "function" then return PD, "loaded" end
    return nil, "unavailable"
end

local function say(ch, text)
    if not ch or not text or tostring(text) == "" then return false end

    -- Phase B: Treat Me has a dedicated actor-anchored Floating path from Phase A.
    -- Prepare pet names BEFORE that branch; do not change its speaker ownership.
    local pet = WolfBond and WolfBond.PetNames or nil
    if pet and type(pet.prepareDirectLine) == "function" then
        local ok, prepared = pcall(pet.prepareDirectLine, ch, text, "partnercare.command")
        if ok and type(prepared) == "string" then text = prepared end
    end

    local PD, routerWhy = ensureDialogueRouter("partnercare.command")
    local role = nil
    if PD and type(PD.resolveRoleForCharacter) == "function" then
        role = safe("PairedDialogue.resolveRoleForCharacter", function()
            return PD.resolveRoleForCharacter(ch, nil)
        end, nil)
    end

    -- Phase A v1.1.15 Treat-specific ownership rule.
    --
    -- Native IsoPlayer:Say() cannot represent an inactive spouse shell correctly
    -- in this B42.21 setup: the engine re-homes that bubble to registered player 0.
    -- For Floating mode, therefore, bypass the generic speech gateway for an
    -- inactive doctor and add the line directly to WolfBond's actor-anchored
    -- overhead queue.  The actual doctor IsoPlayer object is retained as the
    -- anchor; there is deliberately NO inactive native-Say fallback.
    if floatingModeSelected() then
        local active = nil
        if getPlayer then
            active = safe("getPlayer.active.treat", function() return getPlayer() end, nil)
        end

        if active and ch ~= active then
            if PD and type(PD.addFloatingText) == "function" then
                local anchored = safe("PairedDialogue.addFloatingText.treat", function()
                    local ok, why = PD.addFloatingText(ch, tostring(text), role, {
                        forceFloating = true,
                        source = "partnercare.treat",
                    })
                    return { ok = ok, why = why }
                end, nil)

                print("[TDDUP TreatFloat v1.1.15] inactiveDoctor"
                    .. " speaker=" .. actorName(ch)
                    .. " role=" .. tostring(role)
                    .. " active=" .. actorName(active)
                    .. " queued=" .. tostring(anchored and anchored.ok ~= false)
                    .. " reason=" .. tostring(anchored and anchored.why or "addFloatingText_failed"))

                return anchored ~= nil and anchored.ok ~= false
            end

            print("[TDDUP TreatFloat v1.1.15] inactiveDoctorBlocked"
                .. " speaker=" .. actorName(ch)
                .. " role=" .. tostring(role)
                .. " router=" .. tostring(routerWhy)
                .. " reason=no_actor_anchored_renderer")
            return false
        end
    end

    if PD and type(PD.say) == "function" then
        local routed = safe("PairedDialogue.say", function()
            local ok, why = PD.say(ch, tostring(text), role, {
                immediate = true,
                source = "partnercare.command",
                petNamesPrepared = true,
                priority = 95,
            })
            return { ok = ok, why = why }
        end, nil)
        if routed then
            print("[WolfBond PartnerCare " .. C.VERSION .. "] dialogue routed speaker="
                .. actorName(ch)
                .. " role=" .. tostring(role)
                .. " ok=" .. tostring(routed.ok)
                .. " reason=" .. tostring(routed.why))
            return routed.ok ~= false
        end
        print("[WolfBond PartnerCare " .. C.VERSION .. "] dialogue route failed speaker="
            .. actorName(ch) .. " role=" .. tostring(role))
        if floatingSayFallback(ch, text, "router_rejected") then return true end
        return false
    end

    print("[WolfBond PartnerCare " .. C.VERSION .. "] dialogue router unavailable reason=" .. tostring(routerWhy))
    -- Native Say is allowed only when Floating is intentionally selected AND
    -- the speaker is the active local actor.  Inactive spouse speech fails
    -- closed instead of being displayed over the wrong body.
    return floatingSayFallback(ch, text, "router_unavailable")
end

-- Narration-only replacement for fixed PartnerCare lines. The existing medical
-- timed actions and BodyDamage checks remain the sole source of care outcomes.
local function sayCare(ch, category, fallback)
    local lib = WolfBond and WolfBond.CareDialogueContent or nil
    local role = "spouseB"
    local PD = WolfBond and WolfBond.PairedDialogue or nil
    if PD and type(PD.resolveRoleForCharacter) == "function" then
        local resolved = safe("care voice role", function()
            return PD.resolveRoleForCharacter(ch, nil)
        end, nil)
        if resolved == "spouseA" or resolved == "spouseB" then
            role = resolved
        end
    end
    local line = nil
    if lib and type(lib.pick) == "function" then
        line = safe("care line bank " .. tostring(category), function()
            return lib.pick(ch, category, role)
        end, nil)
    end
    return say(ch, line or fallback)
end

local function tick()
    local S = coreState()
    if S then return num(S.tick, 0) end
    return num(C._fallbackTick, 0)
end

local function distance(a, b)
    if not a or not b then return 999 end
    local ax, ay, az = num(a:getX(), 0), num(a:getY(), 0), num(a:getZ(), 0)
    local bx, by, bz = num(b:getX(), 0), num(b:getY(), 0), num(b:getZ(), 0)
    if math.abs(az - bz) > 0.5 then return 999 end
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

local function queueSize(ch)
    if not ch or not ISTimedActionQueue or not ISTimedActionQueue.getTimedActionQueue then return 0 end
    local q = safe("getTimedActionQueue", function()
        return ISTimedActionQueue.getTimedActionQueue(ch)
    end, nil)
    if not q or type(q.queue) ~= "table" then return 0 end
    return #q.queue
end

local function clearQueue(ch)
    if ch and ISTimedActionQueue and ISTimedActionQueue.clear then
        safe("clear timed actions", function() ISTimedActionQueue.clear(ch) end, nil)
    end
end

local function restoreOrderLock(ch)
    if not ch or not ch.getModData or not ch.setBlockMovement then return end
    local md = safe("getModData", function() return ch:getModData() end, nil)
    local K = core()
    local brain = K and K.state and K.state.brain or nil
    local hold = (md and (md.wolfCompanionStayMode == true or md.wolfCompanionGuardPositionActive == true))
        or (brain and (brain.order == "stay" or brain.order == "guard"))
    safe("restore block movement", function() ch:setBlockMovement(hold == true) end, nil)
end

local function setTaskFlag(active)
    local S = coreState()
    if S then
        S.partnerCareTaskActive = active == true
        S.partnerCareDoctor = active == true and C.state.doctor or nil
    end
    local doctor = C.state.doctor
    if doctor and doctor.getModData then
        local md = safe("doctor moddata", function() return doctor:getModData() end, nil)
        if md then md.WolfBondPartnerCareActive = active == true end
    end
end

local function resetState(reason)
    local doctor = C.state.doctor
    setTaskFlag(false)
    restoreOrderLock(doctor)
    C.state.active = false
    C.state.doctor = nil
    C.state.patient = nil
    C.state.stage = "idle"
    C.state.lastReason = tostring(reason or "complete")
    C.state.steps = 0
    C.state.lastSignature = nil
    C.state.repeatCount = 0
    C.state.disabled = {}
end

function C.cancel(reason, quiet)
    if C.state.active ~= true then return false end
    local doctor = C.state.doctor
    clearQueue(doctor)
    if quiet ~= true then sayCare(doctor, "cancel", "I'll stop.") end
    print("[WolfBond PartnerCare " .. C.VERSION .. "] cancelled reason=" .. tostring(reason or "cancelled"))
    resetState(reason or "cancelled")
    return true
end

local function finish(reason, text)
    local doctor = C.state.doctor
    local treated = num(C.state.treated, 0)
    if text then
        sayCare(doctor, text, "I've done what I can.")
    elseif treated > 0 then
        sayCare(doctor, "finished", "I've done what I can.")
    end
    print("[WolfBond PartnerCare " .. C.VERSION .. "] finished reason=" .. tostring(reason)
        .. " treatedSteps=" .. tostring(treated))
    resetState(reason)
end

local function nearbyThreat(ch)
    local P = corePrivate()
    if P and type(P.findNearestZombie) == "function" then
        local ok, zombie, d = pcall(P.findNearestZombie, ch, 5.0)
        if ok and zombie and (d == nil or num(d, 999) <= 5.0) then return true end
    end
    return false
end

local function itemFullType(item)
    return safe("item full type", function() return tostring(item:getFullType()) end, "")
end

local function itemContainer(item)
    return safe("item container", function() return item:getContainer() end, nil)
end

local function collectContainer(container, out, seenContainers, sourceKind)
    if not container or seenContainers[container] then return end
    seenContainers[container] = true
    local items = safe("container items", function() return container:getItems() end, nil)
    if not items or not items.size then return end
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        if item then
            out[#out + 1] = { item = item, container = container, sourceKind = sourceKind }
            local sub = safe("nested inventory", function()
                return item.getInventory and item:getInventory() or nil
            end, nil)
            if sub then collectContainer(sub, out, seenContainers, sourceKind) end
        end
    end
end

local function addSquareSupplies(square, out, seenContainers)
    if not square then return end

    local objects = safe("square objects", function() return square:getObjects() end, nil)
    if objects and objects.size then
        for i = 0, objects:size() - 1 do
            local obj = objects:get(i)
            local container = obj and obj.getContainer and safe("object container", function()
                return obj:getContainer()
            end, nil) or nil
            if container then collectContainer(container, out, seenContainers, "nearby") end
        end
    end

    local worldObjects = safe("world objects", function() return square:getWorldObjects() end, nil)
    if worldObjects and worldObjects.size then
        for i = 0, worldObjects:size() - 1 do
            local wo = worldObjects:get(i)
            local item = wo and wo.getItem and safe("world item", function() return wo:getItem() end, nil) or nil
            if item then
                local container = itemContainer(item)
                out[#out + 1] = { item = item, container = container, sourceKind = "nearby_floor" }
            end
        end
    end
end

local function allSupplies(doctor, patient)
    local out, seen = {}, {}
    if doctor and doctor.getInventory then
        collectContainer(doctor:getInventory(), out, seen, "doctor")
    end
    if patient and patient.getInventory then
        collectContainer(patient:getInventory(), out, seen, "patient")
    end

    -- Match vanilla's practical loot reach: current square plus the surrounding 3x3.
    local cell = getCell and getCell() or nil
    if cell then
        local bases = {}
        if doctor then bases[#bases + 1] = doctor end
        if patient then bases[#bases + 1] = patient end
        local seenSq = {}
        for _, ch in ipairs(bases) do
            local cx, cy, cz = math.floor(ch:getX()), math.floor(ch:getY()), math.floor(ch:getZ())
            for dx = -1, 1 do
                for dy = -1, 1 do
                    local key = tostring(cx + dx) .. ":" .. tostring(cy + dy) .. ":" .. tostring(cz)
                    if not seenSq[key] then
                        seenSq[key] = true
                        local sq = safe("getGridSquare", function()
                            return cell:getGridSquare(cx + dx, cy + dy, cz)
                        end, nil)
                        addSquareSupplies(sq, out, seen)
                    end
                end
            end
        end
    end
    return out
end

local function isDirtyType(item)
    local ft = string.lower(itemFullType(item))
    return ft:find("dirty", 1, true) ~= nil
end

local function isBandage(item)
    if not item or isDirtyType(item) then return false end
    local can = safe("isCanBandage", function()
        return item.isCanBandage and item:isCanBandage() or false
    end, false)
    local power = num(safe("getBandagePower", function()
        return item.getBandagePower and item:getBandagePower() or 0
    end, 0), 0)
    return can == true or power > 0
end

local function isAlcohol(item)
    if not item then return false end
    local power = num(safe("getAlcoholPower", function()
        return item.getAlcoholPower and item:getAlcoholPower() or 0
    end, 0), 0)
    if power > 0 then return true end
    local ft = string.lower(itemFullType(item))
    return ft:find("alcoholwipes", 1, true) ~= nil
        or ft:find("disinfect", 1, true) ~= nil
end

local function isSuture(item)
    local ft = string.lower(itemFullType(item))
    return ft:find("suturen", 1, true) ~= nil
        or ft:find("suturn", 1, true) ~= nil
        or ft:find("suturing", 1, true) ~= nil
end

local function isRag(item)
    return string.lower(itemFullType(item)) == "base.rippedsheets"
end

local function isPlank(item)
    return string.lower(itemFullType(item)) == "base.plank"
end

local function isSheet(item)
    return string.lower(itemFullType(item)) == "base.sheet"
end

local function findSupply(doctor, patient, predicate)
    local supplies = allSupplies(doctor, patient)
    for _, entry in ipairs(supplies) do
        if safe("supply predicate", function() return predicate(entry.item) end, false) == true then
            return entry
        end
    end
    return nil
end

local function bodyParts(patient)
    local out = {}
    local bd = patient and patient.getBodyDamage and safe("getBodyDamage", function()
        return patient:getBodyDamage()
    end, nil) or nil
    if not bd then return out end
    local list = safe("getBodyParts", function() return bd:getBodyParts() end, nil)
    if list and list.size then
        for i = 0, list:size() - 1 do
            local bp = list:get(i)
            if bp then out[#out + 1] = bp end
        end
    end
    return out
end

local function boolMethod(obj, method)
    if not obj or not obj[method] then return false end
    return safe(method, function() return obj[method](obj) end, false) == true
end

local function numberMethod(obj, method)
    if not obj or not obj[method] then return 0 end
    return num(safe(method, function() return obj[method](obj) end, 0), 0)
end

local function partKey(bp)
    local idx = numberMethod(bp, "getIndex")
    local typ = safe("part type", function()
        return bp.getType and tostring(bp:getType()) or tostring(bp)
    end, tostring(bp))
    return tostring(idx) .. ":" .. tostring(typ)
end

local function hasOpenWound(bp)
    if not bp then return false end
    return boolMethod(bp, "bleeding")
        or numberMethod(bp, "getBleedingTime") > 0
        or boolMethod(bp, "isCut")
        or numberMethod(bp, "getCutTime") > 0
        or boolMethod(bp, "scratched")
        or numberMethod(bp, "getScratchTime") > 0
        or numberMethod(bp, "getBiteTime") > 0
        or boolMethod(bp, "isDeepWounded")
        or numberMethod(bp, "getDeepWoundTime") > 0
        or boolMethod(bp, "isBurnt")
        or boolMethod(bp, "haveGlass")
        or boolMethod(bp, "haveBullet")
end

local function hasAnyInjury(bp)
    if not bp then return false end
    if boolMethod(bp, "HasInjury") then return true end
    return hasOpenWound(bp)
        or numberMethod(bp, "getFractureTime") > 0
        or boolMethod(bp, "bandaged")
        or boolMethod(bp, "stitched")
end

-- Small fallback only for the "rip a sheet for emergency bandages" case.
-- Build 42.21's vanilla Rip Sheet recipe yields 10 Rags; this action mirrors only
-- that simple material conversion and deliberately owns no animation variables.
if ISBaseTimedAction then
    TDDUPRipSheetForCareAction = TDDUPRipSheetForCareAction
        or ISBaseTimedAction:derive("TDDUPRipSheetForCareAction")

    function TDDUPRipSheetForCareAction:isValid()
        if not self.character or not self.sheet then return false end
        local inv = self.character:getInventory()
        return itemContainer(self.sheet) == inv and isSheet(self.sheet)
    end

    function TDDUPRipSheetForCareAction:start()
        -- Keep this action animation-neutral.  The spouse is an inactive IsoPlayer
        -- shell and B42 animation ownership is deliberately left to vanilla actions.
    end

    function TDDUPRipSheetForCareAction:complete()
        if self._completed == true then return true end
        local inv = self.character and self.character:getInventory() or nil
        if inv and self.sheet and itemContainer(self.sheet) == inv then
            safe("remove emergency sheet", function() inv:Remove(self.sheet) end, nil)
            for _ = 1, 10 do
                safe("add emergency rag", function() inv:AddItem("Base.RippedSheets") end, nil)
            end
            self._completed = true
            return true
        end
        return false
    end

    function TDDUPRipSheetForCareAction:perform()
        if self._completed ~= true then self:complete() end
        ISBaseTimedAction.perform(self)
    end

    function TDDUPRipSheetForCareAction:new(character, sheet)
        local o = ISBaseTimedAction.new(self, character)
        o.character = character
        o.sheet = sheet
        o.maxTime = 120
        o.stopOnWalk = true
        o.stopOnRun = true
        return o
    end
end

local function queueTransferIfNeeded(doctor, entry)
    if not entry or not entry.item or not doctor then return false, "missing_supply" end
    local dest = doctor:getInventory()
    local src = itemContainer(entry.item) or entry.container
    if src == dest then return false, "already_owned" end
    if not src or not ISInventoryTransferAction then return false, "transfer_unavailable" end

    local action = safe("ISInventoryTransferAction.new", function()
        return ISInventoryTransferAction:new(doctor, entry.item, src, dest)
    end, nil)
    if not action then return false, "transfer_constructor_failed" end
    ISTimedActionQueue.add(action)
    C.state.stage = "acquire"
    C.state.steps = num(C.state.steps, 0) + 1
    C.state.lastTick = tick()
    print("[WolfBond PartnerCare " .. C.VERSION .. "] acquiring "
        .. itemFullType(entry.item) .. " source=" .. tostring(entry.sourceKind))
    return true, "transfer_queued"
end

local function markSignature(signature)
    if C.state.lastSignature == signature then
        C.state.repeatCount = num(C.state.repeatCount, 0) + 1
    else
        C.state.lastSignature = signature
        C.state.repeatCount = 1
    end
    if C.state.repeatCount >= 3 then
        C.state.disabled[signature] = true
        print("[WolfBond PartnerCare " .. C.VERSION .. "] disabling repeated invalid step " .. tostring(signature))
        return false
    end
    return true
end

local function queueMedicalAction(kind, bp, supplyA, supplyB)
    local doctor, patient = C.state.doctor, C.state.patient
    local action = nil

    if kind == "remove_bandage" and ISApplyBandage then
        action = safe("ISApplyBandage.remove", function()
            return ISApplyBandage:new(doctor, patient, nil, bp, false)
        end, nil)
    elseif kind == "remove_glass" and ISRemoveGlass then
        action = safe("ISRemoveGlass.new", function()
            return ISRemoveGlass:new(doctor, patient, bp, false)
        end, nil)
    elseif kind == "remove_bullet" and ISRemoveBullet then
        action = safe("ISRemoveBullet.new", function()
            return ISRemoveBullet:new(doctor, patient, bp)
        end, nil)
    elseif kind == "stitch" and ISStitch and supplyA then
        action = safe("ISStitch.new", function()
            return ISStitch:new(doctor, patient, supplyA.item, bp, true)
        end, nil)
    elseif kind == "splint" and ISSplint and supplyA and supplyB then
        action = safe("ISSplint.new", function()
            return ISSplint:new(doctor, patient, supplyA.item, supplyB.item, bp, true)
        end, nil)
    elseif kind == "clean_burn" and ISCleanBurn and supplyA then
        action = safe("ISCleanBurn.new", function()
            return ISCleanBurn:new(doctor, patient, supplyA.item, bp)
        end, nil)
    elseif kind == "disinfect" and ISDisinfect and supplyA then
        action = safe("ISDisinfect.new", function()
            return ISDisinfect:new(doctor, patient, supplyA.item, bp)
        end, nil)
    elseif kind == "bandage" and ISApplyBandage and supplyA then
        action = safe("ISApplyBandage.new", function()
            return ISApplyBandage:new(doctor, patient, supplyA.item, bp, true)
        end, nil)
    end

    if not action then return false, "action_unavailable" end
    ISTimedActionQueue.add(action)
    C.state.stage = "treat"
    C.state.steps = num(C.state.steps, 0) + 1
    C.state.treated = num(C.state.treated, 0) + 1
    C.state.lastTick = tick()
    print("[WolfBond PartnerCare " .. C.VERSION .. "] queued=" .. tostring(kind)
        .. " part=" .. partKey(bp))
    return true, "queued"
end

local function ensureSupplyOwned(entry)
    if not entry then return false, "missing" end
    local doctor = C.state.doctor
    if itemContainer(entry.item) == doctor:getInventory() then return true, "owned" end
    local queued, why = queueTransferIfNeeded(doctor, entry)
    if queued then return false, "acquiring" end
    return false, why
end

local function attemptSheetFallback()
    if not TDDUPRipSheetForCareAction then return false end
    local doctor, patient = C.state.doctor, C.state.patient
    local sheet = findSupply(doctor, patient, isSheet)
    if not sheet then return false end
    local owned, why = ensureSupplyOwned(sheet)
    if not owned then return why == "acquiring" end
    local action = TDDUPRipSheetForCareAction:new(doctor, sheet.item)
    if not action then return false end
    ISTimedActionQueue.add(action)
    C.state.stage = "rip_sheet"
    C.state.steps = num(C.state.steps, 0) + 1
    C.state.lastTick = tick()
    print("[WolfBond PartnerCare " .. C.VERSION .. "] emergency Rip Sheet queued")
    return true
end

local function chooseAndQueueTreatment()
    local doctor, patient = C.state.doctor, C.state.patient
    if not doctor or not patient then return false, "actor_missing" end

    local parts = bodyParts(patient)
    local anyInjury = false
    for _, bp in ipairs(parts) do
        if hasAnyInjury(bp) then anyInjury = true end
    end
    if not anyInjury then return false, "patient_healthy" end

    -- 1) Dirty dressings have to come off before anything underneath can be treated.
    for _, bp in ipairs(parts) do
        local sig = "remove_bandage:" .. partKey(bp)
        if boolMethod(bp, "bandaged") and boolMethod(bp, "isBandageDirty")
            and C.state.disabled[sig] ~= true then
            if markSignature(sig) then
                local ok = queueMedicalAction("remove_bandage", bp)
                if ok then return true, "remove_bandage" end
            end
        end
    end

    -- 2) Foreign bodies do not require us to invent any custom wound mutation.
    for _, bp in ipairs(parts) do
        if boolMethod(bp, "haveGlass") then
            local sig = "remove_glass:" .. partKey(bp)
            if C.state.disabled[sig] ~= true and markSignature(sig) then
                local ok = queueMedicalAction("remove_glass", bp)
                if ok then return true, "remove_glass" end
            end
        end
    end
    for _, bp in ipairs(parts) do
        if boolMethod(bp, "haveBullet") then
            local sig = "remove_bullet:" .. partKey(bp)
            if C.state.disabled[sig] ~= true and markSignature(sig) then
                local ok = queueMedicalAction("remove_bullet", bp)
                if ok then return true, "remove_bullet" end
            end
        end
    end

    -- Cache supplies for this assessment pass.  Search priority is spouse inventory,
    -- patient inventory, then vanilla-reach nearby containers/floor.
    local suture = findSupply(doctor, patient, isSuture)
    local bandage = findSupply(doctor, patient, isBandage)
    local rag = findSupply(doctor, patient, isRag)
    local plank = findSupply(doctor, patient, isPlank)
    local alcohol = findSupply(doctor, patient, isAlcohol)

    -- 3) Close deep wounds when an actual suture needle is available.
    if suture then
        for _, bp in ipairs(parts) do
            local deep = boolMethod(bp, "isDeepWounded") or numberMethod(bp, "getDeepWoundTime") > 0
            if deep and not boolMethod(bp, "stitched") and not boolMethod(bp, "haveGlass") then
                local sig = "stitch:" .. partKey(bp)
                if C.state.disabled[sig] ~= true then
                    local owned, why = ensureSupplyOwned(suture)
                    if not owned then
                        if why == "acquiring" then return true, "acquire_suture" end
                    elseif markSignature(sig) then
                        local ok = queueMedicalAction("stitch", bp, suture)
                        if ok then return true, "stitch" end
                    end
                end
            end
        end
    end

    -- 4) Splint fractures if both rag and plank are available.
    if rag and plank then
        for _, bp in ipairs(parts) do
            if numberMethod(bp, "getFractureTime") > 0 and not boolMethod(bp, "isSplint") then
                local sig = "splint:" .. partKey(bp)
                if C.state.disabled[sig] ~= true then
                    local ragOwned, ragWhy = ensureSupplyOwned(rag)
                    if not ragOwned then
                        if ragWhy == "acquiring" then return true, "acquire_rag" end
                    else
                        local plankOwned, plankWhy = ensureSupplyOwned(plank)
                        if not plankOwned then
                            if plankWhy == "acquiring" then return true, "acquire_plank" end
                        elseif markSignature(sig) then
                            local ok = queueMedicalAction("splint", bp, rag, plank)
                            if ok then return true, "splint" end
                        end
                    end
                end
            end
        end
    end

    -- 5) Clean burns before closing them.
    if bandage then
        for _, bp in ipairs(parts) do
            if boolMethod(bp, "isBurnt") and boolMethod(bp, "isNeedBurnWash") then
                local sig = "clean_burn:" .. partKey(bp)
                if C.state.disabled[sig] ~= true then
                    local owned, why = ensureSupplyOwned(bandage)
                    if not owned then
                        if why == "acquiring" then return true, "acquire_burn_bandage" end
                    elseif markSignature(sig) then
                        local ok = queueMedicalAction("clean_burn", bp, bandage)
                        if ok then return true, "clean_burn" end
                    end
                end
            end
        end
    end

    -- 6) Disinfect an exposed wound once, when antiseptic is available.
    if alcohol then
        for _, bp in ipairs(parts) do
            if hasOpenWound(bp) and not boolMethod(bp, "bandaged")
                and numberMethod(bp, "getAlcoholLevel") < 0.05 then
                local sig = "disinfect:" .. partKey(bp)
                if C.state.disabled[sig] ~= true then
                    local owned, why = ensureSupplyOwned(alcohol)
                    if not owned then
                        if why == "acquiring" then return true, "acquire_disinfectant" end
                    elseif markSignature(sig) then
                        local ok = queueMedicalAction("disinfect", bp, alcohol)
                        if ok then return true, "disinfect" end
                    end
                end
            end
        end
    end

    -- 7) Bandage any remaining exposed injury.
    if bandage then
        for _, bp in ipairs(parts) do
            if hasOpenWound(bp) and not boolMethod(bp, "bandaged") then
                local sig = "bandage:" .. partKey(bp)
                if C.state.disabled[sig] ~= true then
                    local owned, why = ensureSupplyOwned(bandage)
                    if not owned then
                        if why == "acquiring" then return true, "acquire_bandage" end
                    elseif markSignature(sig) then
                        local ok = queueMedicalAction("bandage", bp, bandage)
                        if ok then return true, "bandage" end
                    end
                end
            end
        end
    end

    -- Last resort requested by the player: rip one intact Sheet into vanilla Rags,
    -- then reassess and use those rags as bandages/splint material.
    if not bandage and attemptSheetFallback() then
        return true, "rip_sheet"
    end

    return false, "no_usable_treatment_or_supplies"
end

local function pathTowardPatient()
    local doctor, patient = C.state.doctor, C.state.patient
    if not doctor or not patient then return false end
    if doctor.setBlockMovement then
        safe("unlock doctor movement", function() doctor:setBlockMovement(false) end, nil)
    end
    local P = corePrivate()
    local ok = false
    if P and type(P.tryPathToLocation) == "function" then
        ok = safe("path to patient", function()
            return P.tryPathToLocation(doctor, patient:getX(), patient:getY(), patient:getZ(), false, false)
        end, false) == true
    elseif doctor.pathToLocationF then
        ok = safe("pathToLocationF", function()
            doctor:pathToLocationF(patient:getX(), patient:getY(), patient:getZ())
            return true
        end, false) == true
    end
    C.state.lastPathTick = tick()
    C.state.stage = "approach"
    return ok
end

function C.issue(doctor, patient)
    if C.state.active == true then return false, "care_already_active" end
    if not doctor or not patient or doctor == patient then return false, "invalid_doctor_or_patient" end
    if rawget(_G, "WolfBond") and WolfBond.DirectControl and WolfBond.DirectControl.active == true then
        return false, "direct_control_active"
    end
    if nearbyThreat(doctor) then
        sayCare(doctor, "threat", "Not while it's dangerous.")
        return false, "threat_nearby"
    end

    -- Explicit care cancels an old one-shot household job rather than letting two
    -- locomotion owners fight over the spouse.
    if rawget(_G, "TDDUPHousehold") and TDDUPHousehold.state
        and TDDUPHousehold.state.active == true and TDDUPHousehold.cancel then
        safe("cancel household for care", function()
            TDDUPHousehold.cancel(doctor, "partner_care", true)
        end, nil)
    end

    C.state.active = true
    C.state.doctor = doctor
    C.state.patient = patient
    C.state.stage = "assess"
    C.state.steps = 0
    C.state.treated = 0
    C.state.lastTick = tick()
    C.state.lastPathTick = -9999
    C.state.lastSignature = nil
    C.state.repeatCount = 0
    C.state.disabled = {}
    C.state.lastReason = nil

    clearQueue(doctor)
    setTaskFlag(true)
    if doctor.setBlockMovement then
        safe("unlock doctor movement", function() doctor:setBlockMovement(false) end, nil)
    end

    sayCare(doctor, "start", "Let me take a look, {partner_soft}.")
    print("[WolfBond PartnerCare " .. C.VERSION .. "] started doctor=" .. actorName(doctor)
        .. " patient=" .. actorName(patient))
    return true, "started"
end

function C.onTick()
    C._fallbackTick = num(C._fallbackTick, 0) + 1
    if C.state.active ~= true then return end
    local doctor, patient = C.state.doctor, C.state.patient
    if not doctor or not patient then
        finish("actor_missing")
        return
    end

    if nearbyThreat(doctor) then
        C.cancel("threat_nearby", true)
        return
    end

    local S = coreState()
    if S and S.directControlActive == true then
        C.cancel("direct_control", true)
        return
    end

    if num(C.state.steps, 0) >= 24 then
        finish("step_guard", "guard")
        return
    end

    if queueSize(doctor) > 0 then return end

    local d = distance(doctor, patient)
    if d > 1.75 then
        if tick() - num(C.state.lastPathTick, -9999) >= 30 then
            pathTowardPatient()
        end
        return
    end

    -- Give a just-finished timed action a few ticks to publish its BodyDamage/item
    -- result before reassessing the same wound.
    if tick() - num(C.state.lastTick, 0) < 4 then return end

    C.state.stage = "assess"
    local queued, why = chooseAndQueueTreatment()
    if queued then return end

    if why == "patient_healthy" then
        if num(C.state.treated, 0) > 0 then
            finish("complete", "complete")
        else
            finish("patient_healthy", "healthy")
        end
    elseif num(C.state.treated, 0) > 0 then
        finish(why, "partial")
    else
        finish(why, "supplies")
    end
end

function C.status()
    return {
        version = C.VERSION,
        active = C.state.active == true,
        stage = C.state.stage,
        doctor = actorName(C.state.doctor),
        patient = actorName(C.state.patient),
        treated = num(C.state.treated, 0),
        reason = C.state.lastReason,
    }
end

WolfBondTreatPlayer = function(doctor, patient)
    return C.issue(doctor, patient)
end

if Events and Events.OnTick then Events.OnTick.Add(C.onTick) end
print("[WolfBond PartnerCare " .. C.VERSION .. "] loaded vanillaBodyDamage=true customHealth=false")
