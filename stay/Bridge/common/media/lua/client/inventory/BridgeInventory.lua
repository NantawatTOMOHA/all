




BridgeInventory = BridgeInventory or {}

function BridgeInventory.annotatedMap(item)
    if item == nil then return false end
    local isMap = false
    pcall(function() isMap = item:IsMap() == true end)
    if not isMap then return false end
    local stash = nil
    pcall(function() stash = item:getStashMap() end)
    return type(stash) == "string" and stash ~= ""
end

BridgeInventory.reach = 2.0
BridgeInventory.keep = 4.5
BridgeInventory.keepOpen = 8.0
BridgeInventory.shown = false
BridgeInventory.capacity = 15
BridgeInventory.giftReach = 2.0
BridgeInventory.giftTime = 45




function BridgeInventory.herCapacity()
    local cap = BridgeInventory.capacity
    pcall(function()
        if BridgeSkills ~= nil and BridgeData ~= nil then
            cap = BridgeData.carryForStrengthLevel(BridgeSkills.level("Strength"))
        end
    end)
    if type(cap) ~= "number" or cap <= 0 then cap = BridgeInventory.capacity end
    return cap
end

local function log(text) if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeInventory] " .. tostring(text)) end end
local function warn(text) print("[BridgeInventory] " .. tostring(text)) end


local function note(text)
    if Bridge ~= nil then Bridge.lastItemAction = tostring(text) .. "@" .. tostring(Bridge.tick) end
end


BridgeInventory.saidFullAt = nil
function BridgeInventory.sayFull()
    if Bridge == nil or type(Bridge.speak) ~= "function" then return end
    local now = Bridge.time or 0
    local last = BridgeInventory.saidFullAt
    if last ~= nil and now - last < 120 then return end
    BridgeInventory.saidFullAt = now
    pcall(function() Bridge.speak("JobLootFull") end)
    Bridge.noteEvent("loot_full", "inventory")
end


function BridgeInventory.capBlocked()
    return BridgeItems ~= nil and type(BridgeItems.overBlock) == "function" and BridgeItems.overBlock() == true
end


function BridgeInventory.notifyCapBlocked()
    pcall(BridgeInventory.sayFull)
    if BridgeWarn ~= nil and type(BridgeWarn.checkInventory) == "function" then
        pcall(BridgeWarn.checkInventory, BridgeItems.lastLength, BridgeItems.MAX_LENGTH, BridgeItems.truncated == true)
    end
end


local function codes(...)
    local t = { ... }
    local out = {}
    for i = 1, #t do out[i] = string.char(t[i]) end
    return table.concat(out)
end


local function companionName()
    local name = BridgeData.DEFAULT_NAME
    pcall(function() name = Bridge.companionName() end)
    return name
end

local function label(key)
    local name = companionName()
    if BridgeData ~= nil and type(BridgeData.text) == "function" then return BridgeData.text(key, name) end
    local text = name
    pcall(function() text = getText("IGUI_NotAlone_" .. key, name) end)
    return text
end

local function body()
    if Bridge == nil or not Bridge.alive() or Bridge.kind ~= "zombie" then return nil end
    return Bridge.body
end





local function spnccTag(name)
    if type(SPNCC) ~= "table" or SPNCC.ItemTag == nil then return nil end
    local t = nil
    pcall(function() t = SPNCC.ItemTag[name] end)
    return t
end


local function hasTag(item, name)
    if item == nil then return false end
    local tag = spnccTag(name)
    if tag == nil then return false end
    local yes = false
    pcall(function() yes = item:hasTag(tag) == true end)
    return yes
end


BridgeInventory.customKeys = setmetatable({}, { __mode = "k" })
BridgeInventory.missingCustom = {}

local function missingOnce(id)
    if BridgeInventory.missingCustom[id] then return end
    BridgeInventory.missingCustom[id] = true
    warn("custom item type not found: " .. tostring(id))
end


BridgeInventory.DEBUG = 0
function BridgeInventory.dbg(text)
    if BridgeInventory.DEBUG == 1 then log(text) end
end


local function isMakeupItem(item)
    if item == nil then return false end
    local loc = nil
    pcall(function() loc = item:getBodyLocation() end)
    if loc == nil then return false end
    local id = tostring(loc)
    if string.find(id, "MakeUp", 1, true) ~= nil then return true end
    local name = nil
    pcall(function() name = loc:getTranslationName() end)
    return type(name) == "string" and string.sub(name, 1, 6) == "MakeUp"
end


local function isMuscleItem(item)
    if item == nil then return false end
    if BridgeData == nil or type(BridgeData.spnccMuscleTypes) ~= "function" then return false end
    local types = nil
    pcall(function() types = BridgeData.spnccMuscleTypes() end)
    if types == nil then return false end
    local t = nil
    pcall(function() t = item:getFullType() end)
    if t == nil then return false end
    for _, id in ipairs(types) do
        if id == t then return true end
    end
    return false
end


local function removeMakeup(b)
    pcall(function()
        local worn = b:getWornItems()
        for i = worn:size() - 1, 0, -1 do
            local it = worn:getItemByIndex(i)
            if it ~= nil and isMakeupItem(it) then
                b:removeWornItem(it)
                local inv = b:getInventory()
                if inv ~= nil then inv:Remove(it) end
            end
        end
    end)
end


local function addMakeup(b, list)
    for _, type in ipairs(list) do
        local item = instanceItem(type)
        if item ~= nil then
            local loc = nil
            pcall(function() loc = item:getBodyLocation() end)
            BridgeInventory.dbg("makeup add " .. tostring(type) .. " loc=" .. tostring(loc))
            if loc ~= nil then
                pcall(function() b:getInventory():AddItem(item) end)
                pcall(function() b:setWornItem(loc, item) end)
            end
        else
            missingOnce(type)
            BridgeInventory.dbg("makeup nil: " .. tostring(type))
        end
    end
end


function BridgeInventory.custom(b, rec)
    if b == nil then BridgeInventory.dbg("custom: b nil") return end
    local isLocal = (Bridge ~= nil and b == Bridge.body)
    local app = BridgeData.appearanceOf(rec)
    local gender = BridgeData.genderOf(rec)
    if BridgeInventory.DEBUG == 1 then
        BridgeInventory.dbg(string.format("custom enter local=%s spnccOn=%s faces=%s makeup=%s face=%s details=%s muscle=%s makeupN=%s",
            tostring(isLocal), tostring(BridgeData.spnccOn(gender)), tostring(BridgeData.spnccFaces(gender) ~= nil),
            tostring(BridgeData.makeupList() ~= nil), tostring(app ~= nil and app.face or ""),
            tostring(app ~= nil and #(app.details or {}) or 0), tostring(BridgeData.muscleOf(rec)),
            tostring(#BridgeData.makeupOf(rec))))
    end
    if not isLocal then
        BridgeInventory.dbg("custom: not local body skip")
        return
    end
    local makeup = BridgeData.makeupOf(rec)
    local details = BridgeData.cleanDetails(app ~= nil and app.details or nil, gender) or {}
    local key = tostring(BridgeData.skinIndex(rec)) .. "|" .. tostring(app ~= nil and app.face or "") ..
        "|" .. table.concat(details, ",") .. "|" .. tostring(BridgeData.muscleOf(rec)) ..
        "|" .. table.concat(makeup, ",")
    if BridgeInventory.customKeys[b] == key then
        BridgeInventory.dbg("custom: cached skip")
        return
    end
    BridgeInventory.customKeys[b] = key

    removeMakeup(b)
    pcall(function()
        local worn = b:getWornItems()
        for i = worn:size() - 1, 0, -1 do
            local it = worn:getItemByIndex(i)
            if it ~= nil and (hasTag(it, "Face") or hasTag(it, "BodyDetail") or hasTag(it, "Muscle") or isMuscleItem(it)) then
                b:removeWornItem(it)
                local inv = b:getInventory()
                if inv ~= nil then inv:Remove(it) end
            end
        end
    end)

    if BridgeData.spnccOn(gender) then
        local idx = BridgeData.skinIndex(rec)
        local function put(id, texture)
            if type(id) ~= "string" or id == "" then return end
            local item = instanceItem(id)
            if item == nil then missingOnce(id) BridgeInventory.dbg("put nil: " .. tostring(id)) return end
            local loc = nil
            pcall(function() loc = item:getBodyLocation() end)
            BridgeInventory.dbg("put " .. tostring(id) .. " tex=" .. tostring(texture) .. " loc=" .. tostring(loc))
            pcall(function()
                local v = item:getVisual()
                if v ~= nil then v:setBaseTexture(texture) v:setTextureChoice(texture) end
            end)
            pcall(function() b:getInventory():AddItem(item) end)
            pcall(function() b:setWornItem(loc, item) end)
        end
        local face = BridgeData.faceEntry(rec)
        if face ~= nil then put(face.id, BridgeData.spnccTexture(face, idx)) end
        for _, d in ipairs(BridgeData.detailEntries(rec)) do
            put(d.id, BridgeData.spnccTexture(d, idx))
        end
        local m = BridgeData.muscleOf(rec)
        if m > 0 then
            local mid = BridgeData.spnccMuscle(gender)
            if mid ~= nil then put(mid, idx + (m == 2 and 5 or 0)) end
        end
    end
    addMakeup(b, makeup)

    pcall(function() BridgeInventory.applyWorn(b) end)
    pcall(function() b:resetModelNextFrame() end)
    local wornN = 0
    pcall(function() wornN = b:getWornItems():size() end)
    BridgeInventory.dbg("custom done worn=" .. tostring(wornN) .. " visuals=" .. tostring(BridgeInventory.visualCount))
end


function BridgeInventory.addCustomVisuals(b, rec)
    if b == nil then return end
    local visuals = nil
    pcall(function() visuals = b:getItemVisuals() end)
    if visuals == nil then return end
    local function add(id, texture)
        if type(id) ~= "string" or id == "" then return end
        pcall(function()
            local iv = ItemVisual.new()
            iv:setItemType(id)
            iv:setClothingItemName(id)
            if texture ~= nil then
                iv:setBaseTexture(texture)
                iv:setTextureChoice(texture)
            end
            visuals:add(iv)
        end)
    end
    if BridgeData.spnccOn(BridgeData.genderOf(rec)) then
        local idx = BridgeData.skinIndex(rec)
        local face = BridgeData.faceEntry(rec)
        if face ~= nil then add(face.id, BridgeData.spnccTexture(face, idx)) end
        for _, d in ipairs(BridgeData.detailEntries(rec)) do
            add(d.id, BridgeData.spnccTexture(d, idx))
        end
        local m = BridgeData.muscleOf(rec)
        if m > 0 then
            local mid = BridgeData.spnccMuscle(BridgeData.genderOf(rec))
            if mid ~= nil then add(mid, idx + (m == 2 and 5 or 0)) end
        end
    end
    for _, type in ipairs(BridgeData.makeupOf(rec)) do
        add(type, nil)
    end
end

BridgeInventory.modelDiagKeys = setmetatable({}, { __mode = "k" })

local function diagModel(b, rec, female)
    if b == nil or BridgeData == nil then return end
    local wantSkin = BridgeData.skinOf(rec)
    local engineFemale, engineGender, hasDesc, hvFemale, script, hvSkin, isZombie, isBody = nil, nil, nil, nil, nil, nil, nil, nil
    local playerFemale, playerScript, playerSkin = nil, nil, nil
    pcall(function() engineFemale = b:isFemale() end)
    pcall(function() engineGender = tostring(b:getCharacterGender()) end)
    pcall(function() hasDesc = b:getDescriptor() ~= nil end)
    pcall(function() isZombie = b:isZombie() end)
    pcall(function() isBody = (Bridge ~= nil and Bridge.body == b) end)
    local hv = nil
    pcall(function() hv = b:getHumanVisual() end)
    if hv ~= nil then
        pcall(function() hvFemale = hv:isFemale() end)
        pcall(function() hvSkin = hv:getSkinTexture() end)
        pcall(function()
            local ms = hv:getModelScript()
            if ms ~= nil then script = ms:getName() end
        end)
    end
    pcall(function()
        local p = getSpecificPlayer(0)
        if p ~= nil then
            playerFemale = p:isFemale()
            local phv = p:getHumanVisual()
            if phv ~= nil then
                playerSkin = phv:getSkinTexture()
                local pms = phv:getModelScript()
                if pms ~= nil then playerScript = pms:getName() end
            end
        end
    end)
    local key = table.concat({ tostring(female), tostring(wantSkin), tostring(engineFemale),
        tostring(hvFemale), tostring(script), tostring(hvSkin), tostring(isZombie), tostring(isBody) }, "|")
    if BridgeInventory.modelDiagKeys[b] == key then return end
    BridgeInventory.modelDiagKeys[b] = key
    print("[BridgeInventory] model diag: dataFemale=" .. tostring(female)
        .. " engineFemale=" .. tostring(engineFemale)
        .. " hvFemale=" .. tostring(hvFemale)
        .. " gender=" .. tostring(engineGender)
        .. " desc=" .. tostring(hasDesc)
        .. " zombie=" .. tostring(isZombie)
        .. " isBody=" .. tostring(isBody)
        .. " script=" .. tostring(script)
        .. " hvSkin=" .. tostring(hvSkin)
        .. " wantSkin=" .. tostring(wantSkin)
        .. " playerFemale=" .. tostring(playerFemale)
        .. " playerScript=" .. tostring(playerScript)
        .. " playerSkin=" .. tostring(playerSkin))
    local wantScript = female and "FemaleBody" or "MaleBody"
    if engineFemale ~= nil and engineFemale ~= female then
        warn("model diag mismatch: dataFemale=" .. tostring(female) .. " engineFemale=" .. tostring(engineFemale))
    end
    if script ~= nil and script ~= wantScript then
        warn("model diag mismatch: script=" .. tostring(script) .. " want=" .. wantScript)
    end
end

function BridgeInventory.skin(b, rec)
    if BridgeSizeMatterCompat ~= nil then pcall(BridgeSizeMatterCompat.neutralize, b, rec) end
    if BridgeRealBodyShapeCompat ~= nil and type(BridgeRealBodyShapeCompat.apply) == "function" then
        pcall(BridgeRealBodyShapeCompat.apply, b, rec)
    end
    local female = BridgeData.isFemale(rec)
    pcall(function() b:setFemaleEtc(female) end)
    pcall(function() b:setFemale(female) end)
    local hv = b:getHumanVisual()
    if hv == nil then return false end
    hv:removeDirt()
    hv:removeBlood()



    pcall(function() hv:getBodyVisuals():clear() end)




    pcall(function()
        local own = BridgeWeapon.attached
        local keep = (own ~= nil and BridgeWeapon.body == b) and own.item or nil
        local gunKeep = nil
        if BridgeGunfight ~= nil and BridgeGunfight.attached ~= nil and BridgeGunfight.attached.item ~= nil then
            if BridgeGunfight.body == nil or BridgeGunfight.body == b then
                gunKeep = BridgeGunfight.attached.item
            end
        end
        local at = b:getAttachedItems()
        for i = at:size() - 1, 0, -1 do
            local it = at:getItemByIndex(i)
            local gear = it ~= nil and BridgeGear ~= nil and BridgeGear.isGear(b, it)
            if it ~= nil and it ~= keep and it ~= gunKeep and not gear then b:removeAttachedItem(it) end
        end
    end)
    local skin = BridgeData.skinOf(rec)
    hv:setSkinTextureName(skin)
    local animVars = BridgeData.animSetVars(BridgeData.animSetOf(rec))
    pcall(function()
        for _, name in ipairs(BridgeData.ANIM_SET_VARS) do
            local on = animVars[name] == true
            if b:getVariableBoolean(name) ~= on then b:setVariable(name, on) end
        end
    end)
    hv:setHairModel(BridgeData.hairOf(rec))
    local hc = BridgeData.hairColorOf(rec)
    hv:setHairColor(ImmutableColor.new(hc.r, hc.g, hc.b))
    pcall(function() hv:setBeardModel(BridgeData.beardOf(rec)) end)
    local bc = BridgeData.beardColorOf(rec)
    pcall(function() hv:setBeardColor(ImmutableColor.new(bc.r, bc.g, bc.b)) end)
    pcall(function() hv:setNaturalBeardColor(ImmutableColor.new(bc.r, bc.g, bc.b)) end)
    pcall(function() BridgeInventory.custom(b, rec) end)



    local muscle = BridgeData.muscleOf(rec)
    local item = BridgeData.spnccMuscle(BridgeData.genderOf(rec))
    if type(muscle) == "number" and muscle > 0 and type(item) == "string" and item ~= "" then
        pcall(function()
            local tex = BridgeData.skinIndex(rec) + (muscle == 2 and 5 or 0)
            local vis = hv:addBodyVisualFromItemType(item)
            if vis ~= nil then
                vis:setBaseTexture(tex)
                vis:setTextureChoice(tex)
            end
        end)
    end
    if BridgeVoice ~= nil and type(BridgeVoice.applyStyle) == "function" then
        pcall(BridgeVoice.applyStyle, b, BridgeData.voiceOf(rec))
    end
    pcall(diagModel, b, rec, female)
    return true
end

local function refreshPanels()



    local inv, loot = getPlayerInventory(0), getPlayerLoot(0)
    if inv == nil or loot == nil then return end
    pcall(function()
        inv:refreshBackpacks()
        loot:refreshBackpacks()
        ISInventoryPage.renderDirty = true
    end)
end






function BridgeInventory.applyWorn(b)
    local ok, err = pcall(function()
        local visuals = b:getItemVisuals()
        local frozen = BridgeInventory.frozen
        if frozen ~= nil and BridgeInventory.gestureBody == b then

            visuals:clear()
            for _, v in ipairs(frozen) do visuals:add(v) end
        else
            b:getWornItems():getItemVisuals(visuals)
        end
        BridgeInventory.visualCount = visuals:size()
    end)
    if not ok then warn("applyWorn failed: " .. tostring(err)) end

    local shown = {}
    pcall(function()
        local visuals = b:getItemVisuals()
        local worn = b:getWornItems()
        for i = 0, worn:size() - 1 do
            local item = worn:getItemByIndex(i)
            if item ~= nil and item:getVisual() ~= nil and visuals:contains(item:getVisual()) then
                shown[item:getID()] = true
            end
        end
    end)
    BridgeInventory.shownIds = shown
    if BridgeGear ~= nil then pcall(BridgeGear.sync, b) end
    if BridgeTransmog ~= nil then pcall(BridgeTransmog.sync, b) end
end

BridgeInventory.shownIds = {}










function BridgeInventory.dropFallen(b)
    local fell = {}
    local visuals = b:getItemVisuals()
    local worn = b:getWornItems()
    local inv = b:getInventory()
    for i = worn:size() - 1, 0, -1 do
        local item = worn:getItemByIndex(i)
        local id, vis, chance = nil, nil, 0
        if item ~= nil then
            id, vis = item:getID(), item:getVisual()
            if item:IsClothing() then chance = item:getChanceToFall() end
        end
        if id ~= nil and BridgeInventory.shownIds[id] and vis ~= nil and (chance or 0) > 0
            and not visuals:contains(vis) then
            local loc = nil
            pcall(function() loc = item:getBodyLocation() end)
            b:removeWornItem(item)
            local here = false
            pcall(function() here = inv:contains(item) end)
            if not here then
                local added = nil
                pcall(function() added = inv:AddItem(item) end)
                if added == nil then
                    local world = nil
                    pcall(function()
                        local sq = b:getCurrentSquare()
                        if sq ~= nil then
                            world = sq:AddWorldInventoryItem(item, ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9), 0)
                        end
                    end)
                    if world == nil then
                        if loc ~= nil then pcall(function() b:setWornItem(loc, item) end) end
                        log("dropFallen: reattached " .. tostring(item:getType()))
                    else
                        log("dropFallen: floor " .. tostring(item:getType()))
                    end
                else
                    log("dropFallen: inventory " .. tostring(item:getType()))
                end
            else
                log("dropFallen: inventory " .. tostring(item:getType()))
            end
            BridgeInventory.shownIds[id] = nil
            fell[#fell + 1] = tostring(item:getType())
        end
    end
    if #fell > 0 then
        log("dropFallen: fell off, removed from body: " .. table.concat(fell, ","))
        note("fell " .. table.concat(fell, ","))
        refreshPanels()
        pcall(function() BridgeInventory.refreeze(b) end)
    end
    return fell
end


function BridgeInventory.wornList(b)
    local names = {}
    pcall(function()
        local worn = b:getWornItems()
        for i = 0, worn:size() - 1 do
            local item = worn:getItemByIndex(i)
            if item ~= nil then names[#names + 1] = item:getType() end
        end
    end)
    return table.concat(names, ",")
end





function BridgeInventory.dropGone(b)
    local inv = b:getInventory()
    local changed = false
    local dropped = {}



    local function inBody(item)
        if item == nil then return false end
        if item:getContainer() == inv then return true end
        local p, s = b:getPrimaryHandItem(), b:getSecondaryHandItem()
        if item == p or item == s then return true end
        local attached = false
        pcall(function() attached = b:isAttachedItem(item) == true end)
        return attached
    end
    local worn = b:getWornItems()
    for i = worn:size() - 1, 0, -1 do
        local item = worn:getItemByIndex(i)
        if item ~= nil and not inBody(item) then
            local bodyVisual = false
            pcall(function()
                bodyVisual = hasTag(item, "Face") or hasTag(item, "BodyDetail") or hasTag(item, "Muscle")
                    or isMuscleItem(item) or isMakeupItem(item)
            end)
            if not bodyVisual then
                b:removeWornItem(item)
                changed = true
                dropped[#dropped + 1] = tostring(item:getType())
            end
        end
    end
    local p, s = b:getPrimaryHandItem(), b:getSecondaryHandItem()
    if p ~= nil and not inBody(p) then b:setPrimaryHandItem(nil) changed = true end
    if s ~= nil and not inBody(s) then b:setSecondaryHandItem(nil) changed = true end
    if #dropped > 0 then
        log("dropGone: worn item not in body inventory: " .. table.concat(dropped, ","))
        note("dropGone " .. table.concat(dropped, ","))
    end
    if changed then pcall(function() BridgeInventory.refreeze(b) end) end
    if changed and type(BridgeInventory.resetWornBags) == "function" then pcall(BridgeInventory.resetWornBags, b) end
    return changed
end




BridgeInventory.markSuffix = codes(0x20, 0x28, 0x0420, 0x0438, 0x043D, 0x29)

function BridgeInventory.mark(item)
    pcall(function()
        local name = item:getName()
        if name ~= nil and string.sub(name, -#BridgeInventory.markSuffix) ~= BridgeInventory.markSuffix then
            item:setName(name .. BridgeInventory.markSuffix)
        end
    end)
end

function BridgeInventory.markWorn(b)
    pcall(function()
        local worn = b:getWornItems()
        for i = 0, worn:size() - 1 do
            local item = worn:getItemByIndex(i)
            if item ~= nil then BridgeInventory.mark(item) end
        end
        local p = b:getPrimaryHandItem()
        if p ~= nil then BridgeInventory.mark(p) end
    end)
end




function BridgeInventory.isMarked(z)
    local found = false
    pcall(function()
        local worn = z:getWornItems()
        local have = {}
        for i = 0, worn:size() - 1 do
            local item = worn:getItemByIndex(i)
            if item ~= nil then
                local name = item:getName()
                if name ~= nil and string.sub(name, -#BridgeInventory.markSuffix) == BridgeInventory.markSuffix then
                    found = true
                    return
                end
                have[item:getType()] = true
            end
        end
    end)
    return found
end



BridgeInventory.redressUntil = 0

function BridgeInventory.redress(b, force)


    if not force and BridgeInventory.modelBusy(b) then return end
    BridgeInventory.applyWorn(b)
    pcall(function() b:resetModelNextFrame() end)
    pcall(function() b:resetModel() end)
    pcall(function()
        if BridgeGunfight ~= nil and type(BridgeGunfight.syncHands) == "function" then
            BridgeGunfight.syncHands(b)
        end
    end)
    BridgeInventory.redressUntil = Bridge.time + 300
end


function BridgeInventory.modelBusy(b)
    return b ~= nil and BridgeInventory.frozen ~= nil and BridgeInventory.gestureBody == b
        and #BridgeInventory.gestures > 0
end

local function redress(b)
    BridgeInventory.redress(b)
end




























local GESTURE_ANIM = { Face = "BandageHead", Jacket = "BandageUpperBody", Pullover = "BandageUpperBody",
                       Waist = "BandageLowerBody", Legs = "BandageLeftLeg", Feet = "BandageLeftLeg" }
local GESTURE_DEFAULT = "TreatMid"
local GESTURE_TIME = { BandageLeftLeg = 96 }
local GESTURE_TIME_DEFAULT = 72
local GESTURE_NEAR = 4
local GESTURE_LEAVE = 5






local LOOT_ANIM = "LootLow"
local LOOT_BY_POS = { Low = "LootLow", High = "LootHigh" }
local LOOT_MID = "LootMid"
local function isLootAnim(a) return a == "LootLow" or a == "LootMid" or a == "LootHigh" end


local LOOT_MIN, LOOT_MAX = 36, 3600


local LOOT_NEXT = 12
local GESTURE_IDLE_BUMPS = { [""] = true, ["nil"] = true, Stand = true, ShiftWeight = true, ChewNails = true,
                             WipeBrow = true, PullAtCollar = true, WipeHead = true,
                             IdleExt01_1H = true, IdleExt02_1H = true, IdleExt03_1H = true,
                             IdleExt01_2H = true, IdleExt02_2H = true, IdleExt03_2H = true,
                             IdleExt01_Handgun = true, IdleExt02_Handgun = true, IdleExt03_Handgun = true,
                             IdleExt01_Rifle = true, IdleExt02_Rifle = true, IdleExt03_Rifle = true }
local GESTURE_SIT_BUMPS = { SitChair = true, SitChairDown = true, SitChairUp = true, SitChairSleep = true }
local GESTURE_WAIT_MAX = 5400
local GESTURE_SETTLE = 20
local GESTURE_WAIT_FAR = 15

local GESTURE_NO_WAIT = { fight = true, pose = true, mourning = true, ["check failed"] = true, sitting = true }

local GESTURE_WAIT_CUT = { pose = true, mourning = true, ["check failed"] = true }


BridgeInventory.gestures = BridgeInventory.gestures or {}
BridgeInventory.frozen = BridgeInventory.frozen
BridgeInventory.gestureBody = BridgeInventory.gestureBody
BridgeInventory.gestureAt = BridgeInventory.gestureAt
BridgeInventory.gestureSeen = BridgeInventory.gestureSeen
BridgeInventory.gestureWaitSince = BridgeInventory.gestureWaitSince
BridgeInventory.gestureWaitWhy = BridgeInventory.gestureWaitWhy

local function gestureAnimFor(item)
    local group = nil
    pcall(function()
        local loc = nil
        if item:IsClothing() then loc = item:getBodyLocation() end
        if loc == nil or loc == "" then loc = item:canBeEquipped() end
        if loc ~= nil and loc ~= "" and WearClothingAnimations ~= nil then group = WearClothingAnimations[loc] end
    end)
    return GESTURE_ANIM[group or ""] or GESTURE_DEFAULT
end
BridgeInventory.gestureAnimFor = gestureAnimFor

local function isGestureAnim(bump)
    if bump == GESTURE_DEFAULT or isLootAnim(bump) then return true end
    for _, a in pairs(GESTURE_ANIM) do if a == bump then return true end end
    return false
end


local function modelVisuals(b)
    local out = {}
    pcall(function()
        local v = b:getItemVisuals()
        for i = 0, v:size() - 1 do out[#out + 1] = v:get(i) end
    end)
    return out
end

local function wornVisuals(b)
    local out = {}
    pcall(function()
        local worn = b:getWornItems()
        for i = 0, worn:size() - 1 do
            local item = worn:getItemByIndex(i)
            if item ~= nil and item:getVisual() ~= nil then
                local v = item:getVisual()

                pcall(function() v:setInventoryItem(item) end)
                out[#out + 1] = v
            end
        end
    end)
    return out
end

local function playerNear(b, limit)
    local near = false
    pcall(function()
        local red = BridgeData.owner()
        if red == nil or red:getVehicle() ~= nil then return end
        local dx, dy = b:getX() - red:getX(), b:getY() - red:getY()
        near = dx * dx + dy * dy <= limit * limit and math.abs(b:getZ() - red:getZ()) < 1
    end)
    return near
end



local function startBlocker(b, stuck)
    local why = "check failed"
    pcall(function()


        if BridgeFight ~= nil and (BridgeFight.target ~= nil or BridgeFight.state == "swing") then why = "fight" return end
        if Bridge.mourning ~= nil then why = "mourning" return end
        if Bridge.pose ~= nil then why = "pose" return end
        if not stuck and BridgeMove ~= nil and (BridgeMove.pathing or BridgeMove.moving or BridgeMove.steering) then why = "moving" return end


        if BridgeWeapon ~= nil and BridgeWeapon.redWalking ~= nil and BridgeWeapon.redWalking()
            and not BridgeInventory.transferPending(b) then why = "player walking" return end
        if BridgeHeal ~= nil and (BridgeHeal.active or BridgeHeal.current ~= nil) then why = "healing" return end
        if BridgeWash ~= nil and BridgeWash.busy ~= nil and BridgeWash.busy() then why = "washing" return end
        if BridgeWeapon ~= nil and BridgeWeapon.busy ~= nil and BridgeWeapon.busy() then why = "weapon move" return end
        local asn = tostring(b:getActionStateName())
        local walking = asn == "walktoward" or asn == "pathfind"
        if walking and not stuck then why = "moving" return end
        if asn ~= "idle" and asn ~= "bumped" and not walking then why = "state " .. asn return end
        local bump = tostring(b:getBumpType())
        if BridgeWeapon ~= nil and BridgeWeapon.isWalkBump ~= nil and BridgeWeapon.isWalkBump(bump) then

            why = (not stuck) and "moving" or nil
            return
        end

        if GESTURE_SIT_BUMPS[bump] then why = "sitting" return end
        if not GESTURE_IDLE_BUMPS[bump] and not isGestureAnim(bump) then why = "bump " .. bump return end
        why = nil
    end)
    return why
end

function BridgeInventory.sittingBump(b)
    if b == nil then return false end
    local bump = ""
    pcall(function() bump = tostring(b:getBumpType()) end)
    return GESTURE_SIT_BUMPS[bump] == true
end

function BridgeInventory.seated(b)
    if b == nil then return false end
    if Bridge ~= nil and Bridge.pose ~= nil then return true end
    return BridgeInventory.sittingBump(b)
end






local function nearFor(act)
    if act ~= nil and act.bridgeOwn then return GESTURE_LEAVE end
    return GESTURE_NEAR
end




function BridgeInventory.canGesture(b, act)
    if b == nil or Bridge.kind ~= "zombie" then return false, "no body", false end
    if Bridge.hiddenSince ~= nil then return false, "body hidden", false end



    local remote = false
    if Bridge.mp then pcall(function() remote = b:isRemoteZombie() end) end
    if remote then return false, "remote body", false end
    if BridgeInventory.gestureBody == b and #BridgeInventory.gestures > 0 then return true end
    local why = startBlocker(b)
    if why ~= nil then return false, why, not GESTURE_NO_WAIT[why] end
    if not playerNear(b, nearFor(act)) then return false, "player far", false end
    return true
end


function BridgeInventory.gestureRunning()
    return #BridgeInventory.gestures > 0 and BridgeInventory.gestureAt ~= nil
end


local function waitGesture(b, why)
    BridgeInventory.gestureAt = nil
    BridgeInventory.gestureSeen = Bridge.zombieTicks
    BridgeInventory.gestureWaitSince = Bridge.time
    BridgeInventory.gestureWaitWhy = why
    local g = BridgeInventory.gestures[1]
    log(string.format("gesture waits: %s for %s", tostring(why), tostring(g and g.what)))
end

local function startGesture(b)
    local g = BridgeInventory.gestures[1]
    if g == nil then return end
    BridgeInventory.gestureAt = Bridge.time
    BridgeInventory.gestureSeen = Bridge.zombieTicks
    pcall(function() if BridgeMove ~= nil and BridgeMove.onPath() then BridgeMove.stopPath(b) end end)
    pcall(function() b:setBumpType(g.anim) end)
end


function BridgeInventory.gestureFlush(b, why)
    local had = #BridgeInventory.gestures > 0 or BridgeInventory.frozen ~= nil
    local body0 = BridgeInventory.gestureBody
    for _, g in ipairs(BridgeInventory.gestures) do
        if g.item ~= nil and g.action == nil then pcall(function() g.item:setJobDelta(0) end) end
    end
    BridgeInventory.gestures = {}
    BridgeInventory.frozen = nil
    BridgeInventory.gestureAt = nil
    BridgeInventory.gestureWaitSince = nil
    BridgeInventory.gestureWaitWhy = nil
    BridgeInventory.gestureMovingSince = nil
    BridgeInventory.gestureFreeSince = nil
    if not had then return end
    if why ~= nil then log("gesture cut: " .. tostring(why)) end
    BridgeInventory.gestureLog = nil
    local target = b or body0
    if target ~= nil and target == body0 then
        pcall(function() if isGestureAnim(tostring(target:getBumpType())) then target:setBumpType("") end end)
        pcall(function() BridgeInventory.dropGone(target) end)
        BridgeInventory.redress(target, true)
    end
end



function BridgeInventory.gestureWaitingFor(act)
    for i, g in ipairs(BridgeInventory.gestures) do

        if g.action == act then return i > 1 or BridgeInventory.gestureAt == nil end
    end
    return false
end


function BridgeInventory.gestureReset()
    if BridgeQueue ~= nil then pcall(BridgeQueue.clear, "new body") end
    local gb = BridgeInventory.gestureBody
    if gb ~= nil then
        pcall(function()
            if isGestureAnim(tostring(gb:getBumpType())) then gb:setBumpType("") end
        end)
    end
    BridgeInventory.gestures = {}
    BridgeInventory.frozen = nil
    BridgeInventory.gestureAt = nil
    BridgeInventory.gestureBody = nil
    BridgeInventory.gestureWaitSince = nil
    BridgeInventory.gestureWaitWhy = nil
    BridgeInventory.gestureMovingSince = nil
    BridgeInventory.gestureFreeSince = nil
end






local function keepable(b, list)
    local out = {}
    for _, v in ipairs(list or {}) do
        local keep = true
        pcall(function()
            local item = v:getInventoryItem()
            if item == nil or b:isEquippedClothing(item) then return end
            if item:IsClothing() and (item:getChanceToFall() or 0) > 0 then keep = false end
        end)
        if keep then out[#out + 1] = v end
    end
    return out
end




function BridgeInventory.refreeze(b)
    if BridgeInventory.frozen == nil or BridgeInventory.gestureBody ~= b then return end
    local before = #BridgeInventory.frozen
    BridgeInventory.frozen = keepable(b, BridgeInventory.frozen)
    for _, g in ipairs(BridgeInventory.gestures) do
        if g.after ~= nil then g.after = keepable(b, g.after) end
    end
    if #BridgeInventory.frozen ~= before then BridgeInventory.rebuild(b) end
end






function BridgeInventory.afterChange(b, item, pre, kind)
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
    if type(BridgeInventory.resetWornBags) == "function" then pcall(BridgeInventory.resetWornBags, b) end
    local can, why, wait = BridgeInventory.canGesture(b)
    if not can and not wait then
        if #BridgeInventory.gestures > 0 then BridgeInventory.gestureFlush(b, "cannot gesture now") end
        pcall(function() log("gesture skipped for " .. item:getType() .. ": " .. tostring(why)) end)
        redress(b)
        return false
    end
    local fresh = BridgeInventory.frozen == nil
    if fresh then BridgeInventory.frozen = pre or modelVisuals(b) end
    BridgeInventory.gestureBody = b
    local anim = gestureAnimFor(item)
    local job = nil
    pcall(function()
        job = getText(kind == "unwear" and "ContextMenu_Unequip" or "ContextMenu_Wear") .. " " .. item:getName()
    end)
    table.insert(BridgeInventory.gestures, { anim = anim, dur = GESTURE_TIME[anim] or GESTURE_TIME_DEFAULT, after = wornVisuals(b),
                                             what = tostring(item:getType()), item = item, job = job })

    local before = #BridgeInventory.frozen
    BridgeInventory.frozen = keepable(b, BridgeInventory.frozen)
    for _, g in ipairs(BridgeInventory.gestures) do g.after = keepable(b, g.after) end
    log(string.format("gesture queued: %s for %s (%d in queue)", anim, tostring(item:getType()), #BridgeInventory.gestures))
    if #BridgeInventory.gestures == 1 then
        if can then startGesture(b) else waitGesture(b, why) end
    end

    if #BridgeInventory.frozen ~= before then BridgeInventory.rebuild(b) end
    return true
end


function BridgeInventory.rebuild(b)
    BridgeInventory.applyWorn(b)
    pcall(function() b:resetModelNextFrame() end)
    pcall(function() b:resetModel() end)
end


function BridgeInventory.queuedActions()
    local out = {}
    pcall(function()
        local q = ISTimedActionQueue.getTimedActionQueue(getSpecificPlayer(0))
        for _, a in ipairs(q.queue or {}) do out[#out + 1] = a end
    end)
    if BridgeQueue ~= nil then
        for _, a in ipairs(BridgeQueue.jobs or {}) do out[#out + 1] = a end
    end
    return out
end


function BridgeInventory.actionQueued(act)
    for _, a in ipairs(BridgeInventory.queuedActions()) do
        if a == act then return true end
    end
    return false
end


local htbAt, htbVal = nil, false

function BridgeInventory.herTransferBusy()
    local tick = Bridge.tick or 0
    if htbAt == tick then return htbVal end
    local busy = false
    pcall(function()
        local b = body()
        if b == nil then return end
        local q = ISTimedActionQueue.getTimedActionQueue(getSpecificPlayer(0))
        for _, a in ipairs(q.queue or {}) do
            local src = a.srcContainer
            local dest = a.destContainer or a.finalDest
            if (src ~= nil and BridgeInventory.inBody(src))
                or (dest ~= nil and BridgeInventory.inBody(dest)) then
                busy = true
                return
            end
            local item = a.item
            if item ~= nil and type(item) == "userdata" and instanceof(item, "InventoryItem") then
                local c = item:getContainer()
                if c ~= nil and BridgeInventory.inBody(c) then
                    busy = true
                    return
                end
            end
        end
    end)
    htbAt, htbVal = tick, busy
    return busy
end






function BridgeInventory.floorToHer(act)
    return BridgeInventory.herAnimFor(act) ~= nil
end



function BridgeInventory.lootAnimFor(cont)
    local pos = nil
    pcall(function() pos = cont:getContainerPosition() end)
    pcall(function() if cont:getType() == "freezer" and cont:getFreezerPosition() then pos = cont:getFreezerPosition() end end)
    pcall(function() if cont:getType() == "floor" or instanceof(cont:getParent(), "IsoDeadBody") then pos = "Low" end end)
    pcall(function()
        local holder = cont:getContainingItem()
        if holder ~= nil and holder:getWorldItem() ~= nil then pos = "Low" end
    end)
    return LOOT_BY_POS[tostring(pos)] or LOOT_MID
end


local function isWorld(c, red)
    if c == nil or BridgeInventory.inBody(c) then return false end




    local his = false
    if red ~= nil then
        pcall(function()
            if type(c.getOutermostContainer) == "function" and type(red.getInventory) == "function" then
                local outer = c:getOutermostContainer()
                his = outer ~= nil and outer == red:getInventory()
            end
        end)
    end
    return not his
end











function BridgeInventory.herAnimFor(act)
    if act == nil or act.srcContainer == nil then return nil end

    if act.bridgeHerLoot then return type(act.bridgeHerLoot) == "string" and act.bridgeHerLoot or LOOT_ANIM end
    local red = act.character
    if isWorld(act.srcContainer, red) then
        if act.bridgeRelay ~= nil or BridgeInventory.inBody(act.destContainer) then
            return BridgeInventory.lootAnimFor(act.srcContainer)
        end
        return nil
    end
    if not BridgeInventory.inBody(act.srcContainer) then return nil end
    local b = body()
    local worn = false
    pcall(function() worn = b ~= nil and b:isEquippedClothing(act.item) end)
    if worn then return gestureAnimFor(act.item) end

    if isWorld(act.finalDest, red) then return BridgeInventory.lootAnimFor(act.finalDest) end
    if isWorld(act.destContainer, red) then return BridgeInventory.lootAnimFor(act.destContainer) end
    if BridgeInventory.inBody(act.destContainer) then return LOOT_MID end
    return nil
end




local function lootSpot(act, b)
    local spot = nil
    pcall(function()
        local wi = act.item:getWorldItem()
        if wi ~= nil then
            local sq = wi:getSquare()
            spot = { sq:getX() + 0.5, sq:getY() + 0.5 }
        end
    end)
    if spot ~= nil then return spot end
    local red = act.character
    local c = nil


    local list = { act.srcContainer, act.finalDest, act.destContainer }
    for i = 1, 3 do
        if c == nil and list[i] ~= nil and isWorld(list[i], red) then c = list[i] end
    end
    if c == nil then return nil end
    pcall(function()
        if c:getType() == "floor" then


            if isClient() and not act.bridgeDrop then spot = { red:getX(), red:getY() } end
            return
        end
        local p = c:getParent()
        if p ~= nil then
            spot = { p:getX() + ((instanceof(p, "IsoObject") and not instanceof(p, "IsoMovingObject")) and 0.5 or 0),
                     p:getY() + ((instanceof(p, "IsoObject") and not instanceof(p, "IsoMovingObject")) and 0.5 or 0) }



            pcall(function()
                local v = Vector2.new()
                if instanceof(p, "BaseVehicle") then
                    if b == nil then return end
                    p:getFacingPosition(b, v)
                else
                    local o = p
                    if b ~= nil and o:hasSpriteGrid() then o = o:getClosestSpriteGridObject(b:getX(), b:getY()) or o end
                    o:getFacingPosition(v)
                end
                spot = { v:getX(), v:getY() }
            end)
            return
        end
        local sq = c:getSourceGrid()
        if sq ~= nil then spot = { sq:getX() + 0.5, sq:getY() + 0.5 } end
    end)
    return spot
end



function BridgeInventory.lootFor(act, anim)
    local b = body()
    if b == nil then return false end
    if BridgeGunfight ~= nil and type(BridgeGunfight.interruptReload) == "function" then
        pcall(BridgeGunfight.interruptReload, b, "inventory transfer")
    end
    anim = anim or LOOT_ANIM
    if BridgeInventory.seated(b) then
        if type(act) == "table" then act.bridgeSeated = true end
        local seatedWhat = "?"
        pcall(function() seatedWhat = tostring(act.item:getType()) end)
        log(string.format("gesture skipped (seated): transfer %s runs without a gesture", seatedWhat))
        return true
    end
    for _, g in ipairs(BridgeInventory.gestures) do

        if g.action == act then return true end
    end






    local last = BridgeInventory.gestures[1]
    if #BridgeInventory.gestures == 1 and last.action ~= nil and last.anim == anim and isLootAnim(anim)
        and BridgeInventory.gestureAt ~= nil and BridgeInventory.gestureBody == b
        and not BridgeInventory.actionQueued(last.action) then
        local what = "?"
        pcall(function() what = tostring(act.item:getType()) end)
        last.action = act
        last.what = "transfer " .. what
        last.after = wornVisuals(b)
        last.goneAt = nil
        local face = lootSpot(act, b)
        if face ~= nil then
            last.face = face
            pcall(function() b:faceLocationF(face[1], face[2]) end)
        end

        BridgeInventory.gestureAt = Bridge.time - LOOT_MIN
        log(string.format("gesture goes on: %s for transfer %s", anim, what))
        return true
    end
    local can, why, wait = BridgeInventory.canGesture(b, act)
    if not can and not wait then
        if act ~= nil and why == "player far"
            and (act.bridgeDepositTask == true or act.bridgeWithdrawTask == true) then
            log("task gesture skipped: player far (transfer runs)")
            return true
        end
        log("loot gesture skipped: " .. tostring(why))
        return false
    end
    if BridgeInventory.frozen == nil then BridgeInventory.frozen = modelVisuals(b) end
    BridgeInventory.gestureBody = b
    local face, what = nil, "?"
    pcall(function() what = tostring(act.item:getType()) end)

    if isLootAnim(anim) then face = lootSpot(act, b) end
    table.insert(BridgeInventory.gestures, { anim = anim, dur = LOOT_MAX, action = act, after = wornVisuals(b),
                                             what = "transfer " .. what, face = face })
    log(string.format("gesture queued: %s for transfer %s (%d in queue)", anim, what, #BridgeInventory.gestures))
    if #BridgeInventory.gestures == 1 then
        if can then
            startGesture(b)
            if face ~= nil then pcall(function() b:faceLocationF(face[1], face[2]) end) end
        else
            waitGesture(b, why)
        end
    end
    return true
end



function BridgeInventory.gestureGuard(body)
    if #BridgeInventory.gestures == 0 and BridgeInventory.frozen == nil then return end
    if body ~= BridgeInventory.gestureBody then
        BridgeInventory.gestureFlush(body, "new body")
        BridgeInventory.gestureReset()
        return
    end
    if (BridgeInventory.gestureSeen or -1) < Bridge.zombieTicks - 1 then


        if BridgeInventory.gestureAt == nil and #BridgeInventory.gestures > 0 and Bridge.hiddenSince == nil
            and Bridge.time - (BridgeInventory.gestureWaitSince or Bridge.time) < GESTURE_WAIT_MAX then
            return
        end
        BridgeInventory.gestureFlush(body, "taken over")
    end
end


local function waitTick(body, g)


    if g.action ~= nil and not isLootAnim(g.anim) and not BridgeInventory.actionQueued(g.action) then
        g.action = nil
        g.dur = GESTURE_TIME[g.anim] or GESTURE_TIME_DEFAULT
        log("transfer ended before she stopped, gesture stays timed: " .. tostring(g.what))
    end

    if g.action ~= nil and not BridgeInventory.actionQueued(g.action) then
        table.remove(BridgeInventory.gestures, 1)
        log("gesture dropped, transfer ended before she stopped: " .. tostring(g.what))
        if #BridgeInventory.gestures == 0 then
            BridgeInventory.gestureFlush(body, nil)
            return false
        end

        local changed = #g.after ~= #(BridgeInventory.frozen or {})
        BridgeInventory.frozen = g.after
        if changed then BridgeInventory.rebuild(body) end
        g = BridgeInventory.gestures[1]
    end
    local why = startBlocker(body)

    if why == "moving" then
        BridgeInventory.gestureMovingSince = BridgeInventory.gestureMovingSince or Bridge.time
    else
        BridgeInventory.gestureMovingSince = nil
    end
    if why == "moving" and BridgeWeapon ~= nil and BridgeWeapon.stuckWalking ~= nil
        and BridgeWeapon.stuckWalking(body, BridgeInventory.gestureMovingSince) then
        why = startBlocker(body, true)
        if why == nil then log("walking flags, but standing still: gesture anyway") end
    end
    if why == nil and not playerNear(body, nearFor(g.action)) then
        if not (g.action ~= nil and (g.action.bridgeDepositTask == true or g.action.bridgeWithdrawTask == true)) then
            why = "player far"
        end
    end
    if why ~= nil then
        if GESTURE_WAIT_CUT[why] then
            BridgeInventory.gestureFlush(body, "wait: " .. why)
            return false
        end
        if Bridge.time - (BridgeInventory.gestureWaitSince or Bridge.time) >= GESTURE_WAIT_MAX then
            BridgeInventory.gestureFlush(body, "waited too long: " .. why)
            return false
        end
        if why ~= BridgeInventory.gestureWaitWhy then
            BridgeInventory.gestureWaitWhy = why
            log("gesture waits: " .. why .. " for " .. tostring(g.what))
        end
        BridgeInventory.gestureFreeSince = nil
        return false
    end


    BridgeInventory.gestureFreeSince = BridgeInventory.gestureFreeSince or Bridge.time
    if Bridge.time - BridgeInventory.gestureFreeSince < GESTURE_SETTLE then return false end
    log(string.format("gesture starts after %.1f s wait: %s for %s", (Bridge.time - (BridgeInventory.gestureWaitSince or Bridge.time)) / 60,
        g.anim, tostring(g.what)))
    BridgeInventory.gestureWaitSince = nil
    BridgeInventory.gestureWaitWhy = nil
    BridgeInventory.gestureMovingSince = nil
    BridgeInventory.gestureFreeSince = nil
    startGesture(body)
    if g.face ~= nil then pcall(function() body:faceLocationF(g.face[1], g.face[2]) end) end
    return true
end


function BridgeInventory.gestureTick(body)
    local g = BridgeInventory.gestures[1]
    if g == nil then return false end
    if body ~= BridgeInventory.gestureBody then
        BridgeInventory.gestureFlush(body, "new body")
        return false
    end
    if BridgeInventory.gestureAt ~= nil then
        if not playerNear(body, GESTURE_LEAVE) then
            BridgeInventory.gestureFlush(body, "player left")
            return false
        end
    else


        local reach = false
        pcall(function()
            local red = BridgeData.owner()
            if red == nil or red:getVehicle() ~= nil then return end
            local dx, dy = body:getX() - red:getX(), body:getY() - red:getY()
            reach = dx * dx + dy * dy <= GESTURE_WAIT_FAR * GESTURE_WAIT_FAR
        end)
        if not reach then
            BridgeInventory.gestureFlush(body, "player left")
            return false
        end
    end
    BridgeInventory.gestureSeen = Bridge.zombieTicks

    if BridgeInventory.gestureAt == nil then
        if not waitTick(body, g) then return false end
        g = BridgeInventory.gestures[1]
    end
    pcall(function() if BridgeMove ~= nil and BridgeMove.onPath() then BridgeMove.stopPath(body) end end)
    if g.face ~= nil and Bridge.zombieTicks % 10 == 0 then
        pcall(function() body:faceLocationF(g.face[1], g.face[2]) end)
    end
    pcall(function() if tostring(body:getBumpType()) ~= g.anim then body:setBumpType(g.anim) end end)
    local age = Bridge.time - (BridgeInventory.gestureAt or Bridge.time)

    if BridgeInventory.gestureLog == nil and age >= (g.action ~= nil and LOOT_MIN or g.dur) / 2 then
        BridgeInventory.gestureLog = {}
        pcall(function()
            BridgeInventory.gestureLog.asn = tostring(body:getActionStateName())
            BridgeInventory.gestureLog.bump = tostring(body:getBumpType())
        end)
    end
    local done
    if g.action ~= nil then
        local queued = BridgeInventory.actionQueued(g.action)
        if queued then g.goneAt = nil elseif g.goneAt == nil then g.goneAt = Bridge.time end


        local nextSoon = false
        if not queued and isLootAnim(g.anim) and #BridgeInventory.gestures == 1 and BridgeQueue ~= nil then
            local n = BridgeQueue.jobs[1]
            nextSoon = n ~= nil and not (type(n.action) == "table" and n.action.started == true)
                and Bridge.time - g.goneAt < LOOT_NEXT
        end
        done = age >= LOOT_MAX or (age >= LOOT_MIN and not queued and not nextSoon)
    else
        done = age >= g.dur

        if g.item ~= nil and not done then
            pcall(function()
                if g.job ~= nil then g.item:setJobType(g.job) end
                g.item:setJobDelta(math.max(0.01, math.min(1, age / g.dur)))
            end)
        end
    end
    if not done then return true end
    if g.item ~= nil and g.action == nil then pcall(function() g.item:setJobDelta(0) end) end
    table.remove(BridgeInventory.gestures, 1)
    if BridgeInventory.gestureLog then
        log(string.format("gesture done: %s for %s, state %s bump %s", g.anim, tostring(g.what), tostring(BridgeInventory.gestureLog.asn),
            tostring(BridgeInventory.gestureLog.bump)))
    end
    BridgeInventory.gestureLog = nil
    if #BridgeInventory.gestures > 0 then

        BridgeInventory.frozen = g.after

        local why = startBlocker(body)
        if why == nil and not playerNear(body, nearFor(BridgeInventory.gestures[1].action)) then
            local nextAct = BridgeInventory.gestures[1].action
            if not (nextAct ~= nil and (nextAct.bridgeDepositTask == true or nextAct.bridgeWithdrawTask == true)) then
                why = "player far"
            end
        end
        if why ~= nil and not GESTURE_WAIT_CUT[why] then
            BridgeInventory.rebuild(body)
            pcall(function() if isGestureAnim(tostring(body:getBumpType())) then body:setBumpType("") end end)
            waitGesture(body, why)
            return false
        end
        startGesture(body)
        BridgeInventory.rebuild(body)
        return true
    end
    BridgeInventory.frozen = nil
    BridgeInventory.gestureAt = nil


    pcall(function() BridgeInventory.dropGone(body) end)
    BridgeInventory.redress(body, true)
    pcall(function() body:setBumpType("") end)
    return false
end



BridgeInventory.lastLog = ""
BridgeInventory.added = 0


local function logOnce(text)
    if text ~= BridgeInventory.lastLog then
        BridgeInventory.lastLog = text
        log(text)
    end
end
local function warnOnce(text)
    if text ~= BridgeInventory.lastWarn then
        BridgeInventory.lastWarn = text
        warn(text)
    end
end


local wornBagBody, wornBagAt, wornBagList = nil, -1, nil

function BridgeInventory.resetWornBags(b)
    if b == nil or wornBagBody == b then
        wornBagBody, wornBagAt, wornBagList = nil, -1, nil
        BridgeInventory.wornBagGen = (BridgeInventory.wornBagGen or 0) + 1
    end
end

function BridgeInventory.wornBags(b)
    local now = Bridge ~= nil and tonumber(Bridge.time) or nil
    now = now or 0
    local ttl = 30
    if BridgePerf ~= nil and type(BridgePerf.age) == "function" then ttl = BridgePerf.age("wornBags", 30) end
    if b ~= nil and wornBagBody == b and wornBagList ~= nil and now - wornBagAt < ttl then
        return wornBagList
    end
    local bags = {}
    pcall(function()
        local items = b:getInventory():getItems()
        for i = 0, items:size() - 1 do
            local item = items:get(i)
            if item ~= nil and item:IsInventoryContainer() and b:isEquippedClothing(item) then
                bags[#bags + 1] = item
            end
        end
    end)
    wornBagBody, wornBagAt, wornBagList = b, now, bags
    return bags
end




BridgeInventory.lastNote = BridgeInventory.lastNote or nil
function BridgeInventory.note(text)
    if BridgeInventory.lastNote == text then return end
    BridgeInventory.lastNote = text
    if Bridge ~= nil and Bridge.verbose then print("[BridgeInventory] " .. tostring(text)) end
end

function BridgeInventory.addButton(page)
    if page == nil or page.onCharacter then return end

    if page.player ~= nil and page.player ~= 0 then return end
    local b = body()
    if b == nil then BridgeInventory.shown = false BridgeInventory.note("hidden: no body") return end
    local red = getSpecificPlayer(page.player or 0)
    if red == nil then BridgeInventory.note("hidden: no player"); return end


    local veh = nil
    pcall(function() veh = red:getVehicle() end)
    local parkedHere = false
    if BridgeParked ~= nil and BridgeParked.active then
        pcall(function() parkedHere = BridgeParked.inSameCar() == true end)
    end
    local carState = "idle"
    pcall(function() if BridgeCar ~= nil and BridgeCar.state ~= nil then carState = BridgeCar.state end end)
    if not parkedHere and (veh ~= nil or carState == "going") then
        BridgeInventory.shown = false
        BridgeInventory.note("hidden: not in the car yet (player vehicle=" .. tostring(veh ~= nil)
            .. ", carState=" .. tostring(carState) .. ")")
        return
    end
    local dx, dy = b:getX() - red:getX(), b:getY() - red:getY()
    local d = math.sqrt(dx * dx + dy * dy)



    local bags = BridgeInventory.wornBags(b)
    local open = false
    pcall(function()
        local inv = b:getInventory()
        if page.inventory == inv then open = true end
        for _, bag in ipairs(bags) do
            if page.inventory == bag:getInventory() then open = true end
        end
    end)
    local limit = BridgeInventory.reach
    if BridgeInventory.shown then limit = open and BridgeInventory.keepOpen or BridgeInventory.keep end
    if d > limit or math.abs(b:getZ() - red:getZ()) >= 1 then
        BridgeInventory.shown = false
        BridgeInventory.note("hidden: too far")
        return
    end
    BridgeInventory.shown = true
    local function has(container)
        for _, btn in ipairs(page.backpacks or {}) do
            if btn.inventory == container then return true end
        end
        return false
    end
    local ok, err = pcall(function()
        local inv = b:getInventory()
        local name = companionName()
        pcall(function()
            if inv:getCustomName() ~= name then inv:setCustomName(name) end
        end)
        if not has(inv) then
            inv:setExplored(true)
            local icon = getTexture("media/ui/Icon_InventoryBasic.png")
            local button = page:addContainerButton(inv, icon, name, name)



            local bcap = nil
            pcall(function() bcap = inv:getEffectiveCapacity(red) end)
            if type(bcap) ~= "number" or bcap <= 0 then bcap = BridgeInventory.herCapacity() end
            button.capacity = bcap
        end
        for _, bag in ipairs(bags) do
            local bagInv = bag:getInventory()
            if not has(bagInv) then
                bagInv:setExplored(true)
                local button = page:addContainerButton(bagInv, bag:getTex(), bag:getName(), bag:getName())
                pcall(function()
                    local vis = bag:getVisual()
                    local ci = bag:getClothingItem()
                    local tint = (vis ~= nil and ci ~= nil) and vis:getTint(ci) or nil
                    if tint ~= nil then button:setTextureRGBA(tint:getRedFloat(), tint:getGreenFloat(), tint:getBlueFloat(), 1.0) end
                end)
            end
        end
    end)
    if ok then
        BridgeInventory.added = BridgeInventory.added + 1
        BridgeInventory.note("shown: her inventory button added")
    else
        warnOnce("addContainerButton failed: " .. tostring(err))
    end
end

local function guardClickClass(class)
    if type(class) ~= "table" or rawget(class, "bridgeClickGuard") then return end
    if type(class.onBackpackClick) ~= "function" then return end
    class.bridgeClickGuard = true
    local click = class.onBackpackClick
    class.onBackpackClick = function(self, button, ...)
        local release = self.bridgeClickRelease
        if release ~= nil then
            if release.handled then return end
            release.handled = true
        end
        return click(self, button, ...)
    end
end

local function bindOneClick(page, button)
    if page == nil or button == nil then return end
    guardClickClass(getmetatable(page) or page)
    button.onclick = function(owner, target, ...)
        return owner:onBackpackClick(target, ...)
    end
    if button.bridgeOneClickWrapper == button.onMouseUp then return end
    local handler = button.onMouseUp
    local wrapped = function(self, x, y)
        local p = self.parent and self.parent.parent
        if p == nil or p.bridgeClickRelease ~= nil then
            return handler(self, x, y)
        end
        p.bridgeClickRelease = { handled = false }
        local ok, result = pcall(handler, self, x, y)
        p.bridgeClickRelease = nil
        if not ok then error(result) end
        return result
    end
    button.bridgeOneClickWrapper = wrapped
    button.onMouseUp = wrapped
end

function BridgeInventory.bindOneClick(page)
    if page == nil or page.onCharacter then return end
    for _, button in ipairs(page.backpacks or {}) do
        bindOneClick(page, button)
    end
end

function BridgeInventory.onRefresh(page, stage)
    if stage ~= "buttonsAdded" then return end
    if BridgeInventory.twfActive() then return end
    BridgeInventory.addButton(page)
    if BridgeParked ~= nil then pcall(BridgeParked.addButtons, page) end
    pcall(BridgeInventory.bindOneClick, page)
end

function BridgeInventory.onRefreshLate(page, stage)
    if stage ~= "buttonsAdded" then return end
    BridgeInventory.addButton(page)
    if BridgeParked ~= nil then pcall(BridgeParked.addButtons, page) end
    pcall(BridgeInventory.bindOneClick, page)
end







function BridgeInventory.withoutHers(list)
    if list == nil then return list end
    local out = ArrayList.new()
    local dropped = 0
    for i = 0, list:size() - 1 do
        local c = list:get(i)
        if BridgeInventory.isHers(c) then dropped = dropped + 1 else out:add(c) end
    end
    if dropped > 0 then BridgeInventory.craftDropped = (BridgeInventory.craftDropped or 0) + dropped end
    return out
end

if ISInventoryPaneContextMenu ~= nil and ISInventoryPaneContextMenu.getContainers ~= nil and not ISInventoryPaneContextMenu.bridgeWrapped then
    local originalGetContainers = ISInventoryPaneContextMenu.getContainers
    ISInventoryPaneContextMenu.getContainers = function(character, ...)
        local list = originalGetContainers(character, ...)
        local ok, res = pcall(BridgeInventory.withoutHers, list)
        if ok and res ~= nil then return res end
        return list
    end
    ISInventoryPaneContextMenu.bridgeWrapped = true
    log("getContainers wrapped: her containers stay out of crafting")
end


if ISInventoryPage ~= nil and ISInventoryPage.refreshBackpacks ~= nil and not ISInventoryPage.bridgeWrapped then
    local original = ISInventoryPage.refreshBackpacks
    ISInventoryPage.refreshBackpacks = function(self, ...)
        original(self, ...)
        pcall(function() BridgeInventory.addButton(self) end)
        if BridgeParked ~= nil then pcall(BridgeParked.addButtons, self) end
        pcall(function() BridgeInventory.bindOneClick(self) end)
    end
    ISInventoryPage.bridgeWrapped = true
    log("refreshBackpacks wrapped")
end


function BridgeInventory.isHers(container)
    if BridgeParked ~= nil and BridgeParked.isParked(container) then return true end
    local b = body()
    if b == nil or container == nil then return false end
    if container == b:getInventory() then return true end
    for _, bag in ipairs(BridgeInventory.wornBags(b)) do
        if container == bag:getInventory() then return true end
    end
    return false
end


function BridgeInventory.withoutHerButtons(playerNum, fn, ...)
    local loot = getPlayerLoot and getPlayerLoot(playerNum) or nil
    local list = loot and loot.backpacks or nil
    if type(list) ~= "table" then return fn(...) end
    local kept, hid = {}, false
    for i = 1, #list do
        local btn = list[i]
        if btn ~= nil and BridgeInventory.isHers(btn.inventory) then hid = true else kept[#kept + 1] = btn end
    end
    if not hid then return fn(...) end
    loot.backpacks = kept
    local ok, a, b, c = pcall(fn, ...)
    if loot.backpacks == kept then loot.backpacks = list end
    if not ok then warn("withoutHerButtons failed: " .. tostring(a)) return end
    return a, b, c
end


function BridgeInventory.filterHers(list)
    local out = {}
    if type(list) ~= "table" then return out end
    for i = 1, #list do
        local container = list[i]
        if not BridgeInventory.isHers(container) then
            out[#out + 1] = container
        end
    end
    return out
end








local function proximityActive()
    local on = false
    pcall(function()
        local mods = getActivatedMods()
        for i = 0, mods:size() - 1 do

            if string.sub(tostring(mods:get(i)), -18) == "ProximityInventory" then on = true end
        end
    end)
    return on
end

function BridgeInventory.wrapProximity()
    if not proximityActive() then return end
    local ok, PI = pcall(require, "ProximityInventory/ProximityInventory")
    if not ok or type(PI) ~= "table" or type(PI.CanBeAdded) ~= "function" then
        log("Proximity Inventory: module not found")
        return
    end
    if PI.bridgeWrapped then return end
    local canBeAdded = PI.CanBeAdded
    PI.CanBeAdded = function(container, playerObj)
        if BridgeInventory.isHers(container) then return false end
        return canBeAdded(container, playerObj)
    end
    PI.bridgeWrapped = true
    if ISInventoryPage ~= nil and ISInventoryPage.update ~= nil and not ISInventoryPage.bridgeProxWrapped then
        local update = ISInventoryPage.update
        ISInventoryPage.update = function(self, ...)
            update(self, ...)
            if self.onCharacter or self.inventory == nil then return end
            pcall(function()
                if self.inventory:getType() ~= "proxInv" then return end
                local b = body()
                if b == nil then return end
                b:setHighlighted(self.player, false)
                b:setOutlineHighlight(self.player, false)
            end)
        end
        ISInventoryPage.bridgeProxWrapped = true
    end
    log("Proximity Inventory wrapped: her containers stay out of it")
end


BridgeInventory.bulkProxFloor = false

function BridgeInventory.wrapProxInvBulkFloorGuard()
    if type(ISLootWindowContainerControls) == "table" and type(ISLootWindowContainerControls.arrange) == "function"
        and not ISLootWindowContainerControls.bridgeBulkFloorWrapped then
        local arrange = ISLootWindowContainerControls.arrange
        ISLootWindowContainerControls.arrange = function(self, ...)
            local result = arrange(self, ...)
            local btn = self ~= nil and self.proxMoveToFloorBtn or nil
            if btn ~= nil and not btn.bridgeBulkFloorWrapped then
                local click = btn.onclick or btn.onClick
                if type(click) == "function" then
                    btn.bridgeBulkFloorWrapped = true
                    local wrapped = function(...)
                        BridgeInventory.bulkProxFloor = true
                        local ok, err = pcall(click, ...)
                        BridgeInventory.bulkProxFloor = false
                        if not ok then warn("proxInv move to floor failed: " .. tostring(err)) end
                    end
                    if btn.onclick ~= nil then btn.onclick = wrapped else btn.onClick = wrapped end
                end
            end
            return result
        end
        ISLootWindowContainerControls.bridgeBulkFloorWrapped = true
        log("proxInv bulk floor button wrapped")
    end

    if type(ISInventoryPaneContextMenu) == "table" and type(ISInventoryPaneContextMenu.onMoveItemsTo) == "function"
        and not ISInventoryPaneContextMenu.bridgeBulkFloorWrapped then
        local move = ISInventoryPaneContextMenu.onMoveItemsTo
        ISInventoryPaneContextMenu.onMoveItemsTo = function(items, dest, player, ...)
            if BridgeInventory.bulkProxFloor ~= true or type(items) ~= "table" or dest == nil then
                return move(items, dest, player, ...)
            end
            local floor = false
            pcall(function() floor = dest:getType() == "floor" end)
            if not floor then return move(items, dest, player, ...) end
            local kept = {}
            local removed = 0
            for i = 1, #items do
                local item = items[i]
                local hers = false
                if item ~= nil then
                    pcall(function() hers = BridgeInventory.isHers(item:getContainer()) == true end)
                end
                if hers then removed = removed + 1 else kept[#kept + 1] = item end
            end
            if removed > 0 and not BridgeInventory.bulkFloorLogged then
                BridgeInventory.bulkFloorLogged = true
                log("proxInv bulk floor: her containers excluded")
            end
            if #kept == 0 then return end
            return move(kept, dest, player, ...)
        end
        ISInventoryPaneContextMenu.bridgeBulkFloorWrapped = true
        log("proxInv bulk floor filter wrapped")
    end
end


function BridgeInventory.wrapProxSmartStore()
    if type(ProxSmartStore) ~= "table" or type(ProxSmartStore.distribute) ~= "function" then return end
    if BridgeInventory.proxSmartStoreWrapped then return end
    if type(ISInventoryPane) ~= "table" or type(ISInventoryPane.transferItemsByWeight) ~= "function" then return end
    if type(ISInventoryPaneContextMenu) ~= "table" or type(ISInventoryPaneContextMenu.onPutItems) ~= "function" then return end

    local transfer = ISInventoryPane.transferItemsByWeight
    ISInventoryPane.transferItemsByWeight = function(self, items, container, ...)
        local prox = false
        pcall(function() prox = container ~= nil and container:getType() == "proxInv" end)
        if prox then
            local playerNum = self ~= nil and self.player or 0
            return BridgeInventory.withoutHerButtons(playerNum, transfer, self, items, container, ...)
        end
        return transfer(self, items, container, ...)
    end

    local put = ISInventoryPaneContextMenu.onPutItems
    ISInventoryPaneContextMenu.onPutItems = function(items, player, ...)
        local playerNum = player or 0
        local prox = false
        local loot = nil
        pcall(function() loot = getPlayerLoot(playerNum) end)
        pcall(function() prox = loot ~= nil and loot.inventory ~= nil and loot.inventory:getType() == "proxInv" end)
        if prox then
            return BridgeInventory.withoutHerButtons(playerNum, put, items, player, ...)
        end
        return put(items, player, ...)
    end

    local distribute = ProxSmartStore.distribute
    ProxSmartStore.distribute = function(pane, items, ...)
        local playerNum = pane ~= nil and pane.player or 0
        return BridgeInventory.withoutHerButtons(playerNum, distribute, pane, items, ...)
    end

    BridgeInventory.proxSmartStoreWrapped = true
    log("ProxInventorySmartStore wrapped: her containers stay out of smart storage")
end


local function betterContainersActive()
    local on = false
    pcall(function()
        local mods = getActivatedMods()
        on = mods ~= nil and (mods:contains("EURY_CONTAINERS") or mods:contains("\\EURY_CONTAINERS"))
    end)
    return on
end


function BridgeInventory.wrapBetterContainers()
    if not betterContainersActive() then return end
    local ok, BC = pcall(require, "BetterContainers/Proximity")
    if not ok or type(BC) ~= "table" or type(BC.getAggregateSource) ~= "function" then
        log("Better Containers: Proximity module not found")
        return
    end
    if BC.bridgeWrapped then return end


    local getAggregateSource = BC.getAggregateSource
    BC.getAggregateSource = function(invSelf, inventory, playerObj)
        if BridgeInventory.isHers(inventory) then return nil end
        return getAggregateSource(invSelf, inventory, playerObj)
    end
    BC.bridgeWrapped = true

    local function bcAggregate(container)
        if container == nil then return false end
        local t = nil
        pcall(function() t = container:getType() end)
        return t == BC.invName or t == BC.invName_corpses
    end


    if ISInventoryPane ~= nil and type(ISInventoryPane.transferItemsByWeight) == "function"
        and not ISInventoryPane.bridgeSDWrapped then
        local innerTransfer = ISInventoryPane.transferItemsByWeight
        ISInventoryPane.transferItemsByWeight = function(self, items, container)
            if bcAggregate(container) then
                return BridgeInventory.withoutHerButtons(self.player or 0, innerTransfer, self, items, container)
            end
            return innerTransfer(self, items, container)
        end
        ISInventoryPane.bridgeSDWrapped = true
    end


    if ISInventoryPane ~= nil and type(ISInventoryPane.canPutIn) == "function"
        and not ISInventoryPane.bridgeSDCanPut then
        local innerPanePut = ISInventoryPane.canPutIn
        ISInventoryPane.canPutIn = function(self, ...)
            if bcAggregate(self.inventory) then
                return BridgeInventory.withoutHerButtons(self.player or 0, innerPanePut, self, ...)
            end
            return innerPanePut(self, ...)
        end
        ISInventoryPane.bridgeSDCanPut = true
    end


    if ISInventoryPage ~= nil and type(ISInventoryPage.canPutIn) == "function"
        and not ISInventoryPage.bridgeSDCanPut then
        local innerPagePut = ISInventoryPage.canPutIn
        ISInventoryPage.canPutIn = function(self, ...)
            local target = self.mouseOverButton and self.mouseOverButton.inventory or nil
            if bcAggregate(target) then
                return BridgeInventory.withoutHerButtons(self.player or 0, innerPagePut, self, ...)
            end
            return innerPagePut(self, ...)
        end
        ISInventoryPage.bridgeSDCanPut = true
    end


    if ISInventoryPaneDraggedItems ~= nil and type(ISInventoryPaneDraggedItems.update) == "function"
        and not ISInventoryPaneDraggedItems.bridgeSDWrapped then
        local innerDragUpdate = ISInventoryPaneDraggedItems.update
        ISInventoryPaneDraggedItems.update = function(self, ...)
            if bcAggregate(self.mouseOverContainer) then
                local pn = (self.inventoryPane and self.inventoryPane.player) or self.playerNum or 0
                return BridgeInventory.withoutHerButtons(pn, innerDragUpdate, self, ...)
            end
            return innerDragUpdate(self, ...)
        end
        ISInventoryPaneDraggedItems.bridgeSDWrapped = true
    end


    local okNested, Nested = pcall(require, "BetterContainers/Nested")
    if okNested and type(Nested) == "table" and type(Nested.addIgnoredInventoryPredicate) == "function" then
        Nested.addIgnoredInventoryPredicate("Bridge.StayWithMe", function(_, inventory)
            return BridgeInventory.isHers(inventory)
        end)
    end
    log("Better Containers wrapped: her containers stay out of proximity")
end

local function twfActive()
    local on = false
    pcall(function()
        local mods = getActivatedMods()
        if mods == nil then return end
        for i = 0, mods:size() - 1 do
            local id = tostring(mods:get(i)):lower()
            if string.find(id, "twistonfireinventory", 1, true) ~= nil
                or string.find(id, "3498294068", 1, true) ~= nil
            then on = true return end
        end
    end)
    return on
end
BridgeInventory.twfActive = twfActive


function BridgeInventory.wrapTwfSmartDeposit()
    if not BridgeInventory.twfActive() then return end
    if type(TwisTonFireInventory) ~= "table" or type(TwisTonFireInventory.RunSmartDeposit) ~= "function" then return end
    if TwisTonFireInventory.bridgeSmartDepositWrapped then return end
    local run = TwisTonFireInventory.RunSmartDeposit
    TwisTonFireInventory.RunSmartDeposit = function(pane, items, ...)
        local playerNum = pane and pane.player or 0
        return BridgeInventory.withoutHerButtons(playerNum, run, pane, items, ...)
    end
    TwisTonFireInventory.bridgeSmartDepositWrapped = true
    log("TwisTonFire smart deposit wrapped: her containers stay out of nearby storage")
end


function BridgeInventory.wrapCleanUINearby()
    if type(ISInventoryPageTransferHandler) ~= "table"
        or type(ISInventoryPageTransferHandler.getNearbyTransferContainers) ~= "function" then return end
    if ISInventoryPageTransferHandler.bridgeNearbyWrapped then return end
    local nearby = ISInventoryPageTransferHandler.getNearbyTransferContainers
    ISInventoryPageTransferHandler.getNearbyTransferContainers = function(inventoryPage, ...)
        local list = nearby(inventoryPage, ...)
        if list == nil then return {} end
        return BridgeInventory.filterHers(list)
    end
    ISInventoryPageTransferHandler.bridgeNearbyWrapped = true
    log("CleanUI nearby transfers wrapped: her containers stay out of nearby storage")
end


BridgeInventory.transferLogged = BridgeInventory.transferLogged or {}

function BridgeInventory.wrapTransferDiagnostics()
    if type(ISInventoryTransferAction) ~= "table" or type(ISInventoryTransferAction.new) ~= "function" then return end
    if ISInventoryTransferAction.bridgeTransferDiagWrapped then return end
    local original = ISInventoryTransferAction.new
    ISInventoryTransferAction.new = function(self, character, item, srcContainer, destContainer, ...)
        local destHers, srcHers = false, false
        pcall(function() destHers = BridgeInventory.isHers(destContainer) == true end)
        pcall(function() srcHers = BridgeInventory.isHers(srcContainer) == true end)
        if destHers and not srcHers then
            local caller = "unknown"
            if type(debug) == "table" and type(debug.traceback) == "function" then
                local ok, trace = pcall(debug.traceback, "", 2)
                if ok and type(trace) == "string" then
                    caller = trace:match("\n%s*([^\n]+)") or trace
                end
            end
            local key = tostring(caller) .. "|into"
            if not BridgeInventory.transferLogged[key] then
                BridgeInventory.transferLogged[key] = true
                local kind = "?"
                pcall(function() kind = tostring(destContainer:getType()) end)
                log("transfer into her container from " .. tostring(caller) .. " (" .. kind .. ")")
            end
        end
        return original(self, character, item, srcContainer, destContainer, ...)
    end
    ISInventoryTransferAction.bridgeTransferDiagWrapped = true
end


Events.OnGameStart.Add(function()
    pcall(BridgeInventory.wrapProximity)
    pcall(BridgeInventory.wrapBetterContainers)
    pcall(BridgeInventory.wrapProxInvBulkFloorGuard)
    pcall(BridgeInventory.wrapProxSmartStore)
    pcall(BridgeInventory.wrapTwfSmartDeposit)
    pcall(BridgeInventory.wrapCleanUINearby)
    pcall(BridgeInventory.wrapTransferDiagnostics)
    if BridgeInventory.twfActive() then
        Events.OnRefreshInventoryWindowContainers.Add(BridgeInventory.onRefreshLate)
        print("[BridgeInventory] TwisTonFire Proximity Inventory detected: her containers stay out of it")
    end
    local data = RPGInventoryModules and RPGInventoryModules.Data
    if type(data) == "table" and type(data.containers) == "function" then
        local containers = data.containers
        data.containers = function(player, lootPage, nearby)
            local roots = containers(player, lootPage, nearby)
            if nearby and type(roots) == "table" then
                local function mark(node)
                    if node == nil then return end
                    if node.container and BridgeInventory.isHers(node.container) then node.proximity = true end
                    local kids = node.children
                    if type(kids) == "table" then
                        for j = 1, #kids do mark(kids[j]) end
                    end
                end
                for i = 1, #roots do mark(roots[i]) end
            end
            return roots
        end
    end
end)













function BridgeInventory.wornBagWeight(b)
    local w = 0
    for _, bag in ipairs(BridgeInventory.wornBags(b)) do
        pcall(function()
            local x = bag:getEquippedWeight()
            if type(x) == "number" then w = w + x end
        end)
    end
    return w
end


function BridgeInventory.mainLoad(b)
    local total = 0
    pcall(function() total = b:getInventory():getCapacityWeight() end)
    if type(total) ~= "number" then total = 0 end
    return math.max(0, total)
end


function BridgeInventory.carryOver(b)
    if b == nil then return false end
    local load, cap = 0, nil
    pcall(function() load = b:getInventory():getCapacityWeight() end)
    pcall(function() cap = b:getInventory():getEffectiveCapacity(b) end)
    if type(load) ~= "number" then load = 0 end
    if type(cap) ~= "number" or cap <= 0 then return false end
    return load > cap
end





BridgeInventory.toWear = BridgeInventory.toWear or {}
local WEAR_WAIT = 3600




local variantLoc = {}
local function wearLocation(item, variant)
    local function of(src)
        local loc = nil
        pcall(function()
            if src:IsClothing() then loc = src:getBodyLocation() end
            if loc == nil or loc == "" then loc = src:canBeEquipped() end
        end)
        if loc == "" then loc = nil end
        return loc
    end
    if variant == nil then return of(item) end
    local cached = variantLoc[variant]
    if cached == nil then
        local sample = nil
        pcall(function() sample = instanceItem(variant) end)
        cached = { loc = sample ~= nil and of(sample) or nil }
        variantLoc[variant] = cached
    end
    return cached.loc
end







function BridgeInventory.loadAfterWear(b, item, variant)
    local load = BridgeInventory.mainLoad(b)
    local inv = b:getInventory()
    pcall(function()
        if item:getContainer() == inv and not b:isEquipped(item) then load = load - item:getUnequippedWeight() end
    end)
    pcall(function() if not b:isEquippedClothing(item) then load = load + item:getEquippedWeight() end end)
    local loc = wearLocation(item, variant)
    if loc ~= nil then
        pcall(function()
            local worn = b:getWornItems()
            local group = nil
            pcall(function() group = worn:getBodyLocationGroup() end)
            for i = 0, worn:size() - 1 do
                local w = worn:get(i)
                local old, wloc = w:getItem(), w:getLocation()
                local out = wloc == loc
                if not out and group ~= nil then pcall(function() out = group:isExclusive(loc, wloc) == true end) end
                if out and old ~= nil and old ~= item then load = load - old:getEquippedWeight() end
            end
        end)
    end
    return load
end


function BridgeInventory.wearFits(b, item, variant, chr)
    local cap = BridgeInventory.herCapacity()
    pcall(function() cap = b:getInventory():getEffectiveCapacity(chr or getSpecificPlayer(0)) end)
    if type(cap) ~= "number" then cap = BridgeInventory.herCapacity() end
    local after = BridgeInventory.loadAfterWear(b, item, variant)
    pcall(function() after = ItemContainer.floatingPointCorrection(after) end)
    if after <= cap then return true end


    return after <= BridgeInventory.mainLoad(b) + 0.001
end


function BridgeInventory.canWearAt(b, item, variant, chr)
    if b == nil or item == nil then return false end
    if BridgeInventory.wearFits(b, item, variant, chr) then return true end
    return not BridgeInventory.carryOver(b)
end





local function wearQueued(id)
    local found = false
    for _, a in ipairs(BridgeInventory.queuedActions()) do
        pcall(function()
            if type(a) ~= "table" then return end
            local args = a.onCompleteArgs
            if a.onCompleteFunc == BridgeInventory.finishWear and type(args) == "table" and args[1] == id then found = true end
            local r = a.bridgeRelay
            if type(r) == "table" and r.id == id and r.after ~= nil then found = true end
        end)
        if found then return true end
    end
    return false
end



function BridgeInventory.pendingWear(item)
    local id = nil
    pcall(function() id = item:getID() end)
    local w = id ~= nil and BridgeInventory.toWear[id] or nil
    if w == nil then return nil end
    if wearQueued(id) then return w end

    if (Bridge.time - (w.t or 0)) > WEAR_WAIT then BridgeInventory.toWear[id] = nil end
    return nil
end





function BridgeInventory.allowsItem(container, item)
    if container == nil or item == nil then return false, "nil" end
    local ok, allowed = pcall(function() return container:isItemAllowed(item) end)
    if not ok then
        local fullType, id, ctype = "?", "?", "?"
        pcall(function() fullType = item:getFullType() end)
        pcall(function() id = item:getID() end)
        pcall(function() ctype = container:getType() end)
        local text = string.format("throw item=%s id=%s container=%s err=%s",
            tostring(fullType), tostring(id), tostring(ctype), tostring(allowed))
        pcall(function() Bridge.logError("inv.isItemAllowed", text) end)
        return false, "throw"
    end
    if allowed == true then return true, "ok" end
    if allowed == nil then return false, "nil" end
    return false, "deny"
end


function BridgeInventory.roomVerdict(container, a, b2, knownHers)
    local b = body()
    if b == nil or container == nil then return nil end


    local isMain = container == b:getInventory()
    local isCarried = false
    if not isMain then
        if knownHers == true then
            isCarried = true
        else
            pcall(function() isCarried = BridgeInventory.isHers(container) end)
            if not isCarried then
                pcall(function()
                    local ph, sh = b:getPrimaryHandItem(), b:getSecondaryHandItem()
                    if ph ~= nil and ph:IsInventoryContainer() and ph:getInventory() == container then isCarried = true end
                    if sh ~= nil and sh:IsInventoryContainer() and sh:getInventory() == container then isCarried = true end
                end)
            end
        end
    end
    if not isMain and not isCarried then return nil end

    local chr, item, w = nil, nil, nil
    if instanceof(a, "InventoryItem") then
        item = a
    else
        chr = a
        if instanceof(b2, "InventoryItem") then item = b2
        elseif type(b2) == "number" then w = b2 end
    end
    if item == nil and w == nil then return nil end
    if item ~= nil then
        local srcInternal = false
        pcall(function()
            local src = item:getContainer()
            srcInternal = src ~= nil and (BridgeInventory.inBody(src) or BridgeInventory.isHers(src))
        end)
        if not srcInternal and BridgeInventory.capBlocked() then return false end
        if not BridgeInventory.allowsItem(container, item) then return false end
        local heavy = false
        pcall(function() heavy = chr ~= nil and chr:getVehicle() ~= nil and item:hasTag(ItemTag.HEAVY_ITEM) end)
        if heavy then return false end
        if isMain then
            local pending = BridgeInventory.pendingWear(item)
            if pending ~= nil then return BridgeInventory.canWearAt(b, item, pending.v, chr) end
            local wid = nil
            pcall(function() wid = item:getID() end)
            local tw = wid ~= nil and BridgeInventory.toWear[wid] or nil
            if tw ~= nil and (Bridge.time - (tw.t or 0)) <= WEAR_WAIT then
                return BridgeInventory.canWearAt(b, item, tw.v, chr)
            end
        end
        w = item:getUnequippedWeight()
    end


    if not isMain then
        local maxItem = 0
        pcall(function()
            local ci = container:getContainingItem()
            if ci ~= nil then maxItem = ci:getMaxItemSize() end
        end)
        if type(maxItem) == "number" and maxItem > 0 and w > maxItem then return false end
    end

    local cap = BridgeInventory.herCapacity()
    pcall(function() cap = container:getEffectiveCapacity(chr or getSpecificPlayer(0)) end)
    if type(cap) ~= "number" or cap <= 0 then
        cap = isMain and BridgeInventory.herCapacity() or nil
    end
    if type(cap) ~= "number" or cap <= 0 then return nil end





    local load = nil
    if isMain then
        load = BridgeInventory.mainLoad(b)
    else
        load = 0
        pcall(function() load = container:getContentsWeight() end)
        if type(load) ~= "number" then load = 0 end
    end
    pcall(function() load = ItemContainer.floatingPointCorrection(load) end)
    local fits = load + w <= cap
    if not fits and item ~= nil then

        pcall(function()
            logOnce(string.format("no room for %s: %s %.2f + %.2f > %d", item:getFullType(), isMain and "her main" or "her bag", load, w, cap))
        end)
    end
    return fits
end


function BridgeInventory.overflowDest(b, player, item, exclude)
    if b == nil or item == nil then return nil end
    local internal = false
    pcall(function()
        local src = item:getContainer()
        internal = src ~= nil and (BridgeInventory.inBody(src) or BridgeInventory.isHers(src))
    end)
    if not internal and BridgeInventory.capBlocked() then
        pcall(BridgeInventory.notifyCapBlocked)
        return nil
    end
    local found = nil
    for _, bag in ipairs(BridgeInventory.wornBags(b)) do
        if found == nil then
            local inv = nil
            pcall(function() inv = bag:getInventory() end)
            if inv ~= nil and inv ~= exclude then
                local ok = nil
                pcall(function() ok = BridgeInventory.roomVerdict(inv, player, item) end)
                if ok == true then found = inv end
            end
        end
    end
    if found == nil then
        local main = nil
        pcall(function() main = b:getInventory() end)
        if main ~= nil and main ~= exclude then
            local ok = nil
            pcall(function() ok = BridgeInventory.roomVerdict(main, player, item) end)
            if ok == true then found = main end
        end
    end
    return found
end









BridgeInventory.marking = nil


function BridgeInventory.paneMarks(pane)
    if pane == nil or pane.inventory == nil then return nil end
    if pane.parent ~= nil and pane.parent.onCharacter then return nil end
    if pane.player ~= nil and pane.player ~= 0 then return nil end
    local b = body()
    if b == nil or pane.inventory ~= b:getInventory() then return nil end
    local eq, hot, keys = {}, {}, {}
    local gun = nil
    if BridgeGunfight ~= nil and BridgeGunfight.isAssigned(b) then
        pcall(function() gun = BridgeGunfight.assignedItem(b) end)
    end
    local items = pane.inventory:getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if it ~= nil then
            if b:isEquipped(it) then
                eq[it] = true
                keys[#keys + 1] = "e" .. tostring(it:getID())
            elseif gun ~= nil and it == gun then
                eq[it] = true
                keys[#keys + 1] = "u" .. tostring(it:getID())
            elseif BridgeWeapon.isAssigned(b, it) then
                hot[it] = true
                keys[#keys + 1] = "h" .. tostring(it:getID())
            elseif BridgeGear ~= nil and BridgeGear.isGear(b, it) then
                eq[it] = true
                keys[#keys + 1] = "g" .. tostring(it:getID())
            end
        end
    end
    return { eq = eq, hot = hot, key = table.concat(keys, ",") }
end







function BridgeInventory.regroupPane(pane, marks, selected)
    local list = pane.itemslist
    if type(list) ~= "table" then return false end
    local out, changed = {}, false


    local function fill(g, items, header)
        g.items = {}
        if header then g.items[1] = items[1] end
        g.weight = 0
        for _, it in ipairs(items) do
            g.items[#g.items + 1] = it
            pcall(function() g.weight = g.weight + it:getUnequippedWeight() end)
        end
        g.count = #items + 1
        return g
    end
    for _, v in ipairs(list) do
        local eq, hot, rest = {}, {}, {}
        local header = false
        if type(v) == "table" and type(v.items) == "table" then
            header = v.items[1] ~= nil and v.items[1] == v.items[2]
            for i = header and 2 or 1, #v.items do
                local it = v.items[i]
                if marks.eq[it] then eq[#eq + 1] = it
                elseif marks.hot[it] then hot[#hot + 1] = it
                else rest[#rest + 1] = it end
            end
        end
        if #eq == 0 and #hot == 0 then
            out[#out + 1] = v
        else
            changed = true
            local function add(items, prefix, equipped, inHotbar)
                local name = prefix .. tostring(v.name)
                local g = fill({ invPanel = pane, name = name, cat = v.cat, equipped = equipped, inHotbar = inHotbar }, items, header)
                if type(pane.collapsed) == "table" and pane.collapsed[name] == nil then pane.collapsed[name] = true end
                if type(pane.itemindex) == "table" then pane.itemindex[name] = g end
                out[#out + 1] = g
            end
            if #eq > 0 then add(eq, "equipped:", true, false) end
            if #hot > 0 then add(hot, "hotbar:", false, true) end
            if #rest > 0 then
                fill(v, rest, header)
                out[#out + 1] = v
            elseif type(pane.itemindex) == "table" then
                pane.itemindex[v.name] = nil
            end
        end
    end
    if not changed then return false end
    if selected == nil then pcall(function() selected = pane:saveSelection({}) end) end
    if selected == nil then selected = {} end
    if pane.itemSortFunc ~= nil then pcall(function() table.sort(out, pane.itemSortFunc) end) end
    pane.itemslist = out
    if type(pane.selected) == "table" then
        for k in pairs(pane.selected) do pane.selected[k] = nil end
        pcall(function() pane:restoreSelection(selected) end)
    end
    return true
end


local function javaIndex(cls)
    local idx = nil
    pcall(function()
        local mts = __classmetatables
        if mts ~= nil and cls ~= nil then
            local mt = mts[cls]
            if mt ~= nil then idx = mt.__index end
        end
    end)
    if type(idx) ~= "table" then return nil end
    return idx
end



function BridgeInventory.wrapGear()
    local done = {}
    local room = javaIndex(ItemContainer ~= nil and ItemContainer.class or nil)
    if room ~= nil and room.hasRoomFor ~= nil then
        if not rawget(room, "bridgeRoomWrapped") then
            local hasRoomFor = room.hasRoomFor
            room.hasRoomFor = function(self, ...)
                local verdict = nil
                local a, b2 = ...
                pcall(function() verdict = BridgeInventory.roomVerdict(self, a, b2) end)
                if verdict ~= nil then return verdict end
                return hasRoomFor(self, ...)
            end
            room.bridgeRoomWrapped = true
        end
        done[#done + 1] = "room"
    end
    local who = javaIndex(IsoPlayer ~= nil and IsoPlayer.class or nil)
    if who ~= nil and who.isEquipped ~= nil then
        if not rawget(who, "bridgeEquippedWrapped") then
            local isEquipped = who.isEquipped
            who.isEquipped = function(self, item, ...)
                local m = BridgeInventory.marking
                if m ~= nil and item ~= nil and m.eq[item] then return true end
                return isEquipped(self, item, ...)
            end
            who.bridgeEquippedWrapped = true
        end
        done[#done + 1] = "dot"
    end
    if ISHotbar ~= nil and ISHotbar.isInHotbar ~= nil and not ISHotbar.bridgeGearWrapped then
        local isInHotbar = ISHotbar.isInHotbar
        ISHotbar.isInHotbar = function(self, item, ...)
            local m = BridgeInventory.marking
            if m ~= nil and item ~= nil and m.hot[item] then return true end
            return isInHotbar(self, item, ...)
        end
        ISHotbar.bridgeGearWrapped = true
    end
    if ISInventoryPane ~= nil and ISInventoryPane.refreshContainer ~= nil and not ISInventoryPane.bridgeGearWrapped then
        local refreshContainer = ISInventoryPane.refreshContainer
        ISInventoryPane.refreshContainer = function(self, ...)
            local selected = nil
            pcall(function()
                if BridgeInventory.paneMarks(self) ~= nil and type(self.selected) == "table" then
                    selected = self:saveSelection({})
                end
            end)
            local r = refreshContainer(self, ...)
            self.bridgeMarkKey = nil
            pcall(function()
                local marks = BridgeInventory.paneMarks(self)
                if marks == nil then return end

                self.bridgeMarkKey = marks.key
                BridgeInventory.regroupPane(self, marks, selected)
            end)
            return r
        end
        local renderdetails = ISInventoryPane.renderdetails
        ISInventoryPane.renderdetails = function(self, ...)
            local marks = nil
            pcall(function() marks = BridgeInventory.paneMarks(self) end)
            if marks == nil then return renderdetails(self, ...) end

            if self.equippedCollapsed then self.equippedCollapsed = false end
            if self.bridgeMarkKey ~= marks.key then pcall(function() self:refreshContainer() end) end
            BridgeInventory.marking = marks
            local ok, err = pcall(renderdetails, self, ...)
            BridgeInventory.marking = nil
            if not ok then warnOnce("her pane render failed: " .. tostring(err)) end
        end
        ISInventoryPane.bridgeGearWrapped = true
        done[#done + 1] = "pane"
    end
    if ISInventoryPage ~= nil and ISInventoryPage.loadWeight ~= nil and not ISInventoryPage.bridgeLoadWrapped then
        local loadWeight = ISInventoryPage.loadWeight
        ISInventoryPage.loadWeight = function(inv, ...)
            local b = body()
            if b ~= nil and inv ~= nil and inv == b:getInventory() then
                local ok, w = pcall(BridgeInventory.mainLoad, b)
                if ok and type(w) == "number" then return w end
            end
            return loadWeight(inv, ...)
        end
        ISInventoryPage.bridgeLoadWrapped = true
        done[#done + 1] = "load"
    end
    log("gear wrapped: " .. table.concat(done, ","))
end

Events.OnGameStart.Add(function() pcall(BridgeInventory.wrapGear) end)






function BridgeInventory.putOn(b, item)
    local loc = nil
    pcall(function() if item:IsClothing() then loc = item:getBodyLocation() end end)
    if loc == nil then pcall(function() loc = item:canBeEquipped() end) end
    if loc == nil then return false end
    local old = nil
    pcall(function() old = b:getWornItems():getItem(loc) end)
    pcall(function() b:removeFromHands(item) end)
    b:setWornItem(loc, item)
    if old ~= nil and old ~= item then BridgeInventory.dropIfNoRoom(b, old) end
    return true
end






function BridgeInventory.dropIfNoRoom(b, item)
    if Bridge.mp or item == nil then return false end
    if BridgeInventory.restoring then return false end
    local inv = b:getInventory()
    local here = false
    pcall(function() here = inv:contains(item) and not b:isEquipped(item) end)
    if not here then return false end



    local cap = BridgeInventory.herCapacity()
    pcall(function() cap = inv:getEffectiveCapacity(b) end)
    if type(cap) ~= "number" then cap = BridgeInventory.herCapacity() end
    local load = BridgeInventory.mainLoad(b)
    pcall(function() load = ItemContainer.floatingPointCorrection(load) end)
    if load <= cap then return false end
    local sq = nil
    pcall(function() sq = b:getCurrentSquare() end)
    if sq == nil then return false end
    local world = nil
    local ok, err = pcall(function()
        local x, y = ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9)
        local z = sq:getApparentZ(x, y) - sq:getZ()
        inv:Remove(item)
        world = sq:AddWorldInventoryItem(item, x, y, z)
    end)
    if not ok then
        warn("drop failed: " .. tostring(err))
        pcall(function() if not inv:contains(item) then inv:AddItem(item) end end)
        return false
    end
    if world == nil then
        local inWorld = nil
        pcall(function() inWorld = item:getWorldItem() end)
        if inWorld == nil then
            pcall(function() if not inv:contains(item) then inv:AddItem(item) end end)
            log("inv.drop: world refused " .. tostring(item:getType()) .. ", returned to inventory")
            return false
        end
    end
    pcall(function() note("dropped " .. item:getType() .. ": no room") end)
    pcall(function() log("no room for " .. item:getType() .. " after the change: dropped at her feet, as for the player") end)
    pcall(function() if BridgeSocial ~= nil and BridgeSocial.dropped ~= nil then BridgeSocial.dropped(item) end end)
    return true
end



function BridgeInventory.wear(b, item, keepHoods)

    log("wear enter " .. tostring(item ~= nil and item:getType() or "nil"))
    local here = false
    pcall(function() here = item:getContainer() == b:getInventory() end)
    if not here then
        local c = "nil"
        pcall(function() c = tostring(item:getContainer() ~= nil and item:getContainer():getType() or "nil") end)
        log("wear skipped: item is not in her inventory (container=" .. c .. ")")
        return
    end
    pcall(function() note("wear " .. item:getType()) end)

    local pre = BridgeInventory.frozen == nil and modelVisuals(b) or nil
    if not keepHoods then pcall(function() BridgeInventory.hoodsDown(b, item) end) end
    local ok, err = pcall(function() BridgeInventory.putOn(b, item) end)
    if not ok then warn("wear failed: " .. tostring(err)) end
    local wornNow = false
    pcall(function() wornNow = b:isEquippedClothing(item) end)
    log("wear putOn ok=" .. tostring(ok) .. " equipped=" .. tostring(wornNow))
    if ok then BridgeInventory.afterChange(b, item, pre, "wear") else redress(b) end
    refreshPanels()
end







local function dotted(module, t)
    t = tostring(t)
    if string.find(t, ".", 1, true) ~= nil then return t end
    local out = t
    pcall(function() out = moduleDotType(module, t) end)
    if out == t and module ~= nil then out = tostring(module) .. "." .. t end
    return out
end

function BridgeInventory.variants(item)
    local out = { list = {} }
    pcall(function()
        local opts = item:getClothingItemExtraOption()
        local types = item:getClothingItemExtra()
        if opts == nil or types == nil then return end
        for i = 0, opts:size() - 1 do
            local t = nil
            pcall(function() t = types:get(i) end)
            if t ~= nil then
                out.list[#out.list + 1] = { text = getText("ContextMenu_" .. tostring(opts:get(i))), t = dotted(item:getModule(), t),
                                            option = tostring(opts:get(i)) }
            end
        end


        if (item:IsClothing() or item:IsInventoryContainer()) and item.getClothingExtraSubmenu ~= nil then
            local sub = item:getClothingExtraSubmenu()
            if sub ~= nil and sub ~= "" then out.submenu = getText("ContextMenu_" .. tostring(sub)) end
        end
    end)
    return out
end




function BridgeInventory.hoodsDown(b, item)
    local hat = false
    pcall(function()
        local loc = item:getBodyLocation()
        hat = loc ~= nil and (loc == ItemBodyLocation.HAT or loc == ItemBodyLocation.FULL_HAT)
    end)
    if not hat then return end
    local hoods = {}
    pcall(function()
        local worn = b:getWornItems()
        for i = 0, worn:size() - 1 do
            local wi = worn:get(i)
            local loc = wi:getLocation()
            if loc == ItemBodyLocation.SWEATER_HAT or loc == ItemBodyLocation.JACKET_HAT then
                for _, v in ipairs(BridgeInventory.variants(wi:getItem()).list) do
                    if v.option == "DownHoodie" then hoods[#hoods + 1] = { item = wi:getItem(), t = v.t } end
                end
            end
        end
    end)
    for _, h in ipairs(hoods) do BridgeInventory.wearVariant(b, h.item, h.t, true) end
end


local function queueHolds(value)
    local found = false
    local function scan(t, depth)
        if found or type(t) ~= "table" or depth > 3 then return end
        for k, v in pairs(t) do
            if v == value then found = true return end


            if type(v) == "table" and getmetatable(v) == nil and k ~= "character" and k ~= "action" then scan(v, depth + 1) end
        end
    end
    for _, a in ipairs(BridgeInventory.queuedActions()) do pcall(scan, a, 1) end
    return found
end
BridgeInventory.queueHolds = queueHolds











function BridgeInventory.wearVariant(b, item, extraType, quiet, arriving, keepHoods)
    log("wearVariant enter " .. tostring(item ~= nil and item:getType() or "nil") .. " -> " .. tostring(extraType))
    local inv = b:getInventory()
    local here = false
    pcall(function() here = inv:contains(item) and not item:isBroken() end)
    if not here then
        log("variant skipped: item is not hers any more")
        return false
    end
    if BridgeInventory.taking[item] ~= nil or (not arriving and queueHolds(item)) then
        log("variant skipped: item is being moved")
        return false
    end
    pcall(function() note("variant " .. item:getType() .. " -> " .. tostring(extraType)) end)
    local pre = nil
    if not quiet and BridgeInventory.frozen == nil then pre = modelVisuals(b) end
    local newItem = nil
    pcall(function() newItem = instanceItem(extraType) end)
    if newItem == nil or wearLocation(newItem, nil) == nil then
        log("variant failed: no wearable item " .. tostring(extraType))
        return false
    end
    local wasWorn = false
    pcall(function() wasWorn = b:isEquippedClothing(item) end)

    local function giveBack()
        pcall(function()
            if newItem:IsInventoryContainer() and item:IsInventoryContainer()
                and not newItem:getItemContainer():getItems():isEmpty() then
                item:getItemContainer():takeItemsFrom(newItem:getItemContainer())
            end
        end)
    end
    local ok, err = pcall(function()
        if ISClothingExtraAction ~= nil and ISClothingExtraAction.createItemNew ~= nil then
            ISClothingExtraAction:createItemNew(item, newItem)
        else
            copyClothingItem(item, newItem)
        end
    end)
    if not ok then
        warn("variant failed: copy: " .. tostring(err))
        giveBack()
        return false
    end
    local put = false
    ok, err = pcall(function()


        if not keepHoods then pcall(function() BridgeInventory.hoodsDown(b, item) end) end
        pcall(function() b:removeFromHands(item) end)
        if b:isEquippedClothing(item) then b:removeWornItem(item) end
        inv:Remove(item)
        inv:AddItem(newItem)
        put = BridgeInventory.putOn(b, newItem)
    end)
    if not ok or not put then
        log("variant failed: " .. tostring(err or "not worn") .. ", rolled back")
        pcall(function()
            if b:isEquippedClothing(newItem) then b:removeWornItem(newItem) end
            if inv:contains(newItem) then inv:Remove(newItem) end
            if not inv:contains(item) then inv:AddItem(item) end
        end)
        giveBack()
        if wasWorn then pcall(function() BridgeInventory.putOn(b, item) end) end
    else

        pcall(function()
            if item:IsInventoryContainer() and newItem:IsInventoryContainer() then
                BridgeInventory.swapInQueue(getSpecificPlayer(0), item:getItemContainer(), newItem:getItemContainer(), nil)
            end
        end)
    end
    if not quiet then
        if ok and put then BridgeInventory.afterChange(b, newItem, pre, "wear") else redress(b) end
        refreshPanels()
        pcall(function() Bridge.saveOutfit() end)
    end
    return ok and put, newItem
end






function BridgeInventory.canWearOnHer(player, item)
    if player == nil or item == nil then return false end
    local ok = false
    pcall(function()
        local c = item:getContainer()
        if c == nil then return end
        local wearable = (BridgeInventory.canWear(item) or #BridgeInventory.variants(item).list > 0)
            and not BridgeInventory.handsGear(item)
        if not wearable or item:isBroken() then return end




        if item:isFavorite() then return end
        ok = true
    end)
    return ok
end




function BridgeInventory.gifted(b, item)
    if item == nil or BridgeSocial == nil or BridgeSocial.dressed == nil then return end
    local worn = false
    pcall(function() worn = b:isEquippedClothing(item) end)
    if Bridge ~= nil and Bridge.verbose then
        local given = false
        pcall(function() given = item:getModData().bridgeGiven == true end)
        log(string.format("gifted %s worn=%s given=%s", tostring(item:getType()), tostring(worn), tostring(given)))
    end
    if worn then pcall(BridgeSocial.dressed, item) end
end





function BridgeInventory.handed(item, source)
    if item == nil or BridgeSocial == nil or BridgeSocial.received == nil then return end
    local b = body()
    local parked = false
    pcall(function() parked = BridgeInventory.giftCar() ~= nil end)
    if b == nil and not parked then return end
    if source ~= nil and Bridge ~= nil and type(Bridge.lootAdd) == "function" then Bridge.lootAdd(source, item) end
    local id = nil
    pcall(function() id = item:getID() end)
    if id ~= nil and (BridgeInventory.toWear[id] ~= nil or BridgeInventory.pending[id] ~= nil) then return end
    if b ~= nil then
        local worn = false
        pcall(function() worn = b:isEquippedClothing(item) end)
        if worn then return end
    end
    pcall(BridgeSocial.received, item, source)
end



function BridgeInventory.forgetItem(item)
    if item == nil then return end
    if BridgeSocial ~= nil and BridgeSocial.forget ~= nil then pcall(BridgeSocial.forget, item) end
    pcall(function() note("forgot " .. tostring(item:getType())) end)
end

function BridgeInventory.wearOnHer(player, item, variant)
    local b = body()
    log("wearOnHer enter " .. tostring(item ~= nil and item:getType() or "nil"))
    if b == nil or item == nil then log("wearOnHer reject nil arg") return false end
    local inv = b:getInventory()
    local id = item:getID()
    if item:getContainer() == inv then
        log("wearOnHer: already in her inventory, finishing now")
        BridgeInventory.finishWear(id, variant)
        return true
    end
    BridgeInventory.toWear[id] = { t = Bridge.time, v = variant }
    if not BridgeInventory.canWearAt(b, item, variant, player) then
        BridgeInventory.toWear[id] = nil
        log("wear on her skipped: no room for " .. tostring(item:getType()))
        BridgeInventory.sayFull()
        return false
    end
    pcall(function() note("wear on her " .. item:getType()) end)
    local ok, err = pcall(function()
        local act = ISInventoryTransferAction:new(player, item, item:getContainer(), inv)
        if act.bridgeRelay ~= nil then

            act.bridgeRelay.after = { f = BridgeInventory.finishWear, a = id, b = variant }
        else
            act:setOnComplete(BridgeInventory.finishWear, id, variant)
        end
        ISTimedActionQueue.add(act)
    end)
    if not ok then
        BridgeInventory.toWear[id] = nil
        warn("wear on her failed: " .. tostring(err))
        return false
    end
    return true
end



function BridgeInventory.finishWear(id, variant)
    log("finishWear id=" .. tostring(id) .. " variant=" .. tostring(variant ~= nil))
    BridgeInventory.toWear[id] = nil
    local b = body()
    if b == nil then log("finishWear: no body") return end
    local inv = b:getInventory()
    local item = nil
    pcall(function() item = inv:getItemWithIDRecursiv(id) end)
    if item == nil then
        log("wear on her: item " .. tostring(id) .. " did not arrive")
        return
    end
    local container = nil
    pcall(function() container = item:getContainer() end)
    if container ~= inv then
        local ctype, parent = "?", "?"
        pcall(function() ctype = container ~= nil and container:getType() or "?" end)
        pcall(function()
            local ci = container ~= nil and container:getContainingItem() or nil
            parent = ci ~= nil and ci:getFullType() or "?"
        end)
        log(string.format("wear on her: item %s landed in %s (%s)", tostring(id), tostring(ctype), tostring(parent)))
        return
    end
    log("wear on her: arrived " .. tostring(item:getType()))

    if variant ~= nil then
        local _, newItem = BridgeInventory.wearVariant(b, item, variant, false, true, true)
        BridgeInventory.gifted(b, newItem)
    else
        BridgeInventory.wear(b, item, true)
        BridgeInventory.gifted(b, item)
    end
    local worn = false
    pcall(function() worn = b:isEquippedClothing(item) end)
    log("wear on her: done equipped=" .. tostring(worn))
end



local function viaPlayerFits(player, item)
    if not Bridge.mp then return true end
    local via = false
    pcall(function()
        local c = item:getContainer()
        via = c ~= nil and c:getOutermostContainer() ~= player:getInventory() and not BridgeInventory.inBody(c)
    end)
    if not via then return true end
    local room = true
    pcall(function() room = player:getInventory():hasRoomFor(player, item) ~= false end)
    return room
end








function BridgeInventory.ejectOnHer(b, item)
    local ok = false
    if BridgeGunfight ~= nil and type(BridgeGunfight.ejectNow) == "function" then
        pcall(function() ok = BridgeGunfight.ejectNow(b, item) == true end)
    end
    if not ok then log("eject on her failed: " .. tostring(item ~= nil and item:getType() or "?")) end
    return ok
end


function BridgeInventory.loadMagOnHer(b, magazine)
    local ok = false
    if BridgeGunfight ~= nil and type(BridgeGunfight.magazineCareNow) == "function" then
        pcall(function() ok = BridgeGunfight.magazineCareNow(b, magazine, "load") == true end)
    end
    if not ok then log("load magazine on her failed: " .. tostring(magazine ~= nil and magazine:getType() or "?")) end
    return ok
end


function BridgeInventory.unloadMagOnHer(b, magazine)
    local ok = false
    if BridgeGunfight ~= nil and type(BridgeGunfight.magazineCareNow) == "function" then
        pcall(function() ok = BridgeGunfight.magazineCareNow(b, magazine, "unload") == true end)
    end
    if not ok then log("unload magazine on her failed: " .. tostring(magazine ~= nil and magazine:getType() or "?")) end
    return ok
end


function BridgeInventory.assignOnHer(player, item, mode)
    local b = body()
    if b == nil or item == nil then return false end
    if mode ~= "gun" then mode = "melee" end
    local inv = b:getInventory()
    local id = item:getID()
    if item:getContainer() == inv then
        if mode == "gun" then return BridgeInventory.handsGun(b, item) end
        BridgeInventory.hands(b, item)
        return true
    end
    local dest = inv
    local room = true
    pcall(function() room = inv:hasRoomFor(player, item) ~= false end)
    if not room then
        dest = BridgeInventory.overflowDest(b, player, item, inv)
        if dest == nil then
            log("assign on her skipped: no room for " .. tostring(item:getType()))
            BridgeInventory.sayFull()
            return false
        end
    end
    pcall(function() note("assign on her " .. item:getType()) end)
    BridgeInventory.assignMode = BridgeInventory.assignMode or {}
    BridgeInventory.assignMode[id] = mode
    local ok, err = pcall(function()
        local act = ISInventoryTransferAction:new(player, item, item:getContainer(), dest)
        if act.bridgeRelay ~= nil then
            act.bridgeRelay.after = { f = BridgeInventory.finishAssign, a = id }
        else
            act:setOnComplete(BridgeInventory.finishAssign, id)
        end
        ISTimedActionQueue.add(act)
    end)
    if not ok then
        if BridgeInventory.assignMode ~= nil then BridgeInventory.assignMode[id] = nil end
        warn("assign on her failed: " .. tostring(err))
        return false
    end
    return true
end



function BridgeInventory.finishAssign(id)
    local mode = BridgeInventory.assignMode ~= nil and BridgeInventory.assignMode[id] or nil
    if BridgeInventory.assignMode ~= nil then BridgeInventory.assignMode[id] = nil end
    local b = body()
    if b == nil then return end
    local item = nil
    pcall(function() item = b:getInventory():getItemWithIDRecursiv(id) end)
    if item == nil then
        log("assign on her: item " .. tostring(id) .. " did not arrive")
        return
    end
    if mode == "gun" then
        BridgeInventory.handsGun(b, item)
    else
        BridgeInventory.hands(b, item)
    end
end

function BridgeInventory.unwear(b, item)
    pcall(function() note("unwear " .. item:getType()) end)
    local pre = BridgeInventory.frozen == nil and modelVisuals(b) or nil
    local worn = false
    pcall(function() worn = b:isEquippedClothing(item) end)
    local ok, err = pcall(function()
        b:removeWornItem(item)
        if b:getPrimaryHandItem() == item then b:setPrimaryHandItem(nil) end
        if b:getSecondaryHandItem() == item then b:setSecondaryHandItem(nil) end
    end)
    if not ok then warn("unwear failed: " .. tostring(err)) end

    if ok and worn then pcall(BridgeInventory.dropIfNoRoom, b, item) end
    if ok and worn then BridgeInventory.afterChange(b, item, pre, "unwear") else redress(b) end
    if ok and worn then
        pcall(function()
            if BridgeSocial ~= nil and BridgeSocial.speak ~= nil then BridgeSocial.speak("Unequip", "Taking it off.") end
        end)
    end
    if ok and BridgeGear ~= nil then pcall(BridgeGear.sync, b) end
    refreshPanels()
end


function BridgeInventory.isGun(item)
    local gun = false
    pcall(function() gun = instanceof(item, "HandWeapon") and item:isRanged() end)
    return gun
end


function BridgeInventory.isMagazine(item)
    if item == nil then return false end
    local mag = false
    pcall(function()
        mag = item:getMaxAmmo() > 0 and not instanceof(item, "HandWeapon")
    end)
    if mag then return true end
    local clip = false
    pcall(function()
        if instanceof(item, "WeaponPart") then
            clip = item:getPartType() == "Clip"
        end
    end)
    return clip
end





local handsGearOf = {}
function BridgeInventory.handsGear(item)
    if item == nil or ItemTag == nil or ItemTag.REPLACE_PRIMARY == nil then return false end
    local ft = nil
    pcall(function() ft = item:getFullType() end)
    if ft ~= nil and handsGearOf[ft] ~= nil then return handsGearOf[ft] end
    local yes = false
    pcall(function() yes = item:hasTag(ItemTag.REPLACE_PRIMARY) == true end)
    if not yes then
        pcall(function()
            local types = item:getClothingItemExtra()
            if types == nil then return end
            for i = 0, types:size() - 1 do
                local sample = instanceItem(dotted(item:getModule(), types:get(i)))
                if sample ~= nil and sample:hasTag(ItemTag.REPLACE_PRIMARY) then yes = true return end
            end
        end)
    end
    if ft ~= nil then handsGearOf[ft] = yes end
    return yes
end



function BridgeInventory.canWear(item)
    if BridgeInventory.handsGear(item) then return false end
    local ok = false
    pcall(function()
        if item:IsClothing() and item:getBodyLocation() ~= nil and tostring(item:getBodyLocation()) ~= "" then ok = not item:isBroken() end
    end)
    if ok then return true end
    pcall(function()
        ok = (instanceof(item, "InventoryContainer") or item:hasTag(ItemTag.WEARABLE)) and item:canBeEquipped() ~= nil
    end)
    return ok == true
end



function BridgeInventory.hands(b, item)
    if BridgeInventory.isGun(item) then
        return BridgeInventory.handsGun(b, item)
    end
    if not BridgeWeapon.isMelee(item) then return false end
    if BridgeWeapon.isAssigned(b, item) then return true end
    pcall(function() note("assign " .. item:getType()) end)
    local ok, err = pcall(function()
        if b:isEquippedClothing(item) then b:removeWornItem(item) end
        if BridgeGear ~= nil and BridgeGear.isGear(b, item) then BridgeGear.detach(b, item) end
        return BridgeWeapon.assign(b, item)
    end)
    if not ok then warn("assign failed: " .. tostring(err)) ok = false end
    if ok == nil then ok = false end
    redress(b)
    refreshPanels()
    if ok then pcall(function() BridgeInventory.handed(item) end) end
    return ok
end


function BridgeInventory.handsGun(b, item)
    if b == nil or item == nil then return false end
    if not BridgeInventory.isGun(item) then return false end
    if BridgeGunfight == nil then return false end
    if BridgeGunfight.isAssigned(b) and BridgeGunfight.assignedItem(b) == item then return true end
    pcall(function() note("assign gun " .. item:getType()) end)
    local ok, err = pcall(function()
        if b:isEquippedClothing(item) then b:removeWornItem(item) end
        if BridgeGear ~= nil and BridgeGear.isGear(b, item) then BridgeGear.detach(b, item) end
        return BridgeGunfight.assign(b, item)
    end)
    if not ok then warn("assign gun failed: " .. tostring(err)) ok = false end
    if ok == nil then ok = false end
    redress(b)
    refreshPanels()
    if ok then pcall(function() BridgeGunTalk.equip(item) end) end
    return ok
end


function BridgeInventory.dropGun(b, item)
    if BridgeGunfight == nil then return false end
    pcall(function() note("unassign gun " .. tostring(item and item:getType() or "?")) end)
    local ok, err = pcall(function() return BridgeGunfight.unassign(b, "unassigned by the player") end)
    if not ok then warn("unassign gun failed: " .. tostring(err)) ok = false end
    redress(b)
    refreshPanels()
    return ok == true
end


function BridgeInventory.drop(b, item)
    pcall(function() note("unassign " .. item:getType()) end)
    local ok, err = pcall(function() BridgeWeapon.unassign(b, item) end)
    if not ok then warn("unassign failed: " .. tostring(err)) end
    if ok then
        pcall(function()
            if BridgeSocial ~= nil and BridgeSocial.speak ~= nil then BridgeSocial.speak("Unequip", "Taking it off.") end
        end)
    end
    redress(b)
    refreshPanels()
end




function BridgeInventory.keepOnHer(b, item)
    local keep = false
    pcall(function()
        keep = b:isEquipped(item) or item:isFavorite()
            or (BridgeWeapon ~= nil and BridgeWeapon.isAssigned(b, item))
            or (BridgeGear ~= nil and BridgeInventory.isGun(item) and BridgeGear.isGear(b, item))
            or (BridgeGunfight ~= nil and BridgeGunfight.assignedId ~= nil
                and item:getID() == BridgeGunfight.assignedId)
    end)
    return keep == true
end

local function flatten(items)
    local out = {}
    for _, v in ipairs(items) do
        if instanceof(v, "InventoryItem") then
            out[#out + 1] = v
        elseif type(v) == "table" and v.items then
            for i, it in ipairs(v.items) do
                if i > 1 or #v.items == 1 then out[#out + 1] = it end
            end
        end
    end
    return out
end



local function rowItems(items)
    local out = {}
    for _, v in ipairs(items) do
        if instanceof(v, "InventoryItem") then
            out[#out + 1] = v
        elseif type(v) == "table" and v.items and v.items[1] ~= nil then
            out[#out + 1] = v.items[1]
        end
    end
    return out
end



function BridgeInventory.unwearAll(b, items)
    for _, it in ipairs(items) do
        local worn = false
        pcall(function() worn = b:isEquippedClothing(it) end)
        if worn then BridgeInventory.unwear(b, it) end
    end
end



local function actualItems(items)
    if ISInventoryPane ~= nil and ISInventoryPane.getActualItems ~= nil then
        local ok, out = pcall(ISInventoryPane.getActualItems, items)
        if ok and type(out) == "table" then return out end
    end
    return flatten(items)
end
BridgeInventory.actualItems = actualItems

local function isBroken(item)
    local yes = false
    pcall(function() yes = item:isBroken() end)
    return yes
end




local function extraSubmenu(item)
    if item == nil or item.getClothingExtraSubmenu == nil then return nil end
    local s = nil
    pcall(function() s = item:getClothingExtraSubmenu() end)
    if s == "" then s = nil end
    return s
end









function BridgeInventory.wearTests(b, items)
    local t, c = {}, 0
    for _, top in ipairs(rowItems(items)) do
        pcall(function()
            if top:getClothingItemExtraOption() ~= nil then t.extra = top end
            if top:getCategory() == "Clothing" then t.clothing = top end
            if top:hasTag(ItemTag.WEARABLE) then t.other = top end
            if b:isEquipped(top) then t.unequip = top end
            if instanceof(top, "InventoryContainer") and top:canBeEquipped() ~= nil and not b:isEquippedClothing(top)
                and extraSubmenu(top) == nil then t.container = top end
        end)
        c = c + 1
        if c > 1 then t.unequip, t.container = nil, nil end
    end
    t.rows = c
    return t
end

local function isHat(item)
    local hat = false
    pcall(function()
        local loc = item:getBodyLocation()
        hat = loc ~= nil and (loc == ItemBodyLocation.HAT or loc == ItemBodyLocation.FULL_HAT)
    end)
    return hat
end



local function reachable(player, item)
    local ok = false
    pcall(function()
        local c = item:getContainer()
        if c == nil then return end
        if item:isFavorite() and player ~= nil and c:getOutermostContainer() == player:getInventory() then return end
        ok = true
    end)
    return ok
end









function BridgeInventory.wearAllList(b, player, actual)
    local out, done, hat = {}, {}, nil
    local inv = b:getInventory()
    for _, k in ipairs(actual) do
        local a, c = nil, nil
        pcall(function() a = k:getBodyLocation() end)
        pcall(function() c = k:canBeEquipped() end)
        if a == "" then a = nil end
        if c == "" then c = nil end
        if not ((a ~= nil and done[a]) or (c ~= nil and done[c])) then
            if hat == nil and isHat(k) then hat = k end
            local mine = k:getContainer() == inv
            local move = not mine and reachable(player, k)
            local wear = false
            pcall(function() wear = BridgeInventory.canWear(k) and not k:isBroken() and not b:isEquippedClothing(k) end)
            if wear and not mine and not move then wear = false end
            if wear or move then out[#out + 1] = { item = k, wear = wear, move = move } end
            if a ~= nil then done[a] = true end
            if c ~= nil then done[c] = true end
        end
    end
    return { entries = out, hat = hat }
end



function BridgeInventory.wearList(player, plan)
    local b = body()
    if b == nil or type(plan) ~= "table" then return end
    if plan.hat ~= nil then pcall(function() BridgeInventory.hoodsDown(b, plan.hat) end) end
    local inv = b:getInventory()
    for _, e in ipairs(plan.entries or {}) do
        local k = e.item
        log(string.format("wearList %s wear=%s move=%s inHerInv=%s", tostring(k ~= nil and k:getType() or "nil"),
            tostring(e.wear), tostring(e.move), tostring(k ~= nil and k:getContainer() == inv)))
        if k:getContainer() == inv then
            if e.wear then
                BridgeInventory.wear(b, k, true)
                BridgeInventory.gifted(b, k)
            end
        elseif e.wear then
            BridgeInventory.wearOnHer(player, k, nil)
        elseif e.move then
            pcall(function() ISTimedActionQueue.add(ISInventoryTransferAction:new(player, k, k:getContainer(), inv)) end)
        end
    end
end



local function wornInLocation(b, location)
    local found = nil
    pcall(function()
        local worn = b:getWornItems()
        local group = worn:getBodyLocationGroup()
        for i = 0, worn:size() - 1 do
            local w = worn:get(i)
            if w:getLocation() == location or group:isExclusive(w:getLocation(), location) then
                found = w:getItem()
                return
            end
        end
    end)
    return found
end



local function wearTooltip(b, option, newItem, current)
    if ISInventoryPaneContextMenu == nil or ISInventoryPaneContextMenu.doWearClothingTooltip == nil or newItem == nil then return end
    pcall(ISInventoryPaneContextMenu.doWearClothingTooltip, b, newItem, current, option)
end


local function markFull(option, fits)
    if fits ~= false then return end
    option.notAvailable = true
    pcall(function()
        local tip = ISInventoryPaneContextMenu.addToolTip()
        tip.description = getText("ContextMenu_FullInventory")
        option.toolTip = tip
    end)
end





local function iconOf(option, item, withColor)
    pcall(function() local tex = item:getTex() if tex ~= nil then option.iconTexture = tex:splitIcon() end end)
    if withColor then
        pcall(function()
            local c = item:getColor()
            if c ~= nil then option.color = { r = c:getR(), g = c:getG(), b = c:getB() } end
        end)
    end
end

local function extraMenu(context, b, item, pick, fits)
    local parent = context:addOption(label("MenuWear"))
    iconOf(parent, item, false)
    local sub = context:getNew(context)
    context:addSubMenu(parent, sub)
    local own = extraSubmenu(item)
    local kind = false
    pcall(function() kind = item:IsClothing() or item:IsInventoryContainer() end)
    if kind and own ~= nil then
        local location = nil
        pcall(function()
            if item:IsClothing() then location = item:getBodyLocation() end
            if location == nil then location = item:canBeEquipped() end
        end)
        if wornInLocation(b, location) ~= item then
            local o = sub:addOption(getText("ContextMenu_" .. tostring(own)), nil, function() pick(nil) end)
            wearTooltip(b, o, item, item)
            markFull(o, fits(nil))
        end
    end
    for _, x in ipairs(BridgeInventory.variants(item).list) do
        local t = x.t
        local o = sub:addOption(x.text, nil, function() pick(t) end)
        local sample = nil
        pcall(function() sample = ISInventoryPaneContextMenu.getItemInstance(t) end)
        wearTooltip(b, o, sample, item)
        markFull(o, fits(t))
    end
end





function BridgeInventory.wearOptions(context, b, player, items, list, showWear)
    if showWear == nil then showWear = true end
    local inv = b:getInventory()
    local t = BridgeInventory.wearTests(b, items)
    local target = t.clothing or t.container or t.other
    local plain = ((t.clothing ~= nil and not isBroken(t.clothing)) or t.container ~= nil or t.other ~= nil) and t.unequip == nil
    local outside = false
    for _, it in ipairs(list) do if it:getContainer() ~= inv then outside = true end end
    local plan = plain and BridgeInventory.wearAllList(b, player, list) or { entries = {} }
    log(string.format("wearOptions list=%d plain=%s outside=%s clothing=%s container=%s other=%s extra=%s entries=%d",
        #list, tostring(plain), tostring(outside), tostring(t.clothing ~= nil), tostring(t.container ~= nil),
        tostring(t.other ~= nil), tostring(t.extra ~= nil), #plan.entries))


    if plain and outside and #plan.entries == 0 then plain = false end
    if showWear and plain and extraSubmenu(target) == nil then
        local o = context:addOption(label("MenuWear"), player, BridgeInventory.wearList, plan)
        if list[1] ~= nil then iconOf(o, list[1], true) end
        wearTooltip(b, o, target, target)
        local wearing = {}
        for _, e in ipairs(plan.entries) do if e.wear then wearing[#wearing + 1] = e.item end end
        if #wearing == 1 and wearing[1]:getContainer() ~= inv then
            local it = wearing[1]
            local fits = BridgeInventory.canWearAt(b, it, nil, player)
            if fits then fits = viaPlayerFits(player, it) end
            markFull(o, fits)
        end
    end
    if showWear and t.extra ~= nil and not isBroken(t.extra) and not BridgeInventory.handsGear(t.extra) then
        local item = t.extra
        local mine = item:getContainer() == inv
        if mine or BridgeInventory.canWearOnHer(player, item) then
            extraMenu(context, b, item, function(variant)

                if isHat(item) then pcall(function() BridgeInventory.hoodsDown(b, item) end) end
                if not mine then BridgeInventory.wearOnHer(player, item, variant)
                elseif variant ~= nil then
                    local _, newItem = BridgeInventory.wearVariant(b, item, variant, false, false, true)
                    BridgeInventory.gifted(b, newItem)
                else
                    BridgeInventory.wear(b, item, true)
                    BridgeInventory.gifted(b, item)
                end
            end, function(variant)
                if mine then return true end
                if not BridgeInventory.canWearAt(b, item, variant, player) then return false end
                return viaPlayerFits(player, item)
            end)
        end
    end

    if t.unequip ~= nil and b:isEquippedClothing(t.unequip) then
        context:addOption(label("MenuTakeOff"), b, BridgeInventory.unwearAll, list)
    end
end

function BridgeInventory.splitOne(item)
    if item == nil then return nil end
    local count = 1
    pcall(function() count = tonumber(item:getCount()) or 1 end)
    if count <= 1 then return item end

    local src = nil
    pcall(function() src = item:getContainer() end)
    if src == nil then return nil end

    local rec = nil
    pcall(function() rec = BridgeItems.record(item, false) end)
    if rec ~= nil then rec.k = nil end

    local one = nil
    pcall(function()
        one = src:AddItem(item:getFullType())
        if one ~= nil then
            if rec ~= nil then pcall(function() BridgeItems.apply(one, rec) end) end
            one:setCount(1)
            item:setCount(count - 1)
        end
    end)
    return one
end


function BridgeInventory.giftNear(player, b)
    if player == nil or b == nil then return false end
    local near = false
    pcall(function()
        local dx, dy = player:getX() - b:getX(), player:getY() - b:getY()
        near = dx * dx + dy * dy <= BridgeInventory.giftReach * BridgeInventory.giftReach
            and math.abs(player:getZ() - b:getZ()) < 1
    end)
    return near
end


function BridgeInventory.giftCar()
    if Bridge == nil or Bridge.mp then return nil end
    if BridgeParked == nil or not BridgeParked.active or BridgeParked.main == nil then return nil end
    local riding = false
    pcall(function() riding = BridgeParked.inSameCar() == true end)
    if not riding then return nil end
    return BridgeParked.main
end


function BridgeInventory.giftHanded(b, id, item)
    if item ~= nil and BridgeSocial ~= nil and type(BridgeSocial.received) == "function" then
        pcall(BridgeSocial.received, item, "gift")
    end
    if b == nil then return end
    pcall(function()
        local red = BridgeData.owner()
        if red ~= nil then b:faceLocationF(red:getX(), red:getY()) end
    end)
    pcall(function() BridgeSocial.emote("Yes", false, true) end)
end


function BridgeInventory.giftOption(context, b, player, list, dest)
    if Bridge == nil or Bridge.store == nil or not BridgeData.optionOf(Bridge.store, "lootMenu") then return end
    if BridgeSocial == nil or BridgeSocial.giftPreview == nil then return end
    if context == nil or list == nil or #list == 0 then return end
    local item = list[1]
    if item == nil then return end
    if BridgeInventory.annotatedMap(item) then return end
    if dest == nil then
        if b == nil then return end
        pcall(function() dest = b:getInventory() end)
    end
    if dest == nil then return end
    local full = nil
    pcall(function() full = item:getFullType() end)
    if full == nil then return end
    for i = 1, #list do
        local other = nil
        pcall(function() other = list[i]:getFullType() end)
        if other ~= full then return end
    end
    local info = nil
    pcall(function() info = BridgeSocial.giftPreview(item) end)
    if info == nil then return end
    local hers = false
    pcall(function() hers = BridgeInventory.inBody(item:getContainer()) end)
    local shortText, fullText = "+0", "+0"
    pcall(function()
        if BridgeGiftTooltip ~= nil then
            shortText = BridgeGiftTooltip.valueBase(info)
            fullText = BridgeGiftTooltip.valueText(info)
        end
    end)
    if info.fav then
        local fav = getText("IGUI_NotAlone_ReadFavorite")
        shortText = shortText .. " " .. fav
        fullText = fullText .. " (" .. fav .. ")"
    end
    local opt = context:addOption(label("InvGift") .. " (" .. shortText .. ")", nil, function()
        local unit = item
        local count = 1
        pcall(function() count = tonumber(item:getCount()) or 1 end)
        if count > 1 then
            local split = nil
            pcall(function() split = BridgeInventory.splitOne(item) end)
            if split ~= nil then unit = split end
        end
        if unit == nil then return end
        if hers then
            if Bridge ~= nil and type(Bridge.lootAdd) == "function" then Bridge.lootAdd("player", unit) end
            pcall(BridgeSocial.received, unit, "player")
            if b ~= nil then pcall(BridgeInventory.giftHanded, b) end
            return
        end
        local target = nil
        pcall(function()
            local cont = unit:getContainer()
            if cont ~= nil and BridgeWorkSelect ~= nil
                    and type(BridgeWorkSelect.lootTargetForContainer) == "function" then
                target = BridgeWorkSelect.lootTargetForContainer(cont, { unit })
            end
        end)
        if target ~= nil and BridgeTask ~= nil and type(BridgeTask.start) == "function" then
            BridgeTask.nextJob = { kind = "gift", targets = { { item = unit } } }
            local res = BridgeTask.start("lootArea", { target }, nil, { quiet = true })
            if res == "started" then return end
            BridgeTask.nextJob = nil
        end
        pcall(function()
            if unit:getContainer() ~= dest then
                local act = ISInventoryTransferAction:new(player, unit, unit:getContainer(), dest)
                if act ~= nil then
                    act.stopOnWalk = true
                    act.stopOnRun = true
                    local time = tonumber(act.maxTime) or 0
                    if time < BridgeInventory.giftTime then act.maxTime = BridgeInventory.giftTime end
                    if b ~= nil then
                        local id = nil
                        pcall(function() id = unit:getID() end)
                        act:setOnComplete(BridgeInventory.giftHanded, b, id, unit)
                        pcall(function() player:faceLocationF(b:getX(), b:getY()) end)
                    end
                    ISTimedActionQueue.add(act)
                end
            end
        end)
    end)
    pcall(function()
        local tip = ISInventoryPaneContextMenu.addToolTip()
        tip.description = getText("IGUI_NotAlone_TooltipGift") .. ": " .. fullText
        opt.toolTip = tip
    end)
    if info.given or info.capped then opt.notAvailable = true end
end


function BridgeInventory.giftCarMenu(playerNum, context, items)
    if BridgeInventory.giftCar() == nil then return end
    if context == nil then return end
    local list = actualItems(items)
    if #list == 0 then return end
    local parentName = companionName()
    if context:getOptionFromName(parentName) ~= nil then return end
    local player = getSpecificPlayer(playerNum or 0)
    local rin = context:getNew(context)
    pcall(BridgeInventory.giftOption, rin, nil, player, list, BridgeParked.main)
    if rin.numOptions <= 0 then return end
    local opt = context:addOptionOnTop(parentName)
    context:addSubMenu(opt, rin)
end


function BridgeInventory.readOnHer(item)
    if BridgeTask == nil or type(BridgeTask.start) ~= "function" then return end
    if item == nil then return end
    local body = Bridge.body
    local owned = false
    pcall(function() owned = BridgeTask.readHasBook ~= nil and BridgeTask.readHasBook(body, item) end)
    if not owned and BridgeWorkSelect ~= nil and type(BridgeWorkSelect.lootTargetForContainer) == "function" then
        local cont = nil
        pcall(function() cont = item:getContainer() end)
        local target = nil
        if cont ~= nil then pcall(function() target = BridgeWorkSelect.lootTargetForContainer(cont, { item }) end) end
        if target ~= nil then
            BridgeTask.nextJob = { kind = "read", targets = { { item = item } } }
            local res = BridgeTask.start("lootArea", { target }, nil, { quiet = true })
            if res == "started" then return end
            BridgeTask.nextJob = nil
        end
    end
    BridgeTask.start("read", { { item = item } })
end

function BridgeInventory.stopReading()
    if BridgeTask ~= nil and BridgeTask.active and BridgeTask.kind == "read" then
        BridgeTask.cancel("read stop")
    end
end

function BridgeInventory.onFill(playerNum, context, items)

    if playerNum ~= nil and playerNum ~= 0 then return end
    local b = body()
    if b == nil then
        if BridgeParked ~= nil and BridgeParked.active then
            pcall(BridgeParked.onFill, playerNum, context, items)
            pcall(BridgeInventory.giftCarMenu, playerNum, context, items)
            b = Bridge ~= nil and Bridge.body or nil
        end
        if b == nil then return end
    end
    local inv = b:getInventory()
    local list = actualItems(items)
    if #list == 0 then return end
    local showMenu = true
    pcall(function() showMenu = BridgeData.optionOf(Bridge.store, "lootMenu") end)
    if Bridge ~= nil and Bridge.verbose and #list == 1 then
        context:addOption("Bridge: forget this item (debug)", list[1], BridgeInventory.forgetItem)
    end
    local inMain = true
    for _, it in ipairs(list) do
        if it:getContainer() ~= inv then inMain = false end
    end
    local player = getSpecificPlayer(playerNum or 0)

    local parentName = companionName()
    if context:getOptionFromName(parentName) ~= nil then return end
    local rin = context:getNew(context)



    if inMain or BridgeInventory.shown then
        local ok, err = pcall(BridgeInventory.wearOptions, rin, b, player, items, list, showMenu)
        if not ok then warnOnce("wear menu failed: " .. tostring(err)) end
    end
    if not inMain then



        local weapon = nil
        for _, it in ipairs(list) do
            local fav = false
            pcall(function() fav = it:isFavorite() end)
            if BridgeWeapon.isMelee(it) and not fav then weapon = it break end
        end
        if BridgeInventory.shown and weapon ~= nil then
            local assigned = false
            pcall(function() assigned = BridgeWeapon.isAssigned(b, weapon) end)
            if assigned then
                rin:addOption(label("MenuUnassign"), b, BridgeInventory.drop, weapon)
            else
                pcall(function()
                    local opt = rin:addOption(label("MenuAssign"), player, BridgeInventory.assignOnHer, weapon)

                    local fits = viaPlayerFits(player, weapon)
                    if fits then pcall(function() fits = BridgeInventory.overflowDest(b, player, weapon, nil) ~= nil end) end
                    if not fits then
                        opt.notAvailable = true
                        local tip = ISInventoryPaneContextMenu.addToolTip()
                        tip.description = getText("ContextMenu_FullInventory")
                        opt.toolTip = tip
                    end
                end)
            end
        end
        local gun = nil
        for _, it in ipairs(list) do
            local fav = false
            pcall(function() fav = it:isFavorite() end)
            if BridgeInventory.isGun(it) and not fav then gun = it break end
        end
        if BridgeInventory.shown and gun ~= nil and BridgeGunfight ~= nil then
            local assigned = false
            pcall(function()
                assigned = BridgeGunfight.isAssigned(b) and BridgeGunfight.assignedItem(b) == gun
            end)
            if assigned then
                rin:addOption(label("MenuUnassignGun"), b, BridgeInventory.dropGun, gun)
            else
                pcall(function()
                    local opt = rin:addOption(label("MenuAssignGun"), player, BridgeInventory.assignOnHer, gun, "gun")
                    local fits = viaPlayerFits(player, gun)
                    if fits then pcall(function() fits = BridgeInventory.overflowDest(b, player, gun, nil) ~= nil end) end
                    if not fits then
                        opt.notAvailable = true
                        local tip = ISInventoryPaneContextMenu.addToolTip()
                        tip.description = getText("ContextMenu_FullInventory")
                        opt.toolTip = tip
                    end
                end)
            end
        end
    end


    if inMain then
        local item = list[1]
        if BridgeWeapon.isMelee(item) then
            if BridgeWeapon.isAssigned(b, item) then
                rin:addOption(label("MenuUnassign"), b, BridgeInventory.drop, item)
            else
                rin:addOption(label("MenuAssign"), b, BridgeInventory.hands, item)
            end
        elseif BridgeInventory.isGun(item) and BridgeGunfight ~= nil then
            if BridgeGunfight.isAssigned(b) and BridgeGunfight.assignedItem(b) == item then
                rin:addOption(label("MenuUnassignGun"), b, BridgeInventory.dropGun, item)
            else
                rin:addOption(label("MenuAssignGun"), b, BridgeInventory.handsGun, item)
            end
        end
    end

    if #list == 1 and BridgeInventory.isGun(list[1]) and BridgeInventory.inBody(list[1]:getContainer()) then
        local ejectItem = list[1]
        local canEject = false
        local canUnload = false
        if BridgeGunfight ~= nil then
            if type(BridgeGunfight.canEjectGun) == "function" then
                pcall(function() canEject = BridgeGunfight.canEjectGun(ejectItem) == true end)
            end
            if type(BridgeGunfight.canUnloadRounds) == "function" then
                pcall(function() canUnload = BridgeGunfight.canUnloadRounds(ejectItem) == true end)
            end
        end
        if canEject then
            pcall(function() context:removeOptionByName(getText("ContextMenu_EjectMagazine")) end)
            rin:addOption(label("MenuEjectMagazine"), b, BridgeInventory.ejectOnHer, ejectItem)
        elseif canUnload then
            pcall(function()
                context:removeOptionByName(getText("ContextMenu_UnloadRounds", ejectItem:getDisplayName()))
            end)
            rin:addOption(label("MenuUnloadRounds"), b, BridgeInventory.ejectOnHer, ejectItem)
        end
    end

    local magItem = nil
    if #list == 1 then
        magItem = list[1]
    elseif #list > 1 then
        local firstType = nil
        pcall(function() firstType = list[1]:getFullType() end)
        local same = firstType ~= nil
        if same then
            for i = 2, #list do
                local t = nil
                pcall(function() t = list[i]:getFullType() end)
                if t ~= firstType then same = false break end
            end
        end
        if same then magItem = list[1] end
    end
    if magItem ~= nil and BridgeInventory.isMagazine(magItem) and BridgeInventory.inBody(magItem:getContainer()) then
        local magRounds = 0
        local magCap = 0
        local magDesc = nil
        if BridgeGunRules ~= nil then
            pcall(function() magRounds = BridgeGunRules.roundsOf(magItem) end)
            pcall(function() magCap = math.floor(tonumber(magItem:getMaxAmmo()) or 0) end)
            pcall(function() magDesc = BridgeGunRules.magazineDesc(magItem) end)
        end
        if magCap > 0 and magRounds < magCap then
            local loose = 0
            local box = false
            if BridgeGunRules ~= nil and type(magDesc) == "table" then
                pcall(function()
                    local _, total = BridgeGunRules.findLooseRounds(b, magDesc, 1, BridgeInventoryScan.items(b))
                    loose = tonumber(total) or 0
                end)
                pcall(function() box = BridgeGunRules.findAmmoBox(b, magDesc, BridgeInventoryScan.items(b)) ~= nil end)
            end
            local opt = rin:addOption(label("MenuLoadMagazine"), b, BridgeInventory.loadMagOnHer, magItem)
            if loose <= 0 and not box then
                opt.notAvailable = true
                local tip = ISInventoryPaneContextMenu.addToolTip()
                tip.description = getText("IGUI_NotAlone_MenuNoLooseRounds")
                opt.toolTip = tip
            end
        end
        if magRounds > 0 then
            rin:addOption(label("MenuUnloadMagazine"), b, BridgeInventory.unloadMagOnHer, magItem)
        end
    end

    local smokeAdded = false
    if #list == 1 and BridgeTask ~= nil and BridgeTask.SMOKE_ENABLED == 1 then
        local item = list[1]
        local smokeable = false
        pcall(function()
            local t = item:getType()
            smokeable = (t == "CigaretteSingle" or t == "CigaretteRolled" or t == "CigarettePack")
        end)
        if smokeable then
            rin:addOption(label("MenuSmoke"), item, BridgeInventory.smokeOnHer)
            smokeAdded = true
        end
    end

    local eatAdded = false
    if #list == 1 and BridgeTask ~= nil and BridgeTask.EAT_ENABLED == 1 then
        local item = list[1]
        local isFood = false
        pcall(function() isFood = item:IsFood() == true end)
        if isFood then
            local why = nil
            pcall(function() why = BridgeTask.eatRefusal(item) end)
            local cd = 0
            pcall(function() cd = BridgeTask.eatCooldownLeft(nil) end)
            local opt = rin:addOption(label("MenuEat"), item, BridgeInventory.eatOnHer)
            eatAdded = true
            if why ~= nil then
                opt.notAvailable = true
                local t = ISInventoryPaneContextMenu.addToolTip()
                t.description = getText("IGUI_NotAlone_Say_" .. why)
                opt.toolTip = t
            elseif cd > 0 then
                opt.notAvailable = true
                local t = ISInventoryPaneContextMenu.addToolTip()
                t.description = getText("IGUI_NotAlone_EatCooldownTip", string.format("%.0fh", cd))
                opt.toolTip = t
            end
        end
    end

    if #list == 1 and BridgeTask ~= nil and BridgeSkills ~= nil
            and (type(BridgeSkills.readInfo) == "function" or type(BridgeSkills.bookInfo) == "function") then
        local item = list[1]
        local info = nil
        if type(BridgeSkills.readInfo) == "function" then
            pcall(function() info = BridgeSkills.readInfo(item) end)
        else
            pcall(function() info = BridgeSkills.bookInfo(item) end)
        end
        if info ~= nil and info.book then
            local reading = BridgeTask.active and BridgeTask.kind == "read" and BridgeTask.readBook == item
            if reading then
                rin:addOption(label("MenuStopReading"), b, BridgeInventory.stopReading)
            else
                local opt = rin:addOption(label("MenuRead"), item, BridgeInventory.readOnHer)
                local dark = false
                if BridgeLight ~= nil and type(BridgeLight.at) == "function" then
                    local e = nil
                    pcall(function() e = BridgeLight.at(Bridge.body) end)
                    if e ~= nil and e.dark == true then dark = true end
                end
                if dark then
                    opt.notAvailable = true
                    local tip = ISInventoryPaneContextMenu.addToolTip()
                    tip.description = getText("IGUI_NotAlone_ReadTooDark")
                    opt.toolTip = tip
                elseif info.status ~= "ok" then
                    opt.notAvailable = true
                    local tip = ISInventoryPaneContextMenu.addToolTip()
                    local key = "ReadNotTracked"
                    if info.status == "too_hard" then key = "ReadTooHard"
                    elseif info.status == "obsolete" then key = "ReadObsolete"
                    elseif info.status == "read" then key = "ReadAlreadyRead" end
                    tip.description = getText("IGUI_NotAlone_" .. key)
                    opt.toolTip = tip
                end
            end
        end
    end

    if BridgeGear ~= nil then pcall(BridgeGear.menu, rin, b, player, list) end

    if BridgeMenu ~= nil and BridgeMenu.addItemLootOptions ~= nil then
        pcall(BridgeMenu.addItemLootOptions, rin, list, playerNum)
    end

    if BridgeSocial ~= nil and BridgeSocial.giftPreview ~= nil then
        pcall(BridgeInventory.giftOption, rin, b, player, list)
    end

    if rin.numOptions <= 1 and not smokeAdded and not eatAdded then return end
    local eatName = nil
    if #list == 1 then
        pcall(function()
            local it = list[1]
            if it:IsFood() then eatName = it:getCustomMenuOption() or getText("ContextMenu_Eat") end
        end)
    end
    local opt = nil
    if eatName ~= nil and context:getOptionFromName(eatName) ~= nil then
        opt = context:insertOptionAfter(eatName, parentName)
    end
    if opt == nil then opt = context:addOptionOnTop(parentName) end
    context:addSubMenu(opt, rin)
end



if Fishing ~= nil and Fishing.Handler ~= nil and Fishing.Handler.onEquipPrimary ~= nil
    and not Fishing.Handler.bridgeWrapped then
    local original = Fishing.Handler.onEquipPrimary
    Events.OnEquipPrimary.Remove(original)
    Fishing.Handler.onEquipPrimary = function(player, item)
        if not instanceof(player, "IsoPlayer") then return end
        return original(player, item)
    end
    Events.OnEquipPrimary.Add(Fishing.Handler.onEquipPrimary)
    Fishing.Handler.bridgeWrapped = true
    log("fishing handler wrapped")
end










local function containersOf(b)
    local out = {}
    pcall(function()
        local function walk(c, depth)
            out[#out + 1] = c
            if depth >= 3 then return end
            local items = c:getItems()
            for i = 0, items:size() - 1 do
                local it = items:get(i)
                if it ~= nil and instanceof(it, "InventoryContainer") then walk(it:getInventory(), depth + 1) end
            end
        end
        walk(b:getInventory(), 0)
    end)
    return out
end





BridgeInventory.goneContainers = {}
local GONE_HOLD = 600
BridgeInventory.herContainers = nil
BridgeInventory.herContainersOf = nil

function BridgeInventory.forgetBody(b)
    if b == nil then return end
    local list = containersOf(b)
    if BridgeInventory.herContainersOf == b then
        for _, c in ipairs(BridgeInventory.herContainers or {}) do list[#list + 1] = c end
    end
    local main = nil
    pcall(function() main = b:getInventory() end)




    local hers = {}
    for _, c in ipairs(list) do
        local ok = c == main
        if not ok then
            pcall(function()
                local bag = c:getContainingItem()
                local where = bag ~= nil and bag:getContainer() or nil
                ok = bag ~= nil and bag:getWorldItem() == nil
                    and (where == nil or where == main or where:getOutermostContainer() == main)
            end)
        end
        if ok then hers[#hers + 1] = c end
    end
    list = hers



    local untilT = Bridge.time + GONE_HOLD
    for _, c in ipairs(list) do BridgeInventory.goneContainers[c] = untilT end


    for _, c in ipairs(list) do
        if c ~= main then pcall(function() c:clear() end) end
    end
    BridgeInventory.herContainers, BridgeInventory.herContainersOf = nil, nil
    refreshPanels()
    log("body left: " .. tostring(#list) .. " containers closed")
end


function BridgeInventory.goneAction(act)
    local g = BridgeInventory.goneContainers
    local now = Bridge.time or 0
    local gone = false
    pcall(function()
        local a = act.srcContainer ~= nil and g[act.srcContainer] or nil
        local d = act.destContainer ~= nil and g[act.destContainer] or nil
        gone = (a ~= nil and a > now) or (d ~= nil and d > now)
    end)
    return gone
end



function BridgeInventory.bodyArrived(b)
    local now = Bridge.time or 0
    if b ~= nil then
        for _, c in ipairs(containersOf(b)) do
            BridgeInventory.goneContainers[c] = nil
        end
    end
    local keep = {}
    for c, t in pairs(BridgeInventory.goneContainers) do
        if type(t) == "number" and t > now then keep[c] = t end
    end
    BridgeInventory.goneContainers = keep
end

local function skippedItem(item)
    return hasTag(item, "Face") or hasTag(item, "BodyDetail") or hasTag(item, "Muscle")
        or isMuscleItem(item) or isMakeupItem(item)
end

function BridgeInventory.isBodyAppearance(item)
    return hasTag(item, "Face") or hasTag(item, "BodyDetail")
        or hasTag(item, "Muscle") or isMuscleItem(item)
end

function BridgeInventory.snapshot(b, withItems)
    BridgeInventory.herContainers = containersOf(b)
    BridgeInventory.herContainersOf = b
    local out = {}
    local refs = withItems and {} or nil
    local transmog = BridgeTransmog
    local gear = BridgeGear
    local weapon = BridgeWeapon
    pcall(function()
        local primary, secondary = b:getPrimaryHandItem(), b:getSecondaryHandItem()
        local function walk(container, parent)
            local items = container:getItems()
            for i = 0, items:size() - 1 do
                local item = items:get(i)
                if item ~= nil then
                    local rec = BridgeItems.record(item, false)
                    local skip = false
                    if transmog ~= nil then
                        local okFilter, allowed = pcall(transmog.filterRecord, item, rec)
                        if okFilter and allowed == false then skip = true end
                    end
                    if not skip then
                        local okSkip, skipped = pcall(skippedItem, item)
                        if okSkip and skipped then skip = true end
                    end
                    if not skip then
                        if parent == nil then
                            local okWorn, wornNow = pcall(b.isEquippedClothing, b, item)
                            if okWorn then rec.w = wornNow end
                            if weapon ~= nil and weapon.isAssigned(b, item) then rec.as = true end
                            local h = 0
                            if primary ~= nil and item == primary then h = h + 1 end
                            if secondary ~= nil and item == secondary then h = h + 2 end
                            if h > 0 then rec.h = h end
                        else
                            rec.p = parent
                        end
                        if gear ~= nil then
                            local loc = gear.locationOf(b, item)
                            if loc ~= nil then
                                rec.ga = loc
                                local info = gear.attached[item]
                                if info ~= nil and info.type ~= nil and info.type ~= "" then rec.gt = info.type end
                                if info ~= nil and info.providerType ~= nil and info.providerType ~= "" then rec.gp = info.providerType end
                            end
                        end
                        out[#out + 1] = rec
                        if refs ~= nil then refs[#out + 1] = item end
                        local index = #out
                        local okBag, isBag = pcall(item.IsInventoryContainer, item)
                        if okBag and isBag == true then walk(item:getInventory(), index) end
                    end
                end
            end
        end
        walk(b:getInventory(), nil)
    end)
    return out, refs
end

function BridgeInventory.encode(list) return BridgeItems.encode(list) end
function BridgeInventory.decode(text) return BridgeItems.decode(text) end
function BridgeInventory.applyRecord(item, rec) BridgeItems.apply(item, rec) end


function BridgeInventory.restore(b, list)
    if type(BridgeInventory.resetWornBags) == "function" then pcall(BridgeInventory.resetWornBags, b) end
    note("restore " .. tostring(#list))
    if Bridge ~= nil then
        if type(Bridge.invalidateBodyCaches) == "function" then Bridge.invalidateBodyCaches(b) end
        if type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() else Bridge.itemsDirty = true end
    end
    BridgeInventory.restoring = true
    local worn, hands, bag = 0, 0, 0
    local inv = b:getInventory()
    pcall(function() b:setPrimaryHandItem(nil) end)
    pcall(function() b:setSecondaryHandItem(nil) end)
    pcall(function() b:getWornItems():clear() end)
    pcall(function() inv:clear() end)
    BridgeInventory.customKeys[b] = nil

    BridgeWeapon.assignedId = nil
    local made = {}
    local pendingAttach = {}
    for i, rec in ipairs(list) do
        pcall(function()
            local container = inv
            if rec.p ~= nil then
                local parent = made[rec.p]
                if parent ~= nil and parent:IsInventoryContainer() then container = parent:getInventory() end
            end
            local item = BridgeItems.make(container, rec)
            made[i] = item
            if item == nil then return end
            if rec.ga ~= nil then
                pendingAttach[#pendingAttach + 1] = { item = item, loc = rec.ga, type = rec.gt, ptype = rec.gp }
            end
            if container == inv and rec.as and BridgeWeapon.isMelee(item) then
                BridgeWeapon.assignedId = item:getID()
            end
            if container ~= inv then
                bag = bag + 1
            elseif rec.w then
                if BridgeInventory.putOn(b, item) then worn = worn + 1 else bag = bag + 1 end
            elseif (rec.h or 0) > 0 and BridgeWeapon.isMelee(item) then
                if rec.h == 1 or rec.h == 3 then


                    pcall(function()
                        if BridgeWeapon.body ~= b then
                            local keepId = BridgeWeapon.assignedId
                            BridgeWeapon.reset()
                            BridgeWeapon.assignedId = keepId
                            BridgeWeapon.body = b
                        end
                    end)
                    b:setPrimaryHandItem(item)


                    pcall(function()
                        BridgeWeapon.heldId = item:getID()
                        BridgeWeapon.heldAt = Bridge.time
                    end)
                end
                if rec.h == 2 or rec.h == 3 then b:setSecondaryHandItem(item) end
                hands = hands + 1
            else
                bag = bag + 1
            end
        end)
    end
    redress(b)
    pcall(function() BridgeInventory.custom(b, Bridge.store) end)
    if BridgeGear ~= nil then
        for _, p in ipairs(pendingAttach) do
            pcall(function()
                if BridgeGear.slotStill(b, p.item, p.loc) then
                    BridgeGear.attachTo(b, p.item, p.loc, p.type, p.ptype)
                else
                    BridgeGear.attach(b, p.item, true)
                end
            end)
        end
        pcall(function() b:resetModelNextFrame() end)
    end
    BridgeInventory.restoring = nil
    pcall(function() if BridgeGunfight ~= nil then BridgeGunfight.recover(b) end end)
    if BridgeTransmog ~= nil then pcall(BridgeTransmog.rebuild, b, true) end
    return worn, hands, bag
end





function BridgeInventory.dressVisual(b, encoded, rec)
    local list = BridgeItems.decode(encoded or "")
    pcall(function() BridgeInventory.skin(b, rec) end)
    local primary, secondary = nil, nil
    pcall(function()
        local visuals = b:getItemVisuals()
        visuals:clear()
        for _, rec in ipairs(list) do
            if rec.p == nil then
                if rec.w then
                    local shown = rec
                    if BridgeTransmog ~= nil then
                        local visual = BridgeTransmog.visualRecord(rec)
                        if visual == false then
                            shown = nil
                        elseif type(visual) == "table" then
                            shown = visual
                        end
                    end
                    if shown ~= nil then visuals:add(BridgeItems.visual(shown)) end
                elseif rec.h == 1 or rec.h == 3 then
                    primary = rec
                elseif rec.h == 2 then
                    secondary = rec
                end
            end
        end
    end)
    pcall(function() BridgeInventory.addCustomVisuals(b, rec) end)
    local function same(item, rec)
        return item ~= nil and rec ~= nil and item:getFullType() == rec.t
    end
    pcall(function()
        local cur = b:getPrimaryHandItem()
        if primary == nil then
            if cur ~= nil then b:setPrimaryHandItem(nil) end
        elseif not same(cur, primary) then
            cur = instanceItem(primary.t)
            b:setPrimaryHandItem(cur)
        end
        if primary ~= nil and primary.h == 3 then
            b:setSecondaryHandItem(cur)
        elseif secondary == nil then
            if b:getSecondaryHandItem() ~= nil then b:setSecondaryHandItem(nil) end
        elseif not same(b:getSecondaryHandItem(), secondary) then
            b:setSecondaryHandItem(instanceItem(secondary.t))
        end
    end)

    pcall(function() BridgeWeapon.dressGuest(b, list) end)
    pcall(function() b:resetModelNextFrame() end)
    pcall(function() b:resetModel() end)
end





















BridgeInventory.pending = BridgeInventory.pending or {}
BridgeInventory.takes = BridgeInventory.takes or {}
BridgeInventory.taking = BridgeInventory.taking or {}
BridgeInventory.answers = BridgeInventory.answers or {}
BridgeInventory.token = BridgeInventory.token or 0
local WAIT_TICKS = 300
local LATE_TICKS = 3600


function BridgeInventory.itemReachable(item)
    if item == nil then return false end
    local body = Bridge ~= nil and Bridge.body or nil
    if body == nil then return false end
    local owned = false
    pcall(function()
        owned = BridgeTask ~= nil and BridgeTask.U ~= nil
            and BridgeTask.U.ownedByBody(body, item) == true
    end)
    if owned then return true end
    local cont = nil
    pcall(function() cont = item:getContainer() end)
    if cont == nil then return false end
    local sq = nil
    pcall(function()
        local p = cont:getParent()
        if p ~= nil then sq = p:getSquare() end
        if sq == nil then sq = cont:getSourceGrid() end
    end)
    if sq == nil then return false end
    local reach = (BridgeTask ~= nil and BridgeTask.LOOT_RANGE or 1.45) + 0.6
    local ok = false
    pcall(function()
        local dx = body:getX() - (sq:getX() + 0.5)
        local dy = body:getY() - (sq:getY() + 0.5)
        ok = (dx * dx + dy * dy) <= reach * reach
            and math.abs(body:getZ() - sq:getZ()) < 1.5
    end)
    return ok
end

function BridgeInventory.smokeOnHer(item)
    if BridgeTask == nil or BridgeTask.start == nil then return end
    local body = Bridge.body
    local owned = false
    pcall(function() owned = BridgeTask.smokeOwned ~= nil and BridgeTask.smokeOwned(body, item) end)
    if not owned and BridgeWorkSelect ~= nil and type(BridgeWorkSelect.lootTargetForContainer) == "function" then
        local cont = nil
        pcall(function() cont = item:getContainer() end)
        local target = nil
        if cont ~= nil then pcall(function() target = BridgeWorkSelect.lootTargetForContainer(cont, { item }) end) end
        if target ~= nil then
            BridgeTask.nextJob = { kind = "smoke", targets = { { item = item } } }
            local res = BridgeTask.start("lootArea", { target }, nil, { quiet = true })
            if res == "started" then return end
            BridgeTask.nextJob = nil
        end
    end
    BridgeTask.start("smoke", { { item = item } })
end


function BridgeInventory.eatOnHer(item)
    if BridgeTask == nil or type(BridgeTask.start) ~= "function" then return end
    if item == nil then return end
    local body = Bridge.body
    local owned = false
    pcall(function() owned = BridgeTask.U ~= nil and BridgeTask.U.ownedByBody(body, item) == true end)
    if not owned and BridgeWorkSelect ~= nil and type(BridgeWorkSelect.lootTargetForContainer) == "function" then
        local cont = nil
        pcall(function() cont = item:getContainer() end)
        local target = nil
        if cont ~= nil then pcall(function() target = BridgeWorkSelect.lootTargetForContainer(cont, { item }) end) end
        if target ~= nil then
            BridgeTask.nextJob = { kind = "eat", targets = { { item = item } } }
            local res = BridgeTask.start("lootArea", { target }, nil, { quiet = true })
            if res == "started" then return end
            BridgeTask.nextJob = nil
        end
    end
    BridgeTask.start("eat", { { item = item } })
end


function BridgeInventory.inBody(container)
    if BridgeParked ~= nil and BridgeParked.isParked(container) then return true end
    local b = body()
    if b == nil or container == nil then return false end
    local inv = b:getInventory()
    if container == inv then return true end
    local outer = nil
    pcall(function() outer = container:getOutermostContainer() end)
    return outer == inv
end

function BridgeInventory.sourceFor(cont, character)
    if cont == nil then return "container" end
    local playerInv = nil
    if character ~= nil then pcall(function() playerInv = character:getInventory() end) end
    if playerInv ~= nil and cont == playerInv then return "player" end
    local ct = nil
    pcall(function() ct = cont:getType() end)
    if ct == "floor" then return "floor" end
    local dead = false
    if type(instanceof) == "function" then
        pcall(function() dead = instanceof(cont:getParent(), "IsoDeadBody") == true end)
    end
    if dead then return "body" end
    return "container"
end


function BridgeInventory.receive(args)
    if type(args.iseq) == "number" then Bridge.iseq = args.iseq end
    local ids = args.ids
    if type(ids) ~= "table" then ids = (args.id ~= nil) and { args.id } or {} end
    local recs = args.recs
    if type(recs) ~= "table" then recs = (args.rec ~= nil) and { args.rec } or {} end
    local pend = {}
    for i = 1, #ids do
        pend[i] = BridgeInventory.pending[ids[i]]
        BridgeInventory.pending[ids[i]] = nil
    end
    local function answer(ok, why)
        if args.token ~= nil then BridgeInventory.answers[args.token] = { ok = ok, why = why } end
    end
    if BridgeParked ~= nil and BridgeParked.active then
        local ok, err = pcall(function()
            for i = 1, #ids do
                local p = pend[i]
                local dest = BridgeParked.main
                if p ~= nil and p.dest ~= nil and BridgeParked.isParked(p.dest) then dest = p.dest end
                if dest == nil then error("no parked container") end
                local obj = p and p.item or nil
                if obj ~= nil then
                    local old = obj:getContainer()
                    if old ~= nil then old:Remove(obj) end
                    dest:AddItem(obj)
                elseif recs[i] ~= nil then
                    BridgeItems.make(dest, recs[i])
                else
                    error("nothing to put")
                end
            end
        end)
        note("receive parked " .. tostring(#ids) .. " item(s)")
        if not ok then
            answer(false, tostring(err))
            return "parked receive failed: " .. tostring(err)
        end
        answer(true)
        if BridgeHeal ~= nil then BridgeHeal.emptySig = nil end
        refreshPanels()
        pcall(BridgeParked.save)
        return "received " .. tostring(#ids) .. " item(s) parked"
    end
    local b = body()
    if b == nil then

        if #recs > 0 then
            pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "take", { recs = recs, token = -1, returnId = args.id }) end)
        end
        answer(false, "no body")
        return "no body, returned"
    end
    local jobDest = nil
    if args.jobDest == "records" and type(recs) == "table" and #recs > 0
            and BridgeGardening ~= nil and type(BridgeGardening.destForRecs) == "function" then
        pcall(function() jobDest = BridgeGardening.destForRecs(b, recs, b) end)
    end
    local failed = nil
    local failedAt = nil
    local ok, err = pcall(function()
        for i = 1, #ids do
            local p = pend[i]
            local dest = b:getInventory()
            if p ~= nil and p.dest ~= nil and BridgeInventory.inBody(p.dest) then
                dest = p.dest
            elseif p == nil and jobDest ~= nil and recs[i] ~= nil then
                dest = jobDest
            end
            local obj = p and p.item or nil
            if obj ~= nil then
                if BridgeInventory.annotatedMap(obj) then
                    failed = "annotated map blocked"
                    failedAt = i
                    break
                end
                local old = obj:getContainer()
                if old ~= nil then old:Remove(obj) end
                dest:AddItem(obj)
            elseif recs[i] ~= nil then
                if BridgeItems.make(dest, recs[i]) == nil then
                    failed = "no room"
                    failedAt = i
                    break
                end
            else
                failed = "nothing to put"
            end
        end
    end)
    if failed ~= nil then ok, err = false, failed end
    note("receive " .. tostring(#ids) .. " item(s)")
    if not ok then
        local rest = recs
        if failedAt ~= nil then
            rest = {}
            for i = failedAt, #recs do rest[#rest + 1] = recs[i] end
        end
        if #rest > 0 then
            pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "take", { recs = rest, token = -1, returnId = args.id }) end)
        end
        answer(false, tostring(err))
        return "receive failed, returned: " .. tostring(err)
    end
    answer(true)
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end

    if BridgeHeal ~= nil then BridgeHeal.emptySig = nil end
    refreshPanels()
    pcall(function() Bridge.saveOutfit() end)
    return "received " .. tostring(#ids) .. " item(s)"
end



function BridgeInventory.relayGive(h)
    if h == nil or h.character == nil or body() == nil then return end
    local inv = h.character:getInventory()
    local items = {}
    if type(h.group) == "table" then
        for i = 1, #h.group do
            local g = h.group[i]
            local id = nil
            pcall(function() id = g:getID() end)
            local found = nil
            if id ~= nil then pcall(function() found = inv:getItemWithIDRecursiv(id) end) end
            if found ~= nil and not BridgeInventory.annotatedMap(found) then items[#items + 1] = found end
        end
    end
    if #items == 0 then
        local it = h.item
        pcall(function()
            local found = inv:getItemWithIDRecursiv(h.id)
            if found ~= nil then it = found end
        end)
        if it ~= nil and not BridgeInventory.annotatedMap(it) then items[1] = it end
    end
    if #items == 0 then return end
    local dest = h.dest
    if not BridgeInventory.inBody(dest) then dest = body():getInventory() end

    local act = ISInventoryTransferAction:new(h.character, items[1], inv, dest)
    if act.bridgeDir ~= "give" then return end
    if #items > 1 then act.group = items else act.relayId = h.id end

    if h.herLoot ~= nil then act.bridgeHerLoot = h.herLoot
    elseif h.fromFloor then act.bridgeHerLoot = LOOT_ANIM end


    BridgeInventory.markHers(act)

    if h.after ~= nil then act:setOnComplete(h.after.f, h.after.a, h.after.b) end
    note("relay give " .. tostring(#items) .. " item(s)")
    ISTimedActionQueue.addAfter(h.action, act)
end





function BridgeInventory.giveDirect(item, why)
    if BridgeInventory.annotatedMap(item) then return false end
    if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
    local b = body()
    local red = BridgeData.owner()
    if not Bridge.mp or b == nil or red == nil or item == nil then return false end
    local id = nil
    pcall(function()
        local found = red:getInventory():getItemWithIDRecursiv(item:getID())
        if found ~= nil then item, id = found, found:getID() end
    end)
    if id == nil or BridgeInventory.pending[id] ~= nil then return false end
    local dest = BridgeInventory.overflowDest(b, red, item, nil)
    if dest == nil then
        log("her transfer broke off (" .. tostring(why) .. "): no room with her, " .. tostring(item:getType()) .. " stays with the player")
        BridgeInventory.sayFull()
        return false
    end
    BridgeInventory.pending[id] = { item = item, dest = dest }
    local ok = pcall(function() sendClientCommand(red, "Bridge", "give", { id = id }) end)
    log("her transfer broke off (" .. tostring(why) .. "): " .. tostring(item:getType()) .. " given back to her")
    return ok
end

function BridgeInventory.giveFailed(args)
    local ids = args.ids
    if type(ids) ~= "table" then ids = (args.id ~= nil) and { args.id } or {} end
    for i = 1, #ids do
        if ids[i] ~= nil then BridgeInventory.pending[ids[i]] = nil end
    end
    if args.token ~= nil then BridgeInventory.answers[args.token] = { ok = false, why = args.why } end
    if args.why == "carrying too much" or args.why == "snapshot full" then
        pcall(BridgeInventory.notifyCapBlocked)
    end
    BridgeInventory.giveFailSeen = BridgeInventory.giveFailSeen or {}
    if not BridgeInventory.giveFailSeen[args.why] then
        BridgeInventory.giveFailSeen[args.why] = true
        log("give failed: " .. tostring(args.why))
    end
end



function BridgeInventory.took(args)
    if type(args.iseq) == "number" then Bridge.iseq = args.iseq end
    local t = nil
    if args.token ~= nil then
        t = BridgeInventory.takes[args.token]
        BridgeInventory.takes[args.token] = nil
    end
    local items = {}
    if t ~= nil then
        if type(t.items) == "table" then
            for i = 1, #t.items do items[#items + 1] = t.items[i] end
        elseif t.item ~= nil then
            items[1] = t.item
        end
    end
    for i = 1, #items do
        if items[i] ~= nil then BridgeInventory.taking[items[i]] = nil end
    end
    if args.ok and #items > 0 then
        local b = body()
        pcall(function()
            for i = 1, #items do
                local item = items[i]
                if item ~= nil then
                    pcall(function() note("took " .. item:getType()) end)
                    if b ~= nil then
                        if b:getPrimaryHandItem() == item then b:setPrimaryHandItem(nil) end
                        if b:getSecondaryHandItem() == item then b:setSecondaryHandItem(nil) end
                        if b:isEquippedClothing(item) then b:removeWornItem(item) end
                    end
                    local c = item:getContainer()
                    if c ~= nil then c:Remove(item) end
                end
            end
        end)
        if b ~= nil then redress(b) end
        if Bridge ~= nil and type(Bridge.itemsChanged) == "function" then Bridge.itemsChanged() end
        refreshPanels()
        pcall(function() Bridge.saveOutfit() end)
    end
    local late = t ~= nil and t.lateSince ~= nil
    if late then

        log("late answer to take: " .. tostring(args.ok) .. ", item " .. (args.ok and "removed from her" or "stays with her"))
    elseif args.token ~= nil and args.token >= 0 then
        BridgeInventory.answers[args.token] = { ok = args.ok == true, ids = args.ids, id = args.id, why = args.why, direct = args.direct == true }
    end
    if not args.ok then log("take failed: " .. tostring(args.why) .. " n=" .. tostring(#items)) end
end










function BridgeInventory.destRef(c)
    local ref = nil
    pcall(function()
        if c == nil then return end
        local ct = nil
        pcall(function() ct = c:getType() end)
        if ct == "floor" then
            local sq = nil
            pcall(function() sq = c:getSourceGrid() end)
            if sq ~= nil then ref = { kind = "floor", x = sq:getX(), y = sq:getY(), z = sq:getZ() } end
            return
        end
        local vp = nil
        pcall(function() vp = c:getVehiclePart() end)
        if vp ~= nil then
            local veh, pid = nil, nil
            pcall(function() veh = vp:getVehicle() end)
            pcall(function() pid = vp:getId() end)
            if veh ~= nil and pid ~= nil then
                ref = { kind = "veh", v = veh:getId(), p = tostring(pid),
                        x = math.floor(veh:getX()), y = math.floor(veh:getY()), z = math.floor(veh:getZ()) }
                return
            end
        end
        local p = c:getParent()
        if p == nil then return end
        local sq = nil
        pcall(function() sq = p:getSquare() end)
        if sq == nil then pcall(function() sq = c:getSourceGrid() end) end
        if sq == nil then return end
        local idx = -1
        pcall(function() idx = p:getStaticMovingObjectIndex() end)
        if type(idx) == "number" and idx >= 0 then
            ref = { kind = "body", x = sq:getX(), y = sq:getY(), z = sq:getZ(), i = idx }
            return
        end
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            if objs:get(i) == p then
                local n = 0
                pcall(function() n = p:getContainerCount() end)
                for j = 0, n - 1 do
                    if p:getContainerByIndex(j) == c then
                        ref = { kind = "obj", x = sq:getX(), y = sq:getY(), z = sq:getZ(), o = i, c = j }
                        return
                    end
                end
                if p:getContainer() == c then
                    ref = { kind = "obj", x = sq:getX(), y = sq:getY(), z = sq:getZ(), o = i, c = -1 }
                end
                return
            end
        end
    end)
    return ref
end

function BridgeInventory.swapInQueue(character, old, new, current)
    local function swap(t, depth)
        if type(t) ~= "table" or depth > 2 then return end
        for k, v in pairs(t) do
            if v == old then
                t[k] = new
            elseif type(v) == "table" and k ~= "character" and k ~= "action" then
                swap(v, depth + 1)
            end
        end
    end
    pcall(function()
        local q = ISTimedActionQueue.getTimedActionQueue(character)
        for _, a in ipairs(q.queue or {}) do
            if a ~= current and type(a) == "table" then swap(a, 1) end
        end
    end)
    for _, a in ipairs(BridgeQueue ~= nil and BridgeQueue.jobs or {}) do
        if a ~= current and type(a) == "table" then pcall(swap, a, 1) end
    end


    for _, p in pairs(BridgeInventory.pending or {}) do
        if p.dest == old then p.dest = new end
    end
end

BridgeInventory.STACK_MAX = 20
BridgeInventory.LOOT_STACK_MAX = 200

function BridgeInventory.sameStack(container, item, cap)
    local out = {}
    if item == nil then return out end
    out[1] = item
    pcall(function()
        if container == nil then return end
        local full = item:getFullType()
        local list = container:getItems()
        local n = cap or BridgeInventory.STACK_MAX
        for i = 0, list:size() - 1 do
            if #out >= n then break end
            local it = list:get(i)
            if it ~= nil and it ~= item and it:getFullType() == full then out[#out + 1] = it end
        end
    end)
    return out
end

if ISInventoryTransferAction ~= nil and not ISInventoryTransferAction.bridgeWrapped then
    BridgeTransferAction = ISInventoryTransferAction:derive("BridgeTransferAction")
    BridgeTransferAction.__index = BridgeTransferAction



    function BridgeTransferAction:findRelay()
        if self.relayId == nil then return end
        local inv = self.character:getInventory()
        local here = false
        pcall(function() here = self.srcContainer:contains(self.item) and self.srcContainer:getOutermostContainer() == inv end)
        if here then return end
        pcall(function()
            local it = inv:getItemWithIDRecursiv(self.relayId)
            if it ~= nil then
                self.item = it
                self.srcContainer = it:getContainer()
            end
        end)
    end

    function BridgeTransferAction:isValid()
        if self.item == nil or self.srcContainer == nil or self.destContainer == nil then return false end
        local thData = nil
        pcall(function() thData = self.item:getModData() end)
        if type(thData) == "table" and thData.TH_PhantomItem == true then
            return false
        end

        if self.sent then return true end
        if self.relayId ~= nil and not self.started then
            self:findRelay()
            if not self.srcContainer:contains(self.item) then return (self.relayWait or 0) < WAIT_TICKS end
        end
        if not self.srcContainer:contains(self.item) then


            return self.allowMissingItems == true
        end
        local inv = self.character:getInventory()

        if body() == nil and not (BridgeParked ~= nil
            and (BridgeParked.isParked(self.srcContainer) or BridgeParked.isParked(self.destContainer))) then
            return false
        end




        local function room()
            if self.started then return true end
            local ok = true
            pcall(function() ok = self.destContainer:hasRoomFor(self.character, self.item) ~= false end)
            return ok
        end
        if self.bridgeDir == "give" then
            if BridgeInventory.pending[self.item:getID()] ~= nil then return false end
            if self.bridgeSrc == nil and self.srcContainer:getOutermostContainer() ~= inv then return false end
            local srcHers = false
            pcall(function() srcHers = BridgeInventory.inBody(self.srcContainer) or BridgeInventory.isHers(self.srcContainer) end)
            if not srcHers and BridgeInventory.capBlocked() then
                pcall(BridgeInventory.notifyCapBlocked)
                return false
            end
            if not room() then
                pcall(BridgeInventory.sayFull)
                return false
            end
            return true
        elseif self.bridgeDir == "take" then

            local token = BridgeInventory.taking[self.item]
            if token ~= nil then
                local t = BridgeInventory.takes[token]
                local lost = t == nil or (t.lateSince ~= nil and (Bridge.time - t.lateSince) > LATE_TICKS)
                if not lost then return false end

                BridgeInventory.taking[self.item] = nil
                BridgeInventory.takes[token] = nil
            end
            if self.bridgeDrop then return true end
            return self.destContainer:getOutermostContainer() == inv
        end
        return room()
    end

    function BridgeTransferAction:waitToStart()
        if self.relayId == nil then return false end
        self:findRelay()
        if self.srcContainer ~= nil and self.srcContainer:contains(self.item) then return false end
        self.relayWait = (self.relayWait or 0) + (Bridge.dt or 1)
        return self.relayWait < WAIT_TICKS
    end
    function BridgeTransferAction:canMergeAction(action)
        if action == nil or action.Type ~= self.Type then return false end
        if action.srcContainer ~= self.srcContainer or action.destContainer ~= self.destContainer then return false end
        if action.onCompleteFunc ~= nil or self.onCompleteFunc ~= nil then return false end
        if self.relayId ~= nil or action.relayId ~= nil then return false end
        if self.finalDest ~= action.finalDest or self.bridgeDirect ~= action.bridgeDirect then return false end
        return true
    end

    function BridgeTransferAction:bridgeCheckQueueList()
        local q = nil
        pcall(function() q = ISTimedActionQueue.getTimedActionQueue(self.character) end)
        if q == nil or type(q.queue) ~= "table" then return end
        local indexSelf = nil
        for i, a in ipairs(q.queue) do if a == self then indexSelf = i break end end
        if indexSelf == nil then return end
        local index = indexSelf + 1
        while index <= #q.queue do
            local action = q.queue[index]
            local merge = false
            pcall(function()
                merge = self:canMergeAction(action) and action.item ~= nil
                    and action.item:getFullType() == self.item:getFullType()
                    and #(self.group or {}) < BridgeInventory.STACK_MAX
            end)
            if not merge then break end
            self.group = self.group or { self.item }
            self.group[#self.group + 1] = action.item
            table.remove(q.queue, index)
            pcall(function() table.wipe(action) end)
        end
    end

    function BridgeTransferAction:start()
        if self.group == nil then self.group = { self.item } end
        if not self.bridgeOwn then pcall(function() self:bridgeCheckQueueList() end) end
        self.action:setTime(self.maxTime)
        pcall(function() self:startActionAnim() end)
        self.started = true
        if self.bridgeDir == "inner" then return end
        local live = {}
        for i = 1, #self.group do
            local it = self.group[i]
            local here = false
            pcall(function() here = it ~= nil and self.srcContainer:contains(it) end)
            if here then live[#live + 1] = it end
        end
        if #live == 0 then
            self.missing = true
            self.action:setTime(0)
            return
        end
        self.group = live
        pcall(function()
            if self.item == nil or self.item:getContainer() ~= self.srcContainer then self.item = self.group[1] end
        end)
        BridgeInventory.token = BridgeInventory.token + 1
        self.token = BridgeInventory.token
        self.sentTick = Bridge.time
        if self.bridgeDir == "give" then
            local ids = {}
            for i = 1, #self.group do
                local it = self.group[i]
                if not BridgeInventory.annotatedMap(it) then
                    local id = nil
                    pcall(function() id = it:getID() end)
                    if id ~= nil then
                        ids[#ids + 1] = id
                        BridgeInventory.pending[id] = { item = it, dest = self.destContainer }
                    end
                end
            end
            if #ids == 0 then
                self.missing = true
                self.action:setTime(0)
                return
            end
            sendClientCommand(self.character, "Bridge", "give", { ids = ids, token = self.token, srcRef = self.bridgeSrc })
        else
            local recs = {}
            for i = 1, #self.group do
                local it = self.group[i]
                local rec = nil
                pcall(function() rec = BridgeItems.record(it, true) end)
                if rec ~= nil then recs[#recs + 1] = rec end
                BridgeInventory.taking[it] = self.token
            end
            BridgeInventory.takes[self.token] = { items = self.group }

            local destId = nil
            pcall(function()
                local holder = self.destContainer:getContainingItem()
                if holder ~= nil then destId = holder:getID() end
            end)


            local w, h, top = false, nil, false
            pcall(function()
                local b = body()
                if b == nil then
                    if BridgeParked ~= nil and BridgeParked.isParked(self.srcContainer) then
                        local f = BridgeParked.extra[self.item]
                        if f ~= nil then
                            w = f.w == true
                            if f.h ~= nil and f.h ~= 0 then h = f.h end
                        end
                        top = BridgeParked.isRoot(self.srcContainer, self.item)
                    end
                    return
                end
                top = self.item:getContainer() == b:getInventory()
                w = b:isEquippedClothing(self.item) == true
                local hands = 0
                if b:getPrimaryHandItem() == self.item then hands = hands + 1 end
                if b:getSecondaryHandItem() == self.item then hands = hands + 2 end
                if hands > 0 then h = hands end
            end)
            local drop = nil
            if self.bridgeDrop then
                pcall(function()
                    local sq = BridgeInventory.herFloorSquare(self, self.item)
                    if sq == nil then
                        local b = body()
                        if b ~= nil then sq = b:getCurrentSquare() end
                    end
                    if sq ~= nil then drop = { x = sq:getX(), y = sq:getY(), z = sq:getZ() } end
                end)
            end
            sendClientCommand(self.character, "Bridge", "take",
                { recs = recs, token = self.token, dest = destId, w = w, h = h, top = top, drop = drop,
                  destRef = self.bridgeDirect, home = self.bridgeHome == true, deposit = self.bridgeDeposit == true })
        end
        self.sent = true
        pcall(function() self.action:setWaitForFinished(true) end)
    end

    function BridgeTransferAction:update()
        if BridgeInventory.staysGuard(self) then return end
        pcall(function() self.item:setJobDelta(self.action:getJobDelta()) end)

        if self.bridgeHers and BridgeProgress ~= nil then pcall(function() BridgeProgress.show(self.action:getJobDelta()) end) end
        if not self.sent then return end
        local a = BridgeInventory.answers[self.token]
        if a == nil then
            if (Bridge.time - self.sentTick) > WAIT_TICKS then
                log("no answer from server: " .. tostring(self.bridgeDir))

                pcall(function()
                    for i = 1, #(self.group or { self.item }) do
                        local it = self.group[i]
                        if it ~= nil then BridgeInventory.pending[it:getID()] = nil end
                    end
                end)





                local t = BridgeInventory.takes[self.token]
                if t ~= nil then t.lateSince = Bridge.time end
                pcall(function() self.action:forceStop() end)
            end
            return
        end
        if not a.ok then
            self.bridgeRefused = true
            BridgeInventory.answers[self.token] = nil
            pcall(function() self.action:forceStop() end)
            return
        end



        if self.bridgeDir == "take" and self.newItems == nil and not self.bridgeDrop
            and a.direct ~= true then
            local ids = a.ids or (a.id ~= nil and { a.id } or {})
            local got = {}
            for i = 1, #ids do
                local it = nil
                pcall(function() it = self.character:getInventory():getItemWithIDRecursiv(ids[i]) end)
                if it ~= nil then got[#got + 1] = it end
            end
            if #ids > 0 and #got == #ids then
                self.newItems = got
            elseif (Bridge.time - self.sentTick) < WAIT_TICKS then
                return
            end
        end
        if self.bridgeMinTime ~= nil then
            if (Bridge.time - (self.sentTick or Bridge.time)) < self.bridgeMinTime then return end
        end
        BridgeInventory.answers[self.token] = nil
        pcall(function() self.action:forceComplete() end)
    end

    function BridgeTransferAction:stop()
        pcall(function() self.item:setJobDelta(0) end)
        pcall(function() self.action:stopTimedActionAnim() end)
        pcall(function() self.action:setLoopedAction(false) end)
        ISBaseTimedAction.stop(self)
    end

    function BridgeTransferAction:perform()
        pcall(function() self.item:setJobDelta(0) end)
        if self.missing then
            pcall(function() self.action:stopTimedActionAnim() end)
            pcall(function() self.action:setLoopedAction(false) end)
            ISBaseTimedAction.perform(self)
            return
        end
        local group = self.group or { self.item }
        if self.bridgeDir == "inner" then
            local b = body()
            pcall(function()
                for i = 1, #group do
                    local it = group[i]
                    if it ~= nil then
                        pcall(function() note("inner " .. it:getType()) end)
                        if b ~= nil then
                            if b:getPrimaryHandItem() == it then b:setPrimaryHandItem(nil) end
                            if b:getSecondaryHandItem() == it then b:setSecondaryHandItem(nil) end
                            if b:isEquippedClothing(it) then b:removeWornItem(it) end
                        end
                        self.srcContainer:Remove(it)
                        self.destContainer:AddItem(it)
                    end
                end
            end)
            if b ~= nil then redress(b) end
            refreshPanels()
            pcall(function() Bridge.saveOutfit() end)
        end
        local item = self.item
        if self.bridgeDir == "take" and self.newItems ~= nil then
            local news = self.newItems
            for i = 1, #news do
                local old = group[i] or self.item
                BridgeInventory.swapInQueue(self.character, old, news[i], self)
                item = news[i]
            end
            if self.finalDest ~= nil then

                local newItems, finalDest, character = news, self.finalDest, self.character
                local herLoot = nil
                pcall(function() herLoot = BridgeInventory.lootAnimFor(finalDest) end)
                pcall(function()
                    local nextAct = ISInventoryTransferAction:new(character, newItems[1], newItems[1]:getContainer(), finalDest)

                    nextAct.group = newItems
                    nextAct.bridgeReturn = true

                    if herLoot ~= nil then nextAct.bridgeHerLoot = herLoot end
                    BridgeInventory.markHers(nextAct)
                    ISTimedActionQueue.addAfter(self, nextAct)
                end)
            end
        end
        pcall(function() self.action:stopTimedActionAnim() end)
        pcall(function() self.action:setLoopedAction(false) end)
        pcall(function() self.action:setWaitForFinished(false) end)
        if self.onCompleteFunc ~= nil then
            local args = self.onCompleteArgs or {}
            for i = 1, 8 do if args[i] == self.item then args[i] = item end end
            self.onCompleteArgs = args
            pcall(self.onCompleteFunc, args[1], args[2], args[3], args[4], args[5], args[6], args[7], args[8])
        end
        pcall(function()
            if self.bridgeDir == "give" and BridgeInventory.inBody(self.destContainer)
                and not BridgeInventory.inBody(self.srcContainer) then
                local source = BridgeInventory.sourceFor(self.srcContainer, self.character)
                for i = 1, #group do
                    if group[i] ~= nil then BridgeInventory.handed(group[i], source) end
                end
                if Bridge ~= nil and type(Bridge.lootFlushIfIdle) == "function" then
                    Bridge.lootFlushIfIdle(source, self.character, self)
                end
            end
        end)
        pcall(function()
            if BridgeInventory.inBody(self.srcContainer)
                and not BridgeInventory.inBody(self.destContainer) then
                local playerInv = nil
                pcall(function() playerInv = self.character:getInventory() end)
                if playerInv == nil or self.destContainer ~= playerInv then
                    local source = nil
                    if self.bridgeDepositTask then
                        source = self.bridgeHome and "home" or "storage"
                    else
                        local ct = nil
                        pcall(function() ct = self.destContainer:getType() end)
                        if type(ct) == "string" and ct ~= "" then source = ct else source = "container" end
                    end
                    local g = self.group or { self.item }
                    for i = 1, #g do
                        if g[i] ~= nil and Bridge ~= nil and type(Bridge.depositAdd) == "function" then
                            Bridge.depositAdd(source, g[i])
                        end
                    end
                    if Bridge ~= nil and type(Bridge.depositFlushIfIdle) == "function" then
                        Bridge.depositFlushIfIdle(source, self.character, self)
                    end
                end
            end
        end)
        ISBaseTimedAction.perform(self)
    end
    function BridgeInventory.wrapTransfer()
        local originalNew = ISInventoryTransferAction.new
        ISInventoryTransferAction.new = function(self, character, item, srcContainer, destContainer, time)
            local o = originalNew(self, character, item, srcContainer, destContainer, time)

            BridgeInventory.markHers(o)
            if BridgeParked ~= nil and (BridgeParked.isParked(srcContainer) or BridgeParked.isParked(destContainer)) then
                o.stopOnWalk = false
                o.stopOnRun = false
            end
            if not isClient() or self ~= ISInventoryTransferAction or item == nil then return o end
            local fromBody = BridgeInventory.inBody(srcContainer)
            local toBody = BridgeInventory.inBody(destContainer)
            local dir = nil
            if fromBody and toBody then dir = "inner"
            elseif toBody then dir = "give"
            elseif fromBody then dir = "take" end
            if dir == nil then return o end
            local inv = character:getInventory()
            local function carried(c)
                local outer = nil
                pcall(function() outer = c:getOutermostContainer() end)
                return outer == inv
            end
            local room = true
            pcall(function() room = inv:hasRoomFor(character, item) ~= false end)
            if dir == "give" and not carried(srcContainer) then




                local srcRef = BridgeInventory.destRef(srcContainer)
                if srcRef ~= nil then
                    o.bridgeSrc = srcRef
                elseif room then




                local first = originalNew(self, character, item, srcContainer, inv, time)
                local fromFloor = false
                pcall(function() fromFloor = srcContainer:getType() == "floor" end)
                local herLoot = nil
                pcall(function() herLoot = BridgeInventory.lootAnimFor(srcContainer) end)
                local relay = { character = character, item = item, id = item:getID(), dest = destContainer, action = first,
                                fromFloor = fromFloor, herLoot = herLoot }
                first:setOnComplete(BridgeInventory.relayGive, relay)
                first.bridgeRelay = relay
                first.maxTime = -1
                BridgeInventory.markHers(first)
                return first
                end
            end
            setmetatable(o, BridgeTransferAction)
            o.bridgeDir = dir
            o.maxTime = 25
            o.loopedAction = false




            if dir == "give" then
                local equipped, heavy = false, false
                pcall(function() equipped = character:isEquipped(item) end)
                pcall(function() heavy = isForceDropHeavyItem ~= nil and isForceDropHeavyItem(item) end)
                if equipped and not heavy and ISUnequipAction ~= nil then
                    pcall(function()
                        local un = ISUnequipAction:new(character, item, 50)




                        local valid = un.isValid
                        un.isValid = function(self)
                            local fits = true
                            pcall(function() fits = destContainer:hasRoomFor(character, item) ~= false end)
                            if not fits then
                                log("unequip before give skipped: no room for " .. tostring(item:getType()))
                                return false
                            end
                            return valid(self)
                        end
                        ISTimedActionQueue.add(un)
                    end)
                    o.unequipFirst = true
                end
            end
            if dir == "take" and not carried(destContainer) then
                if BridgeInventory.toFloor(o) then


                    o.bridgeDrop = true
                    BridgeInventory.markHers(o)
                else
                    o.finalDest = destContainer
                    o.destContainer = inv



                    o.bridgeDirect = BridgeInventory.destRef(destContainer)
                end
            end
            return o
        end
        ISInventoryTransferAction.bridgeWrapper = ISInventoryTransferAction.new
    end
    BridgeInventory.wrapTransfer()
    ISInventoryTransferAction.bridgeWrapped = true
    log("transfer wrapped for multiplayer")
end

































BridgeInventory.wrapGiveRoom = function()
    if ISInventoryTransferAction == nil or ISInventoryTransferAction.bridgeGiveRoomWrapped then return end
    local inner = ISInventoryTransferAction.isValid
    if inner == nil then return end
    ISInventoryTransferAction.bridgeGiveRoomWrapped = true
    ISInventoryTransferAction.isValid = function(self, ...)
        if BridgeInventory.capBlocked() then
            local srcHers, destHers = false, false
            pcall(function()
                srcHers = self ~= nil and self.srcContainer ~= nil
                    and (BridgeInventory.inBody(self.srcContainer) or BridgeInventory.isHers(self.srcContainer))
                destHers = self ~= nil and self.destContainer ~= nil
                    and (BridgeInventory.inBody(self.destContainer) or BridgeInventory.isHers(self.destContainer))
            end)
            if destHers and not srcHers then
                pcall(BridgeInventory.notifyCapBlocked)
                return false
            end
        end
        local ok = inner(self, ...)
        if ok then return ok end
        local good = false
        local okProbe, errProbe = pcall(function()
            if self ~= nil and self.item ~= nil and self.srcContainer ~= nil and self.destContainer ~= nil
                and self.srcContainer ~= self.destContainer
                and BridgeInventory.isHers(self.destContainer)
                and not BridgeInventory.goneAction(self)
                and self.srcContainer:contains(self.item) then
                if BridgeInventory.roomVerdict(self.destContainer, self.character, self.item) == true then
                    good = true
                    return
                end
                local b = body()
                if b ~= nil then
                    local dest = BridgeInventory.overflowDest(b, self.character, self.item, self.destContainer)
                    if dest ~= nil then
                        self.destContainer = dest
                        good = true
                    end
                end
            end
        end)
        if not okProbe then
            local it, id, src, dest = "?", "?", "?", "?"
            pcall(function() if self ~= nil and self.item ~= nil then it = tostring(self.item:getFullType()) end end)
            pcall(function() if self ~= nil and self.item ~= nil then id = tostring(self.item:getID()) end end)
            pcall(function() if self ~= nil and self.srcContainer ~= nil then src = tostring(self.srcContainer:getType()) end end)
            pcall(function() if self ~= nil and self.destContainer ~= nil then dest = tostring(self.destContainer:getType()) end end)
            pcall(function()
                Bridge.logError("inv.isValid", string.format("item=%s id=%s src=%s dest=%s err=%s",
                    it, id, src, dest, tostring(errProbe)))
            end)
        end
        if good then return true end
        return ok
    end
end
if Events ~= nil and Events.OnGameStart ~= nil and not BridgeInventory.giveRoomHooked then
    BridgeInventory.giveRoomHooked = true
    Events.OnGameStart.Add(function() pcall(BridgeInventory.wrapGiveRoom) end)
end






















local function toFloor(act)
    local yes = false
    pcall(function()
        if act.destContainer ~= nil and act.destContainer:getType() == "floor" then yes = true end
        if act.finalDest ~= nil and act.finalDest:getType() == "floor" then yes = true end
    end)
    return yes
end

BridgeInventory.toFloor = toFloor

function BridgeInventory.markHers(act)
    pcall(function()
        if type(act) == "table" and act.item ~= nil and not (isClient() and toFloor(act) and not act.bridgeDrop)
            and BridgeInventory.herAnimFor(act) ~= nil then
            act.stopOnWalk = false
            act.bridgeStays = true
        end
    end)
    return act
end


function BridgeInventory.staysGuard(act)
    if not act.bridgeStays then return false end

    if act.sent then return false end
    if act.bridgeSeated then return false end
    if not act.bridgeHers and BridgeInventory.takingFromHer(act) then return false end
    local stop, why = false, nil
    pcall(function()
        local chr = act.character
        if not act.bridgeHers then
            if chr:isPlayerMoving() then stop, why = true, "player animates and walks" end
            return
        end
        local b = body()
        if b == nil or Bridge.hiddenSince ~= nil then stop, why = true, "no body" return end

        if not (act.bridgeDepositTask == true or act.bridgeWithdrawTask == true)
            and not playerNear(b, GESTURE_LEAVE) then
            stop, why = true, "player went away" return
        end


        if BridgeFight ~= nil and (BridgeFight.target ~= nil or BridgeFight.state == "swing") then stop, why = true, "fight" return end
        if Bridge.mourning ~= nil then stop, why = true, "mourning" return end
        if Bridge.pose ~= nil then stop, why = true, "pose" return end

        local asn = tostring(b:getActionStateName())
        if asn ~= "idle" and asn ~= "bumped" and asn ~= "walktoward" and asn ~= "pathfind" then
            stop, why = true, "state " .. asn
        end
    end)
    if stop then
        act.bridgeStays = false
        pcall(function() log("her transfer stopped: " .. tostring(why)) end)
        pcall(function() act:forceStop() end)
    end
    return stop
end






function BridgeInventory.keepFloorItem(act)
    pcall(function()
        local src = act.srcContainer
        if src == nil or src:getType() ~= "floor" or src:contains(act.item) then return end
        local wi = act.item:getWorldItem()
        if wi == nil or wi:getSquare() == nil then return end
        src:AddItem(act.item)
    end)
end

function BridgeInventory.takingFromHer(act)
    if act == nil or act.srcContainer == nil or act.destContainer == nil then return false end
    if act.srcContainer == act.destContainer then return false end
    local srcHers, destHers = false, false
    pcall(function() srcHers = BridgeInventory.inBody(act.srcContainer) end)
    pcall(function() destHers = BridgeInventory.inBody(act.destContainer) end)
    if srcHers or destHers then return srcHers and not destHers end
    local g = BridgeInventory.goneContainers
    return g[act.srcContainer] ~= nil and g[act.destContainer] == nil
end

if ISInventoryTransferAction ~= nil and not ISInventoryTransferAction.bridgeStaysWrapped then
    local isValid = ISInventoryTransferAction.isValid
    if isValid ~= nil then
        ISInventoryTransferAction.isValid = function(self, ...)
            if BridgeShower ~= nil and BridgeShower.showing ~= nil and BridgeShower.showing()
                    and (BridgeInventory.isHers(self.srcContainer) or BridgeInventory.isHers(self.destContainer)) then
                return false
            end
            local mine = false
            if self.srcContainer ~= nil then
                pcall(function() mine = BridgeInventory.inBody(self.srcContainer) end)
            end
            if not mine and self.destContainer ~= nil then
                pcall(function() mine = BridgeInventory.inBody(self.destContainer) end)
            end
            if mine and BridgeGunfight ~= nil and type(BridgeGunfight.interruptReload) == "function" then
                pcall(BridgeGunfight.interruptReload, body(), "inventory transfer")
            end
            if BridgeInventory.goneAction(self) and not BridgeInventory.takingFromHer(self) then return false end
            if self.bridgeStays then BridgeInventory.keepFloorItem(self) end
            if BridgeParked ~= nil and BridgeParked.active and not isClient()
                and (BridgeParked.isParked(self.srcContainer) or BridgeParked.isParked(self.destContainer)) then
                if self.item == nil or self.srcContainer == nil or self.destContainer == nil then return false end
                if BridgeParked.locked[self.item] then return false end
                local here = false
                pcall(function() here = self.srcContainer:contains(self.item) end)
                if here then
                    if BridgeParked.isParked(self.destContainer) then
                        local room = true
                        pcall(function() room = self.destContainer:hasRoomFor(self.character, self.item) ~= false end)
                        if not room then return false end
                    end
                    return true
                end
            end
            return isValid(self, ...)
        end
    end


    local canMerge = ISInventoryTransferAction.canMergeAction
    if canMerge ~= nil then
        ISInventoryTransferAction.canMergeAction = function(self, action)
            if not canMerge(self, action) then return false end
            local mine, other = false, false
            pcall(function() mine = BridgeInventory.herAnimFor(self) ~= nil end)
            pcall(function() other = BridgeInventory.herAnimFor(action) ~= nil end)
            return mine == other
        end
    end
    ISInventoryTransferAction.bridgeStaysWrapped = true
end




function BridgeInventory.herFloorSquare(act, item)
    local b = body()
    if b == nil then return nil end
    local found = nil
    pcall(function()
        local cur = b:getCurrentSquare()
        if cur == nil then return end
        local function ok(sq)
            if sq == nil or not sq:TreatAsSolidFloor() or sq:isSolid() or sq:isSolidTrans() then return false end
            if sq ~= cur then
                if cur:isBlockedTo(sq) or cur:isWindowTo(sq) then return false end
                if cur:HasStairs() ~= sq:HasStairs() then return false end
                if cur:HasStairs() and not cur:isSameStaircase(sq:getX(), sq:getY(), sq:getZ()) then return false end
            end
            return act:floorHasRoomFor(sq, item)
        end
        if ok(cur) then found = cur return end
        local x, y, z = cur:getX(), cur:getY(), cur:getZ()
        for dy = -1, 1 do
            for dx = -1, 1 do
                if (dx ~= 0 or dy ~= 0) and found == nil then
                    local sq = getCell():getGridSquare(x + dx, y + dy, z)
                    if ok(sq) then found = sq end
                end
            end
        end
    end)
    return found
end

if ISInventoryTransferAction ~= nil and ISInventoryTransferAction.getNotFullFloorSquare ~= nil
    and not ISInventoryTransferAction.bridgeFloorSquareWrapped then
    local getNotFull = ISInventoryTransferAction.getNotFullFloorSquare
    ISInventoryTransferAction.getNotFullFloorSquare = function(self, item, ...)

        if self.bridgeStays and self.bridgeHers ~= false and not isClient() and toFloor(self) then
            local sq = BridgeInventory.herFloorSquare(self, item)
            if sq ~= nil then return sq end
        end
        return getNotFull(self, item, ...)
    end
    ISInventoryTransferAction.bridgeFloorSquareWrapped = true
end






function BridgeInventory.transferPending(b)
    local pending, why = false, "?"
    if b == nil then why = "no body"
    elseif Bridge.hiddenSince ~= nil then why = "hidden"
    elseif not playerNear(b, GESTURE_LEAVE) then why = "player far"
    else
        why = "check failed"
        pcall(function()
            local red = BridgeData.owner()

            local a = BridgeQueue ~= nil and BridgeQueue.jobs[1] or nil
            local n = BridgeQueue ~= nil and #BridgeQueue.jobs or 0
            local q = nil
            if a == nil then
                q = ISTimedActionQueue.getTimedActionQueue(red)
                a = q ~= nil and q.queue ~= nil and q.queue[1] or nil
                n = q ~= nil and q.queue ~= nil and #q.queue or 0
            end
            if a == nil then why = "queue empty" return end
            if a.bridgeStays and a.bridgeHers ~= false then
                local anim = BridgeInventory.herAnimFor(a)
                why = string.format("first %s own=%s stays=%s hers=%s anim=%s n=%d", tostring(a.Type), tostring(a.bridgeOwn),
                    tostring(a.bridgeStays), tostring(a.bridgeHers), tostring(anim), n)
                if anim ~= nil then pending = true end
            else
                why = "not hers"
            end
        end)
    end

    if pending ~= BridgeInventory.pendingLogged then
        BridgeInventory.pendingLogged = pending
        log("transfer pending " .. tostring(pending) .. ": " .. tostring(why))
    end
    BridgeInventory.pendingWhy = why
    return pending
end


if ISInventoryTransferAction ~= nil and ISInventoryTransferAction.startActionAnim ~= nil
    and not ISInventoryTransferAction.bridgeLootWrapped then
    local startActionAnim = ISInventoryTransferAction.startActionAnim
    ISInventoryTransferAction.startActionAnim = function(self, ...)
        local hers = false
        pcall(function()
            local anim = BridgeInventory.herAnimFor(self)
            hers = anim ~= nil and BridgeInventory.lootFor(self, anim)
        end)
        if not hers and self.bridgeOwn and self.onCompleteFunc == nil then

            self.bridgeHers = false
            pcall(function() self:forceStop() end)
            return
        end
        if not hers then

            if self.bridgeHers then
                self.bridgeHers = false
                pcall(function() self.action:setUseProgressBar(true) end)
                self.useProgressBar = true
            end
            return startActionAnim(self, ...)
        end
        self.bridgeHers = true

        if BridgeProgress ~= nil then pcall(function() BridgeProgress.takeOver(self) end) end

        pcall(function()
            self.item:setJobType(getText("IGUI_MovingToContainer"))
            self.jobType = self.item:getJobType() .. ": " .. self.item:getName()
        end)



        pcall(function()
            local chr, src, dst = self.character, self.srcContainer, self.destContainer
            if src == chr:getInventory() then
                if not dst:isInCharacterInventory(chr) then self.bridgeSelect = dst end
            elseif src:isInCharacterInventory(chr) then
                if dst ~= chr:getInventory() then self.bridgeSelect = dst end
            elseif dst:isInCharacterInventory(chr) then
                self.bridgeSelect = src
            end
        end)
    end
    ISInventoryTransferAction.bridgeLootWrapped = true
end

















BridgeInventory.bwoMarks = BridgeInventory.bwoMarks or {}

function BridgeInventory.notStolen(act)
    if type(BWOScheduler) ~= "table" then return end
    pcall(function()
        if not BridgeInventory.inBody(act.srcContainer) then return end
        local function mark(it)
            if it == nil or BridgeInventory.bwoMarks[it] ~= nil then return end
            local md = it:getModData()
            BridgeInventory.bwoMarks[it] = { had = md.BWO ~= nil, bought = md.BWO ~= nil and md.BWO.bought or nil }
            if md.BWO == nil then md.BWO = { stolen = false } end
            md.BWO.bought = true
        end
        mark(act.item)
        for _, q in ipairs(act.queueList or {}) do
            for _, it in ipairs(q.items or {}) do mark(it) end
        end
        for _, a in ipairs(BridgeInventory.queuedActions()) do
            if a ~= act and a.srcContainer == act.srcContainer and a.destContainer == act.destContainer then
                mark(a.item)
                for _, q in ipairs(a.queueList or {}) do
                    for _, it in ipairs(q.items or {}) do mark(it) end
                end
            end
        end
    end)
end


function BridgeInventory.restoreBought()
    for it, prev in pairs(BridgeInventory.bwoMarks) do
        local gone = true
        pcall(function() gone = not BridgeInventory.inBody(it:getContainer()) end)
        if gone then
            pcall(function()
                local md = it:getModData()
                if not prev.had then md.BWO = nil elseif md.BWO ~= nil then md.BWO.bought = prev.bought end
            end)
            BridgeInventory.bwoMarks[it] = nil
        end
    end
end


if Events ~= nil and Events.OnGameStart ~= nil and not BridgeInventory.bwoHooked then
    BridgeInventory.bwoHooked = true
    Events.OnGameStart.Add(function()
        if Events.OnInventoryTransferActionPerform ~= nil then
            Events.OnInventoryTransferActionPerform.Add(function() pcall(BridgeInventory.restoreBought) end)
        end
    end)
end


local function reselect(act)
    if act.bridgeSelect == nil then return end
    local loot = nil
    pcall(function() loot = getPlayerLoot(act.character:getPlayerNum()) end)
    if loot == nil then return end
    pcall(function() loot:selectButtonForContainer(act.bridgeSelect) end)
end




if ISTransferAction ~= nil and ISTransferAction.transferItem ~= nil and not ISTransferAction.bridgeLanternWrapped then
    ISTransferAction.bridgeLanternWrapped = true
    local transferItem = ISTransferAction.transferItem
    ISTransferAction.transferItem = function(self, character, item, srcContainer, destContainer, ...)

        if BridgeInventory.lanternSet then
            BridgeInventory.lanternSet = nil
            rawset(ISTransferAction, "item", nil)
        end
        local lit = false
        pcall(function()
            lit = self == ISTransferAction and item ~= nil and item:getType() == "Lantern_HurricaneLit"
                and (BridgeInventory.inBody(srcContainer) or BridgeInventory.inBody(destContainer))
        end)
        if not lit then return transferItem(self, character, item, srcContainer, destContainer, ...) end
        local prev = rawget(ISTransferAction, "item")
        rawset(ISTransferAction, "item", item)
        BridgeInventory.lanternSet = true
        local res = transferItem(self, character, item, srcContainer, destContainer, ...)
        rawset(ISTransferAction, "item", prev)
        BridgeInventory.lanternSet = nil
        log("lit lantern put out on transfer: " .. tostring(res ~= nil and res:getType() or nil))
        return res
    end
end

BridgeInventory.outfitSaveFirst = nil
BridgeInventory.outfitSaveLast = nil


function BridgeInventory.requestOutfitSave()
    if BridgeInventory.outfitSaveFirst == nil then BridgeInventory.outfitSaveFirst = Bridge.time end
    BridgeInventory.outfitSaveLast = Bridge.time
end


function BridgeInventory.clearOutfitSave()
    BridgeInventory.outfitSaveFirst = nil
    BridgeInventory.outfitSaveLast = nil
end


function BridgeInventory.outfitSaveTick()
    if BridgeInventory.outfitSaveFirst == nil then return end
    if not Bridge.alive() or Bridge.kind ~= "zombie" or (BridgeParked ~= nil and BridgeParked.active) then
        BridgeInventory.clearOutfitSave()
        return
    end
    local now = Bridge.time or 0
    local quiet = (now - (BridgeInventory.outfitSaveLast or now)) >= 30
    local capped = (now - BridgeInventory.outfitSaveFirst) >= 300
    if not quiet and not capped then return end
    local ok = Bridge.saveOutfit()
    if ok then
        if BridgeBackup ~= nil and BridgeBackup.flushNow ~= nil then pcall(BridgeBackup.flushNow) end
    elseif Bridge.verbose then
        log("deferred outfit save refused")
    end
    BridgeInventory.clearOutfitSave()
end


if ISInventoryTransferAction ~= nil and ISInventoryTransferAction.perform ~= nil
    and not ISInventoryTransferAction.bridgeSelectWrapped then
    local perform = ISInventoryTransferAction.perform
    ISInventoryTransferAction.perform = function(self, ...)
        BridgeInventory.notStolen(self)

        local hers = false
        pcall(function()
            hers = BridgeInventory.inBody(self.srcContainer) or BridgeInventory.inBody(self.destContainer)
        end)
        local r = perform(self, ...)
        reselect(self)

        pcall(function()
            if self.item ~= nil and BridgeInventory.inBody(self.destContainer)
                and not BridgeInventory.inBody(self.srcContainer) then
                local source = BridgeInventory.sourceFor(self.srcContainer, self.character)
                BridgeInventory.handed(self.item, source)
                if Bridge ~= nil and type(Bridge.lootFlushIfIdle) == "function" then
                    Bridge.lootFlushIfIdle(source, self.character, self)
                end
            end
        end)

        pcall(function()
            if BridgeInventory.inBody(self.srcContainer)
                and not BridgeInventory.inBody(self.destContainer) then
                local playerInv = nil
                pcall(function() playerInv = self.character:getInventory() end)
                if playerInv == nil or self.destContainer ~= playerInv then
                    local source = nil
                    if self.bridgeDepositTask then
                        source = self.bridgeHome and "home" or "storage"
                    else
                        local ct = nil
                        pcall(function() ct = self.destContainer:getType() end)
                        if type(ct) == "string" and ct ~= "" then source = ct else source = "container" end
                    end
                    local g = self.group or { self.item }
                    for i = 1, #g do
                        if g[i] ~= nil and Bridge ~= nil and type(Bridge.depositAdd) == "function" then
                            Bridge.depositAdd(source, g[i])
                        end
                    end
                    if Bridge ~= nil and type(Bridge.depositFlushIfIdle) == "function" then
                        Bridge.depositFlushIfIdle(source, self.character, self)
                    end
                end
            end
        end)



        if hers and Bridge ~= nil and not Bridge.mp then
            pcall(function()
                if Bridge.alive() and Bridge.kind == "zombie" then
                    BridgeInventory.dropGone(Bridge.body)
                end
            end)
            if BridgeParked ~= nil then pcall(BridgeParked.save) end
            pcall(function()
                if Bridge.alive() and Bridge.kind == "zombie"
                    and not (BridgeParked ~= nil and BridgeParked.active) then
                    BridgeInventory.requestOutfitSave()
                end
            end)
        end

        if BridgeHeal ~= nil and BridgeInventory.inBody(self.destContainer) then BridgeHeal.emptySig = nil end
        return r
    end
    ISInventoryTransferAction.bridgeSelectWrapped = true
end






if ISInventoryTransferAction ~= nil and ISInventoryTransferAction.update ~= nil
    and not ISInventoryTransferAction.bridgeMoodWrapped then
    local update = ISInventoryTransferAction.update
    ISInventoryTransferAction.update = function(self, ...)


        if BridgeInventory.goneAction(self) and not BridgeInventory.takingFromHer(self) then
            pcall(function() self:forceStop() end)
            return
        end
        if BridgeInventory.staysGuard(self) then return end
        local stats, u0, s0 = nil, nil, nil
        if self.bridgeHers then
            pcall(function()
                stats = self.character:getStats()
                u0 = stats:get(CharacterStat.UNHAPPINESS)
                s0 = stats:get(CharacterStat.STRESS)
            end)
        end
        local r = update(self, ...)
        reselect(self)
        if self.bridgeHers and BridgeProgress ~= nil then pcall(function() BridgeProgress.show(self.action:getJobDelta()) end) end
        if stats ~= nil and u0 ~= nil then
            pcall(function()
                local du = stats:get(CharacterStat.UNHAPPINESS) - u0
                if du > 0 then stats:add(CharacterStat.UNHAPPINESS, -du) end
                local ds = stats:get(CharacterStat.STRESS) - s0
                if ds > 0 then stats:add(CharacterStat.STRESS, -ds) end
            end)
        end
        return r
    end
    ISInventoryTransferAction.bridgeMoodWrapped = true
end





local function isHerMain(container)
    local b = body()
    local yes = false
    pcall(function() yes = b ~= nil and container ~= nil and container == b:getInventory() end)
    return yes, b
end

local function stillHers(item)
    if item == nil then return false end
    local hers = false
    pcall(function() hers = BridgeInventory.inBody(item:getContainer()) == true end)
    return hers
end

function BridgeInventory.wrapEmptyFluid()
    if ISFluidContainerMenu == nil or ISFluidContainerMenu.emptyFluidContainer == nil
            or ISFluidContainerMenu.bridgeEmptyWrapped then
        return
    end
    local empty = ISFluidContainerMenu.emptyFluidContainer
    ISFluidContainerMenu.emptyFluidContainer = function(playerObj, container)
        local item = nil
        pcall(function()
            local o = container ~= nil and container:getOwner() or nil
            if o ~= nil and instanceof(o, "InventoryItem") then item = o end
        end)
        if item ~= nil and stillHers(item) and BridgeTask ~= nil and BridgeTask.start ~= nil then
            local res = BridgeTask.start("emptyFluid", {}, nil, { items = { item } })
            log("empty hers job: " .. tostring(res) .. " (" .. tostring(item:getName()) .. ")")
            return
        end
        return empty(playerObj, container)
    end
    ISFluidContainerMenu.bridgeEmptyWrapped = true
end

function BridgeInventory.wrapLootControls()
    BridgeInventory.wrapEmptyFluid()
    if ISInventoryPane ~= nil and ISInventoryPane.lootAll ~= nil and not ISInventoryPane.bridgeLootAllWrapped then
        local lootAll = ISInventoryPane.lootAll
        ISInventoryPane.lootAll = function(self, ...)
            if BridgeParked ~= nil and BridgeParked.isParked(self.inventory) then
                return BridgeParked.lootAll(self)
            end
            local hers, b = isHerMain(self.inventory)
            if not hers then return lootAll(self, ...) end
            local playerObj = getSpecificPlayer(self.player)
            local playerInv = getPlayerInventory(self.player).inventory
            local items = {}
            if luautils.walkToContainer(self.inventory, self.player) then
                local it = self.inventory:getItems()
                for i = 0, it:size() - 1 do
                    local item = it:get(i)
                    local heavy = false
                    pcall(function() heavy = isForceDropHeavyItem(item) end)
                    if not item:isUnwanted(playerObj) and not heavy and not BridgeInventory.keepOnHer(b, item) then
                        items[#items + 1] = item
                    end
                end
                if #items > 0 then self:transferItemsByWeight(items, playerInv) end
            end
            self.selected = {}
            pcall(function() getPlayerLoot(self.player).inventoryPane.selected = {} end)
            pcall(function() getPlayerInventory(self.player).inventoryPane.selected = {} end)
        end
        ISInventoryPane.bridgeLootAllWrapped = true
    end
    local toFloor = ISLootWindowObjectControlHandler_MoveToFloor
    if toFloor ~= nil and toFloor.perform ~= nil and not toFloor.bridgeWrapped then
        local perform = toFloor.perform
        toFloor.perform = function(self, ...)
            local hers, b = isHerMain(self.container)
            if not hers then return perform(self, ...) end
            if isGamePaused() then return end
            local items = {}
            local list = self.container:getItems()
            for i = 1, list:size() do
                local item = list:get(i - 1)
                if not BridgeInventory.keepOnHer(b, item) then items[#items + 1] = item end
            end
            if #items > 0 then
                ISInventoryPaneContextMenu.onMoveItemsTo(items, ISInventoryPage.GetFloorContainer(self.playerNum), self.playerNum)
            end
        end
        toFloor.bridgeWrapped = true
    end
    local same = ISLootWindowObjectControlHandler_TakeSameType
    if same ~= nil and same.getItemsToTransfer ~= nil and not same.bridgeWrapped then
        local getItems = same.getItemsToTransfer
        same.getItemsToTransfer = function(self, ...)
            local list, map = getItems(self, ...)
            local hers, b = isHerMain(self.container)
            if not hers then return list, map end
            local outList, outMap = {}, {}
            for _, item in ipairs(list or {}) do
                if not BridgeInventory.keepOnHer(b, item) then
                    outList[#outList + 1] = item
                    outMap[item] = true
                end
            end
            return outList, outMap
        end
        same.bridgeWrapped = true
    end



    local menu = ISInventoryPaneContextMenu
    if menu ~= nil and menu.onInspectClothing ~= nil and menu.onInspectClothingUI ~= nil and not menu.bridgeInspectWrapped then
        local inspect = menu.onInspectClothing
        menu.onInspectClothing = function(playerObj, clothing, ...)
            local hers = false
            pcall(function() hers = BridgeInventory.inBody(clothing:getContainer()) end)
            if hers then return menu.onInspectClothingUI(playerObj, clothing) end
            return inspect(playerObj, clothing, ...)
        end
        menu.bridgeInspectWrapped = true
    end





    if ISGarmentUI ~= nil and ISGarmentUI.update ~= nil and not ISGarmentUI.bridgeWrapped then
        local update = ISGarmentUI.update
        ISGarmentUI.update = function(self, ...)
            local hers = false
            pcall(function()
                local equipped = BridgeEquip ~= nil and BridgeEquip.instance ~= nil
                hers = self.clothing ~= nil and (BridgeInventory.shown == true or equipped)
                    and BridgeInventory.inBody(self.clothing:getContainer())
            end)
            if hers and ISCollapsableWindow ~= nil and ISCollapsableWindow.update ~= nil then
                return ISCollapsableWindow.update(self, ...)
            end
            return update(self, ...)
        end
        ISGarmentUI.bridgeWrapped = true
    end
end
BridgeInventory.wrapLootControls()
Events.OnGameStart.Add(BridgeInventory.wrapLootControls)

Events.OnRefreshInventoryWindowContainers.Add(BridgeInventory.onRefresh)
Events.OnFillInventoryObjectContextMenu.Add(BridgeInventory.onFill)
log("loaded v9")
