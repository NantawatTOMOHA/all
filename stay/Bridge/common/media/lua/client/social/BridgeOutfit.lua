Bridge = Bridge or {}
local CFG = Bridge.CFG
local log = Bridge.log
local vlog = Bridge.vlog
local warn = Bridge.warn
local split = Bridge.split
local decode = Bridge.decode
local dist2d = Bridge.dist2d
local ownerNearBody = Bridge.ownerNearBody
local tail = Bridge.tail
local isFragment = Bridge.isFragment
local sigOf = Bridge.sigOf
local perfAge = Bridge.perfAge
local bodyCacheOn = Bridge.bodyCacheOn
local zombieBodyVar = Bridge.zombieBodyVar
local zombieOutfitId = Bridge.zombieOutfitId
local aliveUncached = Bridge.aliveUncached
local engineState = Bridge.engineState
local traceState = Bridge.traceState
local handProbe = Bridge.handProbe
local probeT = Bridge.probeT
local probeAdd = Bridge.probeAdd
local setWant = Bridge.setWant
local outfitStore = Bridge.outfitStore
local checkInventoryWarning = Bridge.checkInventoryWarning
local updatePlayerBody = Bridge.updatePlayerBody
local carTick = Bridge.carTick
local driveTick = Bridge.driveTick

local function logSnapshotState(key, text)
    Bridge.snapshotLogSeen = Bridge.snapshotLogSeen or {}
    if Bridge.snapshotLogSeen[key] then return end
    Bridge.snapshotLogSeen[key] = true
    log(text)
end

function Bridge.saveOutfit(encoded, force)
    if not Bridge.alive() or Bridge.kind ~= "zombie" then return false end
    local md = outfitStore()
    if md == nil then return false end

    if not force and Bridge.redressedByGame(Bridge.body) then
        logSnapshotState("redressed", "snapshot skipped: body re-dressed by the game")
        return false
    end
    local snapList = nil
    if encoded == nil then
        local snapOk, snap, list = pcall(function()
            local l
            if type(Bridge.snapshotBodyFor) == "function" then
                l = Bridge.snapshotBodyFor(Bridge.body)
            else
                l = BridgeInventory.snapshot(Bridge.body)
            end
            return BridgeInventory.encode(l), l
        end)
        if not snapOk then
            log("snapshot failed: " .. tostring(snap))
            return false
        end
        encoded = snap
        snapList = list
    end
    checkInventoryWarning()
    local saved = BridgeItems.get(md)
    if not force and type(saved) == "string" and saved ~= "" and md.saved == 1 then
        if encoded == "" then
            logSnapshotState("empty", "snapshot refused: empty while a save exists (kept last)")
            return false
        end
        if BridgeItems.truncated == true then
            logSnapshotState("truncated", "snapshot refused: truncated while a save exists (kept last)")
            return false
        end
    end
    local ok = pcall(function()
        BridgeItems.set(md, encoded)
        md.saved = 1
        md.cut = (BridgeItems.truncated == true) and 1 or nil


        if Bridge.mp and not force then sendClientCommand(BridgeData.owner(), "Bridge", "outfit", { items = BridgeItems.store(encoded), iseq = Bridge.iseq }) end
    end)
    if ok then
        Bridge.itemsSeen = encoded
        Bridge.itemsSavedTick = Bridge.time
        Bridge.itemsSpentAt = nil
        local snapSig, snapN = nil, nil
        if snapList ~= nil and BridgeItems.truncated ~= true then
            pcall(function()
                snapN = #snapList
                snapSig = BridgeItems.signature(snapList)
            end)
            pcall(function() Bridge.noteWornList(snapList) end)
        else
            pcall(function()
                local list = BridgeItems.decode(encoded)
                snapN = #list
                snapSig = BridgeItems.signature(list)
            end)
            pcall(function() Bridge.noteWorn(encoded) end)
        end
        if snapSig ~= nil then Bridge.itemsSign = snapSig end
        if not Bridge.mp and BridgeBackup ~= nil then pcall(BridgeBackup.noteItems, Bridge.body, encoded, snapSig, snapN) end
    end
    return ok
end

function Bridge.noteWorn(encoded)
    Bridge.noteWornList(BridgeItems.decode(encoded or ""))
end

function Bridge.noteWornList(list)
    local now = {}
    for _, r in ipairs(list or {}) do
        if r.p == nil and r.w then now[#now + 1] = r.t end
    end
    table.sort(now)
    local was = Bridge.wornTypes
    Bridge.wornTypes = now
    if was == nil then return end
    local have = {}
    for _, t in ipairs(now) do have[t] = (have[t] or 0) + 1 end
    local lost = {}
    for _, t in ipairs(was) do
        if (have[t] or 0) > 0 then have[t] = have[t] - 1 else lost[#lost + 1] = t end
    end
    if #lost > 0 then
        log("worn lost: " .. table.concat(lost, ",") .. " now=" .. table.concat(now, ",")
            .. " last=" .. tostring(Bridge.lastItemAction) .. " result=" .. tostring(Bridge.result))

        if #lost >= 2 then
            local b, info = Bridge.body, "?"
            pcall(function()
                info = string.format("init=%s random=%s pid=%s outfit=%s touched=%s state=%s z=%.1f car=%s visuals=%s",
                    tostring(b:isPersistentOutfitInit()), tostring(b:shouldDressInRandomOutfit()),
                    tostring(b:getPersistentOutfitID()), tostring(b:getOutfitName()), tostring(Bridge.touched[b]),
                    tostring(b:getActionStateName()), b:getZ(), tostring(b:getVehicle() ~= nil),
                    tostring(b:getItemVisuals():size()))
            end)
            log("worn lost at once: " .. info)
        end
    end
end

local function skinOf(b)
    local okHv, hv = pcall(b.getHumanVisual, b)
    if not okHv or hv == nil then return nil end
    local okSkin, skin = pcall(hv.getSkinTexture, hv)
    if okSkin then return skin end
    return nil
end

local function collectWorn(b, list)
    local worn = b:getWornItems()
    if worn == nil then return end
    for i = 0, worn:size() - 1 do
        local item = worn:getItemByIndex(i)
        if item ~= nil then list[#list + 1] = item end
    end
end

local function wornNow(b)
    local list = {}
    pcall(collectWorn, b, list)
    return list
end

local function visualCount(b)
    local vis = b:getItemVisuals()
    if vis == nil then return nil end
    return vis:size()
end

local function wornCount(b)
    local worn = b:getWornItems()
    if worn == nil then return nil end
    return worn:size()
end

function Bridge.keepWorn(b)
    Bridge.wornKeep = wornNow(b)
    Bridge.wornKeepBody = b
    Bridge.wornKeepSkin = skinOf(b) == BridgeData.skinOf(Bridge.store)
    Bridge.wornKeepVisuals = 0
    pcall(function() Bridge.wornKeepVisuals = b:getItemVisuals():size() end)
end

function Bridge.redressedByGame(b)
    if b == nil or Bridge.wornKeepBody ~= b then return false end
    local skin, now = skinOf(b), wornNow(b)
    return Bridge.wornKeepSkin and skin ~= BridgeData.skinOf(Bridge.store) and #now < #(Bridge.wornKeep or {}), now, skin
end

function Bridge.guardOutfit(b)
    if b == nil then return false end
    if Bridge.wornKeepBody ~= b then
        Bridge.keepWorn(b)
        return false
    end
    local hit, now, skin = Bridge.redressedByGame(b)
    if hit then
        local okM, marked = pcall(function() return b:getVariableBoolean(CFG.BODY.VAR) end)
        log(string.format("guardOutfit re-dress: skin=%s marked=%s", tostring(skin), tostring(okM and marked)))
    end
    if not hit then
        local visuals = -1
        pcall(function() visuals = b:getItemVisuals():size() end)

        if Bridge.wornKeepSkin and skin ~= BridgeData.skinOf(Bridge.store) and visuals == 0 and (Bridge.wornKeepVisuals or 0) > 0 and #now >= 1 then
            pcall(function() BridgeInventory.skin(b, outfitStore()) end)
            pcall(function() BridgeInventory.redress(b, true) end)
            Bridge.engineRedress = (Bridge.engineRedress or 0) + 1
            log(string.format("body look wiped by the game (skin %s): worn %d kept, look back", tostring(skin), #now))
            Bridge.keepWorn(b)
            return true
        end
        Bridge.wornKeep = now
        Bridge.wornKeepSkin = skin == BridgeData.skinOf(Bridge.store)
        Bridge.wornKeepVisuals = visuals
        return false
    end
    local keep = Bridge.wornKeep or {}
    local inv = b:getInventory()
    local back = 0
    for _, item in ipairs(keep) do
        pcall(function()
            if item:getContainer() == inv and not b:isEquippedClothing(item) and BridgeInventory.putOn(b, item) then
                back = back + 1
            end
        end)
    end
    pcall(function() BridgeInventory.skin(b, outfitStore()) end)
    pcall(function() BridgeInventory.redress(b, true) end)
    Bridge.engineRedress = (Bridge.engineRedress or 0) + 1
    log(string.format("body re-dressed by the game (skin %s): worn %d -> %d, put back %d",
        tostring(skin), #keep, #now, back))
    Bridge.keepWorn(b)
    return true
end

function Bridge.reassertHair(b)
    if b == nil or Bridge.store == nil or BridgeData == nil then return end
    pcall(function()
        local hv = b:getHumanVisual()
        if hv == nil then return end
        hv:setHairModel(BridgeData.hairOf(Bridge.store))
        local hc = BridgeData.hairColorOf(Bridge.store)
        if hc ~= nil then hv:setHairColor(ImmutableColor.new(hc.r, hc.g, hc.b)) end
    end)
end

function Bridge.showReady(b)
    local worn, visuals = 0, 0
    pcall(function() worn = b:getWornItems():size() end)
    pcall(function() visuals = b:getItemVisuals():size() end)
    local want = Bridge.dressedWorn
    local dressed
    if want == nil then
        dressed = worn > 0 and visuals >= worn
    else
        dressed = worn >= want and visuals >= worn
    end
    local skinOk = skinOf(b) == BridgeData.skinOf(Bridge.store)
    local age = Bridge.tick - (Bridge.hiddenSince or Bridge.tick)
    if dressed and skinOk and (Bridge.zombieTicks - (Bridge.hiddenTicks or 0)) >= 20 then return true, "dressed" end
    if age < 90 then return false, "waiting" end
    if not skinOk and age < 120 then
        pcall(function() BridgeInventory.skin(b, outfitStore()) end)
        pcall(function() b:resetModelNextFrame() end)
        return false, "skin"
    end
    return true, string.format("timeout: worn %d of %s, visuals %d, skin %s", worn, tostring(want), visuals, tostring(skinOk))
end

local function wearSaved(body)


    if Bridge.dressFresh then return nil end
    local md = outfitStore()

    if md ~= nil and BridgeBackup ~= nil then pcall(BridgeBackup.dedupe, md) end
    if md == nil or md.saved ~= 1 or md.items == nil then return nil end
    if md.items == "" then





        return "0 worn 0 hands 0 bag (empty save)"
    end
    local list = BridgeInventory.decode(md.items)
    if #list == 0 then return nil end
    local worn, hands, bag = BridgeInventory.restore(body, list)
    return string.format("%d worn %d hands %d bag", worn, hands, bag)
end

Bridge.wearSaved = wearSaved

local function migrateLook(body, st)
    if st == nil then return "" end
    local flags, out = {}, ""
    if not st.beltGiven then
        pcall(function()
            local inv = body:getInventory()
            local belt = inv:AddItem("Base.Belt2")
            if belt == nil then return end
            local loc = belt:getBodyLocation()
            local busy = false
            local worn = body:getWornItems()
            for i = 0, worn:size() - 1 do
                local w = worn:getItemByIndex(i)
                if w ~= nil and w:getBodyLocation() == loc then busy = true end
            end
            if busy then inv:Remove(belt) return end
            body:setWornItem(loc, belt)
            out = out .. " +belt"
        end)
        st.beltGiven = true
        flags.beltGiven = true
    end
    if not st.armsSet then
        if BridgeWeapon.assignedId == nil then
            local pick, best = nil, -1
            pcall(function()
                local hand = body:getPrimaryHandItem()
                if BridgeWeapon.isMelee(hand) then pick = hand return end
                local items = body:getInventory():getItems()
                for i = 0, items:size() - 1 do
                    local it = items:get(i)
                    if BridgeWeapon.isMelee(it) then
                        local dmg = 0
                        pcall(function() dmg = it:getMaxDamage() or 0 end)
                        if dmg > best then pick, best = it, dmg end
                    end
                end
            end)
            if pick ~= nil then
                BridgeWeapon.assignedId = pick:getID()
                out = out .. " +assigned " .. tostring(pick:getType())
            end
        end
        st.armsSet = true
        flags.armsSet = true
    end


    local anyFlag = false
    for _ in pairs(flags) do anyFlag = true break end
    if Bridge.mp and anyFlag then
        local okS, errS = pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", flags) end)
        if not okS then warn("migrateLook state failed: " .. tostring(errS)) end
    end
    return out
end

local function dressBody(body)
    if not BridgeInventory.skin(body, outfitStore()) then return "no HumanVisual" end

    body:getItemVisuals():clear()
    body:getWornItems():clear()

    local inv = body:getInventory()


    local restored = wearSaved(body)
    if BridgeShower ~= nil and BridgeShower.restorePersisted ~= nil then
        pcall(function()
            if BridgeShower.restorePersisted(body) and restored == nil then restored = "shower resume" end
        end)
    end
    if restored ~= nil then
        local extra = migrateLook(body, outfitStore())


        if BridgeSocial ~= nil and BridgeSocial.markGiven ~= nil then
            pcall(function()
                local worn = body:getWornItems()
                for i = 0, worn:size() - 1 do BridgeSocial.markGiven(worn:getItemByIndex(i)) end
            end)
        end
        pcall(function() BridgeInventory.redress(body) end)
        if BridgeInventory.customKeys ~= nil then BridgeInventory.customKeys[body] = nil end
        pcall(function() BridgeInventory.custom(body, outfitStore()) end)
        pcall(function() if BridgeAppearance ~= nil and BridgeAppearance.fixFurVariant ~= nil then BridgeAppearance.fixFurVariant() end end)
        return "dressed from save: " .. restored .. extra
    end
    BridgeWeapon.assignedId = nil








    local st = outfitStore()
    local gender = BridgeData.genderOf(st)
    local first = st == nil or not st.outfitGiven or Bridge.dressFresh == true
    if Bridge.dressFresh == true and st ~= nil then st.items, st.saved = nil, nil end
    Bridge.dressFresh = nil
    local outfit = {}
    local custom = (first and type(st) == "table" and type(st.pregameOutfit) == "table") and st.pregameOutfit or nil
    if custom ~= nil then
        outfit = custom
    else
        for _, e in ipairs(BridgeData.STARTER[gender]) do
            if first or not e.first then outfit[#outfit + 1] = e end
        end
    end
    local worn = 0
    for i = 1, #outfit do
        pcall(function()
            local item = inv:AddItem(outfit[i].t)
            local tint = outfit[i].tint
            if item == nil and outfit[i].alt ~= nil then
                item = inv:AddItem(outfit[i].alt)
                tint = outfit[i].altTint or outfit[i].tint
            end
            if item == nil then return end
            if outfit[i].tc ~= nil then
                pcall(function() item:getVisual():setTextureChoice(outfit[i].tc) end)
            end
            if outfit[i].bt ~= nil then
                pcall(function() item:getVisual():setBaseTexture(outfit[i].bt) end)
            end
            if tint ~= nil then
                pcall(function() item:getVisual():setTint(ImmutableColor.new(tint[1], tint[2], tint[3], 1)) end)
            end
            local loc = nil
            if item:IsClothing() then loc = item:getBodyLocation() end
            if loc == nil then loc = item:canBeEquipped() end
            if loc ~= nil then body:setWornItem(loc, item) end

            if BridgeSocial ~= nil and BridgeSocial.markGiven ~= nil then BridgeSocial.markGiven(item) end
            worn = worn + 1
        end)
    end
    if custom ~= nil and st ~= nil then st.pregameOutfit = nil end
    if first then
        if not BridgeData.optionOf(st, "startUnarmed") then
            pcall(function()
                local weapon = inv:AddItem(BridgeData.STARTER_WEAPON[gender])
                if weapon ~= nil and gender == "male" then

                    body:setPrimaryHandItem(weapon)
                    BridgeWeapon.assignedId = weapon:getID()
                elseif weapon ~= nil then




                    pcall(function() weapon:setCondition(CFG.START_AXE.condition) end)
                    pcall(function() if weapon.setHeadCondition ~= nil then weapon:setHeadCondition(CFG.START_AXE.head) end end)
                    pcall(function() if weapon.setSharpness ~= nil then weapon:setSharpness(CFG.START_AXE.sharpness) end end)
                    body:setPrimaryHandItem(weapon)
                    body:setSecondaryHandItem(weapon)
                    BridgeWeapon.assignedId = weapon:getID()
                end
            end)
        end
        if st ~= nil then st.outfitGiven = true end
        if Bridge.mp then
            pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { outfitGiven = true }) end)
        end
    end

    if st ~= nil then
        st.beltGiven = true
        st.armsSet = true
        if Bridge.mp then
            pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { beltGiven = true, armsSet = true }) end)
        end
    end
    pcall(function() BridgeInventory.redress(body) end)
    if BridgeInventory.customKeys ~= nil then BridgeInventory.customKeys[body] = nil end
    pcall(function() BridgeInventory.custom(body, outfitStore()) end)
    pcall(function() if BridgeAppearance ~= nil and BridgeAppearance.fixFurVariant ~= nil then BridgeAppearance.fixFurVariant() end end)
    return "dressed " .. tostring(worn)
end

local function dress(body)
    Bridge.dressedWorn = nil
    local res = dressBody(body)
    pcall(function()
        Bridge.keepWorn(body)
        Bridge.dressedWorn = #Bridge.wornKeep
    end)
    return res
end

local function stopGameScare(red)
    pcall(function()
        local emitter = red:getEmitter()
        if emitter:isPlaying("ZombieSurprisedPlayer") then
            emitter:stopSoundByName("ZombieSurprisedPlayer")
            Bridge.scareStopped = Bridge.scareStopped + 1
        end
    end)
end

local function scareVolume()
    local v = 10
    pcall(function() v = getCore():getOptionJumpScareVolume() end)
    if v == nil then return 1 end
    if v > 10 then return v / 100 end
    return v / 10
end

local function restorePanic(red)
    if Bridge.panicSaved == nil then return end
    local v = Bridge.panicSaved
    Bridge.panicSaved = nil
    pcall(function() red:getBodyDamage():setPanicIncreaseValue(v) end)
end

function Bridge.restoreRed()
    pcall(function() restorePanic(BridgeData.owner()) end)
end

local function herOutfit(z)
    if BridgeBanditsCompat ~= nil then return BridgeBanditsCompat.isHerOutfit(z) end
    local name = nil
    pcall(function() name = z:getOutfitName() end)
    return name == "Naked"
end

function Bridge.isCompanion(z)
    if BridgeSeatPuppet ~= nil and type(BridgeSeatPuppet.is) == "function" and BridgeSeatPuppet.is(z) then
        return false
    end
    local yes = false
    pcall(function()
        if z:getVariableBoolean(CFG.BODY.VAR) then yes = true return end
        if not Bridge.mp then return end
        local pid = z:getPersistentOutfitID()
        if Bridge.bodyIndex[pid] ~= nil or (Bridge.store ~= nil and Bridge.store.bodyId == pid) then yes = true return end
        if BridgeRemnant ~= nil and BridgeRemnant.hasMark(pid) and z:isFemale() == BridgeData.isFemale(Bridge.store) and herOutfit(z) then yes = true end
    end)
    return yes
end

Bridge.dress = dress
Bridge.herOutfit = herOutfit
Bridge.visualCount = visualCount
Bridge.wornCount = wornCount
Bridge.scareVolume = scareVolume
Bridge.stopGameScare = stopGameScare
Bridge.restorePanic = restorePanic
