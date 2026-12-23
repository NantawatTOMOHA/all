require "WolfBond/WolfBond_DialogueExtension"
-- Spouse evacuation lockbox, weekly memory comfort, and memento dialogue.
-- HF55 provenance rule: historical lockboxes may be created only for a pair that
-- began the playable save already married. Gameplay/radio/manual marriages do not
-- synthesize pre-apocalypse memories that never occurred in the save history.

pcall(require, "TDDUPMoodArc/TDDUP_RelationshipEvents")

WolfBond = WolfBond or {}
WolfBond.EvacuationLockbox = WolfBond.EvacuationLockbox or {}
local LB = WolfBond.EvacuationLockbox
LB.loaded = true
LB.version = "hf55-r13x6a-packed-lockbox-fixed"
LB.tick = LB.tick or 0

WolfBond.Config = WolfBond.Config or {}
if WolfBond.Config.evacuationLockboxEnabled == nil then WolfBond.Config.evacuationLockboxEnabled = true end
if WolfBond.Config.evacuationLockboxSafeZombieRadius == nil then WolfBond.Config.evacuationLockboxSafeZombieRadius = 18 end
if WolfBond.Config.evacuationLockboxRetryTicks == nil then WolfBond.Config.evacuationLockboxRetryTicks = 300 end
if WolfBond.Config.evacuationLockboxMoodCooldownHours == nil then WolfBond.Config.evacuationLockboxMoodCooldownHours = 168 end
if WolfBond.Config.evacuationLockboxDebug == nil then WolfBond.Config.evacuationLockboxDebug = false end

pcall(function() require "WolfBond/WolfBond_State" end)
pcall(function() require "WolfBond/WolfBond_BondIdentity" end)
pcall(function() require "WolfBond/WolfBond_PairedDialogue" end)
pcall(function() require "ISUI/ISInventoryPaneContextMenu" end)
pcall(function() require "ISUI/ISToolTip" end)

local STORE_KEY = "WolfBond_EvacuationLockbox"

local MEMENTOS = {
    -- v28dp: custom WolfBond mementos that reuse confirmed B42 vanilla assets.
    -- The "asset" field records the audited vanilla item used as the visual/source reference.
    { key = "vhs_wedding_video", type = "WolfBond.VHSWeddingVideo", name = "VHS Wedding Video", weight = 0.20, asset = "Base.VHS_Home", icon = "Cassette3" },
    { key = "wedding_garter", type = "WolfBond.WeddingGarter", name = "Wedding Garter", weight = 0.10, asset = "Base.Garter", icon = "Garter" },
    { key = "marriage_license", type = "WolfBond.MarriageLicense", name = "Marriage License", weight = 0.05, asset = "Base.OfficialDocument", icon = "LiquorLicense" },
    { key = "photo_album", type = "WolfBond.PhotoAlbum", name = "Photo Album", weight = 0.50, asset = "Base.PhotoAlbum", icon = "PhotoAlbum" },
    { key = "birth_certificates", type = "WolfBond.BirthCertificates", name = "Birth Certificates", weight = 0.05, asset = "Base.StockCertificate", icon = "StockCertificate1" },
    { key = "passports", type = "WolfBond.Passports", name = "Passports", weight = 0.10, asset = "Base.Passport", icon = "Passport" },
    { key = "property_deeds", type = "WolfBond.PropertyDeeds", name = "Property Deeds", weight = 0.08, asset = "Base.StockCertificate", icon = "StockCertificate1" },
    { key = "vehicle_titles", type = "WolfBond.VehicleTitles", name = "Vehicle Titles", weight = 0.08, asset = "Base.OfficialDocument", icon = "LiquorLicense" },
    { key = "social_security_cards", type = "WolfBond.SocialSecurityCards", name = "Social Security Cards", weight = 0.03, asset = "Base.IDcard", icon = "IDcard" },
    { key = "engagement_ring", type = "WolfBond.EngagementRing", name = "Engagement Ring", weight = 0.02, asset = "Base.Ring_Left_RingFinger_GoldDiamond", icon = "Ring_GoldDiamond" },
    { key = "love_letters", type = "WolfBond.LoveLetters", name = "Love Letters", weight = 0.08, asset = "Base.Card_Valentine", icon = "Card_Valentine" },
}

local LOCKBOX_TYPES = {
    -- Primary path: vanilla B42 cashbox, renamed and marked in modData.
    "Base.Cashbox",
    -- Fallback/legacy holder only. It is intentionally a simple base:normal item.
    "WolfBond.EvacuationLockbox",
}

local function log(msg)
    if WolfBond.Config.evacuationLockboxDebug == true then
        print("WolfBond_EvacuationLockbox: " .. tostring(msg))
    end
end

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if not ok then
        print("WolfBond_EvacuationLockbox ERROR [" .. tostring(label) .. "]: " .. tostring(a))
        return fallback
    end
    if a == nil then return fallback end
    return a, b, c
end

local function n(value, fallback)
    value = tonumber(value)
    if value == nil then return fallback end
    return value
end

local function mementoWeightTotal()
    local total = 0
    for _, spec in ipairs(MEMENTOS) do
        total = total + n(spec.weight, 0.1)
    end
    return total
end

local function inventoryFreeCapacity(inv, owner)
    if not inv then return nil end
    if inv.getFreeCapacity then
        local ok, free = pcall(function() return inv:getFreeCapacity(owner) end)
        if ok and free ~= nil then return tonumber(free) end
    end
    if inv.getCapacity and inv.getCapacityWeight then
        local ok, free = pcall(function()
            return tonumber(inv:getCapacity()) - tonumber(inv:getCapacityWeight())
        end)
        if ok and free ~= nil then return free end
    end
    return nil
end

local function inventoryCanHoldMementos(inv, owner)
    if not inv then return false, "no_container_inventory" end
    local need = mementoWeightTotal()
    if inv.hasRoomFor then
        local ok, result = pcall(function() return inv:hasRoomFor(owner, need) end)
        if ok and result == false then return false, "hasRoomFor_false" end
    end
    local free = inventoryFreeCapacity(inv, owner)
    if free ~= nil and free + 0.001 < need then
        return false, "capacity_" .. tostring(free) .. "_lt_" .. tostring(need)
    end
    return true, "ok"
end

local function clamp(value, low, high)
    value = n(value, 0)
    if value < low then return low end
    if value > high then return high end
    return value
end

local function nowHours()
    if WolfBond and WolfBond.nowHours then
        local ok, h = pcall(WolfBond.nowHours)
        if ok and tonumber(h) then return tonumber(h) end
    end
    if getGameTime and getGameTime() and getGameTime().getWorldAgeHours then
        return safe("worldAgeHours", function() return getGameTime():getWorldAgeHours() end, 0) or 0
    end
    return 0
end

local function getStore()
    local data = nil
    if ModData and ModData.getOrCreate then
        local ok, result = pcall(function() return ModData.getOrCreate(STORE_KEY) end)
        if ok and type(result) == "table" then data = result end
    end
    if not data then
        WolfBond.__EvacuationLockboxStoreFallback = WolfBond.__EvacuationLockboxStoreFallback or {}
        data = WolfBond.__EvacuationLockboxStoreFallback
    end
    data.version = LB.version
    data.pairs = data.pairs or {}
    data.pending = data.pending or {}
    data.lookCooldowns = data.lookCooldowns or {}
    return data
end

local function transmitStore()
    if ModData and ModData.transmit then pcall(function() ModData.transmit(STORE_KEY) end) end
end

local function sandboxEnabled()
    if WolfBond.Config.evacuationLockboxEnabled ~= true then return false end
    if TDDUPFamilyControls and TDDUPFamilyControls.IsEnabled then
        local ok, v = pcall(function() return TDDUPFamilyControls.IsEnabled("FamilyImmersionEnabled") end)
        if ok and v ~= nil then return v == true end
    end
    local sv = SandboxVars and (SandboxVars.TDDUP or SandboxVars.MarriageCompanion or SandboxVars.TDDUPMarriageCompanion or SandboxVars.WolfBond) or nil
    if sv and sv.FamilyImmersionEnabled ~= nil then return sv.FamilyImmersionEnabled ~= false end
    return true
end

local function getPlayer0()
    local p = nil
    pcall(function()
        if getSpecificPlayer then p = getSpecificPlayer(0) end
        if not p and getPlayer then p = getPlayer() end
    end)
    return p
end

local function characterName(character, fallback)
    if WolfBond and WolfBond.getDisplayName then
        local ok, v = pcall(function() return WolfBond.getDisplayName(character) end)
        if ok and v and tostring(v) ~= "" then return tostring(v) end
    end
    if character and character.getDescriptor then
        local ok, desc = pcall(function() return character:getDescriptor() end)
        if ok and desc then
            local first = desc.getForename and tostring(desc:getForename() or "") or ""
            local last = desc.getSurname and tostring(desc:getSurname() or "") or ""
            local full = (first .. " " .. last):gsub("^%s+", ""):gsub("%s+$", "")
            if full ~= "" then return full end
        end
    end
    return fallback or "spouse"
end

local function characterKey(character)
    if character and WolfBond and WolfBond.getCharacterKey then
        local ok, key = pcall(function() return WolfBond.getCharacterKey(character) end)
        if ok and key then return tostring(key) end
    end
    local md = character and character.getModData and character:getModData() or nil
    if md and md.wolfCompanionId then return tostring(md.wolfCompanionId) end
    return tostring(character or "unknown")
end

local function getActivePair()
    if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord then
        local ok, pair, pairId = pcall(function() return WolfBond.BondIdentity.getActivePairRecord() end)
        if ok then return pair, pairId end
    end
    return nil, nil
end

local function pairOrigin(pairRecord, fallback)
    local value = pairRecord and (pairRecord.establishedBy or pairRecord.source or pairRecord.createdBy) or nil
    value = tostring(value or fallback or "")
    if value == "" then value = "legacy_existing_pair" end
    return value
end

local function relationshipStageForMementos(pairRecord, source)
    local stage = pairRecord and (pairRecord.relationshipStage or pairRecord.stage) or nil
    if stage and tostring(stage) ~= "" then return tostring(stage):lower() end

    local origin = string.lower(pairOrigin(pairRecord, source))
    local gate = TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.StartRadioGate or nil
    if gate then
        if string.find(origin, "radio", 1, true) and type(gate.GetRadioStage) == "function" then
            local ok, value = pcall(gate.GetRadioStage)
            if ok and value then return tostring(value):lower() end
        elseif (string.find(origin, "new_save", 1, true) or string.find(origin, "onboarding", 1, true))
            and type(gate.GetStartStage) == "function" then
            local ok, value = pcall(gate.GetStartStage)
            if ok and value then return tostring(value):lower() end
        end
    end

    -- Legacy pair records were inherently marital. Preserve that assumption only
    -- when no tier-aware stage data exists.
    return tostring(pairRecord and pairRecord.relationship or "spouse"):lower()
end

local function spouseStageMementosAllowed(pairRecord, source)
    local stage = relationshipStageForMementos(pairRecord, source)
    return stage == "spouse", stage
end

local function isNewGameSpouseHistoryOrigin(pairRecord, source)
    -- HF55: the evacuation lockbox represents memories that existed before the
    -- playable timeline. Current spouse status is not enough. Only a pair that
    -- actually began the save as married may generate these historical items.
    local origin = string.lower(tostring(pairRecord and pairRecord.marriageOrigin or ""))
    if origin == "pre_game_start" then return true end
    return false
end


local function findCharacterByKey(key)
    if not key then return nil end
    if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.findCharacterByKey then
        local ok, ch = pcall(function() return WolfBond.BondIdentity.findCharacterByKey(key) end)
        if ok and ch then return ch end
    end
    if WolfCompanion and WolfCompanion.members then
        for i = 1, #WolfCompanion.members do
            local m = WolfCompanion.members[i]
            if m and characterKey(m) == tostring(key) then return m end
        end
    end
    local p = getPlayer0()
    if p and characterKey(p) == tostring(key) then return p end
    return nil
end

local function findSpouseForPair(pairRecord)
    if not pairRecord then return nil end
    local player = getPlayer0()
    local pKey = characterKey(player)
    if tostring(pairRecord.spouseAKey or "") == pKey then
        return findCharacterByKey(pairRecord.spouseBKey)
    end
    if tostring(pairRecord.spouseBKey or "") == pKey then
        return findCharacterByKey(pairRecord.spouseAKey)
    end
    return findCharacterByKey(pairRecord.spouseBKey) or findCharacterByKey(pairRecord.spouseAKey)
end

local function isDeadOrGone(character)
    if not character then return true end
    if character.isDead then
        local ok, v = pcall(function() return character:isDead() end)
        if ok and v == true then return true end
    end
    if character.isAlive then
        local ok, v = pcall(function() return character:isAlive() end)
        if ok and v == false then return true end
    end
    return false
end

local function distance(a, b)
    if not a or not b or not a.getX or not b.getX then return 999999 end
    local ax, ay, az, bx, by, bz = 0, 0, 0, 0, 0, 0
    pcall(function() ax = a:getX(); ay = a:getY(); az = a:getZ() end)
    pcall(function() bx = b:getX(); by = b:getY(); bz = b:getZ() end)
    local dx, dy, dz = n(ax, 0) - n(bx, 0), n(ay, 0) - n(by, 0), n(az, 0) - n(bz, 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function countThreatsNear(character, radius)
    if not character or not getCell then return 0 end
    local cell = getCell()
    if not cell or not cell.getZombieList then return 0 end
    local zlist = nil
    local ok = pcall(function() zlist = cell:getZombieList() end)
    if not ok or not zlist then return 0 end
    local size = 0
    pcall(function() size = zlist:size() end)
    local count = 0
    for i = 0, size - 1 do
        local z = nil
        pcall(function() z = zlist:get(i) end)
        if z and not isDeadOrGone(z) and distance(character, z) <= radius and not WolfBond.DialogueExtension.protectedActor(z) then count = count + 1 end
    end
    return count
end

local function safeForLockbox(player, spouse)
    player = player or getPlayer0()
    if not player then return false, "no_player" end
    local radius = n(WolfBond.Config.evacuationLockboxSafeZombieRadius, 18)
    if countThreatsNear(player, radius) > 0 then return false, "player_danger" end
    if spouse and countThreatsNear(spouse, radius) > 0 then return false, "spouse_danger" end
    return true, "safe"
end

local function itemFullType(item)
    if not item then return "" end
    if item.getFullType then
        local ok, ft = pcall(function() return item:getFullType() end)
        if ok and ft then return tostring(ft) end
    end
    if item.getType then
        local ok, ft = pcall(function() return item:getType() end)
        if ok and ft then return tostring(ft) end
    end
    return tostring(item)
end

local VALID_ITEM_CACHE = VALID_ITEM_CACHE or {}
local MISSING_ITEM_LOGGED = MISSING_ITEM_LOGGED or {}
local ADD_ITEM_FAIL_LOGGED = ADD_ITEM_FAIL_LOGGED or {}

local function scriptItemExists(fullType)
    fullType = tostring(fullType or "")
    if fullType == "" then return false end
    if VALID_ITEM_CACHE[fullType] ~= nil then return VALID_ITEM_CACHE[fullType] end
    if type(getScriptManager) == "function" then
        local ok, sm = pcall(function() return getScriptManager() end)
        if ok and sm and sm.FindItem then
            local ok2, scriptItem = pcall(function() return sm:FindItem(fullType) end)
            VALID_ITEM_CACHE[fullType] = (ok2 and scriptItem ~= nil)
            return VALID_ITEM_CACHE[fullType]
        end
    end
    VALID_ITEM_CACHE[fullType] = false
    return false
end

local function tryAdd(inv, fullType)
    if not inv or not inv.AddItem then return nil end
    fullType = tostring(fullType or "")
    if scriptItemExists(fullType) ~= true then
        if MISSING_ITEM_LOGGED[fullType] ~= true then
            print("WolfBond_EvacuationLockbox: missing script item " .. fullType .. "; skipping add")
            MISSING_ITEM_LOGGED[fullType] = true
        end
        return nil
    end
    local ok, item = pcall(function() return inv:AddItem(fullType) end)
    if ok and item then return item end
    if ADD_ITEM_FAIL_LOGGED[fullType] ~= true then
        if ok then
            print("WolfBond_EvacuationLockbox: AddItem returned nil for " .. fullType)
        else
            print("WolfBond_EvacuationLockbox: AddItem failed for " .. fullType .. " err=" .. tostring(item))
        end
        ADD_ITEM_FAIL_LOGGED[fullType] = true
    end
    return nil
end

local function tryAddAny(inv, fullTypes)
    for _, fullType in ipairs(fullTypes or {}) do
        local item = tryAdd(inv, fullType)
        if item then return item, fullType end
    end
    return nil, nil
end

local function inventoryItems(inv, out, depth, seenInv)
    out = out or {}
    if not inv or depth > 4 then return out end
    seenInv = seenInv or {}
    if seenInv[inv] then return out end
    seenInv[inv] = true
    local items = nil
    if inv.getItems then pcall(function() items = inv:getItems() end) end
    if not items then return out end
    local size = 0
    pcall(function() size = items:size() end)
    for i = 0, size - 1 do
        local item = nil
        pcall(function() item = items:get(i) end)
        if item then
            out[#out + 1] = item
            if item.getInventory then
                local sub = nil
                pcall(function() sub = item:getInventory() end)
                if sub then inventoryItems(sub, out, depth + 1, seenInv) end
            end
        end
    end
    return out
end

local function hasPairLockbox(character, pairId)
    local inv = character and character.getInventory and character:getInventory() or nil
    if not inv then return false end
    local items = inventoryItems(inv, {}, 0, {})
    for _, item in ipairs(items) do
        local md = item.getModData and item:getModData() or nil
        if md and md.WolfBondEvacuationLockbox == true and tostring(md.pairId or "") == tostring(pairId or "") then return true end
    end
    return false
end

local function markItem(item, pairRecord, spec, source)
    if not item then return end
    local pairId = pairRecord and pairRecord.pairId or "unknown_pair"
    local aName = pairRecord and pairRecord.spouseAName or "Spouse"
    local bName = pairRecord and pairRecord.spouseBName or "Spouse"
    local md = item.getModData and item:getModData() or nil
    if md then
        md.WolfBondEvacuationMemento = true
        md.WolfBondMemento = true
        md.mementoKey = spec.key
        md.mementoName = spec.name
        md.pairId = pairId
        md.spouseAName = aName
        md.spouseBName = bName
        md.createdBy = source or "evacuation_lockbox"
        md.createdAtHours = nowHours()
        md.version = LB.version
    end
    if item.setCustomName then pcall(function() item:setCustomName(true) end) end
    if item.setName then pcall(function() item:setName(tostring(spec.name or "memento")) end) end
end

local function markBox(item, pairRecord, source)
    if not item then return end
    local pairId = pairRecord and pairRecord.pairId or "unknown_pair"
    local aName = pairRecord and pairRecord.spouseAName or "Spouse"
    local bName = pairRecord and pairRecord.spouseBName or "Spouse"
    local md = item.getModData and item:getModData() or nil
    if md then
        md.WolfBondEvacuationLockbox = true
        md.pairId = pairId
        md.spouseAName = aName
        md.spouseBName = bName
        md.createdBy = source or "evacuation_lockbox"
        md.createdAtHours = nowHours()
        md.version = LB.version
    end
    if item.setCustomName then pcall(function() item:setCustomName(true) end) end
    if item.setName then pcall(function() item:setName("Spouse Evacuation Lockbox") end) end
    if item.setFavorite then pcall(function() item:setFavorite(false) end) end
end

local function speak(actor, text, key)
    if not actor or not text then return false end
    local line = tostring(text)
    if WolfBond and WolfBond.PetNames and WolfBond.PetNames.renderForCharacter then
        local ok, rendered = pcall(function() return WolfBond.PetNames.renderForCharacter(actor, line) end)
        if ok and rendered then line = tostring(rendered) end
    end
    if WolfBond and WolfBond.PairedDialogue and WolfBond.PairedDialogue.say then
        local ok, result = pcall(function() return WolfBond.PairedDialogue.say(actor, line, nil) end)
        if ok and result ~= false then return true end
    end
    if WolfCompanion and WolfCompanion.sayDialogue then
        pcall(function() WolfCompanion.sayDialogue(actor, "evacuationLockbox." .. tostring(key or "line"), line, { cooldownKey = "evacuationLockbox." .. tostring(key or "line"), cooldownTicks = 90 }) end)
        return true
    end
    print("[WolfBondEvacuationLockbox] " .. line)
    return true
end

local function sourceLine(source)
    local override = WolfBond.DialogueExtension.lockboxText("opening")
    if override then return override end
    source = tostring(source or "")
    if source:find("radio", 1, true) then
        return "I forgot to tell you - I gathered some of our memories before I found my way back. They're in this lockbox."
    end
    return "Before we ran, I packed our lockbox. The pieces of us I couldn't leave behind are safe."
end

local LOCKBOX_PLAYER_REACTIONS = {
    new_save = {
        "You saved all of this? I thought we lost everything but each other.",
        "I don't know what to say. Thank you for carrying our life with you.",
        "This means more than food or tools. You saved proof that we were us.",
        "I was trying not to think about what we left behind. You gave some of it back.",
    },
    radio = {
        "You brought this back with you? I thought those memories were gone.",
        "I kept hoping there was something left of us. You saved the important pieces.",
        "After everything between us and this reunion, this lockbox feels impossible.",
        "You made it back, and you kept our memories safe. I needed that more than I knew.",
    },
}

local function sourcePlayerLine(source)
    local override = WolfBond.DialogueExtension.lockboxText("reply")
    if override then return override end
    source = tostring(source or "")
    local list = source:find("radio", 1, true) and LOCKBOX_PLAYER_REACTIONS.radio or LOCKBOX_PLAYER_REACTIONS.new_save
    local r = nil
    if ZombRand then pcall(function() r = ZombRand(#list) end) end
    if r == nil then r = math.random(#list) - 1 end
    return list[(tonumber(r) % #list) + 1]
end

function LB.createForPair(pairRecord, spouse, source)
    if not sandboxEnabled() then return false, "disabled" end
    if not pairRecord then return false, "no_pair" end
    source = pairOrigin(pairRecord, source)
    if isNewGameSpouseHistoryOrigin(pairRecord, source) ~= true then
        return false, "marriage_origin_not_new_game_spouse"
    end
    local spouseStageOk, relationshipStage = spouseStageMementosAllowed(pairRecord, source)
    if spouseStageOk ~= true then
        return false, "relationship_stage_not_spouse_memento:" .. tostring(relationshipStage)
    end
    spouse = spouse or findSpouseForPair(pairRecord)
    if not spouse or isDeadOrGone(spouse) then return false, "no_live_spouse" end

    local store = getStore()
    local pairId = tostring(pairRecord.pairId or "unknown_pair")
    local rec = store.pairs[pairId] or {}
    if rec.complete == true then return true, "already_complete" end
    -- v28dp: old v28di-v28dm saves may have a retry lock after earlier
    -- item-generation failures. Clear those stale failures once after updating.
    if (rec.failReason == "box_item_failed" or rec.failReason == "memento_items_failed") and rec.failVersion ~= LB.version then
        rec.failedAtHours = nil
        rec.failReason = nil
        rec.failVersion = nil
    end
    if rec.failedAtHours ~= nil and rec.failVersion == LB.version then
        return false, tostring(rec.failReason or "previous_failure")
    end
    if rec.failedAtHours ~= nil and (nowHours() - n(rec.failedAtHours, -99999)) < 1 then
        return false, tostring(rec.failReason or "recent_failure")
    end
    if hasPairLockbox(spouse, pairId) then
        rec.complete = true
        rec.source = rec.source or source or "existing_inventory"
        rec.completedAtHours = rec.completedAtHours or nowHours()
        store.pairs[pairId] = rec
        transmitStore()
        return true, "already_had_lockbox"
    end

    local inv = spouse.getInventory and spouse:getInventory() or nil
    if not inv then return false, "no_inventory" end

    local box, boxType = tryAddAny(inv, LOCKBOX_TYPES)
    if not box then
        rec.failedAtHours = nowHours()
        rec.failReason = "box_item_failed"
        rec.failVersion = LB.version
        store.pairs[pairId] = rec
        transmitStore()
        print("WolfBond_EvacuationLockbox: failed pair=" .. pairId .. " reason=box_item_failed version=" .. tostring(LB.version))
        return false, "box_item_failed"
    end
    markBox(box, pairRecord, source)
    rec.lockboxType = boxType

    local targetInv = nil
    if box.getInventory then pcall(function() targetInv = box:getInventory() end) end

    -- R13X6: Base.Cashbox is a real B42 inventory container. The old capacity
    -- preflight could reject it before AddItem was even attempted, which is why
    -- the historical items were logged as loose=true. If the instance exposes an
    -- inventory, create the mementos directly inside it and verify afterward.
    if targetInv then
        rec.looseMementos = false
        rec.lockboxHolderOnly = false
        rec.lockboxCapacity = inventoryFreeCapacity(targetInv, spouse)
        rec.mementoWeightTotal = mementoWeightTotal()
    else
        targetInv = inv
        rec.looseMementos = true
        rec.lockboxHolderOnly = true
        rec.lockboxFallbackReason = "no_container_inventory"
    end

    local added = 0
    local packed = 0
    local loose = 0
    for _, spec in ipairs(MEMENTOS) do
        local item = tryAdd(targetInv, spec.type)
        local placedInBox = item ~= nil and targetInv ~= inv
        if not item and targetInv ~= inv then
            item = tryAdd(inv, spec.type)
            placedInBox = false
        end
        if item then
            markItem(item, pairRecord, spec, source)
            added = added + 1
            if placedInBox then packed = packed + 1 else loose = loose + 1 end
        end
    end

    rec.mementosPacked = packed
    rec.mementosLoose = loose
    rec.looseMementos = loose > 0
    rec.lockboxHolderOnly = targetInv == inv

    if added <= 0 then
        rec.failedAtHours = nowHours()
        rec.failReason = "memento_items_failed"
        rec.failVersion = LB.version
        print("WolfBond_EvacuationLockbox: failed pair=" .. pairId .. " reason=memento_items_failed version=" .. tostring(LB.version))
    end

    rec.complete = true
    rec.source = source or "unknown"
    rec.completedAtHours = nowHours()
    rec.spouseKey = characterKey(spouse)
    rec.spouseName = characterName(spouse)
    rec.mementosAdded = added
    rec.mementosExpected = #MEMENTOS
    rec.partialMementos = added < #MEMENTOS
    rec.version = LB.version
    store.pairs[pairId] = rec
    store.pending[pairId] = nil
    transmitStore()

    if WolfCompanion and WolfCompanion.saveMemberToDisk then
        pcall(function() WolfCompanion.saveMemberToDisk(spouse) end)
    end

    speak(spouse, sourceLine(source), "created_spouse")
    local player = getPlayer0()
    if player then speak(player, sourcePlayerLine(source), "created_player") end
    print("WolfBond_EvacuationLockbox: created pair=" .. pairId
        .. " spouse=" .. tostring(rec.spouseName)
        .. " mementos=" .. tostring(added) .. "/" .. tostring(#MEMENTOS)
        .. " packed=" .. tostring(rec.mementosPacked or 0)
        .. " loose=" .. tostring(rec.mementosLoose or 0)
        .. " lockbox=" .. tostring(boxType)
        .. " source=" .. tostring(source))
    return true, "created"
end

function LB.ensureForPair(pairRecord, spouse, source, forcePending)
    if not sandboxEnabled() then return false, "disabled" end
    pairRecord = pairRecord or getActivePair()
    if not pairRecord then return false, "no_pair" end
    source = pairOrigin(pairRecord, source)
    if isNewGameSpouseHistoryOrigin(pairRecord, source) ~= true then
        return false, "marriage_origin_not_new_game_spouse"
    end
    local spouseStageOk, relationshipStage = spouseStageMementosAllowed(pairRecord, source)
    if spouseStageOk ~= true then
        return false, "relationship_stage_not_spouse_memento:" .. tostring(relationshipStage)
    end
    local pairId = tostring(pairRecord.pairId or "unknown_pair")
    local store = getStore()
    local rec = store.pairs[pairId]
    if rec and rec.complete == true then return true, "already_complete" end

    spouse = spouse or findSpouseForPair(pairRecord)
    local player = getPlayer0()
    local safeNow, safeReason = safeForLockbox(player, spouse)
    if safeNow ~= true and forcePending ~= false then
        store.pending[pairId] = {
            source = source or "pending",
            requestedAtHours = nowHours(),
            reason = tostring(safeReason),
        }
        transmitStore()
        log("pending pair=" .. pairId .. " reason=" .. tostring(safeReason))
        return false, safeReason
    end
    if safeNow ~= true then return false, safeReason end
    return LB.createForPair(pairRecord, spouse, source)
end

local function itemContainerOf(item)
    if not item then return nil end
    local value = nil
    pcall(function() if item.getContainer then value = item:getContainer() end end)
    return value
end

local function migrateLooseMementosForCharacter(character, pairRecord)
    if not character or not pairRecord then return 0, false end
    local root = character.getInventory and character:getInventory() or nil
    if not root then return 0, false end

    local pairId = tostring(pairRecord.pairId or "")
    local all = inventoryItems(root, {}, 0, {})
    local box = nil

    for _, item in ipairs(all) do
        local md = item.getModData and item:getModData() or nil
        if md and md.WolfBondEvacuationLockbox == true
            and tostring(md.pairId or "") == pairId then
            box = item
            break
        end
    end

    if not box then return 0, false end

    -- Old builds favorite-locked the box. That prevents normal drag/drop workflows.
    pcall(function()
        if box.setFavorite then box:setFavorite(false) end
    end)

    local boxInv = nil
    pcall(function() if box.getInventory then boxInv = box:getInventory() end end)
    if not boxInv then return 0, false end

    local moved = 0
    for _, item in ipairs(all) do
        if item ~= box then
            local md = item.getModData and item:getModData() or nil
            if md and md.WolfBondEvacuationMemento == true
                and tostring(md.pairId or "") == pairId then

                local source = itemContainerOf(item)
                if source and source ~= boxInv and source == root then
                    local removed = false
                    pcall(function()
                        if source.Remove then
                            source:Remove(item)
                            removed = true
                        end
                    end)

                    if removed then
                        local addedOK = false
                        pcall(function()
                            if boxInv.AddItem then
                                boxInv:AddItem(item)
                                addedOK = true
                            end
                        end)

                        if addedOK then
                            moved = moved + 1
                        else
                            pcall(function() root:AddItem(item) end)
                        end
                    end
                end
            end
        end
    end

    return moved, true
end

function LB.migratePackedLockbox()
    local pairRecord = getActivePair()
    if not pairRecord then return false, "no_pair" end

    local moved = 0
    local touched = 0
    local seen = {}

    local function tryCharacter(ch)
        if not ch or seen[ch] then return end
        seen[ch] = true
        local count, found = migrateLooseMementosForCharacter(ch, pairRecord)
        if found then touched = touched + 1 end
        moved = moved + (tonumber(count) or 0)
    end

    tryCharacter(getPlayer0())
    tryCharacter(findCharacterByKey(pairRecord.spouseAKey))
    tryCharacter(findCharacterByKey(pairRecord.spouseBKey))

    local store = getStore()
    local pairId = tostring(pairRecord.pairId or "")
    local rec = store.pairs[pairId]
    if rec and touched > 0 then
        rec.looseMementos = false
        rec.lockboxHolderOnly = false
        rec.mementosPacked = math.max(
            tonumber(rec.mementosPacked or 0) or 0,
            tonumber(rec.mementosAdded or 0) or 0
        )
        rec.mementosLoose = 0
        rec.version = LB.version
        store.pairs[pairId] = rec
        transmitStore()
    end

    print("WolfBond_EvacuationLockbox: R13X6A migration"
        .. " pair=" .. tostring(pairId)
        .. " boxes=" .. tostring(touched)
        .. " movedLooseIntoBox=" .. tostring(moved)
        .. " favoriteCleared=" .. tostring(touched > 0))

    return true, "migrated"
end

function LB.ensureActive(source)
    local pairRecord = getActivePair()
    if not pairRecord then return false, "no_pair" end
    return LB.ensureForPair(pairRecord, findSpouseForPair(pairRecord), pairOrigin(pairRecord, source))
end

local function getActualItems(items)
    if ISInventoryPane and ISInventoryPane.getActualItems then
        local ok, result = pcall(function() return ISInventoryPane.getActualItems(items) end)
        if ok and result then return result end
    end
    return items
end

local function collectSelected(value, out)
    out = out or {}
    if not value then return out end
    if type(value) == "table" then
        if value.items then collectSelected(value.items, out) end
        if value.item then collectSelected(value.item, out) end
        for _, v in ipairs(value) do collectSelected(v, out) end
    elseif value.getFullType or value.getType then
        out[#out + 1] = value
    end
    return out
end

local function isMemento(item)
    if not item then return false end
    local md = item.getModData and item:getModData() or nil
    if md and md.WolfBondEvacuationMemento == true then return true end
    local ft = itemFullType(item)
    for _, spec in ipairs(MEMENTOS) do
        if ft == spec.type then return true end
    end
    return false
end

local function getMementoName(item)
    local md = item and item.getModData and item:getModData() or nil
    if md and md.mementoName then return tostring(md.mementoName) end
    if item and item.getDisplayName then
        local ok, v = pcall(function() return item:getDisplayName() end)
        if ok and v then return tostring(v) end
    end
    return "memento"
end



local MEMENTO_DIALOGUE = {
    vhs_wedding_video = {
        together = {
            { player = "The tape still has that little wobble before the ceremony starts.", spouse = "You said the camera was nervous because we were." },
            { player = "There we are, trying not to laugh during the vows.", spouse = "I was not laughing. I was surviving how much I loved you in front of everyone." },
            { player = "The first dance is on here. We looked like we had rehearsed twice and hoped love would do the rest.", spouse = "Love did most of the work. Your feet did the rest of the damage." },
            { player = "If we ever find a working TV, I want to watch the whole thing with you.", spouse = "Then we watch it together. Beginning to end. Even the awkward speeches." },
        },
        grief = { "The tape feels heavier without {spouse} beside me, but the sound of our vows still keeps me standing." },
    },
    wedding_garter = {
        together = {
            { player = "I cannot believe you saved the garter.", spouse = "Of course I saved it. You turned red enough to light the reception hall." },
            { player = "This little thing survived the wedding, the drawer, and the end of the world.", spouse = "It was stubborn. Like us." },
            { player = "I remember you hiding this after the reception so nobody would make jokes.", spouse = "And yet here you are, making the face that invites jokes." },
            { player = "It still smells faintly like old perfume and cedar.", spouse = "Then the lockbox did its job. It kept a tiny piece of that night sealed away." },
        },
        grief = { "The garter makes me smile and break at the same time; {spouse} would have teased me for blushing." },
    },
    marriage_license = {
        together = {
            { player = "All this paper says is that the county finally caught up to what we already knew.", spouse = "Exactly. We were married in our hearts before the ink dried." },
            { player = "Your signature is steadier than mine.", spouse = "You were shaking. I remember holding your hand after." },
            { player = "This proves we chose each other on purpose.", spouse = "And I am still choosing you. Every day we get." },
            { player = "The stamp is faded, but the promise is not.", spouse = "Good. The promise is the part I meant to keep." },
        },
        grief = { "The license is just paper, but {spouse}'s name beside mine still feels like shelter." },
    },
    photo_album = {
        together = {
            { player = "Look at this wedding picture. You caught me staring at you instead of the camera.", spouse = "That is because you were supposed to be looking at me. Best photo in the album." },
            { player = "Here is the cake photo. I remember trying to be gentle and failing immediately.", spouse = "You got frosting on my cheek and looked proud of yourself for the rest of the night." },
            { player = "This one has everyone crowded around us. I can almost hear the music.", spouse = "I can hear your laugh. That is the part I wanted saved." },
            { player = "We took too many pictures of the table decorations.", spouse = "You said future us would want the little details. You were right." },
        },
        grief = { "The wedding photos hurt, but in every picture {spouse} is reminding me that we were real." },
    },
    birth_certificates = {
        together = {
            { player = "These certificates make the whole world feel bigger than the two of us.", spouse = "They are proof that love became family." },
            { player = "I hate that papers this important are so fragile.", spouse = "Then we guard them like we guard each other." },
            { player = "Names, dates, first breaths. Everything reduced to lines on a page.", spouse = "Not reduced. Preserved." },
            { player = "This is the kind of thing you save when you still believe there will be a tomorrow.", spouse = "I do believe that. I have to." },
        },
        grief = { "The birth certificates remind me that {spouse} and I made a family worth carrying forward." },
    },
    passports = {
        together = {
            { player = "Our passport photos look like we were arrested for being tired.", spouse = "International romance, captured by bad lighting." },
            { player = "We were supposed to fill these with stamps.", spouse = "We still have roads. We still have mornings. That counts." },
            { player = "I remember planning trips we never took.", spouse = "Then we keep the dream. Even if the map changed." },
            { player = "Your passport is tucked right behind mine.", spouse = "That is where I belong. Beside you, even in paperwork." },
        },
        grief = { "The passports are full of places {spouse} and I wanted to see; I hold them and promise not to stop moving." },
    },
    property_deeds = {
        together = {
            { player = "The deed made the house feel official. You made it feel like home.", spouse = "And you made every room sound less empty." },
            { player = "I remember standing in the kitchen after signing this, just listening to the quiet.", spouse = "You said the quiet sounded like a future." },
            { player = "These pages are where we planted our life.", spouse = "Then we carry the roots with us." },
            { player = "A deed cannot protect the walls anymore.", spouse = "No, but it reminds us we built something worth protecting." },
        },
        grief = { "The deeds make me ache for locked doors, warm lights, and {spouse}'s voice calling me home." },
    },
    vehicle_titles = {
        together = {
            { player = "The titles are still in order. You really did pack the practical stuff too.", spouse = "Memories are romantic. Registration is survival." },
            { player = "This one belonged to the car that always needed a jump.", spouse = "And you kept saying it had personality." },
            { player = "I remember road snacks in the glove box and music too loud.", spouse = "I remember you missing turns because you were singing." },
            { player = "If we find wheels again, these might matter.", spouse = "Then we keep them dry and keep going." },
        },
        grief = { "The vehicle titles remind me of every drive with {spouse}, every ordinary mile I would give anything to repeat." },
    },
    social_security_cards = {
        together = {
            { player = "These cards feel too small for how much trouble losing them would cause.", spouse = "That is why I put them in the lockbox before anything else swallowed the house." },
            { player = "Names and numbers. Boring until the world ends.", spouse = "Boring is precious now." },
            { player = "You always were better at keeping the important papers together.", spouse = "Someone had to save us from your drawer system." },
            { player = "I never thought these would feel sentimental.", spouse = "They are part of who we were before all this. That matters." },
        },
        grief = { "The SS cards are plain and cold, but {spouse} saved them because our old lives still mattered." },
    },
    engagement_ring = {
        together = {
            { player = "This ring still catches the light like it remembers the proposal.", spouse = "I remember your voice cracking before you got the question out." },
            { player = "I was terrified you would see the box before I asked.", spouse = "I saw you acting strange for a week and decided to let you have the surprise." },
            { player = "Small ring. Huge promise.", spouse = "Still huge. Still ours." },
            { player = "When I hold it, I can feel the moment before everything changed.", spouse = "That was the best kind of before and after." },
        },
        grief = { "The engagement ring cuts into my palm just enough to remind me that {spouse}'s yes still echoes." },
    },
    love_letters = {
        together = {
            { player = "Your handwriting is all over these letters. I can hear you in every line.", spouse = "Good. I wanted future you to have my voice if I was not in the room." },
            { player = "I forgot how dramatic we were.", spouse = "We were in love. Dramatic was part of the warranty." },
            { player = "This one still has the fold marks from my pocket.", spouse = "You carried it for days. I noticed." },
            { player = "Reading these makes the world outside feel quieter.", spouse = "Then read one whenever the noise gets too loud." },
        },
        grief = { "The love letters let {spouse} speak across the silence, and I cry because I still answer." },
    },
    generic = {
        grief = { "I hold {item} and let the memory hurt; it means the love was real." },
    },
}

local function getMementoKey(item)
    local md = item and item.getModData and item:getModData() or nil
    if md and md.mementoKey then return tostring(md.mementoKey) end
    local ft = itemFullType(item)
    for _, spec in ipairs(MEMENTOS) do
        if ft == spec.type then return spec.key end
    end
    return "generic"
end

local function pickMemoryLine(list)
    if not list or #list <= 0 then return nil end
    local r = nil
    if ZombRand then pcall(function() r = ZombRand(#list) end) end
    if r == nil then r = math.random(#list) - 1 end
    return list[(tonumber(r) % #list) + 1]
end

local function renderMemoryLine(line, tokens)
    line = tostring(line or "")
    for k, v in pairs(tokens or {}) do
        line = line:gsub("{" .. tostring(k) .. "}", tostring(v or ""))
    end
    return line
end

local function tokenNames(player, spouse, item, pairRecord, itemName)
    local playerName = characterName(player, "you")
    local spouseName = spouse and characterName(spouse, "spouse") or nil
    local md = item and item.getModData and item:getModData() or nil
    if not spouseName or spouseName == "" then
        local a = md and md.spouseAName or (pairRecord and pairRecord.spouseAName)
        local b = md and md.spouseBName or (pairRecord and pairRecord.spouseBName)
        if a and tostring(a) ~= "" and tostring(a) ~= playerName then spouseName = tostring(a) end
        if (not spouseName or spouseName == "") and b and tostring(b) ~= "" and tostring(b) ~= playerName then spouseName = tostring(b) end
        if (not spouseName or spouseName == "") and a and tostring(a) ~= "" then spouseName = tostring(a) end
        if (not spouseName or spouseName == "") and b and tostring(b) ~= "" then spouseName = tostring(b) end
    end
    spouseName = spouseName or "my love"
    return {
        player = playerName,
        spouse = spouseName,
        item = tostring(itemName or "memento"),
    }
end

local function speakMemoryDialogue(player, spouse, item, itemName, grief, pairRecord)
    local alternate = grief ~= true and WolfBond.DialogueExtension.memoryLines() or nil
    if alternate then
        speak(player, alternate[1], "memory_early_player")
        if spouse then speak(spouse, alternate[2], "memory_early_spouse") end
        return true
    end
    local key = getMementoKey(item)
    local pack = MEMENTO_DIALOGUE[key] or MEMENTO_DIALOGUE.generic
    local tokens = tokenNames(player, spouse, item, pairRecord, itemName)
    if grief == true then
        local line = pickMemoryLine((pack and pack.grief) or (MEMENTO_DIALOGUE.generic and MEMENTO_DIALOGUE.generic.grief))
        if line then
            speak(player, renderMemoryLine(line, tokens), "memory_grief_" .. tostring(key))
            return true
        end
        return false
    end
    local scene = pickMemoryLine(pack and pack.together)
    if scene then
        if scene.player then speak(player, renderMemoryLine(scene.player, tokens), "memory_player_" .. tostring(key)) end
        if spouse and scene.spouse then speak(spouse, renderMemoryLine(scene.spouse, tokens), "memory_spouse_" .. tostring(key)) end
        return true
    end
    return false
end

local function mementoContextLabel(item, withSpouse)
    local key = getMementoKey(item)
    if key == "vhs_wedding_video" then return withSpouse and "Watch wedding video together" or "Watch wedding video" end
    if key == "photo_album" then return withSpouse and "Look through wedding photos together" or "Look through wedding photos" end
    if key == "love_letters" then return withSpouse and "Read love letters together" or "Read love letters" end
    if key == "engagement_ring" then return "Hold engagement ring" end
    if key == "marriage_license" then return "Read marriage license" end
    if key == "wedding_garter" then return "Remember the wedding garter" end
    return withSpouse and "Look at memento together" or "Look at memento"
end

local function addTooltip(option, text)
    if not option or not ISToolTip then return end
    local tip = ISToolTip:new()
    tip:initialise()
    tip.description = tostring(text or "")
    option.toolTip = tip
end

local function adjustMood(character, grief)
    if not character then return end
    local stats = character.getStats and character:getStats() or nil
    if stats then
        if stats.getStress and stats.setStress then pcall(function() stats:setStress(clamp((tonumber(stats:getStress()) or 0) + (grief and -0.04 or -0.03), 0, 1)) end) end
        if stats.getPanic and stats.setPanic then pcall(function() stats:setPanic(clamp((tonumber(stats:getPanic()) or 0) + (grief and -8 or -4), 0, 100)) end) end
        if stats.getBoredom and stats.setBoredom then pcall(function() stats:setBoredom(clamp((tonumber(stats:getBoredom()) or 0) + (grief and -12 or -6), 0, 100)) end) end
    end
    local bd = character.getBodyDamage and character:getBodyDamage() or nil
    if bd then
        if bd.getUnhappynessLevel and bd.setUnhappynessLevel then
            pcall(function() bd:setUnhappynessLevel(clamp((tonumber(bd:getUnhappynessLevel()) or 0) + (grief and -16 or -8), 0, 100)) end)
        elseif bd.getUnhappinessLevel and bd.setUnhappinessLevel then
            pcall(function() bd:setUnhappinessLevel(clamp((tonumber(bd:getUnhappinessLevel()) or 0) + (grief and -16 or -8), 0, 100)) end)
        end
        if bd.getBoredomLevel and bd.setBoredomLevel then
            pcall(function() bd:setBoredomLevel(clamp((tonumber(bd:getBoredomLevel()) or 0) + (grief and -12 or -6), 0, 100)) end)
        end
    end
end

local function playCry(character)
    if not character then return end
    if character.playEmote then
        local ok = pcall(function() character:playEmote("cry") end)
        if ok then return end
        pcall(function() character:playEmote("sad") end)
    end
end

function LB.lookAtMemento(player, item)
    player = player or getPlayer0()
    if not player or not item or not isMemento(item) then return false end
    local pairRecord, pairId = getActivePair()
    pairId = pairId or (item.getModData and item:getModData() and item:getModData().pairId) or "default"
    pairId = tostring(pairId or "default")
    local store = getStore()
    local now = nowHours()
    local last = n(store.lookCooldowns[pairId], -99999)
    local cooldown = n(WolfBond.Config.evacuationLockboxMoodCooldownHours, 168)
    local remaining = cooldown - (now - last)
    local name = getMementoName(item)

    if remaining > 0 then
        speak(player, "I looked through " .. tostring(name) .. " recently. I need a little time before it settles my heart again.", "cooldown")
        return false, "cooldown"
    end

    local spouse = pairRecord and findSpouseForPair(pairRecord) or nil
    local grief = isDeadOrGone(spouse)
    adjustMood(player, grief)
    if spouse and grief ~= true then adjustMood(spouse, false) end

    store.lookCooldowns[pairId] = now
    store.lastLookAtName = name
    store.lastLookAtHours = now
    store.lastLookAtGrief = grief == true
    transmitStore()

    local spokeMemory = speakMemoryDialogue(player, spouse, item, name, grief, pairRecord)
    if grief == true then
        playCry(player)
        if spokeMemory ~= true then
            speak(player, "I hold " .. tostring(name) .. " and let myself cry. It hurts, but I remember why I keep going.", "grief")
        end
    elseif spokeMemory ~= true then
        speak(player, "Looking at " .. tostring(name) .. " helps me breathe for a minute. We made a life together.", "comfort")
        if spouse then speak(spouse, "I'm glad we still have that. Keep it close.", "comfort_spouse") end
    end

    if spouse and grief ~= true and TDDUP and TDDUP.RelationshipEvents and TDDUP.RelationshipEvents.Emit then
        pcall(TDDUP.RelationshipEvents.Emit, "memento_shared", player, spouse, {
            cooldownKey = tostring(getMementoKey(item) or "memento"),
            reason = "shared_memento",
            detail = tostring(name or "memento"),
        })
    end
    return true, grief and "grief_comfort" or "comfort"
end

function LB.onFillInventoryObjectContextMenu(playerIndex, context, items)
    if not context or not items then return end
    local actual = getActualItems(items)
    local list = collectSelected(actual, {})
    local first = nil
    for _, item in ipairs(list) do
        if isMemento(item) then first = item; break end
    end
    if not first then return end
    local player = (getSpecificPlayer and getSpecificPlayer(playerIndex or 0)) or getPlayer0()
    local pairRecord = getActivePair()
    local spouse = pairRecord and findSpouseForPair(pairRecord) or nil
    local withSpouse = spouse and isDeadOrGone(spouse) ~= true
    local option = context:addOption(mementoContextLabel(first, withSpouse), player, function(p) LB.lookAtMemento(p, first) end)
    option.itemForTexture = first
    addTooltip(option, "Weekly comfort. Stronger grief comfort if your spouse is gone.")
end

function LB.onMinute()
    if not sandboxEnabled() then return end
    local store = getStore()
    local pairRecord, pairId = getActivePair()
    if pairRecord then
        -- HF55: gameplay marriages and radio/manual spouse bonds are permanently
        -- ineligible for pre-game historical mementos; do not recheck every minute.
        if isNewGameSpouseHistoryOrigin(pairRecord, pairOrigin(pairRecord, "existing_save_safety_check")) ~= true then return end
        pairId = tostring(pairId or pairRecord.pairId or "unknown_pair")
        local rec = store.pairs[pairId]
        if not rec or rec.complete ~= true then
            local pending = store.pending[pairId]
            local source = pending and pending.source or pairOrigin(pairRecord, "existing_save_safety_check")
            LB.ensureForPair(pairRecord, findSpouseForPair(pairRecord), source)
        end
    end
end

function LB.onGameStart()
    LB.ensureActive(nil)
    pcall(function() LB.migratePackedLockbox() end)
end

if Events and Events.OnFillInventoryObjectContextMenu and LB.inventoryHooked ~= true then
    Events.OnFillInventoryObjectContextMenu.Add(LB.onFillInventoryObjectContextMenu)
    LB.inventoryHooked = true
end
if Events and Events.EveryOneMinute and LB.minuteHooked ~= true then
    Events.EveryOneMinute.Add(LB.onMinute)
    LB.minuteHooked = true
end
if Events and Events.OnGameStart and LB.gameStartHooked ~= true then
    Events.OnGameStart.Add(LB.onGameStart)
    LB.gameStartHooked = true
end

print("WolfBond_EvacuationLockbox: loaded " .. tostring(LB.version)
    .. " creatorHook=false radioHook=false introHook=false movement=false")
return LB
