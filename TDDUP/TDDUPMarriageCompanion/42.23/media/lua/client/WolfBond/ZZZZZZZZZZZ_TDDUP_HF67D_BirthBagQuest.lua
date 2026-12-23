-- WolfForge HF67D
-- Birth Bag preparation quest / tutorial.
-- Family-safe and optional-adult-independent.
-- Read-only inventory scan + dialogue/checklist presentation; it does not consume supplies,
-- path actors, switch spouses, own pregnancy state, or block childbirth.

WolfBond = WolfBond or {}
WolfBond.BirthBagQuest = WolfBond.BirthBagQuest or {}
local Q = WolfBond.BirthBagQuest

Q.VERSION = "0.2-hf67g-immersive-prep-mitigation"
Q.MIN_MONTH = 7
Q.DIAPER_TARGET = 3
Q._lastStatus = Q._lastStatus or nil
Q._contextInstalled = Q._contextInstalled == true
Q._wrappedPrep = Q._wrappedPrep == true

local rawTonumber = tonumber
local function numberValue(value, fallback)
    if value == nil then return fallback end
    if type(value) == "number" then return value end
    local ok, result = pcall(function() return value + 0 end)
    if ok and result ~= nil then return result end
    ok, result = pcall(function() return rawTonumber(tostring(value)) end)
    if ok and result ~= nil then return result end
    return fallback
end

local function log(msg)
    print("[TDDUP HF67D BirthBag] " .. tostring(msg))
end

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback, b, c end
        return a, b, c
    end
    log("safe failed label=" .. tostring(label) .. " err=" .. tostring(a))
    return fallback
end

local function isFemale(actor)
    if not actor then return false end
    if actor.isFemale then
        local ok, v = pcall(function() return actor:isFemale() end)
        if ok and v ~= nil then return v == true end
    end
    if actor.getDescriptor then
        local d = safe("getDescriptor", function() return actor:getDescriptor() end, nil)
        if d and d.isFemale then
            local ok, v = pcall(function() return d:isFemale() end)
            if ok and v ~= nil then return v == true end
        end
    end
    return false
end

local function actorName(actor)
    if not actor then return "nil" end
    local R = WolfBond and WolfBond.FamilyLifecycleRegistry or nil
    if R and R.ActorName then
        local n = safe("R.ActorName", function() return R.ActorName(actor) end, nil)
        if n and tostring(n) ~= "" then return tostring(n) end
    end
    if actor.getDescriptor then
        local d = safe("getDescriptor", function() return actor:getDescriptor() end, nil)
        if d then
            local f = d.getForename and safe("getForename", function() return d:getForename() end, "") or ""
            local l = d.getSurname and safe("getSurname", function() return d:getSurname() end, "") or ""
            local n = (tostring(f or "") .. " " .. tostring(l or "")):gsub("^%s+",""):gsub("%s+$","")
            if n ~= "" then return n end
        end
    end
    return tostring(actor)
end

local function familyRecords()
    local R = WolfBond and WolfBond.FamilyLifecycleRegistry or nil
    if R and R.GetFamilyActors then
        local records = safe("R.GetFamilyActors", function() return R.GetFamilyActors() end, {})
        if type(records) == "table" and #records > 0 then return records end
    end
    local p = getPlayer and safe("getPlayer", function() return getPlayer() end, nil) or nil
    return p and {{actor=p, partner=nil, role="player"}} or {}
end

local function partnerFor(actor)
    local R = WolfBond and WolfBond.FamilyLifecycleRegistry or nil
    if R and R.GetPartnerFor then
        local p = safe("R.GetPartnerFor", function() return R.GetPartnerFor(actor) end, nil)
        if p then return p end
    end
    for _, rec in ipairs(familyRecords()) do
        if rec.actor == actor then return rec.partner end
        if rec.partner == actor then return rec.actor end
    end
    return nil
end

local function featureState(actor)
    if not actor or not actor.getModData then return nil end
    local md = safe("actor:getModData", function() return actor:getModData() end, nil)
    return md and md.WolfBondPregnancyFeatureBridge or nil
end

local function currentCarrier()
    for _, rec in ipairs(familyRecords()) do
        local actor = rec.actor
        local st = featureState(actor)
        if actor and isFemale(actor) and type(st) == "table" and st.pregnant == true then
            return actor, rec.partner or partnerFor(actor), st
        end
    end
    return nil, nil, nil
end

local function itemFullType(item)
    if item and item.getFullType then
        return tostring(safe("item:getFullType", function() return item:getFullType() end, "") or "")
    end
    return ""
end

local function walkInventory(inv, out, seenItems, seenInventories, depth)
    if not inv or depth > 8 then return end
    if seenInventories[inv] then return end
    seenInventories[inv] = true
    local list = inv.getItems and safe("inventory:getItems", function() return inv:getItems() end, nil) or nil
    if not list then return end
    local n = numberValue(safe("items:size", function() return list:size() end, 0), 0) or 0
    for i=0,n-1 do
        local item = safe("items:get", function() return list:get(i) end, nil)
        if item and not seenItems[item] then
            seenItems[item] = true
            out[#out+1] = item
            if item.getInventory then
                local nested = safe("item:getInventory", function() return item:getInventory() end, nil)
                if nested then walkInventory(nested, out, seenItems, seenInventories, depth + 1) end
            end
        end
    end
end

local function familyItems()
    local out, seenItems, seenInventories = {}, {}, {}
    for _, rec in ipairs(familyRecords()) do
        local actor = rec.actor
        if actor and actor.getInventory then
            local inv = safe("actor:getInventory", function() return actor:getInventory() end, nil)
            if inv then walkInventory(inv, out, seenItems, seenInventories, 0) end
        end
    end
    return out
end

local function typeIs(ft, names)
    if ft == "" then return false end
    for _, n in ipairs(names) do
        if ft == n or ft:sub(-(#n + 1)) == "." .. n or ft == "Base." .. n then return true end
    end
    return false
end

local function cleanWaterAmount(item)
    if not item then return 0 end
    if item.getFluidContainer then
        local fc = safe("item:getFluidContainer", function() return item:getFluidContainer() end, nil)
        if fc then
            local tainted = fc.isTainted and safe("fc:isTainted", function() return fc:isTainted() end, false) or false
            local poisonous = fc.isPoisonous and safe("fc:isPoisonous", function() return fc:isPoisonous() end, false) or false
            if tainted == true or poisonous == true then return 0 end

            local clean = false
            if fc.isFilledWithCleanWater then
                clean = safe("fc:isFilledWithCleanWater", function() return fc:isFilledWithCleanWater() end, false) == true
            end
            if not clean and fc.isWaterSource then
                clean = safe("fc:isWaterSource", function() return fc:isWaterSource() end, false) == true
            end
            if not clean and fc.isWaterOnlySource then
                clean = safe("fc:isWaterOnlySource", function() return fc:isWaterOnlySource() end, false) == true
            end
            if clean then
                return numberValue(fc.getAmount and safe("fc:getAmount", function() return fc:getAmount() end, 0) or 0, 0) or 0
            end
        end
    end
    local ft = itemFullType(item)
    if typeIs(ft, {"BucketWaterDebug","WaterBottle","WaterBottleFull","WaterBottlePlasticFull"}) then return 1 end
    return 0
end

local function classify(items)
    local st = {
        birthKit=false, cleanSheet=false, cleanTextiles=false, cleanWater=false,
        receivingBlanket=false, postpartumPack=false,
        supportPillow=false, electrolyte=false, snackPack=false,
        diapers=0, feedingBackup=false,
        totalItems=#items,
    }
    for _, item in ipairs(items) do
        local ft = itemFullType(item)
        if typeIs(ft, {"WolfBondBirthKit","FirstAidKit"}) then st.birthKit=true end
        if typeIs(ft, {"Sheet"}) then st.cleanSheet=true end
        if typeIs(ft, {"WolfBondCleanTowels","BathTowel","DishCloth","RippedSheets","AlcoholRippedSheets"}) then st.cleanTextiles=true end
        if cleanWaterAmount(item) > 0 then st.cleanWater=true end
        if typeIs(ft, {"WolfBondReceivingBlanket"}) then st.receivingBlanket=true end
        if typeIs(ft, {"WolfBondPostpartumRecoveryPack"}) then st.postpartumPack=true end
        if typeIs(ft, {"WolfBondPregnancySupportPillow","Pillow"}) then st.supportPillow=true end
        if typeIs(ft, {"WolfBondElectrolyteDrink","OralRehydrationDrink"}) then st.electrolyte=true end
        if typeIs(ft, {"WolfBondPregnancySnackPack","Crackers","GrahamCrackers","GranolaBar"}) then st.snackPack=true end
        if typeIs(ft, {"Diaper"}) then st.diapers=st.diapers+1 end
        if typeIs(ft, {"Biberon","Baby_formula","BabyFormula"}) then st.feedingBackup=true end
    end

    st.deliveryReady = st.birthKit
        and st.cleanSheet
        and st.cleanTextiles
        and st.cleanWater
        and st.receivingBlanket
        and st.postpartumPack

    st.newbornReady = st.diapers >= Q.DIAPER_TARGET

    -- Maternal preparation is tracked separately from newborn supplies so diapers
    -- and formula do not magically reduce childbirth trauma.
    local maternalItems = {
        st.supportPillow, st.electrolyte, st.snackPack,
        st.birthKit, st.cleanSheet, st.cleanTextiles, st.cleanWater,
        st.receivingBlanket, st.postpartumPack,
    }
    local maternalReady = 0
    for _, ok in ipairs(maternalItems) do if ok == true then maternalReady = maternalReady + 1 end end
    st.maternalReadyCount = maternalReady
    st.maternalChecklistTotal = #maternalItems
    st.maternalPreparedness = maternalReady / #maternalItems

    local readyCount = 0
    local readiness = {
        st.birthKit, st.cleanSheet, st.cleanTextiles, st.cleanWater,
        st.receivingBlanket, st.postpartumPack,
        st.supportPillow, st.electrolyte, st.snackPack,
        st.newbornReady, st.feedingBackup,
    }
    for _, ok in ipairs(readiness) do if ok == true then readyCount = readyCount + 1 end end
    st.readyCount = readyCount
    st.totalChecklist = #readiness
    st.preparedness = readyCount / #readiness
    st.fullyReady = readyCount == #readiness
    return st
end

local function questData(carrier)
    if not carrier or not carrier.getModData then return nil end
    local md = safe("carrier:getModData", function() return carrier:getModData() end, nil)
    if not md then return nil end
    md.WolfBondBirthBagQuest = md.WolfBondBirthBagQuest or {}
    local q = md.WolfBondBirthBagQuest
    q.version = Q.VERSION
    return q
end

local function setFeaturePrepState(carrier, status)
    local s = featureState(carrier)
    if type(s) ~= "table" or not status then return end
    s.birthPrepReady = status.deliveryReady == true
    s.birthPrepHasKit = status.birthKit == true
    s.birthPrepHasTowels = status.cleanTextiles == true
    s.birthPrepHasBlanket = status.receivingBlanket == true
    s.birthPrepHasPostpartumPack = status.postpartumPack == true
    s.birthPrepHasSheet = status.cleanSheet == true
    s.birthPrepHasCleanWater = status.cleanWater == true
    s.birthPrepHasDiapers = (status.diapers or 0) >= Q.DIAPER_TARGET
    s.birthPrepHasFeedingBackup = status.feedingBackup == true
    s.birthPrepHasSupportPillow = status.supportPillow == true
    s.birthPrepHasElectrolyte = status.electrolyte == true
    s.birthPrepHasSnackPack = status.snackPack == true
    s.birthBagPreparedness = status.preparedness or 0
    s.birthBagMaternalPreparedness = status.maternalPreparedness or 0
    s.birthBagReadyCount = status.readyCount or 0
    s.birthBagChecklistTotal = status.totalChecklist or 11
    s.birthBagDeliveryReady = status.deliveryReady == true
    s.birthBagNewbornReady = status.newbornReady == true
    s.birthBagFullyReady = status.fullyReady == true
end

local function notifyActive(text)
    local p = getPlayer and safe("getPlayer", function() return getPlayer() end, nil) or nil
    if p and HaloTextHelper and HaloTextHelper.addText then
        safe("HaloTextHelper.addText", function()
            HaloTextHelper.addText(p, tostring(text))
            return true
        end, false)
    end
end

local function emitPair(carrier, partner, carrierLine, partnerLine, key)
    local WBF = rawget(_G, "WolfBondPregnancyFeatureBridge")
    if WBF and type(WBF.emitPairedDialogue) == "function" then
        local ok = safe("WBF.emitPairedDialogue", function()
            return WBF.emitPairedDialogue(carrier, partner, {
                category="pregnancy_birth_prep",
                key=tostring(key or "birth_bag"),
                reason="hf67d_birth_bag_quest",
                playerLine=carrierLine,
                spouseLine=partnerLine,
            })
        end, false)
        if ok ~= false then return true end
    end

    local function say(actor, text)
        if not actor or not text then return end
        if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
            local ok, result = pcall(function()
                return WolfBond.PairedDialogue.say(actor, tostring(text), nil, { source = "family.birth_bag" })
            end)
            if ok and result ~= false then return end
            return
        end
        if actor.Say then pcall(function() actor:Say(tostring(text)) end) end
    end
    say(carrier, carrierLine)
    say(partner, partnerLine)
    return true
end

function Q.GetStatus(carrier, silent)
    carrier = carrier or select(1, currentCarrier())
    if not carrier then return nil, "no_active_female_pregnancy" end
    local st = featureState(carrier)
    local month = numberValue(st and st.month, 0) or 0
    local status = classify(familyItems())
    status.version = Q.VERSION
    status.carrier = carrier
    status.partner = partnerFor(carrier)
    status.carrierName = actorName(carrier)
    status.month = month

    local qd = questData(carrier)
    if qd then
        qd.lastScanMonth = month
        qd.deliveryReady = status.deliveryReady
        qd.newbornReady = status.newbornReady
        qd.fullyReady = status.fullyReady
        qd.birthKit = status.birthKit
        qd.cleanSheet = status.cleanSheet
        qd.cleanTextiles = status.cleanTextiles
        qd.cleanWater = status.cleanWater
        qd.receivingBlanket = status.receivingBlanket
        qd.postpartumPack = status.postpartumPack
        qd.supportPillow = status.supportPillow
        qd.electrolyte = status.electrolyte
        qd.snackPack = status.snackPack
        qd.diapers = status.diapers
        qd.feedingBackup = status.feedingBackup
        qd.readyCount = status.readyCount
        qd.totalChecklist = status.totalChecklist
        qd.preparedness = status.preparedness
        qd.maternalReadyCount = status.maternalReadyCount
        qd.maternalChecklistTotal = status.maternalChecklistTotal
        qd.maternalPreparedness = status.maternalPreparedness
    end
    setFeaturePrepState(carrier, status)
    Q._lastStatus = status

    if not silent then
        log("status carrier=" .. status.carrierName
            .. " month=" .. tostring(month)
            .. " deliveryReady=" .. tostring(status.deliveryReady)
            .. " newbornReady=" .. tostring(status.newbornReady)
            .. " fullyReady=" .. tostring(status.fullyReady)
            .. " kit=" .. tostring(status.birthKit)
            .. " sheet=" .. tostring(status.cleanSheet)
            .. " textiles=" .. tostring(status.cleanTextiles)
            .. " cleanWater=" .. tostring(status.cleanWater)
            .. " blanket=" .. tostring(status.receivingBlanket)
            .. " postpartum=" .. tostring(status.postpartumPack)
            .. " diapers=" .. tostring(status.diapers)
            .. " feedingBackup=" .. tostring(status.feedingBackup))
    end
    return status
end

local function markTransitions(carrier, status)
    local qd = questData(carrier)
    if not qd or not status then return end
    local month = status.month or 0
    if month < Q.MIN_MONTH then return end

    local partner = status.partner
    if qd.started ~= true then
        qd.started = true
        qd.startedMonth = month
        emitPair(carrier, partner,
            "Can we make one place for everything we'll need? I don't want us searching once it starts.",
            "Yeah. We'll build the birth bag now, not when we're scared and tired.",
            "hf67d_birth_bag_started")
        notifyActive("Birth Bag started. Right-click to check what is packed.")
        log("quest started carrier=" .. actorName(carrier) .. " month=" .. tostring(month))
    end

    if status.deliveryReady and qd.deliveryReadyAnnounced ~= true then
        qd.deliveryReadyAnnounced = true
        emitPair(carrier, partner,
            "Okay. The delivery things are together. That's one less thing in my head.",
            "Sheets, water, towels, the kit, the blanket. I know where all of it is.",
            "hf67d_birth_bag_delivery_ready")
        notifyActive("The delivery supplies are packed.")
        log("delivery checklist complete carrier=" .. actorName(carrier))
    end

    if status.fullyReady and qd.fullyReadyAnnounced ~= true then
        qd.fullyReadyAnnounced = true
        qd.completed = true
        emitPair(carrier, partner,
            "And we've got enough for the first days too.",
            "Good. Birth bag and baby things are ready. We can stop chasing lists.",
            "hf67d_birth_bag_fully_ready")
        notifyActive("The birth bag is packed and ready.")
        log("quest fully complete carrier=" .. actorName(carrier))
    end
end

function Q.Update(reason)
    local carrier = select(1, currentCarrier())
    if not carrier then return false, "no_active_female_pregnancy" end
    local st = featureState(carrier)
    local month = numberValue(st and st.month, 0) or 0
    if month < Q.MIN_MONTH then return false, "pregnancy_before_birth_bag_month" end
    local status = Q.GetStatus(carrier, true)
    if not status then return false, "status_unavailable" end
    markTransitions(carrier, status)
    return true, status
end

local function box(v)
    return v and "[x]" or "[ ]"
end

function Q.FormatChecklist(status)
    status = status or Q.GetStatus(nil, true)
    if not status then
        return "BIRTH BAG\n\nNothing to pack yet."
    end

    local packed = tostring(status.readyCount or 0) .. "/" .. tostring(status.totalChecklist or 11)
    local closing
    if status.fullyReady then
        closing = "Everything is together. We can breathe a little easier."
    elseif (status.preparedness or 0) >= 0.65 then
        closing = "Most of it is packed. Just a few things left."
    else
        closing = "There are still things we should gather before the day comes."
    end

    local lines = {
        "BIRTH BAG — " .. tostring(status.carrierName or "Family"),
        "",
        "For the last stretch",
        box(status.supportPillow) .. " Support pillow",
        box(status.electrolyte) .. " Electrolyte drink",
        box(status.snackPack) .. " Easy food or snack",
        "",
        "For delivery",
        box(status.birthKit) .. " Birth / first-aid kit",
        box(status.cleanSheet) .. " Clean sheet",
        box(status.cleanTextiles) .. " Clean towels or rags",
        box(status.cleanWater) .. " Clean water",
        box(status.receivingBlanket) .. " Receiving blanket",
        box(status.postpartumPack) .. " Postpartum recovery supplies",
        "",
        "For the first days",
        box((status.diapers or 0) >= Q.DIAPER_TARGET)
            .. " Diapers (" .. tostring(status.diapers or 0) .. "/" .. tostring(Q.DIAPER_TARGET) .. ")",
        box(status.feedingBackup) .. " Bottle or formula backup",
        "",
        "Packed: " .. packed,
        closing,
    }
    return table.concat(lines, "\n")
end

function Q.OpenChecklist(carrier)
    carrier = carrier or select(1, currentCarrier())
    local status = carrier and Q.GetStatus(carrier, false) or nil
    local text = Q.FormatChecklist(status)

    pcall(require, "ISUI/ISModalDialog")
    if not ISModalDialog then
        log(text:gsub("\n", " | "))
        return false, "ISModalDialog_unavailable"
    end

    local sw, sh = 1280, 720
    if getCore then
        local core = safe("getCore", function() return getCore() end, nil)
        if core then
            sw = numberValue(core.getScreenWidth and safe("screen width", function() return core:getScreenWidth() end, sw) or sw, sw) or sw
            sh = numberValue(core.getScreenHeight and safe("screen height", function() return core:getScreenHeight() end, sh) or sh, sh) or sh
        end
    end
    local w, h = math.min(720, sw - 80), math.min(620, sh - 80)
    local dlg = ISModalDialog:new(math.floor((sw-w)/2), math.floor((sh-h)/2), w, h, text, false, nil, nil, 0)
    dlg:initialise()
    dlg:addToUIManager()
    dlg.moveWithMouse = true
    return true, status
end

local function contextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    local carrier, _, st = currentCarrier()
    if not carrier then return end
    local month = numberValue(st and st.month, 0) or 0
    if month < Q.MIN_MONTH then return end
    local qd = questData(carrier)
    if not qd or qd.started ~= true then return end
    context:addOption("Birth Bag Checklist", worldObjects, function()
        Q.Update("context_open")
        Q.OpenChecklist(carrier)
    end)
end

local function wrapPregnancyPrep()
    if Q._wrappedPrep then return true end
    local WBF = rawget(_G, "WolfBondPregnancyFeatureBridge")
    if not WBF or type(WBF.runBirthPrepCheck) ~= "function" then return false end
    local old = WBF.runBirthPrepCheck
    WBF._hf67dOriginalRunBirthPrepCheck = old
    WBF.runBirthPrepCheck = function(player, reason)
        local a,b,c = old(player, reason)
        local carrier = player or select(1, currentCarrier())
        if carrier then
            local status = Q.GetStatus(carrier, true)
            if status then
                setFeaturePrepState(carrier, status)
                markTransitions(carrier, status)
            end
        end
        return a,b,c
    end
    Q._wrappedPrep = true
    log("wrapped PregnancyFeatureBridge.runBirthPrepCheck with family-wide quest state")
    return true
end

local function install()
    wrapPregnancyPrep()
    if not Q._contextInstalled and Events and Events.OnFillWorldObjectContextMenu then
        Events.OnFillWorldObjectContextMenu.Add(contextMenu)
        Q._contextInstalled = true
        log("birth bag checklist context surface installed")
    end
end

_G.WolfBond_BirthBag_Status = function()
    Q.Update("console_status")
    return Q.GetStatus(nil, false)
end
_G.WolfBond_BirthBag_Open = function()
    Q.Update("console_open")
    return Q.OpenChecklist()
end

install()
if Events and Events.OnGameStart then Events.OnGameStart.Add(function()
    install()
    Q.Update("OnGameStart")
end) end
if Events and Events.EveryTenMinutes then Events.EveryTenMinutes.Add(function()
    install()
    Q.Update("EveryTenMinutes")
end) end
if Events and Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function()
    install()
end) end

print("[TDDUP HF67D BirthBag] loaded " .. Q.VERSION
    .. " minMonth=" .. tostring(Q.MIN_MONTH)
    .. " familyInventory=true nestedContainers=true mitigation=true birthGate=false")
